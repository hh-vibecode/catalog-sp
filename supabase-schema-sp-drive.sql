-- Ảnh / video Drive hiện thẳng trong catalog — TRỎ LINK như ảnh Kiot, KHÔNG chép file (anh Hải chốt 11/12/2026).
-- Thư mục Drive gắn trong mô tả Kiot (720 mã hàng, 381 thư mục) đã mở "Bất kỳ ai có đường liên kết – Người xem".
-- Edge sp-dong-bo đọc danh sách file từng thư mục (embeddedfolderview, không cần khoá) -> chỉ lưu MÃ FILE + tên + loại ở sp_drive_tep.
-- Trang hiện ảnh bằng máy chủ ảnh Google: https://lh3.googleusercontent.com/d/<id>=w1600 (đã thử: 200, image/jpeg, CORS *, cả HEIF);
-- video: ảnh bìa lh3 + bấm mới nhúng https://drive.google.com/file/d/<id>/preview.
-- Quy tắc lấy file (đo 11/12: 238 thư mục con "Đã nén" = bản trùng ảnh gốc; có thư mục "Up nhầm - cần xóa"):
--   lấy cả cây (≤ 2 tầng con), BỎ thư mục con tên có "nhầm" / "xóa"; gộp file trùng tên (bỏ "Bản sao của", bỏ đuôi) — giữ bản gặp trước (thư mục chính).
-- Monsieur Claude 11/12/2026

create table if not exists public.sp_drive_tep (
  thu_muc text not null,            -- thư mục GỐC (thư mục có link trong mô tả Kiot)
  id text not null,                 -- mã file Drive
  ten text,
  loai text not null check (loai in ('anh', 'video')),
  thu_tu int not null default 0,
  primary key (thu_muc, id));
alter table public.sp_drive add column if not exists so_anh int, add column if not exists so_video int, add column if not exists loi text;

alter table public.sp_drive_tep enable row level security;
revoke all on public.sp_drive_tep from anon, authenticated, public;
grant all on public.sp_drive_tep to service_role;
grant select on public.sp_drive_tep to anon;      -- chỉ mã file của thư mục đã công khai (link thư mục vốn nằm trong mô tả)
drop policy if exists sp_drive_tep_xem on public.sp_drive_tep;
create policy sp_drive_tep_xem on public.sp_drive_tep for select to anon using (true);

-- thư mục cần quét: có trong mô tả hàng chưa xoá, chưa quét hoặc quét đã quá p_gio tiếng
create or replace function public.sp_drive_can_quet(p_so int default 120, p_gio int default 20) returns setof text
language sql stable security definer set search_path = public as $$
  with d as (select distinct (regexp_matches(mo_ta, 'drive\.google\.com/drive/(?:u/\d+/)?folders/([A-Za-z0-9_-]{10,})', 'g'))[1] as id
             from public.sp_hang where not da_xoa and mo_ta ilike '%drive.google.com%')
  select d.id from d left join public.sp_drive s on s.id = d.id
  where s.kiem_luc is null or s.kiem_luc < now() - make_interval(hours => p_gio)
  order by s.kiem_luc nulls first limit greatest(p_so, 1);
$$;

-- ghi kết quả 1 thư mục (thay trọn danh sách file). p_cong_khai null = lỗi mạng / lạ -> chỉ ghi lỗi, giữ danh sách cũ
create or replace function public.sp_drive_ghi(p_id text, p_cong_khai boolean, p_tep jsonb, p_loi text default null) returns void
language plpgsql security definer set search_path = public as $$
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
end $$;
revoke execute on function public.sp_drive_can_quet(int, int), public.sp_drive_ghi(text, boolean, jsonb, text) from public, anon, authenticated;
grant execute on function public.sp_drive_can_quet(int, int), public.sp_drive_ghi(text, boolean, jsonb, text) to service_role;
