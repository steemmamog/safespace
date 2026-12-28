import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';

@Injectable()
export class BanQueries {
  // A ban, or an under-18 entry that has not expired yet.
  async isBlocked(client: PoolClient, googleSubHash: Buffer): Promise<boolean> {
    const result = await client.query(
      `SELECT 1
         FROM identity.banned_identity
        WHERE google_sub_hash = $1
          AND (expires_at IS NULL OR expires_at > now())`,
      [googleSubHash],
    );
    return result.rowCount === 1;
  }

  // 12 months, because we store no date of birth. Only an expired under-18
  // entry can be here (isBlocked came first), and a ban is never overwritten.
  async recordUnderAge(client: PoolClient, googleSubHash: Buffer): Promise<void> {
    await client.query(
      `INSERT INTO identity.banned_identity (google_sub_hash, reason, expires_at)
       VALUES ($1, 2, now() + interval '12 months')
       ON CONFLICT (google_sub_hash) DO UPDATE
          SET expires_at = EXCLUDED.expires_at
        WHERE identity.banned_identity.reason = 2`,
      [googleSubHash],
    );
  }
}
