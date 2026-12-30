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

// Sign up (harmless if already done).
await call('POST', '/onboarding/start', { birthDate: '1995-05-05' });
await call('PUT', '/onboarding/nickname', { nickname: 'Sunny_Day' });
await call('POST', '/onboarding/topics', { topics: ['music', 'games', 'food'] });
const status = await call('GET', '/onboarding/status');
if (status.data.step !== 'done') throw new Error(`Sign-up not finished: ${JSON.stringify(status)}`);

const post = (await call('POST', '/posts', { topic: 'music', body: 'Thread test' })).data;
const repost = (await call('POST', `/posts/${post.id}/repost`)).data;
const comments = async (id) => (await call('GET', `/posts/${id}/comments`)).data.comments ?? [];
const comment = (id, body, replyTo) => call('POST', `/posts/${id}/comments`, { body, replyTo });

const c1 = await comment(post.id, 'Top comment');
check('comment', c1.status === 201, c1);
const c2 = await comment(repost.id, 'Reply through the repost', c1.data.id);
check('reply through repost', c2.status === 201, c2);
const c3 = await comment(post.id, 'Reply to the reply', c2.data.id);
check('reply to reply', c3.status === 201, c3);

let list = await comments(post.id);
check('depths are 1,2,3', list.map((c) => c.depth).join() === '1,2,3', list);
check('same thread on repost', (await comments(repost.id)).map((c) => c.id).join() === list.map((c) => c.id).join(), list);
for (const [name, id] of [['post', post.id], ['repost', repost.id]]) {
  const got = await call('GET', `/posts/${id}`);
  check(`count on ${name} is 3`, got.data.commentCount === 3, got);
}

const edit = await call('PATCH', `/comments/${c1.data.id}`, { body: 'Top comment, fixed' });
list = await comments(post.id);
check('edit comment', edit.status === 204 && list[0]?.body === 'Top comment, fixed' && !!list[0]?.editedAt, { edit, list });
const editPost = await call('PATCH', `/posts/${post.id}`, { body: 'Thread test, fixed' });
check('edit post', editPost.status === 200 && !!editPost.data.editedAt, editPost);
const editRepost = await call('PATCH', `/posts/${repost.id}`, { body: 'words' });
check('plain repost cannot be edited', editRepost.status === 404, editRepost);
const missing = await comment(post.id, 'hi', '00000000-0000-0000-0000-000000000000');
check('reply to missing comment', missing.status === 404, missing);
const contact = await comment(post.id, 'call 08012345678');
check('contact warning', contact.status === 409, contact);

// Insert a comment dated an hour ago, to test the edit window.
const db = new pg.Client({
  host: process.env.DATABASE_HOST, port: Number(process.env.DATABASE_PORT),
  database: process.env.DATABASE_NAME, user: 'app_rw', password: process.env.APP_DB_PASSWORD,
});
await db.connect();
let oldId;
try {
  await db.query('BEGIN');
  await db.query("SELECT set_config('app.profile_id', '0', true)");
  const found = (await db.query('SELECT id, author_id FROM app.post WHERE public_id = $1', [post.id])).rows[0];
  await db.query("SELECT set_config('app.profile_id', $1, true)", [found.author_id]);
  const inserted = await db.query(
    `INSERT INTO app.comment (post_id, author_id, created_at, body)
     VALUES ($1, $2, now() - interval '1 hour', 'Old comment') RETURNING public_id AS id`,
    [found.id, found.author_id],
  );
  oldId = inserted.rows[0].id;
  await db.query('COMMIT');
} finally {
  await db.end();
}
const late = await call('PATCH', `/comments/${oldId}`, { body: 'too late' });
check('late edit refused', late.status === 409 && late.data.error?.code === 'edit_window_passed', late);

const del = await call('DELETE', `/comments/${c1.data.id}`);
list = await comments(post.id);
check('delete removes the whole thread', del.status === 204 && list.length === 1 && list[0].id === oldId, { del, list });

const kept = await comment(repost.id, 'Should survive');
await call('DELETE', `/posts/${post.id}/repost`);
list = await comments(post.id);
check('comment survives undoing the repost', list.some((c) => c.id === kept.data.id), list);

const quote = (await call('POST', `/posts/${post.id}/repost`, { body: 'My take' })).data;
check('quote has its own thread', (await comments(quote.id)).length === 0, quote);

await call('DELETE', `/posts/${post.id}`);
const gone = await call('GET', `/posts/${post.id}/comments`);
check('comments gone with the post', gone.status === 404, gone);

console.log(failed ? `${failed} FAILED` : 'ALL PASSED');
process.exitCode = failed ? 1 : 0;
