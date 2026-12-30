// The Upload page (site/upload.js): a MarginScanner.lua from Margin Tools 1.7.22+ carries who you are
// (["sync"] = "h=...;p=...;k=..."). The page reads it to sync you, and takes it out of what's sent: your auction house,
// professions and class stay on this device. Run with: node tests/site/test_upload.js (from the repo root).
"use strict";
const fs = require("fs");
const path = require("path");
const root = path.resolve(__dirname, "../..");
let fails = 0, passes = 0;
function check(name, ok, detail) { if (ok) passes++; else { fails++; console.log("FAIL: " + name + (detail !== undefined ? "  (" + detail + ")" : "")); } }
const src = fs.readFileSync(path.join(root, "site/sync.js"), "utf8");
function grab(from, to) {
  const a = src.indexOf(from), b = src.indexOf(to, a);
  if (a < 0 || b < 0) throw new Error("couldn't find " + from);
  return src.slice(a, b);
}
const parts = grab("var NODE =", "function codeReaderEnd") + grab("var SYNC =", "\n  // ---- trimFile");
const { codeToFile, fileSync, SYNC } = new Function(parts + "; return { codeToFile: codeToFile, fileSync: fileSync, SYNC: SYNC };")();

const file = 'MarginScannerDB = {\n["items"] = {\n"a",\n},\n["sync"] = "h=1:113;p=Tailoring:300,Enchanting:250;k=MAGE",\n["gold"] = {\n},\n}\n';
const c = fileSync(file);
check("the file's sync line is read", c && c.house && c.house.ruleset === "1" && c.house.house === "113", JSON.stringify(c && c.house));
check("professions from it", c && c.skills && c.skills.Tailoring === 300 && c.skills.Enchanting === 250, JSON.stringify(c && c.skills));
check("class from it", c && c.myClass === "MAGE", c && c.myClass);
const sent = file.replace(SYNC, "");
check("not sent: the sync line is taken out", !/sync|Tailoring|MAGE|113/.test(sent), sent);
check("the rest is sent as it was", /\["items"\]/.test(sent) && /\["gold"\]/.test(sent) && sent.length === file.length - '["sync"] = "h=1:113;p=Tailoring:300,Enchanting:250;k=MAGE",\n'.length);
check("an older file (no sync line): nothing to sync", fileSync('MarginScannerDB = {\n["items"] = {},\n}\n') === null);

// your level: the sync line's (2.0), or else the newest run of the same class
const run = (at, lv, cls) => '\t{\n\t["start"] = ' + at + ',\n\t["items"] = {\n\t[1] = 2,\n\t},\n\t["lvl"] = ' + lv + ',\n\t["cls"] = "' + cls + '",\n\t},\n';
const withRuns = (line) => 'MarginScannerDB = {\n["sync"] = "' + line + '",\n["gold"] = {\n["runs"] = {\n' + run(1800000300, 53, "MAGE") + run(1800000100, 50, "MAGE") + run(1800000900, 12, "PRIEST") + '},\n},\n}\n';
check("level from the sync line", fileSync(withRuns("h=1:113;p=Tailoring:300;k=MAGE;lv=54")).level === 54);
check("no level there: the newest run of your class", fileSync(withRuns("h=1:113;p=Tailoring:300;k=MAGE")).level === 53, fileSync(withRuns("h=1:113;p=Tailoring:300;k=MAGE")).level);
check("no runs of your class: no level", fileSync(withRuns("h=1:113;p=Tailoring:300;k=ROGUE")).level === 0);
check("a level that can't be is left out", codeToFile("MARGINUP1;h=1:113;lv=99").level === 0);

// trimFile (12/17/2026): only what Margin reads leaves your PC. The gold ledger, character names, mail and settings stay.
{
  const trimFile = new Function(grab("\n  // ---- trimFile", "function trimEnd") + "; return trimFile;")();
  const full = [
    'MarginScannerDB = {',
    '["items"] = {',
    '"1|Linen Cloth|1|0|5|0|Trade Goods|Cloth", -- [1]',
    'nil, -- [2]',
    '"3|Odd {brace} \\"quoted\\" name|1|0|5|0|x|y", -- [3]',
    '},',
    '["skills"] = {',
    '["i:14342"] = "Tailoring;250;trainer",',
    '},',
    '["scanned"] = 1800000000,',
    '["build"] = "1.15.7 (61256)",',
    '["sync"] = "h=1:113;p=Tailoring:300;k=MAGE",',
    '["welcomed"] = true,',
    '["debug"] = { ["x"] = "secret {",},',
    '["disenchant"] = {',
    '["d:10123"] = "3;10940:5:3",',
    '},',
    '["errors"] = {',
    '"2|1.8.4|1800000000|attempt to index nil {x}",',
    '},',
    '["usage"] = "ah:12,gold:5",',
    '["gold"] = {',
    '["drops"] = { { ["t"] = 1800000000, ["n"] = "Big Epic", ["q"] = 4, ["v"] = 100000, }, },',
    '["ahLine"] = "a1;20261201;20261229;;;1.2;;;;",',
    '["ledger"] = {',
    '["2026-12-17"] = {',
    '["Norilline Fyrwen"] = { ["ah"] = 120000, },',
    '},',
    '},',
    '["altCounts"] = { ["Lori Ninne"] = { [14047] = 20, }, },',
    '["nodes"] = {',
    '"1411,52.1,70.2,2447,1800000000",',
    '},',
    '["legs"] = {',
    '["felwood-1,10.0,20.0,30.0,40.0"] = "1,2",',
    '},',
    '["runs"] = {',
    '{',
    '["i"] = "Ragefire Chasm",',
    '["secs"] = 900,',
    '["items"] = { [2589] = 4, },',
    '},',
    '},',
    '["sales"] = {',
    '"1800000000,1,H,7054,1,60000",',
    '},',
    '["ahSeen"] = { ["1:113"] = "1800000000:2589,2592", },',
    '["board"] = "Thornwick",',
    '["mailWaiting"] = { ["Someone Else"] = 5, },',
    '["house"] = "1:113",',
    '},',
    '}',
    '',
  ].join("\n");
  const t = trimFile(full);
  check("trim: still a Margin file", /^MarginScannerDB = \{\n/.test(t) && t.trim().endsWith("}"), t);
  for (const keep of ['"1|Linen Cloth|', 'Odd {brace} \\"quoted\\" name', '["i:14342"]', '["scanned"] = 1800000000', '["build"] = "1.15.7 (61256)"',
    '["d:10123"]', 'attempt to index nil {x}', '["usage"] = "ah:12,gold:5"', '"1411,52.1,70.2,2447,1800000000"', '["felwood-1,10.0,20.0,30.0,40.0"]',
    '["i"] = "Ragefire Chasm"', '[2589] = 4', '"1800000000,1,H,7054,1,60000"', '["1:113"] = "1800000000:2589,2592"', '["board"] = "Thornwick"'])
    check("trim keeps " + keep, t.includes(keep), t);
  for (const gone of ["ahLine", "a1;2026", "drops", "Big Epic", "ledger", "Norilline", "Lori Ninne", "altCounts", "mailWaiting", "Someone Else", "welcomed", "debug", "secret", '["sync"]', "MAGE", '["house"]'])
    check("trim leaves out " + gone, !t.includes(gone), t);
  // braces balance, so the file still reads as one table
  const bal = t.replace(/"(?:[^"\\]|\\.)*"/g, "").split("").reduce((d, ch) => d + (ch === "{") - (ch === "}"), 0);
  check("trim: braces balance", bal === 0, bal);
  check("trim: not a Margin file", trimFile("hello") === null);
  check("trim: an empty file", trimFile("MarginScannerDB = {\n}\n") === "MarginScannerDB = {\n}\n");
  // the addon keeps ahSeen at the top of the file, not in gold (it was dropped from every file upload, 12/17-12/20)
  const topSeen = trimFile('MarginScannerDB = {\n["ahSeen"] = {\n["Stormrage|Horde"] = "1800000000:2589,2592",\n},\n["ledger"] = {},\n}\n');
  check("trim keeps ahSeen at the top", topSeen.includes('["Stormrage|Horde"] = "1800000000:2589,2592"') && !topSeen.includes("ledger"), topSeen);
  // Share with Margin off: what was saved before stays home too (audit 12/20/2026)
  const shareOff = 'MarginScannerDB = {\n["usage"] = "ah=3",\n["gold"] = {\n["nodeLog"] = false,\n["recordClass"] = false,\n' +
    '["nodes"] = {\n"1429,40.5,60.2,2770,1797000000",\n},\n["skins"] = {\n"1452,52.4,14.9,7431,57,1798600000,8170*2",\n},\n["sales"] = {\n"1797000000,1,a,2770,20,1500",\n},\n' +
    '["runs"] = {\n{\n["i"] = "Scholomance",\n["cls"] = "MAGE",\n["secs"] = 2000,\n},\n},\n},\n}\n';
  const so = trimFile(shareOff);
  check("trim: share off leaves out spots, sales and counts", !/nodes|skins|sales|usage|2770|7431/.test(so), so);
  check("trim: class off leaves the class out of runs", !/MAGE/.test(so) && /Scholomance/.test(so), so);
  const shareOn = shareOff.replace('["nodeLog"] = false', '["nodeLog"] = true').replace('["recordClass"] = false', '["recordClass"] = true');
  const sn = trimFile(shareOn);
  check("trim: share on keeps them", /1429,40\.5/.test(sn) && /MAGE/.test(sn) && /usage/.test(sn), sn);
  // the upload service counts the same things in the trimmed file as in the whole one
  const wsrc = fs.readFileSync(path.join(root, "cloudflare/worker.js"), "utf8");
  const parseScan = new Function(wsrc.slice(wsrc.indexOf("function countLines"), wsrc.indexOf("// Contributor names")) + "; return parseScan;")();
  check("trim: the upload service reads the same", JSON.stringify(parseScan(t)) === JSON.stringify(parseScan(full)), JSON.stringify(parseScan(t)));
}

// the page has one Upload button and no "Sync" wording left
const html = fs.readFileSync(path.join(root, "site/upload.html"), "utf8");
check("one Upload button", (html.match(/id="go"/g) || []).length === 1 && />Upload<\/button>/.test(html));
check("titled Upload", /<h1>Upload<\/h1>/.test(html) && /<title>Upload - Margin<\/title>/.test(html));
const index = fs.readFileSync(path.join(root, "site/index.html"), "utf8");
check("header button says Upload", /id="syncBtn"[^]*?<span>Upload<\/span><\/a>/.test(index));
check("no Sync from game left", !/Sync from game/.test(html + index));
console.log(`test_upload.js: ${passes} passed, ${fails} failed`);
process.exit(fails ? 1 : 0);
