// Runs in the page head, before anything is drawn, so a Graphite or Light visitor never sees a flash of the
// navy theme while the rest of the page loads (app.js sets the theme again later, the same way).
try { var t = localStorage.getItem("forever-theme"); if (t === "light" || t === "graphite") document.documentElement.setAttribute("data-theme", t); } catch (e) { /* private mode */ }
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
    ["data.json", "icons.json", rv.content && "recipes.json?v=" + encodeURIComponent(rv.content)].forEach(function (name) {
      if (!name) return;
      early[name] = fetch(name, name.indexOf("?") < 0 ? { cache: "no-cache" } : undefined);
      early[name].catch(function () { /* app.js deals with it */ });
    });
  }
} catch (e) { /* app.js asks for them itself */ }
