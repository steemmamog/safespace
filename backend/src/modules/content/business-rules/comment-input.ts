import { BadRequestException, ConflictException } from '@nestjs/common';
import { textHasContactInfo } from '../../platform/public-interface/index.js';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const invalid = (message: string) => new BadRequestException({ code: 'invalid_comment', message });

export function parseComment(body: unknown): { text: string; replyTo: string | null } {
  const input = (body ?? {}) as { body?: unknown; replyTo?: unknown; confirmContactInfo?: unknown };
  if (typeof input.body !== 'string') throw invalid('A comment must be text.');
  const text = input.body.replaceAll('\r\n', '\n').trim();
  if (!text) throw invalid('Write something first.');
  if ([...text].length > 2000 || /[^\P{Cc}\n]/u.test(text)) {
    throw invalid('A comment can be up to 2,000 characters.');
  }
  const replyTo = input.replyTo ?? null;
  if (replyTo !== null && (typeof replyTo !== 'string' || !UUID.test(replyTo))) {
    throw invalid('That comment does not exist.');
  }
  if (input.confirmContactInfo !== true && textHasContactInfo(text)) {
    throw new ConflictException({
      code: 'contact_info_warning',
      message: 'Your comment seems to include contact details. Everyone can see it.',
    });
  }
  return { text, replyTo };
}
