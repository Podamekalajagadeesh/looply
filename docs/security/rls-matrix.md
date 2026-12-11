# LOOPLY Row Level Security Matrix

Status: design only. RLS policies described here have not been created, applied, or
tested.

**Verified local migration baseline (disposable local stack `looply-mig0001-test` only; read-only inspection, `transaction_read_only = on`; not remote/staging/production):** migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded in `supabase_migrations.schema_migrations` as applied. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Effective schema permissions verified:

| Role | public USAGE | public CREATE | private USAGE | private CREATE |
|---|---:|---:|---:|---:|
| anon | false | false | false | false |
| authenticated | true | false | false | false |
| service_role | true | false | false | false |
| postgres | true | true | true | true |

Migration history and local inspection do not prove remote, staging, or production state. No remote/staging/production verification is claimed. The next application migration set must implement this matrix and the planned tests must be run against a local/disposable Supabase instance before any deployment. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.

Companion documents:

- [Database design](../architecture/database-design.md)
- [Threat model](./threat-model.md)
- [Migration plan](../architecture/migration-plan.md)

## 1. Security model

### 1.1 Roles

| Role | Use | RLS behaviour |
| --- | --- | --- |
| `anon` | Unauthenticated requests using the public **publishable key** (formerly "anon key"; Supabase CLI 3.5.0 prints `Publishable`). | No table privileges. No policies. All access denied. |
| `authenticated` | Signed-in mobile users. | Subject to RLS and column grants. |
| `service_role` | Server-only jobs, Edge Functions and administrative scripts. Not migrations; those use the configured object-owner role. **Trusted server-side service role.** | **`BYPASSRLS`. `BYPASSRLS` does NOT itself grant table privileges** (table `GRANT`/`REVOKE` still apply); server-only; not a client; `PUBLIC` `EXECUTE` revoked; `REVOKE`+`GRANT` explicit; **local read-only preflight inspected `service_role` role attributes and recorded default ACLs; production is not assumed.** Never shipped to a mobile client. Trusted backend service vs untrusted client. |
| Configured object-owner / migration role | Schema owner and migrations. Local Migration 0001 owner and sole object creator is `postgres`; production ownership is separate and unapproved. | Owns tables and bypasses RLS; `FORCE ROW LEVEL SECURITY` is deliberately off (§1.2). Migrations must never run from a client, and no client role owns objects or can `SET ROLE` to this role. |

`anon` is not used for anonymous publishing. Anonymous posts are published by
authenticated users. The **publishable key** may exist in the mobile app for
Supabase Auth endpoints, but it must have no table access. **Terminology:**
- **Publishable key** (formerly "anon key"; CLI prints `Publishable`) is
  **intended for client use**; it is not a secret and grants no table access by
  itself.
- **Secret / `service_role` credential** (CLI prints `Secret`) **must remain
  server-side** (server env only); never shipped, committed, logged or returned;
  `service_role` `BYPASSRLS` does not imply `GRANT` (§1.1/§5).
- **Anonymous posts are different from Supabase anonymous authentication.** An
  "anonymous post" is an **authenticated, onboarded, active** user hiding
  authorship (`is_anonymous=true`, `author_id=null`, private
  `anonymous_post_owners`, no anonymous memberships/comments/challenge entries;
  anonymous posts only in `visibility='public'` communities). **Supabase
  anonymous sign-ins (`auth.enable_anonymous_sign_ins`) are disabled** in
  `supabase/config.jsonc` (`false`); the `anon` role has no table access. All
  existing security restrictions are preserved.

### 1.2 Conventions used in this document

- `uid` means `(select auth.uid())`. Wrapping the function in a subquery lets the
  planner evaluate it once per statement.
- `is_mod` means `private.is_platform_moderator()`, which is true only for an
  active `moderator` or `admin` row in `user_roles`.
- All RLS helper functions are `SECURITY DEFINER`, have `SET search_path = ''`,
  derive the actor from `auth.uid()` and live in the `private` schema. That
  schema is **not** exposed by PostgREST. The internal poll locking helper is
  also security-definer but derives no actor; it is not used by RLS policies.
- Policies are permissive by default. A table with no policy for an operation
  denies that operation. `post_authors` and `anonymous_post_owners` deliberately
  have no client policies at all; ownership is exercised only through RPCs and
  private helpers.
- `FORCE ROW LEVEL SECURITY` is **not** enabled, with this recorded justification:
  the configured object owner must maintain tables, fire triggers and run
  server-side cleanup, and applying policies to it would break maintenance. This
  is safe only because no client role (`anon`, `authenticated`) owns a table, has
  `CREATE` on `public` or `private`, or can `SET ROLE` to the owner, and
  `service_role` is server-only with no schema `CREATE` on `public` or `private`
  and no `private` `USAGE` in 0001. If a client-facing role ever becomes an object
  owner, `FORCE ROW LEVEL SECURITY` must be enabled and this entire matrix
  re-reviewed. Re-confirm this in the 0015 grant review.
- Strategy C is authoritative for case-insensitive identity lookup: `text` columns,
  lowercase ASCII validation, `pg_catalog.lower(column) = pg_catalog.lower(input)`,
  and functional unique indexes on `(pg_catalog.lower(column))`. `pg_catalog` is
  implicitly available under the pinned empty `search_path`; no
  extension-specific type, operator, cast or function is assumed. See database
  design §11.
- Views use `security_invoker = true` unless explicitly documented otherwise.
- No policy uses `USING (true)` on a user-related table.

### 1.3 Required helper functions

| Helper | Returns true when |
| --- | --- |
| `private.is_blocked_with_me(target_user uuid)` | The current user blocked the target or the target blocked the current user. |
| `private.is_platform_moderator()` | The current user has an active `moderator` or `admin` platform role. |
| `private.is_account_active(target_user uuid)` | The target profile exists, is not deleted, and `account_states.status = 'active'`. |
| `private.is_onboarded()` | The current user's account is active, the profile is not deleted and has non-null `username` and `display_name`, a date of birth is present **and satisfies 18+ via `private.is_18_plus(date_of_birth, current_date)`** (exact anniversary incl. Feb-29→Mar-1 non-leap; **not** `current_date - interval '18 years'` alone; DOB immutable after onboarding; not circular with `profile_private_dob_guard`), and `profile_private.onboarding_completed_at` is non-null. Underage/missing DOB cannot be onboarded. |
| `private.is_community_member(community uuid)` | The current user has an active membership in the community. |
| `private.is_community_moderator(community uuid)` | The current user is an active community `moderator` or `admin`. |
| `private.is_community_admin(community uuid)` | The current user is an active community `admin`. |
| `private.is_community_banned(community uuid)` | The current user is banned from the community. |
| `private.can_view_community(community uuid)` | Approved **content-visibility** rule: the community is not deleted, the caller is not banned, and the community is `public` or the caller is an active member; platform and community moderators retain access to their own community. It gates posts/comments/challenges; it grants no access to detailed metadata; it is not the public-discovery rule. |
| `private.can_view_profile(target_user uuid)` | Boolean-only visibility decision for profile lookups and RPCs that accept a user id: true for the owner, a platform moderator, or an active, undeleted, non-mutually-blocked profile. It never returns profile data, an owner id or a reason for denial. |
| `private.can_view_community_details(community uuid)` | Approved **detail** rule: true for an active member, an authorized community moderator/admin, or a platform moderator; false otherwise. Gates `public.get_community_details`, `community_rules` reads and `get_community_member_count`. Separate helper, independent of `private.can_join_community`; returns a boolean only. |
| `private.can_join_community(community uuid, requested_status text)` | Definer-backed boolean join validation: true only for an onboarded, active, non-banned caller, a non-deleted community with eligible join policy, and a requested status consistent with that policy. Non-banned = not community-`banned`. **Already-active** → safe idempotent no-op only (not new insert; `ON CONFLICT … WHERE status='left'` not matched; no role change; no `community_not_available`). **Already-pending** (`request` community) → safe idempotent no-op only (no duplicate; no status→active; no `community_not_available`). **Banned** → false → `community_not_available`; never reactivated. Retained-`left` `role='member'` → true; retained-`left` elevated `role<>'member'` not silently honored; **fail-closed (`community_not_available`); no `repair_retained_left_role` in MVP; trusted approved audited maintenance** (not `set_community_member_role`, which targets active members). `requested_status` recomputed under lock. It reads community metadata with definer rights so a non-member joining a members-only community does not need public `SELECT` on that metadata, and it returns no metadata or denial reason. Independent of `private.can_view_community_details`. |
| `private.owns_post(post uuid)` | The current user is the owner of a named post through `post_authors` or an anonymous post through `anonymous_post_owners`. It returns a boolean and never returns the owner id. |
| `private.owns_anonymous_post(post uuid)` | The current user is the `anonymous_post_owners.author_id` for that post; false for named posts. |
| `private.record_anonymous_post_owner(post uuid)` | Internal procedure called only by `create_post`/`create_poll_post`. Derives the author from verified `auth.uid()`, verifies the post is anonymous, accepts an existing row only if it belongs to that actor and the post type matches, rejects conflicting ownership without disclosure, and inserts in the same transaction as the post. Not a client function. |
| `private.post_ownership_validate()` | Deferred trigger function enforcing the mutually exclusive ownership states; not a client function. |
| `private.can_moderate_post(post uuid)` | The user is a platform moderator or an active moderator/admin of the post's community. |
| `private.can_view_post(post uuid)` | The post is visible under published/community rules or the user owns/moderates it. A null `author_id` (anonymous or deleted author) is not itself a reason to hide the post; an existing author must be active and not mutually blocked. |
| `private.can_view_comment(comment uuid)` | The comment's post is visible, the comment and every ancestor comment are `published`, and an existing author is active/not blocked. A null author (deleted account) is not itself a reason to hide an otherwise visible comment. Owners/moderators retain their documented access. |
| `private.can_view_poll(poll uuid)` | The associated post is visible. |
| `private.is_poll_open(poll uuid)` | Read-side display check: the poll is not manually closed, `now() < closes_at`, and the post is published. Write RPCs re-check with `clock_timestamp()` under the poll row lock. |
| `private.can_vote_in_poll(poll uuid)` | Read-side precheck only: the poll is open, the post is visible, the account is onboarded/active, and the author is not blocked. Vote RPCs repeat the checks after locking the poll. |
| `private.can_view_challenge(challenge uuid)` | The challenge is published/visible in its community or the user manages it. |
| `private.is_challenge_open(challenge uuid)` | The challenge is published, not deleted, and `now()` is within its date range. |
| `private.can_manage_challenge(challenge uuid)` | The user is a platform moderator or an admin of the challenge's community. Creator privileges depend on current authorization, not historical creation; no permanent creator privilege persists after losing the required role; no standing creator grant. |

`private.lock_poll_for_update(poll uuid)` is an internal volatile helper used by
poll RPCs, `poll_vote_mark_first()` and `poll_lock_after_vote()`. It performs
`SELECT ... FOR UPDATE` on the poll and is not used by RLS policies or granted to
clients. `private.record_anonymous_post_owner` and
`private.post_ownership_validate()` are likewise internal and have no client
execute grant.

Helpers must never return an owner id. They return booleans only. Owner ids can
be returned only by the two platform-only, audited RPCs
`moderation_resolve_post_author` (named posts) and
`moderation_resolve_anonymous_post_author` (anonymous posts).

## 2. Policy matrix

Legend: `own` means the row's user/owner column equals `uid`. "No policy" means
the operation is denied by default and must go through a documented RPC or the
service role.

| Table | RLS | SELECT | INSERT | UPDATE | DELETE |
| --- | --- | --- | --- | --- | --- |
| `profiles` | Yes | Own, or active undeleted profile not blocked; platform mods see all | No policy (auth trigger) | Own active profile; approved columns only | No policy (server soft delete) |
| `profile_private` | Yes | Own only | **No `anon`/`authenticated` `INSERT` policy + no `INSERT` grant** (only trusted `handle_new_user` + `complete_onboarding` `SECURITY DEFINER`); `profile_private_dob_guard` `BEFORE INSERT` | **No `anon`/`authenticated` `UPDATE` policy + no `UPDATE` grant**; `profile_private_dob_guard`; `onboarding_completed_at` not client; only `complete_onboarding` sets it; `profile_private_dob_guard` can't identify calling RPC | **No `anon`/`authenticated` `DELETE` policy + no `DELETE` grant**; removal only `ON DELETE CASCADE` from `profiles`/`auth.users` (trusted); `profile_private_dob_guard`; not client. `service_role` server-only + `BYPASSRLS`≠`GRANT`; `REVOKE`/`GRANT` verify; trusted service-role/owner not client. **Decision A**. |
| `account_states` | Yes | Own or platform mod | No policy | No policy | No policy |
| `user_preferences` | Yes | Own | Own | Own | No policy |
| `user_roles` | Yes | Own roles | No policy | No policy | No policy |
| `account_deletion_requests` | Yes | Own | No policy (RPC) | No policy (RPC) | No policy |
| `blocks` | Yes | Blocker only | `blocker_id = uid`, no self-block | No policy | Blocker only |
| `follows` | Yes | Follower or following | `follower_id = uid`, target active/not blocked, no self-follow | No policy | Follower only |
| `communities` | Yes | **Approved:** public discovery column-level `SELECT (name, slug)` only; no table-level `SELECT`; detailed metadata/rules/member count require `can_view_community_details`. (RLS row rule: not deleted + content visibility `can_view_community` for content; discovery is column-grant tier.) | No policy (RPC) | Community admin, active community | No policy (soft delete) |
| `community_members` | Yes | Own, community mods, platform mods | **No policy — RPC-only joining via `public.join_community(p_slug)`.** The unsupported direct self-service INSERT path is removed; there is no `community_members` INSERT grant or policy for `authenticated`, no self-service `role='member'` insert and no client-supplied community UUID. `join_community` is `SECURITY DEFINER`, `SET search_path = ''`, authenticated-only, resolves the community UUID internally from `p_slug`, validates availability/join-policy/account-state/onboarding/bans, locks `communities` `FOR UPDATE` (order `communities` -> `community_members`), inserts a first membership or reactivates `status='left'`, never reactivates `status='banned'`, is concurrent-join safe and uses uniform `community_not_available`. Only the community-creation trigger inserts a first `admin`, with definer rights. | No policy (audited role/status RPCs); community UUID is not granted for discovery | Self only; parent-community cascade; last-admin guard |
| `community_rules` | Yes | `can_view_community_details` or platform mod | Community admin | Community admin | Community admin |
| `posts` | Yes | `can_view_post(id)` | No policy (RPC) | Named-post owner only: `owns_post`, published, active, not anonymous; content column only | No policy (soft delete RPC) |
| `post_authors` | Yes | No client policy (owner visibility via `owns_post`) | No policy (RPC/trigger); named posts only | No policy; `post_id`/`author_id` immutable | No policy; cascade only |
| `anonymous_post_owners` | Yes | No policy (deny all client reads) | No policy (RPC/helper only); anonymous posts only | No policy; `post_id`/`author_id` immutable | No policy; cascade only |
| `post_media` | not created in MVP | No policy (not created; disabled) | No policy (not created; disabled) | No policy | No policy |
| `comments` | Yes | `can_view_comment(id)` | Self, published post, visible parent | Owner, published, active; content column only | No policy (soft delete RPC) |
| `reactions` | Yes | Own only | Self, visible target, one target | Self, visible target; kind column only | Self only |
| `polls` | Yes | `can_view_poll(id)` | No policy (RPC) | No policy (RPC) | No policy |
| `poll_options` | Yes | `can_view_poll(poll_id)` | No policy (RPC) | No policy (RPC) | No policy |
| `poll_votes` | Yes | Own only | No policy (RPC) | No policy (RPC) | No policy (RPC) |
| `challenges` | Yes | `can_view_challenge(id)` | No policy (RPC) | No policy (RPC) | No policy |
| `challenge_participations` | Yes | Own, challenge managers, platform mods | No policy (RPC) | No policy (RPC) | No policy |
| `notifications` | Yes | Recipient only, actor not blocked | No policy (triggers/server) | Recipient; `read_at` only | Recipient only |
| `reports` | Yes | Reporter or platform mod; community queue is redacted RPC | No policy (RPC) | No policy (RPC) | No policy |
| `moderation_actions` | Yes | Platform mods only; community audit RPC redacted | No policy (RPC) | No policy (append-only; four FK null transitions only) | No policy (append-only) |

## 3. Detailed policies

The expressions below are the intended policy bodies. They are written in
PostgreSQL policy syntax but are not applied migrations.

### 3.1 Profiles and private data

```sql
alter table public.profiles enable row level security;

create policy profiles_select on public.profiles
for select to authenticated
using (
  id = (select auth.uid())
  or private.is_platform_moderator()
  or (
    deleted_at is null
    and username is not null
    and display_name is not null
    and private.is_account_active(id)
    and not private.is_blocked_with_me(id)
  )
);

create policy profiles_update_own on public.profiles
for update to authenticated
using (
  id = (select auth.uid())
  and deleted_at is null
  and private.is_account_active((select auth.uid()))
)
with check (
  id = (select auth.uid())
  and deleted_at is null
  and private.is_account_active((select auth.uid()))
);
```

`profiles` has no client `INSERT` policy. The `auth.users` trigger creates the
row. It has no client `DELETE` policy. Account deletion is a service-role
operation.

Column grants:

- `SELECT`: all public profile columns.
- `UPDATE`: `display_name`, `bio`, `avatar_url`, `cover_url`.
- `username` is immutable in the MVP. A support RPC may change it later with
  audit. It is set only by `complete_onboarding`.
- `deleted_at`, `created_at` and `updated_at` are not client-updatable.
- A profile with null `username` or null `display_name` is incomplete: only the
  owner and platform moderators can select it, and it has no public author
  label. The `(username IS NULL) = (display_name IS NULL)` check prevents a
  half-filled public identity.

```sql
alter table public.profile_private enable row level security;

create policy profile_private_select_own on public.profile_private
for select to authenticated
using (user_id = (select auth.uid()));
```

`profile_private` has no client `INSERT`/`UPDATE` policy and no client
`INSERT`/`UPDATE` grant for `anon`/`authenticated`; `profile_private_dob_guard`
`BEFORE INSERT OR UPDATE` fires for all roles. `complete_onboarding`
(`SECURITY DEFINER`, owned by `<MIGRATION_OWNER_ROLE>`, `search_path=''`,
authenticated-only) inserts the date of birth, sets the username and initial
display name, writes preferences and marks the account active in one
transaction; **only `complete_onboarding` may set `onboarding_completed_at`; no
exposed RPC allows clients to set/manipulate onboarding authorization context
or `onboarding_completed_at`.** `service_role` server-only + bypasses RLS but
trigger still fires; `service_role` must not set `onboarding_completed_at`
outside `complete_onboarding`; trusted `service_role` privilege review;
migration-owner + `service_role` separate trusted boundaries (trusted owner
outside malicious-client; can `set_config`,`ALTER`,`DISABLE TRIGGER`,`DROP`,
`GRANT`,`BYPASSRLS`; `FORCE RLS` not enough; not claiming PG prevents);
**no custom GUC authorization proof; `profile_private_dob_guard` can't prove
which `SECURITY DEFINER` initiated a write + can't prove no unintended
privileged `SECURITY DEFINER` (impl + catalog inspection); `PUBLIC` `EXECUTE`
revoked; `pg_proc.proowner`,`pg_auth_members`,`pg_default_acl`,
`has_function_privilege`,`has_table_privilege`. `onboarding-authorization:
**Architecture decision accepted; implementation and runtime verification
pending.** `**not runtime-verified** (database-design §4.1.2). Platform moderators cannot read date
of birth through RLS. If a moderator needs an age-related fact, a dedicated RPC
should return a boolean, not the date. An incomplete profile has no public
author label and cannot create social content.

```sql
alter table public.account_states enable row level security;

create policy account_states_select on public.account_states
for select to authenticated
using (
  user_id = (select auth.uid())
  or private.is_platform_moderator()
);
```

No client write policy exists. Suspension, banning and reactivation are
service-role or audited RPC operations.

```sql
alter table public.user_preferences enable row level security;

create policy preferences_select_own on public.user_preferences
for select to authenticated
using (user_id = (select auth.uid()));

create policy preferences_insert_own on public.user_preferences
for insert to authenticated
with check (
  user_id = (select auth.uid())
  and private.is_onboarded()
);

create policy preferences_update_own on public.user_preferences
for update to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));
```

Preferences have no client delete policy; they are removed with the account.

```sql
alter table public.user_roles enable row level security;

create policy user_roles_select_own on public.user_roles
for select to authenticated
using (user_id = (select auth.uid()));
```

`user_roles` has no client write policy. Only the service role may grant or
revoke platform authority. This is the primary defence against moderator
privilege escalation.

```sql
alter table public.account_deletion_requests enable row level security;

create policy deletion_requests_select_own
on public.account_deletion_requests
for select to authenticated
using (user_id = (select auth.uid()));
```

Deletion request creation and cancellation are RPCs. There is no direct insert,
update or delete policy. `user_id` deliberately has no foreign key to
`profiles`/`auth.users`: it is an opaque retained reference so the minimal
request row survives account deletion for a provisional compliance window;
no invented retention period; no irreversible purge until approved retention
and external legal-hold procedures exist. The row must not contain username,
email, date of birth, content or other unnecessary personal data.

### 3.2 Blocks and follows

```sql
alter table public.blocks enable row level security;

create policy blocks_select_own on public.blocks
for select to authenticated
using (blocker_id = (select auth.uid()));

create policy blocks_insert_own on public.blocks
for insert to authenticated
with check (
  blocker_id = (select auth.uid())
  and blocked_id <> (select auth.uid())
  and private.is_onboarded()
);

create policy blocks_delete_own on public.blocks
for delete to authenticated
using (blocker_id = (select auth.uid()));
```

The blocked user cannot read the block row. The blocker may manually unblock at any
time (`blocks_delete_own`, preserved). Block rows remain stored during suspension,
banning and other temporary account-state changes; actual account/profile deletion
removes rows via existing FK cascades. Block insertion also triggers follow-edge and
relevant-notification cleanup (migration 0012) — block-action cleanup only, not
account-ban behavior.

Policies on other tables call `private.is_blocked_with_me`, which checks both
directions inside a security definer function. This gives mutual content hiding
without exposing "who blocked whom" through a direct query.

```sql
alter table public.follows enable row level security;

create policy follows_select_participants on public.follows
for select to authenticated
using (
  (follower_id = (select auth.uid()) or following_id = (select auth.uid()))
  and private.is_account_active(follower_id)
  and private.is_account_active(following_id)
  -- 0014/0011: hide relationship rows while either participant is inactive (suspended/banned/deletion_pending/deleted/not active).
  -- Stored follow rows remain; visibility may return when both participants are eligible again.
);

create policy follows_insert_own on public.follows
for insert to authenticated
with check (
  follower_id = (select auth.uid())
  and following_id <> (select auth.uid())
  and private.is_onboarded()
  and private.is_account_active(following_id)
  and not private.is_blocked_with_me(following_id)
  -- Target must also be active and onboarded (same eligibility as follower). The current-user onboarding check and target active check remain consistent with approved helper inventory (`private.is_onboarded()`, `private.is_account_active(target_user uuid)`). The exact mechanism for checking the target's onboarding status is unresolved and is deferred to Migration 0011 helper design and founder approval; do not invent a helper name/signature here.
);

create policy follows_delete_own on public.follows
for delete to authenticated
using (follower_id = (select auth.uid()));
```

Follow lists are private to the two participants in the MVP. Stored follow rows are
not deleted by suspension/ban (account ban does not delete follow edges); participant
list reads hide relationships while either participant is inactive, and public
follower/following counts (0013 aggregate RPC) exclude inactive accounts. If an
account is legitimately reinstated and becomes active/onboarded again, retained
relationships may become visible again when both participants are eligible. Feed-post
visibility remains governed by separate content-visibility/moderation rules (not
inferred from follow-row retention). Public counts are returned by an aggregate RPC,
not direct table access.

### 3.3 Communities

```sql
alter table public.communities enable row level security;

-- APPROVED community visibility (frozen):
-- * public discovery exposes ONLY community name and slug;
-- * there is NO table-level SELECT grant on communities if it would expose
--   private columns; only explicit column-level grant SELECT (name, slug);
-- * detailed description, avatar, cover, visibility, join_policy, rules and
--   member count are restricted to active members and authorized
--   community/platform moderators via private.can_view_community_details;
-- * discovery (name+slug) does NOT grant content access; private.can_view_community
--   is the separate content rule; join validation (private.can_join_community)
--   is independent and definer-backed.

create policy communities_update_admin on public.communities
for update to authenticated
using (
  deleted_at is null
  and private.is_community_admin(id)
)
with check (
  deleted_at is null
  and private.is_community_admin(id)
);
```

Community visibility and discovery column grants (applied in 0015):

```sql
-- Row policy for discovery (only name+slug are granted at column level):
create policy communities_select on public.communities
for select to authenticated
using (
  deleted_at is null
  or private.is_platform_moderator()
  or private.is_community_moderator(id)
);

-- No table-level SELECT grant on communities for authenticated.
grant select (name, slug) on public.communities to authenticated;
```

- Public discovery exposes only `name` + `slug`. `communities.id` is not
  granted; `id` not a discovery mechanism; `id` need not be read to join (see
  `private.can_join_community`). **`community_members.community_id` is
  `SELECT`-granted under `community_members` RLS to authorized member/moderator;
  not discovery; doesn't weaken metadata privacy.** `join_community` accepts
  `p_slug`, resolves UUID internally; no UUID in discovery/errors. **Any RPC
  accepting a community UUID separately enforces authorization +
  metadata-visibility** (`can_view_community`, `can_view_community_details`,
  `can_join_community`, `is_community_admin`, `is_community_moderator`,
  `can_moderate_post`, `can_view_challenge`, uniform errors; non-member can't
  call detail RPC).
- Detailed columns `description`, `avatar_url`, `cover_url`, `visibility`,
  `join_policy` are readable only via `public.get_community_details` after
  `private.can_view_community_details` succeeds; `community_rules` reads and
  `get_community_member_count` use the same detail rule; a uniform
  `community_details_not_available` error is returned otherwise.
- `private.can_view_community` (content) and `private.can_view_community_details`
  (metadata) are separate helpers; `private.can_join_community` is independent
  join validation.
- No table-level `SELECT` grant is applied to `communities`.

Community creation goes through `public.create_community`. The function inserts
the community; a creation trigger inserts the creator's first admin membership in
the same transaction. There is no direct `INSERT` policy. Hard delete and soft
delete are server operations.

Column grants for updates: `name`, `description`, `avatar_url`, `cover_url`,
`visibility`, `join_policy`. `slug`, `created_by` and `deleted_at` are not
client-updatable.

**Anonymous community-visibility interlock (H1).** `visibility` may be updated
by a community admin, but a documented `BEFORE UPDATE OF visibility` trigger
`community_visibility_anonymous_guard` on `communities` (`SECURITY DEFINER`,
`SET search_path=''`, no client execute) rejects changing `visibility`
`public → members_only` when any live anonymous post exists in the community
(`posts.is_anonymous=true AND deleted_at IS NULL AND status <> 'deleted'`),
with `anonymous_community_not_allowed`. Soft-deleted anonymous posts do not
block; moderator-`hidden` and moderator-`removed` anonymous posts are not
publicly visible but are still live and block; `moderate_post`
`removed→published` restoration re-checks `private.community_allows_anonymous`
and cannot create anonymous-in-members-only; deleted-author anonymous posts
(ownership removed by account cascade) remain live and block. The trigger
locks `communities` `FOR UPDATE` (order `communities` -> `posts` ->
`community_members`); anonymous-post creation
(`create_post`/`create_poll_post` + `posts_anonymous_community_guard`) takes
the same community-row lock, so anonymous-post creation and visibility changes
serialize (conceptual order; actual target-first; `FOR KEY_SHARE`;
`READ COMMITTED`; recheck-after-lock; **not proven no-ABBA; not claiming both
cannot commit; required invariant not weakened; runtime**); two concurrent
two-session test scenarios are documented. The public-community-only anonymous-post rule is preserved.
RLS still applies; this trigger is defence in depth on top of policy.

```sql
alter table public.community_members enable row level security;

create policy community_members_select on public.community_members
for select to authenticated
using (
  user_id = (select auth.uid())
  or private.is_community_moderator(community_id)
  or private.is_platform_moderator()
);

-- Joining is RPC-only via public.join_community(p_slug). There is NO client
-- INSERT policy on community_members. public.join_community is SECURITY
-- DEFINER + SET search_path='' + authenticated-only; resolves community UUID
-- internally from p_slug; never exposes community UUID; validates availability,
-- join policy, account state, onboarding, bans; locks communities FOR UPDATE
-- (order communities -> community_members); inserts first membership or
-- reactivates status='left' in place; never reactivates 'banned'; never bypasses
-- moderation; never erases history; uniform community_not_available; concurrent
-- join safe. private.can_join_community is independent boolean validation,
-- called inside join_community; not granted via this policy.
create policy community_members_delete_self on public.community_members
for delete to authenticated
using (user_id = (select auth.uid()));
-- self-leave raw DELETE; community_members row locked before BEFORE trigger;
-- community_member_guard then communities FOR UPDATE; conceptual order not
-- proven; last-admin recheck; ABBA runtime; NOT redefined into new RPC; §2.2.1 db-design.
```

`private.can_join_community(community uuid, requested_status text) -> boolean` is
`SECURITY DEFINER`, owned by the configured owner role, pinned with
`SET search_path = ''`. It reads `communities.join_policy` and `deleted_at` with
definer rights, so joining does not need a direct client `SELECT` on community
metadata or any private column; `id` is not a discovery field and no discovery
grant on `id` is required. It returns no metadata, UUID, join policy or denial
reason; the client gets one uniform `community_not_available` error in every
case; it is not a substitute for API-layer rate limiting or the
duplicate-pending-request check. **Independently of
`private.can_view_community_details`.** It is called inside
`public.join_community(p_slug)`; no RLS policy references it. **Joining is
RPC-only via `join_community(p_slug)`.** `join_community` is `SECURITY DEFINER`,
`SET search_path = ''`, authenticated-only; resolves UUID internally; never
exposes UUID; validates availability/join-policy/account-state/onboarding/bans;
locks `communities` row `FOR UPDATE` (order `communities` ->
`community_members`); inserts first membership or reactivates `status='left'`
in place; never reactivates `status='banned'`; never bypasses moderation; never
erases history; `open`->`active`, `request`->`pending`; concurrent-join safe;
uniform `community_not_available`. No direct client `INSERT` policy on
`community_members`.

There is no client `UPDATE` policy on `community_members`. Role, status, ban,
unban and manager-initiated removal changes go through
`set_community_member_role` and `set_community_member_status`, which enforce the
detailed rules, write `moderation_actions` rows and are not direct table writes.
**`set_community_member_role` + `set_community_member_status` audit atomicity:**
role/status change + `moderation_actions` insert in same transaction; audit
failure rolls back; no partial; immutable; no client audit edit; no reversal;
not erased. `set_community_member_role` active-member target; NOT used for
`left`. **No `repair_retained_left_role` in MVP** (Round 8); `community_member_guard`.
`status='left'` reactivation is not a client UPDATE; it happens inside
`join_community` / audited `set_community_member_status`.

- Only a community admin may change `role`.
- A moderator cannot modify an admin.
- A user cannot change their own role.
- The last active admin cannot be demoted, banned, removed or leave.
- A banned member cannot be reactivated by a moderator; only an admin can; a
  `status='banned'` row cannot be reactivated by `join_community`.
- Manager-initiated removal may retain a `status = 'left'` row for a provisional
  moderation window. Ordinary self-leave deletes immediately.
- **`join_community` conflict (CB2; database-design §4.3.2.1):** conflict target
  `(community_id, user_id)`; `ON CONFLICT … DO UPDATE … WHERE
  community_members.status='left'`; reactivation only from `left`; update only
  `status`, `joined_at`, `updated_at`; never `community_id`/`user_id`/`role`/
  `created_at`/audit; `role` not written; **rejoin restores `role='member'`,
  never previously elevated `moderator`/`admin`; retained-`left` `role='member'`;
  `community_remove` resets `role` to `member`;   `community_member_guard`
  `BEFORE UPDATE` rejects elevated reactivation; **fail-closed
  (`community_not_available`); no automatic normalization; no automatic
  reactivation/unban; `set_community_member_role` NOT used for `left`;
  no `repair_retained_left_role` in MVP; exceptional retained-left repair =
  trusted approved audited maintenance (no client RPC; no new RPC;
  `community_role_change` same-txn + audit-failure rollback + no partial +
  immutable snapshots + no erase/reversal; `role='member'`,`status='left'`;
  no reactivation; remains `left`; subsequent valid `join_community`;
  `community_member_guard` can't reliably identify calling RPC; `service_role`
  + migration-owner + `FORCE ROW LEVEL SECURITY` + `BYPASSRLS` not proven;
  §4.3.2.1);** not trigger-only; `ON CONFLICT DO NOTHING` not used.**
  `active`/`pending` idempotent no-op; `banned` `community_not_available`;
  never reactivated; history/audit/pending reports preserved; last-admin preserved.

Ordinary members leave by deleting their own row, subject to the last-admin
guard. The community creation trigger inserts the first admin with definer
privileges and bypasses the insert policy. A parent-community hard-delete
cascade is allowed by the last-admin trigger only when the parent community no
longer exists; the trigger performs a non-raising existence check rather than
weakening the ordinary path.

```sql
alter table public.community_rules enable row level security;

create policy community_rules_select on public.community_rules
for select to authenticated
using (
  private.is_platform_moderator()
  or private.can_view_community_details(community_id)
);

create policy community_rules_insert_admin on public.community_rules
for insert to authenticated
with check (private.is_community_admin(community_id));

create policy community_rules_update_admin on public.community_rules
for update to authenticated
using (private.is_community_admin(community_id))
with check (private.is_community_admin(community_id));

create policy community_rules_delete_admin on public.community_rules
for delete to authenticated
using (private.is_community_admin(community_id));
```

### 3.4 Posts and anonymous authorship

```sql
alter table public.posts enable row level security;

create policy posts_select on public.posts
for select to authenticated
using (private.can_view_post(id));

create policy posts_update_own on public.posts
for update to authenticated
using (
  private.owns_post(id)
  and not is_anonymous
  and status = 'published'
  and deleted_at is null
  and private.is_account_active((select auth.uid()))
)
with check (
  private.owns_post(id)
  and not is_anonymous
  and status = 'published'
  and deleted_at is null
  and private.is_account_active((select auth.uid()))
);
```

`posts` has no client `INSERT` or `DELETE` policy. Creation goes through
`create_post`/`create_poll_post`. Deletion is a soft-delete RPC. The update
policy allows the named-post author to edit content only and explicitly excludes
anonymous posts; column grants expose only `content`. A trigger sets `edited_at`
and rejects changes to `is_anonymous`, `post_type`, `community_id` and
`author_id`, with the FK-cascade-only exception documented in design §4.4.1.
Anonymous posts are edited or soft-deleted only through
`public.manage_anonymous_post`, which requires an authenticated, active,
onboarded caller, verifies ownership through `private.owns_anonymous_post`,
requires `status = 'published'` and `deleted_at IS NULL`, accepts only the strict
action values `edit_content` or `soft_delete`, and rejects hidden, removed,
deleted or otherwise ineligible posts with the uniform
`post_not_found_or_unauthorized` error. No caller-supplied owner id is accepted
on either path.

`private.can_view_post` implements:

- platform moderators see everything;
- the owner sees their own named or anonymous post through `private.owns_post`,
  without any public author label;
- community moderators see posts in their community;
- otherwise the post must be `published`, not deleted, and the community must be
  visible or joined. A null `author_id` is the anonymous/deleted-author case and
  is not itself a reason to hide the post. When `author_id` is present, that
  account must be active, not deleted and not mutually blocked.

Both private ownership tables have RLS enabled and **no client policy at all**:

```sql
alter table public.post_authors enable row level security;
alter table public.anonymous_post_owners enable row level security;
-- No CREATE POLICY statements for either table.
```

A named post has exactly one `post_authors` row and no `anonymous_post_owners`
row; an anonymous post has exactly one `anonymous_post_owners` row and no
`post_authors` row. `create_post`/`create_poll_post` are the only owners writers:
they derive the actor from verified `auth.uid()`, insert in the same transaction
as the post, and accept an existing row only when it belongs to that actor and
the post type matches; conflicting ownership is rejected without disclosing the
existing owner. There is no fallback trigger and no service-role shortcut.
`post_id`/`author_id` are immutable, deletion is by post/account cascade, and the
deferred `post_ownership_validate()` check is defence in depth against corrupt
combinations. There is deliberately no platform-moderator `SELECT` policy on
either table.
Ownership resolution uses:

```sql
public.moderation_resolve_post_author(p_post_id uuid, p_reason text)
public.moderation_resolve_anonymous_post_author(p_post_id uuid, p_reason text)
```

Each RPC:

1. checks `private.is_platform_moderator()`;
2. requires a non-empty reason;
3. returns the owner id only when the post type matches the table and the row
   exists;
4. returns the uniform `post_author_not_available` error for a missing,
   inaccessible or wrong-type post, without distinguishing the cases;
5. inserts an immutable `moderation_actions` row with action
   `resolve_post_author` in the same transaction, before returning the owner id;
   an audit-insert error is not swallowed — the transaction rolls back and no
   identity is returned.

Community moderators cannot call them successfully because they lack a platform
role. They can remove either post type in their community without learning the
owner.

The client-visible ownership paths are therefore `create_post`/`create_poll_post`
(recording), `soft_delete_post` for named posts, `manage_anonymous_post` for
anonymous posts, and the two platform-only audited resolution RPCs. The
authoritative inventory is in database design §7.2.

The public feed view is:

```sql
create view public.posts_feed
with (security_invoker = true)
as
select
  p.id,
  p.community_id,
  p.author_id,
  p.is_anonymous,
  p.post_type,
  p.content,
  p.status,
  p.published_at,
  p.edited_at,
  p.created_at,
  pr.username,
  pr.display_name,
  pr.avatar_url
from public.posts p
left join public.profiles pr
  on pr.id = p.author_id
 and pr.deleted_at is null
where p.status = 'published'
  and p.deleted_at is null;
```

`author_id` is null for anonymous posts, so the join produces no author fields.
The view references neither `post_authors` nor `anonymous_post_owners` and
exposes no ownership identifier. It keeps `security_invoker = true`, so RLS on
`posts` and `profiles` still applies to the caller; a row hidden by base-table
RLS is not returned through the view. The explicit `GRANT SELECT ON
public.posts_feed TO authenticated` is applied in migration 0016 only. There is
no `anon` grant and no ownership field to leak.

### 3.5 Comments and reactions

```sql
alter table public.comments enable row level security;

create policy comments_select on public.comments
for select to authenticated
using (private.can_view_comment(id));

create policy comments_insert_own on public.comments
for insert to authenticated
with check (
  author_id = (select auth.uid())
  and status = 'published'
  and private.is_onboarded()
  and private.is_account_active((select auth.uid()))
  and private.can_view_post(post_id)
  and exists (
    select 1
    from public.posts p
    where p.id = post_id
      and p.status = 'published'
      and p.deleted_at is null
  )
  and (
    parent_comment_id is null
    or private.can_view_comment(parent_comment_id)
  )
);

create policy comments_update_own on public.comments
for update to authenticated
using (
  author_id = (select auth.uid())
  and status = 'published'
  and private.is_account_active((select auth.uid()))
)
with check (
  author_id = (select auth.uid())
  and status = 'published'
  and private.is_account_active((select auth.uid()))
);
```

`comments` has no client delete policy. Author deletion is
`soft_delete_comment`, which tombstones the row and hides the reply subtree by
requiring every ancestor to remain `published`. The update policy exposes only
the `content` column. A soft-deleted comment and its reply subtree stay hidden
until any approved purge; reactions remain hidden rows and notifications that
reference the comment are deleted in the same transaction. Provisional
retention; no irreversible purge until approved retention and external
legal-hold procedures exist. Moderator hide/remove
is an RPC that writes a moderation action with the same tombstone effect.
`can_view_comment` also treats a null author as the deleted-account case rather
than as a reason to hide an otherwise visible comment.

```sql
alter table public.reactions enable row level security;

create policy reactions_select_own on public.reactions
for select to authenticated
using (user_id = (select auth.uid()));

create policy reactions_insert_own on public.reactions
for insert to authenticated
with check (
  user_id = (select auth.uid())
  and private.is_onboarded()
  and private.is_account_active((select auth.uid()))
  and (
    (post_id is not null and private.can_view_post(post_id))
    or (comment_id is not null and private.can_view_comment(comment_id))
  )
);

create policy reactions_update_own on public.reactions
for update to authenticated
using (user_id = (select auth.uid()))
with check (
  user_id = (select auth.uid())
  and (
    (post_id is not null and private.can_view_post(post_id))
    or (comment_id is not null and private.can_view_comment(comment_id))
  )
);

create policy reactions_delete_own on public.reactions
for delete to authenticated
using (user_id = (select auth.uid()));
```

Individual reactions are private to the reacting user. Counts are returned by
`public.get_post_reaction_counts` and `public.get_comment_reaction_counts`,
which do not expose user ids.

### 3.6 Polls and votes

```sql
alter table public.polls enable row level security;

create policy polls_select on public.polls
for select to authenticated
using (private.can_view_poll(id));

alter table public.poll_options enable row level security;

create policy poll_options_select on public.poll_options
for select to authenticated
using (private.can_view_poll(poll_id));
```

`polls` and `poll_options` have no client write policy. Creation is atomic
through `create_poll_post`. Question/option edits go through `edit_poll`, and
early closure goes through `close_poll`.

```sql
alter table public.poll_votes enable row level security;

create policy poll_votes_select_own on public.poll_votes
for select to authenticated
using (user_id = (select auth.uid()));
```

There are deliberately no `INSERT`, `UPDATE` or `DELETE` policies on
`poll_votes`, and no corresponding client table grants. Direct client writes are
denied even when the row owner is the caller. No approved `service_role` path
performs direct UPDATE or DELETE on `poll_votes`; account, post and option
deletions act only through foreign-key cascades. Any future administrative vote
correction must be a poll-locking, audited RPC. Voting, changing and withdrawing
go through security-definer RPCs:

| RPC | Authorization | Grant |
| --- | --- | --- |
| `create_poll_post(...)` | Onboarded active account; community membership when scoped; 2-10 unique options; atomic post/poll/options creation. | `authenticated` |
| `edit_poll(p_poll_id, p_question, p_options)` | Poll post owner; poll open; `first_vote_at IS NULL`; poll row locked; 2-10 unique labels. | `authenticated` |
| `close_poll(p_poll_id)` | Poll post owner or `private.can_moderate_post(post_id)`; poll row locked; idempotent close; no reopen; moderator closure writes an audited `close_poll` action. | `authenticated` |
| `cast_poll_vote(p_poll_id, p_option_id)` | Onboarded active account; visible post; poll open; option belongs to poll; no existing vote; poll row locked; sets `first_vote_at` with a plain INSERT. | `authenticated` |
| `change_poll_vote(p_poll_id, p_option_id)` | Same checks as cast; requires existing vote; poll row locked; updates only `option_id`; missing vote returns `vote_not_found`. | `authenticated` |
| `withdraw_poll_vote(p_poll_id)` | Same checks as cast; poll open; deletes own vote; idempotent if no vote. | `authenticated` |
| `get_poll_results(p_poll_id)` | `private.can_view_poll(p_poll_id)`; respects `results_visibility` using the effective-close rule; aggregate counts only. | `authenticated` |

Every poll vote or option-edit RPC:

1. derives the actor from `auth.uid()` and accepts no voter or actor id
   parameter;
2. locks the `polls` row with `SELECT ... FOR UPDATE` before checking closure,
   visibility or existing votes;
3. re-checks `closed_at IS NULL AND clock_timestamp() < closes_at` after the
   lock;
4. uses lock order `polls` -> `poll_options` -> `poll_votes`.

`close_poll` uses the same poll row lock but does not require the poll to be open.
`cast_poll_vote` also relies on the `(poll_id, user_id)` primary key as the final
duplicate-vote guard and maps a unique violation to `already_voted`.

`edit_poll` and `cast_poll_vote` therefore serialize on the poll row. If the edit
commits first, the vote sees the new options; if the vote commits first, it sets
`first_vote_at` and the edit is rejected. `close_poll` uses the same lock, so a
waiting vote re-checks closure and fails. `poll_lock_after_vote()` takes the same
poll lock and re-checks `first_vote_at` as defence in depth.

`poll_vote_mark_first()` is a `BEFORE INSERT` trigger on `poll_votes`; it calls
`private.lock_poll_for_update(NEW.poll_id)` before setting the marker, so a
direct insert path takes the poll lock before the vote lock.
`poll_first_vote_immutable()` rejects clearing or changing a non-null marker.
`poll_lock_after_vote()` is column-specific on `polls.question` and option
changes, does not fire for `closed_at` updates, and permits option deletion by a
parent poll cascade only when the parent poll is already absent. It uses a
non-raising parent lookup; if the parent exists with `first_vote_at` set, it
raises `option_locked_after_first_vote`. `poll_options.poll_id` is immutable;
options are replaced rather than moved between polls.

`first_vote_at` is write-once. Withdrawing the first vote does not clear it, so
the question/options remain locked permanently. Votes are readable only by the
voter. Results are aggregate and never expose voter ids. After closure, all three
vote RPCs reject writes; withdrawal does not become an exception to the
immutable-after-close rule.

Poll RPC errors are stable and deliberately do not turn the API into an existence
oracle: `poll_not_found_or_visible` for a missing or inaccessible poll,
`poll_closed` for a closed poll, `already_voted`, `vote_not_found`,
`invalid_option` for an option that does not belong to the poll, `not_poll_owner`
and `not_poll_moderator`. An option error does not distinguish "does not exist"
from "belongs to another poll".

The single effective-close rule is `closed_at IS NOT NULL OR
clock_timestamp() >= closes_at`. `get_poll_results` uses it for `after_close`;
**`after_close` is defined as early closure (`closed_at` set) or deadline reached
(`clock_timestamp() >= closes_at`)**. `results_visibility` retains exactly
`after_vote`, `after_close`, `always`. When results are visible after a vote,
`after_vote` requires the caller's own vote and returns aggregates only.
`always` returns aggregates only when the poll itself is visible. No results
path returns voter ids.

### 3.7 Challenges

```sql
alter table public.challenges enable row level security;

create policy challenges_select on public.challenges
for select to authenticated
using (private.can_view_challenge(id));

alter table public.challenge_participations enable row level security;

create policy challenge_participations_select
on public.challenge_participations
for select to authenticated
using (
  user_id = (select auth.uid())
  or private.can_manage_challenge(challenge_id)
  or private.is_platform_moderator()
);
```

Challenge creation, publishing, cancellation, joining, submission, withdrawal
and reactivation are RPCs. There are no direct insert, update or delete policies.
This keeps date and membership rules, the unique participation constraint and
moderator disqualification inside validated functions. `publish_challenge`,
`cancel_challenge`, `join_challenge`, `submit_challenge`, `withdraw_challenge`,
`reactivate_challenge_participation` and `moderate_challenge_participation` lock
the `challenges` row with `SELECT ... FOR UPDATE` before checking state or
participation, in lock order `challenges` -> `challenge_participations`. Every
join/submit/withdraw/reactivate path re-reads `clock_timestamp()` **after**
acquiring the lock and rejects the operation at or after `ends_at`, so a
transaction that waited past the deadline cannot commit. This prevents a join or
submission from committing against a challenge that another transaction just
cancelled. Withdrawal sets `withdrawn` on the existing row and reactivation sets
`joined` on that same row; neither creates a duplicate and participation history
is preserved. A `disqualified` row can be restored only by
`moderate_challenge_participation` with an audit row, and rejoin never bypasses a
ban or moderation restriction.

### 3.8 Notifications

```sql
alter table public.notifications enable row level security;

create policy notifications_select_own on public.notifications
for select to authenticated
using (
  recipient_id = (select auth.uid())
  and (
    actor_id is null
    or not private.is_blocked_with_me(actor_id)
  )
);

create policy notifications_update_read on public.notifications
for update to authenticated
using (recipient_id = (select auth.uid()))
with check (recipient_id = (select auth.uid()));

create policy notifications_delete_own on public.notifications
for delete to authenticated
using (recipient_id = (select auth.uid()));
```

Only `read_at` is granted for update. There is no client insert policy.
Notifications are created by security-definer triggers after reactions,
comments and follows, or by server processes for moderation and system events.
This prevents forged or spam notifications.

### 3.9 Reports and moderation records

```sql
alter table public.reports enable row level security;

create policy reports_select on public.reports
for select to authenticated
using (
  reporter_id = (select auth.uid())
  or private.is_platform_moderator()
);
```

Reports have no direct insert, update or delete policy. `create_report` validates
the target through `private.can_view_post`, `private.can_view_comment` or
`private.can_view_profile` for user targets, derives the community scope and
prevents duplicate active reports. A missing, hidden, private or inaccessible
target returns one uniform `target_not_available` error. Moderator updates go
through RPCs. A `(resolved_at)` index where `resolved_at IS NOT NULL` is
preserved for retention review; it implies no unapproved purge deadline;
provisional retention; no irreversible purge until approved retention and
external legal-hold procedures exist.
Community moderators do not receive a direct `SELECT` policy because the report
row contains reporter identity. They call:

```sql
public.list_community_reports(p_community_id uuid, ...)
```

which checks community moderator authority and returns a redacted result without
`reporter_id` and without the free-text `details` field. Platform moderators may
read `details`; it is never a substitute for identity verification and is not
automatically scrubbed of personal data. `resolve_report` does not return the
reporter identity or `details` to a community caller.

```sql
alter table public.moderation_actions enable row level security;

create policy moderation_actions_select_platform
on public.moderation_actions
for select to authenticated
using (private.is_platform_moderator());
```

`moderation_actions` has no client insert, update or delete policy. It is
append-only. Community moderators receive their own community actions through a
redacted RPC. Platform actions and anonymous-author access are recorded here.
Community-scoped actions require immutable `community_id_snapshot` and
`community_name_snapshot`; the RPC copies them from the live community and a
client cannot supply them. The community name snapshot is maximum 80
characters. The only permitted UPDATEs are the FK-driven non-null-to-null
transitions of `community_id`, `actor_id`, `report_id` and `reverses_action_id`.
Each requires OLD non-null, NEW null, the referenced row absent and every other
column unchanged, including both community snapshots. All other UPDATEs and all
direct DELETEs are rejected.

### 3.10 Disabled future media

`post_media` is a future-only schema sketch and is **not created in the MVP**;
no media storage infrastructure, storage bucket, upload flow or Realtime is
enabled. No policies and no table grants are given to `authenticated` or `anon`
in the MVP. When media is later enabled, a separate security review must define
upload validation, storage bucket policies, signed URLs and SELECT policies tied
to `private.can_view_post`.

## 4. Cross-user isolation

### 4.1 Identity isolation

- Public profile fields are in `profiles`.
- Date of birth and onboarding state are in `profile_private`, readable only by
  the owner.
- Account state is in `account_states`, readable by the owner and platform
  moderators, writable only by trusted operations.
- Platform roles are in `user_roles`, readable only by the owner and writable
  only by the service role.

A user cannot read another user's private profile, account state or roles. A
compromised client cannot escalate itself by writing a role because no write
path exists.

### 4.2 Anonymous post isolation

- Ordinary users see `posts.author_id = null` for anonymous posts.
- Neither `post_authors` nor `anonymous_post_owners` has any client read policy.
  The anonymous owner manages their post through `manage_anonymous_post`, which
  returns no owner id.
- Platform moderators must use the appropriate audited RPC for named or anonymous
  ownership resolution.
- Community moderators cannot resolve either ownership type.
- `posts_feed`, profile queries, search, community endpoints and aggregate RPCs
  never join either ownership table.
- Notification payloads and error messages never expose an anonymous owner;
  errors do not distinguish missing from unauthorized posts. Realtime is
  disabled and untested in the MVP, so it is not claimed to protect anything;
  if later approved, events and publications must be verified against these
  rules before enablement.
- Anonymous posts are excluded from following feeds to prevent inference.
- Blocking does not hide anonymous posts, because disappearance would reveal
  authorship. This is a deliberate residual risk.

### 4.3 Report isolation

- A reporter can read only their own reports.
- A reported user cannot read the report against them.
- Community moderators receive a redacted queue without reporter identity or
  free-text `details`; `resolve_report` does not return either to them.
- Platform moderators can read all reports, including `details`. Free text is not
  an identity-verification channel and is not promised to be automatically
  scrubbed.
- Reports and moderation actions cannot be edited or deleted by clients.

### 4.4 Block isolation

- Only the blocker can read the block row.
- Policies on profiles, posts and comments call a security-definer helper that
  checks both directions.
- Block insertion removes follows and notifications between the accounts.
- Blocking does not delete community memberships; co-membership content from
  the blocker is hidden by content policies.

### 4.5 Notification isolation

- Notifications are readable, updatable and deletable only by the recipient.
- The actor cannot read the recipient's notification.
- Notifications from a blocked actor are hidden.
- No client can insert a notification.

### 4.6 Moderation isolation

- Platform authority is stored only in `user_roles`.
- Community authority is stored only in `community_members.role`.
- A community admin cannot grant platform authority.
- A community moderator cannot change community roles.
- Direct manager `UPDATE`/`DELETE` on `community_members` is denied; role and
  status changes use audited RPCs, and self-leave is a direct self-delete.
- The last active admin cannot be removed, except by a parent-community
  hard-delete cascade after the community row is already gone.
- Moderation actions are append-only and audited.
- Both ownership-resolution RPCs require a reason and write an immutable
  `resolve_post_author` action; failures write no audit row and use one uniform
  error.
- Community moderators cannot read platform moderation notes, named-post vault
  ownership or anonymous ownership.

### 4.7 Service-role isolation

- The service-role (secret) key exists only in server-side environment variables.
- It must never be bundled into the Expo application, committed to Git, logged or
  returned by an API.
- The mobile client uses the **publishable key** (formerly "anon key"; CLI prints
  `Publishable`) for authentication endpoints and the user JWT for database
  requests; the publishable key is intended for client use and grants no table
  access; **secret/`service_role` credentials remain server-side**. "Anonymous
  posts" do not mean Supabase anonymous authentication (`auth.enable_anonymous_
  sign_ins=false`).
- Edge Functions that use the service role must validate the caller's JWT and
  authority before acting.
- Key rotation and secret scanning are required operational controls.

### 4.8 IDOR and enumeration control

`private.can_view_profile(target_user uuid)` is the single boolean visibility
decision for profile lookups and every RPC that accepts a user-supplied id. It
returns true only for the owner, a platform moderator, or an active, undeleted,
non-mutually-blocked profile, and returns no profile data, owner id or denial
reason. Post and comment lookups use `private.can_view_post` and
`private.can_view_comment` with the same boolean-only pattern.

Uniform error behavior is mandatory for `get_follow_counts`, `create_report`,
post/comment lookups and all other RPCs accepting a user-supplied id:

- Hidden, private, inaccessible and nonexistent targets produce the same error
  text, SQLSTATE and response shape for a given RPC family:
  `profile_not_available`, `target_not_available`,
  `post_not_found_or_unauthorized`, `poll_not_found_or_visible` or the
  challenge/report taxonomy.
- Aggregate counts are returned only for visible targets. An RPC never confirms
  existence indirectly by returning a different count, timestamp or error.
- Direct table reads are filtered by the same RLS helpers, so an RPC cannot be
  used as an existence oracle for a row RLS would hide.
- Rate limiting remains a separate API-layer control; uniform errors do not
  replace it.

Cross-user tests must include A querying B, a suspended B, a soft-deleted B, a
blocked pair and a random nonexistent UUID, all compared for identical responses.

## 5. Grant strategy

RLS is not sufficient if table privileges are too broad. The migration set must
revoke Supabase defaults and grant narrowly. Choose the object-owner role
explicitly. Local Migration 0001 uses `postgres` (not a superuser) as owner and
sole LOOPLY object creator; production ownership remains separate and unapproved.
The read-only local PostgreSQL 17.12 §2.2.8 preflight was completed; no privilege
changes were applied and no migration was executed. No alternative migration-owner role is selected.

Repeat both revoke scopes for every confirmed LOOPLY object-creator role. Do not
blanket-alter Supabase-managed roles or schemas.

Before any schema-wide existing-object revoke on `public` or `private`, verify
that the target schema is empty or contains only approved LOOPLY objects. If this
cannot be established, scope revokes to confirmed LOOPLY-owned objects instead.
Do not imply that production satisfies this precondition. The local preflight
recorded no LOOPLY tables in `public`, which is not a production guarantee.
`private` is created by 0001 and is expected to be empty at this point.

Runtime roles (`PUBLIC`, `anon`, `authenticated`, `service_role`) must have no
`CREATE` on `public` or `private`. Do not assume `service_role` has or lacks
`CREATE` in every environment: the local preflight recorded role attributes/default
ACL facts, but production schema `CREATE` remains an assumption until verified.
0001 revokes schema `CREATE` from these roles on both schemas, and verification
must check `service_role` on both schemas.

```sql
-- Run before creating policies or exposing tables.
-- Existing-object revokes. Precondition: target schema is empty or contains only
-- approved LOOPLY objects; otherwise revoke only confirmed LOOPLY-owned objects.
revoke all on all tables in schema public from PUBLIC, anon, authenticated, service_role;
revoke all on all sequences in schema public from PUBLIC, anon, authenticated, service_role;
revoke all on all functions in schema public from PUBLIC, anon, authenticated, service_role;
revoke all on all tables in schema private from PUBLIC, anon, authenticated, service_role;
revoke all on all sequences in schema private from PUBLIC, anon, authenticated, service_role;
revoke all on all functions in schema private from PUBLIC, anon, authenticated, service_role;
revoke create on schema public from PUBLIC, anon, authenticated, service_role;
revoke create on schema private from PUBLIC, anon, authenticated, service_role;
revoke usage on schema private from PUBLIC, anon, authenticated, service_role;
-- The configured owner role retains CREATE/USAGE on schemas it owns.
-- Corrective migration (20261210000100_public_schema_usage_correction.sql):
-- revoke usage on schema public from PUBLIC, anon; grant usage to authenticated, service_role;
-- revoke create on schema public from PUBLIC, anon, authenticated, service_role. Migration 0001 unchanged.
-- Verified applied on local looply-mig0001-test only (read-only inspection, transaction_read_only=on).

-- Future-object defaults: global revokes for the local creator (separate statements).
alter default privileges for role postgres
  revoke all on tables from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres
  revoke all on sequences from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres
  revoke all on functions from PUBLIC, anon, authenticated, service_role;

-- Future-object defaults: per-schema revokes for the local creator (separate statements).
-- Both global and IN SCHEMA public revokes are required because per-schema defaults are additive.
alter default privileges for role postgres in schema public
  revoke all on tables from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke all on sequences from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke all on functions from PUBLIC, anon, authenticated, service_role;
```

`PUBLIC` is a pseudo-role that includes all roles. The first block affects
existing objects; `ALTER DEFAULT PRIVILEGES` affects future objects created by
that role. Global default-privilege revokes and separate `IN SCHEMA public`
per-schema default-privilege revokes are both required because per-schema
defaults are additive. A global revoke does not remove existing per-schema grants;
a per-schema revoke cannot cancel a global grant. Do not omit `IN SCHEMA public`.
A role that is not configured keeps its defaults.

Audit `pg_proc.proowner` and `pg_class.relowner`, and remove `CREATE` from
runtime roles, including `service_role`.

Then:

- **Four-level trust model:** untrusted Android client; authenticated app user;
  trusted server-side `service_role`; trusted migration/object owner / database
  admin. Client-facing vs trusted-infra separate. **Not assuming Supabase
  defaults; inspect actual `GRANT`s, `pg_default_acl`, `pg_proc.proowner`,
  `pg_class.relowner`, `pg_auth_members`, `has_*_privilege`. `BYPASSRLS` not
  table `GRANT`.**
- `anon` receives no table, sequence or function privileges.
- `authenticated` receives `SELECT` only on tables where a SELECT policy exists.
- `INSERT`, `UPDATE` and `DELETE` are granted only on the simple self-owned
  tables listed in the matrix.
- `post_authors` and `anonymous_post_owners` receive no client table grants of
  any kind; all access is through `private` helpers and approved RPCs.
- `polls`, `poll_options` and `poll_votes` receive no client write grants.
  `poll_votes` is SELECT-own only; writes are limited to the poll RPCs.
- Column-level `UPDATE` grants prevent a user from changing status, ownership,
  roles, timestamps or soft-delete markers even if a row-level policy allows the
  row.
- Public RPCs are granted to `authenticated` only, after explicit
  `REVOKE ALL ON FUNCTION ... FROM PUBLIC, anon, authenticated, service_role` for
  each signature. The authoritative list is in the database design, §7.2, and the
  function privilege matrix is in §7.5.
- Internal helper functions in `private` are granted only where a policy
  requires them. `private.lock_poll_for_update` and all trigger functions have
  no client execute grant.
- Trigger firing does not check the client's `EXECUTE` privilege. `EXECUTE` is
  needed by the object-owner role when creating the trigger; revoking client
  execute does not disable the trigger.
- Migration 0001 grants no `USAGE` on `private` to `authenticated`, `anon`,
  `PUBLIC` or `service_role`. A later reviewed migration, after the 0011 helper
  inventory and security review and before any 0014 policy that calls a private
  helper, may grant `USAGE ON SCHEMA private TO authenticated` only if required.
  It may then grant `EXECUTE` only on individually reviewed helper signatures; no
  role gets `CREATE`. `private` is never added to the PostgREST exposed schema
  list. `authenticated` needs `USAGE` (not `CREATE`) on `public` for RPCs and
  views; verify it with `has_schema_privilege` rather than assuming a Supabase
  default.
- `SELECT` on `public.posts_feed` is granted to `authenticated` in migration
  0016 only. There is no `anon` grant, the view keeps `security_invoker = true`,
  it has no ownership field, and base-table RLS still applies.
- `service_role` is server-only. Grant a function to `service_role` explicitly
  if a server job needs it; never restore a `PUBLIC` grant.
- No client role receives `TRUNCATE`, `REFERENCES`, `TRIGGER`, `BYPASSRLS`,
  table ownership, schema ownership or `SET ROLE`.

Recommended column grants:

| Table | Client SELECT columns | Client UPDATE columns |
| --- | --- | --- |
| `profiles` | all public columns | `display_name`, `bio`, `avatar_url`, `cover_url` |
| `profile_private` | own row, all columns | none |
| `account_states` | own row: `status`, `suspended_until`, timestamps | none |
| `user_preferences` | all own columns | all preference columns except `user_id`, timestamps |
| `user_roles` | own `role`, `granted_at` | none |
| `account_deletion_requests` | own request columns | none |
| `blocks` | `blocker_id`, `blocked_id`, `created_at` | none |
| `follows` | `follower_id`, `following_id`, `created_at` | none |
| `communities` | **SELECT `name`, `slug` only** (no table-level SELECT; `id` not granted for discovery; no private-column exposure); detailed columns via `get_community_details` gated by `can_view_community_details` | `name`, `description`, `avatar_url`, `cover_url`, `visibility`, `join_policy` |
| `community_members` | `community_id`, `user_id`, `role`, `status`, `joined_at` | none; role/status changes are audited RPCs |
| `community_rules` | all columns | `position`, `title`, `body` |
| `posts` | all columns except none public | `content` |
| `post_authors` | none (no client policy) | none |
| `anonymous_post_owners` | none (no client policy) | none |
| `post_media` | none in MVP (not created) | none |
| `comments` | all columns | `content` |
| `reactions` | own rows | `kind` |
| `polls` | all columns | none |
| `poll_options` | all columns | none |
| `poll_votes` | own rows | none (RPC) |
| `challenges` | all public columns | none (RPC) |
| `challenge_participations` | visible rows | none (RPC) |
| `notifications` | all own columns | `read_at` |
| `reports` | own report columns | none |
| `moderation_actions` | platform moderator rows | none |

## 6. RLS verification plan

These tests are planned, not executed. They must run against a local Supabase
instance with real JWT claims for at least two ordinary users, a community
moderator, a community admin, a platform moderator and an anon client.

### 6.1 Identity and private data

- `anon` cannot select any table.
- User A cannot select User B's `profile_private`.
- User A cannot update User B's `profiles` row.
- User A cannot set their own `account_states.status` to `active` after a
  suspension.
- User A cannot insert a row into `user_roles`.
- User A cannot update `profiles.deleted_at` or `profiles.username`.
- A new auth user has null `username` and null `display_name`; it is not
  discoverable by other users, does not appear as a public author label and
  cannot create content, reactions, follows, memberships, votes, challenges or
  reports until onboarding completes.
- `complete_onboarding` sets a unique username in one transaction; a second
  attempt cannot claim the same username.
- A failed `complete_onboarding` leaves the profile incomplete and does not
  partially write private data.

### 6.2 Anonymous posts

- A post created with `is_anonymous = true` has `author_id = null` in
  `posts_feed`, no `post_authors` row and exactly one
  `anonymous_post_owners` row.
- User B cannot select User A's `post_authors` row or `anonymous_post_owners`
  row.
- User B cannot discover the owner through `posts_feed`, profile queries,
  comments, notifications, search/community endpoints, aggregate RPCs or error
  messages.
- User A can see their own anonymous post through `private.owns_post` without an
  author label and can edit or soft-delete it only through
  `manage_anonymous_post`.
- A community moderator cannot resolve named or anonymous ownership.
- A platform moderator can resolve a named author through
  `moderation_resolve_post_author` and an anonymous owner through
  `moderation_resolve_anonymous_post_author`; each requires a reason and writes an
  immutable `resolve_post_author` action on success only.
- An anonymous post does not appear in a follower's following feed.
- Deleting User A's account removes both named vault rows and anonymous-owner
  rows, leaves retained content without an ownership link, and makes later
  resolution return the uniform error.
- An ordinary account-deleted post or comment with a null author remains visible
  under `can_view_post`/`can_view_comment` when the post, community and ancestor
  chain are otherwise visible; the null author is not treated as a block target.
- A soft-deleted post is hidden from non-owners and moderators' ordinary feed
  paths; its comments, reactions, poll votes and notifications are unreachable.
- A soft-deleted comment and its entire reply subtree are hidden because an
  ancestor is no longer `published`.
- `soft_delete_post` and `soft_delete_comment` are idempotent and cannot be used
  by a non-author.
- Anonymous posts are edited and soft-deleted only through
  `manage_anonymous_post`; a non-owner or a caller supplying an owner id gets the
  same uniform error. Moderator removal remains a separate audited
  `moderate_post` action.
- Direct SELECT/INSERT/UPDATE/DELETE on both ownership tables is denied for
  `authenticated`; corrupt ownership combinations are rejected by
  `post_ownership_validate()`.

### 6.3 Blocks

- After A blocks B, A and B cannot see each other's non-anonymous profiles,
  posts or comments.
- A cannot follow B and B cannot follow A.
- A and B cannot create notifications for each other.
- B cannot read A's block row.
- A (blocker) may manually unblock B at any time; block rows remain during
  suspension/ban/temporary state changes and are removed on actual account deletion
  by FK cascade.
- Existing follow rows remain stored on suspension/ban; ban does not delete follow
  edges. Follow-list reads and public follower/following counts hide inactive-account
  relationships; retained relationships may reappear when both participants are
  eligible again.
- Anonymous posts remain visible; this is asserted and documented as an accepted
  behaviour, not a bug.

### 6.4 Communities

- No direct client `INSERT` on `community_members` exists; a non-member cannot
  insert an active membership into a `request` community or any community, and
  cannot insert any membership row at all. Joining is RPC-only via
  `join_community(p_slug)`; the unsupported direct self-service INSERT path is
  removed; no community UUID is exposed through discovery or errors.
- A user cannot insert a membership with role `admin`. Only the
  community-creation trigger inserts a first `admin`, with definer rights.
- An ordinary member cannot update their own role.
- A community moderator cannot promote themselves to admin.
- The last active admin cannot leave, be demoted or be removed.
- A community moderator cannot read another community's member list.
- A community admin can read their own community member list.
- A community admin cannot grant a platform role.
- Community visibility is approved: public discovery exposes only `name` +
  `slug`; no table-level `SELECT` on `communities`; explicit column-level
  `SELECT (name, slug)`; detailed metadata, rules and member count require
  `private.can_view_community_details`; `private.can_view_community` is the
  separate content rule; `private.can_join_community` is independent.
- A community moderator cannot directly `UPDATE` or `DELETE` another member's
  `community_members` row; the audited RPC is the only manager path.
- A direct parent-community hard-delete cascade removes the last admin's
  membership only after the community row is gone; an ordinary last-admin leave
  is still rejected.
- A manager-recorded `left` row is distinguishable from self-leave and has
  provisional retention; `join_community` reactivates it; no irreversible purge
  until approved retention and external legal-hold procedures exist.

### 6.5 Reports and moderation

- A reporter can read their own report and no one else's.
- The reported user cannot read the report.
- A community moderator receives a redacted queue without reporter identity or
  free-text `details`.
- A community moderator cannot read platform moderation notes.
- A community-scoped action has non-null immutable community id/name snapshots;
  after the community is hard-deleted, `community_id` becomes null and the
  snapshots remain readable to platform moderators.
- A platform moderator can read all reports and actions.
- No client can insert, update or delete a moderation action.
- A reversal creates a new action and does not modify the original.

### 6.6 Notifications

- Only the recipient can select, update or delete a notification.
- The actor cannot read the recipient's notification.
- A client cannot insert a notification directly.
- A notification for an anonymous post does not contain the anonymous author id
  in any field readable by a third party.

### 6.7 Polls and challenges

- Direct `INSERT`, `UPDATE` and `DELETE` on `poll_votes` are denied for
  `authenticated`, including when `user_id = auth.uid()`.
- `cast_poll_vote` creates exactly one vote and returns no voter identity.
- A second `cast_poll_vote` by the same user is rejected with `already_voted`.
- `change_poll_vote` updates the caller's existing vote; it never inserts a
  missing vote.
- `withdraw_poll_vote` deletes the caller's vote; a second withdrawal while open
  is an idempotent no-op.
- A vote for an option belonging to another poll is rejected.
- A vote after `closes_at` is rejected, including when the transaction started
  before the deadline but waited on the poll lock past it.
- `change_poll_vote` and `withdraw_poll_vote` are rejected after closure.
- `edit_poll` succeeds before the first vote and is rejected after the first
  vote, after closure, or for a non-owner.
- Withdrawing the first vote does not clear `first_vote_at`; a subsequent
  `edit_poll` is still rejected.
- The first-vote marker is set by a `BEFORE INSERT` trigger that takes the poll
  lock; a direct service-role insert cannot bypass it.
- A non-null `first_vote_at` cannot be cleared or changed, including by
  `service_role`.
- `close_poll` still succeeds after the first vote;
  `poll_lock_after_vote()` does not fire for `closed_at` updates.
- Deleting a voted poll still succeeds through the parent cascade, while a direct
  option delete after the first vote is rejected. The option-DELETE trigger must
  not raise merely because the parent is already gone.
- A direct attempt to reassign `poll_options.poll_id` is rejected.
- A duplicate `(poll_id, user_id)` insert under an `ON CONFLICT DO NOTHING`
  path does not set `first_vote_at`; the trigger checks for the existing vote
  before marking the poll.
- A concurrent `cast_poll_vote` and `edit_poll` serialize: either the vote sees
  the edited options or the edit sees `first_vote_at` and fails. This requires a
  two-session test; a single pgTAP transaction cannot prove the race.
- A concurrent `cast_poll_vote` and `close_poll` serialize: the waiting vote
  re-checks closure and fails after close commits.
- `get_poll_results` returns aggregates only and never returns voter ids.
- `get_poll_results` applies the single effective-close rule for `after_close`;
  `after_vote` requires the caller's own vote; a missing/inaccessible poll
  returns `poll_not_found_or_visible`.
- `service_role` has no direct UPDATE/DELETE path for `poll_votes`; account, post
  and option deletion affect votes only through FK cascades.
- A second participation in the same challenge is rejected by the unique
  constraint.
- A user cannot join a community challenge without active membership.
- A user cannot submit after `ends_at`.
- A concurrent `join_challenge` and `cancel_challenge` serialize on the
  `challenges` row: the join either commits before cancellation or fails after.

### 6.8 RPC and grant checks

- Every public RPC rejects an unauthenticated caller.
- Every public RPC derives the actor from `auth.uid()` and ignores any
  client-supplied actor id.
- A community admin cannot grant a platform role through
  `set_community_member_role` or a direct `user_roles` write.
- A community moderator cannot obtain reporter identity through
  `list_community_reports` or `resolve_report`.
- `has_function_privilege('anon', '<rpc signature>', 'EXECUTE')` is false for
  every public and private function.
- `has_function_privilege('authenticated', '<rpc signature>', 'EXECUTE')` is
  true only for the public RPCs listed in the database design, §7.2, and the
  specific `private` helpers that RLS policies require.
- `authenticated` has no execute privilege on `private.lock_poll_for_update`,
  trigger functions or other internal helpers.
- A trigger still fires after client execute is revoked from its function. Test
  with a direct service-role write that the trigger is expected to reject.
- A disposable function created by each configured owner role has no `EXECUTE`
  grant to `PUBLIC`, `anon`, `authenticated` or `service_role`; inspect both
  global and `postgres|public` `pg_default_acl` entries for every owner role.
- Every table/function owner is in the configured owner-role list or has no
  `CREATE` privilege.
- No `GRANT EXECUTE ... TO PUBLIC` or `TO anon` remains.
- The schema ACL inspection shows no `CREATE` for `PUBLIC` on `public` or
  `private`; `has_schema_privilege` is false for `anon`, `authenticated` and
  `service_role` on both schemas, including both `service_role` checks. The
  configured owner retains schema ownership/CREATE.
- Approved target (verified on disposable local stack `looply-mig0001-test` only by read-only inspection, `transaction_read_only = on`; not remote/staging/production): public schema USAGE is false for `anon`/PUBLIC and true for `authenticated`/`service_role`; public schema CREATE is false for `PUBLIC`/`anon`/`authenticated`/`service_role`. `private` schema USAGE/CREATE remains false for client/runtime public roles (postgres retains owner privileges). Migration history records applied migrations but does not prove other environments.
- A disposable object created by each owner role has no client grants and the
  expected `pg_default_acl` entries.
- `private` schema objects are not reachable through PostgREST.
- Migration 0001 grants no `USAGE` on `private` to `authenticated`, `anon`,
  `PUBLIC` or `service_role`. A later reviewed migration, after the 0011 helper
  inventory and security review and before any 0014 policy that calls a private
  helper, may grant `USAGE ON SCHEMA private TO authenticated` only if required.
  It may then grant `EXECUTE` only on individually reviewed helper signatures.
- `service_role` credentials are not present in the mobile bundle or repository.
- Security-definer functions have an empty `search_path`.

### 6.9 Ownership, audit and Realtime negative tests (documented only)

- A creation path with no ownership insert leaves no live post: the deferred
  `post_ownership_validate()` check rejects the commit.
- Named/anonymous ownership-table corruption, including a trusted definer path
  writing the wrong table, is rejected at commit.
- A deliberately failing audit insert makes both resolution RPCs roll back and
  return no owner id.
- Two sessions race account deletion with `create_post`; the result is
  serialization or one abort, never a live anonymous post without its correct
  owner row.
- A deliberately faulty definer view joining either ownership table is rejected
  by review and returns no owner id in a test client.
- Unauthorized ownership recording is denied: no client execute on
  `private.record_anonymous_post_owner`, conflicting owner rejected without
  disclosure, duplicate same-owner recording idempotent.
- Direct `author_id` nulling on a live post is rejected; the real account-deletion
  cascade succeeds with all other post columns unchanged.
- `pg_publication_tables` inspection confirms neither ownership table is
  published; Realtime stays disabled unless separately approved.
- All permitted audit FK-null transitions succeed with every other column
  unchanged; direct audit UPDATE/DELETE is rejected.

### 6.10 Round 2 remediation tests (documented only)

Labels in this subsection are from an earlier audit round and are **not** the
current CB1–CB3 / H1–H2 finding identifiers.

- **Round-2 C1 / 0001:** the §2.2.8 inspection is recorded; `private.set_updated_at()`
  and `private.handle_new_user()` match the signatures, owners, empty
  `search_path` and revoked client execute in migration plan §2.2.6–§2.2.7; a
  trigger still fires after client execute is revoked; the required `TRIGGER`
  privilege on `auth.users` is verified for the actual creating role.
- **Round-2 H1 (members-only join; see also CB1/CB2):** a non-member joins an eligible members-only community through
  `private.can_join_community(community, status)` with no public `SELECT` on
  community metadata; `private.can_view_community` implements the approved
  content-visibility rule; `private.can_view_community_details` is separate and
  independent; public discovery exposes only `name` + `slug`;
  banned/deleted/ineligible joins return the same `community_not_available`
  error.
- **Round-2 H2 (empty-`search_path` identity; unrelated to current H2 retention):** under `SET search_path = ''`, onboarding, username uniqueness and
  community slug lookup use Strategy C `text` columns,
  `pg_catalog.lower(column)=pg_catalog.lower(input)` and functional unique
  indexes on `(pg_catalog.lower(column))`; no extension-specific type, operator,
  cast or function is assumed.
- **Round-2 H3:** `complete_onboarding` sets `onboarding_completed_at` atomically; after
  success `private.is_onboarded()` is true and the user can create their first
  post and first comment; a forced failure leaves the profile incomplete and no
  partial private row.
- **Round-2 H4:** `posts_feed` has an authenticated `SELECT` grant in 0016, no anon
  grant, `security_invoker = true`, no ownership field, and returns no row that
  base-table RLS hides.
- **Round-2 H5:** two sessions race join/submit/withdraw/reactivate against
  `cancel_challenge`; each path locks the challenge and re-checks
  `clock_timestamp()` after the lock, rejects operations at/after `ends_at`,
  preserves uniqueness and history, and never bypasses a ban or moderation
  restriction.
- **Round-2 H6:** cross-user tests for `get_follow_counts`, `create_report` and
  post/comment lookups compare hidden, private, inaccessible and nonexistent
  targets and require identical responses.
- **Medium:** `reports(resolved_at)` and `challenges(deleted_at)` retention
  indexes are preserved but imply no unapproved purge deadline; `FORCE ROW
  LEVEL SECURITY` justification is recorded; every `SECURITY DEFINER` function
  is in the review inventory; Realtime is not claimed to protect anything before
  approval; no legal-hold database object exists; no irreversible purge until
  approved retention and external legal-hold procedures exist.

These tests are specified, not executed.

## 7. Known RLS limitations and residuals

1. RLS is row-level, not column-level. Column grants and separate tables are
   required for private fields and anonymous authorship.
2. Security-definer functions bypass RLS. A mistake in a helper can expose data
   to every caller of a policy. Helpers require direct review and tests.
3. Table owners and the service role bypass RLS. A leaked service-role key
   defeats the entire matrix.
4. Policies that call per-row functions can be slower on large scans. The MVP
   accepts this trade-off; performance work must not weaken isolation.
5. Blocking cannot hide anonymous posts without creating an authorship oracle.
6. Community moderators are trusted with community content but not with either
   ownership table, reporter identity or platform roles.
7. A malicious platform moderator can still resolve named or anonymous ownership
   through the two audited RPCs. The audit trail deters and detects misuse but
   does not prevent it; an anonymous owner can still be identified by a
   platform-level actor, while ordinary users cannot.
8. RLS tests must run with real JWT claims. Testing with the table owner or
   service role proves nothing about client isolation.
9. PostgreSQL default function privileges are granted to `PUBLIC`, not just
   `anon` and `authenticated`. A migration that revokes only the named Supabase
   roles leaves every new function callable. Default privileges are per creating
   role; global revokes are required, and per-schema `IN SCHEMA public` revokes
   are also required because per-schema defaults are additive. A per-schema
   revoke cannot cancel a global grant, and a global revoke does not remove
   existing per-schema grants. A role that is not configured retains the
   defaults.
10. Poll votes, edits and closure serialize on one poll row. This is deliberate
    correctness over throughput; a very hot poll will queue briefly. Do not
    remove the lock without replacing it with an equivalent serialization
    mechanism.
11. The vote/option-edit race requires a two-session test. A single pgTAP
    transaction cannot demonstrate the lock behaviour.

**Architecture decisions are frozen at the planning level where specified. Local Supabase infrastructure exists (native-runtime stack, Supabase CLI 3.5.0, PostgreSQL 17.12, `supabase/config.jsonc`, no remote project) and is verified for disposable local use only. On disposable local stack `looply-mig0001-test` only, migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded as applied and the approved public/private schema permission matrix was verified by read-only inspection (`transaction_read_only = on`). Migration history and local inspection do not prove remote, staging, or production state. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.**
