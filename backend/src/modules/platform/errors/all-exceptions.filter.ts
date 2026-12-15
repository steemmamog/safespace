import { Catch, HttpException, Logger, type ArgumentsHost, type ExceptionFilter } from '@nestjs/common';
import type { Request, Response } from 'express';
import { errorCode, isDatabaseUnavailable, isUniqueViolation } from './database-errors.js';

export interface ErrorBody {
  error: { code: string; message: string };
}

const BY_STATUS: Record<number, [code: string, message: string]> = {
  400: ['bad_request', 'The request is not valid.'],
  401: ['unauthorized', 'Please sign in again.'],
  403: ['forbidden', 'You are not allowed to do that.'],
  404: ['not_found', 'Not found.'],
  409: ['conflict', 'That conflicts with something that already exists.'],
  413: ['payload_too_large', 'The request is too large.'],
  429: ['too_many_requests', 'Too many requests. Please slow down.'],
  500: ['internal', 'Something went wrong on our side.'],
  503: ['unavailable', 'The service is temporarily unavailable. Please try again.'],
};

export function statusOf(error: unknown): number {
  if (error instanceof HttpException) return error.getStatus();
  if (isDatabaseUnavailable(error)) return 503;
  if (isUniqueViolation(error)) return 409;
  // Errors from Express itself (bad or oversized JSON) carry a 4xx status.
  const status = (error as { status?: unknown } | null)?.status;
  return typeof status === 'number' && status >= 400 && status < 500 ? status : 500;
}

// An exception's own text is never sent, unless we gave it a `code` on purpose.
export function bodyOf(error: unknown, status: number): ErrorBody {
  if (error instanceof HttpException) {
    const given = error.getResponse() as { code?: unknown; message?: unknown };
    if (typeof given?.code === 'string' && typeof given.message === 'string') {
      return { error: { code: given.code, message: given.message } };
    }
  }
  const [code, message] = BY_STATUS[status] ?? BY_STATUS[status < 500 ? 400 : 500];
  return { error: { code, message } };
}

@Catch()
export class AllExceptionsFilter implements ExceptionFilter {
  private readonly logger = new Logger('Errors');

  catch(error: unknown, host: ArgumentsHost): void {
    const http = host.switchToHttp();
    const request = http.getRequest<Request>();
    const response = http.getResponse<Response>();
    const status = statusOf(error);

    if (status >= 500) {
      // The route pattern, not the URL, so ids stay out of the logs. No IP address.
      const route = (request.route as { path?: string } | undefined)?.path ?? 'unknown route';
      // Never log a database error's `detail`: it can contain people's data.
      this.logger.error(
        `${request.method} ${route} -> ${status} ${errorCode(error) ?? ''}`,
        error instanceof Error ? error.stack : String(error),
      );
    }

    if (response.headersSent) {
      response.end();
      return;
    }
    if (status === 503) response.setHeader('Retry-After', '5');
    response.status(status).json(bodyOf(error, status));
  }
}
