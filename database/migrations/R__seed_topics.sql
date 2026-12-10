-- R__seed_topics.sql
-- Canonical topic list for safespace.
-- Idempotent: safe to re-run if topics change.

INSERT INTO app.topic (sort_order, slug, name)
VALUES
    (1,  'tech_ai',       'Tech & AI'),
    (2,  'music',         'Music'),
    (3,  'nature',        'Nature'),
    (4,  'games',         'Games'),
    (5,  'books',         'Books'),
    (6,  'food',          'Food'),
    (7,  'travel',        'Travel'),
    (8,  'art',           'Art'),
    (9,  'fitness',       'Fitness'),
    (10, 'photography',   'Photography'),
    (11, 'movies_tv',     'Movies & TV'),
    (12, 'fashion',       'Fashion'),
    (13, 'psychology',    'Psychology'),
    (14, 'science',       'Science'),
    (15, 'relationships', 'Relationships'),
    (16, 'lifestyle',     'Lifestyle'),
    (17, 'health',        'Health'),
    (18, 'education',     'Education')
ON CONFLICT (slug) DO UPDATE 
SET 
    name = EXCLUDED.name,
    sort_order = EXCLUDED.sort_order;