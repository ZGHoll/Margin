# Handoff: where Margin stands (12/28/2026, 11 AM)

For the next Claude session. Read CLAUDE.md and DECISIONS.md first; this is only what's in flight. Keep it short: when
something is done, take it out (git keeps it). The long version, with every finished item: `git show f76d786:HANDOFF.md`.

## Website: Plan is one answer (01/01/2027)

Zach picked "One answer" of four layouts. Live since 01/01/2027. What each part does: DECISIONS.md ("Plan is one answer"), NEWLOOK.md. Test: `tests/browser/test_answer.py`.

**Waits on Zach: try the polished window in game (built 01/01/2027, "Build all ten").** What and why: DECISIONS.md ("The addon's window without boxes"). Branch `polish` (worktree `Margin-polish`, from `fan`), merged into `fan` and `certified`, in Zach's game folder (**quit WoW and reopen it**: new file `MarginHubPlan.lua`).
- To look at in game, because only the game can say: the section growing out of its slanted picture (a stutter: make it a plain fade, `HB.grow` in MarginHubFan.lua), the mouse's back button (`GLOBAL_MOUSE_UP`, Button4), the fill under the price line (`SetVertexOffset` on a flat texture), and whether the picture behind the tracker gets in the way.
- How: one highlight per list `L.hi` (`light(L)`), scrolling and pages through `UI.tween` (keys "page", "band", "grow", "landed", "answer"; `UI.land` ends one, `UI.drop` forgets it), `UI.strip` the bar with a gold tip, `HB.spark` the ten-day line (`r.line10`), `HB.nothing` an empty page, `HB.band` the picture behind a page (`p.bandArt`, `bandRoute`, `bandWhole`, `bandHigh`). Tests: `test_polish.lua`, `test_itempage.lua`, `test_next.lua`.
- Opening screen: the hovered panel grows (`aim`, `goals`, `spread` in MarginHubFan.lua, tween key "fan"); `WIDER`, `CLOSER` and `MOVE` are how much wider, how much closer and how long. The row of sections the same way (`HB.aimStrip`, `drawStrip`, tween key "strip"; `STRETCH`, `GIVE`). Tried in game 01/01/2027, both places (Zach: "Feels right"); no errors in the save from 8:16 PM.
- The demo it was built from: the artifact "Margin addon, polished"; pictures in `8 Mockups and tests/Addon polish`.
**In Zach's game to try: one text size everywhere, each window its own size, the route's arrow (01/01/2027; only `/reload`).** To look at: the small windows (Sell, Buy, Auctions, Disenchant, bank, mailbox, vendor, craft timer, item card, the gold window with a route), dragging the route's window by its corner (the main window must stay as it is), hiding it with the x
(arrow gone, back with "Show route" or `/margin gold`), the item page's buttons on its price line. Zach's shared size is at 91% from dragging before this (Settings > Look > Window size). How: `MT.sizeOf`/`MT.setSize`, `gold.sizes`, `COMPACT` (MarginGold.lua), `follow` (MarginRoute.lua), `UI.small`; `test_sizes.lua`, `test_route_run.lua`, `test_looks.lua`. On `polish`, `fan` and `certified`.

**In Zach's game to try: Gathering, Dungeons and Raid as sections, no Plan, and a bigger Real Quick (01/01/2027, "Build it"; only `/reload`).** What and why: DECISIONS.md. To look at: the opening screen (the row along the bottom, Start here after `/margin` on a new character), the small button at the end of the bar and how the bar moves with the mouse (after the recording with the hitching), the grey logo in Graphite, the world map behind "All" (eight squares that meet: any hairline between them?), the opening screen without names under its numbers (the bottom line says them), "Start route" up top in Gathering (does the zone you picked stay while you go up to the button?), the opening screen's panels on a fast sweep (they dropped frames; 57 calls a frame now, was up to 226; if it still does, `/margin perf` and the save) and its words in the middle of the panels, the light on a
row (its point had holes at the corners and covered the price: both fixed), and Real Quick's windows with the corner to drag. On `polish`, `fan` and `certified`; `test_six.lua`, `test_fan.lua`, `test_polish.lua`, `test_next.lua`, `test_reals.lua`.
- How: `HB.farmKinds.gathering` / `.dungeons` and `HB.farmList(section)`; `HB.top(section)` is the best thing of a section, `HB.buildLow` the row along the bottom (MarginHubPlan.lua; "home" now opens "all"); a window with its own size on top of Margin's goes in `MarginGold.onScale`, its corner is `MarginRun.grip(f, {...})`.
- **At the next-three merge** the Skins pick goes beside Herbs and Ore on Farm routes, and into `HB.farmKinds.gathering` (the older note below says Farm).
- Listed, not done: "Alone" (solo farms) still has its own older look beside the other two picks on Best gold.

**In Zach's game to try: the dungeon tracker tidied, and a sign for Reals (01/01/2027, "Fading lines"; only `/reload`).** Time at the top with the best time across from it, Real Quick's band ("Reals today, 3 of 7", green "Done with Reals here", "Done with Reals for today" once no dungeon has any left), the bosses, the loot, the gold, with lines that fade out between them; "Start over" at the bottom. The small size has both numbers at the top. The solo farm view and the finished card match. To look at: does the band turn green as the last boss gives its Reals, and the loot list with a dozen things in it. On `polish`, `fan` and `certified`; the band is `MR.bands` (any addon), `R.band` in MarginReals.

**In Zach's game to try: a page's buttons in one spot (01/01/2027, "Go with 2"; only `/reload`).** Every page has the same top now (name, number, one line) with its buttons at the right, across from the name; the bottom is only the auction house, Scan and Sync. On Crafts and Where to go the row under the mouse has "Add to list" / "Start route" in the solid colour; clicking the row opens it. To look at: does the row's button get in the way when moving down a list, and Raid supplies, Level up and Buy & sell at the auction house (its three buttons are under each column's name now). On `polish`, `fan` and `certified`; `tests/addon/test_buttons.lua` holds it.
**Waits on Zach: try the addon's new window in game (01/01/2027).** Six sections and the fan they open on, built into the real addon: branch `fan` (worktree `Margin-fan`, from hub-ideas), merged into `certified` and in Zach's game folder (**quit WoW and reopen it**: new files `MarginHubFan.lua`, `MarginHubTrade.lua`, `MarginHubWhere.lua`, `MarginHubMoney.lua`, `Media/Seam.tga`).
Not in hub-ideas or next-three until he says so. What and why: DECISIONS.md ("Six sections in the addon's window"). Pictures: `8 Mockups and tests/Shorter menus, built`. Tests: `test_six.lua` (sections, picks, the new pages, search), `test_fan.lua` (the fan, strip, bar), `test_hub.lua`.
Also on `fan` only: crafts with something nobody can sell you (Persuader) show with a footnote, "also needs 2 Skin of Shadow" (`IT.own` / `IT.alsoNeeds` in MarginItems.lua, the same items as `bound` in data/recipe_fixes.json, `test_own.lua`). The site has had it since 01/01/2027.
- Where things went: Gathering, Dungeons, Solo farms, Runs and Leaderboards are Farm; Shopping list, Your bags, Auctions, Disenchant and Raid are Buy & sell; Flips is "Buy low"; Price moves and Watching are picks on Market; Your crafts is Cooldowns on Crafts; gold per hour, the auction ledger, the week and the goal open from Gold's one page; Your nodes from "In this zone".
- How: `HB.add(section, { tab = , pick = true })` is a page that is one of a tab's picks, `HB.picks(tab, {...})` their words and order, `HB.tabOf(key)` the tab a page belongs to. Another kind of farm goes in with `HB.farmKinds` and `HB.farmRow`.
- **When it goes into next-three:** add Skins to `HB.farmKinds`/`farmRow` and to Farm's picks; the kinds on Price moves sit where the picks are now, so they move into the panel; hub-ideas' newest commit (Real Quick on the finished-dungeon card) is missing there too. Then the sidebar's pictures (`Media/Nav*.tga` but NavSettings) can go.
- **Not seen in the real game yet:** the slanted edges, the soft seams, a bar near the screen's bottom edge, a controller, the three buttons on Buy & sell at the auction house. How the pictures get their shape: `Texture:SetVertexOffset` with eight texture coordinates (`cut` in MarginHubFan.lua).
- Real Quick's line on the card after a dungeon ("All 7 Reals" with a green check, or who wasn't looted) is in the game folder too, for the next dungeon run.

## Margin's Discord (12/23/2026)

- Server "Margin", invite that never expires: https://discord.gg/xarY7NYtBb (lands in #welcome). The invite is written once, in `site/discord.html`
  (margintools.app/discord); the site, app and addon all link there.
- #welcome and #updates are read-only; #general, #bug-reports and #ideas (forums, "Fixed" and "Added" tags are moderators-only).
- Members can't ping everyone, make private threads, add emoji, use outside apps or create events. Verified email, account over 5 minutes old, image filter on.
- Roles Testers, Supporters, Users: name tags, no permissions. Users isn't given out by itself (needs a bot or Discord's Community onboarding).
- Ko-fi (ko-fi.com/sulntv) gives Supporters to anyone who supports, one-time or monthly; it stays until removed by hand. Its bot has Manage Roles and Create Invite only, and its role must stay above Supporters. Not tried with a real donation yet.
- Role colours (Zach, 12/23/2026): Creator (only Suln, no permissions, top of the list) Margin's gold `d6b26a`; Testers a lighter navy
  `6a8fc8` (the real navy can't be read on Discord's dark background); Supporters sage green `9caf88`; Users left alone.
- #new-members (read-only) gets Discord's own "just joined" and boost messages, not #general (Zach, 12/23/2026).
- Example posts are pinned in #bug-reports and #ideas.
- The Margin bot: `cloudflare/bot.js` (its own Worker, margin-bot), `tools/discord_bot.py`, "Update the Discord bot" workflow. `/price`,
  `/best`, a Users role button in #welcome, and new addon and app versions posted in #updates, once each.
  Live and tried in the server (12/23/2026): both commands and the button. Its release post works (2.0.3, 12/23). Not yet seen: one for the app (0.1.8).
  Each call must stay under about 10 ms of work (Cloudflare's free plan), so bot.js searches names.json as text.
  Banner: `tools/bot_banner.py`. The Margin role may post in #welcome and #updates and sits above Users.
- #general-testing (#bot-testing until 12/27/2026; private: Zach, Testers, the bot): for trying the commands and new looks. Trial designs from 12/23/2026 are still posted there.
- **Testers' notes, every Monday morning** (12/30/2026): `python3 tools/tester_notes.py <folder> <last message id>` collects what Testers wrote there ("Testers' notes" workflow, locked with a key made for each run). They go in the Google Sheet
  "Margin - Tester feedback" (Drive, Margin Tools > 8 Mockups and tests); its Checks tab has the last message id gone through. Zach's scheduled task "Weekly tester feedback" does it, Mondays 9:39 AM Pacific.
  **Zach doesn't check the sheet by hand** (12/30/2026: "pull updates and suggestions from it without me needing to manually check it"): before planning or releasing addon work, or when he asks what testers said, read it, collect what's
  new since, and bring him what matters. After a release, bring "Fixed in" and "Where it stands" up to date. Needs Message Content Intent on for the bot.
- **#mockups** (12/30/2026; private like #general-testing, made by duplicating it; both are in Zach's private "development" category, so a channel made there is private too): mockups go there as they're made, each with a short note: `python3 tools/post_mockups.py <folder>` with the pictures and a posts.json. Only Margin's own.
  One made from a suggestion has `"from": "<link to the suggestion>"` and gets a button to it (the feedback sheet's Message column has the links). A post with a zip still goes to #general-testing. The Monday reading reads #mockups too (12/30/2026, Zach: "Yes, include it"), Testers only.
- The bot's replies (Zach's picks, 12/23/2026): /best is a 2x2 picture drawn each hour (`tools/best_pictures.py`, site/best/); /price is a card
  with a table the bot draws itself (`tools/price_table.py` makes cloudflare/price-table.bin; run it after changing the look).
  Icons in `design/bot-emoji`: coins, sections, Horde and Alliance (Blizzard's crests from the game files), Blackwater (drawn by us).
- `/movers` and `/dungeon` (12/23/2026): on, the full list of commands is posted in #updates (again by itself whenever the commands change), pictures hourly from
  `tools/bot_lists.py`. The week's records were tried there (posted once) and are set for Mondays 8 PM Pacific in #dungeon-runs: first real one 12/28.
- Monday's post: `weekPost` in bot.js, Cloudflare's clock, `0 4 * * TUE` UTC (Monday 8 PM Pacific), #dungeon-runs, once a week, none without runs. To
  try it again: the workflow's `test` box, `{"WEEK_CHANNEL": "general-testing", "WEEK_CRON": "<minute> <hour> * * *"}`, then a normal run **after** it finishes.
- A file that hangs: bot.js asks again after 0.5 and 1.2 s; past 2 s it says "thinking" and fills in the answer (tried live with `{"WAIT_MS": 1}`).
- "Brag" section, open to everyone: #big-flips, #mail-hauls, #big-drops, #dungeon-runs (Zach, 12/23/2026).
- The Discord link (12/23/2026): on the site; in the app and the addon (`MarginReport.lua`, Settings > Report a bug, `/margin bug`) out with 2.0.3 and app 0.1.8.
- Animated server icon: `5 Logos and banners/margin-discord-icon-animated.gif`. Needs Boost Level 1 (2 boosts) before Discord takes it. Still on navy: since 12/29/2026 the icon is the transparent logo
  (`margin-logo-transparent-round.png`; the old one is `margin-discord-icon.png`), so it needs redoing first.
- Artwork: `5 Logos and banners`.

## Margin Certified (12/27/2026)

- First part built on the branch `certified` (folder `C:\Users\zachd\Margin-certified`), not on `main`: 2.0.9 can go out without it. New file `MarginCrafters.lua` + `test_crafters.lua`.
- Waits on one real trade in game: does the game say "Trade complete", do the bags agree, is the other player's whole name there? After any trade, `/margin crafts trade` prints it.
  `/margin crafts trade test` shows the question. Then two players: ask, make, trade (the one who asked gets the question).
- After that: the badge, the card and the progress bar as in the mockup (`8 Mockups and tests/Margin Certified crafters`; testers were asked in #general-testing), which needs uploads, name rules and mail.
- **Promoting it: pinned by Zach (12/27/2026: "Pin that, I want to expand once we've tested").** Bring it back up once the trade check in game has passed. The plan so far:
  1. Guilds first (requests only reach guild and party today): ask a few guild leaders to have their crafters try it.
  2. 10 to 20 first crafters from Discord, ideally all on Horde PvP. They earn the badge like everyone else; none is given away.
  3. Crafters promote themselves: a picture of their record to share, and a line they can paste into trade chat ("Alchemy 300, Margin Certified, 34 crafts done").
  4. A video that opens on handing a stranger 60g of materials.
  5. One Reddit post at launch, as the maker, with a picture, asking "How would you cheat this?"; also Blizzard's WoW: Forever forum.
  - Video and Reddit wait until about 10 people have earned the badge, and until requests can reach strangers.
  - Never in the addon: Blizzard's addon policy bans ads and advertising goods or services, so no trade chat messages from Margin and no pushing the badge.
  - r/wowaddons (rules sent by Zach, 12/31/2026): a post needs an "AI Disclaimer:" that says what AI was used for, the right flair, real screenshots, and a description in Zach's own words (AI for grammar
    only, never a finished text from here). Downloads from CurseForge, Wago, WoWInterface or GitHub; no link shorteners; no donation link without asking the moderators. One release post and two
    big updates a week. They check the code for needless globals and outdated functions: 2.0.9 sets 49 globals and still asks `IsPlayerSpell` / `IsSpellKnown` first. **Done for 2.1 (12/31/2026, Zach: "Clean them up"), on `hub-ideas`, `certified`
    (Zach's game, not tried in game yet) and `next-three`:** the parts are in Margin's own table (`ns`), only 7 names stay global, and `tests/addon/lint.py` fails on a new global or an outdated function. Cultivate's old names
    are there while it's installed; Cultivate itself still uses `IsPlayerSpell`: look at that before its own next release. So the release post waits for 2.1.
  - r/wow: your own work at most once every 7 days. The rules of a WoW: Forever subreddit weren't found: read its sidebar first.

- **Recipes** (12/31/2026): after a patch that changes recipes, set `BUILD` in `tools/recipe_check.py` and `tools/level_recipes.py` to the new game version, run the first, commit `data/recipe_fixes.json`, and once the
  hourly update has run, the second one on `hub-ideas` (Level up's file). A newer source than any website: the game's own `Cache/ADB/enUS/DBCache.bin` holds every live hotfix (how to read it: `XFTH` records; checked 12/31, no recipe differed).
  Still open: 38 skill levels with a "?" and 57 with none, and six new crafts Blizzard's web data doesn't have at all (Blessed Moonwell Water, Dark Iron Brazier, Wisplight Lantern, Moongazer's Lens, Drums of Glory,
  Shroud of Stars; nobody sells one yet).

## Where things are
- **Scanning the auction house (12/28, Zach: "I think we should have the ability to scan, and then yes, live scan and maybe micro updates"): built on the branch `scan`, not on `main`; merged into `certified`,
  which is what's in Zach's game folder.** `MarginScan.lua`, `MarginScanShare.lua`, `test_scan.lua`, `test_scan_share.lua`. Newest price wins, the hourly file included; never uploaded.
  It starts by itself when the house opens and prices are over 2 minutes old (`gold.autoScan`), waits while you click, and goes to guild and party (`gold.shareScans`, 7,447 prices in 130 messages, about 2.5
  minutes, tried with two pretend players only). An item's own search gives its exact price; small updates recheck bags and auctions (`gold.liveAH`).
  **Rebuilt the same evening:** the first one read every listing (`ReplicateItems`, 300,000), and the game itself stuttered for four minutes (81 ms a frame while only waiting; Zach: "There was a LOT of
  stuttering"). Now it's the game's browse search by category, a page at a time, about 7,000 lines in 16 or so requests; at most 5 ms of Margin's own work in a frame (measured outside the game). A line has only the
  cheapest price, so the market price is worked out with `low` in the price file (on `main`, a letter an item: how far under its price the cheapest one was) and `SC.guess` (`SC.PULL` 0.5: not yet checked against
  two hourly files in a row, `low1.lua` and `low2.lua` in the temp folder). Each scan leaves a line in the saved file, `scanLog`: frame times before and during, slowest frame, pages.
  First try, 8:27 PM: stuck at 0%, because it waited for the game's Buy list to go away, and the auction house always opens with it. Now it runs beside that list and keeps out of it (`hush`); a `/reload` in the
  middle of a scan is logged with where it was.
  Second try, 8:35 PM: the game kept its speed (22 ms a frame, 21 before), but it sat at 81% in armor (50 small pages, 41 s), "Checking price..." flashed on Sell with every page, and hovering a long list of green
  gear stuttered, also after the scan. Fixed 8:40 PM: green and white gear left out, progress from the last scan's page counts, buttons steady (`MH.looksFree`), it waits while the mouse moves over Margin's windows,
  tooltips no longer laid out twice. Margin's own tooltip work is 0.05 ms an item, so the hover stutter may be another addon: `/margin lag` measures every addon for 20 seconds (`lagLog` in the saved file).
  First lag test, 8:47 PM: 97 of 319 frames slow, the worst 886 ms, all addons together 3% of it (Margin 2%), the rest the game itself. But video renders of this session ran at the same time at normal priority,
  so it has to be done again without them (and the evening's earlier stutters may have been partly theirs). From now on they run at the lowest priority (`turn.py`), and a file `nxpause` in the temp folder holds them.
  Clean lag test, 8:54 PM: 35 ms a frame, 77 of 567 slow, the worst 319 ms; all addons 2% of it (Margin 1%), 56 of the 77 had a new tooltip. So the game itself is slow building item tooltips there. Next: the same
  test with only Margin on, to tell another addon's side effects from the game. At 8:55 PM Zach bought and sold for the whole visit: the scan waited 30.5 of 31 s and read one page, so a scan now starts with what it
  read longest ago. **First whole scan in game, 9:08 PM: 3,235 items in 9 pages, 8.5 seconds.**
  With only Margin on (9:06 PM): 32 ms a frame, 96 of 630 slow, Margin 1%, so no other addon is behind the hover stutter. `/margin lag` now also turns Margin's tooltip lines off every other 2 seconds and compares: not
  run yet. **This session's own work slowed the game:** 24 to 27 ms a frame at the auction house with it on hold, 41 to 47 with renders or tests running, even at the lowest priority. Renders now stay on 2 of the 6 cores
  while WoW is open (`gentle.py` in the video tools); run test suites through it too while Zach plays.
  Also on `scan` (12/28): Stratholme and Scarlet Monastery show their pictures; the game files call them "Strathome" (Blizzard's spelling) and "Monastery".
  **Waiting on Zach:** `/reload`, open the auction house, let it scan, then `/margin lag` while hovering the green gear, `/reload`. Then: two players in one guild for sharing, a mockup of a small "Prices 2h ago, Reload" link, merge `scan` into `main`.
- **Flickering prices during a scan: fixed 12/29** (Zach: "we're still seeing some price flashing during scans") on `hub-ideas` (f302fdc), in `certified` and Zach's game (needs a `/reload`); for after 2.0.9, with the scan. The auction
  house stays busy about half a second after each page is in, and Sell and Buy showed that every time. Replayed with its real timing (`tests/addon/test_scanflash.lua`): Post changed its words 27 times during one scan, now none.
  `MH.looksFree` greys a button only after your own click (`MH.clicked`); everything Margin asks by itself says so first with `MH.quiet()`: any new lookup must too.
  **Second pass the same day (e193c71, in Zach's game after a `/reload`):** with Sell open, its whole window was drawn ten times a second and two or three times more for every page. Now on a change or once a second (`SQ.check`; `MH.rev` goes up when a
  lowest price changed): measured with Zach's own prices and 3,230 items, Margin's work during a scan is less than a quarter of what it was, the worst frame 5.7 instead of 8.0 (counted steps, about ms). A list with unpriced items goes before the
  next page (`needsPrice` on Buy and Sell): a five-item shopping list has its prices after 4.4 s, it was 15.5. `scanLog` now says how many frames were over 50 ms and how the ten seconds after the scan compare. **Not tried in game yet.**
  Noticed, left alone: for gear that comes in several versions under one item number, `MarginHouse`'s browse reader keeps the last (dearest) version's price as the lowest.
- **The new pages gone over once more** (12/29, Zach: "double check the new raid window additions, the backgrounds, etc."): f1ae919 on `hub-ideas`, 616c5a2 on `certified`, in Zach's game (needs a `/reload`); for after 2.0.9. The Route card on Plan
  used only the zone map's blank paper, two tiles from its middle; now it shows the part the route runs through, with what you've explored (`zoneArt` with a route and a zoom, also on Next up). Dungeon pictures keep their own shape
  (`IT.artCrop`: the card on Plan squeezed them by a fifth) and never reach the logo or the frame. Forever's own dungeons (Blackmaw Hold, The Shaper's Terrace and five more) have theirs, by file number from the game's tables. Raid with nothing
  ticked said "Ready, you have everything". Checked and fine: the bag for all 28 specs and for lists of up to 48 items, both themes; all 19 old loading screens, all 80 routes. **Not seen in game yet.** On Plan it's "SM: Cathedral" now (Zach): the full name didn't fit the card or Dungeon runs; everywhere else it stays in full.
- **Set your own price on Sell: built 12/29** ("In the line") on `hub-ideas` (bf13af9), merged into `certified` and in Zach's game (needs a `/reload`); for after 2.0.9. `MarginAuction.ownPrice`/`setOwnPrice` (gold.ownPrice[market][item]),
  the boxes in MarginSellQueue.lua (`ownLine`, `drawOwn`), tests in `test_ownprice.lua`. **Not tried in game:** typing in the boxes, Tab, Esc, and a post at an own price. Things Margin has no price for aren't on the Sell list, so they can't be priced there yet. The Sell window is 270 wide, not 330 as in the mockup.
  **Set price missed clicks** (Zach, 12/30/2026, in game): the line under Post is a button too and lay in the same layer, so either one could take the click; and a click while a post was on its way did nothing. Now it lies over the line, is a few pixels
  easier to hit, a click during a post opens the boxes for the next item, and an error message leaves the line after 8 seconds (it kept Set price away until the next item). Zach has it in game (12/30/2026, 12:15 PM): "Set price works now." A post at an own price isn't confirmed yet (none was kept in that save). An overlap check over 25+
  pages and windows found no other place like it.
- **Addon 2.0.9 is out** (12/30/2026, late evening, Zach: "Release it"; CurseForge file 10760254 and Wago, `addon-live` = 585290c): craft requests with every item and "Some of each", one-line tooltips, Sell matches the lowest price, and the
  last three fixes (Dungeon tracker without Gather, Sold lately, gear in several versions). Still never tried: a craft request between two real players, and one of them on 2.0.8.
- **Everything built after it is 2.1** (Zach's idea, 12/30/2026: "do a small bugfix release and then drop everything into 2.1"): the scan, Set price, raid bag, time picks, Today's AH Ledger, rares, solo farms, the thirteen ideas, the three new pages, skinning (the
  website's too), how many to craft, recipe costs. It's all on `next-three`; Zach's game has it without the three new pages and skinning. Needs: his in-game tests, release notes and what's new (not written), a game restart for players (new files), app 0.2.5 with it.
- **Addon 2.0.8** is out (12/26, 4:30 PM, Europe; CurseForge file 10638168 and Wago, `addon-live` = c936cc6). 2.0.7 at noon, 2.0.6 the same morning. 12/25: 2.0.4 (everything that was waiting on `main`) and 2.0.5.
- Store page text can't be changed by either store's API: it's pasted by hand or in Chrome, signed in (texts: `7 Store pages`).
  hello@margintools.app forwards to the project's own Gmail, which can also send as it. Creator list and messages: `Creator outreach.md` beside the scripts doc. Six sent 12/22; two more are written and wait for 12/23 (addresses from their YouTube pages, Zach does the CAPTCHA).
- Passed in game (Zach, 12/22): gold on the way, the Disenchant window with its arrows.
- Node spots: Everloot is in (12/22, tools/everloot_nodes.py: 1,840 spots, 89% within 12 yards of a known one; Mount Hyjal has ore now), in the addon
  since 2.0.1. Blasted Lands ore and Shen'dralas still have too few.
- Worktree C:\Users\zachd\Margin-2.0 (branch addon-2.0) is merged; `tools/hub_preview` draws every 2.0 page from the real code: run it after
  layout changes. HILLS in `tools/ridge_maps.py` marks ranges with nodes on top, by eye (Hinterlands so far).
- **Windows app 0.2.3** is out (12/26, European prices). 0.2.2 the same day. 0.2.1 (12/26) is on Zach's PC (it wrote Accounts.lua there, 12/26 10:13 AM). 12/25: 0.1.9 (new prices looked for every 10 minutes)
  and 0.2.0. Versions before 0.2.1 ask about an update only right after they start, and not while the game is open: someone stuck on one has to quit it and
  open it with WoW closed, or download it from margintools.app/client.
- **margintools.app/testers** (12/26/2026, Zach: "Put it live"): test versions for people with the link. `site/t/*.bin` is encrypted and made outside this repository;
  the key is the part of the link after `#`. Nothing here may say the key or what's in it. The page isn't counted (count.js), because its address holds the key.
- **NoriHasAVoice 1.7** is out (12/25, CurseForge file 10607031): Battle.net whispers from friends on the list. Waiting on a tester.
- The app is public since 12/21: margintools.app/client (/app forwards there; not in the site's menu), code and releases at
  github.com/ZGHoll/margin-tools-app (`C:\Users\zachd\margin-tools-app`). New version: bump `appVersion`, `go run ./winres/make`,
  push, run its Release workflow, then `site/app.json` (version, a note up to 100 letters, and from 0.1.8 on `sha256`: MarginTools.zip's, from
  the release's checksums.txt, checked against the zip itself) and the version on `site/client.html`. Zach's copy: `app/MarginTools.exe`.
- `main`: the live site, hourly data, release workflows. `restyle-1.9` is finished: nothing left on it.

## Europe (12/23/2026, Zach: "Build it"; website first)
- **Website and hourly prices: built.** `tools/europe.py` (prepare, run, finish) beside `update_data.py` in the hourly run; its log is in the step "Europe's prices".
  Trials: about 65 seconds, done when the US run is, US run not slower, every US file the same. Files in `site/eu/`, memory in `cache/eu/` (with last hour's files).
  Tests: `tests/data/test_europe.py`, `tests/browser/test_europe.py`.
- Checked live 12/26: flips, sales a day and best crafts have filled in, and a first visit on European time starts on Horde · EU PvP by itself (`EU_FROM`, `site/theme.js`; take the date out later).
- **The addon part: released 12/26/2026 in 2.0.8, with app 0.2.3** (Zach: "Go ahead and release the EU update"). `PricesEU.lua` (packed by `release.py` from `site/eu/addon-prices.json`, up to 48 hours
  old, else the empty one: US prices) takes the place of `Prices.lua` when `MarginUI.region()` is "eu"; about 17 ms more at login, 0.5 MB more to download. It says which side it's from
  in everything it sends: sync lines and codes `h=eu:1:113`, a run's `house` "eu:1:113" (or "eu:avg"), a mail sale's ruleset 101 instead of 1. European parties are looked up in Blizzard's
  European data (`profile-forever-eu`, not seen answering yet) and shown as "EU PvP", with links to the European armory. The app: a game whose `WTF\Config.wtf` says `portal "EU"` gets
  `eu/addon-prices.lua` as `PricesEU.lua`. **No European player has confirmed any of it yet**: if one says they see US prices, `GetCurrentRegionName()` and that line in Config.wtf are the first things to ask for.
- The daily price release packs `PricesEU.lua` only into an addon whose .toc lists it, so 2.0.7's stay as they were.
- Moving today is empty in Europe until its prices are 4 days old (Sunday 12/27, evening), and until then every European price reads "fair", not "solid".
- US only so far: item pages, the bot, market report, leaderboards' "armory" links. Korea and Taiwan have houses too (PvP and Normal only): left out.
- Someone who plays in Europe has to confirm once which number is which ruleset (only the US Horde ones were checked in game).

## Weekly audit, 12/27/2026: fixed, but for the smaller ones (6)
Full report: the Project's `margin/AUDIT_27_DEC.md` (numbers, file and line for each). 1 and 5 were fixed 12/27 (Zach: "Fix them"), on `main` for 2.0.9; 2, 3 and 4 the same evening ("Fix the site ones"), live. Left: 6.
Healthy: no script errors, NaN or sideways scrolling, phone or desktop. All addresses checked answer. Hourly 205 of 205 green. One CurseForge and one Wago upload a day. Tests green.
24 players uploaded this week (9 the week before), about 312 real site visits (about 200 the week before), and 19 dungeons have a record.
1. **Fixed.** The sell box pointing at an empty slot threw an error (`sellItem` in MarginAuction.lua asks first now).
2. **Fixed.** A first visit no longer fetches the dungeon and zone pictures (1.7 of its 2.5 MB). They come as the mouse rests on Dungeons or Gathering, or a finger touches it (`artOnTheWay`), so they're
   still there when it opens.
3. **Fixed.** Leveling leaves out recipes that need 300 (they can't raise a skill), and counts resale only with 3 or more listed and at least one sold a day; a price you set yourself always counts.
   50 recipes, the rest on a button. Phones: Net cost fits, what it costs to make is under the name.
4. **Fixed.** The "Sells fast" label itself went with Crafting's redraw on 12/23; what was left was the hover on Sold a day ("usually sell within an hour" on things that hardly sell). It shows only from one sold
   a day now (`speedText`). `sales/<market>.json` has 14 days (`SALES_SHOWN`); `sales.json` keeps them all.
5. **Fixed.** The Stockade ends with Bazil Thredd (from the classic boss list, not from a run). Your own craft messages coming back are known by what was sent in the last minute, whatever part
   of your name the game gives. Automatic answers: 6 a minute at most, only about asks that are over. The vendor bar learns nothing with Auction house off.
   Still not known: what a sender's name looks like in the game. Forever's own code joins names as "First Last" (UnitName gives the last name second); `isMine` in MarginRequests.lua takes either.
   Found with it: players' runs call it "Stormwind Stockade", so it had no picture on the site, in the addon or in the Discord records. It has now.
6. **Smaller:**
   - Phones: tab labels 9.9 px, "?" buttons 20 px. Plan's Materials coins wrap mid-price.
   - CSS: dng-art rules duplicated in style.css and c.css; unused groups.
   - A slow phone can miss sold a day and the speed tags (`firstScreen` and `sideWaits`).
   - New links never say `g=us`.
   - Europe reuses last hour's prices with no age limit.
   - `test_route_loops.py` calls plain `lua`.
7. **Watch:**
   - No new addon error reports since 12/13, with 24 players on 2.0: force one error and upload it to check.
   - Ammo's sold a day looks high (Crafted Solid Shot about 232,700 a day at 114).
   - /item/13468x and /item/999999999 are still 20% of visits. Probably older test copies in the other folders on Zach's PC; unconfirmed.
   - Pushes went out with Tests red 34 times this week (fixed within hours).

## The website's new look (live since 12/28/2026, Zach: "run one final sweep of the new website and then push it live")
- `NEWLOOK.md` says how it's put together and the rules for motion; DECISIONS "Look" has the why. `python3 tools/preview.py 8790`: the site from this folder with the live prices.
- The hourly run writes `history/month-<house>.json` for the Prices page since 12/28 (live for all 24 houses before the page went out). Item pages take the new look from the first hourly run after 10:54 AM that day.
- The old pages' drawing code is still in app.js and index.html: nothing shows it unless `look.js` fails to load, and then the old pages still work. It can come out once the new look has proven itself.
- Left as they are: the older pages (Flips, Leveling, Leaderboards, Materials, Craft vs buy, Disenchant, Crates) are plain tables in the new colors; the first time a browser ever opens Prices or packs an item
  there's a stop of about a tenth of a second.
- **Five videos were rebuilt 12/28 on Zach's new lines and the new site:** Craft vs buy, 454 gold, Dungeons by level, Leveling, Leaderboards (`next/shot_new.py`, `next/shot_cvb.py`, `next/joinp.py`).
  Files in 1 Ready to post, titles and captions in the scripts doc. **The posts were replaced 12/28 on TikTok, YouTube and Instagram, stories included** (12/30, 12/31, 1/1, 1/2, 1/5, all 10:00 AM); one of each checked on every site.
  YouTube's old ones are private, Instagram's old reels are cancelled drafts, TikTok's are deleted. None depends on the day's price anymore, so the daily check `leveling-video-price-check` is off (Zach, 12/28). Before 1/5: does Suln still hold the four times shown in Leaderboards?
- Site idea from the captures, not done: Leveling at skill 200 suggests recipes that would be gray (Copper Claymore, skill 25); 9-60 Battery Pack and Ornate Mithril show "Skill ?".
- **The site's ideas in the addon: built 12/28** on branch `hub-ideas` (worktree `C:\Users\zachd\Margin-ideas`, from `scan`; merged into `certified`, so it's in Zach's game after `/reload`): the raid bag beside the list, "how long have you got" on Dungeons, "Next up" on Gathering (DECISIONS.md, Product). **For after 2.0.9**: don't merge into `scan` or `main` before that's out. Until it's on `main` the price file has only the 15 best dungeons (`tools/best_of_day.js` on the branch sends all), so a low-level character sees few of them. Seen in game by Zach 12/28 ("They look good"); "Next up" itself needs a character with Herbalism or Mining.
- **Today's AH Ledger, a tab in Gold (Zach, 12/28): built** on `hub-ideas`, in Zach's game (`/reload`), for after 2.0.9. "One bar, but stylize it a bit": the bar is Margin's arrows, the side that's ahead pushes into the other. Not tried on real purchases yet: buy, post, cancel and take a sale from the mail,
  then compare with the gold that moved. How: `MarginLedger.lua` notes what a purchase, post, cancel or mail is about to move (hooks on C_AuctionHouse and the mailbox) and gives it to the next change of gold of that size; anything unknown is its own line, so it always adds up. `tests/addon/test_ahtoday.lua`.
  Lines are kept for today only; after 30 days a day keeps its two totals (`gold.ahDays`), from now on, so a lifetime can be shown later.
- **Your ledger on the website: built 12/29** (Zach: "Take that back, the climb is better"; DECISIONS.md, Product). A tab in Prices, only for someone whose app sends it, so nobody sees anything until app 0.2.5 is out and switched on. Four parts:
  the addon writes one line when it saves (`siteLine`, MarginLedger.lua, on `hub-ideas` and `certified`, in Zach's game after `/reload`; for after 2.0.9), the app sends it with "Add my auction house gold to it" on (0.2.5: on `main` of its repository, on Zach's PC since 12/29, 0.2.4 kept as `app/MarginTools-old.exe`; "They look right", Zach, 12/29; **release it only once the addon with `siteLine` is out**, or the switch says "Shows after your next sale" to everyone for good, and with Zach's OK),
  the Worker checks and keeps it (`goldLine`, `/me`), the site draws it (`page("ledger")` in places.js, `/ledger`, `tests/browser/test_ledger.py`). No extra KV writes: it goes along once an hour or as the game closes. An app without a sale yet says "On. Shows after your next sale".
  Known: with two WoW accounts it's the one last played; days from before the addon's update are only there as totals (items are counted from the update on). Idea: people whose browser reads the saved file itself could see it with nothing sent.
- **Link cards for every address: live 12/29** (Zach: "all url pages on the site (Ledger, DE, etc) need embed cards", then "Put them live"). 18 cards in the new look, drawn by `tools/share_cards.py` into `site/og`; item pages show the item's icon. After a change: draw, then bump `CARD_V` in `tools/section_pages.py` and `?v=` in the other pages, or Discord keeps the old picture. `site/og-image.png` and `client-card.png` stay for links posted before.
- **Prices' line beside its marker, fixed 12/29** (Zach's screenshot): it had kept a small window's width in a big one. Pages and that chart now follow their own room (ResizeObserver in look.js and places.js), not only the window's resize; `tests/browser/test_big.py` has it.
- The first demo and the tour video: `8 Mockups and tests/Website without the AI look` (PC and Drive). No Discord posts for this one (Zach).

## Waiting on Zach
- **Remake the ZF farm video** once the farm tracker works in game (Zach, 12/29/2026), showing the real farm view. The current one is scheduled for 1/14; the tracker has to be released before the new one posts, else the video moves.
- **A rare in a dungeon** (Stonespine didn't say "here" on 12/29/2026; fixed the same evening): does it now, and is it checked off when it dies?
- **A dungeon farmed alone, twice** (in the game folder; **restart the game first**): go in alone, kill a few bosses, walk out, click Reset the dungeon, go back in. Does the small window stay up outside, does Reset work, does run 2 say
  "usually ..." and count the walk back in? Then `/reload` and tell Claude.
- **The thirteen ideas, one trip** (in the game folder since 12/29/2026, 4:20 PM; **restart the game first**, a /reload leaves the new files out): at the auction house cancel one auction, take it back at the mailbox with "Take them", post it from
  the top of Sell; Your bags, then a vendor's Sell line (check nothing on it is something you want); Level up; Watching: type a name, set a price, shift+click an item from the bags; point at a recipe; the market map; a goal; after a dungeon
  the cleared card and Your runs. Then `/reload`, and read `errors` in the save.
- **Rare bosses in the dungeon tracker**: built on `hub-ideas` (12/29/2026) and in Zach's game, not seen in game yet: the dragon icon, "here" from a nameplate, and the check after a kill or loot. The list is `RARES` in `MarginRun.lua`, from an open creature database (`tests/addon/test_rares.lua`). Not answered yet: whether
  Loregrain, Stilgiss and Lord Roccor in Blackrock Depths are always there in Forever too. Forever's own dungeons: rares unknown.
- **Cooldowns on other WoW accounts: waits for a tester with two accounts.** It's for players with a second sub; Zach has one account (12/26: "My account isn't a second one. It's
  other users."), so it can't be tried on Zach's PC. The screenshot of 12/25 with two clients was a tester's, on 2.0.5, and showed nothing from the other account.
  - Next: that tester on 2.0.7 and app 0.2.2 (the steps were given to Zach 12/26). If it's still empty: the line `/margin cd check` gives. "Only one WoW account" there would mean
    the two clients run from two WoW folders or PCs: the app reads one folder on one PC, anything else isn't built.
  - Zach's game folder has `main` of 12/27 (2.0.9 to be; the app's Accounts.lua kept).
  - What was fixed on the way: Accounts.lua ships with the addon (2.0.5: the game loads only files there when it started; read as the cause at the time, not proven),
    the same first name on both accounts hid one (2.0.6), the update prompt (app 0.2.1). `/margin cd check` says which step is missing.
    The whole chain passes here with a real save file and two made-up accounts.
  - Gone over line by line 12/26 (Zach: "Double check it"), released as 2.0.7 and app 0.2.2 the same day. Addon: a given name is kept by the
    account's id, not its number (a third account's folder could move it to the wrong one); 24 whole letters (an accented one could be cut in half); clicking another
    account's Rename keeps what was typed; `/margin cd check` no longer says "only one account" before this one's first save. App: nothing written before Start;
    Accounts.lua written before the upload, not after it; "Couldn't write Accounts.lua" goes away once it's right. Three made-up accounts pass through both.
- **Went out with 2.0.4 without being seen in game** (Zach: "Just release as is"): the Auctions tab with everything you have listed, and controller support.
  Tried before it: Dip, the gold line and the click sound ("Feels good"), the Sell and Cancel fix (13 of 14 posts on one click).
- **Canceling with the new Auctions tab, timed 12/23, 8:03 PM:** 4 of 4 on the first click, canceled in about 0.45 s, free again after about 1 s. Not tried yet: clicking a row
  nobody undercut (they had none up). Home counted the 4 as still listed when the house was closed right after: fixed, in the game.
- **Canceling, timed 12/23** (before the new list): 4 cancels took 1, 2, 3 and 2 clicks. After each one the game's own Auctions tab reads its list again and
  keeps the house busy for 1 to 3 seconds; that part can't be sped up. Cancel is grey for it now. To check: `/margin ah timer`, a few cancels, `/reload`.
- **The site opens faster, on one finished screen** (12/23/2026): on a computer 0.64 s to the finished first screen (was 0.93), on a slow phone 2.1 s (was
  2.5), both measured side by side on Zach's PC. Anything a visitor reports as "blank under the tabs" is this: look at `lift` and `firstScreen` in app.js.
- **The faster hourly update** (12/23/2026): live, a normal run took 57 s. One at 5:19 PM took 4 minutes: a connection to Blizzard hung for the
  full 180 s. Now the first try waits 30 s, then 60, 120, 180 (`API_WAITS`), and the log lines carry their real times. Not proven yet on the runs that used to be slow (a profession's recipes or vendor
  prices are due): the next ones are 12/24 from about 9:20 AM Pacific. Look for "of N in M s" in the log of "Download recipes and prices".
- **Controller support** (out since 2.0.4, 12/25/2026): nobody has tried it on a real controller. Test zip and the tester's list: Drive
  "8 Mockups and tests/Controller test". The big unknown is whether A on Buy, Post and Cancel counts as a real click for the game.
- **2.0.3** (12/23/2026): seen in game: buying at 1.7 to 1.9 s, one click each. Selling (3:49 PM): 7 of 7 posted, 1.2 to 2.4 s
  apart, one needed a second click (fixed in 2.0.4). Not yet:
  the item card on Buy and Sell rows, Plan's bottom row, the arrows, Report a bug.
- **2.0, to look at in game** (all built and tested, not all seen): Back, search in the header, a market per character, Your crafts,
  Leaderboards with three records, Settings, the login message, flat windows, slotted buttons, the Raid page with its length slider. Then the "release it".
- Not tried in game yet: the dungeon timer's Start Upper / Start Undead / Start over, and a full farm route.
- **SignPath** (free signing, DECISIONS.md): two-factor on GitHub is on (12/21). Apply at signpath.org/apply once people use the app: they want
  proof of a reputation. Zach's part: name, email, terms, CAPTCHA. After approval: CODE_SIGNING.md, the page's wording, release.yml.
- Gallery cards: done 12/23/2026. The 13 in the 2.0.3 look (`7 Store pages/Gallery cards`, Video tools\n\gallery\cards20.py) are on CurseForge
  (first five featured) and Wago (shows the newest first), older ones deleted on both. Next look change: redraw, upload, delete the old.
- TikTok stories (phone only): the mage one and the weekly gold one.
- In game only: does a copper price under 10g post; is a sold commodity's buyoutAmount each or in all; party tracking in a real group
  (`/margin party`, a full clear, an upload); a character on RP PvP and on the Alliance side to confirm those two market sets.
- Competition: the prize (leaning 125g in all, 25g each) and the start date; then `site/competition.json` ("on": true, dungeon, prize,
  starts and ends in UTC, rules). Always worded "Horde PvP parties for now". The winner's ruleset can be read from Blizzard's lookup
  (tools/diag_character.py).
- Optional: a Rate Limiting binding named UPLOAD_LIMIT in Cloudflare.
- A friend's PC said "Cannot run this application" (parked: a screenshot, or their System type; ARM needs the arm64 build).

## Next

- **App 0.2.4** (12/28/2026, Zach: "Release it"): out, "Keep margintools.app up to date" (`connect.go` there, `/me/<id>` in the Worker, `site/sync.js`). Zach's own is connected and works. Watch: how many KV writes it adds.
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
- **Item pages had no icon until 12/29:** they are made before the hour's icons.json, and the kept lookups in the cache have another form (`icon_addresses()` in update_data.py reads both). A pasted item link shows that icon too.
- **margintools.app/tiktok, /youtube and /instagram** (12/29, Zach: "Add them"): the front page under a name of its own, one for each profile's bio, so the daily traffic report ("Your links") says who brings people. The address turns into /plan about a second after the visit is counted. Another one: add its name to `FROM` in app.js, tools/section_pages.py and tools/traffic.py. **In the profiles: YouTube has its link since 12/29 (it was https://margintools.app). TikTok has margintools.app/tiktok as plain text in its bio since 12/29 (80 characters at most now; a clickable link seems to need 1,000 followers). Instagram (margintools.app) only allows it in the phone app: Zach.** suln.live still shows by itself under "Came from".
- Traffic: site/count.js counts visits except in automated browsers and ones left out at margintools.app/not-me (12/21). **Counts from before 12/22 are too high**: our own checks were in them (12/18 to 12/21, over half of all visits came from the two made-up addresses /item/999999999 and /item/13468x alone). Zach opens that page
  once in each browser they use, phone included.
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

### Margin Tools: Real Quick, the Undermine Reals addon (01/01/2027, Zach: "Separate, build it and we can release it with 2.1")

- Built on `hub-ideas` (and with it in 2.1): `addon/MarginReals`, tests in `test_reals.lua`. Everything for it (finished windows with their buttons explained, mockups, store page text, coin art, a test zip) is in `Margin Tools/Real Quick`, on the PC and in Drive: keep that folder up to date (Zach, 01/01/2027).
- In Zach's game folder since 01/01/2027 (needs a full restart of the game). **To try:** `/margin reals`; pick an item and a "when"; kill a boss in one of the twelve dungeons and loot it (its coin turns grey in the tracker and on Dungeons, the count goes up); the small window (the dash) after a /reload; open Pix Xizzix in Booty Bay once (reads his prices).
- A fresh reviewer went through the code and windows: kills are kept with the character (dying or a /reload before looting loses nothing), a full purse teaches it nothing, a wrong reset time from the game clears nothing, an item given back isn't earned.
- **Needs Zach:** that try, then its CurseForge page (text ready in `addon/CURSEFORGE_DESCRIPTION_REALS.md`); its Project ID goes in `addon/curseforge-reals.json`. Released by "Release Margin Tools Real Quick", only after Margin Tools 2.1 is out.
- **Minimal mode is built** (01/01/2027, Zach picked the list; `MarginReals/Minimal.lua`, tests in `test_reals.lua`): `/margin reals` asks once, Minimal or In depth; the word beside the x switches. To try in game: the question, the list, a dungeon by itself (Stratholme and Dire Maul
  show all their parts until it's known which one you're in), Show all, the fold, still up after /reload.
- **Waiting on Zach's pick:** the page icon (1 Fast, 2 Stopwatch, 3 Bullseye, 4 Fast forward; in #mockups and `Real Quick/3 Store page/Icon ideas`).
- Never seen in the real game yet: whether Reals come before or after the "boss killed" message (both are handled), whether Ezra Grimm and Postmaster Malown send one at all (their Real would count for the dungeon), and his shop's prices being read.
- Reals per boss: open data of real kills (EG Link, CC BY, credited) agrees with the published guide everywhere: 91 in all, 12 dungeons. Dire Maul has only estimates for times; Shaper's Terrace and Blackmaw Hold have none.
- At least four such addons exist, all All Rights Reserved (never copy); the biggest has 81,000 downloads.

- Pictures and their source: `Real Quick/2 First mockups` on the PC and in Drive; in #mockups too, and since 01/01/2027 all the finished windows. Six first pages: 1 by your time, 2 every dungeon, 3 picture cards, 4 small window (folds to a line), 5 the road to your item, 6 every boss by name. (Built since, and named Real Quick: see above.)
- Reals are currency 3469 (at most 165), read with `C_CurrencyInfo.GetCurrencyInfo`; `CURRENCY_DISPLAY_UPDATE` says when you get one. A boss gives its Reals once a day per character. The game has no list of what you've already taken: the addon
  knows only what it saw (boss killed by name, Reals gained right after), so earlier kills need a click to check off.
- Reals per boss: open data of real kills (EG Link, CC BY, credit needed) agrees with the published guide for Scholomance 13, Strat Live 8, Undead 7, Lower Spire 10, Upper Spire 6, Sunken Temple 6, Blackrock Depths 11, Dire Maul East 5, West 5, North 3, Shaper's Terrace 10, Blackmaw Hold 7.
- Times are the site's real clear times; Dire Maul, Shaper's Terrace and Blackmaw Hold have none yet. What a crate is worth needs many opened crates: the open data has 5.
- At least four such addons exist, the biggest with 81,000 downloads, all All Rights Reserved (never copy). None says which dungeon gives the most Reals for your time, days left until an item, or what a Real is worth in gold: that's ours.

- Other languages (text into a table, English first); load-on-demand parts.
- WoWInterface, once it's clear it lists WoW: Forever.
- Site: data.json prices split by market; phone tap targets and the cut-off gold per hour column of Dungeons and Farm routes (mockups
  first); one-folder pick; QR from addon to phone.
- Not checked: Opera's auto sync in a real Opera. (A Features part switched back on: it asks for a reload, checked 12/29/2026.)

### Addon review, 12/29/2026 (Zach: "See what can be refined, adjusted, improved, or added"): all built, in the game folder
**1 to 3 are built** (Zach, 12/29/2026: "Two lists and Yours on top. Those look best."), on `hub-ideas` and in the game folder, not on main: they go out after 2.0.9 with the scan. The price file on
main already has each gear version's price (`versions`, `addon_versions` in update_data.py; older addons skip it). The addon's part is `MarginVersions` at the top of MarginHouse.lua, on purpose not a file of
its own (a new file needs a full game restart), flips `SC.deals` / `SC.still`, crafts `yourCrafts` in MarginHubPages.lua. **Not tried in game:** a green "of the Bear" piece in the bags on Sell with its own
name, price and lowest listing (`GetItemKeyFromItem` and the links of listings), its tooltip price, Flips after a scan, Best crafts.
Live in the US and European price files since 23:21 UTC (10,732 versions at Horde PvP, all read back). A fresh reviewer found eight bugs in the addon part, all fixed with tests (the worst: the 45-second small
update took a version's number for an item and marked it "none listed", so it would have posted at the usual price). **Does this gear sell? Yes, when it's the cheapest of its kind** (two houses, three hourly snapshots,
12/29/2026, 2:15 to 4:15 PM; 20,053 versions with a price): at its usual price about 4 in 10 are bought before they run out (a few of those may be cancels), a little under it nearly 6 in 10, well over it 2 in 10. With a cheaper one of the
same kind up, about 1 in 10. So Disenchant keeps its rule: a piece stays out of the queue only when selling brings well over what it disenchants into (`MV.SURE` 0.6). The measuring branch is gone.
**Thirteen more ideas are built** (Zach: "Build them in the order you think is best, down the line."), on `hub-ideas` (merged into `certified`, the build in the game folder since 12/29/2026, 4:20 PM), not on main: they go
out after 2.0.9 with the scan. What each does and must keep doing: DECISIONS.md, "Thirteen ideas". Pictures: 8 Mockups and tests/Addon ideas 12-29. New files (**a full game restart, a /reload leaves them out**): MarginHubBags, MarginHubNext,
MarginLevel(s), MarginHubLevel, MarginWatch, MarginHubCrates, MarginHubGoal. `MarginLevels.lua` (recipes with where each turns yellow and gray, and the crates) is made by `tools/level_recipes.py`: run it after a patch that changes recipes.
Two fresh reviewers went over it: one found ten bugs (the worst: the vendor click sold a whole stack your list needed part of), the other what didn't read well; all fixed, each bug with a test. **Not tried in game:** all of it. The things
the tests can't tell: "Take them" at a real mailbox, the vendor bar's Sell line, shift+click into Watching, the pictures behind Your runs and the cleared card, whether the new lists stay smooth.
**Solo farm runs are built** (Zach, 12/29/2026: "Build them"), on `hub-ideas` and in the game folder, not on main: they go out after 2.0.9 with the scan. What they must keep doing: DECISIONS.md, "Farming a dungeon alone". New files
(**a full game restart**): MarginFarm.lua (the tracker's farm view, drawn inside MarginRun's window; its state is `gold.farm`, never uploaded), MarginHubFarms.lua (Solo farms, one farm's page, sessions as one line in Your runs). The price
file's part is on main since 8bc69a0: `solo_farms`, `solo_numbers`, `solo_kills`, `addon_solo` in update_data.py write `solo` and `soloKills`; older addons skip them. The mockup's gold per kill was left out: nothing records which boss a
drop came from. **Not tried in game:** the Reset button (`ResetInstances()` isn't protected in the game's code), the five copies an hour (fan guides, the 11/20/2026 hotfix), the tracker staying up outside, the rows under "Meanwhile".
Test zip and the tester's steps: "8 Mockups and tests/Solo farm runs" (PC and Drive), MarginTools-2.0.9-test6.zip, made 12/30/2026 from `certified` (7025516), so it has everything in the game folder, with that hour's prices.
**Dungeon gold was two to five times too high at 55 and up** (Zach, 12/30/2026): why and what it does now: DECISIONS.md, "A dungeon's gold and time come from the same clears"; `group_numbers` and `dungeon_values` in update_data.py, tests in
`tests/data/test_dungeon_gold.py`; the hourly log has a line "Dungeon gold, each" with the real numbers beside the table's. It feeds the site, the addon's price file, best of the day and the bot. **Videos that say the old numbers:** "You've got one hour"
(1/13), scheduled, needs a new script; the gold videos of 12/21 and 12/29 are out. "Dungeons by level" (1/1) was swapped on all three sites 12/31 with Zach's new Stratholme line (YouTube _Ayk44whYM4; the old fTXbxY7dltk is private, not deleted). A dungeon's "Worth the most" rows open their item pages now (hub-ideas, in the game folder).
**The bot can read #ideas and #bug-reports** (Zach, 12/30/2026: "I think it's reasonable"): `tester_notes.py <folder> [<id>]` reads the testers' channel and both forums (the Monday cloud task runs it, so it needed no change), `idea <folder>` only the newest idea, `thanks <post id>` (tags who sent it, answers once
in the thread). The new notice is up in all three places since 12/30 (`notice`), and says the reading is on Mondays: the first one of both forums is 01/04/2027, from their beginning. One idea came in on
12/30 and is on the list: a recipe's tooltip should say what its materials cost, with a switch of its own. Mocked up the same day, three ways (8 Mockups and tests/Recipe costs 12-30). **Built** (Zach: "Same length") on hub-ideas, certified and next-three, in the game folder, not tried in game:
costs and what you get in one line, every material and who knows it under Shift, "Costs on recipes" in Settings (goes with "Prices on items" until it's set by hand). Hyjal's plans and 1,189 more recipe items now come from the game's own tables (`MarginRecipeItems`, tools/level_recipes.py).
**A tester's farm view didn't show in Zul'Farrak** (12/30/2026, test4 and test5): it was Quiet mode (Zach confirmed). One you open yourself now stays for the session, also there (`f.hand`, `r.hand`, `MF.byHand`). Found on the way: picking
Craft or Trade without Gather turned the Dungeon tracker off, since 12/08 (fixed in 2.0.9, and put back once at login by `MS.keepOn`). Also fixed: a group that's outside (`MF.here`, `gold.run.alone`).
In the game folder and test6 (sent by the bot 12/31 04:31 UTC). `/margin tracker check`, inside, says in one line why the farm view is or isn't there (no names): ask for that line first.
**Not tried in game:** what the game says about where group members are (`UnitPosition`, `C_Map.GetBestMapForUnit`). The cooldown alert also got five pixels more under its last line (Zach, 12/30/2026).
Two fresh reviewers went over it: twelve bugs (the worst: the window could stay open in a battleground and come back at login), all fixed, each with a test. Copies are counted by how you went in (`db.fresh`), because the game hides which
copy you're in. **To look at:** the party clock was meant to keep a copy's first zone-in after a long wait outside (`MarginParty.copy`), which never worked for the same reason: after 10+ minutes outside a new run starts with a new clock.
What's known of the popular farms (fan guides, nothing checked in game): ZF 5 bosses; Maraudon from the Scepter; Dire Maul East jump and lashers, North tribute; Strat Undead's streets; Scholomance's first rooms; BRD, LBRS and Gnomeregan
pockets; SM. Some end at the final boss, some kill none.
**How many to craft is built** (Zach, 12/29/2026), on `hub-ideas` (and so in Zach's game folder: `/reload`) and merged into `next-three`, where the craft's page has another layout. `HB.stepper` in MarginHub.lua is the control, `MarginShop.setCraft` the arithmetic,
`tests/addon/test_howmany.lua` the guard. Fixed with it: adding a craft again after its materials were bought said "you have it" for what the first ones still need. Zach has it in game (12/29/2026: the control shows, no errors in the save); GitHub passed both branches. What you make now takes its own materials off the list (Zach, 12/29/2026: "Fix it"): `l.due` in the list says how much of each
material is for the crafts, the rest (raid page, pasted, yours) stays. In his game folder, needs a `/reload`; not tried in game yet. GitHub's last runs on both branches: look first.

**Three more are built** (Zach, 12/29/2026: "Build all three"), on their own branch `next-three` (worktree `Margin-next`), **not** in the game folder on purpose: Zach is testing the thirteen first. After that: merge `next-three` into
`hub-ideas`, that into `certified`, copy, full game restart (new file MarginTrades.lua). What they must keep doing: DECISIONS.md, "Your auctions' own times". Records: `gold.posts`, `gold.sellLog`, `gold.madeLog`, `gold.mailSeen`, 30 days. A mail has no
auction number, so a sale finds its auction by item, price and time (the mail's age says when it sold). **Not tried in game:** all of it; the tests can't tell whether the mail's days left are exact and whether a craft's cast has the
recipe's number. Found on the way and fixed there: the game has no `GetItemInfoInstant` of its own any more, so **every sale was saved by its name** (Zach's 273 too): "Sold lately" was always empty (fixed in 2.0.9) and Your ledger on
the site never got what sold. The server looks names up, so prices weren't affected.
A fresh reviewer found ten bugs, all fixed, each with a test (`tests/addon/test_trades.lua`; the worst: with two stacks up, canceling one forgot the other). Pictures of the finished pages: 8 Mockups and tests/Addon ideas 12-29/Next three.
**Skinning in Gathering is built** (Zach, 12/29/2026: "Build it", with skins sent in uploads), on `next-three` with the three above; not in the game folder yet, for the same reason. Rules: DECISIONS.md, "Skinning is a third pick". New addon
files: `Skins.lua` (made by `routes/build_skins.py`, at each release too, with the live site's `found-skins.json`) and `MarginSkins.lua`; beasts are numbered from 1001 among the route nodes, so nothing for herbs or ore ever sees them. Data:
`routes/skins.json`, made by `tools/skin_data.py` from CMaNGOS classic-db (GPL-3.0) and EG Link's records of the live game (CC BY 4.0: 9,696 skinnings of 527 beasts); the two agree within a few percent. 112 grounds in 38 zones.
Uploads: `gold.skins` ("map,x,y,creature,level,time,item*n+..."), all 2,000 in an upload code as `sk=` (only a player's newest upload counts, so none may be missing), `build_found_skins` in the hourly update. The Windows app sends them too: on its main branch, goes out with 0.2.5 or later.
A fresh reviewer found eleven bugs, all fixed, each with a test (`tests/addon/test_skinning.lua`, `tests/data/test_found_skins.py`; the worst: the next corpse looted right after a skin was saved as one).
**The website's Skins pick** is built (12/29/2026, Zach: "Build it"), in `next-three`: it goes live when that is merged to `main` for the addon release, not before. `site/skins.json` (140 KB, loaded only when someone picks Skins, has Skinning
in Plan, or searches) is made by `routes/build_skins.py site`, each hour and at every publish, with players' finds. What sells less in a day than an hour gives: the site by its sales file, the addon by `skinSold` in the price file
(`addon_skin_sold`); checked place by place at all 12 US houses, the two agree (at most about 1g an hour apart, at one small Blackwater house). A place's code says where it is (`1428-s6034`), not its rank: the site makes its list each hour, the
addon with each release, and `MarginRoute.byId` takes the nearest one when it moved a little. A fresh reviewer's eight findings are fixed. Tests: `tests/site/test_skins.js`, `tests/browser/test_skins.py`, `tests/data/test_skins.py`.
**Not tried in game:** all of it. To watch for: is a skin saved when auto loot is on, does the closer map draw sharp, is the pace anywhere near 90 an hour. **Missing:** Mount Hyjal (2 recorded skins). Skill for a beast: up to level 10: 1, to
20: ten a level, then level x 5. Scripts of the mockup: 8 Mockups and tests/Addon ideas 12-29/Skinning.
**Dungeons' time picks got their own line** (Zach's screenshot, 12/29/2026: "Buttons aren't flowing properly"): Solo farms had taken their room beside the tabs. In the game folder (`/reload`). A test keeps picks and tabs from running into each other.
**Zach's save of 12/29/2026, 7:50 PM** (the thirteen loaded since 6:04 PM): no errors, two scans without stutter (frames of 19 ms, one over 50). No solo farm run and nothing on Watching yet.
What other addons and sites do well, with links: scratch notes, the ranking above has what matters. Avoid what people complain about there: background searches that block a click, confident wrong prices,
tooltip stutter, panels with no off switch, features behind a paywall.
Every page of the newest build drawn and read, against usage (24 players, week of 12/21) and Horde PvP's numbers. Each visual one needs a mockup first.
1. **Gear with random names ("of the Bear") has no Margin price**: nothing on its tooltip, not on Sell, and the disenchant queue can't say it's worth more sold. 2,816 of 4,088 green
   weapons and armor have no usual price (part of them are just never listed). The hourly data already keeps one per version (`market_key`, "12031~b12740"); the game gives a bag item's version
   (`GetItemKeyFromItem`).
2. **Flips from your own scan**: the page has 10 from the price file, up to a day old; the 12:31 scan had 73 well-known items 25%+ under usual for 1g+ profit each, 17 of them among the 500 busiest.
3. **Best crafts: yours first.** Recipes are saved per character (`gold.recipes`); of the page's 25, Zach's tailor can make 1.
4. Two things are called Scan (the footer's reads items and professions, the auction house's reads prices). 5. Market sorts by units, so 8 of its first 13 are ammo: by gold changing hands instead.
6. The craft page adds one at a time and doesn't say what you have. 7. "Tell me under this price", checked by each scan. 8. A floor price on Sell. 9. Settings in odd places (Share with Margin under
   Gathering; Dungeon tracker and leaderboards under Gold). 10. Count which 2.0 pages get opened (all of them count as "home" now).
Fixed on the way (hub-ideas a33e5e0): with several versions of an item listed, its lowest price came from the dearest.

## Files: the same folders on Zach's PC and the Drive (12/24/2026)
- PC: `C:\Users\zachd\OneDrive\Documents\Margin Tools`. Drive: `G:\My Drive\Margin Tools`. In both: 1 Ready to post, 2 Posted, 3 Recordings, 4 Photo posts, 5 Logos and
  banners, 6 Music and art, 7 Store pages, 8 Mockups and tests, 9 Old, with the scripts doc and `Creator outreach.md` beside them.
- A video, its cover and its story share one name: `2026-12-25 Not in the patch notes.mp4`, `... - cover.png`, `... - story.mp4`. Its recording has it too, in 3 Recordings.
  A new video goes in 1 Ready to post on both sides; once it's posted, move all three to 2 Posted on both. A new version replaces the old one, which goes to 9 Old.
- OBS saves into 3 Recordings on the PC. Only the takes that were used go on the Drive, renamed after their video (on the PC too).
- Not in the Drive's Margin Tools: `Video tools` (the video builders), unused recordings, extra old copies in 9 Old. They're still backed up: Drive's app copies
  Documents, Desktop and Downloads by itself (drive.google.com > Computers > My Computer). Checked 12/27/2026: all 1,179 files of Video tools and
  all 250 videos and recordings are there. `Video tools\both_sides.py` lists what one side lacks; with `go` it copies it.
- `4 Photo posts/Market reports` on the Drive: the nightly cloud task finds it by its folder id, so move it whole, never make a new one.
- Every move of 12/24 is listed in `9 Old\What moved on 2026-12-24.txt` on the PC.

## Videos
- Out: everything up to Craft all now (Sat 12/26 10 AM); their files are in `2 Posted`, their texts under Posted in the scripts doc. Hardcore was reposted 12/24 1:50 PM on TikTok and
  YouTube (YouTube's first upload is private, not deleted). Zach's own on YouTube, 12/25: a holiday gold guide.
- **"Wuber is done" went out 12/31 at 3:27 PM as breaking news** (YouTube PuFc9Q1XGCg, TikTok, Instagram with its story; Suln x Margin, charcoal, a gold BREAKING tag because red is Hardcore's). Its TikTok story
  is Zach's, from the phone. New in the video tools: `next/patch.py` redraws only some seconds of a finished video, `next/capstart.py`, `SUB` / `COVERSUB` for the header line (`next/BUILDING.md`).
- **Set on TikTok, YouTube and Instagram, stories on Instagram 5 minutes later** (Pacific), all at 10:00 AM: Europe Sun 12/27 (out on YouTube, seen; its files stay in
  `1 Ready to post` until Zach has posted the TikTok story), Margin's Discord Mon 12/28, (Gold before 300 was taken off every site by Zach 12/27: its prices no longer held; it needs an edit and a new date),
  Craft vs buy Wed 12/30, 454 gold Thu 12/31, Dungeons by level Fri 1/1, Leveling Sat 1/2, Leaderboards Tue 1/5 (the boards start over that morning). TikTok stories are Zach's, from the
  phone (`1 Ready to post`, "- story").
  Europe was replaced on all three 12/26: "The addon still has US prices for now" is cut out and its last scene says the addon has Europe too (YouTube XW7L-1hMUXE; the first upload,
  Ns73LdiwWQo, is private, not deleted). Meta's "Move to Drafts" left the old reel in the list as "Failed to publish", so it was deleted.
- **Craft requests, a tester's list (12/27): out in 2.0.9** (Zach: "Build with option 1"). In: every item in the alert and in an opened
  request; "Some of each" with a tick per material; materials under each craft on the Shopping list, only what the buyer doesn't bring to buy; "for 2 crafts" under each row in Buy. The two
  bugs (buyer brings everything = no crafts on the page; To craft cut at 4 rows without saying so) are fixed too. In Zach's test folder: `/reload`.
  Raid items' recipes come with the hourly price file (`raid.recipes`, `raid_recipes` in update_data.py): until a price file with them is in the game, there's no "Some of each".
  To see it alone: `/margin crafts test` puts up a pretend request (alert, page, Add to my crafts, Shopping list, Buy); nothing of it is sent. Still open: between two real players, and
  with one of them on 2.0.8 (should read "pays for yours").
  Test zip and what to try: "8 Mockups and tests/Craft requests test" (PC and Drive), MarginTools-2.0.9-test3.zip, made 12/27 from main with that hour's prices.
- **Auction house times from testers** (12/27, on main, not released): `/margin ah timer`, buy, post or cancel, then `/margin ah timer` again: a window opens with the times, selected to copy
  (`/margin ah timer copy` shows it any time). They paste it in #general-testing. Never ask a tester for their saved file: names, mail and gold are in it.
- **Zach's voice in the raw takes: PINNED 12/27 (Zach: "Pin those settings. We'll revisit it").** Better, not done: still a little hollow next to the 12/19 takes. Found so far: OBS's noise
  gate chopped it (off), the mic stood upright instead of pointing at the mouth, and OBS's AAC added static (it records lossless ALAC now). To try next: the K688's top about 3 inches from
  the mouth; Focusrite gain up about 9 dB (loudest words at -12 on Analogue 2), Air and 48V off; OBS: Noise Suppression on, Gate off, 3-Band Equalizer Low +2 / Mid 0 / High 0,
  Compressor 4:1 with output gain 0, Limiter -2. Then read the 12/19 opening lines (Raids got easier) to compare. Still hollow: the K688 by USB, without the Focusrite.
  OBS backups: `C:\Users\zachd\obs-settings-backup` (1407 = Zach's pick). The gentler clean-up and its test clips: `Video tools\n\voice tests 12-27`; `vc.py` isn't changed.
- **Gold before 300 has no date:** its prices moved (12/26: Lil' Smoky sells for "around 17": 14g85; Helm of Fire 9g of mats, sells 22: 11g and 17g; Shadoweave Mask "about 2 gold": 95s), so it needs an edit.
  TikTok can't edit or move a scheduled post: upload again, then delete the old one (Zach's OK each time).
- **Weekly gold ("Go use your cooldowns", Tue 12/29 10 AM): swapped 12/28 for the one with the repaired voice** on TikTok, YouTube (kc_XzU8dh9w) and Instagram. The old copies can't post: deleted on
  TikTok, private on YouTube (l1bxIm1jNm8, Zach can delete it), a draft on Instagram. Its story there (10:05) is the first one: only the hook is spoken, which was fine.
- **The site on a 4K monitor: live 12/28** (Zach: "Put it live"). From 2100 px wide the page grows with the window (`NEWLOOK.md`, `tests/browser/test_big.py`).
- **Item rarities and tooltips on the site: live 12/28** (Zach: "Tooltips need to work and item rarity colors need to be populated throughout"). `tests/browser/test_items.py`. After a big patch run
  `tools/item_quality.py` with the new build's item table: anything a live update adds is unknown to Blizzard's web data, and shows in plain text until then.
- **All 16 videos recorded 12/28 are scheduled** (Zach: "schedule all the videos appropriately"), 10:00 AM on TikTok, YouTube and Instagram, Instagram stories 10:05. Read back from each site's own list: one video a day
  from 12/29 to 1/19. TikTok stories are Zach's to post (the `- story.mp4` files in `1 Ready to post`). YouTube ids: undercut 1/3 DhWK_TloNAM, Faire 1/4 uQ_z9vNBBc4, red bag 1/6 e0TUh_l2ZKM, Hardcore 1/7 qQ5pgfb0WKI,
  Hyjal 1/8 6fYqIW2lwm4, goblin 1/9 RZ_mpT4Mi8M, mail 1/10 m9Tcuf5AjFM, pets 1/11 E-8C_nVlq_0, class mount 1/12 Do7edQuXFfI, one hour 1/13 ARWFIAe6EpQ, Zul'Farrak 1/14 W5KDxIALqTI, patch notes 1/15 J4EsHHXi4hE,
  elixirs 1/16 ltSpYApvtco, world buffs 1/17 k7-gPMBYeA0, campfire 1/18 hqk7nY4A5cY, lost money 1/19 wS72PhmI-mk.
  **Three more, scheduled the same way 12/28 (Zach: "Schedule them"):** the biggest regular bag 1/20 hIlnLX4Wxcc, stop disenchanting green weapons 1/21 -w7Y7rEYe_k (its first line says "about half" for armor too, where it's a
  quarter to a third; a new line was offered), how Waylaid Crates work 1/22 L1kJYhjL7vE (Favor is drawn blue so it isn't taken for gold). Read back from each site. The next free day is Sat 1/23.
  Prices to check again the day before: red bag, one hour, Faire (Red Mageweave Bag about 2g), green weapons (Vision Dust, Lesser and Greater Mystic Essence). Not certain: flask herbs 20 instead of 30 (one source); Pix Xizzix may be a woman (he says "his"); the Zul'Farrak loop and the
  two pets weren't tried in game. The scripts doc has the spoken words and the dates. 48 scripts are there under "Ready to record": the first eight (12/28, bag slot to vendor recipe) each teach one useful thing, which Zach wants most of them to do; the vendor recipe one waits until Zach has seen Qia sell it in game. The other 40 (the list was posted in chat 12/28; most open with "If you're", which Zach doesn't want: reword the first line when pasting one).
- Scheduling through Chrome: no screenshots of the browser to Zach (12/28); read the page's text instead. Instagram: type the caption with real typing; "Move to Drafts" is under the row's menu > Manage post.
- **Clipped words** (12/28): OBS's noise gate (open -34 dB) closed on quiet word endings, and `breath.py` took the end of "sixty" for a breath. Gate eased to -46/-54, hold 350, release 250 (backup in `obs-settings-backup`); the breath step leaves word endings alone. Check and repair: `dropouts.py`, `wordzoom.py`, `revoice.py` (BUILDING.md).
- **A big backlog before the move** (12/28, Zach: "I move on the 8th so I will need to have a large backlog of videos ready to go"): 66 ideas and a posting calendar for 1/3 to 1/31 in the Google Doc
  "Margin video ideas" (a proposal, nothing is booked by it). Scripts are written ten at a time into the scripts doc under Ready to record (each with its captions, what to check in game, what to recheck) and posted to Zach in chat.
  **Hyjal bag: scheduled Fri 1/8 at 10:00 AM** on TikTok, YouTube (6fYqIW2lwm4) and Instagram, IG story 10:05; its TikTok story is Zach's to post.
  The 12/24 Hardcore video said a dead character is gone for good; Blizzard's post says it can move to another ruleset and resurrect: the new Hardcore video corrects it, so it goes up early.
  The builder still needs a piece that plays game footage in a frame. No repeats of launch-week tips (Zach: "far too saturated").
  Zul'Farrak alone: to try in game first. Sell matches the lowest price since 12/28/2026 (on main, goes out with 2.0.9), as the undercut video says.
- `next/prices.py` reads `MarginApp` on the live site since 12/28 (the new look hid the tables it used to read) and takes 5 seconds; `next/shots.py` still needs the old site's selectors replaced.
- **Next, Zach 12/28: "branch out into tips and tricks for the game as well".** First ideas were given that day (camping, Legacy, the built-in tools); Zach picks. Facts from Blizzard's posts on
  Camping (news/24301516) and Legacy (news/24307383); anything only one fan site says gets tried in game first.
- **Done, not scheduled**: Self-Found, two edits: Zach's voice and a guest's (`v_sfs.py`); Zach picks one, first week of February, after a dungeon run or two on the PTR (the 2 and 7 gold shares come from drop rates). Zach, 12/23: "Don't schedule
  the self found videos yet". Both are in Drive, with their stories and covers. **Zach's was rebuilt on 12/29/2026** ("The editing didn't feel right", then "move away slightly from the 'cartoony-AI' editing" and "We'll use this video to test the styles
  and adjust"): `v_sfn.py` + `real/sfn.js`, a real 3D table with metal coins, firelight, the goblin vendor and exact coin counts. How it works: "The realistic look" in `next/BUILDING.md`. The old `v_sf.py` stays as it was. What Zach says about it decides how the next ones look.
- Their builder is Video tools\n\next: `nx.py <name> sheet | check | cover | render | story | sound` (`sound` changes only the sound, in seconds), one `v_<name>.py` each.
  Sounds per moment: `SND` in each `v_<name>.py`, made in `sfx.py`; the mixer sets how loud each is heard (`lev.py <name> next/take/<name>.wav` lists them).
  Navy music is `Music/margin-lofi-soft.mp3`: the same lo-fi with only its crackle 4 dB lower (`mus/soft.py`).
  Panels (`pn`, `win`, `img`) are lit, never one flat color (Zach: "REALLY flat"): a soft gradient, a light top edge, a shadow, the item's own color behind its icon.
- News videos open and close on **Suln x Margin**, side by side (`brand.py`, `endcard.py` "slotted", frames `end/slotted`).
- Checks before anyone sees a video: `measure.py <name> [story|cover]` (centering and spacing), `curcheck.py <name>` (the cursor glides, never snaps), then a fresh look.
  `v_*.py` can set `THEME = 'red'` (Hardcore: red, its music and end card) and `PAGES = 1` (scenes turn like pages), `SQ = [n]` (scene n waits until the one before is gone, so two titles never overlap). `boards.py` and `lbshots.py` read and photograph the leaderboards.
  `prices.py` says whether every spoken price still holds: run it before each one goes out. `take/<name>.num.json` keeps the prices as recorded.
- Zach, 12/23/2026: "Feel free to mess around and add more edits, tweak things, experiment." The builder has small pieces for it: `fx` (embers, smoke, falling and flying
  coins, coin stacks, a pulse, dust), `glow`, `ig` (an icon that catches the light), `wipe` (a window opening behind an arrow), `spot`. One per moment, on the word, text holds still.
- **The scripts doc has one layout since 12/24/2026** (Zach: "Header title, organized captions/titles underneath"): a Schedule table, then Scheduled videos in posting order, Not scheduled yet,
  Posted videos (newest first) and Posted news videos. Under each video's title and date, every text sits in its own paragraph below a gold label, always in this order: Script, Title, Caption
  (hashtags under it), Story caption, YouTube title, YouTube description, Sources, Notes. New videos go in the same way; after a video posts, move it to Posted and take its row out of the table.
- Captions and titles: the "Margin video scripts" Google Doc. Set covers before posting. Uploads through Chrome take 10 MB at most.
- Builders in Documents\Margin Tools\Video tools\n: wk.py (weekly gold), mg.py and sd.py (faceless news; sd.py "Is this slowing down?" is done, scheduled 12/22 3:00 PM on all three, Instagram story 3:05), ft.py and fn.py (on camera), fs.py (covers,
  stories), feat.py (feature demos), endcard.py and swapend.py (the ending), chk_safe.py (nothing under the apps' buttons), brand.py (logo header).
- Rules: blocks centered (110 to 970), the logo's top edge at y 240 or lower, captions end above 1740; news charcoal and gold with Suln on
  top, market videos navy, Hardcore red. Weekly gold: pick a craft whose profit held over two hourly checks, name no single flip.
- Recording: USB cable at 1080p for Camo (Wi-Fi dropped frames), OBS 1080x1920.
