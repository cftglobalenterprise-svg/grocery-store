-- step11：顾客账号。注册登入、选人物和宠物、我的主页、订单连到账号。
-- 在 Supabase 的 SQL Editor 整段贴上，按 Run。可以重复跑。

-- 1. 顾客资料：每个登入的人一行，只看得到、改得到自己的
create table if not exists public.customers (
  id           uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 30),
  phone        text not null default '' check (phone = '' or char_length(phone) between 8 and 16),
  address      text not null default '' check (char_length(address) <= 200),
  player_char  text not null default 'girl' check (player_char in ('girl','alex')),
  pet          boolean not null default true,
  points       int not null default 0,          -- 会员积分，先留位置，还没有规则
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);
alter table public.customers enable row level security;
revoke all on public.customers from anon, authenticated;
grant select on public.customers to authenticated;
drop policy if exists c_self on public.customers;
create policy c_self on public.customers for select to authenticated using (id = auth.uid());

-- 存资料只能用这个函数，积分不能自己改
create or replace function public.customer_save(p_name text, p_phone text, p_address text, p_char text, p_pet boolean)
returns void language plpgsql security definer set search_path = public as $$
declare ph text := regexp_replace(coalesce(p_phone,''), '[^0-9+]', '', 'g');
begin
  if auth.uid() is null then raise exception '请先登入'; end if;
  if ph <> '' and (char_length(ph) < 8 or char_length(ph) > 16) then raise exception '请填正确的电话号码'; end if;
  insert into public.customers (id, display_name, phone, address, player_char, pet)
  values (auth.uid(), left(trim(coalesce(p_name,'')), 30), ph, left(trim(coalesce(p_address,'')), 200),
          case when p_char in ('girl','alex') then p_char else 'girl' end, coalesce(p_pet, true))
  on conflict (id) do update set display_name = excluded.display_name, phone = excluded.phone, address = excluded.address,
     player_char = excluded.player_char, pet = excluded.pet, updated_at = now();
end $$;
revoke all on function public.customer_save(text, text, text, text, boolean) from public;
grant execute on function public.customer_save(text, text, text, text, boolean) to authenticated;

-- 2. 订单记下是哪个顾客下的
alter table public.orders add column if not exists customer_id uuid references auth.users(id) on delete set null;
create index if not exists orders_customer on public.orders(customer_id, created_at desc);

-- 3. 下单：登入的顾客，订单自动连到账号（其他跟以前一样）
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
  insert into public.orders (merchant_id, items, total, has_quote, customer_name, customer_contact, note, customer_id)
  values (mid, its, tot, hq, left(trim(coalesce(cname,'')), 40), c, left(trim(coalesce(cnote,'')), 200), auth.uid())
  returning no, total, has_quote, token into r;
  return query select r.no, r.total, r.has_quote, r.token;
end $$;
revoke all on function public.place_order(uuid, jsonb, text, text, text) from public;
grant execute on function public.place_order(uuid, jsonb, text, text, text) to anon, authenticated;

-- 4. 我的订单：只看得到自己账号的订单
create or replace function public.my_orders() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare oid uuid; res jsonb;
begin
  if auth.uid() is null then return '[]'::jsonb; end if;
  for oid in select id from public.orders where customer_id = auth.uid() and status in ('shipped','delivered') loop
    perform public.order_autodone_one(oid);
  end loop;
  select coalesce(jsonb_agg(x order by x->>'created_at' desc), '[]'::jsonb) into res from (
    select jsonb_build_object('no', o.no, 'status', o.status, 'items', o.items, 'total', o.total, 'quote', o.has_quote,
      'token', o.token, 'created_at', o.created_at, 'updated_at', o.updated_at, 'shop', m.name, 'stall', s.no) x
    from public.orders o join public.merchants m on m.id = o.merchant_id
    left join public.stalls s on s.merchant_id = m.id
    where o.customer_id = auth.uid()
    order by o.created_at desc limit 100) q;
  return res;
end $$;
revoke all on function public.my_orders() from public;
grant execute on function public.my_orders() to authenticated;

-- 5. 以前在这部手机下的单（手机里存着订单链接码的），登入后连到账号
create or replace function public.claim_orders(toks uuid[]) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if auth.uid() is null or toks is null then return 0; end if;
  update public.orders set customer_id = auth.uid()
   where token = any(toks[1:30]) and customer_id is null;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.claim_orders(uuid[]) from public;
grant execute on function public.claim_orders(uuid[]) to authenticated;

-- 6. 订单连到账号时，不要把「最后更新时间」改掉（7 天自动完成照旧算）
create or replace function public.order_status_change() returns trigger
language plpgsql security definer set search_path = public as $$
declare l jsonb;
begin
  if new.customer_id is distinct from old.customer_id and new.status = old.status then new.updated_at = old.updated_at; else new.updated_at = now(); end if;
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

-- ===== 管理员移除商店（停止营业）=====
-- 不是真的删掉：订单记录还在，商家还看得到订单、可以处理没做完的订单，但不能再上架和修改。
alter table public.merchants add column if not exists removed_at timestamptz;
alter table public.merchants add column if not exists removed_reason text not null default '';
alter table public.merchants drop constraint if exists merchants_removed_reason_len;
alter table public.merchants add constraint merchants_removed_reason_len check (char_length(removed_reason) <= 200);
alter table public.merchants drop constraint if exists merchants_status_check;
alter table public.merchants add constraint merchants_status_check check (status in ('pending','approved','rejected','removed'));

-- 7. 能不能改摊位和产品：被移除的店，店主不能再改（管理员可以）
create or replace function public.can_manage(mid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_admin()
      or exists (select 1 from public.merchants where id = mid and owner = auth.uid() and auth.uid() is not null and status <> 'removed');
$$;
revoke all on function public.can_manage(uuid) from public;
grant execute on function public.can_manage(uuid) to anon, authenticated;

drop policy if exists m_update on public.merchants;
create policy m_update on public.merchants for update to authenticated
  using ((owner = auth.uid() and status <> 'removed') or public.is_admin())
  with check ((owner = auth.uid() and status <> 'removed') or public.is_admin());
drop policy if exists m_delete on public.merchants;
create policy m_delete on public.merchants for delete to authenticated
  using ((owner = auth.uid() and status <> 'removed') or public.is_admin());
drop policy if exists p_write on public.products;
create policy p_write on public.products for all to authenticated
  using (public.can_manage(merchant_id)) with check (public.can_manage(merchant_id));
drop policy if exists f_write on public.faqs;
create policy f_write on public.faqs for all to authenticated
  using (public.can_manage(merchant_id)) with check (public.can_manage(merchant_id));
drop policy if exists d_write on public.farm_diary;
create policy d_write on public.farm_diary for all to authenticated
  using (public.can_manage(merchant_id)) with check (public.can_manage(merchant_id));

-- 8. 管理员移除商店：写下原因，摊位空出来
create or replace function public.admin_remove_merchant(mid uuid, reason text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '只有管理员可以用'; end if;
  update public.stalls set merchant_id = null where merchant_id = mid;
  update public.merchants set status = 'removed', removed_at = now(), removed_reason = left(trim(coalesce(reason,'')), 200)
   where id = mid;
  if not found then raise exception '找不到这间店'; end if;
end $$;
revoke all on function public.admin_remove_merchant(uuid, text) from public;
grant execute on function public.admin_remove_merchant(uuid, text) to authenticated;

-- 管理员重新分摊位或改回审核时，移除的记录清掉
create or replace function public.merchant_unremove() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.status <> 'removed' then new.removed_at = null; new.removed_reason = ''; end if;
  return new;
end $$;
drop trigger if exists merchants_unremove on public.merchants;
create trigger merchants_unremove before update of status on public.merchants
  for each row when (old.status = 'removed' and new.status <> 'removed') execute function public.merchant_unremove();

-- 管理员的商家清单带上移除原因
drop function if exists public.admin_list_merchants();
create or replace function public.admin_list_merchants()
returns table (id uuid, name text, tag text, status text, wanted_stall int, stall int, owner_email text, whatsapp text, is_demo boolean, created_at timestamptz, removed_at timestamptz, removed_reason text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '只有管理员可以用'; end if;
  return query
    select m.id, m.name, m.tag, m.status, m.wanted_stall, s.no, u.email::text, m.whatsapp, m.is_demo, m.created_at, m.removed_at, m.removed_reason
    from public.merchants m
    left join public.stalls s on s.merchant_id = m.id
    left join auth.users u on u.id = m.owner
    order by (m.status = 'pending') desc, (m.status = 'removed'), s.no nulls last, m.created_at;
end $$;
revoke all on function public.admin_list_merchants() from public, anon;
grant execute on function public.admin_list_merchants() to authenticated;
