\set ECHO queries

INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset b_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset o_
INSERT INTO app.community (join_mode, name, description) VALUES (1, 'Inv', 'Invite-only comment test') RETURNING id \gset inv_
INSERT INTO app.community_member (community_id, profile_id, role) VALUES (:inv_id, :a_id, 1);
INSERT INTO app.community_member (community_id, profile_id, role) VALUES (:inv_id, :b_id, 3);

-- a posts openly, b posts members-only
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, 'open post by a') RETURNING id \gset p1_
SELECT set_config('app.profile_id', :'b_id', false) AS actor_set \gset
INSERT INTO app.post (author_id, community_id, visibility, body)
    VALUES (:b_id, :inv_id, 3, 'members only by b') RETURNING id \gset p2_
-- works: b comments on their own members-only post
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p2_id, :b_id, 'comment by b') RETURNING id \gset c1_

-- a, a member, replies
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p2_id, :a_id, 'reply by a') RETURNING id \gset c2_

-- o is an outsider
SELECT set_config('app.profile_id', :'o_id', false) AS actor_set \gset
-- fails: only members can interact with a community post
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p2_id, :o_id, 'outsider');
-- works: anyone may comment on an open post
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p1_id, :o_id, 'comment by o') RETURNING id \gset c3_
-- fails: row-level security (o comments in a's name)
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p1_id, :a_id, 'forged');
-- fails: row-level security (no person set)
SELECT set_config('app.profile_id', '', false) AS actor_set \gset
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p1_id, :a_id, 'no actor');

-- what each person sees
-- expect 0: nobody is set
SELECT count(*) AS visible FROM app.comment;
-- expect 1: an outsider sees only the comment on the open post
SELECT set_config('app.profile_id', :'o_id', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.comment;
-- expect 3: a member sees all of them
SELECT set_config('app.profile_id', :'b_id', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.comment;

-- deleting and editing
-- expect DELETE 0: an outsider cannot see, so cannot delete, comments on a members-only post
SELECT set_config('app.profile_id', :'o_id', false) AS actor_set \gset
DELETE FROM app.comment WHERE post_id = :p2_id;
-- expect UPDATE 1: a can edit only their own comment
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
UPDATE app.comment SET body = 'edited';
-- expect DELETE 1: the author of the post removes a reply to it
SELECT set_config('app.profile_id', :'b_id', false) AS actor_set \gset
DELETE FROM app.comment WHERE id = :c2_id;
-- expect DELETE 1: the community owner moderates
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
DELETE FROM app.comment WHERE id = :c1_id;
-- expect DELETE 1: a, the author of the open post, removes o's comment on it
DELETE FROM app.comment WHERE id = :c3_id;

-- cleanup
DELETE FROM app.post;
DELETE FROM app.community_member;
DELETE FROM app.community;
DELETE FROM app.profile;