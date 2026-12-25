-- 第二步：注册好商家账号以后才跑
-- 把下面引号里的邮箱换成你在商家页注册用的邮箱，再按 Run
do $$
declare uid uuid;
begin
  select id into uid from auth.users where lower(email) = lower('你的邮箱@gmail.com');
  if uid is null then raise exception '找不到这个邮箱，请先在商家页注册'; end if;
  insert into public.admins(user_id) values (uid) on conflict do nothing;
  update public.merchants set owner = uid, is_demo = false
   where is_demo and name in ('KEDAI 19','CFT 印刷','mimodo');
end $$;
