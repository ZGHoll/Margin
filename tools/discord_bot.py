#!/usr/bin/env python3
"""Margin's Discord bot, everything around cloudflare/bot.js. Run by GitHub (deploy-bot.yml, release-scanner.yml).

    python3 tools/discord_bot.py setup           put the bot live: the worker, its commands, picture and #welcome button
    python3 tools/discord_bot.py announce addon  post the newest addon version in #updates (once per version)
    python3 tools/discord_bot.py announce app    the same for the Windows app (site/app.json)
    python3 tools/discord_bot.py announce commands   the list of commands, with an example of each (once per list)
    python3 tools/discord_bot.py correct         bring the newest addon version's post up to date with its notes; posts nothing new
    python3 tools/discord_bot.py samples         post the list pictures, drawn from today's data, in #general-testing
    python3 tools/discord_bot.py show            print what would be sent; needs no token

Needs DISCORD_BOT_TOKEN, and for setup CLOUDFLARE_API_TOKEN and CLOUDFLARE_ACCOUNT_ID. Ids are looked up by name, so
nothing secret is written here. Without a bot token it says so and stops without failing.
"""
import base64, io, json, os, re, sys, time, urllib.error, urllib.request, uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GUILD = "1585338797430935564"   # Margin's server
WORKER = "margin-bot"
GOLD = 0xD6B26A
PICTURES = "https://margin-bot.margintoolsapp.workers.dev"   # the bot's own address, which draws /price's table
BOARDS = "dungeons#d=boards"   # the site's Leaderboards tab
TOKEN = os.environ.get("DISCORD_BOT_TOKEN", "").strip()
# A test run (deploy-bot.yml's "test") can change these for the live bot; the next normal run puts them back.
TEST = json.loads(os.environ.get("BOT_TEST") or "{}")
UPDATES = TEST.get("UPDATES", "updates")
TESTING = "general-testing"   # Zach, Testers and the bot (#bot-testing until 12/27/2026)
# The week's dungeon records (weekPost in cloudflare/bot.js): Monday 8 PM Pacific (9 PM in summer), 12 hours before the
# boards start over.
WEEK_CHANNEL = TEST.get("WEEK_CHANNEL", "dungeon-runs")
WEEK_CRON = TEST.get("WEEK_CRON", "0 4 * * TUE")
WAIT_MS = TEST.get("WAIT_MS", 2000)   # an answer slower than this says "thinking" first (Discord gives up at 3000)


ABOUT = ("Free gold-making tools for WoW: Forever.\n\n/price: an item's price at every auction house\n"
         "/best: today's best craft, flip, dungeon and farm route\n/movers: the biggest price moves since yesterday\n"
         "/dungeon: the best dungeons for gold per hour\n\nhttps://margintools.app")


def picture(path):
    return "data:image/png;base64," + base64.b64encode((ROOT / path).read_bytes()).decode()


def commands():
    source = (ROOT / "cloudflare" / "bot.js").read_text(encoding="utf-8")
    choices = [{"name": f"{side} {kind}", "value": number}
               for side, row in re.findall(r'\["(Horde|Alliance|Blackwater)", \[(.+)\]\],', source)
               for kind, number in re.findall(r'\["([^"]+)", (\d+)\]', row)]
    yours = [{"type": 3, "name": "market", "description": "Your auction house", "required": True, "choices": choices}]
    return [
        {"name": "price", "type": 1, "description": "An item's price at every auction house",
         "options": [{"type": 3, "name": "item", "description": "Start typing its name", "required": True, "autocomplete": True}]},
        {"name": "best", "type": 1, "description": "Today's best craft, flip, dungeon and farm route", "options": yours},
        {"name": "movers", "type": 1, "description": "The biggest price moves since yesterday", "options": yours},
        {"name": "dungeon", "type": 1, "description": "The best dungeons for gold per hour", "options": yours},
    ]


# Every post about a new version has both (Zach, 12/30/2026: "be sure to put the Discord and desktop client in it")
CLIENT, INVITE = "https://margintools.app/client", "https://margintools.app/discord"


def addon_post():
    notes = (ROOT / "addon" / "RELEASE_NOTES.md").read_text(encoding="utf-8")
    title, body = re.match(r"\s*## (.+?)\n(.*?)(?=\n## |\Z)", notes, re.S).groups()
    body = re.sub(r"^(New|Changed|Fixed)$", r"**\1**", body.strip(), flags=re.M)
    if len(body) > 3500:
        body = body[:3500].rsplit("\n", 1)[0] + "\n[The rest is on the What's new page](https://margintools.app/whats-new.html)"
    links = ("[CurseForge](https://www.curseforge.com/wow/addons/margintools) · [Wago](https://addons.wago.io/addons/margin-tools)"
             f" · [Windows app]({CLIENT}) · [Discord]({INVITE})"
             "\nIt can take a few minutes to show up in your addon app.")
    return {"embeds": [{"title": title.strip() + " is out", "color": GOLD, "description": body + "\n\n" + links}]}


def app_post():
    app = json.loads((ROOT / "site" / "app.json").read_text(encoding="utf-8"))
    note = (app.get("note") or "").strip()
    return {"embeds": [{"title": f"Margin for Windows {app['version']} is out", "color": GOLD,
                        "description": (note + "\n\n" if note else "") + f"[Download it]({CLIENT}) · [Discord]({INVITE})"}]}


def samples():
    """The three list pictures as the bot would send them, from the live site's data, into #general-testing."""
    import calendar, shutil, tempfile
    import bot_lists
    with tempfile.TemporaryDirectory() as d:
        site = Path(d)
        shutil.copytree(ROOT / "site" / "art", site / "art")
        for name in ("addon-prices.json", "leaderboards.json", "icons.json", "history/names.json"):
            (site / name).parent.mkdir(exist_ok=True)
            (site / name).write_bytes(fetch(f"https://margintools.app/{name}"))
        bot_lists.main(site)
        says = json.loads((site / "best" / "lists.json").read_text(encoding="utf-8"))
        at = f"<t:{calendar.timegm(time.strptime(says['updated'], '%Y-%m-%dT%H:%M:%SZ'))}:R>"
        where = channel(TESTING)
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
                    {file: (site / "best" / file).read_bytes()})
                print(f"#{TESTING}:", title)


KINDS = {".png": "image/png", ".jpg": "image/jpeg", ".zip": "application/zip", ".txt": "text/plain; charset=utf-8"}


def upload(where, message, files):
    head, raw = parts([('name="payload_json"', "application/json", json.dumps(message).encode())] +
                      [(f'name="files[{i}]"; filename="{name}"', KINDS.get(name[-4:].lower(), "application/octet-stream"), data) for i, (name, data) in enumerate(files.items())])
    call("POST", f"https://discord.com/api/v10/channels/{where}/messages", raw=raw,
         headers={"Authorization": "Bot " + TOKEN, "User-Agent": "DiscordBot (https://margintools.app, 1)", **head})


def parts(pieces):
    """(name line, kind, bytes) pieces as one form -> ({its header}, its bytes)."""
    edge = uuid.uuid4().hex
    raw = b"".join(f"--{edge}\r\nContent-Disposition: form-data; {n}\r\nContent-Type: {t}\r\n\r\n".encode() + b + b"\r\n" for n, t, b in pieces)
    return {"Content-Type": "multipart/form-data; boundary=" + edge}, raw + f"--{edge}--\r\n".encode()


def commands_post():
    """Every command with what it does, and an example picture of each."""
    lines = "\n".join(f"**/{c['name']}** {c['description']}" for c in commands())
    return {"flags": 1 << 15, "components": [{"type": 17, "accent_color": GOLD, "components": [
        {"type": 10, "content": f"## What the Margin bot can do\n{lines}"},
        {"type": 12, "items": [{"media": {"url": f"attachment://{c['name']}.png"}, "description": c["description"]} for c in commands()]},
        {"type": 10, "content": "-# Type / in any channel you can write in and pick one. Prices are from the hourly update."}]}]}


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


def post_once(name, message, same, limit=100, files=None):
    """Posts it unless one of the bot's own messages there already is the same (same(message) says so). files() -> {name: bytes}."""
    where, me = channel(name), discord("GET", "/users/@me")["id"]
    if any(m["author"]["id"] == me and same(m) for m in discord("GET", f"/channels/{where}/messages?limit={limit}")):
        print(f"#{name}: already there, nothing posted")
        return
    message = {"allowed_mentions": {"parse": []}, **message}
    if files:
        upload(where, message, files())
    else:
        discord("POST", f"/channels/{where}/messages", message)
    print(f"#{name}: posted")


def announce(what):
    if what == "commands":
        listed = lambda m: set(re.findall(r"\*\*/(\w+)\*\*", json.dumps(m.get("components", []))))
        try:
            post_once(UPDATES, commands_post(), lambda m: listed(m) == {c["name"] for c in commands()}, files=examples)
        except OSError as e:   # a picture that isn't there yet: the next run posts it
            print(f"::warning::The list of commands isn't posted yet: {e}")
        return
    message = addon_post() if what == "addon" else app_post()
    title = message["embeds"][0]["title"]
    post_once(UPDATES, message, lambda m: any(e.get("title") == title for e in m.get("embeds", [])))


def correct():
    """The post about the newest addon version, when its notes were corrected after it went up. Never posts anything new."""
    embed, where, me = addon_post()["embeds"][0], channel(UPDATES), discord("GET", "/users/@me")["id"]
    old = next((m for m in discord("GET", f"/channels/{where}/messages?limit=100")
                if m["author"]["id"] == me and any(e.get("title") == embed["title"] for e in m.get("embeds", []))), None)
    if not old or old["embeds"][0].get("description", "").strip() == embed["description"].strip():
        print(f"#{UPDATES}: nothing to correct")
        return
    discord("PATCH", f"/channels/{where}/messages/{old['id']}", {"embeds": [embed]})
    print(f"#{UPDATES}: corrected")


def fetch(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "margin-setup"}), timeout=60) as r:
        return r.read()


def examples():
    """An example of each command, as it looks right now: Black Lotus, and the Horde PvP auction house."""
    return {name: whole(fetch(url)) for name, url in (("price.png", PICTURES + "/price/13468.png"), ("best.png", "https://margintools.app/best/113.jpg"),
            ("movers.png", "https://margintools.app/best/113-movers.jpg"), ("dungeon.png", "https://margintools.app/best/113-dungeons.jpg"))}


def whole(picture):
    """The picture on a 16:9 card in its own background: Discord fills each place of a four-picture post and cuts off the rest."""
    from PIL import Image   # (only this post needs it)
    im = Image.open(io.BytesIO(picture)).convert("RGB")
    w, h = max(im.width, round(im.height * 16 / 9)), max(im.height, round(im.width * 9 / 16))
    card = Image.new("RGB", (w, h), im.getpixel((2, im.height // 2)))
    card.paste(im, ((w - im.width) // 2, (h - im.height) // 2))
    out = io.BytesIO()
    card.save(out, "PNG", optimize=True)
    return out.getvalue()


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
        me = discord("PATCH", "/users/@me", {"avatar": picture("design/bot-logo.png"), "banner": picture("design/bot-banner.png")})
        print("Logo and banner: set")
    print(f"On Discord now: picture {me.get('avatar')}, banner {me.get('banner')}")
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
        print(json.dumps({"commands": commands(), "addon": addon_post(), "app": app_post(), "welcome": welcome_post(), "list": commands_post()}, indent=1))
    elif args not in (["setup"], ["samples"], ["correct"], ["announce", "addon"], ["announce", "app"], ["announce", "commands"]):
        sys.exit(__doc__)
    elif not TOKEN:
        print("::warning::DISCORD_BOT_TOKEN isn't set yet, so the bot was left alone.")
    elif args == ["setup"]:
        setup()
    elif args == ["samples"]:
        samples()
    elif args == ["correct"]:
        correct()
    else:
        announce(args[1])
