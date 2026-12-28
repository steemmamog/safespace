import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';
import { IdentityDatabase } from './identity-database.js';

export interface Account {
  profileId: string;
  status: number; // 1 active, 2 deletion requested
}

@Injectable()
export class AccountQueries {
  constructor(private readonly database: IdentityDatabase) {}

  findByClerkHash(hash: Buffer): Promise<Account | null> {
    return this.database.run(async (client) => {
      const result = await client.query<Account>(
        `SELECT profile_id AS "profileId", status
           FROM identity.account
          WHERE clerk_user_hash = $1`,
        [hash],
      );
      return result.rows[0] ?? null;
    });
  }

  // Runs inside the caller's transaction, so the account and its profile
  // are created together or not at all.
  async createAccount(
    client: PoolClient,
    input: { profileId: string; googleSubHash: Buffer; clerkUserHash: Buffer },
  ): Promise<void> {
    await client.query(
      `INSERT INTO identity.account (profile_id, verified_at, google_sub_hash, clerk_user_hash)
       VALUES ($1, now(), $2, $3)`,
      [input.profileId, input.googleSubHash, input.clerkUserHash],
    );
  }
}
