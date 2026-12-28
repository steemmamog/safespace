import { BadRequestException } from '@nestjs/common';

export interface BirthDate {
  year: number;
  month: number; // 1 to 12
  day: number;
}

const INVALID = {
  code: 'invalid_birth_date',
  message: 'Enter your date of birth as YYYY-MM-DD.',
};

// The date is used for this one check and is never stored or logged.
export function parseBirthDate(body: unknown): BirthDate {
  const value = (body as { birthDate?: unknown } | null)?.birthDate;
  const match = typeof value === 'string' ? /^(\d{4})-(\d{2})-(\d{2})$/.exec(value) : null;
  if (!match) throw new BadRequestException(INVALID);

  const [year, month, day] = [Number(match[1]), Number(match[2]), Number(match[3])];
  const date = new Date(Date.UTC(year, month - 1, day));
  const isRealDate =
    date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === day;
  if (!isRealDate || year < 1900 || date.getTime() > Date.now()) {
    throw new BadRequestException(INVALID);
  }
  return { year, month, day };
}

// Uses today's date in UTC, so someone turning 18 today in a timezone ahead of
// UTC may have to wait a few hours. That errs on the safe side.
export function isAtLeast18(birth: BirthDate, now: Date): boolean {
  const eighteenth = Date.UTC(birth.year + 18, birth.month - 1, birth.day);
  const today = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate());
  // A 29 February birthday becomes 1 March in years without one.
  return eighteenth <= today;
}
