-- V001: schemas, grants, default privileges
--
-- ASSUMPTIONS (the roles script creates the roles; migrations only grant):
--  * Flyway connects as safespace_owner, which owns the database.
--    Default privileges below only apply to objects created by that role.
--  * orchestrator_rw is a member of identity_rw and app_rw (with INHERIT),
--    so it gets both sets of rights through membership. It has no grants
--    of its own, on purpose.
--  * identity_rw has nothing on app. Only the orchestrator crosses schemas.
--  * Append-only tables (audit_event) must REVOKE UPDATE, DELETE in the
--    same migration that creates them. Defaults below would otherwise
--    grant those rights.

CREATE SCHEMA identity AUTHORIZATION safespace_owner;
CREATE SCHEMA app      AUTHORIZATION safespace_owner;

REVOKE ALL ON SCHEMA identity FROM PUBLIC;
REVOKE ALL ON SCHEMA app      FROM PUBLIC;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;

-- Only the real roles may connect (database name is not hardcoded).
DO $$
BEGIN
    EXECUTE format('REVOKE CONNECT ON DATABASE %I FROM PUBLIC', current_database());
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO identity_rw, app_rw, orchestrator_rw',
                   current_database());
END
$$;

GRANT USAGE ON SCHEMA identity TO identity_rw;
GRANT USAGE ON SCHEMA app      TO app_rw;
-- app_rw gets no grant on identity.

ALTER DEFAULT PRIVILEGES FOR ROLE safespace_owner IN SCHEMA identity
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO identity_rw;

ALTER DEFAULT PRIVILEGES FOR ROLE safespace_owner IN SCHEMA app
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO app_rw;

-- No sequence grants: all keys are GENERATED ... AS IDENTITY, which
-- needs only INSERT on the table. Add them if a serial column ever appears.