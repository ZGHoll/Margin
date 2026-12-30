"""Testers' notes (tools/tester_notes.py): only theirs, only locked, nothing twice, nothing private in the log."""
import contextlib, io, json, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import tester_notes as tn

fails = 0
def check(what, ok, got=""):
    global fails
    if not ok:
        fails += 1
        print("FAIL:", what, got)

def msg(id, who, text, **more):
    return {"id": str(id), "type": 0, "author": {"id": who}, "timestamp": "2026-12-28T00:24:11.000+00:00", "content": text, "attachments": [], **more}

shot = {"filename": "../Bad Name.PNG", "size": 10, "url": "good", "content_type": "image/png"}
lost = {"filename": "b.png", "size": 10, "url": "lost", "content_type": "image/png"}
big = {"filename": "c.png", "size": 9_000_000, "url": "good", "content_type": "image/png"}
def fetch(url):
    if url == "lost":
        raise OSError
    return b"picture"
page = [msg(105, "t1", "newest", attachments=[shot, lost, big]), msg(104, "other", "not a tester"), msg(103, "t1", "", type=7),
        msg(102, "me", "", components=[{"type": 17, "components": [{"type": 10, "content": "### A mockup"}]}]), msg(101, "t1", "caf\u00e9 \u201cquote\u201d")]
out, files = tn.notes(page, {"t1": "Tester One"}, "me", "55", fetch)
check("oldest first, the bot's between, nobody else's, no \"joined\" lines", [n["id"] for n in out] == ["101", "102", "105"], out)
check("the bot's words are found", out[1]["text"] == "### A mockup" and out[1]["bot"])
check("a link to the message", out[0]["link"] == f"https://discord.com/channels/{tn.bot.GUILD}/55/101")
check("pictures by the message's id, a lost one said, a big one left", list(files) == ["105-0.png"] and [f.get("file", "-") for f in out[2]["files"]] == ["105-0.png", None, "-"], out[2]["files"])

with tempfile.TemporaryDirectory() as d:
    d = Path(d)
    tn.ssl("genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048", "-out", str(d / "key"))
    tn.lock(out, files, tn.ssl("pkey", "-in", str(d / "key"), "-pubout"), d / "locked")
    raw = b"".join(f.read_bytes() for f in (d / "locked").iterdir())
    check("nothing readable leaves the job", b"Tester One" not in raw and b"newest" not in raw and b"picture" not in raw)
    tn.unlock(d / "locked", d / "key", d / "out")
    check("it opens here, letters and all", json.loads((d / "out" / "notes.json").read_text(encoding="utf-8")) == out and (d / "out" / "105-0.png").read_bytes() == b"picture")
    new, newest = tn.after(d / "out", "101")
    check("only what's newer than last time", [n["id"] for n in new] == ["102", "105"] and newest == "105", (new, newest))
    new, newest = tn.after(d / "out", "105")
    check("nothing new: nothing, the place is kept, no pictures left", new == [] and newest == "105" and not (d / "out" / "105-0.png").exists(), (new, newest))

# the log is public: counts only
answers = {"/applications/@me": {"flags": 1 << 19}, "/users/@me": {"id": "me"}, f"/guilds/{tn.bot.GUILD}/roles": [{"name": "Testers", "id": "r"}],
           f"/guilds/{tn.bot.GUILD}/channels": [{"name": "general-testing", "id": "55", "type": 0}], "/channels/55/messages?limit=100": page,
           f"/guilds/{tn.bot.GUILD}/members/t1": {"roles": ["r"], "nick": "Tester One", "user": {"username": "one"}},
           f"/guilds/{tn.bot.GUILD}/members/me": {"roles": [], "user": {"username": "margin"}}}
def discord(method, path, body=None):
    if path not in answers:
        sys.exit(f"ERROR: GET {path}: HTTP 404 gone")
    return answers[path]
tn.bot.discord, tn.picture = discord, fetch
tn.notes.__defaults__ = (fetch,)
log = io.StringIO()
with contextlib.redirect_stdout(log):
    out, _ = tn.collect()
check("collects, and someone who left the server is no error", len(out) == 3, out)
check("the log has counts only", "Tester" not in log.getvalue() and "newest" not in log.getvalue() and "2 from 1 testers" in log.getvalue(), log.getvalue())
answers["/applications/@me"]["flags"] = 0
try:
    tn.collect()
    check("says when Discord hides the words", False)
except SystemExit as e:
    check("says when Discord hides the words", "Message Content" in str(e.code))
check("the notice fits a Discord post", len(tn.NOTICE) < 3500)

print(f"{'FAILED' if fails else 'passed'}: testers' notes")
sys.exit(1 if fails else 0)
