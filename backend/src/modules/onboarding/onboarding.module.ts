import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/public-interface/index.js';
import { PlatformModule } from '../platform/public-interface/index.js';
import { ProfilesModule } from '../profiles/public-interface/index.js';
import { TopicsModule } from '../topics/public-interface/index.js';
import { OnboardingService } from './business-rules/onboarding-service.js';
import { OnboardingSteps } from './business-rules/onboarding-steps.js';
import { OnboardingController } from './http-endpoints/onboarding.controller.js';

@Module({
  imports: [PlatformModule, AuthModule, ProfilesModule, TopicsModule],
  controllers: [OnboardingController],
  providers: [OnboardingService, OnboardingSteps],
})
export class OnboardingModule {}
