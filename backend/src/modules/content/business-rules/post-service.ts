import { BadRequestException, ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import type { PoolClient } from 'pg';
import type { AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { Database } from '../../platform/public-interface/index.js';
import { ProfileDirectory } from '../../profiles/public-interface/index.js';
import { GraphLookup } from '../../social-graph/public-interface/index.js';
import { TopicCatalog } from '../../topics/public-interface/index.js';
import { PostQueries, type PostRow } from '../database-access/post-queries.js';
import { parseText, parseTopic } from './post-input.js';
import { CommentQueries } from '../database-access/comment-queries.js';
import { ReactionQueries } from '../database-access/reaction-queries.js';
import { editWindow } from './edit-window.js';
import { threadIdOf } from './present-posts.js';
import { presentPosts } from './present-posts.js';

type Auth = NonNullable<AuthenticatedRequest['auth']>;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function checkId(id: string): void {
  if (!UUID.test(id)) throw new NotFoundException();
}

@Injectable()
export class PostService {
  constructor(
    private readonly database: Database,
    private readonly queries: PostQueries,
    private readonly directory: ProfileDirectory,
    private readonly graph: GraphLookup,
    private readonly topics: TopicCatalog,
    private readonly comments: CommentQueries,
    private readonly reactions: ReactionQueries,
  ) {}

  // Every action: signed in, finished signing up, one transaction.
  run<T>(auth: Auth, work: (client: PoolClient, me: string) => Promise<T>): Promise<T> {
    if (!auth.account || auth.account.status !== 1) throw new ForbiddenException();
    const me = auth.account.profileId;
    return this.database.asPerson(me, async (client) => {
      if (!(await this.directory.byId(client, me))) {
        throw new ForbiddenException({ code: 'onboarding_required', message: 'Finish signing up first.' });
      }
      return work(client, me);
    });
  }

  async present(client: PoolClient, me: string, rows: PostRow[]) {
    const quotedIds = rows.flatMap((row) => (row.quotedId ? [row.quotedId] : []));
    const originals = await this.queries.byIds(client, quotedIds);
    const authorIds = [...new Set([...rows, ...originals].map((row) => row.authorId))];
    const authors = await this.directory.byIds(client, authorIds);
    const blocked = await this.graph.blockedWith(client, me);
    // Counts are fetched only for threads I wrote.
    const originalsById = new Map(originals.map((row) => [row.id, row]));
    const ownThreads = rows
      .filter((row) => (row.isQuote && !row.body ? originalsById.get(row.quotedId!) : row)?.authorId === me)
      .map(threadIdOf);
    return presentPosts(rows, {
      commentCounts: await this.comments.counts(client, rows.map(threadIdOf), blocked),
      myReactions: await this.reactions.mine(client, 'post', rows.map(threadIdOf), me),
      reactionCounts: await this.reactions.counts(client, 'post', ownThreads, blocked),
      me,
      hidden: new Set(blocked),
      authors: new Map(authors.map((author) => [author.id, author])),
      originals: new Map(originals.map((row) => [row.id, row])),
      topics: await this.topics.slugsById(client),
    });
  }

  async one(client: PoolClient, me: string, publicId: string) {
    checkId(publicId);
    const row = await this.queries.byPublicId(client, publicId);
    const [post] = row ? await this.present(client, me, [row]) : [];
    if (!row || !post) throw new NotFoundException();
    return { row, post };
  }

  // A plain repost shares the original's comment thread.
  async threadOf(client: PoolClient, me: string, publicId: string): Promise<PostRow> {
    const { row } = await this.one(client, me, publicId);
    if (threadIdOf(row) === row.id) return row;
    const [original] = await this.queries.byIds(client, [row.quotedId!]);
    if (!original) throw new NotFoundException();
    return original;
  }

  edit(auth: Auth, publicId: string, body: unknown) {
    checkId(publicId);
    const text = parseText(body, true);
    return this.run(auth, async (client, me) => {
      if (!(await this.queries.edit(client, me, publicId, text))) throw new NotFoundException();
      return (await this.one(client, me, publicId)).post;
    }).catch(editWindow);
  }

  create(auth: Auth, body: unknown) {
    const slug = parseTopic(body);
    const text = parseText(body, true);
    return this.run(auth, async (client, me) => {
      const [topicId] = await this.topics.activeIds(client, [slug]);
      if (topicId === undefined) {
        throw new BadRequestException({ code: 'invalid_post', message: 'That topic does not exist.' });
      }
      const id = await this.queries.insert(client, me, topicId, text);
      return (await this.one(client, me, id)).post;
    });
  }

  repost(auth: Auth, publicId: string, body: unknown) {
    const text = parseText(body, false);
    return this.run(auth, async (client, me) => {
      let { row } = await this.one(client, me, publicId);
      // Reposting a plain repost means reposting the original.
      if (row.isQuote && !row.body) {
        const [original] = await this.queries.byIds(client, [row.quotedId!]);
        if (!original) throw new NotFoundException();
        row = original;
      }
      if (row.archived) throw new NotFoundException();
      const id = await this.queries.repost(client, me, row, text);
      return (await this.one(client, me, id)).post;
    });
  }

  get(auth: Auth, publicId: string) {
    return this.run(auth, async (client, me) => (await this.one(client, me, publicId)).post);
  }

  latest(auth: Auth) {
    return this.run(auth, async (client, me) => {
      const excluded = [...(await this.graph.blockedWith(client, me)), ...(await this.graph.mutedBy(client, me))];
      return { posts: await this.present(client, me, await this.queries.latest(client, excluded)) };
    });
  }

  byUser(auth: Auth, userId: string) {
    checkId(userId);
    return this.run(auth, async (client, me) => {
      const user = await this.directory.byPublicId(client, userId);
      if (!user || (await this.graph.blockedWith(client, me)).includes(user.id)) throw new NotFoundException();
      return { posts: await this.present(client, me, await this.queries.byAuthor(client, user.id)) };
    });
  }

  mine(auth: Auth, kind: 'saved' | 'archived') {
    return this.run(auth, async (client, me) => ({
      posts: await this.present(client, me, await this.queries[kind](client, me)),
    }));
  }

  delete(auth: Auth, publicId: string) {
    checkId(publicId);
    return this.run(auth, async (client, me) => {
      if (!(await this.queries.delete(client, me, publicId))) throw new NotFoundException();
    });
  }

  archive(auth: Auth, publicId: string, archived: boolean) {
    checkId(publicId);
    return this.run(auth, async (client, me) => {
      if (!(await this.queries.setArchived(client, me, publicId, archived))) throw new NotFoundException();
    });
  }

  save(auth: Auth, publicId: string) {
    return this.run(auth, async (client, me) => {
      const { row } = await this.one(client, me, publicId);
      await this.queries.save(client, me, row.id);
    });
  }

  unsave(auth: Auth, publicId: string) {
    checkId(publicId);
    return this.run(auth, (client, me) => this.queries.unsave(client, me, publicId));
  }

  undoRepost(auth: Auth, publicId: string) {
    checkId(publicId);
    return this.run(auth, (client, me) => this.queries.undoRepost(client, me, publicId));
  }
}
