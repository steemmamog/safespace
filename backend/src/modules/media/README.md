# Media

Image upload, stripping and re-encoding, signed URLs, and queued file deletion.

**Level:** 1

**May import:** platform

**Database role:** app_rw

## Tables it owns

- pending_upload
- object_deletion_queue

## Folders

- `public-interface/`: the only part other modules may import
- `http-endpoints/`: the URLs people call
- `business-rules/`: who may do what, and what happens
- `database-access/`: this module's SQL queries (private)
- `tests/`: tests for this module
- `scheduled-jobs/`: jobs that run on a timer
