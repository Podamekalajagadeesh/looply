# LOOPLY Product Specification

## 1. Vision
Create a social platform where people can express ideas,
discover communities and participate in interesting discussions.

## 2. Audience
- Global audience
- Initial release restricted to adults aged 18+
- English initially
- Android first

## 3. Core experience (approved MVP freeze)
1. Opinions and discussions (text posts and comments)
2. Polls and voting (single-choice only; question and options may be edited
   before the first vote; the first vote permanently locks question and options
   even if votes are later withdrawn; `results_visibility` retains exactly
   `after_vote`, `after_close` and `always`, where `after_close` means early
   closure or deadline reached; individual voter identities are never revealed
   in results; multiple-choice polls are deferred)
3. User profiles
4. Communities (public discovery exposes only community name and slug; detailed
   description, avatar, cover, rules and member count are restricted to members
   and authorized moderators; no table-level `SELECT` grant exposes private
   columns, only explicit column-level grants; the separate
   `can_view_community_details` helper gates details while join validation
   (`can_join_community`) is independent, so eligible non-members can join
   without accessing private metadata)
5. Community memberships (community admins manage role transfers; no permanent
   creator privileges after losing the required role; community moderators
   cannot promote or unban themselves; community roles never grant platform
   moderator privileges; the last administrator cannot be deleted or removed
   without a safe transfer or archival procedure)
6. Creative challenges (private entries; creator privileges depend on current
   authorization, not historical creation; participation reactivation reuses
   the same row before `ends_at`; rejoining never bypasses bans or
   disqualification; all privileged transitions are audited; no anonymous
   challenge entries)
7. Comments and reactions
8. Content discovery (exact username and community-slug lookup only)
9. Notifications (polling only; Realtime disabled)
10. Optional anonymous posts in public communities only (requires an
    authenticated, onboarded, active account; not allowed in members-only
    communities; no anonymous comments, memberships or challenge entries)

### 3.1 Deferred from MVP
The following are explicitly deferred, not partially implemented: Daily Drops
(removed from core MVP), advanced or full-text search, media uploads and
storage, Realtime, public directories, username changes, edit history and edit
windows, multiple-choice polls, public challenge entries, anonymous comments,
anonymous memberships and anonymous challenge entries. Notifications remain
delivered through polling; no Realtime channel or publication is enabled; no
media storage infrastructure is created.

## 4. MVP exclusions
- Private messaging
- Live streaming
- Voice and video calls
- Payments
- Advertising
- AI-generated content features
- Image and video uploads and media storage infrastructure
- Realtime channels and publications
- Daily Drops

These can be evaluated in later releases.

## 5. Identity
Users must have authenticated accounts.
Anonymous publishing is a presentation option,
not an unauthenticated publishing system. It requires an authenticated,
onboarded and active account and is permitted only in public communities.
The platform must retain the internal account association
needed for moderation and abuse prevention.
**"Anonymous post" is different from Supabase anonymous authentication:**
anonymous posts are made by an *authenticated* user hiding authorship, and
Supabase anonymous sign-ins are disabled
(`supabase/config.jsonc` `auth.enable_anonymous_sign_ins = false`); unauthenticated
(`anon`-role) users have no table access. The client-facing key is the
**publishable key** (formerly "anon key"); **secret/service-role credentials
remain server-side**.
The launch audience is adults aged 18+. Date of birth is validated
server-side, but self-declared date of birth is not claimed to be legally
sufficient; public launch requires legal review of the age-assurance approach.
Platform moderator privileges require MFA before they are granted.

## 6. Safety
- Report content and users; reporter identity and raw report details are visible
  only to authorized platform moderators, and community moderators receive
  redacted queues; evidence is preserved securely and approved retention rules
  are applied
- Block users
- Content moderation
- Community moderation; community roles never grant platform privileges,
  community moderators cannot promote or unban themselves, no permanent creator
  privileges exist after losing the required role, community admins manage role
  transfers, and the last administrator cannot be deleted or removed without a
  safe transfer or archival procedure
- Platform moderator MFA is required before granting moderator privileges
- API-layer rate limiting and bot protection are required before launch
  (thresholds and providers are not decided by this specification; no CAPTCHA
  provider is invented)
- Spam prevention
- Clear community guidelines
- Member and follower directories remain private; aggregate counts follow
  explicit visibility rules
- Account deletion that anonymises retained authored content, removes both
  named and anonymous ownership records appropriately, and preserves database
  invariants
- Privacy controls; no irreversible purge until approved retention and external
  legal-hold procedures exist, all retention durations are provisional and not
  finalised without legal review, no retention period is invented, and no
  database legal-hold mechanism is invented

## 7. Product quality
- Responsive layouts
- Accessible controls
- Dark and light themes
- Loading, empty and error states
- Pagination
- Reliable session handling
- Clear user feedback
- Notifications delivered by polling, not Realtime

## 8. Launch criteria
All core features must work on real Android devices.
Critical security and privacy issues must be resolved.
Launch audience is adults aged 18+; date of birth is validated server-side, but
self-declared date of birth alone is not claimed to be legally sufficient; legal
review of the 18+ age-assurance approach must be complete before public launch.
No irreversible purge until approved retention and external legal-hold
procedures exist; all retention durations (including audit) remain provisional
until legal review; no retention period is invented.
API-layer rate limiting and bot protection must be operational.
Platform moderator MFA must be enforced before moderator privileges are granted.
Closed testing and release requirements must be satisfied.

**Architecture decisions are frozen at the planning level where specified. Local Supabase infrastructure exists (native-runtime stack, Supabase CLI 3.5.0, PostgreSQL 17.12, `supabase/config.jsonc`, no remote project). On disposable local stack `looply-mig0001-test` only, migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded as applied and the approved public/private schema permission matrix was verified by read-only inspection (`transaction_read_only = on`). Migration history and local inspection do not prove remote, staging, or production state. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.**
