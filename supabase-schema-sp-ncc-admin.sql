-- Catalog sản phẩm — NCC CHỈ TÀI KHOẢN ADMIN XEM (chị, anh Hải chuyển 11/12/2026: "phần NCC chỉ tài khoản của chị được nhìn thấy")
-- Monsieur Claude. Chạy: scripts/sql.js supabase-schema-sp-ncc-admin.sql
-- Trước: mọi tài khoản quản lý (admin + sua) thấy NCC. Nay: chỉ admin (sp_quan_tri) — chị dùng tài khoản admin chung với anh.
-- Nhân viên (mã vào), tài khoản 'sua', khách: không đọc được sp_ncc / sp_mau_ncc, gọi 2 hàm dưới bị từ chối; ncc_ids trong sp_mau_v ra rỗng.

drop policy if exists sp_ncc_xem on public.sp_ncc;
create policy sp_ncc_xem on public.sp_ncc for select to anon using ((select public.sp_quan_tri()));
drop policy if exists sp_mau_ncc_xem on public.sp_mau_ncc;
create policy sp_mau_ncc_xem on public.sp_mau_ncc for select to anon using ((select public.sp_quan_tri()));

create or replace function public.sp_ds_ncc() returns table (id bigint, ma text, ten text, so_sp int, so_hien int)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin xem NCC'; end if;
  return query
    select n.id, n.ma, n.ten, count(distinct x.mau_id)::int,
           count(distinct x.mau_id) filter (where not coalesce(t.an, false)
             and not exists (select 1 from public.sp_nhom g where g.an and g.id = any (m.nhom_duong)))::int
    from public.sp_ncc n join public.sp_mau_ncc x on x.ncc_id = n.id join public.sp_mau m on m.mau_id = x.mau_id and m.dang_ban
    left join public.sp_tuy_chinh t on t.mau_id = m.mau_id
    group by n.id, n.ma, n.ten order by 5 desc, 4 desc, 3;
end $$;

create or replace function public.sp_ncc_cua(p_mau_id bigint) returns table (id bigint, ma text, ten text, so_phieu int, sl numeric, nhap_cuoi timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin xem NCC'; end if;
  return query
    select x.ncc_id, n.ma, coalesce(n.ten, 'NCC ' || x.ncc_id), x.so_phieu, x.sl, x.nhap_cuoi
    from public.sp_mau_ncc x left join public.sp_ncc n on n.id = x.ncc_id
    where x.mau_id = p_mau_id order by x.nhap_cuoi desc nulls last;
end $$;
revoke execute on function public.sp_ds_ncc(), public.sp_ncc_cua(bigint) from public;
grant execute on function public.sp_ds_ncc(), public.sp_ncc_cua(bigint) to anon, authenticated;
