-- Catalog sp_* — 19/12/2026 (chị, anh Hải chuyển). Monsieur Claude. Chạy SAU các file supabase-schema-sp*.sql khác. Chạy lại được.
-- (1) "Ẩn / hiện riêng cho nhân viên và khách": sản phẩm / nhóm CHỈ NHÂN VIÊN thấy (nhân viên lọc tìm hàng), khách + mọi đại lý không thấy.
--     sp_tuy_chinh.an_khach, sp_nhom.an_khach. an = ẩn với MỌI người (như cũ); an_khach = chỉ ẩn với khách.
-- (2) "Lọc theo khoảng giá khách cần": sp_mau.gia_ds = {"_le": [giá lẻ các mẫu], "<bảng giá Kiot>": [giá các mẫu]} (dựng bằng sp_lam_moi_gia,
--     gọi cuối sp_lam_moi_mau) → view có cột gia_mr (nummultirange) để lọc ĐÚNG: có ít nhất 1 mẫu nằm trong khoảng (PostgREST gia_mr=ov.{[tu,den]}).
--     Nhân viên / quản lý: giá lẻ. Khách có tài khoản: giá nhóm mình. Khách chưa đăng nhập: rỗng (không lộ giá qua bộ lọc).
-- Bản mới nhất của: view sp_mau_v, sp_kh_mau, sp_kh_nhom; hàm sp_lam_moi_mau, sp_luu_tuy_chinh, sp_luu_nhieu.

alter table public.sp_tuy_chinh add column if not exists an_khach boolean not null default false;
alter table public.sp_nhom add column if not exists an_khach boolean not null default false;
alter table public.sp_mau add column if not exists gia_ds jsonb;

-- mảng giá jsonb -> nummultirange (mỗi giá 1 điểm)
create or replace function public.sp_mr(j jsonb) returns nummultirange
language sql immutable set search_path = public as $$
  select range_agg(numrange(x::numeric, x::numeric, '[]')) from jsonb_array_elements_text(coalesce(j, '[]')) x where x ~ '^[0-9.]+$' and x::numeric > 0;
$$;

create or replace function public.sp_lam_moi_gia() returns integer
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  with h as (select mau_id, gia, gia_dl from public.sp_hang where not da_xoa and dang_ban and coalesce(loai, 2) <> 3),
  le as (select mau_id, jsonb_build_object('_le', jsonb_agg(distinct gia)) as o from h where gia > 0 group by mau_id),
  bg as (select mau_id, jsonb_object_agg(k, v) as o from (
           select h.mau_id, e.key as k, jsonb_agg(distinct e.value::numeric) as v
           from h, jsonb_each_text(h.gia_dl) e where e.value ~ '^[0-9.]+$' and e.value::numeric > 0 group by 1, 2) x group by mau_id),
  ds as (select coalesce(le.mau_id, bg.mau_id) as mau_id, coalesce(le.o, '{}') || coalesce(bg.o, '{}') as o
         from le full join bg on bg.mau_id = le.mau_id)
  update public.sp_mau m set gia_ds = ds.o from ds where ds.mau_id = m.mau_id and m.gia_ds is distinct from ds.o;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.sp_lam_moi_gia() from public, anon, authenticated;

create or replace function public.sp_lam_moi_mau()
 returns integer language plpgsql security definer set search_path to 'public' as $function$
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
  perform public.sp_lam_moi_gia();  -- giá từng mẫu để lọc khoảng giá (19/12)
  perform public.sp_nhom_rieng_duong();   -- nhóm + sản phẩm tự thêm (15/12)
  perform public.sp_rieng_vao_mau();
  return n;
end $function$;

-- nhân viên / quản lý: thêm an_khach (của sản phẩm), nhom_an_khach, chi_nv (= khách không thấy vì sản phẩm hoặc nhóm), gia_mr (giá lẻ)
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
    m.ton_tt,
    COALESCE(t.an_khach, false) AS an_khach,
    (EXISTS (SELECT 1 FROM sp_nhom n WHERE (n.an_khach AND (n.id = ANY (m.nhom_duong))))) AS nhom_an_khach,
    (COALESCE(t.an_khach, false) OR EXISTS (SELECT 1 FROM sp_nhom n WHERE (n.an_khach AND (n.id = ANY (m.nhom_duong))))) AS chi_nv,
    sp_mr(m.gia_ds -> '_le') AS gia_mr
   FROM (sp_mau m LEFT JOIN sp_tuy_chinh t ON ((t.mau_id = m.mau_id)));

-- khách: bỏ thêm hàng / nhóm chỉ nhân viên; gia_mr = giá nhóm mình (chưa đăng nhập: rỗng)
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
    NULL::numeric AS ton_kb,
    m.chat_lieu, m.kich_thuoc, m.rieng,
    ( SELECT jsonb_object_agg(e.key, jsonb_build_object('c', (COALESCE(((e.value ->> 't'::text))::numeric, (0)::numeric) > (0)::numeric), 'g',
                CASE WHEN (c.kh_id IS NOT NULL) THEN ((e.value -> 'b'::text) -> c.bang_gia) ELSE NULL::jsonb END))
           FROM jsonb_each(m.ton_tt) e(key, value)) AS tt_loc,
    CASE WHEN (c.kh_id IS NOT NULL) THEN sp_mr(m.gia_ds -> c.bang_gia) ELSE NULL::nummultirange END AS gia_mr
   FROM ((sp_mau m
     LEFT JOIN sp_tuy_chinh t ON ((t.mau_id = m.mau_id)))
     LEFT JOIN LATERAL sp_kh_ctx() c(kh_id, ten, loai, loai_ten, bang_gia, le_duoi, le_tren) ON (true))
  WHERE (m.dang_ban AND (NOT COALESCE(t.an, false)) AND (NOT COALESCE(t.an_khach, false))
         AND (NOT (EXISTS (SELECT 1 FROM sp_nhom n WHERE ((n.an OR n.an_khach) AND (n.id = ANY (m.nhom_duong)))))));

create or replace view public.sp_kh_nhom as
 SELECT id, ten, cha_id, duong, duong_ten, khung_ngang, thu_tu
   FROM sp_nhom n
  WHERE (NOT (EXISTS (SELECT 1 FROM sp_nhom a WHERE ((a.an OR a.an_khach) AND (a.id = ANY (n.duong))))));

-- ghi: thêm an_khach (sửa lẻ + hàng loạt)
create or replace function public.sp_luu_tuy_chinh(p_mau_id bigint, p jsonb)
 returns sp_tuy_chinh language plpgsql security definer set search_path to 'public' as $function$
declare r public.sp_tuy_chinh; cu public.sp_tuy_chinh;
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  if not exists (select 1 from public.sp_hang where mau_id = p_mau_id) and not exists (select 1 from public.sp_rieng where id = p_mau_id) then
    raise exception 'Không có sản phẩm %', p_mau_id; end if;
  insert into public.sp_tuy_chinh (mau_id) values (p_mau_id) on conflict (mau_id) do nothing;
  select * into cu from public.sp_tuy_chinh where mau_id = p_mau_id;
  update public.sp_tuy_chinh set
    an       = case when p ? 'an'       then coalesce((p ->> 'an')::boolean, false)       else an end,
    an_khach = case when p ? 'an_khach' then coalesce((p ->> 'an_khach')::boolean, false) else an_khach end,
    noi_bat  = case when p ? 'noi_bat'  then coalesce((p ->> 'noi_bat')::boolean, false)  else noi_bat end,
    ghi_chu = case when p ? 'ghi_chu' then nullif(btrim(p ->> 'ghi_chu'), '')          else ghi_chu end,
    mo_ta   = case when p ? 'mo_ta'   then nullif(btrim(p ->> 'mo_ta'), '')            else mo_ta end,
    anh_bia = case when p ? 'anh_bia' then nullif(p ->> 'anh_bia', '')                 else anh_bia end,
    anh_an  = case when p ? 'anh_an' and jsonb_typeof(p -> 'anh_an') = 'array' then p -> 'anh_an' else anh_an end,
    cho_duyet = false,
    sua_boi = coalesce((select ten from public.sp_tk() limit 1), auth.jwt() -> 'app_metadata' ->> 'name', 'không rõ'),
    sua_luc = now()
  where mau_id = p_mau_id returning * into r;
  if coalesce(current_setting('sp.lo', true), '') <> '1' then   -- sửa lẻ 1 sản phẩm (sửa hàng loạt ghi 1 dòng ở sp_luu_nhieu)
    perform public.sp_ghi_nk(
      case when p ? 'an' and r.an then 'Ẩn sản phẩm'
           when p ? 'an_khach' and r.an_khach then 'Chỉ nhân viên thấy (ẩn khách)'
           when p ? 'an' or p ? 'an_khach' then case when cu.cho_duyet then 'Duyệt / hiện sản phẩm' else 'Hiện sản phẩm cho mọi người' end
           when p ? 'noi_bat' then case when r.noi_bat then 'Đặt nổi bật' else 'Bỏ nổi bật' end else 'Sửa hiển thị sản phẩm' end,
      public.sp_ten_sp(p_mau_id), jsonb_build_object('mau_id', p_mau_id, 'thay_doi', p), 'thuong');
  end if;
  return r;
end $function$;

create or replace function public.sp_luu_nhieu(p_ids bigint[], p jsonb)
 returns integer language plpgsql security definer set search_path to 'public' as $function$
declare i bigint; n int := 0;
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  if coalesce(array_length(p_ids, 1), 0) > 2000 then raise exception 'Tối đa 2000 sản phẩm / lần'; end if;
  p := jsonb_strip_nulls(jsonb_build_object('an', p -> 'an', 'an_khach', p -> 'an_khach', 'noi_bat', p -> 'noi_bat'));   -- hàng loạt: chỉ ẩn / chỉ NV / nổi bật
  perform set_config('sp.lo', '1', true);
  foreach i in array coalesce(p_ids, '{}') loop
    if exists (select 1 from public.sp_hang where mau_id = i) or exists (select 1 from public.sp_rieng where id = i) then
      perform public.sp_luu_tuy_chinh(i, p); n := n + 1; end if;
  end loop;
  perform set_config('sp.lo', '', true);
  perform public.sp_ghi_nk(
    case when coalesce((p ->> 'an')::boolean, false) then 'Ẩn hàng loạt'
         when coalesce((p ->> 'an_khach')::boolean, false) then 'Chỉ nhân viên thấy hàng loạt (ẩn khách)'
         when p ? 'an' or p ? 'an_khach' then 'Hiện / duyệt hàng loạt'
         else case when (p ->> 'noi_bat')::boolean then 'Nổi bật hàng loạt' else 'Bỏ nổi bật hàng loạt' end end,
    n || ' sản phẩm' || case when n <= 3 then ': ' || (select string_agg(public.sp_ten_sp(x), '; ') from unnest(p_ids) x) else '' end,
    jsonb_build_object('so', n, 'ids', (select jsonb_agg(x) from (select unnest(p_ids) x limit 200) z), 'thay_doi', p),
    case when (coalesce((p ->> 'an')::boolean, false) or coalesce((p ->> 'an_khach')::boolean, false)) and n >= 50 then 'chu_y' else 'thuong' end);
  return n;
end $function$;

-- nhóm chỉ nhân viên thấy (khách + đại lý không thấy cả nhóm lẫn hàng trong nhóm)
create or replace function public.sp_luu_nhom_khach(p_id bigint, p_an_khach boolean)
 returns void language plpgsql security definer set search_path to 'public' as $function$
declare v_ten text; v_so int;
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  update public.sp_nhom set an_khach = coalesce(p_an_khach, false) where id = p_id returning duong_ten into v_ten;
  if not found then raise exception 'Không có nhóm %', p_id; end if;
  select count(*) into v_so from public.sp_mau where dang_ban and p_id = any (nhom_duong);
  perform public.sp_ghi_nk(case when p_an_khach then 'Nhóm chỉ nhân viên thấy (ẩn khách)' else 'Hiện nhóm cho khách' end,
    coalesce(v_ten, 'nhóm ' || p_id) || ' (' || v_so || ' sản phẩm)',
    jsonb_build_object('nhom_id', p_id, 'an_khach', p_an_khach, 'so_sp', v_so), case when p_an_khach and v_so >= 100 then 'chu_y' else 'thuong' end);
end $function$;
revoke all on function public.sp_luu_nhom_khach(bigint, boolean) from public;
grant execute on function public.sp_luu_nhom_khach(bigint, boolean) to anon, authenticated, service_role;
grant execute on function public.sp_mr(jsonb) to anon, authenticated, service_role;

select public.sp_lam_moi_gia();
notify pgrst, 'reload schema';
