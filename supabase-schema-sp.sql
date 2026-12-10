-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- App CATALOG SẢN PHẨM (hh-vibecode/catalog-sp) — tiền tố sp_ / sp-. Monsieur Claude 10/12/2026
-- Nguồn: hàng hoá KiotViet (chỉ ĐỌC Kiot, Edge Function sp-dong-bo kéo về). Project Supabase dùng chung -> chỉ tạo đồ sp_*.
-- Quyền: người đăng nhập (thẻ phiên từ Edge Function dang-nhap) ĐỌC; sửa tuỳ chỉnh catalog = quản trị (la_quan_tri())
--        hoặc tài khoản có mã quyền 'sp-sua'. Giá vốn chỉ quản trị đọc. Ghi dữ liệu Kiot chỉ service_role (Edge).
-- Chạy lại được. SAU ĐÓ PHẢI chạy lại theo thứ tự supabase-schema-sp-xem.sql rồi supabase-schema-sp-khach.sql (10/12) vì file này revoke anon + tạo lại view sp_mau_v.
-- ════════════════════════════════════════════════════════════════════════════════════════════════

-- 1) Dữ liệu kéo từ Kiot ─────────────────────────────────────────────────────────────────────────
create table if not exists public.sp_chi_nhanh (
  id bigint primary key, ten text not null, thu_tu int not null default 0, cap_nhat timestamptz not null default now());

create table if not exists public.sp_nhom (           -- nhóm hàng Kiot (cây cha / con)
  id bigint primary key, ten text not null, cha_id bigint, goc_id bigint,
  duong bigint[] not null default '{}',                -- id từ gốc tới chính nó
  duong_ten text,                                      -- "GỐC › CON › CHÁU"
  an boolean not null default false,                   -- quản lý ẩn cả nhóm (và nhóm con) khỏi catalog
  thu_tu int not null default 0, cap_nhat timestamptz not null default now());

create table if not exists public.sp_hang (           -- 1 dòng = 1 mã hàng Kiot (kể cả từng biến thể)
  id bigint primary key,                               -- id sản phẩm Kiot
  ma text not null, ten text, ten_day text,
  mau_id bigint not null,                              -- masterProductId (hàng cha của các biến thể) hoặc chính id
  co_bien_the boolean not null default false,
  nhom_id bigint, nhom text, don_vi text, loai int,    -- loai Kiot: 1 combo · 2 hàng thường · 3 dịch vụ
  gia numeric not null default 0,                      -- giá bán (basePrice)
  gia_dl jsonb not null default '{}',                  -- {"Bảng giá đại lí chung": 8000000, ...} bảng giá đang hiệu lực
  thuoc_tinh jsonb not null default '[]',              -- [{"k":"KÍCH THƯỚC","v":"48cm"}]
  anh jsonb not null default '[]',                     -- mảng URL ảnh CDN Kiot
  mo_ta text,
  ton jsonb not null default '{}',                     -- {"<id chi nhánh>": {"t": tồn, "d": khách đặt}}
  ton_tong numeric not null default 0, dat_tong numeric not null default 0,
  dang_ban boolean not null default true,              -- isActive (Kiot "Đang kinh doanh")
  ban_duoc boolean not null default true,              -- allowsSale
  tim text,                                            -- chữ thường không dấu: tên + mã + thuộc tính (tìm kiếm)
  sua_kiot timestamptz, da_xoa boolean not null default false,
  cap_nhat timestamptz not null default now());
create index if not exists sp_hang_mau on public.sp_hang (mau_id);
create index if not exists sp_hang_ma on public.sp_hang (ma);
create index if not exists sp_hang_cap_nhat on public.sp_hang (cap_nhat);

create table if not exists public.sp_gia_von (        -- tách riêng để chỉ quản trị đọc
  id bigint primary key, gia_von numeric, cap_nhat timestamptz not null default now());

-- 2) Bảng tổng hợp theo SẢN PHẨM (gộp biến thể) — dựng lại bằng sp_lam_moi_mau() sau mỗi lượt đồng bộ ──────────
create table if not exists public.sp_mau (
  mau_id bigint primary key, ten text, ma text, nhom_id bigint, nhom text, nhom_duong bigint[] not null default '{}',
  so_bien_the int not null default 1, anh text, so_anh int not null default 0,
  gia_min numeric, gia_max numeric, ton_tong numeric not null default 0, dat_tong numeric not null default 0,
  ton_cn jsonb not null default '{}',                  -- {"c<id chi nhánh>": tồn} (số; tiền tố c vì PostgREST hiểu khoá toàn số là chỉ số mảng)
  dang_ban boolean not null default true, tim text, sua_kiot timestamptz, cap_nhat timestamptz not null default now());

-- 3) Tuỳ chỉnh của app (thứ Kiot không có) ──────────────────────────────────────────────────────────
create table if not exists public.sp_tuy_chinh (
  mau_id bigint primary key,
  an boolean not null default false,                   -- ẩn khỏi catalog
  noi_bat boolean not null default false,              -- ghim lên đầu
  ghi_chu text,                                        -- lưu ý NỘI BỘ cho Sale (không gửi khách)
  mo_ta text,                                          -- mô tả gửi khách (thay / bổ sung mô tả Kiot)
  anh_bia text,                                        -- ảnh đại diện chọn tay
  anh_an jsonb not null default '[]',                  -- ảnh Kiot ẩn khỏi catalog (ảnh nội bộ, ảnh xấu)
  sua_boi text, sua_luc timestamptz);

-- 4) Nhật ký đồng bộ + mốc ────────────────────────────────────────────────────────────────────────
create table if not exists public.sp_dong_bo (
  id bigserial primary key, bat_dau timestamptz not null default now(), ket_thuc timestamptz,
  kieu text, ai text, so_sp int, so_ton int, so_xoa int, trang_thai text not null default 'dang_chay', loi text);
create table if not exists public.sp_moc (khoa text primary key, gia_tri text, cap_nhat timestamptz not null default now());

-- 5) RLS: người đăng nhập đọc; ghi chỉ qua service_role / hàm kiểm quyền ─────────────────────────────
do $$ declare t text; begin
  foreach t in array array['sp_chi_nhanh','sp_nhom','sp_hang','sp_gia_von','sp_mau','sp_tuy_chinh','sp_dong_bo','sp_moc'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, public', t);
    execute format('revoke insert, update, delete, truncate on public.%I from authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;
grant usage, select on sequence public.sp_dong_bo_id_seq to service_role;

create or replace function public.sp_sua_duoc() returns boolean
language sql stable security definer set search_path = public as $$
  select public.la_quan_tri()
      or coalesce(auth.jwt() -> 'app_metadata' -> 'permissions', '[]'::jsonb) ? 'sp-sua';
$$;
revoke execute on function public.sp_sua_duoc() from public, anon;
grant execute on function public.sp_sua_duoc() to authenticated, service_role;

do $$ declare t text; begin
  foreach t in array array['sp_chi_nhanh','sp_nhom','sp_hang','sp_mau','sp_tuy_chinh','sp_dong_bo'] loop
    execute format('drop policy if exists %I on public.%I', t || '_doc', t);
    execute format('create policy %I on public.%I for select to authenticated using (true)', t || '_doc', t);
  end loop;
end $$;
drop policy if exists sp_gia_von_doc on public.sp_gia_von;
create policy sp_gia_von_doc on public.sp_gia_von for select to authenticated using (public.la_quan_tri());
-- sp_moc: không policy -> chỉ service_role

-- 6) View cho trang catalog ──────────────────────────────────────────────────────────────────────
create or replace view public.sp_mau_v with (security_invoker = on) as
select m.mau_id, m.ten, m.ma, m.nhom_id, m.nhom, m.nhom_duong, m.so_bien_the, m.so_anh,
       coalesce(nullif(t.anh_bia, ''), m.anh) as anh,
       m.gia_min, m.gia_max, m.ton_tong, m.dat_tong, m.ton_cn, m.dang_ban, m.tim, m.sua_kiot,
       coalesce(t.an, false) as an, coalesce(t.noi_bat, false) as noi_bat,
       coalesce(t.ghi_chu, '') <> '' as co_ghi_chu,
       exists (select 1 from public.sp_nhom n where n.an and n.id = any (m.nhom_duong)) as nhom_an
from public.sp_mau m left join public.sp_tuy_chinh t on t.mau_id = m.mau_id;
revoke all on public.sp_mau_v from anon, public;
grant select on public.sp_mau_v to authenticated;

-- 7) Dựng lại sp_mau từ sp_hang (service_role gọi sau mỗi lượt đồng bộ có thay đổi) ──────────────────
create or replace function public.sp_lam_moi_mau() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  delete from public.sp_mau where true;   -- có WHERE: pg_safeupdate chặn DELETE trơn qua PostgREST
  with h as (
    select *, (id = mau_id) as la_cha from public.sp_hang where not da_xoa and coalesce(loai, 2) <> 3),
  g as (
    select mau_id,
      (array_agg(ten order by la_cha desc, dang_ban desc, id))[1] as ten,
      (array_agg(ma order by la_cha desc, dang_ban desc, id))[1] as ma,
      (array_agg(nhom_id order by la_cha desc, dang_ban desc, id))[1] as nhom_id,
      count(*) filter (where dang_ban) as so_ban, count(*) as so_tat_ca,
      (array_agg(anh ->> 0 order by la_cha desc, dang_ban desc, id) filter (where jsonb_array_length(anh) > 0))[1] as anh,
      min(gia) filter (where gia > 0 and dang_ban) as gia_min, max(gia) filter (where dang_ban) as gia_max,
      sum(ton_tong) as ton_tong, sum(dat_tong) as dat_tong, bool_or(dang_ban) as dang_ban,
      string_agg(tim, ' ') as tim, max(sua_kiot) as sua_kiot
    from h group by mau_id),
  a as (select h.mau_id, count(distinct x.value) as so_anh from h, jsonb_array_elements_text(h.anh) x group by h.mau_id),
  tc as (select mau_id, jsonb_object_agg(k, s) as ton_cn from (
           select h.mau_id, 'c' || e.key as k, sum(coalesce((e.value ->> 't')::numeric, 0)) as s
           from h, jsonb_each(h.ton) e group by 1, 2) x group by mau_id)
  insert into public.sp_mau (mau_id, ten, ma, nhom_id, nhom, nhom_duong, so_bien_the, anh, so_anh, gia_min, gia_max,
                             ton_tong, dat_tong, ton_cn, dang_ban, tim, sua_kiot, cap_nhat)
  select g.mau_id, g.ten, g.ma, g.nhom_id, n.ten, coalesce(n.duong, array[g.nhom_id]),
         greatest(case when g.dang_ban then g.so_ban else g.so_tat_ca end, 1), g.anh, coalesce(a.so_anh, 0),
         g.gia_min, g.gia_max, coalesce(g.ton_tong, 0), coalesce(g.dat_tong, 0), coalesce(tc.ton_cn, '{}'),
         coalesce(g.dang_ban, false), g.tim, g.sua_kiot, now()
  from g left join a using (mau_id) left join tc using (mau_id) left join public.sp_nhom n on n.id = g.nhom_id;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.sp_lam_moi_mau() from public, anon, authenticated;
grant execute on function public.sp_lam_moi_mau() to service_role;

-- Cập nhật TỒN cho mã đã có (từ productOnHands của Kiot). p = [{"id":..,"ton":{..},"ton_tong":..,"dat_tong":..}]
create or replace function public.sp_cap_nhat_ton(p jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  update public.sp_hang h set ton = x.ton, ton_tong = x.ton_tong, dat_tong = x.dat_tong, cap_nhat = now()
  from jsonb_to_recordset(p) as x(id bigint, ton jsonb, ton_tong numeric, dat_tong numeric)
  where h.id = x.id and (h.ton is distinct from x.ton);
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.sp_cap_nhat_ton(jsonb) from public, anon, authenticated;
grant execute on function public.sp_cap_nhat_ton(jsonb) to service_role;

-- Quét toàn bộ xong: mã KHÔNG được chạm tới trong lượt (cap_nhat < mốc bắt đầu) = đã xoá trên Kiot.
-- An toàn: chỉ đánh dấu khi lượt quét chạm >= 95% số mã đang có (tránh lượt lỗi giữa chừng xoá oan cả kho).
create or replace function public.sp_danh_dau_xoa(p_tu timestamptz) returns int
language plpgsql security definer set search_path = public as $$
declare tong int; cham int; n int;
begin
  select count(*), count(*) filter (where cap_nhat >= p_tu) into tong, cham from public.sp_hang where not da_xoa;
  if tong = 0 or cham < tong * 0.95 then return -1; end if;
  update public.sp_hang set da_xoa = true where not da_xoa and cap_nhat < p_tu;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.sp_danh_dau_xoa(timestamptz) from public, anon, authenticated;
grant execute on function public.sp_danh_dau_xoa(timestamptz) to service_role;

-- 8) Hàm cho trang ──────────────────────────────────────────────────────────────────────────────
-- Đếm sản phẩm theo nhóm (thanh bên). Trang tự cộng dồn lên nhóm cha.
create or replace function public.sp_dem_nhom(p_ca_ngung boolean default false) returns table (nhom_id bigint, so int)
language sql stable security invoker set search_path = public as $$
  select m.nhom_id, count(*)::int from public.sp_mau_v m
  where (p_ca_ngung or m.dang_ban) and (public.sp_sua_duoc() or (not m.an and not m.nhom_an))
  group by m.nhom_id;
$$;
revoke execute on function public.sp_dem_nhom(boolean) from public, anon;
grant execute on function public.sp_dem_nhom(boolean) to authenticated;

-- Lưu tuỳ chỉnh 1 sản phẩm. p: chỉ khoá nào có mặt mới đổi (an, noi_bat, ghi_chu, mo_ta, anh_bia, anh_an).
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
    sua_boi = coalesce(auth.jwt() -> 'app_metadata' ->> 'name', auth.jwt() -> 'app_metadata' ->> 'username', 'không rõ'),
    sua_luc = now()
  where mau_id = p_mau_id returning * into r;
  return r;
end $$;
revoke execute on function public.sp_luu_tuy_chinh(bigint, jsonb) from public, anon;
grant execute on function public.sp_luu_tuy_chinh(bigint, jsonb) to authenticated;

-- Ẩn / hiện cả nhóm hàng
create or replace function public.sp_luu_nhom(p_id bigint, p_an boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  update public.sp_nhom set an = coalesce(p_an, false) where id = p_id;
end $$;
revoke execute on function public.sp_luu_nhom(bigint, boolean) from public, anon;
grant execute on function public.sp_luu_nhom(bigint, boolean) to authenticated;
