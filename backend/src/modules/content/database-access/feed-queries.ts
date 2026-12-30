import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';

export interface Candidate {
  id: string; // internal, never sent
  publicId: string;
  reposterId: string | null;
  sortAt: string; // text, to keep microseconds
}
export interface Position {
  sortAt: string;
  publicId: string;
}
export interface LaneInput {
  circle: string[]; // me and the people I follow, without muted or blocked
  excluded: string[];
  topics: number[];
}

const LIMIT = 21; // one more than a page, to know whether there is more
const START: Position = { sortAt: 'infinity', publicId: 'ffffffff-ffff-ffff-ffff-ffffffffffff' };
const OUTPUT = `id, public_id AS "publicId", reposter_id AS "reposterId",
  to_char(sort_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') AS "sortAt"`;
// $2 is everyone I blocked or muted, or who blocked me.
const VISIBLE = `p.community_id IS NULL AND p.archived_at IS NULL AND NOT (p.is_quote AND p.body = '')
  AND p.author_id <> ALL($2::bigint[])
  AND NOT EXISTS (SELECT 1 FROM app.post q WHERE q.id = p.quoted_post_id AND q.author_id = ANY($2::bigint[]))`;
const AFTER = 'sort_at <= $3::timestamptz AND (sort_at < $3::timestamptz OR public_id < $4::uuid)';
const ORDER = `ORDER BY sort_at DESC, public_id DESC LIMIT ${LIMIT}`;

@Injectable()
export class FeedQueries {
  // Posts written or plainly reposted by my circle, each one only once.
  async following(client: PoolClient, input: LaneInput, after = START): Promise<Candidate[]> {
    const result = await client.query<Candidate>(
      `WITH shared AS (
         SELECT DISTINCT ON (quoted_post_id) quoted_post_id AS post_id, author_id AS reposter_id, created_at
           FROM app.post
          WHERE is_quote AND body = '' AND quoted_post_id IS NOT NULL
            AND community_id IS NULL AND archived_at IS NULL AND author_id = ANY($1::bigint[])
          ORDER BY quoted_post_id, created_at DESC
       ), found AS (
         SELECT p.id, p.public_id, s.reposter_id,
                greatest(CASE WHEN p.author_id = ANY($1::bigint[]) THEN p.created_at END, s.created_at) AS sort_at
           FROM app.post p LEFT JOIN shared s ON s.post_id = p.id
          WHERE ${VISIBLE} AND (p.author_id = ANY($1::bigint[]) OR s.post_id IS NOT NULL)
       )
       SELECT ${OUTPUT} FROM found WHERE ${AFTER} ${ORDER}`,
      [input.circle, input.excluded, after.sortAt, after.publicId],
    );
    return result.rows;
  }

  // Everything outside the following lane: in my topics, or not.
  async others(client: PoolClient, input: LaneInput, inMyTopics: boolean, after = START): Promise<Candidate[]> {
    const result = await client.query<Candidate>(
      `SELECT ${OUTPUT} FROM (
         SELECT p.id, p.public_id, NULL::bigint AS reposter_id, p.created_at AS sort_at
           FROM app.post p
          WHERE ${VISIBLE} AND p.author_id <> ALL($1::bigint[])
            AND NOT EXISTS (SELECT 1 FROM app.post r
                             WHERE r.quoted_post_id = p.id AND r.is_quote AND r.body = ''
                               AND r.archived_at IS NULL AND r.author_id = ANY($1::bigint[]))
            AND (p.topic_id = ANY($5::smallint[])) = $6::boolean
            AND p.created_at <= $3::timestamptz AND (p.created_at < $3::timestamptz OR p.public_id < $4::uuid)
       ) found ${ORDER}`,
      [input.circle, input.excluded, after.sortAt, after.publicId, input.topics, inMyTopics],
    );
    return result.rows;
  }
}
