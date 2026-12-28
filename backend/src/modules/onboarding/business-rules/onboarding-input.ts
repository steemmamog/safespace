import { BadRequestException } from '@nestjs/common';
import { isReservedNickname, nicknameHasContactInfo } from '../../platform/public-interface/index.js';

const refuse = (code: string, message: string) => new BadRequestException({ code, message });

export function parseNickname(body: unknown): string {
  const value = (body as { nickname?: unknown } | null)?.nickname;
  const nickname = typeof value === 'string' ? value.trim() : '';
  if (!/^[A-Za-z0-9_]{3,20}$/.test(nickname)) {
    throw refuse('invalid_nickname', 'Use 3 to 20 letters, numbers or underscores.');
  }
  if (isReservedNickname(nickname)) {
    throw refuse('nickname_reserved', 'That nickname is not available.');
  }
  if (nicknameHasContactInfo(nickname)) {
    throw refuse('nickname_contact_info', 'Leave phone numbers and app names out of your nickname.');
  }
  return nickname;
}

export function parseTopics(body: unknown): string[] {
  const value = (body as { topics?: unknown } | null)?.topics;
  const valid =
    Array.isArray(value) && value.length <= 50 && value.every((v) => typeof v === 'string');
  const slugs = valid ? [...new Set(value as string[])] : [];
  if (slugs.length < 3) throw refuse('invalid_topics', 'Pick at least 3 topics.');
  return slugs;
}
