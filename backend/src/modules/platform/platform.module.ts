import { Module } from '@nestjs/common';
import { Database } from './database-connections/database.js';
import { HealthController } from './database-connections/health.controller.js';
import { OrchestratorDatabase } from './database-connections/orchestrator-database.js';

@Module({
  controllers: [HealthController],
  providers: [Database, OrchestratorDatabase],
  exports: [Database, OrchestratorDatabase],
})
export class PlatformModule {}
