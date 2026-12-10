\pset pager off
\timing on

-- the person comes first: the RLS policies need it for every query below
SELECT m.profile_id AS actor
FROM app.community_member m JOIN app.community c ON c.id = m.community_id
WHERE c.join_mode <> 3
GROUP BY m.profile_id ORDER BY count(*) DESC, m.profile_id LIMIT 1 \gset
SELECT set_config('app.profile_id', :'actor', false) AS actor_set \gset

SELECT m.community_id AS pcomm
FROM app.community_member m JOIN app.community c ON c.id = m.community_id
WHERE m.profile_id = :actor AND c.join_mode <> 3 ORDER BY m.community_id LIMIT 1 \gset
SELECT id AS pubcomm FROM app.community WHERE join_mode = 3 ORDER BY id LIMIT 1 \gset
SELECT id AS topic FROM app.topic ORDER BY id LIMIT 1 \gset
SELECT id AS author FROM app.profile ORDER BY id OFFSET 4999 LIMIT 1 \gset
SELECT created_at AS cur_ts, id AS cur_id FROM app.post
WHERE community_id IS NULL ORDER BY created_at DESC, id DESC OFFSET 5000 LIMIT 1 \gset

\qecho --- Q1b feed cursor, row-comparison form
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, author_id, created_at FROM app.post
WHERE community_id IS NULL AND (created_at, id) < (:'cur_ts', :cur_id)
ORDER BY created_at DESC, id DESC LIMIT 20;

\qecho --- Q1c feed cursor, OR form
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, author_id, created_at FROM app.post
WHERE community_id IS NULL
  AND (created_at < :'cur_ts' OR (created_at = :'cur_ts' AND id < :cur_id))
ORDER BY created_at DESC, id DESC LIMIT 20;

\qecho --- Q1d feed cursor, range form (leakproof range plus a small filter)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, author_id, created_at FROM app.post
WHERE community_id IS NULL
  AND created_at <= :'cur_ts'
  AND (created_at < :'cur_ts' OR id < :cur_id)
ORDER BY created_at DESC, id DESC LIMIT 20;

\qecho --- Q2 topic lane (first run)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post
WHERE community_id IS NULL AND topic_id = :topic ORDER BY created_at DESC, id DESC LIMIT 20;
\qecho --- Q2 topic lane (second run)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post
WHERE community_id IS NULL AND topic_id = :topic ORDER BY created_at DESC, id DESC LIMIT 20;

\qecho --- Q3 public community feed (first run)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post
WHERE community_id = :pubcomm ORDER BY created_at DESC, id DESC LIMIT 20;
\qecho --- Q3 public community feed (second run)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post
WHERE community_id = :pubcomm ORDER BY created_at DESC, id DESC LIMIT 20;

\qecho --- Q3b private community feed (first run)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post
WHERE community_id = :pcomm ORDER BY created_at DESC, id DESC LIMIT 20;
\qecho --- Q3b private community feed (second run)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post
WHERE community_id = :pcomm ORDER BY created_at DESC, id DESC LIMIT 20;

\qecho --- Q4 profile page (first run)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post WHERE author_id = :author ORDER BY created_at DESC LIMIT 20;
\qecho --- Q4 profile page (second run)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id, created_at FROM app.post WHERE author_id = :author ORDER BY created_at DESC LIMIT 20;

\qecho --- Q6 search, rare word, through app.search_posts
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id FROM app.search_posts('xylophone');

\qecho --- Q6b search, very common word, through app.search_posts
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT id FROM app.search_posts('music');