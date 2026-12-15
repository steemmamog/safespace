import { Logger } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import type { NestExpressApplication } from '@nestjs/platform-express';
import { AppModule } from './app.module.js';

const logger = new Logger('Process');

// After an unexpected error the process state cannot be trusted: log and stop.
function stop(what: string, error: unknown): never {
  logger.error(what, error instanceof Error ? error.stack : String(error));
  process.exit(1);
}
process.on('unhandledRejection', (error) => stop('Unhandled rejection', error));
process.on('uncaughtException', (error) => stop('Uncaught exception', error));

async function bootstrap() {
  const app = await NestFactory.create<NestExpressApplication>(AppModule, {
    abortOnError: false,
    bodyParser: false,
  });
  // JSON only, and small: images will go straight to R2.
  app.useBodyParser('json', { limit: '32kb' });
  app.disable('x-powered-by');
  app.enableShutdownHooks();
  await app.listen(process.env.PORT || 4000);
}

await bootstrap().catch((error: unknown) => stop('Startup failed', error));
