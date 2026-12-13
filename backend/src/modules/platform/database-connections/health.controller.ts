import { Controller, Get, Logger, ServiceUnavailableException } from '@nestjs/common';
import { Database } from './database.js';
import { OrchestratorDatabase } from './orchestrator-database.js';

@Controller('health')
export class HealthController {
  private readonly logger = new Logger(HealthController.name);

  constructor(
    private readonly database: Database,
    private readonly orchestrator: OrchestratorDatabase,
  ) {}

  @Get()
  async check(): Promise<{ status: 'ok' }> {
    try {
      await this.database.asNobody((client) => client.query('SELECT 1'));
      await this.orchestrator.run((client) => client.query('SELECT 1'));
    } catch (error) {
      this.logger.error(error instanceof Error ? error.message : String(error));
      throw new ServiceUnavailableException();
    }
    return { status: 'ok' };
  }
}
