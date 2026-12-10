-- V003: account, banned_identity (identity schema)

CREATE TABLE identity.account (
    id                     bigint      GENERATED ALWAYS AS IDENTITY,
    profile_id             bigint      NOT NULL,
    verified_at            timestamptz NOT NULL,
    deletion_requested_at  timestamptz,
    status                 smallint    NOT NULL DEFAULT 1,   -- 1 ACTIVE, 2 DELETION_REQUESTED
    age_check_level        smallint    NOT NULL DEFAULT 1,   -- 1 self-declared
    google_sub_hash        bytea       NOT NULL,             -- HMAC-SHA256 of Google subject
    clerk_user_hash        bytea       NOT NULL,             -- HMAC-SHA256 of Clerk user id
    CONSTRAINT pk_account PRIMARY KEY (id),
    CONSTRAINT fk_account_profile_id FOREIGN KEY (profile_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT uq_account_profile_id UNIQUE (profile_id),
    CONSTRAINT uq_account_google_sub_hash UNIQUE (google_sub_hash),
    CONSTRAINT uq_account_clerk_user_hash UNIQUE (clerk_user_hash),
    CONSTRAINT ck_account_status CHECK (status IN (1, 2)),
    CONSTRAINT ck_account_age_check_level CHECK (age_check_level >= 1),
    CONSTRAINT ck_account_deletion_state
        CHECK ((status = 2) = (deletion_requested_at IS NOT NULL)),
    CONSTRAINT ck_account_google_sub_hash_len CHECK (octet_length(google_sub_hash) = 32),
    CONSTRAINT ck_account_clerk_user_hash_len CHECK (octet_length(clerk_user_hash) = 32)
);

-- Lets the purge job find accounts whose deletion is due.
CREATE INDEX ix_account_deletion_requested_at
    ON identity.account (deletion_requested_at) WHERE status = 2;

CREATE TABLE identity.banned_identity (
    expires_at       timestamptz,                            -- null = permanent
    reason           smallint    NOT NULL,                   -- 1 BANNED, 2 UNDER_18
    google_sub_hash  bytea       NOT NULL,
    CONSTRAINT pk_banned_identity PRIMARY KEY (google_sub_hash),
    CONSTRAINT ck_banned_identity_reason CHECK (reason IN (1, 2)),
    CONSTRAINT ck_banned_identity_hash_len CHECK (octet_length(google_sub_hash) = 32),
    -- Bans never expire; under-18 entries always do.
    CONSTRAINT ck_banned_identity_expiry CHECK ((reason = 1) = (expires_at IS NULL))
);

-- Lets a job remove expired rows.
CREATE INDEX ix_banned_identity_expires_at
    ON identity.banned_identity (expires_at) WHERE expires_at IS NOT NULL;
-- identity_rw may check and record under-18 entries, but cannot change or lift them.
REVOKE UPDATE, DELETE ON identity.banned_identity FROM identity_rw;
-- orchestrator_rw gets its rights directly, since the revoke above also removes
-- what it inherits through identity_rw.
GRANT SELECT, INSERT, UPDATE, DELETE ON identity.banned_identity TO orchestrator_rw;