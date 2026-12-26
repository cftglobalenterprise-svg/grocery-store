-- 清掉测试订单，重新测试用。在 Supabase 的 SQL Editor 整段贴上，按 Run。
-- 会删：全部订单（包括顾客称呼、电话、备注、订单进度和照片记录）、手机扫条码传到电脑的记录。
-- 不会删：商家、摊位、产品、问答、农场日记、开发者后台设定、节庆设定、管理员。
-- 删了就找不回来。

begin;

-- 1. 测试订单扣掉的库存加回去（已取消的订单之前已经加回去了，预购不扣库存）
update public.products p set stock = p.stock + x.q
from (
  select (l->>'id')::uuid as pid, sum((l->>'qty')::int) as q
  from public.orders o, jsonb_array_elements(o.items) l
  where o.status <> 'cancelled' and coalesce((l->>'pre')::boolean, false) = false
  group by 1
) x
where p.id = x.pid and p.stock is not null;

-- 2. 删订单和扫条码记录
delete from public.scan_sessions;
delete from public.orders;

-- 3. 订单号从 #1 重新开始
alter table public.orders alter column no restart with 1;

commit;

select '已清掉测试订单' as 结果, (select count(*) from public.orders) as 剩下订单;
