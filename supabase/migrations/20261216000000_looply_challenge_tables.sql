-- LOOPLY Migration 0007: challenge_tables
-- Status: DRAFT (not applied). Not verified on any local or remote environment.
--   No remote, hosted, staging, or production execution is authorized.
-- Depends on: 20261210000000_looply_foundation.sql, 20261211000000_looply_identity_tables.sql, 20261213000000_looply_community_tables.sql
--   (prerequisites recorded as applied on disposable local stack looply-mig0001-test only where verified; migration history does
--   not prove other environments).
-- Scope (0007 only): public.challenges, public.challenge_participations.
--   Columns/types/nullability/defaults, PKs/FKs/ON DELETE behavior, schema-level CHECK/UNIQUE constraints,
--   partial/ordinary indexes, and RLS enablement on both tables as documented. No policies. No grants.
-- Non-scope / deferred (intentional): no RLS policies, no grants/revokes, no triggers, no functions, no RPCs, no views,
--   no helper functions, no challenge participation guard, no updated_at triggers, no status-transition/concurrency/audit logic,
--   no scheduled status transitions, no legal-hold/purge mechanisms, no extra tables/columns/constraints/indexes.
--
-- Preconditions (operator must verify before any apply; local disposable stack only unless
-- separately authorized): run as approved migration owner (local: postgres); 0001-0004 baselines
-- verified on target; target is not remote/staging/production without explicit authorization;
-- public schema contains no conflicting LOOPLY objects.

create table public.challenges (
  id uuid not null default gen_random_uuid(),
  community_id uuid null,
  created_by uuid null,
  title text not null,
  description text null,
  cover_url text null,
  status text not null default 'draft',
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null,
  constraint challenges_pkey primary key (id),
  constraint challenges_community_id_fkey
    foreign key (community_id) references public.communities (id) on delete cascade,
  constraint challenges_created_by_fkey
    foreign key (created_by) references public.profiles (id) on delete set null,
  constraint challenges_title_length_chk
    check (char_length(btrim(title)) between 3 and 120),
  constraint challenges_description_length_chk
    check (description is null or char_length(description) <= 5000),
  constraint challenges_cover_url_chk
    check (cover_url is null or (char_length(cover_url) <= 2048 and cover_url ~* '^https://')),
  constraint challenges_status_chk
    check (status in ('draft', 'published', 'cancelled')),
  constraint challenges_ends_at_chk
    check (ends_at > starts_at),
  constraint challenges_deleted_at_chk
    check (deleted_at is null or deleted_at >= created_at)
);

create index challenges_discovery_starts_ends_idx
  on public.challenges (starts_at, ends_at)
  where status = 'published' and deleted_at is null;

create index challenges_community_starts_at_idx
  on public.challenges (community_id, starts_at desc)
  where deleted_at is null;

create index challenges_deleted_at_idx
  on public.challenges (deleted_at)
  where deleted_at is not null;

create table public.challenge_participations (
  id uuid not null default gen_random_uuid(),
  challenge_id uuid not null,
  user_id uuid not null,
  status text not null default 'joined',
  entry_text text null,
  joined_at timestamptz not null default now(),
  submitted_at timestamptz null,
  updated_at timestamptz not null default now(),
  constraint challenge_participations_pkey primary key (id),
  constraint challenge_participations_challenge_id_fkey
    foreign key (challenge_id) references public.challenges (id) on delete cascade,
  constraint challenge_participations_user_id_fkey
    foreign key (user_id) references public.profiles (id) on delete cascade,
  constraint challenge_participations_challenge_id_user_id_key
    unique (challenge_id, user_id),
  constraint challenge_participations_status_chk
    check (status in ('joined', 'submitted', 'withdrawn', 'disqualified')),
  constraint challenge_participations_entry_text_length_chk
    check (entry_text is null or char_length(entry_text) <= 5000),
  constraint challenge_participations_submitted_at_chk
    check (submitted_at is null or submitted_at >= joined_at),
  constraint challenge_participations_submitted_state_chk
    check (status <> 'submitted' or (entry_text is not null and submitted_at is not null))
);

create index challenge_participations_challenge_status_submitted_idx
  on public.challenge_participations (challenge_id, status, submitted_at);

create index challenge_participations_user_joined_at_idx
  on public.challenge_participations (user_id, joined_at desc);

alter table public.challenges enable row level security;
alter table public.challenge_participations enable row level security;
