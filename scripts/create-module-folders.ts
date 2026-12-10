// Creates the folder structure for the 17 backend modules, once.
//
// Run it from the top safespace folder:
//   node scripts/create-module-folders.ts
//
// It is safe to run again: it never overwrites a file that already exists.

import { access, mkdir, writeFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

type ModuleSpec = {
  name: string; // the folder name, for example 'social-graph'
  level: string; // the floor from the Architecture doc
  mayImport: string; // what this module is allowed to import
  dbRole: string; // the database role this module connects as
  job: string; // one sentence: what the module does
  owns: string[]; // the tables only this module writes
  folders: string[]; // the folders this module needs
};

// What each folder is for. This text goes into every module's README.
const folderPurpose: Record<string, string> = {
  'public-interface': 'the only part other modules may import',
  'http-endpoints': 'the URLs people call',
  'business-rules': 'who may do what, and what happens',
  'database-access': "this module's SQL queries (private)",
  'scheduled-jobs': 'jobs that run on a timer',
  'live-connection': 'the WebSocket connection for live chat',
  tests: 'tests for this module',
  configuration: 'settings read from environment variables',
  'database-connections': 'the two connection pools and the transaction runner',
  logging: 'writing logs, never pairing an IP address with a profile',
  'rate-limiting': 'limits on how often someone can do things',
  'file-storage': 'talking to Cloudflare R2',
  'scheduled-job-runner': 'the scheduler and the job locks',
  'live-connection-registry': 'who is connected over WebSocket',
  'contact-info-check': 'the detector for phone numbers, emails and handles',
  'reserved-nicknames': 'the blocklist of names nobody may take',
};

const standard = [
  'public-interface',
  'http-endpoints',
  'business-rules',
  'database-access',
  'tests',
];

const modules: ModuleSpec[] = [
  {
    name: 'platform',
    level: '0',
    mayImport: 'nothing else in the app',
    dbRole: 'app_rw',
    job: 'The shared kit: configuration, database connections, logging, rate limits, file storage, the scheduler, the live-connection registry, and small helpers such as the contact-info check and the reserved-nickname list.',
    owns: ['job_lock'],
    folders: [
      'public-interface',
      'configuration',
      'database-connections',
      'logging',
      'rate-limiting',
      'file-storage',
      'scheduled-job-runner',
      'live-connection-registry',
      'contact-info-check',
      'reserved-nicknames',
      'tests',
    ],
  },
  {
    name: 'audit',
    level: '1',
    mayImport: 'platform',
    dbRole: 'app_rw',
    job: 'The append-only record of admin and moderator actions.',
    owns: ['audit_event'],
    folders: ['public-interface', 'database-access', 'tests'],
  },
  {
    name: 'topics',
    level: '1',
    mayImport: 'platform',
    dbRole: 'app_rw (read only: the topic list is seeded by a migration)',
    job: 'The fixed topic list.',
    owns: ['topic'],
    folders: standard,
  },
  {
    name: 'media',
    level: '1',
    mayImport: 'platform',
    dbRole: 'app_rw',
    job: 'Image upload, stripping and re-encoding, signed URLs, and queued file deletion.',
    owns: ['pending_upload', 'object_deletion_queue'],
    folders: [...standard, 'scheduled-jobs'],
  },
  {
    name: 'auth',
    level: 'special (see the Architecture doc)',
    mayImport: 'platform only. Only the authentication guard and the level 7 modules may import auth',
    dbRole: 'identity_rw',
    job: 'Verifies Clerk tokens, runs the age check and the ban checks. The only code that touches the identity schema.',
    owns: ['account', 'banned_identity'],
    folders: ['public-interface', 'business-rules', 'database-access', 'tests'],
  },
  {
    name: 'profiles',
    level: '2',
    mayImport: 'platform, topics',
    dbRole: 'app_rw',
    job: 'Who people are: nickname, avatar, bio and topic picks, and the expiry of retired nicknames.',
    owns: ['profile', 'user_topic', 'retired_nickname'],
    folders: [...standard, 'scheduled-jobs'],
  },
  {
    name: 'social-graph',
    level: '3',
    mayImport: 'platform, profiles',
    dbRole: 'app_rw',
    job: 'Relationships between profiles: follows, blocks and mutes.',
    owns: ['follow', 'block', 'mute'],
    folders: standard,
  },
  {
    name: 'communities',
    level: '4',
    mayImport: 'platform, audit, topics, profiles, social-graph',
    dbRole: 'app_rw',
    job: 'Communities, roles, invites and join requests.',
    owns: [
      'community',
      'community_topic',
      'community_member',
      'community_invite',
      'join_request',
    ],
    folders: [...standard, 'scheduled-jobs'],
  },
  {
    name: 'content',
    level: '5',
    mayImport: 'every module on levels 0 to 4 (not messaging)',
    dbRole: 'app_rw',
    job: 'What people write and react to: posts, comments, reactions and hashtags.',
    owns: [
      'post',
      'post_media',
      'hashtag',
      'post_hashtag',
      'comment',
      'comment_reaction',
      'reaction',
    ],
    folders: standard,
  },
  {
    name: 'messaging',
    level: '5',
    mayImport: 'every module on levels 0 to 4 (not content)',
    dbRole: 'app_rw (its scheduled jobs run as orchestrator_rw)',
    job: 'Chats, community rooms, message requests and the live connection.',
    owns: [
      'conversation',
      'conversation_participant',
      'message',
      'message_reaction',
      'message_request',
    ],
    folders: [...standard, 'live-connection', 'scheduled-jobs'],
  },
  {
    name: 'feed',
    level: '6',
    mayImport: 'every module on levels 0 to 5 (not search, explore, notifications, or any level 7 module)',
    dbRole: 'app_rw (read only)',
    job: 'Builds the three-lane home feed. Owns no tables.',
    owns: [],
    folders: ['http-endpoints', 'business-rules', 'tests'],
  },
  {
    name: 'search',
    level: '6',
    mayImport: 'every module on levels 0 to 5 (not feed, explore, notifications, or any level 7 module)',
    dbRole: 'app_rw (read only)',
    job: 'Search across communities, profiles, hashtags and posts. Owns no tables.',
    owns: [],
    folders: ['http-endpoints', 'business-rules', 'tests'],
  },
  {
    name: 'explore',
    level: '6',
    mayImport: 'every module on levels 0 to 5 (not feed, search, notifications, or any level 7 module)',
    dbRole: 'app_rw (read only)',
    job: 'Communities to join, people worth following, and browsing by topic. Owns no tables.',
    owns: [],
    folders: ['http-endpoints', 'business-rules', 'tests'],
  },
  {
    name: 'notifications',
    level: '6',
    mayImport: 'every module on levels 0 to 5 (not feed, search, explore, or any level 7 module)',
    dbRole: 'app_rw (its scheduled jobs run as orchestrator_rw)',
    job: 'In-app notifications: listens to events from other modules, keeps the list for each person, and removes old entries.',
    owns: ['notification'],
    folders: [...standard, 'scheduled-jobs'],
  },
  {
    name: 'safety',
    level: '7',
    mayImport: 'everything below, plus auth (not the other level 7 modules)',
    dbRole: 'orchestrator_rw',
    job: 'Reports and admin actions, and the clearing of expired report snapshots.',
    owns: ['report', 'platform_role'],
    folders: [
      'http-endpoints',
      'business-rules',
      'database-access',
      'scheduled-jobs',
      'tests',
    ],
  },
  {
    name: 'account-deletion',
    level: '7',
    mayImport: 'everything below, plus auth (not the other level 7 modules)',
    dbRole: 'orchestrator_rw',
    job: 'The purge, the 3-day cleanup of unfinished signups, and the removal of expired under-18 bans. Owns no tables.',
    owns: [],
    folders: ['http-endpoints', 'business-rules', 'scheduled-jobs', 'tests'],
  },
  {
    name: 'onboarding',
    level: '7',
    mayImport: 'everything below, plus auth (not the other level 7 modules)',
    dbRole: 'orchestrator_rw',
    job: 'Creates the account and profile together when the age check passes. Owns no tables.',
    owns: [],
    folders: ['http-endpoints', 'business-rules', 'tests'],
  },
];

// ---- helpers ----------------------------------------------------------

function capitalise(word: string): string {
  return word.charAt(0).toUpperCase() + word.slice(1);
}

// 'social-graph' becomes 'SocialGraph'
function toClassName(name: string): string {
  return name.split('-').map(capitalise).join('');
}

// 'social-graph' becomes 'Social Graph'
function toTitle(name: string): string {
  return name.split('-').map(capitalise).join(' ');
}

async function exists(filePath: string): Promise<boolean> {
  try {
    await access(filePath);
    return true;
  } catch {
    return false;
  }
}

// Writes a file only if it is not there yet. Returns true if it wrote it.
async function writeIfMissing(filePath: string, text: string): Promise<boolean> {
  if (await exists(filePath)) return false;
  await writeFile(filePath, text, 'utf8');
  return true;
}

function readme(spec: ModuleSpec): string {
  const owns =
    spec.owns.length > 0
      ? spec.owns.map((table) => `- ${table}`).join('\n')
      : 'None. This module reads through other modules.';
  const folders = spec.folders
    .map((folder) => `- \`${folder}/\`: ${folderPurpose[folder] ?? ''}`)
    .join('\n');

  return `# ${toTitle(spec.name)}

${spec.job}

**Level:** ${spec.level}

**May import:** ${spec.mayImport}

**Database role:** ${spec.dbRole}

## Tables it owns

${owns}

## Folders

${folders}
`;
}

function moduleFile(spec: ModuleSpec): string {
  return `import { Module } from '@nestjs/common';

@Module({})
export class ${toClassName(spec.name)}Module {}
`;
}

// ---- main -------------------------------------------------------------

const backendSource = fileURLToPath(new URL('../backend/src', import.meta.url));

if (!existsSync(backendSource)) {
  console.error('Could not find backend/src.');
  console.error('Run this from the top safespace folder, after creating the backend.');
  process.exit(1);
}

const modulesFolder = path.join(backendSource, 'modules');
let created = 0;
let skipped = 0;

for (const spec of modules) {
  const moduleFolder = path.join(modulesFolder, spec.name);
  await mkdir(moduleFolder, { recursive: true });

  // Git does not keep empty folders, so each one gets an empty .gitkeep file.
  for (const folder of spec.folders) {
    const subFolder = path.join(moduleFolder, folder);
    await mkdir(subFolder, { recursive: true });
    await writeIfMissing(path.join(subFolder, '.gitkeep'), '');
  }

  const wroteReadme = await writeIfMissing(
    path.join(moduleFolder, 'README.md'),
    readme(spec),
  );
  const wroteModule = await writeIfMissing(
    path.join(moduleFolder, `${spec.name}.module.ts`),
    moduleFile(spec),
  );

  if (wroteReadme || wroteModule) created += 1;
  else skipped += 1;
  console.log(`${wroteReadme || wroteModule ? 'created' : 'already there'}: modules/${spec.name}`);
}

console.log('');
console.log(`Done. ${created} modules created, ${skipped} already there.`);