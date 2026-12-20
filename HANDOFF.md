# Handoff: where Margin stands (12/19/2026, night, Claude Code on Zach's PC)

For the next Claude session (Claude Code or chat). Read CLAUDE.md and DECISIONS.md first; this is only what's in flight.
Replace this file when it's out of date.

## Branches
- `main`: live site (deploys ~10 min after a push), hourly data, release workflows. Released on CurseForge and Wago: 1.8.6
  (12/19/2026: auction house always on, Settings names never blank).
- `restyle-1.9`: everything for 1.9 (addon and the site's 1.9 look in site/c.css). Not live. Merge main into it after
  every main change.
- `addon-live`: the code the daily price release ships (1.8.6). Move it only after a code release.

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
- Store pages: addon/CURSEFORGE_DESCRIPTION.md and addon/WAGO_DESCRIPTION.md, both brought up to 1.8.4 (Zach pasted
  the Wago one; CurseForge one needs pasting by hand if not done).

- Claude Code on Zach's PC: git, gh, Node, Lua and Playwright installed; all suites run there
  (`python .claude/skills/margin-check/check.py all`). Skills in .claude/skills: margin-check, margin-test-copy,
  margin-site-update, margin-release.
- Site art: 19 dungeon loading screens and 42 zone maps in site/art, from the game's own files. Look
  approved by Zach 12/18. On main since 12/19 (Zach asked for it ahead of 1.9; styles in
  site/style.css on main, site/c.css on restyle-1.9). tests/site/test_art.js fails if a dungeon or route zone has no picture.

## Waiting on Zach
- The 1.9 test build is in his AddOns folder (new Prices.lua included). New files (MarginItems.lua, MarginShare.lua)
  need a full game restart.
- In-game checks left for 1.9: item card price line and graph, addon drawer entry, "Only <name>" on a second character,
  size slider on Settings, clicking off the minimap menu closes it, the new button corners. Passed (Zach, 12/19): dungeon
  and zone art, Features switches. The Share code isn't a test any more: he'll see it in use once released.
- 1.9.0 is ready on restyle-1.9 (version, notes, What's new, store page texts, gallery cards; a full read through found
  ten bugs, fixed, tests/addon/test_release19.lua). He tested it in the game 12/19: all passed.
  Search rows got item icons and rarity colours after that; he's seen those and they're right. Only his "release it" is left. Releasing
  it means merging restyle-1.9 into main, which also puts the site's 1.9 look live.
- After the release: he pastes addon/CURSEFORGE_DESCRIPTION.md and WAGO_DESCRIPTION.md and uploads the gallery cards.
- Site: "Mapped by players" breaks in two on the route table. Mockup sent 12/19 (a quiet line under the zone name);
  waits on his OK.
- A character on each ruleset at the auction house, to confirm which house set is which ruleset (DECISIONS.md).
- 1.9 buttons now turn the same corner as the windows (he asked 12/19, saw a mockup); he hasn't seen it in the game.
- "What you do" was set to Gather only on his PC, so crafting and cooldowns are still off there (the auction house is
  back on). Picking all three brings their home tiles back.

## 2.0: the new look, and better routes (Zach, 12/19/2026)
1.9 ships with its lighter restyle; the large overhaul is for 2.0 ("maybe", so check before starting). Nothing built.
Mockups: Google Drive, `Margin 2.0 mockups`. Nothing the addon does now may be lost.
- The goal (Zach, 12/19): getting around the addon should feel like getting around the website, but not copy all of it;
  the site must keep its own reason to visit. Same section names and order where both have them (Plan, Crafting,
  Gathering, Prices, Dungeons, Raid night) and item pages laid out alike. Claude's suggested split, not decided: the addon
  gets what helps while playing (today's best, buying and selling, routes, gold per hour); full rankings, comparing
  markets and planning ahead stay on the site. The sidebar mockup lists ten separate windows and needs redrawing to match.
  Addons can't open links or copy to the clipboard, so those spots work differently.
- Home window: a sidebar that holds every window, with soft panels (no outlines) for today's numbers. He was torn
  between the two and liked them combined.
- Clicking a card opens its page inside the same window, with "< Home" to go back. He liked the mockup:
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
- Raids got easier: Sun 12/20 9:30 AM. Weekly carousel: Mon 12/21. 06 Sell: Tue 12/22. 08 Undercut: Wed 12/23.
  After that: Shaper's Terrace, then Hardcore. All but the carousel are finished, with covers and stories (in Drive).
