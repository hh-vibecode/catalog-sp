// Đọc sp-keys.local.txt (gitignore) dạng "TEN=giá trị". KHÔNG BAO GIỜ in giá trị khoá. Monsieur Claude 10/12/2026
// Cần: SUPABASE_ACCESS_TOKEN (sbp_..., SQL + Edge qua Management API), GITHUB_TOKEN (tạo repo + bật Pages),
//      KIOT_CLIENT_ID / KIOT_CLIENT_SECRET / KIOT_RETAILER (đẩy vào secret Supabase SP_KIOT_*), SP_CRON_KEY (pg_cron gọi Edge).
const fs = require('fs'), path = require('path');
function docKhoa() {
  const k = {};
  for (const d of fs.readFileSync(path.join(__dirname, '..', 'sp-keys.local.txt'), 'utf8').split(/\r?\n/)) {
    const m = d.match(/^\s*([A-Z][A-Z0-9_]+)\s*[=:]\s*(.+?)\s*$/);
    if (m && !(m[1] in k)) k[m[1]] = m[2].replace(/^["']|["']$/g, '');
  }
  return k;
}
module.exports = { docKhoa };
if (require.main === module) {   // tự soát: chỉ in TÊN + có / thiếu
  const k = docKhoa();
  for (const t of ['SUPABASE_ACCESS_TOKEN', 'GITHUB_TOKEN', 'KIOT_CLIENT_ID', 'KIOT_CLIENT_SECRET', 'KIOT_RETAILER', 'SP_CRON_KEY'])
    console.log(t.padEnd(22), k[t] ? 'có' : 'THIẾU');
}
