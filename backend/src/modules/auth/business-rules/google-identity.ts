import { createClerkClient, type ClerkClient } from '@clerk/backend';
import { isClerkAPIResponseError } from '@clerk/backend/errors';
import {
  ForbiddenException,
  Injectable,
  Logger,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { withTimeout, type AppConfig } from '../../platform/public-interface/index.js';

const CLERK_TIMEOUT_MS = 8000;

interface ExternalAccountLike {
  provider: string;
  providerUserId?: string | null;
  verification?: { status?: string | null } | null;
}

// Google's own id for this person, from the Google account linked in Clerk.
export function findGoogleSubject(user: { externalAccounts?: ExternalAccountLike[] }): string | null {
  const google = (user.externalAccounts ?? []).find(
    (account) =>
      (account.provider === 'google' || account.provider === 'oauth_google') &&
      account.verification?.status === 'verified' &&
      Boolean(account.providerUserId),
  );
  return google?.providerUserId ?? null;
}

@Injectable()
export class GoogleIdentity {
  private readonly logger = new Logger(GoogleIdentity.name);
  private readonly clerk: ClerkClient;

  constructor(config: ConfigService<AppConfig, true>) {
    this.clerk = createClerkClient({ secretKey: config.get('CLERK_SECRET_KEY', { infer: true }) });
  }

  // 401 if Clerk has no such user, 503 if Clerk cannot be reached.
  async subjectOf(clerkUserId: string): Promise<string> {
    let user: Awaited<ReturnType<ClerkClient['users']['getUser']>>;
    try {
      user = await withTimeout(this.clerk.users.getUser(clerkUserId), CLERK_TIMEOUT_MS, 'Clerk');
    } catch (error) {
      if (isClerkAPIResponseError(error) && error.status === 404) {
        throw new UnauthorizedException();
      }
      this.logger.error(`Cannot read the user from Clerk: ${error instanceof Error ? error.message : String(error)}`);
      throw new ServiceUnavailableException();
    }
    const subject = findGoogleSubject(user);
    if (!subject) {
      throw new ForbiddenException({
        code: 'google_required',
        message: 'Please sign in with a Google account.',
      });
    }
    return subject;
  }
}
