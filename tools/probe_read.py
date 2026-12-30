"""Read-only: the Testers' messages in #general-testing, encrypted before they leave this job (these logs are public)."""
import base64, io, json, os, re, subprocess, sys, tarfile, urllib.request
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import discord_bot as bot
def get(p):
    try: return bot.discord("GET", p)
    except SystemExit as e: sys.exit("refused: " + ", ".join(re.findall(r"HTTP \d+", str(e.code))))
flags = get("/applications/@me").get("flags", 0)
print("message content switch:", bool(flags & (1 << 18 | 1 << 19)))
me = get("/users/@me")["id"]
role = next(r["id"] for r in get(f"/guilds/{bot.GUILD}/roles") if r["name"] == "Testers")
where, msgs, before = bot.channel(bot.TESTING), [], ""
while len(msgs) < 3000:
    page = get(f"/channels/{where}/messages?limit=100{before}")
    msgs += page
    if len(page) < 100: break
    before = "&before=" + page[-1]["id"]
names = {}
for p in {m["author"]["id"] for m in msgs if not m["author"].get("bot")}:
    r = get(f"/guilds/{bot.GUILD}/members/{p}")
    if role in r["roles"]: names[p] = r.get("nick") or r["user"].get("global_name") or r["user"]["username"]
def words(c):
    return ([c["content"]] if c.get("type") == 10 else []) + [t for x in c.get("components", []) for t in words(x)]
out, files = [], {}
for m in reversed(msgs):
    a = m["author"]["id"]
    if a == me:   # the bot's own posts: what a tester was answering
        out.append({"id": m["id"], "at": m["timestamp"][:16], "who": "BOT", "text": " / ".join(t for c in m.get("components", []) for t in words(c))[:700] or m["content"][:700]})
    elif a in names and m["type"] in (0, 19):
        shots = []
        for i, f in enumerate(m["attachments"]):
            shots.append({"name": f["filename"], "type": f.get("content_type"), "size": f["size"]})
            if (f.get("content_type") or "").startswith("image/") and f["size"] < 8_000_000:
                key = f"{m['id']}-{i}{Path(f['filename']).suffix.lower()}"
                try:
                    files[key] = urllib.request.urlopen(urllib.request.Request(f["url"], headers={"User-Agent": "DiscordBot (https://margintools.app, 1)"}), timeout=30).read(); shots[-1]["file"] = key
                except Exception: shots[-1]["file"] = None
        out.append({"id": m["id"], "at": m["timestamp"][:16], "who": names[a], "text": m["content"], "answers": (m.get("message_reference") or {}).get("message_id"),
                    "files": shots, "reactions": [(r["emoji"]["name"], r["count"]) for r in m.get("reactions", [])]})
theirs = [m for m in out if m["who"] != "BOT"]
print("testers' messages:", len(theirs), "| with words:", sum(bool(m["text"]) for m in theirs), "| pictures fetched:", len(files))
def seal(data, to):
    key = os.urandom(32).hex()
    Path("/tmp/k").write_text(key)
    subprocess.run(["openssl", "enc", "-aes-256-cbc", "-pbkdf2", "-salt", "-pass", "file:/tmp/k", "-out", to], input=data, check=True)
    k = subprocess.run(["openssl", "pkeyutl", "-encrypt", "-pubin", "-inkey", "tools/probe_pub.pem", "-pkeyopt", "rsa_padding_mode:oaep", "-in", "/tmp/k"], capture_output=True, check=True).stdout
    return base64.b64encode(k).decode()
text = json.dumps(out, ensure_ascii=False).encode()
k = seal(text, "/tmp/t.enc")
print("KEY1:" + k)
b = base64.b64encode(Path("/tmp/t.enc").read_bytes()).decode()
for i in range(0, len(b), 3000): print("TXT1:" + b[i:i + 3000])
buf = io.BytesIO()
with tarfile.open(fileobj=buf, mode="w") as t:
    for n, d in files.items():
        i = tarfile.TarInfo(n); i.size = len(d); t.addfile(i, io.BytesIO(d))
print("KEY2:" + seal(buf.getvalue(), "notes.enc"))
