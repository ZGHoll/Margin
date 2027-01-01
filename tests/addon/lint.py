#!/usr/bin/env python3
"""A code check for the Margin Tools addon (12/18/2026). Run by tests/run.py.

Catches what the tests can miss: a misspelled game function or widget method only fails in the game, on the one
path that calls it. Every global the addon reads or sets, and every widget method it calls (frame:SetPoint(...)),
must be a name in tests/addon/known_names.txt. A new name fails here until it is added there on purpose, which is
the moment to check it is a real WoW: Forever function.

Three more (12/31/2026, r/wowaddons' rules for a release): Margin sets only the globals in OURS, everything its files
share is in the addon's own table (ns); nothing outdated is used (outdated_names.txt); and no function passes what the
game's Lua 5.1 allows but this PC's newer Lua doesn't mind (60 values from outside it).

  python3 tests/addon/lint.py            check
  python3 tests/addon/lint.py --update   rewrite known_names.txt from the code (then read the diff!)
"""
import re, shutil, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ADDON = ROOT / "addon" / "MarginScanner"
REALS = ROOT / "addon" / "MarginReals"   # Margin Tools: Undermine Reals, by the same rules
KNOWN = Path(__file__).with_name("known_names.txt")
OLD = Path(__file__).with_name("outdated_names.txt")
SKIP = {"Prices.lua", "PricesEU.lua", "Routes.lua", "Skins.lua", "Accounts.lua"}   # data files: plain globals, moved into Margin's own table by ns.takeIn
OURS = {"MarginScannerDB": "the saved file", "SLASH_MARGINSCANNER1": "/margin", "BINDING_HEADER_MARGINTOOLS": "the game's key bindings page",
        "MarginTools": "the way in for Bindings.xml and other addons", "MarginUI": "for PricesEU.lua while loading; the first file after it takes it away",
        "MarginTools_OnAddonCompartmentClick": "the .toc names it", "MarginTools_OnAddonCompartmentEnter": "the .toc names it",
        "MarginTools_OnAddonCompartmentLeave": "the .toc names it",
        "MarginRealsDB": "Undermine Reals' saved file", "MarginReals_OnAddonCompartmentClick": "its .toc names it"}
MOST = 60   # upvalues a function may have in Lua 5.1
crowded = []
LUAC = shutil.which("luac5.3") or shutil.which("luac") or shutil.which("texluac")


def names():
    reads, writes, methods = {}, {}, {}
    crowded.clear()
    for f in sorted(ADDON.glob("*.lua")) + sorted(REALS.glob("*.lua")):
        if f.name in SKIP:
            continue
        out = subprocess.run([LUAC, "-l", "-p", str(f)], capture_output=True, text=True)
        if out.returncode != 0:
            print(f"lint: {f.name} does not compile: {out.stderr.strip()}")
            sys.exit(1)
        lines = out.stdout.splitlines()
        where = "?"
        for i, line in enumerate(lines):
            m = re.match(r"(?:main|function) <([^>]*)>", line)
            if m:
                where = m.group(1)
            m = re.match(r"\d+\+? params?, \d+ slots?, (\d+) upvalues?", line)
            if m and int(m.group(1)) > MOST:   # (one of them is this Lua's own _ENV)
                crowded.append(f"  {where} uses {m.group(1)} locals from outside it; the game allows {MOST}")
            m = re.search(r'\b(GETTABUP|SETTABUP)\b.*;\s*_ENV\s+"([A-Za-z_][A-Za-z0-9_]*)"', line)
            if m:
                (reads if m.group(1) == "GETTABUP" else writes).setdefault(m.group(2), f.name)
                continue
            # Lua 5.4 (Zach's PC) fetches a name of over 40 letters in three steps; 5.3 (GitHub) in one
            m = re.search(r'\bLOADK\b.*;\s*"([A-Za-z_][A-Za-z0-9_]{40,})"', line)
            if m and i and re.search(r"\bGETUPVAL\b.*;\s*_ENV", lines[i - 1]):
                after = lines[i + 1] if i + 1 < len(lines) else ""
                (reads if re.search(r"\bGETTABLE\b", after) else writes).setdefault(m.group(1), f.name)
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


def line_words(p):
    return [w for line in p.read_text(encoding="utf-8").splitlines() if not line.startswith("#") for w in line.split()]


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
    old = set(line_words(OLD))
    src = {f.name: re.sub(r"--[^\n]*", "", f.read_text(encoding="utf-8")) for a in (ADDON, REALS) for f in a.glob("*.lua") if f.name not in SKIP}
    rules = [f"  {reads[n]} uses {n}, which the game is dropping (outdated_names.txt)" for n in sorted(reads) if n in old]
    rules += [f"  {f} uses {n}, which the game is dropping" for n in sorted(old) if "." in n for f, s in src.items() if re.search(r"\b" + re.escape(n) + r"\b", s)]
    rules += [f"  {writes[n]} makes {n} global: put it in ns, or say in OURS (lint.py) who needs it" for n in sorted(writes) if n not in OURS]
    rules += [f"  {reads[n]} reads {n} as a global: it's in ns" for n in sorted(reads) if re.match(r"Margin(?!Tools[A-Z]|Cultivate)[A-Z]|MARGIN_", n) and n not in OURS]
    rules += crowded
    if rules:
        print("lint: against the addon's rules:")
        print("\n".join(rules))
        return 1
    if bad:
        print("lint: unknown names (a typo, or a new name to add to tests/addon/known_names.txt once checked):")
        print("\n".join(bad))
        return 1
    print(f"lint: {len(reads)} globals read, {len(writes)} set, {len(methods)} methods, all known")
    return 0


if __name__ == "__main__":
    sys.exit(main())
