import { Module } from '@nestjs/common';
import { ProfileQueries } from './database-access/profile-queries.js';
import { ProfileRegistration } from './public-interface/profile-registration.js';

@Module({
  providers: [ProfileQueries, ProfileRegistration],
  exports: [ProfileRegistration],
})
export class ProfilesModule {}
