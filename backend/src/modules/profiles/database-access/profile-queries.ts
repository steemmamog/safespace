import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';

@Injectable()
export class ProfileQueries {
  // The nickname stays empty until onboarding finishes. Every column has a default.
  async createEmpty(client: PoolClient): Promise<string> {
    const result = await client.query<{ id: string }>(
      'INSERT INTO app.profile DEFAULT VALUES RETURNING id',
    );
    const id = result.rows[0]?.id;
    if (!id) {
      throw new Error('Profile insert returned no id');
    }
    return id;
  }
}
