-- Catalog sản phẩm — CÒN HÀNG = TỒN > 0, KHÔNG TRỪ KHÁCH ĐẶT (anh Hải chốt 14/12/2026: "không cần để ý đơn đặt, việc là lấy số tồn")
-- Monsieur Claude. Chạy: scripts/sql.js supabase-schema-sp-con-hang.sql  (bản mới nhất của view sp_kh_mau, sp_kh_hang; thay bản trong -khach-tk)
-- Khách: con_hang = tồn tổng 3 kho > 0; ton_kb (chỉ khách có tài khoản thấy) = tồn tổng. Nhân viên / quản lý lọc theo ton_tong ở index.html.

create or replace view public.sp_kh_mau as
select m.mau_id, m.ten, m.ma, m.nhom_id, m.nhom_duong, m.so_bien_the, m.so_anh,
       case when nullif(t.anh_bia, '') is not null then t.anh_bia
            when coalesce(t.anh_an, '[]'::jsonb) ? m.anh then null else m.anh end as anh,
       case when c.kh_id is not null then (m.gia_bang -> c.bang_gia ->> 0)::numeric end as gia_min,
       case when c.kh_id is not null then (m.gia_bang -> c.bang_gia ->> 1)::numeric end as gia_max,
       m.ton_tong > 0 as con_hang, m.tim, m.sua_kiot,
       coalesce(t.noi_bat, false) as noi_bat,
       case when c.kh_id is not null then public.sp_tron(m.gia_min * (1 - c.le_duoi / 100), false) end as le_min,
       case when c.kh_id is not null then public.sp_tron(m.gia_max * (1 + c.le_tren / 100), true) end as le_max,
       case when c.kh_id is not null then greatest(m.ton_tong, 0) end as ton_kb
from public.sp_mau m left join public.sp_tuy_chinh t on t.mau_id = m.mau_id
left join lateral public.sp_kh_ctx() c on true
where m.dang_ban and not coalesce(t.an, false)
  and not exists (select 1 from public.sp_nhom n where n.an and n.id = any (m.nhom_duong));

create or replace view public.sp_kh_hang as
select h.id, h.mau_id, h.ma, h.ten, h.ten_day, h.thuoc_tinh,
       coalesce((select jsonb_agg(u.v order by u.i) from jsonb_array_elements_text(h.anh) with ordinality as u(v, i)
                 where not coalesce(t.anh_an, '[]'::jsonb) ? u.v), '[]'::jsonb) as anh,
       case when c.kh_id is not null then (h.gia_dl ->> c.bang_gia)::numeric end as gia,
       h.don_vi, h.mo_ta, h.ton_tong > 0 as con_hang, h.dang_ban, h.cap_nhat,
       case when c.kh_id is not null then public.sp_tron(h.gia * (1 - c.le_duoi / 100), false) end as le_tu,
       case when c.kh_id is not null then public.sp_tron(h.gia * (1 + c.le_tren / 100), true) end as le_den,
       case when c.kh_id is not null then greatest(h.ton_tong, 0) end as ton_kb
from public.sp_hang h
join public.sp_kh_mau k on k.mau_id = h.mau_id
left join public.sp_tuy_chinh t on t.mau_id = h.mau_id
left join lateral public.sp_kh_ctx() c on true
where not h.da_xoa and h.dang_ban and coalesce(h.loai, 2) <> 3;
grant select on public.sp_kh_mau, public.sp_kh_hang to anon, authenticated, service_role;
