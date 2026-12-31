---
name: margin-release
description: Release a new Margin Tools addon code version to CurseForge and Wago. Use only when Zach says to release it ("release it", "ship 1.8.5"), or to prepare a release's version, notes and what's-new entry for his OK.
---

# Releasing Margin Tools

A code release reaches every player and can't be taken back quietly. It needs Zach's clear "release it" for **this**
version, after his in-game test. Getting it ready (steps 1 to 3 below) doesn't; starting the upload does.

Follow "Releasing an addon version" in CLAUDE.md: that list is the one to keep up to date. This skill adds the checks
round it.

## Before

- HANDOFF.md: is anything for this version still waiting on Zach? If so, say so before going on.
- The release builds from `main`. Confirm the code he tested is the code on `main` (compare the files).
- The version in the `.toc`, the top section of `addon/RELEASE_NOTES.md` and `site/whats-new.html` all say the same
  number. Only the top section of the notes is sent.
- Notes are for players: New / Changed / Fixed, what they'll see, no file names, no testers' names, and nothing made
  only for testing (`/margin ah timer`, `/margin lag`, pretend alerts).
- `margin-check` passes with nothing skipped, or the "Tests" workflow is green on that exact commit.

## Upload

Start "Release Margin Scanner" with `dry_run=false`. It needs `gh`, signed in; if this computer doesn't have it, ask
Zach to start it from the repo's Actions tab (dry run unticked), and say so plainly. Never ask for a token in chat.

**One start only.** If a run fails, read its log before starting another: if it has `Uploaded to CurseForge: file id`,
the release is out, and a second run would upload it twice. A Wago failure is a warning, not a reason to run it again.

## After

- Both lines in the log: `Uploaded to CurseForge: file id` and `Uploaded to Wago`.
- Move `addon-live` to the released commit (step 7 in CLAUDE.md). If this is forgotten, the daily price release ships
  the old code.
- Bring HANDOFF.md up to date: released version, what's still waiting.
- Give Zach the Discord post in a code block, with the Windows app and the Discord linked. A tweet only if he asks.
