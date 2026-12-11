# LOOPLY Database Design

Status: architecture proposal only. A local native Supabase stack exists
(Supabase CLI 3.5.0, PostgreSQL 17.12, `supabase/config.jsonc`); no remote
project is linked.

**Verified local migration baseline (disposable local stack `looply-mig0001-test` only; read-only inspection, `transaction_read_only = on`; not remote/staging/production):** `supabase_migrations.schema_migrations` records `20261210000000` (`looply_foundation`), `20261210000100` (`public_schema_usage_correction`), and `20261211000000` (`looply_identity_tables`) as applied. Effective schema permissions verified: public USAGE/CREATE = anon `false/false`, authenticated `true/false`, service_role `true/false`, postgres `true/true`; private USAGE/CREATE = anon/authenticated/service_role `false/false`, postgres `true/true`. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Migration history and local inspection do not prove remote, staging, or production state. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized. This document is the source of truth for the planned application migration set.

**Historical audit (2026-12-10, separate inspected local database/state; identity not established):** a read-only local audit found expected foundation effects absent in that inspected database (`private` schema and `private.set_updated_at()` not found; expected postgres default-privilege restrictions not found; `supabase_migrations.schema_migrations` not observed). That observation is historical and does not describe the verified `looply-mig0001-test` state above.

Related documents:

- [Database relationships](./database-relationships.md)
- [RLS matrix](../security/rls-matrix.md)
- [Threat model](../security/threat-model.md)
- [Migration plan](./migration-plan.md)

## 1. Repository review

### 1.1 Inspected material

**Original inspection (historical).** The repository was originally inspected at
commit `fbbd0c4` (`docs: establish LOOPLY product and engineering foundation`)
with a clean working tree; at that time it contained documentation only:
`README.md`, `docs/product-spec.md`, `docs/architecture/overview.md`,
`docs/security/policy.md` and `docs/testing/strategy.md`, with no application
code, no package manifest, no Supabase configuration, no migration directory, no
test suite and no CI configuration.

**Current local environment (not production).** Since then, local Supabase
infrastructure has been added and started:

- **Local Supabase configuration:** `supabase/config.jsonc`. (Not `config.toml`.)
- **Supabase CLI 3.5.0**; **native runtime** (`experimental.stack = true`; no
  Docker/OrbStack; `supabase start --runtime native`).
- **Local stack started and verified:** local **PostgreSQL 17.12** healthy
  (`db.major_version = 17`); local **REST API HTTP 200**; local **Auth health
  endpoint HTTP 200**; **no remote Supabase project is linked**; no production
  deployment exists.
- **Foundation/identity migration status (verified local only):** `supabase/migrations/20261210000000_looply_foundation.sql`, `supabase/migrations/20261210000100_public_schema_usage_correction.sql`, and `supabase/migrations/20261211000000_looply_identity_tables.sql` exist. On disposable local stack `looply-mig0001-test` only, these migrations are recorded in `supabase_migrations.schema_migrations` as applied and the approved public/private schema permission matrix was verified by read-only inspection (`transaction_read_only = on`). Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Migration history and local inspection do not prove remote, staging, or production state.
- **Local-only Supabase settings in `supabase/config.jsonc`** (for reference; not
  modified here): `api.schemas = ["public"]`; no `graphql_public`;
  `api.extra_search_path = ["public"]`; `api.auto_expose_new_tables = false`;
  `realtime.enabled = false`; `storage.enabled = false`;
  top-level `analytics.enabled = false`; `auth.enabled = true`;
  `auth.enable_signup = true`; `auth.enable_anonymous_sign_ins = false`;
  `db.migrations.enabled = true`; `db.seed.enabled = false`;
  `db.major_version = 17`. No secrets are stored in repo; `env(...)` names only.
- **Supabase-generated local bookkeeping** (untracked; not schema): e.g.
  `supabase/supabase.lock`, `supabase/.supabase.lock.lease`, and
  `supabase/.gitignore`. Not application or migration files; not committed for
  this change.
- This document remains a **design-only** source of truth; nothing below is
  applied.

### 1.2 Inconsistencies and missing requirements

| Finding | Impact | Design response |
| --- | --- | --- |
| `docs/product-spec.md` previously listed "Daily Drops" as a core experience, but no Daily Drops requirement, entity or acceptance criteria exist anywhere else. | A core feature has no data model. | **Resolved by approved decision:** Daily Drops is removed from core MVP and marked deferred. No Daily Drops table, entity or RPC is invented. It can later be modelled as an editorial post, a challenge or a dedicated `daily_drops` table after product review. |
| `docs/architecture/overview.md` lists an initial database domain set that omits `community_rules`, `user_preferences`, `post_media`, `profile_private`, platform roles and deletion requests. | The overview is not a complete schema contract. | This design adds the missing tables and documents why. The overview remains unchanged. |
| `docs/product-spec.md` excludes image and video uploads from the MVP, while this task asks for a future-ready `post_media` design. | A future table could be mistaken for an MVP feature. | `post_media` is a future-only schema sketch; **not created in the MVP migration set; no media storage infrastructure; no storage bucket; no media uploads; no client access; no Realtime**; media is deferred. |
| Community visibility, join approval, community moderator powers and community deletion semantics are unspecified. | Community RLS cannot be implemented consistently without decisions. | Defaults are defined here: `public` or `members_only` visibility; `open` or `request` joining; community admins manage rules and roles; platform moderators resolve authorship through audited RPCs using `post_authors` for named posts and `anonymous_post_owners` for anonymous posts. |
| Poll closing, result visibility and vote-change rules are unspecified. | Poll integrity depends on these rules. | Defined in section 6. |
| Challenge eligibility, submission and withdrawal rules are unspecified. | Duplicate or late participation is possible without rules. | Defined in section 6. |
| Account deletion retention is unspecified, including whether content is deleted or anonymised and how moderation records survive. | Deletion cannot be implemented safely. | Account deletion anonymises retained authored content; both named (`post_authors`) and anonymous (`anonymous_post_owners`) ownership records are removed appropriately; database invariants are preserved after deletion. A provisional grace period, anonymisation, provisional retention of minimal deletion-request evidence and retention of moderation records are recorded, but **all retention durations are provisional and not finalised**, no invented retention period is used, no irreversible purge until approved retention and external legal-hold procedures exist, and no database legal-hold mechanism is invented. The request row deliberately has no profile FK so it survives deletion. Legal review is required. |
| Moderation roles, platform versus community authority, and moderator assignment are unspecified. | Privilege escalation and anonymity disclosure risks. | Added `user_roles` for platform roles and used `community_members.role` for community roles. Platform moderators alone may resolve authors, using the named-post vault or the private anonymous ownership table, and only through audited RPCs. |
| No age-assurance mechanics are defined beyond "18+". | A `date_of_birth` field alone does not prove age. | Date of birth is stored privately and checked server-side; stronger age assurance is an unresolved product and legal decision. |
| `docs/security/policy.md` requires rate limits but no rate-limit architecture exists. | Spam and automated abuse controls are undefined. | Database constraints cover duplicates and volume limits; API/Edge Function rate limiting is required and remains a separate implementation task. |
| `docs/testing/strategy.md` names RLS tests but the repository has no test tooling or commands. | Security requirements cannot currently be verified. | The migration plan proposes local Supabase plus pgTAP tests. None exist or were run. |
| No privacy policy, terms of service or moderation procedure exists, although the security policy says they are required before release. | Retention and moderation actions have no legal basis documented. | Recorded as unresolved. This design does not create legal policy. |
| No environment-variable documentation exists although the architecture overview requires it. | Service-role key handling is undocumented. | The threat model and RLS matrix state that service-role credentials are server-only. |

### 1.3 Repository facts used by this design

- The product is Android-first, authenticated, adult-only at launch and
  English-first.
- Anonymous publishing is a presentation choice for authenticated users, not an
  anonymous-access mode.
- Private messaging, live streaming, calls, payments, advertising, AI features
  and media uploads are outside the MVP.
- Supabase Auth, PostgreSQL and Row Level Security are the backend foundation.
- Service-role keys must never ship in the mobile application.

## 1.4 Trust model (Round 8 Decision C)

Four levels, distinguished throughout. **Client-facing protections vs trusted-
infrastructure operational controls.** Not assuming Supabase defaults; inspect
actual privileges, ownership, default ACLs (`pg_default_acl`,`pg_proc.proowner`,
`pg_class.relowner`,`pg_auth_members`,`has_function_privilege`,`has_table_privilege`,
`has_schema_privilege`); `PUBLIC` `EXECUTE` revoked; no `SET ROLE`; **`BYPASSRLS`
(RLS bypass) does NOT itself grant table privileges**; `service_role` server-only.
**Not claiming PostgreSQL prevents a trusted owner.**

1. **Untrusted Android client** (no JWT + `anon`, or any client claims): no
   table access, no client `profile_private`/`community_members`, no
   client-callable-other, `PUBLIC` `EXECUTE` revoked.
2. **Authenticated application user** (verified JWT `authenticated`, `auth.uid()`):
   `SELECT` per RLS, restricted self-write, approved `authenticated` `SECURITY
   DEFINER` RPCs only, no `profile_private` write, no `community_members`
   direct, no `moderation_actions`, no `onboarding_completed_at`, not trusted
   with `service_role`/owner.
3. **Trusted server-side backend / `service_role`**: server-only; `BYPASSRLS`;
   `PUBLIC` `EXECUTE` revoked; `REVOKE`/`GRANT` explicit; trusted service
   operations; not a client; `profile_private_dob_guard`/`community_member_guard`/
   `moderation_actions_immutable` still fire; can't prove no trusted bypass;
   `moderation_actions` append-only; no `SET ROLE`.
4. **Trusted migration / object owner / database admin**: `<MIGRATION_OWNER_ROLE>`,
   `<OBJECT_CREATOR_ROLE_1..N>`,`<AUTH_TRIGGER_PRIVILEGED_ROLE>`, superuser;
   owns; `SECURITY DEFINER` owner; `pg_proc.proowner`; `pg_auth_members`;
   `pg_default_acl`; `FORCE ROW LEVEL SECURITY`; can `set_config`,`ALTER`,`DROP`,
   `GRANT`,`REVOKE`,**`DISABLE TRIGGER`**,`BYPASSRLS`,`pg_temp`,`FOR ROLE`;
   **trusted; not defended against; NOT claiming PG prevents; `FORCE RLS` doesn't
   prevent `DISABLE TRIGGER`/`DROP`/`GRANT`; not client; no `SET ROLE`.**

## 2. Design principles

1. **Deny by default.** Every table in the `public` schema has RLS enabled. The
   `anon` role receives no table privileges. The `authenticated` role receives
   only the privileges needed for the documented operations.
2. **Defence in depth.** RLS is combined with column-level grants, `CHECK`
   constraints, triggers, security-definer RPCs and a private helper schema.
   RLS is not treated as the only control.
3. **The mobile client is untrusted.** The service-role key is never used in the
   client. All privileged operations run in the database through
   security-definer functions or in server-side Edge Functions.
4. **Anonymity is a private ownership record, not a flag on a public row.** The
   true author of a named post is stored in `post_authors`; the true author of an
   anonymous post is stored in the separate `anonymous_post_owners` table. Neither
   table is readable by ordinary users, and the public post row carries no author
   identifier when the post is anonymous.
5. **Moderation records are append-only.** Moderation actions are not edited or
   deleted by moderators. Reversals are new rows.
6. **Soft delete first, hard delete by controlled maintenance.** User-facing
   deletion hides content immediately and allows a provisional grace period;
   retained content is anonymised. Hard deletion is a separate service-role
   operation; no irreversible purge until approved retention and external
   legal-hold procedures exist; no retention period is invented.
7. **Plain text, no HTML.** Post, comment, community and challenge bodies are
   stored as text and escaped by the client. No HTML is accepted or rendered.
8. **Cursor pagination.** Feeds, comments, notifications and moderation queues
   use keyset pagination, never large `OFFSET` scans.
9. **No premature counters.** Reaction, comment, vote and member counts are
   derived from indexed queries or RPCs at MVP scale. Denormalised counters are
   a later optimisation with explicit consistency rules.
10. **Stable identifiers.** UUID primary keys use `gen_random_uuid()`.
    `auth.users.id` is the identity anchor for `profiles`.
11. **Frozen MVP scope.** No Daily Drops entity, no media storage, no Realtime
    publication, no public directories, no username-change, edit-history or
    multiple-choice-poll path is implemented. Notifications are delivered by
    polling. Deferred features are not partially enabled.
12. **Tiered community metadata.** Public discovery exposes only community
    `name` and `slug`. There is no table-level `SELECT` grant on `communities`
    if it would expose private columns; only explicit column-level grants
    (`SELECT (name, slug)`) are applied. Detailed `description`, `avatar_url`,
    `cover_url`, `visibility`, `join_policy`, rules and member count require the
    approved `private.can_view_community_details` decision. Column-level grants,
    not a broad table `SELECT`, enforce the public tier. `id` is not a
    discovery field; community `id` is obtained independently of discovery
    grants, and join validation (`private.can_join_community`) re-reads metadata
    with definer rights without granting `SELECT`.

### 2.1 Conventions

- All timestamps are `timestamptz`, stored in UTC.
- All user-visible text uses `text` with explicit length checks.
- **Approved Strategy C (extension-free case-insensitive identity; product-owner
  approved).** Usernames and community slugs use **`text`, NOT `citext`.** No
  `citext` extension, `<CITEXT_SCHEMA>`, `OPERATOR(schema.=)`, or `citext_ops`
  is required. **Case-insensitive uniqueness is enforced by functional unique
  indexes on `pg_catalog.lower(column)`.** **Stored value is lower-case ASCII**
  (`profiles.username` `^[a-z0-9_]{3,30}$`; `communities.slug`
  `^[a-z0-9][a-z0-9-]{2,49}$` + `CHECK` + reserved rules; no Unicode; no Unicode
  normalization; no case-insensitive email change). **Application-side
  lowercasing alone is insufficient; the database unique index enforces
  concurrency-safe uniqueness.** **Lookups match index expression:**
  `pg_catalog.lower(username) = pg_catalog.lower(input)` /
  `pg_catalog.lower(slug) = pg_catalog.lower(input)` (or proven equivalent using
  the index). `pg_catalog.lower(text)` uses **database collation**; it is **not
  full Unicode case folding and not Unicode normalization.** Under `SECURITY
  DEFINER` + `SET search_path=''`, **`pg_catalog.lower` is schema-qualified**;
  `pg_catalog` implicitly available; `pg_temp` not relied on. See §11.
- Status fields use `text` plus `CHECK` constraints rather than PostgreSQL enums.
  This keeps status changes possible in a single forward migration without enum
  alteration locks.
- `updated_at` is maintained by one trigger function.
- Foreign keys state their delete behaviour explicitly. `RESTRICT` is the
  default where accidental cascades would destroy audit or moderation data.
- Tables that are not part of the client API are still RLS-enabled. They are
  additionally protected by revoked table privileges.
- Helper functions live in a `private` schema that is **not** exposed by
  PostgREST. Public RPCs live in `public` and are explicitly granted.

### 2.2 Enforcement layers

The design uses several mechanisms, and this document names them precisely:

- **Row-local `CHECK` constraints** validate only the values in the current row.
  They never read another table, the current time or the caller's identity.
- **Unique constraints, primary keys and foreign keys** enforce identity and
  referential rules. Composite foreign keys are used where a child row must
  reference a parent-scoped value.
- **RLS policies** decide which rows a client role may read or write. A table
  with no policy for an operation denies that operation by default.
- **Public RPCs** enforce authority, visibility, lifecycle and multi-row rules
  inside one transaction. They derive the actor from `auth.uid()` and never accept
  an actor id from the caller.
- **Triggers** enforce invariants that must hold regardless of the write path,
  including cross-row rules and deferred cardinality checks. A deferred
  constraint trigger is not an ordinary row `CHECK`.
- **Row locks** serialize operations that race on the same aggregate. Poll
  mutations use this layer; see §6.1. Community-scoped operations use a single
  **community-row lock** (`SELECT ... FOR UPDATE` on `public.communities`);
  see §4.3.1.1 "Community-row locking strategy".

### 2.2.1 Community-row locking strategy (honest PostgreSQL analysis; not runtime-verified)

**Conceptual target**, NOT a proof of deadlock freedom: community-scoped write
paths serialize on `public.communities` `FOR UPDATE`, aiming for one order.
But **a conceptual lock order does not by itself prove deadlock freedom, the
anonymous-post invariant, or absence of races.** The following PostgreSQL facts
must be respected; they are documented, **not runtime-verified**:

**(a) Target-row locks before `BEFORE ROW` triggers.** PostgreSQL acquires the
row lock on the statement target **before** `BEFORE INSERT/UPDATE/DELETE` row
triggers execute. `community_member_guard` runs *after* its target
`community_members` row is locked; `community_visibility_anonymous_guard` runs
*after* `communities` is locked by the `UPDATE`; `posts_anonymous_community_guard`
runs *after* the new `posts` row context is established. **"Communities always
locked first" applies to explicit `SELECT … FOR UPDATE` / RPC ordering; it does
NOT mean the engine guarantees `communities` before `community_members`/
`posts` target locks.** The previously absolute claims are softened.

**(b) `community_members` self-leave.** `community_members_delete_self`
`DELETE FROM community_members …` locks the `community_members` row **first**;
then `community_member_guard` (`BEFORE DELETE`) acquires `communities`
`FOR UPDATE`. **Self-leave order is `community_members` -> `communities`, NOT
`communities` -> `community_members`.** Hence possible **ABBA** vs
`join_community`/`set_community_member_*`. **Self-leave is not redefined into a
community-locking RPC here (requirement: around one RPC `join_community`);
this ordering gap is an explicit unresolved concurrency requirement + runtime
two-session test.** Last-admin invariant is still required (§7.4).
Manager-initiated removal uses `set_community_member_status` which locks
`communities` first.

**(c) Trigger-internal locks + `FOR KEY SHARE`.** Foreign keys acquire
**`FOR KEY SHARE`** on referenced parent rows. `posts.community_id` FK
references `communities`; inserting `posts` acquires `FOR KEY SHARE` on
`communities`. `communities FOR UPDATE` **conflicts** with `FOR KEY SHARE`
(same transaction re-entrant; cross-transaction blocks). `community_member_guard`
taking `communities FOR UPDATE` inside a trigger on `community_members`
(which is itself already locked) introduces re-entrancy; no engine guarantee
of trigger-vs-target order. `community_member_guard` reads `community_members`
+ calls `private.is_onboarded()`.

**(d) Parent deletion + cascades.** `communities` hard-delete locks
`communities` first; then FK `ON DELETE CASCADE` `community_members`,
`posts`, `challenges`, etc.; `community_member_guard` `BEFORE DELETE`
non-raising parent check; **parent `communities` may already be absent**;
permits cascade; last-admin rule applies only if parent exists. `posts`
anonymous ownership + `post_ownership_validate` skips removed parent.
`community_visibility_anonymous_guard` `BEFORE UPDATE OF visibility` not on
delete. `community_member_guard` must not take `FOR UPDATE` on an absent
parent.

**(e) Multiple triggers on same event.** Several triggers can fire on one
event (`posts`: `posts_immutable_fields`, `posts_anonymous_community_guard`,
`post_ownership_validate`, `posts_anonymous...`, notification triggers…;
`community_members`: `community_member_guard`, `community_created_add_admin`,
`set_updated_at`; `profile_private`: `profile_private_dob_guard`,
`set_updated_at`; `communities`: `community_visibility_anonymous_guard`,
`set_updated_at`, `community_created_add_admin` cascade…). **PostgreSQL
trigger execution order is not assumed** unless explicitly established
(name order for same kind is implementation detail; `BEFORE` before `AFTER`;
not relied upon). No assumption ordering PG doesn't guarantee.

**(f) `READ COMMITTED` snapshots.** `READ COMMITTED` (assumed MVP; §6.1) takes
a snapshot per **command** at start. A trigger query reading **another table**
(`posts`, `community_members`, `communities`, `profile_private`) uses that
snapshot; **it is NOT guaranteed a fresh snapshot after waiting on a lock.**
After acquiring `communities FOR UPDATE`, EvalPlanQual re-checks the **target
`communities`** row; it does **not** automatically re-snapshot `posts` read in
a trigger. Blocked transactions see concurrent committed changes only in
subsequent commands / after recheck.

**(g) Potential ABBA + retries.** Conceptual order reduces but does not
eliminate deadlock. PostgreSQL may raise `deadlock_detected`; transactions
must be **retried** by caller (serialization_failure/deadlock; document; no
invented retry policy). No doc claims `SERIALIZABLE`; not proven.

**(h) Community-ordering conceptual target.** `communities` first where
achievable; `communities`→`posts`→`community_members` (content);
`communities`→`community_members` (membership-only); **but** §(a)(b)(c)(d)(e)
apply; raw `DELETE community_members` differs; FK `FOR KEY SHARE`;
**no claim `community_members` never locked before `communities`.**

### 2.2.1.1 Per-operation locking + recheck matrix (documented intent; NOT proven)

For each affected op: (1) first target-row locks; (2) additional trigger/RPC
locks; (3) intended order; (4) can wait; (5) invariant recheck after lock;
(6) runtime-verification races.

**`join_community(p_slug)`.** (1) `communities` `FOR UPDATE` on resolved
community first (after slug read); then `community_members` target row insert/
`ON CONFLICT`. (2) `community_member_guard` `BEFORE` on `community_members`
(re-takes `communities`); FK `FOR KEY SHARE` on `communities` for member
insert + `profiles`; `community_member_guard` reads `community_members`. (3)
`communities`→`community_members`. (4) can wait on `communities`; `ON CONFLICT`
row; concurrent `set_community_member_status`. (5) `can_join_community`
rechecked under lock; `ON CONFLICT WHERE status='left'` rechecked under lock;
role/status recheck; `community_member_guard`. (6) two concurrent joins; join
vs ban/unban/role/remove; join vs self-leave; join vs `community_remove`; join
vs community delete; **not proven.** No duplicate claim relies only on
`ON CONFLICT` + lock + PK **without** runtime test; PK `(community_id,user_id)`
final guard; **deadlock ABBA runtime.**

**`community_members_delete_self` self-leave.** (1) `community_members` row
locked first (raw `DELETE`); then `community_member_guard` `BEFORE DELETE`.
(2) `community_member_guard` `communities FOR UPDATE` (if parent exists);
`set_updated_at`; FK cascade. (3) conceptual `communities`→`community_members`,
**actual `community_members`→`communities`; NOT proven same order** (§b). (4)
can wait on `communities`/`community_members`. (5) last-admin recheck under
`communities` lock + `READ COMMITTED`. (6) self-leave vs `join_community`; two
self-leave; self-leave vs `set_community_member_*`; self-leave vs community
delete; **ABBA; not proven; runtime.** **Unresolved concurrency requirement**;
not redefined into new RPC.

**`set_community_member_role`.** (1) `communities` `FOR UPDATE` first; then
`community_members`. (2) `community_member_guard`; `set_updated_at`. (3)
`communities`→`community_members`. (4) can wait. (5) admin/last-admin/role
recheck under lock; `community_member_guard`. (6) vs join/self-leave/status/
last-admin; runtime.

**`set_community_member_status`.** (1) `communities` `FOR UPDATE` first; then
`community_members`. (2) `community_member_guard`. (3)
`communities`→`community_members`. (4) can wait. (5) last-admin + transition +
`community_remove` role reset to `member` + audit under lock; `community_member_guard`.
(6) vs join reactivation; banned vs rejoin; retained-left vs rejoin; last-admin;
`community_remove` vs rejoin; runtime.

**`community_member_guard`.** `BEFORE INSERT/UPDATE/DELETE` on
`community_members`. (1) target `community_members` locked first. (2) then
`communities FOR UPDATE` (if parent exists); non-locking parent read;
`is_onboarded`. (3) conceptual `communities`→`community_members`, **not
guaranteed**; no new trigger order. (4) can wait. (5) last-admin recheck
after lock; `READ COMMITTED`. (6) raw self-leave; cascade parent-absent;
ordering; runtime.

**`community_created_add_admin`.** `AFTER INSERT` on `communities`. (1)
`communities` just inserted + held. (2) inserts `community_members` admin; FK
`FOR KEY SHARE`; `community_member_guard` `BEFORE` re-takes `communities`.
(3) conceptual `communities`→`community_members`, not guaranteed. (4) can
wait. (5) last-admin ok (new community, creator admin). (6) ordering; runtime.

**`community_visibility_anonymous_guard`.** `BEFORE UPDATE OF visibility` on
`communities`. (1) `communities` target locked by `UPDATE`. (2) `communities
FOR UPDATE` re-take; reads `posts`; `community_member...` no. (3) conceptual
`communities`→`posts`, actual target first, not guaranteed. (4) can wait on
`communities`. (5) live-anonymous recheck on `posts` after lock; **snapshot
caveat §(f)**; see §4.4.1-H1/§7.4. (6) anonymous insert vs `public→members_only`;
snapshot; ordering; runtime.

**Anonymous-post creation `create_post`/`create_poll_post` +
`posts_anonymous_community_guard`.** (1) `communities FOR UPDATE` first by RPC;
then `posts` insert target; then `community_members` check. (2) FK
`FOR KEY_SHARE` on `communities`+`profiles`; `posts_anonymous_community_guard`
`communities FOR UPDATE`; `posts_immutable_fields`; `post_ownership_validate`
deferred; `anonymous_post_owners` FK. (3) conceptual `communities`→`posts`→
`community_members`, not guaranteed. (4) can wait on `communities`. (5)
`community_allows_anonymous` rechecked under `communities` lock; insert
`anonymous_post_owners` atomic; `post_ownership_validate`. (6) vs
`public→members_only`; vs community delete; `post_ownership`; runtime.

**`posts_anonymous_community_guard`.** `BEFORE INSERT` (+ restoration
re-check) on `posts`. (1) target `posts`; then `communities FOR UPDATE`. (2)
non-raising; `community_allows_anonymous`. (3) conceptual `communities`→`posts`,
actual target first. (4) can wait on `communities`. (5) recheck under lock;
**snapshot §(f)**. (6) ordering; snapshot; runtime.

**`moderate_post`.** `SECURITY DEFINER`. (1) target `posts` lock; then
`communities FOR UPDATE` for community-scoped restoration. (2)
`community_allows_anonymous`; `posts_anonymous_community_guard` on `UPDATE`;
`post_ownership_validate`; `moderation_actions`. (3) conceptual
`communities`→`posts`, actual target first, not guaranteed. (4) can wait. (5)
**restoration `removed→published` re-validates `community_allows_anonymous`
+ visibility under lock; not relying on earlier check** (§2.2.1.2 Moderate-post
restoration). (6) restoration vs `public→members_only`; anonymous; runtime.

### 2.2.1.2 Moderate-post restoration (`removed→published`, anonymous)

`moderate_post` restoring an anonymous post `removed→published`:
(1) authorize platform/community moderator;
(2) lock `communities FOR UPDATE` for community-scoped restoration **before**
checking; target `posts` locked first by `UPDATE`, actual order not guaranteed
(§2.2.1);
(3) re-check `posts.community_id`, `visibility='public'`, community not deleted,
`community_allows_anonymous`, live/ownership rules **under lock**;
(4) `posts_anonymous_community_guard` re-validates on `posts` `UPDATE`
(recheck-after-lock; snapshot caveat §2.2.1f; not sole guarantee);
(5) **must revalidate community visibility invariant + cannot rely on previous
check**; if community `members_only`, restoration rejected
`anonymous_community_not_allowed`; concurrent `public→members_only`
serializes on `communities FOR UPDATE` + recheck; **cannot create
anonymous-in-members-only; not proven absolute; runtime two-session.**
(6) `post_ownership_validate`; `moderation_actions`.

**`post_ownership_validate`.** `AFTER` deferred constraint trigger on `posts`
+ `post_authors` + `anonymous_post_owners`. (1) target; (2) reads
`post_authors`/`anonymous_post_owners`. (3) commit-time; ordering not assumed.
(4) deferred to commit; rechecks parent exists. (5) four ownership states at
commit. (6) ordering vs cascades; not proven.

**`profile_private_dob_guard`.** `BEFORE INSERT OR UPDATE` on
`profile_private`. (1) target `profile_private`. (2) `is_18_plus`; no
`communities`. (3) no cross-aggregate ordering. (4) can wait on
`profile_private`. (5) recheck `OLD`/`NEW`; no `is_onboarded()`. (6) vs
`complete_onboarding`; `onboarding_completed_at`; runtime.

Applies to conceptual ordering above. Concurrent joins cannot create duplicate
memberships **only if** PK + `ON CONFLICT` + recheck + `community_member_guard`
+ runtime-tested; **not asserted as proven here.** A rule that reads another
row, another table, the clock or the caller is RPC/trigger/RLS validation, not
a `CHECK` constraint.

## 3. Entity inventory

| Group | Table | Purpose |
| --- | --- | --- |
| Identity | `profiles` | Public identity and profile presentation. |
| Identity | `profile_private` | Date of birth and onboarding state; owner-only. |
| Identity | `account_states` | Account lifecycle and suspension state. |
| Identity | `user_preferences` | Theme, language, time zone and notification preferences. |
| Identity | `user_roles` | Platform moderator and administrator grants. |
| Identity | `account_deletion_requests` | Account deletion workflow and grace period. |
| Graph | `follows` | Directed following relationships. |
| Graph | `blocks` | Directed blocks with mutual content effects. |
| Safety | `reports` | User reports against users, content and communities. |
| Safety | `moderation_actions` | Append-only moderation audit and actions. |
| Community | `communities` | Community metadata, visibility and join policy. |
| Community | `community_members` | Membership, community roles and bans. |
| Community | `community_rules` | Ordered community rules. |
| Content | `posts` | Text and poll posts, global or community-scoped. |
| Content | `post_authors` | True authorship vault for named posts only. |
| Content | `anonymous_post_owners` | Private ownership record for anonymous posts; no client read access. |
| Content | `post_media` | Future media metadata; not created in the MVP; disabled. |
| Content | `comments` | Threaded comments on posts. |
| Content | `reactions` | One reaction per user per post or comment. |
| Polls | `polls` | One poll per poll-type post. |
| Polls | `poll_options` | Ordered poll options. |
| Polls | `poll_votes` | One vote per user per poll. |
| Challenges | `challenges` | Global or community challenges. |
| Challenges | `challenge_participations` | One participation per user per challenge. |
| Notifications | `notifications` | In-app notifications for one recipient. |

`profile_private`, `account_states`, `user_roles`, `account_deletion_requests`,
`post_authors` and `anonymous_post_owners` are additions to the domain list in
the architecture overview. They are justified by privacy isolation, moderation
authority, account-deletion workflow and both named and anonymous authorship
security respectively.

**Exact table inventory (verified by counting definitions, not inventing or
removing tables).** This section (§3) lists **25** entries, matching §4 (one
table definition per heading `4.x.y`, plus non-table subsection `4.4.4`
"Ownership invariants" and `4.3.2.1`, which are not tables):

- **24 MVP tables** created by the first migration set: `profiles`,
  `profile_private`, `account_states`, `user_preferences`, `user_roles`,
  `account_deletion_requests`, `follows`, `blocks`, `reports`,
  `moderation_actions`, `communities`, `community_members`, `community_rules`,
  `posts`, `post_authors`, `anonymous_post_owners`, `comments`, `reactions`,
  `polls`, `poll_options`, `poll_votes`, `challenges`,
  `challenge_participations`, `notifications`.
- **1 future-only table definition, NOT created in the MVP:** `post_media`
  (§4.4.5; no media infrastructure, no storage bucket, no client access,
  deferred).

Total table definitions = **25** (**24 MVP + 1 future-only `post_media`**).
This is reconciled with
[database-relationships.md](./database-relationships.md) (entity diagrams §2 and
deletion matrix §3 list the same 25; `auth.users` is Supabase-Auth-managed and
not a `public` table; `post_media` not created) and with
[docs/security/rls-matrix.md](../security/rls-matrix.md) §2 (same 24 MVP tables
RLS-enabled + `post_media` listed as not created; `anonymous_post_owners` and
`post_authors` have no client policy). No table is invented or removed to match
a count.

## 4. Detailed table design

The SQL below is illustrative DDL for review. It is not a migration and has not
been executed. **Approved Strategy C:** `profiles.username` and
`communities.slug` are **`text`, NOT `citext`**; case-insensitive uniqueness uses
**functional unique indexes on `pg_catalog.lower(...)`**; stored value
lower-case ASCII; no `citext` extension / `<CITEXT_SCHEMA>`. See §11.

### 4.1 Identity and governance

#### 4.1.1 `profiles`

Purpose: public-facing identity for an authenticated user. One row per
`auth.users` row.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key. `REFERENCES auth.users(id) ON DELETE CASCADE`. |
| `username` | `text` | Nullable before onboarding. **Lower-case ASCII, 3-30 chars, `^[a-z0-9_]{3,30}$`.** Reserved staff names/prefixes rejected. **Functional partial unique index `(pg_catalog.lower(username)) WHERE username IS NOT NULL`.** Case-insensitive match `pg_catalog.lower(username)=pg_catalog.lower(input)`. No Unicode/normalization. Not `citext`. Immutable after `complete_onboarding`. |
| `display_name` | `text` | Nullable before onboarding. Trimmed length 1-60 when present. |
| `bio` | `text` | Nullable, maximum 300 characters. |
| `avatar_url` | `text` | Nullable, maximum 2048 characters, `https://` only. |
| `cover_url` | `text` | Nullable, maximum 2048 characters, `https://` only. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |
| `deleted_at` | `timestamptz` | Nullable soft-delete marker. |

Keys and constraints:

- Primary key: `id`.
- **Functional partial unique index `(pg_catalog.lower(username)) WHERE
  username IS NOT NULL`.** The DB index is the **concurrency-safe
  case-insensitive** uniqueness guard during and after onboarding;
  app-side lowercasing alone insufficient; stored value lower-case ASCII;
  lookup `pg_catalog.lower(username)=pg_catalog.lower(input)`.
- Check: `(username IS NULL) = (display_name IS NULL)`. A row is either
  pre-onboarding or fully named; there is no public placeholder identity.
- Checks: username format and reserved-name list when username is present;
  display-name length when display_name is present; bio length; HTTPS-only media
  URLs; `deleted_at IS NULL OR deleted_at >= created_at`.
- Reserved names include `admin`, `administrator`, `moderator`, `mod`, `support`,
  `staff`, `official`, `looply`, `system`, `root`, `security` and `help`.
  Prefixes such as `looply_`, `admin_`, `moderator_` and `support_` are also
  rejected.
- A profile with a null username or display name is incomplete. It may be read
  by its owner and platform moderators, but it is not discoverable, has no public
  author label and cannot create content, reactions, follows, memberships,
  votes, challenges or reports. The onboarding RPC and account-state checks
  enforce this; RLS public profile reads also require an active account.

Indexes:

- Primary key on `id`.
- **Functional partial unique `(pg_catalog.lower(username)) WHERE username IS NOT NULL`.**
- Future search index: `pg_trgm` GIN on `display_name` when search is
  implemented. Not part of the first migration.

Ownership: the row belongs to the authenticated user. Profile fields are
user-editable except `username`, `created_at`, `deleted_at` and
`updated_at`. `complete_onboarding` sets `username` and the initial
`display_name`; `username` is immutable afterwards, while `display_name`
remains user-editable. Platform administrators may change `deleted_at` through
a service-role operation only.

Retention: soft-deleted immediately on account deletion; **provisional** grace
period (duration not finalised; no invented retention period); retained content
is anonymised rather than irreversibly purged; no irreversible purge until
approved retention and external legal-hold procedures exist (§9). The
`auth.users` row is deleted by the server-side deletion job under the
account-deletion workflow.

#### 4.1.2 `profile_private`

Purpose: isolate sensitive personal data from the public `profiles` table.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `user_id` | `uuid` | Primary key. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `date_of_birth` | `date` | Nullable until onboarding. When present: not before 1900-01-01 and valid immutable format/range. 18+ is enforced **not** in this CHECK but by `complete_onboarding` and a `BEFORE INSERT OR UPDATE` trigger. |
| `onboarding_completed_at` | `timestamptz` | Nullable. Set atomically by `complete_onboarding` to `clock_timestamp()` in the same transaction as username, display name, date of birth and preferences; non-null marks completed onboarding. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints:

- Primary key: `user_id`.
- **Immutable CHECK (no clock):** `date_of_birth IS NULL OR date_of_birth >=
  DATE '1900-01-01'`. No `CURRENT_DATE`, `CURRENT_TIMESTAMP`, `now()`,
  `is_18_plus`, `current_setting`, `is_onboarded`, or any clock/caller/other-
  table read in any `profile_private` CHECK. PostgreSQL requires CHECK
  expressions to be immutable;
  `CURRENT_DATE`/`CURRENT_TIMESTAMP`/`now()` are `stable`, not `immutable`, and
  **no clock-dependent expression may appear in a CHECK constraint.** No
  `current_date`-based check. (Confirmed defect CB3 corrected.)
- **18+ validation is not a CHECK.** It is enforced server-side in
  `complete_onboarding` **and** by `profile_private_dob_guard`, a `BEFORE
  INSERT OR UPDATE` trigger on `profile_private` (triggers may read the clock),
  rejecting under-18 DOB. The trigger re-checks on every write.
- **Exact, consistent age-validation rule (CB3; applies identically to
  `complete_onboarding`, `profile_private_dob_guard`, `private.is_onboarded()`;
  `private.is_18_plus(date_of_birth, on_date) -> boolean`).**
  **Not** `current_date - INTERVAL '18 years'` alone. Define server-side
  (PG-calendar; `on_date` = `current_date`, same source in all three; no clock
  in CHECK; runtime not verified; **not a claim of universal legal rule**):

  `is_18_plus(dob, on_date) := on_date >= eighteenth_birthday(dob)`.

  `eighteenth_birthday(dob) := birthday_in_year(dob, extract(year from dob)::int + 18)`.

  `birthday_in_year(dob, y)`:
  - **February 29 policy (product default; NOT universal legal rule):** a person
    born on February 29 has birthday **February 29 in leap years**; in
    **non-leap years**, birthday is recognized on **March 1**.
  - if `dob` is Feb-29 and `y` is not a leap year → `make_date(y,3,1)`;
  - if `dob` is Feb-29 and `y` is a leap year → `make_date(y,2,29)`;
  - otherwise `make_date(y, month(dob), day(dob))`.

  `is_leap_year(y) := (y % 4 = 0 AND y % 100 <> 0) OR (y % 400 = 0)`.
  **Annual** `birthday_in_year(dob, y)` uses the same Feb-29 rule each year.
  **18+** = `on_date >= eighteenth_birthday(dob)`, inclusive. `current_date -
  INTERVAL '18 years'` is **not** relied on because PostgreSQL clamps
  Feb-29→Feb-28, which differs from the Mar-1 policy. **NULL DOB** → not 18+.
  **future DOB** → not 18+. **1900-01-01** lower bound + valid `date`.
  `onboarding` requires `is_18_plus(dob, current_date)`.
  **Session-timezone/legal boundary** (`current_date` timezone vs legal
  residence) is flagged for jurisdiction-specific **legal review**; not claimed
  a universal legal rule. `profile_private_dob_guard` uses a trigger-time
  server clock, not a clock in `CHECK`.
- **DOB immutability after onboarding.** Once `onboarding_completed_at` is set
  (or once a DOB has been recorded for onboarding), `date_of_birth` cannot be
  changed, nor can `onboarding_completed_at`, except through an explicitly
  authorized and reviewed process; `profile_private_dob_guard` rejects
  `OLD.date_of_birth IS DISTINCT FROM NEW.date_of_birth` when OLD DOB non-null
  or onboarding completed, and rejects clearing/setting a DOB to an under-18
  value. There is no direct client write; `complete_onboarding` writes once.
  **`profile_private` no direct `anon`/`authenticated` `INSERT`/`UPDATE`/
  `DELETE` policy + no grant (Decision A); only trusted `handle_new_user` +
  `complete_onboarding` + `profile_private_dob_guard`; account removal via
  `ON DELETE CASCADE`; `service_role`/migration-owner trusted not client.**
- **`onboarding_completed_at` hardening (`profile_private_dob_guard`, BEFORE
  INSERT OR UPDATE on `profile_private`):**
  (a) reject `onboarding_completed_at IS NOT NULL` if `date_of_birth` is NULL;
  (b) reject `onboarding_completed_at IS NOT NULL` if `NOT
  is_18_plus(NEW.date_of_birth, current_date)` (under-18 per policy);
  (c) **only `complete_onboarding` may set `onboarding_completed_at`.** No
  alternate onboarding path can set it. **Required security properties:**
  - Authenticated `anon`/`authenticated` **cannot directly `INSERT`/`UPDATE`
    `profile_private`** (no policy + no grant).
  - **No exposed RPC allows clients to set/manipulate onboarding authorization
    context** or `onboarding_completed_at`.
  - **Only the approved trusted onboarding path** (`complete_onboarding`,
    `SECURITY DEFINER`, owned by configured `<MIGRATION_OWNER_ROLE>`, pinned
    `search_path=''`, no client-supplied onboarding context) can set
    `onboarding_completed_at`.
  - `profile_private_dob_guard` (`BEFORE INSERT OR UPDATE`, `SECURITY
    DEFINER`, owner) **validates DOB (NOT NULL; `is_18_plus`; immutable range;
    no under-18; no clock in CHECK) + `onboarding_completed_at` transition**
    (`onboarding_completed_at NOT NULL` rejected if DOB null/under-18; once
    non-null immutable; no `onboarding_completed_at` null→non-null outside
    approved onboarding). `handle_new_user` inserts null.
  - **Service-role behavior explicit:** `service_role` is server-only; not a
    client; `profile_private` has no client policy/grant for `anon`/
    `authenticated`; BUT `service_role` bypasses RLS and has `profile_private`
    privileges; trigger `profile_private_dob_guard` **still fires** for
    `service_role`; **trigger cannot distinguish `complete_onboarding` from
    `service_role` unless enforced**; `service_role` must not set
    `onboarding_completed_at` outside `complete_onboarding`; **not proven.**
  - **Migration-owner behavior explicit:** `<MIGRATION_OWNER_ROLE>` owns
    `profile_private`, `profile_private_dob_guard`, `complete_onboarding`;
    `SECURITY DEFINER`; `FORCE ROW LEVEL SECURITY` off with recorded
    justification; `FORCE ROW LEVEL SECURITY` review; migration owner can
    `set_config`, can `ALTER TABLE … DISABLE TRIGGER`, can bypass RLS; **not a
    client; trigger cannot protect against table-owner disabling triggers;
    not proven; operational controls required.**
  **Transaction-local custom PostgreSQL GUC — NOT unforgeable authorization:**
  A custom PG GUC (e.g. `looply.onboarding_in_progress`) set via
  `set_config(..., true)`/`SET LOCAL` is **not inherently an unforgeable
  authorization capability.** **Do not assume only `complete_onboarding` can
  set a custom GUC.** Custom GUCs are not privilege-controlled; any role able
  to execute `set_config`/`SET` can set a custom key in its own session/transaction;
  trigger reading `current_setting(...)` cannot, from documentation alone,
  prove the setter was `complete_onboarding`. `profile_private_dob_guard`
  cannot rely solely on `current_setting('looply.onboarding_in_progress')`
  as authorization. **No new authorization mechanism is invented**; any
  proposed GUC-based implementation must document ownership/privileges/
  trust-boundary + **prove untrusted callers cannot bypass** intended
  authorization + prove cannot set/manipulate onboarding context + prove
  `profile_private` cannot be written by untrusted + prove no exposed RPC +
  prove trigger cannot be bypassed; runtime-tested. **Any proposed
  `looply.onboarding_in_progress` marker is defense-in-depth only, NOT sole
  authorization.**
  **Onboarding-authorization classification: `Architecture decision accepted;
  implementation and runtime verification pending.`** Round-8 practical
  client-facing onboarding trust model is accepted; NOT simultaneously
  undecided. Limitations retained:
  `profile_private_dob_guard` cannot prove which `SECURITY DEFINER` RPC
  initiated a write; cannot prove no unintended privileged `SECURITY DEFINER`
  writes onboarding state without implementation + catalog inspection;
  trusted `service_role` requires explicit privilege review; trusted
  migration/database owners are **outside the malicious-client threat model**
  (can `set_config`,`ALTER`,`DISABLE TRIGGER`,`DROP`,`GRANT`,`BYPASSRLS`; not
  claiming PG prevents; `FORCE RLS` not enough); no custom GUC; `PUBLIC`
  `EXECUTE` revoked; `search_path=''`; `pg_proc.proowner`,`pg_auth_members`,
  `pg_default_acl`,`has_function_privilege`,`has_table_privilege`;
  no runtime verification.
  Reliable baseline documented: no client grant + `profile_private_dob_guard`
  DOB + transition checks + no exposed RPC + `complete_onboarding` sole
  *client-callable* writer + `onboarding_completed_at` immutable once set.
  (d) `onboarding_completed_at` once non-null immutable; cannot clear/reset;
  (e) prevents alternate onboarding paths setting timestamp without valid DOB.
  **No circular dependency:** `profile_private_dob_guard` does **not** call
  `private.is_onboarded()`; it uses `OLD.*`, `NEW.*`, `is_18_plus`,
  `onboarding_completed_at`, `is_leap_year`, `birthday_in_year`;
  `private.is_onboarded()` reads `profile_private` + `account_states` +
  `profiles` and is not called by the DOB trigger. `complete_onboarding` calls
  `is_18_plus` directly (not `is_onboarded`, which requires already-onboarded).
- `private.is_onboarded()` cannot treat an underage account as onboarded: it
  requires a present DOB **and** `private.is_18_plus(date_of_birth,
  current_date)`, `onboarding_completed_at`, username/display, active,
  non-deleted. Underage/missing/invalid DOB → false.
- **18th-birthday boundary tests + February-29 tests** documented (testing
  strategy + migration plan); not runtime-tested.
- **Legal review.** Server-side 18+ validation is enforced, but self-declared
  DOB alone is not claimed legally sufficient; public launch requires legal
  review of the age-assurance approach.

Indexes: primary key only.

Retention: deleted with the account. Date of birth is never exposed through
public views, feeds, notifications or moderation responses.

#### 4.1.3 `account_states`

Purpose: separate moderation lifecycle state from public profile data so a user
cannot edit their own suspension state.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `user_id` | `uuid` | Primary key. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `status` | `text` | `NOT NULL DEFAULT 'onboarding'`. One of `onboarding`, `active`, `suspended`, `banned`, `deletion_pending`, `deleted`. |
| `suspended_until` | `timestamptz` | Nullable. `NULL` means indefinite when status is `suspended`. |
| `updated_by` | `uuid` | Nullable. `REFERENCES public.profiles(id) ON DELETE SET NULL`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints:

- Primary key: `user_id`.
- Check on status values.
- Check: `suspended_until IS NULL OR suspended_until > created_at`.

Indexes:

- Primary key on `user_id`.
- Partial index on `(status)` where `status IN ('suspended', 'banned')` for
  moderation queries.

Ownership: platform moderation and system processes. Users may read their own
state but cannot write it.

Retention: deleted with the account. Moderation history is retained separately
in `moderation_actions` without the date of birth.

#### 4.1.4 `user_preferences`

Purpose: per-user presentation and notification choices.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `user_id` | `uuid` | Primary key. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `theme` | `text` | `NOT NULL DEFAULT 'system'`, one of `system`, `light`, `dark`. |
| `language` | `text` | `NOT NULL DEFAULT 'en'`, 2-10 characters. BCP 47 validation belongs in the application layer. |
| `timezone` | `text` | `NOT NULL DEFAULT 'UTC'`, maximum 64 characters. |
| `notify_reactions` | `boolean` | `NOT NULL DEFAULT true`. |
| `notify_comments` | `boolean` | `NOT NULL DEFAULT true`. |
| `notify_follows` | `boolean` | `NOT NULL DEFAULT true`. |
| `notify_communities` | `boolean` | `NOT NULL DEFAULT true`. |
| `notify_challenges` | `boolean` | `NOT NULL DEFAULT true`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints: primary key `user_id`; checks on theme and field lengths.

Indexes: primary key only.

Ownership: the user. Preferences are inserted during onboarding and updated by
the owner. They are not independently deleted; the account cascade removes them.

Retention: deleted with the account.

#### 4.1.5 `user_roles`

Purpose: platform-level authority. Community roles remain in
`community_members` so the two authority models are not mixed.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `user_id` | `uuid` | `NOT NULL`. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `role` | `text` | `NOT NULL`. One of `moderator`, `admin`. |
| `granted_by` | `uuid` | Nullable. `REFERENCES public.profiles(id) ON DELETE SET NULL`. |
| `granted_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |

Keys and constraints:

- Primary key: `(user_id, role)`.
- Check on role values.
- No self-grant path exists: there is no client `INSERT`, `UPDATE` or `DELETE`
  policy. Grants are service-role only.

Indexes:

- Primary key `(user_id, role)`.
- Index on `role` for administrator lists.

Ownership: platform security. Users may read their own roles so the client can
show an official badge, but cannot grant roles.

Retention: deleted with the account. Grants should also be recorded in an
external administrative audit process before launch.

#### 4.1.6 `account_deletion_requests`

Purpose: make account deletion explicit, cancellable during a grace period and
auditable.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `user_id` | `uuid` | Primary key. Retained opaque account reference; intentionally **no foreign key** to `profiles` or `auth.users`. It is not joinable after the profile is removed. |
| `status` | `text` | `NOT NULL DEFAULT 'pending'`. One of `pending`, `cancelled`, `completed`, `failed`. |
| `requested_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `scheduled_for` | `timestamptz` | **NULL.** No `NOT NULL`, no DB default. `CHECK (scheduled_for IS NULL OR scheduled_for > requested_at)`. `request_account_deletion` sets it **only** from an approved operational scheduling policy; **no invented duration; no provisional future value pretended**; if no approved scheduling policy exists, `scheduled_for` is `NULL` (account removal NOT auto-scheduled; `pending`; cancellable; worker not eligible). `scheduled_for` schedules **account removal**, NOT irreversible purge. `scheduled_for` source + account-removal scheduling duration is an **explicitly unresolved operational decision; migration for auto-scheduled account removal is BLOCKED** until approved; no irreversible purge until approved retention and external legal-hold procedures exist. |
| `cancelled_at` | `timestamptz` | Nullable. |
| `completed_at` | `timestamptz` | Nullable. |
| `reason` | `text` | Nullable, maximum 500 characters. This is optional user-supplied text and should not be used for identity verification. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints:

- Primary key: `user_id`. At most one deletion workflow row exists per account.
- Check on status values.
- Check: `scheduled_for IS NULL OR scheduled_for > requested_at`.
- Check: `completed_at IS NULL OR completed_at >= requested_at`.
- Check: `cancelled_at IS NULL OR cancelled_at >= requested_at`.
- No foreign key is deliberate. A cascade from the profile would destroy the
  compliance record at the exact moment the account is deleted. The row contains
  only an opaque UUID, workflow status and timestamps; it does not retain
  username, display name, email, date of birth or content.

Indexes:

- Primary key.
- Partial index on `(scheduled_for)` where `status = 'pending'`. **Preserves
  ordering; worker also requires `scheduled_for IS NOT NULL AND scheduled_for
  <= now()`; implies no unapproved purge deadline**; `scheduled_for` NULL
  pending not worker-eligible; no irreversible purge until approved retention
  and external legal-hold procedures exist.
- Index on `(status, updated_at)`. **Preserves ordering for retention review;
  implies no purge schedule**; no irreversible purge until approved retention
  and external legal-hold procedures exist.

Ownership: the user may request deletion and cancel a pending request through
RPCs. The row is never edited directly by the client. The service role creates,
cancels, completes or fails it. After the profile is deleted, only service-role
retention processing can read the retained row.

**Scheduling vs retaining vs purging (H-N4; three distinct concepts):**
(a) `scheduled_for` schedules **account removal** (worker may act), NOT purge;
(b) after account removal, `account_deletion_requests` minimal row is **retained**
   provisionally; (c) **irreversible purge** of any retained content/moderation/
   audit data is **separate** and only after **approved retention + external
   legal-hold procedures exist**; canonical no-purge; no invented retention.

Lifecycle (no invented duration; no pretended provisional future value):

1. `request_account_deletion()` inserts or reactivates a `pending` row; sets
   `scheduled_for` **only** if an approved operational scheduling policy
   supplies it (concrete `scheduled_for > requested_at`); otherwise
   `scheduled_for=NULL` (not auto-scheduled); changes account state to
   `deletion_pending`. **scheduling duration + source explicitly unresolved;
   migration for auto-scheduled account removal blocked.** No irreversible
   purge scheduled.
2. `cancel_account_deletion()` changes a `pending` row (not yet worker-acted,
   and not already `completed`) to `cancelled`, records `cancelled_at`, clears/
   leaves `scheduled_for` (`scheduled_for IS NULL OR > requested_at`), and
   restores account state under documented conditions; retained request row not
   deleted; cancellation only `pending`.
3. Worker eligibility: `status='pending' AND scheduled_for IS NOT NULL AND
   scheduled_for <= now()`. The server-side worker performs account removal
   (removes auth identity; anonymises retained content; removes ownership;
   applies FK cascades; preserves `moderation_actions`/reports + snapshots;
   sole-admin blocks; retries) then sets `completed_at` + `status='completed'`,
   or `failed`. `scheduled_for` is **nullable; NOT NULL not required**;
   `scheduled_for IS NULL` pending rows not worker-eligible.
4. **Account removal ≠ irreversible data purge.** A retention job would purge
   `cancelled`/`completed` minimal rows (and any retained content) only after
   **approved retention + external legal-hold procedures exist**; no definitive
   schedule; no invented retention; canonical no-purge; consult external hold.

Retention: retain completed and cancelled requests for a **provisional** period
(duration not finalised; no invented retention period) for compliance evidence;
**no irreversible purge until approved retention and external legal-hold
procedures exist.** The record is intentionally decoupled from the profile so
it survives account deletion. Legal-hold handling remains an unresolved
legal-policy question; any retention job must consult the approved external
legal-hold procedure before deleting a row. No legal-hold table, column, flag
or RPC is defined by this design.

### 4.2 Social graph and safety

#### 4.2.1 `blocks`

Purpose: directed blocking with mutual visibility effects.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `blocker_id` | `uuid` | `NOT NULL`. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `blocked_id` | `uuid` | `NOT NULL`. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |

Keys and constraints:

- Primary key: `(blocker_id, blocked_id)`.
- Check: `blocker_id <> blocked_id`.

Indexes:

- Primary key `(blocker_id, blocked_id)` supports "who I blocked".
- Index on `(blocked_id, blocker_id)` supports reverse checks and the block
  helper function.

Ownership: the blocker. The blocked user cannot read the row. A security-definer
helper reads both directions to apply mutual hiding without exposing who blocked
whom.

Retention: block rows remain stored during suspension, banning and other temporary
account-state changes. The blocker may manually unblock at any time (self-delete
policy, migration 0014; `blocks_delete_own` preserved). Rows are removed only when
either account/profile is deleted, via the existing FK cascades. On block insertion,
the migration 0012 block-cleanup trigger removes existing follow edges and relevant
notifications between the two accounts; this cleanup is block-action behavior only
(not account-ban behavior).

#### 4.2.2 `follows`

Purpose: directed following graph used by the home feed and follower counts.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `follower_id` | `uuid` | `NOT NULL`. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `following_id` | `uuid` | `NOT NULL`. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |

Keys and constraints:

- Primary key: `(follower_id, following_id)`, which prevents duplicate follows.
- Check: `follower_id <> following_id`.
- Follow creation (migration 0014 policy + 0011 helpers) requires both follower and
  target to be active and onboarded, neither account to have blocked the other, and
  no self-follow. The current approved `private.is_onboarded()` helper checks the current user. The exact mechanism for checking the target account's onboarding status is unresolved. Target onboarding enforcement must be designed in Migration 0011 and receive explicit founder approval before implementation. A possible Migration 0012 defensive trigger for invalid follow inserts is a design option that requires explicit approval, not an established implementation decision.

Indexes:

- Primary key `(follower_id, following_id)` supports "who I follow" and the
  following-feed lookup.
- Index on `(following_id, created_at DESC)` supports follower counts and
  reverse lookups.

Ownership: the follower creates and deletes the edge. Follow rows remain stored
during temporary account-state changes (including suspension and ban); account ban
does not delete follow edges. Actual account/profile deletion removes follow rows
through existing FK cascades.

Visibility (distinct concepts): stored follow rows are data records. Participant
follow-list reads (0014/0011) hide relationships while either participant is
inactive (suspended, banned, deletion_pending, deleted, or otherwise not active).
Public follower/following counts are exposed only through the approved aggregate RPC
(migration 0013) and exclude inactive accounts. If an account is legitimately
reinstated and becomes active/onboarded again, retained relationships may become
visible again when both participants are eligible. Feed-post visibility remains
governed by separate content-visibility/moderation rules; do not infer feed-post
visibility from follow-row retention.

#### 4.2.3 `reports`

Purpose: user reports against users, posts, comments, communities and
challenges.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `reporter_id` | `uuid` | Nullable. `REFERENCES public.profiles(id) ON DELETE SET NULL`. |
| `target_type` | `text` | `NOT NULL`. One of `user`, `post`, `comment`, `community`, `challenge`. |
| `target_id` | `uuid` | `NOT NULL`. Immutable logical reference to the reported object. |
| `community_id` | `uuid` | Nullable. `REFERENCES public.communities(id) ON DELETE SET NULL`. Scope for community moderators. |
| `reason` | `text` | `NOT NULL`. One of `spam`, `harassment`, `hate`, `violence`, `sexual_content`, `self_harm`, `misinformation`, `impersonation`, `other`. |
| `details` | `text` | Nullable, maximum 2000 characters. |
| `status` | `text` | `NOT NULL DEFAULT 'open'`. One of `open`, `triaged`, `resolved`, `dismissed`. |
| `assigned_to` | `uuid` | Nullable. `REFERENCES public.profiles(id) ON DELETE SET NULL`. |
| `resolved_by` | `uuid` | Nullable. `REFERENCES public.profiles(id) ON DELETE SET NULL`. |
| `resolved_at` | `timestamptz` | Nullable. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints:

- Primary key: `id`.
- Check on `target_type`, `reason` and `status`.
- Check: `NOT (target_type = 'user' AND target_id = reporter_id)`.
- Check: `resolved_at IS NULL OR resolved_at >= created_at`.
- `target_type`/`target_id` intentionally have no foreign key. Reports must
  survive deletion of the reported object and must remain immutable evidence.
  The `create_report` RPC validates that the target exists and is visible before
  insert. The `target_type` and `target_id` pair is the stable audit snapshot.
- `community_id` is derived by the RPC from the target and is used only for
  community moderation scoping. It is null for user reports and for global
  content.
- `details` is free text supplied by the reporter and may contain personal data
  or reporter-identifying information. It is not a safe place for identity
  verification. The platform queue may show it to platform moderators; the
  community queue RPC omits it unless a future product decision explicitly
  approves a separately redacted view. The documents do not promise automatic PII
  removal from free text.

Indexes:

- Primary key.
- Partial unique index on `(reporter_id, target_type, target_id)` where
  `status IN ('open', 'triaged')` to stop duplicate active reports by the same
  reporter against the same target.
- Partial index on `(status, created_at)` where `status IN ('open', 'triaged')`
  for the moderation queue.
- Index on `(target_type, target_id)` for target history.
- Index on `(community_id, status, created_at)` for community queues.
- Index on `(assigned_to, status)` for moderator workload.
- Retention index on `(resolved_at)` where `resolved_at IS NOT NULL`. **Necessary
  index preserved; no unapproved purge deadline implied.** It supports
  retention review/future approved purge only; provisional retention; no
  irreversible purge until approved retention and external legal-hold
  procedures exist; this closes the missing `reports.resolved_at` index finding.

Ownership: the reporter can read their own reports. Platform moderators can read
all reports. Community moderators receive a redacted queue through an RPC that
does not expose reporter identity. No client may update or delete a report;
moderator state changes happen through RPCs and create `moderation_actions`.

Retention: **provisional** retention after resolution; no invented retention
period; not finalised without legal review; no irreversible purge until approved
retention and external legal-hold procedures exist. Reporter identity is set to
null on account deletion while the safety record remains. Target identifiers
remain as a non-joinable snapshot. Evidence is preserved securely.

#### 4.2.4 `moderation_actions`

Purpose: append-only audit of moderation decisions and sensitive access.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `actor_id` | `uuid` | Nullable. `REFERENCES public.profiles(id) ON DELETE SET NULL`. |
| `actor_role` | `text` | `NOT NULL`. One of `moderator`, `admin`, `system`. Snapshot of authority at action time. |
| `scope` | `text` | `NOT NULL`. One of `platform`, `community`, `system`. |
| `community_id` | `uuid` | Nullable. `REFERENCES public.communities(id) ON DELETE SET NULL`. Set for a live community-scoped action; cleared when the community is hard-deleted. |
| `community_id_snapshot` | `uuid` | Nullable. Immutable former community id for community-scoped actions. Required for `scope = 'community'`; it survives `community_id` being set to null. |
| `community_name_snapshot` | `text` | Nullable, maximum 80 characters. Immutable former community name at action time. Required for `scope = 'community'`; it survives community deletion. |
| `action` | `text` | `NOT NULL`. One of `warn_user`, `remove_post`, `remove_comment`, `suspend_user`, `ban_user`, `unban_user`, `restore_content`, `dismiss_report`, `resolve_report`, `community_ban`, `community_unban`, `community_remove`, `community_role_change`, `disqualify_participation`, `close_poll`, `resolve_post_author`, `other`. |
| `target_type` | `text` | `NOT NULL`. One of `user`, `post`, `comment`, `community`, `challenge`, `poll`, `report`, `none`. |
| `target_id` | `uuid` | Nullable. Null only when `target_type = 'none'`. Immutable logical reference. |
| `report_id` | `uuid` | Nullable. `REFERENCES public.reports(id) ON DELETE SET NULL`. |
| `reason_code` | `text` | `NOT NULL`, maximum 80 characters. |
| `notes` | `text` | Nullable, maximum 4000 characters. Internal only. |
| `reverses_action_id` | `uuid` | Nullable. `REFERENCES public.moderation_actions(id) ON DELETE SET NULL`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |

Keys and constraints:

- Primary key: `id`.
- Check on `actor_role`, `scope`, `action` and `target_type`.
- Check: `(target_type = 'none' AND target_id IS NULL) OR (target_type <> 'none'
  AND target_id IS NOT NULL)`.
- Check: `scope <> 'community' OR
  (community_id_snapshot IS NOT NULL AND community_name_snapshot IS NOT NULL)`.
  This permits `community_id` to become null after the community is deleted while
  preserving the required community audit identity.
- Check: `community_id IS NULL OR community_id_snapshot IS NULL OR
  community_id = community_id_snapshot`. A live reference may not disagree with
  the snapshot.
- Check: `scope = 'community' OR
  (community_id IS NULL AND community_id_snapshot IS NULL AND
  community_name_snapshot IS NULL)`.
- `community_id_snapshot` and `community_name_snapshot` are immutable after
  insert. The append-only policy rejects updates and deletes; a trigger also
  enforces immutability for trusted write paths.
- `moderation_actions_immutable()` permits exactly four FK-driven transitions:
  `community_id`, `actor_id`, `report_id` and `reverses_action_id` from non-null
  to null. Each is permitted only when OLD is non-null, NEW is null, the
  referenced row no longer exists, and every other column — including both
  community snapshots — is unchanged. All other UPDATEs and all direct DELETEs
  are rejected.
- `target_type`/`target_id` have no foreign key so audit rows survive deletion of
  the affected object. Writes are validated by the moderation RPCs.
- `notes` may contain personal data. It must be written by trained moderators and
  covered by retention policy. It is never returned to community moderators.
- The community snapshot is copied by the moderation RPC inside the same
  transaction as the action. It is not accepted from the client.

Indexes:

- Primary key.
- Index on `(created_at DESC)` for the audit log.
- Index on `(target_type, target_id)` for target history.
- Index on `(actor_id, created_at DESC)` for actor history.
- Index on `(community_id, created_at DESC)` for live community audit.
- Index on `(community_id_snapshot, created_at DESC)` for retained community
  audit after deletion.
- Index on `(report_id)`.

Ownership: platform moderation. Community-scoped actions may be written by
community moderators through RPCs, but only platform moderators may read the
full table directly. Community moderators see their own community audit through a
redacted RPC. The input RPC copies `community_id_snapshot` and
`community_name_snapshot` from the live community in the same transaction; these
columns are not client-supplied.

Retention: append-only; **provisional** minimum retention recorded; no invented
retention period; **audit retention duration is not finalised without legal
review** and no irreversible purge until approved retention and external
legal-hold procedures exist. No client update or delete. Reversal is a new row
referencing the original. Actor identity is set to null on account deletion;
`actor_role` remains. When a community is hard-deleted, the `community_id`
foreign key becomes null but the snapshot preserves the former community
identifier and name. The exact community-audit retention duration remains an
unresolved product/compliance decision.

### 4.3 Communities

#### 4.3.1 `communities`

Purpose: community identity, visibility and join policy.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `slug` | `text` | `NOT NULL`. **Lower-case ASCII `^[a-z0-9][a-z0-9-]{2,49}$`.** Case-insensitive uniqueness via **functional unique `(pg_catalog.lower(slug))`.** Match `pg_catalog.lower(slug)=pg_catalog.lower(input)`. No Unicode/normalization. Not `citext`. `slug` not client-editable. |
| `name` | `text` | `NOT NULL`, trimmed length 2-80. |
| `description` | `text` | Nullable, maximum 2000 characters. |
| `avatar_url` | `text` | Nullable, HTTPS URL, maximum 2048 characters. |
| `cover_url` | `text` | Nullable, HTTPS URL, maximum 2048 characters. |
| `visibility` | `text` | `NOT NULL DEFAULT 'public'`. One of `public`, `members_only`. |
| `join_policy` | `text` | `NOT NULL DEFAULT 'open'`. One of `open`, `request`. |
| `created_by` | `uuid` | Nullable. `REFERENCES public.profiles(id) ON DELETE SET NULL`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |
| `deleted_at` | `timestamptz` | Nullable soft-delete marker. |

Keys and constraints:

- Primary key: `id`.
- **Functional unique `(pg_catalog.lower(slug))`.** (Not a plain `UNIQUE slug`.)
- Checks: slug format; reserved slugs and prefixes (`looply`, `admin`, `support`,
  `official`, `staff`, `moderator` and their `_`/`-` variants); name and
  description length; HTTPS media URLs; visibility and join-policy values;
  `deleted_at IS NULL OR deleted_at >= created_at`.

Indexes:

- Primary key.
- **Functional unique `(pg_catalog.lower(slug))`.**
- Partial index on `(created_at DESC)` where `deleted_at IS NULL` for discovery.
- Deferred search index: `pg_trgm` GIN on `name` is not created in the MVP;
  discovery is **exact `pg_catalog.lower(slug)` match / slug lookup only**.

**Approved visibility decision (frozen):** public discovery exposes only
community `name` and `slug` for every live community, including members-only
ones. `private.can_view_community` remains the separate **content** rule
(public or active member); discovery does not grant content access. Detailed
`description`, `avatar_url`, `cover_url`, `visibility`, `join_policy`, rules and
member count are restricted to active members and authorized
community/platform moderators through `private.can_view_community_details`.
There is **no table-level `SELECT` grant** on `communities` for `authenticated`
if it would expose private columns; only the column-level `SELECT (name, slug)`
grant is applied in 0015. `id` is not granted for public discovery. Detailed
fields are read through `public.get_community_details`, which checks the details
helper and returns no private metadata to unauthorized callers. Join validation
remains independent through `private.can_join_community`, so an eligible
non-member can join without reading private metadata and without any `SELECT`
grant on `id`; the community reference is resolved server-side with definer
rights.

Ownership: community admins manage metadata and role transfers. `created_by` is a
historical record only; the creator has no permanent privilege after losing the
required admin role. Platform administrators may archive; hard deletion is
not an unapproved operation and no irreversible purge until approved retention
and external legal-hold procedures exist.

Retention: provisional soft-delete, during which content is hidden and the
community can be restored by platform administrators; no irreversible purge
until approved retention and external legal-hold procedures exist. Hard
deletion cascades community content; no irreversible purge until approved
retention and external legal-hold procedures exist. A community under an
unresolved moderation action or an externally approved legal hold must not be
hard-deleted; no in-database hold flag is defined for this purpose.

**Community UUID visibility (CB1).** `communities.id` is **not granted** for
public discovery; no table-level `SELECT` on `communities`; only `SELECT
(name, slug)`. **`communities.id` inaccessible to public discovery.** BUT
`community_members.community_id` is `SELECT`-granted under `community_members`
RLS to authorized member/moderator (`community_members` policy); an authorized
member/moderator can read own/their `community_members.community_id`. **Not a
discovery mechanism**; does not weaken metadata privacy; joining needs only
`p_slug`. `join_community(p_slug)` accepts public slug, resolves UUID
internally; never exposes UUID in discovery/errors. Any RPC accepting a
community UUID (`get_community_details(p_community_id)`,
`get_community_member_count(p_community_id)`, `moderate_post`, `create_post`,
`join_challenge`, `set_community_member_*`, …) **separately enforces
authorization + metadata-visibility** (`can_view_community`,
`can_view_community_details`, `can_join_community`, `is_community_admin`,
`is_community_moderator`, `can_moderate_post`, `can_view_challenge`, uniform
`community_not_available`/`community_details_not_available`/`target_not_available`;
no UUID leak; non-member can't call detail RPC; `can_join_community` definer
without `SELECT`).

##### 4.3.1.1 Community-row locking strategy

See §2.2.1 (honest PostgreSQL analysis + per-operation matrix §2.2.1.1).
**Conceptual target**, NOT proof of deadlock freedom: community-scoped writes
attempt `public.communities` `FOR UPDATE` first with order `communities` ->
`posts` -> `community_members` (content) or `communities` -> `community_members`
(membership-only). `join_community`, anonymous-post creation,
`posts_anonymous_community_guard`, `community_visibility_anonymous_guard`,
`set_community_member_role`, `set_community_member_status`,
`community_member_guard`, `community_created_add_admin`, `moderate_post`
restoration share this. **BUT** PostgreSQL locks target rows before `BEFORE`
triggers; raw self-leave `community_members_delete_self` locks
`community_members` before `community_member_guard` locks `communities`
(`community_members`→`communities`, not proven same order); FK `FOR KEY_SHARE`
on `communities`; parent-delete cascades; multiple triggers; `READ COMMITTED`
snapshot vs lock; ABBA possible; retries; **no claim `community_members` never
locked before `communities`.** Unresolved concurrency requirement + runtime
two-session tests.

#### 4.3.2 `community_members`

Purpose: membership, community roles and community-level bans.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `community_id` | `uuid` | `NOT NULL`. `REFERENCES public.communities(id) ON DELETE CASCADE`. |
| `user_id` | `uuid` | `NOT NULL`. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `role` | `text` | `NOT NULL DEFAULT 'member'`. One of `member`, `moderator`, `admin`. |
| `status` | `text` | `NOT NULL DEFAULT 'active'`. One of `pending`, `active`, `banned`, `left`. |
| `joined_at` | `timestamptz` | Nullable. Set when status becomes active. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints:

- Primary key: `(community_id, user_id)`, which prevents duplicate memberships.
- Check on `role` and `status`.
- Check: `joined_at IS NULL OR joined_at >= created_at`.
- A trigger prevents removing or demoting the last active admin of a community.
  The trigger allows membership rows deleted by a parent-community hard-delete
  cascade; see §7.4.
- A trigger prevents ordinary members from changing their own role; role and
  status changes are performed by community admins or moderators through the
  documented RPCs. Community moderators cannot promote themselves or unban
  themselves or an admin; unbans require an admin.
- A community-creation trigger inserts the creator as an active admin; that is a
  historical record, not a permanent privilege. Role transfer is managed by
  community admins through `set_community_member_role`. The last active admin
  cannot be deleted, demoted, banned or removed unless a safe transfer to another
  admin or an approved archival procedure completes first; the only automatic
  exception is the parent-community hard-delete cascade.
- Community roles never grant platform moderator privileges. Platform authority
  exists only in `user_roles` with no client write path (§4.1.5).
- **Joining is exclusively through `public.join_community(p_slug)`.** There is
  **no direct client `INSERT` policy** on `community_members`; the unsupported
  direct self-service INSERT path is removed. `join_community` is `SECURITY
  DEFINER`, `SET search_path = ''`, authenticated-only, derives the caller from
  `auth.uid()`, resolves the community UUID internally from `p_slug`
  (**case-insensitive `pg_catalog.lower(slug)=pg_catalog.lower(p_slug)`, `text`, `search_path=''`, non-deleted; `pg_catalog.lower(slug)` index used**) and **never exposes the community
  UUID through discovery or error responses**. It validates community
  availability, join policy, account state, onboarding and bans via
  `private.can_join_community`, locks the `communities` row `FOR UPDATE`
  (community-row lock; order `communities` -> `community_members`; reused by
  `posts_anonymous_community_guard`, anonymous-post creation and the
  `community_visibility_anonymous_guard`, so joins, anonymous-post creation and
  visibility changes serialize; exact lock semantics + recheck in §2.2.1),
  inserts a first membership or safely reactivates an existing `status='left'`
  row in place, and is safe for concurrent joins (community-row lock + PK
  `(community_id, user_id)` + `ON CONFLICT … DO UPDATE … WHERE status='left'`
  on a `left` row; never inserts a duplicate; **see §4.3.2.1 exact conflict
  behavior**). Join policy maps to requested status: `open` -> `active`;
  `request` -> `pending`. It **never reactivates `status='banned'`**, never
  bypasses moderation restrictions, never erases moderation history/audit or
  pending reports, preserves last-administrator protections, and returns uniform
  `community_not_available` where appropriate. Only the community-creation
  trigger inserts a first `admin` (with definer rights, bypassing insert
  policy). `private.can_join_community(community, requested_status)` remains a
  separate definer boolean validation helper, independent of
  `private.can_view_community_details`, used inside `join_community`; it returns
  no metadata and no UUID. `id` is not granted for discovery (§4.3.1).
- **Reactivation of `status='left'`.** A manager-retained `left` row (and any
  retained `left` row) is set back to `active` (or `pending` per join policy) in
  place by `join_community`, never duplicated; **rejoin restores
  `role='member'`, never a previously elevated `moderator`/`admin` role**
  (§4.3.2.1). `status='banned'` rows are not reactivated. `community_members`
  has no client `UPDATE` policy; all reactivation happens inside
  `join_community` / audited `set_community_member_status`.

##### 4.3.2.1 `join_community` conflict behavior and role preservation

Exact intended `public.join_community(p_slug)` membership write. Conflict target
remains **`(community_id, user_id)`** (PK). The write is a single
`INSERT ... ON CONFLICT` inside the `communities FOR UPDATE` community-row
lock. **No direct client `INSERT`/`UPDATE`; no SQL migration is created here;
this is design intent, not runtime-verified.**

```text
INSERT INTO public.community_members (community_id, user_id, role, status, joined_at, created_at, updated_at)
VALUES (<resolved_community_id>, auth.uid(), 'member', <resolved_status>, now(), now(), now())
ON CONFLICT (community_id, user_id) DO UPDATE
   SET status       = <resolved_status>,   -- recomputed under lock from join_policy; 'active' or 'pending'
       joined_at    = CASE WHEN community_members.status = 'left' THEN now() ELSE community_members.joined_at END,
       updated_at   = now()
 WHERE community_members.status = 'left';   -- conflict-update predicate
```

- **Conflict-update predicate:** `WHERE community_members.status = 'left'`.
  `ON CONFLICT` only fires `DO UPDATE` when an existing row has `status='left'`;
  every other existing status (`active`, `pending`, `banned`) does **not** match
  and cannot be updated by this statement. `ON CONFLICT DO NOTHING` is not used;
  a matched conflict is a reactivation, not a silent skip. This predicate is a
  documented design requirement in addition to `community_member_guard`; safety
  does **not** rely on an undocumented trigger alone.
- **Updatable columns on reactivation (only columns that exist in the schema):**
  `status`, `joined_at`, `updated_at`. `joined_at` set to reactivation time for
  a `left`→`active`/`pending` transition. **Never** updates `community_id`
  (PK/FK, immutable), `user_id` (PK, immutable), `role`, `created_at`, or any
  audit/moderation field; **`role` is never written by `ON CONFLICT`**;
  `moderation_actions`, pending `reports`, `community_id_snapshot`,
  `community_name_snapshot`, `actor_id`, etc. are never touched; no history is
  erased; no `moderation_actions` row is created or reversed by rejoin.
- **Retained `left` row's previous role.** A retained `left` row **keeps its
  `role`** unless corrected; it is **not** harmlessly assumed. But reactivation
  **must not accidentally restore a previously elevated `moderator`/`admin`
  role.** Because `role` is never updated by `ON CONFLICT`, a retained-`left`
  elevated row would otherwise reactivate elevated. **Safe handling:**
  (a) manager-initiated removal that retains `left`
  (`set_community_member_status`, audited `community_remove`) **resets `role`
  to `'member'`** in the same audited transaction (separate `community_remove`
  action; last-admin protected; cannot remove/ban last active admin; retained
  `left` then `role='member'`);
  (b) **rejoin via `join_community` restores `role='member'`, never a previously
  elevated role**; retained-`left` `role='member'` rows reactivate as `member`.
  (c) `community_member_guard` validates transitions and prevents illegal
  role/status changes; an anomalous retained-`left` `role <> 'member'` is not
  silently honored. Because `ON CONFLICT` never sets `role`, the **`BEFORE
  UPDATE` `community_member_guard`** must **reject reactivating `left`→`active`
  /`pending` when `role <> 'member'`** (uniform `community_not_available`);
  this complements `ON CONFLICT … WHERE community_members.status='left'` and is
  not the sole safeguard.
  (d) **Anomalous stale elevated retained-`left` handling (Round 8 Decision B;
  NO `repair_retained_left_role` RPC in MVP; no new RPC; no caller-id GUC):**
  retained-`left` should already be `member`; if data contains a retained-`left`
  row `status='left' AND role<>'member'`, `join_community` **fails closed**
  (`community_not_available`); no reactivation; **no automatic role
  normalization; no silent; `ON CONFLICT … WHERE status='left'` doesn't set
  `role`; ordinary clients cannot normalize; no automatic reactivation; no
  automatic unbanning; `community_member_guard` rejects elevated reactivation
  + `set_community_member_role` active-only + `set_community_member_status`
  can't silently normalize retained-`left`.**
  **Exceptional repair = trusted approved audited maintenance, NOT an app RPC:**
  only **trusted infrastructure operator** (trusted migration/object owner OR
  trusted backend/service under **explicit approval**, NOT ordinary client,
  NOT untrusted, NOT client-callable `SECURITY DEFINER`, NOT `service_role`
  mobile; no `DISABLE TRIGGER`); **approved change request; reason; review;
  least-privilege; `pg_proc.proowner`; `pg_auth_members`; no `SET ROLE`; no
  `DISABLE TRIGGER`.**
  **Operational procedure (conceptual; no invented RPC; needs approval):**
  1. trusted operator; approved; inspect actual `status='left' AND
  role<>'member'`, community, user, history; confirm not last-admin-loss.
  2. **atomic single transaction:** `communities FOR UPDATE`; `community_member_guard`;
  recheck `status='left' AND role<>'member'`; lock target; **`role='member'`;
  `status` stays `left`; no reactivation/unban/pending; no `community_id`/
  `user_id`/`created_at`/`joined_at`; no other field; `set_updated_at`.**
  3. **insert append-only `moderation_actions community_role_change` + immutable
  `community_id_snapshot` + `community_name_snapshot` + actor + target + reason
  + action in SAME transaction; audit failure rolls back; no partial; no
  reversal; not erased; no history/pending cleared; no client audit edit.**
  4. `moderation_actions_immutable`; external audit.
  5. **membership remains `status='left'`.**
  6. **subsequent valid `join_community(p_slug)`** (`can_join_community`;
  `role='member'`; `left`→active/pending; not `banned`; last-admin; rechecks;
  `community_member_guard`) reactivates.
  **Audit history cannot be erased through application access.**
  **last-admin preserved.** `community_member_guard` **cannot reliably identify
  calling RPC; cannot prove only trusted maintenance; unresolved.**
  **`set_community_member_role` active-member only; NOT used for `left`.**
  **Concurrency NOT proven; runtime** (`community_member_guard`,`set_community_member_role`,`set_community_member_status`,`join_community`,`community_remove`,community delete,account delete,`ON CONFLICT`,`ON DELETE CASCADE`,`FOR KEY_SHARE`,`READ COMMITTED`,`communities FOR UPDATE`,recheck,ABBA,retry).
  **What needs approval:** trusted-operator + approved-maintenance policy; `service_role`/owner scope; no `DISABLE TRIGGER`; atomic txn; `community_role_change`; snapshots; actor/reason; two-person; audit retention; retained-left anomaly source; last-admin; `pg_proc.proowner`.
- **No stale-role leak:** self-leave **deletes** the row (`role` gone); retained
  `left` is `member`; `community_created_add_admin` only at creation; no
  permanent creator privilege.
- **`set_community_member_status` interaction:** `set_community_member_status`
  (`community_remove`→`left`, `community_ban`, `community_unban`,
  `community_remove`) cannot remove/ban last active admin; cannot set `role`
  (role changes only via `set_community_member_role`, audited); cannot reactivate
  `banned`; `community_member_guard` validates transitions.
- **Existing-row status behavior in `join_community`:**
  - `status='left'` → reactivate in place; `open`→`active`, `request`→`pending`;
    `role='member'`; `community_member_guard` + `can_join_community` recheck;
    not duplicated.
  - `status='active'` → already active. **Idempotent no-op**; `community_not_available`
    not needed; returns safe result; `ON CONFLICT` predicate `WHERE status='left'`
    not matched; `role`/`joined_at` not changed; no duplicate; no audit reversal;
    no error leak. (A user cannot gain anything; no role change.)
  - `status='pending'` → already pending. **Idempotent no-op** on a `request`
    community; no duplicate; no role change; no status change to `active`;
    no metadata leak; `requested_status` consistent check still applies;
    **duplicate-pending is not an error**; concurrent repeat returns same safe
    result; no `community_not_available` for already-pending (uniform error
    only for ineligible/banned/deleted/missing).
  - `status='banned'` → **`community_not_available`; never reactivated; never
    cleared; `ON CONFLICT` `WHERE status='left'` not matched; `can_join_community`
    false; `community_member_guard` rejects; ban/audit retained; unban only via
    audited admin `set_community_member_status` (`community_unban`).**
- **Concurrent joins:** two concurrent `join_community(p_slug)` for same
  `(community_id,user_id)` serialize on `communities FOR UPDATE`; PK
  `(community_id,user_id)` final guard; `ON CONFLICT WHERE status='left'`
  rechecked under lock; one inserts first `member`, other reactivates/no-ops;
  no duplicate; **not proven deadlock-free here; runtime two-session test
  required (§2.2.1).**
- **`can_join_community` already-active/already-pending (explicit):** see §7.1.
- **Uniform error:** unknown slug, deleted community, ineligible, inactive,
  underage/not-onboarded, banned, missing → `community_not_available`; no UUID;
  no private metadata; no denial reason. Repeated safe idempotent joins are not
  distinguishable into metadata leaks.
- Ordinary members leave by deleting their own membership row
  (`community_members_delete_self`, self-only, last-admin-guarded). That is a
  separate self-service path, not a manager status change. Manager-initiated
  removal uses `set_community_member_status` and records an audit action; it may
  retain a `left` row for the documented moderation window.

Indexes:

- Primary key `(community_id, user_id)` supports membership checks.
- Index on `(user_id, status)` for "my communities".
- Partial index on `(community_id, role)` where `status = 'active'` for
  administrator checks.
- Partial index on `(community_id, status)` where `status = 'active'` for member
  counts.

Ownership: the member owns their row for joining and self-leaving. Community
admins and moderators manage roles and statuses only through
`set_community_member_role` and `set_community_member_status`; those RPCs write
`moderation_actions` rows. There is no direct client manager UPDATE or DELETE
policy. Platform moderators may intervene through audited platform actions.

Retention: membership rows are deleted when the account or community is deleted.
A self-leave deletes the row immediately. A manager-recorded removal may set
`status = 'left'` and retain that row for a provisional moderation window
(`community_remove` resets `role` to `'member'`; retained `left` not elevated);
no irreversible purge until approved retention and external legal-hold
procedures exist. Banned rows are retained while the ban is in effect. The provisional `left` window does not
apply to self-leave, because no row remains.

Rejoin: a self-leave creates a fresh row on the next `join_community`. A
manager-retained `left` row is reactivated in place by `join_community`, never
duplicated. Rejoin is rejected while `status = 'banned'`; it never clears a
ban, a moderation action or a pending report, and `private.can_join_community`
rechecks onboarded/active state, ban status and join eligibility. A community
moderator cannot unban themselves; unbans require an admin through the audited
status RPC.

#### 4.3.3 `community_rules`

Purpose: ordered, displayable community rules.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `community_id` | `uuid` | `NOT NULL`. `REFERENCES public.communities(id) ON DELETE CASCADE`. |
| `position` | `integer` | `NOT NULL`, between 1 and 50. |
| `title` | `text` | `NOT NULL`, trimmed length 1-120. |
| `body` | `text` | Nullable, maximum 2000 characters. |
| `created_by` | `uuid` | Nullable. `REFERENCES public.profiles(id) ON DELETE SET NULL`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints:

- Primary key: `id`.
- Unique: `(community_id, position)`.
- Checks on position and lengths.

Indexes:

- Primary key.
- Unique index on `(community_id, position)`.

Ownership: community admins create, reorder and edit rules. Moderators may read
them but cannot edit them unless they are also admins.

Retention: deleted with the community.

### 4.4 Content

#### 4.4.1 `posts`

Purpose: text and poll posts, either global or community-scoped.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `community_id` | `uuid` | Nullable. `REFERENCES public.communities(id) ON DELETE CASCADE`. Null means global feed. |
| `author_id` | `uuid` | Nullable. `REFERENCES public.profiles(id) ON DELETE SET NULL`. Display author. Null for anonymous posts and for deleted authors. |
| `is_anonymous` | `boolean` | `NOT NULL DEFAULT false`. Immutable after insert. |
| `post_type` | `text` | `NOT NULL DEFAULT 'text'`. One of `text`, `poll`. Immutable after insert. |
| `content` | `text` | Nullable for polls; required and non-empty for text posts. Maximum 5000 characters. |
| `status` | `text` | `NOT NULL DEFAULT 'published'`. One of `published`, `hidden`, `removed`, `deleted`. |
| `published_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `edited_at` | `timestamptz` | Nullable. Set by trigger on content edit. |
| `deleted_at` | `timestamptz` | Nullable. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints:

- Primary key: `id`.
- Check on `post_type` and `status`.
- Check: `char_length(COALESCE(content, '')) <= 5000`.
- Check: `post_type = 'poll' OR (content IS NOT NULL AND btrim(content) <> '')`.
- Check: `NOT is_anonymous OR author_id IS NULL`.
- **Approved anonymous-scope decision:** an anonymous post is allowed only in a
  community with `visibility = 'public'`. Anonymous posts in `members_only`
  communities are rejected. A global-feed post (`community_id IS NULL`) is not
  "in a public community", so anonymous global posts are rejected; anonymous
  publishing requires a public community. Anonymous publishing requires an
  authenticated, onboarded, active account and, because the post is
  community-scoped, active community membership. No anonymous comments,
  memberships, or challenge entries exist in MVP. This rule spans two tables,
  so it is not a row `CHECK`: the creation RPCs call the definer helper
  `private.community_allows_anonymous`, and `posts_anonymous_community_guard()`
  provides defence in depth for any other write path. A rejected attempt
  returns the uniform `anonymous_community_not_allowed` error without revealing
  private community metadata. `is_anonymous` and `community_id` are immutable
  after insert, so a post cannot later violate the rule.
- Check: `(status = 'deleted') = (deleted_at IS NOT NULL)`.
- Check: `edited_at IS NULL OR edited_at >= created_at`.
- A deferred constraint trigger verifies that a `poll` post has exactly one
  `polls` row and that a `text` post has none.
- A deferred constraint trigger `post_ownership_validate()` enforces the exact
  ownership rule for the post: a named post has one `post_authors` row and no
  `anonymous_post_owners` row; an anonymous post has one
  `anonymous_post_owners` row and no `post_authors` row. A named post whose
  author account was deleted is the documented exception: both rows are absent
  and `author_id` is null. A deleted parent post is skipped. See §4.4.4.
- A trigger rejects changes to `is_anonymous`, `post_type`, `community_id` and
  `author_id` after insert. The only permitted `author_id` change is the FK-driven
  `ON DELETE SET NULL` from profile deletion, and it is accepted only when OLD
  `author_id` is non-null, NEW `author_id` is null, the old profile row no longer
  exists and every unrelated post column is unchanged. Direct attempts to null a
  live author's identity, including privileged accidental updates, are rejected.
- `create_post` and `create_poll_post` are the only ownership-creation paths. For
  a named post the RPC inserts the `post_authors` row; for an anonymous post it
  inserts the `anonymous_post_owners` row. The actor is derived only from
  verified `auth.uid()`; no client-supplied owner identity is accepted. There is
  no fallback ownership trigger and no service-role shortcut. An existing
  ownership row is accepted only when it belongs to that same actor and the post
  type matches; otherwise the RPC rejects with a uniform error that does not
  disclose the existing owner. A `BEFORE UPDATE` trigger on both ownership
  tables rejects changing `post_id` or `author_id`; deletion is allowed only
  through post or account deletion cascades.
- Concurrency with account deletion: the post row and its single ownership row
  are inserted in the same transaction. The ownership row's FK to
  `profiles(id)` makes PostgreSQL acquire a `FOR KEY SHARE` lock on the actor's
  profile row; deletion of that profile needs `FOR UPDATE` and waits. If the
  profile is deleted and committed first, the FK check in creation fails and
  creation aborts. No live anonymous post without its correct ownership row can
  be committed. The deferred invariant remains defence in depth.

Indexes:

- Global feed: `(created_at DESC, id DESC)` where
  `status = 'published' AND community_id IS NULL`.
- Community feed: `(community_id, created_at DESC, id DESC)` where
  `status = 'published'`.
- Profile and following feed: `(author_id, created_at DESC, id DESC)` where
  `status = 'published' AND author_id IS NOT NULL`.
- Moderation: `(status, created_at DESC)` where
  `status IN ('hidden', 'removed')`.

Ownership: a named post has its true author in `post_authors`; an anonymous post
has its true author in `anonymous_post_owners`. The public row has `author_id`
only for named posts with a non-deleted author. `private.owns_post` checks the
appropriate private table for `auth.uid()`, so the author of either post type can
see their own post. Content edits and soft deletion use separate narrow paths:
`posts_update_own` and `public.soft_delete_post` apply only to named posts, while
`public.manage_anonymous_post` is the only client path for editing or soft
deleting an anonymous post. No caller-supplied owner id is accepted. Platform or
community moderators may change `status` through `moderate_post`, never through
direct table updates, and do not learn the anonymous author from that action.

A soft-deleted post is hidden immediately by setting `status = 'deleted'` and
`deleted_at = now()` through `soft_delete_post` for named posts or
`manage_anonymous_post` for anonymous posts. Repeated deletion by the owner is
an idempotent no-op. Existing notifications that reference the post are deleted
in the same transaction so a stale preview cannot outlive the hidden post.
Comments, reactions, the poll and its options/votes are retained but become
unreachable through normal visibility helpers; hard removal is a separate,
approved retention operation; no irreversible purge until approved retention
and external legal-hold procedures exist. Replies are not hard-deleted by the request. Challenge participations have
no post foreign key and are unaffected. Author deletion is not a moderation
action; moderator removal uses `moderate_post` and writes an audit row.

Retention: soft-deleted posts are hidden immediately; purge timing is
provisional (see §9) and no irreversible purge until approved retention and
external legal-hold procedures exist. Account deletion sets `author_id` to null,
deletes the `post_authors` row for named posts and the `anonymous_post_owners`
row for anonymous posts, leaving content anonymised; database invariants are
preserved. A legal hold may preserve evidence. Moderator-removed content is
retained for audit; no irreversible purge until approved retention and external
legal-hold procedures exist. A post already soft-deleted by its author remains
soft-deleted when the account is deleted.

#### 4.4.2 `post_authors`

Purpose: the named-post ownership vault. It stores the true author of each
non-anonymous post. Anonymous posts never have a row here.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `post_id` | `uuid` | Primary key. `REFERENCES public.posts(id) ON DELETE CASCADE`. |
| `author_id` | `uuid` | `NOT NULL`. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |

Keys and constraints:

- Primary key: `post_id` guarantees at most one named-ownership record per post.
- A deferred constraint trigger verifies that each named post with a live author
  has exactly one row here and no `anonymous_post_owners` row; see §4.4.4.
- No public or community-moderator read path exists.

Indexes:

- Primary key on `post_id`.
- Index on `(author_id, created_at DESC)` for audited platform moderation lookups
  by author; it is not a client-visible owner-post list.

Ownership: the post owner may read their own named post through `private.owns_post`.
Platform moderators may resolve named authorship only through
`public.moderation_resolve_post_author`, which checks `user_roles` and writes a
`resolve_post_author` audit row. Community moderators cannot read this table.
There is no client INSERT, UPDATE or DELETE
grant or policy; `create_post` and `create_poll_post` are the only write paths.
`author_id` and `post_id` are immutable after insert.

Retention: deleted when the post or the author account is deleted. Deleting the
vault row is what makes account deletion anonymise named posts. A retained named
post therefore has no `post_authors` row after its author's account is deleted;
this is the documented deleted-author state, not a broken invariant.

#### 4.4.3 `anonymous_post_owners`

Purpose: the approved private ownership record for an anonymous post. It connects
the post to its authenticated creator without placing any author identifier on
the public post row or in any client-visible response. There is no client
`SELECT` policy and no table grant; the owner manages an anonymous post through
`public.manage_anonymous_post` and platform moderators resolve authorship only
through `public.moderation_resolve_anonymous_post_author`.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `post_id` | `uuid` | Primary key. `REFERENCES public.posts(id) ON DELETE CASCADE`. |
| `author_id` | `uuid` | `NOT NULL`. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |

Keys, constraints and indexes:

- Primary key on `post_id`: at most one owner per anonymous post.
- Unique index is unnecessary; the primary key is the conflict target for
  idempotent inserts.
- Index on `(author_id, created_at DESC)` for audited platform resolution by
  author; it is not a client-visible owner-post list.
- `post_id` and `author_id` are immutable after insert. Deletion is only by post
  or account cascade.
- A deferred constraint trigger enforces the anonymous-post ownership rule and
  rejects rows attached to named posts; see §4.4.4.

Write paths: `private.record_anonymous_post_owner(p_post_id)` derives the author
from verified `auth.uid()`, verifies the post exists and is anonymous, and is
called inside `create_post` and `create_poll_post` in the same transaction as the
post insert. It rejects a missing or conflicting row: an existing row is accepted
only if its `author_id` equals the authenticated actor and the post type is
correct; a conflicting owner is rejected with a uniform error that does not
disclose that owner's identity. There is no fallback trigger and no service-role
shortcut. A future trusted server-side creation path requires an explicit
authorization model and separate design review; it is not part of the MVP.

Leakage controls: no view, feed, notification payload, search endpoint, community
endpoint or aggregate RPC joins this table. `posts_feed` joins `profiles` only on
`posts.author_id`, which is null for anonymous posts. The only responses that can
carry the owner id are the audited platform resolution RPC and the owner's own
visibility through `private.owns_post`; neither returns an author label.
Realtime remains disabled in the MVP. Neither this table nor `post_authors` may
be added to a publication; enablement requires the `pg_publication_tables`
checklist in migration plan §3.2. Error messages must not distinguish a missing
post from a post the caller does not own or cannot resolve.

Retention: the row is deleted when the post is purged (provisional purge
timing, §9; no irreversible purge until approved retention and external
legal-hold procedures exist) or when the owner account is deleted. Author soft
deletion and moderator removal retain the row so ownership evidence remains
available for investigation; no purge schedule is asserted. The row is not an audit record; resolution events
are retained in `moderation_actions` under the moderation retention policy. If
the account is deleted, no ownership row remains and no further resolution is
possible.

#### 4.4.4 Ownership invariants

Every live post must satisfy exactly one of these states:

1. **Named post with a live author**: `is_anonymous = false`, `author_id` is
   non-null and equals `post_authors.author_id`; exactly one `post_authors` row
   and no `anonymous_post_owners` row.
2. **Named post with a deleted author**: `is_anonymous = false`, `author_id` is
   null because of the profile `ON DELETE SET NULL`, and both ownership tables
   have no row for the post. The post remains as deleted-author content.
3. **Anonymous post with a live owner**: `is_anonymous = true`, `author_id` is
   null, exactly one `anonymous_post_owners` row and no `post_authors` row.
4. **Anonymous post with a deleted owner**: `is_anonymous = true`, `author_id` is
   null and both ownership tables have no row because the account cascade
   removed the owner row. The post remains as anonymous content.

`post_ownership_validate()` is a deferred constraint trigger on `posts`,
`post_authors` and `anonymous_post_owners`. At commit it checks the affected
post; if the parent post no longer exists it skips the assertion. Any other
combination is a corrupt or missing ownership record and is rejected: both tables
populated, an anonymous row on a named post, a named row on an anonymous post, a
missing row for a post with a live author, or a non-null public `author_id` on an
anonymous post. Direct client writes to either ownership table are denied, so
the documented write paths are the only ways to create or remove these rows.

#### 4.4.5 `post_media`

Purpose: future media metadata. **Not enabled in the MVP; not created in the MVP
migration set; no media uploads; no media storage infrastructure (no storage
bucket, no upload flow, no storage RLS); no Realtime.** This is a future-only
schema sketch, not an MVP table.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `post_id` | `uuid` | `NOT NULL`. `REFERENCES public.posts(id) ON DELETE CASCADE`. |
| `storage_path` | `text` | `NOT NULL`, unique, maximum 1024 characters. |
| `media_type` | `text` | `NOT NULL`. One of `image`, `video`. |
| `width` | `integer` | Nullable, positive. |
| `height` | `integer` | Nullable, positive. |
| `duration_ms` | `integer` | Nullable, positive; video only. |
| `alt_text` | `text` | Nullable, maximum 1000 characters. |
| `position` | `smallint` | `NOT NULL`, 0-9. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |

Keys and constraints:

- Primary key: `id`.
- Unique: `(post_id, position)`.
- Unique: `storage_path`.
- Checks on media type, dimensions and position.

Indexes: primary key, unique constraints.

Ownership: post owner, through a future server-side upload flow. No client table
privileges exist in the MVP.

Retention: not created in the MVP; deleted with the post when later enabled. A
storage cleanup job would delete the object; any storage bucket would be
private. No media infrastructure exists for the MVP.

#### 4.4.6 `comments`

Purpose: threaded comments on posts.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `post_id` | `uuid` | `NOT NULL`. `REFERENCES public.posts(id) ON DELETE CASCADE`. |
| `author_id` | `uuid` | Nullable. `REFERENCES public.profiles(id) ON DELETE SET NULL`. |
| `parent_comment_id` | `uuid` | Nullable. `REFERENCES public.comments(id) ON DELETE CASCADE`. |
| `content` | `text` | `NOT NULL`, trimmed length 1-2000. |
| `status` | `text` | `NOT NULL DEFAULT 'published'`. One of `published`, `hidden`, `removed`, `deleted`. |
| `edited_at` | `timestamptz` | Nullable. |
| `deleted_at` | `timestamptz` | Nullable. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints:

- Primary key: `id`.
- Check on status and content length.
- Check: `(status = 'deleted') = (deleted_at IS NOT NULL)`.
- Check: `parent_comment_id IS NULL OR parent_comment_id <> id`.
- A trigger enforces that a parent comment belongs to the same post.
- A trigger enforces that a comment cannot be inserted on a post that is not
  `published`, except by a moderator using an RPC.
- No anonymous comments exist in the MVP: `comments.author_id` is the verified
  authenticated actor for every client-created row, and no ownership-hiding
  table or RPC is defined for comments.

Indexes:

- `(post_id, created_at, id)` where `status = 'published'` for comment
  pagination.
- `(parent_comment_id, created_at, id)` where `status = 'published'` for
  replies.
- `(author_id, created_at DESC)` where
  `status = 'published' AND author_id IS NOT NULL`.

Ownership: the author owns the content. Moderators may hide or remove through
RPCs. Soft deletion is an author action through `public.soft_delete_comment`.

A soft-deleted comment is hidden together with its reply subtree from ordinary
reads by requiring the comment and every ancestor to remain `published` in
`private.can_view_comment`. The rows are retained for a provisional purge
window (§9), so replies are not hard-deleted immediately. Reactions remain as hidden rows;
notifications that reference the comment are deleted in the same transaction.
A moderator using `moderate_comment` uses the same tombstone behavior but records
a moderation action.

Retention: soft-deleted comments are hidden; purge timing is provisional (§9)
and no irreversible purge until approved retention and external legal-hold
procedures exist. Account deletion sets `author_id` to null so the comment
remains as "deleted user" (anonymised) content; database invariants are
preserved.

#### 4.4.7 `reactions`

Purpose: likes and reactions on posts and comments, with exactly one reaction per
user per target.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `user_id` | `uuid` | `NOT NULL`. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `post_id` | `uuid` | Nullable. `REFERENCES public.posts(id) ON DELETE CASCADE`. |
| `comment_id` | `uuid` | Nullable. `REFERENCES public.comments(id) ON DELETE CASCADE`. |
| `kind` | `text` | `NOT NULL DEFAULT 'like'`. One of `like`, `love`, `haha`, `wow`, `sad`, `angry`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints:

- Primary key: `id`.
- Check: `num_nonnulls(post_id, comment_id) = 1`.
- Check on `kind`.
- Partial unique index: `(user_id, post_id)` where `post_id IS NOT NULL`.
- Partial unique index: `(user_id, comment_id)` where `comment_id IS NOT NULL`.

The partial unique indexes enforce one reaction per user per target. Changing a
reaction updates `kind`; it does not create a second row.

Indexes:

- Primary key.
- Unique partial indexes above.
- `(post_id, kind)` where `post_id IS NOT NULL` for post reaction counts.
- `(comment_id, kind)` where `comment_id IS NOT NULL` for comment reaction
  counts.

Ownership: the reacting user. Individual reaction rows are readable only by their
owner; aggregate counts are exposed through RPCs. This avoids exposing a social
graph of who reacted to what.

Retention: deleted when the user, post or comment is deleted. There is no soft
delete; removing a reaction is an immediate delete by its owner.

### 4.5 Polls

#### 4.5.1 `polls`

Purpose: poll metadata attached to exactly one poll-type post.

**Approved poll decision (frozen):** polls are single-choice only (one vote per
user per poll, enforced by `(poll_id, user_id)`); the question and options may be
edited through `edit_poll` only before the first vote; the first vote permanently
locks them even if all votes are later withdrawn. `results_visibility` retains
exactly `after_vote`, `after_close` and `always`. `after_close` is defined as
early closure (`closed_at` set) **or** deadline reached (`clock_timestamp() >=
closes_at`). Results never expose individual voter identities.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `post_id` | `uuid` | `NOT NULL`, unique. `REFERENCES public.posts(id) ON DELETE CASCADE`. |
| `question` | `text` | `NOT NULL`, trimmed length 1-300. |
| `results_visibility` | `text` | `NOT NULL DEFAULT 'after_vote'`. One of `after_vote`, `after_close`, `always`. |
| `closes_at` | `timestamptz` | `NOT NULL DEFAULT now() + INTERVAL '7 days'`. |
| `closed_at` | `timestamptz` | Nullable. Set when the creator closes early or a worker closes it. |
| `first_vote_at` | `timestamptz` | Nullable. Set once when the first vote is inserted; never cleared. Permanently locks question/options. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints:

- Primary key: `id`.
- Unique: `post_id`.
- Check on `results_visibility`.
- Check: `closes_at > created_at`.
- Check: `closed_at IS NULL OR closed_at >= created_at`.
- `first_vote_at` is write-once: `cast_poll_vote` sets it, and
  `poll_vote_mark_first()` sets it in a `BEFORE INSERT` trigger after acquiring
  the poll row lock when any other path inserts the first `poll_votes` row.
  `poll_first_vote_immutable()` rejects clearing or changing a non-null marker.
  It is never cleared, including after withdrawal. This makes the option lock
  permanent even if every vote is later removed.
- `poll_votes` inserts must not use `ON CONFLICT DO NOTHING` as a control path.
  A `BEFORE INSERT` trigger fires before conflict resolution, so a conflict-clause
  insert could set `first_vote_at` even though no vote was inserted. The
  authoritative RPC uses a plain insert and maps the unique violation; any future
  bulk path must pre-check the duplicate under the poll lock before marking the
  poll.

Indexes:

- Primary key.
- Unique index on `post_id`.
- Partial index on `(closes_at)` where `closed_at IS NULL` for an optional close
  worker. Closing is also computed at read time, so a worker is not required for
  correctness.

Ownership: the author of the associated post. Creation, question/option edits,
early closing and all voting happen through RPCs. Moderators may close a poll
through an audited action.

Retention: deleted with the post. Votes cascade.

#### 4.5.2 `poll_options`

Purpose: ordered options belonging to a poll.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `poll_id` | `uuid` | `NOT NULL`. `REFERENCES public.polls(id) ON DELETE CASCADE`. |
| `label` | `text` | `NOT NULL`, trimmed length 1-120. |
| `position` | `smallint` | `NOT NULL`, 0-9. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |

Keys and constraints:

- Primary key: `id`.
- Unique: `(poll_id, id)` to support the composite vote foreign key.
- Unique: `(poll_id, position)`.
- Unique functional index: `(poll_id, lower(label))` to prevent duplicate
  option labels.
- Checks on label length and position.
- A deferred constraint trigger checks that each poll has between 2 and 10
  options at commit time. This is a constraint trigger, not an ordinary row
  `CHECK`, because the rule spans multiple option rows. The creating/editing RPC
  also validates the count before commit. At commit, the trigger first checks
  whether the parent poll still exists; if the poll has been deleted by a parent
  cascade, it does not raise a 2–10 error for the already-removed poll.
- `poll_id` is immutable after insert. `edit_poll` replaces options instead of
  reassigning them to another poll. This avoids moving an option and its votes
  between poll aggregates.
- Options and the poll question are locked from editing after the first vote.
  `edit_poll(...)` acquires the `polls` row lock and rejects the edit if
  `first_vote_at` is set; `poll_lock_after_vote()` provides defence in depth for
  question and option changes on other write paths and does not fire for
  `closed_at` updates. The lock is permanent even if the first voter withdraws.
  See §6.1.

Indexes: primary key, unique constraints and functional unique index.

Ownership: the poll author. No direct client writes.

Retention: deleted with the poll.

#### 4.5.3 `poll_votes`

Purpose: one vote per authenticated user per poll.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `poll_id` | `uuid` | `NOT NULL`. |
| `option_id` | `uuid` | `NOT NULL`. |
| `user_id` | `uuid` | `NOT NULL`. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints:

- Primary key: `(poll_id, user_id)`. This is the final duplicate-vote guard.
- Foreign key: `(poll_id, option_id) REFERENCES public.poll_options(poll_id, id)
  ON DELETE CASCADE`. This guarantees that the selected option belongs to the
  poll.
- There is no `CHECK` constraint for poll closure or post visibility. Those rules
  read other rows and the clock, so they are enforced by the vote RPCs under a
  `polls` row lock. RLS and grants deny direct writes, so there is no client path
  that skips the RPC checks. See §6.1.

Indexes:

- Primary key `(poll_id, user_id)`.
- Index on `(poll_id, option_id)` for result aggregation.
- Index on `(user_id, created_at DESC)` for a user's vote history.

Ownership: the voter. A user can read only their own vote. Results are aggregate
and anonymous; no endpoint exposes who voted for which option.

Writes: clients have no `INSERT`, `UPDATE` or `DELETE` privilege on
`poll_votes` and no write RLS policy. `cast_poll_vote(...)`,
`change_poll_vote(...)` and `withdraw_poll_vote(...)` are the only client write
paths. They are security-definer RPCs and enforce closure, visibility,
option membership and one-vote-per-user while holding the poll row lock.

There is no approved direct `service_role` `UPDATE` or `DELETE` path for
`poll_votes`. Account deletion, post deletion and option deletion remove votes
only through documented cascades. A future administrative correction must take
the poll row lock, re-check closure and the first-vote marker, and use an audited
RPC rather than ad hoc SQL. `poll_vote_mark_first()` handles inserts only; it is
not a substitute for update/delete authorization.

Retention: deleted when the user, poll or option is deleted. Account deletion
removes votes.

### 4.6 Challenges

#### 4.6.1 `challenges`

Purpose: global or community challenges with explicit dates and lifecycle.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `community_id` | `uuid` | Nullable. `REFERENCES public.communities(id) ON DELETE CASCADE`. Null means global. |
| `created_by` | `uuid` | Nullable. `REFERENCES public.profiles(id) ON DELETE SET NULL`. |
| `title` | `text` | `NOT NULL`, trimmed length 3-120. |
| `description` | `text` | Nullable, maximum 5000 characters. |
| `cover_url` | `text` | Nullable, HTTPS URL, maximum 2048 characters. |
| `status` | `text` | `NOT NULL DEFAULT 'draft'`. One of `draft`, `published`, `cancelled`. |
| `starts_at` | `timestamptz` | `NOT NULL`. |
| `ends_at` | `timestamptz` | `NOT NULL`. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |
| `deleted_at` | `timestamptz` | Nullable soft-delete marker. |

Keys and constraints:

- Primary key: `id`.
- Check on status.
- Check: `ends_at > starts_at`.
- Check: `deleted_at IS NULL OR deleted_at >= created_at`.
- A challenge is "open" when `status = 'published'`, `deleted_at IS NULL`,
  `now() >= starts_at` and `now() < ends_at`. No scheduled status transition is
  required.

Indexes:

- Primary key.
- Partial index on `(starts_at, ends_at)` where
  `status = 'published' AND deleted_at IS NULL` for discovery.
- Index on `(community_id, starts_at DESC)` where `deleted_at IS NULL`.
- Partial index on `(deleted_at)` where `deleted_at IS NOT NULL`, so the scans
  only soft-deleted rows and excludes live challenges. **Necessary index
  preserved; no unapproved purge deadline implied; provisional retention; no
  irreversible purge until approved retention and external legal-hold
  procedures exist.** This closes the missing challenge-purge index finding.

Ownership: platform moderators for global challenges; community admins for
community challenges. Creation, publishing and cancellation happen through
RPCs. `created_by` is historical only: creator privileges depend on the current
authorization checked by `private.can_manage_challenge`, not on who created the
challenge. A former creator who loses the required role loses management
authority. Entries are private in the MVP; there is no public participation
listing or directory. All privileged participation transitions are audited.

Retention: ended challenges are retained for history. Soft-deleted challenges
have provisional purge timing (§9); no irreversible purge until approved
retention and external legal-hold procedures exist; any purge job must first
consult the separately approved external hold procedure. No database legal-hold
table, column or flag is defined by this design, so the job has no in-database
hold mechanism to consult.

#### 4.6.2 `challenge_participations`

Purpose: one participation record per user per challenge.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `challenge_id` | `uuid` | `NOT NULL`. `REFERENCES public.challenges(id) ON DELETE CASCADE`. |
| `user_id` | `uuid` | `NOT NULL`. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `status` | `text` | `NOT NULL DEFAULT 'joined'`. One of `joined`, `submitted`, `withdrawn`, `disqualified`. |
| `entry_text` | `text` | Nullable, maximum 5000 characters. |
| `joined_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |
| `submitted_at` | `timestamptz` | Nullable. |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()`, maintained by trigger. |

Keys and constraints:

- Primary key: `id`.
- Unique: `(challenge_id, user_id)`. This prevents duplicate participation.
- Check on status.
- Check: `submitted_at IS NULL OR submitted_at >= joined_at`.
- Check: `status <> 'submitted' OR (entry_text IS NOT NULL AND submitted_at IS
  NOT NULL)`.
- A trigger rejects transitions after the challenge end time as defence in depth,
  except moderator disqualification. The authoritative check is in the RPC: it
  locks the `challenges` row and re-checks `clock_timestamp() < ends_at` after
  acquiring the lock, so a transaction that waited past the deadline is rejected
  even if it started earlier.
- A trigger rejects joining a community challenge without active membership; the
  RPC repeats the membership check under the same challenge lock.
- The join/submit RPC checks that the challenge is open and the account is
  onboarded and active.
- Status transitions preserve one row per `(challenge_id, user_id)`: `joined` ->
  `submitted` on submit, `joined`/`submitted` -> `withdrawn` on withdrawal, and
  `withdrawn` -> `joined` on reactivation before `ends_at`. Reactivation never
  inserts a second row and never clears participation history. A `disqualified`
  row can only be restored by `moderate_challenge_participation`; a participant
  cannot reactivate it.

Indexes:

- Primary key.
- Unique index on `(challenge_id, user_id)`.
- Index on `(challenge_id, status, submitted_at)` for participation lists and
  counts.
- Index on `(user_id, joined_at DESC)` for a user's challenges.

Ownership: the participant owns their entry. Challenge managers and platform
moderators may view entries for administration through RPCs. Public entry lists
are not exposed in the MVP because the product specification does not define
them.

Retention: deleted with the account or challenge. Disqualified entries remain
for audit until the challenge retention period ends.

### 4.7 Notifications

#### 4.7.1 `notifications`

Purpose: in-app notifications for a single recipient.

| Column | Type | Constraints and notes |
| --- | --- | --- |
| `id` | `uuid` | Primary key, `DEFAULT gen_random_uuid()`. |
| `recipient_id` | `uuid` | `NOT NULL`. `REFERENCES public.profiles(id) ON DELETE CASCADE`. |
| `actor_id` | `uuid` | Nullable. `REFERENCES public.profiles(id) ON DELETE SET NULL`. |
| `type` | `text` | `NOT NULL`. One of `reaction`, `comment`, `follow`, `community_join`, `community_role`, `challenge`, `moderation`, `system`. |
| `post_id` | `uuid` | Nullable. `REFERENCES public.posts(id) ON DELETE CASCADE`. |
| `comment_id` | `uuid` | Nullable. `REFERENCES public.comments(id) ON DELETE CASCADE`. |
| `community_id` | `uuid` | Nullable. `REFERENCES public.communities(id) ON DELETE CASCADE`. |
| `challenge_id` | `uuid` | Nullable. `REFERENCES public.challenges(id) ON DELETE CASCADE`. |
| `payload` | `jsonb` | `NOT NULL DEFAULT '{}'::jsonb`. Server-generated only; object type; maximum 4096 bytes. |
| `read_at` | `timestamptz` | Nullable. |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()`. |

Keys and constraints:

- Primary key: `id`.
- Check on type.
- Check: `actor_id IS NULL OR actor_id <> recipient_id`.
- Check: `jsonb_typeof(payload) = 'object'`.
- Check: `octet_length(payload::text) <= 4096`.
- No client `INSERT` policy. Notifications are created by security-definer
  triggers or server processes. This prevents notification forgery and spam.

Indexes:

- `(recipient_id, created_at DESC, id DESC)` for cursor pagination.
- Partial index on `(recipient_id)` where `read_at IS NULL` for unread counts.
- `(created_at)`. Necessary index preserved for retention review; implies no
  purge schedule; provisional; no irreversible purge until approved retention
  and external legal-hold procedures exist.
- `(actor_id)` for block cleanup.

Ownership: the recipient. The recipient may mark a notification read and delete
their own notifications. The actor cannot read the recipient's notifications.

Retention: provisional read-notification and unread-notification expiry (§9);
account deletion cascades. Block insertion deletes notifications between the two
accounts.

## 5. Anonymous publishing security design

### 5.1 Requirements mapping

| Requirement | Design |
| --- | --- |
| Only authenticated users may publish. | All post creation goes through `public.create_post` or `public.create_poll_post`. Both require `auth.uid()`, an onboarded active account and, for community posts, active membership. There is no `anon` insert path. Anonymous publishing additionally requires a `visibility = 'public'` community; it is rejected in members-only communities and on the global feed. |
| Anonymous identity hidden from ordinary users. | `posts.author_id` is null for anonymous posts. The true owner is in `anonymous_post_owners`, which has no client read policy or grant; named-post authors are in `post_authors`. No public view joins either table. |
| Internal ownership available to authorised moderation. | Platform moderators call `public.moderation_resolve_post_author` for named posts or `public.moderation_resolve_anonymous_post_author` for anonymous posts. Both check `user_roles`, require a reason and write a `resolve_post_author` audit row on success. Community moderators cannot use either RPC. |
| Original author can manage their own anonymous post. | `public.manage_anonymous_post` derives the actor from `auth.uid()` and verifies `anonymous_post_owners` ownership before editing content or soft deleting. No public author label is created and no caller-supplied owner id is accepted. |
| Do not expose identity through views or API responses. | The public feed view exposes only `posts.author_id`, which is null for anonymous posts. Notification triggers do not place an owner id in payloads; no search, community, aggregate or feed RPC joins either ownership table. |
| Prevent impersonation of moderators. | Platform roles live only in `user_roles` with no client write path. Reserved usernames and prefixes are rejected. There is no client-writable "staff" flag on `profiles`. Anonymous posts carry no author label or badge. |
| Define blocked-account behaviour. | Blocking hides profiles, named posts and comments in both directions. Anonymous posts are not filtered by block relationships because filtering would reveal authorship by disappearance. They are excluded from following feeds for the same reason. |
| Define deleted-account behaviour. | Account deletion deletes the `post_authors` row for named posts and the `anonymous_post_owners` row for anonymous posts, and sets `posts.author_id` to null. Content remains as anonymous/deleted-user content. No irreversible purge until approved retention and external legal-hold procedures exist; a legal hold may preserve evidence. |

Product specification §5 requires an internal account association for moderation
and abuse prevention. The approved `anonymous_post_owners` table satisfies that
requirement while keeping the association outside every client-visible read path.
Disclosure remains possible only through the two platform-only audited resolution
RPCs, and disappears when the owner account is deleted.

### 5.2 Write path

1. The mobile client calls `public.create_post(p_content, p_community_id,
   p_is_anonymous)` or `public.create_poll_post(...)`.
2. The function derives the author from `auth.uid()`. It never accepts an author
   parameter.
3. It verifies that the account is onboarded and active.
4. For a community post, it verifies active membership and that the community is
   not deleted. For a community-scoped post it acquires `FOR UPDATE` on the
   `communities` row (community-row lock; order `communities` -> `posts` ->
   `community_members`); an anonymous post additionally verifies
   `visibility='public'` under that lock via `private.community_allows_anonymous`,
   serializing with `community_visibility_anonymous_guard`.
5. It inserts the `posts` row. For an anonymous post, `author_id` is null and
   `is_anonymous` is true. For a named post, `author_id` is `auth.uid()`.
6. For a named post it inserts the `post_authors` row with the true author. For
   an anonymous post it calls `private.record_anonymous_post_owner(post_id)`,
   which derives the same author from verified `auth.uid()` and inserts into
   `anonymous_post_owners`. Exactly one of the two tables is written, in the
   same transaction as the post. An existing row is accepted only when it belongs
   to that actor and the post type matches; a conflicting owner is rejected
   without disclosure.
7. For a poll, it inserts the poll and options in the same transaction and
   validates 2-10 unique options and the closing time.
8. The function is `security definer`, has a pinned empty `search_path`, validates
   lengths and is granted only to `authenticated`.

Direct `INSERT` on `posts`, `polls`, `poll_options`, `post_authors` and
`anonymous_post_owners` is not granted to clients. There is no fallback ownership
trigger and no service-role creation shortcut; the two creation RPCs are the
authoritative paths. The deferred `post_ownership_validate()` check is defence in
depth only and does not create owners. A future trusted server-side creation path
requires explicit authorization and a separate design review.

### 5.3 Read path

- The public feed view `public.posts_feed` is `security_invoker = true`, so RLS on
  `posts` and `profiles` still applies.
- The view selects `p.author_id`, which is null for anonymous posts. It joins
  `profiles` only on `p.author_id`, so an anonymous post has no username,
  display name or avatar. It does not join `post_authors` or
  `anonymous_post_owners`.
- The client must render anonymous posts without any author identifier and must
  not infer authorship from notification data, ordering, search results,
  community endpoints or error messages.
- An owner can see their own anonymous post because `private.can_view_post`
  recognizes ownership through `anonymous_post_owners`; this is a private
  visibility check only and never adds a public author label or profile link.
- Following feeds use `posts.author_id`; anonymous posts therefore do not appear
  in following feeds. This prevents a follower from deducing that a followed
  account authored an anonymous post.
- Anonymous posts appear in public-community feeds because they are not
  author-scoped; they are rejected in members-only communities and on the
  global feed. Following feeds exclude them.

### 5.4 Moderation path

- `public.moderation_resolve_post_author(p_post_id uuid, p_reason text)` resolves
  named posts; `public.moderation_resolve_anonymous_post_author(p_post_id uuid,
  p_reason text)` resolves anonymous posts. Both:
  - require an active platform `moderator` or `admin` role;
  - require a non-empty reason;
  - return the author id only when the matching private ownership row exists and
    the post type is correct;
  - return the same uniform `post_author_not_available` result for a missing,
    inaccessible or wrong-type post, without revealing which case applied;
  - insert an append-only `moderation_actions` row with action
    `resolve_post_author` in the **same transaction**, before returning the owner
    id; target type is `post`, with target id, actor and reason;
  - if the audit insert fails for any reason, the error is not swallowed: the
    transaction rolls back and no owner id is returned;
  - never return an owner id from a resolution whose audit insert did not commit.
- Community moderators can remove an anonymous post in their community without
  learning the author. If they need platform escalation, they create a report
  with the post id.
- Neither `post_authors` nor `anonymous_post_owners` has a platform-moderator
  `SELECT` policy. This forces audited access through the RPCs.
- `moderation_actions.notes` must not be copied into user-facing notifications.

### 5.5 Block and deletion effects

- Block insertion removes follow edges in both directions and deletes
  notifications between the two users.
- Blocking hides non-anonymous content and profiles in both directions through
  the `private.is_blocked_with_me` helper.
- Anonymous posts remain visible to a blocked user. Hiding them would create an
  authorship oracle: a post disappearing after a block would confirm who wrote
  it. This is a documented residual risk.
- The account state of an anonymous author is not applied to post visibility for
  the same reason. A suspended or banned anonymous author's content is handled by
  moderation, not by an automatic visibility change that could reveal authorship.
- Account deletion deletes `post_authors` rows for named posts and
  `anonymous_post_owners` rows for anonymous posts, and nulls `posts.author_id`.
  It also removes follows, blocks, reactions, votes, memberships, participations
  and notifications. Comments are anonymised by nulling `author_id`. The
  ownership row is not retained after the account is gone, so no later
  resolution of that author is possible.
- A user who is the last active admin of a community cannot complete account
  deletion until admin transfer or community archival is resolved. The deletion
  job reports this state instead of silently deleting the community.

### 5.6 Residual anonymity risks

Anonymity protects the database relationship, not the content itself. Users can
reveal themselves through writing style, timestamps, community membership,
self-replies, reaction patterns or screenshots. The client should warn users that
anonymous posts are not a guarantee against determined inference. Moderation can
still identify authors for safety investigations. This is documented in the
threat model.

## 6. Poll and challenge rules

### 6.1 Poll rules

- A poll belongs to exactly one `post_type = 'poll'` post and is created in the
  same transaction as the post.
- A poll has 2-10 options with unique, case-insensitive labels.
- `closes_at` defaults to 7 days after creation. `closed_at` supports early
  closure by the author or a moderator.
- A poll is open when `closed_at IS NULL`, `clock_timestamp() < closes_at`, the
  post is `published`, and the viewer can see the post. Read paths may use
  `now()` for display; write paths must re-check with `clock_timestamp()` after
  acquiring the poll row lock.
- One user has one vote per poll, enforced by the `(poll_id, user_id)` primary
  key. A user may change or withdraw their vote while the poll is open.
- Votes are immutable after closure. There is no reopen operation.
- The poll question and options are locked after the first vote. The
  `first_vote_at` marker is never cleared, so withdrawal does not unlock them.
- `results_visibility` controls when aggregate results are returned:
  `after_vote` (default), `after_close` or `always`. The single approved
  effective-close rule for `after_close` is `closed_at IS NOT NULL OR
  clock_timestamp() >= closes_at`: results appear after early closure or after
  the deadline is reached. The same rule is used in reads and writes; there is
  no separate boundary interpretation.
- Results are returned by `public.get_poll_results(p_poll_id)`, which checks
  post visibility and result visibility and returns option labels, counts and
  percentages. It never returns voter identities. `after_vote` requires the
  caller's vote to exist; `after_close` uses the effective-close rule above;
  `always` returns aggregates whenever the poll post is visible.
- Moderators may close a poll early through an audited action; they cannot vote
  on behalf of a user. A moderator-initiated `close_poll` writes a
  `moderation_actions` row with action `close_poll`; author-initiated closure does
  not require a moderation action.
- Clients have no direct `INSERT`, `UPDATE` or `DELETE` path on `polls`,
  `poll_options` or `poll_votes`. All poll mutations go through the RPCs below.
- Poll errors use a stable, non-enumerating taxonomy: `poll_not_found_or_visible`
  for a missing or inaccessible poll, `poll_closed`, `already_voted`,
  `vote_not_found`, `invalid_option`, `not_poll_owner` and `not_poll_moderator`.
  The same error is used for a nonexistent poll and a poll the caller cannot see.
  Option errors do not distinguish a nonexistent option from an option belonging
  to another poll.

#### 6.1.1 Poll write RPCs

Every poll write RPC derives the actor from `auth.uid()`, checks that the account
is onboarded and active, uses a single transaction and returns only the minimum
data needed. The RPCs are security-definer functions owned by the configured
object-owner role.

- `create_poll_post(...)` creates the post, poll and 2-10 options atomically.
  There is no separate client insert into `polls` or `poll_options`.
- `edit_poll(p_poll_id uuid, p_question text, p_options jsonb)` is the only
  question/option edit path. The caller must own the poll's post. It locks the
  poll row, rejects the edit if the poll is closed or `first_vote_at` is set,
  validates 2-10 unique case-insensitive labels, updates the question and
  replaces the options. Replacing options is safe only because the first-vote
  check runs under the same lock as voting.
- `cast_poll_vote(p_poll_id uuid, p_option_id uuid)` locks the poll row, checks
  post visibility and poll openness, verifies the option belongs to the poll and
  inserts the caller's first vote with a plain `INSERT`. It sets `first_vote_at`
  if null; the `poll_vote_mark_first()` `BEFORE INSERT` trigger also locks the
  poll row and sets the marker for any other insert path. An existing vote raises
  a stable `already_voted` error and points the client to `change_poll_vote`.
  `ON CONFLICT DO NOTHING` is not used as a control path because a
  before-insert trigger would run before conflict resolution.
- `change_poll_vote(p_poll_id uuid, p_option_id uuid)` applies the same checks,
  requires an existing vote, verifies the new option belongs to the poll and
  updates `option_id`. It does not insert a vote for a user who has not voted.
  A missing vote raises a stable `vote_not_found` error and does not insert.
- `withdraw_poll_vote(p_poll_id uuid)` applies the same checks and deletes the
  caller's vote. Withdrawal is idempotent while the poll is open: deleting a
  missing vote succeeds as a no-op. A closed poll rejects withdrawal, so a retry
  after closure cannot bypass the immutable-after-close rule.
- `close_poll(p_poll_id uuid)` is available to the post author or an authorised
  moderator. It locks the poll row and sets `closed_at = clock_timestamp()`.
  Closing an already closed poll is an idempotent no-op; reopening is not
  supported. If the caller is a moderator rather than the post author, the same
  transaction writes a `moderation_actions` row with action `close_poll`, target
  type `poll`, the poll id, the community scope and a community snapshot when
  applicable.
- `get_poll_results(p_poll_id uuid)` is read-only. It checks post visibility and
  `results_visibility`, returns aggregate option counts and percentages, and
  never returns voter ids or a voter list. It uses the effective-close rule
  documented in §6.1 for `after_close`.

All vote RPCs treat `auth.uid()` as the only voter identity. They never accept a
`user_id` parameter. A unique-violation on `(poll_id, user_id)` is mapped to the
same `already_voted` error rather than leaking database details.

#### 6.1.2 Poll concurrency and first-vote locking

Poll votes, option edits, question edits and early closure all mutate one poll
aggregate, so they are serialized on the same row:

1. Every mutation of an existing poll locks the `polls` row with
   `SELECT ... FOR UPDATE` before reading or writing dependent rows.
   `create_poll_post` is the only poll operation that does not lock an existing
   poll row because it creates a new aggregate.
2. Vote and option-edit RPCs re-check `closed_at IS NULL AND clock_timestamp() <
   closes_at` after the lock. A transaction that waited across `closes_at` must
   fail even if it started before the deadline.
3. The RPC reads or writes `poll_options` and `poll_votes` only after the poll
   lock is held. The lock order is `polls` -> `poll_options` -> `poll_votes`; no
   poll operation takes these locks in reverse order.
4. `edit_poll` holds the poll lock while it verifies that `first_vote_at` is
   null and replaces the options. A concurrent `cast_poll_vote` waits. If the
   vote commits first, it sets `first_vote_at` and the edit fails. If the edit
   commits first, the vote sees the new options and proceeds against them.
   Withdrawal does not clear `first_vote_at`, so a later edit cannot reopen the
   option set.
5. `close_poll` holds the same lock. If a vote commits first, closure happens
   after it; if closure commits first, the waiting vote re-checks and fails.
6. `poll_vote_mark_first()` is a `BEFORE INSERT` trigger on `poll_votes`; it
   calls `private.lock_poll_for_update(NEW.poll_id)` before setting the marker,
   so a direct insert path cannot take the vote lock before the poll lock.
   Before setting the marker, it checks whether a vote for `(NEW.poll_id,
   NEW.user_id)` already exists under that lock. If a duplicate exists, it does
   not mark or lock a new first vote, and the insert proceeds to the normal
   unique-violation path. This makes a hypothetical `ON CONFLICT DO NOTHING`
   path harmless, although the RPC does not use one.
   `poll_first_vote_immutable()` rejects any attempt to clear or change a
   non-null marker.
7. `poll_lock_after_vote()` acquires the poll lock for question and option
   INSERT/UPDATE paths and re-checks `first_vote_at`. It is defence in depth for
   any service-role or future write path that does not use `edit_poll`, is scoped
   to those columns and does not fire for `closed_at` updates.
8. For a **direct option DELETE**, the trigger must not call
   `private.lock_poll_for_update`, because that helper raises when the poll is
   absent. It performs a non-raising lookup of `polls.first_vote_at` with
   `SELECT ... FOR UPDATE`:
   - if the parent poll is not found, the child is being removed by a parent
     cascade or is already orphaned, so the trigger returns `OLD` and permits the
     deletion;
   - if the parent poll exists and `first_vote_at IS NOT NULL`, the trigger raises
     `option_locked_after_first_vote`;
   - if the parent poll exists and `first_vote_at IS NULL`, the deletion is
     permitted.

   This is the actual PostgreSQL behavior the design relies on. Foreign-key
   cascades run as RI triggers after the parent row is deleted; a child `BEFORE
   DELETE` trigger cannot see the parent with a normal lookup. The non-raising
   branch is required, and it must be limited to the DELETE path.
9. `poll_options.poll_id` is immutable. A trigger rejects any change to it, so an
   option and its votes cannot be reassigned to another poll. `edit_poll` deletes
   and recreates options only while no first vote exists.
10. The deferred `poll_options_validate_count()` and post/poll cardinality
    triggers check whether the referenced parent still exists at commit time. If
    a parent post or poll was deleted, they skip the cardinality assertion for
    that already-deleted aggregate. This permits parent deletion without
    weakening validation for a live aggregate.

`READ COMMITTED` is sufficient because the row lock provides the serialization
point; the design does not rely on `SERIALIZABLE` retries. The trade-off is that
all votes on one poll serialize briefly on the poll row. This is acceptable at
MVP scale and is preferable to a race that allows a vote and an option edit to
commit against different option sets. The `(poll_id, user_id)` primary key
remains the final duplicate-vote guard.

### 6.2 Challenge rules

- A challenge is global (`community_id IS NULL`) or community-scoped.
- Global challenges are created by platform moderators. Community challenges are
  created by community admins.
- A challenge is open when it is `published`, not deleted, and `clock_timestamp()`
  is within `[starts_at, ends_at)`. Read paths may use `now()` for display; write
  paths must re-check with `clock_timestamp()` after acquiring the lock.
- A user may participate once per challenge. The unique
  `(challenge_id, user_id)` constraint prevents duplicates.
- Community challenges require active community membership at join, submit and
  reactivation time.
- A participant can join and submit while the challenge is open. Withdrawal sets
  status to `withdrawn`; the same row can be reactivated to `joined` before
  `ends_at`, so re-joining never creates a duplicate and history is preserved.
  Rejoining never bypasses a ban or disqualification: the RPC rechecks membership
  and ban state under the challenge lock, and a `disqualified` row requires the
  audited manager path.
- Challenge managers may disqualify an entry. Disqualification is audited. A
  participant cannot reactivate a disqualified entry; only
  `moderate_challenge_participation` can restore it, with an audit row.
- Entries are not publicly listed in the MVP because the product specification
  does not define public entry browsing. Managers and platform moderators see
  entries through RPCs.
- Participation after `ends_at` is rejected by the RPC after the lock and by a
  trigger as defence in depth. There is no reopen operation for the challenge.

#### 6.2.1 Challenge write RPCs and locking

Every challenge write RPC derives the actor from `auth.uid()`, checks onboarding
and active account state, uses one transaction, and derives no actor from client
input:

| RPC | Behavior under the challenge lock |
| --- | --- |
| `create_challenge(...)` | Creates a new aggregate; no existing row to lock. Platform moderator for global, community admin for community. |
| `publish_challenge(p_challenge_id)` | Locks the challenge, checks draft state and dates, sets `published`. |
| `cancel_challenge(p_challenge_id)` | Locks the challenge, checks state, sets `cancelled`; no reactivation. |
| `join_challenge(p_challenge_id)` | Locks the challenge, re-checks `clock_timestamp()` within `[starts_at, ends_at)` and open state, verifies active membership for community challenges, inserts one participation with status `joined`. A duplicate returns the stable `already_participating` error. |
| `submit_challenge(p_challenge_id, p_entry)` | Locks the challenge, re-checks the clock and open state, requires an existing participation, verifies membership and entry length, sets `submitted`, `entry_text` and `submitted_at`. Never inserts a new row. A missing participation returns `participation_not_found`. |
| `withdraw_challenge(p_challenge_id)` | Locks the challenge, re-checks the clock and open state, requires an existing participation in `joined`/`submitted`, sets `withdrawn` on the same row and keeps history. Missing row is an idempotent no-op while open; after `ends_at` it is rejected. |
| `reactivate_challenge_participation(p_challenge_id)` | Locks the challenge, re-checks the clock and open state, requires a `withdrawn` row, verifies membership again, sets `joined` on the same row. A `disqualified` row and a row for a banned/removed member are rejected. |
| `moderate_challenge_participation(p_challenge_id, p_user_id, p_action)` | Locks the challenge, checks manager/platform authority, applies disqualify/restore with an audited `moderation_actions` row. Restoration of a disqualified entry is manager-only. |

`publish_challenge`, `cancel_challenge`, `join_challenge`, `submit_challenge`,
`withdraw_challenge`, `reactivate_challenge_participation` and
`moderate_challenge_participation` all take `SELECT ... FOR UPDATE` on the
`challenges` row before checking state or writing a participation. The lock order
is `challenges` -> `challenge_participations`; no challenge operation takes these
locks in reverse order. A join or submission can therefore never commit against
a challenge cancelled concurrently. Two-session tests are required; a single
pgTAP transaction cannot prove row-lock serialization.

#### 6.2.2 Community membership rejoin

- An ordinary member leaves by deleting their own `community_members` row; the
  row is gone immediately and a later `join_community` creates a fresh
  membership.
- A manager-recorded removal keeps a `status = 'left'` row for a provisional
  moderation window and sets `updated_at` (`community_remove` resets `role` to
  `member`); `join_community` reuses that row (in-place `ON CONFLICT
  (community_id, user_id) DO UPDATE … WHERE community_members.status='left'`,
  only `status`/`joined_at`/`updated_at`, `role='member'`, never duplicated,
  §4.3.2.1) and is rejected if `status = 'banned'`.
- Rejoin never clears a ban, a `moderation_actions` record or a pending report.
  `private.can_join_community` returns false for a banned user and for a
  `request`/members-only community whose metadata the caller cannot see; see §7.1.
- A community moderator cannot unban themselves; unbans require an admin through
  `set_community_member_status`, which writes an audit row.
- `join_community` locks the `communities` row `FOR UPDATE`; order
  `communities` -> `community_members`. Concurrent `join_community` calls
  serialize on the community row; PK `(community_id, user_id)` + `ON CONFLICT`
  prevents duplicates; rejoining a banned row is rejected. Lock contention is
  per community and acceptable at MVP scale.

## 7. Cross-cutting database objects

### 7.1 Helper functions (`private` schema)

The `private` schema is not exposed by PostgREST. Functions are `SECURITY
DEFINER`, `STABLE` where possible, owned by the configured object-owner role and
pinned with
`SET search_path = ''`. RLS helpers use `auth.uid()` and never accept an actor id
from the caller. Execute is revoked from `PUBLIC`, `anon`, `authenticated` and
`service_role` by default, then granted only to the specific roles and functions
required by RLS or by a public RPC. The poll locking helper derives no actor and
is not granted to clients.

Required helpers:

- `private.is_blocked_with_me(target_user uuid) -> boolean`
- `private.is_platform_moderator() -> boolean`
- `private.is_account_active(target_user uuid) -> boolean`
- `private.is_18_plus(dob date, on_date date) -> boolean` — `on_date >=
  eighteenth_birthday(dob)`; NULL/future DOB → false; exact anniversary §4.1.2;
  used by `complete_onboarding`, `profile_private_dob_guard`,
  `private.is_onboarded()`. No clock in CHECK; trigger-time clock; not circular.
- `private.eighteenth_birthday(dob date) -> date` — `birthday_in_year(dob,
  extract(year from dob)::int + 18)`.
- `private.birthday_in_year(dob date, y integer) -> date` — Feb-29→Feb-29 in
  leap `y`, Feb-29→Mar-1 in non-leap `y`, else `make_date(y,month,day)`.
- `private.is_leap_year(y integer) -> boolean` — `(y%4=0 AND y%100<>0) OR
  (y%400=0)`.
- `private.is_onboarded() -> boolean` — true only when the caller's profile is
  non-deleted, username and display name are non-null, date of birth is present
  **and satisfies 18+ via `private.is_18_plus(date_of_birth, current_date)`**
  (exact anniversary incl. Feb-29→Mar-1 non-leap policy §4.1.2; **not**
  `current_date - interval '18 years'` alone; a trigger keeps DOB immutable
  after onboarding so this cannot drift),
  `profile_private.onboarding_completed_at IS NOT NULL` and the account state is
  `active`. An underage account cannot be onboarded; a missing/invalid DOB or
  onboarding timestamp returns false. **Not circular:** `profile_private_dob_guard`
  does not call `is_onboarded()`.
- `private.can_view_profile(target_user uuid) -> boolean` — the single visibility
  decision for profile lookups and for RPCs accepting a user-supplied id: true
  only for the owner, a platform moderator, or an active, undeleted,
  non-mutually-blocked profile. It returns a boolean only, never profile data
  and never a different reason for denial.
- `private.can_join_community(target_community uuid, requested_status text) ->
  boolean` — definer-backed join validation: true only for an onboarded, active,
  non-banned caller, a non-deleted community whose join policy is eligible, and
  a requested status consistent with that policy. **Non-banned** means not
  community-`banned`. **Already-active** (`status='active'`) is explicitly
  **not rejoin-eligible-as-new and returns true only to permit a safe idempotent
  no-op**; it does **not** require inserting; `ON CONFLICT … WHERE status='left'`
  is not matched; no role change; no `community_not_available`. **Already-
  pending** (`status='pending'` on a `request` community) returns true only for
  a safe idempotent no-op; no duplicate; no status change to `active`; no
  `community_not_available`. **Banned (`status='banned'`) returns false** →
  uniform `community_not_available`; never reactivated. **Retained-`left`
  `role='member'` returns true**; retained-`left` elevated `role <> 'member'`
  is not silently honored (§4.3.2.1); `requested_status` (`active`/`pending`)
  recomputed under lock from `join_policy`. It reads `communities` metadata
  with definer rights so a non-member does not need public `SELECT` on private
  metadata, returns no metadata or reason for denial, and does not return a
  community UUID. It is independent of `private.can_view_community_details`. It
  is called inside `public.join_community`, which resolves the UUID from `p_slug`
  internally; no RLS policy references it and `id` is not granted for discovery.
- `private.is_community_member(target_community uuid) -> boolean`
- `private.is_community_moderator(target_community uuid) -> boolean`
- `private.is_community_admin(target_community uuid) -> boolean`
- `private.is_community_banned(target_community uuid) -> boolean`
- `private.can_view_community(target_community uuid) -> boolean` — approved
  **content-visibility** rule: the community is not deleted, the caller is not
  banned, and the community is `public` or the caller is an active member.
  Platform and community moderators retain access to their own community. It
  gates posts, comments and challenges in that community; it grants no access
  to detailed metadata and is not the public-discovery rule.
- `private.can_view_community_details(target_community uuid) -> boolean` —
  approved detail rule: true for an active member, an authorized community
  moderator/admin or a platform moderator, and false otherwise. It gates
  `public.get_community_details`, `community_rules` reads and
  `get_community_member_count`. It is a separate helper, independent of
  `private.can_join_community`, so a non-member can join without first reading
  private metadata. It returns a boolean only, never metadata or a denial
  reason.
- `private.community_allows_anonymous(target_community uuid) -> boolean` —
  definer helper for the approved anonymous-post scope: true only for a
  `visibility = 'public'`, non-deleted community; false for `members_only`, a
  global post (`community_id IS NULL`) and any missing community. It returns no
  community metadata and is used by the creation RPCs and the defence-in-depth
  post trigger. Anonymous posting additionally requires active membership and
  an authenticated, onboarded, active account.
- `private.owns_post(target_post uuid) -> boolean` — true when the caller owns a
  named or anonymous post through the matching private table.
- `private.owns_anonymous_post(target_post uuid) -> boolean` — true only when the
  caller is the `anonymous_post_owners.author_id` for that post.
- `private.record_anonymous_post_owner(target_post uuid)` — internal procedure
  called by the creation RPCs. It derives the author from verified `auth.uid()`,
  checks that no conflicting ownership row exists, and inserts the anonymous
  ownership row in the same transaction as the post. No client execute grant.
- `private.post_ownership_validate()` — deferred trigger function that validates
  the ownership state of a post at commit.
- `private.can_moderate_post(target_post uuid) -> boolean`
- `private.can_view_post(target_post uuid) -> boolean`
- `private.can_view_comment(target_comment uuid) -> boolean`
- `private.can_view_poll(target_poll uuid) -> boolean`
- `private.is_poll_open(target_poll uuid) -> boolean`
- `private.can_vote_in_poll(target_poll uuid) -> boolean`
- `private.can_view_challenge(target_challenge uuid) -> boolean`
- `private.is_challenge_open(target_challenge uuid) -> boolean`
- `private.can_manage_challenge(target_challenge uuid) -> boolean` — current
  platform-moderator or community-admin authorization only; `created_by` grants
  no standing authority after the role is lost, and public challenge entries are
  not exposed.
- `private.lock_poll_for_update(target_poll uuid) -> (post_id uuid, closes_at timestamptz, closed_at timestamptz)`

`private.lock_poll_for_update` is the one volatile helper. It performs
`SELECT post_id, closes_at, closed_at FROM public.polls WHERE id = target_poll
FOR UPDATE`, raises if the poll does not exist and returns the locked state to
the calling RPC or trigger. It is used by poll RPCs and by the
`poll_vote_mark_first()` and `poll_lock_after_vote()` INSERT/UPDATE paths. It is
not used by the option-DELETE cascade branch, by RLS policies or by clients; the
delete branch uses a non-raising parent lookup as described in §6.1.2. It has no
client `EXECUTE` grant. `is_poll_open` and `can_vote_in_poll` are read-side
prechecks only; write RPCs must repeat closure and visibility checks after
acquiring the lock with `clock_timestamp()`.

`private.can_view_post` and `private.can_view_comment` handle null authorship
explicitly. An anonymous post or a post whose author account was deleted has
`author_id IS NULL`; it is not hidden merely because there is no active author.
If `author_id` is present, the helper applies the active-account and mutual-block
checks. For comments, a null author (deleted account) remains visible if the post
and comment are visible; an existing author must be active and not blocked.
Parent comments in the reply chain must also be `published`. These helpers never
join `post_authors` or `anonymous_post_owners` in a client-visible result and
never expose an owner id through a policy.

Rules for these functions:

- Never return a true author id from a function used in a public policy.
- Never accept an arbitrary user id for an ownership decision; derive it from
  `auth.uid()`.
- Treat deleted communities, deleted posts and inactive accounts as not visible
  except to owners and authorised moderators.
- `private.can_view_profile` and `private.can_join_community` are boolean-only
  decision helpers. They never carry metadata, an owner id, a target's existence
  or a reason for denial into a client response. Callers map `false` to one
  stable, uniform error, so hidden, private, inaccessible and nonexistent targets
  are indistinguishable.
- `private.can_join_community` includes abuse protections: it rejects banned and
  deleted users/communities, requires onboarded and active state, permits only
  the documented join statuses, and is paired with API-layer rate limiting and
  a duplicate-pending-request check. Rate limits are a separate implementation
  task (§10); the helper is not a substitute for them. `public.join_community`
  enforces no metadata leak and uniform `community_not_available`.
- Case-insensitive identity comparisons inside these helpers and in
  onboarding/slug lookups use **`pg_catalog.lower(column)=pg_catalog.lower(input)`
  matching `(pg_catalog.lower(column))` functional unique index** on
  **`text`**, **schema-qualified `pg_catalog.lower`**, `SET search_path=''`;
  **no `citext`, no `<CITEXT_SCHEMA>`, no `OPERATOR(schema.=)`, no `citext_ops`,
  no assumed `extensions.lower`/`extensions.=`**; `pg_catalog` implicitly
  available. See §11.
- Do not grant `USAGE` on the `private` schema to `authenticated` in Migration
  0001. A later reviewed migration, after the 0011 helper inventory and security
  review and before any 0014 policy that calls a private helper, may grant
  `USAGE` only if required, and may then grant `EXECUTE` only on individually
  reviewed helper signatures. Revoke `EXECUTE` from `PUBLIC`, `anon`,
  `authenticated` and `service_role` on every helper; grant only named helpers to
  `authenticated` after review. Any `service_role` grant is explicit, server-only
  and separately reviewed. Do not grant execute on trigger functions or
  `private.lock_poll_for_update`. Do not add `private` to the PostgREST exposed
  schemas.
- Test each function directly and through the policies or RPCs that use it.

### 7.2 Public RPCs (`public` schema)

Public RPCs are exposed by PostgREST. Each one validates authority internally.
This table is the authoritative client-callable RPC inventory. A function not
listed here must not have an `EXECUTE` grant for `PUBLIC`, `anon` or
`authenticated`; administrative maintenance functions are service-role only.

| RPC | Authorization and validation | Grant |
| --- | --- | --- |
| `complete_onboarding(p_username, p_display_name, p_date_of_birth, p_preferences)` | Own account in `onboarding`; validates age and username (`text`, lowercase ASCII, regex/reserved, `pg_catalog.lower`, `search_path=''`; case-insensitive `pg_catalog.lower(username)=pg_catalog.lower(input)`; DB functional unique; uniform `username_taken`); **server-side 18+ validation using `private.is_18_plus(p_date_of_birth, current_date)`** (exact anniversary incl. Feb-29→Mar-1 non-leap policy, §4.1.2; rejects under-18; DOB not null; valid format/range; **not** `current_date - interval '18 years'` alone); atomically sets `profiles.username`, initial `profiles.display_name`, `profile_private.date_of_birth`, `profile_private.onboarding_completed_at = clock_timestamp()`, preferences and active state. **Only `complete_onboarding` may set `onboarding_completed_at`; no alternate onboarding path; no client `profile_private` write; no exposed RPC sets onboarding context; `profile_private` no `anon`/`authenticated` `INSERT`/`UPDATE`/`DELETE`; `complete_onboarding` `SECURITY DEFINER`,`auth.uid()`,`search_path=''`,`PUBLIC`/`anon` `EXECUTE` revoked,`authenticated` only; server-side 18+; `onboarding_completed_at` atomic + immutable; no custom GUC authorization proof; `profile_private_dob_guard` validates but can't identify which `SECURITY DEFINER` initiated + can't prove no unintended privileged `SECURITY DEFINER`; trusted `service_role` + migration-owner separate, not claiming PG prevents trusted owner; trusted owner outside malicious-client. `onboarding-authorization: **Architecture decision accepted; implementation and runtime verification pending.** (§4.1.2); implementation + privilege inspection + runtime required.** DOB written once; immutable after onboarding. A failure rolls back all of these; a repeat call is an idempotent no-op once completed and never overwrites the immutable username. Incomplete profiles cannot use social features; after success `private.is_onboarded()` is true (requires 18+ + DOB + onboarding + active + non-deleted + username/display). | `authenticated` |
| `request_account_deletion()` | Own active account; rejects if sole community admin; starts deletion workflow in `account_deletion_requests`. `scheduled_for` NULL unless approved operational scheduling policy supplies concrete `scheduled_for > requested_at`; no invented duration; no pretended provisional value; scheduling duration + source **unresolved operational decision; auto-scheduling migration blocked**; `scheduled_for` = account-removal eligibility, not purge; no irreversible purge until approved retention and external legal-hold procedures exist. | `authenticated` |
| `cancel_account_deletion()` | Own `pending` request not yet worker-acted; not already `completed`; no invented grace duration; sets `cancelled`, `cancelled_at`, clears `scheduled_for`, restores account state; does not delete retained row; no purge. | `authenticated` |
| `create_community(...)` | Onboarded active account; validates name/slug/visibility/join policy; **slug `text` lowercase ASCII + `pg_catalog.lower(slug)=pg_catalog.lower(input)`; DB functional unique `(pg_catalog.lower(slug))`; uniform `slug_taken`**; name and slug are public discovery fields, all other metadata is detail-restricted; trigger adds creator as first active admin with no permanent privilege. | `authenticated` |
| `join_community(p_slug)` | Authenticated only; `SECURITY DEFINER`, `SET search_path = ''`; derives caller from `auth.uid()`; resolves community UUID internally from `p_slug` (non-deleted); never exposes community UUID in discovery or errors; validates community availability, join policy, account state, onboarding and bans via `private.can_join_community`; locks `communities` row `FOR UPDATE` (order `communities` -> `community_members`); inserts first membership or reactivates `status='left'` in place (`ON CONFLICT (community_id, user_id) DO UPDATE … WHERE community_members.status='left'`; updates only `status`,`joined_at`,`updated_at`; not `community_id`/`user_id`/`role`/`created_at`/audit; rejoin `role='member'`, not elevated; `active`/`pending` idempotent; **§4.3.2.1**); never reactivates `status='banned'`; never bypasses moderation; never erases history/audit/pending reports; preserves last-admin protections; `open`->`active`, `request`->`pending`; concurrent-join safe; uniform `community_not_available`. Replaces direct self-service INSERT. | `authenticated` |
| `get_community_details(p_community_id)` | Requires `private.can_view_community_details(community_id)`; returns `description`, `avatar_url`, `cover_url`, `visibility`, `join_policy` and member count to members and authorized moderators only; returns one uniform `community_details_not_available` error otherwise and never partial metadata. | `authenticated` |
| `set_community_member_role(...)` | Community admin; target is an **active member**; last-admin guard; cannot grant platform roles; writes an audited `community_role_change` action. **Role change + `moderation_actions` insert in SAME transaction; audit failure rolls back; no partial; no client audit edit; no reversal; not erased.** (Rejoining never restores elevated role; `join_community` restores `member`; re-elevation after reactivation uses this audited RPC on the now-active member. **NOT used to normalize a retained `left` row.**) Locks `communities` `FOR UPDATE` first (community-row lock, conceptual `communities`->`community_members`, §4.3.1.1/§2.2.1; not proven deadlock-free; runtime), serializing with `join_community`, moderation and community visibility changes; never bypasses bans or erases moderation history. | `authenticated` |
| `set_community_member_status(...)` | Community admin for unban; admin or moderator for other allowed non-role removal/ban transitions as specified in RLS matrix §3.3; last-admin guard; writes audited `community_ban`, `community_unban` or `community_remove` action. A moderator cannot unban themselves or an admin. **A `community_remove` that retains a `status='left'` row resets `role` to `'member'` in the same audited transaction; retained `left` is never elevated; last-admin protected.** **Status change + `community_ban`/`community_unban`/`community_remove` (+`community_remove` role reset) `moderation_actions` insert in SAME transaction; audit failure rolls back; no partial; no client audit edit; no reversal; not erased.** `set_community_member_status` changes status only, never `role` (role changes only via `set_community_member_role`, audited `community_role_change`, active-member target); never reactivates `banned`. Locks `communities` `FOR UPDATE` first (community-row lock, conceptual `communities`->`community_members`, §4.3.1.1/§2.2.1; **not proven deadlock-free; raw self-leave ordering differs; runtime**), serializing with `join_community`, anonymous-post creation and `community_visibility_anonymous_guard`; banned rows are never reactivated; moderation history/audit/pending reports are never erased. | `authenticated` |
| `list_community_reports(...)` | Community moderator/admin for own community or platform moderator; redacted reporter identity and omits free-text `details` from the community queue; scoped pagination. | `authenticated` |
| `list_community_moderation_actions(...)` | Community moderator/admin for own community or platform moderator; no private notes for community roles. | `authenticated` |
| `create_post(...)` | Onboarded active account; community membership when scoped; anonymous posts only in `visibility = 'public'` communities (not members-only, not global feed) through `private.community_allows_anonymous`, with uniform `anonymous_community_not_allowed` error; derives actor from verified `auth.uid()`; inserts the post and exactly one ownership row in one transaction — `post_authors` for a named post or `anonymous_post_owners` for an anonymous post. An existing row is accepted only if it belongs to that actor and the post type matches; conflicting ownership is rejected without disclosing the owner. No client-supplied owner id, fallback trigger or service-role shortcut. | `authenticated` |
| `soft_delete_post(p_post_id)` | Named-post author only, through `post_authors` ownership; active account; sets `status='deleted'` and `deleted_at`; idempotent; hides post, comments, reactions, poll results and notifications. Anonymous posts use `manage_anonymous_post`; moderator removal uses audited `moderate_post`. | `authenticated` |
| `manage_anonymous_post(p_post_id, p_action, p_content)` | Authenticated, active, onboarded caller; verified `auth.uid()` ownership through `private.owns_anonymous_post`; post must be `status='published'` and `deleted_at IS NULL`. `p_action` is strictly `edit_content` or `soft_delete`, with no other value accepted; edits only `content` or sets `status='deleted'` and `deleted_at`; idempotent; deletes referencing notifications on soft delete; writes no moderation action; hidden/removed/deleted/ineligible posts are rejected. One uniform `post_not_found_or_unauthorized` error for missing, inaccessible, non-owned or wrong-type posts. | `authenticated` |
| `soft_delete_comment(p_comment_id)` | Author only; active account; sets `status='deleted'` and `deleted_at`; idempotent; hides the comment and its reply subtree through `can_view_comment`; moderator removal remains a separate audited `moderate_comment` action. | `authenticated` |
| `create_poll_post(...)` | Onboarded active account; community membership when scoped; same anonymous-public-community restriction as `create_post`; 2-10 unique options; derives actor from verified `auth.uid()`; post, ownership row (`post_authors` or `anonymous_post_owners`), poll and options in one transaction, with the same conflict and no-disclosure rules as `create_post`. | `authenticated` |
| `edit_poll(p_poll_id, p_question, p_options)` | Poll post owner; poll open; `first_vote_at IS NULL`; locks poll row; validates 2-10 unique labels; replaces question/options. Options are never moved between polls. | `authenticated` |
| `close_poll(p_poll_id)` | Poll post owner or `private.can_moderate_post(post_id)`; locks poll row; sets `closed_at`; idempotent if already closed; moderator closure writes an audited `close_poll` action. | `authenticated` |
| `cast_poll_vote(p_poll_id, p_option_id)` | Onboarded active account; visible post; poll open; option belongs to poll; no existing vote; poll row locked; sets `first_vote_at`; plain insert, not `ON CONFLICT DO NOTHING`. | `authenticated` |
| `change_poll_vote(p_poll_id, p_option_id)` | Same checks as cast; requires an existing vote; updates only `option_id`; poll row locked; missing vote returns `vote_not_found`. | `authenticated` |
| `withdraw_poll_vote(p_poll_id)` | Same checks as cast; poll open; deletes own vote; idempotent no-op if no vote. | `authenticated` |
| `get_poll_results(p_poll_id)` | `private.can_view_poll(p_poll_id)`; respects `results_visibility` using the approved `after_close` rule (`closed_at IS NOT NULL OR clock_timestamp() >= closes_at`); aggregate counts only, never voter ids or voter lists. | `authenticated` |
| `get_post_reaction_counts(p_post_id)` | `private.can_view_post(post_id)`; aggregate counts only. | `authenticated` |
| `get_comment_reaction_counts(p_comment_id)` | `private.can_view_comment(comment_id)`; aggregate counts only. | `authenticated` |
| `create_challenge(...)` | Platform moderator for a global challenge; community admin for a community challenge; validates dates and visibility. | `authenticated` |
| `publish_challenge(p_challenge_id)` | `private.can_manage_challenge(challenge_id)`; draft state only; validates start/end dates. | `authenticated` |
| `cancel_challenge(p_challenge_id)` | `private.can_manage_challenge(challenge_id)`; no reactivation. | `authenticated` |
| `join_challenge(p_challenge_id)` | Onboarded active account; locks the challenge row and re-checks open state and `clock_timestamp()` within `[starts_at, ends_at)`; community membership when scoped; unique participation with stable `already_participating` error. | `authenticated` |
| `submit_challenge(p_challenge_id, p_entry)` | Locks the challenge and re-checks the clock; existing participant; membership still active; validates entry length; updates one row only. | `authenticated` |
| `withdraw_challenge(p_challenge_id)` | Locks the challenge and re-checks the clock; existing participant; `withdrawn` status transition on the same row, idempotent while open, rejected after `ends_at`. | `authenticated` |
| `reactivate_challenge_participation(p_challenge_id)` | Locks the challenge and re-checks the clock; requires a `withdrawn` row and re-verifies membership; sets `joined` on the same row. Rejects `disqualified` rows and banned/removed members; never inserts a duplicate. | `authenticated` |
| `moderate_challenge_participation(p_challenge_id, p_user_id, p_action)` | `private.can_manage_challenge(challenge_id)` or platform moderator; disqualify/restore; audited action. | `authenticated` |
| `get_challenge_participant_count(p_challenge_id)` | `private.can_view_challenge(challenge_id)`; count only. | `authenticated` |
| `create_report(...)` | Onboarded active account; target visibility validated through the same helper used by post/comment lookups (`private.can_view_post`, `private.can_view_comment`) or `private.can_view_profile` for user targets; derives community scope; prevents duplicate active reports. A missing, hidden, private or inaccessible target returns one uniform `target_not_available` error. | `authenticated` |
| `resolve_report(p_report_id, p_outcome, p_notes)` | Platform moderator, or community moderator/admin for a community-scoped report; writes audit; never returns reporter identity to community roles. | `authenticated` |
| `assign_report(p_report_id, p_assignee_id)` | Platform moderator; assignee is an active platform moderator; no self-escalation. | `authenticated` |
| `moderate_post(p_post_id, p_action, p_reason)` | Platform moderator or community moderator/admin of the post's community; writes append-only action; does not return or reveal private ownership of either post type. `SECURITY DEFINER`, `search_path=''`. **Community locking (H1/H-N3):** for community-scoped `removed→published` restoration of an anonymous post, locks `communities FOR UPDATE` before checking (conceptual `communities`→`posts`, actual target-first not guaranteed, §2.2.1); **re-validates `private.community_allows_anonymous` + `visibility='public'` + community not deleted + live/ownership under lock; not relying on earlier check; `posts_anonymous_community_guard` re-checks; cannot create anonymous-in-members-only; recheck-after-lock; `READ COMMITTED` snapshot; not proven; runtime** (§2.2.1.2). | `authenticated` |
| `moderate_comment(p_comment_id, p_action, p_reason)` | Platform moderator or community moderator/admin of the comment's post community; writes append-only action. | `authenticated` |
| `warn_user(p_user_id, p_reason)` | Platform moderator; target is not self; writes append-only action. | `authenticated` |
| `suspend_user(p_user_id, p_until, p_reason)` | Platform moderator; target is not self; writes state and append-only action. | `authenticated` |
| `ban_user(p_user_id, p_reason)` | Platform moderator; target is not self; writes state and append-only action. | `authenticated` |
| `unban_user(p_user_id, p_reason)` | Platform moderator; target is banned; writes state and append-only action. | `authenticated` |
| `moderation_resolve_post_author(p_post_id, p_reason)` | Platform moderator only; requires reason; named posts with a `post_authors` row only; inserts a `resolve_post_author` audit row in the same transaction before returning; audit failure rolls back and returns no identity; missing/wrong-type returns a uniform `post_author_not_available` error with no audit row. | `authenticated` |
| `moderation_resolve_anonymous_post_author(p_post_id, p_reason)` | Platform moderator only; requires reason; anonymous posts with an `anonymous_post_owners` row only; inserts an immutable `resolve_post_author` audit row in the same transaction before returning; audit failure rolls back and returns no identity; never exposes the owner to community moderators or other clients; missing/wrong-type returns the same uniform error. | `authenticated` |
| `get_follow_counts(p_user_id)` | `private.can_view_profile(p_user_id)`; aggregate follower/following counts only; hidden, private, inaccessible and nonexistent profiles all return the same `profile_not_available` error. | `authenticated` |
| `get_community_member_count(p_community_id)` | `private.can_view_community_details(community_id)`; count only, with uniform `community_details_not_available` for non-members. | `authenticated` |

Membership joining is **RPC-only** via `join_community(p_slug)`; there is no
client `INSERT` policy on `community_members`. Ordinary self-leaving remains a
direct self-service `DELETE` (`community_members_delete_self`, self-only,
last-admin-guarded). Manager role changes, bans, unbans and removals are
RPC-only, audited and are not direct table writes.

Target parameters such as `p_user_id` in moderation RPCs identify the affected
user, not the caller. The actor is always `auth.uid()`; no RPC accepts an actor
id.

IDOR and enumeration control (H6): every RPC that accepts a user-supplied id —
including `get_follow_counts`, `create_report`, post/comment lookups and any
future profile-targeting RPC — must call `private.can_view_profile`,
`private.can_view_post` or `private.can_view_comment` before returning data or
performing a write. All denial cases (hidden, private, inaccessible or
nonexistent target) map to a single stable error for that RPC family:
`profile_not_available`, `target_not_available`, `post_not_found_or_unauthorized`
or the poll/challenge taxonomy already defined. Error text, SQLSTATE and timing
shape must not reveal which case applied. Aggregate counts are returned only for
visible targets. Direct table reads are covered by RLS with the same visibility
helpers, so an RPC cannot be used to confirm the existence of a row that RLS
would hide.

Every RPC must:

- derive the actor from `auth.uid()`;
- check account state and onboarding;
- validate all identifiers and target ownership/visibility;
- enforce length and status constraints;
- use a single transaction;
- avoid dynamic SQL;
- return only the minimum data needed;
- be granted to `authenticated` only after `EXECUTE` is revoked from `PUBLIC`,
  `anon` and `authenticated`; never grant to `PUBLIC` or `anon`;
- have a pinned `search_path = ''`;
- have every overload revoked explicitly by signature before any grant.

The RPC inventory above is exhaustive for the MVP. There is no Daily Drops RPC,
no media-upload or storage RPC, no Realtime subscription RPC, no public
directory RPC, no username-change RPC, no edit-history RPC and no
multiple-choice-vote RPC. Platform moderator roles are granted only after MFA is
enforced on the account (an operational launch control); the database checks the
role and does not claim to verify MFA state itself.

`service_role` is not a client role. If a server job must call a function, grant
that function to `service_role` explicitly; do not restore a `PUBLIC` grant to
make server access work.

RPC authority and privacy invariants:

- Every function in this table has an explicit `GRANT EXECUTE ... TO
  authenticated` and no grant to `PUBLIC`, `anon` or `service_role`. A function
  outside this table has no client execute grant except the named `private` RLS
  helpers. A server-only function is granted to `service_role` separately and
  explicitly; it is not added here.
- Community-scoped moderation cannot grant platform authority. No RPC writes
  `user_roles` for a platform role; `set_community_member_role` changes only
  `community_members.role`, and platform actions require
  `private.is_platform_moderator()`.
- Community moderators and admins never receive reporter identity from
  `list_community_reports` or `resolve_report`. Only platform moderators can read
  full reports and assignments.
- Only `moderation_resolve_post_author` and
  `moderation_resolve_anonymous_post_author` return a private owner id; both are
  platform-only, require a reason and insert `resolve_post_author` in the same
  transaction before returning; audit failure rolls back with no identity.
  `manage_anonymous_post` confirms ownership without returning an owner id. No
  other RPC or policy helper returns an owner id.
- `service_role` receives no RPC execute grant by default. A server-only function
  is granted to `service_role` explicitly and is not part of the client-callable
  inventory.

### 7.3 Views

- `public.posts_feed` — `security_invoker = true`; joins `posts` to `profiles`
  only through the display `author_id`. Anonymous posts have null author fields.
  Created in migration 0016. The explicit `GRANT SELECT ON public.posts_feed TO
  authenticated` is applied in 0016 (not earlier and not to `anon`): the view
  keeps `security_invoker = true`, so RLS on `posts` and `profiles` still applies
  to the caller and a row hidden by base-table RLS is not returned through the
  view. There is no `anon` grant. The view exposes no `post_authors` or
  `anonymous_post_owners` field or join, and no other ownership identifier.
- No view joins `post_authors`, `anonymous_post_owners`, `profile_private`,
  `account_states`, `user_roles`, `reports` or `moderation_actions` for ordinary
  users.
- Any future view must be `security_invoker = true` unless a documented,
  reviewed security-definer view is unavoidable.

### 7.4 Triggers

- `private.set_updated_at()` on every table with `updated_at`. Its schema,
  signature, body, owner and execution privileges are specified in migration plan
  §2.2.6; the function is created in 0001 after default revokes and triggers are
  attached in the table migrations and 0012.
- `private.handle_new_user()` on `auth.users` inserts an incomplete `profiles`
  row with null `username` and null `display_name`, a `profile_private` row with
  null `date_of_birth` and null `onboarding_completed_at`, an `account_states`
  row with status `onboarding`, and default `user_preferences`. Its full
  behavior, ownership and required `auth.users` trigger privileges are specified
  in migration plan §2.2.7; no placeholder username is invented and no client
  execute grant is given.
- `profile_private_dob_guard()` (CB3) is a **`BEFORE INSERT OR UPDATE`** trigger
  on `profile_private`, `SECURITY DEFINER`, `SET search_path=''`, no client
  execute. Timing/events explicit. It validates DOB immutable format/range
  (`date` type; `date_of_birth >= DATE '1900-01-01'`; NULL allowed
  pre-onboarding; **no clock-dependent expression in any `CHECK`**), rejects
  under-18 via **`private.is_18_plus(NEW.date_of_birth, current_date)`** (exact
  anniversary incl. Feb-29→Mar-1 non-leap §4.1.2; inclusive 18th-day; **not**
  `current_date - INTERVAL '18 years'` alone) and future DOB on every write,
  and **prevents DOB changes after onboarding** (`OLD.date_of_birth IS
  DISTINCT FROM NEW.date_of_birth` rejected once `onboarding_completed_at` is
  set or a DOB is recorded for onboarding; DOB cannot be changed/cleared/nulled;
  `onboarding_completed_at` immutable; no client write path; only explicitly
  authorized+reviewed process may alter DOB — none designed). Clock reads in
  trigger, not `CHECK`.
  **`onboarding_completed_at` hardening:** reject `onboarding_completed_at IS
  NOT NULL` if `date_of_birth` NULL; reject `onboarding_completed_at IS NOT
  NULL` if NOT `is_18_plus(NEW.date_of_birth, current_date)`; **only
  `complete_onboarding` may set `onboarding_completed_at`** (no alternate;
  no client `profile_private` write; no exposed RPC sets onboarding context;
  service-role + migration-owner explicit §4.1.2; no custom GUC authorization
  proof; `profile_private_dob_guard` can't prove which `SECURITY DEFINER` RPC
  initiated a write + can't prove no unintended privileged `SECURITY DEFINER`
  (impl + catalog inspection); trusted `service_role` privilege review;
  trusted owner outside malicious-client model; `FORCE RLS` not enough;
  **Architecture decision accepted; implementation and runtime verification
  pending**; not runtime-verified); `onboarding_completed_at` once non-null
  immutable.
  **No circular dependency:** does **not** call `private.is_onboarded()`; uses
  `OLD.*`, `NEW.*`, `is_18_plus`, `is_leap_year`, `birthday_in_year`,
  `eighteenth_birthday`. 18+ also validated in `complete_onboarding`;
  `private.is_onboarded()` re-checks 18+ + cannot treat underage as onboarded.
  CB3 boundary + Feb-29 tests documented; not run. Legal review of age
  assurance (jurisdiction-specific; not universal legal rule) required.
- `community_created_add_admin()` is **`AFTER INSERT`** on `communities`. Inserts
  creator as active `admin` `role='member'`→`admin`, no permanent privilege;
  role transfer admin RPC; last-admin guard. `communities` just inserted + held;
  inserts `community_members`; FK `FOR KEY SHARE` on `communities`;
  `community_member_guard` `BEFORE` re-takes `communities`; conceptual
  `communities`→`community_members`, not guaranteed; ordering vs
  `community_member_guard`/`community_visibility_anonymous_guard`/
  `set_updated_at` not assumed; last-admin ok new community.
- `community_member_guard()` is **`BEFORE INSERT OR UPDATE OR DELETE`** on
  `community_members`. Protects last active admin + rejects illegal role/status
  transitions. It shares §4.3.1.1/§2.2.1. **Target `community_members` row is
  locked before this `BEFORE` trigger**; then when parent `communities` exists
  it uses/keeps `communities FOR UPDATE` + rechecks last-active-admin **after**
  acquiring it + `READ COMMITTED`. **Conceptual `communities`→
  `community_members`, NOT guaranteed; raw self-leave locks `community_members`
  first → possible ABBA; non-locking parent read; retries; unresolved runtime.**
  Concurrent last-admin removals / self-leave / `join_community` /
  `set_community_member_*` serialize on community row; **last-admin invariant
  required; not proven deadlock-free.**
  **Privileged role boundaries (four-level trust model).** Distinguish **untrusted
  Android client** vs **authenticated app user** vs **trusted server-side
  `service_role`** vs **trusted migration/object owner / database admin**.
  **`service_role`:** server-only; not client; `BYPASSRLS`; `PUBLIC` `EXECUTE`
  revoked; `REVOKE` table write + `GRANT` explicitly; **`BYPASSRLS` does NOT
  itself grant table privileges**; trusted; **service-role direct table write
  bypasses RPC authorization + can bypass `moderation_actions` audit**;
  `community_member_guard` **still fires**; can't prove no trusted write; can't
  rely on trigger alone; can't prove no-audit; not `auth.uid()`. **Migration/
  object owner owns tables/triggers/`SECURITY DEFINER`, can `set_config`, can
  `ALTER TABLE … DISABLE TRIGGER`, can `DROP`, can `GRANT`, can bypass RLS;
  `FORCE ROW LEVEL SECURITY` does NOT prevent table-owner trigger disabling or
  all privileged bypass; trusted infrastructure; NOT defended against (Round 8);
  not client; no `SET ROLE`.** Privileged operational controls + inspection
  `pg_proc.proowner`,`pg_auth_members`,`pg_default_acl`,`has_function_privilege`
  + runtime; no `FORCE ROW LEVEL SECURITY` claim.
  **`community_member_guard` cannot reliably identify which RPC caused a row
  update merely from the fact that the update occurred.** It cannot distinguish
  `set_community_member_role`, `set_community_member_status`, `join_community`,
  `community_remove`, another `SECURITY DEFINER`, privileged direct
  `service_role`/migration-owner write, trusted maintenance,
  `community_created_add_admin`, `ON CONFLICT DO UPDATE`, `set_updated_at`, or
  `ON DELETE CASCADE`. **No custom GUC / caller-identification mechanism is
  invented.** It enforces invariants (last-admin, transitions, immutability,
  `community_remove` reset, elevated-reactivation reject, `community_id`/
  `user_id`, ...) on the row change, not authorization-of-caller-RPC.

  **Intended transition policy (documented intent; enforceability of caller-
  RPC distinction UNRESOLVED; defence-in-depth; not proven; runtime):**
  - **Ordinary clients cannot directly write `community_members`** (no policy/
  grant; `anon`/`authenticated`).
  - **`join_community` cannot normalize an elevated retained-`left` role**;
  `ON CONFLICT WHERE status='left'` doesn't set `role`; reactivation `role<>'member'`
  rejected.
  - **`set_community_member_role` operates on active memberships** (not `left`).
  - **`set_community_member_status` cannot silently normalize retained-`left`
  roles**; it can `community_remove`→`left`+reset `role='member'`; no role on
  retained-left elevated.
  - **Exceptional retained-`left` elevated→`member` normalization (Round 8
  Decision B) is NOT a client RPC and NOT an automatic app path; only trusted
  approved audited maintenance (trusted infra operator; atomic; `community_role_change`
  same-txn + rollback; `community_member_guard`; `set_community_member_role`
  NOT used for `left`); no MVP `repair_retained_left_role`.** retained-left stays `left`.
  - **Privileged `service_role` + migration-owner paths are separate trust
  boundaries**; can't prove no bypass; **migration owner can `ALTER TABLE …
  DISABLE TRIGGER`; `FORCE ROW LEVEL SECURITY` does not prevent**; trigger
  can't reliably identify caller-RPC; no client.
  **`community_member_guard` itself still rejects illegal transitions +
  can't distinguish caller. Classification (Round 9.2):** `community_member_guard`
  caller-identification limitation is **NOT relied upon for client-facing
  safety.** Client-facing safety is enforced separately: **no ordinary-client
  direct write** (no `anon`/`authenticated` policy + no `GRANT`);
  `communities`/`community_members` RLS; `SECURITY DEFINER` `PUBLIC`-`EXECUTE`
  revoked + `authenticated`-only authorized RPCs + `auth.uid()`; `search_path=''`;
  `join_community` fails closed `status='left' AND role<>'member'`; no automatic
  normalization; no automatic reactivation/unban; **no MVP `repair_retained_left_role`;
  retained-left elevated→member NOT exposed to any client-callable RPC;**
  `set_community_member_role` active-only; `set_community_member_status` can't
  silently normalize; `community_remove` reset; `community_member_guard`
  invariant checks (last-admin, transitions, `community_id`/`user_id`, `ON
  DELETE CASCADE` parent-absent); append-only `moderation_actions`.
  **`community_member_guard` cannot reliably identify which `SECURITY DEFINER`
  initiated a write**; cannot prove no unintended privileged `SECURITY
  DEFINER`; cannot prove only trusted maintenance; cannot verify audit
  presence; cannot stop `service_role`/owner. **This is explicitly accepted
  trusted-infrastructure + defense-in-depth + unresolved implementation
  verification (not a proven client-facing vulnerability in documented MVP;
  not a safe-production claim); NOT a relabeling of a client-facing hole;
  cannot stop trusted owner `ALTER TABLE DISABLE TRIGGER`,`DROP`,`GRANT`,
  `BYPASSRLS`,`set_config`; `FORCE ROW LEVEL SECURITY` not enough; trusted
  `service_role` + migration-owner separate trusted boundaries; not claiming
  PostgreSQL prevents.**
  **Retained as `UNRESOLVED IMPLEMENTATION BLOCKER` (Round 9.1 preserved) +
  runtime verification required**, now classified; NOT a relabeled
  client-facing hole. Cannot safely remove.
  Reasoning: no client bypass proven in documented MVP + trusted-infra +
  fail-closed + no MVP normalization RPC + append-only audit; BUT can't prove
  no unintended `SECURITY DEFINER`, can't identify caller, can't verify
  audit, can't stop trusted `service_role`/owner, can't prove ordering/no-ABBA.
  **Implementation + catalog inspection + runtime two-session + no-`DISABLE
  TRIGGER` + `pg_proc.proowner`,`pg_auth_members`,`pg_default_acl`,
  `has_function_privilege`,`has_table_privilege`,`PUBLIC` `EXECUTE` revoked +
  approved trusted-maintenance policy + verify no unintended `SECURITY
  DEFINER` + verify `moderation_actions` + `community_member_guard` ordering
  required before production; can begin isolated local verification.**

  **`community_remove` reset `role='member'`.**
  **Reactivating `left`→active/pending rejected if `role <> 'member'`**;
  fail-closed (`community_not_available`); `join_community` can't normalize;
  no automatic reactivation; exceptional trusted approved audited maintenance
  (§4.3.2.1); not sole safeguard; `set_community_member_role` NOT used for
  `left`.
  For `BEFORE DELETE` parent-community hard-delete cascade: non-raising
  parent-existence check; parent `communities` already absent → permit; no
  `FOR UPDATE` on absent parent; parent-cascade only exception to last-admin.
  `join_community` never bypasses; `left` rechecks bans; `banned` not
  reactivated; history not erased.
  **Ordering with `community_created_add_admin`/`community_visibility_anonymous_guard`/
  `set_updated_at`/other triggers not assumed.**
- `blocks_cleanup()` removes follows and notifications between the two users.
- `posts_immutable_fields()` rejects changes to `is_anonymous`, `post_type`,
  `community_id` and `author_id` after insert. It permits the `author_id` nulling
  only for the documented FK cascade: OLD non-null, NEW null, the old profile row
  absent and all unrelated post columns unchanged. Direct nulling by any caller,
  including privileged accidental updates, is rejected. There is no ownership
  fallback trigger; ownership rows are created only by the two creation RPCs.
- `community_visibility_anonymous_guard()` is a **`BEFORE UPDATE OF visibility`**
  trigger on `communities`. **Required invariant (not weakened):** a community
  cannot become `members_only` while it contains a **live anonymous post**;
  `NEW.visibility='members_only' AND OLD.visibility='public'`, reject if any
  **live anonymous post**, `anonymous_community_not_allowed`. `SECURITY
  DEFINER`, `search_path=''`, no client execute.
  **Locking + recheck (honest; NOT claiming PG auto-fresh-snapshot; not proven):**
  `communities` target already locked by `UPDATE`; re-take `communities
  FOR UPDATE`; **re-read/recheck `posts` AFTER acquiring `communities` lock**
  (`community_allows_anonymous` for anonymous; live-anonymous scan); conceptual
  `communities`→`posts`, actual target-first, not guaranteed; `posts.community_id`
  FK `FOR KEY_SHARE` conflicts with `FOR UPDATE`, serializing concurrent
  anonymous insert; `posts_anonymous_community_guard` re-checks under
  `communities FOR UPDATE`. **`READ COMMITTED` statement snapshot; trigger
  `posts` read NOT guaranteed fresh after lock wait (§2.2.1f); recheck-after-lock
  intended; NOT proven here.**
  **ABBA/deadlock + transaction retry possible; not asserted impossible.**
  **Concurrency assumption + unresolved:** exact PostgreSQL snapshot/trigger
  ordering must be **runtime-verified**; current documented strategy intends
  serialization + recheck, but **does not prove** concurrent anonymous insert
  + `public→members_only` cannot both commit; **do not claim both cannot
  commit**; required two-session tests (§7.4-H1/migration). Invariant itself
  remains required; not weakened.
  **Ordering vs `posts_anonymous_community_guard`/`post_ownership_validate`/
  `community_member_guard`/`set_updated_at` not assumed; `READ COMMITTED`.**
  **Live anonymous post** = `posts.is_anonymous = true AND deleted_at IS NULL
  AND status <> 'deleted'`. **Anonymous post states for this trigger:**
  - **published** anonymous post: blocks `public→members_only`.
  - **soft-deleted** anonymous post (`status='deleted'`, `deleted_at` NOT NULL):
    not live; does not block. (Remains, anonymised, in the community.)
  - **moderator-`hidden`** anonymous post: not publicly visible, but still a
    live anonymous post in the community; blocks (restoration must not produce
    anonymous-in-members-only).
  - **moderator-`removed`** anonymous post: not publicly visible, but still a
    live anonymous post in the community; blocks; `moderate_post` restoring
    `removed→published` re-checks `private.community_allows_anonymous` before
    restoring and cannot create anonymous-in-members-only.
  - **deleted-author** anonymous post (`is_anonymous=true`, `deleted_at IS NULL`,
    `status <> 'deleted'`, `anonymous_post_owners` removed by account cascade):
    still a live anonymous post; blocks. No ownership/resolution is retained.
  Preserve the public-community-only anonymous-post rule.
- `posts_anonymous_community_guard()` is defence in depth for the approved
  anonymous-post scope. On insert it calls
  `private.community_allows_anonymous(NEW.community_id)` for an anonymous post
  and rejects a `members_only` community, a global post (`community_id IS NULL`)
  or a missing community with `anonymous_community_not_allowed`. An anonymous
  post is allowed only in a `visibility = 'public'` community. It performs a
  non-raising lookup and acquires `FOR UPDATE` on the `communities` row
  (community-row lock; conceptual `communities`->`posts`, **actual target `posts`
  first, not guaranteed**; `posts.community_id` FK `FOR KEY_SHARE`;
  `READ COMMITTED` snapshot; recheck-after-lock; not proven snapshot-fresh)
  so a concurrently deleted community does not produce a misleading error and
  anonymous-post creation serializes with `community_visibility_anonymous_guard`;
  the creation RPC, which locks `communities FOR UPDATE`, remains the
  authoritative check; `posts_anonymous_community_guard` is **not the sole
  guarantee**. `BEFORE INSERT` + restoration re-check (not `AFTER`); trigger
  ordering not assumed. On a `moderate_post` `removed→published` restoration
  of an anonymous post it re-checks `private.community_allows_anonymous`
  before restoring (no anonymous-in-members-only); see moderate restoration.
- `ownership_immutable()` rejects changing `post_id` or `author_id` on either
  `post_authors` or `anonymous_post_owners`. Deletion remains available to
  post/account cascades.
- `post_ownership_validate()` is a **deferred `AFTER` constraint trigger**
  (`DEFERRABLE INITIALLY DEFERRED`, `FOR EACH ROW`) on `posts`, `post_authors`
  and `anonymous_post_owners`. Timing explicit. It enforces the four ownership
  states in §4.4.4 **at commit**, skips posts that no longer exist and catches
  bypass paths before commit. Reads `post_authors`/`anonymous_post_owners`;
  ordering vs cascades not assumed; not proven.
- `comments_validate_parent()` ensures a reply belongs to the same post.
- `poll_options_validate_count()` is a deferred constraint trigger enforcing
  2-10 options. At commit it checks whether the referenced poll still exists; a
  poll removed by a parent post/poll cascade is skipped rather than reported as
  having fewer than two options.
- `poll_vote_mark_first()` is a `BEFORE INSERT` trigger on `poll_votes`. It calls
  `private.lock_poll_for_update(NEW.poll_id)`, checks for an existing
  `(poll_id, user_id)` vote under that lock and, only when no vote exists, sets
  `polls.first_vote_at` if null. It is idempotent and never clears the marker. A
  duplicate insert therefore cannot mark the poll when its `ON CONFLICT` clause
  turns the insert into a no-op.
- `poll_first_vote_immutable()` is a `BEFORE UPDATE OF first_vote_at` trigger on
  `polls`; it rejects clearing or changing a non-null marker.
- `poll_lock_after_vote()` runs as a `BEFORE UPDATE OF question` trigger on
  `polls` and `BEFORE INSERT OR UPDATE OR DELETE` on `poll_options`. For
  INSERT/UPDATE paths it locks the poll row and re-checks `first_vote_at`. For a
  direct option DELETE it uses a **non-raising** parent lookup:
  - parent poll absent: return `OLD` and permit the child deletion, which is the
    parent-cascade/orphan case;
  - parent poll present and `first_vote_at IS NOT NULL`: raise
    `option_locked_after_first_vote`;
  - parent poll present and `first_vote_at IS NULL`: permit the deletion.

  The helper `private.lock_poll_for_update` is not called on the DELETE path
  because it raises on a missing poll. A separate trigger rejects any change to
  `poll_options.poll_id`. `poll_lock_after_vote()` is column-specific, does not
  fire for `closed_at` updates, and is defence in depth for writes that bypass
  `edit_poll`.
- `poll_options_immutable_poll_id()` rejects reassignment of an option to a
  different poll. `edit_poll` replaces options instead.
- `moderation_actions_immutable()` rejects all UPDATEs and DELETEs of audit rows
  except the four documented FK-driven null transitions. For `community_id`,
  `actor_id`, `report_id` and `reverses_action_id` it permits only OLD non-null,
  NEW null, with the referenced row gone and every other column unchanged;
  the community snapshots remain immutable. A direct DELETE is always rejected.
- `challenge_participation_guard()` enforces open challenges, membership and
  status transitions.
- Notification triggers create notifications after reactions, comments and
  follows. They check self-notification and block relationships and never place
  anonymous authorship in a payload.
- All trigger functions are `SECURITY DEFINER` with pinned `search_path` and are
  not executable by clients. Trigger firing is engine-driven and does not check
  the invoking client's `EXECUTE` privilege; `EXECUTE` is required when the
  object-owner role creates the trigger, not when it fires. Revoking client
  execute therefore does not disable a trigger.

### 7.5 Grants and function privileges

PostgreSQL grants `EXECUTE` on new functions to `PUBLIC` by default. Supabase
also creates default table and sequence grants. The migration set must revoke
these defaults before granting anything.

`FORCE ROW LEVEL SECURITY` is deliberately not enabled. The configured object
owner must be able to maintain tables, run triggers and perform server-side
cleanup; applying policies to that owner would break maintenance. This is safe
only because no runtime role owns a table, has `CREATE` on `public` or `private`,
or can `SET ROLE` to the owner. `anon` and `authenticated` are the client roles;
`service_role` is server-only but still has no schema `CREATE` or `private`
`USAGE` in 0001. If a client-facing role were ever made an object owner, `FORCE
ROW LEVEL SECURITY` must be enabled and the entire matrix re-reviewed. This
justification is recorded in RLS matrix §1.2 and must be re-confirmed in the 0015
grant review.

Every `SECURITY DEFINER` function requires a recorded review before merge:
schema and signature, owner, pinned empty `search_path`, actor derivation from
`auth.uid()` (or an explicit note that no actor is derived, as for locking and
validation helpers), authority check, tables accessed, whether it bypasses RLS,
exact `EXECUTE` grants by role, and direct tests. No definer function may accept
an actor id, and only the two platform-only audited resolution RPCs may return
an owner id. Adding or changing a definer function requires a new review; the
function privilege review gate below is the enforcement point.

Choose the object-owner role explicitly. For local LOOPLY objects, the approved
Migration 0001 owner and sole object creator is `postgres` (not a superuser).
The PostgreSQL 17.12 preflight was a read-only local inspection recorded in
`migration-plan.md` §2.2.8; it made no privilege changes and did not itself
execute a migration. Migration 0001 was subsequently applied to the disposable
local test stack. The preflight is not production evidence or production
approval. Production ownership is separate and unapproved. No alternative
migration-owner role is selected. Record every additional creator role,
including any server job role, and configure it explicitly. Do not allow
ordinary LOOPLY objects to be created by `supabase_admin` or
`supabase_auth_admin`, and do not alter their Supabase-managed defaults or
schemas. Runtime roles (`PUBLIC`, `anon`, `authenticated`, `service_role`) must
have no `CREATE` on `public` or `private`; 0001 revokes both and verification
must check both, including `service_role`. Do not assume `service_role` has or
lacks `CREATE` in every environment. Ownership, privileges, and default ACLs
must be independently verified before any future migration in its target
environment.

Before any schema-wide existing-object revoke on `public` or `private`, verify
that the target schema is empty or contains only approved LOOPLY objects. If
this cannot be established, scope revokes to confirmed LOOPLY-owned objects
instead. Do not imply that production satisfies this precondition. The local
preflight recorded no LOOPLY tables in `public`, which is not a production
guarantee. Migration 0001 created the `private` schema and the
`private.set_updated_at()` helper; no application tables have been created
there.

Existing objects and future objects need separate statements:

```sql
-- Existing objects: revoke current ACLs. Precondition: schema empty or approved LOOPLY-only.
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
-- No private USAGE is granted in 0001; revisit later only after helper design.
-- Approved corrective migration (20261210000100_public_schema_usage_correction.sql):
-- revoke usage on schema public from PUBLIC, anon; grant usage to authenticated, service_role;
-- revoke create on schema public from PUBLIC, anon, authenticated, service_role. Migration 0001 unchanged.
-- Verified applied on disposable local stack looply-mig0001-test only (read-only inspection, transaction_read_only=on); not remote/staging/production verification.

-- Approved public-schema permission matrix (verified on looply-mig0001-test only; migration history does not prove other environments):
-- | Role          | public USAGE | public CREATE |
-- | PUBLIC        | REVOKED      | REVOKED       |
-- | anon          | REVOKED      | REVOKED       |
-- | authenticated | GRANTED      | REVOKED       |
-- | service_role  | GRANTED      | REVOKED       |

-- Future objects: global defaults for the local creator (separate statements).
alter default privileges for role postgres
  revoke all on tables from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres
  revoke all on sequences from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres
  revoke all on functions from PUBLIC, anon, authenticated, service_role;

-- Future objects: public per-schema defaults for the local creator (separate statements).
-- Both global and IN SCHEMA public revokes are required because per-schema defaults are additive.
alter default privileges for role postgres in schema public
  revoke all on tables from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke all on sequences from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke all on functions from PUBLIC, anon, authenticated, service_role;
```

Existing-object revokes change only objects that already exist. Global default
privileges and per-schema default privileges are separate entries; per-schema
defaults are additive to global defaults. For local LOOPLY objects created by
`postgres` in `public`, both the global `FOR ROLE postgres` revokes and the
`FOR ROLE postgres IN SCHEMA public` revokes are required: the global revoke
alone does not remove the existing `postgres|public` grants, and a per-schema
revoke alone cannot cancel a global grant. Cover tables, sequences and functions,
and revoke `PUBLIC`, `anon`, `authenticated` and `service_role` as applicable.
Do not blanket-alter defaults belonging to Supabase-managed roles or schemas;
repeat both blocks only for confirmed LOOPLY creator roles.
`ALTER DEFAULT PRIVILEGES FOR ROLE ...` requires membership in the target role or
superuser rights; run it as the owner role or an administrator.

`PUBLIC` is a pseudo-role that includes every role, so revoking only from `anon`
and `authenticated` is insufficient. Default privileges are scoped to the role
that creates the object. Repeat both the global and `IN SCHEMA public` blocks for
every confirmed LOOPLY object-creator role. An object created by a role that was
not configured retains the built-in defaults; schema-specific settings do not
protect it. Audit object owners (`pg_proc.proowner`, `pg_class.relowner`) and
remove `CREATE` from runtime roles or configure each owner.

Then grant per table and per column. `anon` receives no table, sequence or
function access. The `authenticated` role receives:

- `SELECT` on public profile, post, comment, challenge and poll metadata, subject
  to RLS;
- On `communities`, **no table-level `SELECT` grant** is made to `authenticated`
  if it would expose private columns. Only the column-level grant
  `SELECT (name, slug)` is applied in 0015; `id` is not granted for public
  discovery. Detailed columns (`description`, `avatar_url`, `cover_url`,
  `visibility`, `join_policy`) are exposed solely through
  `public.get_community_details` after `private.can_view_community_details`
  succeeds; rules and member count follow the same detail rule. This prevents a
  broad grant from exposing private metadata;
- `SELECT` on `public.posts_feed` in migration 0016 only, with `security_invoker
  = true` retained, no `anon` grant and no ownership field; base-table RLS still
  applies to the caller (§7.3);
- `SELECT` on own private rows and own reactions/votes/notifications;
- `INSERT`, `UPDATE`, `DELETE` only on the simple self-owned tables documented in
  the RLS matrix;
- `UPDATE` only on approved columns such as profile presentation fields, post
  content and comment content;
- no `INSERT`, `UPDATE` or `DELETE` on `polls`, `poll_options` or `poll_votes`;
- `EXECUTE` only on the public RPCs listed in §7.2 and the specific `private`
  helpers that RLS policies require, after explicit revokes.

Public RPC grants must be per signature:

```sql
revoke all on function public.cast_poll_vote(uuid, uuid)
  from PUBLIC, anon, authenticated, service_role;
grant execute on function public.cast_poll_vote(uuid, uuid)
  to authenticated;
```

Do not grant `USAGE` on the `private` schema to `authenticated` in Migration
0001. A later reviewed migration, after the 0011 helper inventory and security
review and before any 0014 policy that calls a private helper, may grant `USAGE`
only if required, and may then grant `EXECUTE` only on individually reviewed
helper signatures. Do not grant execute on `private.lock_poll_for_update`,
trigger functions or other internal helpers. Trigger firing is not a client
function call: the engine invokes the trigger function directly, and the
client's `EXECUTE` privilege is not checked at fire time. `EXECUTE` is
required when the object-owner role creates the trigger. Revoking client
execute therefore does not disable the trigger.

Function privilege matrix:

| Function class | `PUBLIC` | `anon` | `authenticated` | `service_role` |
| --- | --- | --- | --- | --- |
| Public RPCs listed in §7.2 | no | no | execute | no by default; explicit only |
| RLS helpers in `private` | no | no | execute only on named helpers | no by default |
| Trigger functions | no | no | no | no by default; triggers still fire internally |
| `private.lock_poll_for_update` | no | no | no | no by default |
| Anonymous ownership helpers and `private.record_anonymous_post_owner` | no | no | no | no by default |
| Other internal functions | no | no | no | explicit only |

`service_role` is server-only. Grant a function to `service_role` explicitly if a
server job needs it; never rely on a `PUBLIC` grant. No client role receives
`TRUNCATE`, `REFERENCES`, `TRIGGER`, table ownership, `BYPASSRLS` or `SET ROLE`.

Function privilege review gate:

- **No `repair_retained_left_role` in MVP** (Round 8 Decision B); no such
  function; retained-left elevated handled fail-closed + trusted audited
  maintenance; no `PUBLIC` `EXECUTE`.
- Every definer RPC per-signature review: revoke `PUBLIC`, `anon`,
  `authenticated`, `service_role`, then grant only intended; review actual owner
  plus effective role membership (`pg_proc.proowner`,`pg_auth_members`,
  `pg_has_role`,`has_function_privilege`,`pg_default_acl`); no unintended
  overload; no alternate signature; `search_path=''`; `service_role` not granted
  by default; **not claimed applied.**
- Every RPC in §7.2 has an explicit `GRANT EXECUTE ... TO authenticated` and no
  grant to `PUBLIC` or `anon`.
- A `private` helper is granted to `authenticated` only when an RLS policy
  references it; do not grant the whole helper set.
- Trigger functions, `private.lock_poll_for_update` and other internal functions
  have no client execute grant.
- No `GRANT EXECUTE ... TO PUBLIC` or `TO anon` remains anywhere.
- `service_role` grants are explicit, server-only and not part of the
  client-callable inventory.

Verify grants with `has_function_privilege` for every public RPC and every
internal function. After a fresh migration, create a disposable function as each
configured owner role and assert that `PUBLIC`, `anon`, `authenticated` and
`service_role` cannot execute it by default; inspect both global and
`postgres|public` `pg_default_acl` entries as supporting evidence. A function
that is not executable by `PUBLIC`, `anon`, `authenticated` or `service_role` by
default, then explicitly granted only where intended, is the required end state.
Also verify schema ACLs: inspect `nspacl` for `PUBLIC` and use
`has_schema_privilege` for `anon`, `authenticated` and `service_role`; `CREATE`
must be false on both `public` and `private` for all four, including both
`service_role` checks. Do not infer schema `CREATE` from the local preflight; it
did not establish production or post-migration ACLs.

## 8. Performance and indexing plan

### 8.1 Pagination

All list endpoints use keyset pagination ordered by `(created_at DESC, id DESC)`
or `(created_at ASC, id ASC)`. The cursor is an opaque encoding of the last
timestamp and id. The query uses a row comparison:

```sql
where (created_at, id) < ($cursor_created_at, $cursor_id)
order by created_at desc, id desc
limit $page_size
```

Limits are capped (20-50 rows). Offset pagination is not used for feeds,
comments, notifications or moderation queues. Cursors are validated and rejected
if malformed.

### 8.2 Home feed

- Global feed: partial index on `posts (created_at DESC, id DESC)` where
  `status = 'published' AND community_id IS NULL`. Anonymous posts are not
  created on the global feed (anonymous posts require a public community);
  named global posts remain; `author_id` is null only for deleted-author named
  posts.
- Following feed: join `follows` to `posts` on `author_id` and use the partial
  index on `posts (author_id, created_at DESC, id DESC)` where
  `status = 'published' AND author_id IS NOT NULL`. Anonymous posts are
  deliberately excluded.
- The `follows` primary key supports the follower-to-following lookup.
- The feed view must not perform per-row author queries; it joins `profiles`
  once.

### 8.3 Community feed

- Index `(community_id, created_at DESC, id DESC)` where
  `status = 'published'` supports the community cursor.
- Membership checks use the `(community_id, user_id)` primary key or the partial
  active-member index.
- Members-only community content is filtered by `private.can_view_community`
  (public or active member) in RLS; public community content is visible to all
  authenticated users. Discovery by name/slug is a separate column-level path
  and does not grant content or detail access.

### 8.4 User profiles

- Profile lookup uses the primary key or the unique username index.
- Profile posts use `(author_id, created_at DESC, id DESC)` where
  `status = 'published' AND author_id IS NOT NULL`.
- Anonymous posts are not shown on public profiles. There is no dedicated
  anonymous-post query or RPC in the client inventory: the owner sees their own
  anonymous post through `private.can_view_post`/`private.owns_post` in the
  normal feed, which authorizes the row without returning an owner label. No
  client can query either ownership table directly; the `(author_id,
  created_at DESC)` indexes on those tables serve audited platform lookups only.
- Follower and following counts use `follows` indexes and an aggregate RPC.
  Counters are not denormalised at MVP.

### 8.5 Comments

- Top-level comment pagination uses
  `(post_id, created_at, id)` where `status = 'published'`.
- Reply pagination uses `(parent_comment_id, created_at, id)` where
  `status = 'published'`.
- Author history uses `(author_id, created_at DESC)`.
- Comment counts are aggregated by `post_id`; a future counter can be added with
  a trigger if profiling shows a need.

### 8.6 Poll results

- `poll_votes (poll_id, option_id)` supports `GROUP BY option_id`.
- The primary key `(poll_id, user_id)` supports duplicate prevention and
  "did I vote?" lookups.
- Results are computed on demand through a security-definer RPC. At MVP scale,
  aggregation is cheaper and simpler than a materialised counter. A cached
  results table can be added later if polls become very large.
- Poll options are ordered by `(poll_id, position)`.

### 8.7 Notifications

- `(recipient_id, created_at DESC, id DESC)` supports cursor pagination.
- Partial `(recipient_id)` where `read_at IS NULL` supports unread counts.
- Notifications retention uses the `created_at` index; any cleanup schedule is
  provisional and no irreversible purge until approved retention and external
  legal-hold procedures exist.

### 8.8 Search

- MVP discovery is **exact username and community-slug lookup only**; advanced
  or full-text search and public directories are deferred. Username and community
  slug lookups use the **functional unique `(pg_catalog.lower(...))` indexes** on `text`.
- `display_name` and community `name` search (e.g. `pg_trgm` GIN) is deferred to
  avoid an unused extension and unused indexes in the first migration. Public
  discovery still exposes only `name` + `slug`; member and follower directories
  remain private.
- Full-text post search is not in the MVP. If added later, use a generated
  `tsvector` column with a GIN index and keep it out of the hot feed path.

### 8.9 Moderation queues

- Reports: partial index on `(status, created_at)` where
  `status IN ('open', 'triaged')`.
- Report retention: index on `(resolved_at)` where `resolved_at IS NOT NULL`.
  Necessary index preserved; no unapproved purge deadline implied; provisional
  retention (§4.2.3, §9); no irreversible purge until approved retention and
  external legal-hold procedures exist.
- Community reports: `(community_id, status, created_at)`.
- Moderation actions: `(created_at DESC)`, `(target_type, target_id)` and
  `(actor_id, created_at DESC)`.
- Anonymous author access is not indexed for search; it is a point lookup by
  post id.

### 8.10 Operational notes

- Run `ANALYZE` after seed or bulk changes.
- Monitor slow queries with `pg_stat_statements` when available.
- Use Supabase connection pooling for the API. Long-running reports and
  maintenance jobs should not hold transactions open.
- Avoid per-row RLS helper calls on very large scans. At MVP scale the helpers
  are acceptable; if a feed becomes hot, replace the per-row visibility check
  with a precomputed visibility column or a narrower policy and re-test
  isolation.
- Do not add denormalised counters, materialised views or fan-out tables before
  measured need.

## 9. Data retention summary

**All retention durations below are provisional and not finalised.** No
irreversible purge until approved retention and external legal-hold procedures
exist; durations require legal review; no retention duration is legally
concluded; no retention period is invented here. **Consistent rule:** no
irreversible purge until approved retention and external legal-hold procedures
exist. Account deletion anonymises retained authored content and
removes both named (`post_authors`) and anonymous (`anonymous_post_owners`)
ownership records appropriately while preserving database invariants.

| Data | Provisional retention | Notes |
| --- | --- | --- |
| `profiles`, `profile_private`, `user_preferences` | Account lifetime + provisional grace | Anonymise retained content; provisional; no invented period; no irreversible purge until approved retention and external legal-hold procedures exist. |
| `account_states`, `user_roles` | Account lifetime | Moderation history retained separately. |
| `account_deletion_requests` | Provisional after completion/cancellation; duration not finalised | Compliance evidence; no profile FK so the row survives account deletion; no invented retention period; no irreversible purge until approved retention and external legal-hold procedures exist. |
| `posts`, `comments` | Until author deletion; moderation retention separate; provisional | Provisional; account deletion anonymises; invariants preserved; no irreversible purge until approved retention and external legal-hold procedures exist. |
| `post_authors` | Named-post lifetime | Deleted on account deletion to anonymise. |
| `anonymous_post_owners` | Anonymous-post lifetime | Deleted on post purge or account deletion; not an audit record. |
| `post_media` | Not created in MVP | Media deferred; no media infrastructure in MVP. |
| `reactions`, `poll_votes`, `follows`, `blocks` | Until removed or account deletion | Cascade on account deletion. |
| `polls`, `poll_options` | Post lifetime | Cascade with post. |
| `communities`, `community_rules` | Community lifetime + provisional soft delete | Hard delete after review; no irreversible purge until approved retention and external legal-hold procedures exist. |
| `community_members` | Membership lifetime; manager-set `left` rows provisional | Self-leave deletes immediately; bans retained while active; no irreversible purge until approved retention and external legal-hold procedures exist. |
| `challenges` | Provisional soft-delete; retention not finalised | Ended challenges retained for history; no irreversible purge until approved retention and external legal-hold procedures exist. |
| `challenge_participations` | Challenge lifetime | Deleted with account or challenge. |
| `notifications` | Provisional read/unread expiry; no schedule asserted | Cascade on account; no irreversible purge until approved retention and external legal-hold procedures exist. |
| `reports` | Provisional after resolution | Reporter identity nulled on deletion; evidence preserved. |
| `moderation_actions` | Provisional minimum; legal review required | Append-only; community snapshot survives community deletion; duration not finalised. |

Retention jobs must be implemented as server-side scheduled jobs, not client
operations; no irreversible purge until approved retention and external
legal-hold procedures exist. Backups may retain deleted data for their
retention window; this must be disclosed in the privacy policy; backup
retention is provisional and not an approved purge schedule.

No legal-hold mechanism is implemented in the database: there is no `legal_hold`
column, table, flag or RPC, and this design does not invent one. "Legal hold"
means a separately approved external process that the retention jobs must
consult before deleting evidence; no irreversible purge until approved
retention and external legal-hold procedures exist. Who authorises a hold and how it is
recorded stay unresolved legal-policy decisions, not schema features.

## 10. Unresolved decisions

Approved working decisions are **not** re-listed here. Daily Drops is removed
from core MVP and deferred; community visibility is resolved (name + slug
public; details restricted to members/authorized moderators via
`private.can_view_community_details`, independent of `private.can_join_community`;
no table-level `SELECT` grant); anonymous posts are allowed only in public
communities and not in members-only communities; anonymous comments, memberships
and challenge entries are not allowed in MVP; polls are single-choice;
`results_visibility` is `after_vote`/`after_close`/`always` with `after_close`
= early closure or deadline reached and voter identities never revealed; poll
question/options are editable before the first vote and permanently locked by
it; community roles never grant platform privileges; no permanent creator
privileges; community admins manage role transfers; the last admin cannot be
removed without safe transfer or archival; community moderators cannot
promote/unban themselves; reporter identity and raw report details are restricted
to authorized platform moderators with community queues redacted; platform
moderator MFA is required before granting moderator privileges; account deletion
anonymises retained authored content, removes named and anonymous ownership
records, preserves invariants; no irreversible purge until approved retention
and external legal-hold procedures exist; challenge creator privileges depend on current
authorization; challenge entries remain private; challenge reactivation reuses
the same row before `ends_at`; rejoining never bypasses bans or disqualification;
privileged challenge transitions are audited; member/follower directories remain
private; aggregate counts follow explicit visibility; API rate limiting and bot
protection are required with no invented thresholds or CAPTCHA provider;
notifications are polling; no Realtime; no media uploads/storage infrastructure;
no advanced search; exact username/community-slug lookup only; no username
changes; no edit history; no multiple-choice polls.

Remaining unresolved decisions (not decided by this design and not legally
concluded):

1. **Age assurance** — launch audience is 18+ and date of birth is validated
   server-side, but self-declared date of birth alone is not claimed to be
   legally sufficient; whether a stronger verification provider is required
   before launch requires **legal review of the age-assurance approach before
   public launch**.
2. **Community deletion and safe-transfer procedure** — exact safe-transfer /
   archival steps for the last administrator and whether a sole admin can delete
   a community with content; the invariant (last admin cannot be removed without
   safe transfer or archival) is fixed, the operational procedure is not.
3. **Retention periods and legal basis** — **all retention durations in §9 and
   elsewhere are provisional and not finalised**; no irreversible purge until
   approved retention and external legal-hold procedures exist; audit retention durations
   (including community-audit, `moderation_actions`, `reports`,
   `account_deletion_requests`) require legal review; moderation retention and
   legal basis not approved.
4. **Legal holds** — who authorises a hold, how it is recorded externally, and
   how law-enforcement requests are handled; **no database legal-hold mechanism
   is invented**; retention jobs defer to an approved external process.
5. **Reporter identity in free text** — `reports.details` is raw report detail
   restricted to authorized platform moderators; whether it may contain reporter
   PII and what redaction/retention applies beyond omitting it from community
   queues requires product/legal review; no automatic PII scrubbing is promised.
6. **Evidence preservation and retention approval** — evidence is preserved
   securely; approved retention rules must be applied; approval process not
   specified here.
7. **Rate-limit thresholds and bot detection** — API-layer rate limiting and bot
   protection are required before launch; no thresholds are invented and no
   CAPTCHA provider is chosen.
8. **Age/identity legal completion** — see item 1; public launch requires legal
   review.

## 11. Extension-free case-insensitive identity (`pg_catalog.lower`, no `citext`)

**Approved Strategy C (product-owner approved).** `profiles.username` and
`communities.slug` are **`text`, NOT `citext`.** No `citext` extension, no
`<CITEXT_SCHEMA>`, no `CREATE EXTENSION citext`, no `citext_ops`, no
`OPERATOR(schema.=)`, no `extensions.lower`/`extensions.=`, no extension schema
or ownership prerequisite for these columns. Design only; no SQL applied; no
catalog changes; no test run.

### 11.1 Catalog verification (no extension)

Because helper and RPC functions are pinned with `SET search_path = ''`, nothing
user-schema is resolved implicitly. Before any code is written for onboarding,
username uniqueness or community slug lookup, inspect the target catalog and
record: `pg_catalog.lower(text)` exists, **immutable**, schema `pg_catalog`
(qualify `pg_catalog.lower`); `text` type; **database collation** (`pg_database`
`datcollate/datctype/datlocprovider/datlocale`, `pg_collation`); **`pg_index`**
for `(pg_catalog.lower(username)) WHERE username IS NOT NULL` and
`(pg_catalog.lower(slug))`; `pg_opclass` `text_ops`/`C`-or-ICU; `server_encoding`
UTF8; `<...>` other settings. **`pg_catalog.lower` uses database collation; it
is NOT full Unicode case folding and NOT Unicode normalization; stored value
lower-case ASCII; no Unicode.** `pg_catalog` implicitly available; `pg_temp` not
relied on.

### 11.2 Qualification rules

- `profiles.username`/`communities.slug` declared **`text`.**
- **Functional unique index**, schema-qualified `pg_catalog.lower`:
  - `CREATE UNIQUE INDEX … ON public.profiles (pg_catalog.lower(username)) WHERE username IS NOT NULL;` *(design only; not executed)*
  - `CREATE UNIQUE INDEX … ON public.communities (pg_catalog.lower(slug));` *(design only; not executed)*
- **Case-insensitive matching uses the same expression as the index:**
  `pg_catalog.lower(username) = pg_catalog.lower(input)`;
  `pg_catalog.lower(slug) = pg_catalog.lower(input)`. Equivalent only if proven
  to use index. **Application-side lowercasing alone is insufficient; DB unique
  index enforces concurrency-safe uniqueness.**
- Stored value lower-case; **existing `CHECK` + regex + reserved-name rules
  unchanged; ASCII-only; no Unicode/normalization; no case-insensitive email
  change; `poll_options` unchanged.**
- `SECURITY DEFINER`, `SET search_path=''`; **`pg_catalog.lower` schema-qualified;
  `pg_catalog` implicitly available; `pg_temp` not relied on; `auth.uid()` in
  `auth`.**
- Uniform duplicate behavior: `complete_onboarding` `username_taken`;
  `create_community` `slug_taken`; `join_community` `community_not_available`
  (not leak); `poll_options`...

### 11.3 Inventory (extension-free)

| Location | Use | Requirement |
| --- | --- | --- |
| `profiles.username` (§4.1.1) | case-insensitive uniqueness + onboarding + lookup | `text`; `CHECK ^[a-z0-9_]{3,30}$` lowercase ASCII; `(pg_catalog.lower(username)) WHERE NOT NULL`; `pg_catalog.lower(username)=pg_catalog.lower(input)`; `pg_catalog.lower`. |
| `communities.slug` (§4.3.1) | unique lookup + join/discovery | `text`; `CHECK ^[a-z0-9][a-z0-9-]{2,49}$` lowercase ASCII; `(pg_catalog.lower(slug))`; match; `pg_catalog.lower`. |
| `complete_onboarding` (§7.2) | insert/validate username `search_path=''` | lowercase; `pg_catalog.lower`; DB unique; `username_taken`; `SECURITY DEFINER`. |
| `create_community` (§7.2) | insert/validate slug `search_path=''` | lowercase; `pg_catalog.lower`; DB unique; `slug_taken`. |
| `private.can_join_community`,`private.can_view_community`,`private.can_view_profile`,`private.can_view_community_details`,`join_community(p_slug)` (§7.1/§7.2) | read community/profile under definer | `pg_catalog.lower(slug)=pg_catalog.lower(p_slug)`; boolean only; no metadata; no `citext`. |
| `poll_options` (§4.5.2) | per-poll case-insensitive uniqueness | **unchanged** `(poll_id, pg_catalog.lower(label))`; `pg_catalog.lower`; `text`. |
| Search (§8.8) | exact lookup | `(pg_catalog.lower(...))`; `pg_trgm` deferred. |

### 11.4 Tests (documented only; NOT executed)

All `SET search_path=''`; real-JWT roles. Required:

- **case-variant duplicate rejected:** `complete_onboarding` `Alice` vs `alice`
  one `username_taken`; `create_community` case-variant duplicate `slug_taken`;
  `poll_options` unchanged.
- **DB uniqueness, not app-only:** bypass app lowercasing; `INSERT` case
  variants; `pg_index` `(pg_catalog.lower(...))`.
- **concurrent inserts cannot create duplicates** (two-session; `READ COMMITTED`
  + unique; one winner + uniform error; no `SERIALIZABLE` claim).
- **case-insensitive lookup matches unique-index expression:** `lower(col)=lower(input)`;
  verify planner index use `EXPLAIN`; equivalent only if proven.
- **empty-`search_path` works:** `pg_catalog.lower`, `pg_catalog` implicit;
  `public.`,`private.`,`auth.`,`auth.uid()`,`pg_catalog.` qualified; no `pg_temp`;
  no `citext`/`extensions.lower`/`extensions.=`.
- **existing validation + reserved-name intact:** regex, length, lowercase
  canonicalization, reserved `username`/`slug`, immutable `username`, slug not
  client-editable, onboarding atomic + `username_taken`, `create_community`
  + `slug_taken`, no partial.
- **Unicode/normalization not required:** ASCII CHECK; no Unicode; `lower` not
  full Unicode case folding; no NFC; **email unchanged.**

Migration plan §7.3 tests + `pg_catalog.lower` functional-index tests +
empty-`search_path` tests; **none executed.**

**Architecture decisions are frozen at the planning level where specified. Local Supabase infrastructure exists (native-runtime stack, Supabase CLI 3.5.0, PostgreSQL 17.12, `supabase/config.jsonc`, no remote project). On disposable local stack `looply-mig0001-test` only, migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded as applied and the approved public/private schema permission matrix was verified by read-only inspection (`transaction_read_only = on`). Migration history and local inspection do not prove remote, staging, or production state. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.**
