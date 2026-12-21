// Prints site/sync.js's trimFile(file) for the file named on the command line: what app/trim_test.go compares
// the app's Go port against, so the app and the site never send different things.
const fs = require("fs"), path = require("path");
const src = fs.readFileSync(path.join(__dirname, "..", "..", "site", "sync.js"), "utf8");
const a = src.indexOf("\n  // ---- trimFile"), b = src.indexOf("function trimEnd");
const trimFile = new Function(src.slice(a, b) + "; return trimFile;")();
const out = trimFile(fs.readFileSync(process.argv[2], "utf8"));
process.stdout.write(out === null ? "<null>" : out);
