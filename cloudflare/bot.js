// Margin's Discord bot: a small Cloudflare Worker of its own (margin-bot), apart from the uploads one, so neither can
// break the other. Discord calls it only when someone uses a command or presses its button; it never sees messages.
//
// /price item     The market price of an item at every auction house (from margintools.app/history, updated hourly).
// /best market    Today's best craft, flip, dungeon and farm route at one auction house (margintools.app/best.json).
// "Get the Users role" button (in #welcome): gives the person who pressed it that role, nothing else.
//
// Put live by .github/workflows/deploy-bot.yml, which runs tools/discord_bot.py. Needs: PUBLIC_KEY, GUILD_ID and
// USERS_ROLE (plain text, looked up by that script) and the secret BOT_TOKEN.

const SITE = "https://margintools.app";
const GOLD = 0xD6B26A;
export const HOUSES = [   // the same names as config.json's house_labels (tests/worker/test_bot.mjs checks)
  ["Horde", [["PvP", 113], ["Normal", 114], ["RP", 120], ["RP PvP", 124]]],
  ["Alliance", [["PvP", 110], ["Normal", 111], ["RP", 119], ["RP PvP", 123]]],
  ["Blackwater", [["PvP", 116], ["Normal", 117], ["RP", 121], ["RP PvP", 125]]],
];

const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
const say = (data) => json({ type: 4, data: { allowed_mentions: { parse: [] }, ...data } });
const quiet = (content) => say({ content, flags: 64 });   // only the person who asked sees it

export function coins(copper) {
  copper = Math.max(0, Math.round(copper || 0));
  const g = Math.floor(copper / 10000), s = Math.floor(copper / 100) % 100, c = copper % 100;
  if (g >= 100) return g.toLocaleString("en-US") + "g";
  if (g) return g + "g" + (s ? " " + s + "s" : "");
  if (s) return s + "s" + (c ? " " + c + "c" : "");
  return c + "c";
}

export function houseName(id) {
  for (const [side, list] of HOUSES) for (const [kind, n] of list) if (n === id) return side + " " + kind;
  return null;
}

async function load(path) {
  const r = await fetch(SITE + "/" + path, { cf: { cacheTtl: 300, cacheEverything: true } });
  if (!r.ok) throw new Error(path + ": " + r.status);
  return r.json();
}

// The item names, kept while this copy of the worker is awake: every letter typed in /price asks for them.
let names = null, namesAt = 0;
async function itemNames() {
  if (!names || Date.now() - namesAt > 3600e3) {
    const items = (await load("history/names.json")).items || {};
    names = Object.entries(items).map(([id, v]) => ({ id, name: v[0], low: plain(v[0]), slug: v[2] }));
    namesAt = Date.now();
  }
  return names;
}
const plain = (s) => String(s).toLowerCase().replace(/[’']/g, "").trim();

// Best matches first: the exact name, names that start with it, names with a word that starts with it, then the rest.
export function match(list, text, max = 25) {
  const q = plain(text);
  if (!q) return [];
  const words = q.split(/\s+/), found = [];
  for (const it of list) {
    if (!words.every((w) => it.low.includes(w))) continue;
    const at = it.low.indexOf(q);
    found.push([it.low === q ? 0 : at === 0 ? 1 : it.low.includes(" " + q) ? 2 : at > 0 ? 3 : 4, it.low.length, it]);
  }
  return found.sort((a, b) => a[0] - b[0] || a[1] - b[1] || (a[2].low < b[2].low ? -1 : 1)).slice(0, max).map((f) => f[2]);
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

async function price(options) {
  const text = String((options.item || "")).slice(0, 80);
  const list = await itemNames();
  const item = /^id:\d+$/.test(text) ? list.find((i) => i.id === text.slice(3)) : match(list, text, 1)[0];
  if (!item) return quiet(`I don't know an item called "${text.replace(/[`*_~|<>@\\]/g, "")}". Start typing its name and pick it from the list.`);
  const [index, shard] = await Promise.all([load("history/index.json"), load(`history/${Number(item.id) % (await shards())}.json`)]);
  const series = (shard.items || {})[item.id] || {};
  let cheapest = null;
  const fields = HOUSES.map(([side, houses]) => ({
    name: side, inline: true,
    value: houses.map(([kind, id]) => {
      const p = priceNow(series["1:" + id], index.today);
      if (!p || !p.now) return `${kind}: none listed`;
      if (!cheapest || p.now < cheapest.now) cheapest = { now: p.now, id };
      const off = p.normal ? Math.round((p.now / p.normal - 1) * 100) : 0;
      return `${kind}: **${coins(p.now)}**` + (Math.abs(off) >= 10 ? ` (${off > 0 ? "+" : ""}${off}%)` : "");
    }).join("\n"),
  }));
  return say({ embeds: [{
    title: item.name, url: item.slug ? `${SITE}/item/${item.slug}` : SITE, color: GOLD,
    description: cheapest ? `Cheapest at ${houseName(cheapest.id)}: **${coins(cheapest.now)}**` : "None listed at any auction house right now.",
    fields: cheapest ? fields : [],
    footer: { text: "Market prices. The % is against the usual price there. Updated" }, timestamp: index.updated,
  }] });
}
let shardCount = 0;
async function shards() { return shardCount || (shardCount = (await load("history/index.json")).shards || 256); }

async function best(options) {
  const id = Number(options.market), name = houseName(id);
  if (!name) return quiet("Pick one of the auction houses from the list.");
  const data = await load("best.json"), h = (data.houses || {})["1:" + id];
  if (!h) return quiet(`There's nothing for ${name} right now. Try again after the next hourly update.`);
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
  async fetch(request, env) {
    if (request.method !== "POST") return json({ ok: true, service: "margin-bot" });
    const text = await request.text();
    if (!(await fromDiscord(request, text, env))) return json({ error: "not from Discord" }, 401);
    const body = JSON.parse(text), data = body.data || {};
    if (body.type === 1) return json({ type: 1 });
    const options = Object.fromEntries((data.options || []).map((o) => [o.name, o.value]));
    try {
      if (body.type === 4) {   // letters typed in /price
        const found = match(await itemNames(), options.item || "");
        return json({ type: 8, data: { choices: found.map((i) => ({ name: i.name.slice(0, 100), value: "id:" + i.id })) } });
      }
      if (body.type === 3 && data.custom_id === "role:users") return await giveRole(body, env);
      if (body.type === 2 && data.name === "price") return await price(options);
      if (body.type === 2 && data.name === "best") return await best(options);
    } catch (e) {
      if (body.type === 4) return json({ type: 8, data: { choices: [] } });
      return quiet("Margin's prices didn't load. Try again in a minute.");
    }
    return quiet("I don't know that one.");
  },
};
