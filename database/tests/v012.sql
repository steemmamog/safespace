\set ECHO queries

INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset o_
INSERT INTO app.community (join_mode, name, description) VALUES (1, 'Inv', 'Invite-only search test') RETURNING id \gset inv_
INSERT INTO app.community_member (community_id, profile_id, role) VALUES (:inv_id, :a_id, 1);

SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, 'zebra in the open');
INSERT INTO app.post (author_id, community_id, visibility, body) VALUES (:a_id, :inv_id, 3, 'zebra in secret');
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, 'giraffe only');

-- expect 1: the open post only (a members-only post is never searchable, even for a member)
SELECT count(*) AS found FROM app.search_posts('zebra');
-- expect 2: two open posts match
SELECT count(*) AS found FROM app.search_posts('zebra or giraffe');
-- expect 1: the limit applies
SELECT count(*) AS found FROM app.search_posts('zebra or giraffe', 1);
-- expect 1: an outsider finds the same open post
SELECT set_config('app.profile_id', :'o_id', false) AS actor_set \gset
SELECT count(*) AS found FROM app.search_posts('zebra');
-- expect 0: with nobody set, search returns nothing
SELECT set_config('app.profile_id', '', false) AS actor_set \gset
SELECT count(*) AS found FROM app.search_posts('zebra');

-- cleanup
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
DELETE FROM app.post;
DELETE FROM app.community_member;
DELETE FROM app.community;
DELETE FROM app.profile;