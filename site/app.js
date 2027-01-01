// WoW: Forever profit calculator - page logic.
// The calculation functions are plain and testable; the page code at the bottom only runs in a browser.
(function () {
  "use strict";

  // Error reports: when this page hits a script error on someone's device, send a short note to Margin's upload
  // service (the message and where in the code, the page, the browser; nothing personal) so problems get fixed without
  // anyone having to report them. At most 5 a visit, each error once. Errors from browser add-ons are left out.
  var errorUrl = "https://margin-upload.margintoolsapp.workers.dev";   // data.json's upload_url replaces it
  var siteVersion = "";
  if (typeof window !== "undefined" && window.addEventListener) {
    try { siteVersion = ((document.currentScript && document.currentScript.src) || "").split("v=")[1] || ""; } catch (e) { /* ignore */ }
    var errSent = {}, errCount = 0;
    var sendError = function (msg, src, line, col, stack) {
      try {
        msg = String(msg || "").slice(0, 300);
        if (!msg || errCount >= 5 || errSent[msg]) return;
        src = String(src || "");
        if (src && src.indexOf(location.origin) !== 0) return;   // a browser add-on's script, not ours
        if (/^Script error\.?$/.test(msg)) return;               // no details to go on
        // the browser's own scripts injected into the page (Firefox and Chrome on iPhone: reader mode, translate)
        if (/__firefox__|__gCrWeb|webkit\.messageHandlers/.test(msg + " " + String(stack || ""))) return;
        errSent[msg] = 1; errCount++;
        var body = JSON.stringify({ msg: msg, src: src, line: line || 0, col: col || 0, stack: String(stack || "").slice(0, 800),
          page: location.pathname + (location.hash || "").split("&")[0], ua: navigator.userAgent.slice(0, 140), v: siteVersion });
        var url = errorUrl + "/error";
        if (navigator.sendBeacon) navigator.sendBeacon(url, new Blob([body], { type: "text/plain" }));
        else fetch(url, { method: "POST", body: body, headers: { "Content-Type": "text/plain" }, keepalive: true }).catch(function () {});
      } catch (e) { /* never let reporting cause trouble */ }
    };
    window.addEventListener("error", function (e) { sendError(e.message, e.filename, e.lineno, e.colno, e.error && e.error.stack); });
    window.addEventListener("unhandledrejection", function (e) {
      var r = e.reason || {}, stack = String(r.stack || "");
      if (stack.indexOf(location.origin) === -1) return;                            // not from our code
      if (/Failed to fetch|Load failed|NetworkError/i.test(r.message || "")) return;   // offline, not a bug
      sendError("Unhandled: " + (r.message || String(r)), location.origin + "/app.js", 0, 0, stack);
    });
  }

  var BASIS = { lowest: 0, p25: 1, median: 2 };
  var SCARCE = 3; // fewer listings than this = scarce reagent / thin market

  // Price of one item: hand-set override, then auction price, then vendor price.
  function priceFor(data, houseId, itemId, basis, allowVendor) {
    var id = String(itemId);
    var override = data.overrides[id];
    if (override > 0) return { price: override, source: "override" };
    var house = data.prices[String(houseId)];
    var row = house && house[id];
    if (row && row[BASIS[basis]] > 0) return { price: row[BASIS[basis]], source: "auction" };
    if (allowVendor) {
      var vendor = data.vendor[id];
      if (vendor > 0) return { price: vendor, source: "vendor" };
    }
    return null;
  }

  function recipesFor(data, professionName) {
    if (!data.professions) return data.recipes || [];
    var found = data.professions.filter(function (p) { return p.name === professionName; })[0] || data.professions[0];
    return found ? found.recipes : [];
  }

  function computeRows(data, s) {
    var rows = [];
    var allRecipes = recipesFor(data, s.profession);
    var tierSeen = {};
    allRecipes.forEach(function (recipe) { if (recipe.tier) tierSeen[recipe.tier] = 1; });
    var multiTier = Object.keys(tierSeen).length > 1;
    allRecipes.forEach(function (recipe) {
      var cost = 0;
      var missing = [];
      var scarce = [];
      var reagents = recipe.reagents.map(function (r) {
        var found = priceFor(data, s.house, r.id, s.buyBasis, true);
        var name = r.name || data.names[String(r.id)] || "Item " + r.id;
        if (!found) {
          missing.push(name);
          return { id: r.id, name: name, qty: r.qty, price: null, source: "missing" };
        }
        cost += found.price * r.qty;
        var hrow = data.prices[String(s.house)] && data.prices[String(s.house)][String(r.id)];
        var rl = hrow ? hrow[3] : 0;
        if (found.source === "auction" && rl < SCARCE) scarce.push(name);
        return { id: r.id, name: name, qty: r.qty, price: found.price, source: found.source, listings: rl };
      });

      var sellFound = recipe.item_id ? priceFor(data, s.house, recipe.item_id, s.sellBasis, false) : null;
      var listingsRow = recipe.item_id && data.prices[String(s.house)] ? data.prices[String(s.house)][String(recipe.item_id)] : null;
      var listings = listingsRow ? listingsRow[3] : 0;

      var status = "ok";
      if (!recipe.item_id) status = "no output item";
      else if (!sellFound) status = "no auction price for the item it makes";
      else if (missing.length) status = "missing reagent price: " + missing.join(", ");

      var row = {
        id: recipe.id,
        itemId: recipe.item_id || null,
        rawCost: missing.length ? null : cost,
        name: recipe.name,
        tier: recipe.tier || "",
        tierLabel: multiTier ? (recipe.tier || "") : "",
        skill: recipe.skill || 0,
        skillNote: recipe.skill_note || "",
        src: recipe.src || null,
        pattern: recipe.pattern || null,
        qty: recipe.qty || 1,
        made: recipe.made ? recipe.made[0] + " to " + recipe.made[1] : String(recipe.qty || 1),   // (a bomb comes out as 2 to 4: qty is the average)
        sell: sellFound ? sellFound.price : null,
        sellSource: sellFound ? sellFound.source : null,
        listings: listings,
        cost: status === "ok" ? cost : null,
        reagents: reagents,
        scarce: scarce,
        status: status,
        profit: null,
        roi: null,
      };
      if (status === "ok") {
        row.profit = row.qty * row.sell * (1 - s.cut) - cost;
        row.roi = cost > 0 ? row.profit / cost : null;
      }
      rows.push(row);
    });

    var q = (s.search || "").trim().toLowerCase();
    rows = rows.filter(function (r) {
      if (q && r.name.toLowerCase().indexOf(q) === -1) return false;
      if (s.tier && r.tier !== s.tier) return false;
      if (s.hideIncomplete && r.status !== "ok") return false;
      if (s.hideScarce && r.scarce.length) return false;
      if (s.maxSkill > 0 && r.skill > s.maxSkill) return false;
      if (s.minListings > 0 && (r.status !== "ok" || r.listings < s.minListings)) return false;
      return true;
    });

    var key = s.rankBy === "roi" ? "roi" : (s.rankBy === "depth" ? "listings" : "profit");
    rows.sort(function (a, b) {
      if (a[key] === null && b[key] === null) return a.name.localeCompare(b.name);
      if (a[key] === null) return 1;
      if (b[key] === null) return -1;
      return b[key] - a[key];
    });
    return rows;
  }

  function skillText(r) {
    // "Skill ?" when the level is not known yet (mostly recipes added in WoW Forever).
    return r.skill ? "Skill " + r.skill + (r.skillNote ? "?" : "") : "Skill ?";
  }

  // "Where to get it" for a recipe: src is the compact record from update_data.py
  // t trainers, v {n names, c count}, f Merchant's Favor price, g gold price (copper), q quests, c containers,
  // tl [name, zone, id] trainers, v.i vendor ids, d creature count, dl [name, zone, id] for up to 3 when the full list is known, a learned with the profession, o Forever's own vendor data, b borrowed (unconfirmed)
  // Builds the line as segments: plain strings, or {n: name, z: zone, i: NPC id} for a creature/NPC that can be linked.
  function sourceSegments(src, goldFormatter) {
    if (!src) return [];
    var fmt = goldFormatter || formatGold;
    var parts = [];
    function npcList(items) {   // items: [name, zone, id]
      var out = [];
      items.forEach(function (x, i) {
        if (i) out.push(", ");
        out.push({ n: x[0], z: x[1] || "", i: x[2] || 0 });
      });
      return out;
    }
    if (src.a) parts.push(["Learned with the profession"]);
    if (src.t) {
      if (src.tl && src.tl.length) {
        parts.push(["Trainer: "].concat(npcList(src.tl), src.t > src.tl.length ? [" +" + (src.t - src.tl.length) + " more"] : []));
      } else parts.push(["Trainer" + (src.tz && src.tz.length ? " (" + src.tz.join(", ") + ")" : "")]);
    }
    if (src.v) {
      var names = src.v.n || [];
      var zs = src.v.z || [];
      var ids = src.v.i || [];
      var seg = names.length ? ["Vendor: "].concat(npcList(names.map(function (n, i) { return [n, zs[i], ids[i]]; })),
        src.v.c > names.length ? [" +" + (src.v.c - names.length) + " more"] : [])
        : [src.f ? "Merchant's Favor vendor" : "Vendor"];
      var price = [];
      if (src.f) price.push(src.f + " Merchant's Favor");
      if (src.g) price.push(fmt(src.g / 10000));
      if (price.length) seg.push(" (" + price.join(" or ") + ")");
      parts.push(seg);
    }
    if (src.q) parts.push(["Quest reward"]);
    if (src.c) parts.push(["Found in containers"]);
    if (src.d) {
      var dl = src.dl || [];
      if (dl.length) {
        parts.push(["Drops from "].concat(npcList(dl), src.d > dl.length ? [" +" + (src.d - dl.length) + " more"] : []));
      } else if (src.d > 12) parts.push(["Random drop from many creatures (" + src.d + "+)"]);
      else parts.push(["Drops from " + src.d + (src.d === 1 ? " creature" : " creatures")]);
    }
    var joined = [];
    parts.forEach(function (p, k) {
      if (k) joined.push(" · ");
      joined = joined.concat(p);
    });
    if (parts.length && src.b) joined.push(" ?");
    return joined;
  }

  function sourceText(src, goldFormatter) {
    return sourceSegments(src, goldFormatter).map(function (x) {
      return typeof x === "string" ? x : (x.z ? x.n + " (" + x.z + ")" : x.n);
    }).join("");
  }

  // Wowhead's WoW Forever database page for an NPC
  function npcUrl(id) { return "https://www.wowhead.com/forever/npc=" + id; }

  // Money as WoW writes it: 1g 15s 85c. Copper is dropped from 10g up and silver from 1,000g up, to keep tables readable.
  function formatGold(g) {
    if (g === null || g === undefined) return "-";
    var negative = g < 0;
    var c = Math.round(Math.abs(g) * 10000);
    var gold = Math.floor(c / 10000), silver = Math.floor(c % 10000 / 100), copper = c % 100;
    var parts = [];
    if (gold) parts.push(gold.toLocaleString("en-US") + "g");
    if (silver && gold < 1000) parts.push(silver + "s");
    if (copper && gold < 10) parts.push(copper + "c");
    if (!parts.length) parts.push(gold ? gold.toLocaleString("en-US") + "g" : "0c");
    return (negative ? "-" : "") + parts.join(" ");
  }



  // ---- tools: pure functions so they can be tested without a browser
  function shoppingTotals(data, s, list) {
    var base = Object.assign({}, s, { hideIncomplete: false, hideScarce: false, search: "", tier: "", minListings: 0, maxSkill: 0 });
    var cache = {}, lines = [], need = {}, revenue = 0;
    Object.keys(list).forEach(function (key) {
      var qty = list[key];
      if (!(qty > 0)) return;
      var i = key.indexOf(":");
      var prof = key.slice(0, i), id = key.slice(i + 1);
      if (data.professions && !data.professions.some(function (p) { return p.name === prof; })) return;
      if (!cache[prof]) cache[prof] = computeRows(data, Object.assign({}, base, { profession: prof }));
      var row = cache[prof].filter(function (r) { return String(r.id) === id; })[0];
      if (!row) return;
      lines.push({ key: key, prof: prof, name: row.name, qty: qty, row: row });
      row.reagents.forEach(function (g) {
        var n = need[g.id] || (need[g.id] = { id: g.id, name: g.name, qty: 0 });
        n.qty += g.qty * qty;
      });
      if (row.status === "ok") revenue += qty * row.qty * row.sell * (1 - s.cut);
    });
    var cost = 0, unpriced = [];
    var reagents = Object.keys(need).map(function (id) {
      var n = need[id];
      var found = priceFor(data, s.house, id, s.buyBasis, true);
      var total = found ? found.price * n.qty : null;
      if (total === null) unpriced.push(n.name); else cost += total;
      return { id: id, name: n.name, qty: n.qty, unit: found ? found.price : null, source: found ? found.source : "missing", total: total };
    }).sort(function (a, b) { return a.name.localeCompare(b.name); });
    return { lines: lines, reagents: reagents, cost: cost, revenue: revenue, profit: revenue - cost, unpriced: unpriced };
  }

  // Which house is mine? entries: [{ itemId, price }] with the lowest price seen in game, in gold.
  function findHouses(data, entries) {
    var used = entries.filter(function (e) { return e.itemId && e.price > 0; });
    if (!used.length) return [];
    return data.houses.map(function (h) {
      var score = 0, matched = 0, exact = 0, details = [];
      used.forEach(function (e) {
        var row = data.prices[String(h.id)] && data.prices[String(h.id)][String(e.itemId)];
        var seen = row && row[0] > 0 ? row[0] : null;
        var kind = "missing";
        if (seen !== null) {
          score += Math.abs(Math.log(seen / e.price));
          matched++;
          var ratio = Math.abs(seen - e.price) / e.price;
          if (Math.round(seen * 10000) === Math.round(e.price * 10000)) { kind = "exact"; exact++; }
          else if (ratio <= 0.05) kind = "close";
          else kind = "far";
        } else { score += 3; }
        details.push({ itemId: e.itemId, entered: e.price, seen: seen, kind: kind });
      });
      return { house: h, score: score, matched: matched, exact: exact, entries: used.length, details: details };
    }).sort(function (a, b) { return a.score - b.score; });
  }

  function craftVsBuyRows(data, s) {
    var rows = computeRows(data, Object.assign({}, s, { hideIncomplete: true, hideScarce: false, minListings: 0 }));
    var out = [];
    rows.forEach(function (r) {
      var buy = r.itemId ? priceFor(data, s.house, r.itemId, s.buyBasis, false) : null;
      if (!buy || r.rawCost === null) return;
      var worth = buy.price * r.qty;
      out.push({ id: r.id, itemId: r.itemId, name: r.name, tier: r.tier, tierLabel: r.tierLabel, skill: r.skill, skillNote: r.skillNote, qty: r.qty, craft: r.rawCost, buy: worth, save: worth - r.rawCost,
                 pct: r.rawCost > 0 ? (worth - r.rawCost) / r.rawCost : null, listings: r.listings });
    });
    out.sort(function (a, b) { return b.save - a.save; });
    return out;
  }

  // A recipe that needs the top skill can't raise it. What it sells for only counts when you'd get that: a few listed
  // and at least one sold a day (sold(itemId): a day's sales, or null when there's no telling yet). Skill 300 epics with
  // four matching listings and two sales in 18 days used to lead the list as a "profit" of 250g (12/27/2026).
  var TOP_SKILL = 300;
  function levelingRows(data, s, sold) {
    var rows = computeRows(data, Object.assign({}, s, { hideIncomplete: false, hideScarce: false, minListings: 0 }));
    return rows.filter(function (r) { return r.rawCost !== null && !(r.skill >= TOP_SKILL); }).map(function (r) {
      var day = sold ? sold(r.itemId) : null;
      var why = r.sell === null ? "no auction price" : r.sellSource !== "auction" ? "" : r.listings < SCARCE ? "only " + r.listings + " listed" : day !== null && day < 1 ? "under 1 sold a day" : "";
      var resale = why ? 0 : r.qty * r.sell * (1 - s.cut);
      return { id: r.id, itemId: r.itemId, name: r.name, tier: r.tier, tierLabel: r.tierLabel, skill: r.skill, skillNote: r.skillNote, cost: r.rawCost, resale: resale, net: r.rawCost - resale, sellable: !why, why: why };
    }).sort(function (a, b) { return a.net - b.net; });
  }

  // History: hist = { house, times: [unix...], items: { itemId: [copper or null, ...] } }
  function trendFor(hist, itemId) {
    var series = hist && hist.items && hist.items[String(itemId)];
    if (!series) return null;
    var vals = series.filter(function (v) { return v !== null && v > 0; });
    if (vals.length < 4) return null;   // a chart from 4 snapshots (one day)
    var sorted = vals.slice().sort(function (a, b) { return a - b; });
    var median = sorted[Math.floor(sorted.length / 2)];
    var current = null;
    for (var i = series.length - 1; i >= 0; i--) { if (series[i] > 0) { current = series[i]; break; } }
    var ratio = current / median;
    // "Cheap / expensive right now" needs 8 snapshots (two days) to mean anything.
    var tag = vals.length < 8 ? null : (ratio <= 0.85 ? "cheap" : (ratio >= 1.15 ? "expensive" : null));
    return { series: series, current: current, median: median, tag: tag };
  }

  // ---- Gatherer's Board (data.gather comes from gatherables.json via update_data.py)
  // Recent trend: the latest price against the median of the last `days` days. null when there is too little history.
  function recentTrend(hist, itemId, days, nowMs) {
    var series = hist && hist.items && hist.items[String(itemId)];
    if (!series || !hist.times) return null;
    var since = nowMs / 1000 - days * 86400;
    var vals = [], current = null;
    for (var i = 0; i < series.length; i++) {
      if (hist.times[i] >= since && series[i] > 0) { vals.push(series[i]); current = series[i]; }
    }
    if (vals.length < 4 || !current) return null;
    var sorted = vals.slice().sort(function (a, b) { return a - b; });
    var median = sorted[Math.floor(sorted.length / 2)];
    var change = current / median - 1;
    return { change: change, dir: change >= 0.05 ? "up" : (change <= -0.05 ? "down" : "flat") };
  }

  // How many recipes (any tracked profession) use each item: { itemId: [{ prof, recipe }] }
  function usageIndex(data) {
    var out = {};
    (data.professions || []).forEach(function (p) {
      p.recipes.forEach(function (recipe) {
        recipe.reagents.forEach(function (r) {
          (out[r.id] || (out[r.id] = [])).push({ prof: p.name, recipe: recipe });
        });
      });
    });
    return out;
  }

  // Ways to turn one gathered item into something else, worth per gathered item after the cut.
  // Smelting (from gatherables.json) and any tracked recipe that needs this item plus vendor-bought extras only.
  function refineOptions(data, s, itemId, usage) {
    var id = Number(itemId), out = [];
    function sellValue(outId, qty) {
      var found = priceFor(data, s.house, outId, s.gBasis, false);
      return found ? qty * found.price * (1 - s.gCut) : null;
    }
    ((data.gather && data.gather.smelting) || []).forEach(function (sm) {
      var mine = sm.reagents.filter(function (r) { return Number(r.id) === id; })[0];
      if (!mine) return;
      var value = sellValue(sm.out, sm.qty);
      if (value === null) return;
      var extra = 0, ok = true;
      sm.reagents.forEach(function (r) {
        if (Number(r.id) === id) return;
        var found = priceFor(data, s.house, r.id, s.gBasis, true);
        if (!found) ok = false; else extra += found.price * r.qty;
      });
      if (!ok) return;
      out.push({ kind: "smelt", label: "Smelt into " + ((data.names || {})[String(sm.out)] || "item " + sm.out),
        note: "Mining" + (sm.skill ? " " + sm.skill + "?" : ""), perUnit: (value - extra) / mine.qty });
    });
    ((usage || {})[id] || []).forEach(function (u) {
      var recipe = u.recipe;
      if (!recipe.item_id || recipe.reagents.length > 3) return;
      var mine = recipe.reagents.filter(function (r) { return Number(r.id) === id; })[0];
      var extra = 0, ok = true;
      recipe.reagents.forEach(function (r) {
        if (Number(r.id) === id) return;
        var vendor = data.vendor[String(r.id)];
        if (!(vendor > 0)) ok = false; else extra += vendor * r.qty;
      });
      if (!ok || !mine) return;
      var value = sellValue(recipe.item_id, recipe.qty || 1);
      if (value === null) return;
      out.push({ kind: "craft", label: "Make " + (recipe.item || recipe.name), note: u.prof + (recipe.skill ? " " + recipe.skill + (recipe.skill_note ? "?" : "") : ""),
        perUnit: (value - extra) / mine.qty });
    });
    out.sort(function (a, b) { return b.perUnit - a.perUnit; });
    return out;
  }

  // Rows for the board, grouped by section. hist is only passed when it belongs to the chosen house.
  function gatherRows(data, s, hist, nowMs) {
    var usage = usageIndex(data);
    var q = (s.gSearch || "").trim().toLowerCase();
    var sections = ((data.gather && data.gather.sections) || []).filter(function (sec) {
      return !s.gSection || sec.name === s.gSection;
    }).map(function (sec) {
      var rows = sec.items.map(function (item) {
        var name = (data.names || {})[String(item.id)] || item.name || "Item " + item.id;
        var found = priceFor(data, s.house, item.id, s.gBasis, false);
        var row = data.prices[String(s.house)] && data.prices[String(s.house)][String(item.id)];
        var price = found ? found.price : null;
        var raw = price === null ? 0 : price * (1 - s.gCut);
        var options = refineOptions(data, s, item.id, usage);
        var best = options[0] && options[0].perUnit > raw ? options[0] : null;
        return {
          id: item.id, name: name, section: sec.name, price: price, listings: row ? row[3] : 0,
          used: (usage[item.id] || []).length, trend: hist ? recentTrend(hist, item.id, 7, nowMs) : null,
          options: options, best: best, gain: best ? best.perUnit - raw : 0
        };
      }).filter(function (r) { return !q || r.name.toLowerCase().indexOf(q) !== -1; });
      rows.sort(function (a, b) {
        if (a.price === null && b.price === null) return a.name.localeCompare(b.name);
        if (a.price === null) return 1;
        if (b.price === null) return -1;
        return b.price - a.price;
      });
      return { name: sec.name, rows: rows };
    });
    return { sections: sections };
  }

  // Farm routes (routes.json from routes/build_routes.py): value each route at the chosen house.
  // Returns [{ route, perNode (copper after the cut), perHour, unpriced: [names] }], best gold per hour first.
  function routeRows(routesData, data, s, prof, skill) {
    var out = [];
    ((routesData && routesData.routes) || []).forEach(function (r) {
      if (prof && r.profession !== prof) return;
      if (skill > 0 && r.skill > skill) return;
      var perNode = 0, unpriced = [];
      Object.keys(r.mix || {}).forEach(function (nodeName) {
        var info = routesData.nodes[nodeName];
        if (!info) return;
        var found = priceFor(data, s.house, info.item, s.gBasis, false);
        if (!found) { unpriced.push(nodeName); return; }
        perNode += r.mix[nodeName] * info.yield * found.price * (1 - s.gCut);
      });
      out.push({ route: r, perNode: perNode, perHour: perNode * r.nodes_per_hour, unpriced: unpriced });
    });
    out.sort(function (a, b) { return b.perHour - a.perHour; });
    return out;
  }

  // Where to skin (skins.json from routes/build_skins.py): what a beast's skin gives and what it drops itself, each at
  // the house's price after its cut, never under what a vendor pays; best gold per hour first. sold(item) says how many
  // sell there in a day (null: not known yet): what an hour gives beyond that counts at what a vendor pays, as in the
  // addon (addon_skin_sold), or one grey tooth listed at 1g makes a level 10 zone read 9g an hour. And a price at 8 times or
  // more the middle one at the other houses (3 or more have it) is somebody's hope: it counts as that middle price, or a level 5
  // zone reads 82g an hour (01/01/2027: every Scorpid Stinger on the house was put up for 2g, 40 copper the day before).
  function skinRows(sd, data, s, sold) {
    var cut = 1 - s.gCut, prices = {}, sells = {};
    function elsewhere(item) {
      var o = Object.keys(data.prices || {}).filter(function (h) { return h !== String(s.house); }).map(function (h) { return (data.prices[h][item] || [])[1]; })
        .filter(function (v) { return v > 0; }).sort(function (a, b) { return a - b; });
      return o.length >= 3 ? o[o.length >> 1] : 0;
    }
    function price(item) {
      if (prices[item] === undefined) {
        var found = priceFor(data, s.house, item, s.gBasis, false), p = found ? found.price : 0, mid = p ? elsewhere(item) : 0;
        prices[item] = (mid && p >= 8 * mid ? mid : p) * cut;
      }
      return prices[item];
    }
    function aDay(item) {
      if (sells[item] === undefined) sells[item] = sold ? sold(item) : null;
      return sells[item];
    }
    return sd.grounds.map(function (r) {
      var skin = {}, own = {}, vendor = {}, ownWorth = 0, per;
      r.beasts.forEach(function (k) {
        var b = sd.beasts[k[0]];
        if (!b) return;
        Object.keys(b.skin).forEach(function (i) { skin[i] = (skin[i] || 0) + b.skin[i] * k[1]; });
        b.own.forEach(function (o) { own[o[0]] = (own[o[0]] || 0) + o[1] * k[1]; vendor[o[0]] = o[2] / 1e4; });
      });
      function worth(i, q, least) {
        var more = price(i) - least, hour = ((skin[i] || 0) + (own[i] || 0)) * r.nodes_per_hour, day = more > 0 ? aDay(i) : null;
        return q * (least + (more > 0 ? more * (day === null || !(hour > 0) ? 1 : Math.min(1, day / hour)) : 0));
      }
      Object.keys(own).forEach(function (i) { ownWorth += worth(i, own[i], vendor[i] || 0); });
      var list = Object.keys(skin).map(function (i) { return { id: i, q: skin[i], v: worth(i, skin[i], 0) }; }).sort(function (a, b) { return b.v - a.v || b.q - a.q; });
      per = list.reduce(function (t, g) { return t + g.v; }, ownWorth);
      return { route: r, perNode: per, perHour: per * r.nodes_per_hour, gives: list, own: ownWorth };
    }).sort(function (a, b) { return b.perHour - a.perHour; });
  }
  var skinsPromise = null;
  function loadSkins() {
    return skinsPromise || (skinsPromise = freshJson("skins.json").then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; }).then(function (j) { if (!j) skinsPromise = null; return j; }));
  }

  // Dungeons (dungeons.json from update_data.py). Returns rows, best gold per hour per player first.
  // split: players sharing the loot (0 = the dungeon's usual group); level: hide dungeons above it (0 = all).
  // vd (verified.json "dungeons"): once a dungeon has 3+ recorded runs by 2+ players, its real median clear time
  // replaces the estimate from mob health, and dungeons.json has what those clears brought home as its gold (12/30/2026).
  // What counts as verified by players' own records (shared with the page below)
  var VERIFY = { players: 5, runs: 3, runPlayers: 2, disenchants: 50, dePlayers: 3 };
  function dungeonRows(dj, key, split, level, vd) {
    var per = dj && dj.houses && dj.houses[key];
    if (!per) return null;
    var rows = [];
    dj.dungeons.forEach(function (d, i) {
      var v = per[i];
      if (!v) return;
      var minLevel = parseInt(String(d.levels).split("-")[0], 10) || 0;
      if (level > 0 && minLevel > level) return;
      var players = split > 0 ? split : d.players;
      var vr = vd && vd[d.name];
      // a real time is the median of full clears (update_data.py says when there are enough). Partial runs don't count:
      // 32-minute visits to Blackrock Depths against a full clear's 334g made it 121g an hour everywhere (12/22/2026)
      var real = vr && vr.real && vr.mins > 0 ? vr : null;
      var minutes = real ? Math.round(real.mins) : d.minutes;
      var hours = Math.max(minutes, 5) / 60;
      rows.push({ d: d, total: v[0], ah: v[1], vendor: v[2], gold: v[3], top: v[4], players: players, minutes: minutes, real: real,
        each: v[0] / players, perHour: v[0] / players / hours });
    });
    rows.sort(function (a, b) { return b.perHour - a.perHour; });
    return rows;
  }

  // Solo farms from dungeons.json: value per run at the house, gold per hour when a run time is known (max 5 runs an hour).
  function soloFarmRows(dj, key) {
    var per = dj && dj.farm_houses && dj.farm_houses[key];
    if (!dj || !dj.farms) return null;
    var rows = dj.farms.map(function (f, i) {
      var v = per ? per[i] : null;
      var runs = f.minutes ? Math.min(60 / f.minutes, 5) : null;
      return { f: f, v: v, total: v ? v[0] : null, perHour: v && runs ? v[0] * runs : null };
    });
    rows.sort(function (a, b) {
      return (b.perHour || 0) - (a.perHour || 0) || (b.total || 0) - (a.total || 0);
    });
    return rows;
  }

  // TomTom commands for a route's waypoints.
  function tomtomLines(r) {
    return r.waypoints.map(function (w, i) {
      return "/way " + r.zone + " " + w[0].toFixed(1) + " " + w[1].toFixed(1) + " Margin " + (i + 1);
    }).join("\n");
  }

  // Session code from the Margin Tools addon: "MT1:<zone>:<minutes>:<id>*<qty>,<id>*<qty>,..."
  // Returns { zone, minutes, items: { id: qty } } or null when the text isn't a session code.
  function parseSessionCode(text) {
    var m = /MT1:([^:]*):(\d+):([\d*,\s]*)/.exec(String(text || ""));
    if (!m) return null;
    var items = {}, any = false;
    m[3].split(",").forEach(function (part) {
      var bits = part.trim().split("*");
      var id = parseInt(bits[0], 10), qty = parseInt(bits[1], 10);
      if (id > 0 && qty > 0 && qty < 1000000) { items[String(id)] = (items[String(id)] || 0) + qty; any = true; }
    });
    if (!any) return null;
    return { zone: m[1].trim().slice(0, 40), minutes: Math.min(parseInt(m[2], 10) || 0, 100000), items: items };
  }

  // Farming session: session = { items: { itemId: count }, minutes }
  function sessionTotals(data, s, session) {
    var lines = [], total = 0, unpriced = [];
    var items = (session && session.items) || {};
    Object.keys(items).forEach(function (id) {
      var count = items[id];
      if (!(count > 0)) return;
      var name = (data.names || {})[id] || "Item " + id;
      var found = priceFor(data, s.house, id, s.gBasis, false);
      var each = found ? found.price * (1 - s.gCut) : null;
      if (each === null) unpriced.push(name); else total += each * count;
      lines.push({ id: id, name: name, count: count, each: each, total: each === null ? null : each * count });
    });
    lines.sort(function (a, b) { return (b.total || 0) - (a.total || 0); });
    var minutes = session && session.minutes > 0 ? session.minutes : 0;
    return { lines: lines, total: total, perHour: minutes ? total / minutes * 60 : null, unpriced: unpriced };
  }

  // ---- Vendor Flips (flips.json from update_data.py)
  // flips.houses["ruleset:house"] = { now: [[itemId, qty, buyout copper, vendor pays each copper, first seen]], repeat: [[itemId, times, last seen, best profit copper]] }
  // flips.market = { houses: { "ruleset:house": [[itemId, qty, buyout copper, normal price each copper, usual listings]] }, status }
  // fallbackNames: item names from data.json for items Blizzard's item data has no name for.
  function flipRows(flips, key, minProfitCopper, search, cut, fallbackNames) {
    var house = (flips && flips.houses && flips.houses[key]) || {};
    var items = (flips && flips.items) || {};
    var vnames = (flips && flips.versions) || {};   // "b12740" -> "of the Eagle" (random suffixes, read from the game)
    var q = (search || "").trim().toLowerCase();
    function info(id) {
      var x = items[String(id)] || [];
      return { name: x[0] || (fallbackNames || {})[String(id)] || "Item " + id, quality: qualityOf(id, x[1] === undefined ? 1 : x[1]) };
    }
    function keep(row) { return !q || row.name.toLowerCase().indexOf(q) !== -1; }
    var now = (house.now || []).map(function (r) {
      var i = info(r[0]);
      var each = r[2] / Math.max(r[1], 1) / 10000;
      return { id: r[0], name: i.name, quality: i.quality, qty: r[1], buyout: r[2] / 10000, vendorEach: r[3] / 10000,
               vendor: r[3] * r[1] / 10000, profit: (r[3] * r[1] - r[2]) / 10000, firstSeen: r[4], confirmed: r[5] === 1,
               minEach: each, maxEach: each, versions: versionSet(r[6], vnames) };
    }).filter(function (r) { return r.profit * 10000 >= (minProfitCopper || 0) && keep(r); });
    now.sort(function (a, b) { return b.profit - a.profit; });
    var repeat = (house.repeat || []).map(function (r) {
      var i = info(r[0]);
      return { id: r[0], name: i.name, quality: i.quality, times: r[1], lastSeen: r[2], best: r[3] / 10000 };
    }).filter(function (r) { return r.best * 10000 >= (minProfitCopper || 0) && keep(r); });
    now = groupListings(now, function (g, r) { g.vendor += r.vendor; g.firstSeen = Math.min(g.firstSeen, r.firstSeen); g.confirmed = g.confirmed && r.confirmed; mergeEach(g, r); });
    var marketHouse = (flips && flips.market && flips.market.houses && flips.market.houses[key]) || [];
    var market = marketHouse.map(function (r) {
      var i = info(r[0]);
      var normal = r[3] / 10000, buyout = r[2] / 10000;
      var each = buyout / Math.max(r[1], 1);
      // Each version of an item has its own normal price, so versions are separate rows, named when known.
      var vname = r[5] ? (vnames[r[5]] || "") : "";
      return { id: r[0], name: i.name + (vname ? " " + vname : ""), quality: i.quality, qty: r[1], buyout: buyout, normal: normal, listings: r[4],
               below: 1 - buyout / r[1] / normal, profit: r[1] * normal * (1 - (cut || 0)) - buyout,
               minEach: each, maxEach: each, versions: versionSet(r[5], vnames), group: r[0] + "|" + (r[5] || ""),
               unnamedVersion: !!r[5] && !vname };
    }).filter(function (r) { return r.profit * 10000 >= (minProfitCopper || 0) && keep(r); });
    market = groupListings(market, function (g, r) { g.below = Math.max(g.below, r.below); mergeEach(g, r); });
    return { now: now, repeat: repeat, market: market };
  }

  // A listing's version (random bonus such as "of the Monkey"), as a set so grouped rows can count them.
  function versionSet(v, names) { var o = {}; if (v) o[v] = (names && names[v]) || 1; return o; }
  function mergeEach(g, r) {
    g.minEach = Math.min(g.minEach, r.minEach);
    g.maxEach = Math.max(g.maxEach, r.maxEach);
    g.versions = Object.assign({}, g.versions, r.versions);
  }
  // Exact coins: 1g 15s 85c (formatGold rounds to two decimals of gold, which hides silver and copper).
  function formatCoins(g) {
    if (g === null || g === undefined) return "-";
    var c = Math.round(Math.abs(g) * 10000), out = [];
    if (c >= 10000) out.push(Math.floor(c / 10000).toLocaleString() + "g");
    if (c % 10000 >= 100) out.push(Math.floor(c % 10000 / 100) + "s");
    if (c % 100 || !out.length) out.push(c % 100 + "c");
    return (g < 0 ? "-" : "") + out.join(" ");
  }
  // "at 1g 03s each" or "at 1g 03s to 1g 07s each", plus a note for random-bonus items.
  function listingDetail(r) {
    var each = r.minEach === r.maxEach || Math.round(r.minEach * 10000) === Math.round(r.maxEach * 10000)
      ? formatCoins(r.minEach) : formatCoins(r.minEach) + " to " + formatCoins(r.maxEach);
    var head = r.count > 1 ? r.count + " listings (" + r.qty + " items) at " + each + " each"
      : (r.qty > 1 ? r.qty + " for " + each + " each" : "listed for " + each);
    var keys = Object.keys(r.versions || {}), n = keys.length;
    var named = keys.map(function (k) { return r.versions[k]; }).filter(function (x) { return typeof x === "string"; });
    var versions = "";
    if (r.unnamedVersion) versions = " · one version of this item (a random \"of the …\" suffix); check which in game";
    else if (n > 1 && named.length === n) versions = " · " + n + " versions: " + named.join(", ");
    else if (n > 1) versions = " · " + n + " different versions listed (for example \"" + r.name + " of …\"); search the name in game";
    return { head: head, versions: versions };
  }

  // Several listings of the same item become one row: listings counted, quantities, costs and profits added up.
  function groupListings(rows, merge) {
    var byId = {}, out = [];
    rows.forEach(function (r) {
      var k = r.group || r.id;
      var g = byId[k];
      if (!g) {
        g = byId[k] = Object.assign({}, r, { count: 1 });
        out.push(g);
        return;
      }
      g.count += 1; g.qty += r.qty; g.buyout += r.buyout; g.profit += r.profit;
      merge(g, r);
    });
    out.sort(function (a, b) { return b.profit - a.profit; });
    return out;
  }

  // ---- Disenchant or sell (disenchant.json, built by disenchant.py) ----
  // Expected value of an item's disenchant at a house, after the auction cut: sum of chance x average count x price.
  function disenchantValue(dj, house, id, cut) {
    var it = dj.items[String(id)];
    if (!it) return null;
    var total = 0, known = true;
    (dj.bands[it[3]] || []).forEach(function (o) {
      var price = house.mats[String(o[0])];
      if (price === undefined) { known = false; return; }
      total += o[1] * (o[2] + o[3]) / 2 * price;
    });
    return { value: total * (1 - cut), known: known };
  }
  function disenchantOdds(dj, id) {
    var it = dj.items[String(id)];
    return (dj.bands[it[3]] || []).map(function (o) {
      var m = dj.mats[String(o[0])] || ["Item " + o[0]];
      var count = o[2] === o[3] ? (o[2] > 1 ? " \u00d7" + o[2] : "") : " \u00d7" + o[2] + "\u2013" + o[3];
      var pct = o[1] >= 0.995 ? "" : " (" + (o[1] < 0.01 ? (o[1] * 100).toFixed(1) : Math.round(o[1] * 100)) + "%)";
      return m[0] + count + pct;
    }).join(", ");
  }
  // Rows for the Disenchant section: material prices, gear listed below its disenchant value, and disenchant-or-sell.
  function disenchantRows(dj, key, cut, search, mySkill) {
    var house = dj && dj.houses && dj.houses[key];
    if (!house) return null;
    var q = (search || "").trim().toLowerCase();
    var skill = mySkill === undefined ? 999 : mySkill;
    function info(id) {
      var it = dj.items[String(id)];
      return { id: id, name: it[0], quality: qualityOf(id, it[1]), level: it[2], vendor: it[4], skill: it[5], kind: it[6] === "w" ? "weapon" : "armor" };
    }
    var mats = Object.keys(dj.mats).filter(function (m) { return house.mats[m] !== undefined; })
      .map(function (m) { return { id: +m, name: dj.mats[m][0], quality: qualityOf(m, dj.mats[m][1]), price: house.mats[m] }; })
      .sort(function (a, b) { return a.quality - b.quality || a.id - b.id; });   // dusts, essences, shards
    var cheap = (house.cheap || []).map(function (r) {
      var it = info(r[0]), ev = disenchantValue(dj, house, r[0], cut);
      return Object.assign(it, { each: r[1], listings: r[2], value: ev.value, profit: ev.value - r[1], odds: disenchantOdds(dj, r[0]) });
    }).filter(function (r) { return r.skill <= skill && (!q || r.name.toLowerCase().indexOf(q) !== -1) && r.profit > 0; });
    cheap.sort(function (a, b) { return b.profit - a.profit; });
    // Disenchant or sell: with a search, every matching item (listed or not); without, the listed items where
    // disenchanting beats selling by the most.
    var ids = q ? Object.keys(dj.items).filter(function (id) { return dj.items[id][0].toLowerCase().indexOf(q) !== -1; })
      : Object.keys(house.ah);
    var lookup = ids.map(function (id) {
      var it = info(+id), ev = disenchantValue(dj, house, id, cut);
      var ah = house.ah[id];
      var opts = [{ k: "Sell to a vendor", v: it.vendor }];
      if (ah !== undefined) opts.push({ k: "Sell at auction", v: ah * (1 - cut) });
      if (ev && ev.known) opts.push({ k: "Disenchant", v: ev.value });
      opts.sort(function (a, b) { return b.v - a.v; });
      return Object.assign(it, { auction: ah, value: ev && ev.known ? ev.value : null, best: opts[0].k,
        margin: opts.length > 1 ? opts[0].v - opts[1].v : 0, runnerUp: opts.length > 1 ? opts[1].k : null });
    });
    if (!q) lookup = lookup.filter(function (r) { return r.best === "Disenchant" && r.skill <= skill; });
    lookup.sort(function (a, b) { return q ? a.name.localeCompare(b.name) : b.margin - a.margin; });
    return { mats: mats, cheap: cheap.slice(0, 25), lookup: lookup.slice(0, q ? 60 : 25), searched: !!q };
  }

  // Crafts on a cooldown (Mooncloth, transmutes, salt): one at a time, so never "×60".
  function craftCooldown(r) { var n = (r && r.name) || ""; return n === "Mooncloth" || /^Transmute\b/.test(n) || n === "Refined Deeprock Salt"; }
  // A craft worth headlining: listed at least 3 times (one odd listing isn't a price) and a believable return
  // (over 10x its materials is almost always a bad listing, unless a cooldown keeps it scarce).
  function craftBelievable(r) {
    if (!r || !(r.profit > 0)) return false;
    if ((r.listings || 0) < 3) return false;
    return craftCooldown(r) || r.roi === null || r.roi === undefined || r.roi <= 10;
  }
  // How many to make for a plan or headline: a cooldown craft once, otherwise what sells in a few hours (max 60).
  function craftCount(r, soldPerDay, cap) {
    if (craftCooldown(r)) return 1;
    return Math.min(cap || 60, Math.floor(soldPerDay / 4 / (r.qty || 1)));
  }

  if (typeof module !== "undefined" && module.exports) {
    module.exports = { craftCooldown: craftCooldown, craftBelievable: craftBelievable, craftCount: craftCount, computeRows: computeRows, priceFor: priceFor, formatGold: formatGold, recipesFor: recipesFor,
      findHouses: findHouses, shoppingTotals: shoppingTotals, craftVsBuyRows: craftVsBuyRows,
      sourceText: sourceText, sourceSegments: sourceSegments, npcUrl: npcUrl, raidLines: raidLines, raidLasts: raidLasts, levelingRows: levelingRows, trendFor: trendFor,
      recentTrend: recentTrend, usageIndex: usageIndex, refineOptions: refineOptions, gatherRows: gatherRows, sessionTotals: sessionTotals, parseSessionCode: parseSessionCode, routeRows: routeRows, skinRows: skinRows, tomtomLines: tomtomLines, dungeonRows: dungeonRows, soloFarmRows: soloFarmRows,
      flipRows: flipRows, disenchantRows: disenchantRows };
  }
  if (typeof document === "undefined") return;

  // ------------------------------------------------------------------ page
  var $ = function (id) { return document.getElementById(id); };
  var data = null;
  var historyPromise = null;
  var activeTab = "rank";
  var houseConfirmed = false;
  var rulesetData = {}, activeRuleset = null, baseRuleset = null, confirmedMap = {}, houseMap = {}, finderNames = {};
  var rsMulti = false;      // more than one realm type to choose from
  var TABS = ["rank", "cvb", "hunt", "lvl"];   // the shopping list moved to the corner drawer (shopPill)
  // Top-level switch. "crafting" is the original Margin page.
  var SECTIONS = ["plan", "crafting", "gathering", "routes", "flips", "dungeons", "raid", "disenchant", "crates", "prices", "call", "ledger", "addon"];   // every section (each has its own address)
  // The second tab row scrolls sideways when it's wider than the screen: fade its right edge with an arrow until
  // it's scrolled to the end, so the tabs past the edge aren't a secret. Read after the frame is drawn (the row's
  // tabs were just shown or hidden), and only touch the classes when the answer changes.
  var subNavMore = null;
  function subNavHint() {
    (window.requestAnimationFrame || setTimeout)(function () {
      var nav = document.querySelector(".sections"), wrap = nav && nav.parentNode;
      if (!nav || !wrap || !wrap.classList) return;
      var more = !nav.hidden && nav.scrollWidth - nav.clientWidth - nav.scrollLeft > 4;
      if (more === subNavMore) return;
      subNavMore = more;
      nav.classList.toggle("more", more);
      wrap.classList.toggle("more", more);
    });
  }
  (function () {   // (the script loads at the end of the page, so the row is already there)
    var nav = document.querySelector(".sections");
    if (nav && nav.addEventListener) nav.addEventListener("scroll", subNavHint, { passive: true });
    if (window.addEventListener) window.addEventListener("resize", subNavHint);
  })();

  // The five tabs at the top, and the sections inside each (shown as a second row when there's more than one).
  var GROUPS = { plan: ["plan"], crafting: ["crafting", "crates"], gathering: ["routes", "gathering"], prices: ["prices", "flips", "disenchant", "call", "ledger"], dungeons: ["dungeons"], raid: ["raid"], addon: ["addon"] };
  // Your ledger is there only for someone whose Windows app sends it (12/29/2026): no tab and no search result otherwise
  function ledgerHere() { var a = window.MarginSync && MarginSync.app && MarginSync.app(); return !!(a && a.gold) || activeSection === "ledger"; }
  function groupOf(sec) { for (var g in GROUPS) if (GROUPS[g].indexOf(sec) !== -1) return g; return "plan"; }
  var lastInGroup = {}, lastGroupShown = null;
  var activeSection = "crafting";
  var heroCraftHtml = "";
  // The header on each tab: a short name, and one line about it (the longer intro sits behind its "?").
  var SHORT_TITLE = { gathering: "Materials", routes: "Farm routes", disenchant: "Disenchant or sell", dungeons: "Dungeons",
    plan: "Your next hour", prices: "Market", crates: "Waylaid crates", flips: "Flips", raid: "Raid consumables", call: "Up or down tomorrow?", ledger: "Your ledger", addon: "Margin Tools" };
  var CRAFT_TAB = {
    rank: [null, "Every recipe ranked by profit at your auction house, updated hourly."],
    cvb: ["Craft vs buy", "What a recipe costs to make, against buying the finished item."],
    hunt: ["Recipes to hunt", "Patterns worth buying, and how many crafts pay them back."],
    lvl: [null, "The cheapest recipes to level with, after what they sell back for."] };
  var DUNGEON_TAB = { clears: ["Full clears", "What a full clear of each dungeon is worth at your auction house, per hour."],
    solo: ["Solo farms", "Farms one player can run, by gold per hour (5 runs an hour at most)."],
    boards: ["Dungeon leaderboards", "Full clears recorded with Margin Tools. Each player's best run counts once."] };
  var activeDtab = "clears";
  var SECTION_INFO = {
    gathering: { title: "Gathering prices in WoW: Forever",
      text: "What herbs, ore, leather and cloth are worth right now, and whether to refine them first." },
    routes: { title: "Farm routes in WoW: Forever",
      text: "Herb, ore and skinning loops for each zone, ranked by gold per hour at your auction house." },
    disenchant: { title: "Disenchant or sell in WoW: Forever",
      text: "Gear worth more disenchanted, and gear listed for less than it disenchants into." },
    dungeons: { title: "Most profitable dungeons in WoW: Forever",
      text: "What a full clear of each dungeon is worth at your auction house, per hour." },
    plan: { title: "What should I do with my next hour?",
      text: "Crafting, routes, flips and dungeons, ranked for you at this hour's prices." },
    prices: { title: "Price history in WoW: Forever",
      text: "Any item: 30 days of prices at your auction house, and the other houses today." },
    crates: { title: "Cheapest Waylaid crates in WoW: Forever",
      text: "The cheapest way to fill each Waylaid crate, by gold per Merchant's Favor." },
    flips: { title: "Vendor flips in WoW: Forever",
      text: "Listings under what a vendor pays, or far under their normal price." },
    call: { title: "Call tomorrow's prices in WoW: Forever",
      text: "Five items a day: up or down tomorrow? Come back and see if you were right." },
    ledger: { title: "Your auction house ledger",
      text: "What the auction house earned and cost you, day by day." },
    addon: { title: "Margin Tools, the WoW: Forever addon",
      text: "Everything on Margin, inside the game." },
    raid: { title: "Raid consumables in WoW: Forever",
      text: "What a raid night takes for your class and spec, and an estimate of the cost at your auction house." }
  };

  var ICONS = {
    Tailoring: '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 26 24 6"/><ellipse cx="25" cy="5" rx="1.6" ry="2.6" transform="rotate(40 25 5)"/><path d="M9 10c6-4 9 4 14 0M7 16c6-4 9 4 14 0M11 22c4-2 7 2 11 0" opacity=".8"/></svg>',
    Blacksmithing: '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 9h17c0 4-3 6-7 6v3h5v4H9v-4h5v-3C9 15 6 13 4 9z"/><path d="M21 9h6c-1 3-3 4-6 4"/><path d="M8 27h16"/></svg>',
    Alchemy: '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3h8M13 3v8L5 25a2 2 0 0 0 2 3h18a2 2 0 0 0 2-3l-8-14V3"/><path d="M9 20h14"/></svg>',
    Enchanting: '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 27 19 13"/><path d="M22 3l1.6 4.4L28 9l-4.4 1.6L22 15l-1.6-4.4L16 9l4.4-1.6z"/><path d="M8 7v4M6 9h4M26 21v4M24 23h4"/></svg>',
    Engineering: '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="16" cy="16" r="5"/><path d="M16 3v4M16 25v4M3 16h4M25 16h4M7 7l3 3M22 22l3 3M25 7l-3 3M10 22l-3 3"/></svg>',
    Leatherworking: '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 4l-5 6 4 4 3-2v16h10V12l3 2 4-4-5-6-4 3h-6z"/></svg>',
    Cooking: '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 14h22l-2 11a3 3 0 0 1-3 3H10a3 3 0 0 1-3-3z"/><path d="M3 14h26M12 5c-2 2 2 3 0 5M18 5c-2 2 2 3 0 5"/></svg>',
    _: '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M16 3l3 8 8 1-6 6 2 9-7-4-7 4 2-9-6-6 8-1z"/></svg>'
  };
  function iconFor(name) { return ICONS[name] || ICONS._; }

  // Stand-in icons for items whose real icon has not been looked up yet: by Gathering section, and a coin for the rest.
  var SVG_OPEN = '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">';
  var KIND_ICONS = {
    herb: SVG_OPEN + '<path d="M6 27c0-11 7-19 21-21-1 13-9 20-19 20"/><path d="M6 27 18 15"/></svg>',
    ore: SVG_OPEN + '<path d="M5 23l5-10 8-4 8 6 1 9-8 4H10z"/><path d="M10 13l6 5 10-3M16 18l2 10"/></svg>',
    bar: SVG_OPEN + '<path d="M3 23l5-8h16l5 8z"/><path d="M8 15l3-5h10l3 5"/></svg>',
    skin: SVG_OPEN + '<path d="M11 4c1 3 9 3 10 0l3 1c0 3 1 5 5 6l-1 4c-4 0-5 2-4 6 1 3 2 5 1 7-3 0-4-3-6-3l-3 3-3-3c-2 0-3 3-6 3-1-2 0-4 1-7 1-4 0-6-4-6l-1-4c4-1 5-3 5-6z"/></svg>',
    gem: SVG_OPEN + '<path d="M5 12l5-6h12l5 6-11 15z"/><path d="M5 12h22M10 6l6 21 6-21"/></svg>',
    leather: ICONS.Leatherworking,
    cloth: SVG_OPEN + '<path d="M4 12l12-6 12 6-12 6z"/><path d="M4 18l12 6 12-6M4 24l12 6 12-6" opacity=".85"/></svg>',
    elemental: SVG_OPEN + '<path d="M16 4c4 6 9 9 9 15a9 9 0 0 1-18 0c0-4 2-7 4-10 1 3 3 4 5 4-2-4-2-6 0-9z"/></svg>',
    coin: SVG_OPEN + '<circle cx="16" cy="16" r="11"/><circle cx="16" cy="16" r="6.5" opacity=".7"/></svg>'
  };
  function kindIcon(sectionName) {
    var n = String(sectionName || "").toLowerCase();
    if (/herb/.test(n)) return KIND_ICONS.herb;
    if (/ore|stone/.test(n)) return KIND_ICONS.ore;
    if (/bar/.test(n)) return KIND_ICONS.bar;
    if (/gem/.test(n)) return KIND_ICONS.gem;
    if (/leather|hide/.test(n)) return KIND_ICONS.leather;
    if (/cloth/.test(n)) return KIND_ICONS.cloth;
    if (/element|essence/.test(n)) return KIND_ICONS.elemental;
    return KIND_ICONS.coin;
  }

  function loadObj(key) {
    try { var o = JSON.parse(localStorage.getItem(key) || "{}"); return o && typeof o === "object" ? o : {}; } catch (e) { return {}; }
  }
  function saveObj(key, obj) {
    try { localStorage.setItem(key, JSON.stringify(obj)); } catch (e) { /* private mode: ignore */ }
  }
  var favs = loadObj("forever-favs");
  var list = loadObj("forever-list");
  var session = loadObj("margin-gather-session");
  var savedSessions = loadObj("margin-gather-saved");
  if (!Array.isArray(savedSessions.list)) savedSessions = { list: [] };
  // The US or Europe (theme.js decides). Both have rulesets and houses under the same numbers, so everything that's
  // remembered per ruleset is kept apart by sideKey, and links to a European house carry &g=eu.
  var region = window.marginRegion === "eu" ? "eu" : "us", leaving = false;
  function sideKey(ruleset, side) { return ((side || region) === "eu" ? "eu:" : "") + ruleset; }
  function sidePart() { return region === "eu" ? "&g=eu" : ""; }
  function keepSide(side) { try { localStorage.setItem("margin-region", side || region); } catch (e) { /* private mode: the link says it */ } }
  function loadSettings() { return loadObj("forever-settings"); }
  function saveSettings(s) { saveObj("forever-settings", s); }

  function currentSettings() {
    return {
      profession: $("profession").value,
      house: $("house").value,
      buyBasis: $("buyBasis").value,
      sellBasis: $("sellBasis").value,
      cut: Math.max(0, Math.min(0.5, parseFloat($("cut").value) / 100 || 0)),
      rankBy: $("rankBy").value,
      minListings: parseInt($("minListings").value, 10) || 0,
      maxSkill: Math.max(0, parseInt($("maxSkill").value, 10) || 0),
      search: $("search").value,
      tier: $("tier").value,
      hideIncomplete: $("hideIncomplete").checked,
      hideScarce: $("hideScarce").checked,
      favOnly: $("favOnly").checked,
      tab: activeTab,
      section: activeSection,
      gSearch: $("gSearch").value,
      gSection: $("gSection").value,
      gBasis: $("gBasis").value,
      gCut: (parseFloat($("gAh").value) || 5) / 100,
      fMin: parseInt($("fMin").value, 10) || 0,
      fSearch: $("fSearch").value,
      dSearch: $("dSearch") ? $("dSearch").value : "",
      dSkill: $("dSkill") ? parseInt($("dSkill").value, 10) : 999,
      houseConfirmed: houseConfirmed,
      dunSplit: $("dSplit").value, dunLevel: $("dLevel").value, myLevel: syncMeta.myLevel,   // Dungeons: your picks, and the level last synced
      mySkills: mySkills,   // from an upload code: { Tailoring: 175, ... } (kept as it is)
      myClass: syncMeta.myClass, syncedAt: syncMeta.syncedAt,   // from the code too, for the header
      ruleset: activeRuleset,
      houses: (houseMap[sideKey(activeRuleset)] = $("house").value, houseMap),
      confirmed: (confirmedMap[sideKey(activeRuleset)] = houseConfirmed, confirmedMap),
    };
  }

  function el(tag, text, className) {
    var node = document.createElement(tag);
    if (text !== undefined && text !== null) node.textContent = text;
    if (className) node.className = className;
    return node;
  }
  function button(text, className, onClick, label) {
    var b = el("button", text, className);
    b.type = "button";
    if (label) b.setAttribute("aria-label", label);
    b.addEventListener("click", function (e) { e.stopPropagation(); onClick(e); });
    return b;
  }
  // Blizzard names every house "Alliance/Horde/Blackwater Auction House", so the ID is what tells them apart.
  function houseFaction(h) {
    var m = String(h.name || "").match(/^(Alliance|Horde|Blackwater)\b/i);
    return m ? m[1].charAt(0).toUpperCase() + m[1].slice(1).toLowerCase() : "";
  }
  // Houses are named by market (config.json house_labels: PvP, Normal, RP and RP PvP), with the faction:
  // "Horde · PvP". The house ID only shows for a house without a name.
  function houseLabel(h) {
    var f = houseFaction(h);
    var base = String(h.label || "House " + h.id).replace(/ Market$/, "");   // (data from before 12/23/2026)
    return f ? f + " \u00b7 " + base : (h.name || "House") + " \u00b7 " + base;
  }
  function houseName(id) {
    var h = data.houses.filter(function (x) { return String(x.id) === String(id); })[0];
    return h ? houseLabel(h) : "house " + id;
  }
  var RULESETS = { 1: "PvP", 2: "Normal", 3: "Roleplay", 15: "Roleplay PvP" };
  function rulesetName(id) {
    var r = (data.rulesets || []).filter(function (x) { return String(x.id) === String(id); })[0];
    return r ? r.name : (RULESETS[id] || "ruleset " + id);
  }
  function applyRuleset(rd) {
    data.ruleset = rd.ruleset;
    data.houses = rd.houses;
    data.prices = rd.prices;
    data.default_house = rd.default_house;
    activeRuleset = rd.ruleset;
  }
  function loadRuleset(id) {
    if (rulesetData[id]) return Promise.resolve(rulesetData[id]);
    return freshJson("prices-" + id + ".json")
      .then(function (r) { if (!r.ok) throw new Error("HTTP " + r.status); return r.json(); })
      .then(function (rd) { rd.ruleset = id; rulesetData[id] = rd; return rd; });
  }
  // Servers Margin has matched to their houses (data.realms, learned from players' uploads): house id -> names.
  // Forever players pick a ruleset, not a server, so houses go by its name (PvP, Normal, RP, RP PvP). The
  // "pick your server" list was removed on 5 Dec 2026; the addon still learns servers from uploads.
  function fillHouses(preferred) {
    var sel = $("house");
    sel.textContent = "";
    // Grouped by faction (most players know theirs). Nobody sees this list: the panel under the market box sets it.
    var groups = [["Alliance", "Alliance"], ["Horde", "Horde"], ["Blackwater", "Blackwater (neutral, 15% cut)"], ["", "Other"]];
    // The other region's houses are in the list too (the US ones first, always): picking one opens the page there.
    var sides = houseSides();
    groups.forEach(function (g) {
      var box = document.createElement("optgroup");
      box.label = g[1];
      ["us", "eu"].forEach(function (r) { if (sides[r]) fillSide(box, g[0], r, sides[r]); });
      if (box.children.length) sel.appendChild(box);
    });
    sel.value = preferred && data.prices[String(preferred)] ? String(preferred) : String(data.default_house);
    markChosenHouse();
  }
  function houseSides() {   // { us: [houses], eu: [houses] }: this page's own region, and the other one when the data has it
    var sides = {};
    sides[region] = data.houses;
    ["us", "eu"].forEach(function (r) { if (r !== region && (data.other_houses || {})[r]) sides[r] = data.other_houses[r]; });
    return sides;
  }
  function houseRule(h) { return String(h.label || "House " + h.id).replace(/ Market$|^EU /g, ""); }   // PvP, Normal, RP, RP PvP
  // One faction's houses, in their fixed order, so every faction's row reads the same.
  function factionHouses(faction, houses) {
    var order = ["PvP", "Normal", "RP", "RP PvP"];
    var rank = function (h) { var i = order.indexOf(houseRule(h)); return i === -1 ? 9 : i; };
    return houses.filter(function (h) { return houseFaction(h) === faction; })
      .sort(function (a, b) { return rank(a) - rank(b) || (b.listings || 0) - (a.listings || 0) || a.id - b.id; });
  }
  function fillSide(box, faction, side, houses) {
    var list = factionHouses(faction, houses);
    list.forEach(function (h) {
      var short = faction ? String(h.label || "House " + h.id).replace(/ Market$/, "") : houseLabel(h);
      var option = el("option", short);
      option.value = (side === region ? "" : side + ":") + h.id;
      option.setAttribute("data-short", short);
      option.setAttribute("data-full", (faction ? faction + " \u00b7 " : "") + short);
      box.appendChild(option);
    });
  }
  // A house in the other region ("eu:113"): every price on the page is another one, so the page opens again there, on
  // the same tab, with that house set as yours.
  function crossOver(value) {
    var to = value.split(":"), key = sideKey(activeRuleset, to[0]);
    $("house").value = houseMap[sideKey(activeRuleset)];
    var s = currentSettings();
    houseMap[key] = to[1]; confirmedMap[key] = true;
    saveSettings(s);
    keepSide(to[0]);
    try { sessionStorage.removeItem("margin-eu-missing"); } catch (e) { /* fine */ }   // (asked for by hand: look again)
    leaving = true;
    var rest = String(location.hash || "").replace(/^#/, "").split("&").filter(function (p) { return p && !/^[rhg]=/.test(p); });
    rest.push("r=" + encodeURIComponent(activeRuleset), "h=" + encodeURIComponent(to[1]));
    if (to[0] === "eu") rest.push("g=eu");
    try { history.replaceState(null, "", location.pathname + location.search + "#" + rest.join("&")); } catch (e) { /* what's saved says it */ }
    location.reload();
  }
  // The picker (12/23/2026, Zach: "easier to have a 2-option region selection, and then AH selection"): a panel under the
  // market box with US or Europe on top, then every house of that region in view, a faction a row. One click picks.
  var hpSide = "us";   // the region whose houses it shows
  function pick(text, on, fn) {
    var b = button(text, "seg-b hp-b" + (on ? " on" : ""), fn);
    b.setAttribute("aria-pressed", String(!!on));
    return b;
  }
  function drawHousePop() {
    var sides = houseSides(), set = $("hpSides"), box = $("hpHouses"), now = String($("house").value);
    if (!sides[hpSide]) hpSide = region;
    $("hpRegion").hidden = !(sides.us && sides.eu);
    set.textContent = ""; box.textContent = "";
    [["us", "US"], ["eu", "Europe"]].forEach(function (r) {
      if (sides[r[0]]) set.appendChild(pick(r[1], hpSide === r[0], function () {
        hpSide = r[0];
        drawHousePop();
        $("hpSides").querySelector(".on").focus();
      }));
    });
    [["Alliance", "Alliance"], ["Horde", "Horde"], ["Blackwater", "Blackwater"], ["", "Other"]].forEach(function (f) {
      var list = factionHouses(f[0], sides[hpSide]);
      if (!list.length) return;
      var row = el("div", null, "hp-row hp-side"), name = el("span", null, "hp-l"), houses = el("span", null, "hp-set");
      if (f[0]) {
        var img = document.createElement("img");
        img.src = "/art/" + { Alliance: "side-alliance.webp", Horde: "side-horde.webp", Blackwater: "side-blackwater.webp" }[f[0]]; img.alt = ""; img.width = img.height = 24;
        name.appendChild(img);
      }
      name.appendChild(document.createTextNode(f[1]));
      if (f[0] === "Blackwater") name.appendChild(el("small", "15% cut"));
      list.forEach(function (h) {
        var b = pick(f[0] ? houseRule(h) : houseLabel(h), hpSide === region && String(h.id) === now, function () { chooseHouse((hpSide === region ? "" : hpSide + ":") + h.id); });
        b.setAttribute("aria-label", f[1] + ", " + (hpSide === "eu" ? "Europe, " : "") + b.textContent);
        houses.appendChild(b);
      });
      row.appendChild(name); row.appendChild(houses);
      box.appendChild(row);
    });
    // By price: it compares with the prices this page has.
    var byPrice = hpSide === region;
    $("hpFind").hidden = !byPrice;
    $("hpDot").hidden = byPrice;
  }
  function chooseHouse(value) {
    housePop(false, true);
    $("house").value = value;
    $("house").dispatchEvent(new Event("change", { bubbles: true }));
  }
  function placeHousePop() {
    var pop = $("housePop"), bar = document.querySelector(".topbar").getBoundingClientRect(), chip = $("houseChange").getBoundingClientRect();
    var z = document.documentElement.currentCSSZoom || 1;   // (a big monitor: c.css; positions are the window's pixels, sizes the page's)
    var top = (chip.bottom - bar.top) / z + 8;
    pop.style.top = top + "px";
    pop.style.left = Math.max(12, Math.min(chip.left / z, document.documentElement.clientWidth / z - pop.offsetWidth - 12)) + "px";
    pop.style.maxHeight = Math.max(200, (window.innerHeight - Math.max(0, bar.top)) / z - top - 12) + "px";
  }
  function housePop(open, back) {
    var pop = $("housePop");
    if (open === !pop.hidden) return;
    pop.hidden = !open;
    $("houseDim").hidden = !open;
    $("houseChange").setAttribute("aria-expanded", String(open));
    if (open) {
      hpSide = region;
      drawHousePop();
      placeHousePop();
      (pop.querySelector(".hp-side .on") || pop.querySelector(".hp-b")).focus({ preventScroll: true });
    } else if (back) $("houseChange").focus({ preventScroll: true });
  }
  function wireHousePop() {
    $("houseChange").addEventListener("click", function () { housePop($("housePop").hidden, true); });
    $("houseDim").addEventListener("click", function () { housePop(false, true); });
    window.addEventListener("resize", function () { if (!$("housePop").hidden) placeHousePop(); });
    document.addEventListener("keydown", function (e) {
      if (e.key === "Escape" && !$("housePop").hidden) { e.stopPropagation(); housePop(false, true); }
    });
    // a click or a tab to something else in the header closes it too
    ["pointerdown", "focusin"].forEach(function (ev) {
      document.addEventListener(ev, function (e) {
        if (!$("housePop").hidden && !$("housePop").contains(e.target) && !$("houseChange").contains(e.target)) housePop(false);
      });
    });
  }
  // The chosen option also names its faction ("Horde · PvP").
  // The auction cut in Crafting's and Gathering's settings follows the market (15% at Blackwater, 5% at a faction
  // house), unless you typed a cut of your own (anything but 5 or 15). They read 5% at Blackwater before (12/20/2026).
  function followCut() {
    var sel = $("house");
    if (!sel || !data || !data.houses) return;
    var c = Math.round(houseCut(sel.value) * 100);
    var cut = $("cut");
    if (cut && (cut.value === "" || [5, 15].indexOf(parseFloat(cut.value)) !== -1)) cut.value = String(c);
    var g = $("gAh");
    if (g && (g.value === "5" || g.value === "15")) g.value = String(c);
  }
  function markChosenHouse() {
    followCut();
    var sel = $("house");
    Array.prototype.forEach.call(sel.options, function (o) {
      var t = o.getAttribute(o.selected ? "data-full" : "data-short");
      if (t && o.textContent !== t) o.textContent = t;
    });
  }
  function buildFinder() {
    $("rulesetLine").textContent = (data.rulesets || []).length > 1
      ? "This page shows " + String(data.region || "us").toUpperCase() + " " + rulesetName(data.ruleset) + " auction houses (" + data.houses.length + " of them)."
      : "This page shows all " + data.houses.length + " " + String(data.region || "us").toUpperCase() + " auction houses. Every realm type (Normal, PvP, Roleplay) shares them." +
        (!data.other_houses ? "" : region === "eu" ? " Playing in the US? Pick US under your auction house at the top first." : " Playing in Europe? Pick Europe under your auction house at the top first.");
    finderNames = {};
    var datalist = $("findItems");
    datalist.textContent = "";
    Object.keys(data.names || {}).forEach(function (id) {
      var anyPrice = data.houses.some(function (h) { return data.prices[String(h.id)] && data.prices[String(h.id)][id]; });
      if (!anyPrice) return;
      finderNames[data.names[id].toLowerCase()] = id;
      var o = document.createElement("option");
      o.value = data.names[id];
      datalist.appendChild(o);
    });
    $("findResults").textContent = "";
  }
  function pct(v) { return v === null || v === undefined ? "-" : Math.round(v * 100) + "%"; }

  // Builds a table; returns { wrap, tbody }. cols: [{label, num, hideSm}]
  // ---- sortable tables: click a column heading to sort by it, click it again to flip the order.
  // The choice is remembered per table (by its headings) until the page is reloaded.
  var tableSorts = {};
  function parseSortText(text) {
    var t = String(text || "").trim();
    if (!t || t === "-") return null;
    var m;
    if ((m = t.match(/^\u25B2\s*(\d+)%/))) return +m[1];
    if ((m = t.match(/^\u25BC\s*(\d+)%/))) return -m[1];
    if (/^\u2192/.test(t)) return 0;
    if (/^(new this hour|just now)$/i.test(t)) return 0;
    if ((m = t.match(/^(\d+)\s*(min|minutes?)\b/i))) return +m[1];
    if ((m = t.match(/^(\d+)\s*hours?\b/i))) return m[1] * 60;
    if ((m = t.match(/^(\d+)\s*days?\b/i))) return m[1] * 1440;
    if ((m = t.match(/^(-?\d+(?:\.\d+)?)%$/))) return +m[1];
    if ((m = t.match(/^(-)?(?:([\d,]+(?:\.\d+)?)g)?\s*(?:(\d+)s)?\s*(?:(\d+)c)?(?=\s|$)/)) && (m[2] || m[3] || m[4])) {
      var copper = (m[2] ? parseFloat(m[2].replace(/,/g, "")) * 10000 : 0) + (m[3] ? m[3] * 100 : 0) + (m[4] ? +m[4] : 0);
      return m[1] ? -copper : copper;
    }
    if (/^-?[\d,]+(\.\d+)?$/.test(t)) return parseFloat(t.replace(/,/g, ""));
    if (/^\d{1,4}[\/.-]\d{1,2}[\/.-]\d{1,4}$/.test(t) && !isNaN(Date.parse(t))) return Date.parse(t);
    return t.toLowerCase();
  }
  function cellSortValue(td) {
    var input = td.querySelector("input");
    if (input) return parseFloat(input.value) || 0;
    var named = td.querySelector("[data-sort-text]");
    if (named) return parseSortText(named.getAttribute("data-sort-text"));
    var first = td.firstElementChild || td;
    if (first.firstElementChild && first.tagName === "DIV") first = first.firstElementChild;
    return parseSortText(first.textContent);
  }
  function compareSort(a, b, dir) {
    if (a === null && b === null) return 0;
    if (a === null) return 1;
    if (b === null) return -1;
    if (typeof a === "number" && typeof b === "number") return (a - b) * dir;
    if (typeof a === "number") return -1;
    if (typeof b === "number") return 1;
    return a.localeCompare(b) * dir;
  }
  function showSortArrows(ths, state) {
    ths.forEach(function (th, i) {
      var arrow = th.querySelector(".sort-arrow");
      if (!arrow) return;
      var on = state && state.col === i;
      arrow.textContent = on ? (state.dir > 0 ? "\u25B2" : "\u25BC") : "";
      th.setAttribute("aria-sort", on ? (state.dir > 0 ? "ascending" : "descending") : "none");
    });
  }
  // Makes an existing header row sortable. onSort(col, dir) is called on a click; returns nothing.
  function bindSortHeaders(ths, isNum, getState, onSort) {
    ths.forEach(function (th, i) {
      if (!th.textContent.trim() || th.dataset.nosort) return;
      th.classList.add("sortable");
      th.tabIndex = 0;
      th.title = "Sort by " + th.textContent.trim().toLowerCase();
      var arw = el("span", "", "sort-arrow");
      if (isNum(i)) th.insertBefore(arw, th.firstChild); else th.appendChild(arw); // number headings: arrow on the left, so the label ends where the numbers do
      function go() {
        var cur = getState();
        var dir = cur && cur.col === i ? -cur.dir : (isNum(i) ? -1 : 1);
        onSort(i, dir);
        showSortArrows(ths, getState());
      }
      th.addEventListener("click", go);
      th.addEventListener("keydown", function (e) { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); go(); } });
    });
    showSortArrows(ths, getState());
  }
  function sortTbody(tbody, state) {
    if (!state) return;
    var rows = Array.prototype.slice.call(tbody.rows).map(function (tr, i) { return { tr: tr, i: i, v: tr.cells[state.col] ? cellSortValue(tr.cells[state.col]) : null }; });
    rows.sort(function (a, b) { return compareSort(a.v, b.v, state.dir) || a.i - b.i; });
    rows.forEach(function (r) { tbody.appendChild(r.tr); });
  }

  // Builds a table; returns { wrap, tbody }. cols: [{label, num, hideSm}]. Every table can be sorted by its headings.
  function makeTable(cols) {
    var wrap = el("div", null, "tablewrap");
    var table = el("table");
    var head = el("tr");
    var ths = [];
    cols.forEach(function (c) {
      var th = el("th", c.label, (c.num ? "num " : "") + (c.hideSm ? "hide-sm" : ""));
      ths.push(th);
      head.appendChild(th);
    });
    var thead = el("thead");
    thead.appendChild(head);
    table.appendChild(thead);
    var tbody = el("tbody");
    table.appendChild(tbody);
    wrap.appendChild(table);
    var key = cols.map(function (c) { return c.label; }).join("|");
    var t = { wrap: wrap, tbody: tbody, cols: cols, key: key };
    bindSortHeaders(ths, function (i) { return !!cols[i].num; }, function () { return tableSorts[key]; }, function (col, dir) {
      tableSorts[key] = { col: col, dir: dir };
      sortTbody(tbody, tableSorts[key]);
    });
    return t;
  }
  function addRow(t, cells) {
    var tr = el("tr");
    cells.forEach(function (cell, i) {
      var spec = t.cols[i] || {};
      var td = el("td", null, (spec.num ? "num " : "") + (spec.hideSm ? "hide-sm" : ""));
      if (cell instanceof Node) td.appendChild(cell); else td.textContent = cell === null || cell === undefined ? "-" : String(cell);
      tr.appendChild(td);
    });
    // Keep a chosen sort when a table is rebuilt: slot each new row into place.
    var state = t.key && tableSorts[t.key];
    var before = null;
    if (state && tr.cells[state.col]) {
      var v = cellSortValue(tr.cells[state.col]);
      before = Array.prototype.slice.call(t.tbody.rows).filter(function (row) {
        return row.cells[state.col] && compareSort(v, cellSortValue(row.cells[state.col]), state.dir) < 0;
      })[0] || null;
    }
    t.tbody.insertBefore(tr, before);
    return tr;
  }
  function note(text, cls) { return el("p", text, cls || "hint"); }
  function stat(label, value, cls) {
    var box = el("div", null, "stat");
    box.appendChild(el("div", label, "stat-l"));
    box.appendChild(el("div", value, "stat-v " + (cls || "")));
    return box;
  }

  function fillTiers(professionName, keep) {
    var tierSelect = $("tier");
    tierSelect.textContent = "";
    var all = el("option", "All");
    all.value = "";
    tierSelect.appendChild(all);
    var tiers = [];
    recipesFor(data, professionName).forEach(function (r) { if (r.tier && tiers.indexOf(r.tier) === -1) tiers.push(r.tier); });
    tiers.forEach(function (t) { var o = el("option", t); o.value = t; tierSelect.appendChild(o); });
    tierSelect.value = keep && tiers.indexOf(keep) !== -1 ? keep : "";
    var multi = tiers.length > 1;
    $("tierField").hidden = !multi;
  }

  function professionNames() {
    return (data.professions || [{ name: data.profession || "Tailoring" }]).map(function (p) { return p.name; });
  }

  // Custom profession menu so every profession shows its icon.
  function buildProfMenu() {
    var menu = $("profMenu"), btn = $("profBtn");
    menu.textContent = "";
    professionNames().forEach(function (n) {
      var li = el("li");
      li.setAttribute("role", "option");
      li.tabIndex = -1;
      li.dataset.value = n;
      var icon = el("span");
      icon.innerHTML = iconFor(n);
      icon.style.display = "inline-flex";
      li.appendChild(icon);
      li.appendChild(el("span", n));
      li.addEventListener("click", function () { choose(n); });
      menu.appendChild(li);
    });
    function items() { return Array.prototype.slice.call(menu.children); }
    function open() {
      menu.hidden = false;
      btn.setAttribute("aria-expanded", "true");
      var cur = items().filter(function (li) { return li.dataset.value === $("profession").value; })[0] || menu.firstChild;
      cur.focus();
    }
    function close(refocus) {
      menu.hidden = true;
      btn.setAttribute("aria-expanded", "false");
      if (refocus) btn.focus();
    }
    function choose(n) {
      $("profession").value = n;
      close(true);
      onProfessionChange();
    }
    btn.addEventListener("click", function () { if (menu.hidden) open(); else close(false); });
    btn.addEventListener("keydown", function (e) {
      if (e.key === "ArrowDown" || e.key === "ArrowUp") { e.preventDefault(); open(); }
    });
    menu.addEventListener("keydown", function (e) {
      var list = items(), i = list.indexOf(document.activeElement);
      if (e.key === "ArrowDown") { e.preventDefault(); list[Math.min(list.length - 1, i + 1)].focus(); }
      else if (e.key === "ArrowUp") { e.preventDefault(); list[Math.max(0, i - 1)].focus(); }
      else if (e.key === "Home") { e.preventDefault(); list[0].focus(); }
      else if (e.key === "End") { e.preventDefault(); list[list.length - 1].focus(); }
      else if (e.key === "Enter" || e.key === " ") { e.preventDefault(); if (i >= 0) choose(list[i].dataset.value); }
      else if (e.key === "Escape") { e.preventDefault(); close(true); }
      else if (e.key === "Tab") { close(false); }
    });
    document.addEventListener("click", function (e) {
      if (!menu.hidden && !$("profWrap").contains(e.target)) close(false);
    });
  }

  // ---- history charts
  function loadHistory() {
    if (!historyPromise) {
      historyPromise = freshJson("history.json")
        .then(function (r) { if (!r.ok) throw new Error("none"); return r.json(); })
        .catch(function () { return null; });
    }
    return historyPromise;
  }
  function spark(series) {
    var NS = "http://www.w3.org/2000/svg";
    var svg = document.createElementNS(NS, "svg");
    svg.setAttribute("viewBox", "0 0 120 30");
    svg.setAttribute("class", "spark");
    svg.setAttribute("aria-hidden", "true");
    var vals = series.filter(function (v) { return v > 0; });
    var lo = Math.min.apply(null, vals), hi = Math.max.apply(null, vals);
    var span = hi - lo || 1;
    var d = "", pen = false;
    series.forEach(function (v, i) {
      if (!(v > 0)) { pen = false; return; }
      var x = series.length > 1 ? i / (series.length - 1) * 118 + 1 : 60;
      var y = 28 - (v - lo) / span * 26;
      d += (pen ? "L" : "M") + x.toFixed(1) + " " + y.toFixed(1);
      pen = true;
    });
    var path = document.createElementNS(NS, "path");
    path.setAttribute("d", d);
    path.setAttribute("fill", "none");
    path.setAttribute("stroke", "currentColor");
    path.setAttribute("stroke-width", "1.6");
    path.setAttribute("stroke-linejoin", "round");
    svg.appendChild(path);
    return svg;
  }
  function historyBlock(r, s) {
    var box = el("div", null, "hist");
    box.appendChild(el("div", "Price history (market price)", "hist-title"));
    var items = [];
    if (r.itemId) items.push({ id: r.itemId, name: r.name + " (what it makes)" });
    r.reagents.forEach(function (g) { if (g.source === "auction") items.push({ id: g.id, name: g.name }); });
    loadHistory().then(function (h) {
      if (!h || !h.times || h.times.length < 2) {
        box.appendChild(note("History is still building. Charts appear after a couple of days of hourly updates."));
        return;
      }
      var histRuleset = h.ruleset !== undefined ? Number(h.ruleset) : baseRuleset;
      if (histRuleset !== activeRuleset) {
        box.appendChild(note("History is only recorded for " + rulesetName(histRuleset) + " realms, so there are no charts for " + rulesetName(activeRuleset) + " yet."));
        return;
      }
      if (String(h.house) !== String(s.house)) {
        box.appendChild(note("Price history is only recorded for " + houseName(h.house) + ". Choose that house to see these charts."));
        return;
      }
      var shown = 0;
      items.forEach(function (it) {
        var t = trendFor(h, it.id);
        if (!t) return;
        shown++;
        var row = el("div", null, "hrow");
        row.appendChild(el("span", it.name, "hname"));
        row.appendChild(spark(t.series));
        row.appendChild(el("span", "now " + formatGold(t.current / 10000) + ", typical " + formatGold(t.median / 10000), "htext"));
        if (t.tag) row.appendChild(el("em", t.tag === "cheap" ? "Cheap right now" : "Expensive right now", "trend-" + t.tag));
        box.appendChild(row);
      });
      if (!shown) box.appendChild(note("Not enough history for these items yet."));
    });
    return box;
  }

  // ---- list helpers
  // Loose items added from the Prices tab: { item id: { q: how many, n: name, p: last price seen (gold) } }.
  var buyItems = {};
  try { buyItems = JSON.parse(localStorage.getItem("margin-buy-items") || "{}") || {}; } catch (e) { buyItems = {}; }
  function saveBuyItems() { try { localStorage.setItem("margin-buy-items", JSON.stringify(buyItems)); } catch (e) { /* ignore */ } }
  function listCount() {
    return Object.keys(list).filter(function (k) { return list[k] > 0; }).length +
      Object.keys(buyItems).filter(function (k) { return buyItems[k] && buyItems[k].q > 0; }).length;
  }
  var shopOpen = false;
  function updateListCount() {
    var n = listCount();
    $("listCount").textContent = String(n);
    var pill = $("shopPill");
    var was = pill.hidden;
    pill.hidden = n === 0 && !shopOpen;
    if (was && !pill.hidden) { pill.classList.remove("pop"); void pill.offsetWidth; pill.classList.add("pop"); }
  }
  function bumpPill() { var pill = $("shopPill"); pill.classList.remove("pop"); void pill.offsetWidth; pill.classList.add("pop"); }
  function addToList(key) { list[key] = (list[key] || 0) + 1; saveObj("forever-list", list); updateListCount(); bumpPill(); }
  function addItemToList(id, name, qty, price) {
    var it = buyItems[id] || (buyItems[id] = { q: 0 });
    it.q = (it.q || 0) + Math.max(1, qty || 1);
    it.n = name;
    if (price > 0) it.p = price;
    saveBuyItems(); updateListCount(); bumpPill();
    if (shopOpen) render();
  }
  function setShop(open) {
    shopOpen = open;
    $("shopDrawer").hidden = !open;
    $("shopPill").setAttribute("aria-expanded", String(open));
    updateListCount();
    if (open) { render(); $("shopClose").focus(); }
  }

  // ---- tab: rankings
  // "Sells every day": the three best profits among crafts that sell at least one a day. By profit alone the top of the
  // list is often something that sits (12/23/2026: Tailoring's first eight all sold under one a day). Nothing sells
  // daily, or it's the list's own first rows: no strip.
  function drawQuick(rows, s) {
    var box = $("quick"), byProfit = rows.filter(function (r) { return r.profit > 0; }).sort(function (a, b) { return b.profit - a.profit; });
    var picks = byProfit.filter(function (r) { return r.sold !== null && r.sold >= 1; }).slice(0, 3);
    box.textContent = "";
    box.hidden = !picks.length || !!(s.search || "").trim() || picks.every(function (r, i) { return r === byProfit[i]; });
    if (box.hidden) return;
    box.appendChild(el("span", "Sells every day", "cq-l"));
    picks.forEach(function (r) {
      var b = button("", "cq-b", function () { showRecipe(r.key); }, "Show " + r.name + " in the list: " + formatGold(r.profit) + " profit, " + formatCount(r.sold) + " sold a day");
      var text = el("span", null, "cq-t");
      text.appendChild(el("b", r.name, "q" + Math.max(0, Math.min(5, qualityOf(r.itemId)))));
      text.appendChild(el("small", formatCount(r.sold) + " sold a day"));
      var pic = el("span", null, "ii q" + Math.max(0, Math.min(5, qualityOf(r.itemId))) + "b");
      fillIcon(pic, r.itemId, iconFor(s.profession));
      b.appendChild(pic);
      b.appendChild(text);
      b.appendChild(el("span", formatGold(r.profit), "pos"));
      box.appendChild(b);
    });
  }

  // Row handles, rebuilt on every render, so "Sells every day" and Plan can open a recipe in the list.
  var rowHandles = {};
  function showRecipe(key) {
    if (!rowHandles[key]) { rankLimit = 1000000; render(); }
    var h = rowHandles[key];
    if (!h) return;
    h.open();
    var reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    h.tr.scrollIntoView({ behavior: reduce ? "auto" : "smooth", block: "start" });
    try { h.tr.focus({ preventScroll: true }); } catch (e) { h.tr.focus(); }
  }

  var RANK_PAGE = 50, rankLimit = RANK_PAGE, rankSig = "";
  var rankSort = null; // { col, dir } from clicking the rankings headings
  var RANK_KEYS = ["rank", "name", "profit", "roi", "sell", "listings", "sold", "cost"];

  // Filters is lit while something in it narrows the list, so a short list never looks like all there is.
  function markFilters(s) {
    $("toolbar").classList.toggle("has-q", !!(s.search || "").trim());
    $("advBtn").classList.toggle("on", !!(s.search || "").trim() || !!s.tier || s.minListings > 0 || !!s.hideScarce || !!s.favOnly || !s.hideIncomplete);
  }
  function renderRank(s) {
    var rows = computeRows(data, s);
    rows.forEach(function (r, i) { r.rank = i + 1; r.key = s.profession + ":" + r.id; var sd = soldFor(r.itemId, s.house); r.sold = sd ? sd.avg : null; });
    var body = $("rows");
    body.textContent = "";
    rowHandles = {};

    var incomplete = computeRows(data, Object.assign({}, s, { hideIncomplete: false, search: "", tier: "", minListings: 0, maxSkill: 0, hideScarce: false }))
      .filter(function (r) { return r.status !== "ok"; }).length;

    drawQuick(rows, s);

    if (rankSort && RANK_KEYS[rankSort.col]) {
      var rk = RANK_KEYS[rankSort.col];
      rows = rows.map(function (r, i) { return { r: r, i: i }; }).sort(function (a, b) {
        var av = a.r[rk], bv = b.r[rk];
        if (rk === "name") { av = String(av).toLowerCase(); bv = String(bv).toLowerCase(); }
        return compareSort(av === undefined ? null : av, bv === undefined ? null : bv, rankSort.dir) || a.i - b.i;
      }).map(function (x) { return x.r; });
    }
    if (s.favOnly) rows = rows.filter(function (r) { return favs[r.key]; });
    rows = rows.filter(function (r) { return favs[r.key]; }).concat(rows.filter(function (r) { return !favs[r.key]; }));
    var sig = JSON.stringify(s) + JSON.stringify(rankSort);
    if (sig !== rankSig) { rankSig = sig; rankLimit = RANK_PAGE; }
    var pinned = rows.filter(function (r) { return favs[r.key]; });
    var others = rows.filter(function (r) { return !favs[r.key]; });
    var showAll = !!(s.search || "").trim() || s.favOnly;
    var visible = showAll ? rows : pinned.concat(others.slice(0, rankLimit));
    var hiddenCount = rows.length - visible.length;
    var order = rankSort ? "" : { profit: "best profit first", roi: "best return first", depth: "most listed first" }[s.rankBy];
    $("heroText").textContent = rows.length + (rows.length === 1 ? " recipe" : " recipes");
    if (order) $("heroText").appendChild(el("span", ", " + order + (rows.some(function (r) { return favs[r.key]; }) ? ", favorites on top" : ""), "lg"));
    $("rankMissing").textContent = s.hideIncomplete && incomplete ? " " + incomplete + (incomplete === 1 ? " recipe has" : " recipes have") + " no price right now and " + (incomplete === 1 ? "isn't" : "aren't") + " shown." : "";

    if (!rows.length) {
      var emptyRow = el("tr");
      var emptyCell = el("td", "No recipes match. Try clearing the search, or untick \"Hide recipes missing a price\" in the filters.", "empty");
      emptyCell.colSpan = 9;
      emptyRow.appendChild(emptyCell);
      body.appendChild(emptyRow);
    }

    var more = $("rankMore");
    more.textContent = "";
    more.hidden = hiddenCount <= 0;
    if (hiddenCount > 0) {
      more.appendChild(el("p", "Showing " + visible.length + " of " + rows.length + " recipes. Not seeing the recipe you're looking for? Search for it in the bar above."));
      more.appendChild(button("Show " + Math.min(RANK_PAGE, hiddenCount) + " more", "more-btn", function () {
        rankLimit += RANK_PAGE;
        render();
      }));
    }

    visible.forEach(function (r) {
      var tr = el("tr", null, "main");
      tr.tabIndex = 0;
      tr.setAttribute("aria-expanded", "false");
      tr.appendChild(el("td", String(r.rank), "rk"));

      var nameCell = el("td");
      var nameInfo = nameBlock(r.name, r.itemId);
      nameCell.appendChild(withIcon(r.itemId, qualityOf(r.itemId), nameInfo, r.name, iconFor(s.profession)));
      // One line: the skill in grey behind the name. What used to be labels under it is a colour now, on the number it's
      // about (few listed, a scarce reagent), and in words when the recipe is opened.
      nameInfo.className = "rk-n";
      if (favs[r.key]) nameInfo.firstChild.appendChild(el("span", " ★", "rk-fav"));   // phones: the star is behind the name
      var skill = el("span", [r.tierLabel, skillText(r).replace("Skill ", "")].filter(Boolean).join(" · "), "rtier");
      skill.title = skillText(r);
      nameInfo.appendChild(skill);
      if (r.status !== "ok") nameInfo.appendChild(el("span", r.status, "warn"));
      var speed = r.sold === null || r.sold >= 1 ? speedText(r.itemId, s.house) : "", thin = r.status === "ok" && r.listings < SCARCE;
      var soldText = r.sold === null ? "" : r.sold > 0 && r.sold < 1 ? "under 1 sold a day" : formatCount(r.sold) + " sold a day";
      var small = el("small", null, "rk-sm");   // phones: what the hidden columns say
      small.appendChild(el("span", r.listings + " listed", thin ? "thin" : ""));
      if (soldText) small.appendChild(document.createTextNode(" · " + soldText));
      nameInfo.appendChild(small);
      tr.appendChild(nameCell);

      var profit = el("td", null, "num");
      profit.appendChild(el("span", formatGold(r.profit), r.profit !== null ? (r.profit >= 0 ? "pos" : "neg") : ""));
      if (r.roi !== null) profit.appendChild(el("small", Math.round(r.roi * 100) + "% return", "rk-sm"));
      tr.appendChild(profit);
      tr.appendChild(el("td", r.roi === null ? "-" : Math.round(r.roi * 100) + "%", "num"));
      tr.appendChild(el("td", formatGold(r.sell), "num hide-sm"));
      var listedCell = el("td", String(r.listings), "num hide-sm" + (thin ? " thin" : ""));
      if (thin) listedCell.title = "Fewer than " + SCARCE + " listed, so the price may not hold";
      tr.appendChild(listedCell);
      var soldCell = el("td", r.sold === null ? "-" : formatCount(r.sold), "num hide-sm" + (r.sold === null || r.sold < 1 ? " few" : ""));
      soldCell.title = (r.sold === null ? "Not enough sales data yet" : "Estimated sold per day at this auction house (average of the last 7 days)") + (speed ? ". " + speed : "");
      tr.appendChild(soldCell);
      var costCell = el("td", formatGold(r.cost), "num" + (r.scarce.length ? " thin" : ""));
      if (r.scarce.length) costCell.title = "Fewer than " + SCARCE + " listed: " + r.scarce.join(", ");
      tr.appendChild(costCell);

      var actions = el("td", null, "acts");
      var isFav = !!favs[r.key];
      function favButton(text, cls) {
        return button(text, cls, function () {
          if (favs[r.key]) delete favs[r.key]; else favs[r.key] = 1;
          saveObj("forever-favs", favs);
          render();
        }, isFav ? "Remove " + r.name + " from favorites" : "Add " + r.name + " to favorites");
      }
      function listButton(text, cls, done) {
        var plus = button(text, cls, function () {
          addToList(r.key);
          plus.textContent = done;
          setTimeout(function () { plus.textContent = text; }, 1200);
        }, "Add " + r.name + " to the shopping list");
        return plus;
      }
      actions.appendChild(favButton(isFav ? "★" : "☆", "icon-btn" + (isFav ? " on" : "")));
      actions.appendChild(listButton("+", "icon-btn", "✓"));
      tr.appendChild(actions);

      var detail = el("tr", null, "detail");
      detail.hidden = true;
      var dcell = el("td");
      dcell.colSpan = 9;
      detail.appendChild(dcell);
      // What's in it is built when it's first opened: fifty closed ones were half the wait when Crafting opened.
      function buildDetail() {
        var say = [];
        if (thin) say.push(r.listings ? "Only " + r.listings + " listed, so the price may not hold." : "None listed right now.");
        if (r.scarce.length) say.push("Hard to buy right now, fewer than " + SCARCE + " listed: " + r.scarce.join(", ") + ".");
        if (speed) say.push(speed + ".");
        if (say.length) dcell.appendChild(el("p", say.join(" "), "rk-say"));
        var both = el("div", null, "btnrow rk-acts");   // phones: the row's own two buttons
        both.appendChild(listButton("Add to shopping list", "navbtn", "Added"));
        both.appendChild(favButton(isFav ? "Remove favorite" : "Favorite", "navbtn"));
        dcell.appendChild(both);
        var wrap = el("div", null, "reag");
        r.reagents.forEach(function (g) {
          var chip = el("span", g.qty + " x ");
          chip.appendChild(tipName(g.name, g.id));
          if (g.price !== null) {   // each part stays whole when the box wraps (a price and its coin came apart on phones)
            [formatGold(g.price) + " each", "= " + formatGold(g.price * g.qty)].concat(g.source === "auction" ? "(" + g.listings + " listed)" : []).forEach(function (part) {
              chip.appendChild(document.createTextNode(" "));
              chip.appendChild(el("span", part, "nw"));
            });
          }
          chip.appendChild(el("em", g.source === "missing" ? "no price" : g.source, "src-" + g.source));
          wrap.appendChild(chip);
        });
        if (r.qty > 1) wrap.appendChild(el("span", "Makes " + (r.made || r.qty) + " per craft"));
        dcell.appendChild(wrap);
        var wsegs = sourceSegments(r.src);
        if (wsegs.length) {
          var wline = el("div", null, "where");
          wline.appendChild(el("b", "Where to get it: "));
          wsegs.forEach(function (x) {
            if (typeof x === "string") { wline.appendChild(document.createTextNode(x)); return; }
            if (x.i) {
              var a = document.createElement("a");
              a.href = npcUrl(x.i); a.target = "_blank"; a.rel = "noopener noreferrer";
              a.textContent = x.n; a.title = "Open on Wowhead";
              wline.appendChild(a);
            } else wline.appendChild(document.createTextNode(x.n));
            if (x.z) wline.appendChild(document.createTextNode(" (" + x.z + ")"));
          });
          if (r.src.b) wline.title = "Taken from Vanilla data, so it is unconfirmed for Forever.";
          dcell.appendChild(wline);
        }
        if (r.reagents.some(function (g) { return g.source !== "vendor"; })) {
          var srow = el("div", null, "sendrow");
          srow.appendChild(el("span", "Make", "muted"));
          var makeN = el("input", null, "qty");
          makeN.type = "number"; makeN.min = "1"; makeN.step = "1"; makeN.value = "1";
          makeN.setAttribute("aria-label", "How many " + r.name + " to make");
          srow.appendChild(makeN);
          srow.appendChild(sendButton(function () {
            var n = Math.max(1, Math.floor(parseFloat(makeN.value) || 1));
            return marginCode(s.house, [{ itemId: r.itemId, qty: n }],
              r.reagents.map(function (g) { return { id: g.id, qty: g.qty * n, source: g.source }; }));
          }));
          dcell.appendChild(srow);
        }
      }
      var historyBox = null;

      function toggle() {
        if (!dcell.firstChild) buildDetail();
        detail.hidden = !detail.hidden;
        tr.setAttribute("aria-expanded", String(!detail.hidden));
        if (!detail.hidden && !historyBox) { historyBox = historyBlock(r, s); dcell.appendChild(salesBlock(r, s)); dcell.appendChild(historyBox); }
      }
      rowHandles[r.key] = { tr: tr, open: function () { if (detail.hidden) toggle(); } };
      tr.addEventListener("click", toggle);
      tr.addEventListener("keydown", function (e) {
        if (e.target === tr && (e.key === "Enter" || e.key === " ")) { e.preventDefault(); toggle(); }
      });
      body.appendChild(tr);
      body.appendChild(detail);
    });
  }

  // ---- Send to Margin Tools: a short code the addon reads (in game: /margin list, then paste). Only materials
  // bought at the auction house go in; vendor ones are left out. Format:
  //   MARGIN1;house=113;make=<crafted item>x<crafts>,...;buy=<item>x<qty>,...   (house=eu:113 for a European house)
  // A row that opens on a click opens from the keyboard too (Tab to it, Enter or Space), like Crafting's rows.
  function keyRow(tr) {
    tr.tabIndex = 0;
    tr.addEventListener("keydown", function (e) {
      if (e.target === tr && (e.key === "Enter" || e.key === " ")) { e.preventDefault(); tr.click(); }
    });
  }
  function marginCode(house, makes, reagents) {
    // whole numbers only (rounded up): the addon reads digits, so "2.5" would have been read as 2
    var make = makes.filter(function (m) { return m.itemId && m.qty > 0; }).map(function (m) { return m.itemId + "x" + Math.ceil(m.qty); });
    var buy = reagents.filter(function (g) { return g.source !== "vendor" && g.qty > 0; }).map(function (g) { return g.id + "x" + Math.ceil(g.qty); });
    if (!buy.length) return null;
    // (a European house's number is a US one's too, so it says so; addons before 2.0.8 read no house from it)
    return "MARGIN1;house=" + (region === "eu" ? "eu:" : "") + house + ";" + (make.length ? "make=" + make.join(",") + ";" : "") + "buy=" + buy.join(",");
  }
  function sendButton(getCode) {
    var label = "Send to Margin Tools";
    var b = button(label, "navbtn primary", function () {
      var code = getCode();
      if (!code) { done("Nothing to buy at the auction house"); return; }
      function done(m) { b.textContent = m; setTimeout(function () { b.textContent = label; }, 4000); }
      function fallback() { window.prompt("Copy this, then in game type /margin list and paste it:", code); }
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(code).then(function () { done("Copied: /margin list in game, then paste"); }, fallback);
      } else fallback();
    });
    b.title = "Copies the materials for the Margin Tools addon. In game, type /margin list and paste (Ctrl+V).";
    return b;
  }

  // ---- tab: shopping list
  // The loose items with this house's price (or the last one seen on the Prices tab).
  function itemLines(s) {
    return Object.keys(buyItems).filter(function (id) { return buyItems[id] && buyItems[id].q > 0; }).map(function (id) {
      var it = buyItems[id];
      var found = priceFor(data, s.house, id, s.buyBasis, true);
      var unit = found ? found.price : (it.p > 0 ? it.p : null);
      return { id: id, name: data.names[id] || it.n || ("Item " + id), qty: it.q, unit: unit,
        source: found ? found.source : "ah", total: unit === null ? null : unit * it.q };
    }).sort(function (a, b) { return a.name.localeCompare(b.name); });
  }
  function listText(t, items) {
    var out = [];
    if (t.lines.length) {
      out.push("Crafts:");
      t.lines.forEach(function (l) { out.push(l.qty + " x " + l.name + " (" + l.prof + ")"); });
      out.push("", "Materials to buy:");
      t.reagents.forEach(function (g) { out.push(g.qty + " x " + g.name + (g.total !== null ? " (~" + formatGold(g.total) + ")" : "")); });
    }
    if (items.length) {
      if (out.length) out.push("");
      out.push("Items:");
      items.forEach(function (g) { out.push(g.qty + " x " + g.name + (g.total !== null ? " (~" + formatGold(g.total) + ")" : "")); });
    }
    return out.join("\n");
  }
  function renderList(s) {
    var box = $("listBody");
    box.textContent = "";
    var t = shoppingTotals(data, s, list);
    var items = itemLines(s);
    if (!t.lines.length && !items.length) {
      box.appendChild(note("Your list is empty. Press + on a recipe in Crafting rankings, or search an item on the Prices tab and add it.", "empty"));
      return;
    }
    var itemCost = items.reduce(function (a, g) { return a + (g.total || 0); }, 0);
    var stats = el("div", null, "stats");
    stats.appendChild(stat("To buy, about", formatGold(t.cost + itemCost)));
    if (t.lines.length) {
      stats.appendChild(stat("Crafts sell for (after cut)", formatGold(t.revenue)));
      stats.appendChild(stat("Crafting profit", formatGold(t.profit), t.profit >= 0 ? "pos" : "neg"));
    }
    box.appendChild(stats);
    var unpriced = t.unpriced.concat(items.filter(function (g) { return g.total === null; }).map(function (g) { return g.name; }));
    if (unpriced.length) box.appendChild(note("No price found for: " + unpriced.join(", ") + ". The cost is lower than it really is.", "warn"));

    if (t.lines.length) box.appendChild(el("h3", "Crafts", "sub-h"));
    var ct = makeTable([{ label: "Recipe" }, { label: "Profession", hideSm: true }, { label: "How many", num: true }, { label: "" }]);
    t.lines.forEach(function (l) {
      var qty = el("input", null, "qty");
      qty.type = "number"; qty.min = "1"; qty.step = "1"; qty.value = String(l.qty);
      qty.setAttribute("aria-label", "Number of " + l.name);
      qty.addEventListener("change", function () {
        var n = Math.max(0, Math.floor(parseFloat(qty.value) || 0));
        if (n > 0) list[l.key] = n; else delete list[l.key];
        saveObj("forever-list", list); updateListCount(); render();
      });
      var rm = button("Remove", "link-btn", function () { delete list[l.key]; saveObj("forever-list", list); updateListCount(); render(); });
      addRow(ct, [l.name, l.prof, qty, rm]);
    });
    if (t.lines.length) box.appendChild(ct.wrap);

    if (items.length) {
      box.appendChild(el("h3", "Items", "sub-h"));
      var it = makeTable([{ label: "Item" }, { label: "How many", num: true }, { label: "Each", num: true, hideSm: true }, { label: "Total", num: true }, { label: "" }]);
      items.forEach(function (g) {
        var q = el("input", null, "qty");
        q.type = "number"; q.min = "1"; q.step = "1"; q.value = String(g.qty);
        q.setAttribute("aria-label", "Number of " + g.name);
        q.addEventListener("change", function () {
          var n = Math.max(0, Math.floor(parseFloat(q.value) || 0));
          if (n > 0) buyItems[g.id].q = n; else delete buyItems[g.id];
          saveBuyItems(); updateListCount(); render();
        });
        var rm = button("Remove", "link-btn", function () { delete buyItems[g.id]; saveBuyItems(); updateListCount(); render(); });
        addRow(it, [tipName(g.name, g.id), q, formatGold(g.unit), formatGold(g.total), rm]);
      });
      box.appendChild(it.wrap);
    }

    if (t.reagents.length) {
      box.appendChild(el("h3", "Materials for the crafts", "sub-h"));
      var rt = makeTable([{ label: "Reagent" }, { label: "Needed", num: true }, { label: "Each", num: true, hideSm: true }, { label: "Total", num: true }]);
      t.reagents.forEach(function (g) {
        var gn = el("span");
        gn.appendChild(tipName(g.name, g.id));
        if (g.source === "vendor") gn.appendChild(document.createTextNode(" (vendor)"));
        addRow(rt, [gn, g.qty, formatGold(g.unit), formatGold(g.total)]);
      });
      box.appendChild(rt.wrap);
    }

    var bar = el("div", null, "btnrow wrap");
    bar.appendChild(sendButton(function () {
      // one code for the addon: the crafts, their materials and the loose items (same item twice: added up)
      var buy = {};
      t.reagents.concat(items).forEach(function (g) {
        if (g.source === "vendor") return;
        var b = buy[g.id] || (buy[g.id] = { id: g.id, qty: 0, source: "ah" });
        b.qty += g.qty;
      });
      return marginCode(s.house, t.lines.map(function (l) { return { itemId: l.row.itemId, qty: l.qty }; }),
        Object.keys(buy).map(function (k) { return buy[k]; }));
    }));
    var copy = button("Copy list", "navbtn", function () {
      var text = listText(t, items);
      var done = function (m) { copy.textContent = m; setTimeout(function () { copy.textContent = "Copy list"; }, 2000); };
      if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(text).then(function () { done("Copied!"); }, function () { done("Copy failed"); });
      else done("Copy not supported");
    });
    bar.appendChild(copy);
    bar.appendChild(button("Clear list", "navbtn", function () { list = {}; buyItems = {}; saveObj("forever-list", list); saveBuyItems(); updateListCount(); render(); }));
    box.appendChild(bar);
    var gc = el("div", null, "btnrow wrap");
    gc.appendChild(gameCmd("/margin list", "Then in game"));
    box.appendChild(gc);
    box.appendChild(note("Prices use " + houseName(s.house) + " and Crafting's \"Buy at\" filter. Send to Margin Tools copies everything to buy at the auction house for the addon: in game, type /margin list and paste."));
  }

  // ---- tab: craft vs buy
  function renderCvb(s) {
    var box = $("cvbBody");
    box.textContent = "";
    var rows = craftVsBuyRows(data, s);
    if ($("cvbOnly").checked) rows = rows.filter(function (r) { return r.save > 0; });
    if (!rows.length) { box.appendChild(note("Nothing to show for " + s.profession + " here. Crafting is not cheaper than buying for any priced recipe, or prices are missing.", "empty")); return; }
    var t = makeTable([{ label: "Recipe" }, { label: "Craft cost", num: true, hideSm: true }, { label: "Buy it for", num: true, hideSm: true }, { label: "You save", num: true }, { label: "Saving", num: true, hideSm: true }]);
    rows.slice(0, 200).forEach(function (r) {
      var name = nameBlock(r.name, r.itemId);
      var cvbSub = [r.tierLabel, skillText(r)].filter(Boolean).join(" · ");
      if (cvbSub) name.appendChild(el("div", cvbSub, "rtier"));
      name.appendChild(el("div", "Make " + formatGold(r.craft) + ", buy " + formatGold(r.buy), "rtier show-sm"));
      addRow(t, [withIcon(r.itemId, qualityOf(r.itemId), name, r.name, iconFor(s.profession)), formatGold(r.craft), formatGold(r.buy), el("span", formatGold(r.save), r.save >= 0 ? "pos" : "neg"), pct(r.pct)]);
    });
    box.appendChild(t.wrap);
  }


  // ---- tab: recipes to hunt (pattern items listed at this house, and how many crafts pay one back)
  var havePatterns = {};
  try { havePatterns = JSON.parse(localStorage.getItem("margin-have-patterns") || "{}") || {}; } catch (e) { havePatterns = {}; }
  function saveHave() { try { localStorage.setItem("margin-have-patterns", JSON.stringify(havePatterns)); } catch (e) { /* ignore */ } }
  function huntRows(data, s, showHave) {
    var house = data.prices[String(s.house)] || {};
    var rows = [];
    computeRows(data, s).forEach(function (r) {
      if (!r.pattern || !(r.profit > 0)) return;
      if (havePatterns[r.pattern] && !showHave) return;
      var listed = house[String(r.pattern)];
      var price = listed && listed[BASIS[s.buyBasis]];
      if (!(price > 0)) return;
      rows.push({ r: r, price: price, listings: listed[3] || 0, payback: Math.max(1, Math.ceil(price / r.profit)) });
    });
    rows.sort(function (a, b) { return (a.payback - b.payback) || (b.r.profit - a.r.profit); });
    return rows;
  }
  function renderHunt(s) {
    var box = $("huntBody");
    box.textContent = "";
    var showHave = $("huntHave").checked;
    var rows = huntRows(data, s, showHave);
    if (!rows.length) {
      box.appendChild(note("No profitable " + s.profession + " recipes have their pattern listed at this house right now" +
        (showHave ? "." : ", apart from ones you've marked as known."), "empty"));
      return;
    }
    var t = makeTable([{ label: "Recipe" }, { label: "Pattern", num: true, hideSm: true }, { label: "Profit per craft", num: true, hideSm: true },
      { label: "Pays back", num: true }]);
    rows.slice(0, 150).forEach(function (h) {
      var r = h.r;
      var name = nameBlock(r.name, r.itemId);
      name.appendChild(el("div", [skillText(r), h.listings + (h.listings === 1 ? " pattern listed" : " patterns listed")].join(" · "), "rtier"));
      var pay = el("div");
      pay.appendChild(el("b", h.payback + (h.payback === 1 ? " craft" : " crafts")));
      pay.appendChild(el("div", "+" + formatGold(r.profit) + " each", "rtier show-sm"));
      var haveLabel = el("label", null, "have");
      var have = document.createElement("input");
      have.type = "checkbox"; have.checked = !!havePatterns[r.pattern];
      have.setAttribute("aria-label", "I know " + r.name);
      have.addEventListener("change", function () {
        if (have.checked) havePatterns[r.pattern] = 1; else delete havePatterns[r.pattern];
        saveHave();
        if (!showHave) render();
      });
      haveLabel.appendChild(have);
      haveLabel.appendChild(document.createTextNode(" Have it"));
      pay.appendChild(haveLabel);
      var pat = document.createElement("a");
      pat.href = "https://www.wowhead.com/forever/item=" + r.pattern;
      pat.target = "_blank"; pat.rel = "noopener noreferrer";
      pat.textContent = formatGold(h.price);
      var pat2 = el("div", null, "rtier show-sm");
      pat2.appendChild(pat.cloneNode(true)); pat2.appendChild(document.createTextNode(" for the pattern"));
      name.appendChild(pat2);
      addRow(t, [withIcon(r.itemId, qualityOf(r.itemId), name, r.name, iconFor(s.profession)), pat,
        el("span", "+" + formatGold(r.profit), "pos"), pay]);
    });
    box.appendChild(t.wrap);
  }

  // ---- tab: raid consumables (12/11/2026)
  // Per class and spec, what a raid night takes and an estimate of what it costs at your house. raid.json (the hourly
  // update) has each item's effect and how long it lasts from the game's own data; the count is the raid length /
  // how long it lasts (x weapons for oils and stones), or for potions and runes a typical night's number scaled to
  // the length. Your changes (unticked, removed, added items, counts) are kept per spec in this browser.
  var raidPromise = null, raidJson = null, raidOpen = {}, raidMissOpen = false;   // raidOpen: which items' rank lists are open
  var raidPrefs = loadObj("forever-raid2");
  function raidCustom(specKey) {
    var c = raidPrefs.c || (raidPrefs.c = {});
    var x = c[specKey] || (c[specKey] = { off: {}, gone: {}, n: {}, add: [] });
    x.sw = x.sw || {};   // lower ranks used instead: { spec item: the one used }
    return x;
  }
  // Pure: the rows for one spec. rj: raid.json; key: "ruleset:house"; hours: raid length; cust: the spec's changes;
  // fallback(id): a price in gold from elsewhere (the site's prices) for an item raid.json has no price for.
  // An item no one lists: what one costs to make from its recipe's materials at your house ({each, name, prof}), or
  // null when there's no recipe or a material has no price either.
  function raidCraftCost(data, s, id) {
    var best = null;
    (data.professions || []).forEach(function (p) {
      (p.recipes || []).forEach(function (r) {
        if (String(r.item_id) !== String(id) || !r.reagents || !r.reagents.length) return;
        var cost = 0, ok = true;
        r.reagents.forEach(function (g) {
          var f = priceFor(data, s.house, g.id, s.buyBasis, true);
          if (!f) ok = false; else cost += f.price * g.qty;
        });
        if (!ok) return;
        var each = cost / Math.max(r.qty || 1, 1);
        if (!best || each < best.each) best = { each: each, name: r.item || r.name, prof: p.name };
      });
    });
    return best;
  }
  function raidLines(rj, spec, key, hours, cust, fallback) {
    var prices = (rj.houses && rj.houses[key]) || {};
    var rows = [], seen = {};
    function line(id, fixed, weapons, added) {
      id = String(id);
      if (cust.gone && cust.gone[id]) return;
      var orig = id;
      if (!added && cust.sw && cust.sw[id]) id = String(cust.sw[id]);   // a lower rank used instead
      if (seen[id]) return;
      seen[id] = true;
      var it = rj.items[id] || [null, 1, "", null, "other", 0];
      var bound = it[5] === 1;   // soulbound when picked up (Demonic Rune): farmed, never on the auction house
      var count;
      if (cust.n && cust.n[id] > 0) count = cust.n[id];
      else if (fixed > 0) count = Math.max(1, Math.ceil(fixed * hours / (rj.hours || 4) - 1e-9));
      else if (it[3] > 0) count = Math.ceil(hours * 60 / it[3] - 1e-9) * (weapons || 1);
      else count = 1;
      var p = prices[id];
      var unit = bound ? null : (p && p[0] > 0 ? p[0] / 10000 : (fallback ? fallback(id) : null));
      rows.push({ id: id, name: it[0], quality: qualityOf(id, it[1]), effect: it[2], mins: it[3], kind: it[4], count: count,
        unit: unit, total: unit === null ? null : unit * count, on: !(cust.off && cust.off[id]), added: !!added, bound: bound,
        listings: p ? p[1] : 0, weapons: weapons || 1, orig: orig,
        // the other ranks to pick from: the spec's own item first if a lower one is in use, then its lower ranks
        others: [orig].concat((rj.subs && rj.subs[orig]) || []).map(String).filter(function (x) { return x !== id && rj.items[x]; }) });
    }
    spec.items.forEach(function (e) { line(e[0], e[1], e[2], false); });
    (cust.add || []).forEach(function (id) { line(id, 0, 1, true); });
    var total = 0, flasks = 0, missing = 0;
    rows.forEach(function (r) {
      if (!r.on || r.bound) return;   // a farmed item costs no gold
      if (r.total === null) { missing++; return; }
      total += r.total;
      if (r.kind === "flask") flasks += r.total;
    });
    return { rows: rows, total: total, noFlasks: total - flasks, missing: missing };
  }
  // After a missing-item suggestion is sent: the page dims, a mana potion fills, a sparkle, and the thanks below it.
  // Our own drawing (not the game's icon). Click, Esc or 4 seconds closes it; no motion with Reduce motion on.
  // How long a buff lasts, from minutes: "20 sec", "30 min", "1 hour", "2 hours", "1.5 hours"
  function raidLasts(m) {   // (a no-break space keeps "30 min" together when the line wraps)
    if (!(m > 0)) return "";
    if (m < 1) return Math.round(m * 60) + "\u00a0sec";
    if (m < 60) return (Math.round(m * 10) / 10) + "\u00a0min";
    var h = Math.round(m / 6) / 10;
    return h + (h === 1 ? "\u00a0hour" : "\u00a0hours");
  }
  function raidThanks(text) {
    var old = document.querySelector(".rc-thx");
    if (old) old.remove();
    var o = el("div", null, "rc-thx");
    o.setAttribute("role", "status");
    var card = el("div", null, "rc-thx-card");
    // In the style of the game's Major Mana Potion: a rounded pyramid flask of blue on a gold base, with a banded
    // gold stopper (our own drawing, not the icon)
    card.innerHTML =
      '<svg class="rc-pot" viewBox="0 0 120 150" aria-hidden="true">' +
      '<defs><clipPath id="rcPotIn"><path d="M51 46 H69 Q71 46 71.6 48.5 L73 55 L102 116 Q105.5 123 98 123 H22 Q14.5 123 18 116 L47 55 L48.4 48.5 Q49 46 51 46 Z"/></clipPath>' +
      '<linearGradient id="rcLiq" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#6cc0ff"/><stop offset="0.55" stop-color="#2f7ff0"/><stop offset="1" stop-color="#1440a8"/></linearGradient>' +
      '<linearGradient id="rcGold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe9a0"/><stop offset="0.5" stop-color="#d9a640"/><stop offset="1" stop-color="#8a5a1c"/></linearGradient>' +
      '<radialGradient id="rcAura" cx="0.5" cy="0.55" r="0.5"><stop offset="0" stop-color="rgba(80,150,255,0.45)"/><stop offset="1" stop-color="rgba(80,150,255,0)"/></radialGradient></defs>' +
      '<circle class="rc-aura" cx="60" cy="86" r="62" fill="url(#rcAura)"/>' +
      '<g class="rc-dots" fill="#8fc6ff"><circle cx="10" cy="60" r="1.6"/><circle cx="112" cy="70" r="1.4"/><circle cx="20" cy="30" r="1.2"/>' +
      '<circle cx="100" cy="36" r="1.8"/><circle cx="6" cy="100" r="1.2"/><circle cx="116" cy="108" r="1.5"/><circle cx="88" cy="14" r="1.1"/></g>' +
      '<path d="M51 46 H69 Q71 46 71.6 48.5 L73 55 L102 116 Q105.5 123 98 123 H22 Q14.5 123 18 116 L47 55 L48.4 48.5 Q49 46 51 46 Z" fill="rgba(20,40,90,0.55)"/>' +
      '<g clip-path="url(#rcPotIn)"><g class="rc-liq"><rect x="0" y="58" width="240" height="70" fill="url(#rcLiq)"/>' +
      '<path class="rc-wave" d="M0 58 Q15 53 30 58 T60 58 T90 58 T120 58 T150 58 T180 58 T210 58 T240 58 V64 H0 Z" fill="#a5d8ff"/></g>' +
      '<circle class="rc-bub b1" cx="50" cy="116" r="2.3" fill="#dff2ff"/><circle class="rc-bub b2" cx="70" cy="118" r="1.8" fill="#dff2ff"/><circle class="rc-bub b3" cx="60" cy="112" r="1.5" fill="#dff2ff"/></g>' +
      '<path d="M51 46 H69 Q71 46 71.6 48.5 L73 55 L102 116 Q105.5 123 98 123 H22 Q14.5 123 18 116 L47 55 L48.4 48.5 Q49 46 51 46 Z" fill="none" stroke="#cfe6ff" stroke-width="2.2" stroke-linejoin="round"/>' +
      '<path d="M13 123 H107 Q113 123 111 128.5 L108 135.5 Q106.6 139 102 139 H18 Q13.4 139 12 135.5 L9 128.5 Q7 123 13 123 Z" fill="url(#rcGold)" stroke="#6b4414" stroke-width="1.5" stroke-linejoin="round"/>' +
      '<path d="M14 129 H106" stroke="#fff1b8" stroke-opacity="0.6" stroke-width="1.2"/>' +
      '<g fill="#8a5a1c"><rect x="24" y="131" width="6" height="4" rx="1"/><rect x="40" y="131" width="6" height="4" rx="1"/><rect x="57" y="131" width="6" height="4" rx="1"/><rect x="74" y="131" width="6" height="4" rx="1"/><rect x="90" y="131" width="6" height="4" rx="1"/></g>' +
      '<rect x="44" y="34" width="32" height="13" rx="4" fill="url(#rcGold)" stroke="#6b4414" stroke-width="1.5"/>' +
      '<rect x="47" y="20" width="26" height="15" rx="5" fill="url(#rcGold)" stroke="#6b4414" stroke-width="1.5"/>' +
      '<path d="M47 27 H73 M44 40 H76" stroke="#6b4414" stroke-width="1.2"/>' +
      '<g class="rc-spark"><path d="M60 0 L62.6 9 L72 12 L62.6 15 L60 24 L57.4 15 L48 12 L57.4 9 Z" fill="#fff4c2"/>' +
      '<path class="s2" d="M94 24 L96 30 L102 32 L96 34 L94 40 L92 34 L86 32 L92 30 Z" fill="#bfe1ff"/>' +
      '<path class="s3" d="M26 28 L28 33 L33 35 L28 37 L26 42 L24 37 L19 35 L24 33 Z" fill="#ffe08a"/></g></svg>';
    card.appendChild(el("div", text, "rc-thx-text"));
    o.appendChild(card);
    var close = function () {
      if (!o.parentNode) return;
      o.classList.add("out");
      setTimeout(function () { if (o.parentNode) o.remove(); }, 260);
      document.removeEventListener("keydown", onKey);
    };
    var onKey = function (e) { if (e.key === "Escape") close(); };
    o.addEventListener("click", close);
    document.addEventListener("keydown", onKey);
    document.body.appendChild(o);
    setTimeout(close, 4200);
  }

  function renderCons(s) {
    var box = $("consBody");
    if (!raidPromise) raidPromise = freshJson("raid.json").then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; });
    if (!raidJson) {
      box.textContent = "";
      box.appendChild(note("Loading raid consumables...", "empty"));
      raidPromise.then(function (rj) { raidJson = rj || { specs: [] }; if (activeSection === "raid") render(); });
      return;
    }
    var rj = raidJson;
    box.textContent = "";
    if (!(rj.specs || []).length) { box.appendChild(note("Raid consumables fill in after the next hourly update. Check back soon.", "empty")); return; }
    var classes = [];
    rj.specs.forEach(function (sp) { if (classes.indexOf(sp["class"]) < 0) classes.push(sp["class"]); });
    var pick = String(raidPrefs.spec || "Warrior|Fury").split("|");
    var spec = rj.specs.filter(function (sp) { return sp["class"] === pick[0] && sp.spec === pick[1]; })[0] ||
      rj.specs.filter(function (sp) { return sp["class"] === pick[0]; })[0] || rj.specs[0];
    var specKey = spec["class"] + "|" + spec.spec;
    var hours = raidPrefs.hours > 0 ? raidPrefs.hours : (rj.hours || 4);
    function save() { saveObj("forever-raid2", raidPrefs); }
    function redraw() { save(); renderCons(s); }

    // Class buttons with the class icon; a class with more than one spec opens a menu of its specs (with their icons)
    var ICON_HOST = "https://render.worldofwarcraft.com/us/icons/56/";
    var SPEC_ICON = { "Warrior|Arms": "ability_warrior_savageblow", "Warrior|Fury": "ability_warrior_innerrage",
      "Warrior|Protection": "ability_warrior_defensivestance", "Mage|Arcane": "spell_holy_magicalsentry", "Mage|Fire": "spell_fire_firebolt02",
      "Mage|Frost": "spell_frost_frostbolt02", "Priest|Holy": "spell_holy_holybolt", "Priest|Shadow": "spell_shadow_shadowwordpain",
      "Druid|Balance": "spell_nature_starfall", "Druid|Feral": "ability_druid_catform", "Druid|Guardian": "ability_racial_bearform",
      "Druid|Restoration": "spell_nature_healingtouch", "Shaman|Elemental": "spell_nature_lightning", "Shaman|Enhancement": "spell_nature_lightningshield",
      "Shaman|Restoration": "spell_nature_magicimmunity", "Paladin|Holy": "spell_holy_holybolt", "Paladin|Protection": "spell_holy_devotionaura",
      "Paladin|Retribution": "spell_holy_auraoflight", "Priest|Discipline": "spell_holy_wordfortitude",
      "Rogue|Assassination": "ability_rogue_eviscerate", "Rogue|Combat": "ability_backstab", "Rogue|Subtlety": "ability_stealth",
      "Hunter|Beast Mastery": "ability_hunter_beasttaming", "Hunter|Marksmanship": "ability_marksmanship",
      "Hunter|Survival": "ability_hunter_swiftstrike", "Warlock|Affliction": "spell_shadow_deathcoil",
      "Warlock|Demonology": "spell_shadow_metamorphosis", "Warlock|Destruction": "spell_shadow_rainoffire" };
    function icon(name) {
      var im = document.createElement("img");
      im.src = ICON_HOST + name + ".jpg"; im.alt = ""; im.className = "rc-ic"; im.loading = "lazy";
      return im;
    }
    function specIcon(sp) { return SPEC_ICON[sp["class"] + "|" + sp.spec] || ("classicon_" + sp["class"].toLowerCase()); }
    var cls = el("div", null, "rc-chips");
    var openMenu = null;
    function closeMenu() { if (openMenu) { openMenu.remove(); openMenu = null; } }
    classes.forEach(function (c) {
      var specsOf = rj.specs.filter(function (sp) { return sp["class"] === c; });
      var on = c === spec["class"];
      var b = el("button", null, "rc-chip" + (on ? " on" : ""));
      b.type = "button";
      b.appendChild(icon(on && specsOf.length > 1 ? specIcon(spec) : "classicon_" + c.toLowerCase()));
      b.appendChild(el("span", on && specsOf.length > 1 ? spec.spec + " " + c : c));
      if (specsOf.length > 1) { b.appendChild(el("span", "\u25be", "rc-caret")); b.setAttribute("aria-haspopup", "menu"); }
      b.addEventListener("click", function (e) {
        e.stopPropagation();
        if (specsOf.length === 1) { closeMenu(); raidPrefs.spec = c + "|" + specsOf[0].spec; redraw(); return; }
        var was = openMenu && openMenu.dataset.cls === c;
        closeMenu();
        if (was) return;
        var m = el("div", null, "rc-menu");
        m.dataset.cls = c;
        m.setAttribute("role", "menu");
        specsOf.forEach(function (sp) {
          var it = el("button", null, "rc-mi" + (sp === spec ? " on" : ""));
          it.type = "button"; it.setAttribute("role", "menuitem");
          it.appendChild(icon(specIcon(sp)));
          it.appendChild(el("span", sp.spec));
          it.addEventListener("click", function (ev) { ev.stopPropagation(); closeMenu(); raidPrefs.spec = sp["class"] + "|" + sp.spec; redraw(); });
          m.appendChild(it);
        });
        b.parentNode.insertBefore(m, b.nextSibling);
        // under its button; near the right edge, lined up with the button's right side instead (stays on the page)
        var left = Math.max(0, b.offsetLeft);   // (a row's first arrow starts just outside, its notch cut off)
        if (left + m.offsetWidth > cls.clientWidth) left = Math.max(0, b.offsetLeft + b.offsetWidth - m.offsetWidth);
        m.style.left = left + "px";
        m.style.top = (b.offsetTop + b.offsetHeight + 4) + "px";
        openMenu = m;
        setTimeout(function () { document.addEventListener("click", closeMenu, { once: true }); }, 0);   // a click anywhere else closes it
        var first = m.querySelector("button"); if (first) first.focus();
      });
      cls.appendChild(b);
    });
    cls.addEventListener("keydown", function (e) { if (e.key === "Escape") closeMenu(); });
    box.appendChild(cls);

    var cust = raidCustom(specKey);
    var key = activeRuleset + ":" + s.house;
    var crafted = [];
    var elsewhere = {};   // looked up once per drawing: the slider counts again at every step
    function fallback(id) { return id in elsewhere ? elsewhere[id] : (elsewhere[id] = priceElsewhere(id)); }
    function priceElsewhere(id) {
      var f = priceFor(data, s.house, id, s.buyBasis, false);
      if (f) return f.price;
      // none listed (Major Troll's Blood Elixir at every market, 12/2026): what its materials cost to make here
      var c = raidCraftCost(data, s, id);
      if (c !== null && crafted.indexOf(c.name) < 0) crafted.push(c.name + " (" + c.prof + ")");
      return c ? c.each : null;
    }
    var res = raidLines(rj, spec, key, hours, cust, fallback);
    // One slim bar on top: the spec, the raid length and what it costs (12/23/2026, Zach: "How can we condense the raid page?")
    var sum = el("div", null, "rc-top");
    var title = spec.spec === spec["class"] ? spec["class"] : spec.spec + " " + spec["class"];
    sum.appendChild(el("div", title, "rc-title"));
    // Raid length: a slider in half hours (0.5 to 12), the value on its right. Counts and costs follow
    // the drag, as in the addon (12/22/2026, Zach): their text changes in place, since a redraw would drop the slider.
    var len = el("div", null, "rc-len");
    var hId = "rcHours";
    var hLbl = el("label", "Raid length", "rc-len-l"); hLbl.htmlFor = hId;
    var hText = function (v) { return (v === 1 ? "1 hour" : (v === 0.5 ? "\u00bd hour" : String(v).replace(".5", "\u00bd") + " hours")); };
    var hVal = el("span", hText(hours), "rc-len-v");
    len.appendChild(hLbl);
    var hin = el("input", null, "rc-range");
    hin.id = hId; hin.type = "range"; hin.min = "0.5"; hin.max = "12"; hin.step = "0.5"; hin.value = String(hours);
    var paint = function () { hin.style.setProperty("--p", ((parseFloat(hin.value) - 0.5) / 11.5 * 100) + "%"); };
    hin.setAttribute("aria-valuetext", hText(hours));
    paint();
    hin.addEventListener("input", function () {
      var t = hText(parseFloat(hin.value));
      hVal.textContent = t; hin.setAttribute("aria-valuetext", t); paint();
      recount(parseFloat(hin.value));
    });
    hin.addEventListener("change", function () {
      var n = parseFloat(hin.value);
      var v = isNaN(n) ? 4 : Math.min(12, Math.max(0.5, Math.round(n * 2) / 2));
      raidPrefs.hours = v; save();   // (everything on the page already follows it)
      if (document.activeElement !== hin) hin.focus();
    });
    len.appendChild(hin); len.appendChild(hVal);
    sum.appendChild(len);
    var bigEl = el("span", "~" + formatGold(res.total), "rc-big"), midEl = el("span", "~" + formatGold(res.noFlasks), "rc-mid");
    var cost = el("div", null, "rc-cost"), cost2 = el("div", null, "rc-cost rc-cost2");
    cost.appendChild(el("span", "Estimated cost", "rc-lbl")); cost.appendChild(bigEl);
    cost2.appendChild(el("span", "Without flasks", "rc-lbl")); cost2.appendChild(midEl);
    cost2.hidden = res.total === res.noFlasks;   // no flask on the list
    sum.appendChild(cost); sum.appendChild(cost2);
    box.appendChild(sum);
    var notes = el("div", null, "rc-notes");   // under the list
    if (crafted.length) notes.appendChild(el("div", "None listed, so counted at what the materials cost to make: " + crafted.join(", ") + ".", "rc-warn"));
    if (res.missing) notes.appendChild(el("div", res.missing + (res.missing === 1 ? " item has" : " items have") + " none listed at your auction house right now, so the estimate leaves " + (res.missing === 1 ? "it" : "them") + " out.", "rc-warn"));
    notes.appendChild(el("div", "An estimate, with no deaths, at your auction house's prices right now.", "rc-note"));

    var listBox = el("div", null, "rc-list");
    var cells = {};   // each row's count, total and "n × price", for the slider
    function recount(h) {
      if (!(h > 0)) return;
      res = raidLines(rj, spec, key, h, cust, fallback);   // (the shopping list button reads res too)
      bigEl.textContent = "~" + formatGold(res.total);
      midEl.textContent = "~" + formatGold(res.noFlasks);
      res.rows.forEach(function (r) {
        var c = cells[r.id];
        if (!c || c.n === r.count) return;
        c.n = r.count;
        c.q.value = String(r.count);
        if (c.tot) { c.tot.textContent = "~" + formatGold(r.total); c.tot.title = r.count + " × " + formatGold(r.unit); }
        if (c.each) c.each.textContent = r.count + " × " + formatGold(r.unit);
      });
    }
    res.rows.forEach(function (r) {
      var row = el("div", null, "rc-row" + (r.on ? "" : " off"));
      var ck = document.createElement("input");
      ck.type = "checkbox"; ck.checked = r.on; ck.className = "rc-ck";
      ck.setAttribute("aria-label", "Include " + (r.name || "item"));
      ck.addEventListener("change", function () { if (ck.checked) delete cust.off[r.id]; else cust.off[r.id] = 1; redraw(); });
      var ckw = el("label", null, "rc-ckw");   // a 40 px tap area around the box, without moving anything
      ckw.appendChild(ck);
      row.appendChild(ckw);
      var name = r.name || data.names[r.id] || ("Item " + r.id);
      // one line: the name, what it does (cut short if it must be; whole on hover and when opened), its other ranks.
      // Phones: the name above, the rest below, and every item opens (there's no room for its x)
      var open = !!raidOpen[r.orig], ranks = r.others.length;
      var nm = el("div", null, "rc-line");
      nm.appendChild(tipName(name, r.id, "rname q" + Math.max(0, Math.min(5, r.quality || 1))));
      var sub = [String(r.effect || "").replace(/\.$/, ""), r.mins ? raidLasts(r.mins) + (r.weapons > 1 ? ", both weapons" : "") : ""].filter(Boolean).join(" · ");
      if (r.orig !== r.id) {
        var inst = el("span", "Instead of " + ((rj.items[r.orig] || [])[0] || "the usual one"), "rc-inst");
        inst.title = inst.textContent; nm.appendChild(inst);
      }
      if (sub) { var eff = el("span", sub, "rc-eff"); eff.title = sub; nm.appendChild(eff); }
      var lk = button("", "rc-ranks" + (ranks ? "" : " rc-plain") + (open ? " on" : ""), function () { raidOpen[r.orig] = !raidOpen[r.orig]; renderCons(s); },
        ranks ? (r.orig !== r.id ? "Other ranks" : "Lower ranks") + " (" + ranks + ") of " + name : "More about " + name);
      if (ranks) lk.appendChild(el("span", (open ? "Hide ranks" : r.orig !== r.id ? "Other ranks" : "Lower ranks") + " (" + ranks + ")", "rc-wide"));
      lk.appendChild(el("span", (open ? "Hide" : ranks ? "Ranks" : "More") + (open ? " \u25b4" : " \u25be"), "rc-slim"));
      lk.setAttribute("aria-expanded", open ? "true" : "false");
      nm.appendChild(lk);
      row.appendChild(withIcon(Number(r.id), r.quality || 1, nm, name));
      var q = el("input", null, "qty rc-qty");
      q.type = "number"; q.min = "1"; q.step = "1"; q.value = String(r.count);
      q.setAttribute("aria-label", "How many " + name);
      q.addEventListener("change", function () {
        var n = Math.max(0, Math.floor(parseFloat(q.value) || 0));
        if (n > 0) cust.n[r.id] = n; else delete cust.n[r.id];
        redraw();
      });
      row.appendChild(q);
      var pr = el("div", null, "rc-pr");
      var totEl = el("div", r.bound ? "can't be traded" : r.total === null ? "none listed" : "~" + formatGold(r.total), r.bound || r.total === null ? "rc-unit" : "rc-tot");
      var eachEl = r.unit === null ? null : el("span", r.count + " × " + formatGold(r.unit), "rc-each");   // in what opens, and on hover
      if (r.bound) totEl.title = "Farmed: you can't buy it";
      else if (eachEl) totEl.title = r.count + " × " + formatGold(r.unit);
      cells[r.id] = { n: r.count, q: q, tot: r.total === null ? null : totEl, each: eachEl };
      pr.appendChild(totEl);
      row.appendChild(pr);
      var remove = function () {
        if (r.added) cust.add = cust.add.filter(function (x) { return String(x) !== r.id; });
        else { cust.gone[r.orig] = 1; delete cust.sw[r.orig]; }
        delete cust.off[r.id]; delete cust.n[r.id]; delete raidOpen[r.orig];
        redraw();
      };
      row.appendChild(button("×", "rc-x", remove, "Remove " + name));
      listBox.appendChild(row);
      if (open) {
        var subBox = el("div", null, "rc-subs" + (ranks ? "" : " rc-plain"));
        var more = el("div", null, "rc-full");
        more.appendChild(el("span", (sub || name) + (r.bound ? " · farmed, can't be traded" : "")));
        if (eachEl) more.appendChild(eachEl);
        more.appendChild(button("Remove", "rc-rm", remove, "Remove " + name));
        subBox.appendChild(more);
        r.others.forEach(function (sid) {
          var it = rj.items[sid];
          var sr = el("div", null, "rc-sub");
          var snm = el("div", null, "rc-line");
          snm.appendChild(tipName(it[0], sid, "rname q" + Math.max(0, Math.min(5, qualityOf(sid, it[1] || 1)))));
          var sdur = it[3] ? raidLasts(it[3]) : "";
          var ssub = [String(it[2] || "").replace(/\.$/, ""), sdur].filter(Boolean).join(" \u00b7 ");
          if (ssub) { var seff = el("span", ssub, "rc-eff"); seff.title = ssub; snm.appendChild(seff); }
          sr.appendChild(withIcon(Number(sid), qualityOf(sid, it[1] || 1), snm, it[0]));
          var sp = (rj.houses && rj.houses[key] && rj.houses[key][sid]);
          var sf = sp && sp[0] > 0 ? sp[0] / 10000 : (function () { var f = priceFor(data, s.house, sid, s.buyBasis, false); return f ? f.price : null; })();
          sr.appendChild(el("div", it[5] === 1 ? "can't be traded" : sf === null ? "none listed" : formatGold(sf) + " each", "rc-unit"));
          sr.appendChild(button(sid === r.orig ? "Back to this" : "Use instead", "rc-use", function () {
            if (sid === r.orig) delete cust.sw[r.orig]; else cust.sw[r.orig] = sid;
            delete cust.n[r.id]; delete cust.n[sid];
            raidOpen[r.orig] = false;
            redraw();
          }, (sid === r.orig ? "Go back to " : "Use ") + it[0] + (sid === r.orig ? "" : " instead")));
          subBox.appendChild(sr);
        });
        listBox.appendChild(subBox);
      }
    });
    // Add any item that isn't listed: type part of its name, pick it from the suggestions (icon, name, price each
    // here), or press Enter for the top one. Our own list, not the browser's: phones (iPhone) barely show those.
    var bar = el("div", null, "rc-bar");
    var addWrap = el("div", null, "rc-addwrap");
    var addIn = el("input", null, "rc-add");
    addIn.type = "search"; addIn.placeholder = "Add a consumable";
    addIn.autocomplete = "off";
    addIn.setAttribute("aria-label", "Add a consumable by name");
    addIn.setAttribute("aria-autocomplete", "list");
    var sug = el("div", null, "rc-sug");
    sug.setAttribute("role", "listbox");
    sug.hidden = true;
    var pool = [], seenIds = {};
    Object.keys(rj.items).forEach(function (id) { pool.push([id, rj.items[id][0], rj.items[id][1]]); seenIds[id] = true; });
    // plus anything crafted that's used up: every Alchemy and Cooking item, and the stones, oils, kits, explosives and
    // ammo other professions make (no gear: this is a consumables list)
    var USED_UP = /\b(stone|weightstone|oil|kit|grenade|bomb|dynamite|charge|explosive|shot|shells?|arrows?|slugs|rune|bandage)\b/i;
    (data.professions || []).forEach(function (p) {
      var all = p.name === "Alchemy" || p.name === "Cooking";
      (p.recipes || []).forEach(function (r) {
        var id = String(r.item_id || "");
        if (!id || seenIds[id] || !(all || USED_UP.test(r.name || ""))) return;
        seenIds[id] = true;
        pool.push([id, data.names[id] || r.name, qualityOf(id)]);
      });
    });
    var listed = {};
    res.rows.forEach(function (r) { listed[r.id] = true; });
    var hits = [], pickAt = 0;
    function priceHere(id) {
      var p = (rj.houses && rj.houses[key] && rj.houses[key][id]);
      if (p && p[0] > 0) return p[0] / 10000;
      var f = priceFor(data, s.house, id, s.buyBasis, false);
      return f ? f.price : null;
    }
    function addId(id) {
      delete cust.gone[id]; delete cust.off[id];
      if (!spec.items.some(function (e) { return String(e[0]) === String(id); }) && cust.add.indexOf(id) < 0) cust.add.push(id);
      redraw();
    }
    function showSug() {
      var q = addIn.value.trim().toLowerCase();
      sug.textContent = "";
      hits = [];
      if (q.length < 2) { sug.hidden = true; return; }
      pool.forEach(function (x) {
        var at = x[1].toLowerCase().indexOf(q);
        if (at >= 0) hits.push({ id: x[0], name: x[1], q: x[2], at: at, raid: !!rj.items[x[0]] });
      });
      // names starting with what you typed first, then raid consumables, then shortest
      hits.sort(function (a, b2) { return (a.at > 0) - (b2.at > 0) || (b2.raid - a.raid) || a.name.length - b2.name.length || a.name.localeCompare(b2.name); });
      hits = hits.slice(0, 8);
      pickAt = 0;
      if (!hits.length) { sug.appendChild(el("div", "No item called \u201c" + addIn.value.trim() + "\u201d", "rc-sug-none")); sug.hidden = false; return; }
      hits.forEach(function (h, i) {
        var o = el("button", null, "rc-opt" + (i === 0 ? " on" : ""));
        o.type = "button"; o.setAttribute("role", "option"); o.tabIndex = -1;
        var path = iconData.icons[String(h.id)];
        var im = document.createElement("img");
        im.alt = ""; im.className = "rc-oi q" + Math.max(0, Math.min(5, h.q || 1)) + "b";
        if (path && /^https:\/\/render\.worldofwarcraft\.com\//.test(iconData.host)) im.src = iconData.host + path; else im.style.visibility = "hidden";
        o.appendChild(im);
        var nm = el("span", null, "rc-on q" + Math.max(0, Math.min(5, h.q || 1)));
        var lo = h.name.toLowerCase().indexOf(q);
        nm.appendChild(document.createTextNode(h.name.slice(0, lo)));
        nm.appendChild(el("b", h.name.slice(lo, lo + q.length)));
        nm.appendChild(document.createTextNode(h.name.slice(lo + q.length)));
        o.appendChild(nm);
        var pr = priceHere(h.id);
        o.appendChild(el("span", listed[h.id] ? "on the list" : (pr === null ? "none listed" : formatGold(pr) + " each"), "rc-op"));
        o.addEventListener("mousedown", function (e) { e.preventDefault(); });   // keep the box focused
        o.addEventListener("click", function () { addId(h.id); });
        sug.appendChild(o);
      });
      sug.hidden = false;
    }
    function move(d) {
      var opts = sug.querySelectorAll(".rc-opt");
      if (!opts.length) return;
      opts[pickAt].classList.remove("on");
      pickAt = (pickAt + d + opts.length) % opts.length;
      opts[pickAt].classList.add("on");
      opts[pickAt].scrollIntoView({ block: "nearest" });
    }
    addIn.addEventListener("input", showSug);
    addIn.addEventListener("focus", showSug);
    addIn.addEventListener("blur", function () { setTimeout(function () { sug.hidden = true; }, 120); });
    addIn.addEventListener("keydown", function (e) {
      if (e.key === "ArrowDown") { e.preventDefault(); move(1); }
      else if (e.key === "ArrowUp") { e.preventDefault(); move(-1); }
      else if (e.key === "Escape") { sug.hidden = true; }
      else if (e.key === "Enter") { e.preventDefault(); if (hits[pickAt]) addId(hits[pickAt].id); }
    });
    addWrap.appendChild(addIn);
    addWrap.appendChild(sug);
    bar.appendChild(addWrap);
    bar.appendChild(button("Add", "rc-addbtn", function () { if (hits[pickAt]) addId(hits[pickAt].id); else { addIn.focus(); showSug(); } }, "Add the item"));
    var actions = el("div", null, "rc-actions");
    actions.appendChild(button("Reset", "rc-reset", function () { delete raidPrefs.c[specKey]; redraw(); }, "Reset this spec's list"));
    // read again on the click: the slider changes the counts. Farmed items can't be bought
    var toBuy = function () { return res.rows.filter(function (r) { return r.on && r.count > 0 && !r.bound; }); };
    var onRows = toBuy();   // (which rows: the same at any length)
    var addBtn = button("Add " + onRows.length + " to shopping list", "navbtn primary", function () {
      toBuy().forEach(function (r) { addItemToList(r.id, r.name || data.names[r.id], r.count, r.unit); });
      addBtn.textContent = "Added";
      setTimeout(function () { addBtn.textContent = "Add " + onRows.length + " to shopping list"; }, 1500);
    });
    addBtn.disabled = onRows.length === 0;
    actions.appendChild(addBtn);
    bar.appendChild(actions);
    listBox.appendChild(bar);
    var foot = el("div", null, "rc-foot");
    foot.appendChild(el("span", "Untick an item to leave it out of the estimate and the list; × removes it.", "rc-wide"));
    foot.appendChild(el("span", "Untick an item to leave it out of the estimate and the list. Open it to remove it.", "rc-slim"));
    foot.appendChild(document.createTextNode(" Your changes are kept for each spec. The shopping list goes to the game with /margin list."));
    listBox.appendChild(foot);
    // "Is your consumable missing?": item, the class and spec it's for (this one to start with), a note. Suln checks
    // each one before it's added for everyone.
    var miss = el("div", null, "rc-miss");
    var missLink = button("Is your consumable missing? Let me know.", "rc-misslink", function () {
      raidMissOpen = !raidMissOpen; renderCons(s);
    });
    missLink.setAttribute("aria-expanded", raidMissOpen ? "true" : "false");
    miss.appendChild(missLink);
    if (raidMissOpen) {
      var form = el("form", null, "rc-mform");
      form.setAttribute("novalidate", "");
      var field = function (label, input) { var l = el("label", null, "rc-mf"); l.appendChild(el("span", label)); l.appendChild(input); return l; };
      var itemIn = el("input"); itemIn.type = "text"; itemIn.maxLength = 60; itemIn.placeholder = "e.g. Juju Power";
      var clsSel = document.createElement("select");
      classes.forEach(function (c) { var o = document.createElement("option"); o.value = c; o.textContent = c; clsSel.appendChild(o); });
      clsSel.value = spec["class"];
      var specSel = document.createElement("select");
      var fillSpecs = function () {
        specSel.textContent = "";
        var list = rj.specs.filter(function (sp) { return sp["class"] === clsSel.value; });
        list.forEach(function (sp) { var o = document.createElement("option"); o.value = sp.spec; o.textContent = sp.spec === sp["class"] ? "All" : sp.spec; specSel.appendChild(o); });
        if (list.length > 1) { var a = document.createElement("option"); a.value = "*"; a.textContent = "All " + clsSel.value + " specs"; specSel.appendChild(a); }
        if (clsSel.value === spec["class"]) specSel.value = spec.spec;
      };
      fillSpecs();
      clsSel.addEventListener("change", fillSpecs);
      var noteIn = el("input"); noteIn.type = "text"; noteIn.maxLength = 200; noteIn.placeholder = "Optional: how many a night";
      var hp = el("input"); hp.type = "text"; hp.name = "website"; hp.tabIndex = -1; hp.autocomplete = "off"; hp.className = "rc-hp"; hp.setAttribute("aria-hidden", "true");
      var row1 = el("div", null, "rc-mrow");
      row1.appendChild(field("Item", itemIn));
      row1.appendChild(field("Class", clsSel));
      row1.appendChild(field("Spec", specSel));
      form.appendChild(row1);
      form.appendChild(field("Note", noteIn));
      form.appendChild(hp);
      var status = el("div", "", "rc-mstatus");
      status.setAttribute("role", "status");
      var send = el("button", "Send", "navbtn primary"); send.type = "submit";
      var foot = el("div", null, "rc-mfoot");
      foot.appendChild(send);
      foot.appendChild(status);
      form.appendChild(foot);
      form.addEventListener("submit", function (e) {
        e.preventDefault();
        var item = itemIn.value.trim();
        if (item.length < 2) { status.textContent = "Which item is missing?"; itemIn.focus(); return; }
        var sp = specSel.value === "*" ? "all " + clsSel.value + " specs" : (specSel.value === clsSel.value ? clsSel.value : specSel.value + " " + clsSel.value);
        send.disabled = true; status.textContent = "Sending...";
        fetch(errorUrl + "/suggest", { method: "POST", headers: { "Content-Type": "text/plain" },
          body: JSON.stringify({ item: item, spec: sp, note: noteIn.value.trim(), hp: hp.value }) })
          .then(function (r) { return r.json().catch(function () { return {}; }).then(function (j) { return { ok: r.ok, j: j }; }); })
          .then(function (res) {
            if (res.ok) {
              itemIn.value = ""; noteIn.value = "";
              status.textContent = "Sent. Thanks!";
              raidThanks("Got it, thanks! Once Suln verifies your submission, it\u2019ll be added for everyone.");
            }
            else status.textContent = (res.j && res.j.error) || "That didn't send. Try again in a bit.";
            send.disabled = false;
          })
          .catch(function () { status.textContent = "That didn't send. Check your connection and try again."; send.disabled = false; });
      });
      miss.appendChild(form);
    }
    listBox.appendChild(miss);
    box.appendChild(listBox);
    box.appendChild(notes);
  }

  // ---- tab: leveling helper
  var lvlLimit = RANK_PAGE, lvlSig = "";
  function renderLvl(s) {
    var box = $("lvlBody");
    box.textContent = "";
    var rows = levelingRows(data, s, function (id) { var sd = soldFor(id, s.house); return sd ? sd.avg : null; }).slice(0, 200);
    if (!rows.length) { box.appendChild(note("No priced recipes found. Try clearing the filters.", "empty")); return; }
    var sig = JSON.stringify(s);
    if (sig !== lvlSig) { lvlSig = sig; lvlLimit = RANK_PAGE; }
    var t = makeTable([{ label: "Recipe" }, { label: "Reagent cost", num: true, hideSm: true }, { label: "Resale value", num: true, hideSm: true }, { label: "Net cost", num: true }]);
    if (tableSorts[t.key]) lvlLimit = rows.length;   // sorted by a column: all of them, or it would only sort the ones showing
    var more = el("div", null, "more-wrap"), shown = 0;
    function show(upTo) {
      rows.slice(shown, upTo).forEach(function (r) {
        var name = nameBlock(r.name, r.itemId);
        var sub = [r.tierLabel, skillText(r)].filter(Boolean).join(" · ") + (r.sellable ? "" : " - " + r.why + ", so resale isn't counted");
        if (sub) name.appendChild(el("div", sub, "rtier"));
        name.appendChild(el("small", formatGold(r.cost) + " to make", "rk-sm"));   // phones: what the hidden column says
        addRow(t, [withIcon(r.itemId, qualityOf(r.itemId), name, r.name, iconFor(s.profession)), formatGold(r.cost), r.sellable ? formatGold(r.resale) : "-", el("span", formatGold(r.net), r.net <= 0 ? "pos" : "")]);
      });
      shown = lvlLimit = Math.min(upTo, rows.length);
      more.textContent = "";
      more.hidden = shown >= rows.length;
      if (more.hidden) return;
      more.appendChild(el("p", "Showing the " + shown + " cheapest of " + rows.length + " recipes."));
      more.appendChild(button("Show " + Math.min(RANK_PAGE, rows.length - shown) + " more", "more-btn", function () { show(shown + RANK_PAGE); }));
    }
    show(lvlLimit);
    t.wrap.querySelector("thead").addEventListener("click", function () { show(rows.length); }, true);   // (before the sort itself)
    box.appendChild(t.wrap);
    box.appendChild(more);
  }

  // ---- section: Gathering
  var gatherToken = 0;
  var gatherNames = {};
  function renderGather(s) {
    var box = $("gatherBody");
    if (!data.gather || !(data.gather.sections || []).length) {
      box.textContent = "";
      box.appendChild(note("The Gathering board fills in after the next hourly update. Check back soon.", "empty"));
      $("sessionBody").textContent = "";
      return;
    }
    var token = ++gatherToken;
    loadHistory().then(function (h) {
      if (token !== gatherToken) return;
      var histRuleset = h && h.ruleset !== undefined ? Number(h.ruleset) : baseRuleset;
      var ok = h && h.times && h.times.length > 1 && String(h.house) === String(s.house) && histRuleset === activeRuleset;
      drawGather(s, ok ? h : null, h);
    });
    renderSession(s);
  }

  var routesPromise = null, routesOpen = null, routeFocus = null;
  // Routes: Margin's own (routes.json, from the spawn database) plus community routes (community-routes.json, built
  // every hour from players' recorded node positions, for zones the database doesn't cover), and the zones that
  // still need data (mapping.json).
  function loadRoutes() {
    if (!routesPromise) {
      var get = function (name) {
        return freshJson(name).then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; });
      };
      routesPromise = Promise.all([get("routes.json"), get("community-routes.json"), get("mapping.json")]).then(function (all) {
        var rd = all[0], cr = all[1];
        if (rd && cr && (cr.routes || []).length) {
          var ids = {};
          rd.routes.forEach(function (r) { ids[r.id] = true; });
          cr.routes.forEach(function (r) { if (!ids[r.id]) rd.routes.push(r); });
          Object.keys(cr.nodes || {}).forEach(function (n) { if (!rd.nodes[n]) rd.nodes[n] = cr.nodes[n]; });
          Object.keys(cr.shapes || {}).forEach(function (z) { if (!rd.shapes[z]) rd.shapes[z] = cr.shapes[z]; });
        }
        if (rd) rd.mapping = all[2];
        return rd;
      });
    }
    return routesPromise;
  }

  // "Help us map these zones": zones with no route yet, and how close players' uploads have brought each one.
  function mappingCard(m) {
    if (!m || !(m.zones || []).length) return null;
    var need = m.need || 40;
    var card = el("div", null, "panel helpmap");
    card.appendChild(el("h3", "Help us map these zones"));
    card.appendChild(el("p", "These zones came without a map of where their herbs and ore spawn, so players are making one. " +
      "Every node you gather there with Margin Tools brings a route closer, for everyone.", "lead"));
    var grid = el("div", null, "hm-grid"), small = [];
    var both = function (z) { return Object.keys(z.needs).length === 2; };
    m.zones.forEach(function (z) {
      var profs = Object.keys(z.needs);
      var spots = profs.reduce(function (a, p) { return a + z.needs[p].spots; }, 0);
      if (!z["new"] && !spots) {
        small.push(z.name + " · " + (both(z) ? "both" : (profs[0] === "Mining" ? "ore" : "herbs")));
        return;
      }
      var box = el("div", null, "hm-zone");
      var title = el("b", z.name);
      if (z["new"]) title.appendChild(el("span", "New zone", "hm-new"));
      box.appendChild(title);
      box.appendChild(el("div", both(z) ? "Herbs and ore" : (profs[0] === "Mining" ? "Ore" : "Herbs"), "kind"));
      profs.forEach(function (p) {
        var n = z.needs[p].spots;
        if (both(z)) box.appendChild(el("div", p === "Mining" ? "Ore" : "Herbs", "hm-label"));
        var bar = el("div", null, "hm-bar"), fill = el("i");
        fill.style.width = Math.min(100, n / need * 100) + "%";
        bar.appendChild(fill);
        box.appendChild(bar);
        box.appendChild(el("div", z.needs[p].route ? "On the list above now, thanks to " + z.needs[p].players + (z.needs[p].players === 1 ? " player" : " players") +
          ": " + n + " spawn spots (/margin route " + z.needs[p].route + ")" :
          n + " of about " + need + " spawn spots recorded" +
          (z.needs[p].players ? " by " + z.needs[p].players + (z.needs[p].players === 1 ? " player" : " players") : ""), "hm-count"));
      });
      grid.appendChild(box);
    });
    card.appendChild(grid);
    if (small.length) {
      var line = el("div", "Also missing: ", "hm-small");
      small.forEach(function (t) { line.appendChild(el("span", t)); });
      card.appendChild(line);
    }
    var how = el("div", null, "hm-how");
    var p = el("p");
    p.appendChild(el("b", "How to help: "));
    p.appendChild(document.createTextNode("gather in these zones with Margin Tools (it notes where each node was), then upload your file. " +
      "Counts update every hour, and a zone gets its route once it has about " + need + " spots."));
    how.appendChild(p);
    var up = el("a", "Upload a scan", "hm-btn");
    up.href = "upload.html";
    how.appendChild(up);
    card.appendChild(how);
    return card;
  }

  function routeMap(rd, r) {
    var NS = "http://www.w3.org/2000/svg";
    var svg = document.createElementNS(NS, "svg");
    svg.setAttribute("viewBox", "0 0 100 100");
    svg.setAttribute("preserveAspectRatio", "xMidYMid meet");
    svg.setAttribute("class", "route-map");
    svg.setAttribute("role", "img");
    svg.setAttribute("aria-label", "Map of the " + r.zone + " route");
    var land = document.createElementNS(NS, "path");
    land.setAttribute("class", "land");
    land.setAttribute("d", ((rd.shapes || {})[String(r.zone_id)] || []).map(function (c) {
      return "M" + c[0] + " " + c[1] + "h" + c[2] + "v" + c[3] + "h" + (-c[2]) + "z";
    }).join(""));
    svg.appendChild(land);
    var path = document.createElementNS(NS, "path");
    path.setAttribute("class", "path");
    path.setAttribute("d", r.waypoints.map(function (w, i) { return (i ? "L" : "M") + w[0] + " " + w[1]; }).join("") + "Z");
    svg.appendChild(path);
    // Routes go through every spawn point (since 3 Dec 2026), so long routes get smaller dots and a number on
    // every 10th point only.
    var dense = r.waypoints.length > 40;
    r.waypoints.forEach(function (w, i) {
      var c = document.createElementNS(NS, "circle");
      c.setAttribute("cx", w[0]); c.setAttribute("cy", w[1]); c.setAttribute("r", dense ? 0.8 : 1.4); c.setAttribute("class", "wp");
      svg.appendChild(c);
      if (dense && i % 10 !== 0) return;
      var t = document.createElementNS(NS, "text");
      t.setAttribute("x", w[0]); t.setAttribute("y", w[1]); t.setAttribute("class", "wpn");
      t.textContent = String(i + 1);
      svg.appendChild(t);
    });
    return svg;
  }

  function renderRoutes(s) {
    placeholder($("routesBody"));
    Promise.all([loadRoutes(), loadArt()]).then(function (got) {
      var rd = got[0], art = got[1], anyZone = false;
      var wrap = $("routesWrap"), box = $("routesBody");
      if (!wrap || !box) return;
      if (!rd || !(rd.routes || []).length) { wrap.hidden = true; return; }
      wrap.hidden = false;
      box.textContent = "";
      var rows = routeRows(rd, data, s, $("rProf").value, parseInt($("rSkill").value, 10) || 0);
      var help = mappingCard(rd.mapping);
      if (!rows.length) { box.appendChild(note("No routes match. Try Both professions or a higher skill.", "empty")); if (help) box.appendChild(help); return; }
      var t = makeTable([{ label: "Zone" }, { label: "Profession", hideSm: true }, { label: "Skill", num: true },
        { label: "Est. gold per hour", num: true }, { label: "Nodes per hour", num: true, hideSm: true }, { label: "Main nodes", hideSm: true }]);
      var shown = rows.slice(0, 12);
      if (routeFocus && !shown.some(function (x) { return x.route.id === routeFocus; })) {   // picked in the search box
        shown = shown.concat(rows.filter(function (x) { return x.route.id === routeFocus; }));
      }
      shown.forEach(function (x) {
        var r = x.route;
        var main = Object.keys(r.mix).slice(0, 3).map(function (n) { return n + " " + Math.round(r.mix[n] * 100) + "%"; }).join(", ");
        var zoneCell = r.community ? (function () { var c = el("span", r.zone); c.appendChild(el("div", "Mapped by players", "rtier mbp")); return c; })() : r.zone;
        var tr = addRow(t, [zoneCell, r.profession, r.skill, el("span", formatGold(x.perHour), "pos"), r.nodes_per_hour, main]);
        tr.className = "route-row";
        tr.dataset.route = r.id;
        var zpic = zoneArt(art, r.zone);   // the zone's in-game map, dim behind the row (1.9)
        if (zpic) { tr.classList.add("dng-art"); tr.style.setProperty("--art", "url(\"" + zpic + "\")"); anyZone = true; }
        tr.title = "Click for the map and waypoints";
        keyRow(tr);
        tr.addEventListener("click", function () {
          var next = tr.nextSibling;
          if (next && next.classList && next.classList.contains("route-detail-row")) { next.remove(); routesOpen = null; return; }
          routesOpen = r.id;
          var dtr = el("tr", null, "route-detail-row");
          var td = el("td");
          td.colSpan = 6;
          if (zpic) {   // the zone first, fading back as the map comes up
            td.classList.add("dng-open");
            td.style.setProperty("--art", "url(\"" + zpic + "\")");
            requestAnimationFrame(function () { requestAnimationFrame(function () { td.classList.add("dng-faded"); }); });
          }
          var d = el("div", null, "route-detail");
          d.appendChild(routeMap(rd, r));
          var side = el("div");
          side.appendChild(el("p", r.waypoints.length + " waypoints, a " + Math.round(r.length) + "-yard loop (about " + r.loop_minutes +
            " minutes). Worth about " + formatGold(x.perNode) + " per node here." +
            (r.skill_all > r.skill ? " Some nodes need skill " + r.skill_all + "." : ""), "hint"));
          if (x.unpriced.length) side.appendChild(note("Not listed at this house, counted as 0: " + x.unpriced.join(", ") + ".", "warn"));
          // In game: Margin Tools runs the route itself (gold arrow, minimap and world map), no other addons needed.
          var cmd = "/margin route " + r.id;
          var play = el("div", null, "route-code");
          play.appendChild(el("div", "Follow it in game with Margin Tools", "route-code-title"));
          var line = el("div", null, "route-code-line");
          line.appendChild(el("code", cmd));
          line.appendChild(button("Copy", "navbtn", function (e) {
            try { navigator.clipboard.writeText(cmd); e.target.textContent = "Copied"; } catch (err) { /* select it by hand */ }
          }));
          play.appendChild(line);
          if (r.community) play.appendChild(el("p", "Built from " + r.spots + " spawn spots players recorded. It arrives in Margin Tools with its next update.", "hint"));
          var how = el("p", null, "hint");
          how.appendChild(document.createTextNode("Paste it in chat: a gold arrow leads you from area to area, and the route shows on your minimap and world map. "));
          var get = el("a", "Get Margin Tools");
          get.href = "https://www.curseforge.com/wow/addons/margintools";
          get.target = "_blank";
          get.rel = "noopener";
          how.appendChild(get);
          how.appendChild(document.createTextNode(" (free)."));
          play.appendChild(how);
          side.appendChild(play);
          var more = el("details", null, "route-tomtom");
          more.appendChild(el("summary", "Using TomTom instead?"));
          var ta = el("textarea");
          ta.readOnly = true;
          ta.value = tomtomLines(r);
          ta.setAttribute("aria-label", "TomTom waypoint commands");
          more.appendChild(el("label", "TomTom waypoints: paste the lines in game chat one at a time, or use a macro.", "field"));
          more.appendChild(ta);
          more.appendChild(button("Copy waypoints", "navbtn", function (e) {
            ta.select();
            try { navigator.clipboard.writeText(ta.value); e.target.textContent = "Copied"; } catch (err) { document.execCommand("copy"); }
          }));
          side.appendChild(more);
          d.appendChild(side);
          td.appendChild(d);
          dtr.appendChild(td);
          tr.parentNode.insertBefore(dtr, tr.nextSibling);
        });
      });
      box.appendChild(t.wrap);
      if (anyZone) box.appendChild(note("Zone maps \u00a9 Blizzard Entertainment, shown under Blizzard's fansite terms.", "hint"));
      if (help) box.appendChild(help);
    });
  }

  var gatherChip = null;
  function gatherPhone() { try { return window.matchMedia("(max-width: 640px)").matches; } catch (e) { return false; } }
  function drawGather(s, hist, anyHist) {
    var box = $("gatherBody");
    box.textContent = "";
    var res = gatherRows(data, s, hist, Date.now());
    if (!hist) {
      box.appendChild(note(anyHist && anyHist.house && anyHist.times && anyHist.times.length > 1
        ? "Trend arrows only show for " + houseName(anyHist.house) + ((data.rulesets || []).length > 1 ? " (" + rulesetName(anyHist.ruleset !== undefined ? anyHist.ruleset : baseRuleset) + ")" : "") + ", the house with price history."
        : "Trend arrows appear after a few days of price history."));
    }
    var shown = 0;
    // Phones, all types, no search (12/17/2026): one type at a time, picked with chips, instead of seven tables
    // stacked 12,000 px deep. A search or a type picked in "Show" lists as before.
    var withRows = res.sections.filter(function (sec) { return sec.rows.length; });
    var chips = gatherPhone() && !$("gSection").value && !$("gSearch").value.trim() && withRows.length > 1;
    if (chips) {
      if (!withRows.some(function (sec) { return sec.name === gatherChip; })) gatherChip = withRows[0].name;
      var bar = el("div", null, "gchips");
      bar.setAttribute("role", "tablist");
      bar.setAttribute("aria-label", "Type");
      withRows.forEach(function (sec) {
        var on = sec.name === gatherChip;
        var c = button(sec.name, "gchip" + (on ? " on" : ""), function () {
          gatherChip = sec.name;
          drawGather(s, hist, anyHist);
          var nb = document.querySelector(".gchips");
          if (nb && nb.getBoundingClientRect().top < 0) nb.scrollIntoView({ block: "start" });
        });
        c.setAttribute("role", "tab");
        c.setAttribute("aria-selected", on ? "true" : "false");
        bar.appendChild(c);
      });
      box.appendChild(bar);
      var onChip = bar.querySelector(".gchip.on");
      if (onChip && onChip.scrollIntoView && bar.scrollWidth > bar.clientWidth) bar.scrollLeft = Math.max(0, onChip.offsetLeft - 16);
    }
    res.sections.forEach(function (sec) {
      if (!sec.rows.length) return;
      if (chips && sec.name !== gatherChip) return;
      shown += sec.rows.length;
      if (!chips) box.appendChild(el("h3", sec.name, "sub-h fold"));
      var t = makeTable([{ label: "Item" }, { label: "Price each", num: true }, { label: "Listed", num: true, hideSm: true },
        { label: "7-day trend", hideSm: true }, { label: "Best use" }]);
      t.wrap.classList.add("gtab");
      sec.rows.forEach(function (r) {
        var name = nameBlock(r.name, r.id);
        if (r.used) name.appendChild(el("div", "Used in " + r.used + (r.used === 1 ? " recipe" : " recipes") + " on Margin", "rtier"));
        if (r.price !== null && r.listings < SCARCE) name.appendChild(el("span", "Thin market (" + r.listings + " listed)", "badge"));
        var trend = "-";
        if (r.trend) {
          var pctText = Math.abs(Math.round(r.trend.change * 100)) + "%";
          trend = el("span", r.trend.dir === "up" ? "▲ " + pctText : (r.trend.dir === "down" ? "▼ " + pctText : "→ steady"), "trend-" + r.trend.dir);
        }
        var best = el("div", null, "bestuse");
        if (r.best) {
          best.appendChild(el("div", r.best.label));
          best.appendChild(el("small", "+" + formatGold(r.gain) + " each vs selling raw · needs " + r.best.note, "pos"));
        } else {
          best.appendChild(el("div", r.price === null ? "-" : "Sell raw"));
          if (r.price !== null && r.options.length) best.appendChild(el("small", "Pays more than: " + r.options[0].label));
        }
        addRow(t, [withIcon(r.id, qualityOf(r.id), name, r.name, kindIcon(sec.name)), r.price === null ? "Not listed" : formatGold(r.price), r.price === null ? 0 : r.listings, trend, best]);
      });
      box.appendChild(t.wrap);
    });
    if (!shown) box.appendChild(note("Nothing matches. Try clearing the search or choosing All types.", "empty"));
  }

  function saveSession() { saveObj("margin-gather-session", session); }
  function renderSession(s) {
    var box = $("sessionBody");
    box.textContent = "";
    if (!session.items || typeof session.items !== "object") session.items = {};

    // Paste a session code from the Margin Tools addon (it replaces the session below).
    var paste = el("div", null, "session-add save");
    var codeLabel = el("label", "Session code from the Margin Tools addon (optional)", "field grow");
    var code = el("input");
    code.type = "text"; code.placeholder = "MT1:Felwood:42:3358*38,3821*21"; code.spellcheck = false;
    codeLabel.appendChild(code);
    paste.appendChild(codeLabel);
    paste.appendChild(button("Load code", "navbtn", function () {
      var parsed = parseSessionCode(code.value);
      if (!parsed) { msg.textContent = "That doesn't look like a session code. In game, open the gold window, click +, then Copy session code."; return; }
      session = { items: parsed.items, minutes: parsed.minutes, zone: parsed.zone };
      saveSession();
      render();
    }));
    box.appendChild(paste);

    var add = el("div", null, "session-add");
    var pickLabel = el("label", "Item you gathered", "field grow");
    var pick = el("input");
    pick.type = "text"; pick.setAttribute("list", "gatherItems"); pick.placeholder = "Click for a list, or type";
    pickLabel.appendChild(pick);
    var countLabel = el("label", "How many", "field");
    var count = el("input");
    count.type = "number"; count.min = "1"; count.step = "1"; count.placeholder = "0";
    countLabel.appendChild(count);
    var addBtn = button("Add", "navbtn primary", function () {
      var id = gatherNames[pick.value.trim().toLowerCase()];
      var n = Math.floor(parseFloat(count.value) || 0);
      if (!id || n <= 0) { msg.textContent = "Pick an item from the list and enter how many you gathered."; return; }
      session.items[id] = (session.items[id] || 0) + n;
      saveSession();
      render();
    });
    add.appendChild(pickLabel);
    add.appendChild(countLabel);
    add.appendChild(addBtn);
    box.appendChild(add);
    var msg = el("p", "", "hint");
    box.appendChild(msg);
    pick.addEventListener("click", function () { try { if (pick.showPicker) pick.showPicker(); } catch (e) { /* typing works too */ } });

    var t = sessionTotals(data, s, session);
    var minutesLabel = el("label", "Minutes spent farming", "field");
    var minutes = el("input");
    minutes.type = "number"; minutes.min = "0"; minutes.step = "1"; minutes.placeholder = "e.g. 45";
    minutes.value = session.minutes > 0 ? String(session.minutes) : "";
    minutes.addEventListener("change", function () {
      session.minutes = Math.max(0, Math.floor(parseFloat(minutes.value) || 0));
      saveSession();
      render();
    });
    minutesLabel.appendChild(minutes);
    box.appendChild(minutesLabel);

    if (t.lines.length) {
      var stats = el("div", null, "stats");
      stats.style.marginTop = "14px";
      stats.appendChild(stat("Worth (after the cut)", formatGold(t.total)));
      stats.appendChild(stat("Gold per hour", t.perHour === null ? "Add minutes" : formatGold(t.perHour), t.perHour === null ? "" : "pos"));
      box.appendChild(stats);
      if (t.unpriced.length) box.appendChild(note("Not listed at this house, so counted as 0: " + t.unpriced.join(", ") + ".", "warn"));
      var table = makeTable([{ label: "Item" }, { label: "How many", num: true }, { label: "Each", num: true, hideSm: true }, { label: "Total", num: true }, { label: "" }]);
      t.lines.forEach(function (l) {
        var qty = el("input", null, "qty");
        qty.type = "number"; qty.min = "0"; qty.step = "1"; qty.value = String(l.count);
        qty.setAttribute("aria-label", "Number of " + l.name);
        qty.addEventListener("change", function () {
          var n = Math.max(0, Math.floor(parseFloat(qty.value) || 0));
          if (n > 0) session.items[l.id] = n; else delete session.items[l.id];
          saveSession();
          render();
        });
        var rm = button("Remove", "link-btn", function () { delete session.items[l.id]; saveSession(); render(); });
        addRow(table, [l.name, qty, formatGold(l.each), formatGold(l.total), rm]);
      });
      box.appendChild(table.wrap);

      var saveRow = el("div", null, "session-add save");
      var nameLabel = el("label", "Name this session to compare it later", "field grow");
      var label = el("input");
      label.type = "text"; label.placeholder = "e.g. Felwood herbs"; label.maxLength = 60;
      if (session.zone) label.value = session.zone;
      nameLabel.appendChild(label);
      saveRow.appendChild(nameLabel);
      saveRow.appendChild(button("Save session", "navbtn", function () {
        if (t.perHour === null) { msg.textContent = "Enter the minutes you spent first, so the session has a gold per hour."; return; }
        savedSessions.list.unshift({ name: label.value.trim() || "Session", perHour: t.perHour, total: t.total, minutes: session.minutes, at: Date.now() });
        savedSessions.list = savedSessions.list.slice(0, 30);
        saveObj("margin-gather-saved", savedSessions);
        render();
      }));
      saveRow.appendChild(button("Clear", "navbtn", function () { session = { items: {}, minutes: 0 }; saveSession(); render(); }));
      box.appendChild(saveRow);
    } else {
      box.appendChild(note("Add what you gathered and how long it took to see what the session was worth per hour at this house's prices."));
    }

    if (savedSessions.list.length) {
      box.appendChild(el("h3", "Saved sessions", "sub-h fold"));
      var st = makeTable([{ label: "Session" }, { label: "Gold per hour", num: true }, { label: "Worth", num: true, hideSm: true }, { label: "Saved", hideSm: true }, { label: "" }]);
      savedSessions.list.forEach(function (x, i) {
        var rm = button("Remove", "link-btn", function () {
          savedSessions.list.splice(i, 1);
          saveObj("margin-gather-saved", savedSessions);
          render();
        });
        addRow(st, [x.name, el("span", formatGold(x.perHour), "pos"), formatGold(x.total) + " in " + x.minutes + " min", mdy(new Date(x.at)), rm]);
      });
      box.appendChild(st.wrap);
      box.appendChild(note("Saved sessions keep the prices from when you saved them, so older ones may be out of date."));
    }
  }

  function setupGather(saved) {
    var gsel = $("gSection");
    ((data.gather && data.gather.sections) || []).forEach(function (sec) {
      var o = el("option", sec.name);
      o.value = sec.name;
      gsel.appendChild(o);
    });
    gsel.value = saved.gSection && Array.prototype.some.call(gsel.options, function (o) { return o.value === saved.gSection; }) ? saved.gSection : "";
    $("gBasis").value = saved.gBasis || "p25";
    var cutPct = saved.gCut !== undefined ? Math.round(saved.gCut * 100) : Math.round((data.ah_cut || 0.05) * 100);
    $("gAh").value = cutPct === 15 ? "15" : "5";
    followCut();
    var datalist = $("gatherItems");
    datalist.textContent = "";
    gatherNames = {};
    ((data.gather && data.gather.sections) || []).forEach(function (sec) {
      sec.items.forEach(function (item) {
        var name = (data.names || {})[String(item.id)] || item.name;
        if (!name || gatherNames[name.toLowerCase()]) return;
        gatherNames[name.toLowerCase()] = String(item.id);
        var o = document.createElement("option");
        o.value = name;
        datalist.appendChild(o);
      });
    });
    ["gSection", "gBasis", "gAh"].forEach(function (id) { $(id).addEventListener("change", render); });
    $("gSearch").addEventListener("input", render);
    try {   // turning a phone or resizing across 640 px: chips on or off
      var mq = window.matchMedia("(max-width: 640px)"), redraw = function () { if (activeSection === "gathering") render(); };
      if (mq.addEventListener) mq.addEventListener("change", redraw); else if (mq.addListener) mq.addListener(redraw);
    } catch (e) { /* older browsers: as before */ }
    $("rProf").addEventListener("change", render);
    $("dSplit").addEventListener("change", render);
    $("dLevel").addEventListener("input", render);
    $("rSkill").addEventListener("input", render);
  }

  // ---- section: Vendor Flips
  var flipsPromise = null, flipsToken = 0;
  function loadFlips() {
    if (!flipsPromise) {
      flipsPromise = freshJson("flips.json")
        .then(function (r) { if (!r.ok) throw new Error("none"); return r.json(); })
        .catch(function () { return null; });
    }
    return flipsPromise;
  }
  var dungeonsPromise = null;
  function loadDungeons() {
    if (!dungeonsPromise) {
      dungeonsPromise = freshJson("dungeons.json")
        .then(function (r) { if (!r.ok) throw new Error("none"); return r.json(); })
        .catch(function () { return null; });
    }
    return dungeonsPromise;
  }
  // "Verified on Forever": what players' uploads have confirmed (verified.json, from the hourly update).
  // Shown only once there's enough of it to mean something.
  var verifiedPromise = null;
  function loadVerified() {
    if (!verifiedPromise) {
      verifiedPromise = freshJson("verified.json")
        .then(function (r) { return r.ok ? r.json() : null; })
        .catch(function () { return null; });
    }
    return verifiedPromise;
  }
  // Dungeon loading screens (1.9, 12/18/2026, option B): art/dungeons.json maps a dungeon (without its wing) to its
  // picture in art/. A row shows it dimmed behind the numbers; opening a dungeon shows it in full, then it fades back
  // as the drops come up. No file, no pictures: the table is as before.
  var artPromise = null;
  function loadArt() {
    if (!artPromise) {
      artPromise = freshJson("art/dungeons.json")
        .then(function (r) { return r.ok ? r.json() : null; })
        .catch(function () { return null; });
    }
    return artPromise;
  }
  function dungeonArt(art, name) {
    var base = String(name).split(":")[0];
    // players' runs name some dungeons as the game does ("Deadmines" for The Deadmines, 12/25/2026)
    var file = art && art.files && (art.files[base] || art.files["The " + base.replace(/^Stormwind /, "")]);   // (and "Stormwind Stockade")
    return file && /^[a-z0-9-]+\.(jpg|webp|png)$/.test(file) ? "art/" + file : null;
  }
  function zoneArt(art, zone) {
    var file = art && art.zones && art.zones[zone];
    return file && /^[a-z0-9-]+\.(jpg|webp|png)$/.test(file) ? "art/" + file : null;
  }
  // Fetched a moment before Dungeons or Routes opens, as the mouse comes to rest on its tab or a finger touches it, so
  // they don't come in after the rows (12/21/2026). Until 12/27/2026 every first visit fetched them all, 1.7 of its 2.5 MB,
  // and one visit in ten opens either. Only the ones that list opens with; not in the light theme (it shows none) or
  // when the browser asks to save data.
  var artAhead = {};
  function fetchArtAhead(sec) {
    var net = navigator.connection;
    if (artAhead[sec] || !pageReady || (!window.MarginLook && document.documentElement.getAttribute("data-theme") === "light")) return;
    if (net && (net.saveData || /2g/.test(net.effectiveType || ""))) return;
    artAhead[sec] = [];
    var ask = function (u) { var i = new Image(); i.decoding = "async"; i.src = u; return i; };
    if (window.MarginLook) {   // (the page itself says which ones it opens with)
      window.MarginLook.ahead(sec).then(function (urls) { artAhead[sec] = urls.map(ask); }).catch(function () { artAhead[sec] = null; });
      return;
    }
    Promise.all([loadArt(), sec === "routes" ? loadRoutes() : loadDungeons()]).then(function (got) {
      var art = got[0], urls = {}, s = currentSettings();
      if (!art || !got[1]) { artAhead[sec] = null; return; }
      if (sec === "routes") routeRows(got[1], data, s, $("rProf").value, parseInt($("rSkill").value, 10) || 0).slice(0, 12).forEach(function (x) { urls[zoneArt(art, x.route.zone)] = 1; });
      else (dungeonRows(got[1], activeRuleset + ":" + s.house, 0, 0, {}) || []).forEach(function (r) { urls[dungeonArt(art, r.d.name)] = 1; });
      delete urls["null"];
      artAhead[sec] = Object.keys(urls).map(ask);
    }).catch(function () { artAhead[sec] = null; /* an extra: the lists still fetch their own */ });
  }
  // which(): the section this button would open
  function artOnTheWay(b, which) {
    var t = null, go = function () { var sec = which(); if (sec === "routes" || sec === "dungeons") fetchArtAhead(sec); };
    b.addEventListener("pointerenter", function () { clearTimeout(t); t = setTimeout(go, 80); });   // (not when only passing over it)
    b.addEventListener("pointerleave", function () { clearTimeout(t); });
    b.addEventListener("pointerdown", go);
  }
  // A small green check with its details on hover (and on focus, for keyboards and taps).
  function verifiedMark(text) {
    var m = el("span", "\u2713", "vmark");
    m.setAttribute("aria-label", text);
    m.tabIndex = 0;
    m.addEventListener("click", function (e) { e.stopPropagation(); m.classList.toggle("open"); });
    m.appendChild(el("span", text, "vtip"));
    return m;
  }
  function renderDungeons(s) {
    placeholder($("dungeonsBody"));
    Promise.all([loadDungeons(), loadVerified(), loadArt()]).then(function (got) {
      var dj = got[0], vd = (got[1] && got[1].dungeons) || {}, art = got[2], anyArt = false;
      var box = $("dungeonsBody");
      box.textContent = "";
      if (!dj) { box.appendChild(note("The dungeon table fills in after the next hourly update. Check back soon.", "empty")); return; }
      var rows = dungeonRows(dj, activeRuleset + ":" + s.house, parseInt($("dSplit").value, 10) || 0, parseInt($("dLevel").value, 10) || 0, vd);
      if (!rows) { box.appendChild(note("No dungeon values for this auction house yet. They appear after the next hourly update.", "empty")); return; }
      if (!rows.length) { box.appendChild(note("No dungeons at or below that level.", "empty")); return; }
      var t = makeTable([{ label: "Dungeon" }, { label: "Level", hideSm: true }, { label: "Clear time", num: true },
        { label: "Worth per clear", num: true, hideSm: true }, { label: "Each player", num: true, hideSm: true }, { label: "Gold per hour (each)", num: true }]);
      rows.forEach(function (r) {
        var name = el("div");
        var vr = vd[r.d.name];
        var vtext = vr && vr.runs >= VERIFY.runs && vr.players >= VERIFY.runPlayers ?
          vr.runs + " runs by " + vr.players + " Forever players" + (vr.real && vr.mins ? " \u00b7 " + Math.round(vr.mins) + " min a full clear" : "") : "";
        var nameLine = el("div", r.d.name, "rname");
        if (vtext) nameLine.appendChild(verifiedMark("Verified on Forever: " + vtext));
        name.appendChild(nameLine);
        name.appendChild(el("div", (r.d.players_only ? "New on Forever: from " + r.d.players_only + " players' clears" : r.d.mobs + " mobs") + " · split " + r.players + (r.players === 1 ? " way (solo)" : " ways"), "rtier"));
        var mins = r.minutes >= 60 ? Math.floor(r.minutes / 60) + "h " + (r.minutes % 60) + "m" : r.minutes + "m";
        var timeCell = el("span", r.real ? mins : "~" + mins);
        if (r.real) {
          timeCell.appendChild(el("span", "real", "hm-new"));
          timeCell.title = "Time and gold from " + (r.real.group || 3) + " full clears by Forever players with Margin Tools";
        } else {
          timeCell.title = "Estimates from the dungeon's mobs, until players record 3 full clears";
        }
        timeCell.setAttribute("data-sort-text", String(r.minutes).padStart(5, "0"));
        var tr = addRow(t, [name, r.d.levels, timeCell, formatGold(r.total / 10000), formatGold(r.each / 10000), el("span", formatGold(r.perHour / 10000), "pos")]);
        tr.dataset.dungeon = r.d.name;
        tr.className = "route-row";
        var pic = dungeonArt(art, r.d.name);
        if (pic) { tr.classList.add("dng-art"); tr.style.setProperty("--art", "url(\"" + pic + "\")"); anyArt = true; }
        tr.title = "Click for the most valuable drops";
        keyRow(tr);
        tr.addEventListener("click", function () {
          var next = tr.nextSibling;
          if (next && next.classList && next.classList.contains("route-detail-row")) { next.remove(); return; }
          var dtr = el("tr", null, "route-detail-row");
          var td = el("td");
          td.colSpan = 6;
          if (pic) {   // the loading screen first, fading back as the drops come up (a click's answer, not a load effect)
            td.classList.add("dng-open");
            td.style.setProperty("--art", "url(\"" + pic + "\")");
            requestAnimationFrame(function () { requestAnimationFrame(function () { td.classList.add("dng-faded"); }); });
          }
          if (vtext) td.appendChild(el("p", "\u2713 Verified on Forever: " + vtext + ".", "hint verified"));
          td.appendChild(el("p", "Per clear: drops sold at auction " + formatGold(r.ah / 10000) + " · vendor and soulbound items " +
            formatGold(r.vendor / 10000) + " · gold from mobs " + formatGold(r.gold / 10000) + ".", "hint"));
          var dt = makeTable([{ label: "Most valuable drops" }, { label: "Per clear", num: true }, { label: "Worth", num: true }]);
          r.top.forEach(function (x) {
            var meta = (dj.items || {})[String(x[0])] || ["Item " + x[0], 1];
            var nm = el("div");
            nm.appendChild(tipName(meta[0], x[0], "rname q" + Math.max(0, Math.min(5, meta[1]))));
            addRow(dt, [withIcon(x[0], meta[1], nm, meta[0], kindIcon("Gems")), x[1] >= 1 ? x[1].toFixed(1) : Math.round(x[1] * 100) + "% chance", formatGold(x[2] / 10000)]);
          });
          td.appendChild(dt.wrap);
          dtr.appendChild(td);
          tr.parentNode.insertBefore(dtr, tr.nextSibling);
        });
      });
      box.appendChild(t.wrap);
      if (anyArt) box.appendChild(note("Loading screens \u00a9 Blizzard Entertainment, shown under Blizzard's fansite terms.", "hint"));
      renderSoloFarms(dj, s);
    });
  }

  // ---- The weekly dungeon competition (12/19/2026): competition.json, edited by hand, off until Zach starts one.
  // { on, dungeon, prize: "500 gold", open_to: "Horde PvP parties for now", starts, ends: "2027-01-05T16:00:00Z", rules: ["..."] }. While it runs, a visit
  // shows a popup until it's closed (then gone on this device until the next one), and the Leaderboards page has the
  // rules on top. Anything missing or over: nothing shows.
  var compPromise = null, compShown = false, compJump = false, COMP_KEY = "margin-competition";
  function loadCompetition() {
    if (!compPromise) {
      compPromise = freshJson("competition.json").then(function (r) { return r.ok ? r.json() : null; })
        .catch(function () { return null; });
    }
    return compPromise.then(function (c) {   // checked each time: one that ends while the page is open goes away
      if (!c || c.on !== true || !c.dungeon || !c.prize) return null;
      var from = Date.parse(c.starts), to = Date.parse(c.ends), now = Date.now();
      return from <= now && now < to ? c : null;   // (a date that can't be read is never true)
    });
  }
  function compEnds(c) {
    var d = new Date(c.ends), left = d.getTime() - Date.now();
    if (left < 86400000) return "Ends " + (d.toDateString() === new Date().toDateString() ? "today" : "tomorrow") + " at " +
      d.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
    return "Ends " + (left < 6.5 * 86400000 ? d.toLocaleDateString("en-US", { weekday: "long" }) : mdy(d));
  }
  var COMP_STEPS = ["Full party of five, at least two on Margin Tools with names turned on", "Clear the dungeon to its final boss", "Those two sync or upload the run"];
  function compSteps(c) {
    var ul = el("ul", null, "cp-steps");
    if (c.open_to) ul.appendChild(el("li", "Open to " + c.open_to));   // the prize is paid in game, so not to everyone
    COMP_STEPS.forEach(function (t) { ul.appendChild(el("li", t)); });
    return ul;
  }
  function compPopup() {
    if (compShown || region === "eu") return;   // (its prize is handed over in game, on the US servers)
    Promise.all([loadCompetition(), loadArt()]).then(function (got) {
      var c = got[0];
      if (!c || compShown) return;
      var id = c.dungeon + "|" + c.ends;
      try { if (localStorage.getItem(COMP_KEY) === id) return; } catch (e) { /* no storage: once per page load */ }
      if (activeSection === "dungeons" && activeDtab === "boards") return;   // the rules are already on the page
      if (document.querySelector(".bc-fly, .bc-counting, .k-land")) { setTimeout(compPopup, 500); return; }   // after the first-visit arrow
      var dlg = el("dialog", null, "cp");
      if (!dlg.showModal) return;   // a very old browser: the Leaderboards page still has it
      compShown = true;
      dlg.setAttribute("aria-labelledby", "cpTitle");
      dlg.tabIndex = -1;
      var pic = el("div", null, "cp-art"), file = dungeonArt(got[1], c.dungeon);
      if (file) pic.style.backgroundImage = "url(\"" + file + "\")"; else pic.classList.add("none");
      dlg.appendChild(pic);
      dlg.appendChild(button("\u00d7", "cp-x", function () { dlg.close(); }, "Close"));
      var body = el("div", null, "cp-body");
      body.appendChild(el("div", "Weekly competition", "cp-kick"));
      var h = el("h2", "Fastest party wins "); h.id = "cpTitle";
      h.appendChild(el("span", c.prize));
      body.appendChild(h);
      var p = el("p", "This week: ");
      p.appendChild(el("b", c.dungeon));
      p.appendChild(document.createTextNode(". " + compEnds(c) + "."));
      body.appendChild(p);
      body.appendChild(compSteps(c));
      var row = el("div", null, "cp-go");
      row.appendChild(button("How to enter", "navbtn primary", function () {
        dlg.close();
        activeSection = "dungeons"; activeDtab = "boards"; lb.d = ""; lb.span = "week"; lb.kind = "fast"; lb.who = "party";
        compJump = true;   // land on the rules, under the auction house picker for a new visitor
        render();
      }));
      row.appendChild(button("Not now", "navbtn", function () { dlg.close(); }));
      body.appendChild(row);
      dlg.appendChild(body);
      dlg.addEventListener("click", function (e) { if (e.target === dlg) dlg.close(); });   // outside the card
      dlg.addEventListener("close", function () {   // x, Not now, How to enter, Esc or outside: closed for this one
        try { localStorage.setItem(COMP_KEY, id); } catch (e) { /* private mode */ }
        dlg.remove();
      });
      document.body.appendChild(dlg);
      dlg.showModal();
      dlg.focus();   // on the card itself, not a ring round the x
    });
  }
  function compCard(c, art) {   // on top of the Leaderboards page
    var d = el("section", null, "comp"), file = dungeonArt(art, c.dungeon);
    if (file) { d.classList.add("pic"); d.style.setProperty("--art", "url(\"" + file + "\")"); }
    d.appendChild(el("div", "This week's competition", "cp-kick"));
    d.appendChild(el("h3", c.dungeon));
    var p = el("p", "The fastest full party wins ");
    p.appendChild(el("b", c.prize));
    p.appendChild(document.createTextNode(". " + compEnds(c) + "."));
    d.appendChild(p);
    d.appendChild(compSteps(c));
    d.appendChild(el("p", "Entering shows your party's character names on the leaderboards.", "cp-fine"));
    if (Array.isArray(c.rules) && c.rules.length) {
      var more = el("details"), ul = el("ul");
      more.appendChild(el("summary", "Full rules"));
      c.rules.forEach(function (t) { ul.appendChild(el("li", String(t))); });
      more.appendChild(ul);
      d.appendChild(more);
    }
    return d;
  }

  // ---- Dungeon leaderboards (1.9, 12/18/2026): leaderboards.json from players' uploaded full clears.
  // All dungeons first (each dungeon's record holders, best gold per hour first); pick one for its three boards.
  var lbPromise = null, lb = { d: "", span: "week", kind: "fast", who: "party" };
  function loadBoards() {
    if (!lbPromise) {
      lbPromise = freshJson("leaderboards.json").then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; });
    }
    return lbPromise;
  }
  function myRuns() {
    try { var a = JSON.parse(localStorage.getItem("margin-myruns") || "[]"); return Array.isArray(a) ? a : []; } catch (e) { return []; }
  }
  function lbClock(secs) {   // 41:12, or 1:56:00 past an hour (as the addon writes it)
    var h = Math.floor(secs / 3600), m = Math.floor(secs / 60) % 60, x = secs % 60, p = function (n) { return (n < 10 ? "0" : "") + n; };
    return h > 0 ? h + ":" + p(m) + ":" + p(x) : m + ":" + p(x);
  }
  function lbClass(c) { return c ? c.charAt(0) + c.slice(1).toLowerCase() : "-"; }
  function lbName(row, mine) {
    var span = el("span", row[0] || "A Margin player", row[0] ? "lb-name" : "lb-anon");
    if (mine) { span.textContent = row[0] ? row[0] + " (you)" : "You"; span.className = "lb-name"; }
    return span;
  }
  var LB_KINDS = [["fast", "Fastest clear", "Clear"], ["gph", "Gold per hour", "Gold per hour"], ["gold", "Gold in one run", "Gold"]];
  function lbValue(kind, v) { return kind === "fast" ? lbClock(v) : (kind === "gph" ? "~" : "") + formatGold(v / 10000) + (kind === "gph" ? "/hr" : ""); }
  // Parties and Guilds (12/20/2026): update_data.py lists a party once Blizzard knows all five, from any member's upload.
  var LB_WHO = [["party", "Parties"], ["guild", "Guilds"], ["", "Players"]];
  function hasParties(data) {
    return Object.keys((data && data.dungeons) || {}).some(function (d) { return ((data.dungeons[d].all || {}).party || []).length; });
  }
  function lbParty(r) {   // [guild, faction, ruleset, [[name, class], ...], seconds, start, uploads or clears]
    var d = el("div");
    d.appendChild(el("div", r[0] ? "<" + r[0] + ">" : "Mixed party", r[0] ? "lb-name" : "lb-anon"));   // <Guild>, as in the game (Zach, 12/23/2026)
    var m = el("div", null, "lb-party");
    (r[3] || []).forEach(function (p) {
      var cls = /^[A-Z]+$/.test(p[1] || "") ? p[1] : "";
      var k = "lb-p" + (cls ? " c-" + cls.toLowerCase() : "") + (p[0] ? "" : " lb-hid");
      if (p[0]) {   // a named character opens its armory page (12/20/2026): Forever characters are first-last, no realm
        var a = el("a", p[0], k);
        a.href = armoryUrl(p[0], /^EU\b/.test(r[2] || ""));
        a.target = "_blank";
        a.rel = "noopener";
        a.title = p[0] + " on the armory";
        a.addEventListener("click", function (e) { e.stopPropagation(); });   // (not the row's own click)
        m.appendChild(a);
      } else m.appendChild(el("span", cls ? lbClass(cls) : "A player", k));
    });
    d.appendChild(m);
    return d;
  }
  function armoryUrl(name, eu) {
    var slug = String(name).trim().toLowerCase().replace(/\s+/g, "-");
    return "https://worldofwarcraft.blizzard.com/" + (eu ? "en-gb/forever/eu" : "en-us/forever/us") + "/armory/character/" + encodeURIComponent(slug).replace(/%2D/gi, "-");
  }
  function lbSide(r) { return [r[1], r[2]].filter(Boolean).join(" \u00b7 "); }   // "Horde \u00b7 PvP", on hover
  function partyBoards(box, data, order, s) {
    var guild = lb.who === "guild", week = lb.span === "week";
    if (!lb.d) {   // every dungeon's fastest
      var t = makeTable([{ label: "Dungeon" }, { label: guild ? "Fastest guild" : "Fastest party" }, { label: "Clear", num: true }]);
      order.forEach(function (d) {
        var top = ((((data.dungeons[d.name] || {})[lb.span]) || {})[lb.who] || [])[0];
        var name = el("div");
        name.appendChild(el("div", d.name, "rname"));
        name.appendChild(el("div", d.levels || "", "rtier"));
        var tr = addRow(t, [name, top ? lbParty(top) : el("span", week ? "No full clears yet this week" : "No full clears yet", "lb-anon"),
          top ? el("span", lbClock(top[4]), "lb-val") : ""]);
        tr.className = "route-row";
        tr.title = "Open its board";
        tr.addEventListener("click", function () { lb.d = d.name; renderBoards(s); });
      });
      box.appendChild(t.wrap);
    } else {
      var rows = (((data.dungeons[lb.d] || {})[lb.span]) || {})[lb.who] || [];
      if (!rows.length) {
        box.appendChild(note("No " + (guild ? "guild" : "party") + " clears of " + lb.d + (week ? " yet this week. Run it with Margin Tools to be first." : " recorded yet."), "empty"));
      } else {
        var t2 = makeTable([{ label: "" }, { label: guild ? "Guild" : "Party" }, { label: guild ? "Best clear" : "Clear", num: true },
          guild ? { label: week ? "Clears this week" : "Clears", num: true, hideSm: true } : { label: "Date", num: true, hideSm: true }]);
        rows.forEach(function (r, i) {
          var tr = addRow(t2, [el("span", String(i + 1), i < 3 ? "lb-medal g" + (i + 1) : "lb-rank"), lbParty(r), el("span", lbClock(r[4]), "lb-val"),
            guild ? r[6] : mdy(new Date(r[5] * 1000))]);
          tr.title = [lbSide(r), guild ? "" : r[6] + (r[6] === 1 ? " upload" : " uploads agree")].filter(Boolean).join(" \u00b7 ");
        });
        box.appendChild(t2.wrap);
      }
    }
    box.appendChild(el("p", (guild ? "A guild run counts when the whole party is in the same guild." :
      "One of the five syncs or uploads the run, with \"Show me on the leaderboards\" on in Margin Tools.") +
      " The clock runs from the first one in to the last boss.", "muted lb-note"));
  }
  function renderBoards(s) {
    var box = $("boardsBody");
    if (!box) return;
    syncUrl(s);
    placeholder(box);
    Promise.all([loadBoards(), loadDungeons(), loadVerified(), loadCompetition(), loadArt()]).then(function (got) {
      var data = got[0], dj = got[1], vd = (got[2] && got[2].dungeons) || {};
      box.textContent = "";
      if (got[3]) {
        var comp = compCard(got[3], got[4]);
        box.appendChild(comp);
        if (compJump) { compJump = false; setTimeout(function () { comp.scrollIntoView({ block: "start" }); }, 0); }
      }
      if (!data || !data.dungeons) { box.appendChild(note("The leaderboards fill in after the next hourly update.", "empty")); return; }
      var order = (dungeonRows(dj, activeRuleset + ":" + s.house, 0, 0, vd) || []).map(function (r) { return r.d; });
      if (!order.length && dj && dj.dungeons) order = dj.dungeons.slice();
      var mine = {};
      myRuns().forEach(function (t) { mine[t] = true; });
      // the controls: one dungeon picker, This week / All-time, and when the week starts over
      var bar = el("div", null, "lb-bar");
      var sel = el("select", null, "lb-pick");
      sel.setAttribute("aria-label", "Dungeon");
      var all = el("option", "All dungeons"); all.value = ""; sel.appendChild(all);
      order.forEach(function (d) { var o = el("option", d.name + "  " + (d.levels || "")); o.value = d.name; sel.appendChild(o); });
      if (lb.d && order.every(function (d) { return d.name !== lb.d; })) lb.d = "";   // (a dungeon from an old link)
      sel.value = lb.d;
      sel.addEventListener("change", function () { lb.d = sel.value; renderBoards(s); });
      if (lb.d) {
        var back = button("< All dungeons", "lb-back", function () { lb.d = ""; renderBoards(s); });
        box.appendChild(back);
      }
      bar.appendChild(sel);
      var parties = !!got[3] || hasParties(data), who = parties ? lb.who : "";
      if (parties) {   // only players until there's a party to show
        var seg0 = el("div", null, "seg lb-who");
        LB_WHO.forEach(function (x) {
          var b = button(x[1], "seg-b" + (who === x[0] ? " on" : ""), function () { lb.who = x[0]; renderBoards(s); });
          b.setAttribute("aria-pressed", String(who === x[0]));
          seg0.appendChild(b);
        });
        bar.appendChild(seg0);
        bar.className += " lb-three";
      }
      var right = el("div", null, "lb-right");
      if (data.next) {   // on All-time its place stays, empty, so nothing beside it moves when you switch
        var hours = Math.max(1, Math.ceil((data.next * 1000 - Date.now()) / 3600000)), days = Math.ceil(hours / 24);
        var left = hours < 24 ? (hours === 1 ? "1 hour" : hours + " hours") : (days === 1 ? "1 day" : days + " days");
        right.appendChild(el("span", "Resets Tuesday \u00b7 " + left + " left", "lb-reset" + (lb.span === "week" ? "" : " lb-off")));
      }
      var seg = el("div", null, "seg");
      [["week", "This week"], ["all", "All-time"]].forEach(function (x) {
        var b = button(x[1], "seg-b" + (lb.span === x[0] ? " on" : ""), function () { lb.span = x[0]; renderBoards(s); });
        b.setAttribute("aria-pressed", String(lb.span === x[0]));
        seg.appendChild(b);
      });
      right.appendChild(seg);
      bar.appendChild(right);
      box.appendChild(bar);
      if (who) { partyBoards(box, data, order, s); return; }
      if (!lb.d) {   // every dungeon's record holders
        var t = makeTable([{ label: "Dungeon" }, { label: "Fastest clear" }, { label: "Gold per hour" }, { label: "Gold in one run", hideSm: true }]);
        order.forEach(function (d) {
          var b = (data.dungeons[d.name] || {})[lb.span] || {};
          var name = el("div");
          name.appendChild(el("div", d.name, "rname"));
          name.appendChild(el("div", d.levels || "", "rtier"));
          var cells = [name];
          var any = false;
          LB_KINDS.forEach(function (k) {
            var top = (b[k[0]] || [])[0];
            var c = el("div");
            if (top) {
              any = true;
              c.appendChild(lbName(top, mine[top[5]]));
              c.appendChild(el("div", lbValue(k[0], top[4]), "lb-val"));
            } else c.appendChild(el("span", "-", "lb-anon"));
            cells.push(c);
          });
          if (!any) cells = [name, el("span", lb.span === "week" ? "No full clears yet this week" : "No full clears yet", "lb-anon"), "", ""];
          var tr = addRow(t, cells);
          tr.className = "route-row";
          tr.title = "Open its boards";
          tr.addEventListener("click", function () { lb.d = d.name; renderBoards(s); });
        });
        box.appendChild(t.wrap);
        return;
      }
      // one dungeon: its three boards behind tabs
      var tabs = el("div", null, "lb-tabs");
      LB_KINDS.forEach(function (k) {
        var b = button(k[1], "lb-tab" + (lb.kind === k[0] ? " on" : ""), function () { lb.kind = k[0]; renderBoards(s); });
        b.setAttribute("aria-pressed", String(lb.kind === k[0]));
        tabs.appendChild(b);
      });
      box.appendChild(tabs);
      var kind = LB_KINDS.filter(function (k) { return k[0] === lb.kind; })[0];
      var rows = (((data.dungeons[lb.d] || {})[lb.span] || {})[lb.kind]) || [];
      if (!rows.length) {
        box.appendChild(note(lb.span === "week" ? "No full clears of " + lb.d + " yet this week. Run it with Margin Tools to be first." :
          "No full clears of " + lb.d + " recorded yet.", "empty"));
        return;
      }
      var t2 = makeTable([{ label: "" }, { label: "Player" }, { label: "Class", hideSm: true }, { label: "Group", hideSm: true },
        { label: "Market", hideSm: true }, { label: kind[2], num: true }, { label: "Date", num: true, hideSm: true }]);
      rows.forEach(function (r, i) {
        var rank = el("span", String(i + 1), i < 3 ? "lb-medal g" + (i + 1) : "lb-rank");
        var tr = addRow(t2, [rank, lbName(r, mine[r[5]]), lbClass(r[1]), r[2], r[3] || "-", el("span", lbValue(lb.kind, r[4]), "lb-val"), mdy(new Date(r[5] * 1000))]);
        if (mine[r[5]]) tr.classList.add("lb-me");
      });
      box.appendChild(t2.wrap);
    });
  }

  function dropsTable(dj, top) {
    var dt = makeTable([{ label: "Most valuable drops" }, { label: "Per run", num: true }, { label: "Worth", num: true }]);
    top.forEach(function (x) {
      var meta = (dj.items || {})[String(x[0])] || ["Item " + x[0], 1];
      var nm = el("div");
      nm.appendChild(tipName(meta[0], x[0], "rname q" + Math.max(0, Math.min(5, meta[1]))));
      addRow(dt, [withIcon(x[0], meta[1], nm, meta[0], kindIcon("Gems")), x[1] >= 1 ? x[1].toFixed(1) : Math.round(x[1] * 100) + "% chance", formatGold(x[2] / 10000)]);
    });
    return dt.wrap;
  }

  function renderSoloFarms(dj, s) {
    var box = $("soloBody");
    if (!box) return;
    box.textContent = "";
    var rows = soloFarmRows(dj, activeRuleset + ":" + s.house);
    if (!rows || !rows.length) { box.appendChild(note("Solo farms appear after the next hourly update.", "empty")); return; }
    var t = makeTable([{ label: "Farm" }, { label: "Worth per run", num: true }, { label: "Typical run", num: true, hideSm: true },
      { label: "Gold per hour", num: true }, { label: "Guides report", hideSm: true }]);
    rows.forEach(function (r) {
      var f = r.f;
      var name = el("div");
      name.appendChild(el("div", f.name, "rname"));
      name.appendChild(el("div", f["class"] + " · level " + f.level, "rtier"));
      var run = el("span", f.minutes ? "~" + f.minutes + "m" : "?");
      run.setAttribute("data-sort-text", String(f.minutes || 9999).padStart(5, "0"));
      var worth = f.needs_data ? el("span", "Needs run data", "rtier") : formatGold(r.total / 10000);
      var hour = r.perHour !== null ? el("span", formatGold(r.perHour / 10000), "pos") : el("span", "-");
      var tr = addRow(t, [name, worth, run, hour, f.reported || "-"]);
      tr.className = "route-row";
      tr.title = "Click for details";
      tr.addEventListener("click", function () {
        var next = tr.nextSibling;
        if (next && next.classList && next.classList.contains("route-detail-row")) { next.remove(); return; }
        var dtr = el("tr", null, "route-detail-row");
        var td = el("td");
        td.colSpan = 5;
        var bits = [];
        if (f.note) bits.push(f.note);
        if (f.reported) bits.push("Guides report: " + f.reported + " (" + f.source + ").");
        if (r.v) bits.push("Per run: drops sold at auction " + formatGold(r.v[1] / 10000) + " · vendor and soulbound items " +
          formatGold(r.v[2] / 10000) + " · gold from mobs " + formatGold(r.v[3] / 10000) + ".");
        td.appendChild(el("p", bits.join(" "), "hint"));
        if (r.v && r.v[4].length) td.appendChild(dropsTable(dj, r.v[4]));
        dtr.appendChild(td);
        tr.parentNode.insertBefore(dtr, tr.nextSibling);
      });
    });
    box.appendChild(t.wrap);
  }

  // ---- item icons and quality colours (icons.json, written by the hourly job)
  var iconData = { host: "", icons: {}, q: {} };
  // Data files: always the newest copy, but the browser asks "changed?" first, so an unchanged file costs a few bytes
  // instead of a full download (GitHub Pages answers with "not modified").
  // The files with prices in them have a European twin under eu/; the rest (icons, routes, art, leaderboards) is one set.
  var SIDED = /^(data|flips|dungeons|crates|raid|disenchant|turnover|sales|history|prices-\d+)\.json$|^(sales|history)\//;
  function freshJson(name) {
    if (region === "eu" && SIDED.test(name)) name = "eu/" + name;
    return early(name) || fetch(name, { cache: "no-cache" });
  }
  // What theme.js already asked for at the top of the page: taken once, so asking again later is a new request.
  function early(name) {
    var all = window.marginEarly, p = all && all[name];
    if (p) delete all[name];
    return p;
  }
  function loadIcons() {
    return freshJson("icons.json")
      .then(function (r) { if (!r.ok) throw new Error("none"); return r.json(); })
      .then(function (j) { if (j && j.icons) iconData = { host: j.host || "", icons: j.icons || {}, q: j.q || {} }; })
      .catch(function () { /* the page works without icons */ });
  }
  function qualityOf(id, fallback) {
    var q = iconData && iconData.q[String(id)];   // (none when the hourly job runs this without a page)
    return q === undefined ? (fallback === undefined ? 1 : fallback) : q;
  }
  // Icon square with a border in the item's quality colour, then the given content. Sorting uses the name.
  // fallbackSvg: shown when the item has no icon yet (recipes use their profession's icon).
  function withIcon(id, quality, content, sortName, fallbackSvg) {
    var wrap = el("div", null, "nm");
    if (sortName) wrap.setAttribute("data-sort-text", sortName);
    var box = el("span", null, "ii q" + Math.max(0, Math.min(5, quality)) + "b");
    if (id) {
      // The icon shows the item's tooltip too (Wowhead's script needs a link); a click does what the row does.
      box = tipName("", id, box.className);
      box.setAttribute("aria-hidden", "true");
      box.tabIndex = -1;
      box.addEventListener("click", function (e) { if (!e.ctrlKey && !e.metaKey && !e.shiftKey) e.preventDefault(); });
    }
    fillIcon(box, id, fallbackSvg);
    wrap.appendChild(box);
    wrap.appendChild(content);
    return wrap;
  }
  function fillIcon(box, id, fallbackSvg) {
    var path = id ? iconData.icons[String(id)] : null;
    function fallback() {
      if (!fallbackSvg) return;
      box.innerHTML = fallbackSvg;   // our own SVG from ICONS, never data from elsewhere
      box.classList.add("ii-prof");
    }
    if (path && /^https:\/\/render\.worldofwarcraft\.com\//.test(iconData.host)) {
      var img = document.createElement("img");
      img.src = iconData.host + path; img.alt = ""; img.loading = "lazy"; img.decoding = "async";
      img.addEventListener("error", function () { img.remove(); fallback(); });
      box.appendChild(img);
    } else fallback();
  }

  // Sell speed (turnover.json, from the hourly job): how quickly this item's listings usually disappear at a house.
  var turnover = null, pageReady = false;   // render only after init(): an early render would rewrite the link's hash
  // Sell speed and sold per day are extras on top of the prices: they load once the page has drawn, so they don't
  // hold up the first screen (most of all on phones), and the page redraws when they arrive.
  var turnoverPromise = null;
  function loadTurnover() {
    if (!turnoverPromise) {
      turnoverPromise = freshJson("turnover.json").then(function (r) { return r.ok ? r.json() : null; })
        .then(function (t) { turnover = t && t.houses; if (turnover) sideIn(); })
        .catch(function () { /* no sell speed yet */ });
    }
    return turnoverPromise;
  }
  function loadSideData() {
    var s = null;
    try { s = loadSales(currentSettings().house); } catch (e) { /* asked for again when something needs it */ }
    return Promise.all([loadTurnover(), s]);
  }
  // Sold per day comes one market at a time (sales/<ruleset>-<house>.json, about 30 KB; 12/18/2026: every page used
  // to download all twelve, about 300 KB). A market's file is fetched the first time something asks for it; where
  // the split files aren't published yet, the whole sales.json is used instead.
  var salesAsked = {}, salesWhole = null;
  function takeSales(t) {
    if (!(t && t.days && t.days.length)) return;
    // The last 14 days, which is all a page shows. A market's file has only those, the whole one has more, and every
    // market has to line up with the same days.
    var n = t.days.length, last = function (a) { return a && a.length === n ? a.slice(-14) : a; };
    if (!sales) sales = { days: last(t.days), hours: last(t.hours || []), houses: {} };
    Object.keys(t.houses || {}).forEach(function (k) {
      var rows = t.houses[k], out = {};
      Object.keys(rows).forEach(function (id) { out[id] = last(rows[id]); });
      sales.houses[k] = out;
    });
    sideIn();
  }
  function loadSales(house) {
    var key = ((data && data.ruleset) || 1) + ":" + house;   // (asked for before the prices are in, too: the opening)
    if (!house) return null;
    if (salesAsked[key]) return salesAsked[key];
    return salesAsked[key] = freshJson("sales/" + key.replace(":", "-") + ".json").then(function (r) {
      if (r.ok) return r.json();
      if (!salesWhole) salesWhole = freshJson("sales.json").then(function (w) { return w.ok ? w.json() : null; });
      return salesWhole;
    }).then(takeSales).catch(function () { /* no sales data yet */ });
  }

  // In words, or "". Only for what sells at least once a day: the hours come from listings that went away, which can't
  // tell a sale from someone taking theirs down, so the rarely sold read as "within an hour" too (12/27/2026).
  function speedText(itemId, house) {
    var h = turnover && itemId && turnover[(data.ruleset || 1) + ":" + house];
    var hours = h && h[String(itemId)];
    if (hours === undefined || hours === null || hours === "") return "";
    return hours >= 999 ? "Listings rarely sell" : hours < 1.5 ? "Listings usually sell within an hour or so" :
      hours <= 48 ? "Listings usually sell within about " + Math.round(hours) + " hours" :
      "Listings usually take about " + Math.round(hours / 24) + " days to sell";
  }

  // Sold per day (sales.json, from the hourly job): estimated units sold each day, per item and auction house.
  var sales = null;   // loaded by loadSideData()

  // {days, hours, series, avg} for one item at one house, or null. avg = sold per day over the last 7 days,
  // counting only the hours that were watched (a day with gaps would otherwise read low).
  function soldFor(itemId, house) {
    if (pageReady) loadSales(house);   // (another market than yours: fetched once, the page redraws when it's in)
    if (!sales || !itemId) return null;
    var h = sales.houses[(data.ruleset || 1) + ":" + house] || {};
    var series = h[String(itemId)] || null;
    var hours = sales.hours || [];
    var n = sales.days.length, from = Math.max(0, n - 7), units = 0, watched = 0;
    for (var i = from; i < n; i++) { units += series ? series[i] || 0 : 0; watched += hours[i] || 0; }
    if (watched < 12) return null;   // under half a day of data: too early to say
    return { days: sales.days, hours: hours, series: series || sales.days.map(function () { return 0; }), avg: units / watched * 24 };
  }
  function formatCount(v) { return v >= 100 ? Math.round(v).toLocaleString("en-US") : v >= 10 ? v.toFixed(0) : v >= 1 ? v.toFixed(1) : v > 0 ? "<1" : "0"; }
  // Dates, one way everywhere (8 Dec): 12/07/2026
  function pad2(n) { return (n < 10 ? "0" : "") + n; }
  function mdy(dt) { return pad2(dt.getMonth() + 1) + "/" + pad2(dt.getDate()) + "/" + dt.getFullYear(); }
  function shortDay(d) {
    var p = d.split("-");
    return p[1] + "/" + p[2] + "/" + p[0];
  }
  function soldBars(sd) {
    var NS = "http://www.w3.org/2000/svg", n = Math.min(14, sd.days.length), start = sd.days.length - n;
    var vals = sd.series.slice(start), hi = Math.max.apply(null, vals.concat([1]));
    var svg = document.createElementNS(NS, "svg");
    svg.setAttribute("viewBox", "0 0 " + (n * 10) + " 30");
    svg.setAttribute("class", "spark sold-bars");
    svg.setAttribute("aria-hidden", "true");
    vals.forEach(function (v, i) {
      var hgt = Math.max(v > 0 ? 2 : 0.6, v / hi * 28);
      var rect = document.createElementNS(NS, "rect");
      rect.setAttribute("x", String(i * 10 + 1.5)); rect.setAttribute("width", "7");
      rect.setAttribute("y", String(30 - hgt)); rect.setAttribute("height", String(hgt)); rect.setAttribute("rx", "1.2");
      rect.setAttribute("fill", "currentColor");
      if ((sd.hours[start + i] || 0) < 20) rect.setAttribute("opacity", "0.45");   // part of the day not watched
      var t = document.createElementNS(NS, "title");
      t.textContent = shortDay(sd.days[start + i]) + ": " + v + " sold" + ((sd.hours[start + i] || 0) < 20 ? " (partly tracked)" : "");
      rect.appendChild(t);
      svg.appendChild(rect);
    });
    return svg;
  }
  function salesBlock(r, s) {
    var box = el("div", null, "hist");
    box.appendChild(el("div", "Sold per day (estimated)", "hist-title"));
    var items = [];
    if (r.itemId) items.push({ id: r.itemId, name: r.name + " (what it makes)" });
    r.reagents.forEach(function (g) { if (g.source === "auction") items.push({ id: g.id, name: g.name }); });
    if (!sales) { box.appendChild(note("Sales tracking is just starting. Daily counts appear here after about half a day.")); return box; }
    var shown = 0;
    items.forEach(function (it) {
      var sd = soldFor(it.id, s.house);
      if (!sd) return;
      shown++;
      var row = el("div", null, "hrow");
      row.appendChild(el("span", it.name, "hname"));
      row.appendChild(soldBars(sd));
      var last = sd.series[sd.series.length - 1] || 0, prev = sd.series.length > 1 ? sd.series[sd.series.length - 2] || 0 : null;
      row.appendChild(el("span", "~" + formatCount(sd.avg) + " a day · today " + last + (prev === null ? "" : ", yesterday " + prev), "htext"));
      box.appendChild(row);
    });
    if (!shown) box.appendChild(note("Not enough sales data for these items yet."));
    else box.appendChild(note("Listings that left the auction house before running out of time, counted each hour. Cancelled listings look the same as sales, so treat these as a guide. Days run midnight to midnight Pacific; faded bars are days with gaps in the data."));
    return box;
  }

  function nameBlock(name, id, extraClass) {
    var block = el("div");
    var cls = "rname q" + Math.max(0, Math.min(5, qualityOf(id))) + (extraClass ? " " + extraClass : "");
    var n = id ? tipName(name, id, cls) : el("div", name, cls);
    if (id) {
      // A click still does what the row does (open its details); the link is only there for the hover tooltip.
      n.addEventListener("click", function (e) { if (!e.ctrlKey && !e.metaKey && !e.shiftKey) e.preventDefault(); });
      n.style.display = "block";
    }
    block.appendChild(n);
    return block;
  }
  // Item tooltips like in game, from Wowhead's free tooltip script (as on most WoW fan sites). It shows a tooltip
  // when you hover a link to an item's Wowhead page, so item names are links to their Forever page.
  function wowheadItem(id) { return "https://www.wowhead.com/forever/item=" + id; }
  function tipName(name, id, cls) {
    var a = document.createElement("a");
    a.href = wowheadItem(id);
    a.target = "_blank"; a.rel = "noopener noreferrer";
    a.className = "tip" + (cls ? " " + cls : "");
    a.textContent = name;
    return a;
  }
  window.whTooltips = { colorLinks: false, iconizeLinks: false, renameLinks: false };
  (function () {
    var s = document.createElement("script");
    s.src = "https://wow.zamimg.com/js/tooltips.js";
    s.async = true;
    document.head.appendChild(s);
  })();

  // Coins: "1g 15s 85c" in the page becomes 1 [gold] 15 [silver] 85 [copper]. The letters stay in the page text
  // (hidden behind the coin), so sorting, copying and screen readers still get "1g 15s 85c".
  var COIN_RE = /(\d[\d,]*)([gsc])(?![A-Za-z])/g;
  var NO_COINS = { SCRIPT: 1, STYLE: 1, TEXTAREA: 1, INPUT: 1, OPTION: 1, SELECT: 1, CODE: 1, TITLE: 1 };
  function coinify(root) {
    if (!root || root.nodeType !== 1 && root.nodeType !== 3) return;
    var base = root.nodeType === 3 ? root.parentNode : root;
    if (!base || !base.isConnected) return;   // already taken off the page (a redraw beat us to it): nothing to do
    var walker = document.createTreeWalker(base, NodeFilter.SHOW_TEXT, {
      acceptNode: function (n) {
        COIN_RE.lastIndex = 0;
        if (!COIN_RE.test(n.nodeValue)) return NodeFilter.FILTER_SKIP;   // most text has no price: the quick look first
        for (var p = n.parentNode; p && p !== document.body; p = p.parentNode) {
          if (NO_COINS[p.nodeName] || (p.classList && (p.classList.contains("cn") || p.classList.contains("no-coins")))) return NodeFilter.FILTER_REJECT;
        }
        return NodeFilter.FILTER_ACCEPT;
      }
    });
    var nodes = [];
    while (walker.nextNode()) nodes.push(walker.currentNode);
    nodes.forEach(function (n) {
      if (!n.parentNode) return;
      var text = n.nodeValue, frag = document.createDocumentFragment(), last = 0, m;
      var words = /[a-z]{2}/i.test(text);   // in a sentence a number and its coin stay on one line
      COIN_RE.lastIndex = 0;
      while ((m = COIN_RE.exec(text))) {
        frag.appendChild(document.createTextNode(text.slice(last, m.index) + (words ? "" : m[1])));
        var coin = document.createElement("i");
        coin.className = "cn " + m[2];
        coin.textContent = m[2];
        if (words) { var both = document.createElement("span"); both.style.whiteSpace = "nowrap"; both.textContent = m[1]; both.appendChild(coin); frag.appendChild(both); }
        else frag.appendChild(coin);
        last = m.index + m[0].length;
      }
      frag.appendChild(document.createTextNode(text.slice(last)));
      n.parentNode.replaceChild(frag, n);
    });
  }

  // Fold-away headings: tap a section heading (Vendor flips, Market movers, Solo farms, ...) to hide what's under it,
  // up to the next heading of the same level. Remembered per device. Works for headings drawn later too.
  var FOLD_SEL = ".group-h, h2.sub-h, h3.fold";
  var folded = {};
  try { folded = JSON.parse(localStorage.getItem("margin-folded") || "{}") || {}; } catch (e) { folded = {}; }
  function foldKey(h) {
    if (!h.dataset.fold) h.dataset.fold = h.textContent.trim();
    var sec = h.closest(".section");
    return (sec ? sec.id : "") + ":" + h.dataset.fold;
  }
  // A heading's explanation (the small print right under it) waits behind a "?" on the heading.
  function tuckHint(h) {
    var n = h.nextElementSibling;
    if (!n || n.tagName !== "P" || !n.classList.contains("hint") || h.querySelector(".hq")) return;
    n.classList.add("tucked");
    var q = el("button", "?", "hq");
    q.type = "button";
    q.setAttribute("aria-label", "What is this?");
    q.setAttribute("aria-expanded", "false");
    q.addEventListener("click", function (e) {
      e.stopPropagation();
      var open = !h.classList.contains("hint-open");
      h.classList.toggle("hint-open", open);
      q.setAttribute("aria-expanded", String(open));
    });
    h.appendChild(q);
  }
  function applyFold(h) {
    foldKey(h);   // (names it before the "?" joins its text)
    if (h.classList.contains("group-h") || h.classList.contains("sub-h")) tuckHint(h);
    var shut = !!folded[foldKey(h)];
    if (!h.classList.contains("foldable")) h.classList.add("foldable");
    if (h.classList.contains("folded") !== shut) h.classList.toggle("folded", shut);
    if (!h.hasAttribute("tabindex")) { h.tabIndex = 0; h.setAttribute("role", "button"); }
    if (h.getAttribute("aria-expanded") !== String(!shut)) h.setAttribute("aria-expanded", String(!shut));   // (this runs on every change)
    var level = h.tagName;
    for (var n = h.nextElementSibling; n; n = n.nextElementSibling) {
      if (n.matches(FOLD_SEL) && (n.tagName === level || n.tagName === "H2")) break;
      if (n.classList.contains("fold-hidden") !== shut) n.classList.toggle("fold-hidden", shut);
    }
  }
  var foldQueued = false;
  // Section intros show their first line; a tap opens the rest.
  function clampLeads() {
    Array.prototype.forEach.call(document.querySelectorAll("#top .section p.lead:not([data-clamp]):not(.intro)"), function (p) {
      p.dataset.clamp = "1";
      p.classList.add("clamp");
      p.title = "Show more";
      p.addEventListener("click", function (e) {
        if (e.target.closest("a, button")) return;
        p.classList.remove("clamp");
        p.removeAttribute("title");
      });
    });
  }
  function applyFolds() {
    foldQueued = false;
    clampLeads();
    Array.prototype.forEach.call(document.querySelectorAll("#top " + FOLD_SEL.split(", ").join(", #top ")), applyFold);
  }
  function toggleFold(h) {
    var key = foldKey(h);
    if (folded[key]) delete folded[key]; else folded[key] = 1;
    try { localStorage.setItem("margin-folded", JSON.stringify(folded)); } catch (e) { /* ignore */ }
    applyFold(h);
  }
  // Long lists (Gathering's groups, Flips, Disenchant) show their first rows and a "Show all" button, so a phone
  // isn't 18,000 px tall. Opening one stays open while the page is open.
  var LIST_LIMIT = { gathering: 10, flips: 20, disenchant: 20 }, listOpen = {}, listBusy = false;
  // Tab titles: the same as the section pages' own (tools/section_pages.py), so a link preview and the tab match.
  // tests/site/test_titles.js checks the two stay the same.
  var PAGE_TITLES = {
    plan: "What to do with your next hour in WoW Forever | Margin",
    crafting: "WoW Forever crafting profits | Margin",
    gathering: "WoW Forever herb, ore, leather and cloth prices | Margin",
    routes: "WoW Forever farm routes: herbs, ore and skins | Margin",
    flips: "WoW Forever auction house flips | Margin",
    dungeons: "WoW Forever dungeon gold per hour | Margin",
    disenchant: "WoW Forever: disenchant or sell? | Margin",
    crates: "WoW Forever Waylaid crates: cheapest fill | Margin",
    prices: "WoW Forever price history for every item | Margin",
    raid: "WoW Forever raid consumables by class and spec, with costs | Margin",
    call: "Will it go up or down tomorrow? WoW Forever prices | Margin",
    ledger: "Your auction house ledger | Margin",
    addon: "Margin Tools, the free WoW Forever gold addon | Margin"
  };
  // A list is remembered by the heading above it (not its position), so after a house or filter change the
  // "Show all" you opened stays with that list and doesn't jump to another one.
  function listTitle(wrap, i) {
    for (var n = wrap.previousElementSibling, k = 0; n && k < 6; n = n.previousElementSibling, k++) {
      var h = /^H[1-6]$/.test(n.tagName) ? n : n.querySelector && n.querySelector("h2, h3, h4, summary");
      if (h && h.textContent.trim()) return h.textContent.trim().replace(/\s+/g, " ").slice(0, 80);
    }
    var sum = wrap.closest && wrap.closest("details");
    if (sum && sum.querySelector("summary")) return sum.querySelector("summary").textContent.trim().slice(0, 80);
    return "#" + i;
  }
  function foldLongLists() {
    if (listBusy) return;
    listBusy = true;
    try {
      Object.keys(LIST_LIMIT).forEach(function (sec) {
        var box = document.getElementById("sec-" + sec);
        if (!box || box.hidden) return;
        Array.prototype.forEach.call(box.querySelectorAll(".tablewrap"), function (wrap, i) {
          var key = sec + ":" + listTitle(wrap, i), limit = LIST_LIMIT[sec];
          var rows = Array.prototype.filter.call(wrap.querySelectorAll("tbody > tr"), function (r) { return !/detail/.test(r.className); });
          var btn = wrap.nextElementSibling && wrap.nextElementSibling.classList.contains("showall") ? wrap.nextElementSibling : null;
          if (rows.length <= limit + 3 || listOpen[key]) {   // short lists (or opened ones) show everything
            rows.forEach(function (r) { if (r.classList.contains("more-hidden")) r.classList.remove("more-hidden"); });
            if (btn) btn.remove();
            return;
          }
          rows.forEach(function (r, j) { var hide = j >= limit; if (r.classList.contains("more-hidden") !== hide) r.classList.toggle("more-hidden", hide); });
          if (!btn) {
            btn = el("button", "", "showall");
            btn.type = "button";
            btn.addEventListener("click", function () { listOpen[key] = true; foldLongLists(); });
            wrap.parentNode.insertBefore(btn, wrap.nextSibling);
          }
          var label = "Show all " + rows.length;
          if (btn.textContent !== label) btn.textContent = label;
        });
      });
    } finally { listBusy = false; }
  }
  function watchLists() {
    foldLongLists();
    if (!window.MutationObserver) return;
    var pending = false;
    var mo = new MutationObserver(function () {
      if (listBusy || pending) return;
      pending = true;
      requestAnimationFrame(function () { pending = false; foldLongLists(); });
    });
    Object.keys(LIST_LIMIT).forEach(function (sec) {
      var box = document.getElementById("sec-" + sec);
      if (box) mo.observe(box, { childList: true, subtree: true, attributes: true, attributeFilter: ["hidden"] });
    });
  }
  function watchFolds() {
    var main = document.getElementById("top");
    if (!main) return;
    main.addEventListener("click", function (e) {
      var h = e.target.closest && e.target.closest(FOLD_SEL);
      if (h && main.contains(h) && !e.target.closest("a, button, input, select, label")) toggleFold(h);
    });
    main.addEventListener("keydown", function (e) {
      if ((e.key === "Enter" || e.key === " ") && e.target.matches && e.target.matches(FOLD_SEL)) { e.preventDefault(); toggleFold(e.target); }
    });
    applyFolds();
    if (window.MutationObserver) {
      new MutationObserver(function () {
        if (foldQueued) return;
        foldQueued = true;
        Promise.resolve().then(applyFolds);
      }).observe(main, { childList: true, subtree: true });
    }
  }
  function watchCoins() {
    var main = document.getElementById("top");
    if (!main || !window.MutationObserver) return;
    var mo = new MutationObserver(function (list) {
      list.forEach(function (m) {
        if (m.type === "characterData") coinify(m.target);
        else m.addedNodes.forEach(function (n) { coinify(n); });
      });
    });
    [main, $("shopDrawer"), $("picker")].forEach(function (e) { if (e) { coinify(e); mo.observe(e, { childList: true, subtree: true, characterData: true }); } });
  }

  var disenchantPromise = null;
  function loadDisenchant() {
    if (!disenchantPromise) {
      disenchantPromise = freshJson("disenchant.json")
        .then(function (r) { if (!r.ok) throw new Error("none"); return r.json(); })
        .catch(function () { return null; });
    }
    return disenchantPromise;
  }
  function renderDisenchant(s) {
    var box = $("disenchantBody");
    placeholder(box);
    Promise.all([loadDisenchant(), loadVerified()]).then(function (got) {
      var dj = got[0], vde = (got[1] && got[1].disenchant) || {};
      box.textContent = "";
      if (!dj) { box.appendChild(note("Disenchant values fill in after the next hourly update. Check back soon.", "empty")); return; }
      var key = activeRuleset + ":" + s.house;
      var cut = houseCut(s.house);
      var res = disenchantRows(dj, key, cut, s.dSearch, s.dSkill);
      if (!res) { box.appendChild(note("No disenchant values for this auction house yet. They appear after the next hourly update.", "empty")); return; }
      // Material prices: folded away by default, so the section opens on the deals (it stays open once you open it).
      var strip = document.createElement("details");
      strip.className = "fold de-mats-fold";
      strip.open = !!deMatsOpen;
      strip.addEventListener("toggle", function () { deMatsOpen = strip.open; });
      var stripHead = document.createElement("summary");
      var sh = el("span", "Enchanting material prices ");
      sh.appendChild(el("span", "\u00b7 " + res.mats.length + " at this house, cheapest 20% of listings", "rtier"));
      if ((vde.total || 0) >= VERIFY.disenchants && (vde.players || 0) >= VERIFY.dePlayers) {
        sh.appendChild(verifiedMark("Verified on Forever: checked against " + vde.total.toLocaleString() + " disenchants by " + vde.players + " players"));
      }
      stripHead.appendChild(sh);
      strip.appendChild(stripHead);
      var matsBody = el("div", null, "fold-body de-mats");
      res.mats.forEach(function (m) {
        var x = el("span", null, "de-mat");
        x.appendChild(itemLink(m));   // a Wowhead link: its tooltip on hover, its page on click
        x.appendChild(document.createTextNode(" "));
        x.appendChild(el("b", formatGold(m.price / 10000)));
        matsBody.appendChild(x);
      });
      strip.appendChild(matsBody);
      box.appendChild(strip);

      box.appendChild(el("h2", "Cheaper than its disenchant", "group-h"));
      box.appendChild(note("Gear listed below the value of what it disenchants into: buy it, disenchant it, sell the materials. " +
        "Profit is after the " + Math.round(cut * 100) + "% auction house cut on the materials, and it's an average: each disenchant is a roll."));
      if (!res.cheap.length) {
        box.appendChild(note("Nothing at this house is listed below its disenchant value right now" + (s.dSearch ? " with this search." : "."), "empty"));
      } else {
        var t = makeTable([{ label: "Item" }, { label: "Buyout", num: true }, { label: "Disenchants into", hideSm: true },
          { label: "Worth", num: true, hideSm: true }, { label: "Profit", num: true }]);
        res.cheap.forEach(function (r) {
          var name = el("div");
          name.appendChild(itemLink(r));
          name.appendChild(el("div", r.kind + " · level " + r.level + " · Enchanting " + r.skill + "+" +
            (r.listings > 1 ? " · " + r.listings + " listings" : ""), "rtier"));
          addRow(t, [name, formatGold(r.each / 10000), el("span", r.odds, "rtier"), formatGold(r.value / 10000),
            el("span", "+" + formatGold(r.profit / 10000), "pos")]);
        });
        box.appendChild(t.wrap);
      }

      box.appendChild(el("h2", "Disenchant or sell", "group-h"));
      box.appendChild(note(res.searched ? "Every item matching your search, listed here or not." :
        "Items listed at this house that are worth more disenchanted than sold. Search below to look up any item."));
      if (!res.lookup.length) {
        box.appendChild(note(res.searched ? "No green, blue or purple gear matches that name in the game scans yet." : "Nothing here right now.", "empty"));
        return;
      }
      var lt = makeTable([{ label: "Item" }, { label: "Vendor", num: true, hideSm: true }, { label: "Auction", num: true },
        { label: "Disenchant", num: true }, { label: "Best", hideSm: true }]);
      res.lookup.forEach(function (r) {
        var name = el("div");
        name.appendChild(itemLink(r));
        name.appendChild(el("div", r.kind + " · level " + r.level + " · Enchanting " + r.skill + "+", "rtier"));
        var best = el("div");
        best.appendChild(el("b", r.best, r.best === "Disenchant" ? "pos" : ""));
        if (r.runnerUp && r.margin > 0) best.appendChild(el("div", "+" + formatGold(r.margin / 10000) + " over " + r.runnerUp.toLowerCase(), "rtier"));
        name.appendChild(el("div", "Best: " + r.best.toLowerCase(), "rtier show-sm"));
        addRow(lt, [name, formatGold(r.vendor / 10000), r.auction === undefined ? el("span", "not listed", "rtier") : formatGold(r.auction / 10000),
          r.value === null ? el("span", "-", "rtier") : formatGold(r.value / 10000), best]);
      });
      box.appendChild(lt.wrap);
    });
  }

  // Waylaid crates (crates.json from update_data.py): each crate takes one bundle; pick the cheapest way to fill it.
  var cratesPromise = null;
  function loadCrates() {
    if (!cratesPromise) {
      cratesPromise = freshJson("crates.json")
        .then(function (r) { if (!r.ok) throw new Error("none"); return r.json(); })
        .catch(function () { return null; });
    }
    return cratesPromise;
  }
  var CRATE_TIERS = ["Apprentice", "Journeyman", "Expert", "Artisan"];
  // Rows for one house: the cheapest bundle per crate (bought, or crafted when that's cheaper and allowed).
  // A bundle with fewer units listed than it needs only counts if nothing else can fill the crate.
  function crateRows(cj, key, opts) {
    var house = cj && cj.houses && cj.houses[key];
    if (!house) return null;
    var rows = [];
    cj.crates.forEach(function (c, i) {
      if (opts.tier && c.tier !== opts.tier) return;
      if (opts.kind && c.kind !== opts.kind) return;
      var options = [];
      c.bundles.forEach(function (b, j) {
        var got = house[i][j] || [];
        var name = (cj.items[b[0]] || "Item " + b[0]);
        if (got[0]) options.push({ id: b[0], qty: b[1], name: name, cost: got[0], how: "buy", short: got[2] < b[1], listed: got[2] });
        if (opts.craft && got[1]) options.push({ id: b[0], qty: b[1], name: name, cost: got[1], how: "craft", short: false });
      });
      if (!options.length) { rows.push({ crate: c, best: null, others: [] }); return; }
      options.sort(function (a, b) { return (a.short - b.short) || (a.cost - b.cost); });
      rows.push({ crate: c, best: options[0], perFavor: options[0].cost / c.favor,
        others: options.slice(1).filter(function (o) { return o.how === "buy" || o.id !== options[0].id; }).slice(0, 2) });
    });
    rows.sort(function (a, b) {
      if (!a.best || !b.best) return (a.best ? 0 : 1) - (b.best ? 0 : 1);
      return a.perFavor - b.perFavor;
    });
    return rows;
  }
  function renderCrates(s) {
    var box = $("cratesBody");
    placeholder(box);
    loadCrates().then(function (cj) {
      box.textContent = "";
      if (!cj) { box.appendChild(note("Crate prices fill in after the next hourly update. Check back soon.", "empty")); return; }
      var opts = { tier: $("crTier").value, kind: $("crKind").value, craft: $("crCraft").checked };
      var rows = crateRows(cj, activeRuleset + ":" + s.house, opts);
      if (!rows) { box.appendChild(note("No crate prices for this auction house yet. They appear after the next hourly update.", "empty")); return; }
      [["raw", "Raw materials crates"], ["crafted", "Crafted goods crates (double Favor)"]].forEach(function (group) {
        var mine = rows.filter(function (r) { return r.crate.kind === group[0]; });
        if (!mine.length) return;
        box.appendChild(el("h2", group[1], "group-h"));
        var t = makeTable([{ label: "Crate" }, { label: "Favor", num: true, hideSm: true }, { label: "Cheapest fill" },
          { label: "Cost", num: true, hideSm: true }, { label: "Per Favor", num: true }]);
        mine.forEach(function (r) {
          var c = r.crate;
          var name = el("div");
          name.appendChild(el("b", c.name));
          name.appendChild(el("div", "Level " + c.level + " \u00b7 " + c.favor + " Favor", "rtier"));
          if (!r.best) { addRow(t, [name, String(c.favor), el("span", "nothing listed", "rtier"), null, null]); return; }
          var fill = el("div");
          fill.appendChild(itemLink({ id: r.best.id, name: r.best.qty + " " + r.best.name, quality: 1 }));
          if (r.best.how === "craft") fill.appendChild(el("span", "craft", "hm-new"));
          if (r.best.short) fill.appendChild(el("div", "only " + r.best.listed + " listed", "neg"));
          if (r.others.length) {
            fill.appendChild(el("div", r.others.map(function (o) {
              return "or " + (o.how === "craft" ? "craft " : "") + o.qty + " " + o.name + " " + formatGold(o.cost / 10000);
            }).join(" · "), "rtier hide-sm"));
          }
          var per = el("div");
          per.appendChild(el("b", formatGold(r.perFavor / 10000)));
          per.appendChild(el("div", formatGold(r.best.cost / 10000), "rtier show-sm"));
          addRow(t, [name, String(c.favor), fill, formatGold(r.best.cost / 10000), per]);
        });
        box.appendChild(t.wrap);
      });
    });
  }

  // ---- Prices: any item's last 30 days at your house, from site/history (one small file per lookup, built hourly).
  // history/<n>.json: items: {id: {"ruleset:house": [first day, [market price copper per day], [listings per day]]}},
  // 0 = not listed that day. history/names.json: {id: [name, quality]} for the search.
  var histIndex = null, histNames = null, histNameList = null, histShards = {}, pricesItem = null, pricesToken = 0;
  function loadHistIndex() {
    if (!histIndex) {
      histIndex = Promise.all([freshJson("history/index.json"), freshJson("history/names.json")])
        .then(function (r) { return Promise.all(r.map(function (x) { return x.ok ? x.json() : null; })); })
        .then(function (got) {
          if (!got[0] || !got[1]) return null;
          histNames = got[1].items || {};
          histNameList = Object.keys(histNames).map(function (id) { return [id, histNames[id][0], histNames[id][0].toLowerCase(), histNames[id][1]]; });
          return got[0];
        })
        .catch(function () { return null; });
    }
    return histIndex;
  }
  function loadShard(n) {
    if (!histShards[n]) {
      histShards[n] = freshJson("history/" + n + ".json").then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; });
    }
    return histShards[n];
  }
  // A series as days: [{day, price (copper), listed}], plus now, normal (median of the last 14 days before today)
  // and how sure that is (Solid / Fair / Rough, like the addon).
  function seriesInfo(ser, today) {
    var days = [];
    ser[1].forEach(function (p, i) { days.push({ day: ser[0] + i, price: p, listed: ser[2][i] || 0 }); });
    var priced = days.filter(function (d) { return d.price > 0; });
    var last = priced[priced.length - 1];
    var now = last && last.day >= today - 1 ? last : null;
    var past = priced.filter(function (d) { return d.day < today && d.day >= today - 14; });
    if (past.length < 2) past = priced;
    var sorted = past.map(function (d) { return d.price; }).sort(function (a, b) { return a - b; });
    var normal = sorted.length ? sorted[Math.floor((sorted.length - 1) / 2)] : null;
    var withCounts = priced.filter(function (d) { return d.listed > 0; });
    var avgListed = withCounts.length ? withCounts.reduce(function (a, d) { return a + d.listed; }, 0) / withCounts.length : 0;
    var sure = priced.length >= 4 && (avgListed >= 5 || !withCounts.length) ? "Solid" : (priced.length >= 2 ? "Fair" : "Rough");
    return { days: days, now: now, normal: normal, sure: sure, avgListed: avgListed };
  }
  function dayLabel(day) {
    var dt = new Date(day * 86400000);
    return pad2(dt.getUTCMonth() + 1) + "/" + pad2(dt.getUTCDate()) + "/" + dt.getUTCFullYear();
  }
  function svgEl(tag, attrs) {
    var n = document.createElementNS("http://www.w3.org/2000/svg", tag);
    Object.keys(attrs || {}).forEach(function (k) { n.setAttribute(k, attrs[k]); });
    return n;
  }
  // The chart: price line (gaps where nothing was listed), normal price dashed, listings as bars underneath.
  // Tap or hover a day for its numbers: a small label at the point says the day, its price and listings, and when
  // that point was recorded (each day is the average of that day's hourly checks; today's is still filling in).
  function priceChart(info, today, readout) {
    var W = 340, H = 170, L = 40, R = 6, T = 10, PB = 112, BB = 160;
    var first = today - 29;
    var days = info.days.filter(function (d) { return d.day >= first; });
    var prices = days.filter(function (d) { return d.price > 0; }).map(function (d) { return d.price; });
    var wrap = el("div", null, "pchart-wrap");
    var svg = svgEl("svg", { viewBox: "0 0 " + W + " " + H, "class": "pchart no-coins", role: "img" });   // coin icons can't go inside SVG text
    wrap.appendChild(svg);
    var title = svgEl("title");
    title.textContent = "Market price over the last 30 days";
    svg.appendChild(title);
    if (!prices.length) return wrap;
    var lo = Math.min.apply(null, prices.concat(info.normal || prices[0])), hi = Math.max.apply(null, prices.concat(info.normal || prices[0]));
    var pad = (hi - lo) * 0.12 || hi * 0.1 || 1;
    lo = Math.max(0, lo - pad); hi = hi + pad;
    var maxL = Math.max.apply(null, days.map(function (d) { return d.listed; }).concat(1));
    function x(day) { return L + (day - first + 0.5) * (W - L - R) / 30; }
    function y(p) { return PB - (p - lo) / (hi - lo) * (PB - T); }
    [0, 0.5, 1].forEach(function (f) {
      var v = lo + (hi - lo) * f, yy = y(v);
      svg.appendChild(svgEl("line", { x1: L, x2: W - R, y1: yy, y2: yy, "class": "pc-grid" }));
      var t = svgEl("text", { x: L - 4, y: yy + 3.5, "class": "pc-axis", "text-anchor": "end" });
      t.textContent = formatGold(v / 10000).replace(/ \d+c$/, "");
      svg.appendChild(t);
    });
    var bw = (W - L - R) / 30 * 0.7;
    days.forEach(function (d) {
      if (!d.listed) return;
      var h = d.listed / maxL * (BB - PB - 12);
      svg.appendChild(svgEl("rect", { x: x(d.day) - bw / 2, y: BB - h, width: bw, height: h, "class": "pc-bar" }));
    });
    if (info.normal) svg.appendChild(svgEl("line", { x1: L, x2: W - R, y1: y(info.normal), y2: y(info.normal), "class": "pc-normal" }));
    var path = "", pen = false;
    days.forEach(function (d) {
      if (d.price > 0) { path += (pen ? "L" : "M") + x(d.day).toFixed(1) + " " + y(d.price).toFixed(1); pen = true; }
      else pen = false;
    });
    svg.appendChild(svgEl("path", { d: path, "class": "pc-line" }));
    var lastP = days.filter(function (d) { return d.price > 0; }).pop();
    if (lastP) svg.appendChild(svgEl("circle", { cx: x(lastP.day), cy: y(lastP.price), r: 3.5, "class": "pc-dot" }));
    var mark = svgEl("line", { y1: T, y2: BB, "class": "pc-mark" });
    mark.style.display = "none";
    svg.appendChild(mark);
    var hdot = svgEl("circle", { r: 4, "class": "pc-hdot" });
    hdot.style.display = "none";
    svg.appendChild(hdot);
    var tip = el("div", null, "pc-tip");
    tip.hidden = true;
    tip.setAttribute("aria-hidden", "true");   // the readout under the chart says the same for screen readers
    wrap.appendChild(tip);
    // Price days run midnight to midnight UTC: say when that was on this computer's clock.
    function clockAt(ms) { return new Date(ms).toLocaleTimeString([], { hour: "numeric", minute: "2-digit" }); }
    function shortDay(ms) { var t = new Date(ms); return (t.getMonth() + 1) + "/" + t.getDate(); }
    function when(day) {
      var start = day * 86400000, end = start + 86400000;
      if (day === today) {
        var up = data && data.updated ? new Date(data.updated) : null;
        return "Hourly checks since " + shortDay(start) + " " + clockAt(start) +
          (up && !isNaN(up) ? ", last at " + clockAt(up.getTime()) : "");
      }
      return "Hourly checks " + shortDay(start) + " " + clockAt(start) + " to " + shortDay(end) + " " + clockAt(end) + ", averaged";
    }
    function show(evt) {
      var box = svg.getBoundingClientRect();
      var px = (evt.clientX - box.left) / box.width * W;
      var day = Math.round(first + (px - L) / ((W - L - R) / 30) - 0.5);
      day = Math.max(first, Math.min(today, day));
      var d = days.filter(function (z) { return z.day === day; })[0];
      mark.setAttribute("x1", x(day)); mark.setAttribute("x2", x(day)); mark.style.display = "";
      var priced = d && d.price > 0;
      var val = priced ? formatGold(d.price / 10000) + (d.listed ? " \u00b7 " + d.listed + " listed" : "") : "not listed";
      readout.textContent = dayLabel(day) + ": " + val;
      if (priced) { hdot.setAttribute("cx", x(day)); hdot.setAttribute("cy", y(d.price)); hdot.style.display = ""; }
      else hdot.style.display = "none";
      tip.textContent = "";
      tip.appendChild(el("b", dayLabel(day)));
      tip.appendChild(el("span", val, priced ? "pc-tip-v" : "pc-tip-v none"));
      if (priced) tip.appendChild(el("small", when(day)));
      tip.hidden = false;
      // above the point, kept inside the chart
      var scale = box.width / W;
      var left = x(day) * scale, top = (priced ? y(d.price) : PB) * scale;
      var tw = tip.offsetWidth, th = tip.offsetHeight;
      var lx = Math.max(0, Math.min(box.width - tw, left - tw / 2));
      var ty = top - th - 10;
      if (ty < 0) ty = top + 12;
      tip.style.left = Math.round(lx) + "px";
      tip.style.top = Math.round(ty) + "px";
    }
    function hide(evt) {
      if (evt && evt.pointerType && evt.pointerType !== "mouse") return;   // a tap keeps its label until the next tap
      tip.hidden = true; mark.style.display = "none"; hdot.style.display = "none";
    }
    svg.addEventListener("pointermove", show);
    svg.addEventListener("pointerdown", show);
    svg.addEventListener("pointerleave", hide);
    return wrap;
  }
  function houseLabelFor(key) {
    var parts = String(key).split(":");
    if (String(parts[0]) === String(activeRuleset)) return houseName(parts[1]);
    return "House " + parts[1] + " (" + rulesetName(parts[0]) + ")";
  }
  function pricesResults(q) {
    var box = $("pResults");
    box.textContent = "";
    q = (q || "").trim().toLowerCase();
    if (!q || !histNameList) { box.hidden = true; return; }
    var starts = [], has = [];
    histNameList.forEach(function (it) {
      var i = it[2].indexOf(q);
      if (i === 0) starts.push(it); else if (i > 0) has.push(it);
    });
    var list = starts.sort(function (a, b) { return a[1].length - b[1].length; }).concat(has).slice(0, 12);
    if (!list.length) { box.appendChild(el("p", "No item by that name has price history yet.", "hint")); box.hidden = false; return; }
    list.forEach(function (it) {
      var b = button("", "presult", function () {
        pricesItem = it[0];
        $("pSearch").value = it[1];
        box.hidden = true;
        render();
      });
      b.appendChild(el("span", it[1], "q" + Math.max(0, Math.min(5, qualityOf(it[0], it[3])))));
      box.appendChild(b);
    });
    box.hidden = false;
  }

  // Most traded at your house: gold changing hands a day (estimated sold per day x market price), top 10, for the
  // Prices tab before anything is searched.
  function topTraded(s, n) {
    if (pageReady) loadSales(s.house);
    if (!sales) return [];
    var h = sales.houses[(data.ruleset || 1) + ":" + s.house] || {};
    var prices = data.prices[String(s.house)] || {};
    var out = [];
    Object.keys(h).forEach(function (id) {
      var sd = soldFor(Number(id), s.house);
      var row = prices[id];
      var price = row && row[BASIS.p25] > 0 ? row[BASIS.p25] : null;
      if (!sd || !price || sd.avg < 1) return;
      out.push({ id: id, sold: sd.avg, price: price, gold: sd.avg * price });
    });
    out.sort(function (a, b) { return b.gold - a.gold; });
    return out.slice(0, n || 10);
  }
  // Market, before you pick an item: the most traded items here (left) and what's moving (right), so the page
  // shows the market at a glance like the other tabs.
  function renderTopTraded(s) {
    var box = $("pTop");
    box.textContent = "";
    box.className = "";
    if (pricesItem) return;
    var top = topTraded(s, 20);
    if (!top.length) return;
    box.className = "mkt-grid";
    var main = el("div", null, "mkt-main");
    main.appendChild(el("h2", "Most traded at " + houseName(s.house), "group-h"));
    var list = el("div", null, "plan-list mkt-list");
    top.forEach(function (t, i) {
      var name = data.names[t.id] || (histNames && histNames[t.id] && histNames[t.id][0]) || ("Item " + t.id);
      var q = qualityOf(t.id, histNames && histNames[t.id] ? histNames[t.id][1] : 1);
      var row = el("a", null, "plan-pick");
      row.href = "#";
      row.addEventListener("click", function (e) { e.preventDefault(); pricesItem = t.id; $("pSearch").value = name; render(); window.scrollTo(0, 0); });
      row.appendChild(el("span", String(i + 1), "plan-n"));
      var mid = el("span", null, "plan-mid");
      mid.appendChild(el("span", name, "plan-t q" + Math.max(0, Math.min(5, q))));
      mid.appendChild(el("span", "~" + formatCount(t.sold) + " sold a day \u00b7 " + formatGold(t.price) + " each", "plan-s"));
      var withIc = withIcon(Number(t.id), q, mid, name);   // the item's icon, as in every other list (12/17/2026)
      withIc.classList.add("mkt-ic");
      row.appendChild(withIc);
      var g = t.gold;
      row.appendChild(el("span", "~" + (g >= 1000 ? Math.round(g / 100) * 100 : Math.round(g)).toLocaleString("en-US") + "g a day", "plan-v mkt-v"));
      row.appendChild(el("span", "\u203a", "plan-ch"));
      list.appendChild(row);
    });
    main.appendChild(list);
    box.appendChild(main);
    var side = el("aside", null, "plan-side mkt-side");
    box.appendChild(side);
    loadFlips().then(function (flips) {
      var mv = flips && flips.movers && flips.movers[activeRuleset + ":" + s.house];
      if (!mv || pricesItem) return;
      // Moving today: the 3 biggest believable rises and the 3 biggest drops (named items, real listings, and not
      // +3,700% from one odd listing). Rises first; a side with none just leaves the other.
      function believable(rows) {
        return (rows || []).filter(function (r) {
          var it = moverItem(flips, r[0]), pct = (r[2] / r[1] - 1) * 100;
          return it.name && !/^Item \d+$/.test(it.name) && (r[3] || 0) >= 2 && Math.abs(pct) <= 400 && pct > -95;
        }).slice(0, 3);
      }
      var moving = believable(mv.up).concat(believable(mv.down));
      if (moving.length) {
        var mc = el("div", null, "side-card");
        mc.appendChild(el("div", "Moving today", "side-l"));
        moving.forEach(function (r) {
          var it = moverItem(flips, r[0]);
          var pct = Math.round((r[2] / r[1] - 1) * 100);
          var line = el("a", null, "mkt-mv");
          line.href = "#";
          line.addEventListener("click", function (e) { e.preventDefault(); pricesItem = String(it.id); $("pSearch").value = it.name; render(); window.scrollTo(0, 0); });
          var mvIc = withIcon(Number(it.id), it.quality, el("span", it.name, "mv-n q" + Math.max(0, Math.min(5, it.quality))), it.name);
          mvIc.classList.add("mv-ic");
          line.appendChild(mvIc);
          // arrow and number in their own spans, the number a fixed width, so the arrows line up in one column
          var chg = el("span", null, "chg " + (pct > 0 ? "pos" : "neg"));
          chg.appendChild(el("span", null, "ar " + (pct > 0 ? "up" : "dn")));
          chg.appendChild(el("span", (pct > 0 ? "+" : "") + pct + "%", "n"));
          line.appendChild(chg);
          mc.appendChild(line);
        });
        var more = el("a", "All movers in Flips \u203a", "side-get");
        more.href = "#s=flips";
        more.addEventListener("click", function (e) { e.preventDefault(); openSection("flips"); });
        mc.appendChild(more);
        side.appendChild(mc);
      }
      if ((mv.out || []).length) {
        var c = el("div", null, "side-card");
        c.appendChild(el("div", "Out of stock", "side-l"));
        c.appendChild(el("p", mv.out.length + (mv.out.length === 1 ? " item usually listed here has" : " items usually listed here have") + " none up right now. If you have some, you set the price."));
        var go = el("a", "See them in Flips \u203a", "side-get");
        go.href = "#s=flips";
        go.addEventListener("click", function (e) { e.preventDefault(); openSection("flips"); });
        c.appendChild(go);
        side.appendChild(c);
      }
    });
  }

  // ---- Search everything (the box under the sections): items (price history), recipes, farm routes, dungeons and
  // the sections themselves. Its lists load the first time the box is used; picking a result opens the right place.
  var siteIndex = null, siteSel = -1;
  var SECTION_LABELS = { plan: "Plan", crafting: "Crafting", gathering: "Gathering", routes: "Farm routes", flips: "Flips",
    dungeons: "Dungeons", raid: "Raid consumables", disenchant: "Disenchant", crates: "Crates", prices: "Prices", call: "Call tomorrow", ledger: "Your ledger", addon: "The addon" };
  function loadSiteIndex() {
    if (siteIndex) return siteIndex;
    var out = [];
    SECTIONS.forEach(function (n) { if (n !== "ledger" || ledgerHere()) out.push({ kind: "Section", name: SECTION_LABELS[n] || n, go: function () { openSection(n); } }); });
    (data.professions || []).forEach(function (p) {
      (p.recipes || []).forEach(function (r) {
        out.push({ kind: "Recipe", name: r.name, sub: p.name, id: r.item_id, go: function () { openRecipe(p.name, r.name); } });
      });
    });
    siteIndex = Promise.all([
      loadHistIndex().then(function () {
        Object.keys(histNames || {}).forEach(function (id) {
          var h = histNames[id];
          out.push({ kind: "Item", name: h[0], sub: "Price history", id: Number(id), q: h[1], go: function () { openItem(id, h[0]); } });
        });
      }).catch(function () {}),
      loadRoutes().then(function (rd) {
        ((rd && rd.routes) || []).forEach(function (r) {
          out.push({ kind: "Route", name: r.zone + " " + (r.profession === "Mining" ? "ore" : "herbs"), sub: "Farm route", go: function () {
            routeFocus = r.id;
            if ($("rProf")) $("rProf").value = r.profession;
            if ($("rSkill")) $("rSkill").value = "";
            openRow("routes", "route", r.id);
          } });
        });
      }).catch(function () {}),
      loadSkins().then(function (sd) {
        ((sd && sd.grounds) || []).slice().sort(function (a, b) { return b.high - a.high; }).forEach(function (r) {
          out.push({ kind: "Route", name: r.zone + " skins", sub: r.what + (r.where ? " (" + r.where + ")" : "") + ", " + (r.low === r.high ? "level " + r.low : "levels " + r.low + " to " + r.high), also: " skinning", go: function () { openRow("routes", "route", r.id); } });
        });
      }),
      loadDungeons().then(function (dj) {
        ((dj && dj.dungeons) || []).forEach(function (d) {
          out.push({ kind: "Dungeon", name: d.name, sub: d.levels ? "Levels " + d.levels : "", go: function () { openRow("dungeons", "dungeon", d.name); } });
        });
      }).catch(function () {})
    ]).then(function () {
      var seen = {};
      return out.filter(function (x) {   // the same name twice (an item that is also a recipe's result): keep both kinds
        var k = x.kind + "|" + x.name + "|" + (x.sub || "");
        if (seen[k]) return false;
        seen[k] = 1;
        x.low = (x.name + (x.also || "")).toLowerCase();
        return true;
      });
    });
    return siteIndex;
  }
  var KIND_ORDER = { Section: 0, Item: 1, Recipe: 2, Route: 3, Dungeon: 4 };
  function siteMatches(list, q) {
    var words = q.toLowerCase().split(/\s+/).filter(Boolean);
    if (!words.length) return [];
    var hits = [];
    list.forEach(function (x) {
      var hay = x.low + " " + (x.sub || "").toLowerCase();
      if (!words.every(function (w) { return hay.indexOf(w) !== -1; })) return;
      // the exact name first (Runecloth before Runecloth Bag), then names starting with it, then the rest
      var at = x.low.indexOf(words[0]);
      var tier = x.low === q.toLowerCase().trim() ? 0 : at === 0 ? 1 : at > 0 ? 2 : 3;
      hits.push({ x: x, score: tier * 10 + KIND_ORDER[x.kind] });
    });
    hits.sort(function (a, b) { return a.score - b.score || a.x.name.length - b.x.name.length; });
    return hits.slice(0, 12).map(function (h) { return h.x; });
  }
  function siteClose() { $("siteResults").hidden = true; $("siteSearch").setAttribute("aria-expanded", "false"); siteSel = -1; }
  function siteRender() {
    var q = $("siteSearch").value.trim(), box = $("siteResults");
    if (!q) { siteClose(); return; }
    loadSiteIndex().then(function (list) {
      if ($("siteSearch").value.trim() !== q) return;
      var hits = siteMatches(list, q);
      box.textContent = "";
      siteSel = hits.length ? 0 : -1;
      if (!hits.length) box.appendChild(el("p", "Nothing found for \u201c" + q + "\u201d.", "hint ss-none"));
      hits.forEach(function (x, i) {
        var b = button("", "ss-hit" + (i === 0 ? " on" : ""), function () { pick(x); });
        b.setAttribute("role", "option");
        var nm = el("span", null, "ss-name");
        nm.appendChild(el("span", x.name, x.q !== undefined ? "q" + Math.max(0, Math.min(5, x.q)) : ""));
        if (x.sub) nm.appendChild(el("small", x.sub));
        b.appendChild(nm);
        b.appendChild(el("span", x.kind, "ss-kind"));
        box.appendChild(b);
      });
      box.hidden = false;
      $("siteSearch").setAttribute("aria-expanded", "true");
    });
    function pick(x) { siteClose(); $("siteSearch").value = ""; $("siteSearch").blur(); x.go(); }
  }
  // A tab was clicked: the page you're on starts to fade right away, while the next one is made (look.js)
  // The tab you're on is always in view, on phones where the row is wider than the screen
  var tabSeen = [];
  function tabInView() {
    var row = document.querySelector(".sections"), on = row && row.querySelector('.sec[aria-pressed="true"]:not([hidden])');
    if (!on || row.scrollWidth <= row.clientWidth) return;
    row.scrollTo({ left: Math.max(0, on.offsetLeft - (row.clientWidth - on.offsetWidth) / 2), behavior: "smooth" });
  }
  function startLeaving(go) { if ($("about")) $("about").hidden = true; if (window.MarginLook) window.MarginLook.leave(go); else go(); }
  function openSection(n) { activeSection = n; render(); window.scrollTo(0, 0); }
  function openItem(id, name) {
    pricesItem = String(id);
    if ($("pSearch")) $("pSearch").value = name;
    openSection("prices");
  }
  function openRecipe(prof, name) {
    if ($("profession").value !== prof) { $("profession").value = prof; onProfessionChange(); }
    activeTab = "rank";
    if (window.MarginLook) { window.MarginLook.pick("recipe", prof, name); openSection("crafting"); return; }
    if ($("search")) $("search").value = name;
    openSection("crafting");
  }
  // A route or dungeon: open its section, then find its row (they draw once their data is in) and open or show it.
  function openRow(section, kind, key) {
    if (window.MarginLook) { if (section === "dungeons") activeDtab = "clears"; window.MarginLook.pick(kind, key); openSection(section); return; }
    openSection(section);
    var tries = 0;
    (function look() {
      var row = Array.prototype.filter.call(document.querySelectorAll("[data-" + kind + "]"), function (r) { return r.dataset[kind] === key; })[0];
      if (!row) { if (++tries < 40) setTimeout(look, 100); return; }
      if (kind === "route" && !(row.nextSibling && row.nextSibling.classList && row.nextSibling.classList.contains("route-detail-row"))) row.click();
      row.scrollIntoView({ block: "center", behavior: "smooth" });
      row.classList.add("ss-flash");
      setTimeout(function () { row.classList.remove("ss-flash"); }, 1800);
    })();
  }
  // A search typed on an item page (margintools.app/?find=runecloth): the header search opens with it (12/17/2026).
  function searchFromAddress() {
    var m = /[?&]find=([^&#]*)/.exec(location.search || "");
    if (!m || !$("siteSearch")) return;
    var q = "";
    try { q = decodeURIComponent(m[1].replace(/\+/g, " ")).trim().slice(0, 80); } catch (e) { q = ""; }
    try { history.replaceState(null, "", location.pathname + location.hash); } catch (e) { /* ignore */ }
    if (!q) return;
    $("siteSearch").value = q;
    var bar = document.querySelector(".topbar");
    if (bar) bar.classList.add("searching");
    $("siteSearch").focus();
    siteRender();
  }
  function setupSiteSearch() {
    var input = $("siteSearch"), box = $("siteResults");
    if (!input) return;
    var timer = null;
    input.addEventListener("focus", function () { loadSiteIndex(); if (input.value.trim()) siteRender(); });
    input.addEventListener("input", function () { clearTimeout(timer); timer = setTimeout(siteRender, 120); });
    input.addEventListener("keydown", function (e) {
      var hits = box.querySelectorAll(".ss-hit");
      if (e.key === "ArrowDown" || e.key === "ArrowUp") {
        if (!hits.length) return;
        e.preventDefault();
        siteSel = (siteSel + (e.key === "ArrowDown" ? 1 : -1) + hits.length) % hits.length;
        Array.prototype.forEach.call(hits, function (h, i) { h.classList.toggle("on", i === siteSel); });
        hits[siteSel].scrollIntoView({ block: "nearest" });
      } else if (e.key === "Enter") {
        e.preventDefault();
        if (hits[siteSel] || hits[0]) (hits[siteSel] || hits[0]).click();
      } else if (e.key === "Escape") { siteClose(); input.blur(); }
    });
    document.addEventListener("keydown", function (e) {   // "/" anywhere jumps to the search box
      var t = e.target, typing = t && (t.tagName === "INPUT" || t.tagName === "TEXTAREA" || t.tagName === "SELECT" || t.isContentEditable);
      if (e.key === "/" && !typing && !e.ctrlKey && !e.metaKey && !e.altKey) { e.preventDefault(); input.focus(); }
    });
    document.addEventListener("click", function (e) { if (!e.target.closest || !e.target.closest(".site-search")) siteClose(); });
  }

  // ---- Gold plan: "What should I do with my next hour?" Every way to make gold, ranked for this player with this
  // house's prices this hour. Estimates, labelled as such:
  //  crafting: profit per craft x how many you could make in an hour (up to 60) AND sell within about a day
  //            (a quarter of what sells there a day); flips: what the listings up right now would make (once);
  //  routes: the route's gold per hour at this house; dungeons: gold per hour per player (real clear times when known);
  //  solo farms: per hour at up to 5 runs an hour.
  var PLAN_KEY = "margin-plan";
  var GATHERING = ["Herbalism", "Mining"];
  function planPrefs() {
    var p = {};
    try { p = JSON.parse(localStorage.getItem(PLAN_KEY) || "{}") || {}; } catch (e) { p = {}; }
    if (!p.skills) p.skills = {};
    // Your professions from Margin Tools (an upload code): ticked for you, and a synced skill only ever raises yours.
    var fresh = Object.keys(p.skills).length === 0;
    Object.keys(mySkills || {}).forEach(function (n) {
      var v = Math.min(300, mySkills[n] || 0);
      if (v > 0 && (fresh || (p.skills[n] > 0 && v > p.skills[n]))) p.skills[n] = v;
    });
    if (!p.level) p.level = syncMeta.myLevel || 60;
    if (!p.group) p.group = "solo";
    return p;
  }
  // Typing in a number box updates the plan once you pause (not on every key, and not only when you leave the box).
  var planTimer = null;
  function planSoon(fn) { clearTimeout(planTimer); planTimer = setTimeout(fn, 350); }
  function savePlan(p) {
    try { localStorage.setItem(PLAN_KEY, JSON.stringify(p)); } catch (e) { /* ignore */ }
    if (!(mySkills[$("profession").value] > 0)) applyMySkill($("profession").value);   // Crafting's "My skill" follows Plan
  }
  function planOptions(s, p, got) {
    var routesData = got[0], dj = got[1], flips = got[2], vd = (got[3] && got[3].dungeons) || {};
    var key = activeRuleset + ":" + s.house;
    var cut = houseCut(s.house);
    var out = [];
    // crafting
    professionNames().forEach(function (prof) {
      var skill = p.skills[prof];
      if (!(skill > 0)) return;
      var rows = computeRows(data, Object.assign({}, s, { profession: prof, rankBy: "profit", search: "", tier: "",
        maxSkill: skill, hideIncomplete: true, hideScarce: false, minListings: 0 }));
      rows.filter(craftBelievable).slice(0, 40).forEach(function (r) {
        var sd = soldFor(r.itemId, s.house);
        if (!sd || sd.avg < 1) return;
        var n = craftCount(r, sd.avg, 60);
        if (n < 1) return;
        out.push({ kind: "craft", title: "Craft and sell: " + r.name + (craftCooldown(r) ? " (cooldown, one at a time)" : " ×" + n), value: r.profit * n * 10000, per: "",
          sub: prof + " " + (r.skill || "") + " · +" + formatGold(r.profit) + " each · about " + formatCount(sd.avg) + " sell a day there",
          go: "Open in Crafting", href: "#p=" + encodeURIComponent(prof) + "&r=" + activeRuleset + "&h=" + s.house + sidePart() + "&t=rank", search: r.name,
          listKey: prof + ":" + r.id, listN: n, item: r.name });
      });
    });
    // farm routes
    GATHERING.forEach(function (prof) {
      var skill = p.skills[prof];
      if (!(skill > 0) || !routesData) return;
      routeRows(routesData, data, Object.assign({}, s, { gBasis: "p25", gCut: cut }), prof, skill).slice(0, 2).forEach(function (r) {
        if (!(r.perHour > 0)) return;
        out.push({ kind: "route", title: "Farm route: " + r.route.zone + (prof === "Mining" ? " ore" : " herbs"), value: r.perHour * 10000, per: "/hr",
          sub: prof + " " + r.route.skill + "+ · about " + r.route.nodes_per_hour + " nodes an hour · follow it in game with Margin Tools",
          go: "See the route", href: "#s=routes&r=" + activeRuleset + "&h=" + s.house + sidePart() });
      });
    });
    // dungeons and solo farms
    if (dj) {
      var drows = dungeonRows(dj, key, p.group === "solo" ? 1 : 0, p.level, vd) || [];
      if (p.group !== "solo") {
        drows.slice(0, 2).forEach(function (r) {
          out.push({ kind: "dungeon", title: "Dungeon: " + r.d.name, value: r.perHour, per: "/hr",
            sub: "Group of " + r.players + " · " + (r.real ? "real clear time " : "about ") + r.minutes + " min · gold per hour each",
            go: "See dungeons", href: "#s=dungeons&r=" + activeRuleset + "&h=" + s.house + sidePart() });
        });
      }
      (soloFarmRows(dj, key) || []).filter(function (r) { return r.perHour > 0 && (!r.f.level || r.f.level <= p.level); }).slice(0, 1).forEach(function (r) {
        out.push({ kind: "farm", title: "Solo farm: " + r.f.name, value: r.perHour, per: "/hr",
          sub: (r.f["class"] ? r.f["class"] + " · " : "") + "up to 5 runs an hour · from guides, not yet measured",
          go: "See solo farms", href: "#s=dungeons&r=" + activeRuleset + "&h=" + s.house + sidePart() });
      });
    }
    // flips (once, not per hour)
    if (flips) {
      var res = flipRows(flips, key, 0, "", cut, data.names);
      var ft = flipTotal(res), good = ft.good, total = ft.total;
      if (total > 0) {
        out.push({ kind: "flips", title: "Flips at " + houseName(s.house), value: total * 10000, per: "",
          sub: good.length + (good.length === 1 ? " listing" : " listings") + " below what it sells for, right now · a few minutes of work, once",
          go: "See flips", href: "#s=flips&r=" + activeRuleset + "&h=" + s.house + sidePart() });
      }
    }
    out.sort(function (a, b) { return b.value - a.value; });
    return out;
  }
  // A number box that puts the cursor after the number when tapped (a number-type box on phones puts it in front,
  // and the cursor can't be moved by code there), with the phone's number pad, and digits only.
  function caretToEnd(box) {
    box.focus();
    setTimeout(function () { try { var n = box.value.length; box.setSelectionRange(n, n); } catch (e) { /* ignore */ } }, 0);
  }
  function numBox(value, digits) {
    var box = document.createElement("input");
    box.type = "text"; box.inputMode = "numeric"; box.pattern = "[0-9]*"; box.maxLength = digits; box.autocomplete = "off";
    box.className = "numbox";
    box.value = value;
    box.addEventListener("focus", function () { caretToEnd(box); });
    box.addEventListener("input", function () { var v = box.value.replace(/[^0-9]/g, ""); if (v !== box.value) box.value = v; });
    return box;
  }
  // Plan's side column (below the list on phones): Margin Tools, and your top craft as a shopping list.
  function renderPlanSide(top) {
    var side = $("planSide");
    if (!side) return;
    side.textContent = "";
    var ig = el("div", null, "side-card side-ig");
    ig.appendChild(el("div", "In game", "side-l"));
    ig.appendChild(el("p", "Today's best craft, flip, dungeon and route on your Margin Tools home screen."));
    ig.appendChild(el("code", "/margin", "ig-cmd"));
    if (!usesAddon) {
      var get = el("a", "Get Margin Tools \u2192", "side-get");
      get.href = "https://www.curseforge.com/wow/addons/margintools"; get.target = "_blank"; get.rel = "noopener noreferrer";
      ig.appendChild(get);
    }
    side.appendChild(ig);
    if (top && top.listKey) {
      var sc = el("div", null, "side-card");
      sc.appendChild(el("div", "Shopping list", "side-l"));
      sc.appendChild(el("p", "Everything to buy for " + top.item + " \u00d7" + top.listN + ", ready to send to Margin Tools and buy at the auction house."));
      var add = button("Add to shopping list", "navbtn primary", function () {
        list[top.listKey] = (list[top.listKey] || 0) + top.listN;
        saveObj("forever-list", list);
        updateListCount();
        bumpPill();
        add.textContent = "Added \u2713";
      });
      sc.appendChild(add);
      side.appendChild(sc);
    }
  }
  var planOpen = null;   // the picker: open (choosing) or folded into one line; null until the first draw
  function renderPlan(s) {
    var box = $("planBody");
    var p = planPrefs();
    // the form: professions (with skill), level, solo or group
    var form = $("planForm");
    if (!form.dataset.built) {
      form.dataset.built = "1";
      var chips = el("div", null, "plan-chips");
      professionNames().concat(GATHERING).forEach(function (prof) {
        var wrap = el("label", null, "plan-prof");
        var cb = document.createElement("input");
        cb.type = "checkbox"; cb.checked = p.skills[prof] > 0;
        var num = numBox(String(p.skills[prof] || 300), 3);
        num.setAttribute("aria-label", prof + " skill");
        num.hidden = !cb.checked;
        num.addEventListener("click", function (e) { e.preventDefault(); caretToEnd(num); });   // typing a skill mustn't untick it
        function sync() {
          var q = planPrefs();
          if (cb.checked) q.skills[prof] = Math.max(1, Math.min(300, parseInt(num.value, 10) || 300)); else delete q.skills[prof];
          num.hidden = !cb.checked;
          wrap.classList.toggle("on", cb.checked);
          savePlan(q);
          render();
        }
        cb.addEventListener("change", sync);
        num.addEventListener("change", sync);
        num.addEventListener("input", function () { planSoon(sync); });   // as you type, not only when you leave the box
        wrap.classList.toggle("on", cb.checked);
        wrap.appendChild(cb);
        var nm = el("span", prof, "pp-name");
        nm.title = prof;
        wrap.appendChild(nm);
        wrap.appendChild(num);
        chips.appendChild(wrap);
      });
      form.appendChild(chips);
      var row = el("div", null, "plan-row");
      var lv = el("label", "Level ", "field");
      var lvi = numBox(String(p.level), 2);
      function syncLevel() { var q = planPrefs(); q.level = Math.max(1, Math.min(60, parseInt(lvi.value, 10) || 60)); savePlan(q); render(); }
      lvi.addEventListener("change", syncLevel);
      lvi.addEventListener("input", function () { planSoon(syncLevel); });
      lv.appendChild(lvi);
      row.appendChild(lv);
      var grp = el("label", "Playing ", "field");
      var gs = document.createElement("select");
      [["solo", "Solo"], ["group", "With a group"]].forEach(function (o) { var op = el("option", o[1]); op.value = o[0]; gs.appendChild(op); });
      gs.value = p.group;
      gs.addEventListener("change", function () { var q = planPrefs(); q.group = gs.value; savePlan(q); render(); });
      grp.appendChild(gs);
      row.appendChild(grp);
      row.appendChild(button("Done", "navbtn primary plan-done", function () { planOpen = false; render(); window.scrollTo(0, 0); }));
      form.appendChild(row);
      // folded: one line with your choices, and Edit to open the picker again
      var sum = el("div", null, "plan-sum");
      sum.id = "planSum";
      form.parentNode.insertBefore(sum, form);
    }
    var hasSkills = Object.keys(p.skills).length > 0;
    if (planOpen === null) planOpen = !hasSkills;   // first visit: open; afterwards folded
    var panel = form.parentNode;
    panel.classList.toggle("folded", !planOpen);
    var sumEl = $("planSum");
    sumEl.textContent = "";
    sumEl.appendChild(el("span", "You:", "plan-sum-l"));
    var bits = Object.keys(p.skills).sort().map(function (k) { return k + " " + p.skills[k]; });
    bits.push("level " + p.level, p.group === "group" ? "with a group" : "solo");
    sumEl.appendChild(el("span", bits.join(" \u00b7 "), "plan-sum-t"));
    sumEl.appendChild(button("Edit", "linkish plan-edit", function () { planOpen = true; render(); }));
    Promise.all([loadRoutes(), loadDungeons(), loadFlips(), loadVerified()]).then(function (got) {
      box.textContent = "";
      var any = Object.keys(p.skills).length > 0;
      var list = planOptions(s, p, got).slice(0, 8);
      if (!list.length) {
        box.appendChild(note(any ? "Nothing to suggest with these choices at this house yet. Try another profession or a higher skill." :
          "Tick your professions above (and your skill in each) to see what's worth doing.", "empty"));
        return;
      }
      var wrap = el("div", null, "plan-list");
      if (!list.length) renderPlanSide(null);
      list.forEach(function (o, i) {
        // one row: rank, what to do (and one detail line), the gold, and a › (the whole row opens it)
        var card = el("a", null, "plan-pick" + (i === 0 ? " top" : ""));
        card.href = o.href;
        card.title = o.go;
        card.appendChild(el("span", String(i + 1), "plan-n"));
        var mid = el("span", null, "plan-mid");
        mid.appendChild(el("span", o.title, "plan-t"));
        mid.appendChild(el("span", o.sub, "plan-s"));
        card.appendChild(mid);
        var g = o.value / 10000;   // estimates: whole gold (silver under 1g)
        card.appendChild(el("span", "~" + (g >= 1 ? Math.round(g).toLocaleString("en-US") + "g" : Math.max(1, Math.round(g * 100)) + "s") + o.per,
          o.per ? "pos plan-v" : "pos plan-v once"));
        card.appendChild(el("span", "\u203a", "plan-ch"));
        var go = card;
        go.addEventListener("click", function (e) {
          e.preventDefault();
          var h = {};
          o.href.slice(1).split("&").forEach(function (part) { var kv = part.split("="); h[kv[0]] = decodeURIComponent(kv[1] || ""); });
          if (h.p) {   // a crafting link picks the profession too: the page reads it from the address
            try { sessionStorage.setItem("margin-plan-search", o.search || ""); } catch (err) { /* ignore */ }
            location.hash = o.href.slice(1);
            location.reload();
            return;
          }
          activeSection = sectionFromHash(h) || activeSection;
          render();
          window.scrollTo(0, 0);
        });
        wrap.appendChild(card);
      });
      box.appendChild(wrap);
      renderPlanSide(list.filter(function (x) { return x.listKey; })[0]);
      box.appendChild(note("Estimates with " + houseName(s.house) + "'s prices this hour. Crafting counts only what you could sell within about a day; " +
        "flips are a one-off, not per hour. Routes and dungeons use players' real runs where Margin has them."));
    });
  }
  function renderPrices(s) {
    var body = $("pricesBody");
    var token = ++pricesToken;
    renderTopTraded(s);
    placeholder(body, 4);
    loadHistIndex().then(function (idx) {
      if (token !== pricesToken) return;
      body.textContent = "";
      if (!idx) { body.appendChild(note("Price history fills in after the next hourly update. Check back soon.", "empty")); return; }
      if (!pricesItem) {
        var started = new Date(idx.started * 1000);
        body.appendChild(note("Margin has price history for " + Object.keys(histNames).length.toLocaleString() +
          " items at every auction house, recorded every hour since " + mdy(started) +
          (region === "us" ? " (Horde PvP has older history too)" : "") + ". Each item keeps 30 days."));
        return;
      }
      var id = String(pricesItem);
      loadShard(Number(id) % idx.shards).then(function (sh) {
        if (token !== pricesToken) return;
        body.textContent = "";
        var name = histNames[id] ? histNames[id][0] : "Item " + id;
        var quality = qualityOf(id, histNames[id] ? histNames[id][1] : 1);
        if ($("pSearch").value === "") $("pSearch").value = name;
        // One card: name with where and how sure under it (Item page on the right), then Add, then the numbers.
        var card = el("div", null, "pcard");
        var head = el("div", null, "phead");
        var titleCol = el("div", null, "ptitle");
        // name with the house line right under it, both beside the icon (so they line up exactly)
        var nameCol = el("div", null, "pname");
        nameCol.appendChild(itemLink({ id: Number(id), name: name, quality: quality }));
        var meta = el("div", houseName(s.house), "pmeta");
        nameCol.appendChild(meta);
        titleCol.appendChild(withIcon(Number(id), quality, nameCol, name, iconFor("_")));   // a stand-in until its icon is looked up
        head.appendChild(titleCol);
        var slug = histNames[id] && histNames[id][2];
        if (slug && region === "us") {   // its own page (for sharing and search engines); those have the US prices
          var pageLink = el("a", "Item page \u2192", "ppage");
          pageLink.href = "item/" + slug;
          head.appendChild(pageLink);
        }
        card.appendChild(head);
        body.appendChild(card);
        var all = (sh && sh.items && sh.items[id]) || {};
        var key = activeRuleset + ":" + s.house;
        var mine = all[key];
        // Add it to the shopping list (the corner button): how many, then Add.
        var nowInfo = mine ? seriesInfo(mine, idx.today) : null;
        var addRow2 = el("div", null, "padd");
        var aq = el("input", null, "qty");
        aq.type = "number"; aq.min = "1"; aq.step = "1"; aq.value = "1";
        aq.setAttribute("aria-label", "How many " + name + " to add");
        var addBtn = button("Add to shopping list", "navbtn primary", function () {
          var n = Math.max(1, Math.floor(parseFloat(aq.value) || 1));
          addItemToList(id, name, n, nowInfo && nowInfo.now ? nowInfo.now.price / 10000 : null);
          addBtn.textContent = "Added " + n;
          setTimeout(function () { addBtn.textContent = "Add to shopping list"; }, 1500);
        });
        addRow2.appendChild(aq);
        addRow2.appendChild(addBtn);
        addRow2.appendChild(gameCmd("/margin find " + name.toLowerCase(), "In game"));
        card.appendChild(addRow2);
        if (!mine) {
          body.appendChild(note("No price history for " + name + " at " + houseName(s.house) + " yet: it hasn't been listed there in the last 30 days.", "empty"));
        } else {
          var info = seriesInfo(mine, idx.today);
          meta.textContent = houseName(s.house) + " · 30 days · " + info.sure;
          var stats = el("div", null, "stats pstats");
          stats.appendChild(stat("Now", info.now ? formatGold(info.now.price / 10000) : "not listed"));
          stats.appendChild(stat("Normal", info.normal ? formatGold(info.normal / 10000) : "-"));
          var diff = info.now && info.normal ? Math.round((info.now.price / info.normal - 1) * 100) : null;
          stats.appendChild(stat("vs normal", diff === null ? "-" : (diff > 0 ? "+" : "") + diff + "%", diff === null ? "" : (diff <= -10 ? "pos" : (diff >= 10 ? "neg" : ""))));
          card.appendChild(stats);
          var readout = el("p", "Tap or hover the chart for a day's numbers.", "hint preadout");
          body.appendChild(priceChart(info, idx.today, readout));
          var legend = el("div", null, "plegend");
          legend.innerHTML = '<span><i class="lg-line"></i>price</span><span><i class="lg-normal"></i>normal</span><span><i class="lg-bar"></i>listings</span>';
          body.appendChild(legend);
          body.appendChild(readout);
        }
        // Sold per day (sales.json): estimated from listings disappearing between hourly runs, for crafting items.
        var sd = soldFor(Number(id), s.house);
        if (sd) {
          var sold = el("div", null, "hist psold");
          sold.appendChild(el("div", "Sold per day (estimated), last 14 days", "hist-title"));
          var srow = el("div", null, "hrow");
          var bars = soldBars(sd);
          bars.setAttribute("preserveAspectRatio", "none");   // fill the width
          srow.appendChild(bars);
          var lastS = sd.series[sd.series.length - 1] || 0, prevS = sd.series.length > 1 ? sd.series[sd.series.length - 2] || 0 : null;
          srow.appendChild(el("span", "~" + formatCount(sd.avg) + " a day \u00b7 today " + lastS + (prevS === null ? "" : ", yesterday " + prevS), "htext"));
          sold.appendChild(srow);
          sold.appendChild(note("Counted from listings that disappear between hourly updates (expired ones left out), so it's an estimate. Faded bars: part of that day wasn't tracked."));
          body.appendChild(sold);
        } else if (sales && mine) {
          body.appendChild(note("Sales per day are tracked for crafting items: what recipes make, their materials, and gathered herbs, ore, leather and cloth."));
        }
        var rows = Object.keys(all).map(function (k) {
          var inf = seriesInfo(all[k], idx.today);
          return { key: k, now: inf.now ? inf.now.price : null, listed: inf.now ? inf.now.listed : 0 };
        }).filter(function (r) { return r.now; }).sort(function (a, b) { return a.now - b.now; });
        if (rows.length > 1 || (rows.length === 1 && rows[0].key !== key)) {
          body.appendChild(el("h2", "Other houses today", "group-h"));
          var mineNow = (rows.filter(function (r) { return r.key === key; })[0] || {}).now;
          var t = makeTable([{ label: "Auction house" }, { label: "Price", num: true }, { label: "Listed", num: true, hideSm: true }, { label: "" }]);
          rows.forEach(function (r, i) {
            var tag = r.key === key ? el("span", "yours", "rtier") : (i === 0 ? el("span", "cheapest", "pos") :
              (mineNow ? el("span", (r.now >= mineNow ? "+" : "") + Math.round((r.now / mineNow - 1) * 100) + "%", "rtier") : el("span", "")));
            addRow(t, [houseLabelFor(r.key), formatGold(r.now / 10000), r.listed ? String(r.listed) : "-", tag]);
          });
          body.appendChild(t.wrap);
          body.appendChild(note("Today's market price at each house (the cheapest 20% of what's listed). Neutral houses take a 15% cut, faction houses 5%."));
        }
      });
    });
  }
  var deMatsOpen = false;   // the Disenchant section's material prices, folded until opened
  function itemLink(r) {
    var a = document.createElement("a");
    a.href = "https://www.wowhead.com/forever/item=" + r.id;
    a.target = "_blank"; a.rel = "noopener noreferrer";
    a.textContent = r.name;
    a.className = "q" + Math.max(0, Math.min(5, r.quality));
    return a;
  }
  // "Open in game": the Margin Tools command for this, copied with one click (type it in WoW's chat).
  function gameCmd(cmd, label) {
    var b = button("", "gamecmd", function () {
      var done = function (m) { b.lastChild.textContent = m; setTimeout(function () { b.lastChild.textContent = cmd; }, 1600); };
      if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(cmd).then(function () { done("Copied: paste in game chat"); }, function () { window.prompt("Copy this, then paste it in game:", cmd); });
      else window.prompt("Copy this, then paste it in game:", cmd);
    }, "Copy " + cmd + " for Margin Tools in game");
    b.appendChild(el("span", label || "In game", "gc-l"));
    b.appendChild(el("code", cmd));
    return b;
  }
  // Grey outlines of a table while a section's data is on its way (only into an empty box: an update in place keeps
  // what's there until the new rows are ready).
  function placeholder(box, rows) {
    if (!box || box.firstChild) return;
    var sk = el("div", null, "skeleton");
    sk.setAttribute("aria-hidden", "true");
    for (var i = 0; i < (rows || 6); i++) {
      var r = el("div", null, "sk-row");
      r.appendChild(el("span", null, "sk-ic"));
      r.appendChild(el("span", null, "sk-bar"));
      r.appendChild(el("span", null, "sk-num"));
      sk.appendChild(r);
    }
    box.appendChild(sk);
  }
  function renderFlips(s) {
    var box = $("flipsBody");
    var token = ++flipsToken;
    placeholder(box);
    loadFlips().then(function (flips) {
      if (token !== flipsToken) return;
      box.textContent = "";
      if (!flips || !flips.houses) {
        box.appendChild(note("Vendor flips fill in after the next hourly update. Check back soon.", "empty"));
        return;
      }
      var key = activeRuleset + ":" + s.house;
      var cut = houseCut(s.house);
      var res = flipRows(flips, key, s.fMin, s.fSearch, cut, data.names);
      var when = new Date(flips.updated);
      var info = "Snapshot from " + agoText(Date.now() - when.getTime()) + " at " + houseName(s.house) + ". Cheap listings sell fast, so some may already be gone.";
      if (flips.left > 0) info += " Vendor prices are known for " + flips.known + " of " + flips.seen + " items seen on the auction houses so far; more are looked up every hour, so this list will grow.";
      box.appendChild(note(info));

      var vendorBox = el("div"), marketBox = el("div");
      vendorBox.appendChild(el("h2", "Vendor flips", "group-h"));
      var game = flips.game || {};
      if (game.items > 0) {
        vendorBox.appendChild(note("Buy the listing, then sell the item to any vendor. Vendor prices are read from the game itself for " + game.confirmed.toLocaleString() +
          " items" + (game.scanned ? " (game scan from " + mdy(new Date(game.scanned * 1000)) + ")" : "") + "." +
          (game.confirmed_only ? " Only items with a checked price are listed." : " Items marked \"not checked in game\" use Blizzard's web data, which is wrong for some items.") +
          (game.missing > 0 ? " " + game.missing.toLocaleString() + " items on the auction houses aren't in the game scan yet." : "")));
      } else {
        vendorBox.appendChild(note("Buy the listing, then sell the item to any vendor. Vendor prices come from Blizzard's data for WoW Forever, which is wrong for some items, so check what a vendor pays in game (hover the item at a vendor) before buying.", "warn"));
      }
      (flips.no_vendor || []).forEach(function (text) { vendorBox.appendChild(note("Left out: " + text)); });
      vendorBox.appendChild(el("h3", "Right now", "sub-h"));
      if (!res.now.length) {
        vendorBox.appendChild(note("No listings below vendor price at this house in the last snapshot" + (s.fMin || s.fSearch ? " with these filters." : "."), "empty"));
      } else {
        var t = makeTable([{ label: "Item" }, { label: "Profit", num: true }, { label: "Cost", num: true, hideSm: true },
          { label: "Vendor pays", num: true, hideSm: true }, { label: "On the AH for", hideSm: true }]);
        res.now.forEach(function (r) {
          var name = el("div");
          name.appendChild(itemLink(r));
          var d = listingDetail(r);
          name.appendChild(el("div", d.head + " · vendor pays " + formatCoins(r.vendorEach) + " each" + (r.count > 1 || r.qty > 1 ? " · buy all for " + formatGold(r.buyout) : "") +
            d.versions + (r.confirmed ? "" : " (vendor price not checked in game)"), "rtier"));
          var age = Date.now() / 1000 - r.firstSeen;
          addRow(t, [withIcon(r.id, r.quality, name, r.name, KIND_ICONS.coin), el("span", formatGold(r.profit), "pos"), formatGold(r.buyout), formatGold(r.vendor),
            age < 1800 ? "New this hour" : agoText(age * 1000).replace(" ago", "").replace(" minutes", " min")]);
        });
        vendorBox.appendChild(t.wrap);
      }

      vendorBox.appendChild(el("h3", "Keeps showing up cheap", "sub-h"));
      if (!res.repeat.length) {
        vendorBox.appendChild(note("Items seen below vendor price in at least 3 hourly snapshots over the last " + (flips.repeat_days || 7) + " days show here. This list builds up over a few days.", "empty"));
      } else {
        var rt = makeTable([{ label: "Item" }, { label: "Times seen", num: true }, { label: "Best profit", num: true }, { label: "Last seen", hideSm: true }]);
        res.repeat.forEach(function (r) {
          addRow(rt, [withIcon(r.id, r.quality, itemLink(r), r.name, KIND_ICONS.coin), r.times, el("span", formatGold(r.best), "pos"), agoText(Date.now() - r.lastSeen * 1000)]);
        });
        vendorBox.appendChild(rt.wrap);
        vendorBox.appendChild(note("Worth checking at the auction house even when they are not on the list right now."));
      }

      // ---- market flips: far below the item's normal price, to resell at the auction house
      marketBox.appendChild(el("h2", "Market flips", "group-h"));
      var m = flips.market || {};
      var st = m.status || {};
      marketBox.appendChild(note("Listings at least " + (st.min_discount || 25) + "% below what the item normally sells for at this house, to buy and list again. " +
        "Riskier than vendor flips: the profit assumes it sells at its normal price, after the " + Math.round(cut * 100) + "% auction house cut. Deposits are not included."));
      if (!m.status) {
        marketBox.appendChild(note("Margin is starting to learn each item's normal price. Market flips appear here after a few days of price history.", "empty"));
      } else if (!res.market.length) {
        var learningDays = (Date.now() / 1000 - st.started) / 86400;
        var readyAt = new Date((st.started + (st.min_days || 2) * 86400) * 1000);
        var learning = learningDays < (st.min_days || 2) + 0.5;
        var box2 = el("div", null, "learning");
        box2.appendChild(el("b", learning ? "Learning normal prices" : "No market flips at this house right now"));
        box2.appendChild(el("p", learning
          ? "Margin is building price history for every item at every auction house (" + st.tracked.toLocaleString() + " item prices so far). An item needs about " + (st.min_days || 2) +
            " days of history before Margin knows its normal price, so market flips start showing up around " + readyAt.toLocaleDateString("en-US", { weekday: "long" }) + " " + mdy(readyAt) + "."
          : "Nothing at this house is " + (st.min_discount || 25) + "% or more below its normal price in the last snapshot" + (s.fMin || s.fSearch ? " with these filters" : "") +
            ". Normal prices are known for " + st.ready.toLocaleString() + " items so far."));
        marketBox.appendChild(box2);
      } else {
        var mt = makeTable([{ label: "Item" }, { label: "Est. profit", num: true }, { label: "Below normal", num: true, hideSm: true },
          { label: "Cost", num: true, hideSm: true }, { label: "Normally each", num: true, hideSm: true }]);
        res.market.forEach(function (r) {
          var name = el("div");
          name.appendChild(itemLink(r));
          var md = listingDetail(r);
          name.appendChild(el("div", md.head + " · normally " + formatCoins(r.normal) + " each, " +
            Math.round(r.below * 100) + "% below · usually " + Math.round(r.listings) + " listed" + md.versions, "rtier"));
          addRow(mt, [withIcon(r.id, r.quality, name, r.name, KIND_ICONS.coin), el("span", formatGold(r.profit), "pos"), Math.round(r.below * 100) + "%", formatGold(r.buyout), formatGold(r.normal)]);
        });
        marketBox.appendChild(mt.wrap);
        marketBox.appendChild(note("\"Normally\" is the item's usual market price at this house over the last few days: the price at which its cheapest fifth of listings sell, so listings asking far more don't count. Check the auction house before you buy a lot."));
      }
      // Market flips come first when this house has some; otherwise vendor flips lead.
      if (res.market.length) { box.appendChild(marketBox); box.appendChild(vendorBox); }
      else { box.appendChild(vendorBox); box.appendChild(marketBox); }
      box.appendChild(moversBox(flips, key, s.fSearch));
    });
  }

  // Market movers and out of stock (flips.json "movers", copper): prices far from normal, and usually-listed items with none up.
  function moverItem(flips, id) {
    var it = (flips.items && flips.items[id]) || [];
    return { id: id, name: it[0] || data.names[String(id)] || "Item " + id, quality: qualityOf(id, it[1] === undefined ? 1 : it[1]) };
  }
  function moversBox(flips, key, search) {
    var wrap = el("div");
    var mv = flips.movers && flips.movers[key];
    wrap.appendChild(el("h2", "Market movers", "group-h"));
    if (!mv) {
      wrap.appendChild(note(flips.movers ? "Nothing at this house has moved 30% or more from its normal price right now." :
        "Market movers fill in after the next hourly update.", "empty"));
      return wrap;
    }
    var q = (search || "").trim().toLowerCase();
    function keep(r) { return !q || moverItem(flips, r[0]).name.toLowerCase().indexOf(q) !== -1; }
    wrap.appendChild(note("Items whose market price right now is at least 30% above or below their normal price at this house. " +
      "Up means a chance to sell what you have; down means a chance to stock up."));
    var t = makeTable([{ label: "Item" }, { label: "Now", num: true }, { label: "Normally", num: true, hideSm: true }, { label: "Change", num: true }]);
    var rows = mv.up.filter(keep).map(function (r) { return [r, true]; }).concat(mv.down.filter(keep).map(function (r) { return [r, false]; }));
    rows.forEach(function (x) {
      var r = x[0], it = moverItem(flips, r[0]);
      var name = el("div");
      name.appendChild(itemLink(it));
      name.appendChild(el("div", r[3] + " listed now \u00b7 normally " + formatGold(r[1] / 10000), "rtier"));
      var pct = Math.round((r[2] / r[1] - 1) * 100);
      addRow(t, [withIcon(it.id, it.quality, name, it.name, KIND_ICONS.coin), formatGold(r[2] / 10000), formatGold(r[1] / 10000),
        el("span", (pct > 0 ? "\u25b2 +" : "\u25bc ") + pct + "%", pct > 0 ? "pos" : "neg")]);
    });
    if (rows.length) wrap.appendChild(t.wrap);
    else wrap.appendChild(note("Nothing has moved 30% or more" + (q ? " with this search." : " right now."), "empty"));

    wrap.appendChild(el("h2", "Out of stock", "group-h"));
    var out = mv.out.filter(keep);
    if (!out.length) { wrap.appendChild(note("Everything usually listed at this house has at least one listing up" + (q ? " (with this search)." : "."), "empty")); return wrap; }
    wrap.appendChild(note("Usually listed here, but nobody has any up right now. If you have some, you set the price."));
    var ot = makeTable([{ label: "Item" }, { label: "Normally", num: true }, { label: "Usually listed", num: true, hideSm: true }]);
    out.forEach(function (r) {
      var it = moverItem(flips, r[0]);
      var name = el("div");
      name.appendChild(itemLink(it));
      name.appendChild(el("div", "usually " + Math.round(r[2]) + " listed", "rtier show-sm"));
      addRow(ot, [withIcon(it.id, it.quality, name, it.name, KIND_ICONS.coin), formatGold(r[1] / 10000), String(Math.round(r[2]))]);
    });
    wrap.appendChild(ot.wrap);
    return wrap;
  }

  // ---- "Best right now": the top vendor flip, market flip and craft at the chosen house, under the title.
  var bestSig = "", bestToken = 0;
  function houseCut(houseId) {
    var h = data.houses.filter(function (x) { return String(x.id) === String(houseId); })[0] || {};
    return /blackwater|neutral|goblin/i.test(h.name || "") ? 0.15 : (data.ah_cut || 0.05);
  }
  function bestCraft(s) {
    var best = null;
    professionNames().forEach(function (prof) {
      var rows = computeRows(data, Object.assign({}, s, { profession: prof, rankBy: "profit", search: "", tier: "", maxSkill: 0,
        hideIncomplete: true, hideScarce: false, minListings: 3 }));
      // The headline favours crafts that actually sell: profit times how many you could sell in a few hours
      // (sales data), or at least not slow sellers (sell speed), so a 700g item that sells twice a day doesn't win.
      rows.filter(function (r) { return craftBelievable(r) && r.name && !/^Item \d+$/.test(r.name); }).slice(0, 40).forEach(function (r) {
        var score = r.profit;
        var sd = soldFor(r.itemId, s.house);
        if (sd) {
          var n = craftCount(r, sd.avg, 20);
          if (n < 1) return;
          score = r.profit * n;
        } else {
          // without enough sales data, only quick sellers can headline (listings usually gone within 8 hours);
          // the addon's "Today's best" uses the same rule (tools/best_of_day.js)
          var h = turnover && turnover[(data.ruleset || 1) + ":" + s.house];
          var hrs = h && h[String(r.itemId)];
          if (hrs === undefined || hrs === null || hrs > 8) return;
        }
        if (!best || score > best.score) best = { prof: prof, row: r, score: score };
      });
    });
    return best;
  }
  // Every flip at a house, summed the same way wherever it shows (Plan's list and the hero beside the best craft)
  function flipTotal(res) {
    var good = ((res && res.market) || []).concat((res && res.now) || []).filter(function (r) { return r.profit > 0; });
    return { good: good, total: good.slice(0, 12).reduce(function (a, r) { return a + r.profit; }, 0) };
  }
  function openBestRecipe(craft) {
    activeSection = "crafting";
    activeTab = "rank";
    if ($("profession").value !== craft.prof) { $("profession").value = craft.prof; fillTiers(craft.prof, ""); }
    render();
    showRecipe(craft.prof + ":" + craft.row.id);
  }
  // The hero on Plan: today's best craft at your market, big, with what goes in and what it sells for; beside it
  // the best flips. Numbers only from the hourly prices, worded as today's prices (no promises).
  var bestCraftSig = "";
  function drawBestCraft(hero, s, craft, res, fNow, fMarket, toFlips, settled) {
    var r = craft.row;
    // the same picks as on screen: leave it be (a redraw mid-count would cut the first-visit moment short)
    var sig = [s.house, s.cut, craft.prof, r.id, r.profit, r.cost, r.sell, r.listings, fNow && fNow.id, fNow && fNow.profit,
      fMarket && fMarket.id, fMarket && fMarket.profit, flipTotal(res).total].join("|");
    if (sig === bestCraftSig && hero.firstChild) { hero.hidden = false; if (settled) bestCraftLanded(hero); return; }
    bestCraftSig = sig;
    hero.textContent = "";
    var main = el("div", null, "bc-main");
    var kick = el("p", null, "bc-kick");
    kick.appendChild(document.createTextNode("The best craft at "));
    kick.appendChild(el("b", houseName(s.house)));
    kick.appendChild(document.createTextNode(" right now"));
    main.appendChild(kick);
    var h = el("h2", null, "bc-h");
    var a = document.createElement("a");
    a.href = "#"; a.textContent = r.name;
    a.addEventListener("click", function (e) { e.preventDefault(); openBestRecipe(craft); });
    h.appendChild(a);
    main.appendChild(withIcon(r.itemId, qualityOf(r.itemId), h, r.name));
    main.lastChild.classList.add("bc-name");
    var num = el("div", "+" + formatGold(r.profit), "bc-profit pos");
    num.setAttribute("data-gold", String(r.profit));
    main.appendChild(num);
    main.appendChild(el("p", (r.qty > 1 ? "per craft (it makes " + (r.made || r.qty) + ")" : "per craft") + ", after the " + Math.round(s.cut * 100) +
      "% auction cut, at today's prices.", "bc-cap"));
    var led = el("div", null, "bc-ledger");
    function cell(label, value) { var d = el("div"); d.appendChild(el("small", label)); d.appendChild(el("b", value)); led.appendChild(d); }
    if (r.cost !== null && r.cost !== undefined) cell("Materials", "about " + formatGold(r.cost >= 10 ? Math.round(r.cost) : r.cost));
    if (r.sell) cell(r.qty > 1 ? "Sells for (each)" : "Sells for", formatGold(r.sell));
    if (r.listings !== undefined && r.listings !== null) cell("Listed now", Number(r.listings).toLocaleString("en-US"));
    main.appendChild(led);
    var acts = el("div", null, "bc-acts");
    acts.appendChild(button("See the recipe", "bc-go", function () { openBestRecipe(craft); }));
    acts.appendChild(button("Plan my next hour", "bc-plan", function () {
      var t = document.querySelector("#sec-plan .plan-title") || $("sec-plan");
      if (t) t.scrollIntoView({ behavior: "smooth", block: "start" });
    }));
    main.appendChild(acts);
    hero.appendChild(main);
    // beside it: the best vendor flip, the best market flip, and every market flip together
    var side = el("aside", null, "bc-side");
    side.appendChild(el("h3", "Also right now", "bc-sh"));
    var TREND_SVG = '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 26h24"/><path d="M5 21l6-7 6 4 9-11"/><path d="M21 7h5v5"/></svg>';
    function row(id, quality, title, sub, value) {
      var c = el("div");
      c.appendChild(el("div", title, "bc-t"));
      c.appendChild(el("div", sub, "bc-k"));
      var line = el("div", null, "bc-row");
      line.appendChild(withIcon(id, quality, c, title, id ? null : TREND_SVG));
      line.appendChild(el("div", value, "bc-v pos"));
      line.tabIndex = 0;
      line.setAttribute("role", "link");
      line.addEventListener("click", toFlips);
      line.addEventListener("keydown", function (e) { if (e.key === "Enter") toFlips(); });
      side.appendChild(line);
    }
    if (fNow) row(fNow.id, fNow.quality, fNow.name, "Vendor flip: buy it, sell it to a vendor", "+" + formatGold(fNow.profit));
    if (fMarket) row(fMarket.id, fMarket.quality, fMarket.name, "Market flip: listed under its normal price", "+" + formatGold(fMarket.profit));
    var ft = flipTotal(res);
    if (ft.good.length > 1 && ft.total > 0) {
      row(null, 1, "Every flip together", ft.good.length + " listings below what they sell for", "~" + formatGold(ft.total));
    }
    if (side.childNodes.length > 1) {
      var more = document.createElement("a");
      more.href = "#s=flips"; more.className = "bc-more"; more.textContent = "All flips at your market";
      more.addEventListener("click", function (e) { e.preventDefault(); toFlips(); });
      side.appendChild(more);
      hero.appendChild(side);
    }
    hero.classList.toggle("solo", side.childNodes.length <= 1);
    hero.hidden = false;
    if (settled) bestCraftLanded(hero);   // once sales data is in, so the pick doesn't change under it
  }
  // The first-visit moment (12/17/2026): the logo's arrow flies into the profit as it counts up, lands, and the rings
  // fade. Once per device, under 1.5 s, never with reduced motion, and the numbers are right the whole time (the
  // count only draws them; the final value is there from the start for screen readers and copying).
  var LANDED_KEY = "margin-landed";
  function bestCraftLanded(hero) {
    var num = hero.querySelector(".bc-profit");
    if (!num || !num.animate || num.classList.contains("bc-counting")) return;
    try {
      if (localStorage.getItem(LANDED_KEY) === "1") return;
      localStorage.setItem(LANDED_KEY, "1");
    } catch (e) { return; }   // no storage: it couldn't stay once-only, so it doesn't play
    lift();   // (never behind the cover)
    if (window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    var final = parseFloat(num.getAttribute("data-gold"));
    if (!(final > 0)) return;
    var nr = num.getBoundingClientRect();
    if (nr.bottom < 0 || nr.top > (window.innerHeight || 0)) return;   // not on screen: nothing to show it to
    num.setAttribute("aria-label", "+" + formatGold(final));
    function coinHtml(v) {
      return ("+" + formatGold(v)).replace(/[&<>]/g, "").replace(/(\d)([gsc])\b/g, '$1<i class="cn $2" aria-hidden="true">$2</i>');
    }
    var DUR = 800, t0 = null;   // lands with the arrow
    num.classList.add("no-coins", "bc-counting");
    function step(ts) {
      if (t0 === null) t0 = ts;
      var k = Math.min(1, (ts - t0) / DUR), e = 1 - Math.pow(1 - k, 3);
      if (!num.isConnected) return;
      num.innerHTML = coinHtml(k >= 1 ? final : Math.round(final * e * 100) / 100);
      if (k < 1) (window.requestAnimationFrame || setTimeout)(step); else num.classList.remove("no-coins", "bc-counting");
    }
    num.innerHTML = coinHtml(0);
    (window.requestAnimationFrame || setTimeout)(step);
    // the arrow: from the logo in the header to just right of the number
    var logo = document.querySelector(".topbar .brand svg");
    var lr = logo && logo.getBoundingClientRect();
    if (!lr || !lr.width || lr.bottom < 0) return;
    var sx = lr.left + lr.width * 0.75, sy = lr.top + lr.height * 0.25;
    var tx = nr.right + 34, ty = nr.top + nr.height * 0.45;
    var layer = document.createElement("div");
    layer.className = "bc-fly";
    layer.setAttribute("aria-hidden", "true");
    layer.innerHTML = '<svg class="bc-arrow" viewBox="-60 -10 64 20"><g fill="none" stroke="#f3dc9a" stroke-linecap="round" stroke-linejoin="round">' +
      '<path d="M-46 0 L0 0" stroke-width="3.2"/><path d="M0 0 L-11 -6 M0 0 L-11 6" stroke-width="3"/>' +
      '<path d="M-46 0 L-54 -6 M-46 0 L-54 6 M-40 0 L-48 -6 M-40 0 L-48 6" stroke-width="2"/></g></svg>' +
      '<span class="bc-ring"></span><span class="bc-ring r2"></span>';
    document.body.appendChild(layer);
    var arrow = layer.querySelector(".bc-arrow");
    // a gentle arc: three points along it, each pointing the way it's flying
    var mx = (sx + tx) / 2, my = Math.min(sy, ty) - 50;
    function at(x, y, nx, ny) { return "translate(" + x + "px," + y + "px) rotate(" + Math.atan2(ny - y, nx - x) + "rad)"; }
    var q1x = (sx + mx) / 2, q1y = (sy + my) / 2, q2x = (mx + tx) / 2, q2y = (my + ty) / 2;
    logo.animate([{ filter: "drop-shadow(0 0 0 rgba(243,220,154,0))" }, { filter: "drop-shadow(0 0 10px rgba(243,220,154,.9))" },
      { filter: "drop-shadow(0 0 0 rgba(243,220,154,0))" }], { duration: 700, easing: "ease-out" });
    var fly = arrow.animate([
      { transform: at(sx, sy, q1x, q1y), opacity: 0 },
      { transform: at(q1x, q1y, mx, my), opacity: 1, offset: 0.3 },
      { transform: at(q2x, q2y, tx, ty), opacity: 1, offset: 0.7 },
      { transform: at(tx, ty, tx + (tx - q2x), ty + (ty - q2y)), opacity: 1 }
    ], { duration: 720, delay: 80, easing: "cubic-bezier(.3,.1,.3,1)", fill: "forwards" });
    function done() { if (layer.parentNode) layer.parentNode.removeChild(layer); }
    fly.onfinish = function () {
      Array.prototype.forEach.call(layer.querySelectorAll(".bc-ring"), function (rg, i) {
        rg.style.left = (tx + 4) + "px"; rg.style.top = ty + "px";
        rg.animate([{ transform: "translate(-50%,-50%) scale(.4)", opacity: 0.9 }, { transform: "translate(-50%,-50%) scale(" + (i ? 2.4 : 1.5) + ")", opacity: 0 }],
          { duration: 520, delay: i * 90, easing: "ease-out", fill: "forwards" });
      });
      arrow.animate([{ opacity: 1 }, { opacity: 0 }], { duration: 380, delay: 260, fill: "forwards" }).onfinish = done;
    };
    setTimeout(done, 2500);   // whatever happens, it's gone
    window.addEventListener("scroll", done, { once: true, passive: true });
  }
  function renderBest(s) {
    // the house's own cut (15% at Blackwater, 5% elsewhere): the headline says which, so it has to be the real one
    s = Object.assign({}, s, { cut: houseCut(s.house) });
    var sig = [activeRuleset, s.house, s.buyBasis, s.sellBasis, s.cut, !!sales, !!turnover].join("|");   // again once sales data arrives
    if (sig === bestSig) return;
    bestSig = sig;
    var token = ++bestToken;
    var craft = bestCraft(s);
    loadFlips().then(function (flips) {
      if (token !== bestToken) return;
      var box = $("bestNow");
      if (!box) return;
      var parts = [];
      function link(text, go) {
        var a = document.createElement("a");
        a.href = "#"; a.textContent = text;
        a.addEventListener("click", function (e) { e.preventDefault(); go(); });
        return a;
      }
      function toFlips() {
        activeSection = "flips";
        render();
        var target = $("sec-flips");
        if (target) target.scrollIntoView({ behavior: "smooth", block: "start" });
      }
      var res = flips && flips.houses ? flipRows(flips, activeRuleset + ":" + s.house, 0, "", houseCut(s.house), data.names) : null;
      // (items with no name yet, "Item 286982", aren't worth a headline)
      function named(list) { return (list || []).filter(function (x) { return x.name && !/^Item \d+$/.test(x.name); })[0]; }
      var fNow = res && named(res.now), fMarket = res && named(res.market);
      if (fNow) parts.push(["Flip", link(fNow.name, toFlips), fNow.profit]);
      if (fMarket) parts.push(["Market", link(fMarket.name, toFlips), fMarket.profit]);
      if (craft) parts.push(["Craft", link(craft.row.name, function () { openBestRecipe(craft); }), craft.row.profit]);
      box.textContent = "";
      // The best craft as the first thing on the page (12/17/2026), with the flips beside it. Without a craft to
      // show, the short strip as before.
      var hero = $("bestCraft");
      if (hero) {
        hero.hidden = true;
        if (craft) {
          drawBestCraft(hero, s, craft, res, fNow, fMarket, toFlips, !!sales);   // (sales data decides the pick; sell speed only fills in without it)
          box.hidden = true;
          return;
        }
      }
      if (!parts.length) { box.hidden = true; return; }
      // One row per pick: what kind, the item, the profit lined up on the right.
      box.appendChild(el("span", "Best right now", "best-l"));
      parts.forEach(function (p) {
        var row = el("span", "", "best-r");
        row.appendChild(el("span", p[0], "best-k"));
        p[1].className = "best-n";
        row.appendChild(p[1]);
        row.appendChild(el("span", "+" + formatGold(p[2]), "pos best-v"));
        box.appendChild(row);
      });
      box.hidden = false;
    });
  }

  // ---- main render
  function render() {
    if (leaving) return;   // on the way to the other region: what's saved and the address are its own already
    addonLineFor(activeSection);
    var s = currentSettings();
    if (document.body.getAttribute("data-page") !== activeSection) document.body.setAttribute("data-page", activeSection);
    // Best right now is for people Plan doesn't know yet; once you've set professions, your ranked list is the answer.
    var planKnowsYou = Object.keys(planPrefs().skills).length > 0;
    if (activeSection === "plan" && !planKnowsYou && !window.MarginLook) try { renderBest(s); } catch (e) { /* the strip is an extra */ }
    saveSettings(s);
    syncUrl(s);
    updateListCount();
    if (shopOpen) try { renderList(s); } catch (e) { /* the list is an extra */ }
    // One line until you've said which house is yours ("Showing Horde · PvP, US. Is that yours?"), and the finder when it's open.
    $("houseNotice").hidden = houseConfirmed;
    $("houseNoticeName").textContent = houseName(s.house) + ((data.rulesets || []).length > 1 ? " (" + rulesetName(activeRuleset) + ")" : "");
    $("houseNoticeRegion").textContent = region === "us" && (data.other_houses || {}).eu ? ", US" : "";
    $("picker").hidden = !$("houseHelp").open;
    if ($("picker").hidden && $("housePop").hidden) $("houseDim").hidden = true;
    $("houseBarName").textContent = (rsMulti ? rulesetName(activeRuleset) + " \u00b7 " : "") + houseName(s.house);

    var crafting = activeSection === "crafting";
    SECTIONS.forEach(function (name) {
      $("sec-" + name).hidden = name !== activeSection;
      var b = document.querySelector('[data-section="' + name + '"]');
      b.classList.toggle("on", name === activeSection);
      b.setAttribute("aria-pressed", String(name === activeSection));
    });
    var grp = groupOf(activeSection), members = GROUPS[grp];
    lastInGroup[grp] = activeSection;
    Object.keys(GROUPS).forEach(function (g) {
      var gb = document.querySelector('.grp[data-group="' + g + '"]');
      if (!gb) return;
      gb.classList.toggle("on", g === grp);
      gb.setAttribute("aria-pressed", String(g === grp));
    });
    SECTIONS.forEach(function (name) {
      var b = document.querySelector('.sec[data-section="' + name + '"]');
      if (b) b.hidden = members.length < 2 || members.indexOf(name) === -1 || (name === "ledger" && !ledgerHere());
    });
    // Crafting's own tools (Rankings, Craft vs buy...) sit in the same row as Crates, so there's one row of tabs.
    var craftGroup = grp === "crafting";
    var recipesBtn = document.querySelector('.sec[data-section="crafting"]');
    if (recipesBtn) recipesBtn.hidden = true;
    Array.prototype.forEach.call(document.querySelectorAll(".sec.ctab"), function (b) {
      var on = activeSection === "crafting" && activeTab === b.dataset.ctab;
      b.hidden = !craftGroup;
      b.classList.toggle("on", on);
      b.setAttribute("aria-pressed", String(on));
    });
    var subNav = document.querySelector(".sections");
    if (subNav) subNav.hidden = members.length < 2;
    subNavHint();
    // Best right now belongs to Plan; the other tabs go straight to their lists.
    if ($("bestNow") && (activeSection !== "plan" || planKnowsYou)) {
      $("bestNow").hidden = true;
      if ($("bestCraft")) $("bestCraft").hidden = true;
      bestSig = "";
    }
    // phones: the tab row scrolls sideways; keep the open tab in view (after this frame's changes are drawn, and
    // only when the tab changes: reading the layout mid-render made every click wait for a full page layout)
    if (grp !== lastGroupShown) { lastGroupShown = grp; (window.requestAnimationFrame || setTimeout)(function () {
      var nav = document.querySelector(".groups"), on = document.querySelector('.grp[data-group="' + grp + '"]');
      if (!nav || !on || nav.scrollWidth <= nav.clientWidth + 1) return;
      var left = nav.scrollLeft + on.getBoundingClientRect().left - nav.getBoundingClientRect().left - (nav.clientWidth - on.offsetWidth) / 2;
      try { nav.scrollTo({ left: Math.max(0, left), behavior: "smooth" }); } catch (e) { nav.scrollLeft = Math.max(0, left); }
    }); }
    $("rulesetBlock").hidden = !rsMulti;
    // the header's "?" opens the tab's longer intro, where it has one
    (function () {
      var scope = crafting ? $("tab-" + activeTab) : $("sec-" + activeSection);
      if (activeSection === "dungeons") scope = $(activeDtab === "solo" ? "dSolo" : activeDtab === "boards" ? "dBoards" : "dClears");
      $("heroQ").hidden = !(scope && scope.querySelector("p.intro"));
    })();
    // Dungeons: Full clears, Solo farms and Leaderboards as tabs. A page cached from an older build may lack a
    // newer tab (12/20/2026: a two-day-old page had no dBoards and every render stopped here), so a missing one is skipped.
    [["dClears", "clears"], ["dSolo", "solo"], ["dBoards", "boards"]].forEach(function (d) {
      var el = $(d[0]);
      if (el) el.hidden = activeDtab !== d[1];
    });
    Array.prototype.forEach.call(document.querySelectorAll(".sec.dtab"), function (b) {
      var on = activeSection === "dungeons" && activeDtab === b.dataset.dtab;
      b.hidden = activeSection !== "dungeons";
      b.classList.toggle("on", on);
      b.setAttribute("aria-pressed", String(on));
    });
    if (activeSection === "dungeons" && document.querySelector(".sections")) { document.querySelector(".sections").hidden = false; subNavHint(); }
    // The pages with the new look draw themselves (look.js); the rest are drawn here, as before.
    var look = window.MarginLook, own = look && look.owns(activeSection, crafting ? activeTab : activeSection === "dungeons" ? activeDtab : "");
    if (activeSection !== tabSeen[0] || activeTab !== tabSeen[1] || activeDtab !== tabSeen[2]) { tabSeen = [activeSection, activeTab, activeDtab]; requestAnimationFrame(tabInView); }
    if (look) look.turn(own, activeSection + "/" + (crafting ? activeTab : activeSection === "dungeons" ? activeDtab : ""));
    if (own) {
      document.title = crafting ? "WoW Forever " + s.profession + " profits | Margin" : PAGE_TITLES[activeSection];
      look.draw(own, s);
      return;
    }
    if (!crafting) {
      var info = SECTION_INFO[activeSection];
      document.title = PAGE_TITLES[activeSection] || ("Margin - " + info.title);
      $("title").textContent = SHORT_TITLE[activeSection] || info.title;
      $("heroText").textContent = info.text;
      if (activeSection === "dungeons") {
        $("title").textContent = DUNGEON_TAB[activeDtab][0];
        $("heroText").textContent = DUNGEON_TAB[activeDtab][1];
      }
      if (activeSection === "routes") {
        // The real number of zones with a route (Margin's own plus players'), not a number written into the page.
        loadRoutes().then(function (rd) {
          var zones = {};
          ((rd && rd.routes) || []).forEach(function (r) { zones[r.zone] = true; });
          var n = Object.keys(zones).length;
          if (n && activeSection === "routes") $("heroText").textContent = info.text.replace("each zone", n + " zones");
        });
      }
      if (activeSection === "gathering") renderGather(s);
      if (activeSection === "routes") renderRoutes(s);
      if (activeSection === "flips") renderFlips(s);
      if (activeSection === "disenchant") renderDisenchant(s);
      if (activeSection === "dungeons") { if (activeDtab === "boards") renderBoards(s); else renderDungeons(s); }
      if (activeSection === "crates") renderCrates(s);
      if (activeSection === "prices") renderPrices(s);
      if (activeSection === "plan") renderPlan(s);
      if (activeSection === "raid") renderCons(s);
      return;
    }
    var ct = CRAFT_TAB[activeTab] || CRAFT_TAB.rank;

    document.title = "WoW Forever " + s.profession + " profits | Margin";
    $("title").textContent = ct[0] || (s.profession + (activeTab === "lvl" ? " leveling" : " profits"));
    $("heroText").textContent = ct[1];
    $("profIcon").innerHTML = iconFor(s.profession);
    $("profBtnLabel").textContent = s.profession;
    Array.prototype.forEach.call($("profMenu").children, function (li) { li.setAttribute("aria-selected", String(li.dataset.value === s.profession)); });
    $("rankField").hidden = activeTab !== "rank";
    markFilters(s);
    TABS.forEach(function (t) {
      $("tab-" + t).hidden = t !== activeTab;
      var b = document.querySelector('[data-tab="' + t + '"]');
      b.className = "tab" + (t === activeTab ? " on" : "");
      b.setAttribute("aria-selected", String(t === activeTab));
    });
    if (activeTab === "rank") renderRank(s);
    else if (activeTab === "cvb") renderCvb(s);
    else if (activeTab === "hunt") renderHunt(s);
    else if (activeTab === "lvl") renderLvl(s);
  }

  // The address: the section as a clean path (/crafting, /prices ...), your choices after the #.
  // (Published copies of the page sit at each path; see tools/section_pages.py. Old #s=... links still open.)
  // margintools.app/tiktok, /youtube and /instagram (12/29/2026): the same page, so the traffic report can say which profile
  // brought someone. The address becomes the normal one as soon as the visit is counted (count.js), or it'd count every page after it.
  var FROM = /\/(tiktok|youtube|instagram)(\.html)?$/;
  window.addEventListener("margin:counted", function () { if (pageReady && FROM.test(location.pathname)) syncUrl(currentSettings()); });
  function sectionPath(name) {
    // a page opened from a file or an unusual path keeps its address as it is (only the part after # changes)
    var here = location.pathname;
    var base = here.replace(/[^\/]*$/, "");
    var leaf = here.slice(base.length).replace(/\.html$/, "");
    if (FROM.test(here) && (window.marginCounted || (placed && placed.s !== name))) return base + name;
    if (location.protocol === "file:" || (leaf && leaf !== "index" && SECTIONS.indexOf(leaf) === -1)) return here;
    return base + name;
  }
  function syncUrl(s) {
    var place = "r=" + encodeURIComponent(activeRuleset) + "&h=" + encodeURIComponent(s.house) + sidePart();
    var hash = activeSection === "crafting"
      ? "#p=" + encodeURIComponent(s.profession) + "&" + place + "&t=" + activeTab
      : "#" + place + (activeSection === "prices" && pricesItem ? "&i=" + pricesItem : "");
    // Dungeons: the tab (and on Leaderboards the dungeon picked), so a reload comes back to the same board
    if (activeSection === "dungeons" && activeDtab !== "clears") {
      hash += "&d=" + activeDtab + (activeDtab === "boards" && lb.d ? "&b=" + encodeURIComponent(lb.d) : "");
    }
    var path = sectionPath(activeSection);
    if (path === location.pathname && !/^\/?$/.test(path) && SECTIONS.indexOf(path.replace(/^.*\//, "").replace(/\.html$/, "")) === -1) {
      hash = "#s=" + activeSection + "&" + hash.slice(1);   // address can't carry the section: keep it after the #
    }
    // Another page is a step the browser's Back can undo (12/28/2026: it used to leave the site); a new choice on the same
    // page only changes the address.
    var at = { s: activeSection, t: activeTab, d: activeDtab },
      moved = placed && !steppingBack && (at.s !== placed.s || (at.s === "crafting" && at.t !== placed.t) || (at.s === "dungeons" && at.d !== placed.d));
    placed = at;
    var own = moved && window.MarginLook && window.MarginLook.took();   // (a phone's open sheet was a step already)
    try { history[moved && !own ? "pushState" : "replaceState"](at, "", path + hash); } catch (e) { /* ignore */ }
  }
  var placed = null, steppingBack = false;
  window.addEventListener("popstate", function (e) {
    var to = e.state;
    if (window.MarginLook && window.MarginLook.stepped()) return;   // (it closed the sheet on a phone)
    if (to && to.s === activeSection && (to.s !== "crafting" || to.t === activeTab) && (to.s !== "dungeons" || to.d === activeDtab)) return;
    if (!to || !to.s || !pageReady || SECTIONS.indexOf(to.s) < 0) return;
    startLeaving(function () {
      activeSection = to.s;
      if (to.s === "crafting" && to.t) activeTab = to.t;
      if (to.s === "dungeons" && to.d) activeDtab = to.d;
      steppingBack = true;
      try { render(); } finally { steppingBack = false; }
    });
  });
  // The section named by the address's path (/crafting, /prices.html), or null.
  function sectionFromPath() {
    var leaf = location.pathname.replace(/^.*\//, "").replace(/\.html$/, "").toLowerCase();
    return SECTIONS.indexOf(leaf) !== -1 ? leaf : null;
  }
  // Which section a link asks for: #s=gathering&..., a short link like #gathering, or a crafting link (#p=...).
  function sectionFromHash(hash) {
    if (SECTIONS.indexOf(hash.s) !== -1) return hash.s;
    if (hash.p) return "crafting";   // a crafting link (#p=Tailoring...) wins over the path it was opened on
    var fromPath = sectionFromPath();
    if (fromPath) return fromPath;
    var bare = String(location.hash || "").replace(/^#/, "").toLowerCase();
    if (bare === "gather") bare = "gathering";
    if (bare === "route" || bare === "farm") bare = "routes";
    if (bare === "craft") bare = "crafting";
    if (SECTIONS.indexOf(bare) !== -1) return bare;
    if (hash.p || hash.t) return "crafting";
    return null;
  }
  function readHash() {
    var out = {};
    String(location.hash || "").replace(/^#/, "").split("&").forEach(function (part) {
      var kv = part.split("=");
      if (kv[0] && kv[1]) { try { out[kv[0]] = decodeURIComponent(kv[1]); } catch (e) { /* ignore */ } }
    });
    return out;
  }
  var THEMES = ["dark", "graphite", "light"];
  var THEME_NAMES = { dark: "Margin", graphite: "Graphite", light: "Light" };
  function applyTheme(theme) {
    if (THEMES.indexOf(theme) === -1) theme = "dark";
    document.documentElement.setAttribute("data-theme", theme);
    var btn = $("themeBtn");
    // Three looks: Margin (navy and gold), Graphite (black and gray) and Light. The button names the one showing.
    if (btn) {
      btn.textContent = "Theme: " + (THEME_NAMES[theme] || "Margin");
      btn.title = "Change the colors (Margin, Graphite, Light)";
    }
    try { localStorage.setItem("forever-theme", theme); } catch (e) { /* ignore */ }
  }
  function ahTypeFromCut(p) { return p === 5 ? "faction" : (p === 15 ? "neutral" : "custom"); }
  // After a sync (an upload code with your professions): your professions and skill in the header, and a menu.
  var CLASS_COLORS = { WARRIOR: "#c69b6d", PALADIN: "#f48cba", HUNTER: "#aad372", ROGUE: "#fff468", PRIEST: "#ffffff", SHAMAN: "#0070dd",
    MAGE: "#3fc7eb", WARLOCK: "#8788ee", DRUID: "#ff7c0a" };
  function renderMe() {
    if (!$("meBtn")) return;
    var st = syncMeta;
    var profs = Object.keys(mySkills || {}).filter(function (n) { return mySkills[n] > 0; }).sort(function (a, b) { return mySkills[b] - mySkills[a]; });
    var synced = profs.length > 0 || !!st.syncedAt;
    // Upload stays in the header either way (8 Dec): once you've uploaded, "✓ Synced" sits beside it
    $("meBtn").hidden = !synced;
    document.querySelector(".topbar").classList.toggle("synced", !!synced);   // (then "Get the addon" makes room: they have it)
    if (!synced) return;
    var box = $("meProfs");
    box.textContent = "";
    profs.slice(0, 2).forEach(function (n) {
      var w = el("span", "", "me-p");
      w.title = n + " " + mySkills[n];
      var ic = el("span", "", "me-ic");
      ic.innerHTML = iconFor(n);
      w.appendChild(ic);
      w.appendChild(el("b", String(mySkills[n])));
      box.appendChild(w);
    });
    var cls = String(st.myClass || "").toUpperCase();
    $("meAv").textContent = cls ? cls.charAt(0) : "\u2713";
    // your class colour once a code has carried it (Margin Tools 1.7.16+); until then a green tick: synced
    $("meAv").style.borderColor = $("meAv").style.color = CLASS_COLORS[cls] || "var(--pos)";
    $("meAv").title = cls ? cls.charAt(0) + cls.slice(1).toLowerCase() + " \u00b7 synced" : "Synced from Margin Tools";
    var m = $("meMenu");
    m.textContent = "";
    m.appendChild(el("div", "Synced from Margin Tools", "me-h"));
    profs.forEach(function (n) { var r = el("div", "", "me-row"); r.appendChild(el("span", n)); r.appendChild(el("b", String(mySkills[n]))); m.appendChild(r); });
    // The Windows app sends for you, but only a browser connected to it hears of it (12/28/2026, Zach: "Why does my own
    // website say I last synced 7 days ago when I have the companion app?"): so it says whose time this is.
    var viaApp = window.MarginSync && MarginSync.app && MarginSync.app(), auto = window.MarginSync && MarginSync.status && MarginSync.status().s === "synced";
    if (st.syncedAt) m.appendChild(el("div", (viaApp && viaApp.sent >= st.syncedAt ? "The Windows app synced " : auto ? "Last synced " : "This browser last synced ") +
      agoText(Date.now() - st.syncedAt), "me-note"));
    if (!viaApp && !auto) m.appendChild(el("div", "Using the Windows app? Turn on \u201cKeep margintools.app up to date\u201d in it.", "me-note"));
    var a = el("a", "Upload again", "navbtn primary");
    a.href = "upload.html";
    m.appendChild(a);
  }
  // Auto sync (sync.js) read your MarginScanner.lua and set who you are on this device: take it in here too, or the
  // next save of the page's settings would put the old values back. Your house changes only when the file says so.
  var pendingSync = false;
  function applySync(e) {
    if (!pageReady) { pendingSync = e || true; return; }
    var s = loadSettings(), came = e && e.detail && e.detail.house;
    // Margin Tools says you play in Europe and the page shows the US: open it there
    if (came && came.side === "eu" && region !== "eu" && !window.marginNoEurope) { crossOver("eu:" + came.house); return; }
    mySkills = s.mySkills && typeof s.mySkills === "object" ? s.mySkills : mySkills;
    if (s.myLevel && s.myLevel !== syncMeta.myLevel) $("dLevel").value = s.dunLevel || String(s.myLevel);
    syncMeta = { myClass: s.myClass || syncMeta.myClass, syncedAt: s.syncedAt || syncMeta.syncedAt, myLevel: s.myLevel || syncMeta.myLevel };
    var here = sideKey(activeRuleset);   // (a sync from the other side of the ocean leaves the house you see alone)
    Object.keys(s.houses || {}).forEach(function (r) { if (r !== here) houseMap[r] = s.houses[r]; });
    Object.keys(s.confirmed || {}).forEach(function (r) { if (r !== here) confirmedMap[r] = s.confirmed[r]; });
    var h = s.houses && s.houses[here];
    var sel = $("house");
    if (h && sel && String(h) !== sel.value && Array.prototype.some.call(sel.options, function (o) { return o.value === String(h); })) {
      sel.value = String(h);
      markChosenHouse();
    }
    if (h && s.confirmed && s.confirmed[here]) houseConfirmed = true;
    renderMe();
    render();
    if (e && e.detail && e.detail.linked && $("meMenu").hidden) $("meBtn").click();   // just connected to the Windows app: here's what it brought
  }
  window.addEventListener("margin:synced", applySync);
  window.addEventListener("margin:ledger", function () { if (pageReady) render(); });   // (the app sent new gold, or it was switched off)
  function agoText(ms) {
    var m = Math.round(ms / 60000);
    if (m < 2) return "just now";
    if (m < 90) return m + " minutes ago";
    var h = Math.round(m / 60);
    return h < 48 ? h + " hours ago" : Math.round(h / 24) + " days ago";
  }

  // Skill levels from your upload code (Margin Tools): picking a profession fills "My skill" for it.
  var mySkills = {};
  // Your skill for a profession: from your upload code, or else what you typed in Plan.
  function skillFor(prof) {
    if (mySkills[prof] > 0) return mySkills[prof];
    var ps = savedPlan().skills || {};
    return ps[prof] > 0 ? ps[prof] : 0;
  }
  function savedPlan() {   // only what you actually saved in Plan, not its defaults
    try { return JSON.parse(localStorage.getItem("margin-plan") || "null") || {}; } catch (e) { return {}; }
  }
  // Plan's professions start Gathering, so you never type them twice (Dungeons: see dunLevel, where settings load).
  function seedFromPlan() {
    var p = savedPlan(), sk = p.skills || {};
    var gath = ["Herbalism", "Mining"].filter(function (n) { return sk[n] > 0; });
    if ($("rProf") && !$("rProf").value && !$("rSkill").value && gath.length) {
      if (gath.length === 1) $("rProf").value = gath[0];
      $("rSkill").value = String(Math.max.apply(null, gath.map(function (n) { return skillFor(n); })));
    }
  }
  function applyMySkill(prof) {
    var v = skillFor(prof);
    if (v > 0) $("maxSkill").value = String(v);
  }
  // The In game strip: each section's twin in Margin Tools, with the command that opens it.
  var IN_GAME = {
    plan: ["Today's best craft, flip, dungeon and route on your home screen", "/margin"],
    crafting: ["Profit per craft in your profession window, and shopping lists you buy at the auction house", "/margin list"],
    crates: ["Shopping lists for your crate fills, bought from the auction house panel", "/margin list"],
    gathering: ["Gold per hour as you gather, at your auction house's prices", "/margin gold"],
    routes: ["Follow these routes with a gold arrow, on your minimap and world map", "/margin route"],
    prices: ["Normal prices on every item tooltip, and deal tags at the auction house", "/margin find"],
    flips: ["Deal tags on underpriced listings, right in the auction house", "/margin ah on"],
    disenchant: ["Queue your bags by disenchant value, one key per item", "/margin de"],
    dungeons: ["A dungeon tracker: bosses, clear timer and gold earned, live", "/margin tracker"],
    raid: ["Your raid shopping list, bought from the auction house panel", "/margin list"] };
  var usesAddon = false, syncMeta = {};
  function addonLineFor(sec) {
    var g = IN_GAME[sec] || IN_GAME.plan;
    if (!$("inGame")) return;
    $("inGameText").textContent = g[0];
    $("inGameCmd").textContent = g[1];
    $("inGameGet").hidden = usesAddon;
  }
  function onProfessionChange() {
    $("profWrap").className = "select-wrap touched";
    applyMySkill($("profession").value);
    fillTiers($("profession").value, "");
    render();
  }


  function init() {
    var saved = loadSettings();
    var hash = readHash();
    houseMap = Object.assign({}, saved.houses || {});
    confirmedMap = Object.assign({}, saved.confirmed || {});
    if (!saved.houses && saved.house) houseMap[baseRuleset] = saved.house;
    if (saved.houseConfirmed && !saved.confirmed) confirmedMap[baseRuleset] = true;
    // Realm types share the same auction houses, so the site now lists one set of houses. A visitor who picked a house
    // under another realm type (saved, or in an old shared link) keeps that house.
    var oneSet = (data.rulesets || []).length <= 1;
    if (oneSet && saved.ruleset !== undefined && String(saved.ruleset) !== String(activeRuleset) && houseMap[saved.ruleset] && !houseMap[activeRuleset]) {
      houseMap[activeRuleset] = houseMap[saved.ruleset];
      if (confirmedMap[saved.ruleset]) confirmedMap[activeRuleset] = true;
    }
    if (hash.h && (oneSet || !hash.r || String(hash.r) === String(activeRuleset)) && data.prices[hash.h]) houseMap[sideKey(activeRuleset)] = hash.h;
    fillHouses(houseMap[sideKey(activeRuleset)]);

    var rsList = data.rulesets || [];
    if (rsList.length > 1) {
      rsList.forEach(function (r) {
        var option = el("option", r.name);
        option.value = String(r.id);
        $("ruleset").appendChild(option);
      });
      $("ruleset").value = String(activeRuleset);
      rsMulti = true;
      $("ruleset").addEventListener("change", function () {
        var sel = $("ruleset"), id = parseInt(sel.value, 10);
        houseMap[sideKey(activeRuleset)] = $("house").value;
        confirmedMap[sideKey(activeRuleset)] = houseConfirmed;
        sel.disabled = true;
        loadRuleset(id).then(function (rd) {
          applyRuleset(rd);
          fillHouses(houseMap[sideKey(id)]);
          houseConfirmed = !!confirmedMap[sideKey(id)];
          buildFinder();
          rankLimit = RANK_PAGE;
          sel.disabled = false;
          render();
        }).catch(function () {
          sel.value = String(activeRuleset);
          sel.disabled = false;
          var box = $("errors");
          box.textContent = "Could not load prices for that realm type right now. Try again in a minute.";
          box.hidden = false;
          setTimeout(function () {
            if (data.errors && data.errors.length) box.textContent = "Some data could not be loaded and is missing from this page: " + data.errors.join(" | ");
            else box.hidden = true;
          }, 6000);
        });
      });
    }

    var professionSelect = $("profession");
    var names = professionNames();
    names.forEach(function (n) {
      var option = el("option", n);
      option.value = n;
      professionSelect.appendChild(option);
    });
    mySkills = saved.mySkills && typeof saved.mySkills === "object" ? saved.mySkills : {};
    syncMeta = { myClass: saved.myClass, syncedAt: saved.syncedAt, myLevel: saved.myLevel };
    // Dungeons opens as you left it; the first time with the usual group (a 5-man) and your level
    $("dSplit").value = saved.dunSplit || "";
    if (saved.dunLevel !== undefined) $("dLevel").value = saved.dunLevel;
    else if (saved.myLevel || savedPlan().level > 0) $("dLevel").value = String(saved.myLevel || savedPlan().level);
    if (!saved.profession && !hash.p) {   // first visit after pasting a code: start on your best crafting profession
      var best = names.filter(function (n) { return skillFor(n) > 0; }).sort(function (a, b) { return skillFor(b) - skillFor(a); })[0];
      if (best) saved.profession = best;
    }
    seedFromPlan();
    if (hash.p && names.indexOf(hash.p) !== -1) saved.profession = hash.p;
    professionSelect.value = saved.profession && names.indexOf(saved.profession) !== -1 ? saved.profession : names[0];
    fillTiers(professionSelect.value, saved.tier);
    buildProfMenu();

    houseConfirmed = !!confirmedMap[sideKey(activeRuleset)];
    var wantTab = hash.t || saved.tab;
    if (wantTab === "list") setTimeout(function () { setShop(true); }, 0);   // old links to the Shopping list tab
    activeTab = TABS.indexOf(wantTab) !== -1 ? wantTab : "rank";
    var wantSection = sectionFromHash(hash) || saved.section;
    if (hash.t === "cons") wantSection = "raid";   // Raid consumables was a Crafting tab until 12/2026: old links still open it
    activeSection = SECTIONS.indexOf(wantSection) !== -1 ? wantSection : "plan";   // new visitors start with the gold plan
    if (activeSection === "dungeons" && (hash.d === "solo" || hash.d === "boards")) {
      activeDtab = hash.d;
      if (hash.d === "boards" && hash.b) lb.d = hash.b;
    }
    heroCraftHtml = $("heroText").innerHTML;
    SECTIONS.forEach(function (name) {
      var sb = document.querySelector('[data-section="' + name + '"]');
      sb.addEventListener("click", function () { startLeaving(function () { activeSection = name; render(); }); });
      artOnTheWay(sb, function () { return name; });
    });
    Array.prototype.forEach.call(document.querySelectorAll(".sec.dtab"), function (b) {
      b.addEventListener("click", function () { startLeaving(function () { activeSection = "dungeons"; activeDtab = b.dataset.dtab; render(); }); });
    });
    $("heroQ").addEventListener("click", function () {
      var open = !document.body.classList.contains("show-intro");
      document.body.classList.toggle("show-intro", open);
      $("heroQ").setAttribute("aria-expanded", String(open));
    });
    Array.prototype.forEach.call(document.querySelectorAll(".sec.ctab"), function (b) {
      b.addEventListener("click", function () { startLeaving(function () { activeSection = "crafting"; activeTab = b.dataset.ctab; render(); }); });
    });
    Object.keys(GROUPS).forEach(function (g) {
      var gb = document.querySelector('.grp[data-group="' + g + '"]');
      if (!gb) return;
      var opens = function () { return lastInGroup[g] || GROUPS[g][0]; };
      gb.addEventListener("click", function () { startLeaving(function () { activeSection = opens(); render(); }); });
      artOnTheWay(gb, opens);
    });
    setupGather(saved);
    setupSiteSearch();
    // "New: Margin Tools addon" banner near the top, until the visitor closes it.
    var promoHidden = false;
    try { promoHidden = localStorage.getItem("margin-hide-tools-promo") === "1"; } catch (e) { /* ignore */ }
    // These extras are optional: if the page is an older copy without them, skip quietly.
    if ($("addonPromo")) $("addonPromo").hidden = true;   // the In game strip on every tab does this job now
    var contrib = (data.contributors && data.contributors.players) || 0;
    if ($("thanksUploaders") && contrib) $("thanksUploaders").textContent = contrib.toLocaleString() + (contrib === 1 ? " uploader" : " uploaders");
    if ($("contribCount")) $("contribCount").textContent = contrib ? contrib.toLocaleString() + (contrib === 1 ? " player has" : " players have") + " uploaded scans so far." : "";
    // Returning visitors get a short header so the tool is on the first screen. First visits keep the full one.
    var returning = false;
    try { returning = localStorage.getItem("margin-visited") === "1"; localStorage.setItem("margin-visited", "1"); } catch (e) { /* ignore */ }
    if (returning) document.querySelector(".hero").classList.add("compact");
    // One small line about the addon, for anyone not already using it (an upload code means they are).
    usesAddon = Object.keys(mySkills || {}).length > 0;
    try { usesAddon = usesAddon || localStorage.getItem("margin-used-code") === "1"; } catch (e) { /* ignore */ }
    renderMe();
    // phones: search is an icon in the header that opens the box across it
    if ($("ssOpen")) $("ssOpen").addEventListener("click", function () {
      document.querySelector(".topbar").classList.add("searching");
      $("siteSearch").focus();
    });
    $("siteSearch").addEventListener("blur", function () {
      setTimeout(function () { if (!$("siteSearch").value && document.activeElement !== $("siteSearch")) document.querySelector(".topbar").classList.remove("searching"); }, 150);
    });
    searchFromAddress();
    $("meBtn").addEventListener("click", function (e) {
      e.stopPropagation();
      var open = $("meMenu").hidden;
      if (open) renderMe();   // (its "minutes ago" as of now)
      $("meMenu").hidden = !open;
      $("meBtn").setAttribute("aria-expanded", String(open));
    });
    document.addEventListener("click", function (e) {
      if (!$("meMenu").hidden && !(e.target.closest && e.target.closest("#syncBox"))) { $("meMenu").hidden = true; $("meBtn").setAttribute("aria-expanded", "false"); }
    });
    if ($("addonPromoClose")) $("addonPromoClose").addEventListener("click", function () {
      $("addonPromo").hidden = true;
      try { localStorage.setItem("margin-hide-tools-promo", "1"); } catch (e) { /* ignore */ }
    });
    if ($("routeJump")) $("routeJump").addEventListener("click", function (e) {
      var b = document.querySelector('[data-section="routes"]');
      if (b) { e.preventDefault(); b.click(); window.scrollTo({ top: 0, behavior: "smooth" }); }
    });
    $("fMin").value = String(saved.fMin || 0);
    if ($("fMin").value === "") $("fMin").value = "0";
    $("fMin").addEventListener("change", render);
    $("fSearch").addEventListener("input", render);
    if ($("dSkill")) {
      $("dSkill").value = String(saved.dSkill === undefined ? 999 : saved.dSkill);
      if ($("dSkill").value === "") $("dSkill").value = "999";
      $("dSkill").addEventListener("change", render);
      $("dSearch").addEventListener("input", render);
    }
    if ($("crTier")) ["crTier", "crKind", "crCraft"].forEach(function (id) { $(id).addEventListener("change", render); });
    if ($("pSearch")) {
      var pTimer = null;
      $("pSearch").addEventListener("input", function () {
        clearTimeout(pTimer);
        if ($("pSearch").value === "" && pricesItem) { pricesItem = null; $("pResults").hidden = true; render(); return; }   // cleared: back to the list
        pTimer = setTimeout(function () { loadHistIndex().then(function () { pricesResults($("pSearch").value); }); }, 120);
      });
      $("pSearch").addEventListener("focus", function () { loadHistIndex(); });
      $("pSearch").addEventListener("keydown", function (e) {
        if (e.key === "Enter") { var first = $("pResults").querySelector("button"); if (first) first.click(); }
        if (e.key === "Escape") $("pResults").hidden = true;
      });
    }
    if (hash.i && /^\d+$/.test(hash.i)) pricesItem = hash.i;
    try {   // arrived from the gold plan's "Open in Crafting": search for that recipe
      var planSearch = sessionStorage.getItem("margin-plan-search");
      if (planSearch && $("search")) { $("search").value = planSearch; sessionStorage.removeItem("margin-plan-search"); }
    } catch (e) { /* ignore */ }

    $("buyBasis").value = saved.buyBasis || "p25";
    $("sellBasis").value = saved.sellBasis || "p25";
    $("cut").value = saved.cut !== undefined ? Math.round(saved.cut * 1000) / 10 : data.ah_cut * 100;
    followCut();
    $("rankBy").value = saved.rankBy || "profit";
    $("minListings").value = saved.minListings || 0;
    $("maxSkill").value = saved.maxSkill || "";
    applyMySkill(professionSelect.value);
    $("hideIncomplete").checked = saved.hideIncomplete !== false;
    $("hideScarce").checked = !!saved.hideScarce;
    $("favOnly").checked = !!saved.favOnly;
    $("ahType").value = ahTypeFromCut(parseFloat($("cut").value));
    $("ahType").addEventListener("change", function () {
      if ($("ahType").value === "faction") $("cut").value = 5;
      if ($("ahType").value === "neutral") $("cut").value = 15;
      render();
    });
    $("cut").addEventListener("input", function () { $("ahType").value = ahTypeFromCut(parseFloat($("cut").value)); });
    $("themeBtn").addEventListener("click", function () {
      var now = THEMES.indexOf(document.documentElement.getAttribute("data-theme"));
      applyTheme(THEMES[(now + 1) % THEMES.length]);
    });
    $("shareBtn").addEventListener("click", function () {
      var btn = $("shareBtn");
      var done = function (msg) { btn.textContent = msg; setTimeout(function () { btn.textContent = "Copy link"; }, 2200); };
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(location.href).then(function () { done("Link copied!"); }, function () { done("Copy the address bar"); });
      } else { done("Copy the address bar"); }
    });
    TABS.forEach(function (t) {
      document.querySelector('[data-tab="' + t + '"]').addEventListener("click", function () { activeTab = t; render(); });
    });
    $("shopPill").addEventListener("click", function () { setShop(!shopOpen); });
    $("shopClose").addEventListener("click", function () { setShop(false); $("shopPill").focus(); });
    document.addEventListener("keydown", function (e) { if (e.key === "Escape" && shopOpen) { setShop(false); $("shopPill").focus(); } });
    document.addEventListener("click", function (e) {   // a click outside closes it (not one that changed the list)
      if (!shopOpen || $("shopDrawer").contains(e.target) || $("shopPill").contains(e.target) || !document.contains(e.target)) return;
      if (e.target.closest && e.target.closest(".icon-btn, .padd")) return;
      setShop(false);
    });
    var rankThs = Array.prototype.slice.call(document.querySelectorAll("#tab-rank thead th"));
    bindSortHeaders(rankThs, function (i) { return i > 1; }, function () { return rankSort; }, function (col, dir) {
      rankSort = { col: col, dir: dir };
      render();
    });
    $("cvbOnly").addEventListener("change", render);
    $("huntHave").addEventListener("change", render);
    $("house").addEventListener("change", function (e) {
      if (String($("house").value).indexOf(":") > 0) { e.stopImmediatePropagation(); crossOver($("house").value); return; }
      houseConfirmed = true;
      keepSide();
      markChosenHouse();
    });
    $("confirmHouse").addEventListener("click", function () { houseConfirmed = true; keepSide(); render(); });
    $("findHouseBtn").addEventListener("click", function () { housePop(true); });   // "Change"
    wireHousePop();
    function finder(open) { $("houseHelp").open = open; $("picker").hidden = !open; $("houseDim").hidden = !open; render(); }
    $("houseDim").addEventListener("click", function () { if (!$("picker").hidden) finder(false); });
    $("picker").addEventListener("keydown", function (e) { if (e.key === "Escape") { finder(false); $("houseChange").focus({ preventScroll: true }); } });
    $("houseLinkBtn").addEventListener("click", function () {
      housePop(false);
      finder(true);
      setTimeout(function () { $("findItem1").focus({ preventScroll: true }); }, 60);
    });
    $("closeFinder").addEventListener("click", function () { finder(false); $("houseChange").focus({ preventScroll: true }); });
    $("advBtn").addEventListener("click", function () {   // (phones: Rank by and the search are in here too)
      var open = $("advBody").hidden;
      $("advBody").hidden = !open;
      $("toolbar").classList.toggle("open", open);
      $("advBtn").setAttribute("aria-expanded", String(open));
    });
    buildFinder();
    [1, 2, 3, 4, 5].forEach(function (n) {
      var box = $("findItem" + n);
      box.addEventListener("click", function () {
        try { if (box.showPicker) box.showPicker(); } catch (e) { /* list opens by typing or the arrow keys instead */ }
      });
    });
    $("findBtn").addEventListener("click", function () {
      var entries = [];
      [1, 2, 3, 4, 5].forEach(function (n) {
        var id = finderNames[$("findItem" + n).value.trim().toLowerCase()];
        var price = (parseFloat($("findG" + n).value) || 0) + (parseFloat($("findS" + n).value) || 0) / 100 + (parseFloat($("findC" + n).value) || 0) / 10000;
        if (id && price > 0) entries.push({ itemId: id, price: price });
      });
      var out = $("findResults");
      out.textContent = "";
      if (!entries.length) { out.appendChild(note("Pick at least one item from the list and enter its lowest price in gold, silver and copper.", "warn")); return; }
      var found = findHouses(data, entries).slice(0, 3);
      var clear = found.length > 1 && (found[0].score < found[1].score * 0.6 || (found[0].exact > found[1].exact && found[0].exact >= 2));
      var tie = found.length > 1 && !clear && found[0].exact === found[1].exact && found[0].exact === found[0].entries;
      var msg = clear ? "Best match:" : (tie ? "These houses look identical on the items you entered. Add an item with a rarer, pricier listing to tell them apart:" :
        "Closest matches (not a clear winner - add another item to be sure):");
      out.appendChild(note(msg, "hint"));
      found.forEach(function (f, i) {
        var card = el("div", null, "fmatch" + (clear && i === 0 ? " best" : ""));
        var head = el("div", null, "fhead");
        head.appendChild(el("span", houseLabel(f.house), "hname"));
        if (clear && i === 0) head.appendChild(el("span", "Best match", "ftag"));
        head.appendChild(button("Use this house", "navbtn", function () { $("house").value = String(f.house.id); markChosenHouse(); houseConfirmed = true; keepSide(); finder(false); }));
        card.appendChild(head);
        card.appendChild(el("div", f.exact + " of " + f.entries + " exact", "htext"));
        f.details.forEach(function (d) {
          var nm = (data.names && data.names[String(d.itemId)]) || "Item " + d.itemId;
          var txt;
          if (d.kind === "missing") txt = "not listed here";
          else if (d.kind === "exact") txt = "exact";
          else txt = "page is " + formatGold(Math.abs(d.seen - d.entered)) + (d.seen > d.entered ? " higher" : " lower");
          card.appendChild(el("div", nm + ": " + txt, "fitem f-" + d.kind));
        });
        out.appendChild(card);
      });
    });

    ["house", "buyBasis", "sellBasis", "cut", "rankBy", "minListings", "maxSkill", "tier", "hideIncomplete", "hideScarce", "favOnly"].forEach(function (id) {
      $(id).addEventListener("change", render);
    });
    professionSelect.addEventListener("change", onProfessionChange);
    $("search").addEventListener("input", render);

    var updated = new Date(data.updated);
    var ageHours = (Date.now() - updated.getTime()) / 3600000;
    var sameDay = updated.toDateString() === new Date().toDateString();
    $("updated").textContent = "Updated " + (sameDay ? "" : mdy(updated) + ", ") +
      updated.toLocaleTimeString(undefined, { hour: "numeric", minute: "2-digit" }) + " \u00b7 " + agoText(Date.now() - updated.getTime()) +
      (ageHours > 4 ? " - this data is " + Math.round(ageHours) + " hours old, so the hourly update may have stopped." : "");
    if ($("updAge")) $("updAge").textContent = "\u00b7 " + agoText(Date.now() - updated.getTime()).replace(" minutes", " min").replace(" hours", " h");
    $("houseChange").title = $("updated").textContent;
    if (ageHours > 4) $("updatedBox").className = "status stale";
    else $("updatedBox").title = "Synced about 3 minutes after Blizzard publishes each hourly auction snapshot.";   // only claim fresh data when it is
    if (window.marginNoEurope) {
      $("errors").textContent = "Europe's prices didn't load, so these are the US ones. Try again in about 10 minutes.";
      $("errors").hidden = false;
    }
    if (data.errors && data.errors.length) {
      var errBox = $("errors");
      errBox.textContent = "Some data could not be loaded and is missing from this page: " + data.errors.join(" | ");
      errBox.hidden = false;
    }
    render();
    if (anchorTarget && !(anchorTarget.id === "addon" && window.MarginLook)) anchorTarget.scrollIntoView(); else window.scrollTo(0, 0);   // (#addon is a page of its own now)
  }

  // Reloading should start at the top, not wherever the browser last was. A link to a real
  // spot on the page (#about, #addon) still jumps there; settings links (#p=..., #s=...) do not.
  var anchorTarget = null;
  // About Margin sits folded away; the footer links (and any link into it, like #addon) open it there and jump.
  function showAbout() {
    var a = document.getElementById("about");
    if (a) a.hidden = false;
  }
  function inAbout(t) { var a = document.getElementById("about"); return !!(a && t && (t === a || a.contains(t))); }
  document.addEventListener("click", function (e) {
    var link = e.target && e.target.closest ? e.target.closest('a[href^="#"]') : null;
    if (!link) return;
    if (link.dataset.go) {   // About's tiles open their section
      var sb = document.querySelector('.sec[data-section="' + link.dataset.go + '"]');
      if (sb) { e.preventDefault(); sb.click(); window.scrollTo({ top: 0, behavior: "smooth" }); }
      return;
    }
    if (link.getAttribute("href") === "#top") { e.preventDefault(); window.scrollTo({ top: 0, behavior: "smooth" }); return; }
    var t = document.getElementById(link.getAttribute("href").slice(1));
    if (!inAbout(t)) return;
    e.preventDefault();
    showAbout();
    if (t.tagName === "DETAILS") t.open = true;
    t.scrollIntoView({ behavior: "smooth", block: "start" });
    try { history.replaceState(null, "", link.getAttribute("href")); } catch (err) { /* ignore */ }
  });
  try {
    var bareHash = decodeURIComponent(String(location.hash || "").replace(/^#/, ""));
    if (/^[A-Za-z][\w-]*$/.test(bareHash)) anchorTarget = document.getElementById(bareHash);
    if (inAbout(anchorTarget)) { showAbout(); if (anchorTarget.tagName === "DETAILS") anchorTarget.open = true; }
  } catch (e) { /* ignore */ }
  if (!anchorTarget) {
    try { if ("scrollRestoration" in history) history.scrollRestoration = "manual"; } catch (e) { /* ignore */ }
    window.scrollTo(0, 0);
  }

  // A tab left open: coming back to it after an hour or more gets the new prices, on the page you were on. Never while
  // something is typed or the shopping list is open.
  var awaySince = 0;
  document.addEventListener("visibilitychange", function () {
    if (document.visibilityState === "hidden") { awaySince = Date.now(); return; }
    var f = document.activeElement, typed = f && /^(input|textarea)$/i.test(f.tagName) && !/^(checkbox|radio|range)$/.test(f.type) && f.value;
    if (awaySince && data && Date.now() - awaySince > 36e5 && Date.now() - new Date(data.updated).getTime() > 39e5 && !shopOpen && !typed && navigator.onLine !== false) location.reload();
  });

  // What look.js draws its pages with: the data, the sums and the lists above, so both always show the same numbers.
  window.MarginApp = {
    get data() { return data; }, get icons() { return iconData; }, get names() { return histNames; }, get region() { return region; },
    get usesAddon() { return usesAddon; }, get mySkills() { return mySkills; }, get me() { return syncMeta; }, get sales() { return sales && sales.houses[(data.ruleset || 1) + ":" + currentSettings().house] ? sales : null; },   // your house's, not just anyone's
    salesFor: function (house) { return Promise.race([Promise.resolve(loadSales(house)).catch(function () {}), new Promise(function (go) { setTimeout(go, 1500); })]); },
    get section() { return activeSection; }, get item() { return pricesItem; }, set item(v) { pricesItem = v; },
    key: function () { return activeRuleset + ":" + $("house").value; }, place: function () { return (region === "eu" ? "eu:" : "") + $("house").value; },
    settings: currentSettings, render: render, freshJson: freshJson, load: loadObj, save: saveObj, agoText: agoText,
    go: function (sec, tab) { activeSection = sec; if (sec === "crafting") activeTab = tab || "rank"; if (sec === "dungeons") activeDtab = tab || "clears"; render(); },
    openItem: openItem, openRecipe: openRecipe, houseName: houseName, houseCut: houseCut, houseLabelFor: houseLabelFor, priceFor: priceFor,
    computeRows: computeRows, believable: craftBelievable, cooldown: craftCooldown, craftCount: craftCount, soldFor: soldFor, count: formatCount,
    skillText: skillText, sourceSegments: sourceSegments, npcUrl: npcUrl, itemUrl: wowheadItem, speedText: speedText, profIcon: function (n) { return ICONS[n] || KIND_ICONS[n === "Mining" ? "ore" : n === "Herbalism" ? "herb" : n === "Skinning" ? "skin" : ""] || ICONS._; }, quality: qualityOf,
    professions: professionNames, setProfession: function (n) { $("profession").value = n; onProfessionChange(); },
    routeRows: routeRows,
    skinRows: function (sd, s) { var here = sales && sales.houses[(data.ruleset || 1) + ":" + s.house];   // (another house's sales don't say what sells here)
      return skinRows(sd, data, s, here ? function (id) { var n = soldFor(id, s.house); return n ? n.avg : null; } : null); },
    dungeonRows: dungeonRows, soloFarmRows: soloFarmRows, flipRows: flipRows, flipTotal: flipTotal, tomtom: tomtomLines,
    routes: loadRoutes, skins: loadSkins, dungeons: loadDungeons, flips: loadFlips, verified: loadVerified, art: loadArt, boards: loadBoards, clock: lbClock, mapping: mappingCard,
    dungeonArt: dungeonArt, zoneArt: zoneArt, histIndex: loadHistIndex, shard: loadShard, series: seriesInfo, topTraded: topTraded,
    raidLines: raidLines, raidCraft: raidCraftCost, raidLasts: raidLasts, raidThanks: raidThanks, raidCustom: raidCustom, raidPrefs: raidPrefs,
    saveRaid: function () { saveObj("forever-raid2", raidPrefs); }, suggest: function () { return errorUrl + "/suggest"; },
    planPrefs: planPrefs, savePlan: savePlan, skillFor: skillFor, favs: favs, saveFavs: function () { saveObj("forever-favs", favs); },
    addCraft: function (key, n) { list[key] = (list[key] || 0) + (n || 1); saveObj("forever-list", list); updateListCount(); bumpPill(); if (shopOpen) render(); },
    addItem: addItemToList, code: marginCode, updated: function () { return new Date(data.updated); }
  };

  var startTheme = "dark";
  try { startTheme = localStorage.getItem("forever-theme") || "dark"; } catch (e) { /* ignore */ }
  applyTheme(startTheme);

  var iconsReady = loadIcons(), iconsIn = false;   // icons fill in when they arrive; the page doesn't wait for them
  iconsReady.then(function () { iconsIn = true; });
  // The page carries the recipes' version (written at publish), so recipes.json starts loading with data.json.
  var earlyV = "", earlyRecipes = null;
  try { earlyV = (document.querySelector('meta[name="recipes-v"]') || {}).content || ""; } catch (e) { /* ignore */ }
  function getRecipes(v) {
    var name = "recipes.json?v=" + encodeURIComponent(v);
    return (early(name) || fetch(name))
      .then(function (r) { if (!r.ok) throw new Error("HTTP " + r.status + " (recipes)"); return r.json(); });
  }
  if (earlyV) { earlyRecipes = getRecipes(earlyV); earlyRecipes.catch(function () { /* used (or retried) below */ }); }
  // Shows the page: theme.js covers what's under the tabs until the first screen is finished.
  function lift() { document.documentElement.classList.remove("opening"); }
  // Sell speed or sales came in. Behind the cover they wait for each other and are drawn once, together.
  var sideWaits = false;
  function sideIn() {
    if (!pageReady) return;   // the first drawing has them
    if (document.documentElement.classList.contains("opening")) sideWaits = true; else render();
  }
  function firstScreen() {
    if (!document.documentElement.classList.contains("opening")) return;
    if (sideWaits) { sideWaits = false; render(); }
    if (document.hidden || !window.requestAnimationFrame) lift(); else requestAnimationFrame(lift);
  }
  // An older copy of the page with this newer script (browsers keep one for days sometimes): ask for the new page. Still the
  // old one (the minutes in which a new version goes live): say so, rather than draw half a page.
  if (!$("housePop") || !$("look")) {
    try {
      if (Date.now() - (+sessionStorage.getItem("margin-new-page") || 0) > 60000) { sessionStorage.setItem("margin-new-page", String(Date.now())); location.reload(); return; }
    } catch (e) { /* no storage: just the message */ }
    lift();
    $("errors").hidden = false;
    $("errors").textContent = "Margin was just updated. Reload the page in a minute to get the new version.";
    return;
  }
  // What the first screen needs besides the prices comes in beside them, not after the first drawing (12/23/2026).
  loadTurnover();
  try { var was = loadSettings(); loadSales((was.houses || {})[sideKey(was.ruleset)] || was.house); } catch (e) { /* asked for after the prices */ }
  if (/^\/(plan|tiktok|youtube|instagram)?$/.test(location.pathname) && !location.hash) { loadFlips(); loadRoutes(); loadDungeons(); loadVerified(); }
  freshJson("data.json")
    .then(function (response) {
      if (response.ok) return response.json();
      if (region === "eu") {   // Europe's files aren't there (its part of the hourly update has its own troubles): the US ones, once
        try { sessionStorage.setItem("margin-eu-missing", String(Date.now())); } catch (e) { /* no storage: the message below */ }
        if (sessionStorage.getItem("margin-eu-missing")) { leaving = true; location.reload(); return new Promise(function () {}); }
      }
      throw new Error("HTTP " + response.status);
    })
    .then(function (json) {
      // the recipes live in recipes.json (they rarely change, so the browser keeps them between hourly updates)
      if (json && !json.professions && json.recipes_v) {
        var rp = earlyRecipes && earlyV === json.recipes_v
          ? earlyRecipes.catch(function () { return getRecipes(json.recipes_v); })
          : getRecipes(json.recipes_v);
        // recipes that don't load leave Crafting empty, never the whole site (Plan, Routes, Dungeons don't need them)
        return rp
          .then(function (rec) { json.professions = rec.professions || []; return json; },
                function (err) { if (window.console) console.error(err); json.professions = []; json.recipesFailed = true; return json; });
      }
      return json;
    })
    .then(function (json) {
      data = json;
      if (data.upload_url) errorUrl = String(data.upload_url).replace(/\/+$/, "");
      baseRuleset = data.ruleset;
      activeRuleset = data.ruleset;
      rulesetData[data.ruleset] = { ruleset: data.ruleset, houses: data.houses, prices: data.prices, default_house: data.default_house };
      var saved = loadSettings(), hash = readHash();
      var want = parseInt(hash.r || saved.ruleset, 10);
      var known = (data.rulesets || []).some(function (r) { return r.id === want; });
      if (known && want !== data.ruleset) {
        return loadRuleset(want).then(applyRuleset).catch(function () { /* stay on the default realm type */ });
      }
    })
    .then(function () {   // look.js comes right after this script: the prices can be in before it is
      return document.readyState !== "loading" ? null : new Promise(function (go) { document.addEventListener("DOMContentLoaded", go); });
    })
    .then(function () {
      var hadIcons = iconsIn;   // then the first drawing has them already: no second one
      init(); pageReady = true; watchCoins(); watchFolds(); watchLists();
      var side = loadSideData();
      if (activeSection !== "plan" && !window.MarginLook) lift();
      else if (activeSection !== "plan") {
        window.MarginLook.needs(activeSection).then(function () { requestAnimationFrame(lift); }, lift);
        setTimeout(lift, 2200);
      }
      else {   // Plan is finished when its lists and its best craft are
        Promise.all([side, loadFlips(), loadRoutes(), loadDungeons(), loadVerified(), window.MarginLook && window.MarginLook.needs("plan")]).then(firstScreen, firstScreen);
        setTimeout(firstScreen, 2200);
      }
      if (data.recipesFailed) {
        $("updated").textContent += " Recipes didn't load, so Crafting is empty: reload the page to try again.";
        $("updatedBox").className = "status stale";
      }
      setTimeout(compPopup, 1500);   // after the page is up, and never in its way
      if (pendingSync) { var late = pendingSync; pendingSync = false; applySync(late); }
      if (!hadIcons) iconsReady.then(function () { if (Object.keys(iconData.icons).length) render(); });
    })
    .catch(function (err) {
      var none = function () { if (window.MarginLook) window.MarginLook.none(); lift(); };   // (look.js may not be in yet)
      if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", none); else none();
      $("updated").textContent = "Could not load the price data (" + err.message + "). If this page was just set up, wait for the first update to finish.";
      $("updatedBox").className = "status stale";
      if (window.console) console.error(err);
    });
})();
