-- LOOPLY Migration 0002: identity_tables
-- Status: Migration 0002 is recorded as applied in the migration history of disposable local
-- stack `looply-mig0001-test` (127.0.0.1:29573). This migration-history evidence does not
-- independently prove every database object or runtime behavior. It is not confirmed applied to
-- remote, hosted, staging, or production environments. No remote, hosted, staging, or production
-- execution is authorized.
-- Depends on: 20261210000000_looply_foundation.sql and 20261210000100_public_schema_usage_correction.sql
--   (both recorded as applied on disposable local stack looply-mig0001-test only; migration history does
--   not prove other environments).
-- Scope (0002 only): public.profiles, public.profile_private, public.account_states,
--   public.user_preferences, public.user_roles, public.account_deletion_requests.
--   RLS enabled on all six tables. No policies. No grants.
-- Non-scope: no triggers, no RPCs, no RLS policies, no table/column/function grants,
--   no citext, no seed/app data, no ownership changes, no Supabase-managed role changes.
--
-- Preconditions (operator must verify before any apply; local disposable stack only unless
-- separately authorized): run as approved migration owner (local: postgres); 0001/0001a baseline
-- verified on target; target is not remote/staging/production without explicit authorization;
-- public schema contains no conflicting LOOPLY objects.

create table public.profiles (
  id uuid not null,
  username text null,
  display_name text null,
  bio text null,
  avatar_url text null,
  cover_url text null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null,
  constraint profiles_pkey primary key (id),
  constraint profiles_id_fkey foreign key (id) references auth.users (id) on delete cascade,
  constraint profiles_username_display_name_null_pair_chk
    check ((username is null) = (display_name is null)),
  constraint profiles_username_format_chk
    check (username is null or username ~ '^[a-z0-9_]{3,30}$'),
  constraint profiles_username_reserved_chk
    check (
      username is null
      or (
        pg_catalog.lower(username) not in ('admin', 'administrator', 'moderator', 'mod', 'support', 'staff', 'official', 'looply', 'system', 'root', 'security', 'help')
        and username not like 'looply\_%'
        and username not like 'admin\_%'
        and username not like 'moderator\_%'
        and username not like 'support\_%'
      )
    ),
  constraint profiles_display_name_length_chk
    check (display_name is null or char_length(btrim(display_name)) between 1 and 60),
  constraint profiles_bio_length_chk
    check (bio is null or char_length(bio) <= 300),
  constraint profiles_avatar_url_chk
    check (avatar_url is null or (char_length(avatar_url) <= 2048 and avatar_url ~* '^https://')),
  constraint profiles_cover_url_chk
    check (cover_url is null or (char_length(cover_url) <= 2048 and cover_url ~* '^https://')),
  constraint profiles_deleted_at_chk
    check (deleted_at is null or deleted_at >= created_at)
);

create unique index profiles_username_lower_uidx
  on public.profiles (pg_catalog.lower(username))
  where username is not null;

create table public.profile_private (
  user_id uuid not null,
  date_of_birth date null,
  onboarding_completed_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profile_private_pkey primary key (user_id),
  constraint profile_private_user_id_fkey
    foreign key (user_id) references public.profiles (id) on delete cascade,
  constraint profile_private_dob_range_chk
    check (date_of_birth is null or date_of_birth >= date '1900-01-01')
);

create table public.account_states (
  user_id uuid not null,
  status text not null default 'onboarding',
  suspended_until timestamptz null,
  updated_by uuid null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint account_states_pkey primary key (user_id),
  constraint account_states_user_id_fkey
    foreign key (user_id) references public.profiles (id) on delete cascade,
  constraint account_states_updated_by_fkey
    foreign key (updated_by) references public.profiles (id) on delete set null,
  constraint account_states_status_chk
    check (status in ('onboarding', 'active', 'suspended', 'banned', 'deletion_pending', 'deleted')),
  constraint account_states_suspended_until_chk
    check (suspended_until is null or suspended_until > created_at)
);

create index account_states_status_suspended_banned_idx
  on public.account_states (status)
  where status in ('suspended', 'banned');

create table public.user_preferences (
  user_id uuid not null,
  theme text not null default 'system',
  language text not null default 'en',
  timezone text not null default 'UTC',
  notify_reactions boolean not null default true,
  notify_comments boolean not null default true,
  notify_follows boolean not null default true,
  notify_communities boolean not null default true,
  notify_challenges boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint user_preferences_pkey primary key (user_id),
  constraint user_preferences_user_id_fkey
    foreign key (user_id) references public.profiles (id) on delete cascade,
  constraint user_preferences_theme_chk
    check (theme in ('system', 'light', 'dark')),
  constraint user_preferences_language_length_chk
    check (char_length(language) between 2 and 10),
  constraint user_preferences_timezone_length_chk
    check (char_length(timezone) <= 64)
);

create table public.user_roles (
  user_id uuid not null,
  role text not null,
  granted_by uuid null,
  granted_at timestamptz not null default now(),
  constraint user_roles_pkey primary key (user_id, role),
  constraint user_roles_user_id_fkey
    foreign key (user_id) references public.profiles (id) on delete cascade,
  constraint user_roles_granted_by_fkey
    foreign key (granted_by) references public.profiles (id) on delete set null,
  constraint user_roles_role_chk
    check (role in ('moderator', 'admin'))
);

create index user_roles_role_idx
  on public.user_roles (role);

create table public.account_deletion_requests (
  user_id uuid not null,
  status text not null default 'pending',
  requested_at timestamptz not null default now(),
  scheduled_for timestamptz null,
  cancelled_at timestamptz null,
  completed_at timestamptz null,
  reason text null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint account_deletion_requests_pkey primary key (user_id),
  constraint account_deletion_requests_status_chk
    check (status in ('pending', 'cancelled', 'completed', 'failed')),
  constraint account_deletion_requests_scheduled_for_chk
    check (scheduled_for is null or scheduled_for > requested_at),
  constraint account_deletion_requests_completed_at_chk
    check (completed_at is null or completed_at >= requested_at),
  constraint account_deletion_requests_cancelled_at_chk
    check (cancelled_at is null or cancelled_at >= requested_at),
  constraint account_deletion_requests_reason_length_chk
    check (reason is null or char_length(reason) <= 500)
);

create index account_deletion_requests_pending_scheduled_for_idx
  on public.account_deletion_requests (scheduled_for)
  where status = 'pending' and scheduled_for is not null;

create index account_deletion_requests_status_updated_at_idx
  on public.account_deletion_requests (status, updated_at);

alter table public.profiles enable row level security;
alter table public.profile_private enable row level security;
alter table public.account_states enable row level security;
alter table public.user_preferences enable row level security;
alter table public.user_roles enable row level security;
alter table public.account_deletion_requests enable row level security;
