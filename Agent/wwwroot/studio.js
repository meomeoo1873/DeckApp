// DeckApp Studio: chỉnh layout.json qua API của DeckAgent. Không dùng thư viện ngoài.
'use strict';
(function () {
  const $ = (id) => document.getElementById(id);
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const svg = (d) => `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="${d}"/></svg>`;
  const pad = (n) => String(n).padStart(2, '0');
  const GRID_W = 672, GRID_H = 246;

  // ---------- danh mục widget và phím ----------
  const K = (name, icon) => ({ name, icon, type: 'key', def: [2, 2], min: [2, 2], ready: false });
  const CATALOG = {
    'key.mic': K('Mic', 'M12 3a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM5 11a7 7 0 0 0 14 0M12 18v3'),
    'key.deafen': K('Tai nghe', 'M3 14v-2a9 9 0 0 1 18 0v2M3 14h3v6H4a1 1 0 0 1-1-1zM21 14h-3v6h2a1 1 0 0 0 1-1z'),
    'key.rec': K('Ghi hình', 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z'),
    'key.live': K('Phát trực tiếp', 'M4.9 19.1a10 10 0 0 1 0-14.2M19.1 4.9a10 10 0 0 1 0 14.2M7.8 16.2a6 6 0 0 1 0-8.4M16.2 7.8a6 6 0 0 1 0 8.4M12 13a1 1 0 1 0 0-2 1 1 0 0 0 0 2z'),
    'key.scene': K('Chuyển cảnh OBS', 'M3 6h12v12H3zM15 10l5-3v10l-5-3z'),
    'key.shot': K('Chụp màn hình', 'M4 8V6a2 2 0 0 1 2-2h2M16 4h2a2 2 0 0 1 2 2v2M20 16v2a2 2 0 0 1-2 2h-2M8 20H6a2 2 0 0 1-2-2v-2M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z'),
    'key.speaker': K('Tắt tiếng loa', 'M11 5 6 9H2v6h4l5 4zM15.5 8.5a5 5 0 0 1 0 7M19 5a10 10 0 0 1 0 14'),
    'key.media': K('Phát / tạm dừng', 'M6 4h4v16H6zM14 4h4v16h-4z'),
    'key.app': K('Mở ứng dụng', 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM16.5 13v7M13 16.5h7'),
    clock: { name: 'Đồng hồ', type: 'widget', icon: 'M12 7v5l3 2M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0z', def: [3, 2], min: [2, 1], ready: true },
    cpu: { name: 'CPU', type: 'widget', icon: 'M9 9h6v6H9zM5 5h14v14H5zM9 2v3M15 2v3M9 19v3M15 19v3M2 9h3M2 15h3M19 9h3M19 15h3', def: [5, 3], min: [2, 1], ready: true },
    ram: { name: 'RAM', type: 'widget', icon: 'M3 8h18v8H3zM7 8v8M11 8v8M15 8v8M5 16v3M19 16v3', def: [4, 2], min: [2, 1], ready: true },
    disks: { name: 'Ổ đĩa', type: 'widget', icon: 'M4 6c0-1.7 3.6-3 8-3s8 1.3 8 3v12c0 1.7-3.6 3-8 3s-8-1.3-8-3zM4 6c0 1.7 3.6 3 8 3s8-1.3 8-3', def: [4, 3], min: [2, 2], ready: true },
    net: { name: 'Mạng', type: 'widget', icon: 'M7 4v16M7 20l-3-3M7 20l3-3M17 20V4M17 4l-3 3M17 4l3 3', def: [3, 3], min: [2, 1], ready: true },
    media: { name: 'Media đầy đủ', type: 'widget', icon: 'M3 5h18v14H3zM10 9l5 3-5 3z', def: [4, 6], min: [3, 3], ready: true },
    gpu: { name: 'GPU', type: 'widget', icon: 'M2 7h20v10H2zM8 12h.01M12 10v4M16 10v4M6 17v3M18 17v3', def: [5, 3], min: [2, 1], ready: true },
    temps: { name: 'Nhiệt độ', type: 'widget', icon: 'M14 14.8V5a2 2 0 0 0-4 0v9.8a4 4 0 1 0 4 0z', def: [4, 3], min: [2, 2], ready: true },
    nowplaying: { name: 'Thanh đang phát', type: 'widget', icon: 'M9 18V5l12-2v13M6 21a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM18 19a3 3 0 1 0 0-6 3 3 0 0 0 0 6z', def: [8, 2], min: [4, 1], ready: false },
    playlist: { name: 'Danh sách bài', type: 'widget', icon: 'M3 6h12M3 12h12M3 18h8M17 18V9l4-1', def: [4, 6], min: [3, 3], ready: true },
    lyrics: { name: 'Lời bài hát', type: 'widget', icon: 'M4 6h16M4 10h10M4 14h16M4 18h8', def: [4, 6], min: [3, 2], ready: true },
    'discord.voice': { name: 'Discord: kênh thoại', type: 'widget', icon: 'M12 3a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM5 11a7 7 0 0 0 14 0M12 18v3', def: [3, 6], min: [3, 3], ready: true },
    'discord.servers': { name: 'Discord: server và kênh', type: 'widget', icon: 'M4 4h6v6H4zM4 14h6v6H4zM14 6h7M14 12h7M14 18h5', def: [5, 6], min: [4, 3], ready: true },
    'discord.notes': { name: 'Discord: thông báo', type: 'widget', icon: 'M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9M10.3 21a1.9 1.9 0 0 0 3.4 0', def: [4, 6], min: [3, 3], ready: true }
  };
  const UNKNOWN = { name: 'Không rõ', type: 'widget', icon: 'M12 17h.01M9.1 9a3 3 0 0 1 5.8 1c0 2-3 3-3 3', def: [2, 2], min: [1, 1], ready: false };
  const cat = (kind) => CATALOG[kind] || Object.assign({}, UNKNOWN, { name: kind });

  const THEMES = {
    glass: { name: 'Glass', bg: 'radial-gradient(700px 320px at 15% 0%, #2b2368 0%, transparent 60%), radial-gradient(640px 320px at 95% 100%, #0c4a66 0%, transparent 60%), #0c1228', card: 'rgba(255,255,255,0.08)', border: 'rgba(255,255,255,0.16)', grid: 'rgba(255,255,255,0.07)', text: '#f2f5ff', muted: '#aab5d3', accent: '#5ee0ff', hot: '#ff5a3c', dot: 'rgba(255,255,255,0.38)', capBg: 'linear-gradient(180deg, rgba(255,255,255,0.16), rgba(255,255,255,0.06))', capShadow: 'inset 0 1px 0 rgba(255,255,255,0.22), 0 3px 0 rgba(0,0,0,0.38)', capBorder: '1px solid rgba(255,255,255,0.10)' },
    cozy: { name: 'Cozy', bg: 'linear-gradient(135deg, #f1eadc, #ebe1cc)', card: '#fbf7ef', border: '#dccdb3', grid: 'rgba(43,33,22,0.09)', text: '#2b2116', muted: '#6a5a46', accent: '#1f7a6d', hot: '#c42e1a', dot: '#b3a284', capBg: 'linear-gradient(180deg, #fffdf8, #f2eadb)', capShadow: 'inset 0 1px 0 #ffffff, 0 3px 0 #d3c2a4', capBorder: '1px solid #dccdb3' }
  };

  // ---------- khóa Studio (lấy từ link agent in ra) ----------
  const m = /k=([0-9a-f]{32})/.exec(location.hash);
  if (m) {
    localStorage.setItem('deck-token', m[1]);
    history.replaceState(null, '', location.pathname);
  }
  const token = localStorage.getItem('deck-token') || '';

  // ---------- trạng thái ----------
  const st = {
    layout: null, pageIdx: 0, sel: null, theme: localStorage.getItem('deck-theme') || 'glass',
    lib: 'key', q: '', showJson: false, pane: null, hist: [], saving: false, savedAt: '', saveError: '',
    lastSaved: '', status: null, conn: 'ok', focusId: null
  };
  let seq = 0;
  let drag = null;
  let saveTimer = 0;

  async function api(method, path, body) {
    const headers = { 'X-Studio-Token': token };
    if (body != null) headers['Content-Type'] = 'application/json';
    const r = await fetch('/api' + path, { method, headers, body, cache: 'no-store' });
    if (r.status === 401) { const e = new Error('Thiếu khóa Studio'); e.code = 401; throw e; }
    if (!r.ok) {
      let msg = 'Lỗi ' + r.status;
      try { msg = (await r.json()).error || msg; } catch (_) { /* không phải JSON */ }
      throw new Error(msg);
    }
    return r;
  }

  function adopt(text) {
    const obj = JSON.parse(text);
    for (const p of obj.pages || []) for (const w of p.widgets || []) w._id = 'w' + (++seq);
    st.layout = obj;
    st.pageIdx = Math.min(st.pageIdx, obj.pages.length - 1);
    if (st.sel && !page().widgets.some((w) => w._id === st.sel)) st.sel = null;
  }

  // Ghi gọn: mỗi widget một dòng, dễ đọc khi mở layout.json bằng VS Code.
  function serialize() {
    const clean = JSON.stringify(st.layout, (k, v) => (k.startsWith('_') ? undefined : v), 2);
    return clean.replace(/\{\s+"kind"[^{}]+\}/g, (s) => s.replace(/\s+/g, ' '));
  }

  const page = () => st.layout.pages[st.pageIdx];
  const selWidget = () => (st.sel ? page().widgets.find((w) => w._id === st.sel) || null : null);

  function fits(c, id, p) {
    p = p || page();
    if (c.x < 0 || c.y < 0 || c.x + c.w > p.cols || c.y + c.h > p.rows) return false;
    return p.widgets.every((o) => o._id === id || o.x + o.w <= c.x || c.x + c.w <= o.x || o.y + o.h <= c.y || c.y + c.h <= o.y);
  }

  function commit(fn) {
    st.hist.push(serialize());
    if (st.hist.length > 80) st.hist.shift();
    fn();
    render();
    scheduleSave();
  }

  function scheduleSave() {
    st.saving = true;
    renderSync();
    clearTimeout(saveTimer);
    saveTimer = setTimeout(save, 400);
  }

  async function save() {
    const text = serialize();
    try {
      await api('PUT', '/layout', text);
      st.lastSaved = text;
      const d = new Date();
      st.savedAt = pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds());
      st.saveError = '';
    } catch (e) {
      st.saveError = e.code === 401 ? 'Thiếu khóa Studio, chưa lưu được' : 'Chưa lưu được: ' + e.message;
      if (e.code === 401) st.conn = 'token';
    }
    st.saving = false;
    renderSync();
    renderBanner();
  }

  function toast(msg) {
    const t = $('toast');
    t.textContent = msg;
    t.classList.add('on');
    clearTimeout(toast.t);
    toast.t = setTimeout(() => t.classList.remove('on'), 2400);
  }

  // ---------- thao tác ----------
  function place(id, c) {
    if (!fits(c, id)) { toast('Không đủ chỗ: bị chồng lên ô khác hoặc ra ngoài lưới'); return; }
    commit(() => Object.assign(page().widgets.find((w) => w._id === id), c));
  }

  function addKind(kind) {
    const c = cat(kind), p = page();
    for (const sz of [c.def, c.min]) {
      const w = Math.min(sz[0], p.cols), h = Math.min(sz[1], p.rows);
      for (let y = 0; y + h <= p.rows; y++) {
        for (let x = 0; x + w <= p.cols; x++) {
          const r = { x, y, w, h };
          if (fits(r, null)) {
            const id = 'w' + (++seq);
            commit(() => { p.widgets.push(Object.assign({ kind, _id: id }, r)); st.sel = id; });
            toast('Đã thêm ' + c.name);
            return;
          }
        }
      }
    }
    toast('Trang này hết chỗ cho ' + c.name + '. Xóa bớt hoặc tạo trang mới.');
  }

  function remove(id) {
    commit(() => { page().widgets = page().widgets.filter((w) => w._id !== id); st.sel = null; });
    toast('Đã xóa khỏi trang. Bấm Hoàn tác nếu nhầm.');
  }

  function undo() {
    if (!st.hist.length) return;
    adopt(st.hist.pop());
    render();
    scheduleSave();
    toast('Đã hoàn tác');
  }

  // ---------- kéo thả ----------
  function geom() {
    const p = page();
    return { cw: GRID_W / p.cols, ch: GRID_H / p.rows };
  }

  function onPointerDown(e) {
    const btn = e.target.closest('[data-act="tile"], [data-act="grip"]');
    if (!btn || e.button !== 0) return;
    const id = btn.closest('.tile').dataset.id;
    const w = page().widgets.find((x) => x._id === id);
    if (!w) return;
    e.preventDefault();
    const scale = btn.getBoundingClientRect().width / btn.offsetWidth || 1;
    drag = { id, mode: btn.dataset.act === 'grip' ? 'size' : 'move', sx: e.clientX, sy: e.clientY, o: { x: w.x, y: w.y, w: w.w, h: w.h }, scale, ghost: null, min: cat(w.kind).min };
    st.sel = id;
    st.focusId = id;
    renderGrid();
    renderInspector();
    window.addEventListener('pointermove', onPointerMove);
    window.addEventListener('pointerup', onPointerUp);
    window.addEventListener('pointercancel', onPointerUp);
  }

  function onPointerMove(e) {
    if (!drag) return;
    const p = page(), g = geom(), o = drag.o;
    const cl = (v, a, b) => Math.max(a, Math.min(b, v));
    const dx = Math.round((e.clientX - drag.sx) / drag.scale / g.cw);
    const dy = Math.round((e.clientY - drag.sy) / drag.scale / g.ch);
    const c = drag.mode === 'move'
      ? { x: cl(o.x + dx, 0, p.cols - o.w), y: cl(o.y + dy, 0, p.rows - o.h), w: o.w, h: o.h }
      : { x: o.x, y: o.y, w: cl(o.w + dx, drag.min[0], p.cols - o.x), h: cl(o.h + dy, drag.min[1], p.rows - o.y) };
    const ok = fits(c, drag.id);
    drag.ghost = Object.assign({ ok }, c);
    const el = $('grid').querySelector(`.tile[data-id="${drag.id}"]`);
    if (!el) return;
    const T = THEMES[st.theme];
    Object.assign(el.style, {
      left: (c.x * g.cw + 3) + 'px', top: (c.y * g.ch + 3) + 'px',
      width: (c.w * g.cw - 6) + 'px', height: (c.h * g.ch - 6) + 'px',
      outline: '2px solid ' + (ok ? T.accent : T.hot), opacity: ok ? '1' : '0.75', zIndex: '5'
    });
    el.classList.add('dragging');
  }

  function onPointerUp() {
    window.removeEventListener('pointermove', onPointerMove);
    window.removeEventListener('pointerup', onPointerUp);
    window.removeEventListener('pointercancel', onPointerUp);
    const d = drag;
    drag = null;
    if (!d || !d.ghost) { if (d) st.focusId = d.id; renderGrid(); return; }
    const g = d.ghost, o = d.o;
    st.focusId = d.id;
    const same = g.x === o.x && g.y === o.y && g.w === o.w && g.h === o.h;
    if (g.ok && !same) {
      commit(() => Object.assign(page().widgets.find((w) => w._id === d.id), { x: g.x, y: g.y, w: g.w, h: g.h }));
    } else {
      renderGrid();
      if (!g.ok) toast('Bị chồng lên ô khác nên đã hủy. Thả vào chỗ trống nhé.');
    }
  }

  function onTileKey(e) {
    const btn = e.target.closest('[data-act="tile"]');
    if (!btn) return;
    const id = btn.closest('.tile').dataset.id;
    const w = page().widgets.find((x) => x._id === id);
    if (!w) return;
    st.focusId = id;
    if (e.key === 'Delete' || e.key === 'Backspace') { e.preventDefault(); remove(id); return; }
    const dir = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key];
    if (!dir) return;
    e.preventDefault();
    st.sel = id;
    const c = e.shiftKey ? { x: w.x, y: w.y, w: w.w + dir[0], h: w.h + dir[1] } : { x: w.x + dir[0], y: w.y + dir[1], w: w.w, h: w.h };
    const min = cat(w.kind).min;
    if (c.w < min[0] || c.h < min[1]) { toast('Đây là cỡ nhỏ nhất'); renderInspector(); return; }
    place(id, c);
  }

  // ---------- vẽ ----------
  function sample(kind) {
    const d = new Date();
    return ({
      clock: [pad(d.getHours()) + ':' + pad(d.getMinutes()), d.toLocaleDateString('vi-VN', { weekday: 'long', day: '2-digit', month: '2-digit' })],
      cpu: ['31%', 'Tải CPU'], gpu: ['58°C', 'Tải 42%'], temps: ['52° · 58°', 'CPU · GPU'],
      ram: ['12.8 GB', 'trên 32 GB'], disks: ['C: 63%', 'D: 81% · E: 47%'], net: ['51.2 Mbps', 'Lên 3.8 Mbps'],
      nowplaying: ['Bài đang phát', 'Nghệ sĩ · Spotify'], media: ['Bài đang phát', 'Nút điều khiển nhạc'],
      playlist: ['Danh sách bài', 'Cần Spotify'], lyrics: ['Lời bài hát', 'Theo thời gian'],
      'discord.voice': ['Kênh thoại', 'Mic · Tai nghe · Rời'], 'discord.servers': ['Server', 'Bấm kênh để vào'],
      'discord.notes': ['Thông báo', 'Theo từng server']
    })[kind] || ['', ''];
  }

  function renderGrid() {
    const p = page(), T = THEMES[st.theme], g = geom();
    const grid = $('grid');
    grid.style.backgroundImage = `linear-gradient(to right, ${T.grid} 1px, transparent 1px), linear-gradient(to bottom, ${T.grid} 1px, transparent 1px)`;
    grid.style.backgroundSize = `${g.cw}px ${g.ch}px`;
    grid.innerHTML = p.widgets.map((w) => {
      const c = cat(w.kind), key = c.type === 'key', sel = w._id === st.sel;
      const pw = w.w * g.cw - 6, ph = w.h * g.ch - 6;
      const name = w.label || c.name;
      const aria = `${name}, cột ${w.x + 1} hàng ${w.y + 1}, cỡ ${w.w} nhân ${w.h}`;
      let inner;
      if (key) {
        const cap = Math.max(26, Math.min(ph - 18, pw - 8, 60));
        inner = `<span class="cap-wrap"><span class="cap" style="width:${cap}px;height:${cap}px;background:${T.capBg};box-shadow:${T.capShadow};border:${T.capBorder}">${svg(c.icon)}</span><span class="key-lbl" style="color:${T.muted}">${esc(name)}</span></span>`;
      } else {
        const s = sample(w.kind);
        const vSize = Math.max(12, Math.min(26, Math.round(Math.min(ph * 0.34, pw * 0.15))));
        const showLabel = w.w >= 2 && w.h >= 2, showSub = w.h >= 3 || (w.w >= 4 && w.h >= 2);
        inner = `<span class="lbl" style="color:${T.muted}">${svg(c.icon)}${showLabel ? esc(name) : ''}</span>` +
          `<span class="val" style="font-size:${vSize}px">${esc(s[0])}</span>` +
          (showSub ? `<span class="sub" style="color:${T.muted}">${esc(s[1])}</span>` : '');
      }
      return `<div class="tile" data-id="${w._id}" style="left:${w.x * g.cw + 3}px;top:${w.y * g.ch + 3}px;width:${pw}px;height:${ph}px;` +
        `background:${key ? 'transparent' : T.card};border:1px solid ${key ? 'transparent' : T.border};outline:${sel ? '2px solid ' + T.accent : 'none'};outline-offset:1px">` +
        `<button type="button" class="body" data-act="tile" aria-label="${esc(aria)}" aria-pressed="${sel}" style="color:${T.text}">${inner}</button>` +
        (sel ? `<button type="button" class="grip" data-act="grip" aria-label="Đổi cỡ ${esc(name)}" style="color:${T.accent}"><svg viewBox="0 0 14 14" aria-hidden="true"><path d="M12 3v9H3M12 8l-4 4"/></svg></button>` : '') +
        '</div>';
    }).join('');
    // Vẽ lại làm mất ô đang được chọn bằng bàn phím/chuột: trả focus về đúng ô đó.
    if (st.focusId) {
      const f = grid.querySelector(`.tile[data-id="${st.focusId}"] .body`);
      if (f) f.focus({ preventScroll: true });
      st.focusId = null;
    }
  }

  function renderScreen() {
    const T = THEMES[st.theme];
    const scr = $('screen');
    scr.style.background = T.bg;
    scr.style.color = T.text;
    const d = new Date();
    $('mock-clock').textContent = pad(d.getHours()) + ':' + pad(d.getMinutes());
    $('mock-date').textContent = d.toLocaleDateString('vi-VN', { weekday: 'long', day: '2-digit', month: '2-digit' });
    $('mock-date').style.color = T.muted;
    $('mock-pc').textContent = st.status ? st.status.machine : '';
    $('mock-dots').innerHTML = st.layout.pages.map((_, i) =>
      `<i style="width:${i === st.pageIdx ? 15 : 5}px;background:${i === st.pageIdx ? T.accent : T.dot}"></i>`).join('');
    $('theme-switch').innerHTML = Object.keys(THEMES).map((k) =>
      `<button type="button" data-theme="${k}" aria-pressed="${k === st.theme}">${THEMES[k].name}</button>`).join('');
    const p = page();
    $('grid-note').textContent = `Lưới ${p.cols} × ${p.rows} ô · chấm dưới cùng là các trang, trên điện thoại vuốt ngang để đổi trang`;
  }

  // Trạng thái được hỏi lại mỗi 2 giây: chỉ thay HTML khi nội dung đổi, kẻo nút đang bấm/đang chọn bị thay mới.
  function setHtml(el, html) {
    if (el.dataset.html !== html) {
      el.innerHTML = html;
      el.dataset.html = html;
    }
  }

  function renderSide() {
    const phones = st.status ? st.status.phones : [];
    let dev =
      `<div class="device">${svg('M3 7h18v10H3zM18.5 12h.01')}<span><b>Điện thoại Android</b>` +
      `<small style="color:${phones.length ? 'var(--ok)' : 'var(--muted)'}">${phones.length ? 'Đã kết nối · ' + esc(phones.map(phoneLabel).join(', ')) : 'Chưa kết nối'}</small></span></div>`;
    if (st.status && st.status.cpuTemp && !st.status.cpuTemp.ok) {
      dev += `<button type="button" class="side-btn" data-goto="connect" style="color:var(--warn);font-weight:500;justify-content:flex-start">${svg('M14 14.8V5a2 2 0 0 0-4 0v9.8a4 4 0 1 0 4 0z')}Nhiệt độ CPU chưa bật · xem cách bật</button>`;
    }
    setHtml($('devices'), dev);
    $('page-count').textContent = st.layout.pages.length + ' trang';
    setHtml($('pages'), st.layout.pages.map((p, i) =>
      `<button type="button" class="side-btn" data-page="${i}" aria-pressed="${!st.pane && i === st.pageIdx}"><span>${esc(p.name || 'Trang ' + (i + 1))}</span><span class="meta">${p.widgets.length} ô</span></button>`).join(''));
    $('nav-connect').setAttribute('aria-pressed', String(st.pane === 'connect'));
  }

  function renderSync() {
    const el = $('sync');
    el.className = st.saveError ? 'error' : st.saving ? 'saving' : '';
    el.textContent = st.saveError || (st.saving ? 'Đang lưu…' : st.savedAt ? 'Đã lưu ' + st.savedAt + ' · đã gửi sang điện thoại' : 'Đã đồng bộ với layout.json');
    $('undo').disabled = !st.hist.length;
  }

  function renderTop() {
    const t = $('page-title');
    if (document.activeElement !== t) t.value = page().name || '';
    $('del-page').disabled = st.layout.pages.length <= 1;
    renderSync();
  }

  function renderInspector() {
    const w = selWidget(), p = page();
    let html = '';
    if (w) {
      const c = cat(w.kind), key = c.type === 'key';
      html += `<div class="head">${svg(c.icon)}<span><b>${esc(w.label || c.name)}</b><small class="muted">${key ? 'Phím' : 'Widget'} · kind "${esc(w.kind)}"</small></span></div>`;
      if (!c.ready) html += '<p class="note-warn">Điện thoại bản hiện tại chưa vẽ được mục này, sẽ hiện thẻ "chưa được hỗ trợ". Layout vẫn lưu bình thường.</p>';
      if (key) {
        html += `<div class="field"><label for="key-label">Nhãn trên phím</label><input id="key-label" maxlength="18" value="${esc(w.label || '')}" placeholder="${esc(c.name)}"></div>`;
        html += '<div class="field"><label for="key-action">Hành động</label><select id="key-action">' +
          Object.keys(CATALOG).filter((k) => CATALOG[k].type === 'key').map((k) =>
            `<option value="${k}"${k === w.kind ? ' selected' : ''}>${esc(CATALOG[k].name)}</option>`).join('') + '</select></div>';
      }
      html += '<h3>Vị trí và kích thước</h3>';
      for (const [label, f] of [['Cột', 'x'], ['Hàng', 'y'], ['Rộng', 'w'], ['Cao', 'h']]) {
        const v = f === 'x' || f === 'y' ? w[f] + 1 : w[f];
        html += `<div class="stepper"><span>${label}</span><button type="button" data-step="${f}" data-d="-1" aria-label="Giảm ${label}">−</button><output>${v}</output><button type="button" data-step="${f}" data-d="1" aria-label="Tăng ${label}">+</button></div>`;
      }
      if (!key) {
        const sizes = [['S', c.min], ['M', c.def], ['L', [c.def[0] + 2, c.def[1] + 1]], ['XL', [c.def[0] + 4, c.def[1] + 2]]]
          .map(([n, s]) => [n, Math.min(s[0], p.cols), Math.min(s[1], p.rows)]);
        html += '<div class="presets">' + sizes.map(([n, sw, sh]) =>
          `<button type="button" data-size="${sw}x${sh}" aria-pressed="${w.w === sw && w.h === sh}" aria-label="Cỡ ${n}, ${sw} nhân ${sh}">${n}<small>${sw}×${sh}</small></button>`).join('') + '</div>';
      }
      html += '<button type="button" class="btn danger" data-act="remove">Xóa khỏi trang</button>';
    } else {
      const used = p.widgets.reduce((a, x) => a + x.w * x.h, 0), total = p.cols * p.rows;
      html += `<h3>Trang này</h3><p style="margin:0;font-size:13px">${p.widgets.length} ô · dùng ${used}/${total} ô lưới (${Math.round(used / total * 100)}%)</p>`;
      html += '<p class="muted small" style="margin:0;line-height:1.5">Bấm vào một ô trên điện thoại để chỉnh.</p>';
    }
    html += `<div class="sep"></div><button type="button" class="btn" data-act="json" aria-expanded="${st.showJson}">${st.showJson ? 'Ẩn layout.json' : 'Xem layout.json'}</button>`;
    if (st.showJson) html += `<pre class="json">${esc(serialize())}</pre>`;
    $('inspector').innerHTML = html;
  }

  function renderLib() {
    $('lib-tabs').innerHTML = [['key', 'Phím'], ['widget', 'Widget']].map(([k, n]) =>
      `<button type="button" data-lib="${k}" aria-pressed="${st.lib === k}">${n}</button>`).join('');
    const q = st.q.trim().toLowerCase();
    const items = Object.keys(CATALOG).filter((k) => CATALOG[k].type === st.lib && (!q || CATALOG[k].name.toLowerCase().includes(q)));
    $('lib-count').textContent = items.length + ' mục';
    $('lib-grid').innerHTML = items.length ? items.map((k) => {
      const c = CATALOG[k];
      return `<button type="button" class="lib-item" data-add="${k}" aria-label="Thêm ${esc(c.name)}">${svg(c.icon)}<span><b>${esc(c.name)}</b>` +
        `<small class="${c.ready ? 'ready' : ''}">${c.def[0]}×${c.def[1]} · ${c.ready ? 'điện thoại đã vẽ được' : 'sắp có'}</small></span></button>`;
    }).join('') : `<p class="muted small" style="margin:0">Không có mục nào khớp "${esc(st.q)}".</p>`;
  }

  const USB_STATE = {
    device: 'Đã mở đường cáp',
    unauthorized: 'Đang chờ bấm "Cho phép" trên điện thoại',
    offline: 'Mất liên lạc. Rút cáp ra cắm lại'
  };

  function usbHtml(u) {
    const p = (t) => `<p class="muted small" style="margin:0;line-height:1.6">${t}</p>`;
    if (!u || !u.adb) return p('Không tìm thấy adb.exe trên máy, nên chưa dùng được cáp. Cài Android SDK Platform Tools (Android Studio có sẵn), rồi chạy lại DeckAgent.');
    const list = u.devices.length
      ? '<ul class="ip-list">' + u.devices.map((d) =>
          `<li><b>${esc(d.serial)}</b> <span style="color:${d.forwarded ? 'var(--ok)' : 'var(--warn)'}">${esc(d.forwarded ? USB_STATE.device : USB_STATE[d.state] || d.state)}</span></li>`).join('') + '</ul>'
      : p('Chưa thấy điện thoại nào. Cắm cáp và bật Gỡ lỗi USB trên điện thoại.');
    return list + p('Trên điện thoại chọn tab "Cáp USB" rồi nhập mã ghép đôi (chỉ lần đầu). adb: ' + esc(u.adb));
  }

  /// Hướng dẫn bật nhiệt độ CPU theo đúng bước còn thiếu trên máy này.
  function cpuTempHtml(c) {
    const p = (t) => `<p class="muted small" style="margin:0;line-height:1.6">${t}</p>`;
    if (!c) return '';
    if (c.ok) return `<p style="margin:0;font-size:13px;color:var(--ok)">Đang đọc được nhiệt độ CPU.</p>`;
    if (!c.pawnio) {
      const cmd = 'winget install namazso.PawnIO';
      return p('Windows không cho chương trình bình thường đọc cảm biến nhiệt bên trong CPU. Cần cài driver <b>PawnIO</b> (driver chính thức mà thư viện đọc cảm biến dùng, chạy ở tầng nhân Windows). Chỉ cài một lần.') +
        p('1. Mở PowerShell bằng quyền Admin (bấm phải nút Start › Terminal (Admin)), dán lệnh này rồi Enter:') +
        `<div style="display:flex;gap:8px;align-items:center"><code class="input" style="display:flex;align-items:center;flex:1">${cmd}</code>` +
        `<button type="button" class="btn" data-copy="${cmd}">Chép lệnh</button></div>` +
        p('2. Chạy lại DeckAgent bằng quyền Admin.') +
        p('Không cài cũng được: mọi thứ khác vẫn chạy, chỉ ô nhiệt độ CPU hiện "--".');
    }
    if (!c.admin) return p('Đã có driver PawnIO. Còn thiếu một bước: tắt DeckAgent rồi chạy lại bằng quyền Admin (ví dụ mở VS Code bằng "Run as administrator" rồi chạy dotnet run).');
    return p('Đã có PawnIO và quyền Admin mà vẫn chưa đọc được: có thể thư viện chưa hỗ trợ cảm biến của CPU này.');
  }

  // Liên kết Spotify: hướng dẫn tạo app riêng, nhập Client ID, mở trang đăng nhập Spotify.
  function spotifyHtml(sp) {
    const p = (t) => `<p class="muted small" style="margin:0;line-height:1.6">${t}</p>`;
    if (!sp) return '';
    const err = sp.error ? `<p class="small" style="margin:0;color:var(--danger)">${esc(sp.error)}</p>` : '';
    if (sp.linked) {
      return `<p style="margin:0;font-size:13px;color:var(--ok)">Đã liên kết. Điện thoại hiện danh sách bài sắp phát và âm lượng Spotify.</p>` + err +
        '<div><button type="button" class="btn danger" data-sp="unlink">Hủy liên kết</button></div>';
    }
    return p('Để xem danh sách bài sắp phát và chỉnh âm lượng Spotify. Cần tài khoản <b>Spotify Premium</b>. Làm một lần:') +
      p('1. Mở <a href="https://developer.spotify.com/dashboard" target="_blank" rel="noopener">developer.spotify.com/dashboard</a>, đăng nhập bằng tài khoản Spotify của bạn, bấm <b>Create app</b>.') +
      p('2. Tên và mô tả điền gì cũng được. Ô <b>Redirect URI</b> dán đúng địa chỉ này rồi bấm Add; phần API chọn <b>Web API</b>; bấm Save.') +
      `<div style="display:flex;gap:8px;align-items:center"><code class="input" style="display:flex;align-items:center;flex:1">${esc(sp.redirectUri)}</code>` +
      `<button type="button" class="btn" data-copy="${esc(sp.redirectUri)}">Chép</button></div>` +
      p('3. Mở app vừa tạo › Settings, chép <b>Client ID</b> dán vào ô dưới, bấm Liên kết. Một tab Spotify mở ra, bấm Đồng ý.') +
      `<div style="display:flex;gap:8px;align-items:center"><label for="sp-client" class="sr-only">Client ID</label>` +
      `<input id="sp-client" class="input" style="flex:1" placeholder="Client ID (32 ký tự)" value="${esc(sp.clientId || '')}" autocomplete="off" spellcheck="false">` +
      '<button type="button" class="btn primary" data-sp="link">Liên kết Spotify</button></div>' + err;
  }

  // Discord: hướng dẫn tạo app riêng, nhập Client ID + Client Secret; agent tự nói chuyện với app Discord trên máy.
  function discordHtml(d) {
    const p = (t) => `<p class="muted small" style="margin:0;line-height:1.6">${t}</p>`;
    if (!d) return '';
    const err = d.error ? `<p class="small" style="margin:0;color:var(--danger)">${esc(d.error)}</p>` : '';
    const state = {
      ready: ['ok', 'Đã kết nối với Discord. Điện thoại điều khiển được mic, kênh thoại và xem thông báo.'],
      authorizing: ['', 'Mở app Discord trên máy tính: đang có hộp hỏi cho phép DeckApp. Bấm <b>Authorize</b>.'],
      connecting: ['', 'Đang kết nối với Discord…'],
      no_discord: ['', 'Discord chưa mở trên máy tính. Mở Discord là DeckApp tự kết nối.'],
      error: ['danger', 'Chưa kết nối được.']
    }[d.status];
    if (d.status !== 'need_setup' && state) {
      return `<p style="margin:0;font-size:13px${state[0] ? ';color:var(--' + state[0] + ')' : ''}">${state[1]}</p>` + err +
        '<div style="display:flex;gap:8px"><button type="button" class="btn" data-dc="reconnect">Kết nối lại</button>' +
        '<button type="button" class="btn danger" data-dc="unlink">Gỡ liên kết</button></div>';
    }
    return p('Để bật/tắt mic, vào kênh thoại nhanh và xem thông báo theo từng server. DeckApp nói chuyện với app Discord đang mở trên máy này (không dùng mật khẩu hay token tài khoản). Làm một lần:') +
      p('1. Mở <a href="https://discord.com/developers/applications" target="_blank" rel="noopener">discord.com/developers/applications</a>, đăng nhập đúng tài khoản Discord bạn dùng trên máy, bấm <b>New Application</b>, đặt tên (ví dụ DeckApp).') +
      p('2. Mục <b>OAuth2</b> › Redirects › Add Redirect, dán địa chỉ này rồi bấm Save Changes:') +
      `<div style="display:flex;gap:8px;align-items:center"><code class="input" style="display:flex;align-items:center;flex:1">${esc(d.redirectUri)}</code>` +
      `<button type="button" class="btn" data-copy="${esc(d.redirectUri)}">Chép</button></div>` +
      p('3. Cũng ở mục OAuth2: chép <b>Client ID</b>; bấm <b>Reset Secret</b> rồi chép <b>Client Secret</b>. Dán cả hai vào dưới, bấm Kết nối. Discord sẽ hỏi cho phép, bấm Authorize.') +
      `<label for="dc-id" class="sr-only">Client ID</label><input id="dc-id" class="input" placeholder="Client ID (dãy số)" value="${esc(d.clientId || '')}" autocomplete="off" spellcheck="false">` +
      '<div style="display:flex;gap:8px;align-items:center"><label for="dc-secret" class="sr-only">Client Secret</label>' +
      '<input id="dc-secret" class="input" type="password" style="flex:1" placeholder="Client Secret" autocomplete="off" spellcheck="false">' +
      '<button type="button" class="btn primary" data-dc="setup">Kết nối Discord</button></div>' +
      p('Client Secret chỉ lưu trong máy này (config.json), chỉ gửi cho Discord. Đừng chia sẻ file đó.') + err;
  }

  // Kết nối qua cáp đi vào 127.0.0.1 của máy tính.
  const phoneLabel = (ip) => (/^(::ffff:)?127\.0\.0\.1$|^::1$/.test(ip) ? 'qua cáp USB' : ip);

  function renderConnect() {
    const s = st.status;
    setHtml($('connect'), !s ? '<p class="muted">Đang lấy thông tin từ DeckAgent…</p>' :
      '<h1>Kết nối thiết bị</h1>' +
      '<div class="panel"><h2>Điện thoại qua Wi‑Fi</h2>' +
      '<p class="muted small" style="margin:0;line-height:1.6">Điện thoại và máy tính dùng chung Wi‑Fi. Trong app DeckApp, nhập một IP bên dưới và mã ghép đôi. Sai 5 lần thì IP đó bị khóa 1 phút.</p>' +
      `<span class="code">${esc(s.code.slice(0, 3) + ' ' + s.code.slice(3))}</span>` +
      '<ul class="ip-list">' + s.ips.map((x) => `<li><b>${esc(x.ip)}</b> <span class="muted">(${esc(x.nic)})</span></li>`).join('') + '</ul>' +
      `<p class="muted small" style="margin:0">Cổng ${s.port}. Lần đầu nhớ mở tường lửa cho cổng này (lệnh trong README.md).</p></div>` +
      `<div class="panel"><h2>Đang kết nối</h2><p style="margin:0;font-size:13px">${s.phones.length ? s.phones.map((ip) => esc(phoneLabel(ip))).join('<br>') : '<span class="muted">Chưa có điện thoại nào.</span>'}</p></div>` +
      '<div class="panel"><h2>Điện thoại qua cáp USB</h2>' + usbHtml(s.usb) + '</div>' +
      '<div class="panel" id="cpu-temp"><h2>Nhiệt độ CPU</h2>' + cpuTempHtml(s.cpuTemp) + '</div>' +
      '<div class="panel"><h2>Spotify</h2>' + spotifyHtml(s.spotify) + '</div>' +
      '<div class="panel"><h2>Discord</h2>' + discordHtml(s.discord) + '</div>' +
      `<p class="muted small" style="margin:0">File layout: ${esc(s.layoutPath)}</p>`);
  }

  function renderBanner() {
    const b = $('banner');
    const msg = st.conn === 'token'
      ? 'Studio chưa có khóa. Mở Studio bằng đường link in trong cửa sổ DeckAgent (giữ Ctrl rồi bấm vào link).'
      : st.conn === 'down' ? 'Không nói chuyện được với DeckAgent. Kiểm tra cửa sổ DeckAgent còn chạy không; Studio tự kết nối lại.' : '';
    b.hidden = !msg;
    b.textContent = msg;
  }

  function render() {
    if (!st.layout) return;
    $('editor').hidden = !!st.pane;
    $('connect').hidden = st.pane !== 'connect';
    renderSide();
    renderBanner();
    if (st.pane === 'connect') { renderConnect(); return; }
    renderTop();
    renderScreen();
    renderGrid();
    renderInspector();
    renderLib();
  }

  // ---------- sự kiện ----------
  $('grid').addEventListener('pointerdown', onPointerDown);
  $('grid').addEventListener('keydown', onTileKey);

  $('pages').addEventListener('click', (e) => {
    const b = e.target.closest('[data-page]');
    if (!b) return;
    st.pageIdx = +b.dataset.page; st.sel = null; st.pane = null;
    render();
  });
  $('add-page').addEventListener('click', () => {
    if (st.layout.pages.length >= 20) { toast('Tối đa 20 trang'); return; }
    commit(() => {
      st.layout.pages.push({ name: 'Trang ' + (st.layout.pages.length + 1), cols: 12, rows: 6, widgets: [] });
      st.pageIdx = st.layout.pages.length - 1; st.sel = null; st.pane = null;
    });
  });
  $('nav-connect').addEventListener('click', () => { st.pane = st.pane === 'connect' ? null : 'connect'; st.sel = null; render(); });
  $('devices').addEventListener('click', (e) => {
    if (!e.target.closest('[data-goto]')) return;
    st.pane = 'connect'; st.sel = null; render();
    const el = $('cpu-temp');
    if (el) el.scrollIntoView({ behavior: 'smooth', block: 'center' });
  });
  $('connect').addEventListener('click', async (e) => {
    const sp = e.target.closest('[data-sp]');
    if (sp) {
      try {
        if (sp.dataset.sp === 'unlink') {
          await api('POST', '/spotify/unlink');
          toast('Đã hủy liên kết Spotify');
        } else {
          const clientId = $('sp-client').value.trim();
          const r = await (await api('POST', '/spotify/start', JSON.stringify({ clientId }))).json();
          window.open(r.url, '_blank', 'noopener');
          toast('Đăng nhập Spotify trong tab mới, bấm Đồng ý');
        }
        pollStatus();
      } catch (err) {
        toast(err.message);
      }
      return;
    }
    const dc = e.target.closest('[data-dc]');
    if (dc) {
      try {
        const act = dc.dataset.dc;
        if (act === 'setup') {
          await api('POST', '/discord/setup', JSON.stringify({ clientId: $('dc-id').value.trim(), clientSecret: $('dc-secret').value.trim() }));
          toast('Mở Discord và bấm Authorize trong hộp hỏi');
        } else {
          await api('POST', '/discord/' + act);
          toast(act === 'unlink' ? 'Đã gỡ liên kết Discord' : 'Đang kết nối lại');
        }
        pollStatus();
      } catch (err) {
        toast(err.message);
      }
      return;
    }
    const b = e.target.closest('[data-copy]');
    if (!b) return;
    try { await navigator.clipboard.writeText(b.dataset.copy); toast('Đã chép lệnh'); } catch (_) { toast('Không chép được, hãy bôi đen lệnh rồi Ctrl + C'); }
  });
  $('page-title').addEventListener('change', (e) => {
    const v = e.target.value.trim();
    if (!v) { e.target.value = page().name; return; }
    commit(() => { page().name = v; });
  });
  $('undo').addEventListener('click', undo);
  $('del-page').addEventListener('click', () => {
    if (st.layout.pages.length <= 1) return;
    const name = page().name;
    commit(() => { st.layout.pages.splice(st.pageIdx, 1); st.pageIdx = Math.max(0, st.pageIdx - 1); st.sel = null; });
    toast('Đã xóa trang ' + name + '. Bấm Hoàn tác nếu nhầm.');
  });
  $('theme-switch').addEventListener('click', (e) => {
    const b = e.target.closest('[data-theme]');
    if (!b) return;
    st.theme = b.dataset.theme;
    localStorage.setItem('deck-theme', st.theme);
    render();
  });
  $('lib-tabs').addEventListener('click', (e) => {
    const b = e.target.closest('[data-lib]');
    if (b) { st.lib = b.dataset.lib; renderLib(); }
  });
  $('lib-search').addEventListener('input', (e) => { st.q = e.target.value; renderLib(); });
  $('lib-grid').addEventListener('click', (e) => {
    const b = e.target.closest('[data-add]');
    if (b) addKind(b.dataset.add);
  });
  $('inspector').addEventListener('click', (e) => {
    const w = selWidget();
    const b = e.target.closest('button');
    if (!b) return;
    if (b.dataset.act === 'json') { st.showJson = !st.showJson; renderInspector(); return; }
    if (!w) return;
    if (b.dataset.act === 'remove') { remove(w._id); return; }
    if (b.dataset.step) {
      const f = b.dataset.step, r = { x: w.x, y: w.y, w: w.w, h: w.h };
      r[f] += +b.dataset.d;
      const min = cat(w.kind).min;
      if ((f === 'w' && r.w < min[0]) || (f === 'h' && r.h < min[1])) { toast('Đây là cỡ nhỏ nhất'); return; }
      place(w._id, r);
      return;
    }
    if (b.dataset.size) {
      const [sw, sh] = b.dataset.size.split('x').map(Number), p = page();
      place(w._id, { x: Math.min(w.x, p.cols - sw), y: Math.min(w.y, p.rows - sh), w: sw, h: sh });
    }
  });
  $('inspector').addEventListener('change', (e) => {
    const w = selWidget();
    if (!w) return;
    if (e.target.id === 'key-label') {
      const v = e.target.value.trim();
      commit(() => { if (v) w.label = v; else delete w.label; });
    } else if (e.target.id === 'key-action') {
      commit(() => { w.kind = e.target.value; });
    }
  });

  // File bị sửa ở chỗ khác (VS Code…): quay lại cửa sổ Studio thì tải lại.
  window.addEventListener('focus', async () => {
    if (!st.layout || st.saving || drag) return;
    try {
      const text = await (await api('GET', '/layout')).text();
      if (text !== st.lastSaved) {
        st.lastSaved = text;
        adopt(text);
        st.hist = [];
        render();
        toast('Đã tải lại layout.json vì file vừa được sửa ở nơi khác');
      }
    } catch (_) { /* pollStatus sẽ báo lỗi */ }
  });

  async function pollStatus() {
    try {
      st.status = await (await api('GET', '/status')).json();
      if (st.conn !== 'ok') { st.conn = 'ok'; renderBanner(); }
      renderSide();
      if (st.pane === 'connect') renderConnect();
      else if (st.layout && !drag) $('mock-pc').textContent = st.status.machine;
    } catch (e) {
      st.conn = e.code === 401 ? 'token' : 'down';
      renderBanner();
    }
  }

  async function start() {
    try {
      const text = await (await api('GET', '/layout')).text();
      st.lastSaved = text;
      adopt(text);
      await pollStatus();
      render();
    } catch (e) {
      st.conn = e.code === 401 ? 'token' : 'down';
      renderBanner();
      setTimeout(start, 3000);
      return;
    }
    setInterval(pollStatus, 2000);
    setInterval(() => { if (!drag && !st.pane && st.layout) { renderScreen(); } }, 30000);
  }
  start();
})();
