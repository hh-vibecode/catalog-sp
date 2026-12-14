-- Catalog sản phẩm — HÀNG NGỪNG KINH DOANH TRÊN KIOT KHÔNG LÊN CATALOG (anh Hải chốt 11/12/2026)
-- Monsieur Claude. Chạy: scripts/sql.js supabase-schema-sp-ngung.sql
-- (14/12: sp_lam_moi_mau có bản mới hơn ở supabase-schema-sp-combo.sql — chạy lại file này thì chạy lại file đó sau cùng)
-- sp_hang vẫn đồng bộ đủ (để biết khi Kiot mở bán lại + nhật ký "Ngừng bán"), nhưng sp_mau chỉ dựng từ mã ĐANG KINH DOANH:
--   * sản phẩm mà mọi mẫu đều ngừng KD → không còn dòng sp_mau → biến mất ở mọi chế độ (khách / nhân viên / quản lý);
--   * sản phẩm còn vài mẫu đang KD → chỉ gộp các mẫu đang KD (giá, tồn, số mẫu, ảnh bìa); trang chi tiết lọc dang_ban.
-- Kiot mở bán lại → lượt đồng bộ sau tự hiện lại (dòng sp_tuy_chinh cũ giữ nguyên nên KHÔNG bị coi là hàng mới chờ duyệt).

create or replace function public.sp_lam_moi_mau() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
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
  return n;
end $$;
revoke execute on function public.sp_lam_moi_mau() from public, anon, authenticated;
grant execute on function public.sp_lam_moi_mau() to service_role;

select public.sp_lam_moi_mau() as so_san_pham;
