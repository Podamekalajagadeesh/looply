-- LOOPLY Migration 0004: community_tables
-- Status: DRAFT (not applied). Not verified on any local or remote environment.
--   No remote, hosted, staging, or production execution is authorized.
-- Depends on: 20261211000000_looply_identity_tables.sql
--   (recorded as applied on disposable local stack looply-mig0001-test only; migration history does
--   not prove other environments).
-- Scope (0004 only): public.communities, public.community_members, public.community_rules.
--   Constraints and indexes as documented. RLS enabled on all three tables. No policies. No grants.
-- Non-scope: no RLS policies, no grants/revokes, no triggers, no functions, no RPCs, no views,
--   no helper functions, no membership authorization/last-admin protection, no anonymous-post
--   restrictions, no slug immutability, no updated_at triggers, no extra columns/tables/indexes/constraints.
--
-- Preconditions (operator must verify before any apply; local disposable stack only unless
-- separately authorized): run as approved migration owner (local: postgres); 0002 baseline
-- verified on target; target is not remote/staging/production without explicit authorization;
-- public schema contains no conflicting LOOPLY objects.

create table public.communities (
  id uuid not null default gen_random_uuid(),
  slug text not null,
  name text not null,
  description text null,
  avatar_url text null,
  cover_url text null,
  visibility text not null default 'public',
  join_policy text not null default 'open',
  created_by uuid null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null,
  constraint communities_pkey primary key (id),
  constraint communities_created_by_fkey
    foreign key (created_by) references public.profiles (id) on delete set null,
  constraint communities_slug_format_chk
    check (slug ~ '^[a-z0-9][a-z0-9-]{2,49}$'),
  constraint communities_slug_reserved_chk
    check (
      pg_catalog.lower(slug) not in ('looply', 'admin', 'support', 'official', 'staff', 'moderator')
      and pg_catalog.lower(slug) not like 'looply-%'
      and pg_catalog.lower(slug) not like 'looply\_%'
      and pg_catalog.lower(slug) not like 'admin-%'
      and pg_catalog.lower(slug) not like 'admin\_%'
      and pg_catalog.lower(slug) not like 'support-%'
      and pg_catalog.lower(slug) not like 'support\_%'
      and pg_catalog.lower(slug) not like 'official-%'
      and pg_catalog.lower(slug) not like 'official\_%'
      and pg_catalog.lower(slug) not like 'staff-%'
      and pg_catalog.lower(slug) not like 'staff\_%'
      and pg_catalog.lower(slug) not like 'moderator-%'
      and pg_catalog.lower(slug) not like 'moderator\_%'
    ),
  constraint communities_name_length_chk
    check (char_length(btrim(name)) between 2 and 80),
  constraint communities_description_length_chk
    check (description is null or char_length(description) <= 2000),
  constraint communities_avatar_url_chk
    check (avatar_url is null or (char_length(avatar_url) <= 2048 and avatar_url ~* '^https://')),
  constraint communities_cover_url_chk
    check (cover_url is null or (char_length(cover_url) <= 2048 and cover_url ~* '^https://')),
  constraint communities_visibility_chk
    check (visibility in ('public', 'members_only')),
  constraint communities_join_policy_chk
    check (join_policy in ('open', 'request')),
  constraint communities_deleted_at_chk
    check (deleted_at is null or deleted_at >= created_at)
);

create unique index communities_slug_lower_uidx
  on public.communities (pg_catalog.lower(slug));

create index communities_created_at_active_idx
  on public.communities (created_at desc)
  where deleted_at is null;

create table public.community_members (
  community_id uuid not null,
  user_id uuid not null,
  role text not null default 'member',
  status text not null default 'active',
  joined_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint community_members_pkey primary key (community_id, user_id),
  constraint community_members_community_id_fkey
    foreign key (community_id) references public.communities (id) on delete cascade,
  constraint community_members_user_id_fkey
    foreign key (user_id) references public.profiles (id) on delete cascade,
  constraint community_members_role_chk
    check (role in ('member', 'moderator', 'admin')),
  constraint community_members_status_chk
    check (status in ('pending', 'active', 'banned', 'left')),
  constraint community_members_joined_at_chk
    check (joined_at is null or joined_at >= created_at)
);

create index community_members_user_id_status_idx
  on public.community_members (user_id, status);

create index community_members_community_id_role_active_idx
  on public.community_members (community_id, role)
  where status = 'active';

create index community_members_community_id_status_active_idx
  on public.community_members (community_id, status)
  where status = 'active';

create table public.community_rules (
  id uuid not null default gen_random_uuid(),
  community_id uuid not null,
  position integer not null,
  title text not null,
  body text null,
  created_by uuid null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint community_rules_pkey primary key (id),
  constraint community_rules_community_id_fkey
    foreign key (community_id) references public.communities (id) on delete cascade,
  constraint community_rules_created_by_fkey
    foreign key (created_by) references public.profiles (id) on delete set null,
  constraint community_rules_community_id_position_key
    unique (community_id, position),
  constraint community_rules_position_chk
    check (position between 1 and 50),
  constraint community_rules_title_length_chk
    check (char_length(btrim(title)) between 1 and 120),
  constraint community_rules_body_length_chk
    check (body is null or char_length(body) <= 2000)
);

alter table public.communities enable row level security;
alter table public.community_members enable row level security;
alter table public.community_rules enable row level security;
