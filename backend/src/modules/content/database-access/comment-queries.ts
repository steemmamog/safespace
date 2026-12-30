import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';

export interface CommentRow {
  id: string; // internal, never sent
  publicId: string;
  parentId: string | null;
  authorId: string;
  depth: number;
  body: string;
  createdAt: Date;
  editedAt: Date | null;
}

// Comments I may see on these posts: a blocked person's comment takes its replies with it.
const THREAD = `WITH RECURSIVE thread AS (
    SELECT c.* FROM app.comment c
     WHERE c.post_id = ANY($1::bigint[]) AND c.parent_id IS NULL AND c.author_id <> ALL($2::bigint[])
    UNION ALL
    SELECT c.* FROM app.comment c
      JOIN thread t ON c.parent_id = t.id AND c.post_id = t.post_id
     WHERE c.author_id <> ALL($2::bigint[])
  )`;

@Injectable()
export class CommentQueries {
  // Oldest first, so a parent always comes before its replies.
  async list(client: PoolClient, postId: string, blocked: string[]): Promise<CommentRow[]> {
    const result = await client.query<CommentRow>(
      `${THREAD}
       SELECT id, public_id AS "publicId", parent_id AS "parentId", author_id AS "authorId",
              depth, body, created_at AS "createdAt", edited_at AS "editedAt"
         FROM thread ORDER BY id LIMIT 500`,
      [[postId], blocked],
    );
    return result.rows;
  }

  async counts(client: PoolClient, postIds: string[], blocked: string[]): Promise<Map<string, number>> {
    const result = await client.query<{ postId: string; count: number }>(
      `${THREAD} SELECT post_id AS "postId", count(*)::int AS count FROM thread GROUP BY post_id`,
      [postIds, blocked],
    );
    return new Map(result.rows.map((row) => [row.postId, row.count]));
  }

  // The comment being replied to, checked all the way up to the top of its thread.
  async parent(client: PoolClient, postId: string, publicId: string, blocked: string[]) {
    const result = await client.query<{ id: string | null; depth: number; hidden: boolean }>(
      `WITH RECURSIVE up AS (
         SELECT id, parent_id, author_id, depth FROM app.comment WHERE post_id = $1 AND public_id = $2
         UNION ALL
         SELECT c.id, c.parent_id, c.author_id, c.depth FROM app.comment c JOIN up ON c.id = up.parent_id
       )
       SELECT max(id) AS id, max(depth) AS depth, bool_or(author_id = ANY($3::bigint[])) AS hidden FROM up`,
      [postId, publicId, blocked],
    );
    const row = result.rows[0];
    return row?.id && !row.hidden ? { id: row.id, depth: row.depth } : null;
  }

  // The internal id, only if I may see this comment and everything above it.
  async visibleId(client: PoolClient, publicId: string, blocked: string[]): Promise<string | null> {
    const result = await client.query<{ id: string }>(
      `WITH RECURSIVE up AS (
         SELECT id, parent_id, author_id, post_id FROM app.comment WHERE public_id = $1
         UNION ALL
         SELECT c.id, c.parent_id, c.author_id, c.post_id FROM app.comment c JOIN up ON c.id = up.parent_id
       )
       SELECT max(up.id) AS id FROM up
         JOIN app.post p ON p.id = up.post_id AND p.community_id IS NULL
       HAVING NOT bool_or(up.author_id = ANY($2::bigint[]) OR p.author_id = ANY($2::bigint[]))`,
      [publicId, blocked],
    );
    return result.rows[0]?.id ?? null;
  }

  async insert(client: PoolClient, me: string, postId: string, parentId: string | null, body: string) {
    const result = await client.query<{ publicId: string }>(
      `INSERT INTO app.comment (post_id, author_id, parent_id, body)
       VALUES ($1, $2, $3, $4) RETURNING public_id AS "publicId"`,
      [postId, me, parentId, body],
    );
    return result.rows[0]!.publicId;
  }

  async edit(client: PoolClient, me: string, publicId: string, body: string): Promise<boolean> {
    const result = await client.query(
      'UPDATE app.comment SET body = $3 WHERE author_id = $1 AND public_id = $2',
      [me, publicId, body],
    );
    return result.rowCount === 1;
  }

  // The writer of the comment or of the post. Replies go with it.
  async delete(client: PoolClient, me: string, publicId: string): Promise<boolean> {
    const result = await client.query(
      `DELETE FROM app.comment c
        WHERE c.public_id = $2
          AND (c.author_id = $1
               OR EXISTS (SELECT 1 FROM app.post p WHERE p.id = c.post_id AND p.author_id = $1))`,
      [me, publicId],
    );
    return result.rowCount === 1;
  }
}
