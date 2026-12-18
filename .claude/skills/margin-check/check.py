"""Runs Margin's tests with whatever this computer has, and says plainly what it had to skip.

python .claude/skills/margin-check/check.py [addon] [syntax] [data] [site] [worker] [browser] [all]
With no names: everything except browser. Exit code: 1 if anything failed, 2 if nothing failed but a group was skipped.
"""
import glob, importlib.util, os, shutil, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
GROUPS = ["addon", "syntax", "data", "site", "worker", "browser"]


def tool(*names):
    return next((p for p in map(shutil.which, names) if p), None)


def files(pattern):
    return sorted(glob.glob(os.path.join(ROOT, *pattern.split("/"))))


def run(cmd, cwd=ROOT):
    env = dict(os.environ, PYTHONUTF8="1")   # the tests read UTF-8 files; Windows defaults to another encoding
    p = subprocess.run(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    return p.returncode, p.stdout.decode("utf-8", "replace")


def plan(group):
    """(commands to run as (name, cmd, cwd), reason to skip or None)"""
    if group == "addon":
        lua = tool("lua5.3", "lua", "texlua")
        if not lua:
            return [], "no Lua (lua5.3, lua or texlua)"
        return [(os.path.basename(f), [lua, os.path.relpath(f, ROOT).replace(os.sep, "/")], ROOT)
                for f in files("tests/addon/test_*.lua")], None
    if group == "syntax":
        luac = tool("luac5.3", "luac", "texluac")
        if not luac:
            return [], "no Lua compiler (luac5.3, luac or texluac)"
        return [(os.path.basename(f), [luac, "-p", f], ROOT) for f in files("addon/*/*.lua")], None
    if group == "data":
        missing = [m for m in ("PIL", "numpy") if not importlib.util.find_spec(m)]
        note = "Python lacks %s: tests that need it will fail" % " and ".join(missing) if missing else None
        if note:
            print("  note: " + note)
        return [(os.path.basename(f), [sys.executable, f], ROOT) for f in files("tests/data/test_*.py")], None
    if group in ("site", "worker"):
        node = tool("node")
        if not node:
            return [], "no Node"
        pattern = "tests/site/test_*.js" if group == "site" else "tests/worker/test_*.mjs"
        return [(os.path.basename(f), [node, f], ROOT) for f in files(pattern)], None
    if not importlib.util.find_spec("playwright"):
        return [], "no Playwright"
    return [(os.path.basename(f), [sys.executable, f], os.path.join(ROOT, "tests", "browser"))
            for f in files("tests/browser/test_*.py")], None


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    wanted = sys.argv[1:] or GROUPS[:-1]
    if "all" in wanted:
        wanted = GROUPS
    unknown = [w for w in wanted if w not in GROUPS]
    if unknown:
        sys.exit("Unknown group: %s (use %s or all)" % (", ".join(unknown), ", ".join(GROUPS)))
    results = []
    for group in wanted:
        print("== " + group, flush=True)
        jobs, skip = plan(group)
        if not skip and not jobs:
            skip = "no test files found"
        if skip:
            results.append((group, "SKIPPED: " + skip))
            continue
        failed = []
        for name, cmd, cwd in jobs:
            code, out = run(cmd, cwd)
            if code:
                failed.append(name)
                print("-- FAILED %s\n%s" % (name, "\n".join(out.strip().splitlines()[-25:])), flush=True)
        results.append((group, "FAILED: %d of %d (%s)" % (len(failed), len(jobs), ", ".join(failed)) if failed
                        else "passed (%d files)" % len(jobs)))
    print("\n== Result")
    for group, text in results:
        print("%-8s %s" % (group, text))
    if any(t.startswith("FAILED") for _, t in results):
        sys.exit(1)
    if any(t.startswith("SKIPPED") for _, t in results):
        sys.exit(2)


main()
