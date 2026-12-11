-- LOOPLY Migration 0009: safety_tables
-- Status: DRAFT (not applied). Not verified on any local or remote environment.
--   No remote, hosted, staging, or production execution is authorized.
-- Depends on: 20261210000000_looply_foundation.sql, 20261211000000_looply_identity_tables.sql, 20261213000000_looply_community_tables.sql, 20261214000000_looply_content_tables.sql, 20261216000000_looply_challenge_tables.sql, 20261217000000_looply_notification_tables.sql
--   (prerequisites 0002, 0004, 0005, 0007, 0008; recorded as applied on disposable local stack looply-mig0001-test only where verified; migration history does
--   not prove other environments).
-- Scope (0009 only): public.reports, public.moderation_actions.
--   Columns/types/nullability/defaults, PKs/FKs/ON DELETE behavior, schema-level CHECK/UNIQUE constraints,
--   documented indexes (including partial/unique partial indexes), and RLS enablement on both tables as documented. No policies. No grants.
-- Non-scope / deferred (intentional): no RLS policies, no grants/revokes, no helper functions, no triggers (including updated_at and
--   moderation_actions immutability enforcement), no RPCs, no views, no automatic PII scrubbing, no retention/purge jobs,
--   no extra tables/columns/constraints/indexes.
-- Notes: reports.details is reporter-supplied free text and may contain personal data; it is not safe for identity verification and is
--   not automatically scrubbed. moderation_actions.notes is internal-only. Neither field may be copied into user-facing notifications.
--   target_type/target_id are intentional logical snapshots (no foreign keys). Filename timestamp is inferred from repository convention.
--
-- Preconditions (operator must verify before any apply; local disposable stack only unless
-- separately authorized): run as approved migration owner (local: postgres); 0001-0008 baselines
-- verified on target; target is not remote/staging/production without explicit authorization;
-- public schema contains no conflicting LOOPLY objects.

create table public.reports (
  id uuid not null default gen_random_uuid(),
  reporter_id uuid null,
  target_type text not null,
  target_id uuid not null,
  community_id uuid null,
  reason text not null,
  details text null,
  status text not null default 'open',
  assigned_to uuid null,
  resolved_by uuid null,
  resolved_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint reports_pkey primary key (id),
  constraint reports_reporter_id_fkey
    foreign key (reporter_id) references public.profiles (id) on delete set null,
  constraint reports_community_id_fkey
    foreign key (community_id) references public.communities (id) on delete set null,
  constraint reports_assigned_to_fkey
    foreign key (assigned_to) references public.profiles (id) on delete set null,
  constraint reports_resolved_by_fkey
    foreign key (resolved_by) references public.profiles (id) on delete set null,
  constraint reports_target_type_chk
    check (target_type in ('user', 'post', 'comment', 'community', 'challenge')),
  constraint reports_reason_chk
    check (reason in ('spam', 'harassment', 'hate', 'violence', 'sexual_content', 'self_harm', 'misinformation', 'impersonation', 'other')),
  constraint reports_status_chk
    check (status in ('open', 'triaged', 'resolved', 'dismissed')),
  constraint reports_target_user_not_self_chk
    check (not (target_type = 'user' and target_id = reporter_id)),
  constraint reports_resolved_at_chk
    check (resolved_at is null or resolved_at >= created_at),
  constraint reports_details_length_chk
    check (details is null or char_length(details) <= 2000)
);

create unique index reports_active_reporter_target_uidx
  on public.reports (reporter_id, target_type, target_id)
  where status in ('open', 'triaged');

create index reports_open_status_created_at_idx
  on public.reports (status, created_at)
  where status in ('open', 'triaged');

create index reports_target_type_target_id_idx
  on public.reports (target_type, target_id);

create index reports_community_id_status_created_at_idx
  on public.reports (community_id, status, created_at);

create index reports_assigned_to_status_idx
  on public.reports (assigned_to, status);

create index reports_resolved_at_idx
  on public.reports (resolved_at)
  where resolved_at is not null;

create table public.moderation_actions (
  id uuid not null default gen_random_uuid(),
  actor_id uuid null,
  actor_role text not null,
  scope text not null,
  community_id uuid null,
  community_id_snapshot uuid null,
  community_name_snapshot text null,
  action text not null,
  target_type text not null,
  target_id uuid null,
  report_id uuid null,
  reason_code text not null,
  notes text null,
  reverses_action_id uuid null,
  created_at timestamptz not null default now(),
  constraint moderation_actions_pkey primary key (id),
  constraint moderation_actions_actor_id_fkey
    foreign key (actor_id) references public.profiles (id) on delete set null,
  constraint moderation_actions_community_id_fkey
    foreign key (community_id) references public.communities (id) on delete set null,
  constraint moderation_actions_report_id_fkey
    foreign key (report_id) references public.reports (id) on delete set null,
  constraint moderation_actions_reverses_action_id_fkey
    foreign key (reverses_action_id) references public.moderation_actions (id) on delete set null,
  constraint moderation_actions_actor_role_chk
    check (actor_role in ('moderator', 'admin', 'system')),
  constraint moderation_actions_scope_chk
    check (scope in ('platform', 'community', 'system')),
  constraint moderation_actions_action_chk
    check (action in ('warn_user', 'remove_post', 'remove_comment', 'suspend_user', 'ban_user', 'unban_user', 'restore_content', 'dismiss_report', 'resolve_report', 'community_ban', 'community_unban', 'community_remove', 'community_role_change', 'disqualify_participation', 'close_poll', 'resolve_post_author', 'other')),
  constraint moderation_actions_target_type_chk
    check (target_type in ('user', 'post', 'comment', 'community', 'challenge', 'poll', 'report', 'none')),
  constraint moderation_actions_target_id_chk
    check ((target_type = 'none' and target_id is null) or (target_type <> 'none' and target_id is not null)),
  constraint moderation_actions_community_scope_snapshots_chk
    check (scope <> 'community' or (community_id_snapshot is not null and community_name_snapshot is not null)),
  constraint moderation_actions_non_community_scope_chk
    check (scope = 'community' or (community_id is null and community_id_snapshot is null and community_name_snapshot is null)),
  constraint moderation_actions_community_snapshot_match_chk
    check (community_id is null or community_id_snapshot is null or community_id = community_id_snapshot),
  constraint moderation_actions_community_name_snapshot_length_chk
    check (community_name_snapshot is null or char_length(community_name_snapshot) <= 80),
  constraint moderation_actions_reason_code_length_chk
    check (char_length(reason_code) <= 80),
  constraint moderation_actions_notes_length_chk
    check (notes is null or char_length(notes) <= 4000)
);

create index moderation_actions_created_at_idx
  on public.moderation_actions (created_at desc);

create index moderation_actions_target_type_target_id_idx
  on public.moderation_actions (target_type, target_id);

create index moderation_actions_actor_id_created_at_idx
  on public.moderation_actions (actor_id, created_at desc);

create index moderation_actions_community_id_created_at_idx
  on public.moderation_actions (community_id, created_at desc);

create index moderation_actions_community_id_snapshot_created_at_idx
  on public.moderation_actions (community_id_snapshot, created_at desc);

create index moderation_actions_report_id_idx
  on public.moderation_actions (report_id);

alter table public.reports enable row level security;
alter table public.moderation_actions enable row level security;
