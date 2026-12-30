# Margin

**Free gold-making tools for WoW: Forever**, live at **https://margintools.app** (suln.live forwards there), plus **Margin Tools**, the in-game addon on [CurseForge](https://www.curseforge.com/wow/addons/margintools).
Built and run by Suln. Questions or bugs: hello@margintools.app. An unofficial fan tool, not affiliated with or endorsed by Blizzard Entertainment.

## What players get

**The site** reads every auction house each hour, about 3 minutes after Blizzard publishes new data:

- **Crafting:** every recipe ranked by profit, with the skill it needs and where to learn it. Shopping list (sent to the game with one code), craft vs buy, raid consumables, leveling helper, sell-speed tags and price charts.
- **Gathering:** what herbs, ore, leather and cloth are worth, whether refining pays, and a gold-per-hour calculator.
- **Routes:** herb and ore loops per zone with maps, ranked by gold per hour. Zones without spawn data get community routes from players' uploads.
- **Flips:** listings below what a vendor pays, and listings far below their normal price.
- **Dungeons:** what a full clear is worth, gold per hour per player, and solo farms.
- **Disenchant:** disenchant or sell, and gear listed below what it disenchants into.
- **Upload page:** paste a code from the addon (or upload the saved file) to share gathered spots, skins, dungeon runs, disenchants and in-game prices. **What's new** (`whats-new.html`) has the player-facing notes.

**Margin Tools** (the addon) brings Margin into the game: shopping lists with Search / Buy / Buy next at the auction house, profit in the profession window, Sell your bags at fair prices, normal prices on every tooltip (with how solid they are), farm routes with a gold arrow and node sparkle, gold per hour and a gold ledger, and disenchant values. A new price file goes out on CurseForge every day.

## How the pieces fit

```
Blizzard auction API ──hourly──> update_data.py ──> site/*.json ──> GitHub Pages (margintools.app)
                                      ^                    └──daily──> Prices.lua ──> CurseForge (Margin Tools)
players' uploads ──> Cloudflare Worker (cloudflare/worker.js) ──pulled hourly──┘
```

- `update_data.py` does all the data work: prices, normal prices, sales per day, flips, gathering, dungeons, disenchant, routes from uploads, verified data, addon error reports and the addon's price file.
- Uploads go to a small Cloudflare Worker (stored there, never in the repo); the hourly run pulls new ones with `PULL_KEY`.
- The addon's code only changes with a version bump; the daily release swaps in today's `Prices.lua` on the last approved code (branch `addon-live`).

## Repo map

| Path | What it is |
|---|---|
| `site/` | The website: `index.html` + `app.js`, `upload.html` + `upload.js`, `whats-new.html`. Data JSON is written by the hourly run, not committed. |
| `update_data.py`, `config.json` | The hourly data job and its settings (houses, uploads, site address). |
| `data/`, `disenchant.py` | Hand-kept data (price overrides, skill requirements, gatherables, item suffix names, no-vendor list) and the disenchant odds. |
| `addon/MarginScanner/` | Margin Tools (folder and saved-file names kept from "Margin Scanner" so players keep their data). |
| `addon/*.py`, `addon/curseforge.json` | Building `Prices.lua` / `Routes.lua` and publishing to CurseForge. Release notes: `addon/RELEASE_NOTES.md`. |
| `routes/`, `dungeons/` | Route building from spawn data, dungeon loot. |
| `cloudflare/` | The upload Worker. |
| `tools/` | One-off scripts and `stage_test_build.sh` (test copy of the addon). |
| `tests/` | Addon (Lua with a stand-in WoW API), site and data tests. |
| `game-data/` | An older way to feed scans in (a saved file committed here); still read if present. |

## Workflows

| Workflow | When | What |
|---|---|---|
| Update prices and publish site (`update.yml`) | Hourly, self-restarting | Data job, publish the site, start the daily release when due, keep addon error reports on the `addon-errors` branch. |
| Daily price release (`daily-prices.yml`) | Daily ~22:23 UTC, with backups | Margin Tools with today's prices to CurseForge, once a day. |
| Release Margin Scanner (`release-scanner.yml`) | By hand (Run workflow, untick dry run) | Publish a new addon version. |
| Publish page changes (`deploy-site.yml`) | On site changes | Publish the site with the newest hourly data. |
| Update the upload service (`deploy-worker.yml`) | On Worker changes | Put `cloudflare/worker.js` live. |
| Tests (`tests.yml`) | On pushes | Addon, site and data tests. |
| Build test copy (`test-build.yml`) | By hand | Addon test copy on the `test-build` branch. |
| Watchdog (`watchdog.yml`) | Every 30 min | Pings Discord and restarts the update if data is over 2 hours old. |
| VMaNGOS spawn data (`vmangos-spawns.yml`) | By hand | Spawn data for routes, on the `vmangos-data` branch. |

**Secrets** (GitHub/Cloudflare only, never in files): Blizzard client ID and secret, `PULL_KEY` / `MARGIN_PULL_KEY`, `CURSEFORGE_API_TOKEN`, `DISCORD_ALERT_WEBHOOK_URL`, `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`.

## How profit is worked out

`profit = items made x sell price x (1 - auction house cut) - reagent cost`

Reagents come from the auction house, then vendors; hand-set prices override both. Prices default to the market price, the cheapest 20% listed (steadier than the lowest listing), as everywhere on Margin. The cut is 5% at faction houses and 15% at Blackwater; deposits aren't included.

## Testing

```
python3 tests/run.py        # the addon, the data, the site's code and the upload service
python3 tests/run.py all    # with the site in a real browser (needs Playwright)
```

## Good to know

- Blizzard's Forever API isn't officially documented and can change. If it breaks, the hourly job fails and the site keeps the last good data.
- Item icons and tooltips on the site come from Wowhead; Margin isn't affiliated with Wowhead.
- Credits and licences: `THIRD_PARTY_NOTICES.md` (LibProfessionDB, QuestieDB, VMaNGOS, ForeverCore, Efficient Games, Everloot, CMaNGOS, Cinzel, Wowhead links).
- Detailed history: `CHANGELOG.md`.
