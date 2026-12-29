import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/public-interface/index.js';
import { PlatformModule } from '../platform/public-interface/index.js';
import { ProfileService } from './business-rules/profile-service.js';
import { DirectoryQueries } from './database-access/directory-queries.js';
import { OwnProfileQueries } from './database-access/own-profile-queries.js';
import { ProfileQueries } from './database-access/profile-queries.js';
import { ProfileController } from './http-endpoints/profile.controller.js';
import { ProfileRegistration } from './public-interface/profile-registration.js';

@Module({
  imports: [PlatformModule, AuthModule],
  controllers: [ProfileController],
  providers: [ProfileQueries, OwnProfileQueries, DirectoryQueries, ProfileService, ProfileRegistration],
  exports: [ProfileRegistration, DirectoryQueries],
})
export class ProfilesModule {}
