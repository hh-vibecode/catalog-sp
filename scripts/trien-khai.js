// Triển khai luồng đồng bộ hàng hoá Kiot của app Catalog: secrets SP_* + Edge Function sp-dong-bo + 2 lịch pg_cron.
// Chạy lại được. Khoá đọc từ sp-keys.local.txt, KHÔNG in ra. Dùng: trien-khai.js [edge]  (edge = chỉ deploy lại Edge Function)
// Monsieur Claude 10/12/2026
const fs = require('fs'), path = require('path');
const { docKhoa } = require('./khoa'); const { sql } = require('./sql');
const REF = 'bcrpxfvvjsjpvbksqzls', K = docKhoa(), API = `https://api.supabase.com/v1/projects/${REF}`;
const H = { Authorization: 'Bearer ' + K.SUPABASE_ACCESS_TOKEN };
const chiEdge = process.argv[2] === 'edge';
(async () => {
  if (!chiEdge) {
    // 1. secrets (project dùng chung -> bắt buộc tiền tố SP_). Khoá Kiot là khoá chung của shop: đổi ở đâu phải đổi cả đây.
    const s = await fetch(API + '/secrets', { method: 'POST', headers: { ...H, 'Content-Type': 'application/json' }, body: JSON.stringify([
      { name: 'SP_KIOT_CLIENT_ID', value: K.KIOT_CLIENT_ID }, { name: 'SP_KIOT_CLIENT_SECRET', value: K.KIOT_CLIENT_SECRET },
      { name: 'SP_KIOT_RETAILER', value: K.KIOT_RETAILER }, { name: 'SP_CRON_KEY', value: K.SP_CRON_KEY }]) });
    console.log('secrets SP_*:', s.status);
    if (!s.ok) process.exit(1);
  }
  // 2. Edge Function (verify_jwt tắt: hàm tự kiểm khoá lịch / thẻ phiên)
  const fd = new FormData();
  fd.append('metadata', JSON.stringify({ entrypoint_path: 'index.ts', name: 'sp-dong-bo', verify_jwt: false }));
  fd.append('file', new Blob([fs.readFileSync(path.join(__dirname, '..', 'supabase', 'functions', 'sp-dong-bo', 'index.ts'))], { type: 'application/typescript' }), 'index.ts');
  const d = await fetch(API + '/functions/deploy?slug=sp-dong-bo', { method: 'POST', headers: H, body: fd });
  console.log('deploy sp-dong-bo:', d.status, d.ok ? '' : (await d.text()).slice(0, 300));
  if (!d.ok || chiEdge) return;
  // 3. lịch pg_cron (giờ UTC). Anh chốt 10/12: 2 TIẾNG / LẦN (phút 8, giờ UTC chẵn = 7h08, 9h08 … VN); 22/12: bỏ các lượt 23h08–5h08 VN, còn 7h08–21h08 (đêm đã có lượt quét đủ 2h10) — lệch sync-kiot của MKT / Kế toán.
  //    sp-dong-bo-2h: phần Kiot vừa sửa + quét lại toàn bộ tồn · sp-dong-bo-dem: 19:10 UTC = 2h10 VN quét lại toàn bộ + đánh dấu hàng đã xoá.
  const goi = (body) => `select net.http_post(url := 'https://${REF}.supabase.co/functions/v1/sp-dong-bo',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-sp-cron', '${K.SP_CRON_KEY}'), body := '${body}'::jsonb, timeout_milliseconds := 150000)`;
  await sql(`select cron.unschedule('sp-dong-bo-15p') where exists (select 1 from cron.job where jobname = 'sp-dong-bo-15p')`);   // lịch cũ 15 phút (bỏ 10/12)
  for (const [ten, lich, body] of [['sp-dong-bo-2h', '8 0-14/2 * * *', '{"kieu":"moi"}'], ['sp-dong-bo-dem', '10 19 * * *', '{"kieu":"full"}']]) {
    await sql(`select cron.unschedule('${ten}') where exists (select 1 from cron.job where jobname = '${ten}')`);
    await sql(`select cron.schedule('${ten}', '${lich}', $c$${goi(body)}$c$)`);
  }
  console.log('lịch:', JSON.stringify(await sql(`select jobname, schedule, active from cron.job where jobname like 'sp-dong-bo%' order by 1`)));
})().catch(e => { console.error('DỪNG:', String(e.message || e)); process.exit(1); });
