// =============================================================
//  NotiHub server – Node.js thuần, không cần cài thư viện
//  Chạy:  node server.js      (hoặc bấm F5 trong VS Code)
//  Mở:    http://localhost:8080
//
//  Áp dụng thiết kế Chapter 10 "Design a Notification System":
//   - WebSocket đẩy tin tức thì tới mọi thiết bị đang mở
//   - Hàng đợi cho tin hẹn giờ (queue)
//   - Gửi theo nhóm, ghi nhận đã nhận / bỏ qua (tracking)
//   - Giới hạn tốc độ (rate limit), chống trùng (dedupe)
//   - Gửi lại tin chưa xác nhận (retry)
//   - Lưu lịch sử vào data/notis.json (notification log)
// =============================================================
const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const readline = require('readline');

const PORT = Number(process.env.PORT) || 8080;
const PUBLIC_DIR = path.join(__dirname, 'public');
const DATA_FILE = path.join(__dirname, 'data', 'notis.json');

const CHANNELS = ['Push', 'SMS', 'Email'];
const GROUPS = ['Lớp CNTT K23', 'Nhóm 21', 'Toàn khoa'];
const ALL = 'Tất cả thiết bị';
const RATE_LIMIT = 5;          // tối đa 5 tin mỗi phút cho mỗi người gửi
const DEDUPE_MS = 60 * 1000;   // chặn tin giống hệt trong 1 phút
const MAX_NOTIS = 200;         // giữ tối đa 200 tin gần nhất

// ------------------------------------------------------------
// 1. Dữ liệu: danh sách thông báo (notification log)
// ------------------------------------------------------------
let notis = [];
try { notis = JSON.parse(fs.readFileSync(DATA_FILE, 'utf8')); } catch (e) { notis = []; }

let saveTimer = null;
function save() {
  clearTimeout(saveTimer);
  saveTimer = setTimeout(() => {
    fs.mkdirSync(path.dirname(DATA_FILE), { recursive: true });
    fs.writeFileSync(DATA_FILE, JSON.stringify(notis.slice(0, MAX_NOTIS), null, 2));
  }, 300);
}

// ------------------------------------------------------------
// 2. Thiết bị đang kết nối
// ------------------------------------------------------------
const clients = new Set();     // mỗi phần tử: { socket, buf, id, name, group, sends: [] }
const terminalSender = { sends: [] };

function onlineDevices() {
  return [...clients].filter(c => c.id).map(c => ({ id: c.id, name: c.name, group: c.group }));
}

// ------------------------------------------------------------
// 3. WebSocket – bắt tay và đọc/ghi frame (RFC 6455)
// ------------------------------------------------------------
function sendFrame(socket, text) {
  const data = Buffer.from(text);
  let header;
  if (data.length < 126) header = Buffer.from([0x81, data.length]);
  else if (data.length < 65536) { header = Buffer.alloc(4); header[0] = 0x81; header[1] = 126; header.writeUInt16BE(data.length, 2); }
  else { header = Buffer.alloc(10); header[0] = 0x81; header[1] = 127; header.writeBigUInt64BE(BigInt(data.length), 2); }
  try { socket.write(Buffer.concat([header, data])); } catch (e) { /* kết nối đã đóng */ }
}

function readFrames(client, chunk, onText) {
  client.buf = Buffer.concat([client.buf, chunk]);
  while (client.buf.length >= 2) {
    const b = client.buf;
    const opcode = b[0] & 0x0f;
    const masked = b[1] & 0x80;
    let len = b[1] & 0x7f, offset = 2;
    if (len === 126) { if (b.length < 4) return; len = b.readUInt16BE(2); offset = 4; }
    else if (len === 127) { if (b.length < 10) return; len = Number(b.readBigUInt64BE(2)); offset = 10; }
    const maskOffset = offset;
    if (masked) offset += 4;
    if (b.length < offset + len) return;            // chờ đủ dữ liệu
    let payload = b.subarray(offset, offset + len);
    if (masked) {
      const mask = b.subarray(maskOffset, maskOffset + 4);
      payload = Buffer.from(payload.map((x, i) => x ^ mask[i % 4]));
    }
    client.buf = b.subarray(offset + len);
    if (opcode === 0x8) { client.socket.end(); return; }                       // close
    if (opcode === 0x9) { client.socket.write(Buffer.from([0x8a, 0])); continue; } // ping -> pong
    if (opcode === 0x1) onText(payload.toString('utf8'));                      // text
  }
}

function send(client, obj) { sendFrame(client.socket, JSON.stringify(obj)); }
function broadcast(obj) { const s = JSON.stringify(obj); clients.forEach(c => sendFrame(c.socket, s)); }
function broadcastState() {
  broadcast({ type: 'state', notis: notis.slice(0, 100), devices: onlineDevices(), now: Date.now() });
}

// ------------------------------------------------------------
// 4. Logic gửi thông báo
// ------------------------------------------------------------
function createNoti(raw, sender, fromLabel) {
  const now = Date.now();
  const ch = CHANNELS.includes(raw.ch) ? raw.ch : 'Push';
  const title = String(raw.title || '').trim().slice(0, 80);
  const body = String(raw.body || '').trim().slice(0, 300);
  const aud = GROUPS.includes(raw.aud) ? raw.aud : ALL;
  const delay = Math.min(Math.max(Number(raw.delay) || 0, 0), 3600);
  if (!title) return { error: 'Thiếu tiêu đề' };

  // Giới hạn tốc độ
  sender.sends = sender.sends.filter(t => now - t < 60000);
  if (sender.sends.length >= RATE_LIMIT) return { error: `Giới hạn tốc độ: tối đa ${RATE_LIMIT} tin mỗi phút` };

  // Chống trùng: cùng kênh, cùng tiêu đề, cùng nội dung trong 1 phút
  const dup = notis.find(n => n.ch === ch && n.title === title && n.body === body && now - n.at < DEDUPE_MS);
  if (dup) return { error: 'Chống trùng: tin giống hệt vừa được gửi' };

  sender.sends.push(now);
  const n = {
    id: now.toString(36) + crypto.randomBytes(3).toString('hex'),
    ch, title, body: body || title, aud,
    from: fromLabel,
    at: now,
    sendAt: now + delay * 1000,
    sentAt: null,      // null = đang nằm trong hàng đợi
    targets: [],       // thiết bị được giao tin lúc phát
    rec: {},           // { deviceId: 'got' | 'skip' }
  };
  notis.unshift(n);
  notis = notis.slice(0, MAX_NOTIS);
  log(`📝 Tạo tin [${ch}] "${title}" → ${aud}${delay ? ` (hẹn ${delay} giây)` : ''}`);
  if (!delay) dispatch(n); else { save(); broadcastState(); }
  return { ok: true, id: n.id };
}

// Phát tin tới các thiết bị đúng nhóm đang trực tuyến
function dispatch(n, onlyMissing = false) {
  const targets = [...clients].filter(c => c.id && (n.aud === ALL || c.group === n.aud));
  const list = onlyMissing ? targets.filter(c => !n.rec[c.id]) : targets;
  if (!onlyMissing) { n.sentAt = Date.now(); n.targets = targets.map(c => c.id); }
  else n.targets = [...new Set([...n.targets, ...list.map(c => c.id)])];
  list.forEach(c => send(c, { type: 'notify', noti: n }));
  log(`📨 Phát [${n.ch}] "${n.title}" tới ${list.length} thiết bị${onlyMissing ? ' (gửi lại)' : ''}`);
  save(); broadcastState();
}

// Hàng đợi: mỗi giây kiểm tra tin hẹn giờ đã đến hạn chưa
setInterval(() => {
  const now = Date.now();
  notis.filter(n => !n.sentAt && n.sendAt <= now).forEach(n => dispatch(n));
}, 1000);

// ------------------------------------------------------------
// 5. Xử lý tin nhắn từ trình duyệt
// ------------------------------------------------------------
function handle(client, msg) {
  switch (msg.type) {
    case 'hello': {
      client.id = String(msg.id || '').slice(0, 40) || crypto.randomBytes(6).toString('hex');
      client.name = String(msg.name || 'Thiết bị').slice(0, 30);
      client.group = GROUPS.includes(msg.group) ? msg.group : GROUPS[0];
      log(`🟢 ${client.name} (${client.group}) kết nối. Trực tuyến: ${onlineDevices().length}`);
      send(client, { type: 'config', channels: CHANNELS, groups: GROUPS, all: ALL, rateLimit: RATE_LIMIT });
      broadcastState();
      break;
    }
    case 'profile': {
      client.name = String(msg.name || client.name).slice(0, 30);
      if (GROUPS.includes(msg.group)) client.group = msg.group;
      broadcastState();
      break;
    }
    case 'send': {
      const r = createNoti(msg, client, client.name || 'trình duyệt');
      send(client, { type: 'result', ...r });
      break;
    }
    case 'ack': {
      const n = notis.find(x => x.id === msg.id);
      if (n && client.id && (msg.result === 'got' || msg.result === 'skip')) {
        n.rec[client.id] = msg.result; save(); broadcastState();
      }
      break;
    }
    case 'retry': {
      const n = notis.find(x => x.id === msg.id);
      if (n && n.sentAt) dispatch(n, true);
      break;
    }
    case 'delete': {
      const before = notis.length;
      notis = notis.filter(x => x.id !== msg.id);
      if (notis.length !== before) { log('🗑  Đã xoá một tin'); save(); broadcastState(); }
      break;
    }
  }
}

// ------------------------------------------------------------
// 6. HTTP server: trả file trong thư mục public/ + nhận WebSocket
// ------------------------------------------------------------
const TYPES = { '.html': 'text/html', '.css': 'text/css', '.js': 'text/javascript', '.svg': 'image/svg+xml', '.png': 'image/png', '.ico': 'image/x-icon' };

const server = http.createServer((req, res) => {
  let p = decodeURIComponent(req.url.split('?')[0]);
  if (p === '/') p = '/index.html';
  if (p === '/favicon.ico') p = '/favicon.svg';
  const file = path.join(PUBLIC_DIR, path.normalize(p));
  if (!file.startsWith(PUBLIC_DIR)) { res.writeHead(403); return res.end(); }
  fs.readFile(file, (err, data) => {
    if (err) { res.writeHead(404); return res.end('Không tìm thấy'); }
    res.writeHead(200, { 'Content-Type': (TYPES[path.extname(file)] || 'application/octet-stream') + '; charset=utf-8' });
    res.end(data);
  });
});

server.on('upgrade', (req, socket) => {
  const key = req.headers['sec-websocket-key'];
  if (!key) return socket.destroy();
  const accept = crypto.createHash('sha1').update(key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
  socket.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ' + accept + '\r\n\r\n');

  const client = { socket, buf: Buffer.alloc(0), id: null, name: null, group: null, sends: [] };
  clients.add(client);
  socket.on('data', chunk => readFrames(client, chunk, text => {
    try { handle(client, JSON.parse(text)); } catch (e) { /* bỏ qua tin sai định dạng */ }
  }));
  const bye = () => {
    if (clients.delete(client)) { log(`🔴 ${client.name || 'Thiết bị'} ngắt kết nối. Còn: ${onlineDevices().length}`); broadcastState(); }
  };
  socket.on('close', bye); socket.on('end', bye); socket.on('error', bye);
});

server.listen(PORT, () => {
  console.log('==================================================');
  console.log('  NotiHub server đang chạy');
  console.log(`  Trang web:   http://localhost:${PORT}`);
  console.log(`  WebSocket:   ws://localhost:${PORT}`);
  console.log('  Gõ /help để xem lệnh. Ctrl + C để dừng.');
  console.log('==================================================');
  prompt();
});

// ------------------------------------------------------------
// 7. Lệnh trong terminal
// ------------------------------------------------------------
const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
function prompt() { rl.setPrompt('NotiHub> '); rl.prompt(true); }
function log(t) { console.log('\n' + t); prompt(); }

rl.on('line', line => {
  const t = line.trim();
  if (!t) return prompt();
  if (t === '/help') {
    console.log([
      '  Tiêu đề | Nội dung            gửi Push tới tất cả',
      '  sms: Tiêu đề | Nội dung       chọn kênh (push / sms / email)',
      '  @Nhóm 21 Tiêu đề | Nội dung   gửi tới một nhóm',
      '  /list                          xem 10 tin gần nhất',
      '  /devices                       xem thiết bị đang kết nối',
      '  /clear                         xoá toàn bộ lịch sử',
    ].join('\n'));
    return prompt();
  }
  if (t === '/list') {
    notis.slice(0, 10).forEach(n => {
      const got = Object.values(n.rec).filter(v => v === 'got').length;
      console.log(`  [${n.ch}] ${n.title} → ${n.aud} | ${n.sentAt ? 'đã phát' : 'đang chờ'} | nhận ${got}/${n.targets.length}`);
    });
    if (!notis.length) console.log('  (chưa có tin)');
    return prompt();
  }
  if (t === '/devices') {
    const d = onlineDevices();
    d.forEach(x => console.log(`  • ${x.name} – ${x.group}`));
    if (!d.length) console.log('  (chưa có thiết bị)');
    return prompt();
  }
  if (t === '/clear') { notis = []; save(); broadcastState(); log('🗑  Đã xoá lịch sử'); return; }

  let rest = t, ch = 'Push', aud = ALL;
  const mc = rest.match(/^(push|sms|email)\s*:\s*/i);
  if (mc) { ch = CHANNELS.find(c => c.toLowerCase() === mc[1].toLowerCase()); rest = rest.slice(mc[0].length); }
  const g = GROUPS.find(x => rest.startsWith('@' + x));
  if (g) { aud = g; rest = rest.slice(g.length + 1).trim(); }
  const [title, ...body] = rest.split('|');
  const r = createNoti({ ch, aud, title, body: body.join('|') }, terminalSender, 'terminal');
  if (r.error) log('⚠️  ' + r.error);
});
