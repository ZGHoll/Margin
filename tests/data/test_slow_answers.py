"""A connection to Blizzard that hangs (12/23/2026): the first try waits 30 seconds, not 180, and asks again; the last
try still waits the full 180, so a slow answer isn't lost.
Run with: python3 tests/data/test_slow_answers.py (from the repo root)."""
import contextlib, gzip, io, pathlib, sys, urllib.error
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
asked = []
def fake_open(request, timeout=0):
    waits.append(timeout); asked.append((request.full_url, request.get_header("Accept-encoding")))
    what = plan.pop(0)
    if isinstance(what, Exception):
        raise what
    answer = Answer(what)
    if what[:2] == b"\x1f\x8b":
        answer.headers = dict(Answer.headers, **{"Content-Encoding": "gzip"})
    return answer
u.urllib.request.urlopen = fake_open
u.time.sleep = lambda s: slept.append(s)

def ask(*answers, region="us"):
    waits.clear(); slept.clear(); plan[:] = answers
    log = io.StringIO()
    with contextlib.redirect_stderr(log):
        try:
            return u.api_get("/data/wow/connected-realm/1/auctions/113", "t", region, "n"), log.getvalue()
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

# Europe's answers come compressed (12/23/2026); one that's cut off is asked for again, like any other
check("the US ones are asked for as before", all(h is None and url.startswith("https://us.api") for url, h in asked), asked[:2])
asked.clear()
whole = gzip.compress(b'{"ok": 5, "auctions": [%s]}' % b", ".join(b'{"id": %d}' % i for i in range(3000)))
got, log = ask(whole, region="eu")
check("Europe: compressed, from its own address", got["ok"] == 5 and len(got["auctions"]) == 3000 and asked == [("https://eu.api.blizzard.com/data/wow/connected-realm/1/auctions/113?namespace=n&locale=en_US", "gzip")], asked)
got, log = ask(whole[:len(whole) // 2], whole, region="eu")
check("Europe: half a file is asked for again", isinstance(got, dict) and got["ok"] == 5 and "was cut off" in log, (str(got)[:80], log))
broken = whole[:200] + b"\0" * 300 + whole[500:]
got, log = ask(broken, whole, region="eu")
check("Europe: so is a garbled one", isinstance(got, dict) and got["ok"] == 5 and "was cut off" in log, (str(got)[:80], log))
got, log = ask(b'{"ok": 6}', region="eu")
check("Europe: an uncompressed answer is fine too", got == {"ok": 6}, got)

print(f"{fails} failed" if fails else "all passed")
sys.exit(1 if fails else 0)
