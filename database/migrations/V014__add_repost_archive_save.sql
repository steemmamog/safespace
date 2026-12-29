-- V014: quote reposts, archive and saved posts

ALTER TABLE app.post
    ADD COLUMN archived_at    timestamptz,
    ADD COLUMN quoted_post_id bigint,
    ADD COLUMN is_quote       boolean NOT NULL DEFAULT false,
    -- SET NULL: a repost with a comment outlives the original.
    ADD CONSTRAINT fk_post_quoted_post_id FOREIGN KEY (quoted_post_id)
        REFERENCES app.post (id) ON DELETE SET NULL,
    ADD CONSTRAINT ck_post_quote CHECK (quoted_post_id IS NULL OR is_quote),
    ADD CONSTRAINT ck_post_platform_only
        CHECK (community_id IS NULL OR (archived_at IS NULL AND NOT is_quote));

-- Only a repost may have an empty body.
ALTER TABLE app.post
    DROP CONSTRAINT ck_post_body_length,
    DROP CONSTRAINT ck_post_body_not_blank,
    ADD CONSTRAINT ck_post_body CHECK (
        char_length(body) <= 2500 AND (btrim(body) <> '' OR (is_quote AND body = '')));

CREATE INDEX ix_post_quoted_post_id ON app.post (quoted_post_id)
    WHERE quoted_post_id IS NOT NULL;
-- One plain repost per person per post.
CREATE UNIQUE INDEX uq_post_plain_repost ON app.post (author_id, quoted_post_id)
    WHERE is_quote AND body = '' AND quoted_post_id IS NOT NULL;

CREATE FUNCTION app.guard_post_quote() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
    v_original app.post%ROWTYPE;
BEGIN
    SELECT * INTO v_original FROM app.post WHERE id = NEW.quoted_post_id;
    IF NOT FOUND OR v_original.community_id IS NOT NULL OR v_original.archived_at IS NOT NULL
       OR (v_original.is_quote AND v_original.body = '') THEN
        RAISE EXCEPTION 'that post cannot be reposted' USING ERRCODE = 'check_violation';
    END IF;
    PERFORM app.assert_not_blocked(NEW.author_id, v_original.author_id);
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_post_quote_guard BEFORE INSERT ON app.post
    FOR EACH ROW WHEN (NEW.is_quote) EXECUTE FUNCTION app.guard_post_quote();

-- When the original is deleted, a repost with no comment has nothing left to show.
CREATE FUNCTION app.remove_empty_repost() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
    DELETE FROM app.post WHERE id = NEW.id;
    RETURN NULL;
END
$$;
CREATE TRIGGER trg_post_remove_empty_repost AFTER UPDATE OF quoted_post_id ON app.post
    FOR EACH ROW WHEN (NEW.quoted_post_id IS NULL AND NEW.is_quote AND NEW.body = '')
    EXECUTE FUNCTION app.remove_empty_repost();

-- Archived posts are visible to their author only.
ALTER POLICY post_select ON app.post USING (
    (SELECT app.current_profile_id()) IS NOT NULL
    AND (archived_at IS NULL OR author_id = (SELECT app.current_profile_id()))
    AND (
        visibility IN (1, 2)
        OR author_id = (SELECT app.current_profile_id())
        OR EXISTS (SELECT 1 FROM app.community_member m
                   WHERE m.community_id = post.community_id
                     AND m.profile_id = (SELECT app.current_profile_id()))
    )
);

-- The only thing an author may change is archived_at. Text is never edited.
REVOKE UPDATE ON app.post FROM app_rw;
GRANT UPDATE (archived_at) ON app.post TO app_rw;
GRANT UPDATE ON app.post TO orchestrator_rw;
CREATE POLICY post_archive ON app.post FOR UPDATE TO app_rw
    USING (author_id = (SELECT app.current_profile_id()))
    WITH CHECK (author_id = (SELECT app.current_profile_id()));

-- No new comments on a post you cannot see.
ALTER POLICY comment_insert ON app.comment WITH CHECK (
    author_id = (SELECT app.current_profile_id())
    AND EXISTS (SELECT 1 FROM app.post p WHERE p.id = comment.post_id)
);

CREATE TABLE app.saved_post (
    profile_id  bigint      NOT NULL,
    post_id     bigint      NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_saved_post PRIMARY KEY (profile_id, post_id),
    CONSTRAINT fk_saved_post_profile_id FOREIGN KEY (profile_id)
        REFERENCES app.profile (id) ON DELETE RESTRICT,
    CONSTRAINT fk_saved_post_post_id FOREIGN KEY (post_id)
        REFERENCES app.post (id) ON DELETE CASCADE
);
CREATE INDEX ix_saved_post_post_id ON app.saved_post (post_id);

ALTER TABLE app.saved_post ENABLE ROW LEVEL SECURITY;
CREATE POLICY saved_post_orchestrator ON app.saved_post FOR ALL TO orchestrator_rw
    USING (true) WITH CHECK (true);
CREATE POLICY saved_post_select ON app.saved_post FOR SELECT TO app_rw
    USING (profile_id = (SELECT app.current_profile_id()));
CREATE POLICY saved_post_insert ON app.saved_post FOR INSERT TO app_rw
    WITH CHECK (profile_id = (SELECT app.current_profile_id())
                AND EXISTS (SELECT 1 FROM app.post p WHERE p.id = saved_post.post_id));
CREATE POLICY saved_post_delete ON app.saved_post FOR DELETE TO app_rw
    USING (profile_id = (SELECT app.current_profile_id()));

-- Search bypasses row-level security, so it must skip archived posts itself.
CREATE OR REPLACE FUNCTION app.search_posts(p_query text, p_limit int DEFAULT 20)
RETURNS TABLE (id bigint, created_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
    SELECT p.id, p.created_at
    FROM app.post p
    WHERE (SELECT app.current_profile_id()) IS NOT NULL
      AND p.visibility IN (1, 2)
      AND p.archived_at IS NULL
      AND to_tsvector('simple', p.body) @@ websearch_to_tsquery('simple', p_query)
    ORDER BY p.created_at DESC, p.id DESC
    LIMIT least(greatest(p_limit, 1), 100)
$$;
