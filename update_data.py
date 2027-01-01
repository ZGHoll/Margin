"""
WoW: Forever Tailoring profit site - data updater
=================================================
Run by GitHub Actions every hour (or by hand). It:
  1. downloads every recipe for each profession in config.json (refreshed once a day),
  2. downloads vendor prices for the reagents (refreshed once a day),
  3. downloads the auction house snapshots (every run),
  4. writes site/data.json, which the web page (site/index.html) reads.

It needs two environment variables: BLIZZARD_CLIENT_ID and BLIZZARD_CLIENT_SECRET.
Settings live in config.json. Hand-set prices live in data/overrides.json.

The Forever API is not officially documented yet, so this follows the layout
community testers found. If it stops working the script says why and exits
with an error, and the website keeps showing the last good data.
"""

import base64
import gzip
import http.client
import hashlib
import json
import math
import re
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import zlib
import statistics
from datetime import datetime, timedelta, timezone
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DATA_DIR = ROOT / "data"   # hand-kept data files (overrides, skill requirements, gatherables, ...)
CACHE_DIR = ROOT / "cache"
SITE_DIR = ROOT / "site"
COPPER_PER_GOLD = 10000
DELAY = 0.1  # seconds between small requests
AT_ONCE = 8  # small requests going at the same time (in_parallel); Blizzard allows 100 a second
MAX_REAGENTS = 12
RULESET_NAMES = {1: "PvP", 2: "Normal", 3: "Roleplay", 15: "Roleplay PvP"}


class UpdateError(Exception):
    """A problem with a clear message for the person reading the log."""


# ----------------------------------------------------------------------------
# Small helpers
# ----------------------------------------------------------------------------
def load_json(path, default=None):
    path = Path(path)
    if not path.exists():
        return default
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def save_json(path, data):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))


def save_site_data(data):
    """site/data.json without the recipes, which go to site/recipes.json. Recipes rarely change, so browsers keep
    them between hourly updates (the page asks for recipes.json?v=<their hash>); data.json, which changes every
    hour, is then about half its old size."""
    profs = data.get("professions")
    if profs is None:
        save_json(SITE_DIR / "data.json", data)
        return
    body = json.dumps({"professions": profs}, separators=(",", ":"), ensure_ascii=False)
    version = hashlib.sha1(body.encode("utf-8")).hexdigest()[:12]
    (SITE_DIR / "recipes.json").write_text(body, encoding="utf-8")
    slim = {k: v for k, v in data.items() if k != "professions"}
    slim["recipes_v"] = version
    save_json(SITE_DIR / "data.json", slim)


def text_of(value):
    """Names usually arrive as text but can arrive as {en_US: ...}."""
    if isinstance(value, dict):
        return value.get("en_US") or next(iter(value.values()), "") or ""
    return value or ""


def is_fresh(cache, hours):
    return bool(cache) and (time.time() - cache.get("fetched", 0)) < hours * 3600


# ----------------------------------------------------------------------------
# Talking to Blizzard
# ----------------------------------------------------------------------------
def get_token(client_id, client_secret):
    basic = base64.b64encode(f"{client_id}:{client_secret}".encode()).decode()
    request = urllib.request.Request(
        "https://oauth.battle.net/token",
        data=b"grant_type=client_credentials",
        headers={"Authorization": f"Basic {basic}"},
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.load(response)["access_token"]
    except urllib.error.HTTPError as err:
        raise UpdateError(f"Blizzard login failed (HTTP {err.code}). Check the two GitHub secrets "
                          "BLIZZARD_CLIENT_ID and BLIZZARD_CLIENT_SECRET.")


AUCTION_HEADERS = {}  # path -> Last-Modified header of each auction download (for the snapshot timing log)


# How long each try waits for Blizzard, in seconds. A connection now and then hangs without a word: at 180 for every try,
# one of them held a whole update up by 3 minutes (12/23/2026, 5:19 PM). The last try waits as long as every try used to.
API_WAITS = (30, 60, 120, 180)


def api_get(path, token, region, namespace):
    """Fetch one address. Returns parsed JSON, or None if Blizzard answers 404."""
    query = urllib.parse.urlencode({"namespace": namespace, "locale": "en_US"})
    url = f"https://{region}.api.blizzard.com{path}?{query}"
    request = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    if region != "us":   # a long way from GitHub's machines: compressed (45 seconds for 15 houses without, 12/23/2026)
        request.add_header("Accept-Encoding", "gzip")
    for attempt, wait in enumerate(API_WAITS):
        try:
            with urllib.request.urlopen(request, timeout=wait) as response:
                if "/auctions/" in path:
                    AUCTION_HEADERS[path] = response.headers.get("Last-Modified") or ""
                if response.headers.get("Content-Encoding") == "gzip":
                    return json.loads(gzip.decompress(response.read()))
                return json.load(response)
        except urllib.error.HTTPError as err:
            if err.code == 404:
                return None
            if err.code == 429 or err.code >= 500:
                print(f"HTTP {err.code} for {path}; trying again in {5 * (attempt + 1)} s.", file=sys.stderr)
                time.sleep(5 * (attempt + 1))
                continue
            if err.code == 401:
                raise UpdateError("Blizzard rejected the login token (HTTP 401).")
            if err.code == 403:
                raise UpdateError(f"Blizzard refused the request (HTTP 403) for namespace '{namespace}'. "
                                  "The namespace or region may be wrong, or this data is not available yet.")
            raise UpdateError(f"Request failed (HTTP {err.code}) for {path}.")
        except urllib.error.URLError as err:
            if attempt == len(API_WAITS) - 1:
                raise UpdateError(f"Could not reach Blizzard: {err.reason}")
            print(f"No answer for {path} ({err.reason}); trying again.", file=sys.stderr)
            time.sleep(3)
        except (http.client.IncompleteRead, http.client.HTTPException, ConnectionError, TimeoutError, ValueError,
                EOFError, zlib.error, gzip.BadGzipFile) as err:
            # Blizzard sometimes drops the connection partway through a big download (1 Dec, 9:13 pm run):
            # wait a little and download it again instead of failing the whole update.
            if attempt == len(API_WAITS) - 1:
                raise UpdateError(f"Blizzard kept cutting off the download of {path} ({type(err).__name__}).")
            print(f"Download of {path} was cut off ({type(err).__name__}); trying again.", file=sys.stderr)
            time.sleep(5 * (attempt + 1))
    raise UpdateError(f"Gave up after repeated errors for {path}.")


def in_parallel(work, items):
    """work(item) for every item, several at a time; the answers in the items' order. The first error stops the rest.
    12/23/2026: four or five hourly updates a day waited 4 to 15 minutes while recipes came in one by one."""
    from concurrent.futures import ThreadPoolExecutor

    def one(item):
        out = work(item)
        time.sleep(DELAY)
        return out

    with ThreadPoolExecutor(max_workers=AT_ONCE) as pool:
        futures = [pool.submit(one, item) for item in items]
        try:
            return [f.result() for f in futures]
        except BaseException:
            for f in futures:
                f.cancel()
            raise


# ----------------------------------------------------------------------------
# Recipes
# ----------------------------------------------------------------------------
def find_profession_id(token, region, namespace, name, fallback_id):
    index = api_get("/data/wow/profession/index", token, region, namespace)
    if isinstance(index, dict):
        for p in index.get("professions", []):
            if text_of(p.get("name")).lower() == name.lower():
                return p["id"]
    if not fallback_id:
        raise UpdateError(f"Could not find a profession named '{name}'. Check the spelling in config.json "
                          "or add a fallback_id.")
    print(f"Could not find '{name}' in the profession list; trying ID {fallback_id}.")
    return fallback_id


def collect_recipe_list(token, region, namespace, profession_id, name="profession"):
    profession = api_get(f"/data/wow/profession/{profession_id}", token, region, namespace)
    if not profession:
        raise UpdateError(f"{name}: the profession page was not found. Forever's profession data may not be "
                          "available through the API yet.")
    found = []
    tiers = profession.get("skill_tiers") or []
    for tier in tiers:
        data = api_get(f"/data/wow/profession/{profession_id}/skill-tier/{tier.get('id')}", token, region, namespace)
        if not data:
            continue
        lists = [g.get("recipes") or [] for g in (data.get("categories") or [])] + [data.get("recipes") or []]
        for recipe_list in lists:
            for recipe in recipe_list:
                found.append((recipe["id"], text_of(recipe.get("name")), text_of(tier.get("name"))))
        time.sleep(DELAY)
    if not tiers:
        for recipe in profession.get("recipes") or []:
            found.append((recipe["id"], text_of(recipe.get("name")), ""))
    seen, unique = set(), []
    for item in found:
        if item[0] not in seen:
            seen.add(item[0])
            unique.append(item)
    return unique


def read_recipe(recipe_id, fallback_name, tier, token, region, namespace):
    data = api_get(f"/data/wow/recipe/{recipe_id}", token, region, namespace)
    if not data:
        return None
    crafted = (data.get("crafted_item") or data.get("alliance_crafted_item")
               or data.get("horde_crafted_item") or {})
    quantity = data.get("crafted_quantity") or {}
    reagents = []
    for r in (data.get("reagents") or [])[:MAX_REAGENTS]:
        item = r.get("reagent") or {}
        if item.get("id") and r.get("quantity") != 0:   # (0: a material it doesn't need any more, still in the list)
            reagents.append({"id": item["id"], "name": text_of(item.get("name")), "qty": r.get("quantity") or 1})
    if not reagents:
        return None
    return {
        "id": recipe_id,
        "name": text_of(data.get("name")) or fallback_name,
        "item": text_of(crafted.get("name")),
        "item_id": crafted.get("id") or None,
        "tier": tier,
        "qty": quantity.get("value") or quantity.get("minimum") or 1,
        "reagents": reagents,
    }


def slug(name):
    return "".join(ch.lower() if ch.isalnum() else "-" for ch in name).strip("-")


HOTFIX_FILE = ROOT / "data" / "hotfixes.json"


def apply_recipe_hotfixes(recipes, hotfixes=None):
    """Reagent changes Blizzard hotfixed before its recipe data caught up (data/hotfixes.json). A change is applied
    only while the recipe still shows the old amount (or the old reagent), so it stops by itself once the game's
    data is updated. Changes the recipes in place; returns how many reagents changed."""
    fixes = (hotfixes if hotfixes is not None else load_json(HOTFIX_FILE, {}) or {}).get("recipes") or {}
    changed = 0
    for recipe in recipes:
        fix = fixes.get(recipe.get("item")) or fixes.get(recipe.get("name"))
        if not isinstance(fix, dict):
            continue
        for reagent in recipe.get("reagents") or []:
            change = fix.get(reagent.get("name"))
            if not isinstance(change, list) or len(change) != 2:
                continue
            old, new = change
            if isinstance(old, str):   # a reagent swapped for another: ["Crystal Vial", 8925]
                reagent["name"], reagent["id"] = old, int(new)
                changed += 1
            elif reagent.get("qty") == old:
                reagent["qty"] = new
                changed += 1
    return changed


def get_recipes(token, region, config, profession):
    recipes = _get_recipes(token, region, config, profession)
    n = apply_recipe_hotfixes(recipes)
    if n:
        print(f"{profession['name']}: {n} reagent amounts set from hotfixes the game's data doesn't show yet (data/hotfixes.json).")
    return recipes


RECIPE_FIXES = ROOT / "data" / "recipe_fixes.json"


def fix_recipes(profession_data, fixes=None):
    """Amounts and materials Blizzard's web data gets wrong (data/recipe_fixes.json, from tools/recipe_check.py). A
    material is changed only while the web data still shows the old amount. What a craft makes 2 to 4 of counts as 3, with
    recipe["made"] = [2, 4]. Changes the recipes in place; returns how many."""
    fixes = fixes if fixes is not None else load_json(RECIPE_FIXES, {}) or {}
    made, materials, n = fixes.get("made") or {}, fixes.get("materials") or {}, 0
    for profession in profession_data:
        for recipe in profession["recipes"]:
            rid, changed = str(recipe.get("id")), False
            recipe.pop("made", None)
            if rid in made and made[rid][0] == recipe["name"]:
                low, high = made[rid][2]
                recipe["made"], recipe["qty"], changed = [low, high], (low + high) / 2, True
            if rid in materials and materials[rid][0] == recipe["name"]:
                for item, (name, was, now) in materials[rid][1].items():
                    here = [r for r in recipe["reagents"] if r["id"] == int(item)]
                    if sum(r["qty"] for r in here) != was:
                        continue
                    changed = True
                    if here:
                        recipe["reagents"] = [r for r in recipe["reagents"] if r not in here]
                    if now:
                        recipe["reagents"].append({"id": int(item), "name": name, "qty": now})
            n += changed
    if n:
        print(f"Recipes: {n} put right from the game's own tables (data/recipe_fixes.json).")
    return n


def fix_recipe_skills(profession_data, fixes=None):
    """What trainers in Forever ask (else the recipe item), where ours was vanilla's number. Same number: no "?" any more."""
    skills, n = (fixes if fixes is not None else load_json(RECIPE_FIXES, {}) or {}).get("skills") or {}, 0
    for profession in profession_data:
        for recipe in profession["recipes"]:
            fix = skills.get(str(recipe.get("id")))
            if fix and fix[0] == recipe["name"] and recipe.get("skill") == fix[1]:
                n += fix[1] != fix[2]
                recipe["skill"] = fix[2]
                recipe.pop("skill_note", None)
    if n:
        print(f"Recipes: {n} skill levels put right from trainers and recipe items (data/recipe_fixes.json).")
    return n


def drop_missing_recipes(profession_data, for_sale, fixes=None):
    """Recipes for items Blizzard's servers say don't exist (Season of Discovery's, or not out yet): out, unless one is for sale at any
    auction house after all (for_sale: the item ids listed anywhere this hour)."""
    gone, n = (fixes if fixes is not None else load_json(RECIPE_FIXES, {}) or {}).get("gone") or {}, 0
    for profession in profession_data:
        keep = [r for r in profession["recipes"] if (gone.get(str(r.get("id"))) or [None])[0] != r["name"] or r.get("item_id") in for_sale]
        n += len(profession["recipes"]) - len(keep)
        profession["recipes"] = keep
    if n:
        print(f"Recipes: {n} left out, for items the game doesn't have (data/recipe_fixes.json).")
    return n


RECIPES_REFRESHED = []  # professions downloaded this run


def _get_recipes(token, region, config, profession):
    """A profession's recipes, from the cache or downloaded again once a day. One profession an hour (the others wait for
    a later run, a day at most), and yesterday's when Blizzard doesn't answer: prices never wait for recipes."""
    name = profession["name"]
    cache = load_json(CACHE_DIR / f"recipes-{slug(name)}.json")
    hours = config.get("refresh_recipes_hours", 24)
    if is_fresh(cache, hours):
        print(f"{name}: using {len(cache['recipes'])} cached recipes.")
        return cache["recipes"]
    if RECIPES_REFRESHED and is_fresh(cache, 2 * hours):
        print(f"{name}: using {len(cache['recipes'])} cached recipes (new ones in a later run: {RECIPES_REFRESHED[0]} was this run's).")
        return cache["recipes"]
    try:
        recipes = download_recipes(token, region, profession)
    except UpdateError as err:
        if not is_fresh(cache, 14 * 24):
            raise
        print(f"WARNING: {err} Using the last {len(cache['recipes'])} recipes.", file=sys.stderr)
        return cache["recipes"]
    RECIPES_REFRESHED.append(name)
    return recipes


def download_recipes(token, region, profession):
    name = profession["name"]
    cache_file = CACHE_DIR / f"recipes-{slug(name)}.json"
    namespace = f"static-forever-{region}"
    profession_id = find_profession_id(token, region, namespace, name, profession.get("fallback_id"))
    recipe_list = collect_recipe_list(token, region, namespace, profession_id, name)
    if not recipe_list:
        raise UpdateError(f"{name}: no recipes were found. Forever's recipe data may not be available through the API yet.")
    print(f"{name}: downloading {len(recipe_list)} recipes...")
    began = time.time()
    found = in_parallel(lambda r: read_recipe(r[0], r[1], r[2], token, region, namespace), recipe_list)
    recipes = [r for r in found if r]
    print(f"  {len(recipes)} of {len(recipe_list)} in {time.time() - began:.0f} s")
    if not recipes:
        raise UpdateError(f"{name}: recipes were found but none had reagent data.")
    save_json(cache_file, {"fetched": time.time(), "recipes": recipes})
    return recipes


# ----------------------------------------------------------------------------
# Vendor prices
# ----------------------------------------------------------------------------
def get_vendor_prices(token, region, config, item_ids):
    cache_file = CACHE_DIR / "vendor.json"
    cache = load_json(cache_file)
    if is_fresh(cache, config.get("refresh_recipes_hours", 24)) and set(map(str, item_ids)) <= set(cache["prices"]):
        return {int(k): v for k, v in cache["prices"].items()}

    namespace = f"static-forever-{region}"
    print(f"Looking up vendor prices for {len(item_ids)} reagents...")
    prices = {}
    wanted = sorted(item_ids)
    answers = in_parallel(lambda i: api_get(f"/data/wow/item/{i}", token, region, namespace), wanted)
    for item_id, data in zip(wanted, answers):
        price = 0
        if data:
            stack = data.get("purchase_quantity") or 1
            price = (data.get("purchase_price") or 0) / max(stack, 1) / COPPER_PER_GOLD
        prices[str(item_id)] = round(price, 6)
    save_json(cache_file, {"fetched": time.time(), "prices": prices})
    return {int(k): v for k, v in prices.items()}


# ----------------------------------------------------------------------------
# Gatherer's Board (gatherables.json)
# ----------------------------------------------------------------------------
def load_gatherables():
    """Reads gatherables.json. Returns (board, item ids to price, extra vendor ids).
    board = {"sections": [{"name", "items": [{"id", "name"}]}], "smelting": [{"name", "out", "qty", "skill", "reagents"}]}"""
    raw = load_json(DATA_DIR / "gatherables.json", {}) or {}
    sections, ids, vendor_ids = [], set(), set()
    for section in raw.get("sections") or []:
        items = []
        for item in section.get("items") or []:
            try:
                item_id = int(item["id"])
            except (KeyError, TypeError, ValueError):
                continue
            items.append({"id": item_id, "name": str(item.get("name") or "")})
            ids.add(item_id)
        if items:
            sections.append({"name": str(section.get("name") or "Other"), "items": items})
    smelting = []
    for smelt in raw.get("smelting") or []:
        try:
            out = int(smelt["out"])
            reagents = [{"id": int(r["id"]), "qty": int(r.get("qty") or 1), "name": str(r.get("name") or "")}
                        for r in smelt.get("reagents") or []]
        except (KeyError, TypeError, ValueError):
            continue
        if not reagents:
            continue
        smelting.append({"name": str(smelt.get("name") or ""), "out": out, "qty": int(smelt.get("qty") or 1),
                         "skill": int(smelt.get("skill") or 0), "reagents": reagents})
        ids.add(out)
        for r in reagents:
            ids.add(r["id"])
            vendor_ids.add(r["id"])  # e.g. Coal for Steel Bars is bought from a vendor
    return {"sections": sections, "smelting": smelting}, ids, vendor_ids


# ----------------------------------------------------------------------------
# Skill needed to craft each recipe (from skill_requirements.json)
# ----------------------------------------------------------------------------
def normalize_name(name):
    return "".join(ch for ch in str(name).lower() if ch.isalnum())


def apply_skill_requirements(profession_data, config):
    """Adds recipe['skill'] (profession skill needed), recipe['skill_note'] ('unconfirmed' when the
    value was borrowed from Vanilla) and recipe['src'] (where the recipe is learned). Data: LibProfessionDB
    (MIT licence), see skill_requirements.json."""
    table = load_json(DATA_DIR / "skill_requirements.json", {}) or {}
    confirmed = ((load_json(DATA_DIR / "skill_overrides.json", {}) or {}).get("recipes")) or {}
    by_profession = table.get("professions") or {}
    ids = {p["name"].lower(): p.get("fallback_id") for p in professions_from_config(config)}
    total = matched = overridden = with_sources = 0
    methods = {"id": 0, "item": 0, "name": 0}
    for profession in profession_data:
        known = by_profession.get(str(ids.get(profession["name"].lower()))) or {}
        by_item, by_name = {}, {}
        for spell, rec in known.items():
            for key, index in ((rec.get("i"), by_item), (normalize_name(rec.get("n", "")), by_name)):
                if not key:
                    continue
                # the same item or name used by more than one recipe: do not guess
                index[key] = spell if key not in index else None
        for recipe in profession["recipes"]:
            total += 1
            recipe.pop("skill", None)
            recipe.pop("skill_note", None)
            recipe.pop("src", None)
            rec, how, spell = None, "", None
            # Blizzard recipe ids are not always the library's spell ids, so an id match only counts
            # when the crafted item or the name agrees too.
            if recipe.get("item_id") and by_item.get(recipe["item_id"]):
                spell, how = by_item[recipe["item_id"]], "item"
            if spell is None and by_name.get(normalize_name(recipe["name"])):
                spell, how = by_name[normalize_name(recipe["name"])], "name"
            if spell is None:
                same_id = known.get(str(recipe["id"]))
                if same_id and ((recipe.get("item_id") and same_id.get("i") == recipe["item_id"])
                                or normalize_name(same_id.get("n", "")) == normalize_name(recipe["name"])):
                    spell, how = recipe["id"], "id"
            rec = known.get(str(spell)) if spell is not None else None
            fixed = confirmed.get(str(spell)) if spell is not None else None
            if rec is not None and rec.get("w"):
                recipe["src"] = rec["w"]  # where the recipe is learned: trainer, vendor, quest, drop...
                with_sources += 1
            if rec is not None and isinstance(fixed, dict) and fixed.get("skill"):
                matched += 1
                overridden += 1
                methods[how] += 1
                recipe["skill"] = int(fixed["skill"])  # confirmed in game: no "unconfirmed" note
                recipe["_hand"] = True  # hand-checked numbers are never replaced by apply_game_skills
                continue
            if rec is None or not rec.get("s"):
                continue
            matched += 1
            methods[how] += 1
            recipe["skill"] = rec["s"]
            if rec.get("k") in ("borrowed", "approx"):
                recipe["skill_note"] = "unconfirmed"
    print(f"Skill requirements found for {matched} of {total} recipes "
          f"(matched by recipe id {methods['id']}, by crafted item {methods['item']}, by name {methods['name']}). "
          f"{overridden} confirmed in game. Where-to-get-it info attached to {with_sources} recipes.")


# ----------------------------------------------------------------------------
# Auction prices
# ----------------------------------------------------------------------------
def weighted_percentile(sorted_entries, fraction):
    total = sum(q for _, q in sorted_entries)
    target = total * fraction
    running = 0
    for price, quantity in sorted_entries:
        running += quantity
        if running >= target:
            return price
    return sorted_entries[-1][0]


def summarize_house(house_data, commodity_data, wanted_ids):
    """{item_id: [lowest, market, median, listings]} in gold, for the wanted items only. The middle one (still
    keyed "p25" on the site) is the market price, the cheapest 20% of units, as everywhere else on Margin
    (12/20/2026: it was the 25th percentile, a slightly different number from flips, dungeons and item pages)."""
    entries = {}
    auctions = (house_data or {}).get("auctions")
    for auction in auctions if isinstance(auctions, list) else []:
        item_id = (auction.get("item") or {}).get("id")
        buyout = auction.get("buyout")
        quantity = auction.get("quantity") or 1
        if item_id in wanted_ids and buyout:
            entries.setdefault(item_id, []).append((buyout / quantity / COPPER_PER_GOLD, quantity))
    commodities = (commodity_data or {}).get("auctions")
    for auction in commodities if isinstance(commodities, list) else []:
        item_id = (auction.get("item") or {}).get("id")
        unit_price = auction.get("unit_price")
        quantity = auction.get("quantity") or 1
        if item_id in wanted_ids and unit_price:
            entries.setdefault(item_id, []).append((unit_price / COPPER_PER_GOLD, quantity))
    result = {}
    for item_id, lst in entries.items():
        ordered = sorted(lst)
        result[str(item_id)] = [
            round(ordered[0][0], 4),
            round(weighted_percentile(ordered, 0.20), 4),
            round(weighted_percentile(ordered, 0.50), 4),
            len(ordered),
        ]
    return result


AUCTION_ITEM_FIELDS = {}  # field name -> how many listings had it (to learn how Forever marks random-bonus items)


def listing_variant(item):
    """Which version of an item a listing is, from its bonus lists ("" when it has none). Forever's auction data
    has bonus_lists and modifiers (no "rand"); modifiers are on most listings and say nothing about the version,
    so only bonus lists are used. The page only mentions versions when one item is listed in several."""
    parts = []
    if item.get("rand"):
        parts.append(f"r{item['rand']}")
    if item.get("bonus_lists"):
        parts.append("b" + ".".join(str(b) for b in sorted(item["bonus_lists"])))
    return "|".join(parts)


def collect_listings(house_data, commodity_data):
    """Every listing with a buyout, as compact rows: (auction id, item id, quantity, total buyout in copper, version)."""
    rows = []
    auctions = (house_data or {}).get("auctions")
    for auction in auctions if isinstance(auctions, list) else []:
        item = auction.get("item") or {}
        for field in item:
            AUCTION_ITEM_FIELDS[field] = AUCTION_ITEM_FIELDS.get(field, 0) + 1
        item_id = item.get("id")
        buyout = auction.get("buyout")
        if item_id and buyout:
            rows.append((auction.get("id") or 0, item_id, auction.get("quantity") or 1, int(buyout), listing_variant(item)))
    commodities = (commodity_data or {}).get("auctions")
    for auction in commodities if isinstance(commodities, list) else []:
        item_id = (auction.get("item") or {}).get("id")
        unit_price = auction.get("unit_price")
        quantity = auction.get("quantity") or 1
        if item_id and unit_price:
            rows.append((auction.get("id") or 0, item_id, quantity, int(unit_price) * quantity, ""))
    return rows


LISTING_TIME_LEFT = {}  # "ruleset:house" -> {auction id: "SHORT" / "MEDIUM" / "LONG" / "VERY_LONG"}, for sales tracking


def time_left_of(house_data, commodity_data):
    """How long each listing has left, by auction ID (Blizzard's time_left buckets). Empty if the API leaves it out."""
    out = {}
    for data in (house_data, commodity_data):
        auctions = (data or {}).get("auctions")
        for auction in auctions if isinstance(auctions, list) else []:
            if auction.get("id") and auction.get("time_left"):
                out[int(auction["id"])] = str(auction["time_left"])
    return out


HOUSE_NAMES = {}  # "ruleset:house" -> house name, used to pick the auction house cut for market flips
SNAPSHOT_SIGS = {}  # ruleset -> fingerprints of each house's listings, to spot when Blizzard's data changed
SNAPSHOT_STAMPS = {}  # ruleset -> Last-Modified headers of each house's download


def get_auction_prices(token, region, ruleset, wanted_ids, listings=None):
    """listings: optional dict that receives every buyout listing per house, keyed "ruleset:house" (for Vendor Flips)."""
    dynamic = f"dynamic-forever-{region}"
    index = api_get(f"/data/wow/ruleset/{ruleset}/auctions/", token, region, dynamic)  # trailing slash matters
    houses = (index or {}).get("auctions") or []
    if not houses:
        raise UpdateError(f"No auction houses were returned for ruleset {ruleset}. "
                          "The API may have changed, or the ruleset number in config.json is wrong.")
    prices, house_list, began, slowest = {}, [], time.time(), (0, "")
    for house in houses:
        house_id, asked = house["id"], time.time()
        print(f"Downloading auction house {house_id} ({house.get('name', '')})...")
        house_data = api_get(f"/data/wow/ruleset/{ruleset}/auctions/{house_id}", token, region, dynamic)
        commodity_data = api_get(f"/data/wow/ruleset/{ruleset}/auctions/{house_id}/commodities", token, region, dynamic)
        slowest = max(slowest, (round(time.time() - asked, 1), house_id))
        summary = summarize_house(house_data, commodity_data, wanted_ids)
        auctions = (house_data or {}).get("auctions")
        ids = [a.get("id") or 0 for a in auctions] if isinstance(auctions, list) else []
        SNAPSHOT_SIGS.setdefault(ruleset, []).append(f"{house_id}:{len(ids)}:{sum(ids) % 1000000007}")
        stamp = AUCTION_HEADERS.get(f"/data/wow/ruleset/{ruleset}/auctions/{house_id}")
        if stamp:
            SNAPSHOT_STAMPS.setdefault(ruleset, []).append(stamp)
        if listings is not None:
            listings[f"{ruleset}:{house_id}"] = collect_listings(house_data, commodity_data)
            LISTING_TIME_LEFT[f"{ruleset}:{house_id}"] = time_left_of(house_data, commodity_data)
            HOUSE_NAMES[f"{ruleset}:{house_id}"] = house.get("name", "")
        if summary:
            prices[str(house_id)] = summary
            commodities = (commodity_data or {}).get("auctions")
            count = len(ids) + (len(commodities) if isinstance(commodities, list) else 0)
            house_list.append({"id": house_id, "name": house.get("name", f"House {house_id}"), "items": len(summary),
                               "listings": count})  # how busy the house is (busy / medium / quiet on the page)
    print(f"{len(houses)} auction houses read in {time.time() - began:.0f} s (the slowest, {slowest[1]}: {slowest[0]} s).")
    if not prices:
        raise UpdateError("Auction data was downloaded but none of it matched your recipes' items.")
    return prices, house_list



# ----------------------------------------------------------------------------
# Inflated listings (12/12/2026): gold sellers launder gold by listing an everyday item (often a green) for far more
# than it's worth, e.g. Copper Chain Pants at 100g where every other market has them at 2c, and having their buyer
# purchase it. Where only a few are listed, that one listing became Margin's price (crafting profit, dungeon loot,
# gold per hour) and counted as a sale. These listings are taken out before anything else uses the auction data.
# ----------------------------------------------------------------------------
INFLATED_MAX_LISTED = 3     # items with more listings, or under 1g, need the far-off rule below: the cheapest-20% price already skips one
INFLATED_VS_MARKETS = 8.0   # 8x the middle price in the other markets, when 3 or more other markets have the item
INFLATED_MIN_MARKETS = 3
# 12/19/2026: at the quiet markets every listing can be inflated (Runecloth: all 4 at 7-10g, 5s everywhere else, which
# made Blackrock Depths read 3,162g a clear). 4 and more listed need a far bigger gap, and more markets to agree on it.
# 01/01/2027 (Zach: "Ignore them"): however many are listed (16 Scorpid Stingers at 2g, 40 copper the day before; it was 10
# at most), and from 10 silver on.
INFLATED_FAR_VS_MARKETS = 30.0
INFLATED_FAR_MIN_MARKETS = 5
INFLATED_FAR_MIN_PRICE = 1000
INFLATED_VS_VENDOR = 50.0   # otherwise: a green (or white/grey) at 50x what a vendor pays for it
INFLATED_MIN_PRICE = 10000  # copper: under 1g a listing can't launder much, and thin cheap markets jump around
INFLATED_LOG = []           # "item name at house: price vs reference" lines, for the log
INFLATED_DROPPED = {}       # house key -> auction ids taken out this run (still listed, so not sold when they go missing)
INFLATED_INFO = {}          # house key -> {item id: (cheapest copper, listings)}, shown on item pages as "left out"


def find_inflated(listings, item_info=None):
    """{house key: {item id: copper per unit at or above which a listing is inflated}} from every house's listings.
    item_info: the item cache ({id: [vendor pays, quality, name, checked]}) for items few markets have."""
    snaps = {key: market_snapshot(rows) for key, rows in listings.items()}
    by_item = {}
    for key, snap in snaps.items():
        for item_id, (price, count) in snap.items():
            by_item.setdefault(item_id, []).append((key, price, count))
    limits = {}
    for item_id, seen in by_item.items():
        for key, price, count in seen:
            few = count <= INFLATED_MAX_LISTED and price >= INFLATED_MIN_PRICE
            if price < INFLATED_FAR_MIN_PRICE:
                continue
            others = sorted(p for k, p, _ in seen if k != key and p > 0)
            cut, why = None, ""
            if len(others) >= (INFLATED_MIN_MARKETS if few else INFLATED_FAR_MIN_MARKETS):
                mid = others[len(others) // 2] if len(others) % 2 else (others[len(others) // 2 - 1] + others[len(others) // 2]) / 2
                if few or price >= mid * INFLATED_FAR_VS_MARKETS:
                    cut, why = mid * INFLATED_VS_MARKETS, f"{len(others)} other markets ~{mid / 10000:.4g}g"
            elif few:
                info = (item_info or {}).get(str(item_id))
                sell = info[0] if info else None
                quality = info[1] if info else None
                if sell and sell > 0 and quality is not None and quality <= 2:
                    cut, why = sell * INFLATED_VS_VENDOR, f"vendor pays {sell / 10000:.4g}g"
            if cut and price >= cut:
                limits.setdefault(key, {})[item_id] = cut
                INFLATED_INFO.setdefault(key, {})[item_id] = (price, count)
                name = ((item_info or {}).get(str(item_id)) or [None, None, ""])[2] or str(item_id)
                INFLATED_LOG.append(f"{name} at {key}: {price / 10000:.4g}g ({count} listed) vs {why}")
    return limits


def drop_inflated(results, listings, limits):
    """Takes the inflated listings out of the listing rows and the per-house price summaries."""
    dropped = 0
    for key, cut in limits.items():
        rows = listings.get(key)
        if not rows:
            continue
        keep, gone = [], INFLATED_DROPPED.setdefault(key, set())
        for r in rows:
            if r[1] in cut and r[3] / max(r[2], 1) >= cut[r[1]]:
                dropped += 1
                if r[0]:
                    gone.add(str(r[0]))
            else:
                keep.append(r)
        listings[key] = keep
        rid, house = key.split(":", 1)
        res = results.get(int(rid))
        summary = res[0].get(house) if res else None
        if summary is None:
            continue
        for item_id in cut:
            if str(item_id) not in summary:
                continue
            units = sorted((r[3] / max(r[2], 1) / COPPER_PER_GOLD, max(r[2], 1)) for r in keep if r[1] == item_id)
            if units:
                summary[str(item_id)] = [round(units[0][0], 4), round(weighted_percentile(units, 0.25), 4),
                                         round(weighted_percentile(units, 0.50), 4), len(units)]
            else:
                del summary[str(item_id)]
    return dropped


def clear_inflated(results, listings, item_info=None):
    """Finds them and takes them out, and looks again while there are more (3 times at most): with one house's parked price
    gone, the middle one is lower, and another house's stands out too. Returns ({house: {item: limit}}, listings taken out)."""
    limits, dropped = {}, 0
    for _ in range(3):
        more = find_inflated(listings, item_info)
        if not more:
            break
        dropped += drop_inflated(results, listings, more)
        for key, cut in more.items():
            limits.setdefault(key, {}).update(cut)
    return limits, dropped


# ----------------------------------------------------------------------------
# Vendor Flips: listings priced below what a vendor pays for the item
# ----------------------------------------------------------------------------
ITEM_CACHE = CACHE_DIR / "items.json"
FLIPS_STATE = CACHE_DIR / "flips_state.json"
QUALITY_CODES = {"POOR": 0, "COMMON": 1, "UNCOMMON": 2, "RARE": 3, "EPIC": 4, "LEGENDARY": 5, "ARTIFACT": 6, "HEIRLOOM": 7}


def get_item_info(token, region, item_ids, limit, recheck_days=7):
    """What a vendor pays for each item (copper), its quality and name. Saved in the cache and looked up
    a limited number per run, so the first few runs fill it in bit by bit.
    Returns {item id (str): [vendor pays in copper or None, quality code, name, last checked]}."""
    cache = load_json(ITEM_CACHE, {}) or {}
    items = cache.get("items") if isinstance(cache.get("items"), dict) else {}
    now = int(time.time())
    todo = [i for i in item_ids
            if str(i) not in items or (items[str(i)][0] is None and now - items[str(i)][3] > recheck_days * 86400)]
    namespace = f"static-forever-{region}"
    done = 0
    batch = todo[:max(0, int(limit))]
    answers = in_parallel(lambda i: api_get(f"/data/wow/item/{i}", token, region, namespace), batch)
    for item_id, data in zip(batch, answers):
        sell = name = None
        quality = 1
        if isinstance(data, dict):
            sell = data.get("sell_price") if isinstance(data.get("sell_price"), int) else None
            quality = QUALITY_CODES.get(((data.get("quality") or {}).get("type") or "").upper(), 1)
            name = text_of(data.get("name")) or None
        items[str(item_id)] = [sell, quality, name or "", now]
        done += 1
    save_json(ITEM_CACHE, {"items": items})
    known = sum(1 for i in item_ids if str(i) in items and items[str(i)][0] is not None)
    left = max(0, len(todo) - done)
    print(f"Item info: looked up {done} items this run. Vendor prices known for {known} of {len(item_ids)} items "
          f"seen on the auction houses" + (f"; {left} still to look up (up to {limit} per run)." if left else "."))
    return items, known, left


_RARITIES = {}


def item_quality(item_id, game, item_cache):
    """An item's rarity (0 to 5), or None when nobody knows it: the in-game scan, then data/item_quality.json (from the
    game's own files, tools/item_quality.py), then Blizzard's web data. An empty name there means Blizzard didn't know the
    item, and the 1 saved with it was only a guess: 482 items, all the raid gear too, showed as common (12/28/2026)."""
    key = str(item_id)
    row = (game or {}).get(key)
    if row and isinstance(row[1], int):
        return row[1]
    if not _RARITIES:
        for q, ids in ((load_json(DATA_DIR / "item_quality.json", {}) or {}).get("q") or {}).items():
            _RARITIES.update((str(i), int(q)) for i in ids)
        _RARITIES[""] = 0   # (read once, even when the file isn't there)
    if key in _RARITIES:
        return _RARITIES[key]
    row = (item_cache or {}).get(key)
    return row[1] if row and len(row) > 2 and row[2] and isinstance(row[1], int) else None


GAME_DATA_DIR = ROOT / "game-data"
UPLOADS_DIR = CACHE_DIR / "uploads"
UPLOADED = {"scans": [], "items": {}, "skills": {}, "stats": {}}  # filled by pull_uploads()


def pull_uploads(config):
    """Fetches players' scans from the upload service (Cloudflare Worker) and keeps them in cache/uploads/.
    Needs config.json "uploads": {"url": ...} and the GitHub secret MARGIN_PULL_KEY. Returns all stored scans."""
    settings = config.get("uploads") or {}
    url = str(settings.get("url") or "").rstrip("/")
    key = os.environ.get("MARGIN_PULL_KEY", "").strip()
    UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
    state = load_json(UPLOADS_DIR / "_state.json", {}) or {}
    since, new = state.get("since", ""), 0
    if state.get("v", 1) < 3:   # files from before node positions (v2) / disenchants and dungeon runs (v3) were read: fetch them all once more
        since = ""
    if url and key:
        try:
            for _ in range(40):
                request = urllib.request.Request(f"{url}/pull?since={urllib.parse.quote(since)}",
                                                 headers={"Authorization": f"Bearer {key}", "User-Agent": "margin-update"})
                with urllib.request.urlopen(request, timeout=60) as response:
                    page = json.load(response)
                for scan in page.get("scans") or []:
                    raw = scan.pop("raw", None)
                    try:
                        if isinstance(raw, str):   # the Worker stores the whole file; read it here
                            scan.update(parse_scan_text(raw))
                        save_json(UPLOADS_DIR / (scan["key"].replace(":", "_") + ".json"), scan)
                    except Exception as err:   # one file that can't be read is skipped, never the ones after it
                        print(f"WARNING: skipped an upload that couldn't be read: {type(err).__name__}", file=sys.stderr)
                    since = max(since, str(scan.get("key") or ""))
                    new += 1
                # The upload service's list can lag a minute behind a new upload: the next pull starts 5 minutes
                # back, so one that turns up late isn't passed over for good (a repeat just overwrites its own file)
                back = since
                m = re.fullmatch(r"scan:(\d{14})-.*", since or "")
                if m:
                    back = "scan:" + str(max(0, int(m.group(1)) - 300000)).zfill(14)
                save_json(UPLOADS_DIR / "_state.json", {"since": back, "v": 3})
                if not page.get("more"):
                    break
        except Exception as err:  # the upload service being down must never stop the update
            print(f"WARNING: could not fetch uploaded scans: {err}", file=sys.stderr)
    elif url or key:
        print("WARNING: uploads need both config.json uploads.url and the MARGIN_PULL_KEY secret.", file=sys.stderr)
    scans = []
    for path in sorted(UPLOADS_DIR.glob("scan_*.json")):
        scan = load_json(path)
        if isinstance(scan, dict) and isinstance(scan.get("items"), dict):
            scan["_path"] = path
            scans.append(scan)
    scans, pruned = prune_uploads(scans)
    for scan in scans:
        scan.pop("_path", None)
    if scans:
        print(f"Uploads: {len(scans)} player scans stored ({new} new this run" + (f", {pruned} old removed" if pruned else "") + ").")
    return scans


UPLOAD_KEEP_DAYS = 45


def prune_uploads(scans, now_ms=None):
    """Old scans are removed from cache/uploads/, except each player's newest. Every upload carries the player's
    running totals (nodes, runs, disenchants, errors) and the builders only read each player's newest file, so the
    older ones add nothing after a while; keeping them made every hourly run slower. Returns (kept, removed)."""
    now_ms = now_ms if now_ms is not None else int(time.time() * 1000)
    cutoff = now_ms - UPLOAD_KEEP_DAYS * 86400000
    newest, named = {}, {}   # named: the newest that says what name to credit (the Windows app's uploads don't)
    for scan in scans:
        who = scan.get("who") or scan.get("key")
        if who not in newest or scan.get("key", "") > newest[who].get("key", ""):
            newest[who] = scan
        if scan.get("name", "") is not None and (who not in named or scan.get("key", "") > named[who].get("key", "")):
            named[who] = scan
    keep_ids = {id(s) for s in newest.values()}
    name_ids = {id(s) for s in named.values() if s.get("name")}
    kept, removed = [], 0
    for scan in scans:
        try:
            at = int(str(scan.get("key", "")).split(":", 1)[1].split("-", 1)[0])
        except (IndexError, ValueError):
            at = now_ms
        if at < cutoff and id(scan) not in keep_ids | name_ids:
            path = scan.get("_path")
            try:
                if path:
                    Path(path).unlink()
                removed += 1
                continue
            except OSError:
                pass
        # An item scan is about 26,000 rows, and only each player's newest is read (crowd_data, build_verified): an
        # older copy keeps everything else (12/21/2026: the companion app can send many times a day).
        if scan.get("items") and id(scan) not in keep_ids:
            scan["items"] = {}
            if scan.get("_path"):
                save_json(scan["_path"], {k: v for k, v in scan.items() if k != "_path"})
        kept.append(scan)
    return kept, removed


def crowd_data(scans, own_items, own_skills, min_agree):
    """Trust rules for players' uploads. Only each player's newest scan counts. A value is used only where
    min_agree different players agree on it, and only for items and recipes missing from your own scan.
    Values that disagree with your own scan are reported in the log, not used."""
    latest = {}
    for scan in scans:
        who = scan.get("who") or scan.get("key")
        if who not in latest or scan.get("key", "") > latest[who].get("key", ""):
            latest[who] = scan
    item_votes, skill_votes, names = {}, {}, {}
    for who, scan in latest.items():
        for item_id, row in (scan.get("items") or {}).items():
            if len(row) < 7:
                continue
            value = tuple(row[:6])
            item_votes.setdefault(item_id, {}).setdefault(value, set()).add(who)
            names.setdefault((item_id, value), row[6])
        for key, row in (scan.get("skills") or {}).items():
            if len(row) < 2 or ":" not in key:
                continue
            kind, rest = key.split(":", 1)
            skill_key = (kind, rest if kind == "i" else normalize_name(rest))
            skill_votes.setdefault(skill_key, {}).setdefault((row[0], int(row[1])), set()).add(who)
    items, skills, disagree = {}, {}, []
    for item_id, options in item_votes.items():
        value, voters = max(options.items(), key=lambda kv: len(kv[1]))
        if len(voters) < min_agree:
            continue
        if item_id in own_items:
            if list(value) != own_items[item_id][:6]:
                disagree.append(item_id)
            continue
        items[item_id] = list(value) + [names[(item_id, value)]]
    for skill_key, options in skill_votes.items():
        (profession, rank), voters = max(options.items(), key=lambda kv: len(kv[1]))
        if len(voters) >= min_agree and skill_key not in own_skills:
            skills[skill_key] = (profession, rank, "players")
    return items, skills, {"players": len(latest), "disagree": disagree}


# Contributor names: blocked words (vulgarity, slurs), links and reserved names. Source list: cloudflare/name_rules.json
# (copied in here and in cloudflare/worker.js). Look-alike characters are undone first (0->o, 1->i, 3->e, 4->a, 5->s, 7->t, @->a, $->s).
NAME_RULES = {"anywhere": ["fuck", "fuk", "shit", "cunt", "bitch", "nigg", "niga", "nigr", "fagg", "faggot", "retard", "whore", "slut", "penis", "vagina", "pussy", "dildo", "porn", "nazi", "hitler", "kike", "chink", "wetback", "tranny", "gook", "beaner", "raghead", "towelhead", "kkk", "jizz", "twat", "wank", "bollock", "motherf", "asshole", "arsehole", "bastard", "dickhead", "cocksuck", "blowjob", "handjob", "molest", "pedophile", "paedophile", "incest", "killyourself", "spastic", "cumslut", "rimjob"], "whole": ["ass", "arse", "cum", "anal", "anus", "tit", "tits", "spic", "dyke", "coon", "paki", "fag", "fags", "kys", "sex", "nig", "jap", "homo", "dick", "cock", "piss", "rape", "raped", "rapist", "pedo", "paedo", "heil", "spaz", "nonce", "skank"], "reserved": ["suln", "margin", "blizzard", "admin", "administrator", "moderator", "mod", "official", "staff", "gamemaster", "gm", "support"], "links": ["http", "www", ".com", ".net", ".org", ".gg", ".io", ".tv", "discordgg"]}
_LEET = str.maketrans("013457@$!|", "oieastasii")


def _squeeze(text):
    import re
    return re.sub(r"(.)\1+", r"\1", text)


def name_problem(name, allow=(), extra_blocked=()):
    """None when a contributor name can be shown, otherwise a short reason ("word", "link" or "reserved")."""
    import re
    import unicodedata
    raw = str(name or "").strip().lower()
    if not raw or raw in {str(a).strip().lower() for a in allow or []}:
        return None
    if any(link in raw.replace(" ", "") for link in NAME_RULES["links"]):
        return "link"
    base = "".join(ch for ch in unicodedata.normalize("NFKD", raw) if not unicodedata.combining(ch)).translate(_LEET)
    letters = re.sub(r"[^a-z]", "", base)
    squeezed = _squeeze(letters)
    tokens = re.findall(r"[a-z]+", base)
    anywhere = list(NAME_RULES["anywhere"]) + [str(w).lower() for w in extra_blocked or []]
    for word in anywhere:
        if word in letters or (len(_squeeze(word)) >= 4 and _squeeze(word) in squeezed):
            return "word"
    for token in tokens:
        if token in NAME_RULES["whole"] or _squeeze(token) in NAME_RULES["whole"]:
            return "word"
    for word in NAME_RULES["reserved"]:
        if (len(word) >= 4 and word in letters) or word in tokens:
            return "reserved"
    return None


def contributors(scans, hidden, allow=(), extra_blocked=()):
    """Names players chose to be credited with (newest name per player), and the number of players who uploaded.
    Names with blocked words, links or reserved names (Suln, Margin, Blizzard, admin...) are left off, as are names
    listed in config "hide_names". config "allow_names" lets a reserved name through (for example your own)."""
    hidden = {str(n).lower() for n in hidden or []}
    latest, named = {}, {}
    for scan in sorted(scans, key=lambda x: x.get("key", "")):
        latest[scan.get("who") or scan.get("key")] = scan
        if scan.get("name", "") is not None:   # None: sent by the Windows app, which leaves the name as it was
            named[scan.get("who") or scan.get("key")] = scan
    names = []
    for scan in sorted(named.values(), key=lambda x: x.get("key", ""), reverse=True):
        name = str(scan.get("name") or "").strip()
        if name and name.lower() not in hidden and name not in names:
            problem = name_problem(name, allow, extra_blocked)
            if problem:
                print(f"Contributors: left off a name ({problem}).")
                continue
            names.append(name)
    return {"players": len(latest), "scans": len(scans), "names": names[:200]}


_LUA_ENTRY = None


def lua_items_table(text):
    """The addon's items table as {item id (str): value string}.
    WoW saves a table whose keys run 1, 2, 3... as a plain list (nil for gaps, no [id] keys), and only
    switches to [id] = "..." after the list ends, so both forms are read here.
    A dungeon run has an ["items"] table of its own (its loot, [id] = count), and WoW writes the tables in any order,
    so every one is looked at and the one with item rows is taken (12/21/2026: the first was, and scans were lost)."""
    import re
    global _LUA_ENTRY
    if _LUA_ENTRY is None:
        _LUA_ENTRY = re.compile(r'\s*(?:--[^\n]*\s*)*(?:\[(\d+)\]\s*=\s*)?(nil|"((?:[^"\\]|\\.)*)")\s*,?[ \t]*(?:--[^\n]*)?')
    best = {}
    for start in re.finditer(r'\["items"\]\s*=\s*\{', text):
        out = _lua_items_at(text, start.end())
        if len(out) > len(best):
            best = out
    return best


def _lua_items_at(text, pos):
    out, index = {}, 0
    while True:
        m = _LUA_ENTRY.match(text, pos)
        if not m or m.end() == pos:
            break
        key, raw, value = m.group(1), m.group(2), m.group(3)
        if key is None:
            index += 1
            key = str(index)
        if raw != "nil":
            out[key] = value.replace('\\"', '"').replace("\\\\", "\\")
        pos = m.end()
    return out


def game_item_row(value):
    """One addon item line ("sell,quality,ilvl,class,subclass,slot,name") as a list, or None."""
    parts = value.split(",", 6)
    if len(parts) < 7:
        return None
    try:
        return [int(parts[0]), int(parts[1]), int(parts[2]), int(parts[3]), int(parts[4]), parts[5], parts[6]]
    except ValueError:
        return None


_SKILL_ENTRY = None


def parse_scan_text(text):
    """A player's uploaded MarginScanner.lua: {"items": {id: row}, "skills": {"i:..."/"n:...": [profession, skill, source]}}."""
    import re
    global _SKILL_ENTRY
    if _SKILL_ENTRY is None:
        _SKILL_ENTRY = re.compile(r'\["([in]:(?:[^"\\]|\\.)*)"\]\s*=\s*"((?:[^"\\]|\\.)*)"')
    items = {}
    for item_id, value in lua_items_table(text).items():
        row = game_item_row(value)
        if row:
            row[6] = row[6][:100]
            items[item_id] = row
    skills = {}
    for key, value in _SKILL_ENTRY.findall(text):
        parts = value.replace('\\"', '"').split(",", 3)
        try:
            rank = int(parts[1])
        except (IndexError, ValueError):
            continue
        if len(parts) >= 3:
            skills[key.replace('\\"', '"')[:120]] = [parts[0][:30], rank, parts[2][:10]]
    seen = {}
    start = text.find('["ahSeen"] = {')
    if start != -1:
        end = text.find("}", start + 14)
        # Entries are auction IDs (modern auction house) or "item.stack.buyout" listings (WoW Forever's classic one).
        for key, when, ids in re.findall(r'\["((?:[^"\\]|\\.){1,80})"\]\s*=\s*"(\d+):([\d,.]*)"', text[start:end]):
            if any(ord(c) < 32 or ord(c) == 127 for c in key):
                continue
            seen[key.replace('\\"', '"')] = [int(when), [(i.replace(".", ":") if "." in i else int(i)) for i in ids.split(",") if i][:30]]
    # Gathering node positions (Margin Tools 1.4+, ["nodes"] = { "map,x,y,item,time", ... }): help map new zones.
    nodes = []
    start = text.find('["nodes"] = {')
    if start != -1:
        end = text.find("}", start + 13)
        for m, x, y, item, when in re.findall(r'"(\d{1,6}),(\d{1,3}(?:\.\d{1,8})?),(\d{1,3}(?:\.\d{1,8})?),(\d{1,9}),(\d{1,11})"', text[start:end]):
            nodes.append([int(m), float(x), float(y), int(item), int(when)])
            if len(nodes) >= 5000:
                break
    # Beasts skinned (["skins"] = { "map,x,y,creature,level,time,item*n+item*n", ... }): where to skin, and what they give.
    skins = []
    start = text.find('["skins"] = {')
    if start != -1:
        end = text.find("}", start + 13)
        for m, x, y, npc, level, when, got in re.findall(r'"(\d{1,6}),(\d{1,3}(?:\.\d)?),(\d{1,3}(?:\.\d)?),(\d{1,7}),(\d{1,2}),(\d{1,11}),([\d*+]{3,120})"', text[start:end]):
            items = [[int(i), int(n)] for i, n in re.findall(r"(\d{1,8})\*(\d{1,3})(?=\+|$)", got)]
            if items:
                skins.append([int(m), float(x), float(y), int(npc), int(level), int(when), items])
            if len(skins) >= 2000:
                break
    # Disenchants (["d:<item>"] = "times;mat:total:hits,..."): what Forever really gives, for the Disenchant tool.
    de = {}
    for item, times, mats in re.findall(r'\["d:(\d+)"\]\s*=\s*"(\d+);([\d:,]*)"', text):
        got = {}
        for mat, total, hits in re.findall(r"(\d+):(\d+):(\d+)", mats):
            got[mat] = [int(total), int(hits)]
        de[item] = [int(times), got]
        if len(de) >= 3000:
            break
    # Margin Tools error notes (["errors"] = { "count|version|time|message", ... }): quiet error reports.
    errors = []
    start = text.find('["errors"] = {')
    if start != -1:
        end = text.find("}", start + 14)
        for n, ver, when, msg in re.findall(r'"(\d{1,6})\|([\d.]{1,12})\|(\d{1,11})\|([^"|\\]{1,160})"', text[start:end]):
            # only what an error looks like (File.lua:123: ...): these go to a public branch, so no free text
            if not re.search(r"\.lua:\d+:", msg):
                continue
            errors.append([int(n), ver, int(when), msg.strip()])
            if len(errors) >= 20:
                break
    # Route legs followed in game (Margin Tools 1.7.5, ["legs"] = { ["route,ax,ay,bx,by"] = "slow,ok" }): legs that
    # took a long way round, for reordering routes around ridges and cliffs.
    legs = {}
    start = text.find('["legs"] = {')
    if start != -1:
        end = text.find("}", start + 12)
        for key, slow, ok in re.findall(r'\["([a-z0-9-]{1,12},\d{1,3}\.\d,\d{1,3}\.\d,\d{1,3}\.\d,\d{1,3}\.\d)"\]\s*=\s*"(\d{1,2}),(\d{1,2})"',
                                        text[start:end]):
            legs[key] = [int(slow), int(ok)]
            if len(legs) >= 300:
                break
    # What Margin Tools was used for this week (Margin Tools 1.7.23, ["usage"] = "ah:12,gold:5"): counts only.
    usage = {}
    m = re.search(r'\["usage"\]\s*=\s*"([a-z]{2,12}:\d{1,5}(?:,[a-z]{2,12}:\d{1,5}){0,40})"', text)
    if m:
        for k, v in re.findall(r"([a-z]{2,12}):(\d{1,5})", m.group(1)):
            usage[k] = int(v)
    # Auction sales from the player's mail (12/09/2026, ["sales"] = { "time,ruleset,market,item,qty,each", ... }): real
    # sales, to correct the hourly snapshot counts. Item is an id, or a name while the addon didn't know the id.
    # A ruleset over 100 is a European one (101 = EU PvP, Margin Tools 2.0.8): never to be counted in with the US ones.
    sales = []
    start = text.find('["sales"] = {')
    if start != -1:
        end = text.find("}", start + 13)
        for t, rs, mk, item, qty, each in re.findall(r'"(\d{9,11}),(\d{1,3}),([HAB?]),([A-Za-z0-9 \'\-:]{1,60}),(\d{1,4}),(\d{1,10})"',
                                                   text[start:end]):
            sales.append([int(t), int(rs), mk, item, int(qty), int(each)])
            if len(sales) >= 1000:
                break
    # The name a player chose for the dungeon leaderboards (Margin Tools 1.9, ["board"] = "Name" in gold; only there
    # when they turned "Show me on the leaderboards" on). Checked against the name rules before it's shown.
    board = None
    m = re.search(r'\["board"\]\s*=\s*"((?:[^"\\]|\\.){1,40})"', text)
    if m:
        board = re.sub(r"[^\w '\-.]", "", m.group(1), flags=re.UNICODE).strip()[:24] or None
    return {"items": items, "skills": skills, "ah_seen": seen, "nodes": nodes, "skins": skins, "de": de, "runs": parse_runs(text),
            "errors": errors, "legs": legs, "usage": usage, "sales": sales, "board": board}


def parse_runs(text):
    """Dungeon runs from a saved file (["runs"] = { { ["i"] = "Ragefire Chasm", ["secs"] = 69, ["items"] = {...}, ...}, ...}):
    [{"i": name, "id": instance id, "secs", "size", "lvl", "money", "loots", "start", "items": {item: count}}]."""
    import re
    at = text.find('["runs"] = {')
    if at == -1:
        return []
    runs, depth, block, i = [], 0, None, at + len('["runs"] = {')
    for line in text[i:].split("\n"):
        stripped = line.strip()
        if depth == 0 and stripped.startswith("}"):
            break   # end of the runs list
        if depth == 0 and stripped.startswith("{"):
            block = []
        if block is not None:
            block.append(stripped)
        depth += stripped.count("{") - stripped.count("}")
        if depth == 0 and block is not None:
            body = "\n".join(block)
            run = {}
            for key in ("secs", "size", "lvl", "money", "loots", "start", "id", "clear", "value", "pin", "pend", "cv"):
                m = re.search(r'\["' + key + r'"\]\s*=\s*(\d{1,11})\b', body)
                if m:
                    run[key] = int(m.group(1))
            m = re.search(r'\["i"\]\s*=\s*"((?:[^"\\\x00-\x1f]|\\[^\x00-\x1f]){1,60})"', body)
            if m:
                run["i"] = m.group(1)
            m = re.search(r'\["cls"\]\s*=\s*"([A-Z]{4,12})"', body)   # the class (when the player records it)
            if m:
                run["cls"] = m.group(1)
            m = re.search(r'\["house"\]\s*=\s*"((?:eu:)?\d{1,3}:\d{1,6}|eu:avg)"', body)   # the market it was priced at ("eu:1:113": Europe's)
            if m:
                run["house"] = m.group(1)
            m = re.search(r'\["w"\]\s*=\s*"((?:[^"\\\x00-\x1f]|\\[^\x00-\x1f]){1,60})"', body)   # the wing (Margin Tools 1.8.1+)
            if m:
                run["w"] = m.group(1)
            bb = re.search(r'\["b"\]\s*=\s*\{(.*?)\}', body, re.S)   # bosses killed (Margin Tools 1.5.0+)
            if bb:
                run["b"] = re.findall(r'"((?:[^"\\]|\\.){1,60})"', bb.group(1))[:20]
            pp = re.search(r'\["pt"\]\s*=\s*\{(.*?)\}', body, re.S)   # the party (12/20/2026): "Name;CLASS;flags"
            if pp:
                run["pt"] = [p.split(";") for p in re.findall(r'"([^"\\;]{2,40};[A-Z]{0,12};[a-z]{0,4})"', pp.group(1))[:5]]
            ib = re.search(r'\["items"\]\s*=\s*\{(.*?)\}', body, re.S)
            run["items"] = {k: int(v) for k, v in re.findall(r"\[(\d{1,9})\]\s*=\s*(\d{1,7})\b", ib.group(1))} if ib else {}
            if run.get("i") and run.get("secs"):
                runs.append(run)
            block = None
            if len(runs) >= 500:
                break
    return runs


ERRORS_FILE = CACHE_DIR / "addon_errors.json"   # also kept on the repo's "addon-errors" branch by the hourly workflow


def build_error_report(scans, updated):
    """Margin Tools errors players' uploads carried (quiet error reports), merged into cache/addon_errors.json:
    {"updated", "errors": [{"msg", "version", "count", "players", "first", "last"}]}, newest first, 200 at most.
    Each player counts once per error (their newest upload's count); no player names or IDs are kept."""
    latest = {}
    for scan in scans:
        who = scan.get("who") or scan.get("key")
        if not scan.get("errors"):
            continue
        if who not in latest or scan.get("key", "") > latest[who].get("key", ""):
            latest[who] = scan
    found = {}
    for scan in latest.values():
        for n, ver, when, msg in scan.get("errors") or []:
            e = found.setdefault((ver, msg), {"msg": msg, "version": ver, "count": 0, "players": 0, "first": when, "last": when})
            e["count"] += int(n)
            e["players"] += 1
            e["first"], e["last"] = min(e["first"], when), max(e["last"], when)
    report = sorted(found.values(), key=lambda e: e["last"], reverse=True)[:200]
    old = load_json(ERRORS_FILE, {}) or {}
    if report == old.get("errors"):
        return
    save_json(ERRORS_FILE, {"updated": updated, "errors": report})
    print(f"Addon error reports: {len(report)} different errors from {len(latest)} players.")


USAGE_FILE = CACHE_DIR / "addon_usage.json"   # kept beside addon_errors.json on the "addon-errors" branch


def build_usage_report(scans, updated):
    """What players use Margin Tools for (counts their uploads carried, Margin Tools 1.7.23+), by week, into
    cache/addon_usage.json: {"updated", "weeks": {"YYYY-WW": {"players", "features": {name: {"uses", "players"}}}}}.
    Each player counts once a week (their newest upload that week); no names or IDs are kept. Last 8 weeks."""
    latest = {}
    for scan in scans:
        if not scan.get("usage"):
            continue
        who = scan.get("who") or scan.get("key")
        m = re.search(r"(\d{10,14})", str(scan.get("key", "")))   # scan:<milliseconds>-<hash>
        stamp = int(m.group(1)) / 1000 if m else time.time()
        week = datetime.fromtimestamp(stamp, timezone.utc).strftime("%Y-%W")
        k = (who, week)
        if k not in latest or scan.get("key", "") > latest[k].get("key", ""):
            latest[k] = scan
    weeks = {}
    for (who, week), scan in latest.items():
        w = weeks.setdefault(week, {"players": 0, "features": {}})
        w["players"] += 1
        for name, n in (scan.get("usage") or {}).items():
            f = w["features"].setdefault(name, {"uses": 0, "players": 0})
            f["uses"] += int(n)
            f["players"] += 1
    for w in weeks.values():
        w["features"] = dict(sorted(w["features"].items(), key=lambda kv: (-kv[1]["players"], -kv[1]["uses"])))
    weeks = dict(sorted(weeks.items(), reverse=True)[:8])
    old = load_json(USAGE_FILE, {}) or {}
    if weeks == old.get("weeks"):
        return
    save_json(USAGE_FILE, {"updated": updated, "weeks": weeks})
    print(f"Addon usage: {sum(w['players'] for w in weeks.values())} player-weeks over {len(weeks)} weeks.")


# Real clear times from players' recorded runs (filled by build_verified, used by build_dungeons): a dungeon with
# 3+ runs by 2+ players gets its median clear time instead of the estimate from mob health. Same rule as the site.
REAL_RUNS, REAL_RUN_PLAYERS = 3, 2
REAL_BOSS_SHARE = 1 / 3   # a clear sets a dungeon's time only with this much of its boss list killed: its gold per run is
                          # all of its drops, and a 15 minute rush to Blackrock Depths' Emperor for 1 gold read 269g an hour (12/26/2026)
# Dungeons new to Forever (not in the CMaNGOS loot database: The Shaper's Terrace, Blackmaw Hold, 12/2026), valued
# from players' own full clears once there are as many as a real time needs: build_verified fills it, build_dungeons
# lists them. {name: {"levels", "level", "size", "bosses", "gold" (copper), "drops": {item: per clear}, "clears"}}
PLAYER_DUNGEONS = {}
REAL_DUNGEON_MINUTES = {}
# Dungeons farmed alone (12/29/2026, Zach: "track gold farm style clears"): the solo runs players uploaded, for the addon's
# Solo farms page. Kept apart from everything above: a farm skips most of the dungeon. build_verified fills it,
# build_dungeons values it at every house. {dungeon: {player: [run, ...] oldest first}}
SOLO_RUNS = {}
# The full clears by groups a dungeon's real time and real gold both come from (12/30/2026, Zach: "Strat live pulling 92 an hour
# seems off"). Until then the time was players' own and the gold the whole drop table: every one of 303 mobs killed, at the old
# game's chances, in the 32 minutes it takes people who skip a third of them. They bring home about a third of that.
# {dungeon: {player: [run, ...]}}, filled by build_verified for dungeons with enough of them.
GROUP_RUNS = {}
SOLO_BREAK = 300        # seconds outside between two runs that count at most (the reset and the walk back in)
SOLO_STOP = 900         # longer than this outside: they had stopped, and none of it counts
SOLO_LUCK = 4           # a run counts for at most this many times the dungeon's middle run: one lucky epic isn't the rate
SOLO_AN_HOUR = 5        # fresh copies of one dungeon an hour (the game's limit since 11/20/2026): nobody earns more often


def solo_farms(runs):
    """{player: [their solo runs of one dungeon, oldest first]} from a dungeon's uploaded runs ("_who" set). "_gap": the
    seconds outside before each, for the reset and the walk back. Someone who went in alone once isn't farming it."""
    rows = [r for r in runs if r.get("size") == 1 and r.get("start") and BOARD_MIN_SECS <= (r.get("secs") or 0) <= 3 * 3600
            and (r.get("items") or r.get("money"))]
    # one person sending from two places is two in _who: files that share a run are the same player's
    same, first = {}, {}

    def player(who):
        while same.get(who, who) != who:
            who = same[who]
        return who
    for r in rows:
        a, b = player(first.setdefault((r["start"], r["secs"]), r.get("_who"))), player(r.get("_who"))
        if a != b:
            same[b] = a
    per = {}
    for r in rows:
        per.setdefault(player(r.get("_who")), {})[(r["start"], r["secs"])] = dict(r)
    out = {}
    for who, rows in per.items():
        if len(rows) < 2:
            continue
        rows = sorted(rows.values(), key=lambda r: r["start"])
        for before, r in zip([None] + rows, rows):
            gap = r["start"] - before["start"] - before["secs"] if before else 0
            r["_gap"] = min(gap, SOLO_BREAK) if 0 < gap <= SOLO_STOP else 0
        out[who] = rows
    return out


def solo_numbers(per, worth):
    """[copper an hour, copper a run, minutes, runs, players] of a solo farm. worth: a run's copper. Each player counts
    once, with their own average, so one who farms it all day doesn't set it. An hour of 0: too few runs to say."""
    values = {who: [worth(r) for r in rows] for who, rows in per.items()}
    every = [v for vs in values.values() for v in vs]
    count = [0, 0, 0, len(every), len(per)]
    if len(every) < REAL_RUNS or len(per) < REAL_RUN_PLAYERS:
        return count
    cap = SOLO_LUCK * statistics.median(every)
    hour, each, mins = [], [], []
    for who, rows in per.items():
        v = sum(min(x, cap) for x in values[who]) / len(rows)
        round_trip = sum(r["secs"] + r["_gap"] for r in rows) / len(rows)
        hour.append(v * min(3600 / round_trip, SOLO_AN_HOUR))
        each.append(v)
        mins.append(statistics.median(r["secs"] for r in rows) / 60)
    return [int(statistics.median(hour)), int(statistics.median(each)), max(1, round(statistics.median(mins)))] + count[3:]


def group_numbers(per, players, one):
    """What a full clear brings a whole group home, from what each player looted in theirs: [copper, of it from the auction
    house, from vendors, coins, the drops worth the most [[item, how many a clear, copper], ...]]. one(item): what one sells for,
    and whether that's the auction house. As for farms: every player counts once, and a lucky drop is held back."""
    runs = {}
    for who, rows in per.items():
        for r in rows:
            ah = vendor = 0.0
            for item_id, n in (r.get("items") or {}).items():
                each, auction = one(item_id)
                if auction:
                    ah += each * n
                else:
                    vendor += each * n
            coins = r.get("money") or 0
            runs.setdefault(who, []).append((ah + vendor + coins, ah, vendor, coins, r.get("items") or {}))
    cap = SOLO_LUCK * statistics.median(x[0] for rows in runs.values() for x in rows)
    own, parts, counts, times = [], [0.0, 0.0, 0.0], {}, {}
    for rows in runs.values():
        held = [min(1, cap / x[0]) if x[0] else 1 for x in rows]
        own.append(sum(x[0] * f for x, f in zip(rows, held)) / len(rows))
        for k in range(3):
            parts[k] += sum(x[k + 1] * f for x, f in zip(rows, held)) / len(rows) / len(runs)
        for x, f in zip(rows, held):
            for item_id, n in x[4].items():
                counts[item_id] = counts.get(item_id, 0) + n * f / len(rows) / len(runs)
                times[item_id] = times.get(item_id, 0) + 1
    total = statistics.median(own) * players
    scale = total / sum(parts) if sum(parts) else 0
    # (one that dropped a single time says nothing about how often it does)
    top = sorted(((one(i)[0] * n * players, i, n * players) for i, n in counts.items() if times[i] > 1), reverse=True)[:6]
    return [int(total)] + [int(p * scale) for p in parts] + [[[int(i), round(n, 2), int(v)] for v, i, n in top if v > 0]]


def solo_kills(per, known):
    """[[boss, percent of runs that kill it], ...], the most killed first; every player counts the same. A name the loot
    database doesn't have needs two players (the game's language, or something odd in one file)."""
    share, who = {}, {}
    for player, rows in per.items():
        for b in {b for r in rows for b in r.get("b") or []}:
            share[b] = share.get(b, 0) + sum(b in (r.get("b") or []) for r in rows) / len(rows)
            who.setdefault(b, set()).add(player)
    out = [[b, round(100 * v / len(per))] for b, v in share.items() if b in known or len(who[b]) > 1]
    return sorted((x for x in out if x[1] >= 5), key=lambda x: (-x[1], x[0]))[:12]


# ----------------------------------------------------------------------------
# Dungeon leaderboards (1.9, 12/18/2026): fastest clear, gold per hour and gold in one run, this week and all-time
# ----------------------------------------------------------------------------
BOARD_SIZE = 10
BOARD_WEEK_START = (1, 16)   # Tuesday (Monday = 0) 16:00 UTC: 8 AM Pacific in winter, the weekly reset
BOARD_MIN_SECS = 180         # nothing clears a dungeon in under 3 minutes
BOARD_FAST_SHARE = 0.4       # a clear under 40% of the dungeon's median full clear (5+ clears known) is left out
BOARD_GOLD_TIMES = 8         # a run worth over 8x the dungeon's median run (5+ known) is left out
MARKETS_WERE = {"Gold": "PvP", "Silver": "Normal", "Copper": "RP", "Iron": "RP PvP"}   # until 12/21/2026


def market_now(name):
    """A house's name today: runs kept from before 12/21/2026 were saved as "Horde · Gold Market", until 12/23 as
    "Horde · PvP Market"; now it's "Horde · PvP"."""
    name = re.sub(r"\b(Gold|Silver|Copper|Iron) Market$", lambda m: MARKETS_WERE[m.group(1)], str(name or ""))
    return re.sub(r" Market$", "", name)


BOARD_BEST_FILE = CACHE_DIR / "leaderboard_best.json"   # all-time: every player's best per board, kept for good. The
                             # addon keeps a player's last 100 runs and old uploads are pruned, so without this an
                             # all-time record would vanish once its run dropped out of that player's file.
BOARD_BEST_KEPT = 50         # per board


def board_week_start(now):
    """The start (Unix time) of the leaderboard week holding `now`: the last Tuesday 16:00 UTC."""
    d = datetime.fromtimestamp(now, timezone.utc)
    start = d.replace(hour=BOARD_WEEK_START[1], minute=0, second=0, microsecond=0)
    start -= timedelta(days=(d.weekday() - BOARD_WEEK_START[0]) % 7)
    if start > d:
        start -= timedelta(days=7)
    return int(start.timestamp())


# Party runs (12/20/2026): one member's upload lists the whole party (Margin Tools 1.9.1+). Everyone is shown by name,
# like Raider.IO, except someone whose addon says "Show me on the leaderboards" is off (class only). A party is listed
# once Blizzard's own data knows all five characters with the classes the upload says, so made-up parties never show;
# guild, faction and ruleset come from there too.
PARTY_FILE = CACHE_DIR / "party_runs.json"      # every party run kept, for all-time boards
CHARACTER_FILE = CACHE_DIR / "characters.json"  # what Blizzard said about each name
PARTY_KEPT = 20000
PARTY_LOOKUPS = 150          # characters asked about per update
PARTY_MAX_SECS = 12 * 3600
CHARACTER_LOOKUP = None      # set by main(): name -> Blizzard's character summary, or None when there's no such one
CHARACTER_CLASS = {1: "WARRIOR", 2: "PALADIN", 3: "HUNTER", 4: "ROGUE", 5: "PRIEST", 7: "SHAMAN", 8: "MAGE", 9: "WARLOCK", 11: "DRUID"}
HIDDEN_CHARACTERS = set()    # config "hide_characters": sha256 of a lowercase name whose owner asked not to be shown


def _party_of(run, now):
    """(names, secs) of a run that can be a party run, or None."""
    import re
    pt, pin, pend = run.get("pt") or [], run.get("pin"), run.get("pend")
    if len(pt) != 5 or not pin or not pend or not run.get("clear") or pend > now + 600:
        return None
    names = [p[0].strip() for p in pt]
    if len({n.lower() for n in names}) != 5 or not all(re.fullmatch(r"[^\W\d_]+(?:[ '\-][^\W\d_]+){0,4}", n) for n in names):
        return None
    secs = pend - pin
    # the party's clock never pauses, so it can't be shorter than the uploader's own clear time (a minute's leeway)
    if not BOARD_MIN_SECS <= secs <= PARTY_MAX_SECS or secs < run["clear"] - 60:
        return None
    return names, secs


def later_wings(runs):
    """Two wings cleared in one visit (Live, then Undead): before Margin Tools 2.0 the second one's party clock still
    started at the zone-in, so it had the first wing in it. Same dungeon and the same start means the same visit: the
    later wing starts at the last boss of the one before (12/22/2026, Zach). Returns the runs, those corrected."""
    visits = {}
    for r in runs:
        if r.get("clear") and r.get("pin") and r.get("pend") and r.get("w"):
            visits.setdefault((r.get("i"), r["pin"]), []).append(r)
    starts = {}
    for rs in visits.values():
        rs.sort(key=lambda r: r["pend"])
        for before, r in zip(rs, rs[1:]):
            if r["w"] != before["w"]:
                starts[id(r)] = before["pend"]
    return [dict(r, pin=starts[id(r)]) if id(r) in starts else r for r in runs]


def build_parties(scans, dungeon_of, out, now, week):
    """Adds "party" and "guild" (fastest clears) to each dungeon's "week" and "all" in `out`:
    party: [[guild or "", faction, ruleset, [[name or "", class], ...], seconds, start, uploads that agree], ...]
    guild: [[guild, faction, ruleset, members, seconds, start, clears], ...]   (the whole party in that guild)"""
    import hashlib
    kept = load_json(PARTY_FILE, {}) or {}
    for scan in scans:
        # who sent it: their leaderboard name when they have one (the competition asks for names on), so one person
        # uploading from two internet addresses (home and phone) is one upload that agrees, not two (12/20/2026)
        board = str(scan.get("board") or "").strip().lower()
        who = ("n:" + board) if board else (scan.get("who") or scan.get("key"))
        for run in later_wings(scan.get("runs") or []):
            got = _party_of(run, now)
            if not got:
                continue
            names, secs = got
            side = "eu:" if str(run.get("house") or "").startswith("eu:") else ""   # (the same names can exist on both sides)
            base = (dungeon_of(run) if dungeon_of else run["i"]) + "|" + side + ";".join(sorted(n.lower() for n in names)) + "|"
            # the same run in another member's upload: the same five, the last boss at the same time (two minutes' leeway)
            key = next((k for k in (f"{base}{run['pend'] // 120 + o}" for o in (0, -1, 1))
                        if k in kept and abs(kept[k]["end"] - run["pend"]) <= 120), None)
            if key is None:
                key = f"{base}{run['pend'] // 120}"
                kept[key] = dict({"d": base.split("|")[0], "end": run["pend"], "ups": {}, "pt": {}}, **({"side": side} if side else {}))
            row = kept[key]
            row["ups"][who] = secs
            for name, cls, flags in run["pt"]:
                old = row["pt"].get(name.strip().lower())
                row["pt"][name.strip().lower()] = [name.strip(), cls, 1 if "h" in flags or (old and old[2]) else 0,
                                                   1 if "a" in flags or (old and old[3:] and old[3]) else 0]   # (their addon was heard)

    chars = load_json(CHARACTER_FILE, {}) or {}
    asked, fresh, failed = 0, {}, 0
    # newest runs first: this week's boards matter most
    for row in sorted(kept.values(), key=lambda r: -r["end"]):
        if "who" in row:   # settled: kept as it was then, whatever guild they're in now
            continue
        found, side = [], row.get("side", "")
        for low, (name, *_rest) in row["pt"].items():
            low = side + low
            c = chars.get(low)
            # not known yet, or last looked up before this run ended: ask. A "no such character" is asked again after
            # 6 hours, not every hour (made-up names in one upload could use every lookup, every hour, for a week)
            unknown_wait = c and not c.get("ok") and now - (c.get("at") or 0) < 6 * 3600
            if CHARACTER_LOOKUP and row["end"] > now - 7 * 86400 and (not c or not c.get("ok") or c["at"] < row["end"]) and not unknown_wait and low not in fresh and asked < PARTY_LOOKUPS and failed < 3:
                asked += 1
                try:
                    me = CHARACTER_LOOKUP(name, "eu") if side else CHARACTER_LOOKUP(name)
                except Exception as err:
                    print(f"Party boards: a character lookup failed ({type(err).__name__}); trying again next update.", file=sys.stderr)
                    me, failed = False, failed + 1   # (three: it's down, and each try can take minutes)
                if me is not False:
                    fresh[low] = chars[low] = {"at": now, "ok": bool(me)} if not me else {
                        "at": now, "ok": True, "cls": CHARACTER_CLASS.get((me.get("character_class") or {}).get("id"), ""),
                        "faction": (me.get("faction") or {}).get("name") or "",
                        "ruleset": (("EU " if side else "") + ((me.get("ruleset") or {}).get("name") or "")).strip(),   # (as its houses are named)
                        "guild": (me.get("guild") or {}).get("name") or ""}
            c = chars.get(low)
            if c and c.get("ok"):
                found.append((low[len(side):], c))
        if len(found) == 5 and all(not row["pt"][low][1] or row["pt"][low][1] == c["cls"] for low, c in found):
            one = lambda field: found[0][1][field] if len({c[field] for _l, c in found}) == 1 else ""
            row["who"] = [one("guild"), one("faction"), one("ruleset")]
            for low, c in found:
                row["pt"][low][1] = c["cls"]
    if len(kept) > PARTY_KEPT:   # the slowest of the old ones go
        old = sorted((k for k, r in kept.items() if r["end"] < week), key=lambda k: -max(kept[k]["ups"].values()))
        for k in old[:len(kept) - PARTY_KEPT]:
            del kept[k]

    listed = 0
    by_dungeon = {}
    for key, row in kept.items():
        if "who" in row:
            # the slowest time any of them uploaded: an edited file can't beat the rest of the party's
            by_dungeon.setdefault(row["d"], []).append((key.rsplit("|", 1)[0], max(row["ups"].values()), row))

    # What each player's addon last said about showing their name. It counts for every run: in a run where it wasn't
    # heard (the second wing of a visit, 12/22/2026) someone who hides was listed by name.
    said = {}
    for row in sorted(kept.values(), key=lambda r: r["end"]):
        for low, p in row["pt"].items():
            if p[2] or (p[3:] and p[3]):
                said[row.get("side", "") + low] = bool(p[2])

    def shown(row):
        order = {c: i for i, c in enumerate(("WARRIOR", "PALADIN", "DRUID", "PRIEST", "SHAMAN", "ROGUE", "HUNTER", "MAGE", "WARLOCK"))}
        people = sorted(row["pt"].values(), key=lambda p: (order.get(p[1], 99), p[0]))
        hide = lambda p: p[2] or said.get(row.get("side", "") + p[0].lower()) or hashlib.sha256(p[0].lower().encode()).hexdigest() in HIDDEN_CHARACTERS
        return [["" if hide(p) else p[0], p[1]] for p in people]

    for dname, runs in by_dungeon.items():
        mid = sorted(r[1] for r in runs)[len(runs) // 2] if len(runs) >= 5 else None
        runs = [r for r in runs if not (mid and r[1] < mid * BOARD_FAST_SHARE)]
        boards = out.setdefault(dname, {s: {"fast": [], "gph": [], "gold": []} for s in ("week", "all")})
        for span in ("week", "all"):
            pick = sorted((r for r in runs if span == "all" or r[2]["end"] - r[1] >= week), key=lambda r: (r[1], r[2]["end"]))
            best, guilds = {}, {}
            for who, secs, row in pick:   # fastest first; the same time: whoever did it first
                best.setdefault(who, (secs, row))
                g = row["who"]
                if g[0]:
                    e = guilds.setdefault(tuple(g), [secs, row, 0])
                    e[2] += 1
            boards[span]["party"] = [row["who"] + [shown(row), secs, row["end"] - secs, len(row["ups"])]
                                     for secs, row in list(best.values())[:BOARD_SIZE]]
            boards[span]["guild"] = [list(g) + [shown(row), secs, row["end"] - secs, n] for g, (secs, row, n) in list(guilds.items())[:BOARD_SIZE]]
            listed += span == "week" and len(pick)
    if kept:
        save_json(PARTY_FILE, kept)
        save_json(CHARACTER_FILE, chars)
    print(f"Party runs: {len(kept)} kept, {sum('who' in r for r in kept.values())} confirmed, {listed} this week; {asked} characters looked up.")


def board_value(run):
    """A run's value on the gold boards: the clear's (loot up to 5 minutes after the last boss, Margin Tools 1.9.1+;
    farming on after that doesn't count), else the whole run's (older versions)."""
    return run.get("cv") if run.get("cv") is not None else (run.get("value") or 0)


def build_leaderboards(scans, updated, house_names=None, dungeon_of=None, now=None):
    """site/leaderboards.json from uploaded runs. Only full clears (the addon marks them: every boss of the wing,
    "clear" = seconds from going in to the last boss). Each player (upload hash) counts once per board, with their
    best run. Runs that look impossible (under 3 minutes, under 40% of the dungeon's median clear, or over 8x its
    median value) are left out. Names only where the player opted in and the name passes the name rules; the rest
    show as "" ("A Margin player" on the page).
    {"updated", "week": start, "next": start of the next week, "dungeons": {name: {"week"|"all": {"fast"|"gph"|"gold":
     [[name, class, group size, market, value, start], ...]}}}}  value: seconds (fast) or copper (gph per hour, gold)."""
    now = int(now if now is not None else time.time())
    week = board_week_start(now)
    try:   # the same name lists as the contributors list (config uploads: allow_names, block_words, hide_names)
        up = (load_json(Path(__file__).resolve().parent / "config.json", {}) or {}).get("uploads") or {}
    except Exception:
        up = {}
    hidden = {str(n).strip().lower() for n in up.get("hide_names") or []}
    names = {}
    for scan in sorted(scans, key=lambda x: x.get("key", "")):   # each player's newest choice of name
        who = scan.get("who") or scan.get("key")
        board = str(scan.get("board") or "").strip()
        ok_name = board and board.lower() not in hidden and not name_problem(board, up.get("allow_names"), up.get("block_words"))
        names[who] = board if ok_name else ""
    clears, seen = {}, set()
    for scan in sorted(scans, key=lambda x: x.get("key", ""), reverse=True):   # (newest first: its name wins)
        who = scan.get("who") or scan.get("key")
        for run in scan.get("runs") or []:
            clear = run.get("clear")
            if not clear or not run.get("start") or run["start"] > now + 600 or clear > 6 * 3600:
                continue
            key = (run.get("start"), run.get("i"), clear)
            if key in seen:
                continue
            seen.add(key)
            name = dungeon_of(run) if dungeon_of else run["i"]
            # a dungeon's name as the game writes it (new Forever dungeons too): letters, spaces, ' : , - only
            if not re.fullmatch(r"[A-Za-z][A-Za-z' :,.\-]{1,59}", str(name)):
                continue
            clears.setdefault(name, []).append((who, run))

    def median(values):
        values = sorted(values)
        return values[len(values) // 2] if values else None

    out = {}
    best_all = load_json(BOARD_BEST_FILE, {}) or {}
    for dname in sorted(set(clears) | set(best_all)):
        runs = clears.get(dname, [])
        per = {}
        for w, r in runs:
            per.setdefault(w, []).append(r)
        mid_secs = median([median([r["clear"] for r in rs]) for rs in per.values()]) if len(runs) >= 5 else None
        mid_value = median([median([board_value(r) for r in rs]) for rs in per.values()]) if len(runs) >= 5 else None
        mid_gph = (mid_value * 3600 / max(mid_secs, 60)) if mid_secs and mid_value else None
        ok = []
        for who, r in runs:
            if r["clear"] < BOARD_MIN_SECS or (mid_secs and r["clear"] < mid_secs * BOARD_FAST_SHARE):
                continue
            if mid_value and board_value(r) > mid_value * BOARD_GOLD_TIMES:
                continue
            ok.append((who, r))
        boards = {}
        for span, pick in (("week", [x for x in ok if x[1]["start"] >= week]), ("all", ok)):
            b = {}
            for kind in ("fast", "gph", "gold"):
                if kind == "fast":
                    score = lambda r: r["clear"]
                elif kind == "gph":
                    score = lambda r: board_value(r) * 3600 / max(r["clear"], 60)
                else:
                    score = lambda r: board_value(r)
                best = {}
                for who, r in pick:
                    if kind != "fast" and not board_value(r):
                        continue
                    if who not in best or (score(r) < score(best[who]) if kind == "fast" else score(r) > score(best[who])):
                        best[who] = r
                rows = [[who, [names.get(who, ""), r.get("cls") or "", int(r.get("size") or 1),
                               (house_names or {}).get(r.get("house") or "", ""), int(round(score(r))), int(r["start"])]]
                        for who, r in best.items()]
                if span == "all":   # with every earlier best (kept by player), each player's better one
                    kept = (best_all.setdefault(dname, {})).setdefault(kind, {})
                    for who in list(kept):
                        row = kept[who]
                        bad = int(row[5] or 0) > now + 600
                        if kind == "fast":
                            bad = bad or row[4] < BOARD_MIN_SECS or bool(mid_secs and row[4] < mid_secs * BOARD_FAST_SHARE)
                        elif kind == "gold":
                            bad = bad or bool(mid_value and row[4] > mid_value * BOARD_GOLD_TIMES)
                        else:
                            bad = bad or bool(mid_gph and row[4] > mid_gph * BOARD_GOLD_TIMES / BOARD_FAST_SHARE)
                        if bad:
                            del kept[who]
                    for who, row in rows:
                        old = kept.get(who)
                        if not old or (row[4] < old[4] if kind == "fast" else row[4] > old[4]):
                            kept[who] = row
                    for who, row in kept.items():
                        row[3] = market_now(row[3])
                        if who in names:   # still uploading: the name they choose now (or none)
                            row[0] = names[who]
                    # one player from several addresses (home, a phone, a new modem) is one row: the same run, or the same
                    # name's better one; the address still uploading stays (12/26/2026: three rows of one run on every board)
                    ranked, met = sorted(kept.items(), key=lambda kv: (kv[1][4] if kind == "fast" else -kv[1][4], kv[0] not in names)), set()
                    for who, row in ranked:
                        same = {("run", row[1], row[2], row[4], row[5])} | ({("name", row[0].lower())} if row[0] else set())
                        if same & met:
                            del kept[who]
                        met |= same
                    top = sorted(kept.items(), key=lambda kv: kv[1][4], reverse=(kind != "fast"))[:BOARD_BEST_KEPT]
                    best_all[dname][kind] = dict(top)
                    rows = [[who, row] for who, row in top]
                rows.sort(key=lambda x: x[1][4], reverse=(kind != "fast"))
                b[kind] = [row for _who, row in rows[:BOARD_SIZE]]
            boards[span] = b
        out[dname] = boards
    if best_all:
        save_json(BOARD_BEST_FILE, best_all)
    try:
        build_parties(scans, dungeon_of, out, now, week)
    except Exception as err:   # (the player boards go out without them)
        print(f"WARNING: party leaderboards skipped: {err}", file=sys.stderr)
    save_json(SITE_DIR / "leaderboards.json", {"updated": updated, "week": week, "next": week + 7 * 86400, "dungeons": out})
    print(f"Leaderboards: {sum(len(r) for r in clears.values())} full clears in {len(clears)} dungeons, "
          f"{sum(1 for d in out.values() if d['week']['fast'])} with clears this week.")
    return out


def build_verified(scans, updated, house_names=None):
    """site/verified.json: what players' uploads have confirmed for WoW: Forever, for "Verified on Forever" on the site.
    Each player counts once (their newest file for running totals such as disenchants; every distinct run for dungeons).
    {"players", "scans": {"players"}, "spawns": {"spots", "players", "zones"},
     "disenchant": {"total", "players", "items": {item: {"n", "players", "mats": {mat: [total, hits]}}}},
     "dungeons": {name: {"id", "runs", "players", "mins": median, "size": median, "drops": {item: per-run}}}}"""
    latest, everyone = {}, set()
    for scan in scans:
        who = scan.get("who") or scan.get("key")
        everyone.add(who)
        if who not in latest or scan.get("key", "") > latest[who].get("key", ""):
            latest[who] = scan
    scanners = {w for w, sc in latest.items() if len(sc.get("items") or {}) >= 500}
    spots, spot_players, zones = set(), set(), set()
    for scan in scans:
        who = scan.get("who") or scan.get("key")
        for node in scan.get("nodes") or []:
            spots.add((node[0], round(node[1], 0), round(node[2], 0), node[3]))
            spot_players.add(who)
            zones.add(node[0])
    de_items, de_players, de_total = {}, set(), 0
    for who, scan in latest.items():
        for item, (times, mats) in (scan.get("de") or {}).items():
            row = de_items.setdefault(item, {"n": 0, "players": set(), "mats": {}})
            row["n"] += times
            row["players"].add(who)
            de_players.add(who)
            de_total += times
            for mat, (total, hits) in mats.items():
                m = row["mats"].setdefault(mat, [0, 0])
                m[0] += total
                m[1] += hits
    # Dungeons split into wings in Margin's table (Stratholme: Live / Undead, Dire Maul: East / West / North): a run is
    # counted for a wing when every boss it killed belongs to that one wing.
    wings = {}
    try:
        for dd in (load_json(ROOT / "dungeons" / "dungeon_loot.json", {}) or {}).get("dungeons") or []:
            if ": " in dd.get("name", ""):
                wings.setdefault(dd["name"].split(": ")[0], []).append((dd["name"], set(dd.get("bosses") or [])))
    except Exception:
        wings = {}

    def dungeon_of(run):
        name = run["i"]
        # Margin Tools 1.8.0 names the wing itself ("w"), from the bosses it saw, with the full boss lists
        w = run.get("w")
        if isinstance(w, str) and name in wings and any(w == wn for wn, _ in wings[name]):
            return w
        if name in wings and run.get("b"):
            hit = {w for w, bosses in wings[name] if bosses & set(run["b"])}
            if len(hit) == 1:
                return hit.pop()
        return name

    loot_list = (load_json(ROOT / "dungeons" / "dungeon_loot.json", {}) or {}).get("dungeons", [])
    known_loot = {d["name"].split(":")[0] for d in loot_list}
    boss_list = {d["name"]: set(d.get("bosses") or []) for d in loot_list}
    PLAYER_DUNGEONS.clear()
    runs_seen, by_dungeon = set(), {}
    for scan in sorted(scans, key=lambda x: x.get("key", ""), reverse=True):   # (newest first: it has all of that player's runs)
        who = scan.get("who") or scan.get("key")
        for run in scan.get("runs") or []:
            # one run is one run, whichever address it came from (home, then a phone: "who" is another, 12/26/2026)
            key = (run.get("start") or who, run.get("id"), run.get("i"), run.get("secs"))
            if key in runs_seen:
                continue
            runs_seen.add(key)
            d = by_dungeon.setdefault(dungeon_of(run), {"id": run.get("id"), "runs": [], "players": set()})
            d["runs"].append(dict(run, _who=who))
            d["players"].add(who)

    def median(values):
        values = sorted(v for v in values if v is not None)
        return values[len(values) // 2] if values else None

    SOLO_RUNS.clear()
    GROUP_RUNS.clear()
    for name, d in by_dungeon.items():
        # a dungeon's name as the game writes it, as on the boards; one with wings only once the wing is known
        if re.fullmatch(r"[A-Za-z][A-Za-z' :,.\-]{1,59}", str(name)) and name not in wings:
            per = solo_farms(d["runs"])
            if per:
                SOLO_RUNS[name] = per
    dungeons = {}
    for name, d in by_dungeon.items():
        runs = d["runs"]
        drops = {}
        for run in runs:
            for item, count in (run.get("items") or {}).items():
                drops[item] = drops.get(item, 0) + count
        cleared = [r for r in runs if r.get("clear") and r["clear"] >= BOARD_MIN_SECS]
        need, clears = len(boss_list.get(name) or ()) * REAL_BOSS_SHARE, len(cleared)
        whole = [r for r in cleared if len(boss_list.get(name, set()) & set(r.get("b") or [])) >= need]
        if len(whole) < clears:
            print(f"Dungeon times: {name}: {len(whole)} of {clears} clears killed a third of its bosses "
                  f"({', '.join(str(round(r['clear'] / 60)) + ' min, ' + str(len(r.get('b') or [])) for r in cleared[:12])}).")
        # a group's: someone clearing it alone says nothing about five (farms have their own numbers)
        group = {}
        for r in whole:
            if (r.get("size") or 2) > 1:
                group.setdefault(r.get("_who"), []).append(r)
        enough = sum(len(v) for v in group.values()) >= REAL_RUNS and len(group) >= REAL_RUN_PLAYERS
        cleared = [r for rows in group.values() for r in rows] if enough else whole
        timed = cleared or [r for r in runs if (r.get("secs") or 0) >= BOARD_MIN_SECS]
        own = {}   # each player's own median first, as on the leaderboards: one player farming it alone can't set the time
        for r in timed:
            own.setdefault(r.get("_who"), []).append(r.get("clear") or r.get("secs"))
        dungeons[name] = {"id": d["id"], "runs": len(runs), "players": len(d["players"]),
                          "mins": round((statistics.median([statistics.median(v) for v in own.values()]) if own else 0) / 60, 1),
                          "clears": clears,
                          "size": median([r.get("size") for r in runs]),
                          "drops": {k: round(v / len(runs), 3) for k, v in sorted(drops.items(), key=lambda kv: -kv[1])[:40]}}
        if enough and dungeons[name]["mins"] > 0:
            GROUP_RUNS[name] = group
            REAL_DUNGEON_MINUTES[name] = max(5, round(dungeons[name]["mins"]))
            dungeons[name]["group"] = len(cleared)   # (the clears its time and gold come from)
            dungeons[name]["real"] = True   # (the site and the price file only use "mins" as a clear time with this)
            if name.split(":")[0] not in known_loot:
                per = {}
                for r in cleared:
                    for item, count in (r.get("items") or {}).items():
                        per[str(item)] = per.get(str(item), 0) + count
                lvls = sorted(int(r["lvl"]) for r in cleared if isinstance(r.get("lvl"), (int, float)) and r["lvl"] > 0)
                PLAYER_DUNGEONS[name] = {
                    "levels": f"{lvls[0]}-{lvls[-1]}" if lvls else "", "level": lvls[len(lvls) // 2] if lvls else 60,
                    "size": int(median([r.get("size") for r in cleared]) or 5),
                    "bosses": int(median([len(r.get("b") or []) for r in cleared]) or 0),
                    "gold": int(median([r.get("money") or 0 for r in cleared]) or 0),
                    "drops": {k: round(v / len(cleared), 3) for k, v in per.items()}, "clears": len(cleared)}
    out = {"updated": updated, "players": len(everyone),
           "scans": {"players": len(scanners)},
           "spawns": {"spots": len(spots), "players": len(spot_players), "zones": len(zones)},
           "disenchant": {"total": de_total, "players": len(de_players),
                          "items": {k: {"n": v["n"], "players": len(v["players"]), "mats": v["mats"]} for k, v in de_items.items()}},
           "dungeons": dungeons}
    save_json(SITE_DIR / "verified.json", out)
    try:
        build_leaderboards(scans, updated, house_names, dungeon_of)
    except Exception as err:   # the leaderboards are an extra
        print(f"WARNING: leaderboards skipped: {err}", file=sys.stderr)
    print(f"Verified on Forever: {len(everyone)} players; {de_total} disenchants by {len(de_players)}; "
          f"{sum(d['runs'] for d in dungeons.values())} dungeon runs in {len(dungeons)} dungeons; {len(spots)} spawn spots.")
    return out


REALMS_FILE = Path(__file__).resolve().parent / "cache" / "realm_houses.json"


def learn_realms(scans, listings, config):
    """Which auction house belongs to which server. Players' uploads (Margin Tools 1.4.1+) carry a few auction IDs
    they saw in game with their server and faction ("Realm|Faction"); an ID found in this run's listings tells us
    that server's house. Houses come in groups of three (Alliance, Horde, Blackwater; config.json house_groups), so
    one match places the server's whole group. Kept in cache/realm_houses.json. Returns
    {realm: {"group": [house ids], "Alliance"/"Horde": house id}}."""
    known = load_json(REALMS_FILE, {}) or {}
    where = {}
    sig_houses = {}
    for key, rows in listings.items():
        house = int(key.split(":")[1])
        for row in rows:
            where[row[0]] = house
            sig_houses.setdefault(f"{int(row[1])}:{int(row[2])}:{int(row[3])}", set()).add(house)
    for sig, hs in sig_houses.items():   # a listing seen in game (item, stack, buyout) that exists at one house only
        if len(hs) == 1:
            where[sig] = next(iter(hs))
    learned = 0
    for scan in scans:
        for rf, (when, ids) in (scan.get("ah_seen") or {}).items():
            if "|" not in rf:
                continue
            votes = {}
            for i in ids:
                if i in where:
                    votes[where[i]] = votes.get(where[i], 0) + 1
            if not votes:
                continue
            house = max(votes, key=votes.get)
            entry = known.get(rf)
            if not entry or entry.get("house") != house:
                learned += 1
            known[rf] = {"house": house, "matches": votes[house], "at": int(when)}
    save_json(REALMS_FILE, known)
    groups = [list(g) for g in (config.get("house_groups") or [])]
    group_of = {h: g for g in groups for h in g}
    realms = {}
    for rf, entry in known.items():
        realm, faction = rf.rsplit("|", 1)
        house = entry["house"]
        r = realms.setdefault(realm, {})
        if house in group_of:
            r["group"] = group_of[house]
        if faction in ("Alliance", "Horde"):
            # A faction's own house is the group's Alliance or Horde house, even if this match was at Blackwater.
            g = group_of.get(house)
            r[faction] = g[0 if faction == "Alliance" else 1] if g else house
    if known:
        print(f"Servers: {len(realms)} servers matched to their auction houses ({learned} new or changed this run).")
    return realms


# ---------------------------------------------------------------- route legs players found blocked
LEG_MIN_SLOW = 2        # a leg needs at least this many slow runs (all players together) to count as blocked
LEG_PER_PLAYER = 5      # one player's runs count at most this many times each way


def build_route_legs(scans, updated):
    """Players' route legs (Margin Tools 1.7.5 times each leg between two areas next to each other on a loop) ->
    site/blocked-legs.json: legs that runs keep finding a long way round (a ridge or cliff in between), plus any
    marked by hand in routes/blocked_legs.json. Then rebuilds site/routes.json so the loops go round them.
    A leg is blocked once it has LEG_MIN_SLOW slow runs and at least twice as many slow runs as clear ones."""
    latest = {}
    for scan in sorted(scans, key=lambda x: x.get("key", "")):
        if scan.get("legs"):
            latest[scan.get("who") or scan.get("key")] = scan   # each upload carries that player's running totals
    totals = {}
    for scan in latest.values():
        for key, (slow, ok) in (scan.get("legs") or {}).items():
            t = totals.setdefault(key, [0, 0, 0])
            t[0] += min(int(slow), LEG_PER_PLAYER)
            t[1] += min(int(ok), LEG_PER_PLAYER)
            t[2] += 1
    learned = sorted(k for k, (slow, ok, _p) in totals.items() if slow >= LEG_MIN_SLOW and slow >= 2 * ok)
    manual = (load_json(Path(__file__).resolve().parent / "routes" / "blocked_legs.json", {}) or {}).get("legs") or []
    legs = sorted(set(learned) | {str(k) for k in manual})
    try:
        found = build_found(scans, updated)
    except Exception as err:   # the routes still work without them
        found = 0
        print(f"WARNING: players' node spots skipped: {err}", file=sys.stderr)
    try:
        build_found_skins(scans, updated)
        import build_skins as bs
        bs.FOUND = SITE_DIR / "found-skins.json"
        bs.write_site(SITE_DIR / "skins.json")
    except Exception as err:   # the hunting grounds still work without them
        print(f"WARNING: players' skins skipped: {err}", file=sys.stderr)
    save_json(SITE_DIR / "blocked-legs.json", {"updated": updated, "legs": legs, "learned": len(learned),
                                                "manual": len(manual), "reports": totals})
    sys.path.insert(0, str(Path(__file__).resolve().parent / "routes"))
    import build_routes as br
    if legs or found:
        br.SITE = SITE_DIR
        br.main(set(legs), stops=False)
    print(f"Route legs: {len(totals)} legs reported by {len(latest)} players; {len(learned)} learned as blocked, "
          f"{len(manual)} marked by hand.")


# ---------------------------------------------------------------- mapping zones from players' node positions
MAPPING_NEED = 40                       # distinct spawn spots a zone needs (per profession) before it gets a route
NEW_ZONES = {2548, 2482, 2652, 2521}    # Forever's new zones: Riverglades, Mount Hyjal, Shen'dralas, Zephras Isle
SAME_ZONE = {2665: 2521}                # the game has Zephras Isle's map twice, same edges
NO_HELP_ZONES = {1453, 1454, 1455, 1456, 1457, 1458, 1450}   # capital cities and Moonglade: almost no nodes
NO_HELP = {(1438, "Mining")}            # Teldrassil: no ore in the original game; not listed until a player finds some
FOUND_PER_PLAYER = 60                   # new spots one player can add to a zone's herbs or ore
SPOT_MERGE = 0.8                        # node positions closer than this (zone map %) count as one spawn spot


def newest_scans(scans):
    """{player: their newest upload} (older ones hold the same positions again)."""
    latest = {}
    for scan in scans:
        who = scan.get("who") or scan.get("key")
        if who not in latest or scan.get("key", "") > latest[who].get("key", ""):
            latest[who] = scan
    return latest


def build_found(scans, updated):
    """Herbs and ore players gathered where no spot is known yet -> site/found-nodes.json ([zone, x, y, node], nothing
    about who), which routes/build_routes.py adds to the farm routes. Returns how many."""
    sys.path.insert(0, str(Path(__file__).resolve().parent / "routes"))
    import build_routes as br
    data, grid = br.load("node_spawns.json"), br.load("zone_grid.json")
    br.pick_swap(grid, data["spawns"])
    zm = br.ZoneMap(grid)
    nodes = {k: v for k, v in br.load("nodes.json").items() if not k.startswith("_")}
    groups, _outside, _open = br.known_groups(data, nodes, zm)
    names, common = {}, Counter()                # item -> the nodes that give it; how many spots of each a zone has
    for name, v in nodes.items():
        names.setdefault(int(v[2]), []).append(name)
    for (zone, _prof), pts in groups.items():
        for _x, _y, kinds, *_ in pts:
            common.update((zone, data["types"][k]) for k in kinds)
    known = {key: br.Near(zm.yards(key[0], *zm.zone_pct(key[0], p[0], p[1])) for p in pts) for key, pts in groups.items()}
    spots, new = [], {}
    for scan in newest_scans(scans).values():
        mine = Counter()
        for m, x, y, item, _when in scan.get("nodes") or []:
            zone = SAME_ZONE.get(m, m)
            if item not in names or not (0 <= x <= 100 and 0 <= y <= 100):
                continue
            # an ore can come from several veins: the one this zone has most of
            name = max(names[item], key=lambda n: common[zone, n])
            key = (zone, nodes[name][0])
            if key not in known or mine[key] >= FOUND_PER_PLAYER:
                continue
            at = zm.yards(zone, x, y)
            if known[key].within(at, br.FOUND_NEAR) or (key in new and new[key].within(at, br.FOUND_SAME)):
                continue
            new.setdefault(key, br.Near()).add(at)
            mine[key] += 1
            spots.append([zone, x, y, name])
    save_json(SITE_DIR / "found-nodes.json", {"updated": updated, "spots": sorted(spots)})
    print(f"Found nodes: {len(spots)} spots from uploads that nothing else knows, in {len(new)} zone/profession pairs.")
    return len(spots)


SKINS_PER_PLAYER = 60                    # skins of one kind of beast that count from one player
SKIN_SAME = 30                           # yards: beasts wander, so skins that close together are one place


def build_found_skins(scans, updated):
    """Beasts players skinned -> site/found-skins.json: what each kind gave in all, and where the ones stand that
    routes/skins.json has no place for in that zone ([zone, x, y, creature]), once two players skinned one there. How many
    players, but nothing about who. routes/build_skins.py makes the hunting grounds with it. Returns how many skins counted."""
    sys.path.insert(0, str(Path(__file__).resolve().parent / "routes"))
    import build_routes as br
    zm = br.ZoneMap(br.load("zone_grid.json"))
    known = {(int(zone), int(p[0])) for zone, places in br.load("skins.json")["places"].items() for p in places}
    beasts, spots, new, there = {}, [], {}, {}
    for who, scan in newest_scans(scans).items():
        took, mine = Counter(), Counter()
        for m, x, y, npc, level, _when, got in scan.get("skins") or []:
            if took[npc] >= SKINS_PER_PLAYER:
                continue
            took[npc] += 1
            b = beasts.setdefault(npc, {"n": 0, "players": 0, "low": 0, "high": 0, "items": Counter()})
            b["n"] += 1
            b["players"] += took[npc] == 1
            if 1 <= level <= 63:
                b["low"], b["high"] = min(b["low"] or level, level), max(b["high"], level)
            for item, n in got:
                b["items"][str(item)] += min(n, 20)
            zone = SAME_ZONE.get(m, m)
            if (zone, npc) in known or zone not in zm.zones or not (0 < x < 100 and 0 < y < 100) or mine[zone] >= FOUND_PER_PLAYER:
                continue
            there.setdefault((zone, npc), set()).add(who)
            at, near = zm.yards(zone, x, y), new.setdefault((zone, npc), br.Near())
            if not near.within(at, SKIN_SAME):
                near.add(at)
                mine[zone] += 1
                spots.append([zone, x, y, npc])
    spots = [s for s in spots if len(there[s[0], s[3]]) >= 2]
    save_json(SITE_DIR / "found-skins.json", {"updated": updated, "beasts": {str(k): beasts[k] for k in sorted(beasts)}, "spots": sorted(spots)})
    total = sum(b["n"] for b in beasts.values())
    print(f"Found skins: {total} from uploads, {len(beasts)} kinds of beasts, {len(spots)} new places.")
    return total


def build_mapping(scans, game_items, updated):
    """Players' node positions (uploads) -> site/mapping.json (zones that need data, with progress) and
    site/community-routes.json (routes for zones that reached MAPPING_NEED spawn spots)."""
    sys.path.insert(0, str(Path(__file__).resolve().parent / "routes"))
    import build_routes as br
    routes = (load_json(SITE_DIR / "routes.json", {}) or {}).get("routes") or []
    have = {(r["zone_id"], r["profession"]) for r in routes}
    grid = br.load("zone_grid.json")
    spawns = br.load("node_spawns.json")
    br.pick_swap(grid, spawns["spawns"])
    zm = br.ZoneMap(grid)
    known = {k: v for k, v in br.load("nodes.json").items() if not k.startswith("_")}
    by_item = {int(v[2]): (name, v) for name, v in known.items()}

    def profession(item):
        if item in by_item:
            return by_item[item][1][0]
        row = game_items.get(str(item))
        if row and len(row) > 4 and int(row[3] or 0) == 7:
            return {9: "Herbalism", 7: "Mining"}.get(int(row[4] or 0))
        return None

    wanted = []
    for zid, z in zm.zones.items():
        if zid in NO_HELP_ZONES:
            continue
        for prof in ("Herbalism", "Mining"):
            if (zid, prof) not in have:
                wanted.append((zid, prof))
    wanted_set = set(wanted)

    latest = newest_scans(scans)
    spots = {}      # (zone, prof) -> [[x, y, {node names}, {players}]]

    def add(key, x, y, name, who):
        group = spots.setdefault(key, [])
        for sp in group:
            if abs(sp[0] - x) <= SPOT_MERGE and abs(sp[1] - y) <= SPOT_MERGE:
                sp[2].add(name)
                sp[3].add(who)
                return
        group.append([x, y, {name}, {who}])

    for m, x, y, name in br.forever_spots():   # known from Forever itself, before any upload
        if name in known and (m, known[name][0]) in wanted_set:
            add((m, known[name][0]), x, y, name, None)
    for who, scan in latest.items():
        for m, x, y, item, _when in scan.get("nodes") or []:
            m = SAME_ZONE.get(m, m)
            prof = profession(item)
            if not prof or (m, prof) not in wanted_set:
                continue
            add((m, prof), x, y, by_item[item][0] if item in by_item else item, who)

    zones_out = {}
    for zid, prof in wanted:
        if (zid, prof) in NO_HELP and not spots.get((zid, prof)):
            continue
        z = zones_out.setdefault(zid, {"id": zid, "name": zm.zones[zid]["name"], "new": zid in NEW_ZONES, "needs": {}})
        group = spots.get((zid, prof), [])
        players = set().union(*[sp[3] for sp in group]) - {None} if group else set()
        z["needs"][prof] = {"spots": len(group), "players": len(players)}

    # Community routes: zones that reached MAPPING_NEED spots.
    community, names, shapes = [], {}, {}
    zr = None
    for (zid, prof), group in spots.items():
        if len(group) < MAPPING_NEED:
            continue
        rect = zm.zones[zid]
        types, nodes = [], dict(known)
        pts = []
        for x, y, items, _who in group:
            kinds = []
            for item in items:
                name = item
                if item not in known:
                    row = game_items.get(str(item))
                    name = (row[6] if row and len(row) > 6 and row[6] else f"Item {item}")
                    nodes.setdefault(name, [prof, 1, item, 4 if prof == "Herbalism" else 1.5])
                if name not in types:
                    types.append(name)
                kinds.append(types.index(name))
            py = rect["ay"] + x / 100 * (rect["by"] - rect["ay"])
            px = rect["ax"] + y / 100 * (rect["bx"] - rect["ax"])
            wx, wy = (py, px) if zm.swap else (px, py)
            pts.append((wx, wy, kinds, 0.35))
        r = br.build_route(pts, types, nodes)
        if not r:
            continue
        r["waypoints"] = [list(zm.zone_pct(zid, wx, wy)) for wx, wy in r["waypoints"]]
        r.update({"id": f"{zid}-{prof[0].lower()}", "zone": rect["name"], "zone_id": zid, "profession": prof,
                  "community": True, "spots": len(group)})
        community.append(r)
        for t in types:
            names[t] = {"profession": nodes[t][0], "skill": nodes[t][1], "item": nodes[t][2], "yield": nodes[t][3]}
        shapes[str(zid)] = zm.outline(zid)

    for r in community:   # zones that just got their route show it as done
        zones_out[r["zone_id"]]["needs"][r["profession"]]["route"] = r["id"]
    order = sorted(zones_out.values(), key=lambda z: (not z["new"], -sum(n["spots"] for n in z["needs"].values()), z["name"]))
    save_json(SITE_DIR / "mapping.json", {"updated": updated, "need": MAPPING_NEED, "zones": order})
    save_json(SITE_DIR / "community-routes.json", {"updated": updated, "routes": community, "nodes": names, "shapes": shapes})
    total = sum(len(g) for g in spots.values())
    print(f"Mapping: {total} spawn spots seen by players in {len(spots)} zone/profession pairs that need data; "
          f"{len(community)} community routes.")


# ---------------------------------------------------------------- how fast crafted items sell ("Sells fast")
TURNOVER_FILE = CACHE_DIR / "turnover.json"


def track_turnover(listings, data, updated):
    """How quickly crafted items' listings disappear, per house. Each run compares the auction IDs listed now with
    the last run's: an ID that's gone was bought (or cancelled or expired, which this can't tell apart). Keeps a
    slow-moving average of listings up and listings gone per hour, so turnover hours = listings / gone per hour.
    Writes site/turnover.json {"ruleset:house": {item id: hours}} for items with at least a day of history."""
    import time as _time
    crafted = {int(r["item_id"]) for p in data.get("professions") or [] for r in p.get("recipes") or [] if r.get("item_id")}
    state = load_json(TURNOVER_FILE, {}) or {}
    now = _time.time()
    hours = (now - state.get("at", 0)) / 3600
    prev = state.get("prev") or {}
    stats = state.get("stats") or {}
    if hours < 0.5:   # hand-started runs right after an hourly one: nothing new to compare yet
        # but the site still needs the file: a run that skipped it published a site with no turnover.json (12/17/2026)
        _write_turnover(stats, updated)
        return
    usable = hours <= 3   # after a long gap, start comparing afresh
    alpha = 0.08
    cur = {}
    for key, rows in listings.items():
        by_item = {}
        for row in rows:
            if int(row[1]) in crafted:
                by_item.setdefault(str(row[1]), set()).add(int(row[0]))
        cur[key] = {item: sorted(ids) for item, ids in by_item.items()}
        if prev.get(key) and _short_house(prev.get(key), cur[key]):   # an empty hour, not a sell-out
            cur[key] = prev[key]
            continue
        if not usable:
            continue
        before = prev.get(key) or {}
        hs = stats.setdefault(key, {})
        for item in set(before) | set(by_item):
            was, now_ids = set(before.get(item) or []), by_item.get(item, set())
            gone_per_hour = len(was - now_ids) / hours
            up = len(now_ids)
            st = hs.get(item)
            if st is None:
                hs[item] = [up, gone_per_hour, 1]
            else:
                st[0] += alpha * (up - st[0])
                st[1] += alpha * (gone_per_hour - st[1])
                st[2] += 1
    save_json(TURNOVER_FILE, {"at": now, "prev": cur, "stats": stats})
    _write_turnover(stats, updated)


def _write_turnover(stats, updated):
    out = {}
    for key, hs in stats.items():
        for item, (up, gone, runs) in hs.items():
            if runs < 24 or up < 0.3:
                continue
            out.setdefault(key, {})[item] = round(min(up / gone, 999), 1) if gone > 0.01 else 999
    save_json(SITE_DIR / "turnover.json", {"updated": updated, "houses": out})
    print(f"Sell speed: tracking {sum(len(h) for h in stats.values())} crafted item/house pairs; "
          f"{sum(len(h) for h in out.values())} with a day of history.")


# ---------------------------------------------------------------- how many of each item sell per day ("Sold per day")
SALES_STATE = CACHE_DIR / "sales_state.json"   # last run's listings, to compare with
SALES_FILE = CACHE_DIR / "sales.json"          # the daily history (also published as site/sales.json)
SALES_DAYS = 28
SALES_SHOWN = 14   # the site's own files: its bars show 14 days and its averages are over 7
SALES_METHOD = 4   # 4: stacks reposted cheaper aren't sales either (12/10/2026); 3: expiries, relisted gear, cancels
SALES_TZ = "America/Los_Angeles"   # days run midnight to midnight Pacific (US server time)


def publish_sales(hist):
    """site/sales.json (everything: the next run and the item pages read it) and site/sales/<ruleset>-<house>.json,
    one market each with the last 14 days, which is what a visitor's page downloads (12/18/2026)."""
    save_json(SITE_DIR / "sales.json", hist)
    folder = SITE_DIR / "sales"
    folder.mkdir(parents=True, exist_ok=True)
    n = len(hist.get("days") or [])
    # (a list as long as the days is one number a day; anything else is left as it is)
    last = lambda v: v[-SALES_SHOWN:] if isinstance(v, list) and len(v) == n else v
    head = {k: last(v) for k, v in hist.items() if k != "houses"}
    for key, rows in (hist.get("houses") or {}).items():
        if rows and re.fullmatch(r"\d{1,3}:\d{1,6}", str(key)):
            save_json(folder / (str(key).replace(":", "-") + ".json"), dict(head, houses={key: {i: last(v) for i, v in rows.items()}}))


def sales_day(ts):
    try:
        from zoneinfo import ZoneInfo
        return datetime.fromtimestamp(ts, ZoneInfo(SALES_TZ)).strftime("%Y-%m-%d")
    except Exception:
        return datetime.fromtimestamp(ts, timezone.utc).strftime("%Y-%m-%d")


def count_sold(before, now_qty, now_full=None, stack_relists=True):
    """Units sold between two runs for one item at one house. before: {auction id: [quantity, time left, price each,
    version]}, now_qty: {auction id: quantity}, now_full: the current listings like before (for new listings' prices;
    without it, new pieces are matched by count only). Cancelled listings can't be told apart from sold ones for
    certain, so the result is an estimate; it replaced a count that read gear 20-80x too high (12/10/2026).
    - Expired: a whole listing gone that had under 2 hours left (SHORT or MEDIUM) most likely ran out. Hourly
      snapshots see most listings in their last 2 hours, so counting MEDIUM ones as sold made expiries read as sales.
    - Stacks, cheapest first: when an older listing is still there untouched, anything pricier that vanished meanwhile
      was cancelled (relisted cheaper), not bought. A listing priced exactly at the cutoff still counts as sold.
    - Gear, cheapest first: within one version of an item (random suffixes are separate versions), buyers take the
      cheapest. A piece gone while a cheaper one of the same version is still listed was cancelled, not bought.
    - Gear, relisted: a piece gone in the same hour a new piece of the same version went up at about its price or
      less (an undercut) is the seller reposting, not a sale. A new piece priced well above it is a restock after a
      real sale, so it doesn't cancel one. 6 robes reposted every hour read as about 140 sales a day before.
    - Stacks, relisted (12/10/2026, stack_relists): a whole stack gone in the same hour a new stack of the same size
      went up at about its price or less is the seller reposting (an undercut war), not a sale. Rune Thread read about
      5,000 a day with 20 listed. A part of a stack bought (its quantity went down) is always a sale."""
    stackable = any(v and v[0] > 1 for v in before.values()) or any(q > 1 for q in now_qty.values())
    if stackable:
        untouched = [v[2] for aid, v in before.items() if len(v) > 2 and v[2] and now_qty.get(aid) == v[0]]
        cutoff = min(untouched) if untouched else None
        sold = 0
        gone = []   # [quantity, price] of whole stacks that may have sold
        for aid, v in before.items():
            qty, left = v[0], v[1]
            price = v[2] if len(v) > 2 else None
            if cutoff is not None and price and price > cutoff:
                continue
            if aid in now_qty:
                sold += max(0, qty - now_qty[aid])
            elif left not in ("SHORT", "MEDIUM"):
                sold += qty
                gone.append([qty, price or 0])
        if stack_relists and gone and now_full:
            for aid, v in now_full.items():
                if aid in before:
                    continue
                qty, price = v[0], (v[2] if len(v) > 2 else 0)
                # the cheapest gone stack of this size this new one could be a repost of: at most 2% under its price
                fits = [g for g in gone if g[0] == qty and (not price or not g[1] or g[1] >= price * 0.98)]
                if fits:
                    g = min(fits, key=lambda g: g[1])
                    gone.remove(g)
                    sold -= qty
        return max(0, sold)

    def version(v):
        return v[3] if len(v) > 3 and v[3] else ""
    # gear: per version, the cheapest still listed, and the pieces that went
    still = {}
    for aid, v in before.items():
        if aid in now_qty and len(v) > 2 and v[2]:
            ver = version(v)
            still[ver] = min(still.get(ver, v[2]), v[2])
    gone = {}   # version -> [price, ...] of pieces that may have sold
    for aid, v in before.items():
        if aid in now_qty or v[1] in ("SHORT", "MEDIUM"):
            continue
        price = v[2] if len(v) > 2 else 0
        ver = version(v)
        if price and ver in still and price > still[ver]:
            continue   # a cheaper one of this version is still up: cancelled
        gone.setdefault(ver, []).append(price or 0)
    sold = sum(len(p) for p in gone.values())
    if now_full is None:   # no prices for the new pieces: each new one cancels one gone one
        return max(0, sold - sum(1 for aid in now_qty if aid not in before))
    for aid, v in now_full.items():
        if aid in before:
            continue
        ver, price = version(v), (v[2] if len(v) > 2 else 0)
        prices = gone.get(ver)
        if not prices:
            continue
        # the cheapest gone piece this new one could be a repost of: at most 2% under the new price, or unknown prices
        fits = [p for p in prices if not price or not p or p >= price * 0.98]
        if fits:
            prices.remove(min(fits))
            sold -= 1
    return max(0, sold)




SALES4_FILE = CACHE_DIR / "sales_v4.json"   # the count with stack relists, run beside method 3 until it has enough hours
SALES4_READY_HOURS = 12   # then it becomes the main count (method 4), so the site never goes without numbers


def _sales_hour(h, today, hours):
    """Adds a run's hours to a history (a new day starts a new column); returns the number of days."""
    days, hrs = h["days"], h.setdefault("hours", [0] * len(h["days"]))
    if not days or days[-1] != today:
        days.append(today)
        hrs.append(0)
        for items in h["houses"].values():
            for series in items.values():
                series.append(0)
    hrs[-1] = round(min(24, hrs[-1] + hours), 2)
    return len(days)


def _sales_trim(h):
    """Keeps SALES_DAYS days."""
    extra = len(h["days"]) - SALES_DAYS
    if extra > 0:
        del h["days"][:extra]
        del h["hours"][:extra]
        for key in list(h["houses"]):
            items = h["houses"][key]
            for item in list(items):
                items[item] = items[item][extra:]
                if not any(items[item]):
                    del items[item]


def recover_sales_history(config):
    """If the cache was lost (GitHub drops caches unused for 7 days), take the history back from the live site."""
    site = (config.get("site_url") or "").rstrip("/")
    if not site:
        return None
    try:
        with urllib.request.urlopen(site + "/sales.json?v=" + str(int(time.time())), timeout=30) as resp:
            hist = json.loads(resp.read().decode("utf-8"))
        if isinstance(hist.get("days"), list) and isinstance(hist.get("houses"), dict):
            print(f"Sales: cache was empty, recovered {len(hist['days'])} days of history from the live site.")
            return hist
    except Exception as err:
        print(f"Sales: no saved history to recover ({err}); starting fresh.")
    return None


def _short_house(before, now_items):
    """True when a house has under a fifth of the auctions it had last run (and had at least 50)."""
    def count(items):
        return sum(len(v) for v in (items or {}).values())
    was = count(before)
    return was >= 50 and count(now_items) < was * 0.2


def track_sales(listings, item_ids, config, updated, now=None):
    """Estimated units sold per item, per auction house, per day. Each run compares the listings with the last run's
    (see count_sold) and adds what sold to today's total. Keeps SALES_DAYS days. Writes site/sales.json:
    {"days": [dates], "hours": [hours of data each day], "houses": {"ruleset:house": {item id: [sold each day]}}}.
    "hours" says how much of each day was watched (24 = the whole day), so a day with gaps reads as a low count."""
    now = time.time() if now is None else now
    wanted = {int(i) for i in item_ids}
    state = load_json(SALES_STATE, {}) or {}
    hist = load_json(SALES_FILE, None) if SALES_FILE.exists() else None
    if not isinstance(hist, dict) or not isinstance(hist.get("days"), list):
        hist = recover_sales_history(config) or {"days": [], "hours": [], "houses": {}}
    trial = None
    if hist.get("method") == 3:   # stack relists counted as sales: the new count runs beside it until it has enough
        trial = load_json(SALES4_FILE, None) if SALES4_FILE.exists() else None
        if not isinstance(trial, dict) or trial.get("rules") != 1:
            trial = {"rules": 1, "days": [], "hours": [], "houses": {}}
        if sum(trial.get("hours") or []) >= SALES4_READY_HOURS:
            print(f"Sales: switched to the count with stack relists ({sum(trial['hours']):.1f} hours of it).")
            hist = {"days": trial["days"], "hours": trial["hours"], "houses": trial["houses"], "method": SALES_METHOD}
            trial = None
            save_json(SALES_FILE, hist)   # before the trial file goes, so a quick second run can't start it over
            try:
                SALES4_FILE.unlink()
            except OSError:
                pass
    elif hist.get("method") != SALES_METHOD:
        print("Sales: counting method changed, starting the history again.")
        hist = {"days": [], "hours": [], "houses": {}}
    hist["method"] = SALES_METHOD if trial is None else 3
    hours = (now - state.get("at", 0)) / 3600
    if hours < 0.5 and state.get("prev"):   # hand-started run right after an hourly one: compare with the older run later
        publish_sales(hist)
        return
    usable = hours <= 3 and bool(state.get("prev"))   # after a long gap, start comparing afresh

    cur = {}
    for key, rows in listings.items():
        lefts = LISTING_TIME_LEFT.get(key) or {}
        by_item = {}
        for row in rows:
            item = int(row[1])
            if item in wanted and row[0]:
                each = int(row[3] or 0) // max(int(row[2]), 1) if len(row) > 3 else 0   # row[3] is the whole listing's price
                by_item.setdefault(str(item), {})[str(row[0])] = [int(row[2]), lefts.get(int(row[0]), ""), each,
                                                                  str(row[4]) if len(row) > 4 and row[4] else ""]
        cur[key] = by_item
    # A house that came back empty or nearly so this hour (Blizzard's error, a missing page) didn't sell out: its
    # listings from last run are kept to compare with next time, and it counts no sales this hour.
    for key in list(cur):
        before_items = (state.get("prev") or {}).get(key)
        if before_items and _short_house(before_items, cur[key]):
            print(f"Sales: {key} came back with too few listings this hour; not counted.")
            cur[key] = before_items

    if usable:
        today = sales_day(now)
        n = _sales_hour(hist, today, hours)
        n4 = _sales_hour(trial, today, hours) if trial is not None else 0
        relists = hist["method"] == 4
        for key, items_now in cur.items():
            before_items = state["prev"].get(key)
            if before_items is None:
                continue   # a house that wasn't downloaded last run
            if items_now is before_items:
                continue   # (kept from last run: see above)
            house = hist["houses"].setdefault(key, {})
            hidden = INFLATED_DROPPED.get(key) or set()   # still listed, only taken out as inflated: not a sale
            for item in set(before_items) | set(items_now):
                before = {aid: v for aid, v in (before_items.get(item) or {}).items() if aid not in hidden}
                now_qty = {aid: v[0] for aid, v in (items_now.get(item) or {}).items()}
                full = items_now.get(item) or {}
                sold = count_sold(before, now_qty, full, stack_relists=relists)
                if sold:
                    series = house.setdefault(item, [0] * n)
                    series[-1] += sold
                if trial is not None:
                    sold4 = count_sold(before, now_qty, full, stack_relists=True)
                    if sold4:
                        series = trial["houses"].setdefault(key, {}).setdefault(item, [0] * n4)
                        series[-1] += sold4
        _sales_trim(hist)
        if trial is not None:
            _sales_trim(trial)
    if trial is not None:
        save_json(SALES4_FILE, trial)
    hist["updated"] = updated
    hist["timezone"] = SALES_TZ
    save_json(SALES_STATE, {"at": now, "prev": cur})
    save_json(SALES_FILE, hist)
    publish_sales(hist)
    tracked = sum(len(h) for h in hist["houses"].values())
    print(f"Sales: {len(hist['days'])} days recorded; {tracked} item/house pairs have sold something"
          + ("" if usable else " (this run starts a new comparison)") + ".")


def load_game_items():
    """Item details recorded in the game by the Margin Scanner addon (game-data/*.lua, the addon's SavedVariables file).
    Several files can be uploaded (for example from friends); the newest scan wins for each item.
    Returns ({item id (str): [vendor pays copper, quality, item level, class id, subclass id, equip slot, name]}, newest scan time)."""
    import re
    items, stamps, newest = {}, {}, 0
    for path in sorted(GAME_DATA_DIR.glob("*.lua")) if GAME_DATA_DIR.exists() else []:
        text = path.read_text(encoding="utf-8", errors="replace")
        found = re.search(r'\["scanned"\]\s*=\s*(\d+)', text)
        scanned = int(found.group(1)) if found else 0
        newest = max(newest, scanned)
        count = 0
        for item_id, value in lua_items_table(text).items():
            row = game_item_row(value)
            if row is None:
                continue
            if scanned >= stamps.get(item_id, -1):
                items[item_id], stamps[item_id] = row, scanned
                count += 1
        when = datetime.fromtimestamp(scanned, timezone.utc).strftime("%Y-%m-%d") if scanned else "unknown date"
        print(f"Game scan: read {count} items from game-data/{path.name} (scanned {when}).")
    for item_id, row in UPLOADED["items"].items():
        items.setdefault(item_id, row)
    return items, newest


def load_game_skills():
    """Recipe skill levels recorded by the Margin Scanner addon: from trainer windows and recipe item tooltips.
    Returns {("i", crafted item id) or ("n", normalized recipe name): (profession, skill, source)}. Trainer numbers win."""
    import re
    skills = {}
    pattern = re.compile(r'\["([in]):((?:[^"\\]|\\.)*)"\]\s*=\s*"((?:[^"\\]|\\.)*)"')
    for path in sorted(GAME_DATA_DIR.glob("*.lua")) if GAME_DATA_DIR.exists() else []:
        text = path.read_text(encoding="utf-8", errors="replace")
        for kind, key, value in pattern.findall(text):
            parts = value.replace('\\"', '"').split(",", 3)
            if len(parts) < 3:
                continue
            try:
                rank = int(parts[1])
            except ValueError:
                continue
            k = (kind, key if kind == "i" else normalize_name(key.replace('\\"', '"')))
            old = skills.get(k)
            if old is None or (parts[2] == "trainer" and old[2] != "trainer"):
                skills[k] = (parts[0], rank, parts[2])
    for k, value in UPLOADED["skills"].items():
        skills.setdefault(k, value)
    return skills


def apply_game_skills(profession_data):
    """In-game skill levels replace the borrowed library numbers (and clear the "?"). Hand-checked numbers stay."""
    skills = load_game_skills()
    total = matched = trainer = players = 0
    for profession in profession_data:
        for recipe in profession["recipes"]:
            hand = recipe.pop("_hand", False)
            total += 1
            if not skills or hand:
                continue
            found = None
            if recipe.get("item_id"):
                found = skills.get(("i", str(recipe["item_id"])))
            if found is None or found[0] != profession["name"]:
                found = skills.get(("n", normalize_name(recipe["name"])))
            if found is None or found[0] != profession["name"]:
                continue
            recipe["skill"] = found[1]
            recipe.pop("skill_note", None)
            matched += 1
            trainer += found[2] == "trainer"
            players += found[2] == "players"
    if skills:
        print(f"Game scan: skill levels from the game for {matched} of {total} recipes "
              f"({trainer} from trainers, {players} from players' uploads, {matched - trainer - players} from recipe items). "
              f"{len(skills)} recipe skills in the scan files.")


def load_no_vendor():
    """no_vendor.json: items vendors will not buy in Forever even though the game lists a price. {item id (str): note}"""
    raw = load_json(DATA_DIR / "no_vendor.json", {}) or {}
    items = raw.get("items") if isinstance(raw.get("items"), dict) else {}
    return {str(k): str(v) for k, v in items.items()}


def find_flips(listings, items, settings):
    """Builds site/flips.json: the best flips per house right now, plus items that keep showing up below vendor price."""
    no_vendor = load_no_vendor()
    min_profit = int(settings.get("min_profit_copper", 100))
    per_house = int(settings.get("per_house", 75))
    repeat_days = float(settings.get("repeat_days", 7))
    now = int(time.time())
    state = load_json(FLIPS_STATE, {}) or {}
    first_seen = state.get("first_seen") if isinstance(state.get("first_seen"), dict) else {}
    sightings = state.get("sightings") if isinstance(state.get("sightings"), dict) else {}
    new_first_seen, houses, used_items, total = {}, {}, set(), 0
    for key, rows in listings.items():
        found, best_by_item = [], {}
        for auction_id, item_id, quantity, buyout, variant in rows:
            info = items.get(str(item_id))
            if not info or not info[0] or str(item_id) in no_vendor:
                continue
            confirmed = len(info) > 4 and bool(info[4])
            if settings.get("_confirmed_only") and not confirmed:
                continue
            profit = info[0] * quantity - buyout
            if profit < min_profit:
                continue
            seen_key = f"{key}:{auction_id}:{item_id}"
            seen = first_seen.get(seen_key, now)
            new_first_seen[seen_key] = seen
            found.append([item_id, quantity, buyout, info[0], seen, 1 if confirmed else 0, variant])
            best_by_item[item_id] = max(best_by_item.get(item_id, 0), profit)
        total += len(found)
        found.sort(key=lambda r: -(r[3] * r[1] - r[2]))
        for item_id, profit in best_by_item.items():
            entry = sightings.setdefault(f"{key}:{item_id}", [])
            if not entry or now - entry[-1][0] > 1800:  # one sighting per hourly run
                entry.append([now, profit])
        houses[key] = {"now": found[:per_house]}
        used_items.update(r[0] for r in found[:per_house])
    # Items that keep showing up cheap at a house (seen in several runs over the last few days).
    cutoff = now - repeat_days * 86400
    for skey in list(sightings):
        sightings[skey] = [s for s in sightings[skey] if s[0] >= cutoff]
        if not sightings[skey]:
            del sightings[skey]
    repeat = {}
    for skey, entries in sightings.items():
        if len(entries) < 3:
            continue
        rid, house, item_id = skey.split(":")
        if item_id in no_vendor:
            continue
        info = items.get(item_id)
        if settings.get("_confirmed_only") and not (info and len(info) > 4 and info[4] and info[0]):
            continue  # seen cheap before the game scan, but its vendor price is not checked in game
        repeat.setdefault(f"{rid}:{house}", []).append(
            [int(item_id), len(entries), entries[-1][0], max(p for _, p in entries)])
    for key, rows in repeat.items():
        rows.sort(key=lambda r: (-r[1], -r[3]))
        houses.setdefault(key, {"now": []})["repeat"] = rows[:per_house]
        used_items.update(r[0] for r in rows[:per_house])
    save_json(FLIPS_STATE, {"first_seen": new_first_seen, "sightings": sightings})
    names = {str(i): [items[str(i)][2], items[str(i)][1]] for i in used_items if str(i) in items}
    print(f"Vendor Flips: {total} listings below vendor price (at least {min_profit} copper profit) "
          f"across {len(listings)} auction houses.")
    return {"min_profit": min_profit, "repeat_days": repeat_days, "houses": houses, "items": names,
            "no_vendor": [no_vendor[k] for k in sorted(no_vendor)]}


MARKET_FILE = CACHE_DIR / "market.json"
ADDON_LISTINGS = None   # this run's listings per house, for the addon's auction ID fingerprints
ADDON_VENDOR = {}       # reagents a vendor sells -> its price (copper each): the addon's profit and shopping list use it


def house_cut(key, default_cut):
    """Neutral (goblin) houses take 15%, faction houses the configured cut."""
    name = HOUSE_NAMES.get(key, "").lower()
    return 0.15 if any(word in name for word in ("blackwater", "neutral", "goblin")) else default_cut


def market_key(item_id, variant):
    """Market flips keep a separate normal price for each version of an item (random suffixes such as
    "of the Eagle" sell for very different prices), keyed "12031~b12740"; items with one version use the id."""
    return f"{item_id}~{variant}" if variant else item_id


def market_snapshot(rows, by_version=False):
    """Per item in one house: (market price in copper, number of listings). The market price is the unit price
    at which the cheapest 20% of the units for sale are available (quantity-weighted), like the price you could
    actually sell at. Listings asking far more than that (often never sold) don't pull it up.
    by_version: one entry per version of an item (see market_key) instead of per item."""
    per_item = {}
    for _, item_id, quantity, buyout, *rest in rows:
        q = max(quantity, 1)
        k = market_key(item_id, rest[0] if rest else "") if by_version else item_id
        per_item.setdefault(k, []).append((buyout / q, q))
    out = {}
    for item_id, units in per_item.items():
        units.sort()
        total = sum(q for _, q in units)
        target, acc, price = total * 0.2, 0, units[0][0]
        for unit, q in units:
            acc += q
            price = unit
            if acc >= target:
                break
        out[item_id] = (price, len(units))
    return out


MARKET_MIN_TODAY = 0.7   # today's median must be at least 70% of the normal price for a listing to count as a flip


MARKET_MOVERS = {}       # house key -> {"up": [...], "down": [...], "out": [...]}, filled by market_flips
MOVER_MIN_PRICE = 2000   # copper: ignore items normally worth under 20 silver
MOVER_MIN_CHANGE = 0.3   # 30% above or below the normal price
MOVER_MAX_UP = 4.0       # over +400% is one odd listing, not a move: dropped before the list is cut to 20
MOVER_MAX_DOWN = -0.95   # under -95% likewise


def market_movers(snapshots, known, items, now, min_days):
    """Per house: items whose market price today is far above or below their normal price ("up"/"down": item id,
    normal, today, listed now), and items normally listed often that have none listed right now ("out": item id,
    normal, usual listings). Only items with enough history (same rules as market flips), no item versions or grays."""
    out = {}
    for skey, entry in known.items():
        key, _, mkey = skey.rpartition(":")
        if "~" in mkey or not snapshots.get(key):   # (a house with nothing this hour: not a sell-out)
            continue
        typical, count, first, avg_listings, last_seen = entry
        if count < 24 or now - first < min_days * 86400 or avg_listings < 3 or typical < MOVER_MIN_PRICE:
            continue
        info = items.get(mkey) if items else None
        if info and info[1] == 0:
            continue
        house = out.setdefault(key, {"up": [], "down": [], "out": []})
        today = snapshots[key].get(int(mkey)) if mkey.isdigit() else None
        if today is None:
            if avg_listings >= 5 and now - last_seen <= 2 * 86400:
                house["out"].append([int(mkey), int(typical), round(avg_listings, 1)])
            continue
        price, listed = today
        if listed < 2:
            continue
        change = price / typical - 1
        if change > MOVER_MAX_UP or change < MOVER_MAX_DOWN:
            continue
        if change >= MOVER_MIN_CHANGE:
            house["up"].append([int(mkey), int(typical), int(price), listed])
        elif change <= -MOVER_MIN_CHANGE:
            house["down"].append([int(mkey), int(typical), int(price), listed])
    for house in out.values():
        house["up"].sort(key=lambda r: -(r[2] / r[1]))
        house["down"].sort(key=lambda r: r[2] / r[1])
        house["out"].sort(key=lambda r: -(r[1] * r[2]))
        for k in house:
            house[k] = house[k][:20]
    return out


def market_flips(listings, items, config, settings):
    """Listings far below an item's normal price at that house, to buy and resell at the auction house.
    The normal price is a rolling average of each hour's median listing price (cache/market.json).
    Returns (houses, status); the normal prices are updated after the deals are found, so a crash or
    an odd listing in this run never counts toward the price it is compared with."""
    now = int(time.time())
    discount = float(settings.get("min_discount", 25)) / 100
    min_listings = float(settings.get("min_listings", 3))
    min_days = float(settings.get("min_days", 2))
    min_profit = int(settings.get("min_profit_copper", 5000))
    per_house = int(settings.get("per_house", 75))
    half_life = float(settings.get("half_life_hours", 72))
    alpha_floor = 1 - 0.5 ** (1 / max(half_life, 1))
    cache = load_json(MARKET_FILE, {}) or {}
    known = cache.get("items") if isinstance(cache.get("items"), dict) else {}
    snapshots = {key: market_snapshot(rows, by_version=True) for key, rows in listings.items()}
    # 2 Dec 2026: the normal price switched from the median listing to the cheapest-20% market price. Restart each
    # known item's normal price from today's market price, keeping its history count and first-seen date.
    # 3 Dec 2026: versions of an item (random suffixes) got their own normal prices; they start learning now.
    if cache.get("basis") not in ("p20", "p20v"):
        for key, snapshot in snapshots.items():
            for item_id, (price, _n) in snapshot.items():
                entry = known.get(f"{key}:{item_id}")
                if entry:
                    entry[0] = price
        cache["basis"] = "p20v"
    started = int(cache.get("started") or now)
    last_run = int(cache.get("last") or 0)
    default_cut = float(config.get("ah_cut", 0.05))
    houses, deals_total = {}, 0

    for key, rows in listings.items():
        cut = house_cut(key, default_cut)
        found = []
        for auction_id, item_id, quantity, buyout, variant in rows:
            mkey = market_key(item_id, variant)
            entry = known.get(f"{key}:{mkey}")
            if not entry:
                continue
            info = items.get(str(item_id)) if items else None
            if info and info[1] == 0:
                continue      # gray items only sell to vendors
            typical, count, first, avg_listings = entry[0], entry[1], entry[2], entry[3]
            if count < 24 or now - first < min_days * 86400 or avg_listings < min_listings or typical <= 0:
                continue
            # A real flip is cheap against the normal price AND against today's market price. If today's price
            # is itself far below "normal", the market has moved (or the normal price is off): not a flip.
            now_median = (snapshots[key].get(mkey) or (0, 0))[0]
            if now_median < typical * MARKET_MIN_TODAY:
                continue
            unit = buyout / max(quantity, 1)
            if unit > min(typical, now_median) * (1 - discount):
                continue
            profit = quantity * typical * (1 - cut) - buyout
            if profit < min_profit:
                continue
            found.append([item_id, quantity, buyout, int(round(typical)), round(avg_listings, 1), int(profit), variant])
        found.sort(key=lambda r: -r[5])
        deals_total += len(found)
        if found:
            houses[key] = [r[:5] + [r[6]] for r in found[:per_house]]

    MARKET_MOVERS.clear()
    MARKET_MOVERS.update(market_movers(snapshots, known, items, now, min_days))

    # Learn from this run: at most once per half hour, so hand-started runs do not count twice.
    if now - last_run >= 1800:
        for key, snapshot in snapshots.items():
            for item_id, (p25, listed) in snapshot.items():
                skey = f"{key}:{item_id}"
                entry = known.get(skey)
                if not entry:
                    known[skey] = [p25, 1, now, float(listed), now]
                    continue
                count = entry[1] + 1
                alpha = max(1 / count, alpha_floor)
                # Learn in proportion (log scale) and ignore one-run spikes beyond 3x either way, so a few
                # odd hours (a lone overpriced listing as the median) can't inflate the normal price.
                if count > 6 and entry[0] > 0:
                    p25 = min(max(p25, entry[0] / 3), entry[0] * 3)
                if entry[0] > 0 and p25 > 0:
                    entry[0] = math.exp(math.log(entry[0]) + alpha * (math.log(p25) - math.log(entry[0])))
                else:
                    entry[0] = entry[0] + alpha * (p25 - entry[0])
                entry[3] = entry[3] + alpha * (listed - entry[3])
                entry[1], entry[4] = count, now
                # Rounding keeps the saved file small.
                entry[0], entry[3] = round(entry[0], 1), round(entry[3], 2)
        # Items unseen for 14 days are forgotten.
        for skey in [k for k, v in known.items() if now - v[4] > 14 * 86400]:
            del known[skey]
        last_run = now
    save_json(MARKET_FILE, {"started": started, "last": last_run, "basis": "p20v", "items": known})
    ready = sum(1 for v in known.values() if v[1] >= 24 and now - v[2] >= min_days * 86400 and v[3] >= min_listings)
    status = {"tracked": len(known), "ready": ready, "started": started, "min_days": min_days,
              "min_discount": int(round(discount * 100)), "min_listings": min_listings, "min_profit": min_profit}
    print(f"Market flips: {deals_total} listings at least {status['min_discount']}% below their normal price. "
          f"Normal prices tracked for {len(known)} item/house pairs, {ready} with enough history.")
    return houses, status


BONUS_NAMES_FILE = DATA_DIR / "bonus_names.json"   # bonus id -> suffix ("of the Eagle"), read from the game by Margin Tools


def version_names(listings):
    """Names for the versions listed today: {"b12740": "of the Eagle"}. The suffixes come from bonus_names.json
    (filled from players' games); versions without a known name are left out and shown as "a version" on the page."""
    names = load_json(BONUS_NAMES_FILE, {}) or {}
    out = {}
    for rows in listings.values():
        for row in rows:
            v = row[4]
            if not v or v in out:
                continue
            parts = [names.get(b) for b in v.split("|")[-1].lstrip("b").split(".") if names.get(b)]
            if parts:
                out[v] = " ".join(parts)
    return out


def build_disenchant(listings, config, updated):
    """site/disenchant.json for the Disenchant section (see disenchant.py)."""
    import disenchant
    if not listings:
        return
    game, _scanned = load_game_items()
    default_cut = float(config.get("ah_cut", 0.05))
    settings = config.get("disenchant") or {}
    out, cheap = disenchant.build(game, listings, market_snapshot, lambda key: house_cut(key, default_cut),
                                  min_profit=int(settings.get("min_profit_copper", 2000)),
                                  per_house=int(settings.get("per_house", 75)))
    out["updated"] = updated
    save_json(SITE_DIR / "disenchant.json", out)
    print(f"Disenchant: {len(out['items'])} green, blue and purple items from the game scans, "
          f"{cheap} listings below their disenchant value across {len(out['houses'])} houses.")


def build_flips(token, region, config, listings, updated):
    settings = config.get("flips") or {}
    if settings.get("enabled", True) is False or not listings:
        return
    counts = {}
    for rows in listings.values():
        for row in rows:
            counts[row[1]] = counts.get(row[1], 0) + 1
    if AUCTION_ITEM_FIELDS:
        varied = sum(1 for rows in listings.values() for row in rows if row[4])
        print("Auction data: item fields seen: " + ", ".join(f"{k} ({v})" for k, v in sorted(AUCTION_ITEM_FIELDS.items()))
              + f". {varied} listings are a specific version of an item (random bonus or similar).")
    # Most-listed items are looked up first; the rest follow over the next runs.
    item_ids = sorted(counts, key=lambda i: -counts[i])
    try:
        game, game_scanned = load_game_items()
    except Exception as err:  # a damaged upload must not stop the update
        print(f"WARNING: game-data files skipped: {err}", file=sys.stderr)
        game, game_scanned = {}, 0
    # Items the game already told us about do not need Blizzard's (sometimes wrong) web data.
    items, known, left = get_item_info(token, region, [i for i in item_ids if str(i) not in game],
                                       settings.get("lookups_per_run", 1500))
    # One view: [vendor pays, quality, name, checked, confirmed in game]. The game wins over the web data.
    merged = {}
    for item_id in item_ids:
        key = str(item_id)
        if key in game:
            g = game[key]
            merged[key] = [g[0] or None, g[1], g[6], 0, True]
        elif key in items:
            merged[key] = list(items[key][:4]) + [False]
    confirmed_count = sum(1 for i in item_ids if str(i) in game)
    confirmed_only = settings.get("confirmed_only", bool(game))
    flips = find_flips(listings, merged, dict(settings, _confirmed_only=confirmed_only))
    flips.update({"updated": updated, "known": known + confirmed_count, "seen": len(item_ids), "left": left,
                  "game": {"items": len(game), "confirmed": confirmed_count, "scanned": game_scanned,
                           "confirmed_only": confirmed_only, "missing": len(item_ids) - confirmed_count}})
    if game:
        print(f"Game scan: in-game vendor prices for {confirmed_count} of {len(item_ids)} items on the auction houses. "
              + ("Vendor flips only use in-game prices." if confirmed_only else "Unconfirmed prices are still shown.")
              + f" {len(item_ids) - confirmed_count} items on the auction houses are not in the game scan"
              + (" (time for a fresh /margin scan)." if len(item_ids) - confirmed_count > 200 else "."))
    items = merged
    try:
        market_houses, market_status = market_flips(listings, items, config, config.get("market") or {})
        for rows in market_houses.values():
            for r in rows:
                info = items.get(str(r[0]))
                if info:
                    flips["items"].setdefault(str(r[0]), [info[2], info[1]])
        flips["market"] = {"houses": market_houses, "status": market_status}
        for lists in MARKET_MOVERS.values():
            for rows in lists.values():
                for r in rows:
                    info = items.get(str(r[0]))
                    if info:
                        flips["items"].setdefault(str(r[0]), [info[2], info[1]])
        flips["movers"] = MARKET_MOVERS
        flips["versions"] = version_names(listings)
    except Exception as err:  # market flips are an extra on top of an extra
        print(f"WARNING: Market flips skipped: {err}", file=sys.stderr)
    save_json(SITE_DIR / "flips.json", flips)


# ----------------------------------------------------------------------------
# Item icons and quality colours for the page (site/icons.json)
# ----------------------------------------------------------------------------
ICON_CACHE = CACHE_DIR / "icons.json"
ICON_HOST = "https://render.worldofwarcraft.com/"  # the page's security settings allow images from here only


def icon_addresses():
    """{item id: icon address after ICON_HOST}, from site/icons.json, else from the lookups kept in the cache. The item pages are
    made before this run's icons.json, so on the server it's always the cache, which has whole addresses and when each was looked up
    (read as if it were icons.json until 12/29/2026: no item page had an icon)."""
    ready = load_json(SITE_DIR / "icons.json", None) or {}
    if ready.get("host") == ICON_HOST and ready.get("icons"):
        return ready["icons"]
    kept = (load_json(ICON_CACHE, None) or {}).get("icons") or {}
    return {i: v[0][len(ICON_HOST):] for i, v in kept.items() if isinstance(v, list) and v and str(v[0]).startswith(ICON_HOST)}


def build_icons(token, region, config, data):
    """Writes site/icons.json: {"icons": {item id: icon address}, "q": {item id: quality 0-5}} for every item the page
    can show. Icon addresses come from Blizzard's item media (looked up a batch per run and kept in cache/icons.json);
    quality comes from item_quality(); an item nobody knows is left out (the page shows it in plain text)."""
    settings = config.get("icons") or {}
    if settings.get("enabled", True) is False:
        return
    ids = set()
    for profession in data["professions"]:
        for recipe in profession["recipes"]:
            if recipe.get("item_id"):
                ids.add(int(recipe["item_id"]))
            ids.update(int(r["id"]) for r in recipe["reagents"])
    for section in (data.get("gather") or {}).get("sections") or []:
        ids.update(int(item["id"]) for item in section["items"])
    flips = load_json(SITE_DIR / "flips.json", {}) or {}
    ids.update(int(i) for i in (flips.get("items") or {}))
    dungeons = load_json(SITE_DIR / "dungeons.json", {}) or {}
    ids.update(int(i) for i in (dungeons.get("items") or {}))
    crates = load_json(SITE_DIR / "crates.json", {}) or {}
    ids.update(int(i) for i in (crates.get("items") or {}) if str(i).isdigit())
    raid = load_json(SITE_DIR / "raid.json", {}) or {}
    ids.update(int(i) for i in (raid.get("items") or {}) if str(i).isdigit())
    # every item in the price history (the Market search can show any of them)
    names = load_json(SITE_DIR / "history" / "names.json", {}) or {}
    ids.update(int(i) for i in (names.get("items") or {}) if str(i).isdigit())

    cache = load_json(ICON_CACHE, {}) or {}
    icons = cache.get("icons") if isinstance(cache.get("icons"), dict) else {}
    now = int(time.time())
    todo = [i for i in sorted(ids) if str(i) not in icons
            or (icons[str(i)][0] == "" and now - icons[str(i)][1] > 7 * 86400)]  # retry missing ones weekly
    namespace = f"static-forever-{region}"
    limit = int(settings.get("lookups_per_run", 600))
    done, odd_hosts = 0, set()

    def lookup(item_id):
        media = api_get(f"/data/wow/media/item/{item_id}", token, region, namespace)
        for asset in (media or {}).get("assets") or []:
            if asset.get("key") == "icon" and isinstance(asset.get("value"), str):
                return asset["value"]
        return ""

    # Six at a time: one by one, 600 lookups took 13 minutes of the hourly run (8 Dec); Blizzard allows far more.
    from concurrent.futures import ThreadPoolExecutor
    batch = todo[:max(0, limit)]
    with ThreadPoolExecutor(max_workers=int(settings.get("lookup_threads", 6))) as pool:
        futures = [(item_id, pool.submit(lookup, item_id)) for item_id in batch]
        stopped = False
        for item_id, fut in futures:
            if stopped:
                fut.cancel()
                continue
            try:
                found = fut.result()
            except UpdateError as err:
                print(f"WARNING: icon lookup stopped: {err}", file=sys.stderr)
                stopped = True
                continue
            if found and not found.startswith(ICON_HOST):
                odd_hosts.add(found.split("/")[2] if "//" in found else found[:40])
                found = ""
            icons[str(item_id)] = [found, now]
            done += 1
    save_json(ICON_CACHE, {"icons": icons})
    if odd_hosts:
        print(f"WARNING: some icons are on another server ({', '.join(sorted(odd_hosts))}); the page cannot load those yet.",
              file=sys.stderr)

    try:
        game, _ = load_game_items()
    except Exception:
        game = {}
    item_cache = (load_json(ITEM_CACHE, {}) or {}).get("items") or {}
    quality = {}
    for item_id in ids:
        known = item_quality(item_id, game, item_cache)
        if known is not None:
            quality[str(item_id)] = known
    out = {str(i): icons[str(i)][0][len(ICON_HOST):] for i in ids if str(i) in icons and icons[str(i)][0]}
    save_json(SITE_DIR / "icons.json", {"host": ICON_HOST, "icons": out, "q": quality})
    left = sum(1 for i in ids if str(i) not in icons)
    print(f"Icons: {len(out)} of {len(ids)} items have an icon ({done} looked up this run"
          + (f", {left} still to look up" if left else "") + f"). Quality known for {len(quality)}.")


# ----------------------------------------------------------------------------
# Snapshot timing log: when does Blizzard publish new auction data?
# ----------------------------------------------------------------------------
# ----------------------------------------------------------------------------
# Price file for the Margin Tools addon (site/addon-prices.json; release.py turns it into Prices.lua)
# ----------------------------------------------------------------------------
# ---- 1.9: what the addon's item search, Moving today and tooltips need (12/18/2026)
ADDON_HIST_ITEMS = 500       # per house: the busiest items get a 10-day line, listed and sold a day in the item search
ADDON_HIST_SOLD = 500        # ... and the items that sell the most units: Runecloth, ore and herbs had no line (12/19/2026),
                             # pricey gear and recipes filled the list
ADDON_HIST_DAYS = 10
MOVE_FLOOR = 0.05            # a move is flagged when it's bigger than the item's own usual day-to-day swing ...
MOVE_SWING_TIMES = 2.5       # ... times this (and at least the floor)
MOVE_DEFAULT = 0.10          # under 5 days of history to judge the swing by: 10%
MOVE_MIN_SWINGS = 5
MOVE_MIN_LISTED = 5          # listed today and yesterday: thinner markets jump around without anything happening
MOVE_MIN_PRICE = 2000        # copper, both days: items under 20s double and halve without anything happening (12/18)
MOVE_CLASSES = {0, 3, 5, 7}  # consumables, gems, reagents, trade goods: what hotfixes and farming move. Gear, recipes,
                             # cards and books swing 2-4x a day on a handful of listings (seen 12/18/2026: 300 a house)


def move_threshold(prices, today_index):
    """How big a change in an item's price is news, from its own history: 2.5 times its usual (median) day-to-day
    change over the days before today, never under 5%. With fewer than 5 day-to-day changes to go by, 10%."""
    swings = []
    lo = max(1, today_index - ADDON_HIST_DAYS + 1)
    for i in range(lo, today_index):
        a, b = prices[i - 1], prices[i]
        if a and b:
            swings.append(abs(b / a - 1))
    if len(swings) < MOVE_MIN_SWINGS:
        return MOVE_DEFAULT
    swings.sort()
    mid = len(swings) // 2
    median = swings[mid] if len(swings) % 2 else (swings[mid - 1] + swings[mid]) / 2
    return max(MOVE_FLOOR, MOVE_SWING_TIMES * median)


def addon_pick_ids(best, versioned=()):
    """{house: [item id, ...]}: the items in today's best flips and crafts (site/best.json), which get a history line in
    the addon's price file. Flips of items with random suffixes ("of the Eagle") are left out: the history is of the
    plain item, not of the version for sale (`versioned`: "house:item id" of the items that have versions)."""
    out = {}
    for house, b in (best or {}).items():
        ids = []
        for kind, at in (("flips", 4), ("crafts", 5)):
            for row in (b or {}).get(kind) or []:
                item_id = row[at] if len(row) > at else 0
                if not item_id or (kind == "flips" and f"{house}:{item_id}" in versioned):
                    continue
                if item_id not in ids:
                    ids.append(item_id)
        out[house] = ids
    return out


def addon_item_extras(normal, order, house_keys, sales, now=None, classes=None, picked=None):
    """From the price history (cache/price_history) and sales.json, for the addon:
    moves: {house: "id:yesterday:today,..."}: materials and consumables (MOVE_CLASSES, from the game scan; `classes`
           item id -> class id) with a Solid normal price, MOVE_MIN_LISTED+ listed today and yesterday, whose price
           since yesterday moved more than their own usual swing (move_threshold);
    hist:  {house: "id:sold:here:all:cheapest house index:cheapest price:p1/p2/...;..."} for the ADDON_HIST_ITEMS
           busiest items (order: busiest first), the ADDON_HIST_SOLD that sell the most units a day, and every item in
           this house's moves and today's best flips and crafts (`picked`, from addon_pick_ids), each once. An item with
           no price in those days has no row. Sold a day (blank if unknown), listed here and at every market today, the
           cheapest market today (1-based in house_keys) and the last ADDON_HIST_DAYS daily prices (0 = none);
    ids:   every item id in either (for the names list)."""
    today = day_number(now if now is not None else time.time())
    first_day = today - ADDON_HIST_DAYS + 1
    want = set()
    for house in house_keys:
        want.update(str(i) for i in (normal.get(house) or {}))
    days = (sales or {}).get("hours") or []
    def sold_a_day(house, item_id):
        row = ((sales or {}).get("houses") or {}).get(house, {}).get(item_id)
        if not row or not days:
            return None
        k = len(row)
        watched = sum(days[max(0, k - 7):k]) or 0
        return sum(row[max(0, k - 7):k]) / watched * 24 if watched >= 12 else None
    best_sellers = {}   # house -> item ids, most units a day first (plain items only: no "of the Eagle" versions)
    for house in house_keys:
        rates = [(sold_a_day(house, i) or 0, i) for i in ((sales or {}).get("houses") or {}).get(house, {}) if i.isdigit()]
        rates = sorted((r for r in rates if r[0] > 0), key=lambda r: (-r[0], int(r[1])))
        best_sellers[house] = [i for _rate, i in rates[:ADDON_HIST_SOLD]]
        want.update(best_sellers[house])
        want.update(str(i) for i in (picked or {}).get(house) or [])
    series = {}   # item id -> {house: (start, prices, counts)}
    for n in range(PRICE_HISTORY_SHARDS):
        shard = _load_shard(PRICE_HISTORY_DIR / f"{n}.json") or {}
        for item_id, by_house in (shard.get("items") or {}).items():
            if item_id in want:
                series[item_id] = by_house
    def day_value(ser, day):
        start, prices, counts = ser
        i = day - start
        return (prices[i], counts[i]) if 0 <= i < len(prices) else (0, 0)
    index = {h: i + 1 for i, h in enumerate(house_keys)}
    moves, hist, ids = {}, {}, set()
    for house in house_keys:
        cells = []
        for item_id, norm in (normal.get(house) or {}).items():
            if str(norm).endswith("f"):
                continue   # Fair: too little history or too few listed to call a move
            if classes is not None and classes.get(str(item_id)) not in MOVE_CLASSES:
                continue
            ser = (series.get(str(item_id)) or {}).get(house)
            if not ser:
                continue
            start, prices, counts = ser
            t_i = today - start
            if t_i < 1 or t_i >= len(prices):
                continue
            now_p, now_n, before, before_n = prices[t_i], counts[t_i], prices[t_i - 1], counts[t_i - 1]
            if not (now_p and before) or now_n < MOVE_MIN_LISTED or before_n < MOVE_MIN_LISTED:
                continue
            if now_p < MOVE_MIN_PRICE or before < MOVE_MIN_PRICE:
                continue
            change = now_p / before - 1
            if change > MOVER_MAX_UP or change < MOVER_MAX_DOWN:
                continue   # one odd listing, not a move
            if abs(change) >= move_threshold(prices, t_i):
                cells.append((abs(change), int(item_id), int(before), int(now_p)))
        cells.sort(reverse=True)
        if cells:
            moves[house] = ",".join(f"{i}:{b}:{p}" for _c, i, b, p in cells[:300])
            ids.update(i for _c, i, _b, _p in cells[:300])
        rows = []
        picks = [str(i) for i in (order.get(house) or [])[:ADDON_HIST_ITEMS]] + best_sellers[house]
        picks += [str(i) for _c, i, _b, _p in cells[:300]] + [str(i) for i in (picked or {}).get(house) or []]
        for item_id in dict.fromkeys(picks):   # each once, in this order
            by_house = series.get(str(item_id)) or {}
            ser = by_house.get(house)
            if not ser:
                continue
            line = [day_value(ser, d)[0] for d in range(first_day, today + 1)]
            if not any(line):
                continue
            here = day_value(ser, today)[1]
            total, cheap = 0, None
            for other, oser in by_house.items():
                if other not in index:
                    continue
                p, c = day_value(oser, today)
                total += c
                if p and c and (cheap is None or p < cheap[1]):
                    cheap = (index[other], p)
            sold = sold_a_day(house, str(item_id))
            sold_text = "" if sold is None else str(int(round(sold)))
            ci, cp = cheap if cheap else ("", "")
            rows.append(f"{int(item_id)}:{sold_text}:{int(here)}:{int(total)}:{ci}:{cp}:" + "/".join(str(int(v)) for v in line))
            ids.add(int(item_id))
        if rows:
            hist[house] = ";".join(rows)
    return moves, hist, ids


def addon_boards():
    """This week's leaderboards for the addon's dungeon list: {dungeon: {"fast"|"gph"|"gold": [[name, value], ...]}}
    (name "" = a player who didn't opt in; value seconds or copper), from site/leaderboards.json written earlier."""
    lb = load_json(SITE_DIR / "leaderboards.json", {}) or {}
    out = {}
    for name, d in (lb.get("dungeons") or {}).items():
        week = d.get("week") or {}
        b = {k: [[str(r[0]), int(r[4])] for r in week.get(k) or []] for k in ("fast", "gph", "gold")}
        if any(b.values()):
            out[name] = b
    return out


def addon_names(ids):
    """ "id^quality^name|..." for the addon's item search: items with a price, named from the game scans, else the
    price history's names (site/history/names.json, written earlier in the same run)."""
    try:
        game, _ = load_game_items()
    except Exception:
        game = {}
    hist = ((load_json(SITE_DIR / "history" / "names.json", {}) or {}).get("items")) or {}
    out = []
    for item_id in sorted(ids):
        row = game.get(str(item_id))
        name, q = None, 1
        if row and row[6]:
            name, q = row[6], row[1] if isinstance(row[1], int) else 1
        elif isinstance(hist.get(str(item_id)), list) and hist[str(item_id)]:
            name = hist[str(item_id)][0]
            q = hist[str(item_id)][1] if len(hist[str(item_id)]) > 1 and isinstance(hist[str(item_id)][1], int) else 1
        if not name:
            continue
        name = str(name).replace("|", "/").replace("^", " ").strip()
        out.append(f"{item_id}^{max(0, min(5, q))}^{name}")
    return "|".join(out)


def addon_competition(now=None):
    """The weekly dungeon competition (site/competition.json) for the addon's one-line notice; None when there's none
    running or coming. The addon checks the dates itself: it can be a day or more old."""
    now = now or time.time()
    c = load_json(SITE_DIR / "competition.json", {}) or {}
    try:
        starts, ends = (int(datetime.fromisoformat(str(c[k]).replace("Z", "+00:00")).timestamp()) for k in ("starts", "ends"))
    except (KeyError, ValueError):
        return None
    if c.get("on") is not True or not c.get("dungeon") or not c.get("prize") or ends <= now or starts >= ends:
        return None
    return {"dungeon": str(c["dungeon"])[:40], "prize": str(c["prize"])[:24], "open_to": str(c.get("open_to") or "")[:60], "starts": starts, "ends": ends}


def raid_short(text):
    """A raid consumable's effect in a few words, for the addon's one-line rows: "Increase your Strength by 25 and chance
    to critically hit by 2%." -> "25 Strength, 2% crit". Wording it doesn't know stays as the game has it."""
    t = " ".join(str(text or "").split()).rstrip(".")
    t = re.sub(r"^(While applied to target weapon it|Well Fed:|Instantly)\s*", "", t)
    t = re.sub(r"\bby up to\b", "by", t)
    t = re.sub(r" to the caster\b", "", t).replace(" seconds", " sec")
    t = re.sub(r" and size$", "", t)
    n = r"(\d[\d,]*(?:\.\d+)?%?(?: to \d[\d,]*)?)"
    stat = r"(?:the player's |your |the effect of )?"
    names = [(r"healing spells|spell healing|healing done(?: by spells(?: and effects)?)?|healing power", "healing"),
             (r"damage done by magical spells and effects|spell damage and healing", "spell damage and healing"),
             (r"spell critical chance", "spell crit"),
             (r"chance to (?:critically hit|get a critical hit)|critical chance on a melee weapon", "crit"),
             (r"spell (\w+) damage|(\w+) spell damage", None), (r"spell damage", "spell damage"),
             (r"maximum health", "health"), (r"maximum mana", "mana"), (r"attack power|melee attack power", "attack power"), (r"armor", "armor"),
             (r"sharp weapon damage", "weapon damage")]

    def name(x):
        x = re.sub("^" + stat, "", x.strip(), flags=re.I)
        for pat, short in names:
            m = re.fullmatch(pat, x, re.I)
            if m:
                return short or f"{(m.group(1) or m.group(2)).lower()} damage"
        return x
    if re.match(r"(?:Restores|Regenerate|Absorbs) ", t, re.I):
        t = re.sub(r"^(?:Restores|Regenerate) ", "", t, flags=re.I)
        t = re.sub(r"^Absorbs ", "absorbs ", t)
        t = t.replace(" at the cost of ", ", costs ").replace(" per 5 sec", " every 5 sec")
        t = re.sub(r" and increases (.+?) by " + n + "$", lambda m: f", {m.group(2)} {name(m.group(1))}", t, flags=re.I)
        return re.sub(r"^restores ", "", t, flags=re.I)
    m = re.fullmatch(r"Gain (.+)", t, re.I)
    if m:
        parts = re.split(r" and (?=\d)", m.group(1))
        return ", ".join(re.sub(r"^" + n + " (.+)$", lambda k: f"{k.group(1)} {name(k.group(2))}", x) for x in parts)
    if not re.match(r"Increases? ", t, re.I):
        return t
    out = []
    for part in re.split(r" and increases |(?<=\d) and |(?<=%) and ", re.sub(r"^Increases? ", "", t, flags=re.I)):
        m = re.fullmatch(r"(.+?) by " + n, part.strip(), re.I)
        if not m:
            return t
        out.append(f"{m.group(2)} {name(m.group(1))}")
    return ", ".join(out)


def addon_stock():
    """What vendors always stock, for the addon's Shopping list (2.0): {item: copper each}, data/vendor_stock.json with
    Forever's own purchase price where the game gives one."""
    raw = (load_json(DATA_DIR / "vendor_stock.json", {}) or {}).get("items") or {}
    return {int(k): ADDON_VENDOR.get(int(k)) or int(v) for k, v in raw.items()}


def raid_recipes(items, recipes):
    """What each raid consumable is made of, for the addon's craft requests (12/27/2026): the one asking picks which materials
    to bring, and usually can't make it, so their addon never saw the recipe. {id: "made:material*count+..."}, the same
    form as gold.recipes. An item with several recipes gets the one with the fewest materials."""
    out = {}
    for r in recipes or []:
        iid, mats = str(r.get("item_id") or ""), r.get("reagents") or []
        if iid not in items or not mats:
            continue
        text = f"{max(1, int(r.get('qty') or 1))}:" + "+".join(f"{int(m['id'])}*{max(1, int(m.get('qty') or 1))}" for m in mats)
        if iid not in out or text.count("*") < out[iid].count("*"):
            out[iid] = text
    return out


def addon_raid(recipes=None):
    """The raid consumables for the addon's Raid page (2.0), from site/raid.json written earlier in the same run:
    hours; items {id: [name, quality, effect in a few words, minutes, kind, soulbound]}; specs [[class, spec, role,
    [[id, fixed count, weapons], ...]]]; subs {id: [lower ranks]}; recipes (raid_recipes); prices {house: "id:copper,..."}
    of what's listed now, the same prices as the site's Raid page. None when there's nothing to give."""
    rj = load_json(SITE_DIR / "raid.json", {}) or {}
    items, specs = rj.get("items") or {}, [s for s in rj.get("specs") or [] if s.get("items")]
    if not items or not specs:
        return None
    return {"hours": rj.get("hours") or 4,
            "items": {k: [v[0], v[1], raid_short(v[2]), v[3] or 0, v[4], v[5]] for k, v in items.items()},
            "specs": [[s["class"], s["spec"], s.get("role") or "", s["items"]] for s in specs],
            "subs": rj.get("subs") or {},
            "recipes": raid_recipes(items, recipes),
            "prices": {h: ",".join(f"{int(i)}:{int(p[0])}" for i, p in sorted(row.items(), key=lambda kv: int(kv[0])) if p and p[0] > 0)
                       for h, row in (rj.get("houses") or {}).items()}}


def build_addon_prices(results, ruleset_names, gather, updated, region="us", recipes=None):
    """Auction prices (market price: cheapest 20%, in copper) of the Gatherer's Board items at every house, plus the smelting
    recipes, so the addon can value loot and suggest smelting. Small: about 100 items per house."""
    ids = sorted({int(item["id"]) for section in gather.get("sections") or [] for item in section["items"]}
                 | {int(s["out"]) for s in gather.get("smelting") or []}
                 # Reagents the game lists with a vendor price: their auction price too, where they're listed. Some
                 # aren't really sold by vendors on Forever (Red Dye), and the addon puts a reagent on the shopping
                 # list when your house has an auction price for it. Cheap ones (under 1s) miss the normal prices.
                 | set(ADDON_VENDOR))
    # Enchanting materials (dusts, essences, shards) from the Disenchant section, already in copper, for the addon's
    # disenchant value on item tooltips.
    de_mats = {k: v.get("mats") or {} for k, v in ((load_json(SITE_DIR / "disenchant.json", {}) or {}).get("houses") or {}).items()}
    houses, prices = [], {}
    single = len(results) == 1
    faction_order = {"Alliance": 0, "Horde": 1, "Blackwater": 2}
    for rid, (rs_prices, rs_houses) in sorted(results.items()):
        most = max([h.get("listings") or 0 for h in rs_houses] or [0])
        if single:   # same order as the page: by faction, busiest first
            rs_houses = sorted(rs_houses, key=lambda h: (faction_order.get(str(h.get("name", "")).split(" ")[0], 3),
                                                        -(h.get("listings") or 0), h["id"]))
        for house in rs_houses:
            key = f"{rid}:{house['id']}"
            row = {}
            for item_id in ids:
                entry = rs_prices.get(str(house["id"]), {}).get(str(item_id))
                if entry and entry[1] > 0:
                    row[str(item_id)] = int(round(entry[1] * COPPER_PER_GOLD))
            for mat, copper in de_mats.get(key, {}).items():
                if copper and str(mat) not in row:
                    row[str(mat)] = int(copper)
            if row:
                # Realm types share their auction houses, so with one realm type listed the house ID tells
                # same-named houses apart (shown in brackets by /margin house).
                if single:   # "Horde · PvP" (busy), like the page
                    faction = str(house.get("name", "")).split(" ")[0]
                    base = house.get("label") or f"House {house['id']}"
                    name = f"{faction} \u00b7 {base}" if faction in faction_order else f"{house['name']} {house['id']}"
                    share = (house.get("listings") or 0) / most if most else 0
                    note = ("busy" if share >= 0.5 else "medium" if share >= 0.08 else "quiet") if most else f"ID {house['id']}"
                else:
                    name, note = house.get("label") or house["name"], ruleset_names.get(rid, str(rid))
                houses.append({"key": key, "name": name, "ruleset": note})
                prices[key] = row
    smelting = [{"out": s["out"], "qty": s["qty"], "reagents": [[r["id"], r["qty"]] for r in s["reagents"]]}
                for s in gather.get("smelting") or []]
    # Servers Margin has matched to their houses (learn_realms): "Realm|Faction" -> house key, so the addon can pick
    # the player's house by itself.
    realm_map = {}
    first_rid = sorted(results)[0] if results else 1
    for realm, r in (load_json(SITE_DIR / "data.json", {}) or {}).get("realms", {}).items():
        for faction in ("Alliance", "Horde"):
            if r.get(faction):
                realm_map[f"{realm}|{faction}"] = f"{first_rid}:{r[faction]}"
    best = (load_json(SITE_DIR / "best.json", {}) or {}).get("houses") or {}
    # Normal prices (the market flips' rolling price, in copper) of items that trade, for the addon's deal highlights
    # and pricing helper: base items with 2+ days of history and 2+ listings, worth 1s or more, the 6000 busiest
    # per house.
    normal = {}
    now_t = int(time.time())
    market = (load_json(MARKET_FILE, {}) or {}).get("items") or {}
    per = {}
    # Gear with random suffixes ("of the Eagle") has a normal price per version; its plain item ID would mix them,
    # so items with versions get no normal price at all (no misleading deal tags on suffixed gear).
    versioned = {mkey.rpartition(":")[0] + ":" + mkey.rpartition(":")[2].split("~")[0]
                 for mkey in market if "~" in mkey.rpartition(":")[2]}
    for mkey, entry in market.items():
        house, _, item = mkey.rpartition(":")
        if "~" in item or house not in prices or f"{house}:{item}" in versioned:
            continue
        typical, count, first, avg = entry[0], entry[1], entry[2], entry[3]
        if count < 24 or now_t - first < 2 * 86400 or avg < 2 or typical < 100:
            continue
        # How solid the price is, shown on the addon's tooltips: 4+ days of prices with 5+ listings on average is solid
        # (4 days for the 1.5.0 launch, price history started 1 Dec; Suln: raise to 5 or 7 with the next big release);
        # less is fair (written as "copper" + "f"). Items with no normal price at all are rough.
        SOLID_DAYS = 4
        solid = now_t - first >= SOLID_DAYS * 86400 and avg >= 5
        per.setdefault(house, []).append((avg * typical, item, int(round(typical)), solid))
    order = {}
    for house, rows in per.items():
        rows.sort(reverse=True)
        normal[house] = {item: (copper if solid else f"{copper}f") for _, item, copper, solid in rows[:6000]}
        order[house] = [item for _, item, _c, _s in rows]   # busiest (most gold changing hands) first
    try:
        try:
            game_items, _ = load_game_items()
        except Exception:
            game_items = {}
        moves, hist, extra_ids = addon_item_extras(normal, order, [h["key"] for h in houses],
                                                   load_json(SITE_DIR / "sales.json", None) or {},
                                                   classes={k: v[3] for k, v in game_items.items()},
                                                   picked=addon_pick_ids(best, versioned))   # best.json is this run's: made just before
    except Exception as err:   # extras: the price file goes out without them
        print(f"WARNING: addon moves and item history skipped: {err}", file=sys.stderr)
        moves, hist, extra_ids = {}, {}, set()
    name_ids = set(extra_ids)
    for row in normal.values():
        name_ids.update(int(i) for i in row)
    # Auction ID fingerprints: an auction ID belongs to one house only, so listings of busy items let the addon
    # recognise a player's house when they look at those items at the auction house (WoW Forever has the modern
    # auction house, which shows addons each listing's auction ID). Cheap listings are bought or undercut within the
    # hour, so this keeps the ones that stay: per busy item the 15 most expensive and the 5 newest, for the 40 busiest
    # items per house, plus every listing (up to 150) of the items behind the addon's one-click checks.
    CHECK_ITEMS = (2770, 14047)          # Copper Ore, Runecloth
    fingerprints = {}
    for house, rows in (ADDON_LISTINGS or {}).items():
        if house not in prices:
            continue
        by_item = {}
        for row in rows:
            by_item.setdefault(int(row[1]), []).append((int(row[3]) / max(int(row[2]), 1), int(row[0])))
        busiest = sorted(by_item.items(), key=lambda kv: -len(kv[1]))[:40]
        picked = set()
        for _, listed in busiest:
            picked.update(a for _, a in sorted(listed)[-15:])
            picked.update(sorted(a for _, a in listed)[-5:])
        for item in CHECK_ITEMS:
            picked.update(a for _, a in sorted(by_item.get(item, []))[-150:])
        fingerprints[house] = sorted(a for a in picked if a)
    # Waylaid crates: the cheapest way to fill each crate at each house, picked like the site's Crates tab (bought or
    # crafted, whichever costs less; a bundle with too few listed only if nothing else fills it), for the crate's
    # item tooltip in the addon: {house: {crate name: [item id, qty, copper, "b" bought | "c" crafted]}}.
    crate_fill, crate_items = {}, {}
    cj = load_json(SITE_DIR / "crates.json", {}) or {}
    for key, rows in (cj.get("houses") or {}).items():
        if key not in prices:
            continue
        best_by_crate = {}
        for crate, got in zip(cj.get("crates") or [], rows):
            options = []
            for (item_id, qty), cell in zip(crate["bundles"], got):
                buy, made, listed = (list(cell) + [None, None, 0])[:3]
                if buy:
                    options.append(((listed or 0) < qty, buy, item_id, qty, "b"))
                if made:
                    options.append((False, made, item_id, qty, "c"))
            if options:
                short, cost, item_id, qty, how = min(options, key=lambda o: (o[0], o[1]))
                best_by_crate[crate["name"]] = [int(item_id), int(qty), int(cost), how]
                crate_items[str(item_id)] = (cj.get("items") or {}).get(str(item_id), "")
        if best_by_crate:
            crate_fill[key] = best_by_crate
    try:
        now_prices = addon_now(normal, ADDON_LISTINGS)
    except Exception as err:   # an extra: the tooltip then says what it usually sells for, as before
        print(f"WARNING: addon prices of right now skipped: {err}", file=sys.stderr)
        now_prices = {}
    try:
        low_prices = addon_low(now_prices, ADDON_LISTINGS)
    except Exception as err:   # an extra: a look at the auction house then only corrects prices upwards
        print(f"WARNING: addon cheapest prices skipped: {err}", file=sys.stderr)
        low_prices = {}
    try:
        versions = addon_versions(market, ADDON_LISTINGS, prices, (load_json(ITEM_CACHE, {}) or {}).get("items"))
    except Exception as err:   # an extra: gear with random names then has no price, as before
        print(f"WARNING: addon gear versions skipped: {err}", file=sys.stderr)
        versions = {}
    try:
        skin_sold = addon_skin_sold(prices, normal, load_json(SITE_DIR / "sales.json", None) or {})
    except Exception as err:   # an extra: every drop of a beast then counts at its auction price
        print(f"WARNING: what skins sell a day skipped: {err}", file=sys.stderr)
        skin_sold = {}
    try:
        solo = addon_solo(prices)
    except Exception as err:   # an extra: the addon's Solo farms page then only has your own runs
        print(f"WARNING: solo farms skipped: {err}", file=sys.stderr)
        solo = {}
    save_json(SITE_DIR / "addon-prices.json", {"updated": updated, "houses": houses, "prices": prices, "now": now_prices, "low": low_prices,
                                                 "solo": solo, "skin_sold": skin_sold,
                                                 "versions": versions,
                                                 "smelting": smelting, "realms": realm_map,
                                                 "best": {k: {kind: v[kind] for kind in v if kind != "dungeons"} for k, v in best.items() if k in prices},
                                                 "normal": normal, "ids": fingerprints, "vendor": ADDON_VENDOR, "stock": addon_stock(),
                                                 "crates": crate_fill, "crate_items": crate_items,
                                                 "moves": moves, "hist": hist, "names": addon_names(name_ids),
                                                 "boards": addon_boards(), "competition": addon_competition(),
                                                 "raid": addon_raid(recipes),
                                                 "dungeons": {k: v.get("dungeons") for k, v in best.items()
                                                              if k in prices and v.get("dungeons")}})
    print(f"Addon price file: {len(ids)} items at {len(houses)} houses; normal prices for "
          f"{sum(len(v) for v in normal.values())} item/house pairs; {sum(len(v) for v in versions.values())} gear versions; "
          f"{sum(len(v) for v in fingerprints.values())} auction ID fingerprints.")
    write_addon_lua(region)


def addon_skin_sold(prices, normal, sales):
    """What an hour of skinning gives more of than a day sells (12/29/2026), for the addon's Skins pick: {house: "item:sold a
    day,..."}. It counts such a drop at the auction house only as far as that goes, the rest at what a vendor pays: one grey
    tooth listed at 1g made a level 10 zone read 9g an hour. An item Margin doesn't count sales of is in here with 0."""
    sys.path.insert(0, str(Path(__file__).resolve().parent / "routes"))
    import build_skins as bs
    days = (sales or {}).get("hours") or []
    watched = sum(days[-7:]) if days else 0
    if watched < 12:   # under half a day of sales: too early to say
        return {}
    out, hauls = {}, sorted(bs.hauls().items())
    for house in sorted(set(normal) | set(prices)):   # (the addon reads today's price first, then the usual one)
        cells = set(normal.get(house) or {}) | set(map(str, prices.get(house) or {}))
        rows, sold = [], ((sales or {}).get("houses") or {}).get(house) or {}
        for item, haul in hauls:
            if str(item) in cells:
                row = sold.get(str(item)) or []
                a_day = sum(row[max(0, len(days) - 7):len(days)]) / watched * 24
                if a_day < haul:
                    rows.append(f"{item}:{round(a_day)}")
        if rows:
            out[house] = ",".join(rows)
    return out


def addon_solo(houses):
    """What players made farming dungeons alone, for the addon (12/29/2026): {"rows": {house: [[dungeon, copper an hour (0:
    too few runs to say), copper a run, minutes, runs, players, {class: the same five}], ...]}, "kills": {dungeon: [[boss,
    percent of runs], ...]}}, the best paid first."""
    dj = load_json(SITE_DIR / "dungeons.json", {}) or {}
    meta = dj.get("solo") or []
    rows = {}
    for key, cells in (dj.get("solo_houses") or {}).items():
        if key in houses and len(cells) == len(meta):
            rows[key] = sorted(([m["name"]] + c for m, c in zip(meta, cells)), key=lambda r: (-r[1], -r[4], r[0]))[:30]
    return {"rows": rows, "kills": {m["name"]: m["kills"] for m in meta if m.get("kills")}} if rows else {}


def addon_now(normal, listings):
    """{house: {item: copper}}: the market price right now of every item with a normal price that's listed, for the
    tooltip's first line (12/28/2026). Without it only about 1,000 of 5,400 items had today's price in the addon."""
    out = {}
    for house, row in normal.items():
        snap = {str(k): v[0] for k, v in market_snapshot((listings or {}).get(house) or []).items()}
        out[house] = {item: max(1, int(round(snap[item]))) for item in row if snap.get(item)}
    return out


VERSION_LEAST = 1000   # copper: a piece that usually costs under 10 silver isn't worth a price of its own in the addon
VERSION_MOST = 12000   # per house, the ones with the most gold in them first


def addon_versions(market, listings, houses, item_info=None, now_t=None):
    """{house: {"item~bonus": [usual copper, copper now or 0]}}: gear that comes in versions ("of the Bear"), for the addon
    (12/29/2026). Its plain item id has no price at all, since every version sells for something else. The rule is every
    other item's (24+ hourly prices, 2+ days, 2+ listed on average), and it has to be worth more than a vendor pays."""
    now_t, per, out = now_t or int(time.time()), {}, {}
    for mkey, (typical, count, first, avg, *_rest) in market.items():
        house, _, item = mkey.rpartition(":")
        base, _, bonus = item.partition("~b")
        if house not in houses or not (base.isdigit() and bonus.isdigit()):   # (one bonus, as all of them have so far)
            continue
        if count < 24 or now_t - first < 2 * 86400 or avg < 2 or typical < VERSION_LEAST:
            continue
        if typical < 1.2 * (((item_info or {}).get(base) or [0])[0] or 0):
            continue
        per.setdefault(house, []).append((avg * typical, f"{base}~{bonus}", int(round(typical))))
    for house, rows in per.items():
        rows.sort(reverse=True)
        kept = {key: usual for _, key, usual in rows[:VERSION_MOST]}
        snap = market_snapshot([r for r in (listings or {}).get(house) or [] if len(r) > 4 and r[4]], by_version=True)
        price = {k: snap.get(k.replace("~", "~b"), (0, 0))[0] for k in kept}
        out[house] = {k: [usual, max(1, int(round(price[k]))) if price[k] else 0] for k, usual in kept.items()}
    return out


def addon_low(now_prices, listings):
    """{house: {item: copper}}: the cheapest one listed of every item in addon_now. The addon can ask the auction house
    itself for the cheapest price of many items at once, and works the market price out from it with this (12/28/2026:
    asking for every listing made the game stutter for minutes)."""
    out = {}
    for house, row in now_prices.items():
        low = {}
        for _, item_id, quantity, buyout, *_rest in (listings or {}).get(house) or []:
            each, item = buyout / max(quantity, 1), str(item_id)
            if each > 0 and item in row and each < low.get(item, float("inf")):
                low[item] = each
        out[house] = {item: max(1, int(low[item])) for item in low}
    return out


def write_addon_lua(region="us"):
    """site/addon-prices.lua: the same file as the addon's Prices.lua, ready to drop in, for the Margin Tools app
    (12/20/2026), which puts fresh prices into the addon every hour. Made by addon/prices_lua.py, so there is one
    way to write it. Beside it addon-prices.txt, its SHA-256: the app reads that small file every 10 minutes and
    downloads the prices only when the addon has other ones (12/23/2026; the site's two servers tag the same file
    differently, so the tag alone made it download again and again). Europe's is the addon's PricesEU.lua."""
    try:
        sys.path.insert(0, str(Path(__file__).resolve().parent / "addon"))
        import prices_lua
        data = json.loads((SITE_DIR / "addon-prices.json").read_text(encoding="utf-8"))
        text = prices_lua.to_lua(data, True, region == "eu").encode("utf-8")
        (SITE_DIR / "addon-prices.lua").write_bytes(text)
        (SITE_DIR / "addon-prices.txt").write_bytes(hashlib.sha256(text).hexdigest().encode() + b"\n")
    except Exception as err:   # the app keeps the prices it has; nothing else depends on this file
        print(f"WARNING: could not write addon-prices.lua: {err}")


# ----------------------------------------------------------------------------
# Dungeons: gold per clear and per hour (site/dungeons.json)
# ----------------------------------------------------------------------------
DUNGEON_PLAYERS = {"Blackrock Spire: Upper": 10}
DUNGEON_DOWNTIME = 3.0        # pulling, drinking, wipes: pure damage time x this


def dungeon_minutes(d):
    """Rough full-clear time: the mobs' total health / the group's damage, plus downtime and travel.
    Replaced by real clear times once Margin Tools records dungeon runs."""
    players = min(DUNGEON_PLAYERS.get(d["name"], 5), 7)   # big groups lose time to events and waiting
    dps_each = 300 * (max(d["level"], 10) / 60) ** 1.2
    travel = 5 + d["mobs"] / 100                         # walking in, between packs and out
    return round(d["hp"] / (players * dps_each) / 60 * DUNGEON_DOWNTIME + travel)


PATTERN_PREFIX = {"tailoring": "pattern: ", "leatherworking": "pattern: ", "blacksmithing": "plans: ", "alchemy": "recipe: ",
                  "cooking": "recipe: ", "enchanting": "formula: ", "engineering": "schematic: ", "jewelcrafting": "design: "}


def attach_patterns(profession_data):
    """Recipes to hunt: link each recipe to the item that teaches it ("Pattern: Bolt of Silk Cloth"), found by name in
    the game scans, so its auction price is tracked hourly. Returns the set of pattern item ids."""
    items, _ = load_game_items()
    by_name = {}
    for item_id, row in items.items():
        by_name.setdefault(normalize_name(row[6]), int(item_id))
    found = set()
    for profession in profession_data:
        prefix = PATTERN_PREFIX.get(profession["name"].lower())
        if not prefix:
            continue
        for recipe in profession["recipes"]:
            item_id = by_name.get(normalize_name(prefix + recipe["name"]))
            if item_id:
                recipe["pattern"] = item_id
                found.add(item_id)
    print(f"Recipes to hunt: matched {len(found)} recipes to the pattern items that teach them.")
    return found


def build_crates(listings, all_recipes, gather, vendor, updated):
    """Waylaid crates (data/crates.json): for each house and crate, what each bundle costs to buy at the market
    price (cheapest 20% of units, like the dungeon table) and, when Margin knows a recipe or smelt for it,
    to craft from bought or vendor reagents. The site picks the cheapest and shows gold per Merchant's Favor."""
    src = load_json(DATA_DIR / "crates.json", None)
    if not src:
        return
    makes = {}   # item id -> list of (output qty, [(reagent id, qty)])
    for recipe in all_recipes:
        if recipe.get("item_id"):
            makes.setdefault(int(recipe["item_id"]), []).append(
                (recipe.get("qty") or 1, [(int(r["id"]), r["qty"]) for r in recipe["reagents"]]))
    for smelt in gather.get("smelting") or []:
        makes.setdefault(int(smelt["out"]), []).append(
            (smelt.get("qty") or 1, [(int(r["id"]), r["qty"]) for r in smelt["reagents"]]))
    vendor_cp = {int(k): v * COPPER_PER_GOLD for k, v in vendor.items() if v and v > 0}
    ids = {b[0] for c in src["crates"] for b in c["bundles"]}
    houses = {}
    for key, rows in listings.items():
        units = {}
        for _, item_id, quantity, *_rest in rows:
            if item_id in ids:
                units[item_id] = units.get(item_id, 0) + max(quantity, 1)
        prices = market_snapshot(rows)

        def each(item_id):
            listed = prices.get(item_id)
            options = [v for v in (listed[0] if listed else None, vendor_cp.get(item_id)) if v]
            return min(options) if options else None

        def craft(item_id):
            best = None
            for out_qty, reagents in makes.get(item_id, []):
                parts = [each(r) for r, _ in reagents]
                if any(p is None for p in parts):
                    continue
                cost = sum(p * q for p, (_, q) in zip(parts, reagents)) / out_qty
                best = cost if best is None else min(best, cost)
            return best

        out = []
        for crate in src["crates"]:
            row = []
            for item_id, qty, _name in crate["bundles"]:
                listed = prices.get(item_id)
                buy = int(listed[0] * qty) if listed else None
                made = craft(item_id)
                row.append([buy, int(made * qty) if made else None, units.get(item_id, 0)])
            out.append(row)
        houses[key] = out
    meta = [{k: c[k] for k in ("name", "tier", "level", "kind", "favor")} | {"bundles": [[b[0], b[1]] for b in c["bundles"]]}
            for c in src["crates"]]
    names = {str(b[0]): b[2] for c in src["crates"] for b in c["bundles"]}
    save_json(SITE_DIR / "crates.json", {"updated": updated, "turn_in": src.get("turn_in", ""), "crates": meta,
                                         "items": names, "houses": houses})
    print(f"Crates: {len(meta)} Waylaid crates priced at {len(houses)} houses.")


def build_dungeons(listings, config, updated):
    """Values an average full clear of each dungeon at every house: tradeable drops at the auction house's
    market price (cheapest 20%, market_snapshot) after the cut (15% at Blackwater) (half price when fewer than 3 are listed), soulbound and gray items
    at vendor price (in-game price from Margin Tools scans when known), plus looted gold."""
    src = load_json(ROOT / "dungeons" / "dungeon_loot.json", None)
    if not src:
        return
    items = src["items"]
    # Vendor prices measured in game (Margin Tools scans) beat the database's numbers, which can be off for Forever.
    try:
        game, _ = load_game_items()
    except Exception:
        game = {}
    game_sell = {}
    for item_id in items:
        row = game.get(item_id)
        if row and isinstance(row[0], (int, float)) and row[0] >= 0:
            game_sell[item_id] = int(row[0])
    cut_default = float(config.get("ah_cut", 0.05))
    meta = []
    for d in src["dungeons"]:
        meta.append({"name": d["name"], "levels": d["levels"], "players": DUNGEON_PLAYERS.get(d["name"], 5),
                     "mobs": d["mobs"], "bosses": len(d["bosses"]),
                     "minutes": REAL_DUNGEON_MINUTES.get(d["name"]) or dungeon_minutes(d),
                     "real": d["name"] in REAL_DUNGEON_MINUTES})
    # dungeons new to Forever, from players' full clears (PLAYER_DUNGEONS): items the database doesn't know are
    # valued from the game's own scan (vendor price) and their listings, as tradeable when they're listed
    src = dict(src, dungeons=list(src["dungeons"]))
    items = dict(items)

    def know(item_id):
        if item_id not in items:
            row = game.get(item_id) or []
            sell = int(row[0]) if row and isinstance(row[0], (int, float)) and row[0] >= 0 else 0
            quality = int(row[1]) if len(row) > 1 and isinstance(row[1], (int, float)) else 1
            items[item_id] = [row[6] if len(row) > 6 and row[6] else f"Item {item_id}", quality, 0, sell]

    for name, pd in sorted(PLAYER_DUNGEONS.items()):
        for item_id in pd["drops"]:
            know(item_id)
        src["dungeons"].append({"name": name, "drops": pd["drops"], "gold": pd["gold"]})
        meta.append({"name": name, "levels": pd["levels"], "players": pd["size"], "mobs": 0, "bosses": pd["bosses"],
                     "minutes": REAL_DUNGEON_MINUTES.get(name) or 30, "real": name in REAL_DUNGEON_MINUTES,
                     "players_only": pd["clears"]})
    solo = []   # (what players really made alone: SOLO_RUNS, above)
    boss_names = {d["name"]: set(d.get("bosses") or []) for d in src["dungeons"]}
    for name, per in sorted(SOLO_RUNS.items()):
        by_class = {}
        for who, rows in per.items():
            for r in rows:
                if r.get("cls"):
                    by_class.setdefault(r["cls"], {}).setdefault(who, []).append(r)
                for item_id in r.get("items") or {}:
                    know(item_id)
        solo.append((name, per, by_class, solo_kills(per, boss_names.get(name) or set())))
    farms = src.get("farms") or []
    farm_meta = [{k: f.get(k) for k in ("id", "name", "class", "level", "minutes", "reported", "source", "note", "needs_data", "mobs")}
                 for f in farms]
    houses, farm_houses, solo_houses, names = {}, {}, {}, {}

    def one(item_id, prices, cut):   # what one sells for, and whether that's the auction house
        name, quality, bind, sell = items[item_id]
        sell = game_sell.get(item_id, sell)
        listed = prices.get(int(item_id))
        if quality > 0 and bind != 1 and listed:
            return max(listed[0] * (1 - cut) * (1 if listed[1] >= 3 else 0.5), sell), True
        return sell, False

    def value(drops, gold, prices, cut):
        ah = vendor = 0.0
        values = []
        for item_id, count in drops.items():
            each, auction = one(item_id, prices, cut)
            if auction:
                ah += each * count
            else:
                vendor += each * count
            values.append((each * count, item_id, count))
        values.sort(reverse=True)
        top = [[int(i), round(c, 2), int(v)] for v, i, c in values[:6] if v > 0]
        for i, _c, _v in top:
            names[str(i)] = items[str(i)][:2]
        return [int(ah + vendor + gold), int(ah), int(vendor), int(gold), top]

    real = {name: per for name, per in GROUP_RUNS.items()
            if sum(len(v) for v in per.values()) >= REAL_RUNS and any(r.get("items") or r.get("money") for v in per.values() for r in v)}
    for per in real.values():
        for item_id in {i for v in per.values() for r in v for i in r.get("items") or {}}:
            know(item_id)
    compared = []

    def dungeon_values(prices, cut, say):
        """Every dungeon at one house. With enough clears by groups: what they brought home. Without: the drop table's full
        clear, in the time all its mobs take, brought down by how far the table is above what groups really make in the five
        dungeons nearest its level (at 60 by a third and more, in the 40s not at all: 12/30/2026)."""
        seen = {}

        def sells(item_id):
            if item_id not in seen:
                seen[item_id] = one(item_id, prices, cut)
            return seen[item_id]
        out, off = [], []
        for d, m in zip(src["dungeons"], meta):
            row = value(d["drops"], d["gold"], prices, cut)
            if d["name"] in real:
                table, row = row, group_numbers(real[d["name"]], m["players"], sells)
                for i, _n, _v in row[4]:
                    names[str(i)] = items[str(i)][:2]
                if d.get("hp") and table[0] > 0:
                    off.append((d["level"], row[0] / m["minutes"] / (table[0] / dungeon_minutes(d))))
                    if say:
                        compared.append(f"{d['name']} {row[0] / m['players'] / 10000:.1f}g in {m['minutes']} min by {len(real[d['name']])} "
                                        f"({table[0] / m['players'] / 10000:.1f}g in {dungeon_minutes(d)})")
            out.append(row)
        for k, d in enumerate(src["dungeons"]):
            if d["name"] not in real and d.get("hp") and len(off) >= REAL_RUNS:
                near = sorted(off, key=lambda x: abs(x[0] - d["level"]))[:5]
                share = min(1, statistics.median(x[1] for x in near))
                if say and share < 1:
                    compared.append(f"{d['name']} at {share:.0%} of its table")
                t, ah, vendor, gold, top = out[k]
                out[k] = [int(t * share), int(ah * share), int(vendor * share), int(gold * share), [[i, round(n * share, 2), int(v * share)] for i, n, v in top]]
        return out

    for key, rows in listings.items():
        prices = market_snapshot(rows)
        cut = house_cut(key, cut_default)
        houses[key] = dungeon_values(prices, cut, key.endswith(f":{config.get('default_house')}"))
        farm_houses[key] = [None if f.get("needs_data") else value(f["drops"], f.get("gold", 0), prices, cut) for f in farms]
        kept = {}   # (an item's worth, once a house: farm runs are mostly the same drops)

        def worth(r):
            total = r.get("money") or 0
            for item_id, count in (r.get("items") or {}).items():
                if item_id not in kept:
                    kept[item_id] = one(item_id, prices, cut)[0]
                total += kept[item_id] * count
            return total
        try:
            solo_houses[key] = [solo_numbers(per, worth) + [{c: solo_numbers(who, worth) for c, who in sorted(by_class.items())}]
                                for _, per, by_class, _ in solo]
        except Exception as err:   # an extra: it never costs the dungeons their table
            print(f"WARNING: solo farms skipped at {key}: {err}", file=sys.stderr)
    save_json(SITE_DIR / "dungeons.json", {"updated": updated, "source": src["source"], "dungeons": meta,
                                           "houses": houses, "farms": farm_meta, "farm_houses": farm_houses,
                                           "solo": [{"name": n, "kills": kills} for n, _, _, kills in solo], "solo_houses": solo_houses,
                                           "items": names})
    if compared:
        print("Dungeon gold, each, at the usual house (what groups brought home, against the drop table's full clear): " + "; ".join(compared) + ".")
    if solo and solo_houses:
        sure = next(iter(solo_houses.values()), [])
        print("Farmed alone: " + "; ".join(f"{s[0]} {n[3]} runs by {n[4]}" + ("" if n[0] else " (too few)") for s, n in zip(solo, sure)) + ".")
    print(f"Dungeons: {len(meta)} dungeons and wings and {len(farms)} solo farms valued at {len(houses)} houses "
          f"(in-game vendor prices for {len(game_sell)} of {len(items)} drop items).")


RAID_FILE = ROOT / "data" / "raid_specs.json"
RAID_CACHE = CACHE_DIR / "raid_items.json"


def raid_minutes(text):
    """How long a consumable's buff lasts, in minutes, from the game's own Use text: the longest time in it that
    isn't a cooldown ("Lasts for 30 min. (3 Sec Cooldown)" -> 30; food's "over 30 sec ... for 15 min" -> 15)."""
    import re
    best = None
    for m in re.finditer(r"(\d+(?:\.\d+)?)\s*(sec|second|min|minute|hour|hr)s?\b(\.?\s*cooldown)?", text or "", re.I):
        if m.group(3):
            continue
        n, unit = float(m.group(1)), m.group(2).lower()
        mins = n / 60 if unit.startswith("sec") else n * 60 if unit.startswith(("hour", "hr")) else n
        best = mins if best is None else max(best, mins)
    return best


def raid_effect(text):
    """The Use text, shortened for a list: no cooldown, eating instructions, experience bonus or "Lasts for"."""
    import re
    t = re.sub(r"\(\s*\d+[^)]*cooldown\s*\)", "", text or "", flags=re.I)
    t = re.sub(r"^\s*use:\s*", "", t, flags=re.I)                                   # "Use: ..." (Blizzard's text)
    t = re.sub(r"\s*for \d+(?:\.\d+)? ?(?:sec|min|minutes?|hours?|hrs?)\b", "", t, flags=re.I)   # the duration is shown apart
    keep = []
    for part in re.split(r"(?<=\.)\s+", t.strip()):
        low = part.lower()
        if not part or "seated" in low or "experience" in low or low.startswith("lasts") or "only have the effect" in low \
                or "persists through death" in low:
            continue
        if re.match(r"restores \d+ health over", low):
            continue
        keep.append(part.strip())
    out = " ".join(keep)
    fed = re.search(r"well fed and (?:gain|increase)s? (.+?)(?: for \d+.*)?\.?$", out, re.I)
    if fed:   # food: just what Well Fed gives
        out = "Well Fed: " + fed.group(1).rstrip(".") + "."
    out = re.sub(r"^(drink|eat|use) to ", "", out, flags=re.I)
    out = re.sub(r"\s*for \d+(\.\d+)? ?(sec|min|minutes|hour|hours|hr)\.?$", ".", out, flags=re.I)
    out = re.sub(r"\s+\.", ".", out).strip()
    return (out[:1].upper() + out[1:]) if out else ""


def raid_count(entry, minutes, hours):
    """How many of one consumable a raid night takes: a fixed count, or the night / how long it lasts (x weapons)."""
    import math
    fixed = entry[1] if len(entry) > 1 else None
    weapons = entry[2] if len(entry) > 2 and entry[2] else 1
    if fixed:
        return int(fixed)
    if not minutes or minutes <= 0:
        return None
    return int(math.ceil(hours * 60 / minutes - 1e-9)) * int(weapons)


def approved_raid_adds(config):
    """Requests Suln approved on margintools.app/review: [{name, id, kind, spec: "Class|Spec" or "Class|*", per}].
    Read from the upload service; an empty list when it can't be reached (the lists then go out as they are)."""
    url = str((config.get("uploads") or {}).get("url") or "").rstrip("/")
    key = os.environ.get("MARGIN_PULL_KEY", "").strip()
    if not (url and key):
        return []
    try:
        request = urllib.request.Request(f"{url}/suggestions", headers={"Authorization": f"Bearer {key}", "User-Agent": "margin-update"})
        with urllib.request.urlopen(request, timeout=30) as response:
            sugs = json.load(response).get("suggestions") or []
    except Exception as err:
        print(f"WARNING: could not read approved consumables: {err}", file=sys.stderr)
        return []
    out = []
    for x in sugs:
        a = x.get("add") if x.get("status") == "approved" else None
        if isinstance(a, dict) and a.get("name") and a.get("kind") in ("flask", "elixir", "food", "potion", "weapon", "rune") \
                and "|" in str(a.get("spec") or ""):
            out.append({"name": str(a["name"])[:60], "id": int(a.get("id") or 0), "kind": a["kind"], "spec": str(a["spec"]),
                        "per": int(a.get("per") or 0)})
    return out


def cant_trade(item):
    """Whether an item (Blizzard's item data) can never be sold to another player: soulbound when picked up, a quest
    item, bound to the account, or conjured. Bound when equipped or used can still be sold."""
    prev = item.get("preview_item") or {}
    bind = str((prev.get("binding") or {}).get("type") or "")
    return bind in ("ON_ACQUIRE", "QUEST") or "ACCOUNT" in bind or any("conjured" in str(k).lower() and v for k, v in prev.items())


def build_raid(token, region, listings, updated, names=None, limit=100, extra=None):
    """Raid consumables by class and spec (data/raid_specs.json) with what each lasts and does, from the game's own
    item data (Blizzard's Forever items: never typed in), and the market price of each at every house.
    Writes site/raid.json: {"hours", "items": {id: [name, quality, effect, minutes, kind, soulbound]}, "subs": {id: [lower
    ranks, most effective first]}, "specs": [{class, spec,
    role, items: [[id, fixed count for "hours" or 0, weapons]]}], "houses": {"ruleset:house": {id: [copper, listings]}}}.
    The site counts each item for the raid length picked (raid_count does the same here, for tests)."""
    src = load_json(RAID_FILE, None)
    if not src:
        return
    hours = src.get("hours", 4)
    # lower ranks ("subs"), by name: found among the items the site and the game scans know (Forever renamed some)
    by_name = {}
    try:
        game, _ = load_game_items()
        for iid, row in game.items():
            if row and len(row) > 6 and row[6]:
                by_name.setdefault(row[6], str(iid))
    except Exception:
        pass
    for iid, n in (names or {}).items():
        by_name[n] = str(iid)
    # approved requests (margintools.app/review) join the lists: by item id, or by name when the page had no id
    for a in extra or []:
        iid = str(a["id"]) if a.get("id") else by_name.get(a["name"])
        if not iid:
            print(f"WARNING: approved consumable {a['name']!r} isn't an item Margin knows: not added. Check the spelling on the review page.")
            continue
        src["items"].setdefault(iid, [a["name"], a["kind"]])
        cls, spec = a["spec"].split("|", 1)
        hit = 0
        for sp in src["specs"]:
            if sp["class"] == cls and (spec == "*" or sp["spec"] == spec) and all(str(e[0]) != iid for e in sp["items"]):
                sp["items"].append([int(iid), a.get("per") or None, 1])
                hit += 1
        print(f"Approved consumable {a['name']} ({iid}) added for {hit} spec(s).")
    main_ids = {v[0]: k for k, v in src["items"].items()}
    sub_names = {}
    for main, lower in (src.get("subs") or {}).items():
        if main in main_ids:
            sub_names[main_ids[main]] = [(by_name[n], n) for n in lower if n in by_name]
    want_items = dict(src["items"])
    for main_id, lower in sub_names.items():
        for sid, n in lower:
            want_items.setdefault(sid, [n, src["items"][main_id][1]])
    cache = load_json(RAID_CACHE, {}) or {}
    now = int(time.time())
    namespace = f"static-forever-{region}"
    fetched = 0
    for iid, (want, _kind) in want_items.items():
        c = cache.get(iid)
        # v3: looked up again on 12/21/2026 for cant_trade (v2 was the 12/11 hotfix's durations)
        if c and now - c.get("at", 0) < 7 * 86400 and ("bop" in c or c.get("missing")) and c.get("v", 0) >= 3:
            continue
        if fetched >= limit:
            break
        data = api_get(f"/data/wow/item/{iid}", token, region, namespace)
        fetched += 1
        time.sleep(DELAY)
        if not isinstance(data, dict):
            cache[iid] = {"name": "", "at": now, "missing": True, "v": 3}
            continue
        prev = data.get("preview_item") or {}
        texts = [text_of(sp.get("description")) for sp in (prev.get("spells") or []) if isinstance(sp, dict)]
        text = " ".join(t for t in texts if t)
        cache[iid] = {"name": text_of(data.get("name")) or "", "at": now, "text": text, "bop": cant_trade(data), "v": 3,
                      "quality": QUALITY_CODES.get(((data.get("quality") or {}).get("type") or "").upper(), 1)}
    save_json(RAID_CACHE, cache)
    hot_minutes = (load_json(HOTFIX_FILE, {}) or {}).get("raid_minutes") or {}
    hot_used = []
    items = {}
    for iid, (want, kind) in want_items.items():
        c = cache.get(iid) or {}
        if not c.get("name"):
            continue   # not looked up yet, or not an item on Forever: left out rather than guessed
        if c["name"] != want:
            print(f"WARNING: raid item {iid} is {c['name']!r} in the game, not {want!r}: shown by the game's name.")
        mins = raid_minutes(c.get("text"))
        # durations Blizzard hotfixed before the game's item text caught up (data/hotfixes.json), only while the
        # text still says the old one
        hot = hot_minutes.get(c["name"]) or hot_minutes.get(kind)
        if mins and isinstance(hot, list) and len(hot) == 2 and abs(mins - hot[0]) < 0.01:
            mins = float(hot[1])
            hot_used.append(c["name"])
        # [name, quality, effect, minutes, kind, can't be traded]: soulbound when picked up (Demonic Rune) is farmed,
        # never bought, so the site leaves it out of the estimate and the shopping list
        items[iid] = [c["name"], c.get("quality", 1), raid_effect(c.get("text")), round(mins, 3) if mins else None, kind,
                      1 if c.get("bop") else 0]
    specs = []
    for sp in src["specs"]:
        rows = []
        for e in sp["items"]:
            iid = str(e[0])
            if iid not in items:
                continue
            fixed = e[1] if len(e) > 1 and e[1] else 0
            if not fixed and (items[iid][4] in ("potion", "rune") or not items[iid][3]):
                continue   # a buff with no duration in the game's text: no count to give, so not guessed
            # [id, a fixed count for `hours` (0: from the duration), weapons]: the site works out the count for
            # whatever raid length you pick (fixed counts scale with it)
            rows.append([int(iid), int(fixed), e[2] if len(e) > 2 and e[2] else 1])
        specs.append({"class": sp["class"], "spec": sp["spec"], "role": sp["role"], "items": rows})
    import re as _re

    def strength(iid):   # the first number in the game's effect text ("Increases Agility by 25" -> 25)
        m = _re.search(r"(\d[\d,]*)", (items.get(iid) or ["", 1, ""])[2] or "")   # "1,350" is 1350
        return int(m.group(1).replace(",", "")) if m else None
    subs = {}
    for main_id, lower in sub_names.items():
        ids = [sid for sid, _n in lower if sid in items]
        nums = [strength(i) for i in ids]
        if ids and all(n is not None for n in nums):
            ids = [i for _n, _k, i in sorted(zip(nums, range(len(ids)), ids), key=lambda t: (-t[0], t[1]))]
        if ids:
            subs[main_id] = [int(i) for i in ids]
    wanted = {int(i) for i in items}
    houses = {}
    for key, rows in listings.items():
        snap = market_snapshot([r for r in rows if r[1] in wanted])
        houses[key] = {str(i): [int(p), n] for i, (p, n) in snap.items()}
    save_json(SITE_DIR / "raid.json", {"updated": updated, "hours": hours, "items": items, "specs": specs, "subs": subs,
                                       "houses": houses})
    if hot_used:
        print(f"Raid consumables: {len(hot_used)} durations from hotfixes the game's text doesn't show yet: {', '.join(sorted(hot_used))}.")
    print(f"Raid consumables: {len(items)} of {len(want_items)} items (with lower ranks) known from the game ({fetched} looked up), "
          f"{len(specs)} specs, priced at {len(houses)} houses.")


SNAPSHOT_LOG = CACHE_DIR / "snapshot_log.json"


def parse_http_date(text):
    try:
        from email.utils import parsedate_to_datetime
        return int(parsedate_to_datetime(text).timestamp())
    except Exception:
        return None


def log_snapshot_timing(started):
    """Records, for each realm type, Blizzard's Last-Modified time and whether the listings changed since the last run.
    Writes site/snapshot-times.json (last 14 days) so the best minute for our schedule can be worked out."""
    now = int(time.time())
    log = load_json(SNAPSHOT_LOG, {}) or {}
    runs = log.get("runs") if isinstance(log.get("runs"), list) else []
    last_sigs = log.get("sigs") if isinstance(log.get("sigs"), dict) else {}
    entry = {"run": started, "done": now, "rs": {}}
    lines = []
    for rid, sigs in SNAPSHOT_SIGS.items():
        sig = str(hash_text("|".join(sorted(sigs))))
        stamps = [parse_http_date(x) for x in SNAPSHOT_STAMPS.get(rid, [])]
        stamps = [x for x in stamps if x]
        newest = max(stamps) if stamps else None
        changed = last_sigs.get(str(rid)) != sig
        entry["rs"][str(rid)] = {"lm": newest, "changed": changed}
        last_sigs[str(rid)] = sig
        age = f"{(started - newest) // 60} min old when downloaded" if newest else "no Last-Modified time sent"
        made = datetime.fromtimestamp(newest, timezone.utc).strftime("%H:%M UTC") if newest else "unknown"
        lines.append(f"{RULESET_NAMES.get(rid, rid)}: data made {made} ({age}), {'NEW since last run' if changed else 'same as last run'}")
    runs.append(entry)
    runs = [r for r in runs if now - r.get("run", now) <= 14 * 86400]
    save_json(SNAPSHOT_LOG, {"runs": runs, "sigs": last_sigs})
    # Summary: at which minute past the hour Blizzard's data is stamped, and how long after that we picked it up.
    minutes, lags = {}, []
    for r in runs:
        for info in r.get("rs", {}).values():
            if info.get("changed") and info.get("lm"):
                m = datetime.fromtimestamp(info["lm"], timezone.utc).minute
                minutes[m] = minutes.get(m, 0) + 1
                lags.append((r["run"] - info["lm"]) // 60)
    save_json(SITE_DIR / "snapshot-times.json", {
        "updated": now, "runs": runs[-400:],
        "stamp_minute_counts": dict(sorted(minutes.items())),
        "pickup_delay_minutes": {"count": len(lags), "median": sorted(lags)[len(lags) // 2] if lags else None},
    })
    print("Snapshot timing: " + "; ".join(lines))


def hash_text(text):
    import hashlib
    return hashlib.sha1(text.encode()).hexdigest()[:12]


# ----------------------------------------------------------------------------
# Price history (for the little charts on the page)
# ----------------------------------------------------------------------------
HISTORY_FILE = CACHE_DIR / "history.json"


# ----------------------------------------------------------------------------
# Price history: one point per item, per auction house, per day (site/history/)
# ----------------------------------------------------------------------------
PRICE_HISTORY_DIR = CACHE_DIR / "price_history"
PRICE_HISTORY_SHARDS = 256          # items are split by id into this many files, so a lookup loads one small file
PRICE_HISTORY_MIN_GAP = 1800        # hand-started runs within 30 minutes don't count twice in the day's average


def day_number(ts):
    return int(ts // 86400)


def market_points(rows):
    """Per item in one house (random-suffix versions left out): (market price in copper, listings), where the market
    price is the cheapest 20% of units for sale, as everywhere else on Margin."""
    per = {}
    for _, item_id, quantity, buyout, *rest in rows:
        if rest and rest[0]:
            continue
        q = max(quantity, 1)
        per.setdefault(item_id, []).append((buyout / q, q))
    out = {}
    for item_id, units in per.items():
        units.sort()
        total, acc, price = sum(q for _, q in units), 0, units[0][0]
        for unit, q in units:
            acc += q
            price = unit
            if acc >= total * 0.2:
                break
        out[item_id] = (int(round(price)), len(units))
    return out


def _series_set(series, day, price, listed):
    """series = [first day, [market price per day], [listings per day]], one entry per day (0 = not listed that day)."""
    start, prices, counts = series
    i = day - start
    while len(prices) < i:
        prices.append(0)
        counts.append(0)
    if i == len(prices):
        prices.append(price)
        counts.append(listed)
    else:
        prices[i], counts[i] = price, listed


def _load_shard(path):
    try:
        data = load_json(path, None)
        return data if isinstance(data, dict) else None
    except Exception as err:   # a damaged file costs that file's history, never the update
        print(f"WARNING: price history file {path.name} unreadable, starting it again: {err}", file=sys.stderr)
        return None


def _save_atomic(path, data):
    tmp = path.with_suffix(".tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    os.replace(tmp, path)   # a run cut off mid-save leaves the old file, not half a file


def seed_price_history(shards, config):
    """First run only: the default house's existing history (cache/history.json, a price every 6 hours, about 28 days)
    becomes daily points, so its charts aren't empty on day one. Listings are unknown for those days (0)."""
    old = load_json(HISTORY_FILE, None)
    if not old or not isinstance(old.get("times"), list) or not isinstance(old.get("items"), dict):
        return 0
    house = f"{int(old.get('ruleset', config.get('ruleset', 2)))}:{old.get('house')}"
    days = [day_number(t) for t in old["times"]]
    seeded = 0
    for item_id, series in old["items"].items():
        by_day = {}
        for d, v in zip(days, series):
            if v:
                by_day.setdefault(d, []).append(v)
        if not by_day:
            continue
        shard = shards.setdefault(int(item_id) % PRICE_HISTORY_SHARDS, {"items": {}, "acc": {}})
        first = min(by_day)
        ser = [first, [], []]
        for d in sorted(by_day):
            _series_set(ser, d, int(sum(by_day[d]) / len(by_day[d])), 0)
        shard["items"].setdefault(str(item_id), {})[house] = ser
        seeded += 1
    return seeded


MONTH_DAYS, MONTH_ITEMS = 28, 420


def month_rows(shards, names, house, today, days=MONTH_DAYS, most=MONTH_ITEMS):
    """One house's last month in one small file, for the Prices page (pull the day back and see what moved since).
    {"first": day number, "days": n, "items": [[id, name, quality, usually listed, usual day-to-day move, [copper a day]]]}.
    Only what trades steadily: priced on nearly every day, 10 or more usually listed, worth 20 silver or more; the 420
    with the most gold up. A day nobody listed it carries the day before."""
    lists = [(i, by[house]) for shard in shards.values() for i, by in shard.get("items", {}).items() if house in by]
    if not lists:
        return None
    first = max(today - days + 1, min(ser[0] for _, ser in lists))
    n = today - first + 1
    if n < 2:
        return None
    rows = []
    for item_id, (start, prices, counts) in lists:
        def on(values, day):
            k = day - start
            return values[k] if 0 <= k < len(values) else 0
        line = [on(prices, first + k) for k in range(n)]
        have = [x for x in line if x]
        if item_id not in names or not line[-1] or len(have) < n * 0.85:
            continue
        listed = statistics.median([on(counts, first + k) for k in range(max(0, n - 10), n)])
        if listed < 10 or statistics.median(have) < 2000:
            continue
        line[0] = line[0] or have[0]
        for k in range(1, n):
            line[k] = line[k] or line[k - 1]
        swing = statistics.median([abs(line[k] / line[k - 1] - 1) for k in range(1, n)])
        rows.append((line[-1] * listed, [int(item_id), names[item_id][0], names[item_id][1], round(listed), round(swing, 3), line]))
    rows.sort(key=lambda r: -r[0])
    return {"first": first, "days": n, "items": [r[1] for r in rows[:most]]}


def build_price_history(listings, config, updated, now=None, extra_names=None):
    """Keeps a daily point (average market price and listings over the day's hourly runs) for every item at every house,
    for the last `price_history.days` days (30), in cache/price_history/ (kept between runs). Today's point is updated in
    place each run. Publishes site/history/<shard>.json ({"items": {id: {house: [first day, [price copper], [listings]]}}},
    0 = not listed that day) and site/history/index.json."""
    settings = config.get("price_history") or {}
    if settings.get("enabled", True) is False or not listings:
        return
    keep = int(settings.get("days", 30))
    now = int(now if now is not None else time.time())
    today = day_number(now)
    oldest = today - keep + 1
    PRICE_HISTORY_DIR.mkdir(parents=True, exist_ok=True)
    meta_path = PRICE_HISTORY_DIR / "meta.json"
    meta = _load_shard(meta_path) or {}
    fresh = not meta
    count_this_run = now - int(meta.get("last") or 0) >= PRICE_HISTORY_MIN_GAP
    new_day = meta.get("day") != today

    shards = {}
    for n in range(PRICE_HISTORY_SHARDS):
        data = _load_shard(PRICE_HISTORY_DIR / f"{n}.json")
        if data and isinstance(data.get("items"), dict):
            shards[n] = data
    seeded = seed_price_history(shards, config) if fresh else 0

    current = {}
    if count_this_run:
        for key, rows in listings.items():
            for item_id, (price, listed) in market_points(rows).items():
                current.setdefault(item_id % PRICE_HISTORY_SHARDS, []).append((str(item_id), key, price, listed))

    houses, series_count, size = set(), 0, 0
    site_dir = SITE_DIR / "history"
    site_dir.mkdir(parents=True, exist_ok=True)
    for n in range(PRICE_HISTORY_SHARDS):
        shard = shards.setdefault(n, {"items": {}, "acc": {}})
        items = shard.setdefault("items", {})
        acc = shard.get("acc") if isinstance(shard.get("acc"), dict) else {}
        if acc.get("day") != today:
            acc = {"day": today, "sums": {}}   # a new day: yesterday's average is already in the series
        sums = acc.setdefault("sums", {})
        for item_id, house, price, listed in current.get(n, ()):
            k = item_id + "|" + house
            a = sums.get(k)
            if a:
                a[0] += price
                a[1] += listed
                a[2] += 1
            else:
                a = sums[k] = [price, listed, 1]
            by_house = items.setdefault(item_id, {})
            ser = by_house.get(house)
            if not ser or ser[0] + len(ser[1]) - 1 < oldest:   # nothing recent: start it again
                ser = by_house[house] = [today, [], []]
            _series_set(ser, today, int(a[0] / a[2]), round(a[1] / a[2]))
        shard["acc"] = acc
        if new_day or fresh:   # once a day: drop days older than `keep`, and series with nothing left
            for item_id in list(items):
                by_house = items[item_id]
                for house in list(by_house):
                    start, prices, counts = by_house[house]
                    if start < oldest:
                        cut = oldest - start
                        prices, counts, start = prices[cut:], counts[cut:], oldest
                        by_house[house] = [start, prices, counts]
                    if not any(prices):
                        del by_house[house]
                if not by_house:
                    del items[item_id]
        _save_atomic(PRICE_HISTORY_DIR / f"{n}.json", shard)
        _save_atomic(site_dir / f"{n}.json", {"items": items})
        size += (site_dir / f"{n}.json").stat().st_size
        for by_house in items.values():
            houses.update(by_house)
            series_count += len(by_house)
    # The search index: name and quality of every item with history (game scans, then Blizzard's names).
    try:
        game, _ = load_game_items()
    except Exception:
        game = {}
    blizzard = (load_json(ITEM_CACHE, {}) or {}).get("items") or {}
    ids = set()
    for n in range(PRICE_HISTORY_SHARDS):
        ids.update(shards[n].get("items", {}).keys())
    names, unnamed = {}, 0
    for item_id in ids:
        row = game.get(item_id)
        if row and row[6]:
            names[item_id] = [row[6], row[1] if isinstance(row[1], int) else 1]
        elif extra_names and extra_names.get(item_id):
            q = item_quality(item_id, game, blizzard)
            names[item_id] = [extra_names[item_id], 1 if q is None else q]
        elif blizzard.get(item_id) and blizzard[item_id][2]:   # Blizzard's item lookups (made for the flips)
            q = item_quality(item_id, game, blizzard)
            names[item_id] = [blizzard[item_id][2], 1 if q is None else q]
        else:
            unnamed += 1
    save_json(site_dir / "names.json", {"items": names})
    for house in sorted(houses):   # the Prices page's month, one file a house
        try:
            month = month_rows(shards, names, house, today)
            if month:
                save_json(site_dir / f"month-{house.replace(':', '-')}.json", month)
        except Exception as err:   # an extra: the page works without it
            print(f"WARNING: the month file for {house} was skipped: {err}", file=sys.stderr)
    if count_this_run:
        meta["last"] = now
    meta["day"] = today
    meta.setdefault("started", now)
    _save_atomic(meta_path, meta)
    save_json(site_dir / "index.json", {"updated": updated, "today": today, "days": keep, "shards": PRICE_HISTORY_SHARDS,
                                        "started": meta["started"], "houses": sorted(houses),
                                        "format": "items: {item id: {house: [first day, [market price copper per day], "
                                                  "[listings per day]]}}, 0 = not listed; day = Unix time / 86400"})
    print(f"Price history: {series_count} item/house series in {PRICE_HISTORY_SHARDS} files ({size / 1e6:.1f} MB), "
          f"{len(houses)} houses, {keep} days kept" + (f", {seeded} items seeded from the default house's history" if seeded else "")
          + ("" if count_this_run else " (this run not counted: another ran under 30 minutes ago)")
          + f". Search index: {len(names)} names" + (f" ({unnamed} items without a name yet)" if unnamed else "") + ".")


# ----------------------------------------------------------------------------
# Item pages for search engines: site/item/<name>.html, one per item with price history
# ----------------------------------------------------------------------------
def _slug(name):
    out = "".join(ch.lower() if ch.isalnum() else "-" for ch in name)
    while "--" in out:
        out = out.replace("--", "-")
    return out.strip("-") or "item"


def _house_label(h):
    """Like the site: "Horde · PvP" (faction from Blizzard's name, ruleset from config house_labels)."""
    name = str(h.get("name") or "")
    faction = next((f for f in ("Alliance", "Horde", "Blackwater") if name.lower().startswith(f.lower())), "")
    base = h.get("label") or f"House {h.get('id')}"
    return f"{faction} · {base}" if faction else f"{name or 'House'} · {base}"


def _copper_text(c):
    c = int(round(c))
    g, s_, cp = c // 10000, c % 10000 // 100, c % 100
    parts = []
    if g:
        parts.append(f"{g:,}g")
    if s_ and g < 1000:
        parts.append(f"{s_}s")
    if cp and g < 10:
        parts.append(f"{cp}c")
    return " ".join(parts) or "0c"


def _coins_html(c):
    """Like _copper_text, with Margin's coins: "5s 16c" as 5<coin> 16<coin>. The letter stays in the text (hidden behind
    the coin) so copying and search engines still read "5s 16c"."""
    return re.sub(r"(\d)([gsc])\b", lambda m: f'{m.group(1)}<i class="cn {m.group(2)}">{m.group(2)}</i>', _copper_text(c))


def _date_text(ts):
    """12/17/2026, 21:36 UTC (pages are written in UTC; a small script shows the reader's own time)."""
    return datetime.fromtimestamp(ts, timezone.utc).strftime("%m/%d/%Y, %H:%M UTC")


def _count_text(n):
    """62,506 / 4.5: whole numbers with commas from 10 up."""
    return f"{round(n):,}" if n >= 10 else f"{round(n, 1):g}"


def build_item_pages(data, house_lists, all_recipes, profession_data, config, now=None):
    """One small static page per item with price history (title "<item> price in WoW Forever"): today's price at every
    house, the default house's 30-day chart and normal price, sold per day, what it crafts into, which dungeons drop it.
    Plus site/sitemap.xml so search engines find them. Pages link to the live Prices tab for the full, interactive view."""
    import html as H
    settings = config.get("item_pages") or {}
    if settings.get("enabled", True) is False:
        return
    now = int(now if now is not None else time.time())
    today = day_number(now)
    site_url = str(config.get("site_url") or "https://margintools.app").rstrip("/")
    names = ((load_json(SITE_DIR / "history" / "names.json", {}) or {}).get("items")) or {}
    if not names:
        return
    labels = {}
    for rid, houses in house_lists.items():
        for h in houses:
            labels[f"{rid}:{h['id']}"] = _house_label(h)
    default_key = f"{data.get('ruleset')}:{data.get('default_house')}"
    default_label = labels.get(default_key, "your auction house")
    sales = load_json(SITE_DIR / "sales.json", None) or {}
    icon_host, icon_paths = ICON_HOST, icon_addresses()
    sold_default = ((sales.get("houses") or {}).get(default_key)) or {}
    sold_hours = sales.get("hours") or []
    # what each item crafts into (default house prices, 25th percentile, 5% cut) and which profession
    prices = (data.get("prices") or {}).get(str(data.get("default_house"))) or {}
    vendor = data.get("vendor") or {}
    cut = float(data.get("ah_cut", 0.05))

    def each(item_id, allow_vendor=True):
        row = prices.get(str(item_id))
        if row and len(row) > 1 and row[1] > 0:
            return row[1]
        return vendor.get(str(item_id)) if allow_vendor else None

    crafts_into, made_from, together, by_prof = {}, {}, {}, {}
    for prof in profession_data:
        for r in prof["recipes"]:
            if not r.get("item_id"):
                continue
            costs = [each(g["id"]) for g in r["reagents"]]
            sell = each(r["item_id"], False)
            profit = None
            if sell and all(c for c in costs):
                profit = ((r.get("qty") or 1) * sell * (1 - cut) - sum(c * g["qty"] for c, g in zip(costs, r["reagents"]))) * COPPER_PER_GOLD
            for g in r["reagents"]:
                crafts_into.setdefault(str(g["id"]), []).append((r.get("item") or r["name"], prof["name"], r.get("skill") or 0, profit, str(r["item_id"])))
            made_from.setdefault(str(r["item_id"]), []).append((r, prof["name"], costs, sell))
            ids = [str(g["id"]) for g in r["reagents"]]
            for a in ids:   # materials used together in recipes are related
                for b in ids:
                    if a != b:
                        together.setdefault(a, {})[b] = together.setdefault(a, {}).get(b, 0) + 1
            by_prof.setdefault(prof["name"], []).append((r.get("skill") or 0, str(r["item_id"])))
    dungeon_drops = {}
    loot = load_json(ROOT / "dungeons" / "dungeon_loot.json", None) or {}
    for d in loot.get("dungeons") or []:
        for item_id, count in (d.get("drops") or {}).items():
            dungeon_drops.setdefault(str(item_id), []).append((count, d["name"]))

    # the pages' one small script, shared (cached once instead of inside 6,000 pages); ?v= changes with it
    (SITE_DIR / "item.js").write_text(ITEM_SCRIPT, encoding="utf-8")
    script_v = hashlib.sha256(ITEM_SCRIPT.encode()).hexdigest()[:8]
    out_dir = SITE_DIR / "item"
    if out_dir.exists():
        for old in out_dir.glob("*.html"):
            old.unlink()
    out_dir.mkdir(parents=True, exist_ok=True)
    # first: which items get a page, and their addresses (so pages can link to each other). An item keeps the address
    # it was first given (cache/item_pages.json): a search engine that found it must never hit a 404 later, whether
    # two items share a name and come back in another order, or the item stops being listed for a while.
    registry_path = CACHE_DIR / "item_pages.json"
    reg_file = load_json(registry_path, {}) or {}
    registry = reg_file.get("slugs") or {}
    reg_names = reg_file.get("names") or {}   # names kept for items whose price history has run out
    if not registry:   # first run with the registry: start from the addresses the live site has now
        try:
            with urllib.request.urlopen(f"{site_url}/history/names.json", timeout=30) as response:
                for iid, row in ((json.load(response) or {}).get("items") or {}).items():
                    if isinstance(row, list) and len(row) > 2 and row[2]:
                        registry[str(iid)] = str(row[2])
            print(f"Item pages: {len(registry)} addresses taken from the live site.")
        except Exception as err:
            print(f"WARNING: couldn't read the live item addresses ({err}); new ones are given out.", file=sys.stderr)
    taken = {sl: iid for iid, sl in registry.items()}
    used, urls, written, pages, slug_of = dict(taken), [], 0, [], {}
    for n in range(PRICE_HISTORY_SHARDS):
        shard = _load_shard(PRICE_HISTORY_DIR / f"{n}.json") or {}
        for item_id, by_house in (shard.get("items") or {}).items():
            if item_id not in names:
                continue
            now_rows = []
            for key, (start, ps, ls) in by_house.items():
                last = len(ps) - 1
                while last >= 0 and not ps[last]:
                    last -= 1
                if last >= 0 and start + last >= today - 1:
                    now_rows.append((ps[last], ls[last], key))
            # every item with price history keeps an address, listed lately or not (it may have had a page before)
            slug = registry.get(item_id)
            if not slug:
                slug = _slug(names[item_id][0])
                if slug in used and used[slug] != item_id:
                    slug = f"{slug}-{item_id}"
                registry[item_id] = slug
            used[slug] = item_id
            if not now_rows:
                continue   # nothing listed anywhere lately: a short page further down, not the full one
            now_rows.sort()
            slug_of[item_id] = slug
            pages.append((item_id, by_house, now_rows, slug))

    def link(iid, text):
        sl = slug_of.get(str(iid))
        q = names.get(str(iid), [None, 1])[1] if str(iid) in names else 1
        return (f'<a class="q{max(0, min(5, int(q or 1)))}" href="{sl}">{H.escape(text)}</a>' if sl else H.escape(text))

    def item_name(iid):
        return (names.get(str(iid)) or [None])[0] or (data.get("names") or {}).get(str(iid)) or f"Item {iid}"

    for item_id, by_house, now_rows, slug in pages:
        name, quality = names[item_id][0], names[item_id][1]
        mine = by_house.get(default_key)
        chart, normal, now_mine, listed_mine = "", None, None, None
        if mine:
            start, ps, ls = mine
            days = [(start + i, p) for i, p in enumerate(ps) if start + i >= today - 29]
            past = sorted(p for d, p in days if p and today - 14 <= d < today) or sorted(p for d, p in days if p)
            normal = past[(len(past) - 1) // 2] if past else None
            now_mine = next((p for d, p in reversed(days) if p and d >= today - 1), None)
            listed_by_day = {start + i: (ls[i] if i < len(ls) else None) for i in range(len(ps))}
            if now_mine:
                listed_mine = next((listed_by_day.get(d) for d, p in reversed(days) if p and d >= today - 1), None)
            vals = [p for _, p in days if p] + ([normal] if normal else [])
            if len(vals) >= 2:
                lo, hi = min(vals), max(vals)
                pad = (hi - lo) * 0.12 or hi * 0.1 or 1
                lo, hi = max(0, lo - pad), hi + pad
                # the chart spans the days there are (a week at least), not always 30: a few days of history
                # used to sit squashed against the right edge
                first = min(d for d, p in days if p)
                span = max(today - first, 6)
                def X(d): return 10 + (d - (today - span)) * (580 / span)
                def Y(p): return 150 - (p - lo) / (hi - lo) * 135
                path, pen, pts = [], False, []
                for d, p in days:
                    if p:
                        path.append(("L" if pen else "M") + f"{X(d):.1f} {Y(p):.1f}")
                        pen = True
                        lst = listed_by_day.get(d)
                        pts.append([round(X(d), 1), round(Y(p), 1), datetime.fromtimestamp(d * 86400, timezone.utc).strftime("%m/%d/%Y"),
                                    _copper_text(p), lst if isinstance(lst, int) else None])
                    else:
                        pen = False
                # hover or tap: the day, its price and how many were listed (the script below the page reads data-pts)
                chart = (f'<div class="ichart-wrap"><svg class="ichart" viewBox="0 0 600 160" role="img" aria-label="{H.escape(name)} market price at '
                         f'{H.escape(default_label)}, last {span + 1} days" data-pts="{H.escape(json.dumps(pts, separators=(",", ":")))}">'
                         + (f'<line x1="10" x2="590" y1="{Y(normal):.1f}" y2="{Y(normal):.1f}" class="n"/>' if normal else "")
                         + f'<path d="{"".join(path)}" class="p"/><line class="hl" x1="0" x2="0" y1="0" y2="160" visibility="hidden"/>'
                         + '<circle class="hd" r="4.5" visibility="hidden"/></svg><div class="itip" hidden></div></div>'
                         f'<p class="hint">Last {span + 1} days at {H.escape(default_label)}: from {_coins_html(min(v for v in vals))} '
                         f'to {_coins_html(max(v for v in vals))}. Dashed line: normal price. Hover or tap for a day.</p>')
        sold = None
        series = sold_default.get(item_id)
        if series and sold_hours:
            k = len(series)
            watched = sum(sold_hours[max(0, k - 7):k]) or 0
            units = sum(series[max(0, k - 7):k])
            sold = units / watched * 24 if watched >= 12 else None
        cheapest = now_rows[0]
        desc = (f"{name} sells for {_copper_text(now_mine or cheapest[0])} at "
                f"{default_label if now_mine else labels.get(cheapest[2], 'the auction house')} in WoW Forever"
                + (f", normally {_copper_text(normal)}" if normal else "")
                + ". Today's price at every auction house, 30-day price history and what it crafts into, updated hourly.")
        rows = "".join(f'<tr><td>{H.escape(labels.get(k, k))}{" <b>(cheapest)</b>" if i == 0 and len(now_rows) > 1 else ""}</td>'
                       f'<td class="num">{_coins_html(p)}</td><td class="num">{_count_text(l) if l else "-"}</td></tr>'
                       for i, (p, l, k) in enumerate(now_rows[:12]))
        # markets where today's only listings were far above every other market: shown, but marked as left out
        out = sorted((v[0], v[1], k) for k, by in INFLATED_INFO.items() for iid, v in by.items() if str(iid) == str(item_id))
        if out:
            rows += "".join(f'<tr class="out"><td>{H.escape(labels.get(k, k))} <span>left out</span></td>'
                            f'<td class="num"><s>{_coins_html(p)}</s></td><td class="num">{_count_text(l) if l else "-"}</td></tr>' for p, l, k in out[:6])
            rows += ('<tr class="out-note"><td colspan="3">Left out: listed far above every other market, so Margin '
                     "doesn't use it for prices or sales counts.</td></tr>")
        crafts = sorted(crafts_into.get(item_id, []), key=lambda c: -(c[3] if c[3] is not None else -1e12))[:8]
        craft_html = "".join(f'<li>{link(c[4], c[0])} <span>· {H.escape(c[1])}{" " + str(c[2]) if c[2] else ""}</span>'
                             + (f' <b class="{"pos" if c[3] >= 0 else "neg"}">{"+" if c[3] >= 0 else "-"}{_copper_text(abs(c[3]))} profit</b>' if c[3] is not None else "")
                             + '</li>' for c in crafts)
        # Made from: the recipe that makes it, its materials (linked) and what crafting it costs here
        made_html = ""
        for r, pname, costs, sell in (made_from.get(item_id) or [])[:2]:
            mats = ", ".join(f'{g["qty"]} {link(g["id"], g.get("name") or item_name(g["id"]))}' for g in r["reagents"])
            cost = sum(c * g["qty"] for c, g in zip(costs, r["reagents"])) / (r.get("qty") or 1) if all(costs) else None
            made_html += (f'<li>{mats} <span>· {H.escape(pname)}{" " + str(r.get("skill")) if r.get("skill") else ""}</span>'
                          + (f' <b>about {_copper_text(cost * COPPER_PER_GOLD)} to craft each</b>' if cost else "") + '</li>')
        # Related: materials used alongside it, or other crafts of its profession at a similar skill
        rel, seen_rel = [], {item_id}
        for other, _n in sorted((together.get(item_id) or {}).items(), key=lambda kv: -kv[1]):
            if other in slug_of and other not in seen_rel:
                rel.append(other)
                seen_rel.add(other)
        for r, pname, _c, _s in (made_from.get(item_id) or [])[:1]:
            sk = r.get("skill") or 0
            for osk, oid in sorted(by_prof.get(pname, []), key=lambda t: abs(t[0] - sk)):
                if len(rel) >= 8:
                    break
                if oid in slug_of and oid not in seen_rel:
                    rel.append(oid)
                    seen_rel.add(oid)
        rel_html = " · ".join(link(o, item_name(o)) for o in rel[:8])
        drops = sorted(dungeon_drops.get(item_id, []), reverse=True)[:4]
        def per_clear(c):
            return f"{round(c):,}" if c >= 10 else (f"{c:.1f}" if c >= 1 else f"{c:.2f}")
        drop_html = "".join(f'<li>{H.escape(dname)} <span>· about {per_clear(cnt)} a full clear</span></li>' for cnt, dname in drops)
        # The top (12/17/2026): the price, big, against its normal price; then the cheapest market, how many are listed
        # and sold a day. The price is the market price (the cheapest 20% of what's listed), as everywhere on Margin.
        big = now_mine or cheapest[0]
        if now_mine and normal:
            pct = (now_mine - normal) / normal * 100
            vs = ("right at its normal price of " if abs(pct) < 1 else
                  f'<b>{round(abs(pct))}% {"above" if pct > 0 else "below"}</b> its normal price of ') + _coins_html(normal)
        else:
            vs = ""
        where = (f"Market price at {H.escape(default_label)}" if now_mine else
                 f"Not listed at {H.escape(default_label)} today. Cheapest at {H.escape(labels.get(cheapest[2], cheapest[2]))}.")
        total = sum(l for _p, l, _k in now_rows if isinstance(l, int))
        facts = []
        if now_mine and len(now_rows) > 1:
            facts.append(f'<div><small>Cheapest market today</small><b>{_coins_html(cheapest[0])}</b><em>{H.escape(labels.get(cheapest[2], cheapest[2]))}</em></div>')
        if listed_mine:
            facts.append(f'<div><small>Listed here</small><b>{_count_text(listed_mine)}</b>'
                         + (f'<em>across all {len(now_rows)} markets: {_count_text(total)}</em>' if len(now_rows) > 1 else "") + '</div>')
        elif total:
            facts.append(f'<div><small>Listed</small><b>{_count_text(total)}</b><em>across {len(now_rows)} market{"s" if len(now_rows) != 1 else ""}</em></div>')
        if sold:
            facts.append(f'<div><small>Sold a day</small><b>about {_count_text(sold)}</b><em>at {H.escape(default_label)}</em></div>')
        ipath = icon_paths.get(str(item_id))
        icon = (f'<span class="ii q{max(0, min(5, int(quality or 1)))}b iicon"><img src="{H.escape(icon_host + ipath)}" alt="" width="56" height="56"></span>'
                if ipath else "")
        stats = (f'<div class="inow"><div class="ibig">{_coins_html(big)}</div>' + (f'<div class="ivs">{vs}</div>' if vs else "")
                 + f'<div class="iat">{where}</div></div>' + (f'<div class="ifacts">{"".join(facts)}</div>' if facts else ""))
        page = ITEM_PAGE.format(
            name=H.escape(name), name_json=json.dumps(name)[1:-1].replace("<", "\\u003c"), home=site_url, q=max(0, min(5, int(quality or 1))), desc=H.escape(desc), url=f"{site_url}/item/{slug}",
            card=H.escape(icon_host + ipath) if ipath else f"{site_url}/og/prices.jpg?v=3", cardkind="summary" if ipath else "summary_large_image",   # (a pasted item link shows the item's own icon)
            id=item_id, stats=stats, chart=chart, rows=rows, icon=icon, ts=now, script=script_v,
            crafts=(f'<h2 class="group-h">Made from</h2><ul class="ilist">{made_html}</ul>' if made_html else "")
            + (f'<h2 class="group-h">Used to craft</h2><ul class="ilist">{craft_html}</ul>' if craft_html else ""),
            related=(f'<h2 class="group-h">Related items</h2><p class="irel">{rel_html}</p>' if rel_html else ""),
            drops=(f'<h2 class="group-h">Dungeons that drop it</h2><ul class="ilist">{drop_html}</ul>' if drop_html else ""),
            updated=_date_text(now))
        (out_dir / f"{slug}.html").write_text(page, encoding="utf-8")
        urls.append(f"{site_url}/item/{slug}")
        written += 1
    # Items that had a page but aren't listed anywhere lately keep a short page at the same address (not in the
    # sitemap, and asking search engines not to list it) instead of a 404.
    live = {iid for iid, *_ in pages}
    resting = 0
    for iid, slug in sorted(registry.items()):
        if iid in live or (out_dir / f"{slug}.html").exists():
            continue
        known = names.get(iid) or reg_names.get(iid) or [None, 1]
        nm = known[0] or f"Item {iid}"
        q = (known[1] if len(known) > 1 else 1) or 1
        note = ('<div class="stat"><div class="stat-l">Auction house</div><div class="stat-v">Not listed at any market '
                'in the last few days</div></div>')
        page = ITEM_PAGE.format(
            name=H.escape(nm), name_json=json.dumps(nm)[1:-1].replace("<", "\\u003c"), home=site_url, q=max(0, min(5, int(q))),
            desc=H.escape(f"{nm} isn't listed at any WoW Forever market right now. Margin shows its price again once it is."),
            url=f"{site_url}/item/{slug}", id=iid, stats=f'<div class="stats">{note}</div>', chart="", rows="", crafts="",
            related="", drops="", icon="", ts=now, script=script_v, updated=_date_text(now),
        card=f"{site_url}/og/prices.jpg?v=3", cardkind="summary_large_image")
        page = page.replace('<meta charset="utf-8">', '<meta charset="utf-8">\n<meta name="robots" content="noindex">', 1)
        (out_dir / f"{slug}.html").write_text(page, encoding="utf-8")
        slug_of[iid] = slug
        resting += 1
    for iid in registry:
        if iid in names:
            reg_names[iid] = list(names[iid][:2])
    save_json(registry_path, {"slugs": registry, "names": reg_names})
    if resting:
        print(f"Item pages: {resting} items not listed lately keep a short page at their address (not in the sitemap).")
    # The search index learns each item's page, so the Prices tab can link to it.
    slug_of = {iid: sl for sl, iid in used.items() if (out_dir / f"{sl}.html").exists()}
    for iid, row in names.items():
        if iid in slug_of:
            names[iid] = [row[0], row[1], slug_of[iid]]
    save_json(SITE_DIR / "history" / "names.json", {"items": names})
    sitemap = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
    for u in [site_url + "/", site_url + "/whats-new.html", site_url + "/upload.html"] + sorted(urls):
        sitemap.append(f"<url><loc>{H.escape(u)}</loc></url>")
    sitemap.append("</urlset>")
    (SITE_DIR / "sitemap.xml").write_text("\n".join(sitemap), encoding="utf-8")
    print(f"Item pages: {written} written to site/item/, listed in sitemap.xml.")


# Item pages' one script: the "updated" time in the reader's own time, and the chart's hover/tap label.
ITEM_SCRIPT = r"""(function(){
var t=document.querySelector("time[data-ts]");
if(t){var d=new Date(+t.getAttribute("data-ts")*1000),h=d.getHours(),m=d.getMinutes(),p=function(n){return(n<10?"0":"")+n};
t.textContent=p(d.getMonth()+1)+"/"+p(d.getDate())+"/"+d.getFullYear()+" at "+((h+11)%12+1)+":"+p(m)+" "+(h<12?"AM":"PM");}
var svg=document.querySelector(".ichart[data-pts]");if(!svg)return;
var pts;try{pts=JSON.parse(svg.getAttribute("data-pts"))}catch(e){return}if(!pts||!pts.length)return;
var tip=svg.parentNode.querySelector(".itip"),hl=svg.querySelector(".hl"),hd=svg.querySelector(".hd");
function coins(x){return x.replace(/(\d)([gsc])\b/g,'$1<i class="cn $2">$2</i>')}
function show(ev){var r=svg.getBoundingClientRect();if(!r.width)return;var x=(ev.clientX-r.left)/r.width*600,b=pts[0];
pts.forEach(function(q){if(Math.abs(q[0]-x)<Math.abs(b[0]-x))b=q});
hl.setAttribute("x1",b[0]);hl.setAttribute("x2",b[0]);hl.setAttribute("visibility","visible");
hd.setAttribute("cx",b[0]);hd.setAttribute("cy",b[1]);hd.setAttribute("visibility","visible");
tip.innerHTML="<b>"+b[2]+"</b>"+coins(b[3])+(b[4]!=null?" \u00b7 "+b[4].toLocaleString("en-US")+" listed":"");
var px=b[0]/600*r.width;tip.style.left=Math.max(70,Math.min(r.width-70,px))+"px";tip.hidden=false}
function hide(){tip.hidden=true;hl.setAttribute("visibility","hidden");hd.setAttribute("visibility","hidden")}
svg.addEventListener("pointermove",show);svg.addEventListener("pointerdown",show);
svg.addEventListener("pointerleave",function(e){if(e.pointerType==="mouse")hide()});
document.addEventListener("pointerdown",function(e){if(!svg.contains(e.target))hide()});
})();"""

ITEM_PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{name} price in WoW Forever | Margin</title>
<meta name="description" content="{desc}">
<link rel="canonical" href="{url}">
<meta property="og:title" content="{name} price in WoW Forever">
<meta property="og:description" content="{desc}">
<meta property="og:site_name" content="Margin">
<meta property="og:image" content="{card}">
<meta name="twitter:card" content="{cardkind}">
<script type="application/ld+json">{{"@context":"https://schema.org","@type":"BreadcrumbList","itemListElement":[{{"@type":"ListItem","position":1,"name":"Margin","item":"{home}/"}},{{"@type":"ListItem","position":2,"name":"Prices","item":"{home}/#s=prices"}},{{"@type":"ListItem","position":3,"name":"{name_json}","item":"{url}"}}]}}</script>
<link rel="icon" href="/favicon.svg?v=4" type="image/svg+xml">
<link rel="icon" href="/favicon-32.png?v=4" type="image/png" sizes="32x32">
<link rel="apple-touch-icon" href="/apple-touch-icon.png?v=4" sizes="180x180">
<link rel="stylesheet" href="../style.css">
<script>try{{var t=localStorage.getItem("forever-theme");if(t==="light"||t==="graphite")document.documentElement.setAttribute("data-theme",t)}}catch(e){{}}if("currentCSSZoom" in Element.prototype)document.documentElement.classList.add("grows")</script>
<style>
.ipage{{max-width:860px;margin:0 auto;padding:28px 18px 60px}}
.ipage h1{{font:700 2rem var(--serif);letter-spacing:.02em;color:var(--gold-hi);margin:0 0 6px}}
.ipage .sub{{color:var(--muted);margin:0 0 18px}}
.ichart{{width:100%;display:block;margin-top:6px}}.ichart .p{{fill:none;stroke:var(--gold);stroke-width:2.5;stroke-linejoin:round}}.ichart .n{{stroke:var(--faint);stroke-dasharray:5 5}}
.itable{{width:100%;border-collapse:collapse}}.itable td,.itable th{{padding:8px 10px;border-bottom:1px solid var(--rowline);text-align:left}}.itable .num{{text-align:right}}
.itable .out td,.itable .out s{{color:var(--faint)}}.itable .out span{{font-size:.8rem}}.itable .out-note td{{color:var(--faint);font-size:.82rem;border-bottom:0}}
.ilist{{padding-left:18px;line-height:1.8}}.ilist span{{color:var(--muted)}}
.ipage a[class^=q]{{text-decoration:none;border-bottom:1px dotted currentColor}}.irel{{line-height:2}}
.crumbs{{font-size:.85rem;color:var(--muted);margin:0 0 12px}}.crumbs a{{color:var(--body2);padding:0;margin:0;display:inline}}
.ihead{{display:flex;align-items:center;gap:16px}}.ihead h1{{margin:0}}.ihead .sub{{margin:4px 0 0}}
.iicon{{width:56px;height:56px;border-radius:8px}}
.inow{{display:flex;flex-wrap:wrap;align-items:baseline;gap:6px 28px;margin:24px 0 6px}}
.ibig{{font:800 3rem/1 var(--sans);font-variant-numeric:tabular-nums;letter-spacing:-.01em;color:var(--text)}}
.ibig .cn{{width:.42em;height:.42em;vertical-align:.52em;margin:0 .1em 0 .04em}}
.ivs{{color:var(--muted);font-size:.98rem}}.ivs b{{color:var(--gold-hi)}}
.iat{{flex-basis:100%;color:var(--muted);font-size:.9rem}}
.ifacts{{display:grid;grid-template-columns:repeat(auto-fit,minmax(180px,1fr));border-top:1px solid var(--line);border-bottom:1px solid var(--line);margin:20px 0 10px}}
.ifacts div{{padding:12px 18px 12px 0}}.ifacts div+div{{padding-left:18px;border-left:1px solid var(--line)}}
.ifacts small{{display:block;color:var(--muted);font-size:.8rem}}.ifacts b{{font-size:1.08rem;font-variant-numeric:tabular-nums}}
.ifacts em{{display:block;font-style:normal;color:var(--muted);font-size:.85rem}}
.ichart-wrap{{position:relative}}.ichart .hl{{stroke:var(--line2)}}.ichart .hd{{fill:var(--gold-hi)}}
.itip{{position:absolute;top:8px;transform:translateX(-50%);background:var(--panel2);border:1px solid var(--line2);border-radius:8px;padding:6px 10px;font-size:.82rem;white-space:nowrap;pointer-events:none}}
.itip[hidden]{{display:none}}.itip b{{display:block}}
.isearch{{flex:1;min-width:0;display:flex;max-width:520px;margin-left:auto}}.isearch input{{flex:1;min-width:0;font:inherit;font-size:.9rem;color:var(--text);background:var(--panel);border:1px solid var(--line2);border-radius:999px;padding:8px 16px}}
.isearch input:focus{{outline:2px solid var(--gold);outline-offset:1px}}
.topbar .wrap{{display:flex;flex-wrap:nowrap;align-items:center;gap:16px}}.topbar .brand{{flex:none}}
@media (max-width:640px){{.ibig{{font-size:2.5rem}}.iicon{{width:46px;height:46px}}.ihead h1{{font-size:1.6rem}}.ifacts{{grid-template-columns:1fr 1fr}}
.ifacts div{{padding-right:10px}}.ifacts div:nth-child(odd){{padding-left:0;border-left:0}}.ifacts div:nth-child(3){{grid-column:1/-1;border-top:1px solid var(--line)}}
.brand small{{display:none}}}}
.cta{{display:inline-block;margin-top:22px;padding:11px 22px;border-radius:999px;font-weight:700;text-decoration:none}}
</style>
<link rel="stylesheet" href="../c.css">
<link rel="stylesheet" href="../doc.css">
</head>
<body>
<header class="topbar"><div class="wrap"><a class="brand" href="../"><svg viewBox="0 0 64 64" aria-hidden="true"><defs><linearGradient id="mtgold" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f6e2a4"/><stop offset="0.55" stop-color="#d9b25e"/><stop offset="1" stop-color="#b8893a"/></linearGradient></defs><g fill="none" stroke="url(#mtgold)" stroke-linecap="round" stroke-linejoin="round"><circle cx="26" cy="38" r="21" stroke-width="4.4"/><circle cx="26" cy="38" r="11.5" stroke-width="4.4"/><path d="M32.4 31.6 L50.7 13.3" stroke-width="3.6"/><path d="M43.3 20.7 L50.7 20.3 M43.3 20.7 L43.7 13.3 M46.9 17.1 L54.3 16.8 M46.9 17.1 L47.2 9.7" stroke-width="2.6"/></g><circle cx="26" cy="38" r="5" fill="url(#mtgold)"/><path d="M26 38 L36.6 34.5 L29.5 27.4 Z" fill="url(#mtgold)"/></svg><span><b>MARGIN</b><small>Gold-making tools for WoW Forever</small></span></a><nav class="to" aria-label="Margin sections"><a href="../plan">Plan</a><a href="../crafting">Crafting</a><a href="../routes">Gathering</a><a href="../prices">Prices</a><a href="../dungeons">Dungeons</a><a href="../raid">Raid</a></nav><form class="isearch" action="../" method="get" role="search"><input name="find" type="search" placeholder="Search items, recipes, routes…" aria-label="Search Margin"></form></div></header>
<main class="ipage">
<nav class="crumbs" aria-label="Breadcrumb"><a href="../">Margin</a> › <a href="../#s=prices">Prices</a> › {name}</nav>
<div class="ihead">{icon}<div><h1 class="q{q}">{name}</h1><p class="sub">Price in WoW Forever, updated <time data-ts="{ts}">{updated}</time></p></div></div>
{stats}
{chart}
<h2 class="group-h">Every auction house today</h2>
<table class="itable"><thead><tr><th>Auction house</th><th class="num">Price</th><th class="num">Listed</th></tr></thead><tbody>{rows}</tbody></table>
<p class="hint">Market price: the cheapest 20% of what's listed. Neutral houses take a 15% cut, faction houses 5%.</p>
{crafts}
{drops}
{related}
<a class="cta" href="../#s=prices&amp;i={id}">Open in Margin for the full chart</a>
<p class="hint" style="margin-top:28px">Margin: free gold-making tools for WoW Forever. Crafting profits, flips, farm routes and price history for every auction house. <a href="../">margintools.app</a></p>
</main>
<script src="../item.js?v={script}" defer></script>
<!-- Cloudflare Web Analytics: page views only, no cookies -->
<script defer src="/count.js"></script>
</body>
</html>
"""


def update_history(config, data):
    """Adds one snapshot (25th percentile price, in copper) for the default house every few hours."""
    settings = config.get("history") or {}
    if settings.get("enabled", True) is False:
        return
    gap = float(settings.get("hours_between_points", 6)) * 3600
    max_points = max(2, int(float(settings.get("days", 28)) * 24 * 3600 / gap))
    if data.get("default_fallback"):
        # The usual default realm type failed this run. Keep the saved history as it is rather than restarting it.
        if HISTORY_FILE.exists():
            save_json(SITE_DIR / "history.json", load_json(HISTORY_FILE, {}))
        return
    house = str(data["default_house"])
    ruleset = int(data.get("ruleset", 2))
    hist = load_json(HISTORY_FILE, {}) or {}
    if (hist.get("house") != house or hist.get("ruleset", ruleset) != ruleset
            or not isinstance(hist.get("times"), list) or not isinstance(hist.get("items"), dict)):
        hist = {"house": house, "times": [], "items": {}}
    hist["ruleset"] = ruleset
    now = int(time.time())
    if not hist["times"] or now - hist["times"][-1] >= gap - 600:
        count = len(hist["times"])
        hist["times"].append(now)
        seen = set()
        for item_id, row in (data["prices"].get(house) or {}).items():
            price = row[1] if len(row) > 1 else 0
            series = hist["items"].setdefault(item_id, [None] * count)
            series.append(int(round(price * COPPER_PER_GOLD)) if price and price > 0 else None)
            seen.add(item_id)
        for item_id, series in hist["items"].items():
            if item_id not in seen:
                series.append(None)
        extra = len(hist["times"]) - max_points
        if extra > 0:
            hist["times"] = hist["times"][extra:]
            for item_id in list(hist["items"]):
                hist["items"][item_id] = hist["items"][item_id][extra:]
                if not any(v is not None for v in hist["items"][item_id]):
                    del hist["items"][item_id]
        save_json(HISTORY_FILE, hist)
    save_json(SITE_DIR / "history.json", hist)
    print(f"History: {len(hist['times'])} snapshots for house {house}.")


# ----------------------------------------------------------------------------
# Optional Discord post of the best crafts
# ----------------------------------------------------------------------------
def price_for(data, house, item_id, basis, allow_vendor):
    key = str(item_id)
    override = data["overrides"].get(key)
    if override and override > 0:
        return override
    row = (data["prices"].get(str(house)) or {}).get(key)
    if row and row[basis] and row[basis] > 0:
        return row[basis]
    if allow_vendor:
        vendor = data["vendor"].get(key)
        if vendor and vendor > 0:
            return vendor
    return None


def top_crafts(data, house, per_profession, min_listings=3):
    cut = data.get("ah_cut", 0.05)
    result = []
    for profession in data["professions"]:
        rows = []
        for recipe in profession["recipes"]:
            if not recipe.get("item_id"):
                continue
            sell = price_for(data, house, recipe["item_id"], 1, False)
            listing = (data["prices"].get(str(house)) or {}).get(str(recipe["item_id"]))
            if not sell or not listing or listing[3] < min_listings:
                continue
            cost, ok = 0, True
            for reagent in recipe["reagents"]:
                price = price_for(data, house, reagent["id"], 1, True)
                if price is None:
                    ok = False
                    break
                cost += price * reagent["qty"]
            if ok:
                rows.append((recipe["qty"] * sell * (1 - cut) - cost, recipe["name"], cost))
        rows.sort(reverse=True)
        result.append((profession["name"], rows[:per_profession]))
    return result


def fmt_gold(value):
    return f"{value:,.0f}g" if abs(value) >= 100 else f"{value:.2f}g"


def check_site_errors(config):
    """Site error reports (the page sends script errors to the upload service): tells the alerts channel on Discord
    about each new kind of error once, and again if one keeps happening (every 25 more). Needs the MARGIN_PULL_KEY
    and DISCORD_ALERT_WEBHOOK_URL secrets. Never stops the update."""
    url = str((config.get("uploads") or {}).get("url") or "").rstrip("/")
    key = os.environ.get("MARGIN_PULL_KEY", "").strip()
    hook = os.environ.get("DISCORD_ALERT_WEBHOOK_URL", "").strip()
    if not (url and key):
        return
    try:
        request = urllib.request.Request(f"{url}/errors", headers={"Authorization": f"Bearer {key}", "User-Agent": "margin-update"})
        with urllib.request.urlopen(request, timeout=30) as response:
            errors = json.load(response).get("errors") or []
    except Exception as err:
        print(f"WARNING: could not read site error reports: {err}", file=sys.stderr)
        return
    seen_file = CACHE_DIR / "site_errors_seen.json"
    seen = load_json(seen_file, {}) or {}
    news = []
    for e in sorted(errors, key=lambda x: -int(x.get("count") or 0)):
        sig, count = str(e.get("sig") or ""), int(e.get("count") or 1)
        if not sig:
            continue
        told = int(seen.get(sig) or 0)
        if told == 0 or count >= told + 25:
            news.append(e)
    print(f"Site error reports: {len(errors)} kinds in the last 30 days, {len(news)} to tell Discord about.")
    # Only the ones actually posted are marked as told (8 per post); the rest go out next hour. Kinds no longer
    # reported (the upload service keeps 30 days) are dropped from the list.
    news = news[:8]
    live = {str(e.get("sig") or "") for e in errors}
    seen = {k: v for k, v in seen.items() if k in live}
    if news and hook:
        lines = []
        for e in news:
            where = error_place(e)
            device = "iPhone" if "iPhone" in str(e.get("ua")) else "Android" if "Android" in str(e.get("ua")) else "desktop"
            lines.append(f"- `{str(e.get('msg'))[:180]}` at {where} on {e.get('page') or '/'} ({e.get('count')}x, last on {device}, site {e.get('v') or '?'})")
        # allowed_mentions: report text comes from visitors' browsers, so it must never ping @everyone or anyone
        body = json.dumps({"username": "Margin alerts", "allowed_mentions": {"parse": []},
                           "content": ("Site errors seen on margintools.app:\n" + "\n".join(lines))[:1900]}).encode()
        try:
            urllib.request.urlopen(urllib.request.Request(hook, data=body, headers={"Content-Type": "application/json", "User-Agent": "margin-wow"}), timeout=30)
        except Exception as err:
            print(f"WARNING: could not post site errors to Discord: {err}", file=sys.stderr)
            return
    if hook:
        for e in news:
            seen[str(e.get("sig"))] = int(e.get("count") or 1)
    save_json(seen_file, seen)


def check_raid_suggestions(config):
    """"Is your consumable missing?" suggestions from the site's Raid consumables page: tells the alerts channel on
    Discord about each new one once, so Suln can check it before it's added to data/raid_specs.json. Never stops
    the update."""
    url = str((config.get("uploads") or {}).get("url") or "").rstrip("/")
    key = os.environ.get("MARGIN_PULL_KEY", "").strip()
    hook = os.environ.get("DISCORD_ALERT_WEBHOOK_URL", "").strip()
    if not (url and key and hook):
        return
    try:
        request = urllib.request.Request(f"{url}/suggestions", headers={"Authorization": f"Bearer {key}", "User-Agent": "margin-update"})
        with urllib.request.urlopen(request, timeout=30) as response:
            sugs = json.load(response).get("suggestions") or []
    except Exception as err:
        print(f"WARNING: could not read consumable suggestions: {err}", file=sys.stderr)
        return
    seen_file = CACHE_DIR / "raid_suggestions_seen.json"
    seen = load_json(seen_file, {}) or {}
    # the worker posts each new one the moment it's sent ("posted"); this only catches the ones it couldn't
    news = [x for x in sorted(sugs, key=lambda x: x.get("first") or 0)
            if str(x.get("sig") or "") and str(x["sig"]) not in seen and not x.get("posted")][:10]
    print(f"Consumable suggestions: {len(sugs)} in the last 90 days, {len(news)} new.")
    if not news:
        return
    lines = []
    for x in news:
        # Discord formatting characters are taken out of visitors' text, so it shows as plain words
        clean = lambda v, n: re.sub(r"[*_~|`<>\[\]()#\\]", "", str(v or "").replace("\n", " "))[:n]
        line = f"Missing raid consumable request: \u201c{clean(x.get('item'), 60)}\u201d"
        if x.get("spec"):
            line += f" for \u201c{clean(x.get('spec'), 40)}\u201d"
        line += ". Under review!"
        if int(x.get("count") or 1) > 1:
            line += f" ({x.get('count')} people)"
        if x.get("note"):
            line += f"\nNote: {clean(x.get('note'), 200)}"
        lines.append(line)
    # allowed_mentions: the text comes from visitors, so it must never ping @everyone or anyone
    body = json.dumps({"username": "Margin alerts", "allowed_mentions": {"parse": []},
                       "content": ("\n\n".join(lines))[:1850] + "\nReview: <https://margintools.app/review>"}).encode()
    try:
        urllib.request.urlopen(urllib.request.Request(hook, data=body, headers={"Content-Type": "application/json", "User-Agent": "margin-wow"}), timeout=30)
    except Exception as err:
        print(f"WARNING: could not post consumable suggestions to Discord: {err}", file=sys.stderr)
        return
    for x in news:
        seen[str(x["sig"])] = int(x.get("first") or 0)
    save_json(seen_file, seen)


def error_place(e, repo="ZGHoll/Margin"):
    """Where a site error happened, as "app.js:812:14", taken from the stack when the browser gave no line, with a
    link to that line in the site version that reported it."""
    import re
    src, line, col = str(e.get("src") or ""), int(e.get("line") or 0), int(e.get("col") or 0)
    if not line:
        m = re.search(r"/([a-z-]+\.js)(?:\?[^:\s)]*)?:(\d+):(\d+)", str(e.get("stack") or ""))
        if m:
            src, line, col = m.group(1), int(m.group(2)), int(m.group(3))
    name = src.split("?")[0].rsplit("/", 1)[-1] or "page"
    where = f"{name}:{line}" + (f":{col}" if col else "")
    v = str(e.get("v") or "")
    if line and name.endswith(".js") and re.fullmatch(r"[0-9a-f]{7,40}", v):
        where = f"[{where}](<https://github.com/{repo}/blob/{v}/site/{name}#L{line}>)"
    return where


def maybe_post_discord(config, data):
    settings = config.get("discord") or {}
    url = os.environ.get("DISCORD_WEBHOOK_URL", "").strip()
    if not url or not settings.get("enabled", False):
        return
    state_file = CACHE_DIR / "discord.json"
    state = load_json(state_file, {}) or {}
    gap = float(settings.get("hours_between_posts", 24)) * 3600
    if time.time() - state.get("last", 0) < gap - 600:
        return
    house = data["default_house"]
    house_name = next((h["name"] for h in data["houses"] if h["id"] == house), f"House {house}")
    fields = []
    for name, rows in top_crafts(data, house, int(settings.get("top_n", 5))):
        if rows:
            value = "\n".join(f"{i}. {n} - **{fmt_gold(p)}** profit (cost {fmt_gold(c)})" for i, (p, n, c) in enumerate(rows, 1))
            fields.append({"name": name, "value": value[:1000], "inline": False})
    if not fields:
        return
    embed = {
        "title": "Best crafts right now",
        "description": f"{house_name} auction house, 25th percentile prices, items with 3+ listings.",
        "color": 0xD6B26A,
        "fields": fields,
        "timestamp": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    if config.get("site_url"):
        embed["url"] = config["site_url"]
    body = json.dumps({"username": "Margin", "embeds": [embed]}).encode()
    request = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json", "User-Agent": "margin-wow"})
    try:
        with urllib.request.urlopen(request, timeout=30):
            pass
        save_json(state_file, {"last": time.time()})
        print("Posted the best crafts to Discord.")
    except Exception as err:  # never fail the site update because of Discord
        print(f"WARNING: Discord post failed: {err}", file=sys.stderr)


# ----------------------------------------------------------------------------
# Main
# ----------------------------------------------------------------------------
def professions_from_config(config):
    """Accepts the new list format, or the old single-profession settings."""
    listed = config.get("professions")
    if listed:
        return [p if isinstance(p, dict) else {"name": p} for p in listed]
    return [{"name": config.get("profession", "Tailoring"), "fallback_id": config.get("profession_fallback_id", 197)}]


def main():
    run_started = int(time.time())
    config = load_json(ROOT / "config.json", {})
    overrides = (load_json(DATA_DIR / "overrides.json", {}) or {}).get("items", {})
    region = str(config.get("region", "us")).lower()
    ruleset = config.get("ruleset", 2)

    client_id = os.environ.get("BLIZZARD_CLIENT_ID", "").strip()
    client_secret = os.environ.get("BLIZZARD_CLIENT_SECRET", "").strip()
    if not client_id or not client_secret:
        raise UpdateError("BLIZZARD_CLIENT_ID and BLIZZARD_CLIENT_SECRET are not set. "
                          "Add them as repository secrets (see README).")
    token = get_token(client_id, client_secret)

    # Each profession is read separately. If one fails but another works, the page still
    # publishes and shows a warning for the one that failed.
    profession_data, errors = [], []
    for profession in professions_from_config(config):
        try:
            recipes = get_recipes(token, region, config, profession)
            profession_data.append({"name": profession["name"], "recipes": recipes})
        except UpdateError as err:
            print(f"WARNING: {err}", file=sys.stderr)
            errors.append(str(err))
    if not profession_data:
        raise UpdateError("No profession could be loaded. " + " | ".join(errors))
    try:
        fix_recipes(profession_data)
    except Exception as err:  # never let this stop the update
        print(f"WARNING: recipe fixes skipped: {err}", file=sys.stderr)

    all_recipes = [r for p in profession_data for r in p["recipes"]]
    reagent_ids = {r["id"] for recipe in all_recipes for r in recipe["reagents"]}
    output_ids = {recipe["item_id"] for recipe in all_recipes if recipe["item_id"]}
    try:
        gather, gather_ids, gather_vendor_ids = load_gatherables()
    except Exception as err:  # the Gatherer's Board is an extra, never worth stopping the update for
        print(f"WARNING: gatherables.json skipped: {err}", file=sys.stderr)
        gather, gather_ids, gather_vendor_ids = {"sections": [], "smelting": []}, set(), set()
    vendor = get_vendor_prices(token, region, config, sorted(reagent_ids | gather_vendor_ids))
    try:
        apply_skill_requirements(profession_data, config)
    except Exception as err:  # skill requirements are a bonus, never worth stopping the update for
        print(f"WARNING: skill requirements skipped: {err}", file=sys.stderr)
    try:
        scans = pull_uploads(config)
        if scans:
            own_items, _ = load_game_items()
            own_skills = load_game_skills()
            min_agree = int((config.get("uploads") or {}).get("min_agree", 2))
            items_ok, skills_ok, stats = crowd_data(scans, own_items, own_skills, min_agree)
            UPLOADED.update({"scans": scans, "items": items_ok, "skills": skills_ok, "stats": stats})
            print(f"Uploads: {stats['players']} players. Using {len(items_ok)} item details and {len(skills_ok)} recipe skills "
                  f"that {min_agree}+ players agree on and your own scan lacks."
                  + (f" {len(stats['disagree'])} items disagree with your scan (not used): {', '.join(stats['disagree'][:15])}"
                     if stats["disagree"] else ""))
    except Exception as err:  # players' uploads are an extra
        print(f"WARNING: uploaded scans skipped: {err}", file=sys.stderr)
    try:
        apply_game_skills(profession_data)
    except Exception as err:
        print(f"WARNING: in-game skill levels skipped: {err}", file=sys.stderr)
        for profession in profession_data:
            for recipe in profession["recipes"]:
                recipe.pop("_hand", None)
    try:
        fix_recipe_skills(profession_data)
    except Exception as err:
        print(f"WARNING: recipe skill fixes skipped: {err}", file=sys.stderr)
    try:
        pattern_ids = attach_patterns(profession_data)
    except Exception as err:  # Recipes to hunt is an extra
        print(f"WARNING: recipe patterns skipped: {err}", file=sys.stderr)
        pattern_ids = set()
    wanted = reagent_ids | output_ids | gather_ids | pattern_ids
    ruleset_list = config.get("rulesets") or [{"id": ruleset, "name": RULESET_NAMES.get(ruleset, f"Ruleset {ruleset}")}]
    results, ruleset_names, listings = {}, {}, {}
    for entry in ruleset_list:
        rid = int(entry["id"] if isinstance(entry, dict) else entry)
        rname = (entry.get("name") if isinstance(entry, dict) else None) or RULESET_NAMES.get(rid, f"Ruleset {rid}")
        try:
            results[rid] = get_auction_prices(token, region, rid, wanted, listings)
            ruleset_names[rid] = rname
        except UpdateError as err:  # a ruleset that has no data must not stop the others
            print(f"WARNING: {rname} (ruleset {rid}) skipped: {err}", file=sys.stderr)
    if not results:
        raise UpdateError("No auction house data could be loaded for any ruleset. Check 'region' and 'rulesets' in config.json.")
    try:
        drop_missing_recipes(profession_data, {int(i) for houses_, _ in results.values() for items in houses_.values() for i in items})
        all_recipes = [r for p in profession_data for r in p["recipes"]]
    except Exception as err:
        print(f"WARNING: leftover recipes kept: {err}", file=sys.stderr)
    try:   # inflated listings (gold sellers' laundering) out before prices, flips, sales or anything else use them
        cached = load_json(ITEM_CACHE, {}) or {}
        limits, n = clear_inflated(results, listings, cached.get("items") if isinstance(cached.get("items"), dict) else {})
        if n:
            print(f"Inflated listings: {n} taken out at {sum(len(v) for v in limits.values())} item/market pairs:")
            for line in INFLATED_LOG[:40]:
                print("  " + line)
            if len(INFLATED_LOG) > 40:
                print(f"  ...and {len(INFLATED_LOG) - 40} more")
    except Exception as err:   # never let this stop the update
        print(f"WARNING: inflated listing check skipped: {err}", file=sys.stderr)
    default_rs = int(ruleset) if int(ruleset) in results else next(iter(results))
    fell_back = default_rs != int(ruleset)
    ruleset = default_rs
    prices, houses = results[default_rs]

    names = {}
    for recipe in all_recipes:
        for r in recipe["reagents"]:
            if r["name"]:
                names[str(r["id"])] = r["name"]
        if recipe["item_id"] and recipe["item"]:
            names[str(recipe["item_id"])] = recipe["item"]

    # Gatherer's Board: Blizzard's names win. A different name usually means a wrong ID in gatherables.json.
    board_items = [item for section in gather["sections"] for item in section["items"]]
    mismatched = []
    for item in board_items:
        known = names.get(str(item["id"]))
        if known and item["name"] and normalize_name(known) != normalize_name(item["name"]):
            mismatched.append(f"{item['id']} is '{known}', not '{item['name']}'")
        elif not known and item["name"]:
            names[str(item["id"])] = item["name"]
    for smelt in gather["smelting"]:
        for r in smelt["reagents"]:
            if str(r["id"]) not in names and r.get("name"):
                names[str(r["id"])] = r["name"]
        for item_id in [smelt["out"]] + [r["id"] for r in smelt["reagents"]]:
            if str(item_id) not in names:
                print(f"WARNING: gatherables.json smelting uses item {item_id}, which has no name. Add it to a section.",
                      file=sys.stderr)
    if mismatched:
        print("WARNING: gatherables.json names differ from Blizzard's (check these IDs): " + "; ".join(mismatched),
              file=sys.stderr)

    labels = config.get("house_labels") or {}

    def apply_labels(rid, house_list):
        # "113" labels the default ruleset; "1:113" labels house 113 in ruleset 1.
        for h in house_list:
            label = labels.get(f"{rid}:{h['id']}") or (labels.get(str(h["id"])) if rid == default_rs else None)
            if label:
                h["label"] = str(label)

    apply_labels(default_rs, houses)
    default_house = config.get("default_house") or max(houses, key=lambda h: h["items"])["id"]
    if not any(h["id"] == default_house for h in houses):
        default_house = max(houses, key=lambda h: h["items"])["id"]
    if board_items:
        listed = sum(1 for item in board_items if str(item["id"]) in prices.get(str(default_house), {}))
        print(f"Gatherer's Board: {len(board_items)} items in {len(gather['sections'])} sections, "
              f"{listed} listed at the default house, {len(gather['smelting'])} smelting recipes.")
    data = {
        "updated": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "region": region,
        "ruleset": ruleset,
        "ah_cut": config.get("ah_cut", 0.05),
        "default_house": default_house,
        "default_fallback": fell_back,
        "rulesets": [{"id": rid, "name": ruleset_names[rid], "houses": len(results[rid][1])} for rid in results],
        "houses": houses,
        "professions": profession_data,
        "errors": errors,
        "repo": os.environ.get("GITHUB_REPOSITORY", ""),
        "names": names,
        "prices": prices,
        "vendor": {str(k): v for k, v in vendor.items() if v > 0},
        "overrides": {str(k): v for k, v in overrides.items() if isinstance(v, (int, float)) and v > 0},
        "gather": gather,
        "contributors": contributors(UPLOADED["scans"], (config.get("uploads") or {}).get("hide_names"),
                                     (config.get("uploads") or {}).get("allow_names"),
                                     (config.get("uploads") or {}).get("block_words")),
        "upload_url": str((config.get("uploads") or {}).get("url") or "").rstrip("/"),
    }
    SITE_DIR.mkdir(exist_ok=True)
    # The upload page only needs these two, not the whole (large) data.json. It has the names; data.json only
    # carries the count (all the main page shows).
    for rid, (rs_prices, rs_houses) in results.items():
        if rid != default_rs:
            apply_labels(rid, rs_houses)
    # house names for the upload page's "You're synced" line: "ruleset:house" -> "Horde · PvP"
    house_names = {}
    for rid, (_, rs_houses) in results.items():
        for h in (houses if rid == default_rs else rs_houses):
            faction = re.match(r"^(Alliance|Horde|Blackwater)\b", str(h.get("name") or ""), re.I)
            base = h.get("label") or f"House {h['id']}"
            house_names[f"{rid}:{h['id']}"] = (faction.group(1).capitalize() + " \u00b7 " + base) if faction \
                else f"{h.get('name') or 'House'} \u00b7 {base}"
    save_json(SITE_DIR / "contributors.json", {"updated": data["updated"], "contributors": data["contributors"],
                                               "upload_url": data["upload_url"], "houses": house_names})
    data["contributors"] = {"players": (data["contributors"] or {}).get("players", 0)}
    save_site_data(data)
    for rid, (rs_prices, rs_houses) in results.items():
        if rid == default_rs:
            continue
        save_json(SITE_DIR / f"prices-{rid}.json", {
            "ruleset": rid,
            "updated": data["updated"],
            "default_house": max(rs_houses, key=lambda h: h["items"])["id"],
            "houses": rs_houses,
            "prices": rs_prices,
        })
    shared = config.get("shared_files", True)   # (Europe's run, tools/europe.py: routes and reports are the US run's)
    try:
        realms = learn_realms(UPLOADED["scans"], listings, config) if shared else None
        if realms:
            data["realms"] = realms
            save_site_data(data)
    except Exception as err:  # matching servers to houses is an extra
        print(f"WARNING: server matching skipped: {err}", file=sys.stderr)
    try:
        if shared: build_mapping(UPLOADED["scans"], load_game_items()[0], data["updated"])
    except Exception as err:  # mapping help is an extra
        print(f"WARNING: zone mapping skipped: {err}", file=sys.stderr)
    try:
        if shared: build_route_legs(UPLOADED["scans"], data["updated"])
    except Exception as err:  # route reordering is an extra
        print(f"WARNING: route legs skipped: {err}", file=sys.stderr)
    global CHARACTER_LOOKUP, HIDDEN_CHARACTERS
    HIDDEN_CHARACTERS = {str(h).lower() for h in config.get("hide_characters") or []}
    CHARACTER_LOOKUP = None if not shared else lambda name, at=region: api_get("/profile/wow/character/" + urllib.parse.quote(name.lower().replace(" ", "-")),
                                            token, at, f"profile-forever-{at}")
    try:
        build_verified(UPLOADED["scans"], data["updated"],
                       {side + f"{data.get('ruleset')}:{h['id']}": mark + _house_label(h).split(" · ", 1)[-1]
                        for h in data.get("houses") or [] for side, mark in (("", ""), ("eu:", "EU "))})   # (Europe's have the same numbers)
    except Exception as err:  # "Verified on Forever" is an extra
        print(f"WARNING: verified data skipped: {err}", file=sys.stderr)
    try:
        if shared: build_error_report(UPLOADED["scans"], data["updated"])
    except Exception as err:  # error reports are an extra
        print(f"WARNING: addon error reports skipped: {err}", file=sys.stderr)
    try:
        if shared: build_usage_report(UPLOADED["scans"], data["updated"])
    except Exception as err:  # usage counts are an extra
        print(f"WARNING: addon usage skipped: {err}", file=sys.stderr)
    global ADDON_LISTINGS, ADDON_VENDOR
    ADDON_LISTINGS = listings
    ADDON_VENDOR = {int(k): max(1, round(v * COPPER_PER_GOLD)) for k, v in vendor.items() if v and v > 0}   # copper each
    try:
        track_turnover(listings, data, data["updated"])
    except Exception as err:  # sell speed is an extra
        print(f"WARNING: sell speed skipped: {err}", file=sys.stderr)
    try:
        track_sales(listings, wanted, config, data["updated"])
    except Exception as err:  # sales per day are an extra
        print(f"WARNING: sales per day skipped: {err}", file=sys.stderr)
    try:
        build_flips(token, region, config, listings, data["updated"])
    except Exception as err:  # Vendor Flips are an extra, never worth stopping the update for
        print(f"WARNING: Vendor Flips skipped: {err}", file=sys.stderr)
    try:
        build_price_history(listings, config, data["updated"], extra_names=data.get("names"))
    except Exception as err:  # price history is an extra
        print(f"WARNING: price history skipped: {err}", file=sys.stderr)
    try:
        house_lists = {rid: rs_houses for rid, (_p, rs_houses) in results.items()}
        build_item_pages(data, house_lists, all_recipes, profession_data, config)
    except Exception as err:  # item pages are an extra
        print(f"WARNING: item pages skipped: {err}", file=sys.stderr)
    try:
        build_crates(listings, all_recipes, gather, vendor, data["updated"])
    except Exception as err:  # the Crates page is an extra
        print(f"WARNING: crates skipped: {err}", file=sys.stderr)
    try:
        build_dungeons(listings, config, data["updated"])
    except Exception as err:  # the dungeon table is an extra
        print(f"WARNING: dungeons skipped: {err}", file=sys.stderr)
    try:
        build_raid(token, region, listings, data["updated"], data.get("names"), extra=approved_raid_adds(config))
    except Exception as err:  # raid consumables are an extra
        print(f"WARNING: raid consumables skipped: {err}", file=sys.stderr)
    try:
        build_disenchant(listings, config, data["updated"])
    except Exception as err:  # Disenchant or sell is an extra
        print(f"WARNING: disenchant skipped: {err}", file=sys.stderr)
    # Icons last: they cover items from the files written above (dungeon drops, crates), which a fresh checkout
    # doesn't have until those have run.
    try:
        build_icons(token, region, config, data)
    except Exception as err:  # icons are decoration, never worth stopping the update for
        print(f"WARNING: icons skipped: {err}", file=sys.stderr)
    try:   # "Today's best" for the addon's home screen (tools/best_of_day.js, with the site's own functions)
        import subprocess
        done = subprocess.run(["node", str(Path(__file__).resolve().parent / "tools" / "best_of_day.js"), str(SITE_DIR)],
                              capture_output=True, text=True, timeout=300)
        print((done.stdout or "").strip() or f"WARNING: today's best: {(done.stderr or '').strip()[:300]}")
    except Exception as err:
        print(f"WARNING: today's best skipped: {err}", file=sys.stderr)
    try:
        build_addon_prices(results, ruleset_names, gather, data["updated"], region, all_recipes)
    except Exception as err:  # the addon's price file is an extra
        print(f"WARNING: addon price file skipped: {err}", file=sys.stderr)
    try:
        log_snapshot_timing(run_started)
    except Exception as err:  # the timing log is only for planning the schedule
        print(f"WARNING: snapshot timing log skipped: {err}", file=sys.stderr)
    for step in (update_history, maybe_post_discord):
        try:
            step(config, data)
        except Exception as err:  # extras must never stop the site from updating
            print(f"WARNING: {step.__name__} failed: {err}", file=sys.stderr)
    try:
        check_site_errors(config)
    except Exception as err:  # error reports are an extra
        print(f"WARNING: site error check skipped: {err}", file=sys.stderr)
    try:
        check_raid_suggestions(config)
    except Exception as err:  # suggestions are an extra
        print(f"WARNING: consumable suggestions skipped: {err}", file=sys.stderr)
    summary = ", ".join(f"{p['name']} {len(p['recipes'])}" for p in profession_data)
    realm = ", ".join(f"{ruleset_names[rid]} {len(results[rid][1])}" for rid in results)
    print(f"Done: {summary} recipes. Auction houses with data: {realm}. Wrote site/data.json")


if __name__ == "__main__":
    try:
        main()
    except UpdateError as err:
        print(f"\nERROR: {err}", file=sys.stderr)
        sys.exit(1)
