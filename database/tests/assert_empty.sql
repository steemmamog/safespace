-- Lists every table that still has rows (topic is seeded, so it is excluded).
-- A clean run prints zero rows.
SELECT t.table_schema || '.' || t.table_name AS not_empty
FROM information_schema.tables t
WHERE t.table_schema IN ('app', 'identity')
  AND t.table_type = 'BASE TABLE'
  AND t.table_name <> 'topic'
  AND (xpath('/row/c/text()',
             query_to_xml(format('SELECT count(*) AS c FROM %I.%I', t.table_schema, t.table_name),
                          false, true, '')))[1]::text::int > 0;