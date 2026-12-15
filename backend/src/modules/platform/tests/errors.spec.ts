import { NotFoundException } from '@nestjs/common';
import type { Pool } from 'pg';
import { bodyOf, statusOf } from '../errors/all-exceptions.filter.js';
import { runInTransaction } from '../database-connections/transaction.js';

const withCode = (code: string) => Object.assign(new Error('secret detail'), { code });

function fakePool(failOn?: string) {
  const calls: string[] = [];
  const client = {
    on: () => {},
    removeListener: () => {},
    release: (broken: boolean) => calls.push(`release:${broken}`),
    query: async (sql: string) => {
      calls.push(sql);
      if (sql === failOn) throw new Error('Query read timeout');
      return { command: sql };
    },
  };
  return { pool: { connect: async () => client } as unknown as Pool, calls };
}

describe('error responses', () => {
  it('maps failures to statuses', () => {
    expect(statusOf(withCode('ECONNREFUSED'))).toBe(503);
    expect(statusOf(withCode('57014'))).toBe(503);
    expect(statusOf(withCode('23505'))).toBe(409);
    expect(statusOf(withCode('42P01'))).toBe(500);
    expect(statusOf(new NotFoundException())).toBe(404);
  });

  it('never sends the internal message', () => {
    expect(JSON.stringify(bodyOf(withCode('42P01'), 500))).not.toContain('secret');
  });
});

describe('transactions', () => {
  it('commits and returns the connection', async () => {
    const { pool, calls } = fakePool();
    await runInTransaction(pool, async () => 1);
    expect(calls).toEqual(['BEGIN', 'COMMIT', 'release:false']);
  });

  it('rolls back when the work fails', async () => {
    const { pool, calls } = fakePool();
    const work = async () => {
      throw new Error('no');
    };
    await expect(runInTransaction(pool, work)).rejects.toThrow('no');
    expect(calls).toEqual(['BEGIN', 'ROLLBACK', 'release:false']);
  });

  it('drops the connection after a timeout', async () => {
    const { pool, calls } = fakePool('BEGIN');
    await expect(runInTransaction(pool, async () => 1)).rejects.toThrow('timeout');
    expect(calls).toEqual(['BEGIN', 'release:true']);
  });
});
