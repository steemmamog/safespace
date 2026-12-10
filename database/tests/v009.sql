\set ECHO queries

INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset b_
DELETE FROM app.object_deletion_queue;
-- pending_upload
-- fails: ck_pending_upload_sizes
INSERT INTO app.pending_upload (profile_id, byte_size, width, height, content_type, storage_key)
    VALUES (:a_id, 0, 10, 10, 1, 'pu-a');
-- fails: ck_pending_upload_content_type
INSERT INTO app.pending_upload (profile_id, byte_size, width, height, content_type, storage_key)
    VALUES (:a_id, 100, 10, 10, 9, 'pu-a');
-- fails: ck_pending_upload_expiry
INSERT INTO app.pending_upload (profile_id, expires_at, byte_size, width, height, content_type, storage_key)
    VALUES (:a_id, now() - interval '1 hour', 100, 10, 10, 1, 'pu-a');
-- works
INSERT INTO app.pending_upload (profile_id, byte_size, width, height, content_type, storage_key)
    VALUES (:a_id, 100, 10, 10, 1, 'pu-a');
-- fails: uq_pending_upload_storage_key
INSERT INTO app.pending_upload (profile_id, byte_size, width, height, content_type, storage_key)
    VALUES (:a_id, 100, 10, 10, 1, 'pu-a');
-- works: claiming, as the app does it
DELETE FROM app.pending_upload
    WHERE storage_key = 'pu-a' AND profile_id = :a_id AND expires_at > now()
    RETURNING storage_key;
-- a claim must queue nothing: expect 0
SELECT count(*) AS queued FROM app.object_deletion_queue;

-- pending_upload: a backdated row, as the expiry job will see it
-- works
INSERT INTO app.pending_upload (profile_id, created_at, expires_at, byte_size, width, height, content_type, storage_key)
    VALUES (:a_id, now() - interval '2 hours', now() - interval '1 hour', 100, 10, 10, 1, 'pu-old');
-- fails: ck_pending_upload_expiry (zero lifetime)
INSERT INTO app.pending_upload (profile_id, created_at, expires_at, byte_size, width, height, content_type, storage_key)
    VALUES (:a_id, '2026-01-01', '2026-01-01', 100, 10, 10, 1, 'pu-zero');
-- the expiry path: delete and queue in one statement. Expect INSERT 0 1
WITH gone AS (DELETE FROM app.pending_upload WHERE expires_at < now() RETURNING storage_key)
INSERT INTO app.object_deletion_queue (storage_key) SELECT storage_key FROM gone;
-- expect: pu-old
SELECT storage_key FROM app.object_deletion_queue;
DELETE FROM app.object_deletion_queue;

-- object_deletion_queue
-- works
INSERT INTO app.object_deletion_queue (storage_key) VALUES ('q-a');
-- fails: uq_object_deletion_queue_storage_key
INSERT INTO app.object_deletion_queue (storage_key) VALUES ('q-a');
-- fails: ck_object_deletion_queue_attempts
INSERT INTO app.object_deletion_queue (storage_key, attempts) VALUES ('q-b', -1);
DELETE FROM app.object_deletion_queue;

-- queue: last_attempt_at and the retry filter
INSERT INTO app.object_deletion_queue (storage_key, attempts, last_attempt_at) VALUES ('r-ok', 3, now());
INSERT INTO app.object_deletion_queue (storage_key, attempts, last_attempt_at) VALUES ('r-dead', 10, now());
-- the worker's query sees only r-ok
SELECT storage_key FROM app.object_deletion_queue WHERE attempts < 10 ORDER BY created_at LIMIT 10;
DELETE FROM app.object_deletion_queue;

-- post_media: a deleted row queues its key
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, 'p') RETURNING id \gset p_
INSERT INTO app.post_media (post_id, byte_size, width, height, sort_order, content_type, storage_key)
    VALUES (:p_id, 1000, 10, 10, 0, 1, 'pm-a'), (:p_id, 1000, 10, 10, 1, 1, 'pm-b');
DELETE FROM app.post_media WHERE storage_key = 'pm-a';
-- expect: pm-a
SELECT storage_key FROM app.object_deletion_queue;
-- a cascade from the post queues the other key. Expect: pm-a, pm-b
DELETE FROM app.post WHERE id = :p_id;
SELECT storage_key FROM app.object_deletion_queue ORDER BY storage_key;

-- message images
INSERT INTO app.conversation (participant_low_id, participant_high_id, type)
    VALUES (:a_id, :b_id, 1) RETURNING id \gset d_
INSERT INTO app.message (conversation_id, sender_id, image_content_type, image_key, image_expires_at)
    VALUES (:d_id, :a_id, 1, 'mi-a', now() + interval '7 days'),
           (:d_id, :a_id, 1, 'mi-b', now() + interval '7 days'),
           (:d_id, :a_id, 1, 'mi-c', now() + interval '7 days');
INSERT INTO app.message (conversation_id, sender_id, body) VALUES (:d_id, :a_id, 'text only');
-- the expiry job clears a key: queued
UPDATE app.message SET image_key = NULL WHERE image_key = 'mi-a';
-- an update that leaves the key alone queues nothing
UPDATE app.message SET expires_at = NULL WHERE body = 'text only';
-- deleting a message with an image: queued
DELETE FROM app.message WHERE image_key = 'mi-b';
-- a cascade from the conversation queues the rest.
-- Expect: mi-a, mi-b, mi-c, pm-a, pm-b
DELETE FROM app.conversation WHERE id = :d_id;
SELECT storage_key FROM app.object_deletion_queue ORDER BY storage_key;

-- platform_role
-- fails: permission denied (the app cannot grant roles)
INSERT INTO app.platform_role (profile_id, role) VALUES (:a_id, 1);
-- expect 0, and reading works
SELECT count(*) AS roles FROM app.platform_role;

-- job_lock
-- fails: ck_job_lock_name
INSERT INTO app.job_lock (job_name) VALUES ('Bad Name');
-- works: acquired, one row
INSERT INTO app.job_lock AS j (job_name, locked_until)
    VALUES ('purge_expired_messages', now() + interval '5 minutes')
    ON CONFLICT (job_name) DO UPDATE SET locked_until = now() + interval '5 minutes'
    WHERE j.locked_until < now()
    RETURNING j.job_name;
-- held by another instance: zero rows
INSERT INTO app.job_lock AS j (job_name, locked_until)
    VALUES ('purge_expired_messages', now() + interval '5 minutes')
    ON CONFLICT (job_name) DO UPDATE SET locked_until = now() + interval '5 minutes'
    WHERE j.locked_until < now()
    RETURNING j.job_name;
-- the lock expires, so it can be taken again: one row
UPDATE app.job_lock SET locked_until = now() - interval '1 second' WHERE job_name = 'purge_expired_messages';
INSERT INTO app.job_lock AS j (job_name, locked_until)
    VALUES ('purge_expired_messages', now() + interval '5 minutes')
    ON CONFLICT (job_name) DO UPDATE SET locked_until = now() + interval '5 minutes'
    WHERE j.locked_until < now()
    RETURNING j.job_name;
DELETE FROM app.job_lock;

DELETE FROM app.object_deletion_queue;
DELETE FROM app.profile;