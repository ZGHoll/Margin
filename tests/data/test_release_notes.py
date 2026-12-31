"""Release notes on CurseForge: each Margin Tools file carries only its own version's notes (the top section of
addon/RELEASE_NOTES.md), not the whole history. Run with: python3 tests/data/test_release_notes.py (from the repo root)."""
import pathlib, sys
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "addon"))
import release

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

sample = "## Margin Tools 2.0\n\n- New thing.\n- Fix.\n\n## Margin Tools 1.9\n\n- Older.\n"
out = release.latest_notes(sample)
check("keeps the newest section", out.startswith("## Margin Tools 2.0") and "- Fix." in out, out)
check("drops older sections", "1.9" not in out and "Older" not in out, out)
real = (ROOT / "addon" / "RELEASE_NOTES.md").read_text(encoding="utf-8")
top = release.latest_notes(real)
check("the real file: exactly one version heading", top.count("\n## ") == 0 and top.startswith("## "), top[:80])
# what's only for testing isn't news for players (Zach, 12/30/2026: the auction house timer was listed as new in 2.0.9)
TESTING = ("ah timer", "/margin lag", "crafts test", "crafts trade", "tracker check", "/margin debug", "mapdump", "/margin perf")
check("nothing that's only for testing", not [t for t in TESTING if t in top], [t for t in TESTING if t in top])

# the bot's post about it, corrected when the notes are (tools/discord_bot.py correct): only its own, only that version's, never a new one
import contextlib, io
sys.path.insert(0, str(ROOT / "tools"))
import discord_bot as bot
now, sent, there = bot.addon_post()["embeds"][0], [], []
for what in (bot.addon_post(), bot.app_post()):
    words = what["embeds"][0]["description"]
    check("a post about a new version links the Windows app and the Discord", bot.CLIENT in words and bot.INVITE in words and len(words) < 4096, words[-300:])
def talk(method, path, body=None):
    if method != "GET":
        sent.append((method, path, body))
    return {"id": "me"} if path == "/users/@me" else there
bot.discord, bot.channel = talk, lambda name: name
def correct(*messages):
    sent.clear(); there[:] = messages
    with contextlib.redirect_stdout(io.StringIO()) as said:
        bot.correct()
    return said.getvalue()
post = lambda who, title, words: {"id": "5", "author": {"id": who}, "embeds": [{"title": title, "description": words}]}
correct(post("me", "Margin Tools 1.0 is out", "old"), post("me", now["title"], "with a line too many"))
check("a post whose notes changed is corrected", [(s[0], s[1]) for s in sent] == [("PATCH", f"/channels/{bot.UPDATES}/messages/5")] and sent[0][2] == {"embeds": [now]}, sent)
correct(post("me", now["title"], now["description"] + "\n"))
check("the same words: left alone", sent == [], sent)
correct(post("someone", now["title"], "theirs"), post("me", "Margin Tools 1.0 is out", "old"))
check("not posted yet, or somebody else's: nothing", sent == [], sent)
correct()
check("an empty channel: nothing", sent == [], sent)
print(f"test_release_notes.py: {'ok' if fails == 0 else str(fails) + ' failed'}")
sys.exit(1 if fails else 0)
