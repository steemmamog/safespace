import { BadRequestException } from '@nestjs/common';

// The position is the database code, 1 to 6. Only ever add to the end.
export const REACTIONS = ['heart', 'haha', 'support', 'helpful', 'relatable', 'sad'] as const;
export type ReactionCounts = Partial<Record<(typeof REACTIONS)[number], number>>;

export function parseReaction(body: unknown): number {
  const type = (body as { type?: unknown } | null)?.type;
  const code = REACTIONS.findIndex((name) => name === type) + 1;
  if (!code) throw new BadRequestException({ code: 'invalid_reaction', message: 'That reaction does not exist.' });
  return code;
}
