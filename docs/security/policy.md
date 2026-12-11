# LOOPLY Security and Privacy Requirements

1. Authentication required for publishing.
2. RLS enabled for exposed database tables.
3. Users may modify only authorized records.
4. Private account information must not be publicly exposed.
5. Database schema privileges follow least privilege. Approved policy (and verified on disposable local stack `looply-mig0001-test` only, read-only inspection, `transaction_read_only = on`): `public` schema USAGE is revoked from `PUBLIC`/`anon` and granted to `authenticated`/`service_role`; `public` schema CREATE is revoked from `PUBLIC`/`anon`/`authenticated`/`service_role`; `private` schema remains inaccessible to client/runtime public roles (no USAGE/CREATE). Migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded in `supabase_migrations.schema_migrations` on that local stack. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Migration history and local inspection do not prove remote, staging, or production state. No remote/staging/production verification or application is claimed.

   Verified effective matrix (`looply-mig0001-test`): `anon` public/private USAGE+CREATE = false/false/false/false; `authenticated` = true/false/false/false; `service_role` = true/false/false/false; `postgres` = true/true/true/true.
6. Anonymous posts must retain internal ownership. Anonymous posts are allowed
   in public communities only; not allowed in members-only communities; require
   an authenticated, onboarded, active account; no anonymous comments,
   memberships or challenge entries. The true owner is kept in private ownership
   tables (`post_authors` / `anonymous_post_owners`) restricted to authorized
   platform moderation.
7. Users can report and block accounts.
   Block rows remain during suspension, ban, and other temporary account-state changes. The blocker may manually unblock at any time. Actual account deletion also removes the corresponding block rows through FK cascades. Block insertion removes
   follow edges and relevant notifications between accounts (block-action cleanup; not
   account-ban behavior).
8. Moderators have restricted, auditable permissions.
9. Rate limits and abuse prevention are required. API-layer rate limiting and
   bot protection are required before launch; no thresholds are invented and no
   CAPTCHA provider is chosen. Member and follower directories remain private;
   aggregate counts follow explicit visibility rules. Follow rows remain stored
   during suspension/ban (ban does not delete follow edges); participant follow-list
   reads and public follower/following counts hide relationships while either
   participant is inactive; retained relationships may become visible again when both
   participants are eligible. Feed-post visibility is governed by separate
   content-visibility/moderation rules, not by follow-row retention.
10. Secrets must remain outside client-side code.
11. Account deletion must cover associated personal data according to applicable
    retention requirements. Account deletion anonymises retained authored
    content; both named and anonymous ownership records are removed
    appropriately; database invariants are preserved; no irreversible purge
    until approved retention and external legal-hold procedures exist; no
    retention duration is finalised without legal review; no retention period is
    invented; no database legal-hold mechanism is invented.
12. Collect only data necessary for product operation.
13. No unauthorized tracking or data sharing.
14. Security tests are required before public launch.
15. Community visibility: public discovery exposes only community name and slug;
    no table-level `SELECT` grant exposes private columns; only explicit
    column-level grants; detailed description, avatar, cover, rules and member
    count are restricted to members and authorized moderators; the separate
    `can_view_community_details` helper gates details; join validation
    (`can_join_community`) is independent; eligible non-members can join without
    accessing private metadata.
16. Community administration: no permanent creator privileges after losing the
    required role; community admins manage role transfers; the last administrator
    cannot be deleted or removed without a safe transfer or archival procedure;
    community moderators cannot promote or unban themselves; community roles
    never grant platform moderator privileges.
17. Reports and moderation: reporter identity and raw report details are
    restricted to authorized platform moderators; community moderators receive
    redacted queues; evidence is preserved securely; approved retention rules
    are applied; platform moderator MFA is required before granting moderator
    privileges.
18. Launch audience is adults aged 18+; date of birth is validated server-side;
    self-declared date of birth alone is not claimed to be legally sufficient;
    public launch requires legal review of the age-assurance approach.
19. Notifications are delivered by polling; no Realtime channel or publication
    is enabled for the MVP; no media storage infrastructure is created; media
    uploads are deferred.

Detailed privacy policy, terms of service and moderation
procedures must be prepared before public release.

**Architecture decisions are frozen at the planning level where specified. Local Supabase infrastructure exists (native-runtime stack, Supabase CLI 3.5.0, PostgreSQL 17.12, `supabase/config.jsonc`, no remote project). On disposable local stack `looply-mig0001-test` only, migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded as applied and the approved public/private schema permission matrix was verified by read-only inspection (`transaction_read_only = on`). Migration history and local inspection do not prove remote, staging, or production state. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.**
