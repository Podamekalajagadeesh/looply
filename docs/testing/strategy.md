# LOOPLY Testing Strategy

Status: planning document. This document defines planned tests and acceptance
criteria; it does not mean those tests have been executed.

**Verified local migration baseline (disposable local stack `looply-mig0001-test` only; read-only inspection, `transaction_read_only = on`; not remote/staging/production):** `supabase_migrations.schema_migrations` records `20261210000000` (`looply_foundation`), `20261210000100` (`public_schema_usage_correction`), and `20261211000000` (`looply_identity_tables`) as applied. Effective schema permissions verified: public USAGE/CREATE = anon `false/false`, authenticated `true/false`, service_role `true/false`, postgres `true/true`; private USAGE/CREATE = anon/authenticated/service_role `false/false`, postgres `true/true`. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Migration history and local inspection do not prove remote, staging, or production state. No production migration is authorized.

## Code quality
- TypeScript checks
- ESLint
- Formatting checks

## Migration/privilege baseline (local verified)
- Local `looply-mig0001-test` baseline: migrations 0001, 0001a, and 0002 recorded as applied; the public/private schema permission matrix verified by read-only inspection (`transaction_read_only = on`); not remote/staging/production proof.
- Preserve decision: do not alter Supabase-managed `supabase_admin` default privileges. LOOPLY migrations must create application objects under intended migration owner `postgres`; ownership and default privileges must be audited during future testing.

## Unit tests
- Validation
- Business logic
- Permissions-related client logic

## Integration tests
- Authentication
- Database operations
- RLS permissions
- Posts and comments
- Poll voting
- Community membership

## Android tests
- Installation
- Registration and login
- Navigation
- Real user interactions
- Network failure handling
- Session persistence

## Security tests
- Unauthorized data access
- Cross-user modification attempts
- Anonymous publishing privacy
- Abuse and spam protection
- Account deletion

## Approved working decisions acceptance tests (documented, not executed)

### Community column-level permissions and public discovery
- `authenticated` has no table-level `SELECT` on `communities`; only column-level
  `SELECT (name, slug)`; a query selecting `description`, `avatar_url`,
  `cover_url`, `visibility`, `join_policy`, `id`-for-discovery or other private
  columns is denied; `anon` has no access; public discovery returns only
  `name` + `slug`.
- Detailed metadata, rules and member count are returned only to active members
  and authorized community/platform moderators via `get_community_details` /
  `can_view_community_details`; unauthorized callers get uniform error.
- `can_view_community_details` is separate from `can_join_community`; an eligible
  non-member can join without reading private metadata.
- No table-level `SELECT` grant is applied if it would expose private columns.

### Anonymous publishing
- Anonymous posts are allowed in public communities; rejected in members-only
  communities; rejected on the global feed; require authenticated, onboarded,
  active account and active membership; `anonymous_community_not_allowed` uniform
  error; no anonymous comments, memberships or challenge entries; private
  ownership preserved (`anonymous_post_owners`, no client read).
- Content is anonymised on account deletion; ownership removed; invariants hold.

### Product scope
- No Daily Drops; advanced/full-text search deferred; exact username +
  community-slug lookup only; no media uploads/storage infra; no Realtime;
  polling notifications; no public directories; usernames immutable; no edit
  history; no multiple-choice polls.

### Age and identity
- 18+; server-side date-of-birth validation; incomplete profiles blocked; no
  claim self-declared DOB is legally sufficient; public launch requires legal
  review of age assurance; platform moderator MFA required before granting
  moderator privileges.

### Community administration
- No permanent creator privileges after losing required role; community admins
  manage role transfers; last administrator cannot be deleted/removed without
  safe transfer or archival; community moderators cannot promote or unban
  themselves; community roles never grant platform privileges; role changes
  audited.

### Reports and moderation
- Reporter identity + raw report details restricted to authorized platform
  moderators; community queues redacted; evidence preserved securely; approved
  retention applied; platform moderator MFA before granting moderator privileges;
  all privileged transitions audited.

### Account deletion and retention
- Account deletion anonymises retained authored content; both named
  (`post_authors`) and anonymous (`anonymous_post_owners`) ownership records
  removed appropriately; database invariants preserved after deletion; no
  irreversible purge until approved retention and external legal-hold
  procedures exist; audit retention durations not finalised without legal
  review; no invented legal-hold mechanism; no retention periods invented.

### Polls
- Single-choice only; question + options editable before first vote; first vote
  permanently locks them even if votes later withdrawn; `results_visibility` =
  `after_vote`, `after_close`, `always`; `after_close` = early closure
  (`closed_at` set) or deadline reached (`clock_timestamp() >= closes_at`);
  results never reveal individual voter identities; effective-close rule single.

### Challenges
- Creator privileges depend on current authorization, not historical creation;
  entries private; no anonymous challenge entries; participation reactivation
  reuses same row before `ends_at`; rejoining never bypasses bans or
  disqualification; all privileged transitions audited; two-session lock tests.

### Search, directories and abuse protection
- Member and follower directories private; aggregate counts follow explicit
  visibility; API-layer rate limiting + bot protection required before launch;
  no invented thresholds; no CAPTCHA provider; no accidental Realtime or media
  enablement.

## Anonymous authorship security tests
These require a local PostgreSQL/Supabase stack with real JWT roles; none have
been executed during documentation work.

- An anonymous post has `author_id = null`, no `post_authors` row and exactly one
  `anonymous_post_owners` row; a named post has the reverse.
- No client role can SELECT, INSERT, UPDATE or DELETE either ownership table;
  only `create_post`/`create_poll_post` and account/post cascades write them.
  There is no fallback trigger, client-supplied owner id or service-role shortcut.
- Creation rejects a missing or conflicting ownership row; a duplicate recording
  by the same authenticated owner is idempotent, while a conflicting owner is
  rejected without disclosing that owner's identity.
- The anonymous owner can see their own post without an author label and can
  edit or soft-delete it only through `manage_anonymous_post`; authenticated,
  active and onboarded state, `status = 'published'` and `deleted_at IS NULL`
  are required, and only `edit_content`/`soft_delete` are accepted. A non-owner,
  an owner of a named post, a caller on a hidden/removed/deleted post and a
  caller supplying an owner id get the same uniform error.
- `posts_feed`, profile queries, comments, reactions, notifications, search,
  community endpoints, aggregate RPCs and Realtime publications never join or
  return an owner id from either table. A deliberately faulty definer view
  joining an ownership table is rejected by review and returns no owner id.
- Error messages do not distinguish a missing post from a post the caller cannot
  own or resolve.
- A community moderator cannot resolve named or anonymous ownership. A platform
  moderator can resolve each only through the matching audited RPC with a reason;
  success inserts an immutable `resolve_post_author` audit row in the same
  transaction before returning, failure writes none and returns the same uniform
  error. Forcing the audit insert to fail rolls back the resolution and returns
  no owner id.
- All four audit FK-null transitions (`community_id`, `actor_id`, `report_id`,
  `reverses_action_id`) succeed with the referenced row gone and every other
  column unchanged; direct audit UPDATE/DELETE is rejected.
- `post_ownership_validate()` rejects corrupt combinations: both tables populated,
  the wrong table for a post type, a missing row for a live post and a non-null
  display author on an anonymous post. A parent-post delete cascade is skipped.
- Account deletion removes both ownership types with the account, leaves the
  retained post with no ownership link and makes later resolution return the
  uniform error. Author soft deletion and moderator removal keep the ownership
  row; no purge schedule is asserted; no irreversible purge until approved
  retention and external legal-hold procedures exist.
- A two-session test races account deletion with post creation; the result is
  serialization or one abort, never a live anonymous post without its owner.
- Direct nulling of a live `posts.author_id` is rejected, including by a
  privileged session; the real account-deletion cascade succeeds.
- `pg_publication_tables` inspection confirms neither ownership table is
  published; Realtime remains disabled unless separately approved.
- No `GRANT EXECUTE` on `private.record_anonymous_post_owner` or
  `private.post_ownership_validate()` for `PUBLIC`, `anon` or `authenticated`.

## Migration 0001 configuration tests (documented, not executed)

These require a local/disposable database and the supplied configuration values;
none have been run during documentation work.

- The pre-migration inspection checklist in migration plan §2.2.8 is completed
  and recorded: role memberships, schema `CREATE`/`USAGE`, object owners, default
  ACLs, publications and `auth.users` trigger privilege.
- Strategy C case-folding checks: `pg_catalog.lower(text)` is available and
  immutable for the functional-index expressions; functional unique indexes exist
  for `profiles.username` and `communities.slug` on `(pg_catalog.lower(column))`;
  relevant `pg_index` and `pg_opclass` catalog entries match the index
  expressions/operator class; database collation is recorded; `SET search_path =
  ''` behavior is confirmed for the lookup/validation path; and `citext` is not
  installed or required.
- `private.set_updated_at()` has the signature, owner, empty `search_path`,
  body behavior and revoked client execute in migration plan §2.2.6; an update
  advances `updated_at` with `clock_timestamp()` without changing `created_at`,
  and the trigger still fires after client execute is revoked.
- `private.handle_new_user()` has the behavior, ownership and trigger privileges
  in migration plan §2.2.7; an `auth.users` insert creates exactly one incomplete
  profile, private row with null `onboarding_completed_at`, onboarding state and
  preferences row; a forced failure rolls back the auth insert.
- A disposable function created by each configured owner role has no `EXECUTE`
  for `PUBLIC`, `anon` or `authenticated`; global `pg_default_acl` entries are
  inspected, not only schema entries.

## Community visibility and join tests (documented, not executed)

- **Approved community visibility:** public discovery exposes only `name` +
  `slug`. No table-level `SELECT` grant on `communities` if it would expose
  private columns; only explicit column-level `SELECT (name, slug)`. Detailed
  `description`, `avatar_url`, `cover_url`, `visibility`, `join_policy`, rules
  and member count are restricted to active members and authorized
  community/platform moderators via `private.can_view_community_details`;
  unauthorized callers get one uniform `community_details_not_available`.
- `private.can_view_community_details` is a separate helper, independent of
  `private.can_join_community`; `private.can_view_community` is the separate
  content rule. A non-member can join without reading private metadata.
- An eligible non-member joins an `open` members-only community through
  `private.can_join_community(community, status)` with no public `SELECT` on that
  community's metadata; the helper returns a boolean only and no join policy or
  denial reason; no `SELECT` on `id` is required.
- A `request` community produces `pending`, not `active`; a banned, deleted or
  ineligible community/user and a conflicting requested status all return the
  same `community_not_available` error.
- Rejoin after self-leave creates a fresh row; rejoin after a manager-retained
  `left` row reuses it; a banned member or a community moderator attempting
  self-unban is rejected and no moderation record is cleared.

## Strategy C case-insensitive text tests (documented, not executed)

All run with `SET search_path = ''` for definer calls and real JWT roles for
policy checks. Status: documented, not executed.

- `complete_onboarding` inserts and validates a username as `text` using
  lowercase ASCII validation and `pg_catalog.lower(...)`; mixed-case input is
  rejected by the lowercase ASCII validation rule; direct attempts to insert a
  case-variant duplicate must also be rejected by the functional unique index, and no
  `citext` type/operator is used.
- A case-variant duplicate username is rejected with the existing
  `username_taken` error; the functional unique index on
  `(pg_catalog.lower(username))` is present and the `pg_index`/`pg_opclass`
  entries match the lookup expression.
- Community slug uniqueness uses a functional unique index on
  `(pg_catalog.lower(slug))`; `create_community` rejects a case-variant
  duplicate with the existing `slug_taken` error.
- Lookups under `SET search_path = ''` use `pg_catalog.lower(column) =
  pg_catalog.lower(input)` and match the functional index expressions exactly.
- Concurrent duplicate insertion attempts for the same username/slug (case
  variants) are safely rejected by the database uniqueness constraint.
- ASCII, reserved-name, and validation boundaries remain enforced (lowercase
  ASCII/storage rules unchanged); no extension operators, no `citext`, and no
  unqualified built-ins are required.

## Onboarding completion tests (documented, not executed)

- `complete_onboarding` atomically sets username, initial display name, date of
  birth, preferences, active state and `profile_private.onboarding_completed_at`;
  a forced failure at any step rolls back all of them and leaves the profile
  incomplete.
- A repeated call after completion is an idempotent no-op and cannot overwrite
  the immutable username or change the recorded completion timestamp.
- After success `private.is_onboarded()` is true; before success it is false and
  profile creation of a post or comment is rejected with the same error as for
  any ineligible account.
- A successfully onboarded user can create their **first post** and their **first
  comment**; both succeed without any manual state change.

## Age validation boundary tests (CB3; documented, not executed)

Age validation has no clock-dependent `CHECK`; immutable DOB format/range checks
remain in `CHECK`, 18+ is validated server-side in `complete_onboarding`, and
`profile_private_dob_guard` (`BEFORE INSERT OR UPDATE` on `profile_private`)
re-checks on every write. `private.is_onboarded()` re-evaluates 18+ and cannot
treat an underage account as onboarded. Age-assurance legal sufficiency remains
subject to required legal review. None of these tests have been executed.

**18th-birthday boundary** (`18+ iff on_date >=
private.eighteenth_birthday(dob)` = `private.is_18_plus(dob, on_date)`;
evaluated server-side in `complete_onboarding`, `profile_private_dob_guard`
and `private.is_onboarded()`; `on_date = current_date`; **not**
`current_date - INTERVAL '18 years'` alone; inclusive):

- **Day before vs day of 18th birthday:** `on_date = eighteenth_birthday - 1`
  rejected; `on_date = eighteenth_birthday` accepted (inclusive); `is_onboarded()`
  matches; `complete_onboarding` matches.
- A DOB exactly 18 years before today (adjusted per Feb-29 policy) accepted;
  `is_onboarded()` true.
- A transaction evaluating `current_date` before vs after midnight on the 18th
  birthday reflects server-side `current_date` at check time; no clock in any
  `CHECK`.
- `complete_onboarding` rejects under-18; under-18 cannot onboard; underage
  account not treated as onboarded.
- **future DOB rejected**; **NULL** rejected for onboarding + `is_onboarded`
  false; **NULL pre-onboarding allowed** in `profile_private`.

**February 29 policy tests (product default; NOT universal legal; jurisdiction
legal review before launch):** `birthday_in_year` Feb-29→Feb-29 leap /
Feb-29→Mar-1 non-leap; `eighteenth_birthday`; consistent across
`complete_onboarding` + `profile_private_dob_guard` + `is_onboarded`; NOT
`current_date - INTERVAL '18 years'`.

1. **February 29 birth date in a leap year.** e.g. DOB `2008-02-29`; in leap
   years birthday `02-29`; in non-leap `03-01`; `eighteenth_birthday` computed
   via `birthday_in_year(dob, year+18)`.
2. **February 28 immediately before the non-leap-year birthday.** e.g. DOB
   `2008-02-29`, on `2026-02-28` → NOT 18+ (`eighteenth=2026-03-01`); not
   onboarded.
3. **March 1 on the non-leap-year birthday.** e.g. DOB `2008-02-29`, on
   `2026-03-01` → 18+; eligible; inclusive.
4. **February 28 and February 29 in a leap year.** e.g. DOB `2008-02-29`, on
   `2024-02-28` → not 18 (nor annual yet); on `2024-02-29` → annual birthday
   recognized Feb-29; `birthday_in_year(dob,2024)=2024-02-29`; leap `is_leap_year(2024)` true.
5. **Day before and day of the 18th birthday.** `eighteenth_birthday - 1`
   rejected; `eighteenth_birthday` accepted.
6. **Future dates, NULL, under-18.** future DOB rejected; NULL rejected for
   onboarding + `is_onboarded` false + pre-onboarding `profile_private` null;
   under-18 rejected.
7. Feb-29-born `eighteenth_birthday` = Mar-1 in non-leap 18th year; NOT clamped
   to Feb-28; no reliance on PG `date - interval` Feb-29→Feb-28 clamping.

**Immutable DOB format/range CHECK (no clock):**

- `date_of_birth IS NULL OR date_of_birth >= DATE '1900-01-01'`.
- `1900-01-01` lower bound accepted (when 18+ otherwise satisfied); earlier
  rejected; NULL allowed pre-onboarding.
- Future DOB rejected (not format-valid 18+; rejected by
  `profile_private_dob_guard`, not by a clock-dependent CHECK).
- Invalid calendar dates rejected by the `date` type; no clock-dependent or
  non-immutable expression appears in any `profile_private` CHECK.
- `CURRENT_DATE`, `CURRENT_TIMESTAMP`, `now()` or any other clock read inside a
  `CHECK` on `profile_private` is rejected by review/test; PostgreSQL requires
  immutable CHECK expressions.

**Server-side 18+ in `complete_onboarding`:**

- `p_date_of_birth` NOT NULL; **`private.is_18_plus(p_date_of_birth,
  current_date)`** (not `current_date - INTERVAL '18 years'` alone; Feb-29
  policy); rejects under-18 with rollback of all onboarding writes; boundary
  18th-day accepted; future rejected.

**`profile_private_dob_guard` `BEFORE INSERT OR UPDATE` on `profile_private`:**

- Rejects under-18 DOB on insert and update; rejects future DOB; re-checks
  every write; no client direct write path exists anyway.
- **`onboarding_completed_at` hardening:** reject `onboarding_completed_at IS
  NOT NULL` if DOB NULL; reject `onboarding_completed_at IS NOT NULL` if NOT
  `is_18_plus`; **only `complete_onboarding` may set `onboarding_completed_at`**
  (no alternate onboarding; no client `profile_private` write; no exposed RPC;
  service-role + migration-owner explicit; **no custom GUC authorization
  proof; `profile_private_dob_guard` can't prove which `SECURITY DEFINER`
  initiated a write + can't prove no unintended privileged `SECURITY DEFINER`
  (impl + catalog inspection); trusted `service_role` privilege review;
  trusted owner outside malicious-client; `FORCE RLS` not enough;
  `PUBLIC` `EXECUTE` revoked; `pg_proc.proowner`,`pg_auth_members`,
  `pg_default_acl`,`has_*_privilege`. `onboarding-authorization: **Architecture
  decision accepted; implementation and runtime verification pending.** `**
  not runtime-verified**); once non-null
  immutable; no alternate path sets timestamp without valid DOB; **no circular
  `is_onboarded()` use.**
- **DOB immutability after onboarding:** once `onboarding_completed_at` is set
  (or a DOB has been recorded for onboarding), `OLD.date_of_birth IS DISTINCT
  FROM NEW.date_of_birth` is rejected; DOB cannot be changed, cleared, nulled
  or re-set to an under-18 value; `onboarding_completed_at` cannot be changed.
  Day-before-18th → 18th-day change attempt after onboarding is rejected.
- Only an explicitly authorized and reviewed process may alter DOB; none is
  designed; there is no client write path.
- Underage account cannot have `is_onboarded()` true; missing/invalid DOB or
  onboarding timestamp returns false; `is_onboarded()` re-checks 18+.
- `complete_onboarding` is rejected for an underage account; account state is
  not set `active`; no partial write commits.

**Migration-plan cross-reference:** migration 0012 `profile_private_dob_guard`;
CHECK created in 0002 with no clock; `complete_onboarding` in 0013. Legal
review of the age-assurance approach before public launch remains required.

## Feed grant tests (documented, not executed)

- `authenticated` has explicit `SELECT` on `public.posts_feed` in migration 0016;
  `anon` has no grant.
- `posts_feed` keeps `security_invoker = true`; a post hidden by base-table RLS is
  not returned through the view.
- Named and anonymous rows expose no `post_authors` or `anonymous_post_owners`
  field, owner id or join; anonymous rows have null author fields.

## Challenge concurrency and rejoin tests (documented, not executed)

These need two independent sessions; a single pgTAP transaction cannot prove row
lock serialization.

- Every join, submit, withdraw and reactivate path locks the `challenges` row,
  re-reads `clock_timestamp()` after the lock, and rejects operations at or after
  `ends_at`, including a transaction that waited past the deadline.
- Two sessions racing join/submit against `cancel_challenge` serialize: one
  commits before cancellation or the waiting transaction fails.
- A second participation is rejected; withdrawal sets `withdrawn` on the same
  row and reactivation sets `joined` on that row, preserving history and never
  inserting a duplicate.
- Rejoin is rejected for banned or removed members and never clears a ban,
  moderation action or pending report; a disqualified entry is restored only by
  `moderate_challenge_participation` with an audit row.

**CB2 retained-`left` stale-role repair tests (documented, not executed):**

- Normal retained `left` has `role='member'`; rejoin restores `member`, never
  elevated; `ON CONFLICT … WHERE status='left'` doesn't touch `role`.
- `community_member_guard` rejects reactivating `left`→active/pending `role<>'member'`.
- `community_remove`→`left` resets `role='member'`.
- **Anomalous `left` `role<>'member'`:** `join_community` rejected (fail-closed);
  no silent normalize; no automatic reactivation/unban; ordinary can't
  normalize; `set_community_member_role` NOT used for `left`; **no
  `repair_retained_left_role` in MVP.** Exceptional repair = trusted approved
  audited maintenance (trusted infra; no client RPC; no new RPC; `communities
  FOR UPDATE`; `community_member_guard`; recheck `status='left' AND
  role<>'member'`; `role='member'`,`status='left'`,no reactivation,no other
  field; append-only `community_role_change` + immutable snapshots + actor +
  target + reason + action in SAME transaction + audit-failure rollback + no
  partial + no erase/reversal; `moderation_actions_immutable`; last-admin;
  `community_member_guard` can't reliably identify calling RPC; `service_role`
  + migration-owner + `FORCE ROW LEVEL SECURITY` + `BYPASSRLS` not proven;
  concurrency not proven; runtime; not executed). Membership remains `left`;
  subsequent valid `join_community` reactivates `member`; elevated re-grant
  after active via `set_community_member_role`. Unauthorized rejected.
- The retention index on `challenges(deleted_at)` exists and excludes live
  rows; no unapproved purge deadline is implied.

## H1 anonymous-post / community-visibility interlock tests (documented, not executed)

**Rule.** Anonymous posts are allowed only in `visibility='public'`
communities; `community_visibility_anonymous_guard` (`BEFORE UPDATE OF
visibility` on `communities`, `SECURITY DEFINER`, `search_path=''`, no client
execute) rejects `public → members_only` when a live anonymous post exists;
anonymous-post creation and visibility changes serialize on the same
community-row lock (`communities` `FOR UPDATE`, order `communities` -> `posts`
-> `community_members`); uniform `anonymous_community_not_allowed`. Public-only
anonymous rule preserved. None executed.

**Live anonymous post definition** = `is_anonymous=true AND deleted_at IS NULL
AND status <> 'deleted'`.

- **published** anonymous post blocks `public→members_only`.
- **soft-deleted** (`status='deleted'`, `deleted_at` NOT NULL) anonymous post
  does not block.
- **moderator-`hidden`** anonymous post is not publicly visible but is live and
  blocks (restoration must not produce anonymous-in-members-only).
- **moderator-`removed`** anonymous post is not publicly visible but is live
  and blocks; `moderate_post` `removed→published` re-checks
  `private.community_allows_anonymous` before restoring.
- **deleted-author** anonymous post (`anonymous_post_owners` removed by account
  cascade; `deleted_at IS NULL`, `status <> 'deleted'`) is live and blocks; no
  ownership/resolution retained.
- anonymous post in `members_only` or global (`community_id IS NULL`) is
  rejected; `is_anonymous`/`community_id` immutable after insert.

### Concurrent two-session scenarios (two independent sessions; single pgTAP transaction insufficient)

**Scenario A — anonymous insert racing `public→members_only`.**
- Session A begins; `create_post`/`create_poll_post` anonymous in a currently
  public community; acquires `communities` `FOR UPDATE` first.
- Session B concurrently `UPDATE communities SET visibility='members_only'`
  (admin) on the same community.
- They serialize on the community row. If A commits first, B's trigger re-checks
  live anonymous posts after acquiring the lock, finds A's live anonymous post
  and rejects B with `anonymous_community_not_allowed`. If B commits first
  (community now `members_only`), A re-checks `private.community_allows_anonymous`
  under the lock and rejects A with `anonymous_community_not_allowed`.
  **Required outcome** no anonymous-in-members-only + no `members_only` flip
  with live anonymous post both commit; **not proven by documentation**;
  recheck-after-lock; `READ COMMITTED`; ordering; ABBA; retry; runtime-verify
  (snapshot + trigger order); invariant not weakened.

**Scenario B — `public→members_only` racing anonymous insert ordering.**
- Session B begins `UPDATE communities SET visibility='members_only'`, acquires
  `communities` `FOR UPDATE`, trigger checks no live anonymous posts.
- Session A concurrently attempts anonymous `create_post`, blocks on the same
  community-row lock.
- If B commits first, A re-checks visibility under the lock and rejects A
  (`anonymous_community_not_allowed`). If A commits first, B's trigger re-checks
  and rejects B. Conceptual order `communities` -> `posts` ->
  `community_members`, actual target-first not guaranteed; `FOR KEY SHARE`;
  `READ COMMITTED`; ABBA possible; retry; **not proven no-deadlock; runtime**.

**Scenario C (moderation restoration).** Concurrent `moderate_post`
`removed→published` restoration of an anonymous post and `public→members_only`
serialize on the community-row lock; restoration re-checks
`private.community_allows_anonymous`; cannot create anonymous-in-members-only.

**Migration-plan cross-reference:** migration 0012
`community_visibility_anonymous_guard` + `posts_anonymous_community_guard`;
migration plan §7.3 H1 concurrency tests. No runtime test has been executed.

## IDOR and enumeration tests (documented, not executed)

- `private.can_view_profile(target_user)` is boolean only and returns no profile
  data, owner id or denial reason; post/comment lookups use the equivalent
  visibility helpers.
- `get_follow_counts`, `create_report`, post/comment lookups and other RPCs
  accepting user-supplied ids return one uniform error for hidden, private,
  inaccessible and nonexistent targets: `profile_not_available`,
  `target_not_available` or `post_not_found_or_unauthorized` as applicable.
- Cross-user matrix: A queries B, a suspended B, a soft-deleted B, a blocked
  pair and a random nonexistent UUID; all responses in a family are identical.
- Aggregate counts are returned only for visible targets; no RPC acts as an
  existence oracle for a row RLS would hide.

## Social graph tests (documented, not executed)

- Follow create succeeds only when both follower and target are active and onboarded, neither blocked the other, and not self-follow.
- Follow create is rejected when follower is suspended/banned/deletion_pending/not onboarded; and rejected when target is inactive/not onboarded.
- Existing follow rows remain stored during temporary suspension; suspended user cannot create new follows; participant follow-list reads hide relationships while either participant is inactive.
- Ban does not delete follow edges (no automatic follow-edge deletion on ban). Existing follow rows remain stored; follow-list reads and public follower/following counts exclude inactive (banned/suspended/deleted/deletion_pending) accounts.
- Legitimate reinstatement/reactivation (account becomes active+onboarded again): retained follow relationships may become visible again when both participants are eligible; counts update accordingly.
- Manual unblock: blocker can delete own block row at any time (`blocks_delete_own` preserved). Block rows remain during suspension/ban/temporary state changes.
- Block insertion removes existing follow edges and relevant notifications between both accounts (0012 trigger, block-action cleanup only); no follow-edge deletion is attributed to ban.
- Actual account/profile deletion removes follow/block rows via existing FK cascades.
- Public follower/following counts are exposed only through aggregate RPC (`get_follow_counts`), not direct table access; counts exclude inactive accounts.
- Anonymous posts remain visible despite block and must not be filtered in a way that exposes anonymous authorship (no authorship oracle).

## Medium-finding tests (documented, not executed)

- `reports(resolved_at)` has a retention index where `resolved_at IS NOT NULL`.
- `FORCE ROW LEVEL SECURITY` remains off with the RLS matrix §1.2 justification
  recorded; client roles own no table and have no `CREATE`/`SET ROLE` path.
- Every `SECURITY DEFINER` function is in the review inventory with owner,
  empty `search_path`, actor derivation, authority check, privileges and tests.
- Realtime is not claimed to provide protection before separate approval and
  verification; `pg_publication_tables` excludes both ownership tables.
- No legal-hold table, column, flag or RPC exists; retention jobs defer to the
  approved external process.

## Release acceptance
No critical known defects.
All important tests passing.
Security review completed.
Real-device testing completed.
Release documentation reviewed.

**Architecture decisions are frozen at the planning level where specified. Local Supabase infrastructure exists (native-runtime stack, Supabase CLI 3.5.0, PostgreSQL 17.12, `supabase/config.jsonc`, no remote project) and is verified for disposable local use only. On disposable local stack `looply-mig0001-test` only, migrations `20261210000000_looply_foundation`, `20261210000100_public_schema_usage_correction`, and `20261211000000_looply_identity_tables` are recorded as applied and the approved public/private schema permission matrix was verified by read-only inspection (`transaction_read_only = on`). Migration history and local inspection do not prove remote, staging, or production state. Migration 0002 created the 6 identity tables (`public.profiles`, `public.profile_private`, `public.account_states`, `public.user_preferences`, `public.user_roles`, `public.account_deletion_requests`) with RLS enabled on all six. No application RLS policies, application grants, application RPCs, application triggers, seed data, or runtime application/RLS tests have been implemented or verified. The foundation helper `private.set_updated_at()` exists as part of the foundation scope and is not an application trigger. Planned tests remain unexecuted unless explicitly evidenced otherwise. No hosted or production Supabase project has been linked, accessed, or migrated. No production migration is authorized.**
