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
    job: 'The shared kit: configuration, database connections, logging, rate limits, file storage, the scheduler, the live-connection registry, and small helpers such as the contact-info check and the reserved-nickname list.',
    owns: ['Job locks'],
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
    job: 'The append-only record of admin and moderator actions.',
    owns: ['AuditEvent'],
    folders: ['public-interface', 'database-access', 'tests'],
  },
  {
    name: 'topics',
    level: '1',
    mayImport: 'platform',
    job: 'The fixed topic list.',
    owns: ['Topic'],
    folders: standard,
  },
  {
    name: 'media',
    level: '1',
    mayImport: 'platform',
    job: 'Image upload, stripping and re-encoding, signed URLs, and queued file deletion.',
    owns: ['pending_upload', 'object_deletion_queue'],
    folders: [...standard, 'scheduled-jobs'],
  },
  {
    name: 'auth',
    level: 'special (see the Architecture doc)',
    mayImport: 'platform only. Only the authentication guard and the level 7 modules may import auth',
    job: 'Verifies Clerk tokens, runs the age check and the ban checks. The only code that touches the identity schema.',
    owns: ['Account', 'BannedIdentity'],
    folders: ['public-interface', 'business-rules', 'database-access', 'tests'],
  },
  {
    name: 'profiles',
    level: '2',
    mayImport: 'platform, topics',
    job: 'Who people are: nickname, avatar, bio and topic picks.',
    owns: ['Profile', 'UserTopic', 'retired_nickname'],
    folders: standard,
  },
  {
    name: 'social-graph',
    level: '3',
    mayImport: 'platform, profiles',
    job: 'Relationships between profiles: follows, blocks and mutes.',
    owns: ['Follow', 'Block', 'Mute'],
    folders: standard,
  },
  {
    name: 'communities',
    level: '4',
    mayImport: 'platform, audit, topics, profiles, social-graph',
    job: 'Groups, roles, invites and join requests.',
    owns: ['Group', 'GroupMember', 'GroupInvite', 'JoinRequest', 'GroupTopic'],
    folders: [...standard, 'scheduled-jobs'],
  },
  {
    name: 'content',
    level: '5',
    mayImport: 'every module on levels 0 to 4 (not messaging)',
    job: 'What people write and react to: posts, comments, reactions and hashtags.',
    owns: ['Post', 'PostImage', 'Hashtag', 'PostHashtag', 'Comment', 'Reaction'],
    folders: standard,
  },
  {
    name: 'messaging',
    level: '5',
    mayImport: 'every module on levels 0 to 4 (not content)',
    job: 'Chats, message requests and the live connection.',
    owns: ['Conversation', 'ConversationParticipant', 'Message', 'MessageRequest'],
    folders: [...standard, 'live-connection', 'scheduled-jobs'],
  },
  {
    name: 'feed',
    level: '6',
    mayImport: 'every module on levels 0 to 5 (not search, explore, or any level 7 module)',
    job: 'Builds the three-lane home feed. Owns no tables.',
    owns: [],
    folders: ['http-endpoints', 'business-rules', 'tests'],
  },
  {
    name: 'search',
    level: '6',
    mayImport: 'every module on levels 0 to 5 (not feed, explore, or any level 7 module)',
    job: 'Search across groups, profiles, hashtags and posts. Owns no tables.',
    owns: [],
    folders: ['http-endpoints', 'business-rules', 'tests'],
  },
  {
    name: 'explore',
    level: '6',
    mayImport: 'every module on levels 0 to 5 (not feed, search, or any level 7 module)',
    job: 'Groups to join, people worth following, and browsing by topic. Owns no tables.',
    owns: [],
    folders: ['http-endpoints', 'business-rules', 'tests'],
  },
    {
    name: 'notifications',
    level: '6',
    mayImport: 'every module on levels 0 to 5 (not feed, search, explore, or any level 7 module)',
    job: 'In-app notifications: listens to events from other modules, keeps the list for each person, and removes old entries.',
    owns: ['Notification'],
    folders: [...standard, 'scheduled-jobs'],
  },
  {
    name: 'safety',
    level: '7',
    mayImport: 'everything below, plus auth (not the other level 7 modules)',
    job: 'Reports and admin actions.',
    owns: ['Report', 'platform_role'],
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
    job: 'The purge, and the 3-day cleanup of unfinished signups. Owns no tables.',
    owns: [],
    folders: ['http-endpoints', 'business-rules', 'scheduled-jobs', 'tests'],
  },
  {
    name: 'onboarding',
    level: '7',
    mayImport: 'everything below, plus auth (not the other level 7 modules)',
    job: 'Creates the Account and Profile together when the age check passes. Owns no tables.',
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