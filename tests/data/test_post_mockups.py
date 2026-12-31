"""Mockups for Discord (tools/post_mockups.py): checked before they leave, posted once, in order."""
import json, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import post_mockups as pm

fails = 0
def check(what, ok, got=""):
    global fails
    if not ok:
        fails += 1
        print("FAIL:", what, got)

with tempfile.TemporaryDirectory() as d:
    d = Path(d)
    for f in ("a.png", "b.png"):
        (d / f).write_bytes(b"x" * 10)
    def put(posts):
        (d / "posts.json").write_text(json.dumps(posts), encoding="utf-8")
    def refused(posts):
        put(posts)
        try:
            pm.read(d)
        except AssertionError:
            return True
        return False
    one, two = {"title": "One", "note": "First.", "files": ["a.png"]}, {"title": "Two", "note": "Second.", "files": ["b.png", "a.png"]}
    check("no note, no picture, a missing one, a path or another kind of file: refused",
          all(refused([p]) for p in ({**one, "note": ""}, {**one, "files": []}, {**one, "files": ["c.png"]}, {**one, "files": ["../a.png"]}, {**one, "files": ["posts.json"]})) and refused([]))
    (d / "a.png").write_bytes(b"x" * (pm.MOST + 1))
    check("too big for Discord: refused", refused([one]))
    (d / "a.png").write_bytes(b"x")
    put([one, two])
    check("good ones are read", len(pm.read(d)) == 2)
    m = pm.message(two)
    check("nobody is pinged, and every picture is in it", m["allowed_mentions"] == {"parse": []} and [i["media"]["url"] for i in m["components"][0]["components"][1]["items"]] == ["attachment://b.png", "attachment://a.png"])
    (d / "Test 2.zip").write_bytes(b"x")
    check("a name Discord would change (a space): refused", refused([{**one, "files": ["Test 2.zip"]}]))
    (d / "t.zip").write_bytes(b"x"); (d / "t.txt").write_bytes(b"x")
    put([{**one, "files": ["t.zip", "a.png", "t.txt"]}])
    m = pm.message(pm.read(d)[0])["components"][0]["components"]
    check("a zip and its text go under the picture, to download", [c["type"] for c in m] == [10, 12, 13, 13] and m[2]["file"]["url"] == "attachment://t.zip" and len(m[1]["items"]) == 1, m)
    check("sent as what they are", pm.bot.KINDS[".zip"] == "application/zip" and pm.bot.KINDS[".png"] == "image/png")
    put([one, two])
    sent, there = [], []
    pm.bot.channel = lambda name: name
    pm.bot.discord = lambda method, path, body=None: {"id": "me"} if path == "/users/@me" else there
    pm.bot.upload = lambda where, message, files: sent.append((where, pm.texts(message)[0], sorted(files)))
    pm.time.sleep = lambda s: None
    pm.post(d)
    check("both, in order, in #mockups", sent == [("mockups", "### One\nFirst.", ["a.png"]), ("mockups", "### Two\nSecond.", ["a.png", "b.png"])], sent)
    there.append({"author": {"id": "me"}, **pm.message(one)})
    there.append({"author": {"id": "someone"}, **pm.message(two)})
    sent.clear()
    pm.post(d)
    check("run again after it broke halfway: only what's missing", [s[1] for s in sent] == ["### Two\nSecond."], sent)

    # a DM to one member (12/29/2026): never in the channel, never his name in the log
    import contextlib, io
    asked = []
    PEOPLE = [{"user": {"id": "7", "username": "lina_x"}}, {"user": {"id": "8", "username": "lina_xx"}}, {"user": {"id": "9", "username": "lina", "bot": True}}]
    def fake(method, path, body=None):
        asked.append((method, path, body))
        if path == "/users/@me": return {"id": "me"}
        if "/members/search" in path: return PEOPLE
        if path == "/users/@me/channels": return {"id": "dm" + body["recipient_id"]}
        return [{"author": {"id": "me"}, **pm.message(one)}] if path.startswith("/channels/dm7") and again else []
    pm.bot.discord, again = fake, False
    def run():
        sent.clear(); out = io.StringIO()
        with contextlib.redirect_stdout(out):
            try: pm.post(d); code = None
            except SystemExit as e: code = str(e.code)
        return out.getvalue(), code
    put([{**one, "to": "lina_x"}])
    said, code = run()
    check("only to him, by his exact name", sent == [("dm7", "### One\nFirst.", ["a.png"])] and code is None, (sent, code))
    check("his name isn't printed, nor the channel", said == "DM: 1 sent, 0 already there\n", said)
    again = True
    said, code = run()
    check("not twice", sent == [] and said == "DM: 0 sent, 1 already there\n", (sent, said))
    put([{**one, "to": "lina_x", "look": True}])
    keep, pm.bot.discord = pm.bot.discord, lambda *a: [{**m, "timestamp": "2026-12-30T01:45:09.1+00:00"} for m in fake(*a)] if "/messages" in a[1] else fake(*a)
    said, code = run()
    check("only looking: nothing sent, when and what", sent == [] and said == "DM: it's there, sent 2026-12-30 01:45 UTC, with a.png\n", (sent, said, code))
    again = False
    said, code = run()
    check("only looking, and it isn't there: still nothing sent", sent == [] and said == "DM: not there (0 other messages from the bot)\n", (sent, said, code))
    pm.bot.discord = keep
    put([{**one, "to": "lina_x"}, two])
    said, code = run()
    check("one of each: each where it belongs", [s[0] for s in sent] == ["dm7", "mockups"] and "#mockups: 1 posted" in said, (sent, said))
    # a test version goes where versions are tried, a mockup made from a suggestion links to it (12/30/2026)
    put([{**one, "files": ["t.zip", "a.png"]}, two])
    said, code = run()
    check("a zip in #general-testing, a picture in #mockups", [s[0] for s in sent] == ["general-testing", "mockups"] and said == "#general-testing: 1 posted, 0 already there\n#mockups: 1 posted, 0 already there\n", (sent, said))
    link = f"https://discord.com/channels/{pm.bot.GUILD}/123/456"
    put([{**one, "from": link}])
    m = pm.message(pm.read(d)[0])["components"][0]["components"]
    check("a button to the suggestion, under the picture", [c["type"] for c in m] == [10, 12, 1] and m[2]["components"] == [{"type": 2, "style": 5, "label": "See the suggestion", "url": link}], m)
    check("without a suggestion: no button", [c["type"] for c in pm.message(one)["components"][0]["components"]] == [10, 12])
    check("a link to anywhere else: refused", all(refused([{**one, "from": x}]) for x in ("", "https://example.com/1/2", "https://discord.com/channels/1/2/3", link + "?x=1", link + "/")))
    for who in ("nobody_here", "lina"):   # (the second is a bot)
        put([{**one, "to": who}])
        said, code = run()
        check("someone who isn't there: nothing sent, no name", sent == [] and code and "ERROR" in code and who not in (said + code).replace("nobody in", ""), (said, code))
    def closed(where, message, files): sys.exit('ERROR: POST https://discord.com/api/v10/channels/dm7/messages: HTTP 403 {"message": "Cannot send messages to this user lina_x", "code": 50007}')
    keep, pm.bot.upload = pm.bot.upload, closed
    put([{**one, "to": "lina_x"}])
    said, code = run()
    check("his DMs are closed: the numbers, not who", code == 'ERROR: the DM wasn\'t sent: HTTP 403, "code": 50007', code)
    pm.bot.upload = keep
    check("a name that isn't one: refused", refused([{**one, "to": "Lina X"}]) and refused([{**one, "to": ""}]))

print("test_post_mockups: ok" if not fails else f"test_post_mockups: {fails} failed")
sys.exit(1 if fails else 0)
