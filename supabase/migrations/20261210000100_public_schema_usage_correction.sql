-- LOOPLY corrective migration: public schema USAGE/CREATE correction
-- Status: This migration SQL exists. It corrects public-schema USAGE/CREATE policy only.
-- Migration 0001 remains unchanged. Neither this migration nor Migration 0001 is confirmed
-- applied to the current inspected local database. No hosted or production database has
-- been migrated. The permission policy is approved but not yet applied.
-- Migration application requires separate explicit authorization.
--
-- Approved policy (public schema only):
--   PUBLIC:        USAGE REVOKE, CREATE REVOKE
--   anon:          USAGE REVOKE, CREATE REVOKE
--   authenticated: USAGE GRANT,  CREATE REVOKE
--   service_role:  USAGE GRANT,  CREATE REVOKE
--
-- Rationale:
--   - Removes reliance on inherited PUBLIC USAGE; makes schema USAGE explicit/minimal.
--   - authenticated and service_role retain schema USAGE for approved server/RPC access paths.
--   - anon has no public-schema USAGE.
--   - No CREATE on public for PUBLIC/anon/authenticated/service_role.
--   - private schema is not modified by this migration and must remain inaccessible to client roles.
--
-- Scope limits:
--   - Only public-schema USAGE/CREATE privileges are changed.
--   - No table/sequence/function/default privileges are changed.
--   - No private schema privileges are changed.
--   - No ownership transfer, no SET ROLE, no role creation/alteration.

-- Revoke public-schema USAGE from PUBLIC and anon (explicit; do not rely on inherited PUBLIC grants).
revoke usage on schema public from PUBLIC;
revoke usage on schema public from anon;

-- Ensure authenticated and service_role have public-schema USAGE (approved).
grant usage on schema public to authenticated;
grant usage on schema public to service_role;

-- Revoke public-schema CREATE from all listed roles (no CREATE for runtime/client/public roles).
revoke create on schema public from PUBLIC;
revoke create on schema public from anon;
revoke create on schema public from authenticated;
revoke create on schema public from service_role;
