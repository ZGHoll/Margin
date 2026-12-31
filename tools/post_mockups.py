#!/usr/bin/env python3
"""Mockups into Discord's #mockups, each with a note (Zach, 12/27/2026: "post mockups as they are created, with notes"; a
channel of their own, private like #general-testing, 12/30/2026). On this PC:

    python3 tools/post_mockups.py <folder>

The folder has the pictures and a posts.json: [{"title": "...", "note": "...", "files": ["a.png"]}, ...], posted in that
order. One made from a suggestion has "from": "<link to the suggestion's message or post>" and gets a button to it (Zach: "link the
suggestion with the mockup"). A test version's zip and its .txt go the same way (under the text, to download), into #general-testing. The bot's token is only on GitHub, and this repository is public, so the pictures travel as a draft release (only
people who can write here see one): this makes it, starts "Post mockups in Discord" (post-mockups.yml), waits, and the draft
is deleted again either way. The same title and note is never posted twice, so a run that broke halfway can run again.
A post with "to": "<Discord username>" goes to that one member as a DM from the bot instead (12/29/2026, Zach: a test zip for a
tester). The name is only in posts.json, so only in the draft: it's never printed, because this repository's logs are public.
With "look": true as well nothing is sent: it says whether that DM is there, since when and with which files.
There: python3 tools/post_mockups.py github <draft>, with DISCORD_BOT_TOKEN and GH_TOKEN.
"""
import json, re, subprocess, sys, tempfile, time, urllib.parse
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import discord_bot as bot

REPO, FLOW = "ZGHoll/Margin", "post-mockups.yml"
MOCKUPS = "mockups"   # Zach, Testers and the bot, like #general-testing
PICTURES, FILES = (".png", ".jpg"), (".zip", ".txt")
MOST = 9_500_000   # bytes in one post (Discord takes 10 MB from a bot)


def read(folder):
    """posts.json, checked: every picture is there and nothing is too big for Discord."""
    folder = Path(folder)
    posts = json.loads((folder / "posts.json").read_text(encoding="utf-8"))
    assert isinstance(posts, list) and posts, "posts.json has no posts"
    for p in posts:
        assert p.get("title") and p.get("note") and p.get("files"), "a post needs a title, a note and files"
        assert "look" not in p or "to" in p, "\"look\" is for a DM"
        assert "from" not in p or re.fullmatch(rf"https://discord\.com/channels/{bot.GUILD}/\d+(/\d+)?", str(p["from"])), "\"from\" is a link to a message or post in the Margin server"
        assert "to" not in p or re.fullmatch(r"[a-z0-9_.]{2,32}", str(p["to"])), "\"to\" is a Discord username (small letters, numbers, _ and .)"
        assert len(p["title"]) + len(p["note"]) < 3500 and len(p["files"]) <= 10, f"too long, or over 10 pictures: {p['title']}"
        for f in p["files"]:
            assert f == Path(f).name and Path(f).suffix.lower() in PICTURES + FILES, f"not a picture, zip or text beside posts.json: {f}"
            assert re.fullmatch(r"[\w.-]+", f), f"letters, numbers, . - and _ only in the name (Discord changes the rest): {f}"
            assert (folder / f).is_file(), f"no such file: {f}"
        assert sum((folder / f).stat().st_size for f in p["files"]) < MOST, f"over 10 MB together: {p['title']}"
    return posts


def room(post):
    """The channel it goes to: a test version to try in #general-testing, everything else is a mockup."""
    return bot.TESTING if any(f.lower().endswith(".zip") for f in post["files"]) else MOCKUPS


def text(post):
    return f"### {post['title']}\n{post['note']}"


def message(post):
    shown = [f for f in post["files"] if Path(f).suffix.lower() in PICTURES]
    inside = [{"type": 10, "content": text(post)}]
    if shown:
        inside.append({"type": 12, "items": [{"media": {"url": "attachment://" + f}, "description": post["title"][:200]} for f in shown]})
    inside += [{"type": 13, "file": {"url": "attachment://" + f}} for f in post["files"] if f not in shown]
    if post.get("from"):
        inside.append({"type": 1, "components": [{"type": 2, "style": 5, "label": "See the suggestion", "url": post["from"]}]})
    return {"flags": 1 << 15, "allowed_mentions": {"parse": []}, "components": [{"type": 17, "accent_color": bot.GOLD, "components": inside}]}


def texts(m):
    """Every text in one of the bot's messages."""
    out = []
    def walk(c):
        if c.get("type") == 10:
            out.append(c.get("content", ""))
        for x in c.get("components", []):
            walk(x)
    walk(m)
    return out


def direct(name):
    """The bot's DM with one member of the server, by username. Whatever goes wrong, the name stays out of the log."""
    found = bot.discord("GET", f"/guilds/{bot.GUILD}/members/search?limit=100&query=" + urllib.parse.quote(name))
    ids = [m["user"]["id"] for m in found or [] if m["user"].get("username") == name and not m["user"].get("bot")]
    if len(ids) != 1:
        sys.exit("ERROR: nobody in the server has exactly that username")
    return bot.discord("POST", "/users/@me/channels", {"recipient_id": ids[0]})["id"]


def quietly(step):
    """Runs a step of a DM. Discord's refusals name addresses and people: only their numbers are shown."""
    try:
        return step()
    except SystemExit as e:
        said = str(e.code)
        codes = re.findall(r"HTTP \d+", said) + re.findall(r'"code": ?\d+', said)
        sys.exit("ERROR: the DM wasn't sent" + (": " + ", ".join(codes) if codes else ": " + said[7:] if said.startswith("ERROR: nobody") else ""))


def look(p, me):
    """Is this DM there? Only reads."""
    where = quietly(lambda: direct(p["to"]))
    mine = [m for m in quietly(lambda: bot.discord("GET", f"/channels/{where}/messages?limit=100")) if m["author"]["id"] == me]
    m = next((m for m in mine if text(p).strip() in {t.strip() for t in texts(m)}), None)
    if not m:
        return f"DM: not there ({len(mine)} other messages from the bot)"
    return f"DM: it's there, sent {m['timestamp'][:16].replace('T', ' ')} UTC, with " + (", ".join(f for f in p["files"] if f in json.dumps(m)) or "no files")


def post(folder):
    posts, me = read(folder), bot.discord("GET", "/users/@me")["id"]
    for p in posts:
        if p.get("look"):
            print(look(p, me))
    posts = [p for p in posts if not p.get("look")]
    if not posts:
        return
    rooms, done, dms = {}, {}, 0
    for p in posts:
        to = p.get("to")
        run = quietly if to else lambda step: step()
        place = to or "#" + room(p)
        if place not in rooms:
            where = run(lambda: direct(to)) if to else bot.channel(room(p))
            old = run(lambda: bot.discord("GET", f"/channels/{where}/messages?limit=100"))
            rooms[place] = where, {t.strip() for m in old if m["author"]["id"] == me for t in texts(m)}
        where, there = rooms[place]
        if text(p).strip() in there:
            continue
        run(lambda: bot.upload(where, message(p), {f: (Path(folder) / f).read_bytes() for f in p["files"]}))
        if to:
            dms += 1
        else:
            done[place] = done.get(place, 0) + 1
        time.sleep(1)
    channel = [p for p in posts if not p.get("to")]
    for place in dict.fromkeys("#" + room(p) for p in channel):
        n = sum("#" + room(p) == place for p in channel)
        print(f"{place}: {done.get(place, 0)} posted, {n - done.get(place, 0)} already there")
    if len(channel) < len(posts):
        print(f"DM: {dms} sent, {len(posts) - len(channel) - dms} already there")


def gh(*args, check=True):
    r = subprocess.run(["gh", *args, "-R", REPO], capture_output=True, text=True, encoding="utf-8")
    if check and r.returncode:
        sys.exit(f"ERROR: gh {args[0]} {args[1]}: {r.stderr.strip()[:400]}")
    return r.stdout.strip()


def send(folder):
    posts = read(folder)
    files = sorted({f for p in posts for f in p["files"]})
    draft = "mockups-" + time.strftime("%Y%m%d-%H%M%S")
    gh("release", "create", draft, "--draft", "--title", draft, "--notes", "Pictures on their way to Discord.", str(Path(folder) / "posts.json"), *[str(Path(folder) / f) for f in files])
    try:
        gh("workflow", "run", FLOW, "--ref", "main", "-f", "draft=" + draft)
        run = None
        for _ in range(60):   # (about 5 minutes)
            time.sleep(5)
            runs = json.loads(gh("run", "list", "--workflow", FLOW, "-L", "5", "--json", "databaseId,status,conclusion,displayTitle"))
            run = next((r for r in runs if draft in r["displayTitle"]), None)
            if run and run["status"] == "completed":
                break
        if not run or run["status"] != "completed":
            sys.exit("ERROR: the run isn't done after 5 minutes: look at it before trying again")
        log = gh("run", "view", str(run["databaseId"]), "--log", check=False)
        print("\n".join(l.split("Z ", 1)[-1] for l in log.splitlines() if "ERROR" in l or f"#{bot.TESTING}:" in l or f"#{MOCKUPS}:" in l or "DM: " in l) or run["conclusion"])
        if run["conclusion"] != "success":
            sys.exit(1)
    finally:
        gh("release", "delete", draft, "--yes", check=False)


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "github":
        if not bot.TOKEN:
            sys.exit("ERROR: DISCORD_BOT_TOKEN isn't set")
        with tempfile.TemporaryDirectory() as d:
            gh("release", "download", sys.argv[2], "-D", d)
            post(d)
    elif len(sys.argv) == 2:
        send(sys.argv[1])
    else:
        sys.exit(__doc__)
