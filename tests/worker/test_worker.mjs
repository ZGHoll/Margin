// Upload service checks: runs cloudflare/worker.js in Node with a stand-in for its storage (no Cloudflare needed).
import { readFileSync, writeFileSync, mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const tmp = join(mkdtempSync(join(tmpdir(), "mw-")), "worker.mjs");
writeFileSync(tmp, readFileSync(join(here, "../../cloudflare/worker.js"), "utf8"));
const worker = (await import(tmp)).default;

const store = new Map();
const env = { PULL_KEY: "test", SCANS: {
  get: async (k) => (store.has(k) ? store.get(k) : null),
  put: async (k, v) => { store.set(k, v); },
  list: async ({ prefix } = {}) => ({ keys: [...store.keys()].filter((k) => !prefix || k.startsWith(prefix)).map((name) => ({ name })), list_complete: true }),
  delete: async (k) => { store.delete(k); },
} };

let passed = 0, failed = 0;
function check(name, ok, extra) { if (ok) passed++; else { failed++; console.log("FAIL " + name, extra === undefined ? "" : extra); } }
async function upload(text, ip = "1.2.3.4") {
  const r = await worker.fetch(new Request("https://w.test/upload", { method: "POST", body: text,
    headers: { Origin: "https://margintools.app", "CF-Connecting-IP": ip, "Content-Length": String(text.length) } }), env);
  return { status: r.status, body: await r.json() };
}

const code = (n) => 'MarginScannerDB = {\n["fromCode"] = 1,\n["gold"] = {\n["nodes"] = {\n"1415,0.5,0.5,2447,' + (1800000000 + n) + '",\n},\n},\n}\n';
const errorsOnly = 'MarginScannerDB = {\n["fromCode"] = 1,\n["errors"] = {\n"2|1.5.0|1800000000|MarginShop.lua:9: oops",\n},\n["gold"] = {\n["nodes"] = {\n},\n},\n}\n';
const file = 'MarginScannerDB = {\n["gold"] = {\n["nodes"] = {\n"1415,0.4,0.4,2447,1800000100",\n},\n},\n}\n';

let r = await upload("hello");
check("junk refused", r.status === 400, r);
r = await upload(code(1));
check("code accepted", r.status === 200 && r.body.ok, r);
r = await upload(file);
check("file right after a code still accepted", r.status === 200 && r.body.ok, r);
r = await upload(code(2));
check("second code within 10 minutes waits", r.status === 429 && /code/.test(r.body.error), r);
r = await upload(errorsOnly, "5.6.7.8");
check("error notes alone accepted", r.status === 200 && r.body.ok, r);
const legsOnly = 'MarginScannerDB = {\n["fromCode"] = 1,\n["gold"] = {\n["legs"] = {\n["1423-h,52.1,70.2,55.0,71.3"] = "2,0",\n},\n["nodes"] = {\n},\n},\n}\n';
r = await upload(legsOnly, "6.6.6.6");
check("route legs alone accepted", r.status === 200 && r.body.ok, r);
r = await upload(code(1), "9.9.9.9");
check("same code twice is a duplicate", r.status === 200 && r.body.duplicate, r);
r = await worker.fetch(new Request("https://w.test/health"), env);
check("health check", r.status === 200);
r = await worker.fetch(new Request("https://w.test/pull?since="), env);
check("pull needs the key", r.status === 401 || r.status === 403, r.status);

// site error reports: stored once per kind of error with a count; read back only with the key
async function err(body, ip = "5.5.5.5") {
  const r = await worker.fetch(new Request("https://w.test/error", { method: "POST", body: JSON.stringify(body),
    headers: { Origin: "https://margintools.app", "CF-Connecting-IP": ip } }), env);
  return r.status;
}
check("error report accepted", (await err({ msg: "TypeError: x is null", src: "https://margintools.app/app.js?v=abc", line: 12, col: 3 })) === 200);
await err({ msg: "TypeError: x is null", src: "https://margintools.app/app.js?v=def", line: 12, col: 3 }, "6.6.6.7");
check("empty report refused", (await err({ msg: "" })) === 400);
const er = await worker.fetch(new Request("https://w.test/errors", { headers: { Authorization: "Bearer test" } }), env);
const ej = await er.json();
check("same error: one entry, repeats within the hour not written again", ej.errors.length === 1 && ej.errors[0].count === 1 && ej.errors[0].src === "https://margintools.app/app.js", ej);
check("reports from other sites refused", (await worker.fetch(new Request("https://w.test/error", { method: "POST",
  body: JSON.stringify({ msg: "hi @everyone" }), headers: { Origin: "https://evil.example" } }), env)).status === 403);
const enot = await worker.fetch(new Request("https://w.test/errors"), env);
check("error list needs the key", enot.status === 401);
let limited = 0;
for (let i = 0; i < 45; i++) if ((await err({ msg: "spam " + i }, "9.9.9.1")) === 429) limited++;
check("one visitor's reports are capped per day", limited === 5, limited);
console.log(`test_worker.mjs: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
