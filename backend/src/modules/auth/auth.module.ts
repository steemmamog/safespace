import { Module } from '@nestjs/common';
import { IdentityHasher } from './business-rules/identity-hasher.js';
import { TokenVerifier } from './business-rules/token-verifier.js';
import { AccountQueries } from './database-access/account-queries.js';
import { IdentityDatabase } from './database-access/identity-database.js';
import { ClerkGuard } from './public-interface/clerk.guard.js';
import { MeController } from './public-interface/me.controller.js';

@Module({
  controllers: [MeController],
  providers: [IdentityDatabase, AccountQueries, IdentityHasher, TokenVerifier, ClerkGuard],
  // Modules that use the guard also need what it depends on.
  exports: [ClerkGuard, TokenVerifier, IdentityHasher, AccountQueries],
})
export class AuthModule {}
