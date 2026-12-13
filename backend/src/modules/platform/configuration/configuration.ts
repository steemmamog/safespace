export interface AppConfig {
  DATABASE_HOST: string;
  DATABASE_PORT: number;
  DATABASE_NAME: string;
  APP_DB_PASSWORD: string;
  ORCHESTRATOR_DB_PASSWORD: string;
  IDENTITY_DB_PASSWORD: string;
  CLERK_SECRET_KEY: string;
  CLERK_AUTHORIZED_PARTIES?: string;
  IDENTITY_HASH_KEY: string;
}

// Runs once at startup, so a missing setting stops the app with a clear message.
export function validateEnv(env: Record<string, unknown>): Record<string, unknown> {
  const required = [
    'DATABASE_HOST',
    'DATABASE_PORT',
    'DATABASE_NAME',
    'APP_DB_PASSWORD',
    'ORCHESTRATOR_DB_PASSWORD',
    'IDENTITY_DB_PASSWORD',
    'CLERK_SECRET_KEY',
    'IDENTITY_HASH_KEY',
  ];
  const missing = required.filter((name) => !env[name]);
  if (missing.length > 0) {
    throw new Error(`Missing settings in backend/.env: ${missing.join(', ')}`);
  }
  const port = Number(env.DATABASE_PORT);
  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw new Error('DATABASE_PORT must be a port number');
  }
  if (Buffer.from(String(env.IDENTITY_HASH_KEY), 'base64').length < 32) {
    throw new Error('IDENTITY_HASH_KEY must be at least 32 random bytes in base64');
  }
  return { ...env, DATABASE_PORT: port };
}
