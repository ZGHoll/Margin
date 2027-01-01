// Leveling (12/27/2026): what a craft sells for only counts when it sells, and recipes that need the top skill aren't there.
// Run with: node tests/site/test_leveling.js
const { levelingRows } = require("../../site/app.js");
let fails = 0;
const check = (name, ok, got) => { if (!ok) { fails++; console.log("FAIL: " + name + (got === undefined ? "" : "  (" + JSON.stringify(got) + ")")); } };
const recipe = (id, name, skill) => ({ id, name, item_id: id, qty: 1, skill, reagents: [{ id: 1, name: "Thread", qty: 1 }] });
const row = (p, l) => [p, p, p, l];
const data = {
  professions: [{ name: "Tailoring", recipes: [recipe(10, "Good Seller", 100), recipe(11, "Rare Seller", 100), recipe(12, "Two Listed", 100),
    recipe(13, "Top Skill", 300), recipe(14, "No Price", 100), recipe(15, "Almost Top", 295), { ...recipe(16, "Skill Unknown", 0), skill: null }] }],
  prices: { 1: { 1: row(100, 50), 10: row(500, 20), 11: row(900000, 4), 12: row(900000, 2), 13: row(900000, 90), 15: row(400, 30), 16: row(150, 9) } },
  vendor: {}, overrides: {}, names: {}, houses: [{ id: 1, name: "x" }],
};
const s = { profession: "Tailoring", house: "1", cut: 0, rankBy: "profit", search: "", tier: "", maxSkill: 0, buyBasis: "lowest", sellBasis: "lowest" };
const SOLD = { 10: 5, 11: 0.4, 12: 30, 13: 50, 15: 1, 16: 3 };
const rows = levelingRows(data, s, (id) => (id in SOLD ? SOLD[id] : null));
const by = Object.fromEntries(rows.map((r) => [r.name, r]));
check("the top skill can't be raised: not in the list", !by["Top Skill"] && by["Almost Top"], rows.map((r) => r.name));
check("no skill known: still in it", !!by["Skill Unknown"]);
check("sells every day: counted", by["Good Seller"].sellable && by["Good Seller"].net === by["Good Seller"].cost - by["Good Seller"].resale && by["Good Seller"].net < 0, by["Good Seller"]);
check("exactly one a day counts", by["Almost Top"].sellable);
check("under one a day: costs what it costs, and says why", by["Rare Seller"].net === by["Rare Seller"].cost && by["Rare Seller"].resale === 0 && by["Rare Seller"].why === "under 1 sold a day", by["Rare Seller"]);
check("two listed isn't a price", !by["Two Listed"].sellable && by["Two Listed"].why === "only 2 listed", by["Two Listed"]);
check("no price", !by["No Price"].sellable && by["No Price"].why === "no auction price", by["No Price"]);
check("the real profits lead", rows[0].name === "Good Seller", rows.map((r) => r.name));
check("no sales data yet: a price with enough listed counts", levelingRows(data, s, () => null).find((r) => r.name === "Rare Seller").sellable && levelingRows(data, s).find((r) => r.name === "Rare Seller").sellable);
// a bomb comes out as 2 to 4: the money counts 3, the words say 2 to 4 (12/31/2026)
{
  const { computeRows } = require("../../site/app.js");
  const d = { professions: [{ name: "Engineering", recipes: [{ id: 1, name: "Iron Grenade", item_id: 1, qty: 3, made: [2, 4], reagents: [{ id: 2, name: "Iron Bar", qty: 1 }] },
    { id: 2, name: "Rough Dynamite", item_id: 1, qty: 2, reagents: [{ id: 2, name: "Iron Bar", qty: 1 }] }] }], names: {}, vendor: {}, overrides: {}, prices: { 5: { 1: [1, 1, 1, 9], 2: [1, 1, 1, 9] } } };
  const r = computeRows(d, { house: 5, profession: "Engineering", buyBasis: "p25", sellBasis: "p25", cut: 0, rankBy: "profit", search: "", tier: "", maxSkill: 0, minListings: 0 });
  const g = r.find((x) => x.name === "Iron Grenade"), y = r.find((x) => x.name === "Rough Dynamite");
  check("what a craft makes 2 to 4 of counts as 3 and says 2 to 4", g && g.profit === 2 && g.made === "2 to 4" && y.made === "2" && y.profit === 1, [g, y]);
}
console.log("leveling: " + (fails ? fails + " failed" : "all passed"));
process.exit(fails ? 1 : 0);
