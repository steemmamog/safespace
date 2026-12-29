-- V015: threaded comments (up to 150 levels) and 15-minute editing

ALTER TABLE app.comment
    ADD COLUMN parent_id bigint,
    ADD COLUMN edited_at timestamptz,
    ADD COLUMN depth     smallint NOT NULL DEFAULT 1,
    ADD CONSTRAINT ck_comment_depth CHECK (depth BETWEEN 1 AND 150),
    ADD CONSTRAINT uq_comment_id_post UNIQUE (id, post_id),
    -- A reply must be on the same post. Deleting a comment deletes its thread.
    ADD CONSTRAINT fk_comment_parent FOREIGN KEY (parent_id, post_id)
        REFERENCES app.comment (id, post_id) ON DELETE CASCADE;

CREATE INDEX ix_comment_parent_id ON app.comment (parent_id)
    WHERE parent_id IS NOT NULL;

-- The database sets depth itself, and refuses replies across a block.
CREATE FUNCTION app.guard_comment_thread() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
    v_depth  smallint;
    v_author bigint;
BEGIN
    NEW.depth := 1;
    IF NEW.parent_id IS NOT NULL THEN
        SELECT depth, author_id INTO v_depth, v_author
          FROM app.comment WHERE id = NEW.parent_id AND post_id = NEW.post_id;
        IF FOUND THEN
            NEW.depth := v_depth + 1;
            PERFORM app.assert_not_blocked(NEW.author_id, v_author);
        END IF;
    END IF;
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_comment_thread BEFORE INSERT ON app.comment
    FOR EACH ROW EXECUTE FUNCTION app.guard_comment_thread();

ALTER TABLE app.post ADD COLUMN edited_at timestamptz;

-- The app may edit text for 15 minutes. The orchestrator is not limited.
CREATE FUNCTION app.guard_body_edit() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF current_user = 'app_rw' THEN
        IF OLD.created_at <= now() - interval '15 minutes' THEN
            RAISE EXCEPTION 'the time to edit has passed'
                USING ERRCODE = 'check_violation', CONSTRAINT = 'edit_window';
        END IF;
        IF OLD.body = '' OR NEW.body = '' THEN
            RAISE EXCEPTION 'text cannot be added to or removed from a repost'
                USING ERRCODE = 'check_violation';
        END IF;
        NEW.edited_at := now();
    END IF;
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_post_body_edit BEFORE UPDATE OF body ON app.post
    FOR EACH ROW WHEN (OLD.body IS DISTINCT FROM NEW.body)
    EXECUTE FUNCTION app.guard_body_edit();
CREATE TRIGGER trg_comment_body_edit BEFORE UPDATE OF body ON app.comment
    FOR EACH ROW WHEN (OLD.body IS DISTINCT FROM NEW.body)
    EXECUTE FUNCTION app.guard_body_edit();

-- The app may change text, but cannot set edited_at, depth or parent_id.
GRANT UPDATE (body) ON app.post TO app_rw;
REVOKE UPDATE ON app.comment FROM app_rw;
GRANT UPDATE (body) ON app.comment TO app_rw;
GRANT UPDATE ON app.comment TO orchestrator_rw;

CREATE POLICY comment_update ON app.comment FOR UPDATE TO app_rw
    USING (author_id = (SELECT app.current_profile_id())
           AND EXISTS (SELECT 1 FROM app.post p WHERE p.id = comment.post_id))
    WITH CHECK (author_id = (SELECT app.current_profile_id()));
