-- V002: topic, profile, user_topic, retired_nickname
-- The topic seed is a separate repeatable migration (R__seed_topics.sql).

CREATE TABLE app.topic (
    id          smallint    GENERATED ALWAYS AS IDENTITY,
    sort_order  smallint    NOT NULL,
    is_active   boolean     NOT NULL DEFAULT true,
    slug        varchar(32) NOT NULL,
    name        varchar(40) NOT NULL,
    CONSTRAINT pk_topic PRIMARY KEY (id),
    CONSTRAINT uq_topic_slug UNIQUE (slug),
    CONSTRAINT ck_topic_slug_format CHECK (slug ~ '^[a-z0-9_]+$')
);
CREATE UNIQUE INDEX uq_topic_name_lower ON app.topic (lower(name));

-- Reference data: only the seed (run as owner) changes it.
REVOKE INSERT, UPDATE, DELETE ON app.topic FROM app_rw;

CREATE TABLE app.profile (
    id                 bigint      GENERATED ALWAYS AS IDENTITY,
    created_at         timestamptz NOT NULL DEFAULT now(),
    onboarded_at       timestamptz,
    deleted_at         timestamptz,            -- set at purge: marks the tombstone
    nickname_set_at    timestamptz,            -- last time the nickname was set (onboarding counts)
    avatar_changed_at  timestamptz,
    public_id          uuid        NOT NULL DEFAULT gen_random_uuid(),
    avatar_id          smallint    NOT NULL DEFAULT 0,
    discoverable       boolean     NOT NULL DEFAULT true,
    discovery_hold     boolean     NOT NULL DEFAULT false,  -- set by Safety during a report review
    nickname           varchar(20),
    bio                varchar(160),
    CONSTRAINT pk_profile PRIMARY KEY (id),
    CONSTRAINT uq_profile_public_id UNIQUE (public_id),
    CONSTRAINT ck_profile_avatar_id CHECK (avatar_id >= 0),
    CONSTRAINT ck_profile_nickname_format CHECK (nickname ~ '^[A-Za-z0-9_]{3,20}$'),
    -- A tombstone (deleted_at set) has no nickname but stays onboarded.
    CONSTRAINT ck_profile_onboarded_needs_nickname
        CHECK (onboarded_at IS NULL OR nickname IS NOT NULL OR deleted_at IS NOT NULL),
    CONSTRAINT ck_profile_nickname_needs_set_at
        CHECK (nickname IS NULL OR nickname_set_at IS NOT NULL)
);

CREATE UNIQUE INDEX uq_profile_nickname_lower ON app.profile (lower(nickname));
CREATE INDEX ix_profile_nickname_prefix
    ON app.profile (lower(nickname) text_pattern_ops);
CREATE INDEX ix_profile_created_at_not_onboarded
    ON app.profile (created_at) WHERE onboarded_at IS NULL;

CREATE TABLE app.user_topic (
    profile_id  bigint   NOT NULL,
    topic_id    smallint NOT NULL,
    CONSTRAINT pk_user_topic PRIMARY KEY (profile_id, topic_id),
    CONSTRAINT fk_user_topic_profile_id FOREIGN KEY (profile_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_user_topic_topic_id FOREIGN KEY (topic_id)
        REFERENCES app.topic (id) ON DELETE RESTRICT
);
-- People suggestions match users by shared topics.
CREATE INDEX ix_user_topic_topic_id ON app.user_topic (topic_id, profile_id);
-- Rule for the app: retire a nickname with
--   INSERT ... ON CONFLICT (nickname) DO UPDATE SET profile_id = ..., reserved_until = ...
-- The purge deletes a person's rows here explicitly.
CREATE TABLE app.retired_nickname (
    profile_id      bigint      NOT NULL,
    reserved_until  timestamptz NOT NULL,
    nickname        varchar(20) NOT NULL,
    CONSTRAINT pk_retired_nickname PRIMARY KEY (nickname),
    CONSTRAINT fk_retired_nickname_profile_id FOREIGN KEY (profile_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_retired_nickname_lowercase CHECK (nickname = lower(nickname))
);
CREATE INDEX ix_retired_nickname_profile_id ON app.retired_nickname (profile_id);
CREATE INDEX ix_retired_nickname_reserved_until ON app.retired_nickname (reserved_until);

-- A reserved nickname can only be taken by its previous owner.
CREATE FUNCTION app.reject_reserved_nickname() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.nickname IS NOT NULL AND EXISTS (
        SELECT 1 FROM app.retired_nickname r
        WHERE r.nickname = lower(NEW.nickname)
          AND r.reserved_until > now()
          AND r.profile_id <> NEW.id
    ) THEN
        RAISE EXCEPTION 'nickname % is reserved', NEW.nickname
            USING ERRCODE = 'unique_violation';
    END IF;
    RETURN NEW;
END
$$;

CREATE TRIGGER trg_profile_reserved_nickname
    BEFORE INSERT OR UPDATE OF nickname ON app.profile
    FOR EACH ROW EXECUTE FUNCTION app.reject_reserved_nickname();