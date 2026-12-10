// DeckApp Studio: chỉnh layout.json qua API của DeckAgent. Không dùng thư viện ngoài.
'use strict';
(function () {
  const $ = (id) => document.getElementById(id);
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const svg = (d) => `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="${d}"/></svg>`;
  const pad = (n) => String(n).padStart(2, '0');
  const hhmm = (d) => pad(d.getHours()) + ':' + pad(d.getMinutes());
  const viDate = (d) => d.toLocaleDateString('vi-VN', { weekday: 'long', day: '2-digit', month: '2-digit' });
  const GRID_W = 672, GRID_H = 246;

  // ---------- danh mục widget và phím ----------
  const K = (name, icon) => ({ name, icon, type: 'key', def: [2, 3], min: [1, 1], ready: true });
  const W = (name, icon, def, min) => ({ name, icon, type: 'widget', def, min, ready: true });
  const CATALOG = {
    'key.mic': K('Mic (Discord)', 'M12 3a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM5 11a7 7 0 0 0 14 0M12 18v3'),
    'key.deafen': K('Tai nghe (Discord)', 'M3 14v-2a9 9 0 0 1 18 0v2M3 14h3v6H4a1 1 0 0 1-1-1zM21 14h-3v6h2a1 1 0 0 0 1-1z'),
    'key.output': K('Đầu ra âm thanh', 'M4 6h16v10H4zM8 20h8M12 16v4'),
    'key.speaker': K('Tắt tiếng máy tính', 'M11 5 6 9H2v6h4l5 4zM23 9l-6 6M17 9l6 6'),
    'key.media': K('Phát / tạm dừng nhạc', 'M6 4h4v16H6zM14 4h4v16h-4z'),
    'key.app': K('Mở ứng dụng', 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM16.5 13v7M13 16.5h7'),
    'key.web': K('Mở trang web', 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18'),
    'key.folder': K('Mở thư mục', 'M3 6a1 1 0 0 1 1-1h5l2 2h9a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z'),
    'key.hotkey': K('Tổ hợp phím', 'M3 6h18v12H3zM7 10h.01M11 10h.01M15 10h.01M7 14h10'),
    'key.text': K('Gõ sẵn đoạn chữ', 'M4 7V5h16v2M9 19h6M12 5v14'),
    'key.macro': K('Macro (nhiều bước)', 'M5 4h4v4H5zM15 10h4v4h-4zM5 16h4v4H5zM9 6h3v12H9M12 12h3'),
    'key.keyfolder': K('Thư mục phím', 'M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z'),
    'key.shot': K('Chụp màn hình', 'M4 8V6a2 2 0 0 1 2-2h2M16 4h2a2 2 0 0 1 2 2v2M20 16v2a2 2 0 0 1-2 2h-2M8 20H6a2 2 0 0 1-2-2v-2M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z'),
    'obs.rec': K('OBS: Ghi hình', 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z'),
    'obs.pause': K('OBS: Tạm dừng ghi', 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM10 9v6M14 9v6'),
    'obs.live': K('OBS: Phát trực tiếp', 'M4.9 19.1a10 10 0 0 1 0-14.2M19.1 4.9a10 10 0 0 1 0 14.2M7.8 16.2a6 6 0 0 1 0-8.4M16.2 7.8a6 6 0 0 1 0 8.4M12 13a1 1 0 1 0 0-2 1 1 0 0 0 0 2z'),
    'obs.scene': K('OBS: Chuyển cảnh', 'M3 6h12v12H3zM15 10l5-3v10l-5-3z'),
    'obs.audio': K('OBS: Tắt tiếng nguồn âm thanh', 'M11 5 6 9H2v6h4l5 4zM15.5 8.5a5 5 0 0 1 0 7'),
    'obs.source': K('OBS: Ẩn / hiện nguồn', 'M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z'),
    'obs.shot': K('OBS: Chụp khung hình', 'M4 8V6a2 2 0 0 1 2-2h2M16 4h2a2 2 0 0 1 2 2v2M20 16v2a2 2 0 0 1-2 2h-2M8 20H6a2 2 0 0 1-2-2v-2M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z'),
    'obs.replay': K('OBS: Lưu replay', 'M3 12a9 9 0 1 0 3-6.7L3 8M3 3v5h5M12 8v4l3 2'),
    'obs.vcam': K('OBS: Camera ảo', 'M3 7h12v10H3zM15 10l6-3v10l-6-3z'),
    clock: W('Đồng hồ', 'M12 7v5l3 2M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0z', [3, 2], [2, 1]),
    cpu: W('CPU', 'M9 9h6v6H9zM5 5h14v14H5zM9 2v3M15 2v3M9 19v3M15 19v3M2 9h3M2 15h3M19 9h3M19 15h3', [5, 3], [2, 1]),
    ram: W('RAM', 'M3 8h18v8H3zM7 8v8M11 8v8M15 8v8M5 16v3M19 16v3', [4, 2], [2, 1]),
    disks: W('Ổ đĩa', 'M4 6c0-1.7 3.6-3 8-3s8 1.3 8 3v12c0 1.7-3.6 3-8 3s-8-1.3-8-3zM4 6c0 1.7 3.6 3 8 3s8-1.3 8-3', [4, 3], [2, 2]),
    net: W('Mạng', 'M7 4v16M7 20l-3-3M7 20l3-3M17 20V4M17 4l-3 3M17 4l3 3', [3, 3], [2, 1]),
    media: W('Media đầy đủ', 'M3 5h18v14H3zM10 9l5 3-5 3z', [4, 6], [3, 3]),
    gpu: W('GPU', 'M2 7h20v10H2zM8 12h.01M12 10v4M16 10v4M6 17v3M18 17v3', [5, 3], [2, 1]),
    temps: W('Nhiệt độ', 'M14 14.8V5a2 2 0 0 0-4 0v9.8a4 4 0 1 0 4 0z', [4, 3], [2, 2]),
    nowplaying: W('Thanh đang phát', 'M9 18V5l12-2v13M6 21a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM18 19a3 3 0 1 0 0-6 3 3 0 0 0 0 6z', [8, 1], [4, 1]),
    playlist: W('Danh sách bài', 'M3 6h12M3 12h12M3 18h8M17 18V9l4-1', [4, 6], [3, 3]),
    lyrics: W('Lời bài hát', 'M4 6h16M4 10h10M4 14h16M4 18h8', [4, 6], [3, 2]),
    'discord.voice': W('Discord: kênh thoại', 'M12 3a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM5 11a7 7 0 0 0 14 0M12 18v3', [3, 6], [3, 3]),
    'discord.servers': W('Discord: server và kênh', 'M4 4h6v6H4zM4 14h6v6H4zM14 6h7M14 12h7M14 18h5', [5, 6], [4, 3]),
    'discord.notes': W('Discord: thông báo', 'M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9M10.3 21a1.9 1.9 0 0 0 3.4 0', [4, 6], [3, 3])
  };
  const UNKNOWN = { name: 'Không rõ', type: 'widget', icon: 'M12 17h.01M9.1 9a3 3 0 0 1 5.8 1c0 2-3 3-3 3', def: [2, 2], min: [1, 1], ready: false };
  const cat = (kind) => CATALOG[kind] || Object.assign({}, UNKNOWN, { name: kind });

  // ---------- Cài đặt › Giao diện: lưu trong layout.json ("appearance") để điện thoại cũng đọc được ----------
  // Bán kính (radius) là cỡ trên khung xem trước, nhỏ hơn trên điện thoại thật khoảng 0.6 lần.
  const DARK = { text: '#F2F5FF', muted: '#A9B2CC', off: 'rgba(255,255,255,.10)', grid: 'rgba(255,255,255,.05)', accent: '#5EE0FF', mid: '#FFB020', hot: '#FF5A3C', dot: 'rgba(255,255,255,.38)' };
  const LOOKS = {
    glass: Object.assign({}, DARK, { name: 'Liquid glass', desc: 'Kính trong, viền sáng, nền có quầng màu', radius: 14,
      card: 'linear-gradient(160deg,rgba(255,255,255,.11),rgba(255,255,255,.035) 45%,rgba(255,255,255,.06))', cardShadow: 'inset 0 1px 0 rgba(255,255,255,.30), inset 0 0 0 1px rgba(255,255,255,.08), 0 8px 20px rgba(0,0,0,.30)',
      capBg: 'linear-gradient(180deg,rgba(255,255,255,.16),rgba(255,255,255,.06))', capShadow: 'inset 0 1px 0 rgba(255,255,255,.25), 0 3px 0 rgba(0,0,0,.38)' }),
    flat: Object.assign({}, DARK, { name: 'Đồng hồ đo đặc', desc: 'Khối đặc, phẳng, số to dễ đọc', radius: 9, card: '#141A26', cardShadow: 'none',
      capBg: '#1C2433', capShadow: '0 3px 0 rgba(0,0,0,.45)' }),
    hud: Object.assign({}, DARK, { name: 'HUD mảnh', desc: 'Viền mảnh, góc nhấn như màn điều khiển', radius: 3, card: 'rgba(94,224,255,.025)', cardShadow: 'inset 0 0 0 1px rgba(94,224,255,.22)',
      grid: 'rgba(94,224,255,.06)', capBg: 'rgba(94,224,255,.06)', capShadow: 'inset 0 0 0 1px rgba(94,224,255,.35)' }),
    light: { name: 'Sáng ấm', desc: 'Nền kem, chữ nâu, dễ nhìn ban ngày', own: '#EFE8DA', radius: 11, card: '#FBF7EF', cardShadow: '0 4px 12px rgba(80,60,30,.08)',
      text: '#2B2116', muted: '#6A5A46', off: '#E6DCC8', grid: 'rgba(43,33,22,.07)', accent: '#1F7A6D', mid: '#B86E00', hot: '#C42E1A', dot: '#B3A284',
      capBg: 'linear-gradient(180deg,#FFFDF8,#F2EADB)', capShadow: 'inset 0 1px 0 #fff, 0 3px 0 #D3C2A4' },
    server: { name: 'Phòng máy chủ', desc: 'Xám than, nhấn tím, gọn như bảng giám sát', own: '#0F1013', radius: 8, card: '#17181D', cardShadow: 'inset 0 0 0 1px #26272F',
      text: '#ECECF1', muted: '#9A9BA8', off: '#2A2B33', grid: 'rgba(255,255,255,.04)', accent: '#A78BFA', mid: '#FFB020', hot: '#FF5A5F', dot: '#4A4B57',
      capBg: '#202128', capShadow: 'inset 0 0 0 1px #2E2F38, 0 3px 0 rgba(0,0,0,.5)' },
    home: { name: 'Nhà thông minh', desc: 'Đen ấm, bo tròn lớn, nhấn vàng', own: 'radial-gradient(320px 230px at 88% 0%, rgba(245,194,107,.12), transparent 70%), #0A0A0A', radius: 18,
      card: '#161616', cardShadow: 'inset 0 1px 0 rgba(255,255,255,.05)', text: '#F5F5F4', muted: '#A3A3A0', off: '#2A2A2A', grid: 'rgba(255,255,255,.04)', accent: '#F5C26B', mid: '#FF8A3D', hot: '#FF4D3D', dot: '#4A4A48',
      capBg: '#1F1F1F', capShadow: 'inset 0 1px 0 rgba(255,255,255,.06), 0 3px 0 rgba(0,0,0,.5)' },
    pastel: { name: 'Pastel y tế', desc: 'Tím nhạt, thẻ trắng, mềm mắt', own: 'linear-gradient(160deg,#F2EFFD,#E6E1FA)', radius: 15, card: '#FFFFFF', cardShadow: '0 6px 16px rgba(80,60,160,.08)',
      text: '#1E1B3A', muted: '#5F5B84', off: '#E6E2F6', grid: 'rgba(30,27,58,.05)', accent: '#6B4EFF', mid: '#C26A00', hot: '#D93A40', dot: '#BDB6E3',
      capBg: '#FFFFFF', capShadow: '0 1px 0 #fff inset, 0 3px 0 #D9D2F3' },
    mini: { name: 'Tối giản trắng', desc: 'Trắng xám, viền mảnh, nhấn xanh', own: '#F3F4F6', radius: 6, card: '#FFFFFF', cardShadow: 'inset 0 0 0 1px #E5E7EB',
      text: '#111318', muted: '#5F6673', off: '#E5E7EB', grid: 'rgba(17,19,24,.05)', accent: '#2F6BFF', mid: '#B45309', hot: '#DC2626', dot: '#C4C8CF',
      capBg: '#FFFFFF', capShadow: 'inset 0 0 0 1px #E5E7EB, 0 2px 0 #E5E7EB' }
  };
  const FONTS = {
    A: { name: 'Be Vietnam Pro', num: 'JetBrains Mono', desc: 'Chữ Việt rõ, số kiểu máy' },
    F: { name: 'Lexend', num: 'Roboto Mono', desc: 'Rộng, thoáng, dễ đọc xa' },
    G: { name: 'Nunito', num: 'Nunito', desc: 'Tròn, mềm, thân thiện' },
    I: { name: 'Roboto', num: 'Roboto Mono', desc: 'Quen thuộc như Android' }
  };
  const BGS = {
    graphite: { name: 'Than chì', base: '#0E1014', a: 'rgba(255,244,230,.10)', b: 'rgba(94,224,255,.10)' },
    ember: { name: 'Than hồng', base: '#120C0B', a: 'rgba(255,140,60,.26)', b: 'rgba(200,60,90,.20)' },
    forest: { name: 'Rừng đêm', base: '#06110F', a: 'rgba(60,220,160,.20)', b: 'rgba(30,150,170,.22)' },
    ocean: { name: 'Biển sâu', base: '#060C18', a: 'rgba(40,110,255,.28)', b: 'rgba(0,200,220,.18)' },
    violet: { name: 'Tím–xanh', base: '#090D1A', a: 'rgba(124,92,255,.38)', b: 'rgba(28,168,222,.32)' }
  };
  const BARS = {
    smooth: { name: 'Thanh trơn', desc: 'Một thanh liền' },
    battery: { name: 'Khối pin', desc: '10 khối như vạch pin' },
    ring: { name: 'Vòng tròn', desc: 'RAM, ổ đĩa thành vòng' },
    arc: { name: 'Cung đồng hồ', desc: 'Cung 3/4 như kim đồng hồ' },
    ticks: { name: 'Vạch chia', desc: 'Nhiều vạch mảnh' }
  };
  // Màn hình điện thoại: app tự giữ sáng (chỉ lúc app đang mở và đã ghép đôi với máy tính).
  const SCREENS = {
    auto: { name: 'Theo cài đặt máy', desc: 'Tự tắt sau thời gian chờ của điện thoại', icon: 'M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9z' },
    on: { name: 'Luôn sáng', desc: 'Không tự tắt khi DeckApp đang mở', icon: 'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4' }
  };
  const DEF_LOOK = { theme: 'glass', font: 'A', bg: 'graphite', bar: 'smooth', screen: 'auto' };
  const LOOK_SETS = { theme: LOOKS, font: FONTS, bg: BGS, bar: BARS, screen: SCREENS };

  /// Giao diện đang chọn; giá trị lạ trong layout.json thì về mặc định.
  function look() {
    const a = (st.layout && st.layout.appearance) || {}, r = {};
    for (const k in DEF_LOOK) r[k] = Object.hasOwn(LOOK_SETS[k], a[k]) ? a[k] : DEF_LOOK[k];
    return r;
  }

  /// Nền màn hình. s là tỉ lệ so với điện thoại thật (xem trước 0.6, ảnh nhỏ 0.1).
  function lookBg(theme, bgKey, s) {
    const L = LOOKS[theme], B = BGS[bgKey], px = (v) => Math.round(v * s) + 'px';
    if (L.own) return L.own;
    if (theme === 'flat') return B.base;
    if (theme === 'hud') return `linear-gradient(rgba(94,224,255,.04) 1px, transparent 1px) 0 0/100% ${px(32)}, linear-gradient(90deg, rgba(94,224,255,.04) 1px, transparent 1px) 0 0/${px(32)} 100%, ${B.base}`;
    return `radial-gradient(${px(620)} ${px(420)} at 10% 6%, ${B.a}, transparent 70%), radial-gradient(${px(760)} ${px(520)} at 98% 104%, ${B.b}, transparent 70%), ${B.base}`;
  }

  // Chỉ font của khung điện thoại đổi theo Giao diện; vỏ Studio giữ màu và font riêng.
  function applyLook() {
    document.documentElement.dataset.font = look().font;
  }

  function setLook(k, v) {
    if (look()[k] === v) return;
    commit(() => { st.layout.appearance = Object.assign(look(), { [k]: v }); });
  }

  // ---------- thanh số liệu (RAM, ổ đĩa, CPU, GPU) ----------
  const PCT = { cpu: 31, gpu: 42, ram: 40, disks: 63 };
  const DISKS = [['C', 63], ['D', 81], ['E', 47]];
  const heat = (p, L) => (p >= 90 ? L.hot : p >= 75 ? L.mid : L.accent);
  const round = (bar) => bar === 'ring' || bar === 'arc';

  function line(p, bar, L) {
    const c = heat(p, L);
    if (bar === 'battery' || bar === 'ticks') {
      const n = bar === 'battery' ? 10 : 24, on = Math.round(p / 100 * n);
      return `<span class="bar ${bar}">${Array.from({ length: n }, (_, i) => `<i style="background:${i < on ? c : L.off}"></i>`).join('')}</span>`;
    }
    return `<span class="bar" style="background:${L.off}"><i style="width:${p}%;background:${c}"></i></span>`;
  }

  /// Vòng tròn hoặc cung 3/4 (r = 50 trong khung 120, chu vi 314.16).
  function gauge(p, size, bar, L, label) {
    const C = 314.16, sweep = bar === 'arc' ? 0.75 * C : C, rot = bar === 'arc' ? 'rotate(135 60 60)' : 'rotate(-90 60 60)';
    return `<span class="gauge" style="width:${size}px;height:${size}px"><svg viewBox="0 0 120 120" aria-hidden="true"><g transform="${rot}" fill="none" stroke-width="12" stroke-linecap="round">` +
      `<circle cx="60" cy="60" r="50" stroke="${L.off}" stroke-dasharray="${sweep.toFixed(1)} ${C}"/><circle cx="60" cy="60" r="50" stroke="${heat(p, L)}" stroke-dasharray="${(p / 100 * sweep).toFixed(1)} ${C}"/></g></svg>` +
      `<span class="gauge-t">${label ? `<small>${label}</small>` : ''}<b style="font-size:${Math.max(9, Math.round(size * 0.22))}px">${p}%</b></span></span>`;
  }

  /// Phần thanh trong ô widget. full = true: thanh đã đủ thông tin nên ẩn chữ số và dòng phụ.
  function meter(kind, pw, ph, L, bar) {
    if (!(kind in PCT) || ph < 44) return { html: '', full: false };
    if (kind === 'disks') {
      if (round(bar) && ph >= 90 && pw >= 150) {
        const s = Math.floor(Math.min(ph - 30, (pw - 36) / 3, 72));
        return { html: `<span class="gauges">${DISKS.map(([d, v]) => gauge(v, s, bar, L, d)).join('')}</span>`, full: true };
      }
      if (ph >= 80) return { html: `<span class="drows">${DISKS.map(([d, v]) => `<span class="drow"><b>${d}</b>${line(v, round(bar) ? 'smooth' : bar, L)}<b>${v}%</b></span>`).join('')}</span>`, full: true };
    }
    const rs = Math.floor(Math.min(ph - 62, pw - 20, 72)); // chừa chỗ cho tên và số
    if (kind === 'ram' && round(bar) && rs >= 40) return { html: `<span class="gauges">${gauge(PCT.ram, rs, bar, L, '')}</span>`, full: false, noSub: true };
    return { html: line(PCT[kind], round(bar) ? 'smooth' : bar, L), full: false };
  }

  // ---------- khóa Studio (lấy từ link agent in ra) ----------
  const m = /k=([0-9a-f]{32})/.exec(location.hash);
  if (m) {
    localStorage.setItem('deck-token', m[1]);
    history.replaceState(null, '', location.pathname);
  }
  const token = localStorage.getItem('deck-token') || '';

  // ---------- trạng thái ----------
  const st = {
    layout: null, pageIdx: 0, sel: null,
    tab: 'lib', q: '', pane: null, hist: [], saving: false, savedAt: '', saveError: '',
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
    if (!obj || !Array.isArray(obj.pages) || !obj.pages.length) throw new Error('layout.json không có trang nào');
    for (const p of obj.pages || []) for (const w of p.widgets || []) w._id = 'w' + (++seq);
    st.layout = obj;
    st.pageIdx = Math.min(st.pageIdx, obj.pages.length - 1);
    if (st.sel && !page().widgets.some((w) => w._id === st.sel)) st.sel = null;
  }

  // Ghi gọn: mỗi widget một dòng, dễ đọc khi mở layout.json bằng VS Code.
  function serialize() {
    const clean = JSON.stringify(st.layout, (k, v) => (k.startsWith('_') ? undefined : v), 2);
    return clean.replace(/\{\s+"kind"[^{}]+\}/g, (s) => s.replace(/("(?:[^"\\]|\\.)*")|\s+/g, (m, str) => str || ' '));
  }

  const page = () => st.layout.pages[st.pageIdx];
  const byId = (id) => page().widgets.find((w) => w._id === id);
  const selWidget = () => (st.sel ? byId(st.sel) || null : null);

  function fits(c, id) {
    const p = page();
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
      st.savedAt = hhmm(d) + ':' + pad(d.getSeconds());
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
    commit(() => Object.assign(byId(id), c));
  }

  function addKind(kind) {
    const c = cat(kind), p = page();
    // Phím mới cùng cỡ với phím đã có trên trang (trang lưới phím thì là 1 ô).
    const firstKey = c.type === 'key' && p.widgets.find((w) => cat(w.kind).type === 'key');
    for (const sz of [firstKey ? [firstKey.w, firstKey.h] : c.def, c.min]) {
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

  // Trang chỉ có phím được chỉnh theo "số phím mỗi hàng × số hàng"; trang có widget chỉnh theo ô lưới.
  function gridView(p) {
    const keys = p.widgets.length > 0 && p.widgets.every((w) => cat(w.kind).type === 'key');
    if (!keys) return { keys, c: p.cols, r: p.rows };
    const k = p.widgets[0];
    return { keys, c: Math.max(1, Math.floor(p.cols / k.w)), r: Math.max(1, Math.floor(p.rows / k.h)) };
  }

  function resizeGrid(f, d) {
    const p = page(), g = gridView(p);
    const c = g.c + (f === 'c' ? d : 0), r = g.r + (f === 'r' ? d : 0);
    if (c < 1 || r < 1) { toast('Ít nhất 1'); return; }
    const [mc, mr] = g.keys ? [12, 8] : [24, 16]; // nhiều hơn thì phím trên điện thoại quá nhỏ để bấm
    if (c > mc || r > mr) { toast(`Tối đa ${mc} × ${mr}`); return; }
    if (g.keys) {
      if (p.widgets.length > c * r) { toast(`Trang có ${p.widgets.length} phím, lưới ${c} × ${r} chỉ chứa ${c * r}. Xóa bớt phím trước.`); return; }
      commit(() => {
        p.cols = c; p.rows = r;
        [...p.widgets].sort((a, b) => a.y - b.y || a.x - b.x)
          .forEach((w, i) => Object.assign(w, { x: i % c, y: Math.floor(i / c), w: 1, h: 1 }));
      });
    } else {
      if (p.widgets.some((w) => w.x + w.w > c || w.y + w.h > r)) { toast('Có ô nằm ở mép đang bớt. Dời hoặc thu nhỏ ô đó trước.'); return; }
      commit(() => { p.cols = c; p.rows = r; });
    }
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
    const w = byId(id);
    if (!w) return;
    e.preventDefault();
    const scale = btn.getBoundingClientRect().width / btn.offsetWidth || 1;
    drag = { id, mode: btn.dataset.act === 'grip' ? 'size' : 'move', sx: e.clientX, sy: e.clientY, o: { x: w.x, y: w.y, w: w.w, h: w.h }, scale, ghost: null, min: cat(w.kind).min };
    st.sel = id;
    st.tab = 'props';
    st.focusId = id;
    renderGrid();
    renderRight();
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
    const T = LOOKS[look().theme];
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
      commit(() => Object.assign(byId(d.id), { x: g.x, y: g.y, w: g.w, h: g.h }));
    } else {
      renderGrid();
      if (!g.ok) toast('Bị chồng lên ô khác nên đã hủy. Thả vào chỗ trống nhé.');
    }
  }

  function onTileKey(e) {
    const btn = e.target.closest('[data-act="tile"]');
    if (!btn) return;
    const id = btn.closest('.tile').dataset.id;
    const w = byId(id);
    if (!w) return;
    st.focusId = id;
    if (e.key === 'Delete' || e.key === 'Backspace') { e.preventDefault(); remove(id); return; }
    const dir = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key];
    if (!dir) return;
    e.preventDefault();
    st.sel = id;
    st.tab = 'props';
    const c = e.shiftKey ? { x: w.x, y: w.y, w: w.w + dir[0], h: w.h + dir[1] } : { x: w.x + dir[0], y: w.y + dir[1], w: w.w, h: w.h };
    const min = cat(w.kind).min;
    if (c.w < min[0] || c.h < min[1]) { toast('Đây là cỡ nhỏ nhất'); renderInspector(); return; }
    place(id, c);
  }

  // ---------- vẽ ----------
  function sample(kind) {
    const d = new Date();
    return ({
      clock: [hhmm(d), viDate(d)],
      cpu: ['31%', 'Tải CPU'], gpu: ['58°C', 'Tải 42%'], temps: ['52° · 58°', 'CPU · GPU'],
      ram: ['12.8 GB', 'trên 32 GB'], disks: ['C: 63%', 'D: 81% · E: 47%'], net: ['51.2 Mbps', 'Lên 3.8 Mbps'],
      nowplaying: ['Bài đang phát', 'Nghệ sĩ · Spotify'], media: ['Bài đang phát', 'Nút điều khiển nhạc'],
      playlist: ['Danh sách bài', 'Cần Spotify'], lyrics: ['Lời bài hát', 'Theo thời gian'],
      'discord.voice': ['Kênh thoại', 'Mic · Tai nghe · Rời'], 'discord.servers': ['Server', 'Bấm kênh để vào'],
      'discord.notes': ['Thông báo', 'Theo từng server']
    })[kind] || ['', ''];
  }

  function renderGrid() {
    const p = page(), a = look(), T = LOOKS[a.theme], g = geom();
    const grid = $('grid');
    grid.style.backgroundImage = `linear-gradient(to right, ${T.grid} 1px, transparent 1px), linear-gradient(to bottom, ${T.grid} 1px, transparent 1px)`;
    grid.style.backgroundSize = `${g.cw}px ${g.ch}px`;
    if (!p.widgets.length) {
      grid.innerHTML = `<p class="grid-empty" style="color:${T.muted}">Trang trống. Chọn một mục ở cột "Thêm vào trang" bên phải.</p>`;
      return;
    }
    grid.innerHTML = p.widgets.map((w) => {
      const c = cat(w.kind), key = c.type === 'key', sel = w._id === st.sel;
      const pw = w.w * g.cw - 6, ph = w.h * g.ch - 6;
      const name = w.label || c.name;
      const aria = `${name}, cột ${w.x + 1} hàng ${w.y + 1}, cỡ ${w.w} nhân ${w.h}`;
      let inner;
      if (key) {
        const cap = Math.max(26, Math.min(ph - 18, pw - 8, 60));
        inner = `<span class="cap-wrap"><span class="cap" style="width:${cap}px;height:${cap}px;border-radius:${Math.min(14, T.radius + 4)}px;background:${T.capBg};box-shadow:${T.capShadow}">${svg(c.icon)}</span><span class="key-lbl" style="color:${T.muted}">${esc(name)}</span></span>`;
      } else {
        const s = sample(w.kind), m = meter(w.kind, pw, ph, T, a.bar);
        const vSize = Math.max(12, Math.min(26, Math.round(Math.min(ph * 0.34, pw * 0.15))));
        const showLabel = w.w >= 2 && w.h >= 2, showSub = !m.full && !m.noSub && (!m.html || ph >= 100) && (w.h >= 3 || (w.w >= 4 && w.h >= 2));
        inner = `<span class="lbl" style="color:${T.muted}">${svg(c.icon)}${showLabel || m.full ? esc(name) : ''}</span>` +
          (m.full ? '' : `<span class="val" style="font-size:${vSize}px">${esc(s[0])}</span>`) +
          (showSub ? `<span class="sub" style="color:${T.muted}">${esc(s[1])}</span>` : '') + m.html;
      }
      return `<div class="tile" data-id="${w._id}" style="left:${w.x * g.cw + 3}px;top:${w.y * g.ch + 3}px;width:${pw}px;height:${ph}px;border-radius:${T.radius}px;` +
        `background:${key ? 'transparent' : T.card};box-shadow:${key ? 'none' : T.cardShadow};outline:${sel ? '2px solid ' + T.accent : 'none'};outline-offset:1px">` +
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
    const a = look(), T = LOOKS[a.theme];
    const scr = $('screen');
    scr.style.background = lookBg(a.theme, a.bg, 0.6);
    scr.style.color = T.text;
    const d = new Date();
    $('mock-clock').textContent = hhmm(d);
    $('mock-date').textContent = viDate(d);
    $('mock-date').style.color = T.muted;
    $('mock-pc').textContent = st.status ? st.status.machine : '';
    $('mock-dots').innerHTML = st.layout.pages.map((_, i) =>
      `<i style="width:${i === st.pageIdx ? 15 : 5}px;background:${i === st.pageIdx ? T.accent : T.dot}"></i>`).join('');
    $('look-name').textContent = T.name + ' · ' + FONTS[a.font].name + (T.own ? '' : ' · ' + BGS[a.bg].name) + ' · ' + BARS[a.bar].name;
    const p = page();
    $('grid-note').textContent = `Trang ${st.pageIdx + 1} / ${st.layout.pages.length} · lưới ${p.cols} × ${p.rows}`;
  }

  /// Khung điện thoại vẽ ở cỡ gốc 724px; phóng theo chỗ trống (bàn làm việc: tối đa 1.8 lần, trang Giao diện: tối đa 1.2 lần).
  function fitFrame() {
    const frame = $('frame'), bezel = frame.firstElementChild, box = frame.parentNode;
    if (!box || !box.clientWidth) return;
    const w = bezel.offsetWidth, h = bezel.offsetHeight, inLook = box.id === 'look-preview';
    const availH = inLook ? 420 : $('stage').clientHeight - 48 - $('stage').querySelector('.under').offsetHeight - 14;
    const z = Math.max(0.35, Math.min(box.clientWidth / w, availH / h, inLook ? 1.2 : 1.8));
    frame.style.setProperty('--zoom', z.toFixed(3));
    frame.style.width = Math.floor(w * z) + 'px';
    frame.style.height = Math.floor(h * z) + 'px';
  }

  // Trạng thái được hỏi lại mỗi 2 giây: chỉ thay HTML khi nội dung đổi, kẻo nút đang bấm/đang chọn bị thay mới.
  // Chỉ thay khi HTML đổi. Vẽ lại theo chu kỳ (trạng thái mỗi 2 giây) thì giữ chữ đang gõ dở và con trỏ trong các ô có id.
  function setHtml(el, html) {
    if (el.dataset.html === html) return;
    const typed = [...el.querySelectorAll('input[id]')].map((i) => [i.id, i.value]);
    const a = document.activeElement, f = el.contains(a) && a.id ? [a.id, a.selectionStart, a.selectionEnd] : null;
    el.innerHTML = html;
    el.dataset.html = html;
    for (const [id, v] of typed) { const i = $(id); if (i) i.value = v; }
    const again = f && $(f[0]);
    if (again) { again.focus(); try { again.setSelectionRange(f[1], f[2]); } catch (_) { /* ô không có con trỏ chữ */ } }
  }

  function renderSide() {
    const phones = st.status ? st.status.phones : [];
    let dev =
      `<div class="device">${svg('M3 7h18v10H3zM18.5 12h.01')}<span><b>Điện thoại Android</b>` +
      `<small>${phones.length ? 'Đã kết nối ' + esc(phones.map(phoneLabel).join(', ')) : 'Chưa kết nối'}</small></span></div>`;
    if (st.status && st.status.cpuTemp && !st.status.cpuTemp.ok) {
      dev += `<button type="button" class="side-btn" data-goto="connect" style="color:var(--warn);font-weight:500;justify-content:flex-start">${svg('M14 14.8V5a2 2 0 0 0-4 0v9.8a4 4 0 1 0 4 0z')}Nhiệt độ CPU chưa bật · xem cách bật</button>`;
    }
    setHtml($('devices'), dev);
    $('page-count').textContent = st.layout.pages.length + ' trang';
    setHtml($('pages'), st.layout.pages.map((p, i) => {
      const name = esc(p.name || 'Trang ' + (i + 1));
      return `<div class="page-row"><button type="button" class="side-btn" data-page="${i}" aria-pressed="${!st.pane && i === st.pageIdx}"><span>${name}</span><span class="meta">${p.hidden ? 'trang con · ' : ''}${p.widgets.length} ô</span></button>` +
        `<button type="button" class="page-grip" data-grip="${i}" aria-label="Đổi thứ tự trang ${name}: kéo, hoặc phím mũi tên lên/xuống" title="Kéo để đổi thứ tự">${svg('M9 6h.01M15 6h.01M9 12h.01M15 12h.01M9 18h.01M15 18h.01')}</button></div>`;
    }).join(''));
    $('nav-connect').setAttribute('aria-pressed', String(st.pane === 'connect'));
    $('nav-look').setAttribute('aria-pressed', String(st.pane === 'look'));
  }

  function renderLook() {
    const a = look(), own = !!LOOKS[a.theme].own;
    const opt = (k, v, vis, title, desc, dis) =>
      `<button type="button" class="opt" data-look-k="${k}" data-look-v="${v}" aria-pressed="${a[k] === v}"${dis ? ' disabled' : ''}>${vis}<span><b>${title}</b><small>${desc}</small></span></button>`;
    const sec = (h, note, items) => `<section class="look-sec panel"><h2>${h}${note ? `<small>${note}</small>` : ''}</h2><div class="opt-grid">${items}</div></section>`;
    const thumb = (k) => {
      const L = LOOKS[k], cell = `<i style="background:${L.card};box-shadow:${L.cardShadow};border-radius:${Math.max(2, Math.round(L.radius / 3))}px"></i>`;
      return `<span class="thumb" aria-hidden="true" style="background:${lookBg(k, a.bg, 0.12)}">${cell.repeat(4)}</span>`;
    };
    const L = LOOKS[a.theme];
    const swatch = (k) => `<span class="swatch" aria-hidden="true" style="background:${lookBg('glass', k, 0.1)}"></span>`;
    const demo = (k) => `<span class="bar-demo" aria-hidden="true">${round(k) ? gauge(63, 40, k, L, '') : `<span style="width:80px">${line(63, k, L)}</span>`}</span>`;
    setHtml($('look-body'),
      sec('Theme', '8 kiểu, mỗi kiểu có màu chữ và màu nhấn riêng', Object.keys(LOOKS).map((k) => opt('theme', k, thumb(k), LOOKS[k].name, LOOKS[k].desc)).join('')) +
      sec('Font', 'đều có đủ dấu tiếng Việt', Object.keys(FONTS).map((k) => {
        const f = FONTS[k];
        return opt('font', k, `<span class="font-sample" aria-hidden="true" style="font-family:'${f.name}'"><span>Aa Ơư</span><em style="font-family:'${f.num}'">12.8</em></span>`, f.name, f.desc + (f.num !== f.name ? ' · số: ' + f.num : ''));
      }).join('')) +
      sec('Nền', own ? 'theme ' + L.name + ' có nền riêng, mục này dùng cho Liquid glass, Đồng hồ đo đặc và HUD mảnh' : 'dùng cho Liquid glass, Đồng hồ đo đặc và HUD mảnh',
        Object.keys(BGS).map((k) => opt('bg', k, swatch(k), BGS[k].name, '', own)).join('')) +
      sec('Thanh', 'cho RAM và ổ đĩa; CPU, GPU dùng thanh trơn khi chọn vòng hoặc cung', Object.keys(BARS).map((k) => opt('bar', k, demo(k), BARS[k].name, BARS[k].desc)).join('')) +
      sec('Màn hình điện thoại', 'luôn sáng thì nên cắm sạc', Object.keys(SCREENS).map((k) => opt('screen', k, svg(SCREENS[k].icon), SCREENS[k].name, SCREENS[k].desc)).join('')));
  }

  function renderSync() {
    const el = $('sync');
    el.className = st.saveError ? 'error' : st.saving ? 'saving' : '';
    el.textContent = st.saveError || (st.saving ? 'Đang lưu…' : st.savedAt ? 'Đã lưu ' + st.savedAt + ' · đã gửi sang điện thoại' : 'Đã lưu');
    $('undo').disabled = !st.hist.length;
  }

  function renderTop() {
    const t = $('page-title');
    if (document.activeElement !== t) t.value = page().name || '';
    renderSync();
  }

  // ---------- ô chỉnh riêng cho từng loại phím ----------
  let apps = null; // app trong menu Start, lấy từ agent một lần
  const PICK_FILE = '::pick-file::'; // giá trị của mục "Chọn file khác…", không thể là đường dẫn thật
  const fileName = (p) => p.split(/[\\/]/).pop().replace(/\.(exe|lnk|bat|cmd|url)$/i, '');
  /// Nhờ agent mở hộp chọn file; trả đường dẫn hoặc null nếu bấm Hủy.
  async function pickAppFile() {
    try { return (await (await api('POST', '/pick-app')).json()).path || null; } catch (err) { toast(err.message); return null; }
  }
  async function loadApps() {
    if (apps) return;
    try { apps = await (await api('GET', '/apps')).json(); } catch (_) { apps = []; }
    renderInspector();
  }
  const STEP_KINDS = ['key.app', 'key.web', 'key.folder', 'key.hotkey', 'key.text', 'key.speaker', 'key.mic', 'key.deafen', 'key.media', 'key.shot',
    'obs.rec', 'obs.pause', 'obs.live', 'obs.scene', 'obs.audio', 'obs.source', 'obs.shot', 'obs.replay', 'obs.vcam'];
  const obsInfo = () => (st.status && st.status.obs) || { status: 'off', scenes: [], audio: [], sources: [] };
  /// Ô chọn; giá trị đã lưu mà danh sách không còn (app gỡ, cảnh OBS đổi tên...) thì vẫn giữ để không mất.
  function selectHtml(id, attrs, opts, value, empty, missing) {
    return `<select id="${id}" ${attrs}><option value="">${empty}</option>` +
      opts.map(([v, label]) => `<option value="${esc(v)}"${v === value ? ' selected' : ''}>${esc(label)}</option>`).join('') +
      (value && !opts.some(([v]) => v === value) ? `<option value="${esc(value)}" selected>${esc(value)}${missing}</option>` : '') + '</select>';
  }
  const named = (list) => list.map((n) => [n, n]);
  const obsSelect = (id, attrs, list, value, empty) => selectHtml(id, attrs, named(list), value, empty, ' (không thấy trong OBS)');
  const stepper = (label, attr, f, v) =>
    `<div class="stepper"><span>${label}</span><button type="button" ${attr}="${f}" data-d="-1" aria-label="Giảm ${label}">−</button>` +
    `<output>${v}</output><button type="button" ${attr}="${f}" data-d="1" aria-label="Tăng ${label}">+</button></div>`;
  const field = (id, label, input, hint) =>
    `<div class="field"><label for="${id}">${label}</label>${input}${hint ? `<small class="muted">${hint}</small>` : ''}</div>`;

  /// Ô nhập "target" theo loại việc (dùng cho phím và cho từng bước macro).
  function targetInput(kind, value, id, attrs) {
    const v = esc(value || '');
    switch (kind) {
      case 'key.app': {
        if (!apps) { loadApps(); return '<p class="muted small">Đang lấy danh sách app…</p>'; }
        // Mục đầu: mở hộp chọn file của Windows cho app không có trong menu Start.
        // App đã chọn bằng file: hiện tên file thay vì cả đường dẫn.
        const list = [[PICK_FILE, 'Chọn file khác… (.exe, lối tắt)'], ...apps.map((a) => [a.path, a.name])];
        if (value && !apps.some((a) => a.path === value)) list.splice(1, 0, [value, fileName(value)]);
        return selectHtml(id, attrs, list, value, 'Chọn app…', '');
      }
      case 'key.web': return `<input id="${id}" ${attrs} value="${v}" placeholder="https://youtube.com" spellcheck="false">`;
      case 'key.folder': return `<input id="${id}" ${attrs} value="${v}" placeholder="D:\\Downloads" spellcheck="false">`;
      case 'key.hotkey': return `<input id="${id}" ${attrs} data-hotkey value="${v}" placeholder="Bấm vào đây rồi nhấn tổ hợp phím" readonly>`;
      case 'key.text': return `<textarea id="${id}" ${attrs} rows="3" placeholder="Đoạn chữ sẽ được gõ vào ô đang chọn">${v}</textarea>`;
      case 'key.keyfolder':
        return selectHtml(id, attrs, named(st.layout.pages.filter((p) => p.hidden).map((p) => p.name)), value, 'Chọn trang con…', ' (không còn là trang con)');
      case 'obs.scene': return obsSelect(id, attrs, obsInfo().scenes, value, 'Chọn cảnh…');
      case 'obs.audio': return obsSelect(id, attrs, obsInfo().audio, value, 'Chọn nguồn âm thanh…');
      case 'obs.source': return obsSelect(id, attrs, obsInfo().sources, value, 'Chọn nguồn…');
      default: return '';
    }
  }

  function keyFields(w) {
    const k = w.kind;
    const hints = {
      'key.app': 'Mở app; nếu app đã mở thì thường chỉ đưa cửa sổ lên trước. Nắp phím dùng icon thật của app. Không thấy app trong danh sách thì chọn "Chọn file khác…" ở đầu danh sách.',
      'key.web': 'Mở trong trình duyệt mặc định. Chỉ nhận địa chỉ bắt đầu bằng http:// hoặc https://.',
      'key.folder': 'Dán đường dẫn thư mục (chép từ thanh địa chỉ của File Explorer).',
      'key.hotkey': 'Bấm vào ô rồi nhấn tổ hợp phím (ví dụ Ctrl + Shift + M). Backspace để xóa. Phím được gửi vào cửa sổ đang mở trên máy tính.',
      'key.text': 'Gõ vào chỗ con trỏ đang đứng trên máy tính. Tiếng Việt có dấu, xuống dòng đều được.',
      'key.keyfolder': 'Mở một trang con (trang có đánh dấu "Trang con" ở mục Trang này). Trên điện thoại có nút quay lại.',
      'key.output': 'Bấm trên điện thoại để chọn loa / tai nghe. Nắp phím hiện tên thiết bị đang phát.',
      'key.shot': 'Mở công cụ cắt màn hình của Windows (như Win + Shift + S).',
      'obs.rec': 'Bấm để bắt đầu / dừng ghi hình. Đang ghi thì phím đỏ và hiện thời gian.',
      'obs.pause': 'Tạm dừng / ghi tiếp (chỉ khi đang ghi hình).',
      'obs.live': 'Bấm để bắt đầu / dừng phát trực tiếp (cần đã cài kênh phát trong OBS).',
      'obs.scene': 'Chuyển sang cảnh này. Cảnh đang phát thì phím sáng.',
      'obs.audio': 'Tắt / bật tiếng nguồn này trong OBS (mic, âm thanh máy...).',
      'obs.source': 'Ẩn / hiện nguồn này trong cảnh đang phát (webcam, chữ, ảnh...).',
      'obs.shot': 'Chụp khung hình OBS đang phát, lưu vào thư mục ghi hình của OBS.',
      'obs.replay': 'Lần bấm đầu bật Replay Buffer; sau đó mỗi lần bấm lưu đoạn vừa diễn ra. Cần bật Replay Buffer trong Cài đặt › Đầu ra của OBS.',
      'obs.vcam': 'Bật / tắt camera ảo của OBS (dùng làm webcam cho Zoom, Meet, Discord...).'
    };
    let html = '';
    const input = targetInput(k, w.target, 'key-target', 'data-target');
    if (input) html += field('key-target', { 'key.app': 'App', 'key.web': 'Trang web', 'key.folder': 'Thư mục', 'key.hotkey': 'Tổ hợp phím', 'key.text': 'Đoạn chữ', 'key.keyfolder': 'Trang con', 'obs.scene': 'Cảnh', 'obs.audio': 'Nguồn âm thanh', 'obs.source': 'Nguồn' }[k], input, hints[k]);
    else if (hints[k]) html += `<p class="muted small">${hints[k]}</p>`;
    if (k.startsWith('obs.') && obsInfo().status !== 'ready') html += '<p class="note-warn">Chưa nối được OBS nên chưa có danh sách cảnh / nguồn. Xem cách nối ở mục Kết nối thiết bị › OBS.</p>';
    if (k === 'key.keyfolder' && !st.layout.pages.some((p) => p.hidden)) html += '<p class="note-warn">Chưa có trang con nào. Tạo trang mới, bỏ chọn ô, rồi tích "Trang con" ở mục Trang này.</p>';
    if (k === 'key.macro') {
      const steps = w.steps || [];
      html += '<h3>Các bước (chạy lần lượt)</h3>';
      steps.forEach((s, i) => {
        html += `<div class="macro-step"><span class="muted small">${i + 1}.</span><select data-step-kind="${i}" aria-label="Bước ${i + 1}: loại việc">` +
          STEP_KINDS.map((sk) => `<option value="${sk}"${sk === s.kind ? ' selected' : ''}>${esc(CATALOG[sk].name)}</option>`).join('') + '</select>' +
          targetInput(s.kind, s.target, 'step-' + i, `data-step-target="${i}" aria-label="Bước ${i + 1}: nội dung"`) +
          `<button type="button" class="btn" data-step-del="${i}" aria-label="Xóa bước ${i + 1}">×</button></div>`;
      });
      html += '<button type="button" class="btn" data-act="add-step">+ Thêm bước</button>';
    }
    return html;
  }

  // Tên phím theo e.code (không đổi theo Shift hay bộ gõ), khớp bảng phím của agent.
  function comboFromEvent(e) {
    const c = e.code;
    let k = c.startsWith('Key') ? c.slice(3) : c.startsWith('Digit') ? c.slice(5) : /^F\d+$/.test(c) ? c : ({
      Enter: 'Enter', Tab: 'Tab', Escape: 'Esc', Space: 'Space', Delete: 'Delete', Insert: 'Insert', Home: 'Home', End: 'End',
      PageUp: 'PgUp', PageDown: 'PgDn', ArrowUp: 'Up', ArrowDown: 'Down', ArrowLeft: 'Left', ArrowRight: 'Right', PrintScreen: 'PrintScreen',
      Minus: '-', Equal: '=', Comma: ',', Period: '.', Slash: '/', Semicolon: ';', Backquote: '`', BracketLeft: '[', BracketRight: ']', Backslash: '\\', Quote: "'"
    })[c];
    if (!k) return null; // chỉ mới nhấn Ctrl/Shift/Alt: chờ phím chính
    const mods = [e.ctrlKey && 'Ctrl', e.shiftKey && 'Shift', e.altKey && 'Alt', e.metaKey && 'Win'].filter(Boolean);
    return [...mods, k].join('+');
  }

  function renderInspector() {
    const w = selWidget(), p = page();
    let html = '';
    if (w) {
      const c = cat(w.kind), key = c.type === 'key';
      html += `<div class="head">${svg(c.icon)}<span><b>${esc(w.label || c.name)}</b><small class="muted">${key ? 'Phím' : 'Widget'}</small></span></div>`;
      if (!c.ready) html += '<p class="note-warn">Điện thoại bản hiện tại chưa vẽ được mục này, sẽ hiện thẻ "chưa được hỗ trợ". Layout vẫn lưu bình thường.</p>';
      if (key) {
        html += `<div class="field"><label for="key-label">Nhãn trên phím</label><input id="key-label" maxlength="18" value="${esc(w.label || '')}" placeholder="${esc(c.name)}"></div>`;
        html += '<div class="field"><label for="key-action">Hành động</label><select id="key-action">' +
          Object.keys(CATALOG).filter((k) => CATALOG[k].type === 'key').map((k) =>
            `<option value="${k}"${k === w.kind ? ' selected' : ''}>${esc(CATALOG[k].name)}</option>`).join('') + '</select></div>';
        html += keyFields(w);
      }
      html += '<h3>Vị trí và kích thước</h3>';
      for (const [label, f] of [['Cột', 'x'], ['Hàng', 'y'], ['Rộng', 'w'], ['Cao', 'h']]) {
        const v = f === 'x' || f === 'y' ? w[f] + 1 : w[f];
        html += stepper(label, 'data-step', f, v);
      }
      if (!key) {
        const sizes = [['S', c.min], ['M', c.def], ['L', [c.def[0] + 2, c.def[1] + 1]], ['XL', [c.def[0] + 4, c.def[1] + 2]]]
          .map(([n, s]) => [n, Math.min(s[0], p.cols), Math.min(s[1], p.rows)]);
        html += '<div class="presets">' + sizes.map(([n, sw, sh]) =>
          `<button type="button" data-size="${sw}x${sh}" aria-pressed="${w.w === sw && w.h === sh}" aria-label="Cỡ ${n}, ${sw} nhân ${sh}">${n}<small>${sw}×${sh}</small></button>`).join('') + '</div>';
      }
      html += '<div class="keys-help"><kbd>←</kbd> <kbd>→</kbd> <kbd>↑</kbd> <kbd>↓</kbd> di chuyển · <kbd>Shift</kbd> + mũi tên đổi cỡ<br>' +
        '<kbd>Delete</kbd> xóa · <kbd>Esc</kbd> bỏ chọn · kéo góc dưới phải của ô để đổi cỡ</div>';
      html += '<button type="button" class="btn danger" data-act="remove">Xóa khỏi trang</button>';
    } else {
      const used = p.widgets.reduce((a, x) => a + x.w * x.h, 0), total = p.cols * p.rows;
      html += `<h3>Trang này</h3><p style="font-size:13px">${p.widgets.length} ô · dùng ${used}/${total} ô lưới (${Math.round(used / total * 100)}%)</p>`;
      html += '<p class="muted small">Bấm vào một ô trên điện thoại để chỉnh.</p>';
      const g = gridView(p);
      html += `<h3>${g.keys ? 'Lưới phím' : 'Lưới trang'}</h3>`;
      for (const [label, f, v] of [[g.keys ? 'Phím mỗi hàng' : 'Số cột', 'c', g.c], [g.keys ? 'Số hàng phím' : 'Số hàng', 'r', g.r]]) {
        html += stepper(label, 'data-grid', f, v);
      }
      html += `<p class="muted small">${g.keys
        ? `Trang chỉ có phím: đổi số này thì các phím tự xếp lại theo thứ tự, mỗi phím một ô. Chứa được ${g.c * g.r} phím.`
        : 'Trang có widget: đây là số ô lưới; widget và phím chiếm nhiều ô. Muốn bớt cột / hàng thì dời các ô ở mép trước.'}</p>`;
      html += `<label class="check"><input type="checkbox" id="page-hidden"${p.hidden ? ' checked' : ''}> Trang con (ẩn khỏi vuốt, chỉ mở bằng phím Thư mục phím)</label>`;
    }
    // Vẽ lại sau +/−, chọn trong danh sách...: đưa con trỏ bàn phím về đúng nút / ô cũ.
    // Không áp cho ô gõ chữ: chúng chỉ đổi khi rời ô (Tab, bấm chỗ khác), kéo con trỏ về là kẹt.
    const ins = $('inspector'), a = document.activeElement;
    const keep = ins.contains(a) && (a.tagName === 'BUTTON' || a.tagName === 'SELECT' || a.type === 'checkbox' || a.hasAttribute('data-hotkey'));
    const sel = keep && (a.id ? '#' + a.id : a.tagName + [...a.attributes].filter((x) => x.name.startsWith('data-')).map((x) => `[${x.name}="${CSS.escape(x.value)}"]`).join(''));
    ins.innerHTML = html;
    const again = sel && ins.querySelector(sel);
    if (again) again.focus();
  }

  // Thư viện chia theo việc người dùng muốn làm, phím và widget lẫn với nhau.
  const LIB_GROUPS = [
    ['Chỉ số máy', ['clock', 'cpu', 'gpu', 'ram', 'disks', 'net', 'temps']],
    ['Âm thanh', ['key.mic', 'key.deafen', 'key.output', 'key.speaker']],
    ['Nhạc', ['key.media', 'media', 'nowplaying', 'playlist', 'lyrics']],
    ['Mở nhanh', ['key.app', 'key.web', 'key.folder', 'key.keyfolder']],
    ['Gõ phím', ['key.hotkey', 'key.text', 'key.macro', 'key.shot']],
    ['OBS', ['obs.rec', 'obs.pause', 'obs.live', 'obs.scene', 'obs.audio', 'obs.source', 'obs.shot', 'obs.replay', 'obs.vcam']],
    ['Discord', ['discord.voice', 'discord.servers', 'discord.notes']]
  ];
  // Trong nhóm OBS / Discord bỏ chữ "OBS: " ở đầu tên cho gọn.
  console.assert(Object.keys(CATALOG).every((k) => LIB_GROUPS.some(([, ks]) => ks.includes(k))), 'Có mục trong CATALOG chưa nằm trong nhóm thư viện nào');
  const libName = (c) => { const n = c.name.replace(/^(OBS|Discord): /, ''); return n[0].toUpperCase() + n.slice(1); };

  function renderLib() {
    const q = st.q.trim().toLowerCase();
    const html = LIB_GROUPS.map(([g, kinds]) => {
      const hit = kinds.filter((k) => CATALOG[k] && (!q || g.toLowerCase().includes(q) || CATALOG[k].name.toLowerCase().includes(q)));
      return hit.length ? `<div class="lib-group">${g}</div>` + hit.map((k) => {
        const c = CATALOG[k];
        return `<button type="button" class="lib-item" data-add="${k}" aria-label="Thêm ${esc(c.name)}">${svg(c.icon)}<span>${esc(libName(c))}</span>${c.ready ? '' : '<small>sắp có</small>'}</button>`;
      }).join('') : '';
    }).join('');
    $('lib-grid').innerHTML = html || `<p class="muted small" style="margin:12px 8px">Không có mục nào khớp "${esc(st.q)}".</p>`;
  }

  /// Cột phải: thẻ "Thêm vào trang" (thư viện) hoặc "Thuộc tính" (ô đang chọn, không chọn thì là cài đặt của trang).
  function renderRight() {
    const props = st.tab === 'props';
    $('tab-lib').setAttribute('aria-selected', String(!props));
    $('tab-props').setAttribute('aria-selected', String(props));
    $('pane-lib').hidden = props;
    $('inspector').hidden = !props;
    renderInspector();
  }

  const USB_STATE = {
    device: 'Đã mở đường cáp',
    unauthorized: 'Đang chờ bấm "Cho phép" trên điện thoại',
    offline: 'Mất liên lạc. Rút cáp ra cắm lại'
  };

  // Các dòng chữ trên trang Kết nối thiết bị.
  const note = (t) => `<p class="muted small">${t}</p>`;
  const stateLine = (t, tone) => `<p class="state${tone ? ' ' + tone : ''}">${t}</p>`;
  const errLine = (e) => (e ? `<p class="small tone-danger">${esc(e)}</p>` : '');
  const copyRow = (text, label) =>
    `<div class="hrow"><code class="input grow">${esc(text)}</code><button type="button" class="btn" data-copy="${esc(text)}">${label}</button></div>`;

  function usbHtml(u) {
    if (!u || !u.adb) return note('Không tìm thấy adb.exe trên máy, nên chưa dùng được cáp. Cài Android SDK Platform Tools (Android Studio có sẵn), rồi chạy lại DeckAgent.');
    const list = u.devices.length
      ? '<ul class="ip-list">' + u.devices.map((d) =>
          `<li><b>${esc(d.serial)}</b> <span class="${d.forwarded ? 'tone-ok' : 'tone-warn'}">${esc(d.forwarded ? USB_STATE.device : USB_STATE[d.state] || d.state)}</span></li>`).join('') + '</ul>'
      : note('Chưa thấy điện thoại nào. Cắm cáp và bật Gỡ lỗi USB trên điện thoại.');
    return list + note('Mở app DeckApp trên điện thoại: app báo đã tìm thấy máy này qua cáp, bấm Kết nối rồi bấm Cho phép trên máy tính (chỉ lần đầu).');
  }

  /// Hướng dẫn bật nhiệt độ CPU theo đúng bước còn thiếu trên máy này.
  function cpuTempHtml(c) {
    if (!c) return '';
    if (c.ok) return stateLine('Đang đọc được nhiệt độ CPU.', 'tone-ok');
    if (!c.pawnio) {
      return note('Windows không cho chương trình bình thường đọc cảm biến nhiệt bên trong CPU. Cần cài driver <b>PawnIO</b> (driver chính thức mà thư viện đọc cảm biến dùng, chạy ở tầng nhân Windows). Chỉ cài một lần.') +
        note('1. Mở PowerShell bằng quyền Admin (bấm phải nút Start › Terminal (Admin)), dán lệnh này rồi Enter:') +
        copyRow('winget install namazso.PawnIO', 'Chép lệnh') +
        note('2. Thoát DeckAgent (bấm phải icon DeckAgent ở góc phải thanh Taskbar › Thoát), rồi bấm phải DeckAgent trong menu Start › Run as administrator.') +
        note('Không cài cũng được: mọi thứ khác vẫn chạy, chỉ ô nhiệt độ CPU hiện "--".');
    }
    if (!c.admin) return note('Đã có driver PawnIO. Còn thiếu một bước: thoát DeckAgent (bấm phải icon DeckAgent ở góc phải thanh Taskbar › Thoát), rồi bấm phải DeckAgent trong menu Start › Run as administrator.');
    return note('Đã có PawnIO và quyền Admin mà vẫn chưa đọc được: có thể thư viện chưa hỗ trợ cảm biến của CPU này.');
  }

  // Liên kết Spotify: hướng dẫn tạo app riêng, nhập Client ID, mở trang đăng nhập Spotify.
  function spotifyHtml(sp) {
    if (!sp) return '';
    const err = errLine(sp.error);
    if (sp.linked) {
      return stateLine('Đã liên kết. Điện thoại hiện danh sách bài sắp phát và âm lượng Spotify.', 'tone-ok') + err +
        '<div><button type="button" class="btn danger" data-sp="unlink">Hủy liên kết</button></div>';
    }
    return note('Để xem danh sách bài sắp phát và chỉnh âm lượng Spotify. Cần tài khoản <b>Spotify Premium</b>. Làm một lần:') +
      note('1. Mở <a href="https://developer.spotify.com/dashboard" target="_blank" rel="noopener">developer.spotify.com/dashboard</a>, đăng nhập bằng tài khoản Spotify của bạn, bấm <b>Create app</b>.') +
      note('2. Tên và mô tả điền gì cũng được. Ô <b>Redirect URI</b> dán đúng địa chỉ này rồi bấm Add; phần API chọn <b>Web API</b>; bấm Save.') +
      copyRow(sp.redirectUri, 'Chép') +
      note('3. Mở app vừa tạo › Settings, chép <b>Client ID</b> dán vào ô dưới, bấm Liên kết. Một tab Spotify mở ra, bấm Đồng ý.') +
      '<div class="hrow"><label for="sp-client" class="sr-only">Client ID</label>' +
      `<input id="sp-client" class="input grow" placeholder="Client ID (32 ký tự)" value="${esc(sp.clientId || '')}" autocomplete="off" spellcheck="false">` +
      '<button type="button" class="btn primary" data-sp="link">Liên kết Spotify</button></div>' + err;
  }

  // Discord: hướng dẫn tạo app riêng, nhập Client ID + Client Secret; agent tự nói chuyện với app Discord trên máy.
  function discordHtml(d) {
    if (!d) return '';
    const err = errLine(d.error);
    const state = {
      ready: ['tone-ok', 'Đã kết nối với Discord. Điện thoại điều khiển được mic, kênh thoại và xem thông báo.'],
      authorizing: ['', 'Mở app Discord trên máy tính: đang có hộp hỏi cho phép DeckApp. Bấm <b>Authorize</b>.'],
      connecting: ['', 'Đang kết nối với Discord…'],
      no_discord: ['', 'Discord chưa mở trên máy tính. Mở Discord là DeckApp tự kết nối.'],
      error: ['tone-danger', 'Chưa kết nối được.']
    }[d.status];
    if (d.status !== 'need_setup' && state) {
      return stateLine(state[1], state[0]) + err +
        '<div class="hrow"><button type="button" class="btn" data-dc="reconnect">Kết nối lại</button>' +
        '<button type="button" class="btn danger" data-dc="unlink">Gỡ liên kết</button></div>';
    }
    return note('Để bật/tắt mic, vào kênh thoại nhanh và xem thông báo theo từng server. DeckApp nói chuyện với app Discord đang mở trên máy này (không dùng mật khẩu hay token tài khoản). Làm một lần:') +
      note('1. Mở <a href="https://discord.com/developers/applications" target="_blank" rel="noopener">discord.com/developers/applications</a>, đăng nhập đúng tài khoản Discord bạn dùng trên máy, bấm <b>New Application</b>, đặt tên (ví dụ DeckApp).') +
      note('2. Mục <b>OAuth2</b> › Redirects › Add Redirect, dán địa chỉ này rồi bấm Save Changes:') +
      copyRow(d.redirectUri, 'Chép') +
      note('3. Cũng ở mục OAuth2: chép <b>Client ID</b>; bấm <b>Reset Secret</b> rồi chép <b>Client Secret</b>. Dán cả hai vào dưới, bấm Kết nối. Discord sẽ hỏi cho phép, bấm Authorize.') +
      `<label for="dc-id" class="sr-only">Client ID</label><input id="dc-id" class="input" placeholder="Client ID (dãy số)" value="${esc(d.clientId || '')}" autocomplete="off" spellcheck="false">` +
      '<div class="hrow"><label for="dc-secret" class="sr-only">Client Secret</label>' +
      '<input id="dc-secret" class="input grow" type="password" placeholder="Client Secret" autocomplete="off" spellcheck="false">' +
      '<button type="button" class="btn primary" data-dc="setup">Kết nối Discord</button></div>' +
      note('Client Secret chỉ lưu trong máy này (config.json), chỉ gửi cho Discord. Đừng chia sẻ file đó.') + err;
  }

  // OBS: agent tự đọc mật khẩu từ cấu hình OBS trên máy này; người dùng chỉ cần bật máy chủ WebSocket.
  function obsHtml(o) {
    if (!o) return '';
    if (o.status === 'ready') {
      return stateLine(`Đã nối với OBS: ${o.scenes.length} cảnh, ${o.audio.length} nguồn âm thanh.`, 'tone-ok') +
        note('Thêm cảnh hay nguồn mới trong OBS thì danh sách ở đây tự cập nhật.');
    }
    if (o.status === 'off') return note('OBS chưa mở. Mở OBS Studio là DeckApp tự nối (OBS 28 trở lên).');
    if (o.status === 'auth') return errLine('OBS từ chối mật khẩu.') +
      note('DeckApp đọc mật khẩu từ cài đặt của OBS trên máy này. Trong OBS: <b>Công cụ › Cài đặt máy chủ WebSocket</b>, bấm Áp dụng một lần nữa rồi chờ vài giây.');
    return note('OBS đang mở nhưng chưa bật máy chủ WebSocket. Làm một lần:') +
      note('1. Trong OBS chọn menu <b>Công cụ › Cài đặt máy chủ WebSocket</b> (Tools › WebSocket Server Settings).') +
      note('2. Tích <b>Bật máy chủ WebSocket</b> (Enable WebSocket server), bấm <b>OK</b>. Giữ nguyên cổng và mật khẩu, DeckApp tự đọc.') +
      note('Vài giây sau mục này chuyển sang "Đã nối với OBS".');
  }

  // Điện thoại đã bấm Cho phép: tự kết nối không hỏi lại, tới khi bấm Gỡ.
  function devicesHtml(list) {
    if (!list || !list.length) return note('Chưa có điện thoại nào. Ghép xong, điện thoại hiện ở đây.');
    return '<ul class="ip-list">' + list.map((d) =>
      `<li class="hrow"><span class="grow"><b>${esc(d.name)}</b> <span class="${d.online ? 'tone-ok' : 'muted'}">${d.online ? 'đang kết nối' : 'ghép ngày ' + esc(d.added)}</span></span>` +
      `<button type="button" class="btn danger" data-dev="${esc(d.id)}" data-name="${esc(d.name)}">Gỡ</button></li>`).join('') + '</ul>' +
      note('Gỡ thì điện thoại đó phải xin Cho phép lại mới kết nối được.');
  }

  // Kết nối qua cáp đi vào 127.0.0.1 của máy tính.
  const phoneLabel = (ip) => (/^(::ffff:)?127\.0\.0\.1$|^::1$/.test(ip) ? 'qua cáp USB' : 'qua Wi‑Fi · ' + ip.replace(/^::ffff:/, ''));

  function renderConnect() {
    const s = st.status;
    setHtml($('connect'), !s ? '<p class="muted">Đang lấy thông tin từ DeckAgent…</p>' :
      '<h1>Kết nối thiết bị</h1>' +
      '<div class="panel"><h2>Điện thoại qua Wi‑Fi</h2>' +
      note(`Điện thoại và máy tính dùng chung Wi‑Fi. Mở app DeckApp trên điện thoại, chạm vào <b>${esc(s.pcName)}</b>, rồi bấm <b>Cho phép</b> trong hộp hiện ra trên máy tính. Chỉ làm một lần.`) +
      '<details class="manual"><summary>Điện thoại không tự thấy máy này? (Wi‑Fi khách, hai router, mạng chặn tìm thiết bị)</summary>' +
      note('Trong app chọn Nhập thủ công, nhập một IP bên dưới. Để trống mã ghép đôi thì máy tính hỏi Cho phép; hoặc nhập mã dưới đây (sai 5 lần thì IP đó bị khóa 1 phút).') +
      `<span class="code">${esc(s.code.slice(0, 3) + ' ' + s.code.slice(3))}</span>` +
      '<ul class="ip-list">' + s.ips.map((x) => `<li><b>${esc(x.ip)}</b> <span class="muted">(${esc(x.nic)})</span></li>`).join('') + '</ul>' +
      note(`Cổng ${s.port}. Bộ cài đã mở sẵn tường lửa cho cổng này.`) + '</details></div>' +
      '<div class="panel"><h2>Điện thoại đã ghép</h2>' + devicesHtml(s.devices) + '</div>' +
      '<div class="panel"><h2>Đang kết nối</h2>' + stateLine(s.phones.length ? s.phones.map((ip) => esc(phoneLabel(ip))).join('<br>') : '<span class="muted">Chưa có điện thoại nào.</span>') + '</div>' +
      '<div class="panel"><h2>Điện thoại qua cáp USB</h2>' + usbHtml(s.usb) + '</div>' +
      '<div class="panel" id="cpu-temp"><h2>Nhiệt độ CPU</h2>' + cpuTempHtml(s.cpuTemp) + '</div>' +
      '<div class="panel"><h2>Spotify</h2>' + spotifyHtml(s.spotify) + '</div>' +
      '<div class="panel"><h2>Discord</h2>' + discordHtml(s.discord) + '</div>' +
      '<div class="panel"><h2>OBS Studio</h2>' + obsHtml(s.obs) + '</div>' +
      note('File layout: ' + esc(s.layoutPath)));
  }

  function renderBanner() {
    const b = $('banner');
    const msg = st.conn === 'token'
      ? 'Studio chưa có khóa. Mở Studio bằng đường link in trong cửa sổ DeckAgent (giữ Ctrl rồi bấm vào link).'
      : st.conn === 'down' ? 'Không nói chuyện được với DeckAgent. Kiểm tra cửa sổ DeckAgent còn chạy không; Studio tự kết nối lại.'
      : st.conn === 'bad' ? 'layout.json bị lỗi nên Studio chưa mở được. Sửa lại file (hoặc xóa file rồi chạy lại DeckAgent để tạo layout mặc định); Studio tự thử lại.' : '';
    b.hidden = !msg;
    b.textContent = msg;
  }

  function render() {
    if (!st.layout) return;
    $('editor').hidden = !!st.pane;
    $('connect').hidden = st.pane !== 'connect';
    $('look').hidden = st.pane !== 'look';
    $('right').hidden = !!st.pane;
    applyLook();
    renderSide();
    renderBanner();
    if (st.pane === 'connect') { renderConnect(); return; }
    // Trang Giao diện mượn khung điện thoại của trình chỉnh trang để xem trước (chỉ xem, không kéo thả).
    const frame = $('frame'), inLook = st.pane === 'look';
    (inLook ? $('look-preview') : $('stage-fit')).appendChild(frame);
    frame.inert = inLook;
    if (inLook) { renderScreen(); renderGrid(); renderLook(); fitFrame(); return; }
    renderTop();
    renderScreen();
    renderGrid();
    renderRight();
    renderLib();
    fitFrame();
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
  const togglePane = (p) => { st.pane = st.pane === p ? null : p; st.sel = null; render(); };
  $('nav-connect').addEventListener('click', () => togglePane('connect'));
  $('devices').addEventListener('click', (e) => {
    if (!e.target.closest('[data-goto]')) return;
    st.pane = 'connect'; st.sel = null; render();
    const el = $('cpu-temp');
    if (el) el.scrollIntoView({ behavior: 'smooth', block: 'center' });
  });
  // Nút trên trang Kết nối: gọi agent, báo kết quả rồi lấy lại trạng thái.
  async function act(fn) {
    try { toast(await fn()); pollStatus(); } catch (err) { toast(err.message); }
  }
  $('connect').addEventListener('click', (e) => {
    const sp = e.target.closest('[data-sp]'), dc = e.target.closest('[data-dc]'), cp = e.target.closest('[data-copy]'), dev = e.target.closest('[data-dev]');
    if (dev) {
      act(async () => { await api('POST', '/devices/remove', JSON.stringify({ id: dev.dataset.dev })); return 'Đã gỡ ' + dev.dataset.name; });
      return;
    }
    if (sp) {
      act(async () => {
        if (sp.dataset.sp === 'unlink') { await api('POST', '/spotify/unlink'); return 'Đã hủy liên kết Spotify'; }
        const r = await (await api('POST', '/spotify/start', JSON.stringify({ clientId: $('sp-client').value.trim() }))).json();
        window.open(r.url, '_blank', 'noopener');
        return 'Đăng nhập Spotify trong tab mới, bấm Đồng ý';
      });
    } else if (dc) {
      act(async () => {
        const a = dc.dataset.dc;
        if (a === 'setup') {
          await api('POST', '/discord/setup', JSON.stringify({ clientId: $('dc-id').value.trim(), clientSecret: $('dc-secret').value.trim() }));
          return 'Mở Discord và bấm Authorize trong hộp hỏi';
        }
        await api('POST', '/discord/' + a);
        return a === 'unlink' ? 'Đã gỡ liên kết Discord' : 'Đang kết nối lại';
      });
    } else if (cp) {
      navigator.clipboard.writeText(cp.dataset.copy).then(() => toast('Đã chép'), () => toast('Không chép được, hãy bôi đen rồi Ctrl + C'));
    }
  });
  $('page-title').addEventListener('change', (e) => {
    const v = e.target.value.trim();
    if (!v) { e.target.value = page().name; return; }
    commit(() => { page().name = v; });
  });
  // Đổi thứ tự trang bằng tay nắm trong danh sách: trang đứng đầu là trang điện thoại mở ra trước.
  function movePageTo(from, to) {
    const pages = st.layout.pages;
    if (to < 0 || to >= pages.length || to === from) return;
    commit(() => { pages.splice(to, 0, pages.splice(from, 1)[0]); st.pageIdx = to; st.sel = null; st.pane = null; });
    if (to === 0) toast(page().name + ' giờ là trang đầu tiên khi mở app');
  }
  let pageDrag = null; // { from, to }: to là vị trí chèn 0..n
  const pageRows = () => [...$('pages').querySelectorAll('.page-row')];
  const clearDrop = () => pageRows().forEach((r) => r.classList.remove('drop-before', 'drop-after', 'dragging'));
  $('pages').addEventListener('pointerdown', (e) => {
    const g = e.target.closest('[data-grip]');
    if (!g || e.button !== 0) return;
    e.preventDefault();
    g.setPointerCapture(e.pointerId);
    pageDrag = { from: +g.dataset.grip, to: +g.dataset.grip };
    g.closest('.page-row').classList.add('dragging');
  });
  $('pages').addEventListener('pointermove', (e) => {
    if (!pageDrag) return;
    const rows = pageRows();
    pageDrag.to = rows.filter((r) => { const b = r.getBoundingClientRect(); return b.top + b.height / 2 < e.clientY; }).length;
    rows.forEach((r) => r.classList.remove('drop-before', 'drop-after'));
    if (pageDrag.to < rows.length) rows[pageDrag.to].classList.add('drop-before');
    else rows[rows.length - 1].classList.add('drop-after');
  });
  $('pages').addEventListener('pointerup', () => {
    if (!pageDrag) return;
    const { from, to } = pageDrag;
    pageDrag = null;
    clearDrop();
    movePageTo(from, to > from ? to - 1 : to);
  });
  $('pages').addEventListener('pointercancel', () => { pageDrag = null; clearDrop(); });
  $('pages').addEventListener('keydown', (e) => {
    const g = e.target.closest('[data-grip]');
    if (!g || (e.key !== 'ArrowUp' && e.key !== 'ArrowDown')) return;
    e.preventDefault();
    const i = +g.dataset.grip, j = i + (e.key === 'ArrowUp' ? -1 : 1);
    movePageTo(i, j);
    const again = document.querySelector(`[data-grip="${Math.max(0, Math.min(j, st.layout.pages.length - 1))}"]`);
    if (again) again.focus();
  });
  $('undo').addEventListener('click', undo);
  function deletePage(i) {
    if (st.layout.pages.length <= 1) return;
    const name = st.layout.pages[i].name || 'Trang ' + (i + 1);
    // Xóa trang đang mở thì lùi về trang trước; xóa trang phía trên thì trang đang mở vẫn giữ nguyên.
    commit(() => { st.layout.pages.splice(i, 1); if (st.pageIdx >= i) st.pageIdx = Math.max(0, st.pageIdx - 1); st.sel = null; });
    toast('Đã xóa trang ' + name + '. Bấm Hoàn tác nếu nhầm.');
  }

  // Menu chuột phải trên một trang ở cột trái: Đổi tên, Xóa trang.
  const pageMenu = $('page-menu');
  let menuPage = -1;
  function openPageMenu(i, x, y) {
    menuPage = i;
    pageMenu.querySelector('[data-act="delete"]').disabled = st.layout.pages.length <= 1;
    pageMenu.hidden = false;
    // Giữ menu trong cửa sổ khi bấm sát mép phải / dưới
    pageMenu.style.left = Math.max(8, Math.min(x, innerWidth - pageMenu.offsetWidth - 8)) + 'px';
    pageMenu.style.top = Math.max(8, Math.min(y, innerHeight - pageMenu.offsetHeight - 8)) + 'px';
    pageMenu.querySelector('button').focus();
  }
  function closePageMenu(refocus) {
    if (pageMenu.hidden) return;
    pageMenu.hidden = true;
    if (refocus) document.querySelector(`[data-page="${menuPage}"]`)?.focus();
  }
  $('pages').addEventListener('contextmenu', (e) => {
    const b = e.target.closest('[data-page]');
    if (!b) return;
    e.preventDefault();
    // Phím Menu / Shift + F10 không có tọa độ chuột: mở ngay dưới tên trang.
    const r = b.getBoundingClientRect(), kb = e.clientX === 0 && e.clientY === 0;
    openPageMenu(+b.dataset.page, kb ? r.left + 12 : e.clientX, kb ? r.bottom : e.clientY);
  });
  pageMenu.addEventListener('click', (e) => {
    const act = e.target.closest('[data-act]')?.dataset.act;
    if (!act) return;
    const i = menuPage;
    closePageMenu(false);
    if (act === 'delete') { deletePage(i); return; }
    // Đổi tên: mở trang đó rồi chọn sẵn chữ trong ô tên trang ở trên cùng, gõ đè rồi Enter.
    st.pageIdx = i; st.sel = null; st.pane = null;
    render();
    $('page-title').focus();
    $('page-title').select();
  });
  pageMenu.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { e.preventDefault(); closePageMenu(true); return; }
    if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
    e.preventDefault();
    const items = [...pageMenu.querySelectorAll('button:not(:disabled)')];
    const k = items.indexOf(document.activeElement);
    items[(k + (e.key === 'ArrowDown' ? 1 : items.length - 1)) % items.length].focus();
  });
  pageMenu.addEventListener('focusout', (e) => { if (!pageMenu.contains(e.relatedTarget)) closePageMenu(false); });
  document.addEventListener('pointerdown', (e) => { if (!pageMenu.contains(e.target)) closePageMenu(false); });
  document.addEventListener('scroll', () => closePageMenu(false), true);
  addEventListener('resize', () => closePageMenu(false));
  addEventListener('blur', () => closePageMenu(false));
  $('nav-look').addEventListener('click', () => togglePane('look'));
  $('autostart').addEventListener('change', async (e) => {
    const box = e.target, on = box.checked;
    box.disabled = true;
    try {
      await api('POST', '/autostart', JSON.stringify({ on }));
      toast(on ? 'DeckAgent sẽ tự chạy ẩn khi bật máy' : 'Đã tắt tự chạy khi bật máy');
    } catch (err) {
      box.checked = !on;
      toast(err.message);
    }
    box.disabled = false;
  });
  $('go-look').addEventListener('click', () => togglePane('look'));
  $('look-body').addEventListener('click', (e) => {
    const b = e.target.closest('[data-look-k]');
    if (b && !b.disabled) setLook(b.dataset.lookK, b.dataset.lookV);
  });
  $('look-reset').addEventListener('click', () => {
    if (!st.layout.appearance) return;
    commit(() => { delete st.layout.appearance; });
    toast('Đã về mặc định: Liquid glass, Be Vietnam Pro, Than chì, Thanh trơn');
  });
  $('tab-lib').addEventListener('click', () => { st.tab = 'lib'; renderRight(); });
  $('tab-props').addEventListener('click', () => { st.tab = 'props'; renderRight(); });
  // Nút ⋯ trên thanh trên: cùng menu với chuột phải ở cột trái, cho trang đang mở.
  $('page-more').addEventListener('click', (e) => {
    const r = e.currentTarget.getBoundingClientRect();
    openPageMenu(st.pageIdx, r.right - 168, r.bottom + 4);
  });
  function deselect() {
    if (!st.sel) return;
    st.sel = null;
    renderGrid();
    renderInspector();
  }
  // Bấm chỗ trống quanh khung điện thoại hoặc ô lưới trống: bỏ chọn ô.
  $('stage').addEventListener('pointerdown', (e) => {
    if (!e.target.closest('.tile, .under')) deselect();
  });
  // Enter / Space trên một ô (bàn phím): chọn ô đó và mở Thuộc tính.
  $('grid').addEventListener('click', (e) => {
    const b = e.target.closest('[data-act="tile"]');
    if (!b || e.detail !== 0) return;
    st.sel = b.closest('.tile').dataset.id; st.tab = 'props'; st.focusId = st.sel;
    renderGrid(); renderRight();
  });
  document.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape' || st.pane || !pageMenu.hidden || !st.sel) return;
    if (e.target.closest('input, select, textarea')) return;
    deselect();
  });
  new ResizeObserver(() => fitFrame()).observe($('main'));
  $('lib-search').addEventListener('input', (e) => { st.q = e.target.value; renderLib(); });
  $('lib-grid').addEventListener('click', (e) => {
    const b = e.target.closest('[data-add]');
    if (b) addKind(b.dataset.add);
  });
  $('inspector').addEventListener('click', (e) => {
    const w = selWidget();
    const b = e.target.closest('button');
    if (!b) return;
    if (b.dataset.grid) { resizeGrid(b.dataset.grid, +b.dataset.d); return; }
    if (!w) return;
    if (b.dataset.act === 'remove') { remove(w._id); return; }
    if (b.dataset.act === 'add-step') { commit(() => { (w.steps = w.steps || []).push({ kind: 'key.app' }); }); return; }
    if (b.dataset.stepDel != null) { commit(() => { w.steps.splice(+b.dataset.stepDel, 1); }); return; }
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
    if (e.target.id === 'page-hidden') {
      const on = e.target.checked;
      commit(() => { if (on) page().hidden = true; else delete page().hidden; });
      return;
    }
    const w = selWidget();
    if (!w) return;
    if (e.target.id === 'key-label') {
      const v = e.target.value.trim();
      commit(() => { if (v) w.label = v; else delete w.label; });
    } else if (e.target.id === 'key-action') {
      commit(() => { w.kind = e.target.value; delete w.target; if (w.kind !== 'key.macro') delete w.steps; });
    } else if (e.target.value === PICK_FILE) {
      // Chọn file khác…: chờ hộp chọn file; bấm Hủy thì vẽ lại để ô chọn quay về app cũ.
      const step = e.target.dataset.stepTarget;
      pickAppFile().then((path) => {
        if (!path) { renderInspector(); return; }
        commit(() => { if (step != null) w.steps[+step].target = path; else w.target = path; });
      });
    } else if (e.target.dataset.target != null && !e.target.hasAttribute('data-hotkey')) {
      const v = e.target.value.trim();
      commit(() => { if (v) w.target = v; else delete w.target; });
    } else if (e.target.dataset.stepKind != null) {
      commit(() => { w.steps[+e.target.dataset.stepKind] = { kind: e.target.value }; });
    } else if (e.target.dataset.stepTarget != null && !e.target.hasAttribute('data-hotkey')) {
      commit(() => { w.steps[+e.target.dataset.stepTarget].target = e.target.value.trim(); });
    }
  });
  // Ô tổ hợp phím: ghi lại phím đang nhấn thay vì gõ chữ.
  $('inspector').addEventListener('keydown', (e) => {
    if (!e.target.hasAttribute('data-hotkey') || e.key === 'Tab') return;
    e.preventDefault();
    const w = selWidget();
    if (!w) return;
    const combo = e.key === 'Backspace' && !e.ctrlKey && !e.altKey ? '' : comboFromEvent(e);
    if (combo == null) return;
    const i = e.target.dataset.stepTarget;
    commit(() => {
      if (i != null) w.steps[+i].target = combo;
      else if (combo) w.target = combo; else delete w.target;
    });
  });

  // File bị sửa ở chỗ khác (VS Code…): quay lại cửa sổ Studio thì tải lại.
  window.addEventListener('focus', async () => {
    if (!st.layout || st.saving || drag) return;
    try {
      const text = await (await api('GET', '/layout')).text();
      // Trong lúc chờ mà người dùng sửa tiếp, hoặc còn thay đổi chưa lưu được: giữ bản đang có trên Studio.
      if (text === st.lastSaved || st.saving || st.saveError || drag) return;
      try { adopt(text); } catch (_) { toast('layout.json vừa sửa ở nơi khác bị lỗi, Studio giữ bản cũ'); return; }
      st.lastSaved = text;
      st.hist = [];
      render();
      toast('Đã tải lại layout.json vì file vừa được sửa ở nơi khác');
    } catch (_) { /* pollStatus sẽ báo lỗi */ }
  });

  async function pollStatus() {
    try {
      st.status = await (await api('GET', '/status')).json();
      if (st.conn !== 'ok') { st.conn = 'ok'; renderBanner(); }
      renderSide();
      const as = st.status.autostart;
      $('autostart-row').hidden = !as || !as.supported;
      if (as && !$('autostart').disabled) $('autostart').checked = as.on;
      if (st.pane === 'connect') renderConnect();
      else if (st.layout && !drag) $('mock-pc').textContent = st.status.machine;
      // Danh sách cảnh / nguồn OBS vừa đổi: vẽ lại ô chỉnh phím OBS (trừ khi người dùng đang thao tác trong đó).
      const sig = JSON.stringify(st.status.obs);
      if (sig !== pollStatus.obs) {
        pollStatus.obs = sig;
        const w = st.layout && !st.pane && selWidget();
        if (w && w.kind.startsWith('obs.') && !$('inspector').contains(document.activeElement)) renderInspector();
      }
    } catch (e) {
      st.conn = e.code === 401 ? 'token' : 'down';
      renderBanner();
    }
  }

  async function start() {
    try {
      const text = await (await api('GET', '/layout')).text();
      try { adopt(text); } catch (_) { const bad = new Error('bad'); bad.code = 'bad'; throw bad; }
      st.lastSaved = text;
      await pollStatus();
      render();
    } catch (e) {
      st.conn = e.code === 401 ? 'token' : e.code === 'bad' ? 'bad' : 'down';
      renderBanner();
      setTimeout(start, 3000);
      return;
    }
    setInterval(pollStatus, 2000);
    setInterval(() => { if (!drag && (!st.pane || st.pane === 'look') && st.layout) { renderScreen(); } }, 30000);
  }
  start();
})();
