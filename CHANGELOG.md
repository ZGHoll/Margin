# Margin changelog

Margin (formerly Crafter's Ledger) is a free WoW: Forever crafting-profit site by Suln, live at https://margintools.app (suln.live until 2 Dec 2026, and it still forwards there).
Newest changes first. Nothing here is ever deleted; later entries note when something changed again.

## 5 Dec 2026
- Site: About lists all six tools and Margin Tools as it is now, upload by code first; Special thanks card tidied; titles and link previews cover every tool; Routes intro counts the real zones.
- What's new page for players (whats-new.html), linked from the footer; this CHANGELOG stays the detailed record.

## 4 Dec 2026
- Margin Tools 1.5.0 (in testing): price accuracy on tooltips (Solid/Fair/Rough, from days of prices and how often listed; the daily price file marks fair prices with "f"), "Cheapest you just saw", and quiet error reports (upload codes carry `e=`; the hourly update keeps addon_errors.json on the addon-errors branch, no names).
- Margin Tools 1.4.9 released (CurseForge file 10051036).
- Margin Tools 1.4.9: Sell your bags shows "ABOUT" and ">" instead of two symbols the game fonts don't have.
- Margin Tools 1.4.8 released (CurseForge file 10050979).
- Sold per day: every hourly run now counts how many of each crafted item, reagent and gathered item sold at each auction house, and keeps a day-by-day record (28 days, days midnight to midnight Pacific). Crafting rankings get a sortable **Sold/day** column (7-day average), and a recipe's details show a bar for each of the last 14 days for what it makes and its auction reagents. It's an estimate: a listing counts as sold if it left before running out of time, or a stack that shrank sold the difference; cancelled listings can't be told apart. The record is kept in the job's cache and published as sales.json; if the cache is ever lost, the next run takes the history back from the live site.
- Margin Tools 1.4.8 (tested in game 4 Dec evening): shopping list from the profession window, house recognised without a click, Buy next, Post button, upload codes (/margin upload) that also set your house on the site; the upload page gets Quick upload (paste a code, Upload again).
- Daily price release has a backup run at 23:41 UTC that only releases if the 22:23 run didn't go out.
- Tests: Margin Tools Lua tests and site code checks run on every push (tests/).
- Margin Tools 1.4.7 released (CurseForge file 10043834).
- Margin Tools 1.4.7: shopping lists from the site (Send to Margin Tools on craft details and the Shopping list tab; /margin list, paste window at the auction house), Search, Buy with Confirm, auto-filled quantity, home screen Shopping list tile, auction house in the home title bar.
- Item tooltips like in game on the site (Wowhead's tooltip script): craft names and icons, reagents, shopping list and dungeon drops, in a rounded box with a quality-colour glow.
- Margin Tools 1.4.6 released (CurseForge file 10042361).
- Margin Tools 1.4.6: auction house panel (house recognised with one click, deal tags, pricing help when selling, normal prices on tooltips), market names, normal prices and auction ID fingerprints in the daily price file.
- Auction houses are named by market on the site: Gold, Silver, Copper and Iron Market ("Horde · Gold Market"); the "pick your server" list is gone (Forever has no servers players know, and gives addons no server name).
- Routes got their own tab; sell-speed tags on crafts; publish fixes (site deploys take prices from the newest hourly run; only main publishes).

## 3 Dec 2026
- Margin Tools 1.4.5: 9 new farm routes (73 in 38 zones) from the VMaNGOS spawn database, new minimap icon, "Prices updated today/yesterday/N days ago".
- Farm routes now come from the VMaNGOS world database (GPL-2.0-or-later): CMaNGOS classic-db had almost no Thorium veins, so Eastern Plaguelands, Felwood, Un'Goro and other high-level zones had no ore routes.
- Crafting rankings: sell-speed tags (Sells fast / Steady / Slow), shown once an item has a day of listing history.
- Margin Tools 1.4.4: disenchant value on item tooltips (one line; Shift for the full list), and enchanting materials in the daily price file.
- Help us map these zones: a card under Farm routes and a strip on the homepage show how many spawn spots players have recorded in zones without routes (Riverglades, Mount Hyjal, Shen'dralas and gaps in older zones). A zone gets a community route once it has about 40 spots. Uploads with only gathered nodes or dungeon runs are now accepted.
- Gathering opens with a "Looking to farm a zone?" bar that jumps to Farm routes.
- Margin Tools 1.4.3 released on CurseForge: home screen (/margin) with Today's best, minimap button, one-click house picker (your faction's houses), drag-to-resize windows, and the route arrow, minimap and world map display (no TomTom needed; works with OpenMap).
- Farm routes now go area by area: spawn points within about 70 yards form one stop, so routes pass every patch where nodes can be. Estimates now include the travel between them, so nodes per hour are lower and more realistic (Durotar herbs: 57 → 41).
- New site icon: the addon's target and arrow (header, browser tab and link preview).
- Margin Tools 1.4.1 added /mt; 1.4.2 removed it again the same afternoon (/mt is the game's main tank command). Daily price releases start today.
- New: **Disenchant**. Enchanting material prices at your house, gear listed below what it disenchants into, and a disenchant-or-sell lookup for any green, blue or purple item (Vanilla odds, marked "?", until players' recorded disenchants confirm them).
- Farm routes show each route's `/margin route` code.
- Farm routes: every waypoint now sits on a real node spawn point (the one nearest the middle of its area) instead of between them.
- Market flips: each version of a random-suffix item ("of the Eagle", "of the Monkey"...) has its own normal price and is shown by name; deals now start at 25% below normal (was 40%).

## 2 Dec 2026
- New address: **margintools.app**. suln.live forwards there, so old links keep working. Uploads work from both.
- Contact email: hello@margintools.app, with an Email tile in the "Made by Suln" card.
- Margin Tools 1.3.0 released on CurseForge (formerly Margin Scanner): a gold-per-hour tracker for gathering, skinning, fishing and mob farming, valued at Margin's prices. New CurseForge address: curseforge.com/wow/addons/margintools. The site now calls the addon Margin Tools everywhere.
- Farm routes: herb and mining routes for 36 zones, with a map and TomTom waypoints (needs the TomTom addon).
- Dungeons: dungeons ranked by estimated gold per hour at your house, plus solo farms for mages and rogues.
- Market flips: items listed well below their normal price.
- Price charts on crafts show from 4 snapshots; prices now update about 3 minutes after Blizzard's.
- Polish: brighter coins, a note that prices are synced, Firefox no longer dims the page, rewritten About section.
- New link-preview image with the new address.
- Margin Tools 1.4.0 released on CurseForge: /margin route (64 herb and ore routes in 36 zones, with TomTom arrows), dungeon run records (/margin runs), Dungeons and Quests sources (off by default), opt-in node positions (/margin nodes on), and the grouped house list.
- House list grouped by faction (Alliance, Horde, Blackwater), busiest first, labelled busy / medium / quiet.
- Simpler house picker: no realm type step. Normal, PvP and Roleplay realms share the same auction houses (checked: every listing matches), so the page lists each house once and price history and market flips cover everyone. Saved houses and old shared links carry over.

## 1 Dec 2026
- Fixed: Margin was only reading a few hundred items from Margin Scanner files, because WoW saves most of them as a plain list. It now reads all of them (about 16,700 in a full scan), so far more vendor prices come from the game, and full scans upload without an error.
- "Upload a scan" button in the top bar, and the addon banner links straight to the upload page.
- Margin Scanner 1.2 also records what your disenchants give, for the upcoming Disenchant tool.
- Upload page (suln.live/upload.html): players can upload their Margin Scanner scan, with an optional name for the contributors list. A value from players' scans is used once two players agree on it.
- Margin Scanner: a small WoW addon that reads vendor prices, item levels and quality straight from the game. Once a scan is uploaded, Vendor flips only list items whose vendor price was checked in game.
- Margin Scanner 1.2 also records recipe skill levels from trainers and recipe tooltips, replacing the borrowed Vanilla numbers (the ones marked "?").
- Every table can be sorted by clicking a column heading.
- Once your auction house is confirmed, the realm type and house pickers fold into one line with a Change button.

## 30 Nov 2026
- Flips is live: auction listings priced below what a vendor pays for them, best profit first, with how long each has been listed. A second list shows items that keep showing up cheap at your house. Item names link to Wowhead. Vendor prices are looked up a batch at a time, so the list grows over the first few hours.
- Market flips (in Flips): listings far below an item's normal price at your house, to buy and list again. Margin started learning normal prices today, so these begin to appear after about two days.
- About section: support for the project now sits on the Made by Suln card, and a new Special thanks card.
- New buttons at the top of the page: Crafting, Gathering, Disenchant and Flips. Crafting is the Margin you know. Disenchant and Flips are coming soon.
- Gathering: what herbs, ore, stone, bars, gems, leather, cloth and elemental items are worth at your auction house, with a 7-day trend arrow and how many Margin recipes use each one.
- "Best use" tells you whether smelting (or a simple recipe that only adds vendor items) pays more than selling the item raw, after the auction house cut. Smelting skill numbers are from Vanilla and marked with a ?.
- Farming session calculator: add what you gathered and how long it took to see your gold per hour, then save sessions to compare farming spots.
- Short links: suln.live/#gathering opens the Gathering section.

## 29 Nov 2026
- NPC names in "Where to get it" now link to Wowhead's WoW Forever database (opens in a new tab). Trainers are shown by name when there are 12 or fewer.
- Recipes that drop from creatures now name them, with zones: "Drops from X (Zone)". Recipes that drop from huge numbers of creatures say "Random drop from many creatures".
- Zone names added next to trainers and vendors (taken from QuestieDB; credited in THIRD_PARTY_NOTICES.md).
- "Where to get it" added to each recipe: trainers, vendors (with Merchant's Favor or gold prices), quests, containers, drops. A "?" means the data is borrowed from Vanilla and unconfirmed for Forever.
- Alerts: a Discord ping if an update fails, and a watchdog that restarts the update if data gets more than 2 hours old.
- Fixes and polish: thin-market pill, clicking a top-3 card opens its recipe, the shopping list uses the selected house's prices, a five-item house finder with exact/close/far readout, coin box layout.

## 27 Nov 2026
- Skill requirement shown on crafts ("Skill 150"), plus a "My skill" filter. Data comes from LibProfessionDB (MIT licence, credited). A "?" marks borrowed Vanilla numbers.
- Hand-confirmed skill numbers for Tailoring (56 of 57 checked were 20-45 lower than the borrowed numbers). Other professions still to be checked.
- Rankings show the top 50 with a "Show 50 more" button; search and favorites ignore the limit.
- Link preview card (Open Graph) so shared links show a title and image.
- About section: "Made by Suln" card and a support link.

## 25 Nov 2026
- Renamed from Crafter's Ledger to Margin ("Crafting profits for WoW Forever").
- Realm types: Normal, PvP, Roleplay and Roleplay PvP are all available, with a realm type picker. House choice is remembered per realm type.
- Update schedule made self-restarting after GitHub skipped scheduled runs.

## 24 Nov 2026
- Page redesign: custom profession menu with icons, house confirmation prompt, price settings behind one button, house finder.

## Earlier
- First version: hourly auction data from Blizzard, crafting profit rankings for Tailoring, then more professions, plus shopping list, craft vs buy, raid consumables planner, leveling helper, favorites, price history charts, light/dark mode, shareable links and mobile layout.
