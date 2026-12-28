import { parseProfileChanges } from '../business-rules/profile-input.js';

describe('parseProfileChanges', () => {
  it('accepts good changes and clears an empty bio', () => {
    expect(parseProfileChanges({ bio: '  ', avatarId: 3 })).toEqual({ bio: null, avatarId: 3 });
  });

  it.each(['me@mail.com', 'call 0801 234 5678', 'ig: @sunny_day', 'see www.site.com'])(
    'warns about %s until confirmed',
    (bio) => {
      expect(() => parseProfileChanges({ bio })).toThrow('contact');
      expect(parseProfileChanges({ bio, confirmContactInfo: true })).toEqual({ bio });
    },
  );

  it.each([{}, { avatarId: 12 }, { avatarId: '1' }, { discoverable: 'no' }, { bio: 'x'.repeat(161) }])(
    'refuses %j',
    (body) => {
      expect(() => parseProfileChanges(body)).toThrow();
    },
  );
});
