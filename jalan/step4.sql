-- 第四步：订单、上下架、库存、今日特价（整段贴上，按 Run 一次）

-- 产品：上架/下架、库存（空着就是不限）
alter table public.products add column if not exists active boolean not null default true;
alter table public.products add column if not exists stock int check (stock is null or stock between 0 and 99999);

-- 摊位：今日特价
alter table public.merchants add column if not exists special text not null default '' check (char_length(special) <= 40);
grant update (special) on public.merchants to authenticated;

-- 订单
create table if not exists public.orders (
  id               uuid primary key default gen_random_uuid(),
  no               bigint generated always as identity,
  merchant_id      uuid not null references public.merchants(id) on delete cascade,
  items            jsonb not null,
  total            numeric(10,2) not null default 0,
  has_quote        boolean not null default false,
  customer_name    text not null default '' check (char_length(customer_name) <= 40),
  customer_contact text not null check (char_length(customer_contact) between 8 and 16),
  note             text not null default '' check (char_length(note) <= 200),
  status           text not null default 'new' check (status in ('new','accepted','done','cancelled')),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
create index if not exists orders_merchant on public.orders(merchant_id, created_at desc);

alter table public.orders enable row level security;
revoke all on public.orders from anon, authenticated;
grant select on public.orders to authenticated;
grant update (status) on public.orders to authenticated;

drop policy if exists o_read on public.orders;
create policy o_read on public.orders for select to authenticated using (public.can_edit(merchant_id));
drop policy if exists o_update on public.orders;
create policy o_update on public.orders for update to authenticated
  using (public.can_edit(merchant_id)) with check (public.can_edit(merchant_id));

-- 取消订单时，把库存加回去
create or replace function public.order_status_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare l jsonb;
begin
  new.updated_at = now();
  if new.status = 'cancelled' and old.status <> 'cancelled' then
    for l in select * from jsonb_array_elements(old.items) loop
      update public.products set stock = stock + (l->>'qty')::int
       where id = (l->>'id')::uuid and stock is not null;
    end loop;
  end if;
  return new;
end $$;
drop trigger if exists orders_status on public.orders;
create trigger orders_status before update on public.orders for each row execute function public.order_status_change();

-- 顾客下单：价钱和库存都在这里算，顾客改不了
create or replace function public.place_order(mid uuid, lines jsonb, cname text, contact text, cnote text)
returns table (order_no bigint, order_total numeric, quote boolean)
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
    if not found or not p.active then raise exception '有产品已经下架，请重新挑'; end if;
    if p.stock is not null and p.stock < q then
      raise exception '「%」只剩 % 个', p.name, p.stock;
    end if;
    if p.stock is not null then update public.products set stock = stock - q where id = pid; end if;
    its := its || jsonb_build_object('id', pid, 'name', p.name, 'qty', q, 'price', p.price);
    if p.price is null then hq := true; else tot := tot + p.price * q; end if;
  end loop;
  insert into public.orders (merchant_id, items, total, has_quote, customer_name, customer_contact, note)
  values (mid, its, tot, hq, left(trim(coalesce(cname,'')), 40), c, left(trim(coalesce(cnote,'')), 200))
  returning no, total, has_quote into r;
  return query select r.no, r.total, r.has_quote;
end $$;

revoke all on function public.place_order(uuid, jsonb, text, text, text) from public;
grant execute on function public.place_order(uuid, jsonb, text, text, text) to anon, authenticated;

-- 实时更新：商家有新订单马上看到
do $$ begin
  begin alter publication supabase_realtime add table public.orders; exception when others then null; end;
end $$;
