-- V011: row-level security prototype on post, message and notification
--
-- The app tells the database who is acting at the start of every transaction:
--     SELECT set_config('app.profile_id', $1, true);   -- true = this transaction only
-- With no person set, nothing is visible and nothing can be written (fail closed).
--
-- app_rw is restricted by the policies. orchestrator_rw is a member of app_rw, so the app_rw
-- policies apply to it too, and it gets one more policy that allows everything.
-- safespace_owner owns the tables and bypasses RLS (it is not FORCEd): migrations, the seed,
-- fake data and foreign-key cascades keep working. The app must never connect as the owner.
-- Scheduled jobs on these tables (message expiry, notification cleanup) run as orchestrator_rw.

CREATE FUNCTION app.current_profile_id() RETURNS bigint
LANGUAGE sql STABLE AS $$
    SELECT nullif(current_setting('app.profile_id', true), '')::bigint
$$;

-- The guards below read post and message. Under RLS an invoker who cannot see a row would get
-- "not found" and the guard would let the write through, so they run with the owner's rights.
-- assert_can_interact becomes callable only from those definer functions, so it cannot be
-- used to probe for hidden posts.
ALTER FUNCTION app.guard_comment()          SECURITY DEFINER SET search_path = pg_catalog, pg_temp;
ALTER FUNCTION app.guard_reaction()         SECURITY DEFINER SET search_path = pg_catalog, pg_temp;
ALTER FUNCTION app.guard_comment_reaction() SECURITY DEFINER SET search_path = pg_catalog, pg_temp;
ALTER FUNCTION app.guard_message_reaction() SECURITY DEFINER SET search_path = pg_catalog, pg_temp;
REVOKE EXECUTE ON FUNCTION app.assert_can_interact(bigint, bigint, bigint) FROM PUBLIC;

-- ============================================================
-- post: platform and public-community posts are open to any signed-in person; members-only
-- posts to members of that community and to their author (who may have left); an author or a
-- community owner or moderator may delete; nobody edits (no UPDATE policy).
-- ============================================================
ALTER TABLE app.post ENABLE ROW LEVEL SECURITY;

CREATE POLICY post_orchestrator ON app.post FOR ALL TO orchestrator_rw
    USING (true) WITH CHECK (true);

CREATE POLICY post_select ON app.post FOR SELECT TO app_rw
USING (
    (SELECT app.current_profile_id()) IS NOT NULL
    AND (
        visibility IN (1, 2)
        OR author_id = (SELECT app.current_profile_id())
        OR EXISTS (SELECT 1 FROM app.community_member m
                   WHERE m.community_id = post.community_id
                     AND m.profile_id = (SELECT app.current_profile_id()))
    )
);

CREATE POLICY post_insert ON app.post FOR INSERT TO app_rw
WITH CHECK (author_id = (SELECT app.current_profile_id()));

CREATE POLICY post_delete ON app.post FOR DELETE TO app_rw
USING (
    author_id = (SELECT app.current_profile_id())
    OR EXISTS (SELECT 1 FROM app.community_member m
               WHERE m.community_id = post.community_id
                 AND m.profile_id = (SELECT app.current_profile_id())
                 AND m.role IN (1, 2))
);

-- ============================================================
-- message: a direct chat is visible to its two people; a room to its members, from the moment
-- they joined; expired messages are hidden. The sender must be the acting person. No UPDATE or
-- DELETE policy: only the expiry job and the purge (orchestrator_rw) change messages.
-- ============================================================
ALTER TABLE app.message ENABLE ROW LEVEL SECURITY;

CREATE POLICY message_orchestrator ON app.message FOR ALL TO orchestrator_rw
    USING (true) WITH CHECK (true);

CREATE POLICY message_select ON app.message FOR SELECT TO app_rw
USING (
    (SELECT app.current_profile_id()) IS NOT NULL
    AND (message.expires_at IS NULL OR message.expires_at > now())
    AND EXISTS (
        SELECT 1 FROM app.conversation c
        WHERE c.id = message.conversation_id
          AND (
              (c.type = 1
               AND (SELECT app.current_profile_id()) IN (c.participant_low_id, c.participant_high_id))
              OR (c.type = 2
                  AND EXISTS (SELECT 1 FROM app.community_member m
                              WHERE m.community_id = c.community_id
                                AND m.profile_id = (SELECT app.current_profile_id())
                                AND message.created_at >= m.joined_at))
          )
    )
);

CREATE POLICY message_insert ON app.message FOR INSERT TO app_rw
WITH CHECK (sender_id = (SELECT app.current_profile_id()));

-- ============================================================
-- notification: only the recipient reads, marks read or deletes. A notice can only be created
-- by the person it comes from (actor), so nobody can forge one in another person's name.
-- Notices with no actor are written by orchestrator_rw. Do not use INSERT ... RETURNING on a
-- notice for someone else: the new row is not visible to its author.
-- ============================================================
ALTER TABLE app.notification ENABLE ROW LEVEL SECURITY;

CREATE POLICY notification_orchestrator ON app.notification FOR ALL TO orchestrator_rw
    USING (true) WITH CHECK (true);

CREATE POLICY notification_select ON app.notification FOR SELECT TO app_rw
USING (recipient_id = (SELECT app.current_profile_id()));

CREATE POLICY notification_insert ON app.notification FOR INSERT TO app_rw
WITH CHECK (actor_id = (SELECT app.current_profile_id()));

CREATE POLICY notification_update ON app.notification FOR UPDATE TO app_rw
USING (recipient_id = (SELECT app.current_profile_id()))
WITH CHECK (recipient_id = (SELECT app.current_profile_id()));

CREATE POLICY notification_delete ON app.notification FOR DELETE TO app_rw
USING (recipient_id = (SELECT app.current_profile_id()));