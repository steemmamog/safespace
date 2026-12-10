-- V008: report, audit_event (append-only), notification

CREATE TABLE app.report (
    id                   bigint      GENERATED ALWAYS AS IDENTITY,
    reporter_id          bigint,                 -- set to null at the reporter's purge
    target_profile_id    bigint,                 -- whose content it is; null for a community report
    target_id            bigint      NOT NULL,   -- internal id of the target; no foreign key
    created_at           timestamptz NOT NULL DEFAULT now(),
    status_changed_at    timestamptz NOT NULL DEFAULT now(),
    snapshot_expires_at  timestamptz,            -- set when the reported person is purged
    public_id            uuid        NOT NULL DEFAULT gen_random_uuid(),
    target_type          smallint    NOT NULL,   -- 1 POST, 2 COMMENT, 3 MESSAGE, 4 PROFILE, 5 COMMUNITY
    reason               smallint    NOT NULL,   -- 1 spam, 2 harassment, 3 danger to self or others, 4 illegal content, 5 other
    status               smallint    NOT NULL DEFAULT 1,   -- 1 OPEN, 2 UNDER_REVIEW, 3 ACTIONED, 4 DISMISSED
    detail               text,
    snapshot             jsonb,                  -- frozen evidence; cleared by a job after snapshot_expires_at
    CONSTRAINT pk_report PRIMARY KEY (id),
    CONSTRAINT uq_report_public_id UNIQUE (public_id),
    CONSTRAINT fk_report_reporter_id FOREIGN KEY (reporter_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_report_target_profile_id FOREIGN KEY (target_profile_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_report_target_type CHECK (target_type BETWEEN 1 AND 5),
    CONSTRAINT ck_report_reason CHECK (reason BETWEEN 1 AND 5),
    CONSTRAINT ck_report_status CHECK (status BETWEEN 1 AND 4),
    CONSTRAINT ck_report_detail_length CHECK (detail IS NULL OR char_length(detail) BETWEEN 1 AND 1000),
    CONSTRAINT ck_report_snapshot_object CHECK (snapshot IS NULL OR jsonb_typeof(snapshot) = 'object'),
    -- A snapshot can only be cleared after its expiry was set.
    CONSTRAINT ck_report_snapshot_present_or_expired
        CHECK (snapshot IS NOT NULL OR snapshot_expires_at IS NOT NULL),
    -- A community report is about the community's activity, not one person.
    CONSTRAINT ck_report_target_profile CHECK ((target_type = 5) = (target_profile_id IS NULL))
);
-- One open report per person per target.
CREATE UNIQUE INDEX uq_report_open
    ON app.report (reporter_id, target_type, target_id) WHERE status IN (1, 2);
-- Review queue.
CREATE INDEX ix_report_queue ON app.report (status, created_at) WHERE status IN (1, 2);
-- Purge: reports a person filed, and reports about a person.
CREATE INDEX ix_report_reporter_id ON app.report (reporter_id);
CREATE INDEX ix_report_target_profile_id ON app.report (target_profile_id)
    WHERE target_profile_id IS NOT NULL;
-- Job that clears expired snapshots.
CREATE INDEX ix_report_snapshot_expiry ON app.report (snapshot_expires_at)
    WHERE snapshot IS NOT NULL AND snapshot_expires_at IS NOT NULL;

CREATE TABLE app.audit_event (
    id           bigint      GENERATED ALWAYS AS IDENTITY,
    actor_id     bigint      NOT NULL,           -- the admin's or moderator's profile
    target_id    bigint,                         -- null when the action has no target
    report_id    bigint,                         -- null when not tied to a report
    occurred_at  timestamptz NOT NULL DEFAULT now(),
    action       smallint    NOT NULL,           -- defined in code
    target_type  smallint,                       -- same codes as report; null when none
    detail       jsonb,                          -- ids and codes only, never content
    CONSTRAINT pk_audit_event PRIMARY KEY (id),
    CONSTRAINT fk_audit_event_actor_id FOREIGN KEY (actor_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_audit_event_report_id FOREIGN KEY (report_id)
        REFERENCES app.report (id) ON DELETE RESTRICT,
    CONSTRAINT ck_audit_event_action CHECK (action > 0),
    CONSTRAINT ck_audit_event_target_type CHECK (target_type IS NULL OR target_type BETWEEN 1 AND 5),
    CONSTRAINT ck_audit_event_target_pair CHECK ((target_id IS NULL) = (target_type IS NULL)),
    CONSTRAINT ck_audit_event_detail_object CHECK (detail IS NULL OR jsonb_typeof(detail) = 'object')
);
-- History of one target.
CREATE INDEX ix_audit_event_target ON app.audit_event (target_type, target_id, occurred_at);
CREATE INDEX ix_audit_event_occurred_at ON app.audit_event (occurred_at);
-- What one admin did, and the history of one report.
CREATE INDEX ix_audit_event_actor_id ON app.audit_event (actor_id, occurred_at DESC);
CREATE INDEX ix_audit_event_report_id ON app.audit_event (report_id) WHERE report_id IS NOT NULL;

-- Append-only, two guards. First: no application role may change or remove rows.
-- orchestrator_rw inherits from app_rw, so this covers it as well.
REVOKE UPDATE, DELETE ON app.audit_event FROM app_rw;

-- Second: a trigger rejects UPDATE, DELETE and TRUNCATE, even for the table owner.
-- (The owner could still drop the trigger. That is the limit of this design.)
CREATE FUNCTION app.reject_audit_event_change() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'audit_event is append-only'
        USING ERRCODE = 'insufficient_privilege';
END
$$;

CREATE TRIGGER trg_audit_event_no_change
    BEFORE UPDATE OR DELETE ON app.audit_event
    FOR EACH ROW EXECUTE FUNCTION app.reject_audit_event_change();

CREATE TRIGGER trg_audit_event_no_truncate
    BEFORE TRUNCATE ON app.audit_event
    FOR EACH STATEMENT EXECUTE FUNCTION app.reject_audit_event_change();

CREATE TABLE app.notification (
    id            bigint      GENERATED ALWAYS AS IDENTITY,
    recipient_id  bigint      NOT NULL,
    actor_id      bigint,                        -- null for system events
    target_id     bigint,                        -- internal id of what it is about; no foreign key
    created_at    timestamptz NOT NULL DEFAULT now(),
    read_at       timestamptz,                   -- null while unread
    public_id     uuid        NOT NULL DEFAULT gen_random_uuid(),
    type          smallint    NOT NULL,          -- 1 COMMENT_ON_POST, 2 MESSAGE_REQUEST, 3 COMMUNITY_INVITE,
                                                 -- 4 JOIN_REQUEST_RESOLVED, 5 JOIN_REQUEST_RECEIVED, 6 CONTENT_REMOVED
    target_type   smallint,                      -- 1 POST, 2 COMMENT, 3 MESSAGE, 4 PROFILE, 5 COMMUNITY,
                                                 -- 6 MESSAGE_REQUEST, 7 COMMUNITY_INVITE, 8 JOIN_REQUEST; null when none
    CONSTRAINT pk_notification PRIMARY KEY (id),
    CONSTRAINT uq_notification_public_id UNIQUE (public_id),
    CONSTRAINT fk_notification_recipient_id FOREIGN KEY (recipient_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_notification_actor_id FOREIGN KEY (actor_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_notification_type CHECK (type BETWEEN 1 AND 6),
    CONSTRAINT ck_notification_target_type CHECK (target_type IS NULL OR target_type BETWEEN 1 AND 8),
    CONSTRAINT ck_notification_target_pair CHECK ((target_id IS NULL) = (target_type IS NULL))
);
-- The list, newest first.
CREATE INDEX ix_notification_list ON app.notification (recipient_id, created_at DESC, id DESC);
-- Unread badge.
CREATE INDEX ix_notification_unread ON app.notification (recipient_id) WHERE read_at IS NULL;
-- Job that deletes notices after 30 days.
CREATE INDEX ix_notification_created_at ON app.notification (created_at);
-- Purge: the person as actor.
CREATE INDEX ix_notification_actor_id ON app.notification (actor_id) WHERE actor_id IS NOT NULL;