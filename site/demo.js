// The notch at the top of the page. It opens the VoidBar panel at its real size,
// rebuilt from the SwiftUI views, with invented sessions, files and numbers.
(() => {
  "use strict";
  const screen = document.body, root = document.querySelector("[data-demo]");
  if (!root) return;
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const now = () => Date.now();
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
  const clock = (sec) => `${Math.floor(sec / 60)}:${String(Math.floor(sec % 60)).padStart(2, "0")}`;

  /* ---------- Icons, drawn for this page ---------- */
  const P = {
    home: '<rect class="f" x="2" y="2" width="5.2" height="5.2" rx="1.2"/><rect class="f" x="8.8" y="2" width="5.2" height="5.2" rx="1.2"/><rect class="f" x="2" y="8.8" width="5.2" height="5.2" rx="1.2"/><rect class="f" x="8.8" y="8.8" width="5.2" height="5.2" rx="1.2"/>',
    music: '<path d="M6 12V3.5l6-1.3v8.3"/><circle class="f" cx="4.4" cy="12" r="2"/><circle class="f" cx="10.4" cy="10.7" r="2"/>',
    sound: '<path d="M3.5 2v12M8 2v12M12.5 2v12"/><circle cx="3.5" cy="10" r="1.5" fill="#0E0F12"/><circle cx="8" cy="5.5" r="1.5" fill="#0E0F12"/><circle cx="12.5" cy="9" r="1.5" fill="#0E0F12"/>',
    calendar: '<rect x="2" y="3" width="12" height="11" rx="2"/><path d="M2 6.500h12M5 9.500h.01M8 9.500h.01M11 9.500h.01"/>',
    timer: '<path d="M8 2.500a5.75 5.75 0 1 1-4.3 1.900M8 8.2 5.2 5.2"/>',
    tasks: '<circle cx="8" cy="8" r="6"/><path d="m5.4 8.2 1.9 1.9 3.4-4"/>',
    usage: '<path d="M4 12.800a6 6 0 1 1 8 0M8 9l2.6-3"/><circle class="f" cx="8" cy="9.2" r="1.3"/>',
    agents: '<circle cx="3.5" cy="4" r="1.7"/><circle cx="12.5" cy="4" r="1.7"/><circle cx="8" cy="12.3" r="1.7"/><path d="M5.4 4h5.200M4.4 5.7 7 10.700M11.6 5.7 9 10.7"/>',
    shelf: '<path d="M2 9.2 4 3.500h8l2 5.700V13H2zM2 9.200h3.500L6.5 11h3l1-1.800H14"/>',
    clipboard: '<rect x="3" y="3" width="10" height="11.2" rx="1.8"/><path d="M6 1.800h4v2.400H6zM5.7 7.500h4.600M5.7 10h4.6"/>',
    snippets: '<path d="M5.5 2h5l-.7 4.8 2.2 2H4l2.2-2zM8 9v5.2"/>',
    translate: '<path d="M2 4h7M5.5 2.300V4M7.8 4C7 7 5 8.7 2.4 9.700M3.6 6.300c1 1.7 2.3 2.7 4 3.300M8 14l3-7.500L14 14M9 11.700h4"/>',
    notes: '<rect x="2.5" y="2.5" width="11" height="11" rx="2"/><path d="M2.5 5.500h11M5.5 8.500h5M5.5 11h3"/>',
    teleprompter: '<path d="M5 3.500h9M5 8h9M5 12.500h9"/><path class="f" d="m1.5 2 2 1.5-2 1.500z"/>',
    monitor: '<rect x="4" y="4" width="8" height="8" rx="1.5"/><path d="M6.5 1.800V4M9.5 1.800V4M6.5 12v2.200M9.5 12v2.200M1.8 6.500H4M1.8 9.500H4M12 6.500h2.200M12 9.500h2.2"/>',
    weather: '<path d="M4.7 13a2.7 2.7 0 0 1 .2-5.4 3.7 3.7 0 0 1 7-.2A2.8 2.8 0 0 1 11.5 13zM4 5.500a2.6 2.6 0 0 1 3.3-2.600M3 1.500l.7.900M1 5h1"/>',
    hand: '<path class="f" d="M5 8V4a.9.9 0 0 1 1.8 0v3h.4V2.600a.9.9 0 0 1 1.8 0V7h.4V3.400a.9.9 0 0 1 1.8 0V8h.4V5.300a.9.9 0 0 1 1.7 0V10a4.6 4.6 0 0 1-8.6 2.300L2.6 9.300c-.5-1 .8-1.7 1.5-.9z"/>',
    bolt: '<path class="f" d="M9.5 1.5 3.5 9h4l-1 5.5 6-7.500h-4z"/>',
    speaker: '<path class="f" d="M2 6v4h2.500L8 13V3L4.5 6z"/><path d="M10.3 6a3 3 0 0 1 0 4M12.2 4.200a5.5 5.5 0 0 1 0 7.6"/>',
    mute: '<path class="f" d="M2 6v4h2.500L8 13V3L4.5 6z"/><path d="m10.5 6 4 4M14.5 6l-4 4"/>',
    cup: '<path d="M3 5.500h8.500v3a4.2 4.2 0 0 1-8.5 0zM11.5 6.300h1a1.5 1.5 0 0 1 0 3h-1.200M2.5 14h9.5"/>',
    play: '<path class="f" d="M4.5 2.500v11L13 8z"/>', pause: '<rect class="f" x="4" y="3" width="3" height="10" rx="1"/><rect class="f" x="9" y="3" width="3" height="10" rx="1"/>',
    next: '<path class="f" d="M2 3.500v9L8 8zM8 3.500v9L14 8z"/>', prev: '<path class="f" d="M14 3.500v9L8 8zM8 3.500v9L2 8z"/>',
    reset: '<path d="M4.2 5A5.2 5.2 0 1 1 2.8 8.500M4 1.800V5h3.3"/>', back: '<path d="M10 3 5 8l5 5"/>',
    link: '<path d="M6.5 9.500l3-3M7 4.500l1.5-1.500a3 3 0 0 1 4.5 4.500L11.5 9M9 11.5 7.5 13A3 3 0 0 1 3 8.500L4.5 7"/>', file: '<path d="M4 2h5l3 3v9H4zM9 2v3h3"/>', text: '<path d="M2.5 4h11M2.5 8h11M2.5 12h7"/>',
    hex: '<path d="M8 1.8 13.4 4.900v6.200L8 14.2 2.6 11.100V4.900z" stroke-dasharray="4 2"/>',
  };
  const icon = (n) => `<svg class="i" viewBox="0 0 16 16" aria-hidden="true">${P[n]}</svg>`;
  const mark = (src) => `media/mark-${src}.svg`;

  /* ---------- State ---------- */
  const TABS = [
    ["home", "Overview", 1], ["music", "Music", 1], ["sound", "Sound"], null,
    ["calendar", "Calendar"], ["timer", "Timer", 1], ["tasks", "Tasks"], ["usage", "Usage", 1], ["agents", "Agents", 1], null,
    ["shelf", "Shelf", 1], ["clipboard", "Clipboard", 1], ["snippets", "Snippets"], ["translate", "Translate"], ["notes", "Notes", 1], ["teleprompter", "Teleprompter"], null,
    ["monitor", "Monitor"], ["weather", "Weather"],
  ];
  const titles = Object.fromEntries(TABS.filter(Boolean).map((t) => [t[0], t[1]]));
  const ABOUT = {
    home: "Clock, limits and agents at a glance", music: "Whatever plays, with seeking", sound: "Output, microphone, a slider per app",
    calendar: "The next meeting and its join link", timer: "5, 10, 25 or 50 minutes of focus", tasks: "TickTick, from your private link", usage: "Claude and Codex limits", agents: "Who works and who waits",
    shelf: "Files on their way somewhere", clipboard: "The last 40 copies, in memory only", snippets: "Text you paste often, searchable", translate: "Apple's Translation, on your Mac", notes: "A scratchpad that stays", teleprompter: "Scrolling notes for calls",
    monitor: "CPU, memory and network", weather: "Now and the next hours",
  };
  const LIMITS = [["Home", "claude", 38, 21, "2 h 10 min"], ["Work", "claude", 91, 64, "46 min"], ["Codex", "codex", 47, 30, "3 h 5 min"]];
  const TRACKS = [
    ["Graphite Hours", "Quiet Orbit", 214, "radial-gradient(circle at 60% 60%, #FFE3C2 0 4%, transparent 14%), linear-gradient(135deg, #1D2140, #4B3F78 55%, #E6956A)"],
    ["Red Tile", "Night Shift", 187, "conic-gradient(from 210deg at 55% 55%, #5A0609, #FF2A2A, #8E0A10, #1A0203, #5A0609)"],
    ["Low Ceiling", "Soft Machine Room", 241, "radial-gradient(circle at 30% 80%, #66D694 0 6%, transparent 30%), linear-gradient(200deg, #0E1C22, #1F4C57 60%, #0B0C0E)"],
  ];
  const FILES = [["Launch checklist.pdf", "PDF"], ["Hero shot.png", ""], ["Release notes.md", "MD"], ["Roadmap.key", "KEY"]];
  const T0 = now();
  const S = {
    open: false, tab: "home", journey: null, touched: false, inside: false, dragging: false, everOpened: false,
    volume: 62, muted: false, awake: false,
    track: null, playing: false, pos: 83,
    timer: { len: 1500, left: 1500, on: false, today: 3 },
    shelf: [],
    clips: [["text", "Standup moved to 10:30", T0 - 4 * 6e4], ["link", "https://github.com/xand0dev/VoidBar", T0 - 9 * 6e4], ["text", "Design review moved to Thursday, 15:00", T0 - 16 * 6e4]],
    notes: ["Release checklist\n- Update the changelog\n- Check the disk image", "Call the design team at 16:00"], note: 0,
    agents: [
      { id: "VoidBar", src: "claude", state: "working", start: T0 - 312e3, detail: "Edit · AgentFigure.swift", subs: 2, stats: [3, 94, 6, 2], log: [["Edit", "AgentFigure.swift"], ["Bash", "swift build"], ["Edit", "AgentsPane.swift"], ["Bash", "swift test"], ["Read", "Theme.swift"], ["Grep", "openAnimation"]] },
      { id: "storefront", src: "claude", state: "thinking", start: T0, detail: "Add a status column to orders", stats: [1, 0, 0, 0], log: [] },
      { id: "tempo", src: "codex", state: "thinking", start: T0 - 48e3, detail: "Why does the timer drift?", stats: [2, 17, 1, 0], log: [["Read", "WorkoutTimer.kt"], ["Bash", "git log -5"], ["Read", "Clock.kt"]] },
      { id: "atlas", src: "codex", state: "done", end: T0 - 125e3, detail: "Write the README", stats: [1, 31, 2, 0], log: [["Done", "Write the README"], ["Edit", "README.md"], ["Bash", "npm run lint"]] },
    ],
  };
  const skill = S.agents[1];
  const label = { working: "Working", thinking: "Thinking", waiting: "Needs you", done: "Done" };
  const elapsed = (a) => a.state === "done" ? (now() - a.end < 6e4 ? "just now" : `${Math.floor((now() - a.end) / 6e4)} min ago`) : clock((now() - a.start) / 1000);

  /* ---------- Markup ---------- */
  const fileIcon = ([name, kind]) => kind
    ? `<svg class="vb-ico" viewBox="0 0 44 52" aria-hidden="true"><path d="M5 2h23l11 11v37H5z" fill="#E9EAEC"/><path d="M28 2v11h11z" fill="#B9BCC2"/><path d="M12 21h20M12 27h20M12 33h12" stroke="#9DA1A8" stroke-width="2"/><text x="22" y="46" text-anchor="middle" font-size="8.5" font-weight="700" fill="#5E636B">${kind}</text></svg>`
    : `<svg class="vb-ico" viewBox="0 0 44 52" aria-hidden="true"><rect x="1" y="7" width="42" height="38" rx="3" fill="#E9EAEC"/><rect x="4" y="10" width="36" height="32" fill="#2A2C4F"/><path d="M4 42 18 22l9 12 5-6 8 14z" fill="#E6956A"/><circle cx="31" cy="18" r="4" fill="#FFE3C2"/></svg>`;
  const each = (q, f) => document.querySelectorAll(q).forEach(f);
  each("[data-files]", (el) => { el.innerHTML = FILES.map((f, i) => `<button type="button" class="vb-file" data-file="${i}" aria-label="${f[0]}: put it on the shelf">${fileIcon(f)}<span>${f[0]}</span></button>`).join(""); });
  each("[data-copies]", (el) => { el.innerHTML = ["#FF2A2A", "Ship it on Friday, not before.", "git rebase --onto main"].map((t) => `<button type="button" data-copy="${esc(t)}"><span>${esc(t)}</span><em>Copy</em></button>`).join(""); });
  each("[data-tabs]", (el) => { el.innerHTML = TABS.filter(Boolean).map((t, i) => `<button type="button" data-tool="${i}" data-open="${t[0]}">${icon(t[0])}<span><b>${t[1]}</b>${ABOUT[t[0]]}</span></button>`).join(""); });
  root.innerHTML = `<div class="vb-panel" id="vb-panel" role="region" aria-label="VoidBar panel"><div class="vb-in">
      <div class="vb-head"><h3 data-title></h3><div class="vb-tools"><span class="vb-count" data-count></span>
        <button type="button" data-mute aria-label="Mute"></button><input type="range" min="0" max="100" value="62" aria-label="Volume" data-vol>
        <button type="button" data-cup aria-pressed="false" aria-label="Keep the Mac awake">${icon("cup")}</button></div></div>
      <div class="vb-pane" data-pane></div>
      <div class="vb-tabs" role="tablist" aria-label="VoidBar tabs">${TABS.map((t) => t ? `<button type="button" role="tab" class="${t[2] ? "" : "s"}" data-t="${t[0]}" aria-label="${t[1]}" title="${t[1]}">${icon(t[0])}<span>${t[1]}</span></button>` : "<hr>").join("")}</div>
    </div></div>
    <button type="button" class="vb-notch" data-notch aria-controls="vb-panel"><span data-wl></span><span data-wr></span></button>
    <div class="vb-call" data-call aria-live="polite"></div>`;
  const $ = (q) => screen.querySelector(q);
  const panel = $(".vb-panel"), inner = $(".vb-in"), notch = $("[data-notch]"), pane = $("[data-pane]"), log = $("[data-log]");
  const call = $("[data-call]"), say = (t) => { if (call.textContent !== t) call.textContent = t; };
  const tell = (detail) => dispatchEvent(new CustomEvent("vb", { detail }));

  /* ---------- Cubes ---------- */
  const TONES = {
    red: ["#FF2A2A", "#8E0A10", "#5A0609", "rgba(255,106,106,.7)", "#AA1217"],
    graphite: ["#40424A", "#212226", "#121316", "rgba(117,122,133,.7)", "#292A2F"],
  };
  const D = "01110 10001 10011 10101 11001 10001 01110|00100 01100 00100 00100 00100 00100 01110|01110 10001 00001 00010 00100 01000 11111|11111 00010 00100 00010 00001 10001 01110|00010 00110 01010 10010 11111 00010 00010|11111 10000 11110 00001 00001 10001 01110|00110 01000 10000 11110 10001 10001 01110|11111 00001 00010 00100 01000 01000 01000|01110 10001 10001 01110 10001 10001 01110|01110 10001 10001 01111 00001 00010 01100".split("|").map((g) => g.split(" "));
  const COLON = ["0", "0", "1", "0", "1", "0", "0"];
  function cube(c, x, y, cell, rise, lift, tone, slots) {
    const gap = cell * 0.07;
    if (rise <= 0.01) {
      if (slots) { c.strokeStyle = "rgba(51,54,59,.55)"; c.lineWidth = 0.6; const i = cell * 0.25; c.strokeRect(x + i, y + i, cell - 2 * i, cell - 2 * i); }
      return;
    }
    const s = (cell - 2 * gap) * rise, l = x + cell / 2 - s / 2, t = y + cell / 2 - lift - s / 2, r = l + s, b = t + s;
    const dx = cell * 0.42 * rise, dy = -cell * 0.34 * rise;
    const poly = (color, ...pts) => { c.fillStyle = color; c.beginPath(); pts.forEach((p, i) => i ? c.lineTo(p[0], p[1]) : c.moveTo(p[0], p[1])); c.fill(); };
    poly(tone[0], [l, t], [l + dx, t + dy], [r + dx, t + dy], [r, t]);
    poly(tone[2], [r, t], [r + dx, t + dy], [r + dx, b + dy], [r, b]);
    const g = c.createLinearGradient(0, t, 0, b); g.addColorStop(0, tone[4]); g.addColorStop(1, tone[1]);
    c.fillStyle = g; c.fillRect(l, t, s, s);
    c.strokeStyle = tone[3]; c.lineWidth = 0.6; c.beginPath(); c.moveTo(l, b); c.lineTo(l, t); c.lineTo(r, t); c.stroke();
  }
  function fit(canvas, w, h) {
    const d = Math.min(3, (devicePixelRatio || 1) * 1);
    canvas.style.width = w + "px"; canvas.style.height = h + "px"; canvas.width = Math.ceil(w * d); canvas.height = Math.ceil(h * d);
    const c = canvas.getContext("2d"); c.setTransform(d, 0, 0, d, 0, 0); return c;
  }
  const bounce = (x) => { const n = 7.5625, d = 2.75; if (x < 1 / d) return n * x * x; if (x < 2 / d) return n * (x -= 1.5 / d) * x + 0.75; if (x < 2.5 / d) return n * (x -= 2.25 / d) * x + 0.9375; return n * (x -= 2.625 / d) * x + 0.984375; };
  const layout = (text) => {
    const lit = new Set(), colon = new Set(); let x = 0;
    for (const ch of text) { const g = ch === ":" ? COLON : D[+ch]; g.forEach((line, r) => [...line].forEach((v, k) => { if (v === "1") lit.add(r * 100 + x + k); if (ch === ":") colon.add(x + k); })); x += g[0].length + 1; }
    return { lit, colon, cols: x - 1 };
  };
  const hhmm = () => { const d = new Date(); return `${String(d.getHours()).padStart(2, "0")}:${String(d.getMinutes()).padStart(2, "0")}`; };
  let field = null; // the clock on screen
  function mountClock(canvas, cell) {
    const text = hhmm(), l = layout(text), w = cell * l.cols + cell * 0.42 + 2, h = cell * 7 + cell * 0.34 + 2;
    field = { canvas, cell, text, l, w, h, c: fit(canvas, w, h), ch: new Map(), raf: 0 };
    change(new Set(), l.lit, 150); paint();
  }
  function change(from, to, base) {
    if (reduce) return;
    const t = performance.now();
    from.forEach((i) => { if (!to.has(i)) field.ch.set(i, [false, t + (i % 100) * 18]); });
    to.forEach((i) => { if (!from.has(i)) field.ch.set(i, [true, t + base + (i % 100) * 30 + Math.floor(i / 100) * 20]); });
  }
  function paint() {
    const f = field; if (!f || !f.canvas.isConnected) return;
    cancelAnimationFrame(f.raf);
    const { c, w, h, cell, l } = f, t = performance.now(), even = new Date().getSeconds() % 2 === 0; let moving = false;
    c.clearRect(0, 0, w, h);
    c.save(); c.translate(w / 2, h / 2); c.scale(1, h / w); const g = c.createRadialGradient(0, 0, 0, 0, 0, w / 2); g.addColorStop(0, "rgba(255,42,42,.2)"); g.addColorStop(1, "rgba(255,42,42,0)"); c.fillStyle = g; c.fillRect(-w / 2, -w / 2, w, w); c.restore();
    for (let r = 6; r >= 0; r--) for (let k = 0; k < l.cols; k++) {
      const i = r * 100 + k, on = l.lit.has(i), ch = f.ch.get(i); let rise = on ? 1 : 0, lift = 0;
      if (ch && ch[0] === on) {
        const e = (t - ch[1]) / 1000;
        if (e < 0) { rise = on ? 0 : 1; moving = true; }
        else if (on && e < 0.5) { lift = (1 - bounce(e / 0.5)) * cell * 4; moving = true; }
        else if (!on && e < 0.35) { rise = 1 - (e / 0.35) ** 2; moving = true; }
      }
      if (l.colon.has(k) && rise > 0.5 && !even && !reduce) rise *= 0.4;
      cube(c, 1 + k * cell, cell * 0.34 + 1 + r * cell, cell, rise, lift, TONES.red, cell > 10);
    }
    if (moving) f.raf = requestAnimationFrame(paint);
  }
  function tickClock() {
    if (!field || !field.canvas.isConnected) return;
    const text = hhmm(); if (text !== field.text) { const old = field.l; field.text = text; field.l = layout(text); change(old.lit, field.l.lit, 300); }
    paint();
  }
  function bar(canvas, fraction, cells, cell, tone) {
    const c = fit(canvas, cells * cell + cell * 0.42 + 2, cell * 1.34 + 2), lit = Math.min(cells, Math.ceil(fraction * cells));
    for (let i = 0; i < cells; i++) cube(c, 1 + i * cell, cell * 0.34 + 1, cell, i < lit ? 1 : 0, 0, TONES[tone], true);
  }

  /* ---------- Agent figures ---------- */
  function figure(src, state, small) {
    const tint = { working: "#5CC7DB", thinking: "#A584FF", waiting: "#FFBD5C", done: "#66D694" }[state], codex = src === "codex";
    const suit = codex ? "#38383A" : "#D97857", limb = codex ? "#333" : "#623627", hand = codex ? "#666" : "#89695E", arm = codex ? "#383838" : "#A35A41";
    const armAt = (k, x) => `<g class="${k}"><rect x="${x - 2.75}" y="47.5" width="5.5" height="15" rx="2.75" fill="${arm}"/><circle cx="${x}" cy="61.5" r="3" fill="${hand}"/></g>`;
    const bubble = {
      thinking: `<g class="dots"><rect x="42" y="-2" width="25" height="14" rx="7" fill="#292929" stroke="#444"/><circle cx="49" cy="5" r="1.8" fill="#fff"/><circle cx="54.5" cy="5" r="1.8" fill="#fff"/><circle cx="60" cy="5" r="1.8" fill="#fff"/></g>`,
      waiting: `<circle cx="54" cy="8" r="9" fill="#FFBD5C"/><path d="M54 3.500v5.500M54 12v.1" stroke="#000" stroke-width="2.6" stroke-linecap="round"/>`,
      done: `<circle cx="54" cy="8" r="8" fill="#66D694"/><path d="m50.5 8.2 2.5 2.5 4.5-5" stroke="#000" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round"/>`, working: "",
    }[state];
    return `<svg class="fig ${codex ? "codex" : "claude"} ${state}${small ? " sm" : ""}" viewBox="0 0 64 88" aria-hidden="true">
      <ellipse cx="32" cy="82" rx="29" ry="6" fill="${tint}" opacity=".22"/><ellipse cx="32" cy="82" rx="22" ry="4" fill="none" stroke="${tint}" stroke-width=".75" opacity=".5"/>
      <rect x="24" y="71.5" width="6" height="11" rx="3" fill="${limb}"/><rect x="34" y="71.5" width="6" height="11" rx="3" fill="${limb}"/>
      ${armAt("armL", 19)}${state === "working" ? "" : armAt("armR", 45)}
      <rect x="20" y="53" width="24" height="22" rx="9" fill="${codex ? "#1A1A1A" : suit}" ${codex ? 'stroke="rgba(255,255,255,.55)"' : ""}/><circle cx="32" cy="67" r="2" fill="${tint}"/>
      ${state === "working" ? `<rect x="17" y="60.5" width="30" height="15" rx="2.5" fill="#242424" stroke="#4a4a4a" stroke-width=".6"/><g class="code"><rect x="20" y="63.5" width="19" height="1.6" rx=".8" fill="${tint}"/><rect x="20" y="67" width="13" height="1.6" rx=".8" fill="${tint}"/><rect x="20" y="70.5" width="17" height="1.6" rx=".8" fill="${tint}"/></g><rect x="14" y="75.5" width="36" height="3" rx="1.5" fill="#4d4d4d"/>${armAt("armR", 45)}` : ""}
      <image class="head" href="${mark(codex ? "codex" : "claude")}" x="10" y="10" width="44" height="44"/>${small ? "" : bubble}</svg>`;
  }

  /* ---------- Panes ---------- */
  const live = {
    home() {
      const limits = LIMITS.map((l) => [l[0], l[2]]);
      const tr = S.track === null ? null : TRACKS[S.track];
      pane.innerHTML = `<div class="vb-home"><div class="vb-row">
        ${tr ? `<div class="vb-rec"><button type="button" class="vb-block cover" data-go="music" aria-label="Open Music"><i style="background:${tr[3]}"></i></button><div class="t"><div><strong>${tr[0]}</strong><span class="vb-mono">${tr[1]}</span></div><canvas data-trackbar></canvas><div class="vb-keys">${["prev", S.playing ? "pause" : "play", "next"].map((k) => `<button type="button" class="vb-block" data-key="${k}" aria-label="${k}">${icon(k)}</button>`).join("")}</div></div></div>` : ""}
        <div class="vb-clock"><div class="vb-mono"><span>${new Date().toLocaleDateString("en-GB", { weekday: "short", day: "numeric", month: "short" }).toLowerCase()}</span><span data-sec></span></div><canvas data-clock role="img" aria-label="Clock made of cubes"></canvas></div>
        <div class="vb-limits"><span class="vb-mono">5-hour limits</span>${limits.map(([n, v]) => `<div class="${v >= 80 ? "hot" : ""}"><b>${n}</b><canvas data-lim="${v}"></canvas><em>${v}%</em></div>`).join("")}</div>
      </div><div class="vb-chips" data-chips></div></div>`;
      mountClock(pane.querySelector("[data-clock]"), tr && !small() ? 8.5 : Math.min(14, (pane.clientWidth - 14) / 25.5));
      pane.querySelectorAll("[data-lim]").forEach((c) => bar(c, c.dataset.lim / 100, 12, 6.5, c.dataset.lim >= 80 ? "red" : "graphite"));
      chips(); live.home.tick();
    },
    music() {
      const tr = TRACKS[S.track ?? 0];
      pane.innerHTML = `<div class="vb-music"><div class="art" style="background:${tr[3]}"></div><div><strong>${tr[0]}</strong><p>${tr[1]}</p>
        <div class="vb-ctl"><button type="button" data-key="prev" aria-label="Previous">${icon("prev")}</button><button type="button" class="vb-round" data-key="${S.playing ? "pause" : "play"}" aria-label="${S.playing ? "Pause" : "Play"}">${icon(S.playing ? "pause" : "play")}</button><button type="button" data-key="next" aria-label="Next">${icon("next")}</button></div>
        <div class="vb-bar"><i data-bar></i></div><div class="vb-times"><span data-a></span><span data-b></span></div></div></div>`;
      live.music.tick();
    },
    timer() {
      const t = S.timer, r = 64.5, c = 2 * Math.PI * r;
      pane.innerHTML = `<div class="vb-timer"><div class="vb-ring"><svg viewBox="0 0 136 136" aria-hidden="true"><circle cx="68" cy="68" r="${r}" stroke="rgba(255,255,255,.09)"/><circle data-arc cx="68" cy="68" r="${r}" stroke="#8FA8FF" stroke-dasharray="${c}"/></svg><div><strong data-left></strong><span>${t.on ? "Focus" : t.left < t.len ? "Paused" : "Ready"}</span></div></div>
        <div class="vb-set"><p>Duration</p><div class="vb-pre">${[5, 10, 25, 50].map((m) => `<button type="button" data-min="${m}" aria-pressed="${t.len === m * 60}">${m}m</button>`).join("")}</div>
        <div class="vb-go"><button type="button" class="vb-round" data-run aria-label="${t.on ? "Pause" : "Start"}">${icon(t.on ? "pause" : "play")}</button><button type="button" class="vb-round sm" data-reset aria-label="Reset">${icon("reset")}</button><span class="vb-dimt" style="margin-left:auto">${t.today} today</span></div></div></div>`;
      live.timer.tick();
    },
    agents() {
      const j = S.agents.find((a) => a.id === S.journey);
      if (j) {
        pane.innerHTML = `<div class="vb-j"><div class="who"><button type="button" class="back" data-back aria-label="All agents">${icon("back")}</button>${figure(j.src, j.state)}<strong>${j.id}</strong><p><span class="st-${j.state}">${label[j.state]}</span><span class="vb-dimt" data-el="${j.id}">${elapsed(j)}</span></p></div>
          <dl>${["Prompts", "Tool calls", "Files edited", "Subagents"].map((k, i) => `<div><dt>${k}</dt><dd>${j.stats[i]}</dd></div>`).join("")}</dl>
          <ol tabindex="0" aria-label="Latest steps">${j.log.map(([a, b]) => `<li class="${a === "Asks" ? "w" : a === "Done" ? "d" : ""}"><b>${a}</b><span>${esc(b)}</span></li>`).join("") || "<li><b>Prompt</b><span>Add a status column to orders</span></li>"}</ol></div>`;
        return;
      }
      pane.innerHTML = `<div class="vb-stage">${S.agents.map((a) => `<button type="button" class="vb-agent" data-agent="${a.id}"><span class="figs">${figure(a.src, a.state)}${a.subs ? figure(a.src, "working", 1).repeat(a.subs) : ""}</span><strong>${a.id}</strong><p><span class="st-${a.state}">${label[a.state]}</span><span class="vb-dimt" data-el="${a.id}">${elapsed(a)}</span></p><small class="${a.state === "waiting" ? "st-waiting" : ""}">${esc(a.detail)}</small></button>`).join("")}</div>`;
    },
    // Batteries, as in the app: what is left, not what is spent.
    usage() {
      pane.innerHTML = `<div class="vb-use">${LIMITS.map(([n, src, spent, week, reset]) => { const left = 100 - spent, tone = left < 20 ? "low" : left < 60 ? "mid" : "full"; return `<div class="${tone}"><p><img src="${mark(src)}" alt=""><b>${n}</b></p><section><i class="vb-bat" aria-hidden="true">${Array.from({ length: 8 }, (_, i) => `<u class="${8 - i <= Math.max(1, Math.round(left / 12.5)) ? "on" : ""}"></u>`).join("")}</i><span><small>5 hours</small><strong>${left}%</strong><small>Resets in ${reset}</small><small>Week <b>${100 - week}%</b></small></span></section></div>`; }).join("")}</div>`;
    },
    shelf() {
      pane.innerHTML = `<div class="vb-shelf${S.shelf.length ? "" : " empty"}">${S.shelf.length ? S.shelf.map((i) => `<div class="vb-card" data-card="${i}" title="Drag it out to the desktop">${fileIcon(FILES[i])}<span>${FILES[i][0]}</span></div>`).join("") : phone ? "Tap a file on the page to put it here" : "Drag a file from the page onto the notch"}</div>
        <div class="vb-foot"><span>${S.shelf.length && !phone ? "Drag out to use" : ""}</span>${S.shelf.length ? '<button type="button" data-clear="shelf">Clear</button>' : ""}</div>`;
    },
    clipboard() {
      pane.innerHTML = `<div class="vb-list">${S.clips.map(([k, t, at], i) => `<button type="button" data-clip="${i}"><i class="${k}">${icon(k)}</i><span>${esc(t)}</span><time>${now() - at < 6e4 ? "now" : Math.floor((now() - at) / 6e4) + "m"}</time></button>`).join("")}</div><div class="vb-foot"><span>Kept in memory only</span><button type="button" data-clear="clips">Clear</button></div>`;
    },
    notes() {
      pane.innerHTML = `<div class="vb-notes"><nav aria-label="Notes"><button type="button" class="new" data-new>New note</button>${S.notes.map((n, i) => `<button type="button" data-note="${i}" aria-pressed="${i === S.note}">${esc(n.split("\n")[0] || "Empty note")}</button>`).join("")}</nav><textarea class="vb-card" aria-label="Note" spellcheck="false" placeholder="Type something">${esc(S.notes[S.note] ?? "")}</textarea></div>`;
      const area = pane.querySelector("textarea");
      area.addEventListener("input", () => { S.notes[S.note] = area.value; const b = pane.querySelector('[data-note][aria-pressed="true"]'); if (b) b.textContent = area.value.split("\n")[0] || "Empty note"; });
    },
  };
  live.home.tick = () => {
    const s = pane.querySelector("[data-sec]"); if (s) s.textContent = String(new Date().getSeconds()).padStart(2, "0");
    const b = pane.querySelector("[data-trackbar]"); if (b) bar(b, S.pos / TRACKS[S.track][2], 14, 7.5, "graphite");
    tickClock();
  };
  live.music.tick = () => {
    const len = TRACKS[S.track ?? 0][2], b = pane.querySelector("[data-bar]"); if (!b) return;
    b.style.width = (S.pos / len) * 100 + "%"; pane.querySelector("[data-a]").textContent = clock(S.pos); pane.querySelector("[data-b]").textContent = "-" + clock(len - S.pos);
  };
  live.timer.tick = () => {
    const a = pane.querySelector("[data-arc]"); if (!a) return;
    const c = +a.getAttribute("stroke-dasharray"), done = 1 - S.timer.left / S.timer.len;
    a.setAttribute("stroke-dashoffset", c * (1 - done)); a.style.opacity = done > 0 ? 1 : 0; pane.querySelector("[data-left]").textContent = clock(S.timer.left);
  };
  function chips() {
    const box = pane.querySelector("[data-chips]"); if (!box) return;
    box.innerHTML = S.agents.map((a) => `<button type="button" class="vb-block ${a.state === "waiting" ? "red" : a.state === "done" ? "dim" : ""}" data-go="agents"><img class="mk" src="${mark(a.src)}" alt=""><b>${a.id}</b><time data-el="${a.id}">${elapsed(a)}</time></button>`).join("");
  }

  function render() {
    const t = S.tab;
    $("[data-title]").textContent = titles[t];
    screen.querySelectorAll("[data-t]").forEach((b) => { const on = b.dataset.t === t; b.setAttribute("aria-selected", on); b.tabIndex = on ? 0 : -1; });
    if (live[t]) live[t](); else pane.innerHTML = `<div class="vb-still"><img src="media/panel/${t}.jpg" alt="${titles[t]} tab"></div>`;
    header(); island();
  }
  function header() {
    const wait = S.agents.filter((a) => a.state === "waiting").length, busy = S.agents.filter((a) => a.state === "working" || a.state === "thinking").length;
    $("[data-count]").innerHTML = S.tab === "agents" ? `${wait ? `<span class="vb-amber">${icon("hand")}${wait}</span>` : ""}<span>${icon("bolt")}${busy}</span>` : S.tab === "shelf" && S.shelf.length ? S.shelf.length : S.tab === "clipboard" && S.clips.length ? S.clips.length : "";
    const v = $("[data-vol]"), shown = S.muted ? 0 : S.volume; v.value = shown; v.style.setProperty("--v", shown + "%");
    $("[data-mute]").innerHTML = icon(shown ? "speaker" : "mute"); $("[data-cup]").setAttribute("aria-pressed", S.awake);
  }
  let islandKey = "";
  function island() {
    const wait = S.agents.filter((a) => a.state === "waiting").length, busy = S.agents.filter((a) => a.state === "working" || a.state === "thinking").length;
    const kind = wait ? "wait" : S.timer.on ? "timer" : S.playing ? "music" : "agents";
    const key = kind + wait + busy + S.track; const L = $("[data-wl]"), R = $("[data-wr]");
    if (key !== islandKey) {
      islandKey = key;
      L.innerHTML = { wait: `<span class="vb-amber vb-hand" style="display:flex">${icon("hand")}</span>`, timer: '<svg width="18" height="18" viewBox="0 0 18 18" style="transform:rotate(-90deg)" fill="none" stroke-width="2.5"><circle cx="9" cy="9" r="7" stroke="rgba(255,255,255,.18)"/><circle data-mini cx="9" cy="9" r="7" stroke="#8FA8FF" stroke-dasharray="44"/></svg>', music: `<i style="width:20px;height:20px;border-radius:5px;background:${TRACKS[S.track ?? 0][3]}"></i>`, agents: `<span class="vb-spin" style="display:flex">${icon("hex")}</span>` }[kind];
      R.innerHTML = { wait: `<span class="vb-amber">${wait}</span><span>${busy}</span>`, timer: "<span data-mt></span>", music: '<span class="vb-eq"><i></i><i></i><i></i><i></i></span>', agents: `<span>${busy}</span>` }[kind];
    }
    if (kind === "timer") { $("[data-mt]").textContent = clock(S.timer.left); $("[data-mini]").setAttribute("stroke-dashoffset", 44 * (S.timer.left / S.timer.len)); }
    notch.setAttribute("aria-label", `${S.open ? "Close" : "Open"} the VoidBar panel. ${wait ? "One agent needs you. " : ""}${busy} working.`);
  }

  /* ---------- Opening and closing ---------- */
  let leave = 0;
  function setOpen(open) {
    clearTimeout(leave); if (S.open === open && panel.dataset.ready) return;
    S.open = open; panel.dataset.ready = 1;
    screen.classList.toggle("vb-open", open); inner.inert = !open; notch.setAttribute("aria-expanded", open);
    if (open) render(); else { S.journey = null; island(); if (skill.state !== "waiting") say(""); }
  }
  function select(tab) {
    S.tab = tab; S.journey = null; render();
    say({
      home: "The clock shows your time and rebuilds itself every minute.", usage: "Work has 9% left, so it turned red.", agents: "Click an agent to see what it has done.", music: "Press play, then look at the Overview and at the closed notch. There is no sound.",
      timer: phone ? "Start it and close the panel: the notch counts down." : "Start it and move away: the notch counts down.", shelf: S.shelf.length ? "Files stay here until you take them out." : "Nothing here yet. Files are further down this page.", clipboard: "Copy a line anywhere on this page with a Copy button and it lands here.", notes: "Type here. Nothing leaves this page.",
    }[tab] || `${titles[tab]} is a picture here. In the app it works like the rest.`);
  }
  // Each section says which tab the notch should open on.
  let here = "";
  const seen = new IntersectionObserver((es) => es.forEach((e) => { if (e.isIntersecting) here = e.target.dataset.tab; }), { rootMargin: "-50% 0px -49% 0px" });
  each("[data-tab]", (el) => seen.observe(el));
  notch.addEventListener("click", () => {
    S.touched = true; screen.classList.remove("vb-nudge");
    if (!S.open) { S.tab = skill.state === "waiting" ? "agents" : here || S.tab; setOpen(true); select(S.tab); if (skill.state === "waiting") say("storefront is waiting for a permission. Answer it on the page."); }
    else setOpen(false);
  });
  const later = () => { clearTimeout(leave); if (!S.dragging) leave = setTimeout(() => { if (!S.inside && !panel.contains(document.activeElement?.closest?.("textarea"))) setOpen(false); }, 650); };
  [panel, notch].forEach((el) => {
    el.addEventListener("pointerenter", (e) => { if (e.pointerType !== "touch") { S.inside = true; clearTimeout(leave); } });
    el.addEventListener("pointerleave", (e) => { if (e.pointerType !== "touch") { S.inside = false; later(); } });
    el.addEventListener("pointerdown", () => { S.touched = true; });
  });
  document.addEventListener("pointerdown", (e) => { if (S.open && !root.contains(e.target) && !e.target.closest(".vb-file, [data-open], [data-copy]")) setOpen(false); });
  screen.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && S.open) { S.touched = true; setOpen(false); notch.focus(); return; }
    if ((e.key === "ArrowRight" || e.key === "ArrowLeft") && e.target.matches?.("[data-t]")) {
      e.preventDefault(); const list = [...screen.querySelectorAll("[data-t]")].filter((b) => b.offsetParent);
      const to = list[(list.indexOf(e.target) + (e.key === "ArrowRight" ? 1 : list.length - 1)) % list.length]; select(to.dataset.t); to.focus();
    }
  });

  /* ---------- Clicks inside the panel and on the desktop ---------- */
  function play(step) { if (S.track === null) S.track = 0; if (step) { S.track = (S.track + step + TRACKS.length) % TRACKS.length; S.pos = 0; } }
  function shelfChanged() { tell({ shelf: S.shelf.length }); each("[data-file]", (f) => f.classList.toggle("away", S.shelf.includes(+f.dataset.file))); }
  function shelve(i) {
    if (!S.shelf.includes(i)) S.shelf.push(i); shelfChanged();
    S.touched = true; screen.classList.remove("vb-nudge"); setOpen(true); select("shelf"); say(`${FILES[i][0]} is on the shelf. ${phone ? "" : "Drag it out when you need it."}`);
  }
  screen.addEventListener("click", (e) => {
    const b = e.target.closest("button"); if (!b) return; const d = b.dataset;
    if (d.t) select(d.t);
    else if (d.open) { S.touched = true; screen.classList.remove("vb-nudge"); setOpen(true); select(d.open); if (d.tool) tool(+d.tool); }
    else if (d.go) select(d.go);
    else if (d.key) { if (d.key === "play") { play(); S.playing = true; } else if (d.key === "pause") S.playing = false; else play(d.key === "next" ? 1 : -1); render(); }
    else if (d.min) { S.timer.len = S.timer.left = d.min * 60; S.timer.on = false; render(); }
    else if ("run" in d) { if (S.timer.left <= 0) S.timer.left = S.timer.len; S.timer.on = !S.timer.on; render(); }
    else if ("reset" in d) { S.timer.left = S.timer.len; S.timer.on = false; render(); }
    else if (d.agent) { S.journey = d.agent; render(); }
    else if ("back" in d) { S.journey = null; render(); }
    else if (d.clear) { S[d.clear] = []; if (d.clear === "shelf") shelfChanged(); render(); }
    else if (d.clip) { const c = S.clips.splice(+d.clip, 1)[0]; c[2] = now(); S.clips.unshift(c); render(); say("Copied again. In the app it is ready to paste."); }
    else if (d.note) { S.note = +d.note; render(); }
    else if ("new" in d) { S.notes.unshift(""); S.note = 0; render(); pane.querySelector("textarea").focus({ preventScroll: true }); }
    else if ("mute" in d) { S.muted = !S.muted; header(); }
    else if ("cup" in d) { S.awake = !S.awake; header(); say(S.awake ? "In the app, your Mac now stays awake." : "In the app, your Mac may sleep again."); }
    else if (d.copy) { copied(d.copy); const em = b.querySelector("em"); em.textContent = "Copied"; setTimeout(() => { em.textContent = "Copy"; }, 1200); }
    else if (d.file && !b.dataset.moved) shelve(+d.file);
    else if (d.answer) answer(d.answer === "yes");
    else if ("again" in d) run();
    // A pane that was redrawn has lost the focused button: keep the keyboard inside.
    if (S.open && document.activeElement === document.body) { const [k, v] = Object.entries(d)[0] || []; const same = k && pane.querySelector(v ? `[data-${k}="${CSS.escape(v)}"]` : `[data-${k}]`); (same || $('[data-t][aria-selected="true"]')).focus({ preventScroll: true }); }
  });
  function copied(text) {
    S.clips = [[/^https?:/.test(text) ? "link" : "text", text, now()], ...S.clips.filter((c) => c[1] !== text)].slice(0, 40); S.touched = true;
    setOpen(true); select("clipboard"); say("Copied, and it is already in the notch.");
  }
  $("[data-vol]").addEventListener("input", (e) => { S.volume = +e.target.value; S.muted = false; header(); });

  /* ---------- Dragging files ---------- */
  let drag = null;
  screen.addEventListener("pointerdown", (e) => {
    if (e.pointerType === "touch" || e.button) return;
    const file = e.target.closest(".vb-file"), card = e.target.closest("[data-card]"); if (!file && !card) return;
    if (file) delete file.dataset.moved;
    drag = { file, i: +(file || card).dataset[file ? "file" : "card"], card, x: e.clientX, y: e.clientY, ghost: null };
  });
  addEventListener("pointermove", (e) => {
    if (!drag) return; const dx = e.clientX - drag.x, dy = e.clientY - drag.y;
    if (!drag.ghost) {
      if (Math.hypot(dx, dy) < 5) return;
      S.dragging = true; S.touched = true; screen.classList.remove("vb-nudge");
      say("Drop it on the notch");
      drag.ghost = document.body.appendChild(Object.assign(document.createElement("div"), { className: "vb-desk vb-file drag", innerHTML: `${fileIcon(FILES[drag.i])}<span>${FILES[drag.i][0]}</span>` }));
    }
    const x = e.clientX, y = e.clientY, mid = Math.abs(x - innerWidth / 2);
    drag.ghost.style.left = x - 46 + "px"; drag.ghost.style.top = y - 34 + "px";
    const over = S.open ? mid < 350 && y < 262 : mid < 220 && y < 110;
    if (drag.file && over && !S.open) { S.tab = "shelf"; setOpen(true); }
    if (drag.file && over && S.tab !== "shelf") { S.tab = "shelf"; render(); }
    drag.over = over; screen.classList.toggle("vb-over", over);
  });
  const drop = () => {
    if (!drag) return; const d = drag; drag = null; if (!d.ghost) return;
    d.ghost.remove(); S.dragging = false; screen.classList.remove("vb-over");
    if (d.file) {
      d.file.dataset.moved = 1; setTimeout(() => delete d.file.dataset.moved, 0);
      if (d.over) { S.inside = true; shelve(d.i); } else if (S.open) later();
    } else if (!d.over) { S.shelf = S.shelf.filter((i) => i !== d.i); shelfChanged(); render(); later(); say(`${FILES[d.i][0]} left the shelf.`); }
  };
  addEventListener("pointerup", drop); addEventListener("pointercancel", drop);

  /* ---------- The agent in the terminal ---------- */
  // The same question, wherever the page shows it.
  function asks() {
    const w = skill.state === "waiting", d = skill.state === "done", key = w ? "w" : d ? "d" : "r";
    each("[data-asks]", (el) => {
      if (el.dataset.key === key) return; el.dataset.key = key;
      el.innerHTML = w ? `<p><b>storefront</b> May I run <code>prisma migrate deploy</b></code>?</p><div><button type="button" class="go" data-answer="yes">Allow</button><button type="button" data-answer="no">Deny</button></div>`.replace("</b></code>", "</code>")
        : d ? '<p><b>storefront</b> is done.</p><div><button type="button" data-again>Give it a new task</button></div>' : "<p><b>storefront</b> is working. It will ask in a moment.</p>";
    });
  }
  let turn = 0;
  const wait = (ms) => new Promise((r) => setTimeout(r, reduce ? Math.min(ms, 60) : ms));
  function line(html, cls) { const p = document.createElement("p"); if (cls) p.className = cls; p.innerHTML = html; log.append(p); log.scrollTop = log.scrollHeight; return p; }
  function agent(state, detail, step) {
    skill.state = state; if (detail) skill.detail = detail; if (step) { skill.log.unshift(step); if (step[0] !== "Asks" && step[0] !== "Done") skill.stats[1]++; if (step[0] === "Edit") skill.stats[2]++; }
    if (state === "done") skill.end = now();
    tell({ wait: state === "waiting", done: state === "done" }); asks();
    if (S.open && S.tab === "agents") render(); else { if (S.open && S.tab === "home") chips(); header(); island(); }
  }
  async function run() {
    const me = ++turn, on = () => me === turn;
    log.innerHTML = ""; Object.assign(skill, { start: now(), log: [], stats: [1, 0, 0, 0] });
    line("$ claude", "q"); const p = line("", "me"), text = "> Add a status column to orders"; agent("thinking", "Add a status column to orders");
    if (reduce) p.textContent = text; else for (let i = 1; i <= text.length; i++) { await wait(28); if (!on()) return; p.textContent = text.slice(0, i); }
    await wait(700); if (!on()) return;
    line("<b>Read</b> prisma/schema.prisma"); agent("working", "Read · schema.prisma", ["Read", "schema.prisma"]); await wait(800); if (!on()) return;
    line("<b>Edit</b> prisma/schema.prisma"); agent("working", "Edit · schema.prisma", ["Edit", "schema.prisma"]); await wait(1200); if (!on()) return;
    const ask = line("", ""); ask.outerHTML = '<div class="vb-ask" data-ask>May I run <b>prisma migrate deploy</b>?<div><button type="button" class="go" data-answer="yes">Allow</button><button type="button" data-answer="no">Deny</button></div></div>'; log.scrollTop = log.scrollHeight;
    agent("waiting", "Bash · prisma migrate deploy", ["Asks", "prisma migrate deploy"]);
    if (S.open) say("storefront needs a permission. Answer it on the page.");
    else { say("storefront needs you"); screen.classList.add("vb-nudge"); setTimeout(() => screen.classList.remove("vb-nudge"), 7000); }
  }
  async function answer(yes) {
    const me = ++turn, on = () => me === turn; each("[data-ask]", (el) => el.remove()); const kept = document.activeElement === document.body; screen.classList.remove("vb-nudge"); S.touched = true; if (kept && log.getBoundingClientRect().top < innerHeight) log.focus({ preventScroll: true });
    if (yes) {
      line("<b>Bash</b> prisma migrate deploy"); agent("working", "Bash · prisma migrate deploy", ["Bash", "prisma migrate deploy"]); say("The hand is gone: storefront is back at work."); await wait(1500); if (!on()) return;
      line("Migration applied", "ok"); line("<b>Edit</b> src/orders.ts"); agent("working", "Edit · orders.ts", ["Edit", "orders.ts"]); await wait(1600); if (!on()) return;
      line("<b>Bash</b> npm test"); agent("working", "Bash · npm test", ["Bash", "npm test"]); await wait(1800); if (!on()) return;
      line("Tests pass", "ok"); line("Done. Orders have a status column now.", "me");
    } else { line("Denied. Nothing was run.", "no"); agent("working", "Finishing up"); await wait(900); if (!on()) return; line("Done. The migration is ready for you to run yourself.", "me"); }
    agent("done", "Add a status column to orders", ["Done", "Add a status column to orders"]);
    line('<button type="button" data-again>Run it again</button>').style.marginTop = "8px"; log.scrollTop = log.scrollHeight;
  }

  /* ---------- The keys behind the tab list ---------- */
  const tool = (i) => tell({ tool: i });
  screen.addEventListener("pointerover", (e) => { const b = e.target.closest("[data-tool]"); if (b) tool(+b.dataset.tool); });
  screen.addEventListener("focusin", (e) => { const b = e.target.closest("[data-tool]"); if (b) tool(+b.dataset.tool); });

  /* ---------- Fit, clocks, start ---------- */
  let phone = null;
  const small = () => innerWidth <= 620;
  function resize() {
    const p = innerWidth < 740; if (p === phone && !S.open) return;
    phone = p; screen.classList.toggle("vb-phone", p); if (p && !live[S.tab]) S.tab = "home"; if (S.open) render();
  }
  function second() {
    if (S.playing) { S.pos++; if (S.pos >= TRACKS[S.track][2]) { play(1); if (S.open) render(); } }
    if (S.timer.on && --S.timer.left <= 0) { S.timer.on = false; S.timer.left = S.timer.len; S.timer.today++; say("Session done. In the app you get a notification."); if (S.open && S.tab === "timer") render(); }
    if (S.open && !document.hidden) { live[S.tab]?.tick?.(); pane.querySelectorAll("[data-el]").forEach((t) => { t.textContent = elapsed(S.agents.find((a) => a.id === t.dataset.el)); }); }
    island();
  }
  let last = 0; addEventListener("resize", () => { if (innerWidth !== last) { last = innerWidth; resize(); } });
  resize(); log.innerHTML = ""; setOpen(false); second(); setInterval(second, 1000); setTimeout(run, reduce ? 0 : 1600);

  // The bar takes over the Download button once the first one has scrolled away.
  const first = document.querySelector("[data-cta]");
  new IntersectionObserver(([e]) => screen.classList.toggle("past", !e.isIntersecting)).observe(first);
})();
