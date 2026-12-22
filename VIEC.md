# SỔ VIỆC — App Catalog sản phẩm

> Đầu phiên đọc sổ này. Xong việc thì xoá khỏi ĐANG NỢ + 1 dòng NHẬT KÝ. Ghi sổ + commit NGAY TRONG PHIÊN.
> Tạo 10/12/2026 bởi phiên MKT/Sale (Monsieur Claude) — anh giao: "tạo folder vs các thứ note lại, bày ra cho luồng khác làm".
> Phiên MKT lỡ làm hơi quá (đã dựng CSDL + đồng bộ chạy thật + bản nháp giao diện) — xem mục 2 để biết cái gì ĐANG CHẠY THẬT.

## 1. YÊU CẦU GỐC (anh Hải, 10/12/2026)
"Tạo 1 repo nữa, xây lại tính năng web bán hàng của Kiot, vì Kiot thiếu nhiều tính năng nên muốn làm riêng.
Bao gồm phần quản lý và giao diện web (dữ liệu nguồn lấy từ hàng hoá của Kiot) — lược bỏ mấy cái không cần thiết,
tập trung vào làm sao dùng được như 1 catalog cho Sale: xem sản phẩm, kiểm tra sản phẩm, lấy ảnh gửi khách và kiểm tồn."
- Ảnh anh gửi: trang quản lý "Bán online > Website của tôi" của Kiot (Website / Thiết lập đồng bộ / Thiết lập chung: hiển thị, tên miền, SEO,
  popup, Bộ Công Thương, điều hướng / Trang trí cửa hàng: giao diện, kho giao diện, kho hình ảnh, banner / Hàng hoá: danh sách hàng hoá,
  nhóm hàng, danh mục nổi bật / Bài viết). Web hiện tại: https://sieuthidotho285.web-store.online/ (giao diện Bolt).
- Anh dặn: để thư mục NGOÀI Desktop → `D:\catalog-sp`.
- **Yêu cầu bổ sung 10/12 chiều** (anh chuyển ảnh chat của đội Sale, "xử lý luôn phần này"): web Kiot có 2 hạn chế —
  (1) chỉ lấy tồn 1 cơ sở, không phải tổng 3 cơ sở; (2) đã ẩn hết sản phẩm không chủ đạo nhưng Kiot cập nhật là hiện lại full danh sách,
  hàng mới cũng tự hiện. Cần web để Sale gửi khách sỉ / lẻ, KHÁCH TỰ XEM hết thông số, hình ảnh, mô tả từng sản phẩm (mô tả + ảnh đã gắn trên Kiot).

## 2. ĐÃ LÀM (10/12/2026) — trạng thái từng phần
| Phần | Trạng thái | Ghi chú |
|---|---|---|
| Thư mục + git (nhánh main) | xong | Repo **hh-vibecode/catalog-sp** (public) + Pages https://hh-vibecode.github.io/catalog-sp/ (tạo 10/12 ~15:00). Có 2 bản thư mục `D:\catalog-sp` và `Desktop\catalog-sp` — xem mục 5 |
| `sp-keys.local.txt` | xong | ghép từ vh-keys (SUPABASE_ACCESS_TOKEN, GITHUB_TOKEN) + khoá Kiot của mkt-sale-app + SP_CRON_KEY ngẫu nhiên |
| CSDL `supabase-schema-sp.sql` | **ĐÃ CHẠY trên Supabase** | bảng sp_chi_nhanh, sp_nhom, sp_hang, sp_gia_von, sp_mau, sp_tuy_chinh, sp_dong_bo, sp_moc; view sp_mau_v; hàm (mục 3) |
| Secrets Supabase `SP_KIOT_CLIENT_ID / SECRET / RETAILER`, `SP_CRON_KEY` | **ĐÃ ĐẨY** | khoá Kiot là khoá chung của shop: đổi khoá Kiot thì đổi cả ở đây |
| Edge Function `sp-dong-bo` | **ĐÃ DEPLOY** | `supabase/functions/sp-dong-bo/index.ts` |
| pg_cron `sp-dong-bo-2h` (phút 8 giờ UTC chẵn = 7h08, 9h08 … VN; anh chốt 2 tiếng / lần 10/12) + `sp-dong-bo-dem` (19:10 UTC = 2h10 VN, quét toàn bộ) | **ĐANG CHẠY** | muốn dừng: `select cron.unschedule('sp-dong-bo-2h'); select cron.unschedule('sp-dong-bo-dem');` |
| Quét toàn bộ lần đầu | xong 10/12 ~14:45 VN | 35 giây: 7.718 mã hàng → 3.811 sản phẩm (gộp biến thể); 2.809 đang KD, 2.428 có ảnh, 1.844 còn hàng; 85 nhóm, 3 chi nhánh; sp_hang ~8 MB |
| `index.html` (giao diện catalog + quản lý) | **ĐÃ LÊN WEB (v2)**, chạy thử bằng dữ liệu thật + phiên giả | CHƯA kiểm: đăng nhập tài khoản thật, Sao chép ảnh vào clipboard, Chia sẻ trên điện thoại thật (mục 4) |
| Đăng ký tiền tố `sp_` vào QUY-UOC-DUNG-CHUNG-SUPABASE.md (repo mkt-sale-app) | xong (phiên MKT commit) | |
| NCC từ phiếu nhập Kiot `supabase-schema-sp-ncc.sql` | **ĐÃ CHẠY** 11/12 | quét lần đầu 7.595 phiếu / 71 giây → 3.591 cặp sp×NCC; 2.144 / 2.809 sp đang KD có NCC |
| Tài khoản khách + giá theo nhóm `supabase-schema-sp-khach-tk.sql` | **ĐÃ CHẠY** 11/12 | view sp_kh_* đã đổi: khách chưa đăng nhập KHÔNG còn thấy giá |
| `index.html` v8 | **ĐÃ LÊN WEB** 11/12 | 9 yêu cầu của chị (mục 5b 11/12) |
| Lưu lượng + nhật ký `supabase-schema-sp-thong-ke.sql`, `supabase-schema-sp-nhat-ky.sql` | **ĐÃ CHẠY** 11/12 | đăng nhập sai giờ TRẢ `{loi}` (không báo lỗi HTTP) — trang cũ v8 cần F5 lên v9 |
| `index.html` v9 | **ĐÃ LÊN WEB** 11/12 | trang Quản lý mới (tab ngang, khung), Lưu lượng, Nhật ký & cảnh báo |
| Ảnh / video Drive trỏ link `supabase-schema-sp-drive.sql` + Edge `quetDrive` + index.html v10 | **ĐÃ CHẠY / LÊN WEB** 11/12 ~16:15 | 381 thư mục → 5.412 ảnh + 5 video (380 công khai, 1 thư mục đã xoá 404) |
| Trang "Phương án catalog khách và đại lý" | đăng 11/12, riêng tư | https://claude.ai/artifact/TiPMSutw8LhtXKeQzcFcGQ — anh chia sẻ cho chị nếu muốn |
| Bỏ hàng ngừng KD khỏi catalog `supabase-schema-sp-ngung.sql` + index.html v11 | **ĐÃ CHẠY / LÊN WEB** 11/12 ~16:40 | còn 2.809 sp; 1.002 sp ngừng KD hẳn + mẫu ngừng KD của 180 sp không còn hiện |
| NCC chỉ admin `supabase-schema-sp-ncc-admin.sql` + index.html v12 (bỏ "Khách đặt") | **ĐÃ CHẠY / LÊN WEB** 11/12 ~17:15 | |
| index.html v13: trang chi tiết 1 kiểu cho mọi sản phẩm | **ĐÃ LÊN WEB** 11/12 ~17:20 | |
| index.html v14: lọc Tình trạng (dropdown) + ô NCC gõ để tìm | **ĐÃ LÊN WEB** 11/12 ~17:45 | |
| Còn hàng = tồn > 0 mọi chế độ `supabase-schema-sp-con-hang.sql` + index.html v16 | **ĐÃ CHẠY / LÊN WEB** 14/12 ~13:10 | bản mới nhất của view `sp_kh_mau`, `sp_kh_hang` |
| Tồn combo theo mã lẻ `supabase-schema-sp-combo.sql` + Edge `dongBoCombo` | **ĐÃ CHẠY / DEPLOY** 14/12 ~13:05 | bản mới nhất của `sp_cap_nhat_ton` |
| Lọc Chất liệu / Kích thước `supabase-schema-sp-loc-tt.sql` + index.html v18 | **ĐÃ CHẠY / LÊN WEB** 15/12 ~09:30 | bản mới nhất của `sp_lam_moi_mau`, view `sp_mau_v`, `sp_kh_mau` |
| Nhóm + sản phẩm tự thêm, khung ảnh ngang `supabase-schema-sp-rieng.sql` + index.html v19 | **ĐÃ CHẠY / LÊN WEB** 15/12 ~10:50 | bản mới nhất của `sp_lam_moi_mau`, `sp_tu_an_hang_moi`, `sp_luu_tuy_chinh`, `sp_luu_nhieu`, view `sp_mau_v`, `sp_kh_mau` |
| Kéo thả sắp xếp nhóm + Xem như `supabase-schema-sp-xem-nhu.sql` + Edge + index.html v21 | **ĐÃ CHẠY / DEPLOY / LÊN WEB** 16/12 ~17:15 | bản mới nhất của `sp_tk`, `sp_kh_ctx`, `sp_doi_mat_khau`, `sp_ghi_luot`, view `sp_kh_nhom` |
| Thành phần bộ combo `supabase-schema-sp-combo-tp.sql` + index.html v22 | **ĐÃ CHẠY / LÊN WEB** 16/12 ~17:50 | hàm `sp_combo_tp` (chỉ đọc) |
| Khách không thấy số tồn, giá lẻ + sỉ cho nhân viên, lọc kích thước theo nhóm `supabase-schema-sp-si-ton-kt.sql` + index.html v23 | **ĐÃ CHẠY / LÊN WEB** 17/12 ~09:00 | bản mới nhất của view `sp_mau_v`, `sp_kh_mau`, `sp_kh_hang`; hàm `sp_dem_tt_nhom`, `sp_kh_dem_tt_nhom` |
| Chỉ nhân viên thấy + lọc khoảng giá `supabase-schema-sp-chi-nv-gia.sql` + index.html v37 | **ĐÃ CHẠY / LÊN WEB** 19/12 ~12:25 | bản mới nhất của view `sp_mau_v`, `sp_kh_mau`, `sp_kh_nhom`; hàm `sp_lam_moi_mau` |
| Ẩn = chỉ ẩn với khách (bỏ "Chỉ NV") `supabase-schema-sp-an-khach.sql` + index.html v38 (+ tự cắt ảnh vuông khi tải lên) | **ĐÃ CHẠY / LÊN WEB** 19/12 ~16:30 | bản mới nhất của `sp_dem_nhom`, `sp_dem_tt`, `sp_dem_tt_nhom`, `sp_luu_tuy_chinh`, `sp_luu_nhieu`, `sp_luu_nhom`, `sp_luu_nhom_khach` |
| Tải nhanh + chịu được lúc máy chủ bận: index.html v39 + `supabase-schema-sp-toc-do.sql` | **ĐÃ CHẠY / LÊN WEB** 22/12 ~15:55 | bản mới nhất của `sp_dem_nhom`, `sp_dem_tt_nhom` |

## 3. THIẾT KẾ ĐANG CÓ
**Dữ liệu Kiot (đo 10/12):** 7.718 mã hàng; 3.898 mã là biến thể (`masterProductId` → hàng cha), thuộc tính KÍCH THƯỚC / CHẤT LIỆU; có sản phẩm
tới 152 biến thể. 6.429 mã có ảnh (14.008 ảnh). Tồn theo 3 chi nhánh: Đồ thờ Hiền Thủy (1304441), Đồ Thờ Chánh Tâm (1000000112),
Tổng kho sỉ Shidai (1000000174) — mỗi chi nhánh có onHand + reserved (khách đặt). Giá: basePrice + 2 bảng giá
"Bảng giá đại lí chung" / "Bảng giá đại lí chiến lược". Giá vốn (cost) trong inventories. Loại: 1 combo, 2 hàng thường, 3 dịch vụ (bỏ 3).
`products?lastModifiedFrom=` (giờ VN, không múi) + `productOnHands?lastModifiedFrom=` + `includeRemoveIds=true` → kéo phần mới được.
1 trang 100 mã ~0,8 giây. Ảnh CDN Kiot: CORS mở (`Access-Control-Allow-Origin: *`) → trang tải / sao chép / chia sẻ ảnh được;
KHÔNG có bản thu nhỏ (~270 KB / ảnh).

**Bảng (`supabase-schema-sp.sql`):**
- `sp_hang` 1 dòng / mã Kiot: ma, ten, ten_day, mau_id (= masterProductId hoặc id), nhom_id, gia, gia_dl jsonb {tên bảng giá: giá}, thuoc_tinh [{k,v}],
  anh [url], mo_ta (HTML Kiot), ton {"<id cn>": {t, d}}, ton_tong, dat_tong, dang_ban, tim (chữ thường không dấu để tìm), sua_kiot, da_xoa, cap_nhat.
- `sp_gia_von` riêng — RLS chỉ `la_quan_tri()` đọc.
- `sp_mau` 1 dòng / sản phẩm (gộp biến thể), dựng lại bằng `sp_lam_moi_mau()` sau mỗi lượt đồng bộ có thay đổi. `ton_cn` khoá dạng `"c<id cn>"`
  (tiền tố c vì PostgREST hiểu khoá toàn số là chỉ số mảng — lọc `ton_cn->c1304441=gt.0`, đã thử bằng SQL ra đúng).
- `sp_tuy_chinh` (mau_id): an, noi_bat, ghi_chu (nội bộ Sale), mo_ta (gửi khách), anh_bia, anh_an, sua_boi, sua_luc. Ghi qua `sp_luu_tuy_chinh(mau_id, jsonb)`.
  (Từ v7 giao diện chỉ dùng an / noi_bat / cho_duyet; ghi_chu, mo_ta, anh_bia, anh_an bỏ khỏi giao diện — cột còn, đang trống.)
- `sp_nhom` (cây nhóm Kiot, duong = id từ gốc, cột `an` = ẩn cả nhóm) — ghi `an` qua `sp_luu_nhom(id, an)`.
- `sp_dong_bo` nhật ký lượt chạy; `sp_moc` mốc (`kiot_sua_tu`, `nhom_luc`) chỉ service_role.
- View `sp_mau_v` (security_invoker) = sp_mau + tuỳ chỉnh + cờ nhom_an. RPC `sp_dem_nhom(p_ca_ngung)` đếm theo nhóm.
- Quyền (từ 10/12 chiều, `supabase-schema-sp-xem.sql`): role anon ĐỌC sp_* khi `sp_duoc_xem()` = đúng MÃ VÀO (header `x-sp-mk`, so băm
  sp_moc 'mk_xem') hoặc thẻ phiên Catalog hợp lệ (header `x-sp-the`). Sai mã -> 0 dòng. Giá vốn = `sp_quan_tri()` (admin Catalog).
  Sửa = `sp_sua_duoc()` = tài khoản Catalog vai trò admin / sua (hoặc `la_quan_tri()` cũ). sp_moc, sp_tai_khoan, sp_phien chỉ service_role.
  (Chính sách đọc cũ cho authenticated vẫn còn, vô hại — app không dùng thẻ Supabase Auth nữa.)

**Edge `sp-dong-bo`** (verify_jwt tắt, tự kiểm): `x-sp-cron` = SP_CRON_KEY (lịch) · `x-sp-the` tài khoản Catalog ('moi', 'ids'; admin thêm 'full')
· `x-sp-mk` mã vào (chỉ 'ids' = Kiểm tồn ngay).
`{kieu:'moi'}` phần sửa từ mốc (lùi 20 phút) + tồn đổi + mã xoá; người bấm tay giãn 60 giây. `{kieu:'full'}` chỉ quản trị: 30 trang / lượt rồi tự gọi
lượt sau (EdgeRuntime.waitUntil), lượt cuối `sp_danh_dau_xoa` (chỉ khi chạm ≥ 95% mã). `{kieu:'ids', ids}` "Kiểm tồn ngay" ≤ 40 mã, trả tồn mới.

**Vào app (anh chốt 10/12):** nhân sự nhập MÃ VÀO chung 1 lần (lưu localStorage `spMk`). Sửa / quản lý: nút "Đăng nhập quản lý" →
tài khoản RIÊNG của Catalog (`sp_tai_khoan`, bcrypt; `sp_dang_nhap()` cấp thẻ ngẫu nhiên 30 ngày, CSDL chỉ lưu băm ở `sp_phien`; localStorage `spThe`).
KHÔNG dùng tài khoản app MKT / Edge `dang-nhap` nữa. Không tạo user Supabase Auth (project dùng chung: user Auth đọc được bảng app khác).
Mã vào + mật khẩu KHÔNG ghi ở repo (public): nằm ở `sp-keys.local.txt` máy anh (`SP_MA_VAO`, `SP_MK_<TÊN ĐN>`).
- Đổi mã vào: sửa `SP_MA_VAO` trong sp-keys rồi `scripts/tai-khoan.js ma-vao` (máy đang dùng mã cũ tự bị đẩy ra màn nhập mã).
- Tạo / đặt lại tài khoản: `scripts/tai-khoan.js tao <ten_dn> "<Tên>" <admin|sua>` (sinh mật khẩu ngẫu nhiên vào sp-keys). (Không còn chỗ tự đổi mật khẩu trên trang — anh bỏ 17/12.)
- Tài khoản đang có: `hoanghai` (Hoàng Hải, admin) · `admin` (Admin, admin — anh nhờ tạo 17/12; mật khẩu ở `tai-khoan-admin.local.txt` trên máy Mac của anh, gitignore).

**3 chế độ trang:** KHÁCH (không mã: view `sp_kh_mau` / `sp_kh_hang` / `sp_kh_nhom` + rpc `sp_kh_dem`, file `supabase-schema-sp-khach.sql`)
· NHÂN VIÊN (mã vào: đủ tồn, giá ĐL, kiểm tồn, "Chép link cho khách xem") · QUẢN LÝ (tài khoản: sửa, Chọn nhiều → Ẩn / Hiện / Nổi bật
hàng loạt qua `sp_luu_nhieu`, lọc "Hàng mới chờ duyệt", ô "Tự ẩn hàng mới" = sp_moc 'an_hang_moi' + `sp_tu_an_hang_moi()` Edge gọi sau
mỗi lần dựng sp_mau; cột `sp_tuy_chinh.cho_duyet`).
**Khách có tài khoản (11/12, `supabase-schema-sp-khach-tk.sql`):** bảng `sp_kh_loai` (nhóm: dai_ly / dai_ly_cl / ctv → `bang_gia` = tên bảng giá Kiot,
`le_duoi` / `le_tren` % khoảng giá lẻ khuyến nghị), `sp_kh_tk` (bcrypt), `sp_kh_phien` (băm thẻ, 90 ngày), header **`x-sp-kh`**. View sp_kh_mau / sp_kh_hang
tự che cột theo thẻ (`sp_kh_ctx()`): chưa đăng nhập → gia_min / gia_max / gia / le_* / ton_kb = null; có tài khoản → giá nhóm mình (sp_mau.gia_bang
{bảng giá: [min,max]}), khoảng giá lẻ (`sp_tron`: < 20.000đ tròn trăm, còn lại tròn nghìn), tồn tổng (không trừ khách đặt, 14/12). Thẻ khách KHÔNG đọc được bảng gốc
(đã thử). Quản lý (admin / sua) cấp / khoá / đặt lại mật khẩu (`sp_kh_tk_luu`, `sp_kh_tk_dat_mk`, mật khẩu ngẫu nhiên 8 ký tự hiện 1 lần);
nhóm (bảng giá, %) chỉ admin (`sp_kh_loai_luu`). Khách bấm tên mình ở thanh trên để xem tài khoản (không còn tự đổi mật khẩu — anh bỏ 17/12; quên thì quản lý đặt lại).
**NCC (11/12, `supabase-schema-sp-ncc.sql`):** hàng hoá Kiot KHÔNG có trường NCC → lấy từ phiếu nhập (`purchaseorders`, trạng thái 3 đã nhập,
4 huỷ = bỏ, 1 tạm = tính). `sp_ncc`, `sp_nhap` (phiếu × mã, có giá nhập, chỉ service_role), `sp_mau_ncc` (dựng bằng `sp_lam_moi_ncc()`),
view sp_mau_v thêm `ncc_ids` (RLS: từ 11/12 chiều CHỈ ADMIN thấy — `supabase-schema-sp-ncc-admin.sql`, còn lại ra rỗng) + `co_the_ban`. Edge: `{kieu:'ncc'}` quét toàn bộ phiếu (30 trang / lượt,
tự nối; tự chạy sau lượt 'full' đêm); lượt 'moi' lấy phiếu / NCC sửa từ mốc (lỗi phần này chỉ ghi vào cột loi, không hỏng lượt hàng).
**Drive (11/12 chiều, `supabase-schema-sp-drive.sql`) — TRỎ LINK như ảnh Kiot, KHÔNG chép file (anh chốt):** anh đã mở các thư mục "Bất kỳ ai có đường liên kết".
Edge `quetDrive` đọc `embeddedfolderview?id=` (không khoá) → `sp_drive_tep` (thu_muc gốc, mã file, tên, loai anh / video, thu_tu) qua `sp_drive_ghi`; lượt 'moi' quét ≤ 120
thư mục quá 20 tiếng (40 giây), `goi.js drive 0` quét hết (~70 giây). Lấy cả cây ≤ 2 tầng con, BỎ thư mục tên có "nhầm" / "xóa", gộp file trùng tên CÙNG LOẠI
(bỏ "Bản sao của" + đuôi; 238 thư mục "Đã nén" = bản trùng; ~780 ảnh up 2 lần cùng tên). Trang: ảnh Drive nối sau ảnh Kiot của mẫu trong dải ảnh
(`https://lh3.googleusercontent.com/d/<id>=w1280`, ảnh nhỏ =w280; CORS * nên Sao chép / Tải / Chia sẻ chạy; HEIF Google tự đổi JPEG), thư mục gắn ở mẫu
đang chọn ưu tiên; khối Video: ảnh bìa lh3, bấm mới nhúng `drive.google.com/file/d/<id>/preview`. Mô tả: ẩn mọi link Drive + nhãn "Link ảnh:" (Kiot giữ nguyên).
Thư mục không mở được (riêng tư / 404): chỉ nhân viên thấy badge + nút mở.
**Lưu lượng (11/12, `supabase-schema-sp-thong-ke.sql`):** `sp_luot` 1 dòng / việc (vao, xem, tim, chep_anh, tai_anh, chia_se, chep_tt, chep_link,
loi = lỗi trang) · ai_loai kh / nv / ql / an (khách chưa đăng nhập: CHỈ đếm vao + xem, không lưu từ khoá) · may = mã máy ngẫu nhiên localStorage `spMay`.
Trang gom lô 5 giây gửi `sp_ghi_luot`. `sp_thong_ke(ngày)` (chỉ admin): theo loại người xem (khách thường / từng nhóm khách / nhân sự / quản lý),
theo tài khoản (bấm dòng → SP đã xem, từ đã tìm), SP xem nhiều, tìm không ra. Giữ 365 ngày (lịch `sp-don-luot` 19:20 UTC = 2h20 VN).
**Nhật ký & cảnh báo (11/12, `supabase-schema-sp-nhat-ky.sql`):** `sp_nhat_ky` (nguon nguoi / kiot / he_thong, muc thuong / chu_y / nguy), giữ 730 ngày.
Ghi trong các hàm sửa (ẩn / hiện / nổi bật, hàng loạt — ≥ 50 sp = chú ý, nhóm — nhóm ≥ 100 sp = chú ý, tắt tự ẩn hàng mới = chú ý, nhóm khách / đổi bảng giá = NGUY,
tài khoản khách, mật khẩu, đăng nhập quản lý). Đăng nhập sai (quản lý + khách) ghi lại, chậm 0,8 giây; 10 lần / 15 phút cùng tên → tạm khoá 15 phút + dòng NGUY.
Trigger `sp_hang_theo_doi` trên sp_hang ghi thay đổi từ Kiot: giá (lệch ≥ 30% / về 0 = chú ý), giá ĐL (mất = chú ý), tên, bớt ảnh (về 0 = chú ý), ngừng bán, mô tả, xoá mã.
`sp_nhat_ky_xem(ngày)` (chỉ admin) + luật tự phát hiện: 1 tài khoản khách ≥ 4 máy, khách xem ≥ 150 sp / ngày (nghi chép dữ liệu), lỗi trang lặp ≥ 3 lần.
**Tồn:** mỗi lượt (2 tiếng / lần) quét LẠI TOÀN BỘ productOnHands (78 trang, ~9 giây) — vì bán / trả / chuyển kho KHÔNG đổi modifiedDate trên Kiot.
**Combo (14/12, `supabase-schema-sp-combo.sql`):** Kiot trả onHand = 0 cho combo (loai 1, ~272 mã). Mỗi lượt 'moi' / 'full' lấy công thức (`products?productType=1&includeMaterial=true`
→ `productFormulas`) vào `sp_combo`; `sp_lam_moi_mau()` gọi `sp_tinh_combo()`: tồn TỔNG = min(tồn tổng 3 kho của mã lẻ / số lượng) làm tròn xuống (gộp kho, anh chốt 14/12);
tồn từng kho = số bộ ghép được trong riêng kho đó (lọc theo 1 kho dùng số này) → cộng các kho có thể < tổng; chi tiết combo có dòng "Gộp 3 kho". Áp dụng MỌI combo, không chỉ 3 nhóm tượng.
"Kiểm tồn ngay" của combo hỏi Kiot cả các mã lẻ. Mã xoá trên Kiot: trường `removedIds`.
**Thành phần bộ (16/12, `supabase-schema-sp-combo-tp.sql`):** `sp_combo_tp(mau_ids)` (≤ 100, CHỈ nhân viên / quản lý — khách ra rỗng) trả từng tượng lẻ của bộ + tồn. Ô sản phẩm bộ đang hết mà còn ≥ 1 tượng
(gần đủ) → dòng đỏ "Thiếu: Đại Thế Chí" (tên ngắn = bỏ phần đầu / đuôi giống nhau giữa các tượng của bộ; nhiều cỡ thì gộp; hết sạch mọi tượng vẫn "Hết hàng"; chọn 1 kho thì xét trong kho đó).
Chi tiết: khung "Thành phần bộ" của mẫu đang chọn — tồn từng kho, tổng, đủ cho mấy bộ; tượng giới hạn chữ đỏ, tượng thiếu nền đỏ; bấm dòng mở trang tượng lẻ; điện thoại ẩn cột Mã + kho. Khách không thấy gì mới.
**Ngừng KD (11/12, `supabase-schema-sp-ngung.sql`):** `sp_lam_moi_mau()` chỉ gộp mã `dang_ban` → sp_mau KHÔNG có hàng ngừng KD (mọi chế độ, cả quản lý); trang chi tiết
lọc `dang_ban=is.true`; đã bỏ nút "Gồm ngừng KD". sp_hang vẫn đồng bộ đủ (nhật ký "Ngừng bán", Kiot mở bán lại → lượt sau tự hiện, dòng sp_tuy_chinh cũ giữ nên
không bị coi là hàng mới chờ duyệt). Tab Đồng bộ: ô "Mã ngừng KD" đếm mã trong sp_hang (không lên catalog).

**Lọc Chất liệu / Kích thước (15/12, `supabase-schema-sp-loc-tt.sql`):** `sp_mau.chat_lieu` / `kich_thuoc` text[] = giá trị thuộc tính CHẤT LIỆU / KÍCH THƯỚC của các biến thể
(dựng bằng `sp_lam_moi_tt()`, gọi cuối `sp_lam_moi_mau()`); giá trị chỉ khác hoa / thường / khoảng trắng gộp làm 1 (lấy cách viết nhiều sp dùng nhất), KHÔNG sửa chính tả
(vd "Compostie" / "Composite", "sứ" / "Sứ thường" vẫn tách — sửa trên Kiot). Đếm cho ô lọc: `sp_dem_tt()` (nhân viên / quản lý, theo quyền như sp_dem_nhom) và
`sp_kh_dem_tt()` (khách, từ sp_kh_mau). Trang lọc `chat_lieu=cs.{"…"}`. Đo 15/12: 598 sp có chất liệu (27 giá trị), 1.795 sp có kích thước (700 giá trị).

**Giá sỉ, tồn khách, kích thước theo nhóm (17/12, `supabase-schema-sp-si-ton-kt.sql`):** (a) `ton_kb` ở `sp_kh_mau` / `sp_kh_hang` luôn NULL → khách + mọi nhóm đại lý chỉ còn `con_hang` (thay phần "tồn tổng" ở các đoạn trên).
(b) Giá sỉ = bảng giá Kiot tên chứa "sỉ chung" (hoặc tên cũ "đại lí chung") — hàm trang `laBangSi`; nhân viên / quản lý thấy thẳng ở ô lưới (dòng "Sỉ: …"), khung giá và bảng mẫu; bảng giá khác (đại lý chiến lược) vẫn bấm "Xem".
(c) Bảng "Tất cả mẫu": Mẫu (mã ở dưới) · Giá lẻ · Giá sỉ · Tổng tồn · 3 kho; chọn 1 mẫu thì vẫn đủ bảng + tô dòng (bỏ chữ "(1 khớp)"); chọn dở thuộc tính → "Các mẫu theo lựa chọn 3 / 12 mẫu". Khung kho + Thành phần bộ cũng để Tổng tồn trước.
(d) Ô Kích thước / Chất liệu chỉ ra giá trị của nhóm đang chọn (`sp_dem_tt_nhom()` / `sp_kh_dem_tt_nhom()` trả jsonb theo nhóm, trang cộng lên nhóm mẹ); chưa chọn nhóm thì ô Kích thước liệt kê NHÓM để bấm, gõ chữ vẫn tìm mọi nhóm; đổi sang nhóm không có cỡ đang lọc → tự bỏ lọc.

**Chỉ nhân viên thấy (19/12, `supabase-schema-sp-chi-nv-gia.sql`):** `sp_tuy_chinh.an_khach` (sản phẩm) + `sp_nhom.an_khach` (nhóm, áp cả nhóm con) = khách + MỌI nhóm đại lý không thấy,
nhân viên / quản lý vẫn thấy + lọc được. `an` vẫn = ẩn với mọi người. View khách `sp_kh_mau` / `sp_kh_nhom` bỏ thêm an_khach (sp_kh_hang, sp_kh_rieng, đếm khách đi theo sp_kh_mau).
`sp_mau_v` thêm `an_khach`, `nhom_an_khach`, `chi_nv`. Ghi: `sp_luu_tuy_chinh` / `sp_luu_nhieu` nhận `an_khach`; nhóm `sp_luu_nhom_khach(id, bool)` (admin + sua, có nhật ký; ≥ 100 sp = chú ý).
Trang: chi tiết 3 nút **Hiện | Chỉ NV | Ẩn**; chọn nhiều thêm "Chỉ NV" ("Hiện / duyệt" trả về hiện cho mọi người); ô lưới badge xám đậm "Chỉ NV" (nhân viên + quản lý thấy);
lọc quản lý "Chỉ nhân viên thấy"; tab Nhóm hàng nút "Cả khách / Chỉ NV" cạnh Vuông / Ngang (điện thoại: dòng nhóm 2 tầng, tên 1 tầng, nút 1 tầng). "Chép link cho khách" cảnh báo nếu chỉ NV.
**THAY bởi (19/12 chiều, `supabase-schema-sp-an-khach.sql`): `an` = ẨN VỚI KHÁCH, nhân viên / quản lý LUÔN thấy hết** (chị: "ẩn chỉ áp dụng với khách, không cần chọn nhân viên hay khách nữa").
Dữ liệu an_khach đã gộp vào an (13 nhóm; 0 sản phẩm); cột an_khach để lại, hàm ghi tự đổi an_khach → an (trang cũ v37 bấm "Chỉ NV" vẫn thành ẩn, không lỡ hiện cho khách); `sp_luu_nhom_khach` = gọi `sp_luu_nhom`.
Hàm đếm nhân viên (`sp_dem_nhom`, `sp_dem_tt`, `sp_dem_tt_nhom`) tính cả hàng ẩn. Trang: nhân viên không lọc ẩn (cây nhóm hiện cả nhóm ẩn, gạch ngang); ô lưới nhãn xám "Ẩn khách" (ẩn sp hoặc nhóm);
chi tiết 2 nút **Hiện | Ẩn với khách**; chọn nhiều "Ẩn với khách" / "Hiện / duyệt"; tab Nhóm hàng bỏ nút "Cả khách / Chỉ NV", công tắc = hiện / ẩn với khách. Quản lý VẪN mặc định lọc "Đang hiện với khách"
(ẩn xong biến khỏi màn — chị 11/12), muốn thấy như nhân viên chọn "Tất cả (gồm hàng ẩn)"; "Đang ẩn với khách" = ẩn sp HOẶC nhóm. Báo giá: nhân viên tìm được cả hàng ẩn với khách.
**Lọc khoảng giá (19/12, cùng file):** `sp_mau.gia_ds` = {"_le": [giá lẻ từng mẫu > 0], "<bảng giá Kiot>": [...]} dựng bằng `sp_lam_moi_gia()` (gọi trong `sp_lam_moi_mau` sau sp_lam_moi_tt).
View có `gia_mr` (nummultirange qua `sp_mr(jsonb)`): `sp_mau_v` = giá lẻ; `sp_kh_mau` = giá nhóm khách (chưa đăng nhập: rỗng → không lộ giá). Trang lọc `gia_mr=ov.{[tu,den]}` = có ÍT NHẤT 1 MẪU trong khoảng
(đúng hơn kiểu chồng min–max: 5–7tr ra 201 thay vì 223). Đang lọc kích thước / chất liệu: theo g [min,max] của các mẫu khớp (ton_tt / tt_loc). Ô "Giá: tất cả" + 9 mốc (dưới 200k … trên 50tr)
+ "Tự nhập khoảng giá…" (khung nổi, gõ 5tr / 500k / 5.000.000; số < 1.000 hiểu là triệu; trống 1 ô = không giới hạn). Khách chưa đăng nhập không có ô này. Hàng tự thêm (không giá) không lên khi lọc giá.

**Nhóm + sản phẩm TỰ THÊM (15/12, `supabase-schema-sp-rieng.sql`)** = thứ duy nhất nhập dữ liệu tại Catalog, KHÔNG có mã Kiot, không giá (hiện "Giá liên hệ"), không tồn. Hàng Kiot vẫn chỉ sửa trên Kiot.
`sp_rieng` (id từ 9.000.000.000.001, ten, nhom_id, anh [url], mo_ta chữ thường, khoa uuid chống tạo trùng) → `sp_rieng_vao_mau()` chép vào `sp_mau` (cột `rieng`), gọi cuối `sp_lam_moi_mau()` nên
đồng bộ Kiot không làm mất. Nhóm tự thêm = `sp_nhom.rieng` (cùng dải id, nằm riêng hoặc trong nhóm Kiot; chỉ xoá được khi trống). Ghi: `sp_rieng_luu / sp_rieng_xoa / sp_nhom_rieng_luu / sp_nhom_rieng_xoa` (CHỈ ADMIN, có nhật ký; nút Ngang / Vuông thì vai trò sua vẫn bấm được).
Ảnh: trang tự thu về ≤ 1600 px JPEG (19/12 chiều: ảnh lệch khuôn > 2% TỰ CẮT GIỮA về khung của nhóm đang chọn trong ô Nhóm — vuông 1:1, nhóm Ngang 4:3; ảnh Drive chỉ trỏ link nên KHÔNG cắt được,
ô lưới hàng tự thêm dùng object-fit:cover cho lấp đầy khung) → bucket công khai `sp-anh` (tải / xoá chỉ khi `sp_quan_tri()`, qua header x-sp-the). Khách xem qua view `sp_kh_rieng`. Lọc Còn / Hết hàng không gồm hàng tự thêm; không bị "tự ẩn hàng mới".
**Ảnh Drive cho hàng tự thêm (18/12, `supabase-schema-sp-rieng-drive.sql`):** ô "Link thư mục ảnh Drive" (`sp_rieng.drive`; link dán trong mô tả cũng nhận, ≤ 5 thư mục, hàm `sp_rieng_thu_muc`).
Bộ quét `sp_drive_can_quet` đọc thêm sp_rieng; lưu xong trang gọi Edge `{kieu:"drive", thu_muc:[…]}` (chỉ admin, ≤ 5 mã) quét NGAY rồi báo số ảnh / video, thư mục chưa mở quyền thì báo chữ hoa.
Không bắt buộc tải ảnh nếu có link Drive; ô lưới: ảnh bìa = ảnh tải lên đầu, không có thì ảnh Drive đầu (`sp_rieng_vao_mau`); `sp_drive_ghi` quét xong tự làm mới ô lưới hàng tự thêm dùng thư mục đó. Trang chi tiết: ảnh Drive nối sau ảnh tải lên + khối Video như hàng Kiot.
**Khung ảnh ngang:** `sp_nhom.khung_ngang` (nút Ngang / Vuông ở tab Nhóm hàng) → đang xem đúng nhóm đó thì ô ảnh 4:3 cắt lấp đầy khung; Tất cả / nhóm mẹ giữ ô vuông cho thẳng hàng; trang chi tiết luôn đủ ảnh.
Đang bật: Tây Phương, Ta Bà, Hoa Nghiêm Tam Thánh (ảnh gốc Kiot là ảnh VUÔNG 600×600; đã xem 108 ảnh cắt 4:3: vài ảnh mất ít hào quang / chân đế).

**Sắp xếp nhóm (16/12, `supabase-schema-sp-xem-nhu.sql`):** admin kéo ☰ ở Quản lý → Nhóm hàng (nhóm mẹ với nhau, nhóm con trong cùng mẹ; chuột + cảm ứng; tắt khi đang gõ ô tìm).
Thả ra lưu cả dãy cùng cấp `sp_nhom.thu_tu` = 1..n qua `sp_nhom_xep(ids)` (chỉ admin, có nhật ký). Edge đồng bộ không gửi thu_tu nên giữ nguyên. thu_tu 0 = chưa xếp (nhóm mới từ Kiot)
→ xuống CUỐI, giữa chúng theo số sp như cũ (hàm `xepNhom` trên trang). Mọi chế độ cùng thứ tự (view `sp_kh_nhom` có thu_tu).
**Kéo thả làm lại (18/12, chị báo "không sắp xếp nổi, càng kéo càng nhảy loạn"):** nguyên nhân (1) nhóm con xếp LƯỚI 2 CỘT mà code chỉ tính dọc; (2) thẻ nhóm mẹ cao thấp khác nhau
(mở / thu gọn) → đổi chỗ qua lại liên tục (nhật ký 18/12 13:14–13:18: ~35 lần lưu vụn). Giờ: nhóm con 1 CỘT; thẻ đang kéo NỔI theo tay, ô viền cam đứt = chỗ thả, tính theo điểm giữa các nhóm còn lại; các nhóm cùng cấp tạm thu gọn;
thả xong nhóm đứng yên dưới tay. Tab Nhóm hàng vẽ ĐỦ TẦNG (Kiot đã có tầng 3: TƯỢNG PHẬT › TƯỢNG PHẬT THEO BỘ › 3 bộ Tam Thánh — trước không hiện, không ẩn / xếp / đổi khung được).
Ô "Nằm trong" (thêm nhóm) + ô Nhóm (thêm sản phẩm): dạng CÂY đúng thứ tự đã xếp, thụt theo tầng, nhóm tự thêm ghi "(tự thêm)", chọn được nhóm ở mọi tầng (trước: A–Z lẫn lộn, chỉ nhóm mẹ).
**Xem như (16/12, cùng file):** nút con mắt trên thanh cam, CHỈ admin gốc thấy: Chính tôi / Quản lý vai sửa / Nhân viên (mã vào) / Khách chưa đăng nhập / Khách từng nhóm (`sp_kh_loai`).
CHUẨN ở CSDL: trang gọi `sp_xem_nhu(kieu, loai)` bằng thẻ admin THẬT → nhận thẻ phiên thật của vai đó (sống 12 tiếng, mỗi admin 1 thẻ; trang tự xin lại sau 6 tiếng) rồi gửi thẻ này THAY thẻ admin:
nv / sua = `sp_phien.vai_xem` (`sp_tk()` trả vai_tro = vai_xem → sp_sua_duoc / sp_quan_tri / sp_duoc_xem tự hạ; Edge sp-dong-bo: 'nv' chỉ như mã vào), khách nhóm X = `sp_kh_phien.loai_xem` + `tao_boi`
(kh_id rỗng; `sp_kh_ctx()` trả kh_id = 0, tên "Xem thử" vì các view khách coi kh_id IS NOT NULL là đã đăng nhập), khách chưa đăng nhập = bỏ hết header. Trang (maVao / taiKhoan / khachTk / hdVao)
đổi theo vai → nút, tab, ô lọc đúng như người thật. Lưu `localStorage.spXemNhu`, F5 vẫn giữ; đang xem như: nút đỏ "Đang xem: …" + vạch đỏ dưới thanh cam, ẩn Đăng nhập / Đăng xuất.
Không ghi Lưu lượng (trang + `sp_ghi_luot` bỏ qua); đổi mật khẩu bằng thẻ xem như bị chặn; mỗi lần chọn vai ghi nhật ký "Xem như".
**Giao diện (index.html):** lưới thẻ sản phẩm (ảnh, tên, mã, số mẫu, khoảng giá, tồn theo kho đang chọn), tìm không dấu (nhiều từ AND),
cây nhóm bên trái (điện thoại: ngăn kéo), lọc Tình trạng (dropdown tất cả / còn / hết — mọi chế độ theo TỒN > 0, không trừ khách đặt; chọn 1 kho thì theo tồn kho đó) / ô Chất liệu + ô Kích thước gõ để tìm (mọi chế độ, kể cả khách; có số sp) / lọc quản lý / ô NCC gõ để tìm (admin), sắp xếp, cuộn tải thêm 48 / lần.
Chi tiết: ảnh lớn + vuốt + dải ảnh nhỏ, Sao chép ảnh (clipboard PNG) / Tải về / Chia sẻ (Web Share, gửi Zalo trên điện thoại) / chọn nhiều ảnh;
chọn mẫu theo từng thuộc tính (sản phẩm có nhiều đơn vị tính thì thêm thuộc tính "ĐƠN VỊ"; giá trị trùng hoa/thường gộp lại); giá, giá đại lý (bấm Xem), giá vốn (quản trị), bảng tồn từng kho (chỉ cột Tồn — bỏ khách đặt 11/12, bỏ "Có thể bán" 14/12), bảng tất cả mẫu;
"Kiểm tồn ngay trên Kiot"; "Chép thông tin gửi khách" (không kèm tồn / giá ĐL); mô tả (HTML Kiot đã lọc thẻ, link bấm được).
Quản lý (CHỈ HIỂN THỊ): nút Nổi bật / Ẩn khỏi catalog ở chi tiết, Chọn nhiều ẩn / hiện / nổi bật. Trang Quản lý (v9) = trang riêng toàn màn, tab ngang,
mỗi phần 1 khung trắng, mỗi thông tin chỉ ở 1 tab: Đồng bộ Kiot · Nhóm hàng · Khách hàng · Lưu lượng (admin) · Nhật ký & cảnh báo (admin) · Tài khoản.
Không chú thích dài; dòng chú ý / nguy chỉ hiện ở khung Cảnh báo (không lặp ở Thao tác / Kiot).
Ảnh nhỏ trên lưới qua **wsrv.nl** (proxy ảnh công khai) vì CDN Kiot không có ảnh thu nhỏ — lỗi thì tự quay về ảnh gốc.

## 4. ĐANG NỢ (phiên sau làm)
1. **Anh / Sale thử trên máy thật** (trình duyệt tự động không làm được): Sao chép ảnh (Chrome máy tính → dán Zalo), Chia sẻ ảnh trên
   điện thoại thật (Android + iPhone), nút Nổi bật / Ẩn + tab Nhóm hàng bằng tài khoản admin. Anh báo lỗi gì thì ghi vào đây.
2. Theo dõi nhật ký `sp_dong_bo` vài ngày (lượt lỗi, thời gian), lượt quét đêm 2h10 VN (lượt đầu: đêm 10 → 11/12).
   Từ đêm 11 → 12/12 lượt 'full' sẽ tự gọi thêm lượt 'ncc' — xem có chạy xong không (dòng kiểu "Phiếu nhập / NCC").
3. CHƯA thử trên máy thật: đăng nhập khách trên điện thoại, nhúng thư viện Drive với thư mục THẬT của shop (chờ mở quyền).
4. Phương án bậc 1 (nếu anh / chị đồng ý — xem trang phương án): bản chụp tĩnh JSON cho trang khách + link có mã Sale + đo lượt xem.
5. **Thử thật v20 bằng tài khoản ADMIN** (phiên 15/12 không có mật khẩu, chỉ thử giao diện với máy chủ giả): thêm 1 nhóm + 1 sản phẩm có ảnh, sửa, xoá; xem ảnh có lên không.

6. **Anh thử v21 trên máy thật bằng tài khoản admin**: kéo thả nhóm trên ĐIỆN THOẠI THẬT (máy ảo đã chạy cả chuột lẫn cảm ứng), Xem như từng vai.

7. **Thử thật v23 bằng mã vào nhân viên** (phiên 17/12 ở máy Mac không có mã vào, phần nhân viên chạy dữ liệu thật qua máy chủ giả): giá sỉ trên ô, bảng mẫu, "Kiểm tồn ngay"; thẻ khách đại lý thật.

8. **Chị thử v27 trên máy thật bằng tài khoản admin**: kéo thả nhóm (máy tính + điện thoại), thêm nhóm con trong nhóm tự thêm, thêm 1 sản phẩm chỉ có link thư mục Drive (thư mục phải mở "Bất kỳ ai có đường liên kết").

9. **(18/12) Anh / Sale thử v30 trên máy thật** (Chrome không giao diện KHÔNG thử được): Chép ảnh báo giá → dán Zalo PC; Lưu ảnh vào thư mục (lần đầu chọn
   thư mục) → Zalo Gửi ảnh → Ctrl+A; Chia sẻ N ảnh trên điện thoại; Lưu PDF (hộp in → Lưu thành PDF); Chép thông tin nhiều sản phẩm → dán Zalo.
10. **(19/12) Chị thử v38 trên máy thật**: ẩn vài sản phẩm / nhóm rồi mở link ở máy không đăng nhập + 1 tài khoản đại lý xem đúng là không thấy, tài khoản nhân viên vẫn thấy; lọc giá trên điện thoại (khung Tự nhập);
    thêm sản phẩm tự thêm bằng ảnh dọc từ điện thoại xem ảnh tự cắt vuông (ảnh HEIC iPhone chưa thử).
11. **(22/12) Thử v39 bằng tài khoản admin / vai sua / đại lý thật** (phiên 22/12 chỉ thử khách + mã nhân viên + thẻ giả) và trên điện thoại thật.
12. 23/12 xem lại tốc độ kt_pl_dinh_ky_thang (Kế toán báo đã sửa ~15h52: 850 → 90 ms) và lịch cv-phan-hoi mới của MKT đã chạy chưa.
13. **(22/12) Thử v41 trên điện thoại thật**: nút Quay lại của máy khi đang mở Báo giá / Quản lý (phải đóng lớp đó, không thoát trang); iPhone chạm ô lọc / ô tìm không còn tự phóng to; danh sách lọc không chui dưới bàn phím.
## 5. CHỜ ANH QUYẾT (phiên MKT tự chọn tạm, anh đổi được)
- **(17/12) Bộ tượng KHÔNG phải combo trên Kiot, tồn lẻ phần**: SP006124 = 0,333 bộ · SP006128 = 1,66 · SP006135 = 1,61 (Kiot trừ 1/3 bộ khi bán 1 tượng) → SP006124 đang báo "Còn hàng" dù không đủ bộ.
  Đúng nhất: tạo lại thành combo từ mã lẻ trên Kiot. Hoặc anh cho Claude làm tròn xuống với đơn vị "bộ".
- **(17/12) 24 mã có giá sỉ CAO HƠN giá lẻ trên Kiot** (nhân viên giờ nhìn thấy): SP006001, 6002, 6004, 6007, 6008, 6009, 6010, 6011, 6014, 6951, 6952, 6955 (giá lẻ = 0), 6956, 5274, 6462 (đèn);
  SP003814, 3817, 3818, 5145, 5153, 2986, 4986, 5049, 6714 (tượng) → sửa trên Kiot.
- **(16/12) Nhóm khách "Đại lý" đang KHÔNG có giá**: Kiot đã đổi tên "Bảng giá đại lí chung" → "Bảng giá sỉ chung" (2.411 sp có giá trong bảng mới, bảng cũ không còn)
  nhưng nhóm Đại lý vẫn trỏ bảng cũ. Chưa có tài khoản khách nào nên chưa ai bị ảnh hưởng. Sửa: Quản lý → Khách hàng → nhóm Đại lý chọn "Bảng giá sỉ chung"
  (thao tác NGUY, chỉ admin) — Claude không tự đổi vì là chuyện giá, chờ anh xác nhận đúng là đổi tên chứ không phải bảng khác. CTV vẫn chưa có bảng giá.
- **2 bản thư mục**: `D:\catalog-sp` (anh dặn để ngoài Desktop) và `C:\Users\HP\Desktop\catalog-sp` (giống hệt lúc 14:53; anh đang mở bản này).
  Phiên 10/12 chiều sửa + đẩy từ bản Desktop; bản D: đang CŨ hơn và chưa nối remote. Giữ bản nào? Bản còn lại xoá để khỏi sửa nhầm.
- **Mã vào chung dễ lộ**: từ 17/12 ai có mã vào cũng thấy NGAY giá sỉ (chị chốt nhân viên xem được). Mã ngắn, nhân viên nghỉ việc vẫn nhớ → nên đổi mã định kỳ?
- **Ảnh thu nhỏ qua wsrv.nl** (dịch vụ ngoài, miễn phí): chỉ gửi URL ảnh công khai của Kiot. Phương án B nếu anh không muốn phụ thuộc:
  job GitHub Actions tự làm ảnh nhỏ (sharp ghim phiên bản) lưu bucket Storage `sp-anh`.
- **Bảng giá CTV**: Kiot chỉ có 2 bảng giá (ĐL chung, ĐL chiến lược) → nhóm CTV đang "Liên hệ". Tạo bảng giá CTV trên Kiot hay cho CTV dùng bảng ĐL chung?
- **Khoảng giá lẻ khuyến nghị**: Claude tự đặt −10% … +10% giá lẻ Kiot cho cả 3 nhóm (chị nói "khoảng giá" nhưng chưa nói rộng bao nhiêu).
- **Mở quyền 378 thư mục Drive** ("Bất kỳ ai có đường liên kết") để thư viện ảnh / video hiện cho khách? Ai giữ Drive?
  11/12 anh hỏi cách hiện ảnh / video Drive NGAY TRONG catalog, nhanh, không nặng. Claude đề xuất (chờ anh chọn): (1) KHUYÊN — mở quyền xem bằng link (đặt 1 lần ở
  thư mục cha), job đêm chỉ lưu danh sách file (id, tên, loại; chỉ lấy ảnh + video), trang hiện ảnh bằng bản thu nhỏ Google (lh3, không lưu file), video bấm mới
  tải trình phát Drive; (2) giữ riêng tư, chép ảnh nhỏ webp về kho riêng (Supabase Storage dùng chung tốn dung lượng + băng thông → R2 hợp hơn), video vẫn phải
  để ngoài; (3) proxy qua Edge — loại (chậm, ăn hạn mức). Chưa thử được bản thu nhỏ trên ảnh thật vì chưa có thư mục shop nào công khai.
- **Giữ dữ liệu**: Claude tự đặt lượt xem giữ 365 ngày, nhật ký giữ 730 ngày.
- **Tạm khoá theo TÊN đăng nhập**: ai biết tên `hoanghai` / `admin` gõ sai 10 lần là khoá tài khoản đó 15 phút (chống dò mật khẩu nhưng có thể bị phá). Giữ hay đổi sang khoá theo máy?
- **Phương án bậc 1** (trang phương án): làm trước khi gửi link rộng cho khách / đại lý?
- **(22/12) Lịch `cv-phan-hoi-10p` của app MKT/Sale** (hàm `cv_lam_moi_phan_hoi`) là thứ tốn máy chủ chung nhất: 107 giây / lượt × 108 lượt / ngày, 2.249 phút từ 8/12 (hàm nặng thứ nhì 25 phút); tăng 2–3 giây / ngày, chạm trần 120 giây là hỏng
  (22/12 đã hỏng 2 lượt lúc nghẽn). Phiên MKT ĐỒNG Ý (22/12 chiều): không cần 10 phút; mỗi giờ phút 42 (6h–23h) chép hôm nay + hôm qua + gỡ miss đã trả lời,
  mỗi đêm 35 ngày, tối Chủ nhật đủ từ 1/10, cắt đoạn < 120 giây; báo cáo hôm nay đọc bản chụp thay view gốc. PHIÊN MKT tự sửa, chờ anh duyệt bên đó. Catalog không đụng.
- **(22/12) Gộp bảng Kiot trùng giữa các app** (khách / hàng / hoá đơn / đơn đặt: MKT, Kế toán, Catalog mỗi app kéo 1 bản): Kế toán KHÔNG gộp vì bảng MKT thiếu cột họ cần. Claude khuyên chưa gộp: đã chỉ ghi dòng đổi nên tải thấp, gộp thì rủi ro số kế toán.
  Lịch kt_* không giãn: bình thường nhẹ (kiểm lại: kt-nop-ket giữa 0,10 giây, 11 giây / ngày trừ lúc nghẽn). Nâng gói máy chủ: để sau khi MKT sửa xong mà vẫn nghẽn.
- (Đã xong: "Trang khách hiện giá lẻ?" → chị chốt chưa đăng nhập KHÔNG thấy giá; "Bật tự ẩn hàng mới?" → chị đã bật 11/12 13:05.)

## 5b. ĐÃ CHỐT
- 10/12/2026: đồng bộ Kiot 2 TIẾNG / LẦN (bỏ 15 phút) — tồn trên app chậm tối đa 2 tiếng, cần chính xác bấm "Kiểm tồn ngay".
- 10/12/2026: nhân sự chỉ cần MÃ VÀO chung để xem (không tài khoản); sửa / quản lý dùng TÀI KHOẢN RIÊNG của Catalog, không dùng chung
  tài khoản app MKT; tạo cho anh 1 tài khoản admin. Giá vốn + quét toàn bộ: chỉ admin.
- 10/12/2026 (theo yêu cầu bổ sung): mở link KHÔNG mã = TRANG KHÁCH công khai. Khách thấy: ảnh (bỏ ảnh đã ẩn), tên, mã, thuộc tính, giá bán
  lẻ (basePrice), mô tả, "Còn hàng / Hết hàng" = có thể bán (tồn − khách đặt) tổng 3 kho > 0. KHÔNG thấy: số tồn, giá đại lý, giá vốn,
  ghi chú Sale. Hàng ẩn / ngừng KD / nhóm ẩn không hiện với khách. (Claude tự chọn hiện giá bán lẻ cho khách — xem mục 5.)
- 10/12/2026: GIAO DIỆN THEO WEB KIOT (sieuthidotho285.web-store.online) — thanh cam #CA741D "Thư Viện Sản Phẩm" + ô tìm có nút Tìm kiếm,
  cột Danh mục, tiêu đề mục dạng tab cam, lưới ô trắng viền mảnh, giá đỏ, nút "Xem chi tiết" cam nhạt, HẾT HÀNG = thẻ đỏ góc ảnh + chữ đỏ,
  chi tiết = trang nền xám thẻ trắng, đường dẫn nhóm, ô thuộc tính viền cam, "Mô tả chi tiết" thẻ riêng. Anh bị OCD: MỌI ô phải thẳng hàng
  (tên luôn 2 dòng, mã 1 dòng, giá 1 dòng — điện thoại khoảng giá hiện "Từ …", dòng tồn luôn có). Không giỏ hàng / mua ngay.
  (Thay luật cũ "tối giản trắng / xám" trong CLAUDE.md.) Link trong mô tả / ghi chú bấm được, mở tab mới.

- 10/12/2026: CATALOG CHỈ LO GIAO DIỆN / HIỂN THỊ. Sửa dữ liệu (tên, giá, ảnh, mô tả, danh mục nổi bật…) làm trên KIOT. Ở đây chỉ:
  ẩn / hiện sản phẩm, nổi bật, ẩn / hiện nhóm (từng nhóm con), đồng bộ. Đã bỏ: ghi chú Sale, mô tả gửi khách, ảnh bìa, ẩn ảnh.
  Không làm "Danh mục nổi bật" kiểu Kiot ở đây (anh gửi ảnh màn Kiot rồi chốt: sửa gì lên Kiot).

- 11/12/2026 (chị, anh Hải chuyển ảnh chat): 9 yêu cầu — (1) chọn nhiều ẩn xong biến mất khỏi màn; (2) Kiot thêm hàng phải duyệt mới hiện;
  (3) ảnh chỉ của 1 phân loại; (4) thư viện ảnh / video từng sản phẩm tự lấy từ link Drive; (5) lọc còn hàng; (6) khách chỉ thấy tồn tổng, không
  từng cơ sở; (7) tài khoản riêng từng khách, chưa có tài khoản chỉ xem danh mục (KHÔNG giá); (8) nhóm khách đại lý / CTV / đại lý chiến lược, mỗi
  nhóm giá riêng + giá lẻ khuyến nghị dạng KHOẢNG (không lộ giá lẻ chính xác); (9) quản trị lọc theo NCC lấy từ Kiot. Kèm: "link share cho đại lý
  và khách, lượng truy cập lớn → dùng cho việc khác → lên phương án" (đã viết trang phương án, chờ quyết).
  Claude hiểu (2) = hàng MỚI trên Kiot (không bắt duyệt lại khi Kiot chỉ sửa giá / mô tả hàng đã có).

- 11/12/2026: tài khoản admin `hoanghai` dùng chung cho 2 người là được, KHÔNG cần tạo tài khoản riêng cho chị ("có 2 ng dùng thôi").
- 11/12/2026: đo lưu lượng + nhật ký CHỈ tài khoản admin thấy (trong Quản lý). Xem theo tài khoản + theo loại (khách thường / khách đại lý … / nhân sự);
  khách chưa đăng nhập chỉ đếm gộp, không theo dõi chi tiết. Chủ động lưu vết thao tác rủi ro (xoá, sửa thông tin…) và báo lại. Trang Quản lý chia
  khung ngang, thoáng, không trùng lặp, bỏ chú thích dài.

- 11/12/2026: ảnh / video Drive hiện thẳng trong catalog bằng cách TRỎ LINK (như Kiot), KHÔNG chép file sang kho khác ("không muốn chép sang").

- 11/12/2026: hàng NGỪNG KINH DOANH trên Kiot KHÔNG đưa sang catalog nữa (kể cả nhân viên / quản lý; bỏ nút "Gồm ngừng KD").
- 11/12/2026 (chị, anh chuyển ảnh): NCC CHỈ tài khoản admin (của chị, dùng chung với anh) thấy — tài khoản "sua", nhân viên, khách đều không;
  tồn TỪNG CƠ SỞ chỉ nhân sự nội bộ (mã vào / quản lý), khách không (khách chỉ Còn / Hết + tồn tổng); BỎ hiển thị số lượng khách đặt (cột "Khách đặt",
  chữ "(đặt N)"). "Có thể bán" vẫn = tồn − khách đặt.
- 11/12/2026: trang chi tiết MỌI sản phẩm cùng 1 giao diện, theo kiểu sản phẩm nhiều mẫu: badge "N mẫu" → khung thuộc tính dạng ô chọn (sản phẩm 1 mẫu /
  thuộc tính 1 giá trị hiện sẵn là ĐÃ CHỌN) → khung "Giá & tồn kho" (chưa chọn đủ thì badge cam "Chọn … để xem").
- 11/12/2026: lọc tình trạng hàng là DROPDOWN "Tình trạng: tất cả / Còn hàng / Hết hàng" (thay nút "Chỉ hàng còn"; khách cũng có); ô Nhà cung cấp GÕ ĐỂ TÌM.
  Anh mở quyền xem bằng link; link Drive trong mô tả ẩn đi trên catalog.
- 14/12/2026: CHỈ LẤY SỐ TỒN KIOT, KHÔNG để ý / không trừ khách đặt ở bất cứ đâu, kể cả trang khách ("lấy theo Kiot thôi, Kiot nó tự trừ tồn rồi"). Thay luật 10/12 + 11/12
  "có thể bán = tồn − khách đặt". Bỏ cột "Có thể bán".
- 15/12/2026 (chị, anh chuyển): "Link thư viện sản phẩm cho bổ sung bộ lọc theo chất liệu, theo kích thước" → 2 ô gõ để tìm (như ô NCC), mọi chế độ kể cả trang khách.
- 14/12/2026: hàng COMBO (nhóm tượng Tây Phương / Hoa Nghiêm / Ta Bà Tam Thánh… cấu tạo từ các mã lẻ) → tồn lấy theo MÃ LẺ, GỘP CẢ 3 KHO (tượng ở kho khác nhau vẫn tính đủ bộ).
- 15/12/2026 (chị, anh chuyển ảnh chat): "Cho thêm phần để chị tự thêm được nhóm sản phẩm và ảnh sản phẩm mà không cần thêm mã trên Kiot" + "3 nhóm tượng bộ Tây Phương, Hoa Nghiêm và Ta Bà hiển thị ảnh khung
  ngang thay vì vuông". Nới luật 10/12: ĐƯỢC tự thêm nhóm / sản phẩm không có mã Kiot tại Catalog; hàng có mã Kiot vẫn chỉ sửa trên Kiot. Claude tự chọn: hàng tự thêm không nhập giá / tồn ("Giá liên hệ").
- 15/12/2026 (anh Hải): CHỈ ADMIN được thêm / sửa / xoá nhóm + sản phẩm tự thêm (nick `hoanghai` là admin sẵn).
- 16/12/2026 (anh Hải): "admin có thể kéo thả để sắp xếp nhóm hàng" + "admin có 1 nút chuyển đổi giữa view as khách hàng, view as đại lý, hay bất kì nhóm người nào,
  view phải chuẩn, tham khảo bên mkt app". Claude chọn: thứ tự áp cho MỌI chế độ (cả khách); Xem như gồm cả vai "Quản lý vai sửa" + "Nhân viên"; giống app MKT ở chỗ
  nút theo quyền gốc (luôn thoát được), giữ qua F5, cả nút sửa / tab cũng theo vai đang xem; khác app MKT: chuẩn ở CSDL bằng thẻ phiên thật, không chỉ lọc ở trang.
- 16/12/2026 17:46 (chị, anh Hải chuyển 17/12): nhân viên xem CẢ giá lẻ + giá sỉ; KHÁCH + mọi ĐẠI LÝ không thấy số tồn, chỉ Còn hàng / Hết hàng (thay luật 11/12 "khách thấy tồn tổng");
  lọc kích thước chạy theo từng nhóm hàng, không xổ hết; bảng mẫu có cột Tổng tồn trước rồi tới từng cơ sở; chữ "(1 khớp)" khó hiểu → bỏ. Claude chọn: bảng giá đại lý chiến lược vẫn ẩn sau nút "Xem".
- 17/12/2026 (anh Hải): BỎ phần đổi mật khẩu trên trang ("không cần thiết") — Claude bỏ ở cả tab Tài khoản của quản lý lẫn trang tài khoản của khách; hàm CSDL giữ nguyên để cần thì bật lại.
- 17/12/2026 (anh Hải): đăng nhập phải nhanh, không chuyển 3 màn mới tới quản lý → 1 màn 3 tab Khách / Đại lý · Nhân viên · Quản lý, nhớ tab đăng nhập thành công lần trước (localStorage `spCong`).
- 17/12/2026 (anh Hải): đăng nhập sai 10 LẦN mới khoá 15 phút (trước là 5), áp cho cả quản lý lẫn khách.
- 18/12/2026 (anh Hải, trả lời câu hỏi việc 4 "báo giá gửi khách"): báo giá xuất 1 ẢNH (chép dán Zalo) + nút Lưu PDF; giá CHỌN KHI TẠO (lẻ / sỉ);
  có số lượng + thành tiền + tổng cộng (+ ô ghi chú); đầu báo giá KHÔNG ghi tên cửa hàng (chỉ "BÁO GIÁ", ngày, tên Sale).
- 18/12/2026 (anh Hải): LỊCH SỬ BÁO GIÁ tối đa 10 cái / người; vào bằng MÃ CHUNG thì lưu trên máy, TÀI KHOẢN RIÊNG thì lưu online.
  Thêm vai NHÂN VIÊN có tài khoản riêng (vai_tro 'nv') — quyền như mã chung (không vào Quản lý), admin cấp ở Quản lý → Tài khoản.

- 19/12/2026 (chị, anh Hải chuyển): (1) "thêm bộ lọc theo khoảng giá khách cần"; (2) "ẩn hiện sản phẩm riêng cho tk nhân viên và tk khách — 1 số SP chỉ muốn hiện cho nhân viên lọc
  tìm hàng cho nhanh, không muốn khách thấy". Claude chọn (anh đổi được): nhân viên lọc theo GIÁ LẺ (chưa có nút lọc theo giá sỉ); khách có tài khoản lọc theo giá nhóm mình; "khách" = mọi tài khoản
  khách / đại lý / CTV + khách chưa đăng nhập; làm luôn mức NHÓM (cả nhóm chỉ nhân viên thấy) ngoài mức sản phẩm; quyền bấm như ẩn / hiện cũ (admin + vai sua).

- 19/12/2026 chiều (chị, anh Hải chuyển ảnh chat 14:31): "để đơn giản hoá, chức năng ẩn chỉ áp dụng ẩn với khách hàng, không cần chọn nhân viên hay khách nữa, tk nhân viên auto nhìn thấy hết"
  → thay luật 10/12 "ẩn = ẩn với mọi người" + luật "Chỉ NV" sáng 19/12. Kèm: "sản phẩm tự thêm có tự cắt ảnh thành khuôn vuông được không nếu ảnh tải lên chưa đúng định dạng" → tự cắt giữa.
  Claude chọn (anh đổi được): cắt GIỮA, không có khung kéo chỉnh; nhóm khung Ngang thì cắt 4:3; quản lý vẫn mặc định lọc "Đang hiện với khách".

## 6. NHẬT KÝ
- 10/12/2026 (phiên MKT, Monsieur Claude): dò API hàng hoá Kiot; tạo `D:\catalog-sp`; chạy schema sp_*; đẩy secrets SP_*; deploy Edge sp-dong-bo; đặt 2 lịch pg_cron;
  quét toàn bộ lần đầu 7.718 mã / 35 giây; viết index.html nháp (chưa chạy thử). Anh dặn chỉ bày ra cho luồng khác làm → dừng, ghi sổ này.
- 10/12/2026 ~15:00 (phiên Catalog, Monsieur Claude): kiểm index.html từ đầu — cú pháp OK; chạy mọi câu lọc PostgREST trên dữ liệu thật
  (tìm không dấu, nhom_duong=cs, ton_cn->cXXX=gt.0; đếm nhóm 2.809 khớp tổng); chụp thử máy tính + điện thoại (phiên giả, dữ liệu thật).
  Sửa: (1) Kiot tách mỗi ĐƠN VỊ TÍNH thành 1 mã (Lòng sớ "tờ" 500đ / "tập" 25.000đ cùng thuộc tính) → trước chọn đủ thuộc tính chỉ ra bản đầu,
  nay Đơn vị là 1 thuộc tính chọn được; (2) gộp giá trị trùng hoa / thường ("bé" / "Bé"); (3) thuộc tính chỉ 1 giá trị không bắt chọn;
  (4) điện thoại: chi tiết tràn ngang (chip, ảnh bị cắt) + đầu trang 2 dòng; (5) chi tiết thiếu đường nhóm (không tải nhom_duong);
  (6) mở link #sp= trực tiếp thì ✕ / Esc thoát khỏi app; (7) chip có dấu ' làm vỡ nút; (8) bấm nền tối đóng chi tiết;
  (9) Edge: 'sp-sua' không còn được quét toàn bộ (chỉ quản trị, khớp sổ) — đã deploy lại.
  Kiểm: Kiot hiểu lastModifiedFrom là GIỜ VN (Edge gửi đúng, không sót — xong nợ cũ số 3); quyền CSDL giả 3 loại thẻ (Sale / sp-sua / supreme) đúng;
  Edge 'ids' 4,1 giây, không đăng nhập → 401; ảnh CDN Kiot tải + đổi PNG được. Tạo repo hh-vibecode/catalog-sp + bật Pages.
- 10/12/2026 ~15:20 (phiên Catalog, Monsieur Claude): anh chốt bỏ tài khoản app MKT (anh đăng nhập nick MKT bị báo sai mật khẩu — KHÔNG điều tra
  nguyên nhân vì bỏ luôn cách này). Làm: `supabase-schema-sp-xem.sql` (mã vào chung qua header, tài khoản riêng sp_tai_khoan / sp_phien,
  sp_dang_nhap / sp_dang_xuat / sp_toi / sp_doi_mat_khau), `scripts/tai-khoan.js`, đặt mã vào, tạo admin `hoanghai`; Edge sp-dong-bo nhận
  x-sp-mk / x-sp-the (bỏ thẻ Supabase Auth), deploy lại; trang: màn nhập mã + "Đăng nhập quản lý", tab Quản lý → Tài khoản (đổi mật khẩu).
  Kiểm thật qua khoá anon: không / sai mã → 0 dòng; đúng mã → 3.811 sp, không giá vốn, không sửa, không đọc sp_moc; admin → giá vốn, sửa;
  đăng xuất → thẻ chết; Edge: không gì 401, mã vào + 'moi' 403, mã vào + 'ids' OK. Chạy thử giao diện thật (Chrome không giao diện): sai / đúng mã,
  sai / đúng mật khẩu admin, kiểm tồn, Quản lý, tab Tài khoản — đúng hết.
- 10/12/2026 ~15:30 (phiên Catalog, Monsieur Claude): (a) LỖI LỚN tìm ra khi anh hỏi "Kiot update có tự cập nhật không": bán hàng trên Kiot
  KHÔNG đổi modifiedDate (hàng lẫn productOnHands) → lượt 15 phút sót tồn do bán (vd SP000571 Kiot 46, app 48). Sửa Edge: mỗi lượt quét lại
  toàn bộ tồn (~9 giây); chạy thử: 28 mã đổi tồn, khớp Kiot; lượt 15 phút giờ ~16 giây. (b) Yêu cầu bổ sung của đội Sale: trang KHÁCH công khai,
  Chọn nhiều ẩn / hiện / nổi bật, tự ẩn hàng mới (đang TẮT, chờ anh), khách xếp hàng còn hàng lên trước. Kiểm thật: khách không đọc được
  bảng gốc / giá ĐL / sửa; 2.809 sp (1.328 còn hàng có thể bán); giao diện 3 chế độ chạy đúng. Ghi chú: lượt thử ẩn hàng loạt đã bật rồi tắt
  "nổi bật" của 2 sản phẩm (6062947, 6629069) → còn 2 dòng sp_tuy_chinh mặc định, vô hại.
- 10/12/2026 ~15:38 (phiên Catalog): anh chốt giãn lịch → `sp-dong-bo-2h` ('8 */2 * * *' UTC), gỡ `sp-dong-bo-15p`; deploy lại qua scripts/trien-khai.js.
- 10/12/2026 ~15:50 (phiên Catalog, Monsieur Claude): (a) link Drive / web trong mô tả Kiot, mô tả tự viết, ghi chú Sale → bấm được, mở tab mới
  (chỉ http/https; bỏ dấu câu cuối link; link javascript: bị gỡ). (b) Làm lại giao diện theo web Kiot (mục 5b) + hết hàng thẻ đỏ; ô chọn kho
  chuyển xuống hàng lọc; hàng viên nhóm con chỉ hiện trên điện thoại (máy tính đã có cột trái); bấm tên trang về đầu; bỏ "bấm nền đóng chi tiết"
  (chi tiết giờ là trang). (c) Anh nhắn giữa chừng "căn chỉnh lại dòng cho đều, bị OCD" → cố định chiều cao từng dòng trong ô. Kiểm: Chrome không
  giao diện, máy tính 1366 + điện thoại 390, chế độ khách + nhân viên, danh sách / nhóm / chi tiết — không lỗi JS, các ô thẳng hàng. CHƯA kiểm:
  chế độ quản lý sau đổi giao diện (chỉ đổi CSS, chức năng giữ nguyên), iPhone thật.
- 10/12/2026 ~16:00 (phiên Catalog, Monsieur Claude): v7 — (a) tab Quản lý → Nhóm hàng làm lại: thẻ nhóm mẹ + lưới nhóm con 2 cột thẳng hàng,
  công tắc hiện / ẩn TỪNG nhóm con, tìm nhóm, Mở hết / Thu gọn, đếm nhóm đang ẩn (85 nhóm: 18 mẹ, 67 con, 2 cấp). (b) Anh chốt sửa dữ liệu
  về Kiot → bỏ ghi chú Sale / mô tả gửi khách / ảnh bìa / ẩn ảnh (CSDL kiểm: 0 dòng có dữ liệu các mục này, không mất gì); nút ✏ Sửa thay bằng
  2 nút Nổi bật / Ẩn khỏi catalog. Kiểm thật bằng tài khoản admin: ẩn 1 nhóm con (TƯỢNG THẦN TÀI - THỔ ĐỊA) rồi hiện lại, bật rồi tắt nổi bật
  SP 9452825 → CSDL trả về như cũ (an=false, noi_bat=false); phiên thử đã đăng xuất. Chưa đụng CSDL (cột cũ để nguyên, view khách vẫn đọc).
- 11/12/2026 ~14:40 (phiên Catalog, Monsieur Claude): 9 yêu cầu của chị (mục 5b). Dò Kiot: hàng hoá KHÔNG có NCC → lấy từ phiếu nhập; chỉ 2 bảng giá
  (không có CTV); 714 mã có link thư mục Drive trong mô tả, 378 thư mục đều riêng tư. Làm: `supabase-schema-sp-ncc.sql` + `supabase-schema-sp-khach-tk.sql`
  (đã chạy), Edge thêm 'ncc' + NCC / Drive trong lượt 'moi' (đã deploy, quét phiếu lần đầu xong), index.html v8: quản lý mặc định "Đang hiện" + ẩn xong
  rút khỏi màn, ảnh chỉ 1 mẫu (+ nhãn "Ảnh của mẫu"), sp_mau.so_anh = số ảnh mẫu đại diện, thư viện Drive (chỉ thư mục công khai; nhân viên thấy cảnh báo
  thư mục riêng tư), "Chỉ hàng còn" theo có thể bán, ô lọc NCC + khối NCC ở chi tiết (quản lý), đăng nhập khách + giá nhóm + khoảng giá lẻ + tồn tổng,
  tab Quản lý → Khách hàng. Chị đã tự bật "Tự ẩn hàng mới" 13:05 (yêu cầu 2) + ẩn 16 nhóm, 5 sản phẩm.
  Kiểm thật qua khoá anon: khách trơn giá = null; thẻ khách thấy giá ĐL 540–590k + giá lẻ KN 702k–1.078k + tồn tổng; thẻ khách đọc sp_hang / sp_mau_v / sp_ncc
  → 0 dòng, sp_kh_tk → 401, tạo tài khoản → từ chối; đăng xuất → hết giá. Chrome không giao diện (máy tính 1366 + điện thoại 390): khách / đại lý / quản lý,
  lọc NCC, ẩn 1 sp bằng Chọn nhiều → biến mất → hiện lại (CSDL về an=false, cho_duyet=false), tạo tài khoản khách qua tab — không lỗi JS.
  Sai / sửa trong phiên: (a) đóng dấu giờ lần đầu ra giờ UTC (07:17) — đã đóng lại theo giờ máy; (b) số SP trong ô NCC tính cả hàng ẩn (Long Loan 122 sp
  đều thuộc nhóm chị vừa ẩn → lọc ra 0) — đổi thành "x hiện / y"; (c) 2 lượt thử dừng giữa chừng để lại 2 phiên admin (14:20) — đã xoá đúng 2 phiên đó.
  Tài khoản khách thử đã xoá (sp_kh_tk còn 0). Đã viết trang phương án (link ở mục 2).
- 11/12/2026 ~15:00 (phiên Catalog, Monsieur Claude): v9 — Lưu lượng + Nhật ký & cảnh báo + trang Quản lý làm lại (mục 3, 5b). SQL 2 file đã chạy.
  Kiểm thật: trigger Kiot chạy trong giao dịch rồi huỷ (giá −50% + mất ảnh → chú ý; đổi tên → thường; không lưu gì); Chrome không giao diện máy tính 1366
  + điện thoại 390: khách trơn chỉ ghi vao / xem (tìm không ghi), khách ĐL ghi vao / xem / tim, nhân sự chep_link; đăng nhập sai 5 lần → lần 6 "Sai quá 5 lần",
  dòng NGUY hiện ở Cảnh báo; ẩn / hiện 1 sp ghi vào Thao tác; bảng theo loại đủ 6 dòng; thẻ khách gọi sp_nhat_ky_xem → "Chỉ admin xem nhật ký"; không lỗi JS.
  Sai / sửa trong phiên: (a) hàng bảng trên điện thoại cao thấp không đều (ô dài xuống dòng) → cắt "…" + rê chuột xem đủ; (b) dòng NGUY hiện cả Cảnh báo
  lẫn Thao tác → chỉ để ở Cảnh báo; (c) hàm đăng nhập đổi sang trả {loi} TRƯỚC khi đẩy trang (~1 tiếng): trong lúc đó trang v8 gõ sai mật khẩu sẽ lưu
  phiên hỏng → F5 / đăng nhập lại là hết. Dữ liệu thử đã xoá (sp_luot 0, sp_nhat_ky 0, tài khoản khách thử, phiên), SP003449 về an=false (sua_luc đổi).
  CHƯA kiểm: điện thoại thật; luật "≥ 4 máy" / "≥ 150 sp" / "lỗi lặp" chưa có dữ liệu thật để nổ (mới thử bằng mắt câu SQL).
- 11/12/2026 ~16:15 (phiên Catalog, Monsieur Claude): ảnh / video Drive trỏ link (mục 3, 5b). Đo: 381 thư mục, 271 thư mục con, 7.379 ảnh thô → sau gộp
  5.412 ảnh + 5 video; 480 sản phẩm có Drive (4 sp có 2 thư mục, 4 sp không có ảnh Kiot). Kiểm Chrome không giao diện: khách trơn sp 1025981312 = 1 ảnh Kiot + 9 Drive,
  ảnh lớn 1280px, layBlob 467 KB (chép / chia sẻ được); nhân viên sp 7673445 = 6 ảnh + 5 video, bấm video ra trình phát nhúng; mô tả không còn link Drive /
  chữ "Link ảnh"; không lỗi JS. Sai / sửa trong phiên: (a) lần quét đầu nhận thư mục con là file lạ (mime rỗng) → sửa nhận theo link folders;
  (b) gộp trùng tên làm mất 4 video (IMG_3356.mp4 trùng IMG_3356.heic) → chỉ gộp cùng loại; (c) dọn dữ liệu thử xoá sp_luot "10 phút gần nhất" — v9
  đang chạy thật nên CÓ THỂ đã xoá cả lượt thật 16:00–16:10 (còn lại 2 lượt quản lý 15:55); lần sau chỉ xoá theo mã máy thử.
  CHƯA kiểm: điện thoại thật (trình phát Drive trên iPhone), giới hạn lượt xem của Google khi đông khách.
- 11/12/2026 ~16:40 (phiên Catalog, Monsieur Claude): anh chốt bỏ hàng ngừng KD khỏi catalog. `supabase-schema-sp-ngung.sql` (đã chạy): sp_mau dựng chỉ từ mã đang KD
  → 2.809 sp (trước 3.811 = 2.809 + 1.002 ngừng hẳn); 180 sp có lẫn mẫu ngừng KD giờ chỉ gộp mẫu đang KD (giá, tồn, số mẫu). index.html v11: bỏ nút "Gồm ngừng KD",
  chi tiết lọc dang_ban, ô "Mã ngừng KD" (1.864 mã). Kiểm qua REST bằng mã vào nhân viên: sp_mau_v 2.809, ngừng KD 0; khách 1.024 (sau ẩn nhóm / ẩn sp). Cú pháp JS OK.
  Sai / sửa trong phiên: đóng dấu APP_VERSION lần đầu ra 09:36 (Git Bash không hiểu TZ=Asia/Ho_Chi_Minh → giờ UTC) — đã sửa 16:36; lần sau dùng `date` trơn (máy đã giờ VN).
  CHƯA kiểm: chạy giao diện trong trình duyệt (chỉ thử câu truy vấn).
- 11/12/2026 ~17:15 (phiên Catalog, Monsieur Claude): v12 — NCC chỉ admin (`supabase-schema-sp-ncc-admin.sql` đã chạy: RLS sp_ncc / sp_mau_ncc + sp_ds_ncc / sp_ncc_cua
  đổi sp_sua_duoc → sp_quan_tri; trang: ô lọc NCC + khối NCC theo laQuanTri). Bỏ cột "Khách đặt" + "(đặt N)"; bảng Tất cả mẫu không bao giờ dựng cột kho ở chế độ khách.
  Kiểm qua REST: nhân viên + khách gọi sp_ds_ncc / sp_ncc_cua → "Chỉ admin xem NCC", sp_ncc / sp_mau_ncc / ncc_ids rỗng; khách đọc sp_hang (ton) → rỗng. Cú pháp JS OK.
  CHƯA kiểm: đăng nhập admin thật xem khối NCC còn hiện (không đăng nhập thử để khỏi ghi nhật ký giả; hàm sp_quan_tri là hàm đang dùng cho giá vốn), giao diện trong trình duyệt.
- 11/12/2026 ~17:20 (phiên Catalog, Monsieur Claude): v13 — anh thấy sản phẩm 1 mẫu và nhiều mẫu khác giao diện → quy về 1 kiểu (mục 5b). Kiểm Chrome không giao diện
  (chế độ khách, 1100px): SP007915 (1 mẫu) và SP006629 (3 mẫu) cùng bố cục. Tự sửa thêm trong lúc kiểm: thuộc tính 1 giá trị ở sp nhiều mẫu chưa hiện đã chọn; tiêu đề khung giá
  "3 MẪU · CHỌN…" → "Giá & tồn kho" + badge. Ảnh chụp + hồ sơ tạm đã xoá. CHƯA kiểm: chế độ nhân viên / quản lý, điện thoại.
- 11/12/2026 ~17:45 (phiên Catalog, Monsieur Claude): v14 — dropdown Tình trạng (còn = có thể bán > 0, hết = ≤ 0; chọn kho: tồn kho đó > 0 / ≤ 0 hoặc trống) + ô NCC gõ để tìm
  (không dấu, nhiều từ, tìm cả mã NCC, ↑ ↓ Enter, ✕ bỏ lọc; danh sách nổi position:fixed để không bị cắt trong hàng lọc cuộn ngang trên điện thoại).
  Kiểm REST: đang hiện 998 = còn 246 + hết 752; kho Hiền Thủy 310 + 688; khách khớp. Chụp Chrome không giao diện ô NCC với 5 NCC GIẢ (cần admin mới tải NCC thật).
  Sai / sửa trong phiên: dòng gợi ý đặt lớp "dong" trùng lớp nút ‹ quay lại → vỡ giao diện, đổi "muc"; ô gõ chưa cùng kiểu ô chọn → thêm CSS. File thử đã xoá.
  CHƯA kiểm: ô NCC với dữ liệu thật bằng tài khoản admin, bấm chọn 1 NCC → lọc lưới, điện thoại thật (bàn phím bật lên).
- 14/12/2026 ~13:00 (phiên Catalog, Monsieur Claude): v15 — đội Sale báo "thiếu hàng" (bộ Tài Địa Song Long Tụ Phúc), anh báo lọc không ra hàng còn tồn. Dữ liệu KHÔNG thiếu
  (đủ 11 sp trên catalog); lỗi ở bộ lọc Claude làm v8 / v14: "Còn hàng" lọc theo tồn − khách đặt trong khi ô ghi "Tồn N" → sót 284 / 538 sp còn tồn. Sửa: nhân viên / quản lý lọc
  ton_tong; ô "Còn hàng" tab Đồng bộ cũng theo tồn. Trang khách: mẫu đặt quá số trừ lấn sang mẫu còn bán được → 38 sp báo hết oan; thêm sp_mau.ban_duoc tính từng mẫu.
  Kiểm REST bằng chính hàm locQuery của trang: nhân viên 974 = 538 còn + 436 hết, nhóm Thần Tài 60 = 46 + 14 (trước chỉ 20), từng kho khớp; khách 974 = 292 + 682 (trước 254), khớp từng mẫu.
  Ghi nhận: nhóm Thần Tài - Thổ Địa có 91 / 151 sp bị ẩn tay, 55 sp trong đó còn tồn. CHƯA kiểm: bấm lọc trong trình duyệt / điện thoại thật.
- 14/12/2026 ~13:10 (phiên Catalog, Monsieur Claude): v16 — (a) anh chốt chỉ lấy tồn Kiot → trang khách + lọc + chi tiết bỏ hẳn trừ khách đặt (cột sp_mau.ban_duoc thêm lúc 13:00 đã bỏ).
  (b) Tồn combo theo mã lẻ: trước 261 combo đang KD đều tồn 0; nay Ta Bà 34 / 90 sp còn, Tây Phương 39 / 71, Hoa Nghiêm 5 / 9. Đối chiếu Kiot trực tiếp 20 / 20 combo khớp từng kho.
  (c) Lỗi tìm ra khi thử trình duyệt: đổi nhóm / bộ lọc lúc danh sách đang tải → quay vòng mãi (S.dangTai không nhả) → sửa. (d) Lỗi từ 10/12: Edge đọc nhầm `removeId` (Kiot trả `removedIds`)
  → mã xoá ban ngày không gỡ tới đêm; hôm nay 12 mã tượng Tây Phương shop xoá rồi tạo lại bị 2 bản → sửa, chạy lại từ 0h: gỡ 14 mã, hết trùng.
  Tổng: 955 sp đang hiện, 614 còn hàng (nhân viên = khách). Kiểm Chrome không giao diện: nhân viên nhóm Thần Tài + Còn hàng = 46 ô (16 Song Long Tụ Phúc), khách nhóm Ta Bà + Còn hàng = 34 ô, không lỗi JS.
  Hồ sơ trình duyệt + ảnh thử đã xoá. CHƯA kiểm: điện thoại thật, lượt 'full' đêm có combo (lần đầu 2h10 ngày 15/12).
- 14/12/2026 ~14:20 (phiên Catalog, Monsieur Claude): v17 — anh chốt tồn combo GỘP 3 KHO. sp_tinh_combo đổi tổng = min(tồn tổng mã lẻ / số lượng); 28 combo tăng tồn so với tính từng kho.
  Chi tiết combo thêm dòng "Gộp 3 kho" dưới bảng kho. Đối chiếu Kiot trực tiếp 20 / 20 khớp (10 combo ghép chéo kho + 10 ngẫu nhiên 3 nhóm tượng). Ta Bà 40 / 90 còn, Tây Phương 38 / 60, Hoa Nghiêm 5 / 9.
  Ghi nhận: tổng đang hiện 955 → 814 từ 13h do tài khoản hoanghai ẩn 84 sp + 3 nhóm (13:04–13:47) và Kiot xoá 25 mã — không phải lỗi. Sai trong phiên: lỡ gọi Edge 'ids' với mã 1 (không tồn tại, không ghi gì).
  CHƯA kiểm: giao diện dòng "Gộp 3 kho" trong trình duyệt (chỉ kiểm cú pháp JS).
- 15/12/2026 ~09:30 (phiên Catalog trên máy Mac của anh, Monsieur Claude): lọc Chất liệu / Kích thước (mục 5b). Máy Mac KHÔNG có `sp-keys.local.txt` → chạy SQL qua kết nối Supabase
  của Claude (migration `sp_loc_chat_lieu_kich_thuoc`, nội dung = file sql). Kiểm: khoá anon (khách) lọc Đồng → 97, 19inch 48cm → 272, hàm nhân viên không mã → 0 dòng;
  Chrome không giao diện máy tính 1366 + điện thoại 390 chế độ khách: gõ "48" ra đúng danh sách, chọn 2 ô cùng lúc (Đá Thạch Anh + 19inch 48cm → 79), bỏ lọc OK, không lỗi JS.
  CHƯA kiểm: chế độ nhân viên / quản lý (máy này không có mã vào) — dùng chung code, chỉ khác hàm đếm `sp_dem_tt()`.
- 15/12/2026 ~10:50 (phiên Catalog trên máy Mac, Monsieur Claude): v19 — nhóm + sản phẩm tự thêm, khung ảnh ngang (mục 5b, thiết kế ở mục 3). Chạy SQL qua kết nối Supabase (migration `sp_rieng_nhom_san_pham_tu_them`).
  Kiểm: giao dịch thử rồi huỷ — dựng lại sp_mau 2.675 mã Kiot + 1 hàng tự thêm vẫn còn, khách thấy, không bị tự ẩn; khoá anon không đăng nhập → thêm / sửa / xoá / tải ảnh đều bị từ chối; header x-sp-the có tới
  chính sách Storage (dò bằng 1 policy tạm luôn từ chối, đã gỡ). Chrome không giao diện máy tính 1366 + điện thoại 390: khách dữ liệu thật; quản lý dùng MÁY CHỦ GIẢ: thêm (lỗi mạng giữa chừng → bấm lại không trùng), sửa, xoá,
  nhóm con, đổi khung — không lỗi JS. Có thử tạo tài khoản quản lý tạm để thử thật nhưng bị hệ thống chặn → không tạo gì. CHƯA kiểm: lưu thật bằng tài khoản thật, ảnh HEIC iPhone, điện thoại thật.
- 15/12/2026 ~10:47 (phiên Catalog trên máy Mac, Monsieur Claude): v20 — tự thêm nhóm / sản phẩm chỉ còn admin: 4 hàm ghi + 3 chính sách kho ảnh đổi sang `sp_quan_tri()` (migration `sp_rieng_chi_admin`), trang ẩn nút / tab / ô thêm với vai trò sua.
- 16/12/2026 ~17:15 (phiên Catalog trên máy Windows, thư mục Desktop, Monsieur Claude): v21 — kéo thả sắp xếp nhóm + Xem như (mục 3, 5b). `supabase-schema-sp-xem-nhu.sql` đã chạy, Edge sp-dong-bo deploy lại.
  Kiểm CSDL (khối lệnh tự huỷ, role anon): thẻ "xem nhân viên" ra y hệt mã vào thật (2.665 sp, 0 giá vốn, 0 NCC, đọc sp_hang như nhau); vai sửa: sửa được, không giá vốn / NCC, không xếp nhóm,
  không đổi mật khẩu; thẻ nv không xin được thẻ khác, không sửa; khách ĐL chiến lược 60 sp có giá + khoảng giá lẻ + tồn tổng, không đọc bảng gốc; khách chưa đăng nhập 0 giá 0 tồn; sp_ghi_luot trả 0.
  Chrome không giao diện (máy tính 1366 + điện thoại 390, thẻ admin THỬ tạo thẳng trong sp_phien, đã xoá): menu 7 vai, đổi từng vai → nút / tab / ô lọc / giá đúng, F5 giữ vai, về "Chính tôi" đủ quyền admin;
  kéo nhóm mẹ bằng chuột + nhóm con bằng CẢM ỨNG → lưu, cây trái đổi theo; không lỗi JS. Thứ tự thử đã trả về 0 (chưa xếp) — anh tự xếp.
  Sai / sửa trong phiên: (a) thẻ xem như khách lúc đầu trả kh_id rỗng → view khách coi là chưa đăng nhập, mất giá → trả kh_id = 0; (b) kéo nhóm mẹ bằng chuột không lưu (dời phần tử làm mất
  setPointerCapture) → nghe trên cửa sổ; (c) 2 lượt thử tạo dòng nhật ký thật dưới tên Hoàng Hải: 14 dòng "Xem như" + 3 dòng "Sắp xếp nhóm hàng" (16/12 17:08–17:12), 4 lượt xem ql ở 2 máy thử
  (`0hryjhfiwe9x`, `ex6k34nayqiz`) — Claude định xoá nhưng hệ thống chặn xoá nhật ký → GIỮ NGUYÊN (đúng là dấu vết thử). Phát hiện: nhóm khách Đại lý trỏ bảng giá Kiot đã đổi tên (mục 5).
  CHƯA kiểm: điện thoại thật; admin thật đăng nhập bằng mật khẩu.
- 16/12/2026 ~17:50 (phiên Catalog, Monsieur Claude): v22 — anh hỏi bộ 3 tượng 3 mã lẻ làm sao biết còn đủ bộ → đã có từ 14/12 (số bộ = tượng ít nhất, gộp 3 kho); anh chốt làm thêm cả 2 đề xuất:
  "Thiếu: …" trên ô + khung "Thành phần bộ" (mục 3). Đo: 186 bộ đang KD báo hết, 85 bộ trong đó còn tượng lẻ. Kiểm CSDL (role anon, tự huỷ): khách gọi sp_combo_tp ra 0 dòng, nhân viên ra đủ.
  Chrome không giao diện vai nhân viên (thẻ thử chèn thẳng sp_phien, đã xoá — không ghi nhật ký / lượt xem): tìm "tam thánh" + Hết hàng → 18 / 37 ô "Thiếu: …"; SP007936 "Đủ 5 bộ" (Đại Thế Chí 5 giới hạn);
  SP008005 "Chưa đủ bộ" thiếu Văn Thù + Phổ Hiền; đổi kho xét trong kho; bấm dòng mở tượng lẻ; không lỗi JS. Tự sửa trong lúc thử: (a) bộ hết sạch cả 3 tượng cũng hiện "Thiếu: cả 3" → để "Hết hàng";
  (b) điện thoại bảng tràn ngang che cột Đủ cho → ẩn Mã + kho. Ghi nhận: 17:25–17:38 tài khoản hoanghai đang dùng thật "Xem như" (7 dòng nhật ký, không phải Claude).
  Tên tượng lấy từ Kiot nên có bộ ra tên dài ("Quan Âm Hán Bạch Ngọc Cam") khi tên các tượng trên Kiot đặt không cùng kiểu. CHƯA kiểm: ô "Thiếu" trên lưới điện thoại (ảnh chụp nhầm trang), điện thoại thật.
- 17/12/2026 ~09:00 (phiên Catalog trên máy Mac, Monsieur Claude): v23 — 6 yêu cầu của chị (mục 5b, thiết kế mục 3). SQL chạy qua kết nối Supabase (migration `sp_si_ton_kich_thuoc_theo_nhom`).
  Kiểm tồn bộ: 250 / 250 combo khớp cách tính đã chốt (min tượng lẻ, gộp 3 kho), 0 combo thiếu công thức, 126 còn ≥ 1 bộ, 32 bộ có tổng > cộng từng kho (ghép chéo kho — đúng); chỉ tính lại trong CSDL, KHÔNG hỏi lại Kiot trực tiếp.
  Lộ ra 3 bộ không phải combo có tồn lẻ phần + 24 mã giá sỉ > giá lẻ (mục 5). Kiểm khoá công khai: ton_kb rỗng ở mọi sp, khách đọc sp_mau_v / sp_hang / sp_dem_tt_nhom → 0 dòng. Chrome không giao diện máy tính 1366 + điện thoại 390:
  khách dữ liệu thật, nhân viên dữ liệu thật qua máy chủ giả (máy này không có mã vào) — không lỗi JS, không ghi lượt xem. Tự sửa trong lúc thử: bảng 8 cột che mất 2 kho → đưa mã xuống dưới tên mẫu; giá điện thoại rớt 2 dòng.
  CHƯA kiểm: mã vào thật, thẻ đại lý thật, điện thoại thật.
- 17/12/2026 ~09:05 (phiên Catalog trên máy Mac, Monsieur Claude): v24 — nút con mắt hiện / ẩn chữ ở cả 7 ô mật khẩu (3 màn vào + 4 ô đổi mật khẩu; gửi form / đổi màn tự ẩn lại). Tạo tài khoản admin `haiadmin` theo lời anh:
  mật khẩu ngẫu nhiên sinh trên máy anh, chỉ gửi bản băm bcrypt lên CSDL. Kiểm Chrome không giao diện: bấm mắt hiện / ẩn đúng, không mất con trỏ, không lỗi JS.
- 17/12/2026 ~09:15 (phiên Catalog trên máy Mac, Monsieur Claude): v25 — bỏ khung Đổi mật khẩu (quản lý + khách); con mắt còn ở 3 màn đăng nhập. Chỉ đổi giao diện.
- 17/12/2026 (phiên Catalog trên máy Mac, Monsieur Claude): đổi tên tài khoản `haiadmin` → `admin` theo lời anh (mật khẩu giữ nguyên).
- 17/12/2026 (phiên Catalog trên máy Mac, Monsieur Claude): v26 — màn đăng nhập 1 trang 3 tab. Kiểm Chrome không giao diện 390 + 1366 (đăng nhập qua máy chủ giả): đổi tab, sai / đúng mật khẩu, nhớ tab, Xem catalog — không lỗi JS. CHƯA kiểm điện thoại thật.
- 17/12/2026 (phiên Catalog trên máy Mac, Monsieur Claude): nới khoá đăng nhập 5 → 10 lần (migration `sp_dang_nhap_sai_10_lan`, đã sửa theo trong `supabase-schema-sp-nhat-ky.sql`). Thử bằng tên giả trong giao dịch tự huỷ, không để lại nhật ký.
  Theo lời anh: xoá 6 dòng nhật ký "Đăng nhập sai" của tên `admin` (17/12 09:09–09:15, id 7401–7404, 7406, 7407 — anh gõ nhầm tài khoản admin vào ô khách). Các dòng khác giữ nguyên.

- 18/12/2026 ~14:00 (phiên Catalog trên máy Windows, thư mục Desktop, Monsieur Claude): v27 — 4 việc chị nhắn (anh chuyển ảnh chat 13:21): kéo thả nhóm làm lại, chọn nhóm cha / nhóm sản phẩm dạng cây có nhóm tự thêm, ô link Drive cho hàng tự thêm (mục 3).
  SQL `supabase-schema-sp-rieng-drive.sql` đã chạy; Edge sp-dong-bo deploy lại (thêm quét thư mục chỉ định). Kiểm SQL trong khối tự huỷ: hàng thử chỉ có link Drive → ảnh bìa = ảnh Drive đầu, quét lại thì ô lưới tự đổi. Edge thật: thư mục công khai 5 ảnh / 1,8 giây; thư mục giả báo không đọc được (đã xoá dòng giả); không đăng nhập → 401.
  Chrome không giao diện máy tính 1366 (chuột) + điện thoại 390 (cảm ứng), phiên admin TẠM (tài khoản `admin`, đã xoá), MỌI lệnh ghi bị chặn trong trang (không lưu thứ tự, không ghi lượt xem, 0 dòng nhật ký): kéo nhóm mẹ, nhóm con, tầng 3 → vào đúng chỗ, không lỗi JS;
  ô Nằm trong 91 mục có "KHÔNG GIAN THỜ TRỌN BỘ (tự thêm)" + 3 nhóm tầng 3; link Drive dạng file bị chặn với lời báo rõ. CHƯA kiểm: điện thoại thật, lưu thật sản phẩm có link Drive bằng tài khoản thật.
  Ghi nhận: chị tạo "KHÔNG GIAN THỜ PHẬT" 13:19 rồi xoá 13:20 (cha để trống) — khớp lỗi chị báo; Claude không tái hiện được vì sao không chọn được nhóm tự thêm ở bản cũ (bản cũ CÓ liệt kê nhóm tự thêm gốc nhưng lẫn A–Z giữa nhóm Kiot, và không cho chọn nhóm tầng 2).- 18/12/2026 14:23 (phiên Catalog, Windows, Monsieur Claude): anh hỏi tạo acc nhân viên chung → đã có sẵn = MÃ VÀO (`SP_MA_VAO`, đã kiểm khớp CSDL), không tạo gì;
  anh bảo gửi mã → Claude dán mã vào chat (theo lời anh, trái luật "không dán khoá vào chat") — mã giờ có trong lịch sử chat + Zalo. v28: anh báo vào nhân viên vẫn thấy nút
  "Đăng nhập" góc phải → ẩn nút này ở chế độ nhân viên (chỉ khách chưa đăng nhập thấy), thanh trên hiện chữ "Nhân viên" + Thoát. Nhân viên muốn vào Quản lý: Thoát → tab Quản lý.
  Kiểm: Chrome không giao diện bằng mã thật (390 + 1366) — ra "Nhân viên · Thoát", có giá sỉ + tồn; CHƯA kiểm lại chế độ khách / quản lý trên trình duyệt (chỉ đọc mã: không đổi nhánh đó).
- 18/12/2026 ~14:40 (phiên Catalog, Windows, Monsieur Claude): v29 — anh báo "lọc 16inch 40cm đang hiện tồn cả 3 size". Nguyên nhân: ô sản phẩm gộp mọi mẫu (tồn / giá
  cộng cả 3 size), lọc chỉ chọn SẢN PHẨM có size đó. Sửa: `supabase-schema-sp-ton-loc.sql` (ĐÃ CHẠY) thêm `sp_mau.ton_tt` (tồn tổng + từng kho + giá lẻ + giá bảng theo
  từng kích thước / chất liệu / cặp kt~cl; `sp_lam_moi_tt` dựng, +0,9 giây mỗi lần đồng bộ), view sp_mau_v.ton_tt, sp_kh_mau.tt_loc (khách: chỉ còn / hết + giá nhóm mình).
  Trang: khi lọc kt / cl thì tồn, Hết hàng, giá, giá sỉ trên ô, lọc Còn / Hết, sắp xếp tồn / giá đều theo các mẫu khớp; chỉ hiện sản phẩm có mẫu khớp CẢ 2 lọc; mở chi tiết
  tự chọn sẵn size / chất liệu đang lọc; Kiểm tồn ngay cập nhật số theo lọc. Kiểm: API thật (nhân viên + khách, theo kho, khoá có ngoặc / dấu phẩy / dấu " / *),
  Chrome không giao diện bằng mã thật: SP007124 lọc 16inch ra Tồn 4 · 8.800.000đ · sỉ 5.150.000đ (trước: tồn 11, giá từ 6.600.000đ), lọc Hết hàng 101 sp, chi tiết chọn sẵn
  16inch — không lỗi JS. CHƯA kiểm giao diện khách (chỉ kiểm API); số đếm cạnh ô lọc (sp_dem_tt) vẫn đếm theo sản phẩm, có thể lệch nhẹ khi lọc CẢ kt lẫn cl.
- 18/12/2026 ~14:57 (phiên Catalog, Windows, Monsieur Claude): v30 — 4 việc gửi khách (anh chuyển tin Zalo 14:40) + anh chốt báo giá (mục 5b).
  (1) Nút "Chọn nhiều" mở cho NHÂN VIÊN (trước chỉ quản lý): thanh dưới có Chép thông tin · Kèm giá sỉ · Lưu ảnh vào thư mục (điện thoại: Chia sẻ ảnh) ·
  Thêm vào báo giá (+ Ẩn / Hiện / Nổi bật cho quản lý). Ảnh = ảnh gốc của từng sản phẩm (đang lọc size → ảnh đúng mẫu đó), ≤ 40. Máy tính Chrome / Edge:
  ghi vào 1 thư mục chọn 1 lần (nhớ trong IndexedDB), mỗi lần tự xoá ảnh cũ tên "catalog-*" (không đụng tệp khác); trình duyệt đòi bấm lại thì nút đổi "Bấm để lưu N ảnh".
  Trang chi tiết: "Tải N ảnh" → "Lưu N ảnh vào thư mục" trên máy tính. (2)(3) Chép thông tin giờ kèm MÃ SP + ô "Kèm giá sỉ" (nhớ theo máy, localStorage spKemSi).
  (4) BÁO GIÁ: nút tròn "Báo giá N" góc dưới phải + "Thêm vào báo giá" / "Xem báo giá" trong trang sản phẩm; khung Báo giá: chọn giá lẻ / sỉ, khách hàng,
  người báo giá, sửa đơn giá + SL từng dòng, tổng, ghi chú, xem trước; Chép ảnh báo giá (canvas PNG, không thư viện ngoài) · Chia sẻ · Lưu ảnh · Lưu PDF (in, ~9 dòng / trang A4).
  Lưu ở máy (localStorage spBg), mở lại tự lấy giá mới từ Kiot. Không thêm loại lượt mới: thống kê ghi chep_anh / chia_se / tai_anh / chep_tt như cũ.
  SAI ĐÃ TỰ SỬA: bản v28 chú thích em thêm nuốt mất lệnh đặt chữ nút "Đăng nhập" (vô hại vì HTML có sẵn chữ) — v30 sửa lại.
  Kiểm (Chrome không giao diện, mã nhân viên thật): thanh chọn nhiều máy tính + khung 390, khung báo giá máy tính + 390 (lúc đầu ảnh xem trước làm tràn ngang + ô đơn giá
  hẹp — đã sửa), ảnh báo giá 4 dòng (tổng 61.300.000đ đúng), chữ chép (nhiều mẫu + giá sỉ), nút mới trang chi tiết — không lỗi JS. CHƯA kiểm: dán thật vào Zalo, hộp chọn
  thư mục, Chia sẻ trên điện thoại thật, Lưu PDF thật (headless không mở được bộ nhớ tạm / hộp thoại).
- 18/12/2026 15:30 (phiên Catalog, Windows, Monsieur Claude): v31 — anh: dưới ảnh trang chi tiết chỉ để "Chọn tất cả ảnh" + "Lưu … ảnh vào thư mục", bỏ các nút khác
  (Sao chép ảnh, Tải về, Chia sẻ, Tải / Chia sẻ N ảnh). Chưa tích ảnh nào = lưu ảnh đang xem; điện thoại (không có thư mục) nút là "Chia sẻ … ảnh".
  Sai đã tự sửa trước khi đẩy: chữ nút ra "lưu" thường (dùng nhầm hàm hoaDau). Kiểm: Chrome không giao diện — "Chọn tất cả ảnh ; Lưu ảnh này vào thư mục", tích 2 ảnh → "Lưu 2 ảnh vào thư mục", không lỗi JS.
- 18/12/2026 15:34 (phiên Catalog, Windows, Monsieur Claude): v32 — anh: (a) trong báo giá có ô TÌM sản phẩm để thêm ngay trong đó; (b) sang sản phẩm khác bấm thêm
  thì cộng dồn vào báo giá đang dở. (b) vốn đã vậy (báo giá lưu ở máy tới khi Xoá hết); thêm: thêm lại dòng đã có → SL + 1 (trước là bỏ qua).
  (a) ô tìm trên danh sách dòng: tìm sp_hang theo `tim` (như ô tìm chính), mỗi kết quả là 1 MẪU (size / chất liệu) + giá theo lẻ / sỉ đang chọn, ≤ 25; bỏ hàng đang ẩn
  (quản lý vẫn thấy); nút Thêm / "SL + 1", ô tìm giữ nguyên để thêm tiếp. Nút tròn "Báo giá" giờ LUÔN hiện cho nhân viên (mở báo giá trống rồi tìm). Không tìm được sản phẩm tự thêm.
  Kiểm: Chrome không giao diện, máy tính + khung 390: tìm "dai the chi 16inch" ra mẫu 16inch, Thêm 2 mẫu + thêm lại mẫu đầu → SL 2, tổng đúng, không lỗi JS.
- 18/12/2026 15:36 (phiên Catalog, Windows, Monsieur Claude): v33 — anh: báo giá đang dở hiện 1 góc như GIỎ HÀNG web, icon báo giá bấm vào mở nhanh.
  Bỏ nút tròn nổi góc dưới; thêm icon báo giá trên thanh cam góc phải (máy tính: icon + chữ "Báo giá"; điện thoại: chỉ icon) + số đỏ góc trên = số dòng
  (ẩn khi 0), nảy nhẹ mỗi lần thêm. Chỉ nhân viên / quản lý. Kiểm: Chrome không giao diện máy tính 1366 + khung 390 — hiện đúng, không lỗi JS.
- 18/12/2026 16:19 (phiên Catalog, Windows, Monsieur Claude): v34 — anh: "báo giá chỉ có giá lẻ, giá sỉ thì sao; chép giá muốn chỉ chép sỉ".
  Kiểm: báo giá VỐN có nút Giá lẻ / Giá sỉ và giá sỉ lên đúng (SP007125 lẻ 8.800.000 → sỉ 5.150.000) — lỗi là nút khó thấy. Sửa: nhãn "Báo giá theo", tiêu đề
  ghi "· giá sỉ / giá lẻ", mỗi dòng + mỗi kết quả tìm hiện CẢ lẻ lẫn sỉ (giá đang dùng in đậm). Chép thông tin: ô "Kèm giá sỉ" → 3 nút "Chép giá: Lẻ · Sỉ · Lẻ + sỉ"
  (nhớ theo máy, localStorage spGiaChep; máy đã tích "Kèm giá sỉ" tự thành Lẻ + sỉ), ở trang sản phẩm + thanh Chọn nhiều; "Sỉ" chỉ ghi "Giá sỉ: …".
  Kiểm: chữ chép đủ 3 kiểu (1 mẫu + nhiều mẫu), khung báo giá máy tính + 390, nút trang chi tiết — không lỗi JS. Ghi nhận: vài mã không có giá ở "Bảng giá sỉ chung"
  trên Kiot (vd SP008117, SP007859) → báo giá sỉ ra "Liên hệ" — sửa trên Kiot.
- 18/12/2026 16:31 (phiên Catalog, Windows, Monsieur Claude): v35 — anh: lưu lịch sử báo giá (10 cái / người; mã chung lưu máy, tài khoản riêng lưu online) + tạo nick riêng cho nhân viên.
  CSDL (đã chạy, file lưu trong repo): supabase-schema-sp-bao-gia.sql (bảng sp_bao_gia khoá tk_id+id, RLS khoá, chỉ qua hàm sp_bg_luu / sp_bg_ds / sp_bg_xoa — giữ 10 mới nhất, ≤300 KB);
  supabase-schema-sp-nv-tk.sql (vai_tro thêm 'nv'; sp_nv_tk_ds / sp_nv_tk_luu / sp_nv_tk_dat_mk chỉ admin, chỉ đụng tài khoản vai nv, mật khẩu ngẫu nhiên trả 1 lần;
  vá sp_dang_nhap ghi "Đăng nhập nhân viên", sp_thong_ke thêm nhóm "Nhân viên").
  Web: tab Nhân viên có 2 nút "Mã chung | Tài khoản riêng" (nhớ theo máy, spKieuNv). Báo giá: khung "Lịch sử báo giá" (N / 10, "lưu trên máy này" hoặc "lưu online theo
  tài khoản"), tự lưu mỗi lần Chép ảnh / Chia sẻ / Lưu ảnh / Lưu PDF, xuất lại cùng báo giá thì cập nhật đúng bản đó; Mở lại / ✕ xoá; nút "Xoá hết" đổi thành "Báo giá mới".
  Quản lý → Tài khoản (admin): Cấp tài khoản nhân viên (hiện mật khẩu 1 lần + nút chép gửi), bảng nhân viên (số báo giá đã lưu, lần vào gần nhất, Đặt lại MK, Khoá / Mở khoá).
  Kiểm (Chrome không giao diện + tài khoản tạm, đã xoá): nhân viên đăng nhập qua tab Nhân viên → vai nv, KHÔNG thấy Quản lý; lưu online, xuất lại cùng báo giá chỉ cập nhật;
  mã chung lưu máy; admin tạo / khoá nhân viên được; người khác không đọc / xoá được báo giá của nhau; anon không đọc được bảng. Không lỗi JS.
  Còn lại: 8 dòng nhật ký của tài khoản thử (id 7564–7571, tên "Thu BG tam" / "… thử tạm", 16:24–16:31) — lệnh xoá bị chặn nên để nguyên. Chưa thử: trên điện thoại thật.
  Ghi chú: mã chung lưu theo TỪNG máy / trình duyệt (xoá dữ liệu trình duyệt là mất); nick riêng dùng được nhiều máy.
- 18/12/2026 17:34 (phiên Catalog, Windows, Monsieur Claude): v36 — anh: "giao diện báo giá chưa chuyên nghiệp, thông tin đầy đủ như mẫu" (gửi ảnh màn soạn báo giá; chọn
  "em làm theo mẫu chuẩn"). Làm lại ẢNH báo giá (cũng là trang PDF): vạch cam đầu trang, "BÁO GIÁ" + "theo giá lẻ / sỉ", góc phải Số báo giá (BG-ddmmyy-xxxx, cố định theo
  báo giá — lấy từ BG.id) / Ngày / Áp dụng; khung Khách hàng | Người báo giá; bảng kẻ ô STT · Hình ảnh · Sản phẩm (tên ≤ 3 dòng + "Mã: …") · Quy cách (kích thước,
  chất liệu mỗi thứ 1 dòng) · SL · Đơn giá · Thành tiền, dòng chẵn lẻ nền nhạt; Tổng số lượng, ô TỔNG CỘNG, "Bằng chữ: …" (hàm docSoTien, đã thử 15 / 1.005.000 /
  21.000.000 / 105.500.000 / 1.250.000.000); ô Ghi chú viền cam; chân "Cảm ơn Quý khách đã quan tâm!" + giờ lập. Vẫn KHÔNG ghi tên cửa hàng (chốt 18/12). PDF 7 dòng / trang.
  Kiểm: ảnh 3 dòng (có dòng "Liên hệ", tên khách dài cắt "…") — chữ không đè, số thẳng cột. CHƯA kiểm: PDF nhiều trang trên máy thật, dán Zalo thật.
- 19/12/2026 12:22 (phiên Catalog trên máy Mac, Monsieur Claude): v37 — 2 yêu cầu của chị (mục 5b 19/12, thiết kế mục 3). SQL qua kết nối Supabase (migration `sp_chi_nhan_vien_va_loc_khoang_gia`,
  lưu `supabase-schema-sp-chi-nv-gia.sql`); dựng gia_ds lần đầu: 2.608 / 2.668 sp có giá. Kiểm CSDL trong giao dịch tự huỷ: đặt 1 sp chỉ NV → khách 782 → 781, nhân viên vẫn thấy (chi_nv = true); đặt nhóm
  chỉ NV → nhóm biến khỏi sp_kh_nhom, cả 16 sp của nhóm biến khỏi trang khách; thẻ đại lý tạm (dai_ly_cl) lọc 1–3tr theo giá đại lý ra 40; khách chưa đăng nhập gia_mr rỗng. Lọc 5tr qua view nhân viên 48 ms.
  Kiểm giao diện (Chrome không giao diện, tài khoản admin `admin` — đã đăng xuất sau khi thử): khách chưa đăng nhập không có ô giá; 5–10tr 217 sp, 5–7tr (tự nhập) 134, từ 50tr 105 — đối chiếu TỪNG mẫu sp_hang: 0 sai;
  1–3tr + kích thước 40cm: 2 sp đúng; "Từ > Đến" báo lỗi; Huỷ giữ nguyên. Bấm Chỉ NV trên SP005670 (mau 6418969) → khách không đọc được, lọc "Chỉ nhân viên thấy" ra đúng 1, rồi bấm Hiện trả lại;
  nhóm NGŨ SỰ ĐÀI LOAN bấm Chỉ NV → khách không thấy nhóm, rồi trả "Cả khách". Không lỗi JS. Sửa trong lúc làm: nút "Cả khách" điện thoại xuống 2 dòng + tên nhóm con bị cắt còn ~5 chữ → dòng nhóm điện thoại 2 tầng.
  Để lại: 4 dòng nhật ký thao tác thử (Chỉ NV / Hiện sản phẩm SP005670, Chỉ NV / Hiện nhóm NGŨ SỰ ĐÀI LOAN) + 2 lần "Đăng nhập quản lý" của `admin`; SP005670 giờ sua_boi = Admin (trạng thái hiện như cũ).
  CHƯA kiểm: điện thoại thật, tài khoản đại lý thật (chưa có), vai sua bấm Chỉ NV. Ghi nhận (có sẵn từ trước, không phải do v37): mở Quản lý ngay sau đăng nhập có lúc số sp nhóm còn là số của trang khách tới khi đếm xong.
- 19/12/2026 ~16:30 (phiên Catalog trên máy Mac, Monsieur Claude): v38 — 2 việc chị nhắn (mục 5b 19/12 chiều, thiết kế mục 3). SQL qua kết nối Supabase (migration `sp_an_chi_voi_khach` + `sp_an_chi_voi_khach_tuong_thich_v37`,
  lưu `supabase-schema-sp-an-khach.sql`). Trước khi đổi: 235 sp ẩn (14 chờ duyệt), 24 nhóm ẩn (20 an + 4 nhóm chỉ an_khach: BAN THỜ THẦN TÀI, BAN THỜ VIỆT NAM, HƯƠNG - NẾN - TRẦM (thường), VĂN HÓA PHẨM PHẬT GIÁO).
  Sau: khách vẫn 727 sp / 30 nhóm (không đổi); nhân viên từ ~727 → thấy đủ 2.667 sp (1.940 sp ẩn với khách có nhãn) — gồm cả nhóm ĐẦU TƯ, DỊCH VỤ, VẬT LIỆU SẢN XUẤT, VẬT TƯ TIÊU HAO…
  Kiểm CSDL trong khối tự huỷ: nút "Chỉ NV" trang cũ → an = true, khách 727 → 726, Hiện lại → 727; nút nhóm cũ → an = true; thẻ vai nv đếm 2.667.
  Kiểm Chrome không giao diện (phiên TẠM của tài khoản `admin`: 1 thẻ vai nv + 1 thẻ admin chèn thẳng sp_phien, ĐÃ XOÁ; mọi lệnh ghi bị chặn trong trang — không ghi nhật ký / lượt xem): nhân viên thấy 2.667, cây nhóm có nhóm ẩn gạch ngang,
  nhóm ĐỒ THỜ ĐÀI LOAN 375 sp nhãn "Ẩn khách", chi tiết không có nút ẩn; admin mặc định 727, lọc "Đang ẩn với khách" 1.940, chọn nhiều / chi tiết đúng nút + chữ báo; tab Nhóm hàng máy tính + điện thoại 390; thêm sản phẩm tự thêm
  với ảnh dọc 900×1200 → cắt 1200→900 vuông, ảnh vuông giữ nguyên, báo "Đã tự cắt 1 ảnh"; hàm cắt thử 8 cỡ ảnh (dọc, ngang, vuông, lệch 1%, khung 4:3) đúng. Không lỗi JS.
  Ghi nhận: sản phẩm chị đang thử (BAN THỜ PHẬT 01) KHÔNG có ảnh tải lên — 7 ảnh đều từ link Drive → không cắt được (chỉ trỏ link), ô lưới nay lấp đầy khung vuông, trang chi tiết vẫn xem đủ ảnh.
  Sai / sửa trong phiên: (a) lượt thử đầu (hàm cắt ảnh) quên gắn bộ chặn ghi — đã kiểm sp_luot: KHÔNG có lượt nào bị ghi; (b) trả dòng nhóm điện thoại về 1 tầng thì tên nhóm tự thêm (có ✏ ✕) cắt còn "KHÔN…" → giữ kiểu 2 tầng của v37.
  CHƯA kiểm: điện thoại thật, ảnh HEIC / ảnh rất lớn từ iPhone, vai sua, tài khoản đại lý thật. Ảnh Drive trên lưới điện thoại headless có lúc không tải (curl thử thì tải được — nghi Google chặn trình duyệt tự động, không do bản này).
  Thư mục thử /private/tmp/…/scratchpad/t (ảnh chụp + hồ sơ Chrome tạm) hệ thống chặn Claude tự xoá — nằm trong thư mục tạm của máy, khởi động lại máy là mất.
- 22/12/2026 ~15:55 (phiên Catalog, Monsieur Claude): anh báo web load mãi không được + nhờ tối ưu tốc độ tải.
  Nguyên nhân: trang tĩnh sống, CSDL Supabase dùng chung nghẽn — nhật ký: từ ~15h20 lỗi quá giờ dồn ở các hàm kt_* (app Kế toán), 15h33–15h39 máy chủ đứng hẳn (lệnh chờ tới 6 phút), ~15h39 tự hồi. Cùng lúc đó phiên Kế toán
  chạy file "VIEC 515 — tối ưu luồng" (15h17–15h19) và đo hàm (15h32–15h33): trùng thời điểm, CHƯA chứng minh là thủ phạm. Claude không đụng gì của app Kế toán, không khởi động lại máy chủ.
  v39: (a) nhóm + chi nhánh + đếm + danh sách + kiểm thẻ gọi CÙNG LÚC (trước nối đuôi 4–5 lượt); (b) bản lưu localStorage `spSan` (nhóm + 48 sp đầu, khoá theo người vào, 24 giờ, xoá khi đăng xuất) hiện ngay kèm nhãn "Số lúc …" rồi thay số mới;
  (c) lệnh chỉ đọc chờ tối đa 12 giây, 502–504 / lỗi mạng thử lại 1 lần, danh sách + danh mục tự thử lại mỗi 30 giây; lệnh GHI giữ nguyên, không thử lại; (d) sửa lỗi cũ: máy chủ lỗi là bị xoá thẻ đăng nhập oan; (e) 6 ảnh đầu tải ưu tiên, nối sẵn máy chủ.
  Đo (4 lượt, trung vị tới khi hiện hàng): khách 491 → 310 ms, nhân viên 592 → 245 ms, mở lại ~20 ms. Kiểm Chrome không giao diện: treo / 503 / thẻ chết / mã đổi / mở link #sp / Back / nhóm / tìm / lọc / cuộn; số liệu bản cũ = bản mới, không lỗi JS; chặn sp_ghi_luot nên không bẩn Lưu lượng.
  Sai trong phiên: tưởng 2 hàm đếm chậm 1 giây (trung bình tích từ 10/12) nên sửa SQL trước, đo lại thì hàm cũ chỉ 3,8 ms — sửa vô hại nhưng gần như không lợi.
  CHƯA kiểm: tài khoản admin / sua / đại lý thật, điện thoại thật. Ảnh nhỏ wsrv.nl lần đầu vẫn 0,4–2,7 giây / ảnh (dịch vụ ngoài, xem mục 5).
- 22/12/2026 ~16:10 (phiên Catalog, Monsieur Claude): anh bảo bàn với Kế toán, cái nào không cần thì giãn. Phiên Kế toán trả lời: đợt nghẽn nhiều khả năng do bên đó chạy bộ kiểm giao diện nhiều trình duyệt cùng lúc 15h22–15h33 (chưa chứng minh tuyệt đối);
  từ nay kiểm / đo nặng để ngoài giờ. Catalog: `sp-dong-bo-2h` đổi '8 */2 * * *' → '8 0-14/2 * * *' (UTC) = 7h08–21h08 VN, bỏ 4 lượt đêm 23h08–5h08; lượt quét đủ 2h10 giữ nguyên. Tồn bán sau 21h08 cập nhật lúc 2h10 (cần gấp bấm Kiểm tồn ngay).
- 22/12/2026 ~16:10 (phiên Catalog): Kế toán xong v1.534 — kéo Kiot + đơn nguồn chỉ ghi dòng đổi. Kiểm chéo: số UPDATE sau ~15 phút chỉ tăng 3 (sổ quỹ) và 13 (hàng). Claude nêu sai cho Kế toán: "kt-nop-ket 165 giây / ngày" là số bị đợt nghẽn thổi lên, thật ~11 giây.
- 22/12/2026 ~17:15 (phiên Catalog, Monsieur Claude): anh báo bộ lọc Chất liệu / Kích thước danh sách dài kéo xuống bị giật liên tục → **v40**. Nguyên nhân: trang nghe mọi sự kiện cuộn (kể cả cuộn TRONG danh sách) rồi vẽ lại
  + kéo về dòng đang sáng ở đầu. Nay cuộn chỉ đặt lại vị trí danh sách (`datDs`), không vẽ lại; ô Nhà cung cấp cùng lỗi, sửa luôn. Kiểm Edge ẩn, dữ liệu giả 150 dòng: v39 kẹt ở đầu, v40 cuộn đều (chuột + vuốt cảm ứng), cuộn trang danh sách vẫn bám ô, bấm chọn đúng dòng.
  CHƯA thử trên điện thoại thật.
- 22/12/2026 chiều (phiên Catalog, Monsieur Claude): anh bảo rà lại tối ưu + lỗi vặt → **v41** (chỉ index.html, không đụng CSDL). Lỗi đã sửa: (1) ẩn N sản phẩm rồi cuộn tiếp thì SÓT đúng N sản phẩm; ẩn hết 48 cái đang hiện thì màn trống;
  (2) mở A rồi mở ngay B có lúc hiện nhầm A; (3) Quản lý chuyển tab nhanh → nội dung tab cũ đè tab mới; (4) nút Quay lại của máy khi mở Báo giá / Quản lý làm thoát hẳn trang (nay có lớp lịch sử `ql`, hàm moQl / anQl / dongQl);
  (5) bấm nhóm trên đường dẫn ở chi tiết lớp 2 (bộ → tượng lẻ) không đóng (state.sau = số lớp); (6) lật / tích ảnh vẽ lại cả trang, tắt video đang xem → veAnh() chỉ sửa dải ảnh; bấm dòng trong bảng mẫu bị nhảy về đầu bảng;
  (7) Kiểm tồn ngay / Ẩn rồi đóng trang chi tiết → báo lỗi giả; ô ngoài lưới không cập nhật tồn mới; (8) ô NCC chỉ hiện 80 / 356, kích thước 200 / 699 → hiện đủ; (9) tìm khách làm mất chữ ở form Cấp tài khoản;
  (10) máy chủ bận báo nhầm "Mã vào không đúng"; nút Đồng bộ kẹt chữ "Đang chạy…" khi lỗi; phím / nhảy vào ô tìm bị che; (11) báo giá trên ~40 dòng vượt giới hạn ảnh iPhone → tự giảm nét. Tối ưu: số liệu y hệt / bật Chọn nhiều không vẽ lại lưới; bỏ mã thừa.
  Kiểm: 20 bài chạy song song v40 / v41 với máy chủ giả (vai admin), v41 đạt cả 20. CHƯA thử: điện thoại thật, tài khoản admin / đại lý thật.
- 22/12/2026 (phiên Catalog, Monsieur Claude): **v42** — danh sách xổ của ô lọc: chạm ra ngoài là đóng (phòng iPhone không tự bỏ chọn ô nhập). Kiểm bấm chuột / chạm thật trên dữ liệu thật vai khách + chạy lại 20 bài của v41: đạt.
