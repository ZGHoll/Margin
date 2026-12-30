// Margin uploads: a small Cloudflare Worker that receives Margin Tools scan files from margintools.app (and suln.live).
//
// POST /upload      A player's MarginScanner.lua as plain text. Optional header X-Contributor: a name to credit.
//                   It is checked and stored in KV as it is; the hourly job reads it. Answers with a short summary.
// GET  /pull        For the hourly GitHub job only (header Authorization: Bearer <PULL_KEY>).
//                   ?since=<key> returns the stored uploads newer than that key, oldest first.
// PUT  /me/<id>     The Windows app, for someone who pressed Connect: their professions, level, class and auction
//                   house, so margintools.app can show them in a browser. Needs the secret the id was made from.
//                   With "Add my auction house gold to it" on (off by default), also what the auction house earned and
//                   cost them a day (goldLine). Switched off again, the next PUT comes without it and it's gone.
// GET  /me/<id>     margintools.app reads that. DELETE /me/<id> (the app's Disconnect, same secret) removes it.
// GET  /health      Says the service is up.
//
// Needs: a KV namespace bound as SCANS, and a secret PULL_KEY (the same value as the GitHub secret MARGIN_PULL_KEY).
// Optional: a plain-text variable EXTRA_ORIGINS with more site addresses, comma separated (for a new domain),
// for example "https://margintools.gg,https://www.margintools.gg". No code change needed for a domain move.

const ALLOWED_ORIGINS = ["https://margintools.app", "https://www.margintools.app"];
const MAX_BYTES = 8 * 1024 * 1024;     // a full scan is about 1-2 MB
const MIN_ITEMS = 500;                  // fewer than this is not a real scan
const MAX_AGE_DAYS = 60;                // scans older than this are refused
const RATE_LIMIT_SECONDS = 600;         // one code and one file per person every 10 minutes
const SCAN_KEEP_DAYS = 30;               // stored scans expire after this (the hourly job has long since copied them)
const OLD_DELETES = 5;                   // older scans (stored before they expired) removed per /pull, once copied
const PULL_PAGE = 4;                     // uploads returned per /pull call (each is a whole file, about 1 MB)

let extraOrigins = [];

function cors(request) {
  const origin = request.headers.get("Origin") || "";
  const allowed = ALLOWED_ORIGINS.concat(extraOrigins);
  return {
    "Access-Control-Allow-Origin": allowed.includes(origin) ? origin : allowed[0],
    "Access-Control-Allow-Methods": "POST, GET, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type, X-Contributor, Authorization",
    "Access-Control-Max-Age": "86400",
    "Vary": "Origin",
  };
}

function reply(request, status, body) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store", ...cors(request) },
  });
}

async function sha256(text) {
  const data = new TextEncoder().encode(text);
  const hash = await crypto.subtle.digest("SHA-256", data);
  return [...new Uint8Array(hash)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function unescapeLua(s) {
  return s.replace(/\\(["\\])/g, "$1");
}

// Reads the addon's SavedVariables file. Keeps vendor price, quality, item level, class, subclass, slot and name
// for each item, and the recipe skill levels.
// Quick checks on the addon's SavedVariables file. Cloudflare's free plan allows only a few milliseconds of work
// per request, so the Worker just counts and stores the file; the hourly GitHub job reads it properly.
// WoW saves most items as a plain list (one per line, nil for gaps) and the rest as [id] = "...".
function countLines(text, from, to, prefix) {
  let n = 0, i = text.indexOf(prefix, from);
  while (i !== -1 && i < to) { n++; i = text.indexOf(prefix, i + prefix.length); }
  return n;
}

function parseScan(text) {
  // Each dungeon run has an ["items"] table too (its loot, [id] = count), in front of the item scan or behind it: the
  // scan is the one whose rows are text (12/21/2026).
  const ITEMS = '["items"] = {';
  let items = 0;
  for (let start = text.indexOf(ITEMS); start !== -1; start = text.indexOf(ITEMS, start + ITEMS.length)) {
    if (!/^\s*(nil,|"|\[\d+\] = ")/.test(text.slice(start + ITEMS.length, start + ITEMS.length + 40))) continue;
    let end = text.indexOf("\n}", start);
    if (end === -1) end = text.length;
    items = Math.max(items, countLines(text, start, end, '\n"') + countLines(text, start, end, "\n["));
  }
  const skills = countLines(text, 0, text.length, '["i:') + countLines(text, 0, text.length, '["n:');
  const tail = text.slice(Math.max(0, text.lastIndexOf('["scanned"]')));
  const scanned = parseInt((tail.match(/^\["scanned"\]\s*=\s*(\d+)/) || [])[1] || "0", 10);
  const bAt = text.lastIndexOf('["build"]');
  const build = bAt === -1 ? "" : ((text.slice(bAt, bAt + 80).match(/^\["build"\]\s*=\s*"((?:[^"\\]|\\.)*)"/) || [])[1] || "").slice(0, 40);
  // Gathering node positions and dungeon runs (Margin Tools 1.4+): a file with these counts even without a scan.
  const block = (name) => {
    const at = text.indexOf('["' + name + '"] = {');
    if (at === -1) return 0;
    let end = text.indexOf("\n}", at);
    if (end === -1) end = text.length;
    return countLines(text, at, end, '\n"') + countLines(text, at, end, "\n{");
  };
  const nodes = block("nodes");
  const skins = block("skins");   // beasts skinned: where, which one, what it gave (12/29/2026)
  // runs hold tables of their own (loot, bosses), so their end is found by depth, not by the first "}" on a line
  let runs = 0;
  const RUNS = '["runs"] = {', rAt = text.indexOf(RUNS);
  if (rAt !== -1) {
    let depth = 1;
    for (let i = rAt + RUNS.length; i < text.length && depth > 0; i++) {
      const c = text.charCodeAt(i);
      if (c === 34) { for (i++; i < text.length && text.charCodeAt(i) !== 34; i++) if (text.charCodeAt(i) === 92) i++; }
      else if (c === 123) { if (depth === 1) runs++; depth++; }
      else if (c === 125) depth--;
    }
  }
  const errors = block("errors");   // Margin Tools error notes (quiet error reports)
  // Route legs followed in game (["legs"] = { ["route,ax,ay,bx,by"] = "slow,ok", ... }): help reorder routes.
  const lAt = text.indexOf('["legs"] = {');
  let legs = 0;
  if (lAt !== -1) {
    let end = text.indexOf("\n}", lAt);
    if (end === -1) end = text.length;
    legs = countLines(text, lAt, end, '\n["');
  }
  const disenchants = countLines(text, 0, text.length, '["d:');   // what disenchants gave (checks Forever's odds)
  // what Margin Tools was used for this week (counts only, Margin Tools 1.8.0+): ["usage"] = "ah:12,gold:5"
  const usage = /\["usage"\]\s*=\s*"[a-z]{2,12}:\d{1,5}(,[a-z]{2,12}:\d{1,5}){0,40}"/.test(text) ? 1 : 0;
  const sales = block("sales");   // your auction sales from mail (12/09/2026): real sales to correct the counts
  return { items, skills, scanned, build, nodes, skins, runs, errors, legs, disenchants, usage, sales };
}

// Contributor names: blocked words (vulgarity, slurs) and links. The hourly job checks names again (and also
// keeps reserved names such as Suln, Margin or Blizzard off the list). Source list: cloudflare/name_rules.json in the repo.
const NAME_RULES = {"anywhere": ["fuck", "fuk", "shit", "cunt", "bitch", "nigg", "niga", "nigr", "fagg", "faggot", "retard", "whore", "slut", "penis", "vagina", "pussy", "dildo", "porn", "nazi", "hitler", "kike", "chink", "wetback", "tranny", "gook", "beaner", "raghead", "towelhead", "kkk", "jizz", "twat", "wank", "bollock", "motherf", "asshole", "arsehole", "bastard", "dickhead", "cocksuck", "blowjob", "handjob", "molest", "pedophile", "paedophile", "incest", "killyourself", "spastic", "cumslut", "rimjob"], "whole": ["ass", "arse", "cum", "anal", "anus", "tit", "tits", "spic", "dyke", "coon", "paki", "fag", "fags", "kys", "sex", "nig", "jap", "homo", "dick", "cock", "piss", "rape", "raped", "rapist", "pedo", "paedo", "heil", "spaz", "nonce", "skank"], "links": ["http", "www", ".com", ".net", ".org", ".gg", ".io", ".tv", "discordgg"]};
const LEET = { "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "i", "|": "i" };
const squeeze = (t) => t.replace(/(.)\1+/g, "$1");

function nameBlocked(name) {
  const raw = (name || "").trim().toLowerCase();
  if (!raw) return false;
  if (NAME_RULES.links.some((l) => raw.replace(/ /g, "").includes(l))) return true;
  const base = raw.normalize("NFKD").replace(/[\u0300-\u036f]/g, "").replace(/[0-9@$!|]/g, (c) => LEET[c] || c);
  const letters = base.replace(/[^a-z]/g, "");
  const squeezed = squeeze(letters);
  if (NAME_RULES.anywhere.some((w) => letters.includes(w) || (squeeze(w).length >= 4 && squeezed.includes(squeeze(w))))) return true;
  const tokens = base.match(/[a-z]+/g) || [];
  return tokens.some((t) => NAME_RULES.whole.includes(t) || NAME_RULES.whole.includes(squeeze(t)));
}

function cleanName(raw) {
  return (raw || "").normalize("NFKC").replace(/[^\p{L}\p{N} '\-_.]/gu, "").replace(/\s+/g, " ").trim().slice(0, 24);
}

// Uploads this copy of the Worker took lately (rate-limit key -> when): a free first check, before any KV read or write.
const recentUploads = new Map();
function rememberUpload(k) {
  if (recentUploads.size > 5000) recentUploads.clear();
  recentUploads.set(k, Date.now());
}
function tooSoon(request, fromCode) {
  return reply(request, 429, { ok: false, error: fromCode
    ? "Thanks! You sent a code a few minutes ago. Please wait 10 minutes before sending another."
    : "Thanks! You uploaded a file a few minutes ago. Please wait 10 minutes before sending another." });
}

async function handleUpload(request, env) {
  const length = parseInt(request.headers.get("Content-Length") || "0", 10);
  if (length > MAX_BYTES) return reply(request, 413, { ok: false, error: "That file is too big to be a Margin Tools scan file." });
  const text = await request.text();
  if (text.length > MAX_BYTES) return reply(request, 413, { ok: false, error: "That file is too big to be a Margin Tools scan file." });
  if (!/MarginScannerDB\s*=/.test(text)) {
    return reply(request, 400, { ok: false, error: "This doesn't look like MarginScanner.lua. Check the file path and try again." });
  }

  const ip = request.headers.get("CF-Connecting-IP") || "unknown";
  const who = (await sha256(ip + "|" + (env.PULL_KEY || ""))).slice(0, 16); // only a hash is kept, never the address
  // Codes (from /margin upload) and full files each have their own 10-minute limit, so pasting a code and then
  // uploading the file right after both go through.
  const fromCode = /\["fromCode"\]\s*=\s*1/.test(text);
  const rlKey = (fromCode ? "rl:c:" : "rl:f:") + who;
  // KV's free plan allows 1,000 writes a day and each upload takes 2-3, so a flood is stopped before it costs any:
  // first in this copy's own memory (free), then by Cloudflare's rate limiter when one is bound as UPLOAD_LIMIT
  // (free too: Workers > margin-upload > Settings > Bindings > Rate limiting), then by the 10-minute key in KV.
  const seen = recentUploads.get(rlKey);
  if (seen && Date.now() - seen < RATE_LIMIT_SECONDS * 1000) return tooSoon(request, fromCode);
  if (env.UPLOAD_LIMIT && typeof env.UPLOAD_LIMIT.limit === "function") {
    try {
      const { success } = await env.UPLOAD_LIMIT.limit({ key: who });
      if (!success) return reply(request, 429, { ok: false, error: "Too many uploads from here just now. Please wait a few minutes and try again." });
    } catch (e) { /* the limiter is a guard, not a gate: on a hiccup the KV limit below still holds */ }
  }
  if (await env.SCANS.get(rlKey)) return tooSoon(request, fromCode);

  const scan = parseScan(text);
  const itemCount = scan.items;
  const skillCount = scan.skills;
  const now = Math.floor(Date.now() / 1000);
  const hasScan = itemCount >= MIN_ITEMS || skillCount > 0;
  const hasPlay = scan.nodes > 0 || scan.skins > 0 || scan.runs > 0 || scan.errors > 0 || scan.legs > 0 || scan.disenchants > 0 || scan.usage > 0 || scan.sales > 0;   // node positions, dungeon runs or error notes, even without an item scan
  if (!hasScan && !hasPlay) {
    return reply(request, 400, { ok: false, error: `Nothing to send yet: only ${itemCount} items, and no gathered nodes or dungeon runs. Gather some herbs or ore, or run /margin scan, then /reload and upload again.` });
  }
  if (hasScan && !hasPlay && (!scan.scanned || scan.scanned > now + 86400 || now - scan.scanned > MAX_AGE_DAYS * 86400)) {
    return reply(request, 400, { ok: false, error: "This scan is too old or has no date. Run /margin scan again, then /reload, then upload." });
  }

  const digest = (await sha256(text)).slice(0, 24);
  if (await env.SCANS.get("dup:" + digest)) {
    return reply(request, 200, { ok: true, duplicate: true, items: itemCount, skills: skillCount,
      message: "We already have this exact scan. Thanks anyway!" });
  }

  const key = "scan:" + Date.now().toString().padStart(14, "0") + "-" + digest.slice(0, 6);
  // The site sends the name URI-encoded (a header can't carry letters past Latin-1: "Łukasz" made the browser refuse
  // the whole upload); an older page's plain name, or one with a bare %, is taken as it came.
  // No header at all (the Windows app): it has nothing to say about the name, so the one given before stays (null).
  // An empty one is someone clearing theirs on the Upload page.
  const saysName = request.headers.get("X-Contributor") !== null;
  let rawName = (request.headers.get("X-Contributor") || "").slice(0, 400);
  try { rawName = decodeURIComponent(rawName); } catch (e) { /* not encoded */ }
  rawName = rawName.slice(0, 60);
  let name = cleanName(rawName);
  const nameRejected = !!name && (nameBlocked(rawName) || nameBlocked(name));
  if (nameRejected) name = "";  // the scan still counts; the name is simply not kept
  const record = {
    key, at: now, who, name: saysName ? name : null,
    scanned: scan.scanned, build: scan.build, counts: { items: itemCount, skills: skillCount, nodes: scan.nodes, skins: scan.skins, runs: scan.runs },
    raw: text,  // the hourly job reads the items and skill levels from this
  };
  // Kept 30 days: the hourly job copies each scan within the hour, so the store doesn't grow forever.
  try {
    await env.SCANS.put(key, JSON.stringify(record), { expirationTtl: SCAN_KEEP_DAYS * 86400 });
  } catch (e) {
    // the day's free writes are used up (they come back at midnight UTC): say so plainly, nothing is lost
    return reply(request, 503, { ok: false, error: "Margin's uploads are full for today. Your file is fine: upload it again tomorrow (after midnight UTC)." });
  }
  rememberUpload(rlKey);
  // the scan is stored: a failed note below only means a repeat isn't caught, never a failed upload
  try { await env.SCANS.put("dup:" + digest, key, { expirationTtl: 90 * 86400 }); } catch (e) { /* see above */ }
  try { await env.SCANS.put(rlKey, "1", { expirationTtl: RATE_LIMIT_SECONDS }); } catch (e) { /* the memory limit still holds */ }
  return reply(request, 200, { ok: true, items: itemCount, skills: skillCount, nodes: scan.nodes, skins: scan.skins, runs: scan.runs, scanned: scan.scanned, nameRejected });
}

// Site error reports: when margintools.app hits a script error on someone's device, the page sends a short note
// (the message, where in the code, the page and browser, no personal data). The same error from many people is one
// entry with a count. Kept 30 days. The hourly update reads them (GET /errors) and tells Discord about new ones.
const ERROR_MAX_BYTES = 4096, ERRORS_PER_DAY = 40;
async function handleError(request, env) {
  // only from the site itself (other pages can't spend the store's daily writes, or post text to the alerts)
  const origin = request.headers.get("Origin") || "";
  if (!ALLOWED_ORIGINS.concat(extraOrigins).includes(origin)) return reply(request, 403, { ok: false });
  const text = (await request.text()).slice(0, ERROR_MAX_BYTES + 1);
  if (text.length > ERROR_MAX_BYTES) return reply(request, 413, { ok: false });
  let e;
  try { e = JSON.parse(text); } catch (err) { return reply(request, 400, { ok: false }); }
  const clip = (v, n) => String(v == null ? "" : v).replace(/[\u0000-\u001f]/g, " ").slice(0, n);
  const report = {
    msg: clip(e.msg, 300), src: clip(e.src, 200).replace(/\?.*$/, ""), line: parseInt(e.line, 10) || 0,
    col: parseInt(e.col, 10) || 0, stack: clip(e.stack, 800), page: clip(e.page, 80), ua: clip(e.ua, 140), v: clip(e.v, 20),
  };
  if (!report.msg) return reply(request, 400, { ok: false });
  const sig = (await sha256(report.msg + "|" + report.src + "|" + report.line)).slice(0, 16);
  const key = "err:" + sig;
  const now = Math.floor(Date.now() / 1000);
  let old = null;
  try { old = JSON.parse((await env.SCANS.get(key)) || "null"); } catch (err) { old = null; }
  // The free plan allows 1,000 writes a day, shared with uploads. A known error is written at most once an hour
  // ("count" is then the hours it was seen in), so a bug hitting hundreds of visitors can't use them all up.
  if (old && now - (old.last || 0) < 3600) return reply(request, 200, { ok: true, seen: true });
  if (!old) {   // a new kind of error: at most ERRORS_PER_DAY new ones a day from one visitor
    const ip = request.headers.get("CF-Connecting-IP") || "unknown";
    const who = (await sha256(ip + "|" + (env.PULL_KEY || ""))).slice(0, 16);
    const rl = "erl:" + who + ":" + new Date().toISOString().slice(0, 10);
    const sent = parseInt((await env.SCANS.get(rl)) || "0", 10);
    if (sent >= ERRORS_PER_DAY) return reply(request, 429, { ok: false });
    await env.SCANS.put(rl, String(sent + 1), { expirationTtl: 2 * 86400 });
  }
  const rec = old ? { ...old, last: now, count: (old.count || 1) + 1, v: report.v || old.v } : { ...report, sig, first: now, last: now, count: 1 };
  await env.SCANS.put(key, JSON.stringify(rec), { expirationTtl: 30 * 86400 });
  return reply(request, 200, { ok: true });
}

// "Is your consumable missing?" (the site's Raid consumables page, 12/11/2026): an item name, the spec it's for and
// an optional note. Same text twice is one entry with a count. Kept 90 days. A new one goes to the alerts channel on
// Discord right away (marked "posted"); the hourly update (GET /suggestions) posts any the worker couldn't.
const SUGGEST_MAX_BYTES = 1024, SUGGESTS_PER_DAY = 5;
async function handleSuggest(request, env, fetchFn = fetch) {
  const origin = request.headers.get("Origin") || "";
  if (!ALLOWED_ORIGINS.concat(extraOrigins).includes(origin)) return reply(request, 403, { ok: false });
  const text = (await request.text()).slice(0, SUGGEST_MAX_BYTES + 1);
  if (text.length > SUGGEST_MAX_BYTES) return reply(request, 413, { ok: false });
  let e;
  try { e = JSON.parse(text); } catch (err) { return reply(request, 400, { ok: false }); }
  if (e.hp) return reply(request, 200, { ok: true });   // the hidden field only a bot fills in
  const clip = (v, n) => String(v == null ? "" : v).replace(/[\u0000-\u001f`]/g, " ").replace(/\s+/g, " ").trim().slice(0, n);
  const sug = { item: clip(e.item, 60), spec: clip(e.spec, 40), note: clip(e.note, 200) };
  if (sug.item.length < 2) return reply(request, 400, { ok: false, error: "Which item?" });
  const ip = request.headers.get("CF-Connecting-IP") || "unknown";
  const who = (await sha256(ip + "|" + (env.PULL_KEY || ""))).slice(0, 16);
  const rl = "srl:" + who + ":" + new Date().toISOString().slice(0, 10);
  const sent = parseInt((await env.SCANS.get(rl)) || "0", 10);
  if (sent >= SUGGESTS_PER_DAY) return reply(request, 429, { ok: false, error: "That's plenty for today, thank you." });
  await env.SCANS.put(rl, String(sent + 1), { expirationTtl: 2 * 86400 });
  const sig = (await sha256((sug.item + "|" + sug.spec).toLowerCase())).slice(0, 16);
  const key = "sug:" + sig;
  const now = Math.floor(Date.now() / 1000);
  let old = null;
  try { old = JSON.parse((await env.SCANS.get(key)) || "null"); } catch (err) { old = null; }
  const rec = old ? { ...old, last: now, count: (old.count || 1) + 1, note: old.note || sug.note } : { ...sug, sig, first: now, last: now, count: 1 };
  if (!old && env.DISCORD_ALERT_WEBHOOK_URL) {
    // allowed_mentions: visitors wrote this text, so it must never ping anyone
    // Discord formatting characters are taken out of visitors' text, so it shows as plain words
    const plain = (v) => String(v || "").replace(/[*_~|`<>\[\]()#\\]/g, "");
    const text = "Missing raid consumable request: \u201c" + plain(rec.item) + "\u201d" + (rec.spec ? " for \u201c" + plain(rec.spec) + "\u201d" : "") +
      ". Under review!" + (rec.note ? "\nNote: " + plain(rec.note) : "") + "\nReview: <https://margintools.app/review>";
    try {
      const r = await fetchFn(env.DISCORD_ALERT_WEBHOOK_URL, { method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ username: "Margin alerts", allowed_mentions: { parse: [] }, content: text }) });
      if (r && r.ok) rec.posted = 1;
    } catch (err) { /* the hourly update posts it instead */ }
  }
  // approved ones are kept for good (the hourly update adds them to the lists from here); the rest for 90 days
  await env.SCANS.put(key, JSON.stringify(rec), rec.status === "approved" ? {} : { expirationTtl: 90 * 86400 });
  return reply(request, 200, { ok: true });
}

// ---- The review page (margintools.app/review): Suln approves or rejects requests. Needs REVIEW_KEY (a GitHub
// secret copied here by deploy-worker.yml). Wrong keys are counted: 10 a day per address, then it stops answering.
const REVIEW_KINDS = ["flask", "elixir", "food", "potion", "weapon", "rune"];
async function reviewAllowed(request, env) {
  const ip = request.headers.get("CF-Connecting-IP") || "unknown";
  const who = (await sha256("review|" + ip)).slice(0, 16);
  const rl = "rvf:" + who + ":" + new Date().toISOString().slice(0, 10);
  const fails = parseInt((await env.SCANS.get(rl)) || "0", 10);
  if (fails >= 10) return { ok: false, status: 429 };
  const auth = request.headers.get("Authorization") || "";
  const want = "Bearer " + String(env.REVIEW_KEY || "").trim();
  // compared as hashes so the time taken says nothing about the key
  if (String(env.REVIEW_KEY || "").trim() && (await sha256(auth.trim())) === (await sha256(want))) return { ok: true };
  await env.SCANS.put(rl, String(fails + 1), { expirationTtl: 2 * 86400 });
  return { ok: false, status: 401 };
}

async function handleReviewList(request, env) {
  const a = await reviewAllowed(request, env);
  if (!a.ok) return reply(request, a.status, { ok: false, error: a.status === 429 ? "Too many tries today." : "Not allowed." });
  const out = [];
  let cursor;
  do {
    const page = await env.SCANS.list({ prefix: "sug:", cursor });
    for (const k of page.keys) {
      try { const v = JSON.parse((await env.SCANS.get(k.name)) || "null"); if (v) out.push(v); } catch (err) { /* skip */ }
    }
    cursor = page.list_complete ? undefined : page.cursor;
  } while (cursor && out.length < 500);
  return reply(request, 200, { ok: true, requests: out });
}

async function handleReviewSet(request, env) {
  const a = await reviewAllowed(request, env);
  if (!a.ok) return reply(request, a.status, { ok: false, error: a.status === 429 ? "Too many tries today." : "Not allowed." });
  const text = (await request.text()).slice(0, 2049);
  if (text.length > 2048) return reply(request, 413, { ok: false });
  let e;
  try { e = JSON.parse(text); } catch (err) { return reply(request, 400, { ok: false, error: "Couldn't read that." }); }
  const sig = String(e.sig || "");
  if (!/^[0-9a-f]{16}$/.test(sig)) return reply(request, 400, { ok: false, error: "Which request?" });
  const key = "sug:" + sig;
  let rec = null;
  try { rec = JSON.parse((await env.SCANS.get(key)) || "null"); } catch (err) { rec = null; }
  if (!rec) return reply(request, 404, { ok: false, error: "That request is gone (over 90 days old?)." });
  const now = Math.floor(Date.now() / 1000);
  if (e.action === "approve") {
    const clip = (v, n) => String(v == null ? "" : v).replace(/[\u0000-\u001f`]/g, " ").replace(/\s+/g, " ").trim().slice(0, n);
    const name = clip(e.name, 60);
    const id = parseInt(e.id, 10) || 0;
    const kind = String(e.kind || "");
    const spec = String(e.spec || "");
    const per = parseInt(e.per, 10) || 0;
    if (name.length < 2) return reply(request, 400, { ok: false, error: "Which item?" });
    if (id < 0 || id > 9999999) return reply(request, 400, { ok: false, error: "That item id looks wrong." });
    if (!REVIEW_KINDS.includes(kind)) return reply(request, 400, { ok: false, error: "Pick a kind." });
    if (!/^[A-Za-z]{2,12}\|(\*|[A-Za-z][A-Za-z ]{1,19})$/.test(spec)) return reply(request, 400, { ok: false, error: "Pick who it's for." });
    if (per < 0 || per > 60) return reply(request, 400, { ok: false, error: "A night: 1 to 60." });
    rec = { ...rec, status: "approved", decided: now, add: { name, id, kind, spec, ...(per ? { per } : {}) } };
    await env.SCANS.put(key, JSON.stringify(rec));
  } else if (e.action === "reject" || e.action === "undo") {
    rec = { ...rec, status: e.action === "reject" ? "rejected" : "new", decided: now };
    delete rec.add;
    await env.SCANS.put(key, JSON.stringify(rec), { expirationTtl: 90 * 86400 });
  } else return reply(request, 400, { ok: false, error: "Approve, reject or undo?" });
  return reply(request, 200, { ok: true, request: rec });
}

async function handleSuggestions(request, env) {
  const auth = request.headers.get("Authorization") || "";
  if (!env.PULL_KEY || auth !== "Bearer " + env.PULL_KEY) return reply(request, 401, { ok: false, error: "Not allowed." });
  const out = [];
  let cursor;
  do {
    const page = await env.SCANS.list({ prefix: "sug:", cursor });
    for (const k of page.keys) {
      try { const v = JSON.parse((await env.SCANS.get(k.name)) || "null"); if (v) out.push(v); } catch (err) { /* skip */ }
    }
    cursor = page.list_complete ? undefined : page.cursor;
  } while (cursor && out.length < 500);
  return reply(request, 200, { ok: true, suggestions: out });
}

// "Connect this browser" in the Windows app (12/28/2026, Zach: "Build it"): the site only knew what a browser had read
// itself, so everyone who left syncing to the app saw old professions and "Last synced 7 days ago". The app keeps a
// random secret; the id is that secret's hash. The browser only ever gets the id: it can read, never write.
// No character names: the parts below are the only ones kept, each checked, and anything else is dropped. Gold only from
// someone who switched that on in the app too (Your ledger, 12/29/2026): days and items, never a name or what they own.
const ME_KEEP_DAYS = 90, ME_MAX_BYTES = 10240, ME_GOLD_MAX = 8000;
const ME_SAME_MS = 50 * 60 * 1000;      // the same details again within this: nothing written (KV writes are few)
const ME_PER_HOUR = 20;                 // writes one address may ask of this copy of the Worker in an hour
const meWrites = new Map();
function meLine(raw) {
  const parts = { h: /^(eu:)?\d{1,3}:\d{1,5}$/, k: /^[A-Z]{4,12}$/, lv: /^([1-9]|[1-5]\d|60)$/, p: /^[A-Za-z][A-Za-z ]{1,30}:\d{1,3}(,[A-Za-z][A-Za-z ]{1,30}:\d{1,3}){0,15}$/ };
  const out = {};
  for (const bit of String(raw || "").slice(0, 600).split(";")) {
    const at = bit.indexOf("="), key = bit.slice(0, at), v = bit.slice(at + 1);
    if (at > 0 && Object.hasOwn(parts, key) && !Object.hasOwn(out, key) && parts[key].test(v)) out[key] = v;
  }
  return ["h", "p", "k", "lv"].filter((k) => out[k]).map((k) => k + "=" + out[k]).join(";");
}
// The auction house line the addon writes (MarginLedger.lua, siteLine): a1;since;last day;items since;before;days;today;
// 7 days;30 days;all. Kept whole or not at all: a part that isn't what it says would draw a wrong picture.
function goldLine(raw) {
  if (typeof raw !== "string" || raw.length > ME_GOLD_MAX) return "";
  const p = raw.split(";"), day = /^20\d\d(0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])$/, sum = /^([0-9a-z]{0,8}\.[0-9a-z]{0,8})?$/;
  const items = /^([sb][0-9a-z]{1,5}\.[0-9a-z]{1,6}\.[0-9a-z]{1,8}(,|$)){0,10}$/;
  if (p.length !== 10 || p[0] !== "a1" || !day.test(p[1]) || !day.test(p[2]) || p[1] > p[2] || (p[3] && !day.test(p[3])) || !sum.test(p[4])) return "";
  const days = p[5].split(",");
  if (days.length > 366 || !days.every((d) => sum.test(d)) || !p.slice(6).every((x) => items.test(x) && !x.endsWith(","))) return "";
  return raw;
}
async function handleMe(request, env, id) {
  const key = "me:" + id;
  if (request.method === "GET") {
    let rec = null;
    try { rec = JSON.parse((await env.SCANS.get(key)) || "null"); } catch (err) { rec = null; }
    if (!rec) return reply(request, 404, { ok: false, error: "Not connected." });
    return reply(request, 200, { ok: true, me: rec.me, sent: rec.sent, ...(rec.gold ? { gold: rec.gold } : {}) });
  }
  const secret = (request.headers.get("Authorization") || "").replace(/^Bearer /, "");
  if (!/^[0-9a-f]{64}$/.test(secret) || (await sha256(secret)).slice(0, 32) !== id) return reply(request, 401, { ok: false, error: "Not allowed." });
  if (request.method === "DELETE") {
    await env.SCANS.delete(key);
    return reply(request, 200, { ok: true });
  }
  if (parseInt(request.headers.get("Content-Length") || "0", 10) > ME_MAX_BYTES) return reply(request, 413, { ok: false });
  const text = await request.text();
  if (text.length > ME_MAX_BYTES) return reply(request, 413, { ok: false });
  let e;
  try { e = JSON.parse(text); } catch (err) { return reply(request, 400, { ok: false, error: "Couldn't read that." }); }
  const me = meLine(e && e.me), gold = goldLine(e && e.gold), now = Date.now();
  if (!me) return reply(request, 400, { ok: false, error: "Nothing to show yet." });
  const sent = Number.isInteger(e.sent) && e.sent > 1.7e12 && e.sent <= now + 60000 ? e.sent : now;
  let old = null;
  try { old = JSON.parse((await env.SCANS.get(key)) || "null"); } catch (err) { old = null; }
  if (old && old.me === me && (old.gold || "") === gold && sent - old.sent < ME_SAME_MS) return reply(request, 200, { ok: true, same: true });
  // a flood is stopped before it costs a write, in this copy's own memory (as uploads are)
  const who = (await sha256((request.headers.get("CF-Connecting-IP") || "unknown") + "|" + (env.PULL_KEY || ""))).slice(0, 16);
  if (meWrites.size > 5000) meWrites.clear();
  const lately = (meWrites.get(who) || []).filter((t) => now - t < 3600000);
  if (lately.length >= ME_PER_HOUR) return reply(request, 429, { ok: false, error: "Too many just now." });
  meWrites.set(who, lately.concat(now));
  try { await env.SCANS.put(key, JSON.stringify(gold ? { me, sent, gold } : { me, sent }), { expirationTtl: ME_KEEP_DAYS * 86400 }); }
  catch (err) { return reply(request, 503, { ok: false, error: "Full for today." }); }
  return reply(request, 200, { ok: true });
}

async function handleErrors(request, env) {
  const auth = request.headers.get("Authorization") || "";
  if (!env.PULL_KEY || auth !== "Bearer " + env.PULL_KEY) return reply(request, 401, { ok: false, error: "Not allowed." });
  const out = [];
  let cursor;
  do {
    const page = await env.SCANS.list({ prefix: "err:", cursor });
    for (const k of page.keys) {
      try { const v = JSON.parse((await env.SCANS.get(k.name)) || "null"); if (v) out.push(v); } catch (err) { /* skip */ }
    }
    cursor = page.list_complete ? undefined : page.cursor;
  } while (cursor && out.length < 500);
  return reply(request, 200, { ok: true, errors: out });
}

async function handlePull(request, env) {
  const auth = request.headers.get("Authorization") || "";
  if (!env.PULL_KEY || auth !== "Bearer " + env.PULL_KEY) return reply(request, 401, { ok: false, error: "Not allowed." });
  const since = new URL(request.url).searchParams.get("since") || "";
  // Scans stored before they had an expiry are deleted a few per call, once copied (at or before "since") and
  // over 30 days old. Deletes count as writes on the free plan, hence only a few at a time.
  const cutoff = "scan:" + String(Date.now() - SCAN_KEEP_DAYS * 86400000).padStart(14, "0");
  const keys = [], old = [];
  let cursor;
  do {
    const page = await env.SCANS.list({ prefix: "scan:", cursor });
    for (const k of page.keys) {
      if (k.name > since) keys.push(k.name);
      else if (since && k.name < cutoff && !k.expiration) old.push(k.name);
    }
    cursor = page.list_complete ? undefined : page.cursor;
  } while (cursor);
  keys.sort();
  const chosen = keys.slice(0, PULL_PAGE);
  for (const k of old.slice(0, OLD_DELETES)) await env.SCANS.delete(k);
  // Stored scans are already JSON: join them as text instead of parsing (keeps the Worker well inside its time limit).
  const parts = [];
  for (const k of chosen) {
    const value = await env.SCANS.get(k);
    if (value) parts.push(value);
  }
  const body = '{"ok":true,"scans":[' + parts.join(",") + '],"more":' + (keys.length > chosen.length) + "}";
  return new Response(body, { status: 200, headers: { "Content-Type": "application/json", ...cors(request) } });
}

export default {
  async fetch(request, env) {
    extraOrigins = String(env.EXTRA_ORIGINS || "").split(",").map((o) => o.trim().replace(/\/$/, "")).filter(Boolean);
    const url = new URL(request.url);
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: cors(request) });
    try {
      if (url.pathname === "/upload" && request.method === "POST") return await handleUpload(request, env);
      if (url.pathname === "/pull" && request.method === "GET") return await handlePull(request, env);
      if (url.pathname === "/error" && request.method === "POST") return await handleError(request, env);
      if (url.pathname === "/errors" && request.method === "GET") return await handleErrors(request, env);
      if (url.pathname === "/suggest" && request.method === "POST") return await handleSuggest(request, env);
      if (url.pathname === "/suggestions" && request.method === "GET") return await handleSuggestions(request, env);
      if (url.pathname === "/review" && request.method === "GET") return await handleReviewList(request, env);
      if (url.pathname === "/review" && request.method === "POST") return await handleReviewSet(request, env);
      const me = /^\/me\/([0-9a-f]{32})$/.exec(url.pathname);
      if (me && ["GET", "PUT", "DELETE"].includes(request.method)) return await handleMe(request, env, me[1]);
      if (url.pathname === "/health") return reply(request, 200, { ok: true, service: "margin-uploads" });
      return reply(request, 404, { ok: false, error: "Not found." });
    } catch (err) {
      return reply(request, 500, { ok: false, error: "Something went wrong on our side. Please try again later." });
    }
  },
  // Every 30 minutes (Cloudflare cron, set by the deploy workflow): is the site's data fresh? GitHub's own watchdog
  // only gets to run every 5-10 hours, so this one catches a stopped hourly update far sooner.
  async scheduled(event, env, ctx) {
    ctx.waitUntil(watchdog(env).catch(() => {}));
  },
};

// The watchdog. Data over 2 hours old: restart the update on GitHub (needs the GH_DISPATCH_TOKEN secret) and tell
// the alerts channel (needs DISCORD_ALERT_WEBHOOK_URL). At most once per 45 minutes, remembered in SCANS.
export async function watchdog(env, now = Date.now(), fetchFn = fetch, wait = (ms) => new Promise((r) => setTimeout(r, ms))) {
  // A read can fail for a moment (a network blip, a deploy swapping files), so it's tried 3 times, 15 seconds apart,
  // before the data counts as unreadable. 12/11/2026: one failed read restarted a healthy update.
  let updated = null, why = "";
  for (let i = 0; i < 3 && !updated; i++) {
    if (i) await wait(15000);
    try {
      const r = await fetchFn("https://margintools.app/data.json?v=" + now + "-" + i, { cf: { cacheTtl: 0 } });
      if (!r.ok) { why = "HTTP " + r.status; continue; }
      updated = Date.parse((await r.json()).updated) || null;
      if (!updated) why = "no update time in it";
    } catch (e) { why = "no answer"; }
  }
  const age = updated ? Math.round((now - updated) / 60000) : null;
  if (age !== null && age <= 120) return { ok: true, age };
  const last = Number(await env.SCANS.get("wd:last")) || 0;
  if (now - last < 45 * 60000) return { ok: false, age, waiting: true };
  await env.SCANS.put("wd:last", String(now), { expirationTtl: 86400 });
  let restarted = false;
  if (env.GH_DISPATCH_TOKEN) {
    const repo = env.GH_REPO || "ZGHoll/Margin";
    const r = await fetchFn(`https://api.github.com/repos/${repo}/actions/workflows/update.yml/dispatches`, {
      method: "POST",
      headers: { Authorization: "Bearer " + env.GH_DISPATCH_TOKEN, Accept: "application/vnd.github+json",
        "User-Agent": "margin-watchdog", "Content-Type": "application/json" },
      body: JSON.stringify({ ref: "main" }),
    });
    restarted = r.status === 204;
  }
  if (env.DISCORD_ALERT_WEBHOOK_URL) {
    const what = age === null ? `couldn't be read 3 times (${why || "unknown"})` : `is ${age} min old`;
    const act = restarted ? "Restarted the update." : env.GH_DISPATCH_TOKEN ? "Couldn't restart the update: check GitHub." : "Start the update on GitHub.";
    await fetchFn(env.DISCORD_ALERT_WEBHOOK_URL, { method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ username: "Margin alerts", allowed_mentions: { parse: [] },
        content: `Margin data ${what} (Cloudflare check). ${act}` }) });
  }
  return { ok: false, age, restarted };
}

