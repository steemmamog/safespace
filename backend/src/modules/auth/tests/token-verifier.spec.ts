import { TokenVerificationError, TokenVerificationErrorReason as Reason } from '@clerk/backend/errors';
import { isBadToken } from '../business-rules/token-verifier.js';

const failure = (reason: string) => new TokenVerificationError({ reason, message: 'x' });

describe('bad token or Clerk outage', () => {
  it('treats token problems as a bad token', () => {
    expect(isBadToken(failure(Reason.TokenExpired))).toBe(true);
    expect(isBadToken(failure(Reason.TokenInvalidSignature))).toBe(true);
  });

  it('does not sign people out when Clerk cannot be reached', () => {
    expect(isBadToken(failure(Reason.RemoteJWKFailedToLoad))).toBe(false);
    expect(isBadToken(failure(Reason.InvalidSecretKey))).toBe(false);
    expect(isBadToken(new TypeError('fetch failed'))).toBe(false);
  });
});
