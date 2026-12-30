import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import type { PoolClient } from 'pg';
import type { AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { ProfileDirectory } from '../../profiles/public-interface/index.js';
import { GraphLookup } from '../../social-graph/public-interface/index.js';
import { CommentQueries } from '../database-access/comment-queries.js';
import { ReactionQueries } from '../database-access/reaction-queries.js';
import { parseComment } from './comment-input.js';
import { editWindow } from './edit-window.js';
import { PostService } from './post-service.js';

type Auth = NonNullable<AuthenticatedRequest['auth']>;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const EDIT_MS = 15 * 60 * 1000;

function checkId(id: string): void {
  if (!UUID.test(id)) throw new NotFoundException();
}

@Injectable()
export class CommentService {
  constructor(
    private readonly posts: PostService,
    private readonly queries: CommentQueries,
    private readonly directory: ProfileDirectory,
    private readonly graph: GraphLookup,
    private readonly reactions: ReactionQueries,
  ) {}

  list(auth: Auth, postPublicId: string) {
    return this.posts.run(auth, async (client, me) => ({
      comments: await this.present(client, me, postPublicId),
    }));
  }

  create(auth: Auth, postPublicId: string, body: unknown) {
    const { text, replyTo } = parseComment(body);
    return this.posts.run(auth, async (client, me) => {
      const post = await this.posts.threadOf(client, me, postPublicId);
      let parentId: string | null = null;
      if (replyTo) {
        const blocked = await this.graph.blockedWith(client, me);
        const parent = await this.queries.parent(client, post.id, replyTo, blocked);
        if (!parent) throw new NotFoundException();
        if (parent.depth >= 150) {
          throw new BadRequestException({ code: 'thread_too_deep', message: 'This thread cannot go deeper.' });
        }
        parentId = parent.id;
      }
      return { id: await this.queries.insert(client, me, post.id, parentId, text) };
    });
  }

  edit(auth: Auth, publicId: string, body: unknown) {
    checkId(publicId);
    const { text } = parseComment(body);
    return this.posts.run(auth, async (client, me) => {
      if (!(await this.queries.edit(client, me, publicId, text))) throw new NotFoundException();
    }).catch(editWindow);
  }

  delete(auth: Auth, publicId: string) {
    checkId(publicId);
    return this.posts.run(auth, async (client, me) => {
      if (!(await this.queries.delete(client, me, publicId))) throw new NotFoundException();
    });
  }

  private async present(client: PoolClient, me: string, postPublicId: string) {
    const post = await this.posts.threadOf(client, me, postPublicId);
    const blocked = await this.graph.blockedWith(client, me);
    const rows = await this.queries.list(client, post.id, blocked);
    const mine = await this.reactions.mine(client, 'comment', rows.map((row) => row.id), me);
    const own = rows.filter((row) => row.authorId === me).map((row) => row.id);
    const counts = await this.reactions.counts(client, 'comment', own, blocked);
    const authors = new Map(
      (await this.directory.byIds(client, [...new Set(rows.map((row) => row.authorId))]))
        .map((author) => [author.id, author]),
    );
    const publicIds = new Map(rows.map((row) => [row.id, row.publicId]));
    return rows.map((row) => {
      const author = authors.get(row.authorId);
      const isMine = row.authorId === me;
      return {
        id: row.publicId,
        replyTo: row.parentId ? (publicIds.get(row.parentId) ?? null) : null,
        depth: row.depth,
        author: author
          ? { publicId: author.publicId, nickname: author.nickname, avatarId: author.avatarId }
          : null,
        body: row.body,
        createdAt: row.createdAt,
        editedAt: row.editedAt,
        isMine,
        canEdit: isMine && Date.now() - row.createdAt.getTime() < EDIT_MS,
        canDelete: isMine || post.authorId === me,
        myReaction: mine.get(row.id) ?? null,
        reactions: counts.get(row.id),
      };
    });
  }
}
