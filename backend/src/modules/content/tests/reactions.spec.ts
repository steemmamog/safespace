import { parseReaction } from '../business-rules/reaction-input.js';

describe('reactions', () => {
  it('turns a name into its code and refuses anything else', () => {
    expect(parseReaction({ type: 'heart' })).toBe(1);
    expect(parseReaction({ type: 'sad' })).toBe(6);
    expect(() => parseReaction({ type: 'angry' })).toThrow();
    expect(() => parseReaction(undefined)).toThrow();
  });
});
