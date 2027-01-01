// Margin's new look: the motion, the shared pieces and the pages drawn with them (Plan, Crafting's profits, Market,
// Full clears, Routes, Raid, Call tomorrow, the addon). app.js has the data and the sums and hands them over as
// window.MarginApp; its render() asks MarginLook.owns() first and draws every other page itself.
(function () {
  "use strict";
  const A = window.MarginApp, look = document.getElementById("look"), old = document.getElementById("top");
  if (!A || !look) return;
  const $ = (s, r) => (r || document).querySelector(s), $$ = (s, r) => [...(r || document).querySelectorAll(s)];
  const calmQ = matchMedia("(prefers-reduced-motion: reduce)"), phoneQ = matchMedia("(max-width: 860px)"), touch = matchMedia("(hover: none)").matches;
  const clamp = (v, a, b) => Math.max(a, Math.min(b, v)), wait = ms => new Promise(r => setTimeout(r, ms));
  const esc = t => String(t).replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
  // (for what listens to the whole page: the mouse can be over the page itself, which isn't an element and has no closest)
  const near = (e, s) => e.target instanceof Element ? e.target.closest(s) : null;
  const plural = (n, a, b) => n + " " + (n === 1 ? a : b || a + "s");

  // ------------------------------------------------------------------ motion
  // One loop moves everything that moves. A spring has a place, a speed and a goal: a new goal in the middle of a move is
  // taken from where it is, at the speed it has, so nothing ever jumps or starts over. Worked out exactly for any time
  // between two frames, so it's the same at 60 and 144 Hz, and never swings past its goal.
  const moving = new Set();
  let before = 0, frame = 0;
  function tick(t) {
    const dt = clamp((t - before) / 1000, 0.001, 0.032);
    before = t;
    moving.forEach(s => {
      // (one that breaks stops alone: everything else keeps moving, and the error is still reported)
      try { s.step(dt); } catch (e) { moving.delete(s); setTimeout(() => { throw e; }); }
    });
    frame = moving.size ? requestAnimationFrame(tick) : 0;
  }
  class Spring {
    constructor(draw, at, speed) { this.draw = draw; this.x = this.to = at || 0; this.v = 0; this.w = speed || 22; this.end = 0.02; }
    go(to, now) {
      this.to = to;
      if (now || calmQ.matches || document.hidden) { this.x = to; this.v = 0; moving.delete(this); this.draw(to); if (this.done) this.done(); return; }
      if (to === this.x && !this.v) return;
      moving.add(this);
      if (!frame) { before = performance.now(); frame = requestAnimationFrame(tick); }
    }
    step(dt) {
      const d = this.x - this.to, e = Math.exp(-this.w * dt), n = (this.v + this.w * d) * dt;
      this.x = this.to + (d + n) * e;
      this.v = (this.v - this.w * n) * e;
      if (Math.abs(this.x - this.to) < this.end && Math.abs(this.v) < this.end * 20) { this.x = this.to; this.v = 0; moving.delete(this); }
      this.draw(this.x);
      if (this.x === this.to && this.done) this.done();
    }
  }
  // Something that runs its course once (a route drawing itself). Returns what stops it.
  function run(ms, draw, end) {
    if (calmQ.matches) { draw(1); if (end) end(); return () => {}; }
    let start = 0, on = true;
    const step = t => { if (!on) return; start = start || t; const x = Math.min(1, (t - start) / ms); draw(x); if (x < 1) requestAnimationFrame(step); else if (end) end(); };
    requestAnimationFrame(step);
    return () => { on = false; };
  }
  // Pictures are ready before they're shown
  const ready = {};
  function picture(url) {
    if (!url) return Promise.resolve();
    if (ready[url]) return ready[url];
    const i = new Image(), p = ready[url] = new Promise(done => {
      i.onload = () => (i.decode ? i.decode() : Promise.resolve()).then(done, done);
      i.onerror = done;
    }).then(() => { p.in = true; });
    p.img = i;   // (held, so the browser keeps it decoded)
    i.src = url;
    return p;
  }
  // How far the page is scaled up on a big monitor (c.css), 1 otherwise. Screen positions count in the window's pixels,
  // sizes in the page's own: spot(e) gives an element's place in the page's.
  const scale = () => document.documentElement.currentCSSZoom || 1;
  const spot = e => { const q = e.getBoundingClientRect(), z = scale(); return { left: q.left / z, top: q.top / z, right: q.right / z, bottom: q.bottom / z, width: q.width / z, height: q.height / z }; };
  const big = () => innerWidth * (window.devicePixelRatio || 1) > 1300;
  const painting = file => file && (big() ? file.replace(/\.webp$/, "-l.webp") : file);

  // ------------------------------------------------------------------ words and numbers
  const coin = k => `<i class="cn ${k}">${k}</i>`;
  const M = v => {   // copper as gold and silver; copper only under a gold
    v = Math.round(v);
    const s = v < 0 ? "-" : "";
    v = Math.abs(v);
    const g = Math.floor(v / 1e4), b = Math.floor(v / 100) % 100, c = v % 100;
    return s + ([g ? g.toLocaleString("en-US") + coin("g") : "", b ? b + coin("s") : "", c && !g ? c + coin("c") : ""].filter(Boolean).join(" ") || "0" + coin("c"));
  };
  const nb = h => `<span class="k-nb">${h}</span>`;
  const G = v => { const g = v / 1e4; return g >= 1 ? Math.round(g).toLocaleString("en-US") + " gold" : Math.max(1, Math.round(v / 100)) + " silver"; };
  const pct = r => (r >= 1 ? "+" : "-") + Math.abs(Math.round((r - 1) * 100)).toLocaleString("en-US") + "%";
  const hm = m => { m = Math.round(m); return m < 60 ? plural(m, "minute") : Math.floor(m / 60) + (m < 120 ? " hour" : " hours") + (m % 60 ? " " + plural(m % 60, "minute") : ""); };
  const hs = m => ((m >= 60 ? Math.floor(m / 60) + "h " : "") + (m % 60 ? m % 60 + "m" : "")).trim();
  const TIMES = ["no", "once", "twice", "three times", "four times", "five times", "six times", "seven times", "eight times", "nine times", "ten times"];
  const iconUrl = id => { const p = id && A.icons.icons[String(id)]; return p && /^https:\/\/render\.worldofwarcraft\.com\//.test(A.icons.host) ? A.icons.host + p : ""; };
  const ico = id => { const u = iconUrl(id); return u ? `<img class="k-i" src="${u}" alt="" decoding="async">` : '<span class="k-i"></span>'; };
  const nameOf = id => (A.data.names || {})[id] || (A.names && A.names[id] && A.names[id][0]) || "Item " + id;
  // An item's name in its rarity's colour, with its tooltip (Wowhead's script needs a link to the item). In a row or a button
  // it's the same link, but a click does what the row does; there the icon shows the tooltip too. q: a rarity to fall back on.
  const rare = (id, q) => "q" + clamp(+A.quality(id, q === undefined ? 1 : q) || 0, 0, 5);
  const link = (id, q, cls, more, inner) => `<a class="k-tip${cls} ${rare(id, q)}" href="${A.itemUrl(id)}" target="_blank" rel="noopener noreferrer"${more}>${inner}</a>`;
  const tip = (id, name, q) => link(id, q, "", "", esc(name));
  const QUIET = ' tabindex="-1" draggable="false" data-disable-wowhead-touch-tooltip="true"';
  const named = (id, name, q) => id ? link(id, q, " k-nl", QUIET, esc(name)) : esc(name);
  const pic = id => link(id, 1, " k-nl", QUIET + ' aria-hidden="true"', ico(id));
  const store = { get: (k, d) => { try { const v = JSON.parse(localStorage.getItem("margin-" + k)); return v === null ? d : v; } catch (e) { return d; } },
    set: (k, v) => { try { localStorage.setItem("margin-" + k, JSON.stringify(v)); } catch (e) { /* private mode */ } } };
  const prefs = Object.assign({ time: 120, group: 0, gp: "Herbalism", sk: {} }, store.get("look", {}));
  const keepPrefs = () => store.set("look", prefs);

  // ------------------------------------------------------------------ days
  // Day numbers are Unix days, as the price history has them. Your last visit: the last time you were here before this
  // visit (6 hours apart or more). It stays on this device.
  const today = Math.floor(Date.now() / 864e5), dayDate = d => new Date(d * 864e5 + 432e5);
  const visits = (() => {
    const v = store.get("visits", {}), now = Date.now();
    if (!v.now || now - v.now > 216e5) { v.last = v.now || 0; v.first = !v.now; }
    v.now = now;
    store.set("visits", v);
    return v;
  })();
  const lastDay = visits.last ? Math.floor(visits.last / 864e5) : null;
  const kept = f => { const m = {}; return d => m[d] || (m[d] = f(d)); };   // (dates are slow to write out, and Play the month asks for one a frame)
  const md = kept(d => dayDate(d).toLocaleDateString("en-US", { month: "2-digit", day: "2-digit", timeZone: "UTC" }));
  const since = kept(d => d >= today ? "Today" : d === today - 1 ? "Since yesterday" : d > today - 7 ? "Since " + dayDate(d).toLocaleDateString("en-US", { weekday: "long", timeZone: "UTC" })
    : "Since " + dayDate(d).toLocaleDateString("en-US", { month: "long", day: "numeric", timeZone: "UTC" }));

  // What a page can do without for a moment (records, pictures, the month) is never waited for longer than this. Gives
  // [what came, null for the rest]; again() runs once the late ones are in, to draw the page with them.
  const LATE = {};
  function extras(list, again) {
    const safe = list.map(p => Promise.resolve(p).catch(() => null)), stop = new Promise(go => setTimeout(() => go(LATE), 1500));
    return Promise.all(safe.map(p => Promise.race([p, stop]))).then(got => {
      if (got.includes(LATE)) Promise.all(safe).then(again);
      return got.map(v => v === LATE ? null : v);
    });
  }

  // One market's last month (history/month-<ruleset>-<house>.json): {first, n, items, by}, or null
  const months = {};
  function month() {
    const key = A.key();
    return months[key] || (months[key] = A.freshJson("history/month-" + key.replace(":", "-") + ".json").then(r => r.ok ? r.json() : null).then(m => {
      if (!m || !(m.items || []).length) return null;
      const items = m.items.map(x => ({ id: String(x[0]), name: x[1], q: x[2], listed: x[3], swing: x[4], line: x[5] })), by = new Map(items.map(x => [x.id, x]));
      return { first: m.first, n: m.days - 1, items, by };
    }).catch(() => null));
  }
  // Any item's last month at this market: {first, line, listed (a day)}; a day nobody listed it carries the day before
  function history(id) {
    return A.histIndex().then(ix => ix && A.shard(Number(id) % ix.shards).then(sh => {
      const all = (sh && sh.items && sh.items[id]) || {}, ser = all[A.key()];
      if (!ser) return { all };
      const from = Math.max(ser[0], ix.today - 27), n = ix.today - from, line = [], listed = [];
      for (let k = 0; k <= n; k++) { const at = from + k - ser[0], p = ser[1][at] || 0; line.push(p || line[k - 1] || ser[1].find(Boolean)); listed.push(ser[2][at] || 0); }
      return { all, first: from, line, listed, today: ix.today };
    }));
  }

  // ------------------------------------------------------------------ pieces
  // The highlight under a pick or a tab: a bar that stretches and a point that rides on its end. Both are moved by the
  // graphics card, so it keeps gliding while the page behind it is being made.
  class Glide {
    constructor(g) { g.innerHTML = "<i></i><i></i>"; [this.bar, this.tip] = g.children; this.g = g; }
    to(b, now) {
      const x = b.offsetLeft, y = b.offsetTop, w = b.offsetWidth, h = b.offsetHeight, p = Math.round(h * 0.36);
      if (this.h !== h) { this.h = h; this.g.style.height = h + "px"; this.g.style.setProperty("--p", p + 1 + "px"); }
      if (now) { this.g.classList.add("now"); requestAnimationFrame(() => requestAnimationFrame(() => this.g.classList.remove("now"))); }
      this.bar.style.transform = `translate3d(${x}px,${y}px,0) scaleX(${(w - p) / 100})`;
      this.tip.style.transform = `translate3d(${x + w - p - 1}px,${y}px,0)`;
    }
  }
  // A row of picks joined like the site's tabs, with a highlight that glides
  class Seg {
    constructor(el, options, value, pick, label) {
      this.el = el; this.pick = pick;
      el.classList.add("k-seg"); if (el.dataset.cls) el.classList.add(el.dataset.cls);
      el.setAttribute("role", "group");
      if (label) el.setAttribute("aria-label", label);
      this.fill(options, value);
      el.addEventListener("click", e => { const b = e.target.closest("button"); if (b && !b.classList.contains("on")) { this.set(b.dataset.k); this.pick(b.dataset.k); } });
      el.addEventListener("pointerover", e => { const b = e.target.closest("button"); if (b && !touch) this.glide(b); });
      el.addEventListener("pointerleave", () => this.glide());
      segs.add(this);
    }
    fill(options, value) {
      this.el.innerHTML = '<span class="k-gl" aria-hidden="true"></span>' + options.map(o => `<button type="button" data-k="${esc(o[0])}"${o[2] ? ` title="${esc(o[2])}" aria-label="${esc(o[2])}"` : ""}>${o[1]}</button>`).join("");
      this.gl = new Glide(this.el.firstChild);
      this.fresh = true;
      this.set(value, true);
    }
    set(k, now) {
      this.value = String(k);
      $$("button", this.el).forEach(b => { const on = b.dataset.k === this.value; b.classList.toggle("on", on); b.setAttribute("aria-pressed", String(on)); });
      this.glide(null, now);
    }
    glide(b, now) {
      b = b || $("button.on", this.el);
      if (!b || !this.el.offsetParent) { this.fresh = true; return; }
      now = now || this.fresh;
      this.fresh = false;
      this.gl.to(b, now);
    }
  }
  const segs = new Set();
  // The header's six tabs glide the same way
  // Whether the small tabs and the "Is that yours?" line are there (a class, because :has() would be worked out again
  // for every little change on the page)
  const main = $("main"), tabs = $(".sections"), note = $(".house-line"), seen = () => { main.classList.toggle("tabbed", !!tabs && !tabs.hidden); main.classList.toggle("noted", !!note && !note.hidden); };
  let noteH = 0;   // when that line goes, the page slides up into its place
  if (note) note.addEventListener("pointerdown", () => { noteH = note.offsetHeight; });
  const noteGone = () => { if (!note.hidden || !noteH || calmQ.matches || !main.animate || scrollY > 4) return; [look, old, tabs && tabs.closest(".sec-wrap")].forEach(e => { if (e && !e.hidden) e.animate([{ transform: `translateY(${noteH}px)` }, { transform: "none" }], { duration: 240, easing: "cubic-bezier(.2,.7,.2,1)" }); }); noteH = 0; };
  if (note) new MutationObserver(noteGone).observe(note, { attributes: true, attributeFilter: ["hidden"] });
  [tabs, note].forEach(e => { if (e) new MutationObserver(seen).observe(e, { attributes: true, attributeFilter: ["hidden"] }); });
  seen();
  const nav = $(".groups"), navGl = nav && $(".gl", nav);
  const navG = navGl && new Glide(navGl);
  let navOn = false;
  function navGlide(b, now) {
    b = b || $(".grp.on", nav);
    navGl.style.opacity = b ? 1 : 0;
    if (!b) { navOn = false; return; }
    navG.to(b, now || !navOn);
    navOn = true;
  }
  if (nav) {
    nav.addEventListener("pointerover", e => { const b = e.target.closest(".grp"); if (b && !touch) navGlide(b); });
    nav.addEventListener("pointerleave", () => navGlide());
  }

  // The arrow that points from a list into the stage
  const ARROW = '<span class="k-ptr" aria-hidden="true"><i class="sh"></i><i class="hd"></i></span>';
  class Arrow {
    constructor(box) { this.el = $(".k-ptr", box); this.box = box; this.y = new Spring(v => { this.el.style.transform = `translate3d(0,${v.toFixed(2)}px,0)`; }, 0, 27); this.off = true; }
    to(y, now) { this.el.style.opacity = 1; this.y.go(y, now || this.off); this.off = false; }
    hide() { this.el.style.opacity = 0; this.off = true; }
  }

  // the most rows that can keep the order they're in
  const steady = seq => {
    const tails = [], prev = seq.map(() => -1), out = new Set();
    seq.forEach((v, i) => {
      if (v < 0) return;
      let a = 0, b = tails.length;
      while (a < b) { const m = (a + b) >> 1; if (seq[tails[m]] < v) a = m + 1; else b = m; }
      if (a) prev[i] = tails[a - 1];
      tails[a] = i;
    });
    for (let k = tails.length ? tails[tails.length - 1] : -1; k >= 0; k = prev[k]) out.add(k);
    return out;
  };

  // A list whose rows are told apart by a key. Rows that keep their order glide to their new place; one that would have to
  // cross another fades out and comes back where it belongs, so names never pile up (12/28/2026).
  let wide = innerWidth;
  addEventListener("resize", () => { wide = innerWidth; });
  class Rows {
    constructor(ul, make, fill) { this.ul = ul; this.make = make; this.fill = fill; this.map = new Map(); this.keys = []; }
    // (--lap on the list: its rows stand side by side, joined, each that far over the one before. Plan's do on a big screen)
    get h() { if (this.hv !== wide) { const c = getComputedStyle(this.ul); this.hv = wide; this.lp = parseFloat(c.getPropertyValue("--lap")) || 0; this.ht = parseFloat(c.getPropertyValue("--row")) || 62; } return this.ht; }
    get lap() { return this.h && this.lp; }
    set(items, now) {
      const lap = this.lap, room_ = lap && this.ul.clientWidth;
      if (room_ && items.length) { const w = (room_ + lap * (items.length - 1)) / items.length; this.ht = w - lap; this.ul.style.setProperty("--w", w.toFixed(2) + "px"); }
      const h = this.h, first = !this.keys.length, seen = new Set(), tall = lap ? "" : items.length * h + "px", was = new Map(this.keys.map((k, i) => [k, i]));
      const stay = first || now ? null : steady(items.map(it => was.has(it.k) ? was.get(it.k) : -1));
      if (stay && stay.size * 2 < items.length) stay.clear();   // (when fewer than half stay, it's a new list: all at once, no waiting)
      const all = stay && !stay.size;
      // (when some leave or fade over, the others wait for them to be gone before they move up)
      const wait = stay && (stay.size < items.filter(it => this.map.has(it.k)).length || this.keys.length > stay.size), glide = r => r.y.go(r.to, r.to > 1400 && r.y.x > 1400);
      if (!stay) { clearTimeout(this.late); this.late = 0; }
      this.ul.classList.toggle("all", !!all);
      items.forEach((it, i) => {
        let r = this.map.get(it.k);
        const old = !!r, back = r && r.gone;
        if (r && r.gone) { clearTimeout(r.gone); r.gone = 0; r.li.classList.remove("out"); }
        if (!r) {
          const li = document.createElement("li");
          li.dataset.k = it.k;
          li.innerHTML = this.make(it);
          r = { li, ic: A.icons, y: new Spring(v => { li.style.transform = this.lp ? `translate3d(${v.toFixed(1)}px,0,0)` : `translate3d(0,${v.toFixed(1)}px,0)`; }, i * h, 21) };
          r.y.draw(i * h);
          if (!first && !now) li.className = "in";   // (fades in by itself: an animation, so nothing has to be measured)
          this.map.set(it.k, r);
          this.ul.append(li);
        }
        else if (r.ic !== A.icons) { r.ic = A.icons; r.li.innerHTML = this.make(it); delete r.li.dataset.id; }   // (drawn before the icons and rarities were in)
        // (rows far below the fold just take their place)
        r.to = i * h;
        if (!stay && r.hop) { clearTimeout(r.hop); r.hop = 0; r.li.classList.remove("hop"); }
        if (!r.hop) {
          if (stay && old && (back || !stay.has(i)) && Math.abs(r.y.x - r.to) > 2) {
            r.li.classList.add("hop");
            const o = r;
            r.hop = setTimeout(() => { o.hop = 0; o.y.go(o.to, true); o.li.classList.remove("hop"); }, all ? 105 : 250);
          } else if (!stay) r.y.go(r.to, true);
          else if (!wait && !this.late) glide(r);
        }
        r.it = it;
        r.li.classList.toggle("k-1st", !i);
        if (this.fill) this.fill(r.li, it, i);
        seen.add(it.k);
      });
      this.map.forEach((r, k) => { if (!seen.has(k) && !r.gone) { r.li.classList.add("out"); r.gone = setTimeout(() => { r.li.remove(); this.map.delete(k); }, now ? 0 : 240); } });
      this.keys = items.map(x => x.k);
      if (wait && !this.late) this.late = setTimeout(() => { this.late = 0; this.map.forEach(r => { if (!r.gone && !r.hop) glide(r); }); }, 95);
      if (this.ul.style.height !== tall) this.ul.style.height = tall;
      clearTimeout(this.sort);   // the page's own order follows once things have settled (Tab, screen readers)
      this.sort = setTimeout(() => { if (!this.ul.contains(document.activeElement) && this.keys.some((k, i) => this.ul.children[i] !== this.li(k))) this.keys.forEach(k => { const r = this.map.get(k); if (r) { r.li.classList.remove("in"); this.ul.append(r.li); } }); }, 900);   // (without "in": put back, its fade would start over and the list blink)
    }
    at(k) { return this.keys.indexOf(k); }
    li(k) { const r = this.map.get(k); return r && r.li; }
    on(k) { this.map.forEach((r, key) => { const b = r.li.firstElementChild; b.classList.toggle("on", key === k); }); }
    // (on a whole pixel: between two, small letters smear)
    snap() {
      const u = this.ul, p = u.closest(".k-page"), z = scale(), f = spot(u).top - spot(p).top - (this.off || 0), off = Math.round(f * z) / z - f;
      if (Math.abs(off - (this.off || 0)) > 0.01) { this.off = off; u.style.top = off.toFixed(3) + "px"; }
    }
    // (a list on a page you've left can't be measured: something it waited for came in late. It keeps the place it had, and is measured again when it shows)
    place(k, same) {
      if (!this.ul.offsetParent) return Math.round((this.top = this.top || 0) + this.at(k) * this.h);
      if (!same || this.top === undefined) { this.snap(); const z = this.z = scale(); this.top = Math.round((spot(this.ul).top - spot(this.ul.offsetParent).top) * z) / z; } return Math.round((this.top + this.at(k) * this.h) * this.z) / this.z; }   // (same: nothing above the list has changed)
  }

  // The big picture beside a list. Each thing pointed at has a layer of its own, kept once made; the next one fades in
  // over the last when its picture is ready.
  const saver = !!(navigator.connection && navigator.connection.saveData), idle = f => (window.requestIdleCallback ? requestIdleCallback(f, { timeout: 1500 }) : setTimeout(f, 60));
  class Stage {
    constructor(el) { this.el = el; this.map = new Map(); }
    make(k, build) {
      const l = document.createElement("div");
      l.className = "k-ly";
      l.inert = true;
      l.innerHTML = build();
      this.el.append(l);
      this.map.set(k, l);
      if (this.map.size > 16) { const [key, gone] = [...this.map].find(x => x[0] !== k && !x[1].classList.contains("on")); gone.remove(); this.map.delete(key); }
      return l;
    }
    // Makes the next ones while nothing else is happening, so pointing at them only has to fade them in: [[key, build, then]]
    warm(L) {
      if (saver) return;
      const id = this.warming = {}, next = () => {
        if (this.warming !== id || !L.length) return;
        if (moving.size || document.hidden) { setTimeout(next, 250); return; }
        const [k, build, then] = L.shift();
        if (!this.map.has(k)) { const l = this.make(k, build); $$("[data-pic]", l).forEach(e => picture(e.dataset.pic).then(() => { e.style.backgroundImage = `url("${e.dataset.pic}")`; })); if (then) then(l); }
        idle(next);
      };
      idle(next);
    }
    show(k, build, then) {
      if (this.k === k) return;
      this.k = k;
      let l = this.map.get(k);
      if (!l) {
        l = this.make(k, build);
      }
      const urls = $$("[data-pic]", l).map(e => e.dataset.pic), go = () => {
        if (this.k !== k) return;
        $$("[data-pic]", l).forEach(e => { if (!e.style.backgroundImage) e.style.backgroundImage = `url("${e.dataset.pic}")`; });
        const cap = $(".k-cap", l), stk = $(".k-stk", l);
        if (cap && stk) stk.style.setProperty("--c", cap.offsetHeight + "px"); else l.offsetWidth;
        this.map.forEach((x, key) => { x.classList.toggle("on", key === k); x.inert = key !== k; });
        if (then) then(l);
      };
      if (urls.every(u => ready[u] && ready[u].in)) go();
      else Promise.race([Promise.all(urls.map(picture)), wait(900)]).then(go);
    }
    clear() { this.warming = null; this.map.forEach(l => l.remove()); this.map.clear(); this.k = null; }
  }

  // Phones: what the stage says on a big screen comes up from the bottom, and goes back down with a finger
  const sheet = (() => {
    const el = document.createElement("div");
    el.className = "k-sheet";
    el.innerHTML = '<div class="k-sh-in" role="dialog" aria-modal="false"><button type="button" class="k-grip" aria-label="Close"></button><div class="k-sh-b"></div></div>';
    document.body.append(el);
    const box = $(".k-sh-in", el), body = $(".k-sh-b", el);
    let open = false, h = 0, from = null, y0 = 0, t0 = 0, step = false, skip = 0;   // (step: the browser's Back closes it, 12/28/2026)
    const y = new Spring(v => { box.style.transform = `translate3d(0,${v.toFixed(1)}px,0)`; }, 900, 20);
    y.done = () => { if (!open) { el.classList.remove("on"); body.textContent = ""; } };
    const shut = () => { if (!open) return; open = false; el.classList.remove("up"); y.go(h + 30); };
    const close = () => { shut(); if (step) { step = false; skip++; window.history.back(); } };
    const drag = e => { const t = e.touches[0]; if (from === null) return; const d = t.clientY - from; if (d > 0) { y.go(d, true); if (e.cancelable) e.preventDefault(); } };
    box.addEventListener("touchstart", e => { from = body.scrollTop <= 0 || e.target.closest(".k-grip") ? e.touches[0].clientY : null; y0 = from; t0 = Date.now(); }, { passive: true });
    box.addEventListener("touchmove", e => { if (from !== null && e.touches[0].clientY < from) { if (y.x <= 0) from = null; } drag(e); }, { passive: false });
    box.addEventListener("touchend", e => { if (from === null) return; const d = e.changedTouches[0].clientY - y0, fast = d / Math.max(1, Date.now() - t0); from = null; if (d > h * 0.3 || (d > 24 && fast > 0.5)) close(); else y.go(0); });
    $(".k-grip", el).addEventListener("click", close);
    document.addEventListener("keydown", e => { if (e.key === "Escape") close(); });
    document.addEventListener("click", e => { if (open && !box.contains(e.target) && !near(e, "[data-sheet], .k-row, .k-ed") && document.contains(e.target)) close(); });
    return { close, get on() { return open; },
      stepped() { if (skip) { skip--; return true; } if (!step) return false; step = false; shut(); return true; },   // Back was pressed: ours?
      took() { const was = step; step = false; return was; },   // another page takes the sheet's step over
      show(html, then) {
      body.innerHTML = html;
      body.scrollTop = 0;
      el.classList.add("on");
      h = box.offsetHeight;
      const was = open;
      open = true;   // (first: the spring's end clears a closed sheet)
      if (!was) { y.go(h + 30, true); if (!step) { step = true; window.history.pushState(window.history.state, ""); } }
      el.offsetWidth;
      el.classList.add("up");
      y.go(0);
      if (then) then(body);
    }, body };
  })();

  // A panel that opens under its button: your professions, Crafting's filters
  let popOpen = null;
  function popover(btn, box, onOpen) {
    const set = on => {
      if (on && popOpen && popOpen !== set) popOpen(false);
      popOpen = on ? set : popOpen === set ? null : popOpen;
      if (on && onOpen) { segs.forEach(s => { if (box.contains(s.el)) segs.delete(s); }); onOpen(); }   // (it's filled afresh each time)
      box.classList.toggle("on", on);
      box.inert = !on;
      btn.setAttribute("aria-expanded", String(on));
      if (on) segs.forEach(s => { if (box.contains(s.el)) s.glide(null, true); });
    };
    box.inert = true;
    btn.setAttribute("aria-expanded", "false");
    btn.addEventListener("click", e => { e.stopPropagation(); set(!box.classList.contains("on")); });
    box.addEventListener("click", e => e.stopPropagation());
    return set;
  }
  document.addEventListener("click", e => { if (popOpen && document.contains(e.target)) popOpen(false); });
  document.addEventListener("keydown", e => { if (e.key === "Escape" && popOpen) popOpen(false); });

  // A page can change or scroll under a mouse that lies still. That isn't pointing at anything, until it moves.
  let mx = -1, my = -1, under = null;
  document.addEventListener("pointerover", e => {
    if (e.pointerType !== "mouse" || !e.isTrusted) return;
    under = mx < 0 || (e.clientX === mx && e.clientY === my) ? e.target : null;
    if (under) e.stopPropagation();
  }, true);
  // (the same for the item tooltips. One whose name was just redrawn has nothing left to leave, so it's put away here)
  let tipped = null;
  const untip = () => { tipped = null; try { window.WH.Tooltips.hide(); } catch (e) { /* its script isn't in */ } };
  document.addEventListener("mouseover", e => {
    if (tipped && !tipped.isConnected) untip();
    if (under && e.isTrusted) e.stopPropagation(); else tipped = near(e, "a.k-tip, a.tip");
  }, true);
  document.addEventListener("pointermove", e => {
    if (e.pointerType !== "mouse" || (e.clientX === mx && e.clientY === my)) return;
    mx = e.clientX; my = e.clientY;
    if (!under) return;
    const t = under;
    under = null;
    if (!t.isConnected) return;
    t.dispatchEvent(new PointerEvent("pointerover", { bubbles: true, pointerType: "mouse", clientX: mx, clientY: my }));
    t.dispatchEvent(new MouseEvent("mouseover", { bubbles: true, clientX: mx, clientY: my }));
  }, { capture: true, passive: true });

  // On the way from a row to its own panel the mouse crosses the rows in between. While it's headed for the panel (inside
  // the wedge from where it was to the panel's near corners) they're left alone; a row it stops or turns on is picked.
  // Side by side under the panel (across() says so) the whole page changes with the pick, so the mouse has to rest on one,
  // and on its way up to the panel's button it picks nothing.
  function hover(box, panel, sel, pick, across) {
    if (touch) return;
    const trail = [];
    let t = 0, want = null, last = 0;
    const climbs = () => { const a = trail[0], p = trail[trail.length - 1]; return trail.length > 1 && performance.now() - last < 90 && a.y - p.y > 2; };
    const rested = () => { clearTimeout(t); t = setTimeout(() => { if (want) { if (climbs()) rested(); else take(); } }, 130); };
    const bound = () => {
      const a = trail[0], p = trail[trail.length - 1];
      if (phoneQ.matches || trail.length < 2 || p.x - a.x < 4) return false;
      const q = panel.getBoundingClientRect(), far = q.left - a.x, s = (p.y - a.y) / (p.x - a.x);
      return far > 0 && s > (Math.max(q.top, 0) - 40 - a.y) / far && s < (Math.min(q.bottom, innerHeight) + 40 - a.y) / far;
    };
    const take = () => { const b = want; want = null; clearTimeout(t); if (b && b.isConnected) pick(b); };
    const later = () => { clearTimeout(t); t = setTimeout(() => { if (!want) return; if (performance.now() - last < 90 && bound()) later(); else take(); }, 100); };
    box.addEventListener("pointermove", e => {
      last = performance.now();
      trail.push({ x: e.clientX, y: e.clientY, t: last });
      while (trail.length > 2 && last - trail[0].t > 130) trail.shift();
      if (want && !(across && across()) && !bound()) take();
    }, { passive: true });
    box.addEventListener("pointerover", e => {
      const b = e.target.closest(sel);
      if (!b) return;
      if (e.isTrusted) { const now_ = performance.now(); if (now_ - last > 200) trail.length = 0; trail.push({ x: e.clientX, y: e.clientY, t: now_ }); last = now_; }
      want = b;
      if (e.isTrusted && across && across()) rested(); else if (e.isTrusted && bound()) later(); else take();
    });
    box.addEventListener("pointerleave", () => { want = null; trail.length = 0; clearTimeout(t); });
  }

  // Pointing at a row moves the arrow at once; the stage follows when the mouse rests on it for a moment
  let restT = 0;
  const rest = (fn, now) => { clearTimeout(restT); if (now) fn(); else restT = setTimeout(fn, 55); };
  function said(b, text) {   // "Copied" in the button's own place, its width kept
    if (b.dataset.was) return;
    b.dataset.was = b.innerHTML;
    b.style.minWidth = b.offsetWidth + "px";
    b.textContent = text;
    setTimeout(() => { b.innerHTML = b.dataset.was; delete b.dataset.was; b.style.minWidth = ""; }, 1500);
  }
  const copy = (b, text) => { const no = () => said(b, "Press Ctrl+C"); try { navigator.clipboard.writeText(text).then(() => said(b, "Copied"), no); } catch (e) { no(); } };
  document.addEventListener("click", e => { if (near(e, ".k-nl") && !e.ctrlKey && !e.metaKey && !e.shiftKey) e.preventDefault(); }, true);
  document.addEventListener("focusin", e => { const b = near(e, ".k-nl") && near(e, "button"); if (b) b.focus({ preventScroll: true }); });
  document.addEventListener("click", e => {
    const b = near(e, "[data-copy]"), g = near(e, "[data-to]");
    if (b) copy(b, b.dataset.copy);
    if (g) { e.preventDefault(); const [sec, tab] = g.dataset.to.split("/"); if (g.dataset.pick) MarginLook.pick(sec, g.dataset.pick); leave(() => A.go(sec, tab)); }
  });
  const table = (rows, a, b, c) => `<div class="k-tb"><div class="k-th"><span>${a}</span><span>${b}</span><span>${c}</span></div>` +
    rows.map(r => `<div class="k-tr"${r.d === undefined ? "" : ` data-h="${r.d}"`}>${r.icon || ico(r.id)}<b>${r.id ? tip(r.id, r.n, r.rq) : esc(r.n)}</b><span class="k-soft">${r.q || ""}</span><span class="k-w">${r.w}</span></div>`).join("") + "</div>";

  // ------------------------------------------------------------------ pages
  const pages = {}, wants = {}, room = () => look.clientWidth + "x" + innerHeight + "x" + innerWidth;
  let now, nowOwn = null, turning = 0;
  function page(name, html, start, draw, extra) { pages[name] = Object.assign({ html, start, draw, fit() { const v = room(); if (this.at !== v && this.size) this.size(); this.at = v; } }, extra); }   // (fit: only when the window changed)
  function made(name) {
    const p = pages[name];
    if (!p.el) {
      p.el = document.createElement("div");
      p.el.className = "k-page";
      p.el.hidden = true;
      p.el.innerHTML = p.html;
      look.append(p.el);
      p.start(p.el);
    }
    return p.el;
  }
  // From one page to the next: the last one fades where it stood while the new one comes up in its place
  function turn(own, key) {
    seen();
    untip();
    navGlide();
    if (key === now) return;
    const from = now === undefined ? null : nowOwn ? pages[nowOwn].el : old, to = own ? made(own) : old, y = scrollY;
    const first = now === undefined;
    if (nowOwn && pages[nowOwn].left) pages[nowOwn].left();
    now = key; nowOwn = own;
    sheet.close();
    if (popOpen) popOpen(false);
    document.body.classList.toggle("k-own", !!own);
    look.hidden = false; old.hidden = false;
    clearTimeout(turning);
    [...look.children, old].forEach(e => { if (e !== from && e !== to) { e.hidden = true; e.classList.remove("k-go", "k-come", "k-out"); } });
    to.classList.remove("k-go", "k-out");
    to.style.removeProperty("--S");
    to.hidden = false;
    if (first) { old.hidden = to !== old; look.hidden = !own; return; }
    if (y) window.scrollTo({ top: 0, behavior: "instant" });
    if (calmQ.matches) { if (from && from !== to) from.hidden = true; look.hidden = !own; old.hidden = !!own; return; }
    if (from && from !== to) { from.style.setProperty("--y", y + "px"); from.classList.remove("k-come"); from.classList.add("k-go"); from.classList.remove("k-out"); }
    to.classList.add("k-come");
    to.offsetWidth;
    requestAnimationFrame(() => requestAnimationFrame(() => to.classList.remove("k-come")));
    turning = setTimeout(() => { if (from && from !== to) { from.hidden = true; from.classList.remove("k-go"); } look.hidden = !nowOwn; old.hidden = !!nowOwn; }, 260);
  }
  // A click on a tab: the page you're on starts fading at once, and the next one is made while it does
  function leave(go) {
    const from = now === undefined ? null : nowOwn ? pages[nowOwn].el : old, was = now;
    if (!from || calmQ.matches) { go(); return; }
    from.style.setProperty("--S", getComputedStyle(from).getPropertyValue("--S"));   // (the small tabs may come or go: what's fading stays where it was)
    from.classList.add("k-out");
    requestAnimationFrame(() => setTimeout(() => { go(); if (now === was) { from.classList.remove("k-out"); from.style.removeProperty("--S"); } }));
  }
  let drawn = {};
  const ahead = {};   // the pictures a page opens with, asked for as the mouse rests on its tab
  const needed = { plan: () => [A.art(), A.boards(), month()], prices: () => [month()], call: () => [month()], routes: () => [A.routes(), A.art()].concat(prefs.gp === "Skinning" ? [A.skins(), A.salesFor(A.settings().house)] : []),
    dungeons: () => [A.dungeons(), A.verified(), A.art(), A.boards()] };
  const MarginLook = window.MarginLook = {
    owns: (sec, tab) => sec === "crafting" ? (tab === "rank" ? "crafting" : null) : sec === "dungeons" ? (tab === "clears" ? "dungeons" : null) : pages[sec] ? sec : null,
    turn, leave,
    draw(name, s) { drawn[name] = s; made(name); const p = pages[name], v = room(); if (p.at === undefined) p.at = v; p.draw(s); segs.forEach(g => { if (g.fresh) g.glide(null, true); }); },
    pick(kind, a, b) { wants[kind === "recipe" ? "crafting" : kind === "route" ? "routes" : kind === "dungeon" ? "dungeons" : kind] = b === undefined ? a : [a, b]; },
    needs: sec => Promise.all((needed[sec] || (() => []))()),   // (what a page shows besides the prices: app.js lifts the cover once it's all in)
    ahead: sec => Promise.resolve(ahead[sec] ? ahead[sec]() : []).then(u => u.filter(Boolean)),
    // The prices didn't come: one plain page that says so, instead of a page with nothing in it
    none() {
      if (now !== undefined) return;
      if (tabs) tabs.hidden = true;
      old.hidden = true; look.hidden = false;
      look.innerHTML = '<div class="k-page"><div class="k-none"><h1>The prices didn\'t load</h1><p class="k-sub">Check your connection, then try again. If Margin itself is having trouble, it usually passes within the hour.</p><button type="button" class="k-btn">Try again</button></div></div>';
      $(".k-none .k-btn").addEventListener("click", () => location.reload());
    },
    stepped: () => sheet.stepped(), took: () => sheet.took(),
    get page() { return nowOwn; }, Spring, moving
  };
  let sizeT = 0, roomy = 0;
  const sized = () => {
    clearTimeout(sizeT);
    sizeT = setTimeout(() => { navGlide(null, true); segs.forEach(g => g.glide(null, true)); if (nowOwn) pages[nowOwn].fit(); }, 90);
  };
  addEventListener("resize", sized);
  new ResizeObserver(() => { const w = look.clientWidth; if (w && w !== roomy) { roomy = w; wide = innerWidth; sized(); } }).observe(look);   // (its width can come after the window's own word of it)
  // The page's own letters can come after it's drawn, a pixel or two taller or shorter than the ones standing in for them:
  // everything placed by measure is placed again (the arrow stood 1 to 2 pixels off its row, Linux and slow connections, 12/29/2026)
  const lettersIn = () => { navGlide(null, true); segs.forEach(g => g.glide(null, true)); if (nowOwn && pages[nowOwn].size) pages[nowOwn].size(); };
  if (document.fonts && document.fonts.ready) { document.fonts.ready.then(lettersIn); if (document.fonts.addEventListener) document.fonts.addEventListener("loadingdone", lettersIn); }
  // The search: a line across the header, its answers under it, the page dimmed behind
  const top = $(".topbar"), find = document.getElementById("siteSearch"), dim = document.createElement("div");
  dim.className = "ss-dim";
  document.body.append(dim);
  const seek = on => { top.classList.toggle("searching", on); dim.classList.toggle("on", on); if (on) requestAnimationFrame(() => find.focus({ preventScroll: true })); else find.blur(); };
  if (find) {
    document.getElementById("ssOpen").addEventListener("click", () => seek(true));
    dim.addEventListener("click", () => seek(false));
    find.addEventListener("blur", () => setTimeout(() => { if (document.activeElement !== find && !document.getElementById("siteResults").contains(document.activeElement)) seek(false); }, 180));
    document.addEventListener("keydown", e => {
      if (e.key === "Escape") { const was = top.classList.contains("searching"); seek(false); if (was) document.getElementById("ssOpen").focus({ preventScroll: true }); }
      if ((e.key === "/" || (e.key === "k" && (e.ctrlKey || e.metaKey))) && !(document.activeElement || document.body).matches("input:not([type=range]):not([type=checkbox]), textarea, select")) { e.preventDefault(); seek(true); }
    });
  }
  const addBtn = document.getElementById("getAddon");
  if (addBtn) addBtn.addEventListener("click", () => leave(() => A.go("addon")));

  window.MarginKit = { extras, moving, needed, ahead, A, $, $$, calmQ, phoneQ, touch, clamp, wait, esc, plural, Spring, run, picture, painting, big, scale, spot, M, nb, G, pct, hm, hs, TIMES, iconUrl, ico, nameOf, tip, named, pic, untip, store, prefs, keepPrefs,
    today, dayDate, visits, lastDay, md, since, month, history, Seg, ARROW, Arrow, Rows, Stage, sheet, popover, idle, saver, rest, hover, said, copy, table, page, pages, wants };
})();
