import type { PublicProfile } from '../../profiles/public-interface/index.js';
import type { PostRow } from '../database-access/post-queries.js';
import type { ReactionCounts } from './reaction-input.js';

export interface PresentContext {
  me: string;
  hidden: Set<string>; // author ids across a block
  authors: Map<string, PublicProfile>;
  originals: Map<string, PostRow>;
  topics: Map<number, string>;
  commentCounts?: Map<string, number>;
  myReactions?: Map<string, string>;
  reactionCounts?: Map<string, ReactionCounts>; // only my own threads
}

// Which post a row's comments belong to.
export function threadIdOf(row: PostRow): string {
  return row.isQuote && !row.body && row.quotedId ? row.quotedId : row.id;
}

export function presentPosts(rows: PostRow[], context: PresentContext) {
  const authorOf = (row: PostRow) => {
    const author = context.hidden.has(row.authorId) ? undefined : context.authors.get(row.authorId);
    return author && { publicId: author.publicId, nickname: author.nickname, avatarId: author.avatarId };
  };
  return rows.flatMap((row) => {
    const author = authorOf(row);
    if (!author) return [];
    const quoted = row.quotedId ? context.originals.get(row.quotedId) : undefined;
    const quotedAuthor = quoted && authorOf(quoted);
    const original =
      quoted && quotedAuthor
        ? { id: quoted.publicId, author: quotedAuthor, body: quoted.body, createdAt: quoted.createdAt, editedAt: quoted.editedAt ?? null }
        : null; // shown as "post unavailable"
    // A plain repost with nothing to show is left out.
    if (row.isQuote && !row.body && !original) return [];
    return [{
      id: row.publicId,
      author,
      body: row.body,
      topic: context.topics.get(row.topicId) ?? null,
      createdAt: row.createdAt,
      editedAt: row.editedAt ?? null,
      commentCount: context.commentCounts?.get(threadIdOf(row)) ?? 0,
      myReaction: context.myReactions?.get(threadIdOf(row)) ?? null,
      reactions: context.reactionCounts?.get(threadIdOf(row)),
      isMine: row.authorId === context.me,
      archived: row.archived,
      isRepost: row.isQuote,
      ...(row.isQuote ? { original } : {}),
    }];
  });
}
