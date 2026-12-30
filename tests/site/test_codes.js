// Checks the codes that move between the site and Margin Tools: Send to Margin Tools (site -> game) and upload codes
// (game -> site). Run with: node tests/site/test_codes.js (from the repo root).
"use strict";
const fs = require("fs");
const path = require("path");
const root = path.resolve(__dirname, "../..");
let fails = 0, passes = 0;
function check(name, ok, detail) { if (ok) passes++; else { fails++; console.log("FAIL: " + name + (detail !== undefined ? "  (" + detail + ")" : "")); } }
function grab(file, from, to) {
  const src = fs.readFileSync(path.join(root, file), "utf8");
  const a = src.indexOf(from), b = src.indexOf(to, a);
  if (a < 0 || b < 0) throw new Error("couldn't find " + from + " in " + file);
  return src.slice(a, b);
}

// Send to Margin Tools (site/app.js)
const appSrc = grab("site/app.js", "function marginCode", "function sendButton");
const marginCodeIn = (region) => new Function("region", appSrc + "; return marginCode;")(region);
const marginCode = marginCodeIn("us");
const code = marginCode(113, [{ itemId: 14342, qty: 5 }, { itemId: null, qty: 1 }],
  [{ id: 14047, qty: 25, source: "auction" }, { id: 14341, qty: 5, source: "vendor" }, { id: 4291, qty: 5, source: "missing" }]);
check("site code format", code === "MARGIN1;house=113;make=14342x5;buy=14047x25,4291x5", code);
check("a European house isn't sent as a US one", marginCodeIn("eu")(113, [{ itemId: 14342, qty: 5 }], [{ id: 14047, qty: 25, source: "auction" }]) === "MARGIN1;house=eu:113;make=14342x5;buy=14047x25");
{
  const read = new Function(grab("site/sync.js", "var NODE =", "function codeReaderEnd") + "; return codeToFile;")();
  const us = read("MARGINUP1;v=2.0.4;h=1:113;p=Tailoring:300"), eu = read("MARGINUP1;v=2.0.5;h=eu:1:113;p=Tailoring:300");
  check("a US house from the addon", us && us.house.ruleset === "1" && us.house.house === "113" && us.house.side === undefined, JSON.stringify(us && us.house));
  check("a European one says so", eu && eu.house.ruleset === "1" && eu.house.house === "113" && eu.house.side === "eu", JSON.stringify(eu && eu.house));
  const kept = {}, box = { getItem: (k) => (k in kept ? kept[k] : null), setItem: (k, v) => { kept[k] = String(v); } };
  const remember = new Function("localStorage", grab("site/sync.js", "function rememberHouse", "function codeReaderEnd") + "; return rememberHouse;")(box);
  remember(us.house, us.skills); remember(eu.house, eu.skills);
  const s = JSON.parse(kept["forever-settings"]);
  check("each region's house is kept", s.houses["1"] === "113" && s.houses["eu:1"] === "113" && s.confirmed["eu:1"] === true && kept["margin-region"] === "eu", JSON.stringify(kept));
  remember(us.house, us.skills);
  check("a US one (every older addon says that) doesn't take you out of Europe", kept["margin-region"] === "eu");
}
check("only vendor materials: no code", marginCode(113, [], [{ id: 1, qty: 2, source: "vendor" }]) === null);

// Upload codes (site/sync.js, shared by the Upload page and the main page). A renamed function fails here instead of skipping its checks.
const upSrc = fs.readFileSync(path.join(root, "site/sync.js"), "utf8");
for (const need of ["function codeToFile", "rememberHouse", "skills"]) check("sync.js still has " + need, upSrc.includes(need));
{
  const codeToFile = new Function(grab("site/sync.js", "var NODE =", "function codeReaderEnd") + "; return codeToFile;")();
  const c = codeToFile("MARGINUP1;v=1.4.8;n=1411,52.1,70.2,2447,1800000000/2548,10.5,20.0,2770,1800000100/bad");
  check("upload code: good spots kept, bad dropped", c && c.count === 2, c && c.count);
  check("upload code: becomes a file the service reads", c && c.text.startsWith("MarginScannerDB = {") &&
    c.text.includes('["nodes"] = {\n"1411,52.1,70.2,2447,1800000000",\n'), c && c.text);
  check("not a code", codeToFile("hello") === null);
  // x=: what disenchants gave (to check Forever's odds), as the saved file's disenchant record
  const x = codeToFile("MARGINUP1;v=1.7.13;x=10123.3.10940:5:3,10938:1:1/bad.1");
  check("disenchant results read from a code", x && x.dex === 1 && x.text.indexOf('["d:10123"] = "3;10940:5:3,10938:1:1"') !== -1, x && x.text);
  // s=: auction sales from mail (12/09/2026); odd entries (quotes, wrong market letter) are dropped
  const sl = codeToFile('MARGINUP1;v=1.8.3;h=1:113;s=1800000000,1,H,7054,1,60000/1800000100,1,B,Bolt of Silk Cloth,20,90/1800000200,1,X,1,1,1/1800000300,1,H,a"b,1,1');
  check("sales read from a code, odd ones dropped", sl && sl.sales === 2 && sl.text.indexOf('["sales"] = {\n"1800000000,1,H,7054,1,60000",\n"1800000100,1,B,Bolt of Silk Cloth,20,90",\n},') !== -1, sl && sl.text);
  const so = codeToFile("MARGINUP1;v=1.8.3;s=1800000000,1,H,7054,1,60000");
  check("sales alone make a code worth sending", so && so.text && so.sales === 1, so);
  // sk=: beasts skinned (12/29/2026); odd ones are dropped, and they alone make a code worth sending
  const sk = codeToFile("MARGINUP1;v=2.1;sk=1452,52.4,14.9,7431,57,1798600000,8170*2+15408*1/1452,52.4,14.9,7431,57,1798600000,abc/1,2,3");
  check("skins read from a code, odd ones dropped", sk && sk.skins === 1 && sk.count === 0 && sk.text.indexOf('["skins"] = {\n"1452,52.4,14.9,7431,57,1798600000,8170*2+15408*1",\n},') !== -1, sk && sk.text);
  {
    const h = codeToFile("MARGINUP1;v=1.4.8;h=1:113;n=1411,52.1,70.2,2447,1800000000");
    check("upload code: carries the house", h && h.house && h.house.ruleset === "1" && h.house.house === "113", JSON.stringify(h && h.house));
    const only = codeToFile("MARGINUP1;v=1.4.8;h=1:113");
    check("upload code: house only, nothing to upload", only && only.text === null && only.house.house === "113");
    const er = codeToFile("MARGINUP1;v=1.5.0;h=1:113;e=2*1.5.0*1800000000*MarginShop.lua:9: oops~bad*x~1*1.5.0*1800000001*a\"b");
    check("upload code: errors read, junk dropped", er && er.errors === 1 && er.text.includes('["errors"] = {\n"2|1.5.0|1800000000|MarginShop.lua:9: oops",\n'), er && er.text);
    {
      const sk = codeToFile("MARGINUP1;v=1.4.8;h=1:113;p=Tailoring:175,First Aid:225,<b>:1");
      check("upload code: professions read, junk ignored", sk && sk.skills && sk.skills.Tailoring === 175 && sk.skills["First Aid"] === 225 && Object.keys(sk.skills).length === 2, JSON.stringify(sk && sk.skills));
      const kc = codeToFile("MARGINUP1;v=1.7.16;h=1:113;p=Tailoring:300;k=MAGE");
      const kb = codeToFile("MARGINUP1;v=1.7.16;h=1:113;p=Tailoring:300;k=<script>");
      check("upload code: class read, junk ignored", kc && kc.myClass === "MAGE" && kb && !kb.myClass, kc && kc.myClass);
      const lg = codeToFile("MARGINUP1;v=1.7.5;l=1423-h,52.1,70.2,55.0,71.3,2,0/x\"],1,1/1423-m,1.0,2.0,3.0,4.0,0,3");
      check("upload code: route legs read, junk dropped", lg && lg.legs === 2 && lg.text.includes('["legs"] = {\n["1423-h,52.1,70.2,55.0,71.3"] = "2,0",\n["1423-m,1.0,2.0,3.0,4.0"] = "0,3",\n},'), lg && lg.text);
    }
  }
}
// Dungeon runs in a code (r=, Margin Tools 1.9.2): the same runs block a saved file has, for the leaderboards
{
  const codeToFile = new Function(grab("site/sync.js", "var NODE =", "function codeReaderEnd") + "; return codeToFile;")();
  const c = codeToFile("MARGINUP1;v=1.9.2;h=1:113;r=Ragefire Chasm,,389,1800000000,900,840,5,16,1234,12,50000,40000,,,PRIEST,1:113," +
    "Taragaman the Hungerer+Bazzalan,2589:12+774:1,Zach Holl*PRIEST*h+A%22b*MAGE*/Dire Maul,Dire Maul%3A East,,,1500,,,,,,,,,,,avg,,,/" +
    "too,few/Bad,,1,2,x,,,,,,,,,,,,,,/Wailing%ZZ,,1,2,3,,,,,,,,,,,,,,;b=Su%C3%B1n");
  check("runs: good ones kept, bad dropped", c && c.runs === 2, c && c.runs);
  check("runs: the file's runs block", c && c.text.includes('["runs"] = {\n{\n\t["i"] = "Ragefire Chasm",\n\t["id"] = 389,') &&
    c.text.includes('\t["clear"] = 840,') && c.text.includes('\t["b"] = {\n\t"Taragaman the Hungerer",') &&
    c.text.includes('\t[2589] = 12,') && c.text.includes('\t["house"] = "1:113",'), c && c.text);
  check("runs: party names kept, a quote in one drops it", c && c.text.includes('"Zach Holl;PRIEST;h"') && !c.text.includes("A\"b"), c && c.text);
  check("runs: a wing", c && c.text.includes('\t["w"] = "Dire Maul: East",'), c && c.text);
  check("runs: the leaderboard name", c && c.text.includes('["board"] = "Su\u00f1n",'), c && c.text);
  const eu = codeToFile("MARGINUP1;v=2.0.8;h=eu:1:113;r=Ragefire Chasm,,,,900,,,,,,,,,,PRIEST,eu:1:113,,,/Ragefire Chasm,,,,901,,,,,,,,,,PRIEST,eu:avg,,,/Ragefire Chasm,,,,902,,,,,,,,,,PRIEST,xx:1:113,,,");
  check("runs: a European one says so", eu && eu.runs === 3 && eu.text.includes('["house"] = "eu:1:113",') && eu.text.includes('["house"] = "eu:avg",') && !eu.text.includes("xx:"), eu && eu.text);
  const only = codeToFile("MARGINUP1;v=1.9.2;r=Ragefire Chasm,,,,900,,,,,,,,,,,,,,");
  check("runs alone are sent", only && only.text && only.runs === 1, only);
}
console.log("test_codes.js: " + passes + " passed, " + fails + " failed");
process.exit(fails ? 1 : 0);
