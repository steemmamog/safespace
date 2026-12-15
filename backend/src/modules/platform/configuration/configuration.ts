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

function isPort(value: number): boolean {
  return Number.isInteger(value) && value >= 1 && value <= 65535;
}

// Runs once at startup, so a bad setting stops the app with a clear message.
// Messages name the setting and never print its value.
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
  const missing = required.filter((name) => !String(env[name] ?? '').trim());
  if (missing.length > 0) {
    throw new Error(`Missing settings in backend/.env: ${missing.join(', ')}`);
  }
  const port = Number(env.DATABASE_PORT);
  if (!isPort(port)) {
    throw new Error('DATABASE_PORT must be a port number');
  }
  if (env.PORT && !isPort(Number(env.PORT))) {
    throw new Error('PORT must be a port number');
  }
  if (!/^sk_(test|live)_/.test(String(env.CLERK_SECRET_KEY))) {
    throw new Error('CLERK_SECRET_KEY must start with sk_test_ or sk_live_');
  }
  // Buffer.from silently skips bad characters, so check them first.
  const hashKey = String(env.IDENTITY_HASH_KEY).trim();
  if (!/^[A-Za-z0-9+/_-]+={0,2}$/.test(hashKey) || Buffer.from(hashKey, 'base64').length < 32) {
    throw new Error('IDENTITY_HASH_KEY must be at least 32 random bytes in base64');
  }
  if (env.NODE_ENV === 'production' && !env.CLERK_AUTHORIZED_PARTIES) {
    throw new Error('CLERK_AUTHORIZED_PARTIES is required in production');
  }
  return { ...env, DATABASE_PORT: port };
}
