import { Injectable, NotFoundException } from '@nestjs/common';
import type { PoolClient } from 'pg';
import type { AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { GraphLookup } from '../../social-graph/public-interface/index.js';
import { CommentQueries } from '../database-access/comment-queries.js';
import { ReactionQueries, type Target } from '../database-access/reaction-queries.js';
import { PostService } from './post-service.js';
import { parseReaction } from './reaction-input.js';

type Auth = NonNullable<AuthenticatedRequest['auth']>;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

@Injectable()
export class ReactionService {
  constructor(
    private readonly posts: PostService,
    private readonly comments: CommentQueries,
    private readonly reactions: ReactionQueries,
    private readonly graph: GraphLookup,
  ) {}

  set(auth: Auth, target: Target, publicId: string, body: unknown) {
    const code = parseReaction(body);
    return this.posts.run(auth, async (client, me) => {
      const id = await this.find(client, me, target, publicId);
      await this.reactions.set(client, target, id, me, code);
    });
  }

  remove(auth: Auth, target: Target, publicId: string) {
    return this.posts.run(auth, async (client, me) => {
      const id = await this.find(client, me, target, publicId);
      await this.reactions.remove(client, target, id, me);
    });
  }

  // Anything I cannot see is "not found".
  private async find(client: PoolClient, me: string, target: Target, publicId: string): Promise<string> {
    if (!UUID.test(publicId)) throw new NotFoundException();
    if (target === 'post') return (await this.posts.threadOf(client, me, publicId)).id;
    const id = await this.comments.visibleId(client, publicId, await this.graph.blockedWith(client, me));
    if (!id) throw new NotFoundException();
    return id;
  }
}
