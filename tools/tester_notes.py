#!/usr/bin/env python3
"""What the Testers wrote in Discord's #general-testing and #mockups, and what anyone posted in #ideas and #bug-reports (Zach, 12/30/2026:
"Do it once a week. Every Monday morning.", then "I think it's reasonable to have the bot able to read the ideas and bug reports threads", then "Yes, include it" to #mockups).

    python3 tools/tester_notes.py <folder> [<message id>]

puts notes.json and the pictures in the folder: every message, only those after the message id when there's one, with the bot's own
posts between them (what they were answering). In the two channels only people with the Testers role; in the forums everyone. A
message from a channel has "channel" (an answer in #mockups is about the mockup above it, or the one it "answers"); one from a forum has "forum", "post" (its id) and "title". **The Monday task runs this. Its own text was written before the forums and
#mockups were added and only names #general-testing: what comes from those goes on the list the same way, by the same rules.** The first reading of
the forums starts at their beginning, whatever message id it gets (BEFORE_FORUMS).

    python3 tools/tester_notes.py idea <folder>      the newest post in #ideas, with its thread
    python3 tools/tester_notes.py thanks <post id>   answers in that post's thread, once (THANKS), only when Zach asks

The bot's token is only on GitHub, and this repository is public. So this makes a key for one run, starts "Testers'
notes" (tester-notes.yml) with its public half, waits, opens what comes back, and the key is gone with this program. The log there has
counts only: no names, no words. Never put the notes, or a tester's name, in this repository.
There: python3 tools/tester_notes.py github, with DISCORD_BOT_TOKEN and LOCK.
NOTICE is what people were told, in #general-testing and both forums (whoever sees #mockups sees #general-testing). If what happens here changes, change it too and post it again:
the workflow's "notice" box (python3 tools/tester_notes.py notice). The same words are never posted twice.
The bot needs "Message Content Intent" on (Discord's developer page > Bot), or every message comes back empty.
"""
import base64, io, json, os, re, secrets, subprocess, sys, tarfile, tempfile, time, urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import discord_bot as bot

REPO, FLOW = "ZGHoll/Margin", "tester-notes.yml"
ROOMS = (bot.TESTING, "mockups")   # private: Zach, Testers and the bot
FORUMS = ("ideas", "bug-reports")
BEFORE_FORUMS = 1588047920534392985   # the last message gone through before they were read too
THANKS = "Idea taken down and logged. Thanks!"   # Zach's words, 12/30/2026
MOST, PICTURE = 5000, 8_000_000   # messages looked through; bytes of one picture
CONTENT = 1 << 18 | 1 << 19       # the app's flags for Message Content Intent


TITLE = "How your feedback gets collected"
NOTICE = """## How your feedback gets collected
Every Monday morning, the Margin bot gathers what **Testers** post in #general-testing and #mockups, and every post in **#ideas** and **#bug-reports** with its replies, words and screenshots, into one list: bugs, changes, ideas, and what's ready to test again. Suln decides what gets built.

**What's collected**
Those four places only, including what's already there. No other channels, and no DMs.

**Where it goes**
Suln's own private list, with your Discord name next to what you reported. It isn't put on the website or in the public code.

**What helps most**
- What you did, what happened, and what you expected
- Your Margin Tools version
- A screenshot

You don't need a special format, just post like you do now.

**Rather not have something on the list?** Delete it before Monday, or tell Suln and it comes off."""


# ---------------------------------------------------------------- on GitHub
def notice():
    """In the testers' channel and as a post in both forums (Zach: "Post it", 12/30/2026). Once per wording: in the channel a new
    one comes first and the old one goes after it; in a forum the bot's own post is changed."""
    said_ = lambda m: said(m).strip()
    post = {"flags": 1 << 15, "components": [{"type": 17, "accent_color": bot.GOLD, "components": [{"type": 10, "content": NOTICE}]}]}
    bot.post_once(bot.TESTING, post, lambda m: said_(m) == NOTICE.strip())
    me, where = get("/users/@me")["id"], bot.channel(bot.TESTING)
    for m in history(where):
        if m["author"]["id"] == me and said_(m).startswith("## " + TITLE) and said_(m) != NOTICE.strip():
            bot.discord("DELETE", f"/channels/{where}/messages/{m['id']}")
            print(f"#{bot.TESTING}: the old wording is gone")
    for name in FORUMS:
        old = next((t for t in forum(name, pinned=True) if t.get("owner_id") == me and t["name"] == TITLE), None)
        if not old:
            bot.discord("POST", f"/channels/{home(name)}/threads", {"name": TITLE, "message": {**post, "allowed_mentions": {"parse": []}}})
            print(f"#{name}: posted")
        elif any(m["id"] == old["id"] and said_(m) != NOTICE.strip() for m in history(old["id"])):
            bot.discord("PATCH", f"/channels/{old['id']}/messages/{old['id']}", post)
            print(f"#{name}: changed")
        else:
            print(f"#{name}: already there, nothing posted")


def get(path):
    """Discord's refusals name addresses and people: only their numbers are shown."""
    try:
        return bot.discord("GET", path)
    except SystemExit as e:
        sys.exit("ERROR: Discord said no: " + (", ".join(re.findall(r"HTTP \d+", str(e.code)) + re.findall(r'"code": ?\d+', str(e.code))) or "no reason"))


def history(where):
    out, before = [], ""
    while len(out) < MOST:
        page = get(f"/channels/{where}/messages?limit=100{before}")
        out += page
        if len(page) < 100:
            break
        before = "&before=" + page[-1]["id"]
    return out   # newest first


def said(m):
    """A bot post's words, wherever they are."""
    def walk(c):
        return ([c.get("content", "")] if c.get("type") == 10 else []) + [t for x in c.get("components", []) for t in walk(x)]
    return " / ".join(t for c in m.get("components", []) for t in walk(c)) or m.get("content", "")


def picture(url):
    ask = urllib.request.Request(url, headers={"User-Agent": "DiscordBot (https://margintools.app, 1)"})
    with urllib.request.urlopen(ask, timeout=30) as r:
        return r.read()


def notes(messages, testers, me, where, fetch=picture):
    """(notes, oldest first, and {file name: picture}). testers: {id: name}. Everybody else's messages are left out."""
    out, files = [], {}
    for m in reversed(messages):
        who = m["author"]["id"]
        if who != me and (who not in testers or m.get("type") not in (0, 19)):   # 0 a message, 19 an answer to one
            continue
        note = {"id": m["id"], "at": m["timestamp"][:16] + " UTC", "link": f"https://discord.com/channels/{bot.GUILD}/{where}/{m['id']}"}
        if who == me:
            out.append({**note, "bot": True, "text": said(m)[:1500]})
            continue
        kept = []
        for i, f in enumerate(m.get("attachments", [])):
            entry = {"name": f["filename"], "bytes": f["size"]}
            if (f.get("content_type") or "").startswith("image/") and f["size"] < PICTURE:
                name = f"{m['id']}-{i}" + (re.fullmatch(r"\.[a-z0-9]{1,5}", Path(f["filename"]).suffix.lower()) or [""])[0]
                try:
                    files[name] = fetch(f["url"])
                    entry["file"] = name
                except OSError:
                    entry["file"] = None   # said, so nobody thinks there was no picture
            kept.append(entry)
        out.append({**note, "who": testers[who], "text": m.get("content", ""), "answers": (m.get("message_reference") or {}).get("message_id"), "files": kept})
    return out, files


def home(name):
    return next((c["id"] for c in get(f"/guilds/{bot.GUILD}/channels") if c["name"] == name and c["type"] == 15), None) or sys.exit(f"ERROR: no #{name} forum")


def forum(name, pinned=False):
    """A forum's posts, the newest first, without the pinned ones (Zach's examples)."""
    where = home(name)
    posts = {t["id"]: t for t in get(f"/guilds/{bot.GUILD}/threads/active")["threads"] + get(f"/channels/{where}/threads/archived/public?limit=100")["threads"]
             if t.get("parent_id") == where and (pinned or not t.get("flags", 0) & 2)}
    return sorted(posts.values(), key=lambda t: -int(t["id"]))


def threads(names, me, newest=False, fetch=None):
    """(notes, pictures) of the forums' posts: what people wrote in them, and what the bot answered. Webhooks are left out."""
    out, files = [], {}
    for name in names:
        for t in [t for t in forum(name) if t["name"] != TITLE or t.get("owner_id") != me][:1 if newest else None]:   # (not the notice)
            talk = [m for m in history(t["id"]) if not m.get("webhook_id")]
            people = {m["author"]["id"]: m["author"].get("global_name") or m["author"]["username"] for m in talk if not m["author"].get("bot") and m["author"]["id"] != me}
            found, theirs = notes(talk, people, me, t["id"], fetch or picture)
            out += [{**n, "forum": name, "post": t["id"], "title": t["name"]} for n in found]
            files.update(theirs)
    return sorted(out, key=lambda n: int(n["id"])), files


def ready():
    if not get("/applications/@me").get("flags", 0) & CONTENT:
        sys.exit("ERROR: Message Content Intent is off for the bot, so Discord hides what people write")
    return get("/users/@me")["id"]


def gather(what):
    """what: testing, idea or everywhere."""
    if what == "idea":
        out, files = threads(("ideas",), ready(), newest=True)
    else:
        out, files = collect()
        if what == "everywhere":
            more, pictures = threads(FORUMS, ready())
            out, files = sorted(out + more, key=lambda n: int(n["id"])), {**files, **pictures}
    if what != "testing":
        print(f"{len({n['post'] for n in out if 'post' in n})} posts from the forums, {len([n for n in out if 'post' in n and not n.get('bot')])} messages in them")
    return out, files


def thanks(post):
    """Only in a post in one of the forums, and never twice in the same one. It tags whoever started the post (Zach, 12/30/2026:
    "Make sure" the one who sent the idea in gets an @), nobody else; an answer without the tag is replaced by one with it."""
    t, homes = get(f"/channels/{post}"), {c["id"] for c in get(f"/guilds/{bot.GUILD}/channels") if c["name"] in FORUMS and c["type"] == 15}
    if t.get("parent_id") not in homes:
        sys.exit("ERROR: that isn't a post in one of the forums")
    me, them = get("/users/@me")["id"], t.get("owner_id") or sys.exit("ERROR: Discord doesn't say who started that post")
    words, mine = f"<@{them}> {THANKS}", [m for m in history(post) if m["author"]["id"] == me]
    if any(m.get("content") == words for m in mine):
        print("Already answered, nothing posted")
        return
    try:
        bot.discord("POST", f"/channels/{post}/messages", {"content": words, "allowed_mentions": {"users": [them]}})
        for m in mine:
            if m.get("content") == THANKS:
                bot.discord("DELETE", f"/channels/{post}/messages/{m['id']}")
    except SystemExit as e:
        sys.exit("ERROR: Discord said no: " + ", ".join(re.findall(r"HTTP \d+", str(e.code)) + re.findall(r'"code": ?\d+', str(e.code))))
    print("Answered in the post")


def collect():
    me = ready()
    role = next((r["id"] for r in get(f"/guilds/{bot.GUILD}/roles") if r["name"] == "Testers"), None) or sys.exit("ERROR: no Testers role")
    rooms, testers = {name: bot.channel(name) for name in ROOMS}, {}
    talk = {name: history(where) for name, where in rooms.items()}
    for who in {m["author"]["id"] for messages in talk.values() for m in messages if not m["author"].get("bot") and not m.get("webhook_id")}:
        try:
            member = bot.discord("GET", f"/guilds/{bot.GUILD}/members/{who}")
        except SystemExit as e:
            if "HTTP 404" in str(e.code):   # left the server
                continue
            sys.exit("ERROR: looking up a member didn't work")
        if role in member["roles"]:
            testers[who] = member.get("nick") or member["user"].get("global_name") or member["user"]["username"]
    out, files = [], {}
    for name, messages in talk.items():
        found, pictures = notes(messages, testers, me, rooms[name])
        out += [{**n, "channel": name} for n in found]
        files.update(pictures)
    out.sort(key=lambda n: int(n["id"]))
    theirs = [n for n in out if not n.get("bot")]
    print(f"{sum(map(len, talk.values()))} messages looked through, {len(theirs)} from {len(testers)} testers, {len(files)} pictures")
    return out, files


def ssl(*args, data=None):
    r = subprocess.run(["openssl", *args], input=data, capture_output=True)
    if r.returncode:
        sys.exit(f"ERROR: openssl {args[0]} didn't work")
    return r.stdout


CIPHER = ["enc", "-aes-256-cbc", "-pbkdf2", "-iter", "200000"]
OAEP = ["-pkeyopt", "rsa_padding_mode:oaep", "-pkeyopt", "rsa_oaep_md:sha256"]


def lock(out, files, public, to):
    """notes.json and the pictures, locked so only the other half of the key opens them."""
    pack = io.BytesIO()
    with tarfile.open(fileobj=pack, mode="w") as t:
        for name, data in {"notes.json": json.dumps(out, ensure_ascii=False, indent=1).encode(), **files}.items():
            info = tarfile.TarInfo(name)
            info.size = len(data)
            t.addfile(info, io.BytesIO(data))
    to = Path(to)
    to.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as d:
        word, pub = Path(d, "word"), Path(d, "pub")
        word.write_text(secrets.token_hex(32))
        pub.write_bytes(public)
        (to / "notes").write_bytes(ssl(*CIPHER, "-salt", "-pass", f"file:{word}", data=pack.getvalue()))
        (to / "word").write_bytes(ssl("pkeyutl", "-encrypt", "-pubin", "-inkey", str(pub), *OAEP, "-in", str(word)))


# ---------------------------------------------------------------- here
def unlock(locked, private, folder):
    locked, folder = Path(locked), Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as d:
        word = Path(d, "word")
        word.write_bytes(ssl("pkeyutl", "-decrypt", "-inkey", str(private), *OAEP, "-in", str(locked / "word")))
        pack = ssl(*CIPHER, "-d", "-pass", f"file:{word}", data=(locked / "notes").read_bytes())
    with tarfile.open(fileobj=io.BytesIO(pack)) as t:
        for m in t.getmembers():
            if m.isfile() and re.fullmatch(r"[\w.-]+", m.name) and not m.name.startswith("."):
                (folder / m.name).write_bytes(t.extractfile(m).read())


def after(folder, last):
    """Leaves only what's newer than the last message already gone through (Discord's ids go up with time)."""
    path = Path(folder, "notes.json")
    out = json.loads(path.read_text(encoding="utf-8"))
    new = [n for n in out if int(n["id"]) > int(last or 0) or "forum" in n and int(last or 0) <= BEFORE_FORUMS]
    path.write_text(json.dumps(new, ensure_ascii=False, indent=1), encoding="utf-8")
    keep = {f.get("file") for n in new for f in n.get("files", [])}
    for f in Path(folder).iterdir():
        if re.match(r"\d+-\d+", f.name) and f.name not in keep:
            f.unlink()
    return new, max((n["id"] for n in out), key=int, default=str(last or 0))


def gh(*args, check=True):
    r = subprocess.run(["gh", *args, "-R", REPO], capture_output=True, text=True, encoding="utf-8")
    if check and r.returncode:
        sys.exit(f"ERROR: gh {args[0]} {args[1]}: {r.stderr.strip()[:400]}")
    return r.stdout.strip()


def wait(name):
    """The run by that name, once it's done; its log."""
    run = None
    for _ in range(60):   # (about 5 minutes)
        time.sleep(5)
        r = subprocess.run(["gh", "api", f"repos/{REPO}/actions/workflows/{FLOW}/runs?per_page=10"], capture_output=True, text=True, encoding="utf-8")
        found = json.loads(r.stdout) if r.returncode == 0 and r.stdout else {}   # (a hiccup: asked again in 5 seconds)
        run = next((r for r in found.get("workflow_runs", []) if name in r["display_title"]), None)
        if run and run["status"] == "completed":
            break
    if not run or run["status"] != "completed":
        sys.exit("ERROR: the run isn't done after 5 minutes: look at it before trying again")
    log = gh("run", "view", str(run["id"]), "--log", check=False)
    if run["conclusion"] != "success":
        sys.exit("\n".join(l.split("Z ", 1)[-1] for l in log.splitlines() if "ERROR" in l) or "ERROR: the run failed")
    return run, log


def answer(post):
    name = "thanks-" + secrets.token_hex(4)
    gh("workflow", "run", FLOW, "--ref", "main", "-f", "run=" + name, "-f", "thanks=" + post)
    _, log = wait(name)
    print("\n".join(l.split("Z ", 1)[-1] for l in log.splitlines() if re.search(r"Z (Answered in|Already answered)", l)) or "It ran, but didn't say what it did: look at the post")


def fetch(folder, last=0, what="everywhere"):
    name = "notes-" + secrets.token_hex(4)
    with tempfile.TemporaryDirectory() as d:
        private = Path(d, "private")
        ssl("genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:3072", "-out", str(private))
        public = ssl("pkey", "-in", str(private), "-pubout")
        gh("workflow", "run", FLOW, "--ref", "main", "-f", "run=" + name, "-f", "lock=" + base64.b64encode(public).decode(), "-f", "what=" + what)
        run, _ = wait(name)
        gh("run", "download", str(run["id"]), "-n", "notes", "-D", str(Path(d, "locked")))
        unlock(Path(d, "locked"), private, folder)
    new, newest = after(folder, last)
    theirs = [n for n in new if not n.get("bot")]
    print(f"{len(theirs)} new, {len([n for n in theirs if 'forum' in n])} of them in #ideas and #bug-reports, in {folder}. Newest message: {newest}")


if __name__ == "__main__":
    args = sys.argv[1:]
    if any(a.startswith("-") for a in args):   # (--help started a real reading, into a folder of that name, 12/30/2026)
        sys.exit(__doc__)
    if args == ["github"]:
        if not bot.TOKEN:
            sys.exit("ERROR: DISCORD_BOT_TOKEN isn't set")
        if os.environ.get("THANKS_IN"):
            thanks(os.environ["THANKS_IN"]) if os.environ["THANKS_IN"].isdigit() else sys.exit("ERROR: a post's id is a number")
        else:
            lock(*gather(os.environ.get("WHAT") or "testing"), base64.b64decode(os.environ["LOCK"]), "locked")
    elif len(args) == 2 and args[0] == "idea":
        fetch(args[1], 0, "idea")
    elif len(args) == 2 and args[0] == "thanks" and args[1].isdigit():
        answer(args[1])
    elif args == ["notice"]:
        notice() if bot.TOKEN else sys.exit("ERROR: DISCORD_BOT_TOKEN isn't set")
    elif len(args) in (1, 2) and (len(args) == 1 or args[1].isdigit()):
        fetch(*args)
    else:
        sys.exit(__doc__)
