"""Read-only: can the bot read #general-testing? Counts only, because these logs are public."""
import sys, re
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import discord_bot as bot
get = lambda p: bot.discord("GET", p)
def safe(step, what):
    try: return step()
    except SystemExit as e: print(what, "refused:", ", ".join(re.findall(r"HTTP \d+", str(e.code)) + re.findall(r'"code": ?\d+', str(e.code)))); return None
flags = get("/applications/@me").get("flags", 0)
print("message content switch:", bool(flags & (1 << 18 | 1 << 19)), "| member list switch:", bool(flags & (1 << 14 | 1 << 15)))
me = get("/users/@me")["id"]
roles = {r["name"]: r["id"] for r in get(f"/guilds/{bot.GUILD}/roles")}
print("Testers role found:", "Testers" in roles)
where = bot.channel(bot.TESTING)
msgs, before = [], ""
while len(msgs) < 3000:
    page = safe(lambda: get(f"/channels/{where}/messages?limit=100{before}"), "history")
    if not page: break
    msgs += page; before = "&before=" + page[-1]["id"]
    if len(page) < 100: break
print("messages:", len(msgs), "| oldest", msgs[-1]["timestamp"][:10] if msgs else "-", "| newest", msgs[0]["timestamp"][:10] if msgs else "-")
people = {m["author"]["id"] for m in msgs if not m["author"].get("bot")}
testers = set()
for p in people:
    r = safe(lambda: get(f"/guilds/{bot.GUILD}/members/{p}"), "member")
    if r and roles.get("Testers") in r["roles"]: testers.add(p)
print("people who wrote:", len(people), "| with the Testers role:", len(testers))
own = [m for m in msgs if m["type"] in (0, 19) and m["author"]["id"] in testers]
print("testers' messages:", len(own), "| with words the bot can see:", sum(bool(m["content"]) for m in own), "| with pictures or files it can see:", sum(bool(m["attachments"]) for m in own), "| that ping the bot:", sum(any(u["id"] == me for u in m["mentions"]) for m in own))
print("bot's own messages it can read:", sum(bool(m.get("components") or m["content"] or m["embeds"]) for m in msgs if m["author"]["id"] == me))
print("threads started from messages:", sum("thread" in m for m in msgs))
