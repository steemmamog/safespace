import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';

export interface Topic {
  slug: string;
  name: string;
}

@Injectable()
export class TopicQueries {
  async listActive(client: PoolClient): Promise<Topic[]> {
    const result = await client.query<Topic>(
      'SELECT slug, name FROM app.topic WHERE is_active ORDER BY sort_order, id',
    );
    return result.rows;
  }

  async slugsById(client: PoolClient): Promise<Map<number, string>> {
    const result = await client.query<{ id: number; slug: string }>("SELECT id, slug FROM app.topic");
    return new Map(result.rows.map((row) => [row.id, row.slug]));
  }

  async activeIds(client: PoolClient, slugs: string[]): Promise<number[]> {
    const result = await client.query<{ id: number }>(
      'SELECT id FROM app.topic WHERE is_active AND slug = ANY($1::text[])',
      [slugs],
    );
    return result.rows.map((row) => row.id);
  }
}
