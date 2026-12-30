import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';
import { REACTIONS, type ReactionCounts } from '../business-rules/reaction-input.js';

// Fixed names only: nothing from a request ever reaches the SQL text.
const TARGETS = {
  post: { table: 'app.reaction', key: 'post_id' },
  comment: { table: 'app.comment_reaction', key: 'comment_id' },
} as const;
export type Target = keyof typeof TARGETS;

// These tables have no row-level security: check access before writing.
@Injectable()
export class ReactionQueries {
  async set(client: PoolClient, target: Target, id: string, me: string, code: number): Promise<void> {
    const { table, key } = TARGETS[target];
    await client.query(
      `INSERT INTO ${table} (${key}, profile_id, type) VALUES ($1, $2, $3)
       ON CONFLICT (${key}, profile_id) DO UPDATE SET type = EXCLUDED.type`,
      [id, me, code],
    );
  }

  async remove(client: PoolClient, target: Target, id: string, me: string): Promise<void> {
    const { table, key } = TARGETS[target];
    await client.query(`DELETE FROM ${table} WHERE ${key} = $1 AND profile_id = $2`, [id, me]);
  }

  async mine(client: PoolClient, target: Target, ids: string[], me: string): Promise<Map<string, string>> {
    const { table, key } = TARGETS[target];
    const result = await client.query<{ id: string; type: number }>(
      `SELECT ${key} AS id, type FROM ${table} WHERE ${key} = ANY($1::bigint[]) AND profile_id = $2`,
      [ids, me],
    );
    return new Map(result.rows.map((row) => [row.id, REACTIONS[row.type - 1]!]));
  }

  // Pass only ids the person wrote. Each gets an entry, even with no reactions.
  async counts(client: PoolClient, target: Target, ids: string[], blocked: string[]) {
    const { table, key } = TARGETS[target];
    const result = await client.query<{ id: string; type: number; count: number }>(
      `SELECT ${key} AS id, type, count(*)::int AS count FROM ${table}
        WHERE ${key} = ANY($1::bigint[]) AND profile_id <> ALL($2::bigint[])
        GROUP BY ${key}, type`,
      [ids, blocked],
    );
    const counts = new Map(ids.map((id) => [id, {} as ReactionCounts]));
    for (const row of result.rows) counts.get(row.id)![REACTIONS[row.type - 1]!] = row.count;
    return counts;
  }
}
