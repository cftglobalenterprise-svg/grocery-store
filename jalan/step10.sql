-- step10：开发者后台可以选小街用哪个人物。在 Supabase 的 SQL Editor 整段贴上，按 Run。可以重复跑。
alter table public.festival add column if not exists player_char text not null default 'girl';

create or replace function public.admin_set_player(p_char text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '只有管理员可以改'; end if;
  update public.festival set player_char = case when p_char in ('girl','alex') then p_char else 'girl' end, updated_at = now() where id = 1;
end $$;
revoke all on function public.admin_set_player(text) from public;
grant execute on function public.admin_set_player(text) to authenticated;
