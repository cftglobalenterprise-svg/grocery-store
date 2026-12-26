-- step9：小街的时间（白天、晚上会跟着时间变）。在 Supabase 的 SQL Editor 整段贴上，按 Run。
-- 可以重复跑，不会弄坏已有资料。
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
