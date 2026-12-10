-- fake-data.sql: about 10,000 users for index and purge checks.
-- LOCAL DEV ONLY. Run on an empty, freshly rebuilt database, as safespace_owner.
-- The guard triggers still fire, so the data respects every rule. It takes a few minutes.
-- Blocks are created last, because a block forbids further contact.

\set ON_ERROR_STOP on
\timing on

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM app.profile) THEN
        RAISE EXCEPTION 'fake data needs an empty database: rebuild first';
    END IF;
END
$$;

-- 1. profiles
INSERT INTO app.profile (created_at, onboarded_at, nickname_set_at, avatar_id, nickname, bio)
SELECT s.t, s.t + interval '5 minutes', s.t + interval '2 minutes', (s.i % 12)::smallint,
       'user_' || s.i, CASE WHEN s.i % 3 = 0 THEN 'Bio of user ' || s.i END
FROM (SELECT i, now() - random() * interval '180 days' AS t FROM generate_series(1, 10000) AS i) s;

-- numbered helper tables (temporary), so random picks never assume ids start at 1
CREATE TEMP TABLE tp AS SELECT row_number() OVER (ORDER BY id)::int AS n, id FROM app.profile;
CREATE TEMP TABLE tt AS SELECT row_number() OVER (ORDER BY sort_order)::int AS n, id FROM app.topic WHERE is_active;
CREATE UNIQUE INDEX ON tp (n);
CREATE UNIQUE INDEX ON tt (n);

-- 2. topic picks: 3 to 5 each
INSERT INTO app.user_topic (profile_id, topic_id)
SELECT tp.id, t.id
FROM tp
CROSS JOIN LATERAL (SELECT tt.id FROM tt ORDER BY random() LIMIT (3 + tp.n % 3)) t;

-- 3. follows: skewed, so a few profiles are very popular
INSERT INTO app.follow (follower_id, followed_id, created_at)
SELECT a.id, b.id, now() - random() * interval '90 days'
FROM (SELECT 1 + floor(random() * 10000)::int AS x,
             1 + floor(10000 * power(random(), 3))::int AS y
      FROM generate_series(1, 320000)) g
JOIN tp a ON a.n = g.x
JOIN tp b ON b.n = g.y
WHERE g.x <> g.y
ON CONFLICT DO NOTHING;

-- 4. communities: 10 invite-only, about 20 approval, about 20 public
INSERT INTO app.community (created_at, join_mode, name, description)
SELECT now() - random() * interval '150 days',
       (CASE WHEN i % 5 = 0 THEN 1 WHEN i % 2 = 0 THEN 2 ELSE 3 END)::smallint,
       'Community ' || i, 'Fake community number ' || i
FROM generate_series(1, 50) AS i;

CREATE TEMP TABLE tc AS SELECT row_number() OVER (ORDER BY id)::int AS n, id, join_mode FROM app.community;

INSERT INTO app.community_topic (community_id, topic_id)
SELECT tc.id, t.id
FROM tc
CROSS JOIN LATERAL (SELECT tt.id FROM tt ORDER BY random() LIMIT (1 + tc.n % 3)) t;

-- owners first, so the owner rule holds at every commit
INSERT INTO app.community_member (community_id, profile_id, role, joined_at)
SELECT tc.id, tp.id, 1, now() - interval '150 days'
FROM tc JOIN tp ON tp.n = tc.n;

-- 20 to 399 members each, then two moderators per community
INSERT INTO app.community_member (community_id, profile_id, role, joined_at)
SELECT tc.id, p.id, 3, now() - random() * interval '120 days'
FROM tc
CROSS JOIN LATERAL (
    SELECT tp.id FROM tp WHERE tp.n <> tc.n ORDER BY random() LIMIT (20 + (tc.n * 37) % 380)
) p;

UPDATE app.community_member m SET role = 2
FROM (SELECT community_id, profile_id,
             row_number() OVER (PARTITION BY community_id ORDER BY random()) AS rn
      FROM app.community_member WHERE role = 3) x
WHERE m.community_id = x.community_id AND m.profile_id = x.profile_id AND x.rn <= 2;

-- 5. hashtags: 400, a fifth unmapped
INSERT INTO app.hashtag (tag, topic_id)
SELECT 'tag_' || i,
       CASE WHEN i % 5 <> 0 THEN (SELECT tt.id FROM tt WHERE tt.n = 1 + i % 18) END
FROM generate_series(1, 400) AS i;
CREATE TEMP TABLE tht AS SELECT row_number() OVER (ORDER BY id)::int AS n, id FROM app.hashtag;
CREATE UNIQUE INDEX ON tht (n);

-- 6. posts: 150,000 platform and 50,000 community (by members, visibility from the join mode)
INSERT INTO app.post (author_id, created_at, topic_id, visibility, body)
SELECT a.id, now() - random() * interval '120 days', t.id, 1,
       'Post ' || g.i || ' about ' || (ARRAY['music','games','books','travel','food','art'])[1 + g.i % 6]
       || CASE WHEN g.i % 100 = 0 THEN ' xylophone' ELSE '' END
FROM (SELECT i,
             1 + floor(random() * 10000)::int AS au,
             1 + floor(random() * (SELECT count(*) FROM tt))::int AS tn
      FROM generate_series(1, 150000) AS i) g
JOIN tp a ON a.n = g.au
JOIN tt t ON t.n = g.tn;

CREATE TEMP TABLE tm AS
SELECT row_number() OVER ()::int AS n, community_id, profile_id FROM app.community_member;
CREATE UNIQUE INDEX ON tm (n);

INSERT INTO app.post (author_id, community_id, created_at, visibility, body)
SELECT m.profile_id, m.community_id, now() - random() * interval '100 days',
       (CASE WHEN c.join_mode = 3 THEN 2 ELSE 3 END)::smallint,
       'Community post ' || g.i
FROM (SELECT i, 1 + floor(random() * (SELECT count(*) FROM tm))::int AS pick
      FROM generate_series(1, 50000) AS i) g
JOIN tm m ON m.n = g.pick
JOIN app.community c ON c.id = m.community_id;

CREATE TEMP TABLE tpp AS
SELECT row_number() OVER ()::int AS n, id, author_id, created_at FROM app.post WHERE community_id IS NULL;
CREATE TEMP TABLE tpc AS
SELECT row_number() OVER ()::int AS n, id, community_id, created_at FROM app.post WHERE community_id IS NOT NULL;
CREATE UNIQUE INDEX ON tpp (n);
CREATE UNIQUE INDEX ON tpc (n);

-- 7. media on 20,000 platform posts, and hashtags (skewed, so a few tags are very busy)
INSERT INTO app.post_media (post_id, byte_size, width, height, sort_order, content_type, storage_key)
SELECT p.id, 200000 + i * 7 % 900000, 1080, 1080, 0, 1, 'fake-media-' || i
FROM generate_series(1, 20000) AS i
JOIN tpp p ON p.n = i;

INSERT INTO app.post_hashtag (post_id, hashtag_id)
SELECT p.id, h.id
FROM (SELECT 1 + floor(random() * (SELECT count(*) FROM tpp))::int AS pn,
             1 + floor(power(random(), 2) * 400)::int AS hn
      FROM generate_series(1, 350000)) g
JOIN tpp p ON p.n = g.pn
JOIN tht h ON h.n = g.hn
ON CONFLICT DO NOTHING;

-- 8. comments (200,000 on platform posts, 30,000 by members on community posts) and reactions
INSERT INTO app.comment (post_id, author_id, created_at, body)
SELECT p.id, a.id, LEAST(now(), p.created_at + random() * interval '10 days'), 'Comment ' || g.i
FROM (SELECT i,
             1 + floor(random() * (SELECT count(*) FROM tpp))::int AS pn,
             1 + floor(random() * 10000)::int AS au
      FROM generate_series(1, 200000) AS i) g
JOIN tpp p ON p.n = g.pn
JOIN tp a ON a.n = g.au;

INSERT INTO app.comment (post_id, author_id, created_at, body)
SELECT p.id, m.profile_id, LEAST(now(), p.created_at + random() * interval '5 days'), 'Member comment ' || g.i
FROM (SELECT i, 1 + floor(random() * (SELECT count(*) FROM tpc))::int AS pn
      FROM generate_series(1, 30000) AS i) g
JOIN tpc p ON p.n = g.pn
CROSS JOIN LATERAL (
    SELECT cm.profile_id FROM app.community_member cm
    WHERE cm.community_id = p.community_id ORDER BY random() LIMIT 1
) m;

INSERT INTO app.reaction (post_id, profile_id, created_at, type)
SELECT p.id, a.id, now() - random() * interval '60 days', (1 + floor(random() * 6))::smallint
FROM (SELECT 1 + floor(random() * (SELECT count(*) FROM tpp))::int AS pn,
             1 + floor(random() * 10000)::int AS au
      FROM generate_series(1, 500000)) g
JOIN tpp p ON p.n = g.pn
JOIN tp a ON a.n = g.au
ON CONFLICT DO NOTHING;

-- 9. direct chats: about 3,000 chats of 15 messages; 30 community rooms of 40 messages with reactions
INSERT INTO app.conversation (participant_low_id, participant_high_id, created_at, type)
SELECT LEAST(a.id, b.id), GREATEST(a.id, b.id), now() - random() * interval '60 days', 1
FROM (SELECT 1 + floor(random() * 10000)::int AS x, 1 + floor(random() * 10000)::int AS y
      FROM generate_series(1, 3000)) g
JOIN tp a ON a.n = g.x
JOIN tp b ON b.n = g.y
WHERE g.x <> g.y
ON CONFLICT DO NOTHING;

INSERT INTO app.conversation_participant (conversation_id, profile_id)
SELECT id, participant_low_id FROM app.conversation WHERE type = 1
UNION ALL
SELECT id, participant_high_id FROM app.conversation WHERE type = 1;

INSERT INTO app.message (conversation_id, sender_id, created_at, body)
SELECT c.id,
       CASE WHEN random() < 0.5 THEN c.participant_low_id ELSE c.participant_high_id END,
       LEAST(now(), c.created_at + g * interval '1 hour'),
       'DM message ' || g
FROM app.conversation c
CROSS JOIN generate_series(1, 15) AS g
WHERE c.type = 1;

INSERT INTO app.conversation (community_id, created_at, type)
SELECT id, now() - interval '30 days', 2 FROM tc WHERE n <= 30;

INSERT INTO app.message (conversation_id, sender_id, created_at, expires_at, body)
SELECT r.id, s.profile_id, now() - interval '2 days' + g * interval '1 hour',
       now() + interval '70 hours', 'Room message ' || g
FROM app.conversation r
CROSS JOIN generate_series(1, 40) AS g
CROSS JOIN LATERAL (
    SELECT cm.profile_id FROM app.community_member cm
    WHERE cm.community_id = r.community_id AND cm.role IN (1, 2)
    ORDER BY random() LIMIT 1
) s
WHERE r.type = 2;

INSERT INTO app.message_reaction (message_id, profile_id, created_at, type)
SELECT m.id, s.profile_id, now(), (1 + floor(random() * 6))::smallint
FROM app.message m
JOIN app.conversation c ON c.id = m.conversation_id AND c.type = 2
CROSS JOIN LATERAL (
    SELECT cm.profile_id FROM app.community_member cm
    WHERE cm.community_id = c.community_id ORDER BY random() LIMIT 3
) s;

-- 10. message requests, join requests, notifications, reports, accounts
INSERT INTO app.message_request (sender_id, receiver_id, created_at)
SELECT a.id, b.id, now() - random() * interval '30 days'
FROM (SELECT 1 + floor(random() * 10000)::int AS x, 1 + floor(random() * 10000)::int AS y
      FROM generate_series(1, 4000)) g
JOIN tp a ON a.n = g.x
JOIN tp b ON b.n = g.y
WHERE g.x <> g.y
ON CONFLICT DO NOTHING;

INSERT INTO app.message_request (sender_id, receiver_id, created_at, resolved_at, status)
SELECT a.id, b.id, now() - interval '20 days', now() - interval '10 days', 3
FROM (SELECT 1 + floor(random() * 10000)::int AS x, 1 + floor(random() * 10000)::int AS y
      FROM generate_series(1, 1000)) g
JOIN tp a ON a.n = g.x
JOIN tp b ON b.n = g.y
WHERE g.x <> g.y;

INSERT INTO app.join_request (community_id, requester_id, created_at)
SELECT c.id, a.id, now() - random() * interval '20 days'
FROM (SELECT 1 + floor(random() * 50)::int AS cn, 1 + floor(random() * 10000)::int AS x
      FROM generate_series(1, 4000)) g
JOIN tc c ON c.n = g.cn AND c.join_mode = 2
JOIN tp a ON a.n = g.x
WHERE NOT EXISTS (SELECT 1 FROM app.community_member m WHERE m.community_id = c.id AND m.profile_id = a.id)
ON CONFLICT DO NOTHING;

INSERT INTO app.notification (recipient_id, actor_id, created_at, read_at, type)
SELECT r.id, a.id, now() - random() * interval '30 days',
       CASE WHEN random() < 0.6 THEN now() END,
       (1 + floor(random() * 6))::smallint
FROM (SELECT 1 + floor(random() * 10000)::int AS rn, 1 + floor(random() * 10000)::int AS an
      FROM generate_series(1, 100000)) g
JOIN tp r ON r.n = g.rn
JOIN tp a ON a.n = g.an;

INSERT INTO app.report (reporter_id, target_profile_id, target_id, created_at, target_type, reason, status, snapshot)
SELECT r.id, p.author_id, p.id, now() - random() * interval '60 days', 1,
       (1 + floor(random() * 5))::smallint,
       (CASE WHEN random() < 0.2 THEN 1 ELSE 3 END)::smallint,
       '{}'::jsonb
FROM (SELECT 1 + floor(random() * 10000)::int AS rn,
             1 + floor(random() * (SELECT count(*) FROM tpp))::int AS pn
      FROM generate_series(1, 3000)) g
JOIN tp r ON r.n = g.rn
JOIN tpp p ON p.n = g.pn
ON CONFLICT DO NOTHING;

INSERT INTO identity.account (profile_id, verified_at, google_sub_hash, clerk_user_hash)
SELECT id, now() - interval '100 days',
       sha256(convert_to('google-' || n, 'UTF8')),
       sha256(convert_to('clerk-' || n, 'UTF8'))
FROM tp;

-- 11. mutes and blocks last; a block removes follows between the two
INSERT INTO app.mute (muter_id, muted_id)
SELECT a.id, b.id
FROM (SELECT 1 + floor(random() * 10000)::int AS x, 1 + floor(random() * 10000)::int AS y
      FROM generate_series(1, 8000)) g
JOIN tp a ON a.n = g.x
JOIN tp b ON b.n = g.y
WHERE g.x <> g.y
ON CONFLICT DO NOTHING;

INSERT INTO app.block (blocker_id, blocked_id)
SELECT a.id, b.id
FROM (SELECT 1 + floor(random() * 10000)::int AS x, 1 + floor(random() * 10000)::int AS y
      FROM generate_series(1, 4000)) g
JOIN tp a ON a.n = g.x
JOIN tp b ON b.n = g.y
WHERE g.x <> g.y
ON CONFLICT DO NOTHING;

DELETE FROM app.follow f
USING app.block b
WHERE (f.follower_id = b.blocker_id AND f.followed_id = b.blocked_id)
   OR (f.follower_id = b.blocked_id AND f.followed_id = b.blocker_id);

-- 12. statistics, so the planner knows the data exists, then a summary
ANALYZE;

SELECT relname, reltuples::bigint AS rows
FROM pg_class
WHERE relnamespace IN ('app'::regnamespace, 'identity'::regnamespace) AND relkind = 'r'
ORDER BY reltuples DESC;