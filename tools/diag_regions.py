"""One-off check (12/23/2026): does WoW: Forever have auction houses outside the US, and are they other markets?
Asks Blizzard's API in every region for its rulesets, houses and listings. Reads only. Writes counts, ids and a few
items' prices, never listings, names or keys.   python3 tools/diag_regions.py <out.json>"""
import concurrent.futures as cf, json, pathlib, sys, time, urllib.parse
sys.path.insert(0, str(pathlib.Path(__file__).parent))
import diag_houses as dh

REGIONS = ("us", "eu", "kr", "tw")
ITEMS = {14047: "Runecloth", 13468: "Black Lotus", 12359: "Thorium Bar", 13463: "Dreamfoil", 14344: "Large Brilliant Shard", 2589: "Linen Cloth"}


def ask(tok, region, path, kind="dynamic"):
    ns = f"{kind}-forever-{region}"
    url = f"https://{region}.api.blizzard.com{path}?{urllib.parse.urlencode({'namespace': ns, 'locale': 'en_US'})}"
    for attempt in range(3):
        try:
            req = dh.urllib.request.Request(url, headers={"Authorization": f"Bearer {tok}"})
            with dh.urllib.request.urlopen(req, timeout=90) as r:
                return r.status, json.load(r), r.headers.get("Last-Modified") or ""
        except dh.urllib.error.HTTPError as e:
            if e.code != 429 and e.code < 500:
                return e.code, None, ""
        except Exception:
            pass
        time.sleep(2 * (attempt + 1))
    return 0, None, ""


def cheapest20(rows):
    rows = sorted(rows)
    n = sum(q for _, q in rows)
    want, got, cost = max(1, n * 0.2), 0, 0
    for p, q in rows:
        t = min(q, want - got)
        got, cost = got + t, cost + t * p
        if got >= want:
            break
    return round(cost / got) if got else None


def region(tok, name):
    st, idx, _ = ask(tok, name, "/data/wow/ruleset/index")
    out = {"ruleset_index": st, "rulesets": [{"id": x.get("id"), "name": x.get("name")} for x in ((idx or {}).get("rulesets") or [])], "houses": []}
    st, body, _ = ask(tok, name, "/data/wow/ruleset/1/auctions/")
    out["auction_index"] = st
    ids = {}

    def house(h):
        hid = h.get("id")
        s1, a, lm = ask(tok, name, f"/data/wow/ruleset/1/auctions/{hid}")
        s2, c, lmc = ask(tok, name, f"/data/wow/ruleset/1/auctions/{hid}/commodities")
        a, c = (a or {}).get("auctions") or [], (c or {}).get("auctions") or []
        prices = {}
        for x in c:
            i = (x.get("item") or {}).get("id")
            if i in ITEMS and x.get("unit_price"):
                prices.setdefault(ITEMS[i], []).append((x["unit_price"], x.get("quantity") or 1))
        return hid, {x.get("id") for x in a} | {x.get("id") for x in c}, {
            "id": hid, "name": h.get("name"), "status": [s1, s2], "listings": len(a), "commodities": len(c), "updated": [lm, lmc],
            "copper_each": {k: cheapest20(v) for k, v in prices.items()}}
    with cf.ThreadPoolExecutor(4) as ex:
        for hid, got, row in ex.map(house, (body or {}).get("auctions") or []):
            ids[hid] = got
            out["houses"].append(row)
    return out, ids


def main(out):
    tok, rep, seen = dh.token(), {}, {}
    for name in REGIONS:
        try:
            rep[name], seen[name] = region(tok, name)
        except Exception as e:
            rep[name] = {"error": type(e).__name__ + ": " + str(e)[:160]}
    for name in REGIONS[1:]:   # the same listing id at the same house as the US: one market shown twice, not another
        us = set().union(*seen.get("us", {}).values()) if seen.get("us") else set()
        mine = set().union(*seen.get(name, {}).values()) if seen.get(name) else set()
        rep[name]["listing_ids_shared_with_us"] = [len(us & mine), len(mine)]
    pathlib.Path(out).write_text(json.dumps(rep, indent=1))
    for name, r in rep.items():
        print(name, r.get("ruleset_index"), r.get("auction_index"), r.get("rulesets"), "shared", r.get("listing_ids_shared_with_us"), r.get("error", ""))
        for h in r.get("houses") or []:
            print("  ", h["id"], h["name"], h["status"], h["listings"], h["commodities"], h["updated"][1], h["copper_each"])


if __name__ == "__main__":
    main(sys.argv[1])
