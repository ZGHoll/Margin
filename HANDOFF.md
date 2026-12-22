# Handoff: where Margin stands (12/21/2026, late evening)

For the next Claude session. Read CLAUDE.md and DECISIONS.md first; this is only what's in flight. Keep it short: when
something is done, take it out (git keeps it). The long version, with every finished item: `git show f76d786:HANDOFF.md`.

## Where things are
- **Addon 1.9.8** is out (CurseForge and Wago, 12/21, `addon-live` = d1eeeb6).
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

## Better routes (Zach, 12/19): the next big job (picked 12/21), plan waiting on his OK
- Goal: a 10 to 20 minute loop per zone and profession, the long loop kept as a choice. Score: gold per hour against today's
  routes, worked out the same way for both, and checked against players' own gathering where there's enough of it (the
  estimate alone can be fooled: its respawn time and "found" share are guesses). Must not change: blocked legs and walls
  are still gone round, route ids and the addon's Routes.lua format still work, players' own zones stay.
- 73 of 74 routes come from the VMaNGOS spawn database; only Mount Hyjal herbs is from players' own spots.
- Loops are long: 58 of 73 take over 20 minutes while nodes are assumed back after 10. Idea: a tight 10 to 20 minute loop through the
  best part of each zone, the full loop as a choice.
- Black Lotus's share is an estimate (one up at a time per zone): label it as one.
- No route yet: Riverglades, Shen'dralas, Deadwind Pass; ore in Mount Hyjal, Blasted Lands, Swamp of Sorrows.
- He said (12/21): all of it (too long, bad terrain, few nodes, the arrow). He wants the features of SimpleRoutes for GatherMate2
  (CurseForge, All Rights Reserved: ideas from its public page only, never its code or data): loops cut to a chosen time from the
  densest stops, avoid areas, reverse, skip what you just gathered, own finds added, lap stats, share codes, a farm HUD.
- First test (estimate only): 58 of 73 routes run over 20 minutes. Dropping the stops that cost the most running gives a 10-20
  minute loop for 72 of 73: median +19% nodes an hour if nodes are back in 10 minutes, +13% at 20, but -13% at 30. So the real
  respawn time decides it, and no player data checks it yet (Zach's own file has 17 spots).
- Added by him 12/21: focus (pick the herbs or ores you want, also mid-run; stops without them drop out), and routes should be
  fast, dense and easy to repeat: Short is the default, Full the choice. Mockup in Drive (margin-2.0-routes-focus.png), waiting on OK.
  Focus needs every kind at a stop in Routes.lua (ni holds one per point today). Azshara: Short 15 min has 1.25 herbs up per
  minute of lap (Full 1.05); focusing on two herbs finds only about as many of those two an hour, on 33 stops instead of 50.
- Ore gets all of it too (Zach, 12/21; mockup margin-2.0-routes-focus-ore.png). Six ore zones tested: a Short loop has more veins
  up per minute of lap than Full in five (not Eastern Plaguelands: offer Full first there).
- Fix with it: build_route splits a spot that can hold several veins evenly (Mithril / Gold / Truesilver a third each), so Truesilver
  reads 47% of Winterspring's ore. Likely wrong, and it feeds the ore mix and gold per hour on the site. Look for real spawn
  chances in the VMaNGOS tables (tools/vmangos_spawns.py ignores any per-spawn chance); check before changing.
- Routes (Nevcairiel/Xinhuan) is All Rights Reserved too: ideas from its public page only. Two worth having, tested our own way:
  merging spots within 100 yards (we use 70) gives fewer stops and about 6-17% more nodes an hour on five Short loops (on paper:
  the detours inside a stop aren't counted, so check it in game), and moving short runs of stops after 2-opt cuts the path by
  about 4% (25 routes, 0-13%). Also: put a newly found spot where it adds the least running.
- (Answered above) First: ask Zach what bothers them when they farm (path, gold per hour, arrow) before picking what comes first.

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
- Builders in Documents\Margin Tools\Videos\Source\n: wk.py (weekly gold), mg.py (faceless news), ft.py and fn.py (on camera), fs.py (covers,
  stories), feat.py (feature demos), endcard.py and swapend.py (the ending), chk_safe.py (nothing under the apps' buttons), brand.py (logo header).
- Rules: blocks centered (110 to 970), the logo's top edge at y 240 or lower, captions end above 1740; news charcoal and gold with Suln on
  top, market videos navy, Hardcore red. Weekly gold: pick a craft whose profit held over two hourly checks, name no single flip.
- Recording: USB cable at 1080p for Camo (Wi-Fi dropped frames), OBS 1080x1920.
