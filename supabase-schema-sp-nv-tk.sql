-- Catalog sp_* — 18/12/2026 (anh Hải: "nick tạo cho nhân viên riêng"; báo giá của tài khoản riêng lưu online). Monsieur Claude. Chạy lại được.
-- Thêm vai 'nv' (NHÂN VIÊN có tài khoản riêng) vào sp_tai_khoan: xem như người có mã vào chung (đủ tồn, giá lẻ + sỉ, kiểm tồn, báo giá),
-- KHÔNG sửa được gì: sp_sua_duoc() chỉ nhận admin / sua, sp_quan_tri() chỉ admin, Edge sp-dong-bo coi vai 'nv' như mã vào (chỉ 'ids').
-- Admin tạo / khoá / đặt lại mật khẩu ở Quản lý → Tài khoản (3 hàm dưới, chỉ admin, chỉ đụng tài khoản vai 'nv').

alter table public.sp_tai_khoan drop constraint if exists sp_tai_khoan_vai_tro_check;
alter table public.sp_tai_khoan add constraint sp_tai_khoan_vai_tro_check check (vai_tro in ('admin', 'sua', 'nv'));

create or replace function public.sp_nv_tk_ds() returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'ten', k.ten, 'ten_dn', k.ten_dn, 'hoat_dong', k.hoat_dong,
            'tao_luc', k.tao_luc, 'dang_nhap_luc', k.dang_nhap_luc, 'so_bao_gia', (select count(*) from public.sp_bao_gia b where b.tk_id = k.id))
          order by k.hoat_dong desc, k.ten), '[]'::jsonb)
          from public.sp_tai_khoan k where k.vai_tro = 'nv');
end $$;

-- p = {ten, ten_dn} -> tạo mới (mật khẩu ngẫu nhiên, trả 1 lần) · {id, ten?, hoat_dong?} -> sửa tên / khoá / mở
create or replace function public.sp_nv_tk_luu(p jsonb) returns json
language plpgsql security definer set search_path to 'public' as $$
declare k public.sp_tai_khoan; mk text; dn text := lower(btrim(coalesce(p ->> 'ten_dn', ''))); v_ten text := btrim(coalesce(p ->> 'ten', ''));
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin'; end if;
  if (p ->> 'id') is null then
    if v_ten = '' then raise exception 'Thiếu tên nhân viên'; end if;
    if dn !~ '^[a-z0-9._-]{3,30}$' then raise exception 'Tên đăng nhập 3–30 ký tự: chữ không dấu, số, . _ -'; end if;
    if exists (select 1 from public.sp_tai_khoan where ten_dn = dn) then raise exception 'Tên đăng nhập % đã có', dn; end if;
    mk := public.sp_mk_ngau_nhien();
    insert into public.sp_tai_khoan (ten_dn, ten, mat_khau, vai_tro) values (dn, left(v_ten, 60), extensions.crypt(mk, extensions.gen_salt('bf', 10)), 'nv') returning * into k;
    perform public.sp_ghi_nk('Tạo tài khoản nhân viên', k.ten || ' · ' || k.ten_dn, jsonb_build_object('tk_id', k.id), 'thuong');
    return json_build_object('id', k.id, 'ten_dn', k.ten_dn, 'mat_khau', mk);
  end if;
  update public.sp_tai_khoan set ten = case when v_ten <> '' then left(v_ten, 60) else ten end,
         hoat_dong = coalesce((p ->> 'hoat_dong')::boolean, hoat_dong)
   where id = (p ->> 'id')::bigint and vai_tro = 'nv' returning * into k;
  if k.id is null then raise exception 'Không có tài khoản nhân viên %', p ->> 'id'; end if;
  if not k.hoat_dong then delete from public.sp_phien where tk_id = k.id; end if;   -- khoá: đăng xuất mọi máy
  perform public.sp_ghi_nk(case when (p ->> 'hoat_dong') = 'false' then 'Khoá tài khoản nhân viên' when (p ->> 'hoat_dong') = 'true' then 'Mở khoá tài khoản nhân viên' else 'Sửa tài khoản nhân viên' end,
                           k.ten || ' · ' || k.ten_dn, jsonb_build_object('tk_id', k.id), 'thuong');
  return json_build_object('id', k.id, 'ten_dn', k.ten_dn);
end $$;

create or replace function public.sp_nv_tk_dat_mk(p_id bigint) returns json
language plpgsql security definer set search_path to 'public' as $$
declare mk text := public.sp_mk_ngau_nhien(); k public.sp_tai_khoan;
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin'; end if;
  update public.sp_tai_khoan set mat_khau = extensions.crypt(mk, extensions.gen_salt('bf', 10)) where id = p_id and vai_tro = 'nv' returning * into k;
  if k.id is null then raise exception 'Không có tài khoản nhân viên %', p_id; end if;
  delete from public.sp_phien where tk_id = p_id;   -- mật khẩu mới: máy đang đăng nhập phải vào lại
  perform public.sp_ghi_nk('Đặt lại mật khẩu nhân viên', k.ten || ' · ' || k.ten_dn, jsonb_build_object('tk_id', p_id), 'thuong');
  return json_build_object('ten_dn', k.ten_dn, 'mat_khau', mk);
end $$;

revoke all on function public.sp_nv_tk_ds(), public.sp_nv_tk_luu(jsonb), public.sp_nv_tk_dat_mk(bigint) from public;
grant execute on function public.sp_nv_tk_ds(), public.sp_nv_tk_luu(jsonb), public.sp_nv_tk_dat_mk(bigint) to anon, authenticated, service_role;

-- nhật ký đăng nhập + thống kê gọi đúng tên "nhân viên" (sửa tại chỗ hàm đang chạy, chạy lại không sửa 2 lần)
do $$ declare d text; begin
  d := pg_get_functiondef('public.sp_dang_nhap(text, text)'::regprocedure);
  if position('Đăng nhập nhân viên' in d) = 0 then
    d := replace(d, '''Đăng nhập quản lý'', k.ten_dn', 'case when k.vai_tro = ''nv'' then ''Đăng nhập nhân viên'' else ''Đăng nhập quản lý'' end, k.ten_dn');
    if position('Đăng nhập nhân viên' in d) = 0 then raise exception 'sp_dang_nhap: không tìm thấy chỗ sửa'; end if;
    execute d;
  end if;
  d := pg_get_functiondef('public.sp_thong_ke'::regproc);
  if position('when ''nv'' then ''Nhân viên''' in d) = 0 then
    d := replace(d, 'case t.vai_tro when ''admin'' then ''Admin'' else ''Quản lý'' end', 'case t.vai_tro when ''admin'' then ''Admin'' when ''nv'' then ''Nhân viên'' else ''Quản lý'' end');
    d := replace(d, 'select ''ql'', ''Quản lý / admin'', 91', 'select ''ql'', ''Tài khoản riêng (quản lý / nhân viên)'', 91');
    if position('when ''nv'' then ''Nhân viên''' in d) = 0 then raise exception 'sp_thong_ke: không tìm thấy chỗ sửa'; end if;
    execute d;
  end if;
end $$;
