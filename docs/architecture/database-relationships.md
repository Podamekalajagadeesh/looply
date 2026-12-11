# LOOPLY Database Relationships

Status: design only. This document describes the intended relationships between
the tables in [database-design.md](./database-design.md). Established local
stack context (native Supabase, PostgreSQL 17.12, `supabase/config.jsonc`; no
remote project linked).

**Verified local migration baseline (disposable local stack `looply-mig0001-test` only; read-only inspection, `transaction_read_only = on`; not remote/staging/production):** `supabase_migrations.schema_migrations` records `20261210000000` (`looply_foundation`), `20261210000100` (`public_schema_usage_correction`), and `20261211000000` (`looply_identity_tables`) as applied. Effective schema permissions verified: public USAGE/CREATE = anon `false/false`, authenticated `true/false`, service_role `true/false`, postgres `true/true`; private USAGE/CREATE = anon/authenticated/service_role `false/false`, postgres `true/true`. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Migration history and local inspection do not prove remote, staging, or production state. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.

**Historical audit (2026-12-10, separate inspected local database/state; identity not established):** a read-only audit found expected foundation effects absent in that inspected database (`private` schema and `private.set_updated_at()` not found; expected postgres default-privilege restrictions not found; `supabase_migrations.schema_migrations` not observed). That observation is historical and does not describe the verified `looply-mig0001-test` state above.

## 1. Relationship overview

The model has six relationship clusters:

1. **Identity** — one Supabase Auth user maps to one public profile, one private
   profile, one account state and one preferences row.
2. **Social graph** — follows and blocks are directed edges between profiles.
3. **Communities** — profiles join communities through memberships and receive
   community-scoped roles.
4. **Content** — posts belong to an optional community; named posts have a
   `post_authors` row and anonymous posts have a separate private-access
   ownership row (`public.anonymous_post_owners`, in the `public` PostgreSQL
   schema with access restricted by the documented RLS/grant design). Comments
   and reactions attach to content.
5. **Engagement** — polls attach to poll posts; challenge participations attach
   users to challenges.
6. **Safety** — reports and moderation actions refer to targets logically, while
   notifications reference live content with cascading deletes.

## 2. Entity relationship diagrams

### 2.1 Identity and social graph

```mermaid
erDiagram
    AUTH_USERS ||--|| PROFILES : "owns"
    PROFILES ||--o| PROFILE_PRIVATE : "private data"
    PROFILES ||--|| ACCOUNT_STATES : "state"
    PROFILES ||--|| USER_PREFERENCES : "preferences"
    PROFILES ||--o{ USER_ROLES : "platform roles"
    PROFILES ||..o| ACCOUNT_DELETION_REQUESTS : "retained request, no FK"
    PROFILES |o--o{ FOLLOWS : "follower"
    PROFILES |o--o{ FOLLOWS : "following"
    PROFILES |o--o{ BLOCKS : "blocker"
    PROFILES |o--o{ BLOCKS : "blocked"
```

Notes:

- `AUTH_USERS` is managed by Supabase Auth and is not part of the public schema.
- The profile row is created by an `auth.users` trigger with null `username` and
  null `display_name`. The private row, account state and preferences are created
  in the same transaction. The profile becomes public only after
  `complete_onboarding`.
- A user may have zero or more platform roles. Community roles are separate.
- `ACCOUNT_DELETION_REQUESTS.user_id` has no foreign key to `profiles` or
  `auth.users`. It is an opaque retained reference so the minimal request row
  survives account deletion for a provisional compliance window; no invented
  retention period; no irreversible purge until approved retention and external
  legal-hold procedures exist; the diagram therefore shows a logical, not
  physical, relationship.

### 2.2 Communities and content

```mermaid
erDiagram
    PROFILES ||--o{ COMMUNITIES : "created"
    COMMUNITIES ||--o{ COMMUNITY_MEMBERS : "has"
    PROFILES ||--o{ COMMUNITY_MEMBERS : "joins"
    COMMUNITIES ||--o{ COMMUNITY_RULES : "defines"
    COMMUNITIES ||--o{ POSTS : "contains"
    PROFILES |o--o{ POSTS : "display author"
    POSTS |o--o| PUBLIC_POST_AUTHORS : "named-post owner"
    PROFILES ||--o{ PUBLIC_POST_AUTHORS : "owns named posts"
    POSTS |o--o| PUBLIC_ANONYMOUS_POST_OWNERS : "anonymous-post owner, private access"
    PROFILES ||--o{ PUBLIC_ANONYMOUS_POST_OWNERS : "owns anonymous posts"
    POSTS ||--o{ POST_MEDIA : "future media (not created in MVP)"
    POSTS ||--o{ COMMENTS : "has"
    PROFILES |o--o{ COMMENTS : "writes"
    COMMENTS ||--o{ COMMENTS : "replies"
    POSTS ||--o{ REACTIONS : "receives"
    COMMENTS ||--o{ REACTIONS : "receives"
    PROFILES ||--o{ REACTIONS : "reacts"
```

Notes:

- `POSTS.author_id` is the display author. It is null for anonymous posts and for
  deleted authors.
- `PUBLIC_POST_AUTHORS` (`public.post_authors`) is the named-post ownership vault;
  `PUBLIC_ANONYMOUS_POST_OWNERS` (`public.anonymous_post_owners`) is the separate
  private-access ownership table for anonymous posts (in the `public` PostgreSQL
  schema; access restricted by the documented RLS/grant design). A live post has a
  row in exactly one of them. The invariant is enforced by the creation RPCs and
  the deferred `post_ownership_validate()` check; there is no fallback trigger.
  Neither table has a client read path.
- A comment reply points to a parent comment on the same post.
- A reaction points to exactly one post or one comment, never both.

### 2.3 Polls, challenges, notifications and safety

```mermaid
erDiagram
    POSTS ||--o| POLLS : "poll post"
    POLLS ||--o{ POLL_OPTIONS : "offers"
    POLL_OPTIONS ||--o{ POLL_VOTES : "receives"
    PROFILES ||--o{ POLL_VOTES : "casts"
    COMMUNITIES ||--o{ CHALLENGES : "hosts"
    PROFILES |o--o{ CHALLENGES : "creates"
    CHALLENGES ||--o{ CHALLENGE_PARTICIPATIONS : "has"
    PROFILES ||--o{ CHALLENGE_PARTICIPATIONS : "joins"
    PROFILES ||--o{ NOTIFICATIONS : "receives"
    PROFILES |o--o{ NOTIFICATIONS : "acts"
    PROFILES ||--o{ REPORTS : "reports"
    PROFILES |o--o{ REPORTS : "assigned"
    PROFILES |o--o{ MODERATION_ACTIONS : "acts"
    REPORTS |o--o{ MODERATION_ACTIONS : "resolved by"
```

Notes:

- `REPORTS.target_type` and `REPORTS.target_id` are a logical target snapshot and
  have no foreign key. This is deliberate: reports survive deletion of the
  reported object.
- `MODERATION_ACTIONS.target_type` and `target_id` are also a logical snapshot.
  `moderation_actions` is append-only. Community-scoped rows also carry
  immutable `community_id_snapshot` and `community_name_snapshot`; the live
  `community_id` becomes null when the community is hard-deleted.
- Notifications use real foreign keys to live content and cascade when that
  content is deleted.
- A poll post has exactly one poll; a text post has none. This is enforced by a
  deferred constraint trigger and by the poll-creation RPC.

## 3. Relationship and deletion matrix

The following matrix records the intended foreign-key behaviour. `RESTRICT` is
used where a delete would destroy moderation evidence or leave an invalid state.

| Parent | Child | Cardinality | Delete behaviour | Reason |
| --- | --- | --- | --- | --- |
| `auth.users` | `profiles` | 1:1 | `CASCADE` | Deleting the auth identity must remove the public identity. |
| `profiles` | `profile_private` | 1:0..1 | `CASCADE` | Private data must not outlive the account. |
| `profiles` | `account_states` | 1:1 | `CASCADE` | Account state is part of the account. |
| `profiles` | `account_states.updated_by` | 1:N | `SET NULL` | The state change survives a moderator account deletion. |
| `profiles` | `user_preferences` | 1:1 | `CASCADE` | Preferences are account-scoped. |
| `profiles` | `user_roles` | 1:N | `CASCADE` | Authority is account-scoped. |
| `profiles` | `user_roles.granted_by` | 1:N | `SET NULL` | The role grant survives the granting moderator. |
| `profiles` | `account_deletion_requests.user_id` | logical 1:0..1 | no FK | The opaque request row must survive account deletion for its compliance window. |
| `profiles` | `follows.follower_id` | 1:N | `CASCADE` | Actual account/profile deletion removes follow rows; ban/suspension do not delete follow edges. |
| `profiles` | `follows.following_id` | 1:N | `CASCADE` | Actual account/profile deletion removes follow rows; ban/suspension do not delete follow edges. |
| `profiles` | `blocks.blocker_id` | 1:N | `CASCADE` | Actual account/profile deletion removes block rows; suspension/ban do not delete blocks. |
| `profiles` | `blocks.blocked_id` | 1:N | `CASCADE` | Actual account/profile deletion removes block rows; suspension/ban do not delete blocks. |
| `profiles` | `posts.author_id` | 1:N | `SET NULL` | Retain content and anonymise the display author. |
| `profiles` | `post_authors.author_id` | 1:N | `CASCADE` | Delete the named-post ownership link on account deletion. |
| `profiles` | `anonymous_post_owners.author_id` | 1:N | `CASCADE` | Delete the anonymous-post ownership link on account deletion. |
| `profiles` | `comments.author_id` | 1:N | `SET NULL` | Retain discussion and anonymise the comment author. |
| `profiles` | `reactions.user_id` | 1:N | `CASCADE` | A deleted account cannot react. |
| `profiles` | `poll_votes.user_id` | 1:N | `CASCADE` | A deleted account cannot vote. |
| `profiles` | `community_members.user_id` | 1:N | `CASCADE` | Membership ends with the account. |
| `profiles` | `communities.created_by` | 1:N | `SET NULL` | The community survives its creator. |
| `profiles` | `community_rules.created_by` | 1:N | `SET NULL` | The rule survives its author. |
| `profiles` | `challenges.created_by` | 1:N | `SET NULL` | The challenge survives its creator. |
| `profiles` | `challenge_participations.user_id` | 1:N | `CASCADE` | Participation is account-scoped. |
| `profiles` | `notifications.recipient_id` | 1:N | `CASCADE` | Notifications belong to the recipient. |
| `profiles` | `notifications.actor_id` | 1:N | `SET NULL` | The notification may remain without the actor. |
| `profiles` | `reports.reporter_id` | 1:N | `SET NULL` | Safety record survives; reporter identity is removed. |
| `profiles` | `reports.assigned_to` | 1:N | `SET NULL` | Workload reference is cleared. |
| `profiles` | `reports.resolved_by` | 1:N | `SET NULL` | Resolution identity is cleared. |
| `profiles` | `moderation_actions.actor_id` | 1:N | `SET NULL` | Audit remains; actor identity is removed. |
| `communities` | `community_members.community_id` | 1:N | `CASCADE` | Memberships belong to the community. |
| `communities` | `community_rules.community_id` | 1:N | `CASCADE` | Rules belong to the community. |
| `communities` | `posts.community_id` | 1:N | `CASCADE` | Hard-deleting a community removes its posts. |
| `communities` | `challenges.community_id` | 1:N | `CASCADE` | Community challenges end with the community. |
| `communities` | `reports.community_id` | 1:N | `SET NULL` | The report survives community deletion. |
| `communities` | `moderation_actions.community_id` | 1:N | `SET NULL` | The audit survives community deletion. |
| `communities` | `notifications.community_id` | 1:N | `CASCADE` | The notification target no longer exists. |
| `posts` | `post_authors.post_id` | 1:0..1 | `CASCADE` | Named posts have exactly one vault row; anonymous posts have none. |
| `posts` | `anonymous_post_owners.post_id` | 1:0..1 | `CASCADE` | Anonymous posts have exactly one private-access owner row; named posts have none. |
| `posts` | `post_media.post_id` | 1:N | `CASCADE` | Future media; `post_media` not created in MVP; no media infrastructure. |
| `posts` | `comments.post_id` | 1:N | `CASCADE` | Hard-deleting a post removes its comments. |
| `posts` | `reactions.post_id` | 1:N | `CASCADE` | Reactions belong to the post. |
| `posts` | `polls.post_id` | 1:0..1 | `CASCADE` | A poll belongs to its post. |
| `posts` | `notifications.post_id` | 1:N | `CASCADE` | Notifications about a deleted post are removed. |
| `comments` | `comments.parent_comment_id` | 1:N | `CASCADE` | Hard-deleting a parent removes replies. |
| `comments` | `reactions.comment_id` | 1:N | `CASCADE` | Reactions belong to the comment. |
| `comments` | `notifications.comment_id` | 1:N | `CASCADE` | Notifications about a deleted comment are removed. |
| `polls` | `poll_options.poll_id` | 1:N | `CASCADE` | Options belong to the poll. |
| `poll_options` | `poll_votes.(poll_id, option_id)` | 1:N | `CASCADE` | Deleting an option removes its votes. |
| `challenges` | `challenge_participations.challenge_id` | 1:N | `CASCADE` | Participations belong to the challenge. |
| `challenges` | `notifications.challenge_id` | 1:N | `CASCADE` | Notifications about a deleted challenge are removed. |
| `reports` | `moderation_actions.report_id` | 1:N | `SET NULL` | The audit survives report purge. |
| `moderation_actions` | `moderation_actions.reverses_action_id` | 1:N | `SET NULL` | Reversal references are cleared if the original is purged. |

### 3.1 Deliberate logical references

`reports.target_id` and `moderation_actions.target_id` are not foreign keys. This
is an intentional exception to the otherwise explicit FK policy:

- Safety evidence must survive deletion of a post, comment, user or community.
- A cascading delete would erase reports when a reported user deletes their
  account, allowing evidence destruction.
- A `SET NULL` foreign key would destroy the target identifier, which is needed
  for audit and repeat-abuse detection.
- The target type and id are validated by the write RPC at creation time.
- The target pair is immutable after creation. It is never accepted from an
  untrusted client without validation.
- `account_deletion_requests.user_id` is also a deliberate no-FK reference. It is
   an opaque UUID and minimal workflow state, not a profile-owned child, so it
   survives deletion for a provisional window; no invented retention period. It
   stores no username, email, date of birth, content or unnecessary personal
   data; no irreversible purge until approved retention and external legal-hold
   procedures exist.
- Community-scoped moderation actions add immutable `community_id_snapshot` and
  `community_name_snapshot` columns. The live `community_id` is `SET NULL` on
  community deletion, but the snapshots retain the former identity for audit.

The trade-off is that these rows cannot be joined to the target after deletion.
Moderation UI must display the snapshot and state that the object no longer
exists.

## 4. Key invariants

The following invariants must hold after every transaction. Each one is enforced
by a constraint, trigger, RPC or a combination.

### 4.1 Identity

1. Every `profiles.id` exists in `auth.users.id`.
2. Every profile has exactly one `account_states` and one `user_preferences`.
   A deletion workflow row shares the user UUID but has no FK, so it may survive
   the profile and is not a profile-owned child.
3. A profile is not publish-eligible until onboarding is complete and
   `account_states.status = 'active'`.
4. A user cannot grant themselves a platform role. `user_roles` has no client
   write path.
5. A deleted profile is not visible to other users.
6. `profiles.username` and `profiles.display_name` are either both null
   (incomplete) or both non-null (onboarded); the username is unique when
   non-null.
7. An incomplete profile has no public author label, is not discoverable by
   other users and cannot create content, reactions, follows, memberships,
   votes, challenges or reports.
8. `complete_onboarding` sets username, initial display name, private birth
   date, `profile_private.onboarding_completed_at` and preferences atomically; a
   failure rolls all of them back and leaves no partial public identity. After
   success `private.is_onboarded()` is true; repeated calls are idempotent and
   never overwrite the immutable username.

### 4.2 Social graph

1. A user cannot follow themselves.
2. New follow creation requires both follower and target to be active and onboarded, and neither account may have blocked the other. The current approved helper inventory does not already implement a target-onboarding check; target onboarding enforcement's exact mechanism remains unresolved pending Migration 0011 helper design and explicit founder approval.
3. Block insertion removes follow edges in both directions and relevant notifications between the two accounts (block-action cleanup; not account-ban behavior). The blocker may manually unblock at any time.
4. Block effects are mutual for non-anonymous content, even though the block row is stored only for the blocker.
5. Follow rows remain stored during suspension/ban (ban does not delete follow edges). Participant follow-list reads hide relationships while either participant is inactive; public follower/following counts exclude inactive accounts. Retained relationships may become visible again when both participants are eligible again.
6. Block rows remain stored during suspension/ban/temporary state changes.
7. Actual account/profile deletion removes follow and block rows through existing FK cascades. Feed-post visibility remains governed by separate content-visibility/moderation rules.

### 4.3 Communities

1. A user has at most one membership per community. No anonymous memberships.
2. A community has at least one active admin while the community row exists.
3. Only community admins can change roles; admins/moderators change statuses
   through audited RPCs. There is no direct manager `UPDATE` or `DELETE` policy.
4. An ordinary member cannot promote themselves.
5. The last active admin cannot leave, be demoted or be removed until another
   active admin exists. A parent-community hard-delete cascade is the only
   exception: the guard performs a non-raising parent-existence check and
   permits the cascade only after the community row is gone.
6. Community creation inserts the creator as an active admin in the same
   transaction.
7. A community-scoped post requires active membership at creation time.
8. Self-join validation uses `private.can_join_community(community, status)` with
   definer rights, so an eligible non-member can join a members-only community
   without public `SELECT` on private metadata. **Community visibility is
   approved:** public discovery exposes only `name` + `slug`; detailed metadata,
   rules and member count require `private.can_view_community_details`
   (members/authorized moderators); `private.can_view_community` is the separate
   content rule; no table-level `SELECT` grant on `communities`; explicit
   column-level grant `SELECT (name, slug)`. `private.can_view_community_details`
   is independent of `private.can_join_community`.
8a. **Anonymous community-visibility interlock (H1).** A `BEFORE UPDATE OF
    visibility` trigger `community_visibility_anonymous_guard` on `communities`
    rejects `public → members_only` when a live anonymous post exists in the
    community; anonymous posts require `visibility='public'`, so visibility can
    never be flipped to members-only while a live anonymous post exists.
    Anonymous-post creation (`create_post`/`create_poll_post` +
    `posts_anonymous_community_guard`) and visibility changes serialize on the
    same community-row lock (`communities` `FOR UPDATE`, order `communities`
    -> `posts` -> `community_members`). Live anonymous post =
    `is_anonymous=true AND deleted_at IS NULL AND status <> 'deleted'`;
    soft-deleted excluded; `hidden`/`removed` (moderated) anonymous posts still
    count as live and block; `moderate_post` restoration re-checks
    `private.community_allows_anonymous`; deleted-author anonymous posts (owner
    row removed by account cascade) remain live and block. No irreversible
    purge until approved retention and external legal-hold procedures exist;
    retention provisional (see database design §9).
9. Community rules are unique by position.
10. Self-leave deletes the membership row immediately. Manager-initiated
   removal may retain `status = 'left'` for a provisional moderation window
   (`community_remove` resets `role` to `'member'`); bans remain while active.
   Rejoin reuses a retained `left` row via `join_community(p_slug)` and is
   rejected for a banned member; reactivation only `WHERE status='left'`;
   updates only `status`/`joined_at`/`updated_at`; `role` not written; rejoin
   restores `role='member'`, never elevated; never clears a ban, moderation
   action or pending report.

### 4.4 Posts and anonymity

Anonymous scope: an anonymous post is allowed only in a `visibility = 'public'`
community; it is rejected in members-only communities and on the global feed;
anonymous publishing requires an authenticated, onboarded, active account and
active membership; no anonymous comments, memberships or challenge entries.

0. **Anonymous posts are allowed only in a `visibility = 'public'` community.**
   Anonymous scope rejects members-only communities and the global feed
   (`community_id IS NULL`), requires an authenticated, onboarded, active
   account and active membership, and is rejected with uniform
   `anonymous_community_not_allowed`. A `BEFORE INSERT` `posts_anonymous_community_guard`
   (defence in depth) plus `private.community_allows_anonymous` enforce this.
   A documented `BEFORE UPDATE OF visibility` trigger `community_visibility_anonymous_guard`
   on `communities` rejects changing `visibility` `public → members_only` when
   any **live anonymous post** exists (`is_anonymous=true AND deleted_at IS NULL
   AND status <> 'deleted'`); soft-deleted anonymous posts do not block;
   moderator-`hidden` and moderator-`removed` anonymous posts are not publicly
   visible but are still live and block; `moderate_post` `removed→published`
   restoration re-checks `private.community_allows_anonymous`; deleted-author
   anonymous posts (ownership removed by account cascade) are still live and
   block. Anonymous-post creation and community visibility changes serialize on
   the same community-row lock (`communities` `FOR UPDATE`; order
   `communities` -> `posts` -> `community_members`); a concurrent anonymous
   insert and `public→members_only` change (conceptual order; actual
   target-first; `FOR KEY_SHARE`; `READ COMMITTED`; recheck-after-lock;
   **not proven no-ABBA; not claiming both cannot commit; invariant not
   weakened; runtime**); two concurrent two-session test scenarios are
   documented. `community_members` has no anonymous memberships. The public-community-only anonymous-post rule
   is preserved. (H1.)
1. A live named post has exactly one `post_authors` row and no
   `anonymous_post_owners` row; a live anonymous post has exactly one
   `anonymous_post_owners` row and no `post_authors` row. This is enforced by the
   creation RPCs and the deferred `post_ownership_validate()` check; there is no
   fallback trigger or service-role shortcut.
2. An anonymous post has `posts.author_id IS NULL` and
   `posts.is_anonymous = TRUE`; its creator is recorded only in the private
   `anonymous_post_owners` table.
3. A named post normally has `posts.author_id` equal to the vault author. The only
   exception is account deletion, which nulls the display author and deletes the
   vault row, leaving the retained content as deleted-author content. An
   anonymous post whose owner account is deleted retains no ownership row.
4. `is_anonymous`, `post_type`, `community_id` and `author_id` are immutable
   after insert. The only `author_id` exception is the FK cascade: OLD non-null,
   NEW null, old profile absent and all unrelated post columns unchanged; direct
   nulling is rejected.
5. Ownership rows are immutable: `post_authors.post_id`/`author_id` and
   `anonymous_post_owners.post_id`/`author_id` cannot change. The only write paths
   are `create_post`/`create_poll_post` from verified `auth.uid()`; conflicting
   ownership is rejected without disclosure. Deletion is limited to post/account
   cascades. No client can read either table directly.
6. A text post has non-empty content. A poll post has exactly one poll.
7. A poll post is created atomically with its poll and 2-10 options.
8. A poll has at most one vote per user, enforced by the `(poll_id, user_id)`
   primary key. `cast_poll_vote`, `change_poll_vote` and `withdraw_poll_vote`
   are the only client write paths.
9. A vote's option belongs to the same poll, enforced by the composite foreign
   key.
10. Votes are immutable after closure. There is no reopen operation.
11. The poll question and options are locked after the first vote. `edit_poll`
    locks the poll row and rejects the edit when `polls.first_vote_at` is set.
    Withdrawal never clears the marker.
12. Poll vote, option-edit and close operations serialize on the `polls` row.
    Vote and option-edit paths re-check closure with `clock_timestamp()` after
    acquiring the lock. Lock order is `polls` -> `poll_options` -> `poll_votes`.
13. Clients have no direct write path to `polls`, `poll_options` or
    `poll_votes`; RLS and grants deny direct writes. No approved `service_role`
    path directly UPDATEs or DELETEs a vote; account, post and option deletion act
    only through FK cascades.
14. A user has at most one reaction per post and at most one reaction per
    comment.
15. A comment reply belongs to the same post as its parent.
16. A comment cannot be created on a post that is not published, except through
    a moderator action.
17. `soft_delete_post` is author-owned through `post_authors` and is idempotent
    for named posts. `manage_anonymous_post` is the equivalent idempotent,
    author-owned path for anonymous posts and verifies ownership through
    `anonymous_post_owners`. Both hide the post, delete notifications referencing
    it, and make comments, reactions, poll results and votes unreachable until
    purge, and neither writes a moderation action. Moderator removal is a
    separate audited `moderate_post` action. Replies are not cascaded immediately,
    and challenge participation has no post FK so it is unaffected.
18. `soft_delete_comment` is author-owned and idempotent. The comment and all
    replies under it become hidden because `can_view_comment` requires every
    ancestor to stay `published`; reactions remain as hidden rows and
    notifications referencing the comment are deleted. Rows have provisional
    retention; no irreversible purge until approved retention and external
    legal-hold procedures exist.
19. A null `author_id`/`comment.author_id` is the anonymous or deleted-author
    case and is not itself a visibility denial. An existing author must be
    active/not deleted and not mutually blocked. Ownership is checked through
    `private.owns_post`, which may read either private table, but no policy helper
    returns an owner id or joins either table into a client result.
20. `poll_options.poll_id` is immutable. A direct option delete is blocked after
    the first vote only when the parent poll still exists; the parent-cascade
    deletion path uses a non-raising parent lookup so deleting a voted poll still
    succeeds.
21. A duplicate vote inserted through an `ON CONFLICT DO NOTHING` path cannot set
    `first_vote_at`; the marker trigger checks for the existing vote under the
    poll lock before setting the marker.
22. A platform moderator may resolve a named author through
    `moderation_resolve_post_author` or an anonymous owner through
    `moderation_resolve_anonymous_post_author`. Both require a reason, insert the
    immutable `resolve_post_author` audit row in the same transaction before
    returning, roll back on audit failure and return the uniform
    `post_author_not_available` error on every other failure case.
23. Corrupt ownership is rejected at commit: both tables populated for one post,
    the wrong table for a post type, a missing row for a live post with an owner,
    or an anonymous post with a non-null display `author_id`.
24. Post creation and account deletion serialize through the ownership FK: the
    FK holds `FOR KEY SHARE` on the profile while profile deletion needs
    `FOR UPDATE`; a profile deleted first makes the creation FK check fail, so
    no live post without its correct ownership row is committed.

### 4.5 Challenges

1. A user has at most one participation per challenge.
2. A participation can only be created while the challenge is open; the RPC
   locks the challenge and re-checks `clock_timestamp()` after the lock, so a
   transaction that waited past `ends_at` is rejected.
3. A community challenge requires active membership at join, submit and
   reactivation time.
4. A submitted entry has non-empty entry text and a submission timestamp.
5. No participation transition is allowed at or after `ends_at`, except moderator
   disqualification.
6. Withdrawal sets `withdrawn` on the existing row; reactivation sets `joined` on
   that same row before `ends_at`. Neither creates a duplicate and participation
   history is preserved. A `disqualified` row can only be restored by
   `moderate_challenge_participation` with an audit row.
7. Publish, cancel, join, submit, withdraw, reactivate and participation
   moderation lock the `challenges` row before checking state, in lock order
   `challenges` -> `challenge_participations`. A join or submit cannot commit
   against a concurrently cancelled challenge. Two-session tests are required.
8. Rejoin never bypasses a community ban or moderation restriction:
   `challenge_participation_guard` and `reactivate_challenge_participation`
   recheck active community membership and ban state under the challenge lock;
   challenge reactivation reuses the `withdrawn` participation row rather than
   duplicating it; community-level membership rejoin is separate via
   `join_community`, which uses `private.can_join_community` and reuses a
   retained community `left` row.

### 4.6 Safety and notifications

1. A report has exactly one target type and target id at creation.
2. A reporter cannot create a second active report against the same target.
3. Moderation actions are immutable after insert except four FK-driven
   non-null-to-null transitions: `community_id`, `actor_id`, `report_id` and
   `reverses_action_id`. Each requires the referenced row to be gone and every
   other column unchanged; community snapshots stay immutable. Direct UPDATEs and
   DELETEs are rejected. Reports are mutable only through moderation RPCs.
4. Only platform moderators can read all reports and all moderation actions.
5. Community moderators receive a redacted report queue without reporter
   identity or free-text `details`; resolving a report does not return either.
6. Community-scoped moderation actions require immutable community id/name
   snapshots copied by the RPC, not supplied by the client.
7. Named and anonymous authorship resolution is audited and limited to platform
   moderators through separate RPCs; community moderators cannot resolve either.
8. A notification has exactly one recipient and is readable only by that
   recipient.
9. A user cannot create a notification for another user.
10. A notification never contains the author identity of an anonymous post in a
    payload visible to a non-author.
11. Blocking removes notifications between the two accounts.

## 5. Cross-entity flows

### 5.1 Following feed

1. The viewer's stored `follows` rows identify followed authors (rows may remain stored during suspension/ban; ban does not delete follow edges).
2. `posts` are filtered by `author_id` in the followed set.
3. Anonymous posts have a null display author and are excluded from this feed.
4. RLS/content-visibility rules remove blocked authors, inactive-author visibility as specified, and non-published posts. Feed-post visibility is governed by separate content-visibility/moderation rules, not by follow-row retention alone.
5. Pagination uses `(created_at, id)` keyset ordering.

### 5.2 Community join

1. **Joining is RPC-only via `join_community(p_slug)`.** There is no client
   `INSERT` policy on `community_members`. `join_community` is `SECURITY
   DEFINER`, `SET search_path = ''`, authenticated-only, derives caller from
   `auth.uid()`, resolves the community UUID internally from `p_slug`
   (non-deleted), never exposes community UUID in discovery or errors.
2. `join_community` calls `private.can_join_community(community, requested_status)`
   (definer boolean; no metadata/UUID/denial-reason; independent of
   `private.can_view_community_details`; not requiring public `SELECT` on
   `communities`). Eligible non-member can join a members-only community without
   seeing private metadata. Public discovery exposes only `name` + `slug`.
3. `private.can_join_community` checks requested status matches join policy:
   `open`→`active`, `request`→`pending`. Returns false for
   missing/deleted/ineligible + banned/inactive; one uniform
   `community_not_available`; no metadata. It validates account state, onboarding
   and bans.
4. `join_community` locks `communities` row `FOR UPDATE`; order `communities` ->
   `community_members`. Concurrent `join_community` serialize; PK
   `(community_id, user_id)` + `ON CONFLICT (community_id, user_id) DO UPDATE
   ... WHERE community_members.status='left'`; no duplicates; **not proven
   deadlock-free; runtime two-session test required** (database-design §2.2.1).
5. `join_community` inserts first membership (`role='member'`) or reactivates
   existing `status='left'` in place. **Conflict target `(community_id,user_id)`;
   `DO UPDATE` only when `community_members.status='left'`
   (`WHERE community_members.status='left'`); updates only `status`, `joined_at`,
   `updated_at`; never `community_id`/`user_id`/`role`/`created_at`/audit;
   `role` not written; rejoin restores `role='member'`, never restores elevated
   `moderator`/`admin`; retained-`left` `role='member'`; manager removal resets
   role to `member`; `community_member_guard` rejects elevated reactivation;
   **fail-closed (`community_not_available`); no automatic normalization; no
   automatic reactivation/unban; `set_community_member_role` NOT used for
   `left`; no `repair_retained_left_role` in MVP; exceptional retained-left
   repair = trusted approved audited maintenance (no client RPC; no new RPC;
   `community_role_change` `role`→`member`,`status='left'`,no reactivation,no
   other field,same-txn + audit-failure rollback + no partial + immutable
   snapshots + no erase/reversal; remains `left`; subsequent valid
   `join_community`; `community_member_guard` can't reliably identify calling
   RPC; `service_role` + migration-owner + `FORCE ROW LEVEL SECURITY` +
   `BYPASSRLS` not proven; §4.3.2.1);**
   `community_member_guard` `BEFORE UPDATE` trigger fires for `ON CONFLICT DO
   UPDATE`; not reliant on
   trigger alone; `ON CONFLICT DO NOTHING` not used.** `status='active'`/
   `pending` idempotent no-op; `status='banned'` `community_not_available`;
   never reactivated; never clears ban/moderation/pending report; never bypasses
   moderation; never erases history/audit; preserves last-admin; rechecks
   `can_join_community`. See database-design §4.3.2.1. Only the community-creation trigger
   inserts first `admin` (definer).
6. The creator's membership is inserted as `admin` at community creation.
7. Community admins change roles through `set_community_member_role`; bans,
   unbans and manager removals go through `set_community_member_status`. Both
   write audit rows and are guarded by the last-admin trigger. No client
   manager `UPDATE`; no client `INSERT`. Ordinary members leave by deleting
   their own row (`community_members_delete_self`, self-only, last-admin;
   raw `DELETE` locks `community_members` before `community_member_guard`
   `BEFORE DELETE` locks `communities`, conceptual order not proven; last-admin
   recheck; ABBA runtime; not redefined into new RPC; database-design §2.2.1);
   parent-community cascade sole non-self deletion; `status='left'`
   reactivation only inside `join_community`/audited RPC.
8. A later `join_community` after self-leave creates a fresh row; a
   manager-retained `left` row is reactivated in place. Rejoin rejected while
   banned; never clears ban/moderation/pending report.

### 5.3 Anonymous post

1. The user calls `create_post` with `is_anonymous = true`. The user must be
   authenticated, onboarded and active; the post must be in a `visibility =
   'public'` community (not members-only, not global); active membership is
   required. No anonymous comments, memberships or challenge entries.
2. The function inserts `posts` with a null display author.
3. The function inserts exactly one `anonymous_post_owners` row through
   `private.record_anonymous_post_owner`; it does **not** insert a `post_authors`
   row. The owner id is never placed on the public row or in a notification.
4. Public reads use `posts.author_id`, which is null; no feed, profile, search,
   community or aggregate endpoint joins the ownership table. The owner can see
   their own post through `private.owns_post`, which checks
   `private.owns_anonymous_post` for anonymous posts, without an author label.
5. The owner edits content or soft-deletes through `manage_anonymous_post`;
   moderator removal uses `moderate_post` and does not disclose the owner.
6. A platform moderator with justification calls
   `moderation_resolve_anonymous_post_author`, which requires a reason and writes
   an immutable audit row. Community moderators cannot resolve the owner.
7. A named post instead gets exactly one `post_authors` row and is resolved by
   `moderation_resolve_post_author`; account deletion removes both ownership
   types and leaves retained content without an ownership link.

### 5.4 Report and moderation

1. The user calls `create_report` with a target type and id.
2. The function validates visibility, prevents duplicate active reports and
   derives the community scope.
3. The report appears in the platform queue and, if scoped, in the redacted
   community queue.
4. A moderator takes an action through an RPC.
5. The RPC writes an append-only `moderation_actions` row and applies the
   content/account state change.
6. The target may later be deleted; the report and action retain their logical
   target snapshot.

### 5.5 Account deletion

1. The user calls `request_account_deletion`.
2. The profile is hidden and the state becomes `deletion_pending`.
3. The user may cancel a `pending`, not-yet-worker-acted request; no invented
   grace duration; `cancelled`, `cancelled_at`, `scheduled_for` cleared, account
   state restored; request row marked cancelled and retained, not deleted.
   `scheduled_for` schedules account removal, not purge; `scheduled_for` source
   + duration unresolved (database-design §4.1.6); no pretended value.
4. The server-side deletion job removes the auth user once worker-eligible
   (`status='pending' AND scheduled_for IS NOT NULL AND scheduled_for <=
   now()`). The minimal `account_deletion_requests` row has no profile FK and
   survives for a provisional compliance window (duration not finalised; no
   invented retention period) as compliance evidence unless a separately
   approved external legal-hold procedure requires longer; **no irreversible
   purge until approved retention and external legal-hold procedures exist**;
   no database hold flag is defined or consulted. **Account removal separate
   from later irreversible data purging.**
5. Cascades remove private data, preferences, roles, follows, blocks,
   memberships, reactions, votes and notifications. Self-leave rows are already
   gone; manager-retained `left` rows are retained; provisional retention; no
   irreversible purge until approved retention and external legal-hold
   procedures exist.
6. `posts.author_id` and `comments.author_id` are set to null; retained authored
   content is anonymised.
7. `post_authors` rows are deleted for the user's named posts and
   `anonymous_post_owners` rows for their anonymous posts, breaking the ownership
   link between retained content and the deleted account. Both named and
   anonymous ownership records are removed appropriately; no later author
   resolution is possible for that account; database invariants are preserved
   after deletion.
8. `reports.reporter_id`, `reports.assigned_to`, `reports.resolved_by` and
   `moderation_actions.actor_id` are set to null while audit rows remain.
   `reports.details` remains free text unless an approved retention/redaction
   process removes it; community queues never expose it.
9. Community-scoped `moderation_actions` retain their immutable community id/name
   snapshots after the community row is deleted; the live `community_id` becomes
   null.
10. A sole community admin blocks deletion until ownership transfer or
    community archival is resolved; legal-hold handling remains an approved
    external process.

### 5.6 Poll voting and option edits

1. The author calls `create_poll_post`, which inserts the post, poll and 2-10
   options in one transaction.
2. Before the first vote, the author may call `edit_poll`. It locks the `polls`
   row, checks that the poll is open, checks that `first_vote_at` is null and
   replaces the question/options after validating 2-10 unique labels.
3. A voter calls `cast_poll_vote`. It locks the same `polls` row, checks
   visibility and closure, verifies the option belongs to the poll, inserts one
   vote and sets `first_vote_at` if null. A duplicate is rejected as
   `already_voted`.
4. `change_poll_vote` and `withdraw_poll_vote` use the same lock and checks.
   Change requires an existing vote; withdrawal is idempotent while open.
5. `close_poll` takes the same lock and sets `closed_at`. A vote that waited on
   the lock re-checks closure and fails if closure committed first.
6. If a vote commits first, it sets `first_vote_at` and a waiting `edit_poll`
   fails. If an edit commits first, a waiting vote sees the new options.
   Withdrawal does not clear `first_vote_at`, so the options stay locked. There
   is no interleaving where a vote and an option edit commit against different
   option sets.
7. Results come from `get_poll_results`, which returns aggregate counts only and
   respects `results_visibility`. It never returns voter identities.
   `results_visibility` retains exactly `after_vote`, `after_close`, `always`.
   **`after_close` is defined** as early closure (`closed_at` set) **or** deadline
   reached (`clock_timestamp() >= closes_at`); the single effective-close rule is
   `closed_at IS NOT NULL OR clock_timestamp() >= closes_at`. Single-choice only;
   question/options editable before first vote; first vote permanently locks
   them even if votes are withdrawn.
8. Direct client writes to `polls`, `poll_options` and `poll_votes` are denied.
   No approved `service_role` path directly UPDATEs or DELETEs a vote; future
   administrative corrections must use a poll-locking, audited RPC.
   `poll_lock_after_vote()` provides defence in depth for future write paths.
9. A direct option delete after the first vote raises
   `option_locked_after_first_vote` only while the parent poll exists. The
   parent-cascade path performs a non-raising lookup and permits deletion when
   the poll is already gone, so a voted poll can still be deleted.
10. `poll_options.poll_id` is immutable; `edit_poll` replaces options rather than
    moving them. A duplicate vote inserted through `ON CONFLICT DO NOTHING` does
    not set `first_vote_at`.
11. Stable errors are `poll_not_found_or_visible`, `poll_closed`,
    `already_voted`, `vote_not_found`, `invalid_option`, `not_poll_owner` and
    `not_poll_moderator`; option errors do not distinguish missing from
    wrong-poll options.

## 6. Relationship anti-patterns intentionally avoided

- **No polymorphic foreign key for reactions.** A reaction has two nullable
  foreign keys with a check that exactly one is present. This preserves
  referential integrity.
- **No anonymous owner stored on the public post row.** A boolean plus two
  separate private-access ownership tables (`public.post_authors`,
  `public.anonymous_post_owners`) prevents accidental `author_id` exposure.
- **No direct client insert, update or delete on notifications, reports,
  moderation actions, posts, polls, poll options, poll votes or either ownership
  table.** These operations have security-definer RPCs with validation.
- **No community role on `profiles`.** Platform roles and community roles are
  separate, so community admins cannot become platform moderators.
- **No hard delete of reports with users.** Reports retain a logical target
  snapshot and lose reporter identity only.
- **No denormalised counters in the first migration.** Counts are derived from
  indexed queries until profiling justifies counters.
- **No broad community `SELECT`.** Community visibility is approved: public
  discovery exposes only `name` + `slug`; no table-level `SELECT` grant on
  `communities`; explicit column-level `SELECT (name, slug)`; detailed metadata,
  rules and member count require `private.can_view_community_details`, which is
  independent of `private.can_join_community`.
- **No database legal-hold mechanism.** No `legal_hold` column, table, flag or RPC
  is introduced; retention jobs defer to the separately approved external
  process.
- **No stale anonymous-post client path.** There is no dedicated anonymous-post
  query/RPC in the client inventory; owners see their own anonymous post only
  through boolean visibility helpers in the normal feed.

**Architecture decisions are frozen at the planning level where specified. Local Supabase infrastructure exists (native-runtime stack, Supabase CLI 3.5.0, PostgreSQL 17.12, `supabase/config.jsonc`, no remote project). On disposable local stack `looply-mig0001-test` only, migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded as applied and the approved public/private schema permission matrix was verified by read-only inspection (`transaction_read_only = on`). Migration history and local inspection do not prove remote, staging, or production state. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.**
