"""One-off check (12/20/2026): what does Blizzard's API say about a WoW: Forever character looked up by name?
For the dungeon leaderboards: could one player's upload be filled in with the party's gear, spec, guild and ruleset?
Reads only, writes nothing. The repo and its logs are public, so the name is read from the run's own input and never
printed, and neither are the guild, gear or anything else that says who it is: only which fields exist, how many
entries they have, and the ruleset, faction, class and level."""
import json, os, re, time, urllib.parse
from diag_houses import REGION, get, token

SUBS = ("equipment", "specializations", "encounters", "encounters/dungeons", "encounters/raids", "statistics",
        "mythic-keystone-profile", "professions", "achievements/statistics", "character-media", "status")
SHOW = ("ruleset", "realm", "faction", "character_class", "race", "active_spec")


def plain(v):
    """{"type": "HORDE", "name": "Horde"} -> Horde"""
    if isinstance(v, dict):
        return "/".join(str(v[k]) for k in ("id", "name", "type") if k in v and not isinstance(v[k], dict))
    return v


def fields(v, depth=0):
    """Names of the fields and how many entries a list has. No values."""
    if isinstance(v, dict):
        return {k: fields(x, depth + 1) for k, x in v.items() if k not in ("_links", "key")} if depth < 4 else "{..}"
    if isinstance(v, list):
        return [len(v), fields(v[0], depth + 1)] if v else [0]
    return type(v).__name__


def main():
    with open(os.environ["GITHUB_EVENT_PATH"], encoding="utf-8") as f:
        name = (json.load(f).get("inputs") or {}).get("character") or ""
    slug = re.sub(r"\s+", "-", name.strip().lower())
    assert slug, "no character given"
    base = "/profile/wow/character/" + urllib.parse.quote(slug)
    tok, ns = token(), f"profile-forever-{REGION}"
    st, me, mod = get(tok, base, ns)
    print("summary:", st, "| last changed", mod or "-")
    if me:
        print("  fields:", ", ".join(sorted(me)))
        for k in SHOW:
            print(f"  {k}:", plain(me.get(k)))
        print("  level:", me.get("level"), "| in a guild:", "guild" in me)
        if me.get("last_login_timestamp"):
            print("  hours since last login:", round((time.time() - me["last_login_timestamp"] / 1000) / 3600, 1))
    for sub in SUBS:
        st, body, mod = get(tok, f"{base}/{sub}", ns)
        print(f"{sub}: {st} | last changed {mod or '-'}")
        if body:
            print("  ", json.dumps(fields(body))[:1800])
    # 12/20/2026 (evening): can Blizzard time a dungeon clear without the addon's saved file, as Raider.IO does for
    # keystones? Only names and how long ago a count changed are printed, never counts or exact times.
    st, enc, _ = get(tok, f"{base}/encounters/dungeons", ns)
    print("encounters/dungeons again:", st, "| top-level keys:", sorted(enc) if enc else enc)
    if enc:
        for ex in enc.get("expansions") or []:
            for ins in ex.get("instances") or []:
                for mode in ins.get("modes") or []:
                    times = [e.get("last_kill_timestamp") for e in (mode.get("progress") or {}).get("encounters") or []]
                    times = [t for t in times if t]
                    print("  ", (ins.get("instance") or {}).get("name"), "| bosses with a last kill time:", len(times),
                          "| newest", round((time.time() - max(times) / 1000) / 3600, 1) if times else "-", "h ago")
    st, stats, _ = get(tok, f"{base}/achievements/statistics", ns)
    print("statistics categories:", [c.get("name") for c in (stats or {}).get("categories") or []])

    def walk(cat, path):
        for x in cat.get("statistics") or []:
            ts = x.get("last_updated_timestamp")
            age = round((time.time() - ts / 1000) / 3600, 1) if ts else None
            yield path, x.get("name"), age
        for sub in cat.get("sub_categories") or []:
            yield from walk(sub, path + " > " + str(sub.get("name")))
    rows = [r for c in (stats or {}).get("categories") or [] for r in walk(c, str(c.get("name")))]
    print("statistics in all:", len(rows), "| changed in the last 24 h:", sum(1 for r in rows if r[2] is not None and r[2] < 24))
    for path, name, age in rows:
        if re.search(r"dungeon|raid|kill|boss|instance", path + " " + str(name), re.I):
            print("  ", path, "|", name, "|", "changed %.1f h ago" % age if age is not None else "no time")
    # a name that can't exist: is "not found" told apart from "not allowed"?
    print("made-up name:", get(tok, "/profile/wow/character/zzqxv-zzqxv", ns)[0])


if __name__ == "__main__":
    main()
