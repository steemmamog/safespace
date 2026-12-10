\pset pager off
\timing on

SELECT id AS h399 FROM app.hashtag WHERE tag = 'tag_399' \gset
SELECT id AS h50 FROM app.hashtag WHERE tag = 'tag_50' \gset

\qecho --- Q7d rare tag, id resolved first: must use ix_post_hashtag_hashtag_id, no Sort
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT p.id FROM app.post_hashtag ph
JOIN app.post p ON p.id = ph.post_id
WHERE ph.hashtag_id = :h399 AND p.visibility IN (1, 2)
ORDER BY ph.post_id DESC LIMIT 20;

\qecho --- Q7e the same in one statement with LATERAL
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT x.id
FROM app.hashtag h
CROSS JOIN LATERAL (
    SELECT p.id
    FROM app.post_hashtag ph
    JOIN app.post p ON p.id = ph.post_id
    WHERE ph.hashtag_id = h.id AND p.visibility IN (1, 2)
    ORDER BY ph.post_id DESC
    LIMIT 20
) x
WHERE h.tag = 'tag_399';

\qecho --- Q7f mid tag, id resolved first
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT p.id FROM app.post_hashtag ph
JOIN app.post p ON p.id = ph.post_id
WHERE ph.hashtag_id = :h50 AND p.visibility IN (1, 2)
ORDER BY ph.post_id DESC LIMIT 20;