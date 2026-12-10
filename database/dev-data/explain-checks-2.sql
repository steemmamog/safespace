\pset pager off
\timing on

SELECT id AS author FROM app.profile ORDER BY id OFFSET 4999 LIMIT 1 \gset

\qecho --- tag sizes, so the plans below can be read
SELECT h.tag, count(*) AS posts
FROM app.post_hashtag ph JOIN app.hashtag h ON h.id = ph.hashtag_id
WHERE h.tag IN ('tag_1', 'tag_50', 'tag_200', 'tag_399')
GROUP BY h.tag ORDER BY posts DESC;

\qecho --- Q7b hashtag search, rare tag: must use ix_post_hashtag_hashtag_id
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT p.id FROM app.hashtag h
JOIN app.post_hashtag ph ON ph.hashtag_id = h.id
JOIN app.post p ON p.id = ph.post_id
WHERE h.tag = 'tag_399' AND p.visibility IN (1, 2)
ORDER BY ph.post_id DESC LIMIT 20;

\qecho --- Q7c hashtag search, mid tag
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT p.id FROM app.hashtag h
JOIN app.post_hashtag ph ON ph.hashtag_id = h.id
JOIN app.post p ON p.id = ph.post_id
WHERE h.tag = 'tag_50' AND p.visibility IN (1, 2)
ORDER BY ph.post_id DESC LIMIT 20;

\qecho --- Q13b people suggestions, bounded to 200 candidates per topic
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT c.profile_id, count(*) AS shared
FROM app.user_topic mine
CROSS JOIN LATERAL (
    SELECT ut.profile_id
    FROM app.user_topic ut
    JOIN app.profile pr ON pr.id = ut.profile_id
    WHERE ut.topic_id = mine.topic_id
      AND ut.profile_id <> mine.profile_id
      AND pr.discoverable AND NOT pr.discovery_hold
      AND pr.deleted_at IS NULL AND pr.onboarded_at IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM app.follow f
                      WHERE f.follower_id = mine.profile_id AND f.followed_id = ut.profile_id)
      AND NOT EXISTS (SELECT 1 FROM app.block b
                      WHERE (b.blocker_id = mine.profile_id AND b.blocked_id = ut.profile_id)
                         OR (b.blocker_id = ut.profile_id AND b.blocked_id = mine.profile_id))
    ORDER BY ut.profile_id DESC
    LIMIT 200
) c
WHERE mine.profile_id = :author
GROUP BY c.profile_id
ORDER BY shared DESC, c.profile_id DESC
LIMIT 20;