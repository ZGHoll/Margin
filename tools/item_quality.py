"""Item rarities the in-game scan doesn't have, from the game's own data: writes data/item_quality.json.
12/28/2026: Blizzard's web data answers "not found" for about 3,300 items (everything added by a live update, the raid gear
too), and those showed as common. The game on this PC has them: its item table, plus the live updates it keeps in
Cache/ADB/enUS/DBCache.bin (read only). Run it after a big patch, with the game updated and logged in once:

    python3 tools/item_quality.py <the build's ItemSparse table as csv> [path to DBCache.bin]

Checked against the table and the in-game scan each time: it stops if they disagree."""
import collections, contextlib, csv, io, json, pathlib, struct, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CACHE = "C:/World of Warcraft/_forever_/Cache/ADB/enUS/DBCache.bin"
ITEM_SPARSE = 0x919BE54E   # the table's number in the cache file


def live_updates(raw):
    """{item id: the newest row} from the cache file: a run of 'XFTH' blocks, each one row of one table."""
    at, rows = 44, {}
    while at + 32 <= len(raw) and raw[at:at + 4] == b"XFTH":
        _, push, _, table, item, size = struct.unpack("<iIIIII", raw[at + 4:at + 28])
        if table == ITEM_SPARSE and raw[at + 28] == 1 and size and push >= rows.get(item, (-1,))[0]:
            rows[item] = (push, raw[at + 32:at + 32 + size])
        at += 32 + size
    if at != len(raw):
        raise SystemExit(f"The cache file didn't read to its end ({at} of {len(raw)}): its format has changed.")
    return {item: row for item, (_, row) in rows.items()}, struct.unpack("<I", raw[8:12])[0]


def main(table_csv, cache=CACHE):
    table = {int(r["ID"]): int(r["OverallQualityID"]) for r in csv.DictReader(open(table_csv, encoding="utf-8"))}
    rows, build = live_updates(pathlib.Path(cache).read_bytes())
    both = [(rows[i], q) for i, q in table.items() if i in rows]
    # rarity is one byte near the row's end (the texts, of any length, come first)
    place = max(range(1, 120), key=lambda k: sum(len(d) > k and d[-k] == q for d, q in both))
    right = sum(d[-place] == q for d, q in both)
    if len(both) < 500 or right < len(both) * 0.99:
        raise SystemExit(f"Can't tell where the rarity is ({right} of {len(both)} agree): nothing written.")
    found = dict(table)
    found.update({i: d[-place] for i, d in rows.items()})
    sys.path.insert(0, str(ROOT))
    import update_data
    with contextlib.redirect_stdout(io.StringIO()):
        scan, _ = update_data.load_game_items()
    odd = [i for i, row in scan.items() if int(i) in found and found[int(i)] != row[1]]
    if len(odd) > len(scan) * 0.01:
        raise SystemExit(f"{len(odd)} items disagree with the in-game scan: nothing written.")
    out = collections.defaultdict(list)
    for i, q in sorted(found.items()):
        if 0 <= q <= 5 and (str(i) not in scan or str(i) in odd):
            out[str(q)].append(i)
    (ROOT / "data" / "item_quality.json").write_text(json.dumps({"build": build, "q": out}, separators=(",", ":")) + "\n", encoding="utf-8", newline="\n")
    print(f"Build {build}: {sum(map(len, out.values()))} rarities written ({ {q: len(v) for q, v in out.items()} }); "
          f"{right} of {len(both)} live updates match the table, {len(odd)} differ from the scan.")


if __name__ == "__main__":
    main(*sys.argv[1:3])
