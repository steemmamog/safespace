import { Injectable } from '@nestjs/common';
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
}
