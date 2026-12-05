import re, json, sys, pathlib
SRC = pathlib.Path("PATH_TO_UNZIPPED/ProfessionDB/Data/Forever/_core")
NAMES = pathlib.Path("PATH_TO_UNZIPPED/ProfessionDB/Data/Forever/enUS")

def parse_table(s, i):
    """Parse a Lua table starting at s[i]=='{'. Returns (value, next_index)."""
    assert s[i] == "{"
    i += 1
    arr, obj = [], {}
    while True:
        m = re.compile(r"\s*").match(s, i); i = m.end()
        if s[i] == "}": return (obj if obj else arr), i + 1
        key = None
        m = re.compile(r"\[(\d+)\]\s*=\s*").match(s, i)
        m2 = re.compile(r'\["([^"]+)"\]\s*=\s*').match(s, i)
        m3 = re.compile(r'([A-Za-z_]\w*)\s*=\s*').match(s, i)
        if m: key, i = int(m.group(1)), m.end()
        elif m2: key, i = m2.group(1), m2.end()
        elif m3: key, i = m3.group(1), m3.end()
        if s[i] == "{":
            val, i = parse_table(s, i)
        elif s[i] == '"':
            m = re.compile(r'"((?:[^"\\]|\\.)*)"').match(s, i); val, i = m.group(1), m.end()
        else:
            m = re.compile(r"-?\d+(?:\.\d+)?|true|false|nil").match(s, i)
            tok = m.group(0); i = m.end()
            val = True if tok == "true" else False if tok == "false" else None if tok == "nil" else (float(tok) if "." in tok else int(tok))
        if key is None: arr.append(val)
        else: obj[key] = val
        m = re.compile(r"\s*,?").match(s, i); i = m.end()

def load_lua_table(path, call):
    s = path.read_text(encoding="utf-8")
    m = re.search(re.escape(call) + r"\(\{", s)
    table, _ = parse_table(s, m.end() - 1)
    return s, table

_s, SOURCES = load_lua_table(SRC / "Sources.lua", "lib:LoadSources")
SOURCE_BORROWED = set()
for b in re.finditer(r'lib:LoadBorrowed\("sources",\s*"Vanilla",\s*\{([^}]*)\}\)', _s):
    SOURCE_BORROWED |= {int(x) for x in re.findall(r"\d+", b.group(1))}
_s, NPC_NAMES = load_lua_table(SRC / "SourceNames.lua", "lib:LoadSourceNames")
_s, OWN_VENDORS = load_lua_table(SRC / "VendorSources.lua", "lib:LoadSources")
_s, ACQUIRE = load_lua_table(SRC / "AcquireMethods.lua", "lib:LoadAcquireMethods")
MERCHANTS_FAVOR = 3402
try:
    NPC_ZONES = {int(k): v for k, v in json.load(open(pathlib.Path(__file__).with_name("npc_zones.json"))).items()}
except OSError:
    NPC_ZONES = {}

def where(spell):
    """Compact 'where do I get this recipe' record, or None."""
    w = {}
    src = SOURCES.get(spell) or {}
    if src.get("t"):
        w["t"] = src.get("tn") or len(src["t"])
        tz = []
        for n in src["t"]:
            z = NPC_ZONES.get(n)
            if z and z not in tz: tz.append(z)
        if tz: w["tz"] = tz[:3]            # zones where trainers are (up to 3)
        if w["t"] <= 12:   # full list known: name, zone, id of up to 3 trainers
            tl = [[NPC_NAMES[n], NPC_ZONES.get(n, ""), n] for n in src["t"][:3] if n in NPC_NAMES]
            if tl: w["tl"] = tl
    own = OWN_VENDORS.get(spell)
    vendor_ids = list(src.get("v") or [])
    if own:
        for npc in own:
            if npc not in vendor_ids: vendor_ids.append(npc)
    if vendor_ids:
        named = [n for n in vendor_ids if n in NPC_NAMES]
        names = [NPC_NAMES[n] for n in named]
        w["v"] = {"n": names[:3], "c": src.get("vn") or len(vendor_ids)}
        zones = [NPC_ZONES.get(n, "") for n in named[:3]]
        if any(zones): w["v"]["z"] = zones   # zone per named vendor, same order
        w["v"]["i"] = named[:3]              # NPC ids, same order (for Wowhead links)
    if own:
        favor, gold = [], []
        for npc, costs in own.items():
            for c in (costs if isinstance(costs, list) else []):
                if not isinstance(c, dict): continue
                if c.get("c") == MERCHANTS_FAVOR and c.get("n"): favor.append(c["n"])
                elif c.get("g"): gold.append(c["g"])
        if favor: w["f"] = min(favor)      # Merchant's Favor price (lowest)
        if gold: w["g"] = min(gold)        # gold price in copper (lowest)
        w["o"] = 1                         # Forever's own vendor data (Alliance vendors captured so far)
    if src.get("q"): w["q"] = src.get("qn") or len(src["q"])
    if src.get("c"): w["c"] = src.get("cn") or len(src["c"])
    if src.get("d"):
        total = src.get("dn") or len(src["d"])
        w["d"] = total
        if total <= 12:   # full list known: names (and zones) of up to 3 creatures
            dl = []
            for n in src["d"][:3]:
                if n in NPC_NAMES: dl.append([NPC_NAMES[n], NPC_ZONES.get(n, ""), n])
            if dl: w["dl"] = dl
    if ACQUIRE.get(spell) == 1: w["a"] = 1
    if not w: return None
    if spell in SOURCE_BORROWED and not own: w["b"] = 1
    return w

out = {"professions": {}, "source": "LibProfessionDB v1.10.1 (MIT, Copyright (c) 2026 Pimptasty), WoW Forever data"}
stats = {}
for f in sorted(SRC.glob("*.lua")):
    s = f.read_text(encoding="utf-8")
    m = re.search(r"lib:LoadCore\((\d+),\s*\{", s)
    if not m: continue
    pid = int(m.group(1))
    table, _ = parse_table(s, m.end() - 1)
    borrowed = set()
    for b in re.finditer(r'lib:LoadBorrowed\("requiredSkill",\s*"Vanilla",\s*\{([^}]*)\}\)', s):
        borrowed |= {int(x) for x in re.findall(r"\d+", b.group(1))}
    names = {}
    nf = NAMES / f.name
    if nf.exists():
        ns = nf.read_text(encoding="utf-8")
        nm = re.search(r"lib:LoadNames\(\d+,\s*\{", ns)
        if nm:
            nt, _ = parse_table(ns, nm.end() - 1)
            names = {k: v.get("name", "") for k, v in nt.items() if isinstance(v, dict)}
    recs = {}
    for spell, r in table.items():
        if not isinstance(r, dict): continue
        diff = r.get("difficulty") or []
        req = r.get("requiredSkill")
        orange = diff[0] if diff else None
        if req is not None:
            skill, kind = req, ("borrowed" if spell in borrowed else "ok")
        elif orange and orange > 1:
            skill, kind = orange, "approx"
        elif orange == 1:
            skill, kind = None, "none"
        else:
            skill, kind = None, "none"
        # Tiers are unanchored (placeholders) when requirement is absent/borrowed and orange == 1
        recs[spell] = {"n": names.get(spell, ""), "i": r.get("craftedItemId"), "s": skill, "k": kind}
        w = where(spell)
        if w: recs[spell]["w"] = w
    out["professions"][pid] = recs
    stats[pid] = (len(recs), sum(1 for r in recs.values() if r["k"] == "ok"), sum(1 for r in recs.values() if r["k"] == "borrowed"),
                  sum(1 for r in recs.values() if r["k"] == "approx"), sum(1 for r in recs.values() if r["k"] == "none"))
print("profession: total, confirmed, borrowed, approx, none")
for k, v in stats.items(): print(k, v)
json.dump(out, open("data/skill_requirements.json", "w"), separators=(",", ":"))
print(pathlib.Path("data/skill_requirements.json").stat().st_size, "bytes")
