import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/public-interface/index.js';
import { PlatformModule } from '../platform/public-interface/index.js';
import { ProfilesModule } from '../profiles/public-interface/index.js';
import { SocialGraphModule } from '../social-graph/public-interface/index.js';
import { TopicsModule } from '../topics/public-interface/index.js';
import { CommentService } from './business-rules/comment-service.js';
import { CommentQueries } from './database-access/comment-queries.js';
import { CommentController } from './http-endpoints/comment.controller.js';
import { ReactionService } from './business-rules/reaction-service.js';
import { ReactionQueries } from './database-access/reaction-queries.js';
import { ReactionController } from './http-endpoints/reaction.controller.js';
import { FeedQueries } from './database-access/feed-queries.js';
import { FeedPosts } from './public-interface/feed-posts.js';
import { PostService } from './business-rules/post-service.js';
import { PostQueries } from './database-access/post-queries.js';
import { PostController } from './http-endpoints/post.controller.js';

@Module({
  imports: [PlatformModule, AuthModule, ProfilesModule, SocialGraphModule, TopicsModule],
  controllers: [PostController, CommentController, ReactionController],
  providers: [PostQueries, PostService, CommentQueries, CommentService, ReactionQueries, ReactionService, FeedQueries, FeedPosts],
  exports: [FeedPosts],
})
export class ContentModule {}
