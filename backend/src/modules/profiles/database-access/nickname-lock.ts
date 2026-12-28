import type { PoolClient } from 'pg';

// Makes writes that involve the same name wait for each other, so nobody can grab
// a name in the moment before its reservation is committed. Sorted to avoid deadlocks.
export async function lockNicknames(client: PoolClient, names: string[]): Promise<void> {
  for (const name of [...new Set(names.map((n) => n.toLowerCase()))].sort()) {
    await client.query('SELECT pg_advisory_xact_lock(hashtext($1))', [name]);
  }
}
