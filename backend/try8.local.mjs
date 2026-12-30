import { createClerkClient } from '@clerk/backend';
import pg from 'pg';

const key = process.env.CLERK_SECRET_KEY ?? '';
if (!key.startsWith('sk_test_')) throw new Error('Dev Clerk key only');
if (!/_(dev|test)$/.test(process.env.DATABASE_NAME ?? '')) throw new Error('Dev database only');
const clerk = createClerkClient({ secretKey: key });
const user = (await clerk.users.getUserList()).data[0];
const session = await clerk.sessions.createSession({ userId: user.id });

async function call(method, path, body) {
  const { jwt } = await clerk.sessions.getToken(session.id);
  const response = await fetch(`http://localhost:${process.env.PORT || 4000}${path}`, {
    method,
    headers: { authorization: `Bearer ${jwt}`, 'content-type': 'application/json' },
    body: body && JSON.stringify(body),
    signal: AbortSignal.timeout(20000),
  });
  const text = await response.text();
  return { status: response.status, data: text ? JSON.parse(text) : {} };
}

let failed = 0;
function check(name, passed, got) {
  if (!passed) failed += 1;
  console.log(passed ? 'ok  ' : 'FAIL', name, passed ? '' : JSON.stringify(got)?.slice(0, 300));
}

const made = [];
for (let i = 1; i <= 25; i++) {
  made.push((await call('POST', '/posts', { topic: 'music', body: `Feed test ${i}` })).data.id);
}
await call('POST', `/posts/${made[0]}/repost`);

const first = (await call('GET', '/feed')).data;
check('first page has 20', first.posts?.length === 20 && !!first.nextCursor, first);
check('reposted post is on top, marked', first.posts?.[0]?.id === made[0] && first.posts[0].repostedBy?.isYou === true, first.posts?.[0]);
check('reason is following', first.posts?.[0]?.reason === 'following', first.posts?.[0]);

const seen = first.posts.map((p) => p.id);
let cursor = first.nextCursor;
for (let page = 0; cursor && page < 20; page++) {
  const next = (await call('GET', `/feed?cursor=${cursor}`)).data;
  seen.push(...next.posts.map((p) => p.id));
  cursor = next.nextCursor;
}
check('all 25 appear', made.every((id) => seen.includes(id)), seen.length);
check('nothing appears twice', new Set(seen).size === seen.length, seen.length);

await call('PUT', `/posts/${made[24]}/archive`);
const after = (await call('GET', '/feed')).data;
check('archived post is gone', !after.posts.some((p) => p.id === made[24]), after.posts[0]);
const bad = await call('GET', '/feed?cursor=abc');
check('bad cursor refused', bad.status === 400, bad);

for (const id of made) await call('DELETE', `/posts/${id}`);
console.log(failed ? `${failed} FAILED` : 'ALL PASSED');
process.exitCode = failed ? 1 : 0;
