-- Catalog sp_* — 18/12/2026 (anh Hải: "lưu lịch sử báo giá, tối đa 10 cái mỗi người"; "mã dùng chung thì lưu local, tài khoản riêng thì lưu online"). Monsieur Claude.
-- Chạy lại được. Chỉ tài khoản Catalog (sp_tai_khoan, thẻ x-sp-the) lưu online; nhân viên vào bằng mã chung lưu ở máy (localStorage spBgLs), không qua đây.
-- Bảng chỉ đọc / ghi qua 3 hàm (security definer, tự lấy tài khoản từ thẻ) — không ai đọc được báo giá của tài khoản khác. Giữ 10 cái mới nhất / tài khoản.

create table if not exists public.sp_bao_gia (
  tk_id    bigint not null references public.sp_tai_khoan(id) on delete cascade,
  id       text   not null check (id ~ '^[a-z0-9]{4,20}$'),   -- mã báo giá do trang sinh (Date.now() hệ 36)
  luc      timestamptz not null default now(),                -- lần xuất (chép / chia sẻ / lưu ảnh / PDF) gần nhất
  du_lieu  jsonb not null,                                    -- {gia, kh, ghi, nguoi, dong:[…], tong}
  primary key (tk_id, id)
);
alter table public.sp_bao_gia enable row level security;   -- không policy: anon / authenticated không đụng thẳng được
revoke all on public.sp_bao_gia from anon, authenticated;

create or replace function public.sp_bg_luu(p_id text, p jsonb) returns integer
language plpgsql security definer set search_path to 'public' as $$
declare v_tk bigint;
begin
  select id into v_tk from public.sp_tk() limit 1;
  if v_tk is null then raise exception 'Chưa đăng nhập tài khoản Catalog'; end if;
  if jsonb_typeof(p) is distinct from 'object' or jsonb_typeof(p -> 'dong') is distinct from 'array' then raise exception 'Dữ liệu báo giá sai'; end if;
  if pg_column_size(p) > 300000 then raise exception 'Báo giá quá lớn'; end if;
  insert into public.sp_bao_gia (tk_id, id, luc, du_lieu) values (v_tk, p_id, now(), p)
    on conflict (tk_id, id) do update set luc = now(), du_lieu = excluded.du_lieu;
  delete from public.sp_bao_gia b where b.tk_id = v_tk
    and b.id not in (select x.id from public.sp_bao_gia x where x.tk_id = v_tk order by x.luc desc limit 10);
  return (select count(*) from public.sp_bao_gia where tk_id = v_tk);
end $$;

create or replace function public.sp_bg_ds() returns jsonb
language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_agg(b.du_lieu || jsonb_build_object('id', b.id, 'luc', b.luc) order by b.luc desc), '[]'::jsonb)
  from public.sp_bao_gia b where b.tk_id = (select id from public.sp_tk() limit 1);
$$;

create or replace function public.sp_bg_xoa(p_id text) returns integer
language plpgsql security definer set search_path to 'public' as $$
declare n int;
begin
  delete from public.sp_bao_gia where tk_id = (select id from public.sp_tk() limit 1) and id = p_id;
  get diagnostics n = row_count; return n;
end $$;

revoke all on function public.sp_bg_luu(text, jsonb), public.sp_bg_ds(), public.sp_bg_xoa(text) from public;
grant execute on function public.sp_bg_luu(text, jsonb), public.sp_bg_ds(), public.sp_bg_xoa(text) to anon, authenticated, service_role;
