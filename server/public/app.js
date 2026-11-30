// =============================================================
//  NotiHub – mã phía trình duyệt
//  Kết nối WebSocket tới server, nhận thông báo, gửi xác nhận
// =============================================================
(() => {
  const $ = s => document.querySelector(s);

  // Tạo phần tử DOM an toàn (văn bản luôn đi qua textContent)
  function h(tag, props, ...kids) {
    const e = document.createElement(tag);
    if (props) for (const k in props) {
      const v = props[k];
      if (k === 'class') e.className = v;
      else if (k === 'text') e.textContent = v;
      else if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
      else if (k === 'style') e.style.cssText = v;
      else if (v !== false && v != null) e.setAttribute(k, v === true ? '' : v);
    }
    for (const c of kids.flat()) {
      if (c == null || c === false) continue;
      e.append(c.nodeType ? c : document.createTextNode(String(c)));
    }
    return e;
  }

  const COLORS = { Push: '#4f46e5', SMS: '#0891b2', Email: '#db2777' };
  const ACK_WAIT = 10000;
  const fmtTime = ms => new Date(ms).toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit', second: '2-digit' });
  const fmtDate = ms => { const d = new Date(ms); return d.toLocaleDateString('vi-VN', { day: '2-digit', month: '2-digit' }) + ' ' + d.toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' }); };

  // ---------------- Lưu cài đặt trên trình duyệt ----------------
  const store = {
    get(k, d) { try { const v = localStorage.getItem('notihub_' + k); return v ? JSON.parse(v) : d; } catch (e) { return d; } },
    set(k, v) { try { localStorage.setItem('notihub_' + k, JSON.stringify(v)); } catch (e) {} },
  };

  const S = {
    ws: null, connected: false,
    config: { channels: ['Push', 'SMS', 'Email'], groups: ['Lớp CNTT K23', 'Nhóm 21', 'Toàn khoa'], all: 'Tất cả thiết bị', rateLimit: 5 },
    notis: [], devices: [], firstState: true, connectedAt: 0,
    route: 'inbox', statusTab: 'sent', filter: 'all', q: '',
    me: Object.assign({
      id: 'dev-' + Math.random().toString(36).slice(2, 10),
      name: 'Thiết bị ' + Math.random().toString(36).slice(2, 6).toUpperCase(),
      group: 'Lớp CNTT K23',
      ch: { Push: true, SMS: true, Email: true },
      quiet: false, sound: true,
    }, store.get('me', {})),
    handled: new Set(store.get('handled', [])),   // tin đã xử lý (nhận hoặc bỏ qua)
    got: new Set(store.get('got', [])),           // tin nằm trong hộp thư
    read: new Set(store.get('read', [])),
  };
  store.set('me', S.me);
  const saveSets = () => { store.set('handled', [...S.handled].slice(-300)); store.set('got', [...S.got].slice(-300)); store.set('read', [...S.read].slice(-300)); };

  // ---------------- Thông báo nhỏ trên màn hình ----------------
  let flashTimer, toastTimer, audioCtx;
  function flash(t) { const f = $('#flash'); f.textContent = t; f.classList.add('on'); clearTimeout(flashTimer); flashTimer = setTimeout(() => f.classList.remove('on'), 2600); }
  function inQuietHours() { if (!S.me.quiet) return false; const hr = new Date().getHours(); return hr >= 22 || hr < 7; }
  function showToast(n) {
    $('#tAv').textContent = n.ch[0]; $('#tAv').style.background = COLORS[n.ch];
    $('#tT').textContent = n.title; $('#tB').textContent = n.ch + ' · ' + n.body;
    $('#toast').classList.add('on'); clearTimeout(toastTimer); toastTimer = setTimeout(() => $('#toast').classList.remove('on'), 3800);
    if (S.me.sound) beep();
  }
  function beep() {
    try {
      audioCtx = audioCtx || new AudioContext();
      const o = audioCtx.createOscillator(), g = audioCtx.createGain();
      o.frequency.value = 880; g.gain.setValueAtTime(.08, audioCtx.currentTime);
      g.gain.exponentialRampToValueAtTime(.0001, audioCtx.currentTime + .25);
      o.connect(g).connect(audioCtx.destination); o.start(); o.stop(audioCtx.currentTime + .26);
    } catch (e) {}
  }

  // ---------------- WebSocket ----------------
  function connect() {
    const url = (location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host;
    const ws = new WebSocket(url);
    S.ws = ws;
    ws.onopen = () => {
      S.connected = true; S.connectedAt = Date.now(); S.firstState = true;
      setConn(true, 'Đã kết nối WebSocket');
      wsSend({ type: 'hello', id: S.me.id, name: S.me.name, group: S.me.group });
    };
    ws.onclose = () => { S.connected = false; setConn(false, 'Mất kết nối, đang thử lại…'); setTimeout(connect, 1500); };
    ws.onmessage = e => { let m; try { m = JSON.parse(e.data); } catch (x) { return; } onMessage(m); };
  }
  function wsSend(obj) { if (S.ws && S.ws.readyState === 1) { S.ws.send(JSON.stringify(obj)); return true; } flash('Chưa kết nối tới server'); return false; }
  function setConn(on, t) { $('#conn').classList.toggle('on', on); $('#connT').textContent = t; }

  function onMessage(m) {
    if (m.type === 'config') { S.config = m; render(); }
    else if (m.type === 'state') {
      S.notis = Array.isArray(m.notis) ? m.notis : [];
      S.devices = Array.isArray(m.devices) ? m.devices : [];
      // Tin phát trước khi mình kết nối thì nhận im lặng (không bật thông báo)
      S.notis.forEach(n => { if (n.sentAt && (n.targets || []).includes(S.me.id)) receive(n, S.firstState); });
      S.firstState = false;
      render();
    }
    else if (m.type === 'notify') { receive(m.noti, false); render(); }
    else if (m.type === 'result') {
      if (m.error) flash(m.error);
    }
  }

  // Xử lý một thông báo tới thiết bị này: nhận hoặc bỏ qua, rồi gửi xác nhận (ack)
  function receive(n, silent) {
    if (!n || S.handled.has(n.id)) return;
    const already = n.rec && n.rec[S.me.id];
    let result = already || (S.me.ch[n.ch] ? 'got' : 'skip');
    S.handled.add(n.id);
    if (result === 'got') { S.got.add(n.id); if (!silent && !already && !inQuietHours()) showToast(n); }
    saveSets();
    if (!already) wsSend({ type: 'ack', id: n.id, result });
  }

  // Trạng thái của một tin trên các thiết bị được giao
  function statusOf(n) {
    const targets = n.targets || [], rec = n.rec || {};
    let got = 0, skip = 0, pend = 0;
    targets.forEach(id => { if (rec[id] === 'got') got++; else if (rec[id] === 'skip') skip++; else pend++; });
    let st;
    if (!n.sentAt) st = 'queue';
    else if (pend > 0 && Date.now() - n.sentAt > ACK_WAIT) st = 'failed';
    else st = 'sent';
    return { got, skip, pend, total: targets.length, st };
  }

  // ---------------- Điều hướng ----------------
  const ICONS = {
    inbox: 'M20 4H4a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V6a2 2 0 0 0-2-2zm0 4-8 5-8-5V6l8 5 8-5z',
    compose: 'M3 17.25V21h3.75L17.8 9.94l-3.75-3.75zM20.7 7.04a1 1 0 0 0 0-1.41l-2.34-2.34a1 1 0 0 0-1.41 0l-1.83 1.83 3.75 3.75z',
    status: 'M17.65 6.35A7.96 7.96 0 0 0 12 4a8 8 0 1 0 7.73 10h-2.08A6 6 0 1 1 12 6c1.66 0 3.14.69 4.22 1.78L13 11h7V4z',
    analytics: 'M5 9h3v11H5zm5.5-5h3v16h-3zM16 13h3v7h-3z',
    devices: 'M17 1H7a2 2 0 0 0-2 2v18a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V3a2 2 0 0 0-2-2zm0 18H7V5h10z',
    prefs: 'M19.14 12.94a7.5 7.5 0 0 0 0-1.88l2.03-1.58-1.92-3.32-2.39.96a7 7 0 0 0-1.62-.94L14.88 3.6h-3.84l-.36 2.58c-.58.24-1.12.55-1.62.94l-2.39-.96-1.92 3.32 2.03 1.58a7.5 7.5 0 0 0 0 1.88L4.75 14.5l1.92 3.32 2.39-.96c.5.39 1.04.7 1.62.94l.36 2.58h3.84l.36-2.58c.58-.24 1.12-.55 1.62-.94l2.39.96 1.92-3.32zM12 15.6a3.6 3.6 0 1 1 0-7.2 3.6 3.6 0 0 1 0 7.2z',
  };
  const ROUTES = [['inbox', 'Hộp thư'], ['compose', 'Soạn'], ['status', 'Trạng thái'], ['analytics', 'Phân tích'], ['devices', 'Thiết bị'], ['prefs', 'Cài đặt']];
  const TITLES = { compose: 'Soạn thông báo', status: 'Trạng thái gửi' };
  function svg(d) {
    const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); s.setAttribute('viewBox', '0 0 24 24'); s.setAttribute('fill', 'currentColor');
    const p = document.createElementNS('http://www.w3.org/2000/svg', 'path'); p.setAttribute('d', d); s.append(p); return s;
  }
  const go = r => { location.hash = r; };
  const inbox = () => S.notis.filter(n => S.got.has(n.id)).sort((a, b) => (b.sentAt || 0) - (a.sentAt || 0));

  function renderNav() {
    const nav = $('#nav'); nav.textContent = '';
    const unread = inbox().filter(n => !S.read.has(n.id)).length;
    ROUTES.forEach(([r, label]) => {
      const b = h('button', { class: S.route === r ? 'on' : '', onclick: () => go(r) }, svg(ICONS[r]), h('span', { class: 'lb', text: label }));
      if (r === 'inbox') b.append(h('span', { class: 'nb' + (unread ? ' on' : ''), text: unread }));
      nav.append(b);
    });
    $('#meName').textContent = S.me.name; $('#meGroup').textContent = S.me.group;
    $('#online').textContent = S.devices.length + ' thiết bị trực tuyến';
  }

  // ---------------- Các màn hình ----------------
  const V = {};

  V.inbox = () => {
    const box = h('div');
    const draw = () => {
      box.textContent = '';
      const list = inbox().filter(n => (S.filter === 'all' || n.ch === S.filter) && (!S.q || (n.title + ' ' + n.body).toLowerCase().includes(S.q.toLowerCase())));
      if (!list.length) { box.append(h('div', { class: 'empty', text: inbox().length ? 'Không có thông báo khớp bộ lọc.' : 'Chưa có thông báo. Giữ trang mở, tin mới sẽ hiện ngay tại đây.' })); return; }
      list.forEach(n => box.append(h('div', { class: 'msg' + (S.read.has(n.id) ? '' : ' unread'), onclick: () => openDetail(n) },
        h('div', { class: 'av', style: 'background:' + COLORS[n.ch] }, n.ch[0]),
        h('div', { class: 'b' }, h('div', { class: 'h' }, h('b', { text: n.title }), h('span', { class: 't', text: fmtDate(n.sentAt || n.at) })), h('p', { text: n.ch + ' · ' + n.body })))));
    };
    draw();
    const unread = inbox().filter(n => !S.read.has(n.id)).length;
    return [h('div', { class: 'card' },
      h('div', { class: 'row', style: 'justify-content:space-between' }, h('h2', { text: unread + ' chưa đọc' }),
        unread ? h('button', { class: 'btn ghost sm', onclick: () => { inbox().forEach(n => S.read.add(n.id)); saveSets(); render(); } }, 'Đánh dấu đã đọc tất cả') : null),
      h('input', { type: 'text', placeholder: 'Tìm thông báo…', 'aria-label': 'Tìm kiếm', value: S.q, oninput: e => { S.q = e.target.value; draw(); } }),
      h('div', { class: 'chips', style: 'margin:10px 0' }, ['all', ...S.config.channels].map(c => h('button', { class: 'chip' + (S.filter === c ? ' on' : ''), onclick: () => { S.filter = c; render(); } }, c === 'all' ? 'Tất cả' : c))),
      box)];
  };

  function openDetail(n) {
    S.read.add(n.id); saveSets();
    const d = $('#detail'); d.textContent = '';
    const close = () => { d.classList.remove('on'); render(); };
    d.append(h('div', { class: 'card' },
      h('div', { class: 'row' }, h('div', { class: 'av', style: 'background:' + COLORS[n.ch] }, n.ch[0]),
        h('div', { style: 'flex:1' }, h('b', { text: n.ch + ' · ' + n.aud }), h('div', { class: 't', text: fmtDate(n.sentAt || n.at) + ' · từ ' + n.from }))),
      h('h2', { style: 'font-size:20px;margin:14px 0 6px', text: n.title }), h('p', { style: 'margin:0 0 16px', text: n.body }),
      h('div', { class: 'row' },
        h('button', { class: 'btn ghost', onclick: () => { S.read.delete(n.id); saveSets(); close(); } }, 'Đánh dấu chưa đọc'),
        h('button', { class: 'btn', onclick: close }, 'Đóng'))));
    d.classList.add('on'); d.onclick = e => { if (e.target === d) close(); };
  }

  V.compose = () => {
    let chs = new Set(['Push']), aud = S.config.all, delay = 0;
    const ti = h('input', { type: 'text', id: 'ti', maxlength: '80' });
    const bd = h('textarea', { id: 'bd', maxlength: '300' });
    const cc = h('span', { class: 'note', text: '0/300' });
    bd.addEventListener('input', () => { cc.textContent = bd.value.length + '/300'; });
    const chipRow = (items, isOn, pick) => {
      const w = h('div', { class: 'chips' });
      const draw = () => { w.textContent = ''; items.forEach(([v, l]) => w.append(h('button', { type: 'button', class: 'chip' + (isOn(v) ? ' on' : ''), onclick: () => { pick(v); draw(); } }, l))); };
      draw(); return w;
    };
    const samples = [['Lịch thi cuối kỳ HK1', 'Lịch thi đã cập nhật trên cổng thông tin, kiểm tra phòng thi trước 01/12.'], ['Nghỉ học thứ Hai', 'Lớp nghỉ học thứ Hai, lịch học bù sẽ thông báo sau.'], ['Họp nhóm 21 lúc 20h', 'Nhóm 21 họp online lúc 20h tối nay để chốt slide.'], ['Mã xác thực 482913', 'Mã OTP có hiệu lực trong 5 phút. Không chia sẻ cho bất kỳ ai.']];
    let si = 0;
    const form = h('form', {
      onsubmit: e => {
        e.preventDefault();
        if (!chs.size) return flash('Chọn ít nhất một kênh gửi');
        const title = ti.value.trim(), body = bd.value.trim();
        if (!title || !body) return flash('Nhập tiêu đề và nội dung');
        let ok = 0; chs.forEach(ch => { if (wsSend({ type: 'send', ch, title, body, aud, delay })) ok++; });
        if (ok) { flash((delay ? 'Đã đưa vào hàng chờ ' : 'Đã gửi ') + ok + ' kênh tới ' + aud); ti.value = ''; bd.value = ''; cc.textContent = '0/300'; S.statusTab = delay ? 'queue' : 'sent'; go('status'); }
      },
    },
      h('label', { text: 'Kênh gửi' }), chipRow(S.config.channels.map(c => [c, c]), v => chs.has(v), v => { chs.has(v) ? chs.delete(v) : chs.add(v); }),
      h('label', { for: 'ti', text: 'Tiêu đề' }), ti,
      h('label', { for: 'bd', text: 'Nội dung' }), bd, h('div', { style: 'text-align:right' }, cc),
      h('label', { text: 'Người nhận' }), chipRow([[S.config.all, S.config.all], ...S.config.groups.map(g => [g, g])], v => aud === v, v => { aud = v; }),
      h('label', { text: 'Lịch gửi' }), chipRow([[0, 'Gửi ngay'], [30, 'Sau 30 giây'], [60, 'Sau 1 phút'], [300, 'Sau 5 phút']], v => delay === v, v => { delay = v; }),
      h('div', { class: 'row', style: 'margin-top:16px' },
        h('button', { class: 'btn', type: 'submit' }, 'Gửi thông báo'),
        h('button', { type: 'button', class: 'btn ghost', onclick: () => { const [t, b] = samples[si++ % samples.length]; ti.value = t; bd.value = b; cc.textContent = b.length + '/300'; } }, 'Điền mẫu')));
    const rules = [['Giới hạn tốc độ', 'Tối đa ' + S.config.rateLimit + ' tin mỗi phút.'], ['Chống trùng', 'Chặn tin giống hệt trên cùng kênh trong 1 phút.'], ['Tôn trọng cài đặt', 'Thiết bị tắt kênh sẽ bỏ qua tin kênh đó.'], ['Giờ yên lặng', '22:00–07:00: tin vào hộp thư, không bật thông báo.'], ['Gửi theo nhóm', 'Chỉ thiết bị thuộc nhóm được chọn mới nhận.']];
    return [h('div', { class: 'grid2' },
      h('div', { class: 'card' }, h('h2', { text: 'Soạn thông báo' }), h('p', { class: 'sub', text: 'Tin được gửi lên server qua WebSocket, server lưu lại và phát tới các thiết bị.' }), form),
      h('div', null,
        h('div', { class: 'card' }, h('h2', { text: 'Quy tắc gửi' }), h('p', { class: 'sub', text: 'Các cơ chế của Chapter 10, kiểm tra ở server.' }),
          ...rules.map(([a, b]) => h('div', { class: 'sw' }, h('b', { text: a }), h('span', { class: 'note', style: 'text-align:right', text: b })))),
        h('div', { class: 'card' }, h('h2', { text: S.devices.length + ' thiết bị đang nhận' }),
          h('p', { class: 'sub', text: S.config.groups.map(g => g + ': ' + S.devices.filter(d => d.group === g).length).join(' · ') }))))];
  };

  V.status = () => {
    const all = S.notis.map(n => ({ n, s: statusOf(n) }));
    const tabs = [['queue', 'Đang chờ', 'Hẹn giờ'], ['sent', 'Đã gửi', 'Sent'], ['failed', 'Chưa xác nhận', 'Cần gửi lại']];
    const list = all.filter(x => x.s.st === S.statusTab);
    const rows = list.length ? list.map(({ n, s }) => {
      const tot = Math.max(s.total, 1);
      return h('div', { class: 'srow' },
        h('b', { text: n.title }),
        h('span', { class: 'tag', style: 'background:' + COLORS[n.ch] + '22;color:' + COLORS[n.ch], text: n.ch }),
        h('span', { class: 't', text: n.aud + ' · ' + (s.st === 'queue' ? 'Phát lúc ' + fmtTime(n.sendAt) + ' (còn ' + Math.max(0, Math.ceil((n.sendAt - Date.now()) / 1000)) + ' giây)' : fmtTime(n.sentAt)) }),
        h('span', { class: 't', text: s.st === 'queue' ? 'Trong hàng đợi' : 'Nhận ' + s.got + ' · Bỏ qua ' + s.skip + ' · Chờ ' + s.pend }),
        h('div', { class: 'bar' }, h('i', { style: 'width:' + (s.got / tot * 100) + '%;background:var(--ok)' }), h('i', { style: 'width:' + (s.skip / tot * 100) + '%;background:var(--warn)' })),
        h('div', { class: 'row', style: 'grid-column:1/-1' },
          s.pend > 0 && n.sentAt ? h('button', { class: 'btn ghost sm', onclick: () => { wsSend({ type: 'retry', id: n.id }); flash('Đã gửi lại tới các thiết bị chưa xác nhận'); } }, 'Gửi lại') : null,
          h('button', { class: 'btn ghost sm', style: 'color:var(--bad)', onclick: () => wsSend({ type: 'delete', id: n.id }) }, 'Xoá')));
    }) : [h('div', { class: 'empty', text: 'Không có thông báo ở mục này.' })];
    return [
      h('div', { class: 'kpis', style: 'grid-template-columns:repeat(3,minmax(0,1fr))' },
        tabs.map(([k, a, b]) => h('button', { class: 'kpi' + (S.statusTab === k ? ' on' : ''), onclick: () => { S.statusTab = k; render(); } }, h('small', { text: a + ' · ' + b }), h('b', { text: all.filter(x => x.s.st === k).length })))),
      h('div', { class: 'card' }, h('h2', { text: tabs.find(t => t[0] === S.statusTab)[1] }),
        h('p', { class: 'sub', text: 'Tính từ xác nhận (ack) của từng thiết bị gửi về server. Xanh: đã nhận, cam: bỏ qua theo cài đặt.' }), ...rows)];
  };

  V.analytics = () => {
    const sent = S.notis.filter(n => n.sentAt);
    let got = 0, skip = 0, pend = 0;
    sent.forEach(n => { const s = statusOf(n); got += s.got; skip += s.skip; pend += s.pend; });
    const total = got + skip + pend, rate = total ? Math.round(got / total * 100) : 0;
    const byCh = S.config.channels.map(c => [c, sent.filter(n => n.ch === c).length]);
    const maxCh = Math.max(1, ...byCh.map(x => x[1]));
    const groups = [S.config.all, ...S.config.groups];
    const byGrp = groups.map(g => [g, sent.filter(n => n.aud === g).length]);
    const maxGrp = Math.max(1, ...byGrp.map(x => x[1]));
    const kpi = (l, v, c) => h('div', { class: 'kpi' }, h('small', { text: l }), h('b', { style: c ? 'color:' + c : '', text: v }));
    const bars = (rows, max, colorOf, w) => h('div', { class: 'bars' }, rows.map(([k, v]) => h('div', { class: 'hb', style: w ? 'grid-template-columns:' + w + ' minmax(0,1fr) 44px' : '' }, h('span', { text: k }), h('div', { class: 'tr' }, h('i', { style: 'width:' + (v / max * 100) + '%;background:' + colorOf(k) })), h('span', { text: v }))));
    return [
      h('div', { class: 'kpis' }, kpi('Đã phát', sent.length), kpi('Thiết bị trực tuyến', S.devices.length), kpi('Tỷ lệ nhận', rate + '%', 'var(--ok)'), kpi('Lượt bỏ qua', skip, 'var(--warn)')),
      h('div', { class: 'grid2' },
        h('div', { class: 'card' }, h('h2', { text: 'Thông báo theo kênh' }), h('p', { class: 'sub', text: 'Số tin đã phát cho mỗi kênh.' }), bars(byCh, maxCh, k => COLORS[k])),
        h('div', { class: 'card' }, h('h2', { text: 'Thông báo theo nhóm nhận' }), h('p', { class: 'sub', text: 'Số tin gửi tới từng nhóm.' }), bars(byGrp, maxGrp, () => 'var(--pri)', '110px'))),
      h('p', { class: 'note', text: 'Tỷ lệ nhận = lượt đã nhận / tổng lượt được giao. Số liệu lấy từ lịch sử server lưu trong data/notis.json.' })];
  };

  V.devices = () => [h('div', { class: 'card' },
    h('h2', { text: S.devices.length + ' thiết bị đang kết nối' }),
    h('p', { class: 'sub', text: 'Mỗi tab trình duyệt là một thiết bị. Mở http://<IP máy tính>:8080 trên điện thoại cùng Wi-Fi để thêm thiết bị.' }),
    h('div', { class: 'dlist' }, S.devices.map(d => h('div', { class: 'dev' },
      h('b', null, h('i'), d.name + (d.id === S.me.id ? ' (bạn)' : '')),
      h('div', { class: 'note', text: d.group + ' · đã nhận ' + S.notis.filter(n => n.rec && n.rec[d.id] === 'got').length + ' tin' })))))];

  V.prefs = () => {
    const saveMe = () => { store.set('me', S.me); wsSend({ type: 'profile', name: S.me.name, group: S.me.group }); };
    const sw = (label, on, fn) => h('div', { class: 'sw' }, h('span', { text: label }),
      h('input', { type: 'checkbox', class: 'tg', 'aria-label': label, checked: on, onchange: e => { fn(e.target.checked); store.set('me', S.me); flash('Đã lưu cài đặt'); } }));
    const name = h('input', { type: 'text', value: S.me.name, maxlength: '30', onchange: e => { S.me.name = e.target.value.trim().slice(0, 30) || S.me.name; saveMe(); render(); } });
    const grp = h('select', { onchange: e => { S.me.group = e.target.value; saveMe(); flash('Đã chuyển sang ' + S.me.group); render(); } },
      S.config.groups.map(g => { const o = h('option', { value: g, text: g }); if (g === S.me.group) o.selected = true; return o; }));
    const label = c => c === 'Push' ? 'Thông báo đẩy (Push)' : c === 'SMS' ? 'Tin nhắn SMS' : 'Email';
    return [h('div', { class: 'grid2' },
      h('div', { class: 'card' }, h('h2', { text: 'Thiết bị này' }), h('label', { text: 'Tên hiển thị' }), name, h('label', { text: 'Nhóm' }), grp,
        h('p', { class: 'note', style: 'margin-top:10px', text: 'Tin gửi tới một nhóm chỉ đến các thiết bị thuộc nhóm đó.' })),
      h('div', { class: 'card' }, h('h2', { text: 'Kênh nhận' }), ...S.config.channels.map(c => sw(label(c), !!S.me.ch[c], v => { S.me.ch[c] = v; })),
        h('h2', { style: 'margin-top:16px', text: 'Chung' }),
        sw('Giờ yên lặng (22:00 – 07:00)', S.me.quiet, v => { S.me.quiet = v; }),
        sw('Âm thanh khi có tin', S.me.sound, v => { S.me.sound = v; })))];
  };

  // ---------------- Vẽ lại giao diện ----------------
  function render() {
    let r = (location.hash || '#inbox').slice(1);
    if (!ROUTES.some(x => x[0] === r)) r = 'inbox';
    S.route = r;
    $('#title').textContent = TITLES[r] || ROUTES.find(x => x[0] === r)[1];
    renderNav();
    const v = $('#view');
    const focused = document.activeElement;
    // Đang gõ trong ô nhập thì không vẽ lại để không mất chữ
    if (focused && v.contains(focused) && ['INPUT', 'TEXTAREA', 'SELECT'].includes(focused.tagName) && !['status', 'analytics', 'devices'].includes(r)) return;
    v.textContent = ''; v.append(...V[r]());
  }
  window.addEventListener('hashchange', () => { $('#view').textContent = ''; render(); });
  setInterval(() => { if (S.route === 'status') render(); }, 1000);   // cập nhật đồng hồ hàng đợi

  render();
  connect();
})();
