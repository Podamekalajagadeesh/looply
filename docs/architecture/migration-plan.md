# LOOPLY Migration Plan

Status: planning document. A **local** Supabase stack (native runtime, Supabase
CLI 3.5.0, PostgreSQL 17.12, `supabase/config.jsonc`, no remote project) has
been started and verified. `supabase/migrations/20261210000000_looply_foundation.sql`
and `supabase/migrations/20261210000100_public_schema_usage_correction.sql` exist.

**Verified local migration state (disposable local stack `looply-mig0001-test` only; read-only inspection, `transaction_read_only = on`; not remote/staging/production):** `supabase_migrations.schema_migrations` records the following migrations as applied:
- `20261210000000` — `looply_foundation`
- `20261210000100` — `public_schema_usage_correction`
- `20261211000000` — `looply_identity_tables`

Effective schema permissions verified:

| Role | public USAGE | public CREATE | private USAGE | private CREATE |
|---|---:|---:|---:|---:|
| anon | false | false | false | false |
| authenticated | true | false | false | false |
| service_role | true | false | false | false |
| postgres | true | true | true | true |

Migration history records applied migrations for that inspected local database; it does not prove the state of other environments. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.

Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Production ownership, creator role, role/ACL, CREATE/USAGE, and related preconditions remain unresolved or unverified for non-local targets.

Related documents:

- [Database design](./database-design.md)
- [Database relationships](./database-relationships.md)
- [RLS matrix](../security/rls-matrix.md)
- [Threat model](../security/threat-model.md)

## 1. Principles

1. **Forward-only migrations.** Every schema change is a new ordered SQL file.
   There are no automatic down migrations.
2. **Small, reviewable steps.** Each migration has one purpose and can be
   reviewed in isolation.
3. **Deny by default during rollout.** New tables have RLS enabled at creation.
   Policies and grants are added in a later migration in the same release.
4. **Expand, backfill, contract.** Additive changes land first. Destructive
   changes land in a later release after the application no longer depends on the
   old shape.
5. **No production experiments.** Migrations are tested on a local Supabase stack
   and a disposable preview database before production.
6. **No secrets in migrations.** Passwords, service-role keys, project URLs and
   personal data are never committed.
7. **No data loss without an approved backup and recovery plan.**

## 2. Planned migration order

The filenames below are illustrative except for 0001 and 0001a, which exist in this repo. Local disposable-stack verification (`looply-mig0001-test` only) confirmed both are recorded in `supabase_migrations.schema_migrations` and the approved public/private schema permission matrix is in effect there; this is not remote/staging/production verification. Later
migrations use timestamp-prefixed names; the order and dependency boundaries matter
more than the exact timestamp.

| Order | Migration | Contents | Depends on |
| --- | --- | --- | --- |
| 0001 | `extensions_and_private_schema` | Foundation-only. SQL exists (`supabase/migrations/20261210000000_looply_foundation.sql`) and remains unchanged. **Local `looply-mig0001-test` verification:** recorded in `supabase_migrations.schema_migrations` as applied (disposable local stack only; not remote/staging/production proof). Not production-executable/authorized until production ownership, creator role, role/ACL, and CREATE preconditions are explicitly supplied and verified. **No `citext` extension (Strategy C: `text` + lowercase ASCII checks + `pg_catalog.lower()` functional unique indexes).** Create `private` schema; **no `GRANT USAGE ON private TO authenticated` in 0001** (no client `USAGE`; no `USAGE` to `anon`/`PUBLIC`/`service_role`; never `CREATE`). Revoke schema `CREATE` on `public` and `private` from `PUBLIC`, `anon`, `authenticated` and `service_role` (verify `service_role` on both; do not assume presence/absence in production). Before schema-wide existing-object revokes on `public`, verify the schema is empty or contains only approved LOOPLY objects; otherwise scope to confirmed LOOPLY-owned objects. Revoke existing table/sequence/function ACLs from `PUBLIC`, `anon`, `authenticated`, `service_role`; grant `USAGE ON SCHEMA public TO authenticated` only (no CREATE; no anon/service_role public USAGE grant by 0001). **This 0001 public-schema USAGE behavior is insufficient for the approved final policy** (it does not revoke existing `PUBLIC`/`anon`/`service_role` USAGE); corrective migration 0001a is required. Apply both global and `IN SCHEMA public` per-schema default-privilege revokes (separate statements per object type) for each confirmed LOOPLY creator role (local 0001: `postgres` only; not superuser). **Precondition:** fail fast if `private` schema already exists. Production ownership separate/unapproved; no alternative migration-owner role is selected. Full spec: §2.2. | None |
| 0001a (corrective) | `public_schema_usage_correction` | Descriptive planning label (not a filename convention) for timestamped migration `supabase/migrations/20261210000100_public_schema_usage_correction.sql`; Migration 0001 remains unchanged. Approved policy (public schema only): revoke USAGE from `PUBLIC` and `anon`; grant USAGE to `authenticated` and `service_role`; revoke CREATE from `PUBLIC`, `anon`, `authenticated`, and `service_role`. No table/sequence/function/default-privilege changes; no `private` schema changes. **Local `looply-mig0001-test` verification:** recorded in `supabase_migrations.schema_migrations` as applied and confirmed by read-only permission inspection (disposable local stack only). Not verified for remote/staging/production; any non-local application requires separate explicit authorization. | 0001 |
| 0002 | `identity_tables` | `profiles`, `profile_private`, `account_states`, `user_preferences`, `user_roles`, `account_deletion_requests`; nullable pre-onboarding username/display; partial unique username index; checks; `account_deletion_requests` deliberately has no profile FK; RLS enabled. | 0001 |
| 0003 | `social_graph_tables` | `follows`, `blocks`; constraints and indexes; RLS enabled. Follow rows remain stored during suspension/ban (ban does not delete follow edges; actual account deletion removes via FK cascade). Block rows remain during suspension/ban/temporary state changes; blocker may manually unblock (0014 `blocks_delete_own` preserved); account deletion removes via FK cascade. No triggers/RPCs/policies/grants in 0003. | 0002 |
| 0004 | `community_tables` | `communities`, `community_members`, `community_rules`; constraints and indexes; RLS enabled. | 0002 |
| 0005 | `content_tables` | `posts`, `post_authors`, `anonymous_post_owners`, `comments`, `reactions`; constraints and indexes; immutable ownership constraints for both ownership tables; RLS enabled on both with no client policies or grants. **`post_media` is NOT created in the MVP migration set; media uploads and media storage infrastructure are deferred; no storage bucket is created.** No validation trigger is installed here because its helper does not exist until 0011. | 0002, 0004 |
| 0006 | `poll_tables` | `polls`, `poll_options`, `poll_votes`; composite FK and indexes; `polls.first_vote_at` write-once marker; immutable `poll_options.poll_id`; RLS enabled; no direct client write policies for polls, options or votes; no approved direct `service_role` vote UPDATE/DELETE. | 0005 |
| 0007 | `challenge_tables` | `challenges`, `challenge_participations`; constraints and indexes; RLS enabled. | 0002, 0004 |
| 0008 | `notification_tables` | `notifications`; constraints and indexes; RLS enabled. | 0002, 0005, 0007 |
| 0009 | `safety_tables` | `reports`, `moderation_actions`; logical target snapshots; immutable community id/name snapshots with `community_id` `SET NULL`; `reports.details` PII handling; indexes; RLS enabled. | 0002, 0004, 0005, 0007, 0008 |
| 0010 | `search_indexes_optional` | Optional `pg_trgm` GIN indexes for profile and community search. Deferred until search is implemented. | 0002, 0004 |
| 0011 | `helper_functions` | `private.is_blocked_with_me`, `private.is_platform_moderator`, community helpers including `private.can_join_community(community, requested_status)` (definer-backed, boolean only), `private.can_view_profile`, content visibility helpers including `private.owns_post`, `private.owns_anonymous_post` and `private.record_anonymous_post_owner`, `private.post_ownership_validate`, poll/challenge helpers, `private.lock_poll_for_update`. `private.can_view_community` implements the **approved content-visibility rule**; `private.can_view_community_details` is a separate detail rule (active member / authorized community / platform moderator); `private.can_join_community` is independent join validation (not granted via a dropped policy; called inside `join_community`); `private.community_allows_anonymous` permits anonymous posts only in `visibility = 'public'` communities. Also includes social-graph eligibility/visibility helpers as needed (`is_account_active`/onboarded checks for follow create target+follower, follow-visibility/count eligibility excluding inactive participants). Pinned `search_path`; revoke execute from `PUBLIC`, `anon`, `authenticated` and `service_role`; grant only the RLS helpers that policies require to `authenticated`; no execute on the ownership-recording, validation or locking helpers. | 0002–0009 |
| 0012 | `domain_triggers` | `handle_new_user` on `auth.users` with null username/display and null `onboarding_completed_at`, with the privileges in §2.2.7; **`community_created_add_admin` `AFTER INSERT` on `communities`**; **`community_member_guard` `BEFORE INSERT OR UPDATE OR DELETE` on `community_members`** last-admin + transitions + `community_remove` role reset + `communities FOR UPDATE` + parent-cascade non-raising + ordering-not-assumed; block cleanup (on block insertion remove existing follow edges and relevant notifications between both accounts; block-action only, not account-ban/suspension behavior; no automatic follow-edge deletion on ban); posts immutable-fields trigger with the FK-cascade condition; immutable ownership columns; deferred `post_ownership_validate()` **`AFTER` deferred constraint trigger** on posts + both ownership tables, installed only after helper 0011; no fallback ownership triggers; comment parent validation; poll option count with deleted-parent skip; poll first-vote marker (`BEFORE INSERT` + duplicate check + poll lock); first-vote immutability; column-specific poll lock with non-raising delete branch; `poll_id` immutability; moderation-action immutability with four permitted FK-null transitions; challenge participation guard; notification triggers; `set_updated_at` `BEFORE UPDATE`. **`profile_private_dob_guard` `BEFORE INSERT OR UPDATE` on `profile_private`** (immutable DOB format/range + 18+ via `is_18_plus` incl Feb-29→Mar-1; DOB immutable after onboarding; `onboarding_completed_at` hardening; only `complete_onboarding` sets it; not circular `is_onboarded`). **`community_visibility_anonymous_guard` `BEFORE UPDATE OF visibility` on `communities`** (H-N2/H-N3 honest locking; not proven; runtime). **`posts_anonymous_community_guard` `BEFORE INSERT` + restoration re-check on `posts`** community-row lock + `READ COMMITTED` snapshot + recheck. **Trigger ordering not assumed; helper (0011) before trigger (0012); trigger before dependent RPC (0013); `FOR KEY SHARE`; cascade; runtime.** | 0011 |
| 0013 | `public_rpcs` | Onboarding, community, post, poll, report, moderation, challenge and deletion RPCs. Includes `complete_onboarding`, `join_community(p_slug)`, `soft_delete_post`, `manage_anonymous_post`, `soft_delete_comment`, the audited community role/status RPCs (`set_community_member_role`, `set_community_member_status`; **no `repair_retained_left_role` in MVP**; retained-`left` elevated handled fail-closed + trusted approved audited maintenance § database-design 4.3.2.1) and poll/challenge RPCs. Ownership resolution uses platform-only audited `moderation_resolve_post_author` and `moderation_resolve_anonymous_post_author`. Poll RPCs include `create_poll_post`, `edit_poll`, `close_poll`, `cast_poll_vote`, `change_poll_vote`, `withdraw_poll_vote` and `get_poll_results`. Includes aggregate `get_follow_counts` (public counts only; excludes inactive accounts; no direct public table/list exposure). Each validates `auth.uid()` and authority; the authoritative inventory is database design §7.2. | 0011, 0012 |
| 0014 | `rls_policies` | All policies from the RLS matrix. **Approved community visibility:** public discovery exposes only `name` + `slug`; detailed metadata/rules/member count require `private.can_view_community_details`; no table-level `SELECT` on `communities`; explicit column-level grant `SELECT (name, slug)`. No client `INSERT` on `community_members`; join via `join_community`. Community self-join is RPC-only via `join_community(p_slug)` (no client `INSERT` on `community_members`); `join_community` resolves UUID internally and uses definer-backed `private.can_join_community` so a non-member can join without public `SELECT` on private metadata or community UUID; join validation is independent of `private.can_view_community_details`. `private.can_view_community` implements the approved content-visibility rule. Anonymous posts are allowed only in `visibility = 'public'` communities. **Social graph (approved):** follow create requires both follower and target active+onboarded, no self-follow, no block in either direction; block create requires onboarded/non-suspended/non-banned/non-deletion-pending (active+onboarded) blocker, no self-block; `blocks_delete_own` preserved (manual unblock anytime); follow/block rows retained during suspension/ban (ban does not delete follow edges); follow participant reads hide relationships while either participant is inactive; public follow counts via 0013 RPC only. No permanent creator privilege and no standing challenge-creator authority; creator privileges depend on current authorization; community roles never grant platform privileges. | 0002–0013 |
| 0015 | `grants_and_revokes` | Table and column grants; **no table-level `SELECT` on `communities` if it would expose private columns; explicit column-level `SELECT (name, slug)`**; no grants on `post_authors` or `anonymous_post_owners`; re-check global and `postgres|public` default ACLs and schema `CREATE` for every owner role, including `service_role`; revoke all functions from `PUBLIC`, `anon`, `authenticated` and `service_role`; per-signature revoke then grant only approved public RPCs to `authenticated`; no poll table writes; no execute on trigger, ownership-recording, validation or locking helpers; final revoke of anything unintended. | 0014 |
| 0016 | `public_views` | `posts_feed` with `security_invoker = true` and an explicit `GRANT SELECT ... TO authenticated`; no `anon` grant, no ownership field, base-table RLS retained; any other approved view. | 0014, 0015 |
| 0017 | `verification_helpers` | Non-production verification helpers or diagnostic views, if needed. Must not expose private data. | 0014 |

Rationale for the order:

- Extensions and default-privilege changes come first so no later table is
  briefly exposed by Supabase defaults.
- Function default privileges are changed before any function is created.
  PostgreSQL grants execute to `PUBLIC` by default; revoking only from `anon` and
  `authenticated` is insufficient.
- Default-privilege revokes are both global (`FOR ROLE ...`) and
  `postgres|public` per-schema (`FOR ROLE ... IN SCHEMA public`). PG17 per-schema
  defaults are additive to global and hard-wired defaults, so a global revoke
  alone cannot remove the existing `postgres|public` grants; conversely, a
  schema-specific revoke cannot cancel a global grant. The object-owner and
  creator roles are explicit decisions: local 0001 uses `postgres` only;
  production remains separate and unapproved.
- Tables are created before functions that reference them.
- Helpers are created before RLS policies and before triggers that call them.
- Public RPCs come after triggers so a single RPC can rely on the complete
  invariant set.
- Policies come before grants so a table is never granted to `authenticated`
  without RLS protection.
- Views come last so they can reference the final policies.

### 2.0.1 Dependency changes from CB1/CB2, CB3 and H1 remediation

- **No new migration ordering slots.** The 0001–0017 order is unchanged; changes
  attach to existing slots.
- **CB1/CB2 `join_community(p_slug)`.** Created in **0013** (`public_rpcs`),
  after **0011** (`private.can_join_community`, `private.can_view_community`,
  `private.is_onboarded`, `private.is_account_active`, `pg_catalog.lower` qualification) and
  **0012** (`community_member_guard`, `community_created_add_admin`, no direct
  client `INSERT` enforcement), and after `communities`/`community_members`
  (**0004**) and `profiles`/`profile_private`/`account_states` (**0002**).
  `SECURITY DEFINER`, `SET search_path=''`, authenticated-only; resolves UUID
  from `p_slug`; no community-UUID grant. **0014** removes/leaves no client
  `INSERT` policy on `community_members`; **0015** grants no `community_members`
  `INSERT` and no `communities.id` `SELECT`; no table-level `SELECT` on
  `communities`. Community-row lock order `communities` -> `community_members`
  (§ database design 4.3.1.1). No change to 0011–0015 ordering.
- **CB3 `profile_private_dob_guard`.** Created in **0012** (`domain_triggers`),
  after `profile_private` (**0002**); `complete_onboarding` in **0013**;
  `private.is_onboarded()` in **0011**. `profile_private` CHECKs created in
  **0002** with no clock. No new slot. `handle_new_user` (0012) inserts null
  DOB + null `onboarding_completed_at`.
- **H1 `community_visibility_anonymous_guard`.** Created in **0012**
  (`domain_triggers`), after **0011** `private.community_allows_anonymous`, after
  `communities` (**0004**) and `posts` (**0005**); `posts_anonymous_community_guard`
  same slot; `moderate_post` restoration in **0013**. No validation trigger in
  **0005** because helper does not exist until **0011**. Community-row lock
  conceptual `communities` -> `posts` -> `community_members`, actual target-first
  not guaranteed, `FOR KEY SHARE`, `READ COMMITTED`, not proven no-ABBA
  (database-design §2.2.1). No new slot.
- **H2 retention.** No schema objects added; no purge job added; no legal-hold
  object added; no invented retention period; no definitive purge schedule;
  no retention/legal-hold table.
  **H-N4 `account_deletion_requests.scheduled_for`:** **NULL**, no `NOT NULL`,
  no DB default, `CHECK (scheduled_for IS NULL OR scheduled_for >
  requested_at)`; no fixed-duration scheduling; no pretended provisional
  future value; source = approved operational scheduling policy only;
  scheduled_for=account-removal (not purge); separate irreversible purge;
  no irreversible purge until approved retention + external legal-hold.
  scheduled_for column in **0002**; `request_account_deletion` **0013**;
  worker eligibility `status='pending' AND scheduled_for IS NOT NULL AND
  scheduled_for <= now()`. **scheduling duration + source unresolved; migration
  for auto-scheduled account removal BLOCKED**; minimum safe schema + workflow
  documented; no invented duration.
  Provisional `scheduled_for` partial index preserved (+`scheduled_for IS NOT
  NULL` worker filter); `reports(resolved_at)`, `challenges(deleted_at)`,
  `notifications(created_at)`, `account_deletion_requests(scheduled_for/
  status)` retention indexes preserved; no unapproved purge deadline implied.

### 2.1 Object-owner and default-privilege configuration

The object-owner role is an explicit decision, not an assumption. The approved
local Migration 0001 owner and sole LOOPLY object creator is `postgres`;
production ownership is separate and remains unapproved. Do not allow ordinary
LOOPLY objects to be created by `supabase_admin` or `supabase_auth_admin`, and do
not alter Supabase-managed defaults or schemas. The selected 0001 filename is
`20261210000000_looply_foundation.sql` (exists at
`supabase/migrations/20261210000000_looply_foundation.sql`). On disposable local
stack `looply-mig0001-test` only, Migration 0001 is recorded in
`supabase_migrations.schema_migrations` as applied (read-only verification,
`transaction_read_only = on`); no production execution is authorized and migration
history does not prove other environments. Runtime roles must not have `CREATE`
on `public` or `private`.

*Foundation SQL scope note:* Migration 0001 and corrective migration 0001a SQL exist. On disposable local stack `looply-mig0001-test` only, both migrations are recorded in `supabase_migrations.schema_migrations` and a read-only inspection (`transaction_read_only = on`) confirmed the approved public/private schema permission matrix (public: anon/authenticated/service_role/postgres = `false/false`, `true/false`, `true/false`, `true/true` for USAGE/CREATE; private: only postgres `true/true`). This is local-stack evidence only; migration history does not prove the state of other environments. Do not apply to remote/staging/production without separate explicit authorization and target verification. Production ownership/creator/role/ACL/CREATE/USAGE preconditions remain unresolved or unverified.
**Verified local (read-only, PG17.12 Supabase native; not production): `postgres`
`rolsuper=false` (NOT a superuser) with `rolcreatedb/rolcreaterole/rolinherit/
rolcanlogin/rolreplication/rolbypassrls=true`, `CREATE`/`USAGE public`, `USAGE
auth`, `TRIGGER auth.users`, `pg_default_acl FOR ROLE postgres`, **not member
`supabase_admin`.** `supabase_admin` IS `rolsuper=true` + `rolbypassrls=true`
but is **Supabase-managed; NOT automatically the LOOPLY `<MIGRATION_OWNER_ROLE>`;
do NOT blanket-alter Supabase-managed defaults.** `postgres` `rolbypassrls`≠
`GRANT`. Local 0001 binding: `postgres`; production binding remains separate and
unapproved.**

Migration 0001 must apply existing-object revokes, global future-object revokes
and `IN SCHEMA public` future-object revokes. **Corrected ordering (C2 + guard): `private`
must NOT exist before 0001 (fail-fast guard; stop for manual inspection of ownership/contents/ACLs if present);
then create `private`; revoke existing; grant `USAGE ON SCHEMA public TO authenticated` only (no CREATE);
apply global and `postgres|public` default revokes; only then create `private.*`.
No revoke on a non-existent schema; `PUBLIC` pseudo-role revoked; per-signature `PUBLIC EXECUTE`
revoked on created functions. NOT executed.** Local 0001 owner/creator: `postgres`; no ordinary LOOPLY objects by
`supabase_admin`/`supabase_auth_admin`; production separate/unapproved.
Schema-wide existing-object revokes on `public` require the schema to be empty or
to contain only approved LOOPLY objects; otherwise scope them to confirmed
LOOPLY-owned objects. The local preflight recorded no LOOPLY tables in `public`;
that does not establish a production precondition.

```sql
-- 1. precondition: private must NOT exist before 0001 (stop for manual inspection)
do $$
begin
  if exists (
    select 1
    from pg_catalog.pg_namespace n
    where n.nspname = 'private'
  ) then
    raise exception 'Migration 0001 precondition failed: schema "private" already exists; stop for manual inspection of ownership, contents, and ACLs';
  end if;
end
$$;

-- 2. create private (not exposed; no client CREATE/USAGE yet)
create schema if not exists private;

-- 3. revoke existing-object ACLs (schema exists; ON ALL on empty = no-op)
-- Precondition: public is empty or contains only approved LOOPLY objects;
-- otherwise scope these revokes to confirmed LOOPLY-owned objects.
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

-- 4. grant required public USAGE to authenticated only (no CREATE; no anon/service_role) [Migration 0001 as-written]
-- Corrective migration 20261210000100_public_schema_usage_correction.sql (approved; verified applied on local `looply-mig0001-test` only) additionally:
--   revokes public USAGE from PUBLIC/anon; grants public USAGE to service_role; revokes CREATE from PUBLIC/anon/authenticated/service_role.
grant usage on schema public to authenticated;

-- 5. global future-object revokes for the local creator (global scope)
alter default privileges for role postgres
  revoke all on tables from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres
  revoke all on sequences from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres
  revoke all on functions from PUBLIC, anon, authenticated, service_role;

-- 6. public per-schema future-object revokes for the local creator
-- Existing postgres|public defaults grant anon/authenticated/service_role;
-- per-schema defaults are additive, so global revokes alone are insufficient.
alter default privileges for role postgres in schema public
  revoke all on tables from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke all on sequences from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke all on functions from PUBLIC, anon, authenticated, service_role;

-- Repeat BOTH blocks (5 and 6) for every confirmed LOOPLY object-creator role.
-- Local 0001 list is postgres only; do not alter Supabase-managed defaults.

-- 7. create private helper function after default protections; then revoke execute explicitly
create or replace function private.set_updated_at()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.updated_at := pg_catalog.clock_timestamp();
  return new;
end;
$$;

revoke all on function private.set_updated_at() from PUBLIC, anon, authenticated, service_role;
```

Repeat both the global and `IN SCHEMA public` blocks for every confirmed LOOPLY
object-creator role; the local 0001 list is `postgres` only. Do not omit either
scope: global revokes protect future objects in every schema and override
hard-wired defaults, while `public` per-schema revokes are additive and are
required to remove the verified `postgres|public` grants. Do not alter
`supabase_admin`/`supabase_auth_admin` or other Supabase-managed defaults.
Existing-object revokes do not affect future objects. A role that is not
configured keeps its defaults; review `pg_proc.proowner`,
`pg_class.relowner`, and global plus per-schema `pg_default_acl` entries, and
remove `CREATE` from runtime roles. **`PUBLIC` pseudo-role has no `pg_roles` name;
`has_*_privilege('PUBLIC',...)` errors; inspect `PUBLIC` via `aclexplode`;
NULL `proacl` ⇒ default `PUBLIC EXECUTE`.**

After 0001, and again before 0015, inspect default ACLs:

```sql
select defaclrole::regrole as owner_role,
       case when defaclnamespace = 0 then 'GLOBAL'
            else defaclnamespace::regnamespace::text end as scope,
       defaclobjtype as object_type,
       defaclacl as acl
from pg_default_acl
order by 1, 2, 3;
```

Absence of a row is not proof of safety. In a local test, create a disposable
function as each owner role and assert that `PUBLIC`, `anon`, `authenticated` and
`service_role` cannot execute it by default; inspect both global and
`postgres|public` entries.

RLS is enabled in the table migrations, not in 0014. Before 0014, tables have RLS
enabled and no policies, which denies all client access. That is the safe
intermediate state.

### 2.2 Migration 0001 detailed specification (design only)

This section closes the C1 audit finding. It defines the deployment inputs and
required capabilities for 0001 without inventing role names or grants. Placeholder
names below are **not** claims that such roles or privileges exist.

#### 2.2.1 Configuration placeholders

| Placeholder | Meaning | Supplied by |
| --- | --- | --- |
| `<MIGRATION_OWNER_ROLE>` | Role that runs migrations and owns tables, sequences, functions and schemas created in 0001. **Local 0001 value: `postgres`; production separate and unapproved.** | Deployment owner; record the actual value before implementation. |
| `<OBJECT_CREATOR_ROLE_1..N>` | Every other role that creates objects in the target database, including any server-job role. If there are none, record that explicitly. **Local 0001 list: `postgres` only; no ordinary LOOPLY objects by `supabase_admin`/`supabase_auth_admin`.** | Deployment owner. |
| `<AUTH_TRIGGER_PRIVILEGED_ROLE>` | Role allowed to create the `auth.users` trigger for `handle_new_user()` only when `<MIGRATION_OWNER_ROLE>` lacks `TRIGGER` on `auth.users`. **Local `postgres` has `TRIGGER`; a separate local role is not required.** | Deployment owner; no role is assumed. |
| `<EXPOSED_SCHEMAS>` | PostgREST exposed-schema setting from the target `supabase/config.jsonc` (`api.schemas`). **Local `supabase/config.jsonc` currently `["public"]` — a locally verified configuration value, NOT a permanent production guarantee.** Must not include `private`. **Re-verify deployment configuration before implementation AND after migration; `private` must never be exposed through PostgREST;** `api.extra_search_path=["public"]`, `api.auto_expose_new_tables=false`. | Deployment configuration; **deployment-time verification required.** |

Migration 0001 foundation SQL exists at
`supabase/migrations/20261210000000_looply_foundation.sql`. On disposable local stack `looply-mig0001-test` only, migration 0001 is recorded in `supabase_migrations.schema_migrations` as applied (read-only verification, `transaction_read_only = on`); this is not proof for other environments. Local owner/creator/filename/private-USAGE decisions are recorded. Production
placeholders remain unsupplied. Migration 0001 is not production-executable or
authorized until every production placeholder is supplied, the pre-migration
checklist in §2.2.8 passes on the target stack, and the migration and required
verification/tests pass on the approved target environment. No hosted or live
project was contacted in this documentation work.

#### 2.2.2 Required migration-owner capabilities

`<MIGRATION_OWNER_ROLE>` must be verified to have, on the target stack:

- `CONNECT` on the target database and ownership of, or `CREATE` on, the `public`
  and `private` schemas it will change.
- Authority to revoke existing ACLs as the owner of the affected objects, or
  superuser/equivalent rights where objects are owned by another role. **Do NOT
  assume a role can revoke every existing ACL merely because it can create
  objects.** `REVOKE` requires **owning the object, holding grant option, or
  superuser/equivalent**; local `postgres` `rolsuper=false`; verify `nspacl`,
  `relacl`, `proacl`, `defaclacl`, `pg_proc.proowner`, `pg_class.relowner`,
  `pg_auth_members`, `pg_has_role`, `has_*_privilege`; revoke only objects owned
  by `<MIGRATION_OWNER_ROLE>` or with grant option; Supabase-managed objects
  (`supabase_admin`,`supabase_auth_admin`,`auth`,`storage`,…) revoked only where
  owner/grant-option/superuser applies; not blanket. NOT claimed verified.
- Membership in, or superuser/equivalent authority over, every
  `<OBJECT_CREATOR_ROLE_n>` so that `ALTER DEFAULT PRIVILEGES FOR ROLE` can be run
  for each of them.
- `CREATE` for tables, sequences, functions and trigger functions.
- **No `GRANT USAGE ON SCHEMA private` to any client role in 0001.** The approved decision is to defer any `private` `USAGE` decision until later private helpers are designed; do not grant `USAGE` to `authenticated`, `anon`, `PUBLIC` or `service_role` in 0001. Never grant `CREATE`; revisit only with minimum-privilege verification and an approved later migration.
- `TRIGGER` on `auth.users` plus `EXECUTE` on the trigger function **only if** it
  will create the `handle_new_user()` trigger (normally in 0012); see §2.2.7.
- No client role (`anon`, `authenticated`) may be used as the migration owner or
  given any of these capabilities.

Membership is a verified fact, not an assumption: check `pg_auth_members`,
`pg_has_role` and `rolsuper`/`rolbypassrls` before assigning the role.

#### 2.2.3 Object-creator roles

- Local 0001 enumerates `postgres` as the migration owner and the only LOOPLY
  object creator. Do not allow ordinary LOOPLY objects to be created by
  `supabase_admin` or `supabase_auth_admin`; do not alter their Supabase-managed
  defaults or schemas. Production creator roles remain separate and unapproved.
- Repeat the existing-object revokes, the global `ALTER DEFAULT PRIVILEGES FOR
  ROLE ...` block and the `IN SCHEMA public` block for each confirmed creator
  role. The local 0001 list contains one role: `postgres`.
- A role that creates objects but is not configured keeps built-in defaults,
  including `EXECUTE ... TO PUBLIC` on functions. This is the failure mode C1
  targets; it must be prevented by configuration, not by later cleanup.
- Verify `pg_proc.proowner`, `pg_class.relowner`, and both global and
  `postgres|public` `pg_default_acl` entries after object creation; any owner
  outside the recorded list is a review failure.
- Runtime roles, including `service_role`, must have no `CREATE` on `public` or
  `private`. The local value `postgres` is recorded, not inferred; the local
  preflight did not establish production schema ACLs.

#### 2.2.4 Role membership and ownership assumptions

- Objects created in 0001 are owned by `<MIGRATION_OWNER_ROLE>` unless a creator
  role is explicitly recorded; ownership is checked in §2.2.3. Local Migration 0001
  owner and sole LOOPLY object creator is `postgres` (not a superuser). Production
  ownership remains separate and unapproved. No alternative migration-owner role is selected.
- **0001 grants no `USAGE` on `private` to `authenticated`, `anon`, `PUBLIC` or
  `service_role`.** A later reviewed migration, after the 0011 helper inventory and
  security review and before any 0014 policy that calls a private helper, may grant
  `USAGE ON SCHEMA private TO authenticated` only if required, and may then grant
  `EXECUTE` only on individually reviewed signatures. No client role gets `CREATE`
  on any schema and no client owns objects. `USAGE` is not part of 0001.
- `USAGE` does not imply `EXECUTE`; any later per-function `EXECUTE` remains
  revoked from `PUBLIC`/`anon`/`authenticated`/`service_role` and granted only on
  named helpers after review; `PUBLIC EXECUTE` stays revoked.
- `service_role` is server-only and receives no default function execute or table
  grant; any grant to it is explicit and outside the client inventory. Runtime
  roles (`PUBLIC`, `anon`, `authenticated`, `service_role`) must have no `CREATE`
  on `public` or `private`; 0001 revokes both schemas and verification checks both.
- The object owner bypasses RLS, which is why runtime roles own nothing and hold
  no `CREATE`; see the `FORCE ROW LEVEL SECURITY` justification in RLS matrix §1.2.

#### 2.2.5 Global and public per-schema revocations, schema privileges and ordering

Ordering within 0001 is part of the specification. **Corrected (C2): `private`
must be created before any `REVOKE ... IN SCHEMA private`; no revoke on a
non-existent schema.** Safe explicit sequence:

1. Run the pre-migration inspection in §2.2.8 and record the results.
2. **Precondition (fail-fast): `private` must not exist before 0001.** If `schema private` already exists, stop for manual inspection of ownership, contents, and ACLs; do not adopt, alter, or drop it.
3. **Create `private` schema:** `create schema if not exists private;` (after the precondition guard). (Not exposed; no client `CREATE`/`USAGE`; `<EXPOSED_SCHEMAS>=["public"]`; `anon`/`PUBLIC`/`service_role` no `USAGE`.)
4. **Revoke inappropriate existing schema/object privileges where applicable** (schema now exists; `ON ALL ... IN SCHEMA` on an empty schema is a no-op): tables, sequences and functions in `public` **and `private`** from `PUBLIC`, `anon`, `authenticated` and `service_role`; `CREATE` on both schemas from `PUBLIC`, `anon`, `authenticated` and `service_role`; `USAGE` on `private` from `PUBLIC`, `anon`, `authenticated` and `service_role`. `PUBLIC` pseudo-role. **Precondition:** schema-wide existing-object revokes require the target schema to be empty or to contain only approved LOOPLY objects; otherwise scope revokes to confirmed LOOPLY-owned objects. Do not imply production satisfies this precondition. The local preflight recorded no LOOPLY tables in `public`, but that is not a production guarantee.
5. **Grant required public schema USAGE to `authenticated` only (Migration 0001 as-written):** `GRANT USAGE ON SCHEMA public TO authenticated;` (no `CREATE`; no grant to `anon` or `service_role`; no `USAGE` on `private`). **Corrective migration (`20261210000100_public_schema_usage_correction.sql`)** also revokes public USAGE from `PUBLIC` and `anon`, grants public USAGE to `service_role`, and revokes public CREATE from `PUBLIC`/`anon`/`authenticated`/`service_role`. On local `looply-mig0001-test` only, this corrective migration is recorded as applied and the resulting schema permission matrix was verified by read-only inspection (`transaction_read_only = on`).
6. **Apply both global and `IN SCHEMA public` default revokes for every confirmed LOOPLY object-creator role; local list = `postgres` only.** For global defaults, run a separate `ALTER DEFAULT PRIVILEGES FOR ROLE postgres REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated, service_role`; repeat separately for `SEQUENCES` and `FUNCTIONS`. Do not combine object types in one `ALTER DEFAULT PRIVILEGES` statement. Repeat each of those three statements with `IN SCHEMA public` for public per-schema defaults. **Both scopes are required:** PG17 per-schema defaults are additive to global and hard-wired defaults, so the global revoke alone does not remove the verified `postgres|public` grants; the per-schema revoke alone cannot cancel a global grant. **Revoke default `PUBLIC`, `anon`, `authenticated` and `service_role` privileges; no `PUBLIC EXECUTE`, no `TRUNCATE`/`REFERENCES`/`TRIGGER`/`MAINTAIN`. Do not blindly alter `supabase_admin`/`supabase_auth_admin` or other Supabase-managed defaults; production creator roles are separate/unapproved.**
7. **Create private functions and tables only after default protections (2–6).** Including `private.set_updated_at()`; then `public` tables.
8. **On every created function signature, explicitly `REVOKE ALL ON FUNCTION ... FROM PUBLIC, anon, authenticated, service_role`** (cover built-in `PUBLIC EXECUTE` + any local `pg_default_acl`); then apply only narrowly justified grants. `PUBLIC EXECUTE` must not remain; `aclexplode(proacl)`.
9. **`private` schema `USAGE` decided for 0001: no grant.** Do not run `GRANT USAGE ON private TO authenticated`, `anon`, `PUBLIC` or `service_role` in 0001. A later reviewed migration, after the 0011 helper inventory and security review and before any 0014 policy that calls a private helper, may grant `USAGE ON SCHEMA private TO authenticated` only if required, and may then grant `EXECUTE` only on individually reviewed helper signatures. Never `CREATE` on `private`; revoke `PUBLIC EXECUTE` and per-named-helper `EXECUTE`; `private` remains unexposed.
10. Verify grants and owners (§2.2.8) before any later migration creates tables.

Schema privileges (approved target; 0001 as-written + corrective migration 0001a). **Verified on disposable local stack `looply-mig0001-test` only** by read-only inspection (`transaction_read_only = on`) with both migrations recorded in `supabase_migrations.schema_migrations`; not remote/staging/production verification:

| Schema | `CREATE` | `USAGE` |
| --- | --- | --- |
| `public` | Revoked from `PUBLIC`, `anon`, `authenticated` and `service_role` (0001 and corrective migration); retained by the configured owner. | **Approved target (enforced by corrective migration `20261210000100_public_schema_usage_correction.sql`):** `USAGE` revoked from `PUBLIC` and `anon`; `USAGE` granted to `authenticated` and `service_role`; no `CREATE` for `PUBLIC`/`anon`/`authenticated`/`service_role`. **Migration 0001 as-written:** grants `USAGE` to `authenticated` only and does not revoke existing `PUBLIC`/`anon`/`service_role` public-schema USAGE. On local `looply-mig0001-test` only, both migrations are recorded as applied and this matrix was verified by read-only inspection (`transaction_read_only = on`); migration history does not prove other environments. |
| `private` | Revoked from `PUBLIC`, `anon`, `authenticated`, `service_role`. | **No `USAGE` granted in 0001** to any client role (`authenticated`, `anon`, `PUBLIC` or `service_role`); corrective migration does not change `private`; never `CREATE`; never added to `<EXPOSED_SCHEMAS>`. |
| `auth` | Not granted by this design. | `<MIGRATION_OWNER_ROLE>` or `<AUTH_TRIGGER_PRIVILEGED_ROLE>` needs `TRIGGER` on `auth.users` for 0012, not schema ownership. |

#### 2.2.6 `private.set_updated_at()` complete specification

- **Migration:** created in 0001, after the default revokes in step 4 of §2.2.5;
  triggers are attached in the table migrations and 0012.
- **Schema and signature:** `private.set_updated_at() RETURNS trigger`, PL/pgSQL,
  `SECURITY DEFINER`, `SET search_path = ''`, owned by
  `<MIGRATION_OWNER_ROLE>`.
- **Body behavior:** a `BEFORE UPDATE` trigger function for each table with an
  `updated_at` column. On every `UPDATE` that reaches it, including a no-op
  update, it sets `NEW.updated_at := clock_timestamp()`; `clock_timestamp()` is
  used so successive updates in one transaction do not share the transaction
  start time. It never changes `created_at`, never reads another table or the
  caller identity, and returns `NEW`. It does not fire on `INSERT`: `updated_at
  NOT NULL DEFAULT now()` on each table covers insert. All object names inside
  the function are written to work under the pinned empty `search_path`.
- **Execution privileges:** `EXECUTE` revoked by signature from `PUBLIC`, `anon`,
  `authenticated` and `service_role` immediately after creation; no client or
  `service_role` grant by default. Trigger firing is engine-driven and does not
  check the invoking client's `EXECUTE` privilege, so revoking execute does not
  disable the trigger (migration plan §7.3 test 35).

#### 2.2.7 `handle_new_user()` behavior, ownership and auth trigger privileges

Created in 0012, specified here so 0001 can record the required ownership and
privileges:

- **Schema and signature:** `private.handle_new_user() RETURNS trigger`,
  `SECURITY DEFINER`, `SET search_path = ''`, owned by `<MIGRATION_OWNER_ROLE>`;
  `EXECUTE` revoked from `PUBLIC`, `anon`, `authenticated` and `service_role`.
- **Trigger:** `AFTER INSERT ... FOR EACH ROW ON auth.users`, created either by
  `<MIGRATION_OWNER_ROLE>` if it holds `TRIGGER` on `auth.users`, or by
  `<AUTH_TRIGGER_PRIVILEGED_ROLE>` under a separately recorded approval. No
  Supabase-managed role name is assumed.
- **Behavior:** derives the new identity only from `NEW.id`; in the same
  transaction inserts `public.profiles(id, username = null, display_name =
  null)`, `public.profile_private(user_id, date_of_birth = null,
  onboarding_completed_at = null)`, `public.account_states(user_id, status =
  'onboarding')` and default `public.user_preferences`. No placeholder
  username, no public author label, no email copied into public tables. A
  failure of any insert rolls back the auth-user insert, so no half-created
  identity is visible.
- **Required privileges to create the trigger:** `TRIGGER` on `auth.users` and
  `EXECUTE` on the function for the creating role. Verify with
  `has_table_privilege('<creating_role>', 'auth.users', 'TRIGGER')` and inspect
  `pg_class.relowner` for `auth.users`. If the required privilege is absent,
  record `<AUTH_TRIGGER_PRIVILEGED_ROLE>` and approval; do not grant `CREATE` on
  `auth` to runtime roles and do not assume `postgres`.

#### 2.2.8 Pre-migration environment inspection checklist (design only)

Run on a local/disposable database only. Record every result with the migration
review; do not contact a hosted project.

- [ ] `select current_user, session_user, current_database(), version();` recorded.
- [ ] `pg_catalog.lower(text)` verified (immutable, `pg_catalog`); **no `citext`**;
      and do not assume `extensions`.
- [ ] `pg_index` functional unique `(pg_catalog.lower(...))`; `pg_opclass`; database collation; `search_path=''`; **no `citext`.** (Case-insensitive finding; unrelated to H2 retention.)
- [ ] Full role list and attributes from `pg_roles` (`rolsuper`, `rolbypassrls`,
      `rolcanlogin`); client roles identified.
- [ ] Role memberships from `pg_auth_members` and `pg_has_role` for
      `<MIGRATION_OWNER_ROLE>` and every creator role.
- [ ] Schema ownership and `CREATE`/`USAGE` privileges from `pg_namespace`,
      `nspacl` (for the `PUBLIC` pseudo-role) and `has_schema_privilege` for
      `anon`, `authenticated` and `service_role` on `public`, `private` and
      `auth`, explicitly including `CREATE` on `public` and `private`; record
      local facts separately from production assumptions.
- [ ] `TRIGGER` privilege on `auth.users` for the intended trigger-creating role
      and owner of `auth.users` recorded.
- [ ] Global and `postgres|public` `pg_default_acl` entries, existing ACLs on
      tables, sequences and functions, and hard-wired defaults inspected,
      including `service_role` (existing query in §2.1).
- [ ] Recorded local preflight: global `pg_default_acl` rows = 0;
      `postgres|public` tables grant `Dxtm` to `anon`/`authenticated`/`service_role`;
      sequences grant `w`; functions grant `postgres=X`; hard-wired function
      `PUBLIC EXECUTE` applies unless overridden. The same preflight recorded
      `service_role` attributes but did not establish a production schema
      `CREATE` grant; 0001 revokes it and 0015 verifies both schemas.
- [ ] Existing object owners from `pg_proc.proowner` and `pg_class.relowner`.
- [ ] Existing functions checked with `has_function_privilege` for `PUBLIC`,
      `anon`, `authenticated` and `service_role`.
- [ ] Existing tables' `relrowsecurity`/`relforcerowsecurity` recorded.
- [ ] `pg_publication_tables` and `<EXPOSED_SCHEMAS>` recorded; `private` absent
      at pre-apply preflight (expected before 0001) and also absent in the
      2026-12-10 read-only inspected-local-DB audit (Migration 0001 application
      UNVERIFIED for that inspected DB).
- [ ] Disposable function test per creator role confirms no default client
      execute grant in both global and `public` scopes (see §7.3 test 36).
- [ ] No production keys, URLs or personal data present in configuration.

## 3. Development database setup

**Local stack verified.** A local Supabase stack has been **started and verified**:
**Supabase CLI 3.5.0**; **native runtime** (`supabase start --runtime native`;
`experimental.stack = true` in `supabase/config.jsonc`); local **PostgreSQL
17.12** healthy (`db.major_version = 17`); local **REST HTTP 200**; local **Auth
health HTTP 200**; **no remote Supabase project is linked**; no production
deployment exists. `supabase/migrations/20261210000000_looply_foundation.sql`
exists (foundation scope only). For the current verified local baseline on disposable local stack `looply-mig0001-test` only, see §1 and §9.1: migrations `20261210000000`, `20261210000100`, and `20261211000000` are recorded as applied and Migration 0002 created the 6 identity tables with RLS enabled. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. The application-schema steps below are future implementation tasks and require explicit approval before execution.

### 3.1 Prerequisites

- **Supabase CLI 3.5.0** (already installed; verified `supabase --version`).
- **Runtime:** **native** for this project (`supabase start --runtime native`;
  `experimental.stack = true`). **Docker/OrbStack is not required** for this
  native-runtime path; the `--runtime` flag also supports `docker`/`podman` on
  setups that have them, but this task uses **native**. (The original plan's
  "Docker Desktop required" assumption is not accurate for this project.)
- A local **PostgreSQL 17** stack via the native runtime (verified PostgreSQL
  **17.12**; `db.major_version = 17`). **Local DB port:** external local Supabase
  connection **`127.0.0.1:29071`** vs **internal `pg_settings.port = 5432`**;
  native stack exposes/proxies `29071`; not Homebrew; not production; no secret
  printed.
- **Node.js** only if a local seed script is used (not currently; `db.seed` is
  **disabled**, see below).
- **Git.**

### 3.2 Initial setup (illustrative; do not run without explicit approval)

Local infrastructure has been started and verified for the local native stack.
Do not re-init, re-start, reset, or otherwise run Supabase lifecycle/setup
commands without explicit approval and a disposable/local scope. `supabase/supabase.lock`
(and `supabase/.supabase.lock.lease`) are Supabase-generated local bookkeeping
created by `supabase start`. The project's local configuration is
**`supabase/config.jsonc`, NOT `supabase/config.toml`.** `supabase init` is not
required for this repository.

For a **fresh** local checkout, accurate native-runtime instructions would be
illustrative only:

```bash
# Local Supabase project ALREADY has supabase/config.jsonc (do NOT re-init).
supabase start --runtime native        # local native stack; explicit approval required
```

`supabase db reset` must not be run without explicit approval on a disposable
local database. After migrations exist and are reviewed, `supabase db reset`
would recreate the local database, apply migrations in order, and (only if
`db.seed.enabled` were `true`) run the seed. `db.seed.enabled` is currently
`false` in `supabase/config.jsonc`; no seed is loaded by this configuration. See
§3.5 and §7.4. Current migration status is tracked in the status section above.

The local `supabase/config.jsonc` must (and currently does, for this MVP):

- expose only the `public` schema to PostgREST (`api.schemas = ["public"]`;
  `api.extra_search_path = ["public"]`);
- keep the `private` schema out of the API;
- **not** rely on Supabase defaults; `api.auto_expose_new_tables = false`;
  explicit grants (migration 0001/0015); **`anon` has no table access**;
- use local development keys only; no production secrets in repo; no
  `service_role`/secret key in any client;
- disable email confirmations for local tests if convenient, but not for
  production;
- **not** run project seeding for this task; **`db.seed.enabled = false`** in
  `supabase/config.jsonc`; `db.seed.sql_paths = ["./seed.sql"]` is dormant while
  disabled; any local seed file is created only in a future task (see §4);
- keep **Storage and Realtime disabled** until their policies are reviewed;
  `storage.enabled = false`; `realtime.enabled = false`; **no media storage
  infrastructure is created and no Realtime channel or publication is enabled
  for the MVP**; notifications are delivered by polling;
- keep top-level `analytics.enabled = false` (local); `db.migrations.enabled =
  true`; `db.major_version = 17`; `experimental.stack = true`.

Realtime remains disabled for the MVP unless separately approved. Before any
enablement, the review checklist must:

1. inspect `pg_publication_tables` and confirm neither `post_authors` nor
   `anonymous_post_owners` is published;
2. confirm no replication publication or Realtime channel exposes those tables;
3. re-verify that views and event filters cannot carry an owner id.

### 3.3 Creating a migration

```bash
supabase migration new looply_foundation
```

The command creates an empty timestamped file. **Selected 0001 filename:
`20261210000000_looply_foundation.sql`** (exists at
`supabase/migrations/20261210000000_looply_foundation.sql`; applied only to the
disposable local Supabase test stack for foundation verification; no production
execution authorized). Migrations must be reviewed like application code. They
must not be edited after being applied to a shared environment.

### 3.4 Local-only configuration

- `.env.local` contains local keys only and is never committed.
- Production service-role keys are stored in the server environment, not in the
  repository.
- **Terminology:** the **publishable key** (formerly "anon key"; Supabase CLI
  3.5.0 prints `Publishable`) is **intended for client use**; it grants no table
  access by itself (RLS + grants still apply). The **secret / `service_role`
  credential** (CLI prints `Secret`) **must remain server-side**, never in the
  mobile app, Git, logs, or output. The mobile app receives only the Supabase
  URL and the **publishable key** (and the user's JWT for authenticated
  requests). No secrets were read or printed for this task.
- Local test users use fake identities and fake data.
- No production data is copied into local development.

### 3.5 Useful commands

```bash
supabase status
supabase db lint
supabase test db
supabase db dump --schema public -f /tmp/looply_schema.sql
supabase gen types typescript --local > /tmp/database.types.ts
```

`supabase db reset`, `supabase db push`, `supabase test db`, and commands that
target a linked remote project are **not part of this task** and must not be run
without explicit approval on a disposable local database. **`supabase db reset`
in particular recreates the local database, applies migrations in order and (only
if `db.seed.enabled=true`) runs the seed — it is NOT instructed as part of this
task; `db.seed.enabled=false`; no seed is loaded; no migrations exist yet; no
tests have been run.** `supabase status` above is read-only inspection.

## 4. Seed data for local testing

**Not created or run for this task.** `supabase/config.jsonc` has
**`db.seed.enabled = false`**; `db.seed.sql_paths = ["./seed.sql"]` is dormant;
**no `supabase/seed.sql` file exists yet and no seed has been executed**; no
`supabase db reset` (which would otherwise apply a seed) is instructed as part
of this task. The fixtures below are a **future** local-only plan, not applied.

Seed data is local-only and must never be applied to production. The seed should
be deterministic so RLS tests can reference stable UUIDs.

### 4.1 Seed fixtures

| Fixture | Purpose |
| --- | --- |
| `user_incomplete` | Auth user with an incomplete profile: null username/display, onboarding state. |
| `user_alice` | Ordinary onboarded user. |
| `user_bob` | Ordinary onboarded user, follows Alice. |
| `user_carol` | Ordinary onboarded user, blocked by Alice. |
| `user_community_admin` | Admin of the test community. |
| `user_community_mod` | Moderator of the test community. |
| `user_platform_mod` | Platform moderator in `user_roles`. |
| `community_public` | Public, open community. |
| `community_private` | Members-only, request-to-join community. |
| `post_named` | Alice's public named post. |
| `post_anonymous` | Alice's anonymous post with an `anonymous_post_owners` row. |
| `post_community` | Community post. |
| `comment_on_anonymous` | Comment by Bob on Alice's anonymous post. |
| `reaction_on_anonymous` | Reaction by Bob on Alice's anonymous post. |
| `poll_open` | Open poll with three options. |
| `poll_closed` | Closed poll with two options. |
| `challenge_open` | Open challenge. |
| `challenge_closed` | Ended challenge. |
| `report_post` | Report by Bob against a post. |
| `report_user` | Report by Carol against Bob. |
| `notification_alice` | Notification for Alice from Bob. |
| `moderation_action` | Platform action for audit tests. |

### 4.2 Auth users

Seeding Supabase Auth users through raw SQL is brittle because the `auth` schema
is managed by GoTrue. The preferred local approach is:

1. Start the local Supabase stack. (Already verified; local native.)
2. Run a local-only script that uses the local service-role key and the Auth
   Admin API to create test users. (Service-role key server-side only; not run.)
3. Run `supabase/seed.sql` to insert public-schema rows using the returned
   UUIDs. (Future; no `supabase/seed.sql` exists yet; `db.seed.enabled=false`;
   not part of this task.)

If the team chooses to seed `auth.users` directly, the seed must be pinned to the
local Supabase version and must not be used against a hosted project. The script
approach is safer.

### 4.3 Seed safety rules

- No real email addresses, names, phone numbers or personal data.
- No production tokens or keys.
- No service-role key in the seed file or repository.
- Seed only after migrations succeed.
- Seed must be idempotent or run only after `db reset`. (Future; `db reset` is
  not instructed as part of this task; `db.seed.enabled=false`; nothing is
  applied now.)
- Seed data must include blocked pairs, anonymous posts, private communities and
  moderator roles so RLS tests are meaningful.
- Seed must not be used to demonstrate a feature as "working"; it is test data.

## 5. Safe schema changes

### 5.1 Additive changes

- Add nullable columns or columns with a constant default. PostgreSQL 11+ stores
  constant defaults without rewriting the table.
- Add new tables with RLS enabled and no client grants until policies are ready.
- Add new indexes on empty or small tables directly. For large tables, plan a
  concurrent index build.
- Add new check constraints as `NOT VALID`, then validate in a later migration:

```sql
alter table public.posts
  add constraint posts_content_len
  check (char_length(coalesce(content, '')) <= 5000) not valid;

alter table public.posts validate constraint posts_content_len;
```

### 5.2 Renames and removals

Use expand/contract:

1. Add the new column or table.
2. Backfill in bounded batches.
3. Dual-write or dual-read in the application.
4. Verify counts and application behaviour.
5. Remove the old path in a later release.

Never rename or drop a column and deploy the application change in the same
step. Never drop a table that still holds reports, moderation actions or other
audit data without a retention and legal review.

### 5.3 Indexes

- Create ordinary indexes in the table migration when the table is new.
- For a large existing table, `CREATE INDEX CONCURRENTLY` cannot run inside a
  transaction. Use an approved non-transactional runbook or a maintenance
  window; do not assume the standard transactional migration path supports it.
- Drop an invalid concurrent index and retry if the build fails.
- Avoid duplicate indexes. The RLS matrix and database design list the intended
  indexes.

### 5.4 Constraints and locks

- Set `lock_timeout` and `statement_timeout` for migrations on large tables.
- Avoid `ALTER TABLE ... TYPE` on large tables; it rewrites data and takes heavy
  locks.
- Validate constraints during low-traffic windows.
- Avoid long backfill transactions. Process rows in id or timestamp ranges and
  commit between batches.
- Re-run `ANALYZE` after large backfills.

### 5.5 RLS changes

- Add new policies before removing old ones where both must coexist during a
  rollout.
- Never disable RLS to "fix" a permissions problem. Fix the policy.
- Test each policy change with real JWT roles.
- Revoke grants before enabling a new exposed table.
- Review `security definer` functions whenever a policy changes.

### 5.6 Destructive changes

A destructive change requires:

1. a written reason and owner;
2. a fresh backup or verified restore point;
3. a tested restore procedure;
4. a maintenance window or online migration plan;
5. a rollback decision tree;
6. approval from the project owner.

## 6. Rollback limitations and recovery

### 6.1 What rollback means

Supabase migrations are forward-only. There is no supported automatic `down`
migration. A failed transactional migration is rolled back by PostgreSQL, but a
successful migration must be corrected with a new forward migration.

### 6.2 Failure cases

| Failure | Recovery |
| --- | --- |
| SQL error in a transactional migration | Fix the migration file before it is applied to a shared environment; rerun locally. On a shared environment, create a corrective forward migration. |
| Failed `CREATE INDEX CONCURRENTLY` | Drop the invalid index and retry outside the failed transaction. |
| RLS policy too restrictive | Add a corrective policy in a new migration; do not disable RLS. |
| RLS policy too permissive | Immediately revoke the affected grant or drop the policy in a new migration, then audit access logs and notify the owner. |
| Bad backfill | Stop the job, restore the affected columns from backup if possible, or run a corrective backfill. |
| Data loss from a destructive migration | Restore from the most recent verified backup or point-in-time recovery if the plan supports it. Reconcile data written after the restore. |
| Corrupt migration ledger | Do not edit the ledger manually. Escalate to the database owner. |
| Deletion job failure | Retry idempotently; report the failure; do not mark the account deleted until completion. |

### 6.3 Recovery procedure

1. Stop application writes if data integrity is at risk.
2. Identify the last known good schema and data point.
3. Restore to a separate recovery database first.
4. Verify the schema, row counts, RLS policies and critical relationships.
5. Switch traffic only after verification.
6. Reconcile data created after the backup.
7. Document the incident and add a regression test.

### 6.4 Rollback caveats

- Restoring a database also restores deleted rows, including account-deletion
  tombstones and moderation state. Reconciliation is required.
- Backups may contain personal data that a user asked to delete. Retention and
  disclosure must cover this.
- A rollback of a migration does not roll back client releases, storage objects
  or external audit logs.
- RLS policy rollback is security-sensitive. Prefer a corrective deny policy over
  a broad temporary allow.

## 7. RLS verification

RLS verification is mandatory before any deployment. The plan uses local
Supabase and pgTAP.

### 7.1 Test layout

```text
supabase/
  migrations/
  tests/
    migration_0001.test.sql
    identity_rls.test.sql
    onboarding.test.sql
    pg_catalog_lower_search_path.test.sql
    anonymous_posts.test.sql
    communities_rls.test.sql
    community_join.test.sql
    feed_grant.test.sql
    idor_rpcs.test.sql
    content_rls.test.sql
    polls_rls.test.sql
    polls_rpc.test.sql
    poll_concurrency.test.sql
    challenge_concurrency.test.sql
    challenges_rls.test.sql
    notifications_rls.test.sql
    reports_moderation_rls.test.sql
    rpc_authorization.test.sql
    function_privileges.test.sql
  seed.sql
```

`poll_concurrency.test.sql` and `challenge_concurrency.test.sql` need two
independent sessions, such as a `dblink` harness or an external script. A single
pgTAP transaction cannot prove row-lock serialization.

### 7.2 Test roles and claims

Tests must impersonate real roles and JWT claims. They must not run as the table
owner or service role when checking client isolation.

Illustrative setup:

```sql
begin;
select plan(10);

set local role authenticated;
select set_config(
  'request.jwt.claims',
  json_build_object('sub', '00000000-0000-0000-0000-000000000001',
                    'role', 'authenticated')::text,
  true
);
select set_config(
  'request.jwt.claim.sub',
  '00000000-0000-0000-0000-000000000001',
  true
);

-- Assertions go here.

select * from finish();
rollback;
```

Each test file should cover:

- allowed read of own rows;
- denied read of another user's rows;
- denied insert with a forged owner id;
- denied update of another user's row;
- denied delete of another user's row;
- allowed operation through the intended RPC;
- denied operation through a direct table call;
- anonymous author non-disclosure;
- blocked-user visibility;
- moderator and community-admin boundaries.

### 7.3 Required negative tests

At minimum:

1. `anon` cannot select any public table.
2. User A cannot read User B's `profile_private`.
3. User A cannot update User B's profile or posts.
4. User B cannot read User A's `post_authors` row or `anonymous_post_owners` row.
5. `posts_feed` returns null author fields for anonymous posts and joins neither
   ownership table.
6. A community moderator cannot resolve named or anonymous authorship.
7. A platform moderator can resolve a named author through `moderation_resolve_post_author`
   and an anonymous owner through `moderation_resolve_anonymous_post_author`,
   each only through the audited RPC with a reason; missing, inaccessible and
   wrong-type posts return the same `post_author_not_available` error.
8. A user cannot insert a platform role.
9. A community member cannot promote themselves.
10. The last community admin cannot leave or be demoted; only a
    parent-community hard-delete cascade may remove the membership after the
    community row is gone.
11. A reporter cannot read another reporter's reports.
12. A reported user cannot read the report against them.
13. A community moderator receives no reporter identity from the redacted queue.
14. A user cannot insert a notification for another user.
15. A blocked pair cannot see each other's non-anonymous content.
16. Direct `INSERT`, `UPDATE` and `DELETE` on `polls`, `poll_options` and
    `poll_votes` are denied for `authenticated`, including own `poll_votes` rows.
17. `cast_poll_vote` creates exactly one vote; a duplicate is rejected with
    `already_voted`.
18. `change_poll_vote` updates an existing vote and never inserts a missing one.
19. `withdraw_poll_vote` deletes the vote; a second withdrawal while open is an
    idempotent no-op.
20. A vote after `closes_at` is rejected, including a transaction that waited on
    the poll lock across the deadline.
21. A vote for an option from another poll is rejected.
22. `edit_poll` succeeds before the first vote and is rejected after the first
    vote, after closure, or for a non-owner.
23. Withdrawing the first vote does not clear `first_vote_at`; a later `edit_poll`
    is still rejected.
24. A vote and `close_poll` serialize; a waiting vote re-checks closure and fails.
25. A concurrent vote and `edit_poll` serialize; this requires a two-session test.
26. `get_poll_results` returns aggregates only and no voter ids, applies the
    effective-close rule and requires the caller's vote for `after_vote`.
27. A second challenge participation is rejected.
28. A user cannot join a community challenge without active membership.
29. A user cannot submit a challenge after `ends_at`.
30. A client cannot update or delete a moderation action.
31. A direct call to a `private` helper is not exposed through PostgREST.
32. `has_function_privilege('anon', '<signature>', 'EXECUTE')` is false for every
    function.
33. `has_function_privilege('authenticated', '<signature>', 'EXECUTE')` is true
    only for the approved public RPCs in database design §7.2 and the specific
    `private` helpers that RLS policies require.
34. `authenticated` has no execute on trigger functions or
    `private.lock_poll_for_update`.
35. A trigger still fires after client execute is revoked from its function.
36. A disposable function created by each configured owner role has no `EXECUTE`
    grant to `PUBLIC`, `anon`, `authenticated` or `service_role`; both global and
    `postgres|public` `pg_default_acl` entries are inspected for every owner role.
37. No `GRANT EXECUTE ... TO PUBLIC` or `TO anon` remains.
38. `poll_vote_mark_first()` is a `BEFORE INSERT` trigger that acquires the poll
    lock before setting `first_vote_at`; a direct service-role insert cannot
    bypass the lock.
39. `poll_first_vote_immutable()` rejects clearing or changing a non-null
    `first_vote_at`, including for `service_role`.
40. `poll_lock_after_vote()` does not fire for `close_poll`'s `closed_at` update;
    close still succeeds after the first vote. Deleting a voted poll still
    succeeds through a non-raising parent-cascade branch, while a direct option
    delete after the first vote is rejected with
    `option_locked_after_first_vote`.
41. A community admin cannot grant a platform role through
    `set_community_member_role` or a direct `user_roles` write.
42. A community moderator cannot obtain reporter identity through
    `list_community_reports` or `resolve_report`.
43. Every table/function owner is in the configured owner-role list or has no
    `CREATE` privilege; schema ACLs show no `CREATE` for `PUBLIC`, `anon`,
    `authenticated` or `service_role` on `public` and `private`, including both
    `service_role` checks.
44. Global and `postgres|public` per-schema `ALTER DEFAULT PRIVILEGES` entries are
    both present; per-schema defaults are additive and do not mask a global
    grant; the test confirms no `PUBLIC`/`anon`/`authenticated`/`service_role`
    grant remains for future objects in `public`.
45. A new auth user has null `username` and null `display_name`; the profile is
    not visible to other users and cannot create content until
    `complete_onboarding` succeeds atomically.
46. An anonymous post has exactly one `anonymous_post_owners` row and no
    `post_authors` row; a named post has exactly one `post_authors` row and no
    anonymous-owner row, including after an idempotent creation retry.
47. A direct attempt to change `post_id` or `author_id` in either ownership table
    is rejected; corrupt combinations are rejected by `post_ownership_validate()`.
48. `soft_delete_post` and `manage_anonymous_post` are idempotent, owner-only,
    hide the post and delete notifications; `soft_delete_comment` hides the reply
    subtree because an ancestor is no longer `published`.
49. An account-deleted null-author post or comment remains visible under the
    documented null-author rule; a block against a deleted account cannot be
    inferred from content disappearance.
50. A deletion request row survives `request_account_deletion` completion and
    profile deletion because it has no FK; it contains no unnecessary PII.
51. Community metadata tests assert the **approved** visibility: public
    discovery exposes only `name` + `slug`; no table-level `SELECT` on
    `communities`; explicit column-level `SELECT (name, slug)`; detailed metadata,
    rules and member count require `private.can_view_community_details`; join
    validation (`private.can_join_community`) is independent; no private-column
    leakage.
52. A direct manager `UPDATE`/`DELETE` on `community_members` is denied; role,
    ban, unban and removal go through audited RPCs.
53. A parent-community hard-delete cascade removes the last admin membership only
    after the community is gone; ordinary last-admin leave is still rejected.
54. A community-scoped `moderation_actions` row has immutable id/name snapshots;
    after community deletion the live FK is null and the snapshot remains.
55. A community moderator queue and `resolve_report` omit `reports.details`.
56. A duplicate vote under `ON CONFLICT DO NOTHING` does not set
    `first_vote_at`; the marker trigger checks for an existing vote under the poll
    lock.
57. A direct option delete after the first vote raises
    `option_locked_after_first_vote` when the parent exists, but a parent-poll
    cascade succeeds with a non-raising lookup when the parent is gone.
58. `poll_options.poll_id` is immutable.
59. A concurrent `join_challenge` and `cancel_challenge` serialize on the
    `challenges` row; this requires a two-session test.
60. `anon` and `authenticated` have no `CREATE` on `public` or `private`; the
    configured owner retains ownership.
61. No approved `service_role` path directly UPDATEs or DELETEs `poll_votes`.
62. `get_poll_results` uses the single effective-close rule and `after_vote`
    requires the caller's own vote.
63. An anonymous post is edited and soft-deleted only through
    `manage_anonymous_post` with `anonymous_post_owners` ownership; a non-owner,
    a caller on a named post and a caller supplying an owner id are denied with
    the same uniform error; moderator removal remains `moderate_post`.
64. No client role can SELECT either ownership table directly; no view, RPC,
    notification payload, search/community endpoint or Realtime publication joins
    or returns the anonymous owner, and error messages do not distinguish missing
    from unauthorized posts.
65. `moderation_resolve_anonymous_post_author` succeeds only for a platform
    moderator with a reason, writes an immutable `resolve_post_author` audit row
    on success, and returns the same `post_author_not_available` error for
    missing, inaccessible and wrong-type posts with no audit row.
66. Account deletion deletes the anonymous-owner row with the account, leaves the
    retained post without an ownership record and makes later resolution return
    the uniform error; if a post is purged (only via approved retention), the row
    is deleted by cascade; no purge schedule is asserted.
67. Moderator removal and author soft deletion retain the ownership row; no
    purge schedule is asserted; no irreversible purge until approved retention
    and external legal-hold procedures exist; no owner id appears in the
    resulting notification or API response.
68. With no fallback trigger, a creation RPC that fails to insert its ownership
    row is rejected at commit by `post_ownership_validate()`; a live anonymous
    post with zero or two owner rows cannot be committed.
69. Named-post ownership corruption (anonymous owner row on a named post) and
    anonymous-post corruption (named vault row on an anonymous post) are rejected
    at commit, including when written by a trusted definer path.
70. A deliberately failing audit insert makes both resolution RPCs roll back and
    return no owner id; no partial `resolve_post_author` audit row remains.
71. Two sessions race account deletion against `create_post`; the FK `KEY SHARE`
    and profile `FOR UPDATE` interactions serialize or one transaction aborts,
    and no live anonymous post without its correct owner is committed.
72. A deliberately faulty `security_invoker` view that joins an ownership table
    is denied by missing grants and returns no owner id; a definer view attempting
    the same join is rejected by review/test policy.
73. Unauthorized ownership recording is rejected: a client cannot call
    `private.record_anonymous_post_owner`, a conflicting owner is rejected without
    disclosure, and a duplicate recording by the same owner is idempotent.
74. Direct nulling of a live `posts.author_id` is rejected, including by a
    privileged/session-role update; the real account-deletion cascade succeeds.
75. `pg_publication_tables` inspection confirms neither ownership table is
    published; Realtime remains disabled unless separately approved.
76. All permitted audit FK-null transitions (`community_id`, `actor_id`,
    `report_id`, `reverses_action_id`) succeed with every other column unchanged;
    a direct UPDATE or DELETE of an audit row is rejected.
77. With an empty `search_path`, `private.set_updated_at()` exists with the
    signature in §2.2.6, has no `PUBLIC`/`anon`/`authenticated`/`service_role`
    execute grant, and an update sets `updated_at` to an actual later time without changing
    `created_at`; a trigger still fires after client execute is revoked.
78. With an empty `search_path`, `private.handle_new_user()` is owned by the
    configured role, has no client execute grant, and an `auth.users` insert
    produces exactly one incomplete profile, private row, onboarding state and
    preferences row with null username/display; the creating role's `TRIGGER`
    privilege on `auth.users` is verified, and a forced failure rolls back the
    auth insert.
79. The 0001 inspection checklist (§2.2.8) is recorded: `pg_catalog.lower(text)` + `pg_index` functional unique + collation + `search_path=''` (**no `citext`**), role memberships, schema `CREATE`/`USAGE`, object owners, default ACLs and publications all match the configured values.
80. With `SET search_path = ''`, `complete_onboarding` inserts a unique username (`text` + `(pg_catalog.lower(username))`, `pg_catalog.lower`, `username_taken`; no `citext`), sets
    `profile_private.onboarding_completed_at`, and a second attempt cannot claim
    the same username; a forced failure leaves the profile incomplete.
81. With `SET search_path = ''`, community slug uniqueness + lookup use `text` + `(pg_catalog.lower(slug))` + `pg_catalog.lower(slug)=pg_catalog.lower(input)`; `pg_catalog.lower`; no `citext`, `extensions.lower`, `extensions.=`.
82. After successful onboarding, `private.is_onboarded()` returns true, the user
    can create their first post and first comment, and before completion both
    attempts are rejected with the same non-enumerating error.
83. A non-member can self-join an eligible members-only community through
    `private.can_join_community` without any public `SELECT` on that community's
    metadata; the helper returns a boolean only, and a banned, deleted or
    ineligible community returns the same uniform error.
84. Community join validation rejects a request join that would create an active
    membership, a banned user, an ineligible role, and repeated pending requests;
    `private.can_view_community` implements the approved content-visibility
    rule; `private.can_view_community_details` is separate and independent of
    `private.can_join_community`.
85. `posts_feed` is granted `SELECT` to `authenticated` in 0016, has no `anon`
    grant, keeps `security_invoker = true`, returns no ownership field for named
    or anonymous posts, and a post that fails base-table RLS is not returned
    through the view.
86. For every challenge join, submit, withdraw and reactivate RPC, the
    `challenges` row is locked, `clock_timestamp()` is re-read after the lock, a
    transaction that waited past `ends_at` is rejected, uniqueness and
    participation history are preserved, and two sessions serialize correctly.
87. Challenge withdrawal and reactivation reuse the same participation row;
    rejoin after leave/ban is impossible without passing the documented
    membership and moderation checks, and a community ban is not bypassed.
88. A retention index on `challenges(deleted_at)` exists for soft-deleted rows
    and excludes live rows; `reports` has a `(resolved_at)` retention index;
    **necessary indexes are preserved; no unapproved purge deadline is
    implied**; no irreversible purge until approved retention and external
    legal-hold procedures exist.
89. `private.can_view_profile(target_user)` and the uniform error taxonomy are
    applied by `get_follow_counts`, `create_report`, post/comment lookups and
    every other RPC taking a user-supplied id; cross-user tests show identical
    responses for hidden, private, inaccessible and nonexistent targets.
90. No database mechanism implements a legal hold: retention jobs have no
    legal-hold table/column to consult in this design and must defer to the
    separately approved external legal-hold procedure before deleting evidence;
    no irreversible purge until approved retention and external legal-hold
    procedures exist; all retention durations remain provisional; no retention
    period is invented.
91. Every `SECURITY DEFINER` function is recorded in a review with its owner,
    pinned `search_path`, actor derivation and authority check; `FORCE ROW LEVEL
    SECURITY` remains off with the RLS matrix §1.2 justification recorded, and
    the object owner is not used by a client role.

**CB3 age-validation boundary tests (documented, not executed; see testing
strategy "Age validation boundary tests").** Migration 0002 creates
`profile_private` with immutable, clock-free CHECKs only (`date_of_birth IS
NULL OR date_of_birth >= DATE '1900-01-01'`; no `CURRENT_DATE`/
`CURRENT_TIMESTAMP`/`now()` in any `profile_private` CHECK; `date` type rejects
invalid calendar dates); migration 0012 adds `profile_private_dob_guard`
`BEFORE INSERT OR UPDATE`; migration 0013 adds `complete_onboarding`; the
`private.is_onboarded()` helper is in 0011.

92. No clock-dependent expression appears in any `profile_private` CHECK; only
    immutable DOB format/range checks are kept in `CHECK`.
93. Server-side 18+: `complete_onboarding` rejects `p_date_of_birth` NULL and
    NOT `private.is_18_plus(p_date_of_birth, current_date)`; under-18 cannot
    onboard; `profile_private_dob_guard` rejects under-18 on insert/update;
    **not** `current_date - INTERVAL '18 years'` alone.
94. **18th-birthday boundary:** `on_date = eighteenth_birthday - 1` rejected;
    `on_date = eighteenth_birthday` accepted (inclusive);
    `eighteenth_birthday = birthday_in_year(dob, year+18)`; `is_onboarded()`
    matches.
95. **1900-01-01 lower bound** accepted when 18+ otherwise holds; earlier
    rejected; **future DOB rejected**; NULL DOB allowed pre-onboarding, not
    post-onboarding; invalid calendar date rejected.
96. **DOB immutability after onboarding:** `OLD.date_of_birth IS DISTINCT FROM
    NEW.date_of_birth` rejected once `onboarding_completed_at` is set (or DOB
    recorded for onboarding); cannot change/clear/null; no client write path;
    only an explicitly authorized and reviewed process may alter DOB, none
    designed; `onboarding_completed_at` cannot be changed except by the
    documented process.
97. `private.is_onboarded()` cannot treat an underage account as onboarded;
    underage/missing DOB returns false; re-checks 18+ every call.
98. **Legal review** of the 18+ age-assurance approach remains required before
    public launch; self-declared DOB is not claimed legally sufficient;
    Feb-29 policy is a product default, **not** a universal legal rule;
    jurisdiction-specific legal review.

**February 29 policy + boundary tests (CB3; documented, not executed).** Policy:
born Feb-29 → birthday Feb-29 in leap years; in non-leap years recognized
**Mar-1**; NOT universal legal; `private.birthday_in_year`;
`private.eighteenth_birthday`; `private.is_18_plus`; `private.is_leap_year`;
not `current_date - interval '18 years'`; same rule in `complete_onboarding` +
`profile_private_dob_guard` + `is_onboarded`.

- Feb-29 birth date in a leap year.
- Feb-28 immediately before non-leap-year birthday → not 18+.
- Mar-1 on non-leap-year birthday → 18+ inclusive.
- Feb-28 and Feb-29 in a leap year.
- day before vs day of 18th birthday.
- future dates, NULL, under-18.
- Feb-29-born `eighteenth_birthday` = Mar-1 in non-leap 18th year; not clamped
  to Feb-28; PG `date - interval` Feb-29→Feb-28 clamping not relied on.

**`profile_private_dob_guard` onboarding_completed_at hardening (CB3;
documented, not executed).** `BEFORE INSERT OR UPDATE`.

- reject `onboarding_completed_at IS NOT NULL` if DOB NULL.
- reject `onboarding_completed_at IS NOT NULL` if NOT `is_18_plus`.
- only `complete_onboarding` may set `onboarding_completed_at`.
- no alternate onboarding path sets timestamp without valid DOB.
- `onboarding_completed_at` once non-null immutable.
- no custom GUC authorization proof; any proposed `looply.onboarding_in_progress`
  marker is defense-in-depth only, not sole authorization; **not assume only
  `complete_onboarding` can `set_config`.** `profile_private_dob_guard` can't
  prove which `SECURITY DEFINER` initiated a write + can't prove no unintended
  privileged `SECURITY DEFINER` (impl + catalog inspection); no exposed RPC;
  no client `profile_private` write; trusted `service_role` privilege review;
  trusted migration-owner outside malicious-client + `FORCE RLS` not enough +
  can `DISABLE TRIGGER`,`DROP`,`GRANT`,`BYPASSRLS`,`set_config`,`ALTER`,`FOR
  ROLE`,`pg_default_acl`; `PUBLIC` `EXECUTE` revoked; `pg_proc.proowner`,
  `pg_auth_members`,`pg_default_acl`,`has_function_privilege`,`has_table_privilege`;
  `search_path=''`. **`onboarding-authorization: **Architecture decision
  accepted; implementation and runtime verification pending.** `**not
  runtime-verified.**
- no circular `is_onboarded()`.

**H1 anonymous-post / community-visibility concurrency tests (documented, not
executed; see testing strategy "H1 anonymous-post / community-visibility
interlock tests").** Migration 0012 `community_visibility_anonymous_guard`
`BEFORE UPDATE OF visibility` on `communities` + `posts_anonymous_community_guard`;
order `communities` -> `posts` -> `community_members`; uniform
`anonymous_community_not_allowed`. These need two independent sessions; a
single pgTAP transaction cannot prove row-lock serialization. **Required
invariant** (not weakened) but **not proven by documentation**; current
strategy intends serialization + recheck-after-lock; `READ COMMITTED` snapshot;
ordering; ABBA; retry; runtime-verification (§ database-design 2.2.1/7.4-H1);
not claiming both cannot commit.

99. `community_visibility_anonymous_guard` rejects `public→members_only` when a
    live anonymous post exists; live = `is_anonymous=true AND deleted_at IS NULL
    AND status <> 'deleted'`; soft-deleted excluded; `hidden`/`removed`
    moderated anonymous posts still block; `moderate_post` `removed→published`
    re-checks `private.community_allows_anonymous`; deleted-author anonymous
    posts remain live and block; public-only anonymous rule preserved.
100. **Two-session scenario A:** session A anonymous `create_post`/
    `create_poll_post` on a public community; session B `UPDATE communities SET
    visibility='members_only'` on the same community; both serialize on
    `communities` `FOR UPDATE`; **required outcome** `anonymous_community_not_allowed`
    for the loser; recheck-after-lock; `READ COMMITTED`; **not proven by doc;
    runtime**.
101. **Two-session scenario B:** session B `public→members_only` racing session
    A anonymous insert; conceptual order `communities` -> `posts` ->
    `community_members`; NOT proven no-ABBA; `READ COMMITTED`; retry; loser
    re-checks; required `anonymous_community_not_allowed`; runtime.
102. **Two-session scenario C:** concurrent `moderate_post` `removed→published`
    restoration of an anonymous post and `public→members_only`; restoration
    re-checks `private.community_allows_anonymous` + visibility under lock;
    cannot create anonymous-in-members-only; not proven; runtime.

These are documented tests only. None have been written or executed against a
database in this task.

### 7.4 Running tests

```bash
supabase db reset   # future, explicitly approved, disposable LOCAL db only
supabase test db
```

`supabase test db` is the intended pgTAP runner. **These commands have not been
run in this task.** `supabase db reset` is **not instructed as part of this
task** and must not be run without explicit approval on a disposable local
database; `db.seed.enabled=false`; no seed is loaded; no migrations exist yet.

### 7.5 Manual API checks

After automated tests, use the local PostgREST endpoint with:

- the publishable key (formerly "anon key"; CLI prints `Publishable`; no table
  access) and no JWT;
- a normal user JWT;
- a community moderator JWT;
- a platform moderator JWT.

Confirm that PostgREST exposes only the intended tables and views and that the
`private` schema is absent. Do not use the service-role key for client-behaviour
checks.

## 8. Backup and recovery within free-tier limits

Free-tier capabilities can change. Verify the current Supabase plan before
relying on any backup feature.

### 8.1 Assumptions

- Point-in-time recovery is a paid feature and must not be assumed on the free
  tier.
- Automated daily backups may be limited or absent on the free tier.
- The database schema is versioned in Git; the data is not.
- A backup that has never been restored is not a verified backup.

### 8.2 Minimum plan

1. Before every destructive or high-risk migration, export the schema and data
   with `supabase db dump` or `pg_dump`.
2. Encrypt the dump and store it outside the repository with restricted access.
3. Keep backup dumps per a provisional backup-retention policy; **backup
   retention duration is not finalised, no retention period is invented, no
   backup is deleted until approved retention and external legal-hold
   procedures exist, and no irreversible purge until approved retention and
   external legal-hold procedures exist.**
4. Record the dump timestamp, schema migration version and checksum.
5. Run a restore into a disposable local database at least quarterly.
6. Never store dumps in Git, cloud drives with public links, or chat messages.
7. Delete dumps according to the retention policy and account-deletion
   obligations.
8. Document that backups may retain deleted data for their retention window.

### 8.3 Restore drill

1. Create an empty local Supabase database.
2. Restore the dump.
3. Apply any migrations newer than the dump.
4. Run the RLS test suite.
5. Verify that named-post vault rows, anonymous-owner rows, reports and
   moderation records survived, and that no client-visible field exposes either
   ownership table.
6. Record the result and any schema drift.

### 8.4 What free-tier backup cannot guarantee

- Recovery to an arbitrary second.
- Protection against a compromised project owner or leaked service-role key.
- Protection against deletion of the Supabase project itself.
- Long-term archival.

A paid plan or an external backup process is required before public launch if
these guarantees are needed.

## 9. Migration review checklist

Before a migration is merged:

- [ ] The migration has one purpose and a descriptive name.
- [ ] It is ordered correctly and depends only on earlier migrations.
- [ ] New tables have RLS enabled and no unintended grants.
- [ ] Foreign keys state `ON DELETE` behaviour explicitly.
- [ ] Unique constraints prevent duplicate reactions, votes, memberships and
      participations.
- [ ] Check constraints cover status values and length limits.
- [ ] Indexes match documented query patterns and do not duplicate existing
      indexes.
- [ ] Security-definer functions have a pinned empty `search_path` and derive the
      actor from `auth.uid()`.
- [ ] Public RPCs validate authority and never accept an actor id.
- [ ] Community-scoped RPCs cannot grant platform roles or expose reporter
      identity.
- [ ] Only `moderation_resolve_post_author` and
      `moderation_resolve_anonymous_post_author` return private owner ids; both
      are platform-only, require a reason, insert the `resolve_post_author` audit
      row in the same transaction before returning, roll back on audit failure
      and are uniform on failure.
- [ ] Local 0001 owner/creator `postgres` is recorded; every role that creates
      objects has both global `ALTER DEFAULT PRIVILEGES FOR ROLE` revokes and
      `IN SCHEMA public` per-schema revokes, covering `PUBLIC`, `anon`,
      `authenticated` and `service_role`; neither scope is omitted.
- [ ] `EXECUTE` is revoked from `PUBLIC`, `anon`, `authenticated` and
      `service_role` on every function before approved grants; a disposable
      function per owner confirms both default scopes. Per-signature revoke
      `PUBLIC,anon,authenticated,service_role` then grant only intended.
- [ ] **No `repair_retained_left_role` in MVP** (Round 8 Decision B).
      Retained-`left` `status='left' AND role<>'member'` → `join_community`
      fails closed; `community_member_guard` rejects elevated reactivation; no
      automatic normalization; no automatic reactivation/unban; `community_remove`
      →`left` resets `role='member'`; exceptional retained-left repair =
      **trusted approved audited maintenance** (no client RPC; no new RPC; no
      caller-ID GUC; no `DISABLE TRIGGER`; trusted infra; atomic
      `community_role_change` + immutable snapshots + actor + target + reason
      same-txn + audit-failure rollback + no partial + no erase/reversal;
      `role='member'`,`status='left'`,no reactivation,no other field; membership
      remains `left`; subsequent valid `join_community`; last-admin; `community_member_guard`;
      `community_member_guard` can't reliably identify calling RPC; `service_role`
      + migration-owner + `FORCE ROW LEVEL SECURITY` + `BYPASSRLS` not proven).
      **What needs approval documented.** `community_member_guard`.
- [ ] `poll_votes` has no direct client write policy or grant; poll writes use
      the approved RPCs, and no approved `service_role` path directly UPDATEs or
      DELETEs votes.
- [ ] `anon` and `authenticated` have no `CREATE` on `public` or `private`.
- [ ] Profile onboarding/username constraints and the account-deletion no-FK
      decision are implemented as documented.
- [ ] `post_authors` and `anonymous_post_owners` are mutually exclusive: one row
      in the correct table per live post, zero rows in both for the documented
      deleted-author states; the deferred `post_ownership_validate()` check
      catches bypass paths, and neither table has a client grant.
- [ ] Ownership is created only by `create_post`/`create_poll_post` from verified
      `auth.uid()`; no fallback trigger, no client-supplied owner id, no
      service-role shortcut, and conflicting ownership is rejected without
      disclosure.
- [ ] `posts_immutable_fields()` permits only FK-driven `author_id` nulling and
      rejects direct nulling; all four audit FK-null transitions are permitted
      and every other audit update/delete is rejected.
- [ ] Migration order is 0005 tables/constraints, 0011 helper, 0012 triggers.
- [ ] Realtime publications exclude both ownership tables; `pg_publication_tables`
      is inspected before any enablement.
- [ ] Community metadata visibility is **approved**: public discovery exposes
      only `name` + `slug`; no table-level `SELECT` on `communities`; explicit
      column-level `SELECT (name, slug)`; detailed metadata/rules/member count
      require `private.can_view_community_details`.
- [ ] Last-admin guard has the parent-cascade exception and a test for it.
- [ ] Poll option deletes use the non-raising parent lookup; `poll_id` is
      immutable; duplicate `ON CONFLICT` inserts cannot set `first_vote_at`.
- [ ] `reports.details` is omitted from community queues and `resolve_report`;
      community snapshots are immutable and survive community deletion.
- [ ] `polls.first_vote_at` is set by a `BEFORE INSERT` trigger under the poll
      lock and cannot be cleared or changed.
- [ ] Poll vote, option-edit and close paths lock the `polls` row and re-check
      closure with `clock_timestamp()`.
- [ ] `poll_lock_after_vote()` is column-specific, does not block
      `close_poll`'s `closed_at` update, and rejects direct option deletes after
      the first vote while allowing parent-poll cascade.
- [ ] Poll concurrency is tested with two sessions.
- [ ] Policies are tested with real JWT roles.
- [ ] The `private` schema is not exposed by PostgREST.
- [ ] No secret, real personal data or production URL is present.
- [ ] A backup or restore point exists for destructive changes.
- [ ] The rollback and recovery steps are written down.
- [ ] The seed remains local-only.
- [ ] Migration 0001 placeholders (§2.2.1) are supplied and the §2.2.8 inspection
      passed; 0001 is not described as executable until then.
- [ ] `private.set_updated_at()` and `private.handle_new_user()` match §2.2.6 and
      §2.2.7, including owner, empty `search_path` and revoked client execute.
- [ ] **Approved Strategy C:** `pg_catalog.lower` + `(pg_catalog.lower(...))` + `pg_catalog.lower(...)=pg_catalog.lower(input)` + `pg_index` + collation tested with empty `search_path`; **no `citext`, `<CITEXT_SCHEMA>`, `OPERATOR(schema.=)`, `citext_ops`.**
- [ ] `private.can_join_community` is the only self-join validation path and
      returns no metadata/UUID; it is independent of `private.can_view_community_details`.
- [ ] `join_community(p_slug)` is RPC-only, `SECURITY DEFINER`, `search_path=''`,
      authenticated; resolves UUID internally; no UUID in discovery/errors; no
      client `INSERT` on `community_members`; reactivates `left`, not `banned`;
      community-row lock + order; concurrent-join safe; uniform
      `community_not_available`; last-admin + audit.
- [ ] `complete_onboarding` sets `onboarding_completed_at` atomically; a
      successfully onboarded user can create their first post and comment.
- [ ] `posts_feed` has an explicit authenticated `SELECT` grant in 0016, no anon
      grant, `security_invoker = true`, and no ownership field.
- [ ] Challenge writes lock the row, re-check `clock_timestamp()` after the lock,
      reject operations after `ends_at`, and preserve participation history.
- [ ] `private.can_view_profile` and uniform errors are used by all RPCs that
      accept user-supplied ids; cross-user tests exist.
- [ ] `reports(resolved_at)` and `challenges(deleted_at)` retention indexes
      exist; necessary indexes preserved; no unapproved purge deadline implied.
- [ ] No legal-hold table, column or RPC is introduced; retention jobs defer to
      the approved external legal-hold procedure; **no irreversible purge until
      approved retention and external legal-hold procedures exist**; all
      retention durations remain provisional and are not finalised without
      legal review; no retention period is invented.

## 10. Validation status for this plan

**Local infrastructure verified (separate from this documentation task):** a
**local Supabase stack has been started and verified** — Supabase CLI **3.5.0**,
**native runtime** (`supabase start --runtime native`; `experimental.stack =
true`), `supabase/config.jsonc`, local **PostgreSQL 17.12** healthy
(`db.major_version = 17`), local **REST HTTP 200**, local **Auth health HTTP
200**, **no remote Supabase project linked**, **no production deployment**. This
verifies **infrastructure only**; it does **not** verify any LOOPLY schema.

**Read-only local preflight completed (documentation evidence only):** current
user/database, roles/memberships, schema ownership/ACLs, `auth.users` RLS/owners,
target object counts, publications, extensions, collation/functional indexes,
`search_path`, global `pg_default_acl` (zero rows), `postgres|public` defaults,
and hard-wired defaults were inspected without changing the database. No SQL
file was created and no schema object was changed.

**Recorded — foundation migration status (evidence-limited):**

- `supabase/migrations/20261210000000_looply_foundation.sql` exists (foundation scope only; unchanged).
- `supabase/migrations/20261210000100_public_schema_usage_correction.sql` exists (approved corrective public-schema USAGE/CREATE policy). On local `looply-mig0001-test` only, it is recorded as applied; any non-local application requires separate explicit authorization.
- **Historical audit (2026-12-10, local Supabase stack `7d26ccd7...`, DB `postgres`, PG 17.12, not linked; separate inspected local database/state from `looply-mig0001-test`; identity beyond those recorded details not established):** a read-only audit found `private` schema absent, `private.set_updated_at()` absent, expected postgres default-privilege restrictions absent, and `supabase_migrations.schema_migrations` not observed. No matching migration execution evidence was found in inspected stack logs for that inspected state. This is retained as historical context only and does not describe the verified `looply-mig0001-test` baseline above.
- The inspected database is under the expected local stack directory, but the same database instance as any earlier reported application cannot be demonstrated.
- **Result (updated by local `looply-mig0001-test` read-only verification):** migrations `20261210000000`, `20261210000100`, and `20261211000000` are recorded in `supabase_migrations.schema_migrations` as applied on that disposable local stack only. Effective public/private schema permissions match the approved matrix. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. This does not prove the state of remote/staging/production databases.
- The read-only §2.2.8 local preflight was completed earlier and local owner/creator/filename/private-USAGE decisions were recorded (documentation record; not post-apply proof).
- No hosted or production Supabase project was linked, accessed, or migrated by this recorded work.

**Not performed:**

- No application RLS policies, application grants, application RPCs, application triggers, or application-level migrations beyond `20261210000000`, `20261210000100`, and `20261211000000` have been applied or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger.
- No project seeds or runtime application/application-RLS tests have been
  completed. **`db.seed.enabled = false`** in `supabase/config.jsonc`; no seed
  load or `supabase/seed.sql` execution is recorded by this repo evidence.
- No `supabase db reset` was run as part of this recorded work.
- No pgTAP test was written or run; no runtime RLS testing was completed.
- No post-apply production-target migration inspection was run. Any local
  post-apply checks were limited to disposable local foundation verification and
  are not production proof.
- No backup was taken and no restore was tested by this recorded work.
- No production Supabase project was created and no billing was enabled.
- Production ownership, creator role, role/ACL, CREATE/USAGE, and related
  preconditions remain unresolved or unverified; Migration 0001 is not
  production-executable or authorized.
- No poll vote/edit/close concurrency test was run.
- No PostgREST exposure check against applied LOOPLY application schema was run.
- No empty-`search_path` `pg_catalog.lower`/functional-index test, community-join test, onboarding first
  post/comment test, feed-grant test or cross-user IDOR test was run.

**Unresolved production blockers (not resolved here; see §2.2, §7, §8):**
production migration-0001 placeholders unsupplied; global and
`postgres|public` revokes/`PUBLIC EXECUTE`/`pg_default_acl` not applied; production
object-owner/role membership not verified; concurrency (incl. community self-leave ABBA, `community_member_guard`
caller-identification, H1 anonymous/visibility race, `post_ownership_validate`
vs cascade) not two-session-tested; `SECURITY DEFINER` inventory not verified;
**platform-moderator MFA before grant** (operational); **rate limiting/bot
protection**; **retention/purge + legal holds**; **account-deletion worker**;
**`scheduled_for` source/duration (currently `NULL`; auto-scheduling blocked)**;
**age assurance / retention / `reports.details` PII / privacy policy legal
review**; backups/restore. **No production migration is authorized yet.**

The verified local baseline for `looply-mig0001-test` is established as documented above. Before any future migration is applied, a fresh read-only target verification is still required for the specific target. This does not imply permission to apply the next migration. Future work is to design/review the next application migration set and the local RLS test suite for a local/disposable Supabase stack only.

**Architecture decisions are frozen at the planning level where specified. Local Supabase infrastructure exists (native-runtime stack, Supabase CLI 3.5.0, PostgreSQL 17.12, `supabase/config.jsonc`, no remote project) and is verified for disposable local use only. On disposable local stack `looply-mig0001-test` only, migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded as applied and the approved public/private schema permission matrix was verified by read-only inspection (`transaction_read_only = on`). Migration history and local inspection do not prove remote, staging, or production state. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.**

**Public-schema USAGE correction:** Migration 0001 remains unchanged and does not revoke existing public-schema `USAGE` from `PUBLIC`/`anon`/`service_role` (it grants `USAGE` to `authenticated` only). Corrective migration `supabase/migrations/20261210000100_public_schema_usage_correction.sql` enforces the approved policy (`PUBLIC`/`anon` USAGE revoked; `authenticated`/`service_role` USAGE granted; `PUBLIC`/`anon`/`authenticated`/`service_role` CREATE revoked; `private` unchanged). On disposable local stack `looply-mig0001-test` only, both migrations are recorded as applied and the approved matrix was verified by read-only inspection (`transaction_read_only = on`). Migration history records applied migrations but does not prove remote/staging/production state; any non-local application requires separate explicit authorization.
