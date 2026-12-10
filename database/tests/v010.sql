\set ECHO queries
\set ON_ERROR_ROLLBACK on

INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset b_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset o_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset m_
INSERT INTO app.community (join_mode, name, description) VALUES (3, 'Pub', 'Public test') RETURNING id \gset pub_
INSERT INTO app.community (join_mode, name, description) VALUES (2, 'Apr', 'Approval test') RETURNING id \gset apr_
INSERT INTO app.community (join_mode, name, description) VALUES (1, 'Inv', 'Invite-only test') RETURNING id \gset inv_

-- owner rule
-- fails: a community with members must have an owner
INSERT INTO app.community_member (community_id, profile_id, role) VALUES (:pub_id, :b_id, 3);
-- works
INSERT INTO app.community_member (community_id, profile_id, role)
    VALUES (:pub_id, :a_id, 1), (:apr_id, :a_id, 1), (:inv_id, :a_id, 1);
INSERT INTO app.community_member (community_id, profile_id, role) VALUES (:pub_id, :m_id, 2), (:pub_id, :b_id, 3);
-- fails: the owner cannot be removed while members remain
DELETE FROM app.community_member WHERE community_id = :pub_id AND role = 1;
-- fails: the owner cannot be demoted without a successor
UPDATE app.community_member SET role = 3 WHERE community_id = :pub_id AND role = 1;
-- works: succession in one transaction
BEGIN;
UPDATE app.community_member SET role = 3 WHERE community_id = :pub_id AND profile_id = :a_id;
UPDATE app.community_member SET role = 1 WHERE community_id = :pub_id AND profile_id = :m_id;
COMMIT;
-- works: and back, so the rest of the file has the original roles
BEGIN;
UPDATE app.community_member SET role = 2 WHERE community_id = :pub_id AND profile_id = :m_id;
UPDATE app.community_member SET role = 1 WHERE community_id = :pub_id AND profile_id = :a_id;
COMMIT;

-- posts and ceilings
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, 'platform') RETURNING id \gset p_
-- fails: ck_post_media_ceilings
INSERT INTO app.post_media (post_id, byte_size, width, height, sort_order, content_type, storage_key)
    VALUES (:p_id, 26214401, 10, 10, 0, 1, 'big-a');
-- fails: ck_pending_upload_ceilings
INSERT INTO app.pending_upload (profile_id, byte_size, width, height, content_type, storage_key)
    VALUES (:a_id, 100, 20001, 10, 1, 'big-b');
-- fails: only members can post in a community
INSERT INTO app.post (author_id, community_id, visibility, body) VALUES (:o_id, :pub_id, 2, 'x');
-- works
INSERT INTO app.post (author_id, community_id, visibility, body)
    VALUES (:b_id, :pub_id, 2, 'member post') RETURNING id \gset cp_

-- comments and reactions
-- fails: only members can interact with a community post
INSERT INTO app.comment (post_id, author_id, body) VALUES (:cp_id, :o_id, 'hi');
-- works
INSERT INTO app.comment (post_id, author_id, body) VALUES (:cp_id, :m_id, 'welcome') RETURNING id \gset cm_
-- works: anyone may comment on a platform post
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p_id, :o_id, 'hi platform');
-- fails: only members can interact with a community post
INSERT INTO app.reaction (post_id, profile_id, type) VALUES (:cp_id, :o_id, 1);
-- works
INSERT INTO app.reaction (post_id, profile_id, type) VALUES (:cp_id, :m_id, 1);
-- fails: only members can interact with a community post
INSERT INTO app.comment_reaction (comment_id, profile_id, type) VALUES (:cm_id, :o_id, 1);
-- works
INSERT INTO app.comment_reaction (comment_id, profile_id, type) VALUES (:cm_id, :b_id, 1);

-- invites
-- fails: invites are only for invite-only communities
INSERT INTO app.community_invite (community_id, invitee_id, inviter_id) VALUES (:pub_id, :o_id, :a_id);
-- fails: only members can invite
INSERT INTO app.community_invite (community_id, invitee_id, inviter_id) VALUES (:inv_id, :b_id, :o_id);
-- works
INSERT INTO app.community_invite (community_id, invitee_id, inviter_id) VALUES (:inv_id, :o_id, :a_id);

-- join requests
-- fails: join requests are only for approval communities
INSERT INTO app.join_request (community_id, requester_id) VALUES (:pub_id, :o_id);
-- works
INSERT INTO app.join_request (community_id, requester_id) VALUES (:apr_id, :o_id) RETURNING id \gset jr_
-- fails: members cannot request to join
INSERT INTO app.join_request (community_id, requester_id) VALUES (:apr_id, :a_id);
-- fails: only an owner or moderator can resolve (b is not a member of this community)
UPDATE app.join_request SET status = 2, resolved_at = now(), resolved_by = :b_id WHERE id = :jr_id;
-- works: the owner approves
UPDATE app.join_request SET status = 2, resolved_at = now(), resolved_by = :a_id WHERE id = :jr_id;

-- direct chat
INSERT INTO app.conversation (participant_low_id, participant_high_id, type)
    VALUES (:a_id, :b_id, 1) RETURNING id \gset d_
-- works
INSERT INTO app.conversation_participant (conversation_id, profile_id) VALUES (:d_id, :a_id), (:d_id, :b_id);
-- fails: only the two people in a direct chat can be its participants
INSERT INTO app.conversation_participant (conversation_id, profile_id) VALUES (:d_id, :o_id);
-- fails: only the two people in a direct chat can send in it
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :o_id, 'intruder');
-- works
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :a_id, 'hello') RETURNING id \gset dm_

-- community room
INSERT INTO app.conversation (community_id, type) VALUES (:pub_id, 2) RETURNING id \gset r_
-- fails: only the two people in a direct chat can be its participants (rooms have none)
INSERT INTO app.conversation_participant (conversation_id, profile_id) VALUES (:r_id, :a_id);
-- works: owner and moderator send
INSERT INTO app.message (conversation_id, sender_id, body, expires_at)
    VALUES (:r_id, :a_id, 'announcement', now() + interval '72 hours') RETURNING id \gset rm_
INSERT INTO app.message (conversation_id, sender_id, body, expires_at)
    VALUES (:r_id, :m_id, 'moderator note', now() + interval '72 hours');
-- fails: only owners and moderators can send in a community room
INSERT INTO app.message (conversation_id, sender_id, body, expires_at)
    VALUES (:r_id, :b_id, 'member', now() + interval '72 hours');
-- fails: outsider
INSERT INTO app.message (conversation_id, sender_id, body, expires_at)
    VALUES (:r_id, :o_id, 'outsider', now() + interval '72 hours');
-- fails: reactions are only allowed on community room messages
INSERT INTO app.message_reaction (message_id, profile_id, type) VALUES (:dm_id, :a_id, 1);
-- works: a member reacts
INSERT INTO app.message_reaction (message_id, profile_id, type) VALUES (:rm_id, :b_id, 1);
-- fails: only members can react in a community room
INSERT INTO app.message_reaction (message_id, profile_id, type) VALUES (:rm_id, :o_id, 1);

-- blocks: a blocks b, and nothing works in either direction
INSERT INTO app.block (blocker_id, blocked_id) VALUES (:a_id, :b_id);
-- fails: not permitted (b writes in the direct chat)
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :b_id, 'blocked');
-- fails: not permitted (a writes in the direct chat)
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :a_id, 'blocked too');
-- fails: not permitted (b comments on a's platform post)
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p_id, :b_id, 'blocked');
-- fails: not permitted (a comments on b's community post)
INSERT INTO app.comment (post_id, author_id, body) VALUES (:cp_id, :a_id, 'blocked too');
-- fails: not permitted (follow)
INSERT INTO app.follow (follower_id, followed_id) VALUES (:b_id, :a_id);
-- fails: not permitted (message request)
INSERT INTO app.message_request (sender_id, receiver_id) VALUES (:b_id, :a_id);
DELETE FROM app.block;
-- works: after the block is lifted
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :b_id, 'hello again');

-- cleanup
DELETE FROM app.message_request;
DELETE FROM app.join_request;
DELETE FROM app.community_invite;
DELETE FROM app.post;
DELETE FROM app.conversation;
DELETE FROM app.follow;
DELETE FROM app.community_member;
DELETE FROM app.community;
DELETE FROM app.profile;