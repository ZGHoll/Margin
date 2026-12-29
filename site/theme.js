// Runs in the page head, before anything is drawn, so a Graphite or Light visitor never sees a flash of the
// navy theme while the rest of the page loads (app.js sets the theme again later, the same way).
try { var t = localStorage.getItem("forever-theme"); if (t === "light" || t === "graphite") document.documentElement.setAttribute("data-theme", t); } catch (e) { /* private mode */ }
// Big monitors: the page grows with the window (c.css), only in browsers that scale a page the way the standard says
// (they're the ones that can tell an element's scale). Others show it at its normal size.
if ("currentCSSZoom" in Element.prototype) document.documentElement.classList.add("grows");
// Which side of the ocean (12/23/2026): Europe has its own auction houses, under the same numbers as the US ones, and
// its files are the same ones under eu/. A link says it (&g=eu), then your own pick, then: a US house you've said is
// yours, or a link to one, stays US, and a first visit on European time starts in Europe. The clock's place is read here
// and goes nowhere. Not in the first days: until then Europe has no best craft, flips or sales yet, only prices.
window.marginRegion = "us";
// The Windows app's link ("Keep margintools.app up to date", 12/28/2026): #app=<id>, kept for sync.js and taken out of the
// address at once, before anything else reads it.
try {
  var linked = /[#&]app=([0-9a-f]{32})(?=&|$)/.exec(location.hash);
  if (linked) {
    localStorage.setItem("margin-app", JSON.stringify({ id: linked[1], fresh: 1 }));
    history.replaceState(null, "", location.pathname + location.search + location.hash.replace(linked[0], "").replace(/^#?&?(?=.)/, "#").replace(/^#$/, ""));
  }
} catch (e) { /* private mode: nothing to keep it in */ }
var EU_FROM = Date.UTC(2026, 11, 26, 12);
try {
  var says = /[#&]g=(eu|us)(&|$)/.exec(location.hash), mine = localStorage.getItem("margin-region");
  if (says) window.marginRegion = says[1];
  else if (mine === "eu" || mine === "us") window.marginRegion = mine;
  else if (Date.now() > EU_FROM && !/[#&]h=\d/.test(location.hash) && !((JSON.parse(localStorage.getItem("forever-settings") || "{}") || {}).confirmed || {})["1"] &&
           /^(Europe\/|Atlantic\/(Azores|Canary|Faroe|Madeira|Reykjavik)|Africa\/Ceuta|Arctic\/|Asia\/(Nicosia|Famagusta))/.test(Intl.DateTimeFormat().resolvedOptions().timeZone || "")) window.marginRegion = "eu";
  // Europe's prices weren't there a moment ago (app.js): the US ones for now, and it says so
  if (window.marginRegion === "eu" && Date.now() - (+sessionStorage.getItem("margin-eu-missing") || 0) < 6e5) { window.marginRegion = "us"; window.marginNoEurope = true; }
} catch (e) { /* private mode: the US ones, as a link says */ }
// The main page's own files, asked for here instead of when app.js runs: on a slow phone that was a second later
// (12/23/2026). app.js takes them from marginEarly, each once (freshJson, getRecipes), and asks itself for any that
// aren't here. Only pages with the recipes' version in their head are the main page; the others share this script.
try {
  var rv = document.querySelector('meta[name="recipes-v"]');
  if (rv) {
    // Nothing half-drawn under the tabs until the first screen is finished (app.js's lift): on a slower connection
    // Crafting's picker, then Plan's, then half a Plan used to come by first. Never longer than 5 seconds.
    document.documentElement.classList.add("opening");
    setTimeout(function () { document.documentElement.classList.remove("opening"); }, 5000);
  }
  if (rv && window.fetch) {
    var early = window.marginEarly = {};
    [(window.marginRegion === "eu" ? "eu/" : "") + "data.json", "icons.json", rv.content && "recipes.json?v=" + encodeURIComponent(rv.content)].forEach(function (name) {
      if (!name) return;
      early[name] = fetch(name, name.indexOf("?") < 0 ? { cache: "no-cache" } : undefined);
      early[name].catch(function () { /* app.js deals with it */ });
    });
  }
} catch (e) { /* app.js asks for them itself */ }
