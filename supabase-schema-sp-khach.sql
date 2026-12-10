-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- App CATALOG — TRANG KHÁCH công khai + TỰ ẨN HÀNG MỚI + SỬA HÀNG LOẠT. Anh Hải giao 10/12/2026 (theo yêu cầu đội Sale). Monsieur Claude
-- • Khách (không mã, không tài khoản) đọc QUA VIEW sp_kh_* (view chạy quyền chủ, tự lọc): chỉ hàng đang KD, không ẩn, nhóm không ẩn;
--   chỉ cột an toàn: ảnh (bỏ ảnh đã ẩn), tên, mã, thuộc tính, giá bán lẻ, mô tả, CÒN HÀNG (có thể bán tổng 3 kho > 0).
--   KHÔNG có: số tồn, giá đại lý, giá vốn, ghi chú Sale. Bảng gốc sp_* vẫn chỉ mở cho người có mã vào / tài khoản.
-- • Tự ẩn hàng mới (bật / tắt ở Quản lý): mỗi lượt đồng bộ, sản phẩm chưa từng có dòng sp_tuy_chinh -> ẩn + cờ cho_duyet.
--   Lúc BẬT: mọi sản phẩm đang có được ghi dòng mốc (không ẩn) -> chỉ hàng xuất hiện SAU đó mới bị tự ẩn.
-- Chạy SAU supabase-schema-sp.sql và supabase-schema-sp-xem.sql. Chạy lại được.
-- ════════════════════════════════════════════════════════════════════════════════════════════════

alter table public.sp_tuy_chinh add column if not exists cho_duyet boolean not null default false;

create or replace view public.sp_mau_v with (security_invoker = on) as
select m.mau_id, m.ten, m.ma, m.nhom_id, m.nhom, m.nhom_duong, m.so_bien_the, m.so_anh,
       coalesce(nullif(t.anh_bia, ''), m.anh) as anh,
       m.gia_min, m.gia_max, m.ton_tong, m.dat_tong, m.ton_cn, m.dang_ban, m.tim, m.sua_kiot,
       coalesce(t.an, false) as an, coalesce(t.noi_bat, false) as noi_bat,
       coalesce(t.ghi_chu, '') <> '' as co_ghi_chu,
       exists (select 1 from public.sp_nhom n where n.an and n.id = any (m.nhom_duong)) as nhom_an,
       coalesce(t.cho_duyet, false) as cho_duyet
from public.sp_mau m left join public.sp_tuy_chinh t on t.mau_id = m.mau_id;

-- 1) View cho KHÁCH ─────────────────────────────────────────────────────────────────────────────
create or replace view public.sp_kh_nhom as
select n.id, n.ten, n.cha_id, n.duong, n.duong_ten from public.sp_nhom n
where not exists (select 1 from public.sp_nhom a where a.an and a.id = any (n.duong));

create or replace view public.sp_kh_mau as
select m.mau_id, m.ten, m.ma, m.nhom_id, m.nhom_duong, m.so_bien_the, m.so_anh,
       case when nullif(t.anh_bia, '') is not null then t.anh_bia
            when coalesce(t.anh_an, '[]'::jsonb) ? m.anh then null else m.anh end as anh,
       m.gia_min, m.gia_max, (m.ton_tong - m.dat_tong) > 0 as con_hang, m.tim, m.sua_kiot,
       coalesce(t.noi_bat, false) as noi_bat
from public.sp_mau m left join public.sp_tuy_chinh t on t.mau_id = m.mau_id
where m.dang_ban and not coalesce(t.an, false)
  and not exists (select 1 from public.sp_nhom n where n.an and n.id = any (m.nhom_duong));

create or replace view public.sp_kh_hang as
select h.id, h.mau_id, h.ma, h.ten, h.ten_day, h.thuoc_tinh,
       coalesce((select jsonb_agg(u.v order by u.i) from jsonb_array_elements_text(h.anh) with ordinality as u(v, i)
                 where not coalesce(t.anh_an, '[]'::jsonb) ? u.v), '[]'::jsonb) as anh,
       h.gia, h.don_vi, h.mo_ta, (h.ton_tong - h.dat_tong) > 0 as con_hang, h.dang_ban, h.cap_nhat,
       t.mo_ta as mo_ta_gui, nullif(t.anh_bia, '') as anh_bia
from public.sp_hang h
join public.sp_kh_mau k on k.mau_id = h.mau_id
left join public.sp_tuy_chinh t on t.mau_id = h.mau_id
where not h.da_xoa and h.dang_ban and coalesce(h.loai, 2) <> 3;

create or replace function public.sp_kh_dem() returns table (nhom_id bigint, so int)
language sql stable set search_path = public as $$
  select nhom_id, count(*)::int from public.sp_kh_mau group by nhom_id;
$$;
revoke all on public.sp_kh_nhom, public.sp_kh_mau, public.sp_kh_hang from public;
grant select on public.sp_kh_nhom, public.sp_kh_mau, public.sp_kh_hang to anon, authenticated, service_role;
revoke execute on function public.sp_kh_dem() from public;
grant execute on function public.sp_kh_dem() to anon, authenticated, service_role;

-- 2) Sửa tuỳ chỉnh (1 hoặc nhiều sản phẩm). Sửa tay -> bỏ cờ cho_duyet ──────────────────────────────
create or replace function public.sp_luu_tuy_chinh(p_mau_id bigint, p jsonb) returns public.sp_tuy_chinh
language plpgsql security definer set search_path = public as $$
declare r public.sp_tuy_chinh;
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  if not exists (select 1 from public.sp_hang where mau_id = p_mau_id) then raise exception 'Không có sản phẩm %', p_mau_id; end if;
  insert into public.sp_tuy_chinh (mau_id) values (p_mau_id) on conflict (mau_id) do nothing;
  update public.sp_tuy_chinh set
    an      = case when p ? 'an'      then coalesce((p ->> 'an')::boolean, false)      else an end,
    noi_bat = case when p ? 'noi_bat' then coalesce((p ->> 'noi_bat')::boolean, false) else noi_bat end,
    ghi_chu = case when p ? 'ghi_chu' then nullif(btrim(p ->> 'ghi_chu'), '')          else ghi_chu end,
    mo_ta   = case when p ? 'mo_ta'   then nullif(btrim(p ->> 'mo_ta'), '')            else mo_ta end,
    anh_bia = case when p ? 'anh_bia' then nullif(p ->> 'anh_bia', '')                 else anh_bia end,
    anh_an  = case when p ? 'anh_an' and jsonb_typeof(p -> 'anh_an') = 'array' then p -> 'anh_an' else anh_an end,
    cho_duyet = false,
    sua_boi = coalesce((select ten from public.sp_tk() limit 1), auth.jwt() -> 'app_metadata' ->> 'name', 'không rõ'),
    sua_luc = now()
  where mau_id = p_mau_id returning * into r;
  return r;
end $$;

create or replace function public.sp_luu_nhieu(p_ids bigint[], p jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare i bigint; n int := 0;
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  if coalesce(array_length(p_ids, 1), 0) > 2000 then raise exception 'Tối đa 2000 sản phẩm / lần'; end if;
  p := jsonb_strip_nulls(jsonb_build_object('an', p -> 'an', 'noi_bat', p -> 'noi_bat'));   -- hàng loạt: chỉ ẩn / nổi bật
  foreach i in array coalesce(p_ids, '{}') loop
    if exists (select 1 from public.sp_hang where mau_id = i) then perform public.sp_luu_tuy_chinh(i, p); n := n + 1; end if;
  end loop;
  return n;
end $$;
revoke execute on function public.sp_luu_nhieu(bigint[], jsonb) from public;
grant execute on function public.sp_luu_nhieu(bigint[], jsonb) to anon, authenticated;

-- 3) Tự ẩn hàng mới ─────────────────────────────────────────────────────────────────────────────
create or replace function public.sp_tu_an_hang_moi() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if coalesce((select gia_tri from public.sp_moc where khoa = 'an_hang_moi'), '0') <> '1' then return 0; end if;
  insert into public.sp_tuy_chinh (mau_id, an, cho_duyet, sua_boi, sua_luc)
  select m.mau_id, true, true, 'Tự ẩn: hàng mới từ Kiot', now() from public.sp_mau m
  where not exists (select 1 from public.sp_tuy_chinh t where t.mau_id = m.mau_id)
  on conflict (mau_id) do nothing;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.sp_tu_an_hang_moi() from public, anon, authenticated;
grant execute on function public.sp_tu_an_hang_moi() to service_role;

create or replace function public.sp_cai_dat() returns json
language sql stable security definer set search_path = public as $$
  select json_build_object('an_hang_moi', coalesce((select gia_tri from public.sp_moc where khoa = 'an_hang_moi'), '0') = '1',
                           'cho_duyet', (select count(*) from public.sp_tuy_chinh where cho_duyet));
$$;
create or replace function public.sp_dat_an_hang_moi(p_bat boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  if p_bat then   -- mốc: hàng đang có = đã biết (không ẩn)
    insert into public.sp_tuy_chinh (mau_id) select mau_id from public.sp_mau on conflict (mau_id) do nothing;
  end if;
  insert into public.sp_moc (khoa, gia_tri) values ('an_hang_moi', case when p_bat then '1' else '0' end)
  on conflict (khoa) do update set gia_tri = excluded.gia_tri, cap_nhat = now();
end $$;
revoke execute on function public.sp_cai_dat(), public.sp_dat_an_hang_moi(boolean) from public;
grant execute on function public.sp_cai_dat(), public.sp_dat_an_hang_moi(boolean) to anon, authenticated;
