import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/public-interface/index.js';
import { PlatformModule } from '../platform/public-interface/index.js';
import { ProfilesModule } from '../profiles/public-interface/index.js';
import { GraphService } from './business-rules/graph-service.js';
import { GraphQueries } from './database-access/graph-queries.js';
import { GraphController } from './http-endpoints/graph.controller.js';

@Module({
  imports: [PlatformModule, AuthModule, ProfilesModule],
  controllers: [GraphController],
  providers: [GraphQueries, GraphService],
})
export class SocialGraphModule {}
