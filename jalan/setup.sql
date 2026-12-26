-- ============================================================
-- 金马伦小街 第二版：商家后台
-- 在 jalan-street 项目的 SQL Editor 整段贴上，按 Run 一次就好
-- ============================================================

create extension if not exists pgcrypto;

-- ---------- 表 ----------
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);

create table if not exists public.merchants (
  id           uuid primary key default gen_random_uuid(),
  owner        uuid references auth.users(id) on delete set null default auth.uid(),
  name         text not null check (char_length(name) between 1 and 20),
  tag          text not null default '' check (char_length(tag) <= 40),
  color        text not null default '#2f7a4f' check (color ~ '^#[0-9a-fA-F]{6}$'),
  sign_style   text not null default 'light' check (sign_style in ('light','dark')),
  decor        text not null default 'gift' check (decor in ('grocery','print','toys','flower','gift','food')),
  greet        text not null default '' check (char_length(greet) <= 80),
  whatsapp     text not null default '' check (whatsapp ~ '^[0-9]{0,15}$'),
  wanted_stall int check (wanted_stall between 1 and 40),
  status       text not null default 'pending' check (status in ('pending','approved','rejected')),
  is_demo      boolean not null default false,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create table if not exists public.stalls (
  no          int primary key check (no between 1 and 40),
  merchant_id uuid unique references public.merchants(id) on delete set null
);
insert into public.stalls(no) select generate_series(1,8) on conflict do nothing;

create table if not exists public.products (
  id          uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references public.merchants(id) on delete cascade,
  name        text not null check (char_length(name) between 1 and 30),
  descr       text not null default '' check (char_length(descr) <= 80),
  price       numeric(10,2) check (price is null or (price >= 0 and price < 100000)),
  photo_url   text not null default '' check (photo_url = '' or photo_url ~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/product-photos/[0-9a-f-]{36}/[A-Za-z0-9._-]+$'),
  sort        int not null default 0,
  created_at  timestamptz not null default now()
);

create table if not exists public.faqs (
  id          uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references public.merchants(id) on delete cascade,
  q           text not null check (char_length(q) between 1 and 40),
  a           text not null check (char_length(a) between 1 and 200),
  sort        int not null default 0
);

create index if not exists products_merchant on public.products(merchant_id);
create index if not exists faqs_merchant on public.faqs(merchant_id);
create index if not exists merchants_owner on public.merchants(owner);

-- ---------- 小工具 ----------
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

create or replace function public.can_edit(mid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_admin()
      or exists (select 1 from public.merchants where id = mid and owner = auth.uid() and auth.uid() is not null);
$$;

-- 每个账号最多 5 间店，每间店最多 20 个产品、10 个问答
create or replace function public.limit_rows() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.is_admin() then return new; end if;
  if tg_table_name = 'merchants' then
    if (select count(*) from public.merchants where owner = new.owner) >= 5 then
      raise exception '每个账号最多开 5 间店';
    end if;
  elsif tg_table_name = 'products' then
    if (select count(*) from public.products where merchant_id = new.merchant_id) >= 20 then
      raise exception '每间店最多 20 个产品';
    end if;
  elsif tg_table_name = 'faqs' then
    if (select count(*) from public.faqs where merchant_id = new.merchant_id) >= 10 then
      raise exception '每间店最多 10 个问答';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists merchants_limit on public.merchants;
create trigger merchants_limit before insert on public.merchants for each row execute function public.limit_rows();
drop trigger if exists products_limit on public.products;
create trigger products_limit before insert on public.products for each row execute function public.limit_rows();
drop trigger if exists faqs_limit on public.faqs;
create trigger faqs_limit before insert on public.faqs for each row execute function public.limit_rows();

create or replace function public.touch() returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;
drop trigger if exists merchants_touch on public.merchants;
create trigger merchants_touch before update on public.merchants for each row execute function public.touch();

-- ---------- 权限（RLS） ----------
alter table public.admins    enable row level security;
alter table public.merchants enable row level security;
alter table public.stalls    enable row level security;
alter table public.products  enable row level security;
alter table public.faqs      enable row level security;

revoke all on public.admins, public.merchants, public.stalls, public.products, public.faqs from anon, authenticated;
grant select on public.merchants, public.stalls, public.products, public.faqs to anon, authenticated;
grant insert, delete on public.merchants to authenticated;
grant update (name, tag, color, sign_style, decor, greet, whatsapp, wanted_stall) on public.merchants to authenticated;
grant insert, update, delete on public.products, public.faqs to authenticated;

drop policy if exists m_read on public.merchants;
create policy m_read on public.merchants for select
  using (status = 'approved' or owner = auth.uid() or public.is_admin());
drop policy if exists m_insert on public.merchants;
create policy m_insert on public.merchants for insert to authenticated
  with check ((owner = auth.uid() and status = 'pending' and is_demo = false) or public.is_admin());
drop policy if exists m_update on public.merchants;
create policy m_update on public.merchants for update to authenticated
  using (owner = auth.uid() or public.is_admin()) with check (owner = auth.uid() or public.is_admin());
drop policy if exists m_delete on public.merchants;
create policy m_delete on public.merchants for delete to authenticated
  using (owner = auth.uid() or public.is_admin());

drop policy if exists s_read on public.stalls;
create policy s_read on public.stalls for select using (true);

drop policy if exists p_read on public.products;
create policy p_read on public.products for select
  using (exists (select 1 from public.merchants m where m.id = merchant_id
                 and (m.status = 'approved' or m.owner = auth.uid() or public.is_admin())));
drop policy if exists p_write on public.products;
create policy p_write on public.products for all to authenticated
  using (public.can_edit(merchant_id)) with check (public.can_edit(merchant_id));

drop policy if exists f_read on public.faqs;
create policy f_read on public.faqs for select
  using (exists (select 1 from public.merchants m where m.id = merchant_id
                 and (m.status = 'approved' or m.owner = auth.uid() or public.is_admin())));
drop policy if exists f_write on public.faqs;
create policy f_write on public.faqs for all to authenticated
  using (public.can_edit(merchant_id)) with check (public.can_edit(merchant_id));

-- ---------- 管理员功能（只有管理员能用） ----------
drop function if exists public.admin_list_merchants();
create or replace function public.admin_list_merchants()
returns table (id uuid, name text, tag text, status text, wanted_stall int, stall int, owner_email text, whatsapp text, is_demo boolean, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '只有管理员可以用'; end if;
  return query
    select m.id, m.name, m.tag, m.status, m.wanted_stall, s.no, u.email::text, m.whatsapp, m.is_demo, m.created_at
    from public.merchants m
    left join public.stalls s on s.merchant_id = m.id
    left join auth.users u on u.id = m.owner
    order by (m.status = 'pending') desc, s.no nulls last, m.created_at;
end $$;

create or replace function public.admin_assign(mid uuid, stall_no int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '只有管理员可以用'; end if;
  update public.stalls set merchant_id = null where merchant_id = mid;
  if stall_no is not null then
    update public.stalls set merchant_id = mid where no = stall_no;
    if not found then raise exception '没有这个摊位'; end if;
    update public.merchants set status = 'approved' where id = mid;
  end if;
end $$;

create or replace function public.admin_set_status(mid uuid, new_status text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '只有管理员可以用'; end if;
  if new_status not in ('pending','approved','rejected') then raise exception '状态不对'; end if;
  update public.merchants set status = new_status where id = mid;
  if new_status <> 'approved' then
    update public.stalls set merchant_id = null where merchant_id = mid;
  end if;
end $$;

create or replace function public.admin_set_owner(mid uuid, owner_email text)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid;
begin
  if not public.is_admin() then raise exception '只有管理员可以用'; end if;
  select id into uid from auth.users where lower(email) = lower(trim(owner_email)) limit 1;
  if uid is null then raise exception '找不到这个邮箱的账号，请对方先在商家页注册'; end if;
  update public.merchants set owner = uid, is_demo = false where id = mid;
end $$;

create or replace function public.admin_add_stalls(total int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '只有管理员可以用'; end if;
  if total < 1 or total > 40 then raise exception '摊位数要在 1 到 40 之间'; end if;
  insert into public.stalls(no) select generate_series(1,total) on conflict do nothing;
end $$;

revoke all on function public.admin_list_merchants(), public.admin_assign(uuid,int), public.admin_set_status(uuid,text),
  public.admin_set_owner(uuid,text), public.admin_add_stalls(int) from public, anon;
grant execute on function public.admin_list_merchants(), public.admin_assign(uuid,int), public.admin_set_status(uuid,text),
  public.admin_set_owner(uuid,text), public.admin_add_stalls(int), public.is_admin() to authenticated;
grant execute on function public.is_admin() to anon;

-- ---------- 产品照片 ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('product-photos', 'product-photos', true, 2097152, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists "photos insert own folder" on storage.objects;
create policy "photos insert own folder" on storage.objects for insert to authenticated
  with check (bucket_id = 'product-photos' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "photos read own folder" on storage.objects;
create policy "photos read own folder" on storage.objects for select to authenticated
  using (bucket_id = 'product-photos' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "photos delete own folder" on storage.objects;
create policy "photos delete own folder" on storage.objects for delete to authenticated
  using (bucket_id = 'product-photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------- 实时更新（商家一改，小街马上变） ----------
do $$ begin
  begin alter publication supabase_realtime add table public.merchants; exception when others then null; end;
  begin alter publication supabase_realtime add table public.stalls;    exception when others then null; end;
  begin alter publication supabase_realtime add table public.products;  exception when others then null; end;
  begin alter publication supabase_realtime add table public.faqs;      exception when others then null; end;
end $$;

-- ---------- 第一版的示例摊位 ----------
do $$
declare k uuid; c uuid; mi uuid; fl uuid;
begin
  if exists (select 1 from public.merchants) then return; end if;

  insert into public.merchants (owner,name,tag,color,sign_style,decor,greet,status,is_demo)
  values (null,'KEDAI 19','杂货 · 零食 · 缴费充值','#2f7a4f','light','grocery','欢迎来 KEDAI 19！天冷要不要来杯热的高原茶？','approved',true) returning id into k;
  insert into public.merchants (owner,name,tag,color,sign_style,decor,greet,status,is_demo)
  values (null,'CFT 印刷','复印 · 过胶 · 装订 · 贴纸','#1d5fa8','dark','print','要印什么？文件发过来，几分钟就好。','approved',true) returning id into c;
  insert into public.merchants (owner,name,tag,color,sign_style,decor,greet,status,is_demo)
  values (null,'mimodo','3D 打印定制 · 把想法印出来','#e2384d','light','toys','嗨！想做什么小东西？照片、草图、一句话都可以。','approved',true) returning id into mi;
  insert into public.merchants (owner,name,tag,color,sign_style,decor,greet,status,is_demo)
  values (null,'雾里花坊','花束 · 插花 · 小盆栽（示例店）','#b5487a','light','flower','这是示例花店，让你看看花店进驻后的样子。想送花给谁？','approved',true) returning id into fl;

  update public.stalls set merchant_id = k  where no = 1;
  update public.stalls set merchant_id = c  where no = 2;
  update public.stalls set merchant_id = mi where no = 3;
  update public.stalls set merchant_id = fl where no = 6;

  insert into public.products (merchant_id,name,descr,price,sort) values
   (k,'高原红茶 一包','金马伦本地茶园的红茶，送人自用都好',12,1),
   (k,'草莓果酱','本地草莓做的，抹面包刚好',15,2),
   (k,'高原蔬菜','摊位后面菜园今早收的，按公斤',6,3),
   (k,'零食饮料组合','上山野餐、开车路上吃',20,4),
   (k,'缴费 / 手机充值','水电、手机预付卡，来店里帮你办',null,5),
   (c,'彩色打印 A4','每页计，正面原装碳粉',1,1),
   (c,'过胶','证件、菜单、海报都可以',3,2),
   (c,'定制贴纸','logo、包装封口贴，按张计',5,3),
   (c,'菜单 / 海报设计','给我你的菜色和照片，我帮你排版',null,4),
   (mi,'名字钥匙圈','多色一体打印，名字或小图案',15,1),
   (mi,'照片变公仔','给一张照片，做成桌上小摆件',null,2),
   (mi,'金马伦纪念小物','茶园、草莓造型的小纪念品',12,3),
   (mi,'高原小伙伴 单款','系列 6 款之一，随机出',12,4),
   (fl,'小花束','5 到 7 枝，适合约会、探望',45,1),
   (fl,'大花束','15 枝以上，生日、纪念日',120,2),
   (fl,'花盒','方便摆桌上，不用插瓶',80,3),
   (fl,'多肉小盆栽','好养，放办公桌',18,4);

  insert into public.faqs (merchant_id,q,a,sort) values
   (k,'可以帮我缴水电吗？','可以，带账单来店里就帮你办好。',1),
   (k,'有什么金马伦手信推荐？','高原红茶加草莓果酱最受欢迎，包装好可以直接送人。',2),
   (k,'可以送货吗？','附近可以商量，下单时在备注写地址，我在 WhatsApp 回你。',3),
   (c,'文件怎么给你？','下单后在 WhatsApp 直接发文件或照片给我就可以。',1),
   (c,'贴纸最少印多少？','一张起都可以，越多越便宜，告诉我数量我报价。',2),
   (c,'多久可以拿？','复印过胶一般当天，贴纸和设计看数量，约 1 到 3 天。',3),
   (mi,'做一个要多久？','简单的钥匙圈 2 到 3 天，公仔要先建模，大约 1 到 2 星期。',1),
   (mi,'要给你什么资料？','一张清楚的照片或草图，加上大小和颜色，我先给你看预览。',2),
   (mi,'可以多种颜色吗？','可以，我们有四个打印头的机器，可以一次印多种颜色。',3),
   (fl,'送妈妈推荐什么？','康乃馨配一点满天星很温柔，预算 RM45 到 RM80 都做得到。',1),
   (fl,'今天可以拿吗？','中午前下单，下午可以拿。',2),
   (fl,'可以写卡片吗？','可以，在袋子备注写你想说的话，我帮你写上去。',3);
end $$;
-- 第三步：管理后台的「新增管理员」功能（整段贴上，按 Run 一次）
create or replace function public.admin_list_admins()
returns table (email text) language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '只有管理员可以用'; end if;
  return query select u.email::text from public.admins a join auth.users u on u.id = a.user_id order by u.email;
end $$;

create or replace function public.admin_add_admin(new_email text)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid;
begin
  if not public.is_admin() then raise exception '只有管理员可以用'; end if;
  select id into uid from auth.users where lower(email) = lower(trim(new_email)) limit 1;
  if uid is null then raise exception '找不到这个邮箱的账号，请对方先在商家后台注册'; end if;
  insert into public.admins(user_id) values (uid) on conflict do nothing;
end $$;

create or replace function public.admin_remove_admin(old_email text)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid;
begin
  if not public.is_admin() then raise exception '只有管理员可以用'; end if;
  select id into uid from auth.users where lower(email) = lower(trim(old_email)) limit 1;
  if uid is null or not exists (select 1 from public.admins where user_id = uid) then raise exception '这个邮箱不是管理员'; end if;
  if (select count(*) from public.admins) <= 1 then raise exception '至少要留一个管理员'; end if;
  delete from public.admins where user_id = uid;
end $$;

revoke all on function public.admin_list_admins(), public.admin_add_admin(text), public.admin_remove_admin(text) from public, anon;
grant execute on function public.admin_list_admins(), public.admin_add_admin(text), public.admin_remove_admin(text) to authenticated;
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
drop function if exists public.place_order(uuid, jsonb, text, text, text);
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
drop function if exists public.place_order(uuid, jsonb, text, text, text);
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


-- ===== step6 =====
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



-- ===== step7 =====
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


-- ===== step8 =====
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

-- ===== step9 =====
alter table public.festival add column if not exists day_minutes int not null default 16;
alter table public.festival add column if not exists time_mode text not null default 'auto';

create or replace function public.admin_set_daytime(d_min int, d_mode text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '只有管理员可以改'; end if;
  update public.festival set
    day_minutes = greatest(4, least(120, coalesce(d_min, 16))),
    time_mode = case when d_mode in ('auto','day','night') then d_mode else 'auto' end,
    updated_at = now()
   where id = 1;
end $$;
revoke all on function public.admin_set_daytime(int, text) from public;
grant execute on function public.admin_set_daytime(int, text) to authenticated;

-- ===== step10 =====
alter table public.festival add column if not exists player_char text not null default 'girl';

create or replace function public.admin_set_player(p_char text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '只有管理员可以改'; end if;
  update public.festival set player_char = case when p_char in ('girl','alex') then p_char else 'girl' end, updated_at = now() where id = 1;
end $$;
revoke all on function public.admin_set_player(text) from public;
grant execute on function public.admin_set_player(text) to authenticated;

-- ===== step11 =====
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

-- ===== step12 =====
-- step12：顾客可以选柯基要牵绳还是自由走（跑一次就好，可以重复跑）
alter table public.customers add column if not exists pet_leash boolean not null default false;

drop function if exists public.customer_save(text, text, text, text, boolean);
create or replace function public.customer_save(p_name text, p_phone text, p_address text, p_char text, p_pet boolean, p_leash boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare ph text := regexp_replace(coalesce(p_phone,''), '[^0-9+]', '', 'g');
begin
  if auth.uid() is null then raise exception '请先登入'; end if;
  if ph <> '' and (char_length(ph) < 8 or char_length(ph) > 16) then raise exception '请填正确的电话号码'; end if;
  insert into public.customers (id, display_name, phone, address, player_char, pet, pet_leash)
  values (auth.uid(), left(trim(coalesce(p_name,'')), 30), ph, left(trim(coalesce(p_address,'')), 200),
          case when p_char in ('girl','alex') then p_char else 'girl' end, coalesce(p_pet, true), coalesce(p_leash, false))
  on conflict (id) do update set display_name = excluded.display_name, phone = excluded.phone, address = excluded.address,
     player_char = excluded.player_char, pet = excluded.pet, pet_leash = excluded.pet_leash, updated_at = now();
end $$;
revoke all on function public.customer_save(text, text, text, text, boolean, boolean) from public;
grant execute on function public.customer_save(text, text, text, text, boolean, boolean) to authenticated;
