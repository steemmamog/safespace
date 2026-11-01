import { spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..');
const envFile = resolve(root, 'backend', '.env');

if (!existsSync(envFile)) {
  console.error('backend/.env not found. Copy backend/.env.example and fill in the passwords.');
  process.exit(1);
}
process.loadEnvFile(envFile);

function need(name: string): string {
  const value = process.env[name];
  if (!value) {
    console.error(`Missing ${name} in backend/.env`);
    process.exit(1);
  }
  return value;
}

const result = spawnSync(
  'psql',
  [
    '-h', process.env.DATABASE_HOST ?? 'localhost',
    '-p', process.env.DATABASE_PORT ?? '5432',
    '-U', process.env.POSTGRES_ADMIN_USER ?? 'postgres',
    '-d', need('DATABASE_NAME'),
    '-v', 'ON_ERROR_STOP=1',
    '-v', `owner_password=${need('OWNER_DB_PASSWORD')}`,
    '-v', `identity_password=${need('IDENTITY_DB_PASSWORD')}`,
    '-v', `app_password=${need('APP_DB_PASSWORD')}`,
    '-v', `orchestrator_password=${need('ORCHESTRATOR_DB_PASSWORD')}`,
    '-f', resolve(root, 'database', 'roles-and-permissions', '01-create-roles.sql'),
  ],
  { stdio: 'inherit' },
);

process.exit(result.status ?? 1);