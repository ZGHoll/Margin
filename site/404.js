// A page by item number (margintools.app/item/13468) goes to that item's page (its address is its name). Margin
// Tools knows items by number, so this is the address it can show. Anything else stays on "Page not found".
(function () {
  "use strict";
  var m = /^\/item\/(\d{1,9})\/?$/.exec(location.pathname);
  if (!m) return;
  fetch("/history/names.json").then(function (r) { return r.ok ? r.json() : null; }).then(function (j) {
    var row = j && j.items && j.items[m[1]];
    var slug = row && row[2];
    if (typeof slug === "string" && /^[a-z0-9\u00c0-\uffff-]{1,120}$/.test(slug)) location.replace("/item/" + slug);
  }).catch(function () { /* stays on this page */ });
})();
