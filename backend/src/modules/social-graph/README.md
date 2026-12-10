# Social Graph

Relationships between profiles: follows, blocks and mutes.

**Level:** 3

**May import:** platform, profiles

**Database role:** app_rw

## Tables it owns

- follow
- block
- mute

## Folders

- `public-interface/`: the only part other modules may import
- `http-endpoints/`: the URLs people call
- `business-rules/`: who may do what, and what happens
- `database-access/`: this module's SQL queries (private)
- `tests/`: tests for this module
