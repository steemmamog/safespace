# Table owners

Every table has exactly one owner module. Only the owner writes to it, and other modules reach
it through the owner's public interface. The exceptions are listed in the last column.
33 tables: 2 in `identity`, 31 in `app`.

Database roles: `identity_rw` (auth only), `orchestrator_rw` (safety, account-deletion,
onboarding), `app_rw` (every other module). Migrations and the topic seed run as `safespace_owner`.

| Table | Owner module | Other writers, and how | Account purge |
|---|---|---|---|
| identity.account | auth | onboarding creates it with the profile, through auth; account-deletion deletes it last, through auth | deleted (last) |
| identity.banned_identity | auth | safety adds bans through auth; the expired-ban cleanup runs in account-deletion through auth (needs `orchestrator_rw`) | kept on purpose |
| app.topic | topics | seeded by the repeatable migration; app roles read only | not person data |
| app.profile | profiles | `onboarded_at` by onboarding, `discovery_hold` by safety, `deleted_at` by account-deletion (all `orchestrator_rw`; `app_rw` has column-level UPDATE on the rest) | kept as tombstone: nickname and bio cleared, discoverable off |
| app.user_topic | profiles | onboarding adds the first picks | deleted |
| app.retired_nickname | profiles | none | deleted |
| app.follow | social-graph | none | deleted in both directions |
| app.block | social-graph | none | deleted in both directions |
| app.mute | social-graph | none | deleted in both directions |
| app.community | communities | none | ownership transfers; deleted when no members remain |
| app.community_topic | communities | none | cascade with the community |
| app.community_member | communities | none | deleted, after ownership transfers |
| app.community_invite | communities | none | deleted, as invitee or inviter |
| app.join_request | communities | none | deleted |
| app.post | content | none | deleted in chunks of about 500, with media, comments, reactions and tags |
| app.post_media | content | a trigger queues the file key in `object_deletion_queue` | cascade from post |
| app.hashtag | content | topic mappings changed by admin tooling as `orchestrator_rw` | kept |
| app.post_hashtag | content | none | cascade from post |
| app.saved_post | content | none | deleted |
| app.comment | content | none | deleted |
| app.comment_reaction | content | none | deleted |
| app.reaction | content | none | deleted |
| app.conversation | messaging | none | kept, so the other person keeps the chat; community rooms go with the community |
| app.conversation_participant | messaging | none | kept, pointing at the tombstone |
| app.message | messaging | a trigger queues the image key when it is cleared or the row is deleted | deleted (messages the person sent) |
| app.message_reaction | messaging | none | deleted |
| app.message_request | messaging | none | deleted, as sender or receiver |
| app.notification | notifications | none | deleted, as recipient or actor |
| app.report | safety | any person files one through safety; status changes and snapshot clearing run as `orchestrator_rw` | kept: reporter cleared; as target, the snapshot is cleared after 90 days |
| app.audit_event | audit | written through audit's interface by communities (moderator removals), safety and the role-grant script; append-only | kept |
| app.platform_role | safety | inserted only by the server-side grant script as the owner | deleted |
| app.pending_upload | media | content and messaging claim a row through media, in the same transaction that saves the post or message | deleted, with the file keys queued |
| app.object_deletion_queue | media | filled by triggers on post_media and message, and by media's own jobs | not person data |
| app.job_lock | platform | none | not person data |

## Database guards that read another module's tables

These triggers (V010) mirror the module checks as a safety net. They are not a way around a
module's public interface.

- Posts: author must be a member (communities).
- Comments and reactions: members only for community posts, and no contact across a block (communities, social-graph).
- Messages: sender is one of the two people in a direct chat, or an owner or moderator in a room; reactions only on room messages by members (communities).
- Follows, message requests, invites: no contact across a block (social-graph).
- Invites and join requests: only for the matching community type, and only from or resolved by a member with the right role (communities).
- Community members: a community with members always has an owner, checked at commit.
## Row-level security

Four tables are row-level secured (V011, V013): post, message, notification, comment.

- The app sets the acting person at the start of every transaction:
  `SELECT set_config('app.profile_id', $1, true)`. With no person set, nothing is visible and nothing can be written.
- app_rw is restricted by the policies. orchestrator_rw sees and changes every row. safespace_owner bypasses RLS and is for migrations only.
- Scheduled jobs on these tables run as orchestrator_rw: message expiry (messaging), notification cleanup (notifications), and the purge (account-deletion).
- Search goes through `app.search_posts()`, a SECURITY DEFINER function, because RLS stops PostgreSQL from using the full-text index directly.
- Guards that read these tables (guard_comment, guard_reaction, guard_comment_reaction, guard_message_reaction) are SECURITY DEFINER.
- Not row-level secured, so the module must check access: reaction, comment_reaction, message_reaction (counts only to the author), conversation_participant, report, community_invite, join_request.
