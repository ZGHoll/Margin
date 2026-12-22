#!/usr/bin/env python3
"""Runs Margin's tests side by side and says plainly what failed, what was skipped and what was slow.

    python3 tests/run.py                  everything except the browser checks
    python3 tests/run.py all              with the browser checks: for any site change
    python3 tests/run.py addon data       only some groups: addon, data, site, worker, browser
    python3 tests/run.py browser raid     only the tests with "raid" in their name

addon is the Lua tests, a compile check of every Lua file and the code check (lint.py). Exit code: 1 if anything
failed, 2 if nothing failed but a group was skipped (this computer lacks its tool). Skipped is not passed.
MARGIN_JOBS sets how many run at once (normally half the processor's threads, at most 6).
"""
import concurrent.futures as cf
import glob, importlib.util, os, re, shutil, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GROUPS = ["addon", "data", "site", "worker", "browser"]
JOBS = int(os.environ.get("MARGIN_JOBS") or min(6, max(2, (os.cpu_count() or 2) // 2)))
TIMEOUT = 600


def tool(*names):
    return next((p for p in map(shutil.which, names) if p), None)


def files(pattern):
    return sorted(glob.glob(os.path.join(ROOT, *pattern.split("/"))))


def lacks(*modules):
    return [m for m in modules if not importlib.util.find_spec(m)]


def plan(group):
    """([(name, command, folder)], why it's skipped or None)"""
    def each(cmd, pattern, cwd=ROOT):
        return [(os.path.basename(f), cmd + [os.path.relpath(f, cwd).replace(os.sep, "/")], cwd) for f in files(pattern)]
    py = [sys.executable]
    if group == "addon":
        lua, luac = tool("lua5.3", "lua", "texlua"), tool("luac5.3", "luac", "texluac")
        if not lua or not luac:
            return [], "no Lua (lua5.3 or lua, and luac)"
        return (each([lua], "tests/addon/test_*.lua") + each(py, "tests/addon/lint.py")
                + each([luac, "-p"], "addon/*/*.lua")), None
    if group == "data":
        no = lacks("PIL", "numpy")
        return each(py, "tests/data/test_*.py"), "Python lacks " + " and ".join(no) if no else None
    if group in ("site", "worker"):
        pattern = "tests/site/test_*.js" if group == "site" else "tests/worker/test_*.mjs"
        return (each([tool("node")], pattern), None) if tool("node") else ([], "no Node")
    if lacks("playwright"):
        return [], "no Playwright"
    jobs = []
    for name, cmd, cwd in each(py, "tests/browser/test_*.py", os.path.join(ROOT, "tests", "browser")):
        # a file with a line "# parts: a b c" can run one part at a time: each is its own job
        with open(os.path.join(cwd, name), encoding="utf-8") as f:
            parts = re.search(r"^# parts: (.+)$", f.read(), re.M)
        jobs += [(f"{name} {p}", cmd + [p], cwd) for p in parts[1].split()] if parts else [(name, cmd, cwd)]
    return jobs, None


def run(job):
    name, cmd, cwd = job
    env = dict(os.environ, PYTHONUTF8="1")   # the tests read UTF-8 files; Windows defaults to another encoding
    start = time.time()
    try:
        p = subprocess.run(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=TIMEOUT)
        code, out = p.returncode, p.stdout.decode("utf-8", "replace")
    except subprocess.TimeoutExpired as e:
        code, out = 1, (e.stdout or b"").decode("utf-8", "replace") + f"\nstopped after {TIMEOUT} seconds"
    return name, code, out, time.time() - start


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    words = sys.argv[1:]
    groups = GROUPS if "all" in words else [g for g in GROUPS if g in words]
    names = [w for w in words if w != "all" and w not in GROUPS]
    groups = groups or (GROUPS if names else GROUPS[:-1])
    results, times, failed_any, ran = [], [], False, 0
    for group in groups:
        jobs, skip = plan(group)
        if names:
            jobs = [j for j in jobs if any(n in j[0] for n in names)]
            if not jobs:
                continue
        if skip or not jobs:
            results.append((group, "SKIPPED: " + (skip or "no test files found")))
            continue
        start, failed = time.time(), []
        # the biggest files first, so a long one doesn't start last and hold everything up
        jobs.sort(key=lambda j: -os.path.getsize(os.path.join(j[2], next(c for c in j[1][1:] if "." in c))))
        with cf.ThreadPoolExecutor(JOBS) as pool:
            for name, code, out, secs in pool.map(run, jobs):
                times.append((secs, name))
                if code:
                    failed.append(name)
                    print(f"-- FAILED {name}\n" + "\n".join(out.strip().splitlines()[-25:]), flush=True)
        ran += len(jobs)
        failed_any = failed_any or bool(failed)
        took = f"{time.time() - start:.0f}s"
        results.append((group, f"FAILED: {len(failed)} of {len(jobs)} ({', '.join(failed)}), {took}" if failed
                        else f"passed ({len(jobs)} files, {took})"))
    if not ran and not results:
        sys.exit("No test matches: " + " ".join(names))
    print("\n== Result")
    for group, text in results:
        print(f"{group:<8} {text}")
    slow = [f"{n} {s:.0f}s" for s, n in sorted(times, reverse=True)[:5] if s >= 5]
    if slow:
        print("slowest: " + ", ".join(slow))
    sys.exit(1 if failed_any else 2 if any(t.startswith("SKIPPED") for _, t in results) else 0)


if __name__ == "__main__":
    main()
