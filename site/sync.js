// Margin - Sync (12/17/2026). Loaded by every page with the header (main page, Upload). Three jobs:
//  1. The code reader: upload codes from the game (/margin upload) and the file's ["sync"] line (who you are: your
//     auction house, professions and class). Those three are set on this device only; they're never sent.
//  2. trimFile: the parts of MarginScannerDB that Margin reads (item scans, recipe skills, gathered spots, skins, route legs,
//     dungeon runs, disenchants, auction sales, error notes, feature counts). Nothing else leaves your PC: not the gold
//     ledger, character names, mail or settings.
//  3. Auto sync (Chrome and Edge): the MarginScanner.lua you chose once on the Upload page is read again whenever
//     Margin opens or you come back to its tab. If WoW saved it since (a /reload or logging out), you're synced on this
//     device at once and the trimmed file is sent, at most once an hour (the hourly update reads it then anyway).
//     If the browser wants a click first, the header shows one small Sync button; nothing pops up.
//  4. The Windows app (12/28/2026, any browser): someone who turned on "Keep margintools.app up to date" in it opened
//     Margin with a link. This browser keeps the link's id and reads who you are from Margin's server, where the app
//     puts it. It can only read; the app alone can change or remove it.
(function () {
  "use strict";
  var M = window.MarginSync = {};

  // ---- Codes from the game (/margin upload): MARGINUP1;n=map,x,y,item,time/map,x,y,item,time/...
  // Turned into the same kind of file the addon saves (just the gathered spots), so the upload service and the
  // hourly update read it like any other upload.
  var NODE = /^(\d{1,6}),(\d{1,3}(?:\.\d)?),(\d{1,3}(?:\.\d)?),(\d{1,8}),(\d{9,11})$/;
  // A skin: map,x,y,creature,its level,time,item*how many+item*how many (Skinning in Gathering, 12/29/2026)
  var SKIN = /^\d{1,6},\d{1,3}(?:\.\d)?,\d{1,3}(?:\.\d)?,\d{1,7},\d{1,2},\d{9,11},\d{1,8}\*\d{1,3}(?:\+\d{1,8}\*\d{1,3}){0,7}$/;
  // Code text back to plain text (%XX, UTF-8), and as a quoted string for the file
  function unesc(t) { try { return decodeURIComponent(String(t || "")); } catch (e) { return null; } }
  function q(t) { return "\"" + String(t).replace(/[\\"]/g, "\\$&").replace(/[\x00-\x1f]/g, "") + "\""; }
  var RUN_NUMS = ["id", "start", "secs", "clear", "size", "lvl", "money", "loots", "value", "cv", "pin", "pend"];
  // One run of a code's r= as the file's run block, or null when it isn't one
  function runLine(x) {
    var f = String(x).split(",");
    if (f.length !== 19) return null;
    var name = unesc(f[0]), wing = unesc(f[1]);
    if (!name || name.length > 60 || wing === null || wing.length > 60) return null;
    var out = "{\n[\"i\"] = " + q(name) + ",\n" + (wing ? "[\"w\"] = " + q(wing) + ",\n" : "");
    for (var i = 0; i < RUN_NUMS.length; i++) {
      var v = f[2 + i];
      if (v === "") continue;
      if (!/^\d{1,11}$/.test(v)) return null;
      out += "[\"" + RUN_NUMS[i] + "\"] = " + v + ",\n";
    }
    if (!/^\d+$/.test(f[4])) return null;   // secs: every run has it
    if (/^[A-Z]{4,12}$/.test(f[14])) out += "[\"cls\"] = \"" + f[14] + "\",\n";
    var house = unesc(f[15]);
    if (house && /^(eu:)?(\d{1,3}:\d{1,6}|avg)$/.test(house)) out += "[\"house\"] = \"" + house + "\",\n";
    var b = f[16] ? f[16].split("+").map(unesc).filter(function (n) { return n && n.length <= 60; }).slice(0, 20) : [];
    if (b.length) out += "[\"b\"] = {\n" + b.map(function (n) { return q(n) + ",\n"; }).join("") + "},\n";
    var items = f[17] ? f[17].split("+").filter(function (t) { return /^\d{1,8}:\d{1,6}$/.test(t); }).slice(0, 400) : [];
    out += "[\"items\"] = {\n" + items.map(function (t) { var p = t.split(":"); return "[" + p[0] + "] = " + p[1] + ",\n"; }).join("") + "},\n";
    var pt = f[18] ? f[18].split("+").map(function (t) {
      var m = /^([^*]{1,120})\*([A-Z]{0,12})\*([a-z]{0,4})$/.exec(t); var n = m && unesc(m[1]);
      return n && n.length >= 2 && n.length <= 40 && !/[;"\\]/.test(n) ? n + ";" + m[2] + ";" + m[3] : null;
    }).filter(Boolean).slice(0, 5) : [];
    if (pt.length) out += "[\"pt\"] = {\n" + pt.map(function (p) { return q(p) + ",\n"; }).join("") + "},\n";
    // indented like the game's file: the upload service counts runs by the lines that start with "{"
    return "{\n" + out.slice(2).replace(/^/gm, "\t").replace(/\t$/, "") + "\t},\n";
  }
  function codeToFile(code) {
    code = String(code || "").replace(/[\r\n\t]+/g, "").trim();   // keep spaces: "First Aid"
    var m = /^MARGINUP1;(.*)$/i.exec(code);
    if (!m) return null;
    var nodes = [], house = null, skills = null, errors = [], legs = [], dex = [], myClass = null, usage = null, sales = [], skins = [], runs = [], board = null, level = 0;
    m[1].split(";").forEach(function (part) {
      var kv = /^([a-z]+)=(.*)$/i.exec(part);
      if (kv && kv[1].toLowerCase() === "n") {
        kv[2].split("/").forEach(function (n) { if (NODE.test(n) && nodes.length < 5000) nodes.push(n); });
      }
      // h=1:113: the auction house Margin Tools recognised in game (ruleset:house); eu:1:113 is a European one
      var h = kv && kv[1].toLowerCase() === "h" && /^(eu:)?(\d{1,3}):(\d{1,6})$/.exec(kv[2]);
      if (h) house = h[1] ? { ruleset: h[2], house: h[3], side: "eu" } : { ruleset: h[2], house: h[3] };
      // e=count*version*time*message~...: Margin Tools errors from this week (quiet error reports)
      if (kv && kv[1].toLowerCase() === "e") {
        kv[2].split("~").forEach(function (x) {
          var em = /^(\d{1,6})\*([\d.]{1,12})\*(\d{1,11})\*([^~*"\\|]{1,160})$/.exec(x);
          if (em && errors.length < 20) errors.push(em[1] + "|" + em[2] + "|" + em[3] + "|" + em[4]);
        });
      }
      // l=route,ax,ay,bx,by,slow,ok/...: route legs followed in game (slow ones help reorder routes around ridges)
      if (kv && kv[1].toLowerCase() === "l") {
        kv[2].split("/").forEach(function (x) {
          var lm = /^([a-z0-9-]{1,12},\d{1,3}\.\d,\d{1,3}\.\d,\d{1,3}\.\d,\d{1,3}\.\d),(\d{1,2}),(\d{1,2})$/i.exec(x);
          if (lm && legs.length < 300) legs.push([lm[1], lm[2] + "," + lm[3]]);
        });
      }
      // x=item.times.mat:total:hits,mat:total:hits/...: what disenchants really gave on Forever (to check the odds)
      if (kv && kv[1].toLowerCase() === "x") {
        kv[2].split("/").forEach(function (x) {
          var dm = /^(\d{1,6})\.(\d{1,5})\.(\d{1,6}:\d{1,6}:\d{1,5}(?:,\d{1,6}:\d{1,6}:\d{1,5}){0,7})$/.exec(x);
          if (dm && dex.length < 400) dex.push(dm);
        });
      }
      // u=ah:12,gold:5: what Margin Tools was used for this week (counts only; Margin Tools 1.8.0+)
      if (kv && kv[1].toLowerCase() === "u" && /^[a-z]{2,12}:\d{1,5}(,[a-z]{2,12}:\d{1,5}){0,40}$/.test(kv[2])) usage = kv[2];
      // s=time,ruleset,market,item,qty,each/...: your auction sales from mail (12/09/2026), to make sales counts real
      if (kv && kv[1].toLowerCase() === "s") {
        kv[2].split("/").forEach(function (x) {
          if (/^\d{9,11},\d{1,3},[HAB?],[A-Za-z0-9 '\-:]{1,60},\d{1,4},\d{1,10}$/.test(x) && sales.length < 600) sales.push(x);
        });
      }
      // sk=skin/skin/...: beasts you skinned, where and what they gave
      if (kv && kv[1].toLowerCase() === "sk") {
        kv[2].split("/").forEach(function (x) { if (SKIN.test(x) && skins.length < 2000) skins.push(x); });
      }
      // r=run/run/...: your dungeon runs (Margin Tools 1.9.2+), for the leaderboards and dungeon gold, as a file's runs.
      // Fields by ",": name, wing, id, start, secs, clear, size, lvl, money, loots, value, cv, pin, pend, class, market,
      // bosses (+), loot item:count (+), party name*CLASS*flags (+). Text comes %XX-escaped.
      if (kv && kv[1].toLowerCase() === "r") {
        kv[2].split("/").forEach(function (x) { var r = runLine(x); if (r && runs.length < 200) runs.push(r); });
      }
      // b=Name: the leaderboard name (only sent with "Show me on the leaderboards" on); the hourly update checks it
      if (kv && kv[1].toLowerCase() === "b") { var bn = unesc(kv[2]); if (bn && bn.length <= 24) board = bn; }
      // k=MAGE: your class (shown as the coloured initial in the site's header; stays on this device)
      if (kv && kv[1].toLowerCase() === "k" && /^[A-Z]{4,12}$/.test(kv[2])) myClass = kv[2];
      // lv=53: your level (Margin Tools 2.0+), for Dungeons and Plan; stays on this device
      if (kv && kv[1].toLowerCase() === "lv" && /^\d{1,2}$/.test(kv[2]) && +kv[2] >= 1 && +kv[2] <= 60) level = +kv[2];
      // p=Tailoring:175,Enchanting:120: your crafting professions and skill levels
      if (kv && kv[1].toLowerCase() === "p") {
        kv[2].split(",").forEach(function (x) {
          var pm = /^([A-Za-z][A-Za-z ]{1,30}):(\d{1,3})$/.exec(x);
          if (pm) { skills = skills || {}; skills[pm[1]] = Math.min(450, parseInt(pm[2], 10)); }
        });
      }
    });
    if (!nodes.length && !house && !skills && !errors.length && !legs.length && !dex.length && !usage && !sales.length && !skins.length && !runs.length) return null;
    var send = nodes.length || errors.length || legs.length || dex.length || usage || sales.length || skins.length || runs.length;
    return { count: nodes.length, errors: errors.length, legs: legs.length, dex: dex.length, usage: usage, sales: sales.length, skins: skins.length, runs: runs.length, house: house, skills: skills, myClass: myClass, level: level, text: !send ? null : "MarginScannerDB = {\n[\"fromCode\"] = 1,\n" +
      (sales.length ? "[\"sales\"] = {\n" + sales.map(function (x) { return "\"" + x + "\",\n"; }).join("") + "},\n" : "") +
      (usage ? "[\"usage\"] = \"" + usage + "\",\n" : "") +
      (dex.length ? "[\"disenchant\"] = {\n" + dex.map(function (m) { return "[\"d:" + m[1] + "\"] = \"" + m[2] + ";" + m[3] + "\",\n"; }).join("") + "},\n" : "") +
      (errors.length ? "[\"errors\"] = {\n" + errors.map(function (e) { return "\"" + e + "\",\n"; }).join("") + "},\n" : "") +
      "[\"gold\"] = {\n" +
      (board ? "[\"board\"] = " + q(board) + ",\n" : "") +
      (runs.length ? "[\"runs\"] = {\n" + runs.join("") + "},\n" : "") +
      (legs.length ? "[\"legs\"] = {\n" + legs.map(function (l) { return "[\"" + l[0] + "\"] = \"" + l[1] + "\",\n"; }).join("") + "},\n" : "") +

      (skins.length ? "[\"skins\"] = {\n" + skins.map(function (x) { return "\"" + x + "\",\n"; }).join("") + "},\n" : "") +
      "[\"nodes\"] = {\n" +
      nodes.map(function (n) { return "\"" + n + "\",\n"; }).join("") + "},\n},\n}\n" };
  }
  // The code's house becomes your auction house on margintools.app too (the same setting the site's picker saves).
  function rememberHouse(h, skills, myClass, level, at) {
    try { localStorage.setItem("margin-used-code", "1"); } catch (e) { /* ignore */ }   // they use Margin Tools: no addon nudge on the site
    if (!h && !skills) return false;
    try {
      var s = JSON.parse(localStorage.getItem("forever-settings") || "{}") || {};
      if (skills) s.mySkills = Object.assign(s.mySkills || {}, skills);
      s.syncedAt = at || Date.now();   // the header's "Synced" (here and on the main page)
      if (myClass) s.myClass = myClass;
      // A level that changed since the last sync goes into Dungeons and Plan; the same one leaves what you typed there.
      if (level && level !== s.myLevel) {
        s.myLevel = level; s.dunLevel = String(level);
        var plan = JSON.parse(localStorage.getItem("margin-plan") || "null");
        if (plan && typeof plan === "object") { plan.level = level; localStorage.setItem("margin-plan", JSON.stringify(plan)); }
      }
      if (!h) { localStorage.setItem("forever-settings", JSON.stringify(s)); return true; }
      s.houses = s.houses || {}; s.confirmed = s.confirmed || {};
      var key = (h.side === "eu" ? "eu:" : "") + h.ruleset;   // (as app.js keeps them: sideKey)
      s.houses[key] = h.house;
      s.confirmed[key] = true;
      if (h.side === "eu") localStorage.setItem("margin-region", "eu");   // a US house doesn't say so: older addons call every one that
      if (s.ruleset === undefined) s.ruleset = parseInt(h.ruleset, 10);
      localStorage.setItem("forever-settings", JSON.stringify(s));
      return true;
    } catch (e) { return false; }
  }
  function codeReaderEnd() {}   // (the end of the code reader: tests read up to here)

  // The file's ["sync"] = "h=1:113;p=Tailoring:300;k=MAGE" (Margin Tools 1.7.22+): who you are, the same as a code's.
  // Read here, then taken out of what's sent.
  var SYNC = /\["sync"\]\s*=\s*"([^"\\]{0,400})",?[ \t]*\r?\n?/;
  function fileSync(text) {
    var m = SYNC.exec(text || "");
    var c = m ? codeToFile("MARGINUP1;" + m[1]) : null;
    if (c && !c.level) c.level = runLevel(text, c.myClass);
    return c;
  }
  // Before Margin Tools 2.0 the line has no level: your newest dungeon run says it (of the same class, so an alt's
  // run doesn't count). 0 when there's none.
  function runLevel(text, cls) {
    var at = text.indexOf('["runs"] = {');
    if (at < 0 || !cls) return 0;
    var best = 0, level = 0;
    text.slice(at, at + 2000000).split(/\r?\n\t*\{[ \t]*\r?\n/).forEach(function (b) {
      var st = /\["start"\]\s*=\s*(\d{9,11})/.exec(b), lv = /\["lvl"\]\s*=\s*(\d{1,2})\b/.exec(b), k = /\["cls"\]\s*=\s*"([A-Z]+)"/.exec(b);
      if (st && lv && k && k[1] === cls && +st[1] > best && +lv[1] >= 1 && +lv[1] <= 60) { best = +st[1]; level = +lv[1]; }
    });
    return level;
  }


  // ---- trimFile: only what Margin reads. WoW writes SavedVariables one entry per line, no indent; this walks the
  // Lua table properly anyway (strings, escapes, -- comments), so a brace inside a string can't throw it off.
  // ahSeen: a few auction ids seen in game, with server and faction (the addon keeps them at the top, not in gold):
  // they tell which market is your server's
  var TOP = { items: 1, skills: 1, scanned: 1, build: 1, version: 1, disenchant: 1, errors: 1, usage: 1, ahSeen: 1 };
  var GOLD = { nodes: 1, skins: 1, legs: 1, runs: 1, sales: 1, ahSeen: 1, board: 1 };   // board: the leaderboard name, only if you opted in (1.9)
  function skipString(t, i) {
    var q = t.charAt(i);
    for (i++; i < t.length; i++) {
      var c = t.charAt(i);
      if (c === "\\") { i++; continue; }
      if (c === q || c === "\n") return i + 1;
    }
    return t.length;
  }
  function skipGap(t, i) {   // spaces, commas, semicolons and -- comments
    while (i < t.length) {
      var c = t.charAt(i);
      if (c === " " || c === "\t" || c === "\n" || c === "\r" || c === "," || c === ";") { i++; continue; }
      if (c === "-" && t.charAt(i + 1) === "-") { var e = t.indexOf("\n", i); i = e === -1 ? t.length : e + 1; continue; }
      break;
    }
    return i;
  }
  function valueEnd(t, i) {
    var c = t.charAt(i);
    if (c === '"' || c === "'") return skipString(t, i);
    if (c === "{") {
      var depth = 0;
      while (i < t.length) {
        c = t.charAt(i);
        if (c === '"' || c === "'") { i = skipString(t, i); continue; }
        if (c === "-" && t.charAt(i + 1) === "-") { var e = t.indexOf("\n", i); i = e === -1 ? t.length : e; continue; }
        if (c === "{") depth++;
        else if (c === "}" && --depth === 0) return i + 1;
        i++;
      }
      return t.length;
    }
    var m = /[^,;\n}]*/y;
    m.lastIndex = i;
    m.exec(t);
    return Math.max(m.lastIndex, i + 1);
  }
  // The entries of the table whose "{" is at open: [{ key, start, at (the value), end }].
  function entries(t, open) {
    var out = [], i = open + 1;
    while (true) {
      i = skipGap(t, i);
      if (i >= t.length || t.charAt(i) === "}") break;
      var start = i, key = null;
      if (t.charAt(i) === "[") {
        var j = i + 1;
        while (t.charAt(j) === " ") j++;
        if (t.charAt(j) === '"') {
          var k = skipString(t, j);
          key = t.slice(j + 1, k - 1);
          j = k;
        }
        var close = t.indexOf("]", j);
        if (close === -1) break;
        if (key === null) key = t.slice(j, close).trim();
        var eq = /\s*=\s*/y;
        eq.lastIndex = close + 1;
        if (!eq.exec(t)) break;
        i = eq.lastIndex;
      }
      var end = valueEnd(t, i);
      out.push({ key: key, start: start, at: i, end: end });
      i = end;
    }
    return out;
  }
  function trimFile(text) {
    var m = /MarginScannerDB\s*=\s*\{/.exec(text || "");
    if (!m) return null;
    var out = ["MarginScannerDB = {"];
    var top = entries(text, m.index + m[0].length - 1), gold = null;
    top.forEach(function (e) { if (e.key === "gold" && text.charAt(e.at) === "{") gold = entries(text, e.at); });
    // "Share with Margin" off in the addon (gold.nodeLog / recordClass = false): what was saved before it was turned
    // off stays home too (gathered spots, skins, auction sales, feature counts; the class in runs)
    var off = function (k) { return (gold || []).some(function (x) { return x.key === k && /^false\b/.test(text.slice(x.at, x.end).trim()); }); };
    var noShare = off("nodeLog"), noClass = off("recordClass");
    top.forEach(function (e) {
      if (e.key && TOP.hasOwnProperty(e.key)) {
        if (noShare && e.key === "usage") return;
        out.push(text.slice(e.start, e.end) + ",");
      } else if (e.key === "gold" && gold) {
        var g = gold.filter(function (x) { return x.key && GOLD.hasOwnProperty(x.key) && !(noShare && (x.key === "nodes" || x.key === "skins" || x.key === "sales")); });
        if (!g.length) return;
        out.push('["gold"] = {');
        g.forEach(function (x) {
          var part = text.slice(x.start, x.end);
          if (noClass && x.key === "runs") part = part.replace(/\["cls"\]\s*=\s*"[A-Z]*",?/g, "");
          out.push(part + ",");
        });
        out.push("},");
      }
    });
    out.push("}");
    return out.join("\n") + "\n";
  }
  function trimEnd() {}   // (the end of trimFile: tests read up to here)


  // ---- the remembered file (Chrome and Edge keep a handle to it in this browser)
  // A phone or tablet (touch only, no mouse) has no WoW folder: no file sync there, and Upload says so (12/18/2026).
  var phone = false;
  try { phone = !!(window.matchMedia && window.matchMedia("(hover: none) and (pointer: coarse)").matches); } catch (e) { /* older browsers */ }
  var canRemember = !phone && typeof window.showOpenFilePicker === "function" && typeof indexedDB !== "undefined";
  function store(mode, fn) {
    return new Promise(function (resolve, reject) {
      var req = indexedDB.open("margin-upload", 1);
      req.onupgradeneeded = function () { req.result.createObjectStore("files"); };
      req.onerror = function () { reject(req.error); };
      req.onsuccess = function () {
        var tx = req.result.transaction("files", mode);
        var r = fn(tx.objectStore("files"));
        tx.oncomplete = function () { resolve(r && r.result); };
        tx.onerror = function () { reject(tx.error); };
      };
    });
  }
  function getHandle() {
    if (!canRemember) return Promise.resolve(null);
    return store("readonly", function (st) { return st.get("scan"); }).catch(function () { return null; });
  }

  // ---- auto sync
  var STATE = "margin-autosync";   // { read: file time last read, sent: file time last sent, tryAt: no send before }
  var SEND_EVERY = 60 * 60 * 1000, RETRY = 10 * 60 * 1000;
  function getState() { try { return JSON.parse(localStorage.getItem(STATE) || "{}") || {}; } catch (e) { return {}; } }
  function setState(s) { try { localStorage.setItem(STATE, JSON.stringify(s)); } catch (e) { /* ignore */ } }
  var urlP = null;
  function uploadUrl() {
    if (!urlP) {
      urlP = fetch("contributors.json", { cache: "no-cache" })
        .then(function (r) { if (!r.ok) throw new Error("none"); return r.json(); })
        .then(function (d) { return String(d.upload_url || "").replace(/\/+$/, ""); })
        .catch(function () { urlP = null; return ""; });
    }
    return urlP;
  }
  function post(url, text) {
    var name = "";
    try { name = (localStorage.getItem("margin-contributor") || "").trim().slice(0, 24); } catch (e) { /* ignore */ }
    return fetch(url + "/upload", { method: "POST", headers: { "Content-Type": "text/plain", "X-Contributor": encodeURIComponent(name || "") }, body: text })
      .then(function (r) {
        return r.json().catch(function () { return {}; }).then(function (res) { res.status = r.status; res.name = name; return res; });
      });
  }
  // The header: "Syncing", "Synced 8:05 PM", or a small Sync button when the browser wants a click first.
  var status = { s: "off" }, listeners = [];
  function when(ms) {
    var d = new Date(ms), now = new Date();
    if (d.toDateString() === now.toDateString()) return d.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
    var p = function (n) { return (n < 10 ? "0" : "") + n; };
    return p(d.getMonth() + 1) + "/" + p(d.getDate()) + "/" + d.getFullYear();
  }
  function setStatus(s, extra) {
    // kept up to date by the Windows app: this browser's own file being gone or waiting for a click says nothing then
    var a = appState();
    if (a.sent && s !== "syncing" && (s !== "synced" || !(extra && extra.at > a.sent))) { s = "synced"; extra = { at: a.sent }; }
    status = Object.assign({ s: s }, extra || {});
    listeners.forEach(function (fn) { try { fn(status); } catch (e) { /* ignore */ } });
    paint();
  }
  function paint() {
    var pill = document.getElementById("autoSync");
    if (pill) pill.hidden = status.s !== "need";
    var label = status.s === "syncing" ? "\u21bb Syncing" : status.s === "synced" && status.at ? "\u2713 Synced " + when(status.at) : null;
    var ok = document.querySelector("#meBtn .me-ok") || document.getElementById("syncedChip");
    if (ok && label) {
      ok.textContent = "";
      var b = document.createElement(ok.id === "syncedChip" ? "b" : "span");
      b.setAttribute("aria-hidden", "true");
      b.textContent = label.charAt(0);
      ok.appendChild(b);
      ok.appendChild(document.createTextNode(" " + label.slice(2)));
      ok.classList.toggle("is-syncing", status.s === "syncing");
      if (ok.id === "syncedChip") ok.hidden = false;
    }
  }
  function addPill() {
    if (!canRemember || document.getElementById("autoSync")) return;
    var where = document.getElementById("meBtn") || document.getElementById("syncedChip");
    if (!where || !where.parentNode) return;
    var b = document.createElement("button");
    b.type = "button"; b.id = "autoSync"; b.className = "auto-sync"; b.hidden = true;
    b.textContent = "Sync";
    b.title = "Read your MarginScanner.lua again (your browser asks once)";
    b.addEventListener("click", function () { check({ force: true }); });
    where.parentNode.insertBefore(b, where);
  }

  var busy = false, lastLook = 0, laterTimer = null;
  function later(at) {
    clearTimeout(laterTimer);
    var wait = (at || 0) - Date.now() + 1500;
    if (wait > 0 && wait < 2 * SEND_EVERY) laterTimer = setTimeout(function () { if (document.visibilityState !== "hidden") check(); }, wait);
  }
  // Looks at the file. force: a click (Sync, Sync now): asks the browser if needed and sends even within the hour.
  // Resolves to { s, res, chips } for the Upload page.
  // The start times of your dungeon runs, so the leaderboards can mark your own rows "You" (1.9). Kept in this
  // browser only; nothing is sent.
  function rememberRuns(text) {
    var at = (text || "").indexOf('["runs"] = {');
    if (at < 0) return;
    var end = text.indexOf('["sales"]', at);
    var part = text.slice(at, end > at ? end : at + 400000), starts = [], m, re = /\["start"\]\s*=\s*(\d{9,11})/g;
    while ((m = re.exec(part)) && starts.length < 500) starts.push(+m[1]);
    try { localStorage.setItem("margin-myruns", JSON.stringify(starts)); } catch (e) { /* private mode */ }
  }
  M.rememberRuns = rememberRuns;
  function check(opts) {
    opts = opts || {};
    if (busy) return Promise.resolve({ s: "busy" });
    if (!opts.force && Date.now() - lastLook < 4000) return Promise.resolve({ s: "soon" });
    lastLook = Date.now();
    return getHandle().then(function (h) {
      if (!h) { setStatus("off"); return { s: "off" }; }
      var q = h.queryPermission ? h.queryPermission({ mode: "read" }) : Promise.resolve("granted");
      return q.then(function (p) {
        if (p === "granted") return read(h, opts);
        if (opts.force && h.requestPermission) {
          return h.requestPermission({ mode: "read" }).then(function (p2) {
            if (p2 === "granted") return read(h, opts);
            setStatus("need");
            return { s: "need" };
          });
        }
        setStatus(p === "denied" ? "denied" : "need");
        return { s: p === "denied" ? "denied" : "need" };
      });
    }).catch(function () { busy = false; setStatus("lost"); return { s: "lost" }; });
  }
  function read(h, opts) {
    busy = true;
    var done = function (r) { busy = false; return r; };
    return h.getFile().then(function (f) {
      var st = getState(), now = Date.now(), mt = f.lastModified;
      var fresh = mt !== st.read;
      var send = mt !== st.sent && (opts.force || now >= (st.tryAt || 0));
      if (!fresh && !send && !opts.force) {
        if (mt !== st.sent) later(st.tryAt);
        setStatus("synced", { at: mt });
        return done({ s: "synced", at: mt });
      }
      return f.text().then(function (text) {
        if (!/MarginScannerDB\s*=/.test(text)) { setStatus("lost"); return done({ s: "lost" }); }
        var c = fileSync(text);
        rememberRuns(text);
        if (fresh || opts.force) {
          if (c && rememberHouse(c.house, c.skills, c.myClass, c.level)) {
            try { window.dispatchEvent(new CustomEvent("margin:synced", { detail: { house: c.house, skills: c.skills, myClass: c.myClass } })); } catch (e) { /* ignore */ }
          }
          st.read = mt;
          setState(st);
        }
        if (!send) {
          if (mt !== st.sent) later(st.tryAt);   // a newer save waits for the hour: sent then if Margin is still open
          setStatus("synced", { at: mt });
          return done({ s: "synced", at: mt, c: c, unchanged: true });
        }
        setStatus("syncing");
        return uploadUrl().then(function (url) {
          if (!url) { setStatus("synced", { at: mt }); return done({ s: "synced", at: mt, c: c, noUrl: true }); }
          return post(url, trimFile(text)).then(function (res) {
            var s2 = getState();
            if (res.ok) { s2.sent = mt; s2.tryAt = Date.now() + SEND_EVERY; }
            else if (res.status === 400) { s2.sent = mt; }            // nothing Margin can use in it: not again for this save
            else { s2.tryAt = Date.now() + RETRY; later(s2.tryAt); }   // too soon (10-minute limit) or the service: later
            setState(s2);
            setStatus("synced", { at: mt });
            return done({ s: "synced", at: mt, c: c, res: res });
          }, function () {
            var s3 = getState(); s3.tryAt = Date.now() + RETRY; setState(s3); later(s3.tryAt);
            setStatus("synced", { at: mt });
            return done({ s: "synced", at: mt, c: c, res: { ok: false, status: 0 } });
          });
        });
      });
    }).catch(function (err) {
      busy = false;
      // WoW writing the file right now (a /reload, a logout): not lost, just look again in a moment
      if (err && err.name === "NotReadableError") { later(Date.now() + 15000); return { s: "retry" }; }
      setStatus("lost");
      return { s: "lost" };
    });
  }
  // After a file is sent from the Upload page by hand, auto sync doesn't send that save again.
  function markSent(mt) { var st = getState(); st.sent = mt; st.read = mt; st.tryAt = Date.now() + SEND_EVERY; setState(st); }
  function forget() { try { localStorage.removeItem(STATE); } catch (e) { /* ignore */ } setStatus("off"); }

  // ---- the Windows app
  var APP = "margin-app";   // { id, look: last asked, sent: the app's time on what was read last, tries: asked in vain since the link,
  // gold: the auction house line, with "Add my auction house gold to it" on (kept on this device, for Your ledger),
  // gone: it was there and isn't (turned off in the app, or not played for 90 days): asked once a day, in case it comes back }
  var APP_EVERY = 5 * 60 * 1000, APP_GONE = 24 * 60 * 60 * 1000, APP_TRIES = [4000, 20000, 65000];   // (a new id can take a minute to be known everywhere)
  function appState() { try { return JSON.parse(localStorage.getItem(APP) || "{}") || {}; } catch (e) { return {}; } }
  function setApp(a) { try { if (a) localStorage.setItem(APP, JSON.stringify(a)); else localStorage.removeItem(APP); } catch (e) { /* ignore */ } }
  function tellGold() { try { window.dispatchEvent(new CustomEvent("margin:ledger")); } catch (e) { /* ignore */ } }
  var askingApp = false;
  function checkApp(now) {
    var a = appState();
    if (!a.id || askingApp || (!now && !a.fresh && Date.now() - (a.look || 0) < (a.gone ? APP_GONE : APP_EVERY))) return Promise.resolve();
    askingApp = true;
    return uploadUrl().then(function (url) {
      if (!url) return null;
      return fetch(url + "/me/" + a.id, { cache: "no-store" }).then(function (r) {
        return r.json().catch(function () { return {}; }).then(function (d) { d.status = r.status; return d; });
      });
    }).catch(function () { return null; }).then(function (d) {
      askingApp = false;
      if (appState().id !== a.id) return;   // disconnected, or another link, meanwhile
      a.look = Date.now();
      var c = d && d.ok ? codeToFile("MARGINUP1;" + d.me) : null;
      if (!c) {
        if (d && d.status === 404 && a.sent) { a.gone = 1; delete a.sent; delete a.gold; setApp(a); setStatus("off"); tellGold(); return; }
        var wait = a.fresh ? APP_TRIES[a.tries || 0] : 0;
        a.tries = (a.tries || 0) + 1;
        if (!wait) delete a.fresh;
        setApp(a);
        if (wait) setTimeout(function () { checkApp(true); }, wait);
        return;
      }
      var first = !!a.fresh, newer = d.sent > (a.sent || 0), s = {};
      delete a.fresh; delete a.tries; delete a.gone;
      var gold = typeof d.gold === "string" ? d.gold : "", other = gold !== (a.gold || "");
      a.sent = d.sent;
      if (gold) a.gold = gold; else delete a.gold;
      setApp(a);
      if (other) tellGold();
      try { s = JSON.parse(localStorage.getItem("forever-settings") || "{}") || {}; } catch (e) { /* ignore */ }
      // (a file or code this browser read after the app did is newer: it stays)
      if ((first || (newer && d.sent > (s.syncedAt || 0))) && rememberHouse(c.house, c.skills, c.myClass, c.level, d.sent)) {
        try { window.dispatchEvent(new CustomEvent("margin:synced", { detail: { house: c.house, skills: c.skills, myClass: c.myClass, linked: first } })); } catch (e) { /* ignore */ }
      }
      setStatus(status.s === "synced" || status.s === "syncing" ? status.s : "off", { at: status.at });
    });
  }
  function takeLink() {   // the link pasted into a tab that already shows Margin (a new page: theme.js took it)
    var m = /[#&]app=([0-9a-f]{32})(?=&|$)/.exec(location.hash);
    if (!m) return;
    setApp({ id: m[1], fresh: 1 });
    try { history.replaceState(null, "", location.pathname + location.search); } catch (e) { /* ignore */ }
    checkApp(true);
  }
  M.app = function () { var a = appState(); return a.id && a.sent ? { sent: a.sent, gold: a.gold || "" } : null; };
  M.checkApp = checkApp;
  M.forgetApp = function () { setApp(null); setStatus("off"); tellGold(); };

  M.codeToFile = codeToFile; M.rememberHouse = rememberHouse; M.fileSync = fileSync; M.SYNC = SYNC;
  M.trimFile = trimFile; M.canRemember = canRemember; M.phone = phone; M.store = store; M.getHandle = getHandle;
  M.check = check; M.markSent = markSent; M.forget = forget;
  M.onStatus = function (fn) { listeners.push(fn); fn(status); };
  M.status = function () { return status; };
  M.when = when;

  function start() {
    addPill();
    if (appState().sent) setStatus("off");   // (shows the app's time at once)
    function look() { checkApp(); if (canRemember) check(); }
    // a moment after the page is up (the main page reads your settings first), then whenever you come back to it
    setTimeout(look, 700);
    window.addEventListener("focus", look);
    window.addEventListener("hashchange", takeLink);
    document.addEventListener("visibilitychange", function () { if (document.visibilityState === "visible") look(); });
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start);
  else start();
})();
