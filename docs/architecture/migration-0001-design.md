# LOOPLY Migration 0001 — Engineering Design (DOCUMENTATION ONLY)

**Status: design/planning authority for Migration 0001 (foundation-only). This document did not execute migrations.** `supabase/migrations/20261210000000_looply_foundation.sql` and `supabase/migrations/20261210000100_public_schema_usage_correction.sql` exist.

**Verified local evidence (disposable local stack `looply-mig0001-test` only; read-only inspection, `transaction_read_only = on`; not remote/staging/production):** `supabase_migrations.schema_migrations` records `20261210000000` (`looply_foundation`), `20261210000100` (`public_schema_usage_correction`), and `20261211000000` (`looply_identity_tables`) as applied. Effective schema permissions verified: public USAGE/CREATE = anon `false/false`, authenticated `true/false`, service_role `true/false`, postgres `true/true`; private USAGE/CREATE = anon/authenticated/service_role `false/false`, postgres `true/true`. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Migration history and local inspection do not prove remote, staging, or production state. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.

This single file documents a recommended, implementation-ready plan for **migration 0001**. Where a fact cannot be verified from the nine project docs + the completed **Database Architecture & Security Audit** + **Local PostgreSQL Preflight Audit**, it is marked **UNKNOWN** or **BLOCKED**. No unresolved concurrency / trusted-infrastructure risk is silently closed.

**Migration-numbering correction (H1; see §1.1).** `docs/architecture/migration-plan.md` §2 + §2.0.1 is the authoritative ordering. **Migration `0001` remains FOUNDATION-ONLY (`extensions_and_private_schema`: `private` schema + default-privilege revocation + `private.set_updated_at()`; **no `citext` required**); NOT renumbered; NOT a consolidated `0001`.** This document is **design material**, not executable SQL; it does **not** authorize a consolidated 0001. **Selected 0001 filename:** `20261210000000_looply_foundation.sql` (exists at `supabase/migrations/20261210000000_looply_foundation.sql`; foundation-only; no production execution authorized).

---

## 0. Verified environment (from Preflight Audit; no secrets)

- Supabase **CLI 3.5.0**; **native runtime**; **PostgreSQL 17.12** (`server_version_num=170012`, `aarch64`, 64-bit); `db.major_version=17`; **local healthy**; **`default_transaction_read_only=on`** used for inspection; **no remote project linked**; `db.seed.enabled=false`; no project seed; `db.migrations.enabled=true`, `db.migrations.schema_paths=[]`. **Current verified local state (`looply-mig0001-test` only):** `supabase_migrations.schema_migrations` records `20261210000000` (`looply_foundation`), `20261210000100` (`public_schema_usage_correction`), and `20261211000000` (`looply_identity_tables`) as applied and the approved public/private schema permission matrix was verified by read-only inspection. **Historical audit (2026-12-10, separate inspected local database/state; identity not established):** no `supabase_migrations` schema / migration-history evidence was observed in that inspected database state; that observation is historical and does not describe `looply-mig0001-test`.
- `supabase/config.jsonc`: `api.schemas=["public"]`; `api.extra_search_path=["public"]`; **`<EXPOSED_SCHEMAS>=["public"]` — a locally verified configuration value, NOT a permanent production guarantee; re-verify deployment configuration before implementation AND after migration; `private` must never be exposed through PostgREST**; no `private`; no `graphql_public` exposed (schemas `graphql`/`graphql_public` exist in DB but not exposed); `api.auto_expose_new_tables=false`; `realtime.enabled=false`; `storage.enabled=false`; `analytics.enabled=false`; `auth.enabled=true`; `auth.enable_signup=true`; `auth.enable_anonymous_sign_ins=false`; `experimental.stack=true`; `experimental.pgdelta.enabled=true`. No secrets in repo. (Config **not** modified.)
- **Current migration connection uses `postgres`.** local current_database/user `postgres`. **Verified read-only (PG17.12 local Supabase native; NOT Homebrew; NOT remote): `postgres.rolsuper = FALSE` (NOT a superuser).** `postgres` has **rolcreatedb=true, rolcreaterole=true, rolinherit=true, rolcanlogin=true, rolreplication=true, rolbypassrls=true**; `search_path="$user",public,extensions`. `has_schema_privilege('postgres','public','CREATE')=t`, `USAGE=t`; `auth` `USAGE=t` / `CREATE=f`; **`TRIGGER` on `auth.users`=t**; `auth.users` owner `supabase_auth_admin`; `pg_default_acl` `FOR ROLE postgres` exists. **`postgres` is NOT member of `supabase_admin`.** `postgres` `rolbypassrls` ≠ `GRANT`; **not assume `postgres` has every superuser capability; `REVOKE`/`GRANT` need ownership or grant-option (or superuser); verify `nspacl`/`relacl`/`proacl`, `pg_proc.proowner`, `pg_class.relowner`, `pg_auth_members`.**
- **`supabase_admin` IS `SUPERUSER=true` + `rolbypassrls=true`, but is Supabase-managed.** `supabase_admin` has `pg_default_acl`, `public`/`auth` `CREATE`, trigger-capable `auth.users`, member `supabase_auth_admin`. **NOT the LOOPLY migration owner or ordinary LOOPLY object creator; do NOT alter Supabase-managed defaults/schemas. Approved local 0001 owner/creator: `postgres`; production separate/unapproved.**
- **Local DB port (historical preflight observation):** **external local Supabase connection `127.0.0.1:29071`** (`supabase status`, `pg_isready`, connection) **vs internal `pg_settings.port = 5432`**; native stack exposes/proxies `29071`; unix socket `/private/tmp/supabase-501/…`; **not Homebrew; not production.**
- **Local facts only, not production guarantees.**
- **Historical preflight observation (not current `looply-mig0001-test` state): No LOOPLY objects:** `public` tables=0; no LOOPLY tables/functions/RLS; **`private` schema does not exist**; `auth.users` (owner `supabase_auth_admin`, RLS on) is Supabase-Auth-managed, not a `public` LOOPLY table.
- **Historical preflight observation (extension inventory; not a current-state claim): Installed extensions (5):** `pg_stat_statements` 1.11→`extensions`, `pgcrypto` 1.3→`extensions`, `plpgsql` 1.0→`pg_catalog`, `supabase_vault` 0.3.2→`vault`, `uuid-ossp` 1.1→`extensions`. **`citext` NOT required (Approved Strategy C; not installed).** `extensions` schema exists (owned `postgres`). **PG17 built-in `pg_catalog.gen_random_uuid()`** (EXECUTE for `anon`/`authenticated`); **`pg_catalog.lower(text)`.** `username`/`slug` **`text` + `(pg_catalog.lower(...))`.**
- **PG17 `pg_default_acl` facts (verified local preflight snapshot):** `global_default_acl_rows=0`; `postgres|public` tables grant `Dxtm` to `anon`/`authenticated`/`service_role`; sequences grant `w` to those roles; functions grant `postgres=X`; hard-wired function default is `{=X/postgres,postgres=X/postgres}`, so `PUBLIC EXECUTE` applies unless overridden; hard-wired table default is owner-only and sequence default is owner-only. **Both global and `postgres|public` per-schema revokes are required:** PG17 per-schema defaults are additive to global/hard-wired defaults, so global revokes alone are insufficient, and schema-specific revokes cannot cancel a global grant. `supabase_admin`/`supabase_auth_admin` defaults and schemas are Supabase-managed/out of scope; do not alter them. LOOPLY migrations should create application objects under intended migration owner `postgres`, with ownership and default privileges audited during future testing. (`api.auto_expose_new_tables=false` ≠ DB `pg_default_acl` revocation.) **On disposable local stack `looply-mig0001-test` only, migrations `20261210000000`, `20261210000100`, and `20261211000000` are recorded as applied and Migration 0002 created the 6 identity tables with RLS enabled; no application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. Local evidence is limited to `looply-mig0001-test` and does not establish remote/staging/production security or approval.**

---

## 1. Migration purpose and exact scope

**Purpose.** Establish the **foundation** of LOOPLY's schema safely *before* any table is created or any policy/RPC is applied, and capture the **complete 24-table MVP schema + security design** in one reviewable artifact. Migration **0001** must make deny-by-default true at creation time so no table is ever briefly exposed. **This document does not authorize or perform production migration.** On disposable local stack `looply-mig0001-test` only, migrations 0001 and 0001a are recorded as applied and the approved public/private schema permission matrix was verified by read-only inspection (`transaction_read_only = on`); migration history records applied migrations but does not prove remote/staging/production state. No LOOPLY application schema/RLS/app migrations/runtime app verification was performed. **(H1: migration `0001` remains foundation-only; `migration-plan.md` §2 ordering is authoritative; nothing renumbered; no consolidated `0001`.)**

**Exact scope.**
- **Create private infrastructure:** `private` schema; **no `citext`** (Approved Strategy C `pg_catalog.lower`; not installed; not needed); `private.set_updated_at()`; **no** `post_media`, no `supabase_migrations`, no `legal_hold`, no `daily_drops`, no Realtime publication, no `repair_retained_left_role`, no MFA-in-DB object, no rate-limit table, no retention table, no `service_role` shipping.
- **Revoke defaults** (§4) **then** create objects; **global and `postgres|public` per-schema `ALTER DEFAULT PRIVILEGES` revokes for every LOOPLY object-creator role**; local 0001 list is `postgres` only. Both scopes are required: per-schema defaults are additive to global/hard-wired defaults.
- **Capture all 24 MVP tables** (§9) + ordering; `auth.users` external; `post_media` **not** created; **RLS enabled at table creation**, policies added with explicit grants, `FORCE RLS` off with recorded justification. **(H1: capture-for-review, not consolidated-0001; mapped to existing slots.)**
- **`postgres` is the approved local 0001 owner/creator**; production ownership is separate/unapproved. No ordinary LOOPLY objects by `supabase_admin`/`supabase_auth_admin`; nothing client.

**Out of scope (not applied here / not invented):** no production remote; no seeds; no `db reset`; no Realtime/Storage/Analytics; no media; no app code; no legal-hold; no retention jobs; no `post_media`; no `legal_hold`; no `repair_retained_left_role`. **Application RLS policies, future application-level triggers, future application-level `SECURITY DEFINER` routines, and future application-level grants are DESIGNED here (§11–§13) for review**; their *application* order vs. reserved `migration-plan.md` slots (0011–0015) is reconciled in §1.1 and **not silently renumbered**. No application tables/policies/triggers/RPCs/grants from §9–§13 are applied by this design doc. Local `looply-mig0001-test` verification confirms the foundation/corrective migrations, Migration 0002 identity-table baseline (6 identity tables, RLS enabled), and the schema-permission matrix as documented in the verified local baseline above; no application RLS policies/grants/RPCs/triggers/seed data/runtime application/RLS tests are verified; no production approval.

### 1.1 Ordering reconciliation (H1; not silently changing existing plan) — CORRECTED

**Decision: PRESERVE `docs/architecture/migration-plan.md` numbering; NOT a consolidated `0001`.**

- `docs/architecture/migration-plan.md` **§2** + **§2.0.1** are authoritative: slot **`0001 extensions_and_private_schema`** = foundation only (**no `citext`** + `private` schema + **no `USAGE` on `private` in 0001** + revoke `CREATE` + `private.set_updated_at()` + record owner `postgres` + revoke existing ACLs + both global and `postgres|public` default-privilege revokes); **NOT tables.** Tables `0002`–`0009`, helpers `0011`, triggers `0012`, RPCs `0013`, RLS `0014`, grants `0015`, `posts_feed` `0016`, verification `0017`, `0001→0017`, **no new slots**, `post_ownership_validate` after `0011`. **Migration 0001 is not production-executable or authorized until production ownership, creator role, role/ACL, and CREATE preconditions are explicitly supplied and verified. The disposable local foundation apply does not satisfy production preconditions.**
- **This document does NOT renumber or rewrite `migration-plan.md`.** It is **design material**, not executable SQL. The required all-24-tables + RLS + `SECURITY DEFINER` + grants content in §9–§13 is **source material to map onto existing slots**, **not** a separate `0001`.
- **Explicitly NOT a consolidated `0001`:** this document **does not authorize** applying 0001-foundation + all tables + triggers + RPCs + RLS + grants as a single `0001` migration. Application order remains `migration-plan.md`.
- **Slot mapping (no invented slots; renumber nothing):** §9 `posts`/`post_authors`/`anonymous_post_owners`/`comments`/`reactions`→`0005`; `posts_feed`→`0016` (not created here); §12 `private` helpers→`0011`, triggers→`0012`, public RPCs→`0013`; §11 RLS→`0014`; §13 grants→`0015`; `post_ownership_validate`→`0012` after `0011` + ownership tables; §4→`0001` + recheck `0015`. Table→slot map in §9.
- **Contradictory headings/phase labels resolved:** former "consolidated migration-0001"/"Phase B in 0001" wording removed; `migration-0001-design.md` title `0001` = **this design doc**, **not** a migration file. **No renumber; no new slots; `post_media` future not created.**
- **`migration-plan.md` §2.1/§2.2.5 `private` revocation ordering corrected (C2) and default-ACL correction applied: global plus `postgres|public` per-schema revokes; see `migration-plan.md`.**
- **Decisions recorded:** local `<MIGRATION_OWNER_ROLE>`/sole creator = `postgres`; production ownership separate/unapproved; no ordinary LOOPLY objects by `supabase_admin`/`supabase_auth_admin`; no `private` `USAGE` grant in 0001 (revisit later); selected filename `20261210000000_looply_foundation.sql` exists (foundation-only; no production execution authorized); `<EXPOSED_SCHEMAS>` local `["public"]` verified (not a production guarantee); production placeholders remain. **UNKNOWN/BLOCKED preserved for production:** `<OBJECT_CREATOR_ROLE_*>` (production), `<AUTH_TRIGGER_PRIVILEGED_ROLE>` (production), concurrency, trusted-owner, `scheduled_for`, `community_member_guard`, `profile_private_dob_guard`, `<...>`. **No silent resolution.** Local `looply-mig0001-test` migration application/permission evidence is documented above; it is not production evidence.

**Cross-references:** `docs/architecture/database-design.md`, `docs/architecture/database-relationships.md`, `docs/security/rls-matrix.md`, `docs/architecture/migration-plan.md`, `docs/security/threat-model.md`, `docs/security/policy.md`, `docs/product-spec.md`, `docs/architecture/overview.md`, `docs/testing/strategy.md`, `supabase/config.jsonc`, completed audits.

---

## 2. Migration owner and object ownership strategy

- **`<MIGRATION_OWNER_ROLE>`** (`docs/architecture/migration-plan.md` §2.1/§2.2): role that runs migrations and **owns** all LOOPLY tables, sequences, functions, `SECURITY DEFINER` objects, schemas created in 0001; **`SECURITY DEFINER` owner**; `pg_proc.proowner`; `pg_class.relowner`. **Approved local 0001 owner: `postgres`; production separate/unapproved.** **Verified current local migration connection uses `postgres`; `postgres` `rolsuper=FALSE` (NOT superuser) + has `rolcreatedb/rolcreaterole/rolinherit/rolcanlogin/rolreplication/rolbypassrls=true` + `CREATE` on `public` + `TRIGGER` on `auth.users`; `postgres` `rolbypassrls`≠`GRANT`; NOT member `supabase_admin`; NOT assume every superuser capability; revoke/grant need ownership/grant-option or superuser + verify.** **Record actual values; do not assume production.**
- **`<OBJECT_CREATOR_ROLE_*>`**: locally the approved sole LOOPLY object creator is `postgres`; production must enumerate its own roles separately. No ordinary LOOPLY objects may be created by `supabase_admin` or `supabase_auth_admin`; do not alter their Supabase-managed defaults/schemas. Repeat existing-object revokes and both the global and `postgres|public` per-schema `ALTER DEFAULT PRIVILEGES` revokes for each confirmed LOOPLY creator role. **Verified Supabase-managed creators exist** (`supabase_admin`, `supabase_auth_admin`, `supabase_storage_admin`, `supabase_functions_admin`, `supabase_realtime_admin`, `dashboard_user`, `pg_database_owner`, `pgbouncer`, `supabase_etl_admin`, `supabase_replication_admin`, `supabase_privileged_role`, `pg_*`); **do not blindly alter them.** Verify `pg_default_acl` in both global and `public` scopes, `pg_proc.proowner`, `pg_class.relowner`, `pg_auth_members`, `has_*_privilege`; **disposable-function-per-owner test.** Runtime roles never own objects.
- **`<AUTH_TRIGGER_PRIVILEGED_ROLE>`**: role allowed to `CREATE TRIGGER` on `auth.users` for `handle_new_user`. **`auth.users` owner `supabase_auth_admin`; `TRIGGER`=t for `postgres`/`supabase_auth_admin`/`supabase_admin`; `anon/authenticated/service_role`=f.** **Local 0001: `postgres` has `TRIGGER`, so a separate role is not required locally; production remains separate/unapproved.** No `CREATE` on `auth` for runtime; no role-name assumption; nothing created.
- **Ownership transfer not needed** (objects created by owner). **No `SET ROLE`.** No runtime role (`anon`,`authenticated`,`service_role`) may be `<MIGRATION_OWNER_ROLE>` or hold schema `CREATE`. No `GRANT ... TO PUBLIC`.
- **`FORCE ROW LEVEL SECURITY` off** (recorded `rls-matrix.md` §1.2 / `database-design.md` §7.5): owner maintains tables, fires triggers, runs cleanup; safe **only if** no client role owns objects, has `CREATE`, or can `SET ROLE` to owner; `service_role` server-only; `FORCE RLS` **doesn't** stop owner `DISABLE TRIGGER`/`DROP`/`GRANT`/`BYPASSRLS`/`set_config`. **Re-confirm in grant review.** No client `TRUNCATE/REFERENCES/TRIGGER/MAINTAIN/BYPASSRLS`.

---

## 3. Verified roles and privileges required (PG17; no secrets)

| Role | Verified attributes | Required for 0001 |
|---|---|---|
| `<MIGRATION_OWNER_ROLE>` (`postgres` approved local 0001 value) | local `postgres`: **rolsuper=FALSE**; rolcreatedb=t; rolcreaterole=t; rolcanlogin=t; rolinherit=t; rolreplication=t; rolbypassrls=t; `CREATE`+`USAGE public`; `USAGE auth`; `TRIGGER auth.users`; `FOR ROLE` in `pg_default_acl`; not member `supabase_admin`. (`supabase_admin` is separate `rolsuper=t` Supabase-managed.) | Owns LOOPLY objects; applies revokes + both global and `postgres|public` `ALTER DEFAULT PRIVILEGES` **only where verified ownership/grant-option/superuser permits; not assume can revoke every existing ACL merely because can create; verify `nspacl`/`relacl`/`proacl`,`pg_proc.proowner`,`pg_class.relowner`,`pg_auth_members`; local binding `postgres`; production separate/unapproved**; creates schema/functions/triggers; `EXECUTE` own `SECURITY DEFINER`; `CREATE TRIGGER`. No client. |
| `anon` | no superuser/createdb/createrole/login/bypassrls; `statement_timeout=3s`; member via `authenticator`. | **No table, sequence, function, schema `CREATE`/`USAGE private`, `EXECUTE`. No `SET ROLE`.** Publishable key no table access. Anonymous **posts** ≠ anonymous **auth**. |
| `authenticated` | no superuser/.../bypassrls; `statement_timeout=8s`; `auth.uid()`. | RLS + **column-level** grants; `USAGE public`; **no `USAGE private` granted in 0001** (deferred to a later reviewed decision; not granted or runtime-verified in 0001); `EXECUTE` **only approved RPCs + named `private` helpers after later review**; **no direct write** on `profile_private`, `user_roles`, `moderation_actions`, `post_authors`, `anonymous_post_owners`, `poll*`, `challenge*`, `notifications`, `community_members`, `account_states`, `account_deletion_requests`, `profiles` insert/delete; no `CREATE`; no `private` `USAGE` to `anon`/`PUBLIC`/`service_role`. |
| `service_role` | no superuser/createdb/createrole/login; **BYPASSRLS=t**. | **server-only; secret key; never client; no schema `CREATE` on `public`/`private`; no `private` `USAGE` in 0001; `PUBLIC` `EXECUTE` revoked; explicit grants; `BYPASSRLS`≠`GRANT`; no `SET ROLE`.** Triggers still fire; `community_member_guard`/`moderation_actions_immutable`/`profile_private_dob_guard`/`post_ownership_validate` still apply; service-role writes can bypass RPC/audit; trusted; cannot prove. |
| `authenticator` | login; rolinherit=f; `supautils`/`safeupdate`; member `anon`/`authenticated`/`service_role`. | PostgREST role; `USAGE public`; `SET ROLE`. Not a table-owner. |
| `supabase_auth_admin` | no superuser/bypassrls; createrole; owns `auth`. | Supabase-managed `auth.users`; `<AUTH_TRIGGER_PRIVILEGED_ROLE>` alt; not granted client. |
| `supabase_admin` | **rolsuper=t; rolbypassrls=t**; rolcreatedb=t; rolcreaterole=t; rolcanlogin=t; rolinherit=t. | **Supabase-managed `SUPERUSER`; NOT the LOOPLY `<MIGRATION_OWNER_ROLE>` or ordinary LOOPLY object creator; do NOT alter Supabase-managed defaults/schemas;** `pg_default_acl` exists; **not** a client; account for in verification. |
| `pg_database_owner` | pseudo; owns `public`. | schema ownership; no client. |
| `PUBLIC` | **pseudo-role** (all roles; **not an ordinary `pg_roles` name**). | **revoke all; no `EXECUTE`, no `CREATE`, no table grants.** `has_*_privilege('PUBLIC',...)` **errors `role "PUBLIC" does not exist`** (verified); **inspect `PUBLIC` via `aclexplode(nspacl/relacl/proacl/defaclacl)`**; **NULL `proacl` ⇒ default `PUBLIC EXECUTE` on functions**; test real roles `anon`/`authenticated`. |

**No `service_role`/secret/publishable-key shipping; no `auth.uid()` spoofing; actor always `auth.uid()`; no actor param; no `SET ROLE`.**

---

## 4. Existing default privilege risks + revocation strategy (design; NOT applied)

**Risk (verified `pg_default_acl`, PG17):** `D`=TRUNCATE, `x`=REFERENCES, `t`=TRIGGER, `m`=MAINTAIN, `a/r/w/d`=INSERT/SELECT/UPDATE/DELETE, `X`=EXECUTE, `U`=USAGE, `S`... seq, `C`=CREATE. **`global_default_acl_rows=0`; `postgres|public` tables grant `Dxtm` to `anon`/`authenticated`/`service_role`; sequences grant `w`; functions grant `postgres=X`; hard-wired function default is `{=X/postgres,postgres=X/postgres}`.** `public` PUBLIC `USAGE`. Built-in `PUBLIC` `EXECUTE` on functions. **Global revokes alone are insufficient because per-schema defaults are additive; both global and `postgres|public` revokes are required.** `api.auto_expose_new_tables=false` doesn't replace DB revoke.

**Strategy (0001, trusted owner; forward-only) — CORRECTED ordering (C2; no revoke on a non-existent schema).** As `postgres` (**approved local 0001 owner/creator; production separate/unapproved**):

1. **Inspect** `pg_default_acl`, `pg_proc.proowner`, `pg_class.relowner`, `pg_auth_members`, `pg_has_role`, `has_*_privilege`, `nspacl`, `relacl`, `proacl`, `defaclacl`.
2. **Precondition (fail-fast): `private` must not exist before 0001.** If `schema private` already exists, stop for manual inspection of ownership, contents, and ACLs; do not adopt, alter, or drop it.
3. **Create `private` schema:** `CREATE SCHEMA IF NOT EXISTS private;` (after the precondition guard). Creating `private` is **not** exposing it; `<EXPOSED_SCHEMAS>=["public"]`, `api.schemas=["public"]`, **no `api.schemas` `private`, `anon`/`PUBLIC`/`service_role` no `USAGE`, no client `CREATE`.** (Local preflight recorded `private` absent.)
4. **Revoke inappropriate existing schema/object privileges where applicable** (schema now exists; `ON ALL …` on empty schema is a no-op, not an error): `REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC, anon, authenticated, service_role`; `REVOKE ALL ON ALL SEQUENCES IN SCHEMA public ...`; `REVOKE ALL ON ALL FUNCTIONS IN SCHEMA public ...`; `REVOKE ALL ON ALL TABLES IN SCHEMA private ...`; `REVOKE ALL ON ALL SEQUENCES IN SCHEMA private ...`; `REVOKE ALL ON ALL FUNCTIONS IN SCHEMA private ...`; `REVOKE CREATE ON SCHEMA public FROM PUBLIC, anon, authenticated, service_role`; `REVOKE CREATE ON SCHEMA private FROM PUBLIC, anon, authenticated, service_role`; `REVOKE USAGE ON SCHEMA private FROM PUBLIC, anon, authenticated, service_role`. (Owner retains. `PUBLIC` is a pseudo-role.) **Precondition:** the schema-wide existing-object revokes on `public` require `public` to be empty or to contain only approved LOOPLY objects; otherwise scope them to confirmed LOOPLY-owned objects. The local preflight recorded no LOOPLY tables in `public`, which is not a production guarantee. **The local preflight did not establish a production `service_role` schema `CREATE` grant; 0001 revokes it and the post-migration checks verify both schemas. No `private` `USAGE` is granted in 0001.**
5. **Grant required public schema USAGE to `authenticated` only (Migration 0001 as-written; unchanged):** `GRANT USAGE ON SCHEMA public TO authenticated;` (no `CREATE`; no grant to `anon` or `service_role`; no `USAGE` on `private`). **Corrective migration (`supabase/migrations/20261210000100_public_schema_usage_correction.sql`)** revokes public USAGE from `PUBLIC` and `anon`, grants public USAGE to `service_role`, and revokes public CREATE from `PUBLIC`/`anon`/`authenticated`/`service_role`. On local `looply-mig0001-test` only, it is recorded as applied and the resulting matrix was verified by read-only inspection (`transaction_read_only = on`).
6. **Apply both global and `postgres|public` per-schema `ALTER DEFAULT PRIVILEGES`** for every confirmed LOOPLY object-creator role; local 0001 list is `postgres` only. Global: `ALTER DEFAULT PRIVILEGES FOR ROLE postgres REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated, service_role`; repeat for sequences and functions. Public per-schema: `ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ...` with the same object types and roles. **Both scopes are required:** PG17 per-schema defaults are additive to global/hard-wired defaults, so a global revoke alone does not remove the verified `postgres|public` grants; a per-schema revoke alone cannot cancel a global grant. **Only LOOPLY creator roles; do NOT alter `supabase_admin`/`supabase_auth_admin` or other Supabase-managed defaults.** **Revoke default `PUBLIC`, `anon`, `authenticated` and `service_role` privileges; no `PUBLIC EXECUTE`, no `TRUNCATE`, no `REFERENCES`, no `TRIGGER`, no `MAINTAIN`.**
7. **Create `private` functions + tables only after default protections (steps 2–6).** `private.*` + `public.*`. `set_updated_at`, etc.
6. **On every created function signature, explicitly revoke** `REVOKE ALL ON FUNCTION <schema.sig> FROM PUBLIC, anon, authenticated, service_role` (cover built-in `PUBLIC EXECUTE` + any local `pg_default_acl`), then apply **narrowly justified** grants. **`PUBLIC EXECUTE` must not remain; `aclexplode(proacl)`.** No dynamic SQL, no `SET ROLE`.
7. **`private` schema `USAGE` decided for 0001: no grant.** Do not run `GRANT USAGE ON private TO authenticated`, `anon`, `PUBLIC` or `service_role` in 0001. A later reviewed migration, after the 0011 helper inventory and security review and before any 0014 policy that calls a private helper, may grant `USAGE ON SCHEMA private TO authenticated` only if required, and may then grant `EXECUTE` only on individually reviewed helper signatures. Never `CREATE` on `private`; `private` remains unexposed through PostgREST; per-function `EXECUTE` remains revoked except named later approvals.
8. **No client `TRUNCATE`/`REFERENCES`/`TRIGGER`/`MAINTAIN`; no client `BYPASSRLS`; no client `CREATE`; no `SET ROLE`; no `PUBLIC`.** `service_role` explicit only; `service_role` `BYPASSRLS`≠`GRANT`. No `GRANT EXECUTE TO PUBLIC`/`anon`. No table-level `SELECT` on `communities`.
9. **Re-verify before exposure (0015):** both global and `postgres|public` `pg_default_acl` entries, `has_*`, `aclexplode`, `pg_proc.proowner`, `pg_auth_members`, `pg_class.relowner`, `PUBLIC`, `anon`, `authenticated`, `service_role`, `<EXPOSED_SCHEMAS>=["public"]`, `private` not exposed. `api.auto_expose_new_tables=false` ≠ revoke.

**The C2 ordering and missing per-schema default-ACL scope in `migration-plan.md` §2.1/§2.2.5 are corrected there and here (global plus `IN SCHEMA public`, both required).** **Do not blindly alter Supabase-managed role defaults** (`supabase_admin`,`supabase_auth_admin`,`supabase_storage_admin`,`supabase_realtime_admin`,`pg_*`,`pgbouncer`,`dashboard_user`,`pg_database_owner`,...); only LOOPLY creator roles. Supabase-managed schemas untouched. **Local 0001 creator list: `postgres` only; production list separate/unapproved.**

**Do not blindly alter Supabase-managed role defaults** (`supabase_admin`, `supabase_auth_admin`, `supabase_storage_admin`, `supabase_realtime_admin`, `pg_*`, `pgbouncer`, `dashboard_user`, etc.); only LOOPLY creator roles. Supabase-managed schemas untouched.

---

## 5. Public + private schema creation + access boundaries

- **`public`**: exists; LOOPLY tables here; RLS enabled; `PUBLIC` `USAGE`, no `PUBLIC CREATE`; no client `CREATE`; no table-level `SELECT` on `communities`; `public.posts_feed` (`security_invoker=true`, `GRANT SELECT TO authenticated`, no `anon`, no ownership field; not part of 0001-tables; future slot) **not** in 0001-table set. `<EXPOSED_SCHEMAS>=["public"]`. `api.schemas=["public"]`.
- **`private`**: **create `private`; NOT in `<EXPOSED_SCHEMAS>`; no `api.schemas`; PostgREST can't reach; no client `USAGE` or `CREATE` in 0001.** The approved decision is to grant no `USAGE` to `authenticated` in 0001; a later reviewed migration, after the 0011 helper inventory and security review and before any 0014 policy that calls a private helper, may grant `USAGE` only if required and `EXECUTE` only on individually reviewed signatures. **Revoke function execute from `PUBLIC`/`anon`/`authenticated`/`service_role`; grant `EXECUTE` only on named RLS helpers after later review; no `pg_temp`.** `private.set_updated_at()`, `private.handle_new_user()`, `is_*`, `can_*`, `owns_*`, `record_anonymous_post_owner`, `post_ownership_validate`, `lock_poll_for_update`, `community_*`, `moderation_*`... per `migration-plan.md` §2.2/0011 + `database-design.md` §7.1.
- **`auth`**: not altered; `auth.users` external; `auth.uid()`; `handle_new_user` trigger on `auth.users`; no client `CREATE`. **`extensions`**: not modified; no `citext`. **`storage`/`realtime`/`analytics`/`vault`/`supabase_functions`/`graphql*`/`pgbouncer`/`pg_catalog`**: untouched; not exposed.

---

## 6. Extension strategy — **Approved Strategy C: extension-free `pg_catalog.lower`** (no `citext`)

**No `citext` extension is required.** Approved product-owner decision: `profiles.username` + `communities.slug` use **`text`, NOT `citext`.** No `<CITEXT_SCHEMA>`, no `CREATE EXTENSION citext`, no `citext_ops`, no `OPERATOR(schema.=)`, no extension schema/ownership prerequisite, no extension install. **Not installing.** `pg_catalog.lower(text)` is a PostgreSQL built-in.

**Installed today:** `plpgsql`, `pgcrypto`, `uuid-ossp`, `pg_stat_statements`, `supabase_vault`; `citext` **not installed and not needed.** `extensions` schema exists; untouched. PG17 `pg_catalog.gen_random_uuid()`.

**Mechanism (matches `database-design.md` §2.1.2/§11; `migration-plan.md` 0002/0004/§11; `database-relationships.md`):**
- `username` `text`, lowercase ASCII `^[a-z0-9_]{3,30}$`, `CHECK`, reserved; **`(pg_catalog.lower(username)) WHERE username IS NOT NULL` unique**; `slug` `text`, lowercase ASCII `^[a-z0-9][a-z0-9-]{2,49}$`, `CHECK`, reserved; **`(pg_catalog.lower(slug))` unique.**
- **Lookup match `pg_catalog.lower(column)=pg_catalog.lower(input)`; `SECURITY DEFINER` `SET search_path=''` `pg_catalog.lower`; `pg_catalog` implicit; `pg_temp` no; `auth.uid()` `auth`.**
- **App-side lowercase insufficient; DB unique concurrency-safe; uniform `username_taken`/`slug_taken`.**
- **`pg_catalog.lower(text)` uses database collation; NOT full Unicode case folding; NOT Unicode normalization; ASCII-only; no Unicode; no email change. `poll_options` `(poll_id,pg_catalog.lower(label))` unchanged.**
- `pg_index`,`pg_opclass`,`text_ops`,`COLLATION`,`datcollate` verify; no `citext_ops`. `<CITEXT_SCHEMA>` removed.

## 7. UUID generation strategy

- **Primary keys `uuid`, `DEFAULT pg_catalog.gen_random_uuid()`.** PostgreSQL **17 built-in** (PG13+); **no `uuid-ossp` required**; `pgcrypto` 1.3 also provides but core preferred; verified `gen_random_uuid()` `EXECUTE` for `anon`/`authenticated`, but only used as `DEFAULT` (not a client RPC); schema-qualify `pg_catalog.gen_random_uuid()`.
- **`auth.users.id` identity anchor; `profiles.id = auth.users.id` (`REFERENCES auth.users(id) ON DELETE CASCADE`, no client insert).** No username/placeholder identity.
- **No sequences** for PKs (uuid); no client `nextval`; revoke sequence defaults anyway.
- `account_deletion_requests.user_id`, `reports.target_id`, `moderation_actions.target_id`, `community_*_snapshot`, `anonymous...`, no-FK cases use `uuid`, validated by trigger/RPC; no generated FK assumption.

---

## 8. Auth users integration + profile creation

- **`private.handle_new_user()`**: `AFTER INSERT ON auth.users`, `FOR EACH ROW`, `SECURITY DEFINER`, `SET search_path=''`, owned by `<MIGRATION_OWNER_ROLE>`, **`EXECUTE` revoked `PUBLIC`/`anon`/`authenticated`/`service_role`**, trigger engine-driven (revoking execute doesn't disable trigger; owner `EXECUTE` at creation; `<AUTH_TRIGGER_PRIVILEGED_ROLE>` for `CREATE TRIGGER` if owner lacks `TRIGGER`; verified `postgres` has `TRIGGER`).
- **Derive only `NEW.id`.** **Same transaction insert:** `public.profiles(id, username=NULL, display_name=NULL, ...)`; `public.profile_private(user_id, date_of_birth=NULL, onboarding_completed_at=NULL, ...)`; `public.account_states(user_id, status='onboarding', ...)`; `public.user_preferences(user_id, ...defaults...)`. **No email/name/DOB copied to public; no placeholder username; no public author label; incomplete profile; `account_states.status='onboarding'`.** **Failure rolls back auth-user insert; no half-created identity.**
- **`auth.users` not created/modified by LOOPLY; `profiles.id ON DELETE CASCADE`.** `complete_onboarding` (future `0013`, not 0001-table) is the **only** path to set `username`, initial `display_name`, `date_of_birth`, `onboarding_completed_at`, preferences, `active` atomically + 18+ + `is_18_plus` + immutable + idempotent; `profile_private` has **no client write**; **`profile_private_dob_guard`**; `handle_new_user` inserts nulls. **Unresolved:** trigger can't prove which `SECURITY DEFINER` wrote; trusted `service_role`/owner; no custom GUC; **not runtime-tested.**
- **`auth.uid()`** is the actor everywhere; no client-supplied actor; `handle_new_user` reads `NEW.id`.

---

## 9. All 24 MVP table definitions + dependency order

**Count verified = 24 MVP tables.** Reconciled with `database-design.md` §3/§4 (+§4.4.4 ownership invariants non-table, §4.3.2.1 non-table) + `database-relationships.md` §2/§3 + `rls-matrix.md` §2. **`post_media` is a 25th definition but future-only, NOT created.** `auth.users` external. No `private`. No `supabase_migrations`. (My earlier shorthand "22" was corrected; docs say 24.)

**Dependency-safe order** (within existing `migration-plan.md` slots; `auth.users` first; `private` before tables; helpers `0011` before triggers `0012` before RPCs `0013`; RLS `0014`; grants `0015`; `post_ownership_validate` after ownership tables + helper). Letter refs below match `migration-plan.md` §2. **Illustrative SQL shown only; not executed.**

**Migration `0001` (foundation-only, existing slot; NOT this table list):** revoke defaults → `private` + **no `citext`** + `private.set_updated_at`, per **§4 + `migration-plan.md` §2.1/§2.2.5**.
**Table creation order (dependency-safe; `auth.users` first; applied in EXISTING `migration-plan.md` slots `0002`–`0009`, NOT consolidated `0001`; RLS at creation; policies `0014` after tables + `private` helpers `0011`; grants `0015` after policies; triggers `0012`; RPCs `0013`; `post_ownership_validate` after `0011` + ownership tables; helpers before policies; no renumber):**

1. **`profiles`** (`public`, 0002) — PK `id uuid DEFAULT gen_random_uuid()`; `REFERENCES auth.users(id) ON DELETE CASCADE`; `username` **`text` NULL, lowercase ASCII, `^[a-z0-9_]{3,30}$`, functional partial unique `(pg_catalog.lower(username)) WHERE username IS NOT NULL`, match `pg_catalog.lower(username)=pg_catalog.lower(input)`, NOT `citext`**, reserved names/prefixes; `display_name text` NULL 1-60; `(username IS NULL)=(display_name IS NULL)`; `bio` ≤300; `avatar_url`/`cover_url` https ≤2048; `created_at`/`updated_at` `timestamptz NOT NULL DEFAULT now()`; `deleted_at`; `deleted_at IS NULL OR >= created_at`; updated_at trigger; **no client INSERT/DELETE; `profiles` update own approved columns only; no public `deleted_at`...; `private.is_account_active`.**
2. **`profile_private`** (0002, dep `profiles`) — PK `user_id`→`profiles ON DELETE CASCADE`; `date_of_birth date` NULL→onboarding, `>=1900-01-01`, no clock in CHECK, **18+ not CHECK**; `onboarding_completed_at timestamptz` NULL; **`profile_private_dob_guard` BEFORE INSERT OR UPDATE** 18+ + immutable + `onboarding_completed_at` hardening + only `complete_onboarding`; **no client read/write; no `anon`/`authenticated`; `service_role` trigger still fires; `profiles`...** updated_at.
3. **`account_states`** (0002, dep `profiles`) — PK `user_id`→CASCADE; `status text NOT NULL DEFAULT 'onboarding'` CHECK `onboarding|active|suspended|banned|deletion_pending|deleted`; `suspended_until`; `updated_by`→profiles `SET NULL`; created/updated; suspended_until>created; partial index `(status) where suspended/banned`; **no client write; `handle_new_user` creates; `complete_onboarding` active; platform `SET NULL`...**
4. **`user_preferences`** (0002, dep `profiles`) — PK `user_id`→CASCADE; `theme system|light|dark`; `language` BCP47 app, len 2-10; `timezone` ≤64; `notify_*` bool NOT NULL DEFAULT true (`notify_reactions`,`notify_comments`,`notify_follows`,`notify_communities`,`notify_challenges`); created/updated; **own; onboarding atomic + `preferences_*`; no delete.**
5. **`user_roles`** (0002, dep `profiles`) — PK `(user_id, role)`→CASCADE; `role moderator|admin`; `granted_by`→profiles `SET NULL`; `granted_at`; index `(role)`. **no client write; service-role only; no self-grant; community roles separate; never grant platform; MFA before grant (operational); no DB MFA check; `private.is_platform_moderator`.**
6. **`account_deletion_requests`** (0002) — PK `user_id`; **no FK** to `profiles`/`auth.users`; `status pending|cancelled|completed|failed` default `pending`; `requested_at`; `scheduled_for NULL`, `CHECK (scheduled_for IS NULL OR > requested_at)`; `cancelled_at`/`completed_at` + checks; `reason`≤500; created/updated; partial `(scheduled_for) where pending` + `(status,updated_at)`; `scheduled_for` **source/duration UNKNOWN; auto-scheduling BLOCKED; account-removal not purge; worker eligible `status='pending' AND scheduled_for IS NOT NULL AND scheduled_for<=now()`; no client; service-role/RPC; minimal no PII; no irreversible purge.**
7. **`follows`** (0003, dep `profiles`) — PK `(follower_id, following_id)`→CASCADE both; `created_at`; `follower_id<>following_id`; block/active trigger; index `(following_id, created_at DESC)`; **own; no self; no blocked; no anonymous; delete own; `blocks_cleanup`.**
8. **`blocks`** (0003, dep `profiles`) — PK `(blocker_id, blocked_id)`→CASCADE; `created_at`; `blocker_id<>blocked_id`; index `(blocked_id, blocker_id)`; **blocker read; mutual hiding via `private.is_blocked_with_me`; `blocks_cleanup`; no anonymous filtering on anonymous posts.**
9. **`communities`** (0004, dep `profiles`) — PK `id`; `slug` **`text NOT NULL`, lowercase ASCII `^[a-z0-9][a-z0-9-]{2,49}$`, functional unique `(pg_catalog.lower(slug))`, match `pg_catalog.lower(slug)=pg_catalog.lower(input)`, NOT `citext`**, reserved; `name` 2-80; `description`≤2000; `avatar_url`/`cover_url` https; `visibility public|members_only` default `public`; `join_policy open|request` default `open`; `created_by`→`SET NULL`; created/updated; `deleted_at`; PK; **functional unique `(pg_catalog.lower(slug))`** + partial `(created_at DESC) where not deleted`; **`community_created_add_admin`; `community_member_guard`; `community_visibility_anonymous_guard`; H1; no client insert/delete; admin update approved cols; `can_view_community` vs `can_view_community_details` vs `can_join_community`; no table-level SELECT; col `SELECT(name,slug)`; `id` not granted; `community_allows_anonymous`.**
10. **`community_members`** (0004, dep `communities`,`profiles`) — PK `(community_id, user_id)`→CASCADE; `role member|moderator|admin` default `member`; `status pending|active|banned|left`; `joined_at`; created/updated; `joined_at>=created_at`; indexes `(user_id,status)`, `(community_id,role) where active`, `(community_id,status) where active`; **RPC-only `join_community(p_slug)`; `ON CONFLICT ... WHERE status='left'`; rejoin member; no banned; last-admin; no self-promote; no manager direct; `community_member_guard`; `community_remove` reset; no anonymous; `community_created_add_admin`.**
11. **`community_rules`** (0004, dep `communities`) — PK `id`; `community_id`→CASCADE; `position int 1-50`; `title` 1-120; `body`≤2000; `created_by`→`SET NULL`; created/updated; `UNIQUE(community_id,position)`; **admin CRUD; `can_view_community_details`.**
12. **`posts`** (0005, dep `profiles`,`communities`) — PK `id`; `community_id`→communities `CASCADE` NULL global; `author_id`→profiles `SET NULL` NULL anonymous/deleted; `is_anonymous bool NOT NULL false`, `post_type text|poll`, immutable; `content` text NULL poll / non-empty text ≤5000; `status published|hidden|removed|deleted`; `published_at`; `edited_at`; `deleted_at`; created/updated; `NOT is_anonymous OR author_id IS NULL`; `(status='deleted')=(deleted_at NOT NULL)`; `edited_at>=created_at`; **anonymous only `visibility='public'` community + membership + authenticated onboarded active; NOT members_only/global; `community_allows_anonymous`; `posts_anonymous_community_guard`; H1; `posts_immutable_fields` (+FK `author_id` null); `post_ownership_validate`; indexes global/community/profile/moderation; `can_view_post`; named update own content; no client insert/delete; RPC `create_post`/`create_poll_post`.**
13. **`post_authors`** (0005, dep `posts`,`profiles`) — PK `post_id`→CASCADE; `author_id`→profiles `CASCADE` NOT NULL; `created_at`; index `(author_id,created_at DESC)`; **named-only; no client; `create_post`; `ownership_immutable`; `post_ownership_validate`; no platform SELECT; `moderation_resolve_post_author`; account deletion removes.**
14. **`anonymous_post_owners`** (0005, dep `posts`,`profiles`) — PK `post_id`→CASCADE; `author_id`→profiles `CASCADE` NOT NULL; `created_at`; index `(author_id,created_at DESC)`; **anonymous-only; no client read; no public; `private.record_anonymous_post_owner`; `private.owns_anonymous_post`; `post_ownership_validate`; `ownership_immutable`; `moderation_resolve_anonymous_post_author`; no Realtime; account deletion removes; preserve all anonymity.**
15. **`comments`** (0005, dep `posts`,`profiles`,`comments`) — PK `id`; `post_id`→CASCADE; `author_id`→profiles `SET NULL` (no anonymous); `parent_comment_id`→comments `CASCADE` NULL, `<>id`; `content` 1-2000; `status published|hidden|removed|deleted`; `edited_at`/`deleted_at`; created/updated; `(status='deleted')=(deleted_at NOT NULL)`; `comments_validate_parent`; published-post rule; indexes `(post_id,created_at,id)`,`(parent_comment_id,created_at,id)`,`(author_id,...)`; **`can_view_comment` ancestors; own; no delete; `soft_delete_comment`; no anonymous.**
16. **`reactions`** (0005, dep `profiles`,`posts`,`comments`) — PK `id`; `user_id`→CASCADE; `post_id`→CASCADE NULL; `comment_id`→CASCADE NULL; `num_nonnulls(post_id,comment_id)=1`; `kind like|love|haha|wow|sad|angry`; created/updated; partial unique `(user_id,post_id)`,`(user_id,comment_id)`; `(post_id,kind)`,`(comment_id,kind)`; **own; visible target; kind only; no target change; no anonymous; aggregate RPCs.**
17. **`polls`** (0006, dep `posts`) — PK `id`; `post_id NOT NULL UNIQUE`→CASCADE; `question` 1-300; `results_visibility after_vote|after_close|always` default `after_vote`; `closes_at` default now()+7d; `closed_at`; `first_vote_at` write-once; created/updated; `closes_at>created_at`; `closed_at>=created_at`; partial `(closes_at) where closed_at IS NULL`; **deferred post/poll cardinality; `poll_vote_mark_first`; `poll_first_vote_immutable`; `poll_lock_after_vote`; row lock; `clock_timestamp()`; effective-close; no client write; single-choice; `can_view_poll`.**
18. **`poll_options`** (0006, dep `polls`) — PK `id`; `poll_id`→CASCADE; `label` 1-120; `position smallint 0-9`; created; `UNIQUE(poll_id,id)`, `UNIQUE(poll_id,position)`, `lower(label)` unique `(poll_id,lower(label))`; **`poll_options_validate_count` deferred 2-10 + skip removed parent; `poll_id` immutable; `poll_lock_after_vote` incl non-raising delete branch; no client write.**
19. **`poll_votes`** (0006, dep `polls`,`poll_options`,`profiles`) — PK `(poll_id, user_id)`; `option_id`; composite FK `(poll_id,option_id)→poll_options(poll_id,id) CASCADE`; `user_id`→profiles `CASCADE`; created/updated; `(poll_id,option_id)`,`(user_id,created_at DESC)`; **one vote; RPC `cast_poll_vote`/`change_poll_vote`/`withdraw_poll_vote`; no client write; no `ON CONFLICT DO NOTHING` control; no `service_role` direct UPDATE/DELETE; cascades; `poll_vote_mark_first`; `first_vote_at`; `get_poll_results` aggregate.**
20. **`challenges`** (0007, dep `communities`,`profiles`) — PK `id`; `community_id`→communities `CASCADE` NULL global; `created_by`→`SET NULL`; `title` 3-120; `description`≤5000; `cover_url` https; `status draft|published|cancelled`; `starts_at`; `ends_at` `>starts_at`; created/updated; `deleted_at`; `(starts_at,ends_at) where published and not deleted`, `(community_id,starts_at DESC)`, `(deleted_at) where not deleted`; **open `published && !deleted && clock_timestamp() in [starts_at,ends_at)`; global=platform / community=admin; `can_manage_challenge` current auth; `challenge_participation_guard`; no anonymous; no client write; last...**
21. **`challenge_participations`** (0007, dep `challenges`,`profiles`) — PK `id`; `challenge_id`→CASCADE; `user_id`→CASCADE; `UNIQUE(challenge_id,user_id)`; `status joined|submitted|withdrawn|disqualified`; `entry_text`≤5000; `joined_at`; `submitted_at`; updated; `submitted_at>=joined_at`; `submitted ⇒ entry+submitted_at`; indexes `(challenge_id,status,submitted_at)`,`(user_id,joined_at DESC)`; **one per user; `[starts_at,ends_at)`; membership; recheck `clock_timestamp()` after lock; no dup; withdraw/reactivate same row; `disqualified` manager restore audited; `challenge_participation_guard`; no anonymous.**
22. **`notifications`** (0008, dep `profiles`,`posts`,`comments`,`communities`,`challenges`) — PK `id`; `recipient_id`→CASCADE; `actor_id`→`SET NULL` NULL `<>recipient`; `type reaction|comment|follow|community_join|community_role|challenge|moderation|system`; `post_id`→CASCADE; `comment_id`→CASCADE; `community_id`→CASCADE; `challenge_id`→CASCADE; `payload jsonb NOT NULL DEFAULT '{}' object ≤4096`; `read_at`; `created_at`; indexes `(recipient_id,created_at DESC,id DESC)`,`(recipient_id) where read_at IS NULL`,`(created_at)`,`(actor_id)`; **no client insert; triggers/server; `actor_id<>recipient`; no anonymous-author payload; blocked removal; no self; read/delete own; `read_at` only update; polling; no Realtime.**
23. **`reports`** (0009, dep `profiles`,`communities`,`posts`,`comments`,`challenges`,`notifications` — FK only `profiles`,`communities`; ordered after all FK targets) — PK `id`; `reporter_id`→`SET NULL`; `target_type user|post|comment|community|challenge`; `target_id` **no FK**; `community_id`→communities `SET NULL`; `reason` enum CHECK; `details`≤2000; `status open|triaged|resolved|dismissed`; `assigned_to`/`resolved_by`→`SET NULL`; `resolved_at`; created/updated; `NOT(target_type='user' AND target_id=reporter_id)`; `resolved_at>=created_at`; partial active `(reporter,target)`, `(status,created_at)`, `(target_type,target_id)`, `(community_id,status,created_at)`, `(assigned_to,status)`, `(resolved_at)`; **`create_report` validated; no self-report; dup active; no client write; no auto-PII-scrub; `details` PII→platform; community redacted; `community_id` derived; immutable target; logical snapshot.**
24. **`moderation_actions`** (0009, dep `profiles`,`communities`,`reports`,`notifications`,`community_members`,`posts`,`comments`,`challenges`,`polls`,`reports`,`moderation_actions` — FK `community_id`,`actor_id`,`report_id`,`reverses_action_id`,`profiles`,`communities`,`reports`,**self**; ordered last; `target_*` no FK) — PK `id`; `actor_id`→`SET NULL`; `actor_role moderator|admin|system`; `scope platform|community|system`; `community_id`→communities `SET NULL`; `community_id_snapshot`,`community_name_snapshot`≤80 immutable; `scope='community' ⇒ snapshots`, `community_id=community_id_snapshot`, scope check; `action` CHECK; `target_type ...|none`,`target_id`; `report_id`→reports `SET NULL`; `reason_code`≤80; `notes`≤4000; `reverses_action_id`→self `SET NULL`; `created_at`; indexes `(created_at DESC)`,`(target_type,target_id)`,`(actor_id,created_at DESC)`,`(community_id,created_at DESC)`,`(community_id_snapshot,created_at DESC)`,`(report_id)`; **append-only; `moderation_actions_immutable`; only 4 FK-null transitions; no client; platform read; community redacted RPC; no notes to community; snapshots RPC-copied; no audit erase; no `repair_retained_left_role`.**

**Dependency-order correction (C1; verified, not silently).** The order above is **dependency-safe**; **`reports` is now last-but-one (after `profiles`, `communities`, `posts`, `comments`, `challenges`, `notifications`, and all FK targets); `moderation_actions` is last (after `profiles`, `communities`, `reports`, `notifications`, `community_members`, `posts`, `comments`, `challenges`, `polls`, `reports`, **self**).** Every FK target is created before any dependent table; `reports.community_id→communities`, `moderation_actions.community_id→communities`, `moderation_actions.report_id→reports`, `moderation_actions.reverses_action_id→moderation_actions`, `community_members→communities`, `community_rules→communities`, `posts→communities`, `post_authors`/`anonymous_post_owners→posts`, `comments→posts`, `reactions→posts/comments`, `polls→posts`, `poll_options→polls`, `poll_votes→polls+poll_options`, `challenges→communities`, `challenge_participations→challenges`, `notifications→posts/comments/communities/challenges`, `profiles→auth.users`. `reports.target_*`, `moderation_actions.target_*`, `account_deletion_requests.user_id` intentionally **no FK**. **`post_ownership_validate()` only after `posts` + `post_authors` + `anonymous_post_owners` + `private` helper; policies `0014` after tables + `private` helpers `0011`; grants `0015` after policies; triggers `0012`; RPCs `0013`; `posts_feed` `0016`.** No `post_media`. **Cross-checked all 24 vs `docs/architecture/database-relationships.md` §2/§3 + `docs/architecture/database-design.md` §3/§4 + `docs/security/rls-matrix.md` §2.**

**`post_media` NOT created (future). `auth.users` external. No `post_media`, no `legal_hold`, no `supabase_migrations`.**

---

## 10. Constraints, foreign keys, indexes, uniqueness

- **Every table RLS-enabled at creation; `public`.** `text` not `varchar` + explicit `CHECK` length; `timestamptz UTC`; `NOT NULL`; defaults; `gen_random_uuid()`; `CHECK` **immutable** (no `now()`/`current_date`/`current_timestamp`/`current_setting`/`auth.uid()`/cross-table in `CHECK`; PG requires immutable); cross-table/clock rules → RPC + **triggers**.
- **FKs explicit `ON DELETE`** (`CASCADE`, `SET NULL`, `RESTRICT` default where evidence; no `post_media`). `auth.users→profiles CASCADE`. `posts.author_id SET NULL` + trigger allows only FK nulling + `post_ownership_validate`. `communities CASCADE`. `reports.target`/`moderation_actions.target`/`account_deletion_requests` no-FK deliberate. **`moderation_actions` only 4 FK-null.**
- **Uniqueness:** profiles username partial; communities slug; community_members PK; community_rules `(community,position)`; reactions partial; `polls.post_id`; `poll_options` `(poll_id,id)`,`(poll_id,position)`,lower(label); `poll_votes (poll_id,user_id)`; `challenge_participations (challenge_id,user_id)`; reports active partial; `moderation_actions`...; `poll_options` composite FK.
- **Indexes** per table (above) + `(created_at...id)` keyset pagination; no premature counters; no `OFFSET`. **`pg_trgm`/`pg_stat_statements` optional.**
- **Deferred constraint triggers:** `post_ownership_validate`, `poll_options_validate_count`, post/poll cardinality, `comments_validate_parent`, `moderation_actions_immutable`, etc. **Non-clock `CHECK`.**

---

## 11. RLS enablement + policy design for every MVP table (24)

All: `ALTER TABLE ... ENABLE ROW LEVEL SECURITY`; **deny-by-default**; no `USING(true)`; `authenticated` only + column grants; `anon` none; `service_role` server-only; helpers `SECURITY DEFINER search_path='' auth.uid()`. `private` tables too. `(select auth.uid())`. **Reference `rls-matrix.md` §2/§3.** No client write unless stated. Condensed:

- **`profiles`**: RLS; SELECT own / active undeleted not blocked / platform mod; **no table `anon`; discovery... profiles own...**; UPDATE own `deleted_at/created/updated/username`-excluded, approved cols; no INSERT/DELETE; no anonymous-incomplete public; incomplete blocked.
- **`profile_private`**: RLS; SELECT own only; **no client INSERT/UPDATE/DELETE + no grant; `profile_private_dob_guard`; `handle_new_user`+`complete_onboarding`; DOB not exposed; no platform DOB; boolean `is_18_plus` RPC if needed.**
- **`account_states`**: RLS; SELECT own / platform; no client write.
- **`user_preferences`**: RLS; own SELECT/INSERT/UPDATE (+`is_onboarded` insert); no delete.
- **`user_roles`**: RLS; SELECT own role; no client write; no self-grant.
- **`account_deletion_requests`**: RLS; SELECT own; no client write; RPC.
- **`follows`**: RLS; SELECT participant; INSERT own active not blocked no self; DELETE own.
- **`blocks`**: RLS; blocker SELECT; INSERT own no self + onboarded; DELETE own.
- **`reports`**: RLS; SELECT own reporter / platform; no client write; community redacted RPC; no `details` to community.
- **`moderation_actions`**: RLS; platform SELECT; no client write; append-only; community redacted RPC.
- **`communities`**: RLS; **no table-level SELECT; col `SELECT(name,slug)`**; `can_view_community` content; `can_view_community_details`; `can_join_community`; no INSERT/DELETE client; UPDATE admin approved cols + `community_visibility_anonymous_guard`.
- **`community_members`**: RLS; own / community mod / platform; no client INSERT; no manager UPDATE; self-DELETE + last-admin; RPC.
- **`community_rules`**: RLS; `can_view_community_details`/platform SELECT; admin INSERT/UPDATE/DELETE.
- **`posts`**: RLS; `can_view_post`; no client INSERT/DELETE; named-own update `content` `not is_anonymous published`; `posts_immutable_fields`; `manage_anonymous_post`; `moderate_post`.
- **`post_authors`**: RLS; **no client**; no platform SELECT; `owns_post` boolean; `moderation_resolve_post_author`.
- **`anonymous_post_owners`**: RLS; **no client**; no platform SELECT; `owns_anonymous_post`; `moderation_resolve_anonymous_post_author`; `record_anonymous_post_owner`.
- **`comments`**: RLS; `can_view_comment`; own insert published visible; own update `content`; no delete; `soft_delete_comment`.
- **`reactions`**: RLS; own SELECT; own INSERT visible target + onboarded + active; own UPDATE `kind`; own DELETE.
- **`polls`**: RLS; `can_view_poll`; no client write.
- **`poll_options`**: RLS; `can_view_poll`; no client write.
- **`poll_votes`**: RLS; own SELECT; no client write.
- **`challenges`**: RLS; `can_view_challenge`; no client write.
- **`challenge_participations`**: RLS; own / `can_manage_challenge` / platform SELECT; no client write.
- **`notifications`**: RLS; recipient; no INSERT; update `read_at`; delete own; blocked filter.

**RLS enabled but no policy = deny; revoked grants.** Policies reference `private` helpers; `service_role` server.

---

## 12. `SECURITY DEFINER` function + trigger design

**All `SECURITY DEFINER`, `SET search_path = ''`, owned by `<MIGRATION_OWNER_ROLE>`, no dynamic SQL, no `SET ROLE`, actor `auth.uid()`, no actor param, `EXECUTE` revoked `PUBLIC`/`anon`/`authenticated`/`service_role`, narrow `authenticated`, no `PUBLIC`. `SET search_path = ''` pins user schemas; **fully qualify all user-schema objects** (`public`, `private`, `auth`); **`pg_catalog` is implicitly available** (no need to list it; conservative full qualification); use `pg_catalog`-qualified built-ins where appropriate: **`pg_catalog.clock_timestamp()`, `pg_catalog.current_setting()`, `pg_catalog.now()`, `pg_catalog.gen_random_uuid()`, `pg_catalog.lower()`.** **`auth.uid()` is in the `auth` schema (`auth.uid()`), NOT `pg_catalog`** (`auth` `USAGE`, `EXECUTE`, verified JWT `sub`; null where no user). **Do NOT rely on `pg_temp`** or unqualified extension objects; no `pg_temp`; no unnecessary claims about schema search ordering. **Approved Strategy C: no `citext`, no `<CITEXT_SCHEMA>`, no `OPERATOR(schema.=)`, no `citext_ops`; `pg_catalog.lower` + `(pg_catalog.lower(...))`.** Review inventory + runtime tests.**

**`private` helpers (`database-design.md` §7.1; `migration-plan.md` 0011; `rls-matrix.md` §1.3):** `set_updated_at`, `handle_new_user`, `is_blocked_with_me`, `is_platform_moderator`, `is_account_active`, `is_18_plus`, `eighteenth_birthday`, `birthday_in_year`, `is_leap_year`, `is_onboarded`, `can_view_profile`, `can_join_community`, `is_community_member`, `is_community_moderator`, `is_community_admin`, `is_community_banned`, `can_view_community`, `can_view_community_details`, `community_allows_anonymous`, `owns_post`, `owns_anonymous_post`, `record_anonymous_post_owner`, `post_ownership_validate`, `can_moderate_post`, `can_view_post`, `can_view_comment`, `can_view_poll`, `is_poll_open`, `can_vote_in_poll`, `can_view_challenge`, `is_challenge_open`, `can_manage_challenge`, `lock_poll_for_update`. **`lock_poll_for_update`, trigger funcs, `record_anonymous_post_owner`, `post_ownership_validate` no client execute.** `STABLE` where possible; `lock_poll_for_update` volatile.

**Public RPCs (`migration-plan.md` 0013; `database-design.md` §7.2; `rls-matrix.md` §3.6/3.7):** `complete_onboarding`, `request_account_deletion`, `cancel_account_deletion`, `create_community`, `join_community(p_slug)`, `get_community_details`, `set_community_member_role`, `set_community_member_status`, `list_community_reports`, `list_community_moderation_actions`, `create_post`, `create_poll_post`, `soft_delete_post`, `manage_anonymous_post`, `soft_delete_comment`, `edit_poll`, `close_poll`, `cast_poll_vote`, `change_poll_vote`, `withdraw_poll_vote`, `get_poll_results`, `get_post_reaction_counts`, `get_comment_reaction_counts`, `create_challenge`, `publish_challenge`, `cancel_challenge`, `join_challenge`, `submit_challenge`, `withdraw_challenge`, `reactivate_challenge_participation`, `moderate_challenge_participation`, `get_challenge_participant_count`, `create_report`, `resolve_report`, `assign_report`, `moderate_post`, `moderate_comment`, `warn_user`, `suspend_user`, `ban_user`, `unban_user`, `moderation_resolve_post_author`, `moderation_resolve_anonymous_post_author`, `get_follow_counts`, `get_community_member_count`. **Not 0001-tables; `PUBLIC/anon` revoked; per-signature revoke; `authenticated` only approved.** `service_role` server-only explicit. **No `repair_retained_left_role`.**

**Triggers (`migration-plan.md` 0012; `database-design.md` §7.4):** `set_updated_at`; `handle_new_user`; `profile_private_dob_guard`; `community_created_add_admin`; `community_member_guard`; `blocks_cleanup`; `posts_immutable_fields`; `ownership_immutable`; `post_ownership_validate` (deferred); `community_visibility_anonymous_guard`; `posts_anonymous_community_guard`; `comments_validate_parent`; `poll_options_validate_count`; `poll_vote_mark_first`; `poll_first_vote_immutable`; `poll_lock_after_vote`; `poll_options_immutable_poll_id`; `moderation_actions_immutable`; `challenge_participation_guard`; notification triggers. `SECURITY DEFINER`, `search_path=''`, no client execute; trigger firing doesn't check client EXECUTE; `FOR KEY SHARE`; parent-cascade branches; **trigger ordering not assumed; unresolved concurrency.**

---

## 13. `PUBLIC`, `anon`, `authenticated`, `service_role` grants

- **`PUBLIC`:** no table/seq/function `EXECUTE`, no `CREATE`, no table grants, no `USAGE private`. `public` `USAGE` only.
- **`anon`:** no table/sequence/function; no `CREATE`; no `private`; no `EXECUTE`. No table access; `statement_timeout`. Publishable key no table access.
- **`authenticated`:** `USAGE public`; **no `private`-schema `USAGE` granted in 0001** — revisit only when later private helpers are designed and a separate reviewed decision verifies actual usage + minimum privileges; deferred and not claimed runtime-verified; `SELECT` per RLS; **column-level** `UPDATE`; simple-owned inserts; `INSERT/UPDATE/DELETE` only documented self-owned; no `profile_private`/`user_roles`/`account_states`/`account_deletion_requests`/`post_authors`/`anonymous_post_owners`/`community_members` insert-manager/`poll*`/`challenge*`/`notifications` insert/`reports`/`moderation_actions`; no `communities.id` discovery; communities `SELECT(name,slug)`; **no `CREATE` (never `CREATE` on `private`); no `private` `USAGE` to `anon`/`PUBLIC`/`service_role`.** **Separate `EXECUTE`:** `PUBLIC` `EXECUTE` revoked; `EXECUTE` only §7.2 + named `private` helpers for `authenticated` after later review; no trigger/lock/ownership execute; `USAGE`≠`EXECUTE`.
- **`service_role`:** server-only; `BYPASSRLS`; explicit `REVOKE/GRANT`; default table/sequence/function grants revoked globally and in `postgres|public`; no `PUBLIC`; no client; triggers still fire; **no `service_role` direct `poll_votes` UPDATE/DELETE; no `community_members`...; moderation_actions...; cannot stop trusted owner; no secret shipping.**
- **`<MIGRATION_OWNER_ROLE>`:** owns; `FORCE RLS` off; trusted; no client. **`supabase_*`/`pg_*`/`PUBLIC`:** not granted; Supabase-managed untouched.

---

## 14. Anonymous-post ownership privacy (preserve all)

- Anonymous **post** = authenticated, onboarded, active user hiding authorship; **not** Supabase anonymous auth (`auth.enable_anonymous_sign_ins=false`); **not** `anon` role.
- Anonymous **only `visibility='public'` community; not `members_only`; not global; active membership; no anonymous comments/memberships/challenge entries; no anonymous reactions... no anonymous ownership...** `is_anonymous`/`community_id`/`post_type`/`author_id` immutable; `NOT is_anonymous OR author_id IS NULL`.
- `posts.author_id=NULL`; true owner **only `anonymous_post_owners`**; named **`post_authors`**; mutually exclusive; `post_ownership_validate`; no client read; no public view/join; no payload; no error oracle; `posts_feed` no ownership; `private.owns_*` boolean; `manage_anonymous_post`; no service-role shortcut; no fallback trigger.
- **`community_visibility_anonymous_guard` H1; `posts_anonymous_community_guard`; `community_allows_anonymous`; community lock + recheck; `moderate_post` restoration re-check; live-anonymous; no anonymous-in-members-only.**
- **Moderation:** only **`moderation_resolve_anonymous_post_author`** + `moderation_resolve_post_author`, **platform-only**, reason, `resolve_post_author` append-only same-txn rollback, uniform `post_author_not_available`, **no community-mod access; no owner id elsewhere; MFA-before-grant operational; audited.**
- **Account deletion removes `anonymous_post_owners` + `post_authors`; `author_id`→null; content anonymised; no later resolution; no public leak; invariants preserved.** **Blocks don't hide anonymous (anti-oracle); excluded from following feeds; `auth.uid()` only.** **Residual inference documented.**

---

## 15. Poll + challenge integrity

**Polls (`database-design.md` §4.5/§6.1; `rls-matrix.md` §3.6; `migration-plan.md` 0006/0011/0012/0013; `threat-model.md` T25):** single-choice; **2–10 unique case-insensitive**; poll+post+options atomic; **question+options editable before first vote; `first_vote_at` write-once; locked after first vote even if withdrawn; `poll_lock_after_vote`; `poll_first_vote_immutable`.** **One vote/user `(poll_id,user_id)`; change/withdraw while open; immutable after closure; no reopen; `clock_timestamp()` recheck after lock; `closed_at IS NULL AND clock_timestamp()<closes_at`; effective-close `closed_at IS NOT NULL OR clock_timestamp()>=closes_at`.** `results_visibility` `after_vote|after_close|always`; `after_vote` requires own vote; **aggregates only; no voter ids; no public `poll_votes`.** **RPC-only; `polls` row `FOR UPDATE`; lock order `polls→poll_options→poll_votes`; `poll_vote_mark_first`; no `ON CONFLICT DO NOTHING`; composite FK; `poll_id` immutable; non-raising delete cascade; no `service_role` vote update/delete; `get_poll_results`.** Owner checks `auth.uid()`; active/onboarded.

**Challenges (`database-design.md` §4.6/§6.2; `rls-matrix.md` §3.7; `migration-plan.md` 0007/0011/0012/0013; `threat-model.md` T29):** global=platform / community=admin; `can_manage_challenge` current auth (not `created_by`); **`[starts_at, ends_at)`; `clock_timestamp()` recheck after lock; reject at/after `ends_at`; no reopen; `published && !deleted`.** **Unique `(challenge_id,user_id)`; one participation; joined→submitted→withdrawn→joined before `ends_at`; withdraw/reactivate same row; no dup; no history loss; no anonymous; `submitted` requires entry+timestamp.** **Community membership at join/submit/reactivation; recheck ban under lock; no ban evasion; `disqualified` manager-only audited restore; `challenge_participation_guard`; `challenges` `FOR UPDATE`; `challenges→challenge_participations`; `cancel`/`publish` lock.** No public entries.

---

## 16. Account deletion + moderation boundaries

**Account deletion (`database-design.md` §4.1.6/§9; `database-relationships.md` §5.5; `rls-matrix.md` §3.1/§6; `migration-plan.md` H2/§5; `threat-model.md` T16/T28; `policy.md` 10):** `request_account_deletion`/`cancel_account_deletion` RPC; `account_deletion_requests` no-FK minimal; `scheduled_for` source/duration **UNKNOWN/BLOCKED**, `NULL`, auto-scheduling blocked; worker eligible; `deletion_pending`; `scheduled_for`=account-removal not purge; **account removal removes auth user; cascades; `posts.author_id`/`comments.author_id`→null; `post_authors`/`anonymous_post_owners` removed; both named + anonymous; `reports`/`moderation_actions` `SET NULL` + snapshots; last-admin blocks; `post_ownership_validate` skips removed; `moderation_actions_immutable`; no irreversible purge; no `legal_hold`; provisional retention; backups; no retention invented.** `profile_private` deleted.

**Moderation (`policy.md` 7/16; `database-design.md` §4.2.3/4.2.4/§7.2; `rls-matrix.md` §3.9/§4; `migration-plan.md`; `threat-model.md` T6/T7/T15/T24):** no self-mod; `user_roles` no client; community ≠ platform; `set_community_member_role/status` audited; last-admin; no self-unban/promote; no permanent creator; `community_remove` reset member; retained-left fail-closed + no `repair_retained_left_role`; `community_member_guard`; `moderation_actions` append-only + snapshots + uniform + no client; **`reports` redaction; `details` PII platform-only; no auto-scrub; community queues redacted; `resolve_report`...** **`resolve_post_author` only two platform-only audited; `service_role` trusted; `MFA` before moderator grant operational; `account_states`; no `SET ROLE`.** **`moderation notes` internal.**

---

## 17. Migration verification queries (read-only; **NOT executed**; for a later trusted local run)

Run after Migration 0001 is applied, in a fresh local verification session (new psql/session) against the local PostgreSQL 17 database. All queries are `SELECT`-only and non-destructive. Do not run in production as proof of production ownership/configuration. Local ownership/ACL results do not prove production ownership or production grants.

Limitations (explicit): `has_schema_privilege('PUBLIC', ...)` / `has_table_privilege('PUBLIC', ...)` / `has_function_privilege('PUBLIC', ...)` error in PostgreSQL because `PUBLIC` is a pseudo-role, not a `pg_roles` entry; PUBLIC checks use `aclexplode(...)` on ACLs. `proacl IS NULL` on a function means the hard-wired default (PUBLIC EXECUTE) applies unless default privileges/object grants removed it. A missing `pg_default_acl` row is not proof of safety by itself for tables/sequences because PostgreSQL built-in global defaults may already be owner-only and revoking nonexistent grants need not create a row; effective defaults are checked with `acldefault()` where applicable. If public/private contain no relations/sequences/functions, object-privilege queries return zero offending rows (PASS for "no offending grants found") but do not prove future objects are safe; default-ACL/effective-default checks cover future objects. View/materialized-view privilege results are necessary but not sufficient: a security-invoker view executes with caller privileges and underlying table RLS/grants still apply; security-definer views/functions and ownership require separate review.

### 17.1 Execution context and ownership

```sql
select current_database() as database_name,
       current_user as current_role,
       session_user as session_role,
       current_setting('server_version') as server_version;
```
Expected: local verification database/role are the intended fresh verification session (for local preflight context, database/user were `postgres`; local 0001 owner/creator decision is `postgres`). Fail meaning: wrong database/role/session; results are not evidence for the intended environment.

```sql
select n.nspname as schema_name,
       pg_get_userbyid(n.nspowner) as schema_owner
from pg_namespace n
where n.nspname in ('public', 'private')
order by n.nspname;
```
Expected (local 0001): both schemas exist. `private` is created by Migration 0001 and is expected to be owned by `postgres` locally. `public` is pre-existing in Supabase/PostgreSQL and its owner must be verified against actual local evidence (not assumed to be `postgres`). Fail meaning: missing schema or unexpected `private` owner; `public` owner must be recorded and reviewed, not silently accepted as a LOOPLY ownership guarantee. Production ownership must be independently verified.

```sql
select r.rolname,
       r.rolsuper,
       r.rolcreatedb,
       r.rolcreaterole,
       r.rolcanlogin,
       r.rolbypassrls
from pg_roles r
where r.rolname in ('postgres', 'anon', 'authenticated', 'service_role')
order by r.rolname;
```
Expected: all four roles exist. Local preflight recorded `postgres` as non-superuser (`rolsuper = false`) and `service_role` with `rolbypassrls = true` (BYPASSRLS is not table GRANT). Fail meaning: missing role or unexpected local role attributes; local evidence does not match the recorded preflight assumptions.

### 17.2 Schema privileges (CREATE/USAGE)

```sql
select 'public' as schema_name,
       has_schema_privilege('anon', 'public', 'CREATE') as anon_create,
       has_schema_privilege('authenticated', 'public', 'CREATE') as authenticated_create,
       has_schema_privilege('service_role', 'public', 'CREATE') as service_role_create,
       has_schema_privilege('anon', 'public', 'USAGE') as anon_usage,
       has_schema_privilege('authenticated', 'public', 'USAGE') as authenticated_usage,
       has_schema_privilege('service_role', 'public', 'USAGE') as service_role_usage;
```
Approved target (and verified on local `looply-mig0001-test` only): `anon_create=false`, `authenticated_create=false`, `service_role_create=false`, `anon_usage=false`, `authenticated_usage=true`, `service_role_usage=true`. **Migration 0001 as-written (unchanged):** grants public `USAGE` to `authenticated` only and does not revoke existing `PUBLIC`/`anon`/`service_role` USAGE; it is not sufficient alone for the approved target. Fail meaning (approved target): any CREATE is true, anon/PUBLIC usage remains, or authenticated/service_role USAGE is false.

```sql
select 'private' as schema_name,
       has_schema_privilege('anon', 'private', 'CREATE') as anon_create,
       has_schema_privilege('authenticated', 'private', 'CREATE') as authenticated_create,
       has_schema_privilege('service_role', 'private', 'CREATE') as service_role_create,
       has_schema_privilege('anon', 'private', 'USAGE') as anon_usage,
       has_schema_privilege('authenticated', 'private', 'USAGE') as authenticated_usage,
       has_schema_privilege('service_role', 'private', 'USAGE') as service_role_usage;
```
Expected: all false. Migration 0001 grants no private USAGE/CREATE to anon/authenticated/service_role. Fail meaning: any private schema CREATE or USAGE is exposed to a runtime role.

```sql
select case
         when not has_schema_privilege('anon', 'public', 'CREATE')
          and not has_schema_privilege('authenticated', 'public', 'CREATE')
          and not has_schema_privilege('service_role', 'public', 'CREATE')
          and has_schema_privilege('authenticated', 'public', 'USAGE')
          and not has_schema_privilege('anon', 'private', 'CREATE')
          and not has_schema_privilege('authenticated', 'private', 'CREATE')
          and not has_schema_privilege('service_role', 'private', 'CREATE')
          and not has_schema_privilege('anon', 'private', 'USAGE')
          and not has_schema_privilege('authenticated', 'private', 'USAGE')
          and not has_schema_privilege('service_role', 'private', 'USAGE')
         then 'PASS'
         else 'FAIL'
       end as schema_privilege_check;
```
Expected: `PASS`. Fail meaning: one or more required schema privilege conditions failed; use the two detail queries above.

### 17.3 Existing-object privileges (relations/sequences/functions)

Relations (public and private): ordinary tables, partitioned tables, views, and materialized views. Checks SELECT/INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER for anon, authenticated, service_role.

```sql
select n.nspname as schema_name,
       c.relname as relation_name,
       case c.relkind
         when 'r' then 'table'
         when 'p' then 'partitioned_table'
         when 'v' then 'view'
         when 'm' then 'materialized_view'
         else c.relkind::text
       end as relation_kind,
       r.rolname as role_name,
       has_table_privilege(r.rolname, c.oid, 'SELECT') as has_select,
       has_table_privilege(r.rolname, c.oid, 'INSERT') as has_insert,
       has_table_privilege(r.rolname, c.oid, 'UPDATE') as has_update,
       has_table_privilege(r.rolname, c.oid, 'DELETE') as has_delete,
       has_table_privilege(r.rolname, c.oid, 'TRUNCATE') as has_truncate,
       has_table_privilege(r.rolname, c.oid, 'REFERENCES') as has_references,
       has_table_privilege(r.rolname, c.oid, 'TRIGGER') as has_trigger
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
cross join (values ('anon'), ('authenticated'), ('service_role')) as r(rolname)
where n.nspname in ('public', 'private')
  and c.relkind in ('r', 'p', 'v', 'm')
  and (
    has_table_privilege(r.rolname, c.oid, 'SELECT')
    or has_table_privilege(r.rolname, c.oid, 'INSERT')
    or has_table_privilege(r.rolname, c.oid, 'UPDATE')
    or has_table_privilege(r.rolname, c.oid, 'DELETE')
    or has_table_privilege(r.rolname, c.oid, 'TRUNCATE')
    or has_table_privilege(r.rolname, c.oid, 'REFERENCES')
    or has_table_privilege(r.rolname, c.oid, 'TRIGGER')
  )
order by n.nspname, c.relname, r.rolname;
```
Expected: zero rows after Migration 0001 privilege revokes (before later intentional grants). Fail meaning: a runtime role still has relation privileges on an existing relation. Note: this does not prove view safety by itself. Security-invoker views run with caller privileges and still depend on underlying table RLS/grants; security-definer behavior/ownership and exposed columns require separate review.

Sequences (public and private). Checks USAGE/SELECT/UPDATE.

```sql
select n.nspname as schema_name,
       c.relname as sequence_name,
       r.rolname as role_name,
       has_sequence_privilege(r.rolname, c.oid, 'USAGE') as has_usage,
       has_sequence_privilege(r.rolname, c.oid, 'SELECT') as has_select,
       has_sequence_privilege(r.rolname, c.oid, 'UPDATE') as has_update
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
cross join (values ('anon'), ('authenticated'), ('service_role')) as r(rolname)
where n.nspname in ('public', 'private')
  and c.relkind = 'S'
  and (
    has_sequence_privilege(r.rolname, c.oid, 'USAGE')
    or has_sequence_privilege(r.rolname, c.oid, 'SELECT')
    or has_sequence_privilege(r.rolname, c.oid, 'UPDATE')
  )
order by n.nspname, c.relname, r.rolname;
```
Expected: zero rows. Fail meaning: a runtime role still has sequence privileges.

Functions (public and private). Checks EXECUTE for anon/authenticated/service_role.

```sql
select n.nspname as schema_name,
       p.proname as function_name,
       pg_get_function_identity_arguments(p.oid) as identity_args,
       r.rolname as role_name,
       has_function_privilege(r.rolname, p.oid, 'EXECUTE') as has_execute
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
cross join (values ('anon'), ('authenticated'), ('service_role')) as r(rolname)
where n.nspname in ('public', 'private')
  and has_function_privilege(r.rolname, p.oid, 'EXECUTE')
order by n.nspname, p.proname, identity_args, r.rolname;
```
Expected: zero rows after Migration 0001 revokes (before later intentional grants). Fail meaning: a runtime role can execute an existing function.

PUBLIC function EXECUTE (cannot use `has_function_privilege('PUBLIC',...)`). `proacl IS NULL` means hard-wired default PUBLIC EXECUTE.

```sql
select n.nspname as schema_name,
       p.proname as function_name,
       pg_get_function_identity_arguments(p.oid) as identity_args,
       p.proacl is null as proacl_is_null_default_public_execute,
       coalesce(bool_or(a.grantee = 0 and a.privilege_type = 'EXECUTE'), false) as public_execute_from_acl
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
left join lateral aclexplode(p.proacl) a on true
where n.nspname in ('public', 'private')
group by n.nspname, p.proname, p.oid, p.proacl
having p.proacl is null
    or coalesce(bool_or(a.grantee = 0 and a.privilege_type = 'EXECUTE'), false)
order by n.nspname, p.proname, identity_args;
```
Expected: zero rows. Fail meaning: PUBLIC can execute a function via hard-wired default or explicit ACL.

### 17.4 Default privileges (global and per-schema; postgres only)

Inspect postgres default ACL rows and effective defaults only (do not inspect/alter Supabase-managed roles/schemas). PostgreSQL 17 behavior: for a given object type, schema-specific defaults are additive to global defaults. A missing global `pg_default_acl` row is not a failure for tables/sequences when the built-in default (`acldefault`) is owner-only.

Default-ACL row inspection (postgres global and postgres/public only):

```sql
select pg_get_userbyid(d.defaclrole) as owner_role,
       case
         when d.defaclnamespace = 0 then 'global'
         else n.nspname
       end as scope,
       case d.defaclobjtype
         when 'r' then 'table'
         when 'S' then 'sequence'
         when 'f' then 'function'
         when 'T' then 'type'
         else d.defaclobjtype::text
       end as object_type,
       d.defaclacl::text[] as defaclacl
from pg_default_acl d
left join pg_namespace n on n.oid = d.defaclnamespace
where d.defaclrole = 'postgres'::regrole
  and (d.defaclnamespace = 0 or n.nspname = 'public')
order by scope, object_type;
```
Expected: only postgres global/public rows are considered. Any present row must not grant to PUBLIC/anon/authenticated/service_role. Missing global table/sequence rows are acceptable only when effective built-in defaults are owner-only (next query). Missing global or public function rows are not acceptable for this migration's intended hardening.

Effective global defaults (uses `acldefault()` when no global row exists):

```sql
with object_types(objtype, object_type) as (
  values
    ('r'::"char", 'table'),
    ('S'::"char", 'sequence'),
    ('f'::"char", 'function')
),
global_rows as (
  select d.defaclobjtype, d.defaclacl
  from pg_default_acl d
  where d.defaclrole = 'postgres'::regrole
    and d.defaclnamespace = 0
),
effective_global as (
  select t.object_type,
         t.objtype,
         case when g.defaclacl is null then 'builtin' else 'pg_default_acl' end as source,
         coalesce(g.defaclacl, acldefault(t.objtype, 'postgres'::regrole::oid)) as effective_acl
  from object_types t
  left join global_rows g on g.defaclobjtype = t.objtype
)
select e.object_type,
       e.source,
       e.effective_acl::text[] as effective_acl,
       case
         when e.objtype = 'f' and e.source = 'builtin' then 'FAIL'
         when exists (
           select 1
           from aclexplode(e.effective_acl) a
           where a.privilege_type = 'EXECUTE'
             and (a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated', 'service_role'))
         ) then 'FAIL'
         when exists (
           select 1
           from aclexplode(e.effective_acl) a
           where a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated', 'service_role')
         ) then 'FAIL'
         else 'PASS'
       end as effective_global_check
from effective_global e
order by e.object_type;
```
Expected: all rows `PASS`. For tables/sequences, `source='builtin'` is acceptable when effective ACL is owner-only. For functions, `source='builtin'` is `FAIL` because built-in function default includes PUBLIC EXECUTE; a postgres global function default row is required after revocation. Fail meaning: effective global default still grants PUBLIC/runtime access, or function global default still relies on unsafe built-in behavior.

Known per-schema `postgres`/`public` defaults (separately verified; additive to global):

```sql
with object_types(objtype, object_type) as (
  values
    ('r'::"char", 'table'),
    ('S'::"char", 'sequence'),
    ('f'::"char", 'function')
),
public_rows as (
  select d.defaclobjtype, d.defaclacl
  from pg_default_acl d
  join pg_namespace n on n.oid = d.defaclnamespace
  where d.defaclrole = 'postgres'::regrole
    and n.nspname = 'public'
)
select t.object_type,
       case when p.defaclacl is null then 'MISSING' else 'PRESENT' end as row_status,
       p.defaclacl::text[] as per_schema_acl,
       case
         when p.defaclacl is null then 'FAIL'
         when exists (
           select 1
           from aclexplode(p.defaclacl) a
           where a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated', 'service_role')
         ) then 'FAIL'
         else 'PASS'
       end as per_schema_public_check
from object_types t
left join public_rows p on p.defaclobjtype = t.objtype
order by t.object_type;
```
Expected: `PRESENT` + `PASS` for table, sequence, and function. Rationale: local preflight evidence showed per-schema `postgres|public` defaults existed and granted runtime access (tables `Dxtm` to anon/authenticated/service_role, sequences `w`, functions postgres-only with hard-wired PUBLIC EXECUTE context); Migration 0001 must revoke these per-schema defaults. Because per-schema defaults are additive to global defaults, a missing per-schema row is `FAIL` here (it would remove the explicit hardened per-schema row and leave behavior dependent on global/effective defaults). Fail meaning: per-schema public default still grants runtime/PUBLIC access, or required per-schema hardening row is missing.

Explicit unintended-grantee check (postgres global/public default ACL rows that exist):

```sql
select pg_get_userbyid(d.defaclrole) as owner_role,
       case
         when d.defaclnamespace = 0 then 'global'
         else n.nspname
       end as scope,
       case d.defaclobjtype
         when 'r' then 'table'
         when 'S' then 'sequence'
         when 'f' then 'function'
         when 'T' then 'type'
         else d.defaclobjtype::text
       end as object_type,
       case when a.grantee = 0 then 'PUBLIC' else pg_get_userbyid(a.grantee) end as grantee,
       a.privilege_type
from pg_default_acl d
left join pg_namespace n on n.oid = d.defaclnamespace
left join lateral aclexplode(d.defaclacl) a on true
where d.defaclrole = 'postgres'::regrole
  and (d.defaclnamespace = 0 or n.nspname = 'public')
  and (a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated', 'service_role'))
order by scope, object_type, grantee, a.privilege_type;
```
Expected: zero rows. Fail meaning: an existing postgres global/per-schema-public default ACL row still grants a runtime role or PUBLIC.

Function PUBLIC EXECUTE hardening summary (explicit):

```sql
with global_row as (
  select d.defaclacl
  from pg_default_acl d
  where d.defaclrole = 'postgres'::regrole
    and d.defaclnamespace = 0
    and d.defaclobjtype = 'f'
),
public_row as (
  select d.defaclacl
  from pg_default_acl d
  join pg_namespace n on n.oid = d.defaclnamespace
  where d.defaclrole = 'postgres'::regrole
    and n.nspname = 'public'
    and d.defaclobjtype = 'f'
)
select case
         when not exists (select 1 from global_row) then 'FAIL_MISSING_GLOBAL_FUNCTION_ROW'
         when not exists (select 1 from public_row) then 'FAIL_MISSING_PUBLIC_FUNCTION_ROW'
         when exists (select 1 from global_row g where g.defaclacl is null) then 'FAIL_GLOBAL_FUNCTION_DEFACLACL_NULL'
         when exists (select 1 from public_row p where p.defaclacl is null) then 'FAIL_PUBLIC_SCHEMA_FUNCTION_DEFACLACL_NULL'
         when exists (
           select 1
           from global_row g
           left join lateral aclexplode(g.defaclacl) a on true
           where a.privilege_type = 'EXECUTE'
             and (a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated', 'service_role'))
         ) then 'FAIL_GLOBAL_FUNCTION_PUBLIC_OR_RUNTIME_EXECUTE'
         when exists (
           select 1
           from public_row p
           left join lateral aclexplode(p.defaclacl) a on true
           where a.privilege_type = 'EXECUTE'
             and (a.grantee = 0 or pg_get_userbyid(a.grantee) in ('anon', 'authenticated', 'service_role'))
         ) then 'FAIL_PUBLIC_SCHEMA_FUNCTION_PUBLIC_OR_RUNTIME_EXECUTE'
         else 'PASS'
       end as function_default_execute_hardening;
```
Expected: `PASS`. Fail meaning: global/per-schema public function default is missing or still grants EXECUTE to PUBLIC/anon/authenticated/service_role.

### 17.5 Catalog visibility checks (supporting)

```sql
select n.nspname as schema_name,
       c.relname as object_name,
       case c.relkind
         when 'r' then 'table'
         when 'p' then 'partitioned_table'
         when 'v' then 'view'
         when 'm' then 'materialized_view'
         when 'S' then 'sequence'
         else c.relkind::text
       end as object_kind,
       pg_get_userbyid(c.relowner) as owner_name
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname in ('public', 'private')
  and c.relkind in ('r', 'p', 'v', 'm', 'S')
order by n.nspname, object_kind, c.relname;
```
Expected: only intended objects exist. For local 0001, LOOPLY-created objects in `public`/`private` are expected to be owned by `postgres`; pre-existing Supabase-managed objects (if any) must be reviewed separately and are not claimed as LOOPLY-owned. Fail meaning: unexpected object or owner drift.

```sql
select n.nspname as schema_name,
       p.proname as function_name,
       pg_get_function_identity_arguments(p.oid) as identity_args,
       pg_get_userbyid(p.proowner) as owner_name,
       p.prosecdef as security_definer
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname in ('public', 'private')
order by n.nspname, p.proname, identity_args;
```
Expected: only intended functions exist; local LOOPLY-created functions are expected to be owned by `postgres`; SECURITY DEFINER functions require separate review (search_path, privileges, definer). Fail meaning: unexpected function/owner/security posture.

**Also required runtime (not read-only-catalog; later local disposable; not now):** real-JWT-role RLS negative tests; **two-session concurrency** (H1, self-leave ABBA, `join_community`, `set_community_member_*`, `community_member_guard`, `post_ownership_validate` vs cascade, poll/challenge, account-deletion race, `READ COMMITTED`/`FOR KEY_SHARE`, trigger order, `deadlock_detected` retry); `post_ownership_validate`; `complete_onboarding`; `is_18_plus` Feb-29/18th; `pg_catalog.lower` empty-path + concurrent-insert + index-match + ASCII/reserved + `username_taken`/`slug_taken`; grant review; disposable-function-per-owner; **no `DISABLE TRIGGER`.**

---

## 18. Rollback + recovery strategy (forward-only; `migration-plan.md` §5/§6)

- **Forward-only; no automatic down migrations; no `supabase db reset` in this task.** Failed transactional migration **rolled back by PostgreSQL**; a **successful** migration corrected by a **new forward migration**; corrective grant revokes; `NOT VALID`→validate later; expand/contract; no `DISABLE TRIGGER`; no destructive in 0001.
- **Deny-by-default intermediate:** RLS on before policies; revoke before grants; safe `"no access"`.
- **Backup/restore (not done):** trusted pre-migration dump + checksum + restore drill on disposable local; verify schema/row counts/RLS/ownership; `lock_timeout`/`statement_timeout`; no `CREATE INDEX CONCURRENTLY` in txn for large; no `ALTER TYPE` rewrite; no irreversible purge; no backup deleted; backups may retain; `supabase db reset` would wipe (explicit approval only; **not instructed**).
- **Recovery:** stop writes; last good; restore separate; verify; forward; **no Git history rewrite; no remote.**
- **Concurrency retry:** `READ COMMITTED` + lock + recheck; `deadlock_detected` retry by caller; **not `SERIALIZABLE`; not proven no-ABBA; no `DISABLE TRIGGER`.**

---

## 19. Outstanding implementation blockers (local decisions recorded; production/implementation remain)

1. **`<MIGRATION_OWNER_ROLE>`** — local 0001 resolved to `postgres`; production remains unbound/separate. The local binding is recorded, not inferred.
2. **`<OBJECT_CREATOR_ROLE_*>`** — local 0001 resolved to `postgres` only; production list remains unenumerated. Do not alter `supabase_admin`/`supabase_auth_admin` or other Supabase-managed defaults. Verify `pg_default_acl` global and `public` scopes, owners, `pg_auth_members`, `has_*_privilege`; repeat both revoke scopes.
3. **`<AUTH_TRIGGER_PRIVILEGED_ROLE>`** — local `postgres` has `TRIGGER` on `auth.users`, so no separate local role is required; actual `private.handle_new_user` trigger creation plus `CREATE TRIGGER`/`EXECUTE` remains unproven. Production remains separate.
4. **RESOLVED (Approved Strategy C): no `citext`, no `<CITEXT_SCHEMA>`.** `profiles.username`/`communities.slug` `text` + `(pg_catalog.lower(...))` + `pg_catalog.lower(...)=pg_catalog.lower(input)`; verify `pg_catalog.lower`, `pg_index`, `pg_opclass`, collation, `search_path=''`; **no `CREATE EXTENSION`; no `citext_ops`; `OPERATOR(schema.=)`.** Runtime tests not run.
5. **`<EXPOSED_SCHEMAS>`** `["public"]` verified config + `auto_expose_new_tables=false`, but **re-verify PostgREST + no `private` + no `anon` table after applying; `graphql*` not exposed; no `<CITEXT_SCHEMA>`.**
6. **Migration ordering reconciliation (H1) — RESOLVED.** §1.1: **`docs/architecture/migration-plan.md` numbering is authoritative; migration `0001` is FOUNDATION-ONLY (`extensions_and_private_schema`); NOT a consolidated `0001`; no renumbering; no new slots; this numbering decision is RESOLVED.** This document is design material, not an executable consolidated `0001`. **Default-ACL correction RESOLVED at design level:** both global and `postgres|public` revokes, including `service_role`, are required; application/verification remains pending. **Other blockers remain** (production owner/creator placeholders, applied revokes, `SECURITY DEFINER` inventory, concurrency, `scheduled_for`, retention/legal-hold, production, etc.). **Migration 0001 is not production-executable or authorized until production ownership, creator role, role/ACL, and CREATE preconditions are explicitly supplied and verified. The disposable local foundation apply does not satisfy production preconditions.**
7. **Grant/default-ACL revocation** — `PUBLIC`/`anon`/`authenticated`/`service_role`, `TRUNCATE`/`REFERENCES`/`TRIGGER`/`MAINTAIN`, `PUBLIC EXECUTE`, per-signature revoke, schema `CREATE` from all four roles on `public` and `private` (including `service_role` both schemas), `FORCE RLS`, `BYPASSRLS`≠`GRANT`, no `SET ROLE`, `pg_temp`, both global and `postgres|public` `pg_default_acl`, `pg_proc.proowner`, `pg_class.relowner`, `pg_auth_members`, `pg_has_role`... **not applied/verified; Supabase-managed untouched.**
8. **`pg_default_acl` local facts verified:** `global_default_acl_rows=0`; `postgres|public` tables grant `Dxtm` and sequences grant `w` to `anon`/`authenticated`/`service_role`; functions grant `postgres=X`; hard-wired function `PUBLIC EXECUTE` applies unless overridden. **Both global and `IN SCHEMA public` scopes must be revoked.** `api.auto_expose_new_tables=false` ≠ revoke.
9. **`SECURITY DEFINER` review inventory** not built; **trigger ordering, `FOR KEY SHARE`, cascade, `READ COMMITTED`, recheck, `community_member_guard` caller-identification, `profile_private_dob_guard` can't prove caller, no custom GUC, `service_role`/owner trusted, `FORCE RLS` not enough, `DISABLE TRIGGER`.** **Not runtime-tested.**
10. **Concurrency UNRESOLVED:** community locking, self-leave **ABBA**, `join_community`, `set_community_member_*`, `community_member_guard`, H1 anonymous/visibility, `moderate_post`, `post_ownership_validate`, `poll_*`, `challenge_*`, account-deletion; **two-session tests required.**
11. **`community_member_guard` UNRESOLVED IMPLEMENTATION BLOCKER** + no `repair_retained_left_role` + retained-left fail-closed + trusted maintenance; not client-facing proven.
12. **`scheduled_for` source/duration UNKNOWN; auto-scheduling BLOCKED; `scheduled_for` NULL; account-removal worker not implemented; no purge.**
13. **Retention/purge/legal hold:** provisional; no invented; **no irreversible purge; no `legal_hold`; no retention jobs; no backup/restore tested; no legal review.**
14. **Platform-moderator MFA before grant** operational; `mfa` disabled locally; no DB `aal` check; **hardware-backed not decided.**
15. **API rate limiting / bot protection** not in DB; not implemented; no invented thresholds; no CAPTCHA.
16. **`reports.details` / `moderation notes` PII** platform-only + no auto-scrub; redaction/retention legal.
17. **Anonymous residual** inference + `reports.details` + trusted platform moderator + no absolute anonymity; **no client ownership exposure** designed.
18. **Age assurance** self-declared DOB; 18+ server-side; **not legally sufficient; legal review; no provider.**
19. **No applied schema / no tests / no pgTAP / no `supabase test db` / no production / no remote / no `post_media` / no Realtime / no Storage / no `supabase_migrations`.**
20. **Local `pg_default_acl`, native runtime, `supabase.lock`, `experimental`, `pgdelta`, `api.tls=false`, `network_restrictions`, `local_smtp`, `studio`, `edge_runtime`, `auth` local defaults...** read-only local inspection completed; applied revokes still pending; production config separate; no local defaults to production; no secrets.
21. **Unresolved docs lists preserved** (`database-design.md` §10, `threat-model.md` §8, `migration-plan.md` §10 + §2.2 + §7; `rls-matrix.md` §7; `policy.md`). No silent resolution; no new security weakening; no production migration authorized.

---

## Source cross-references

`docs/product-spec.md`, `docs/architecture/overview.md`, `docs/architecture/database-design.md` (§1.4/§2/§3/§4/§5/§6/§7/§8/§9/§10/§11), `docs/architecture/database-relationships.md` (§2/§3/§4/§5/§6), `docs/architecture/migration-plan.md` (§1/§2 incl §2.0.1/§2.1/§2.2/0001–0017/§3/§4/§5/§6/§7/§8/§9/§10), `docs/security/policy.md`, `docs/security/rls-matrix.md` (§1/§2/§3/§4/§5/§6/§7), `docs/security/threat-model.md` (§1–§9), `docs/testing/strategy.md`, `supabase/config.jsonc`, completed **Database Architecture & Security Audit**, completed **Local PostgreSQL Preflight Audit**.

---

**Documentation correction applied (status reconciliation only).** Verified on disposable local stack `looply-mig0001-test` only (read-only inspection, `transaction_read_only = on`): `supabase_migrations.schema_migrations` records `20261210000000` (`looply_foundation`), `20261210000100` (`public_schema_usage_correction`), and `20261211000000` (`looply_identity_tables`) as applied; effective public/private schema permissions match the approved matrix (public USAGE/CREATE anon `false/false`, authenticated `true/false`, service_role `true/false`, postgres `true/true`; private only postgres `true/true`). Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Migration history and local inspection do not prove remote, staging, or production state. No hosted/production Supabase project linked/accessed/migrated. No production migration is authorized. No SQL, database, or Supabase lifecycle commands were run as part of this edit; UNKNOWN/BLOCKED remains where unverifiable.

**Public-schema USAGE correction:** Migration 0001 remains unchanged and does not revoke existing public-schema `USAGE` from `PUBLIC`/`anon`/`service_role` (it grants `USAGE` to `authenticated` only). Corrective migration `supabase/migrations/20261210000100_public_schema_usage_correction.sql` enforces the approved policy (`PUBLIC`/`anon` USAGE revoked; `authenticated`/`service_role` USAGE granted; `PUBLIC`/`anon`/`authenticated`/`service_role` CREATE revoked; `private` unchanged). On disposable local stack `looply-mig0001-test` only, both migrations are recorded as applied and the approved matrix was verified by read-only inspection (`transaction_read_only = on`). Migration history records applied migrations but does not prove remote/staging/production state; any non-local application requires separate explicit authorization.
