-- Lọc theo CHẤT LIỆU / KÍCH THƯỚC (chị, anh chuyển 15/12/2026). Monsieur Claude.
-- Thuộc tính lấy từ biến thể Kiot (sp_hang.thuoc_tinh [{k,v}]) gộp lên sản phẩm: sp_mau.chat_lieu / kich_thuoc (mảng giá trị).
-- Giá trị chỉ khác hoa / thường / khoảng trắng gộp làm 1 (lấy cách viết nhiều sản phẩm dùng nhất). KHÔNG sửa chính tả — sai thì sửa trên Kiot.
-- Dựng lại trong sp_lam_moi_mau() (bản mới nhất của hàm này; bản trước ở supabase-schema-sp-combo.sql).

alter table public.sp_mau add column if not exists chat_lieu text[] not null default '{}';
alter table public.sp_mau add column if not exists kich_thuoc text[] not null default '{}';

create or replace function public.sp_lam_moi_tt() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  update public.sp_mau set chat_lieu = '{}', kich_thuoc = '{}' where chat_lieu <> '{}' or kich_thuoc <> '{}';
  with x as (
    select h.mau_id, upper(trim(e ->> 'k')) as k, regexp_replace(trim(e ->> 'v'), '\s+', ' ', 'g') as v
    from public.sp_hang h, jsonb_array_elements(case when jsonb_typeof(h.thuoc_tinh) = 'array' then h.thuoc_tinh else '[]' end) e
    where not h.da_xoa and h.dang_ban and coalesce(h.loai, 2) <> 3
      and upper(trim(e ->> 'k')) in ('CHẤT LIỆU', 'KÍCH THƯỚC') and trim(coalesce(e ->> 'v', '')) <> ''),
  c as (   -- cách viết chuẩn của mỗi giá trị = cách viết nhiều sản phẩm dùng nhất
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
  return n;
end $$;
revoke execute on function public.sp_lam_moi_tt() from public, anon, authenticated;
grant execute on function public.sp_lam_moi_tt() to service_role;

create or replace function public.sp_lam_moi_mau() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  perform public.sp_tinh_combo();   -- tồn combo theo hàng thành phần, trước khi gộp
  delete from public.sp_mau where true;   -- có WHERE: pg_safeupdate chặn DELETE trơn qua PostgREST
  with h as (
    select *, (id = mau_id) as la_cha from public.sp_hang
    where not da_xoa and dang_ban and coalesce(loai, 2) <> 3),   -- ngừng KD: không lên catalog
  g as (
    select mau_id,
      (array_agg(ten order by la_cha desc, id))[1] as ten,
      (array_agg(ma order by la_cha desc, id))[1] as ma,
      (array_agg(nhom_id order by la_cha desc, id))[1] as nhom_id,
      count(*) as so_ban,
      (array_agg(anh ->> 0 order by la_cha desc, id) filter (where jsonb_array_length(anh) > 0))[1] as anh,
      (array_agg(jsonb_array_length(anh) order by la_cha desc, id) filter (where jsonb_array_length(anh) > 0))[1] as so_anh,
      min(gia) filter (where gia > 0) as gia_min, max(gia) as gia_max,
      sum(ton_tong) as ton_tong, sum(dat_tong) as dat_tong,
      string_agg(tim, ' ') as tim, max(sua_kiot) as sua_kiot
    from h group by mau_id),
  tc as (select mau_id, jsonb_object_agg(k, s) as ton_cn from (
           select h.mau_id, 'c' || e.key as k, sum(coalesce((e.value ->> 't')::numeric, 0)) as s
           from h, jsonb_each(h.ton) e group by 1, 2) x group by mau_id),
  bg as (select mau_id, jsonb_object_agg(k, jsonb_build_array(mn, mx)) as gia_bang from (
           select h.mau_id, e.key as k, min(e.value::numeric) filter (where e.value::numeric > 0) as mn, max(e.value::numeric) as mx
           from h, jsonb_each_text(h.gia_dl) e where e.value ~ '^-?[0-9.]+$' group by 1, 2) x
         where mn is not null group by mau_id)
  insert into public.sp_mau (mau_id, ten, ma, nhom_id, nhom, nhom_duong, so_bien_the, anh, so_anh, gia_min, gia_max,
                             ton_tong, dat_tong, ton_cn, dang_ban, tim, sua_kiot, cap_nhat, gia_bang)
  select g.mau_id, g.ten, g.ma, g.nhom_id, n.ten, coalesce(n.duong, array[g.nhom_id]),
         greatest(g.so_ban, 1), g.anh, coalesce(g.so_anh, 0),
         g.gia_min, g.gia_max, coalesce(g.ton_tong, 0), coalesce(g.dat_tong, 0), coalesce(tc.ton_cn, '{}'),
         true, g.tim, g.sua_kiot, now(), coalesce(bg.gia_bang, '{}')
  from g left join tc using (mau_id) left join bg using (mau_id) left join public.sp_nhom n on n.id = g.nhom_id;
  get diagnostics n = row_count;
  perform public.sp_lam_moi_tt();   -- chất liệu / kích thước để lọc (15/12)
  return n;
end $$;
revoke execute on function public.sp_lam_moi_mau() from public, anon, authenticated;
grant execute on function public.sp_lam_moi_mau() to service_role;

-- View nhân viên / quản lý: thêm 2 cột ở cuối (giữ security_invoker)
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
    m.chat_lieu, m.kich_thuoc
   FROM (sp_mau m LEFT JOIN sp_tuy_chinh t ON ((t.mau_id = m.mau_id)));

-- View khách: thêm 2 cột ở cuối (view chủ sở hữu, không security_invoker — như cũ)
create or replace view public.sp_kh_mau as
 SELECT m.mau_id, m.ten, m.ma, m.nhom_id, m.nhom_duong, m.so_bien_the, m.so_anh,
        CASE
            WHEN (NULLIF(t.anh_bia, ''::text) IS NOT NULL) THEN t.anh_bia
            WHEN (COALESCE(t.anh_an, '[]'::jsonb) ? m.anh) THEN NULL::text
            ELSE m.anh
        END AS anh,
        CASE WHEN (c.kh_id IS NOT NULL) THEN (((m.gia_bang -> c.bang_gia) ->> 0))::numeric ELSE NULL::numeric END AS gia_min,
        CASE WHEN (c.kh_id IS NOT NULL) THEN (((m.gia_bang -> c.bang_gia) ->> 1))::numeric ELSE NULL::numeric END AS gia_max,
    (m.ton_tong > (0)::numeric) AS con_hang,
    m.tim, m.sua_kiot,
    COALESCE(t.noi_bat, false) AS noi_bat,
        CASE WHEN (c.kh_id IS NOT NULL) THEN sp_tron((m.gia_min * ((1)::numeric - (c.le_duoi / (100)::numeric))), false) ELSE NULL::numeric END AS le_min,
        CASE WHEN (c.kh_id IS NOT NULL) THEN sp_tron((m.gia_max * ((1)::numeric + (c.le_tren / (100)::numeric))), true) ELSE NULL::numeric END AS le_max,
        CASE WHEN (c.kh_id IS NOT NULL) THEN GREATEST(m.ton_tong, (0)::numeric) ELSE NULL::numeric END AS ton_kb,
    m.chat_lieu, m.kich_thuoc
   FROM ((sp_mau m
     LEFT JOIN sp_tuy_chinh t ON ((t.mau_id = m.mau_id)))
     LEFT JOIN LATERAL sp_kh_ctx() c(kh_id, ten, loai, loai_ten, bang_gia, le_duoi, le_tren) ON (true))
  WHERE (m.dang_ban AND (NOT COALESCE(t.an, false)) AND (NOT (EXISTS (SELECT 1 FROM sp_nhom n WHERE (n.an AND (n.id = ANY (m.nhom_duong)))))));

-- Đếm số sản phẩm theo từng giá trị (danh sách trong ô lọc). k = 'cl' chất liệu / 'kt' kích thước.
create or replace function public.sp_dem_tt() returns table(k text, v text, so int)
language sql stable set search_path = public as $$
  select x.k, x.v, count(*)::int from (
    select 'cl' as k, unnest(m.chat_lieu) as v from public.sp_mau_v m
      where m.dang_ban and (public.sp_sua_duoc() or (not m.an and not m.nhom_an))
    union all
    select 'kt', unnest(m.kich_thuoc) from public.sp_mau_v m
      where m.dang_ban and (public.sp_sua_duoc() or (not m.an and not m.nhom_an))) x
  group by 1, 2 order by 3 desc, 2;
$$;
create or replace function public.sp_kh_dem_tt() returns table(k text, v text, so int)
language sql stable set search_path = public as $$
  select x.k, x.v, count(*)::int from (
    select 'cl' as k, unnest(chat_lieu) as v from public.sp_kh_mau
    union all
    select 'kt', unnest(kich_thuoc) from public.sp_kh_mau) x
  group by 1, 2 order by 3 desc, 2;
$$;
grant execute on function public.sp_dem_tt(), public.sp_kh_dem_tt() to anon, authenticated, service_role;

select public.sp_lam_moi_tt();
notify pgrst, 'reload schema';
