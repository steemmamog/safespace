-- V004: follow, block, mute

CREATE TABLE app.follow (
    follower_id  bigint      NOT NULL,
    followed_id  bigint      NOT NULL,
    created_at   timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_follow PRIMARY KEY (follower_id, followed_id),
    CONSTRAINT fk_follow_follower_id FOREIGN KEY (follower_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_follow_followed_id FOREIGN KEY (followed_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_follow_not_self CHECK (follower_id <> followed_id)
);
-- Follower counts and lists.
CREATE INDEX ix_follow_followed_id ON app.follow (followed_id, follower_id);

CREATE TABLE app.block (
    blocker_id  bigint      NOT NULL,
    blocked_id  bigint      NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_block PRIMARY KEY (blocker_id, blocked_id),
    CONSTRAINT fk_block_blocker_id FOREIGN KEY (blocker_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_block_blocked_id FOREIGN KEY (blocked_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_block_not_self CHECK (blocker_id <> blocked_id)
);
-- "Who has blocked me".
CREATE INDEX ix_block_blocked_id ON app.block (blocked_id, blocker_id);

CREATE TABLE app.mute (
    muter_id    bigint      NOT NULL,
    muted_id    bigint      NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_mute PRIMARY KEY (muter_id, muted_id),
    CONSTRAINT fk_mute_muter_id FOREIGN KEY (muter_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_mute_muted_id FOREIGN KEY (muted_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT ck_mute_not_self CHECK (muter_id <> muted_id)
);
-- The purge deletes mutes in both directions, so it needs this lookup.
CREATE INDEX ix_mute_muted_id ON app.mute (muted_id, muter_id);