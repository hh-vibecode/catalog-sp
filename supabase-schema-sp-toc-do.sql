-- TỐC ĐỘ (anh Hải 22/12/2026): 2 hàm đếm của nhân viên / quản lý đọc thẳng sp_mau thay vì view sp_mau_v. Cùng kết quả (đã so: lệch 0),
-- quyền xem vẫn do RLS của sp_mau (security invoker). Lợi RẤT ÍT: đo vai anon 3,8 -> 2,5 ms và 14,2 -> 14,1 ms. Tăng tốc thật nằm ở index.html v39.
-- Bản mới nhất của: sp_dem_nhom, sp_dem_tt_nhom. Monsieur Claude
create or replace function public.sp_dem_nhom(p_ca_ngung boolean default false)
returns table(nhom_id bigint, so integer)
language sql stable set search_path = public as $$
  select m.nhom_id, count(*)::int from public.sp_mau m
  where (p_ca_ngung or m.dang_ban)
  group by m.nhom_id;
$$;

create or replace function public.sp_dem_tt_nhom() returns jsonb
language sql stable set search_path = public as $$
  with m as (select nhom_id, chat_lieu, kich_thuoc from public.sp_mau where dang_ban),
  x as (select nhom_id, 'cl' as k, unnest(chat_lieu) as v from m
        union all select nhom_id, 'kt', unnest(kich_thuoc) from m),
  g as (select nhom_id, k, v, count(*) as s from x group by 1, 2, 3)
  select coalesce(jsonb_agg(jsonb_build_object('n', nhom_id, 'k', k, 'v', v, 's', s)), '[]'::jsonb) from g;
$$;
