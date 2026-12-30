import type { Lane } from '../../content/public-interface/index.js';

export const LANES: Lane[] = ['following', 'topics', 'discover'];
const PAGE = 20;
const QUOTA: Record<Lane, number> = { following: 10, topics: 6, discover: 4 };

// Takes each lane's share, lets the others fill a shortfall, then spreads them out.
export function mix<T>(lanes: Record<Lane, T[]>) {
  const take = LANES.map((lane) => Math.min(QUOTA[lane], lanes[lane].length));
  let room = PAGE - take.reduce((sum, n) => sum + n, 0);
  LANES.forEach((lane, i) => {
    const extra = Math.min(room, lanes[lane].length - take[i]!);
    take[i]! += extra;
    room -= extra;
  });
  const items = LANES.flatMap((lane, i) =>
    lanes[lane].slice(0, take[i]).map((item, n) => ({ item, lane, at: (n + 0.5) / take[i]! })),
  ).sort((a, b) => a.at - b.at);
  return { items, hasMore: LANES.some((lane, i) => lanes[lane].length > take[i]!) };
}
