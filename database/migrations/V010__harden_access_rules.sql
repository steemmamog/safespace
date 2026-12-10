-- V010: access rules enforced in the database (defense in depth)
-- 1. Privileges   2. Size ceilings   3. Owner rule   4. Guard triggers
-- The Content, Messaging and Communities modules still check access first;
-- these guards stop a bug or an injection in the app role from bypassing them.

-- ============================================================
-- 1. Privileges
-- ============================================================
-- Revoking from app_rw also removes what orchestrator_rw inherits through it,
-- so each revoke is followed by a direct grant.

-- Reports: the app files and reads them. Status changes, purge updates and
-- snapshot clearing belong to the Safety side, which runs as orchestrator_rw.
REVOKE UPDATE, DELETE ON app.report FROM app_rw;
GRANT UPDATE, DELETE ON app.report TO orchestrator_rw;

-- Hashtag-to-topic mapping steers feed ranking: admin only.
REVOKE UPDATE ON app.hashtag FROM app_rw;
GRANT UPDATE ON app.hashtag TO orchestrator_rw;

-- Profile: the app may edit the profile fields a person controls. discovery_hold
-- (Safety), deleted_at (the purge) and onboarded_at (Onboarding) are
-- orchestrator-only. NOTE: a new profile column needs a new grant here.
REVOKE UPDATE ON app.profile FROM app_rw;
GRANT UPDATE (nickname, nickname_set_at, bio, avatar_id, avatar_changed_at, discoverable)
    ON app.profile TO app_rw;
GRANT UPDATE ON app.profile TO orchestrator_rw;

-- ============================================================
-- 2. Size ceilings (safety limits, not product limits)
-- ============================================================
ALTER TABLE app.post_media
    ADD CONSTRAINT ck_post_media_ceilings
    CHECK (byte_size <= 26214400 AND width <= 20000 AND height <= 20000);
ALTER TABLE app.pending_upload
    ADD CONSTRAINT ck_pending_upload_ceilings
    CHECK (byte_size <= 26214400 AND width <= 20000 AND height <= 20000);

-- ============================================================
-- 3. A community with members always has an owner
-- ============================================================
-- Checked at commit, so one transaction can demote the owner and promote a
-- successor. A new community must add its owner in the same transaction.
CREATE FUNCTION app.assert_community_has_owner() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_community bigint := COALESCE(NEW.community_id, OLD.community_id);
BEGIN
    IF EXISTS (SELECT 1 FROM app.community_member WHERE community_id = v_community)
       AND NOT EXISTS (SELECT 1 FROM app.community_member
                       WHERE community_id = v_community AND role = 1) THEN
        RAISE EXCEPTION 'a community with members must have an owner'
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NULL;
END
$$;

CREATE CONSTRAINT TRIGGER trg_community_member_has_owner
    AFTER INSERT OR UPDATE OR DELETE ON app.community_member
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION app.assert_community_has_owner();

-- ============================================================
-- 4. Guard triggers
-- ============================================================

-- No contact in either direction across a block. The message is deliberately
-- generic, so it does not reveal who blocked whom.
CREATE FUNCTION app.assert_not_blocked(p_a bigint, p_b bigint) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    IF p_a IS NULL OR p_b IS NULL THEN
        RETURN;
    END IF;
    IF EXISTS (SELECT 1 FROM app.block
               WHERE (blocker_id = p_a AND blocked_id = p_b)
                  OR (blocker_id = p_b AND blocked_id = p_a)) THEN
        RAISE EXCEPTION 'not permitted' USING ERRCODE = 'check_violation';
    END IF;
END
$$;

-- Reacting to or commenting on a post: only members for community posts, and
-- never across a block. p_content_author_id is the comment's author when the
-- target is a comment.
CREATE FUNCTION app.assert_can_interact(p_post_id bigint, p_actor_id bigint, p_content_author_id bigint)
RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    v_community   bigint;
    v_post_author bigint;
BEGIN
    SELECT community_id, author_id INTO v_community, v_post_author
    FROM app.post WHERE id = p_post_id;
    IF NOT FOUND THEN
        RETURN;   -- the foreign key reports it
    END IF;
    IF v_community IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM app.community_member
        WHERE community_id = v_community AND profile_id = p_actor_id
    ) THEN
        RAISE EXCEPTION 'only members can interact with a community post'
            USING ERRCODE = 'check_violation';
    END IF;
    PERFORM app.assert_not_blocked(p_actor_id, v_post_author);
    IF p_content_author_id IS NOT NULL THEN
        PERFORM app.assert_not_blocked(p_actor_id, p_content_author_id);
    END IF;
END
$$;

-- ---- follow and message_request ----
CREATE FUNCTION app.guard_follow() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM app.assert_not_blocked(NEW.follower_id, NEW.followed_id);
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_follow_guard BEFORE INSERT ON app.follow
    FOR EACH ROW EXECUTE FUNCTION app.guard_follow();

CREATE FUNCTION app.guard_message_request() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM app.assert_not_blocked(NEW.sender_id, NEW.receiver_id);
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_message_request_guard BEFORE INSERT ON app.message_request
    FOR EACH ROW EXECUTE FUNCTION app.guard_message_request();

-- ---- direct chats: only the two people can be participants ----
CREATE FUNCTION app.guard_conversation_participant() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_type smallint;
    v_low  bigint;
    v_high bigint;
BEGIN
    SELECT type, participant_low_id, participant_high_id INTO v_type, v_low, v_high
    FROM app.conversation WHERE id = NEW.conversation_id;
    IF NOT FOUND THEN
        RETURN NEW;   -- the foreign key reports it
    END IF;
    IF v_type <> 1 OR NEW.profile_id NOT IN (v_low, v_high) THEN
        RAISE EXCEPTION 'only the two people in a direct chat can be its participants'
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_conversation_participant_guard
    BEFORE INSERT OR UPDATE OF conversation_id, profile_id ON app.conversation_participant
    FOR EACH ROW EXECUTE FUNCTION app.guard_conversation_participant();

-- ---- messages: who may send ----
CREATE FUNCTION app.guard_message_sender() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_type      smallint;
    v_community bigint;
    v_low       bigint;
    v_high      bigint;
BEGIN
    SELECT type, community_id, participant_low_id, participant_high_id
      INTO v_type, v_community, v_low, v_high
    FROM app.conversation WHERE id = NEW.conversation_id;
    IF NOT FOUND THEN
        RETURN NEW;   -- the foreign key reports it
    END IF;
    IF v_type = 1 THEN
        IF NEW.sender_id NOT IN (v_low, v_high) THEN
            RAISE EXCEPTION 'only the two people in a direct chat can send in it'
                USING ERRCODE = 'check_violation';
        END IF;
        PERFORM app.assert_not_blocked(v_low, v_high);
    ELSIF NOT EXISTS (
        SELECT 1 FROM app.community_member
        WHERE community_id = v_community AND profile_id = NEW.sender_id AND role IN (1, 2)
    ) THEN
        RAISE EXCEPTION 'only owners and moderators can send in a community room'
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_message_sender_guard
    BEFORE INSERT OR UPDATE OF sender_id, conversation_id ON app.message
    FOR EACH ROW EXECUTE FUNCTION app.guard_message_sender();

-- ---- message reactions: room messages only, members only ----
CREATE FUNCTION app.guard_message_reaction() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_type      smallint;
    v_community bigint;
BEGIN
    SELECT c.type, c.community_id INTO v_type, v_community
    FROM app.message m
    JOIN app.conversation c ON c.id = m.conversation_id
    WHERE m.id = NEW.message_id;
    IF NOT FOUND THEN
        RETURN NEW;   -- the foreign key reports it
    END IF;
    IF v_type <> 2 THEN
        RAISE EXCEPTION 'reactions are only allowed on community room messages'
            USING ERRCODE = 'check_violation';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM app.community_member
                   WHERE community_id = v_community AND profile_id = NEW.profile_id) THEN
        RAISE EXCEPTION 'only members can react in a community room'
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_message_reaction_guard BEFORE INSERT ON app.message_reaction
    FOR EACH ROW EXECUTE FUNCTION app.guard_message_reaction();

-- ---- invites: invite-only communities, sent by a member ----
CREATE FUNCTION app.guard_community_invite() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_mode smallint;
BEGIN
    SELECT join_mode INTO v_mode FROM app.community WHERE id = NEW.community_id;
    IF FOUND AND v_mode <> 1 THEN
        RAISE EXCEPTION 'invites are only for invite-only communities'
            USING ERRCODE = 'check_violation';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM app.community_member
                   WHERE community_id = NEW.community_id AND profile_id = NEW.inviter_id) THEN
        RAISE EXCEPTION 'only members can invite'
            USING ERRCODE = 'check_violation';
    END IF;
    PERFORM app.assert_not_blocked(NEW.inviter_id, NEW.invitee_id);
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_community_invite_guard BEFORE INSERT ON app.community_invite
    FOR EACH ROW EXECUTE FUNCTION app.guard_community_invite();

-- ---- join requests: approval communities, resolved by an owner or moderator ----
CREATE FUNCTION app.guard_join_request() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_mode smallint;
BEGIN
    IF TG_OP = 'INSERT' THEN
        SELECT join_mode INTO v_mode FROM app.community WHERE id = NEW.community_id;
        IF FOUND AND v_mode <> 2 THEN
            RAISE EXCEPTION 'join requests are only for approval communities'
                USING ERRCODE = 'check_violation';
        END IF;
        IF EXISTS (SELECT 1 FROM app.community_member
                   WHERE community_id = NEW.community_id AND profile_id = NEW.requester_id) THEN
            RAISE EXCEPTION 'members cannot request to join'
                USING ERRCODE = 'check_violation';
        END IF;
    END IF;
    IF NEW.resolved_by IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM app.community_member
        WHERE community_id = NEW.community_id AND profile_id = NEW.resolved_by AND role IN (1, 2)
    ) THEN
        RAISE EXCEPTION 'only an owner or moderator can resolve a join request'
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_join_request_guard
    BEFORE INSERT OR UPDATE OF resolved_by ON app.join_request
    FOR EACH ROW EXECUTE FUNCTION app.guard_join_request();

-- ---- posts: only members post in a community (a member's posts stay if they leave) ----
CREATE FUNCTION app.guard_post_author() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.community_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM app.community_member
        WHERE community_id = NEW.community_id AND profile_id = NEW.author_id
    ) THEN
        RAISE EXCEPTION 'only members can post in a community'
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_post_author_guard BEFORE INSERT ON app.post
    FOR EACH ROW EXECUTE FUNCTION app.guard_post_author();

-- ---- comments and reactions ----
CREATE FUNCTION app.guard_comment() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM app.assert_can_interact(NEW.post_id, NEW.author_id, NULL);
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_comment_guard BEFORE INSERT ON app.comment
    FOR EACH ROW EXECUTE FUNCTION app.guard_comment();

CREATE FUNCTION app.guard_reaction() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM app.assert_can_interact(NEW.post_id, NEW.profile_id, NULL);
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_reaction_guard BEFORE INSERT ON app.reaction
    FOR EACH ROW EXECUTE FUNCTION app.guard_reaction();

CREATE FUNCTION app.guard_comment_reaction() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_post   bigint;
    v_author bigint;
BEGIN
    SELECT post_id, author_id INTO v_post, v_author FROM app.comment WHERE id = NEW.comment_id;
    IF FOUND THEN
        PERFORM app.assert_can_interact(v_post, NEW.profile_id, v_author);
    END IF;
    RETURN NEW;
END
$$;
CREATE TRIGGER trg_comment_reaction_guard BEFORE INSERT ON app.comment_reaction
    FOR EACH ROW EXECUTE FUNCTION app.guard_comment_reaction();