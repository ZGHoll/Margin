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
    check("both, in order, in #general-testing", sent == [("general-testing", "### One\nFirst.", ["a.png"]), ("general-testing", "### Two\nSecond.", ["a.png", "b.png"])], sent)
    there.append({"author": {"id": "me"}, **pm.message(one)})
    there.append({"author": {"id": "someone"}, **pm.message(two)})
    sent.clear()
    pm.post(d)
    check("run again after it broke halfway: only what's missing", [s[1] for s in sent] == ["### Two\nSecond."], sent)

print("test_post_mockups: ok" if not fails else f"test_post_mockups: {fails} failed")
sys.exit(1 if fails else 0)
