"""Release notes on CurseForge: each Margin Tools file carries only its own version's notes (the top section of
addon/RELEASE_NOTES.md), not the whole history. Run with: python3 tests/data/test_release_notes.py (from the repo root)."""
import pathlib, sys
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "addon"))
import release

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

sample = "## Margin Tools 2.0\n\n- New thing.\n- Fix.\n\n## Margin Tools 1.9\n\n- Older.\n"
out = release.latest_notes(sample)
check("keeps the newest section", out.startswith("## Margin Tools 2.0") and "- Fix." in out, out)
check("drops older sections", "1.9" not in out and "Older" not in out, out)
real = (ROOT / "addon" / "RELEASE_NOTES.md").read_text(encoding="utf-8")
top = release.latest_notes(real)
check("the real file: exactly one version heading", top.count("\n## ") == 0 and top.startswith("## "), top[:80])
print(f"test_release_notes.py: {'ok' if fails == 0 else str(fails) + ' failed'}")
sys.exit(1 if fails else 0)
