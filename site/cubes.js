// One field of cubes behind the whole page. It stands as a clock on the first
// screen and rebuilds itself for every section: sessions, limits, a tray, the
// tabs, an arrow. WebGL2, no dependencies; without it the page is plain black.
(() => {
  "use strict";
  const canvas = document.querySelector("[data-cubes]"), labels = document.querySelector("[data-labels]");
  const gl = canvas?.getContext("webgl2", { antialias: true, alpha: false, powerPreference: "low-power" });
  if (!gl) { document.documentElement.classList.add("no-cubes"); return; }
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const N = 1760, F = 7; // x y z size height red light
  const TAU = Math.PI * 2, rad = (d) => (d * Math.PI) / 180, clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), mix = (a, b, k) => a + (b - a) * k;

  /* ---------- Shaders ---------- */
  const VS = `#version 300 es
  in vec3 aP; in vec3 aN; in vec2 aU; in vec3 iP; in vec4 iS;
  uniform mat4 uM; uniform vec2 uOff; out vec3 vN; out vec2 vU; out vec3 vW; out vec2 vC; out vec2 vS;
  void main(){ vec3 s = vec3(iS.x, iS.x * iS.y, iS.x); vec3 w = iP + aP * s; vW = w; vN = aN; vU = aU; vC = iS.zw;
    vS = abs(aN.y) > .5 ? s.xz : (abs(aN.x) > .5 ? s.zy : s.xy); vec4 p = uM * vec4(w, 1.); p.xy += uOff * p.w; gl_Position = p; }`;
  const FS = `#version 300 es
  precision highp float; in vec3 vN; in vec2 vU; in vec3 vW; in vec2 vC; in vec2 vS; out vec4 o;
  uniform vec4 uL[5]; uniform vec4 uFog; uniform vec3 uFogC;
  void main(){
    bool top = vN.y > .5, side = abs(vN.x) > .5;
    vec3 g = top ? vec3(.235,.245,.275) : side ? vec3(.055,.059,.068) : vec3(.115,.12,.135);
    vec3 r = top ? vec3(1.,.165,.165) : side ? vec3(.353,.024,.035) : vec3(.60,.045,.068);
    if (!top) { g *= mix(.62, 1.15, vU.y); r *= mix(.72, 1.12, vU.y); }
    vec3 lit = vec3(0.);
    for (int i = 0; i < 5; i++) { vec3 d = uL[i].xyz - vW; float q = dot(d, d); float n = max(dot(vN, normalize(d)), 0.) * .85 + .15; lit += uL[i].w * n / (1. + q * .34); }
    vec3 c = mix(g + vec3(1.,.09,.1) * lit * (1. - vC.x) * .6, r, vC.x);
    vec2 e = min(vU, 1. - vU) * vS; vec2 f = fwidth(vU * vS); float rim = 1. - smoothstep(0., 1.4, min(e.x / f.x, e.y / f.y));
    c += rim * mix(vec3(.13,.135,.15), vec3(.5,.16,.16), vC.x) * (top ? 1. : .55);
    vec2 d = (vW.xz - uFogC.xz) / uFog.xy; float fog = max(1. - smoothstep(uFog.z, 1., length(d)), vC.x);
    o = vec4(c * vC.y * fog, 1.);
  }`;
  const prog = gl.createProgram();
  for (const [t, s] of [[gl.VERTEX_SHADER, VS], [gl.FRAGMENT_SHADER, FS]]) {
    const sh = gl.createShader(t); gl.shaderSource(sh, s); gl.compileShader(sh);
    if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) { console.warn(gl.getShaderInfoLog(sh)); document.documentElement.classList.add("no-cubes"); return; }
    gl.attachShader(prog, sh);
  }
  gl.linkProgram(prog); gl.useProgram(prog);
  const at = (n) => gl.getAttribLocation(prog, n), un = (n) => gl.getUniformLocation(prog, n);
  const U = { M: un("uM"), off: un("uOff"), L: un("uL"), fog: un("uFog"), fogC: un("uFogC") };
  const mesh = [];
  for (const [n, u, v] of [[[0, 1, 0], [1, 0, 0], [0, 0, -1]], [[0, 0, 1], [1, 0, 0], [0, 1, 0]], [[0, 0, -1], [-1, 0, 0], [0, 1, 0]], [[1, 0, 0], [0, 0, -1], [0, 1, 0]], [[-1, 0, 0], [0, 0, 1], [0, 1, 0]]])
    for (const [a, b] of [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]) mesh.push(...[0, 1, 2].map((i) => (n[i] + u[i] * (a * 2 - 1) + v[i] * (b * 2 - 1)) / 2), ...n, a, b);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(mesh), gl.STATIC_DRAW);
  [["aP", 3, 0], ["aN", 3, 12], ["aU", 2, 24]].forEach(([n, s, o]) => { gl.enableVertexAttribArray(at(n)); gl.vertexAttribPointer(at(n), s, gl.FLOAT, false, 32, o); });
  const out = new Float32Array(N * F), inst = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, inst); gl.bufferData(gl.ARRAY_BUFFER, out.byteLength, gl.DYNAMIC_DRAW);
  [["iP", 3, 0], ["iS", 4, 12]].forEach(([n, s, o]) => { gl.enableVertexAttribArray(at(n)); gl.vertexAttribPointer(at(n), s, gl.FLOAT, false, F * 4, o); gl.vertexAttribDivisor(at(n), 1); });
  gl.enable(gl.DEPTH_TEST); gl.enable(gl.CULL_FACE); gl.clearColor(0, 0, 0, 1);

  /* ---------- Formations: lists of [x, y, z, size, height, red, light, tag] ---------- */
  const GLYPH = "01110 10001 10011 10101 11001 10001 01110|00100 01100 00100 00100 00100 00100 01110|01110 10001 00001 00010 00100 01000 11111|11111 00010 00100 00010 00001 10001 01110|00010 00110 01010 10010 11111 00010 00010|11111 10000 11110 00001 00001 10001 01110|00110 01000 10000 11110 10001 10001 01110|11111 00001 00010 00100 01000 01000 01000|01110 10001 10001 01110 10001 10001 01110|01110 10001 10001 01111 00001 00010 01100".split("|").map((g) => g.split(" "));
  const S = { wait: false, done: false, shelf: 0, tool: -1 };
  const hhmm = () => { const d = new Date(); return [d.getHours(), d.getMinutes()].map((v) => String(v).padStart(2, "0")).join(":"); };
  const block = (list, x, y, z, w, h, d, o = {}) => { for (let j = 0; j < h; j++) for (let k = 0; k < d; k++) for (let i = 0; i < w; i++) list.push([x + i - (w - 1) / 2, y + j + 0.5, z + k - (d - 1) / 2, o.s ?? 0.95, o.h ?? 1, o.red ?? 0, o.l ?? 1, o.tag ?? 0]); };
  const floor = (list, w, d, l = 0.55) => { for (let k = 0; k < d; k++) for (let i = 0; i < w; i++) list.push([i - (w - 1) / 2, -0.1, k - (d - 1) / 2, 0.95, 0.2, 0, l, 0]); };
  const FORM = {
    clock() {
      const text = hhmm(), lit = new Map(); let x = 0;
      for (const ch of text) { const g = ch === ":" ? ["0", "0", "1", "0", "1", "0", "0"] : GLYPH[+ch]; g.forEach((r, j) => [...r].forEach((v, i) => { if (v === "1") lit.set(`${x + i},${j}`, ch === ":" ? 2 : 1); })); x += g[0].length + 1; }
      const c = [], W = 51, D = 34, ox = (W - 25) >> 1, oz = 11;
      for (let k = 0; k < D; k++) for (let i = 0; i < W; i++) { const v = lit.get(`${i - ox},${k - oz}`); c.push([i - 25, v ? 0.75 : 0, k - oz - 3, 0.94, v ? 1.6 : 1, v ? 1 : 0, v ? 1 : 0.8, v === 2 ? 3 : v ? 2 : 1]); }
      return { c, hero: 1, yaw: 0, pitch: 57, at: [0, 0.4, 0], R: 12.6, H: 3.9, fw: 0.6, fh: 0.4, off: [0, 0.42], mob: { fw: 0.9, off: [0, 0.44] }, fog: [24, 15, 0.12], fogC: [0, 0, 0], L: [[-9.5, 2.4, 0, 1.5], [-3.5, 2.4, 0, 1.5], [3.5, 2.4, 0, 1.5], [9.5, 2.4, 0, 1.5]] };
    },
    city() {
      const c = []; floor(c, 19, 19);
      block(c, -4.5, 0, -4.5, 3, 5, 3); block(c, -4.5, 5, -4.5, 1, 1, 1, { l: 1.7, tag: 4 }); block(c, -5.5, 5, -5.5, 1, 1, 1, { l: 1.7, tag: 5 });
      block(c, 5, 0, -3.5, 3, 4, 3, { l: S.done ? 0.45 : 1 }); block(c, 5, 4, -3.5, 1, 1, 1, S.wait ? { red: 1, tag: 6, s: 1.5 } : { l: S.done ? 0.45 : 1.7, tag: S.done ? 0 : 4 });
      block(c, -4, 0, 5, 3, 3, 3); block(c, -4, 3, 5, 1, 1, 1, { l: 1.7, tag: 5 });
      block(c, 5, 0, 5, 3, 2, 3, { l: 0.42 });
      return { c, yaw: 45, pitch: 31, at: [0, 1.4, 0], R: 11.5, H: 9, fw: 0.45, fh: 0.8, off: [0.46, -0.03], mob: { fw: 0.95, fh: 0.42, off: [0, 0.4] }, fog: [13, 13, 0.55], fogC: [0, 0, 0], L: S.wait ? [[5, 6.6, -3.5, 3.4], [7.4, 2.5, -0.5, 1]] : [],
        labels: [[-4.5, 8, -4.5, "VoidBar", "Working"], [5, S.wait ? 7 : 6.3, -3.5, "skillforge", S.wait ? "Needs you" : S.done ? "Done" : "Working", S.wait ? "hot" : S.done ? "off" : ""], [-4, 5.7, 5, "fitgym", "Thinking"], [5, 3.1, 5, "BLEmap", "Done", "off"]] };
    },
    bars() {
      const c = []; floor(c, 21, 11);
      [[-6, 38], [0, 91], [6, 47]].forEach(([x, v]) => { const lit = Math.ceil(v / 100 * 12), hot = v >= 80; for (let j = 0; j < 12; j++) block(c, x, j, 0, 2, 1, 2, j < lit ? { red: hot ? 1 : 0, l: hot ? 1 : 1.15, tag: hot ? 7 : 0 } : { l: 0.3 }); });
      return { c, yaw: 28, pitch: 17, at: [0, 5.6, 0], R: 10.5, H: 9, fw: 0.42, fh: 0.8, off: [0.48, -0.06], mob: { fw: 0.84, fh: 0.38, off: [0, 0.36] }, fog: [14, 9, 0.5], fogC: [0, 0, 0], L: [[0, 11.8, 2, 2.2], [0, 6, 3, 2], [-2.5, 3, 2, 1.2], [2.5, 3, 2, 1.2]],
        labels: [[-6, 13, 0, "Personal", "38%"], [0, 13, 0, "Work", "91%", "hot"], [6, 13, 0, "Codex", "47%"]] };
    },
    tray() {
      const c = []; floor(c, 23, 17, 0.5);
      block(c, 0, 0, -4, 13, 3, 1); block(c, -6, 0, 0.5, 1, 3, 8); block(c, 6, 0, 0.5, 1, 3, 8); block(c, 0, 0, 5, 13, 1, 1);
      const spots = [[-3.5, 0.5], [0, -0.5], [3.5, 1], [0, 2.7]];
      spots.forEach(([x, z], i) => { if (i < S.shelf) block(c, x, 0, z, 2, 2, 2, { red: 1, tag: 8 }); });
      if (S.shelf < 4) block(c, spots[S.shelf][0], 6.5, spots[S.shelf][1], 2, 2, 2, S.shelf ? { l: 1.3, tag: 9 } : { red: 1, tag: 9 });
      return { c, yaw: 32, pitch: 33, at: [0, 2.6, 0], R: 10, H: 8, fw: 0.44, fh: 0.75, off: [0.46, 0], mob: { fw: 0.9, fh: 0.42, off: [0, 0.4] }, fog: [14, 12, 0.5], fogC: [0, 0, 0], L: S.shelf ? spots.slice(0, S.shelf).map(([x, z]) => [x, 2.8, z, 1.8]) : [[-3.5, 5.2, 0.5, 2.6]] };
    },
    keys() {
      const c = []; floor(c, 21, 21, 0.4);
      for (let k = 0; k < 16; k++) { const on = k === S.tool, x = (k % 4) * 4 - 6, z = Math.floor(k / 4) * 4 - 6; block(c, x, on ? 0.9 : 0, z, 3, 1, 3, { red: on ? 1 : 0, l: on ? 1 : 1.05, s: 0.97, tag: on ? 8 : 0 }); }
      const x = (S.tool % 4) * 4 - 6, z = Math.floor(S.tool / 4) * 4 - 6;
      return { c, yaw: 36, pitch: 43, at: [0, 0, 0], R: 11.5, H: 8, fw: 0.42, fh: 0.75, off: [0.5, 0], mob: { fw: 0.9, fh: 0.42, off: [0, 0.4] }, fog: [14, 14, 0.5], fogC: [0, 0, 0], L: S.tool >= 0 ? [[x, 3.2, z, 3.4]] : [] };
    },
    arrow() {
      const c = []; floor(c, 21, 13, 0.5);
      ["000111000", "000111000", "000111000", "000111000", "111111111", "011111110", "001111100", "000111000", "000010000"].forEach((r, j) => [...r].forEach((v, i) => { if (v === "1") for (const z of [-0.5, 0.5]) c.push([i - 4, 11.6 - j, z, 0.95, 1, 1, 1, 10]); }));
      block(c, -5, 0, 0, 5, 1, 6); block(c, 5, 0, 0, 5, 1, 6); block(c, 0, 0, -2.5, 5, 1, 1); block(c, 0, 0, 2.5, 5, 1, 1);
      return { c, yaw: 27, pitch: 20, at: [0, 5.4, 0], R: 10, H: 8.6, fw: 0.42, fh: 0.8, off: [0.48, -0.02], mob: { fw: 0.9, fh: 0.42, off: [0, 0.4] }, fog: [14, 10, 0.5], fogC: [0, 0, 0], L: [[0, 2.4, 0, 2.6], [0, 7, 2.6, 0.8], [-3, 5, 2, 0.6]] };
    },
    rest() { const f = FORM.arrow(); return { ...f, c: f.c.map((v) => [v[0], v[1], v[2], v[3], v[4], v[5], v[6] * 0.12, 0]), L: [] }; },
  };

  /* ---------- Moving between them ---------- */
  const cur = new Float32Array(N * F), from = new Float32Array(N * F), to = new Float32Array(N * F), delay = new Float32Array(N), lift = new Float32Array(N), tag = new Uint8Array(N), rnd = Float32Array.from({ length: N }, () => Math.random());
  let name = "clock", form = FORM.clock(), t0 = -1e9, dur = 1, busy = 0, cam = null, camFrom = null;
  // The clock stands exactly between the menu bar and the headline.
  const h1 = document.querySelector("h1"), bar = document.querySelector(".bar"); let room = [0.42, 0.4];
  const measure = () => { const a = bar.offsetHeight, b = h1.getBoundingClientRect().top + scrollY; room = [1 - (a + b) / H, Math.max(0.1, ((b - a) / H) * 0.72)]; };
  const flatten = (f) => { const m = f.mob && W < 900 ? { ...f.mob } : {}; if (f.hero) { m.off = [0, room[0]]; m.fh = room[1]; } const L = [...f.L]; while (L.length < 5) L.push([0, 0, 0, 0]); return [f.yaw, f.pitch, ...f.at, f.R, f.H, m.fw ?? f.fw, m.fh ?? f.fh, ...(m.off ?? f.off), ...f.fog, ...f.fogC, ...L.flat()]; };
  function build(next, soft) {
    form = FORM[next](); const same = next === name && soft; name = next; from.set(cur);
    const order = form.c.length;
    for (let i = 0; i < N; i++) {
      const v = form.c[i], o = i * F;
      if (v) { for (let k = 0; k < F; k++) to[o + k] = v[k]; tag[i] = v[7]; }
      else { const w = form.c[i % order]; to[o] = w[0]; to[o + 1] = -2; to[o + 2] = w[2]; to[o + 3] = 0; to[o + 4] = 1; to[o + 5] = 0; to[o + 6] = 0; tag[i] = 0; }
      const far = Math.abs(to[o] - from[o]) + Math.abs(to[o + 2] - from[o + 2]);
      delay[i] = same ? rnd[i] * 0.15 : rnd[i] * 0.45 + (to[o] + 12) * 0.008; lift[i] = same ? 0 : Math.min(6, far * 0.35) * (0.4 + rnd[i]);
    }
    camFrom = cam ? [...cam] : flatten(form); t0 = performance.now(); dur = same ? 0.45 : 1; busy = same ? 0.7 : 1.9; tags(); wake();
  }
  const ease = (k) => (k < 0.5 ? 4 * k * k * k : 1 - Math.pow(-2 * k + 2, 3) / 2);

  /* ---------- Frame ---------- */
  let W = 1, H = 1, raf = 0, sleep = false; const ptr = { x: 0, y: 0, sx: 0, sy: 0, on: 0, gx: 0, gz: 0 };
  function size() { W = canvas.clientWidth || innerWidth; H = canvas.clientHeight || innerHeight; const d = Math.min(devicePixelRatio || 1, 2); canvas.width = W * d; canvas.height = H * d; gl.viewport(0, 0, canvas.width, canvas.height); measure(); camFrom = cam = null; wake(); }
  function matrix(c) {
    const [yaw, pitch, ax, ay, az, R, HH, fw, fh] = c, a = W / H, t = Math.tan(rad(13)), y = rad(yaw + ptr.sx * (name === "clock" ? 2.5 : 5)), p = rad(pitch - ptr.sy * 2.5);
    const dist = Math.max(R / (t * a * fw), HH / (t * fh)), sy = Math.sin(y), cy = Math.cos(y), sp = Math.sin(p), cp = Math.cos(p);
    const r = [cy, 0, -sy], u = [-sy * sp, cp, -cy * sp], f = [sy * cp, sp, cy * cp], e = [ax + f[0] * dist, ay + f[1] * dist, az + f[2] * dist], dot = (v) => -(v[0] * e[0] + v[1] * e[1] + v[2] * e[2]);
    const n = Math.max(1, dist - 45), z = dist + 60, A = 1 / (t * a), B = 1 / t, C = -(z + n) / (z - n), Dd = -(2 * z * n) / (z - n);
    const V = [r[0], u[0], f[0], r[1], u[1], f[1], r[2], u[2], f[2]], T = [dot(r), dot(u), dot(f)];
    return { e, r, u, f, A, B, m: new Float32Array([V[0] * A, V[1] * B, V[2] * C, -V[2], V[3] * A, V[4] * B, V[5] * C, -V[5], V[6] * A, V[7] * B, V[8] * C, -V[8], T[0] * A, T[1] * B, T[2] * C + Dd, -T[2]]) };
  }
  function frame(now) {
    raf = 0; const t = (now - t0) / 1000, sec = reduce ? 0 : now / 1000, kc = reduce ? 1 : ease(clamp(t / (busy * 0.75)));
    const goal = flatten(form); cam = !camFrom || kc >= 1 ? goal : goal.map((g, i) => mix(camFrom[i], g, kc)); if (camFrom && camFrom.length !== goal.length) cam = goal;
    ptr.sx += (ptr.x - ptr.sx) * 0.06; ptr.sy += (ptr.y - ptr.sy) * 0.06;
    const M = matrix(cam), ox = cam[9], oy = cam[10], clockish = name === "clock";
    // Where the pointer meets the floor, for the swell that follows it.
    if (clockish && !reduce) {
      const nx = (ptr.x - ox) / M.A, ny = (-ptr.y - oy) / M.B, d = [0, 1, 2].map((i) => M.r[i] * nx + M.u[i] * ny - M.f[i]), q = -M.e[1] / d[1];
      ptr.gx += (M.e[0] + d[0] * q - ptr.gx) * 0.14; ptr.gz += (M.e[2] + d[2] * q - ptr.gz) * 0.14;
    }
    const odd = new Date().getSeconds() % 2;
    for (let i = 0; i < N; i++) {
      const o = i * F, k = reduce ? 1 : clamp((t - delay[i]) / dur), e = ease(k), arc = Math.sin(k * Math.PI) * lift[i];
      for (let j = 0; j < F; j++) cur[o + j] = out[o + j] = mix(from[o + j], to[o + j], e);
      out[o + 1] += arc;
      if (reduce || k < 1 && !clockish) continue;
      const x = out[o], z = out[o + 2];
      switch (tag[i]) {
        case 1: case 2: case 3: {
          const w = Math.sin(x * 0.34 + sec * 0.9) * Math.cos(z * 0.42 - sec * 0.7) * 0.22, b = ptr.on * Math.exp(-((x - ptr.gx) ** 2 + (z - ptr.gz) ** 2) / 7);
          out[o + 1] += (w * (tag[i] === 1 ? 1 : 0.35) + b * 1.1) * e; out[o + 6] += b * 0.5 * e; if (tag[i] === 3 && odd) out[o + 1] -= 0.7 * e; break;
        }
        case 4: out[o + 1] += Math.max(0, Math.sin(sec * 2.6)) * 0.7; break;
        case 5: out[o + 1] += Math.max(0, Math.sin(sec * 1.7 + 2)) * 0.5; break;
        case 6: out[o + 1] += 0.25 + Math.abs(Math.sin(sec * 3)) * 0.7; break;
        case 7: out[o + 6] = 0.86 + Math.sin(sec * 3) * 0.14; break;
        case 9: out[o + 1] += Math.sin(sec * 1.6) * 0.45; break;
        case 10: out[o + 1] += Math.sin(sec * 1.8) * 0.55; break;
      }
    }
    gl.bufferSubData(gl.ARRAY_BUFFER, 0, out); gl.uniformMatrix4fv(U.M, false, M.m); gl.uniform2f(U.off, ox, oy);
    gl.uniform4f(U.fog, cam[11], cam[12], cam[13], 0); gl.uniform3f(U.fogC, cam[14], cam[15], cam[16]); gl.uniform4fv(U.L, new Float32Array(cam.slice(17, 37)));
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT); gl.drawArraysInstanced(gl.TRIANGLES, 0, 30, N);
    (form.labels || []).forEach((l, i) => {
      const el = labels.children[i]; if (!el) return; const m = M.m, cx = m[0] * l[0] + m[4] * l[1] + m[8] * l[2] + m[12], cy = m[1] * l[0] + m[5] * l[1] + m[9] * l[2] + m[13], cw = m[3] * l[0] + m[7] * l[1] + m[11] * l[2] + m[15];
      el.style.transform = `translate(-50%,-100%) translate(${(((cx / cw + ox) + 1) / 2) * W}px,${((1 - (cy / cw + oy)) / 2) * H}px)`;
    });
    if (!reduce && !sleep) raf = requestAnimationFrame(frame);
  }
  function wake() { if (!raf && !document.hidden) raf = requestAnimationFrame(frame); }
  function tags() { labels.innerHTML = (form.labels || []).map((l) => `<span class="${l[5] || ""}"><b>${l[3]}</b>${l[4]}</span>`).join(""); labels.classList.remove("in"); void labels.offsetWidth; labels.classList.add("in"); }

  /* ---------- What drives it ---------- */
  // The canvas may get its styles after this script runs, so its own size decides.
  new ResizeObserver(size).observe(canvas); addEventListener("load", () => { measure(); wake(); }); document.addEventListener("visibilitychange", wake);
  if (matchMedia("(hover: hover)").matches) {
    addEventListener("pointermove", (e) => { ptr.x = (e.clientX / W) * 2 - 1; ptr.y = (e.clientY / H) * 2 - 1; ptr.on = 1; }, { passive: true });
    document.documentElement.addEventListener("pointerleave", () => { ptr.on = 0; ptr.x = ptr.y = 0; });
  }
  addEventListener("vb", (e) => { const was = JSON.stringify(S); Object.assign(S, e.detail); if (JSON.stringify(S) !== was && { city: 1, tray: 1, keys: 1 }[name]) build(name, true); });
  let minute = hhmm(); setInterval(() => { if (hhmm() !== minute) { minute = hhmm(); if (name === "clock") build("clock", true); } else if (reduce) wake(); }, 1000);
  const sections = [...document.querySelectorAll("[data-form]")];
  const io = new IntersectionObserver((es) => es.forEach((e) => { if (e.isIntersecting && e.target.dataset.form !== name) build(e.target.dataset.form); }), { rootMargin: "-50% 0px -49% 0px" });
  sections.forEach((s) => io.observe(s));
  size(); document.fonts?.ready.then(() => { measure(); wake(); });
  // The first build: cubes rise out of the dark and settle into the time.
  form.c.forEach((v, i) => { const o = i * F; cur.set([v[0] * 1.5, -9 - rnd[i] * 8, v[2] * 1.5, 0, 1, v[5], 0], o); });
  build("clock"); document.documentElement.classList.add("has-cubes");
})();
