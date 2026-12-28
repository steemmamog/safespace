import { findGoogleSubject } from '../business-rules/google-identity.js';

const google = (extra = {}) => ({
  provider: 'google',
  providerUserId: '1234567890',
  verification: { status: 'verified' },
  ...extra,
});

describe('findGoogleSubject', () => {
  it('returns the id of a verified Google account', () => {
    expect(findGoogleSubject({ externalAccounts: [google()] })).toBe('1234567890');
    expect(findGoogleSubject({ externalAccounts: [google({ provider: 'oauth_google' })] })).toBe('1234567890');
  });

  it('ignores other providers, unverified accounts and missing ids', () => {
    expect(findGoogleSubject({ externalAccounts: [google({ provider: 'github' })] })).toBeNull();
    expect(findGoogleSubject({ externalAccounts: [google({ verification: { status: 'unverified' } })] })).toBeNull();
    expect(findGoogleSubject({ externalAccounts: [google({ providerUserId: '' })] })).toBeNull();
    expect(findGoogleSubject({ externalAccounts: [] })).toBeNull();
    expect(findGoogleSubject({})).toBeNull();
  });
});
