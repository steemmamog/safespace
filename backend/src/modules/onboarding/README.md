# Onboarding

Creates the account and profile together when the age check passes. Owns no tables.

**Level:** 7

**May import:** everything below, plus auth (not the other level 7 modules)

**Database role:** orchestrator_rw

## Tables it owns

None. This module reads through other modules.

## Folders

- `http-endpoints/`: the URLs people call
- `business-rules/`: who may do what, and what happens
- `tests/`: tests for this module
