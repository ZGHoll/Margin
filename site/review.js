// Margin - Review page (margintools.app/review, not linked anywhere): Suln approves or rejects the missing raid
// consumables people send in. The key is asked once and kept in this browser. Approved ones are added to that spec's
// list by the next hourly update (update_data.py reads GET /review on the upload service).
(function () {
  "use strict";
  var $ = function (id) { return document.getElementById(id); };
  var KEY = "margin-review-key";
  var KINDS = [["flask", "Flask"], ["elixir", "Elixir"], ["food", "Food"], ["potion", "Potion"], ["weapon", "Weapon oil or stone"], ["rune", "Rune"]];
  var api = "", key = "", reqs = [], tab = "new", names = {}, specs = [];

  try {
    var theme = localStorage.getItem("forever-theme");
    if (theme === "light" || theme === "graphite") document.documentElement.setAttribute("data-theme", theme);
    key = localStorage.getItem(KEY) || "";
  } catch (e) { /* ignore */ }

  function el(tag, text, cls) {
    var e = document.createElement(tag);
    if (text != null) e.textContent = text;
    if (cls) e.className = cls;
    return e;
  }
  function date(sec) {
    var d = new Date(sec * 1000);
    var p = function (n) { return (n < 10 ? "0" : "") + n; };
    return p(d.getMonth() + 1) + "/" + p(d.getDate()) + "/" + d.getFullYear();
  }
  // a first guess at the kind from the name; Suln can change it
  function guessKind(name) {
    var n = String(name || "").toLowerCase();
    if (/flask/.test(n)) return "flask";
    if (/elixir|juju|firewater|scroll/.test(n)) return "elixir";
    if (/potion|draught|elixir of the giants/.test(n)) return "potion";
    if (/oil|stone|weightstone/.test(n)) return "weapon";
    if (/rune/.test(n)) return "rune";
    return "food";
  }
  // "Fury Warrior", "all Warrior specs", "Warrior" -> "Warrior|Fury" or "Warrior|*"
  function specKey(text) {
    var t = String(text || "").trim().toLowerCase();
    var all = /^all (.+) specs$/.exec(t);
    var hit = null;
    specs.forEach(function (s) {
      var c = s["class"].toLowerCase(), sp = s.spec.toLowerCase();
      if (all && all[1] === c) hit = hit || s["class"] + "|*";
      else if (t === sp + " " + c || (t === c && sp === c)) hit = s["class"] + "|" + s.spec;
    });
    if (!hit) specs.forEach(function (s) { if (t === s["class"].toLowerCase()) hit = hit || s["class"] + "|*"; });
    return hit || "";
  }
  function findItem(name) {
    var n = String(name || "").trim().toLowerCase();
    if (!n) return null;
    for (var id in names) if (names[id].toLowerCase() === n) return { id: id, name: names[id] };
    return null;
  }
  // live once raid.json has it on every spec it was approved for
  function isLive(a) {
    var id = a.id || (findItem(a.name) || {}).id;
    if (!id) return false;
    var cls = a.spec.split("|")[0], sp = a.spec.split("|")[1];
    var mine = specs.filter(function (s) { return s["class"] === cls && (sp === "*" || s.spec === sp); });
    return mine.length > 0 && mine.every(function (s) { return (s.items || []).some(function (row) { return String(row[0]) === String(id); }); });
  }
  function hdrs() { return { "Content-Type": "text/plain", Authorization: "Bearer " + key }; }

  function showKey(msg) {
    $("board").hidden = true; $("lock").hidden = true;
    $("keyPanel").hidden = false; $("keyMsg").textContent = msg || "";
    $("key").focus();
  }
  function load() {
    if (!key) return showKey("");
    fetch(api + "/review", { headers: hdrs(), cache: "no-store" })
      .then(function (r) { return r.json().then(function (j) { return { s: r.status, j: j }; }); })
      .then(function (res) {
        if (res.s === 401) { try { localStorage.removeItem(KEY); } catch (e) { /* ignore */ } key = ""; return showKey("That key didn't work."); }
        if (!res.j.ok) return showKey("Couldn't load the requests. Try again in a bit.");
        reqs = res.j.requests || [];
        $("keyPanel").hidden = true; $("board").hidden = false; $("lock").hidden = false;
        draw();
      })
      .catch(function () { showKey("Couldn't reach the upload service. Check your connection."); });
  }

  function draw() {
    var counts = { "new": 0, approved: 0, rejected: 0 };
    reqs.forEach(function (r) { counts[r.status || "new"] = (counts[r.status || "new"] || 0) + 1; });
    var tabs = $("tabs"); tabs.textContent = "";
    [["new", "Waiting"], ["approved", "Approved"], ["rejected", "Rejected"]].forEach(function (t) {
      var b = el("button", t[1] + " ", "tab");
      b.type = "button"; b.setAttribute("role", "tab"); b.setAttribute("aria-selected", tab === t[0] ? "true" : "false");
      b.appendChild(el("b", String(counts[t[0]] || 0)));
      b.addEventListener("click", function () { tab = t[0]; draw(); });
      tabs.appendChild(b);
    });
    var list = $("list"); list.textContent = "";
    var shown = reqs.filter(function (r) { return (r.status || "new") === tab; })
      .sort(function (a, b) { return (tab === "new" ? a.first - b.first : (b.decided || 0) - (a.decided || 0)); });
    if (!shown.length) list.appendChild(el("div", tab === "new" ? "Nothing waiting. All caught up." : "None yet.", "empty"));
    shown.forEach(function (r) { list.appendChild(card(r)); });
  }

  function card(r) {
    var st = r.status || "new";
    var c = el("div", null, "req" + (st === "new" ? "" : " done"));
    var top = el("div", null, "req-top");
    var left = el("div");
    left.appendChild(el("div", r.item, "req-item"));
    left.appendChild(el("div", r.spec ? "for " + r.spec : "no class or spec given", "req-spec"));
    top.appendChild(left);
    var meta = el("div", null, "req-meta");
    meta.textContent = (r.count > 1 ? r.count + " people · " : "") + "sent " + date(r.first);
    if (st !== "new") {
      meta.textContent += " · ";
      meta.appendChild(el("span", st === "approved" ? "Approved" : "Rejected", "badge " + (st === "approved" ? "ok" : "no")));
    }
    top.appendChild(meta);
    c.appendChild(top);
    if (r.note) c.appendChild(el("div", r.note, "req-note"));
    if (st === "approved" && r.add) {
      var a = r.add;
      var line = "Added as " + a.name + " (" + (KINDS.filter(function (k) { return k[0] === a.kind; })[0] || ["", a.kind])[1].toLowerCase() + ")" +
        " for " + (a.spec.split("|")[1] === "*" ? "all " + a.spec.split("|")[0] + " specs" : a.spec.split("|")[1] + " " + a.spec.split("|")[0]) +
        (a.per ? ", " + a.per + " a night" : "") + ".";
      var live = isLive(a);
      c.appendChild(el("div", live ? line + " Live on the site." : line + " Goes live at the next hourly update.", "req-match " + (live ? "ok" : "")));
    }

    var grid = el("div", null, "req-grid");
    var nameL = el("label", "Item", "wide"); var nameIn = el("input"); nameIn.value = r.item; nameIn.spellcheck = false; nameL.appendChild(nameIn);
    var kindL = el("label", "Kind"); var kindSel = el("select");
    KINDS.forEach(function (k) { var o = el("option", k[1]); o.value = k[0]; kindSel.appendChild(o); });
    kindSel.value = guessKind(r.item); kindL.appendChild(kindSel);
    var perL = el("label", "A night"); var perIn = el("input"); perIn.type = "number"; perIn.min = "1"; perIn.max = "60"; perIn.step = "1";
    perL.appendChild(perIn);
    var specL = el("label", "For", "wide"); var specSel = el("select");
    var cls = {};
    specs.forEach(function (s) { (cls[s["class"]] = cls[s["class"]] || []).push(s.spec); });
    Object.keys(cls).forEach(function (k) {
      var g = el("optgroup"); g.label = k;
      if (cls[k].length > 1) { var o = el("option", "All " + k + " specs"); o.value = k + "|*"; g.appendChild(o); }
      cls[k].forEach(function (sp) { var o2 = el("option", sp === k ? k : sp + " " + k); o2.value = k + "|" + sp; g.appendChild(o2); });
      specSel.appendChild(g);
    });
    var guess = specKey(r.spec);
    if (guess) specSel.value = guess; else specSel.selectedIndex = -1;
    specL.appendChild(specSel);
    grid.appendChild(nameL); grid.appendChild(specL); grid.appendChild(kindL); grid.appendChild(perL);
    c.appendChild(grid);

    var match = el("div", "", "req-match");
    var acts = el("div", null, "req-acts");
    var msg = el("span", "", "msg"); msg.setAttribute("role", "status");
    var no = el("button", "Reject", "btn no small"); no.type = "button";
    var yes = el("button", "Approve", "btn primary small"); yes.type = "button";
    // potions and runes go by uses a night; the rest by how long they last (left empty: worked out from the raid length)
    var perNote = function () {
      var byUse = kindSel.value === "potion" || kindSel.value === "rune";
      perIn.placeholder = byUse ? "4" : "auto";
      perL.firstChild.textContent = byUse ? "A night (4 hours)" : "A night";
    };
    var check = function () {
      var f = findItem(nameIn.value);
      match.className = "req-match " + (f ? "ok" : "bad");
      match.textContent = f ? "Found: " + f.name + " (item " + f.id + ")." : "Not in Margin's item list. Check the spelling, or it may be soulbound or dropped only.";
      yes.disabled = !specSel.value || nameIn.value.trim().length < 2;
    };
    nameIn.addEventListener("input", function () { check(); });
    kindSel.addEventListener("change", perNote);
    specSel.addEventListener("change", check);
    perNote(); check();
    if (st === "new") c.appendChild(match);

    var send = function (action) {
      yes.disabled = no.disabled = true; msg.textContent = "Saving...";
      var body = { sig: r.sig, action: action };
      if (action === "approve") {
        var f = findItem(nameIn.value);
        var per = parseInt(perIn.value, 10);
        body.name = f ? f.name : nameIn.value.trim();
        body.id = f ? Number(f.id) : 0;
        body.kind = kindSel.value; body.spec = specSel.value;
        if (per > 0) body.per = Math.min(60, per);
        else if (kindSel.value === "potion" || kindSel.value === "rune") body.per = 4;
      }
      fetch(api + "/review", { method: "POST", headers: hdrs(), body: JSON.stringify(body) })
        .then(function (res) { return res.json(); })
        .then(function (j) {
          if (!j.ok) { msg.textContent = j.error || "That didn't save."; yes.disabled = no.disabled = false; return; }
          reqs = reqs.map(function (x) { return x.sig === r.sig ? j.request : x; });
          draw();
        })
        .catch(function () { msg.textContent = "Couldn't reach the upload service."; yes.disabled = no.disabled = false; });
    };
    yes.addEventListener("click", function () { send("approve"); });
    no.addEventListener("click", function () { send("reject"); });
    acts.appendChild(msg);
    if (st === "new") { acts.appendChild(no); acts.appendChild(yes); }
    else {
      var back = el("button", "Move back to waiting", "btn small"); back.type = "button";
      back.style.display = "inline-block";
      back.addEventListener("click", function () { send("undo"); });
      acts.appendChild(back);
    }
    c.appendChild(acts);
    return c;
  }

  $("unlock").addEventListener("click", function () {
    key = $("key").value.trim();
    if (!key) return;
    try { localStorage.setItem(KEY, key); } catch (e) { /* ignore */ }
    $("keyMsg").textContent = "Checking...";
    load();
  });
  $("key").addEventListener("keydown", function (e) { if (e.key === "Enter") $("unlock").click(); });
  $("lock").addEventListener("click", function (e) {
    e.preventDefault();
    try { localStorage.removeItem(KEY); } catch (err) { /* ignore */ }
    key = ""; $("key").value = ""; showKey("");
  });

  // the service address and item names from data.json, the specs from raid.json
  Promise.all([
    fetch("contributors.json", { cache: "no-cache" }).then(function (r) { if (!r.ok) throw new Error(); return r.json(); })
      .catch(function () { return fetch("data.json", { cache: "no-cache" }).then(function (r) { return r.json(); }); }),
    fetch("data.json", { cache: "no-cache" }).then(function (r) { return r.json(); }).catch(function () { return {}; }),
    fetch("raid.json", { cache: "no-cache" }).then(function (r) { return r.json(); }).catch(function () { return {}; }),
  ]).then(function (all) {
    api = String(all[0].upload_url || "").replace(/\/+$/, "");
    names = all[1].names || {};
    var ri = all[2].items || {};
    for (var id in ri) if (!names[id]) names[id] = ri[id][0];
    specs = all[2].specs || [];
    load();
  });
})();
