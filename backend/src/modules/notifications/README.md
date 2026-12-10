# Notifications

In-app notifications: listens to events from other modules, keeps the list for each person, and removes old entries.

**Level:** 6

**May import:** every module on levels 0 to 5 (not feed, search, explore, or any level 7 module)

**Database role:** app_rw (its scheduled jobs run as orchestrator_rw)

## Tables it owns

- notification

## Folders

- `public-interface/`: the only part other modules may import
- `http-endpoints/`: the URLs people call
- `business-rules/`: who may do what, and what happens
- `database-access/`: this module's SQL queries (private)
- `tests/`: tests for this module
- `scheduled-jobs/`: jobs that run on a timer
