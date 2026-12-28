import { BadRequestException } from '@nestjs/common';

export { parseNickname } from '../../profiles/public-interface/index.js';

export function parseTopics(body: unknown): string[] {
  const value = (body as { topics?: unknown } | null)?.topics;
  const valid =
    Array.isArray(value) && value.length <= 50 && value.every((v) => typeof v === 'string');
  const slugs = valid ? [...new Set(value as string[])] : [];
  if (slugs.length < 3) {
    throw new BadRequestException({ code: 'invalid_topics', message: 'Pick at least 3 topics.' });
  }
  return slugs;
}
