"""One-off check (12/18/2026): how many auction houses does a WoW: Forever ruleset really have?
Asks Blizzard's API directly (every ruleset number, its auction house list, each house's listings) and looks at
players' uploads (which houses one player's sales came from). Reads only. Writes a JSON report with counts and ids,
never listings, names of characters or keys.   python3 tools/diag_houses.py <cache dir> <out.json>"""
import base64, itertools, json, os, pathlib, sys, time, urllib.error, urllib.parse, urllib.request

REGION = "us"
HOST = f"https://{REGION}.api.blizzard.com"


def token():
    cid, sec = os.environ.get("BLIZZARD_CLIENT_ID", ""), os.environ.get("BLIZZARD_CLIENT_SECRET", "")
    basic = base64.b64encode(f"{cid}:{sec}".encode()).decode()
    req = urllib.request.Request("https://oauth.battle.net/token", data=b"grant_type=client_credentials",
                                 headers={"Authorization": f"Basic {basic}"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)["access_token"]


def get(tok, path, namespace):
    """(status, parsed JSON or None, Last-Modified). Never raises."""
    url = f"{HOST}{path}?{urllib.parse.urlencode({'namespace': namespace, 'locale': 'en_US'})}"
    for attempt in range(3):
        try:
            req = urllib.request.Request(url, headers={"Authorization": f"Bearer {tok}"})
            with urllib.request.urlopen(req, timeout=180) as r:
                return r.status, json.load(r), r.headers.get("Last-Modified") or ""
        except urllib.error.HTTPError as e:
            if e.code == 429 or e.code >= 500:
                time.sleep(4 * (attempt + 1))
                continue
            return e.code, None, ""
        except Exception as e:   # cut-off downloads and the like
            last = type(e).__name__
            time.sleep(4 * (attempt + 1))
    return 0, None, ""


def shape(v, depth=0):
    """The structure of an answer without its bulk: keys, and short values."""
    if isinstance(v, dict):
        return {k: shape(x, depth + 1) for k, x in list(v.items())[:40]}
    if isinstance(v, list):
        return {"_list": len(v), "_first": [shape(x, depth + 1) for x in v[:3]]} if depth < 4 else {"_list": len(v)}
    if isinstance(v, str):
        return v[:160]
    return v


def main(cache, out):
    rep = {"when": int(time.time()), "api": {}, "rulesets": {}, "houses": {}, "overlap": [], "uploads": {}}
    tok = token()
    dyn, sta = f"dynamic-forever-{REGION}", f"static-forever-{REGION}"

    # 1. What rulesets, realms and regions does the API list at all?
    for ns in (dyn, sta):
        for path in ("/data/wow/ruleset/index", "/data/wow/ruleset/", "/data/wow/realm/index", "/data/wow/connected-realm/index",
                     "/data/wow/region/index", "/data/wow/auction-house/index", "/data/wow/ruleset/1"):
            st, body, _ = get(tok, path, ns)
            rep["api"][f"{ns} {path}"] = {"status": st, "body": shape(body) if body is not None else None}
    # the first few connected realms and realms in full shape (do they name a ruleset or an auction house?)
    for key, sub in (("/data/wow/connected-realm/index", "connected_realms"), ("/data/wow/realm/index", "realms")):
        st, body, _ = get(tok, key, dyn)
        for entry in ((body or {}).get(sub) or [])[:6]:
            href = (entry.get("key") or {}).get("href") or entry.get("href") or ""
            path = urllib.parse.urlparse(href).path
            if path:
                st2, b2, _ = get(tok, path, dyn)
                rep["api"][f"{dyn} {path}"] = {"status": st2, "body": shape(b2) if b2 is not None else None}

    # 2. Every ruleset number 0-12: does it exist, and which auction houses does it list?
    ids = {}   # "ruleset:house" -> (set of auction ids, set of commodity auction ids)
    st0, idx0, _ = get(tok, "/data/wow/ruleset/index", dyn)
    listed = sorted({int(x.get("id")) for x in ((idx0 or {}).get("rulesets") or []) if str(x.get("id", "")).isdigit()})
    rep["ruleset_ids_listed"] = listed
    for rs in sorted(set(range(0, 21)) | set(listed)):
        st, body, _ = get(tok, f"/data/wow/ruleset/{rs}/auctions/", dyn)
        st_i, info, _ = get(tok, f"/data/wow/ruleset/{rs}", dyn)
        entry = {"auction_index_status": st, "ruleset_status": st_i, "ruleset_body": shape(info) if info is not None else None,
                 "index_keys": sorted((body or {}).keys()) if isinstance(body, dict) else None, "houses": []}
        for h in ((body or {}).get("auctions") or []):
            hid = h.get("id")
            st_h, hd, lm = get(tok, f"/data/wow/ruleset/{rs}/auctions/{hid}", dyn)
            st_c, cd, lm_c = get(tok, f"/data/wow/ruleset/{rs}/auctions/{hid}/commodities", dyn)
            a = (hd or {}).get("auctions") if isinstance(hd, dict) else None
            c = (cd or {}).get("auctions") if isinstance(cd, dict) else None
            a_ids = {x.get("id") for x in a} if isinstance(a, list) else set()
            c_ids = {x.get("id") for x in c} if isinstance(c, list) else set()
            ids[f"{rs}:{hid}"] = (a_ids, c_ids)
            entry["houses"].append({
                "index_entry": shape(h), "status": st_h, "commodity_status": st_c, "last_modified": lm, "commodity_last_modified": lm_c,
                "listings": len(a_ids), "commodity_listings": len(c_ids),
                "id_min": min(a_ids) if a_ids else None, "id_max": max(a_ids) if a_ids else None,
                "commodity_id_min": min(c_ids) if c_ids else None, "commodity_id_max": max(c_ids) if c_ids else None,
                "house_keys": {k: shape(v) for k, v in hd.items() if k != "auctions"} if isinstance(hd, dict) else None,
                "commodity_keys": {k: shape(v) for k, v in cd.items() if k != "auctions"} if isinstance(cd, dict) else None,
                "first_auction_keys": sorted(a[0].keys()) if isinstance(a, list) and a else None,
            })
        rep["rulesets"][str(rs)] = entry

    # 3. Do any two houses share listings? (the same auction id in two houses would mean they're one market)
    for (k1, (a1, c1)), (k2, (a2, c2)) in itertools.combinations(sorted(ids.items()), 2):
        both_a, both_c = len(a1 & a2), len(c1 & c2)
        if both_a or both_c:
            rep["overlap"].append({"a": k1, "b": k2, "shared_listings": both_a, "shared_commodities": both_c,
                                   "of_a": [len(a1), len(c1)], "of_b": [len(a2), len(c2)]})
    rep["pairs_checked"] = len(ids) * (len(ids) - 1) // 2

    # 4. Players' uploads: which houses did one player's own auction sales come from?
    up = pathlib.Path(cache) / "uploads"
    per_player, seen_keys = {}, {}
    for path in sorted(up.glob("scan_*.json")):
        try:
            scan = json.loads(path.read_text())
        except Exception:
            continue
        who = scan.get("who") or scan.get("key")
        for s in scan.get("sales") or []:
            if isinstance(s, list) and len(s) >= 3:
                per_player.setdefault(who, set()).add(f"{s[1]}:{s[2]}")
        for rf in (scan.get("ah_seen") or {}):
            realm = str(rf).split("|")[0]
            if realm and not realm.startswith("@"):   # a server name where the game gives one; never a character
                seen_keys[realm] = seen_keys.get(realm, 0) + 1
    combos = {}
    for who, hs in per_player.items():
        key = ",".join(sorted(hs))
        combos[key] = combos.get(key, 0) + 1
    # what the hourly update learned earlier, when the game still named servers: server name and faction -> house
    learned = {}
    try:
        for rf, e in (json.loads((pathlib.Path(cache) / "realm_houses.json").read_text()) or {}).items():
            realm, _, faction = str(rf).partition("|")
            if realm and not realm.startswith("@"):
                learned[f"{realm}|{faction}"] = {"house": e.get("house"), "matches": e.get("matches"), "at": e.get("at")}
    except Exception as err:
        learned = {"_error": type(err).__name__}
    rep["uploads"] = {"players_with_sales": len(per_player), "houses_per_player": combos, "realm_names_seen": seen_keys,
                      "server_to_house": learned, "scans": len(list(up.glob("scan_*.json")))}

    pathlib.Path(out).write_text(json.dumps(rep, indent=1, sort_keys=True))
    print(f"rulesets answering: {[k for k, v in rep['rulesets'].items() if v['houses']]}; "
          f"houses: {sorted(ids)}; overlapping pairs: {len(rep['overlap'])}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
