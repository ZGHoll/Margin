-- Margin Tools: the settings window. Every on/off in one place, grouped by where you use it; each switch works at once
-- (no save button) and the slash commands keep working. Opens from the Settings button in the home screen's title bar,
-- /margin settings, or the game's Options > AddOns > Margin Tools.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginSettings = ns.MarginSettings or {}
local MS = ns.MarginSettings

local GOLD = ns.MarginUI.C.gold
local GREY = ns.MarginUI.C.grey
local NAVY = ns.MarginUI.C.navy
local LINE = ns.MarginUI.C.line
local W, PAD = 348, 14
local SIDE = 150   -- the sidebar of groups (1.9): the settings sit right of it

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function running() return ns.MarginRoute and ns.MarginRoute.running and ns.MarginRoute.running() end
local function quiet(f, ...) if f then pcall(f, ...) end end
-- Saved as nil when on (the default) and false when off, like the slash commands do.
local function onOrFalse(v) if v then return nil end return false end

-- What the window shows. Kinds: "switch" (get/set a true/false), "chips" (pick one), "multi" (each chip on/off),
-- "button" (text, run: does something once),
-- "slider" (min, max, step, unit). get/set receive MarginScannerDB.gold.
-- Settings > Features (1.9): one switch per part of Margin (MarginUI.FEATURES). Off: gone everywhere at once;
-- back on: some parts set themselves up at login, so a small window offers Reload now / Later.
local function featureRows()
  local rows = {}
  for _, f in ipairs(ns.MarginUI.FEATURES or {}) do
    local key = f[1]
    rows[#rows + 1] = { kind = "switch", label = f[2], hint = f[3], feature = key,
      get = function() return ns.MarginUI.on(key) end,
      set = function(_, v) MS.setFeature(key, v) end }
  end
  return rows
end
MS.GROUPS = {
  { "FEATURES", featureRows() },
  { "TOOLTIPS", {
    { kind = "switch", label = "Prices on items", hint = "One line. Hold Shift on an item for the rest",
      get = function(d) return d.priceTip ~= false end,
      set = function(d, v) d.priceTip = onOrFalse(v) end },
    { kind = "switch", label = "Costs on recipes", hint = "What it costs to make, and when the recipe has paid for itself",
      get = function() return ns.MarginLevel == nil or ns.MarginLevel.tipOn() end,
      set = function(d, v) d.recipeTip = v and true or false end },
    { kind = "switch", label = "Counts on your characters", hint = "How many each one has. Hold Shift on an item",
      get = function(d) return d.altCounts ~= false end,
      set = function(d, v) d.altCounts = onOrFalse(v) if not v then d.inv = nil elseif ns.MarginBags then quiet(ns.MarginBags.scanBags) end end },
    { kind = "chips", label = "Disenchant value", options = { { "off", "Off" }, { "line", "One line" }, { "full", "Full" } },
      get = function(d) return d.deTooltip == false and "off" or (d.deFull and "full" or "line") end,
      set = function(d, v) d.deTooltip = onOrFalse(v ~= "off") d.deFull = v == "full" or nil end },
  } },
  { "AUCTION HOUSE", {
    { kind = "switch", label = "Count your bank and alts", hint = "Shopping lists buy only what no character has",
      get = function(d) return d.shopAlts ~= false end,
      set = function(d, v) if v then d.shopAlts = nil else d.shopAlts = false end end },
    { kind = "switch", label = "Offer to buy at vendors", hint = "Your list's vendor items in one click. Off: buy them at the auction house",
      get = function(d) return d.vendorBuy ~= false end,
      set = function(d, v) d.vendorBuy = onOrFalse(v) quiet(ns.MarginVendor and ns.MarginVendor.set, v) end },
    { kind = "switch", label = "Offer to sell at vendors", hint = "What brings no more anywhere else, in one click. You can buy it back",
      get = function(d) return d.vendorSell ~= false end,
      set = function(d, v) d.vendorSell = onOrFalse(v) quiet(ns.MarginVendor and ns.MarginVendor.setSells, v) end },
    { kind = "switch", label = "Margin panel at the auction house", hint = "Shopping list, deal tags, Sell your bags",
      get = function(d) return d.ahHelp ~= false end,
      set = function(d, v) d.ahHelp = onOrFalse(v) quiet(ns.MarginAuction and ns.MarginAuction.redraw) end },
    { kind = "switch", label = "Quick buy window for shopping lists", hint = "Prices ready ahead: Buy, Confirm, next",
      get = function(d) return d.buyQueue ~= false end,
      set = function(d, v) d.buyQueue = onOrFalse(v) quiet(ns.MarginAuction and ns.MarginAuction.redraw) end },
    { kind = "switch", label = "Quick post window at the auction house", hint = "Sell your bags: one button, click, posted, next",
      get = function(d) return d.sellQueue ~= false end,
      set = function(d, v) d.sellQueue = onOrFalse(v) quiet(ns.MarginAuction and ns.MarginAuction.redraw) end },
    { kind = "switch", label = "Undercut check on the Auctions tab", hint = "Everything you have listed, undercut ones first",
      get = function(d) return d.undercut ~= false end,
      set = function(d, v) d.undercut = onOrFalse(v) quiet(ns.MarginAuction and ns.MarginAuction.redraw) end },
    { kind = "switch", label = "Live prices at the auction house", hint = "Rechecks your bags and auctions while you aren't clicking",
      get = function(d) return d.liveAH ~= false end,
      set = function(d, v) d.liveAH = onOrFalse(v) end },
    { kind = "switch", label = "Scan when the auction house opens", hint = "By itself, in the background. It waits while you click",
      get = function(d) return d.autoScan ~= false end,
      set = function(d, v) d.autoScan = onOrFalse(v) end },
    { kind = "switch", label = "Share scans with guild and party", hint = "Fresh prices for everyone with Margin. Only prices are sent",
      get = function(d) return d.shareScans ~= false end,
      set = function(d, v) d.shareScans = onOrFalse(v) end },
    { kind = "switch", label = "Auction mail summary at the mailbox", hint = "Sold, gold, bought and returned, under the mailbox",
      get = function(d) return d.mailCollect ~= false end,
      set = function(d, v) d.mailCollect = onOrFalse(v) quiet(ns.MarginMail and ns.MarginMail.refresh) end },
  } },
  { "PROFESSIONS", {
    { kind = "switch", label = "Profit panel in the profession window",
      get = function(d) return d.profHelp ~= false end,
      set = function(d, v)
        d.profHelp = onOrFalse(v)
        for _, w in ipairs({ "modern", "trade", "craft" }) do quiet(ns.MarginProfession and ns.MarginProfession.refresh, w) end
      end },
    { kind = "switch", label = "Ready to craft", hint = "Crafts from your shopping list you have materials for",
      get = function(d) return d.craftNext ~= false end,
      set = function(d, v)
        d.craftNext = onOrFalse(v)
        for _, w in ipairs({ "modern", "trade", "craft" }) do quiet(ns.MarginProfession and ns.MarginProfession.refreshReady, w) end
      end },
    { kind = "switch", label = "Cooldown alerts", hint = "A toast when one is ready, on any of your characters",
      get = function(d) return d.cdAlerts ~= false end,
      set = function(d, v) d.cdAlerts = onOrFalse(v) end },
    { kind = "switch", label = "Cooldowns from other accounts", hint = "Your characters on this PC's other WoW accounts, from the Margin Tools app. Rename an account in Crafting > Cooldowns",
      get = function(d) return d.cdOther ~= false end,
      set = function(d, v) d.cdOther = onOrFalse(v) end },
    { kind = "switch", label = "Craft requests", hint = "Your guild and party can see what your characters can make, and ask for it",
      get = function(d) return d.craftAsk ~= false end,
      set = function(d, v) d.craftAsk = onOrFalse(v) end },
    { kind = "switch", label = "Craft request sound", hint = "A soft blip with the alert",
      get = function(d) return d.craftBlip ~= false end,
      set = function(d, v) d.craftBlip = onOrFalse(v) end },
    { kind = "switch", label = "Time to finish", hint = "When you make several at once: a bar with the time until the last one is done",
      get = function(d) return d.craftTimer ~= false end,
      set = function(d, v) d.craftTimer = onOrFalse(v) if not v and MarginToolsCraftTime then MarginToolsCraftTime:Hide() end end },
    -- the same choice as Rules > Better sold in the Disenchant window (never in a settings code: it breaks things up)
    { kind = "switch", label = "Disenchant items worth more sold", hint = "Off: they stay out of the disenchant queue, so you can sell them",
      get = function(d) return d.deIgnoreSold == true end,
      set = function(d, v) d.deIgnoreSold = v and true or nil quiet(ns.MarginDEQueue and ns.MarginDEQueue.refresh) end },
    { kind = "key", id = "deKey", label = "Disenchant key", hint = "One press disenchants the next item in the disenchant queue" },
  } },
  { "ROUTES AND GATHERING", {
    { kind = "switch", label = "Floating route arrow",
      get = function(d) return d.arrow ~= false end,
      set = function(d, v) d.arrow = v if running() and ns.MarginRoute.arrowCommand then quiet(ns.MarginRoute.arrowCommand, v and "on" or "off") end end },
    -- the range is a slider in the same row (8 Dec streamline: one row, not two)
    { kind = "switch", label = "Gold sparkle on nodes", hint = "And how far away nodes sparkle",
      get = function(d) return d.sparkle ~= false end,
      set = function(d, v) d.sparkle = onOrFalse(v) quiet(ns.MarginSparkle and ns.MarginSparkle.onRoute, running() ~= nil) end,
      slider = { min = 10, max = 100, step = 5, unit = " yd",
        get = function(d) return tonumber(d.sparkleRange) or 40 end,
        set = function(d, v) d.sparkleRange = v if running() then quiet(ns.MarginSparkle and ns.MarginSparkle.onRoute, true) end end } },
    -- one switch for what uploads carry: where you gather and your class in dungeon runs (each still saved on its own)
    { kind = "switch", label = "Share with Margin", hint = "Where you gather, your class in runs, counts of what you use, and your auction sales (no names) go in your uploads",
      get = function(d) return d.nodeLog ~= false and d.recordClass ~= false end,
      set = function(d, v) d.nodeLog = v d.recordClass = v end },
  } },
  { "GOLD PER HOUR", {
    { kind = "multi", label = "Count", options = { { "mobs", "Mobs" }, { "dungeon", "Dungeons" }, { "quest", "Quests" } },
      get = function(d, k) return d.sources and d.sources[k] and true or false end,
      set = function(d, k, v) d.sources = d.sources or {} d.sources[k] = v end },
    -- Dungeon leaderboards (1.9): off until you turn it on; then your uploads carry the name below (gold.board),
    -- checked against Margin's name rules on the site. Off: your runs still count, as "A Margin player".
    { kind = "switch", label = "Show me on the leaderboards", hint = "Also lists your dungeon party by character name. Off: your runs count as \"A Margin player\"",
      get = function(d) return d.boardOn == true end,
      set = function(d, v)
        d.boardOn = v and true or nil
        MS.syncBoard(d)
        if not v and ns.MarginParty then ns.MarginParty.forget(d) end
      end },
    { kind = "text", label = "Leaderboard name", hint = "Your character's or a nickname; checked by a word filter", max = 24,
      get = function(d) return d.boardName or "" end,
      set = function(d, v) d.boardName = (v ~= "" and v) or nil MS.syncBoard(d) end },
    { kind = "switch", label = "Dungeon tracker", hint = "Opens in dungeons: bosses and gold earned",
      get = function(d) return d.runTracker ~= false end,
      set = function(d, v)
        d.runTracker = onOrFalse(v)
        if ns.MarginRun then if v then quiet(ns.MarginRun.show) else quiet(ns.MarginRun.off) end end
      end },
    { kind = "switch", label = "A goal to save for", hint = "Its own tab in Gold: how far you are, and the quickest way there",
      get = function(d) return d.goalOn ~= false end,
      set = function(d, v) d.goalOn = onOrFalse(v) end },
    { kind = "switch", label = "Gold ledger", hint = "Turning it off clears what it saved",
      get = function(d) return d.ledgerOn ~= false end,
      set = function(d, v)
        if v then d.ledgerOn = nil elseif ns.MarginLedger and ns.MarginLedger.command then quiet(ns.MarginLedger.command, "off") else d.ledgerOn = false end
      end },
  } },
  { "LOOK", {
    { kind = "chips", label = "Theme", hint = "Asks to reload when changed", options = { { "margin", "Margin" }, { "graphite", "Graphite" } },
      get = function(d) return d.theme == "graphite" and "graphite" or "margin" end,
      set = function(d, v)
        d.theme = v ~= "margin" and v or nil
        if ns.MarginUI and ns.MarginUI.themeName() ~= v then
          ns.MarginUI.reloadPrompt(string.upper((ns.MarginUI.THEMES[v] or {}).name or v) .. " THEME", "Reload your interface to see it.")
        elseif ns.MarginUI then
          ns.MarginUI.reloadPromptHide()
        end
      end },
    { kind = "slider", label = "Window size", hint = "Every Margin window at once. Applied when you let go", min = 70, max = 200, step = 10, unit = "%",
      get = function(d) return math.floor((d.scale or 1) * 100 + 0.5) end,
      set = function(_, v) quiet(ns.MarginGold and ns.MarginGold.setScale, v / 100) end },
    { kind = "button", label = "Window positions", hint = "Every Margin window back where it started", text = "Reset positions",
      run = function()
        if not (ns.MarginUI and ns.MarginUI.resetWindows) then return end
        ns.MarginUI.resetWindows()
        quiet(ns.MarginUI.reloadPrompt, "WINDOW POSITIONS", "Reload your interface to move the windows that are open.")
      end },
    -- the fade and the click sound together (8 Dec streamline). On when either is on, so nobody loses theirs.
    { kind = "switch", label = "Animations and sounds", hint = "A quick fade when windows open, a soft click on Margin buttons",
      get = function(d) return d.fade ~= false or d.clickSound == true end,
      set = function(d, v) d.fade = v d.clickSound = v or nil end },
    { kind = "switch", label = "Ready for you (opening screen)", hint = "Sales to collect, undercut auctions, things to post: most gold first",
      get = function(d) return d.homeNext ~= false end,
      set = function(d, v) d.homeNext = onOrFalse(v) end },
    { kind = "switch", label = "What moved today (opening screen)", hint = "The price that moved the most since yesterday",
      get = function(d) return d.homeMoves ~= false end,
      set = function(d, v) d.homeMoves = onOrFalse(v) if ns.MarginHome and ns.MarginHome.layout then quiet(ns.MarginHome.layout) end end },
    { kind = "switch", label = "Cooldowns and shopping list (opening screen)", hint = "What's ready to craft, and what's left to buy",
      get = function(d) return d.homeRow ~= false end,
      set = function(d, v) d.homeRow = onOrFalse(v) end },
    { kind = "multi", grid = true, label = "Also on the opening screen", hint = "What fills its bottom row when little is ready for you",
      options = { { "gold", "Gold/hr" }, { "routes", "Routes" }, { "runs", "Runs" }, { "shop", "Shopping" },
        { "cds", "Cooldowns" }, { "auctions", "Auctions" } },
      hubOptions = { { "gold", "Gold/hr" }, { "auctions", "Auctions" }, { "runs", "Runs" }, { "routes", "Routes" } },   -- (2.0: the rest have pages)
      get = function(_, k) return ns.MarginHome and ns.MarginHome.tileOn and ns.MarginHome.tileOn(k) end,
      set = function(_, k, v) if ns.MarginHome and ns.MarginHome.setTile then ns.MarginHome.setTile(k, v) end end },
  } },
  -- Share (1.9): its page is built by MarginShare (codes for settings and shopping lists)
  { "SHARE", {}, page = function(pg, w, pad, chip, fontString) return ns.MarginShare.buildPage(pg, w, pad, chip, fontString) end },
  { "GENERAL", {
    { kind = "switch", label = "Minimap button",
      get = function(d) return d.minimap ~= false end,
      set = function(d, v) d.minimap = v quiet(ns.MarginMinimap and ns.MarginMinimap.refresh) end },
    { kind = "switch", label = "Quiet mode", hint = "Nothing opens by itself. Auction house and mailbox panels and cooldown alerts stay on",
      get = function(d) return d.quiet == true end,
      set = function(d, v) d.quiet = v or nil end },
    { kind = "button", label = "What you do", hint = "Gather, craft or trade: which windows are on", text = "Change", opens = true,
      run = function() if ns.MarginWelcomePicker then ns.MarginWelcomePicker() end end },
    { kind = "switch", label = "Login message", hint = "One line in chat, only when there's something to do, like gold waiting in your mail",
      get = function(d) return d.loginLine ~= false end,
      set = function(d, v) d.loginLine = onOrFalse(v) end },
    { kind = "switch", label = "Rescan items after a game patch",
      get = function() return MarginScannerDB and MarginScannerDB.auto ~= false end,
      set = function(_, v) if MarginScannerDB then MarginScannerDB.auto = v end end },
    { kind = "key", which = "search", label = "Search key", hint = "One press opens the home window with its search box ready" },
  } },
}

-- What uploads carry for the leaderboards: the name only when "Show me" is on and a name is set.
function MS.syncBoard(d)
  local name = d.boardOn and type(d.boardName) == "string" and d.boardName:gsub("^%s+", ""):gsub("%s+$", "") or ""
  d.board = (name ~= "" and name:sub(1, 24)) or nil
end

-- A part turned off goes at once: its open windows close and the home window and menus redraw without it.
function MS.setFeature(key, v)
  ns.MarginUI.setFeature(key, v)
  if not v then
    if key == "gather" and running() then quiet(ns.MarginRoute.stop) end
    if key == "gather" and ns.MarginSparkle and ns.MarginSparkle.onRoute then quiet(ns.MarginSparkle.onRoute, false) end
    if key == "dungeons" then
      if ns.MarginRun then quiet(ns.MarginRun.hide) end
      quiet(ns.MarginGold and ns.MarginGold.checkInstance)   -- ends the run under way
      if MarginToolsRuns and MarginToolsRuns:IsShown() then MarginToolsRuns:Hide() end
    end
    if key == "gold" then
      quiet(ns.MarginGold and ns.MarginGold.endSession)
      if MarginToolsGold and MarginToolsGold:IsShown() and not running() then MarginToolsGold:Hide() end   -- (a route uses it too)
    end
    if key == "note" and ns.MarginNote and ns.MarginNote.window then
      local w = ns.MarginNote.window()
      if w and w:IsShown() then quiet(ns.MarginNote.close) end
    end
    if key == "ledger" and MarginToolsLedger and MarginToolsLedger:IsShown() then MarginToolsLedger:Hide() end
    if key == "cds" and MarginToolsCooldowns and MarginToolsCooldowns:IsShown() then MarginToolsCooldowns:Hide() end
    if key == "de" and MarginToolsDisenchant and MarginToolsDisenchant:IsShown() then quiet(ns.MarginDEQueue.toggle) end
    if key == "de" and ns.MarginDEQueue and ns.MarginDEQueue.disarm then quiet(ns.MarginDEQueue.disarm) end   -- its key does nothing now
    if key == "ah" then   -- the quick windows, if the auction house is open
      for _, n in ipairs({ "MarginToolsSellQueue", "MarginToolsBuyQueue", "MarginToolsAuctionsList" }) do local w = _G[n] if w and w.IsShown and w:IsShown() then pcall(w.Hide, w) end end
    end
    if key == "ah" then quiet(ns.MarginAuction and ns.MarginAuction.redraw) end
    if key == "craft" and ns.MarginProfession and ns.MarginProfession.redraw then
      for _, w in ipairs({ "modern", "trade", "craft" }) do quiet(ns.MarginProfession.redraw, w) end
    end
    local shown = ns.MarginItems and ns.MarginItems.shown and ns.MarginItems.shown()
    if (key == "dungeons" and shown == "dungeons") or (key == "gather" and shown == "routes") or (key == "moves" and shown == "moves") then
      quiet(ns.MarginItems.close)
    end
  elseif ns.MarginUI.reloadPrompt then
    for _, f in ipairs(ns.MarginUI.FEATURES or {}) do
      if f[1] == key then quiet(ns.MarginUI.reloadPrompt, f[2] .. " is on", "Some of it starts after a reload. Reload now, or it starts next time you log in.") end
    end
  end
  if ns.MarginHome and ns.MarginHome.layout then quiet(ns.MarginHome.layout) end
end

-- Settings put in place all at once (a settings code, or its Undo): a part they turn off stops what it was doing,
-- the same as its own switch would. (was: MarginUI.on for each feature, read before)
function MS.featuresAfter(was)
  for _, f in ipairs(ns.MarginUI.FEATURES or {}) do
    if was[f[1]] and not ns.MarginUI.on(f[1]) then MS.setFeature(f[1], false) end
  end
end
function MS.featuresNow()
  local was = {}
  for _, f in ipairs(ns.MarginUI.FEATURES or {}) do was[f[1]] = ns.MarginUI.on(f[1]) end
  return was
end

-- ---------------------------------------------------------------- what you do (the welcome picker, 8 Dec)
-- Which Settings rows and home tiles belong to each choice. Prices on tooltips and cooldown alerts are always on.
MS.DOING = {
  -- (the Dungeon tracker isn't one of these since 12/30/2026: it went off for anyone who picked Craft or Trade without Gather, a
  -- card that says "Herb and ore routes", and a tester farming Zul'Farrak never saw it open)
  gather = { rows = { "Floating route arrow", "Gold sparkle on nodes" }, tiles = { "gold", "routes", "runs" },
    features = { "gather" } },   -- (1.9: the picks in Start here set Features too)
  craft = { rows = { "Profit panel in the profession window", "Ready to craft", "Time to finish" }, tiles = { "cds" },
    features = { "craft" } },   -- (cooldown alerts stay on for everyone: only the tile goes)
  -- keep: the auction house is on for everyone, picked or not (12/19/2026); Trade only picks its home tiles
  trade = { keep = true, rows = { "Margin panel at the auction house", "Quick buy window for shopping lists",
    "Quick post window at the auction house", "Undercut check on the Auctions tab", "Auction mail summary at the mailbox" },
    tiles = { "shop", "auctions" }, features = { "ah" } },
}
-- Unpicked groups are turned off (and noted in d.doingOff); picked groups only get back what the picker itself
-- turned off before, so a player's own Settings choices are never undone. Nothing picked = nothing turned off.
function MS.applyDoing(picks)
  local d = gdb()
  if not d then return end
  local any = picks and (picks.gather or picks.craft or picks.trade)
  local off = type(d.doingOff) == "table" and d.doingOff or {}
  local function spec(label)
    for _, grp in ipairs(MS.GROUPS) do for _, sp in ipairs(grp[2]) do if sp.label == label then return sp end end end
  end
  local tiles = type(d.homeTiles) == "table" and d.homeTiles or nil
  if not tiles and ns.MarginHome and ns.MarginHome.TILES and ns.MarginHome.tileOn then   -- (no saved choice yet: the defaults)
    tiles = {}
    for _, k in ipairs(ns.MarginHome.TILES) do if ns.MarginHome.tileOn(k[1]) then tiles[k[1]] = true end end
  end
  for key, g in pairs(MS.DOING) do
    local want = (not any) or (picks[key] and true or false)
    local rowsOn = want or g.keep
    for _, label in ipairs(g.rows) do
      local sp = spec(label)
      if sp and sp.set and sp.get then
        if not rowsOn and sp.get(d) then pcall(sp.set, d, false) off[label] = true
        elseif rowsOn and off[label] then pcall(sp.set, d, true) off[label] = nil end
      end
    end
    for _, fk in ipairs(g.features or {}) do   -- a whole part: off for an unpicked group, back only if this turned it off
      local k = "feat:" .. fk
      if not rowsOn and ns.MarginUI.on(fk) then MS.setFeature(fk, false) off[k] = true   -- (stops what it was doing too)
      elseif rowsOn and off[k] then ns.MarginUI.setFeature(fk, true) off[k] = nil end
    end
    for _, t in ipairs(g.tiles) do
      local k = "tile:" .. t
      if tiles then
        if not want and tiles[t] then tiles[t] = nil off[k] = true
        elseif want and off[k] then tiles[t] = true off[k] = nil end
      end
    end
  end
  if tiles then d.homeTiles = tiles end
  d.doingOff = next(off) and off or nil
  d.doing = any and { gather = picks.gather or nil, craft = picks.craft or nil, trade = picks.trade or nil } or nil
  if ns.MarginHome and ns.MarginHome.layout then pcall(ns.MarginHome.layout) end
  if MS.refresh then pcall(MS.refresh) end   -- (it only redraws when Settings is open)
end

-- Before 1.8.6 a pick without Trade turned the auction house windows off. At login, what the picker turned off comes
-- back (once: it's forgotten then); what you turned off in Settings yourself stays off.
function MS.keepOn()
  local d = gdb()
  local off = d and type(d.doingOff) == "table" and d.doingOff
  if not off then return end
  if off["feat:cds"] then ns.MarginUI.setFeature("cds", true) off["feat:cds"] = nil end   -- (1.9 test builds turned it off)
  if off["Dungeon tracker"] then d.runTracker = nil off["Dungeon tracker"] = nil end   -- (a pick without Gather did, until 12/30/2026)
  for _, g in pairs(MS.DOING) do
    if g.keep then
      for _, label in ipairs(g.rows) do
        if off[label] then
          for _, grp in ipairs(MS.GROUPS) do
            for _, sp in ipairs(grp[2]) do if sp.label == label and sp.set then pcall(sp.set, d, true) end end
          end
          off[label] = nil
        end
      end
      for _, fk in ipairs(g.features or {}) do   -- and the whole part (1.9's Features)
        if off["feat:" .. fk] then ns.MarginUI.setFeature(fk, true) off["feat:" .. fk] = nil end
      end
    end
  end
  if not next(off) then d.doingOff = nil end
end

-- ---------------------------------------------------------------- building blocks
local function fs(parent, size, color, template)
  local s = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  if size then local font, _, flags = s:GetFont() s:SetFont(font, size, flags) end
  if color then s:SetTextColor(color[1], color[2], color[3]) end
  s:SetJustifyH("LEFT")
  return s
end
local function tex(parent, c, a, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetColorTexture(c[1], c[2], c[3], a or 1)
  return t
end

local function makeSwitch(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(30, 16)
  b.bg = tex(b, GOLD, 1, "BACKGROUND")
  b.bg:SetAllPoints()
  b.knob = tex(b, NAVY, 1, "ARTWORK")
  b.knob:SetSize(12, 12)
  b.round = ns.MarginUI and ns.MarginUI.roundTexture(b.bg, 4, ns.MarginUI.rgb("switchOn", 1)) and ns.MarginUI.roundTexture(b.knob, 4, NAVY[1], NAVY[2], NAVY[3], 1)
  if ns.MarginUI then ns.MarginUI.pad(b, 4) ns.MarginUI.press(b, nil, b.bg) end
  function b:Show_(on)
    if ns.MarginHub and self.round then   -- 2.0: navy like the buttons, only the knob is gold (Zach, 12/21/2026)
      if on then ns.MarginUI.paint(self.bg, "on") else self.bg:SetVertexColor(ns.MarginUI.rgb("navy", 1)) end
      self.knob:SetVertexColor(ns.MarginUI.rgb(on and "goldHi" or "grey", 1))
      self.knob:ClearAllPoints()
      self.knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
      return
    end
    -- 1.7.21: quiet. On: a gold knob on a dim gold track; off: a grey knob on the line colour. (A window of
    -- solid gold switches was a wall of gold.)
    local c, ca = on and ns.MarginUI.C.switchOn or LINE, on and 0.30 or 1
    local k = on and ns.MarginUI.C.switchOn or GREY
    if self.round then   -- rounded textures are tinted, not recoloured
      self.bg:SetVertexColor(c[1], c[2], c[3], ca)
      self.knob:SetVertexColor(k[1], k[2], k[3], 1)
    else
      self.bg:SetColorTexture(c[1], c[2], c[3], ca)
      self.knob:SetColorTexture(k[1], k[2], k[3], 1)
    end
    self.knob:ClearAllPoints()
    self.knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
  end
  return b
end

local function makeChip(parent, text)
  local b = CreateFrame("Button", nil, parent)
  b.fill = ns.MarginUI.tab(b, false)
  b.text = fs(b, 10)
  ns.MarginUI.buttonFont(b.text, 9)
  ns.MarginUI.word(b, b.text)
  b.text:SetText(text)
  b:SetHeight(20)
  ns.MarginUI.fit(b, b.text, 24, 38)
  if ns.MarginUI then ns.MarginUI.pad(b, 2) ns.MarginUI.press(b, b.text) end
  function b:Show_(on)
    -- picked: brighter, with white text
    ns.MarginUI.paint(self.fill, on and "on" or "normal")
    if on then self.text:SetTextColor(1, 1, 1) else self.text:SetTextColor(GREY[1], GREY[2], GREY[3]) end
  end
  return b
end

local function makeSlider(parent, spec, onChange)
  local s = CreateFrame("Frame", nil, parent)
  s:SetSize(90, 14)
  s:EnableMouse(true)
  s.track = tex(s, LINE, 1)
  s.track:SetHeight(4)
  s.track:SetPoint("LEFT")
  s.track:SetPoint("RIGHT")
  s.fill = tex(s, GOLD, 1, "OVERLAY")
  s.fill:SetHeight(4)
  s.fill:SetPoint("LEFT")
  function s:Show_(v)
    s.value = v
    local f = (v - spec.min) / (spec.max - spec.min)
    self.fill:SetWidth(math.max(1, 90 * math.max(0, math.min(1, f))))
  end
  local function fromCursor()
    local x = GetCursorPosition() / (s:GetEffectiveScale() or 1)
    local f = (x - (s:GetLeft() or 0)) / 90
    f = math.max(0, math.min(1, f))
    local v = spec.min + math.floor(f * (spec.max - spec.min) / spec.step + 0.5) * spec.step
    return v
  end
  -- follows the mouse only while dragging (no per-frame work otherwise)
  local function follow()
    local v = fromCursor()
    if v ~= s.last then s.last = v onChange(v, false) end
  end
  s:SetScript("OnMouseDown", function() s.dragging = true s.last = nil follow() s:SetScript("OnUpdate", follow) end)
  s:SetScript("OnMouseUp", function()
    s.dragging = false
    s:SetScript("OnUpdate", nil)
    if s.last then onChange(s.last, true) end
  end)
  ns.MarginController.slider(s, function(d)
    local v = math.max(spec.min, math.min(spec.max, (s.value or spec.min) + d * spec.step))
    if v ~= s.value then onChange(v, true) end
  end)
  return s
end

-- ---------------------------------------------------------------- the window
local win
local function houseText()
  local d = gdb()
  local key = d and d.house
  for _, h in ipairs((ns.MarginPrices and ns.MarginPrices.houses) or {}) do
    if h.key == key then return tostring(h.name or key) end
  end
  return key and tostring(key) or "Not chosen yet"
end

-- 1.7.21: one group at a time, behind tabs along the top (the window was one long scroll of ~35 rows). Each row is
-- its name, its explanation as a small grey line under it, and its control on the right, with a hairline between
-- rows. Tabs in this order; a group an extension adds goes on the end.
local TABS = { { "FEATURES", "Features" }, { "AUCTION HOUSE", "Auction house" }, { "PROFESSIONS", "Professions" }, { "ROUTES AND GATHERING", "Gathering" },
  { "GOLD PER HOUR", "Gold" }, { "TOOLTIPS", "Tooltips" }, { "LOOK", "Look" }, { "SHARE", "Share" }, { "GENERAL", "General" } }
local function tabName(group)
  for _, t in ipairs(TABS) do if t[1] == group then return t[2] end end
  return (group:sub(1, 1) .. group:sub(2):lower())
end

local function build()
  -- 2.0: the same pages inside the one window (MS.embed), without a window of their own round them
  local hub = ns.MarginHub and ns.MarginHub.pages.settings.frame
  local f = CreateFrame("Frame", hub and "MarginToolsHubSettings" or "MarginToolsSettings", hub or UIParent, not hub and BackdropTemplateMixin and "BackdropTemplate" or nil)
  if hub then
    SIDE, W = 144, ns.MarginHub.PW - 144   -- the groups, then their settings in a panel
    f:SetPoint("TOPLEFT", 0, 34)   -- (its title's room, not used here)
  else
  f:SetFrameStrata("FULLSCREEN_DIALOG")   -- above the home screen it opens from
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if ns.MarginUI then ns.MarginUI.fade(f) end
  f:SetPoint("CENTER", 0, 40)
  if ns.MarginUI then ns.MarginUI.place(f, "settings") end
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(NAVY[1], NAVY[2], NAVY[3], 0.97)
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  if ns.MarginUI then ns.MarginUI.round(f, 6) end
  if ns.MarginUI.escapable then ns.MarginUI.escapable(f) end   -- Esc closes it
  if ns.MarginGold and ns.MarginGold.scale then f:SetScale(ns.MarginGold.scale()) end
  end
  f:SetWidth(SIDE + W)
  f.title = fs(f, nil, GOLD, "GameFontNormalSmall")
  if ns.MARGIN_TITLE_FONT then f.title:SetFont(ns.MARGIN_TITLE_FONT, 11, "") end
  f.title:SetTextColor(ns.MarginUI.rgb("goldHi"))
  f.title:SetPoint("TOPLEFT", PAD, -9)
  f.title:SetText("Settings")   -- (the heading font's small letters are small capitals)
  f.close = ns.MarginUI.close(f)
  local top = tex(f, LINE, 1)
  top:SetHeight(1)
  top:SetPoint("TOPLEFT", 0, -30)
  top:SetPoint("TOPRIGHT", 0, -30)

  if hub then f.title:Hide() f.close:Hide() top:Hide() end

  -- 1.9: whose settings these are. All characters (as always), or only this one.
  f.forLabel = fs(f, 10, GREY)
  ns.MarginUI.menuFont(f.forLabel, 10)
  f.forLabel:SetPoint("TOPLEFT", hub and 10 or PAD, -41)
  if hub then ns.MarginUI.menuFont(f.forLabel, 12) end
  f.forLabel:SetText("Settings for")
  f.forAll = makeChip(f, "All characters")
  f.forAll:SetPoint("LEFT", f.forLabel, "RIGHT", 8, 0)
  f.forOwn = makeChip(f, "Only this character")
  ns.MarginUI.after(f.forOwn, f.forAll)
  local function pickFor(own)
    if not ns.MarginUI.setSettingsOwn or ns.MarginUI.settingsOwn() == own then return end
    local changed = ns.MarginUI.setSettingsOwn(own)
    MS.refresh()
    if ns.MarginHome and ns.MarginHome.layout then quiet(ns.MarginHome.layout) end
    if changed and ns.MarginUI.reloadPrompt then
      quiet(ns.MarginUI.reloadPrompt, own and "THIS CHARACTER'S SETTINGS" or "SHARED SETTINGS", "Reload your interface to see all of them.")
    end
  end
  f.forAll:SetScript("OnClick", function() pickFor(false) end)
  f.forOwn:SetScript("OnClick", function() pickFor(true) end)
  f.forOwn:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Only this character", 1, 1, 1)
    GameTooltip:AddLine("Starts as a copy of your shared settings, then goes its own way. Prices, routes, the ledger, shopping lists, the theme and window places stay shared. Back to All characters keeps this copy for later.", GREY[1], GREY[2], GREY[3], true)
    GameTooltip:Show()
  end)
  f.forOwn:HookScript("OnLeave", function() GameTooltip:Hide() end)
  local forLine = tex(f, LINE, 1)
  forLine:SetHeight(1)
  forLine:SetPoint("TOPLEFT", 0, -60)
  forLine:SetPoint("TOPRIGHT", 0, -60)
  if hub then
    -- bigger words, like the pages' own tabs
    for _, c in ipairs({ f.forAll, f.forOwn }) do
      c:SetHeight(26)
      ns.MarginUI.buttonFont(c.text, 11)
      ns.MarginUI.fit(c, c.text, 24, 40)
    end
    forLine:Hide()
    f.box = ns.MarginHub.panel(f, SIDE, 70, W, ns.MarginHub.PH - 36)
  end

  -- the tabs (laid out once the heading font is in: a row that's too wide wraps onto a second line)
  f.tabs, f.pages, f.rows = {}, {}, {}
  local order = {}
  for _, t in ipairs(TABS) do
    for gi, g in ipairs(MS.GROUPS) do if g[1] == t[1] then order[#order + 1] = gi end end
  end
  for gi, g in ipairs(MS.GROUPS) do
    local known = false
    for _, t in ipairs(TABS) do if t[1] == g[1] then known = true end end
    if not known then order[#order + 1] = gi end
  end
  -- 1.9: the groups down a sidebar (they were tabs along the top, wrapping onto two rows)
  for i, gi in ipairs(order) do
    local t = CreateFrame("Button", nil, f)
    t:SetSize(SIDE - 16, 24)
    t.bg = tex(t, ns.MarginUI.C.btnOn, 1, "BACKGROUND")
    t.bg:SetAllPoints()
    if hub then
      t:SetSize(SIDE - 10, 30)
      t.bg:Hide()
      t.bg = ns.MarginUI.pill(t, false, true)   -- the page you're on is an arrow, like the sidebar's section beside it
      ns.MarginUI.paint(t.bg, "off")
      ns.MarginUI.onTheme(function() ns.MarginUI.paint(t.bg, t.on and "on" or "off") end)
    end
    t.text = fs(t, 12, GREY)
    ns.MarginUI.menuFont(t.text, hub and 13 or 12)
    t.text:SetPoint("LEFT", 10, 0)
    t.text:SetText(tabName(MS.GROUPS[gi][1]))
    t.line = tex(t, ns.MarginUI.C.goldHi, 1, "OVERLAY")
    t.line:SetWidth(2)
    t.line:SetPoint("TOPLEFT", 0, 0)
    t.line:SetPoint("BOTTOMLEFT", 0, 0)
    t.gi = gi
    t:SetScript("OnClick", function() MS.select(gi) end)
    if ns.MarginUI then ns.MarginUI.press(t, t.text) end
    f.tabs[i] = t
  end
  f.tabLine = tex(f, LINE, 1)   -- the sidebar's edge
  f.tabLine:SetWidth(1)
  if hub then
    f.tabLine:Hide()
    f.report = ns.MarginHub.link(f, "Report a bug", function() if ns.MarginReport then ns.MarginReport.open() end end)
    f.report:SetPoint("BOTTOMLEFT", f.box, "BOTTOMLEFT", 10 - SIDE, 7)
  end

  -- one page per group
  local function changedRow() local d = gdb() if d then MS.refresh() end end
  for gi, group in ipairs(MS.GROUPS) do
    local pg = CreateFrame("Frame", nil, f)
    pg:SetWidth(W)
    if hub then pg:SetFrameLevel(f.box:GetFrameLevel() + 1) end
    pg:SetPoint("TOPLEFT", 0, -60)   -- a place before its text is set (layoutTabs moves it)
    pg:Hide()
    f.pages[gi] = pg
    local y = -4
    local specs = group[2]
    if group.page then y = -((ns.MarginShare and group.page(pg, W, PAD, makeChip, fs)) or 40) + 6 end
    -- 2.0: the page has a set height, so its rows are as roomy as their number allows
    local hintH, plainH = 36, 26
    local function twoLines(spec)   -- an explanation too long for one line gets a second one instead of "..."
      return hub and hintH >= 36 and spec.kind == "switch" and ns.MarginHub.wide(spec.hint or "", 11) > W - 2 * PAD - 42
    end
    if hub then
      local room = ns.MarginHub.PH - 36 - 2 + y
      for _, k in ipairs({ { 44, 36 }, { 40, 32 }, { 36, 28 }, { 33, 26 } }) do
        hintH, plainH = k[1], k[2]
        local need = 0
        for _, spec in ipairs(specs) do
          need = need + (spec.gapBefore or 0) + ((spec.hint or "") ~= "" and hintH or plainH)
          if twoLines(spec) then need = need + 14 end
          if spec.grid then need = need + math.ceil(#(spec.hubOptions or spec.options) / 2) * 18 + 8 end
        end
        if need <= room then break end
      end
    end
    for si, spec in ipairs(specs) do
      local r = { spec = spec, page = gi }
      y = y - (spec.gapBefore or 0)
      local hasHint = spec.hint and spec.hint ~= ""
      local h = (hasHint and hintH or plainH) + (hasHint and twoLines(spec) and 14 or 0)
      local mid = y - h / 2   -- the row's middle, where its control sits
      r.label = fs(pg, 11)
      local tight = hub and hintH < 36   -- (twelve switches: smaller names, so the rows keep some air)
      ns.MarginUI.menuFont(r.label, hub and (tight and 12 or 13) or 11)
      r.label:SetTextColor(0.92, 0.91, 0.87)
      r.label:SetWordWrap(false)
      r.label:SetPoint("TOPLEFT", PAD, y - (hub and (hasHint and (h - (tight and 25 or 28) - (twoLines(spec) and 14 or 0)) / 2 or (h - 14) / 2) or (hasHint and 6 or 7)))
      r.label:SetText(spec.label)
      if hasHint then
        r.hint = CreateFrame("Frame", nil, pg)
        r.hint.text = fs(r.hint, 10, GREY)
        ns.MarginUI.menuFont(r.hint.text, hub and 11 or 10)
        r.hint.text:SetTextColor(GREY[1], GREY[2], GREY[3])
        r.hint.text:SetWordWrap(false)
        r.hint.text:SetText(spec.hint)
        r.hint:SetPoint("TOPLEFT", r.label, "BOTTOMLEFT", 0, tight and -1 or -2)
        r.hint:SetSize(1, twoLines(spec) and 27 or 12)
        r.hint.text:SetPoint("LEFT")
        if twoLines(spec) then r.hint.text:SetWordWrap(true) r.hint.text:SetJustifyH("LEFT") end
        r.hint:EnableMouse(true)   -- a hint cut short shows in full on hover
        r.hint:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          GameTooltip:SetText(spec.label, 1, 1, 1)
          GameTooltip:AddLine(spec.hint, GREY[1], GREY[2], GREY[3], true)
          GameTooltip:Show()
        end)
        r.hint:SetScript("OnLeave", function() GameTooltip:Hide() end)
      end
      local leftmost   -- the control the label must stop before
      if spec.kind == "switch" then
        r.ctl = makeSwitch(pg)
        r.ctl:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, mid)
        r.ctl:SetScript("OnClick", function()
          local d = gdb()
          if d then spec.set(d, not spec.get(d)) changedRow() end
        end)
        leftmost = r.ctl
        if spec.slider then   -- a slider in the same row, left of the switch (the sparkle range)
          local sl = spec.slider
          r.value = fs(pg, 11, GOLD)
          r.value:SetPoint("RIGHT", r.ctl, "LEFT", -8, 0)
          r.value:SetJustifyH("RIGHT")
          r.value:SetWidth(40)
          r.slider = makeSlider(pg, sl, function(v)
            r.value:SetText(v .. sl.unit)
            r.slider:Show_(v)
            local d = gdb() if d then sl.set(d, v) end
          end)
          r.slider:SetWidth(70)
          r.slider:SetPoint("RIGHT", r.value, "LEFT", -4, 0)
          leftmost = r.slider
        end
      elseif (spec.kind == "chips" or spec.kind == "multi") and not spec.grid then
        r.chips = {}
        local prev
        for i = #spec.options, 1, -1 do
          local o = spec.options[i]
          local c = makeChip(pg, o[2])
          if prev then ns.MarginUI.before(c, prev) else c:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, mid) end
          prev = c
          c:SetScript("OnClick", function()
            local d = gdb()
            if not d then return end
            if spec.kind == "chips" then spec.set(d, o[1]) else spec.set(d, o[1], not spec.get(d, o[1])) end
            changedRow()
          end)
          r.chips[o[1]] = c
        end
        leftmost = prev
      elseif spec.kind == "multi" and spec.grid then
        -- a checklist under the name, two columns (Home screen tiles)
        r.chips = {}
        local colW = (W - 2 * PAD) / 2
        local options = hub and spec.hubOptions or spec.options
        for i, o in ipairs(options) do
          local c = CreateFrame("Button", nil, pg)
          c:SetSize(colW - 6, 16)
          local row, col = math.floor((i - 1) / 2), (i - 1) % 2
          c:SetPoint("TOPLEFT", PAD + col * colW, y - (hasHint and (hub and hintH + 2 or 38) or 26) - row * 18)
          c.box = tex(c, LINE, 1)
          c.box:SetSize(10, 10)
          c.box:SetPoint("LEFT", 0, 0)
          c.text = fs(c, 11)
          ns.MarginUI.menuFont(c.text, hub and 12 or 11)
          c.text:SetPoint("LEFT", c.box, "RIGHT", 7, 0)
          c.text:SetText(o[2])
          function c:Show_(on)
            local k = on and GOLD or GREY
            self.box:SetColorTexture(k[1], k[2], k[3], on and 1 or 0.6)
            if on then self.text:SetTextColor(0.92, 0.91, 0.87) else self.text:SetTextColor(GREY[1], GREY[2], GREY[3]) end
          end
          c:SetScript("OnClick", function()
            local d = gdb()
            if d then spec.set(d, o[1], not spec.get(d, o[1])) changedRow() end
          end)
          r.chips[o[1]] = c
        end
        h = (hasHint and (hub and hintH + 2 or 38) or 26) + math.ceil(#options / 2) * 18 + 6
      elseif spec.kind == "text" then
        -- a short text box (the leaderboard name): saved on Enter or when you click away
        local box = CreateFrame("EditBox", nil, pg, BackdropTemplateMixin and "BackdropTemplate" or nil)
        box:SetSize(130, 20)
        box:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, mid)
        box:SetAutoFocus(false)
        box:SetFontObject(ChatFontNormal or GameFontHighlight)
        box:SetTextInsets(6, 6, 0, 0)
        if box.SetMaxLetters then box:SetMaxLetters(spec.max or 24) end
        if box.SetBackdrop then
          box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
          box:SetBackdropColor(0, 0, 0, 0.35)
          box:SetBackdropBorderColor(LINE[1], LINE[2], LINE[3], 1)
        end
        local function save(self)
          local d = gdb()
          if d then spec.set(d, (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
        end
        box:SetScript("OnEnterPressed", function(self) save(self) self:ClearFocus() end)
        box:SetScript("OnEditFocusLost", save)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        r.ctl = box
        leftmost = box
      elseif spec.kind == "key" then
        -- the key you press for "Disenchant next item": click, then press any key (Esc cancels)
        r.ctl = makeChip(pg, "Set key")
        r.ctl:Show_(true)
        r.ctl:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, mid)
        r.ctl:SetScript("OnClick", function() MS.captureRow(r) end)
        leftmost = r.ctl
      elseif spec.kind == "button" then
        r.ctl = makeChip(pg, spec.text)
        r.ctl:Show_(true)   -- a button: the solid pill (8 Dec: one kind of button)
        r.ctl:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, mid)
        r.ctl:SetScript("OnClick", function()
          spec.run()
          if spec.opens then return end   -- it opens a window: no "Done"
          r.ctl.text:SetText("Done")
          if C_Timer and C_Timer.After then C_Timer.After(1.5, function() r.ctl.text:SetText(spec.text) end) end
        end)
        leftmost = r.ctl
      elseif spec.kind == "slider" then
        r.value = fs(pg, 11, GOLD)
        r.value:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, mid)
        r.value:SetJustifyH("RIGHT")
        r.value:SetWidth(40)
        r.ctl = makeSlider(pg, spec, function(v, final)
          r.value:SetText(v .. spec.unit)
          r.ctl:Show_(v)
          -- the window size only changes on release (the windows would move under the cursor while dragging)
          if final or spec.unit ~= "%" then local d = gdb() if d then spec.set(d, v) end end
        end)
        r.ctl:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD - 44, mid)
        leftmost = r.ctl
      end
      -- the name (and its explanation) stop short of the control: cut short with "..." rather than run under it
      if leftmost then
        r.label:SetPoint("RIGHT", leftmost, "LEFT", -10, 0)
        if r.hint then r.hint:SetPoint("RIGHT", leftmost, "LEFT", -10, 0) r.hint.text:SetPoint("RIGHT") end
      else
        r.label:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, 0)
        if r.hint then r.hint:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, 0) r.hint.text:SetPoint("RIGHT") end
      end
      -- a hairline between rows
      if si < #specs then
        local hl = tex(pg, LINE, 0.6)
        hl:SetHeight(1)
        hl:SetPoint("TOPLEFT", PAD, y - h)
        hl:SetPoint("TOPRIGHT", -PAD, y - h)
      end
      f.rows[#f.rows + 1] = r
      y = y - h
    end
    pg.height = -y + 6
    pg:SetHeight(pg.height)
  end

  f.foot = tex(f, LINE, 1)
  f.foot:SetHeight(1)
  f.house = fs(f, 10, GREY)
  ns.MarginUI.menuFont(f.house, 10)
  f.change = CreateFrame("Button", nil, f)
  f.change:SetSize(60, 14)
  f.change.text = fs(f.change, 10, GOLD)
  ns.MarginUI.buttonFont(f.change.text, 10)
  f.change.text:SetPoint("RIGHT")
  f.change.text:SetText("Change")
  f.change:SetScript("OnClick", function() if ns.MarginHome and ns.MarginHome.pickHouse then quiet(ns.MarginHome.pickHouse) end end)
  f.house:SetPoint("RIGHT", f.change, "LEFT", -8, 0)
  f.house:SetWordWrap(false)
  if hub then f.foot:Hide() f.house:Hide() f.change:Hide() end   -- (the window's own header has the market and Change)
  f:HookScript("OnShow", function()   -- HookScript: SetScript would wipe the Esc hook added above
    f.openedAt = GetTime and GetTime() or 0
    MS.layoutTabs() MS.freshText() MS.refresh()
  end)
  return f
end

-- The tabs in rows (a second row only if they don't fit), the open page under them, the footer under that; the
-- window is as tall as the page you're on.
function MS.layoutTabs()
  local f = win
  if not f then return end
  local top = -64   -- under the title and the "Settings for" line
  if ns.MarginHub then top = -66 end   -- (2.0: level with the panel the settings sit in)
  for i, t in ipairs(f.tabs) do
    t:ClearAllPoints()
    if ns.MarginHub then t:SetPoint("TOPLEFT", 0, top - 4 - (i - 1) * 33) else t:SetPoint("TOPLEFT", 8, top - 8 - (i - 1) * 27) end
  end
  local sideH = 8 + #f.tabs * 27 + 8
  local sel = rawget(f, "selected") or (f.tabs[1] and f.tabs[1].gi) or 1
  local pg = f.pages[sel]
  for gi, p in ipairs(f.pages) do if gi == sel then p:Show() else p:Hide() end end
  pg:ClearAllPoints()
  pg:SetPoint("TOPLEFT", SIDE, top - 4)
  for _, t in ipairs(f.tabs) do
    local on = t.gi == sel
    t.line:SetShown(on and not ns.MarginHub)
    t.on = on and true or false
    if ns.MarginHub then ns.MarginUI.paint(t.bg, on and "on" or "off") else t.bg:SetShown(on) end
    if on then t.text:SetTextColor(1, 1, 1) else t.text:SetTextColor(GREY[1], GREY[2], GREY[3]) end
  end
  local footY = top - math.max(sideH, (pg.height or 100) + 4)
  f.tabLine:ClearAllPoints()
  f.tabLine:SetPoint("TOPLEFT", SIDE - 1, top)
  f.tabLine:SetPoint("BOTTOMLEFT", f, "TOPLEFT", SIDE - 1, footY)
  f.foot:ClearAllPoints()
  f.foot:SetPoint("TOPLEFT", 0, footY)
  f.foot:SetPoint("TOPRIGHT", 0, footY)
  f.change:ClearAllPoints()
  f.change:SetPoint("TOPRIGHT", -PAD, footY - 9)
  f.house:ClearAllPoints()
  f.house:SetPoint("TOPLEFT", PAD, footY - 10)
  f.house:SetPoint("RIGHT", f.change, "LEFT", -8, 0)
  f:SetHeight(-footY + 30)
end
-- A name with a set width stays blank in the game when its text was set while its page had no place on screen yet
-- (12/19/2026: every name in Settings missing). So the open page's names are set again once it's placed and shown.
-- Once now and once on the next frame, when every size has settled.
local function setNames()
  if not win then return end
  local sel = rawget(win, "selected") or (win.tabs[1] and win.tabs[1].gi) or 1
  for _, r in ipairs(win.rows) do
    if r.page == sel then
      if r.label then r.label:SetText("") r.label:SetText(r.spec.label) end
      if r.hint and r.hint.text then r.hint.text:SetText("") r.hint.text:SetText(r.spec.hint) end
    end
  end
  if MS.GROUPS[sel] and MS.GROUPS[sel].page and ns.MarginShare and ns.MarginShare.freshText then quiet(ns.MarginShare.freshText) end
end
function MS.freshText()
  setNames()
  if C_Timer and C_Timer.After then C_Timer.After(0, setNames) end
end
-- Open a tab (by its place in MS.GROUPS); remembered for next time.
function MS.select(gi)
  if not win then return end
  win.selected = gi
  local d = gdb()
  if d then d.settingsTab = MS.GROUPS[gi] and MS.GROUPS[gi][1] or nil end
  MS.layoutTabs()
  MS.freshText()
  MS.refresh()
end
ns.MarginUI.afterRefit(function() if win and win:IsShown() then MS.layoutTabs() end end)

function MS.refresh()
  if not win then return end
  local d = gdb()
  if not d then return end
  for _, r in ipairs(win.rows) do
    local s = r.spec
    if s.kind == "switch" then
      r.ctl:Show_(s.get(d))
      if r.slider and not r.slider.dragging then
        local v = s.slider.get(d)
        r.value:SetText(v .. s.slider.unit)
        r.slider:Show_(v)
        r.slider:SetAlpha(s.get(d) and 1 or 0.4)
        r.value:SetAlpha(s.get(d) and 1 or 0.4)
      end
    elseif s.kind == "chips" then
      local cur = s.get(d)
      for k, c in pairs(r.chips) do c:Show_(k == cur) end
    elseif s.kind == "multi" then
      for k, c in pairs(r.chips) do c:Show_(s.get(d, k)) end
    elseif s.kind == "text" then
      if not (r.ctl.HasFocus and r.ctl:HasFocus()) then r.ctl:SetText(s.get(d) or "") end
    elseif s.kind == "key" and not r.listening then
      local k = ns.MarginDEQueue and ns.MarginDEQueue.key and ns.MarginDEQueue.key(s.which)
      r.ctl.text:SetText(k or "Set key")
      ns.MarginUI.fit(r.ctl, r.ctl.text, 16, 54)
      r.ctl:Show_(k ~= nil)
    elseif s.kind == "slider" and not r.ctl.dragging then
      local v = s.get(d)
      r.value:SetText(v .. s.unit)
      r.ctl:Show_(v)
    end
  end
  local own = ns.MarginUI.settingsOwn and ns.MarginUI.settingsOwn() or false
  local me = UnitName and UnitName("player")
  win.forOwn.text:SetText(type(me) == "string" and me ~= "" and ("Only " .. me) or "Only this character")
  ns.MarginUI.refit(win.forOwn)
  win.forAll:Show_(not own)
  win.forOwn:Show_(own)
  if ns.MarginShare and ns.MarginShare.refresh and ns.MarginShare.page and ns.MarginShare.page() then quiet(ns.MarginShare.refresh) end
  win.house:SetText(("Auction house: " .. ns.MarginUI.S.gold) .. houseText() .. "|r")
  if ns.MarginHome and ns.MarginHome.refresh then quiet(ns.MarginHome.refresh) end
end

-- Listen for the disenchant key on its row ("Press a key..."), then show it.
function MS.captureRow(r)
  if not (r and ns.MarginDEQueue and ns.MarginDEQueue.captureKey) then return end
  r.listening = true
  local ok = ns.MarginDEQueue.captureKey(function() r.listening = nil MS.refresh() end, r.spec.which)
  if not ok then r.listening = nil MS.refresh() end
end
-- anchor (optional): a window to open beside, top edges level (the home window's ALL SETTINGS does this).
function MS.open(anchor, group)
  if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("settings") end
  if not gdb() then return end
  if ns.MarginHub then ns.MarginHub.open("settings", group or gdb().settingsTab) return end
  win = win or build()
  local want = group or (gdb().settingsTab)
  win.selected = rawget(win, "selected") or (win.tabs[1] and win.tabs[1].gi) or 1   -- first time: the first tab
  for gi, g in ipairs(MS.GROUPS) do if g[1] == want then win.selected = gi end end
  if anchor and anchor.IsShown and anchor:IsShown() then
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 10, 0)
    if win.SetClampedToScreen then win:SetClampedToScreen(true) end
  end
  win:Show()
  if win.Raise then win:Raise() end
  MS.refresh()
end

function MS.prebuild() if not gdb() or ns.MarginHub then return end win = win or build() win:Hide() end
-- 2.0: the settings are a page of the one window
function MS.embed() win = win or build() win:Show() end
function MS.pick(group)
  if not win then return end
  for gi, g in ipairs(MS.GROUPS) do if g[1] == group then win.selected = gi end end
end
function MS.toggle(anchor)
  if ns.MarginHub then
    if ns.MarginHub.shown() and ns.MarginHub.current() == "settings" then ns.MarginHub.toggle() else MS.open() end
    return
  end
  if win and win:IsShown() then
    -- a second click right after opening (a double click, or a click while it was still building) keeps it open
    local t = GetTime and GetTime() or 0
    if t - (rawget(win, "openedAt") or -1) < 0.4 then return end
    win:Hide()
  else
    MS.open(anchor)
  end
end
-- From a search result on the home screen: open at that setting's tab.
function MS.openAt(group, anchor) MS.open(anchor, group) MS.layoutTabs() MS.freshText() end

-- The game's Options > AddOns list: a small page with a button that opens this window.
local function registerOptions()
  if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
  local p = CreateFrame("Frame")
  p.title = fs(p, 16)
  if ns.MARGIN_TITLE_FONT then p.title:SetFont(ns.MARGIN_TITLE_FONT, 16, "") end
  p.title:SetTextColor(ns.MarginUI.rgb("goldHi"))
  p.title:SetPoint("TOPLEFT", 16, -16)
  p.title:SetText("Margin Tools")
  p.text = fs(p, 11, GREY)
  ns.MarginUI.menuFont(p.text, 11)
  p.text:SetPoint("TOPLEFT", 16, -42)
  local version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("MarginScanner", "Version"))
    or (GetAddOnMetadata and GetAddOnMetadata("MarginScanner", "Version")) or ""
  local y, m, d = tostring(ns.MarginPrices and ns.MarginPrices.date or ""):match("^(%d+)-(%d+)-(%d+)")
  p.text:SetText((version ~= "" and ("Version " .. version) or "") .. (y and ((version ~= "" and " · " or "") .. "prices from " .. m .. "/" .. d .. "/" .. y) or ""))
  -- Margin's own button (never the game's red one)
  p.button = CreateFrame("Button", nil, p)
  p.button:SetHeight(22)
  p.button.text = fs(p.button, 10)
  ns.MarginUI.buttonFont(p.button.text, 10)
  p.button.text:SetPoint("CENTER", 0, 0)
  p.button.text:SetText("Open Margin settings")
  ns.MarginUI.primaryButton(p.button, p.button.text)
  ns.MarginUI.fit(p.button, p.button.text, 24, 60)
  ns.MarginUI.press(p.button, p.button.text)
  p.button:SetPoint("TOPLEFT", 16, -64)
  p.button:SetScript("OnClick", function()
    if InCombatLockdown and InCombatLockdown() then MS.open() return end   -- (the game's panel can't be closed in a fight)
    if SettingsPanel and SettingsPanel.Hide then pcall(SettingsPanel.Hide, SettingsPanel) end
    MS.open()
  end)
  p.more = fs(p, 11, GREY)
  ns.MarginUI.menuFont(p.more, 11)
  p.more:SetPoint("TOPLEFT", 16, -98)
  p.more:SetText("Or type /margin for the home window, /margin settings for this.")
  MS.optionsPage = p
  local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, p, "Margin Tools")
  if ok and cat then pcall(Settings.RegisterAddOnCategory, cat) end
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() pcall(MS.keepOn) pcall(registerOptions) end)
