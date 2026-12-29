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

  // (app.js waits for this on margintools.app/tiktok and the like)
  function told() { window.marginCounted = true; try { window.dispatchEvent(new Event("margin:counted")); } catch (e) { /* an old browser keeps the address */ } }
  if (out || navigator.webdriver) { told(); return; }
  var s = document.createElement("script");
  s.defer = true;
  s.src = "https://static.cloudflareinsights.com/beacon.min.js";
  s.setAttribute("data-cf-beacon", '{"token": "d7aa9e2cabc744f288494bd0410a7e96"}');
  s.onerror = told;   // (an ad blocker)
  s.onload = function () { if (document.readyState === "complete") setTimeout(told, 900); else window.addEventListener("load", function () { setTimeout(told, 900); }); };   // (it sends the visit once the page has loaded)
  document.body.appendChild(s);
})();
