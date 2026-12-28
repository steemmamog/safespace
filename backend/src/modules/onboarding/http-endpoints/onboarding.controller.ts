import { Body, Controller, HttpCode, Post, Req, UnauthorizedException, UseGuards } from '@nestjs/common';
import { ClerkGuard, type AuthenticatedRequest } from '../../auth/public-interface/index.js';
import { OnboardingService } from '../business-rules/onboarding-service.js';

@Controller('onboarding')
export class OnboardingController {
  constructor(private readonly service: OnboardingService) {}

  // Body: { "birthDate": "YYYY-MM-DD" }
  @Post('start')
  @HttpCode(200)
  @UseGuards(ClerkGuard)
  start(@Req() request: AuthenticatedRequest, @Body() body: unknown): Promise<{ registered: true }> {
    if (!request.auth) throw new UnauthorizedException();
    return this.service.start(request.auth, body);
  }
}
