# LOOPLY Threat Model

Status: design-stage threat model. No application security control described here
has been implemented, tested, or independently audited. This document identifies
risks and intended mitigations for the database and Supabase architecture. A
**local** Supabase stack (native runtime, PostgreSQL 17.12,
`supabase/config.jsonc`, no remote project) has been started and verified for
disposable local use only.

**Verified local migration baseline (disposable local stack `looply-mig0001-test` only; read-only inspection, `transaction_read_only = on`; not remote/staging/production):** `supabase_migrations.schema_migrations` records `20261210000000` (`looply_foundation`), `20261210000100` (`public_schema_usage_correction`), and `20261211000000` (`looply_identity_tables`) as applied. Effective schema permissions verified: public USAGE/CREATE = anon `false/false`, authenticated `true/false`, service_role `true/false`, postgres `true/true`; private USAGE/CREATE = anon/authenticated/service_role `false/false`, postgres `true/true`. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Migration history and local inspection do not prove remote, staging, or production state. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.

**Historical audit (2026-12-10, separate inspected local database/state; identity not established):** a read-only audit found expected foundation effects absent in that inspected database (`private` schema and `private.set_updated_at()` not found; expected postgres default-privilege restrictions not found; `supabase_migrations.schema_migrations` not observed). That observation is historical and does not describe the verified `looply-mig0001-test` state above.

Foundation-level privilege restrictions described by Migration 0001/00100 are verified only on `looply-mig0001-test` as stated above. Application security controls in this document remain design-only (no application RLS policies, application grants, application RPCs, application triggers, or runtime application security verification). No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.

Related documents:

- [Database design](../architecture/database-design.md)
- [RLS matrix](./rls-matrix.md)
- [Migration plan](../architecture/migration-plan.md)

## 1. Scope

In scope:

- Supabase Auth identity and JWT handling as it affects database access.
- PostgreSQL schema, constraints, triggers, functions and Row Level Security.
- Anonymous post authorship.
- Profiles, private profile data, follows, blocks and notifications.
- Communities, community roles and community moderation.
- Posts, comments, reactions, polls, votes and challenges.
- Reports, moderation actions and account deletion.
- Future media metadata and storage boundaries.
- Supabase Realtime and PostgREST exposure where they affect data access.

Out of scope for this document:

- Android application code, Expo configuration and device security.
- Payment, advertising, messaging, live streaming and video calling.
- Legal advice, privacy policy drafting and regulatory classification.
- Infrastructure beyond the Supabase free tier.
- Third-party analytics, crash reporting or push providers.

## 2. Assets

| Asset | Why it matters |
| --- | --- |
| Anonymous post ownership (`anonymous_post_owners`) | Disclosure can cause harassment, retaliation or loss of trust; retained for internal moderation and abuse investigation. |
| Named-post vault ownership (`post_authors`) | Disclosure to unauthorized roles breaks the same anonymity boundary. |
| Date of birth and onboarding data | Sensitive personal data; age assurance evidence. |
| Account state and suspension history | Abuse investigation and user fairness. |
| Reporter identity | Retaliation risk if disclosed to the reported user or hostile community moderators. |
| Moderation notes and actions | Integrity of safety decisions and audit. |
| Platform roles | Compromise enables mass data access and abuse. |
| Community roles | Compromise enables community takeover and member abuse. |
| Private messages | Out of scope; must not be added accidentally. |
| Auth tokens and service-role key | Direct path to data if leaked. |
| Poll votes | Manipulation and privacy. |
| Notifications | Spam, harassment and anonymous-author inference. |
| Account deletion state | Legal and user-trust consequences. |
| Backups and dumps | Copies of all of the above. |

## 3. Actors

| Actor | Capability |
| --- | --- |
| Unauthenticated internet user | Has the publishable key (formerly "anon key"; CLI prints `Publishable`; intended for client use, no table access), can call Auth endpoints and any accidentally exposed API. Separate from Supabase anonymous authentication (`auth.enable_anonymous_sign_ins=false`) and from "anonymous posts" by authenticated users. |
| Ordinary authenticated user | Has a valid JWT and can call PostgREST/RPCs subject to RLS. |
| Malicious authenticated user | Attempts IDOR, spam, ban evasion, impersonation, scraping and report abuse. |
| Coordinated attacker | Controls many accounts or devices; attempts poll manipulation, spam and harassment. |
| Community moderator | Trusted with community content, not with platform data or anonymous authorship. |
| Community admin | Trusted with community roles and rules. |
| Platform moderator | Trusted with reports, moderation actions and audited anonymous-author resolution. |
| Compromised moderator account | Has legitimate authority but malicious intent or is controlled by an attacker. |
| Compromised server or leaked service-role key | Bypasses RLS entirely. |
| Insider with database access | Can read everything; outside the RLS boundary. |
| Automated bot | Attempts registration, spam, scraping, voting and reporting at scale. |

## 4. Trust boundaries

1. **Mobile client to Supabase API.** The client is untrusted. It holds the anon
   key and a user JWT. It must never hold the service-role key.
2. **PostgREST to PostgreSQL.** RLS, grants and column privileges enforce access.
   PostgREST schema exposure must include only `public`, not `private`.
3. **Security-definer functions.** These cross the RLS boundary. They are the
   highest-risk database code and require explicit authority checks.
4. **Database to Storage.** Future media buckets are private; access requires
   signed URLs or storage policies. Storage is not enabled in the MVP.
5. **Database to Realtime.** Realtime is disabled in the MVP and has not been
   enabled, configured or tested, so no protection is claimed for it. If it is
   separately approved, postgres-change RLS behavior, publication membership and
   broadcast/presence authorization must all be verified before enablement; the
   current design only sets the review requirements.
6. **Application servers and Edge Functions.** They may hold the service-role
   key. Their input validation and JWT verification are trusted boundaries.
7. **Backups and exports.** Encryption, access control and retention are outside
   the database but part of the risk surface.

## 5. Threat summary

Ratings are qualitative: likelihood and impact are Low, Medium or High. "Status"
describes the design, not a tested control.

| # | Threat | Likelihood | Impact | Intended mitigation | Residual risk |
| --- | --- | --- | --- | --- | --- |
| T1 | Named or anonymous post ownership disclosed through a table, view, RPC, notification, Realtime event or error message. | Medium | High | Anonymous owner stored only in `anonymous_post_owners` with no client policy or grant; named owner only in `post_authors`; null display author for anonymous posts; no public joins; two platform-only audited resolution RPCs with uniform errors; RLS and leakage tests. | Content/style inference and platform-moderator misuse remain possible; audited resolution deters but does not prevent misuse. |
| T2 | IDOR: a user reads or modifies another user's row by guessing a UUID. | High | High | RLS on every table; `private.can_view_profile` and boolean-only visibility helpers; uniform errors for every RPC accepting a user-supplied id; ownership checks in RPCs; UUIDs; column grants; cross-user tests. | A missed policy or helper bug could expose data. |
| T3 | RLS bypass through a security-definer function with an unsafe `search_path`, missing authority check or default `PUBLIC` execute. | Medium | High | `private` schema; pinned empty `search_path`; actor derived from `auth.uid()`; revoke execute from `PUBLIC`, `anon`, `authenticated` and `service_role`; explicit grants; code review; direct function tests. | A single flawed function can defeat RLS. |
| T4 | Service-role key leaked in the mobile bundle, Git, logs or an error response. | Medium | Critical | Server-only environment; no service key in Expo; secret scanning; least-privilege Edge Functions; rotation plan. | Any leak gives full database access until rotation. |
| T5 | Default Supabase grants, schema `CREATE` or an exposed view bypass RLS. | Medium | High | Revoke existing table, sequence and function grants from `PUBLIC`, `anon`, `authenticated` and `service_role`; revoke schema `CREATE` on `public` and `private` from `PUBLIC`, `anon`, `authenticated` and `service_role` (verify `service_role` on both); set both global and `IN SCHEMA public` `ALTER DEFAULT PRIVILEGES FOR ROLE` revokes for every LOOPLY object-owner/creator role; explicit grants; `security_invoker` views; no `USING (true)`; schema-wide existing-object revokes only after verified empty/approved-LOOPLY-only schema (otherwise scoped). | Misconfiguration during a future migration or an unconfigured object owner; production schema contents/ownership and the broad-revoke precondition remain unverified. |
| T6 | Moderator privilege escalation: a user grants themselves a platform or community role. | Medium | High | `user_roles` has no client writes; community role/status changes go through audited RPCs; no direct manager `UPDATE`/`DELETE`; last-admin guard; tests. | Compromised legitimate moderator account. |
| T7 | Community takeover through role manipulation or last-admin removal. | Medium | High | Admin-only role changes; trigger prevents removing/demoting the last admin; the only exception is a parent-community hard-delete cascade after the community row is gone; audit actions and snapshots. | Social engineering and account compromise. |
| T8 | Spam posts, comments, reports and notifications. | High | Medium | Length limits, uniqueness, report deduplication, notification insert denial, rate limits at API/Edge layer, moderation. | No rate-limit implementation exists yet. |
| T9 | Automated bot registration and abuse. | High | Medium | Email verification, CAPTCHA/device attestation decision pending, rate limits, account-age signals, moderation. | No bot-detection control is implemented or decided. |
| T10 | Duplicate votes or reactions. | Medium | Medium | RPC-only poll writes; `(poll_id, user_id)` primary key; one reaction per user/target unique indexes; closed-poll check repeated under the poll row lock. | Sybil accounts can still vote once each. |
| T11 | Poll manipulation through many accounts. | High | Medium | One vote per account; account age/verification signals; anomaly monitoring; moderation. | No strong identity or device binding. |
| T12 | Malicious content: harassment, hate, sexual content, self-harm, misinformation. | High | High | Plain text only; length limits; reports; community and platform moderation; audit; account suspension. | No automated classifier is in scope; human capacity unknown. |
| T13 | Impersonation of LOOPLY staff or moderators. | Medium | High | Reserved usernames/prefixes; no client-writable staff flag; platform roles private; official badge derived from `user_roles`; report reason `impersonation`. | Display-name text can still claim authority; moderation response required. |
| T14 | Block bypass through anonymous posts, new accounts or community co-membership. | Medium | Medium | Mutual block helper for non-anonymous content; follows and notifications removed; community content filtered. | Anonymous posts remain visible by design; new accounts can reappear. |
| T15 | Report abuse or retaliation: false reports or reporter identity disclosure. | Medium | Medium | Duplicate active report prevention; reporter-only read; platform-only full access; community queue omits reporter identity and free-text `details`; `resolve_report` does not return them; moderation review. | A malicious platform moderator can still see identity and free text; PII is not automatically scrubbed. |
| T16 | Incomplete account deletion leaves personal data or breaks community integrity. | Medium | High | provisional deletion workflow (scheduling duration not finalised; no invented retention period); cascades and `SET NULL`; deletion of both named vault rows and anonymous-owner rows with the account; deletion job; last-admin guard; provisional minimal request row with no profile FK; provisional retention policy; no irreversible purge until approved retention and external legal-hold procedures exist. | Backups, legal holds and failed jobs can retain data. |
| T17 | Personal data retained longer than necessary. | Medium | High | Provisional retention table; minimal collection; private tables; no invented retention period; no irreversible purge until approved retention and external legal-hold procedures exist; legal review pending. | No retention jobs or privacy policy exist yet; no purge schedule is asserted. |
| T18 | Age assurance failure allows minors to register. | Medium | High | Date of birth check and server-side 18+ validation; onboarding block. | Self-declared date of birth is weak; stronger assurance undecided. |
| T19 | Enumeration of users, reports, notifications or anonymous posts through timing or error differences, including RPCs given hidden/nonexistent ids. | Medium | Medium | `can_view_profile`/`can_view_post`/`can_view_comment` boolean decisions; one uniform error per RPC family for hidden, private, inaccessible and nonexistent targets; uniform RLS behaviour; generic errors; rate limits; no direct count leaks. | Timing side channels are not fully eliminated; rate limits are not implemented. |
| T20 | Storage leak when media is enabled later. | Medium | High | `post_media` disabled; future private bucket; signed URLs; storage RLS; malware scanning. | Not implemented; future review required. |
| T21 | Realtime leak of private rows or post ownership. | Low | High | Realtime disabled in the MVP; before enabling, RLS review, no publication of `post_authors` or `anonymous_post_owners`, private channels and event-filter review. | Realtime not enabled or tested. |
| T22 | SQL injection through RPC parameters or dynamic SQL. | Low | High | Static SQL; parameterized queries; no dynamic SQL; pinned `search_path`; validated inputs. | Future code could introduce dynamic SQL. |
| T23 | JWT confusion or role spoofing. | Low | High | Supabase Auth signing; server verifies JWT; no client-supplied role claims trusted; service role server-only. | Auth configuration and key rotation must be reviewed. |
| T24 | Backup or dump exposure. | Medium | Critical | Encrypted storage; access control; no backups in Git; retention and deletion; restore drills. | Free-tier backup capability is limited and must be verified. |
| T25 | Poll race: a first vote and an option edit or close interleave and commit against inconsistent state. | Medium | Medium | All existing-poll mutations lock the `polls` row; write-once `first_vote_at`; closure re-checked with `clock_timestamp()` after the lock; consistent lock order; `BEFORE INSERT` marker trigger takes the poll lock and checks duplicates; immutable marker and `poll_options.poll_id`; column-specific trigger defence; non-raising parent-cascade branch. | Votes on a hot poll serialize; two-session tests are still required. |
| T26 | Incomplete profile leaks a placeholder identity or creates content before onboarding. | Medium | Medium | Nullable username/display; partial unique index; paired-null check; incomplete profiles are non-discoverable and blocked from social writes; atomic `complete_onboarding`. | A future migration could weaken the check; tests are required. |
| T27 | Members-only community metadata is exposed to non-members, or join validation becomes a metadata oracle. | Medium | Medium | **Approved visibility:** public discovery exposes only `name` + `slug`; no table-level `SELECT` on `communities`; explicit column-level `SELECT (name, slug)`; detailed metadata/rules/member count require `can_view_community_details`; definer-backed `private.can_join_community` returns a boolean only so an eligible non-member can join without public `SELECT` on private metadata; `can_view_community_details` is separate and independent; `can_view_community` implements the approved content rule. | Join helper must be reviewed for abuse; rate limiting is a separate API-layer control. |
| T28 | Retention of deletion/compliance evidence becomes a re-identification or over-retention channel. | Medium | High | `account_deletion_requests` stores only an opaque UUID, status and timestamps for a provisional window; no invented retention period; no FK to profiles; no username/email/DOB/content; the external legal-hold procedure must be approved; no irreversible purge until approved retention and external legal-hold procedures exist; no database hold flag is invented. | UUID linkage and backups may still permit re-identification; legal review is pending. |
| T29 | Challenge race: a join/submit/withdraw/reactivate commits against a challenge cancelled or ended concurrently, or rejoin bypasses a ban. | Medium | Medium | Every challenge write locks the `challenges` row, re-reads `clock_timestamp()` after the lock and rejects at/after `ends_at`; one participation row per user/challenge; withdrawal/reactivation reuse it; `challenge_participation_guard` + `reactivate_challenge_participation` recheck active community membership and ban state under the challenge lock; manager-only disqualification/restore with audit; two-session tests planned. | Serialization per challenge; tests not run; a compromised object owner can bypass the design. |
| T30 | `pg_catalog.lower`/functional-index misresolution under a pinned empty `search_path` breaks case-insensitive uniqueness or lookup, or creates an existence oracle through errors. | Medium | Medium | **Approved Strategy C, no `citext`:** `profiles.username`/`communities.slug` `text`; `(pg_catalog.lower(column))` functional unique; `pg_catalog.lower(column)=pg_catalog.lower(input)` matching index; **schema-qualified `pg_catalog.lower`, `search_path=''`, `pg_catalog`, no `pg_temp`, no `citext`, no `extensions.lower`/`extensions.=`, no `OPERATOR(schema.=)`.** `pg_index`/`pg_opclass`/`COLLATION` verify; empty-path + case-variant-duplicate + concurrent-insert + index-match + ASCII/reserved tests (database design §11). | `pg_catalog.lower` semantics + collation verified; applied/testing not run. |
| T31 | Migration-0001 role/privilege misconfiguration leaves default `PUBLIC` execute grants or an unauthorized `auth.users` trigger creator. | Medium | High | Explicit local 0001 owner/creator decision (`postgres`); production ownership/creator remains separate and unapproved; both global and per-schema default revokes for every creator role; schema `CREATE`/`USAGE` checks including `service_role`; `set_updated_at()` and `handle_new_user()` ownership/privilege specs; pre-migration inspection checklist (migration plan §2.2). | Production values remain unsupplied; 0001 not executable; local read-only preflight completed but no applied verification. |
| T32 | **Anonymous post in a members-only community via concurrent race (H1).** A `public→members_only` visibility change commits while an anonymous post is being created in the same community, or a live anonymous post is restored/kept while visibility becomes `members_only`, producing anonymous-in-members-only. | Medium | High | Anonymous posts are allowed only in `visibility='public'` communities (not members-only, not global); `posts_anonymous_community_guard` re-checks `private.community_allows_anonymous` under the community-row lock; documented `BEFORE UPDATE OF visibility` trigger `community_visibility_anonymous_guard` on `communities` rejects `public→members_only` when a live anonymous post exists; anonymous-post creation and visibility changes serialize on the same `communities` `FOR UPDATE` lock with order `communities` -> `posts` -> `community_members`; live anonymous post = `is_anonymous=true AND deleted_at IS NULL AND status <> 'deleted'`; soft-deleted excluded; `hidden`/`removed` moderated anonymous posts still block; `moderate_post` `removed→published` restoration re-checks; deleted-author anonymous posts remain live; uniform `anonymous_community_not_allowed`. | Two concurrent two-session test scenarios documented (not executed); `is_anonymous`/`community_id` immutable after insert; no runtime test run. |

## 6. Detailed analysis of priority threats

### 6.1 Anonymous identity disclosure (T1)

**Attack paths considered:**

1. Querying `posts.author_id` for an anonymous post.
2. Querying `anonymous_post_owners` or `post_authors` directly.
3. Using a public view, search/community endpoint or RPC that joins either
   ownership table.
4. Inferring the owner from a notification, reaction, comment, Realtime event,
   error message or feed ordering.
5. A community moderator using moderation tools to resolve the owner.
6. A platform moderator abusing audited access.
7. Correlating a block with the disappearance of an anonymous post.

**Design controls:**

- `posts.author_id` is null for anonymous posts. The feed view selects only this
  column and joins neither ownership table.
- Anonymous owners are stored only in `anonymous_post_owners`, which has RLS
  enabled and no client policy or grant. `private.owns_post` can check ownership
  through either private table but returns a boolean only; the owner edits and
  soft-deletes through `manage_anonymous_post`, which returns no owner id.
- Named-post authors are stored only in `post_authors`, with no client read
  policy. There is no platform-moderator `SELECT` policy on either table.
- Platform moderators use `moderation_resolve_post_author` for named posts or
  `moderation_resolve_anonymous_post_author` for anonymous posts. Both require a
  reason, insert the append-only `resolve_post_author` audit row in the same
  transaction before returning, roll back on audit failure and return the same
  uniform error on every other failure case.
- Community moderators can remove either post type without learning its owner.
- Notification payloads never carry an owner id; Realtime publications exclude
  both ownership tables; error messages do not distinguish missing from
  unauthorized posts.
- Anonymous posts are excluded from following feeds to prevent follower
  inference.
- Blocking does not hide anonymous posts, because disappearance would be an
  authorship oracle. This is an accepted trade-off.

**Residual risk:** content, writing style, timing, community membership,
self-replies and screenshots can reveal authorship. A malicious platform
moderator can still resolve authors. The audit trail detects but does not prevent
misuse. The client should warn users that anonymity is not absolute.

### 6.2 Unauthorized data access and IDOR (T2, T3, T5)

**Attack paths:**

- Direct PostgREST table access with another user's UUID.
- Updating a row by id without an ownership predicate.
- Calling an RPC that accepts an actor id or does not check target ownership.
- Reading a view that runs as its owner and bypasses RLS.
- Exploiting a security-definer helper that accepts a user id and returns data.
- Using default grants that were never revoked.

**Design controls:**

- RLS on every table, including tables not intended for direct client use.
- Explicit revoke of existing table, sequence and function grants from `PUBLIC`,
  `anon`, `authenticated` and `service_role`, plus schema `CREATE` from those
  roles on `public` and `private`.
- Both global and `IN SCHEMA public` `ALTER DEFAULT PRIVILEGES FOR ROLE` revokes
  for tables, sequences and functions, repeated for every confirmed LOOPLY
  object-creator role. Local Migration 0001 uses `postgres`; production ownership
  is separate and unapproved.
- Per-schema defaults are additive to global defaults. Both scopes are required:
  a global revoke does not remove existing `postgres|public` grants, and a
  per-schema revoke cannot cancel a global grant.
- A role that is not configured retains the built-in defaults; any global
  defaults already configured for it also apply. Object owners are audited and
  runtime roles, including `service_role`, have no schema `CREATE`.
- Schema-wide existing-object revokes require a verified empty or approved
  LOOPLY-only target schema; otherwise revoke only confirmed LOOPLY-owned
  objects. The local preflight recorded no LOOPLY tables in `public`; that is not
  a production guarantee.
- No `anon` table access.
- `security_invoker` views.
- Helper functions in a non-exposed `private` schema, pinned `search_path`, no
  arbitrary actor parameter.
- Public RPCs derive the actor from `auth.uid()` and validate target visibility.
- Public RPCs are granted to `authenticated` only after explicit per-signature
  revokes. Trigger and locking functions have no client execute grant.
- Trigger firing is engine-driven and does not check client execute; revoking
  execute does not disable triggers.
- `private.can_view_profile` is the single boolean visibility decision for user
  targets; `private.can_view_post` and `private.can_view_comment` serve content
  lookups. They return no data, owner id or denial reason.
- `get_follow_counts`, `create_report`, post/comment lookups and every other RPC
  accepting a user-supplied id map hidden, private, inaccessible and nonexistent
  targets to one stable error per RPC family.
- Column-level grants for update operations.
- Cross-user tests planned for every sensitive table, including suspended and
  deleted targets and random UUIDs.

**Residual risk:** one missing policy, one unsafe function or one default grant
can expose data. RLS must be tested with real JWT roles, not as the table owner
or service role.

### 6.3 Moderator privilege escalation (T6, T7)

**Attack paths:**

- A user inserts a row into `user_roles`.
- A community member updates their own `community_members.role`.
- A community moderator promotes themselves to admin or directly changes another
  member's row.
- A community admin grants platform authority.
- The last admin is removed, leaving the community unmanageable.
- A moderator modifies or deletes audit records.

**Design controls:**

- `user_roles` has no client write policy and no client insert/update/delete
  grant.
- There is no client manager `UPDATE`/`DELETE` policy on `community_members`.
  Role and status changes use audited RPCs; self-leave is a direct self-delete.
- Community role changes require an admin; a trigger rejects self-promotion and
  non-admin role changes.
- The last active admin cannot be demoted, removed or leave. A parent-community
  hard-delete cascade is permitted only when the community row no longer exists.
- Community admins cannot write `user_roles`.
- `moderation_actions` is append-only with no client update or delete; the only
  permitted UPDATEs are FK-driven null transitions of `community_id`, `actor_id`,
  `report_id` and `reverses_action_id`, each with all other columns and community
  snapshots unchanged.
- Platform-only RPCs check `private.is_platform_moderator()`.
- Anonymous author resolution is platform-only and audited.

**Residual risk:** a compromised legitimate moderator account has real authority.
Platform moderator MFA is required before granting moderator privileges; session
revocation, anomaly detection and periodic access review are operational
requirements not covered by the database design.

### 6.4 Spam, bots and duplicate engagement (T8, T9, T10, T11)

**Attack paths:**

- Rapid post/comment/report creation.
- Repeated reactions or votes from one account.
- Many accounts voting in a poll.
- Fake reports against a target.
- Notification forgery.
- Scraping public profiles and content.

**Design controls:**

- Unique constraints prevent duplicate reactions, votes, memberships,
  participations and active reports.
- Clients cannot write `poll_votes` directly. `cast_poll_vote`,
  `change_poll_vote` and `withdraw_poll_vote` are the only write paths.
- Closed polls reject votes after `closes_at`, and the vote RPC re-checks closure
  with `clock_timestamp()` after locking the poll row.
- A duplicate vote is rejected by the `(poll_id, user_id)` primary key and mapped
  to a stable `already_voted` error.
- Poll votes, option edits and closure serialize on the poll row, so a vote
  cannot commit against options that were edited concurrently.
- Clients cannot insert notifications.
- Length limits cap payload size.
- Reports are deduplicated per reporter and target while active.
- Aggregate RPCs limit scraping of individual reactions and votes.

**Missing controls:**

- No rate-limit implementation or thresholds.
- No CAPTCHA or device attestation decision.
- No account-age or reputation model.
- No anomaly detection for coordinated voting.
- No automated content classification.

These are required before public launch but are outside this database-only task.

### 6.5 Malicious content (T12)

**Attack paths:**

- Harassment, hate speech, threats, sexual content, self-harm promotion and
  misinformation in posts, comments, community rules and challenge entries.
- Content that impersonates staff or official communication.
- Reports used to harass a target.

**Design controls:**

- Plain text storage with length limits; no HTML or executable content.
- Reports with reasons and details.
- Community and platform moderation actions with audit.
- Account suspension and banning states.
- Reserved staff usernames and no client-writable staff flag.
- Blocking and content hiding.

**Residual risk:** detection depends on reports and human moderation. No
automated classifier, trust-and-safety staffing model or appeal workflow is
defined.

### 6.6 Account deletion (T16)

**Attack paths:**

- A user requests deletion but data remains visible.
- Auth deletion cascades fail because of a restrictive foreign key.
- A sole community admin deletion destroys a community or is silently blocked.
- Backups retain deleted data longer than disclosed.
- Moderation evidence is destroyed by a reported user deleting their account.
- A deletion job fails and is not retried.

**Design controls:**

- Explicit `account_deletion_requests` workflow; `scheduled_for` schedules
  account removal (not purge); no invented grace duration; `scheduled_for`
  source + duration unresolved operational; worker eligible `status='pending'
  AND scheduled_for IS NOT NULL AND scheduled_for <= now()`; `scheduled_for`
  NULL pending not eligible; cancellable pending; account removal separate
  from irreversible purge; no irreversible purge until approved retention +
  external legal-hold.
- Profile hidden immediately; deletion job completes later.
- Cascades remove private data, preferences, roles, follows, blocks, reactions,
  votes and notifications.
- The minimal deletion-request row has no profile/auth FK and survives for a
  provisional window; no invented retention period. It contains an opaque UUID,
  status and timestamps only, with no username, email, date of birth, content or
  other unnecessary personal data. Cancellation marks the row cancelled instead
  of deleting the evidence. No irreversible purge until approved retention and
  external legal-hold procedures exist.
- `posts.author_id` and `comments.author_id` are set null (retained authored
  content is anonymised); `post_authors` rows for named posts and
  `anonymous_post_owners` rows for anonymous posts are deleted. Both named and
  anonymous ownership records are removed appropriately; no later ownership
  resolution is possible for that account; database invariants are preserved
  after deletion.
- Reports retain a logical target snapshot and lose reporter identity rather
  than being deleted. `reports.details` is not automatically scrubbed and must
  follow an approved retention/redaction process.
- Moderation actions retain actor role, target snapshot and immutable community
  id/name snapshots with actor id nulled.
- Last-admin guard prevents silent community destruction; deletion reports a
  blocked state.
- Deletion must be retried and monitored.
- Legal-hold handling is an external approved process; the retention job must not
  silently override it.

**Residual risk:** backup retention, legal holds, failed jobs, free-text report
details and the content anonymisation policy require legal and operational
review.

### 6.7 Personal data retention (T17)

**Design controls:**

- Data minimisation: only date of birth, profile fields, preferences and
  operational content are collected.
- Private tables isolate sensitive fields.
- A retention table defines **provisional** target periods; **all retention
  durations are provisional and not finalised**; no invented retention period;
  no irreversible purge until approved retention and external legal-hold
  procedures exist.
- Account deletion anonymises retained authored content, cascades personal data,
  removes named + anonymous ownership, preserves invariants, and retains only a
  minimal no-FK deletion-request row for a provisional window.
- Reports and moderation actions have provisional retention with identity
  removal; community id/name snapshots survive community deletion; evidence
  preserved securely; approved retention rules applied.
- Notifications, soft-deleted content and manager-retained `left` memberships
  are retained on provisional windows; no irreversible purge until approved
  retention and external legal-hold procedures exist.

**Missing controls:**

- No scheduled retention jobs exist.
- No privacy policy or data-processing register exists.
- No legal review of moderation-record retention.
- No export or subject-access workflow.
- No backup retention disclosure.
- No irreversible purge until approved retention and external legal-hold
  procedures exist; no database legal-hold mechanism is invented.

### 6.8 Block bypass and anonymous content (T14)

Blocks are stored only for the blocker and are enforced by a security-definer
helper that checks both directions. Non-anonymous profiles, posts and comments
are hidden in both directions. Block insertion removes follow edges and relevant
notifications between accounts (migration 0012 trigger, block-action cleanup only).
Block rows remain stored during suspension/ban/temporary account-state changes; the
blocker may manually unblock at any time (`blocks_delete_own`, preserved). Actual
account deletion removes block rows via existing FK cascades.

Follow rows remain stored during suspension/ban (account ban does not delete follow
edges; no automatic follow-edge deletion on ban). Participant follow-list reads hide
relationships while either participant is inactive; public follower/following counts
exclude inactive accounts. If an account is legitimately reinstated and becomes
active/onboarded again, retained relationships may become visible again when both
participants are eligible. Feed-post visibility remains governed by separate
content-visibility/moderation rules (not inferred from follow-row retention).

Anonymous posts are not filtered by block relationships. Filtering them would
let a user test whether a blocked account authored a post by observing whether it
disappears. This is an explicit privacy-versus-safety trade-off. Abuse in
anonymous posts must be handled through reporting and moderation.

New accounts can bypass a block by registering again. Device binding, phone
verification or stronger identity would be required to reduce this; none is
decided.

### 6.9 Impersonation (T13)

- Reserved usernames and prefixes are rejected by a check constraint.
- Reserved community slugs and prefixes are rejected by a check constraint, so a
  user cannot create an official-looking community slug.
- There is no client-writable `is_moderator`, `is_staff` or `is_official` field
  on `profiles`.
- Platform authority is stored only in `user_roles`, which clients cannot write.
- Official badges, if displayed, must be derived from the authenticated user's
  own role or a server-side RPC, never from a client-provided boolean.
- Anonymous posts have no author label or badge to impersonate.
- Display names can still contain words such as "Support" or "Moderator". This
  is mitigated by moderation and the `impersonation` report reason, not fully
  prevented by schema constraints.

### 6.10 Poll race and option-edit consistency (T25)

**Attack paths:**

- A vote and an option edit run concurrently: the edit sees no first-vote
  marker, replaces the options, and the vote commits against an option that was
  deleted.
- A vote starts just before `closes_at`, waits on a lock, and commits after the
  deadline because the closure check used transaction-start time.
- A close and a vote interleave so a vote is accepted after the poll is closed.
- A service-role or future write path inserts the first vote without taking the
  poll lock, so it can commit against an option set being edited.
- A service-role or future write path edits options without checking the first
  vote, or clears `first_vote_at`.

**Design controls:**

- `cast_poll_vote`, `change_poll_vote`, `withdraw_poll_vote`, `edit_poll` and
  `close_poll` all lock the same `polls` row with `SELECT ... FOR UPDATE`.
- Every open-poll write re-checks `closed_at IS NULL AND clock_timestamp() <
  closes_at` after acquiring the lock.
- `edit_poll` checks `first_vote_at IS NULL` and replaces options while holding
  the lock. A vote either commits first, sets the write-once marker and blocks
  the edit, or waits and sees the new options. Withdrawal does not clear the
  marker.
- `close_poll` uses the same lock, so a waiting vote re-checks closure and fails.
- Lock order is `polls` -> `poll_options` -> `poll_votes`; no operation takes the
  locks in reverse order.
- `poll_vote_mark_first()` is a `BEFORE INSERT` trigger that calls
  `private.lock_poll_for_update(NEW.poll_id)` before setting the marker, so a
  direct insert path cannot take the vote lock before the poll lock. It checks
  for an existing vote under that lock before setting the marker, so an
  `ON CONFLICT DO NOTHING` path cannot set `first_vote_at` with no vote.
- `poll_first_vote_immutable()` rejects clearing or changing a non-null marker.
- `poll_lock_after_vote()` acquires the poll lock and re-checks `first_vote_at`
  as defence in depth for question and option changes; it is column-specific and
  does not fire for `closed_at` updates. For option DELETE it uses a non-raising
  parent lookup: a missing parent permits the cascade; an existing parent with
  `first_vote_at` raises `option_locked_after_first_vote`.
- `poll_options.poll_id` is immutable; options are replaced, not moved.
- The `(poll_id, user_id)` primary key remains the final duplicate-vote guard.
- Clients have no direct write policy or grant on `poll_votes`; RPC-only writes
  prevent bypassing the lock. No approved `service_role` path directly UPDATEs or
  DELETEs votes; future corrections require a poll-locking audited RPC.

**Residual risk:** all votes on a hot poll serialize briefly on the poll row. The
design accepts this trade-off at MVP scale. The race has not been tested; a
two-session test is required. A compromised object-owner role can disable
triggers or change data; a leaked service-role key remains high impact even with
these checks.

### 6.11 Challenge race and membership bypass (T29)

All challenge writes take `SELECT ... FOR UPDATE` on the `challenges` row before
checking lifecycle state. Because the clock is re-read with `clock_timestamp()`
after the lock, a transaction that queued before `ends_at` but acquired the lock
after it is rejected. `join_challenge`, `submit_challenge`, `withdraw_challenge`
and `reactivate_challenge_participation` update one participation row and never
insert a duplicate; withdrawal/reactivation preserve history. Challenge rejoin
never bypasses a community ban or moderation restriction: active membership and
ban state are rechecked under the challenge lock; no ban, moderation action or
pending report is cleared. Community-level membership rejoin is separate via
`join_community`, where `private.can_join_community` rechecks eligibility with
definer rights without exposing private community metadata. Disqualification
and restoration are manager-only and audited. No two-session test has been run.

### 6.12 `pg_catalog.lower` (no `citext`) and migration-0001 configuration (T30, T31)

Definer functions are pinned to `SET search_path = ''`. **Approved Strategy C, no `citext`.** `profiles.username`/`communities.slug` `text`; case-insensitive `(pg_catalog.lower(column))` functional unique + `pg_catalog.lower(column)=pg_catalog.lower(input)`; **`pg_catalog.lower` schema-qualified; `pg_catalog` implicit; `pg_temp` no; no `citext`,`<CITEXT_SCHEMA>`,`OPERATOR(schema.=)`,`citext_ops`,`extensions.lower`,`extensions.=`; `pg_catalog.lower` uses database collation; not full Unicode case folding; not Unicode normalization; ASCII-only.** Any assumption that `extensions.lower` or `extensions.=` exists is a defect.
Migration 0001 must be configured with explicit owner/creator role values and both
global and `IN SCHEMA public` default revokes for every confirmed LOOPLY creator
role. Locally, the approved 0001 owner and sole object creator is `postgres`;
`postgres` is not a superuser, and the read-only §2.2.8 preflight was completed.
No privilege changes and no migration were applied. Production ownership and
creator values remain separate and unapproved, and production placeholders remain
unsupplied. `service_role` schema `CREATE` must be revoked and verified on both
`public` and `private`; do not assume `service_role` has or lacks `CREATE` in
every environment. Migration 0001 grants no `private` `USAGE` to `authenticated`,
`anon`, `PUBLIC` or `service_role`. A later reviewed migration, after the 0011
helper inventory and security review and before any 0014 policy that calls a
private helper, may grant `USAGE ON SCHEMA private TO authenticated` only if
required, and then grant `EXECUTE` only on individually reviewed signatures. The
full specifications are in migration plan §2.2 and database design §11.

## 7. Security requirements before launch

The following are required but not satisfied by this documentation alone:

1. Implement and test the RLS matrix with real JWT roles.
2. Record the object-owner role; local 0001 uses `postgres`, production remains
   separate and unapproved. Revoke existing table, sequence and function grants
   from `PUBLIC`, `anon`, `authenticated` and `service_role`; revoke schema
   `CREATE` from those roles on `public` and `private`; set both global and
   `IN SCHEMA public` `ALTER DEFAULT PRIVILEGES FOR ROLE` revokes for every
   object-owner/creator role; verify with `has_function_privilege`, a disposable
   function per owner, both `pg_default_acl` scopes, schema ACLs, and the exposed
   PostgREST schema.
3. Implement server-side rate limiting for auth, posts, comments, reports,
   reactions and votes.
4. Decide and implement bot mitigation (CAPTCHA, device attestation, email
   verification or a combination).
5. Implement account deletion jobs with retries, monitoring and a blocked-state
   report for sole community admins.
6. Implement retention jobs for notifications, soft-deleted content, reports and
   moderation records.
7. Encrypt and access-control backups; verify restore procedures.
8. Keep the service-role key out of the mobile bundle and rotate it on exposure.
9. Review every security-definer function for authority checks and
   `search_path`.
10. Add audit logging for platform role grants and revocations.
11. Complete a privacy policy, terms of service, moderation procedure and data
    processing register.
12. Decide age assurance beyond self-declared date of birth.
13. Keep Realtime disabled for the MVP unless separately approved; before
    enablement inspect `pg_publication_tables` and confirm neither
    `post_authors` nor `anonymous_post_owners` is published, then review
    Realtime and Storage configuration.
14. Run an independent security review before public launch.
15. Add two-session tests for poll vote/edit/close serialization, including a
    wait across `closes_at`.
16. Verify that no function is executable by `PUBLIC`, `anon`, `authenticated` or
    `service_role` unless it is an approved public RPC, a specific `private`
    helper required by RLS, or an explicitly approved server-only grant, and that
    trigger functions still fire with client execute revoked.
17. Audit `pg_proc.proowner` and `pg_class.relowner`; every owner is configured
    for both global and `IN SCHEMA public` default revokes, and runtime roles,
    including `service_role`, have no `CREATE` on `public` or `private`; verify
    both schemas' ACLs.
18. Test incomplete-profile non-discoverability, the paired username/display
    constraint and atomic onboarding.
19. Test the approved community visibility: public discovery exposes only
    `name` + `slug`; no table-level `SELECT` on `communities`; explicit
    column-level `SELECT (name, slug)`; `can_view_community_details` gates
    metadata/rules/member count; `can_join_community` is independent.
20. Test the last-admin parent-cascade exception and the absence of direct
    manager `UPDATE`/`DELETE` on `community_members`.
21. Test that the deletion-request row survives account deletion without a FK
    and contains only the approved minimal fields.
22. Test that neither ownership table is client-readable, that no feed, profile,
    notification, search/community endpoint or error message exposes an
    anonymous owner, that both resolution RPCs are platform-only and audited, and
    that account deletion removes both ownership types. Realtime claims require
    separate approval and verification before enablement.
23. Supply every migration-0001 placeholder and pass the §2.2.8 inspection;
    verify `set_updated_at()` and `handle_new_user()` ownership, empty
    `search_path`, client execute revokes and the `auth.users` trigger privilege.
24. Verify `pg_catalog.lower` + `(pg_catalog.lower(...))` + `pg_index` + collation with empty-`search_path` (**no `citext`,`<CITEXT_SCHEMA>`**);
    tests for onboarding, username uniqueness and community slug lookup.
25. Keep `can_view_community_details`, `can_view_community` and
    `can_join_community` aligned with the approved rules, and test the
    definer-backed join path without public metadata SELECT.
26. Test that `complete_onboarding` sets `onboarding_completed_at` atomically and
    that a successfully onboarded user can create their first post and comment.
27. Test the explicit `posts_feed` authenticated grant, no anon grant,
    `security_invoker = true`, no ownership field and base-table RLS enforcement.
28. Add two-session challenge tests for lock/clock re-check, `ends_at`
    rejection, withdraw/reactivate and ban-safe rejoin; add cross-user uniform
    error tests for `get_follow_counts`, `create_report` and post/comment lookups.
29. Confirm the `reports(resolved_at)` and `challenges(deleted_at)` retention
    indexes are preserved and imply no unapproved purge deadline; the recorded
    `FORCE ROW LEVEL SECURITY` justification and the `SECURITY DEFINER` review
    inventory (incl. `community_member_guard`, `community_visibility_anonymous_guard`,
    `posts_anonymous_community_guard`, `profile_private_dob_guard`,
    `set_community_member_role`, `set_community_member_status`, `join_community`,
    `complete_onboarding`; **no `repair_retained_left_role` in MVP**;
    `PUBLIC` revoked; `service_role`+migration-owner; not applied);
    confirm no database legal-hold object exists; no irreversible
    purge until approved retention and external legal-hold procedures exist.
30. Test the H1 anonymous/community-visibility interlock:
    `community_visibility_anonymous_guard` `BEFORE UPDATE OF visibility` rejects
    `public→members_only` when a live anonymous post exists; anonymous-post
    creation and visibility changes serialize on the community-row lock
    (conceptual; not proven; `READ COMMITTED`; recheck; not claiming both
    cannot commit); two concurrent two-session scenarios verify required
    invariant;
    soft-deleted anonymous posts do not block; moderated
    (`hidden`/`removed`) and deleted-author anonymous posts are still live and
    block; `moderate_post` restoration re-checks
    `private.community_allows_anonymous`; public-only anonymous rule preserved.

## 8. Unresolved security decisions

Approved working decisions are not re-listed. Resolved: community visibility
(name + slug public; details restricted; `can_view_community_details` separate
and independent of `can_join_community`); anonymous posts only in public
communities and not in members-only; no anonymous comments/memberships/challenge
entries; community roles never grant platform privileges; no permanent creator
privileges; community admins manage role transfers; last admin cannot be removed
without safe transfer/archival; community moderators cannot promote/unban
themselves; reporter identity + raw report details restricted to authorized
platform moderators; community queues redacted; **platform moderator MFA is
required before granting moderator privileges**; account deletion anonymises
retained authored content and removes named + anonymous ownership; no irreversible
purge until approved retention and external legal-hold procedures exist; challenge entries private; challenge
creator privileges depend on current authorization; challenge reactivation reuses
same row before `ends_at`; rejoining never bypasses bans/disqualification;
privileged transitions audited; **notifications are polling; no Realtime**;
no media infrastructure; no advanced search; exact lookup only; single-choice
polls; `results_visibility` = `after_vote`/`after_close`/`always`; `after_close`
= early closure or deadline reached; no voter identities in results; member/follower
directories private; aggregate counts follow explicit visibility.

Remaining unresolved security decisions (not legally concluded):

1. **Age assurance** — launch audience is 18+; date of birth is validated
   server-side; self-declared date of birth alone is not claimed to be legally
   sufficient; whether a stronger verification provider is required before launch
   requires **legal review before public launch**.
2. **Account deletion specifics** — no irreversible purge until approved
   retention and external legal-hold procedures exist; whether any separate
   approved content-purge option exists beyond anonymisation; invariants
   preserved.
3. **Moderation-record retention period and legal basis** — provisional;
   not finalised without legal review; no irreversible purge until approved
   retention and external legal-hold procedures exist.
4. **Retention periods** — all durations provisional; no invented retention
   period; no irreversible purge until approved retention and external
   legal-hold procedures exist.
5. **Rate-limit thresholds and bot-detection provider** — required before
   launch; no thresholds invented; no CAPTCHA provider chosen.
6. **Hardware-backed authentication** — platform moderator MFA is required; a
   hardware-backed requirement beyond MFA is not decided.
7. **Sole community admin who requests deletion** — safe transfer or archival
   procedure required; operational details not finalised.
8. **Legal holds and law-enforcement requests** — external approved process;
   no database legal-hold mechanism invented; authority and external recording
   not decided.
9. **Ban-evasion reduction** — device or phone verification not decided.
10. **Reporter-identifying personal data in `reports.details`** — raw details
    restricted to platform moderators; redaction/retention beyond omitting from
    community queues requires review; no automatic scrubbing promised.
11. **Community-audit retention duration and legal basis** — provisional;
    snapshots survive community deletion; not finalised.
12. **Evidence preservation and approved retention rules** — evidence preserved
    securely; approved retention rules applied; approval process not specified.

## 9. Verification status

**Local infrastructure verified (not schema verification):** a local Supabase
stack has been started and verified — Supabase CLI 3.5.0, native runtime,
local PostgreSQL **17.12** healthy (`db.major_version=17`), local REST HTTP 200,
local Auth health HTTP 200, `supabase/config.jsonc`, **no remote project
linked**, no production deployment. This does **not** imply any LOOPLY schema,
policy, function or runtime application testing.

Not performed:

- No LOOPLY application RLS policies, application grants, application RPCs, application triggers, or runtime application/RLS tests have been implemented or verified. Migration 0002 created the 6 identity tables on disposable local stack `looply-mig0001-test` only with RLS enabled on all six; this is not evidence of policies/grants/RPCs/triggers/runtime verification.
- No poll vote/edit/close concurrency test was run.
- No applied post-migration function-privilege or default-ACL verification was run for application objects.
- Local 0001 owner/creator `postgres` was selected and recorded; production
  owner/creator remains unselected and unapproved.
- No penetration test or code audit was performed.
- No rate limit, bot detection, retention job or deletion job was implemented.
- No backup or restore was tested.
- No legal or privacy review was completed.
- The read-only §2.2.8 local preflight was completed; no migration-0001 privilege
  changes or migration were applied; production configuration placeholders
  remain unsupplied.
- No `pg_catalog.lower`/functional-index verification or empty-`search_path` test was run.
- No community-join, onboarding first post/comment, feed-grant or cross-user
  IDOR test was run.
- No two-session challenge concurrency test was run.

This threat model is a design input for implementation and testing, not evidence
that LOOPLY is secure.

**Architecture decisions are frozen at the planning level where specified. Local Supabase infrastructure exists (native-runtime stack, Supabase CLI 3.5.0, PostgreSQL 17.12, `supabase/config.jsonc`, no remote project) and is verified for disposable local use only. On disposable local stack `looply-mig0001-test` only, migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded as applied and the approved public/private schema permission matrix was verified by read-only inspection (`transaction_read_only = on`). Migration history and local inspection do not prove remote, staging, or production state. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. No application security control described here has been runtime-verified. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.**
