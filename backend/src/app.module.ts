import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { validateEnv } from './modules/platform/configuration/configuration.js';
import { PlatformModule } from './modules/platform/public-interface/index.js';
import { AuthModule } from './modules/auth/public-interface/index.js';

@Module({
  imports: [ConfigModule.forRoot({ isGlobal: true, validate: validateEnv }), PlatformModule, AuthModule],
})
export class AppModule {}
