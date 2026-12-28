import { Module } from '@nestjs/common';
import { PlatformModule } from '../platform/public-interface/index.js';
import { ProfileQueries } from './database-access/profile-queries.js';
import { ProfileRegistration } from './public-interface/profile-registration.js';

@Module({
  imports: [PlatformModule],
  providers: [ProfileQueries, ProfileRegistration],
  exports: [ProfileRegistration],
})
export class ProfilesModule {}
