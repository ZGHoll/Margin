"""Publishing a page change takes prices from the last hourly run, but never over a file the repo keeps (site/app.json,
12/23/2026: a new version of the Windows app only went live with the next hourly run). Runs the workflow's own lines."""
import os, re, shutil, subprocess, sys, tempfile
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
passed = failed = 0
def check(name, ok, got=""):
    global passed, failed
    if ok: passed += 1
    else: failed += 1; print("FAIL:", name, got)

flow = open(os.path.join(ROOT, ".github/workflows/deploy-site.yml"), encoding="utf-8").read()
loop = re.search(r"( *)for f in /tmp/hourly/\*\.json; do\n.*?\n\1done", flow, re.S)
check("the copying loop is there", loop is not None)
bash = shutil.which("bash")
if os.name == "nt":   # (Git's own, not Windows' WSL one)
    git = shutil.which("git")
    here = [os.path.join(os.path.dirname(os.path.dirname(git)), p) for p in ("bin/bash.exe", "usr/bin/bash.exe")] if git else []
    bash = next((p for p in here if os.path.isfile(p)), bash)
if loop and bash:
    with tempfile.TemporaryDirectory() as d:
        run = lambda *a: subprocess.run(a, cwd=d, check=True, capture_output=True)
        def put(p, t):
            os.makedirs(os.path.dirname(os.path.join(d, p)), exist_ok=True)
            open(os.path.join(d, p), "w", encoding="utf-8").write(t)
        kept = ["app.json", "competition.json", "routes.json"]
        for n in kept: put("site/" + n, "from the repo")
        run("git", "init", "-q"); run("git", "add", "site")
        for n in kept + ["data.json", "addon-prices.json"]: put("hourly/" + n, "from the hourly run")
        r = subprocess.run([bash, "-c", "set -e\nn=0\n" + loop[0].replace("/tmp/hourly", "hourly") + "\necho took $n"], cwd=d, capture_output=True, text=True)
        said = lambda n: open(os.path.join(d, "site", n), encoding="utf-8").read() if os.path.isfile(os.path.join(d, "site", n)) else None
        check("runs", r.returncode == 0 and r.stdout.strip() == "took 2", r.stdout + r.stderr)
        for n in kept: check(n + " stays as the repo has it", said(n) == "from the repo", said(n))
        for n in ("data.json", "addon-prices.json"): check(n + " comes from the hourly run", said(n) == "from the hourly run", said(n))
print(f"test_publish_files.py: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
