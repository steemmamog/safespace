-- V009: object_deletion_queue, pending_upload, platform_role, job_lock,
-- plus the triggers that queue R2 files for deletion

CREATE TABLE app.object_deletion_queue (
    id               bigint      GENERATED ALWAYS AS IDENTITY,
    created_at       timestamptz NOT NULL DEFAULT now(),
    last_attempt_at  timestamptz,                  -- null until the worker first tries
    attempts         smallint    NOT NULL DEFAULT 0,
    storage_key      text        NOT NULL,
    CONSTRAINT pk_object_deletion_queue PRIMARY KEY (id),
    CONSTRAINT uq_object_deletion_queue_storage_key UNIQUE (storage_key),
    CONSTRAINT ck_object_deletion_queue_attempts CHECK (attempts >= 0),
    CONSTRAINT ck_object_deletion_queue_storage_key_length
        CHECK (char_length(storage_key) BETWEEN 1 AND 255)
);
-- The worker picks the oldest still-retryable row. Rows past the retry limit
-- (default 10) drop out of this index so one bad key cannot block the queue.
-- Update the literal if the worker's limit changes.
CREATE INDEX ix_object_deletion_queue_retry
    ON app.object_deletion_queue (created_at)
    WHERE attempts < 10;
-- Admin view of everything, including dead-lettered rows.
CREATE INDEX ix_object_deletion_queue_created_at
    ON app.object_deletion_queue (created_at);

CREATE TABLE app.pending_upload (
    id            bigint      GENERATED ALWAYS AS IDENTITY,
    profile_id    bigint      NOT NULL,
    created_at    timestamptz NOT NULL DEFAULT now(),
    expires_at    timestamptz NOT NULL DEFAULT now() + interval '24 hours',
    public_id     uuid        NOT NULL DEFAULT gen_random_uuid(),
    byte_size     int         NOT NULL,
    width         int         NOT NULL,
    height        int         NOT NULL,
    content_type  smallint    NOT NULL,   -- same codes as post_media
    storage_key   text        NOT NULL,   -- random R2 object key
    CONSTRAINT pk_pending_upload PRIMARY KEY (id),
    CONSTRAINT uq_pending_upload_public_id UNIQUE (public_id),
    CONSTRAINT uq_pending_upload_storage_key UNIQUE (storage_key),
    CONSTRAINT fk_pending_upload_profile_id FOREIGN KEY (profile_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_pending_upload_sizes CHECK (byte_size > 0 AND width > 0 AND height > 0),
    CONSTRAINT ck_pending_upload_content_type CHECK (content_type IN (1, 2, 3)),
    -- >= rather than > so tests can backdate created_at to simulate expiry.
    CONSTRAINT ck_pending_upload_expiry CHECK (expires_at > created_at),
    CONSTRAINT ck_pending_upload_storage_key_length CHECK (char_length(storage_key) BETWEEN 1 AND 255)
);
-- Per-person cap and purge.
CREATE INDEX ix_pending_upload_profile_id ON app.pending_upload (profile_id);
-- Hourly job that removes expired rows.
CREATE INDEX ix_pending_upload_expires_at ON app.pending_upload (expires_at);

-- Admin and reviewer rights. Granted only by a server-side script, never through the API.
CREATE TABLE app.platform_role (
    profile_id  bigint      NOT NULL,
    granted_at  timestamptz NOT NULL DEFAULT now(),
    role        smallint    NOT NULL,   -- 1 ADMIN, 2 REVIEWER
    CONSTRAINT pk_platform_role PRIMARY KEY (profile_id),
    CONSTRAINT fk_platform_role_profile_id FOREIGN KEY (profile_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_platform_role_role CHECK (role IN (1, 2))
);
-- The app can read roles but never grant them. The grant script runs as the owner.
-- No TRUNCATE guard here (unlike audit_event): app_rw never had TRUNCATE in the
-- first place (V001 grants only SELECT/INSERT/UPDATE/DELETE), so there is
-- nothing to take away.
REVOKE INSERT, UPDATE, DELETE ON app.platform_role FROM app_rw;
-- The purge deletes a person's row. The revoke above also removed what
-- orchestrator_rw inherits from app_rw, so grant DELETE directly.
GRANT DELETE ON app.platform_role TO orchestrator_rw;

-- One row per scheduled job, so each job runs on only one instance.
-- No seed migration: the worker acquires its row with an upsert. Example:
--
--   INSERT INTO app.job_lock AS j (job_name, locked_until)
--   VALUES ('purge_expired_messages', now() + interval '5 minutes')
--   ON CONFLICT (job_name) DO UPDATE
--       SET locked_until = now() + interval '5 minutes'
--       WHERE j.locked_until < now()
--   RETURNING j.job_name;
--
-- An empty RETURNING means another instance holds the lock. Columns are
-- fixed when the Job Runner module is written.
CREATE TABLE app.job_lock (
    locked_until  timestamptz NOT NULL DEFAULT now(),
    job_name      varchar(64) NOT NULL,
    CONSTRAINT pk_job_lock PRIMARY KEY (job_name),
    CONSTRAINT ck_job_lock_name CHECK (job_name ~ '^[a-z0-9_]+$')
);

-- R2 files: the database cannot delete them, so a deleted row queues its key.
-- This also covers rows removed by a cascade (a deleted post, conversation or community).
--
-- INVARIANT: pending_upload has NO trigger on purpose. A DELETE from it means
-- one of two different things:
--   * claim: the file now lives on in post_media or message. Queue NOTHING.
--   * expire or purge: the file is orphaned. Queue its key in the same transaction.
-- The database cannot tell these apart, so the Media module owns both code paths:
-- one function claims, another expires or purges (and queues). Nothing else
-- may DELETE from this table.
CREATE FUNCTION app.queue_post_media_deletion() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO app.object_deletion_queue (storage_key)
    VALUES (OLD.storage_key)
    ON CONFLICT (storage_key) DO NOTHING;
    RETURN NULL;
END
$$;

-- No UPDATE branch: post_media.storage_key is immutable. If an in-place
-- "replace image" operation is ever added, extend this trigger to
-- OR UPDATE OF storage_key, queue OLD.storage_key, and rely on the caller
-- to also queue any abandoned upload separately.
CREATE TRIGGER trg_post_media_queue_deletion
    AFTER DELETE ON app.post_media
    FOR EACH ROW EXECUTE FUNCTION app.queue_post_media_deletion();

CREATE FUNCTION app.queue_message_image_deletion() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    -- Both branches are needed:
    --   DELETE — room messages die whole at 72h (and cascades from deleted
    --            conversations and purged senders), so image_key goes with the row.
    --   UPDATE — direct-chat images expire in place at 7d; the row survives so
    --            the UI can show "image expired", but the file must be queued.
    IF TG_OP = 'DELETE' THEN
        IF OLD.image_key IS NOT NULL THEN
            INSERT INTO app.object_deletion_queue (storage_key)
            VALUES (OLD.image_key)
            ON CONFLICT (storage_key) DO NOTHING;
        END IF;
    ELSIF OLD.image_key IS NOT NULL AND NEW.image_key IS DISTINCT FROM OLD.image_key THEN
        INSERT INTO app.object_deletion_queue (storage_key)
        VALUES (OLD.image_key)
        ON CONFLICT (storage_key) DO NOTHING;
    END IF;
    RETURN NULL;
END
$$;

CREATE TRIGGER trg_message_queue_image_deletion
    AFTER DELETE OR UPDATE OF image_key ON app.message
    FOR EACH ROW EXECUTE FUNCTION app.queue_message_image_deletion();