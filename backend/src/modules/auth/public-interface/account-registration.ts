import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';
import { GoogleIdentity } from '../business-rules/google-identity.js';
import { IdentityHasher } from '../business-rules/identity-hasher.js';
import { AccountQueries } from '../database-access/account-queries.js';
import { BanQueries } from '../database-access/ban-queries.js';

// What the onboarding module may do with the identity schema. The methods that
// take a `client` run inside the caller's transaction.
@Injectable()
export class AccountRegistration {
  constructor(
    private readonly google: GoogleIdentity,
    private readonly hasher: IdentityHasher,
    private readonly bans: BanQueries,
    private readonly accounts: AccountQueries,
  ) {}

  async googleSubHash(clerkUserId: string): Promise<Buffer> {
    return this.hasher.hash(await this.google.subjectOf(clerkUserId));
  }

  async isRegistered(clerkUserId: string): Promise<boolean> {
    return (await this.accounts.findByClerkHash(this.hasher.hash(clerkUserId))) !== null;
  }

  isBlocked(client: PoolClient, googleSubHash: Buffer): Promise<boolean> {
    return this.bans.isBlocked(client, googleSubHash);
  }

  recordUnderAge(client: PoolClient, googleSubHash: Buffer): Promise<void> {
    return this.bans.recordUnderAge(client, googleSubHash);
  }

  createAccount(
    client: PoolClient,
    input: { profileId: string; googleSubHash: Buffer; clerkUserId: string },
  ): Promise<void> {
    return this.accounts.createAccount(client, {
      profileId: input.profileId,
      googleSubHash: input.googleSubHash,
      clerkUserHash: this.hasher.hash(input.clerkUserId),
    });
  }
}
