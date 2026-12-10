\set ECHO queries
\set ON_ERROR_ROLLBACK on

INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset b_

-- the identity schema is closed to the app role
-- fails: permission denied for schema identity
SELECT 1 FROM identity.account;

-- profile columns
-- fails: permission denied (Safety's column)
UPDATE app.profile SET discovery_hold = true WHERE id = :a_id;
-- fails: permission denied (the purge's column)
UPDATE app.profile SET deleted_at = now() WHERE id = :a_id;
-- fails: permission denied (Onboarding's column)
UPDATE app.profile SET onboarded_at = now() WHERE id = :a_id;
-- works: fields a person controls
UPDATE app.profile SET bio = 'hello', discoverable = false WHERE id = :a_id;

-- hashtag mapping
INSERT INTO app.hashtag (tag, topic_id) VALUES ('hello', 1) RETURNING id \gset h_
-- fails: permission denied (mapping is an admin's job)
UPDATE app.hashtag SET topic_id = 2 WHERE id = :h_id;

-- reports: the app files them but cannot change or remove them
BEGIN;
-- works
INSERT INTO app.report (reporter_id, target_profile_id, target_id, target_type, reason, snapshot)
    VALUES (:a_id, :b_id, 1, 1, 1, '{}');
-- fails: permission denied
UPDATE app.report SET status = 4;
-- fails: permission denied
DELETE FROM app.report;
ROLLBACK;

-- cleanup
DELETE FROM app.hashtag;
DELETE FROM app.profile;