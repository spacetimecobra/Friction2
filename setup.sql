-- =====================================================================
-- Friction: database setup for Supabase
-- Paste this whole file into Supabase > SQL Editor > New query > Run.
-- Safe to run once on a new project.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------- who is an admin / who is banned ----------
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
create table if not exists public.banned (
  user_id uuid primary key references auth.users(id) on delete cascade,
  reason  text check (char_length(reason) <= 200),
  at      timestamptz not null default now()
);

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;
create or replace function public.is_banned() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.banned where user_id = auth.uid());
$$;

-- ---------- public profiles (display name + builder info) ----------
create table if not exists public.profiles (
  id         uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  name       text not null default '' check (char_length(name) <= 40),
  bio        text not null default '' check (char_length(bio) <= 90),
  link       text not null default '' check (link = '' or (link ~ '^https://\S+$' and char_length(link) <= 200)),
  created_at timestamptz not null default now()
);

-- ---------- private settings (your place, for "Near you") ----------
create table if not exists public.prefs (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  place   text not null default '' check (char_length(place) <= 60)
);

-- ---------- problems ----------
create table if not exists public.problems (
  id          text primary key default gen_random_uuid()::text check (id ~ '^[A-Za-z0-9_-]{1,80}$'),
  src         text not null default 'user' check (src in ('user','friction')),
  title       text not null check (char_length(title) between 12 and 200),
  tag         text not null default 'Everyday' check (char_length(tag) <= 30),
  place       text not null default '' check (char_length(place) <= 60),
  who         text not null default '' check (char_length(who) <= 60),
  often       text not null default '' check (char_length(often) <= 30),
  author      uuid default auth.uid() references auth.users(id) on delete set null,
  created_at  timestamptz not null default now(),
  claimed_by  uuid references auth.users(id) on delete set null,
  claimed_at  timestamptz,
  building_at timestamptz,
  fix_link    text check (fix_link is null or (fix_link ~ '^https://\S+$' and char_length(fix_link) <= 200)),
  fix_note    text check (fix_note is null or char_length(fix_note) <= 140),
  fix_by      uuid references auth.users(id) on delete set null,
  fix_at      timestamptz,
  hidden      boolean not null default false
);

-- ---------- me-too votes (one per person per problem) ----------
create table if not exists public.votes (
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  problem_id  text not null check (problem_id ~ '^[A-Za-z0-9_-]{1,80}$'),
  pain        smallint not null check (pain between 1 and 10),
  created_at  timestamptz not null default now(),
  verified_at timestamptz,
  primary key (user_id, problem_id)
);

-- ---------- workarounds ----------
create table if not exists public.workarounds (
  id         uuid primary key default gen_random_uuid(),
  problem_id text not null check (problem_id ~ '^[A-Za-z0-9_-]{1,80}$'),
  body       text not null check (char_length(body) between 8 and 300),
  author     uuid default auth.uid() references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  hidden     boolean not null default false
);

-- ---------- follows (private) ----------
create table if not exists public.follows (
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  problem_id text not null check (problem_id ~ '^[A-Za-z0-9_-]{1,80}$'),
  created_at timestamptz not null default now(),
  primary key (user_id, problem_id)
);

-- ---------- reports (only admins can read) ----------
create table if not exists public.reports (
  id         uuid primary key default gen_random_uuid(),
  kind       text not null check (kind in ('problem','workaround')),
  target_id  text not null check (char_length(target_id) <= 80),
  reason     text not null default '' check (char_length(reason) <= 200),
  reporter   uuid default auth.uid() references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  resolved   boolean not null default false
);

-- ---------- visit counting (no names, no IP addresses) ----------
create table if not exists public.events (
  id      bigint generated always as identity primary key,
  at      timestamptz not null default now(),
  visitor text not null check (visitor ~ '^[a-z0-9]{8,24}$'),
  kind    text not null check (kind in ('view','signup','post','vote','workaround','claim','fix')),
  path    text not null default '' check (char_length(path) <= 40),
  ref     text not null default '' check (char_length(ref) <= 100),
  device  text not null default '' check (device in ('','phone','tablet','desktop'))
);
create index if not exists events_at_idx on public.events(at);
create index if not exists votes_problem_idx on public.votes(problem_id);
create index if not exists works_problem_idx on public.workarounds(problem_id);

-- =====================================================================
-- Rate limits (stop one account flooding the site)
-- =====================================================================
create or replace function public.limit_rate() returns trigger
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if public.is_admin() then return new; end if;
  if tg_table_name = 'problems' then
    select count(*) into n from public.problems where author = auth.uid() and created_at > now() - interval '1 day';
    if n >= 10 then raise exception 'Daily limit reached: you can post 10 problems a day.'; end if;
  elsif tg_table_name = 'workarounds' then
    select count(*) into n from public.workarounds where author = auth.uid() and created_at > now() - interval '1 day';
    if n >= 30 then raise exception 'Daily limit reached: you can share 30 workarounds a day.'; end if;
  elsif tg_table_name = 'reports' then
    select count(*) into n from public.reports where reporter = auth.uid() and created_at > now() - interval '1 day';
    if n >= 20 then raise exception 'Daily limit reached for reports.'; end if;
  end if;
  return new;
end $$;
drop trigger if exists problems_rate on public.problems;
create trigger problems_rate before insert on public.problems for each row execute function public.limit_rate();
drop trigger if exists works_rate on public.workarounds;
create trigger works_rate before insert on public.workarounds for each row execute function public.limit_rate();
drop trigger if exists reports_rate on public.reports;
create trigger reports_rate before insert on public.reports for each row execute function public.limit_rate();

-- =====================================================================
-- Row-level security: who can read and write what
-- =====================================================================
alter table public.admins      enable row level security;
alter table public.banned      enable row level security;
alter table public.profiles    enable row level security;
alter table public.prefs       enable row level security;
alter table public.problems    enable row level security;
alter table public.votes       enable row level security;
alter table public.workarounds enable row level security;
alter table public.follows     enable row level security;
alter table public.reports     enable row level security;
alter table public.events      enable row level security;

-- admins / banned: only admins see or change them
create policy admins_read on public.admins for select using (public.is_admin() or user_id = auth.uid());
create policy banned_admin on public.banned for all using (public.is_admin()) with check (public.is_admin());

-- profiles: everyone reads; you write your own
create policy profiles_read   on public.profiles for select using (true);
create policy profiles_insert on public.profiles for insert to authenticated with check (id = auth.uid() and not public.is_banned());
create policy profiles_update on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid() and not public.is_banned());
create policy profiles_admin  on public.profiles for update using (public.is_admin()) with check (public.is_admin());

-- prefs: private to you
create policy prefs_own on public.prefs for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- problems: everyone reads visible ones; you post your own; claims and fixes go through the functions below
create policy problems_read   on public.problems for select using (not hidden or public.is_admin() or author = auth.uid());
create policy problems_insert on public.problems for insert to authenticated with check (
  author = auth.uid() and src = 'user' and not public.is_banned() and not hidden
  and claimed_by is null and fix_link is null and fix_by is null and building_at is null);
create policy problems_delete_own on public.problems for delete to authenticated using (author = auth.uid() and src = 'user');
create policy problems_admin_upd  on public.problems for update using (public.is_admin()) with check (public.is_admin());
create policy problems_admin_del  on public.problems for delete using (public.is_admin());

-- votes: everyone reads (counts); you change only your own
create policy votes_read   on public.votes for select using (true);
create policy votes_insert on public.votes for insert to authenticated with check (user_id = auth.uid() and not public.is_banned());
create policy votes_update on public.votes for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid() and not public.is_banned());
create policy votes_delete on public.votes for delete to authenticated using (user_id = auth.uid());

-- workarounds
create policy works_read   on public.workarounds for select using (not hidden or public.is_admin() or author = auth.uid());
create policy works_insert on public.workarounds for insert to authenticated with check (author = auth.uid() and not public.is_banned() and not hidden);
create policy works_delete on public.workarounds for delete to authenticated using (author = auth.uid() or public.is_admin());
create policy works_admin  on public.workarounds for update using (public.is_admin()) with check (public.is_admin());

-- follows: private
create policy follows_own on public.follows for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- reports: anyone signed in can file; only admins read and resolve
create policy reports_insert on public.reports for insert to authenticated with check (reporter = auth.uid() and not resolved and not public.is_banned());
create policy reports_admin  on public.reports for select using (public.is_admin());
create policy reports_admin_upd on public.reports for update using (public.is_admin()) with check (public.is_admin());
create policy reports_admin_del on public.reports for delete using (public.is_admin());

-- events: anyone can add a visit; only admins read
create policy events_insert on public.events for insert to anon, authenticated with check (true);
create policy events_admin  on public.events for select using (public.is_admin());

grant usage on schema public to anon, authenticated;
grant select on public.profiles, public.problems, public.votes, public.workarounds to anon, authenticated;
grant insert, update, delete on public.profiles, public.prefs, public.problems, public.votes, public.workarounds, public.follows, public.reports to authenticated;
grant select on public.prefs, public.follows, public.reports, public.events, public.admins, public.banned to authenticated;
grant insert on public.events to anon, authenticated;
grant insert, update, delete on public.banned to authenticated;

-- =====================================================================
-- Builder actions (checked on the server so nobody can fake them)
-- =====================================================================
create or replace function public.claim_problem(pid text, ptitle text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  if public.is_banned() then raise exception 'This account can''t do that.'; end if;
  if pid like 'f\_%' then
    insert into public.problems (id, src, title, author)
    values (pid, 'friction', left(coalesce(nullif(ptitle,''),'Problem from the daily edition'), 200), null)
    on conflict (id) do nothing;
  end if;
  update public.problems set claimed_by = auth.uid(), claimed_at = now()
   where id = pid and claimed_by is null and fix_link is null;
  if not found then raise exception 'Someone already claimed this one.'; end if;
end $$;

create or replace function public.release_claim(pid text) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.problems set claimed_by = null, claimed_at = null, building_at = null
   where id = pid and claimed_by = auth.uid() and fix_link is null;
end $$;

create or replace function public.mark_building(pid text) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.problems set building_at = now() where id = pid and claimed_by = auth.uid() and building_at is null;
end $$;

create or replace function public.post_fix(pid text, plink text, pnote text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if plink !~ '^https://\S+$' or char_length(plink) > 200 then raise exception 'The link must start with https://'; end if;
  update public.problems set fix_link = plink, fix_note = left(coalesce(pnote,''),140), fix_by = auth.uid(), fix_at = now(),
         building_at = coalesce(building_at, now())
   where id = pid and claimed_by = auth.uid() and fix_link is null;
  if not found then raise exception 'Only the person who claimed this can post a fix.'; end if;
end $$;

revoke all on function public.claim_problem(text,text), public.release_claim(text), public.mark_building(text), public.post_fix(text,text,text) from public, anon;
grant execute on function public.claim_problem(text,text), public.release_claim(text), public.mark_building(text), public.post_fix(text,text,text) to authenticated;
grant execute on function public.is_admin(), public.is_banned() to anon, authenticated;

-- =====================================================================
-- Admin page numbers
-- =====================================================================
create or replace function public.admin_stats(days int default 30) returns json
language plpgsql security definer set search_path = public as $$
declare since timestamptz := date_trunc('day', now()) - make_interval(days => greatest(1, least(days, 365)) - 1);
        result json;
begin
  if not public.is_admin() then raise exception 'Admins only.'; end if;
  with d as (select generate_series(since, date_trunc('day', now()), interval '1 day') as day),
  ev as (select * from public.events where at >= since),
  daily as (
    select d.day,
      (select count(*) from ev where kind='view' and date_trunc('day',ev.at)=d.day) as views,
      (select count(distinct visitor) from ev where date_trunc('day',ev.at)=d.day) as visitors,
      (select count(*) from public.profiles p where date_trunc('day',p.created_at)=d.day) as signups,
      (select count(*) from public.problems p where p.src='user' and date_trunc('day',p.created_at)=d.day) as posts,
      (select count(*) from public.votes v where date_trunc('day',v.created_at)=d.day) as votes,
      (select count(*) from public.workarounds w where date_trunc('day',w.created_at)=d.day) as workarounds
    from d order by d.day)
  select json_build_object(
    'since', since,
    'daily', (select json_agg(daily) from daily),
    'totals', json_build_object(
      'visitors', (select count(distinct visitor) from ev),
      'views', (select count(*) from ev where kind='view'),
      'returning', (select count(*) from (select visitor from ev group by visitor having count(distinct date_trunc('day',at)) > 1) r),
      'accounts', (select count(*) from public.profiles),
      'named_accounts', (select count(*) from public.profiles where name <> ''),
      'problems', (select count(*) from public.problems where src='user'),
      'votes', (select count(*) from public.votes),
      'workarounds', (select count(*) from public.workarounds),
      'claimed', (select count(*) from public.problems where claimed_by is not null),
      'fixes', (select count(*) from public.problems where fix_link is not null),
      'open_reports', (select count(*) from public.reports where not resolved),
      'banned', (select count(*) from public.banned)),
    'tabs', (select json_agg(t) from (select path, count(*) as n from ev where kind='view' group by path order by n desc limit 12) t),
    'refs', (select json_agg(t) from (select coalesce(nullif(ref,''),'Direct / unknown') as ref, count(distinct visitor) as n from ev group by 1 order by n desc limit 10) t),
    'devices', (select json_agg(t) from (select coalesce(nullif(device,''),'unknown') as device, count(distinct visitor) as n from ev group by 1 order by n desc) t)
  ) into result;
  return result;
end $$;
revoke all on function public.admin_stats(int) from public, anon;
grant execute on function public.admin_stats(int) to authenticated;

-- =====================================================================
-- Live updates
-- =====================================================================
do $$ begin
  begin alter publication supabase_realtime add table public.problems; exception when others then null; end;
  begin alter publication supabase_realtime add table public.votes; exception when others then null; end;
  begin alter publication supabase_realtime add table public.workarounds; exception when others then null; end;
  begin alter publication supabase_realtime add table public.profiles; exception when others then null; end;
end $$;

-- =====================================================================
-- LAST STEP (do this after creating your admin login, see SETUP.md):
--   insert into public.admins (user_id)
--   select id from auth.users where email = 'YOUR-ADMIN-EMAIL@example.com';
-- =====================================================================
