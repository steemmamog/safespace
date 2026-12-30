import { encodeCursor, parseCursor } from '../business-rules/cursor.js';
import { mix } from '../business-rules/mix.js';

const many = (name: string) => Array.from({ length: 21 }, (_, i) => `${name}${i}`);

describe('feed', () => {
  it('takes 10, 6 and 4, keeping each lane in order', () => {
    const { items, hasMore } = mix({ following: many('f'), topics: many('t'), discover: many('d') });
    const from = (lane: string) => items.filter((i) => i.lane === lane).map((i) => i.item);
    expect([from('following').length, from('topics').length, from('discover').length]).toEqual([10, 6, 4]);
    expect(from('topics')).toEqual(many('t').slice(0, 6));
    expect(hasMore).toBe(true);
  });

  it('fills a shortfall from the other lanes', () => {
    const { items, hasMore } = mix({ following: [], topics: many('t'), discover: ['d'] });
    expect(items).toHaveLength(20);
    expect(hasMore).toBe(true);
    expect(mix({ following: ['f'], topics: [], discover: [] }).hasMore).toBe(false);
  });

  it('accepts its own cursor and refuses a changed one', () => {
    const at = { following: { sortAt: '2026-12-29T10:00:00.123456Z', publicId: '11111111-1111-1111-1111-111111111111' } };
    expect(parseCursor(encodeCursor(at))).toEqual(at);
    expect(() => parseCursor('nonsense')).toThrow();
    expect(() => parseCursor(encodeCursor({ following: { ...at.following, sortAt: '2026-02-30T10:00:00.000000Z' } }))).toThrow();
  });
});
