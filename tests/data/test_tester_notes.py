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

    # the forums: from their beginning the first time, then like the rest
    mixed = [{"id": str(tn.BEFORE_FORUMS - 5), "text": "an old idea", "forum": "ideas"}, {"id": str(tn.BEFORE_FORUMS - 3), "text": "an old note"}, {"id": str(tn.BEFORE_FORUMS + 9), "text": "a new one"}]
    (d / "out" / "notes.json").write_text(json.dumps(mixed), encoding="utf-8")
    new, newest = tn.after(d / "out", tn.BEFORE_FORUMS)
    check("the first time, older posts in the forums count too", [n["text"] for n in new] == ["an old idea", "a new one"] and newest == str(tn.BEFORE_FORUMS + 9), (new, newest))
    (d / "out" / "notes.json").write_text(json.dumps(mixed), encoding="utf-8")
    check("after that they don't come back", tn.after(d / "out", newest)[0] == [])

# the log is public: counts only
answers = {"/applications/@me": {"flags": 1 << 19}, "/users/@me": {"id": "me"}, f"/guilds/{tn.bot.GUILD}/roles": [{"name": "Testers", "id": "r"}],
           f"/guilds/{tn.bot.GUILD}/channels": [{"name": "general-testing", "id": "55", "type": 0}, {"name": "mockups", "id": "56", "type": 0}], "/channels/55/messages?limit=100": page,
           "/channels/56/messages?limit=100": [],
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
# what testers say about a mockup, in its own channel: the same rules
answers["/channels/56/messages?limit=100"] = [msg(104, "x9", "not a tester"), msg(103, "t1", "I like the first one"), msg(100, "me", "a mockup")]
with contextlib.redirect_stdout(io.StringIO()) as log:
    both, _ = tn.collect()
check("both channels, in order, testers only, and which one", [(n["id"], n["channel"]) for n in both] ==
      [("100", "mockups"), ("101", "general-testing"), ("102", "general-testing"), ("103", "mockups"), ("105", "general-testing")], both)
check("a link to it where it was said", both[3]["link"].endswith("/56/103") and both[3]["who"] == "Tester One" and both[0].get("bot"), both[3])
check("one count for both", "3 from 1 testers" in log.getvalue(), log.getvalue())
answers["/channels/56/messages?limit=100"] = []
# the forums: posts and their threads, not the pinned examples; "idea" is the newest post alone
G = f"/guilds/{tn.bot.GUILD}"
answers[f"{G}/channels"] += [{"name": "ideas", "id": "70", "type": 15}, {"name": "bug-reports", "id": "80", "type": 15}, {"name": "ideas", "id": "71", "type": 0}]
answers[f"{G}/threads/active"] = {"threads": [{"id": "200", "parent_id": "70", "name": "An older idea"}, {"id": "300", "parent_id": "70", "name": "A new idea"},
    {"id": "90", "parent_id": "70", "name": "Example", "flags": 2}, {"id": "301", "parent_id": "55", "name": "elsewhere"}]}
answers["/channels/70/threads/archived/public?limit=100"] = {"threads": []}
answers["/channels/80/threads/archived/public?limit=100"] = {"threads": [{"id": "150", "parent_id": "80", "name": "A bug"}]}
person = lambda id, who, text, **more: {**msg(id, who, text, **more), "author": {"id": who, "username": who + "name", "global_name": "Someone " + who}}
answers["/channels/300/messages?limit=100"] = [person(302, "p2", "me too"), person(300, "p1", "the new idea", attachments=[shot])]
answers["/channels/200/messages?limit=100"] = [person(200, "p1", "the older idea")]
answers["/channels/150/messages?limit=100"] = [person(150, "p3", "the bug")]
log = io.StringIO()
with contextlib.redirect_stdout(log):
    idea, shots = tn.gather("idea")
    every, _ = tn.gather("everywhere")
    only, _ = tn.gather("testing")
check("idea: the newest post, with its thread, oldest first", [(n["id"], n["who"], n["title"], n["post"], n["forum"]) for n in idea] ==
      [("300", "Someone p1", "A new idea", "300", "ideas"), ("302", "Someone p2", "A new idea", "300", "ideas")], idea)
check("idea: its picture too", list(shots) == ["300-0.png"], list(shots))
check("everywhere: the channel and both forums, in order, no pinned example", [n["id"] for n in every] == ["101", "102", "105", "150", "200", "300", "302"], [n["id"] for n in every])
check("testing: the channel alone, as before", [n["id"] for n in only] == ["101", "102", "105"], only)
check("the forums' log has counts only", not any(w in log.getvalue() for w in ("Someone", "idea ", "older", "bug")) and "1 posts from the forums, 2 messages" in log.getvalue(), log.getvalue())
# the answer: in a forum's post, in Zach's words, once
sent = []
def talk(method, path, body=None):
    if method != "GET":
        sent.append((path, body) if method == "POST" else (method, path))
        return {}
    return discord(method, path, body)
tn.bot.discord = talk
answers["/channels/300"], answers["/channels/55"] = {"id": "300", "parent_id": "70", "owner_id": "p1"}, {"id": "55", "parent_id": "9", "owner_id": "p1"}
with contextlib.redirect_stdout(io.StringIO()):
    tn.thanks("300")
tagged = ("/channels/300/messages", {"content": "<@p1> Idea taken down and logged. Thanks!", "allowed_mentions": {"users": ["p1"]}})
check("answers in the post, tagging who started it and nobody else", sent == [tagged], sent)
answers["/channels/300/messages?limit=100"].insert(0, msg(303, "me", "<@p1> " + tn.THANKS))
with contextlib.redirect_stdout(io.StringIO()):
    tn.thanks("300")
check("never twice", len(sent) == 1, sent)
answers["/channels/300/messages?limit=100"][0:1] = [msg(305, "me", "something else"), person(304, "p2", tn.THANKS), msg(303, "me", tn.THANKS)]
with contextlib.redirect_stdout(io.StringIO()):
    tn.thanks("300")
check("one without the tag: a new one first, then only that one goes", sent[1:] == [tagged, ("DELETE", "/channels/300/messages/303")], sent)
del sent[1:]
try:
    tn.thanks("55")
    check("nowhere but in the forums", False)
except SystemExit:
    check("nowhere but in the forums", len(sent) == 1)
# the notice: all three places, once per wording, the old one gone only after the new one is there
sent.clear()
old = msg(50, "me", "", components=[{"type": 17, "components": [{"type": 10, "content": "## How your feedback gets collected\nOld words. No other channels."}]}])
answers["/channels/55/messages?limit=100"] = page + [msg(51, "t1", "## How your feedback gets collected, says a tester"), old]
with contextlib.redirect_stdout(io.StringIO()):
    tn.notice()
check("posted in the channel, then the old one goes, then both forums", [x[0] if x[0] == "DELETE" else x[0] for x in sent] ==
      ["/channels/55/messages", "DELETE", "/channels/70/threads", "/channels/80/threads"] and sent[1] == ("DELETE", "/channels/55/messages/50"), [x[0] for x in sent])
check("a forum's post has the title and the words, and pings nobody", sent[2][1]["name"] == tn.TITLE and sent[2][1]["message"]["components"][0]["components"][0]["content"] == tn.NOTICE
      and sent[2][1]["message"]["allowed_mentions"] == {"parse": []})
box = lambda t: [{"type": 17, "components": [{"type": 10, "content": t}]}]
answers["/channels/55/messages?limit=100"] = [msg(400, "me", "", components=box(tn.NOTICE))] + page
answers[f"{G}/threads/active"]["threads"] += [{"id": "401", "parent_id": "70", "name": tn.TITLE, "owner_id": "me"}, {"id": "402", "parent_id": "80", "name": tn.TITLE, "owner_id": "me", "flags": 2}]
answers["/channels/401/messages?limit=100"] = [msg(401, "me", "", components=box(tn.NOTICE))]
answers["/channels/402/messages?limit=100"] = [msg(402, "me", "", components=box("## How your feedback gets collected\nolder"))]
sent.clear()
with contextlib.redirect_stdout(io.StringIO()):
    tn.notice()
    idea, _ = tn.gather("idea")
check("again: only the forum's older wording is changed", [(x[0], x[1]) for x in sent] == [("PATCH", "/channels/402/messages/402")], sent)
check("the notice isn't an idea", idea[0]["post"] == "300", idea[:1])
check("it says what's collected, and where", all(w in tn.NOTICE for w in ("#general-testing", "#mockups", "four places", "#ideas", "#bug-reports", "no DMs", "before Monday")))
tn.bot.discord = discord
answers["/applications/@me"]["flags"] = 0
try:
    tn.collect()
    check("says when Discord hides the words", False)
except SystemExit as e:
    check("says when Discord hides the words", "Message Content" in str(e.code))
import subprocess, os
with tempfile.TemporaryDirectory() as d:   # no gh to be found there, so a reading that did start couldn't get anywhere
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "tester_notes.py"), "--help"], capture_output=True, text=True, encoding="utf-8", cwd=d, env={k: v for k, v in os.environ.items() if k.upper() != "PATH"})
    check("--help only explains, it doesn't read anything", r.returncode == 1 and "Never put the notes" in r.stderr and not os.listdir(d), r.stderr[-300:])
check("the notice fits a Discord post", len(tn.NOTICE) < 3500)

print(f"{'FAILED' if fails else 'passed'}: testers' notes")
sys.exit(1 if fails else 0)
