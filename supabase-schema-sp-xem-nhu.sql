-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Catalog sp_* — 16/12/2026 (anh Hải): (1) ADMIN KÉO THẢ SẮP XẾP NHÓM HÀNG  (2) ADMIN "XEM NHƯ" khách / đại lý / nhân viên …
-- Monsieur Claude. Chạy SAU các file supabase-schema-sp*.sql khác. Chạy lại nhiều lần được.
--
-- (2) "Xem như" phải CHUẨN → không giả ở giao diện mà xin CSDL 1 THẺ PHIÊN THẬT đúng vai đó, trang gửi thẻ này thay thẻ admin:
--   · nhân viên (mã vào) / quản lý vai trò sửa  → sp_phien.vai_xem = 'nv' | 'sua'  (sp_tk() trả vai_tro = vai_xem → mọi quyền tự hạ)
--   · khách nhóm X (đại lý, ĐL chiến lược, CTV…) → sp_kh_phien.loai_xem = X, kh_id rỗng (sp_kh_ctx() trả đúng bảng giá / khoảng giá lẻ nhóm X)
--   · khách chưa đăng nhập → trang bỏ hết header, không cần thẻ.
--   Thẻ xem như chỉ admin xin được (gọi bằng thẻ admin THẬT), sống 12 tiếng, mỗi admin chỉ giữ 1 thẻ (xin cái mới là xoá cái cũ).
--   Lượt xem lúc đang "xem như" KHÔNG ghi vào Lưu lượng (sp_ghi_luot bỏ qua).
-- ════════════════════════════════════════════════════════════════════════════════════════════════

-- ── (1) SẮP XẾP NHÓM HÀNG ──
-- sp_nhom.thu_tu có sẵn (Edge đồng bộ không gửi cột này → giữ nguyên). 0 = chưa xếp (nhóm mới từ Kiot) → trang đặt CUỐI, theo số sp.
create or replace function public.sp_nhom_xep(p_ids bigint[])
returns void language plpgsql security definer set search_path = public as $$
declare v_cha bigint; v_so int;
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin được sắp xếp nhóm hàng'; end if;
  if coalesce(array_length(p_ids, 1), 0) = 0 then return; end if;
  if (select count(distinct coalesce(cha_id, 0)) from public.sp_nhom where id = any (p_ids)) > 1 then
    raise exception 'Chỉ xếp các nhóm cùng cấp'; end if;
  select cha_id into v_cha from public.sp_nhom where id = p_ids[1];
  update public.sp_nhom n set thu_tu = x.i from unnest(p_ids) with ordinality x(id, i) where n.id = x.id;
  get diagnostics v_so = row_count;
  perform public.sp_ghi_nk('Sắp xếp nhóm hàng',
    coalesce((select ten from public.sp_nhom where id = v_cha), 'Nhóm chính') || ' (' || v_so || ' nhóm)',
    jsonb_build_object('cha_id', v_cha, 'ids', p_ids), 'thuong', 'nguoi');
end $$;
revoke all on function public.sp_nhom_xep(bigint[]) from public;
grant execute on function public.sp_nhom_xep(bigint[]) to anon, authenticated;

-- khách cũng thấy đúng thứ tự → view khách thêm cột thu_tu (thêm ở CUỐI, giữ nguyên các cột cũ)
create or replace view public.sp_kh_nhom as
  select n.id, n.ten, n.cha_id, n.duong, n.duong_ten, n.khung_ngang, n.thu_tu
  from public.sp_nhom n
  where not exists (select 1 from public.sp_nhom a where a.an and a.id = any (n.duong));

-- ── (2) XEM NHƯ ──
alter table public.sp_phien add column if not exists vai_xem text;
alter table public.sp_phien drop constraint if exists sp_phien_vai_xem_chk;
alter table public.sp_phien add constraint sp_phien_vai_xem_chk check (vai_xem is null or vai_xem in ('nv', 'sua'));

alter table public.sp_kh_phien alter column kh_id drop not null;
alter table public.sp_kh_phien add column if not exists loai_xem text references public.sp_kh_loai (ma) on update cascade on delete cascade;
alter table public.sp_kh_phien add column if not exists tao_boi bigint references public.sp_tai_khoan (id) on delete cascade;
alter table public.sp_kh_phien drop constraint if exists sp_kh_phien_ai_chk;
alter table public.sp_kh_phien add constraint sp_kh_phien_ai_chk check (kh_id is not null or (loai_xem is not null and tao_boi is not null));

-- tài khoản đang gọi: thẻ "xem như" trả vai_tro = vai đang xem → sp_sua_duoc / sp_quan_tri / sp_duoc_xem tự đúng vai
create or replace function public.sp_tk()
returns table(id bigint, ten_dn text, ten text, vai_tro text) language sql stable security definer set search_path = public as $$
  select k.id, k.ten_dn, k.ten, coalesce(p.vai_xem, k.vai_tro) from public.sp_phien p join public.sp_tai_khoan k on k.id = p.tk_id
  where public.sp_header('x-sp-the') <> '' and p.the_bam = encode(sha256(convert_to(public.sp_header('x-sp-the'), 'UTF8')), 'hex')
    and p.het_han > now() and k.hoat_dong;
$$;

-- khách đang gọi: thẻ "xem như" (sp_kh_phien.kh_id rỗng → trả kh_id = 0) lấy nhóm ở loai_xem, tên "Xem thử"; người tạo thẻ phải còn hoạt động
create or replace function public.sp_kh_ctx()
returns table(kh_id bigint, ten text, loai text, loai_ten text, bang_gia text, le_duoi numeric, le_tren numeric)
language sql stable security definer set search_path = public as $$
  select coalesce(k.id, 0), coalesce(k.ten, 'Xem thử'), l.ma, l.ten, l.bang_gia, l.le_duoi, l.le_tren   -- 0 = thẻ xem như (view khách coi kh_id IS NOT NULL là đã đăng nhập)
  from public.sp_kh_phien p
  left join public.sp_kh_tk k on k.id = p.kh_id
  join public.sp_kh_loai l on l.ma = coalesce(p.loai_xem, k.loai)
  where public.sp_header('x-sp-kh') <> '' and p.the_bam = encode(sha256(convert_to(public.sp_header('x-sp-kh'), 'UTF8')), 'hex')
    and p.het_han > now()
    and (k.hoat_dong or (p.kh_id is null and exists (select 1 from public.sp_tai_khoan a where a.id = p.tao_boi and a.hoat_dong and a.vai_tro = 'admin')));
$$;

-- đang dùng thẻ "xem như"? (để chặn đổi mật khẩu / không ghi lượt xem)
create or replace function public.sp_dang_xem_nhu()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.sp_phien where vai_xem is not null and public.sp_header('x-sp-the') <> ''
                   and the_bam = encode(sha256(convert_to(public.sp_header('x-sp-the'), 'UTF8')), 'hex'))
      or exists (select 1 from public.sp_kh_phien where kh_id is null and public.sp_header('x-sp-kh') <> ''
                   and the_bam = encode(sha256(convert_to(public.sp_header('x-sp-kh'), 'UTF8')), 'hex'));
$$;

-- xin thẻ xem như: p_kieu 'nv' | 'sua' | 'kh' (+ p_loai) | 'an' / 'toi' (chỉ dọn thẻ cũ). Gọi bằng thẻ ADMIN thật.
create or replace function public.sp_xem_nhu(p_kieu text, p_loai text default null)
returns json language plpgsql security definer set search_path = public as $$
declare t record; l public.sp_kh_loai; the text; bam text;
begin
  select * into t from public.sp_tk() limit 1;
  if t.id is null or t.vai_tro <> 'admin' then raise exception 'Chỉ admin dùng được Xem như'; end if;
  delete from public.sp_phien where tk_id = t.id and vai_xem is not null;
  delete from public.sp_kh_phien where tao_boi = t.id or het_han < now();
  if p_kieu in ('toi', 'an') then
    if p_kieu = 'an' then perform public.sp_ghi_nk('Xem như', 'Khách chưa đăng nhập', null, 'thuong', 'nguoi'); end if;
    return json_build_object('kieu', p_kieu);
  end if;
  the := encode(extensions.gen_random_bytes(32), 'hex');
  bam := encode(sha256(convert_to(the, 'UTF8')), 'hex');
  if p_kieu in ('nv', 'sua') then
    insert into public.sp_phien (the_bam, tk_id, het_han, vai_xem) values (bam, t.id, now() + interval '12 hours', p_kieu);
    perform public.sp_ghi_nk('Xem như', case p_kieu when 'nv' then 'Nhân viên (mã vào chung)' else 'Quản lý vai trò sửa' end, null, 'thuong', 'nguoi');
    return json_build_object('kieu', p_kieu, 'the', the);
  elsif p_kieu = 'kh' then
    select * into l from public.sp_kh_loai where ma = p_loai;
    if l.ma is null then raise exception 'Không có nhóm khách này'; end if;
    insert into public.sp_kh_phien (the_bam, kh_id, het_han, loai_xem, tao_boi) values (bam, null, now() + interval '12 hours', l.ma, t.id);
    perform public.sp_ghi_nk('Xem như', 'Khách nhóm ' || l.ten, null, 'thuong', 'nguoi');
    return json_build_object('kieu', 'kh', 'the', the, 'ten', 'Xem thử', 'loai', l.ma, 'loai_ten', l.ten);
  end if;
  raise exception 'Kiểu xem không hợp lệ';
end $$;
revoke all on function public.sp_xem_nhu(text, text) from public;
grant execute on function public.sp_xem_nhu(text, text) to anon, authenticated;
revoke all on function public.sp_dang_xem_nhu() from public;
grant execute on function public.sp_dang_xem_nhu() to anon, authenticated;

-- đổi mật khẩu bằng thẻ xem như → chặn (tránh admin lỡ đổi mật khẩu mình khi đang xem vai sửa)
create or replace function public.sp_doi_mat_khau(p_cu text, p_moi text)
returns void language plpgsql security definer set search_path = public as $$
declare k public.sp_tai_khoan;
begin
  if public.sp_dang_xem_nhu() then raise exception 'Đang xem như — thoát Xem như rồi đổi mật khẩu'; end if;
  select a.* into k from public.sp_tai_khoan a join public.sp_tk() t on t.id = a.id;
  if k.id is null then raise exception 'Hết phiên đăng nhập'; end if;
  if k.mat_khau <> extensions.crypt(coalesce(p_cu, ''), k.mat_khau) then perform pg_sleep(0.8); raise exception 'Mật khẩu cũ không đúng'; end if;
  if length(coalesce(p_moi, '')) < 6 then raise exception 'Mật khẩu mới ít nhất 6 ký tự'; end if;
  update public.sp_tai_khoan set mat_khau = extensions.crypt(p_moi, extensions.gen_salt('bf', 10)) where id = k.id;
  delete from public.sp_phien where tk_id = k.id and the_bam <> encode(sha256(convert_to(public.sp_header('x-sp-the'), 'UTF8')), 'hex');
  perform public.sp_ghi_nk('Đổi mật khẩu quản lý', k.ten_dn, null, 'chu_y');
end $$;

-- lượt xem lúc đang "xem như" không tính vào Lưu lượng
create or replace function public.sp_ghi_luot(p jsonb)
returns integer language plpgsql security definer set search_path = public as $$
declare v_loai text; v_id bigint; n int;
begin
  if jsonb_typeof(p) is distinct from 'array' or jsonb_array_length(p) = 0 then return 0; end if;
  if public.sp_dang_xem_nhu() then return 0; end if;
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
