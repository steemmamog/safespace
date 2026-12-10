# Account Deletion

The purge, the 3-day cleanup of unfinished signups, and the removal of expired under-18 bans. Owns no tables.

**Level:** 7

**May import:** everything below, plus auth (not the other level 7 modules)

**Database role:** orchestrator_rw

## Tables it owns

None. This module reads through other modules.

## Folders

- `http-endpoints/`: the URLs people call
- `business-rules/`: who may do what, and what happens
- `scheduled-jobs/`: jobs that run on a timer
- `tests/`: tests for this module
