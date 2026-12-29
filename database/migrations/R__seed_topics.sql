-- R__seed_topics.sql
-- The canonical topic list for safespace. Flyway re-runs this file whenever it changes.
--
-- This list is the single source of truth:
--   * a topic in the list is inserted, or updated and made active;
--   * a topic in the database but NOT in the list is retired (is_active = false),
--     never deleted, because people's picks and hashtags may point to it.
-- sort_order is the display order, lowest first. Slugs are permanent: never rename one.
--
-- Order: by how likely someone is to pick it in onboarding (most likely first),
-- not alphabetical. Broad, casual topics lead; deliberate/personal ones follow.

WITH seed (sort_order, slug, name) AS (
    VALUES
        (1,  'humor_memes',    'Humor & memes'),
        (2,  'music',          'Music'),
        (3,  'movies_tv',      'Movies & TV'),
        (4,  'games',          'Games'),
        (5,  'food',           'Food'),
        (6,  'pets_animals',   'Pets & animals'),
        (7,  'sports',         'Sports'),
        (8,  'travel',         'Travel'),
        (9,  'books',          'Books'),
        (10, 'fitness',        'Fitness'),
        (11, 'relationships',  'Relationships'),
        (12, 'tech_ai',        'Tech & AI'),
        (13, 'career_money',   'Career & money'),
        (14, 'art',            'Art'),
        (15, 'photography',    'Photography'),
        (16, 'anime_comics',   'Anime & comics'),
        (17, 'fashion',        'Fashion'),
        (18, 'writing_poetry', 'Writing & poetry'),
        (19, 'nature',         'Nature'),
        (20, 'wellbeing',      'Health & wellbeing'),
        (21, 'psychology',     'Psychology'),
        (22, 'support',        'Support'),
        (23, 'science',        'Science'),
        (24, 'education',      'Education'),
        (25, 'faith',          'Faith & spirituality')
),
upserted AS (
    INSERT INTO app.topic (sort_order, slug, name, is_active)
    SELECT sort_order, slug, name, true FROM seed
    ON CONFLICT (slug) DO UPDATE
        SET name       = EXCLUDED.name,
            sort_order = EXCLUDED.sort_order,
            is_active  = true
    RETURNING id
)
UPDATE app.topic
   SET is_active = false
 WHERE is_active
   AND slug NOT IN (SELECT slug FROM seed);