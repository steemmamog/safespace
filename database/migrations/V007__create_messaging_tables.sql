-- V007: conversation, conversation_participant, message, message_reaction, message_request

CREATE TABLE app.conversation (
    id                   bigint      GENERATED ALWAYS AS IDENTITY,
    community_id         bigint,                 -- community rooms only
    participant_low_id   bigint,                 -- direct chats only: the smaller profile id
    participant_high_id  bigint,                 -- direct chats only: the larger profile id
    created_at           timestamptz NOT NULL DEFAULT now(),
    last_message_at      timestamptz,            -- updated by the app when a message is inserted
    public_id            uuid        NOT NULL DEFAULT gen_random_uuid(),
    type                 smallint    NOT NULL,   -- 1 DIRECT, 2 COMMUNITY_ROOM
    CONSTRAINT pk_conversation PRIMARY KEY (id),
    CONSTRAINT uq_conversation_public_id UNIQUE (public_id),
    CONSTRAINT fk_conversation_community_id FOREIGN KEY (community_id)
        REFERENCES app.community (id) ON DELETE CASCADE,
    CONSTRAINT fk_conversation_participant_low_id FOREIGN KEY (participant_low_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_conversation_participant_high_id FOREIGN KEY (participant_high_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    -- The shape must match the type; this also rejects unknown types.
    CONSTRAINT ck_conversation_shape CHECK (
        (type = 1 AND community_id IS NULL
            AND participant_low_id IS NOT NULL AND participant_high_id IS NOT NULL
            AND participant_low_id < participant_high_id)
        OR
        (type = 2 AND community_id IS NOT NULL
            AND participant_low_id IS NULL AND participant_high_id IS NULL)
    )
);
-- One direct chat per pair.
CREATE UNIQUE INDEX uq_conversation_direct_pair
    ON app.conversation (participant_low_id, participant_high_id) WHERE type = 1;
-- At most one room per community (makes lazy creation safe).
CREATE UNIQUE INDEX uq_conversation_room_community
    ON app.conversation (community_id) WHERE type = 2;

-- conversation.type drives the image expiry rules below, so a direct chat
-- cannot become a room (or the reverse) after creation.
CREATE FUNCTION app.reject_conversation_type_change() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.type <> OLD.type THEN
        RAISE EXCEPTION 'conversation.type cannot change after creation'
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END
$$;

CREATE TRIGGER trg_conversation_type_fixed
    BEFORE UPDATE OF type ON app.conversation
    FOR EACH ROW EXECUTE FUNCTION app.reject_conversation_type_change();

-- Direct chats only. Community rooms read membership and read position
-- from community_member.
CREATE TABLE app.conversation_participant (
    conversation_id       bigint      NOT NULL,
    profile_id            bigint      NOT NULL,
    last_read_message_id  bigint,                 -- no FK: messages expire
    joined_at             timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_conversation_participant PRIMARY KEY (conversation_id, profile_id),
    CONSTRAINT fk_conversation_participant_conversation_id FOREIGN KEY (conversation_id)
        REFERENCES app.conversation (id) ON DELETE CASCADE,
    CONSTRAINT fk_conversation_participant_profile_id FOREIGN KEY (profile_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT
);
-- "My conversations".
CREATE INDEX ix_conversation_participant_profile_id
    ON app.conversation_participant (profile_id, conversation_id);

CREATE TABLE app.message (
    id                  bigint      GENERATED ALWAYS AS IDENTITY,
    conversation_id     bigint      NOT NULL,
    sender_id           bigint      NOT NULL,
    created_at          timestamptz NOT NULL DEFAULT now(),
    expires_at          timestamptz,            -- room messages: created_at + 72 hours
    image_expires_at    timestamptz,            -- direct-chat images: created_at + 7 days
    image_content_type  smallint,               -- kept after the image expires
    image_key           text,                   -- cleared when the image expires
    body                text,                   -- null for image-only
    CONSTRAINT pk_message PRIMARY KEY (id),
    CONSTRAINT uq_message_image_key UNIQUE (image_key),
    CONSTRAINT fk_message_conversation_id FOREIGN KEY (conversation_id)
        REFERENCES app.conversation (id) ON DELETE CASCADE,
    CONSTRAINT fk_message_sender_id FOREIGN KEY (sender_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_message_body_length CHECK (body IS NULL OR char_length(body) BETWEEN 1 AND 8000),
    CONSTRAINT ck_message_body_not_blank CHECK (body IS NULL OR btrim(body) <> ''),
    CONSTRAINT ck_message_content CHECK (body IS NOT NULL OR image_content_type IS NOT NULL),
    CONSTRAINT ck_message_image_columns CHECK (
        (image_key IS NULL OR image_content_type IS NOT NULL)
        AND (image_expires_at IS NULL OR image_content_type IS NOT NULL)
    ),
    CONSTRAINT ck_message_image_content_type CHECK (image_content_type IS NULL OR image_content_type IN (1, 2, 3)),
    CONSTRAINT ck_message_image_key_length CHECK (image_key IS NULL OR char_length(image_key) BETWEEN 1 AND 255)
);
-- History and reconnect catch-up.
CREATE INDEX ix_message_conversation_id ON app.message (conversation_id, id DESC);
-- Purge.
CREATE INDEX ix_message_sender_id ON app.message (sender_id);
-- Expiry job: whole room messages...
CREATE INDEX ix_message_expires_at ON app.message (expires_at) WHERE expires_at IS NOT NULL;
-- ...and direct-chat images whose file has not been removed yet.
CREATE INDEX ix_message_image_expires_at ON app.message (image_expires_at)
    WHERE image_key IS NOT NULL AND image_expires_at IS NOT NULL;

-- Room images never carry image_expires_at (the whole message expires);
-- direct-chat images always do. The expiry job clears image_key, which skips
-- this check. Whoever clears image_key must also queue the file for removal
-- (object_deletion_queue arrives in V009).
CREATE FUNCTION app.enforce_message_image_expiry() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_type smallint;
BEGIN
    IF NEW.image_key IS NOT NULL THEN
        SELECT type INTO v_type FROM app.conversation WHERE id = NEW.conversation_id;
        IF v_type = 1 AND NEW.image_expires_at IS NULL THEN
            RAISE EXCEPTION 'direct-message images must have image_expires_at'
                USING ERRCODE = 'check_violation';
        ELSIF v_type = 2 AND NEW.image_expires_at IS NOT NULL THEN
            RAISE EXCEPTION 'room-message images must not have image_expires_at'
                USING ERRCODE = 'check_violation';
        END IF;
    END IF;
    RETURN NEW;
END
$$;

CREATE TRIGGER trg_message_image_expiry
    BEFORE INSERT OR UPDATE OF image_key, image_expires_at, conversation_id ON app.message
    FOR EACH ROW EXECUTE FUNCTION app.enforce_message_image_expiry();

CREATE TABLE app.message_reaction (
    message_id  bigint      NOT NULL,
    profile_id  bigint      NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    type        smallint    NOT NULL,   -- same codes as reaction
    CONSTRAINT pk_message_reaction PRIMARY KEY (message_id, profile_id),
    CONSTRAINT fk_message_reaction_message_id FOREIGN KEY (message_id)
        REFERENCES app.message (id) ON DELETE CASCADE,
    CONSTRAINT fk_message_reaction_profile_id FOREIGN KEY (profile_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_message_reaction_type CHECK (type BETWEEN 1 AND 6)
);
-- Purge.
CREATE INDEX ix_message_reaction_profile_id ON app.message_reaction (profile_id, message_id);

CREATE TABLE app.message_request (
    id           bigint      GENERATED ALWAYS AS IDENTITY,
    sender_id    bigint      NOT NULL,
    receiver_id  bigint      NOT NULL,
    created_at   timestamptz NOT NULL DEFAULT now(),
    resolved_at  timestamptz,
    public_id    uuid        NOT NULL DEFAULT gen_random_uuid(),
    status       smallint    NOT NULL DEFAULT 1,   -- 1 PENDING, 2 ACCEPTED, 3 DECLINED
    intro        text,
    CONSTRAINT pk_message_request PRIMARY KEY (id),
    CONSTRAINT uq_message_request_public_id UNIQUE (public_id),
    CONSTRAINT fk_message_request_sender_id FOREIGN KEY (sender_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_message_request_receiver_id FOREIGN KEY (receiver_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_message_request_not_self CHECK (sender_id <> receiver_id),
    CONSTRAINT ck_message_request_status CHECK (status IN (1, 2, 3)),
    CONSTRAINT ck_message_request_resolved CHECK ((status = 1) = (resolved_at IS NULL)),
    CONSTRAINT ck_message_request_intro CHECK (
        intro IS NULL OR (char_length(intro) BETWEEN 1 AND 200 AND btrim(intro) <> '')
    )
);
-- One pending request per pair.
CREATE UNIQUE INDEX uq_message_request_pending
    ON app.message_request (sender_id, receiver_id) WHERE status = 1;
-- Inbox.
CREATE INDEX ix_message_request_inbox
    ON app.message_request (receiver_id, created_at DESC) WHERE status = 1;
-- Recent declines, for the sender's cooldown.
CREATE INDEX ix_message_request_declined
    ON app.message_request (sender_id, resolved_at) WHERE status = 3;
-- Purge: needs every row of a person, not only pending or declined ones.
CREATE INDEX ix_message_request_sender_id ON app.message_request (sender_id);
CREATE INDEX ix_message_request_receiver_id ON app.message_request (receiver_id);