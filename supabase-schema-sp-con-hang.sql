-- Catalog sản phẩm — CÒN HÀNG Ở TRANG KHÁCH TÍNH THEO TỪNG MẪU (14/12/2026, Monsieur Claude)
-- Chạy: scripts/sql.js supabase-schema-sp-con-hang.sql  (bản mới nhất của sp_lam_moi_mau + sp_kh_mau, thay bản trong -ngung / -khach-tk)
-- Lỗi cũ: con_hang = tổng tồn − tổng khách đặt của CẢ sản phẩm → 1 mẫu khách đặt quá số trừ lấn sang mẫu còn bán được → sản phẩm báo "Hết hàng",
--   lọc "Còn hàng" không ra, dù mở chi tiết vẫn có mẫu "Còn hàng".
-- Nay: sp_mau.ban_duoc = tổng của max(tồn − khách đặt, 0) từng mẫu; khách: con_hang = ban_duoc > 0, ton_kb = ban_duoc.
-- (Nhân viên / quản lý lọc theo TỒN ton_tong, đúng số "Tồn N" trên ô — sửa ở index.html v15.)

alter table public.sp_mau add column if not exists ban_duoc numeric not null default 0;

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
      sum(greatest(ton_tong - dat_tong, 0)) as ban_duoc,   -- tính TỪNG MẪU: mẫu đặt quá số không trừ lấn sang mẫu khác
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
                             ton_tong, dat_tong, ton_cn, dang_ban, tim, sua_kiot, cap_nhat, gia_bang, ban_duoc)
  select g.mau_id, g.ten, g.ma, g.nhom_id, n.ten, coalesce(n.duong, array[g.nhom_id]),
         greatest(g.so_ban, 1), g.anh, coalesce(g.so_anh, 0),
         g.gia_min, g.gia_max, coalesce(g.ton_tong, 0), coalesce(g.dat_tong, 0), coalesce(tc.ton_cn, '{}'),
         true, g.tim, g.sua_kiot, now(), coalesce(bg.gia_bang, '{}'), coalesce(g.ban_duoc, 0)
  from g left join tc using (mau_id) left join bg using (mau_id) left join public.sp_nhom n on n.id = g.nhom_id;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.sp_lam_moi_mau() from public, anon, authenticated;
grant execute on function public.sp_lam_moi_mau() to service_role;

select public.sp_lam_moi_mau() as so_san_pham;   -- đổ ban_duoc trước khi view dùng tới

create or replace view public.sp_kh_mau as
select m.mau_id, m.ten, m.ma, m.nhom_id, m.nhom_duong, m.so_bien_the, m.so_anh,
       case when nullif(t.anh_bia, '') is not null then t.anh_bia
            when coalesce(t.anh_an, '[]'::jsonb) ? m.anh then null else m.anh end as anh,
       case when c.kh_id is not null then (m.gia_bang -> c.bang_gia ->> 0)::numeric end as gia_min,
       case when c.kh_id is not null then (m.gia_bang -> c.bang_gia ->> 1)::numeric end as gia_max,
       m.ban_duoc > 0 as con_hang, m.tim, m.sua_kiot,
       coalesce(t.noi_bat, false) as noi_bat,
       case when c.kh_id is not null then public.sp_tron(m.gia_min * (1 - c.le_duoi / 100), false) end as le_min,
       case when c.kh_id is not null then public.sp_tron(m.gia_max * (1 + c.le_tren / 100), true) end as le_max,
       case when c.kh_id is not null then m.ban_duoc end as ton_kb
from public.sp_mau m left join public.sp_tuy_chinh t on t.mau_id = m.mau_id
left join lateral public.sp_kh_ctx() c on true
where m.dang_ban and not coalesce(t.an, false)
  and not exists (select 1 from public.sp_nhom n where n.an and n.id = any (m.nhom_duong));
grant select on public.sp_kh_mau to anon, authenticated, service_role;
