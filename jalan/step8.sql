-- 金马伦小街 第八步：节庆市集区、商家奖励（摊位装饰）
-- 在 Supabase 的 SQL Editor 整个贴上，按 Run。可以重复跑。

-- 1. 节庆市集：只有一行设定，管理员在开发者后台改
create table if not exists public.festival (
  id         int primary key default 1 check (id = 1),
  is_on      boolean not null default true,
  title      text not null default '金马伦节庆市集' check (char_length(title) between 1 and 20),
  sub        text not null default '每个周末都有新活动' check (char_length(sub) <= 40),
  featured   int[] not null default '{}',
  updated_at timestamptz not null default now()
);
insert into public.festival (id) values (1) on conflict (id) do nothing;
alter table public.festival enable row level security;
revoke all on public.festival from anon, authenticated;
grant select on public.festival to anon, authenticated;
drop policy if exists fest_read on public.festival;
create policy fest_read on public.festival for select to anon, authenticated using (true);

create or replace function public.admin_set_festival(f_on boolean, f_title text, f_sub text, f_featured int[])
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '只有管理员可以改'; end if;
  update public.festival set is_on = coalesce(f_on, true),
    title = left(coalesce(nullif(trim(f_title), ''), '金马伦节庆市集'), 20),
    sub = left(trim(coalesce(f_sub, '')), 40),
    featured = coalesce(f_featured[1:2], '{}'),
    updated_at = now()
   where id = 1;
end $$;
revoke all on function public.admin_set_festival(boolean, text, text, int[]) from public;
grant execute on function public.admin_set_festival(boolean, text, text, int[]) to authenticated;

-- 2. 商家奖励：完成的订单越多，解锁越多摊位装饰
alter table public.merchants add column if not exists decos text[] not null default '{}';
alter table public.merchants add column if not exists reward_bonus int not null default 0 check (reward_bonus between 0 and 1000);

create or replace function public.reward_count(mid uuid) returns int
language sql stable security definer set search_path = public as $$
  select (select count(*)::int from public.orders where merchant_id = mid and status = 'done')
       + coalesce((select reward_bonus from public.merchants where id = mid), 0)
$$;
revoke all on function public.reward_count(uuid) from public;

-- 装饰和需要的完成订单数（改这里就能调整）
create or replace function public.reward_unlocked(mid uuid) returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(k), '{}') from (values ('flag',1),('lantern',3),('plant',5),('gold',10),('neon',20),('star',50)) r(k,n)
   where n <= public.reward_count(mid)
$$;
revoke all on function public.reward_unlocked(uuid) from public;

create or replace function public.my_rewards(mid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.can_edit(mid) then raise exception '找不到这个摊位'; end if;
  return jsonb_build_object('count', public.reward_count(mid), 'unlocked', to_jsonb(public.reward_unlocked(mid)));
end $$;
revoke all on function public.my_rewards(uuid) from public;
grant execute on function public.my_rewards(uuid) to authenticated;

-- 只能挂已经解锁的装饰
create or replace function public.decos_check() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.decos := coalesce(new.decos, '{}');
  if not (new.decos <@ public.reward_unlocked(new.id)) then
    raise exception '有装饰还没解锁';
  end if;
  return new;
end $$;
drop trigger if exists merchants_decos on public.merchants;
create trigger merchants_decos before update of decos on public.merchants
  for each row when (new.decos is distinct from old.decos) execute function public.decos_check();
grant update (decos) on public.merchants to authenticated;

-- 管理员可以送「奖励单数」（测试或奖励用）
create or replace function public.admin_set_bonus(mid uuid, n int) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '只有管理员可以改'; end if;
  update public.merchants set reward_bonus = greatest(0, least(1000, coalesce(n, 0))) where id = mid;
end $$;
revoke all on function public.admin_set_bonus(uuid, int) from public;
grant execute on function public.admin_set_bonus(uuid, int) to authenticated;

do $$ begin
  begin alter publication supabase_realtime add table public.festival; exception when others then null; end;
end $$;
