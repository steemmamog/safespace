import { Controller, Get, Req, UseGuards } from '@nestjs/common';
import { ClerkGuard, type AuthenticatedRequest } from './clerk.guard.js';

@Controller('auth')
export class MeController {
  @Get('me')
  @UseGuards(ClerkGuard)
  me(@Req() request: AuthenticatedRequest): { registered: boolean } {
    // Nothing from the account table goes into a response.
    return { registered: Boolean(request.auth?.account) };
  }
}
