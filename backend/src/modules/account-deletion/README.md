# Account Deletion

The purge, and the 3-day cleanup of unfinished signups. Owns no tables.

**Level:** 7

**May import:** everything below, plus auth (not the other level 7 modules)

## Tables it owns

None. This module reads through other modules.

## Folders

- `http-endpoints/`: the URLs people call
- `business-rules/`: who may do what, and what happens
- `scheduled-jobs/`: jobs that run on a timer
- `tests/`: tests for this module
