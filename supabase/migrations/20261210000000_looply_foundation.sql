-- LOOPLY Migration 0001: foundation / extensions_and_private_schema
-- Status: Migration 0001 is recorded as applied in the migration history of local
-- stack `looply-mig0001-test` (endpoint 127.0.0.1:29573). Migration-list output confirms
-- migration history (including 20261210000000, 20261210000100, 20261211000000), not
-- complete independent verification of every foundation object or runtime behavior.
-- No remote, hosted, staging, or production application is confirmed or authorized.
-- This does not mean application tables, RLS policies, application RPCs, or
-- application-level migrations have been implemented.
-- Selected filename: 20261210000000_looply_foundation.sql (recorded in docs/architecture/migration-plan.md).
--
-- Scope (Migration 0001 only):
--   - Create private schema
--   - Revoke schema CREATE/USAGE and existing object privileges as specified
--   - Apply both global and postgres|public default-privilege revokes
--   - Create private.set_updated_at() (no triggers attached here)
--
-- Explicit non-scope:
--   - No tables, no RLS policies, no public RPCs, no grants to runtime roles
--   - No private USAGE grant to authenticated/anon/PUBLIC/service_role
--   - No citext extension (Strategy C: text + lowercase ASCII checks + pg_catalog.lower())
--   - No Supabase-managed role/schema/default-privilege changes
--   - No ownership transfer, no SET ROLE
--
-- Local preflight (recorded, not production proof):
--   - Local migration owner/creator role: postgres (NOT superuser; has required local privileges)
--   - Production owner/creator/ACL/schema preconditions remain UNVERIFIED.
--   - service_role schema CREATE/USAGE on public/private was not established by local preflight;
--     this migration revokes it defensively and verification must confirm absence.
--
-- Preconditions (operator must verify before applying on any environment):
--   - Run as the approved migration owner role (local: postgres).
--   - public schema must be empty OR contain only approved LOOPLY-owned objects before
--     schema-wide existing-object revokes on public are applied; otherwise scope revokes to
--     confirmed LOOPLY-owned objects only. Local preflight observed no LOOPLY tables in public;
--     that is NOT a production guarantee.
--   - private must NOT exist before 0001. If it exists, stop for manual inspection of ownership,
--     contents, and ACLs. This draft includes a fail-fast guard before schema creation.
--   - Do not apply if target role/ownership/ACL assumptions differ without review.

-- 1) Precondition (fail-fast): private schema must not already exist.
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

-- 2) Create private schema (not exposed; no client CREATE/USAGE granted).
create schema if not exists private;

-- 3) Revoke existing schema/object privileges (schemas exist; ON ALL in an empty schema is a no-op).
--    Precondition applies to public schema-wide revokes (see header).
revoke all on all tables in schema public from PUBLIC, anon, authenticated, service_role;
revoke all on all sequences in schema public from PUBLIC, anon, authenticated, service_role;
revoke all on all functions in schema public from PUBLIC, anon, authenticated, service_role;

revoke all on all tables in schema private from PUBLIC, anon, authenticated, service_role;
revoke all on all sequences in schema private from PUBLIC, anon, authenticated, service_role;
revoke all on all functions in schema private from PUBLIC, anon, authenticated, service_role;

revoke create on schema public from PUBLIC, anon, authenticated, service_role;
revoke create on schema private from PUBLIC, anon, authenticated, service_role;

-- No private USAGE is granted in Migration 0001.
revoke usage on schema private from PUBLIC, anon, authenticated, service_role;

-- 4) Grant required public schema USAGE to authenticated only (no CREATE).
--    No public-schema USAGE grant to anon or service_role by this correction.
--    No private-schema USAGE grant in 0001.
grant usage on schema public to authenticated;

-- 5) Global default-privilege revokes for local LOOPLY creator role (postgres only).
--    Separate statements per object type; do not combine object types.
alter default privileges for role postgres
  revoke all on tables from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres
  revoke all on sequences from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres
  revoke all on functions from PUBLIC, anon, authenticated, service_role;

-- 5b) Per-schema (public) default-privilege revokes for local LOOPLY creator role (postgres only).
--     Required because PG17 per-schema defaults are additive to global/hard-wired defaults.
alter default privileges for role postgres in schema public
  revoke all on tables from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke all on sequences from PUBLIC, anon, authenticated, service_role;
alter default privileges for role postgres in schema public
  revoke all on functions from PUBLIC, anon, authenticated, service_role;

-- 6) Create private functions only after default protections are in place.
--    private.set_updated_at(): BEFORE UPDATE trigger helper for tables with updated_at.
--    No trigger attachments are created in Migration 0001.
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

-- Explicit per-signature revoke (covers hard-wired PUBLIC EXECUTE and any default ACL).
revoke all on function private.set_updated_at() from PUBLIC, anon, authenticated, service_role;
