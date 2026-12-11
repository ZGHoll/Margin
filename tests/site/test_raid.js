// Raid consumables (12/11/2026): counts follow the raid length, unticked and removed items leave the estimate,
// added items and changed counts count, flasks can be left out.
const m = require("../../site/app.js");
let fails = 0;
function check(name, ok, got) { if (!ok) { fails++; console.log("FAIL", name, got === undefined ? "" : JSON.stringify(got)); } }
const rj = { hours: 4,
  items: { "1": ["Flask", 1, "Health", 120, "flask"], "2": ["Elixir", 2, "Str", 30, "elixir"], "3": ["Potion", 1, "Mana", null, "potion"],
           "4": ["Stone", 2, "Crit", 30, "weapon"], "5": ["Extra", 1, "", 60, "elixir"] },
  houses: { "1:113": { "1": [400000, 5], "2": [30000, 9], "3": [20000, 40], "4": [50000, 3], "5": [10000, 2] } } };
const spec = { items: [[1, 0, 1], [2, 0, 1], [3, 6, 1], [4, 0, 2]] };
const none = { off: {}, gone: {}, n: {}, add: [] };
let r = m.raidLines(rj, spec, "1:113", 4, none);
const c = {}; r.rows.forEach(x => { c[x.id] = x.count; });
check("4 hours: flask 2, elixir 8, potion 6, stone on two weapons 16", c[1] === 2 && c[2] === 8 && c[3] === 6 && c[4] === 16, c);
check("estimate adds up (gold)", Math.abs(r.total - (2 * 40 + 8 * 3 + 6 * 2 + 16 * 5)) < 1e-9, r.total);
check("without the flasks", Math.abs(r.noFlasks - (r.total - 80)) < 1e-9, r.noFlasks);
r = m.raidLines(rj, spec, "1:113", 2, none);
const c2 = {}; r.rows.forEach(x => { c2[x.id] = x.count; });
check("2 hours: everything halves (potions too)", c2[1] === 1 && c2[2] === 4 && c2[3] === 3 && c2[4] === 8, c2);
r = m.raidLines(rj, spec, "1:113", 5, none);
const c5 = {}; r.rows.forEach(x => { c5[x.id] = x.count; });
check("5 hours: rounded up (flask 3, potions 8)", c5[1] === 3 && c5[3] === 8 && c5[2] === 10, c5);
r = m.raidLines(rj, spec, "1:113", 4, { off: { "1": 1 }, gone: { "4": 1 }, n: { "2": 3 }, add: ["5"] });
const ids = r.rows.map(x => x.id);
check("removed item gone, added item there", ids.indexOf("4") < 0 && ids.indexOf("5") >= 0, ids);
check("unticked: shown, not in the estimate", r.rows.find(x => x.id === "1").on === false && Math.abs(r.total - (3 * 3 + 6 * 2 + 4 * 1)) < 1e-9, r.total);
check("a changed count is kept", r.rows.find(x => x.id === "2").count === 3);
r = m.raidLines(rj, spec, "1:999", 4, none, id => (id === "2" ? 2.5 : null));
check("another house: the site's price is used where there is one", r.rows.find(x => x.id === "2").unit === 2.5 && r.missing === 3, r.missing);
// soulbound (farmed) items: no price, not in the estimate or counted as missing
const rj2 = JSON.parse(JSON.stringify(rj)); rj2.items["3"][5] = 1;
r = m.raidLines(rj2, spec, "1:113", 4, none);
const rune = r.rows.find(x => x.id === "3");
check("soulbound: marked, no price", rune.bound === true && rune.unit === null, rune);
check("soulbound: left out of the estimate, not 'missing'", Math.abs(r.total - (2 * 40 + 8 * 3 + 16 * 5)) < 1e-9 && r.missing === 0, [r.total, r.missing]);
console.log(fails ? `test_raid: ${fails} failed` : "test_raid: all passed");
process.exit(fails ? 1 : 0);
