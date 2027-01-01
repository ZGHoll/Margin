# Working on Margin

Notes for Claude (and anyone else) working in this repo: how things are built, tested and released, and the rules
that keep them consistent. Zach owns the project; his calls win over anything here.

Work in flight (what was done last, what waits on Zach): `HANDOFF.md`.

## Who it's for, and what wins

- Anyone, out of the box and equally well: a first-time player, someone making gold while crafting, a serious
  auction house flipper.
- When goals clash, accuracy, speed and cleanliness win. Wrong data loses players gold; lag sends them to another
  addon; WoW is cluttered, so show only what's needed, neatly. If finding something takes clicking around, it's wrong.
- Releases: small fixes and tweaks as 1.8.x / 1.9.x (a session's worth batched into one patch works well); the
  much bigger changes are for 1.9 and 2.0.
- In-game testing: Zach's priest (Tailoring, Enchanting). Anything else needs a tester.

## What's here

- `site/`: margintools.app (static site, deployed by `deploy-site.yml`, live in about 10 minutes after a push to main).
  How its look is put together, and the rules for motion: `NEWLOOK.md`.
- `cloudflare/`: the Worker (uploads, codes), deployed by `deploy-worker.yml`, and the Discord bot (`bot.js`, `deploy-bot.yml`).
- `update_data.py` and `data/`: the hourly price and data update (`update.yml`), and `daily-prices.yml`.
- `addon/MarginScanner/`: the Margin Tools addon (CurseForge slug `margintools`).
- `addon/MarginCultivate/`: Margin Tools: Cultivate (CurseForge project 1860155).
- `addon/MarginReals/`: Margin Tools: Real Quick (Undermine Reals), its own addon that needs Margin Tools 2.1 (on the 2.1 branches until that is out; its CurseForge page has to be made first).
- `addon/NoriHasAVoice/`: Nori's addon (CurseForge project 1860018).
- The Windows companion app: its own repository, github.com/ZGHoll/margin-tools-app (`C:\Users\zachd\margin-tools-app`). Zach's copy
  runs from `app/MarginTools.exe` here (not in git). `tests/site/test_app_trim.js` keeps its uploads the same as the site's.
- `tests/`: addon tests (Lua), data tests (Python), site and worker tests (Node), and browser checks of the site
  (`tests/browser/`, Playwright; code from the repo, prices from the live site, a frozen raid.json).

## How much to test: match it to the change (Zach, 12/21/2026)

- While working: the tests for what changed, once. New behaviour gets a test of its own.
- Before a push, or before Zach tries it: every test, once. Not again unless something changed since, or it failed.
- A second, careful pass for releases, uploads and the Worker, prices and data, and anything big: read the change again
  line by line for bugs, edge cases (combat, empty lists, fast clicks, both themes, another character, a value arriving
  late) and anything it could break elsewhere; fix what's found and test again.
- No timing or old-against-new comparisons unless speed or "nothing may change" is the point of the job.

## Extra finds, and a second look (Zach, 12/21/2026)

- A clear bug on the site or in the data, noticed along the way: fix it and say so. Every other idea or cleanup: a short
  list at the end, left alone.
- Videos, gallery cards, new site pages and new addon windows: before Zach sees them, a fresh helper that didn't work on
  them looks at the finished pictures like a picky expert (cut-off text, spacing, what looks dull or off). Fix, then at
  most one more round. Mockups and small tweaks skip it. Weigh what a helper says; it isn't an order.
- Big jobs: agree the goal, the score and what must not change first, then find the way.

## Before every push: all tests

From the repo root:

```
python3 tests/run.py            # everything except the browser checks, ~20 seconds
python3 tests/run.py all        # with them: the site in a real browser, for any site change, ~2 minutes
python3 tests/run.py addon      # one group (addon, data, site, worker, browser), or part of a test's name
```

The addon group has the code check (`tests/addon/lint.py`): every global the addon reads or sets and every widget
method it calls must be in `tests/addon/known_names.txt`. A new name fails until it's added there, after checking it's
a real WoW: Forever function (`python3 tests/addon/lint.py --update` rewrites the file: read the diff).

One addon test on its own: `lua tests/addon/test_x.lua` (from the root). Wrap it in `xpcall` for a traceback.

What the files share is in the addon's own table, never in globals (12/31/2026): `local ns = select(2, ...)` at the top, then `ns.MarginShop`. The code check fails on a new global (the few
allowed ones, and who needs each: `OURS` in lint.py) and on a function the game is dropping (`outdated_names.txt`). Files made outside the addon (prices, routes, skins, the Windows app's
`Accounts.lua`) stay plain globals: `ns.takeIn` moves them in. Other addons go through `MarginTools` (Cultivate's old names are kept while it's installed). In tests `ns` is `_G`, so they
call `MarginShop` by its plain name; `test_private.lua` loads the addon the way the game does. Any lowercase global a file reads should be a real Lua or WoW function (a local used before
it's defined shows up here).

## The test mock (tests/addon/wow.lua): quirks that bite

- Unknown keys on frames return functions, so `frame.someFlag` is never nil. Read plain fields with `rawget`, or keep
  state in a local or module table instead of on the frame.
- `C_Timer.After` runs at once. A function that reschedules itself needs a cap on tries, or the test never ends.
- `GetTime` is a local in the mock: tests override the `GetTime` global directly.
- `SetSize` isn't tracked for `GetWidth` (only `SetWidth`), and `GetStringWidth` counts icon codes (`|T...|t`) as
  letters. Set real widths in a test that measures layout.
- Every frame reports a fixed height, so a frame with no height set still "shows" in tests. Check sizes on purpose.
- `SetText` doesn't fire `OnTextChanged`. Call the script by hand.
- Anything added after `done()` in a test file never runs.

## Releasing an addon version

Code releases need Zach's OK first. Daily price-only releases go out on their own.

1. Bump `## Version` in the .toc.
2. Put the new section at the top of `addon/RELEASE_NOTES.md` (release.py sends only the top section). Nothing that's only for testing (`/margin ah timer`, `/margin lag`, pretend alerts): Zach, 12/30/2026.
3. Add a section to `site/whats-new.html`: `<h2>MM/DD/YYYY <span class="tag">Margin Tools X</span></h2>`.
4. All tests, commit, push.
5. `gh workflow run release-scanner.yml -R ZGHoll/Margin --ref main -f dry_run=false`
6. Check the run's log for `Uploaded to CurseForge: file id`. Then `Uploaded to Wago` (or "not set up yet" until the Wago
   project and key exist). A Wago failure never fails the run: it's a warning on the run and a Discord alert.
7. `git -c push.negotiate=true push -q origin <sha>:refs/heads/addon-live`
8. Give Zach a Discord post (formatted plaintext in a code block), with the Windows app (margintools.app/client) and the Discord (margintools.app/discord) in it; the bot's own post in #updates has both by itself. Tweets only when he asks: opening with 🎯, with
   an image.

Workflow and price-release problems (missed, doubled or failed runs) are fixed without asking, then reported.

## Old copies

When a video, image or other file is replaced by an updated version (in Drive, Documents\Margin Tools, the
Project), delete the old copy without asking (Drive: move it to the trash). Zach's standing OK, 12/10/2026. Anything
that isn't an outdated copy of something replaced still needs his OK first.

## Zach's test PC

- Addon folder: `C:\World of Warcraft\_forever_\Interface\AddOns\MarginScanner\`
- Copy changed files there after each change. `Routes.lua` too, without asking (Zach, 12/21/2026). Never copy `Prices.lua`.
- New files need a full game restart; changed files only `/reload`.
- The CurseForge app's auto-update overwrites test files (it once deleted the logo). Keep it off while testing.

## Rules for the addon

- Look: Margin navy and gold, never Blizzard style. The Graphite theme stays grey. Colours come from `MarginUI`
  (`MarginUI.S.*` for text codes, `MarginUI.rgb(...)` for textures) so both themes follow; no theme colours typed in.
- One look everywhere (`tests/addon/test_looks.lua` guards it): window fill `rgb("navy", 0.97)` (from 2.0: solid, no glow); title bands via
  `MarginUI.titleBand` (the x then sits in the band); links in the button font at 10; buttons come from `MarginUI.pill`
  (lighter navy, light gold edge, the windows' corner), 20 high, solid gold only for the action that spends or posts (and the footer's Upload code and Scan now); tabs and picks are arrows too, joined; Margin's grey, never Blizzard's (`9d9d9d` only for poor-quality items).
- Show Zach a mockup before any visual change. A suggestion that comes in (testers, the ideas forum) gets one at the first opportunity (Zach, 12/30/2026). It also goes in Discord's #mockups (private: testers) with a short note, and a link to the suggestion it came from (`tools/post_mockups.py`, `"from"`).
- Dates as MM/DD/YYYY (`MarginUI.dateText`), worded plainly: "Last scanned 12/07/2026 · 13 nodes · 8 runs".
- Smooth over flashy: build windows once (prebuilt after login), redraw only when something changed (signatures),
  no needless re-anchoring.
- One click per purchase or post. Nothing buys or posts without a click from you.
- No nudges or pop-ups where they can be avoided.
- Item names: keep the item id and look the name up when shown (a name read too early is "Item 12345").
- Midnight-era secret values: guard chat and combat-log reads with `issecretvalue`.

## Never

- Secrets in files or chat. They live only in GitHub or Cloudflare (Blizzard client id/secret, PULL_KEY,
  CURSEFORGE_API_TOKEN, WAGO_API_TOKEN, DISCORD_BOT_TOKEN, Discord webhooks, CLOUDFLARE_API_TOKEN / ACCOUNT_ID, WATCHDOG_GH_TOKEN). The Cloudflare
  analytics token in the site is public by design.
- Scraping or redistributing All-Rights-Reserved data or code. Naowh Forever is ARR: learn techniques, never copy.
- `/mt` as a slash command.
- Testers' names in anything public.

## Decisions

Read before changing how something behaves or looks: what was decided, why, and what WoW: Forever can't do.

@DECISIONS.md

## Parked (don't bring back up unless Zach does)

AH reskin · "remember where I was" · route timers on an alt.
