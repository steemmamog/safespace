-- V006: post, post_media, hashtag, post_hashtag, comment, comment_reaction, reaction

CREATE TABLE app.post (
    id            bigint       GENERATED ALWAYS AS IDENTITY,
    author_id     bigint       NOT NULL,
    community_id  bigint,                  -- null = platform-wide
    created_at    timestamptz  NOT NULL DEFAULT now(),
    public_id     uuid         NOT NULL DEFAULT gen_random_uuid(),
    topic_id      smallint,                -- required for platform posts
    visibility    smallint     NOT NULL,   -- 1 PLATFORM, 2 PUBLIC_COMMUNITY, 3 MEMBERS_ONLY
    body          text         NOT NULL,
    CONSTRAINT pk_post PRIMARY KEY (id),
    CONSTRAINT uq_post_public_id UNIQUE (public_id),
    CONSTRAINT fk_post_author_id FOREIGN KEY (author_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_post_community_id FOREIGN KEY (community_id)
        REFERENCES app.community (id) ON DELETE CASCADE,
    CONSTRAINT fk_post_topic_id FOREIGN KEY (topic_id)
        REFERENCES app.topic (id) ON DELETE RESTRICT,
    CONSTRAINT ck_post_body_length CHECK (char_length(body) BETWEEN 1 AND 2500),
    CONSTRAINT ck_post_body_not_blank CHECK (btrim(body) <> ''),
    CONSTRAINT ck_post_destination CHECK (
        (community_id IS NULL AND visibility = 1 AND topic_id IS NOT NULL)
        OR (community_id IS NOT NULL AND visibility IN (2, 3))
    )
);

-- Enforce that post.visibility matches the community's join_mode.
-- This protects against application bugs that might try to publish a
-- MEMBERS_ONLY post into a PUBLIC community, or vice versa.
CREATE FUNCTION app.enforce_post_visibility() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_join_mode smallint;
BEGIN
    IF NEW.community_id IS NOT NULL THEN
        SELECT join_mode INTO v_join_mode FROM app.community WHERE id = NEW.community_id;
        
        IF v_join_mode = 3 AND NEW.visibility <> 2 THEN
            RAISE EXCEPTION 'public community posts must have visibility = 2'
                USING ERRCODE = 'check_violation';
        ELSIF v_join_mode IN (1, 2) AND NEW.visibility <> 3 THEN
            RAISE EXCEPTION 'invite-only/approval community posts must have visibility = 3'
                USING ERRCODE = 'check_violation';
        END IF;
    END IF;
    RETURN NEW;
END
$$;

CREATE TRIGGER trg_post_visibility_fixed
    BEFORE INSERT OR UPDATE OF community_id, visibility ON app.post
    FOR EACH ROW EXECUTE FUNCTION app.enforce_post_visibility();

-- Community feed.
CREATE INDEX ix_post_community_feed ON app.post (community_id, created_at DESC, id DESC)
    WHERE community_id IS NOT NULL;
-- Platform feed.
CREATE INDEX ix_post_platform_feed ON app.post (created_at DESC, id DESC)
    WHERE community_id IS NULL;
-- Topic lane.
CREATE INDEX ix_post_topic_lane ON app.post (topic_id, created_at DESC, id DESC)
    WHERE community_id IS NULL;
-- Profile page and purge.
CREATE INDEX ix_post_author_id ON app.post (author_id, created_at DESC);
-- Search: platform and public-community posts only. Queries must use
-- to_tsvector('simple', body) exactly, or this index is not used.
CREATE INDEX ix_post_search ON app.post USING gin (to_tsvector('simple', body))
    WHERE visibility IN (1, 2);

CREATE TABLE app.post_media (
    id            bigint   GENERATED ALWAYS AS IDENTITY,
    post_id       bigint   NOT NULL,
    byte_size     int      NOT NULL,
    width         int      NOT NULL,
    height        int      NOT NULL,
    sort_order    smallint NOT NULL,   -- 0 to 3: at most four items per post
    content_type  smallint NOT NULL,   -- 1 JPEG, 2 PNG, 3 WEBP
    storage_key   text     NOT NULL,   -- random R2 object key
    CONSTRAINT pk_post_media PRIMARY KEY (id),
    CONSTRAINT fk_post_media_post_id FOREIGN KEY (post_id)
        REFERENCES app.post (id) ON DELETE CASCADE,
    CONSTRAINT uq_post_media_sort_order UNIQUE (post_id, sort_order),
    CONSTRAINT uq_post_media_storage_key UNIQUE (storage_key),
    CONSTRAINT ck_post_media_sort_order CHECK (sort_order BETWEEN 0 AND 3),
    CONSTRAINT ck_post_media_content_type CHECK (content_type IN (1, 2, 3)),
    CONSTRAINT ck_post_media_sizes CHECK (byte_size > 0 AND width > 0 AND height > 0),
    CONSTRAINT ck_post_media_storage_key_length CHECK (char_length(storage_key) BETWEEN 1 AND 255)
);

CREATE TABLE app.hashtag (
    id        int         GENERATED ALWAYS AS IDENTITY,
    topic_id  smallint,               -- null = not mapped to a topic
    tag       varchar(50) NOT NULL,
    CONSTRAINT pk_hashtag PRIMARY KEY (id),
    CONSTRAINT uq_hashtag_tag UNIQUE (tag),
    CONSTRAINT fk_hashtag_topic_id FOREIGN KEY (topic_id)
        REFERENCES app.topic (id) ON DELETE RESTRICT,
    CONSTRAINT ck_hashtag_tag_format CHECK (tag ~ '^[a-z0-9_]+$')
);

CREATE TABLE app.post_hashtag (
    post_id     bigint NOT NULL,
    hashtag_id  int    NOT NULL,
    CONSTRAINT pk_post_hashtag PRIMARY KEY (post_id, hashtag_id),
    CONSTRAINT fk_post_hashtag_post_id FOREIGN KEY (post_id)
        REFERENCES app.post (id) ON DELETE CASCADE,
    CONSTRAINT fk_post_hashtag_hashtag_id FOREIGN KEY (hashtag_id)
        REFERENCES app.hashtag (id) ON DELETE RESTRICT
);
-- Hashtag search.
CREATE INDEX ix_post_hashtag_hashtag_id ON app.post_hashtag (hashtag_id, post_id DESC);

CREATE TABLE app.comment (
    id          bigint      GENERATED ALWAYS AS IDENTITY,
    post_id     bigint      NOT NULL,
    author_id   bigint      NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    public_id   uuid        NOT NULL DEFAULT gen_random_uuid(),
    body        text        NOT NULL,
    CONSTRAINT pk_comment PRIMARY KEY (id),
    CONSTRAINT uq_comment_public_id UNIQUE (public_id),
    CONSTRAINT fk_comment_post_id FOREIGN KEY (post_id)
        REFERENCES app.post (id) ON DELETE CASCADE,
    CONSTRAINT fk_comment_author_id FOREIGN KEY (author_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_comment_body_length CHECK (char_length(body) BETWEEN 1 AND 2000),
    CONSTRAINT ck_comment_body_not_blank CHECK (btrim(body) <> '')
);
-- Listing a post's comments in order.
CREATE INDEX ix_comment_post_id ON app.comment (post_id, id);
-- Purge.
CREATE INDEX ix_comment_author_id ON app.comment (author_id);

-- ADDED: Reactions on comments
CREATE TABLE app.comment_reaction (
    comment_id  bigint      NOT NULL,
    profile_id  bigint      NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    type        smallint    NOT NULL,   -- codes 1 to 6, meanings defined in code
    CONSTRAINT pk_comment_reaction PRIMARY KEY (comment_id, profile_id),
    CONSTRAINT fk_comment_reaction_comment_id FOREIGN KEY (comment_id)
        REFERENCES app.comment (id) ON DELETE CASCADE,
    CONSTRAINT fk_comment_reaction_profile_id FOREIGN KEY (profile_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_comment_reaction_type CHECK (type BETWEEN 1 AND 6)
);
-- Purge and "my reactions".
CREATE INDEX ix_comment_reaction_profile_id ON app.comment_reaction (profile_id, comment_id);

CREATE TABLE app.reaction (
    post_id     bigint      NOT NULL,
    profile_id  bigint      NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    type        smallint    NOT NULL,   -- codes 1 to 6, meanings defined in code
    CONSTRAINT pk_reaction PRIMARY KEY (post_id, profile_id),
    CONSTRAINT fk_reaction_post_id FOREIGN KEY (post_id)
        REFERENCES app.post (id) ON DELETE CASCADE,
    CONSTRAINT fk_reaction_profile_id FOREIGN KEY (profile_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_reaction_type CHECK (type BETWEEN 1 AND 6)
);
-- Purge and "my reactions".
CREATE INDEX ix_reaction_profile_id ON app.reaction (profile_id, post_id);