-- Catalog sản phẩm — TỒN HÀNG COMBO TÍNH THEO MÃ LẺ (anh Hải 14/12/2026: 3 nhóm tượng Tây Phương / Hoa Nghiêm / Ta Bà là hàng thành phần)
-- Monsieur Claude. Chạy: scripts/sql.js supabase-schema-sp-combo.sql  (bản MỚI NHẤT của sp_lam_moi_mau + sp_cap_nhat_ton — chạy lại file cũ thì chạy lại file này sau cùng)
-- Kiot trả onHand = 0 cho combo (loai 1). Thành phần: products?productType=1&includeMaterial=true -> productFormulas (Edge dongBoCombo ghi vào sp_combo).
-- Tồn combo TỔNG = GỘP CẢ 3 KHO (anh Hải chốt 14/12): min(tồn tổng mã lẻ / số lượng cần), làm tròn xuống — tượng nằm ở kho khác nhau vẫn tính đủ bộ.
-- Từng kho (ton -> t, dùng khi lọc theo 1 kho) = số bộ ghép được trong RIÊNG kho đó, nên cộng các kho có thể < tổng.

create table if not exists public.sp_combo (
  hang_id bigint not null, tp_id bigint not null, sl numeric not null, primary key (hang_id, tp_id));
create index if not exists sp_combo_tp on public.sp_combo (tp_id);
alter table public.sp_combo enable row level security;   -- không chính sách: chỉ service_role
revoke all on public.sp_combo from anon, authenticated;
grant all on public.sp_combo to service_role;

-- Ghi TRỌN danh sách thành phần của mọi combo. p = [{"h": id combo, "t": id mã lẻ, "s": số lượng}]. Trả số dòng thay đổi.
create or replace function public.sp_ghi_combo(p jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare n int; m int;
begin
  if jsonb_array_length(coalesce(p, '[]')) = 0 then return 0; end if;   -- rỗng = Kiot trả lỗi, giữ bản cũ
  delete from public.sp_combo c where not exists (select 1 from jsonb_to_recordset(p) as x(h bigint, t bigint) where x.h = c.hang_id and x.t = c.tp_id);
  get diagnostics n = row_count;
  insert into public.sp_combo as c (hang_id, tp_id, sl)
  select h, t, sum(s) from jsonb_to_recordset(p) as x(h bigint, t bigint, s numeric) where h is not null and t is not null and s > 0 group by 1, 2
  on conflict (hang_id, tp_id) do update set sl = excluded.sl where c.sl is distinct from excluded.sl;
  get diagnostics m = row_count;
  return n + m;
end $$;

-- Tính tồn combo vào sp_hang.ton / ton_tong (khách đặt giữ nguyên). Mã lẻ đã xoá = tồn 0; dịch vụ (loai 3) bỏ qua.
create or replace function public.sp_tinh_combo() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  with k as (
    select c.hang_id, b.id as cn, min(greatest(floor(coalesce((x.ton -> b.id::text ->> 't')::numeric, 0) / c.sl), 0)) as t
    from public.sp_combo c cross join public.sp_chi_nhanh b
    left join public.sp_hang x on x.id = c.tp_id and not x.da_xoa
    where x.loai is distinct from 3 group by 1, 2),
  tg as (   -- gộp 3 kho
    select c.hang_id, min(greatest(floor(coalesce(x.ton_tong, 0) / c.sl), 0)) as tong
    from public.sp_combo c left join public.sp_hang x on x.id = c.tp_id and not x.da_xoa
    where x.loai is distinct from 3 group by 1),
  g as (
    select k.hang_id, max(tg.tong) as tong,
           jsonb_object_agg(k.cn::text, jsonb_build_object('t', k.t, 'd', coalesce((h.ton -> k.cn::text ->> 'd')::numeric, 0))) as ton
    from k join tg using (hang_id) join public.sp_hang h on h.id = k.hang_id group by 1)
  update public.sp_hang h set ton = g.ton, ton_tong = g.tong, cap_nhat = now()
  from g where h.id = g.hang_id and h.loai = 1 and (h.ton is distinct from g.ton or h.ton_tong is distinct from g.tong);
  get diagnostics n = row_count;
  return n;
end $$;

-- Cập nhật tồn từ productOnHands: BỎ QUA combo (Kiot luôn trả 0, không được đè lên số đã tính)
create or replace function public.sp_cap_nhat_ton(p jsonb) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  update public.sp_hang h set ton = x.ton, ton_tong = x.ton_tong, dat_tong = x.dat_tong, cap_nhat = now()
  from jsonb_to_recordset(p) as x(id bigint, ton jsonb, ton_tong numeric, dat_tong numeric)
  where h.id = x.id and h.loai is distinct from 1 and (h.ton is distinct from x.ton);
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function public.sp_lam_moi_mau() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  perform public.sp_tinh_combo();   -- tồn combo theo hàng thành phần, trước khi gộp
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

revoke execute on function public.sp_ghi_combo(jsonb), public.sp_tinh_combo(), public.sp_cap_nhat_ton(jsonb) from public, anon, authenticated;
grant execute on function public.sp_ghi_combo(jsonb), public.sp_tinh_combo(), public.sp_cap_nhat_ton(jsonb) to service_role;
