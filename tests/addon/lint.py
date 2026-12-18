#!/usr/bin/env python3
"""A code check for the Margin Tools addon (12/18/2026). Run by tests/addon/run.sh.

Catches what the tests can miss: a misspelled game function or widget method only fails in the game, on the one
path that calls it. Every global the addon reads or sets, and every widget method it calls (frame:SetPoint(...)),
must be a name in tests/addon/known_names.txt. A new name fails here until it is added there on purpose, which is
the moment to check it is a real WoW: Forever function.

  python3 tests/addon/lint.py            check
  python3 tests/addon/lint.py --update   rewrite known_names.txt from the code (then read the diff!)
"""
import re, shutil, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ADDON = ROOT / "addon" / "MarginScanner"
KNOWN = Path(__file__).with_name("known_names.txt")
SKIP = {"Prices.lua", "Routes.lua"}   # data files
LUAC = shutil.which("luac5.3") or shutil.which("luac") or shutil.which("texluac")


def names():
    reads, writes, methods = {}, {}, {}
    for f in sorted(ADDON.glob("*.lua")):
        if f.name in SKIP:
            continue
        out = subprocess.run([LUAC, "-l", "-p", str(f)], capture_output=True, text=True)
        if out.returncode != 0:
            print(f"lint: {f.name} does not compile: {out.stderr.strip()}")
            sys.exit(1)
        for line in out.stdout.splitlines():
            m = re.search(r'\b(GETTABUP|SETTABUP)\b.*;\s*_ENV\s+"([A-Za-z_][A-Za-z0-9_]*)"', line)
            if m:
                (reads if m.group(1) == "GETTABUP" else writes).setdefault(m.group(2), f.name)
        src = re.sub(r"--[^\n]*", "", f.read_text(encoding="utf-8"))
        for m in re.finditer(r":([A-Z][A-Za-z0-9_]*)\s*\(", src):
            methods.setdefault(m.group(1), f.name)
    return reads, writes, methods


def load():
    known = {"read": set(), "write": set(), "method": set()}
    part = None
    for line in KNOWN.read_text(encoding="utf-8").splitlines():
        line = line.split("#")[0].strip()
        if line.startswith("[") and line.endswith("]"):
            part = line[1:-1]
        elif line and part in known:
            known[part].update(line.split())
    return known


def main():
    if not LUAC:
        print("lint: no luac found (install lua5.3); skipped")
        return 0
    reads, writes, methods = names()
    if "--update" in sys.argv:
        def block(title, note, items):
            rows, row = [], ""
            for n in sorted(items):
                if len(row) + len(n) > 110:
                    rows.append(row.rstrip()); row = ""
                row += n + " "
            if row:
                rows.append(row.rstrip())
            return f"# {note}\n[{title}]\n" + "\n".join(rows) + "\n"
        KNOWN.write_text(
            "# Names the Margin Tools addon may use (tests/addon/lint.py). Add a name only after checking it is real.\n\n"
            + block("read", "Globals read: Lua, the game's functions and frames, Margin's own tables.", reads) + "\n"
            + block("write", "Globals set: only Margin's own.", writes) + "\n"
            + block("method", "Widget methods called with a colon (frame:SetPoint).", methods), encoding="utf-8")
        print(f"lint: wrote {KNOWN.name}: {len(reads)} globals read, {len(writes)} set, {len(methods)} methods")
        return 0
    known = load()
    bad = []
    for kind, found, what in (("read", reads, "reads a global"), ("write", writes, "sets a global"),
                              ("method", methods, "calls a method")):
        for n in sorted(found):
            if n not in known[kind]:
                bad.append(f"  {found[n]} {what} not in known_names.txt: {n}")
    if bad:
        print("lint: unknown names (a typo, or a new name to add to tests/addon/known_names.txt once checked):")
        print("\n".join(bad))
        return 1
    print(f"lint: {len(reads)} globals read, {len(writes)} set, {len(methods)} methods, all known")
    return 0


if __name__ == "__main__":
    sys.exit(main())
