#!/usr/bin/env python3
"""What the Testers wrote in Discord's #general-testing (Zach, 12/30/2026: "Do it once a week. Every Monday morning.").

    python3 tools/tester_notes.py <folder> [<message id>]

puts notes.json and the pictures in the folder: every Tester's message, only those after the message id when there's one, with the bot's
own posts between them (what they were answering). Only reads, only that channel, only people with the Testers role.

The bot's token is only on GitHub, and this repository is public. So this makes a key for one run, starts "Testers'
notes" (tester-notes.yml) with its public half, waits, opens what comes back, and the key is gone with this program. The log there has
counts only: no names, no words. Never put the notes, or a tester's name, in this repository.
There: python3 tools/tester_notes.py github, with DISCORD_BOT_TOKEN and LOCK.
NOTICE is what the testers were told, in the channel itself. If what happens here changes, change it too and post it again:
the workflow's "notice" box (python3 tools/tester_notes.py notice). The same words are never posted twice.
The bot needs "Message Content Intent" on (Discord's developer page > Bot), or every message comes back empty.
"""
import base64, io, json, os, re, secrets, subprocess, sys, tarfile, tempfile, time, urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import discord_bot as bot

REPO, FLOW = "ZGHoll/Margin", "tester-notes.yml"
MOST, PICTURE = 5000, 8_000_000   # messages looked through; bytes of one picture
CONTENT = 1 << 18 | 1 << 19       # the app's flags for Message Content Intent


NOTICE = """## How your feedback gets collected
Every Monday morning, the Margin bot gathers what **Testers** have posted in this channel, words and screenshots. Claude, the AI that helps Suln build Margin, reads it, combines repeats, checks each point against the addon and keeps one list: bugs, changes, ideas, and what's ready to test again. Suln decides what gets built.

**What's collected**
Only what people with the Testers role post in this channel, including what's already here. No other channels, and no DMs.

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
    words = lambda m: said(m).strip()
    bot.post_once(bot.TESTING, {"flags": 1 << 15, "components": [{"type": 17, "accent_color": bot.GOLD, "components": [{"type": 10, "content": NOTICE}]}]},
                  lambda m: words(m) == NOTICE.strip())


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


def collect():
    if not get("/applications/@me").get("flags", 0) & CONTENT:
        sys.exit("ERROR: Message Content Intent is off for the bot, so Discord hides what people write")
    me = get("/users/@me")["id"]
    role = next((r["id"] for r in get(f"/guilds/{bot.GUILD}/roles") if r["name"] == "Testers"), None) or sys.exit("ERROR: no Testers role")
    where, testers = bot.channel(bot.TESTING), {}
    messages = history(where)
    for who in {m["author"]["id"] for m in messages if not m["author"].get("bot") and not m.get("webhook_id")}:
        try:
            member = bot.discord("GET", f"/guilds/{bot.GUILD}/members/{who}")
        except SystemExit as e:
            if "HTTP 404" in str(e.code):   # left the server
                continue
            sys.exit("ERROR: looking up a member didn't work")
        if role in member["roles"]:
            testers[who] = member.get("nick") or member["user"].get("global_name") or member["user"]["username"]
    out, files = notes(messages, testers, me, where)
    theirs = [n for n in out if not n.get("bot")]
    print(f"{len(messages)} messages looked through, {len(theirs)} from {len(testers)} testers, {len(files)} pictures")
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
    new = [n for n in out if int(n["id"]) > int(last or 0)]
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


def fetch(folder, last=0):
    run, name = None, "notes-" + secrets.token_hex(4)
    with tempfile.TemporaryDirectory() as d:
        private = Path(d, "private")
        ssl("genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:3072", "-out", str(private))
        public = ssl("pkey", "-in", str(private), "-pubout")
        gh("workflow", "run", FLOW, "--ref", "main", "-f", "run=" + name, "-f", "lock=" + base64.b64encode(public).decode())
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
        gh("run", "download", str(run["id"]), "-n", "notes", "-D", str(Path(d, "locked")))
        unlock(Path(d, "locked"), private, folder)
    new, newest = after(folder, last)
    theirs = [n for n in new if not n.get("bot")]
    print(f"{len(theirs)} new from testers, in {folder}. Newest message in the channel: {newest}")


if __name__ == "__main__":
    args = sys.argv[1:]
    if args == ["github"]:
        if not bot.TOKEN:
            sys.exit("ERROR: DISCORD_BOT_TOKEN isn't set")
        lock(*collect(), base64.b64decode(os.environ["LOCK"]), "locked")
    elif args == ["notice"]:
        notice() if bot.TOKEN else sys.exit("ERROR: DISCORD_BOT_TOKEN isn't set")
    elif len(args) in (1, 2) and (len(args) == 1 or args[1].isdigit()):
        fetch(*args)
    else:
        sys.exit(__doc__)
