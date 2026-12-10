\set ECHO queries

-- setup: two profiles and a public community (a owns it, b is a member)
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset b_
INSERT INTO app.community (join_mode, name, description) VALUES (3, 'Room test', 'Community for room tests') RETURNING id \gset c_
INSERT INTO app.community_member (community_id, profile_id, role) VALUES (:c_id, :a_id, 1);
INSERT INTO app.community_member (community_id, profile_id, role) VALUES (:c_id, :b_id, 3);

-- conversation shape: each of these fails with ck_conversation_shape
INSERT INTO app.conversation (participant_low_id, participant_high_id, type) VALUES (:b_id, :a_id, 1);
INSERT INTO app.conversation (participant_low_id, participant_high_id, type) VALUES (:a_id, :a_id, 1);
INSERT INTO app.conversation (community_id, participant_low_id, participant_high_id, type) VALUES (:c_id, :a_id, :b_id, 1);
INSERT INTO app.conversation (community_id, participant_low_id, participant_high_id, type) VALUES (:c_id, :a_id, :b_id, 2);
INSERT INTO app.conversation (community_id, type) VALUES (:c_id, 3);

-- works: a direct chat
INSERT INTO app.conversation (participant_low_id, participant_high_id, type) VALUES (:a_id, :b_id, 1) RETURNING id \gset d_
-- fails: uq_conversation_direct_pair
INSERT INTO app.conversation (participant_low_id, participant_high_id, type) VALUES (:a_id, :b_id, 1);
-- works: a community room
INSERT INTO app.conversation (community_id, type) VALUES (:c_id, 2) RETURNING id \gset r_
-- fails: uq_conversation_room_community
INSERT INTO app.conversation (community_id, type) VALUES (:c_id, 2);

-- participants
-- works
INSERT INTO app.conversation_participant (conversation_id, profile_id) VALUES (:d_id, :a_id);
-- fails: pk_conversation_participant
INSERT INTO app.conversation_participant (conversation_id, profile_id) VALUES (:d_id, :a_id);
-- fails: only the two people in a direct chat can be its participants
INSERT INTO app.conversation_participant (conversation_id, profile_id) VALUES (:d_id, 999999);

-- messages
-- fails: ck_message_content
INSERT INTO app.message (conversation_id, sender_id) VALUES (:d_id, :a_id);
-- fails: ck_message_body_length
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :a_id, '');
-- fails: ck_message_body_not_blank
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :a_id, '   ');
-- fails: ck_message_body_length
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :a_id, repeat('x', 8001));
-- fails: ck_message_image_columns (image key without a content type)
INSERT INTO app.message (conversation_id, sender_id, body, image_key, image_expires_at)
    VALUES (:d_id, :a_id, 'hi', 'img-x', now() + interval '7 days');
-- fails: ck_message_image_content_type
INSERT INTO app.message (conversation_id, sender_id, image_content_type, image_key, image_expires_at)
    VALUES (:d_id, :a_id, 9, 'img-y', now() + interval '7 days');
-- works: text only
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :a_id, 'hello');
-- works: image only
INSERT INTO app.message (conversation_id, sender_id, image_content_type, image_key, image_expires_at)
    VALUES (:d_id, :a_id, 1, 'img-a', now() + interval '7 days');
-- fails: uq_message_image_key
INSERT INTO app.message (conversation_id, sender_id, image_content_type, image_key, image_expires_at)
    VALUES (:d_id, :b_id, 1, 'img-a', now() + interval '7 days');
-- fails: direct image without image_expires_at (trigger)
INSERT INTO app.message (conversation_id, sender_id, image_content_type, image_key)
    VALUES (:d_id, :a_id, 1, 'img-t1');
-- works: a room message from the owner
INSERT INTO app.message (conversation_id, sender_id, body, expires_at)
    VALUES (:r_id, :a_id, 'announcement', now() + interval '72 hours') RETURNING id \gset rm_
-- fails: room image with image_expires_at (trigger)
INSERT INTO app.message (conversation_id, sender_id, image_content_type, image_key, image_expires_at, expires_at)
    VALUES (:r_id, :a_id, 1, 'img-t2', now() + interval '7 days', now() + interval '72 hours');
-- works: room image without image_expires_at
INSERT INTO app.message (conversation_id, sender_id, image_content_type, image_key, expires_at)
    VALUES (:r_id, :a_id, 1, 'img-r', now() + interval '72 hours');
-- works: the expiry job clears a direct image key
UPDATE app.message SET image_key = NULL WHERE image_key = 'img-a';
-- fails: conversation.type cannot change
UPDATE app.conversation SET type = 2 WHERE id = :d_id;

-- message reactions (room messages only)
-- fails: ck_message_reaction_type
INSERT INTO app.message_reaction (message_id, profile_id, type) VALUES (:rm_id, :b_id, 7);
-- works
INSERT INTO app.message_reaction (message_id, profile_id, type) VALUES (:rm_id, :b_id, 1);
-- fails: pk_message_reaction
INSERT INTO app.message_reaction (message_id, profile_id, type) VALUES (:rm_id, :b_id, 2);

-- message requests
-- fails: ck_message_request_not_self
INSERT INTO app.message_request (sender_id, receiver_id) VALUES (:a_id, :a_id);
-- works
INSERT INTO app.message_request (sender_id, receiver_id) VALUES (:a_id, :b_id) RETURNING id \gset q_
-- fails: uq_message_request_pending
INSERT INTO app.message_request (sender_id, receiver_id) VALUES (:a_id, :b_id);
-- fails: ck_message_request_resolved
INSERT INTO app.message_request (sender_id, receiver_id, status) VALUES (:b_id, :a_id, 2);
-- fails: ck_message_request_intro
INSERT INTO app.message_request (sender_id, receiver_id, intro) VALUES (:b_id, :a_id, repeat('x', 201));
-- works: after a decline the sender can ask again
UPDATE app.message_request SET status = 3, resolved_at = now() WHERE id = :q_id;
INSERT INTO app.message_request (sender_id, receiver_id) VALUES (:a_id, :b_id);

-- the profile is protected while it has content
-- fails: RESTRICT
DELETE FROM app.profile WHERE id = :a_id;

-- cascades: deleting the direct chat removes its messages and participants (expect 0 and 0)
DELETE FROM app.conversation WHERE id = :d_id;
SELECT (SELECT count(*) FROM app.message WHERE conversation_id = :d_id) AS direct_messages,
       (SELECT count(*) FROM app.conversation_participant)              AS participants;

-- a community with members cannot be deleted
-- fails: RESTRICT
DELETE FROM app.community WHERE id = :c_id;
DELETE FROM app.community_member;
-- deleting the community removes its room, messages and reactions (expect all 0)
DELETE FROM app.community WHERE id = :c_id;
SELECT (SELECT count(*) FROM app.conversation)     AS conversations,
       (SELECT count(*) FROM app.message)          AS messages,
       (SELECT count(*) FROM app.message_reaction) AS reactions;

-- cleanup
DELETE FROM app.message_request;
DELETE FROM app.object_deletion_queue;
DELETE FROM app.profile;