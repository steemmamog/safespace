import { Body, Controller, Delete, Get, HttpCode, Param, Patch, Post, Put, Req, UnauthorizedException, UseGuards } from '@nestjs/common';
import { ClerkGuard, type AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { PostService } from '../business-rules/post-service.js';

function authOf(request: AuthenticatedRequest) {
  if (!request.auth) throw new UnauthorizedException();
  return request.auth;
}

@Controller()
@UseGuards(ClerkGuard)
export class PostController {
  constructor(private readonly service: PostService) {}

  @Post('posts')
  create(@Req() r: AuthenticatedRequest, @Body() body: unknown) { return this.service.create(authOf(r), body); }

  @Get('posts')
  latest(@Req() r: AuthenticatedRequest) { return this.service.latest(authOf(r)); }

  @Get('posts/:id')
  get(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.service.get(authOf(r), id); }

  @Patch('posts/:id')
  edit(@Req() r: AuthenticatedRequest, @Param('id') id: string, @Body() body: unknown) {
    return this.service.edit(authOf(r), id, body);
  }

  @Delete('posts/:id') @HttpCode(204)
  delete(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.service.delete(authOf(r), id); }

  @Post('posts/:id/repost')
  repost(@Req() r: AuthenticatedRequest, @Param('id') id: string, @Body() body: unknown) {
    return this.service.repost(authOf(r), id, body);
  }

  @Delete('posts/:id/repost') @HttpCode(204)
  undoRepost(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.service.undoRepost(authOf(r), id); }

  @Put('posts/:id/archive') @HttpCode(204)
  archive(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.service.archive(authOf(r), id, true); }

  @Delete('posts/:id/archive') @HttpCode(204)
  unarchive(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.service.archive(authOf(r), id, false); }

  @Put('posts/:id/save') @HttpCode(204)
  save(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.service.save(authOf(r), id); }

  @Delete('posts/:id/save') @HttpCode(204)
  unsave(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.service.unsave(authOf(r), id); }

  @Get('users/:id/posts')
  byUser(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.service.byUser(authOf(r), id); }

  @Get('me/saved')
  saved(@Req() r: AuthenticatedRequest) { return this.service.mine(authOf(r), 'saved'); }

  @Get('me/archive')
  archived(@Req() r: AuthenticatedRequest) { return this.service.mine(authOf(r), 'archived'); }
}
