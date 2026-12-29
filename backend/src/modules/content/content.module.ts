import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/public-interface/index.js';
import { PlatformModule } from '../platform/public-interface/index.js';
import { ProfilesModule } from '../profiles/public-interface/index.js';
import { SocialGraphModule } from '../social-graph/public-interface/index.js';
import { TopicsModule } from '../topics/public-interface/index.js';
import { CommentService } from './business-rules/comment-service.js';
import { CommentQueries } from './database-access/comment-queries.js';
import { CommentController } from './http-endpoints/comment.controller.js';
import { PostService } from './business-rules/post-service.js';
import { PostQueries } from './database-access/post-queries.js';
import { PostController } from './http-endpoints/post.controller.js';

@Module({
  imports: [PlatformModule, AuthModule, ProfilesModule, SocialGraphModule, TopicsModule],
  controllers: [PostController, CommentController],
  providers: [PostQueries, PostService, CommentQueries, CommentService],
})
export class ContentModule {}
