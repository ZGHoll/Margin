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
// Discord's newer message kind: a card with a coloured edge (parts: 10 text, 12 pictures) and a link button under it
const card = (color, parts, label, url) => say({ flags: 1 << 15, components: [{ type: 17, accent_color: color, components: parts },
  { type: 1, components: [{ type: 2, style: 5, label, url }] }] });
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

// The item names, {"items":{"13468":["Black Lotus",2,"black-lotus"],...}}, searched as text and never unpacked: the free
// plan allows about 10 ms of work a call, and unpacking 6,000 names alone took that (/price didn't answer, 12/23/2026).
let names = null, namesAt = 0;
async function itemNames() {
  if (!names || Date.now() - namesAt > 3600e3) {
    const r = await fetch(SITE + "/history/names.json", { cf: { cacheTtl: 300, cacheEverything: true } });
    if (!r.ok) throw new Error("names: " + r.status);
    names = await r.text();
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
  return { id: text.slice(at + 1, colon - 1), name: row[0], slug: row[2] };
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

async function price(options) {
  const text = String((options.item || "")).slice(0, 80);
  const list = await itemNames();
  const item = /^id:\d+$/.test(text) ? byId(list, text.slice(3)) : match(list, text, 1)[0];
  if (!item) return quiet(`I don't know an item called "${text.replace(/[`*_~|<>@\\]/g, "")}". Start typing its name and pick it from the list.`);
  const index = await load("history/index.json"), shard = await load(`history/${Number(item.id) % index.shards}.json`);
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

async function best(options) {
  const id = Number(options.market), name = houseName(id);
  if (!name) return quiet("Pick one of the auction houses from the list.");
  const data = await load("best.json"), h = (data.houses || {})["1:" + id];
  if (!h) return quiet(`There's nothing for ${name} right now. Try again after the next hourly update.`);
  // The 2x2 picture (tools/best_pictures.py), if it shows these same prices; otherwise the words below.
  const made = await load("best/index.json").catch(() => null);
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
