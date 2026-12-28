import { parseNickname, parseTopics } from '../business-rules/onboarding-input.js';

describe('onboarding input', () => {
  it('accepts good input', () => {
    expect(parseNickname({ nickname: ' Sunny_Day ' })).toBe('Sunny_Day');
    expect(parseTopics({ topics: ['a', 'b', 'c', 'c'] })).toEqual(['a', 'b', 'c']);
  });

  it.each(['ab', 'has space', 'Ad_min', 'safespace_fan', 'call08012345678', 'my_whatsapp'])(
    'refuses the nickname %s',
    (nickname) => {
      expect(() => parseNickname({ nickname })).toThrow();
    },
  );

  it('refuses fewer than 3 different topics', () => {
    expect(() => parseTopics({ topics: ['a', 'a', 'b'] })).toThrow();
    expect(() => parseTopics(undefined)).toThrow();
  });
});
