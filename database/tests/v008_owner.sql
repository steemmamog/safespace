\set ECHO queries
\set ON_ERROR_ROLLBACK on

BEGIN;
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset t_
INSERT INTO app.audit_event (actor_id, action) VALUES (:t_id, 1);
-- fails: audit_event is append-only
UPDATE app.audit_event SET action = 2;
-- fails: audit_event is append-only
DELETE FROM app.audit_event;
-- fails: audit_event is append-only
TRUNCATE app.audit_event;
ROLLBACK;

\dp app.audit_event