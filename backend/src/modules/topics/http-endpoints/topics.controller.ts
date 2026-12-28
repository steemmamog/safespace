import { Controller, Get } from '@nestjs/common';
import { TopicCatalog } from '../public-interface/topic-catalog.js';

@Controller('topics')
export class TopicsController {
  constructor(private readonly catalog: TopicCatalog) {}

  @Get()
  async list() {
    return { topics: await this.catalog.list() };
  }
}
