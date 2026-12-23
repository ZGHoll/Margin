"""cloudflare/price-table.bin is what tools/price_table.py makes now (a changed look can't be forgotten), and its pieces fit."""
import json, struct, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import price_table as P

have = (ROOT / "cloudflare" / "price-table.bin").read_bytes()
size = struct.unpack("<I", have[:4])[0]
kit = json.loads(have[4:4 + size])
made = P.build()
new = json.loads(made[4:4 + struct.unpack("<I", made[:4])[0]])
bad = []
if kit.get("look") != P.look():
    bad.append("the file is from an older look: run python3 tools/price_table.py")
# the same words come out a dot or two wider or narrower on another machine (GitHub's Linux against Windows)
near = lambda a, b: a is not None and b is not None and abs(a - b) <= 2
off = [k for k in new if k not in ("look", "colours", "parts", "ends") and not near(kit.get(k), new[k])]
off += [k for k in new["parts"] if k not in kit["parts"] or not all(near(a, b) for a, b in zip(kit["parts"][k][1:], new["parts"][k][1:]))]
if off:
    bad.append("sizes don't match what it makes now: " + ", ".join(off))
if sum(w * h for _, w, h in kit["parts"].values()) != len(have) - 4 - size:
    bad.append("the pieces don't add up to the file")
digit, coin = kit["digit"], kit["coin"]
if kit["ends"][0] - 2 * digit < 15 or kit["ends"][1] + 3 + coin > kit["col"] - 15:
    bad.append("two-digit prices don't fit the cheapest price's frame")
if kit["left"] + 3 * kit["col"] > kit["width"] or kit["top"] + 4 * kit["row"] > kit["height"]:
    bad.append("the table is bigger than its picture")
if 26 + 5 * digit + kit["parts"][","][1] + 3 + coin > kit["col"]:
    bad.append("12,345 gold doesn't fit its column")
for b in bad:
    print("FAIL", b)
print(f"{6 - len(bad)} passed, {len(bad)} failed")
sys.exit(1 if bad else 0)
