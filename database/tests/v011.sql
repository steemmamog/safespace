\set ECHO queries

-- setup: profiles, communities and memberships are not row-level secured
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset b_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset o_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset x_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset c_
INSERT INTO app.community (join_mode, name, description) VALUES (3, 'Pub', 'Public RLS test') RETURNING id \gset pub_
INSERT INTO app.community (join_mode, name, description) VALUES (1, 'Inv', 'Invite-only RLS test') RETURNING id \gset inv_
INSERT INTO app.community_member (community_id, profile_id, role) VALUES (:pub_id, :a_id, 1), (:inv_id, :a_id, 1);
INSERT INTO app.community_member (community_id, profile_id, role)
    VALUES (:pub_id, :b_id, 3), (:inv_id, :b_id, 3), (:inv_id, :x_id, 3);

-- POSTS
-- fails: row-level security (no person set)
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, 'no actor');

-- acting as a
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
-- works
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, 'platform by a') RETURNING id \gset p1_
INSERT INTO app.post (author_id, community_id, visibility, body)
    VALUES (:a_id, :pub_id, 2, 'public community by a') RETURNING id \gset p2_
-- fails: row-level security (a posts in b's name)
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:b_id, 1, 1, 'forged');

-- acting as b
SELECT set_config('app.profile_id', :'b_id', false) AS actor_set \gset
-- works: members-only posts
INSERT INTO app.post (author_id, community_id, visibility, body)
    VALUES (:b_id, :inv_id, 3, 'members only by b') RETURNING id \gset p3_

-- acting as x, who then leaves the invite-only community
SELECT set_config('app.profile_id', :'x_id', false) AS actor_set \gset
INSERT INTO app.post (author_id, community_id, visibility, body)
    VALUES (:x_id, :inv_id, 3, 'members only by x') RETURNING id \gset p4_
DELETE FROM app.community_member WHERE community_id = :inv_id AND profile_id = :x_id;

-- what each person sees
-- expect 0: nobody is set
SELECT set_config('app.profile_id', '', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.post;
-- expect 2: an outsider sees the platform post and the public-community post only
SELECT set_config('app.profile_id', :'o_id', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.post;
-- expect 4: members see everything
SELECT set_config('app.profile_id', :'b_id', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.post;
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.post;
-- expect 3: x left the community, so x keeps the open posts and their own, not b's
SELECT set_config('app.profile_id', :'x_id', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.post;

-- deleting
-- expect DELETE 0: an outsider cannot delete someone else's post
SELECT set_config('app.profile_id', :'o_id', false) AS actor_set \gset
DELETE FROM app.post WHERE id = :p1_id;
-- expect DELETE 1: an author deletes their own post
SELECT set_config('app.profile_id', :'b_id', false) AS actor_set \gset
DELETE FROM app.post WHERE id = :p3_id;
-- expect DELETE 0: a member cannot delete another member's post
DELETE FROM app.post WHERE id = :p4_id;
-- expect DELETE 1: the owner moderates, even for a member who left
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
DELETE FROM app.post WHERE id = :p4_id;
-- expect UPDATE 0: posts are never edited
-- Since V014 this fails with "permission denied": only archived_at may be updated.
UPDATE app.post SET body = 'edited' WHERE id = :p1_id;

-- MESSAGES
INSERT INTO app.conversation (participant_low_id, participant_high_id, type)
    VALUES (:a_id, :b_id, 1) RETURNING id \gset d_
INSERT INTO app.conversation (community_id, type) VALUES (:pub_id, 2) RETURNING id \gset r_
-- fails: row-level security (no person set)
SELECT set_config('app.profile_id', '', false) AS actor_set \gset
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :a_id, 'no actor');
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
-- works
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :a_id, 'dm from a');
INSERT INTO app.message (conversation_id, sender_id, body, expires_at)
    VALUES (:r_id, :a_id, 'room old', now() + interval '72 hours');
-- works, but nobody sees it: it has already expired
INSERT INTO app.message (conversation_id, sender_id, body, expires_at)
    VALUES (:r_id, :a_id, 'room expired', now() - interval '1 hour');
-- fails: row-level security (a writes in b's name)
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :b_id, 'forged');
-- c joins the room after 'room old' was sent, then a writes again
INSERT INTO app.community_member (community_id, profile_id, role) VALUES (:pub_id, :c_id, 3);
INSERT INTO app.message (conversation_id, sender_id, body, expires_at)
    VALUES (:r_id, :a_id, 'room new', now() + interval '72 hours');

-- what each person sees
-- expect 0: nobody is set
SELECT set_config('app.profile_id', '', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.message;
-- expect 0: an outsider sees no chats
SELECT set_config('app.profile_id', :'o_id', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.message;
-- expect 3: the direct chat, plus 'room old' and 'room new' (the expired one is hidden)
SELECT set_config('app.profile_id', :'b_id', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.message;
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.message;
-- expect 1: c joined later, so only 'room new', and no direct chat
SELECT set_config('app.profile_id', :'c_id', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.message;

-- expect DELETE 0 and UPDATE 0: only the expiry job and the purge change messages
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
DELETE FROM app.message;
UPDATE app.message SET body = 'edited';

-- NOTIFICATIONS
-- works: a notifies b
INSERT INTO app.notification (recipient_id, actor_id, type, target_id, target_type)
    VALUES (:b_id, :a_id, 1, 123, 1);
-- fails: row-level security (a sends a notice in b's name)
INSERT INTO app.notification (recipient_id, actor_id, type) VALUES (:b_id, :b_id, 6);
-- fails: row-level security (a notice with no actor is written by the orchestrator)
INSERT INTO app.notification (recipient_id, type) VALUES (:b_id, 6);
-- expect 0: a cannot read b's notice
SELECT count(*) AS visible FROM app.notification;
-- expect 0: neither can an outsider
SELECT set_config('app.profile_id', :'o_id', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.notification;
-- expect 1: b can
SELECT set_config('app.profile_id', :'b_id', false) AS actor_set \gset
SELECT count(*) AS visible FROM app.notification;
-- expect UPDATE 1: b marks it read
UPDATE app.notification SET read_at = now() WHERE recipient_id = :b_id;
-- expect UPDATE 0 and DELETE 0: a cannot change or delete b's notice
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
UPDATE app.notification SET read_at = NULL WHERE recipient_id = :b_id;
DELETE FROM app.notification;
-- expect DELETE 1: b removes their own notice
SELECT set_config('app.profile_id', :'b_id', false) AS actor_set \gset
DELETE FROM app.notification;

-- cleanup: a is the author and the owner, so a can delete the remaining posts
SELECT set_config('app.profile_id', :'a_id', false) AS actor_set \gset
DELETE FROM app.post;
DELETE FROM app.conversation;
DELETE FROM app.community_member;
DELETE FROM app.community;
DELETE FROM app.profile;