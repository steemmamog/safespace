import { Logger } from '@nestjs/common';
import type { Pool, PoolClient } from 'pg';

export type Work<T> = (client: PoolClient) => Promise<T>;

const logger = new Logger('Transaction');

// Every query inside `work` must use the client it is given, never the pool.
export async function runInTransaction<T>(
  pool: Pool,
  work: Work<T>,
  profileId?: string,
): Promise<T> {
  const client = await pool.connect();
  let broken = false;
  // The pool's error handler does not cover a connection while it is checked out.
  const onError = (error: Error) => {
    broken = true;
    logger.error(error.message);
  };
  client.on('error', onError);
  try {
    await client.query('BEGIN');
    if (profileId !== undefined) {
      // true = this transaction only, so it cannot leak to the next request.
      await client.query("SELECT set_config('app.profile_id', $1, true)", [profileId]);
    }
    const result = await work(client);
    const commit = await client.query('COMMIT');
    // PostgreSQL answers ROLLBACK if a query failed and the error was swallowed.
    if (commit.command !== 'COMMIT') {
      throw new Error('Transaction was rolled back');
    }
    return result;
  } catch (error) {
    // After a client-side timeout the query is still running, so drop the connection.
    if (error instanceof Error && error.message === 'Query read timeout') {
      broken = true;
    }
    if (!broken) {
      await client.query('ROLLBACK').catch(() => {
        broken = true;
      });
    }
    throw error;
  } finally {
    client.removeListener('error', onError);
    client.release(broken);
  }
}
