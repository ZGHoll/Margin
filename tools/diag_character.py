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
    # a name that can't exist: is "not found" told apart from "not allowed"?
    print("made-up name:", get(tok, "/profile/wow/character/zzqxv-zzqxv", ns)[0])


if __name__ == "__main__":
    main()
