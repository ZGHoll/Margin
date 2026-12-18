---
name: margin-check
description: Test a Margin change (addon, site, worker or data) the way CLAUDE.md asks, before it's pushed, copied into the game or shown to Zach. Use after finishing any code change in this repo, or when asked to run the tests or check that something works.
---

# Checking a Margin change

Two passes, in this order. Both are needed before anything is pushed or handed to Zach.

## 1. It works

Write or extend a test for the new behaviour first (`tests/addon`, `tests/site`, `tests/data`, `tests/worker` or
`tests/browser`). Read "The test mock: quirks that bite" in CLAUDE.md before writing an addon test.

Then, from the repo root:

```
python .claude/skills/margin-check/check.py              # everything except the browser checks
python .claude/skills/margin-check/check.py addon data   # only some groups: addon, syntax, data, site, worker, browser
python .claude/skills/margin-check/check.py all          # with the browser checks (~6 min): for any site change
```

It ends with one line per group: passed, FAILED or SKIPPED. **Skipped is not passed.** A group is skipped when this
computer lacks its tool (Lua, Node, Playwright). Then either ask Zach to let you install it, or push to a branch other
than main and read the "Tests" workflow there (it runs every group on a push that touches code). Say which of the two
the result came from.

New addon code also needs the global check from CLAUDE.md (`texluac -l -p File.lua`, look at the SETTABUP lines), and
on `restyle-1.9` `tests/addon/lint.py` runs as part of `run.sh`: run it as well there.

## 2. The thorough pass

Read the whole diff again line by line, as if someone else wrote it. Go through:

- Combat: protected actions, anything that shows, hides or moves a secure frame.
- Empty lists, no prices for this market, a first-time player with no saved data.
- Fast clicks and double clicks, above all on anything that buys or posts.
- Both themes (navy/gold and Graphite), large UI scales.
- A second character, and first + last names.
- Values that arrive late: item names, prices, auction house events.
- `issecretvalue` round chat and combat-log reads.
- Site: phone width, reduced motion, a visitor with nothing saved.
- What else calls the code that changed, and whether DECISIONS.md already ruled on it.

Fix what turns up, then run pass 1 again.

## Reporting

Say what was tested, what was skipped and why, and what only the game can show (Zach's in-game list).
