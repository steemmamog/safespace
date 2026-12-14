import { verifyToken } from '@clerk/backend';
import { Injectable, Logger, UnauthorizedException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type { AppConfig } from '../../platform/public-interface/index.js';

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
    ).split(',');
  }

  // Returns the Clerk user id, or refuses the request.
  async verify(token: string): Promise<string> {
    try {
      const claims = await verifyToken(token, { secretKey: this.secretKey });
      // Browser tokens name their website in azp. Phone app tokens have none.
      if (claims.azp && !this.authorizedParties.includes(claims.azp)) {
        throw new Error(`Token from an unknown website: ${claims.azp}`);
      }
      return claims.sub;
    } catch (error) {
      this.logger.warn(error instanceof Error ? error.message : String(error));
      throw new UnauthorizedException();
    }
  }
}