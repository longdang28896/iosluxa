(() => {
  "use strict";

  const APPS = [
    { id: "com.google.Maps", name: "Google Maps", icon: "🗺️", type: "map", bg: "linear-gradient(135deg, #16a34a, #22c55e)" },
    { id: "com.hobang.clockwidget", name: "Đồng hồ Chrono", icon: "⏱️", type: "clock-widget", bg: "linear-gradient(135deg, #272c38, #475569)" },
    { id: "com.hobang.mediawidget", name: "Thẻ Nhạc Media", icon: "🎶", type: "media-widget", bg: "linear-gradient(135deg, #2563eb, #06b6d4)" },
    { id: "com.google.ios.youtube", name: "YouTube", icon: "▶️", type: "video", bg: "linear-gradient(135deg, #dc2626, #ef4444)" },
    { id: "vn.vietmap.live", name: "Vietmap Live", icon: "🧭", type: "map", bg: "linear-gradient(135deg, #0284c7, #0ea5e9)" },
    { id: "com.apple.Maps", name: "Apple Maps", icon: "📍", type: "map", bg: "linear-gradient(135deg, #2563eb, #60a5fa)" },
    { id: "com.spotify.client", name: "Spotify", icon: "🎵", type: "music", bg: "linear-gradient(135deg, #15803d, #1db954)" },
    { id: "com.zing.mp3", name: "Zing MP3", icon: "🎧", type: "music", bg: "linear-gradient(135deg, #7e22ce, #a855f7)" },
    { id: "com.waze.iphone", name: "Waze", icon: "🚙", type: "map", bg: "linear-gradient(135deg, #0891b2, #22d3ee)" },
    { id: "com.apple.MobileSMS", name: "Zalo / Tin nhắn", icon: "💬", type: "chat", bg: "linear-gradient(135deg, #1d4ed8, #3b82f6)" }
  ];

  const MEDIA_TRACKS = [
    { title: "Chúng Ta Của Hiện Tại", artist: "Sơn Tùng M-TP • Apple Music", icon: "🎶", elapsed: "1:42", total: "3:58", pct: 44, artBg: "linear-gradient(135deg, #2563eb 0%, #06b6d4 55%, #7c3aed 100%)" },
    { title: "Nắng Ấm Xa Dần (Remix)", artist: "Spotify • VinFast Audio", icon: "🎧", elapsed: "2:15", total: "3:40", pct: 61, artBg: "linear-gradient(135deg, #0f766e 0%, #22c55e 55%, #0284c7 100%)" },
    { title: "Có Chắc Yêu Là Đây", artist: "Zing MP3 • CarPlay USB", icon: "🎵", elapsed: "0:54", total: "3:22", pct: 27, artBg: "linear-gradient(135deg, #7e22ce 0%, #ec4899 55%, #2563eb 100%)" }
  ];
  let simMediaPlaying = true;
  let simTrackIndex = 0;

  // Curated layout modes matching HBTypes.h enum IDs for Lux A2.0 Full Portrait (768x786) & Widescreen
  const LAYOUT_MODES = [
    { id: 4, name: "1 Chính Trên + 2 Phụ Dưới", desc: "Ưu tiên 3 ô • Chuẩn Lux A2.0", panes: 3, defaultPrimary: 0.54 },
    { id: 3, name: "1 Chính Trái + 2 Phụ Phải", desc: "Ưu tiên 3 ô • Kinh điển", panes: 3, defaultPrimary: 0.58 },
    { id: 6, name: "Hình trong Hình (PiP)", desc: "Nền 100% + ô PiP kéo góc", panes: 2, defaultPrimary: 1.0 },
    { id: 2, name: "Chia Trên / Dưới", desc: "2 ô ngang 2:1 (Maps + Video)", panes: 2, defaultPrimary: 0.54 },
    { id: 0, name: "Toàn màn hình", desc: "1 ô rộng 100%", panes: 1, defaultPrimary: 1.0 }
  ];

  function getLayoutModeSpec(id) {
    return LAYOUT_MODES.find((m) => m.id === id) || LAYOUT_MODES[0];
  }

  const PIP_SIZE_PRESETS = [
    { id: 0, label: "S", wRatio: 0.28, hRatio: 0.36, minW: 170, minH: 125 },
    { id: 1, label: "M", wRatio: 0.35, hRatio: 0.42, minW: 210, minH: 150 },
    { id: 2, label: "L", wRatio: 0.44, hRatio: 0.50, minW: 250, minH: 175 }
  ];

  const CORNER_STYLES = [
    { id: 0, label: "Gọn", pane: 14, pip: 16 },
    { id: 1, label: "Mềm", pane: 20, pip: 22 },
    { id: 2, label: "Siêu bo", pane: 24, pip: 26 }
  ];

  const DEFAULT_STATE = {
    tweakName: "LuxACarPlay",
    packageId: "com.hobang.carplay",
    authorName: "Louhoang288",
    version: "1.6.0",

    carResolution: "768x786",
    zoomMode: "fit",
    showRuler: false,
    showKeyboard: false,
    minimized: false,

    layoutMode: 4, // 1 Chính Trên + 2 Phụ Dưới (chuẩn CarPlay Full Dọc Lux A2.0)
    primarySplitRatio: 0.54,
    secondarySplitRatio: 0.50,
    pipCorner: 3, // 0: TL, 1: TR, 2: BL, 3: BR
    pipSizePreset: 1, // 0: S, 1: M, 2: L

    paneApps: ["com.google.Maps", "com.google.ios.youtube", "com.hobang.clockwidget"],
    keepNativeAppLayout: false,
    showPaneHeaders: true,
    autoFadeHeaders: true,
    layoutLocked: false,
    cornerStyle: 1, // 0: 14px, 1: 20px, 2: 24px
    softGlass: true,

    themeMode: 1, // 1: Dark, 2: Light
    uiScaleSize: 1,
    showDockBar: true,
    dockPosition: 1, // 0: Left, 1: Bottom (giống CarPlay zin), 2: Right
    dockTransparent: true,
    autoHideDock: false,
    dockRevealed: true,
    showGPSSpeed: false,
    simSpeed: 52,

    screenShrinkEnabled: false,
    shrinkTop: 0,
    shrinkBottom: 2,
    shrinkLeft: 0,
    shrinkRight: 0,

    acLeftTemp: 21,
    acRightTemp: 21,
    acFan: 3
  };

  let state = loadState();
  let hudTimer = null;
  let fadeTimer = null;
  let prevLayoutBeforeExpand = null;
  let expandedFromIdx = -1;

  function loadState() {
    try {
      const raw = localStorage.getItem("luxa_carplay_louhoang288_v2");
      if (raw) return { ...DEFAULT_STATE, ...JSON.parse(raw) };
    } catch (_) {}
    return { ...DEFAULT_STATE };
  }

  function saveState() {
    try {
      localStorage.setItem("luxa_carplay_louhoang288_v2", JSON.stringify(state));
    } catch (_) {}
  }

  // Exact virtual framing calculation matching HBSceneHostManager.m
  function computeSceneVirtualFrame(w, h) {
    if (state.keepNativeAppLayout || w < 10 || h < 10) {
      return { vw: w, vh: h, effScale: 1.0 };
    }
    let effScale = 1.0;
    const landscape = w > h;
    const minVW = landscape ? 640.0 : 375.0;
    const minVH = landscape ? 360.0 : 600.0;
    if (w < minVW || h < minVH) {
      effScale = Math.min(w / minVW, h / minVH);
      effScale = clamp(effScale, 0.40, 1.0);
    }
    return {
      vw: Math.round(w / effScale),
      vh: Math.round(h / effScale),
      effScale
    };
  }

  function clamp(v, min, max) {
    return Math.max(min, Math.min(max, v));
  }

  function getApp(bundleID) {
    return APPS.find((a) => a.id === bundleID) || APPS[0];
  }

  function getCarViewportSize() {
    const [w, h] = state.carResolution.split("x").map(Number);
    return { width: w || 768, height: h || 432 };
  }

  // Exact layout computation matching HBLayoutEngine.m (breathable soft card spacing)
  function computeLayout(workspaceW, workspaceH) {
    const pad = 8;
    const gap = 10;
    const innerW = Math.max(200, workspaceW - pad * 2);
    const innerH = Math.max(150, workspaceH - pad * 2);
    const x0 = pad;
    const y0 = pad;

    const pRatio = clamp(state.primarySplitRatio, 0.25, 0.78);
    const sRatio = clamp(state.secondarySplitRatio, 0.25, 0.75);

    const panes = [];
    let primaryDivider = null;
    let secondaryDivider = null;

    switch (state.layoutMode) {
      case 0: // Full Screen
        panes.push({ x: x0, y: y0, w: innerW, h: innerH, isPip: false });
        break;

      case 1: { // Split Left | Right
        const w1 = Math.round((innerW - gap) * pRatio);
        const w2 = innerW - gap - w1;
        panes.push({ x: x0, y: y0, w: w1, h: innerH, isPip: false });
        panes.push({ x: x0 + w1 + gap, y: y0, w: w2, h: innerH, isPip: false });
        primaryDivider = { orientation: "vertical", x: x0 + w1 - 3, y: y0, w: 16, h: innerH };
        break;
      }

      case 2: { // Split Top / Bottom (ideal for 768x786 portrait Lux A2.0)
        const h1 = Math.round((innerH - gap) * pRatio);
        const h2 = innerH - gap - h1;
        panes.push({ x: x0, y: y0, w: innerW, h: h1, isPip: false });
        panes.push({ x: x0, y: y0 + h1 + gap, w: innerW, h: h2, isPip: false });
        primaryDivider = { orientation: "horizontal", x: x0, y: y0 + h1 - 3, w: innerW, h: 16 };
        break;
      }

      case 3: { // 1 Main Left + 2 Stacked Right
        const w1 = Math.round((innerW - gap) * pRatio);
        const wRight = innerW - gap - w1;
        const h2 = Math.round((innerH - gap) * sRatio);
        const h3 = innerH - gap - h2;
        panes.push({ x: x0, y: y0, w: w1, h: innerH, isPip: false });
        panes.push({ x: x0 + w1 + gap, y: y0, w: wRight, h: h2, isPip: false });
        panes.push({ x: x0 + w1 + gap, y: y0 + h2 + gap, w: wRight, h: h3, isPip: false });
        primaryDivider = { orientation: "vertical", x: x0 + w1 - 3, y: y0, w: 16, h: innerH };
        secondaryDivider = { orientation: "horizontal", x: x0 + w1 + gap, y: y0 + h2 - 3, w: wRight, h: 16 };
        break;
      }

      case 4: { // 1 Main Top + 2 Side-by-Side Bottom (exact zin CarPlay Dashboard layout)
        const hTop = Math.round((innerH - gap) * pRatio);
        const hBot = innerH - gap - hTop;
        const wBotLeft = Math.round((innerW - gap) * sRatio);
        const wBotRight = innerW - gap - wBotLeft;
        panes.push({ x: x0, y: y0, w: innerW, h: hTop, isPip: false });
        panes.push({ x: x0, y: y0 + hTop + gap, w: wBotLeft, h: hBot, isPip: false });
        panes.push({ x: x0 + wBotLeft + gap, y: y0 + hTop + gap, w: wBotRight, h: hBot, isPip: false });
        primaryDivider = { orientation: "horizontal", x: x0, y: y0 + hTop - 3, w: innerW, h: 16 };
        secondaryDivider = { orientation: "vertical", x: x0 + wBotLeft - 3, y: y0 + hTop + gap, w: 16, h: hBot };
        break;
      }

      case 6: { // Main + Floating 16:9 PiP
        panes.push({ x: x0, y: y0, w: innerW, h: innerH, isPip: false });
        const pipMult = state.pipSizePreset === 0 ? 0.82 : state.pipSizePreset === 2 ? 1.15 : 1.0;
        const pipW = Math.round(clamp(Math.floor(innerW * 0.38 * pipMult), 216, innerW * 0.45));
        const pipH = Math.round(clamp(Math.floor((pipW * 9) / 16) + 22, 124, innerH * 0.38));
        const margin = 12;
        const isRight = state.pipCorner === 1 || state.pipCorner === 3;
        const isBottom = state.pipCorner === 2 || state.pipCorner === 3;
        const px = isRight ? x0 + innerW - pipW - margin : x0 + margin;
        const py = isBottom ? y0 + innerH - pipH - margin : y0 + margin;
        panes.push({ x: px, y: py, w: pipW, h: pipH, isPip: true });
        break;
      }
    }

    return { panes, primaryDivider, secondaryDivider, innerW, innerH };
  }

  function showHud(msg) {
    const hud = document.getElementById("hbHud");
    hud.textContent = msg;
    hud.classList.remove("hidden");
    clearTimeout(hudTimer);
    hudTimer = setTimeout(() => hud.classList.add("hidden"), 1800);
  }

  function applyZoom() {
    const wrapper = document.getElementById("consoleScaleWrapper");
    const stage = document.querySelector(".console-stage");
    let scale = 1;
    if (state.zoomMode === "fit") {
      const availH = Math.max(520, window.innerHeight - 105);
      const availW = Math.max(360, stage.clientWidth - 20);
      scale = Math.min(availH / 1050, availW / 800, 0.96);
    } else {
      scale = parseFloat(state.zoomMode) || 0.75;
    }
    wrapper.style.transform = `scale(${scale.toFixed(3)})`;
    wrapper.style.marginBottom = `${Math.round((scale - 1) * 1050)}px`;

    document.querySelectorAll(".zoom-group .chip-btn").forEach((b) => {
      b.classList.toggle("active", b.dataset.zoom === String(state.zoomMode));
    });
  }

  function renderAppBody(app, pane) {
    const vf = computeSceneVirtualFrame(pane.w, pane.h);
    const sizeBadge = state.showRuler
      ? `<div class="pane-dim-badge">${pane.w}×${pane.h} • ${(vf.effScale * 100).toFixed(0)}% (${vf.vw}×${vf.vh})</div>`
      : "";
    const compactCls = state.keepNativeAppLayout ? "compact-native" : "";

    if (app.type === "map") {
      const isDark = state.themeMode !== 2;
      const roadColor = isDark ? "rgba(148,163,184,0.16)" : "rgba(148,163,184,0.45)";
      const blockFill = isDark ? "rgba(30,41,59,0.55)" : "rgba(255,255,255,0.65)";
      const parkFill = isDark ? "rgba(16,85,55,0.34)" : "rgba(167,243,208,0.65)";
      return `
        <div class="sim-app sim-map ${compactCls}">
          ${sizeBadge}
          <svg class="map-route-svg" viewBox="0 0 400 260" preserveAspectRatio="none">
            <rect x="24" y="42" width="110" height="72" rx="10" fill="${parkFill}"/>
            <rect x="245" y="128" width="125" height="90" rx="10" fill="${blockFill}"/>
            <rect x="38" y="148" width="90" height="76" rx="10" fill="${blockFill}"/>
            <path d="M 0 120 L 400 120 M 165 0 L 165 260 M 280 0 L 240 260 M 0 215 L 400 185" stroke="${roadColor}" stroke-width="11" fill="none"/>
            <path d="M 65 250 Q 130 185 182 142 T 325 32" fill="none" stroke="rgba(26,115,232,0.35)" stroke-width="16" stroke-linecap="round"/>
            <path d="M 65 250 Q 130 185 182 142 T 325 32" fill="none" stroke="#1a73e8" stroke-width="7" stroke-linecap="round"/>
            <circle cx="182" cy="142" r="9.5" fill="#fff" stroke="#1a73e8" stroke-width="4.5"/>
          </svg>
          <div class="map-banner">
            <span>↱ Rẽ phải 350m • Đại lộ Thăng Long</span>
            <span>${app.name}</span>
          </div>
          <div class="gmaps-tools">
            <div class="gmaps-fab" title="Tìm kiếm">🔍</div>
            <div class="gmaps-fab" title="Âm lượng chỉ đường">🔊</div>
            <div class="gmaps-fab" title="La bàn">🧭</div>
          </div>
          <div class="map-footer">
            <div class="map-eta">14 phút • 8.2 km • 23:18 đến</div>
            <div class="speed-sign">60</div>
          </div>
        </div>
      `;
    }

    if (app.type === "clock-widget") {
      const now = new Date();
      const dayNum = now.getDate();
      const isDark = state.themeMode !== 2;
      const ink = isDark ? "#f8fafc" : "#1e293b";
      const sub = isDark ? "#94a3b8" : "#64748b";
      let ticks = "";
      for (let i = 0; i < 60; i++) {
        ticks += `<line x1="120" y1="22" x2="120" y2="${i % 5 === 0 ? 30 : 26}" stroke="${i % 5 === 0 ? ink : sub}" stroke-width="${i % 5 === 0 ? 2 : 0.7}" opacity="${i % 5 === 0 ? 0.92 : 0.5}" transform="rotate(${i * 6} 120 120)"/>`;
      }
      return `
        <div class="sim-app sim-clock-widget ${compactCls}">
          ${sizeBadge}
          <svg class="sim-clock-svg" viewBox="0 0 240 240">
            <defs>
              <linearGradient id="simSteel" x1="0" y1="0" x2="1" y2="1">
                <stop offset="0%" stop-color="#f8fafc"/><stop offset="28%" stop-color="#94a3b8"/><stop offset="54%" stop-color="#e2e8f0"/><stop offset="82%" stop-color="#475569"/><stop offset="100%" stop-color="#cbd5e1"/>
              </linearGradient>
              <radialGradient id="simDialDark" cx="44%" cy="36%" r="68%">
                <stop offset="0%" stop-color="#2c313c"/><stop offset="58%" stop-color="#14171e"/><stop offset="100%" stop-color="#080a0e"/>
              </radialGradient>
              <radialGradient id="simDialLight" cx="42%" cy="34%" r="70%">
                <stop offset="0%" stop-color="#fcf9f2"/><stop offset="70%" stop-color="#eae3d3"/><stop offset="100%" stop-color="#d2c7b3"/>
              </radialGradient>
            </defs>
            <circle cx="120" cy="120" r="115" fill="url(#simSteel)"/>
            <circle cx="120" cy="120" r="106" fill="#090a0d" opacity="0.68"/>
            <circle cx="120" cy="120" r="102" fill="${isDark ? "url(#simDialDark)" : "url(#simDialLight)"}"/>
            ${ticks}
            <circle cx="80" cy="120" r="24" fill="${isDark ? "#101319" : "#e2dfd7"}" stroke="url(#simSteel)" stroke-width="1.2"/>
            <circle cx="80" cy="120" r="19" fill="none" stroke="${sub}" stroke-width="0.7" stroke-dasharray="1.5 3.5"/>
            <text x="80" y="135" text-anchor="middle" font-size="6.5" font-weight="700" fill="${sub}">30</text>
            <g class="sim-sub-left"><line x1="80" y1="124" x2="80" y2="103" stroke="#d9382e" stroke-width="1.6" stroke-linecap="round"/></g>
            <circle cx="80" cy="120" r="2.3" fill="url(#simSteel)"/>
            <circle cx="160" cy="120" r="24" fill="${isDark ? "#101319" : "#e2dfd7"}" stroke="url(#simSteel)" stroke-width="1.2"/>
            <circle cx="160" cy="120" r="19" fill="none" stroke="${sub}" stroke-width="0.7" stroke-dasharray="1.5 3.5"/>
            <text x="160" y="135" text-anchor="middle" font-size="6.5" font-weight="700" fill="${sub}">24</text>
            <g class="sim-sub-right"><line x1="160" y1="124" x2="160" y2="103" stroke="${ink}" stroke-width="1.6" stroke-linecap="round"/></g>
            <circle cx="160" cy="120" r="2.3" fill="url(#simSteel)"/>
            <text x="120" y="65" text-anchor="middle" font-size="6.8" font-weight="700" letter-spacing="1.8" fill="${sub}">CHRONOGRAPH</text>
            <text x="120" y="75" text-anchor="middle" font-size="5" font-weight="600" letter-spacing="1.5" fill="${sub}" opacity="0.72">LOUHOANG288</text>
            <rect x="108" y="164" width="24" height="17" rx="2.5" fill="${isDark ? "#14171e" : "#ffffff"}" stroke="url(#simSteel)" stroke-width="0.9"/>
            <text x="120" y="176" text-anchor="middle" font-size="10" font-weight="700" fill="${ink}">${dayNum}</text>
            <g class="sim-hand-hour"><polygon points="120,126 115,116 120,62" fill="${ink}"/><polygon points="120,126 125,116 120,62" fill="${sub}"/></g>
            <g class="sim-hand-min"><polygon points="120,126 116.2,116 120,35" fill="${ink}"/><polygon points="120,126 123.8,116 120,35" fill="${sub}"/></g>
            <g class="sim-hand-sec"><polygon points="119.2,138 120.8,138 120.3,29 119.7,29" fill="#d9382e"/><circle cx="120" cy="134" r="2.6" fill="#d9382e"/></g>
            <circle cx="120" cy="120" r="5" fill="url(#simSteel)" stroke="#090a0d" stroke-width="0.8"/>
            <circle cx="120" cy="120" r="2.2" fill="#d9382e"/>
          </svg>
        </div>
      `;
    }

    if (app.type === "video") {
      return `
        <div class="sim-app sim-youtube ${compactCls}">
          ${sizeBadge}
          <div class="yt-video-box">
            <div class="yt-play">▶</div>
          </div>
          <div class="yt-meta">
            <span>${app.name} • 1080p</span>
            <span>12:34 / 24:10</span>
          </div>
        </div>
      `;
    }

    if (app.type === "media-widget") {
      const tr = MEDIA_TRACKS[simTrackIndex % MEDIA_TRACKS.length];
      const nowD = new Date();
      const clockTxt = `${String(nowD.getHours()).padStart(2, "0")}:${String(nowD.getMinutes()).padStart(2, "0")}`;
      return `
        <div class="sim-app sim-media-widget ${compactCls}">
          ${sizeBadge}
          <div class="media-glow-bg" style="background:${tr.artBg};opacity:0.26"></div>
          <div class="mw-top">
            <div class="mw-art" style="background:${tr.artBg}">${tr.icon}</div>
            <div class="mw-meta">
              <div class="mw-top-row">
                <div class="mw-badge" style="color:${simMediaPlaying ? "#34d399" : "#38bdf8"}">${simMediaPlaying ? "● ĐANG PHÁT" : "❚❚ TẠM DỪNG"}</div>
                <div class="mw-clock">${clockTxt}</div>
              </div>
              <div class="mw-title">${tr.title}</div>
              <div class="mw-artist">${tr.artist}</div>
            </div>
          </div>
          <div class="mw-progress-wrap">
            <div class="mw-bar-track"><div class="mw-bar-fill" style="width:${tr.pct}%"></div></div>
            <div class="mw-times"><span>${tr.elapsed}</span><span>${tr.total}</span></div>
          </div>
          <div class="mw-controls">
            <button class="media-ctl-btn" data-media-cmd="prev" title="Bài trước">⏮</button>
            <button class="media-ctl-btn play-main" data-media-cmd="toggle" title="Phát / Tạm dừng">${simMediaPlaying ? "⏸" : "▶"}</button>
            <button class="media-ctl-btn" data-media-cmd="next" title="Bài tiếp">⏭</button>
          </div>
        </div>
      `;
    }

    if (app.type === "music") {
      const tr = MEDIA_TRACKS[simTrackIndex % MEDIA_TRACKS.length];
      return `
        <div class="sim-app sim-spotify ${compactCls}">
          ${sizeBadge}
          <div class="media-glow-bg"></div>
          <div class="sp-track">
            <div class="sp-art">${app.icon}</div>
            <div style="min-width:0;flex:1">
              <div style="font-weight:700;font-size:13px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${app.name}</div>
              <div style="font-size:11px;opacity:0.75;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${tr.title}</div>
            </div>
          </div>
          <div class="sp-controls">
            <button class="media-ctl-btn" data-media-cmd="prev">⏮</button>
            <button class="media-ctl-btn play-main" data-media-cmd="toggle">${simMediaPlaying ? "⏸" : "▶"}</button>
            <button class="media-ctl-btn" data-media-cmd="next">⏭</button>
          </div>
        </div>
      `;
    }

    return `
      <div class="sim-app sim-zalo ${compactCls}">
        ${sizeBadge}
        <div style="font-weight:700;font-size:13px">${app.icon} ${app.name}</div>
        <div class="zalo-msg">Tin nhắn mới: "Anh tới đâu rồi?"</div>
        <div class="zalo-msg">Nhóm Gia đình: Đã gửi vị trí</div>
      </div>
    `;
  }

  function renderCarPlayScreen() {
    const res = getCarViewportSize();
    const slot = document.getElementById("carplaySlot");
    const viewport = document.getElementById("cpViewport");
    const lowerOem = document.getElementById("vfLowerOemArea");

    // Slot on Lux A2.0 is fixed at 768px width; height reflects ratio (or 786px full portrait)
    const displayH = Math.round((768 * res.height) / res.width);
    slot.style.height = `${displayH}px`;
    lowerOem.classList.toggle("hidden", displayH >= 700);
    viewport.style.width = `${res.width}px`;
    viewport.style.height = `${res.height}px`;
    if (res.width !== 768) {
      const s = 768 / res.width;
      viewport.style.transformOrigin = "top left";
      viewport.style.transform = `scale(${s})`;
    } else {
      viewport.style.transform = "none";
    }

    document.getElementById("restorePillText").textContent = state.tweakName;

    // Shrink Insets
    const dash = document.getElementById("cpDashboard");
    const topPx = state.screenShrinkEnabled ? Math.round((res.height * state.shrinkTop) / 100) : 0;
    const botPx = state.screenShrinkEnabled ? Math.round((res.height * state.shrinkBottom) / 100) : 0;
    const leftPx = state.screenShrinkEnabled ? Math.round((res.width * state.shrinkLeft) / 100) : 0;
    const rightPx = state.screenShrinkEnabled ? Math.round((res.width * state.shrinkRight) / 100) : 0;

    dash.style.top = `${topPx}px`;
    dash.style.bottom = `${botPx}px`;
    dash.style.left = `${leftPx}px`;
    dash.style.right = `${rightPx}px`;

    const cStyle = CORNER_STYLES[state.cornerStyle] || CORNER_STYLES[1];
    dash.className = `cp-dashboard dock-pos-${state.dockPosition} ${state.themeMode === 2 ? "theme-light" : ""} ${state.softGlass ? "soft-glass" : ""} ${state.showPaneHeaders ? "" : "headers-hidden"} ${state.autoFadeHeaders ? "headers-auto-fade" : ""}`;
    dash.style.setProperty("--pane-radius", `${cStyle.pane}px`);
    dash.style.setProperty("--pip-radius", `${cStyle.pip}px`);

    const dashW = res.width - leftPx - rightPx;
    const dashH = res.height - topPx - botPx;

    // Dock visibility
    const dock = document.getElementById("hbDock");
    const revealPill = document.getElementById("dockRevealPill");
    const dockVisible = state.showDockBar && (!state.autoHideDock || state.dockRevealed);
    dock.classList.toggle("hidden-dock", !dockVisible);
    dock.classList.toggle("solid", !state.dockTransparent);
    revealPill.classList.toggle("hidden", !(state.showDockBar && state.autoHideDock && !state.dockRevealed));

    // Dock content
    document.getElementById("dockSpeedWrap").classList.toggle("hidden", !state.showGPSSpeed);
    document.getElementById("dockSpeed").textContent = state.simSpeed;
    const lockBtn = document.getElementById("dockBtnLock");
    lockBtn.textContent = state.layoutLocked ? "🔒" : "🔓";
    lockBtn.classList.toggle("active-lock", state.layoutLocked);
    lockBtn.classList.toggle("hidden", !state.layoutLocked);

    // Compute workspace dimensions (matching floating inset Dock)
    let wsW = dashW;
    let wsH = dashH;
    if (dockVisible) {
      if (state.dockPosition === 1) wsH -= 54;
      else wsW -= 56;
    }

    const layout = computeLayout(wsW, wsH);
    const activeIds = new Set(layout.panes.map((_, idx) => state.paneApps[idx] || APPS[idx].id));
    const recentsEl = document.getElementById("dockRecents");
    recentsEl.innerHTML = "";
    state.paneApps.slice(0, 3).forEach((bid) => {
      const app = getApp(bid);
      const b = document.createElement("button");
      b.className = `dock-app-btn ${activeIds.has(bid) ? "is-open" : ""}`;
      b.style.setProperty("--app-bg", app.bg || "rgba(255,255,255,0.14)");
      b.title = `Mở nhanh ${app.name}`;
      b.innerHTML = `<span>${app.icon}</span><span class="dock-active-dot"></span>`;
      b.onclick = () => {
        if (state.paneApps[0] !== bid) {
          const prevMain = state.paneApps[0];
          const hitIdx = state.paneApps.indexOf(bid);
          if (hitIdx > 0) state.paneApps[hitIdx] = prevMain;
          state.paneApps[0] = bid;
          saveState();
          renderAll();
        }
        showHud(`Ô chính: ${app.name}`);
      };
      recentsEl.appendChild(b);
    });
    const workspaceEl = document.getElementById("hbWorkspace");
    workspaceEl.innerHTML = "";

    // Minimized state
    const restorePill = document.getElementById("restorePill");
    restorePill.classList.toggle("hidden", !state.minimized);
    if (state.minimized) {
      workspaceEl.innerHTML = `<div style="display:grid;place-items:center;height:100%;opacity:0.55;font-size:13px;">Đã thu nhỏ ${state.tweakName} về màn hình CarPlay gốc — nhấn nút nổi góc dưới để mở lại</div>`;
    } else {
      layout.panes.forEach((pane, index) => {
        const app = getApp(state.paneApps[index] || APPS[index].id);
        const paneEl = document.createElement("div");
        paneEl.className = `hb-pane ${pane.isPip ? "is-pip" : ""}`;
        paneEl.style.left = `${pane.x}px`;
        paneEl.style.top = `${pane.y}px`;
        paneEl.style.width = `${pane.w}px`;
        paneEl.style.height = `${pane.h}px`;

        const isExpandedReturn = (state.layoutMode === 0 && prevLayoutBeforeExpand !== null && index === 0);
        const canPromote = (!pane.isPip && layout.panes.length > 1 && index > 0);
        const headerHtml = `
          <div class="pane-header ${state.showPaneHeaders ? "" : "hidden"}">
            <div class="pane-title">
              <span class="pane-dot"></span>
              <span>${pane.isPip ? "PiP • " : ""}${app.name}</span>
            </div>
            <div class="pane-btns">
              ${canPromote ? `<button class="pane-mini-btn swap-btn" data-act="promote" data-idx="${index}" title="Đưa lên Ô Chính">⇅</button>` : ""}
              <button class="pane-mini-btn" data-act="pick" data-idx="${index}">Đổi</button>
              ${!pane.isPip ? `<button class="pane-mini-btn ${isExpandedReturn ? "expanded-btn" : ""}" data-act="full" data-idx="${index}" title="${isExpandedReturn ? "Trả về bố cục cũ" : "Phóng to toàn màn hình"}">${isExpandedReturn ? "⤡" : "⛶"}</button>` : `<button class="pane-mini-btn" data-act="swap">⇄</button>`}
            </div>
          </div>
        `;

        const pipToolbarHtml = pane.isPip ? `
          <div class="pip-toolbar">
            <button class="pip-tb-btn" data-act="swap" title="Đổi chỗ PiP ↔ Chính">⇄ Đổi</button>
            <button class="pip-tb-btn" data-act="pip-size" title="Đổi kích thước PiP">${PIP_SIZE_PRESETS[state.pipSizePreset].label}</button>
            <button class="pip-tb-btn" data-act="pip-corner" title="Xoay góc PiP">◰ Góc</button>
            <button class="pip-tb-btn" data-act="pick" data-idx="${index}" title="Đổi app PiP">App</button>
          </div>
        ` : "";

        paneEl.innerHTML = `${headerHtml}<div class="pane-body">${renderAppBody(app, pane)}${pipToolbarHtml}</div>`;

        paneEl.querySelectorAll("[data-act]").forEach((btn) => {
          btn.addEventListener("click", (ev) => {
            ev.stopPropagation();
            const act = btn.dataset.act;
            if (act === "pick") openAppPickerModal(Number(btn.dataset.idx));
            else if (act === "promote") {
              const pIdx = Number(btn.dataset.idx);
              if (pIdx > 0) {
                const targetBid = state.paneApps[pIdx];
                state.paneApps[pIdx] = state.paneApps[0];
                state.paneApps[0] = targetBid;
                saveState();
                renderAll();
                showHud(`⇄ Đã đưa ${getApp(targetBid).name} lên Ô Chính`);
              }
            } else if (act === "swap") swapMainAndPip();
            else if (act === "pip-size") {
              state.pipSizePreset = (state.pipSizePreset + 1) % 3;
              saveState();
              renderAll();
              showHud(`Cỡ PiP: ${PIP_SIZE_PRESETS[state.pipSizePreset].label}`);
            } else if (act === "pip-corner") {
              state.pipCorner = (state.pipCorner + 1) % 4;
              saveState();
              renderAll();
            } else if (act === "full") {
              const idx = Number(btn.dataset.idx);
              if (state.layoutMode === 0 && prevLayoutBeforeExpand !== null) {
                if (expandedFromIdx > 0) {
                  const t = state.paneApps[0];
                  state.paneApps[0] = state.paneApps[expandedFromIdx];
                  state.paneApps[expandedFromIdx] = t;
                }
                state.layoutMode = prevLayoutBeforeExpand;
                prevLayoutBeforeExpand = null;
                expandedFromIdx = -1;
                saveState();
                renderAll();
                showHud("⤡ Đã quay lại bố cục trước");
              } else {
                prevLayoutBeforeExpand = state.layoutMode;
                expandedFromIdx = idx;
                if (idx > 0) {
                  const t = state.paneApps[0];
                  state.paneApps[0] = state.paneApps[idx];
                  state.paneApps[idx] = t;
                }
                state.layoutMode = 0;
                saveState();
                renderAll();
                showHud("⤢ Phóng to • Chạm lại ⤡ để về 3 ô");
              }
            }
          });
        });

        paneEl.querySelectorAll("[data-media-cmd]").forEach((btn) => {
          btn.addEventListener("click", (ev) => {
            ev.stopPropagation();
            const cmd = btn.dataset.mediaCmd;
            if (cmd === "toggle") simMediaPlaying = !simMediaPlaying;
            else if (cmd === "next") simTrackIndex = (simTrackIndex + 1) % MEDIA_TRACKS.length;
            else if (cmd === "prev") simTrackIndex = (simTrackIndex - 1 + MEDIA_TRACKS.length) % MEDIA_TRACKS.length;
            const tr = MEDIA_TRACKS[simTrackIndex % MEDIA_TRACKS.length];
            renderCarPlayScreen();
            showHud(`${simMediaPlaying ? "▶" : "⏸"} ${tr.title}`);
          });
        });

        paneEl.addEventListener("pointerdown", () => {
          if (state.autoFadeHeaders && state.showPaneHeaders) {
            paneEl.classList.remove("auto-faded");
            paneEl.classList.add("header-awake");
            scheduleHeaderAutoFade();
          }
        });

        if (pane.isPip) {
          attachPipDrag(paneEl, wsW, wsH);
        }

        workspaceEl.appendChild(paneEl);
      });

      // Primary & Secondary Dividers
      if (layout.primaryDivider) {
        workspaceEl.appendChild(createDividerEl(layout.primaryDivider, "primary", layout));
      }
      if (layout.secondaryDivider) {
        workspaceEl.appendChild(createDividerEl(layout.secondaryDivider, "secondary", layout));
      }
      scheduleHeaderAutoFade();
    }

    // Ruler & Warnings
    const ruler = document.getElementById("rulerOverlay");
    ruler.classList.toggle("hidden", !state.showRuler);
    document.getElementById("rulerViewportLabel").textContent =
      `CarPlay: ${res.width}×${res.height} | WS: ${wsW}×${wsH}`;

    const acWarn = document.getElementById("rulerAcWarning");
    const bottomClearanceRisk = res.height < 600 && state.dockPosition === 1 && state.showDockBar && (!state.screenShrinkEnabled || state.shrinkBottom < 2);
    acWarn.classList.toggle("hidden", !bottomClearanceRisk);

    // Keyboard overlay
    const kb = document.getElementById("keyboardOverlay");
    kb.classList.toggle("hidden", !state.showKeyboard);
    kb.style.left = dockVisible && state.dockPosition === 0 ? "56px" : "0px";
    kb.style.right = dockVisible && state.dockPosition === 2 ? "56px" : "0px";
    kb.style.bottom = dockVisible && state.dockPosition === 1 ? "58px" : "8px";

    renderInspector(res, dashW, dashH, wsW, wsH, layout.panes);
  }

  function scheduleHeaderAutoFade() {
    clearTimeout(fadeTimer);
    document.querySelectorAll(".hb-pane").forEach((p) => p.classList.remove("auto-faded"));
    if (!state.autoFadeHeaders || !state.showPaneHeaders) return;
    fadeTimer = setTimeout(() => {
      document.querySelectorAll(".hb-pane:not(.is-pip)").forEach((p) => {
        p.classList.remove("header-awake");
        p.classList.add("auto-faded");
      });
    }, 2800);
  }

  function createDividerEl(div, which, layout) {
    const el = document.createElement("div");
    el.className = `hb-divider ${div.orientation} ${state.layoutLocked ? "locked" : ""}`;
    el.style.left = `${div.x}px`;
    el.style.top = `${div.y}px`;
    el.style.width = `${div.w}px`;
    el.style.height = `${div.h}px`;
    el.innerHTML = `<div class="hb-divider-bar"></div>`;

    el.addEventListener("pointerdown", (e) => {
      if (state.layoutLocked) return;
      e.preventDefault();
      el.setPointerCapture(e.pointerId);
      el.classList.add("dragging");
      document.querySelectorAll(".hb-pane").forEach((p) => p.classList.add("no-anim"));
      const startX = e.clientX;
      const startY = e.clientY;
      const initPrimary = state.primarySplitRatio;
      const initSecondary = state.secondarySplitRatio;

      const onMove = (ev) => {
        const scale = getCurrentZoomScale();
        const dx = (ev.clientX - startX) / scale;
        const dy = (ev.clientY - startY) / scale;

        if (which === "primary") {
          if (state.layoutMode === 2 || state.layoutMode === 4) {
            state.primarySplitRatio = clamp(initPrimary + dy / layout.innerH, 0.25, 0.78);
          } else {
            state.primarySplitRatio = clamp(initPrimary + dx / layout.innerW, 0.25, 0.78);
          }
        } else if (state.layoutMode === 3) {
          state.secondarySplitRatio = clamp(initSecondary + dy / layout.innerH, 0.25, 0.75);
        } else if (state.layoutMode === 4) {
          state.secondarySplitRatio = clamp(initSecondary + dx / layout.innerW, 0.25, 0.75);
        }
        renderCarPlayScreen();
        document.querySelectorAll(".hb-pane").forEach((p) => p.classList.add("no-anim"));
        renderInspectorOnlyHint();
      };

      const onUp = () => {
        el.classList.remove("dragging");
        saveState();
        renderAll();
        renderExportPreview();
        el.removeEventListener("pointermove", onMove);
        el.removeEventListener("pointerup", onUp);
      };

      el.addEventListener("pointermove", onMove);
      el.addEventListener("pointerup", onUp);
    });

    el.addEventListener("dblclick", () => {
      if (state.layoutLocked) return;
      if (which === "primary") {
        state.primarySplitRatio = getLayoutModeSpec(state.layoutMode).defaultPrimary;
      } else {
        state.secondarySplitRatio = 0.5;
      }
      saveState();
      renderAll();
      showHud("Đã reset tỉ lệ chia mặc định");
    });

    return el;
  }

  function attachPipDrag(pipEl, wsW, wsH) {
    pipEl.addEventListener("pointerdown", (e) => {
      if (state.layoutLocked || e.target.closest("button")) return;
      e.preventDefault();
      pipEl.setPointerCapture(e.pointerId);
      pipEl.classList.add("no-anim", "dragging");
      const startX = e.clientX;
      const startY = e.clientY;
      const origLeft = parseFloat(pipEl.style.left);
      const origTop = parseFloat(pipEl.style.top);
      const pipW = pipEl.offsetWidth;
      const pipH = pipEl.offsetHeight;

      const onMove = (ev) => {
        const scale = getCurrentZoomScale();
        const nx = clamp(origLeft + (ev.clientX - startX) / scale, 8, wsW - pipW - 8);
        const ny = clamp(origTop + (ev.clientY - startY) / scale, 8, wsH - pipH - 8);
        pipEl.style.left = `${nx}px`;
        pipEl.style.top = `${ny}px`;
      };

      const onUp = () => {
        pipEl.classList.remove("no-anim", "dragging");
        const cx = parseFloat(pipEl.style.left) + pipW / 2;
        const cy = parseFloat(pipEl.style.top) + pipH / 2;
        const isRight = cx >= wsW / 2 ? 1 : 0;
        const isBottom = cy >= wsH / 2 ? 2 : 0;
        state.pipCorner = isBottom + isRight;
        saveState();
        renderAll();
        pipEl.removeEventListener("pointermove", onMove);
        pipEl.removeEventListener("pointerup", onUp);
      };

      pipEl.addEventListener("pointermove", onMove);
      pipEl.addEventListener("pointerup", onUp);
    });
  }

  function getCurrentZoomScale() {
    const t = document.getElementById("consoleScaleWrapper").style.transform;
    const m = t.match(/scale\(([\d.]+)\)/);
    return m ? parseFloat(m[1]) : 1;
  }

  function applyDrivingPreset() {
    prevLayoutBeforeExpand = null;
    expandedFromIdx = -1;
    state.layoutMode = 4;
    state.primarySplitRatio = getLayoutModeSpec(4).defaultPrimary;
    state.secondarySplitRatio = 0.5;
    state.paneApps = ["com.google.Maps", "com.google.ios.youtube", "com.hobang.clockwidget"];
    saveState();
    renderAll();
    showHud("🚗 Chế độ Lái xe: Google Maps + Video + Đồng hồ S-Class");
  }

  function applyEntertainmentPreset() {
    prevLayoutBeforeExpand = null;
    expandedFromIdx = -1;
    state.layoutMode = 6;
    state.primarySplitRatio = 1.0;
    state.paneApps[0] = "com.google.ios.youtube";
    state.paneApps[1] = "com.google.Maps";
    saveState();
    renderAll();
    showHud("🎬 Giải trí: Video lớn + Google Maps PiP 16:9");
  }

  function swapMainAndPip() {
    const tmp = state.paneApps[0];
    state.paneApps[0] = state.paneApps[1];
    state.paneApps[1] = tmp;
    saveState();
    renderAll();
    showHud("Đã đổi chỗ Chính ↔ PiP");
  }

  function openAppPickerModal(paneIndex) {
    const backdrop = document.getElementById("cpModalBackdrop");
    const modal = document.getElementById("cpModal");
    backdrop.classList.remove("hidden");

    const currentBid = state.paneApps[paneIndex];
    modal.innerHTML = `
      <div class="cp-modal-header">
        <strong>Chọn ứng dụng cho Ô ${paneIndex + 1}</strong>
        <button class="pane-mini-btn" id="btnCloseModal">Đóng ✕</button>
      </div>
      <div class="cp-modal-grid">
        ${APPS.map((a) => `
          <button class="cp-modal-item ${a.id === currentBid ? "selected" : ""}" data-bid="${a.id}">
            <div style="font-size:20px;margin-bottom:4px">${a.icon}</div>
            <div>${a.name}</div>
          </button>
        `).join("")}
      </div>
    `;

    modal.querySelector("#btnCloseModal").onclick = () => backdrop.classList.add("hidden");
    modal.querySelectorAll("[data-bid]").forEach((b) => {
      b.onclick = () => {
        state.paneApps[paneIndex] = b.dataset.bid;
        backdrop.classList.add("hidden");
        saveState();
        renderAll();
      };
    });
  }

  function layoutMiniDiagramSvg(modeId) {
    const stroke = "rgba(148,163,184,0.45)";
    const fillA = "rgba(56,189,248,0.28)";
    const fillB = "rgba(255,255,255,0.14)";
    if (modeId === 0) {
      return `<svg width="46" height="26" viewBox="0 0 46 26"><rect x="1" y="1" width="44" height="24" rx="6" fill="${fillA}" stroke="${stroke}"/></svg>`;
    }
    if (modeId === 1) {
      return `<svg width="46" height="26" viewBox="0 0 46 26"><rect x="1" y="1" width="23" height="24" rx="5" fill="${fillA}" stroke="${stroke}"/><rect x="27" y="1" width="18" height="24" rx="5" fill="${fillB}" stroke="${stroke}"/></svg>`;
    }
    if (modeId === 2) {
      return `<svg width="46" height="26" viewBox="0 0 46 26"><rect x="1" y="1" width="44" height="12" rx="4" fill="${fillA}" stroke="${stroke}"/><rect x="1" y="15" width="44" height="10" rx="4" fill="${fillB}" stroke="${stroke}"/></svg>`;
    }
    if (modeId === 3) {
      return `<svg width="46" height="26" viewBox="0 0 46 26"><rect x="1" y="1" width="23" height="24" rx="5" fill="${fillA}" stroke="${stroke}"/><rect x="27" y="1" width="18" height="10.5" rx="4" fill="${fillB}" stroke="${stroke}"/><rect x="27" y="14.5" width="18" height="10.5" rx="4" fill="${fillB}" stroke="${stroke}"/></svg>`;
    }
    if (modeId === 4) {
      return `<svg width="46" height="26" viewBox="0 0 46 26"><rect x="1" y="1" width="44" height="12" rx="4" fill="${fillA}" stroke="${stroke}"/><rect x="1" y="15" width="21" height="10" rx="4" fill="${fillB}" stroke="${stroke}"/><rect x="24" y="15" width="21" height="10" rx="4" fill="${fillB}" stroke="${stroke}"/></svg>`;
    }
    return `<svg width="46" height="26" viewBox="0 0 46 26"><rect x="1" y="1" width="44" height="24" rx="6" fill="${fillA}" stroke="${stroke}"/><rect x="25" y="11" width="17" height="12" rx="4" fill="rgba(56,189,248,0.65)" stroke="#fff" stroke-width="0.9"/></svg>`;
  }

  function openLayoutModal() {
    const backdrop = document.getElementById("cpModalBackdrop");
    const modal = document.getElementById("cpModal");
    backdrop.classList.remove("hidden");

    modal.innerHTML = `
      <div class="cp-modal-header">
        <strong>LuxACarPlay • Bố cục 3 ô &amp; PiP</strong>
        <button class="pane-mini-btn" id="btnCloseModal">Đóng ✕</button>
      </div>
      <div class="btn-row" style="margin-bottom:10px">
        <button class="action-btn primary" id="cpModalDriveBtn">🚗 Chế độ Lái xe (3 ô)</button>
        <button class="action-btn" id="cpModalEntBtn">🎬 Giải trí (PiP 16:9)</button>
      </div>
      <div class="cp-modal-grid">
        ${LAYOUT_MODES.map((m) => `
          <button class="cp-modal-item ${m.id === state.layoutMode ? "selected" : ""}" data-mode="${m.id}">
            ${layoutMiniDiagramSvg(m.id)}
            <div style="font-weight:700">${m.name}</div>
            <div style="font-size:10px;opacity:0.72">${m.desc}</div>
          </button>
        `).join("")}
      </div>
    `;

    modal.querySelector("#btnCloseModal").onclick = () => backdrop.classList.add("hidden");
    modal.querySelector("#cpModalDriveBtn").onclick = () => { backdrop.classList.add("hidden"); applyDrivingPreset(); };
    modal.querySelector("#cpModalEntBtn").onclick = () => { backdrop.classList.add("hidden"); applyEntertainmentPreset(); };
    modal.querySelectorAll("[data-mode]").forEach((b) => {
      b.onclick = () => {
        prevLayoutBeforeExpand = null;
        expandedFromIdx = -1;
        state.layoutMode = Number(b.dataset.mode);
        state.primarySplitRatio = getLayoutModeSpec(state.layoutMode).defaultPrimary;
        state.secondarySplitRatio = 0.5;
        backdrop.classList.add("hidden");
        saveState();
        renderAll();
      };
    });
  }

  function renderStudioControls() {
    // Layout mode grid
    const grid = document.getElementById("layoutModeGrid");
    grid.innerHTML = LAYOUT_MODES.map((m) => `
      <button class="layout-card-btn ${m.id === state.layoutMode ? "active" : ""}" data-lmode="${m.id}">
        <strong>${m.name}</strong>
        <span>${m.desc}</span>
      </button>
    `).join("");
    grid.querySelectorAll("[data-lmode]").forEach((btn) => {
      btn.onclick = () => {
        prevLayoutBeforeExpand = null;
        expandedFromIdx = -1;
        state.layoutMode = Number(btn.dataset.lmode);
        state.primarySplitRatio = getLayoutModeSpec(state.layoutMode).defaultPrimary;
        state.secondarySplitRatio = 0.5;
        saveState();
        renderAll();
      };
    });

    // PiP Card visibility
    document.getElementById("pipControlCard").classList.toggle("hidden", state.layoutMode !== 6);
    document.querySelectorAll("#pipCornerSeg button").forEach((b) => {
      b.classList.toggle("active", Number(b.dataset.corner) === state.pipCorner);
    });
    document.querySelectorAll("#pipSizeSeg button").forEach((b) => {
      b.classList.toggle("active", Number(b.dataset.size) === state.pipSizePreset);
    });

    // Pane assignments
    const paneCount = getLayoutModeSpec(state.layoutMode).panes;
    const assignList = document.getElementById("paneAssignList");
    assignList.innerHTML = "";
    for (let i = 0; i < paneCount; i++) {
      const label = state.layoutMode === 6 && i === 1 ? "Ô 2 (Cửa sổ PiP)" : `Ô ${i + 1}`;
      const row = document.createElement("div");
      row.className = "pane-assign-item";
      row.innerHTML = `
        <strong>${label}</strong>
        <select data-pidx="${i}">
          ${APPS.map((a) => `<option value="${a.id}" ${a.id === state.paneApps[i] ? "selected" : ""}>${a.icon} ${a.name}</option>`).join("")}
        </select>
      `;
      row.querySelector("select").onchange = (e) => {
        state.paneApps[i] = e.target.value;
        saveState();
        renderAll();
      };
      assignList.appendChild(row);
    }

    // Checkboxes & Segmented buttons
    document.getElementById("chkKeepNative").checked = state.keepNativeAppLayout;
    document.getElementById("chkPaneHeaders").checked = state.showPaneHeaders;
    document.getElementById("chkAutoFadeHeaders").checked = state.autoFadeHeaders;
    document.getElementById("chkLayoutLocked").checked = state.layoutLocked;
    document.getElementById("chkSoftGlass").checked = state.softGlass;
    document.querySelectorAll("#cornerStyleSeg button").forEach((b) => b.classList.toggle("active", Number(b.dataset.cornerStyle) === state.cornerStyle));

    document.getElementById("selCarResolution").value = state.carResolution;
    document.querySelectorAll("#themeModeSeg button").forEach((b) => b.classList.toggle("active", Number(b.dataset.theme) === state.themeMode));
    document.querySelectorAll("#uiScaleSeg button").forEach((b) => b.classList.toggle("active", Number(b.dataset.uiscale) === state.uiScaleSize));
    document.querySelectorAll("#dockPosSeg button").forEach((b) => b.classList.toggle("active", Number(b.dataset.dock) === state.dockPosition));

    document.getElementById("chkShowDock").checked = state.showDockBar;
    document.getElementById("chkDockTransparent").checked = state.dockTransparent;
    document.getElementById("chkAutoHideDock").checked = state.autoHideDock;
    document.getElementById("chkShowGPS").checked = state.showGPSSpeed;
    document.getElementById("rngSimSpeed").value = state.simSpeed;
    document.getElementById("lblSimSpeed").textContent = `${state.simSpeed} km/h`;

    document.getElementById("chkShrinkEnabled").checked = state.screenShrinkEnabled;
    document.getElementById("rngShrinkTop").value = state.shrinkTop;
    document.getElementById("rngShrinkBottom").value = state.shrinkBottom;
    document.getElementById("rngShrinkLeft").value = state.shrinkLeft;
    document.getElementById("rngShrinkRight").value = state.shrinkRight;
    document.getElementById("valShrinkTop").textContent = `${state.shrinkTop}%`;
    document.getElementById("valShrinkBottom").textContent = `${state.shrinkBottom}%`;
    document.getElementById("valShrinkLeft").textContent = `${state.shrinkLeft}%`;
    document.getElementById("valShrinkRight").textContent = `${state.shrinkRight}%`;

    document.getElementById("btnToggleKeyboard").classList.toggle("active", state.showKeyboard);
    document.getElementById("btnToggleRuler").classList.toggle("active", state.showRuler);

    document.getElementById("inpTweakName").value = state.tweakName;
    document.getElementById("inpPackageId").value = state.packageId;
    document.getElementById("inpAuthorName").value = state.authorName;
    document.getElementById("inpVersion").value = state.version;
  }

  function renderInspector(res, dashW, dashH, wsW, wsH, panes) {
    const rows = panes.map((p, i) => {
      const app = getApp(state.paneApps[i] || APPS[0].id);
      const dispW = p.logicalW || p.w;
      const dispH = p.logicalH || p.h;
      const ratio = (dispW / Math.max(1, dispH)).toFixed(2);
      const vf = computeSceneVirtualFrame(dispW, dispH);
      const scaleTag = state.keepNativeAppLayout
        ? `1.00×`
        : `${vf.effScale.toFixed(2)}× (${vf.vw}×${vf.vh})`;
      return `<tr>
        <td>${p.isPip ? "PiP" : `Ô ${i + 1}`}</td>
        <td>${app.name}</td>
        <td>${dispW} × ${dispH} px</td>
        <td>${ratio}:1 • ${scaleTag}</td>
      </tr>`;
    }).join("");

    document.getElementById("geometryTableWrap").innerHTML = `
      <table class="geo-table">
        <thead><tr><th>Vùng</th><th>App</th><th>Kích thước</th><th>Tỉ lệ • FBScene</th></tr></thead>
        <tbody>
          <tr><td>CarPlay Slot</td><td>Lux A2.0</td><td>${res.width} × ${res.height} px</td><td>${(res.width / res.height).toFixed(2)}:1</td></tr>
          <tr><td>Workspace</td><td>Sau Dock/Shrink</td><td>${wsW} × ${wsH} px</td><td>${(wsW / wsH).toFixed(2)}:1</td></tr>
          ${rows}
        </tbody>
      </table>
    `;

    const warnings = [];
    panes.forEach((p, i) => {
      if (!p.isPip && p.w < 200) {
        warnings.push(`Ô ${i + 1} hơi hẹp (${p.w}px) — khi chạy trên màn 10.4" có thể khó bấm chữ nhỏ.`);
      }
      if (!p.isPip && p.h < 180) {
        warnings.push(`Ô ${i + 1} chiều cao thấp (${p.h}px) — cân nhắc tắt thanh tiêu đề ô hoặc đổi Dock sang cạnh trái.`);
      }
    });
    if (state.dockPosition === 1 && state.showDockBar && res.height < 600) {
      warnings.push(`Dock đang ở cạnh dưới trên khung 16:9: chiếm 54px chiều cao và nằm sát cụm điều hòa — khuyên dùng Dock Trái cho màn 16:9.`);
    }

    document.getElementById("geometryWarnings").innerHTML = warnings.length
      ? warnings.map((w) => `<div class="warn-box">⚠ ${w}</div>`).join("")
      : `<div class="ok-box">✓ Tỉ lệ các ô rất cân đối cho màn hình CarPlay ${res.width}×${res.height} trên VinFast Lux A2.0.</div>`;
  }

  function renderInspectorOnlyHint() {
    renderExportPreview();
  }

  function buildPrefsJSON() {
    return {
      enabled: true,
      autoLaunchOnCarPlay: true,
      layoutMode: state.layoutMode,
      primarySplitRatio: Number(state.primarySplitRatio.toFixed(3)),
      secondarySplitRatio: Number(state.secondarySplitRatio.toFixed(3)),
      pipCorner: state.pipCorner,
      pipSizePreset: state.pipSizePreset,
      paneApps: state.paneApps.slice(0, 3),
      keepNativeAppLayout: state.keepNativeAppLayout,
      showPaneHeaders: state.showPaneHeaders,
      autoFadeHeaders: state.autoFadeHeaders,
      layoutLocked: state.layoutLocked,
      cornerStyle: state.cornerStyle,
      softGlassUI: state.softGlass,
      themeMode: state.themeMode,
      uiScaleSize: state.uiScaleSize,
      showDockBar: state.showDockBar,
      dockPosition: state.dockPosition,
      dockTransparent: state.dockTransparent,
      autoHideDock: state.autoHideDock,
      showGPSSpeed: state.showGPSSpeed,
      screenShrinkEnabled: state.screenShrinkEnabled,
      screenShrinkTopPct: state.shrinkTop,
      screenShrinkBottomPct: state.shrinkBottom,
      screenShrinkLeftPct: state.shrinkLeft,
      screenShrinkRightPct: state.shrinkRight
    };
  }

  function buildHBConfigSnippet() {
    return `// Paste vào tweak/src/HBConfig.h\n` +
      `#define HB_TWEAK_NAME        @"${state.tweakName}"\n` +
      `#define HB_PACKAGE_ID        @"${state.packageId}"\n` +
      `#define HB_AUTHOR_NAME       @"${state.authorName}"\n` +
      `#define HB_VERSION_STRING    @"${state.version}"\n\n` +
      `#define HB_DEFAULT_LAYOUT    ${state.layoutMode}\n` +
      `#define HB_DEFAULT_RATIO_1   ${state.primarySplitRatio.toFixed(3)}\n` +
      `#define HB_DEFAULT_RATIO_2   ${state.secondarySplitRatio.toFixed(3)}\n` +
      `#define HB_DEFAULT_PIP_CORNER ${state.pipCorner}\n` +
      `#define HB_DEFAULT_PIP_SIZE  ${state.pipSizePreset}\n` +
      `#define HB_DEFAULT_DOCK_POS  ${state.dockPosition}\n` +
      `#define HB_PANE_CORNER_RADIUS ${(CORNER_STYLES[state.cornerStyle] || CORNER_STYLES[1]).pane}.0\n` +
      `#define HB_PIP_CORNER_RADIUS  ${(CORNER_STYLES[state.cornerStyle] || CORNER_STYLES[1]).pip}.0\n` +
      `#define HB_SHRINK_BOTTOM_PCT ${state.shrinkBottom}`;
  }

  function renderExportPreview() {
    document.getElementById("exportPreview").textContent = JSON.stringify(buildPrefsJSON(), null, 2);
  }

  function renderClimatePanel() {
    const fmtTemp = (v) => (v <= 16.0 ? "Thấp" : `${Math.round(v)}°C`);
    document.getElementById("acTempLeft").textContent = fmtTemp(state.acLeftTemp);
    document.getElementById("acTempRight").textContent = fmtTemp(state.acRightTemp);
    const bars = document.getElementById("acFanBars");
    bars.innerHTML = "";
    for (let i = 1; i <= 7; i++) {
      const seg = document.createElement("div");
      seg.className = `fan-seg ${i <= state.acFan ? "on" : ""}`;
      bars.appendChild(seg);
    }
  }

  function updateClock() {
    const now = new Date();
    const h24 = now.getHours();
    const h12 = h24 % 12 || 12;
    const mm = String(now.getMinutes()).padStart(2, "0");
    document.getElementById("vfTopClock").textContent = `${String(h12).padStart(2, "0")}:${mm}`;
    document.getElementById("vfTopAmPm").textContent = h24 >= 12 ? "Giờ chiều" : "Giờ sáng";
    const dockClock = document.getElementById("dockClock");
    if (dockClock) dockClock.textContent = `${String(h24).padStart(2, "0")}:${mm}`;
  }

  function renderAll() {
    renderStudioControls();
    renderCarPlayScreen();
    renderClimatePanel();
    renderExportPreview();
    applyZoom();
  }

  function bindEvents() {
    window.addEventListener("resize", applyZoom);

    document.querySelectorAll(".zoom-group .chip-btn").forEach((b) => {
      b.onclick = () => {
        state.zoomMode = b.dataset.zoom;
        saveState();
        applyZoom();
      };
    });

    document.getElementById("btnToggleKeyboard").onclick = () => {
      state.showKeyboard = !state.showKeyboard;
      saveState();
      renderAll();
    };
    document.getElementById("btnCloseKeyboard").onclick = () => {
      state.showKeyboard = false;
      saveState();
      renderAll();
    };

    document.getElementById("btnToggleRuler").onclick = () => {
      state.showRuler = !state.showRuler;
      saveState();
      renderAll();
    };

    document.getElementById("btnResetAll").onclick = () => {
      state = { ...DEFAULT_STATE };
      saveState();
      renderAll();
      showHud("Đã khôi phục mặc định Lux A2.0");
    };

    // Tabs
    document.querySelectorAll(".tab-btn").forEach((t) => {
      t.onclick = () => {
        document.querySelectorAll(".tab-btn").forEach((x) => x.classList.remove("active"));
        document.querySelectorAll(".tab-content").forEach((x) => x.classList.remove("active"));
        t.classList.add("active");
        document.getElementById(`tab-${t.dataset.tab}`).classList.add("active");
      };
    });

    // Dock buttons inside CarPlay
    document.getElementById("dockBtnLayout").onclick = openLayoutModal;
    document.getElementById("dockBtnApps").onclick = () => openAppPickerModal(0);
    document.getElementById("dockBtnLock").onclick = () => {
      state.layoutLocked = !state.layoutLocked;
      saveState();
      renderAll();
      showHud(state.layoutLocked ? "Đã khóa bố cục" : "Đã mở khóa bố cục");
    };
    document.getElementById("dockBtnHome").onclick = () => {
      state.minimized = true;
      saveState();
      renderAll();
    };
    document.getElementById("restorePill").onclick = () => {
      state.minimized = false;
      saveState();
      renderAll();
    };
    document.getElementById("dockRevealPill").onclick = () => {
      state.dockRevealed = true;
      renderAll();
    };

    // PiP controls
    document.querySelectorAll("#pipCornerSeg button").forEach((b) => {
      b.onclick = () => {
        state.pipCorner = Number(b.dataset.corner);
        saveState();
        renderAll();
      };
    });
    document.querySelectorAll("#pipSizeSeg button").forEach((b) => {
      b.onclick = () => {
        state.pipSizePreset = Number(b.dataset.size);
        saveState();
        renderAll();
      };
    });
    document.getElementById("btnPresetDrive").onclick = applyDrivingPreset;
    document.getElementById("btnPresetEnt").onclick = applyEntertainmentPreset;
    document.getElementById("btnSwapPip").onclick = swapMainAndPip;
    document.getElementById("btnResetSplit").onclick = () => {
      state.primarySplitRatio = getLayoutModeSpec(state.layoutMode).defaultPrimary;
      state.secondarySplitRatio = 0.5;
      saveState();
      renderAll();
    };

    // Toggles
    const bindChk = (id, key, onChangeExtra) => {
      document.getElementById(id).onchange = (e) => {
        state[key] = e.target.checked;
        if (onChangeExtra) onChangeExtra(e.target.checked);
        saveState();
        renderAll();
      };
    };
    bindChk("chkKeepNative", "keepNativeAppLayout");
    bindChk("chkPaneHeaders", "showPaneHeaders");
    bindChk("chkAutoFadeHeaders", "autoFadeHeaders");
    bindChk("chkLayoutLocked", "layoutLocked");
    bindChk("chkSoftGlass", "softGlass");
    document.querySelectorAll("#cornerStyleSeg button").forEach((b) => {
      b.onclick = () => {
        state.cornerStyle = Number(b.dataset.cornerStyle);
        saveState();
        renderAll();
      };
    });
    bindChk("chkShowDock", "showDockBar");
    bindChk("chkDockTransparent", "dockTransparent");
    bindChk("chkAutoHideDock", "autoHideDock", (v) => { state.dockRevealed = !v; });
    bindChk("chkShowGPS", "showGPSSpeed");
    bindChk("chkShrinkEnabled", "screenShrinkEnabled");

    document.getElementById("selCarResolution").onchange = (e) => {
      state.carResolution = e.target.value;
      saveState();
      renderAll();
    };
    document.querySelectorAll("#themeModeSeg button").forEach((b) => {
      b.onclick = () => {
        state.themeMode = Number(b.dataset.theme);
        saveState();
        renderAll();
      };
    });
    document.querySelectorAll("#uiScaleSeg button").forEach((b) => {
      b.onclick = () => {
        state.uiScaleSize = Number(b.dataset.uiscale);
        saveState();
        renderAll();
      };
    });
    document.querySelectorAll("#dockPosSeg button").forEach((b) => {
      b.onclick = () => {
        state.dockPosition = Number(b.dataset.dock);
        saveState();
        renderAll();
      };
    });

    document.getElementById("rngSimSpeed").oninput = (e) => {
      state.simSpeed = Number(e.target.value);
      saveState();
      renderAll();
    };

    [
      ["rngShrinkTop", "shrinkTop"],
      ["rngShrinkBottom", "shrinkBottom"],
      ["rngShrinkLeft", "shrinkLeft"],
      ["rngShrinkRight", "shrinkRight"]
    ].forEach(([id, key]) => {
      document.getElementById(id).oninput = (e) => {
        state[key] = Number(e.target.value);
        state.screenShrinkEnabled = true;
        saveState();
        renderAll();
      };
    });

    // Authentic Lux A2.0 Climate Strip + Physical Button Interactions
    document.getElementById("btnTempLeftDown").onclick = () => {
      state.acLeftTemp = clamp(state.acLeftTemp - 1, 16, 30);
      saveState(); renderClimatePanel();
    };
    document.getElementById("btnTempLeftUp").onclick = () => {
      state.acLeftTemp = clamp(state.acLeftTemp + 1, 16, 30);
      saveState(); renderClimatePanel();
    };
    document.getElementById("btnTempRightDown").onclick = () => {
      state.acRightTemp = clamp(state.acRightTemp - 1, 16, 30);
      saveState(); renderClimatePanel();
    };
    document.getElementById("btnTempRightUp").onclick = () => {
      state.acRightTemp = clamp(state.acRightTemp + 1, 16, 30);
      saveState(); renderClimatePanel();
    };
    document.getElementById("btnCycleFan").onclick = () => {
      state.acFan = (state.acFan % 7) + 1;
      saveState(); renderClimatePanel();
    };
    ["btnRecirc", "btnAcToggle", "btnAutoAc"].forEach((id) => {
      document.getElementById(id).onclick = (e) => e.currentTarget.classList.toggle("active");
    });

    // Personalize inputs
    [
      ["inpTweakName", "tweakName"],
      ["inpPackageId", "packageId"],
      ["inpAuthorName", "authorName"],
      ["inpVersion", "version"]
    ].forEach(([id, key]) => {
      document.getElementById(id).oninput = (e) => {
        state[key] = e.target.value.trim() || DEFAULT_STATE[key];
        saveState();
        renderCarPlayScreen();
        renderExportPreview();
      };
    });

    // Copy buttons
    document.getElementById("btnCopyPrefsJson").onclick = async () => {
      const txt = JSON.stringify(buildPrefsJSON(), null, 2);
      document.getElementById("exportPreview").textContent = txt;
      try { await navigator.clipboard.writeText(txt); } catch (_) {}
      showHud("Đã copy JSON Preferences!");
    };
    document.getElementById("btnCopyObjcConsts").onclick = async () => {
      const txt = buildHBConfigSnippet();
      document.getElementById("exportPreview").textContent = txt;
      try { await navigator.clipboard.writeText(txt); } catch (_) {}
      showHud("Đã copy hằng số HBConfig.h!");
    };
  }

  function tickAnalogClocks() {
    const now = new Date();
    const s = now.getSeconds() + now.getMilliseconds() / 1000;
    const m = now.getMinutes() + s / 60;
    const h = (now.getHours() % 12) + m / 60;
    const hr24 = now.getHours() + m / 60;
    const subMin30 = m % 30;
    document.querySelectorAll(".sim-clock-svg").forEach((el) => {
      const hh = el.querySelector(".sim-hand-hour");
      const mm = el.querySelector(".sim-hand-min");
      const ss = el.querySelector(".sim-hand-sec");
      const sl = el.querySelector(".sim-sub-left");
      const sr = el.querySelector(".sim-sub-right");
      if (hh) hh.setAttribute("transform", `rotate(${(h * 30).toFixed(2)} 120 120)`);
      if (mm) mm.setAttribute("transform", `rotate(${(m * 6).toFixed(2)} 120 120)`);
      if (ss) ss.setAttribute("transform", `rotate(${(s * 6).toFixed(2)} 120 120)`);
      if (sl) sl.setAttribute("transform", `rotate(${(subMin30 * 12).toFixed(2)} 80 120)`);
      if (sr) sr.setAttribute("transform", `rotate(${(hr24 * 15).toFixed(2)} 160 120)`);
    });
    requestAnimationFrame(tickAnalogClocks);
  }

  updateClock();
  setInterval(updateClock, 15000);
  bindEvents();
  renderAll();
  requestAnimationFrame(tickAnalogClocks);
  showHud("Xin chào Louhoang288 • Chúc bạn lái xe an toàn");
})();
