import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';

export interface Relationship {
  following: boolean;
  followsYou: boolean;
  blockedByMe: boolean;
  blockedMe: boolean;
  muted: boolean;
}

@Injectable()
export class GraphQueries {
  // Follow and block on the same two people wait for each other.
  async lockPair(client: PoolClient, a: string, b: string): Promise<void> {
    const [low, high] = BigInt(a) < BigInt(b) ? [a, b] : [b, a];
    await client.query('SELECT pg_advisory_xact_lock(hashtext($1))', [`pair:${low}:${high}`]);
  }

  async relationship(client: PoolClient, me: string, other: string): Promise<Relationship> {
    const result = await client.query<Relationship>(
      `SELECT
         EXISTS (SELECT 1 FROM app.follow WHERE follower_id = $1 AND followed_id = $2) AS "following",
         EXISTS (SELECT 1 FROM app.follow WHERE follower_id = $2 AND followed_id = $1) AS "followsYou",
         EXISTS (SELECT 1 FROM app.block WHERE blocker_id = $1 AND blocked_id = $2) AS "blockedByMe",
         EXISTS (SELECT 1 FROM app.block WHERE blocker_id = $2 AND blocked_id = $1) AS "blockedMe",
         EXISTS (SELECT 1 FROM app.mute WHERE muter_id = $1 AND muted_id = $2) AS "muted"`,
      [me, other],
    );
    return result.rows[0]!;
  }

  async counts(client: PoolClient, id: string): Promise<{ followers: number; following: number }> {
    const result = await client.query<{ followers: number; following: number }>(
      `SELECT (SELECT count(*) FROM app.follow WHERE followed_id = $1)::int AS followers,
              (SELECT count(*) FROM app.follow WHERE follower_id = $1)::int AS following`,
      [id],
    );
    return result.rows[0]!;
  }

  async follow(client: PoolClient, me: string, other: string): Promise<void> {
    await client.query(
      'INSERT INTO app.follow (follower_id, followed_id) VALUES ($1, $2) ON CONFLICT DO NOTHING',
      [me, other],
    );
  }

  async unfollow(client: PoolClient, me: string, other: string): Promise<void> {
    await client.query('DELETE FROM app.follow WHERE follower_id = $1 AND followed_id = $2', [me, other]);
  }

  // Blocking also removes follows in both directions.
  async block(client: PoolClient, me: string, other: string): Promise<void> {
    await client.query(
      'INSERT INTO app.block (blocker_id, blocked_id) VALUES ($1, $2) ON CONFLICT DO NOTHING',
      [me, other],
    );
    await client.query(
      `DELETE FROM app.follow
        WHERE (follower_id = $1 AND followed_id = $2) OR (follower_id = $2 AND followed_id = $1)`,
      [me, other],
    );
  }

  async unblock(client: PoolClient, me: string, other: string): Promise<void> {
    await client.query('DELETE FROM app.block WHERE blocker_id = $1 AND blocked_id = $2', [me, other]);
  }

  async mute(client: PoolClient, me: string, other: string): Promise<void> {
    await client.query(
      'INSERT INTO app.mute (muter_id, muted_id) VALUES ($1, $2) ON CONFLICT DO NOTHING',
      [me, other],
    );
  }

  async unmute(client: PoolClient, me: string, other: string): Promise<void> {
    await client.query('DELETE FROM app.mute WHERE muter_id = $1 AND muted_id = $2', [me, other]);
  }

  // Newest 100 for now; paging comes later.
  async blockedIds(client: PoolClient, me: string): Promise<string[]> {
    const result = await client.query<{ id: string }>(
      'SELECT blocked_id AS id FROM app.block WHERE blocker_id = $1 ORDER BY created_at DESC LIMIT 100',
      [me],
    );
    return result.rows.map((row) => row.id);
  }

  async mutedIds(client: PoolClient, me: string): Promise<string[]> {
    const result = await client.query<{ id: string }>(
      'SELECT muted_id AS id FROM app.mute WHERE muter_id = $1 ORDER BY created_at DESC LIMIT 100',
      [me],
    );
    return result.rows.map((row) => row.id);
  }
}
