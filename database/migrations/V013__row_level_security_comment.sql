-- V013: row-level security on comment
-- A comment is visible exactly when its post is visible: the subquery on post is itself
-- subject to the post policies for the acting person. Nobody edits comments (no UPDATE
-- policy). A comment can be deleted by its author, by the author of the post it is on, and by
-- an owner or moderator of that post's community. Jobs run as orchestrator_rw.

ALTER TABLE app.comment ENABLE ROW LEVEL SECURITY;

CREATE POLICY comment_orchestrator ON app.comment FOR ALL TO orchestrator_rw
    USING (true) WITH CHECK (true);

CREATE POLICY comment_select ON app.comment FOR SELECT TO app_rw
USING (
    (SELECT app.current_profile_id()) IS NOT NULL
    AND EXISTS (SELECT 1 FROM app.post p WHERE p.id = comment.post_id)
);

CREATE POLICY comment_insert ON app.comment FOR INSERT TO app_rw
WITH CHECK (author_id = (SELECT app.current_profile_id()));

CREATE POLICY comment_delete ON app.comment FOR DELETE TO app_rw
USING (
    author_id = (SELECT app.current_profile_id())
    OR EXISTS (
        SELECT 1 FROM app.post p
        WHERE p.id = comment.post_id
          AND (p.author_id = (SELECT app.current_profile_id())
               OR EXISTS (SELECT 1 FROM app.community_member m
                          WHERE m.community_id = p.community_id
                            AND m.profile_id = (SELECT app.current_profile_id())
                            AND m.role IN (1, 2)))
    )
);