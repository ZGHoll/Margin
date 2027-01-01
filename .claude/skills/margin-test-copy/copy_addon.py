"""Copies changed addon files from this checkout into WoW's AddOns folder. Shows the plan only, unless --apply.

python .claude/skills/margin-test-copy/copy_addon.py [--addon MarginScanner] [--apply]
Never copies Prices.lua (nor PricesEU.lua and Accounts.lua, once they're there), never deletes anything.
"""
import argparse, os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
ADDONS = r"C:\World of Warcraft\_forever_\Interface\AddOns"
NEVER = {"prices.lua"}
TEXT = {".lua", ".toc", ".xml", ".txt", ".md"}


def content(path):
    with open(path, "rb") as f:
        data = f.read()
    # git may check text out with Windows line ends; the builds have plain ones
    return data.replace(b"\r\n", b"\n") if os.path.splitext(path)[1].lower() in TEXT else data


def listing(folder):
    found = {}
    for base, _, names in os.walk(folder):
        for n in names:
            full = os.path.join(base, n)
            found[os.path.relpath(full, folder)] = full
    return found


def out(*cmd):
    try:
        return subprocess.run(cmd, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout.decode("utf-8", "replace").strip()
    except OSError:
        return ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--addon", default="MarginScanner", choices=["MarginScanner", "MarginCultivate", "MarginReals"])
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--older-ok", action="store_true", help="copy even if the game folder has code files this branch lacks")
    args = ap.parse_args()
    src, dst = os.path.join(ROOT, "addon", args.addon), os.path.join(ADDONS, args.addon)
    if not os.path.isdir(src) or not os.path.isdir(ADDONS):
        sys.exit("Folder not found: %s" % (src if not os.path.isdir(src) else ADDONS))

    git = r"C:\Program Files\Git\cmd\git.exe"
    git = git if os.path.exists(git) else "git"
    print("From: branch %s, commit %s" % (out(git, "branch", "--show-current") or "(unknown)", out(git, "rev-parse", "--short", "HEAD") or "(unknown)"))
    print("To:   " + dst)
    if "curseforge" in out("tasklist").lower():
        print("WARNING: the CurseForge app is running; its auto-update can overwrite test files.")

    have, installed = listing(src), listing(dst)
    new, changed = [], []
    for rel, path in sorted(have.items()):
        if os.path.basename(rel).lower() in NEVER:
            continue
        if rel not in installed:
            new.append(rel)
        elif os.path.basename(rel).lower() in ("priceseu.lua", "accounts.lua"):
            continue   # (filled by a release or the Windows app: the repo's are empty)
        elif content(path) != content(installed[rel]):
            changed.append(rel)
    for rel in new:
        print("  new      " + rel)
    for rel in changed:
        print("  changed  " + rel)
    for rel in sorted(set(installed) - set(have)):
        if os.path.basename(rel).lower() not in NEVER:
            print("  only in the game folder (left alone): " + rel)
    if not new and not changed:
        print("Nothing to copy: the game folder already has this code.")
        return
    if not args.apply:
        print("%d new, %d changed. Nothing copied yet (add --apply)." % (len(new), len(changed)))
        return

    ahead = sorted(r for r in set(installed) - set(have)
                   if r.lower().endswith(".lua") and os.path.basename(r).lower() not in NEVER)
    if ahead and not args.older_ok:
        sys.exit("Stopped, nothing copied: the game folder has code this branch lacks (%s), so it's probably a newer "
                 "version. Check out the right branch, or add --older-ok if Zach wants to go back." % ", ".join(ahead))

    for rel in new + changed:
        target = os.path.join(dst, rel)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        with open(target, "wb") as f:
            f.write(content(have[rel]))
    bad = [rel for rel in new + changed if content(have[rel]) != content(os.path.join(dst, rel))]
    if bad:
        sys.exit("These didn't copy right: " + ", ".join(bad))
    print("Copied and checked %d files. In game: %s" % (len(new + changed), "quit WoW completely and reopen it (new files)" if new else "/reload"))


main()
