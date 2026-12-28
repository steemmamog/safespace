import { Module } from '@nestjs/common';
import { GoogleIdentity } from './business-rules/google-identity.js';
import { IdentityHasher } from './business-rules/identity-hasher.js';
import { TokenVerifier } from './business-rules/token-verifier.js';
import { AccountQueries } from './database-access/account-queries.js';
import { BanQueries } from './database-access/ban-queries.js';
import { IdentityDatabase } from './database-access/identity-database.js';
import { AccountRegistration } from './public-interface/account-registration.js';
import { ClerkGuard } from './public-interface/clerk.guard.js';
import { MeController } from './public-interface/me.controller.js';

@Module({
  controllers: [MeController],
  providers: [
    IdentityDatabase,
    AccountQueries,
    BanQueries,
    GoogleIdentity,
    IdentityHasher,
    TokenVerifier,
    ClerkGuard,
    AccountRegistration,
  ],
  // Modules that use the guard also need what it depends on.
  exports: [ClerkGuard, TokenVerifier, IdentityHasher, AccountQueries, AccountRegistration],
})
export class AuthModule {}
