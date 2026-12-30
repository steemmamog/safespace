import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/public-interface/index.js';
import { ContentModule } from '../content/public-interface/index.js';
import { FeedService } from './business-rules/feed-service.js';
import { FeedController } from './http-endpoints/feed.controller.js';

@Module({
  imports: [AuthModule, ContentModule],
  controllers: [FeedController],
  providers: [FeedService],
})
export class FeedModule {}
