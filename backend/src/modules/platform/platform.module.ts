import { Module } from '@nestjs/common';
import { APP_FILTER } from '@nestjs/core';
import { Database } from './database-connections/database.js';
import { HealthController } from './database-connections/health.controller.js';
import { OrchestratorDatabase } from './database-connections/orchestrator-database.js';
import { AllExceptionsFilter } from './errors/all-exceptions.filter.js';

@Module({
  controllers: [HealthController],
  // APP_FILTER applies to every route in the app, not only this module's.
  providers: [Database, OrchestratorDatabase, { provide: APP_FILTER, useClass: AllExceptionsFilter }],
  exports: [Database, OrchestratorDatabase],
})
export class PlatformModule {}
