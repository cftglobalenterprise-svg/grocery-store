-- 金马伦小街 第七步：已送达、顾客「我收到了」、7 天自动完成、手机扫条码传到电脑
-- 在 Supabase 的 SQL Editor 整个贴上，按 Run。可以重复跑。

-- 1. 订单多一个状态「已送达」
alter table public.orders drop constraint if exists orders_status_check;
alter table public.orders add constraint orders_status_check
  check (status in ('new','accepted','packing','shipped','delivered','done','cancelled'));

-- 2. 商家按下一步：多了 已寄出 → 已送达 → 已完成
create or replace function public.order_advance(oid uuid, st text, photo text default '', shot timestamptz default null,
                                                memo text default '', cour text default '', trk text default '')
returns table (order_no bigint, order_status text)
language plpgsql security definer set search_path = public as $$
declare o record; ok boolean; extra jsonb := '{}'::jsonb;
begin
  select * into o from public.orders where id = oid for update;
  if not found or not public.can_edit(o.merchant_id) then raise exception '找不到这张订单'; end if;
  ok := case o.status
    when 'new'       then st in ('accepted','cancelled')
    when 'accepted'  then st in ('packing','shipped','done','cancelled')
    when 'packing'   then st in ('shipped','done','cancelled')
    when 'shipped'   then st in ('delivered','done')
    when 'delivered' then st in ('done')
    else false end;
  if not ok then raise exception '这张订单现在不能改成这一步，请刷新再看'; end if;
  photo := coalesce(photo,''); memo := left(trim(coalesce(memo,'')), 120);
  if photo <> '' and photo !~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/product-photos/(scan/)?[0-9a-f-]{36}/[A-Za-z0-9._-]+$' then
    raise exception '照片地址不对';
  end if;
  update public.orders set status = st,
    courier = case when st = 'shipped' then left(trim(coalesce(cour,'')), 40) else courier end,
    tracking = case when st = 'shipped' then left(regexp_replace(coalesce(trk,''), '\s', '', 'g'), 60) else tracking end
   where id = oid;
  if photo <> '' then extra := extra || jsonb_build_object('photo', photo, 'shot', shot); end if;
  if memo <> '' then extra := extra || jsonb_build_object('note', memo); end if;
  if extra <> '{}'::jsonb then
    update public.orders set steps = jsonb_set(steps, array[(jsonb_array_length(steps) - 1)::text], (steps -> -1) || extra)
     where id = oid;
  end if;
  return query select o.no, st;
end $$;
revoke all on function public.order_advance(uuid, text, text, timestamptz, text, text, text) from public;
grant execute on function public.order_advance(uuid, text, text, timestamptz, text, text, text) to authenticated;

-- 3. 寄出或送达 7 天后，顾客没按「我收到了」就自动完成
create or replace function public.order_autodone_one(oid uuid) returns void
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  update public.orders set status = 'done'
   where id = oid and status in ('shipped','delivered') and updated_at < now() - interval '7 days';
  get diagnostics n = row_count;
  if n > 0 then
    update public.orders set steps = jsonb_set(steps, array[(jsonb_array_length(steps) - 1)::text], (steps -> -1) || '{"auto":true}'::jsonb)
     where id = oid;
  end if;
end $$;
revoke all on function public.order_autodone_one(uuid) from public;

create or replace function public.orders_autodone() returns int
language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  for r in select id from public.orders
            where status in ('shipped','delivered') and updated_at < now() - interval '7 days'
              and public.can_edit(merchant_id) limit 200 loop
    perform public.order_autodone_one(r.id); n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.orders_autodone() from public;
grant execute on function public.orders_autodone() to authenticated;

-- 4. 顾客用专属链接看订单（看之前先检查要不要自动完成）
drop function if exists public.order_by_token(uuid);
create or replace function public.order_by_token(t uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare oid uuid; res jsonb;
begin
  select id into oid from public.orders where token = t;
  if oid is null then return null; end if;
  perform public.order_autodone_one(oid);
  select jsonb_build_object('no', o.no, 'status', o.status, 'items', o.items, 'total', o.total,
    'quote', o.has_quote, 'name', o.customer_name, 'note', o.note, 'steps', o.steps,
    'courier', o.courier, 'tracking', o.tracking, 'created_at', o.created_at, 'updated_at', o.updated_at,
    'shop', m.name, 'shop_wa', m.whatsapp, 'stall', s.no)
   into res
   from public.orders o join public.merchants m on m.id = o.merchant_id
   left join public.stalls s on s.merchant_id = m.id
   where o.id = oid;
  return res;
end $$;
revoke all on function public.order_by_token(uuid) from public;
grant execute on function public.order_by_token(uuid) to anon, authenticated;

-- 5. 顾客按「我收到了」（可以附开箱照片）
create or replace function public.order_received(t uuid, photo text default '', shot timestamptz default null)
returns text
language plpgsql security definer set search_path = public as $$
declare o record; extra jsonb := '{"by":"customer"}'::jsonb;
begin
  select * into o from public.orders where token = t for update;
  if not found then raise exception '找不到这张订单'; end if;
  if o.status = 'done' then return 'done'; end if;
  if o.status not in ('shipped','delivered') then raise exception '店家还没寄出，现在还不能按收到'; end if;
  photo := coalesce(photo,'');
  if photo <> '' and photo !~ ('^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/product-photos/recv/' || t::text || '/[A-Za-z0-9._-]+$') then
    raise exception '照片地址不对';
  end if;
  update public.orders set status = 'done' where id = o.id;
  if photo <> '' then extra := extra || jsonb_build_object('photo', photo, 'shot', shot); end if;
  update public.orders set steps = jsonb_set(steps, array[(jsonb_array_length(steps) - 1)::text], (steps -> -1) || extra)
   where id = o.id;
  return 'done';
end $$;
revoke all on function public.order_received(uuid, text, timestamptz) from public;
grant execute on function public.order_received(uuid, text, timestamptz) to anon, authenticated;

-- 6. 电脑出 QR 码，手机扫条码后把单号和面单照片传回电脑
create table if not exists public.scan_sessions (
  id         uuid primary key default gen_random_uuid(),
  owner      uuid not null default auth.uid(),
  code       text not null default '' check (char_length(code) <= 80),
  shot_at    timestamptz,
  photo_url  text not null default '' check (photo_url = '' or photo_url ~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/product-photos/scan/[0-9a-f-]{36}/[A-Za-z0-9._-]+$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.scan_sessions enable row level security;
revoke all on public.scan_sessions from anon, authenticated;
grant select, insert, delete on public.scan_sessions to authenticated;
drop policy if exists sc_read on public.scan_sessions;
create policy sc_read on public.scan_sessions for select to authenticated using (owner = auth.uid());
drop policy if exists sc_ins on public.scan_sessions;
create policy sc_ins on public.scan_sessions for insert to authenticated with check (owner = auth.uid());
drop policy if exists sc_del on public.scan_sessions;
create policy sc_del on public.scan_sessions for delete to authenticated using (owner = auth.uid());

-- 手机那边不用登录：有 QR 码里的号码就能传，30 分钟内有效
alter table public.scan_sessions add column if not exists shot_at timestamptz;
drop function if exists public.scan_push(uuid, text, text);
create or replace function public.scan_push(sid uuid, c text, photo text default '', shot timestamptz default null) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  photo := coalesce(photo,'');
  if photo <> '' and photo !~ ('^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/product-photos/scan/' || sid::text || '/[A-Za-z0-9._-]+$') then
    raise exception '照片地址不对';
  end if;
  update public.scan_sessions
     set code = case when coalesce(c,'') <> '' then left(regexp_replace(c, '\s', '', 'g'), 80) else code end,
         photo_url = case when photo <> '' then photo else photo_url end,
         shot_at = case when photo <> '' then shot else shot_at end,
         updated_at = now()
   where id = sid and created_at > now() - interval '30 minutes';
  if not found then raise exception '这个扫码页已经过期，请在电脑上重新按一次「用手机扫」'; end if;
  return true;
end $$;
revoke all on function public.scan_push(uuid, text, text, timestamptz) from public;
grant execute on function public.scan_push(uuid, text, text, timestamptz) to anon, authenticated;

-- 每个商家最多留 20 个扫码记录，旧的自动删
create or replace function public.scan_limit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  delete from public.scan_sessions where owner = new.owner and created_at < now() - interval '1 day';
  if (select count(*) from public.scan_sessions where owner = new.owner) >= 20 then
    raise exception '扫码太频繁，请稍后再试';
  end if;
  return new;
end $$;
drop trigger if exists scan_limit on public.scan_sessions;
create trigger scan_limit before insert on public.scan_sessions for each row execute function public.scan_limit();

-- 7. 照片：顾客开箱照、手机扫码的面单照，不用登录也能传，但只能传进对应订单或扫码页的资料夹
create or replace function public.anon_upload_ok(path text) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare f text[] := string_to_array(path, '/'); u uuid;
begin
  if array_length(f, 1) <> 3 then return false; end if;
  begin u := f[2]::uuid; exception when others then return false; end;
  if f[1] = 'recv' then
    return exists (select 1 from public.orders where token = u and status in ('shipped','delivered'));
  elsif f[1] = 'scan' then
    return exists (select 1 from public.scan_sessions where id = u and created_at > now() - interval '30 minutes');
  end if;
  return false;
end $$;
revoke all on function public.anon_upload_ok(text) from public;
grant execute on function public.anon_upload_ok(text) to anon, authenticated;

drop policy if exists "photos insert recv scan" on storage.objects;
create policy "photos insert recv scan" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'product-photos' and public.anon_upload_ok(name));

do $$ begin
  begin alter publication supabase_realtime add table public.scan_sessions; exception when others then null; end;
end $$;
