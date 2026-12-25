-- 第五步：预购、草稿、实拍时间、菜园生长日记（整段贴上，按 Run 一次）

-- 产品：现货 / 预购（接单才做）、预购要几天、照片拍摄时间、草稿
alter table public.products add column if not exists kind text not null default 'stock' check (kind in ('stock','preorder'));
alter table public.products add column if not exists lead_days int check (lead_days is null or lead_days between 1 and 90);
alter table public.products add column if not exists shot_at timestamptz;
alter table public.products add column if not exists draft boolean not null default false;

-- 草稿只有商家自己看得到
drop policy if exists p_read on public.products;
create policy p_read on public.products for select
  using (exists (select 1 from public.merchants m where m.id = merchant_id
                 and ((m.status = 'approved' and not draft) or m.owner = auth.uid() or public.is_admin())));

-- 菜园生长日记
create table if not exists public.farm_diary (
  id          uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references public.merchants(id) on delete cascade,
  crop        text not null check (char_length(crop) between 1 and 12),
  note        text not null default '' check (char_length(note) <= 80),
  photo_url   text not null check (photo_url ~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/product-photos/[0-9a-f-]{36}/[A-Za-z0-9._-]+$'),
  shot_at     timestamptz,
  created_at  timestamptz not null default now()
);
create index if not exists farm_diary_merchant on public.farm_diary(merchant_id, created_at);
alter table public.farm_diary enable row level security;
revoke all on public.farm_diary from anon, authenticated;
grant select on public.farm_diary to anon, authenticated;
grant insert, update, delete on public.farm_diary to authenticated;
drop policy if exists d_read on public.farm_diary;
create policy d_read on public.farm_diary for select
  using (exists (select 1 from public.merchants m where m.id = merchant_id
                 and (m.status = 'approved' or m.owner = auth.uid() or public.is_admin())));
drop policy if exists d_write on public.farm_diary;
create policy d_write on public.farm_diary for all to authenticated
  using (public.can_edit(merchant_id)) with check (public.can_edit(merchant_id));

-- 数量上限：每间店 50 个产品（批量上架用）、10 个问答、60 条菜园日记
create or replace function public.limit_rows() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() then return new; end if;
  if tg_table_name = 'merchants' then
    if (select count(*) from public.merchants where owner = new.owner) >= 5 then
      raise exception '每个账号最多开 5 间店';
    end if;
  elsif tg_table_name = 'products' then
    if (select count(*) from public.products where merchant_id = new.merchant_id) >= 50 then
      raise exception '每间店最多 50 个产品';
    end if;
  elsif tg_table_name = 'faqs' then
    if (select count(*) from public.faqs where merchant_id = new.merchant_id) >= 10 then
      raise exception '每间店最多 10 个问答';
    end if;
  elsif tg_table_name = 'farm_diary' then
    if (select count(*) from public.farm_diary where merchant_id = new.merchant_id) >= 60 then
      raise exception '菜园日记最多 60 条，请先删掉旧的';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists diary_limit on public.farm_diary;
create trigger diary_limit before insert on public.farm_diary for each row execute function public.limit_rows();

-- 取消订单时把库存加回去（预购的不用）
create or replace function public.order_status_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare l jsonb;
begin
  new.updated_at = now();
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

-- 下单：预购的不看库存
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
  returning no, total, has_quote into r;
  return query select r.no, r.total, r.has_quote;
end $$;
revoke all on function public.place_order(uuid, jsonb, text, text, text) from public;
grant execute on function public.place_order(uuid, jsonb, text, text, text) to anon, authenticated;

do $$ begin
  begin alter publication supabase_realtime add table public.farm_diary; exception when others then null; end;
end $$;
