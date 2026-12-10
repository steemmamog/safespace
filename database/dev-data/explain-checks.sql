\pset pager off
\timing on

-- real ids to test with
SELECT followed_id AS popular FROM app.follow GROUP BY followed_id ORDER BY count(*) DESC LIMIT 1 \gset
SELECT id AS author FROM app.profile ORDER BY id OFFSET 4999 LIMIT 1 \gset
SELECT author_id AS heavy FROM app.post GROUP BY author_id ORDER BY count(*) DESC LIMIT 1 \gset
SELECT id AS comm FROM app.community WHERE join_mode = 3 ORDER BY id LIMIT 1 \gset
SELECT id AS topic FROM app.topic ORDER BY id LIMIT 1 \gset
SELECT id AS convo FROM app.conversation WHERE type = 1 ORDER BY id LIMIT 1 \gset
SELECT recipient_id AS rcpt FROM app.notification GROUP BY recipient_id ORDER BY count(*) DESC LIMIT 1 \gset
SELECT muter_id AS muter FROM app.mute GROUP BY muter_id ORDER BY count(*) DESC LIMIT 1 \gset
SELECT community_id AS apr FROM app.join_request WHERE status = 1 GROUP BY community_id ORDER BY count(*) DESC LIMIT 1 \gset
SELECT receiver_id AS rcv FROM app.message_request WHERE status = 1 GROUP BY receiver_id ORDER BY count(*) DESC LIMIT 1 \gset
SELECT created_at AS cur_ts, id AS cur_id FROM app.post WHERE community_id IS NULL ORDER BY created_at DESC, id DESC OFFSET 5000 LIMIT 1 \gset
SELECT id AS last_msg FROM app.message WHERE conversation_id = :convo ORDER BY id DESC OFFSET 5 LIMIT 1 \gset

\qecho '--- Q1 platform feed, first page: ix_post_platform_feed, no Sort'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, author_id, created_at FROM app.post
WHERE community_id IS NULL ORDER BY created_at DESC, id DESC LIMIT 20;

\qecho '--- Q1b platform feed, deep page by cursor: same speed as page one'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, author_id, created_at FROM app.post
WHERE community_id IS NULL AND (created_at, id) < (:'cur_ts', :cur_id)
ORDER BY created_at DESC, id DESC LIMIT 20;

\qecho '--- Q2 topic lane: ix_post_topic_lane'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post
WHERE community_id IS NULL AND topic_id = :topic ORDER BY created_at DESC, id DESC LIMIT 20;

\qecho '--- Q3 community feed: ix_post_community_feed'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post
WHERE community_id = :comm ORDER BY created_at DESC, id DESC LIMIT 20;

\qecho '--- Q4 profile page: ix_post_author_id'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post WHERE author_id = :author ORDER BY created_at DESC LIMIT 20;

\qecho '--- Q5 feed excluding mutes and blocks in both directions: still no Sort'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT p.id FROM app.post p
WHERE p.community_id IS NULL
  AND p.author_id NOT IN (
      SELECT muted_id FROM app.mute WHERE muter_id = :muter
      UNION SELECT blocked_id FROM app.block WHERE blocker_id = :muter
      UNION SELECT blocker_id FROM app.block WHERE blocked_id = :muter)
ORDER BY p.created_at DESC, p.id DESC LIMIT 20;

\qecho '--- Q6 search, rare word: Bitmap Index Scan on ix_post_search'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post
WHERE visibility IN (1, 2) AND to_tsvector('simple', body) @@ websearch_to_tsquery('simple', 'xylophone')
ORDER BY created_at DESC LIMIT 20;

\qecho '--- Q6b search, very common word (about a sixth of all posts)'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post
WHERE visibility IN (1, 2) AND to_tsvector('simple', body) @@ websearch_to_tsquery('simple', 'music')
ORDER BY created_at DESC LIMIT 20;

\qecho '--- Q7 hashtag search, busiest tag: ix_post_hashtag_hashtag_id, no Sort'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT p.id FROM app.hashtag h
JOIN app.post_hashtag ph ON ph.hashtag_id = h.id
JOIN app.post p ON p.id = ph.post_id
WHERE h.tag = 'tag_1' AND p.visibility IN (1, 2)
ORDER BY ph.post_id DESC LIMIT 20;

\qecho '--- Q8 nickname prefix: ix_profile_nickname_prefix'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, nickname FROM app.profile WHERE lower(nickname) LIKE 'user\_12%' LIMIT 20;

\qecho '--- Q9 follower count (popular profile) and following list'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT count(*) FROM app.follow WHERE followed_id = :popular;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT followed_id FROM app.follow WHERE follower_id = :author;

\qecho '--- Q10 chat history and reconnect catch-up: ix_message_conversation_id'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id FROM app.message WHERE conversation_id = :convo ORDER BY id DESC LIMIT 50;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id FROM app.message WHERE conversation_id = :convo AND id > :last_msg ORDER BY id;

\qecho '--- Q11 notifications: list and unread count'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id FROM app.notification WHERE recipient_id = :rcpt ORDER BY created_at DESC, id DESC LIMIT 20;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT count(*) FROM app.notification WHERE recipient_id = :rcpt AND read_at IS NULL;

\qecho '--- Q12 queues: join requests, report review, message request inbox'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id FROM app.join_request WHERE community_id = :apr AND status = 1 ORDER BY created_at LIMIT 50;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id FROM app.report WHERE status = 1 ORDER BY created_at LIMIT 50;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id FROM app.message_request WHERE receiver_id = :rcv AND status = 1 ORDER BY created_at DESC LIMIT 50;

\qecho '--- Q13 people suggestions by shared topics (the query that decides whether profile needs a partial index)'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT p.id, count(*) AS shared
FROM app.user_topic mine
JOIN app.user_topic other ON other.topic_id = mine.topic_id AND other.profile_id <> mine.profile_id
JOIN app.profile p ON p.id = other.profile_id
WHERE mine.profile_id = :author
  AND p.discoverable AND NOT p.discovery_hold AND p.deleted_at IS NULL AND p.onboarded_at IS NOT NULL
GROUP BY p.id ORDER BY shared DESC, p.id LIMIT 20;

\qecho '--- Q14 sign-in lookup by Clerk hash: uq_account_clerk_user_hash'
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT profile_id FROM identity.account WHERE clerk_user_hash = sha256(convert_to('clerk-5000', 'UTF8'));

\qecho '--- Q15 community search (only 50 rows, so force the index to prove it is usable)'
SET enable_seqscan = off;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id FROM app.community
WHERE join_mode IN (2, 3) AND to_tsvector('simple', name || ' ' || description) @@ websearch_to_tsquery('simple', 'fake');
RESET enable_seqscan;

\qecho '--- Q16 purge: a real delete of the heaviest author, measured then rolled back'
BEGIN;
EXPLAIN (ANALYZE, COSTS OFF) DELETE FROM app.post WHERE author_id = :heavy;
ROLLBACK;

\qecho '--- Q17 purge lookups for the rest of the person''s rows (plans only)'
EXPLAIN (COSTS OFF) DELETE FROM app.comment WHERE author_id = :heavy;
EXPLAIN (COSTS OFF) DELETE FROM app.reaction WHERE profile_id = :heavy;
EXPLAIN (COSTS OFF) DELETE FROM app.follow WHERE follower_id = :heavy OR followed_id = :heavy;
EXPLAIN (COSTS OFF) DELETE FROM app.message WHERE sender_id = :heavy;
EXPLAIN (COSTS OFF) DELETE FROM app.notification WHERE recipient_id = :heavy OR actor_id = :heavy;
EXPLAIN (COSTS OFF) DELETE FROM app.mute WHERE muter_id = :heavy OR muted_id = :heavy;
EXPLAIN (COSTS OFF) DELETE FROM app.block WHERE blocker_id = :heavy OR blocked_id = :heavy;
EXPLAIN (COSTS OFF) DELETE FROM app.community_member WHERE profile_id = :heavy;
EXPLAIN (COSTS OFF) DELETE FROM app.message_request WHERE sender_id = :heavy OR receiver_id = :heavy;
EXPLAIN (COSTS OFF) UPDATE app.report SET reporter_id = NULL WHERE reporter_id = :heavy;