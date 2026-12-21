// "Today's best" for each auction house, for Margin Tools' home screen: the most profitable craft, market flip,
// dungeon and farm route, worked out with the site's own functions (site/app.js) so the addon and the site agree.
// Run by update_data.py (needs Node): node tools/best_of_day.js site  ->  site/best.json
//   {"houses": {"1:113": {"craft": [name, profit copper, profession, skill, item quality, item id],
//                         "flip": [name, profit copper, % below normal, quality, item id],
//                         "dungeon": [name, gold per hour per player in copper, players, levels],
//                         "route": [route id, zone, profession, gold per hour in copper, skill]}}}
"use strict";
const fs = require("fs");
const path = require("path");
const m = require(path.resolve(__dirname, "../site/app.js"));

const dir = process.argv[2] || "site";
const read = (f) => { try { return JSON.parse(fs.readFileSync(path.join(dir, f), "utf8")); } catch (e) { return null; } };
const data = read("data.json");
if (!data) { console.log("Today's best: no data.json, skipped."); process.exit(0); }
if (!data.professions) {   // the recipes live in recipes.json since 6 Dec (data.json says which version)
  const rec = read("recipes.json");
  data.professions = (rec && rec.professions) || [];
  if (!data.professions.length) console.log("Today's best: WARNING no recipes found (recipes.json missing?): no craft picks.");
}
const sales = read("sales.json");
const turnover = read("turnover.json");
const flips = read("flips.json");
const dungeons = read("dungeons.json");
const routes = read("routes.json");
const verified = read("verified.json");
const ruleset = data.ruleset;
const MIN_LISTINGS = 3;           // crafts that actually sell: at least 3 listings of the item

function cutFor(h) { return /blackwater|neutral|goblin/i.test(h.name || "") ? 0.15 : (data.ah_cut || 0.05); }
function qualityOf(id) {
  const it = flips && flips.items && flips.items[String(id)];
  return it ? it[1] : 1;
}

// Units sold a day at a house, from sales.json (as the site works it out), or null under half a day of data.
function soldPerDay(itemId, key) {
  if (!sales || !sales.days || !itemId) return null;
  const series = ((sales.houses || {})[key] || {})[String(itemId)] || null;
  const hours = sales.hours || [];
  const n = sales.days.length, from = Math.max(0, n - 7);
  let units = 0, watched = 0;
  for (let i = from; i < n; i++) { units += series ? series[i] || 0 : 0; watched += hours[i] || 0; }
  return watched < 12 ? null : units / watched * 24;
}
// How good a headline craft is (gold), or null when it shouldn't headline.
const QUICK_HOURS = 8;   // without sales data: listings must usually sell within 8 hours
function craftScore(r, key) {
  const avg = soldPerDay(r.itemId, key);
  if (avg !== null) {
    const n = m.craftCount(r, avg, 20);
    return n >= 1 ? r.profit * n : null;
  }
  const hrs = turnover && turnover.houses && turnover.houses[key] && turnover.houses[key][String(r.itemId)];
  return (hrs !== undefined && hrs !== null && hrs <= QUICK_HOURS) ? r.profit : null;
}

const out = { updated: data.updated, houses: {} };
for (const h of data.houses) {
  const key = ruleset + ":" + h.id;
  const cut = cutFor(h);
  const s = { house: h.id, buyBasis: "p25", sellBasis: "p25", cut: cut, gBasis: "p25", gCut: cut,
              rankBy: "profit", search: "", tier: "", maxSkill: 0, hideIncomplete: true, hideScarce: false,
              minListings: MIN_LISTINGS };
  const best = {};
  // Craft: the same pick as the site's "Best right now" (site/app.js bestCraft): named items only, profit times
  // how many sell in a few hours (sales data), or, without enough sales data, only quick sellers.
  let craft = null;
  for (const p of data.professions || []) {
    const rows = m.computeRows(data, Object.assign({}, s, { profession: p.name }));
    for (const r of rows.filter((x) => m.craftBelievable(x) && x.name && !/^Item \d+$/.test(x.name)).slice(0, 40)) {
      const score = craftScore(r, key);
      if (score !== null && (!craft || score > craft.score)) craft = { prof: p.name, row: r, score: score };
    }
  }
  if (craft) {
    best.craft = [craft.row.name, Math.round(craft.row.profit * 10000), craft.prof, craft.row.skill || 0,   // profit: the site works in gold
                  craft.row.itemId ? qualityOf(craft.row.itemId) : 1, Number(craft.row.itemId) || 0];   // the id: its icon (1.9.8)
  }
  // Flip: the best market flip right now.
  if (flips) {
    // Skip the doubtful ones: thin markets (under 5 listings usually) and "90% below" outliers, which are
    // mostly odd one-off items (containers, quest drops) whose normal price can't be trusted.
    const f = m.flipRows(flips, key, 5000, "", cut, data.names).market
      .filter((r) => (r.listings || 0) >= 5 && r.below <= 0.75 && !/^Waylaid Crate/i.test(r.name));
    f.sort((a, b) => b.profit - a.profit);
    if (f[0]) best.flip = [f[0].name, Math.round(f[0].profit * 10000), Math.round(f[0].below * 100), f[0].quality || 1, parseInt(f[0].id, 10) || 0];
  }
  // Dungeon: the best gold per hour per player (usual group).
  if (dungeons) {
    const all = m.dungeonRows(dungeons, key, 0, 0, (verified && verified.dungeons) || {}) || [];
    const d = all[0];
    if (d) best.dungeon = [d.d.name, Math.round(d.perHour), d.players, String(d.d.levels || "")];   // already copper
    // 1.9: the addon's dungeon list (Today's best > See the best dungeons): the best 15, gold per hour and per run
    // for one player of the usual group, clear minutes (real once players have recorded runs), levels, players,
    // and the three most valuable drops [name, copper per clear (all of that item a clear drops)].
    const names = dungeons.items || {};   // id -> [name, quality]
    best.dungeons = all.slice(0, 15).map((r) => [r.d.name, Math.round(r.perHour), Math.round(r.each), r.minutes,
      String(r.d.levels || ""), r.players, r.real ? 1 : 0,
      (r.top || []).slice(0, 3).map((t) => [String((names[String(t[0])] || [])[0] || ("Item " + t[0])), Math.round(t[2] || 0)])]);
  }
  // Route: the best farm route at this house.
  if (routes) {
    const r = m.routeRows(routes, data, s, null, 0)[0];
    if (r && r.perHour > 0) best.route = [r.route.id, r.route.zone, r.route.profession, Math.round(r.perHour * 10000), r.route.skill || 0];   // gold -> copper
  }
  out.houses[key] = best;
}
fs.writeFileSync(path.join(dir, "best.json"), JSON.stringify(out));
const one = out.houses[ruleset + ":" + data.default_house] || {};
console.log(`Today's best: ${Object.keys(out.houses).length} houses. House ${data.default_house}: ` +
  `${one.craft ? one.craft[0] : "-"} / ${one.flip ? one.flip[0] : "-"} / ${one.dungeon ? one.dungeon[0] : "-"} / ${one.route ? one.route[1] + " " + one.route[2] : "-"}`);
