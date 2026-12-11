-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- App CATALOG — NHÀ CUNG CẤP (lọc theo NCC ở phần quản lý) + KIỂM THƯ MỤC DRIVE CÔNG KHAI. Yêu cầu của chị (anh Hải chuyển 11/12/2026). Monsieur Claude
-- • Hàng hoá Kiot KHÔNG có trường NCC (dò API 11/12). NCC suy ra từ PHIẾU NHẬP Kiot (purchaseorders: supplierId + từng mã hàng):
--   sp_nhap = 1 dòng / (phiếu, mã hàng) · sp_mau_ncc = sản phẩm (gộp biến thể) × NCC (số phiếu, SL, lần nhập cuối), dựng bằng sp_lam_moi_ncc().
--   Bỏ phiếu đã huỷ (trạng thái 4). Hàng chưa từng nhập qua phiếu (hàng tự làm / tồn đầu kỳ) -> không có NCC.
-- • Quyền: tên NCC + sp_mau_ncc chỉ tài khoản quản lý (sp_sua_duoc). sp_nhap chỉ service_role (có giá nhập).
-- • sp_drive: thư mục Google Drive gắn trong mô tả Kiot — Edge kiểm định kỳ có mở "Bất kỳ ai có đường liên kết" không
--   (11/12: 378 thư mục đều RIÊNG TƯ). Trang chỉ nhúng thư viện ảnh / video khi thư mục công khai.
-- Chạy SAU supabase-schema-sp.sql, -xem.sql, -khach.sql. Chạy lại được.
-- ════════════════════════════════════════════════════════════════════════════════════════════════

create table if not exists public.sp_ncc (
  id bigint primary key, ma text, ten text not null, dang_hd boolean not null default true, cap_nhat timestamptz not null default now());
create table if not exists public.sp_nhap (
  po_id bigint not null, hang_id bigint not null, ncc_id bigint, ngay timestamptz, trang_thai int, sl numeric, gia numeric,
  cap_nhat timestamptz not null default now(), primary key (po_id, hang_id));
create index if not exists sp_nhap_hang on public.sp_nhap (hang_id);
create table if not exists public.sp_mau_ncc (
  mau_id bigint not null, ncc_id bigint not null, so_phieu int not null default 0, sl numeric, nhap_cuoi timestamptz,
  primary key (mau_id, ncc_id));
create index if not exists sp_mau_ncc_ncc on public.sp_mau_ncc (ncc_id);
create table if not exists public.sp_drive (
  id text primary key, cong_khai boolean, kiem_luc timestamptz);

do $$ declare t text; begin
  foreach t in array array['sp_ncc','sp_nhap','sp_mau_ncc','sp_drive'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated, public', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;
grant select on public.sp_ncc, public.sp_mau_ncc to anon;
drop policy if exists sp_ncc_xem on public.sp_ncc;
create policy sp_ncc_xem on public.sp_ncc for select to anon using ((select public.sp_sua_duoc()));
drop policy if exists sp_mau_ncc_xem on public.sp_mau_ncc;
create policy sp_mau_ncc_xem on public.sp_mau_ncc for select to anon using ((select public.sp_sua_duoc()));
grant select on public.sp_drive to anon;            -- chỉ id thư mục (đã nằm sẵn trong mô tả công khai) + cờ công khai
drop policy if exists sp_drive_xem on public.sp_drive;
create policy sp_drive_xem on public.sp_drive for select to anon using (true);

-- dựng lại sp_mau_ncc sau mỗi lượt có phiếu nhập / hàng đổi
create or replace function public.sp_lam_moi_ncc() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  delete from public.sp_mau_ncc where true;
  insert into public.sp_mau_ncc (mau_id, ncc_id, so_phieu, sl, nhap_cuoi)
  select h.mau_id, p.ncc_id, count(distinct p.po_id), sum(p.sl), max(p.ngay)
  from public.sp_nhap p join public.sp_hang h on h.id = p.hang_id
  where p.ncc_id is not null and coalesce(p.trang_thai, 3) <> 4
  group by 1, 2;
  get diagnostics n = row_count;
  return n;
end $$;
-- lượt quét toàn bộ phiếu nhập: bỏ dòng của phiếu không còn trên Kiot (chỉ khi lượt quét đủ)
create or replace function public.sp_xoa_nhap_cu(p_tu timestamptz) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  delete from public.sp_nhap where cap_nhat < p_tu;
  get diagnostics n = row_count;
  return n;
end $$;
-- thư mục Drive cần kiểm (chưa kiểm / quá 3 ngày) — lấy từ mô tả Kiot
create or replace function public.sp_drive_can_kiem(p_so int default 150) returns setof text
language sql stable security definer set search_path = public as $$
  with d as (select distinct (regexp_matches(mo_ta, 'drive\.google\.com/drive/(?:u/\d+/)?folders/([A-Za-z0-9_-]{10,})', 'g'))[1] as id
             from public.sp_hang where not da_xoa and mo_ta ilike '%drive.google.com%')
  select d.id from d left join public.sp_drive s on s.id = d.id
  where s.kiem_luc is null or s.kiem_luc < now() - interval '3 days'
  order by s.kiem_luc nulls first limit greatest(p_so, 1);
$$;
revoke execute on function public.sp_lam_moi_ncc(), public.sp_xoa_nhap_cu(timestamptz), public.sp_drive_can_kiem(int) from public, anon, authenticated;
grant execute on function public.sp_lam_moi_ncc(), public.sp_xoa_nhap_cu(timestamptz), public.sp_drive_can_kiem(int) to service_role;

-- danh sách NCC cho ô lọc (quản lý): số sản phẩm đang KD của từng NCC — so_hien = đang hiện trong catalog (không ẩn, nhóm không ẩn)
drop function if exists public.sp_ds_ncc();
create or replace function public.sp_ds_ncc() returns table (id bigint, ma text, ten text, so_sp int, so_hien int)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.sp_sua_duoc() then raise exception 'Cần tài khoản quản lý'; end if;
  return query
    select n.id, n.ma, n.ten, count(distinct x.mau_id)::int,
           count(distinct x.mau_id) filter (where not coalesce(t.an, false)
             and not exists (select 1 from public.sp_nhom g where g.an and g.id = any (m.nhom_duong)))::int
    from public.sp_ncc n join public.sp_mau_ncc x on x.ncc_id = n.id join public.sp_mau m on m.mau_id = x.mau_id and m.dang_ban
    left join public.sp_tuy_chinh t on t.mau_id = m.mau_id
    group by n.id, n.ma, n.ten order by 5 desc, 4 desc, 3;
end $$;
-- NCC của 1 sản phẩm (trang chi tiết, quản lý)
create or replace function public.sp_ncc_cua(p_mau_id bigint) returns table (id bigint, ma text, ten text, so_phieu int, sl numeric, nhap_cuoi timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.sp_sua_duoc() then raise exception 'Cần tài khoản quản lý'; end if;
  return query
    select x.ncc_id, n.ma, coalesce(n.ten, 'NCC ' || x.ncc_id), x.so_phieu, x.sl, x.nhap_cuoi
    from public.sp_mau_ncc x left join public.sp_ncc n on n.id = x.ncc_id
    where x.mau_id = p_mau_id order by x.nhap_cuoi desc nulls last;
end $$;
revoke execute on function public.sp_ds_ncc(), public.sp_ncc_cua(bigint) from public;
grant execute on function public.sp_ds_ncc(), public.sp_ncc_cua(bigint) to anon, authenticated;

-- view quản lý / nhân viên: thêm ncc_ids (rỗng với người không phải quản lý — RLS sp_mau_ncc) + có thể bán (tồn − khách đặt)
create or replace view public.sp_mau_v with (security_invoker = on) as
select m.mau_id, m.ten, m.ma, m.nhom_id, m.nhom, m.nhom_duong, m.so_bien_the, m.so_anh,
       coalesce(nullif(t.anh_bia, ''), m.anh) as anh,
       m.gia_min, m.gia_max, m.ton_tong, m.dat_tong, m.ton_cn, m.dang_ban, m.tim, m.sua_kiot,
       coalesce(t.an, false) as an, coalesce(t.noi_bat, false) as noi_bat,
       coalesce(t.ghi_chu, '') <> '' as co_ghi_chu,
       exists (select 1 from public.sp_nhom n where n.an and n.id = any (m.nhom_duong)) as nhom_an,
       coalesce(t.cho_duyet, false) as cho_duyet,
       array(select x.ncc_id from public.sp_mau_ncc x where x.mau_id = m.mau_id) as ncc_ids,
       m.ton_tong - m.dat_tong as co_the_ban
from public.sp_mau m left join public.sp_tuy_chinh t on t.mau_id = m.mau_id;
grant select on public.sp_mau_v to anon;
