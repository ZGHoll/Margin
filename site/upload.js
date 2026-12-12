// Margin - Upload page. One box takes a pasted code (/margin upload) or the MarginScanner.lua file, one button sends
// it to the upload service named in contributors.json (upload_url). Either way you're synced: your auction house,
// professions and class are set on this device (they stay here: the server never gets them).
(function () {
  "use strict";
  var $ = function (id) { return document.getElementById(id); };
  var MAX_BYTES = 8 * 1024 * 1024;
  var uploadUrl = "";
  var houseNames = {};   // "ruleset:house" -> "Horde · Gold Market" (contributors.json)
  var fileText = null;   // the chosen file, ready to send
  var fileName = "";

  // Counts the items in the addon's file. WoW saves most of them as a plain list (nil for gaps), not as [id] = "...".
  function countItems(text) {
    var start = /\["items"\]\s*=\s*\{/.exec(text);
    if (!start) return 0;
    var entry = /\s*(?:--[^\n]*\s*)*(?:\[\d+\]\s*=\s*)?(nil|"(?:[^"\\]|\\.)*")\s*,?[ \t]*(?:--[^\n]*)?/y;
    var pos = start.index + start[0].length, n = 0, m;
    for (;;) {
      entry.lastIndex = pos;
      m = entry.exec(text);
      if (!m || entry.lastIndex === pos) break;
      if (m[1] !== "nil") n += 1;
      pos = entry.lastIndex;
    }
    return n;
  }
  // The file's ["sync"] = "h=1:113;p=Tailoring:300;k=MAGE" (Margin Tools 1.7.22+): who you are, the same as a code's.
  // Read here, then taken out of what's sent.
  var SYNC = /\["sync"\]\s*=\s*"([^"\\]{0,400})",?[ \t]*\r?\n?/;
  function fileSync(text) {
    var m = SYNC.exec(text || "");
    return m ? codeToFile("MARGINUP1;" + m[1]) : null;
  }

  try {
    var theme = localStorage.getItem("forever-theme");
    if (theme === "light" || theme === "graphite") document.documentElement.setAttribute("data-theme", theme);
  } catch (e) { /* ignore */ }

  // ---- the result box: a line of text, and for a success the chips of what you're synced with
  function show(kind, text, chips) {
    var box = $("result");
    box.className = "result " + kind;
    box.textContent = "";
    var t = document.createElement("div");
    t.className = "rt";
    t.textContent = text;
    box.appendChild(t);
    if (chips && chips.length) {
      var row = document.createElement("div");
      row.className = "chips";
      chips.forEach(function (c) { var s = document.createElement("span"); s.textContent = c; row.appendChild(s); });
      box.appendChild(row);
    }
    box.hidden = false;
  }
  // ---- after an upload goes in: the page dims and Margin's arrow flies into the target (the logo), a little ring
  // and sparkle on the hit, and the thank-you under it. Click, Esc or 4 seconds closes it. Reduced motion: the logo
  // as it is, no flight.
  function hitThanks(text) {
    var old = document.querySelector(".mt-hit");
    if (old && old.parentNode) old.parentNode.removeChild(old);
    var o = document.createElement("div");
    o.className = "mt-hit";
    o.setAttribute("role", "status");
    var star = function (x, y, r, cls) {
      return '<path class="mt-sp ' + cls + '" d="M' + x + ' ' + (y - r) + ' L' + (x + r * 0.28) + ' ' + (y - r * 0.28) + ' L' + (x + r) + ' ' + y +
        ' L' + (x + r * 0.28) + ' ' + (y + r * 0.28) + ' L' + x + ' ' + (y + r) + ' L' + (x - r * 0.28) + ' ' + (y + r * 0.28) + ' L' + (x - r) + ' ' + y +
        ' L' + (x - r * 0.28) + ' ' + (y - r * 0.28) + ' Z" style="transform-origin:' + x + 'px ' + y + 'px"/>';
    };
    o.innerHTML =
      '<div class="mt-hit-card"><svg class="mt-logo" viewBox="-12 -10 76 76" aria-hidden="true">' +
      '<defs><linearGradient id="mtHitGold" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f6e2a4"/>' +
      '<stop offset="0.55" stop-color="#d9b25e"/><stop offset="1" stop-color="#b8893a"/></linearGradient>' +
      '<radialGradient id="mtHitGlow" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="rgba(233,190,100,0.38)"/>' +
      '<stop offset="1" stop-color="rgba(233,190,100,0)"/></radialGradient></defs>' +
      '<circle class="mt-glow" cx="26" cy="38" r="30" fill="url(#mtHitGlow)"/>' +
      '<g class="mt-tgt"><g fill="none" stroke="url(#mtHitGold)" stroke-width="4.4">' +
      '<circle cx="26" cy="38" r="21"/><circle cx="26" cy="38" r="11.5"/></g>' +
      '<circle cx="26" cy="38" r="5" fill="url(#mtHitGold)"/></g>' +
      '<circle class="mt-ring" cx="26" cy="38" r="6" fill="none" stroke="#f3dc9a" stroke-width="1.6"/>' +
      '<g class="mt-fly"><g class="mt-quiver" fill="none" stroke="url(#mtHitGold)" stroke-linecap="round" stroke-linejoin="round">' +
      '<path d="M32.4 31.6 L50.7 13.3" stroke-width="3.6"/>' +
      '<path d="M43.3 20.7 L50.7 20.3 M43.3 20.7 L43.7 13.3 M46.9 17.1 L54.3 16.8 M46.9 17.1 L47.2 9.7" stroke-width="2.6"/>' +
      '<path d="M26.0 38.0 L36.6 34.5 L29.5 27.4 Z" fill="url(#mtHitGold)" stroke-width="1.5"/></g></g>' +
      '<g fill="#fff4c2">' + star(12, 22, 4.2, "s1") + star(42, 52, 3.4, "s2") + star(8, 50, 2.8, "s3") + star(44, 26, 2.6, "s4") + '</g>' +
      '</svg><div class="mt-hit-text"></div></div>';
    o.querySelector(".mt-hit-text").textContent = text;
    var close = function () {
      if (!o.parentNode) return;
      o.classList.add("out");
      setTimeout(function () { if (o.parentNode) o.parentNode.removeChild(o); }, 260);
      document.removeEventListener("keydown", onKey);
    };
    var onKey = function (e) { if (e.key === "Escape") close(); };
    o.addEventListener("click", close);
    document.addEventListener("keydown", onKey);
    document.body.appendChild(o);
    setTimeout(close, 4200);
  }

  var CLASS = { WARRIOR: "Warrior", PALADIN: "Paladin", HUNTER: "Hunter", ROGUE: "Rogue", PRIEST: "Priest", SHAMAN: "Shaman",
    MAGE: "Mage", WARLOCK: "Warlock", DRUID: "Druid", DEATHKNIGHT: "Death Knight" };
  function syncChips(c) {
    if (!c) return [];
    var out = [];
    if (c.house) out.push(houseNames[c.house.ruleset + ":" + c.house.house] || ("House " + c.house.house));
    Object.keys(c.skills || {}).forEach(function (k) { out.push(k + " " + c.skills[k]); });
    if (c.myClass) out.push(CLASS[c.myClass] || c.myClass);
    return out;
  }
  // Sets you up on this device. Returns the chips to show, or [] when there was nothing to set.
  function sync(c) {
    if (!c || !(c.house || c.skills || c.myClass)) return [];
    return rememberHouse(c.house, c.skills, c.myClass) ? syncChips(c) : [];
  }

  // ---- what the button will send: a code in the box, else the chosen file
  function current() {
    var c = codeToFile($("code").value);
    if (c) return { kind: "code", c: c };
    if (fileText) return { kind: "file" };
    return null;
  }
  function ready() {
    var cur = current();
    var go = $("go");
    go.disabled = !cur || !uploadUrl;
    var raw = $("code").value.trim();
    var hint = "";
    if (!uploadUrl) hint = "Uploads open soon.";
    else if (raw && !cur) hint = "That isn't a Margin Tools code. Copy it again in game with /margin upload.";
    else if (cur && cur.kind === "code") {
      var c = cur.c, bits = [];
      if (c.count) bits.push(c.count.toLocaleString() + (c.count === 1 ? " gathered spot" : " gathered spots"));
      if (c.house || c.skills) bits.push("your auction house and professions");
      if (c.legs) bits.push("route legs");
      if (c.dex) bits.push("disenchant results");
      if (c.sales) bits.push(c.sales === 1 ? "1 auction sale" : c.sales + " auction sales");
      hint = bits.length ? "This code has " + bits.join(", ") + "." : "";
    } else if (cur) hint = "";
    else hint = "Paste a code, drop your file, or choose it.";
    $("hint").textContent = hint;
  }

  // ---- the file: chosen, dropped, or remembered (Chrome and Edge)
  function useFile(file) {
    $("result").hidden = true;
    fileText = null; fileName = "";
    if (!file) { ready(); return Promise.resolve(false); }
    if (file.size > MAX_BYTES) { $("chosen").textContent = ""; show("err", "That file is too big to be a Margin Tools file."); ready(); return Promise.resolve(false); }
    return file.text().then(function (text) {
      var ok = /MarginScannerDB\s*=/.test(text);
      if (!ok) {
        $("chosen").textContent = "";
        show("err", "This doesn't look like MarginScanner.lua. It's in your account's SavedVariables folder (see Full upload below).");
      } else {
        fileText = text; fileName = file.name;
        $("code").value = "";   // the file is what goes now
        var items = countItems(text);
        $("chosen").textContent = file.name + " (" + Math.round(file.size / 1024) + " KB" + (items ? ", about " + items.toLocaleString() + " items" : "") + ") ready.";
      }
      ready();
      return ok;
    });
  }
  var canRemember = typeof window.showOpenFilePicker === "function" && typeof indexedDB !== "undefined";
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
  var remembered = null;
  function showAgain(h) {
    remembered = h;
    $("again").hidden = !h;
    $("forget").hidden = !h;
  }
  function rememberHandle(h) {
    if (!h) return;
    store("readwrite", function (st) { return st.put(h, "scan"); }).then(function () { showAgain(h); }).catch(function () { /* ignore */ });
  }
  function pickFile() {
    if (!canRemember) { $("file").click(); return; }
    window.showOpenFilePicker({ types: [{ description: "MarginScanner.lua", accept: { "text/plain": [".lua"] } }] })
      .then(function (hs) {
        var h = hs && hs[0];
        if (!h) return;
        return h.getFile().then(function (f) { return useFile(f).then(function (ok) { if (ok) rememberHandle(h); }); });
      })
      .catch(function () { /* cancelled */ });
  }
  $("choose").addEventListener("click", pickFile);
  $("file").addEventListener("change", function () { useFile(this.files && this.files[0]); });
  var drop = $("drop");
  ["dragenter", "dragover"].forEach(function (ev) {
    drop.addEventListener(ev, function (e) { e.preventDefault(); drop.classList.add("over"); });
  });
  ["dragleave", "drop"].forEach(function (ev) {
    drop.addEventListener(ev, function (e) { e.preventDefault(); drop.classList.remove("over"); });
  });
  drop.addEventListener("drop", function (e) {
    var item = e.dataTransfer && e.dataTransfer.items && e.dataTransfer.items[0];
    var handle = canRemember && item && typeof item.getAsFileSystemHandle === "function" ? item.getAsFileSystemHandle() : null;
    useFile(e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0]).then(function (ok) {
      if (ok && handle) handle.then(function (h) { if (h && h.kind === "file") rememberHandle(h); }).catch(function () { /* ignore */ });
    });
  });

  try { $("name").value = localStorage.getItem("margin-contributor") || ""; } catch (e) { /* ignore */ }
  $("copyPath").addEventListener("click", function () {
    var btn = this;
    // Copies the Account folder: paste it into File Explorer's address bar, then open your account folder.
    var folder = $("filePath").textContent.split("YOUR ACCOUNT")[0];
    var done = function (msg) { btn.textContent = msg; setTimeout(function () { btn.textContent = "Copy folder path"; }, 2000); };
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(folder).then(function () { done("Copied!"); }, function () { done("Copy failed"); });
    else done("Copy not supported");
  });

  // ---- sending
  function post(text) {
    var name = $("name").value.trim().slice(0, 24);
    try { localStorage.setItem("margin-contributor", name); } catch (e) { /* ignore */ }
    return fetch(uploadUrl + "/upload", { method: "POST", headers: { "Content-Type": "text/plain", "X-Contributor": name }, body: text })
      .then(function (r) { return r.json().catch(function () { return { ok: false, error: "Unexpected answer (HTTP " + r.status + ")." }; }); })
      .then(function (res) { res.name = name; return res; });
  }
  function received(res) {
    var got = [];
    if (res.items) got.push(Number(res.items).toLocaleString() + " items");
    if (res.skills) got.push(Number(res.skills).toLocaleString() + " recipe skill levels");
    if (res.nodes) got.push(Number(res.nodes).toLocaleString() + " gathered spots");
    if (res.runs) got.push(Number(res.runs).toLocaleString() + " dungeon runs");
    return got;
  }
  function upload() {
    var cur = current();
    if (!cur || !uploadUrl) return;
    var go = $("go");
    var c = cur.kind === "code" ? cur.c : fileSync(fileText);
    var chips = sync(c);
    var synced = chips.length ? " You're synced." : "";
    var text = cur.kind === "code" ? cur.c.text : fileText.replace(SYNC, "");
    if (!text) {   // a code with only who you are: nothing to send
      show("ok", chips.length ? "You're synced." : "Saved.", chips);
      $("code").value = ""; ready(); syncedHeader();
      return;
    }
    go.disabled = true;
    show("wait", "Uploading...");
    post(text).then(function (res) {
      if (res.ok) {
        var got = received(res);
        var thanks = "Uploaded" + (res.name && !res.nameRejected ? ", thanks " + res.name : "") + "." + synced;
        show("ok", res.message || thanks, chips.concat(got));
        hitThanks("Thanks for helping keep Margin accurate!");
        if (res.nameRejected) $("result").appendChild(document.createTextNode(" That name can't be shown on the contributors list, so it was left off. Your upload still counts."));
        if (cur.kind === "code") $("code").value = "";
      } else {
        show("err", (res.error || "The upload didn't work. Please try again later.") + (synced ? " You're still synced on this device." : ""), chips);
      }
    }).catch(function () {
      show("err", "Couldn't reach the upload service. Check your connection and try again." + (synced ? " You're still synced on this device." : ""), chips);
    }).then(function () { ready(); syncedHeader(); });
  }
  $("go").addEventListener("click", upload);
  // the page's own header: Synced, once you are
  function syncedHeader() {
    var s = {};
    try { s = JSON.parse(localStorage.getItem("forever-settings") || "{}") || {}; } catch (e) { /* ignore */ }
    var chip = $("syncedChip");
    if (chip) chip.hidden = !s.syncedAt;
  }
  syncedHeader();

  // ---- Codes from the game (/margin upload): MARGINUP1;n=map,x,y,item,time/map,x,y,item,time/...
  // Turned into the same kind of file the addon saves (just the gathered spots), so the upload service and the
  // hourly update read it like any other upload.
  var NODE = /^(\d{1,6}),(\d{1,3}(?:\.\d)?),(\d{1,3}(?:\.\d)?),(\d{1,8}),(\d{9,11})$/;
  function codeToFile(code) {
    code = String(code || "").replace(/[\r\n\t]+/g, "").trim();   // keep spaces: "First Aid"
    var m = /^MARGINUP1;(.*)$/i.exec(code);
    if (!m) return null;
    var nodes = [], house = null, skills = null, errors = [], legs = [], dex = [], myClass = null, usage = null, sales = [];
    m[1].split(";").forEach(function (part) {
      var kv = /^([a-z]+)=(.*)$/i.exec(part);
      if (kv && kv[1].toLowerCase() === "n") {
        kv[2].split("/").forEach(function (n) { if (NODE.test(n) && nodes.length < 5000) nodes.push(n); });
      }
      // h=1:113: the auction house Margin Tools recognised in game (ruleset:house)
      var h = kv && kv[1].toLowerCase() === "h" && /^(\d{1,3}):(\d{1,6})$/.exec(kv[2]);
      if (h) house = { ruleset: h[1], house: h[2] };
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
      // k=MAGE: your class (shown as the coloured initial in the site's header; stays on this device)
      if (kv && kv[1].toLowerCase() === "k" && /^[A-Z]{4,12}$/.test(kv[2])) myClass = kv[2];
      // p=Tailoring:175,Enchanting:120: your crafting professions and skill levels
      if (kv && kv[1].toLowerCase() === "p") {
        kv[2].split(",").forEach(function (x) {
          var pm = /^([A-Za-z][A-Za-z ]{1,30}):(\d{1,3})$/.exec(x);
          if (pm) { skills = skills || {}; skills[pm[1]] = Math.min(450, parseInt(pm[2], 10)); }
        });
      }
    });
    if (!nodes.length && !house && !skills && !errors.length && !legs.length && !dex.length && !usage && !sales.length) return null;
    var send = nodes.length || errors.length || legs.length || dex.length || usage || sales.length;
    return { count: nodes.length, errors: errors.length, legs: legs.length, dex: dex.length, usage: usage, sales: sales.length, house: house, skills: skills, myClass: myClass, text: !send ? null : "MarginScannerDB = {\n[\"fromCode\"] = 1,\n" +
      (sales.length ? "[\"sales\"] = {\n" + sales.map(function (x) { return "\"" + x + "\",\n"; }).join("") + "},\n" : "") +
      (usage ? "[\"usage\"] = \"" + usage + "\",\n" : "") +
      (dex.length ? "[\"disenchant\"] = {\n" + dex.map(function (m) { return "[\"d:" + m[1] + "\"] = \"" + m[2] + ";" + m[3] + "\",\n"; }).join("") + "},\n" : "") +
      (errors.length ? "[\"errors\"] = {\n" + errors.map(function (e) { return "\"" + e + "\",\n"; }).join("") + "},\n" : "") +
      "[\"gold\"] = {\n" +
      (legs.length ? "[\"legs\"] = {\n" + legs.map(function (l) { return "[\"" + l[0] + "\"] = \"" + l[1] + "\",\n"; }).join("") + "},\n" : "") +

      "[\"nodes\"] = {\n" +
      nodes.map(function (n) { return "\"" + n + "\",\n"; }).join("") + "},\n},\n}\n" };
  }
  // The code's house becomes your auction house on margintools.app too (the same setting the site's picker saves).
  function rememberHouse(h, skills, myClass) {
    try { localStorage.setItem("margin-used-code", "1"); } catch (e) { /* ignore */ }   // they use Margin Tools: no addon nudge on the site
    if (!h && !skills) return false;
    try {
      var s = JSON.parse(localStorage.getItem("forever-settings") || "{}") || {};
      if (skills) s.mySkills = Object.assign(s.mySkills || {}, skills);
      s.syncedAt = Date.now();   // the header's "Synced" (here and on the main page)
      if (myClass) s.myClass = myClass;
      if (!h) { localStorage.setItem("forever-settings", JSON.stringify(s)); return true; }
      s.houses = s.houses || {}; s.confirmed = s.confirmed || {};
      s.houses[h.ruleset] = h.house;
      s.confirmed[h.ruleset] = true;
      if (s.ruleset === undefined) s.ruleset = parseInt(h.ruleset, 10);
      localStorage.setItem("forever-settings", JSON.stringify(s));
      return true;
    } catch (e) { return false; }
  }
  function codeReady() { ready(); }   // (the end of the code reader: tests read up to here)

  // A pasted code sends itself after a moment (with a Cancel), so pasting is the whole job.
  var autoTimer = null;
  function cancelAuto() {
    if (!autoTimer) return;
    clearTimeout(autoTimer); autoTimer = null;
    ready();
  }
  function autoSend() {
    var cur = current();
    if (!cur || cur.kind !== "code" || !uploadUrl) return;
    var hint = $("hint");
    hint.textContent = "Uploading in a moment... ";
    var stop = document.createElement("button");
    stop.type = "button"; stop.className = "linkbtn"; stop.textContent = "Cancel";
    stop.addEventListener("click", cancelAuto);
    hint.appendChild(stop);
    autoTimer = setTimeout(function () { autoTimer = null; upload(); }, 1800);
  }
  $("code").addEventListener("input", function () {
    cancelAuto();
    if ($("code").value.trim()) { fileText = null; $("chosen").textContent = ""; }
    ready();
  });
  $("code").addEventListener("paste", function () { setTimeout(function () { ready(); autoSend(); }, 0); });
  // Phones: one tap pastes, no long-press.
  if (navigator.clipboard && navigator.clipboard.readText) {
    var pb = $("pasteCode");
    $("pasteWrap").hidden = false;
    pb.addEventListener("click", function () {
      navigator.clipboard.readText().then(function (t) {
        $("code").value = (t || "").trim(); fileText = null; $("chosen").textContent = ""; ready(); autoSend();
      }, function () { $("code").focus(); });
    });
  }

  // ---- Upload again: the remembered file, read fresh and sent in one click
  if (canRemember) {
    store("readonly", function (st) { return st.get("scan"); }).then(function (h) {
      if (!h) return;
      showAgain(h);
      $("fullUpload").open = false;   // the full upload steps fold away once the file is remembered
    }).catch(function () { /* ignore */ });
  }
  $("again").addEventListener("click", function () {
    var h = remembered;
    if (!h) return;
    var perm = h.queryPermission ? h.queryPermission({ mode: "read" }) : Promise.resolve("granted");
    perm.then(function (p) { return p === "granted" ? p : h.requestPermission({ mode: "read" }); })
      .then(function (p) {
        if (p !== "granted") { show("err", "Your browser didn't allow reading the file. Choose it again instead."); return; }
        return h.getFile().then(useFile).then(function (ok) { if (ok) upload(); });
      })
      .catch(function () { show("err", "That file can't be found any more (moved or deleted?). Choose it again."); });
  });
  $("forget").addEventListener("click", function () {
    store("readwrite", function (st) { return st.delete("scan"); }).catch(function () { /* ignore */ });
    showAgain(null);
  });

  // contributors.json is tiny (written each hour next to data.json); data.json is the fallback until it exists.
  fetch("contributors.json", { cache: "no-cache" })
    .then(function (r) { if (!r.ok) throw new Error("none"); return r.json(); })
    .catch(function () { return fetch("data.json", { cache: "no-cache" }).then(function (r) { return r.json(); }); })
    .then(function (data) {
      uploadUrl = String(data.upload_url || "").replace(/\/+$/, "");
      houseNames = data.houses && !Array.isArray(data.houses) ? data.houses : {};
      var c = data.contributors || {};
      var players = c.players || 0;
      $("contribLine").textContent = players
        ? players.toLocaleString() + (players === 1 ? " player has" : " players have") + " uploaded so far. Thank you!"
        : "No uploads yet. Yours could be the first!";
      var box = $("contribNames");
      (c.names || []).forEach(function (n) { var s = document.createElement("span"); s.textContent = n; box.appendChild(s); });
      ready();
    })
    .catch(function () { $("contribLine").textContent = "Couldn't load the contributors list right now."; ready(); });
  ready();
})();
