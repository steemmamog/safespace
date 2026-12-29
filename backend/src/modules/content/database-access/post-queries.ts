import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';

export interface PostRow {
  id: string; // internal, never sent
  publicId: string;
  authorId: string;
  createdAt: Date;
  topicId: number;
  body: string;
  isQuote: boolean;
  quotedId: string | null;
  archived: boolean;
  editedAt?: Date | null;
}

const COLUMNS = `p.id, p.public_id AS "publicId", p.author_id AS "authorId",
  p.created_at AS "createdAt", p.topic_id AS "topicId", p.body, p.is_quote AS "isQuote",
  p.quoted_post_id AS "quotedId", p.archived_at IS NOT NULL AS archived, p.edited_at AS "editedAt"`;
// Platform posts only, for now. Row-level security decides which of them I can see.
const SELECT = `SELECT ${COLUMNS} FROM app.post p WHERE p.community_id IS NULL`;
const NEWEST = 'ORDER BY p.created_at DESC, p.id DESC LIMIT 50';

@Injectable()
export class PostQueries {
  private async rows(client: PoolClient, sql: string, values: unknown[]): Promise<PostRow[]> {
    return (await client.query<PostRow>(sql, values)).rows;
  }

  latest(client: PoolClient, excluded: string[]) {
    return this.rows(
      client,
      `${SELECT} AND p.archived_at IS NULL AND p.author_id <> ALL($1::bigint[]) ${NEWEST}`,
      [excluded],
    );
  }

  byAuthor(client: PoolClient, authorId: string) {
    return this.rows(client, `${SELECT} AND p.author_id = $1 AND p.archived_at IS NULL ${NEWEST}`, [authorId]);
  }

  archived(client: PoolClient, me: string) {
    return this.rows(client, `${SELECT} AND p.author_id = $1 AND p.archived_at IS NOT NULL ${NEWEST}`, [me]);
  }

  saved(client: PoolClient, me: string) {
    return this.rows(
      client,
      `SELECT ${COLUMNS} FROM app.saved_post s JOIN app.post p ON p.id = s.post_id
        WHERE s.profile_id = $1 AND p.community_id IS NULL
        ORDER BY s.created_at DESC LIMIT 50`,
      [me],
    );
  }

  byIds(client: PoolClient, ids: string[]) {
    return this.rows(client, `${SELECT} AND p.id = ANY($1::bigint[])`, [ids]);
  }

  async byPublicId(client: PoolClient, publicId: string): Promise<PostRow | null> {
    return (await this.rows(client, `${SELECT} AND p.public_id = $1`, [publicId]))[0] ?? null;
  }

  async insert(client: PoolClient, me: string, topicId: number, body: string): Promise<string> {
    const result = await client.query<{ publicId: string }>(
      `INSERT INTO app.post (author_id, visibility, topic_id, body)
       VALUES ($1, 1, $2, $3) RETURNING public_id AS "publicId"`,
      [me, topicId, body],
    );
    return result.rows[0]!.publicId;
  }

  // A second plain repost changes nothing and returns the first one.
  async repost(client: PoolClient, me: string, original: PostRow, body: string): Promise<string> {
    const result = await client.query<{ publicId: string }>(
      `INSERT INTO app.post (author_id, visibility, topic_id, body, is_quote, quoted_post_id)
       VALUES ($1, 1, $2, $3, true, $4)
       ON CONFLICT (author_id, quoted_post_id)
          WHERE is_quote AND body = '' AND quoted_post_id IS NOT NULL
          DO NOTHING
       RETURNING public_id AS "publicId"`,
      [me, original.topicId, body, original.id],
    );
    if (result.rows[0]) return result.rows[0].publicId;
    const existing = await client.query<{ publicId: string }>(
      `SELECT public_id AS "publicId" FROM app.post
        WHERE author_id = $1 AND quoted_post_id = $2 AND is_quote AND body = ''`,
      [me, original.id],
    );
    return existing.rows[0]!.publicId;
  }

  async undoRepost(client: PoolClient, me: string, publicId: string): Promise<void> {
    await client.query(
      `DELETE FROM app.post
        WHERE author_id = $1 AND is_quote AND body = ''
          AND quoted_post_id = (SELECT id FROM app.post WHERE public_id = $2)`,
      [me, publicId],
    );
  }

  async edit(client: PoolClient, me: string, publicId: string, body: string): Promise<boolean> {
    const result = await client.query(
      "UPDATE app.post SET body = $3 WHERE author_id = $1 AND public_id = $2 AND body <> ''",
      [me, publicId, body],
    );
    return result.rowCount === 1;
  }

  async delete(client: PoolClient, me: string, publicId: string): Promise<boolean> {
    const result = await client.query('DELETE FROM app.post WHERE author_id = $1 AND public_id = $2', [me, publicId]);
    return result.rowCount === 1;
  }

  async setArchived(client: PoolClient, me: string, publicId: string, archived: boolean): Promise<boolean> {
    const result = await client.query(
      `UPDATE app.post
          SET archived_at = CASE WHEN $3::boolean THEN COALESCE(archived_at, now()) END
        WHERE author_id = $1 AND public_id = $2 AND community_id IS NULL`,
      [me, publicId, archived],
    );
    return result.rowCount === 1;
  }

  async save(client: PoolClient, me: string, postId: string): Promise<void> {
    await client.query(
      'INSERT INTO app.saved_post (profile_id, post_id) VALUES ($1, $2) ON CONFLICT DO NOTHING',
      [me, postId],
    );
  }

  async unsave(client: PoolClient, me: string, publicId: string): Promise<void> {
    await client.query(
      `DELETE FROM app.saved_post
        WHERE profile_id = $1 AND post_id = (SELECT id FROM app.post WHERE public_id = $2)`,
      [me, publicId],
    );
  }
}
