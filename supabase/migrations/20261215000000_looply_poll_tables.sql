-- LOOPLY Migration 0006: poll_tables
-- Status: DRAFT (not applied). Not verified on any local or remote environment.
--   No remote, hosted, staging, or production execution is authorized.
-- Depends on: 20261210000000_looply_foundation.sql, 20261211000000_looply_identity_tables.sql, 20261214000000_looply_content_tables.sql
--   (prerequisites recorded as applied on disposable local stack looply-mig0001-test only where verified; migration history does
--   not prove other environments).
-- Scope (0006 only): public.polls, public.poll_options, public.poll_votes.
--   Columns/types/nullability/defaults, PKs/FKs/ON DELETE behavior, schema-level CHECK/UNIQUE constraints,
--   functional/partial/ordinary indexes, and RLS enablement on all three tables as documented. No policies. No grants.
-- Non-scope / deferred (intentional): no RLS policies, no grants/revokes, no triggers, no functions, no RPCs, no views,
--   no helper functions, no option-count validation trigger, no first-vote marker/immutability/lock triggers,
--   no poll-option immutability trigger, no updated_at triggers, no poll creation/edit/close/vote/withdraw/results RPCs,
--   no extra tables/columns/constraints/indexes.
--
-- Preconditions (operator must verify before any apply; local disposable stack only unless
-- separately authorized): run as approved migration owner (local: postgres); 0001-0005 baselines
-- verified on target; target is not remote/staging/production without explicit authorization;
-- public schema contains no conflicting LOOPLY objects.

create table public.polls (
  id uuid not null default gen_random_uuid(),
  post_id uuid not null,
  question text not null,
  results_visibility text not null default 'after_vote',
  closes_at timestamptz not null default (now() + interval '7 days'),
  closed_at timestamptz null,
  first_vote_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint polls_pkey primary key (id),
  constraint polls_post_id_key unique (post_id),
  constraint polls_post_id_fkey
    foreign key (post_id) references public.posts (id) on delete cascade,
  constraint polls_question_length_chk
    check (char_length(btrim(question)) between 1 and 300),
  constraint polls_results_visibility_chk
    check (results_visibility in ('after_vote', 'after_close', 'always')),
  constraint polls_closes_at_chk
    check (closes_at > created_at),
  constraint polls_closed_at_chk
    check (closed_at is null or closed_at >= created_at)
);

create index polls_closes_at_open_idx
  on public.polls (closes_at)
  where closed_at is null;

create table public.poll_options (
  id uuid not null default gen_random_uuid(),
  poll_id uuid not null,
  label text not null,
  position smallint not null,
  created_at timestamptz not null default now(),
  constraint poll_options_pkey primary key (id),
  constraint poll_options_poll_id_fkey
    foreign key (poll_id) references public.polls (id) on delete cascade,
  constraint poll_options_poll_id_id_key unique (poll_id, id),
  constraint poll_options_poll_id_position_key unique (poll_id, position),
  constraint poll_options_label_length_chk
    check (char_length(btrim(label)) between 1 and 120),
  constraint poll_options_position_chk
    check (position between 0 and 9)
);

create unique index poll_options_poll_id_lower_label_uidx
  on public.poll_options (poll_id, pg_catalog.lower(label));

create table public.poll_votes (
  poll_id uuid not null,
  option_id uuid not null,
  user_id uuid not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint poll_votes_pkey primary key (poll_id, user_id),
  constraint poll_votes_poll_id_option_id_fkey
    foreign key (poll_id, option_id) references public.poll_options (poll_id, id) on delete cascade,
  constraint poll_votes_user_id_fkey
    foreign key (user_id) references public.profiles (id) on delete cascade
);

create index poll_votes_poll_id_option_id_idx
  on public.poll_votes (poll_id, option_id);

create index poll_votes_user_id_created_at_idx
  on public.poll_votes (user_id, created_at desc);

alter table public.polls enable row level security;
alter table public.poll_options enable row level security;
alter table public.poll_votes enable row level security;
