# Content

What people write and react to: posts, comments, reactions and hashtags.

**Level:** 5

**May import:** every module on levels 0 to 4 (not messaging)

**Database role:** app_rw

## Tables it owns

- post
- post_media
- hashtag
- post_hashtag
- comment
- comment_reaction
- reaction

## Folders

- `public-interface/`: the only part other modules may import
- `http-endpoints/`: the URLs people call
- `business-rules/`: who may do what, and what happens
- `database-access/`: this module's SQL queries (private)
- `tests/`: tests for this module
