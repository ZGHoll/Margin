// What's new page: only applies the light/dark choice saved on the main page.
(function () {
  try {
    if (localStorage.getItem("forever-theme") === "light") document.documentElement.setAttribute("data-theme", "light");
  } catch (e) { /* ignore */ }
})();
