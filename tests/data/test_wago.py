"""addon/wago.py (12/18/2026): uploads to Wago Addons after release.py, against a stand-in Wago server."""
import json, os, subprocess, sys, tempfile, threading
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
fails = []
def check(name, ok, detail=""):
    if not ok:
        fails.append(name)
        print(f"FAIL: {name} {detail}")

seen = []
class Wago(BaseHTTPRequestHandler):
    status = 201
    plain = False
    def log_message(self, *a): pass
    def do_GET(self):
        seen.append(("GET", self.path, dict(self.headers), b""))
        body = json.dumps({"patches": {"forever": ["1.60.1"], "classic": ["1.15.9"]},
                           "live_patches": {"supported_forever_patches": ["1.60.1"]}}).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json"); self.end_headers(); self.wfile.write(body)
    def do_POST(self):
        data = self.rfile.read(int(self.headers["Content-Length"]))
        seen.append(("POST", self.path, dict(self.headers), data))
        self.send_response(Wago.status); self.send_header("Content-Type", "application/json"); self.end_headers()
        self.wfile.write(b"Created" if Wago.plain else b'{"id":"abc"}' if Wago.status == 201 else b'{"message":"no"}')

srv = HTTPServer(("127.0.0.1", 0), Wago)
threading.Thread(target=srv.serve_forever, daemon=True).start()
url = f"http://127.0.0.1:{srv.server_port}/api"

# a copy of addon/ to run in, so the real wago.json and the repo root are never touched
work = Path(tempfile.mkdtemp())
(work / "addon").mkdir()
(work / "addon" / "wago.py").write_text((ROOT / "addon" / "wago.py").read_text())
def settings(**kw):
    s = {"project_id": "", "game_type": "forever", "patches": [], "stability": "stable"}
    s.update(kw)
    (work / "addon" / "wago.json").write_text(json.dumps(s))
(work / "MarginTools-1.8.4-p20261218.zip").write_bytes(b"PK zipdata")
(work / "release-info.json").write_text(json.dumps({"zip": "MarginTools-1.8.4-p20261218.zip",
    "label": "Margin Tools 1.8.4 (prices 18 Dec)", "notes": "## Margin Tools 1.8.4\n\nToday's prices."}))
def run(token="", dry=""):
    seen.clear()
    env = dict(os.environ, WAGO_API_URL=url, WAGO_API_TOKEN=token, DRY_RUN=dry)
    r = subprocess.run([sys.executable, str(work / "addon" / "wago.py")], capture_output=True, text=True, env=env)
    return r.returncode, r.stdout + r.stderr

# not set up: does nothing, quietly, and never fails the release
settings()
code, out = run()
check("not set up: exits fine", code == 0, out)
check("not set up: says so, asks Wago nothing", "not set up yet" in out and not seen, out)
settings(project_id="xyz")
code, out = run()
check("no key yet: exits fine, nothing uploaded", code == 0 and "WAGO_API_TOKEN" in out and not any(m == "POST" for m, *_ in seen), out)

# dry run: checks the patch with Wago, uploads nothing
code, out = run("k123", "1")
check("dry run: fine", code == 0, out)
check("dry run: the live Forever patch", "patch 1.60.1" in out and "Dry run: would upload" in out, out)
check("dry run: nothing posted", not any(m == "POST" for m, *_ in seen))

# the real thing
code, out = run("k123")
check("upload: fine", code == 0 and "Uploaded to Wago: HTTP 201" in out, out)
post = [x for x in seen if x[0] == "POST"]
check("one upload, to the project", len(post) == 1 and post[0][1] == "/api/projects/xyz/version", post and post[0][1])
h = post[0][2]
check("the key as a Bearer header, JSON answers asked for", h.get("Authorization") == "Bearer k123" and h.get("Accept") == "application/json")
body = post[0][3]
meta = json.loads(body.split(b'name="metadata"\r\n\r\n')[1].split(b"\r\n--")[0])
check("metadata: name, stable, notes, Forever patch", meta == {"label": "Margin Tools 1.8.4 (prices 18 Dec)", "stability": "stable",
    "changelog": "## Margin Tools 1.8.4\n\nToday's prices.", "supported_forever_patches": ["1.60.1"]}, meta)
check("the zip goes as file", b'name="file"; filename="MarginTools-1.8.4-p20261218.zip"' in body and b"PK zipdata" in body)
check("the key never printed", "k123" not in out)

# a success that isn't JSON still counts (Wago answered the first real upload that way, 12/18/2026)
Wago.plain = True
code, out = run("k123")
check("a non-JSON success is a success", code == 0 and "Uploaded to Wago: HTTP 201" in out and "Wago said: Created" in out, out)
Wago.plain = False

# problems fail this step (the workflow then tells Discord, CurseForge already went out)
settings(project_id="xyz", patches=["1.15.9"])
code, out = run("k123")
check("a patch Wago doesn't know for Forever: fails before uploading", code == 1 and "doesn't know patch 1.15.9" in out and not any(m == "POST" for m, *_ in seen), out)
settings(project_id="xyz")
Wago.status = 401
code, out = run("bad")
check("a wrong key: fails and says which secret", code == 1 and "WAGO_API_TOKEN" in out, out)
Wago.status = 201
os.remove(work / "release-info.json")
code, out = run("k123")
check("no release-info.json: fails", code == 1 and "release.py first" in out, out)

# the workflows: Wago is its own step that can't fail the run, with a Discord note when it fails
for wf in ("daily-prices.yml", "release-scanner.yml"):
    t = (ROOT / ".github" / "workflows" / wf).read_text()
    i = t.find("name: Upload to Wago")
    check(f"{wf}: has the Wago step after release.py", i > t.find("python3 addon/release.py") > 0)
    step = t[i:t.find("- name:", i + 5)]
    check(f"{wf}: it can't fail the run", "continue-on-error: true" in step and "WAGO_API_TOKEN: ${{ secrets.WAGO_API_TOKEN }}" in step)
    check(f"{wf}: Discord hears when it fails", "steps.wago.outcome == 'failure'" in t)
t = (ROOT / ".github" / "workflows" / "daily-prices.yml").read_text()
check("Wago only: CurseForge is skipped", "SKIP_CURSEFORGE" in t and "SKIP_CURSEFORGE" in (ROOT / "addon" / "release.py").read_text())
check("Wago only: never counts as the day's release", 'test(\\"dry run|Wago only\\")' in t)
check("release.py hands the zip on", "write_info(" in (ROOT / "addon" / "release.py").read_text())
check("no key in wago.json", "token" not in json.loads((ROOT / "addon" / "wago.json").read_text()) and "key" not in json.loads((ROOT / "addon" / "wago.json").read_text()))
srv.shutdown()
print("wago: all passed" if not fails else f"wago: {len(fails)} failed")
sys.exit(1 if fails else 0)
