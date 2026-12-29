import { BadRequestException, ConflictException } from '@nestjs/common';
import { textHasContactInfo } from '../../platform/public-interface/index.js';

const invalid = (message: string) => new BadRequestException({ code: 'invalid_post', message });

// required = false is for a repost, where the comment is optional.
export function parseText(body: unknown, required: boolean): string {
  const input = (body ?? {}) as { body?: unknown; confirmContactInfo?: unknown };
  if (input.body !== undefined && typeof input.body !== 'string') throw invalid('A post must be text.');
  const text = (input.body ?? '').replaceAll('\r\n', '\n').trim();
  if (required && !text) throw invalid('Write something first.');
  if ([...text].length > 2500 || /[^\P{Cc}\n]/u.test(text)) {
    throw invalid('A post can be up to 2,500 characters.');
  }
  if (input.confirmContactInfo !== true && textHasContactInfo(text)) {
    throw new ConflictException({
      code: 'contact_info_warning',
      message: 'Your post seems to include contact details. Everyone can see it.',
    });
  }
  return text;
}

export function parseTopic(body: unknown): string {
  const topic = (body as { topic?: unknown } | null)?.topic;
  if (typeof topic !== 'string' || !topic) throw invalid('Pick a topic.');
  return topic;
}
