-- VYRO advanced platform schema extension
-- Apply AFTER supabase-schema.sql in Supabase SQL Editor.
-- This migration creates data foundations only. External AI, streaming, payment,
-- push-notification, and WebRTC providers still require server-side integration.

create extension if not exists pgcrypto;

-- Media metadata. Actual bytes belong in Supabase Storage, never in Postgres rows.
create table if not exists public.media_assets (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  storage_bucket text not null,
  storage_path text not null,
  media_kind text not null check (media_kind in ('image','video','audio','document')),
  mime_type text not null,
  byte_size bigint not null check (byte_size > 0),
  visibility text not null default 'private' check (visibility in ('public','private')),
  width integer,
  height integer,
  duration_seconds numeric(10,2),
  created_at timestamptz not null default now(),
  unique(storage_bucket, storage_path)
);

create table if not exists public.stories (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  media_id uuid not null references public.media_assets(id) on delete cascade,
  caption text not null default '' check (char_length(caption) <= 500),
  visibility text not null default 'followers' check (visibility in ('public','followers')),
  expires_at timestamptz not null default (now() + interval '24 hours'),
  created_at timestamptz not null default now()
);

create table if not exists public.story_views (
  story_id uuid not null references public.stories(id) on delete cascade,
  viewer_id uuid not null references public.profiles(id) on delete cascade,
  viewed_at timestamptz not null default now(),
  primary key(story_id, viewer_id)
);

-- Messaging
create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  conversation_type text not null default 'direct' check (conversation_type in ('direct','group')),
  title text,
  created_by uuid not null references public.profiles(id) on delete restrict,
  created_at timestamptz not null default now()
);

create table if not exists public.conversation_members (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member' check (role in ('owner','admin','member')),
  joined_at timestamptz not null default now(),
  last_read_at timestamptz,
  primary key(conversation_id,user_id)
);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null default '' check (char_length(body) <= 10000),
  media_id uuid references public.media_assets(id) on delete set null,
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  deleted_at timestamptz,
  constraint message_has_content check (char_length(body) > 0 or media_id is not null)
);

-- Live rooms are provider-neutral. A server function must create provider rooms
-- and write provider_room_ref; never expose provider secrets to clients.
create table if not exists public.live_sessions (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 120),
  description text not null default '' check (char_length(description) <= 1000),
  status text not null default 'scheduled' check (status in ('scheduled','live','ended','cancelled')),
  scheduled_at timestamptz,
  started_at timestamptz,
  ended_at timestamptz,
  provider text,
  provider_room_ref text,
  created_at timestamptz not null default now()
);

create table if not exists public.live_participants (
  session_id uuid not null references public.live_sessions(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'viewer' check (role in ('host','speaker','viewer')),
  joined_at timestamptz not null default now(),
  left_at timestamptz,
  primary key(session_id,user_id)
);

-- Marketplace: listing and order records only; no payment is processed by this schema.
create table if not exists public.marketplace_listings (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 2 and 140),
  description text not null default '' check (char_length(description) <= 5000),
  category text not null,
  price numeric(12,2) not null check (price >= 0),
  currency char(3) not null default 'EGP',
  status text not null default 'draft' check (status in ('draft','published','paused','sold','removed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.listing_media (
  listing_id uuid not null references public.marketplace_listings(id) on delete cascade,
  media_id uuid not null references public.media_assets(id) on delete cascade,
  sort_order integer not null default 0,
  primary key(listing_id,media_id)
);

create table if not exists public.marketplace_orders (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.marketplace_listings(id) on delete restrict,
  buyer_id uuid not null references public.profiles(id) on delete restrict,
  seller_id uuid not null references public.profiles(id) on delete restrict,
  amount numeric(12,2) not null check (amount >= 0),
  currency char(3) not null default 'EGP',
  status text not null default 'requested' check (status in ('requested','accepted','declined','cancelled','completed','disputed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Creator tools and daily aggregates; metrics should be populated by trusted server jobs.
create table if not exists public.creator_profiles (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  display_category text,
  is_eligible boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.creator_analytics_daily (
  user_id uuid not null references public.profiles(id) on delete cascade,
  metric_date date not null,
  post_views bigint not null default 0 check (post_views >= 0),
  video_views bigint not null default 0 check (video_views >= 0),
  interactions bigint not null default 0 check (interactions >= 0),
  follower_delta bigint not null default 0,
  primary key(user_id,metric_date)
);

-- AI task ledger. Prompts/results are private to the requesting user.
create table if not exists public.ai_tasks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  task_kind text not null check (task_kind in ('caption','rewrite','translate','summarize','image_prompt','video_script')),
  status text not null default 'queued' check (status in ('queued','processing','completed','failed')),
  input_text text not null default '' check (char_length(input_text) <= 12000),
  output_text text,
  provider text,
  error_code text,
  created_at timestamptz not null default now(),
  completed_at timestamptz
);

-- Casual games: authoritative scores/results must be written by trusted server functions.
create table if not exists public.games (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  title text not null,
  description text not null default '',
  is_published boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.game_sessions (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null references public.games(id) on delete restrict,
  host_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'waiting' check (status in ('waiting','active','finished','cancelled')),
  created_at timestamptz not null default now(),
  ended_at timestamptz
);

create table if not exists public.game_participants (
  session_id uuid not null references public.game_sessions(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  score bigint not null default 0 check (score >= 0),
  joined_at timestamptz not null default now(),
  primary key(session_id,user_id)
);

-- Moderation reports
create table if not exists public.content_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  target_type text not null check (target_type in ('profile','post','comment','message','listing','story','live_session')),
  target_id uuid not null,
  reason text not null check (char_length(reason) between 3 and 1000),
  status text not null default 'pending' check (status in ('pending','reviewing','resolved','dismissed')),
  created_at timestamptz not null default now()
);

create index if not exists stories_expiry_idx on public.stories(expires_at);
create index if not exists messages_conversation_idx on public.messages(conversation_id,created_at desc);
create index if not exists live_sessions_status_idx on public.live_sessions(status,scheduled_at);
create index if not exists listings_status_created_idx on public.marketplace_listings(status,created_at desc);
create index if not exists orders_buyer_idx on public.marketplace_orders(buyer_id,created_at desc);
create index if not exists orders_seller_idx on public.marketplace_orders(seller_id,created_at desc);
create index if not exists ai_tasks_user_idx on public.ai_tasks(user_id,created_at desc);
create index if not exists reports_status_idx on public.content_reports(status,created_at);

-- SECURITY DEFINER helpers avoid recursive RLS checks on membership tables.
create or replace function public.is_conversation_member(p_conversation_id uuid)
returns boolean language sql stable security definer set search_path = public
as $
  select exists (
    select 1 from public.conversation_members m
    where m.conversation_id = p_conversation_id and m.user_id = auth.uid()
  );
$;

create or replace function public.is_conversation_creator(p_conversation_id uuid)
returns boolean language sql stable security definer set search_path = public
as $
  select exists (
    select 1 from public.conversations c
    where c.id = p_conversation_id and c.created_by = auth.uid()
  );
$;

create or replace function public.is_game_participant(p_session_id uuid)
returns boolean language sql stable security definer set search_path = public
as $
  select exists (
    select 1 from public.game_participants p
    where p.session_id = p_session_id and p.user_id = auth.uid()
  );
$;

-- RLS
alter table public.media_assets enable row level security;
alter table public.stories enable row level security;
alter table public.story_views enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.messages enable row level security;
alter table public.live_sessions enable row level security;
alter table public.live_participants enable row level security;
alter table public.marketplace_listings enable row level security;
alter table public.listing_media enable row level security;
alter table public.marketplace_orders enable row level security;
alter table public.creator_profiles enable row level security;
alter table public.creator_analytics_daily enable row level security;
alter table public.ai_tasks enable row level security;
alter table public.games enable row level security;
alter table public.game_sessions enable row level security;
alter table public.game_participants enable row level security;
alter table public.content_reports enable row level security;

-- Media owners can manage their metadata. Public media metadata is readable.
create policy "media owner or public read" on public.media_assets for select
using (visibility = 'public' or auth.uid() = owner_id);
create policy "media owners insert" on public.media_assets for insert to authenticated
with check (auth.uid() = owner_id);
create policy "media owners update" on public.media_assets for update to authenticated
using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
create policy "media owners delete" on public.media_assets for delete to authenticated
using (auth.uid() = owner_id);

create policy "stories visible while active" on public.stories for select
using (expires_at > now() and (visibility = 'public' or auth.uid() = owner_id));
create policy "story owners insert" on public.stories for insert to authenticated
with check (auth.uid() = owner_id);
create policy "story owners delete" on public.stories for delete to authenticated
using (auth.uid() = owner_id);
create policy "story views read by owner or viewer" on public.story_views for select to authenticated
using (auth.uid() = viewer_id or exists(select 1 from public.stories s where s.id = story_id and s.owner_id = auth.uid()));
create policy "users record own story views" on public.story_views for insert to authenticated
with check (auth.uid() = viewer_id);

-- Conversation membership is the access boundary for private messages.
create policy "members read conversations" on public.conversations for select to authenticated
using (public.is_conversation_member(id));
create policy "authenticated create conversations" on public.conversations for insert to authenticated
with check (auth.uid() = created_by);
create policy "members read membership" on public.conversation_members for select to authenticated
using (public.is_conversation_member(conversation_id));
create policy "creator adds initial members" on public.conversation_members for insert to authenticated
with check (auth.uid() = user_id or public.is_conversation_creator(conversation_id));
create policy "members update own membership" on public.conversation_members for update to authenticated
using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "members read messages" on public.messages for select to authenticated
using (exists(select 1 from public.conversation_members m where m.conversation_id = conversation_id and m.user_id = auth.uid()));
create policy "members send own messages" on public.messages for insert to authenticated
with check (auth.uid() = sender_id and exists(select 1 from public.conversation_members m where m.conversation_id = conversation_id and m.user_id = auth.uid()));
create policy "senders edit own messages" on public.messages for update to authenticated
using (auth.uid() = sender_id) with check (auth.uid() = sender_id);
create policy "senders delete own messages" on public.messages for delete to authenticated
using (auth.uid() = sender_id);

create policy "live sessions visible" on public.live_sessions for select
using (status in ('scheduled','live') or auth.uid() = host_id);
create policy "hosts create sessions" on public.live_sessions for insert to authenticated
with check (auth.uid() = host_id);
create policy "hosts update sessions" on public.live_sessions for update to authenticated
using (auth.uid() = host_id) with check (auth.uid() = host_id);
create policy "live participants visible to signed-in users" on public.live_participants for select to authenticated using (true);
create policy "users join as self" on public.live_participants for insert to authenticated
with check (auth.uid() = user_id);
create policy "users leave own session" on public.live_participants for update to authenticated
using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "published listings visible" on public.marketplace_listings for select
using (status = 'published' or auth.uid() = seller_id);
create policy "sellers create listings" on public.marketplace_listings for insert to authenticated
with check (auth.uid() = seller_id);
create policy "sellers update listings" on public.marketplace_listings for update to authenticated
using (auth.uid() = seller_id) with check (auth.uid() = seller_id);
create policy "sellers delete listings" on public.marketplace_listings for delete to authenticated
using (auth.uid() = seller_id);
create policy "listing media visible with listing" on public.listing_media for select
using (exists(select 1 from public.marketplace_listings l where l.id = listing_id and (l.status = 'published' or l.seller_id = auth.uid())));
create policy "seller manages listing media" on public.listing_media for all to authenticated
using (exists(select 1 from public.marketplace_listings l where l.id = listing_id and l.seller_id = auth.uid()))
with check (exists(select 1 from public.marketplace_listings l where l.id = listing_id and l.seller_id = auth.uid()));

-- Orders are readable by buyer/seller; creation and state transitions are server-only.
create policy "buyers and sellers read orders" on public.marketplace_orders for select to authenticated
using (auth.uid() = buyer_id or auth.uid() = seller_id);

create policy "creator reads own profile" on public.creator_profiles for select to authenticated
using (auth.uid() = user_id);
create policy "creator requests profile" on public.creator_profiles for insert to authenticated
with check (auth.uid() = user_id);
create policy "creator reads own analytics" on public.creator_analytics_daily for select to authenticated
using (auth.uid() = user_id);

create policy "users read own ai tasks" on public.ai_tasks for select to authenticated
using (auth.uid() = user_id);
create policy "users create own ai tasks" on public.ai_tasks for insert to authenticated
with check (auth.uid() = user_id);

create policy "published games visible" on public.games for select using (is_published = true);
create policy "participants read game sessions" on public.game_sessions for select to authenticated
using (public.is_game_participant(id) or auth.uid() = host_id);
create policy "users host game sessions" on public.game_sessions for insert to authenticated
with check (auth.uid() = host_id);
create policy "participants read participants" on public.game_participants for select to authenticated
using (public.is_game_participant(session_id));
create policy "users join as themselves" on public.game_participants for insert to authenticated
with check (auth.uid() = user_id);

create policy "reporters submit reports" on public.content_reports for insert to authenticated
with check (auth.uid() = reporter_id);
create policy "reporters read own reports" on public.content_reports for select to authenticated
using (auth.uid() = reporter_id);

-- Important: configure Storage bucket policies separately. Do not create public write access.
-- Important: server-side Edge Functions must validate all provider webhooks and privileged state changes.
