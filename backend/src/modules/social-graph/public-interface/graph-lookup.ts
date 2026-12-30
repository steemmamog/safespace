import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';

@Injectable()
export class GraphLookup {
  // Everyone on either side of a block with me.
  async blockedWith(client: PoolClient, me: string): Promise<string[]> {
    const result = await client.query<{ id: string }>(
      `SELECT blocked_id AS id FROM app.block WHERE blocker_id = $1
       UNION SELECT blocker_id FROM app.block WHERE blocked_id = $1`,
      [me],
    );
    return result.rows.map((row) => row.id);
  }

  async following(client: PoolClient, me: string): Promise<string[]> {
    const result = await client.query<{ id: string }>(
      'SELECT followed_id AS id FROM app.follow WHERE follower_id = $1',
      [me],
    );
    return result.rows.map((row) => row.id);
  }

  async mutedBy(client: PoolClient, me: string): Promise<string[]> {
    const result = await client.query<{ id: string }>(
      'SELECT muted_id AS id FROM app.mute WHERE muter_id = $1',
      [me],
    );
    return result.rows.map((row) => row.id);
  }
}
