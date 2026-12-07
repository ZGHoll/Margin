# CurseForge page: Margin Tools (for 1.7.13)

**Summary line** (the short one under the name, max 128 characters):

> All-in-one gold making: AH help, shopping lists, craft profit, disenchant queue, dungeon tracker, farm routes, gold per hour.

---

**Margin Tools** shows what your time in WoW: Forever is really worth, at **real auction house prices** for your auction house. It comes from **[Margin](https://margintools.app)**, free gold-making tools for WoW: Forever, and gets fresh prices every day.

Type **/margin**, or click the minimap button. Every option is a switch in **Settings** (`/margin settings`).

## Home screen
Everything in one place: your auction house, gold per hour, farm routes for your zone, dungeon runs, shopping list, profession cooldowns and your auctions. Pick which tiles you see.

- **Today's best** at the top: the most profitable **craft, market flip, dungeon and farm route** at your auction house today, also as one line in chat when you log in.
- **Search** (`/margin find`): windows, settings, routes, and items on your characters with their normal price. Typos are fine.
- **Two themes:** Margin navy and gold, or **Graphite** black and gray (`/margin theme`).

## Disenchanting
**The disenchant queue** (`/margin de`, or the **Disenchant** button on the home screen):
- Every item in your bags worth disenchanting, **most valuable first**, with the total.
- **One click or one key per item.** Set a key once; then press it to disenchant the next item, again and again.
- **Better sold:** items worth more on the auction house (after its cut) or at a vendor stay out of the queue.
- Pick the qualities to include (green and blue by default). **Skip** or **Never** any item; equipment sets are always left alone.
- **This session:** how many you've disenchanted, what they were worth, and every dust, essence and shard you got.
- Opens by itself after you disenchant something by hand, when there's more to do.

**Disenchant value on tooltips:** hover any green, blue or purple weapon or armour:

> **Margin: disenchant ~16s 33c** (Soul Dust, Astral)

Hold **Shift** for every material with its chance, disenchanting against the vendor price, and the Enchanting skill needed.

## Dungeon tracker
Opens by itself in any dungeon or raid:
- **Every boss**, ticked off as it dies.
- A **clear timer** that stops at the last boss, with your **best time** for each dungeon.
- **Gold earned:** raw gold looted plus your loot at auction house prices (greys and soulbound items at vendor price), most valuable drops first.
- Compact view and resizable. A summary line in chat when you leave.

## Professions
- **Profit in the profession window:** pick a recipe and see its **profit per craft** at your auction house and what each material costs. **Best you can make here** points at your most profitable recipe.
- **Add to shopping list:** choose how many to **Make** and add the materials in one click.
- **Time to finish:** craft several at once and a movable bar adds up the time until the last one is done.
- **Ready to craft:** once you've bought a list, the profession window shows what you can make from it.
- **Profession cooldowns** (Mooncloth, transmutes, Salt Shaker...) for all your characters, with a toast when one is ready.

## At the auction house
A Margin Tools panel sits beside the auction house window:
- **Your auction house, recognised** by itself, shown as a market name like **"Horde · Gold Market"**.
- **Shopping list:** every material with what you have and still need. **Search**, **Buy** (warns first if the price is far over normal), **Buy next**. Counts your bank and alts, and the list is shared across your account, so a **bank alt can do the buying**.
- **Deal tags:** listings well under their normal price get a green row and a "-38%" tag.
- **Pricing help when you sell:** the usual price and the cheapest listed now, a warning if you undercut by a lot, and **Post** from the panel.
- **Sell your bags in a row** (reagent bag included): what's worth posting, most valuable first. **Never** hides an item for good.
- **Undercut check** on the Auctions tab, with **Cancel** stepping through what's been undercut.
- **Normal prices on every item tooltip** (bags, loot, chat links) with how solid the price is (**Solid**, **Fair** or **Rough**), and how many you have across your characters.

## At the mailbox
A slim bar shows what your sales brought in and what's waiting. **Collect all** takes auction mail only, about as fast as the game's Open All, and stops if your bags are full. Personal mail is left alone.

## Gold per hour and your ledger
Gather, skin, fish or farm, and a small window shows your **gold per hour** at your auction house's prices after its cut, with **smelting tips** when a bar sells for more than its ore. **Your gold ledger** shows what you made this week by source (auction sales, looted gold, vendor sales, quests) across your characters.

## Farm routes, no other addons needed
`/margin route` gives you a herb or ore loop for your zone:
- A **gold arrow** to the next area, with its distance.
- The **route on your minimap and world map** (works with OpenMap's seamless map too).
- A **gold sparkle** on the node near you, and the arrow says **"Here: Peacebloom"**.
- Routes learn from players' runs and steer round paths that turn out slow.

## Help map the new zones
The **Riverglades, Mount Hyjal and Shen'dralas** have no farm routes yet. Margin Tools notes where you gather (`/margin nodes off` stops it). Type `/margin upload` and paste the code at **[margintools.app/upload.html](https://margintools.app/upload.html)**: no file to find. Uploads also keep Margin's vendor prices, recipe skill levels, dungeon numbers and disenchant odds accurate for Forever.

## Lightweight and private
- No libraries. It does nothing until you loot, gather or hover, and windows update only when something changes. `/margin perf` shows how little it uses.
- Windows remember where you put them and can be resized from the corner.
- **Nothing is sent anywhere.** Addons can't use the internet; your data only leaves your computer if you upload it yourself.

## Commands
| Command | What it does |
|---|---|
| `/margin` | Home screen |
| `/margin settings` | All settings in one window |
| `/margin find <text>` | Search windows, settings, routes and items |
| `/margin de` | The disenchant queue (`on / off / full` for the tooltip line) |
| `/margin tracker` | The dungeon tracker |
| `/margin gold` | Gold per hour window |
| `/margin route` | Farm route for this zone |
| `/margin runs` | Your dungeon runs |
| `/margin ledger` | Your gold this week, by where it came from |
| `/margin cd` | Profession cooldowns on all your characters |
| `/margin house` | Choose your auction house |
| `/margin list` | Paste a shopping list from margintools.app |
| `/margin upload` | An upload code for margintools.app/upload |
| `/margin theme` | Margin or Graphite |
| `/margin dock` | Put every window back in its usual spot |
| `/margin help` | All commands |

## Prices
Margin Tools gets a **new price file every day** through CurseForge, so keep it updated in the CurseForge app. The home screen tells you how old your prices are.

---

*Free and open source (GPL-3.0). Made by Suln for [Margin](https://margintools.app). Herb and ore spawn points come from the VMaNGOS world database (GPL). Not affiliated with Blizzard Entertainment.*
