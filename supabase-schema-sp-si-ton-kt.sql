-- Catalog sp_* — 17/12/2026 (chị, anh Hải chuyển ảnh chat 16/12 17:46). Monsieur Claude. Chạy SAU các file supabase-schema-sp*.sql khác. Chạy lại được.
-- (1) KHÁCH + ĐẠI LÝ KHÔNG thấy số tồn, chỉ Còn hàng / Hết hàng → ton_kb luôn rỗng ở CSDL (giữ cột để trang bản cũ không lỗi).
-- (2) NHÂN VIÊN thấy cả giá lẻ + giá sỉ → view sp_mau_v thêm gia_bang {bảng giá: [min,max]} (nhân viên vốn đọc được sp_mau.gia_bang).
-- (3) Lọc kích thước / chất liệu THEO NHÓM HÀNG → hàm đếm theo nhóm, trả 1 khối jsonb (không vướng giới hạn 1.000 dòng).
-- Bản mới nhất của: view sp_mau_v, sp_kh_mau, sp_kh_hang.

create or replace view public.sp_kh_mau as
 SELECT m.mau_id, m.ten, m.ma, m.nhom_id, m.nhom_duong, m.so_bien_the, m.so_anh,
        CASE
            WHEN (NULLIF(t.anh_bia, ''::text) IS NOT NULL) THEN t.anh_bia
            WHEN (COALESCE(t.anh_an, '[]'::jsonb) ? m.anh) THEN NULL::text
            ELSE m.anh
        END AS anh,
        CASE WHEN (c.kh_id IS NOT NULL) THEN (((m.gia_bang -> c.bang_gia) ->> 0))::numeric ELSE NULL::numeric END AS gia_min,
        CASE WHEN (c.kh_id IS NOT NULL) THEN (((m.gia_bang -> c.bang_gia) ->> 1))::numeric ELSE NULL::numeric END AS gia_max,
    ((m.ton_tong > (0)::numeric) OR m.rieng) AS con_hang,
    m.tim, m.sua_kiot,
    COALESCE(t.noi_bat, false) AS noi_bat,
        CASE WHEN (c.kh_id IS NOT NULL) THEN sp_tron((m.gia_min * ((1)::numeric - (c.le_duoi / (100)::numeric))), false) ELSE NULL::numeric END AS le_min,
        CASE WHEN (c.kh_id IS NOT NULL) THEN sp_tron((m.gia_max * ((1)::numeric + (c.le_tren / (100)::numeric))), true) ELSE NULL::numeric END AS le_max,
    NULL::numeric AS ton_kb,   -- 17/12: khách / đại lý không thấy số tồn
    m.chat_lieu, m.kich_thuoc, m.rieng
   FROM ((sp_mau m
     LEFT JOIN sp_tuy_chinh t ON ((t.mau_id = m.mau_id)))
     LEFT JOIN LATERAL sp_kh_ctx() c(kh_id, ten, loai, loai_ten, bang_gia, le_duoi, le_tren) ON (true))
  WHERE (m.dang_ban AND (NOT COALESCE(t.an, false)) AND (NOT (EXISTS (SELECT 1 FROM sp_nhom n WHERE (n.an AND (n.id = ANY (m.nhom_duong)))))));

create or replace view public.sp_kh_hang as
select h.id, h.mau_id, h.ma, h.ten, h.ten_day, h.thuoc_tinh,
       coalesce((select jsonb_agg(u.v order by u.i) from jsonb_array_elements_text(h.anh) with ordinality as u(v, i)
                 where not coalesce(t.anh_an, '[]'::jsonb) ? u.v), '[]'::jsonb) as anh,
       case when c.kh_id is not null then (h.gia_dl ->> c.bang_gia)::numeric end as gia,
       h.don_vi, h.mo_ta, h.ton_tong > 0 as con_hang, h.dang_ban, h.cap_nhat,
       case when c.kh_id is not null then public.sp_tron(h.gia * (1 - c.le_duoi / 100), false) end as le_tu,
       case when c.kh_id is not null then public.sp_tron(h.gia * (1 + c.le_tren / 100), true) end as le_den,
       null::numeric as ton_kb   -- 17/12: khách / đại lý không thấy số tồn
from public.sp_hang h
join public.sp_kh_mau k on k.mau_id = h.mau_id
left join public.sp_tuy_chinh t on t.mau_id = h.mau_id
left join lateral public.sp_kh_ctx() c on true
where not h.da_xoa and h.dang_ban and coalesce(h.loai, 2) <> 3;

create or replace view public.sp_mau_v with (security_invoker = on) as
 SELECT m.mau_id, m.ten, m.ma, m.nhom_id, m.nhom, m.nhom_duong, m.so_bien_the, m.so_anh,
    COALESCE(NULLIF(t.anh_bia, ''::text), m.anh) AS anh,
    m.gia_min, m.gia_max, m.ton_tong, m.dat_tong, m.ton_cn, m.dang_ban, m.tim, m.sua_kiot,
    COALESCE(t.an, false) AS an,
    COALESCE(t.noi_bat, false) AS noi_bat,
    (COALESCE(t.ghi_chu, ''::text) <> ''::text) AS co_ghi_chu,
    (EXISTS (SELECT 1 FROM sp_nhom n WHERE (n.an AND (n.id = ANY (m.nhom_duong))))) AS nhom_an,
    COALESCE(t.cho_duyet, false) AS cho_duyet,
    ARRAY(SELECT x.ncc_id FROM sp_mau_ncc x WHERE (x.mau_id = m.mau_id)) AS ncc_ids,
    (m.ton_tong - m.dat_tong) AS co_the_ban,
    m.chat_lieu, m.kich_thuoc, m.rieng,
    m.gia_bang
   FROM (sp_mau m LEFT JOIN sp_tuy_chinh t ON ((t.mau_id = m.mau_id)));

-- [{n: nhóm (nhóm của chính sản phẩm), k: 'cl' | 'kt', v: giá trị, s: số sản phẩm}] — trang tự cộng lên nhóm mẹ theo cây nhóm
create or replace function public.sp_dem_tt_nhom() returns jsonb
language sql stable set search_path = public as $$
  with m as (select nhom_id, chat_lieu, kich_thuoc from public.sp_mau_v
             where dang_ban and (public.sp_sua_duoc() or (not an and not nhom_an))),
  x as (select nhom_id, 'cl' as k, unnest(chat_lieu) as v from m
        union all select nhom_id, 'kt', unnest(kich_thuoc) from m),
  g as (select nhom_id, k, v, count(*) as s from x group by 1, 2, 3)
  select coalesce(jsonb_agg(jsonb_build_object('n', nhom_id, 'k', k, 'v', v, 's', s)), '[]'::jsonb) from g;
$$;
create or replace function public.sp_kh_dem_tt_nhom() returns jsonb
language sql stable set search_path = public as $$
  with x as (select nhom_id, 'cl' as k, unnest(chat_lieu) as v from public.sp_kh_mau
             union all select nhom_id, 'kt', unnest(kich_thuoc) from public.sp_kh_mau),
  g as (select nhom_id, k, v, count(*) as s from x group by 1, 2, 3)
  select coalesce(jsonb_agg(jsonb_build_object('n', nhom_id, 'k', k, 'v', v, 's', s)), '[]'::jsonb) from g;
$$;
revoke all on function public.sp_dem_tt_nhom(), public.sp_kh_dem_tt_nhom() from public;
grant execute on function public.sp_dem_tt_nhom(), public.sp_kh_dem_tt_nhom() to anon, authenticated, service_role;

notify pgrst, 'reload schema';
