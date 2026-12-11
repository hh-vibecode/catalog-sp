-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- App CATALOG — TÀI KHOẢN KHÁCH HÀNG + GIÁ THEO NHÓM KHÁCH. Yêu cầu của chị số 6–8 (anh Hải chuyển 11/12/2026). Monsieur Claude
-- • Khách CHƯA có tài khoản (mở link trơn): chỉ xem danh mục — ảnh, tên, mã, thuộc tính, mô tả, Còn / Hết hàng. KHÔNG thấy giá.
-- • Khách CÓ tài khoản (quản lý cấp: tên đăng nhập + mật khẩu ngẫu nhiên): thấy
--     - GIÁ CỦA NHÓM MÌNH (sp_kh_loai.bang_gia = tên bảng giá Kiot; nhóm chưa gắn bảng giá / mã chưa có giá trong bảng -> "Liên hệ"),
--     - GIÁ LẺ KHUYẾN NGHỊ dạng KHOẢNG (giá bán lẻ Kiot −le_duoi% … +le_tren%, làm tròn) — không lộ giá lẻ chính xác,
--     - TỒN TỔNG có thể bán (3 kho cộng lại, đã trừ khách đặt), không theo từng cơ sở.
--   Không thấy: giá nhóm khác, giá vốn, tồn từng kho, ghi chú.
-- • Thẻ phiên khách: header `x-sp-kh` (CSDL chỉ lưu băm sha256, 90 ngày). Tách hẳn mã vào / tài khoản quản lý (x-sp-mk / x-sp-the):
--   thẻ khách KHÔNG mở được bảng gốc sp_* — chỉ đọc qua view sp_kh_* (view tự lọc + tự che cột theo thẻ).
-- • Quản lý (admin / sua) tạo / sửa / khoá tài khoản khách; cài nhóm (bảng giá, % khoảng giá lẻ) chỉ admin.
-- Chạy SAU supabase-schema-sp-khach.sql + supabase-schema-sp-ncc.sql. Chạy lại được.
-- ════════════════════════════════════════════════════════════════════════════════════════════════

-- 1) Bảng ─────────────────────────────────────────────────────────────────────────────────────────
create table if not exists public.sp_kh_loai (          -- nhóm khách (đại lý, CTV, đại lý chiến lược…)
  ma text primary key, ten text not null, bang_gia text,  -- bang_gia = tên bảng giá Kiot (khoá trong sp_hang.gia_dl)
  le_duoi numeric not null default 10, le_tren numeric not null default 10, thu_tu int not null default 0);
insert into public.sp_kh_loai (ma, ten, bang_gia, thu_tu) values
  ('dai_ly', 'Đại lý', 'Bảng giá đại lí chung', 1),
  ('dai_ly_cl', 'Đại lý chiến lược', 'Bảng giá đại lí chiến lược', 2),
  ('ctv', 'Cộng tác viên', null, 3)                       -- Kiot chưa có bảng giá CTV (11/12) -> "Liên hệ" tới khi gắn
on conflict (ma) do nothing;
create table if not exists public.sp_kh_tk (
  id bigserial primary key, ten_dn text not null unique, ten text not null, sdt text, loai text not null references public.sp_kh_loai (ma),
  mat_khau text not null, hoat_dong boolean not null default true, ghi_chu text,
  tao_luc timestamptz not null default now(), tao_boi text, dang_nhap_luc timestamptz, so_lan_dn int not null default 0);
create table if not exists public.sp_kh_phien (
  the_bam text primary key, kh_id bigint not null references public.sp_kh_tk (id) on delete cascade,
  het_han timestamptz not null, tao_luc timestamptz not null default now());
do $$ declare t text; begin
  foreach t in array array['sp_kh_loai','sp_kh_tk','sp_kh_phien'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated, public', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;
grant usage, select on sequence public.sp_kh_tk_id_seq to service_role;

-- 2) Khách đang đăng nhập (theo header x-sp-kh) ───────────────────────────────────────────────────
create or replace function public.sp_kh_ctx() returns table (kh_id bigint, ten text, loai text, loai_ten text, bang_gia text, le_duoi numeric, le_tren numeric)
language sql stable security definer set search_path = public as $$
  select k.id, k.ten, l.ma, l.ten, l.bang_gia, l.le_duoi, l.le_tren
  from public.sp_kh_phien p join public.sp_kh_tk k on k.id = p.kh_id join public.sp_kh_loai l on l.ma = k.loai
  where public.sp_header('x-sp-kh') <> '' and p.the_bam = encode(sha256(convert_to(public.sp_header('x-sp-kh'), 'UTF8')), 'hex')
    and p.het_han > now() and k.hoat_dong;
$$;
-- làm tròn khoảng giá lẻ: dưới 20.000đ tròn trăm, từ 20.000đ tròn nghìn (cận dưới làm tròn xuống, cận trên làm tròn lên)
create or replace function public.sp_tron(x numeric, len boolean) returns numeric
language sql immutable as $$
  select case when x is null or x <= 0 then null
              else (case when len then ceil(x / b) else floor(x / b) end) * b end
  from (select case when x >= 20000 then 1000 else 100 end::numeric as b) s;
$$;
revoke execute on function public.sp_kh_ctx() from public;
grant execute on function public.sp_kh_ctx(), public.sp_tron(numeric, boolean) to anon, authenticated, service_role;

-- 3) sp_mau: thêm khoảng giá theo từng bảng giá (cho lưới của khách) + số ảnh = ảnh của 1 MẪU (chị số 3: chỉ hiện ảnh 1 phân loại) ─
alter table public.sp_mau add column if not exists gia_bang jsonb not null default '{}';   -- {"<tên bảng giá>": [min, max]}
create or replace function public.sp_lam_moi_mau() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  delete from public.sp_mau where true;   -- có WHERE: pg_safeupdate chặn DELETE trơn qua PostgREST
  with h as (
    select *, (id = mau_id) as la_cha from public.sp_hang where not da_xoa and coalesce(loai, 2) <> 3),
  g as (
    select mau_id,
      (array_agg(ten order by la_cha desc, dang_ban desc, id))[1] as ten,
      (array_agg(ma order by la_cha desc, dang_ban desc, id))[1] as ma,
      (array_agg(nhom_id order by la_cha desc, dang_ban desc, id))[1] as nhom_id,
      count(*) filter (where dang_ban) as so_ban, count(*) as so_tat_ca,
      (array_agg(anh ->> 0 order by la_cha desc, dang_ban desc, id) filter (where jsonb_array_length(anh) > 0))[1] as anh,
      -- số ảnh của mẫu đại diện (mẫu có ảnh bìa ở trên) — trang chi tiết cũng chỉ hiện ảnh của 1 mẫu
      (array_agg(jsonb_array_length(anh) order by la_cha desc, dang_ban desc, id) filter (where jsonb_array_length(anh) > 0))[1] as so_anh,
      min(gia) filter (where gia > 0 and dang_ban) as gia_min, max(gia) filter (where dang_ban) as gia_max,
      sum(ton_tong) as ton_tong, sum(dat_tong) as dat_tong, bool_or(dang_ban) as dang_ban,
      string_agg(tim, ' ') as tim, max(sua_kiot) as sua_kiot
    from h group by mau_id),
  tc as (select mau_id, jsonb_object_agg(k, s) as ton_cn from (
           select h.mau_id, 'c' || e.key as k, sum(coalesce((e.value ->> 't')::numeric, 0)) as s
           from h, jsonb_each(h.ton) e group by 1, 2) x group by mau_id),
  bg as (select mau_id, jsonb_object_agg(k, jsonb_build_array(mn, mx)) as gia_bang from (
           select h.mau_id, e.key as k, min(e.value::numeric) filter (where e.value::numeric > 0) as mn, max(e.value::numeric) as mx
           from h, jsonb_each_text(h.gia_dl) e where h.dang_ban and e.value ~ '^-?[0-9.]+$' group by 1, 2) x
         where mn is not null group by mau_id)
  insert into public.sp_mau (mau_id, ten, ma, nhom_id, nhom, nhom_duong, so_bien_the, anh, so_anh, gia_min, gia_max,
                             ton_tong, dat_tong, ton_cn, dang_ban, tim, sua_kiot, cap_nhat, gia_bang)
  select g.mau_id, g.ten, g.ma, g.nhom_id, n.ten, coalesce(n.duong, array[g.nhom_id]),
         greatest(case when g.dang_ban then g.so_ban else g.so_tat_ca end, 1), g.anh, coalesce(g.so_anh, 0),
         g.gia_min, g.gia_max, coalesce(g.ton_tong, 0), coalesce(g.dat_tong, 0), coalesce(tc.ton_cn, '{}'),
         coalesce(g.dang_ban, false), g.tim, g.sua_kiot, now(), coalesce(bg.gia_bang, '{}')
  from g left join tc using (mau_id) left join bg using (mau_id) left join public.sp_nhom n on n.id = g.nhom_id;
  get diagnostics n = row_count;
  return n;
end $$;

-- 4) View KHÁCH: che giá với người chưa đăng nhập; khách có tài khoản thấy giá nhóm mình + khoảng giá lẻ + tồn tổng ─────────
drop view if exists public.sp_kh_hang;
drop view if exists public.sp_kh_mau cascade;
create view public.sp_kh_mau as
select m.mau_id, m.ten, m.ma, m.nhom_id, m.nhom_duong, m.so_bien_the, m.so_anh,
       case when nullif(t.anh_bia, '') is not null then t.anh_bia
            when coalesce(t.anh_an, '[]'::jsonb) ? m.anh then null else m.anh end as anh,
       case when c.kh_id is not null then (m.gia_bang -> c.bang_gia ->> 0)::numeric end as gia_min,
       case when c.kh_id is not null then (m.gia_bang -> c.bang_gia ->> 1)::numeric end as gia_max,
       (m.ton_tong - m.dat_tong) > 0 as con_hang, m.tim, m.sua_kiot,
       coalesce(t.noi_bat, false) as noi_bat,
       case when c.kh_id is not null then public.sp_tron(m.gia_min * (1 - c.le_duoi / 100), false) end as le_min,
       case when c.kh_id is not null then public.sp_tron(m.gia_max * (1 + c.le_tren / 100), true) end as le_max,
       case when c.kh_id is not null then greatest(m.ton_tong - m.dat_tong, 0) end as ton_kb
from public.sp_mau m left join public.sp_tuy_chinh t on t.mau_id = m.mau_id
left join lateral public.sp_kh_ctx() c on true
where m.dang_ban and not coalesce(t.an, false)
  and not exists (select 1 from public.sp_nhom n where n.an and n.id = any (m.nhom_duong));

create view public.sp_kh_hang as
select h.id, h.mau_id, h.ma, h.ten, h.ten_day, h.thuoc_tinh,
       coalesce((select jsonb_agg(u.v order by u.i) from jsonb_array_elements_text(h.anh) with ordinality as u(v, i)
                 where not coalesce(t.anh_an, '[]'::jsonb) ? u.v), '[]'::jsonb) as anh,
       case when c.kh_id is not null then (h.gia_dl ->> c.bang_gia)::numeric end as gia,
       h.don_vi, h.mo_ta, (h.ton_tong - h.dat_tong) > 0 as con_hang, h.dang_ban, h.cap_nhat,
       case when c.kh_id is not null then public.sp_tron(h.gia * (1 - c.le_duoi / 100), false) end as le_tu,
       case when c.kh_id is not null then public.sp_tron(h.gia * (1 + c.le_tren / 100), true) end as le_den,
       case when c.kh_id is not null then greatest(h.ton_tong - h.dat_tong, 0) end as ton_kb
from public.sp_hang h
join public.sp_kh_mau k on k.mau_id = h.mau_id
left join public.sp_tuy_chinh t on t.mau_id = h.mau_id
left join lateral public.sp_kh_ctx() c on true
where not h.da_xoa and h.dang_ban and coalesce(h.loai, 2) <> 3;

create or replace function public.sp_kh_dem() returns table (nhom_id bigint, so int)
language sql stable set search_path = public as $$
  select nhom_id, count(*)::int from public.sp_kh_mau group by nhom_id;
$$;
revoke all on public.sp_kh_mau, public.sp_kh_hang from public;
grant select on public.sp_kh_mau, public.sp_kh_hang to anon, authenticated, service_role;
grant execute on function public.sp_kh_dem() to anon, authenticated, service_role;

-- 5) Khách đăng nhập / đăng xuất / đổi mật khẩu ───────────────────────────────────────────────────
create or replace function public.sp_kh_dang_nhap(p_ten_dn text, p_mat_khau text) returns json
language plpgsql volatile security definer set search_path = public as $$
declare k public.sp_kh_tk; l public.sp_kh_loai; the text;
begin
  select * into k from public.sp_kh_tk where ten_dn = lower(regexp_replace(btrim(coalesce(p_ten_dn, '')), '\s+', '', 'g')) and hoat_dong;
  if k.id is null or k.mat_khau <> extensions.crypt(coalesce(p_mat_khau, ''), k.mat_khau) then
    perform pg_sleep(0.8); raise exception 'Sai tên đăng nhập hoặc mật khẩu';
  end if;
  select * into l from public.sp_kh_loai where ma = k.loai;
  the := encode(extensions.gen_random_bytes(32), 'hex');
  delete from public.sp_kh_phien where het_han < now();
  insert into public.sp_kh_phien (the_bam, kh_id, het_han) values (encode(sha256(convert_to(the, 'UTF8')), 'hex'), k.id, now() + interval '90 days');
  update public.sp_kh_tk set dang_nhap_luc = now(), so_lan_dn = so_lan_dn + 1 where id = k.id;
  return json_build_object('the', the, 'ten', k.ten, 'ten_dn', k.ten_dn, 'loai', l.ma, 'loai_ten', l.ten);
end $$;
create or replace function public.sp_kh_dang_xuat() returns void
language sql volatile security definer set search_path = public as $$
  delete from public.sp_kh_phien where the_bam = encode(sha256(convert_to(public.sp_header('x-sp-kh'), 'UTF8')), 'hex');
$$;
create or replace function public.sp_kh_toi() returns json
language sql stable security definer set search_path = public as $$
  select json_build_object('ten', c.ten, 'loai', c.loai, 'loai_ten', c.loai_ten) from public.sp_kh_ctx() c limit 1;
$$;
create or replace function public.sp_kh_doi_mat_khau(p_cu text, p_moi text) returns void
language plpgsql volatile security definer set search_path = public as $$
declare k public.sp_kh_tk;
begin
  select a.* into k from public.sp_kh_tk a join public.sp_kh_ctx() c on c.kh_id = a.id;
  if k.id is null then raise exception 'Hết phiên đăng nhập'; end if;
  if k.mat_khau <> extensions.crypt(coalesce(p_cu, ''), k.mat_khau) then perform pg_sleep(0.8); raise exception 'Mật khẩu cũ không đúng'; end if;
  if length(coalesce(p_moi, '')) < 6 then raise exception 'Mật khẩu mới ít nhất 6 ký tự'; end if;
  update public.sp_kh_tk set mat_khau = extensions.crypt(p_moi, extensions.gen_salt('bf', 10)) where id = k.id;
  delete from public.sp_kh_phien where kh_id = k.id and the_bam <> encode(sha256(convert_to(public.sp_header('x-sp-kh'), 'UTF8')), 'hex');
end $$;
revoke execute on function public.sp_kh_dang_nhap(text, text), public.sp_kh_dang_xuat(), public.sp_kh_toi(), public.sp_kh_doi_mat_khau(text, text) from public;
grant execute on function public.sp_kh_dang_nhap(text, text), public.sp_kh_dang_xuat(), public.sp_kh_toi(), public.sp_kh_doi_mat_khau(text, text) to anon, authenticated;

-- 6) Quản lý tài khoản khách (tab Quản lý → Khách hàng) ─────────────────────────────────────────────
create or replace function public.sp_mk_ngau_nhien() returns text
language sql volatile set search_path = public as $$   -- 8 ký tự, bỏ chữ dễ nhầm (0 O 1 l I)
  select string_agg(substr('abcdefghjkmnpqrstuvwxyz23456789', 1 + (get_byte(b, i) % 31), 1), '')
  from (select extensions.gen_random_bytes(8) as b) x, generate_series(0, 7) i;
$$;
create or replace function public.sp_kh_tk_ds() returns table (id bigint, ten_dn text, ten text, sdt text, loai text, hoat_dong boolean, ghi_chu text,
  tao_luc timestamptz, tao_boi text, dang_nhap_luc timestamptz, so_lan_dn int)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.sp_sua_duoc() then raise exception 'Cần tài khoản quản lý'; end if;
  return query select k.id, k.ten_dn, k.ten, k.sdt, k.loai, k.hoat_dong, k.ghi_chu, k.tao_luc, k.tao_boi, k.dang_nhap_luc, k.so_lan_dn
    from public.sp_kh_tk k order by k.tao_luc desc;
end $$;
-- tạo (p không có id) -> trả {id, mat_khau} (mật khẩu ngẫu nhiên, chỉ hiện 1 lần) · sửa (có id): ten, sdt, loai, hoat_dong, ghi_chu
create or replace function public.sp_kh_tk_luu(p jsonb) returns json
language plpgsql volatile security definer set search_path = public as $$
declare v_id bigint := nullif(p ->> 'id', '')::bigint; mk text; dn text; ai text;
begin
  if not public.sp_sua_duoc() then raise exception 'Cần tài khoản quản lý'; end if;
  ai := coalesce((select ten from public.sp_tk() limit 1), 'không rõ');
  if p ? 'loai' and not exists (select 1 from public.sp_kh_loai where ma = p ->> 'loai') then raise exception 'Nhóm khách không có'; end if;
  if v_id is null then
    dn := lower(regexp_replace(btrim(coalesce(p ->> 'ten_dn', '')), '\s+', '', 'g'));
    if dn !~ '^[a-z0-9._@-]{3,40}$' then raise exception 'Tên đăng nhập 3–40 ký tự: chữ không dấu, số, . _ - @'; end if;
    if nullif(btrim(p ->> 'ten'), '') is null then raise exception 'Thiếu tên khách'; end if;
    if exists (select 1 from public.sp_kh_tk where ten_dn = dn) then raise exception 'Tên đăng nhập % đã có', dn; end if;
    mk := public.sp_mk_ngau_nhien();
    insert into public.sp_kh_tk (ten_dn, ten, sdt, loai, mat_khau, ghi_chu, tao_boi)
    values (dn, btrim(p ->> 'ten'), nullif(btrim(p ->> 'sdt'), ''), coalesce(p ->> 'loai', 'dai_ly'),
            extensions.crypt(mk, extensions.gen_salt('bf', 10)), nullif(btrim(p ->> 'ghi_chu'), ''), ai)
    returning id into v_id;
    return json_build_object('id', v_id, 'ten_dn', dn, 'mat_khau', mk);
  end if;
  update public.sp_kh_tk set
    ten = case when nullif(btrim(p ->> 'ten'), '') is not null then btrim(p ->> 'ten') else ten end,
    sdt = case when p ? 'sdt' then nullif(btrim(p ->> 'sdt'), '') else sdt end,
    loai = coalesce(p ->> 'loai', loai),
    hoat_dong = coalesce((p ->> 'hoat_dong')::boolean, hoat_dong),
    ghi_chu = case when p ? 'ghi_chu' then nullif(btrim(p ->> 'ghi_chu'), '') else ghi_chu end
  where id = v_id;
  if not found then raise exception 'Không có tài khoản %', v_id; end if;
  if (p ->> 'hoat_dong')::boolean is false then delete from public.sp_kh_phien where kh_id = v_id; end if;   -- khoá -> thoát ngay
  return json_build_object('id', v_id);
end $$;
create or replace function public.sp_kh_tk_dat_mk(p_id bigint) returns json
language plpgsql volatile security definer set search_path = public as $$
declare mk text := public.sp_mk_ngau_nhien(); dn text;
begin
  if not public.sp_sua_duoc() then raise exception 'Cần tài khoản quản lý'; end if;
  update public.sp_kh_tk set mat_khau = extensions.crypt(mk, extensions.gen_salt('bf', 10)) where id = p_id returning ten_dn into dn;
  if dn is null then raise exception 'Không có tài khoản %', p_id; end if;
  delete from public.sp_kh_phien where kh_id = p_id;
  return json_build_object('ten_dn', dn, 'mat_khau', mk);
end $$;
-- nhóm khách: ai quản lý cũng xem; sửa (bảng giá, %) chỉ admin
create or replace function public.sp_kh_loai_ds() returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.sp_sua_duoc() then raise exception 'Cần tài khoản quản lý'; end if;
  return json_build_object(
    'loai', (select coalesce(json_agg(l order by l.thu_tu), '[]') from (
              select x.*, (select count(*) from public.sp_kh_tk k where k.loai = x.ma) as so_tk from public.sp_kh_loai x) l),
    'bang_gia', (select coalesce(json_agg(k order by k), '[]') from (select distinct jsonb_object_keys(gia_dl) k from public.sp_hang where not da_xoa) z));
end $$;
create or replace function public.sp_kh_loai_luu(p_ma text, p_bang_gia text, p_le_duoi numeric, p_le_tren numeric) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin sửa nhóm khách'; end if;
  if p_le_duoi < 0 or p_le_duoi > 90 or p_le_tren < 0 or p_le_tren > 300 then raise exception 'Phần trăm không hợp lệ'; end if;
  update public.sp_kh_loai set bang_gia = nullif(btrim(p_bang_gia), ''), le_duoi = p_le_duoi, le_tren = p_le_tren where ma = p_ma;
  if not found then raise exception 'Không có nhóm %', p_ma; end if;
end $$;
revoke execute on function public.sp_mk_ngau_nhien() from public, anon, authenticated;
revoke execute on function public.sp_kh_tk_ds(), public.sp_kh_tk_luu(jsonb), public.sp_kh_tk_dat_mk(bigint), public.sp_kh_loai_ds(),
  public.sp_kh_loai_luu(text, text, numeric, numeric) from public;
grant execute on function public.sp_kh_tk_ds(), public.sp_kh_tk_luu(jsonb), public.sp_kh_tk_dat_mk(bigint), public.sp_kh_loai_ds(),
  public.sp_kh_loai_luu(text, text, numeric, numeric) to anon, authenticated;
