-- Catalog sp_* — 18/12/2026 (anh Hải: "lọc 16inch 40cm đang hiện tồn cả 3 size — lọc như nào phải ra tồn chuẩn"). Monsieur Claude.
-- Chạy SAU supabase-schema-sp-si-ton-kt.sql. Chạy lại được.
-- Ô sản phẩm gộp mọi biến thể -> lọc kích thước / chất liệu vẫn hiện tồn + giá của CẢ mẫu. Thêm sp_mau.ton_tt: tồn + giá TỪNG giá trị lọc:
--   khoá 'k_<kích thước>' · 'l_<chất liệu>' · 'kl_<kích thước>~<chất liệu>' (giá trị đã chuẩn hoá như sp_mau.kich_thuoc / chat_lieu, qua sp_khoa_tt)
--   -> {t: tồn tổng, c<chi nhánh>: tồn từng kho (đủ mọi kho, thiếu = 0), g: [giá lẻ min, max], b: {bảng giá: [min, max]}}
-- Trang chọn đúng khoá theo bộ lọc: lọc / sắp xếp / hiện tồn + giá trên ô theo các mẫu khớp. Khách: view sp_kh_mau.tt_loc chỉ có c (còn hàng) + g (giá nhóm mình).
-- Bản mới nhất của: sp_lam_moi_tt, view sp_mau_v, sp_kh_mau.

alter table public.sp_mau add column if not exists ton_tt jsonb not null default '{}';

-- khoá JSON an toàn cho PostgREST (trang gửi trong dấu "..."): bỏ " và \ — trang dùng đúng luật này (khoaTt)
create or replace function public.sp_khoa_tt(v text) returns text language sql immutable as
$$ select replace(replace(v, '"', ''''), '\', '/') $$;

create or replace function public.sp_lam_moi_tt() returns integer
language plpgsql security definer set search_path to 'public' as $function$
declare n int;
begin
  update public.sp_mau set chat_lieu = '{}', kich_thuoc = '{}', ton_tt = '{}' where chat_lieu <> '{}' or kich_thuoc <> '{}' or ton_tt <> '{}';
  with x as (
    select h.id, h.mau_id, upper(trim(e ->> 'k')) as k, regexp_replace(trim(e ->> 'v'), '\s+', ' ', 'g') as v
    from public.sp_hang h, jsonb_array_elements(case when jsonb_typeof(h.thuoc_tinh) = 'array' then h.thuoc_tinh else '[]' end) e
    where not h.da_xoa and h.dang_ban and coalesce(h.loai, 2) <> 3
      and upper(trim(e ->> 'k')) in ('CHẤT LIỆU', 'KÍCH THƯỚC') and trim(coalesce(e ->> 'v', '')) <> ''),
  c as (
    select k, l, (array_agg(v order by so desc, v))[1] as v
    from (select k, lower(v) as l, v, count(distinct mau_id) as so from x group by 1, 2, 3) y group by k, l),
  a as (
    select x.mau_id,
      array_agg(distinct c.v) filter (where x.k = 'CHẤT LIỆU') as cl,
      array_agg(distinct c.v) filter (where x.k = 'KÍCH THƯỚC') as kt
    from x join c on c.k = x.k and c.l = lower(x.v) group by x.mau_id)
  update public.sp_mau m set chat_lieu = coalesce(a.cl, '{}'), kich_thuoc = coalesce(a.kt, '{}')
  from a where a.mau_id = m.mau_id;
  get diagnostics n = row_count;

  -- tồn + giá theo từng giá trị lọc (18/12)
  with x as (
    select h.id, h.mau_id, upper(trim(e ->> 'k')) as k, regexp_replace(trim(e ->> 'v'), '\s+', ' ', 'g') as v
    from public.sp_hang h, jsonb_array_elements(case when jsonb_typeof(h.thuoc_tinh) = 'array' then h.thuoc_tinh else '[]' end) e
    where not h.da_xoa and h.dang_ban and coalesce(h.loai, 2) <> 3
      and upper(trim(e ->> 'k')) in ('CHẤT LIỆU', 'KÍCH THƯỚC') and trim(coalesce(e ->> 'v', '')) <> ''),
  c as (
    select k, l, (array_agg(v order by so desc, v))[1] as v
    from (select k, lower(v) as l, v, count(distinct mau_id) as so from x group by 1, 2, 3) y group by k, l),
  bt as (   -- mỗi biến thể: kích thước + chất liệu đã chuẩn hoá
    select x.id, x.mau_id,
      public.sp_khoa_tt(min(c.v) filter (where x.k = 'KÍCH THƯỚC')) as kt,
      public.sp_khoa_tt(min(c.v) filter (where x.k = 'CHẤT LIỆU')) as cl
    from x join c on c.k = x.k and c.l = lower(x.v) group by x.id, x.mau_id),
  kh as (
    select bt.id, bt.mau_id, z.khoa from bt, lateral (values
      (case when bt.kt is not null then 'k_' || bt.kt end),
      (case when bt.cl is not null then 'l_' || bt.cl end),
      (case when bt.kt is not null and bt.cl is not null then 'kl_' || bt.kt || '~' || bt.cl end)) z(khoa)
    where z.khoa is not null),
  ag as (
    select kh.mau_id, kh.khoa, coalesce(sum(h.ton_tong), 0) as t,
      min(h.gia) filter (where h.gia > 0) as gmin, max(h.gia) as gmax
    from kh join public.sp_hang h on h.id = kh.id group by 1, 2),
  cn as (   -- đủ mọi kho (kho không có hàng = 0) để trang lọc "hết hàng ở kho X" bằng <= 0
    select q.mau_id, q.khoa, jsonb_object_agg('c' || q.cn, q.s) as o from (
      select kh.mau_id, kh.khoa, k.id::text as cn,
        coalesce(sum((h.ton -> k.id::text ->> 't')::numeric), 0) as s
      from kh join public.sp_hang h on h.id = kh.id cross join public.sp_chi_nhanh k group by 1, 2, 3) q
    group by 1, 2),
  bg as (
    select q.mau_id, q.khoa, jsonb_object_agg(q.bk, jsonb_build_array(q.mn, q.mx)) as o from (
      select kh.mau_id, kh.khoa, e.key as bk, min(e.value::numeric) filter (where e.value::numeric > 0) as mn, max(e.value::numeric) as mx
      from kh join public.sp_hang h on h.id = kh.id, jsonb_each_text(h.gia_dl) e
      where e.value ~ '^-?[0-9.]+$' group by 1, 2, 3) q
    where q.mn is not null group by 1, 2),
  tt as (
    select ag.mau_id, jsonb_object_agg(ag.khoa,
      jsonb_build_object('t', ag.t, 'g', jsonb_build_array(ag.gmin, ag.gmax), 'b', coalesce(bg.o, '{}')) || coalesce(cn.o, '{}')) as o
    from ag left join cn using (mau_id, khoa) left join bg using (mau_id, khoa) group by ag.mau_id)
  update public.sp_mau m set ton_tt = tt.o from tt where tt.mau_id = m.mau_id;
  return n;
end $function$;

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
    m.gia_bang,
    m.ton_tt   -- 18/12
   FROM (sp_mau m LEFT JOIN sp_tuy_chinh t ON ((t.mau_id = m.mau_id)));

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
    m.chat_lieu, m.kich_thuoc, m.rieng,
    -- 18/12: theo từng giá trị lọc — c = còn hàng (không lộ số tồn), g = [min, max] giá nhóm mình (chưa đăng nhập: null)
    (SELECT jsonb_object_agg(e.key, jsonb_build_object('c', COALESCE((e.value ->> 't')::numeric, 0) > 0,
        'g', CASE WHEN (c.kh_id IS NOT NULL) THEN (e.value -> 'b' -> c.bang_gia) ELSE NULL::jsonb END))
       FROM jsonb_each(m.ton_tt) e) AS tt_loc
   FROM ((sp_mau m
     LEFT JOIN sp_tuy_chinh t ON ((t.mau_id = m.mau_id)))
     LEFT JOIN LATERAL sp_kh_ctx() c(kh_id, ten, loai, loai_ten, bang_gia, le_duoi, le_tren) ON (true))
  WHERE (m.dang_ban AND (NOT COALESCE(t.an, false)) AND (NOT (EXISTS (SELECT 1 FROM sp_nhom n WHERE (n.an AND (n.id = ANY (m.nhom_duong)))))));

select public.sp_lam_moi_tt();
