// Đặt MÃ VÀO chung + tạo / đặt lại tài khoản Catalog. Mật khẩu ghi vào sp-keys.local.txt (gitignore), KHÔNG in ra.
// Dùng: tai-khoan.js ma-vao            (đặt mã vào = SP_MA_VAO trong sp-keys.local.txt)
//       tai-khoan.js tao <ten_dn> <Tên hiển thị> <admin|sua>   (sinh mật khẩu ngẫu nhiên, lưu SP_MK_<TEN_DN>)
// Monsieur Claude 10/12/2026
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const { docKhoa } = require('./khoa'); const { sql } = require('./sql');
const TEP = path.join(__dirname, '..', 'sp-keys.local.txt');
const q = (s) => "'" + String(s).replace(/'/g, "''") + "'";
(async () => {
  const [lenh, ten_dn, ten, vai_tro] = process.argv.slice(2);
  if (lenh === 'ma-vao') {
    const ma = docKhoa().SP_MA_VAO; if (!ma) throw new Error('Thiếu SP_MA_VAO trong sp-keys.local.txt');
    await sql(`insert into sp_moc (khoa, gia_tri) values ('mk_xem', encode(sha256(convert_to(${q(ma)}, 'UTF8')), 'hex'))
      on conflict (khoa) do update set gia_tri = excluded.gia_tri, cap_nhat = now()`);
    console.log('đã đặt mã vào');
  } else if (lenh === 'tao') {
    if (!ten_dn || !ten || !['admin', 'sua'].includes(vai_tro)) throw new Error('Dùng: tai-khoan.js tao <ten_dn> <Tên> <admin|sua>');
    const bo = 'abcdefghjkmnpqrstuvwxyz23456789'; let mk = ''; for (const b of crypto.randomBytes(10)) mk += bo[b % bo.length];
    await sql(`insert into sp_tai_khoan (ten_dn, ten, mat_khau, vai_tro) values (${q(ten_dn.toLowerCase())}, ${q(ten)}, extensions.crypt(${q(mk)}, extensions.gen_salt('bf', 10)), ${q(vai_tro)})
      on conflict (ten_dn) do update set ten = excluded.ten, mat_khau = excluded.mat_khau, vai_tro = excluded.vai_tro, hoat_dong = true`);
    const khoa = 'SP_MK_' + ten_dn.toUpperCase().replace(/[^A-Z0-9]/g, '_');
    let t = fs.readFileSync(TEP, 'utf8').split(/\r?\n/).filter((d) => !d.startsWith(khoa + '=')).join('\n').replace(/\n*$/, '\n');
    fs.writeFileSync(TEP, t + `${khoa}=${mk}\n`);
    console.log(`đã tạo / đặt lại tài khoản ${ten_dn} (${vai_tro}); mật khẩu ở sp-keys.local.txt dòng ${khoa}`);
  } else throw new Error('Lệnh: ma-vao | tao');
})().catch((e) => { console.error('DỪNG:', e.message); process.exit(1); });
