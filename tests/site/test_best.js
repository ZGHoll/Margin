// Today's best (tools/best_of_day.js): reads the recipes from recipes.json (split from data.json on 6 Dec) and picks
// crafts the same way as the site's Best right now: named items that actually sell, not slow 700g items.
"use strict";
const fs = require("fs"), os = require("os"), path = require("path"), cp = require("child_process");
let pass = 0, fail = 0;
function check(name, ok, detail) { if (ok) pass++; else { fail++; console.log("FAIL: " + name + (detail ? "  (" + detail + ")" : "")); } }

const dir = fs.mkdtempSync(path.join(os.tmpdir(), "best-"));
const w = (f, o) => fs.writeFileSync(path.join(dir, f), JSON.stringify(o));
const recipe = (id, name, item, sell) => ({ id, name, item: name, item_id: item, qty: 1, skill: 250,
  reagents: [{ id: 2, name: "Cloth", qty: 1 }] });
w("data.json", {
  updated: "2026-12-07T00:00:00Z", ruleset: 1, ah_cut: 0.05, default_house: 113, recipes_v: "x",
  houses: [{ id: 113, name: "Horde Auction House", label: "PvP", items: 10, listings: 10 }],
  names: {}, vendor: {}, overrides: {},
  prices: { "113": { "2": [1, 1, 1, 100], "10": [700, 700, 700, 6], "11": [10, 10, 10, 50] } },
});
w("recipes.json", { professions: [{ name: "Blacksmithing", recipes: [recipe(1, "Stalwart Helm", 10), recipe(2, "Mooncloth Bag", 11)] }] });
// the helm sells about twice a day, the bag 200 a day
w("sales.json", { days: ["2026-12-06"], hours: [24], houses: { "1:113": { "10": [2], "11": [200] } } });
w("turnover.json", { houses: { "1:113": { "10": 40, "11": 2 } } });
cp.execFileSync("node", [path.resolve(__dirname, "../../tools/best_of_day.js"), dir], { stdio: "pipe" });
const best = JSON.parse(fs.readFileSync(path.join(dir, "best.json"), "utf8"));
const craft = best.houses["1:113"] && best.houses["1:113"].craft;
check("recipes read from recipes.json: there is a craft pick", !!craft, JSON.stringify(best.houses));
check("the pick sells (Mooncloth Bag), not the slow 700g helm", craft && craft[0] === "Mooncloth Bag", craft && craft[0]);

check("the craft carries its item id, for its icon", craft && craft.length === 6 && craft[5] === 11, JSON.stringify(craft));

{   // 2.0: the best crafts with what goes in, best first; the headline is the first of them
  const list = best.houses["1:113"].crafts || [], c = list[0] || [];
  check("crafts: best first, the headline on top", c[0] === craft[0] && c[1] === craft[1], JSON.stringify(list));
  check("crafts: cost + profit = what it sells for", c[6] === 10000 && c[7] === c[6] + c[1], JSON.stringify(c));
  check("crafts: sold a day in tenths", c.length === 10 && c[9] === 2000, JSON.stringify(c));
  check("crafts: its materials", JSON.stringify(c[8]) === JSON.stringify([[2, "Cloth", 1, 10000]]), JSON.stringify(c[8]));
}
{   // flips the same way: price, normal price and how many are usually listed
  w("flips.json", { items: { "50": ["Odd Potion", 1], "51": ["Dear Potion", 2] }, versions: {}, houses: {},
    market: { houses: { "1:113": [[50, 2, 20000, 20000, 9], [51, 1, 60000, 100000, 12], [52, 1, 10, 90000, 12], [50, 1, 13000, 20000, 9]] } } });
  cp.execFileSync("node", [path.resolve(__dirname, "../../tools/best_of_day.js"), dir], { stdio: "pipe" });
  const h = JSON.parse(fs.readFileSync(path.join(dir, "best.json"), "utf8")).houses["1:113"], f = h.flips || [];
  check("flips: doubtful ones left out, best first", f.length === 2 && f[0][0] === "Dear Potion" && h.flip[0] === "Dear Potion", JSON.stringify(f));
  check("flips: price each, normal, listed", f[1] && f[1][5] === 10000 && f[1][6] === 20000 && f[1][7] === 9, JSON.stringify(f[1]));
  check("flips: how many and the total buyout, over all its cheap listings", f[1] && f[1].length === 10 && f[1][8] === 3 && f[1][9] === 33000, JSON.stringify(f[1]));
  check("flips: profit = how many x normal x (1 - cut) - total", f.every((r) => r[1] === Math.round(r[8] * r[6] * 0.95 - r[9])), JSON.stringify(f));
  check("flips: the headline is the first row in full", JSON.stringify(h.flip) === JSON.stringify(f[0]), JSON.stringify(h.flip));
  fs.unlinkSync(path.join(dir, "flips.json"));
}

{   // a craft with something nobody can sell you (Persuader's Skin of Shadow): in the list, never the headline (01/01/2027)
  const was = fs.readFileSync(path.join(dir, "data.json"), "utf8"), d = JSON.parse(was);
  d.prices["113"]["12"] = [11, 11, 11, 13];
  w("data.json", d);
  const soul = recipe(4, "Persuader", 12);
  soul.reagents.push({ id: 12753, name: "Skin of Shadow", qty: 2, bound: 1 });
  w("recipes.json", { professions: [{ name: "Blacksmithing", recipes: [recipe(1, "Stalwart Helm", 10), recipe(2, "Mooncloth Bag", 11), soul] }] });
  w("sales.json", { days: ["2026-12-06"], hours: [24], houses: { "1:113": { "10": [2], "11": [200], "12": [200] } } });
  cp.execFileSync("node", [path.resolve(__dirname, "../../tools/best_of_day.js"), dir], { stdio: "pipe" });
  const h = JSON.parse(fs.readFileSync(path.join(dir, "best.json"), "utf8")).houses["1:113"], list = h.crafts || [];
  check("soulbound material: in the list, first by what it makes", list[0] && list[0][0] === "Persuader", JSON.stringify(list));
  check("its material is there at no price", list[0] && JSON.stringify(list[0][8][1]) === JSON.stringify([12753, "Skin of Shadow", 2, 0]), JSON.stringify(list[0]));
  check("the headline is one you can buy everything for", h.craft && h.craft[0] === "Mooncloth Bag", JSON.stringify(h.craft));
  w("data.json", JSON.parse(was));
  w("recipes.json", { professions: [{ name: "Blacksmithing", recipes: [recipe(1, "Stalwart Helm", 10), recipe(2, "Mooncloth Bag", 11)] }] });
}

// without sales data: only quick sellers (turnover under 8 hours)
w("sales.json", { days: [], hours: [], houses: {} });
w("turnover.json", { houses: { "1:113": { "10": 20, "11": 3 } } });
cp.execFileSync("node", [path.resolve(__dirname, "../../tools/best_of_day.js"), dir], { stdio: "pipe" });
const b2 = JSON.parse(fs.readFileSync(path.join(dir, "best.json"), "utf8")).houses["1:113"].craft;
check("no sales data: a slow seller (20 h) can't headline", b2 && b2[0] === "Mooncloth Bag", b2 && b2[0]);
{
  const h = JSON.parse(fs.readFileSync(path.join(dir, "best.json"), "utf8")).houses["1:113"];
  check("no sales data: sold a day is -1, not 0", h.crafts.length === 1 && h.crafts[0][9] === -1, JSON.stringify(h.crafts));
  check("no flips.json: no flips", h.flip === undefined && h.flips === undefined);
  // sales known, but none for this market: still not known
  w("sales.json", { days: ["2026-12-06"], hours: [24], houses: {} });
  w("recipes.json", { professions: [{ name: "Tailoring", recipes: [recipe(3, "Mooncloth", 11)] }] });
  const run = () => { cp.execFileSync("node", [path.resolve(__dirname, "../../tools/best_of_day.js"), dir], { stdio: "pipe" });
    return JSON.parse(fs.readFileSync(path.join(dir, "best.json"), "utf8")).houses["1:113"].crafts || []; };
  let c = run();
  check("a market with no sales counted: -1", c.length === 1 && c[0][9] === -1, JSON.stringify(c));
  w("sales.json", { days: ["2026-12-06"], hours: [24], houses: { "1:113": { "2": [5] } } });
  c = run();
  check("watched a day and none sold: 0", c.length === 1 && c[0][9] === 0, JSON.stringify(c));
}

// 1.9: the addon's dungeon list, best gold per hour first, with real clear times once recorded and the top drops
{
  w("dungeons.json", { dungeons: [
      { name: "Slow Crypt", levels: "50-55", players: 5, minutes: 60 },
      { name: "Quick Keep", levels: "55-60", players: 5, minutes: 20 } ],
    houses: { "1:113": [[5000000, 4000000, 500000, 500000, [[99, 1.5, 300000]]], [3000000, 2000000, 500000, 500000, []]] },
    items: { "99": ["Briarwood Reed", 3] } });
  w("verified.json", { dungeons: { "Slow Crypt": { runs: 9, players: 4, mins: 15, clears: 9, real: true } } });
  cp.execFileSync("node", [path.resolve(__dirname, "../../tools/best_of_day.js"), dir], { stdio: "pipe" });
  const h = JSON.parse(fs.readFileSync(path.join(dir, "best.json"), "utf8")).houses["1:113"];
  const list = h.dungeons || [];
  check("dungeon list: two rows", list.length === 2, JSON.stringify(list));
  check("real clear time used (15 min puts Slow Crypt first)", list[0] && list[0][0] === "Slow Crypt" && list[0][3] === 15 && list[0][6] === 1, JSON.stringify(list[0]));
  check("per hour and per run for one player", list[0] && list[0][2] === 1000000 && list[0][1] === 4000000, JSON.stringify(list[0]));
  check("top drop named, its value per clear", list[0] && list[0][7][0][0] === "Briarwood Reed" && list[0][7][0][1] === 300000, JSON.stringify(list[0] && list[0][7]));
  check("today's best dungeon agrees", h.dungeon && h.dungeon[0] === "Slow Crypt");
  // 12/28/2026: "how long have you got" in the addon needs every dungeon, the low ones too, not the best 15
  const many = Array.from({ length: 20 }, (_, i) => ({ name: "Hall " + i, levels: "20-30", players: 5, minutes: 30 }));
  w("dungeons.json", { dungeons: many, houses: { "1:113": many.map((_, i) => [500000 + i * 1000, 400000, 50000, 50000, []]) }, items: {} });
  cp.execFileSync("node", [path.resolve(__dirname, "../../tools/best_of_day.js"), dir], { stdio: "pipe" });
  check("dungeon list: all of them", (JSON.parse(fs.readFileSync(path.join(dir, "best.json"), "utf8")).houses["1:113"].dungeons || []).length === 20);
  w("dungeons.json", { dungeons: [
      { name: "Slow Crypt", levels: "50-55", players: 5, minutes: 60 },
      { name: "Quick Keep", levels: "55-60", players: 5, minutes: 20 } ],
    houses: { "1:113": [[5000000, 4000000, 500000, 500000, [[99, 1.5, 300000]]], [3000000, 2000000, 500000, 500000, []]] },
    items: { "99": ["Briarwood Reed", 3] } });
  // 12/22/2026: six partial Blackrock Depths runs (32 min, no full clear) timed a 193 min clear
  w("verified.json", { dungeons: { "Slow Crypt": { runs: 6, players: 3, mins: 15, clears: 0 } } });
  cp.execFileSync("node", [path.resolve(__dirname, "../../tools/best_of_day.js"), dir], { stdio: "pipe" });
  const part = JSON.parse(fs.readFileSync(path.join(dir, "best.json"), "utf8")).houses["1:113"].dungeons || [];
  const slow = part.filter((x) => x[0] === "Slow Crypt")[0];
  check("partial runs don't time a full clear", slow && slow[3] === 60 && !slow[6], JSON.stringify(slow));
}

// clearly wrong prices don't headline: one odd listing, or 10x+ its materials; cooldown crafts count once
{
  const m = require(path.resolve(__dirname, "../../site/app.js"));
  check("one listing isn't a price", !m.craftBelievable({ name: "Woolen Reagent Bag", profit: 45, roi: 17.9, listings: 1 }));
  check("17x its materials isn't believable", !m.craftBelievable({ name: "Woolen Reagent Bag", profit: 45, roi: 17.9, listings: 5 }));
  check("an ordinary craft is", m.craftBelievable({ name: "Runecloth Boots", profit: 2, roi: 0.6, listings: 12 }));
  check("Mooncloth: scarce on purpose, believable", m.craftBelievable({ name: "Mooncloth", profit: 62, roi: 31, listings: 98 }));
  check("Mooncloth: one at a time", m.craftCount({ name: "Mooncloth", qty: 1 }, 447, 60) === 1);
  check("transmutes too", m.craftCount({ name: "Transmute: Arcanite", qty: 1 }, 50, 60) === 1);
  check("others: what sells in a few hours", m.craftCount({ name: "Runecloth Boots", qty: 1 }, 105, 60) === 26);
}
console.log(`test_best.js: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
