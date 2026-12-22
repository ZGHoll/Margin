"""
Turns the map dump in a MarginScanner.lua SavedVariables file (/margin mapdump in game) into routes/zone_grid.json.

  python routes/mapdump_to_grid.py "path/to/MarginScanner.lua"
"""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
TOKEN = re.compile(r'\s*(?:--[^\n]*\n\s*)*(?:(\{)|(\})|(,)|(=)|\[\s*("(?:[^"\\]|\\.)*"|-?[\d.eE+-]+)\s*\]|("(?:[^"\\]|\\.)*")|(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|(true|false|nil)|([A-Za-z_]\w*))')


def parse_table(text, pos):
    """Parses a Lua table constructor starting at text[pos] == '{'. Returns (value, new pos)."""
    assert text[pos] == "{"
    pos += 1
    result, index = {}, 0
    while True:
        m = TOKEN.match(text, pos)
        if not m:
            raise ValueError(f"cannot read the file near position {pos}")
        if m.group(2):
            return result, m.end()
        if m.group(3):
            pos = m.end()
            continue
        key = None
        if m.group(5):
            raw = m.group(5)
            key = json.loads(raw) if raw.startswith('"') else (int(raw) if re.fullmatch(r"-?\d+", raw) else float(raw))
            eq = TOKEN.match(text, m.end())
            pos = eq.end()
            m = TOKEN.match(text, pos)
        if m.group(1):
            value, pos = parse_table(text, m.start(1))
        else:
            pos = m.end()
            if m.group(6):
                value = json.loads(m.group(6))
            elif m.group(7):
                n = m.group(7)
                value = int(n) if re.fullmatch(r"-?\d+", n) else float(n)
            elif m.group(8):
                value = {"true": True, "false": False, "nil": None}[m.group(8)]
            else:
                raise ValueError(f"unexpected {m.group(0)!r}")
        if key is None:
            index += 1
            key = index
        if value is not None:
            result[key] = value


def main(path):
    text = Path(path).read_text(encoding="utf-8", errors="replace")
    start = re.search(r'\["mapdump"\]\s*=\s*\{', text)
    if not start:
        sys.exit("No map dump in that file. In game: /margin mapdump, wait for 'finished', then /reload.")
    dump, _ = parse_table(text, start.end() - 1)
    continents = {}
    for cid, g in dump["grids"].items():
        rows = []
        for i in range(1, dump["size"] + 1):
            line = g["rows"].get(i, "")
            rows.append([[int(a), int(b)] for a, b in (part.split("*") for part in line.split(",") if part)])
        continents[str(cid)] = {"name": g.get("name"), "instance": g["instance"], "ax": g["ax"], "ay": g["ay"],
                                "bx": g["bx"], "by": g["by"], "size": dump["size"], "rows": rows}
    zones = {str(k): v for k, v in dump["zones"].items()}
    # Zones off both continents (cont 0: Zephras Isle) aren't in a dump. Their edges come from the game's own map list
    # (UiMapAssignment), so they're kept from the file as it was.
    old = json.loads((HERE / "zone_grid.json").read_text(encoding="utf-8"))["zones"]
    zones.update({k: v for k, v in old.items() if k not in zones and not v.get("cont")})
    out = {"made": dump.get("made"), "continents": continents, "zones": zones}
    (HERE / "zone_grid.json").write_text(json.dumps(out, separators=(",", ":")), encoding="utf-8")
    print(f"zone_grid.json: {len(zones)} zones on {len(continents)} continents.")


if __name__ == "__main__":
    main(sys.argv[1])
