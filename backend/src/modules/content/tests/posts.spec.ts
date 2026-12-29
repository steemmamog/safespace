import { parseText } from '../business-rules/post-input.js';
import { presentPosts } from '../business-rules/present-posts.js';

const row = (extra = {}) => ({
  id: '1', publicId: 'p', authorId: '1', createdAt: new Date(), topicId: 1,
  body: 'hi', isQuote: false, quotedId: null, archived: false, ...extra,
});
const context = {
  me: '1',
  hidden: new Set(['3']),
  authors: new Map([['1', { id: '1', publicId: 'u', nickname: 'A', bio: null, avatarId: 0 }]]),
  originals: new Map(),
  topics: new Map([[1, 'music']]),
};

describe('posts', () => {
  it('drops an empty repost of a missing post but keeps one with a comment', () => {
    expect(presentPosts([row({ isQuote: true, body: '' })], context)).toEqual([]);
    expect(presentPosts([row({ isQuote: true })], context)[0]).toMatchObject({ original: null });
  });

  it('never sends internal ids', () => {
    expect(JSON.stringify(presentPosts([row()], context))).not.toContain('authorId');
  });

  it('checks the text', () => {
    expect(parseText({}, false)).toBe('');
    expect(() => parseText({ body: '   ' }, true)).toThrow();
    expect(() => parseText({ body: 'x'.repeat(2501) }, true)).toThrow();
    expect(() => parseText({ body: 'mail me@x.com' }, true)).toThrow('contact');
  });
});
