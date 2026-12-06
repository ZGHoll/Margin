// Runs in the page head, before anything is drawn, so a Graphite or Light visitor never sees a flash of the
// navy theme while the rest of the page loads (app.js sets the theme again later, the same way).
try { var t = localStorage.getItem("forever-theme"); if (t === "light" || t === "graphite") document.documentElement.setAttribute("data-theme", t); } catch (e) { /* private mode */ }
