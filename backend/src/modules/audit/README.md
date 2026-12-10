# Audit

The append-only record of admin and moderator actions.

**Level:** 1

**May import:** platform

**Database role:** app_rw

## Tables it owns

- audit_event

## Folders

- `public-interface/`: the only part other modules may import
- `database-access/`: this module's SQL queries (private)
- `tests/`: tests for this module
