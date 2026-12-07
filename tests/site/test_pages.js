// Page titles, section addresses and "Show all" (site/app.js, tools/section_pages.py).
// Run with: node tests/site/test_pages.js (from the repo root).
"use strict";
const fs = require("fs"), path = require("path"), cp = require("child_process"), os = require("os");
const root = path.resolve(__dirname, "../..");
let fails = 0, passes = 0;
function check(name, ok, detail) { if (ok) passes++; else { fails++; console.log("FAIL: " + name + (detail !== undefined ? "  (" + detail + ")" : "")); } }
const app = fs.readFileSync(path.join(root, "site/app.js"), "utf8");
function grab(from, to) { const a = app.indexOf(from), b = app.indexOf(to, a); if (a < 0 || b < 0) throw new Error("missing " + from); return app.slice(a, b); }

// 1. The tab title of each section is the same as its section page's (what link previews show).
const titles = new Function(grab("var PAGE_TITLES", "// A list is remembered") + "; return PAGE_TITLES;")();
const py = JSON.parse(cp.execFileSync("python3", ["-c",
  "import sys,json;sys.path.insert(0,'tools');import section_pages as s;print(json.dumps({k:v[0] for k,v in s.SECTIONS.items()}))"],
  { cwd: root }).toString());
// render() runs on every click: it must never add click handlers (they'd pile up and each click would redraw
// the page 2, 4, 8... times). The tab buttons' handlers belong in init().
{
  const r0 = app.indexOf("  function render() {"), r1 = app.indexOf("\n  }\n", r0);
  const body = app.slice(r0, r1);
  check("render() adds no click handlers", r0 > 0 && !/addEventListener\(/.test(body), (body.match(/.{0,60}addEventListener\(.{0,40}/) || [""])[0]);
}
check("every section has a tab title", Object.keys(py).every((k) => titles[k]), Object.keys(py).filter((k) => !titles[k]).join(","));
check("tab titles match the section pages", Object.keys(py).every((k) => titles[k] === py[k]),
  Object.keys(py).filter((k) => titles[k] !== py[k]).join(","));
const home = fs.readFileSync(path.join(root, "site/index.html"), "utf8");
check("home page title in the same style", /<title>[^<]+ \| Margin<\/title>/.test(home), (home.match(/<title>.*?<\/title>/) || [])[0]);

// 2. Section pages: own title and address, and the recipes version written into the page.
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "pages-"));
fs.mkdirSync(path.join(tmp, "site"));
fs.writeFileSync(path.join(tmp, "site/index.html"), home);
fs.writeFileSync(path.join(tmp, "site/data.json"), JSON.stringify({ recipes_v: "abc123" }));
fs.mkdirSync(path.join(tmp, "tools"));
fs.copyFileSync(path.join(root, "tools/section_pages.py"), path.join(tmp, "tools/section_pages.py"));
cp.execFileSync("python3", ["tools/section_pages.py"], { cwd: tmp, stdio: "pipe" });
const crafting = fs.readFileSync(path.join(tmp, "site/crafting.html"), "utf8");
check("crafting page has its own title", crafting.includes("<title>" + py.crafting + "</title>"));
check("crafting page has its own address", crafting.includes('<link rel="canonical" href="https://margintools.app/crafting">'));
check("recipes version written into the page", crafting.includes('<meta name="recipes-v" content="abc123">'));
cp.execFileSync("python3", ["tools/section_pages.py"], { cwd: tmp, stdio: "pipe" });
const again = fs.readFileSync(path.join(tmp, "site/index.html"), "utf8");
check("running twice writes the version once", (again.match(/name="recipes-v"/g) || []).length === 1);

// 3. "Show all" remembers a list by the heading above it, not its position.
const listTitle = new Function(grab("function listTitle", "function foldLongLists") + "; return listTitle;")();
function node(tag, text, prev) { return { tagName: tag, textContent: text, previousElementSibling: prev || null, querySelector: () => null, closest: () => null }; }
const h3 = node("H3", "  Herbs\n  (12)  ");
const wrap = node("DIV", "", node("P", "note", h3));
check("list keyed by its heading", listTitle(wrap, 2) === "Herbs (12)", listTitle(wrap, 2));
check("no heading: falls back to its position", listTitle(node("DIV", ""), 3) === "#3");

console.log("test_pages.js: " + passes + " passed, " + fails + " failed");
process.exit(fails ? 1 : 0);
