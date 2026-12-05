# CurseForge page: Margin Tools (for 1.6.0)

**Summary line** (the short one under the name, max 128 characters):

> Gold making in one addon: auction house help, undercut checks, shopping lists, profit per craft, farm routes, gold per hour.

---

**Margin Tools** shows what your time in WoW: Forever is really worth, at **real auction house prices** for your auction house. It comes from **[Margin](https://margintools.app)**, free gold-making tools for WoW: Forever, and gets fresh prices every day.

Type **/margin**, or click the minimap button. Every option is a switch in **Settings** (`/margin settings`).

## Home screen
Everything in one place: your auction house, your gold per hour, farm routes for the zone you're in, your dungeon runs, your shopping list, and every setting as an on/off switch.

**Today's best** sits at the top: the most profitable **craft, market flip, dungeon and farm route** at your auction house today. You also get it as one line in chat when you log in. Start the route with one click.

## Gold per hour
Gather, skin, fish or farm mobs, and a small window shows your **gold per hour**, valued at your auction house's prices after the auction cut.
- Time farmed, gold earned and nodes per hour, with **smelting tips** when a bar sells for more than its ore.
- Dungeon loot and quest rewards can count too (switches in Settings).
- **Dungeon runs** are timed and saved (`/margin runs`), so you can compare which runs pay best.
- **Your gold ledger:** "This week +412g" on the home screen; click it for what you made by source (auction sales, looted gold, vendor sales, quests) across your characters. Kept 30 days, never uploaded.

## Farm routes, no other addons needed
`/margin route` gives you a herb or ore loop for the zone you're in (73 routes in 38 zones):
- A **gold arrow** that points to the next area, with its distance. Drag it anywhere; right-click to skip an area.
- The **route on your minimap and world map** (works with OpenMap's seamless map too).
- A route section in the gold window comparing **your gold per hour with the route's estimate**.
- A **gold sparkle** on the herb or ore node near you, and the arrow says **"Here: Peacebloom"** (`/margin sparkle off` to turn it off).

Routes go **area by area**: head for each patch, grab what your herb or ore tracking shows, and the route moves on once you pass. If you chase a node ahead, it catches up.

## Disenchant value on tooltips
Hover any green, blue or purple weapon or armour:

> **Margin: disenchant ~16s 33c** (Soul Dust, Astral)

Hold **Shift** for the full list: every material with its chance, disenchanting against the vendor price, and the Enchanting skill needed. *(Chances are WoW Classic's tables until players' recorded disenchants confirm them for Forever.)*

## At the auction house
A Margin Tools panel sits to the right of the auction house window:
- **Your auction house, recognised.** The first time you open the auction house, Margin Tools checks the listings by itself and shows which auction house you're at as a market name like **"Horde · Gold Market"** (the same names as margintools.app). Remembered after that.
- **Deal tags:** listings well under their normal price at your house get a green row and a "-38%" tag.
- **Pricing help when you sell:** what the item usually sells for and the cheapest listed now. Undercutting by a lot? It warns you, one click fills in a fair price, and **Post** posts it right from the panel.
- **Sell your bags in a row:** on the Sell tab, what in your bags is worth posting, most valuable first. **Next** loads it at a fair price, **Post** posts it, and the next one comes up in the same spot.
- **Undercut check:** on the Auctions tab, Margin looks up everything you have listed and shows what's been undercut and the price that puts you back on top. **Cancel** steps through them (cancelled auctions come back by mail; Sell your bags posts them again).
- **Normal prices on every item tooltip** (bags, loot, chat links): "Margin: usually 1g 52s each at Gold Market", with how solid that price is (**Solid**, **Fair** or **Rough**) and the cheapest listing you just saw.

## At the mailbox
A slim bar shows what your auction sales brought in and what's waiting. **Collect all** opens auction mail only (sales, purchases, auctions back from the auction house), one at a time, and stops if your bags are full. Personal mail is left alone.

## Shopping lists
Build a list two ways:
- **In the profession window:** pick a recipe and see its **profit per craft** at your auction house, plus the **best recipe you can make** there. Choose how many to **Make** and press **Add to shopping list**.
- **On [margintools.app](https://margintools.app):** press **Send to Margin Tools** on a craft (or your Shopping list) and paste it in the window under the auction house panel, or with `/margin list`.

At the auction house, Margin Tools lists every material with what you have and what you still need:
- **Search** opens the item's listings with the quantity you need already filled in.
- **Buy** shows the total for what's still missing, and **Confirm** buys it. It warns you first if the price is far over normal. Then **Buy next** moves on to the next material.
- The list is shared by every character on your account, so a **bank alt can do the buying**. It stays until everything's bought, and it's on the home screen too.
- **Ready to craft:** once you have the materials, the profession window shows what you bought them for ("Long Silken Cloak ×3 · +45s each") with **Show**.

## Help map the new zones
The **Riverglades, Mount Hyjal and Shen'dralas** have no farm routes yet, because no database has their herb and ore spawns. Margin Tools notes where you gather (on by default; `/margin nodes off` stops it). Gather there, then type `/margin upload` and paste the code at **[margintools.app/upload.html](https://margintools.app/upload.html)**: no file to find. Each zone gets a route for everyone once players record about 40 spawn spots. You can watch the progress on margintools.app.

Uploads also keep Margin's vendor prices, recipe skill levels and dungeon numbers accurate.

## Lightweight and private
- No libraries. It does nothing until you loot, gather or hover, and windows update only when something changes. `/margin perf` shows how little it uses.
- Windows remember where you put them.
- Resize any window by dragging its bottom-right corner (or `/margin size`).
- **Nothing is sent anywhere.** Addons can't use the internet; your file only leaves your computer if you upload it yourself. If Margin Tools ever hits an error, it notes it quietly and it goes along with your next upload, so it gets fixed.

## Commands
| Command | What it does |
|---|---|
| `/margin` | Home screen |
| `/margin settings` | All settings in one window |
| `/margin gold` | Gold per hour window |
| `/margin route` | Farm route for this zone |
| `/margin house` | Choose your auction house |
| `/margin runs` | Your dungeon runs |
| `/margin ledger` | Your gold this week, by where it came from |
| `/margin de on / off / full` | Disenchant value on tooltips |
| `/margin ah on / off` | The auction house panel |
| `/margin list` | Paste a shopping list from margintools.app |
| `/margin upload` | A code with your gathered spots, for margintools.app/upload |
| `/margin prof on / off` | The profit and shopping list panel in the profession window |
| `/margin sparkle on / off` | The gold sparkle on route nodes |
| `/margin undercut on / off` | The undercut check on the Auctions tab |
| `/margin mail on / off` | Collect all at the mailbox |
| `/margin craftnext on / off` | Ready to craft in the profession window |
| `/margin size 120` | Window size (70 to 200) |
| `/margin help` | All commands |

## Prices
Margin Tools gets a **new price file every day** through CurseForge, so keep it updated in the CurseForge app. The home screen tells you how old your prices are.

---

*Free and open source (GPL-3.0). Made by Suln for [Margin](https://margintools.app). Herb and ore spawn points come from the VMaNGOS world database (GPL). Not affiliated with Blizzard Entertainment.*
