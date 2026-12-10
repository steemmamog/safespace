# Communities

Communities, roles, invites and join requests.

**Level:** 4

**May import:** platform, audit, topics, profiles, social-graph

**Database role:** app_rw

## Tables it owns

- community
- community_topic
- community_member
- community_invite
- join_request

## Folders

- `public-interface/`: the only part other modules may import
- `http-endpoints/`: the URLs people call
- `business-rules/`: who may do what, and what happens
- `database-access/`: this module's SQL queries (private)
- `tests/`: tests for this module
- `scheduled-jobs/`: jobs that run on a timer
