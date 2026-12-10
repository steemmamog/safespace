-- V012: search through a function, because row-level security stops PostgreSQL from using
-- the full-text index on post.
-- The function runs with the owner's rights (so the index is usable) and applies the rule
-- itself: only platform and public-community posts are searchable, and only for a signed-in
-- person. Members-only posts are never searchable.

CREATE FUNCTION app.search_posts(p_query text, p_limit int DEFAULT 20)
RETURNS TABLE (id bigint, created_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
    SELECT p.id, p.created_at
    FROM app.post p
    WHERE (SELECT app.current_profile_id()) IS NOT NULL
      AND p.visibility IN (1, 2)
      AND to_tsvector('simple', p.body) @@ websearch_to_tsquery('simple', p_query)
    ORDER BY p.created_at DESC, p.id DESC
    LIMIT least(greatest(p_limit, 1), 100)
$$;