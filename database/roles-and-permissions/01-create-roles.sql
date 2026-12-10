-- Creates the database roles and settles who owns what.
-- Run by scripts/create-local-database.ts as the postgres superuser.
-- Passwords arrive as psql variables, so none are written in this file.
-- Safe to run more than once: a role that already exists is left alone.

SELECT format('CREATE ROLE safespace_owner LOGIN PASSWORD %L', :'owner_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'safespace_owner')
\gexec

SELECT format('CREATE ROLE identity_rw LOGIN PASSWORD %L', :'identity_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'identity_rw')
\gexec

SELECT format('CREATE ROLE app_rw LOGIN PASSWORD %L', :'app_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_rw')
\gexec

SELECT format('CREATE ROLE orchestrator_rw LOGIN PASSWORD %L', :'orchestrator_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'orchestrator_rw')
\gexec

-- The owner role owns the database, so Flyway can create schemas and tables.
ALTER DATABASE :"DBNAME" OWNER TO safespace_owner;

-- Nobody connects unless we say so.
REVOKE ALL ON DATABASE :"DBNAME" FROM PUBLIC;
GRANT CONNECT ON DATABASE :"DBNAME" TO identity_rw, app_rw, orchestrator_rw;

-- The orchestrator can do everything both other roles can.
GRANT identity_rw, app_rw TO orchestrator_rw;
ALTER ROLE app_rw SET statement_timeout = '10s';
ALTER ROLE app_rw SET lock_timeout = '5s';
ALTER ROLE app_rw SET idle_in_transaction_session_timeout = '30s';
ALTER ROLE app_rw CONNECTION LIMIT 50;

ALTER ROLE identity_rw SET statement_timeout = '10s';
ALTER ROLE identity_rw SET lock_timeout = '5s';
ALTER ROLE identity_rw SET idle_in_transaction_session_timeout = '30s';
ALTER ROLE identity_rw CONNECTION LIMIT 20;

-- The orchestrators run the purge and cleanup jobs in chunks.
ALTER ROLE orchestrator_rw SET statement_timeout = '2min';
ALTER ROLE orchestrator_rw SET lock_timeout = '10s';
ALTER ROLE orchestrator_rw SET idle_in_transaction_session_timeout = '1min';
ALTER ROLE orchestrator_rw CONNECTION LIMIT 10;