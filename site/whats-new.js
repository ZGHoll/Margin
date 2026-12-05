// What's new page: only applies the light/dark choice saved on the main page.
(function () {
  try {
    var theme = localStorage.getItem("forever-theme");
    if (theme === "light" || theme === "graphite") document.documentElement.setAttribute("data-theme", theme);
  } catch (e) { /* ignore */ }
})();
