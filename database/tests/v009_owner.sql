\set ECHO queries
\set ON_ERROR_ROLLBACK on

BEGIN;
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset t_
-- fails: ck_platform_role_role
INSERT INTO app.platform_role (profile_id, role) VALUES (:t_id, 3);
-- works
INSERT INTO app.platform_role (profile_id, role) VALUES (:t_id, 1);
-- fails: pk_platform_role
INSERT INTO app.platform_role (profile_id, role) VALUES (:t_id, 2);
ROLLBACK;

\dp app.platform_role
