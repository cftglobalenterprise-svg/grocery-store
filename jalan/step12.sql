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
