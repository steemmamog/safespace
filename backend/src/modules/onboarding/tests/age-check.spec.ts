import { BadRequestException } from '@nestjs/common';
import { isAtLeast18, parseBirthDate } from '../business-rules/age-check.js';

const at = (iso: string) => new Date(`${iso}T12:00:00Z`);
const birth = (iso: string) => parseBirthDate({ birthDate: iso });

describe('parseBirthDate', () => {
  it('accepts a real date', () => {
    expect(birth('2001-03-09')).toEqual({ year: 2001, month: 3, day: 9 });
  });

  it.each([
    undefined, null, 5, {}, '', '2001-3-9', '09/03/2001', '2001-02-30', '2001-13-01',
    '2001-00-10', '1899-12-31', '2999-01-01', '2001-03-09T00:00:00Z',
  ])('refuses %j', (value) => {
    expect(() => parseBirthDate({ birthDate: value })).toThrow(BadRequestException);
  });

  it('refuses a missing body', () => {
    expect(() => parseBirthDate(undefined)).toThrow(BadRequestException);
    expect(() => parseBirthDate('2001-03-09')).toThrow(BadRequestException);
  });
});

describe('isAtLeast18', () => {
  it('is false the day before the 18th birthday and true on it', () => {
    expect(isAtLeast18(birth('2008-12-16'), at('2026-12-15'))).toBe(false);
    expect(isAtLeast18(birth('2008-12-15'), at('2026-12-15'))).toBe(true);
  });

  it('handles a 29 February birthday', () => {
    expect(isAtLeast18(birth('2008-02-29'), at('2026-02-28'))).toBe(false);
    expect(isAtLeast18(birth('2008-02-29'), at('2026-03-01'))).toBe(true);
  });

  it('is true for adults and false for children', () => {
    expect(isAtLeast18(birth('1990-06-01'), at('2026-12-15'))).toBe(true);
    expect(isAtLeast18(birth('2015-06-01'), at('2026-12-15'))).toBe(false);
  });
});
