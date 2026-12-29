import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { validateEnv } from './modules/platform/configuration/configuration.js';
import { PlatformModule } from './modules/platform/public-interface/index.js';
import { AuthModule } from './modules/auth/public-interface/index.js';
import { OnboardingModule } from './modules/onboarding/onboarding.module.js';
import { ContentModule } from './modules/content/content.module.js';
import { SocialGraphModule } from './modules/social-graph/social-graph.module.js';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true, validate: validateEnv }),
    PlatformModule,
    AuthModule,
    OnboardingModule,
    ContentModule,
    SocialGraphModule,
  ],
})
export class AppModule {}
