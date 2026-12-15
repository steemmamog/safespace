import { Logger } from '@nestjs/common';
import type { ConfigService } from '@nestjs/config';
import pg from 'pg';
import type { Pool } from 'pg';
import type { AppConfig } from '../configuration/configuration.js';

// The roles' own statement_timeout and lock_timeout (database/roles-and-permissions)
// stay the single source of truth. This is only a safety net for when the database
// stops answering at all, so it is a little longer than the role's limit.
const QUERY_TIMEOUT_MS: Record<string, number> = {
  orchestrator_rw: 150_000, // role limit: 2 minutes (the purge)
};
const DEFAULT_QUERY_TIMEOUT_MS = 15_000; // role limit: 10 seconds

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
    query_timeout: QUERY_TIMEOUT_MS[user] ?? DEFAULT_QUERY_TIMEOUT_MS,
    idle_in_transaction_session_timeout: 30_000,
    keepAlive: true,
  });
  // Without this handler, a dropped idle connection crashes the process.
  pool.on('error', (error) => new Logger(`Pool ${user}`).error(error.message));
  return pool;
}