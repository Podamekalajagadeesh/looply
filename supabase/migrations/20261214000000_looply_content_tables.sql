-- LOOPLY Migration 0005: content_tables
-- Status: DRAFT (not applied). Not verified on any local or remote environment.
--   No remote, hosted, staging, or production execution is authorized.
-- Depends on: 20261210000000_looply_foundation.sql, 20261211000000_looply_identity_tables.sql, 20261213000000_looply_community_tables.sql
--   (prerequisites recorded as applied on disposable local stack looply-mig0001-test only where verified; migration history does
--   not prove other environments).
-- Scope (0005 only): public.posts, public.post_authors, public.anonymous_post_owners, public.comments, public.reactions.
--   Columns/types/nullability/defaults, PKs/FKs/ON DELETE behavior, schema-level CHECK/UNIQUE constraints, partial/ordinary indexes,
--   and RLS enablement on all five tables as documented. No policies. No grants.
-- Non-scope / deferred (intentional): no RLS policies, no grants/revokes, no triggers, no functions, no RPCs, no views,
--   no helper functions, no post_media, no post_ownership_validate() trigger, no ownership-immutability/validation triggers,
--   no anonymous-community-scope CHECK/trigger, no comment-parent validation trigger, no updated_at/edited_at triggers,
--   no poll-shape/one-poll-per-post enforcement depending on later migrations, no extra tables/columns/constraints/indexes.
--
-- Preconditions (operator must verify before any apply; local disposable stack only unless
-- separately authorized): run as approved migration owner (local: postgres); 0001-0004 baselines
-- verified on target; target is not remote/staging/production without explicit authorization;
-- public schema contains no conflicting LOOPLY objects.

create table public.posts (
  id uuid not null default gen_random_uuid(),
  community_id uuid null,
  author_id uuid null,
  is_anonymous boolean not null default false,
  post_type text not null default 'text',
  content text null,
  status text not null default 'published',
  published_at timestamptz not null default now(),
  edited_at timestamptz null,
  deleted_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint posts_pkey primary key (id),
  constraint posts_community_id_fkey
    foreign key (community_id) references public.communities (id) on delete cascade,
  constraint posts_author_id_fkey
    foreign key (author_id) references public.profiles (id) on delete set null,
  constraint posts_post_type_chk
    check (post_type in ('text', 'poll')),
  constraint posts_status_chk
    check (status in ('published', 'hidden', 'removed', 'deleted')),
  constraint posts_content_length_chk
    check (char_length(coalesce(content, '')) <= 5000),
  constraint posts_text_content_chk
    check (post_type = 'poll' or (content is not null and btrim(content) <> '')),
  constraint posts_anonymous_author_null_chk
    check (not is_anonymous or author_id is null),
  constraint posts_deleted_status_chk
    check ((status = 'deleted') = (deleted_at is not null)),
  constraint posts_edited_at_chk
    check (edited_at is null or edited_at >= created_at)
);

create index posts_global_feed_idx
  on public.posts (created_at desc, id desc)
  where status = 'published' and community_id is null;

create index posts_community_feed_idx
  on public.posts (community_id, created_at desc, id desc)
  where status = 'published';

create index posts_profile_feed_idx
  on public.posts (author_id, created_at desc, id desc)
  where status = 'published' and author_id is not null;

create index posts_moderation_idx
  on public.posts (status, created_at desc)
  where status in ('hidden', 'removed');

create table public.post_authors (
  post_id uuid not null,
  author_id uuid not null,
  created_at timestamptz not null default now(),
  constraint post_authors_pkey primary key (post_id),
  constraint post_authors_post_id_fkey
    foreign key (post_id) references public.posts (id) on delete cascade,
  constraint post_authors_author_id_fkey
    foreign key (author_id) references public.profiles (id) on delete cascade
);

create index post_authors_author_id_created_at_idx
  on public.post_authors (author_id, created_at desc);

create table public.anonymous_post_owners (
  post_id uuid not null,
  author_id uuid not null,
  created_at timestamptz not null default now(),
  constraint anonymous_post_owners_pkey primary key (post_id),
  constraint anonymous_post_owners_post_id_fkey
    foreign key (post_id) references public.posts (id) on delete cascade,
  constraint anonymous_post_owners_author_id_fkey
    foreign key (author_id) references public.profiles (id) on delete cascade
);

create index anonymous_post_owners_author_id_created_at_idx
  on public.anonymous_post_owners (author_id, created_at desc);

create table public.comments (
  id uuid not null default gen_random_uuid(),
  post_id uuid not null,
  author_id uuid null,
  parent_comment_id uuid null,
  content text not null,
  status text not null default 'published',
  edited_at timestamptz null,
  deleted_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint comments_pkey primary key (id),
  constraint comments_post_id_fkey
    foreign key (post_id) references public.posts (id) on delete cascade,
  constraint comments_author_id_fkey
    foreign key (author_id) references public.profiles (id) on delete set null,
  constraint comments_parent_comment_id_fkey
    foreign key (parent_comment_id) references public.comments (id) on delete cascade,
  constraint comments_status_chk
    check (status in ('published', 'hidden', 'removed', 'deleted')),
  constraint comments_content_length_chk
    check (char_length(btrim(content)) between 1 and 2000),
  constraint comments_deleted_status_chk
    check ((status = 'deleted') = (deleted_at is not null)),
  constraint comments_parent_not_self_chk
    check (parent_comment_id is null or parent_comment_id <> id)
);

create index comments_post_created_idx
  on public.comments (post_id, created_at, id)
  where status = 'published';

create index comments_parent_created_idx
  on public.comments (parent_comment_id, created_at, id)
  where status = 'published';

create index comments_author_created_idx
  on public.comments (author_id, created_at desc)
  where status = 'published' and author_id is not null;

create table public.reactions (
  id uuid not null default gen_random_uuid(),
  user_id uuid not null,
  post_id uuid null,
  comment_id uuid null,
  kind text not null default 'like',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint reactions_pkey primary key (id),
  constraint reactions_user_id_fkey
    foreign key (user_id) references public.profiles (id) on delete cascade,
  constraint reactions_post_id_fkey
    foreign key (post_id) references public.posts (id) on delete cascade,
  constraint reactions_comment_id_fkey
    foreign key (comment_id) references public.comments (id) on delete cascade,
  constraint reactions_target_xor_chk
    check (num_nonnulls(post_id, comment_id) = 1),
  constraint reactions_kind_chk
    check (kind in ('like', 'love', 'haha', 'wow', 'sad', 'angry'))
);

create unique index reactions_user_post_uidx
  on public.reactions (user_id, post_id)
  where post_id is not null;

create unique index reactions_user_comment_uidx
  on public.reactions (user_id, comment_id)
  where comment_id is not null;

create index reactions_post_kind_idx
  on public.reactions (post_id, kind)
  where post_id is not null;

create index reactions_comment_kind_idx
  on public.reactions (comment_id, kind)
  where comment_id is not null;

alter table public.posts enable row level security;
alter table public.post_authors enable row level security;
alter table public.anonymous_post_owners enable row level security;
alter table public.comments enable row level security;
alter table public.reactions enable row level security;
