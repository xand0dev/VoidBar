// VoidBar site: the notch at the top of the page opens into the real panel,
// and the agents scene draws sessions as isometric cube buildings.
(() => {
  "use strict";
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;

  /* ---------- The notch demo ---------- */
  const demo = document.querySelector("[data-demo]");
  if (demo) {
    const notch = document.querySelector("[data-notch]");
    const panel = demo.querySelector(".panel");
    const shots = [...panel.querySelectorAll("img")];
    const tabs = [...demo.querySelectorAll("[data-tab]")];
    const caption = demo.querySelector("[data-caption]");

    const setOpen = (open) => {
      demo.classList.remove("intro-play");
      demo.classList.toggle("open", open);
      notch.setAttribute("aria-expanded", String(open));
    };
    const show = (name) => {
      shots.forEach((img) => img.classList.toggle("on", img.dataset.shot === name));
      tabs.forEach((t) => t.setAttribute("aria-pressed", String(t.dataset.tab === name)));
      const t = tabs.find((t) => t.dataset.tab === name);
      if (caption && t) caption.textContent = t.dataset.note || "";
      shots.forEach((img) => { if (img.dataset.shot === name && img.loading === "lazy") img.loading = "eager"; });
    };

    notch.addEventListener("click", () => setOpen(!demo.classList.contains("open")));
    tabs.forEach((t) => t.addEventListener("click", () => { setOpen(true); show(t.dataset.tab); }));

    // The page starts open; CSS pours the panel out of the notch once on load.
    show("overview");
  }

  /* ---------- The "everything else" list previews ---------- */
  const tools = document.querySelector("[data-tools]");
  if (tools) {
    const imgs = [...tools.querySelectorAll(".frame img")];
    const items = [...tools.querySelectorAll("[data-tool]")];
    const pick = (name) => {
      imgs.forEach((i) => i.classList.toggle("on", i.dataset.shot === name));
      items.forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.tool === name)));
    };
    items.forEach((b) => {
      b.addEventListener("click", () => pick(b.dataset.tool));
      b.addEventListener("pointerenter", (e) => { if (e.pointerType === "mouse") pick(b.dataset.tool); });
      b.addEventListener("focus", () => pick(b.dataset.tool));
    });
  }

  /* ---------- The agents scene ---------- */
  const canvas = document.querySelector("[data-agents]");
  if (canvas) agentsScene(canvas, document.querySelector("[data-agent-labels]"));

  function agentsScene(canvas, labelsEl) {
    const ctx = canvas.getContext("2d");
    const FACES = {
      floor: ["#0F1012", "#0B0C0E", "#08090A"],
      graphite: ["#26282D", "#16171A", "#0B0C0E"],
      graphiteHi: ["#2F3236", "#1C1E21", "#101113"],
      dim: ["#303338", "#1D1F23", "#131417"],
      red: ["#FF2A2A", "#8E0A10", "#5A0609"],
      silver: ["#C9CDD3", "#80858C", "#4A4E55"],
    };
    // Sessions as buildings. x/z on the floor grid, w/d footprint, h storeys.
    const sites = [
      { name: "VoidBar", state: "working", note: "Edit · AgentFigure.swift", x: -4, z: -3, w: 3, d: 2, h: 5 },
      { name: "skillforge", state: "needs", note: "wants to run prisma migrate", x: 2, z: -4, w: 2, d: 2, h: 4 },
      { name: "fitgym", state: "thinking", note: "reading your prompt", x: -3, z: 2, w: 2, d: 2, h: 3 },
      { name: "BLEmap", state: "done", note: "finished 2 min ago", x: 3, z: 2, w: 2, d: 2, h: 2 },
    ];
    const R = 8;
    let rnd = 404;
    const rand = () => ((rnd = (rnd * 1664525 + 1013904223) >>> 0) / 4294967296);

    const floor = [];
    for (let x = -R; x <= R; x++) for (let z = -R; z <= R; z++) {
      const dist = Math.hypot(x, z);
      if (dist > R + 0.5) continue;
      floor.push({ x, z, y: -0.22, h: 0.22, faces: FACES.floor, fade: Math.max(0, 1 - Math.pow(dist / (R + 0.5), 2.2)) });
    }
    const blocks = [];
    sites.forEach((s) => {
      for (let i = 0; i < s.w; i++) for (let j = 0; j < s.d; j++) {
        const cx = (i + 0.5) / s.w - 0.5, cz = (j + 0.5) / s.d - 0.5;
        const core = 1 - Math.min(1, Math.hypot(cx, cz) * 1.1);
        const h = Math.max(1, Math.round(s.h * (0.55 + 0.45 * core) - rand() * 0.8));
        for (let y = 0; y < h; y++) {
          let faces = s.state === "done" ? FACES.dim : (y + i + j) % 3 === 0 ? FACES.graphiteHi : FACES.graphite;
          blocks.push({ x: s.x + i, z: s.z + j, y, h: 1, faces, site: s });
        }
      }
      s.top = Math.max(...blocks.filter((b) => b.site === s).map((b) => b.y + 1));
    });

    // Agents: silver cubes walk around working sessions; the one that needs
    // you sits on its roof in red.
    const agents = [];
    sites.forEach((s) => {
      if (s.state === "working") for (let k = 0; k < 3; k++) agents.push({ site: s, t: rand() * 4, speed: 0.12 + rand() * 0.06, color: FACES.silver });
      if (s.state === "thinking") agents.push({ site: s, t: rand() * 4, speed: 0.05, color: FACES.silver });
      if (s.state === "needs") agents.push({ site: s, roof: true, color: FACES.red });
    });
    const perimeter = (s, t) => {
      // t in [0, 4): walk the rectangle one cell outside the footprint
      const x0 = s.x - 0.75, x1 = s.x + s.w - 0.25, z0 = s.z - 0.75, z1 = s.z + s.d - 0.25;
      const side = Math.floor(t) % 4, f = t - Math.floor(t);
      if (side === 0) return [x0 + (x1 - x0) * f, z0];
      if (side === 1) return [x1, z0 + (z1 - z0) * f];
      if (side === 2) return [x1 - (x1 - x0) * f, z1];
      return [x0, z1 - (z1 - z0) * f];
    };

    const labels = sites.map((s) => {
      const el = document.createElement("div");
      el.className = "site-label s-" + s.state;
      el.innerHTML = `<b>${s.name}</b><span>${{ working: "Working", needs: "Needs you", thinking: "Thinking", done: "Done" }[s.state]}</span>`;
      labelsEl.appendChild(el);
      return el;
    });

    let W = 0, H = 0, unit = 20, ox = 0, oy = 0;
    function resize() {
      const r = canvas.getBoundingClientRect();
      W = r.width; H = r.height;
      const dpr = Math.min(2, devicePixelRatio || 1);
      canvas.width = Math.round(W * dpr); canvas.height = Math.round(H * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      unit = Math.min(W / ((2 * R + 2) * 0.866 * 1.18), H / ((2 * R + 2) * 0.5 + 6)) ;
      ox = W / 2; oy = H * 0.52;
    }
    const A = () => unit * 0.866, B = () => unit * 0.5;
    const project = (x, y, z) => [ox + (x - z) * A(), oy + (x + z) * B() - y * unit];

    function cube(x, y, z, size, height, faces, alpha = 1) {
      // (x, z) is the cell's back corner; draw a box of `size` footprint.
      const a = A() * size, b = B() * size, hh = height * unit;
      const [cx, cy] = project(x + size / 2, y + height, z + size / 2); // top centre
      ctx.globalAlpha = alpha;
      ctx.fillStyle = faces[1];
      ctx.beginPath(); ctx.moveTo(cx - a, cy); ctx.lineTo(cx, cy + b); ctx.lineTo(cx, cy + b + hh); ctx.lineTo(cx - a, cy + hh); ctx.closePath(); ctx.fill();
      ctx.fillStyle = faces[2];
      ctx.beginPath(); ctx.moveTo(cx + a, cy); ctx.lineTo(cx, cy + b); ctx.lineTo(cx, cy + b + hh); ctx.lineTo(cx + a, cy + hh); ctx.closePath(); ctx.fill();
      ctx.fillStyle = faces[0];
      ctx.beginPath(); ctx.moveTo(cx, cy - b); ctx.lineTo(cx + a, cy); ctx.lineTo(cx, cy + b); ctx.lineTo(cx - a, cy); ctx.closePath(); ctx.fill();
      if (faces !== FACES.floor) {
        ctx.strokeStyle = faces === FACES.red ? "rgba(255,120,110,.55)" : "rgba(74,78,85,.55)";
        ctx.lineWidth = 0.75;
        ctx.beginPath(); ctx.moveTo(cx - a, cy); ctx.lineTo(cx, cy - b); ctx.lineTo(cx + a, cy); ctx.stroke();
      }
      ctx.globalAlpha = 1;
    }

    function glow(x, y, z, r, a) {
      const [gx, gy] = project(x, y, z);
      const g = ctx.createRadialGradient(gx, gy, 0, gx, gy, r * unit);
      g.addColorStop(0, `rgba(224,16,26,${a})`);
      g.addColorStop(1, "rgba(224,16,26,0)");
      ctx.fillStyle = g;
      ctx.fillRect(gx - r * unit, gy - r * unit, r * unit * 2, r * unit * 2);
    }

    let last = performance.now(), running = false, raf = 0;
    function draw(now) {
      const dt = Math.min(0.05, (now - last) / 1000); last = now;
      ctx.clearRect(0, 0, W, H);
      floor.forEach((f) => cube(f.x, f.y, f.z, 0.94, f.h, f.faces, f.fade));
      const needs = sites.find((s) => s.state === "needs");
      const breathe = reduce ? 1 : 0.7 + 0.3 * Math.sin(now / 640);
      glow(needs.x + needs.w / 2, 0, needs.z + needs.d / 2, 4.2, 0.22 * breathe);

      const items = blocks.map((b) => ({ k: b.x + b.z + b.y * 0.01, draw: () => cube(b.x + 0.03, b.y, b.z + 0.03, 0.94, 0.94, b.faces) }));
      agents.forEach((ag) => {
        if (ag.roof) {
          const s = ag.site, x = s.x + s.w / 2 - 0.3, z = s.z + s.d / 2 - 0.3, y = s.top + 0.05;
          items.push({ k: x + z + 100, draw: () => { glow(x + 0.3, y + 0.3, z + 0.3, 1.6, 0.55 * breathe); cube(x, y, z, 0.6, 0.6, FACES.red); } });
          return;
        }
        if (!reduce) ag.t = (ag.t + ag.speed * dt * 4) % 4;
        const [x, z] = perimeter(ag.site, ag.t);
        const hop = reduce ? 0 : Math.abs(Math.sin(now / 170 + ag.t * 9)) * 0.12;
        items.push({ k: x + z + 0.5, draw: () => cube(x - 0.17, hop, z - 0.17, 0.34, 0.34, ag.color) });
      });
      items.sort((p, q) => p.k - q.k).forEach((i) => i.draw());

      sites.forEach((s, i) => {
        const [lx, ly] = project(s.x + s.w / 2, s.top + 1.2, s.z + s.d / 2);
        labels[i].style.transform = `translate(${lx}px, ${ly}px) translate(-50%, -100%)`;
      });
      if (running && !reduce) raf = requestAnimationFrame(draw);
    }

    resize();
    new ResizeObserver(() => { resize(); if (!running || reduce) draw(performance.now()); }).observe(canvas);
    let inView = false;
    new IntersectionObserver(([e]) => {
      inView = e.isIntersecting;
      if (e.isIntersecting && !running && !document.hidden) { running = true; last = performance.now(); raf = requestAnimationFrame(draw); }
      else if (!e.isIntersecting) { running = false; cancelAnimationFrame(raf); }
    }).observe(canvas);
    document.addEventListener("visibilitychange", () => {
      if (document.hidden) { running = false; cancelAnimationFrame(raf); }
      else if (inView && !running) { running = true; last = performance.now(); raf = requestAnimationFrame(draw); }
    });
    draw(performance.now());
  }
})();
