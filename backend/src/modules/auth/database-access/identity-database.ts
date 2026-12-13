import { Injectable, type OnApplicationShutdown } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import {
  createPool,
  runInTransaction,
  type AppConfig,
  type Work,
} from '../../platform/public-interface/index.js';

// identity_rw: private to the auth module.
@Injectable()
export class IdentityDatabase implements OnApplicationShutdown {
  private readonly pool;

  constructor(config: ConfigService<AppConfig, true>) {
    const password = config.get('IDENTITY_DB_PASSWORD', { infer: true });
    this.pool = createPool(config, 'identity_rw', password, 5);
  }

  run<T>(work: Work<T>): Promise<T> {
    return runInTransaction(this.pool, work);
  }

  async onApplicationShutdown(): Promise<void> {
    await this.pool.end();
  }
}
