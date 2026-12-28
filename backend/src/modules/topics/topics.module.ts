import { Module } from '@nestjs/common';
import { PlatformModule } from '../platform/public-interface/index.js';
import { TopicQueries } from './database-access/topic-queries.js';
import { TopicsController } from './http-endpoints/topics.controller.js';
import { TopicCatalog } from './public-interface/topic-catalog.js';

@Module({
  imports: [PlatformModule],
  controllers: [TopicsController],
  providers: [TopicQueries, TopicCatalog],
  exports: [TopicCatalog],
})
export class TopicsModule {}
