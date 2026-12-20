# Handoff: where Margin stands (12/19/2026, night, Claude Code on Zach's PC)

For the next Claude session (Claude Code or chat). Read CLAUDE.md and DECISIONS.md first; this is only what's in flight.
Replace this file when it's out of date.

## Branches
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
- Store pages: addon/CURSEFORGE_DESCRIPTION.md and addon/WAGO_DESCRIPTION.md, both brought up to 1.8.4 (Zach pasted
  the Wago one; CurseForge one needs pasting by hand if not done).

- Claude Code on Zach's PC: git, gh, Node, Lua and Playwright installed; all suites run there
  (`python .claude/skills/margin-check/check.py all`). Skills in .claude/skills: margin-check, margin-test-copy,
  margin-site-update, margin-release.
- Site art: 19 dungeon loading screens and 42 zone maps in site/art, from the game's own files. Look
  approved by Zach 12/18. On main since 12/19 (Zach asked for it ahead of 1.9; styles in
  site/style.css on main, site/c.css on restyle-1.9). tests/site/test_art.js fails if a dungeon or route zone has no picture.

## Waiting on Zach
- 1.9.0 follow-up by hand: paste addon/CURSEFORGE_DESCRIPTION.md and WAGO_DESCRIPTION.md into the store pages, and
  upload the cards in Drive "Margin gallery cards/For 1.9".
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
  **Party tracking, being built 12/20 (say "keep going"):**
  - Addon: one player's run carries the party: `pt = { "Name;CLASS;flags", ... }` (five names; flags: a = has Margin
    Tools, h = left "Show me" off, n = seen near at the bosses), `pin` (party clock start, server time: the earliest
    zone-in the addons told each other), `pend` (last boss, server time). Only saved when the uploader has "Show me on
    the leaderboards" on, so no one else's uploads start carrying names. Someone with the addon and "Show me" off is
    listed by class only. Addons share zone-in and "Show me" by party addon message; a refused message changes nothing.
  - The same copy of a dungeon (zoneUID) keeps its first zone-in, however long the party waits outside.
  - update_data.py: join uploads of one run (same dungeon, same five, times close), slowest claimed time counts; look each
    name up at Blizzard (profile-forever-us): not found = class only; class, guild, faction and ruleset come from there.
  - Site: Players / Parties / Guilds switch, as in the mockup, only once there is party data or a competition is on.
    Fastest clear only for parties and guilds (an uploader only knows their own gold).
  - Also: the rules say entering shows your party's names; upload.html's privacy lines; the addon's one-line notice.
  - Prize proof (proposed, not confirmed): two members' uploads agreeing, plus a video.
  The party clock (my proposal, waits on his OK): one for the party, from the first member zoning in to the last boss,
  never paused, on server time. Today each player has their own, paused while outside, and a run ends after 10 minutes
  outside: a party could clear trash, wait outside and start a "new" run in the same copy. The party clock must count
  from the first time anyone entered that copy (its number is in creature GUIDs, the zoneUID; MarginRun already reads them).
  To build after his OK: the addon gives a party the same run code (from its members, or an addon message; check in the
  game what Forever allows inside a dungeon), saves the guild, and only names people who turned names on; update_data.py
  joins the uploads; boards and notices. Already saved per run: own class, group size, start, clear time, wing.
- Opera is listed for automatic sync (12/19). Not tried in a real Opera: does it remember the file between visits?
  The addon's Sync hint says Opera too, from the next addon release.
- A character on each ruleset at the auction house, to confirm which house set is which ruleset (DECISIONS.md).
- "What you do" was set to Gather only on his PC, so crafting and cooldowns are still off there (the auction house is
  back on). Picking all three brings their home tiles back.

## 2.0: the new look, and better routes (Zach, 12/19/2026)
1.9 ships with its lighter restyle; the large overhaul is for 2.0 ("maybe", so check before starting). Nothing built.
Mockups: Google Drive, `Margin 2.0 mockups`. Nothing the addon does now may be lost.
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
- Raids got easier: posted Sun 12/20 (as finished, header logo still 5 px low; Zach OK'd posting on time).
  Weekly carousel: Mon 12/21. 06 Sell and gold on the way: Tue 12/22. 08 Undercut: Wed 12/23.
  After that: Shaper's Terrace, then Hardcore. All but the carousel are finished, with covers and stories (in Drive).
- **Logo fix (Zach, 12/20): the target icon sits 5 px lower than the MARGIN wordmark** in the small header (icon rows
  310-354, wordmark 310-345 on a 1080x1920 frame; it should be centred on the wordmark). Done 12/20 in chat:
  - Covers 00 Raids, 06 Sell, 08 Undercut, 00 Shaper's Terrace, 00 Hardcore: fixed copies in Drive "Cover thumbnails"
    named "<old name> - logo fixed.png". Trash the old five there (chat couldn't: Drive only lets the connector that
    uploaded a file remove it).
  - Raids story: "Sun 12-20 - Story - new video (raids got easier) - logo fixed.mp4" in Stories; trash the old one.
  - **Still to do on the PC:** the finished videos 06, 08, Shaper's Terrace and Hardcore (and their stories) almost
    certainly carry the same header (the Raids story's frames come from its video). They're over the Drive
    connector's 10 MB limit, so chat couldn't reach them. Fix at the source: raise the icon 5 px (or centre it on the
    wordmark) in whatever template drew the header, re-render, check a still, replace in Drive and Finished, trash the
    old copies. If the source is gone, the chat's pixel fix works: on each frame where the icon is at x 365-400, inpaint
    the gold icon pixels and paste them 5 px higher (cv2.inpaint TELEA, soft 5 px mask); don't touch frames where a
    title letter sits in that spot (the Raids story's crossfade, frames 127-128). Before Tue 12/22 for 06.
  - The arrow end card is fine (logo alone, nothing to line up with).
- **Suln vs Margin identity (Zach, 12/20): he wants Margin promoted but to keep his own identity.** Chat's suggestion,
  not decided: Suln is the host, Margin is the tool. News/opinion covers lead with his Suln logo ("SULN · WoW: Forever
  news") with Margin in the footer and end card; feature demos stay Margin-first with "by Suln" on the end card; a
  steady spoken sign-on ("Suln here, WoW: Forever news") and his own take in each video. Needs a mockup first (Raids and
  Hardcore covers, Suln on top, next to the current ones); his Suln logo is in the top-level Drive folder "Suln logo".
  If he picks it, do the logo fix and the rebrand of the news videos in one pass.
