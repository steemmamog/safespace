import { BadRequestException, ConflictException } from '@nestjs/common';
import { textHasContactInfo } from '../../platform/public-interface/index.js';

export const AVATAR_COUNT = 12; // avatar ids 0 to 11

export interface ProfileChanges {
  bio?: string | null;
  avatarId?: number;
  discoverable?: boolean;
}

const invalid = (message: string) => new BadRequestException({ code: 'invalid_profile', message });

export function parseProfileChanges(body: unknown): ProfileChanges {
  const input = (body ?? {}) as Record<string, unknown>;
  const changes: ProfileChanges = {};

  if (input.bio !== undefined) {
    if (input.bio !== null && typeof input.bio !== 'string') throw invalid('Your bio must be text.');
    const bio = (input.bio ?? '').trim();
    // Control characters other than a new line are not allowed.
    if ([...bio].length > 160 || /[^\P{Cc}\n]/u.test(bio)) {
      throw invalid('Your bio can be up to 160 characters.');
    }
    // A warning, not a ban: the person can send it again to confirm.
    if (input.confirmContactInfo !== true && textHasContactInfo(bio)) {
      throw new ConflictException({
        code: 'contact_info_warning',
        message: 'Your bio seems to include contact details. Everyone can see it.',
      });
    }
    changes.bio = bio || null;
  }
  if (input.avatarId !== undefined) {
    const id = input.avatarId;
    if (typeof id !== 'number' || !Number.isInteger(id) || id < 0 || id >= AVATAR_COUNT) {
      throw invalid('That avatar does not exist.');
    }
    changes.avatarId = id;
  }
  if (input.discoverable !== undefined) {
    if (typeof input.discoverable !== 'boolean') throw invalid('discoverable must be true or false.');
    changes.discoverable = input.discoverable;
  }
  if (Object.keys(changes).length === 0) throw invalid('There is nothing to change.');
  return changes;
}
