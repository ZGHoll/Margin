// Margin's Discord bot: a small Cloudflare Worker of its own (margin-bot), apart from the uploads one, so neither can
// break the other. Discord calls it only when someone uses a command or presses its button; it never sees messages.
//
// /price item     The market price of an item at every auction house (from margintools.app/history, updated hourly), as a
//                 table this worker draws itself at /price/<item>.png.
// /best market    Today's best craft, flip, dungeon and farm route at one auction house (margintools.app/best.json).
// "Get the Users role" button (in #welcome): gives the person who pressed it that role, nothing else.
//
// Put live by .github/workflows/deploy-bot.yml, which runs tools/discord_bot.py. Needs: PUBLIC_KEY, GUILD_ID and
// USERS_ROLE (plain text, looked up by that script) and the secret BOT_TOKEN.

import TABLE from "./price-table.bin";   // the empty price table and its digits and coins (tools/price_table.py)

const SITE = "https://margintools.app";
const GOLD = 0xD6B26A;
const QUALITY = [0x9D9D9D, 0xFFFFFF, 0x1EFF00, 0x0070DD, 0xA335EE, 0xFF8000];   // a card's edge: the item's colour
export const HOUSES = [   // the same names as config.json's house_labels (tests/worker/test_bot.mjs checks)
  ["Horde", [["PvP", 113], ["Normal", 114], ["RP", 120], ["RP PvP", 124]]],
  ["Alliance", [["PvP", 110], ["Normal", 111], ["RP", 119], ["RP PvP", 123]]],
  ["Blackwater", [["PvP", 116], ["Normal", 117], ["RP", 121], ["RP PvP", 125]]],
];

const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
const say = (data) => json({ type: 4, data: { allowed_mentions: { parse: [] }, ...data } });
// Discord's newer message kind: a card with a coloured edge (parts: 10 text, 12 pictures) and a link button under it
const card = (color, parts, label, url) => say({ flags: 1 << 15, components: [{ type: 17, accent_color: color, components: parts },
  { type: 1, components: [{ type: 2, style: 5, label, url }] }] });
const quiet = (content) => say({ content, flags: 64 });   // only the person who asked sees it

function coinParts(copper) {   // the two biggest coins; whole gold from 100 up
  copper = Math.max(0, Math.round(copper || 0));
  const g = Math.floor(copper / 10000), s = Math.floor(copper / 100) % 100, c = copper % 100;
  if (g) return [[g, "gold"], ...(s && g < 100 ? [[s, "silver"]] : [])];
  if (s) return [[s, "silver"], ...(c ? [[c, "copper"]] : [])];
  return [[c, "copper"]];
}
export const coins = (copper) => coinParts(copper).map(([n, coin]) => n.toLocaleString("en-US") + coin[0]).join(" ");
function coinText(copper, env) {   // with Margin's coin icons, once tools/discord_bot.py has put them on the bot
  const have = JSON.parse(env.COINS || "{}");
  return coinParts(copper).map(([n, coin]) => `**${n.toLocaleString("en-US")}**` + (have[coin] ? `<:${coin}:${have[coin]}>` : coin[0])).join(" ");
}

export function houseName(id) {
  for (const [side, list] of HOUSES) for (const [kind, n] of list) if (n === id) return side + " " + kind;
  return null;
}

// One file from the site, as text. Now and then a fetch of the site hangs for 20 seconds while the next one answers at
// once (seen 12/23/2026), and Discord waits 3: so a second try starts after half a second, a third after that, and the
// first to answer wins. They ask by another address, or Cloudflare would make them wait for the one that hangs; the
// losers are let go, because only six can be open at once.
const TRIES = [0, 500, 1200], pause = (ms) => new Promise((r) => setTimeout(r, ms));
async function get(path) {
  let done = false;
  const stop = TRIES.map(() => new AbortController());
  const one = async (wait, n) => {
    if (wait) await pause(wait);
    if (done) throw new Error("not needed");
    if (n > 1) stop[n - 2].abort();
    const r = await fetch(`${SITE}/${path}` + (n ? `?again=${n}` : ""), { signal: stop[n].signal, cf: { cacheTtl: 300, cacheEverything: true } });
    if (!r.ok && r.status !== 404) throw new Error(path + ": " + r.status);
    const text = r.ok ? await r.text() : null;   // not there at all: no use asking again
    done = true;
    stop.forEach((s, k) => k === n || s.abort());
    return { text };
  };
  const { text } = await Promise.any(TRIES.map(one)).catch(() => ({ text: null }));
  if (text == null) throw new Error(path + " didn't load");
  return text;
}
const load = async (path) => JSON.parse(await get(path));

// The item names, {"items":{"13468":["Black Lotus",2,"black-lotus"],...}}, searched as text and never unpacked: the free
// plan allows about 10 ms of work a call, and unpacking 6,000 names alone took that (/price didn't answer, 12/23/2026).
let names = null, namesAt = 0;
async function itemNames() {
  if (!names || Date.now() - namesAt > 3600e3) {
    names = await get("history/names.json");
    namesAt = Date.now();
  }
  return names;
}
export function byId(text, id) {
  const at = text.indexOf(`"${id}":["`);
  return at < 0 ? null : entry(text, at);
}
function entry(text, at) {   // the item written at this place
  const colon = text.indexOf(":", at), row = JSON.parse(text.slice(colon + 1, text.indexOf('"]', colon) + 2));
  return { id: text.slice(at + 1, colon - 1), name: row[0], quality: row[1], slug: row[2] };
}

// Best matches first: the exact name, names that start with it, names with a word that starts with it, then the rest.
// It compares with the last part ("black-lotus"), where "Wizard's" is "wizard-s": 's is
// joined on both sides, so capitals and a left-out apostrophe don't matter.
export function match(text, typed, max = 25) {
  const q = String(typed).toLowerCase().replace(/[’']s(?![a-z])/g, "s").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
  if (!q) return [];
  const words = q.split("-"), found = [];
  // one or two letters are in nearly every name: then only names that start with them
  const look = q.length < 3 ? ',"' + q : words.reduce((a, b) => (b.length > a.length ? b : a)).replace(/(.{2})s$/, "$1");
  for (let at = text.indexOf(look); at >= 0; at = text.indexOf(look, at + 1)) {
    const end = text.indexOf('"', at + (q.length < 3 ? 2 : 0));
    if (text[end + 1] !== "]") continue;   // not in the last part
    const slug = text.slice(text.lastIndexOf('"', end - 1) + 1, end).replace(/-s(?=-|$)/g, "s");
    if (words.every((w) => slug.includes(w))) {
      const i = slug.indexOf(q);
      found.push([slug === q ? 0 : i === 0 ? 1 : slug.includes("-" + q) ? 2 : i > 0 ? 3 : 4, slug.length, slug, end]);
    }
    at = end;
  }
  return found.sort((a, b) => a[0] - b[0] || a[1] - b[1] || (a[2] < b[2] ? -1 : 1)).slice(0, max)
    .map((f) => entry(text, text.lastIndexOf('"', text.lastIndexOf('":["', f[3]) - 1)));
}

// Today's price and listings, and the usual price (the middle of the last 14 days), as the site's Prices page does it.
export function priceNow(series, today) {
  if (!series) return null;
  const days = series[1].map((price, i) => ({ day: series[0] + i, price, listed: series[2][i] || 0 })).filter((d) => d.price > 0);
  const last = days[days.length - 1];
  if (!last) return null;
  let past = days.filter((d) => d.day < today && d.day >= today - 14);
  if (past.length < 2) past = days;
  const sorted = past.map((d) => d.price).sort((a, b) => a - b);
  return { now: last.day >= today - 1 ? last.price : null, listed: last.listed, normal: sorted[Math.floor((sorted.length - 1) / 2)] };
}

// The price table as a PNG, put together from ready-made pieces: about 2 ms of work, well under the free plan's 10.
let kit = null;
const CRC = new Uint32Array(256).map((_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xEDB88320 ^ (n >>> 1) : n >>> 1; return n; });
function chunk(type, data) {
  const out = new Uint8Array(data.length + 12), view = new DataView(out.buffer);
  view.setUint32(0, data.length);
  for (let i = 0; i < 4; i++) out[4 + i] = type.charCodeAt(i);
  out.set(data, 8);
  let c = ~0;
  for (let i = 4; i < data.length + 8; i++) c = CRC[(c ^ out[i]) & 255] ^ (c >>> 8);
  view.setUint32(data.length + 8, ~c >>> 0);
  return out;
}
export async function drawPrices(prices) {   // prices: [Horde, Alliance, Blackwater], each with its four, null for none
  if (!kit) {
    const size = new DataView(TABLE).getUint32(0, true);
    kit = { ...JSON.parse(new TextDecoder().decode(new Uint8Array(TABLE, 4, size))), dots: new Uint8Array(TABLE, 4 + size) };
    const line = kit.width + 1;   // a PNG has one extra byte in front of every line
    kit.blank = new Uint8Array(line * kit.height);
    for (let y = 0; y < kit.height; y++) kit.blank.set(kit.dots.subarray(y * kit.width, (y + 1) * kit.width), y * line + 1);
  }
  const line = kit.width + 1, out = kit.blank.slice();
  const put = (name, x, y) => {
    const [at, w, h] = kit.parts[name];
    for (let r = 0; r < h; r++) out.set(kit.dots.subarray(at + r * w, at + (r + 1) * w), (y + r) * line + 1 + x);
  };
  const low = Math.min(...prices.flat().filter((p) => p !== null));
  let marked = false;
  prices.forEach((side, i) => side.forEach((copper, k) => {
    const x = kit.left + i * kit.col, y = kit.top + k * kit.row, mid = y + (kit.row - kit.parts.gold[2]) / 2 + 1;
    const mark = copper === low && !marked;   // the first of equals, the one named above the table
    if (mark) { marked = true; put("frame", x + (kit.col - kit.parts.frame[1]) / 2, y + (kit.row - kit.parts.frame[2]) / 2 + 1); }
    const on = mark ? "*" : "";
    if (copper === null) return put("none", x + ((kit.col - kit.parts.none[1]) >> 1), mid);
    coinParts(copper).forEach(([n, coin], part) => {
      const text = n.toLocaleString("en-US"), wide = [...text].reduce((sum, c) => sum + kit.parts[c][1], 0);
      let at = Math.max(x + 26, x + kit.ends[part] - wide);
      for (const c of text) { put(on + c, at, mid); at += kit.parts[c][1]; }
      put(on + coin, at + 3, mid);
    });
  }));
  const packed = new Uint8Array(await new Response(new Blob([out]).stream().pipeThrough(new CompressionStream("deflate"))).arrayBuffer());
  const head = new Uint8Array(13), view = new DataView(head.buffer);
  view.setUint32(0, kit.width); view.setUint32(4, kit.height); head.set([8, 3, 0, 0, 0], 8);
  return new Blob([new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", head),
    chunk("PLTE", Uint8Array.from(atob(kit.colours), (c) => c.charCodeAt(0))), chunk("IDAT", packed), chunk("IEND", new Uint8Array(0))]);
}

async function pricesOf(id) {   // an item's prices in the table's order, from the hourly files
  const piece = (of) => load(`history/${Number(id) % of}.json`);
  const [index, usual] = await Promise.all([load("history/index.json"), piece(256).catch(() => null)]);   // both at once
  const shard = index.shards === 256 && usual || await piece(index.shards);
  const series = (shard.items || {})[id] || {};
  return { updated: index.updated, all: HOUSES.map(([, houses]) => houses.map(([, house]) => priceNow(series["1:" + house], index.today))) };
}

let icons = null, iconsAt = 0;
async function iconOf(id) {   // icons.json as text too, for the same reason as the names
  if (!icons || Date.now() - iconsAt > 3600e3) {
    icons = await get("icons.json");
    iconsAt = Date.now();
  }
  const m = new RegExp(`"${Number(id)}":"([a-z0-9/_.-]+)"`, "i").exec(icons);
  return m && "https://render.worldofwarcraft.com/" + m[1];
}

async function price(options, env, origin) {
  const text = String((options.item || "")).slice(0, 80);
  const list = await itemNames();
  const item = /^id:\d+$/.test(text) ? byId(list, text.slice(3)) : match(list, text, 1)[0];
  if (!item) return quiet(`I don't know an item called "${text.replace(/[`*_~|<>@\\]/g, "")}". Start typing its name and pick it from the list.`);
  const [{ updated, all }, icon] = await Promise.all([pricesOf(item.id), iconOf(item.id).catch(() => null)]);
  const at = Date.parse(updated), page = item.slug ? `${SITE}/item/${item.slug}` : SITE;
  let low = null;
  all.forEach((side, i) => side.forEach((p, k) => {
    if (p && p.now && (!low || p.now < low.now)) low = { ...p, name: `${HOUSES[i][0]} ${HOUSES[i][1][k][0]}` };
  }));
  const off = low && low.normal ? Math.round((low.now / low.normal - 1) * 100) : 0;
  const words = { type: 10, content: `## ${item.name}\n` + (low
    ? `Cheapest: ${coinText(low.now, env)} at ${low.name}` + (Math.abs(off) >= 10 ? `\n-# ${off > 0 ? "▲" : "▼"} ${Math.abs(off)}% ${off > 0 ? "above" : "below"} its usual price there` : "")
    : "None listed at any auction house right now.") };
  const parts = [icon ? { type: 9, components: [words], accessory: { type: 11, media: { url: icon } } } : words];
  if (low) parts.push({ type: 12, items: [{ media: { url: `${origin}/price/${item.id}.png?v=${at}` }, description: `${item.name}: ` +
    HOUSES.map(([side, houses], i) => `${side} ` + houses.map(([kind], k) => `${kind} ${all[i][k] && all[i][k].now ? coins(all[i][k].now) : "none"}`).join(", ")).join(". ") }] });
  parts.push({ type: 10, content: `-# Updated <t:${Math.floor(at / 1000)}:R>` });
  return card(QUALITY[item.quality] || GOLD, parts, "Price history", page);
}

async function best(options) {
  const id = Number(options.market), name = houseName(id);
  if (!name) return quiet("Pick one of the auction houses from the list.");
  const [data, made] = await Promise.all([load("best.json"), load("best/index.json").catch(() => null)]), h = (data.houses || {})["1:" + id];
  if (!h) return quiet(`There's nothing for ${name} right now. Try again after the next hourly update.`);
  // The 2x2 picture (tools/best_pictures.py), if it shows these same prices; otherwise the words below.
  if (made && made.updated === data.updated && made.houses.includes(id)) {
    const at = Date.parse(data.updated), parts = [["Craft", h.craft && h.craft[0]], ["Flip", h.flip && h.flip[0]],
      ["Dungeon", h.dungeon && h.dungeon[0]], ["Farm route", h.route && `${h.route[1]} ${h.route[2] === "Mining" ? "ore" : "herbs"}`]];
    return card(GOLD, [
      { type: 12, items: [{ media: { url: `${SITE}/best/${id}.jpg?v=${at}` }, description: `Today's best at ${name}. ` + parts.filter((p) => p[1]).map((p) => p.join(": ")).join(". ") }] },
      { type: 10, content: `-# Estimates · updated <t:${Math.floor(at / 1000)}:R>` },
    ], "Open Margin", SITE);
  }
  const fields = [];
  const add = (title, row, text) => { if (row) fields.push({ name: title, value: text(row) }); };
  add("Craft", h.craft, (c) => `**${c[0]}**: ${coins(c[1])} profit each\n${c[2]}${c[3] ? " " + c[3] : ""}`);
  add("Flip", h.flip, (f) => `**${f[0]}**: ${coins(f[1])} profit` +
    (f[8] > 1 ? ` for all ${f[8].toLocaleString("en-US")}, about ${coins(f[9])} to buy` : `, ${coins(f[5])} to buy`) + `\n${f[2]}% below its usual price`);
  add("Dungeon", h.dungeon, (d) => `**${d[0]}**: about ${coins(d[1])} an hour each\n${d[2]} players, level ${d[3]}`);
  add("Farm route", h.route, (r) => `**${r[1]}** ${r[2] === "Mining" ? "ore" : "herbs"}: about ${coins(r[3])} an hour\n${r[2]} ${r[4]}+`);
  return say({ embeds: [{ title: `Today's best at ${name}`, url: SITE, color: GOLD, fields,
    footer: { text: "Estimates from auction house prices. Updated" }, timestamp: data.updated }] });
}

// /movers and /dungeon: a picture made every hour (tools/bot_lists.py), with what it says in words for screen readers.
const LISTS = { movers: ["Biggest movers at", "Nothing moved more than it usually does at", "All prices", SITE + "/prices"],
  dungeons: ["Best dungeons at", "There's no dungeon list for", "All dungeons", SITE + "/dungeons"] };
async function list(kind, options) {
  const id = Number(options.market), name = houseName(id), [title, none, label, url] = LISTS[kind];
  if (!name) return quiet("Pick one of the auction houses from the list.");
  const made = await load("best/lists.json").catch(() => null);
  if (!made) return quiet("That list isn't there right now. Try again after the next hourly update.");
  const says = (made[kind] || {})[id], at = Date.parse(made.updated);
  if (!says) return quiet(`${none} ${name} today.`);
  return card(GOLD, [
    { type: 12, items: [{ media: { url: `${SITE}/best/${id}-${kind}.jpg?v=${at}` }, description: `${title} ${name}. ${says}`.slice(0, 1000) }] },
    { type: 10, content: `-# ${kind === "movers" ? "Moves bigger than each item's usual day to day" : "Estimates"} \u00b7 updated <t:${Math.floor(at / 1000)}:R>` },
  ], label, url);
}

// Monday night (the times are in tools/discord_bot.py): this week's dungeon records, in #dungeon-runs, before the boards
// start over on Tuesday. Once a week, and not at all in a week without runs. Only names players chose to show.
export const day = (secs) => { const d = new Date(secs * 1000), two = (n) => String(n).padStart(2, "0"); return `${two(d.getUTCMonth() + 1)}/${two(d.getUTCDate())}/${d.getUTCFullYear()}`; };
export async function weekPost(env, now = Date.now() / 1000) {
  const fresh = (path) => fetch(`${SITE}/${path}?t=${Math.floor(now)}`, { cf: { cacheTtl: 0 } });
  const made = await fresh("best/lists.json"), week = made.ok && (await made.json()).week;
  if (!week || now < week.start || now >= week.next) return "no records this week";
  const api = `https://discord.com/api/v10/channels/${env.WEEK_CHANNEL}/messages`, mark = `Week of ${day(week.start)}`;
  const headers = { Authorization: "Bot " + env.BOT_TOKEN, "User-Agent": "DiscordBot (https://margintools.app, 1)" };
  const before = await fetch(api + "?limit=50", { headers });
  if (!before.ok) throw new Error("the channel: " + before.status);
  if ((await before.json()).some((m) => m.author && m.author.bot && JSON.stringify(m.components || []).includes(mark))) return "already posted";
  const picture = await fresh("best/week.jpg");
  if (!picture.ok) throw new Error("the picture: " + picture.status);
  const body = new FormData();
  body.append("payload_json", JSON.stringify({ flags: 1 << 15, allowed_mentions: { parse: [] }, components: [
    { type: 17, accent_color: GOLD, components: [
      { type: 12, items: [{ media: { url: "attachment://week.jpg" }, description: `This week's dungeon records. ${week.says}`.slice(0, 1000) }] },
      { type: 10, content: `-# ${mark} \u00b7 the boards start over <t:${week.next}:R>\n-# Want your name on them? Turn on "Show me on the leaderboards" in Margin Tools.` }] },
    { type: 1, components: [{ type: 2, style: 5, label: "All leaderboards", url: SITE + "/dungeons#d=boards" }] }] }));
  body.append("files[0]", new Blob([await picture.arrayBuffer()], { type: "image/jpeg" }), "week.jpg");
  const sent = await fetch(api, { method: "POST", headers, body });
  if (!sent.ok) throw new Error("posting: " + sent.status);
  return "posted";
}

async function fillIn(body, answer) {   // puts a late answer in place of "thinking" (it can't be for one person's eyes any more)
  const { flags = 0, ...data } = (await answer.json()).data;
  const put = (what) => fetch(`https://discord.com/api/v10/webhooks/${body.application_id}/${body.token}/messages/@original`, { method: "PATCH",
    headers: { "Content-Type": "application/json", "User-Agent": "DiscordBot (https://margintools.app, 1)" }, body: JSON.stringify(what) });
  let r = await put({ ...data, flags: flags & ~64 });
  if (r.status === 404) { await pause(1000); r = await put({ ...data, flags: flags & ~64 }); }   // it was quicker than Discord's own "thinking"
  if (r.ok) return;
  const why = await r.json().catch(() => ({}));   // never left at "thinking"
  console.log("A late answer wasn't taken: " + r.status + " " + JSON.stringify(why).slice(0, 500));
  await put({ content: `That answer didn't come through. Please try again.\n-# Discord said ${r.status}, ${why.code || "no reason"}` });
}

async function giveRole(body, env) {
  const member = body.member;
  if (!member || body.guild_id !== env.GUILD_ID) return quiet("That button only works in Margin's server.");
  if ((member.roles || []).includes(env.USERS_ROLE)) return quiet("You already have the Users role.");
  const r = await fetch(`https://discord.com/api/v10/guilds/${env.GUILD_ID}/members/${member.user.id}/roles/${env.USERS_ROLE}`, {
    method: "PUT", headers: { Authorization: "Bot " + env.BOT_TOKEN, "User-Agent": "DiscordBot (https://margintools.app, 1)",
      "X-Audit-Log-Reason": "Pressed the Users button" } });
  return quiet(r.ok ? "You have the Users role now." : "That didn't work. Please tell Suln in #general.");
}

const hex = (s) => new Uint8Array((String(s).match(/../g) || []).map((b) => parseInt(b, 16)));
async function fromDiscord(request, text, env) {   // Discord signs every call; anything else is refused
  const sig = request.headers.get("X-Signature-Ed25519") || "", at = request.headers.get("X-Signature-Timestamp") || "";
  if (!/^[0-9a-f]{128}$/i.test(sig) || !at) return false;
  try {
    const key = await crypto.subtle.importKey("raw", hex(env.PUBLIC_KEY), { name: "Ed25519" }, false, ["verify"]);
    return await crypto.subtle.verify({ name: "Ed25519" }, key, hex(sig), new TextEncoder().encode(at + text));
  } catch (e) { return false; }
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url), picture = /^\/price\/(\d{1,7})\.png$/.exec(url.pathname);
    if (picture && request.method === "GET") {   // the picture in a /price answer; Discord fetches it once and keeps it
      try {
        const { all } = await pricesOf(picture[1]);
        if (!all.flat().some((p) => p && p.now)) return json({ error: "none listed" }, 404);
        return new Response(await drawPrices(all.map((side) => side.map((p) => (p && p.now) || null))), { headers: { "Content-Type": "image/png", "Cache-Control": "public, max-age=3600" } });
      } catch (e) { return json({ error: "no prices" }, 503); }
    }
    if (request.method !== "POST") return json({ ok: true, service: "margin-bot" });
    const text = await request.text();
    if (!(await fromDiscord(request, text, env))) return json({ error: "not from Discord" }, 401);
    const body = JSON.parse(text), data = body.data || {};
    if (body.type === 1) return json({ type: 1 });
    const options = Object.fromEntries((data.options || []).map((o) => [o.name, o.value]));
    if (body.type === 4) {   // letters typed in /price
      const found = await itemNames().then((all) => match(all, options.item || "")).catch(() => []);
      return json({ type: 8, data: { choices: found.map((i) => ({ name: i.name.slice(0, 100), value: "id:" + i.id })) } });
    }
    if (body.type === 3 && data.custom_id === "role:users") return giveRole(body, env);
    const command = body.type === 2 && { price: () => price(options, env, url.origin), best: () => best(options),
      movers: () => list("movers", options), dungeon: () => list("dungeons", options) }[data.name];
    if (!command) return quiet("I don't know that one.");
    const answer = command().catch(() => quiet("Margin's prices didn't load. Try again in a minute."));
    const inTime = await Promise.race([answer, pause(Number(env.WAIT_MS || 2000))]);
    if (inTime) return inTime;
    ctx.waitUntil(answer.then((a) => fillIn(body, a)));   // Discord shows "Margin is thinking..." until then
    return json({ type: 5 });
  },
  scheduled(event, env, ctx) { ctx.waitUntil(weekPost(env).then((what) => console.log("Week: " + what))); },
};
