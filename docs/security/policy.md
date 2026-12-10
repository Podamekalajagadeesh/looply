# LOOPLY Security and Privacy Requirements

1. Authentication required for publishing.
2. RLS enabled for exposed database tables.
3. Users may modify only authorized records.
4. Private account information must not be publicly exposed.
5. Anonymous posts must retain internal ownership. Anonymous posts are allowed
   in public communities only; not allowed in members-only communities; require
   an authenticated, onboarded, active account; no anonymous comments,
   memberships or challenge entries. The true owner is kept in private ownership
   tables (`post_authors` / `anonymous_post_owners`) restricted to authorized
   platform moderation.
6. Users can report and block accounts.
7. Moderators have restricted, auditable permissions.
8. Rate limits and abuse prevention are required. API-layer rate limiting and
   bot protection are required before launch; no thresholds are invented and no
   CAPTCHA provider is chosen. Member and follower directories remain private;
   aggregate counts follow explicit visibility rules.
9. Secrets must remain outside client-side code.
10. Account deletion must cover associated personal data according to applicable
    retention requirements. Account deletion anonymises retained authored
    content; both named and anonymous ownership records are removed
    appropriately; database invariants are preserved; no irreversible purge
    until approved retention and external legal-hold procedures exist; no
    retention duration is finalised without legal review; no retention period is
    invented; no database legal-hold mechanism is invented.
11. Collect only data necessary for product operation.
12. No unauthorized tracking or data sharing.
13. Security tests are required before public launch.
14. Community visibility: public discovery exposes only community name and slug;
    no table-level `SELECT` grant exposes private columns; only explicit
    column-level grants; detailed description, avatar, cover, rules and member
    count are restricted to members and authorized moderators; the separate
    `can_view_community_details` helper gates details; join validation
    (`can_join_community`) is independent; eligible non-members can join without
    accessing private metadata.
15. Community administration: no permanent creator privileges after losing the
    required role; community admins manage role transfers; the last administrator
    cannot be deleted or removed without a safe transfer or archival procedure;
    community moderators cannot promote or unban themselves; community roles
    never grant platform moderator privileges.
16. Reports and moderation: reporter identity and raw report details are
    restricted to authorized platform moderators; community moderators receive
    redacted queues; evidence is preserved securely; approved retention rules
    are applied; platform moderator MFA is required before granting moderator
    privileges.
17. Launch audience is adults aged 18+; date of birth is validated server-side;
    self-declared date of birth alone is not claimed to be legally sufficient;
    public launch requires legal review of the age-assurance approach.
18. Notifications are delivered by polling; no Realtime channel or publication
    is enabled for the MVP; no media storage infrastructure is created; media
    uploads are deferred.

Detailed privacy policy, terms of service and moderation
procedures must be prepared before public release.

**Architecture decisions are frozen at the planning level where specified. Local Supabase infrastructure exists (native-runtime stack, Supabase CLI 3.5.0, PostgreSQL 17.12, `supabase/config.jsonc`, no remote project). Migration `20261210000000_looply_foundation.sql` exists and was applied to a disposable local Supabase test stack only. No application tables, application RLS policies, or application-level database migrations have been implemented or verified. No hosted or production Supabase project has been linked, accessed, or migrated. Local foundation migration verification does not constitute production approval.**
