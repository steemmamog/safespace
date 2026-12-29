import { Controller, Delete, Get, HttpCode, Param, Put, Req, UnauthorizedException, UseGuards } from '@nestjs/common';
import { ClerkGuard, type AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { GraphService, type Action } from '../business-rules/graph-service.js';

function authOf(request: AuthenticatedRequest) {
  if (!request.auth) throw new UnauthorizedException();
  return request.auth;
}

@Controller()
@UseGuards(ClerkGuard)
export class GraphController {
  constructor(private readonly service: GraphService) {}

  @Get('users/:id')
  view(@Req() request: AuthenticatedRequest, @Param('id') id: string) {
    return this.service.view(authOf(request), id);
  }

  @Get('blocks')
  blocks(@Req() request: AuthenticatedRequest) {
    return this.service.list(authOf(request), 'blocked');
  }

  @Get('mutes')
  mutes(@Req() request: AuthenticatedRequest) {
    return this.service.list(authOf(request), 'muted');
  }

  @Put('users/:id/follow') @HttpCode(204)
  follow(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.act(r, id, 'follow'); }

  @Delete('users/:id/follow') @HttpCode(204)
  unfollow(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.act(r, id, 'unfollow'); }

  @Put('users/:id/block') @HttpCode(204)
  block(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.act(r, id, 'block'); }

  @Delete('users/:id/block') @HttpCode(204)
  unblock(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.act(r, id, 'unblock'); }

  @Put('users/:id/mute') @HttpCode(204)
  mute(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.act(r, id, 'mute'); }

  @Delete('users/:id/mute') @HttpCode(204)
  unmute(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.act(r, id, 'unmute'); }

  private act(request: AuthenticatedRequest, id: string, action: Action) {
    return this.service.act(authOf(request), id, action);
  }
}
