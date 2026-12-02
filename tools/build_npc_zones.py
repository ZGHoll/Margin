"""One-time helper: builds npc_zones.json (NPC id -> zone name) for the trainers and
vendors in LibProfessionDB. Zone names come from QuestieDB's NPC data (see THIRD_PARTY_NOTICES.md).
Usage: python build_npc_zones.py PATH_TO_QuestieDB PATH_TO_ProfessionDB_core"""
import re, json, sys, pathlib
qdb = pathlib.Path(sys.argv[1]); core = pathlib.Path(sys.argv[2])
def nice(n): return re.sub(r" (Of|The|And)\b", lambda x: x.group(0).lower(), n.replace("_", " ").title())
zn = {int(m.group(2)): nice(m.group(1))
      for m in re.finditer(r"^\s*([A-Z0-9_]+)\s*=\s*(\d+),", (qdb/"src/corrections/enum/zones.lua").read_text(), re.M)}
src = (core/"Sources.lua").read_text()
ids = set()
for m in re.finditer(r"\b[tvd]=\{([\d,]*)\}", src): ids |= {int(x) for x in m.group(1).split(",") if x}
ids |= {int(x) for x in re.findall(r"\[(\d+)\]=\{\{", (core/"VendorSources.lua").read_text())}
out = {}
for l in open(qdb/"data/Forever/foreverNpcDB.lua", encoding="utf8", errors="replace"):
    m = re.match(r"\[(\d+)\] = \{'", l)
    if not m or int(m.group(1)) not in ids: continue
    zs = [int(z) for z in re.findall(r"\[(\d+)\]=\{\{", l)]
    if zs and zs[0] in zn: out[int(m.group(1))] = zn[zs[0]]
json.dump(out, open("npc_zones.json", "w"), separators=(",", ":"), sort_keys=True)
print(len(out), "of", len(ids), "NPCs have a zone")
