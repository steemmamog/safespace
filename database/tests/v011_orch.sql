\set ECHO queries

INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset b_

-- works: with no person set, the orchestrator reads and writes everything
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, 'by the orchestrator') RETURNING id \gset p_
INSERT INTO app.conversation (participant_low_id, participant_high_id, type)
    VALUES (:a_id, :b_id, 1) RETURNING id \gset d_
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :a_id, 'dm') RETURNING id \gset m_
INSERT INTO app.notification (recipient_id, type) VALUES (:b_id, 6) RETURNING id \gset n_
-- expect 1, 1 and 1
SELECT (SELECT count(*) FROM app.post)         AS posts,
       (SELECT count(*) FROM app.message)      AS messages,
       (SELECT count(*) FROM app.notification) AS notifications;

-- works: the expiry job clears keys, and the cleanup job and the purge delete
UPDATE app.message SET image_key = NULL WHERE id = :m_id;
UPDATE app.post SET body = 'edited by the orchestrator' WHERE id = :p_id;
DELETE FROM app.notification;
DELETE FROM app.post;
DELETE FROM app.conversation;
DELETE FROM app.profile;