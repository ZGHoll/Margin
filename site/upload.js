// Margin - Upload page. One box takes a pasted code (/margin upload) or the MarginScanner.lua file, one button sends
// it to the upload service named in contributors.json (upload_url). Either way you're synced: your auction house,
// professions and class are set on this device (they stay here: the server never gets them).
(function () {
  "use strict";
  var $ = function (id) { return document.getElementById(id); };
  var MAX_BYTES = 8 * 1024 * 1024;
  var uploadUrl = "";
  var houseNames = {};   // "ruleset:house" -> "Horde · PvP" (contributors.json)
  var fileText = null;   // the chosen file, ready to send
  var fileName = "";

  // Counts the items in the addon's file. WoW saves most of them as a plain list (nil for gaps), not as [id] = "...".
  // Dungeon runs have an ["items"] table each too (their loot, [id] = count): the one with item rows is the scan.
  function countItems(text) {
    var find = /\["items"\]\s*=\s*\{/g, start, most = 0;
    while ((start = find.exec(text))) most = Math.max(most, countAt(text, find.lastIndex));
    return most;
  }
  function countAt(text, pos) {
    var entry = /\s*(?:--[^\n]*\s*)*(?:\[\d+\]\s*=\s*)?(nil|"(?:[^"\\]|\\.)*")\s*,?[ \t]*(?:--[^\n]*)?/y;
    var n = 0, m;
    for (;;) {
      entry.lastIndex = pos;
      m = entry.exec(text);
      if (!m || entry.lastIndex === pos) break;
      if (m[1] !== "nil") n += 1;
      pos = entry.lastIndex;
    }
    return n;
  }
  // The code reader, the file's ["sync"] line and trimming the file live in sync.js (shared with the main page).
  var S = window.MarginSync;
  var codeToFile = S.codeToFile, rememberHouse = S.rememberHouse, fileSync = S.fileSync;
  var fileTime = 0;      // when WoW saved the chosen file (so auto sync doesn't send that save again)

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
    if (c.house) {
      var hn = houseNames[c.house.ruleset + ":" + c.house.house] || ("House " + c.house.house);
      out.push(c.house.side === "eu" ? hn.replace(/^(.* \u00b7 )?/, "$1EU ") : hn);
    }
    Object.keys(c.skills || {}).forEach(function (k) { out.push(k + " " + c.skills[k]); });
    if (c.myClass) out.push(CLASS[c.myClass] || c.myClass);
    if (c.level) out.push("Level " + c.level);
    return out;
  }
  // Sets you up on this device. Returns the chips to show, or [] when there was nothing to set.
  function sync(c) {
    if (!c || !(c.house || c.skills || c.myClass)) return [];
    return rememberHouse(c.house, c.skills, c.myClass, c.level) ? syncChips(c) : [];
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
      if (c.skins) bits.push(c.skins === 1 ? "1 skin" : c.skins.toLocaleString() + " skins");
      if (c.house || c.skills) bits.push("your auction house and professions");
      if (c.legs) bits.push("route legs");
      if (c.dex) bits.push("disenchant results");
      if (c.sales) bits.push(c.sales === 1 ? "1 auction sale" : c.sales + " auction sales");
      if (c.runs) bits.push(c.runs === 1 ? "1 dungeon run" : c.runs + " dungeon runs");
      hint = bits.length ? "This code has " + bits.join(", ") + "." : "";
    } else if (cur) hint = "";
    else hint = S.phone ? "Paste your code." : "Paste a code, drop your file, or choose it.";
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
        fileText = text; fileName = file.name; fileTime = file.lastModified || 0;
        if (S.rememberRuns) S.rememberRuns(text);
        $("code").value = "";   // the file is what goes now
        var items = countItems(text);
        $("chosen").textContent = file.name + " (" + Math.round(file.size / 1024) + " KB" + (items ? ", about " + items.toLocaleString() + " items" : "") + ") ready.";
      }
      ready();
      return ok;
    });
  }
  var canRemember = S.canRemember, store = S.store;
  if (S.phone) {   // no WoW folder on a phone: codes only
    $("phoneCard").hidden = false;
    $("lead").textContent = "Paste your Margin Tools code. Margin sets your auction house, professions and class automatically, and what you send keeps routes, prices and skill levels accurate for every WoW Forever player.";
    $("code").placeholder = "Paste your code here (from /margin upload)";
    $("chooseWrap").hidden = true;
    $("pasteDot").hidden = true;
  }
  var remembered = null, ownLine = $("autoOn").innerHTML;
  function showAgain(h) {
    var app = S.app();   // this browser is kept up to date by the Windows app: nothing to set up here
    remembered = h;
    $("again").hidden = !h;
    $("forget").hidden = !h && !app;
    $("autoOn").hidden = !h && !app;
    if (app && !h) $("autoOn").textContent = "The Windows app keeps this browser up to date (last synced " + S.when(app.sent) + ").";
    else $("autoOn").innerHTML = ownLine;
    $("autoCard").hidden = !canRemember || !!h || !!app;
  }
  if (S.app()) showAgain(null);
  window.addEventListener("margin:synced", function () { showAgain(remembered); syncedHeader(); });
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
  // Copies the Account folder: paste it into File Explorer's address bar (or the file picker's), then open your
  // account folder, then SavedVariables.
  function copyFolder(btn, label) {
    var folder = $("filePath").textContent.split("YOUR ACCOUNT")[0];
    var done = function (msg) { btn.textContent = msg; setTimeout(function () { btn.textContent = label; }, 2000); };
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(folder).then(function () { done("Copied!"); }, function () { done("Copy failed"); });
    else done("Copy not supported");
  }
  $("copyPath").addEventListener("click", function () { copyFolder(this, "Copy folder path"); });

  // ---- sending
  function post(text) {
    var name = $("name").value.trim().slice(0, 24);
    try { localStorage.setItem("margin-contributor", name); } catch (e) { /* ignore */ }
    return fetch(uploadUrl + "/upload", { method: "POST", headers: { "Content-Type": "text/plain", "X-Contributor": encodeURIComponent(name || "") }, body: text })
      .then(function (r) { return r.json().catch(function () { return { ok: false, error: "Unexpected answer (HTTP " + r.status + ")." }; }); })
      .then(function (res) { res.name = name; return res; });
  }
  function received(res) {
    var got = [];
    if (res.items) got.push(Number(res.items).toLocaleString() + " items");
    if (res.skills) got.push(Number(res.skills).toLocaleString() + " recipe skill levels");
    if (res.nodes) got.push(Number(res.nodes).toLocaleString() + " gathered spots");
    if (res.skins) got.push(Number(res.skins).toLocaleString() + (res.skins === 1 ? " skin" : " skins"));
    if (res.runs) got.push(Number(res.runs).toLocaleString() + " dungeon runs");
    return got;
  }
  var sending = false;
  function upload() {
    if (autoTimer) { clearTimeout(autoTimer); autoTimer = null; }   // Upload clicked during the countdown: one upload
    if (sending) return;
    var cur = current();
    if (!cur || !uploadUrl) return;
    var go = $("go");
    var c = cur.kind === "code" ? cur.c : fileSync(fileText);
    var chips = sync(c);
    var synced = chips.length ? " You're synced." : "";
    var text = cur.kind === "code" ? cur.c.text : S.trimFile(fileText);   // only what Margin reads: no ledger
    if (!text) {   // a code with only who you are: nothing to send
      show("ok", chips.length ? "You're synced." : "Saved.", chips);
      $("code").value = ""; ready(); syncedHeader();
      return;
    }
    go.disabled = true;
    sending = true;
    show("wait", "Uploading...");
    post(text).then(function (res) {
      if (res.ok) {
        var got = received(res);
        var thanks = "Uploaded" + (res.name && !res.nameRejected ? ", thanks " + res.name : "") + "." + synced;
        show("ok", res.message || thanks, chips.concat(got));
        hitThanks("Thanks for helping keep Margin accurate!");
        if (res.nameRejected) $("result").appendChild(document.createTextNode(" That name can't be shown on the contributors list, so it was left off. Your upload still counts."));
        if (cur.kind === "code") $("code").value = "";
        else if (fileTime && remembered) S.markSent(fileTime);
      } else {
        show("err", (res.error || "The upload didn't work. Please try again later.") + (synced ? " You're still synced on this device." : ""), chips);
      }
    }).catch(function () {
      show("err", "Couldn't reach the upload service. Check your connection and try again." + (synced ? " You're still synced on this device." : ""), chips);
    }).then(function () { sending = false; ready(); syncedHeader(); });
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


  // A pasted code sends itself after a moment (with a Cancel), so pasting is the whole job.
  var autoTimer = null;
  function cancelAuto() {
    if (!autoTimer) return;
    clearTimeout(autoTimer); autoTimer = null;
    ready();
  }
  function autoSend() {
    if (autoTimer) { clearTimeout(autoTimer); autoTimer = null; }   // (a second paste: one upload, not two)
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

  // ---- Auto sync (Chrome and Edge): with a file remembered, Sync now and Stop syncing; without one, the setup card
  if (canRemember) {
    store("readonly", function (st) { return st.get("scan"); }).then(function (h) {
      if (!h) { showAgain(null); return; }
      showAgain(h);
      $("fullUpload").open = false;   // the full upload steps fold away once the file is remembered
    }).catch(function () { /* ignore */ });
  }
  // Sync now: the remembered file, read fresh (the browser may ask once) and sent even within the hour.
  function syncNow() {
    show("wait", "Syncing...");
    return S.check({ force: true }).then(function (r) {
      var chips = r.c ? syncChips(r.c) : [];
      if (r.s === "need" || r.s === "denied") { show("err", "Your browser didn't allow reading the file. Click Sync now again and choose Allow, or choose the file again."); return; }
      if (r.s === "lost" || r.s === "off") { show("err", "That file can't be found any more (moved or deleted?). Choose it again."); showAgain(null); $("autoCard").hidden = !canRemember; return; }
      if (r.s === "busy") { show("wait", "Already reading your file. One moment, then click Sync now again if nothing shows."); return; }
      if (r.s === "retry") { show("err", "WoW is writing the file right now. Click Sync now again in a moment (it also tries by itself)."); return; }
      if (r.s !== "synced") { $("result").hidden = true; return; }
      var res = r.res;
      if (r.noUrl) { show("err", "Couldn't reach margintools.app to send it. Check your connection; it tries again by itself.", chips); return; }
      if (!res) { show("ok", "You're synced. Nothing new to send since WoW saved it (" + S.when(r.at) + ").", chips); return; }
      if (res.ok) {
        var got = received(res);
        show("ok", res.message || ("Synced and uploaded" + (res.name && !res.nameRejected ? ", thanks " + res.name : "") + "."), chips.concat(got));
        if (!res.duplicate) hitThanks("Thanks for helping keep Margin accurate!");
      } else {
        show("err", (res.error || "The upload didn't go through. It tries again by itself later.") + (chips.length ? " You're still synced on this device." : ""), chips);
      }
    }).then(function () { syncedHeader(); });
  }
  $("again").addEventListener("click", syncNow);
  $("forget").addEventListener("click", function () {
    store("readwrite", function (st) { return st.delete("scan"); }).catch(function () { /* ignore */ });
    S.forget();
    S.forgetApp();
    showAgain(null);
    $("result").hidden = true;
  });
  // The setup card (Chrome and Edge, until a file is chosen): choose it once, then it syncs by itself.
  $("autoChoose").addEventListener("click", function () {
    window.showOpenFilePicker({ types: [{ description: "MarginScanner.lua", accept: { "text/plain": [".lua"] } }] })
      .then(function (hs) {
        var h = hs && hs[0];
        if (!h) return;
        return h.getFile().then(function (f) { return f.text(); }).then(function (text) {
          if (!/MarginScannerDB\s*=/.test(text)) { show("err", "That isn't MarginScanner.lua. It's in your account's SavedVariables folder (Copy folder path helps)."); return; }
          return store("readwrite", function (st) { return st.put(h, "scan"); }).then(function () {
            showAgain(h);
            $("fullUpload").open = false;
            return syncNow();
          });
        });
      })
      .catch(function () { /* cancelled */ });
  });
  $("autoCopy").addEventListener("click", function () { copyFolder(this, "Copy folder path"); });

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
