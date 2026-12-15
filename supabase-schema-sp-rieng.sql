-- NHÓM + SẢN PHẨM TỰ THÊM (không cần mã trên Kiot) + KHUNG ẢNH NGANG theo nhóm (chị, anh chuyển 15/12/2026). Monsieur Claude.
-- • sp_rieng: sản phẩm tự thêm (tên, nhóm, ảnh, mô tả). id từ 9.000.000.000.001 (Kiot ~1 tỉ) -> không bao giờ trùng mã Kiot.
--   Không giá, không tồn. sp_lam_moi_mau() xoá rồi dựng lại sp_mau mỗi lượt đồng bộ -> cuối hàm gọi sp_rieng_vao_mau() chép lại.
-- • sp_nhom.rieng: nhóm tự thêm (id từ 9.000.000.000.001), nằm chung cây nhóm Kiot; Edge chỉ upsert nhóm Kiot nên không đụng tới.
-- • sp_nhom.khung_ngang: xem nhóm này thì ô ảnh khung ngang 4:3 thay vì vuông.
-- • Ảnh: bucket Storage công khai sp-anh; chỉ tài khoản Catalog ADMIN tải lên / xoá (header x-sp-the). Thêm / sửa / xoá nhóm + sản phẩm tự thêm: CHỈ ADMIN (anh Hải 15/12).
-- Bản mới nhất của: sp_lam_moi_mau, sp_tu_an_hang_moi, sp_luu_tuy_chinh, sp_luu_nhieu, sp_ten_sp, view sp_mau_v, sp_kh_mau, sp_kh_nhom. Chạy lại được.

alter table public.sp_nhom add column if not exists rieng boolean not null default false;
alter table public.sp_nhom add column if not exists khung_ngang boolean not null default false;
alter table public.sp_mau  add column if not exists rieng boolean not null default false;
create unique index if not exists sp_nhom_rieng_ten on public.sp_nhom (coalesce(cha_id, 0), lower(ten)) where rieng;
create sequence if not exists public.sp_rieng_id_seq start 9000000000001 minvalue 9000000000001;

create table if not exists public.sp_rieng (
  id bigint primary key default nextval('public.sp_rieng_id_seq'),
  khoa uuid unique,                         -- khoá trang tự sinh cho mỗi lần mở ô thêm: bấm 2 lần / mạng chập chờn không tạo trùng
  ten text not null, nhom_id bigint not null references public.sp_nhom (id),
  anh jsonb not null default '[]', mo_ta text,
  tao_boi text, tao_luc timestamptz not null default now(), sua_boi text, sua_luc timestamptz not null default now());
alter table public.sp_rieng enable row level security;
revoke all on public.sp_rieng from anon, authenticated, public;
grant all on public.sp_rieng to service_role;
grant select on public.sp_rieng to anon;
drop policy if exists sp_rieng_xem on public.sp_rieng;
create policy sp_rieng_xem on public.sp_rieng for select to anon using ((select public.sp_duoc_xem()));
revoke all on sequence public.sp_rieng_id_seq from anon, authenticated, public;

-- chữ thường không dấu, giống boDau() ở Edge / trang (để tìm kiếm)
create or replace function public.sp_bo_dau(p text) returns text
language sql immutable set search_path = public as $$
  select btrim(regexp_replace(replace(regexp_replace(normalize(lower(coalesce(p, '')), NFD), U&'[\0300-\036F]', '', 'g'), 'đ', 'd'), '\s+', ' ', 'g'));
$$;

-- đường nhóm (gốc -> con) của nhóm tự thêm; nhóm mẹ Kiot đổi tên / chuyển chỗ thì lượt đồng bộ sau tự đúng lại
create or replace function public.sp_nhom_rieng_duong() returns void
language sql security definer set search_path = public as $$
  with recursive c as (
    select n.id, n.duong as d, n.duong_ten as t from public.sp_nhom n where not n.rieng
    union all
    select n.id, array[n.id], n.ten from public.sp_nhom n where n.rieng and n.cha_id is null
    union all
    select n.id, c.d || n.id, c.t || ' › ' || n.ten from public.sp_nhom n join c on n.cha_id = c.id where n.rieng)
  update public.sp_nhom n set duong = c.d, duong_ten = c.t, goc_id = c.d[1]
  from c where c.id = n.id and n.rieng and (n.duong is distinct from c.d or n.duong_ten is distinct from c.t);
$$;

-- chép sản phẩm tự thêm vào sp_mau (p_id null = tất cả)
create or replace function public.sp_rieng_vao_mau(p_id bigint default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from public.sp_mau where rieng and (p_id is null or mau_id = p_id);
  insert into public.sp_mau (mau_id, ten, ma, nhom_id, nhom, nhom_duong, so_bien_the, anh, so_anh, dang_ban, tim, sua_kiot, cap_nhat, rieng)
  select r.id, r.ten, '', r.nhom_id, n.ten, n.duong, 1, r.anh ->> 0, jsonb_array_length(r.anh), true,
         public.sp_bo_dau(r.ten || ' ' || n.ten), r.sua_luc, now(), true
  from public.sp_rieng r join public.sp_nhom n on n.id = r.nhom_id
  where p_id is null or r.id = p_id;
end $$;
revoke execute on function public.sp_nhom_rieng_duong(), public.sp_rieng_vao_mau(bigint) from public, anon, authenticated;
grant execute on function public.sp_nhom_rieng_duong(), public.sp_rieng_vao_mau(bigint) to service_role;

-- ── dựng lại sp_mau: như bản -loc-tt, thêm 2 dòng cuối ──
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
  perform public.sp_nhom_rieng_duong();   -- nhóm + sản phẩm tự thêm (15/12)
  perform public.sp_rieng_vao_mau();
  return n;
end $$;
revoke execute on function public.sp_lam_moi_mau() from public, anon, authenticated;
grant execute on function public.sp_lam_moi_mau() to service_role;

-- tự ẩn hàng mới: chỉ hàng từ Kiot
create or replace function public.sp_tu_an_hang_moi() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if coalesce((select gia_tri from public.sp_moc where khoa = 'an_hang_moi'), '0') <> '1' then return 0; end if;
  insert into public.sp_tuy_chinh (mau_id, an, cho_duyet, sua_boi, sua_luc)
  select m.mau_id, true, true, 'Tự ẩn: hàng mới từ Kiot', now() from public.sp_mau m
  where not m.rieng and not exists (select 1 from public.sp_tuy_chinh t where t.mau_id = m.mau_id)
  on conflict (mau_id) do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function public.sp_ten_sp(p_mau_id bigint) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select concat_ws(' · ', nullif(ma, ''), ten) from public.sp_mau where mau_id = p_mau_id), 'SP ' || p_mau_id);
$$;

-- ẩn / hiện, nổi bật: nhận cả sản phẩm tự thêm
create or replace function public.sp_luu_tuy_chinh(p_mau_id bigint, p jsonb) returns public.sp_tuy_chinh
language plpgsql security definer set search_path = public as $$
declare r public.sp_tuy_chinh; cu public.sp_tuy_chinh;
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  if not exists (select 1 from public.sp_hang where mau_id = p_mau_id) and not exists (select 1 from public.sp_rieng where id = p_mau_id) then
    raise exception 'Không có sản phẩm %', p_mau_id; end if;
  insert into public.sp_tuy_chinh (mau_id) values (p_mau_id) on conflict (mau_id) do nothing;
  select * into cu from public.sp_tuy_chinh where mau_id = p_mau_id;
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
  if coalesce(current_setting('sp.lo', true), '') <> '1' then   -- sửa lẻ 1 sản phẩm (sửa hàng loạt ghi 1 dòng ở sp_luu_nhieu)
    perform public.sp_ghi_nk(
      case when p ? 'an' then case when r.an then 'Ẩn sản phẩm' else (case when cu.cho_duyet then 'Duyệt / hiện sản phẩm' else 'Hiện sản phẩm' end) end
           when p ? 'noi_bat' then case when r.noi_bat then 'Đặt nổi bật' else 'Bỏ nổi bật' end else 'Sửa hiển thị sản phẩm' end,
      public.sp_ten_sp(p_mau_id), jsonb_build_object('mau_id', p_mau_id, 'thay_doi', p), 'thuong');
  end if;
  return r;
end $$;
create or replace function public.sp_luu_nhieu(p_ids bigint[], p jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare i bigint; n int := 0;
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  if coalesce(array_length(p_ids, 1), 0) > 2000 then raise exception 'Tối đa 2000 sản phẩm / lần'; end if;
  p := jsonb_strip_nulls(jsonb_build_object('an', p -> 'an', 'noi_bat', p -> 'noi_bat'));   -- hàng loạt: chỉ ẩn / nổi bật
  perform set_config('sp.lo', '1', true);
  foreach i in array coalesce(p_ids, '{}') loop
    if exists (select 1 from public.sp_hang where mau_id = i) or exists (select 1 from public.sp_rieng where id = i) then
      perform public.sp_luu_tuy_chinh(i, p); n := n + 1; end if;
  end loop;
  perform set_config('sp.lo', '', true);
  perform public.sp_ghi_nk(
    case when p ? 'an' then case when (p ->> 'an')::boolean then 'Ẩn hàng loạt' else 'Hiện / duyệt hàng loạt' end
         else case when (p ->> 'noi_bat')::boolean then 'Nổi bật hàng loạt' else 'Bỏ nổi bật hàng loạt' end end,
    n || ' sản phẩm' || case when n <= 3 then ': ' || (select string_agg(public.sp_ten_sp(x), '; ') from unnest(p_ids) x) else '' end,
    jsonb_build_object('so', n, 'ids', (select jsonb_agg(x) from (select unnest(p_ids) x limit 200) z), 'thay_doi', p),
    case when (p ->> 'an')::boolean and n >= 50 then 'chu_y' else 'thuong' end);
  return n;
end $$;

-- ── VIEW (chỉ thêm cột ở cuối; con_hang của hàng tự thêm = true để khách xếp chung với hàng còn, lọc Còn hàng thì trang loại theo cột rieng) ──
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
    m.chat_lieu, m.kich_thuoc, m.rieng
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
    (m.ton_tong > (0)::numeric OR m.rieng) AS con_hang,
    m.tim, m.sua_kiot,
    COALESCE(t.noi_bat, false) AS noi_bat,
        CASE WHEN (c.kh_id IS NOT NULL) THEN sp_tron((m.gia_min * ((1)::numeric - (c.le_duoi / (100)::numeric))), false) ELSE NULL::numeric END AS le_min,
        CASE WHEN (c.kh_id IS NOT NULL) THEN sp_tron((m.gia_max * ((1)::numeric + (c.le_tren / (100)::numeric))), true) ELSE NULL::numeric END AS le_max,
        CASE WHEN (c.kh_id IS NOT NULL AND NOT m.rieng) THEN GREATEST(m.ton_tong, (0)::numeric) ELSE NULL::numeric END AS ton_kb,
    m.chat_lieu, m.kich_thuoc, m.rieng
   FROM ((sp_mau m
     LEFT JOIN sp_tuy_chinh t ON ((t.mau_id = m.mau_id)))
     LEFT JOIN LATERAL sp_kh_ctx() c(kh_id, ten, loai, loai_ten, bang_gia, le_duoi, le_tren) ON (true))
  WHERE (m.dang_ban AND (NOT COALESCE(t.an, false)) AND (NOT (EXISTS (SELECT 1 FROM sp_nhom n WHERE (n.an AND (n.id = ANY (m.nhom_duong)))))));

create or replace view public.sp_kh_nhom as
 SELECT id, ten, cha_id, duong, duong_ten, khung_ngang
   FROM sp_nhom n
  WHERE (NOT (EXISTS (SELECT 1 FROM sp_nhom a WHERE (a.an AND (a.id = ANY (n.duong))))));

-- trang chi tiết phía khách: chỉ sản phẩm khách được thấy (không ẩn, nhóm không ẩn)
create or replace view public.sp_kh_rieng as
 select r.id, r.ten, r.anh, r.mo_ta, r.sua_luc from public.sp_rieng r join public.sp_kh_mau k on k.mau_id = r.id;
revoke all on public.sp_kh_rieng from anon, authenticated, public;
grant select on public.sp_kh_rieng to anon, authenticated, service_role;

-- ── GHI ──
-- nhóm tự thêm: p = {id? (sửa), ten, cha_id?, khung_ngang?}
create or replace function public.sp_nhom_rieng_luu(p jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare v_id bigint := (p ->> 'id')::bigint; v_ten text := regexp_replace(btrim(coalesce(p ->> 'ten', '')), '\s+', ' ', 'g');
        v_cha bigint := (p ->> 'cha_id')::bigint; cu public.sp_nhom;
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin được thêm / sửa / xoá'; end if;
  if v_ten = '' or length(v_ten) > 120 then raise exception 'Tên nhóm từ 1 đến 120 ký tự'; end if;
  if v_cha is not null and not exists (select 1 from public.sp_nhom where id = v_cha) then raise exception 'Không có nhóm mẹ này'; end if;
  if exists (select 1 from public.sp_nhom where lower(ten) = lower(v_ten) and coalesce(cha_id, 0) = coalesce(v_cha, 0) and id is distinct from v_id) then
    raise exception 'Đã có nhóm tên "%"', v_ten; end if;
  if v_id is null then
    v_id := nextval('public.sp_rieng_id_seq');
    insert into public.sp_nhom (id, ten, cha_id, rieng, khung_ngang) values (v_id, v_ten, v_cha, true, coalesce((p ->> 'khung_ngang')::boolean, false));
  else
    select * into cu from public.sp_nhom where id = v_id and rieng;
    if cu.id is null then raise exception 'Nhóm này của Kiot, sửa trên Kiot'; end if;
    if v_cha is not null and exists (select 1 from public.sp_nhom where id = v_cha and v_id = any (duong)) then raise exception 'Không đặt nhóm vào trong chính nó'; end if;
    update public.sp_nhom set ten = v_ten, cha_id = v_cha, khung_ngang = coalesce((p ->> 'khung_ngang')::boolean, khung_ngang), cap_nhat = now() where id = v_id;
  end if;
  perform public.sp_nhom_rieng_duong();
  perform public.sp_rieng_vao_mau();
  perform public.sp_ghi_nk(case when cu.id is null then 'Thêm nhóm riêng' else 'Sửa nhóm riêng' end, v_ten,
    jsonb_build_object('nhom_id', v_id, 'cha_id', v_cha, 'ten_cu', cu.ten), 'thuong');
  return v_id;
end $$;

create or replace function public.sp_nhom_rieng_xoa(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare v_ten text; n int;
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin được thêm / sửa / xoá'; end if;
  select ten into v_ten from public.sp_nhom where id = p_id and rieng;
  if v_ten is null then raise exception 'Chỉ xoá được nhóm tự thêm'; end if;
  select count(*) into n from public.sp_rieng where nhom_id = p_id;
  if n > 0 then raise exception 'Nhóm còn % sản phẩm, chuyển hoặc xoá sản phẩm trước', n; end if;
  if exists (select 1 from public.sp_nhom where cha_id = p_id) then raise exception 'Nhóm còn nhóm con, xoá nhóm con trước'; end if;
  delete from public.sp_nhom where id = p_id and rieng;
  perform public.sp_ghi_nk('Xoá nhóm riêng', v_ten, jsonb_build_object('nhom_id', p_id), 'thuong');
end $$;

-- khung ảnh ngang / vuông: nhóm nào cũng đặt được (chỉ là hiển thị)
create or replace function public.sp_nhom_khung(p_id bigint, p_ngang boolean) returns void
language plpgsql security definer set search_path = public as $$
declare v_ten text;
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  update public.sp_nhom set khung_ngang = coalesce(p_ngang, false) where id = p_id returning duong_ten into v_ten;
  perform public.sp_ghi_nk(case when p_ngang then 'Khung ảnh ngang' else 'Khung ảnh vuông' end, coalesce(v_ten, 'nhóm ' || p_id), jsonb_build_object('nhom_id', p_id), 'thuong');
end $$;

-- sản phẩm tự thêm: p = {id? (sửa) | khoa (thêm), ten, nhom_id, anh [url bucket sp-anh], mo_ta}
create or replace function public.sp_rieng_luu(p jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare v_id bigint := (p ->> 'id')::bigint; v_ten text := regexp_replace(btrim(coalesce(p ->> 'ten', '')), '\s+', ' ', 'g');
        v_nhom bigint := (p ->> 'nhom_id')::bigint; v_anh jsonb := coalesce(p -> 'anh', '[]'); v_mo text := nullif(btrim(p ->> 'mo_ta'), '');
        v_ai text := coalesce((select ten from public.sp_tk() limit 1), 'không rõ'); v_moi boolean := (p ->> 'id') is null;
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin được thêm / sửa / xoá'; end if;
  if v_ten = '' or length(v_ten) > 200 then raise exception 'Tên sản phẩm từ 1 đến 200 ký tự'; end if;
  if not exists (select 1 from public.sp_nhom where id = v_nhom) then raise exception 'Chưa chọn nhóm'; end if;
  if length(v_mo) > 10000 then raise exception 'Mô tả dài quá 10.000 ký tự'; end if;
  if jsonb_typeof(v_anh) <> 'array' or jsonb_array_length(v_anh) not between 1 and 30 then raise exception 'Cần từ 1 đến 30 ảnh'; end if;
  if exists (select 1 from jsonb_array_elements_text(v_anh) u where u !~ '^https://bcrpxfvvjsjpvbksqzls\.supabase\.co/storage/v1/object/public/sp-anh/[A-Za-z0-9/_.-]+$') then
    raise exception 'Đường dẫn ảnh không hợp lệ'; end if;
  if v_moi then
    if (p ->> 'khoa') is null then raise exception 'Thiếu khoá tạo'; end if;
    insert into public.sp_rieng (khoa, ten, nhom_id, anh, mo_ta, tao_boi, sua_boi)
    values ((p ->> 'khoa')::uuid, v_ten, v_nhom, v_anh, v_mo, v_ai, v_ai) on conflict (khoa) do nothing returning id into v_id;
    if v_id is null then select id into v_id from public.sp_rieng where khoa = (p ->> 'khoa')::uuid; return v_id; end if;   -- gửi lặp: trả dòng đã có
    insert into public.sp_tuy_chinh (mau_id, sua_boi, sua_luc) values (v_id, v_ai, now()) on conflict (mau_id) do nothing;
  else
    update public.sp_rieng set ten = v_ten, nhom_id = v_nhom, anh = v_anh, mo_ta = v_mo, sua_boi = v_ai, sua_luc = now() where id = v_id;
    if not found then raise exception 'Sản phẩm này đã bị xoá'; end if;
  end if;
  perform public.sp_rieng_vao_mau(v_id);
  perform public.sp_ghi_nk(case when v_moi then 'Thêm sản phẩm riêng' else 'Sửa sản phẩm riêng' end, v_ten,
    jsonb_build_object('mau_id', v_id, 'nhom_id', v_nhom, 'so_anh', jsonb_array_length(v_anh)), 'thuong');
  return v_id;
end $$;

-- xoá hẳn: trả danh sách ảnh để trang xoá tệp trong bucket; nhật ký giữ tên / mô tả
create or replace function public.sp_rieng_xoa(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.sp_rieng;
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin được thêm / sửa / xoá'; end if;
  delete from public.sp_rieng where id = p_id returning * into r;
  if r.id is null then raise exception 'Sản phẩm này đã bị xoá'; end if;
  delete from public.sp_mau where mau_id = p_id and rieng;
  delete from public.sp_tuy_chinh where mau_id = p_id;
  perform public.sp_ghi_nk('Xoá sản phẩm riêng', r.ten, jsonb_build_object('mau_id', p_id, 'nhom_id', r.nhom_id, 'mo_ta', r.mo_ta, 'so_anh', jsonb_array_length(r.anh)), 'chu_y');
  return r.anh;
end $$;
revoke execute on function public.sp_nhom_rieng_luu(jsonb), public.sp_nhom_rieng_xoa(bigint), public.sp_nhom_khung(bigint, boolean), public.sp_rieng_luu(jsonb), public.sp_rieng_xoa(bigint) from public;
grant execute on function public.sp_nhom_rieng_luu(jsonb), public.sp_nhom_rieng_xoa(bigint), public.sp_nhom_khung(bigint, boolean), public.sp_rieng_luu(jsonb), public.sp_rieng_xoa(bigint) to anon, authenticated, service_role;

-- ── KHO ẢNH ──
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('sp-anh', 'sp-anh', true, 5242880, array['image/jpeg', 'image/webp', 'image/png'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists sp_anh_them on storage.objects;
drop policy if exists sp_anh_doc on storage.objects;
drop policy if exists sp_anh_xoa on storage.objects;
create policy sp_anh_them on storage.objects for insert to anon with check (bucket_id = 'sp-anh' and (select public.sp_quan_tri()));
create policy sp_anh_doc on storage.objects for select to anon using (bucket_id = 'sp-anh' and (select public.sp_quan_tri()));   -- xem ảnh qua link công khai không cần quyền này
create policy sp_anh_xoa on storage.objects for delete to anon using (bucket_id = 'sp-anh' and (select public.sp_quan_tri()));

-- 3 nhóm tượng chị yêu cầu: Tây Phương · Ta Bà · Hoa Nghiêm Tam Thánh
update public.sp_nhom set khung_ngang = true where id in (1000321888, 1000321889, 1000321890);
notify pgrst, 'reload schema';
