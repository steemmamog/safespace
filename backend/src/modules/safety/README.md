# Safety

Reports and admin actions, and the clearing of expired report snapshots.

**Level:** 7

**May import:** everything below, plus auth (not the other level 7 modules)

**Database role:** orchestrator_rw

## Tables it owns

- report
- platform_role

## Folders

- `http-endpoints/`: the URLs people call
- `business-rules/`: who may do what, and what happens
- `database-access/`: this module's SQL queries (private)
- `scheduled-jobs/`: jobs that run on a timer
- `tests/`: tests for this module
