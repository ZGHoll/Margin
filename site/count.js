// Counts the visit with Cloudflare Web Analytics (page views only, no cookies), except in a browser that asked to be
// left out on /not-me, and in automated ones (Margin's own checks).
(function () {
  "use strict";
  var KEY = "margin-notme", out = false;
  try { out = localStorage.getItem(KEY) === "1"; } catch (e) { /* private mode: counted */ }

  var button = document.getElementById("notme");   // only on /not-me
  if (button) {
    var say = document.getElementById("notme-state");
    var show = function () {
      say.textContent = out ? "Visits from this browser aren't counted." : "Visits from this browser are counted.";
      button.textContent = out ? "Count this browser again" : "Don't count this browser";
    };
    button.addEventListener("click", function () {
      try {
        if (out) localStorage.removeItem(KEY); else localStorage.setItem(KEY, "1");
        out = !out;
        show();
      } catch (e) { say.textContent = "This browser doesn't let Margin remember that (a private window?)."; }
    });
    show();
    return;   // this page itself is never counted
  }

  if (out || navigator.webdriver) return;
  var s = document.createElement("script");
  s.defer = true;
  s.src = "https://static.cloudflareinsights.com/beacon.min.js";
  s.setAttribute("data-cf-beacon", '{"token": "d7aa9e2cabc744f288494bd0410a7e96"}');
  document.body.appendChild(s);
})();
