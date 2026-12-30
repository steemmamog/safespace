import { Body, Controller, Delete, HttpCode, Param, Put, Req, UnauthorizedException, UseGuards } from '@nestjs/common';
import { ClerkGuard, type AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { ReactionService } from '../business-rules/reaction-service.js';

function authOf(request: AuthenticatedRequest) {
  if (!request.auth) throw new UnauthorizedException();
  return request.auth;
}

// Body for PUT: { "type": "heart" }
@Controller()
@UseGuards(ClerkGuard)
export class ReactionController {
  constructor(private readonly service: ReactionService) {}

  @Put('posts/:id/reaction') @HttpCode(204)
  setPost(@Req() r: AuthenticatedRequest, @Param('id') id: string, @Body() body: unknown) {
    return this.service.set(authOf(r), 'post', id, body);
  }

  @Delete('posts/:id/reaction') @HttpCode(204)
  removePost(@Req() r: AuthenticatedRequest, @Param('id') id: string) {
    return this.service.remove(authOf(r), 'post', id);
  }

  @Put('comments/:id/reaction') @HttpCode(204)
  setComment(@Req() r: AuthenticatedRequest, @Param('id') id: string, @Body() body: unknown) {
    return this.service.set(authOf(r), 'comment', id, body);
  }

  @Delete('comments/:id/reaction') @HttpCode(204)
  removeComment(@Req() r: AuthenticatedRequest, @Param('id') id: string) {
    return this.service.remove(authOf(r), 'comment', id);
  }
}
