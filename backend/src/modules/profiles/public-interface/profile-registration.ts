import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';
import { ProfileQueries } from '../database-access/profile-queries.js';

@Injectable()
export class ProfileRegistration {
  constructor(private readonly queries: ProfileQueries) {}

  // Runs inside the caller's transaction. Returns the new profile's internal id.
  createEmpty(client: PoolClient): Promise<string> {
    return this.queries.createEmpty(client);
  }
}
