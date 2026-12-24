"""A connection to Blizzard that hangs (12/23/2026): the first try waits 30 seconds, not 180, and asks again; the last
try still waits the full 180, so a slow answer isn't lost.
Run with: python3 tests/data/test_slow_answers.py (from the repo root)."""
import contextlib, io, pathlib, sys, urllib.error
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

class Answer(io.BytesIO):
    headers = {"Last-Modified": "Thu, 24 Dec 2026 01:16:00 GMT"}

waits, slept, plan = [], [], []
def fake_open(request, timeout=0):
    waits.append(timeout)
    what = plan.pop(0)
    if isinstance(what, Exception):
        raise what
    return Answer(what)
u.urllib.request.urlopen = fake_open
u.time.sleep = lambda s: slept.append(s)

def ask(*answers):
    waits.clear(); slept.clear(); plan[:] = answers
    log = io.StringIO()
    with contextlib.redirect_stderr(log):
        try:
            return u.api_get("/data/wow/connected-realm/1/auctions/113", "t", "us", "n"), log.getvalue()
        except u.UpdateError as err:
            return str(err), log.getvalue()

hang = lambda: urllib.error.URLError(TimeoutError("timed out"))
got, log = ask(b'{"ok": 1}')
check("an answer straight away", got == {"ok": 1} and waits == [30] and slept == [] and log == "", (got, waits, slept, log))
got, log = ask(hang(), b'{"ok": 2}')
check("one hang costs 30 seconds, then it asks again", got == {"ok": 2} and waits == [30, 60] and slept == [3], (got, waits, slept))
check("and the log says so", "No answer for /data/wow/connected-realm/1/auctions/113" in log, log)
check("the time of the prices is kept", u.AUCTION_HEADERS.get("/data/wow/connected-realm/1/auctions/113", "").startswith("Thu, 24 Dec"))
got, log = ask(TimeoutError("read"), b'{"ok": 3}')
check("a download that stalls partway: the same", got == {"ok": 3} and waits == [30, 60], (got, waits))
got, log = ask(hang(), hang(), hang(), b'{"ok": 4}')
check("the last try waits as long as before", got == {"ok": 4} and waits == [30, 60, 120, 180], (got, waits))
got, log = ask(hang(), hang(), hang(), hang())
check("no answer at all still stops the update", "Could not reach Blizzard" in str(got) and waits == [30, 60, 120, 180], (got, waits))
got, log = ask(*[TimeoutError("read") for _ in range(4)])
check("nor one that keeps stalling", "kept cutting off" in str(got) and len(waits) == 4, (got, waits))

print(f"{fails} failed" if fails else "all passed")
sys.exit(1 if fails else 0)
