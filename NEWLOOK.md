# The website's new look (live since 12/28/2026)

Zach, 12/27/2026: "start building it. Add all the missing stuff, refine the things shown in the video, smooth all
transitions immensely so there's no choppiness at all. Continue to look for additions as you do so. Again; memorable,
functional. Reasons to come back."

## How it's put together

- `site/app.js` stays the engine: data, settings, address, shopping list, sync, search, and the pages that keep their old
  drawing (Craft vs buy, Recipes to hunt, Leveling, Crates, Materials, Flips, Disenchant, Solo farms, Leaderboards). It
  hands its helpers over as `window.MarginApp`, and `render()` asks `window.MarginLook` first.
- `site/look.js`: the motion (springs), the shared pieces (picks, the arrow, the stage), which page shows and when.
  `site/pages.js`: Plan, Crafting, Prices and the call for tomorrow. `site/places.js`: Full clears, Routes, Raid and the addon's page.
  `site/look.css`: the look, for the new pages and the old ones; `site/doc.css`: item pages, Upload, What's new.
- New site files need names without digits: the publish step only versions `[a-z-]+` names.
- The old page sits in `#top`, which is hidden on the drawn pages. Anything every page needs (the house finder, About, error
  lines) must sit outside it: three of them were in there and did nothing on the new pages (12/28/2026).
- The old pages' own drawing code (rank table, old hero, full clears table, routes table, raid list) is still in app.js and
  index.html: the way back if `look.js` doesn't load.
- Your ledger (`places.js`, 12/29/2026): drawn from one line of text the Windows app sends (`MarginSync.app().gold`; how it's written: `siteLine` in the addon's MarginLedger.lua,
  checked in `cloudflare/worker.js` goldLine). `tests/fixtures/ahline.txt` is a made-up trader's, shared by the tests.
- `update_data.py`: `history/month-<ruleset>-<house>.json`, a month of the busiest items' prices in one small file.
- `art/dungeon-*-l.webp`: the paintings at the game's full size (2048 wide), for big screens.
- Item names (12/28/2026): always through `tip(id, name)` (a link, with Wowhead's tooltip), `named(id, name)` inside a row or a button
  (same, but a click does what the row does) and `pic(id)` for the icon there. They put the rarity's colour on (`.q0` to `.q5`). Never a plain
  `esc(name)`: it has no colour and no tooltip. Rarities come from `icons.json`; `tests/browser/test_items.py` checks every page.
- Big monitors (12/28/2026): from 2100 px wide (and 980 high) the whole page is scaled up (`zoom` in `c.css`, on when `theme.js`
  finds a browser that scales by the standard), so a 4K window looks like a normal one instead of a small column. In the styles use
  `var(--vw)` / `var(--vh)`, never plain `vw` / `vh`. In scripts, `spot(e)` instead of `getBoundingClientRect` when a position
  becomes a size, and divide `clientX` by `scale()`. Guarded by `tests/browser/test_big.py`.
- `tools/preview.py`: the site from this folder at http://localhost:8790, prices from the live site.

## Rules for motion

- Only `transform` and `opacity` move. Never width, height, top, left or filter on something big.
- Everything can be interrupted: a new goal is taken from where the thing is, at the speed it has (springs in look.js).
- Pictures are decoded before they're shown. Hovering never builds a page's worth of elements.
- Reduced motion: everything lands at once.
- Lists (`Rows` in look.js): rows that keep their order glide, after the leaving ones are gone; one that would have to cross
  another fades out and comes back in its place. While the day is dragged on Prices the rows hold still and only their numbers
  run. `test_newlook_moves.py` measures that no name ever lies on another.
- Pointing at a row picks it, except on the way to that row's own panel (`hover` in look.js).
- On a phone an open sheet is a step in the browser's history: Back closes it.
- Known and left: the first time a browser ever opens Prices or packs an item, its graphics card stops for about a tenth of a
  second to learn the new shapes. Browsers remember it. `stamps` in places.js takes away the others (Raid, Dungeons).
- **Plan is one answer** (01/01/2027): the best thing fills the page (name, its number, what's behind it), and everything else that pays is a row
  of joined arrows under it. The row is the same list (`Rows`) laid across: `--lap` on it says how far each reaches over the one before, and
  `P.pick()` how many fit. The page changes when the mouse rests on one (130 ms); on the way up to the button it picks nothing. Phones keep the list.
- Every page has as much room left as right (`--L`), up to 1560 px of it; `--X` is how much wider than the old 1152 that is.
- The one moment on a first visit stays Plan's; nothing else moves by itself.

## Zach's rules for this look

- The site must never read as an ad for the addon: one quiet header button, its own page, a route command, "Copy for the
  addon". Panels show the site's own numbers. Pictures melt into the page, never picture then flat navy.
- Brand navy and gold only. The arrow: fades in from the list, lit from above, gold only at the very tip.
- Not cartoony. Calm, minimal, built with purpose.
- Nothing about this goes to Discord.
