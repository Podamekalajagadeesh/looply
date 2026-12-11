-- LOOPLY Migration 0003: social_graph_tables
-- Status: DRAFT (not applied). Not verified on any local or remote environment.
--   No remote, hosted, staging, or production execution is authorized.
-- Depends on: 20261211000000_looply_identity_tables.sql
--   (recorded as applied on disposable local stack looply-mig0001-test only; migration history does
--   not prove other environments).
-- Scope (0003 only): public.blocks, public.follows.
--   Constraints and indexes as documented. RLS enabled on both tables. No policies. No grants.
-- Non-scope: no RLS policies, no grants/revokes, no triggers, no functions, no RPCs, no views,
--   no helper functions, no onboarding/account-state enforcement, no extra columns/tables/indexes/constraints.
--
-- Preconditions (operator must verify before any apply; local disposable stack only unless
-- separately authorized): run as approved migration owner (local: postgres); 0002 baseline
-- verified on target; target is not remote/staging/production without explicit authorization;
-- public schema contains no conflicting LOOPLY objects.

create table public.blocks (
  blocker_id uuid not null,
  blocked_id uuid not null,
  created_at timestamptz not null default now(),
  constraint blocks_pkey primary key (blocker_id, blocked_id),
  constraint blocks_blocker_id_fkey
    foreign key (blocker_id) references public.profiles (id) on delete cascade,
  constraint blocks_blocked_id_fkey
    foreign key (blocked_id) references public.profiles (id) on delete cascade,
  constraint blocks_no_self_block_chk
    check (blocker_id <> blocked_id)
);

create index blocks_blocked_id_blocker_id_idx
  on public.blocks (blocked_id, blocker_id);

create table public.follows (
  follower_id uuid not null,
  following_id uuid not null,
  created_at timestamptz not null default now(),
  constraint follows_pkey primary key (follower_id, following_id),
  constraint follows_follower_id_fkey
    foreign key (follower_id) references public.profiles (id) on delete cascade,
  constraint follows_following_id_fkey
    foreign key (following_id) references public.profiles (id) on delete cascade,
  constraint follows_no_self_follow_chk
    check (follower_id <> following_id)
);

create index follows_following_id_created_at_idx
  on public.follows (following_id, created_at desc);

alter table public.blocks enable row level security;
alter table public.follows enable row level security;
