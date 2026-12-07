// What's new page: only applies the light/dark choice saved on the main page.
(function () {
  try {
    var theme = localStorage.getItem("forever-theme");
    if (theme === "light" || theme === "graphite") document.documentElement.setAttribute("data-theme", theme);
  } catch (e) { /* ignore */ }
})();

// The latest four updates show; older ones fold under "Older updates" so the page stays short.
(function () {
  var news = document.querySelectorAll("main section.news");
  if (news.length <= 5) return;
  var d = document.createElement("details");
  d.className = "older";
  var s = document.createElement("summary");
  s.textContent = "Older updates (" + (news.length - 4) + ")";
  d.appendChild(s);
  news[4].parentNode.insertBefore(d, news[4]);
  for (var i = 4; i < news.length; i++) d.appendChild(news[i]);
})();
