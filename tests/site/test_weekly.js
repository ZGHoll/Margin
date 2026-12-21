// Weekly content kit data (tools/weekly_content.js): the top crafts that actually sell, by the site's own rules.
"use strict";
const fs = require("fs"), os = require("os"), path = require("path"), cp = require("child_process");
let pass = 0, fail = 0;
function check(name, ok, detail) { if (ok) pass++; else { fail++; console.log("FAIL: " + name + (detail ? "  (" + detail + ")" : "")); } }
const dir = fs.mkdtempSync(path.join(os.tmpdir(), "week-"));
const w = (f, o) => fs.writeFileSync(path.join(dir, f), JSON.stringify(o));
const recipe = (id, name, item) => ({ id, name, item: name, item_id: item, qty: 1, skill: 250, reagents: [{ id: 2, name: "Cloth", qty: 1 }] });
w("data.json", {
  updated: "2026-12-07T00:00:00Z", ruleset: 1, ah_cut: 0.05, default_house: 113, recipes_v: "x",
  houses: [{ id: 113, name: "Horde Auction House", label: "Gold Market", items: 10, listings: 10 }],
  names: {}, vendor: {}, overrides: {},
  prices: { "113": { "2": [1, 1, 1, 100], "10": [700, 700, 700, 6], "11": [10, 10, 10, 50], "12": [6, 6, 6, 40], "13": [4, 4, 4, 30] } },
});
w("recipes.json", { professions: [{ name: "Tailoring", recipes: [recipe(1, "Stalwart Helm", 10), recipe(2, "Mooncloth Bag", 11),
  recipe(3, "Runecloth Belt", 12), recipe(4, "Runecloth Boots", 13), recipe(5, "Mooncloth Bag", 11)] }] });
w("sales.json", { days: ["2026-12-06"], hours: [24], houses: { "1:113": { "10": [2], "11": [200], "12": [40], "13": [60] } } });
w("icons.json", { q: { "11": 4, "12": 0 } });
w("turnover.json", { houses: { "1:113": {} } });
// Flips: a named one, and a bigger one whose name never loaded ("Item 99"), which must stay off the card.
w("flips.json", { items: { "20": ["Light Feather", 1] }, market: { houses: { "1:113": [[20, 10, 100000, 20000, 9, ""], [99, 10, 300000, 50000, 9, ""]] } } });
cp.execFileSync("node", [path.resolve(__dirname, "../../tools/weekly_content.js"), dir], { stdio: "pipe" });
const week = JSON.parse(fs.readFileSync(path.join(dir, "week.json"), "utf8"));
const names = week.crafts.map((c) => c[0]);
check("house by its market name", week.house === "Gold Market" && week.faction === "Horde", week.house + " " + week.faction);
check("crafts that sell, best first", names[0] === "Mooncloth Bag", names.join(", "));
check("the slow 700g helm isn't in", names.indexOf("Stalwart Helm") === -1, names.join(", "));
check("each craft once", names.filter((n) => n === "Mooncloth Bag").length === 1);
check("profit in copper, profession named", week.crafts[0][1] > 0 && week.crafts[0][2] === "Tailoring");
check("how many you can sell a day, for the card", week.crafts[0][5] === 20 && week.crafts.every((c) => c.length === 6), JSON.stringify(week.crafts[0]));
const qual = (n) => (week.crafts.find((c) => c[0] === n) || [])[4];
check("a craft that isn't a flip gets its real quality", qual("Mooncloth Bag") === 4, String(qual("Mooncloth Bag")));
check("quality not known: common", qual("Runecloth Boots") === 1, String(qual("Runecloth Boots")));
check("crafts ranked by profit per craft", week.crafts.every((c, i) => i === 0 || week.crafts[i - 1][1] >= c[1]), JSON.stringify(week.crafts.map((c) => c[1])));
check("at most 5 of each", week.crafts.length <= 5 && week.flips.length <= 5 && week.dungeons.length <= 3 && week.routes.length <= 3);
const flipNames = week.flips.map((f) => f[0]);
check("flips say how many the profit covers", week.flips[0][4] === 10, JSON.stringify(week.flips[0]));
check("unnamed items stay off the flips card", flipNames.indexOf("Item 99") === -1 && flipNames[0] === "Light Feather", flipNames.join(", "));
let bad = false;
try { cp.execFileSync("node", [path.resolve(__dirname, "../../tools/weekly_content.js"), dir, "999"], { stdio: "pipe" }); } catch (e) { bad = true; }
check("an unknown house fails loudly (no empty post)", bad);
console.log("test_weekly.js: " + pass + " passed, " + fail + " failed");
process.exit(fail ? 1 : 0);
