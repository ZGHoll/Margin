// The weekly content kit's data (9 Dec): the week's highlights at one auction house, picked with the site's own
// functions (site/app.js), like Today's best (tools/best_of_day.js) but the top few of each, for a carousel post.
//   node tools/weekly_content.js <dir with the site's data files> [house id]  ->  <dir>/week.json
//   {"updated", "house": "PvP", "faction": "Horde",
//    "crafts":   [[name, profit copper, profession, skill, quality, how many you can sell a day (null: not known)], ...]   (up to 5, ones that actually sell)
//    "flips":    [[name, profit copper (buying every cheap one), % below normal, quality, how many that is], ...]     (up to 5, believable ones)
//    "dungeons": [[name, gold per hour per player in copper, players, levels], ...]   (up to 3)
//    "routes":   [[zone, profession, gold per hour in copper, skill], ...]  (up to 3)}
"use strict";
const fs = require("fs");
const path = require("path");
const m = require(path.resolve(__dirname, "../site/app.js"));

const dir = process.argv[2] || "site";
const read = (f) => { try { return JSON.parse(fs.readFileSync(path.join(dir, f), "utf8")); } catch (e) { return null; } };
const data = read("data.json");
if (!data) { console.log("Weekly content: no data.json, skipped."); process.exit(1); }
if (!data.professions) {
  const rec = read("recipes.json");
  data.professions = (rec && rec.professions) || [];
}
const sales = read("sales.json");
const turnover = read("turnover.json");
const flips = read("flips.json");
const dungeons = read("dungeons.json");
const icons = read("icons.json");
const routes = read("routes.json") || (() => { try { return JSON.parse(fs.readFileSync(path.resolve(__dirname, "../site/routes.json"), "utf8")); } catch (e) { return null; } })();
const ruleset = data.ruleset;
const houseId = Number(process.argv[3] || data.default_house);
const h = (data.houses || []).find((x) => Number(x.id) === houseId);
if (!h) { console.log("Weekly content: house " + houseId + " not found."); process.exit(1); }
const key = ruleset + ":" + h.id;
const cut = /blackwater|neutral|goblin/i.test(h.name || "") ? 0.15 : (data.ah_cut || 0.05);
const s = { house: h.id, buyBasis: "p25", sellBasis: "p25", cut: cut, gBasis: "p25", gCut: cut,
            rankBy: "profit", search: "", tier: "", maxSkill: 0, hideIncomplete: true, buyable: true, hideScarce: false, minListings: 3 };

// For the name's colour: icons.json has every item's quality; flips.json only the flips' (12/21/2026: four epic crafts
// came out white on the card).
function qualityOf(id) {
  const q = icons && icons.q && icons.q[String(id)];
  if (typeof q === "number") return q;
  const it = flips && flips.items && flips.items[String(id)];
  return it ? it[1] : 1;
}
// Units sold a day (as the site works it out), or null under half a day of data.
function soldPerDay(itemId) {
  if (!sales || !sales.days || !itemId) return null;
  const series = ((sales.houses || {})[key] || {})[String(itemId)] || null;
  const hours = sales.hours || [];
  const n = sales.days.length, from = Math.max(0, n - 7);
  let units = 0, watched = 0;
  for (let i = from; i < n; i++) { units += series ? series[i] || 0 : 0; watched += hours[i] || 0; }
  return watched < 12 ? null : units / watched * 24;
}
// The same rule as Today's best: profit times how many really sell, or quick sellers only without sales data.
function craftScore(r) {
  const avg = soldPerDay(r.itemId);
  if (avg !== null) { const n = m.craftCount(r, avg, 20); r._perDay = n; return n >= 1 ? r.profit * n : null; }
  const hrs = turnover && turnover.houses && turnover.houses[key] && turnover.houses[key][String(r.itemId)];
  return (hrs !== undefined && hrs !== null && hrs <= 8) ? r.profit : null;
}

const out = { updated: data.updated, house: h.label || h.name, faction: /horde/i.test(h.name || "") ? "Horde" : (/alliance/i.test(h.name || "") ? "Alliance" : ""),
              crafts: [], flips: [], dungeons: [], routes: [] };

const crafts = [];
for (const p of data.professions || []) {
  const rows = m.computeRows(data, Object.assign({}, s, { profession: p.name }));
  for (const r of rows.filter((x) => m.craftBelievable(x) && x.name && !/^Item \d+$/.test(x.name)).slice(0, 40)) {
    const score = craftScore(r);
    if (score !== null) crafts.push({ prof: p.name, row: r, score: score });
  }
}
// Ranked by profit per craft (12/09/2026): the daily sales counts are being corrected, so they only decide whether a
// craft sells at all (it must sell some), not the order.
crafts.sort((a, b) => b.row.profit - a.row.profit);
const seen = {};
for (const c of crafts) {
  if (seen[c.row.name] || out.crafts.length >= 5) continue;
  seen[c.row.name] = true;
  out.crafts.push([c.row.name, Math.round(c.row.profit * 10000), c.prof, c.row.skill || 0, c.row.itemId ? qualityOf(c.row.itemId) : 1, c.row._perDay || null]);
}
if (flips) {
  const f = m.flipRows(flips, key, 5000, "", cut, data.names).market
    .filter((r) => (r.listings || 0) >= 5 && r.below <= 0.75 && !/^Waylaid Crate/i.test(r.name) && !/^Item \d+$/.test(r.name));   // no unnamed items on a card (12/14/2026)
  f.sort((a, b) => b.profit - a.profit);
  out.flips = f.slice(0, 5).map((r) => [r.name, Math.round(r.profit * 10000), Math.round(r.below * 100), r.quality || 1, r.qty || 1]);
}
if (dungeons) {
  out.dungeons = (m.dungeonRows(dungeons, key, 0, 0) || []).slice(0, 3)
    .map((d) => [d.d.name, Math.round(d.perHour), d.players, String(d.d.levels || "")]);
}
if (routes) {
  out.routes = m.routeRows(routes, data, s, null, 0).filter((r) => r.perHour > 0).slice(0, 3)
    .map((r) => [r.route.zone, r.route.profession, Math.round(r.perHour * 10000), r.route.skill || 0]);
}
fs.writeFileSync(path.join(dir, "week.json"), JSON.stringify(out, null, 1));
console.log("Weekly content: " + out.house + ": " + out.crafts.length + " crafts, " + out.flips.length + " flips, " +
  out.dungeons.length + " dungeons, " + out.routes.length + " routes.");
