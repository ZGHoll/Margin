"""The site from this folder, at http://localhost:8790, with the prices from the live one (they're not in the repo).

    python3 tools/preview.py [port]

Pages, scripts, styles, fonts and pictures come from site/ as they are here, so a reload shows a change. Everything else
(prices, recipes, history, sales) comes from margintools.app and is kept 15 minutes. The month files (Prices page) are
made here from the live price history the way the hourly update makes them, until the live site has its own."""
import json, os, re, sys, tempfile, threading, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SITE, LIVE, KEEP = os.path.join(ROOT, "site"), "https://margintools.app/", os.path.join(tempfile.gettempdir(), "margin-live")
PAGES = {"", "plan", "crafting", "gathering", "routes", "flips", "dungeons", "raid", "disenchant", "crates", "prices", "addon", "call", "ledger", "tiktok", "youtube", "instagram"}
TYPES = {".json": "application/json", ".js": "text/javascript", ".css": "text/css", ".html": "text/html; charset=utf-8", ".webp": "image/webp",
         ".svg": "image/svg+xml", ".png": "image/png", ".woff2": "font/woff2", ".woff": "font/woff", ".txt": "text/plain", ".ico": "image/x-icon"}
NAV = b'<nav class="to" aria-label="Margin sections"><a href="../plan">Plan</a><a href="../crafting">Crafting</a><a href="../routes">Gathering</a><a href="../prices">Prices</a><a href="../dungeons">Dungeons</a><a href="../raid">Raid</a></nav>'
lock, months = threading.Lock(), {}


def live(name, age=900):
    """A file from the live site, kept for a while: (status, bytes)."""
    path = os.path.join(KEEP, re.sub(r"[^A-Za-z0-9._-]", "_", "p_" + name))
    if os.path.exists(path) and time.time() - os.path.getmtime(path) < age:
        with open(path, "rb") as f:
            return 200, f.read()
    try:
        with urllib.request.urlopen(urllib.request.Request(LIVE + name, headers={"User-Agent": "margin-preview"}), timeout=30) as r:
            body = r.read()
    except urllib.error.HTTPError as e:
        return e.code, b""
    except OSError:
        return 502, b""
    os.makedirs(KEEP, exist_ok=True)
    mine = f"{path}.{os.getpid()}.{threading.get_ident()}"
    with open(mine, "wb") as f:
        f.write(body)
    try:
        os.replace(mine, path)
    except OSError:
        os.remove(mine)
    return 200, body


def month(side, house):
    """site/history/month-1-113.json, made from the live history (256 files, once a day)."""
    with lock:
        if side not in months:
            sys.path.insert(0, ROOT)
            import update_data
            base = "eu/history/" if side else "history/"
            get = lambda n: json.loads(live(base + n, 20 * 3600)[1] or b"{}")
            index = json.loads(live(base + "index.json")[1] or b"{}")
            with ThreadPoolExecutor(12) as pool:
                shards = dict(enumerate(pool.map(lambda n: get(f"{n}.json"), range(index.get("shards", 0)))))
            today = max((v[0] + len(v[1]) - 1 for s in shards.values() for by in s.get("items", {}).values() for v in by.values()), default=0)
            months[side] = (update_data, shards, get("names.json").get("items") or {}, today)
        update_data, shards, names, today = months[side]
        out = update_data.month_rows(shards, names, house, today) if shards else None
    return json.dumps(out, ensure_ascii=False, separators=(",", ":")).encode() if out else None


class Handler(SimpleHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        name = self.path.split("#")[0].split("?")[0].lstrip("/")
        file = os.path.normpath(os.path.join(SITE, "index.html" if name in PAGES else name))
        if not os.path.splitext(name)[1] and name not in PAGES and os.path.isfile(file + ".html"):
            file += ".html"
        m = re.fullmatch(r"(eu/)?history/month-(\d+)-(\d+)\.json", name)
        if m:
            body = month(m[1] or "", f"{m[2]}:{m[3]}")
            return self.send(200 if body else 404, body or b"", ".json")
        if file.startswith(SITE) and os.path.isfile(file):
            with open(file, "rb") as f:
                return self.send(200, f.read(), os.path.splitext(file)[1])
        status, body = live(name)
        if name.startswith("item/") and b"doc.css" not in body:   # (until the live pages are made with the new look)
            body = body.replace(b'<link rel="stylesheet" href="../c.css">', b'<link rel="stylesheet" href="../c.css"><link rel="stylesheet" href="../doc.css">').replace(b'</a><form class="isearch"', b'</a>' + NAV + b'<form class="isearch"')
        self.send(status, body, os.path.splitext(name)[1] or ".html")

    def send(self, status, body, ext):
        self.send_response(status)
        self.send_header("Content-Type", TYPES.get(ext, "application/octet-stream"))
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-cache" if ext in (".html", ".js", ".css", ".json") else "max-age=600")
        self.end_headers()
        try:
            self.wfile.write(body)
        except OSError:
            pass   # the page moved on

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8790
    print(f"http://localhost:{port}", flush=True)
    threading.Thread(target=month, args=("", "1:113"), daemon=True).start()
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
