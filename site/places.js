// The new look's other pages: Market (rewind the prices), Call tomorrow, Full clears, Routes, Raid and the addon.
(function () {
  "use strict";
  const K = window.MarginKit, P0 = window.MarginPages;
  if (!K || !P0) return;
  const { A, $, $$, calmQ, phoneQ, touch, clamp, esc, plural, Spring, run, picture, painting, scale, spot, M, nb, G, pct, hm, hs, TIMES, ico, nameOf, tip, named, pic, store, prefs, keepPrefs, idle, saver,
    today, visits, lastDay, md, since, month, history, extras, Seg, ARROW, Arrow, Rows, Stage, sheet, rest, hover, said, copy, table, page, pages, wants } = K;
  const { row, foot, btn, code, sig, base, phone, cutOf, focus, record, dropRows, timed, loopIcon, nodesOf, mapArt, walk, lightNodes, watch, moved, dayBack } = P0;
  const CF = "https://www.curseforge.com/wow/addons/margintools", WAGO = "https://addons.wago.io/addons/margin-tools";
  const cnt = P0.cnt, usual = v => { const s = v.filter(Boolean).slice(-15, -1).sort((a, b) => a - b); return s.length ? s[Math.floor((s.length - 1) / 2)] : null; };

  // ------------------------------------------------------------------ Market: pull the day back, and the page goes with it
  page("prices", `<div class="k-two k-mkt"><section class="k-lf">${ARROW}<input type="search" class="k-in k-find" placeholder="Any item" aria-label="Find any item"><h1></h1><p class="k-sub"></p><div class="k-ctl"><div class="k-which"></div></div><ul class="k-ul"></ul><p class="k-empty k-soft" hidden></p></section>
    <section class="k-st flat"><div class="k-px"><h2></h2><div class="k-tri"><div><span class="k-soft t0"></span><b class="v1"></b></div><div><span class="k-soft">Now</span><b class="v2"></b></div><div><span class="k-soft">Change</span><b class="v3"></b></div></div>
    <div class="k-ch" role="slider" tabindex="0" aria-label="Day to compare with" aria-valuemin="0"><svg aria-hidden="true"><defs><clipPath id="kAfter"><rect x="0" y="-40" width="4000" height="1200"/></clipPath></defs><path class="g"/><path class="o"/><g clip-path="url(#kAfter)"><path class="n"/></g><circle class="d" r="6.5"/><circle class="e" r="6.5"/></svg><div class="k-hold"><span></span><i></i></div><div class="k-ax"></div></div>
    <div class="k-under"><button type="button" class="k-btn nv k-play">Play the month</button><p class="k-soft"></p></div><div class="k-more2"></div></div></section></div>`,
  function (el) {
    const P = this, c = $(".k-ch", el), svg = $("svg", c), hold = $(".k-hold", c), clip = $("#kAfter rect", c);
    P.f = "all"; P.q = ""; P.seen = new Map();
    P.list = new Rows($("ul", el), x => row(pic(x.x.id), named(x.x.id, x.x.name, x.x.q), "", "", "ch"), (li, o) => {
      const u = $(".k-soft", li), v = $(".k-v", li), then = o.x.line ? `${M(o.x.line[P.d])} then, ${M(o.x.line[P.n])} now` : o.x.none ? "not listed here lately" : "", ch = o.x.line ? (P.d === P.n ? "" : pct(o.r)) : "";
      if (u.innerHTML !== then) u.innerHTML = then;
      if (v.textContent !== ch) v.textContent = ch;
    });
    P.arrow = new Arrow($(".k-lf", el));
    // Whatever changes height above the list takes the arrow along with its row, in the same picture
    const above = new ResizeObserver(() => {
      if (!$("ul", el).offsetParent || !P.on || !P.items || P.list.at(P.on) < 0) return;   // (another page is open: this one is placed again when it shows)
      const was = P.list.top, y = P.list.place(P.on), by = P.list.top - was;
      if (!by) return;
      P.arrow.y.x += by; P.arrow.y.draw(P.arrow.y.x); P.arrow.to(y);
    });
    ["h1", ".k-sub", ".k-ctl"].forEach(q => above.observe($(q, el)));
    // where the day is: a finger moves it straight, everything else glides it there
    P.x = new Spring(v => {
      const w = P.w || 0, px = w * v / Math.max(1, P.n);
      hold.style.transform = `translate3d(${px.toFixed(1)}px,0,0)`;
      clip.setAttribute("x", px.toFixed(1));
      dot(v);
      const d = clamp(Math.round(v), 0, P.n);
      if (d !== P.d) { P.d = d; P.dayTurned(); }
    }, 0, 17);
    P.x.end = 0.002;
    P.Y = null;
    const y = v => { const k = clamp(Math.floor(v), 0, P.n - 1), t = v - k; return P.Y[k] + (P.Y[k + 1] - P.Y[k]) * t; };
    const dot = v => { if (P.Y) $(".d", svg).setAttribute("transform", `translate(${(P.w * v / P.n).toFixed(1)} ${y(v).toFixed(1)})`); };
    const path = () => { const d = P.Y.map((v, k) => (k ? "L" : "M") + (P.w * k / P.n).toFixed(1) + " " + v.toFixed(1)).join(""); $(".o", svg).setAttribute("d", d); $(".n", svg).setAttribute("d", d); $(".e", svg).setAttribute("transform", `translate(${P.w} ${P.Y[P.n].toFixed(1)})`); dot(P.x.x); };
    P.morph = new Spring(t => { if (!P.from || !P.goal) return; P.Y = P.goal.map((g, k) => P.from[k] + (g - P.from[k]) * t); path(); }, 1, 16);
    P.morph.end = 0.001;
    P.draw2 = now => {
      const x = P.cur;
      if (!P.w) { P.w = c.clientWidth; P.hh = svg.clientHeight || 260; }   // (once, then when its room changes, below: this runs while the month plays)
      const h = P.hh;
      if (!x || !x.line || !P.w) return;
      svg.setAttribute("viewBox", `0 0 ${P.w} ${h}`);
      $(".g", svg).setAttribute("d", `M0 ${h - 1}H${P.w}`);
      const v = x.line, lo = Math.min(...v), hi = Math.max(...v);
      P.goal = v.map(p => h - 14 - (h - 34) * (hi > lo ? (p - lo) / (hi - lo) : 0.5));
      P.from = P.Y && P.Y.length === P.goal.length && !now ? P.Y.slice() : P.goal.slice();
      P.morph.x = 0; P.morph.v = 0;
      P.morph.go(1, now || !P.Y);
      P.x.draw(P.x.x);
      const at = d => `${P.w * d / P.n}px`, ld = P.last;
      $(".k-ax", c).innerHTML = `<span style="left:0;transform:none">${md(P.first)}</span>` + (ld > P.n * 0.3 && ld < P.n - 2 ? `<span class="me" style="left:${Math.min(P.w * ld / P.n + 20, P.w - 54)}px;transform:translateX(-100%)">${!visits.last ? "yesterday" : P.w < 460 ? "last visit" : "your last visit"}</span>` : `<span style="left:${at(Math.round(P.n / 2))}">${md(P.first + Math.round(P.n / 2))}</span>`) + `<span style="left:${P.w}px;transform:translateX(-100%)">today</span>`;
    };
    // Its own room, not the window's: the line once kept a small window's width in a big one, beside its marker and dates
    // (12/29/2026, Zach: "Is our line supposed to match the dot?")
    new ResizeObserver(() => { if (c.clientWidth === P.w && svg.clientHeight === P.hh) return; P.w = 0; P.draw2(true); }).observe(c);
    P.numbers = () => {
      const x = P.cur;
      $(".t0", el).textContent = P.d === P.n ? "Today" : md(P.first + P.d);
      $("span", hold).textContent = P.d === P.n ? "today" : md(P.first + P.d);
      c.setAttribute("aria-valuenow", P.d); c.setAttribute("aria-valuetext", since(P.first + P.d));
      if (!x || !x.line) return;
      $(".v1", el).innerHTML = M(x.line[P.d]); $(".v2", el).innerHTML = M(x.line[P.n]); $(".v3", el).textContent = P.d === P.n ? "none" : pct(x.line[P.n] / x.line[P.d]);
    };
    // (where the heading has little room the month is three letters: "Since December 12" took a second line and pushed the list down
    // under your finger, and the arrow stayed behind; 12/29/2026)
    const sinceShort = d => innerWidth < 1181 ? since(d).replace(/([A-Z][a-z]{2})[a-z]+(?= \d)/, "$1") : since(d);
    // While the day is moving the rows hold still and only their numbers run. When it rests they find their order, once.
    let sayT = 0, restT = 0;
    P.dayTurned = () => {
      P.numbers();
      if (!P.playing && !P.q && P.f !== "busy" && P.items && P.items.length) {
        if (!P.held) P.held = P.items.filter(o => o.x.line).map(o => o.k);
        clearTimeout(restT);
        restT = setTimeout(() => { if (P.playing) return; P.held = null; P.relist(false, true); }, 200);
      }
      P.relist(false, true);
    };
    P.which = () => {
      const mo = P.mo, d = P.d, r = x => ({ k: x.id, x, r: x.line ? x.line[P.n] / x.line[d] : 1 });
      if (P.q) return (P.found || []).map(r);
      if (P.f === "watch") return Object.keys(watch).map(id => mo.by.get(id) || P.seen.get(id)).filter(Boolean).map(r).sort((a, b) => Math.abs(Math.log(b.r)) - Math.abs(Math.log(a.r)));
      if (P.f === "busy") return P.busy.map(r);
      return moved(mo, d, P.f === "all" ? "" : P.f).slice(0, 9).map(o => ({ k: o.x.id, x: o.x, r: o.r }));
    };
    P.relist = (now, same) => {
      if (!P.mo) return;
      const L = P.held ? P.held.map(id => { const x = P.mo.by.get(id) || P.seen.get(id); return { k: id, x, r: x.line[P.n] / x.line[P.d] }; }) : P.which(), none = $(".k-empty", el);
      // (the item whose line you're holding stays in the list, whatever the day does)
      if (same && !P.held && !P.q && (P.f === "all" || P.f === "up" || P.f === "down") && !L.some(o => o.k === P.on)) {
        const x = P.mo.by.get(P.on);
        if (x && x.line) { if (L.length > 8) L.pop(); L.push({ k: P.on, x, r: x.line[P.n] / x.line[P.d] }); }
      }
      P.items = L;
      $("h1", el).textContent = P.q ? "Any item" : P.f === "busy" ? "Where the gold is" : P.f === "watch" ? "Watching" : sinceShort(P.first + P.d);
      $(".k-sub", el).textContent = P.q ? "Prices at " + A.houseName(A.settings().house) : P.f === "busy" ? "The most gold changing hands a day" : P.f === "watch" ? "Kept on this device" : P.d === P.n ? "Pull the day back to see what moved" : P.d === P.last && visits.last ? "What moved since your last visit" : "What moved more than it usually does";
      P.list.set(L, now);
      none.hidden = L.length > 0;
      none.textContent = P.q ? (P.busyFind ? "Looking..." : "No item with that name.") : P.f === "watch" ? "Nothing yet. Open any item and choose Watch it: it shows up here, and on Plan when its price moves." : "Nothing moved more than it usually does. Pull the day further back.";
      if (!L.length) { P.arrow.hide(); return; }
      P.point(L.some(o => o.k === P.on) ? P.on : L[0].k, true, same);
    };
    P.point = (k, at, same) => {
      const o = P.items.find(x => x.k === k);
      if (!o) return;
      P.on = k;
      P.list.on(k);
      P.arrow.to(P.list.place(k, same));
      rest(() => P.open(o.x), at);
    };
    P.open = x => {
      if (P.cur === x) return;
      P.cur = x;
      $("h2", el).innerHTML = tip(x.id, x.name, x.q);
      const px = $(".k-px", el);
      px.classList.toggle("bare", !x.line);
      if (x.line) {
        const lo = Math.min(...x.line), hi = Math.max(...x.line);
        $(".k-under p", el).innerHTML = `Low ${nb(M(lo))} on ${md(P.first + x.line.lastIndexOf(lo))}, high ${nb(M(hi))} on ${md(P.first + x.line.lastIndexOf(hi))}. Usually ${Math.round(x.listed).toLocaleString("en-US")} listed.`;
        P.draw2();
        P.numbers();
      }
      clearTimeout(sayT);
      sayT = setTimeout(() => P.rest2(x), P.held ? 600 : 120);
    };
    // the item's other houses today, how fast it sells, and what to do with it
    P.rest2 = x => {
      const box = $(".k-more2", el), s = A.settings(), sd = A.soldFor(Number(x.id), s.house), pr = A.priceFor(A.data, s.house, x.id, "p25", false), slug = A.names && A.names[x.id] && A.names[x.id][2];
      const others = (A.data.houses || []).filter(h => String(h.id) !== String(s.house)).map(h => { const q = (A.data.prices[String(h.id)] || {})[x.id]; return q && q[1] > 0 ? { n: A.houseName(h.id), v: q[1] * 1e4, l: q[3] } : null; }).filter(Boolean).sort((a, b) => a.v - b.v);
      const mine = x.line ? x.line[x.line.length - 1] : pr ? pr.price * 1e4 : 0, low = others[0], top = others[others.length - 1];
      const says = [sd ? `About ${sd.avg < 1 ? "one sold every few days" : cnt(sd.avg) + " sold a day"} here.` : "", low && others.length > 2 ? `Today it's cheapest at ${low.n}, ${nb(M(low.v))}, and highest at ${top.n}, ${nb(M(top.v))}.` : ""].filter(Boolean).join(" ");
      box.innerHTML = (says ? `<p>${says}</p>` : "") + `<div class="k-ft">${btn("Add to shopping list", "", "nv add")}<button type="button" class="k-lk w"></button>${slug && A.region === "us" ? `<a class="k-lk" href="item/${esc(slug)}">Its own page</a>` : ""}</div>`;
      $(".add", box).addEventListener("click", e => { A.addItem(x.id, x.name, 1, mine / 1e4); said(e.target, "Added"); });
      const w = $(".w", box), t = () => { w.textContent = watch[x.id] ? "Stop watching" : "Watch it"; };
      t();
      w.addEventListener("click", () => { if (watch[x.id]) delete watch[x.id]; else watch[x.id] = { n: x.name, d: today, p: mine }; store.set("watch", watch); t(); if (!x.id || !P.mo.by.get(x.id)) P.seen.set(x.id, x); if (P.f === "watch") P.relist(); });
    };
    P.look = id => {   // an item outside the month's 420: its own history
      const n = A.names[id], x = { id: String(id), name: n[0], q: n[1], listed: 0, swing: 0 };
      return history(id).then(h => {
        if (!h || !h.line) { x.none = true; return x; }
        const pad = h.first - P.first, line = [];
        for (let k = 0; k <= P.n; k++) line.push(h.line[clamp(k - pad, 0, h.line.length - 1)]);
        x.line = line; x.listed = h.listed.reduce((a, b) => a + b, 0) / h.listed.length;
        P.seen.set(x.id, x);
        return x;
      });
    };
    P.find = q => {
      P.q = q.trim().toLowerCase();
      const turnNo = P.fn = (P.fn || 0) + 1;
      if (!P.q) { P.found = []; P.relist(); return; }
      A.histIndex().then(() => {
        if (turnNo !== P.fn || !A.names) return;
        const at = n => { const l = n.toLowerCase(), i = l.indexOf(P.q); return i < 0 ? 99 : i === 0 ? 0 : l[i - 1] === " " ? 1 : 2; };
        const hits = Object.keys(A.names).map(id => [id, at(A.names[id][0])]).filter(h => h[1] < 99).sort((a, b) => a[1] - b[1] || (P.mo.by.has(b[0]) - P.mo.by.has(a[0])) || A.names[a[0]][0].length - A.names[b[0]][0].length).slice(0, 8);
        const known = id => P.mo.by.get(id) || P.seen.get(id);
        P.busyFind = true;
        P.found = hits.map(h => known(h[0])).filter(Boolean);
        if (P.found.length || !hits.length) { P.busyFind = false; P.relist(); }
        Promise.all(hits.map(h => known(h[0]) || P.look(h[0]))).then(all => { if (turnNo !== P.fn) return; P.busyFind = false; P.found = all; P.relist(); });
      });
    };
    const lf = $(".k-lf", el), over = b => { if (b && !P.held && !P.down) P.point(b.parentNode.dataset.k); };
    hover(lf, $(".k-st", el), ".k-row", over); lf.addEventListener("focusin", e => over(e.target.closest(".k-row")));
    lf.addEventListener("click", e => { const b = e.target.closest(".k-row"); if (b) P.point(b.parentNode.dataset.k, true); });
    P.seg = new Seg($(".k-which", el), [["all", "Moves"], ["up", "Up"], ["down", "Down"], ["busy", "Busiest"], ["watch", "Watching"]], "all", k => { P.stop(); P.f = k; P.q = ""; $(".k-in", el).value = ""; P.relist(); }, "Which items");
    let typing = 0;
    $(".k-in", el).addEventListener("input", e => { clearTimeout(typing); typing = setTimeout(() => { P.stop(); P.find(e.target.value); }, 140); });
    // the month, played through once
    const play = $(".k-play", el);
    P.stop = () => { clearTimeout(restT); P.held = null; if (!P.playing) return; P.playing(); P.playing = null; P.held = null; play.textContent = "Play the month"; };
    play.addEventListener("click", () => {
      if (P.playing) { P.stop(); P.x.go(P.d); P.relist(); return; }
      const back = P.d === P.n ? P.last : P.d, n = P.n;
      play.textContent = "Stop";
      P.held = P.items.map(o => o.k).filter(id => { const x = P.mo.by.get(id) || P.seen.get(id); return x && x.line; });   // (the same rows all month: only their numbers run; they find their order when it ends)
      if (!P.held.length) P.held = null;
      if (calmQ.matches) { P.x.go(0, true); P.playing = () => {}; let d = 0; const t = setInterval(() => { if (!P.playing) return clearInterval(t); d++; P.x.go(d, true); if (d >= n) { clearInterval(t); P.stop(); } }, 420); return; }
      let start = null;
      const from = P.x.x, id = {}, step = t => {
        if (P.playId !== id) return;
        start = start || t;
        const s = (t - start) / 1000, lead = 0.7;
        const v = s < lead ? from * (1 - (s / lead) * (s / lead) * (3 - 2 * s / lead)) : (s - lead) / 9.5 * n;
        P.x.go(Math.min(v, n), true);
        if (v < n) requestAnimationFrame(step); else { P.stop(); setTimeout(() => { if (!P.playing && P.d === n) P.x.go(back); }, 900); }
      };
      P.playId = id;
      P.playing = () => { P.playId = null; };
      requestAnimationFrame(step);
    });
    const at = e => { const q = c.getBoundingClientRect(); return clamp((e.clientX - q.left) / q.width * P.n, 0, P.n); };
    c.addEventListener("pointerdown", e => { if (e.button) return; P.stop(); P.down = true; c.setPointerCapture(e.pointerId); P.x.w = 34; P.x.go(at(e)); });
    c.addEventListener("pointermove", e => { if (P.down) P.x.go(at(e)); });
    const up = () => { if (!P.down) return; P.down = false; P.x.w = 17; P.x.go(clamp(Math.round(P.x.to), 0, P.n)); };
    c.addEventListener("pointerup", up); c.addEventListener("pointercancel", up);
    c.addEventListener("keydown", e => { const k = { ArrowLeft: -1, ArrowDown: -1, ArrowRight: 1, ArrowUp: 1, Home: -99, End: 99 }[e.key]; if (k) { e.preventDefault(); P.stop(); P.x.go(clamp(Math.round(P.x.to) + k, 0, P.n)); } });
  },
  function (s) {
    const P = this, el = P.el, t = P.turn = (P.turn || 0) + 1;
    Promise.all([month(), A.item || wants.prices ? A.histIndex() : null]).then(([mo]) => {
      if (t !== P.turn) return;
      if (!mo) { $("h1", el).textContent = "Prices"; $(".k-sub", el).textContent = "The last month's prices fill in after the next hourly update."; el.classList.add("bare"); return; }
      el.classList.remove("bare");
      const key = sig(A.key(), A.region, Object.keys(A.icons.icons).length, !!A.sales), fresh = key !== P.key, want = wants.prices || A.item;
      delete wants.prices;
      if (fresh) {
        P.stop();   // (a month still playing, or rows being held, belong to the last auction house)
        P.key = key; P.mo = mo; P.first = mo.first; P.n = mo.n; P.last = dayBack(mo); P.cur = null; P.Y = null; P.seen.clear();
        P.list.set([], true); P.list.map.forEach(r => r.li.remove()); P.list.map.clear(); P.list.keys = [];
        $(".k-ch", el).setAttribute("aria-valuemax", P.n);
        P.busy = (A.topTraded(s, 40) || []).map(x => mo.by.get(String(x.id))).filter(Boolean).slice(0, 9);
        P.d = -1;
        P.x.x = P.x.to = P.last; P.w = $(".k-ch", el).clientWidth; P.d = P.last;
        Object.keys(watch).filter(id => !mo.by.has(id)).forEach(id => A.histIndex().then(() => A.names && A.names[id] && P.look(id).then(() => { if (P.f === "watch") P.relist(); })));
        P.numbers();
      }
      if (want) {
        const id = String(want);
        A.item = null;
        P.f = "all"; P.seg.set("all", true);
        const go = x => { if (!x) return; P.q = x.name.toLowerCase(); P.found = [x]; $(".k-in", el).value = x.name; P.on = x.id; P.relist(); };
        if (mo.by.has(id)) go(mo.by.get(id)); else A.histIndex().then(() => { if (A.names && A.names[id]) P.look(id).then(go); });
      } else if (fresh) P.relist(true);
      else P.draw2(true);
    });
  }, { size() { if (!this.items) return; this.draw2(true); this.list.set(this.items, true); if (this.on && this.list.at(this.on) >= 0) this.arrow.to(this.list.place(this.on), true); }, left() { this.stop(); } });

  // ------------------------------------------------------------------ Call tomorrow: five items a day, the same five for everyone at your house
  const calls = store.get("calls", {});   // {"us|1:113": {day: {id: [1 or -1, copper then]}}}
  const at = () => A.region + "|" + A.key();   // (the US and Europe have the same house numbers)
  const five = (mo, day) => {
    // The same for everyone at a house, and the same all day: every item draws a number from the day, the house and itself,
    // and the five lowest are it. So an item more or less in the running changes nothing for the rest; judged by
    // yesterday's price, which stands still. What was picked is kept, so today's five never change under your calls.
    const kept = store.get("five", {}), k = at(), had = kept[k] && kept[k][0] === day ? kept[k][1].map(id => mo.by.get(String(id))) : [];
    if (had.length === 5 && had.every(Boolean)) return had;
    const draw = id => { let h = 2166136261; for (const ch of day + "|" + k + "|" + id) h = Math.imul(h ^ ch.charCodeAt(0), 16777619) >>> 0; h ^= h >>> 15; h = Math.imul(h, 2246822507) >>> 0; return (h ^ (h >>> 13)) >>> 0; };
    const out = mo.items.filter(x => x.listed >= 25 && x.swing >= 0.02 && x.swing <= 0.3 && x.line[mo.n - 1] >= 5000).map(x => [draw(x.id), x]).sort((a, b) => a[0] - b[0]).slice(0, 5).map(x => x[1]);
    if (out.length === 5) { Object.keys(kept).forEach(x => { if (kept[x][0] < day) delete kept[x]; }); kept[k] = [day, out.map(x => x.id)]; store.set("five", kept); }
    return out;
  };
  // how a day's calls went: the next day's price against the price when you called. Yesterday's stay open until today is over.
  const judged = (mo, day) => {
    const c = (calls[at()] || {})[day] || {}, k = day + 1 - mo.first;
    return Object.keys(c).map(id => {
      const x = mo.by.get(id), then = c[id][1], now = x && k >= 0 && k <= mo.n ? x.line[k] : null;
      return { id, x, dir: c[id][0], then, now, right: now === null || now === then ? null : (now > then) === (c[id][0] > 0) };
    }).filter(r => r.x && r.now !== null);
  };
  const tally = mo => {
    const days = Object.keys(calls[at()] || {}).map(Number).filter(d => d + 1 < today).sort((a, b) => a - b), t = store.get("tally", {});
    const mine = t[at()] || (t[at()] = { r: 0, n: 0, best: 0, run: 0, upTo: 0 });
    days.filter(d => d > mine.upTo).forEach(d => { judged(mo, d).forEach(j => { if (j.right === null) return; mine.n++; if (j.right) { mine.r++; mine.run++; mine.best = Math.max(mine.best, mine.run); } else mine.run = 0; }); mine.upTo = d; });
    store.set("tally", t);
    return mine;
  };
  window.MarginCalls = { news(mo) {
    const y = judged(mo, today - 1), done = y.length ? y : null, t = (calls[at()] || {})[today];
    if (done) return `Your calls yesterday: ${y.filter(j => j.right).length} of ${y.length} right so far. <button type="button" class="k-lk" data-to="call">${t ? "See them" : "Call tomorrow"}</button>`;
    return "";
  } };
  page("call", `<div class="k-wrap k-call"><h1>Up or down tomorrow?</h1><p class="k-sub"></p><div class="k-five"></div><section class="k-past" hidden><h3></h3><div class="k-pl"></div></section></div>`,
  function (el) {
    const P = this;
    P.card = (x, mo, box) => {
      const d = document.createElement("article"), nowP = x.line[mo.n];
      d.className = "k-c5";
      d.innerHTML = `<h2>${ico(x.id)}${tip(x.id, x.name, x.q)}</h2><p><b>${M(nowP)}</b> <span class="k-soft">today</span></p><div class="k-cc"><svg aria-hidden="true"><path class="a"/><circle r="5"/></svg><span class="k-ptr k-aim" aria-hidden="true"><i class="sh"></i><i class="hd"></i></span></div><div class="k-seg k-ud" role="group" aria-label="${esc(x.name)} tomorrow"><button type="button" data-v="1">Up</button><button type="button" data-v="-1">Down</button></div>`;
      box.append(d);
      const c = $(".k-cc", d), aim = $(".k-aim", d), svg = $("svg", c);
      let y1 = 0, x1 = 0;
      const ang = new Spring(v => { aim.style.transform = `translate3d(${x1.toFixed(1)}px,${y1.toFixed(1)}px,0) rotate(${v.toFixed(2)}deg)`; }, 0, 15);
      const lay = () => {
        const W = c.clientWidth, H = c.clientHeight, v = x.line.slice(-12), lo = Math.min(...v), hi = Math.max(...v), n = v.length - 1, end = W - 104, Y = p => 60 + (H - 120) * (hi > lo ? 1 - (p - lo) / (hi - lo) : 0.5);
        svg.setAttribute("viewBox", `0 0 ${W} ${H}`);
        $(".a", svg).setAttribute("d", v.map((p, k) => (k ? "L" : "M") + (4 + (end - 4) * k / n).toFixed(1) + " " + Y(p).toFixed(1)).join(""));
        x1 = end; y1 = Y(v[n]);
        $("circle", svg).setAttribute("transform", `translate(${x1} ${y1})`);
        ang.draw(ang.x);
      };
      const mine = () => ((calls[at()] || {})[today] || {})[x.id], show = (dir, set) => { ang.go(dir ? -dir * 32 : 0); d.classList.toggle("set", !!set); $$(".k-ud button", d).forEach(b => { const on = set && +b.dataset.v === dir; b.classList.toggle("on", !!on); b.setAttribute("aria-pressed", String(!!on)); }); };
      const back = () => { const m = mine(); show(m ? m[0] : 0, m); };
      const call = dir => { const h = calls[at()] || (calls[at()] = {}), day = h[today] || (h[today] = {}); if (day[x.id] && day[x.id][0] === dir) delete day[x.id]; else day[x.id] = [dir, nowP]; Object.keys(h).filter(k => +k < today - 26).forEach(k => delete h[k]); store.set("calls", calls); back(); P.says(); };
      const side = e => { const q = c.getBoundingClientRect(); return (e.clientY - q.top) / scale() < y1 ? 1 : -1; };
      c.addEventListener("pointermove", e => { if (e.pointerType !== "touch" && !mine()) ang.go(-side(e) * 32); });
      c.addEventListener("pointerleave", back);
      c.addEventListener("click", e => call(side(e)));
      $$(".k-ud button", d).forEach(b => b.addEventListener("click", () => call(+b.dataset.v)));
      P.lays.push(lay);
      lay(); back();
      if (!mine()) ang.go(0, true); else ang.go(-mine()[0] * 32, true);
    };
    P.says = () => {
      const c = (calls[at()] || {})[today] || {}, n = Object.keys(c).length, t = P.t;
      $(".k-sub", el).innerHTML = (n < 5 ? (n ? `${5 - n} left to call. ` : "Five items at your auction house, new every day. Point the arrow, then come back tomorrow. ") : "All five called. Come back tomorrow to see how you did. ") +
        (t.n ? `<b>${t.r} of ${t.n} right so far</b>${t.best > 2 ? `, ${t.best} in a row at best` : ""}. ` : "") + "Kept on this device.";
    };
  },
  function (s) {
    const P = this, el = P.el, key = sig(A.key(), A.region, Object.keys(A.icons.icons).length);
    if (key === P.key) { P.fit(); return; }
    month().then(mo => {
      P.key = key; P.lays = [];
      const box = $(".k-five", el), past = $(".k-past", el);
      box.textContent = "";
      const L = mo ? five(mo, today) : [];
      if (!mo) { P.key = ""; $(".k-sub", el).textContent = "The last month's prices didn't load, so there's nothing to call yet. Reload the page in a few minutes."; past.hidden = true; return; }
      if (L.length < 5) { $(".k-sub", el).textContent = "Too few items are listed every day at this auction house to call. Try a busier one."; past.hidden = true; return; }
      P.t = tally(mo);
      L.forEach(x => P.card(x, mo, box));
      P.says();
      const days = [];
      for (let d = today - 1; d > today - 8; d--) { const j = judged(mo, d); if (j.length) days.push([d, j]); }
      past.hidden = !days.length;
      $("h3", past).textContent = "How you did";
      $(".k-pl", past).innerHTML = days.map(([d, j]) => `<div><p><b>${d === today - 1 ? "Yesterday" : md(d)}</b> <span class="k-soft">${j.filter(r => r.right).length} of ${j.length} right${d === today - 1 ? " so far" : ""}</span></p>` +
        table(j.map(r => ({ id: r.id, n: r.x.name, rq: r.x.q, q: `you said ${r.dir > 0 ? "up" : "down"}`, w: r.right === null ? "no change" : `<span class="${r.right ? "ok" : "no"}">${pct(r.now / r.then)}</span>` })), "Item", "", "since") + "</div>").join("");
    });
  }, { size() { (this.lays || []).forEach(f => f()); } });

  // ------------------------------------------------------------------ Your ledger: what the auction house earned and cost you, as one line (Zach, 12/29/2026)
  // From the Windows app, with "Add my auction house gold to it" on. The line the addon writes (MarginLedger.lua, siteLine):
  // a1;since;last day;items since;before;days;today;7 days;30 days;all. Every stretch ends on its last day, so the numbers,
  // the line and the items always speak of the same days.
  const dayOf = s => Math.floor(Date.UTC(+s.slice(0, 4), +s.slice(4, 6) - 1, +s.slice(6, 8)) / 864e5), hereToday = () => { const d = new Date(); return Math.floor(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) / 864e5); };
  function readLedger(line) {
    const p = String(line || "").split(";"), n36 = x => x ? parseInt(x, 36) || 0 : 0, two = x => { const q = x.split("."); return [n36(q[0]), n36(q[1])]; };
    if (p.length !== 10 || p[0] !== "a1" || !p[2]) return null;
    const list = s => s ? s.split(",").map(x => { const q = x.slice(1).split("."); return { sold: x[0] === "s", id: n36(q[0]), q: n36(q[1]), g: n36(q[2]) }; }) : [];
    const days = p[5].split(",").map(two), end = dayOf(p[2]);
    return { since: dayOf(p[1]), end, from: p[3] ? dayOf(p[3]) : end, before: two(p[4]), days, items: { d: list(p[6]), w: list(p[7]), m: list(p[8]), a: list(p[9]) } };
  }
  const gold = v => Math.abs(v) >= 1e6 ? M(Math.round(v / 1e4) * 1e4) : M(v), plus = v => (v > 0 ? "+" : "") + gold(v);
  const SPAN = { d: 1, w: 7, m: 30 };
  page("ledger", `<div class="k-wrap k-ld"><div class="k-ld0" hidden><h1>Your ledger</h1><p class="k-sub">Nothing here yet. It shows what the auction house earned and cost you, day by day, and comes from Margin's Windows app: turn on "Keep margintools.app up to date" there, then "Add my auction house gold to it".</p><a class="k-btn nv" href="/client">About the Windows app</a></div>
    <div class="k-ld1" hidden><div class="k-ldt"><div><h1>Your ledger</h1><p class="k-sub">What the auction house earned and cost you</p></div><div class="k-ldw"></div></div>
    <div class="k-ldn"><div><span>Earned</span><b></b></div><div><span></span><b></b></div><div><span>Spent</span><b></b></div></div>
    <div class="k-ldb" aria-hidden="true"><i class="e"></i><i class="s"></i><i class="t te"></i><i class="t ts"></i></div>
    <div class="k-ldc" role="slider" tabindex="0" aria-label="Day to look at" aria-valuemin="1"><div class="k-ldp"></div><div class="k-lds"><b></b><span></span></div><span class="k-ldh k-soft"></span></div>
    <div class="k-ldl"><section><h3>Best days</h3><ul></ul></section><section><h3>Sold best</h3><ul></ul></section><section><h3>Spent most on</h3><ul></ul></section></div><p class="k-ldf k-soft"></p></div></div>`,
  function (el) {
    const P = this, box = $(".k-ldb", el), c = $(".k-ldc", el);
    P.way = store.get("ledger", "a");
    // the bar: whoever is ahead is the arrow, pushing into the other. Two halves that stretch, and a point for each
    const [e, s, te, ts] = $$("i", box);
    P.bar = new Spring(x => {
      const W = box.clientWidth, t = 13, a = clamp(x, 0, 1) * W, lead = x >= 0.5, all = x <= 0 || x >= 1, at = lead ? a - t + 1 : a + t - 1;
      e.style.transform = `scaleX(${(all ? clamp(x, 0, 1) : at / W).toFixed(4)})`;
      s.style.transform = `scaleX(${(all ? 1 - clamp(x, 0, 1) : 1 - at / W).toFixed(4)})`;
      te.style.opacity = !all && lead ? 1 : 0; ts.style.opacity = !all && !lead ? 1 : 0;
      te.style.transform = `translate3d(${(a - t).toFixed(1)}px,0,0)`; ts.style.transform = `translate3d(${(a - 4).toFixed(1)}px,0,0)`;
    }, 0.5, 16);
    P.bar.end = 0.0006;
    P.dayName = d => d === hereToday() ? "Today" : md(d);
    P.sums = way => { const l = P.l, n = Math.min(SPAN[way] || Infinity, l.days.length), a = way === "a" ? l.before.slice() : [0, 0]; l.days.slice(-n).forEach(d => { a[0] += d[0]; a[1] += d[1]; }); return { n, up: a[0], down: a[1] }; };
    // the line: how far ahead you were at the end of each day of the stretch. A single day has no line: its week, with it lit
    P.line = now => {
      const l = P.l, way = P.way, n = Math.min(way === "d" ? 7 : SPAN[way] || Infinity, l.days.length), first = l.end - n + 1, W = c.clientWidth, H = P.h = $(".k-ldp", c).clientHeight;
      let v = way === "a" ? l.before[0] - l.before[1] : 0;
      const pts = [v].concat(l.days.slice(-n).map(d => (v += d[0] - d[1]))), hi = Math.max(0, ...pts), lo = Math.min(0, ...pts), X = k => 1 + (W - 9) * k / n, Y = p => 8 + (H - 16) * (hi > lo ? (hi - p) / (hi - lo) : 0.5);
      P.pts = pts; P.X = X; P.Y = Y; P.n = n; P.first = first;
      const xy = pts.map((p, k) => X(k).toFixed(1) + " " + Y(p).toFixed(1)), z = Y(0).toFixed(1), id = "ld" + (P.turn = (P.turn || 0) + 1), d = "M" + xy.join("L"), one = way === "d" && n > 1;
      const old = $$(".k-ldg", c), g = document.createElement("div"), mid = first + (n >> 1);
      g.className = "k-ldg";
      g.innerHTML = `<svg viewBox="0 0 ${W} ${H}" width="${W}" height="${H}" aria-hidden="true"><defs><linearGradient id="${id}a" x1="0" x2="0" y1="0" y2="${z}" gradientUnits="userSpaceOnUse"><stop offset="0" class="ga"/><stop offset="1" class="gz"/></linearGradient><linearGradient id="${id}b" x1="0" x2="0" y1="${z}" y2="${H}" gradientUnits="userSpaceOnUse"><stop offset="0" class="hz"/><stop offset="1" class="ha"/></linearGradient>
        <clipPath id="${id}u"><rect x="0" y="0" width="${W}" height="${z}"/></clipPath><clipPath id="${id}d"><rect x="0" y="${z}" width="${W}" height="${(H - z).toFixed(1)}"/></clipPath></defs>
        <g class="${one ? "dim" : ""}"><path d="${d}V${z}H${X(0).toFixed(1)}Z" fill="url(#${id}a)" clip-path="url(#${id}u)"/><path d="${d}V${z}H${X(0).toFixed(1)}Z" fill="url(#${id}b)" clip-path="url(#${id}d)"/><path class="l" d="${d}"/></g><path class="z" d="M0 ${z}H${W}"/>${one ? `<path class="l" d="M${xy[n - 1]}L${xy[n]}"/>` : ""}<g class="at"><path class="v" d="M0 -8V${H}"/></g><circle r="6"/></svg>
        <div class="k-ldx"><span>${P.dayName(first)}</span>${n > 3 && W > 300 ? `<span style="left:${X(n >> 1).toFixed(0)}px">${md(mid)}</span>` : ""}${n > 1 ? `<span>${P.dayName(l.end)}</span>` : ""}</div>`;
      c.firstElementChild.append(g);
      if (now || calmQ.matches) old.forEach(x => x.remove()); else { g.classList.add("in"); old.forEach(x => { x.classList.add("out"); setTimeout(() => x.remove(), 200); }); }
      c.setAttribute("aria-valuemax", n);
      $(".k-ldh", c).textContent = way === "d" ? (n > 1 ? `The last ${n} days, the last one lit` : "") : n > 1 ? (touch ? "Tap any day" : "Point at any day") : "";
      P.show(n);
    };
    P.show = k => {   // the day pointed at; the last one when nothing is
      const l = P.l, d = P.first + k - 1, day = l.days[l.days.length - P.n + k - 1], v = P.pts[k], x = P.X(k), g = $(".k-ldg:not(.out)", c), s2 = $(".k-lds", c), net = day[0] - day[1], own = P.way === "d";
      P.k = k;
      $(".at", g).setAttribute("transform", `translate(${x.toFixed(1)} 0)`);
      $("circle", g).setAttribute("transform", `translate(${x.toFixed(1)} ${P.Y(v).toFixed(1)})`);
      const name = P.dayName(d), says = own ? `${name}: ${plus(net)}` : `${v < 0 ? gold(-v) + " behind" : gold(v) + " ahead"} by ${name === "Today" ? "today" : name}`, more = (own ? "" : "That day: ") + (day[0] || day[1] ? `${gold(day[0])} earned, ${gold(day[1])} spent` : "nothing");
      $("b", s2).innerHTML = says; $("span", s2).innerHTML = more;
      const w = s2.offsetWidth / 2, W = c.clientWidth;
      s2.style.textAlign = x + w > W ? "right" : x < w ? "left" : "";
      s2.style.transform = `translate3d(${(clamp(x, w, Math.max(w, W - w)) - w).toFixed(1)}px,0,0)`;
      c.setAttribute("aria-valuenow", k); c.setAttribute("aria-valuetext", s2.innerText.replace(/\s+/g, " "));
    };
    const under = e => { const q = c.getBoundingClientRect(); return clamp(Math.round(((e.clientX - q.left) / scale() - 1) / (c.clientWidth - 9) * P.n), 1, P.n); };
    const at = e => { if (P.l && under(e) !== P.k) P.show(under(e)); c.classList.add("on"); }, off = () => { c.classList.remove("on"); if (P.l) P.show(P.n); };
    c.addEventListener("pointermove", at); c.addEventListener("pointerdown", at);
    c.addEventListener("pointerleave", off); c.addEventListener("pointercancel", off);
    c.addEventListener("focus", () => { if (c.matches(":focus-visible")) c.classList.add("on"); }); c.addEventListener("blur", off);
    c.addEventListener("keydown", e => {
      const by = { ArrowLeft: -1, ArrowDown: -1, ArrowRight: 1, ArrowUp: 1, PageDown: -7, PageUp: 7 }[e.key], to = e.key === "Home" ? 1 : e.key === "End" ? P.n : by ? clamp(P.k + by, 1, P.n) : 0;
      if (!to || !P.l) return;
      e.preventDefault(); c.classList.add("on"); P.show(to);
    });
    P.fill = now => {
      const l = P.l, way = P.way, t = P.sums(way), both = t.up >= 1e6 && t.down >= 1e6, net = both ? (Math.round(t.up / 1e4) - Math.round(t.down / 1e4)) * 1e4 : t.up - t.down, [a, b, d] = $$(".k-ldn > div", el);
      $("b", a).innerHTML = gold(t.up); $("b", d).innerHTML = gold(t.down);
      $("span", b).textContent = net < 0 ? "Behind" : "Ahead"; $("b", b).innerHTML = net > 0 ? "+" + gold(net) : gold(-net); $("b", b).className = net > 0 ? "pos" : "";
      const all = t.up + t.down, r = all ? t.up / all : 0.5;
      box.classList.toggle("no", !all);
      P.bar.go(t.up && t.down ? clamp(r, 0.03, 0.97) : r, now);
      P.line(now);
      const [days, sold, bought] = $$(".k-ldl section", el), best = way === "d" ? [] : l.days.slice(-t.n).map((x, k) => [l.end - t.n + 1 + k, x[0] - x[1]]).filter(x => x[1] > 0).sort((x, y) => y[1] - x[1] || y[0] - x[0]).slice(0, 3);
      days.hidden = !best.length;
      days.parentNode.classList.toggle("two", !best.length);
      $("ul", days).innerHTML = best.map(x => `<li><b>${P.dayName(x[0])}</b><span class="w pos">+${gold(x[1])}</span></li>`).join("");
      const list = (box2, on, none) => { const L = l.items[way].filter(x => x.sold === on); $("ul", box2).innerHTML = L.map(x => `<li>${ico(x.id)}<b>${tip(x.id, nameOf(x.id))}</b><span class="k-soft">x${x.q.toLocaleString("en-US")}</span><span class="w">${gold(x.g)}</span></li>`).join("") || `<li class="k-soft none">${none}</li>`; };
      list(sold, true, t.up ? "Not known by item" : "Nothing sold"); list(bought, false, t.down ? "Not known by item" : "Nothing bought");
      const sent = MarginSync.when(P.sent), start = way === "a" ? l.since : l.end - t.n + 1;
      $(".k-ldf", el).textContent = `${l.from > start && t.up + t.down ? `Items are counted from ${md(l.from)}. ` : ""}All characters on the account together, after the auction house's cut. Sent by the Windows app ${/:/.test(sent) ? "at" : "on"} ${sent}.`;
    };
  },
  function (s) {
    const P = this, el = P.el, app = window.MarginSync && MarginSync.app && MarginSync.app(), l = app && app.gold ? readLedger(app.gold) : null, key = sig(app && app.gold, app && app.sent, hereToday(), Object.keys(A.icons.icons).length, !!A.names);
    if (key === P.key) { P.fit(); return; }
    P.key = key;
    $(".k-ld0", el).hidden = !!l; $(".k-ld1", el).hidden = !l;
    const first = !P.l;
    P.l = l;
    if (!l) return;
    P.sent = app.sent;
    if (!l.items[P.way]) P.way = "a";
    const day = l.end === hereToday() ? "Today" : l.end === hereToday() - 1 ? "Yesterday" : "Last played", ways = [["d", day], ["w", "Week"], ["m", "Month"], ["a", phone() ? "All" : "Since you started"]];
    if (!P.seg) P.seg = new Seg($(".k-ldw", el), ways, P.way, v => { P.way = v; store.set("ledger", v); P.fill(); }, "Which days"); else P.seg.fill(ways, P.way);
    P.fill(first);
  }, { size() { if (this.l) this.fill(true); } });

  // ------------------------------------------------------------------ Full clears: how long you've got decides which one is worth it
  const span = d => { const a = String(d.levels).split("-").map(Number); return [a[0] || 1, a[1] || a[0] || 60]; };
  const atLevel = (dj, vd, lv) => (A.dungeonRows(dj, A.key(), prefs.group, 0, (vd || {}).dungeons) || []).filter(r => { const [a, b] = span(r.d); return a <= lv + 2 && b >= lv - 2 && r.total > 0; });
  const fits = rows => rows.map(r => ({ r, c: Math.floor(prefs.time / r.minutes) })).sort((a, b) => b.c * b.r.each - a.c * a.r.each || a.r.minutes - b.r.minutes);   // how often each fits, the best first
  const slices = () => phone() ? 8 : innerWidth < 1100 ? 5 : innerWidth < 1180 ? 6 : 7, pictured = (L, art) => L.filter(o => A.dungeonArt(art, o.r.d.name) && !/^Onyxia/.test(o.r.d.name));
  // Your level (Plan's, or the last sync's) is one of the choices. What you pick stays picked, on every visit, until your
  // own level changes (Zach, 12/22/2026: "This resets every time").
  const levelNow = () => { const l = A.planPrefs().level; return prefs.lv > 0 && prefs.lvOf === l ? prefs.lv : l; };
  K.ahead.dungeons = () => Promise.all([A.dungeons(), A.verified(), A.art()]).then(([dj, vd, art]) => !dj || !art ? [] : pictured(fits(atLevel(dj, vd, levelNow())), art).slice(0, slices()).map(o => painting(A.dungeonArt(art, o.r.d.name))));
  page("dungeons", `<div class="k-dun"><div class="k-wrap"><h1>How long have you got?</h1><div class="k-ctl"><div class="k-time"></div></div><div class="k-ctl"><span class="k-pair"><span class="k-lab">Level</span><div class="k-lvl"></div></span><span class="k-pair"><span class="k-lab">Split</span><div class="k-spl"></div></span></div><p class="k-ans" aria-live="polite"></p></div><div class="k-hall"></div><div class="k-wrap k-dd"></div><div class="k-wrap k-rest"></div></div>`,
  function (el) {
    const P = this;
    P.cache = new Map();
    P.lvls = () => { const l = P.own = A.planPrefs().level; P.level = levelNow(); return [...new Set([60, 50, 40, 30, 20, l, P.level])].sort((a, b) => b - a).map(x => [x, x]); };
    new Seg($(".k-time", el), [[30, "30 min"], [60, "1 hour"], [120, "2 hours"], [180, "3 hours"], [300, "5 hours"]], prefs.time, k => { prefs.time = +k; keepPrefs(); P.build(); }, "How long you have");
    P.lv = new Seg($(".k-lvl", el), P.lvls(), P.level, k => { P.level = prefs.lv = +k; prefs.lvOf = P.own; keepPrefs(); P.build(); }, "Level");
    new Seg($(".k-spl", el), [[0, "Usual group"], [1, "All yours"], [2, "2 ways"], [3, "3 ways"]], prefs.group, k => { prefs.group = +k; keepPrefs(); P.build(); }, "How many share the gold");
    P.build = pick => {
      const all = fits(P.rows(P.level)), most = slices(), seen = pictured(all, P.art);
      let show = seen.slice(0, most), rest_ = all.filter(o => !show.includes(o));
      if (pick) { const f = all.find(o => o.r.d.name === pick); if (f && !show.includes(f)) { show = show.slice(0, most - 1).concat(f); rest_ = all.filter(o => !show.includes(o)); } }
      P.L = show;
      const hall = $(".k-hall", el), was = $$(".k-hin", hall), n = document.createElement("div");
      n.className = "k-hin";
      n.innerHTML = show.map((o, k) => {
        const file = A.dungeonArt(P.art, o.r.d.name), pay = o.c ? M(o.c * o.r.each) : hs(o.r.minutes), short = o.r.d.name.replace("Blackrock Spire: ", "Spire: ").replace("Scarlet Monastery: ", "Scarlet ").replace("Blackfathom ", "Black\u00adfathom ").replace("Scholomance", "Scholo\u00admance").replace("Gnomeregan", "Gnome\u00adregan").replace("Dire Maul: ", "Dire Maul ");
        return `<button type="button" class="k-hl${o.c ? "" : " no"}" data-k="${k}" data-sheet style="z-index:${k + 1}" aria-label="${esc(o.r.d.name)}"><span class="k-hc"><span class="k-hp" data-f="${focus(o.r.d.name)}" style="${file ? `background-image:url('${painting(file)}')` : ""}"></span><span class="k-dim"></span><span class="k-hs k-sm"><span>${esc(phone() ? o.r.d.name : short)}</span><b>${o.c ? (phone() ? pay : Math.round(o.c * o.r.each / 1e4) ? Math.round(o.c * o.r.each / 1e4).toLocaleString("en-US") + '<i class="cn g">g</i>' : pay) : hs(o.r.minutes)}</b></span><span class="k-hs k-lg"><span>${esc(o.r.d.name)}</span><b>${pay}</b></span></span></button>`;
      }).join("");
      hall.append(n);
      P.S = $$(".k-hl", n).map(e => ({ e, p: $(".k-hp", e), dim: $(".k-dim", e), sm: $(".k-sm", e), lg: $(".k-lg", e) }));
      P.open = null;
      P.lay();
      let on = Math.max(0, show.findIndex(o => o.r.d.name === (pick || P.on)));
      if (!pick) on = 0;
      P.go(on, true);
      if (was.length) {   // (every older one: with quick picks there can be more than one still leaving)
        was.forEach(x => { x.style.pointerEvents = "none"; x.inert = true; });
        n.classList.add("new"); n.offsetWidth; n.classList.remove("new");
        setTimeout(() => was.forEach(x => x.parentNode && x.parentNode.removeChild(x)), 300);
      }
      const rs = $(".k-rest", el);
      rs.innerHTML = rest_.length ? `<h3>Every other dungeon at this level</h3><div class="k-rl">${rest_.map(o => `<button type="button" class="k-rr" data-n="${esc(o.r.d.name)}"><b>${esc(o.r.d.name)}</b><span class="k-soft">${o.r.real ? "" : "about "}${hs(o.r.minutes)}</span><span>${M(o.r.each)} <span class="k-soft">each</span></span></button>`).join("")}</div>` : "";
    };
    // Slices lie on top of each other, later ones over earlier ones, each cut to an arrow at its left. Only their places
    // move: where one starts is one spring, and the picture and the words inside are held where they belong.
    P.lay = () => {
      const hall = $(".k-hall", el), v = phone();
      P.v = v; P.W = v ? 0 : hall.clientWidth; P.H = v ? 0 : hall.clientHeight; P.N = P.S.length;
      if (v) { P.cw = 60; P.ow = 178; hall.style.height = (P.N - 1) * 60 + 178 + "px"; }
      else { hall.style.height = ""; P.cw = clamp(P.W * 0.098, 100, 210); P.ow = P.W - (P.N - 1) * P.cw; }
      const pw = v ? 0 : Math.max(P.H * 2.6947, P.ow + 70), ph = pw / 2.6947;
      P.S.forEach((s, k) => {
        s.f = +s.p.dataset.f / 100; s.pw = pw;
        if (v) { s.e.style.width = ""; s.e.style.height = P.ow + 4 + "px"; s.p.style.cssText += ";width:100%;height:178px;top:0"; s.p.style.backgroundPosition = s.f * 100 + "% 40%"; }
        else { s.e.style.height = ""; s.e.style.width = P.ow + 60 + "px"; s.p.style.width = pw + "px"; s.p.style.height = ph + "px"; s.p.style.top = (P.H - ph) * 0.45 + "px"; }
        s.x = s.x || new Spring(() => { P.dirty = true; if (!P.tick) P.tick = Promise.resolve().then(P.place); }, 0, 15);
        s.o = s.o || new Spring(() => { P.dirty = true; if (!P.tick) P.tick = Promise.resolve().then(P.place); }, 0, 15);
        s.o.end = 0.002;
        s.h = s.h || new Spring(() => { P.dirty = true; if (!P.tick) P.tick = Promise.resolve().then(P.place); }, 0, 20);
        s.h.end = 0.002;
      });
    };
    P.place = () => {
      P.tick = null;
      const S = P.S, L = v => Math.round(v * 100) / 100;
      S.forEach((s, k) => {
        const at = s.x.x, end = k < S.length - 1 ? S[k + 1].x.x : P.v ? at + P.ow : P.W, w = end - at, o = s.o.x;
        if (P.v) { s.e.style.transform = `translate3d(0,${L(at)}px,0)`; s.p.style.transform = `translate3d(0,${L(-(P.ow - Math.min(w, P.ow)) * 0.4)}px,0)`; }
        else {
          const mid = w / 2 + (k ? 22 : 0), x = clamp(mid - s.f * s.pw, w + 44 - s.pw, 0);
          s.e.style.transform = `translate3d(${L(at)}px,0,0)`;
          s.p.style.transform = `translate3d(${L(x)}px,0,0)`;
        }
        s.dim.style.opacity = L((s.e.classList.contains("no") ? 0.74 : 0.5) * (1 - o) * (1 - 0.45 * s.h.x));
        s.sm.style.opacity = L(clamp(1 - o * 2.6, 0, 1)); s.lg.style.opacity = L(clamp(o * 2.2 - 1.2, 0, 1));
      });
    };
    P.go = (k, now) => {
      if (P.open === k) return;
      P.open = k; P.on = P.L[k] && P.L[k].r.d.name;
      P.S.forEach((s, i) => { s.x.go(i * P.cw + (i > k ? P.ow - P.cw : 0), now); s.o.go(i === k ? 1 : 0, now); s.e.setAttribute("aria-pressed", String(i === k)); });
      if (now) P.place();
      P.detail(P.L[k], k);
    };
    P.detail = (o, k) => {
      const d = o.r.d, left = prefs.time - o.c * o.r.minutes, about = o.r.real ? "" : "about ";
      $(".k-ans", el).innerHTML = o.c ? `<b>${esc(d.name)}, ${TIMES[o.c] || o.c + " times"}.</b> About ${G(o.c * o.r.each)}${prefs.group === 1 ? `, if you clear it alone as fast as a group (${hm(o.r.minutes)})` : " each, " + (left < 3 ? "and that fills it" : "with " + hm(left) + " to spare")}.${k || prefs.group === 1 ? "" : ` Nothing pays more in ${prefs.time === 60 ? "an hour" : prefs.time === 30 ? "half an hour" : hm(prefs.time)}.`}`
        : P.L.some(x => x.c) ? `<b>${esc(d.name)}</b> won't fit: a clear takes ${about}${hm(o.r.minutes)}.` : `Nothing fits in ${prefs.time === 30 ? "half an hour" : hm(prefs.time)} at this level. <b>${esc(d.name)}</b> takes ${about}${hm(o.r.minutes)}.`;
      const box = $(".k-dd", el), key = d.name;
      if (box.dataset.k === key + prefs.group) return;
      box.dataset.k = key + prefs.group;
      const old_ = $(".k-d1.on", box), n = document.createElement("div");
      n.className = "k-d1";
      n.innerHTML = P.says(o);
      box.append(n);
      n.offsetWidth;
      n.classList.add("on");
      $$(".k-d1", box).forEach(x => { if (x !== n) { x.classList.remove("on"); setTimeout(() => x.remove(), 240); } });
      if (!old_) n.classList.add("on");
    };
    P.says = o => {
      const r = o.r, d = r.d, sum = r.ah + r.vendor + r.gold || 1, w = v => (100 * v / sum).toFixed(1), mine = myBest(P.boards, d.name), rec = record(P.boards, d.name);
      return `<div><h2>${M(r.total)} a clear</h2><p>${r.players === 1 ? "All of it yours." : nb(M(r.each) + " each") + `, split ${r.players} ways.`} ${timed(r)}</p><div class="k-pb"><i class="z" style="width:${w(r.ah)}%"></i><i class="x" style="width:${w(r.vendor)}%"></i><i class="y" style="width:${w(r.gold)}%"></i></div>
        <div class="k-pk"><div><i class="z"></i>Drops you sell<b>${M(r.ah)}</b></div><div><i class="x"></i>Drops for the vendor<b>${M(r.vendor)}</b></div><div><i class="y"></i>Gold from mobs<b>${M(r.gold)}</b></div></div><p class="k-rec">${rec}${mine ? ` Your best is ${A.clock(mine)}.` : ""} <button type="button" class="k-lk" data-to="dungeons/boards">Leaderboards</button></p></div>
        <div>${table(dropRows(P.dj, r.top, 6), "Best drops", "a clear", "adds")}</div>`;
    };
    const hall = $(".k-hall", el), hov = e => { const b = e.target.closest(".k-hl"); return b && !b.closest(".new") ? +b.dataset.k : null; };
    hall.addEventListener("pointerover", e => { const k = hov(e); if (k === null || touch) return; P.S.forEach((s, i) => s.h.go(i === k ? 1 : 0)); rest(() => { P.go(k); }); });
    hall.addEventListener("pointerleave", () => P.S.forEach(s => s.h.go(0)));
    hall.addEventListener("focusin", e => { const k = hov(e); if (k !== null && e.target.matches(":focus-visible")) P.go(k); });
    hall.addEventListener("click", e => { const k = hov(e); if (k === null) return; P.go(k); if (phone()) sheet.show(`<h2>${esc(P.L[k].r.d.name)}</h2><div class="k-dd k-in-sheet">${P.says(P.L[k])}</div>`); });
    hall.addEventListener("keydown", e => { const k = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key]; if (k && P.S[P.open + k]) { e.preventDefault(); P.S[P.open + k].e.focus(); P.go(P.open + k); } });
    $(".k-rest", el).addEventListener("click", e => { const b = e.target.closest(".k-rr"); if (b) { P.build(b.dataset.n); scrollTo({ top: 0, behavior: calmQ.matches ? "auto" : "smooth" }); if (phone()) { const k = P.open; sheet.show(`<h2>${esc(P.L[k].r.d.name)}</h2><div class="k-dd k-in-sheet">${P.says(P.L[k])}</div>`); } } });
  },
  function (s) {
    const P = this, t = P.turn = (P.turn || 0) + 1;
    const more = extras([A.verified(), A.art(), A.boards()], () => {   // (what you had open stays open)
      if (!P.el.offsetParent) return;
      if (P.open > 0 && P.L[P.open]) wants.dungeons = P.L[P.open].r.d.name;
      A.render();
    });
    Promise.all([A.dungeons(), more]).then(([dj, [vd, art, boards]]) => {
      if (t !== P.turn) return;
      const want = wants.dungeons, own = A.planPrefs().level, key = sig(A.key(), A.region, Object.keys(A.icons.icons).length, own, !!vd, !!art, !!boards);
      delete wants.dungeons;
      if (key === P.key && !want) { P.fit(); return; }
      if (!dj || !A.dungeonRows(dj, A.key(), 0, 0, {})) { $(".k-ans", P.el).textContent = "The dungeon values fill in after the next hourly update."; return; }
      P.key = key; P.dj = dj; P.art = art; P.boards = boards;
      if (own !== P.own) { const o = P.lvls(); P.lv.fill(o, P.level); }   // (a level-up came in with a sync)
      P.rows = lv => atLevel(dj, vd, lv);
      if (want) {
        const d = dj.dungeons.find(x => x.name === want);
        if (d && !P.rows(P.level).some(r => r.d.name === want)) { const [, b] = span(d); P.level = [20, 30, 40, 50, 60].find(l => l >= b - 2) || 60; P.lv.set(P.level, true); }   // (just to show it: your own pick is kept)
      }
      $(".k-dd", P.el).dataset.k = "";
      P.build(want);
    });
  }, { size() { if (!this.S) return; if (phone() !== this.v) { this.build(this.on); return; } this.lay(); const k = this.open; this.open = null; this.go(k, true); } });
  function myBest(boards, name) {   // your own fastest full clear on the boards, known by its start (your runs' starts stay on this device)
    const mine = new Set([].concat(A.load("margin-myruns") || [])), all = ((boards && boards.dungeons && boards.dungeons[name]) || {}).all || {};
    const t = (all.fast || []).filter(r => mine.has(r[5])).map(r => r[4]).concat((all.party || []).filter(r => mine.has(r[5])).map(r => r[4]));
    return t.length ? Math.min(...t) : 0;
  }

  // ------------------------------------------------------------------ Routes: your skill opens the map up
  K.ahead.routes = () => Promise.all([A.routes(), A.art()]).then(([rd, art]) => {
    if (!rd || !art) return [];
    const s = A.settings(), sk = prefs.sk[prefs.gp] || A.skillFor(prefs.gp) || 300, first = x => x ? [A.zoneArt(art, x.route.zone)] : [];
    if (prefs.gp === "Skinning") return A.skins().then(sd => first(sd && K.skins(sd, s).find(x => x.route.skill <= sk)));
    return first(A.routeRows(rd, A.data, Object.assign({}, s, { gBasis: "p25", gCut: cutOf(s) }), prefs.gp, sk)[0]);
  });
  page("routes", `<div class="k-two k-far"><section class="k-lf">${ARROW}<h1>Where to farm</h1><div class="k-ctl"><div class="k-prf"></div><label class="k-sk"><span>Your skill <b></b></span><input type="range" min="1" max="300" step="1" aria-label="Your skill"></label></div><ul class="k-ul"></ul><p class="k-next k-soft"></p></section><section class="k-st"></section></div><div class="k-wrap k-mapus"></div>`,
  function (el) {
    const P = this, lf = $(".k-lf", el);
    const skins = () => prefs.gp === "Skinning";
    P.list = new Rows($("ul", el), x => row(loopIcon(x.route), esc(x.route.zone), x.route.stands ? `${esc(x.route.what)}${x.route.where ? ` (${x.route.where})` : ""}${phone() ? "" : ", " + K.levels(x.route)}` : `Skill ${x.route.skill}, ${Math.round(x.route.loop_minutes)}${phone() ? "m" : innerWidth < 1180 ? " min loop" : " minute loop"}${x.route.community ? ", by players" : ""}`, M(x.perHour), "pos"), (li, x) => { const v = $(".k-v", li), h = M(x.perHour); if (v.innerHTML !== h) v.innerHTML = h; });
    P.arrow = new Arrow(lf);
    P.stage = new Stage($(".k-st", el));
    P.seg = new Seg($(".k-prf", el), [["Herbalism", "Herbs"], ["Mining", "Ore"], ["Skinning", "Skins"]], prefs.gp, k => { prefs.gp = k; keepPrefs(); P.on = null; P.relist(); }, "What to gather");
    const g = $("input", el);
    // while the skill moves the list follows in calm steps, each one finished before the next begins
    const label = () => { g.style.setProperty("--v", (P.skill() - 1) / 2.99 + "%"); g.setAttribute("aria-valuetext", "skill " + P.skill()); $(".k-sk b", el).textContent = P.skill(); };
    let turned = 0, turn = 0;
    const follow = () => { clearTimeout(turn); const left = turned + 360 - performance.now(); if (left > 0) { turn = setTimeout(follow, left); return; } turned = performance.now(); P.relist(); };
    g.addEventListener("input", () => { prefs.sk[prefs.gp] = +g.value; label(); follow(); });
    g.addEventListener("change", keepPrefs);
    P.skill = () => prefs.sk[prefs.gp] || A.skillFor(prefs.gp) || 300;
    P.relist = now => {
      if (skins() && !P.sd) {
        const none = t => { P.items = []; P.list.set([], now); P.arrow.hide(); P.stage.clear(); $(".k-next", el).textContent = t; };
        const slow = setTimeout(() => { if (skins() && !P.sd) none("Getting the places to skin."); }, 350);
        Promise.all([A.skins(), A.salesFor(A.settings().house)]).then(([sd]) => {
          clearTimeout(slow);
          P.sd = sd;
          if (!skins()) return;
          if (sd) { P.relist(now); return; }
          none("The places to skin didn't load. Reload the page to try again.");
        });
        return;
      }
      const s = A.settings(), sk = P.skill();
      let all;
      if (skins()) all = K.skins(P.sd, s);
      else { all = A.routeRows(P.rd, A.data, Object.assign({}, s, { gBasis: "p25", gCut: cutOf(s) }), prefs.gp, 0).filter(x => x.perHour > 0); all.forEach(x => { x.perHour *= 1e4; x.perNode *= 1e4; }); }
      all.forEach(x => { x.k = x.route.id; });
      const L = all.filter(x => x.route.skill <= sk).slice(0, 8), top = L[0] ? L[0].perHour : 0, next = all.filter(x => x.route.skill > sk && x.perHour > top).sort((a, b) => a.route.skill - b.route.skill || b.perHour - a.perHour)[0];
      if (P.want) { const w = all.find(x => x.k === P.want); if (w && !L.includes(w)) { L.pop(); L.push(w); } P.on = P.want; if (w && w.route.skill > sk) prefs.sk[prefs.gp] = w.route.skill; P.want = null; }
      g.value = P.skill(); label();
      P.items = L;
      P.list.set(L, now);
      $(".k-next", el).innerHTML = next ? `Next up: <b>${esc(next.route.zone)}</b>${next.route.stands ? ", " + esc(next.route.what.toLowerCase()) + "," : ""} at skill ${next.route.skill}, ${nb(M(next.perHour))} an hour.` : all.some(x => x.route.skill > sk) ? "No place above your skill pays better." : `Skill ${sk} opens every route.`;
      if (L.length) P.point(L.some(x => x.k === P.on) ? P.on : L[0].k, true); else P.arrow.hide();
    };
    const says = (x, brief) => {   // brief: on a phone's map, where the sheet has the rest
      const r = x.route, lives = esc(r.what) + (r.where ? ` (${r.where})` : "");
      if (r.stands && brief) return `<div class="k-cap"><p class="k-one">One loop <b></b></p><h2>${esc(r.zone)}</h2><p>${lives}, ${nb(K.levels(r))}. About ${r.nodes_per_hour} an hour, ${nb(M(x.perNode) + " each.")}</p></div>`;
      if (r.stands) return `<div class="k-cap"><p class="k-one">One loop <b></b></p><h2>${esc(r.zone)}</h2><p>${lives}, ${nb(K.levels(r))}. ${nb(`Skill ${r.skill}.`)} ${nb(r.waypoints.length + " stops")} in ${Math.round(r.loop_minutes)} minutes. About ${r.nodes_per_hour} an hour on foot, fights included, ${nb(M(x.perNode) + " each.")}</p>${K.gives(x)}${foot(btn("Copy the route", `data-copy="/margin route ${r.id}"`), '<span class="k-soft">Needs the newest addon.</span>', `<button type="button" class="k-lk" data-copy="${esc(A.tomtom(r))}">For TomTom</button>`)}</div>`;
      return `<div class="k-cap"><p class="k-one">One loop <b></b></p><h2>${esc(r.zone)}</h2><p>${r.waypoints.length} places to check in ${Math.round(r.loop_minutes)} minutes. About ${r.nodes_per_hour} nodes an hour, ${nb(M(x.perNode))} a node.${r.skill_all > r.skill ? ` Some nodes need skill ${r.skill_all}.` : ""}${r.community ? ` Built from ${r.spots} spots players recorded.` : ""}</p>${table(nodesOf(P.rd, r, A.settings()), "On the way", "", "each")}${foot(btn("Copy the route", `data-copy="/margin route ${r.id}"`), `<span class="k-soft">Paste it in game chat. ${r.community ? "It needs the newest addon." : ""}</span>`, `<button type="button" class="k-lk" data-copy="${esc(A.tomtom(r))}">For TomTom</button>`)}</div>`;
    };
    P.point = (k, now, open) => {
      const x = P.items.find(y => y.k === k);
      if (!x) return;
      P.on = k; P.list.on(k); P.arrow.to(P.list.place(k));
      const each = x.perNode * x.route.nodes_per_hour * x.route.loop_minutes / 60, loop = x.route.stands ? K.whole(each) : each;
      rest(() => P.stage.show(k + Math.round(x.perHour), () => mapArt(x, P.art, P.stage.el, phone() ? 14 : 34, phone() ? 84 : x.route.stands ? 468 : 420) + says(x, phone()), l => { const b = $(".k-one b", l); walk(l, x, e => { b.innerHTML = M(Math.round(loop * e / 100) * 100); }); lightNodes(l); }), now);
      if (open && phone()) sheet.show(says(x).replace('class="k-cap"', ""), b => { $(".k-one b", b).innerHTML = M(loop); });
    };
    hover(lf, P.stage.el, ".k-row", b => P.point(b.parentNode.dataset.k));
    lf.addEventListener("focusin", e => { const b = e.target.closest(".k-row"); if (b) P.point(b.parentNode.dataset.k); });
    lf.addEventListener("click", e => { const b = e.target.closest(".k-row"); if (b) P.point(b.parentNode.dataset.k, true, true); });
  },
  function (s) {
    const P = this, t = P.turn = (P.turn || 0) + 1;
    Promise.all([A.routes(), A.art(), prefs.gp === "Skinning" ? A.salesFor(s.house) : null]).then(([rd, art]) => {   // (another house: skins count by what sells there)
      if (t !== P.turn) return;
      const want = wants.routes, key = sig(base(s));   // (base has whether the house's sales are in: skins count by them)
      delete wants.routes;
      if (key === P.key && !want) { P.fit(); return; }
      if (!rd || !(rd.routes || []).length) { $(".k-next", P.el).textContent = "The routes fill in after the next hourly update."; return; }
      if (key !== P.key) { P.stage.clear(); const m = $(".k-mapus", P.el), c = A.mapping(rd.mapping); m.textContent = ""; if (c) m.append(c); }
      const fresh = !P.key;
      P.key = key; P.rd = rd; P.art = art;
      const go = r => { if (r) { prefs.gp = r.profession; P.seg.set(prefs.gp, true); P.want = want; } P.relist(fresh); }, r = want && rd.routes.find(x => x.id === want);
      if (want && !r) A.skins().then(sd => { if (t === P.turn) go(sd && sd.grounds.find(x => x.id === want)); });
      else go(r);
    });
  }, { size() { if (!this.items) return; this.stage.clear(); this.relist(true); } });

  // ------------------------------------------------------------------ Raid: pack the bag, and it stays packed until you empty it
  const CLASS_IC = c => "https://render.worldofwarcraft.com/us/icons/56/classicon_" + c.toLowerCase() + ".jpg";
  const lasts = m => m < 1 ? Math.round(m * 60) + " seconds" : m < 60 ? m + " minutes" : m === 60 ? "1 hour" : m / 60 + " hours";
  let raidP = null, bagFull = false;
  const raidIn = () => raidP || (raidP = A.freshJson("raid.json").then(r => r.ok ? r.json() : null).catch(() => null).then(j => { if (!j) raidP = null; return j; }));   // (one that didn't come is asked for again)
  K.needed.raid = () => [raidIn(), month()];
  page("raid", `<div class="k-raid"><div class="k-wrap"><h1>Pack for raid night</h1><div class="k-cls" data-cls="ic"></div><div class="k-ctl"><div class="k-spec"></div><label class="k-sk k-hrs"><span>Raid length <b></b></span><input type="range" min="0.5" max="12" step="0.5" aria-label="Raid length in hours"></label></div></div><div class="k-two"><section class="k-lf">${ARROW}<ul class="k-ul"></ul><div class="k-radd"><input type="search" class="k-in" placeholder="Add a consumable" aria-label="Add a consumable" autocomplete="off"><div class="k-sug" hidden></div></div><p class="k-rnote k-soft"></p><button type="button" class="k-lk k-miss">Is something missing for your class?</button><form class="k-mf" hidden novalidate></form></section>
    <section class="k-st flat"><div class="k-side"><div class="k-bag"></div><div class="k-act"></div><p class="k-night k-soft"></p></div></section></div></div>`,
  function (el) {
    const P = this, lf = $(".k-lf", el), R = A.raidPrefs;
    P.pk = () => { R.pk = R.pk || {}; return R.pk[P.sk] || (R.pk[P.sk] = []); };
    P.rq = id => ((P.rj.items || {})[id] || [])[1];
    P.list = new Rows($("ul", el), l => `<div class="k-rrow"><button type="button" class="k-row"><span class="k-t">${pic(l.id)}</span><span class="k-nm"><b>${named(l.id, l.name || nameOf(l.id), P.rq(l.id))}</b><span class="k-soft"></span></span><span class="k-v w0"></span></button><button type="button" class="k-ed" aria-label="Change ${esc(l.name || nameOf(l.id))}">Change</button></div>`, (li, l) => {
      const b = $(".k-row", li), inn = P.pk().includes(l.id), sub = (l.orig !== l.id ? `Instead of ${named(l.orig, (P.rj.items[l.orig] || [])[0] || nameOf(l.orig), P.rq(l.orig))}. ` : "") + (l.cheap ? `${l.cheap}% under its usual price. ` : "") + esc(String(l.effect || "").replace(/\.$/, ""));
      const v = l.bound ? "<small>can't be traded</small>" : l.total === null ? "<small>none listed</small>" : M(l.total * 1e4) + `<small>${l.count === 1 ? "one" : l.count + " of them"}</small>`;
      if (li.dataset.id !== l.id) {   // (another rank in the same place: its own icon and name)
        const n = l.name || nameOf(l.id);
        if (li.dataset.id) { $(".k-t", li).innerHTML = pic(l.id); $(".k-nm b", li).innerHTML = named(l.id, n, P.rq(l.id)); $(".k-ed", li).setAttribute("aria-label", "Change " + n); }
        li.dataset.id = l.id; li.sub = null;
      }
      li.classList.toggle("packed", inn);
      b.setAttribute("aria-pressed", String(inn));
      const u = $(".k-nm .k-soft", li), w = $(".w0", li);
      if (li.sub !== sub) { li.sub = sub; u.innerHTML = sub; }
      if (w.innerHTML !== v) w.innerHTML = v;
    });
    P.arrow = new Arrow(lf);
    P.lines = () => {
      const s = A.settings(), key = A.key(), crafted = [];
      const back = id => { if (id in P.else_) return P.else_[id]; const f = A.priceFor(A.data, s.house, id, s.buyBasis, false); let p = f ? f.price : null; if (p === null) { const c = A.raidCraft(A.data, s, id); if (c) { p = c.each; P.made[id] = `${tip(id, c.name, P.rq(id))} (${esc(c.prof)})`; } } return (P.else_[id] = p); };
      const res = A.raidLines(P.rj, P.spec, key, P.hours, A.raidCustom(P.sk), back);
      res.rows = res.rows.filter(l => l.on);
      res.rows.forEach(l => { l.k = l.orig; const x = P.mo && P.mo.by.get(l.id), u = x && usual(x.line); l.cheap = u && l.unit && l.unit * 1e4 < u * 0.88 ? Math.round((1 - l.unit * 1e4 / u) * 100) : 0; if (P.made[l.id]) crafted.push(P.made[l.id]); });
      res.crafted = crafted;
      return res;
    };
    P.bag = L => {
      const n = Math.max(12, Math.ceil(L.length / 4) * 4), ids = L.map(l => l.id).join();
      if (P.bagIds !== ids) {
        P.bagIds = ids;
        $(".k-bag", el).innerHTML = `<h2>${esc(P.spec.spec === P.spec["class"] ? P.spec["class"] : P.spec.spec + " " + P.spec["class"])}<span></span></h2><div class="k-sl">${Array.from({ length: n }, (_, k) => L[k] ? `<button type="button" class="k-s" data-k="${L[k].k}" aria-label="${esc(L[k].name || nameOf(L[k].id))}">${pic(L[k].id)}<em></em></button>` : '<span class="k-s"></span>').join("")}</div><div class="k-eff"></div><div class="k-pur"><span></span><b></b></div><div class="k-shine"></div>`;
      }
      let sum = 0, inn = 0;
      L.forEach(l => { const e = $(`.k-s[data-k="${l.k}"]`, el), i = P.pk().includes(l.id); e.classList.toggle("in", i); $("em", e).textContent = l.count > 1 ? l.count : ""; if (i) inn++; else sum += l.total || 0; });
      const full = L.length > 0 && inn === L.length, bag = $(".k-bag", el), b = $(".k-pur b", bag);
      $("h2 span", bag).textContent = `${inn} of ${L.length} packed`;
      bag.classList.toggle("done", full);
      if (full && !P.full && P.ready) { bag.classList.remove("shine"); bag.offsetWidth; bag.classList.add("shine"); }
      P.full = full;
      $(".k-pur span", bag).textContent = full ? "All packed" : "Still to buy";
      P.cost.go(sum * 1e4, !P.ready || full);
      if (full) b.textContent = "Ready for raid night";
      const buy = L.filter(l => !P.pk().includes(l.id) && !l.bound && l.count > 0);
      $(".k-act", el).innerHTML = (buy.length ? btn(`Add ${buy.length} to shopping list`, "", "add") + `<button type="button" class="k-lk" data-copy="${esc(code("buy=" + buy.map(l => l.id + "x" + l.count).join(",")))}">Copy for the addon</button>` : "") + (inn ? '<button type="button" class="k-lk empty">Empty the bag</button>' : "");
    };
    P.cost = new Spring(v => { if (!P.full) { const b = $(".k-pur b", el); if (b) b.innerHTML = M(Math.round(v / 100) * 100); } }, 0, 14);
    P.cost.end = 40;
    P.again = now => {
      const res = P.res = P.lines(), L = res.rows, cust = A.raidCustom(P.sk), out = Object.keys(cust.off || {}).length + Object.keys(cust.gone || {}).length, changed = out || Object.keys(cust.n || {}).length || Object.keys(cust.sw).length || (cust.add || []).length;
      P.list.set(L, now);
      P.bag(L);
      $(".k-night", el).innerHTML = `The whole night is about ${nb(M(res.total * 1e4))}${res.noFlasks < res.total ? `, or ${nb(M(res.noFlasks * 1e4))} without flasks` : ""}.${res.crafted.length ? ` None listed, so counted at what the materials cost: ${[...new Set(res.crafted)].join(", ")}.` : ""}${res.missing ? ` ${plural(res.missing, "item has", "items have")} none listed right now.` : ""}`;
      $(".k-rnote", el).innerHTML = (out ? `${plural(out, "item")} left out. ` : "") + (changed ? '<button type="button" class="k-lk reset">Back to the usual list</button>' : "Change how many, use a lower rank or leave something out: it's kept for each spec.");
      if (L.length) P.point(L.some(l => l.k === P.on) ? P.on : L[0].k); else P.arrow.hide();
      P.ready = true;
    };
    P.point = k => {
      if (P.edit && P.edit !== k) return;
      const l = P.res.rows.find(x => x.k === k);
      if (!l) return;
      P.on = k; P.list.on(k); P.arrow.to(P.list.place(k));
      $$(".k-s", el).forEach(e => e.classList.toggle("hv", e.dataset.k === k));
      if (!P.edit) $(".k-eff", el).innerHTML = `<b>${tip(l.id, l.name || nameOf(l.id), P.rq(l.id))}.</b> ${esc(String(l.effect || "").replace(/\.$/, ""))}${l.mins ? `, ${l.kind === "potion" ? "for" : "lasts"} ${lasts(l.mins)}` : ""}.`;
    };
    P.change = l => {   // how many, which rank, or not at all
      const c = A.raidCustom(P.sk), html = `<div class="k-chg"><p><b>${tip(l.id, l.name || nameOf(l.id), P.rq(l.id))}</b></p><div class="k-line"><span class="k-step"><button type="button" aria-label="One fewer">-</button><b>${l.count}</b><button type="button" aria-label="One more">+</button></span><button type="button" class="k-lk out">Leave it out</button></div>${l.others.map(id => { const it = P.rj.items[id], f = ((P.rj.houses || {})[A.key()] || {})[id], p = f && f[0] > 0 ? f[0] : null; return `<button type="button" class="k-alt" data-id="${id}">${pic(id)}<span><b>${named(id, it[0], it[1])}</b><span class="k-soft">${esc(String(it[2] || "").replace(/\.$/, ""))}</span></span><span>${it[5] === 1 ? "can't be traded" : p ? M(p) : "none listed"}</span></button>`; }).join("")}<div class="k-line">${btn("Done", "", "nv ok")}</div></div>`;
      const wire = (b, close) => {
        const n = $(".k-step b", b), step = d => { const v = clamp((+n.textContent || 1) + d, 1, 200); n.textContent = v; c.n[l.id] = v; A.saveRaid(); P.again(); }, [x, y] = $$(".k-step button", b);
        x.addEventListener("click", () => step(-1)); y.addEventListener("click", () => step(1));
        $(".ok", b).addEventListener("click", close);
        $(".out", b).addEventListener("click", () => { if (l.added) c.add = c.add.filter(z => String(z) !== l.id); else { c.gone[l.orig] = 1; delete c.sw[l.orig]; } delete c.off[l.id]; delete c.n[l.id]; A.saveRaid(); close(); });
        $$(".k-alt", b).forEach(a => a.addEventListener("click", () => { const id = a.dataset.id; if (id === l.orig) delete c.sw[l.orig]; else c.sw[l.orig] = id; delete c.n[l.id]; delete c.n[id]; A.saveRaid(); close(); }));
      };
      if (phone()) { sheet.show(html, b => wire(b, () => { sheet.close(); P.again(); })); return; }
      P.edit = null; P.point(l.k); P.edit = l.k;
      const f = $(".k-eff", el);
      f.innerHTML = html;
      wire(f, () => { P.edit = null; P.again(); });
      $(".k-step button", f).focus({ preventScroll: true });
    };
    // into the bag in an arc, or back out
    P.pack = k => {
      const l = P.res.rows.find(x => x.k === k), a = P.pk(), i = a.indexOf(l.id), src = $(".k-t img", P.list.li(k)), slot = $(`.k-s[data-k="${k}"]`, el);
      if (i < 0) a.push(l.id); else a.splice(i, 1);
      A.saveRaid();
      const land = () => { P.list.fill(P.list.li(k), l); P.bag(P.res.rows); };
      if (i >= 0 || calmQ.matches || !src || !slot) { land(); return; }
      const s = spot(src), z = spot(slot);
      if (z.top > innerHeight / scale() || z.bottom < 0) { land(); return; }
      const f = src.cloneNode();
      f.className = "k-fly";
      f.style.cssText = `left:${z.left}px;top:${z.top}px;width:${z.width}px;height:${z.height}px`;
      document.body.append(f);
      const dx = s.left - z.left, dy = s.top - z.top, k0 = s.width / z.width, F = [];
      for (let j = 0; j <= 12; j++) { const t = j / 12, e = t < 0.5 ? 2 * t * t : 1 - (2 - 2 * t) ** 2 / 2; F.push({ transform: `translate3d(${(dx * (1 - e)).toFixed(1)}px,${(dy * (1 - e) - 46 * Math.sin(Math.PI * e)).toFixed(1)}px,0) scale(${(k0 + (1 - k0) * e).toFixed(3)})` }); }
      const an = f.animate(F, { duration: 380, easing: "linear", fill: "both" });
      an.onfinish = () => { land(); requestAnimationFrame(() => f.remove()); };
    };
    P.length = v => (v === 1 ? "1 hour" : v === 0.5 ? "half an hour" : String(v).replace(".5", "½") + " hours");
    const h = $(".k-hrs input", el), sayH = () => { $(".k-hrs b", el).textContent = P.length(P.hours); h.style.setProperty("--v", (P.hours - 0.5) / 0.115 + "%"); h.setAttribute("aria-valuetext", P.length(P.hours)); };
    P.sayH = sayH;
    h.addEventListener("input", () => { P.hours = +h.value; sayH(); P.again(); });
    h.addEventListener("change", () => { R.hours = P.hours; A.saveRaid(); });
    hover(lf, $(".k-side", el), ".k-rrow", b => P.point(b.parentNode.dataset.k));
    lf.addEventListener("focusin", e => { const b = e.target.closest(".k-rrow"); if (b) P.point(b.parentNode.dataset.k); });
    lf.addEventListener("click", e => {
      const b = e.target.closest(".k-rrow"), li = b && b.parentNode;
      if (e.target.closest(".k-ed")) { P.change(P.res.rows.find(l => l.k === li.dataset.k)); return; }
      if (b) { P.edit = null; P.point(li.dataset.k); P.pack(li.dataset.k); return; }
      if (e.target.closest(".reset")) { delete R.c[P.sk]; A.saveRaid(); P.edit = null; P.again(); }
    });
    $(".k-side", el).addEventListener("click", e => {
      const s = e.target.closest(".k-s[data-k]");
      if (s) { P.edit = null; P.point(s.dataset.k); P.pack(s.dataset.k); }
      if (e.target.closest(".empty")) { R.pk[P.sk] = []; A.saveRaid(); P.again(); }
      if (e.target.closest(".add")) { P.res.rows.filter(l => !P.pk().includes(l.id) && !l.bound && l.count > 0).forEach(l => A.addItem(l.id, l.name || nameOf(l.id), l.count, l.unit)); said(e.target.closest(".add"), "Added"); }
    });
    $(".k-side", el).addEventListener("pointerover", e => { const s = e.target.closest(".k-s[data-k]"); if (s && !touch) P.point(s.dataset.k); });
    // any consumable by name
    const inp = $(".k-radd .k-in", el), sug = $(".k-sug", el);
    P.pool = () => {
      if (P.poolL) return P.poolL;
      const seen = {}, L = [], used = /\b(stone|weightstone|oil|kit|grenade|bomb|dynamite|charge|explosive|shot|shells?|arrows?|slugs|rune|bandage)\b/i, put = (id, n) => { if (!seen[id] && n) { seen[id] = 1; L.push([String(id), n, n.toLowerCase()]); } };
      Object.keys(P.rj.items).forEach(id => put(id, P.rj.items[id][0]));
      (A.data.professions || []).forEach(p => (p.recipes || []).forEach(r => { if (r.item_id && (p.name === "Alchemy" || p.name === "Cooking" || used.test(r.name || ""))) put(r.item_id, A.data.names[String(r.item_id)] || r.name); }));
      return (P.poolL = L);
    };
    const add = id => { const c = A.raidCustom(P.sk); delete c.gone[id]; delete c.off[id]; c.add = c.add || []; if (!P.spec.items.some(e => String(e[0]) === id) && !c.add.includes(id)) c.add.push(id); A.saveRaid(); inp.value = ""; sug.hidden = true; P.on = id; P.again(); };
    inp.addEventListener("input", () => {
      const q = inp.value.trim().toLowerCase(), have = new Set(P.res.rows.map(l => l.id)), hits = q.length < 2 ? [] : P.pool().filter(x => x[2].includes(q) && !have.has(x[0])).sort((a, b) => (a[2].indexOf(q) - b[2].indexOf(q)) || a[1].length - b[1].length).slice(0, 7);
      sug.hidden = !hits.length;
      sug.innerHTML = hits.map(x => { const f = A.priceFor(A.data, A.settings().house, x[0], "p25", false); return `<button type="button" class="k-alt" data-id="${x[0]}">${pic(x[0])}<span><b>${named(x[0], x[1], P.rq(x[0]))}</b></span><span>${f ? M(f.price * 1e4) : "none listed"}</span></button>`; }).join("");
    });
    inp.addEventListener("keydown", e => { if (e.key === "Enter") { const b = $(".k-alt", sug); if (b) add(b.dataset.id); } if (e.key === "Escape") sug.hidden = true; });
    sug.addEventListener("click", e => { const b = e.target.closest(".k-alt"); if (b) add(b.dataset.id); });
    // "Is something missing?": the item, the spec and a note, checked by hand before it's added for everyone
    const mf = $(".k-mf", el);
    $(".k-miss", el).addEventListener("click", () => {
      mf.hidden = !mf.hidden;
      if (mf.hidden || mf.innerHTML) return;
      mf.innerHTML = `<label>Item <input type="text" name="item" maxlength="60" class="k-in"></label><label>How many a night, if you know <input type="text" name="note" maxlength="200" class="k-in"></label><input type="text" name="website" tabindex="-1" autocomplete="off" aria-hidden="true" class="k-pot"><div class="k-line"><button type="submit" class="k-btn nv">Send it to Suln</button><span class="k-soft" role="status"></span></div>`;
      mf.addEventListener("submit", e => {
        e.preventDefault();
        const st = $("[role=status]", mf), b = $("button", mf), item = mf.item.value.trim();
        if (item.length < 2) { st.textContent = "Which item is missing?"; mf.item.focus(); return; }
        b.disabled = true; st.textContent = "Sending...";
        fetch(A.suggest(), { method: "POST", headers: { "Content-Type": "text/plain" }, body: JSON.stringify({ item, spec: P.spec.spec === P.spec["class"] ? P.spec["class"] : P.spec.spec + " " + P.spec["class"], note: mf.note.value.trim(), hp: mf.website.value }) })
          .then(r => r.json().catch(() => ({})).then(j => { if (r.ok) { mf.item.value = mf.note.value = ""; st.textContent = "Sent. Thanks!"; A.raidThanks("Got it, thanks! Once Suln verifies your submission, it’ll be added for everyone."); } else st.textContent = j.error || "That didn't send. Try again in a bit."; }))
          .catch(() => { st.textContent = "That didn't send. Check your connection and try again."; }).then(() => { b.disabled = false; });
      });
    });
  },
  function (s) {
    const P = this, el = P.el, R = A.raidPrefs;
    raidIn();
    const t = P.turn = (P.turn || 0) + 1, more = extras([month()], () => { if (el.offsetParent) A.render(); });
    Promise.all([raidP, more]).then(([rj, [mo]]) => {
      if (t !== P.turn) return;
      if (!rj || !(rj.specs || []).length) { $(".k-rnote", el).textContent = "Raid consumables fill in after the next hourly update."; return; }
      const key = sig(base(s), !!mo), fresh = !P.rj;
      if (key === P.key) { P.fit(); return; }
      P.key = key; P.rj = rj; P.mo = mo; P.else_ = {}; P.made = {}; P.bagIds = "";
      const classes = [...new Set(rj.specs.map(x => x["class"]))], pick = (k, first) => {
        const [c, sp] = String(k || "Warrior|Fury").split("|"), of = rj.specs.filter(x => x["class"] === c), old_ = P.sk;
        P.spec = of.find(x => x.spec === sp) || of[0] || rj.specs[0];
        P.sk = P.spec["class"] + "|" + P.spec.spec; P.edit = null; P.on = null;
        if (P.sk !== R.spec) { R.spec = P.sk; A.saveRaid(); }
        if (P.cls.value !== P.spec["class"]) P.cls.set(P.spec["class"], first);
        const names = of.map(x => [x.spec, x.spec === x["class"] ? "All " + x["class"] + "s" : x.spec]);
        if (!P.sp) P.sp = new Seg($(".k-spec", el), names, P.spec.spec, v => pick(P.spec["class"] + "|" + v), "Spec");
        else if (!old_ || old_.split("|")[0] !== P.spec["class"]) P.sp.fill(names, P.spec.spec);
        P.bagIds = ""; P.ready = false;
        P.again(first);
      };
      if (!P.cls) P.cls = new Seg($(".k-cls", el), classes.map(c => [c, `<img src="${CLASS_IC(c)}" alt=""><span>${c}</span>`]), "", c => { const last = Object.keys(R.pk || {}).filter(k => k.startsWith(c + "|"))[0]; pick(last || c + "|"); }, "Class");
      P.hours = R.hours > 0 ? R.hours : rj.hours || 4;
      $(".k-hrs input", el).value = P.hours; P.sayH();
      pick(R.spec, fresh);
    });
  }, { size() { if (!this.res) return; this.list.set(this.res.rows, true); if (this.on) this.arrow.to(this.list.place(this.on), true); } });

  // ------------------------------------------------------------------ The addon: its own page, scrolled through beside its windows
  const STEPS = [
    ["Everything here, inside the game", "Margin Tools is the free addon behind this site. Today's best craft, flip, dungeon and route, with your own auctions and gold beside them.", "home", "dungeon-blackrock-spire", 34, 1],
    ["Buy a whole list, one click each", "Send any craft from here to the addon. Each click buys the next thing on the list, at the price on the button.", "buy"],
    ["Sell your bags the same way", "Every click posts one item a step under the cheapest listing, then the next one moves up.", "sell"],
    ["Beat your own time", "The tracker times each clear, ticks off the bosses and counts your loot at auction house prices.", "run", "dungeon-stratholme", 58],
    ["See who's fastest this week", "Every full clear counts for the leaderboards. They start over each Tuesday, and your name shows only if you want it to.", "boards", "dungeon-stratholme", 30],
    ["Turn off anything", "Every part of Margin has its own switch. Off means gone: windows, buttons and tooltip lines.", "off", "", 0, 1]];
  const GET = `<div class="k-join"><a class="k-btn" href="${CF}" target="_blank" rel="noopener noreferrer">Get it on CurseForge</a><a class="k-btn nv" href="${WAGO}" target="_blank" rel="noopener noreferrer">Or on Wago</a></div>`;
  page("addon", `<div class="k-add"><div class="k-steps">${STEPS.map((t, i) => `<section class="k-step1" data-i="${i}"><h1>${t[0]}</h1><p>${t[1]}</p>${t[5] ? GET : ""}<img class="k-shot" src="art/addon-${t[2]}.webp" alt="" loading="lazy" decoding="async"></section>`).join("")}<section class="k-also"><p>Its prices stay fresh with the <a href="client.html">Windows app</a>, and players talk about it on <a href="https://margintools.app/discord">Discord</a>.</p></section></div>
    <div class="k-st">${STEPS.map((t, i) => `<div class="k-ly" data-i="${i}">${t[3] ? `<div class="k-pw"><div class="k-pic" data-pic="${painting("art/" + t[3] + ".webp")}" style="background-position:${t[4]}% 50%"></div></div>` : '<div class="k-flat"></div>'}<img class="k-big" data-src="art/addon-${t[2]}.webp" alt=""></div>`).join("")}</div></div>`,
  function (el) {
    const P = this, S = $$(".k-step1", el), L = $$(".k-add>.k-st>.k-ly", el);
    P.on = -1;
    P.show = i => { if (i === P.on) return; P.on = i; const l = L[i], big = $(".k-big", l), pic = $("[data-pic]", l); Promise.all([picture(big.dataset.src), pic && picture(pic.dataset.pic)]).then(() => { if (P.on !== i) return; big.src = big.dataset.src; if (pic) pic.style.backgroundImage = `url("${pic.dataset.pic}")`; l.offsetWidth; L.forEach((x, k) => x.classList.toggle("on", k === i)); }); };
    P.io = new IntersectionObserver(E => { E.forEach(e => { if (e.isIntersecting) P.show(+e.target.dataset.i); }); }, { rootMargin: "-46% 0px -46% 0px" });
    S.forEach(x => P.io.observe(x));
  }, function () { if (this.on < 0) this.show(0); STEPS.forEach(t => picture("art/addon-" + t[2] + ".webp")); });

  // The first time a graphics card draws a new kind of thing it stops for a moment to get it ready (browsers remember it for
  // next time). So a stamp of each is drawn out of sight, one by one, while nothing on the page moves.
  const stamps = () => {
    const pic = (A.data.names && ico(Object.keys(A.icons.icons || {})[0])) || "", box = document.createElement("div"), slot = c => `<button type="button" class="k-s ${c}" tabindex="-1">${pic}<em>4</em></button>`;
    box.className = "k-warm"; box.inert = true; box.setAttribute("aria-hidden", "true");
    const L = [
      `<div class="k-mkt"><div class="k-ch" style="width:300px"><svg viewBox="0 0 300 200"><defs><clipPath id="kWarm"><rect x="90" y="-40" width="400" height="400"/></clipPath></defs><path class="g" d="M0 199H300"/><path class="o" d="M0 60L70 20L150 160L300 40"/><g clip-path="url(#kWarm)"><path class="n" d="M0 60L70 20L150 160L300 40"/></g><circle class="d" r="6.5" cx="90" cy="60"/></svg><div class="k-hold" style="transform:translate3d(90px,0,0)"><span>12/24</span><i></i></div></div></div>`,
      `<div class="k-raid"><ul class="k-ul" style="height:62px"><li class="packed"><div class="k-rrow"><span class="k-row"><span class="k-t">${pic}</span><span class="k-nm"><b>Flask</b><span class="k-soft">1</span></span></span></div></li></ul><div class="k-bag" style="width:300px"><h2>Bag<span>1 of 2</span></h2><div class="k-sl">${slot("in") + slot("in hv") + slot("") + slot("hv")}</div></div></div>`,
      `<div class="k-raid"><div class="k-bag done" style="width:300px"><div class="k-sl">${slot("in") + slot("")}</div></div><button type="button" class="k-btn" tabindex="-1">Add</button></div>`];
    document.body.append(box);
    const next = () => {
      if (!L.length) { box.remove(); return; }
      if (K.moving.size || document.hidden) { setTimeout(next, 400); return; }
      box.innerHTML = L.shift();
      setTimeout(() => idle(next), 260);
    };
    idle(next);
  };
  const withPrices = f => { if (A.data) f(); else setTimeout(() => withPrices(f), 500); };   // (nothing to get ready for until they're in)
  if (!saver && !calmQ.matches) setTimeout(() => withPrices(stamps), 2200);

  // Once the first page has settled, what the other pages need comes in by itself: they open finished, not in pieces
  if (!saver) setTimeout(() => withPrices(() => idle(() => { month(); raidIn(); A.dungeons(); A.verified(); A.boards(); idle(() => A.routes()); })), 3500);
})();
