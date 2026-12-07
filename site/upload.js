// Margin - upload page. Sends a MarginScanner.lua file to the upload service named in data.json (upload_url).
(function () {
  "use strict";
  var $ = function (id) { return document.getElementById(id); };
  var MAX_BYTES = 8 * 1024 * 1024;
  var uploadUrl = "";
  var fileText = null;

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


  try {
    var theme = localStorage.getItem("forever-theme");
    if (theme === "light" || theme === "graphite") document.documentElement.setAttribute("data-theme", theme);
  } catch (e) { /* ignore */ }

  function show(kind, text, where) {
    var box = $(where || "result");
    box.className = "result " + kind;
    box.textContent = text;
    box.hidden = false;
  }
  function ready() {
    var ok = !!fileText && !!uploadUrl;
    $("send").disabled = !ok;
    $("sendHint").textContent = !uploadUrl ? "Uploads open soon." : (fileText ? "" : "Choose your file first.");
  }

  // Reads a chosen file. Resolves true when it's a Margin Tools file.
  function useFile(file, where) {
    $("result").hidden = true;
    fileText = null;
    if (!file) { ready(); return Promise.resolve(false); }
    if (file.size > MAX_BYTES) { $("chosen").textContent = ""; show("err", "That file is too big to be a Margin Tools file.", where); ready(); return Promise.resolve(false); }
    return file.text().then(function (text) {
      var ok = /MarginScannerDB\s*=/.test(text);
      if (!ok) {
        $("chosen").textContent = "";
        show("err", "This doesn't look like MarginScanner.lua. It should be in your account's SavedVariables folder.", where);
      } else {
        fileText = text;
        var items = countItems(text);
        $("chosen").textContent = file.name + " (" + Math.round(file.size / 1024) + " KB, about " + items.toLocaleString() + " items)";
      }
      ready();
      return ok;
    });
  }

  // ---- Remember the file (Chrome and Edge): its handle is kept in this browser, so next time "Upload again"
  // reads the file fresh with one click. Nothing leaves the browser until you press a button.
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
  function rememberHandle(h) {
    if (!h) return;
    store("readwrite", function (st) { return st.put(h, "scan"); }).then(function () {
      $("rememberNote").hidden = false;
      $("againCard").hidden = false;
      $("quick").classList.add("two");
    }).catch(function () { /* ignore */ });
  }
  function rememberedHandle() {
    if (!canRemember) return Promise.resolve(null);
    return store("readonly", function (st) { return st.get("scan"); }).catch(function () { return null; });
  }
  function pickFile() {
    window.showOpenFilePicker({ types: [{ description: "MarginScanner.lua", accept: { "text/plain": [".lua"] } }] })
      .then(function (hs) {
        var h = hs && hs[0];
        if (!h) return;
        return h.getFile().then(function (f) { return useFile(f).then(function (ok) { if (ok) rememberHandle(h); }); });
      })
      .catch(function () { /* cancelled */ });
  }

  $("file").addEventListener("change", function () { useFile(this.files && this.files[0]); });
  var drop = $("drop");
  if (canRemember) {
    drop.addEventListener("click", function (e) { e.preventDefault(); pickFile(); });
    drop.addEventListener("keydown", function (e) { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); pickFile(); } });
  }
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

  // Sends a file's text (or a code turned into one). where: which result box to use.
  function sendText(text, where, button) {
    if (!text || !uploadUrl) return Promise.resolve();
    var name = $("name").value.trim().slice(0, 24);
    try { localStorage.setItem("margin-contributor", name); } catch (e) { /* ignore */ }
    button.disabled = true;
    show("wait", "Uploading...", where);
    return fetch(uploadUrl + "/upload", { method: "POST", headers: { "Content-Type": "text/plain", "X-Contributor": name }, body: text })
      .then(function (r) { return r.json().catch(function () { return { ok: false, error: "Unexpected answer (HTTP " + r.status + ")." }; }); })
      .then(function (res) {
        if (res.ok) {
          var credited = name && !res.nameRejected;
          var got = [];
          if (res.items) got.push(Number(res.items).toLocaleString() + " items");
          if (res.skills) got.push(Number(res.skills).toLocaleString() + " recipe skill levels");
          if (res.nodes) got.push(Number(res.nodes).toLocaleString() + " gathered node positions");
          if (res.runs) got.push(Number(res.runs).toLocaleString() + " dungeon runs");
          show("ok", res.message || ("Thanks" + (credited ? ", " + name : "") + "! " + (got.length ? got.join(", ") : "Your file was") +
            " received. They'll be checked and used in the next hourly update." +
            (res.nameRejected ? " Your scan counts, but that name can't be shown on the contributors list, so it was left off. You can use a different name next time." : "")), where);
        } else {
          show("err", res.error || "The upload didn't work. Please try again later.", where);
        }
      })
      .catch(function () { show("err", "Couldn't reach the upload service. Check your connection and try again.", where); })
      .then(function () { button.disabled = false; ready(); codeReady(); });
  }
  $("send").addEventListener("click", function () { sendText(fileText, "result", $("send")); });

  // ---- Codes from the game (/margin upload): MARGINUP1;n=map,x,y,item,time/map,x,y,item,time/...
  // Turned into the same kind of file the addon saves (just the gathered spots), so the upload service and the
  // hourly update read it like any other upload.
  var NODE = /^(\d{1,6}),(\d{1,3}(?:\.\d)?),(\d{1,3}(?:\.\d)?),(\d{1,8}),(\d{9,11})$/;
  function codeToFile(code) {
    code = String(code || "").replace(/[\r\n\t]+/g, "").trim();   // keep spaces: "First Aid"
    var m = /^MARGINUP1;(.*)$/i.exec(code);
    if (!m) return null;
    var nodes = [], house = null, skills = null, errors = [], legs = [], dex = [], myClass = null;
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
    if (!nodes.length && !house && !skills && !errors.length && !legs.length && !dex.length) return null;
    var send = nodes.length || errors.length || legs.length || dex.length;
    return { count: nodes.length, errors: errors.length, legs: legs.length, dex: dex.length, house: house, skills: skills, myClass: myClass, text: !send ? null : "MarginScannerDB = {\n[\"fromCode\"] = 1,\n" +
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
      if (skills) { s.mySkills = Object.assign(s.mySkills || {}, skills); s.syncedAt = Date.now(); }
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
  function codeReady() {
    var c = codeToFile($("code").value);
    $("sendCode").disabled = !c || !uploadUrl;
    $("codeHint").textContent = !$("code").value.trim() ? "" : (c ? (c.count ? c.count.toLocaleString() + (c.count === 1 ? " gathered spot" : " gathered spots") : "No new gathered spots") +
      (c.house ? ", your auction house" : "") + (c.skills ? ", your professions" : "") + (c.legs ? ", your route legs" : "") + (c.dex ? ", your disenchant results" : "") + " in this code." :
      "That isn't a Margin Tools upload code. Copy it again in game with /margin upload.");
  }
  $("code").addEventListener("input", function () { cancelAuto(); codeReady(); });
  // A pasted code sends itself after a moment (with a Cancel), so pasting is the whole job.
  var autoTimer = null;
  function cancelAuto() {
    if (!autoTimer) return;
    clearTimeout(autoTimer); autoTimer = null;
    codeReady();
  }
  function autoSend() {
    if (!codeToFile($("code").value) || !uploadUrl) return;
    var hint = $("codeHint");
    hint.textContent = "Sending in a moment... ";
    var stop = document.createElement("button");
    stop.type = "button"; stop.className = "linkbtn"; stop.textContent = "Cancel";
    stop.addEventListener("click", cancelAuto);
    hint.appendChild(stop);
    autoTimer = setTimeout(function () { autoTimer = null; $("sendCode").click(); }, 1800);
  }
  $("code").addEventListener("paste", function () { setTimeout(function () { codeReady(); autoSend(); }, 0); });
  // Phones: one tap pastes, no long-press.
  if (navigator.clipboard && navigator.clipboard.readText) {
    var pb = $("pasteCode");
    if (pb) {
      pb.hidden = false;
      pb.addEventListener("click", function () {
        navigator.clipboard.readText().then(function (t) {
          $("code").value = (t || "").trim(); codeReady(); autoSend();
        }, function () { $("code").focus(); });
      });
    }
  }
  $("sendCode").addEventListener("click", function () {
    var c = codeToFile($("code").value);
    if (!c) return;
    var houseNote = rememberHouse(c.house, c.skills, c.myClass) ? " margintools.app now uses your " +
      [c.house ? "auction house" : "", c.skills ? "professions and skill levels" : ""].filter(Boolean).join(" and ") + "." : "";
    if (!c.text) {   // only a house, nothing to upload
      show("ok", "Saved." + houseNote, "quickResult");
      $("code").value = ""; codeReady();
      return;
    }
    sendText(c.text, "quickResult", $("sendCode")).then(function () {
      var box = $("quickResult");
      if (houseNote && /\bok\b/.test(box.className)) box.textContent += houseNote;
      $("code").value = ""; codeReady();
    });
  });

  // ---- Upload again: the remembered file, read fresh and sent in one click.
  rememberedHandle().then(function (h) {
    if (!h) return;
    $("fullUpload").open = false;   // the full upload steps fold away once the file is remembered
    $("againCard").hidden = false;
    $("quick").classList.add("two");
    $("again").addEventListener("click", function () {
      var btn = this;
      var perm = h.queryPermission ? h.queryPermission({ mode: "read" }) : Promise.resolve("granted");
      perm.then(function (p) { return p === "granted" ? p : h.requestPermission({ mode: "read" }); })
        .then(function (p) {
          if (p !== "granted") { show("err", "Your browser didn't allow reading the file. Use the upload box below instead.", "quickResult"); return; }
          return h.getFile().then(function (f) { return useFile(f, "quickResult"); }).then(function (ok) {
            if (ok) return sendText(fileText, "quickResult", btn);
          });
        })
        .catch(function () { show("err", "That file can't be found any more (moved or deleted?). Choose it again in the upload box below.", "quickResult"); });
    });
    $("forget").addEventListener("click", function () {
      store("readwrite", function (st) { return st.delete("scan"); }).catch(function () { /* ignore */ });
      $("againCard").hidden = true;
      $("quick").classList.remove("two");
    });
  });

  // contributors.json is tiny (written each hour next to data.json); data.json is the fallback until it exists.
  fetch("contributors.json", { cache: "no-cache" })
    .then(function (r) { if (!r.ok) throw new Error("none"); return r.json(); })
    .catch(function () { return fetch("data.json", { cache: "no-cache" }).then(function (r) { return r.json(); }); })
    .then(function (data) {
      uploadUrl = String(data.upload_url || "").replace(/\/+$/, "");
      var c = data.contributors || {};
      var players = c.players || 0;
      $("contribLine").textContent = players
        ? players.toLocaleString() + (players === 1 ? " player has" : " players have") + " uploaded scans so far. Thank you!"
        : "No uploads yet. Yours could be the first!";
      var box = $("contribNames");
      (c.names || []).forEach(function (n) { var s = document.createElement("span"); s.textContent = n; box.appendChild(s); });
      ready();
      codeReady();
    })
    .catch(function () { $("contribLine").textContent = "Couldn't load the contributors list right now."; ready(); });
})();
