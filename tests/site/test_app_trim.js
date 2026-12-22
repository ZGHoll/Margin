// The Windows app (github.com/ZGHoll/margin-tools-app) sends exactly what the site's auto sync sends. Both are tested
// against the same files: tests/app/golden/*.want here, testdata/*.want there. When trimFile in site/sync.js changes on
// purpose, change trim.go in the app too and copy the new .want files to both.
const fs = require("fs"), path = require("path");
const root = path.join(__dirname, "..", "..");
const src = fs.readFileSync(path.join(root, "site", "sync.js"), "utf8");
const a = src.indexOf("\n  // ---- trimFile"), b = src.indexOf("function trimEnd");
const trimFile = new Function(src.slice(a, b) + "; return trimFile;")();
const dir = path.join(root, "tests", "app", "golden");
let passed = 0, failed = 0;
for (const f of fs.readdirSync(dir).filter((x) => x.endsWith(".lua"))) {
  const got = trimFile(fs.readFileSync(path.join(dir, f), "utf8"));
  const want = fs.readFileSync(path.join(dir, f.replace(/\.lua$/, ".want")), "utf8");
  if (got === want) passed++;
  else { failed++; console.log("FAIL: " + f + " isn't what the app sends any more"); }
}
if (passed + failed < 2) { failed++; console.log("FAIL: the golden files are missing"); }
console.log("test_app_trim.js: " + passed + " passed, " + failed + " failed");
process.exit(failed ? 1 : 0);
