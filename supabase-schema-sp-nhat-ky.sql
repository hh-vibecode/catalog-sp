-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- App CATALOG — NHẬT KÝ THAO TÁC (LƯU VẾT) + CẢNH BÁO RỦI RO + LƯU LƯỢNG THEO LOẠI NGƯỜI XEM. Anh Hải giao 11/12/2026:
-- "liệt kê lưu lượng khách thường / khách đại lý / nhân sự… và chủ động nhận diện lỗi có thể ảnh hưởng rủi ro (xoá, sửa thông tin…) để lưu vết và báo cáo".
-- Monsieur Claude
-- • sp_nhat_ky: 1 dòng / thao tác. nguon = 'nguoi' (thao tác trong app: ai làm, làm gì, trên cái gì) · 'kiot' (dữ liệu Kiot đổi, bắt ở trigger
--   sp_hang khi đồng bộ — Kiot KHÔNG cho biết ai sửa trên Kiot) · 'he_thong'. muc: thuong / chu_y / nguy (tự gắn theo luật ở dưới).
-- • Ghi ở chính hàm sửa (không tin trang tự khai). Hàm dưới đây THAY định nghĩa trong -khach.sql, -xem.sql, -khach-tk.sql (giữ nguyên logic cũ + ghi vết).
-- • Đăng nhập sai: hàm đăng nhập TRẢ {loi} thay vì báo lỗi (báo lỗi thì CSDL huỷ luôn dòng nhật ký) · sai ≥ 10 lần / 15 phút cùng tên -> tạm khoá 15 phút.
-- • Lưu lượng: thêm 'an' = khách thường CHƯA đăng nhập — chỉ đếm tổng (vào / xem), không gắn người.
-- • Chỉ admin xem (sp_quan_tri). Giữ nhật ký 2 năm, lượt truy cập 1 năm (lịch sp-don-luot).
-- Chạy SAU supabase-schema-sp-thong-ke.sql. Chạy lại được.
-- ════════════════════════════════════════════════════════════════════════════════════════════════

create table if not exists public.sp_nhat_ky (
  id bigserial primary key, luc timestamptz not null default now(),
  nguon text not null default 'nguoi' check (nguon in ('nguoi', 'kiot', 'he_thong')),
  ai_loai text, ai_id bigint, ai_ten text, hanh_dong text not null, doi_tuong text, chi_tiet jsonb,
  muc text not null default 'thuong' check (muc in ('thuong', 'chu_y', 'nguy')));
create index if not exists sp_nhat_ky_luc on public.sp_nhat_ky (luc);
create index if not exists sp_nhat_ky_muc on public.sp_nhat_ky (muc, luc);
create index if not exists sp_nhat_ky_dn on public.sp_nhat_ky (hanh_dong, doi_tuong, luc);
alter table public.sp_nhat_ky enable row level security;
revoke all on public.sp_nhat_ky from anon, authenticated, public;
grant all on public.sp_nhat_ky to service_role;
grant usage, select on sequence public.sp_nhat_ky_id_seq to service_role;

-- ai đang gọi (theo header): ql = tài khoản quản lý · kh = tài khoản khách · nv = mã vào chung · he_thong = SQL / Edge / lịch
create or replace function public.sp_ai() returns table (loai text, id bigint, ten text)
language plpgsql stable security definer set search_path = public as $$
begin
  return query select 'ql'::text, t.id, t.ten from public.sp_tk() t limit 1; if found then return; end if;
  return query select 'kh'::text, c.kh_id, c.ten || ' (' || c.loai_ten || ')' from public.sp_kh_ctx() c limit 1; if found then return; end if;
  if exists (select 1 from public.sp_moc where khoa = 'mk_xem' and public.sp_header('x-sp-mk') <> ''
             and gia_tri = encode(sha256(convert_to(public.sp_header('x-sp-mk'), 'UTF8')), 'hex')) then
    return query select 'nv'::text, null::bigint, 'Nhân viên (mã vào chung)'::text; return; end if;
  return query select 'he_thong'::text, null::bigint, 'Hệ thống'::text;
end $$;
create or replace function public.sp_ghi_nk(p_hanh_dong text, p_doi_tuong text, p_chi_tiet jsonb, p_muc text default 'thuong', p_nguon text default 'nguoi') returns void
language plpgsql volatile security definer set search_path = public as $$
declare a record;
begin
  select * into a from public.sp_ai() limit 1;
  insert into public.sp_nhat_ky (nguon, ai_loai, ai_id, ai_ten, hanh_dong, doi_tuong, chi_tiet, muc)
  values (case when a.loai = 'he_thong' and p_nguon = 'nguoi' then 'he_thong' else p_nguon end, a.loai, a.id, a.ten,
          p_hanh_dong, left(p_doi_tuong, 300), p_chi_tiet, coalesce(p_muc, 'thuong'));
end $$;
revoke execute on function public.sp_ai(), public.sp_ghi_nk(text, text, jsonb, text, text) from public, anon, authenticated;
grant execute on function public.sp_ai(), public.sp_ghi_nk(text, text, jsonb, text, text) to service_role;
-- tên sản phẩm để ghi vết
create or replace function public.sp_ten_sp(p_mau_id bigint) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select ma || ' · ' || ten from public.sp_mau where mau_id = p_mau_id), 'SP ' || p_mau_id);
$$;

-- 1) Sửa hiển thị sản phẩm (ẩn / nổi bật) ─────────────────────────────────────────────────────────
create or replace function public.sp_luu_tuy_chinh(p_mau_id bigint, p jsonb) returns public.sp_tuy_chinh
language plpgsql security definer set search_path = public as $$
declare r public.sp_tuy_chinh; cu public.sp_tuy_chinh;
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  if not exists (select 1 from public.sp_hang where mau_id = p_mau_id) then raise exception 'Không có sản phẩm %', p_mau_id; end if;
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
    if exists (select 1 from public.sp_hang where mau_id = i) then perform public.sp_luu_tuy_chinh(i, p); n := n + 1; end if;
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

create or replace function public.sp_luu_nhom(p_id bigint, p_an boolean) returns void
language plpgsql security definer set search_path = public as $$
declare v_ten text; v_so int;
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  update public.sp_nhom set an = coalesce(p_an, false) where id = p_id returning duong_ten into v_ten;
  select count(*) into v_so from public.sp_mau where dang_ban and p_id = any (nhom_duong);
  perform public.sp_ghi_nk(case when p_an then 'Ẩn nhóm hàng' else 'Hiện nhóm hàng' end, coalesce(v_ten, 'nhóm ' || p_id) || ' (' || v_so || ' sản phẩm)',
    jsonb_build_object('nhom_id', p_id, 'an', p_an, 'so_sp', v_so), case when p_an and v_so >= 100 then 'chu_y' else 'thuong' end);
end $$;

create or replace function public.sp_dat_an_hang_moi(p_bat boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  if p_bat then insert into public.sp_tuy_chinh (mau_id) select mau_id from public.sp_mau on conflict (mau_id) do nothing; end if;
  insert into public.sp_moc (khoa, gia_tri) values ('an_hang_moi', case when p_bat then '1' else '0' end)
  on conflict (khoa) do update set gia_tri = excluded.gia_tri, cap_nhat = now();
  perform public.sp_ghi_nk(case when p_bat then 'Bật tự ẩn hàng mới' else 'TẮT tự ẩn hàng mới' end, 'Cài đặt đồng bộ', jsonb_build_object('bat', p_bat),
    case when p_bat then 'thuong' else 'chu_y' end);   -- tắt -> hàng mới Kiot tự hiện ngay cho khách
end $$;

-- 2) Tài khoản khách / nhóm khách ───────────────────────────────────────────────────────────────
create or replace function public.sp_kh_tk_luu(p jsonb) returns json
language plpgsql volatile security definer set search_path = public as $$
declare v_id bigint := nullif(p ->> 'id', '')::bigint; mk text; dn text; ai text; cu public.sp_kh_tk; moi public.sp_kh_tk;
begin
  if not public.sp_sua_duoc() then raise exception 'Cần tài khoản quản lý'; end if;
  ai := coalesce((select ten from public.sp_tk() limit 1), 'không rõ');
  if p ? 'loai' and not exists (select 1 from public.sp_kh_loai where ma = p ->> 'loai') then raise exception 'Nhóm khách không có'; end if;
  if v_id is null then
    dn := lower(regexp_replace(btrim(coalesce(p ->> 'ten_dn', '')), '\s+', '', 'g'));
    if dn !~ '^[a-z0-9._@-]{3,40}$' then raise exception 'Tên đăng nhập 3–40 ký tự: chữ không dấu, số, . _ - @'; end if;
    if nullif(btrim(p ->> 'ten'), '') is null then raise exception 'Thiếu tên khách'; end if;
    if exists (select 1 from public.sp_kh_tk where ten_dn = dn) then raise exception 'Tên đăng nhập % đã có', dn; end if;
    mk := public.sp_mk_ngau_nhien();
    insert into public.sp_kh_tk (ten_dn, ten, sdt, loai, mat_khau, ghi_chu, tao_boi)
    values (dn, btrim(p ->> 'ten'), nullif(btrim(p ->> 'sdt'), ''), coalesce(p ->> 'loai', 'dai_ly'),
            extensions.crypt(mk, extensions.gen_salt('bf', 10)), nullif(btrim(p ->> 'ghi_chu'), ''), ai)
    returning * into moi;
    perform public.sp_ghi_nk('Tạo tài khoản khách', moi.ten || ' · ' || moi.ten_dn,
      jsonb_build_object('kh_id', moi.id, 'loai', moi.loai, 'sdt', moi.sdt), 'thuong');
    return json_build_object('id', moi.id, 'ten_dn', dn, 'mat_khau', mk);
  end if;
  select * into cu from public.sp_kh_tk where id = v_id;
  if cu.id is null then raise exception 'Không có tài khoản %', v_id; end if;
  update public.sp_kh_tk set
    ten = case when nullif(btrim(p ->> 'ten'), '') is not null then btrim(p ->> 'ten') else ten end,
    sdt = case when p ? 'sdt' then nullif(btrim(p ->> 'sdt'), '') else sdt end,
    loai = coalesce(p ->> 'loai', loai),
    hoat_dong = coalesce((p ->> 'hoat_dong')::boolean, hoat_dong),
    ghi_chu = case when p ? 'ghi_chu' then nullif(btrim(p ->> 'ghi_chu'), '') else ghi_chu end
  where id = v_id returning * into moi;
  if (p ->> 'hoat_dong')::boolean is false then delete from public.sp_kh_phien where kh_id = v_id; end if;   -- khoá -> thoát ngay
  perform public.sp_ghi_nk(
    case when moi.hoat_dong is distinct from cu.hoat_dong then case when moi.hoat_dong then 'Mở khoá tài khoản khách' else 'Khoá tài khoản khách' end
         when moi.loai is distinct from cu.loai then 'Đổi nhóm giá của khách' else 'Sửa tài khoản khách' end,
    moi.ten || ' · ' || moi.ten_dn,
    jsonb_strip_nulls(jsonb_build_object('kh_id', v_id,
      'loai', case when moi.loai is distinct from cu.loai then jsonb_build_array(cu.loai, moi.loai) end,
      'ten', case when moi.ten is distinct from cu.ten then jsonb_build_array(cu.ten, moi.ten) end,
      'sdt', case when moi.sdt is distinct from cu.sdt then jsonb_build_array(cu.sdt, moi.sdt) end,
      'hoat_dong', case when moi.hoat_dong is distinct from cu.hoat_dong then jsonb_build_array(cu.hoat_dong, moi.hoat_dong) end)),
    case when moi.loai is distinct from cu.loai then 'chu_y' else 'thuong' end);   -- đổi nhóm = khách thấy bảng giá khác
  return json_build_object('id', v_id);
end $$;
create or replace function public.sp_kh_tk_dat_mk(p_id bigint) returns json
language plpgsql volatile security definer set search_path = public as $$
declare mk text := public.sp_mk_ngau_nhien(); k public.sp_kh_tk;
begin
  if not public.sp_sua_duoc() then raise exception 'Cần tài khoản quản lý'; end if;
  update public.sp_kh_tk set mat_khau = extensions.crypt(mk, extensions.gen_salt('bf', 10)) where id = p_id returning * into k;
  if k.id is null then raise exception 'Không có tài khoản %', p_id; end if;
  delete from public.sp_kh_phien where kh_id = p_id;
  perform public.sp_ghi_nk('Đặt lại mật khẩu khách', k.ten || ' · ' || k.ten_dn, jsonb_build_object('kh_id', p_id), 'thuong');
  return json_build_object('ten_dn', k.ten_dn, 'mat_khau', mk);
end $$;
create or replace function public.sp_kh_loai_luu(p_ma text, p_bang_gia text, p_le_duoi numeric, p_le_tren numeric) returns void
language plpgsql volatile security definer set search_path = public as $$
declare cu public.sp_kh_loai;
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin sửa nhóm khách'; end if;
  if p_le_duoi < 0 or p_le_duoi > 90 or p_le_tren < 0 or p_le_tren > 300 then raise exception 'Phần trăm không hợp lệ'; end if;
  select * into cu from public.sp_kh_loai where ma = p_ma;
  if cu.ma is null then raise exception 'Không có nhóm %', p_ma; end if;
  update public.sp_kh_loai set bang_gia = nullif(btrim(p_bang_gia), ''), le_duoi = p_le_duoi, le_tren = p_le_tren where ma = p_ma;
  perform public.sp_ghi_nk('Đổi cài đặt nhóm khách', cu.ten,
    jsonb_build_object('bang_gia', jsonb_build_array(cu.bang_gia, nullif(btrim(p_bang_gia), '')), 'le_duoi', jsonb_build_array(cu.le_duoi, p_le_duoi), 'le_tren', jsonb_build_array(cu.le_tren, p_le_tren)),
    case when cu.bang_gia is distinct from nullif(btrim(p_bang_gia), '') then 'nguy' else 'chu_y' end);   -- đổi bảng giá = cả nhóm thấy giá khác
end $$;

-- 3) Đăng nhập / mật khẩu: sai -> trả {loi} (để dòng nhật ký không bị huỷ), sai ≥ 10 lần / 15 phút -> tạm khoá ──────────
create or replace function public.sp_dn_bi_khoa(p_ten text) returns boolean
language sql stable security definer set search_path = public as $$
  select (select count(*) from public.sp_nhat_ky where hanh_dong = 'Đăng nhập sai' and doi_tuong = p_ten and luc > now() - interval '15 minutes') >= 10;
$$;
create or replace function public.sp_dn_sai(p_ten text, p_kieu text) returns json
language plpgsql volatile security definer set search_path = public as $$
declare n int;
begin
  perform pg_sleep(0.8);
  insert into public.sp_nhat_ky (nguon, ai_loai, ai_ten, hanh_dong, doi_tuong, chi_tiet, muc)
  values ('nguoi', 'an', 'Chưa đăng nhập', 'Đăng nhập sai', p_ten, jsonb_build_object('kieu', p_kieu), 'thuong');
  select count(*) into n from public.sp_nhat_ky where hanh_dong = 'Đăng nhập sai' and doi_tuong = p_ten and luc > now() - interval '15 minutes';
  if n = 10 then
    insert into public.sp_nhat_ky (nguon, ai_loai, ai_ten, hanh_dong, doi_tuong, chi_tiet, muc)
    values ('nguoi', 'an', 'Chưa đăng nhập', 'Đăng nhập sai liên tục — tạm khoá 15 phút', p_ten, jsonb_build_object('kieu', p_kieu, 'so_lan', n), 'nguy');
  end if;
  return json_build_object('loi', 'Sai tên đăng nhập hoặc mật khẩu');
end $$;
revoke execute on function public.sp_dn_bi_khoa(text), public.sp_dn_sai(text, text), public.sp_ten_sp(bigint) from public, anon, authenticated;

create or replace function public.sp_dang_nhap(p_ten_dn text, p_mat_khau text) returns json
language plpgsql volatile security definer set search_path = public as $$
declare k public.sp_tai_khoan; the text; dn text := lower(btrim(coalesce(p_ten_dn, '')));
begin
  if public.sp_dn_bi_khoa(dn) then return json_build_object('loi', 'Sai quá 10 lần — thử lại sau 15 phút'); end if;
  select * into k from public.sp_tai_khoan where ten_dn = dn and hoat_dong;
  if k.id is null or k.mat_khau <> extensions.crypt(coalesce(p_mat_khau, ''), k.mat_khau) then return public.sp_dn_sai(dn, 'quản lý'); end if;
  the := encode(extensions.gen_random_bytes(32), 'hex');
  delete from public.sp_phien where het_han < now();
  insert into public.sp_phien (the_bam, tk_id, het_han) values (encode(sha256(convert_to(the, 'UTF8')), 'hex'), k.id, now() + interval '30 days');
  update public.sp_tai_khoan set dang_nhap_luc = now() where id = k.id;
  insert into public.sp_nhat_ky (nguon, ai_loai, ai_id, ai_ten, hanh_dong, doi_tuong, muc) values ('nguoi', 'ql', k.id, k.ten, 'Đăng nhập quản lý', k.ten_dn, 'thuong');
  return json_build_object('the', the, 'ten', k.ten, 'ten_dn', k.ten_dn, 'vai_tro', k.vai_tro, 'het_han', now() + interval '30 days');
end $$;
create or replace function public.sp_kh_dang_nhap(p_ten_dn text, p_mat_khau text) returns json
language plpgsql volatile security definer set search_path = public as $$
declare k public.sp_kh_tk; l public.sp_kh_loai; the text; dn text := lower(regexp_replace(btrim(coalesce(p_ten_dn, '')), '\s+', '', 'g'));
begin
  if public.sp_dn_bi_khoa(dn) then return json_build_object('loi', 'Sai quá 10 lần — thử lại sau 15 phút'); end if;
  select * into k from public.sp_kh_tk where ten_dn = dn and hoat_dong;
  if k.id is null or k.mat_khau <> extensions.crypt(coalesce(p_mat_khau, ''), k.mat_khau) then return public.sp_dn_sai(dn, 'khách'); end if;
  select * into l from public.sp_kh_loai where ma = k.loai;
  the := encode(extensions.gen_random_bytes(32), 'hex');
  delete from public.sp_kh_phien where het_han < now();
  insert into public.sp_kh_phien (the_bam, kh_id, het_han) values (encode(sha256(convert_to(the, 'UTF8')), 'hex'), k.id, now() + interval '90 days');
  update public.sp_kh_tk set dang_nhap_luc = now(), so_lan_dn = so_lan_dn + 1 where id = k.id;
  return json_build_object('the', the, 'ten', k.ten, 'ten_dn', k.ten_dn, 'loai', l.ma, 'loai_ten', l.ten);
end $$;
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
  perform public.sp_ghi_nk('Đổi mật khẩu quản lý', k.ten_dn, null, 'chu_y');
end $$;
create or replace function public.sp_kh_doi_mat_khau(p_cu text, p_moi text) returns void
language plpgsql volatile security definer set search_path = public as $$
declare k public.sp_kh_tk;
begin
  select a.* into k from public.sp_kh_tk a join public.sp_kh_ctx() c on c.kh_id = a.id;
  if k.id is null then raise exception 'Hết phiên đăng nhập'; end if;
  if k.mat_khau <> extensions.crypt(coalesce(p_cu, ''), k.mat_khau) then perform pg_sleep(0.8); raise exception 'Mật khẩu cũ không đúng'; end if;
  if length(coalesce(p_moi, '')) < 6 then raise exception 'Mật khẩu mới ít nhất 6 ký tự'; end if;
  update public.sp_kh_tk set mat_khau = extensions.crypt(p_moi, extensions.gen_salt('bf', 10)) where id = k.id;
  delete from public.sp_kh_phien where kh_id = k.id and the_bam <> encode(sha256(convert_to(public.sp_header('x-sp-kh'), 'UTF8')), 'hex');
  perform public.sp_ghi_nk('Khách đổi mật khẩu', k.ten || ' · ' || k.ten_dn, null, 'thuong');
end $$;

-- 4) Dữ liệu Kiot đổi (bắt khi đồng bộ ghi sp_hang) — giá, bảng giá ĐL, tên, ảnh bị bớt, ngừng / mở bán, mã bị xoá ────────────
create or replace function public.sp_hang_theo_doi() returns trigger
language plpgsql security definer set search_path = public as $$
declare ct jsonb := '{}'; muc text := 'thuong'; hd text := 'Kiot sửa mã hàng'; na int; nb int;
begin
  if new.da_xoa and not old.da_xoa then hd := 'Kiot xoá mã hàng'; muc := 'chu_y'; ct := jsonb_build_object('xoa', true);
  else
    if new.gia is distinct from old.gia then
      ct := ct || jsonb_build_object('gia', jsonb_build_array(old.gia, new.gia));
      if coalesce(old.gia, 0) > 0 and (coalesce(new.gia, 0) = 0 or abs(new.gia - old.gia) / old.gia >= 0.3) then muc := 'chu_y'; end if;
    end if;
    if new.gia_dl is distinct from old.gia_dl then
      ct := ct || jsonb_build_object('gia_dl', jsonb_build_array(old.gia_dl, new.gia_dl));
      if exists (select 1 from jsonb_object_keys(coalesce(old.gia_dl, '{}')) k where not coalesce(new.gia_dl, '{}') ? k) then muc := 'chu_y'; end if;   -- mất giá ĐL
    end if;
    if new.ten is distinct from old.ten then ct := ct || jsonb_build_object('ten', jsonb_build_array(old.ten, new.ten)); end if;
    na := jsonb_array_length(coalesce(old.anh, '[]')); nb := jsonb_array_length(coalesce(new.anh, '[]'));
    if nb < na then ct := ct || jsonb_build_object('so_anh', jsonb_build_array(na, nb)); if nb = 0 then muc := 'chu_y'; end if; end if;
    if new.dang_ban is distinct from old.dang_ban then ct := ct || jsonb_build_object('dang_ban', jsonb_build_array(old.dang_ban, new.dang_ban)); end if;
    if new.mo_ta is distinct from old.mo_ta then ct := ct || jsonb_build_object('mo_ta', 'đổi'); end if;
  end if;
  if ct <> '{}' then
    insert into public.sp_nhat_ky (nguon, ai_loai, ai_ten, hanh_dong, doi_tuong, chi_tiet, muc)
    values ('kiot', 'kiot', 'Kiot', hd, new.ma || ' · ' || coalesce(new.ten_day, new.ten), ct || jsonb_build_object('id', new.id, 'mau_id', new.mau_id), muc);
  end if;
  return null;
end $$;
drop trigger if exists sp_hang_theo_doi on public.sp_hang;
create trigger sp_hang_theo_doi after update on public.sp_hang for each row
  when (old.gia is distinct from new.gia or old.gia_dl is distinct from new.gia_dl or old.ten is distinct from new.ten or old.anh is distinct from new.anh
        or old.dang_ban is distinct from new.dang_ban or old.mo_ta is distinct from new.mo_ta or (new.da_xoa and not old.da_xoa))
  execute function public.sp_hang_theo_doi();

-- 5) Lưu lượng: thêm khách thường chưa đăng nhập ('an') — chỉ đếm vào / xem ──────────────────────────
alter table public.sp_luot drop constraint if exists sp_luot_ai_loai_check;
alter table public.sp_luot add constraint sp_luot_ai_loai_check check (ai_loai in ('kh', 'ql', 'nv', 'an'));
create or replace function public.sp_ghi_luot(p jsonb) returns int
language plpgsql volatile security definer set search_path = public as $$
declare v_loai text; v_id bigint; n int;
begin
  if jsonb_typeof(p) is distinct from 'array' or jsonb_array_length(p) = 0 then return 0; end if;
  select a.loai, a.id into v_loai, v_id from public.sp_ai() a limit 1;
  if v_loai = 'he_thong' then v_loai := 'an'; v_id := null; end if;   -- không header = khách thường chưa đăng nhập
  insert into public.sp_luot (loai, ai_loai, ai_id, mau_id, q, so, may)
  select e ->> 'loai', v_loai, v_id,
         case when (e ->> 'mau_id') ~ '^\d{1,18}$' then (e ->> 'mau_id')::bigint end,
         case when v_loai = 'an' then null else left(nullif(btrim(e ->> 'q'), ''), 160) end,
         case when (e ->> 'so') ~ '^\d{1,9}$' then (e ->> 'so')::int end,
         left(e ->> 'may', 24)
  from (select value as e from jsonb_array_elements(p) limit 30) x
  where case when v_loai = 'an' then e ->> 'loai' in ('vao', 'xem')
             else e ->> 'loai' in ('vao', 'xem', 'tim', 'loi', 'chep_link', 'chia_se', 'tai_anh', 'chep_anh', 'chep_tt') end;
  get diagnostics n = row_count;
  return n;
end $$;

-- 6) Báo cáo (chỉ admin) ─────────────────────────────────────────────────────────────────────────
-- Lưu lượng: theo LOẠI người xem + theo TÀI KHOẢN + sản phẩm xem nhiều + tìm không ra
create or replace function public.sp_thong_ke(p_ngay int default 7) returns json
language plpgsql stable security definer set search_path = public as $$
declare tu timestamptz := public.sp_tu_ngay(p_ngay); kq json;
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin xem thống kê'; end if;
  with l as (select a.*, k.loai as kh_loai from public.sp_luot a left join public.sp_kh_tk k on a.ai_loai = 'kh' and k.id = a.ai_id where a.luc >= tu),
  theo_loai as (
    select case l.ai_loai when 'an' then 'an' when 'kh' then 'kh_' || coalesce(l.kh_loai, '?') else l.ai_loai end as ma,
      count(*) filter (where loai = 'vao') as so_vao, count(*) filter (where loai = 'xem') as so_xem,
      count(distinct may) as so_may, count(distinct ai_id) as so_tk,
      count(*) filter (where loai in ('chep_link', 'chia_se', 'tai_anh', 'chep_anh', 'chep_tt')) as so_gui
    from l group by 1),
  tk as (
    select a.ai_loai, a.ai_id, coalesce(k.ten, t.ten, 'Nhân viên (mã vào chung)') as ten, coalesce(k.ten_dn, t.ten_dn) as ten_dn,
      case a.ai_loai when 'kh' then coalesce(lo.ten, 'Khách') when 'ql' then case t.vai_tro when 'admin' then 'Admin' else 'Quản lý' end else 'Nhân sự' end as nhom,
      count(*) filter (where a.loai = 'vao') as so_vao, count(*) filter (where a.loai = 'xem') as so_xem,
      count(distinct a.mau_id) filter (where a.loai = 'xem') as so_sp, count(*) filter (where a.loai = 'tim') as so_tim,
      count(*) filter (where a.loai in ('chep_link', 'chia_se', 'tai_anh', 'chep_anh', 'chep_tt')) as so_gui,
      count(distinct a.may) as so_may, max(a.luc) as lan_cuoi
    from l a
    left join public.sp_kh_tk k on a.ai_loai = 'kh' and k.id = a.ai_id left join public.sp_kh_loai lo on lo.ma = k.loai
    left join public.sp_tai_khoan t on a.ai_loai = 'ql' and t.id = a.ai_id
    where a.ai_loai <> 'an'
    group by a.ai_loai, a.ai_id, k.ten, t.ten, k.ten_dn, t.ten_dn, lo.ten, t.vai_tro
    union all
    select 'kh', k.id, k.ten, k.ten_dn, lo.ten, 0, 0, 0, 0, 0, 0, null
    from public.sp_kh_tk k join public.sp_kh_loai lo on lo.ma = k.loai
    where k.hoat_dong and not exists (select 1 from l where l.ai_loai = 'kh' and l.ai_id = k.id))
  select json_build_object(
    'tu', tu,
    'loai', (select coalesce(json_agg(x), '[]') from (
        select v.ma, v.ten, coalesce(t.so_vao, 0) so_vao, coalesce(t.so_xem, 0) so_xem, coalesce(t.so_may, 0) so_may, coalesce(t.so_tk, 0) so_tk,
               coalesce(t.so_gui, 0) so_gui, v.thu_tu
        from (select 'an' ma, 'Khách thường (chưa đăng nhập)' ten, 0 thu_tu
              union all select 'kh_' || ma, 'Khách ' || lower(ten), 1 + thu_tu from public.sp_kh_loai
              union all select 'nv', 'Nhân sự (mã vào chung)', 90 union all select 'ql', 'Quản lý / admin', 91) v
        left join theo_loai t on t.ma = v.ma order by v.thu_tu) x),
    'tk', (select coalesce(json_agg(tk order by (tk.ai_loai = 'kh') desc, tk.so_vao + tk.so_xem desc, tk.ten), '[]') from tk),
    'so_tk_kh', (select count(*) from public.sp_kh_tk where hoat_dong),
    'top_sp', (select coalesce(json_agg(x order by x.so_xem desc), '[]') from (
        select l.mau_id, m.ten, m.ma, count(*) as so_xem, count(*) filter (where l.ai_loai = 'an') as so_an,
               count(*) filter (where l.ai_loai = 'kh') as so_kh, count(*) filter (where l.ai_loai in ('nv', 'ql')) as so_nb
        from l left join public.sp_mau m on m.mau_id = l.mau_id
        where l.loai = 'xem' and l.mau_id is not null group by l.mau_id, m.ten, m.ma order by count(*) desc limit 20) x),
    'tim_rong', (select coalesce(json_agg(x order by x.so desc), '[]') from (
        select lower(q) as q, count(*) as so, max(luc) as cuoi, count(*) filter (where ai_loai = 'kh') as so_kh
        from l where loai = 'tim' and so = 0 and q is not null group by lower(q) order by count(*) desc limit 20) x)
  ) into kq;
  return kq;
end $$;

-- Nhật ký & cảnh báo: cảnh báo (luật tự động + dòng nhật ký mức chú ý / nguy) · thao tác người dùng · thay đổi từ Kiot · lỗi trang
create or replace function public.sp_nhat_ky_xem(p_ngay int default 7) returns json
language plpgsql stable security definer set search_path = public as $$
declare tu timestamptz := public.sp_tu_ngay(p_ngay); kq json;
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin xem nhật ký'; end if;
  with nk as (select * from public.sp_nhat_ky where luc >= tu),
  -- luật tự động trên lượt truy cập
  luat as (
    select 'chu_y' as muc, max(l.luc) as luc, 'Tài khoản khách dùng trên nhiều máy' as hanh_dong,
           k.ten || ' · ' || k.ten_dn as doi_tuong, jsonb_build_object('so_may', count(distinct l.may), 'goi_y', 'Có thể đang cho người khác mượn tài khoản (lộ giá)') as chi_tiet
    from public.sp_luot l join public.sp_kh_tk k on k.id = l.ai_id
    where l.ai_loai = 'kh' and l.luc >= tu group by k.id, k.ten, k.ten_dn having count(distinct l.may) >= 4
    union all
    select 'chu_y', max(l.luc), 'Khách xem rất nhiều sản phẩm trong 1 ngày', k.ten || ' · ' || k.ten_dn,
           jsonb_build_object('so_sp', count(distinct l.mau_id), 'ngay', to_char(l.luc at time zone 'Asia/Ho_Chi_Minh', 'DD/MM'), 'goi_y', 'Có thể đang chép cả bảng giá')
    from public.sp_luot l join public.sp_kh_tk k on k.id = l.ai_id
    where l.ai_loai = 'kh' and l.loai = 'xem' and l.luc >= tu
    group by k.id, k.ten, k.ten_dn, to_char(l.luc at time zone 'Asia/Ho_Chi_Minh', 'DD/MM') having count(distinct l.mau_id) >= 150
    union all
    select 'chu_y', max(luc), 'Lỗi trang lặp lại', left(q, 160), jsonb_build_object('so_lan', count(*), 'so_may', count(distinct may))
    from public.sp_luot where loai = 'loi' and luc >= tu group by q having count(*) >= 3)
  select json_build_object(
    'tu', tu,
    'canh_bao', (select coalesce(json_agg(x order by (x.muc = 'nguy') desc, x.luc desc), '[]') from (
        select muc, luc, hanh_dong, doi_tuong, ai_ten, chi_tiet, nguon from nk where muc in ('chu_y', 'nguy')
        union all select muc, luc, hanh_dong, doi_tuong, 'Tự phát hiện', chi_tiet, 'luat' from luat
        order by 2 desc limit 150) x),
    'thao_tac', (select coalesce(json_agg(x order by x.luc desc), '[]') from (
        select luc, ai_ten, ai_loai, hanh_dong, doi_tuong, chi_tiet, muc from nk where nguon in ('nguoi', 'he_thong') order by luc desc limit 300) x),
    'kiot', (select coalesce(json_agg(x order by x.luc desc), '[]') from (
        select luc, hanh_dong, doi_tuong, chi_tiet, muc from nk where nguon = 'kiot' order by luc desc limit 300) x),
    'so_kiot', (select count(*) from nk where nguon = 'kiot'),
    'loi_trang', (select coalesce(json_agg(x order by x.cuoi desc), '[]') from (
        select q, count(*) as so, max(luc) as cuoi, count(distinct may) as so_may from public.sp_luot
        where loai = 'loi' and luc >= tu group by q order by max(luc) desc limit 50) x)
  ) into kq;
  return kq;
end $$;
revoke execute on function public.sp_nhat_ky_xem(int) from public;
grant execute on function public.sp_nhat_ky_xem(int) to anon, authenticated;

-- dọn: lượt truy cập 1 năm, nhật ký 2 năm (2h20 VN)
select cron.unschedule('sp-don-luot') where exists (select 1 from cron.job where jobname = 'sp-don-luot');
select cron.schedule('sp-don-luot', '20 19 * * *',
  $c$delete from public.sp_luot where luc < now() - interval '365 days'; delete from public.sp_nhat_ky where luc < now() - interval '730 days'$c$);
