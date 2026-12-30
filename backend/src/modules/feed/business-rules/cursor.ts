import { BadRequestException } from '@nestjs/common';
import type { Positions } from '../../content/public-interface/index.js';
import { LANES } from './mix.js';

const TIME = /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{6}Z$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const invalid = () => new BadRequestException({ code: 'invalid_cursor', message: 'Reload your feed.' });

const realTime = (text: string) =>
  TIME.test(text) && !Number.isNaN(Date.parse(text)) && new Date(text).toISOString().slice(0, 19) === text.slice(0, 19);

export function encodeCursor(positions: Positions): string {
  return Buffer.from(JSON.stringify(positions)).toString('base64url');
}

// The cursor comes back from the client, so check every part of it.
export function parseCursor(cursor: unknown): Positions {
  if (cursor === undefined) return {};
  if (typeof cursor !== 'string' || cursor.length > 600) throw invalid();
  let data: unknown;
  try {
    data = JSON.parse(Buffer.from(cursor, 'base64url').toString());
  } catch {
    throw invalid();
  }
  if (typeof data !== 'object' || data === null) throw invalid();
  const positions: Positions = {};
  for (const lane of LANES) {
    const found = (data as Record<string, unknown>)[lane];
    if (found === undefined) continue;
    const { sortAt, publicId } = (found ?? {}) as { sortAt?: unknown; publicId?: unknown };
    if (typeof sortAt !== 'string' || typeof publicId !== 'string' || !realTime(sortAt) || !UUID.test(publicId)) {
      throw invalid();
    }
    positions[lane] = { sortAt, publicId };
  }
  return positions;
}
