-- V005: community, community_topic, community_member, community_invite, join_request

CREATE TABLE app.community (
    id           bigint       GENERATED ALWAYS AS IDENTITY,
    created_at   timestamptz  NOT NULL DEFAULT now(),
    public_id    uuid         NOT NULL DEFAULT gen_random_uuid(),
    join_mode    smallint     NOT NULL,   -- 1 INVITE_ONLY, 2 APPROVAL, 3 PUBLIC. Fixed after creation
    name         varchar(60)  NOT NULL,   -- not unique
    description  varchar(280) NOT NULL,
    CONSTRAINT pk_community PRIMARY KEY (id),
    CONSTRAINT uq_community_public_id UNIQUE (public_id),
    CONSTRAINT ck_community_join_mode CHECK (join_mode IN (1, 2, 3)),
    CONSTRAINT ck_community_name_not_blank CHECK (btrim(name) <> ''),
    CONSTRAINT ck_community_description_not_blank CHECK (btrim(description) <> '')
);

-- Search covers approval and public communities only; invite-only is never indexed.
CREATE INDEX ix_community_search ON app.community
    USING gin (to_tsvector('simple', name || ' ' || description))
    WHERE join_mode IN (2, 3);

-- post.visibility is set from join_mode when a post is published, so it cannot change.
CREATE FUNCTION app.reject_join_mode_change() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.join_mode <> OLD.join_mode THEN
        RAISE EXCEPTION 'community.join_mode cannot change after creation'
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END
$$;

CREATE TRIGGER trg_community_join_mode_fixed
    BEFORE UPDATE OF join_mode ON app.community
    FOR EACH ROW EXECUTE FUNCTION app.reject_join_mode_change();

CREATE TABLE app.community_topic (
    community_id  bigint   NOT NULL,
    topic_id      smallint NOT NULL,
    CONSTRAINT pk_community_topic PRIMARY KEY (community_id, topic_id),
    CONSTRAINT fk_community_topic_community_id FOREIGN KEY (community_id)
        REFERENCES app.community (id) ON DELETE CASCADE,
    CONSTRAINT fk_community_topic_topic_id FOREIGN KEY (topic_id)
        REFERENCES app.topic (id) ON DELETE RESTRICT
);
CREATE INDEX ix_community_topic_topic_id ON app.community_topic (topic_id, community_id);

CREATE TABLE app.community_member (
    community_id          bigint      NOT NULL,
    profile_id            bigint      NOT NULL,
    last_read_message_id  bigint,                          -- no FK: message comes in V007
    joined_at             timestamptz NOT NULL DEFAULT now(),
    role                  smallint    NOT NULL,            -- 1 OWNER, 2 MODERATOR, 3 MEMBER
    CONSTRAINT pk_community_member PRIMARY KEY (community_id, profile_id),
    CONSTRAINT fk_community_member_community_id FOREIGN KEY (community_id)
        REFERENCES app.community (id) ON DELETE RESTRICT,
    CONSTRAINT fk_community_member_profile_id FOREIGN KEY (profile_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_community_member_role CHECK (role IN (1, 2, 3))
);
-- "Which communities did I join".
CREATE INDEX ix_community_member_profile_id ON app.community_member (profile_id, community_id);
-- At most one owner per community.
CREATE UNIQUE INDEX uq_community_member_one_owner
    ON app.community_member (community_id) WHERE role = 1;
-- Succession order: lowest role number first, then longest-standing.
CREATE INDEX ix_community_member_succession
    ON app.community_member (community_id, role, joined_at);

CREATE TABLE app.community_invite (
    id            bigint      GENERATED ALWAYS AS IDENTITY,
    community_id  bigint      NOT NULL,
    invitee_id    bigint      NOT NULL,
    inviter_id    bigint      NOT NULL,
    created_at    timestamptz NOT NULL DEFAULT now(),
    resolved_at   timestamptz,
    public_id     uuid        NOT NULL DEFAULT gen_random_uuid(),
    status        smallint    NOT NULL DEFAULT 1,   -- 1 INVITED, 2 ACCEPTED, 3 DECLINED, 4 REVOKED
    CONSTRAINT pk_community_invite PRIMARY KEY (id),
    CONSTRAINT uq_community_invite_public_id UNIQUE (public_id),
    CONSTRAINT fk_community_invite_community_id FOREIGN KEY (community_id)
        REFERENCES app.community (id) ON DELETE CASCADE,
    CONSTRAINT fk_community_invite_invitee_id FOREIGN KEY (invitee_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_community_invite_inviter_id FOREIGN KEY (inviter_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_community_invite_status CHECK (status IN (1, 2, 3, 4)),
    CONSTRAINT ck_community_invite_resolved CHECK ((status = 1) = (resolved_at IS NULL))
);
-- One open invite per person per community.
CREATE UNIQUE INDEX uq_community_invite_open
    ON app.community_invite (community_id, invitee_id) WHERE status = 1;
-- "My invitations" and the purge (which also removes resolved rows).
CREATE INDEX ix_community_invite_invitee_id ON app.community_invite (invitee_id);
CREATE INDEX ix_community_invite_inviter_id ON app.community_invite (inviter_id);

CREATE TABLE app.join_request (
    id            bigint      GENERATED ALWAYS AS IDENTITY,
    community_id  bigint      NOT NULL,
    requester_id  bigint      NOT NULL,
    resolved_by   bigint,
    created_at    timestamptz NOT NULL DEFAULT now(),
    resolved_at   timestamptz,
    public_id     uuid        NOT NULL DEFAULT gen_random_uuid(),
    status        smallint    NOT NULL DEFAULT 1,   -- 1 REQUESTED, 2 APPROVED, 3 REJECTED, 4 WITHDRAWN
    CONSTRAINT pk_join_request PRIMARY KEY (id),
    CONSTRAINT uq_join_request_public_id UNIQUE (public_id),
    CONSTRAINT fk_join_request_community_id FOREIGN KEY (community_id)
        REFERENCES app.community (id) ON DELETE CASCADE,
    CONSTRAINT fk_join_request_requester_id FOREIGN KEY (requester_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_join_request_resolved_by FOREIGN KEY (resolved_by)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_join_request_status CHECK (status IN (1, 2, 3, 4)),
    CONSTRAINT ck_join_request_resolved CHECK ((status = 1) = (resolved_at IS NULL)),
        CONSTRAINT ck_join_request_resolver CHECK ((status IN (2, 3)) = (resolved_by IS NOT NULL))
);
-- One open request per person per community.
CREATE UNIQUE INDEX uq_join_request_open
    ON app.join_request (community_id, requester_id) WHERE status = 1;
-- Moderator queue.
CREATE INDEX ix_join_request_queue
    ON app.join_request (community_id, created_at) WHERE status = 1;
-- The 7-day rejection cooldown check, and the purge.
CREATE INDEX ix_join_request_requester_id ON app.join_request (requester_id, community_id);