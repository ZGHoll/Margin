# Handoff: where Margin stands (12/20/2026, midday, Claude Code on Zach's PC)

For the next Claude session (Claude Code or chat). Read CLAUDE.md and DECISIONS.md first; this is only what's in flight.
Replace this file when it's out of date.

## 12/21/2026 evening (newest)
- **2.0 is built** on branch `addon-2.0` (worktree C:\Users\zachd\Margin-2.0, local only, not pushed): MarginHub.lua (the window),
  MarginHubPages.lua (every page), tests/addon/test_hub.lua. Copied into Zach's game 12/21 4:53 PM; needs a full WoW restart;
  not seen in game yet. `tools/hub_preview` (that branch) draws every page from the real code: run it after layout changes.
  To go back to 1.9.8: run copy_addon.py from main, and take MarginHub*.lua out of the game's .toc (main's .toc does).
  Next after Zach's test: a Raid page (consumes with live costs; the site's lists need to go into the price file).
- **1.9.8 released** 12/21/2026 (d1eeeb6; CurseForge 10515350, Wago 201; addon-live moved). The first run hit the 5-minute test limit and uploaded nothing; it is 15 now.
- **2.0's item tooltips are off** (`HB.ITEM_TIPS` in MarginHub.lua, branch addon-2.0): Zach saw them in game, "not worth it yet"; built and tested, true brings them back.
- **2.0 Raid page is built** (addon-2.0: MarginHubRaid.lua, MarginShop.setPart), copied into Zach's game 12/21 6:03 PM, not seen in game yet. Its lists come in the price file (a33663d, addon_raid), live in the price file since 6:38 PM. Unlike the site it leaves out items nobody lists instead of pricing their materials. Checked 12/21: of 84 raid items only Demonic Rune can't be traded; Brilliant Wizard Oil, Brilliant Mana Oil, Major Troll's Blood, Mageblood and Lesser Arcane Elixir are tradeable but never listed at any market. Next: a video for the dungeon leaderboards alone (not the competition); only the competition storyboard exists.
- **Markets go by ruleset** (5d7b137): PvP, Normal, RP, RP PvP Market. Alliance follows Blizzard's numbering, not checked in game.
  The same push adds the 25 best crafts (with materials) and flips to the price file, for 2.0; older versions ignore them.
- **2.0's refining round is built** (late evening; addon-2.0, copied into Zach's game, needs /reload, not seen in game): flat windows,
  Back, search in the header, a market per character, Your crafts, the three-record Leaderboards, Settings in the new style. Flip
  amounts, crafts sold a day and more item graphs come with the price file (9325988): live from the first hourly update after it.
- **Companion app 0.1.7 has its own repository**: github.com/ZGHoll/margin-tools-app (GPL-3.0, `C:\Users\zachd\margin-tools-app`),
  built and tested by GitHub on every push. Zach's copy runs from `app/MarginTools.exe` (not in git). Zach is trying 0.1.7; on
  "looks good": run its Release workflow (makes v0.1.7 with MarginTools.zip), then merge the local branch `app-download`
  (worktree C:\Users\zachd\Margin-download: site/app.html, app.json, its test) and push, in that order: the page links to the release.
- **Signing: SignPath Foundation** (free, Zach's pick; the publisher shows as theirs, switchable later). Apply at signpath.org/apply once
  the app is out and used: they want a reputation. Zach's part: two-factor on GitHub (off on 12/21), the form's name, email, terms and
  CAPTCHA. After approval: change CODE_SIGNING.md and the page's wording, add their signing step to release.yml.
- **Videos:** logo's top edge at y 240 or lower, captions end above 1740. Shaper's Terrace (Tue 12/22 6 PM), Hardcore (Thu 12/24 10 AM)
  and Craft all now (Fri 12/25 10 AM) were swapped for fixed versions on all sites 12/21; one of each is scheduled.
  Builders kept in Videos/Source/n: hrlow.py, nrlow.py, craftlow.py.
- Parked until Zach brings it up: leaving their own visits, phone and Claude's tests out of the site's traffic.

## Branches
- **1.9.5 released 12/20** (CurseForge 10494554, Wago OK; addon-live = eae5162): long item names in the run window end
  in "..." before their price. Also 12/20 on the site: a page cached from an older build no longer stops on a missing
  dungeon tab (tests/browser/test_stale_page.py), and browser checks never send their own errors to the live alerts.
- **1.9.2-1.9.4 released 12/20** (CurseForge 10491477, 10492095, 10492815; Wago OK): upload codes carry dungeon
  runs (r=) and the board name (b=); with Share with Margin off a code leaves the class out; a dungeon without wings is
  cleared at its final boss (FINAL in MarginRun.lua, by instance id). Why: 24 uploaded runs, 0 clears, empty boards.
  Still open: Forever's own dungeons (Blackmaw Hold, The Shaper's Terrace) have no final boss listed yet, so they still
  need every boss: add theirs from a real run's boss list. Not checked in game: a code pasted on the site.
- `main`: live site (deploys ~10 min after a push), hourly data, release workflows. Released on CurseForge and Wago: 1.9.0
  (12/19/2026 at 10:41 PM Pacific, commit b62bbbf, run 50591918880). The site's 1.9 look went live with it.
- `restyle-1.9`: merged into main, nothing left on it. New work starts from main.
- `addon-live`: the code the daily price release ships (1.9.0). Move it only after a code release.

## Done today (12/18)
- Addon audit on restyle-1.9: Features switches that were off now still tidy up (ledger keeps tracking gold, sparkle
  restores game settings, AH windows close with the house, the disenchant key disarms, mailbox bar hides); minimap
  menu got the rounded window look; Dungeon Journal tier put back after the art lookup.
- Leaderboards (main): all-time records kept for good in cache/leaderboard_best.json (players' files hold only 100 runs).
- 1.9 "modernization" (restyle-1.9), mockups approved: Settings "Settings for: All characters / Only <name>";
  Settings > Share (MARGINSET1; settings codes and MARGIN1; list codes, preview, undo; codes also work in the home
  search box) in MarginShare.lua; Settings > Look page (theme, size slider now also scales Settings/note, Reset puts
  every window back, `/margin reset windows`); addon drawer entry (AddonCompartment in the .toc) and a Margin-styled
  Options > AddOns page; code check `tests/addon/lint.py` + `known_names.txt` run by tests/addon/run.sh. Tests:
  tests/addon/test_share.lua (74).
- Wago Addons (main): project 4N2nE4NL (addons.wago.io/addons/margin-tools), `addon/wago.py`, `addon/wago.json`,
  secret WAGO_API_TOKEN (set). Every release uploads there as its own step after CurseForge; a Wago failure warns and
  alerts Discord, never fails the run. daily-prices.yml has a "Wago only" start (never counts as the day's release).
  Today's prices are on Wago (sent Wago-only; CurseForge got them once at 14:37 Pacific).
  The .toc has X-Curse-Project-ID and X-Wago-ID (reach players with the next code release).
- Store pages: addon/CURSEFORGE_DESCRIPTION.md and addon/WAGO_DESCRIPTION.md, both on the store pages for 1.9.0 with the six gallery cards (Zach, 12/20); before that 1.8.4 (Zach pasted
  the Wago one; CurseForge one needs pasting by hand if not done).

- Claude Code on Zach's PC: git, gh, Node, Lua and Playwright installed; all suites run there
  (`python .claude/skills/margin-check/check.py all`). Skills in .claude/skills: margin-check, margin-test-copy,
  margin-site-update, margin-release.
- Site art: 19 dungeon loading screens and 42 zone maps in site/art, from the game's own files. Look
  approved by Zach 12/18. On main since 12/19 (Zach asked for it ahead of 1.9; styles in
  site/style.css on main, site/c.css on restyle-1.9). tests/site/test_art.js fails if a dungeon or route zone has no picture.

## 12/20/2026 evening
- **Margin Tools app 0.1** (`app/`, Go, README there): tray icon that puts fresh prices into the addon (from
  margintools.app/addon-prices.lua, published by the hourly update since 12/20) and sends the trimmed saved file when the
  game saves (at most hourly, or Send now; an unsent save goes at once when the app opens). 2.0 look. Running on Zach's PC;
  `MarginTools-0.1.1.zip` in Drive "Margin Tools app" for friends (12/21, replaces 0.1). New in it: Get prices now / Send
  now say what happened; a save with a new dungeon run, and the last save as the game closes, send at once (others stay
  hourly); the first screen says when character names go. Not done: exe icon (go-winres download was blocked by auto
  mode), signing, installer, auto-update. Each new build needs its own Microsoft report (0.1.1: not sent yet). Still to do: the newer Explorer-style folder picker,
  opening at the current folder. A friend's PC said "Cannot run this application" (parked: ask for System type; an ARM PC
  needs the arm64 build, which builds fine). Links and the picker
  checked by Zach 12/20. Opera GX flags the download on its own (Microsoft found nothing, 12/20): use Chrome or Edge.
- **1.9.6 released** (0d4a2ea, was f9ab716 before the history rewrite; CurseForge 10495253, Wago 201; addon-live moved): a cleared run closes as you walk out,
  a finished one at logout, so it's in the next save (`tests/addon/test_run_close.lua`).
- **1.9.7 released** (6fc4b30; CurseForge 10496539, Wago 201; addon-live moved): a craft whose materials you already
  have (bags, bank, alts) says so, and the Buy tab reads "Nothing to buy" (was "Everything on the list is bought").
- Site, live: Leaderboards keep the board through a reload (#d=boards&b=...), "< All dungeons" goes back, and named party
  members link to their Forever armory page (worldofwarcraft.blizzard.com/en-us/forever/us/armory/character/first-last).
- History rewritten 12/20 (Zach's OK): main, restyle-1.9 and addon-live from the first app commit on, so a real name is
  out of the app's test data. Commit ids from that evening changed (1.9.6 is 0d4a2ea). Other clones need a fresh pull.

## Waiting on Zach
- **1.9.1 released 12/20/2026** (CurseForge file 10481407, Wago OK; addon-live = f3228c3): the audit fixes, party runs,
  the competition line. Sell still rounds to whole silver: copper prices (MarginSellQueue `silver()`, under 10g) wait
  for one in-game post that confirms an addon's copper price goes up. Party runs still untested in a real group.
- **Audit follow-ups 12/20 ("fix everything")**: Sell posts to the copper under 10g; sold commodity stacks count in
  full; gold boards use the clear's value (`cv`, loot to 5 min after the last boss); Runs "best" is the fastest
  clear; party uploads agree by leaderboard name; Crafting and Prices.lua use the cheapest-20% market price (was 25th
  percentile); the addon values tradeable drops at their normal price; raid items no one lists count at craft cost;
  dungeons new to Forever (Shaper's Terrace, Blackmaw Hold) list themselves from 3+ clears by 2+ players; the Worker
  limits floods from memory, uses a Rate Limiting binding named UPLOAD_LIMIT if one is added (Cloudflare dashboard,
  optional), and says "full for today" when KV writes run out. Still in game only: whether copper prices post, and
  whether a sold commodity's buyoutAmount is each (as the code assumes).
- **Audit 12/20 (Opus)**: five reviews (auction house, runs and home, site and uploads, data update and workflows,
  claims and coverage). Fixed and pushed: Sell lookups, undercut recheck, late buy prices, buy estimates, run saving
  and wing splits, alt runs, disenchant double count, owned-item search, Features off cleanup, C_Item.GetItemInfo
  everywhere, Blackwater cut (mail, site), Share-off privacy, ahSeen in file uploads, names in any alphabet, double
  sends, recipes failure, one bad upload breaking Prices.lua / the upload pull / the boards, empty market hours,
  cache restore guard, release double upload and stale prices, board exploits, real dungeon times. Addon part is in
  1.9.1 (unreleased, in the game folder). Waiting on Zach: in-game checks (copper prices posting; commodity
  buyoutAmount each or total for "gold on the way"), KV write quota (Cloudflare Rate Limiting; gold per hour, the
  Runs tab's "best" and "two uploads agree" were decided 12/20, DECISIONS.md "Board calls"), and the 2.0 alignment items (craft price basis, dungeon gear values, names).
- Sunday 12/20: leaderboards fill from players' uploaded full clears. Worth a look at the boards for odd runs.
- Weekly dungeon competition (Zach, 12/19): the fastest clear of the week by a FULL party wins gold; he announces it on
  TikTok once party tracking works. Full party entries, with guilds too ("inter-guild challenges"). Nothing is built:
  he asked for mockups first. Sent 12/19, in Drive "Margin 2.0 mockups/Leaderboard competition" (party and guild boards,
  site notice, addon notice with an x) and "Margin videos/Scripts" (storyboard). Open: the prize and whether it's per
  player, one featured dungeon a week (my pick) or all, the start date, and checking winners: uploads come from a file
  players can edit, so a prize needs proof (all five uploads agreeing, plus a screenshot or video).
  Zach OKed the script, the boards and the first notices (12/19), but wants the site's notice as a popup on a visit until
  it's dismissed, not a line (an exception he chose to "no pop-ups where they can be avoided"). Popup mockup sent, same
  Drive folder; he OKed it and it's built (site/competition.json, off; "on": true with dungeon, prize, starts and ends
  in UTC and the rules turns on the popup and the rules card on Leaderboards). Not on Upload; gone on that device for
  that competition once closed. tests/browser/test_competition.py.
  The prize is for Horde PvP parties to start (Zach, 12/19: he can only trade his own faction and ruleset; "we can work
  out another way later on"). The boards stay open to everyone, so picking the winner needs the party's faction and
  ruleset: save the faction with the run; the ruleset isn't readable yet, so check the winner by trading.
  Every mention has to say it's for now, not permanent (Zach, 12/19): the popup and rules read "Open to Horde PvP
  parties for now". Script line to add: "For now it's Horde PvP only, because that's where I can trade, but I'm working
  on opening it up, and everyone's runs still count on the leaderboards."
  Blizzard's character lookup works for Forever with our key (tested on Zach's priest, 12/20, tools/diag_character.py):
  /profile/wow/character/first-last, namespace profile-forever-us. It gives ruleset, faction, class, level, gear,
  specs and guild, so one upload's party could be filled in by name and the winner's ruleset checked. No dungeon runs
  or times (encounters/dungeons is empty). Reported only from level 10 and after logging out. Party runs
  show everyone's full name (Zach, 12/20: "they are actively and willingly participating in a competition").
  **Party tracking: built 12/20, on main (site live; the addon part waits for a release, next is 1.9.1).**
  - Addon: MarginParty.lua. A full clear by the same five saves `pt` (names, class, flags), `pin` (the party's clock) and
    `pend` (last boss), only with "Show me on the leaderboards" on. `/margin party` shows what it knows, in game.
    The home window has the competition's one line (`MarginPrices.competition`, from site/competition.json when it's on).
  - update_data.py `build_parties`: joins uploads of one run, slowest time counts, all five looked up at Blizzard before
    it shows; `hide_characters` in the config (sha256 of the lowercase name) takes someone's name off. Names live only in the
    Actions cache, never in the repo.
  - Site: Parties / Guilds / Players on Leaderboards, hidden until there's party data or a competition is on.
  - **Not tested in a real party**: whether Forever lets addons message inside a dungeon, how party members' names read
    (first and last), and the copy number. Needs Zach and a group: `/margin party`, a full clear, an upload.
  - Proof (Zach, 12/20): uploads from at least two of the party that agree; no video needed. Only those two need Margin Tools.
    The steps on the site and in the addon say so. Row tooltips on the boards show how many uploads agree.
  - On hold: the prize. He's leaning towards 125g in all, 25g a player, not decided; also the start date. Then set
    site/competition.json ("on": true, dungeon, prize, starts and ends in UTC, rules).
- Opera is listed for automatic sync (12/19). Not tried in a real Opera: does it remember the file between visits?
  The addon's Sync hint says Opera too, from the next addon release.
- A character on each ruleset at the auction house, to confirm which house set is which ruleset (DECISIONS.md).
- "What you do" was set to Gather only on his PC, so crafting and cooldowns are still off there (the auction house is
  back on). Picking all three brings their home tiles back.

## 2.0: the new look, and better routes (Zach, 12/19/2026)
1.9 ships with its lighter restyle; the large overhaul is for 2.0 ("maybe", so check before starting). Nothing built.
Mockups: Google Drive, `Margin 2.0 mockups`. Nothing the addon does now may be lost.
- **Redrawn 12/21/2026 with the flat arrows** (`margin-2.0-home-flat.png`, `margin-2.0-pages-flat.png`), waiting on Zach. Sidebar:
  the site's sections in its order (Plan, Crafting, Gathering, Prices, Dungeons; Raid night left to the site), then Yours
  (Shopping list, Auctions, Gold), Settings at the bottom. The section you're in is an arrow; tabs in a page stay rounded.
  Not drawn: Yours pages, Settings, Graphite. The 12/19 pictures' flip numbers were wrong (40% below normal, but near it).
- (Old, since released) **1.9.8 was paused by Zach (12/21, 3:37 PM: "Pause release")**, after a "Release 1.9.8": he saw Flip with no icon (Glowstar Rod of
  Healing: not in that day's price file names, and the file had no ids yet). best.json carries the ids since 3:37 PM, so the next price
  file has every icon. Needs a new "release it". Today's best cards fade their pictures in from the right (built, seen in game).
- (Old, since released) **1.9.8 was prepared on Zach's PC** (.toc, RELEASE_NOTES.md, whats-new.html): waits for "release it". He saw the arrows
  working in game 12/21. Since then: flat buttons, Start moved.
- Take the circle (`s.ring`, MarginRoute.lua) off the route arrow (Zach, 12/20). The arrow is placed by it, so anchor
  it to the window instead.
- The goal (Zach, 12/19): getting around the addon should feel like getting around the website, but not copy all of it;
  the site must keep its own reason to visit. Same section names and order where both have them (Plan, Crafting,
  Gathering, Prices, Dungeons, Raid night) and item pages laid out alike. Claude's suggested split, not decided: the addon
  gets what helps while playing (today's best, buying and selling, routes, gold per hour); full rankings, comparing
  markets and planning ahead stay on the site. The sidebar mockup lists ten separate windows and needs redrawing to match.
  Addons can't open links or copy to the clipboard, so those spots work differently.
- Home window: a sidebar that holds every window, with soft panels (no outlines) for today's numbers. He was torn
  between the two and liked them combined.
- Clicking a card opens its page inside the same window, with "< Home" to go back. He liked the mockup. All of it waits
  for 2.0 (Zach, 12/20: no simple version in 1.9.x):
  Flip = the item with its price graph, cheapest market, listed and sold a day, Add to shopping list. Craft = materials,
  cost, what it sells for after the cut, profit, Add materials. Dungeon = best dungeons, what drops, your runs, the board.
  Route = share of each herb with Black Lotus picked out, Start route, Show on map.
- The search box and its results get the new look too (Zach, 12/19), keeping 1.9's item icons, rarity colours and prices.
- Herb and ore routes need heavy refining. Found 12/19 in site/routes.json:
  - 73 of 74 routes come from the VMaNGOS spawn database; only Mount Hyjal herbs is from players' own spots.
  - Loops are long: 58 of 73 take over 20 minutes (The Barrens herbs 99, ore 70) while nodes are assumed back after 10.
    Idea: a tight 10 to 20 minute loop through the best part of each zone, the full loop as a choice.
  - Black Lotus share is an estimate (one up at a time per zone), not counted from players. Label it as one.
  - No route yet: Riverglades (herbs at 38 spots, from one player), Shen'dralas, Deadwind Pass, and ore in Mount Hyjal,
    Blasted Lands and Swamp of Sorrows.
  - Ask Zach what bothers him when he farms (path, gold per hour, arrow) before picking what comes first.

- 2.0 launch video (Zach, 12/20): parked until 2.0 is nearly ready, then video and release go out together. Don't bring
  it up before that. He wants a mix of "all 3" (taken as A, B and C), a bit longer is fine. Covers the new functions, how
  it works, why uploading matters, and the addon and site together. Sketches: Drive "Margin videos/Scripts/2.0 launch
  video - ideas". Order to start from, about 90 seconds:
  1. A: empty Mount Hyjal map, the spots land, the route draws itself (97 spots from 4 players on 12/20: refresh).
  2. C: addons can't go online; the loop: you play, you upload, Margin learns, it comes back to everyone.
  3. B: 2.0 opens; click through Flip, Craft, Dungeon, Route.
  4. A: a zone that still needs a route, "want to help map it?", then the arrow end card.
  Then: full script for his OK, real 2.0 screens instead of the mockups, he records, cover and story.

## Ideas agreed, not built
- 2.0: other languages (move text into a table, English first; CurseForge translations; pick the first language from
  site analytics); load-on-demand parts.
- WoWInterface: only once it's clear it lists WoW: Forever.
- Site: split data.json prices by market; phone tap targets (needs a mockup); on phones the gold per hour column
  of Dungeons and Farm routes is cut off until you swipe (mockup offered 12/18); "live file" written by the site into
  the AddOns folder (Chrome/Edge, test the WoW folder first); one-folder pick; QR from addon to phone.
- Not yet checked: whether a Features part switched back on fully works without a reload (cooldowns, craft timer);
  home search speed per keystroke over 5,777 items (code looks fine, not timed).

## Videos
- **BREAKING: Mages are getting buffed, finished 12/21** (faceless, charcoal, gold label as red is only for Hardcore; Source/n/mg.py). Video in
  Finished videos, story in Stories, cover in Cover thumbnails, text in the scripts doc. Posted 12/21 about 2 PM on TikTok, YouTube and Instagram from
  Chrome (Claude in Chrome is set up now, signed in to all three; Zach wants longer, humanized descriptions). TikTok was deleted and reposted 2:06 PM with its cover (set covers BEFORE posting). Story: on Instagram (Meta Business Suite works in Chrome too); TikTok stories are phone-only, waiting on Zach. Recordings always land in Videos/Raw, newest file.
- **Mage buffs, news idea from the 12/21 1:13 PM blue-post check** (not recorded; rated Strong; no economy angle). Kaivax,
  12/21 10:54 AM Pacific, live with the 12/22 reset (https://us.forums.blizzard.com/en/wow/t/mage-tuning-incoming-december-22/2457893):
  Arcane Wrath +19%, Arcane Blast +14%, Fireball impact +13%, Arcane Missiles +13%, Scorch +12%, Pyroblast impact +11%,
  Fire Blast +9%; "based on preliminary data", more Mage changes expected in January; Frost gets nothing. Reaction
  (forum replies, Wowhead comments): mostly skeptical. Mana, not damage, is the problem; Frost left out; a worry about Arcane
  Wrath one-shots in PvP. Script (about 55 s): "Blizzard just buffed Mages in WoW Forever, and Arcane Wrath is getting 19%
  more damage. It all goes live with tomorrow's weekly reset. Here's the full list. Arcane Blast plus 14. Arcane Missiles
  plus 13. Fireball's impact plus 13. Scorch plus 12. Pyroblast's impact plus 11. And Fire Blast plus 9. So Fire and Arcane
  both get a big bump, and Frost gets nothing. Mages aren't celebrating yet, though. The top complaint is mana. More damage
  per cast doesn't help much if you're out of mana halfway through a boss. Frost players feel left out completely. And PvP
  players are already worried about Arcane Wrath hitting 19% harder. Blizzard says this is based on preliminary data, and
  more Mage changes are coming in January. Are you rerolling Mage, or is mana still the problem? Tell me below. Follow for
  WoW Forever news as it drops. And for gold, Margin is free at margintools.app." Caption: "Mage buffs hit tomorrow:
  Arcane Wrath +19%, Fireball +13%, and Frost gets nothing 👀 Enough to fix Mage? #wowforever #worldofwarcraft #wowmage
  #wowpvp" (the notification's caption ended in #wowclassic by mistake; use this one).
- Raids got easier: posted 12/20 (Suln look).
  WoW Token: TikTok 12/20, YouTube 12/21. Changes won't be the norm: TikTok 12/21 7:35 AM; a YouTube draft that morning.
- **Scheduled 12/21 on TikTok and YouTube** (approved by Zach; Pacific): Tue 12/22 10 AM Sell and gold on the way, 6 PM
  Shaper's Terrace; Wed 12/23 10 AM Undercut; Thu 12/24 10 AM Hardcore; Fri 12/25 10 AM Craft all now. Changes: YouTube
  12/21 11 AM (set by Zach). Zach's own: carousel 12/21 6 PM (his voiceover), market report photos Wed and Thu 6 PM on
  TikTok, record Craft vs buy (Sat 12/26) and Leveling a profession (Sun 12/27), prices refreshed. Titles and captions
  are in the scripts doc.
- **Instagram** (@sulntv): a creator account since 12/21, no Facebook linked. The same five videos are scheduled at the same
  times in Meta Business Suite (business.facebook.com, Zach signed in with Instagram). Posted there 12/21 at Zach's ask (older
  ones): Intro, Buy shopping list, Disenchant, Dungeons or farming, WoW Token, Changes. Also, with
  "(Outdated: originally posted MM/DD/YYYY...)" opening the caption, as Zach asked: Raid consumables, Craft your own flasks,
  Weekly carousel 12/17, Herbs doubled, Raid night got cheaper, Raids got easier.
  The browser upload takes 10 MB at most: bigger videos go up as smaller copies (1080x1920).
  **Keep the logo lower on every new video** (Zach's phone screenshot, measured 12/21): the feed cuts about 84 px off the top and
  88 off the bottom of 1920, and puts the profile name over about y 84 to 196 at the left. So the Suln logo's top edge goes at y 208
  or lower and nothing needed goes below y 1830; one video then works on TikTok, YouTube and Instagram. Only the phone feed was measured.
  Shaper's Terrace and Hardcore were re-rendered that way 12/21 and swapped into Instagram's schedule (same times, captions and
  covers; the old ones sit in its Drafts). Drive has the new files; build files hrig.py and nrig.py. TikTok and YouTube keep the old.
- **The bank bar** (12/21): built (MarginBank.lua, tests/addon/test_bank.lua), not released; copied into Zach's game (new file:
  full restart). The in-game test showed one item moves per click (three at once didn't), Forever's bank is tabs (bags 6 to 14,
  -1 is the keyring, which the bank counts used to include: fixed in MarginUI.bankBags), and EllesmereUI's bank is EUI_BankFrame.
  Zach: "Bar looks good" (12/21). The test addon MarginBankTest is deleted. Goes out with the next release he OKs.
- **Auctions tab** (12/21): Cancel and Keep in a fixed row at the top, no overlap; copied into Zach's game, waiting on his look.
- **Pictures and icons on the 2.0 home cards** (12/21, Zach asked): mockup `margin-2.0-home-cards.png` in Drive, waiting on his OK. To build: the
  daily price file carries only names for best craft and flip, so their item ids need adding (prices_lua.py); zones have no loading screen of their own, so routes use the zone map.
- **Connected arrows on the site** (12/21, Zach: version 2, "Put them live"): in `site/c.css`, see DECISIONS.md.
- **Gallery cards redone in the 1.9.8 look** (12/21, Zach asked): ten cards in Drive "Margin gallery cards/1.9.8 look", made by Videos\Source\n\gallery\cards.py. Zach still has to put them on CurseForge and Wago. Redo home, dungeons and settings when 2.0 is out. A raid night card is ready in "For 2.0" (the Raid page is 2.0 only: upload it with the release).
- **2.0 Raid: raid length slider** (12/21, Zach): counts and cost follow it live. In his game, not seen in game yet.
- **Companion sync checked with a real send** (12/21): 16,743 prices and 17 runs, the same as his file. The app needs no new build for it (the fixes were in the addon, the Worker and the site). Profession levels are in the file's sync line, which the site reads in the browser; the app never sends them.
- **New end card with arrow buttons** (12/21): Videos\Source\n\endcard.py draws it fresh in navy, charcoal and red, plus `clear` (see-through) for laying over a video; frames in Source\n\end. wk.py and mg.py use it. Zach asked (12/21) for the new ending and the new look in the scheduled videos too: all five are made (feat.py redraws Sell, Undercut and Craft in 1.9.8's look, with new covers; swapend.py puts the ending on finished videos; quiet end card sounds in end/end-sounds.wav), and swapped in on 12/21 (Zach: "Swap them"): one of each scheduled on TikTok, YouTube and Instagram at the same times, the old posts deleted, Drive updated. wk.py and mg.py mix the end sounds in too. Sources in Source\n\feat. The full 2.0 window waits for 2.0's release.
- **Weekly gold video, Mon 12/21: scheduled 12/21 6:00 PM on TikTok, YouTube and Instagram, IG story 6:05 PM** (a price check runs 5:43 PM if the session is open; TikTok story is phone-only, Zach) (Drive "Finished videos/00 - Mon 12-21 - Weekly gold.mp4", cover, story, new cards; captions in the doc).
  Prices from 2:36 PM: check them on the site right before posting. Built with Videos\Source\n\wk.py (numbers at the top; run from a work folder).
  Next weeks: pick a craft with a steady profit in two hourly checks (Sageblade went 69g, 33g, 19g in one day), name no single flip, check numbers right before recording.
- **Flat arrow buttons** (12/21, Zach: "Flat"): built in the addon and app 0.1.4, copied to his game (new image files: full
  restart, not /reload) and `app/MarginTools.exe`. The home window's Start button moved under Route's gold. Not seen in game yet.
- **The Lit look, calmer, with arrow buttons** (12/21, buttons since flattened): Zach picked it ("Calmer + arrow into both"). Addon: built, copied into
  his game (new texture files: full restart). App 0.1.3: at `app/MarginTools.exe`, runs once he quits the old one from the
  tray and reopens it. Waiting on his look at both, then "release it" (with the bank bar and the Auctions tab). Drive's zip
  for friends is still 0.1.1. Not on the site: ask him.
- **Logo fix, 12/20**: the target icon sat 5 px low beside the MARGIN wordmark. Checked every video: only covers and the
  second card of the stories have that header; no finished video does. Covers and stories 06 and 08 are fixed from the
  source. The news ones are replaced by the Suln look below.
- **News branding: Suln on top, Margin as the tool** (Zach, 12/20: "we need the consistent branding with Suln vs Margin
  for news anyway"). Covers, videos and stories open with his Suln logo and "WoW: Forever News"; Margin Tools is in the footer and on
  the arrow end card, with "made by Suln." under it. The Hardcore date video is news (in red); later Hardcore gold guides are not. Feature demos stay Margin-first.
  Approved 12/20 and in place in Drive (videos, covers, stories). Every new news video starts from these.
  Sources: Documents\Margin Tools\Videos\Source (brand.py holds the header).
- **News is charcoal and gold from now on** (Zach, 12/20: "For the future let's move to the charcoal color we're using
  for news. It'll be good especially if I continue doing camera work."). Replaces purple for all news, on camera or
  voiceover. The look: no boxes, white text on a soft dark shade, a gold rule (#e8c060) on the left of each card, small
  labels in gold capitals (Source\n\cplus.css). The arrow end card is the same animation recoloured charcoal, with the
  Suln header kept on and a larger "made by Suln.". No zoom-and-frame for quotes: they come in at the top like the
  other cards. Covers and stories have no face (Zach didn't like how the camera stills looked): charcoal, headline,
  the evidence card. Builds: Source\n\ft.py, fn.py (videos), fs.py (covers, stories).
- **Pictures and blocks are always centered** (Zach, 12/21), even if TikTok's buttons cover a little. Source\n\wk.py and mg.py now do
  it (blocks 110 to 970), chk_safe.py allows it; the news logo sits at 240 (TikTok's search box covered it at 210). Weekly gold 12/21
  re-rendered centered, in Drive; the posts scheduled for 6 PM still have the first version unless noted here as swapped.
- **Front-facing news, 12/20**: "WoW Token in Forever's files" and "Changes won't be the norm" are finished in that
  look, with covers and stories, in Drive. The token video now opens on "Someone found…" (he looked off camera on
  "So"); the changes video opens on "Blizzard" (dead air trimmed). Final 12/20: richer grade (grade6), centred captions
  (56px, balanced lines), every text clear of TikTok's top bar, buttons and description (Source\n\chk_safe.py checks
  every 0.1 s: 0 problems on both), the TBC label on two lines. Token 39.6 s, changes 36.97 s, about -17 LUFS, about
  180-200 MB (crf18, under the phone app's limit). Covers stay inside the profile grid's 3:4 crop; stories clear of
  the progress bar and reply box. Drive: "Finished videos" (00 - News - WoW Token in Forever's files.mp4, 00 - News -
  Changes won't be the norm.mp4), "Cover thumbnails", "Stories". Not posted yet; captions and titles were given in chat.
  Recording tip: Camo over Wi-Fi dropped frames (the hitches); use the USB cable at 1080p, OBS 1080x1920, high bitrate.
