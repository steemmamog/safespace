\set ECHO queries
\set ON_ERROR_ROLLBACK on

INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset b_

-- works: Safety side changes report status and clears the reporter
INSERT INTO app.report (reporter_id, target_profile_id, target_id, target_type, reason, snapshot)
    VALUES (:a_id, :b_id, 1, 1, 1, '{}') RETURNING id \gset r_
UPDATE app.report SET status = 2, status_changed_at = now() WHERE id = :r_id;
UPDATE app.report SET reporter_id = NULL WHERE id = :r_id;

-- works: profile columns reserved for Safety and the purge
UPDATE app.profile SET discovery_hold = true WHERE id = :b_id;
UPDATE app.profile SET deleted_at = now(), discoverable = false WHERE id = :b_id;

-- works: hashtag mapping
INSERT INTO app.hashtag (tag) VALUES ('mapme') RETURNING id \gset h_
UPDATE app.hashtag SET topic_id = 2 WHERE id = :h_id;

BEGIN;
-- works: audit rows can be added
INSERT INTO app.audit_event (actor_id, action) VALUES (:a_id, 1) RETURNING id \gset e_
-- fails: permission denied (still append-only)
UPDATE app.audit_event SET action = 2 WHERE id = :e_id;
ROLLBACK;

DELETE FROM app.report;
DELETE FROM app.hashtag;
DELETE FROM app.profile;