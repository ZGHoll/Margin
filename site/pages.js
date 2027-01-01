// The pages of the new look (look.js has the motion and the pieces; app.js the data and the sums).
(function () {
  "use strict";
  const K = window.MarginKit;
  if (!K) return;
  const { A, $, $$, calmQ, phoneQ, touch, clamp, wait, esc, plural, Spring, run, picture, painting, scale, spot, M, nb, G, pct, hm, hs, TIMES, iconUrl, ico, nameOf, tip, named, pic, store, prefs, keepPrefs,
    today, visits, lastDay, md, since, month, history, extras, Seg, ARROW, Arrow, Rows, Stage, sheet, popover, rest, hover, said, copy, table, page, pages, wants } = K;
  const phone = () => phoneQ.matches;
  const cnt = v => A.count(v).replace(/\.0$/, "");
  const cutOf = s => A.houseCut(s.house);
  const sig = (...x) => JSON.stringify(x);
  const base = s => [A.key(), A.region, s.buyBasis, s.sellBasis, s.cut, Object.keys(A.icons.icons).length, !!A.sales];
  const row = (thumb, name, sub, value, cls) => `<button type="button" class="k-row"><span class="k-t">${thumb}</span><span class="k-nm"><b>${name}</b><span class="k-soft">${sub}</span></span><span class="k-v ${cls || ""}">${value}</span></button>`;
  const foot = (...x) => `<div class="k-ft">${x.join("")}</div>`;
  const btn = (label, attr, cls) => `<button type="button" class="k-btn ${cls === undefined ? "nv" : cls}" ${attr || ""}>${label}</button>`;
  const code = r => "MARGIN1;house=" + A.place() + ";" + r;

  // ------------------------------------------------------------------ dungeons: pictures, records
  const FOCUS = { "Stratholme: Live": 58, "Stratholme: Undead": 30, "Blackrock Spire: Lower": 34, "Blackrock Spire: Upper": 62, "Dire Maul: North": 30, "Dire Maul: East": 50, "Dire Maul: West": 74,
    "Scarlet Monastery: Cathedral": 35, "Scarlet Monastery: Armory": 45, "Scarlet Monastery: Library": 56, "Scarlet Monastery: Graveyard": 66, Scholomance: 55 };
  const focus = n => FOCUS[n] === undefined ? 50 : FOCUS[n];
  const who = c => (/^[AEIOU]/.test(c) ? "an " : "a ") + c.charAt(0) + c.slice(1).toLowerCase();
  function record(boards, name) {   // this week's fastest full clear, solo runs and parties alike
    const w = boards && boards.dungeons && boards.dungeons[name] && boards.dungeons[name].week;
    if (!boards) return "";
    const f = w && (w.fast || [])[0], p = w && (w.party || [])[0];
    if (!f && !p) return "Nobody has cleared it on the boards this week yet.";
    const one = f && `${A.clock(f[4])}, by ${f[0] ? esc(f[0]) : "a Margin player" + (f[1] ? " (" + f[1].charAt(0) + f[1].slice(1).toLowerCase() + ")" : "")}`, all = p && `${A.clock(p[4])}, by ${p[0] ? "&lt;" + esc(p[0]) + "&gt;" : "a mixed party"}`;
    return !f || (p && p[4] <= f[4]) ? `This week's fastest clear is ${all}.` : `This week's fastest clear is ${one}.${p ? ` Fastest full party: ${all}.` : ""}`;
  }
  const EACH = "an hour, per player", three = (what, rows) => rows.length ? `${what}: ${rows.slice(0, 3).map(x => `<span${x.d === undefined ? "" : ` data-h="${x.d}"`}>${x.id ? tip(x.id, x.n || x.name, x.rq) : esc(x.n || x.name)}</span>`).join(", ")}` : "";
  const dropRows = (dj, top, n) => (top || []).slice(0, n || 5).map(x => {
    const it = (dj.items || {})[String(x[0])] || [nameOf(x[0]), 1];
    return { id: x[0], n: it[0], rq: it[1], q: x[1] >= 10 ? Math.round(x[1]) : x[1] >= 1 ? x[1].toFixed(1) : (x[1] * 100 < 1 ? "under 1" : Math.round(x[1] * 100)) + "% chance", w: M(x[2]) };
  });
  const timed = r => r.real ? `The time and gold come from ${plural(r.real.group || 3, "full clear")} by players.` : "The time and gold are estimates until players record three full clears.";

  // ------------------------------------------------------------------ farm routes: the loop as a picture, and the map
  const loopIcon = (() => {   // a route's own shape, as its icon
    const kept = {};
    return r => kept[r.id] || (kept[r.id] = (() => {
      const X = r.waypoints.map(p => p[0]), Y = r.waypoints.map(p => p[1] * 0.66), x0 = Math.min(...X), x1 = Math.max(...X), y0 = Math.min(...Y), y1 = Math.max(...Y), k = 34 / Math.max(x1 - x0, y1 - y0, 0.1);
      const at = i => ((X[i] - (x0 + x1) / 2) * k + 22).toFixed(1) + " " + ((Y[i] - (y0 + y1) / 2) * k + 22).toFixed(1);
      return `<svg class="k-loop" viewBox="0 0 44 44" aria-hidden="true"><path d="M${X.map((_, i) => at(i)).join("L")}Z"/></svg>`;
    })());
  })();
  const nodesOf = (rd, r, s) => Object.keys(r.mix).sort((a, b) => r.mix[b] - r.mix[a]).map((n, d) => {
    const info = rd.nodes[n] || {}, p = info.item && A.priceFor(A.data, s.house, info.item, "p25", false);
    return { d, node: n, id: info.item, n, q: Math.round(r.mix[n] * 100) + "% of nodes", w: p ? M(p.price * 1e4) : '<span class="k-soft">none listed</span>', part: r.mix[n] };
  }).filter(x => x.part >= 0.03).slice(0, 6);
  // The zone's map, sized and placed so the loop fills the free part of the stage, with the loop on top of it
  function mapArt(x, art, el, top, bottom, left) {
    const r = x.route, W = el.clientWidth || 700, H = el.clientHeight || 700, RATIO = 616 / 934, wp = r.waypoints, X = wp.map(p => p[0]), Y = wp.map(p => p[1]);
    const x0 = Math.min(...X), x1 = Math.max(...X), y0 = Math.min(...Y), y1 = Math.max(...Y), free = W - (left || 0), aw = free - (phone() ? 52 : 150), ah = Math.max(120, H - top - bottom);
    const mw = Math.min(aw / Math.max(0.05, (x1 - x0) / 100), ah / Math.max(0.05, (y1 - y0) / 100 * RATIO), r.stands ? Math.max(free * 3, 2400) : Math.max(free * 1.9, 1500)), mh = mw * RATIO;
    let L = (phone() ? W / 2 : (left || 0) + free / 2 + (left ? 0 : 26)) - (x0 + x1) / 200 * mw, T = top + ah / 2 - (y0 + y1) / 200 * mh;
    if (phone()) {   // the map's edges don't fade there: a loop by the coast moves over a little, so the picture still fills the screen
      if (mw > W) L = L > 0 ? Math.max(0, Math.min(L, 14 - x0 / 100 * mw)) : L < W - mw ? Math.min(W - mw, Math.max(L, W - 14 - x1 / 100 * mw)) : L;
      if (T > 0) T = Math.max(0, Math.min(T, 10 - y0 / 100 * mh));
    }
    const pts = wp.map(p => [L + p[0] / 100 * mw, T + p[1] / 100 * mh]);
    const kinds = Object.keys(r.mix || {}).sort((a, b) => r.mix[b] - r.mix[a]), size = pts.length > 90 ? 3 : pts.length > 45 ? 3.8 : 4.8, file = A.zoneArt(art, r.zone);
    const h = Math.max(H * 0.5, Math.min(H, T + y1 / 100 * mh + 110));
    const at = [0];
    for (let n = 1; n <= pts.length; n++) { const a = pts[n - 1], b = pts[n % pts.length]; at[n] = at[n - 1] + Math.hypot(b[0] - a[0], b[1] - a[1]); }
    x.loop = { stands: r.stands ? r.stands.map(p => [L + p[0] / 100 * mw, T + p[1] / 100 * mh]) : null, low: H - bottom, pts, at, W, H, size, kind: pts.map((p, n) => kinds.indexOf((r.point_nodes || [])[n])), far: at[pts.length], me: 0, pick: 0 };
    return `<div class="k-pw k-map" style="height:${h.toFixed(0)}px">${file ? `<div class="k-zone${phone() ? (L > 0 || L + mw < W ? " k-nar" : "") + (T + mh < H ? " k-end" : "") : ""}" data-pic="${file}" style="left:${L.toFixed(1)}px;top:${T.toFixed(1)}px;width:${mw.toFixed(1)}px;height:${mh.toFixed(1)}px"></div>` : ""}</div><canvas class="k-rt" aria-hidden="true"></canvas>`;
  }
  // The loop draws itself, a dot walks it, and what one loop pays counts up with it. On a canvas of its own: the map
  // under it is never painted again.
  let walking = () => {};
  function drawLoop(cv) {
    const o = cv.loop, c = cv.getContext("2d"), px = Math.min(window.devicePixelRatio || 1, 2), P = o.pts, n = P.length, grey = document.documentElement.dataset.theme === "graphite";
    const line = grey ? "#f0f0f0" : "#ebcf8a", dark = grey ? "#161616" : "#131929", idle = grey ? "#404040" : "#303b5c";
    if (cv.width !== Math.round(o.W * px)) { cv.width = Math.round(o.W * px); cv.height = Math.round(o.H * px); cv.style.width = o.W + "px"; cv.style.height = o.H + "px"; }
    c.setTransform(px, 0, 0, px, 0, 0);
    c.clearRect(0, 0, o.W, o.H);
    if (o.stands) {   // where the beasts stand, quietly under the loop, and gone where the words begin
      c.fillStyle = grey ? "#fff" : "#f4e6bf"; c.strokeStyle = dark; c.lineWidth = 1.4;
      for (const p of o.stands) { const a = Math.min(1, (o.low + 26 - p[1]) / 26); if (a <= 0) continue; c.globalAlpha = 0.62 * a; c.beginPath(); c.arc(p[0], p[1], 2.7, 0, 6.2832); c.stroke(); c.fill(); }
      c.globalAlpha = 1;
    }
    let x = P[0][0], y = P[0][1];
    c.beginPath(); c.moveTo(x, y);
    for (let k = 1; k <= n && o.at[k - 1] < o.far; k++) {
      const a = P[k - 1], b = P[k % n], t = Math.min(1, (o.far - o.at[k - 1]) / Math.max(0.001, o.at[k] - o.at[k - 1]));
      c.lineTo(x = a[0] + (b[0] - a[0]) * t, y = a[1] + (b[1] - a[1]) * t);
    }
    c.lineJoin = c.lineCap = "round";
    c.globalAlpha = 0.8; c.strokeStyle = dark; c.lineWidth = 7; c.stroke();
    c.globalAlpha = 1; c.strokeStyle = line; c.lineWidth = 3.4; c.stroke();
    for (let k = 0; k < n; k++) {
      const by = o.far - o.at[k] + 1, hit = by >= 0, lit = o.pick && o.kind[k] === o.of, bump = hit ? clamp(1 - by / 70, 0, 1) * (o.me ? 1 : 0) : 0;   // (each stop swells a little as the dot passes)
      c.globalAlpha = lit ? 1 : 1 - 0.75 * o.pick;
      c.fillStyle = lit ? "#fff" : hit ? line : idle; c.strokeStyle = hit ? dark : line; c.lineWidth = 1.6;
      c.beginPath(); c.arc(P[k][0], P[k][1], o.size * (1 + 0.55 * bump + (lit ? 0.25 * o.pick : 0)), 0, 6.2832); c.fill(); c.stroke();
    }
    if (o.me) { c.globalAlpha = o.me; c.fillStyle = "#fff"; c.strokeStyle = dark; c.lineWidth = 2.5; c.beginPath(); c.arc(x, y, 6.5, 0, 6.2832); c.fill(); c.stroke(); }
    c.globalAlpha = 1;
  }
  new MutationObserver(() => $$("canvas.k-rt").forEach(cv => { if (cv.loop) drawLoop(cv); })).observe(document.documentElement, { attributes: true, attributeFilter: ["data-theme"] });
  function walk(l, x, count) {
    walking();
    const cv = $(".k-rt", l);
    if (!cv) return;
    const o = cv.loop = cv.loop || x.loop, len = o.at[o.pts.length];
    o.far = 0; o.me = 1;
    drawLoop(cv);
    walking = run(clamp(1500 + o.pts.length * 9, 1700, 3000), t => {
      const e = t < 0.5 ? 2 * t * t : 1 - (2 - 2 * t) ** 2 / 2;
      o.far = len * e;
      o.me = t > 0.93 ? (1 - t) / 0.07 : 1;
      drawLoop(cv);
      if (count) count(e);
    }, () => { o.me = 0; o.far = len; drawLoop(cv); });
  }
  function lightNodes(l) {   // pointing at a herb lights its own stops
    const cv = $(".k-rt", l);
    if (!cv || l.lit) return;
    l.lit = true;
    const s = new Spring(v => { cv.loop.pick = v; drawLoop(cv); }, 0, 24);
    s.end = 0.004;
    $$("[data-h]", l).forEach(t => {
      t.addEventListener("pointerenter", () => { cv.loop.of = +t.dataset.h; s.go(1); });
      t.addEventListener("pointerleave", () => s.go(0));
    });
  }

  // ------------------------------------------------------------------ a line of days, with a day to point at
  // vals: one number a day from day `first`; o: {zero, unit(v), h}
  function line(el, vals, first, o) {
    o = o || {};
    const W = el.clientWidth || 300, H = o.h || 120, n = vals.length - 1, lo = Math.min(...vals, o.zero ? 0 : Infinity), hi = Math.max(...vals, o.zero ? 0 : -Infinity), X = k => 3 + (W - 9) * k / Math.max(1, n), Y = v => H - 6 - (H - 14) * (hi > lo ? (v - lo) / (hi - lo) : 0.5);
    const d = vals.map((v, k) => (k ? "L" : "M") + X(k).toFixed(1) + " " + Y(v).toFixed(1)).join("");
    el.innerHTML = `<svg viewBox="0 0 ${W} ${H}" width="${W}" height="${H}" aria-hidden="true"><path class="g" d="M0 ${(o.zero ? Y(0) : H - 1).toFixed(1)}H${W}"/><path class="a" d="${d}"/><path class="t" d="M0 0V${H}"/><circle r="4.5" cx="0" cy="0" transform="translate(${X(n).toFixed(1)} ${Y(vals[n]).toFixed(1)})"/></svg><span class="k-read"></span>`;
    const t = $(".t", el), c = $("circle", el), read = $(".k-read", el);
    const show = k => { c.setAttribute("transform", `translate(${X(k).toFixed(1)} ${Y(vals[k]).toFixed(1)})`); t.setAttribute("transform", `translate(${X(k).toFixed(1)} 0)`); read.innerHTML = `${first + k >= today ? "Today" : md(first + k)} <b>${M(vals[k])}</b>`; };
    show(n);
    el.onpointermove = e => { const q = el.getBoundingClientRect(); el.classList.add("in"); show(clamp(Math.round(((e.clientX - q.left) / scale() - 3) / (W - 9) * n), 0, n)); };
    el.onpointerleave = () => { el.classList.remove("in"); show(n); };
  }
  // What a craft made, day by day: each day's average prices, for what it sells for and every material
  function craftLine(r, s) {
    const need = r.reagents.filter(g => g.source === "auction");
    return Promise.all([month(), history(String(r.itemId))].concat(need.map(g => history(String(g.id))))).then(([m, made, ...mats]) => {
      if (!made || !made.line || made.line.length < 4 || mats.some(x => !x || !x.line)) return null;
      const first = Math.max(made.first, ...mats.map(x => x.first)), last = made.first + made.line.length - 1, out = [];
      const vendor = r.reagents.filter(g => g.source !== "auction").reduce((a, g) => a + (g.price || 0) * g.qty * 1e4, 0);
      for (let day = first; day <= last; day++) {
        const p = x => x.line[Math.min(x.line.length - 1, day - x.first)];
        out.push(p(made) * r.qty * (1 - s.cut) - vendor - mats.reduce((a, x, k) => a + p(x) * need[k].qty, 0));
      }
      if (out.length < 4) return null;
      out[out.length - 1] = r.profit * 1e4;
      return { first, vals: out };
    }).catch(() => null);
  }
  function lineSays(c) {
    const lo = Math.min(...c.vals), hi = Math.max(...c.vals), nowV = c.vals[c.vals.length - 1], rank = c.vals.filter(v => v > nowV).length, days = c.vals.length;
    return (rank === 0 ? `The best it's been in ${days} days.` : rank >= days - 1 ? `The lowest it's been in ${days} days.` : `Between ${nb(M(lo))} and ${nb(M(hi))} over ${days} days.`) + (lo < 0 && nowV > 0 ? " Some days it lost gold." : "");
  }

  // ------------------------------------------------------------------ Skins: a pick on Routes, and in Plan for a skinner
  // Values here are in copper. How many an hour is an estimate, so its gold reads as one: whole gold, as in the addon.
  K.whole = c => c >= 1e4 ? Math.round(c / 1e4) * 1e4 : Math.round(c / 100) * 100;
  K.levels = r => r.low === r.high ? "level " + r.low : `level ${r.low} to ${r.high}`;
  K.skins = (sd, s) => A.skinRows(sd, Object.assign({}, s, { gBasis: "p25", gCut: cutOf(s) })).filter(x => x.perHour > 0).map(x => Object.assign(x, { perHour: K.whole(x.perHour * 1e4), perNode: x.perNode * 1e4 }));
  const DROPS = '<img class="k-i" src="https://render.worldofwarcraft.com/us/icons/56/inv_misc_bag_10.jpg" alt="" decoding="async">';
  const often = q => q < 0.095 ? "1 in " + Math.round(1 / q) : q.toFixed(1);
  K.gives = x => {   // every row in it adds up to what one is worth: more than four skins, and the smallest share a row
    const L = x.gives.length > 4 ? x.gives.slice(0, 3) : x.gives, rest = x.gives.slice(L.length), v = rest.reduce((t, g) => t + g.v, 0);
    return table(L.map(g => ({ id: g.id, n: nameOf(g.id), q: often(g.q), w: g.v ? M(g.v * 1e4) : '<span class="k-soft">none listed</span>' }))
      .concat(v ? [{ icon: ico(rest[0].id), n: `${rest.length} more skins`, q: often(rest.reduce((t, g) => t + g.q, 0)), w: M(v * 1e4) }] : [], [{ icon: DROPS, n: "What it drops itself", q: "", w: M(x.own * 1e4) }]), "One gives, on average", "", "worth");
  };

  // ------------------------------------------------------------------ Plan
  // The first visit's one moment (once a device, never with less motion): the logo's arrow flies out and becomes the
  // arrow on the best row, as that row's number counts up. The number ends on what it was; nothing waits for it.
  function land(P, el) {
    const root = document.documentElement, logo = $(".topbar .brand svg"), layer = P.stage.map.get(P.items[0].k), big = !!layer, li = $("ul.a li", el) || $("ul.b li", el), num = layer ? $(".k-ans b", layer) : li && $(".k-v", li), ptr = $(".k-ptr", el), v = P.items[0].v;
    if (!num || !(v > 0) || !logo || !num.animate) return;
    try { if (localStorage.getItem("margin-landed2")) return; localStorage.setItem("margin-landed2", "1"); } catch (e) { return; }   // (no storage: it couldn't stay once)
    if (calmQ.matches) return;
    const fly = () => {
      const a = spot(logo), shown = !big && ptr && getComputedStyle(ptr).display !== "none", b = spot(shown ? ptr : num);
      if (document.hidden || !a.width || !b.width || b.bottom > innerHeight / scale() || !num.isConnected) return;
      const x0 = a.left + a.width * .78, y0 = a.top + a.height * .22, x3 = b.right - (shown ? 1 : big ? -14 : -8), y3 = b.top + b.height / 2, up = Math.min(y0, y3) - 6;
      // a curve from the logo to the tip; the arrow points the way it's going
      const at = t => { const u = 1 - t, c1 = big ? [Math.min(x3 + 620, innerWidth / scale() * 1.1), up] : [x0 + (x3 - x0) * .55, up], c2 = [big ? Math.min(x3 + 320, innerWidth / scale() * .96) : x3 - 150, y3]; return [0, 1].map(i => u * u * u * [x0, y0][i] + 3 * u * u * t * c1[i] + 3 * u * t * t * c2[i] + t * t * t * [x3, y3][i]); };
      const steps = Array.from({ length: 25 }, (_, i) => { const t = i / 24, p = at(t), q = at(Math.min(1, t + .02)), r = at(Math.max(0, t - .02)); return { transform: `translate3d(${p[0].toFixed(1)}px,${p[1].toFixed(1)}px,0) rotate(${Math.atan2(q[1] - r[1], q[0] - r[0]).toFixed(3)}rad)`, opacity: i ? 1 : 0, offset: t }; });
      const box = document.createElement("div");
      box.className = "k-land";
      box.setAttribute("aria-hidden", "true");
      box.innerHTML = '<svg viewBox="-60 -10 64 20"><path d="M-46 0H0M0 0l-11-6M0 0l-11 6M-46 0l-8-6M-46 0l-8 6M-40 0l-8-6M-40 0l-8 6"/></svg>';
      document.body.append(box);
      const TIME = 900, ease = "cubic-bezier(.45,.05,.35,1)", done = () => box.remove(), html = num.innerHTML, from = performance.now();
      if (shown) ptr.animate([{ opacity: 0 }, { opacity: 0, offset: .72 }, { opacity: 1 }], { duration: TIME * 1.12 });
      box.firstChild.animate(steps, { duration: TIME, easing: ease, fill: "forwards" }).onfinish = () => { box.firstChild.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 260, fill: "forwards" }).onfinish = done; };
      setTimeout(done, 2400);
      addEventListener("scroll", done, { once: true, passive: true });
      num.style.minWidth = num.offsetWidth + "px";
      const tick = () => {
        const k = Math.min(1, (performance.now() - from) / TIME);
        if (!num.isConnected) return;
        if (k < 1) { num.innerHTML = M(v * (1 - Math.pow(1 - k, 3))); requestAnimationFrame(tick); } else { num.innerHTML = html; num.style.minWidth = ""; }
      };
      tick();
    };
    // (never behind the cover, and once the first pictures have settled)
    const wait = n => { if (root.classList.contains("opening") && n < 120) setTimeout(() => wait(n + 1), 50); else setTimeout(fly, 220); };
    wait(0);
  }
  page("plan", `<div class="k-two k-plan"><section class="k-lf">${ARROW}<h1>What pays right now</h1><p class="k-sub"><span class="k-for"></span> <button type="button" class="k-lk k-you">Make it yours</button></p>
    <div class="k-pop k-me"></div><p class="k-since" hidden></p><h3 class="a">Gold an hour</h3><ul class="k-ul a"></ul><h3 class="b">Profit in one go</h3><ul class="k-ul b"></ul></section><section class="k-st"></section></div>`,
  function (el) {
    const lf = $(".k-lf", el), P = this;
    P.lists = [$("ul.a", el), $("ul.b", el)].map(ul => new Rows(ul, it => row(it.thumb, named(it.id, it.name), it.sub, it.value, "pos"), (li, it) => { const v = $(".k-v", li), u = $(".k-soft", li); if (v.innerHTML !== it.value) v.innerHTML = it.value; if (u.innerHTML !== it.sub) u.innerHTML = it.sub; }));
    P.arrow = new Arrow(lf);
    P.stage = new Stage($(".k-st", el));
    // On a big screen the picks stand side by side under the page's one answer: as many as there's room for, the best of each
    P.pick = () => {
      const n = phone() ? 9 : clamp(Math.floor((el.clientWidth - 2 * $("h1", el).offsetLeft) / 150), 4, 9), a = Math.min(P.hours.length, Math.max(n - P.once.length, Math.ceil(n * 0.55))), b = n - a;
      const once = P.once.length > b ? P.once.filter(x => x.k !== "f").slice(0, b - (P.once.some(x => x.k === "f") ? 1 : 0)).concat(P.once.filter(x => x.k === "f")) : P.once, L = [P.hours.slice(0, a), once];
      P.items = L[0].concat(L[1]);
      el.firstChild.style.setProperty("--part", (L[0].length / Math.max(1, P.items.length)).toFixed(4));
      return L;
    };
    const point = (k, now, open) => {
      const it = P.items && P.items.find(x => x.k === k);
      if (!it) return;
      P.on = k;
      const list = P.lists.find(l => l.at(k) >= 0);
      P.lists.forEach(l => l.on(k));
      if (!list.lap) P.arrow.to(list.place(k), P.fresh);
      P.fresh = false;
      rest(() => P.stage.show(k, () => P.art(it), l => { if (it.shown) it.shown(l); }), now);
      if (open && phone()) sheet.show(`<h2>${it.title || esc(it.name)}</h2><p>${it.text}</p>` + it.list() + it.foot(), b => { if (it.opened) it.opened(b); });
    };
    P.point = point;
    P.art = it => it.art() + `<div class="k-cap"><h2>${it.title || esc(it.name)}</h2><div class="k-ans"><b>${it.value}</b> ${it.unit}</div><p>${it.text}</p><p class="k-best">${it.best ? it.best() : ""}</p>${it.foot()}</div>`;
    hover(lf, P.stage.el, ".k-row", b => point(b.parentNode.dataset.k), () => P.lists[0].lap);
    lf.addEventListener("focusin", e => { const b = e.target.closest(".k-row"); if (b) point(b.parentNode.dataset.k); });
    lf.addEventListener("click", e => { const b = e.target.closest(".k-row"); if (b) { point(b.parentNode.dataset.k, true, true); } });
    // who it's for: professions with their skill, level, on your own or in a group
    const pop = $(".k-me", el);
    P.pop = popover($(".k-you", el), pop, () => {
      const p = A.planPrefs(), all = A.professions().concat(["Herbalism", "Mining", "Skinning"]);
      pop.innerHTML = `<h4>Your professions</h4><div class="k-profs">${all.map(n => `<label class="k-prof${p.skills[n] > 0 ? " on" : ""}"><input type="checkbox" value="${n}"${p.skills[n] > 0 ? " checked" : ""}><span class="k-pi">${A.profIcon(n)}</span><span>${n}</span><input type="text" inputmode="numeric" maxlength="3" value="${p.skills[n] || 300}" aria-label="${n} skill"></label>`).join("")}</div>
        <div class="k-line"><label>Level <input type="text" inputmode="numeric" maxlength="2" class="k-lv" value="${p.level}"></label><div class="k-grp"></div></div><div class="k-line">${btn("Show me", 'data-done="1"', "")}<span class="k-soft">Kept on this device.</span></div>`;
      let group = p.group;
      new Seg($(".k-grp", pop), [["group", "In a group"], ["solo", "On my own"]], group = p.set ? group : "group", v => { group = v; }, "How you play");
      $$(".k-prof", pop).forEach(l => $("input", l).addEventListener("change", e => l.classList.toggle("on", e.target.checked)));
      $("[data-done]", pop).addEventListener("click", () => {
        const q = A.planPrefs();
        q.skills = {};
        $$(".k-prof", pop).forEach(l => { const [c, n] = $$("input", l); if (c.checked) q.skills[c.value] = clamp(parseInt(n.value, 10) || 300, 1, 300); });
        q.level = clamp(parseInt($(".k-lv", pop).value, 10) || 60, 1, 60);
        q.group = $(".k-grp button.on", pop).dataset.k;
        q.set = 1;
        A.savePlan(q);
        P.pop(false);
        A.render();
      });
    });
  },
  function (s) {
    const P = this, t = P.turn = (P.turn || 0) + 1, el = P.el;
    s = Object.assign({}, s, { cut: cutOf(s) });
    const more = extras([A.verified(), A.art(), A.boards(), month(), A.planPrefs().skills.Skinning > 0 ? A.skins() : null], () => { if (el.offsetParent) A.render(); });
    Promise.all([A.dungeons(), A.routes(), A.flips(), more, A.salesFor(s.house)]).then(got => {
      if (t !== P.turn) return;
      const p = A.planPrefs(), key = sig(base(s), !!A.sales, p, got[3].map(Boolean));
      if (key === P.key) { P.fit(); return; }
      P.key = key;
      const [dj, rd, flips, [vd, art, boards, mo, sd]] = got, knows = Object.keys(p.skills), mine = knows.length > 0 || p.set, group = !p.set || p.group !== "solo", hours = [], once = [];
      const thumb = (file, x) => `<span class="k-pt" style="background-image:url('${file}');background-position:${x}% 50%"></span>`;
      if (dj) (A.dungeonRows(dj, A.key(), 0, p.level, (vd || {}).dungeons) || []).filter(() => group).slice(0, 4).forEach(r => {
        const n = r.d.name, file = A.dungeonArt(art, n);
        hours.push({ k: "d:" + n, name: n, v: r.perHour, thumb: file ? thumb(file, focus(n)) : "", sub: hs(r.minutes) + (r.players === 5 ? ", group of five" : ", group of " + r.players), value: M(r.perHour),
          text: `${G(r.total)} a clear, about ${G(r.each)} each. ${timed(r)}`, art: () => `<div class="k-pw"><div class="k-pic" data-pic="${painting(file) || ""}" style="background-position:${focus(n)}% 50%"></div></div>`,
          unit: EACH, best: () => three("Best drops", dropRows(dj, r.top)), list: () => table(dropRows(dj, r.top), "Best drops", "a clear", "adds"), foot: () => foot(btn("Open the dungeon", `data-to="dungeons" data-pick="${esc(n)}"`), `<span class="k-soft">${record(boards, n)}</span>`) });
      });
      if (dj && !group) (A.soloFarmRows(dj, A.key()) || []).filter(r => r.perHour > 0 && (parseInt(r.f.level, 10) || 0) <= p.level).slice(0, 3).forEach(r => {
        const plain = n => n.replace(/[:']/g, "").toLowerCase(), of = dj.dungeons.map(d => d.name).filter(n => plain(r.f.name).includes(plain(n)) || (/: Lower$/.test(n) && /^Lower Blackrock/.test(r.f.name))).sort((a, b) => b.length - a.length)[0], file = A.dungeonArt(art, of || r.f.name.replace(/ (AoE|solo|boss|chest|stealth|farm|pull|mobs|pick).*$/i, ""));
        hours.push({ k: "s:" + r.f.id, name: r.f.name, v: r.perHour, thumb: file ? thumb(file, focus(of || "")) : "", sub: "Guides say" + (r.f.minutes ? " " + hs(Math.round(r.f.minutes)) + " a run" : "") + ". " + esc(r.f["class"] || "Solo"), value: M(r.perHour),
          text: `${G(r.total)} a run, five runs an hour at most. From players' guides, not measured by Margin yet.`, art: () => file ? `<div class="k-pw"><div class="k-pic" data-pic="${painting(file)}"></div></div>` : '<div class="k-flat"></div>',
          unit: "an hour", best: () => three("Best drops", dropRows(dj, r.v && r.v[4])), list: () => table(dropRows(dj, r.v && r.v[4]), "Best drops", "a run", "adds"), foot: () => foot(btn("Every solo farm", 'data-to="dungeons/solo"')) });
      });
      ["Herbalism", "Mining"].forEach(prof => {
        if (!rd || (knows.length && !(p.skills[prof] > 0))) return;
        A.routeRows(rd, A.data, Object.assign({}, s, { gBasis: "p25", gCut: s.cut }), prof, p.skills[prof] || 300).slice(0, 2).forEach(x => {
          const r = x.route;
          if (!(x.perHour > 0)) return;
          x.perHour *= 1e4; x.perNode *= 1e4;
          hours.push({ k: "r:" + r.id, name: r.zone + (prof === "Mining" ? " ore" : " herbs"), v: x.perHour, thumb: loopIcon(r), sub: `${prof} ${r.skill}, ${Math.round(r.loop_minutes)} minute loop`, value: M(x.perHour),
            text: `${r.waypoints.length} stops, about ${r.nodes_per_hour} nodes an hour, ${nb(M(x.perNode))} each.`, art: () => mapArt(x, art, P.stage.el, phone() ? 14 : 40, phone() ? 120 : 200, phone() ? 0 : $("h1", el).offsetLeft + 540),
            unit: "an hour", best: () => three("On the way", nodesOf(rd, r, s)), list: () => table(nodesOf(rd, r, s).slice(0, 5), "On the way", "", "each"), foot: () => foot(btn("Open the route", `data-to="routes" data-pick="${r.id}"`)), shown: l => { walk(l, x); lightNodes(l); } });
        });
      });
      // where to skin, only for someone with Skinning, and only beasts of about their level: the best of two zones
      const zones = new Set();
      if (sd) K.skins(sd, s).filter(x => x.route.skill <= p.skills.Skinning && x.route.high <= p.level + 2 && !zones.has(x.route.zone) && zones.add(x.route.zone)).slice(0, 2).forEach(x => {
        const r = x.route;
        hours.push({ k: "r:" + r.id, name: r.zone + " skins", v: x.perHour, thumb: loopIcon(r), sub: `Skinning ${r.skill}, ${esc(r.what.toLowerCase())}`, value: M(x.perHour),
          text: `${esc(r.what)}, ${nb(K.levels(r))}. About ${r.nodes_per_hour} an hour, ${nb(M(x.perNode))} each.`, art: () => mapArt(x, art, P.stage.el, phone() ? 14 : 40, phone() ? 150 : 200, phone() ? 0 : $("h1", el).offsetLeft + 540),
          unit: "an hour", best: () => three("They give", x.gives.map(g => ({ id: g.id, n: nameOf(g.id) }))), list: () => K.gives(x), foot: () => foot(btn("Open the route", `data-to="routes" data-pick="${r.id}"`)), shown: l => { walk(l, x); lightNodes(l); } });
      });
      hours.sort((a, b) => b.v - a.v);
      // crafts: the best profits that sell at least one a day (the same rule as Crafting's own strip)
      const crafts = [];
      (knows.length ? knows.filter(n => A.professions().includes(n)) : A.professions()).forEach(prof => {
        A.computeRows(A.data, Object.assign({}, s, { profession: prof, rankBy: "profit", search: "", tier: "", maxSkill: p.skills[prof] || 0, hideIncomplete: true, hideScarce: false, minListings: 3 }))
          .filter(r => A.believable(r) && !/^Item \d+$/.test(r.name)).slice(0, 40).forEach(r => { const sd = A.soldFor(r.itemId, s.house); if (sd && sd.avg >= 1) crafts.push({ r, prof, sold: sd.avg }); });
      });
      crafts.sort((a, b) => b.r.profit - a.r.profit).slice(0, 3).forEach(({ r, prof, sold }) => {
        const key = prof + ":" + r.id;
        once.push({ k: "c:" + key, id: r.itemId, name: r.name, thumb: pic(r.itemId), sub: `${prof}${r.skill ? " " + r.skill : ""}, ${cnt(sold)} sold a day`, value: M(r.profit * 1e4), title: tip(r.itemId, r.name),
          text: `Sells for ${nb(M(r.sell * r.qty * 1e4))}. ${r.listings.toLocaleString("en-US")} listed now, about ${cnt(sold)} sold a day.${A.cooldown(r) ? " It's on a cooldown, so one at a time." : ""}`, art: () => craftStack(r, s), unit: "profit each",
          list: () => matsTable(r, 5), foot: () => foot(btn("Open in Crafting", `data-to="crafting" data-pick="${esc(key)}"`), `<button type="button" class="k-lk" data-craft="${esc(key)}">Add to shopping list</button>`), shown: l => craftSays(l, r, s), warm: l => craftSays(l, r, s) });
      });
      const res = flips && A.flipRows(flips, A.key(), 0, "", s.cut, A.data.names), ft = A.flipTotal(res);
      if (ft.total > 0) once.push({ k: "f", name: "Flips", thumb: ico(ft.good[0].id), sub: `${plural(ft.good.length, "listing")} under what they sell for`, value: M(ft.total * 1e4),
        text: `Buy them, list them again at the usual price. Done once, not every hour.`, art: () => { const cost = ft.good.reduce((a, f) => a + f.buyout, 0) * 1e4, mine = ft.total * 1e4, sell = (cost + mine) / (1 - s.cut); return stack(mine, sell - cost - mine, cost, sell, "yours, if you buy and sell them all", "to buy them all"); },
        unit: "if you sell them all", best: () => three("The best three", ft.good), list: () => table(ft.good.slice(0, 6).map(f => ({ id: f.id, n: f.name, q: `${f.count > 1 ? f.qty + " for " : ""}${nb(M(f.buyout * 1e4))}`, w: "+" + M(f.profit * 1e4) })), "Listed now", "costs", "profit"), foot: () => foot(btn("Every flip", 'data-to="flips"')) });
      P.hours = hours.slice(0, 5); P.once = once;
      const L = P.pick();
      P.stage.clear();
      const was = P.on;
      P.lists.forEach((l, k) => l.set(L[k]));
      $("h3.a", el).hidden = !hours.length; $("h3.b", el).hidden = !once.length;
      $(".k-for", el).textContent = mine ? `For ${knows.map(n => n + " " + p.skills[n]).join(", ") || "any profession"}, level ${p.level}, ${group ? "in a group" : "on your own"}.` : "For a group at level 60, any profession.";
      $(".k-you", el).textContent = mine ? "Change" : "Make it yours";
      sinceLine($(".k-since", el), mo);
      P.arrow.off = P.fresh = !was;
      if (P.items.length) P.point(P.items.some(x => x.k === was) ? was : P.items[0].k, true); else P.arrow.hide();
      P.box = P.stage.el.clientWidth + "x" + P.stage.el.clientHeight;
      if (!was && P.items.length) land(P, el);
      P.stage.warm(P.items.filter(x => x.k !== P.on).map(it => [it.k, () => P.art(it), it.warm]));
    });
  }, { size() {
    const P = this;
    if (!P.items || !P.on) return;
    const L = P.pick(), box = P.stage.el.clientWidth + "x" + P.stage.el.clientHeight, on = P.items.some(x => x.k === P.on) ? P.on : P.items[0].k;
    P.lists.forEach((l, k) => l.set(L[k], true));
    if (P.box && P.box !== box || on !== P.on) P.stage.clear();   // (a route's loop is drawn to the size it had)
    P.box = box;
    P.point(on, true);
    const l = P.lists.find(x => x.at(on) >= 0);
    if (!l.lap) P.arrow.to(l.place(on), true);
  } });

  // What moved since you were last here: what you're watching first, then the biggest move each way
  const watch = store.get("watch", {});
  // (a price nobody pays isn't news: only what sells at least twice a day, once the sales are in)
  // One day's answer is worked out once: Play the month asks for all of them.
  const sells = (id, house) => { const sd = A.sales && A.soldFor(Number(id), house); return !sd || sd.avg >= 2; };
  const moved = (mo, d, f) => {
    if (mo.with !== A.sales) { mo.with = A.sales; mo.days = {}; const house = A.settings().house; mo.live = mo.items.filter(x => x.listed >= 20 && sells(x.id, house)); }
    return mo.days[d + (f || "")] || (mo.days[d + (f || "")] = movedOn(mo, d, f));
  };
  const movedOn = (mo, d, f) => mo.live.map(x => ({ x, r: x.line[mo.n] / x.line[d] })).filter(o => Math.abs(o.r - 1) > Math.max(0.05, 2.5 * o.x.swing) && o.r < 5 && o.r > 0.05 && (!f || f === (o.r < 1 ? "down" : "up")))
    .sort((a, b) => Math.abs(Math.log(b.r)) - Math.abs(Math.log(a.r)));
  const dayBack = mo => clamp((lastDay === null || lastDay >= today ? today - 1 : lastDay) - mo.first, 0, mo.n - 1);
  // (on Plan only for what's yours, something you watch or called: Prices opens with what everything did, 01/01/2027)
  function sinceLine(p, mo) {
    p.hidden = true;
    if (!mo) return;
    const d = dayBack(mo), says = o => `<b>${tip(o.x.id, o.x.name, o.x.q).replace("<a ", `<a data-to="prices" data-pick="${esc(o.x.id)}" `)}</b> went from ${nb(M(o.x.line[d]))} to ${nb(M(o.x.line[mo.n]))}`;
    const mine = Object.keys(watch).map(id => mo.by.get(id)).filter(Boolean).map(x => ({ x, r: x.line[mo.n] / x.line[d] })).filter(o => Math.abs(o.r - 1) > 0.03).sort((a, b) => Math.abs(Math.log(b.r)) - Math.abs(Math.log(a.r)));
    const two = mine.slice(0, 2), calls = window.MarginCalls && window.MarginCalls.news(mo);
    p.hidden = !two.length && !calls;
    p.innerHTML = (two.length ? `${since(mo.first + d)}, ${two.map(says).join(" and ")}. ` : "") + (two.length || !calls ? `<button type="button" class="k-lk" data-to="prices">See what moved</button> ` : "") + (calls || "");
  }

  // ------------------------------------------------------------------ Crafting
  function stack(mine, cut, cost, all, a, b) {
    const part = (v, label, k) => `<div class="k-sg ${k}${v / all < 0.13 ? " one" : ""}" style="height:${(100 * v / all).toFixed(2)}%"><i></i><span><b>${M(v)}</b>${label}</span></div>`;
    return `<div class="k-flat"></div><div class="k-stk">${part(mine, a, "y")}${part(cut, "auction house cut", "x")}${part(cost, b, "z")}</div>`;
  }
  // Nothing to say about its profit: an enchant (it makes no item), one nobody has listed, or a material without a price.
  // The list leaves those out, but a search finds them, with their materials (Zach, 12/28/2026: Enchant Boots did nothing).
  const bare = r => r.status !== "ok", why = r => !r.itemId ? "can't be sold" : r.sell === null ? "none listed now" : "a material has no price now";
  const bareTotals = r => ({ sell: 0, cut: 0, mine: 0, mats: r.reagents.reduce((a, g) => a + (g.price || 0) * g.qty * 1e4, 0) });
  const totals = (r, s) => { if (bare(r)) return bareTotals(r); const sell = r.sell * r.qty * 1e4, cut = sell * s.cut; return { sell, cut, mats: r.cost * 1e4, mine: r.profit * 1e4 }; };
  function craftStack(r, s) {   // what one sells for, as a stack: materials, the auction house's cut, yours
    const t = totals(r, s);
    return stack(Math.max(0, t.mine), t.cut, t.mats, Math.max(t.sell, t.mats + t.cut), "yours to keep", "materials");
  }
  function craftSays(l, r, s) {   // Plan: its days in one line
    const p = $(".k-best", l);
    if (!p || p.done) return;
    p.done = true;
    craftLine(r, s).then(c => {
      if (!c) return;
      const now_ = c.vals[c.vals.length - 1], above = c.vals.filter(v => v > now_).length, days = `${c.vals.length} days`;
      p.innerHTML = above === 0 ? `The best profit in ${days}.` : above >= c.vals.length - 1 ? `The lowest profit in ${days}.` : `Profit was between ${nb(M(Math.min(...c.vals)))} and ${nb(M(Math.max(...c.vals)))} in the last ${days}.`;
    });
  }
  function craftArt(r, s) {
    return craftStack(r, s) + `<div class="k-hs"><div class="k-hh"><b>Profit by day</b></div><div class="k-chart"></div><p class="k-soft"></p></div>`;
  }
  function craftChart(l, r, s, h) {
    const box = $(".k-hs", l);
    if (!box || box.done) return;
    box.done = true;
    craftLine(r, s).then(c => { if (!c) { box.hidden = true; return; } line($(".k-chart", box), c.vals, c.first, { zero: Math.min(...c.vals) < 0, h: h || 130 }); $("p", box).innerHTML = lineSays(c); box.classList.add("on"); });
  }
  function matsTable(r, most) {
    const L = r.reagents.map(g => ({ id: g.id, n: g.name, qty: g.qty, v: (g.price || 0) * g.qty * 1e4, g })).sort((a, b) => b.v - a.v), show = L.length > most ? L.slice(0, most - 1) : L, rest_ = L.slice(show.length);
    return table(show.map(m => ({ id: m.id, n: (m.qty > 1 ? m.qty + " " : "") + m.n, q: m.g.source === "missing" ? "no price" : m.g.source === "vendor" ? "vendor" : m.g.listings < 3 ? `<span class="warn">${m.g.listings} listed</span>` : m.qty > 1 ? M(m.g.price * 1e4) + " each" : "", w: M(m.v) }))
      .concat(rest_.length ? [{ n: plural(rest_.length, "smaller one"), w: M(rest_.reduce((a, m) => a + m.v, 0)) }] : []), "Materials", "", "");
  }
  document.addEventListener("click", e => {
    const b = e.target instanceof Element && e.target.closest("[data-craft]");
    if (!b) return;
    const n = parseInt((b.closest("[data-n]") || { dataset: {} }).dataset.n, 10) || 1;
    A.addCraft(b.dataset.craft, n);
    said(b, "Added" + (n > 1 ? " " + n : ""));
  });
  const field = (id, v) => { const i = document.getElementById(id); if (i.type === "checkbox") i.checked = v; else i.value = v; i.dispatchEvent(new Event("change")); };
  page("crafting", `<div class="k-two k-craft"><section class="k-lf">${ARROW}<h1>What you keep</h1><p class="k-sub"></p><div class="k-profsel" data-cls="ic"></div>
    <div class="k-ctl"><div class="k-show"></div><input type="search" class="k-in" placeholder="Find a recipe" aria-label="Find a recipe"><button type="button" class="k-btn nv k-filt">Filters</button></div><div class="k-pop k-fil"></div>
    <div class="k-key"><span><i class="z"></i>Materials</span><span><i class="x"></i>Auction house cut</span><span><i class="y"></i>Yours</span></div><ul class="k-ul bars"></ul><button type="button" class="k-lk k-more"></button></section><section class="k-st flat"></section></div>`,
  function (el) {
    const P = this, lf = $(".k-lf", el);
    P.most = 12;
    P.list = new Rows($("ul", el), it => `<button type="button" class="k-row k-cb"><span class="k-t">${it.r.itemId ? pic(it.r.itemId) : `<span class="k-pi">${A.profIcon(it.k.split(":")[0])}</span>`}</span><span class="k-nm"><b>${named(it.r.itemId, it.r.name)}<i class="k-star" aria-label="Favorite">★</i></b><span class="k-soft a"></span><span class="k-soft h"></span></span><span class="k-v"></span><span class="k-bar"><i class="z"></i><i class="x"></i><i class="y"></i></span></button>`,
      (li, it) => {
        const t = it.t, none = bare(it.r), w = v => Math.min(100, 100 * Math.max(0, v) / it.max).toFixed(2) + "%", B = $$(".k-bar i", li), v = $(".k-v", li);
        [none ? t.mats : Math.min(t.mats, Math.max(t.sell - t.cut, 0) || t.mats), t.cut, t.mine].forEach((x, k) => { const width = w(x); if (B[k].style.width !== width) B[k].style.width = width; });
        v.innerHTML = none ? "" : M(t.mine); v.classList.toggle("neg", t.mine < 0);
        li.classList.toggle("fav", !!A.favs[it.k]);
        if (none) { $(".a", li).textContent = why(it.r); $(".h", li).innerHTML = `${M(t.mats)} materials`; return; }
        $(".a", li).innerHTML = (it.sold === null ? "" : it.sold < 0.05 ? "none sold lately" : it.sold < 1 ? "under 1 sold a day" : cnt(it.sold) + " sold a day") + (it.r.qty > 1 ? ", makes " + (it.r.made || it.r.qty) : "") + (it.r.listings < 3 ? ` <span class="warn">${it.r.listings || "none"} listed</span>` : "");
        $(".h", li).innerHTML = `${M(t.mats)} materials, ${M(t.cut)} cut`;
      });
    P.arrow = new Arrow(lf);
    P.stage = new Stage($(".k-st", el));
    P.point = (k, nowIt, open) => {
      const it = P.items.find(x => x.k === k);
      if (!it || P.list.at(k) < 0) return;
      P.on = k;
      P.list.on(k);
      P.arrow.to(P.list.place(k));
      if (!phone()) rest(() => P.stage.show(k, () => detail(it), l => wire(l, it)), nowIt);
      if (open && phone()) sheet.show(detail(it), b => wire(b, it));
    };
    hover(lf, P.stage.el, ".k-row", b => P.point(b.parentNode.dataset.k));
    lf.addEventListener("focusin", e => { const b = e.target.closest(".k-row"); if (b) P.point(b.parentNode.dataset.k); });
    lf.addEventListener("click", e => { const b = e.target.closest(".k-row"); if (b) P.point(b.parentNode.dataset.k, true, true); });
    P.prof = new Seg($(".k-profsel", el), A.professions().map(n => [n, `<span class="k-pi">${A.profIcon(n)}</span><span>${n}</span>`, n]), A.settings().profession, n => { P.most = 12; P.keep = null; $(".k-in", el).value = ""; document.getElementById("search").value = ""; A.setProfession(n); }, "Profession");
    // by profit alone the top of the list often sits for days, so it opens on what sells every day (12/23/2026)
    P.show = new Seg($(".k-show", el), [["daily", "Sells daily"], ["all", "Everything"]], prefs.show || "daily", v => { prefs.show = v; keepPrefs(); P.most = 12; P.key = ""; P.keep = null; A.render(); }, "Which crafts");
    let typing = 0;
    $(".k-in", el).addEventListener("input", e => { clearTimeout(typing); typing = setTimeout(() => { P.keep = null; document.getElementById("search").value = e.target.value; document.getElementById("search").dispatchEvent(new Event("input")); }, 130); });
    $(".k-more", el).addEventListener("click", () => { if (P.clear) { P.clear(); return; } P.most += 38; P.key = ""; A.render(); });
    const fil = $(".k-fil", el);
    popover($(".k-filt", el), fil, () => {
      const s = A.settings();
      fil.innerHTML = `<div class="k-line"><span>Order</span><div class="o"></div></div><div class="k-line"><span>My skill</span><input type="text" inputmode="numeric" maxlength="3" class="k-num sk" placeholder="Any" value="${s.maxSkill || ""}" aria-label="My skill"><span>At least</span><input type="text" inputmode="numeric" maxlength="3" class="k-num ml" placeholder="0" value="${s.minListings || ""}" aria-label="At least this many listed"><span>listed</span></div>
        <div class="k-line"><span>Buy at</span><div class="b"></div></div><div class="k-line"><span>Sell at</span><div class="c"></div></div><div class="k-line"><span>Cut</span><div class="d"></div></div>
        ${[["hideScarce", "Hide what needs a scarce material"], ["favOnly", "Favorites only"]].map(x => `<label class="k-sw"><input type="checkbox" data-f="${x[0]}"${s[x[0]] ? " checked" : ""}><i></i>${x[1]}</label>`).join("")}`;
      const basis = [["lowest", "Lowest"], ["p25", "Market price"], ["median", "Median"]];
      new Seg($(".o", fil), [["profit", "Profit"], ["roi", "Return"], ["sold", "Sold a day"], ["depth", "Listed"]], prefs.order || s.rankBy, v => { prefs.order = v; keepPrefs(); P.key = ""; field("rankBy", v === "sold" ? "profit" : v); }, "Order");
      new Seg($(".b", fil), basis, s.buyBasis, v => field("buyBasis", v), "Buy materials at");
      new Seg($(".c", fil), basis, s.sellBasis, v => field("sellBasis", v), "Sell crafts at");
      new Seg($(".d", fil), [["5", "5%, faction"], ["15", "15%, Blackwater"]], String(Math.round(s.cut * 100)), v => { document.getElementById("cut").value = v; field("cut", v); }, "Auction house cut");
      $(".sk", fil).addEventListener("change", e => field("maxSkill", e.target.value.replace(/\D/g, "")));
      $(".ml", fil).addEventListener("change", e => field("minListings", e.target.value.replace(/\D/g, "") || 0));
      $$("[data-f]", fil).forEach(i => i.addEventListener("change", () => field(i.dataset.f, i.checked)));
    });
    const detail = it => {
      const r = it.r, t = it.t, src = A.sourceSegments(r.src).map(x => typeof x === "string" ? esc(x) : (x.i ? `<a href="${A.npcUrl(x.i)}" target="_blank" rel="noopener noreferrer">${esc(x.n)}</a>` : esc(x.n)) + (x.z ? ` (${esc(x.z)})` : "")).join("");
      const speed = it.sold >= 5 ? A.speedText(r.itemId, A.settings().house) : "";
      const mats = matsTable(r, phone() ? 12 : clamp(Math.floor((P.stage.el.clientHeight - 600) / 38), 3, 10)), foot_ = `<div class="k-ft"><span class="k-step"><button type="button" aria-label="One fewer">-</button><b>1</b><button type="button" aria-label="One more">+</button></span>${btn("Add to shopping list", `data-craft="${esc(it.k)}"`, "")}<button type="button" class="k-lk k-copy">Copy for the addon</button><button type="button" class="k-lk k-fav"></button></div>${src ? `<p class="k-src"><b>Where to get it.</b> ${src}</p>` : ""}`;
      if (bare(r)) return `<div class="k-det" data-n="1"><h2>${r.itemId ? tip(r.itemId, r.name) : esc(r.name)}</h2><p>${A.skillText(r)}. ${!r.itemId ? "It makes no item, so there's nothing to sell at the auction house." : r.sell === null ? "Nobody has one listed right now, so there's no profit to show." : "One of its materials isn't listed right now, so there's no profit to show."}</p>
        ${mats}<div class="k-sum"><div class="y"><span>${r.reagents.some(g => g.source === "missing") ? "The rest costs" : "Materials cost"}</span><b>${M(t.mats)}</b></div></div>${foot_}</div>`;
      return `<div class="k-det" data-n="1"><h2>${tip(r.itemId, r.name)}</h2><p>${A.skillText(r)}. ${it.sold === null ? "" : `About ${it.sold < 1 ? "one every " + (it.sold > 0 ? Math.min(30, Math.round(1 / it.sold)) + " days" : "month or less") : cnt(it.sold) + " sold a day"}, `}${r.listings.toLocaleString("en-US")} listed now.${speed ? " " + speed + "." : ""}${r.listings < 3 ? ' <span class="warn">Few are listed, so the price may not hold.</span>' : ""}</p>
        <div class="k-hs"><div class="k-hh"><b>Profit by day</b></div><div class="k-chart"></div><p class="k-soft"></p></div>${mats}
        <div class="k-sum"><div><span>Sells for${r.qty > 1 ? " (" + (r.made && r.made !== String(r.qty) ? r.qty + " on average" : r.qty) + ")" : ""}</span><b>${M(t.sell)}</b></div><div><span>Auction house cut</span><b>${M(t.cut)}</b></div><div class="y"><span>${t.mine < 0 ? "You lose" : "You keep"}</span><b>${M(Math.abs(t.mine))}</b></div></div>
        ${foot_}</div>`;
    };
    const wire = (l, it) => {
      const box = $(".k-det", l);
      craftChart(l, it.r, A.settings(), 104);
      const fv = $(".k-fav", l), says = () => { fv.textContent = A.favs[it.k] ? "Remove favorite" : "Favorite"; };
      says();
      if (box.wired) return;
      box.wired = true;
      const [a, b] = $$(".k-step button", l), n = $(".k-step b", l), step = d => { box.dataset.n = clamp((+box.dataset.n || 1) + d, 1, 200); n.textContent = box.dataset.n; };
      a.addEventListener("click", () => step(-1)); b.addEventListener("click", () => step(1));
      $(".k-copy", l).addEventListener("click", e => { const c = +box.dataset.n || 1; copy(e.target, A.code(A.settings().house, [{ itemId: it.r.itemId, qty: c }], it.r.reagents.map(g => ({ id: g.id, qty: g.qty * c, source: g.source }))) || ""); });
      fv.addEventListener("click", () => { if (A.favs[it.k]) delete A.favs[it.k]; else A.favs[it.k] = 1; A.saveFavs(); says(); P.key = ""; A.render(); });
    };
  },
  function (s) {
    const P = this, el = P.el, want = wants.crafting;
    if (want) {
      delete wants.crafting;
      if (Array.isArray(want)) { P.find = want; $(".k-in", el).value = document.getElementById("search").value = ""; s = A.settings(); }
      else { const prof = want.split(":")[0]; P.find = want; $(".k-in", el).value = document.getElementById("search").value = ""; if (prof !== s.profession) { A.setProfession(prof); return; } s = A.settings(); }
    }
    if (P.prof.value !== s.profession) P.prof.set(s.profession);
    $(".k-sub", el).textContent = (phone() ? s.profession + ". " : "") + "Each bar is what a craft sells for. The last part is yours.";
    const key = sig(base(s), s, P.most, prefs.order, Object.keys(A.favs).length, P.find);
    if (key === P.key) return;
    P.key = key;
    const typed_ = !!(s.search || "").trim(), entry = r => { const sd = r.itemId ? A.soldFor(r.itemId, s.house) : null; return { r, k: s.profession + ":" + r.id, sold: sd ? sd.avg : null, t: totals(r, s) }; };
    const everyRow = A.computeRows(A.data, Object.assign({}, s, { tier: "", hideIncomplete: false })).map(entry);   // (the old page's kind of recipe has no pick here, so one kept from before hides nothing)
    let rows = everyRow.filter(x => !bare(x.r));
    // picked in the search on top: that one is shown whatever the filters say, until you look for something else
    if (P.find) P.keep = P.find;
    const isKept = x => Array.isArray(P.keep) ? x.r.name === P.keep[1] : x.k === P.keep;
    let kept = null;
    if (P.keep && !rows.some(isKept)) kept = A.computeRows(A.data, Object.assign({}, s, { tier: "", search: "", maxSkill: 0, minListings: 0, hideScarce: false, hideIncomplete: false })).map(entry).find(isKept) || null;
    if (prefs.order === "sold") rows.sort((a, b) => (b.sold || 0) - (a.sold || 0));
    if (s.favOnly) rows = rows.filter(x => A.favs[x.k]);
    const daily = rows.filter(x => x.sold >= 1 && x.r.profit > 0), any = typed_ || s.favOnly || P.keep || daily.length < 3;   // (a search looks through everything)
    if (P.show.value !== (any ? "all" : prefs.show || "daily")) P.show.set(any ? "all" : prefs.show || "daily");
    if (!any && P.show.value === "daily") rows = daily;
    rows = rows.filter(x => A.favs[x.k]).concat(rows.filter(x => !A.favs[x.k]));
    if (typed_ || s.favOnly) rows = rows.concat(everyRow.filter(x => bare(x.r) && (!s.favOnly || A.favs[x.k])));
    if (kept && !rows.includes(kept)) rows = [kept].concat(rows.filter(x => x.k !== kept.k));
    let most = P.most, on = P.on;
    if (P.find) { const f = rows.findIndex(x => Array.isArray(P.find) ? x.r.name === P.find[1] : x.k === P.find); if (f >= 0) { on = rows[f].k; most = P.most = Math.max(most, f + 3); } P.scroll = f >= 0; P.find = null; }
    const show = rows.slice(0, most), sold_ = show.filter(x => !bare(x.r)), max = Math.max(...(sold_.length ? sold_ : show).map(x => Math.max(x.t.sell, x.t.mats + x.t.cut)), 1);
    show.forEach(x => { x.max = max; });
    if (P.base !== sig(base(s))) { P.stage.clear(); P.base = sig(base(s)); }
    P.items = rows;
    P.list.set(show);
    const more = $(".k-more", el);
    more.hidden = rows.length <= most;
    more.textContent = `Show ${Math.min(38, rows.length - most)} more`;
    $(".k-filt", el).classList.toggle("on", !!(s.minListings > 0 || s.hideScarce || s.favOnly || s.maxSkill || (prefs.order && prefs.order !== "profit")));
    P.clear = null;   // (what the button does when nothing matches)
    if (!show.length) {
      const typed = !!(s.search || "").trim();
      P.arrow.hide(); P.stage.clear(); more.hidden = false;
      more.textContent = typed ? "No recipes match. Clear the search" : "No recipes match your filters. Clear them";
      P.clear = () => { if (typed) { $(".k-in", el).value = ""; const q = document.getElementById("search"); q.value = ""; q.dispatchEvent(new Event("input")); } else { field("favOnly", false); field("hideScarce", false); field("minListings", 0); field("maxSkill", ""); } };
      return;
    }
    P.point(show.some(x => x.k === on) ? on : show[0].k, true, false);
    if (P.scroll) { P.scroll = false; const y = P.list.li(P.on).getBoundingClientRect().top; if (y > innerHeight - 160) scrollTo({ top: scrollY + y - 260, behavior: calmQ.matches ? "auto" : "smooth" }); if (phone()) P.point(P.on, true, true); }
  }, { size() { if (!this.items || !this.on) return; this.list.set(this.list.keys.map(k => this.list.map.get(k).it), true); this.arrow.to(this.list.place(this.on), true); this.stage.clear(); this.point(this.on, true); } });

  window.MarginPages = { cnt, row, foot, btn, code, sig, base, phone, cutOf, FOCUS, focus, record, dropRows, timed, loopIcon, nodesOf, mapArt, walk, lightNodes, line, watch, moved, dayBack };
})();
