\set ECHO queries
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset b_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset c_

SELECT set_config('app.profile_id', :'a_id', false) AS actor \gset
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, 'thread post') RETURNING id \gset p_
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, 'other post') RETURNING id \gset q_

DO $$
DECLARE
    v_me     bigint := app.current_profile_id();
    v_post   bigint;
    v_parent bigint;
BEGIN
    SELECT id INTO v_post FROM app.post WHERE author_id = v_me AND body = 'thread post';
    FOR i IN 1..150 LOOP
        INSERT INTO app.comment (post_id, author_id, parent_id, body)
        VALUES (v_post, v_me, v_parent, 'level ' || i) RETURNING id INTO v_parent;
    END LOOP;
END
$$;
-- fails: level 151
INSERT INTO app.comment (post_id, author_id, parent_id, body)
    SELECT post_id, :a_id, id, 'too deep' FROM app.comment WHERE depth = 150;
-- fails: reply on a different post
INSERT INTO app.comment (post_id, author_id, parent_id, body)
    SELECT :q_id, :a_id, id, 'wrong post' FROM app.comment WHERE depth = 1;

-- expect UPDATE 1, then t
UPDATE app.comment SET body = 'fixed' WHERE depth = 1;
SELECT edited_at IS NOT NULL AS edited FROM app.comment WHERE body = 'fixed';
INSERT INTO app.comment (post_id, author_id, created_at, body)
    VALUES (:q_id, :a_id, now() - interval '1 hour', 'old comment') RETURNING id \gset o_
-- fails: too late
UPDATE app.comment SET body = 'late' WHERE id = :o_id;
-- fails: permission denied
UPDATE app.comment SET edited_at = NULL;

-- expect UPDATE 1
UPDATE app.post SET body = 'thread post, fixed' WHERE id = :p_id;
INSERT INTO app.post (author_id, visibility, topic_id, created_at, body)
    VALUES (:a_id, 1, 1, now() - interval '1 hour', 'old post') RETURNING id \gset op_
-- fails: too late
UPDATE app.post SET body = 'late' WHERE id = :op_id;

SELECT set_config('app.profile_id', :'b_id', false) AS actor \gset
-- expect UPDATE 0: not b's comments
UPDATE app.comment SET body = 'not mine' WHERE depth = 1;
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p_id, :b_id, 'by b') RETURNING id \gset bc_
INSERT INTO app.block (blocker_id, blocked_id) VALUES (:b_id, :c_id);
INSERT INTO app.post (author_id, visibility, topic_id, body, is_quote, quoted_post_id)
    VALUES (:b_id, 1, 1, '', true, :q_id) RETURNING id \gset r_
-- fails: a plain repost cannot gain text
UPDATE app.post SET body = 'now with words' WHERE id = :r_id;

SELECT set_config('app.profile_id', :'c_id', false) AS actor \gset
-- fails: reply across a block
INSERT INTO app.comment (post_id, author_id, parent_id, body) VALUES (:p_id, :c_id, :bc_id, 'blocked');

SELECT set_config('app.profile_id', :'a_id', false) AS actor \gset
-- expect DELETE 1, then 0: the whole thread goes
DELETE FROM app.comment WHERE body = 'fixed';
SELECT count(*) AS replies_left FROM app.comment WHERE depth > 1;

-- cleanup
DELETE FROM app.post;
DELETE FROM app.block;
DELETE FROM app.profile;
