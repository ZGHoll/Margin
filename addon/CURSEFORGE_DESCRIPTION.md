# CurseForge page: Margin Tools (for 1.9.0, 12/20/2026)

**Summary line** (the short one under the name, max 128 characters):

> All-in-one gold making: AH help, shopping lists, craft profit, disenchant queue, dungeon tracker, farm routes, gold per hour.

---

**Margin Tools** shows what your time in WoW: Forever is really worth, at **real auction house prices** for your auction house. It comes from **[Margin](https://margintools.app)**, free gold-making tools for WoW: Forever, and gets fresh prices every day.

Type **/margin**, or click the minimap button. Every option is a switch in **Settings** (`/margin settings`).

**First time?** The home window asks what you do for gold (**Gather, Craft, Trade**, pick any) and shows what fits. **Settings > Features** turns off any part you don't use, completely. Prefer nothing popping up? **Quiet mode** keeps Margin's windows closed until you open them (its panels at the auction house and mailbox still show there, and cooldown alerts stay on).

## Home screen
Everything in one place: your auction house, gold per hour, farm routes for your zone, dungeon runs, shopping list, profession cooldowns and your auctions. Pick which tiles you see.

- **Today's best** at the top: the most profitable **craft, market flip, dungeon and farm route** at your auction house today. **Start** sets off the route.
- **Search any item** (`/margin find`) for its price: the cheapest market, how many are listed and sold a day, and a 10-day line for the busiest items. Windows, settings and routes too, and typos are fine.
- **Moving today:** materials and consumables whose price moved more than usual since yesterday.
- **Best dungeons and farm routes** for gold, as lists in the same window, with each dungeon's loading screen and each zone's map.
- **Two themes:** Margin navy and gold, or **Graphite** black and gray (`/margin theme`).

## Disenchanting
**The disenchant queue** (`/margin de`, or the **Disenchant** button on the home screen):
- Every item in your bags worth disenchanting, **most valuable first**, with the total.
- **One click or one key per item.** Set a key once; then press it to disenchant the next item, again and again. The button moves to the next item the moment a cast succeeds.
- **Better sold:** items worth more on the auction house (after its cut) or at a vendor stay out of the queue.
- Pick the qualities to include (green and blue by default). **Skip** or **Never** any item; equipment sets are always left alone.
- **This session:** how many you've disenchanted, what they were worth, and every dust, essence and shard you got.
- Opens by itself after a couple of disenchants by hand, when there's more to do.

**Disenchant value on tooltips:** hover any green, blue or purple weapon or armour:

> **Margin: disenchant ~16s 33c** (Soul Dust, Astral)

Hold **Shift** for every material with its chance, disenchanting against the vendor price, and the Enchanting skill needed.

## Dungeon tracker
Opens by itself in any dungeon or raid:
- **Every boss**, ticked off as it dies.
- A **clear timer** that stops at the last boss, with your **best time** for each dungeon.
- **Gold earned:** raw gold looted plus your loot at auction house prices (greys and soulbound items at vendor price), most valuable drops first.
- Compact view and resizable. A summary line in chat when you leave.

## Dungeon leaderboards
Fastest clear, most gold per hour and most gold in one run, from full clears players upload. The addon shows this week's best and where you stand; the full boards are on margintools.app. You show as **"A Margin player"** unless you choose to show a name.

## Professions
- **Profit in the profession window:** pick a recipe and see its **profit per craft** at your auction house and what each material costs. **Best you can make here** points at your most profitable recipe.
- **Add to shopping list:** choose how many to **Make** and add the materials in one click.
- **Time to finish:** craft several at once and a movable bar adds up the time until the last one is done.
- **Ready to craft:** once you've bought a list, the profession window shows what you can make from it.
- **Profession cooldowns** (Mooncloth, transmutes, Salt Shaker...) for all your characters, with a toast when one is ready.

## At the auction house
One Margin window beside the auction house, with three tabs: **Sell · Buy · Auctions**. It opens on the one that fits and stays one size, so nothing jumps.
- **Sell:** everything worth posting from your bags, most valuable first, priced a step under the cheapest listing (every item priced in one search when you open the auction house). **One click, one post**, and the next item slides in. **Warns before posting under what a vendor pays.** Right-click skips, Shift+right-click never sells it.
- **Buy:** your shopping list from margintools.app. **One click buys** each material when the price is what the listings showed; a price that went up waits for **Confirm**. Paste a new list right on the tab. Counts your bank and alts, and the list is shared across your account, so a **bank alt can do the buying**.
- **Auctions:** **your auction house, recognised** by itself (like **"Horde · PvP Market"**), the **undercut check** with **Cancel** stepping through what's been undercut, and **pricing help** when you put an item in Blizzard's sell box.
- **Deal tags:** listings well under their normal price get a green row and a "-38%" tag.
- Set a key for **Post next** and **Buy next** in Key Bindings > Margin Tools.
- **Normal prices on every item tooltip** (bags, loot, chat links) with how solid the price is (**Solid**, **Fair** or **Rough**), and how many you have across your characters.

## At the mailbox
A slim bar under your mailbox shows your auction mail: sales and the gold they brought on the left, bought and returned on the right. Open it with the game's **Open All**; your gold is counted either way.

## The GOLD window
One window, three tabs:
- **Session:** gather, skin, fish or farm, and see your **gold per hour** at your auction house's prices after its cut, with **smelting tips** when a bar sells for more than its ore.
- **This week:** what you made this week by source (auction sales, looted gold, vendor sales, quests) across your characters.
- **Runs:** your dungeon runs, most gold first, with your best time in each dungeon.

## Farm routes, no other addons needed
`/margin route` gives you a herb or ore loop for your zone:
- A **gold arrow** to the next area, with its distance.
- The **route on your minimap and world map** (works with OpenMap's seamless map too).
- A **gold sparkle** on the node near you, and the arrow says **"Here: Peacebloom"**.
- Routes learn from players' runs and steer round paths that turn out slow.

## Help map the new zones
**Mount Hyjal** has its first herb route, mapped by players. The **Riverglades and Shen'dralas** still need theirs. Margin Tools notes where you gather (`/margin nodes off` stops it). Type `/margin upload` and paste the code at **[margintools.app/upload.html](https://margintools.app/upload.html)**, or in Chrome, Edge or Opera on your computer, pick your saved file there once and the site syncs it on every visit. Uploads also keep Margin's vendor prices, recipe skill levels, dungeon numbers, disenchant odds and sales counts accurate for Forever (the auction sales you collect go in as item, quantity and price only, no names; **Share with Margin** in Settings turns that off).

## Lightweight and private
- No libraries. It does nothing until you loot, gather or hover, and windows update only when something changes. `/margin perf` shows how little it uses.
- Windows remember where you put them and can be resized from the corner. One that ended up off screen comes back with `/margin reset windows`.
- Settings can be for all your characters or just one, and you can **share your settings or a shopping list with a friend** as a code.
- **Nothing is sent anywhere by the addon.** Addons can't use the internet; your data only leaves your computer if you upload it yourself, and the gold ledger never does. Names stay out too, unless you turn on your leaderboard name.

## Commands
| Command | What it does |
|---|---|
| `/margin` | Home screen |
| `/margin settings` | All settings in one window |
| `/margin find <text>` | Search windows, settings, routes and items |
| `/margin de` | The disenchant queue (`on / off / full` for the tooltip line) |
| `/margin tracker` | Show or hide the dungeon tracker in a dungeon (`on` / `off` anywhere) |
| `/margin gold` | The GOLD window (Session, This week, Runs) |
| `/margin route` | Farm route for this zone |
| `/margin runs` | The GOLD window on Runs |
| `/margin ledger` | The GOLD window on This week |
| `/margin cd` | Profession cooldowns on all your characters |
| `/margin house` | Choose your auction house |
| `/margin list` | Paste a shopping list from margintools.app |
| `/margin upload` | An upload code for margintools.app/upload |
| `/margin theme` | Margin or Graphite |
| `/margin dock` | Put the auction house and profession panels back in place |
| `/margin reset windows` | Bring back a window that ended up off screen |
| `/margin help` | All commands |

## Prices
Margin Tools gets a **new price file every day**, so keep it updated in the CurseForge or Wago app. The home screen tells you how old your prices are.

---

*Free and open source (GPL-3.0), no paywall. Made by Suln for [Margin](https://margintools.app). Herb and ore spawn points come from the VMaNGOS world database and ForeverCore (GPL), and data from [Efficient Games](https://efficient.games), licensed under CC BY 4.0. Not affiliated with Blizzard Entertainment.*
