import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';
import type { AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { ProfileDirectory } from '../../profiles/public-interface/index.js';
import { GraphLookup } from '../../social-graph/public-interface/index.js';
import { PostService } from '../business-rules/post-service.js';
import { FeedQueries, type Candidate, type Position } from '../database-access/feed-queries.js';
import { PostQueries } from '../database-access/post-queries.js';

export type Lane = 'following' | 'topics' | 'discover';
export type Positions = Partial<Record<Lane, Position>>;
export type Picked = Candidate & { reason: Lane };

@Injectable()
export class FeedPosts {
  constructor(
    private readonly posts: PostService,
    private readonly postQueries: PostQueries,
    private readonly queries: FeedQueries,
    private readonly directory: ProfileDirectory,
    private readonly graph: GraphLookup,
  ) {}

  run<T>(auth: NonNullable<AuthenticatedRequest['auth']>, work: (client: PoolClient, me: string) => Promise<T>) {
    return this.posts.run(auth, work);
  }

  async candidates(client: PoolClient, me: string, after: Positions): Promise<Record<Lane, Candidate[]>> {
    const excluded = [...(await this.graph.blockedWith(client, me)), ...(await this.graph.mutedBy(client, me))];
    const hidden = new Set(excluded);
    const circle = [me, ...(await this.graph.following(client, me))].filter((id) => !hidden.has(id));
    const input = { circle, excluded, topics: await this.directory.topicIds(client, me) };
    return {
      following: await this.queries.following(client, input, after.following),
      topics: await this.queries.others(client, input, true, after.topics),
      discover: await this.queries.others(client, input, false, after.discover),
    };
  }

  // Keeps the order the feed chose.
  async present(client: PoolClient, me: string, picked: Picked[]) {
    const rows = await this.postQueries.byIds(client, picked.map((p) => p.id));
    const byId = new Map(rows.map((row) => [row.id, row]));
    const posts = await this.posts.present(client, me, picked.flatMap((p) => byId.get(p.id) ?? []));
    const reposterIds = [...new Set(picked.flatMap((p) => p.reposterId ?? []))];
    const reposters = new Map((await this.directory.byIds(client, reposterIds)).map((a) => [a.id, a]));
    const chosen = new Map(picked.map((p) => [p.publicId, p]));
    return posts.map((post) => {
      const { reason, reposterId } = chosen.get(post.id)!;
      const who = reposterId ? reposters.get(reposterId) : undefined;
      return {
        ...post,
        reason,
        repostedBy: who
          ? { publicId: who.publicId, nickname: who.nickname, avatarId: who.avatarId, isYou: who.id === me }
          : null,
      };
    });
  }
}
