import { ForbiddenException } from '@nestjs/common';
import { OnboardingService } from '../business-rules/onboarding-service.js';

const NOW = new Date('2026-12-15T12:00:00Z');
const auth = { clerkUserId: 'user_1', account: null };
const adult = { birthDate: '1995-05-05' };
const child = { birthDate: '2015-05-05' };

function setup(options: { blocked?: boolean; failWith?: unknown; registeredAfterFailure?: boolean } = {}) {
  const calls: string[] = [];
  const client = {};
  const database = {
    // Like the real runner: an error rolls everything back.
    run: async (work: (c: unknown) => Promise<unknown>) => {
      if (options.failWith) throw options.failWith;
      return work(client);
    },
  };
  const registration = {
    googleSubHash: async () => Buffer.alloc(32, 1),
    isBlocked: async () => options.blocked ?? false,
    recordUnderAge: async () => void calls.push('recordUnderAge'),
    createAccount: async () => void calls.push('createAccount'),
    isRegistered: async () => options.registeredAfterFailure ?? false,
  };
  const profiles = { createEmpty: async () => (calls.push('createProfile'), '7') };
  const service = new OnboardingService(database as never, registration as never, profiles as never);
  return { service, calls };
}

describe('OnboardingService', () => {
  it('creates the profile, then the account', async () => {
    const { service, calls } = setup();
    await expect(service.start(auth, adult, NOW)).resolves.toEqual({ registered: true });
    expect(calls).toEqual(['createProfile', 'createAccount']);
  });

  it('does nothing for someone who is already registered', async () => {
    const { service, calls } = setup();
    const registered = { clerkUserId: 'user_1', account: { profileId: '7', status: 1 } };
    await expect(service.start(registered, {}, NOW)).resolves.toEqual({ registered: true });
    expect(calls).toEqual([]);
  });

  it('records an under-18 entry and creates nothing', async () => {
    const { service, calls } = setup();
    await expect(service.start(auth, child, NOW)).rejects.toMatchObject({ response: { code: 'under_age' } });
    expect(calls).toEqual(['recordUnderAge']);
  });

  it('refuses a blocked person even with an adult birthday', async () => {
    const { service, calls } = setup({ blocked: true });
    await expect(service.start(auth, adult, NOW)).rejects.toBeInstanceOf(ForbiddenException);
    expect(calls).toEqual([]);
  });

  it('refuses a bad birthday before doing anything else', async () => {
    const { service, calls } = setup();
    await expect(service.start(auth, { birthDate: 'x' }, NOW)).rejects.toMatchObject({
      response: { code: 'invalid_birth_date' },
    });
    expect(calls).toEqual([]);
  });

  it('treats a lost race as success', async () => {
    const duplicate = Object.assign(new Error('duplicate'), { code: '23505' });
    const { service } = setup({ failWith: duplicate, registeredAfterFailure: true });
    await expect(service.start(auth, adult, NOW)).resolves.toEqual({ registered: true });
  });

  it('passes on a duplicate that is not a lost race', async () => {
    const duplicate = Object.assign(new Error('duplicate'), { code: '23505' });
    const { service } = setup({ failWith: duplicate, registeredAfterFailure: false });
    await expect(service.start(auth, adult, NOW)).rejects.toBe(duplicate);
  });
});
