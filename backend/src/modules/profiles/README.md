# Profiles

Who people are: nickname, avatar, bio and topic picks, and the expiry of retired nicknames.

**Level:** 2

**May import:** platform, topics

**Database role:** app_rw

## Tables it owns

- profile
- user_topic
- retired_nickname

## Folders

- `public-interface/`: the only part other modules may import
- `http-endpoints/`: the URLs people call
- `business-rules/`: who may do what, and what happens
- `database-access/`: this module's SQL queries (private)
- `tests/`: tests for this module
- `scheduled-jobs/`: jobs that run on a timer
