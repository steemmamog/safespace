import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/public-interface/index.js';
import { PlatformModule } from '../platform/public-interface/index.js';
import { ProfilesModule } from '../profiles/public-interface/index.js';
import { SocialGraphModule } from '../social-graph/public-interface/index.js';
import { TopicsModule } from '../topics/public-interface/index.js';
import { PostService } from './business-rules/post-service.js';
import { PostQueries } from './database-access/post-queries.js';
import { PostController } from './http-endpoints/post.controller.js';

@Module({
  imports: [PlatformModule, AuthModule, ProfilesModule, SocialGraphModule, TopicsModule],
  controllers: [PostController],
  providers: [PostQueries, PostService],
})
export class ContentModule {}
