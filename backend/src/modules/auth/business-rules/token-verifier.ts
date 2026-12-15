import { verifyToken } from '@clerk/backend';
import { TokenVerificationError, TokenVerificationErrorReason as Reason } from '@clerk/backend/errors';
import { Injectable, Logger, ServiceUnavailableException, UnauthorizedException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type { AppConfig } from '../../platform/public-interface/index.js';

const CLERK_TIMEOUT_MS = 8000;

// Reasons that mean the token itself is bad. Anything else is our side or Clerk's.
const BAD_TOKEN = new Set<string>([
  Reason.TokenExpired,
  Reason.TokenInvalid,
  Reason.TokenInvalidAlgorithm,
  Reason.TokenInvalidAuthorizedParties,
  Reason.TokenInvalidIssuer,
  Reason.TokenInvalidSignature,
  Reason.TokenNotActiveYet,
  Reason.TokenIatInTheFuture,
  Reason.TokenVerificationFailed,
  Reason.JWKKidMismatch,
]);

export function isBadToken(error: unknown): boolean {
  return error instanceof TokenVerificationError && BAD_TOKEN.has(error.reason);
}

function withTimeout<T>(promise: Promise<T>, ms: number): Promise<T> {
  let timer: NodeJS.Timeout | undefined;
  const timeout = new Promise<never>((_, reject) => {
    timer = setTimeout(() => reject(new Error('Clerk did not answer in time')), ms);
  });
  return Promise.race([promise, timeout]).finally(() => clearTimeout(timer));
}

@Injectable()
export class TokenVerifier {
  private readonly logger = new Logger(TokenVerifier.name);
  private readonly secretKey: string;
  private readonly authorizedParties: string[];

  constructor(config: ConfigService<AppConfig, true>) {
    this.secretKey = config.get('CLERK_SECRET_KEY', { infer: true });
    // The web addresses allowed to send us tokens.
    this.authorizedParties = (
      config.get('CLERK_AUTHORIZED_PARTIES', { infer: true }) || 'http://localhost:3000'
    )
      .split(',')
      .map((party) => party.trim())
      .filter(Boolean);
  }

  // Returns the Clerk user id. 401 for a bad token, 503 if we cannot check it.
  async verify(token: string): Promise<string> {
    let claims: Awaited<ReturnType<typeof verifyToken>>;
    try {
      claims = await withTimeout(
        verifyToken(token, { secretKey: this.secretKey }),
        CLERK_TIMEOUT_MS,
      );
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      if (isBadToken(error)) {
        this.logger.warn(message);
        throw new UnauthorizedException();
      }
      this.logger.error(`Cannot verify tokens: ${message}`);
      throw new ServiceUnavailableException();
    }
    // Browser tokens name their website in azp. Phone app tokens have none.
    if (claims.azp && !this.authorizedParties.includes(claims.azp)) {
      this.logger.warn(`Token from an unknown website: ${claims.azp}`);
      throw new UnauthorizedException();
    }
    if (!claims.sub) {
      throw new UnauthorizedException();
    }
    return claims.sub;
  }
}
