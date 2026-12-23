// Margin's Discord bot (cloudflare/bot.js) in Node: signed calls like Discord's, with stand-in price files.
import { readFileSync, writeFileSync, mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { execFileSync } from "node:child_process";

const here = dirname(fileURLToPath(import.meta.url)), root = join(here, "../..");
const tmp = join(mkdtempSync(join(tmpdir(), "mb-")), "bot.mjs");
writeFileSync(tmp, readFileSync(join(root, "cloudflare/bot.js"), "utf8"));
const bot = await import(pathToFileURL(tmp).href);

let passed = 0, failed = 0;
function check(name, ok, extra) { if (ok) passed++; else { failed++; console.log("FAIL " + name, extra === undefined ? "" : JSON.stringify(extra)); } }

const keys = await crypto.subtle.generateKey({ name: "Ed25519" }, true, ["sign", "verify"]);
const toHex = (b) => Buffer.from(b).toString("hex");
const env = { PUBLIC_KEY: toHex(await crypto.subtle.exportKey("raw", keys.publicKey)), GUILD_ID: "77", USERS_ROLE: "5", BOT_TOKEN: "test" };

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
  const e = r.body.data.embeds[0], horde = e.fields[0].value;
  check(item + ": the item and its page", e.title === "Black Lotus" && e.url === "https://margintools.app/item/black-lotus" && !r.body.data.flags, e);
  check(item + ": price and how far from usual", horde.includes("PvP: **8g 41s** (-16%)"), horde);
  check(item + ": near its usual price: no %", horde.includes("RP PvP: **3g 43s**\n") || horde.endsWith("RP PvP: **3g 43s**"), horde);
  check(item + ": an old listing isn't today's price", e.fields[1].value.startsWith("PvP: none listed"), e.fields[1].value);
  check(item + ": cheapest named in full", e.description === "Cheapest at Horde RP PvP: **3g 43s**", e.description);
}
r = await use("price", { item: "Rare Thing" });
check("listed nowhere", /None listed at any/.test(r.body.data.embeds[0].description) && r.body.data.embeds[0].fields.length === 0, r);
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
check("the release post is the newest version only", /^Margin Tools \d+\.\d+\.\d+ is out$/.test(shown.addon.embeds[0].title) && !shown.addon.embeds[0].description.includes("## ") && shown.addon.embeds[0].description.length < 4096, shown.addon);
check("the button is the one the bot answers", shown.welcome.components[0].components[0].custom_id === "role:users");

console.log(`${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
