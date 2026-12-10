\set ECHO queries

-- setup: one profile that owns two communities
INSERT INTO app.profile DEFAULT VALUES RETURNING id \gset a_
INSERT INTO app.community (join_mode, name, description) VALUES (3, 'Pub', 'Public test') RETURNING id \gset c_
INSERT INTO app.community (join_mode, name, description) VALUES (1, 'Inv', 'Invite-only test') RETURNING id \gset ci_
INSERT INTO app.community_member (community_id, profile_id, role) VALUES (:c_id, :a_id, 1), (:ci_id, :a_id, 1);

-- post destination rules
-- fails: ck_post_destination (platform post without a topic)
INSERT INTO app.post (author_id, visibility, body) VALUES (:a_id, 1, 'hi');
-- fails: ck_post_destination (platform post with visibility 2)
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 2, 1, 'hi');
-- fails: visibility trigger (public community post with visibility 1)
INSERT INTO app.post (author_id, community_id, visibility, body) VALUES (:a_id, :c_id, 1, 'hi');
-- fails: ck_post_body_length
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, '');
-- fails: ck_post_body_length
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, repeat('x', 2501));
-- fails: ck_post_body_not_blank
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, '   ');
-- works
INSERT INTO app.post (author_id, visibility, topic_id, body) VALUES (:a_id, 1, 1, 'platform post') RETURNING id \gset p_
-- works: public community post, visibility 2
INSERT INTO app.post (author_id, community_id, visibility, body) VALUES (:a_id, :c_id, 2, 'community post') RETURNING id \gset cp_

-- visibility must match the community's join mode
-- fails: public community rejects visibility 3
INSERT INTO app.post (author_id, community_id, visibility, body) VALUES (:a_id, :c_id, 3, 'x');
-- fails: invite-only community rejects visibility 2
INSERT INTO app.post (author_id, community_id, visibility, body) VALUES (:a_id, :ci_id, 2, 'x');
-- works: invite-only community accepts visibility 3
INSERT INTO app.post (author_id, community_id, visibility, body) VALUES (:a_id, :ci_id, 3, 'x');
-- fails: an update to a wrong visibility
UPDATE app.post SET visibility = 3 WHERE id = :cp_id;

-- join_mode is fixed after creation
-- fails: join_mode cannot change
UPDATE app.community SET join_mode = 1 WHERE id = :c_id;
-- works: other columns can change
UPDATE app.community SET name = 'Renamed' WHERE id = :c_id;

-- media
-- works
INSERT INTO app.post_media (post_id, byte_size, width, height, sort_order, content_type, storage_key)
    VALUES (:p_id, 1000, 100, 100, 0, 1, 'key-a');
-- fails: uq_post_media_sort_order
INSERT INTO app.post_media (post_id, byte_size, width, height, sort_order, content_type, storage_key)
    VALUES (:p_id, 1000, 100, 100, 0, 1, 'key-b');
-- fails: ck_post_media_sort_order
INSERT INTO app.post_media (post_id, byte_size, width, height, sort_order, content_type, storage_key)
    VALUES (:p_id, 1000, 100, 100, 4, 1, 'key-c');
-- fails: ck_post_media_content_type
INSERT INTO app.post_media (post_id, byte_size, width, height, sort_order, content_type, storage_key)
    VALUES (:p_id, 1000, 100, 100, 1, 9, 'key-d');
-- fails: ck_post_media_sizes
INSERT INTO app.post_media (post_id, byte_size, width, height, sort_order, content_type, storage_key)
    VALUES (:p_id, 0, 100, 100, 1, 1, 'key-e');
-- fails: uq_post_media_storage_key
INSERT INTO app.post_media (post_id, byte_size, width, height, sort_order, content_type, storage_key)
    VALUES (:p_id, 1000, 100, 100, 2, 1, 'key-a');

-- hashtags
-- fails: ck_hashtag_tag_format
INSERT INTO app.hashtag (tag) VALUES ('Bad');
-- works
INSERT INTO app.hashtag (tag, topic_id) VALUES ('hello', 1) RETURNING id \gset h_
-- fails: uq_hashtag_tag
INSERT INTO app.hashtag (tag) VALUES ('hello');
-- works
INSERT INTO app.post_hashtag (post_id, hashtag_id) VALUES (:p_id, :h_id);
-- fails: pk_post_hashtag
INSERT INTO app.post_hashtag (post_id, hashtag_id) VALUES (:p_id, :h_id);

-- comments and post reactions
-- fails: ck_comment_body_length
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p_id, :a_id, '');
-- fails: ck_comment_body_length
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p_id, :a_id, repeat('x', 2001));
-- works
INSERT INTO app.comment (post_id, author_id, body) VALUES (:p_id, :a_id, 'nice post') RETURNING id \gset cm_
-- fails: ck_reaction_type
INSERT INTO app.reaction (post_id, profile_id, type) VALUES (:p_id, :a_id, 7);
-- works
INSERT INTO app.reaction (post_id, profile_id, type) VALUES (:p_id, :a_id, 1);
-- fails: pk_reaction
INSERT INTO app.reaction (post_id, profile_id, type) VALUES (:p_id, :a_id, 2);

-- comment reactions
-- fails: ck_comment_reaction_type
INSERT INTO app.comment_reaction (comment_id, profile_id, type) VALUES (:cm_id, :a_id, 7);
-- works
INSERT INTO app.comment_reaction (comment_id, profile_id, type) VALUES (:cm_id, :a_id, 1);
-- fails: pk_comment_reaction
INSERT INTO app.comment_reaction (comment_id, profile_id, type) VALUES (:cm_id, :a_id, 2);

-- the profile is protected while it has content
-- fails: RESTRICT
DELETE FROM app.profile WHERE id = :a_id;

-- cascades: deleting a post removes its media, tags, comments and reactions (expect all 0)
DELETE FROM app.post WHERE id = :p_id;
SELECT (SELECT count(*) FROM app.post_media)        AS media,
       (SELECT count(*) FROM app.post_hashtag)      AS tags,
       (SELECT count(*) FROM app.comment)           AS comments,
       (SELECT count(*) FROM app.reaction)          AS reactions,
       (SELECT count(*) FROM app.comment_reaction)  AS comment_reactions;

-- a community with members cannot be deleted
-- fails: RESTRICT
DELETE FROM app.community WHERE id = :c_id;
DELETE FROM app.community_member;
-- deleting the communities removes their posts (expect 0)
DELETE FROM app.community;
SELECT count(*) AS posts_left FROM app.post;

-- cleanup
DELETE FROM app.object_deletion_queue;
DELETE FROM app.hashtag;
DELETE FROM app.profile;