-- Sản phẩm TỰ THÊM lấy ảnh / video từ THƯ MỤC DRIVE như hàng Kiot (chị hỏi 18/12/2026: "khai báo link ảnh, hệ thống có tự kéo được hết ảnh
-- như các sản phẩm đang làm ko"). Trước: bộ quét Drive chỉ đọc link trong mô tả hàng Kiot (sp_hang.mo_ta) -> hàng tự thêm phải tải ảnh tay.
-- Giờ: sp_rieng.drive = link thư mục (1 hoặc nhiều, ô riêng trong form; link dán trong mô tả cũng nhận).
--   · bộ quét (sp_drive_can_quet) đọc thêm sp_rieng.drive + mo_ta; lưu xong trang gọi Edge quét NGAY thư mục đó (kieu 'drive', thu_muc).
--   · không bắt buộc tải ảnh nếu có link Drive; ảnh bìa ô lưới = ảnh tải lên đầu tiên, không có thì ảnh Drive đầu tiên.
--   · quét Drive xong (sp_drive_ghi) tự làm mới ô lưới của hàng tự thêm dùng thư mục đó.
-- Monsieur Claude 18/12/2026

alter table public.sp_rieng add column if not exists drive text;

-- thư mục Drive của 1 hàng tự thêm (ô Drive trước, rồi link trong mô tả), tối đa 5 như trang
create or replace function public.sp_rieng_thu_muc(p_drive text, p_mo_ta text) returns text[]
language sql immutable set search_path = public as $$
  select coalesce((select array_agg(id order by o) from (
    select m[1] id, min(o) o from regexp_matches(coalesce(p_drive, '') || ' ' || coalesce(p_mo_ta, ''),
      'drive\.google\.com/drive/(?:u/\d+/)?folders/([A-Za-z0-9_-]{10,})', 'g') with ordinality t(m, o)
    group by m[1] order by min(o) limit 5) x), '{}');
$$;

create or replace function public.sp_drive_can_quet(p_so int default 120, p_gio int default 20) returns setof text
language sql stable security definer set search_path = public as $$
  with d as (select distinct (regexp_matches(mo_ta, 'drive\.google\.com/drive/(?:u/\d+/)?folders/([A-Za-z0-9_-]{10,})', 'g'))[1] as id
             from public.sp_hang where not da_xoa and mo_ta ilike '%drive.google.com%'
             union
             select unnest(public.sp_rieng_thu_muc(drive, mo_ta)) from public.sp_rieng)
  select d.id from d left join public.sp_drive s on s.id = d.id
  where s.kiem_luc is null or s.kiem_luc < now() - make_interval(hours => p_gio)
  order by s.kiem_luc nulls first limit greatest(p_so, 1);
$$;

-- chép hàng tự thêm vào sp_mau (ô lưới): ảnh bìa = ảnh tải lên đầu tiên, không có thì ảnh Drive đầu tiên; số ảnh gồm cả ảnh Drive
create or replace function public.sp_rieng_vao_mau(p_id bigint default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from public.sp_mau where rieng and (p_id is null or mau_id = p_id);
  insert into public.sp_mau (mau_id, ten, ma, nhom_id, nhom, nhom_duong, so_bien_the, anh, so_anh, dang_ban, tim, sua_kiot, cap_nhat, rieng)
  select r.id, r.ten, '', r.nhom_id, n.ten, n.duong, 1,
         coalesce(r.anh ->> 0, 'https://lh3.googleusercontent.com/d/' || d.ds[1] || '=w1280'),
         jsonb_array_length(r.anh) + coalesce(cardinality(d.ds), 0), true,
         public.sp_bo_dau(r.ten || ' ' || n.ten), r.sua_luc, now(), true
  from public.sp_rieng r join public.sp_nhom n on n.id = r.nhom_id
  left join lateral (select array_agg(t.id order by array_position(public.sp_rieng_thu_muc(r.drive, r.mo_ta), t.thu_muc), t.thu_tu) ds
                     from public.sp_drive_tep t where t.loai = 'anh' and t.thu_muc = any (public.sp_rieng_thu_muc(r.drive, r.mo_ta))) d on true
  where p_id is null or r.id = p_id;
end $$;

create or replace function public.sp_rieng_luu(p jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare v_id bigint := (p ->> 'id')::bigint; v_ten text := regexp_replace(btrim(coalesce(p ->> 'ten', '')), '\s+', ' ', 'g');
        v_nhom bigint := (p ->> 'nhom_id')::bigint; v_anh jsonb := coalesce(p -> 'anh', '[]'); v_mo text := nullif(btrim(p ->> 'mo_ta'), '');
        v_drive text := nullif(btrim(p ->> 'drive'), '');
        v_ai text := coalesce((select ten from public.sp_tk() limit 1), 'không rõ'); v_moi boolean := (p ->> 'id') is null;
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin được thêm / sửa / xoá'; end if;
  if v_ten = '' or length(v_ten) > 200 then raise exception 'Tên sản phẩm từ 1 đến 200 ký tự'; end if;
  if not exists (select 1 from public.sp_nhom where id = v_nhom) then raise exception 'Chưa chọn nhóm'; end if;
  if length(v_mo) > 10000 then raise exception 'Mô tả dài quá 10.000 ký tự'; end if;
  if length(v_drive) > 2000 then raise exception 'Ô link Drive dài quá'; end if;
  if v_drive is not null and cardinality(public.sp_rieng_thu_muc(v_drive, null)) = 0 then
    raise exception 'Link Drive phải là link THƯ MỤC (drive.google.com/drive/folders/…)'; end if;
  if jsonb_typeof(v_anh) <> 'array' or jsonb_array_length(v_anh) > 30 then raise exception 'Tối đa 30 ảnh'; end if;
  if jsonb_array_length(v_anh) = 0 and v_drive is null then raise exception 'Cần ảnh tải lên hoặc link thư mục Drive'; end if;
  if exists (select 1 from jsonb_array_elements_text(v_anh) u where u !~ '^https://bcrpxfvvjsjpvbksqzls\.supabase\.co/storage/v1/object/public/sp-anh/[A-Za-z0-9/_.-]+$') then
    raise exception 'Đường dẫn ảnh không hợp lệ'; end if;
  if v_moi then
    if (p ->> 'khoa') is null then raise exception 'Thiếu khoá tạo'; end if;
    insert into public.sp_rieng (khoa, ten, nhom_id, anh, mo_ta, drive, tao_boi, sua_boi)
    values ((p ->> 'khoa')::uuid, v_ten, v_nhom, v_anh, v_mo, v_drive, v_ai, v_ai) on conflict (khoa) do nothing returning id into v_id;
    if v_id is null then select id into v_id from public.sp_rieng where khoa = (p ->> 'khoa')::uuid; return v_id; end if;   -- gửi lặp: trả dòng đã có
    insert into public.sp_tuy_chinh (mau_id, sua_boi, sua_luc) values (v_id, v_ai, now()) on conflict (mau_id) do nothing;
  else
    update public.sp_rieng set ten = v_ten, nhom_id = v_nhom, anh = v_anh, mo_ta = v_mo, drive = v_drive, sua_boi = v_ai, sua_luc = now() where id = v_id;
    if not found then raise exception 'Sản phẩm này đã bị xoá'; end if;
  end if;
  perform public.sp_rieng_vao_mau(v_id);
  perform public.sp_ghi_nk(case when v_moi then 'Thêm sản phẩm riêng' else 'Sửa sản phẩm riêng' end, v_ten,
    jsonb_build_object('mau_id', v_id, 'nhom_id', v_nhom, 'so_anh', jsonb_array_length(v_anh), 'drive', v_drive), 'thuong');
  return v_id;
end $$;

-- ghi kết quả quét 1 thư mục (như cũ) + làm mới ô lưới hàng tự thêm dùng thư mục này
create or replace function public.sp_drive_ghi(p_id text, p_cong_khai boolean, p_tep jsonb, p_loi text default null) returns void
language plpgsql security definer set search_path = public as $$
declare r bigint;
begin
  if p_cong_khai is null then
    insert into public.sp_drive (id, kiem_luc, loi) values (p_id, now(), p_loi)
      on conflict (id) do update set kiem_luc = now(), loi = p_loi;
    return;
  end if;
  delete from public.sp_drive_tep where thu_muc = p_id;
  if p_cong_khai then
    insert into public.sp_drive_tep (thu_muc, id, ten, loai, thu_tu)
      select p_id, x ->> 'id', x ->> 'ten', x ->> 'loai', (ord - 1)::int
      from jsonb_array_elements(coalesce(p_tep, '[]')) with ordinality as t(x, ord)
      where x ->> 'loai' in ('anh', 'video')
      on conflict do nothing;
  end if;
  insert into public.sp_drive (id, cong_khai, kiem_luc, so_anh, so_video, loi)
    values (p_id, p_cong_khai, now(),
            (select count(*) from public.sp_drive_tep where thu_muc = p_id and loai = 'anh'),
            (select count(*) from public.sp_drive_tep where thu_muc = p_id and loai = 'video'), p_loi)
    on conflict (id) do update set cong_khai = excluded.cong_khai, kiem_luc = excluded.kiem_luc,
      so_anh = excluded.so_anh, so_video = excluded.so_video, loi = excluded.loi;
  for r in select id from public.sp_rieng where p_id = any (public.sp_rieng_thu_muc(drive, mo_ta)) loop
    perform public.sp_rieng_vao_mau(r);
  end loop;
end $$;
revoke execute on function public.sp_drive_can_quet(int, int), public.sp_drive_ghi(text, boolean, jsonb, text) from public, anon, authenticated;
grant execute on function public.sp_drive_can_quet(int, int), public.sp_drive_ghi(text, boolean, jsonb, text) to service_role;

-- khách xem hàng tự thêm: thêm cột drive (trang dựng thư viện ảnh / video Drive như hàng Kiot)
create or replace view public.sp_kh_rieng as
  select r.id, r.ten, r.anh, r.mo_ta, r.sua_luc, r.drive
  from public.sp_rieng r join public.sp_kh_mau k on k.mau_id = r.id;

notify pgrst, 'reload schema';
