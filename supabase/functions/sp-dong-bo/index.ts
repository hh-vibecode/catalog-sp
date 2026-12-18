// EDGE FUNCTION sp-dong-bo — kéo HÀNG HOÁ KiotViet vào bảng sp_* cho app Catalog sản phẩm (hh-vibecode/catalog-sp).
// CHỈ ĐỌC Kiot (GET). Ghi bảng sp_* bằng service_role. Monsieur Claude 10/12/2026
//
// Kiểu chạy (body JSON):
//   {kieu:'moi'}            — hàng Kiot sửa từ mốc lần trước (lùi 20 phút cho chắc) + quét lại toàn bộ tồn + mã đã xoá. pg_cron 2 tiếng / lần (anh chốt 10/12).
//   {kieu:'full', tu?, phien?} — quét lại toàn bộ. Mỗi lượt xử lý tối đa TRANG_MOI_LUOT trang rồi tự gọi lượt sau (tránh quá giờ / CPU);
//                             lượt cuối đánh dấu mã không còn trên Kiot (sp_danh_dau_xoa). pg_cron 2h10 VN hằng đêm.
//   {kieu:'ids', ids:[..]}   — "Kiểm tồn ngay": lấy trực tiếp từ Kiot ≤ 40 mã (các biến thể của 1 sản phẩm), trả dòng mới về trang.
//   {kieu:'ncc', tu?, phien?} — quét lại toàn bộ PHIẾU NHẬP + NCC (suy ra NCC từng sản phẩm, supabase-schema-sp-ncc.sql). Lượt 'full'
//                             cuối tự gọi (hằng đêm); lượt 'moi' chỉ lấy phiếu nhập / NCC sửa từ mốc. (chị yêu cầu lọc theo NCC 11/12)
//   Lượt 'moi' cũng quét danh sách file các thư mục Drive (trong mô tả Kiot) quá 20 tiếng chưa quét -> sp_drive_tep. {kieu:'drive', gio?} quét tay (admin).
// Ai được gọi: pg_cron (header x-sp-cron = secret SP_CRON_KEY); người có MÃ VÀO (x-sp-mk): chỉ 'ids';
//   tài khoản Catalog (x-sp-the, bảng sp_tai_khoan / sp_phien): 'moi' + 'ids', admin thêm 'full'. (10/12: bỏ tài khoản app MKT)
// Secrets: SP_KIOT_CLIENT_ID, SP_KIOT_CLIENT_SECRET, SP_KIOT_RETAILER, SP_CRON_KEY (+ SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY có sẵn).
import { createClient } from 'jsr:@supabase/supabase-js@2';

const SB_URL = Deno.env.get('SUPABASE_URL') ?? '';
const SRV = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
const KID = Deno.env.get('SP_KIOT_CLIENT_ID') ?? '';
const KSEC = Deno.env.get('SP_KIOT_CLIENT_SECRET') ?? '';
const RET = Deno.env.get('SP_KIOT_RETAILER') || 'sieuthidotho285';
const CRON = Deno.env.get('SP_CRON_KEY') ?? '';
const KIOT = 'https://public.kiotapi.com/';
const PAGE = 100, TRANG_MOI_LUOT = 30, SONG_SONG = 3;

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-sp-mk, x-sp-the',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: { ...CORS, 'Content-Type': 'application/json' } });
const ngu = (ms: number) => new Promise((r) => setTimeout(r, ms));
const sb = createClient(SB_URL, SRV, { auth: { persistSession: false, autoRefreshToken: false } });

// giờ VN dạng Kiot "YYYY-MM-DDTHH:mm:ss" (Kiot ghi giờ địa phương, không múi)
const gioVN = (ms: number) => new Date(ms + 7 * 3600e3).toISOString().slice(0, 19);
const boDau = (s: string) => (s || '').normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/đ/g, 'd').replace(/Đ/g, 'D').toLowerCase().replace(/\s+/g, ' ').trim();

const bam = async (s: string) => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s)))].map((b) => b.toString(16).padStart(2, '0')).join('');

let _tk = '';
async function kiotToken() {
  if (_tk) return _tk;
  const r = await fetch('https://id.kiotviet.vn/connect/token', { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ scopes: 'PublicApi.Access', grant_type: 'client_credentials', client_id: KID, client_secret: KSEC }) });
  const j = await r.json().catch(() => ({}));
  if (!j.access_token) throw new Error('Không lấy được token Kiot (' + r.status + ')');
  return (_tk = j.access_token);
}
async function kiot(duong: string, lan = 0): Promise<any> {
  const r = await fetch(KIOT + duong, { headers: { Retailer: RET, Authorization: 'Bearer ' + await kiotToken() } });
  if ((r.status === 429 || r.status >= 500) && lan < 3) { await ngu(1500 * (lan + 1)); return kiot(duong, lan + 1); }
  if (!r.ok) throw new Error(`Kiot ${duong.split('?')[0]} lỗi ${r.status}: ${(await r.text()).slice(0, 150)}`);
  return r.json();
}

function tonCua(p: any) {
  const ton: Record<string, { t: number; d: number }> = {}; let tt = 0, dt = 0;
  for (const i of p.inventories || []) {
    const t = Number(i.onHand) || 0, d = Number(i.reserved) || 0;
    ton[String(i.branchId)] = { t, d }; tt += t; dt += d;
  }
  return { ton, ton_tong: tt, dat_tong: dt };
}
function dongCua(p: any, luc: string) {
  const bayGio = Date.now();
  const gia_dl: Record<string, number> = {};
  for (const b of p.priceBooks || []) {
    if (b.isActive === false) continue;
    if (b.endDate && Date.parse(b.endDate + '+07:00') < bayGio) continue;
    if (b.priceBookName && b.price != null) gia_dl[b.priceBookName] = Number(b.price);
  }
  const tt = (p.attributes || []).map((a: any) => ({ k: a.attributeName, v: a.attributeValue }));
  const von = (p.inventories || []).map((i: any) => Number(i.cost)).find((x: number) => x > 0);
  return {
    hang: {
      id: p.id, ma: p.code, ten: p.name || p.fullName, ten_day: p.fullName || p.name, mau_id: p.masterProductId || p.id,
      co_bien_the: !!p.hasVariants, nhom_id: p.categoryId || null, nhom: p.categoryName || null, don_vi: p.unit || null, loai: p.type ?? null,
      gia: Number(p.basePrice) || 0, gia_dl, thuoc_tinh: tt, anh: Array.isArray(p.images) ? p.images.filter((u: any) => typeof u === 'string') : [],
      mo_ta: p.description || null, ...tonCua(p), dang_ban: p.isActive !== false, ban_duoc: p.allowsSale !== false,
      tim: boDau([p.fullName, p.name, p.code, ...tt.map((a: any) => a.v)].filter(Boolean).join(' ')),
      sua_kiot: p.modifiedDate ? p.modifiedDate.slice(0, 23) + '+07:00' : null, da_xoa: false, cap_nhat: luc,
    },
    von: { id: p.id, gia_von: von ?? null, cap_nhat: luc },
  };
}
async function ghi(bang: string, rows: any[], khoa = 'id') {
  for (let i = 0; i < rows.length; i += 500) {
    const { error } = await sb.from(bang).upsert(rows.slice(i, i + 500), { onConflict: khoa, returning: 'minimal' } as any);
    if (error) throw new Error(`Ghi ${bang} lỗi: ${error.message}`);
  }
}
async function ghiHang(ds: any[], luc: string) {
  const co: Record<string, boolean> = {};
  const rows = ds.filter((p) => p && p.id && p.code && !co[p.id] && (co[p.id] = true)).map((p) => dongCua(p, luc));
  await ghi('sp_hang', rows.map((r) => r.hang));
  await ghi('sp_gia_von', rows.map((r) => r.von));
  return rows.length;
}
// danh mục nhóm + chi nhánh (rẻ: 2–3 lệnh)
async function dongBoNhom(luc: string) {
  let ds: any[] = [], off = 0, tong = 1;
  while (off < tong) { const j = await kiot(`categories?pageSize=100&currentItem=${off}&hierarchicalData=false`); tong = j.total || 0; const d = j.data || []; ds = ds.concat(d); if (!d.length) break; off += 100; }
  const theoId: Record<string, any> = {}; ds.forEach((c) => { theoId[c.categoryId] = c; });
  const rows = ds.map((c) => {
    const duong: number[] = [c.categoryId], ten: string[] = [c.categoryName]; let g = c, buoc = 0;
    while (g.parentId && theoId[g.parentId] && buoc++ < 20) { g = theoId[g.parentId]; duong.unshift(g.categoryId); ten.unshift(g.categoryName); }
    return { id: c.categoryId, ten: c.categoryName, cha_id: c.parentId || null, goc_id: duong[0], duong, duong_ten: ten.join(' › '), cap_nhat: luc };
  });
  await ghi('sp_nhom', rows);   // không gửi cột an / thu_tu -> giữ nguyên tuỳ chỉnh
  const cn = await kiot('branches?pageSize=100');
  await ghi('sp_chi_nhanh', (cn.data || []).map((b: any, i: number) => ({ id: b.id, ten: b.branchName, thu_tu: i, cap_nhat: luc })));
}
// COMBO (type 1): Kiot luôn trả tồn 0 -> lấy công thức mã lẻ (cả danh sách ~272 combo, 3 trang), tồn tính trong CSDL (supabase-schema-sp-combo.sql)
async function dongBoCombo() {
  let ds: any[] = [], off = 0, tong = 1;
  while (off < tong) {
    const j = await kiot(`products?pageSize=${PAGE}&currentItem=${off}&productType=1&includeMaterial=true&orderBy=id&orderDirection=Asc`);
    tong = j.total || 0; const d = j.data || []; ds = ds.concat(d); if (!d.length) break; off += PAGE;
  }
  if (!ds.length || ds.length < tong) throw new Error(`Combo: Kiot trả thiếu (${ds.length}/${tong})`);   // thiếu -> giữ công thức cũ
  const p = ds.flatMap((x) => (x.productFormulas || []).map((f: any) => ({ h: x.id, t: f.materialId, s: Number(f.quantity) || 0 })));
  const { data, error } = await sb.rpc('sp_ghi_combo', { p }); if (error) throw new Error('Ghi combo lỗi: ' + error.message);
  return Number(data) || 0;
}
// dựng lại sp_mau (tính tồn combo + gộp biến thể) rồi tự ẩn hàng mới nếu quản lý bật (supabase-schema-sp-khach.sql)
async function lamMoiMau() {
  const { error } = await sb.rpc('sp_lam_moi_mau'); if (error) throw new Error('Dựng sp_mau lỗi: ' + error.message);
  const { error: e2 } = await sb.rpc('sp_tu_an_hang_moi'); if (e2) throw new Error('Tự ẩn hàng mới lỗi: ' + e2.message);
}
async function moc(khoa: string, gia_tri?: string) {
  if (gia_tri === undefined) { const { data } = await sb.from('sp_moc').select('gia_tri').eq('khoa', khoa).maybeSingle(); return data?.gia_tri ?? null; }
  await sb.from('sp_moc').upsert({ khoa, gia_tri, cap_nhat: new Date().toISOString() });
  return gia_tri;
}
async function ghiLog(id: number | null, body: any) {
  if (id) { await sb.from('sp_dong_bo').update(body).eq('id', id); return id; }
  const { data } = await sb.from('sp_dong_bo').insert(body).select('id').single(); return data?.id ?? null;
}

// ── NHÀ CUNG CẤP: Kiot không gắn NCC vào hàng hoá -> suy ra từ phiếu nhập (purchaseorders) ──
async function dongBoNccDs(tuSua: string | null, luc: string) {   // danh sách NCC (356 NCC ~ 4 trang)
  let off = 0, tong = 1, n = 0;
  while (off < tong) {
    const j = await kiot(`suppliers?pageSize=${PAGE}&currentItem=${off}${tuSua ? `&lastModifiedFrom=${tuSua}` : ''}`);
    tong = j.total || 0; const d = j.data || [];
    if (d.length) await ghi('sp_ncc', d.map((s: any) => ({ id: s.id, ma: s.code || null, ten: s.name || s.code || String(s.id), dang_hd: s.isActive !== false, cap_nhat: luc })));
    n += d.length; if (!d.length) break; off += PAGE;
  }
  return n;
}
async function ghiPhieu(ds: any[], luc: string) {   // 1 dòng / (phiếu, mã hàng); phiếu sửa -> xoá dòng cũ của phiếu rồi ghi lại
  const gop: Record<string, any> = {}, poIds: number[] = [];
  for (const po of ds) {
    if (!po || !po.id) continue; poIds.push(po.id);
    for (const ct of po.purchaseOrderDetails || []) {
      if (!ct.productId) continue;
      const k = po.id + '_' + ct.productId;
      const r = gop[k] || (gop[k] = { po_id: po.id, hang_id: ct.productId, ncc_id: po.supplierId || null,
        ngay: po.purchaseDate ? po.purchaseDate.slice(0, 23) + '+07:00' : null, trang_thai: po.status ?? null, sl: 0, gia: Number(ct.price) || 0, cap_nhat: luc });
      r.sl += Number(ct.quantity) || 0;
    }
  }
  for (let i = 0; i < poIds.length; i += 200) {
    const { error } = await sb.from('sp_nhap').delete().in('po_id', poIds.slice(i, i + 200)).lt('cap_nhat', luc);
    if (error) throw new Error('Xoá phiếu nhập cũ lỗi: ' + error.message);
  }
  await ghi('sp_nhap', Object.values(gop), 'po_id,hang_id');
  return poIds.length;
}
async function nccMoi(tuLui: string, luc: string) {   // lượt 'moi': phiếu nhập + NCC sửa từ mốc (thường 0–1 trang)
  await dongBoNccDs(tuLui, luc);
  let ds: any[] = [], off = 0, tong = 1;
  while (off < tong) {
    const j = await kiot(`purchaseorders?pageSize=${PAGE}&currentItem=${off}&lastModifiedFrom=${tuLui}`);
    tong = j.total || 0; const d = j.data || []; ds = ds.concat(d); if (!d.length) break; off += PAGE;
  }
  return ds.length ? await ghiPhieu(ds, luc) : 0;
}
async function chayNcc(ai: string, tu: number, phien: string | null, logIdVao: number | null) {
  const batDau = Date.now(), phienLuc = phien || new Date().toISOString();
  const logId = logIdVao || await ghiLog(null, { kieu: 'ncc', ai, bat_dau: phienLuc });
  try {
    if (!tu) await dongBoNccDs(null, phienLuc);
    const dau = await kiot(`purchaseorders?pageSize=1&currentItem=0`);
    const tong = dau.total || 0, soTrang = Math.ceil(tong / PAGE), den = Math.min(soTrang, tu + TRANG_MOI_LUOT);
    let soPhieu = 0;
    for (let t = tu; t < den; t += SONG_SONG) {
      const lo = [];
      for (let k = t; k < Math.min(den, t + SONG_SONG); k++) lo.push(kiot(`purchaseorders?pageSize=${PAGE}&currentItem=${k * PAGE}`));
      soPhieu += await ghiPhieu((await Promise.all(lo)).flatMap((j: any) => j.data || []), phienLuc);
    }
    const { data: cu } = await sb.from('sp_dong_bo').select('so_sp').eq('id', logId).single();
    const cong = (cu?.so_sp || 0) + soPhieu;
    if (den < soTrang) {
      await ghiLog(logId, { so_sp: cong, loi: `đã ${den}/${soTrang} trang phiếu nhập` });
      const tiep = fetch(`${SB_URL}/functions/v1/sp-dong-bo`, { method: 'POST', headers: { 'Content-Type': 'application/json', 'x-sp-cron': CRON },
        body: JSON.stringify({ kieu: 'ncc', tu: den, phien: phienLuc, log_id: logId, ai }) }).catch(() => null);
      // @ts-ignore EdgeRuntime có sẵn trên Supabase
      if (typeof EdgeRuntime !== 'undefined') EdgeRuntime.waitUntil(tiep); else await tiep;
      return { kieu: 'ncc', trang: `${tu}-${den}/${soTrang}`, so_phieu: soPhieu, tiep: true, ms: Date.now() - batDau };
    }
    // lượt cuối: quét đủ (≥ 95% số phiếu) thì bỏ dòng của phiếu không còn trên Kiot; dựng lại sp_mau_ncc
    let soXoa = -1;
    if (cong >= tong * 0.95) { const { data, error } = await sb.rpc('sp_xoa_nhap_cu', { p_tu: phienLuc }); if (error) throw new Error('Xoá phiếu cũ lỗi: ' + error.message); soXoa = Number(data); }
    const { data: soCap, error: e2 } = await sb.rpc('sp_lam_moi_ncc'); if (e2) throw new Error('Dựng NCC lỗi: ' + e2.message);
    await ghiLog(logId, { ket_thuc: new Date().toISOString(), so_sp: cong, so_ton: Number(soCap), so_xoa: Math.max(soXoa, 0), trang_thai: 'xong',
      loi: soXoa < 0 ? 'Quét chạm < 95% phiếu, không xoá dòng cũ' : null });
    return { kieu: 'ncc', so_phieu: cong, sp_ncc: soCap, ms: Date.now() - batDau };
  } catch (e) {
    await ghiLog(logId, { ket_thuc: new Date().toISOString(), trang_thai: 'loi', loi: String((e as Error).message || e).slice(0, 500) });
    throw e;
  }
}
// Thư mục Drive trong mô tả Kiot (đã mở "Bất kỳ ai có đường liên kết"): đọc danh sách file qua embeddedfolderview (không cần khoá),
// chỉ lưu MÃ FILE (ảnh / video) vào sp_drive_tep — trang trỏ thẳng ảnh lh3 / trình phát Drive, KHÔNG chép file (anh Hải chốt 11/12).
// Riêng tư -> 401 / 302; mất thư mục -> 404. Lấy cả cây ≤ 2 tầng con, bỏ thư mục "up nhầm / cần xóa", gộp file trùng tên (thư mục "Đã nén" = bản trùng).
const giaiHtml = (s: string) => s.replace(/&amp;/g, '&').replace(/&#39;/g, "'").replace(/&quot;/g, '"').replace(/&lt;/g, '<').replace(/&gt;/g, '>');
async function docThuMuc(id: string): Promise<{ ma: number; ds?: { id: string; ten: string; mime: string }[] }> {
  const r = await fetch(`https://drive.google.com/embeddedfolderview?id=${encodeURIComponent(id)}`, { redirect: 'manual' });
  if (r.status !== 200) { await r.body?.cancel(); return { ma: r.status }; }
  const h = await r.text(), ds: { id: string; ten: string; mime: string }[] = [];
  h.split('<div class="flip-entry"').slice(1).forEach((k) => {
    const fid = (k.match(/id="entry-([A-Za-z0-9_-]+)"/) || [])[1];
    const mime = /drive\.google\.com\/drive\/folders\//.test(k) ? 'folder' : ((k.match(/\/type\/([^"?]+)/) || [])[1] || '');
    if (fid) ds.push({ id: fid, mime, ten: giaiHtml((k.match(/flip-entry-title">([^<]*)/) || [])[1] || '').trim() });
  });
  return { ma: 200, ds };
}
async function quetMotThuMuc(goc: string) {
  const d0 = await docThuMuc(goc);
  if (d0.ma !== 200) return { cong_khai: d0.ma === 404 || d0.ma === 401 || d0.ma === 403 || (d0.ma >= 300 && d0.ma < 400) ? false : null, loi: 'HTTP ' + d0.ma };
  const chuan = (t: string) => t.replace(/^(bản sao của\s+)+/i, '').replace(/\.[^.]+$/, '').trim().toLowerCase();
  const tep: { id: string; ten: string; loai: string }[] = [], daCo = new Set<string>();
  const hang: { ds: any[]; tang: number }[] = [{ ds: d0.ds!, tang: 0 }];
  while (hang.length) {
    const { ds, tang } = hang.shift()!;
    for (const f of ds) {   // file của thư mục này trước, thư mục con xếp hàng sau -> bản ở thư mục chính được giữ
      const loai = f.mime.startsWith('image/') ? 'anh' : f.mime.startsWith('video/') ? 'video' : '';
      if (!loai) continue;
      const k = loai + ':' + (chuan(f.ten) || f.id); if (daCo.has(k)) continue; daCo.add(k);   // gộp trùng tên CÙNG LOẠI (IMG_1.heic ≠ IMG_1.mp4)
      tep.push({ id: f.id, ten: f.ten, loai });
    }
    if (tang >= 2) continue;
    for (const f of ds.filter((x) => x.mime === 'folder' && !/nh[aầ]m|x[oó]a/i.test(x.ten))) {
      const c = await docThuMuc(f.id); if (c.ma === 200) hang.push({ ds: c.ds!, tang: tang + 1 });
    }
  }
  return { cong_khai: true, tep, loi: null };
}
async function quetDrive(soToiDa = 120, gio = 20, hanMs = 70e3, chiDinh: string[] | null = null) {
  const t0 = Date.now();
  let ids: string[];
  if (chiDinh) ids = chiDinh;   // 18/12: admin vừa lưu hàng tự thêm có link Drive -> quét ngay đúng thư mục đó
  else {
    const { data, error } = await sb.rpc('sp_drive_can_quet', { p_so: soToiDa, p_gio: gio }); if (error) throw new Error(error.message);
    ids = (data || []).map((x: any) => (typeof x === 'string' ? x : Object.values(x)[0]) as string);
  }
  let xong = 0, anh = 0, loi = 0;
  async function tho() {
    while (ids.length && Date.now() - t0 < hanMs) {
      const id = ids.shift()!;
      try {
        const k: any = await quetMotThuMuc(id);
        const { error: e } = await sb.rpc('sp_drive_ghi', { p_id: id, p_cong_khai: k.cong_khai, p_tep: k.tep || [], p_loi: k.loi });
        if (e) throw new Error(e.message);
        xong++; anh += (k.tep || []).length; if (k.cong_khai !== true) loi++;
      } catch (_) { loi++; }
    }
  }
  await Promise.all(Array.from({ length: 6 }, tho));
  return { kieu: 'drive', thu_muc: xong, tep: anh, khong_doc_duoc: loi, con_lai: ids.length, ms: Date.now() - t0 };
}

// ── các kiểu chạy ──
async function chayMoi(ai: string) {
  const batDau = Date.now(), luc = new Date().toISOString();
  const tu = (await moc('kiot_sua_tu')) || gioVN(batDau - 26 * 3600e3);
  const tuLui = gioVN(Date.parse(tu + '+07:00') - 20 * 60e3);
  const logId = await ghiLog(null, { kieu: 'moi', ai });
  try {
    // 1) hàng sửa từ mốc (đủ giá / ảnh / tồn / bảng giá) + mã đã xoá
    let ds: any[] = [], xoa: number[] = [], off = 0, tong = 1;
    while (off < tong) {
      const j = await kiot(`products?pageSize=${PAGE}&currentItem=${off}&lastModifiedFrom=${tuLui}&includeInventory=true&includePricebook=true&includeRemoveIds=true&orderBy=modifiedDate&orderDirection=Asc`);
      tong = j.total || 0; const d = j.data || []; ds = ds.concat(d); xoa = xoa.concat(j.removedIds || j.removeId || []);   // Kiot trả removedIds (14/12: trước đọc nhầm removeId → sót mã xoá tới đêm)
      if (!d.length) break; off += PAGE;
    }
    // 2) TỒN: quét LẠI TOÀN BỘ productOnHands mỗi lượt. Đo 10/12: bán hàng / trả / chuyển kho KHÔNG đổi modifiedDate của hàng lẫn
    //    productOnHands -> lọc lastModifiedFrom sót hết tồn do bán. Toàn bộ 78 trang, 6 song song ~9 giây; CSDL chỉ ghi mã có tồn đổi.
    const dau = await kiot(`productOnHands?pageSize=${PAGE}&currentItem=0`);
    let tonDs: any[] = dau.data || [];
    const soTrangTon = Math.ceil((dau.total || 0) / PAGE);
    for (let t = 1; t < soTrangTon; t += 6) {
      const lo = [];
      for (let k = t; k < Math.min(soTrangTon, t + 6); k++) lo.push(kiot(`productOnHands?pageSize=${PAGE}&currentItem=${k * PAGE}`));
      (await Promise.all(lo)).forEach((j: any) => { tonDs = tonDs.concat(j.data || []); });
    }
    const daCo: Record<string, boolean> = {}; ds.forEach((p) => { daCo[p.id] = true; });
    const coNhomMoi = ds.some((p) => p.categoryId) && (await (async () => {
      const ids = [...new Set(ds.map((p) => p.categoryId).filter(Boolean))];
      if (!ids.length) return false;
      const { data } = await sb.from('sp_nhom').select('id').in('id', ids);
      return (data || []).length < ids.length;
    })());
    if (coNhomMoi || !(await moc('nhom_luc'))) { await dongBoNhom(luc); await moc('nhom_luc', luc); }
    const soSp = ds.length ? await ghiHang(ds, luc) : 0;
    const tonRows = tonDs.filter((x) => !daCo[x.id]).map((x) => ({ id: x.id, ...tonCua(x) }));
    let soTon = 0;
    for (let i = 0; i < tonRows.length; i += 500) {
      const { data, error } = await sb.rpc('sp_cap_nhat_ton', { p: tonRows.slice(i, i + 500) });
      if (error) throw new Error('Cập nhật tồn lỗi: ' + error.message); soTon += Number(data) || 0;
    }
    let soXoa = 0;
    if (xoa.length) {
      const { data, error } = await sb.from('sp_hang').update({ da_xoa: true }).in('id', xoa).eq('da_xoa', false).select('id');
      if (error) throw new Error('Đánh dấu xoá lỗi: ' + error.message); soXoa = (data || []).length;
    }
    // phụ: combo, NCC (phiếu nhập sửa từ mốc), thư mục Drive — lỗi phần phụ không làm hỏng lượt đồng bộ hàng
    const phu: string[] = [];
    let soCombo = 0;
    try { soCombo = await dongBoCombo(); } catch (e) { phu.push(String((e as any).message || e).slice(0, 120)); }
    if (soSp || soTon || soXoa || soCombo) await lamMoiMau();
    try { const soPhieu = await nccMoi(tuLui, luc); if (soPhieu || soSp || soXoa) { const { error } = await sb.rpc('sp_lam_moi_ncc'); if (error) throw error; } }
    catch (e) { phu.push('NCC: ' + String((e as any).message || e).slice(0, 120)); }
    try { await quetDrive(120, 20, 40e3); } catch (e) { phu.push('Drive: ' + String((e as any).message || e).slice(0, 80)); }
    await moc('kiot_sua_tu', gioVN(batDau));
    await ghiLog(logId, { ket_thuc: new Date().toISOString(), so_sp: soSp, so_ton: soTon, so_xoa: soXoa, trang_thai: 'xong', loi: phu.length ? phu.join(' · ') : null });
    return { kieu: 'moi', tu: tuLui, so_sp: soSp, so_ton: soTon, so_xoa: soXoa, phu, ms: Date.now() - batDau };
  } catch (e) {
    await ghiLog(logId, { ket_thuc: new Date().toISOString(), trang_thai: 'loi', loi: String((e as Error).message || e).slice(0, 500) });
    throw e;
  }
}

async function chayFull(ai: string, tu: number, phien: string | null, logIdVao: number | null) {
  const batDau = Date.now();
  const phienLuc = phien || new Date().toISOString();
  const logId = logIdVao || await ghiLog(null, { kieu: 'full', ai, bat_dau: phienLuc });
  try {
    if (!tu) { await dongBoNhom(phienLuc); await moc('nhom_luc', phienLuc); }
    const dau = await kiot(`products?pageSize=1&currentItem=0`);
    const tong = dau.total || 0, soTrang = Math.ceil(tong / PAGE);
    const den = Math.min(soTrang, tu + TRANG_MOI_LUOT);
    let soSp = 0;
    for (let t = tu; t < den; t += SONG_SONG) {
      const lo = [];
      for (let k = t; k < Math.min(den, t + SONG_SONG); k++)
        lo.push(kiot(`products?pageSize=${PAGE}&currentItem=${k * PAGE}&includeInventory=true&includePricebook=true&orderBy=id&orderDirection=Asc`));
      const kq = await Promise.all(lo);
      soSp += await ghiHang(kq.flatMap((j: any) => j.data || []), new Date().toISOString());
    }
    const { data: cu } = await sb.from('sp_dong_bo').select('so_sp').eq('id', logId).single();
    const cong = (cu?.so_sp || 0) + soSp;
    if (den < soTrang) {
      await ghiLog(logId, { so_sp: cong, loi: `đã ${den}/${soTrang} trang` });
      // lượt sau: tự gọi lại, không chờ (EdgeRuntime giữ lệnh gọi tới khi gửi xong)
      const tiep = fetch(`${SB_URL}/functions/v1/sp-dong-bo`, { method: 'POST',
        headers: { 'Content-Type': 'application/json', 'x-sp-cron': CRON },
        body: JSON.stringify({ kieu: 'full', tu: den, phien: phienLuc, log_id: logId, ai }) }).catch(() => null);
      // @ts-ignore EdgeRuntime có sẵn trên Supabase
      if (typeof EdgeRuntime !== 'undefined') EdgeRuntime.waitUntil(tiep); else await tiep;
      return { kieu: 'full', trang: `${tu}-${den}/${soTrang}`, so_sp: soSp, tiep: true, ms: Date.now() - batDau };
    }
    // lượt cuối: đánh dấu mã không còn trên Kiot + dựng lại sp_mau
    const { data: soXoa, error: e1 } = await sb.rpc('sp_danh_dau_xoa', { p_tu: phienLuc });
    if (e1) throw new Error('Đánh dấu xoá lỗi: ' + e1.message);
    let loiCombo = '';
    try { await dongBoCombo(); } catch (e) { loiCombo = String((e as any).message || e).slice(0, 120); }
    await lamMoiMau();
    await ghiLog(logId, { ket_thuc: new Date().toISOString(), so_sp: cong, so_xoa: Number(soXoa), trang_thai: Number(soXoa) < 0 ? 'xong_khong_xoa' : 'xong',
      loi: [Number(soXoa) < 0 ? 'Lượt quét chạm < 95% mã, không đánh dấu xoá' : '', loiCombo].filter(Boolean).join(' · ') || null });
    // sau hàng hoá: quét lại toàn bộ phiếu nhập / NCC (lượt riêng, tự nối tiếp)
    const ncc = fetch(`${SB_URL}/functions/v1/sp-dong-bo`, { method: 'POST', headers: { 'Content-Type': 'application/json', 'x-sp-cron': CRON },
      body: JSON.stringify({ kieu: 'ncc', ai }) }).catch(() => null);
    // @ts-ignore EdgeRuntime có sẵn trên Supabase
    if (typeof EdgeRuntime !== 'undefined') EdgeRuntime.waitUntil(ncc); else await ncc;
    return { kieu: 'full', trang: `${tu}-${den}/${soTrang}`, so_sp: cong, so_xoa: soXoa, ms: Date.now() - batDau };
  } catch (e) {
    await ghiLog(logId, { ket_thuc: new Date().toISOString(), trang_thai: 'loi', loi: String((e as Error).message || e).slice(0, 500) });
    throw e;
  }
}

async function chayIds(ids: number[]) {
  const luc = new Date().toISOString();
  ids = [...new Set(ids.map(Number).filter((x) => x > 0))].slice(0, 40);
  // combo: hỏi Kiot cả các mã lẻ thành phần, tồn combo tính lại từ đó
  const { data: tp, error: eTp } = await sb.from('sp_combo').select('tp_id').in('hang_id', ids).limit(400);
  if (eTp) throw new Error('Đọc combo lỗi: ' + eTp.message);
  const hoi = [...new Set([...ids, ...(tp || []).map((x: any) => Number(x.tp_id))])];
  const ds: any[] = [], buoc = hoi.length > 40 ? 10 : 5;
  for (let i = 0; i < hoi.length; i += buoc) {
    const kq = await Promise.all(hoi.slice(i, i + buoc).map((id) => kiot(`products/${id}?includeInventory=true&includePricebook=true`).catch(() => null)));
    kq.forEach((p) => { if (p && p.id) ds.push(p); });
  }
  if (ds.length) { await ghiHang(ds, luc); await lamMoiMau(); }
  const tonCombo: Record<string, any> = {};   // combo: trả tồn CSDL vừa tính, không trả số 0 của Kiot
  const cb = ds.filter((p) => p.type === 1).map((p) => p.id);
  if (cb.length) {
    const { data, error } = await sb.from('sp_hang').select('id, ton, ton_tong, dat_tong').in('id', cb);
    if (error) throw new Error('Đọc tồn combo lỗi: ' + error.message);
    (data || []).forEach((h: any) => { tonCombo[h.id] = { ton: h.ton, ton_tong: Number(h.ton_tong), dat_tong: Number(h.dat_tong) }; });
  }
  return { kieu: 'ids', so_sp: ds.length, luc,
    hang: ds.filter((p) => ids.includes(Number(p.id))).map((p) => ({ id: p.id, ...(tonCombo[p.id] || tonCua(p)), gia: Number(p.basePrice) || 0, dang_ban: p.isActive !== false })) };
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return json({ error: 'Chỉ nhận POST' }, 405);
  if (!SB_URL || !SRV || !KID || !KSEC || !CRON) return json({ error: 'Thiếu cấu hình máy chủ' }, 500);
  const body = await req.json().catch(() => ({}));
  const kieu = String(body.kieu || 'moi');
  // ai gọi? lịch (x-sp-cron) · tài khoản Catalog (x-sp-the: 'sua' đồng bộ phần mới, 'admin' thêm quét toàn bộ) · người có mã vào (x-sp-mk: chỉ 'ids')
  let ai = '', quanTri = false, suaDuoc = false, coMa = false;
  if (req.headers.get('x-sp-cron') === CRON) { ai = body.ai || 'lịch'; quanTri = suaDuoc = true; }
  else {
    const the = req.headers.get('x-sp-the') || '', ma = req.headers.get('x-sp-mk') || '';
    if (the) {
      // thẻ "Xem như" của admin (16/12, vai_xem 'nv' | 'sua') → chỉ được đúng quyền vai đang xem
      const { data } = await sb.from('sp_phien').select('het_han, vai_xem, sp_tai_khoan(ten, vai_tro, hoat_dong)').eq('the_bam', await bam(the)).maybeSingle();
      const k: any = data?.sp_tai_khoan;
      if (data && k && k.hoat_dong && Date.parse(data.het_han) > Date.now()) {
        const vai = data.vai_xem || k.vai_tro;
        if (vai === 'nv') coMa = true; else { ai = k.ten; suaDuoc = true; quanTri = vai === 'admin'; }
      }
    }
    if (!suaDuoc && ma) { const { data } = await sb.from('sp_moc').select('gia_tri').eq('khoa', 'mk_xem').maybeSingle(); coMa = !!data && data.gia_tri === await bam(ma); }
    if (!suaDuoc && !coMa) return json({ error: 'Cần mã vào hoặc đăng nhập' }, 401);
  }
  try {
    if (kieu === 'ids') return json(await chayIds(Array.isArray(body.ids) ? body.ids : []));
    if (!suaDuoc) return json({ error: 'Cần đăng nhập tài khoản quản lý' }, 403);
    if (kieu === 'full') {
      if (!quanTri) return json({ error: 'Chỉ quản trị được quét toàn bộ' }, 403);
      return json(await chayFull(ai, Number(body.tu) || 0, body.phien || null, Number(body.log_id) || null));
    }
    if (kieu === 'drive') {   // quét lại danh sách file Drive (gio = 0: quét hết)
      if (!quanTri) return json({ error: 'Chỉ quản trị' }, 403);
      if (Array.isArray(body.thu_muc)) {   // thư mục chỉ định (tối đa 5, đúng dạng mã thư mục Drive)
        const tm = [...new Set(body.thu_muc.map(String))].filter((x) => /^[A-Za-z0-9_-]{10,80}$/.test(x)).slice(0, 5);
        return json(await quetDrive(tm.length, 0, 60e3, tm));
      }
      return json(await quetDrive(Number(body.so) || 400, body.gio != null ? Number(body.gio) : 20, 120e3));
    }
    if (kieu === 'ncc') {
      if (!quanTri) return json({ error: 'Chỉ quản trị được quét lại phiếu nhập' }, 403);
      return json(await chayNcc(ai, Number(body.tu) || 0, body.phien || null, Number(body.log_id) || null));
    }
    // 'moi': người dùng bấm tay thì giãn 60 giây giữa 2 lượt
    if (req.headers.get('x-sp-cron') !== CRON) {
      const { data: g } = await sb.from('sp_dong_bo').select('bat_dau, trang_thai').eq('kieu', 'moi').order('id', { ascending: false }).limit(1).maybeSingle();
      if (g && Date.now() - Date.parse(g.bat_dau) < 60e3) return json({ kieu: 'moi', bo_qua: 'vừa đồng bộ < 1 phút trước' });
    }
    return json(await chayMoi(ai));
  } catch (e) {
    return json({ error: String((e as Error).message || e).slice(0, 300) }, 500);
  }
});
