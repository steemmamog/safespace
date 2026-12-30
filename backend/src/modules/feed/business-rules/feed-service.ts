import { Injectable } from '@nestjs/common';
import type { AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { FeedPosts } from '../../content/public-interface/index.js';
import { encodeCursor, parseCursor } from './cursor.js';
import { mix } from './mix.js';

@Injectable()
export class FeedService {
  constructor(private readonly source: FeedPosts) {}

  page(auth: NonNullable<AuthenticatedRequest['auth']>, cursor: unknown) {
    const after = parseCursor(cursor);
    return this.source.run(auth, async (client, me) => {
      const { items, hasMore } = mix(await this.source.candidates(client, me, after));
      const posts = await this.source.present(client, me, items.map((i) => ({ ...i.item, reason: i.lane })));
      // Each lane remembers the last post it gave.
      const next = { ...after };
      for (const { item, lane } of [...items].sort((a, b) => a.at - b.at)) {
        next[lane] = { sortAt: item.sortAt, publicId: item.publicId };
      }
      return { posts, nextCursor: hasMore ? encodeCursor(next) : null };
    });
  }
}
