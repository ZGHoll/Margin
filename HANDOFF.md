# Handoff: where Margin stands (12/21/2026, late evening)

For the next Claude session. Read CLAUDE.md and DECISIONS.md first; this is only what's in flight. Keep it short: when
something is done, take it out (git keeps it). The long version, with every finished item: `git show f76d786:HANDOFF.md`.

## Where things are
- **Addon 1.9.8** is out (CurseForge and Wago, 12/21, `addon-live` = d1eeeb6).
- Passed in game (Zach, 12/22): gold on the way, the Disenchant window with its arrows.
- **2.0 tonight (Zach, 12/22): launch, then its video Wed 12/23 morning.** Version 2.0.0, dated notes and every test are done on addon-2.0; it waits on
  his OK of the notes and a last look in game. Then: merge addon-2.0 into main, push, release-scanner, addon-live. The video script (2.0 + Windows app)
  is in the doc for him to record; Undercut (Wed 10 AM) moves to make room once he says when. Shaper's Terrace is charcoal now, swapped on all three sites.
- **2.0** is built on branch `addon-2.0` (worktree C:\Users\zachd\Margin-2.0, local only) and in Zach's game. It holds
  everything from 1.9.8. `tools/hub_preview` there draws every page from the real code: run it after layout changes.
  Back to 1.9.8: run copy_addon.py from main.
- **Windows app 0.1.7** is public since 12/21: margintools.app/client (/app forwards there; not in the site's menu), code and releases at
  github.com/ZGHoll/margin-tools-app (`C:\Users\zachd\margin-tools-app`). New version: bump `appVersion`, `go run ./winres/make`,
  push, run its Release workflow, then `site/app.json` and the version on `site/client.html`. Zach's copy: `app/MarginTools.exe`.
- `main`: the live site, hourly data, release workflows. `restyle-1.9` is finished: nothing left on it.

## Waiting on Zach
- **2.0, to look at in game** (all built and tested, not all seen): Back, search in the header, a market per character, Your crafts,
  Leaderboards with three records, Settings, the login message, flat windows, slotted buttons, the Raid page with its length slider. Then the "release it".
- **2.0's notes** (12/22): drafted on addon-2.0 (addon/RELEASE_NOTES.md, site/whats-new.html), waiting on his OK. On release day: put the date in
  whats-new (it says MM/DD/YYYY), set the .toc to 2.0.0, and take the craft requests lines out if guild messages turn out not to work.
- **SignPath** (free signing, DECISIONS.md): two-factor on GitHub is on (12/21). Apply at signpath.org/apply once people use the app: they want
  proof of a reputation. Zach's part: name, email, terms, CAPTCHA. After approval: CODE_SIGNING.md, the page's wording, release.yml.
- Gallery cards: ten in Drive "Margin gallery cards/1.9.8 look" to put on CurseForge and Wago. The raid night card waits for 2.0;
  redo home, dungeons and settings then (Videos\Source\n\gallery\cards.py).
- TikTok stories (phone only): the mage one and the weekly gold one.
- In game only: does a copper price under 10g post; is a sold commodity's buyoutAmount each or in all; party tracking in a real group
  (`/margin party`, a full clear, an upload); a character on RP PvP and on the Alliance side to confirm those two market sets.
- Competition: the prize (leaning 125g in all, 25g each) and the start date; then `site/competition.json` ("on": true, dungeon, prize,
  starts and ends in UTC, rules). Always worded "Horde PvP parties for now". The winner's ruleset can be read from Blizzard's lookup
  (tools/diag_character.py).
- Optional: a Rate Limiting binding named UPLOAD_LIMIT in Cloudflare.
- A friend's PC said "Cannot run this application" (parked: a screenshot, or their System type; ARM needs the arm64 build).

## Next
- Nodes (12/22): 1,517 spots added that VMaNGOS doesn't have (853 from ForeverCore's captures, 664 from EG Link; 788 of them on Zephras Isle),
  plus about 150 from uploads each hour (`site/found-nodes.json`). 73 routes became 78: Zephras Isle and Riverglades (herbs, ore), Swamp of Sorrows ore.
  How they were checked: opened nodes in EG Link are within 10 yards of a spot we know 86% of the time; Zephras captures and EG Link agree on
  the same node within 15 yards 43% of the time (3% by chance); none lands in the sea or on a cliff. To refresh: run both tools, `tools/ridge_maps.py`,
  `routes/build_routes.py`, tests. Still thin: Mount Hyjal ore (under the 40 a route needs), Riverglades herbs (a sparse route), Teldrassil ore
  (none seen by anyone but GatherMate). Zach could ask: their GatherMate contact, or the Questie team (a private archive of players' sessions).
  Ore per vein: uploads show 2.6 hits at 1 ore each (284 veins, but only a few players, no thorium); Margin says 2 (3.5 rich). Recheck with more.
  Everloot's open records (CC BY-SA 4.0, everloot.app/api/corpus/public?kinds=loot) hold every herb and ore pick with its position: being
  downloaded 12/22 at their limit of 30 requests an hour, then score and add like EG Link's.
  The scoring tools are on branch node-sources.
- Dungeon leaderboards + Windows app video: script is in the scripts doc (12/21), waiting on Zach's OK and recording. Recheck the records first.
- 2.0's item tooltips are built but off (`HB.ITEM_TIPS` in MarginHub.lua): "not worth it yet".
- Take the circle (`s.ring`, MarginRoute.lua) off the route arrow; the arrow is placed by it, so anchor it to the window.
- Once 2.0 is out: the old home window in MarginHome.lua (its layout, not the shared pieces) can go, with its tests.
- Final bosses for Blackmaw Hold and The Shaper's Terrace (FINAL in MarginRun.lua), from a real run's boss list.
- App: an installer (after signing), the newer folder picker.
- Traffic: site/count.js counts visits except in automated browsers and ones left out at margintools.app/not-me (12/21). Zach opens that page
  once in each browser they use, phone included.
- 2.0 launch video: parked until 2.0 is nearly ready, then video and release together. About 90 seconds: the Mount Hyjal map draws
  itself (players' spots, refresh the count); the loop (you play, upload, Margin learns, everyone gets it); 2.0 opens and clicks through
  Flip, Craft, Dungeon, Route; a zone that still needs a route. Sketches in Drive "Margin videos/Scripts".

## Better routes (Zach, 12/19; "Build it" 12/21): built for 2.0, waiting on his test
- Live (site, every route): shared spots count each vein's own chance (Truesilver was 47% of Winterspring's ore, now 5%); routes go
  round mountains and water (`routes/ridges.json` from `tools/ridge_maps.py`: zone maps, spawn spots, five waters outlined by hand);
  stretches that force over 200 yards of either are left out (Zach's friend skips those too).
- In addon-2.0: `MarginLoop.lua` (Short/Full, Focus, skill, avoid a spot or a drawn shape, reverse, also mid-run) and the route page.
  Data: `routes/stops.json` -> Routes.lua `st/ks/sh/fm/fn/sm/sn`, MarginRouteItems, MarginRouteRidges; older addons ignore them.
- **The cleaner running view** (his "Yes", 12/21; mockup margin-2.0-routes-cleaner.png), in addon-2.0's MarginRoute.lua: world map line that
  fades where you've been, the way ahead on the minimap, distance and herb on the arrow, lap time and herbs in the gold window, the rest in an
  Options menu. Right-click the arrow skips. The arrow moves on 60 yards from a stop until his tracking is measured: `/margin route range`
  typed when a dot first shows, then gather it (kept as gold.seeYards).
- **Learned on the player's PC, never uploaded:** gold.empty (a stop come by 4 to 12 times running with nothing gathered leaves the loop, at
  most a quarter of them; gathering there or Options > Bring back empty stops returns it) and gold.ways (the way really ridden where the
  straight line didn't work; the line and arrow follow it). A route starts at the nearest stop, the way you're facing.
- In his game since 12/21, new Routes.lua too (he OKed copying it, always): waiting on his look at the route page and a real run.
- Then: a "still gives skill" filter, a goal ("40 Thorium Ore"), picked spots dimmed, herbs and ore in one loop, own finds added where they
  add the least running, the farm HUD (mockup first), share codes.
- The route lists show the game's own cursor pictures (flower in a hand, pick) and the skill in columns (his "2", 12/21): file ids 7958221 and
  7958227 in Forever's files. Waiting on his look in game.
- Auctionator lists can be pasted in 2.0 (paste box, search box, Share): names are looked up in the price file (MarginShop.lua).
- **Raid page changes** (12/22): built on addon-2.0 (MarginHubRaid.lua, new MarginRaidList.lua), reviewed, in his game: leaving out, adding, amounts passed (Zach, 12/22).
  Left out stays grey in the panel; own items per spec (`gold.raid.c[key].add`); typed amounts; Copy list (MARGINRAID1; code, read by the search box,
  /margin list and Settings > Share); Undo after Reset or a friend's list; outline gavel.
- **Craft requests** (12/22): built on addon-2.0 (MarginRequests.lua). From the Raid page ("Ask someone to craft"): the window lists who is online with
  Margin, their profession, level and what they can make; (reviewed, fixed, in his game and in the beta4 test zip) crafters get an alert like the cooldown one with a blip (`/margin crafts test`); answers under
  Crafting > Requests. Guild and party only. The alert and its sound passed (`/margin crafts test`, 12/22). Not tried between two players: whether Forever lets addons message a guild (`/margin crafts` says how the last one went),
  and what a sender's name looks like there. Later: friends outside the guild (whispers between addons), asking from the Shopping list.
- **Vendor items** (12/22): built on addon-2.0 (MarginVendor.lua), Buy all passed at a vendor (Zach, 12/22). BuyMerchantItem in stacks, bundles one a call.
- **After beta2, in Zach's game only**: the cleaner Disenchant window, "Disenchant items worth more sold", "Ignore alts/bank" on the Shopping list.
- **2.0.0-beta2 zip** for a tester (12/21): Drive "Margin 2.0 test". Packed from addon-2.0 in a scratch copy with release.py's build_zip, live
  prices and routes (config.json is needed there, or players' blocked paths are missed). Their errors come in as version 2.0.0-beta2. Schematics are bought with C_AuctionHouse.PlaceBid: passed in game (Zach, 12/22).
- One-click buy is faster in 2.0 (DECISIONS.md, "Quick clicking on Buy"): waiting on his try at the auction house.
- Numbers are estimates. Short against Full: herbs +20% nodes an hour, ore +3% (median). Respawn is the guess behind them: 10 minutes
  for herbs, 20 for ore (VMaNGOS, a private server's database: herbs 5, ore 10-45, Black Lotus 60). Nodes per lap will show it.
- SimpleRoutes and Routes are All Rights Reserved: ideas from their public pages only, never code or data.
- Other gathering route addons (Zach's CurseForge list, public pages read 12/21; no code or data taken). Worth building, in this order,
  after his OK: (1) move on once a stop is in tracking range, and pass near stops instead of onto them (GatherPath, GatherRoutes, Routely;
  the range is claimed as 100 to 185 yards: measure it in game first); (2) learn from the run: remember the ways really ridden, drop
  stops that keep being empty or skipped (GatherRoutes, Gathercraft); (3) start at the nearest stop, in the direction you face
  (GatherPath); (4) a "still gives skill" filter (most of them); (5) a goal, "40 Thorium Ore", with time left (Gather Me, Recolte);
  (6) picked spots dimmed until they could be back; (7) herbs and ore in one loop. Several have a farm HUD.
- Licences as their pages state them: MIT: GatherRoutes, Routely, Viliari, Farm Route Planner. GPL: Resource Survey (3.0), BV Gather Data (2, the
  same VMaNGOS spots as ours), Routely Data (3.0, from QuestieDB: ore and herb spots, could check ours; its count may repeat spots).
  All Rights Reserved: Gatherly, Xal's, BV Routing. GatherPath, Gathercraft and the rest: no licence seen, treat as reserved.
- Black Lotus's share is an estimate (one up at a time per zone): label it as one.
- No route yet: Riverglades, Shen'dralas, Deadwind Pass; ore in Mount Hyjal, Blasted Lands, Swamp of Sorrows.

## Ideas agreed, not built
- Other languages (text into a table, English first); load-on-demand parts.
- WoWInterface, once it's clear it lists WoW: Forever.
- Site: data.json prices split by market; phone tap targets and the cut-off gold per hour column of Dungeons and Farm routes (mockups
  first); one-folder pick; QR from addon to phone.
- Not checked: a Features part switched back on without a reload (cooldowns, craft timer); Opera's auto sync in a real Opera.

## Videos
- Scheduled on TikTok, YouTube and Instagram (Pacific): Sell, Tue 12/22 10 AM; Shaper's Terrace, Tue 6 PM; Undercut, Wed 12/23 10 AM;
  Hardcore, Thu 12/24 10 AM; Craft all now, Fri 12/25 10 AM. Zach's own: market report photos Wed and Thu 6 PM; records Craft vs buy Sat 12/26
  and Leveling a profession Sun 12/27 (refresh the prices). Next weekly gold: Mon 12/28.
- Captions and titles: the "Margin video scripts" Google Doc. Set covers before posting. Uploads through Chrome take 10 MB at most.
- Builders in Documents\Margin Tools\Videos\Source\n: wk.py (weekly gold), mg.py and sd.py (faceless news; sd.py "Is this slowing down?" is done, scheduled 12/22 3:00 PM on all three, Instagram story 3:05), ft.py and fn.py (on camera), fs.py (covers,
  stories), feat.py (feature demos), endcard.py and swapend.py (the ending), chk_safe.py (nothing under the apps' buttons), brand.py (logo header).
- Rules: blocks centered (110 to 970), the logo's top edge at y 240 or lower, captions end above 1740; news charcoal and gold with Suln on
  top, market videos navy, Hardcore red. Weekly gold: pick a craft whose profit held over two hourly checks, name no single flip.
- Recording: USB cable at 1080p for Camo (Wi-Fi dropped frames), OBS 1080x1920.
