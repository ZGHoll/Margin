#!/usr/bin/env python3
"""Margin's Discord bot, everything around cloudflare/bot.js. Run by GitHub (deploy-bot.yml, release-scanner.yml).

    python3 tools/discord_bot.py setup           put the bot live: the worker, its commands, picture and #welcome button
    python3 tools/discord_bot.py announce addon  post the newest addon version in #updates (once per version)
    python3 tools/discord_bot.py announce app    the same for the Windows app (site/app.json)
    python3 tools/discord_bot.py samples         post the list pictures, drawn from today's data, in #bot-testing
    python3 tools/discord_bot.py show            print what would be sent; needs no token

Needs DISCORD_BOT_TOKEN, and for setup CLOUDFLARE_API_TOKEN and CLOUDFLARE_ACCOUNT_ID. Ids are looked up by name, so
nothing secret is written here. Without a bot token it says so and stops without failing.
"""
import base64, json, os, re, sys, time, urllib.error, urllib.request, uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GUILD = "1585338797430935564"   # Margin's server
WORKER = "margin-bot"
GOLD = 0xD6B26A
BOARDS = "dungeons#d=boards"   # the site's Leaderboards tab
TOKEN = os.environ.get("DISCORD_BOT_TOKEN", "").strip()
# A test run (deploy-bot.yml's "test") can change these for the live bot; the next normal run puts them back.
TEST = json.loads(os.environ.get("BOT_TEST") or "{}")
# The week's dungeon records (weekPost in cloudflare/bot.js): Monday 8 PM Pacific (9 PM in summer), 12 hours before the
# boards start over.
WEEK_CHANNEL = TEST.get("WEEK_CHANNEL", "dungeon-runs")
WEEK_CRON = TEST.get("WEEK_CRON", "0 4 * * TUE")
WAIT_MS = TEST.get("WAIT_MS", 2000)   # an answer slower than this says "thinking" first (Discord gives up at 3000)


ABOUT = ("Free gold-making tools for WoW: Forever.\n\n/price: an item's price at every auction house\n"
         "/best: today's best craft, flip, dungeon and farm route\n\nhttps://margintools.app")


def picture(path):
    return "data:image/png;base64," + base64.b64encode((ROOT / path).read_bytes()).decode()


def commands():
    source = (ROOT / "cloudflare" / "bot.js").read_text(encoding="utf-8")
    choices = [{"name": f"{side} {kind}", "value": number}
               for side, row in re.findall(r'\["(Horde|Alliance|Blackwater)", \[(.+)\]\],', source)
               for kind, number in re.findall(r'\["([^"]+)", (\d+)\]', row)]
    return [
        {"name": "price", "type": 1, "description": "An item's price at every auction house",
         "options": [{"type": 3, "name": "item", "description": "Start typing its name", "required": True, "autocomplete": True}]},
        {"name": "best", "type": 1, "description": "Today's best craft, flip, dungeon and farm route",
         "options": [{"type": 3, "name": "market", "description": "Your auction house", "required": True, "choices": choices}]},
    ]


def addon_post():
    notes = (ROOT / "addon" / "RELEASE_NOTES.md").read_text(encoding="utf-8")
    title, body = re.match(r"\s*## (.+?)\n(.*?)(?=\n## |\Z)", notes, re.S).groups()
    body = re.sub(r"^(New|Changed|Fixed)$", r"**\1**", body.strip(), flags=re.M)
    if len(body) > 3500:
        body = body[:3500].rsplit("\n", 1)[0] + "\n[The rest is on the What's new page](https://margintools.app/whats-new.html)"
    links = ("[CurseForge](https://www.curseforge.com/wow/addons/margintools) · [Wago](https://addons.wago.io/addons/margin-tools)"
             "\nIt can take a few minutes to show up in your addon app.")
    return {"embeds": [{"title": title.strip() + " is out", "color": GOLD, "description": body + "\n\n" + links}]}


def app_post():
    app = json.loads((ROOT / "site" / "app.json").read_text(encoding="utf-8"))
    note = (app.get("note") or "").strip()
    return {"embeds": [{"title": f"Margin for Windows {app['version']} is out", "color": GOLD,
                        "description": (note + "\n\n" if note else "") + "[Download it](https://margintools.app/client)"}]}


def samples():
    """The three list pictures as the bot would send them, from the live site's data, into #bot-testing."""
    import calendar, shutil, tempfile
    import bot_lists
    with tempfile.TemporaryDirectory() as d:
        site = Path(d)
        shutil.copytree(ROOT / "site" / "art", site / "art")
        for name in ("addon-prices.json", "leaderboards.json", "icons.json", "history/names.json"):
            (site / name).parent.mkdir(exist_ok=True)
            with urllib.request.urlopen(urllib.request.Request(f"https://margintools.app/{name}", headers={"User-Agent": "margin-setup"}), timeout=60) as r:
                (site / name).write_bytes(r.read())
        bot_lists.main(site)
        says = json.loads((site / "best" / "lists.json").read_text(encoding="utf-8"))
        at = f"<t:{calendar.timegm(time.strptime(says['updated'], '%Y-%m-%dT%H:%M:%SZ'))}:R>"
        where = channel("bot-testing")
        for title, file, small, label, url in (
                ("/movers", "113-movers.jpg", f"-# Moves bigger than each item's usual day to day · updated {at}", "All prices", "prices"),
                ("/dungeon", "113-dungeons.jpg", f"-# Estimates · updated {at}", "All dungeons", "dungeons"),
                ("Monday night's post", "week.jpg", "-# Every Monday at 8 PM Pacific, in #dungeon-runs", "All leaderboards", BOARDS)):
            if (site / "best" / file).exists():
                upload(where, {"flags": 1 << 15, "allowed_mentions": {"parse": []}, "components": [
                    {"type": 10, "content": f"**{title}**"},
                    {"type": 17, "accent_color": GOLD, "components": [
                        {"type": 12, "items": [{"media": {"url": "attachment://" + file}}]}, {"type": 10, "content": small}]},
                    {"type": 1, "components": [{"type": 2, "style": 5, "label": label, "url": "https://margintools.app/" + url}]}]},
                    file, (site / "best" / file).read_bytes())
                print("#bot-testing:", title)


def upload(where, message, file, data):
    head, raw = parts([('name="payload_json"', "application/json", json.dumps(message).encode()),
                       (f'name="files[0]"; filename="{file}"', "image/jpeg", data)])
    call("POST", f"https://discord.com/api/v10/channels/{where}/messages", raw=raw,
         headers={"Authorization": "Bot " + TOKEN, "User-Agent": "DiscordBot (https://margintools.app, 1)", **head})


def parts(pieces):
    """(name line, kind, bytes) pieces as one form -> ({its header}, its bytes)."""
    edge = uuid.uuid4().hex
    raw = b"".join(f"--{edge}\r\nContent-Disposition: form-data; {n}\r\nContent-Type: {t}\r\n\r\n".encode() + b + b"\r\n" for n, t, b in pieces)
    return {"Content-Type": "multipart/form-data; boundary=" + edge}, raw + f"--{edge}--\r\n".encode()


def welcome_post():
    return {"content": "Using Margin? Press the button and you'll get the Users role.",
            "components": [{"type": 1, "components": [{"type": 2, "style": 2, "label": "Get the Users role", "custom_id": "role:users"}]}]}


def call(method, url, body=None, headers=None, raw=None):
    data = raw if raw is not None else (json.dumps(body).encode() if body is not None else None)
    head = {"Content-Type": "application/json", **(headers or {})}
    for attempt in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, data, head, method=method), timeout=30) as r:
                text = r.read()
                return json.loads(text) if text else None
        except urllib.error.HTTPError as e:
            answer = e.read().decode("utf-8", "replace")[:400]
            if e.code == 429 and attempt < 3:
                time.sleep(min(20, float(e.headers.get("Retry-After") or 2)))
                continue
            sys.exit(f"ERROR: {method} {re.sub(r'accounts/[^/]+', 'accounts/...', url)}: HTTP {e.code} {answer}")


def discord(method, path, body=None):
    return call(method, "https://discord.com/api/v10" + path, body,
                {"Authorization": "Bot " + TOKEN, "User-Agent": "DiscordBot (https://margintools.app, 1)"})


def channel(name):
    found = [c["id"] for c in discord("GET", f"/guilds/{GUILD}/channels") if c["name"] == name and c["type"] in (0, 5)]
    return found[0] if found else sys.exit(f"ERROR: no #{name} channel")


def post_once(name, message, same, limit=100):
    """Posts it unless one of the bot's own messages there already is the same (same(message) says so)."""
    where, me = channel(name), discord("GET", "/users/@me")["id"]
    if any(m["author"]["id"] == me and same(m) for m in discord("GET", f"/channels/{where}/messages?limit={limit}")):
        print(f"#{name}: already there, nothing posted")
        return
    discord("POST", f"/channels/{where}/messages", {"allowed_mentions": {"parse": []}, **message})
    print(f"#{name}: posted")


def announce(what):
    message = addon_post() if what == "addon" else app_post()
    title = message["embeds"][0]["title"]
    post_once("updates", message, lambda m: any(e.get("title") == title for e in m.get("embeds", [])))


def steady(url):
    """Waits (up to 5 minutes) until a new worker address answers everywhere: 10 refusals in a row to unsigned calls."""
    good, until = 0, time.time() + 300
    while good < 10 and time.time() < until:
        try:
            urllib.request.urlopen(urllib.request.Request(url, b"{}", {"User-Agent": "margin-setup"}), timeout=10)
            good = 0
        except urllib.error.HTTPError as e:
            good = good + 1 if e.code == 401 else 0
        except OSError:
            good = 0
        time.sleep(1 if good else 5)
    print("The address answers" if good >= 10 else "::warning::The address isn't steady yet")


def coin_icons(app):
    """Margin's coins as the bot's own emoji (design/bot-emoji), put on it once: {"gold": id, ...}."""
    have = {e["name"]: e["id"] for e in discord("GET", f"/applications/{app}/emojis")["items"]}
    for name in ("gold", "silver", "copper"):
        if name not in have:
            have[name] = discord("POST", f"/applications/{app}/emojis", {"name": name, "image": picture(f"design/bot-emoji/{name}.png")})["id"]
    return {name: have[name] for name in ("gold", "silver", "copper")}


def setup():
    account = os.environ.get("CLOUDFLARE_ACCOUNT_ID", "")
    api = f"https://api.cloudflare.com/client/v4/accounts/{account}/workers"
    auth = {"Authorization": "Bearer " + os.environ.get("CLOUDFLARE_API_TOKEN", "")}
    app = discord("GET", "/applications/@me")
    role = next((r["id"] for r in discord("GET", f"/guilds/{GUILD}/roles") if r["name"] == "Users"), None) or sys.exit("ERROR: no Users role")

    meta = {"main_module": "bot.js", "compatibility_date": "2026-12-01", "bindings": [
        {"type": "plain_text", "name": "PUBLIC_KEY", "text": app["verify_key"]},
        {"type": "plain_text", "name": "GUILD_ID", "text": GUILD},
        {"type": "plain_text", "name": "USERS_ROLE", "text": role},
        {"type": "plain_text", "name": "WEEK_CHANNEL", "text": channel(WEEK_CHANNEL)},
        {"type": "plain_text", "name": "WAIT_MS", "text": str(WAIT_MS)},
        {"type": "plain_text", "name": "COINS", "text": json.dumps(coin_icons(app["id"]))},
        {"type": "secret_text", "name": "BOT_TOKEN", "text": TOKEN}]}
    head, raw = parts([('name="metadata"', "application/json", json.dumps(meta).encode()),
             ('name="bot.js"; filename="bot.js"', "application/javascript+module", (ROOT / "cloudflare" / "bot.js").read_bytes()),
             ('name="./price-table.bin"; filename="./price-table.bin"', "application/octet-stream", (ROOT / "cloudflare" / "price-table.bin").read_bytes())])
    call("PUT", f"{api}/scripts/{WORKER}", raw=raw, headers={**auth, **head})
    call("PUT", f"{api}/scripts/{WORKER}/schedules", [{"cron": WEEK_CRON}], auth)
    print(f"The week's records: #{WEEK_CHANNEL}, {WEEK_CRON}")
    call("POST", f"{api}/scripts/{WORKER}/subdomain", {"enabled": True}, auth)
    url = f"https://{WORKER}.{call('GET', f'{api}/subdomain', headers=auth)['result']['subdomain']}.workers.dev"
    print("Worker:", url)
    discord("PUT", f"/applications/{app['id']}/guilds/{GUILD}/commands", commands())
    print("Commands: " + ", ".join("/" + c["name"] for c in commands()))
    logo, me = picture("site/icon-512.png"), discord("GET", "/users/@me")
    if app.get("description") != ABOUT or not app.get("icon"):
        discord("PATCH", "/applications/@me", {"description": ABOUT, "icon": logo})
    if not me.get("avatar") or not me.get("banner") or os.environ.get("NEW_PICTURES"):   # Discord limits how often they can change
        discord("PATCH", "/users/@me", {"avatar": logo, "banner": picture("design/bot-banner.png")})
        print("Logo and banner: set")
    roles = {r["id"]: r for r in discord("GET", f"/guilds/{GUILD}/roles")}
    top = max((roles[r]["position"] for r in discord("GET", f"/guilds/{GUILD}/members/{me['id']}")["roles"]), default=0)
    if top <= roles[role]["position"]:
        print("::warning::The bot's role must be above Users in Server Settings > Roles, or its button can't give the role.")
    if app.get("interactions_endpoint_url") != url:   # Discord checks the address with signed test calls before taking it
        steady(url)
        discord("PATCH", "/applications/@me", {"interactions_endpoint_url": url})
        print("Discord took the address")
    try:
        post_once("welcome", welcome_post(), lambda m: any(b.get("custom_id") == "role:users" for r in m.get("components", []) for b in r.get("components", [])))
    except SystemExit as e:   # #welcome and #updates are read-only: the bot's role is let in by hand in their settings
        print(f"::warning::The button isn't in #welcome yet: {e}")


if __name__ == "__main__":
    args = sys.argv[1:]
    if args == ["show"]:
        print(json.dumps({"commands": commands(), "addon": addon_post(), "app": app_post(), "welcome": welcome_post()}, indent=1))
    elif args not in (["setup"], ["samples"], ["announce", "addon"], ["announce", "app"]):
        sys.exit(__doc__)
    elif not TOKEN:
        print("::warning::DISCORD_BOT_TOKEN isn't set yet, so the bot was left alone.")
    elif args == ["setup"]:
        setup()
    elif args == ["samples"]:
        samples()
    else:
        announce(args[1])
