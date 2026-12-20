-- =====================================================================
-- Friction: daily swipe deck (run once in Supabase > SQL Editor)
-- =====================================================================
create table if not exists public.swipes (
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  card_id    text not null check (card_id ~ '^[A-Za-z0-9_-]{1,80}$'),
  yes        boolean not null,
  created_at timestamptz not null default now(),
  primary key (user_id, card_id)
);
create index if not exists swipes_card_idx on public.swipes(card_id);
alter table public.swipes enable row level security;
create policy swipes_read   on public.swipes for select using (true);
create policy swipes_insert on public.swipes for insert to authenticated with check (user_id = auth.uid() and not public.is_banned());
create policy swipes_update on public.swipes for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid() and not public.is_banned());
grant select on public.swipes to anon, authenticated;
grant insert, update on public.swipes to authenticated;

-- numbers for the admin page
create or replace function public.admin_swipe_stats(days int default 30) returns json
language plpgsql security definer set search_path = public as $$
declare since timestamptz := date_trunc('day', now()) - make_interval(days => greatest(1, least(days, 365)) - 1);
begin
  if not public.is_admin() then raise exception 'Admins only.'; end if;
  return json_build_object(
    'swipes', (select count(*) from public.swipes where created_at >= since),
    'swipers', (select count(distinct user_id) from public.swipes where created_at >= since),
    'yes_share', (select round(100.0 * avg(case when yes then 1 else 0 end)) from public.swipes where created_at >= since));
end $$;
revoke all on function public.admin_swipe_stats(int) from public, anon;
grant execute on function public.admin_swipe_stats(int) to authenticated;
