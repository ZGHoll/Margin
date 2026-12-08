// The Upload page (site/upload.js): a MarginScanner.lua from Margin Tools 1.7.22+ carries who you are
// (["sync"] = "h=...;p=...;k=..."). The page reads it to sync you, and takes it out of what's sent: your auction house,
// professions and class stay on this device. Run with: node tests/site/test_upload.js (from the repo root).
"use strict";
const fs = require("fs");
const path = require("path");
const root = path.resolve(__dirname, "../..");
let fails = 0, passes = 0;
function check(name, ok, detail) { if (ok) passes++; else { fails++; console.log("FAIL: " + name + (detail !== undefined ? "  (" + detail + ")" : "")); } }
const src = fs.readFileSync(path.join(root, "site/upload.js"), "utf8");
function grab(from, to) {
  const a = src.indexOf(from), b = src.indexOf(to, a);
  if (a < 0 || b < 0) throw new Error("couldn't find " + from);
  return src.slice(a, b);
}
const parts = grab("var NODE =", "function codeReady") + grab("var SYNC =", "try {");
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

// the page has one Upload button and no "Sync" wording left
const html = fs.readFileSync(path.join(root, "site/upload.html"), "utf8");
check("one Upload button", (html.match(/id="go"/g) || []).length === 1 && />Upload<\/button>/.test(html));
check("titled Upload", /<h1>Upload<\/h1>/.test(html) && /<title>Upload - Margin<\/title>/.test(html));
const index = fs.readFileSync(path.join(root, "site/index.html"), "utf8");
check("header button says Upload", /id="syncBtn"[^]*?<span>Upload<\/span><\/a>/.test(index));
check("no Sync from game left", !/Sync from game/.test(html + index));
console.log(`test_upload.js: ${passes} passed, ${fails} failed`);
process.exit(fails ? 1 : 0);
