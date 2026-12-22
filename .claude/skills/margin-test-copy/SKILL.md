---
name: margin-test-copy
description: Put addon changes into Zach's WoW AddOns folder so he can test them in game. Use after changing Margin Tools (MarginScanner) or Cultivate code, or when asked to copy, install or update the test build on this PC.
---

# Copying the addon into the game

Zach's standing OK (12/18/2026): copying addon changes into his AddOns folder for testing needs no permission.
Run the `margin-check` skill first.

1. Know which version he's testing. The script copies the branch that's checked out. If 2.0 (branch
   `addon-2.0`, in `C:\Users\zachd\Margin-2.0`) is installed, copying from `main` takes 2.0 away from him. The script stops when the game folder has code files the
   branch lacks; add `--older-ok` only if he asked to go back.
2. Look first. This changes nothing:

   ```
   python .claude/skills/margin-test-copy/copy_addon.py
   ```

   It lists what would be copied, marks new files, and warns if the CurseForge app is running.
   Files in the list that you didn't change mean the wrong branch or an older install: find out which before going on.
3. Copy, then it checks every file:

   ```
   python .claude/skills/margin-test-copy/copy_addon.py --apply
   ```

   Cultivate: add `--addon MarginCultivate`.
4. Tell Zach what went in, what to look at in game, and the one thing to do: `/reload`, or a full restart of the game
   if there were new files.

`Prices.lua` is never copied (CLAUDE.md); `Routes.lua` is, without asking. If a change can't be tested without a new `Prices.lua`, ask
Zach first. A build with today's prices comes from the "Build test copy" workflow (the `test-build` branch), not from
the repo's own `Prices.lua`.

Files that are installed but no longer in the repo are listed, never deleted: ask about those.
