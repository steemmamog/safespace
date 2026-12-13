import { Injectable, type OnApplicationShutdown } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type { Pool } from 'pg';
import type { AppConfig } from '../configuration/configuration.js';
import { createPool } from './create-pool.js';
import { runInTransaction, type Work } from './transaction.js';

// orchestrator_rw sees every row. Only safety, account deletion,
// onboarding and scheduled jobs may inject this.
@Injectable()
export class OrchestratorDatabase implements OnApplicationShutdown {
  private readonly pool: Pool;

  constructor(config: ConfigService<AppConfig, true>) {
    const password = config.get('ORCHESTRATOR_DB_PASSWORD', { infer: true });
    this.pool = createPool(config, 'orchestrator_rw', password, 3);
  }

  run<T>(work: Work<T>): Promise<T> {
    return runInTransaction(this.pool, work);
  }

  async onApplicationShutdown(): Promise<void> {
    await this.pool.end();
  }
}
