"""Margin's site traffic from Cloudflare Web Analytics (12/15/2026), so Claude and the weekly audit can read it.

Reads the last day and the last 7 days for margintools.app: visits and page views, top pages, phone vs desktop,
countries and where visitors came from. Web Analytics keeps no personal data (no IPs, no cookies), and only totals
are written: site/../traffic.json (not published) and the job summary.

Needs CF_TOKEN (the "Margin GitHub" token, with Account Analytics: Read) and CF_ACCOUNT. SITE_TAG is the public
Web Analytics site tag that's already in the site's pages.
"""
import json, os, sys, urllib.request
from datetime import datetime, timedelta, timezone

API = "https://api.cloudflare.com/client/v4/graphql"
# The site's Web Analytics "site tag" (not the beacon token in the pages): found by asking which site on the account
# has page loads, since Margin is the only site there.
FIND = """query($acct: String!, $from: Time!, $to: Time!) { viewer { accounts(filter: {accountTag: $acct}) {
  sites: rumPageloadEventsAdaptiveGroups(filter: {datetime_geq: $from, datetime_lt: $to}, limit: 10, orderBy: [count_DESC]) { count dimensions { siteTag } }
} } }"""

QUERY = """query($acct: String!, $site: String!, $from: Time!, $to: Time!) {
  viewer { accounts(filter: {accountTag: $acct}) {
    total: rumPageloadEventsAdaptiveGroups(filter: {siteTag: $site, datetime_geq: $from, datetime_lt: $to}, limit: 1) { count sum { visits } }
    days: rumPageloadEventsAdaptiveGroups(filter: {siteTag: $site, datetime_geq: $from, datetime_lt: $to}, limit: 31, orderBy: [date_ASC]) { count sum { visits } dimensions { date } }
    pages: rumPageloadEventsAdaptiveGroups(filter: {siteTag: $site, datetime_geq: $from, datetime_lt: $to}, limit: 100, orderBy: [count_DESC]) { count sum { visits } dimensions { requestPath } }
    devices: rumPageloadEventsAdaptiveGroups(filter: {siteTag: $site, datetime_geq: $from, datetime_lt: $to}, limit: 5, orderBy: [count_DESC]) { count sum { visits } dimensions { deviceType } }
    countries: rumPageloadEventsAdaptiveGroups(filter: {siteTag: $site, datetime_geq: $from, datetime_lt: $to}, limit: 10, orderBy: [count_DESC]) { count sum { visits } dimensions { countryName } }
    referers: rumPageloadEventsAdaptiveGroups(filter: {siteTag: $site, datetime_geq: $from, datetime_lt: $to}, limit: 12, orderBy: [count_DESC]) { count sum { visits } dimensions { refererHost } }
  } }
}"""


def ask(token, account, start, end, site=None, query=QUERY):
    v = {"acct": account, "from": start.isoformat().replace("+00:00", "Z"), "to": end.isoformat().replace("+00:00", "Z")}
    if site:
        v["site"] = site
    body = json.dumps({"query": query, "variables": v}).encode()
    req = urllib.request.Request(API, data=body, headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as r:
        out = json.load(r)
    if out.get("errors"):
        raise RuntimeError("; ".join(e.get("message", "?") for e in out["errors"]))
    return out["data"]["viewer"]["accounts"][0]


def tidy(rows, key):
    return [{"name": (r.get("dimensions") or {}).get(key) or "(none)", "views": r["count"], "visits": r["sum"]["visits"]} for r in rows]


FROM = ("tiktok", "youtube", "instagram")   # margintools.app/tiktok ...: each profile's own link (section_pages.py)


def came(pages):
    """Visits that started on each profile's own link. Zero counts too: a link nobody follows is worth knowing."""
    n = {p["name"].strip("/").replace(".html", ""): p for p in pages}
    return [{"name": f, "views": n.get(f, {}).get("views", 0), "visits": n.get(f, {}).get("visits", 0)} for f in FROM]


def summarise(raw):
    t = raw["total"][0] if raw["total"] else {"count": 0, "sum": {"visits": 0}}
    return {"views": t["count"], "visits": t["sum"]["visits"], "days": tidy(raw["days"], "date"),
            "pages": tidy(raw["pages"], "requestPath"), "devices": tidy(raw["devices"], "deviceType"),
            "countries": tidy(raw["countries"], "countryName"), "referers": tidy(raw["referers"], "refererHost"), "links": came(tidy(raw["pages"], "requestPath"))}


def main():
    token, account = os.environ.get("CF_TOKEN", "").strip(), os.environ.get("CF_ACCOUNT", "").strip()
    if not (token and account):
        print("ERROR: CF_TOKEN and CF_ACCOUNT are needed.", file=sys.stderr)
        return 1
    now = datetime.now(timezone.utc).replace(minute=0, second=0, microsecond=0)
    try:
        sites = ask(token, account, now - timedelta(days=7), now, query=FIND)["sites"]
        if not sites:
            print("No page loads on the account in the last 7 days.")
            return 1
        site = sites[0]["dimensions"]["siteTag"]
        if len(sites) > 1:
            print("Sites with traffic: " + ", ".join(f"{x['dimensions']['siteTag']} ({x['count']})" for x in sites) + "; using the busiest.")
        day = summarise(ask(token, account, now - timedelta(days=1), now, site))
        week = summarise(ask(token, account, now - timedelta(days=7), now, site))
    except Exception as err:
        msg = str(err)
        if "403" in msg or "not authorized" in msg.lower() or "permission" in msg.lower():
            msg += " (the token needs Account > Account Analytics > Read)"
        print(f"ERROR: Cloudflare said: {msg}", file=sys.stderr)
        return 1
    out = {"at": now.isoformat(), "last_day": day, "last_week": week}
    with open(os.environ.get("TRAFFIC_OUT", "traffic.json"), "w") as f:
        json.dump(out, f, indent=1)
    lines = [f"## margintools.app traffic (to {now:%m/%d/%Y %H:00} UTC)", "",
             f"- Last 24 hours: **{day['visits']:,} visits**, {day['views']:,} page views",
             f"- Last 7 days: **{week['visits']:,} visits**, {week['views']:,} page views", "",
             "| Day | Visits | Views |", "|---|---|---|"]
    lines += [f"| {d['name']} | {d['visits']:,} | {d['views']:,} |" for d in week["days"]]
    for title, key in (("Your links (7 days)", "links"), ("Top pages (7 days)", "pages"), ("Devices", "devices"), ("Countries", "countries"), ("Came from", "referers")):
        lines += ["", f"### {title}", "", "| | Visits | Views |", "|---|---|---|"]
        lines += [f"| {r['name']} | {r['visits']:,} | {r['views']:,} |" for r in week[key][:25]]
    text = "\n".join(lines) + "\n"
    print(text)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as f:
            f.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
