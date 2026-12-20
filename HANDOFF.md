# Handoff: where Margin stands (12/19/2026, night, Claude Code on Zach's PC)

For the next Claude session (Claude Code or chat). Read CLAUDE.md and DECISIONS.md first; this is only what's in flight.
Replace this file when it's out of date.

## Branches
- `main`: live site (deploys ~10 min after a push), hourly data, release workflows. Released on CurseForge and Wago: 1.8.5
  (12/19/2026). Main also has an unreleased fix: Settings names set again once their page is placed (blank in game).
- `restyle-1.9`: everything for 1.9 (addon and the site's 1.9 look in site/c.css). Not live. Merge main into it after
  every main change.
- `addon-live`: the code the daily price release ships (1.8.5). Move it only after a code release.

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
- In-game checks for 1.9: item card price line, dungeon loading-screen and zone map art, Features switches off/on,
  addon drawer entry, "Only <name>" on a second character, Share code + Ctrl+C, size slider on Settings, clicking off
  the minimap menu closes it.
- A character on each ruleset at the auction house, to confirm which house set is which ruleset (DECISIONS.md).
- Settings names blank in the 1.9 test build (12/19): fixed from the code, not yet seen working in the game. He checks
  after a /reload. If 1.8.5 shows blank names too, release the fix on main as 1.8.6 (he asked for it at once).
- His auction house windows were off because "What you do" was set to Gather only (that turns the auction house,
  crafting and cooldowns off); picking all three brings them back.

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
