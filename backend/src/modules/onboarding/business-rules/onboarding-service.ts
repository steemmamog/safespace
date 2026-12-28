import { ForbiddenException, Injectable } from '@nestjs/common';
import { AccountRegistration, type AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { isUniqueViolation, OrchestratorDatabase } from '../../platform/public-interface/index.js';
import { ProfileRegistration } from '../../profiles/public-interface/index.js';
import { isAtLeast18, parseBirthDate } from './age-check.js';

type Outcome = 'blocked' | 'under_age' | 'created';
type Auth = NonNullable<AuthenticatedRequest['auth']>;

@Injectable()
export class OnboardingService {
  constructor(
    private readonly database: OrchestratorDatabase,
    private readonly registration: AccountRegistration,
    private readonly profiles: ProfileRegistration,
  ) {}

  async start(auth: Auth, body: unknown, now: Date = new Date()): Promise<{ registered: true }> {
    // Calling this twice is harmless.
    if (auth.account) return { registered: true };

    // Cheap checks first, and the call to Clerk before any transaction is open.
    const birth = parseBirthDate(body);
    const googleSubHash = await this.registration.googleSubHash(auth.clerkUserId);

    let outcome: Outcome;
    try {
      outcome = await this.database.run(async (client) => {
        // The ban check comes first, so lying about the birthday on a second try fails.
        if (await this.registration.isBlocked(client, googleSubHash)) return 'blocked';
        if (!isAtLeast18(birth, now)) {
          await this.registration.recordUnderAge(client, googleSubHash);
          return 'under_age';
        }
        const profileId = await this.profiles.createEmpty(client);
        await this.registration.createAccount(client, {
          profileId,
          googleSubHash,
          clerkUserId: auth.clerkUserId,
        });
        return 'created';
      });
    } catch (error) {
      // Two requests at once: the other one won, so this person is registered.
      if (isUniqueViolation(error) && (await this.registration.isRegistered(auth.clerkUserId))) {
        return { registered: true };
      }
      throw error;
    }

    // Refused only after the transaction has committed, or the under-18 entry
    // would be rolled back with it.
    if (outcome === 'blocked') {
      throw new ForbiddenException({
        code: 'not_eligible',
        message: "You can't sign up with this account.",
      });
    }
    if (outcome === 'under_age') {
      throw new ForbiddenException({
        code: 'under_age',
        message: 'You must be 18 or older to use safespace.',
      });
    }
    return { registered: true };
  }
}
