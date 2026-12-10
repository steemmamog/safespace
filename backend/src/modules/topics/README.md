# Topics

The fixed topic list.

**Level:** 1

**May import:** platform

**Database role:** app_rw (read only: the topic list is seeded by a migration)

## Tables it owns

- topic

## Folders

- `public-interface/`: the only part other modules may import
- `http-endpoints/`: the URLs people call
- `business-rules/`: who may do what, and what happens
- `database-access/`: this module's SQL queries (private)
- `tests/`: tests for this module
