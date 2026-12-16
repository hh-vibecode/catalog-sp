-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Catalog sp_* — 16/12/2026 (anh Hải): THÀNH PHẦN BỘ COMBO cho nhân viên / quản lý. Monsieur Claude. Chạy lại được.
-- Bộ tượng (combo Kiot) = nhiều mã lẻ; số bộ = min(tồn mã lẻ / số lượng) (supabase-schema-sp-combo.sql). Trang cần biết THIẾU tượng nào:
--   · ô sản phẩm bộ đang hết: "Thiếu: Đại Thế Chí"   · trang chi tiết: khung "Thành phần bộ" (tồn từng tượng lẻ theo kho, tượng giới hạn tô đỏ).
-- sp_combo bật RLS không chính sách (chỉ service_role) → đọc qua hàm này. CHỈ nhân viên (mã vào) / quản lý: khách gọi ra 0 dòng (khách không thấy số tồn).
-- ════════════════════════════════════════════════════════════════════════════════════════════════
create or replace function public.sp_combo_tp(p_mau_ids bigint[])
returns table(mau_id bigint, hang_id bigint, tp_id bigint, sl numeric, tp_ma text, tp_ten text, tp_ten_day text, tp_mau_id bigint,
              tp_ton jsonb, tp_ton_tong numeric, tp_dang_ban boolean)
language sql stable security definer set search_path = public as $$
  select h.mau_id, h.id, x.tp_id, x.sl, t.ma, t.ten, t.ten_day, t.mau_id, t.ton, t.ton_tong, t.dang_ban and not t.da_xoa
  from public.sp_hang h
  join public.sp_combo x on x.hang_id = h.id
  join public.sp_hang t on t.id = x.tp_id
  where public.sp_duoc_xem()
    and h.mau_id = any (p_mau_ids[1:100]) and h.loai = 1 and h.dang_ban and not h.da_xoa
  order by h.mau_id, h.id, x.tp_id;
$$;
revoke all on function public.sp_combo_tp(bigint[]) from public;
grant execute on function public.sp_combo_tp(bigint[]) to anon, authenticated;
