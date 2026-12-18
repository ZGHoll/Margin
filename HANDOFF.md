# Handoff: where Margin stands (12/18/2026, end of a long Claude chat)

For the next Claude session (Claude Code or chat). Read CLAUDE.md and DECISIONS.md first; this is only what's in flight.
Replace this file when it's out of date.

## Branches
- `main`: live site (deploys ~10 min after a push), hourly data, release workflows. Addon on main is 1.8.4 code plus
  unreleased 1.8.5 fixes (released version on CurseForge/Wago: 1.8.4).
- `restyle-1.9`: everything for 1.9 (addon and the site's 1.9 look in site/c.css). Not live. Merge main into it after
  every main change (done up to the Wago work, 12/18 15:20 Pacific).
- `addon-live`: the code the daily price release ships (1.8.4). Move it only after a code release.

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

## Waiting on Zach
- OK to copy the 1.9 test build to his PC **including the new Prices.lua** (1.9 search and Moving today need it;
  normally Prices.lua is never copied). `sh tools/stage_test_build.sh restyle-1.9`, then device copy. New files
  (MarginItems.lua, MarginShare.lua) need a full game restart.
- In-game checks for 1.9: item card price line, dungeon loading-screen and zone map art, Features switches off/on,
  addon drawer entry, "Only <name>" on a second character, Share code + Ctrl+C, size slider on Settings, clicking off
  the minimap menu closes it.
- A character on each ruleset at the auction house, to confirm which house set is which ruleset (DECISIONS.md).
- wow.export on his PC for site loading screens and zone art (site/art + art/dungeons.json).
- 1.8.5 release waits for his in-game test and "release it".

## Ideas agreed, not built
- 2.0: other languages (move text into a table, English first; CurseForge translations; pick the first language from
  site analytics); load-on-demand parts.
- WoWInterface: only once it's clear it lists WoW: Forever.
- Site: split data.json prices by market; phone tap targets (needs a mockup); "live file" written by the site into
  the AddOns folder (Chrome/Edge, test the WoW folder first); one-folder pick; QR from addon to phone.
- Not yet checked: whether a Features part switched back on fully works without a reload (cooldowns, craft timer);
  home search speed per keystroke over 5,777 items (code looks fine, not timed).

## Videos
- 06 Sell: Sun 12/20 9:30 AM. Weekly carousel: Mon 12/21. 08: Wed 12/23 (needs a cover).
