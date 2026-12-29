\set ECHO queries
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset b_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset c_

SELECT set_config('app.profile_id', :'a_id', false) AS actor \gset
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, 'original zebra') RETURNING id \gset p_
INSERT INTO app.block (blocker_id, blocked_id) VALUES (:a_id, :c_id);
-- fails: blank post that is not a repost
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, '');

SELECT set_config('app.profile_id', :'b_id', false) AS actor \gset
INSERT INTO app.post (author_id, visibility, topic_id, body, is_quote, quoted_post_id) VALUES (:b_id, 1, 1, '', true, :p_id) RETURNING id \gset r_
-- fails: second plain repost
INSERT INTO app.post (author_id, visibility, topic_id, body, is_quote, quoted_post_id) VALUES (:b_id, 1, 1, '', true, :p_id);
INSERT INTO app.post (author_id, visibility, topic_id, body, is_quote, quoted_post_id) VALUES (:b_id, 1, 1, 'my take', true, :p_id) RETURNING id \gset q_
-- fails: repost of a plain repost
INSERT INTO app.post (author_id, visibility, topic_id, body, is_quote, quoted_post_id) VALUES (:b_id, 1, 1, 'again', true, :r_id);
INSERT INTO app.saved_post (profile_id, post_id) VALUES (:b_id, :p_id);
-- fails: saving in another person's name
INSERT INTO app.saved_post (profile_id, post_id) VALUES (:a_id, :p_id);
-- expect UPDATE 0: not b's post
UPDATE app.post SET archived_at = now() WHERE id = :p_id;

SELECT set_config('app.profile_id', :'c_id', false) AS actor \gset
-- fails: blocked
INSERT INTO app.post (author_id, visibility, topic_id, body, is_quote, quoted_post_id) VALUES (:c_id, 1, 1, '', true, :p_id);
-- expect 0: saves are private
SELECT count(*) AS visible FROM app.saved_post;

SELECT set_config('app.profile_id', :'a_id', false) AS actor \gset
-- fails: permission denied (only the database sets edited_at)
UPDATE app.post SET edited_at = NULL WHERE id = :p_id;
-- expect UPDATE 1
UPDATE app.post SET archived_at = now() WHERE id = :p_id;
-- expect 1: the author still sees it
SELECT count(*) AS visible FROM app.post WHERE id = :p_id;

SELECT set_config('app.profile_id', :'b_id', false) AS actor \gset
-- expect 0 and 0: hidden from others and from search
SELECT count(*) AS visible FROM app.post WHERE id = :p_id;
SELECT count(*) AS found FROM app.search_posts('zebra');
-- fails: comment on an archived post
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p_id, :b_id, 'hello');
-- fails: repost an archived post
INSERT INTO app.post (author_id, visibility, topic_id, body, is_quote, quoted_post_id) VALUES (:b_id, 1, 1, 'still here', true, :p_id);

SELECT set_config('app.profile_id', :'a_id', false) AS actor \gset
DELETE FROM app.post WHERE id = :p_id;
SELECT set_config('app.profile_id', :'b_id', false) AS actor \gset
-- expect 0: the plain repost went with the original
SELECT count(*) AS visible FROM app.post WHERE id = :r_id;
-- expect 1: the repost with a comment stayed
SELECT count(*) AS visible FROM app.post WHERE id = :q_id AND quoted_post_id IS NULL;
-- expect 0: the save went too
SELECT count(*) AS visible FROM app.saved_post;

-- cleanup
DELETE FROM app.post;
DELETE FROM app.block;
DELETE FROM app.profile;
