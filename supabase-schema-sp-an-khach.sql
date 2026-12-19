-- Catalog sp_* — 19/12/2026 chiều (chị, anh Hải chuyển 14:31). Monsieur Claude. Chạy SAU supabase-schema-sp-chi-nv-gia.sql. Chạy lại được.
-- "Để đơn giản hoá hơn, chức năng ẩn chỉ áp dụng ẩn với khách hàng, không cần chọn nhân viên hay khách nữa, tk nhân viên auto nhìn thấy hết."
-- => `an` (sản phẩm + nhóm) giờ = ẨN VỚI KHÁCH (khách chưa đăng nhập + mọi nhóm đại lý / CTV). Nhân viên / quản lý luôn thấy hết (trang tự lọc theo
--    bộ lọc quản lý). View khách sp_kh_mau / sp_kh_nhom KHÔNG đổi (vẫn bỏ an + an_khach). Cột an_khach để lại cho khỏi vỡ, trang không ghi nữa.
-- Bản mới nhất của: sp_dem_nhom, sp_dem_tt, sp_dem_tt_nhom, sp_luu_tuy_chinh, sp_luu_nhieu, sp_luu_nhom.

-- (1) gộp dữ liệu "Chỉ NV" (19/12 trưa) vào "Ẩn": khách vẫn không thấy y như trước
update public.sp_tuy_chinh set an = true, an_khach = false where an_khach;
update public.sp_nhom set an = true, an_khach = false where an_khach;

-- (2) đếm cho nhân viên / quản lý: tính cả hàng ẩn với khách (trước: nhân viên không thấy hàng ẩn)
create or replace function public.sp_dem_nhom(p_ca_ngung boolean default false)
 returns table(nhom_id bigint, so integer) language sql stable set search_path to 'public' as $function$
  select m.nhom_id, count(*)::int from public.sp_mau_v m
  where (p_ca_ngung or m.dang_ban)
  group by m.nhom_id;
$function$;

create or replace function public.sp_dem_tt()
 returns table(k text, v text, so integer) language sql stable set search_path to 'public' as $function$
  select x.k, x.v, count(*)::int from (
    select 'cl' as k, unnest(m.chat_lieu) as v from public.sp_mau_v m where m.dang_ban
    union all
    select 'kt', unnest(m.kich_thuoc) from public.sp_mau_v m where m.dang_ban) x
  group by 1, 2 order by 3 desc, 2;
$function$;

create or replace function public.sp_dem_tt_nhom()
 returns jsonb language sql stable set search_path to 'public' as $function$
  with m as (select nhom_id, chat_lieu, kich_thuoc from public.sp_mau_v where dang_ban),
  x as (select nhom_id, 'cl' as k, unnest(chat_lieu) as v from m
        union all select nhom_id, 'kt', unnest(kich_thuoc) from m),
  g as (select nhom_id, k, v, count(*) as s from x group by 1, 2, 3)
  select coalesce(jsonb_agg(jsonb_build_object('n', nhom_id, 'k', k, 'v', v, 's', s)), '[]'::jsonb) from g;
$function$;

-- (3) ghi: chỉ còn an (ẩn với khách); gửi an thì an_khach về false. Nhật ký ghi rõ "với khách".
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
    -- trang cũ v37 còn gửi an_khach (nút "Chỉ NV") -> hiểu là ẩn với khách
    an       = case when p ? 'an' or p ? 'an_khach' then coalesce((p ->> 'an')::boolean, false) or coalesce((p ->> 'an_khach')::boolean, false) else an end,
    an_khach = case when p ? 'an' or p ? 'an_khach' then false else an_khach end,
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
      case when (p ? 'an' or p ? 'an_khach') and r.an then 'Ẩn sản phẩm với khách'
           when p ? 'an' or p ? 'an_khach' then case when cu.cho_duyet then 'Duyệt / hiện sản phẩm' else 'Hiện sản phẩm cho khách' end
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
  p := jsonb_strip_nulls(jsonb_build_object('an', case when p ? 'an' or p ? 'an_khach'   -- hàng loạt: chỉ ẩn với khách / nổi bật (an_khach của trang cũ = ẩn)
         then to_jsonb(coalesce((p ->> 'an')::boolean, false) or coalesce((p ->> 'an_khach')::boolean, false)) end, 'noi_bat', p -> 'noi_bat'));
  perform set_config('sp.lo', '1', true);
  foreach i in array coalesce(p_ids, '{}') loop
    if exists (select 1 from public.sp_hang where mau_id = i) or exists (select 1 from public.sp_rieng where id = i) then
      perform public.sp_luu_tuy_chinh(i, p); n := n + 1; end if;
  end loop;
  perform set_config('sp.lo', '', true);
  perform public.sp_ghi_nk(
    case when coalesce((p ->> 'an')::boolean, false) then 'Ẩn hàng loạt với khách'
         when p ? 'an' then 'Hiện / duyệt hàng loạt'
         else case when (p ->> 'noi_bat')::boolean then 'Nổi bật hàng loạt' else 'Bỏ nổi bật hàng loạt' end end,
    n || ' sản phẩm' || case when n <= 3 then ': ' || (select string_agg(public.sp_ten_sp(x), '; ') from unnest(p_ids) x) else '' end,
    jsonb_build_object('so', n, 'ids', (select jsonb_agg(x) from (select unnest(p_ids) x limit 200) z), 'thay_doi', p),
    case when coalesce((p ->> 'an')::boolean, false) and n >= 50 then 'chu_y' else 'thuong' end);
  return n;
end $function$;

create or replace function public.sp_luu_nhom(p_id bigint, p_an boolean)
 returns void language plpgsql security definer set search_path to 'public' as $function$
declare v_ten text; v_so int;
begin
  if not public.sp_sua_duoc() then raise exception 'Không có quyền sửa catalog'; end if;
  update public.sp_nhom set an = coalesce(p_an, false), an_khach = false where id = p_id returning duong_ten into v_ten;
  select count(*) into v_so from public.sp_mau where dang_ban and p_id = any (nhom_duong);
  perform public.sp_ghi_nk(case when p_an then 'Ẩn nhóm hàng với khách' else 'Hiện nhóm hàng cho khách' end, coalesce(v_ten, 'nhóm ' || p_id) || ' (' || v_so || ' sản phẩm)',
    jsonb_build_object('nhom_id', p_id, 'an', p_an, 'so_sp', v_so), case when p_an and v_so >= 100 then 'chu_y' else 'thuong' end);
end $function$;

-- nút nhóm "Cả khách / Chỉ NV" của trang cũ v37 -> giờ là ẩn / hiện nhóm với khách
create or replace function public.sp_luu_nhom_khach(p_id bigint, p_an_khach boolean)
 returns void language plpgsql security definer set search_path to 'public' as $function$
begin
  perform public.sp_luu_nhom(p_id, p_an_khach);
end $function$;

notify pgrst, 'reload schema';
