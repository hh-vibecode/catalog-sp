-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- App CATALOG — MÃ VÀO CHUNG + TÀI KHOẢN RIÊNG. Anh Hải chốt 10/12/2026 (không dùng chung tài khoản app MKT nữa). Monsieur Claude
-- • Nhân sự bình thường: chỉ nhập MÃ VÀO chung là XEM được. Trang gửi mã ở header `x-sp-mk` kèm khoá anon;
--   CSDL so băm sha256 với sp_moc 'mk_xem' (sp_moc chỉ service_role đọc). Sai mã -> chính sách trả 0 dòng.
--   Mã KHÔNG ghi ở repo (repo public). Đổi mã vào:
--     insert into sp_moc (khoa, gia_tri) values ('mk_xem', encode(sha256(convert_to('<mã mới>', 'UTF8')), 'hex'))
--     on conflict (khoa) do update set gia_tri = excluded.gia_tri, cap_nhat = now();
-- • Sửa / quản lý: tài khoản RIÊNG của Catalog (bảng sp_tai_khoan, mật khẩu bcrypt). Đăng nhập qua sp_dang_nhap() -> thẻ phiên
--   ngẫu nhiên 30 ngày, trang gửi ở header `x-sp-the`; CSDL chỉ lưu băm sha256 của thẻ (sp_phien). KHÔNG tạo user Supabase Auth
--   (project dùng chung: user Auth = role authenticated, đọc được bảng app khác).
--   vai_tro: 'admin' (sửa + giá vốn + quét toàn bộ) · 'sua' (sửa catalog).
-- Chạy SAU supabase-schema-sp.sql (file đó revoke anon -> chạy lại file đó thì phải chạy lại file này). Chạy lại được.
-- ════════════════════════════════════════════════════════════════════════════════════════════════

create table if not exists public.sp_tai_khoan (
  id bigserial primary key, ten_dn text not null unique, ten text not null, mat_khau text not null,   -- mat_khau = bcrypt
  vai_tro text not null default 'sua' check (vai_tro in ('admin', 'sua')), hoat_dong boolean not null default true,
  tao_luc timestamptz not null default now(), dang_nhap_luc timestamptz);
create table if not exists public.sp_phien (
  the_bam text primary key, tk_id bigint not null references public.sp_tai_khoan (id) on delete cascade,
  het_han timestamptz not null, tao_luc timestamptz not null default now());
do $$ declare t text; begin
  foreach t in array array['sp_tai_khoan','sp_phien'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated, public', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;
grant usage, select on sequence public.sp_tai_khoan_id_seq to service_role;

-- header của lệnh PostgREST đang chạy
create or replace function public.sp_header(p text) returns text
language sql stable set search_path = public as $$
  select coalesce(nullif(current_setting('request.headers', true), '')::json ->> p, '');
$$;

-- tài khoản đang đăng nhập (theo header x-sp-the), null nếu không có / hết hạn / bị khoá
create or replace function public.sp_tk() returns table (id bigint, ten_dn text, ten text, vai_tro text)
language sql stable security definer set search_path = public as $$
  select k.id, k.ten_dn, k.ten, k.vai_tro from public.sp_phien p join public.sp_tai_khoan k on k.id = p.tk_id
  where public.sp_header('x-sp-the') <> '' and p.the_bam = encode(sha256(convert_to(public.sp_header('x-sp-the'), 'UTF8')), 'hex')
    and p.het_han > now() and k.hoat_dong;
$$;

create or replace function public.sp_duoc_xem() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(auth.role(), '') in ('authenticated', 'service_role')
      or exists (select 1 from public.sp_moc where khoa = 'mk_xem' and public.sp_header('x-sp-mk') <> ''
                 and gia_tri = encode(sha256(convert_to(public.sp_header('x-sp-mk'), 'UTF8')), 'hex'))
      or exists (select 1 from public.sp_tk());
$$;
create or replace function public.sp_sua_duoc() returns boolean
language sql stable security definer set search_path = public as $$
  select public.la_quan_tri() or exists (select 1 from public.sp_tk() where vai_tro in ('admin', 'sua'));
$$;
create or replace function public.sp_quan_tri() returns boolean
language sql stable security definer set search_path = public as $$
  select public.la_quan_tri() or exists (select 1 from public.sp_tk() where vai_tro = 'admin');
$$;
revoke execute on function public.sp_header(text), public.sp_tk(), public.sp_duoc_xem(), public.sp_sua_duoc(), public.sp_quan_tri() from public;
grant execute on function public.sp_header(text), public.sp_tk(), public.sp_duoc_xem(), public.sp_sua_duoc(), public.sp_quan_tri() to anon, authenticated, service_role;

-- đọc: người có mã vào hoặc tài khoản Catalog (role anon) — TRỪ sp_moc; giá vốn chỉ admin
do $$ declare t text; begin
  foreach t in array array['sp_chi_nhanh','sp_nhom','sp_hang','sp_mau','sp_tuy_chinh','sp_dong_bo'] loop
    execute format('grant select on public.%I to anon', t);
    execute format('drop policy if exists %I on public.%I', t || '_xem', t);
    execute format('create policy %I on public.%I for select to anon using ((select public.sp_duoc_xem()))', t || '_xem', t);
  end loop;
end $$;
grant select on public.sp_gia_von to anon;
drop policy if exists sp_gia_von_xem on public.sp_gia_von;
create policy sp_gia_von_xem on public.sp_gia_von for select to anon using ((select public.sp_quan_tri()));
grant select on public.sp_mau_v to anon;           -- view security_invoker: chính sách bảng gốc vẫn áp
grant execute on function public.sp_dem_nhom(boolean) to anon;
grant execute on function public.sp_luu_tuy_chinh(bigint, jsonb), public.sp_luu_nhom(bigint, boolean) to anon;

-- ghi "ai sửa": tên tài khoản Catalog (hoặc tên trong thẻ Supabase nếu gọi kiểu cũ)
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
    sua_boi = coalesce((select ten from public.sp_tk() limit 1), auth.jwt() -> 'app_metadata' ->> 'name', 'không rõ'),
    sua_luc = now()
  where mau_id = p_mau_id returning * into r;
  return r;
end $$;

-- Đăng nhập: đúng -> {the, ten, ten_dn, vai_tro, het_han}; sai -> lỗi (chậm 0,8 giây chống dò mật khẩu)
create or replace function public.sp_dang_nhap(p_ten_dn text, p_mat_khau text) returns json
language plpgsql volatile security definer set search_path = public as $$
declare k public.sp_tai_khoan; the text;
begin
  select * into k from public.sp_tai_khoan where ten_dn = lower(btrim(p_ten_dn)) and hoat_dong;
  if k.id is null or k.mat_khau <> extensions.crypt(coalesce(p_mat_khau, ''), k.mat_khau) then
    perform pg_sleep(0.8); raise exception 'Sai tên đăng nhập hoặc mật khẩu';
  end if;
  the := encode(extensions.gen_random_bytes(32), 'hex');
  delete from public.sp_phien where het_han < now();
  insert into public.sp_phien (the_bam, tk_id, het_han) values (encode(sha256(convert_to(the, 'UTF8')), 'hex'), k.id, now() + interval '30 days');
  update public.sp_tai_khoan set dang_nhap_luc = now() where id = k.id;
  return json_build_object('the', the, 'ten', k.ten, 'ten_dn', k.ten_dn, 'vai_tro', k.vai_tro, 'het_han', now() + interval '30 days');
end $$;
create or replace function public.sp_dang_xuat() returns void
language sql volatile security definer set search_path = public as $$
  delete from public.sp_phien where the_bam = encode(sha256(convert_to(public.sp_header('x-sp-the'), 'UTF8')), 'hex');
$$;
create or replace function public.sp_toi() returns json
language sql stable security definer set search_path = public as $$
  select row_to_json(t) from public.sp_tk() t limit 1;
$$;
create or replace function public.sp_doi_mat_khau(p_cu text, p_moi text) returns void
language plpgsql volatile security definer set search_path = public as $$
declare k public.sp_tai_khoan;
begin
  select a.* into k from public.sp_tai_khoan a join public.sp_tk() t on t.id = a.id;
  if k.id is null then raise exception 'Hết phiên đăng nhập'; end if;
  if k.mat_khau <> extensions.crypt(coalesce(p_cu, ''), k.mat_khau) then perform pg_sleep(0.8); raise exception 'Mật khẩu cũ không đúng'; end if;
  if length(coalesce(p_moi, '')) < 6 then raise exception 'Mật khẩu mới ít nhất 6 ký tự'; end if;
  update public.sp_tai_khoan set mat_khau = extensions.crypt(p_moi, extensions.gen_salt('bf', 10)) where id = k.id;
  delete from public.sp_phien where tk_id = k.id and the_bam <> encode(sha256(convert_to(public.sp_header('x-sp-the'), 'UTF8')), 'hex');
end $$;
revoke execute on function public.sp_dang_nhap(text, text), public.sp_dang_xuat(), public.sp_toi(), public.sp_doi_mat_khau(text, text) from public;
grant execute on function public.sp_dang_nhap(text, text), public.sp_dang_xuat(), public.sp_toi(), public.sp_doi_mat_khau(text, text) to anon, authenticated;

-- Tạo / đặt lại tài khoản (chỉ chạy bằng SQL, service_role):
--   insert into sp_tai_khoan (ten_dn, ten, mat_khau, vai_tro) values ('ten.dn', 'Tên', extensions.crypt('<mật khẩu>', extensions.gen_salt('bf', 10)), 'sua')
--   on conflict (ten_dn) do update set mat_khau = excluded.mat_khau, vai_tro = excluded.vai_tro, hoat_dong = true;
