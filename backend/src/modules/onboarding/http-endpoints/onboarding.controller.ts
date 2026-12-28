import { Body, Controller, Get, HttpCode, Post, Put, Req, UnauthorizedException, UseGuards } from '@nestjs/common';
import { ClerkGuard, type AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { OnboardingService } from '../business-rules/onboarding-service.js';
import { OnboardingSteps } from '../business-rules/onboarding-steps.js';

function authOf(request: AuthenticatedRequest) {
  if (!request.auth) throw new UnauthorizedException();
  return request.auth;
}

@Controller('onboarding')
@UseGuards(ClerkGuard)
export class OnboardingController {
  constructor(
    private readonly service: OnboardingService,
    private readonly steps: OnboardingSteps,
  ) {}

  // Body: { "birthDate": "YYYY-MM-DD" }
  @Post('start')
  @HttpCode(200)
  start(@Req() request: AuthenticatedRequest, @Body() body: unknown) {
    return this.service.start(authOf(request), body);
  }

  @Get('status')
  status(@Req() request: AuthenticatedRequest) {
    return this.steps.status(authOf(request));
  }

  // Body: { "nickname": "..." }
  @Put('nickname')
  nickname(@Req() request: AuthenticatedRequest, @Body() body: unknown) {
    return this.steps.setNickname(authOf(request), body);
  }

  // Body: { "topics": ["music", "games", "food"] }
  @Post('topics')
  @HttpCode(200)
  topics(@Req() request: AuthenticatedRequest, @Body() body: unknown) {
    return this.steps.finish(authOf(request), body);
  }
}
