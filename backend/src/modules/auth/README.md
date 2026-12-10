# Auth

Verifies Clerk tokens, runs the age check and the ban checks. The only code that touches the identity schema.

**Level:** special (see the Architecture doc)

**May import:** platform only. Only the authentication guard and the level 7 modules may import auth

**Database role:** identity_rw

## Tables it owns

- account
- banned_identity

## Folders

- `public-interface/`: the only part other modules may import
- `business-rules/`: who may do what, and what happens
- `database-access/`: this module's SQL queries (private)
- `tests/`: tests for this module
