// Where to skin (12/29/2026): a beast's skin and its own drops at the house's prices, and only as much of a drop at the
// auction house's price as a day of buyers takes. Run with: node tests/site/test_skins.js
const fs = require("fs"), path = require("path");
const { skinRows } = require("../../site/app.js");
let fails = 0;
const check = (name, ok, got) => { if (!ok) { fails++; console.log("FAIL: " + name + (got === undefined ? "" : "  (" + JSON.stringify(got) + ")")); } };
const near = (a, b) => Math.abs(a - b) < 1e-9;
const row = (p) => [p, p, p, 50];
const data = { prices: { 7: { 1: row(1), 2: row(0.5), 3: row(2) } }, overrides: {}, vendor: { 4: 0.3 } };
const sd = {
  beasts: { 10: { skin: { 1: 0.5, 9: 0.1 }, own: [[2, 0.2, 100], [4, 1, 200]] }, 11: { skin: { 1: 1 }, own: [[3, 0.5, 13]] } },
  grounds: [
    { id: "a", profession: "Skinning", nodes_per_hour: 100, skill: 100, beasts: [[10, 1]] },
    { id: "b", profession: "Skinning", nodes_per_hour: 80, skill: 50, beasts: [[10, 0.5], [11, 0.5]] },
  ],
};
const s = { house: "7", gBasis: "p25", gCut: 0.1 };
const by = (rows) => Object.fromEntries(rows.map((r) => [r.route.id, r]));
let all = by(skinRows(sd, data, s, null));
check("a skin and what it drops itself, after the cut", near(all.a.perNode, 0.45 + 0.2 * 0.45 + 0.02) && near(all.a.own, 0.2 * 0.45 + 0.02), all.a);
check("beasts by how many there are", near(all.b.perNode, 0.45 * 1.5 + 0.1 * 0.45 + 0.01 + 0.25 * 1.8), all.b);
check("an hour is beasts an hour times one", near(all.a.perHour, all.a.perNode * 100));
check("best first", skinRows(sd, data, s, null).map((r) => r.route.id).join("") === "ba");
check("a skin nobody lists is there, worth nothing", all.a.gives.length === 2 && all.a.gives[1].id === "9" && all.a.gives[1].v === 0, all.a.gives);
// sales: 40 an hour of item 3 at b (0.5 x 0.5 x 80 = 20), 5 sell a day; item 1 sells plenty
const sold = { 1: 500, 2: 1000, 3: 5 };
all = by(skinRows(sd, data, s, (i) => sold[i] || 0));
check("a drop that hardly sells: a day's worth at its price, the rest at the vendor's", near(all.b.own, 0.1 * 0.45 + 0.01 + 0.25 * (0.0013 + (1.8 - 0.0013) * 5 / 20)), all.b.own);
check("what sells isn't touched", near(all.a.perNode, 0.45 + 0.2 * 0.45 + 0.02));
all = by(skinRows(sd, data, s, () => 0));
check("nothing sold: only what a vendor pays", near(all.a.perNode, 0.2 * 0.01 + 0.02) && near(all.b.gives[0].v, 0), all.a);
all = by(skinRows(sd, data, s, () => null));
check("sales not known yet: as listed", near(all.a.perNode, 0.45 + 0.2 * 0.45 + 0.02));
check("a house without prices: no crash", skinRows(sd, data, { house: "8", gBasis: "p25", gCut: 0 }, () => 1).length === 2);
// every one on the house put up for a fortune: it counts as what it goes for at the other houses (01/01/2027, 82g an hour at level 5)
const hope = (p3, others) => ({ ...data, prices: Object.assign({ 7: { ...data.prices[7], 3: row(p3) } }, ...others.map((v, i) => ({ [20 + i]: { 3: row(v) } }))) });
const own = (d) => by(skinRows(sd, d, s, null)).b.own - 0.1 * 0.45 - 0.01;
check("8 times the middle price elsewhere or more: that middle price", near(own(hope(2, [0.01, 0.02, 0.05])), 0.25 * 0.02 * 0.9), own(hope(2, [0.01, 0.02, 0.05])));
check("under that: as listed here", near(own(hope(2, [0.2, 0.26, 0.4])), 0.25 * 1.8));
check("only two other houses have it: as listed here", near(own(hope(2, [0.01, 0.02])), 0.25 * 1.8));
// the real file
const real = JSON.parse(fs.readFileSync(path.join(__dirname, "../../site/skins.json"), "utf8"));
check("the file has the grounds, with loops, spots and known beasts", real.grounds.length >= 90 && real.grounds.every((g) => g.profession === "Skinning" && g.waypoints.length >= 3 && g.stands.length > 5 &&
  g.nodes_per_hour > 20 && g.beasts.every(([e]) => real.beasts[e]) && Math.abs(g.beasts.reduce((t, b) => t + b[1], 0) - 1) < 0.02));
check("no quest item among the skins", !Object.values(real.beasts).some((b) => b.skin["11512"]));
console.log(fails ? fails + " failed" : "all passed");
process.exit(fails ? 1 : 0);
