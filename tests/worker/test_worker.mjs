// Upload service checks: runs cloudflare/worker.js in Node with a stand-in for its storage (no Cloudflare needed).
import { readFileSync, writeFileSync, mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const tmp = join(mkdtempSync(join(tmpdir(), "mw-")), "worker.mjs");
writeFileSync(tmp, readFileSync(join(here, "../../cloudflare/worker.js"), "utf8"));
const worker = (await import(pathToFileURL(tmp).href)).default;   // (a plain C:\ path won't import on Windows)

const store = new Map(), ttl = new Map();
const env = { PULL_KEY: "test", SCANS: {
  get: async (k) => (store.has(k) ? store.get(k) : null),
  put: async (k, v, o) => { store.set(k, v); if (o && o.expirationTtl) ttl.set(k, o.expirationTtl); else ttl.delete(k); },
  list: async ({ prefix } = {}) => ({ keys: [...store.keys()].filter((k) => !prefix || k.startsWith(prefix))
    .map((name) => (ttl.has(name) ? { name, expiration: 1 } : { name })), list_complete: true }),
  delete: async (k) => { store.delete(k); ttl.delete(k); },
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
const deOnly = 'MarginScannerDB = {\n["fromCode"] = 1,\n["disenchant"] = {\n["d:10123"] = "3;10940:5:3",\n},\n["gold"] = {\n["nodes"] = {\n},\n},\n}\n';
r = await upload(deOnly, "6.6.6.7");
check("disenchant results alone accepted", r.status === 200 && r.body.ok, r);
const usageOnly = 'MarginScannerDB = {\n["fromCode"] = 1,\n["usage"] = "ah:12,gold:5",\n["gold"] = {\n["nodes"] = {\n},\n},\n}\n';
r = await upload(usageOnly, "6.6.6.8");
check("what you used this week, alone, accepted", r.status === 200 && r.body.ok, r);
const salesOnly = 'MarginScannerDB = {\n["fromCode"] = 1,\n["sales"] = {\n"1800000000,1,H,7054,1,60000",\n},\n["gold"] = {\n["nodes"] = {\n},\n},\n}\n';
r = await upload(salesOnly, "6.6.6.10");
check("auction sales alone accepted", r.status === 200 && r.body.ok, r);
r = await upload('MarginScannerDB = {\n["gold"] = {\n["nodes"] = {\n},\n["skins"] = {\n"1452,52.4,14.9,7431,57,1798600000,8170*2",\n"1452,52.5,14.9,7431,57,1798600030,8170*1",\n},\n},\n}\n', "6.6.6.11");
check("skins alone accepted, and counted", r.status === 200 && r.body.ok && r.body.skins === 2 && r.body.nodes === 0, r);
const badUsage = 'MarginScannerDB = {\n["fromCode"] = 1,\n["usage"] = "<script>",\n["gold"] = {\n["nodes"] = {\n},\n},\n}\n';
r = await upload(badUsage, "6.6.6.9");
check("odd usage text: not counted (nothing to send)", r.status === 400, r);
const runsCode = 'MarginScannerDB = {\n["fromCode"] = 1,\n["gold"] = {\n["board"] = "Suln",\n["runs"] = {\n{\n\t["i"] = "Ragefire Chasm",\n\t["secs"] = 900,\n\t["clear"] = 840,\n\t["b"] = {\n\t"A",\n\t"B",\n\t},\n\t["items"] = {\n\t[2589] = 12,\n\t},\n\t},\n{\n\t["i"] = "Wailing Caverns",\n\t["secs"] = 600,\n\t["items"] = {\n\t},\n\t},\n},\n["nodes"] = {\n},\n},\n}\n';
r = await upload(runsCode, "6.6.6.11");
check("dungeon runs from a code: accepted and counted", r.status === 200 && r.body.ok && r.body.runs === 2, r);
// A saved file as the game writes it (no indent), a run's loot ahead of the item scan (12/21/2026)
const runFirst = 'MarginScannerDB = {\n["gold"] = {\n["runs"] = {\n{\n["i"] = "Zul\'Farrak",\n["items"] = {\n[3669] = 1,\n[818] = 1,\n},\n["secs"] = 69,\n},\n{\n["i"] = "Odd } \\" {",\n["b"] = {\n"A",\n},\n["secs"] = 70,\n},\n{\n["secs"] = 71,\n},\n},\n},\n'
  + '["items"] = {\nnil,\n"1,1,1,1,1,,One",\n[25] = "7,1,2,2,7,INVTYPE_WEAPON,Worn Shortsword",\n[35] = "9,1,2,2,10,INVTYPE_2HWEAPON,Bent Staff",\n},\n}\n';
r = await upload(runFirst, "6.6.6.12");
check("the item scan is counted, not a run's loot", r.body.items === 3, r);
check("every run is counted, whatever is in it", r.body.runs === 3, r);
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
// stored scans expire after 30 days; older ones stored without an expiry are removed a few at a time once copied
const scanKeys = [...store.keys()].filter((k) => k.startsWith("scan:"));
check("new scans are stored with an expiry", scanKeys.length > 0 && scanKeys.every((k) => ttl.get(k) === 30 * 86400), scanKeys.map((k) => ttl.get(k)));
const oldKey = (i) => "scan:" + String(Date.now() - 40 * 86400000 - i).padStart(14, "0") + "-old" + i;
for (let i = 0; i < 7; i++) store.set(oldKey(i), '{"key":"' + oldKey(i) + '"}');
const newest = [...store.keys()].filter((k) => k.startsWith("scan:")).sort().pop();
r = await worker.fetch(new Request("https://w.test/pull?since=" + encodeURIComponent(newest), { headers: { Authorization: "Bearer test" } }), env);
check("pull still answers", r.status === 200 && (await r.json()).ok);
const leftOld = [...store.keys()].filter((k) => k.includes("-old")).length;
check("old copied scans removed, 5 per pull", leftOld === 2, leftOld);
check("recent scans kept", scanKeys.every((k) => store.has(k)));
r = await worker.fetch(new Request("https://w.test/pull?since=", { headers: { Authorization: "Bearer test" } }), env);
check("nothing removed when nothing is copied yet", [...store.keys()].filter((k) => k.includes("-old")).length === 2);

// watchdog (Cloudflare cron every 30 minutes)
const { watchdog } = await import(pathToFileURL(tmp).href);
const calls = [];
const fakeFetch = (age) => async (url, opts) => {
  calls.push({ url, opts });
  if (String(url).includes("data.json")) return new Response(JSON.stringify({ updated: new Date(Date.UTC(2026, 11, 7, 12, 0) - age * 60000).toISOString() }));
  if (String(url).includes("api.github.com")) return new Response(null, { status: 204 });
  return new Response("ok");
};
const t = Date.UTC(2026, 11, 7, 12, 0);
const wenv = { SCANS: env.SCANS, DISCORD_ALERT_WEBHOOK_URL: "https://hook.test/x", GH_DISPATCH_TOKEN: "t" };
let w = await watchdog(wenv, t, fakeFetch(30));
check("fresh data: nothing done", w.ok && calls.length === 1, JSON.stringify(w));
calls.length = 0;
w = await watchdog(wenv, t, fakeFetch(180));
check("stale data: restarts the update", w.restarted === true && calls.some((c) => c.url.includes("update.yml/dispatches")), JSON.stringify(w));
const ping = calls.find((c) => c.url === "https://hook.test/x");
check("stale data: tells Discord, no pings", ping && /180 min old/.test(ping.opts.body) && JSON.parse(ping.opts.body).allowed_mentions.parse.length === 0, ping && ping.opts.body);
calls.length = 0;
w = await watchdog(wenv, t + 30 * 60000, fakeFetch(210));
check("still stale 30 minutes later: waits (once per 45 minutes)", w.waiting === true && calls.length === 1, JSON.stringify(w));
calls.length = 0;
store.delete("wd:last");
w = await watchdog({ SCANS: env.SCANS, DISCORD_ALERT_WEBHOOK_URL: "https://hook.test/x" }, t, fakeFetch(180));
check("no GitHub token: only tells Discord", !w.restarted && !calls.some((c) => c.url.includes("github")) && calls.some((c) => c.url === "https://hook.test/x"));
// one failed read isn't a stale site: it's tried again before anything is done
{
  const noWait = async () => {};
  let n = 0;
  const flaky = (fails, status) => async (url, opts) => {
    calls.push({ url, opts });
    if (String(url).includes("data.json")) { n++; if (n <= fails) { if (status) return new Response("x", { status }); throw new Error("blip"); }
      return new Response(JSON.stringify({ updated: new Date(t - 20 * 60000).toISOString() })); }
    if (String(url).includes("api.github.com")) return new Response(null, { status: 204 });
    return new Response("ok");
  };
  store.delete("wd:last"); calls.length = 0; n = 0;
  let r = await watchdog(wenv, t, flaky(1), noWait);
  check("one failed read, then fine: nothing restarted or posted", r.ok && !calls.some((c) => c.url.includes("github") || c.url.includes("hook.test")), JSON.stringify(r));
  store.delete("wd:last"); calls.length = 0; n = 0;
  r = await watchdog(wenv, t, flaky(2, 503), noWait);
  check("two failed reads, then fine: nothing done", r.ok && calls.filter((c) => String(c.url).includes("data.json")).length === 3);
  store.delete("wd:last"); calls.length = 0; n = 0;
  r = await watchdog(wenv, t, flaky(9, 522), noWait);
  const msg = calls.find((c) => c.url === "https://hook.test/x");
  check("three failed reads: restarts and says why", r.restarted === true && msg && /couldn't be read 3 times \(HTTP 522\)/.test(msg.opts.body), msg && msg.opts.body);
  let waited = 0;
  store.delete("wd:last"); calls.length = 0; n = 0;
  await watchdog(wenv, t, flaky(9), async (ms) => { waited += ms; });
  check("waits 15 s between tries (30 s in all)", waited === 30000, waited);
}
// "Is your consumable missing?": from the site only, item required, bots' hidden field ignored, a daily limit,
// the same item and spec once with a count, read back only with the key
{
  const sug = async (body, ip = "7.7.7.7", origin = "https://margintools.app") => (await worker.fetch(new Request("https://w.test/suggest",
    { method: "POST", body: JSON.stringify(body), headers: { Origin: origin, "CF-Connecting-IP": ip } }), env)).status;
  check("suggestion accepted", (await sug({ item: "Juju Power", spec: "Fury Warrior", note: "we use it\nevery raid" })) === 200);
  check("same item and spec again: counted", (await sug({ item: "juju power", spec: "fury warrior" }, "7.7.7.8")) === 200);
  check("no item: refused", (await sug({ item: " ", spec: "x" })) === 400);
  check("from another site: refused", (await sug({ item: "x y" }, "7.7.7.9", "https://evil.example")) === 403);
  const before = [...store.keys()].filter((k) => k.startsWith("sug:")).length;
  check("a bot's hidden field: thanked, not kept", (await sug({ item: "Spam", hp: "x" })) === 200 &&
    [...store.keys()].filter((k) => k.startsWith("sug:")).length === before);
  let lim = 0;
  for (let i = 0; i < 7; i++) if ((await sug({ item: "Thing " + i }, "8.8.8.1")) === 429) lim++;
  check("five a day from one person", lim === 2, lim);
  const sr = await worker.fetch(new Request("https://w.test/suggestions", { headers: { Authorization: "Bearer test" } }), env);
  const sj = await sr.json();
  const juju = sj.suggestions.find((x) => x.item === "Juju Power");
  check("listed once with a count, note on one line, no backticks", juju && juju.count === 2 && juju.note === "we use it every raid", juju);
  check("list needs the key", (await worker.fetch(new Request("https://w.test/suggestions"), env)).status === 401);
  check("no webhook: not marked posted (the hourly update posts it)", !juju.posted);
  // with the alerts webhook: a new suggestion goes to Discord at once, without pings; a repeat doesn't post again
  const posts = [];
  const realFetch = globalThis.fetch;
  globalThis.fetch = async (url, init) => { posts.push({ url: String(url), body: JSON.parse(init.body) }); return new Response(null, { status: 204 }); };
  const envH = { ...env, DISCORD_ALERT_WEBHOOK_URL: "https://hook.test/s" };
  const sugH = async (body, ip) => (await worker.fetch(new Request("https://w.test/suggest",
    { method: "POST", body: JSON.stringify(body), headers: { Origin: "https://margintools.app", "CF-Connecting-IP": ip } }), envH)).status;
  await sugH({ item: "Elixir of Ferocity", spec: "Beast Mastery Hunter", note: "@everyone one a night" }, "9.9.9.1");
  await sugH({ item: "Elixir of Ferocity", spec: "Beast Mastery Hunter" }, "9.9.9.2");
  globalThis.fetch = realFetch;
  check("new suggestion posted to Discord once, at once", posts.length === 1 && posts[0].url === "https://hook.test/s" &&
    posts[0].body.content === "Missing raid consumable request: \u201cElixir of Ferocity\u201d for \u201cBeast Mastery Hunter\u201d. Under review!\nNote: @everyone one a night\nReview: <https://margintools.app/review>", posts);
  check("Discord post can't ping anyone", posts[0] && JSON.stringify(posts[0].body.allowed_mentions) === '{"parse":[]}');
  const sj2 = await (await worker.fetch(new Request("https://w.test/suggestions", { headers: { Authorization: "Bearer test" } }), env)).json();
  const fer = sj2.suggestions.find((x) => x.item === "Elixir of Ferocity");
  check("posted one is marked, so the hourly update skips it", fer && fer.posted === 1 && fer.count === 2, fer);
}

// ---- the review page: Suln approves or rejects requests with REVIEW_KEY
{
  const renv = { ...env, REVIEW_KEY: "four random words here" };
  const rv = async (method, body, key, ip = "5.5.5.5") => {
    const r = await worker.fetch(new Request("https://w.test/review", { method, body: body ? JSON.stringify(body) : undefined,
      headers: { Origin: "https://margintools.app", "CF-Connecting-IP": ip, ...(key ? { Authorization: "Bearer " + key } : {}) } }), renv);
    return { status: r.status, body: await r.json(), cors: r.headers.get("Access-Control-Allow-Headers") || "" };
  };
  const pre = await worker.fetch(new Request("https://w.test/review", { method: "OPTIONS", headers: { Origin: "https://margintools.app" } }), renv);
  check("review: the page may send its key (CORS)", /Authorization/.test(pre.headers.get("Access-Control-Allow-Headers") || ""));
  check("review: no key, no list", (await rv("GET", null, null, "6.6.6.1")).status === 401);
  check("review: wrong key, no list", (await rv("GET", null, "nope", "6.6.6.1")).status === 401);
  check("review: no REVIEW_KEY set: nobody gets in", (await worker.fetch(new Request("https://w.test/review",
    { headers: { Authorization: "Bearer ", "CF-Connecting-IP": "6.6.6.2" } }), env)).status === 401);
  for (let i = 0; i < 10; i++) await rv("GET", null, "guess" + i, "6.6.6.3");
  const locked = await rv("GET", null, "four random words here", "6.6.6.3");
  check("review: 10 wrong keys a day from one address and it stops answering, even the right key", locked.status === 429, locked.status);
  const list = await rv("GET", null, "four random words here");
  check("review: right key lists the requests", list.status === 200 && list.body.ok && list.body.requests.length >= 2, list.status);
  const fer = list.body.requests.find((x) => x.item === "Elixir of Ferocity");
  const bad = await rv("POST", { sig: fer.sig, action: "approve", name: "Elixir of Ferocity", kind: "candy", spec: "Hunter|Beast Mastery" }, "four random words here");
  check("review: a made-up kind is refused", bad.status === 400 && /kind/.test(bad.body.error));
  const bad2 = await rv("POST", { sig: fer.sig, action: "approve", name: "Elixir of Ferocity", kind: "elixir", spec: "<b>|x" }, "four random words here");
  check("review: a bad spec is refused", bad2.status === 400);
  const bad3 = await rv("POST", { sig: "zz", action: "approve" }, "four random words here");
  check("review: a bad request id is refused", bad3.status === 400);
  const ok = await rv("POST", { sig: fer.sig, action: "approve", name: "Elixir of Ferocity", id: 250350, kind: "elixir", spec: "Hunter|*", per: 0 }, "four random words here");
  check("review: approve saves what to add", ok.status === 200 && ok.body.request.status === "approved" &&
    JSON.stringify(ok.body.request.add) === JSON.stringify({ name: "Elixir of Ferocity", id: 250350, kind: "elixir", spec: "Hunter|*" }), ok.body);
  check("review: approved ones are kept for good (no 90-day expiry)", !ttl.has("sug:" + fer.sig));
  const pulled = await (await worker.fetch(new Request("https://w.test/suggestions", { headers: { Authorization: "Bearer test" } }), env)).json();
  check("review: the hourly update sees the approval", pulled.suggestions.some((x) => x.sig === fer.sig && x.status === "approved" && x.add.id === 250350));
  // someone asks for it again after approval: still approved, still kept
  await worker.fetch(new Request("https://w.test/suggest", { method: "POST", body: JSON.stringify({ item: "Elixir of Ferocity", spec: "Beast Mastery Hunter" }),
    headers: { Origin: "https://margintools.app", "CF-Connecting-IP": "7.7.7.7" } }), env);
  const again = JSON.parse(store.get("sug:" + fer.sig));
  check("review: asked again after approval: stays approved and kept", again.status === "approved" && !ttl.has("sug:" + fer.sig) && again.count === 3, again);
  const other = list.body.requests.find((x) => x.sig !== fer.sig);
  const no = await rv("POST", { sig: other.sig, action: "reject" }, "four random words here");
  check("review: reject", no.status === 200 && no.body.request.status === "rejected" && ttl.get("sug:" + other.sig) === 90 * 86400);
  const back = await rv("POST", { sig: fer.sig, action: "undo" }, "four random words here");
  check("review: back to waiting drops what to add, and expires again in 90 days", back.body.request.status === "new" && !back.body.request.add && ttl.has("sug:" + fer.sig));
  const gone = await rv("POST", { sig: "0123456789abcdef", action: "reject" }, "four random words here");
  check("review: a request that's gone says so", gone.status === 404);
}
// names in any alphabet: the site sends them URI-encoded (a header can't carry "Łukasz"); older pages send them plain
{
  const nm = async (header, ip) => (await (await worker.fetch(new Request("https://w.test/upload", { method: "POST",
    body: 'MarginScannerDB = {\n["gold"] = {\n["nodes"] = {\n"1415,0.3,0.3,2447,' + (1800000200 + ip.length) + '",\n},\n},\n}\n',
    headers: { Origin: "https://margintools.app", "CF-Connecting-IP": ip, "X-Contributor": header } }), env)).json());
  const newest = () => { const k = [...store.keys()].filter((x) => x.startsWith("scan:")).sort().pop(); return JSON.parse(store.get(k)).name; };
  const enc = await nm(encodeURIComponent("Łukasz"), "9.9.9.1");
  const encName = newest();
  check("name: an encoded name in any alphabet", enc.ok && encName === "Łukasz", encName);
  await new Promise((r) => setTimeout(r, 5));   // (a new key: they're by the millisecond)
  const plain = await nm("Zach", "9.9.9.22");
  const plainName = newest();
  check("name: a plain name from an older page", plain.ok && plainName === "Zach", plainName);
  await new Promise((r) => setTimeout(r, 5));
  const pct = await nm("100%", "9.9.9.333");
  check("name: a bare % isn't an error", pct.ok, pct);
  await new Promise((r) => setTimeout(r, 5));
  const cleared = await nm("", "9.9.9.4444");
  check("name: an empty one from the site clears it", cleared.ok && newest() === "", newest());
  await new Promise((r) => setTimeout(r, 5));
  const app = await upload('MarginScannerDB = {\n["gold"] = {\n["nodes"] = {\n"1415,0.3,0.3,2447,1800000300",\n},\n},\n}\n', "9.9.9.5");
  check("name: none sent at all (the Windows app) says nothing about it", app.body.ok && newest() === null, newest());
}
// KV's free writes used up: a plain message, and nothing half-stored
{
  const keepPut = env.SCANS.put;
  env.SCANS.put = async () => { throw new Error("KV put() limit exceeded for the day."); };
  const full = await upload(code(9100), "8.8.1.1");
  env.SCANS.put = keepPut;
  check("quota used up: a plain 'full for today' message", full.status === 503 && /full for today/.test(full.body.error), full);
  const again = await upload(code(9100), "8.8.1.1");
  check("and it isn't counted as sent: tomorrow's try goes through", again.status === 200 && again.body.ok, again);
  const soon = await upload(code(9101), "8.8.1.1");
  check("the 10-minute limit holds from memory too", soon.status === 429, soon);
}
// Cloudflare's rate limiter, when bound
{
  env.UPLOAD_LIMIT = { limit: async () => ({ success: false }) };
  const r = await upload(code(9200), "8.8.2.2");
  check("rate limiter says no: refused before anything is stored", r.status === 429 && /Too many uploads/.test(r.body.error), r);
  env.UPLOAD_LIMIT = { limit: async () => { throw new Error("blip"); } };
  const r2 = await upload(code(9201), "8.8.2.3");
  check("a limiter hiccup doesn't block uploads", r2.status === 200, r2);
  delete env.UPLOAD_LIMIT;
}
// ---- "Connect this browser" (the Windows app): only someone with the secret can write or remove, anyone with the id reads
{
  const { createHash } = await import("node:crypto");
  const secret = "ab".repeat(32), id = createHash("sha256").update(secret).digest("hex").slice(0, 32);
  let puts = 0;
  const realPut = env.SCANS.put;
  env.SCANS.put = async (...a) => { puts++; return realPut(...a); };
  const me = async (method, body, key = secret, at = id, ip = "8.8.4.4") => {
    const r2 = await worker.fetch(new Request("https://w.test/me/" + at, { method, body: body === undefined ? undefined : typeof body === "string" ? body : JSON.stringify(body),
      headers: { ...(key ? { Authorization: "Bearer " + key } : {}), "CF-Connecting-IP": ip, Origin: "https://margintools.app" } }), env);
    return { status: r2.status, body: await r2.json(), head: r2.headers };
  };
  const now = Date.now(), mine = "h=1:113;p=Tailoring:300,First Aid:225;k=PRIEST;lv=57";
  let m = await me("GET", undefined, null);
  check("me: nothing there before it's connected", m.status === 404, m);
  m = await me("PUT", { me: mine, sent: now }, null);
  check("me: no secret, no writing", m.status === 401 && puts === 0, m);
  m = await me("PUT", { me: mine, sent: now }, "cd".repeat(32));
  check("me: another secret can't write here", m.status === 401 && puts === 0, m);
  m = await me("PUT", { me: mine, sent: now, runs: [1800000000], name: "Somebody" });
  check("me: the app writes", m.status === 200 && puts === 1, m);
  check("me: gone by itself after 90 days", ttl.get("me:" + id) === 90 * 86400, ttl.get("me:" + id));
  m = await me("GET", undefined, null);
  check("me: the site reads it with the id alone", m.status === 200 && m.body.me === mine && m.body.sent === now, m);
  check("me: nothing else that was sent is kept", store.get("me:" + id) === JSON.stringify({ me: mine, sent: now }), store.get("me:" + id));
  check("me: never a remembered answer", m.head.get("Cache-Control") === "no-store" && m.head.get("Access-Control-Allow-Origin") === "https://margintools.app");
  check("me: the secret is never stored or given back", ![...store.values()].some((v) => String(v).includes(secret)) && !JSON.stringify(m.body).includes(secret));
  m = await me("PUT", { me: mine, sent: now });
  check("me: the same again costs no write", m.body.same === true && puts === 1, m);
  m = await me("PUT", { me: "h=eu:1:113;k=MAGE;name=Somebody;gold=5;p=<b>:3;lv=61;constructor=x;__proto__=y", sent: now });
  check("me: parts it doesn't know, or that look wrong, are dropped", m.status === 200 && JSON.parse(store.get("me:" + id)).me === "h=eu:1:113;k=MAGE", store.get("me:" + id));
  m = await me("PUT", { me: "name=Somebody", sent: now });
  check("me: nothing useful is refused", m.status === 400, m);
  for (const [name, bad] of [["not JSON", "{"], ["null", "null"], ["a list", "[]"], ["a number", "5"], ["a part that isn't text", { me: { k: 1 } }]]) {
    m = await me("PUT", bad);
    check("me: " + name + " never breaks it", m.status === 400 || m.status === 200, m);
  }
  m = await me("PUT", "x".repeat(10300));
  check("me: too much is refused", m.status === 413, m);
  m = await me("PUT", { me: "k=ROGUE", sent: now + 9e9 });
  check("me: a time in the future becomes now", JSON.parse(store.get("me:" + id)).sent <= Date.now(), store.get("me:" + id));
  // "Add my auction house gold to it": the addon's own line, kept whole or not at all
  const gold = (await import("node:fs")).readFileSync(new URL("../fixtures/ahline.txt", import.meta.url), "utf8").trim(), kept = () => JSON.parse(store.get("me:" + id));
  puts = 0;
  m = await me("PUT", { me: mine, sent: now, gold }, secret, id, "6.6.6.1");
  check("me: the auction house line is kept", m.status === 200 && kept().gold === gold && puts === 1, m);
  m = await me("GET", undefined, null);
  check("me: and the site reads it", m.body.gold === gold && m.body.me === mine, Object.keys(m.body));
  m = await me("PUT", { me: mine, sent: now, gold }, secret, id, "6.6.6.1");
  check("me: the same line again costs no write", m.body.same === true && puts === 1, m);
  const part = (n, v) => gold.split(";").map((x, i) => (i === n ? v : x)).join(";");
  for (const [what, bad] of [["a name in it", gold + ";Somebody"], ["another kind of line", part(0, "a2")], ["no such month", part(1, "20261327")], ["starting after its end", part(1, "20270101")], ["markup", part(6, "<b>")],
    ["a word for a sum", part(4, "gold")], ["more than a year of days", part(5, ",".repeat(366))], ["eleven items", part(9, Array(11).fill("s1.1.1").join(","))], ["a comma too many", part(9, "s1.1.1,")], ["too long", part(5, "a".repeat(8100))], ["not text", { a: 1 }], ["a list", [gold]]]) {
    m = await me("PUT", { me: mine, sent: now, gold: bad }, secret, id, "6.6.6." + what.length);
    check("me: gold with " + what + " isn't kept", m.status === 200 && kept().gold === undefined && kept().me === mine, store.get("me:" + id));
    await me("PUT", { me: mine, sent: now, gold }, secret, id, "6.6.6." + what.length);
  }
  m = await me("PUT", { me: mine, sent: now, gold: part(5, Array(366).fill("zzzzz.zzzzz").join(",")) }, secret, id, "6.6.7.1");
  check("me: a full year of big days fits", m.status === 200 && kept().gold.length > 4400, m);
  m = await me("PUT", { me: mine, sent: now }, secret, id, "6.6.7.1");
  check("me: switched off again, it's gone at once", m.status === 200 && kept().gold === undefined && !(await me("GET", undefined, null)).body.gold, store.get("me:" + id));
  puts = 0;
  let last;
  for (let i = 1; i <= 30; i++) last = await me("PUT", { me: "k=ROGUE;lv=" + i, sent: now }, secret, id, "9.9.9.9");
  check("me: a flood stops costing writes", last.status === 429 && puts === 20, { last, puts });
  m = await me("DELETE", undefined, null);
  check("me: no secret, no removing", m.status === 401 && store.has("me:" + id), m);
  m = await me("DELETE");
  check("me: Disconnect removes it", m.status === 200 && !store.has("me:" + id), m);
  for (const at of ["../scan", "zz".repeat(16), id.slice(1), id + "0", id.toUpperCase()]) {
    m = await me("GET", undefined, null, at);
    check("me: only an id's own shape is looked up (" + at.slice(0, 8) + ")", m.status === 404 && m.body.error === "Not found.", m);
  }
  env.SCANS.put = async () => { throw new Error("limit"); };
  m = await me("PUT", { me: mine, sent: now }, secret, id, "7.7.7.1");
  check("me: the day's writes used up is said plainly", m.status === 503, m);
  env.SCANS.put = realPut;
  // the hourly job's lists never pick these up
  await me("PUT", { me: mine, sent: now }, secret, id, "7.7.7.2");
  const pull = await (await worker.fetch(new Request("https://w.test/pull", { headers: { Authorization: "Bearer test" } }), env)).text();
  check("me: never part of what the hourly job reads", !pull.includes("First Aid:225"));
}
console.log(`test_worker.mjs: ${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
