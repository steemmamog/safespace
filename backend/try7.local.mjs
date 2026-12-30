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

const get = async (id) => (await call('GET', `/posts/${id}`)).data;
const post = (await call('POST', '/posts', { topic: 'music', body: 'Reaction test' })).data;
const repost = (await call('POST', `/posts/${post.id}/repost`)).data;

const set = await call('PUT', `/posts/${post.id}/reaction`, { type: 'heart' });
let p = await get(post.id);
check('react to post', set.status === 204 && p.myReaction === 'heart' && p.reactions?.heart === 1, { set, p });
await call('PUT', `/posts/${repost.id}/reaction`, { type: 'haha' });
p = await get(post.id);
check('reacting on the repost replaces it', p.reactions?.haha === 1 && !p.reactions.heart, p);
const shown = await get(repost.id);
check('repost shows the same', shown.myReaction === 'haha' && shown.reactions?.haha === 1, shown);
const bad = await call('PUT', `/posts/${post.id}/reaction`, { type: 'angry' });
check('unknown reaction refused', bad.status === 400, bad);
await call('DELETE', `/posts/${post.id}/reaction`);
p = await get(post.id);
check('remove from post', p.myReaction === null && JSON.stringify(p.reactions) === '{}', p);

const made = (await call('POST', `/posts/${post.id}/comments`, { body: 'React to me' })).data;
const first = async () => (await call('GET', `/posts/${post.id}/comments`)).data.comments?.[0];
await call('PUT', `/comments/${made.id}/reaction`, { type: 'sad' });
let c = await first();
check('react to comment', c?.myReaction === 'sad' && c.reactions?.sad === 1, c);
await call('DELETE', `/comments/${made.id}/reaction`);
c = await first();
check('remove from comment', c?.myReaction === null && !c.reactions?.sad, c);
const none = await call('PUT', '/comments/00000000-0000-0000-0000-000000000000/reaction', { type: 'sad' });
check('missing comment', none.status === 404, none);

await call('DELETE', `/posts/${post.id}`);
console.log(failed ? `${failed} FAILED` : 'ALL PASSED');
process.exitCode = failed ? 1 : 0;
