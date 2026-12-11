// Error reports (app.js sendError): the site's own errors go up; browser add-ons and the browser's own injected
// scripts (Firefox on iPhone's __firefox__ reader mode, 12/11/2026) don't.
const fs = require("fs");
const src = fs.readFileSync(__dirname + "/../../site/app.js", "utf8");
const a = src.indexOf("    var errSent = {}"), b = src.indexOf('    window.addEventListener("error"');
const sent = [];
const location = { origin: "https://margintools.app", pathname: "/routes", hash: "#r=1&h=113" };
const navigator = { userAgent: "test", sendBeacon: (u, body) => sent.push(u) };
class Blob { constructor() {} }
const errorUrl = "x", siteVersion = "1";
eval(src.slice(a, b));
let fails = 0;
function check(name, ok) { if (!ok) { fails++; console.log("FAIL", name); } }
sendError("ReferenceError: Can't find variable: __firefox__", "https://margintools.app/routes#r=1&h=113", 1, 12, "");
sendError("TypeError: undefined is not an object (evaluating 'window.__firefox__.reader')", "https://margintools.app/routes", 1, 19, "");
check("Firefox on iPhone's injected script: not sent", sent.length === 0);
sendError("TypeError: x is undefined", "chrome-extension://abc/x.js", 1, 1, "");
check("an add-on's script: not sent", sent.length === 0);
sendError("TypeError: x is undefined", "https://margintools.app/app.js", 10, 2, "");
check("the site's own error: sent", sent.length === 1);
console.log(fails ? `test_errors: ${fails} failed` : "test_errors: all passed");
process.exit(fails ? 1 : 0);
