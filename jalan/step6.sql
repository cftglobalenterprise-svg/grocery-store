-- 金马伦小街 第六步：顾客「我的订单」页和订单追踪
-- 在 Supabase 的 SQL Editor 整个贴上，按 Run。可以重复跑。

-- 1. 订单加：专属链接码、每一步的记录、快递和单号
alter table public.orders add column if not exists token uuid not null default gen_random_uuid();
alter table public.orders add column if not exists steps jsonb not null default '[]'::jsonb;
alter table public.orders add column if not exists courier text not null default '';
alter table public.orders add column if not exists tracking text not null default '';
create unique index if not exists orders_token on public.orders(token);

-- 订单状态多了「打包中」「已寄出」
alter table public.orders drop constraint if exists orders_status_check;
alter table public.orders add constraint orders_status_check
  check (status in ('new','accepted','packing','shipped','done','cancelled'));
alter table public.orders drop constraint if exists orders_courier_len;
alter table public.orders add constraint orders_courier_len check (char_length(courier) <= 40 and char_length(tracking) <= 60);

-- 旧订单补上第一步
update public.orders set steps = jsonb_build_array(jsonb_build_object('s','new','at',created_at))
 where steps = '[]'::jsonb;

-- 2. 新订单自动记下「已下单」
create or replace function public.order_first_step() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.steps = jsonb_build_array(jsonb_build_object('s','new','at',now()));
  new.token = gen_random_uuid();
  return new;
end $$;
drop trigger if exists orders_first on public.orders;
create trigger orders_first before insert on public.orders for each row execute function public.order_first_step();

-- 状态一变就记一步；取消时把现货库存加回去
create or replace function public.order_status_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare l jsonb;
begin
  new.updated_at = now();
  new.token = old.token;
  if new.status <> old.status then
    new.steps = coalesce(old.steps, '[]'::jsonb) || jsonb_build_object('s', new.status, 'at', now());
  end if;
  if new.status = 'cancelled' and old.status <> 'cancelled' then
    for l in select * from jsonb_array_elements(old.items) loop
      if coalesce((l->>'pre')::boolean, false) = false then
        update public.products set stock = stock + (l->>'qty')::int
         where id = (l->>'id')::uuid and stock is not null;
      end if;
    end loop;
  end if;
  return new;
end $$;

-- 3. 商家按下一步（可以附照片、备注、快递和单号）
create or replace function public.order_advance(oid uuid, st text, photo text default '', shot timestamptz default null,
                                                memo text default '', cour text default '', trk text default '')
returns table (order_no bigint, order_status text)
language plpgsql security definer set search_path = public as $$
declare o record; ok boolean; extra jsonb := '{}'::jsonb;
begin
  select * into o from public.orders where id = oid for update;
  if not found or not public.can_edit(o.merchant_id) then raise exception '找不到这张订单'; end if;
  ok := case o.status
    when 'new'      then st in ('accepted','cancelled')
    when 'accepted' then st in ('packing','shipped','done','cancelled')
    when 'packing'  then st in ('shipped','done','cancelled')
    when 'shipped'  then st in ('done')
    else false end;
  if not ok then raise exception '这张订单现在不能改成这一步，请刷新再看'; end if;
  photo := coalesce(photo,''); memo := left(trim(coalesce(memo,'')), 120);
  if photo <> '' and photo !~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/product-photos/[0-9a-f-]{36}/[A-Za-z0-9._-]+$' then
    raise exception '照片地址不对';
  end if;
  update public.orders set status = st,
    courier = case when st = 'shipped' then left(trim(coalesce(cour,'')), 40) else courier end,
    tracking = case when st = 'shipped' then left(trim(coalesce(trk,'')), 60) else tracking end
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

-- 4. 顾客用专属链接看自己的订单（只看得到这一张，看不到电话）
create or replace function public.order_by_token(t uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('no', o.no, 'status', o.status, 'items', o.items, 'total', o.total,
    'quote', o.has_quote, 'name', o.customer_name, 'note', o.note, 'steps', o.steps,
    'courier', o.courier, 'tracking', o.tracking, 'created_at', o.created_at,
    'shop', m.name, 'shop_wa', m.whatsapp, 'stall', s.no)
  from public.orders o join public.merchants m on m.id = o.merchant_id
  left join public.stalls s on s.merchant_id = m.id
  where o.token = t limit 1
$$;
revoke all on function public.order_by_token(uuid) from public;
grant execute on function public.order_by_token(uuid) to anon, authenticated;

-- 5. 下单时把专属链接码交给顾客
drop function if exists public.place_order(uuid, jsonb, text, text, text);
create or replace function public.place_order(mid uuid, lines jsonb, cname text, contact text, cnote text)
returns table (order_no bigint, order_total numeric, quote boolean, order_token uuid)
language plpgsql security definer set search_path = public as $$
declare
  l jsonb; p record; q int; pid uuid;
  its jsonb := '[]'::jsonb; tot numeric := 0; hq boolean := false;
  c text := regexp_replace(coalesce(contact,''), '[^0-9+]', '', 'g');
  r record;
begin
  if not exists (select 1 from public.merchants m join public.stalls s on s.merchant_id = m.id
                 where m.id = mid and m.status = 'approved') then
    raise exception '这间店现在不能下单';
  end if;
  if jsonb_typeof(lines) <> 'array' or jsonb_array_length(lines) < 1 or jsonb_array_length(lines) > 20 then
    raise exception '袋子里的东西不对';
  end if;
  if char_length(c) < 8 or char_length(c) > 16 then raise exception '请填正确的电话号码'; end if;
  if (select count(*) from public.orders where merchant_id = mid and created_at > now() - interval '10 minutes') >= 30 then
    raise exception '这间店刚才收到太多订单，请过几分钟再试';
  end if;
  for l in select * from jsonb_array_elements(lines) loop
    begin
      pid := (l->>'id')::uuid; q := (l->>'qty')::int;
    exception when others then raise exception '袋子里的东西不对';
    end;
    if q is null or q < 1 or q > 99 then raise exception '数量要在 1 到 99 之间'; end if;
    select * into p from public.products where id = pid and merchant_id = mid for update;
    if not found or not p.active or p.draft then raise exception '有产品已经下架，请重新挑'; end if;
    if p.kind = 'stock' and p.stock is not null and p.stock < q then
      raise exception '「%」只剩 % 个', p.name, p.stock;
    end if;
    if p.kind = 'stock' and p.stock is not null then update public.products set stock = stock - q where id = pid; end if;
    its := its || jsonb_build_object('id', pid, 'name', p.name, 'qty', q, 'price', p.price,
                                     'pre', p.kind = 'preorder', 'lead', p.lead_days);
    if p.price is null then hq := true; else tot := tot + p.price * q; end if;
  end loop;
  insert into public.orders (merchant_id, items, total, has_quote, customer_name, customer_contact, note)
  values (mid, its, tot, hq, left(trim(coalesce(cname,'')), 40), c, left(trim(coalesce(cnote,'')), 200))
  returning no, total, has_quote, token into r;
  return query select r.no, r.total, r.has_quote, r.token;
end $$;
revoke all on function public.place_order(uuid, jsonb, text, text, text) from public;
grant execute on function public.place_order(uuid, jsonb, text, text, text) to anon, authenticated;

