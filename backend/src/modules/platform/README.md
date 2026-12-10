# Platform

The shared kit: configuration, database connections, logging, rate limits, file storage, the scheduler, the live-connection registry, and small helpers such as the contact-info check and the reserved-nickname list.

**Level:** 0

**May import:** nothing else in the app

**Database role:** app_rw

## Tables it owns

- job_lock

## Folders

- `public-interface/`: the only part other modules may import
- `configuration/`: settings read from environment variables
- `database-connections/`: the two connection pools and the transaction runner
- `logging/`: writing logs, never pairing an IP address with a profile
- `rate-limiting/`: limits on how often someone can do things
- `file-storage/`: talking to Cloudflare R2
- `scheduled-job-runner/`: the scheduler and the job locks
- `live-connection-registry/`: who is connected over WebSocket
- `contact-info-check/`: the detector for phone numbers, emails and handles
- `reserved-nicknames/`: the blocklist of names nobody may take
- `tests/`: tests for this module
