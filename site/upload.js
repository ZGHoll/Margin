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
    if (theme === "light") document.documentElement.setAttribute("data-theme", "light");
  } catch (e) { /* ignore */ }

  function show(kind, text) {
    var box = $("result");
    box.className = "result " + kind;
    box.textContent = text;
    box.hidden = false;
  }
  function ready() {
    var ok = !!fileText && !!uploadUrl;
    $("send").disabled = !ok;
    $("sendHint").textContent = !uploadUrl ? "Uploads open soon." : (fileText ? "" : "Choose your file first.");
  }

  function useFile(file) {
    $("result").hidden = true;
    fileText = null;
    if (!file) { ready(); return; }
    if (file.size > MAX_BYTES) { $("chosen").textContent = ""; show("err", "That file is too big to be a Margin Tools file."); ready(); return; }
    file.text().then(function (text) {
      if (!/MarginScannerDB\s*=/.test(text)) {
        $("chosen").textContent = "";
        show("err", "This doesn't look like MarginScanner.lua. It should be in your account's SavedVariables folder.");
      } else {
        fileText = text;
        var items = countItems(text);
        $("chosen").textContent = file.name + " (" + Math.round(file.size / 1024) + " KB, about " + items.toLocaleString() + " items)";
      }
      ready();
    });
  }

  $("file").addEventListener("change", function () { useFile(this.files && this.files[0]); });
  var drop = $("drop");
  ["dragenter", "dragover"].forEach(function (ev) {
    drop.addEventListener(ev, function (e) { e.preventDefault(); drop.classList.add("over"); });
  });
  ["dragleave", "drop"].forEach(function (ev) {
    drop.addEventListener(ev, function (e) { e.preventDefault(); drop.classList.remove("over"); });
  });
  drop.addEventListener("drop", function (e) { useFile(e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0]); });

  try { $("name").value = localStorage.getItem("margin-contributor") || ""; } catch (e) { /* ignore */ }

  $("copyPath").addEventListener("click", function () {
    var btn = this;
    // Copies the Account folder: paste it into File Explorer's address bar, then open your account folder.
    var folder = $("filePath").textContent.split("YOUR ACCOUNT")[0];
    var done = function (msg) { btn.textContent = msg; setTimeout(function () { btn.textContent = "Copy folder path"; }, 2000); };
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(folder).then(function () { done("Copied!"); }, function () { done("Copy failed"); });
    else done("Copy not supported");
  });

  $("send").addEventListener("click", function () {
    if (!fileText || !uploadUrl) return;
    var name = $("name").value.trim().slice(0, 24);
    try { localStorage.setItem("margin-contributor", name); } catch (e) { /* ignore */ }
    $("send").disabled = true;
    show("wait", "Uploading...");
    fetch(uploadUrl + "/upload", { method: "POST", headers: { "Content-Type": "text/plain", "X-Contributor": name }, body: fileText })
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
            (res.nameRejected ? " Your scan counts, but that name can't be shown on the contributors list, so it was left off. You can use a different name next time." : "")));
        } else {
          show("err", res.error || "The upload didn't work. Please try again later.");
        }
      })
      .catch(function () { show("err", "Couldn't reach the upload service. Check your connection and try again."); })
      .then(function () { $("send").disabled = !fileText; });
  });

  fetch("data.json?v=" + Date.now())
    .then(function (r) { return r.json(); })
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
    })
    .catch(function () { $("contribLine").textContent = "Couldn't load the contributors list right now."; ready(); });
})();
