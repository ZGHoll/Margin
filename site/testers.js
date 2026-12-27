// For testers (/testers): test versions before they're out. What's on the page and the file itself sit in t/ encrypted, and
// the key is the part after # in the link testers get. A browser never sends that part, so neither this site's code nor its
// server has it. Each file: 12 random bytes, then AES-256-GCM. They're made outside this repository.
(function () {
  "use strict";
  var main = document.getElementById("open"), why = document.getElementById("why");
  var SHUT = why.textContent, ENDED = "This link has ended, or a piece of it is missing. Copy the whole link again, or ask Suln for the current one.";
  function bytes(s) {
    if (!/^[A-Za-z0-9_-]{43}$/.test(s)) return null;
    return Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), function (c) { return c.charCodeAt(0); });
  }
  function el(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text) say(e, text); return e; }
  // `code` and **bold** in the text; everything else is shown as it is, never read as HTML
  function say(e, text) {
    text.split(/(`[^`]+`|\*\*[^*]+\*\*)/).forEach(function (t) {
      if (!t) return;
      if (t[0] === "`") { var c = document.createElement("code"); c.textContent = t.slice(1, -1); e.append(c); }
      else if (t.slice(0, 2) === "**") { var b = document.createElement("b"); b.textContent = t.slice(2, -2); e.append(b); }
      else e.append(t);
    });
  }
  async function read(key, name, stamp) {
    var r = await fetch("/t/" + name + ".bin" + (stamp ? "?v=" + stamp : ""), { cache: stamp ? "default" : "no-cache" });
    if (!r.ok) throw new Error("gone");
    var b = new Uint8Array(await r.arrayBuffer());
    return crypto.subtle.decrypt({ name: "AES-GCM", iv: b.slice(0, 12), additionalData: new TextEncoder().encode(name) }, key, b.slice(12));
  }
  function panel(p) {
    var s = el("section", "panel"), list = p.items && document.createElement(p.steps ? "ol" : "ul");
    s.append(el("h2", "", p.title));
    if (p.text) s.append(el("p", "", p.text));
    if (list) { p.items.forEach(function (t) { list.append(el("li", "", t)); }); s.append(list); }
    return s;
  }
  function draw(d, key) {
    main.textContent = "";
    document.title = d.title + " - test version";
    main.append(el("h1", "", d.title), el("p", "lead", d.lead));
    var get = el("div", "get"), b = el("button", "btn primary", d.button), note = el("p", "fact", d.fact);
    note.setAttribute("role", "status");
    b.addEventListener("click", async function () {
      b.disabled = true;
      note.textContent = "Getting it ready...";
      try {
        var url = URL.createObjectURL(new Blob([await read(key, "build", d.stamp)], { type: "application/zip" }));
        var a = document.createElement("a");
        a.href = url; a.download = d.file;
        a.click();
        setTimeout(function () { URL.revokeObjectURL(url); }, 60000);
        note.textContent = "Downloaded: " + d.file;
      } catch (e) { note.textContent = "That didn't work. Reload the page and try again."; }
      b.disabled = false;
    });
    get.append(b, note);
    if (d.phone) get.append(el("p", "fact onphone", d.phone));
    main.append(get);
    if (d.picture) {
      var i = el("img", "shot");
      i.src = "data:image/webp;base64," + d.picture; i.width = d.wide; i.height = d.high; i.alt = d.alt;
      main.append(i, el("p", "under", d.under));
    }
    d.panels.forEach(function (row) {
      if (row.length === 1) return main.append(panel(row[0]));
      var two = el("div", "two");
      row.forEach(function (p) { two.append(panel(p)); });
      main.append(two);
    });
  }
  async function open() {
    var raw = bytes(location.hash.slice(1)), shut = document.getElementById("locked");
    main.hidden = true; shut.hidden = false;
    if (!location.hash.slice(1)) { why.textContent = SHUT; return; }
    if (!raw || !window.crypto || !crypto.subtle) { why.textContent = ENDED; return; }
    why.textContent = "Opening...";
    try {
      var key = await crypto.subtle.importKey("raw", raw, "AES-GCM", false, ["decrypt"]);
      draw(JSON.parse(new TextDecoder().decode(await read(key, "page"))), key);
      shut.hidden = true; main.hidden = false;
    } catch (e) { why.textContent = e instanceof TypeError ? "The page couldn't be loaded. Check your connection and reload." : ENDED; }
  }
  addEventListener("hashchange", open);
  open();
})();
