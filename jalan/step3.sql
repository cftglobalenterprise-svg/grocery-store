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
