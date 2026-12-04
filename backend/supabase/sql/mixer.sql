-- Mixer backend schema (reference copy of what is deployed to the fillsign Supabase project).
-- Applied as migrations: mixer_init, mixer_ai_usage, mixer_ai_global_cap, mixer_garnish_photo_notify.

create table if not exists public.mixer_teams (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 60),
  join_code text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.mixer_members (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.mixer_teams(id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 40),
  avatar_emoji text not null default '🍸' check (char_length(avatar_emoji) <= 8),
  avatar_color text not null default '#D9468F' check (avatar_color ~ '^#[0-9A-Fa-f]{6}$'),
  role text not null default 'bartender' check (role in ('manager','bartender')),
  token_hash text not null unique,
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);

create table if not exists public.mixer_recipes (
  id uuid primary key,
  team_id uuid not null references public.mixer_teams(id) on delete cascade,
  data jsonb not null,
  version int not null default 1,
  updated_by uuid references public.mixer_members(id) on delete set null,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false
);

create table if not exists public.mixer_changes (
  id bigint generated always as identity primary key,
  team_id uuid not null references public.mixer_teams(id) on delete cascade,
  recipe_id uuid not null,
  recipe_name text not null,
  member_id uuid references public.mixer_members(id) on delete set null,
  kind text not null check (kind in ('added','edited','deleted','photo')),
  summary text not null,
  details jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.mixer_garnish_photos (
  team_id uuid not null references public.mixer_teams(id) on delete cascade,
  garnish_key text not null check (char_length(garnish_key) <= 60),
  photo_url text not null,
  updated_by uuid references public.mixer_members(id) on delete set null,
  updated_at timestamptz not null default now(),
  primary key (team_id, garnish_key)
);

create table if not exists public.mixer_ai_usage (
  member_id uuid not null references public.mixer_members(id) on delete cascade,
  day date not null default current_date,
  calls int not null default 0,
  primary key (member_id, day)
);

create table if not exists public.mixer_ai_global (
  day date primary key default current_date,
  calls int not null default 0
);

-- RLS on everywhere, no client policies: all access goes through the security-definer RPCs below.
alter table public.mixer_teams enable row level security;
alter table public.mixer_members enable row level security;
alter table public.mixer_recipes enable row level security;
alter table public.mixer_changes enable row level security;
alter table public.mixer_garnish_photos enable row level security;
alter table public.mixer_ai_usage enable row level security;
alter table public.mixer_ai_global enable row level security;

-- RPCs (bodies as deployed; see the Supabase dashboard for the live definitions):
--   mixer_create_team(p_team_name, p_display_name, p_emoji, p_color, p_token) -> {team, member}
--   mixer_join_team(p_code, p_display_name, p_emoji, p_color, p_token)        -> {team, member}
--   mixer_update_profile(p_token, p_display_name, p_emoji, p_color)           -> {team, member}
--   mixer_sync(p_token, p_since)  -> {team, member, server_time, members, recipes (changed since), changes (since), garnish_photos}
--   mixer_save_recipe(p_token, p_recipe, p_kind, p_summary, p_details, p_notify) -> recipe row (version bumped, change logged)
--   mixer_seed_recipes(p_token, p_recipes)                                     -> int
--   mixer_delete_recipe(p_token, p_id)                                         -> void (soft delete + change logged)
--   mixer_set_garnish_photo(p_token, p_key, p_url, p_name)                     -> void (change logged as 'photo')
--   mixer_leave_team(p_token)                                                  -> void
--   mixer_team_exists(p_id)                                                    -> bool (storage upload policy)
--   mixer_ai_check(p_token, p_daily_limit)  [service_role only]                -> {ok, member_id, name, calls_today}
--   mixer_ai_global_tick(p_limit)           [service_role only]                -> bool
-- Tokens: the device generates 32 random bytes; the server stores encode(digest(token,'sha256'),'hex').

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('mixer-photos', 'mixer-photos', true, 3145728, array['image/jpeg','image/png','image/heic'])
on conflict (id) do nothing;

create policy "mixer photos upload" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'mixer-photos' and public.mixer_team_exists((storage.foldername(name))[1]));

-- Migration mixer_league_progress: weekly league and streaks for the gamified app.
alter table public.mixer_members
  add column if not exists total_xp int not null default 0 check (total_xp between 0 and 10000000),
  add column if not exists weekly_xp int not null default 0 check (weekly_xp between 0 and 1000000),
  add column if not exists xp_week date,
  add column if not exists streak int not null default 0 check (streak between 0 and 100000),
  add column if not exists level_title text;
-- mixer_member_json now also returns total_xp, weekly_xp, xp_week, streak, level_title (so mixer_sync's members carry them).
--   mixer_report_progress(p_token, p_total_xp, p_weekly_xp, p_week, p_streak, p_level_title) -> void
--     Values are clamped; p_week must be within the last 8 days. Execute granted to anon, authenticated.
