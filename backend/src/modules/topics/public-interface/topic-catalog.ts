import { Injectable } from '@nestjs/common';
import type { PoolClient } from 'pg';
import { Database } from '../../platform/public-interface/index.js';
import { TopicQueries, type Topic } from '../database-access/topic-queries.js';

@Injectable()
export class TopicCatalog {
  constructor(
    private readonly database: Database,
    private readonly queries: TopicQueries,
  ) {}

  list(): Promise<Topic[]> {
    return this.database.asNobody((client) => this.queries.listActive(client));
  }

  slugsById(client: PoolClient): Promise<Map<number, string>> {
    return this.queries.slugsById(client);
  }

  activeIds(client: PoolClient, slugs: string[]): Promise<number[]> {
    return this.queries.activeIds(client, slugs);
  }
}
