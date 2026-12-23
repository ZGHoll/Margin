// Margin's Discord bot (cloudflare/bot.js) in Node: signed calls like Discord's, with stand-in price files.
import { readFileSync, writeFileSync, mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { execFileSync } from "node:child_process";
import { inflateSync, crc32 } from "node:zlib";

const here = dirname(fileURLToPath(import.meta.url)), root = join(here, "../..");
const tmp = join(mkdtempSync(join(tmpdir(), "mb-")), "bot.mjs");
// Cloudflare hands the table's file over as bytes; Node needs it read
writeFileSync(tmp, readFileSync(join(root, "cloudflare/bot.js"), "utf8").replace(/import TABLE from "\.\/price-table\.bin";.*/,
  `import { readFileSync } from "node:fs"; const TABLE = new Uint8Array(readFileSync(${JSON.stringify(join(root, "cloudflare/price-table.bin"))})).buffer;`));
const bot = await import(pathToFileURL(tmp).href);

let passed = 0, failed = 0;
function check(name, ok, extra) { if (ok) passed++; else { failed++; console.log("FAIL " + name, extra === undefined ? "" : JSON.stringify(extra)); } }

const keys = await crypto.subtle.generateKey({ name: "Ed25519" }, true, ["sign", "verify"]);
const toHex = (b) => Buffer.from(b).toString("hex");
const env = { PUBLIC_KEY: toHex(await crypto.subtle.exportKey("raw", keys.publicKey)), GUILD_ID: "77", USERS_ROLE: "5", BOT_TOKEN: "test", COINS: '{"gold":"1","silver":"2","copper":"3"}' };

const today = 20810;
const files = {
  "history/names.json": { items: { 13468: ["Black Lotus", 2, "black-lotus"], 1: ["Lotus Root", 1, "lotus-root"],
    2: ["Wizard's Black Hat", 2, "wizard-s-black-hat"], 3: ["Black Lotus Extract", 1, "black-lotus-extract"], 4: ["Rare Thing", 3, "rare-thing"] } },
  "history/index.json": { updated: "2026-12-23T17:23:45Z", today, shards: 256 },
  "best.json": { updated: "2026-12-23T17:23:45Z", houses: {
    "1:113": { craft: ["Felblood Soul Bag", 216280, "Tailoring", 300, 1, 279271], flip: ["Codex of Defense", 138357, 35, 3, 18357, 170000, 262293, 25, 2, 360000],
      dungeon: ["Blackrock Spire: Lower", 585917, 5, "55-60"], route: ["1419-h", "Blasted Lands", "Herbalism", 318641, 250] },
    "1:125": { craft: ["Draught of Water Walking", 2897, "Alchemy", 0, 1, 8827], flip: null, route: ["1451-m", "Silithus", "Mining", 290956, 275] } } },
};
files["history/" + (13468 % 256) + ".json"] = { items: { 13468: {
  "1:113": [today - 3, [100000, 100000, 100000, 84100], [5, 5, 5, 5]], "1:124": [today - 1, [34300, 34300], [9, 9]],
  "1:110": [today - 5, [90000, 0, 0, 0, 0, 0], [5, 0, 0, 0, 0, 0]] } } };
files["history/4.json"] = { items: {} };
files["icons.json"] = { host: "https://render.worldofwarcraft.com/", icons: { 13468: "us/icons/56/lotus.jpg" }, q: { 13468: 2, 4: 3 } };
let down = false, calls = [], roleStatus = 204;
globalThis.fetch = async (url, o = {}) => {
  if (String(url).startsWith("https://discord.com/")) { calls.push([o.method, String(url), o.headers.Authorization]); return new Response(null, { status: roleStatus }); }
  const body = files[String(url).replace("https://margintools.app/", "")];
  return down || !body ? new Response("no", { status: 404 }) : new Response(JSON.stringify(body));
};
async function send(body, o = {}) {
  const text = JSON.stringify(body), at = "1800000000";
  const sig = toHex(await crypto.subtle.sign({ name: "Ed25519" }, keys.privateKey, new TextEncoder().encode(at + text)));
  const r = await bot.default.fetch(new Request("https://b.test/", { method: "POST", body: o.changed || text,
    headers: o.bare ? {} : { "X-Signature-Ed25519": o.sig || sig, "X-Signature-Timestamp": at } }), env);
  return { status: r.status, body: await r.json() };
}
const use = (name, options = {}) => send({ type: 2, data: { name, options: Object.entries(options).map(([name, value]) => ({ name, value })) } });

let r = await send({ type: 1 });
check("Discord's check is answered", r.status === 200 && r.body.type === 1, r);
check("an unsigned call is refused", (await send({ type: 1 }, { bare: true })).status === 401);
check("a wrong signature is refused", (await send({ type: 1 }, { sig: "0".repeat(128) })).status === 401);
check("a changed message is refused", (await send({ type: 1 }, { changed: '{"type":2}' })).status === 401);

down = true;
r = await use("price", { item: "Black Lotus" });
check("prices not loading says so, only to them", r.body.data.flags === 64 && /didn't load/.test(r.body.data.content), r);
down = false;

r = await send({ type: 4, data: { name: "price", options: [{ name: "item", value: "black lo", focused: true }] } });
check("typing offers items, closest first", r.body.type === 8 && r.body.data.choices.map((c) => c.name).join("|") === "Black Lotus|Black Lotus Extract" && r.body.data.choices[0].value === "id:13468", r);
r = await send({ type: 4, data: { name: "price", options: [{ name: "item", value: "wizards", focused: true }] } });
check("the apostrophe can be left out", r.body.data.choices[0].name === "Wizard's Black Hat", r);
r = await send({ type: 4, data: { name: "price", options: [{ name: "item", value: "", focused: true }] } });
for (const text of ["Wizard's Black Hat", "WIZARD\u2019S BLACK", "hat wizard"])
  check("found by: " + text, bot.match(JSON.stringify(files["history/names.json"]), text)[0]?.id === "2");
check("one letter: only names that start with it", bot.match(JSON.stringify(files["history/names.json"]), "l").map((i) => i.name).join() === "Lotus Root");
check("nothing typed yet: no list", r.body.data.choices.length === 0, r);

for (const item of ["id:13468", "black lotus"]) {
  r = await use("price", { item });
  const [box, row] = r.body.data.components, [top, table, foot] = box.components;
  check(item + ": a card in the item's colour, for everyone", r.body.data.flags === 1 << 15 && box.accent_color === 0x1EFF00, r.body);
  check(item + ": name, cheapest and where, with coin icons", top.components[0].content === "## Black Lotus\nCheapest: **3**<:gold:1> **43**<:silver:2> at Horde RP PvP", top);
  check(item + ": its icon", top.accessory.media.url === "https://render.worldofwarcraft.com/us/icons/56/lotus.jpg", top);
  check(item + ": the table, with these prices' time", table.items[0].media.url === "https://b.test/price/13468.png?v=" + Date.parse("2026-12-23T17:23:45Z"), table);
  check(item + ": the table in words", table.items[0].description.startsWith("Black Lotus: Horde PvP 8g 41s, Normal none, RP none, RP PvP 3g 43s. Alliance PvP none"), table.items[0].description);
  check(item + ": when, and a button to its page", foot.content === `-# Updated <t:${Date.parse("2026-12-23T17:23:45Z") / 1000}:R>` && row.components[0].url === "https://margintools.app/item/black-lotus", [foot, row]);
}
const lotus = files["history/" + (13468 % 256) + ".json"].items[13468], before = lotus["1:124"];
lotus["1:124"] = [today - 3, [50000, 50000, 50000, 30000], [9, 9, 9, 9]];
r = await use("price", { item: "id:13468" });
check("far below its usual price: one small line says so", r.body.data.components[0].components[0].components[0].content.endsWith("\n-# ▼ 40% below its usual price there"), r.body);
lotus["1:124"] = before;
r = await use("price", { item: "Rare Thing" });
check("listed nowhere: words only, no icon needed", /None listed at any/.test(r.body.data.components[0].components[0].content) && r.body.data.components[0].components.length === 2, r.body);

// the table itself: a real PNG, with the right pieces in the right places
const get = (path) => bot.default.fetch(new Request("https://b.test" + path), env);
let p = await get("/price/13468.png?v=1");
const png = Buffer.from(await p.arrayBuffer()), chunks = {};
for (let at = 8; at < png.length;) { const n = png.readUInt32BE(at), type = png.toString("latin1", at + 4, at + 8);
  check("a sound " + type, crc32(png.subarray(at + 4, at + 8 + n)) === png.readUInt32BE(at + 8 + n)); chunks[type] = png.subarray(at + 8, at + 8 + n); at += 12 + n; }
const file = readFileSync(join(root, "cloudflare/price-table.bin")), kit = JSON.parse(file.toString("utf8", 4, 4 + file.readUInt32LE(0))), dots = file.subarray(4 + file.readUInt32LE(0));
const wide = chunks.IHDR.readUInt32BE(0), high = chunks.IHDR.readUInt32BE(4), pixels = inflateSync(chunks.IDAT);
check("the picture's kind and size", p.headers.get("Content-Type") === "image/png" && wide === kit.width && high === kit.height && pixels.length === (wide + 1) * high, [wide, high, pixels.length]);
const has = (name, x, y) => { const [at, w, h] = kit.parts[name]; for (let r = 0; r < h; r++) if (!dots.subarray(at + r * w, at + (r + 1) * w).equals(pixels.subarray((y + r) * (wide + 1) + 1 + x, (y + r) * (wide + 1) + 1 + x + w))) return false; return true; };
const cell = (i, k) => [kit.left + i * kit.col, kit.top + k * kit.row + (kit.row - kit.parts.gold[2]) / 2 + 1], [ax, bx] = kit.ends, D = kit.digit;
let [x, y] = cell(0, 0);
check("Horde PvP reads 8g 41s", has("8", x + ax - D, y) && has("gold", x + ax + 3, y) && has("4", x + bx - 2 * D, y) && has("1", x + bx - D, y) && has("silver", x + bx + 3, y));
[x, y] = cell(0, 3);
check("the cheapest is marked", has("*3", x + ax - D, y) && has("*gold", x + ax + 3, y) && has("*4", x + bx - 2 * D, y) && has("*3", x + bx - D, y));
[x, y] = cell(1, 0);
check("not listed: none", has("none", x + ((kit.col - kit.parts.none[1]) >> 1), y));
const odd = Buffer.from(await (await bot.drawPrices([[123456789, 1000000, 5, 5], [null, null, null, null], [99990000, 9999, 100, 999999]])).arrayBuffer());
check("very big and very small prices still draw", odd.length > 5000);
check("the same picture twice (nothing left over from the last one)", png.equals(Buffer.from(await (await get("/price/13468.png")).arrayBuffer())));
check("no picture for an item listed nowhere, or a made-up address", (await get("/price/4.png")).status === 404 && (await (await get("/price/x.png")).json()).ok);
down = true;
check("prices not loading: no picture, no crash", (await get("/price/13468.png")).status === 503);
down = false;
r = await use("price", { item: "@everyone **zzz**" });
check("an unknown item, said quietly and harmlessly", r.body.data.flags === 64 && !/[@*]/.test(r.body.data.content) && r.body.data.allowed_mentions.parse.length === 0, r);

r = await use("best", { market: "113" });
let e = r.body.data.embeds[0];
check("best: four parts", e.title === "Today's best at Horde PvP" && e.fields.map((f) => f.name).join() === "Craft,Flip,Dungeon,Farm route", e);
check("best: a flip says how many it's for and the cost", e.fields[1].value.includes("13g 83s profit for all 2, about 36g to buy"), e.fields[1].value);
const pictures = (updated, houses) => { files["best/index.json"] = { updated, houses }; };
pictures("2026-12-23T17:23:45Z", [113]);
r = await use("best", { market: "113" });
let box = r.body.data.components;
check("best: the picture, with these prices' time in its address", r.body.data.flags === 1 << 15 && !r.body.data.embeds && box[0].type === 17
  && box[0].components[0].items[0].media.url === "https://margintools.app/best/113.jpg?v=" + Date.parse("2026-12-23T17:23:45Z") && box[1].components[0].url === "https://margintools.app", r.body);
check("best: the picture is described in words", box[0].components[0].items[0].description === "Today's best at Horde PvP. Craft: Felblood Soul Bag. Flip: Codex of Defense. Dungeon: Blackrock Spire: Lower. Farm route: Blasted Lands herbs", box);
check("best: no picture for this one: words", !!(await use("best", { market: "125" })).body.data.embeds);
pictures("2026-12-23T16:23:45Z", [113]);
check("best: an older picture isn't shown as today's: words", !!(await use("best", { market: "113" })).body.data.embeds);
delete files["best/index.json"];
r = await use("best", { market: "125" });
e = r.body.data.embeds[0];
check("best: a missing part is left out", e.fields.map((f) => f.name).join() === "Craft,Farm route" && e.fields[1].value.includes("Silithus** ore") && !e.fields[0].value.includes(" 0"), e);
check("best: an unknown market", (await use("best", { market: "9" })).body.data.flags === 64);

// /movers, /dungeon and Monday night's post (pictures: tools/bot_lists.py)
r = await use("movers", { market: "113" });
check("lists: not there yet", r.body.data.flags === 64 && /next hourly update/.test(r.body.data.content), r.body);
const week = { start: 1797955200, next: 1798560000, dungeons: 1, says: "Scholomance: fastest 55:42 by A Margin player" };
files["best/lists.json"] = { updated: "2026-12-23T17:23:45Z", movers: { 113: "Up: Thorium Grenade +133% to 1g 1s" }, dungeons: { 113: "Blackrock Spire: Lower about 57g an hour" }, week };
r = await use("movers", { market: "113" }); let part = r.body.data.components;
check("movers: its picture, words and link", part[0].components[0].items[0].media.url === "https://margintools.app/best/113-movers.jpg?v=" + Date.parse("2026-12-23T17:23:45Z")
  && part[0].components[0].items[0].description === "Biggest movers at Horde PvP. Up: Thorium Grenade +133% to 1g 1s" && part[1].components[0].url === "https://margintools.app/prices", r.body);
r = await use("dungeon", { market: "113" }); part = r.body.data.components;
check("dungeon: its picture, words and link", part[0].components[0].items[0].media.url.includes("/best/113-dungeons.jpg?v=") && part[0].components[0].items[0].description.startsWith("Best dungeons at Horde PvP. Blackrock")
  && part[1].components[0].url === "https://margintools.app/dungeons", r.body);
check("movers: none today", /Nothing moved more than it usually does at Horde RP today/.test((await use("movers", { market: "120" })).body.data.content));
check("movers: an unknown market", (await use("movers", { market: "9" })).body.data.flags === 64);

// The site hangs now and then: a second try answers, and Discord's 3 seconds are never missed
{
  const real = globalThis.fetch; let asked = [], late = [], hang = () => false;
  globalThis.fetch = async (url, o = {}) => {
    url = String(url); asked.push(url);
    if (url.includes("/webhooks/")) { late.push([o.method, url, JSON.parse(o.body)]); return new Response("{}"); }
    if (hang(url)) return new Promise(() => {});
    return real(url.replace(/\?again=\d$/, ""), o);
  };
  const timed = async (f) => { const t = Date.now(), v = await f(); return [v, Date.now() - t]; };
  hang = (url) => !url.includes("again=");   // every first try hangs
  let [a, ms] = await timed(() => use("dungeon", { market: "113" }));
  check("a hanging first try: the second answers, well in time", ms < 1500 && a.body.type === 4 && a.body.data.components[0].components[0].items[0].media.url.includes("113-dungeons"), [ms, a.body]);
  hang = (url) => !url.includes("again=2");
  [a, ms] = await timed(() => use("best", { market: "113" }));
  check("two hang: the third answers", ms < 2000 && a.body.type === 4, [ms, a.body]);
  hang = () => false; asked = [];
  [a, ms] = await timed(() => use("best", { market: "113" }));
  check("nothing hangs: each file is asked for once", ms < 400 && asked.length === 2 && !asked.some((u) => u.includes("again")), [ms, asked]);

  const waits = [];
  const slow = async (body, WAIT_MS) => {
    const text = JSON.stringify({ application_id: "9", token: "tok", ...body }), at = "1800000000";
    const sig = toHex(await crypto.subtle.sign({ name: "Ed25519" }, keys.privateKey, new TextEncoder().encode(at + text)));
    const res = await bot.default.fetch(new Request("https://b.test/", { method: "POST", body: text, headers: { "X-Signature-Ed25519": sig, "X-Signature-Timestamp": at } }),
      { ...env, WAIT_MS }, { waitUntil: (p) => waits.push(p) });
    return res.json();
  };
  hang = (url) => !url.includes("again=");
  a = await slow({ type: 2, data: { name: "price", options: [{ name: "item", value: "id:13468" }] } }, "100");
  check("still not there in time: it says it's thinking", a.type === 5 && waits.length === 1, a);
  await Promise.all(waits);
  check("then the answer takes its place", late.length === 1 && late[0][0] === "PATCH" && late[0][1] === "https://discord.com/api/v10/webhooks/9/tok/messages/@original"
    && late[0][2].flags === 1 << 15 && JSON.stringify(late[0][2]).includes("## Black Lotus") && late[0][2].allowed_mentions.parse.length === 0, late);
  a = await slow({ type: 2, data: { name: "dungeon", options: [{ name: "market", value: "120" }] } }, "100"); await Promise.all(waits);
  check("a late \"nothing here\" isn't left hanging", a.type === 5 && late.length === 2 && late[1][2].flags === 0 && /no dungeon list for Horde RP/.test(late[1][2].content), late[1]);
  // refused by Discord: once more when it says there's no such message yet, then a plain sentence instead of "thinking"
  const replies = [], before = globalThis.fetch;
  globalThis.fetch = async (url, o = {}) => { if (!String(url).includes("/webhooks/")) return before(url, o); late.push(["PATCH", String(url), JSON.parse(o.body)]); const [code, why] = replies.shift() || [200, {}]; return new Response(JSON.stringify(why), { status: code }); };
  late = []; replies.push([404, { code: 10015 }]);
  await slow({ type: 2, data: { name: "dungeon", options: [{ name: "market", value: "113" }] } }, "100"); await Promise.all(waits);
  check("too quick for Discord: the same answer again", late.length === 2 && JSON.stringify(late[0][2]) === JSON.stringify(late[1][2]), late);
  late = []; replies.push([400, { code: 50035 }]);
  await slow({ type: 2, data: { name: "dungeon", options: [{ name: "market", value: "113" }] } }, "100"); await Promise.all(waits);
  check("refused: it says so in words", late.length === 2 && /didn't come through/.test(late[1][2].content) && late[1][2].content.includes("400, 50035"), late);
  globalThis.fetch = real;
}

const usual = globalThis.fetch;
let there = [], sent = [], jpg = true, answer = 200;
globalThis.fetch = async (url, o = {}) => {
  url = String(url);
  if (url.includes("/channels/88/messages")) {
    if (o.method === "POST") { sent.push([o.headers.Authorization, JSON.parse(o.body.get("payload_json")), o.body.get("files[0]")]); return new Response("{}", { status: answer }); }
    return new Response(JSON.stringify(there));
  }
  if (url.includes("/best/week.jpg")) return new Response(jpg ? new Uint8Array([1, 2, 3]) : "no", { status: jpg ? 200 : 404 });
  return usual(url.replace(/\?t=\d+$/, ""), o);
};
const post = (now) => bot.weekPost({ BOT_TOKEN: "test", WEEK_CHANNEL: "88" }, now);
const monday = 1798560000 - 12 * 3600;
check("the week: posted", await post(monday) === "posted" && sent.length === 1 && sent[0][0] === "Bot test" && sent[0][2].name === "week.jpg" && sent[0][2].size === 3, sent);
part = sent[0][1];
check("the week: names nobody by a ping, says which week", part.allowed_mentions.parse.length === 0 && JSON.stringify(part).includes("Week of 12/22/2026") && JSON.stringify(part).includes("<t:1798560000:R>") && part.components[0].components[0].items[0].media.url === "attachment://week.jpg", part);
there = [{ author: { bot: true }, components: part.components }];
check("the week: never twice", await post(monday + 60) === "already posted" && sent.length === 1);
there = [{ author: { bot: false }, components: part.components }, { author: { bot: true }, components: [{ content: "Week of 12/15/2026" }] }];
check("the week: last week's post doesn't stop it", await post(monday) === "posted" && sent.length === 2);
check("the week: a late start doesn't post the old week", await post(1798560000 + 5) === "no records this week" && sent.length === 2);
files["best/lists.json"].week = null;
check("the week: none played, nothing posted", await post(monday) === "no records this week" && sent.length === 2);
files["best/lists.json"].week = week; there = []; jpg = false;
check("the week: no picture, nothing posted", await post(monday).catch((e) => e.message) === "the picture: 404" && sent.length === 2);
jpg = true; answer = 403;
check("the week: Discord says no: it's an error in the log", await post(monday).catch((e) => e.message) === "posting: 403");
let waited = null; answer = 200; there = [];
bot.default.scheduled({}, { BOT_TOKEN: "test", WEEK_CHANNEL: "88" }, { waitUntil: (p) => { waited = p.catch(() => "x"); } });
await waited;
check("the clock starts it", waited !== null);
globalThis.fetch = usual;

const press = (over = {}) => send({ type: 3, guild_id: "77", member: { user: { id: "42" }, roles: [] }, data: { custom_id: "role:users" }, ...over });
r = await press();
check("the button gives the presser the Users role", calls.length === 1 && calls[0][0] === "PUT" && calls[0][1].endsWith("/guilds/77/members/42/roles/5") && r.body.data.flags === 64 && /have the Users role now/.test(r.body.data.content), [calls, r]);
r = await press({ member: { user: { id: "42" }, roles: ["5"] } });
check("pressed again: nothing sent", calls.length === 1 && /already/.test(r.body.data.content), r);
r = await press({ guild_id: "78" });
check("another server: nothing sent", calls.length === 1 && r.body.data.flags === 64, r);
roleStatus = 403; r = await press();
check("Discord says no: it says it didn't work", /didn't work/.test(r.body.data.content), r);

const labels = JSON.parse(readFileSync(join(root, "config.json"), "utf8")).house_labels;
const mine = Object.fromEntries(bot.HOUSES.flatMap(([, l]) => l.map(([k, id]) => [id, k])));
check("the same auction house names as the site", Object.entries(mine).length === 12 && Object.entries(mine).every(([id, k]) => labels[id] === k), [labels, mine]);
check("coins", bot.coins(1234567) === "123g" && bot.coins(12345678) === "1,234g" && bot.coins(5) === "5c" && bot.coins(30000) === "3g" && bot.coins(250) === "2s 50c");

const shown = JSON.parse(execFileSync(process.platform === "win32" ? "python" : "python3", ["tools/discord_bot.py", "show"], { cwd: root, encoding: "utf8", env: { ...process.env, DISCORD_BOT_TOKEN: "", PYTHONIOENCODING: "utf-8" } }));
const market = shown.commands[1].options[0].choices;
check("/best offers all 12", market.length === 12 && market.every((c) => bot.houseName(Number(c.value)) === c.name), market);
const listed = shown.commands.map((c) => c.name), inList = JSON.stringify(shown.list);
check("the commands: these four, each with its auction house or item", listed.join() === "price,best,movers,dungeon" && shown.commands.slice(1).every((c) => c.options[0].choices.length === 12));
check("the list in #updates has every command and a picture of each", listed.every((n) => inList.includes(`**/${n}**`) && inList.includes(`attachment://${n}.`)) && shown.list.flags === 1 << 15, shown.list);
for (const c of shown.commands) {   // the bot answers every command it lists
  const got = await use(c.name, c.name === "price" ? { item: "Black Lotus" } : { market: "113" });
  check(`/${c.name} is answered`, got.body.type === 4 && !/don't know that one/.test(got.body.data.content || ""), got.body);
}
check("the release post is the newest version only", /^Margin Tools \d+\.\d+\.\d+ is out$/.test(shown.addon.embeds[0].title) && !shown.addon.embeds[0].description.includes("## ") && shown.addon.embeds[0].description.length < 4096, shown.addon);
check("the button is the one the bot answers", shown.welcome.components[0].components[0].custom_id === "role:users");

console.log(`${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
