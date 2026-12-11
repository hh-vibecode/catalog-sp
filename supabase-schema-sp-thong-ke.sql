-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- App CATALOG — THỐNG KÊ TRUY CẬP THEO TÀI KHOẢN + VẤN ĐỀ. Anh Hải giao 11/12/2026: "đo lường lượng truy cập và vấn đề các thứ trong phần cài đặt,
-- chỉ tk admin thấy" · "xem lượng truy cập từ tk gì là được" · "người chưa đăng nhập thì không cần để ý". Monsieur Claude
-- • CHỈ ghi người CÓ đăng nhập: tài khoản khách (x-sp-kh) · tài khoản quản lý (x-sp-the) · nhân viên vào bằng mã chung (x-sp-mk — không biết
--   là ai, gộp 1 dòng "Nhân viên (mã chung)", đếm số máy). Ai gọi do CSDL tự xác định theo header, trang KHÔNG tự khai. Không đăng nhập -> không ghi.
-- • Sự kiện (sp_luot.loai): vao (mở app) · xem (mở 1 sản phẩm) · tim (tìm, kèm số kết quả) · loi (lỗi trang / lỗi gọi dữ liệu)
--   · chep_link / chia_se / tai_anh / chep_anh / chep_tt (nhân viên gửi khách). `may` = mã ngẫu nhiên của trình duyệt (đếm số máy), không phải thông tin cá nhân.
-- • Xem: sp_thong_ke(p_ngay) + sp_thong_ke_tk(...) — chỉ admin (sp_quan_tri). Giữ 365 ngày (lịch pg_cron sp-don-luot).
-- Chạy SAU supabase-schema-sp-khach-tk.sql. Chạy lại được.
-- ════════════════════════════════════════════════════════════════════════════════════════════════

create table if not exists public.sp_luot (
  id bigserial primary key, luc timestamptz not null default now(), loai text not null,
  ai_loai text not null check (ai_loai in ('kh', 'ql', 'nv')), ai_id bigint,       -- kh = sp_kh_tk.id · ql = sp_tai_khoan.id · nv = null (mã chung)
  mau_id bigint, q text, so int, may text);
create index if not exists sp_luot_luc on public.sp_luot (luc);
create index if not exists sp_luot_ai on public.sp_luot (ai_loai, ai_id, luc);
alter table public.sp_luot enable row level security;
revoke all on public.sp_luot from anon, authenticated, public;
grant all on public.sp_luot to service_role;
grant usage, select on sequence public.sp_luot_id_seq to service_role;

-- ghi lô sự kiện (≤ 30 / lần) — trang gửi gộp 5 giây / lần
create or replace function public.sp_ghi_luot(p jsonb) returns int
language plpgsql volatile security definer set search_path = public as $$
declare v_loai text; v_id bigint; n int;
begin
  if jsonb_typeof(p) is distinct from 'array' or jsonb_array_length(p) = 0 then return 0; end if;
  select 'ql', t.id into v_loai, v_id from public.sp_tk() t limit 1;
  if v_loai is null and exists (select 1 from public.sp_moc where khoa = 'mk_xem' and public.sp_header('x-sp-mk') <> ''
                                and gia_tri = encode(sha256(convert_to(public.sp_header('x-sp-mk'), 'UTF8')), 'hex')) then v_loai := 'nv'; end if;
  if v_loai is null then select 'kh', c.kh_id into v_loai, v_id from public.sp_kh_ctx() c limit 1; end if;
  if v_loai is null then return 0; end if;   -- chưa đăng nhập: không ghi (anh dặn 11/12)
  insert into public.sp_luot (loai, ai_loai, ai_id, mau_id, q, so, may)
  select e ->> 'loai', v_loai, v_id,
         case when (e ->> 'mau_id') ~ '^\d{1,18}$' then (e ->> 'mau_id')::bigint end,
         left(nullif(btrim(e ->> 'q'), ''), 160),
         case when (e ->> 'so') ~ '^\d{1,9}$' then (e ->> 'so')::int end,
         left(e ->> 'may', 24)
  from (select value as e from jsonb_array_elements(p) limit 30) x
  where e ->> 'loai' in ('vao', 'xem', 'tim', 'loi', 'chep_link', 'chia_se', 'tai_anh', 'chep_anh', 'chep_tt');
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.sp_ghi_luot(jsonb) from public;
grant execute on function public.sp_ghi_luot(jsonb) to anon, authenticated;

-- mốc đầu kỳ theo GIỜ VN: p_ngay = 1 -> từ 0h hôm nay (VN)
create or replace function public.sp_tu_ngay(p_ngay int) returns timestamptz
language sql stable as $$
  select (date_trunc('day', now() at time zone 'Asia/Ho_Chi_Minh') - (greatest(p_ngay, 1) - 1) * interval '1 day') at time zone 'Asia/Ho_Chi_Minh';
$$;

create or replace function public.sp_thong_ke(p_ngay int default 7) returns json
language plpgsql stable security definer set search_path = public as $$
declare tu timestamptz := public.sp_tu_ngay(p_ngay); kq json;
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin xem thống kê'; end if;
  with l as (select * from public.sp_luot where luc >= tu),
  tk as (
    select a.ai_loai, a.ai_id,
      coalesce(k.ten, t.ten, 'Nhân viên (mã vào chung)') as ten,
      coalesce(k.ten_dn, t.ten_dn) as ten_dn,
      case a.ai_loai when 'kh' then coalesce(lo.ten, 'Khách') when 'ql' then case t.vai_tro when 'admin' then 'Admin' else 'Quản lý' end else 'Nhân viên' end as nhom,
      count(*) filter (where a.loai = 'vao') as so_vao, count(*) filter (where a.loai = 'xem') as so_xem,
      count(distinct a.mau_id) filter (where a.loai = 'xem') as so_sp, count(*) filter (where a.loai = 'tim') as so_tim,
      count(*) filter (where a.loai in ('chep_link', 'chia_se', 'tai_anh', 'chep_anh', 'chep_tt')) as so_gui,
      count(distinct a.may) as so_may, max(a.luc) as lan_cuoi, coalesce(k.hoat_dong, true) as hoat_dong
    from l a
    left join public.sp_kh_tk k on a.ai_loai = 'kh' and k.id = a.ai_id left join public.sp_kh_loai lo on lo.ma = k.loai
    left join public.sp_tai_khoan t on a.ai_loai = 'ql' and t.id = a.ai_id
    group by a.ai_loai, a.ai_id, k.ten, t.ten, k.ten_dn, t.ten_dn, lo.ten, t.vai_tro, k.hoat_dong
    union all   -- tài khoản khách đã cấp mà chưa vào trong kỳ
    select 'kh', k.id, k.ten, k.ten_dn, lo.ten, 0, 0, 0, 0, 0, 0, null, k.hoat_dong
    from public.sp_kh_tk k join public.sp_kh_loai lo on lo.ma = k.loai
    where k.hoat_dong and not exists (select 1 from l where l.ai_loai = 'kh' and l.ai_id = k.id))
  select json_build_object(
    'tu', tu,
    'tk', (select coalesce(json_agg(tk order by (tk.ai_loai = 'kh') desc, tk.so_vao + tk.so_xem desc, tk.ten), '[]') from tk),
    'so_tk_kh', (select count(*) from public.sp_kh_tk where hoat_dong),
    'top_sp', (select coalesce(json_agg(x order by x.so_xem desc), '[]') from (
        select l.mau_id, m.ten, m.ma, count(*) as so_xem, count(*) filter (where l.ai_loai = 'kh') as so_kh,
               count(distinct (l.ai_loai, l.ai_id)) filter (where l.ai_loai = 'kh') as so_khach
        from l left join public.sp_mau m on m.mau_id = l.mau_id
        where l.loai = 'xem' and l.mau_id is not null group by l.mau_id, m.ten, m.ma order by count(*) desc limit 20) x),
    'tim_rong', (select coalesce(json_agg(x order by x.so desc), '[]') from (
        select lower(q) as q, count(*) as so, max(luc) as cuoi, count(*) filter (where ai_loai = 'kh') as so_kh
        from l where loai = 'tim' and so = 0 and q is not null group by lower(q) order by count(*) desc limit 20) x),
    'loi', (select coalesce(json_agg(x order by x.cuoi desc), '[]') from (
        select q, count(*) as so, max(luc) as cuoi, count(distinct may) as so_may
        from l where loai = 'loi' group by q order by max(luc) desc limit 20) x),
    'dong_bo', (select coalesce(json_agg(x order by x.bat_dau desc), '[]') from (
        select bat_dau, kieu, trang_thai, loi from public.sp_dong_bo
        where bat_dau >= tu and (trang_thai = 'loi' or loi is not null) order by id desc limit 20) x)
  ) into kq;
  return kq;
end $$;

-- 1 tài khoản: sản phẩm đã xem + từ khoá đã tìm trong kỳ
create or replace function public.sp_thong_ke_tk(p_ai_loai text, p_ai_id bigint, p_ngay int default 7) returns json
language plpgsql stable security definer set search_path = public as $$
declare tu timestamptz := public.sp_tu_ngay(p_ngay); kq json;
begin
  if not public.sp_quan_tri() then raise exception 'Chỉ admin xem thống kê'; end if;
  with l as (select * from public.sp_luot where luc >= tu and ai_loai = p_ai_loai and ai_id is not distinct from p_ai_id)
  select json_build_object(
    'sp', (select coalesce(json_agg(x order by x.so desc, x.cuoi desc), '[]') from (
        select l.mau_id, m.ten, m.ma, count(*) as so, max(l.luc) as cuoi from l left join public.sp_mau m on m.mau_id = l.mau_id
        where l.loai = 'xem' and l.mau_id is not null group by l.mau_id, m.ten, m.ma order by count(*) desc, max(l.luc) desc limit 30) x),
    'tim', (select coalesce(json_agg(x order by x.cuoi desc), '[]') from (
        select q, max(so) as so, count(*) as lan, max(luc) as cuoi from l where loai = 'tim' and q is not null
        group by q order by max(luc) desc limit 20) x)
  ) into kq;
  return kq;
end $$;
revoke execute on function public.sp_thong_ke(int), public.sp_thong_ke_tk(text, bigint, int) from public;
grant execute on function public.sp_thong_ke(int), public.sp_thong_ke_tk(text, bigint, int) to anon, authenticated;

-- dọn sự kiện quá 365 ngày: 19:20 UTC = 2h20 VN hằng đêm (sau lượt quét toàn bộ 2h10)
select cron.unschedule('sp-don-luot') where exists (select 1 from cron.job where jobname = 'sp-don-luot');
select cron.schedule('sp-don-luot', '20 19 * * *', $c$delete from public.sp_luot where luc < now() - interval '365 days'$c$);
