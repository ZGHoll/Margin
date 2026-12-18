---
name: margin-site-update
description: Change margintools.app and put it live (site/, and the upload Worker in cloudflare/). Use for any edit to the Margin website, its pages, scripts or copy, and when asked to publish or push a site change.
---

# Updating margintools.app

## Does it need Zach's OK?

- **Doesn't change the look** (bugs, data, speed, wording fixes, accessibility that isn't visible): push without asking
  (his standing OK, 12/18/2026).
- **Changes the look** (colours, fonts, spacing, layout, motion, a new visible element): show a mockup and wait for his
  OK. The 1.9 look lives on `restyle-1.9` (`site/c.css`), not on `main`.
- **Not sure**: it counts as a look change. Show it.

Read DECISIONS.md ("Look", "Names and wording") before either.

## Steps

1. Work from an up-to-date `main`. Edit the readable files in `site/`; the publish run makes them small, versions the
   script links and builds the section pages, so never commit those.
2. Run the `margin-check` skill with `all` (the browser checks matter here). Look at the page yourself at phone and
   desktop width, in both themes, and read the console for errors.
3. Pull again before pushing: scheduled runs may have pushed to `main`. Commit only your own files.
4. Push. `site/**` starts "Publish page changes"; `cloudflare/worker.js` starts "Update the upload service". Both can
   run from one push.
5. Give it about 10 minutes, then open the live page and confirm the change is there. If the run failed, fix it
   without asking and tell Zach afterwards.
6. Merge `main` into `restyle-1.9`, so 1.9 doesn't fall behind (HANDOFF.md).

Worker changes also touch players' uploads: keep to the free limits in DECISIONS.md (KV writes), never log or store
what it says stays on the player's PC, and test an old-format upload as well as a new one.

## Reporting

What changed, whether it's live yet (seen on the live page, not assumed), and what wasn't tested.
