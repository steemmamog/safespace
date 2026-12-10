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

const host = process.env.DATABASE_HOST ?? 'localhost';
const port = process.env.DATABASE_PORT ?? '5432';
const windows = process.platform === 'win32';

const result = spawnSync(windows ? 'flyway.cmd' : 'flyway', process.argv.slice(2), {
  cwd: resolve(root, 'database'),
  stdio: 'inherit',
  shell: windows,
  env: {
    ...process.env,
    FLYWAY_URL: `jdbc:postgresql://${host}:${port}/${need('DATABASE_NAME')}`,
    FLYWAY_USER: 'safespace_owner',
    FLYWAY_PASSWORD: need('OWNER_DB_PASSWORD'),
  },
});

process.exit(result.status ?? 1);