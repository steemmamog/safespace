export interface AppConfig {
  DATABASE_HOST: string;
  DATABASE_PORT: number;
  DATABASE_NAME: string;
  APP_DB_PASSWORD: string;
  ORCHESTRATOR_DB_PASSWORD: string;
}

// Runs once at startup, so a missing setting stops the app with a clear message.
export function validateEnv(env: Record<string, unknown>): Record<string, unknown> {
  const required = [
    'DATABASE_HOST',
    'DATABASE_PORT',
    'DATABASE_NAME',
    'APP_DB_PASSWORD',
    'ORCHESTRATOR_DB_PASSWORD',
  ];
  const missing = required.filter((name) => !env[name]);
  if (missing.length > 0) {
    throw new Error(`Missing settings in backend/.env: ${missing.join(', ')}`);
  }
  const port = Number(env.DATABASE_PORT);
  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error('DATABASE_PORT must be a port number');
  }
  return { ...env, DATABASE_PORT: port };
}
