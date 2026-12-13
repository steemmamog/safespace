import { Injectable, type OnApplicationShutdown } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type { Pool } from 'pg';
import type { AppConfig } from '../configuration/configuration.js';
import { createPool } from './create-pool.js';
import { runInTransaction, type Work } from './transaction.js';

// app_rw: what most modules use.
@Injectable()
export class Database implements OnApplicationShutdown {
  private readonly pool: Pool;

  constructor(config: ConfigService<AppConfig, true>) {
    const password = config.get('APP_DB_PASSWORD', { infer: true });
    this.pool = createPool(config, 'app_rw', password, 10);
  }

  asPerson<T>(profileId: string, work: Work<T>): Promise<T> {
    return runInTransaction(this.pool, work, profileId);
  }

  // Row-level-secured tables show nothing here.
  asNobody<T>(work: Work<T>): Promise<T> {
    return runInTransaction(this.pool, work);
  }

  async onApplicationShutdown(): Promise<void> {
    await this.pool.end();
  }
}
