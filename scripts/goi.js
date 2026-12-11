// Gọi tay Edge Function sp-dong-bo bằng khoá lịch (như pg_cron). Dùng: goi.js full | goi.js moi | goi.js ncc | goi.js ids 123,456 | goi.js drive [giờ: 0 = quét hết]
// Không in khoá. Monsieur Claude 10/12/2026
const { docKhoa } = require('./khoa');
const [kieu = 'moi', ids] = process.argv.slice(2);
(async () => {
  const t0 = Date.now();
  const r = await fetch('https://bcrpxfvvjsjpvbksqzls.supabase.co/functions/v1/sp-dong-bo', { method: 'POST',
    headers: { 'Content-Type': 'application/json', 'x-sp-cron': docKhoa().SP_CRON_KEY },
    body: JSON.stringify({ kieu, ai: 'tay (máy anh Hải)', ids: ids && kieu === 'ids' ? ids.split(',').map(Number) : undefined, gio: kieu === 'drive' && ids != null ? Number(ids) : undefined }) });
  console.log(r.status, ((Date.now() - t0) / 1000).toFixed(1) + 's', (await r.text()).slice(0, 1500));
})();
