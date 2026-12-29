import { parseComment } from '../business-rules/comment-input.js';
import { threadIdOf } from '../business-rules/present-posts.js';

describe('comments', () => {
  it('checks the text and the reply id', () => {
    expect(parseComment({ body: ' hi ' })).toEqual({ text: 'hi', replyTo: null });
    expect(() => parseComment({ body: 'x'.repeat(2001) })).toThrow();
    expect(() => parseComment({ body: 'hi', replyTo: 'nope' })).toThrow();
    expect(() => parseComment({ body: 'mail me@x.com' })).toThrow('contact');
  });

  it('gives a plain repost the thread of the original', () => {
    const row = { id: '2', quotedId: '1', isQuote: true, body: '' };
    expect(threadIdOf(row as never)).toBe('1');
    expect(threadIdOf({ ...row, body: 'my take' } as never)).toBe('2');
  });
});
