# LOOPLY Technical Architecture

## 1. Mobile application
- Expo
- React Native
- TypeScript
- Expo Router
- Feature-based project organization

## 2. Backend
Supabase:
- Authentication
- PostgreSQL database
- Row Level Security
- No Realtime in the MVP: notifications are delivered by polling; no
  Realtime channel or publication is enabled
- Edge Functions for trusted server operations; API-layer rate limiting and bot
  protection are required before launch, with no thresholds hard-coded here

## 3. Initial database domains
- profiles
- posts
- comments
- reactions
- polls
- poll_options
- poll_votes
- communities
- community_members
- challenges
- challenge_participations
- follows
- notifications
- reports
- blocks
- moderation_actions

The authoritative schema is in `database-design.md`. Daily Drops (removed from
core MVP and deferred), media storage, Realtime, public directories and other
deferred features are not in this domain list. Exact schema and relationships
must be reviewed before migrations are created.

**Trust model (Round 8 Decision C).** Four levels: untrusted Android client;
authenticated app user (`auth.uid()`, verified JWT); trusted server-side
`service_role` (server-only, `BYPASSRLS`; **`BYPASSRLS`≠table `GRANT`**;
`PUBLIC` `EXECUTE` revoked; inspect grants); trusted migration/object owner /
database admin (`<MIGRATION_OWNER_ROLE>`,...; `SECURITY DEFINER` owner; can
`set_config`,`ALTER`,`DROP`,`GRANT`,**`DISABLE TRIGGER`**,`BYPASSRLS`,`FORCE
ROW LEVEL SECURITY`; trusted; not defended against; **not claiming PostgreSQL
prevents trusted owner**; not a client; no `SET ROLE`). Client-facing vs
trusted-infra; not assuming Supabase defaults; inspect `pg_default_acl`,
`pg_proc.proowner`,`pg_auth_members`,`has_*_privilege`. **Decision A onboarding
+ Decision B no `repair_retained_left_role` + Decision C frozen at planning
level; local Supabase infrastructure verified (native, PostgreSQL 17.12, no
remote; `supabase/config.jsonc`). On disposable local stack `looply-mig0001-test` only, migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded in `supabase_migrations.schema_migrations` and a read-only inspection (`transaction_read_only = on`) confirmed the approved public/private schema permission matrix (not remote/staging/production verification; migration history does not prove other environments). Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Migration history and local inspection do not prove remote, staging, or production state. NO production migration authorized; NO runtime application/RLS behavior tests have been performed.**

## 4. Security architecture
- Enable RLS on every exposed user-related table.
- Enforce ownership and authorization in database policies.
- Public community discovery exposes only community name and slug. There is no
  table-level `SELECT` grant on `communities` if it would expose private columns;
  only explicit column-level grants (`name`, `slug`) are applied. `communities.id`
  not granted for discovery; `community_members.community_id` readable only to
  authorized member/moderator under `community_members` RLS, not discovery;
  `join_community(p_slug)` resolves UUID internally; RPCs accepting community
  UUID separately enforce authorization. Detailed
  description, avatar, cover, rules and member count are restricted to members
  and authorized moderators through the separate `can_view_community_details`
  helper, which is independent of join validation (`can_join_community`) so
  eligible non-members can join without accessing private metadata. Details go
  through an authorized RPC.
- Anonymous publishing is restricted to public communities (not allowed in
  members-only communities) and requires an authenticated, onboarded, active
  account; no anonymous comments, memberships or challenge entries exist.
- Never ship service-role keys in the application.
- Validate inputs on trusted server boundaries.
- Restrict privileged moderation operations; platform moderator roles require
  MFA before being granted; community roles never grant platform moderator
  privileges; no permanent creator privileges persist after losing the required
  role; community admins manage role transfers; the last administrator cannot
  be deleted or removed without a safe transfer or archival procedure.
- Retention periods are provisional until legal review; no retention period is
  invented; no irreversible purge until approved retention and external
  legal-hold procedures exist; no database legal-hold mechanism is defined.
- Use database migrations for schema changes.

## 5. Application architecture
- Screens and navigation
- Reusable UI components
- Feature modules
- Data access layer
- Authentication/session layer
- Shared validation and types
- Centralized error handling

## 6. Engineering requirements
- TypeScript strict mode
- Reproducible dependency installation
- Automated tests
- Git commits for verified milestones
- Environment variable documentation
- No hardcoded credentials

**Architecture decisions are frozen at the planning level where specified. Local Supabase infrastructure exists (native-runtime stack, Supabase CLI 3.5.0, PostgreSQL 17.12, `supabase/config.jsonc`, no remote project). On disposable local stack `looply-mig0001-test` only, migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded as applied and the approved public/private schema permission matrix was verified by read-only inspection (`transaction_read_only = on`). Migration history and local inspection do not prove remote, staging, or production state. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.**
