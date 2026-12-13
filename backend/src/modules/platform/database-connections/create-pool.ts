import { Logger } from '@nestjs/common';
import type { ConfigService } from '@nestjs/config';
import pg from 'pg';
import type { Pool } from 'pg';
import type { AppConfig } from '../configuration/configuration.js';

export function createPool(
  config: ConfigService<AppConfig, true>,
  user: string,
  password: string,
  max: number,
): Pool {
  const pool = new pg.Pool({
    host: config.get('DATABASE_HOST', { infer: true }),
    port: config.get('DATABASE_PORT', { infer: true }),
    database: config.get('DATABASE_NAME', { infer: true }),
    user,
    password,
    max,
    connectionTimeoutMillis: 5000,
  });
  // Without this handler, a dropped idle connection crashes the process.
  pool.on('error', (error) => new Logger(`Pool ${user}`).error(error.message));
  return pool;
}
