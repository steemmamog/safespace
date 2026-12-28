import { Body, Controller, Get, Patch, Put, Req, UnauthorizedException, UseGuards } from '@nestjs/common';
import { ClerkGuard, type AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { ProfileService } from '../business-rules/profile-service.js';

function authOf(request: AuthenticatedRequest) {
  if (!request.auth) throw new UnauthorizedException();
  return request.auth;
}

@Controller('profiles/me')
@UseGuards(ClerkGuard)
export class ProfileController {
  constructor(private readonly service: ProfileService) {}

  @Get()
  me(@Req() request: AuthenticatedRequest) {
    return this.service.me(authOf(request));
  }

  @Patch()
  update(@Req() request: AuthenticatedRequest, @Body() body: unknown) {
    return this.service.update(authOf(request), body);
  }

  @Put('nickname')
  nickname(@Req() request: AuthenticatedRequest, @Body() body: unknown) {
    return this.service.changeNickname(authOf(request), body);
  }
}
