\set ECHO queries
\set ON_ERROR_ROLLBACK on

INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset b_

-- report
-- fails: ck_report_target_type
INSERT INTO app.report (reporter_id, target_profile_id, target_id, target_type, reason, snapshot)
    VALUES (:a_id, :b_id, 1, 7, 1, '{}');
-- fails: ck_report_reason
INSERT INTO app.report (reporter_id, target_profile_id, target_id, target_type, reason, snapshot)
    VALUES (:a_id, :b_id, 1, 1, 9, '{}');
-- fails: ck_report_snapshot_present_or_expired
INSERT INTO app.report (reporter_id, target_profile_id, target_id, target_type, reason)
    VALUES (:a_id, :b_id, 1, 1, 1);
-- fails: ck_report_snapshot_object
INSERT INTO app.report (reporter_id, target_profile_id, target_id, target_type, reason, snapshot)
    VALUES (:a_id, :b_id, 1, 1, 1, '[]');
-- fails: ck_report_detail_length
INSERT INTO app.report (reporter_id, target_profile_id, target_id, target_type, reason, snapshot, detail)
    VALUES (:a_id, :b_id, 1, 1, 1, '{}', repeat('x', 1001));
-- fails: fk_report_target_profile_id
INSERT INTO app.report (reporter_id, target_profile_id, target_id, target_type, reason, snapshot)
    VALUES (:a_id, 999999, 1, 1, 1, '{}');
-- works
INSERT INTO app.report (reporter_id, target_profile_id, target_id, target_type, reason, snapshot)
    VALUES (:a_id, :b_id, 123, 1, 2, '{"body":"example"}') RETURNING id \gset r_
-- fails: uq_report_open
INSERT INTO app.report (reporter_id, target_profile_id, target_id, target_type, reason, snapshot)
    VALUES (:a_id, :b_id, 123, 1, 2, '{"body":"example"}');
-- works: after resolution the same person may report the same item again
UPDATE app.report SET status = 3, status_changed_at = now() WHERE id = :r_id;
INSERT INTO app.report (reporter_id, target_profile_id, target_id, target_type, reason, snapshot)
    VALUES (:a_id, :b_id, 123, 1, 2, '{"body":"example"}');
-- works: the reporter is purged
UPDATE app.report SET reporter_id = NULL WHERE id = :r_id;
-- fails: ck_report_snapshot_present_or_expired (cleared before an expiry was set)
UPDATE app.report SET snapshot = NULL WHERE id = :r_id;
-- works: expiry first, then clear
UPDATE app.report SET snapshot_expires_at = now() + interval '90 days' WHERE id = :r_id;
UPDATE app.report SET snapshot = NULL WHERE id = :r_id;

-- community reports have no target profile
-- works
INSERT INTO app.report (reporter_id, target_id, target_type, reason, snapshot)
    VALUES (:a_id, 77, 5, 1, '{"community":"x"}');
-- fails: ck_report_target_profile (community report with a person)
INSERT INTO app.report (reporter_id, target_profile_id, target_id, target_type, reason, snapshot)
    VALUES (:a_id, :b_id, 78, 5, 1, '{}');
-- fails: ck_report_target_profile (post report without a person)
INSERT INTO app.report (reporter_id, target_id, target_type, reason, snapshot)
    VALUES (:a_id, 79, 1, 1, '{}');

-- audit_event, inside a transaction that is rolled back
BEGIN;
-- fails: ck_audit_event_target_pair
INSERT INTO app.audit_event (actor_id, target_id, action) VALUES (:a_id, 5, 1);
-- fails: ck_audit_event_target_type
INSERT INTO app.audit_event (actor_id, target_id, target_type, action) VALUES (:a_id, 5, 9, 1);
-- fails: ck_audit_event_target_type (audit stays at 1 to 5)
INSERT INTO app.audit_event (actor_id, target_id, target_type, action) VALUES (:a_id, 5, 6, 1);
-- fails: ck_audit_event_detail_object
INSERT INTO app.audit_event (actor_id, action, detail) VALUES (:a_id, 1, '[]');
-- fails: ck_audit_event_action
INSERT INTO app.audit_event (actor_id, action) VALUES (:a_id, 0);
-- works
INSERT INTO app.audit_event (actor_id, target_id, target_type, report_id, action, detail)
    VALUES (:a_id, 123, 1, :r_id, 1, '{"report":1}') RETURNING id \gset e_
-- works: an event with no target
INSERT INTO app.audit_event (actor_id, action) VALUES (:a_id, 2);
-- fails: permission denied
UPDATE app.audit_event SET action = 3 WHERE id = :e_id;
-- fails: permission denied
DELETE FROM app.audit_event;
-- fails: permission denied
TRUNCATE app.audit_event;
ROLLBACK;
-- expect 0: the rollback left nothing behind
SELECT count(*) AS audit_rows FROM app.audit_event;

-- notification
-- fails: ck_notification_type
INSERT INTO app.notification (recipient_id, type) VALUES (:b_id, 7);
-- fails: ck_notification_target_pair
INSERT INTO app.notification (recipient_id, type, target_id) VALUES (:b_id, 1, 5);
-- fails: ck_notification_target_type (9 is out of range)
INSERT INTO app.notification (recipient_id, type, target_id, target_type) VALUES (:b_id, 1, 5, 9);
-- fails: fk_notification_recipient_id
INSERT INTO app.notification (recipient_id, type) VALUES (999999, 1);
-- works
INSERT INTO app.notification (recipient_id, actor_id, type, target_id, target_type)
    VALUES (:b_id, :a_id, 1, 123, 1) RETURNING id \gset n_
-- works: notification-only target types 6, 7 and 8
INSERT INTO app.notification (recipient_id, type, target_id, target_type) VALUES (:b_id, 2, 41, 6);
INSERT INTO app.notification (recipient_id, type, target_id, target_type) VALUES (:b_id, 3, 42, 7);
INSERT INTO app.notification (recipient_id, type, target_id, target_type) VALUES (:b_id, 5, 43, 8);
-- works: a system notice with no actor
INSERT INTO app.notification (recipient_id, type) VALUES (:b_id, 6);
-- works: marking one read
UPDATE app.notification SET read_at = now() WHERE id = :n_id;

-- the profiles are protected while they have content
-- fails: RESTRICT
DELETE FROM app.profile WHERE id = :a_id;

DELETE FROM app.notification;
DELETE FROM app.report;
DELETE FROM app.profile;