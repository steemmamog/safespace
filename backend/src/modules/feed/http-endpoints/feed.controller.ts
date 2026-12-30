import { Controller, Get, Query, Req, UnauthorizedException, UseGuards } from '@nestjs/common';
import { ClerkGuard, type AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { FeedService } from '../business-rules/feed-service.js';

@Controller('feed')
@UseGuards(ClerkGuard)
export class FeedController {
  constructor(private readonly service: FeedService) {}

  @Get()
  page(@Req() request: AuthenticatedRequest, @Query('cursor') cursor: unknown) {
    if (!request.auth) throw new UnauthorizedException();
    return this.service.page(request.auth, cursor);
  }
}
