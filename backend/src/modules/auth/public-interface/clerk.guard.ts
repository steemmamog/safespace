import {
  Injectable,
  UnauthorizedException,
  type CanActivate,
  type ExecutionContext,
} from '@nestjs/common';
import { IdentityHasher } from '../business-rules/identity-hasher.js';
import { TokenVerifier } from '../business-rules/token-verifier.js';
import { AccountQueries, type Account } from '../database-access/account-queries.js';

export interface AuthenticatedRequest {
  headers: { authorization?: string };
  auth?: { clerkUserId: string; account: Account | null };
}

// Proves who is signed in. `account` is null until onboarding creates one.
@Injectable()
export class ClerkGuard implements CanActivate {
  constructor(
    private readonly verifier: TokenVerifier,
    private readonly hasher: IdentityHasher,
    private readonly accounts: AccountQueries,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<AuthenticatedRequest>();
    const [scheme, token] = request.headers.authorization?.split(' ') ?? [];
    if (scheme !== 'Bearer' || !token) {
      throw new UnauthorizedException();
    }
    const clerkUserId = await this.verifier.verify(token);
    const account = await this.accounts.findByClerkHash(this.hasher.hash(clerkUserId));
    request.auth = { clerkUserId, account };
    return true;
  }
}
