-- LOOPLY Migration 0008: notification_tables
-- Status: DRAFT (not applied). Not verified on any local or remote environment.
--   No remote, hosted, staging, or production execution is authorized.
-- Depends on: 20261210000000_looply_foundation.sql, 20261211000000_looply_identity_tables.sql, 20261214000000_looply_content_tables.sql, 20261216000000_looply_challenge_tables.sql
--   (prerequisites recorded as applied on disposable local stack looply-mig0001-test only where verified; migration history does
--   not prove other environments).
-- Scope (0008 only): public.notifications.
--   Columns/types/nullability/defaults, PK/FKs/ON DELETE behavior, schema-level CHECK constraints,
--   documented indexes (including partial index), and RLS enablement as documented. No policies. No grants.
-- Non-scope / deferred (intentional): no RLS policies, no grants/revokes, no triggers, no functions, no RPCs, no views,
--   no helper functions, no notification event-emission behavior, no block-cleanup trigger logic, no deduplication constraints/indexes,
--   no type-to-target-column consistency constraints, no extra payload schema validation, no push/email/realtime delivery infrastructure,
--   no retention/purge jobs, no extra tables/columns/constraints/indexes.
--
-- Preconditions (operator must verify before any apply; local disposable stack only unless
-- separately authorized): run as approved migration owner (local: postgres); 0001-0007 baselines
-- verified on target; target is not remote/staging/production without explicit authorization;
-- public schema contains no conflicting LOOPLY objects.

create table public.notifications (
  id uuid not null default gen_random_uuid(),
  recipient_id uuid not null,
  actor_id uuid null,
  type text not null,
  post_id uuid null,
  comment_id uuid null,
  community_id uuid null,
  challenge_id uuid null,
  payload jsonb not null default '{}'::jsonb,
  read_at timestamptz null,
  created_at timestamptz not null default now(),
  constraint notifications_pkey primary key (id),
  constraint notifications_recipient_id_fkey
    foreign key (recipient_id) references public.profiles (id) on delete cascade,
  constraint notifications_actor_id_fkey
    foreign key (actor_id) references public.profiles (id) on delete set null,
  constraint notifications_post_id_fkey
    foreign key (post_id) references public.posts (id) on delete cascade,
  constraint notifications_comment_id_fkey
    foreign key (comment_id) references public.comments (id) on delete cascade,
  constraint notifications_community_id_fkey
    foreign key (community_id) references public.communities (id) on delete cascade,
  constraint notifications_challenge_id_fkey
    foreign key (challenge_id) references public.challenges (id) on delete cascade,
  constraint notifications_type_chk
    check (type in ('reaction', 'comment', 'follow', 'community_join', 'community_role', 'challenge', 'moderation', 'system')),
  constraint notifications_actor_not_recipient_chk
    check (actor_id is null or actor_id <> recipient_id),
  constraint notifications_payload_object_chk
    check (jsonb_typeof(payload) = 'object'),
  constraint notifications_payload_size_chk
    check (octet_length(payload::text) <= 4096)
);

create index notifications_recipient_created_at_id_idx
  on public.notifications (recipient_id, created_at desc, id desc);

create index notifications_recipient_unread_idx
  on public.notifications (recipient_id)
  where read_at is null;

create index notifications_created_at_idx
  on public.notifications (created_at);

create index notifications_actor_id_idx
  on public.notifications (actor_id);

alter table public.notifications enable row level security;
