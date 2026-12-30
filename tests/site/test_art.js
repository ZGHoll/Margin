// Dungeon and zone pictures (site/art, 1.9): every dungeon and every farm route's zone has one, each listed file
// exists, is a real WebP and stays small, and nothing unused is published.
// Run with: node tests/site/test_art.js (from the repo root).
"use strict";
const fs = require("fs"), path = require("path");
const root = path.resolve(__dirname, "../.."), dir = path.join(root, "site/art");
let fails = 0, passes = 0;
function check(name, ok, detail) { if (ok) passes++; else { fails++; console.log("FAIL: " + name + (detail !== undefined ? "  (" + detail + ")" : "")); } }
const read = (f) => JSON.parse(fs.readFileSync(path.join(root, f), "utf8"));
const art = read("site/art/dungeons.json");

const dungeons = [...new Set(read("dungeons/dungeon_loot.json").dungeons.map((d) => d.name.split(":")[0]))];   // (wings share one)
const MAPPED = ["Mount Hyjal", "Riverglades", "Shen'dralas", "Deadwind Pass", "Zephras Isle"];   // no route of ours yet: players' own appear here
const zones = [...new Set(read("site/routes.json").routes.concat(read("site/skins.json").grounds).map((r) => r.zone).concat(MAPPED))];
let gone = dungeons.filter((d) => !art.files[d]);
check("every dungeon has its loading screen", dungeons.length > 15 && !gone.length, gone.join(", "));
gone = zones.filter((z) => !art.zones[z]);
check("every farm route's zone has its map", zones.length > 30 && !gone.length, gone.join(", "));

const listed = Object.values(art.files).concat(Object.values(art.zones));
check("names the site accepts (app.js dungeonArt, zoneArt)", listed.every((f) => /^[a-z0-9-]+\.(jpg|webp|png)$/.test(f)));
check("no picture used twice", new Set(listed).size === listed.length);
const bad = listed.filter((f) => {
  const p = path.join(dir, f);
  if (!fs.existsSync(p)) return true;
  const b = fs.readFileSync(p);
  return b.toString("latin1", 0, 4) !== "RIFF" || b.toString("latin1", 8, 12) !== "WEBP" || b.length > 160 * 1024;
});
check("each file is there, a WebP, under 160 KB", !bad.length, bad.join(", "));
const app = fs.readFileSync(path.join(__dirname, "../../site/app.js"), "utf8");   // (the three sides' crests are named there)
const places = fs.readFileSync(path.join(__dirname, "../../site/places.js"), "utf8");   // (the addon page names its windows: "home", "buy"...)
const large = fs.readdirSync(dir).filter((f) => /-l\.webp$/.test(f));   // the wide painting big screens get beside the small one
gone = Object.values(art.files).filter((f) => !large.includes(f.replace(/\.webp$/, "-l.webp")));
check("every dungeon has its wide painting too", !gone.length, gone.join(", "));
const heavy = large.concat(fs.readdirSync(dir).filter((f) => /^addon-/.test(f))).filter((f) => fs.statSync(path.join(dir, f)).size > 420 * 1024);
check("the wide paintings and the addon's windows stay under 420 KB", !heavy.length, heavy.join(", "));
const used = (f) => listed.includes(f) || app.includes('"' + f + '"') || listed.includes(f.replace(/-l\.webp$/, ".webp")) || (/^addon-(\w+)\.webp$/.test(f) && places.includes('"' + f.slice(6, -5) + '"'));
const extra = fs.readdirSync(dir).filter((f) => f !== "dungeons.json" && !used(f));
check("no unused pictures", !extra.length, extra.join(", "));

console.log("test_art.js: " + passes + " passed, " + fails + " failed");
process.exit(fails ? 1 : 0);
