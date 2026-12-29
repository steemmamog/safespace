import { Body, Controller, Delete, Get, HttpCode, Param, Patch, Post, Req, UnauthorizedException, UseGuards } from '@nestjs/common';
import { ClerkGuard, type AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { CommentService } from '../business-rules/comment-service.js';

function authOf(request: AuthenticatedRequest) {
  if (!request.auth) throw new UnauthorizedException();
  return request.auth;
}

@Controller()
@UseGuards(ClerkGuard)
export class CommentController {
  constructor(private readonly service: CommentService) {}

  @Get('posts/:id/comments')
  list(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.service.list(authOf(r), id); }

  // Body: { "body": "...", "replyTo": "comment id" }
  @Post('posts/:id/comments')
  create(@Req() r: AuthenticatedRequest, @Param('id') id: string, @Body() body: unknown) {
    return this.service.create(authOf(r), id, body);
  }

  @Patch('comments/:id') @HttpCode(204)
  edit(@Req() r: AuthenticatedRequest, @Param('id') id: string, @Body() body: unknown) {
    return this.service.edit(authOf(r), id, body);
  }

  @Delete('comments/:id') @HttpCode(204)
  delete(@Req() r: AuthenticatedRequest, @Param('id') id: string) { return this.service.delete(authOf(r), id); }
}
