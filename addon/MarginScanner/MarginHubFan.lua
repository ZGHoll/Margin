-- Margin Tools: how you get around the window (Zach's pick, 01/01/2027: "Fan with Bar").
--  * It opens on the fan: a slanted picture for each section with its name, what it has for you now and every page in it.
--  * Inside a page the fan is a strip along the top: every section's name, always in the same place, each on its own picture.
--  * Fold up makes the window a bar that can stay on screen while you play: the row you had on top of your page, and the names.
--  * What's under the mouse is said in plain words at the bottom of the window.
-- The pictures are the game's own loading screens and maps, cut to shape by moving their corners: no files of ours.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT, UI = ns.MarginHub, ns.MarginItems, ns.MarginUI
local S, coins, text, setText = HB.S, HB.coins, HB.text, UI.setText
local W, HEAD, TOP = HB.W, HB.HEAD, HB.TOP
local pages, SECTION = HB.pages, HB.SECTION
local FAN = { "plan", "crafting", "farm", "prices", "trade", "gold" }
local GREEN, RED = "|cff6bd978", "|cffff7b7b"
UI.onTheme(function(s) GREEN = s.green or GREEN end)
local function grey(t) return S("grey") .. t .. "|r" end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- What each page is for, in a few plain words (shown while the mouse is on its name).
local SAYS = {
  home = "what pays most right now, and what's ready for you",
  crafts = "what sells for more than its materials cost", yours = "cooldowns on all your characters, and what's waiting to be made",
  requests = "players who want something you can make", level = "the cheapest way to raise a profession", crates = "the cheapest way to fill each Waylaid Crate",
  where = "routes, dungeons and solo farms in one list, best gold an hour first",
  routes = "loops to farm, best gold an hour first", here = "what there is to gather where you are", nodes = "every herb and vein you've found",
  market = "every item that sells, most gold traded first", flips = "listed well under what they usually go for", moves = "what went up or down since yesterday",
  watch = "your own price alerts", de = "gear worth more as dust and shards",
  dungeons = "what each dungeon pays an hour", farms = "dungeons players farm alone", runs = "every run you've finished, and what it paid", boards = "the fastest clears this week",
  trade = "what to buy, what to post and what's up, side by side",
  raid = "what to bring for your class, and what you still need", list = "what you still need to buy", bags = "one answer for everything you carry",
  auctions = "everything you have up, and who undercut it",
  money = "what you made today and this week, and how far your goal is", gold = "times what you're doing and says what it pays", ahday = "what you earned and spent at the auction house today", ledger = "gold in and out, day by day", goal = "how far you are from what you're saving for",
}
HB.SAYS = SAYS

-- ---------------------------------------------------------------- pictures
-- Each section's: a dungeon's loading screen, how far along it the best part is, and how far down.
local ART = { plan = { "Stratholme", 0.5, 0.4 }, crafting = { "Blackrock Depths", 0.22, 0.45 }, farm = { "Zul'Farrak", 0.6, 0.45 }, prices = { "Scarlet Monastery", 0.5, 0.35 },
  trade = { "The Deadmines", 0.42, 0.45 }, gold = { "Scholomance", 0.9, 0.45 }, settings = { "Gnomeregan", 0.2, 0.45 } }
-- The part of a picture that fills a space shape times as wide as it's high: left, right, top, bottom of it.
local function crop(file, shape, at, mid)
  local kind, top, bottom = IT.artBox(file)
  top = top + 0.025   -- (below the points of the logo's frame)
  local across, down = shape * (bottom - top) / kind, bottom - top
  if across > 0.9 then across, down = 0.9, 0.9 * kind / shape end
  local l, t = 0.05 + (at or 0.5) * (0.9 - across), top + (mid or 0.5) * (bottom - top - down)
  return l, l + across, t, t + down
end
-- Texture t over the box x, y, w, h of its frame, its corners moved in: ul, ll, ur, lr (upper left, lower left, upper right,
-- lower right). The picture stays as it is, only its outline changes. l, r, u, d: the part of the file the whole box would show.
local function cut(t, f, x, y, w, h, ul, ll, ur, lr, l, r, u, d)
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
  t:SetSize(w, h)
  local function at(px) return l + (r - l) * px / w end
  if t.SetVertexOffset then
    t:SetVertexOffset(1, ul, 0)
    t:SetVertexOffset(2, ll, 0)
    t:SetVertexOffset(3, -ur, 0)
    t:SetVertexOffset(4, -lr, 0)
    t:SetTexCoord(at(ul), u, at(ll), d, at(w - ur), u, at(w - lr), d)
  else t:SetTexCoord(l, r, u, d) end
end
HB.cut, HB.crop = cut, crop   -- (for tests)
local function fade(t, dir, key, a0, a1)   -- the window's own colour, from a0 (left, or bottom) to a1 (right, or top)
  UI.onTheme(function()
    local r, g, b = UI.rgb(key)
    if t.SetGradient and CreateColor then
      t:SetColorTexture(1, 1, 1, 1)
      t:SetGradient(dir, CreateColor(r, g, b, a0), CreateColor(r, g, b, a1))
    else t:SetColorTexture(r, g, b, (a0 + a1) / 2) end
  end)
end
-- ---------------------------------------------------------------- arrows of any height
-- An arrow button with a point as deep as it needs: pieces like UI.pill's (the body, its point, the notch for the one in front).
local function arrow(b, point)
  local fill, tip, notch = b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND")
  tip:SetTexture(UI.MEDIA .. "ButtonTip")
  notch:SetTexture(UI.MEDIA .. "ButtonNotch")
  tip:SetWidth(point)
  notch:SetWidth(point)
  local o = { joined = false }
  local function move(y)
    fill:SetPoint("TOPLEFT", o.joined and point or 0, y)
    fill:SetPoint("BOTTOMRIGHT", -point, y)
    tip:SetPoint("TOPRIGHT", 0, y)
    tip:SetPoint("BOTTOMRIGHT", 0, y)
    notch:SetPoint("TOPLEFT", 0, y)
    notch:SetPoint("BOTTOMLEFT", 0, y)
  end
  function o.join(on)
    o.joined = on
    notch:SetShown(on)
    if not UI.litTexture(fill, on and "ButtonMid" or "ButtonBody", 8, 8, 0, 8) then fill:SetColorTexture(1, 1, 1, 1) end
    o.color(o.key or "btn")
    move(0)
  end
  function o.color(key)
    o.key = key
    local r, g, bl = UI.rgb(key)
    for _, t in ipairs({ fill, tip, notch }) do t:SetVertexColor(r, g, bl, 1) end
  end
  function o.dark(on) if on then UI.darker(fill) UI.darker(tip) UI.darker(notch) else o.color(o.key or "btn") end end
  UI.dipAs(b, move, o.dark)
  UI.onTheme(function() o.color(o.key or "btn") end)
  return o
end
-- A small square button with one of the sections' icons.
function HB.iconButton(parent, media, onClick, says)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(24, 24)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetTexture(media:find("\\") and media or UI.MEDIA .. media)
  b.icon:SetSize(16, 16)
  b.icon:SetPoint("CENTER")
  b.on = false
  function b.paint(hot)
    if b.on then b.icon:SetVertexColor(UI.rgb("goldHi", 1)) elseif hot or media:find("\\") then b.icon:SetVertexColor(1, 1, 1, 1) else b.icon:SetVertexColor(UI.rgb("grey", 1)) end
  end
  b:SetScript("OnEnter", function() b.paint(true) end)
  b:SetScript("OnLeave", function() b.paint(false) end)
  b:SetScript("OnClick", function() UI.click() onClick() end)
  UI.onTheme(function() b.paint(false) end)
  HB.says(b, says)
  return b
end

-- ---------------------------------------------------------------- what's under the mouse, in words
function HB.hint(words)
  local f = HB.window()
  if not f then return end
  setText(f.hint, words or "")
  f.hint:SetShown(words ~= nil)
  f.yours:SetShown(words == nil)
end
function HB.says(b, words)   -- words: the text, or what gives it
  b:HookScript("OnEnter", function() HB.hint(type(words) == "function" and words() or words) end)
  b:HookScript("OnLeave", function() HB.hint() end)
  b:HookScript("OnHide", function() if HB.window() and HB.window().hint:IsShown() then HB.hint() end end)
end
local function pageSays(key, own) return own or pages[key].label .. ": " .. (SAYS[key] or "") .. "." end   -- (own: a pick that says it itself)
-- For the search: every page you can go to, with the names it had before.
local OLD = { home = "home today's best", crafts = "best crafts", yours = "your crafts mooncloth transmute", where = "best routes dungeons gathering", routes = "farm routes herbs ore gathering",
  here = "zone", nodes = "found spots", dungeons = "best dungeons", farms = "alone", boards = "records", flips = "flips deals", moves = "price moves moving today", watch = "price alerts",
  trade = "buy sell side by side", bags = "to sell", list = "to buy", auctions = "up now undercut", de = "dust shards enchanting", raid = "raid consumables", money = "gold today week", goal = "saving" }
local NAMED = { trade = "Buy & sell", money = "Gold", runs = "Dungeon runs" }   -- (a tab's own word says too little by itself)
function HB.searchPages()
  local out = {}
  for key, s in pairs(pages) do
    if OLD[key] and HB.usable(key) and (key ~= "goal" or not s.show or s.show()) then
      out[#out + 1] = { key = key, name = NAMED[key] or s.label, section = SECTION[s.section][1], old = OLD[key], go = function() HB.open(key) end }
    end
  end
  for _, key in ipairs({ "level", "crates", "runs", "requests" }) do
    if pages[key] and HB.usable(key) then out[#out + 1] = { key = key, name = pages[key].label, section = SECTION[pages[key].section][1], go = function() HB.open(key) end } end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end
-- What a section is for, and what the number beside its name counts.
local SECTIONSAYS = { crafting = "what to make, what's off cooldown, and the cheapest way up", farm = "where to go for gold, out in the world or in a dungeon",
  prices = "what's cheap right now, and what every item goes for", trade = "your shopping list, your bags and your auctions, side by side" }
local function sectionSays(key)
  local t, f = HB.tabsOf(key), HB.window()
  local more = ""
  if key == "trade" and f and (f.under or 0) > 0 then more = " " .. plural(f.under, "auction", "auctions") .. " undercut."
  elseif key == "trade" and f and (f.todo or 0) > 0 then more = " " .. plural(f.todo, "thing", "things") .. " still to buy."
  elseif key == "crafting" and f and (f.asks or 0) > 0 then more = " " .. plural(f.asks, "player wants", "players want") .. " something made." end
  return SECTION[key][1] .. ": " .. (SECTIONSAYS[key] or SAYS[t[1] and t[1].key or ""] or "") .. "." .. more
end
HB.pageSays, HB.sectionSays = pageSays, sectionSays

-- ---------------------------------------------------------------- the picture behind the top of a page
-- Its section's, or the dungeon or zone of the row that's on top; dark where the words are, gone by where the list starts.
function HB.buildBand(f)
  local b = CreateFrame("Frame", nil, f)
  b:SetPoint("TOPLEFT", 1, -TOP)
  b:SetPoint("TOPRIGHT", -1, -TOP)
  b:SetHeight(100)
  b.art = b:CreateTexture(nil, "BACKGROUND")
  b.art:SetAllPoints()
  b.left = b:CreateTexture(nil, "ARTWORK")
  b.left:SetPoint("TOPLEFT")
  b.left:SetPoint("BOTTOMLEFT")
  b.left:SetWidth(W * 0.7)
  fade(b.left, "HORIZONTAL", "navy", 0.94, 0)
  b.all = b:CreateTexture(nil, "ARTWORK")
  b.all:SetAllPoints()
  UI.onTheme(function() local r, g, bl = UI.rgb("navy") b.all:SetColorTexture(r, g, bl, 0.28) end)
  b.right = b:CreateTexture(nil, "ARTWORK")   -- (under a page's number, at the right)
  b.right:SetPoint("TOPRIGHT")
  b.right:SetPoint("BOTTOMRIGHT")
  b.right:SetWidth(W * 0.4)
  fade(b.right, "HORIZONTAL", "navy", 0, 0.66)
  b.low = b:CreateTexture(nil, "ARTWORK", nil, 1)
  b.low:SetPoint("BOTTOMLEFT")
  b.low:SetPoint("BOTTOMRIGHT")
  fade(b.low, "VERTICAL", "navy", 1, 0)
  b.high, b.key, b.zone, b.veil, b.clear = 0, false, false, false, false
  if HB.LOOK == "open" then   -- the picture runs on behind the page, and melts under the list
    b.veil, b.deep = b:CreateTexture(nil, "ARTWORK", nil, 2), b:CreateTexture(nil, "ARTWORK", nil, 2)
    fade(b.veil, "VERTICAL", "navy", 0.9, 0)
    UI.onTheme(function() local r, g, bl = UI.rgb("navy") b.deep:SetColorTexture(r, g, bl, 0.9) end)
  end
  f.band = b
end
local function bandHeight(spec)
  local top = spec.frame and spec.frame.top or 0
  local own = spec.frame and rawget(spec.frame, "bandHigh")
  if own then return own end
  return spec.hero and top + 12 or math.max(64, top + 44)
end
function HB.band(art, route)
  local f = HB.window()
  if not f then return end
  local b, key = f.band, HB.current()
  local spec = key and pages[key]
  if not spec or spec.section == "all" or spec.frame and rawget(spec.frame, "bare") then b:Hide() return end
  if spec.frame and not art and not route then art, route = rawget(spec.frame, "bandArt") or nil, rawget(spec.frame, "bandRoute") or nil end   -- (a page about one of them)
  local h = bandHeight(spec)
  if b.veil then
    local clear, all = h, 8 + HB.PH
    if b.clear ~= clear then
      b.clear = clear
      b.veil:SetPoint("TOPLEFT", 0, -math.max(0, clear - 74)) b.veil:SetPoint("TOPRIGHT", 0, -math.max(0, clear - 74)) b.veil:SetHeight(math.min(clear, 74) + 26)
      b.deep:SetPoint("TOPLEFT", 0, -clear - 26) b.deep:SetPoint("BOTTOMRIGHT")
    end
    h = all
  end
  if b.high ~= h then b.high = h b:SetHeight(h) b.low:SetHeight(b.veil and 90 or h * 0.62) end
  local a = ART[HB.tabOf(key).section]
  local map = not art and route or nil
  if map and HB.zoneArt then
    b.zone = b.zone or HB.zoneArt(b, 0, W - 2, nil, h, "BACKGROUND")
    map = b.zone(map.map, map, 1.2, 0, W - 2, h) and map or nil
  end
  if not map and b.zone then b.zone() end
  local file = not map and (art or a and IT.art(a[1])) or nil
  b.art:SetShown(file ~= nil)
  local is = (file or "") .. "|" .. h
  if file and b.key ~= is then
    b.art:SetTexture(file)
    b.art:SetTexCoord(crop(file, (W - 2) / h, 0.5, not art and a and a[3] or 0.42))
  end
  b.key = is
  b.right:SetShown(not spec.hero)
  b:SetShown(file ~= nil or map ~= nil)
end

-- ---------------------------------------------------------------- the strip
local NOTCH, GAP, SH = 10, 3, 30   -- a point's depth, the gap round it, the strip's height
local function stripButton(f, key)
  local b = CreateFrame("Button", nil, f)
  b:SetHeight(SH)
  b.key, b.hot = key, false
  b.shape = arrow(b, NOTCH)
  b.a, b.b = b:CreateTexture(nil, "BORDER"), b:CreateTexture(nil, "BORDER")   -- its picture: the upper and the lower half
  b.art = false
  b.name = text(b, 12)
  b.note = text(b, 12)
  for _, t in ipairs({ b.name, b.note }) do
    if t.SetShadowOffset then t:SetShadowOffset(1, -1) t:SetShadowColor(0, 0, 0, 0.9) end
  end
  b.note:SetPoint("LEFT", b.name, "RIGHT", 5, 0)
  setText(b.name, key == "all" and "All" or SECTION[key][1])
  b:SetScript("OnEnter", function(self) self.hot = true HB.paintStrip() end)
  b:SetScript("OnLeave", function(self) self.hot = false HB.paintStrip() end)
  b:SetScript("OnHide", function(self) self.hot = false end)
  b:SetScript("OnClick", function(self)
    UI.click()
    if HB.window().folded then HB.fold(false) end
    if self.key == "all" then HB.go("all") else HB.section(self.key) end
  end)
  HB.says(b, key == "all" and "Every section and every page, on one screen." or function() return sectionSays(key) end)
  return b
end
function HB.buildStrip(f)
  local s = CreateFrame("Frame", nil, f)
  s:SetPoint("TOPLEFT", 18, -HEAD - 1)
  s:SetSize(HB.PW, SH)
  f.strip, f.nav, f.sig = s, { all = stripButton(s, "all") }, ""
  for _, key in ipairs(FAN) do f.nav[key] = stripButton(s, key) end
end
local function face(b, w, joined)   -- the picture, cut to the button's own arrow
  local key = b.key
  local a = ART[key]
  local file = a and IT.art(a[1]) or nil
  b.a:SetShown(file ~= nil)
  b.b:SetShown(file ~= nil)
  if not file then return end
  local l, r, u, d = crop(file, w / SH, a[2], a[3])
  b.a:SetTexture(file)
  b.b:SetTexture(file)
  local n, mid = joined and NOTCH or 0, (u + d) / 2
  cut(b.a, b, 0, 0, w, SH / 2, 0, n, NOTCH, 0, l, r, u, mid)
  cut(b.b, b, 0, SH / 2, w, SH / 2, n, 0, 0, NOTCH, l, r, mid, d)
end
-- Which names there are (a part that's off leaves no hole) and how wide each is: the strip always fills its row.
function HB.layoutStrip()
  local f = HB.window()
  if not f then return end
  local room = f.folded and HB.PW - 60 or HB.PW
  local list, sum, sig = {}, 0, { room }
  for _, l in ipairs({ { "all" }, FAN }) do
    for _, key in ipairs(l) do
      local b = f.nav[key]
      if key == "all" or #HB.tabsOf(key) > 0 then
        b.need = b.name:GetStringWidth() + ((b.note:GetText() or "") ~= "" and b.note:GetStringWidth() + 5 or 0)
        list[#list + 1] = b
        sum = sum + b.need
        sig[#sig + 1] = key .. math.floor(b.need + 0.5)
      else b:Hide() end
    end
  end
  sig = table.concat(sig, " ")
  if sig == f.sig then HB.paintStrip() return end
  f.sig = sig
  local n = #list
  local pad = (room - sum - n * (2 * NOTCH) + NOTCH + (n - 1) * (NOTCH - GAP)) / n   -- (the first has no notch)
  local x = 0
  for i, b in ipairs(list) do
    local joined = i > 1
    local w = (joined and NOTCH or 0) + b.need + pad + NOTCH
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", x, 0)
    b:SetWidth(w)
    b.shape.join(joined)
    b.name:SetPoint("LEFT", (joined and NOTCH or 0) + pad / 2, 0)
    face(b, w, joined)
    b:Show()
    x = x + w - NOTCH + GAP
  end
  HB.paintStrip()
end
function HB.paintStrip()
  local f = HB.window()
  if not f then return end
  local cur = HB.current()
  local shown = f.folded and f.bar.what and f.bar.what.page or not f.folded and cur   -- (as a bar: the section of what it says)
  local on = shown and pages[shown] and HB.tabOf(shown).section
  for key, b in pairs(f.nav) do
    local picked = key == on
    b.shape.color(picked and "btnHot" or b.hot and "btnHot" or "btn")
    local a, v = picked and 0.7 or b.hot and 0.85 or 0.42, picked and 0.9 or 0.8   -- (the one you're on: its picture stands out, and its name still reads)
    b.a:SetVertexColor(v, v, v, a)
    b.b:SetVertexColor(v, v, v, a)
    if picked or b.hot then b.name:SetTextColor(1, 1, 1) else b.name:SetTextColor(UI.rgb("btnText")) end
  end
  f.gear.on = on == "settings"
  f.gear.paint(false)
  f.strip:SetShown(f.folded or cur ~= "all")
end
-- The small numbers beside two names: auctions undercut (else how many things are left to buy), and crafts asked for.
function HB.notes()
  local f = HB.window()
  if not f then return end
  local l = ns.MarginShop and ns.MarginShop.list and ns.MarginShop.list()
  local todo = 0
  for _, e in ipairs(l and l.buy or {}) do if ns.MarginShop.owned(e[1]) < e[2] then todo = todo + 1 end end
  local asks = ns.MarginRequests and ns.MarginRequests.on() and select(2, ns.MarginRequests.inbox()) or 0
  setText(f.nav.crafting.note, asks > 0 and tostring(asks) or "")
  local s = ns.MarginUndercut and ns.MarginUndercut.snapshot and ns.MarginUndercut.snapshot()
  local under = s and s.at and (s.under or 0) or 0
  setText(f.nav.trade.note, under > 0 and (RED .. under .. "|r") or todo > 0 and tostring(todo) or "")
  for _, key in ipairs({ "trade", "crafting" }) do f.nav[key].note:SetTextColor(UI.rgb("goldHi")) end
  f.todo, f.under, f.asks = todo, under, asks
  HB.layoutStrip()
end

-- ---------------------------------------------------------------- the fan
local K, FH, LY = 44, 478, 300   -- how far a panel leans, how high it is, where its pages start
local NY, VY = 228, 258           -- where its name is, and what it has for you
local LINE, MOST = 30, 5
-- What each section has for you now, in two or three words (nil: nothing to say).
local LIVE = {}
local lines, ready = {}, 0   -- what's ready for you, as of this redraw
function LIVE.plan() local total = ready return total > 0 and GREEN .. ns.MarginGold.coinsRound(total) .. " ready|r" or nil end
function LIVE.crafting()
  local mine = HB.yourCrafts and HB.yourCrafts() or {}
  local b = HB.best and HB.best()
  local c
  for _, x in ipairs(mine) do if not IT.alsoNeeds(x[9], 3) then c = x break end end   -- (no room for a footnote here: one you can buy everything for)
  c = c or b and b.craft
  return c and GREEN .. "+" .. ns.MarginGold.coinsRound(c[2]) .. " a craft|r" or nil
end
function LIVE.farm() local x = HB.topFarm and HB.topFarm() return x and GREEN .. ns.MarginGold.coinsRound(x) .. " an hour|r" or nil end
function LIVE.prices() local _, order = IT.moves() return #order > 0 and grey(plural(#order, "big move", "big moves")) or nil end
function LIVE.trade()   -- undercut first, then what's in your bags, then what's left to buy
  local f = HB.window()
  if (f.under or 0) > 0 then return RED .. f.under .. " undercut|r" end
  local A = ns.MarginUI.on("ah") and ns.MarginBags and ns.MarginBags.answers and ns.MarginBags.answers()
  if A and #A.sell > 0 then return GREEN .. ns.MarginGold.coinsRound(A.sell.total) .. " to post|r" end
  return grey((f.todo or 0) > 0 and f.todo .. " to buy" or "Nothing waiting")
end
function LIVE.gold()
  local t = ns.MarginLedger and ns.MarginUI.on("ledger") and (not ns.MarginLedger.on or ns.MarginLedger.on()) and ns.MarginLedger.totals(1)
  local up = t and t.total or 0   -- (the same number as the page's)
  if up ~= 0 then return ns.MarginLedger.signed(up) .. (up > 0 and GREEN or RED) .. " today|r" end
  return grey("Nothing yet today")
end
HB.LIVE = LIVE   -- (for tests)
local function live(key) local ok, t = pcall(LIVE[key]) return ok and t or "" end

local function word(parent, size)   -- a word that's a button, at the left of its own room
  local b = CreateFrame("Button", nil, parent)
  b.text = text(b, size)
  b.text:SetPoint("LEFT")
  if b.text.SetShadowOffset then b.text:SetShadowOffset(1, -1) b.text:SetShadowColor(0, 0, 0, 0.9) end
  b.go, b.words = false, false
  local function rest() b.text:SetTextColor(UI.rgb("btnText")) end
  b:SetScript("OnEnter", function() b.text:SetTextColor(UI.rgb("goldHi")) parent.lit(true) end)   -- (its picture stays lit under it)
  b:SetScript("OnLeave", function() rest() parent.lit(false) end)
  b:SetScript("OnHide", rest)
  b:SetScript("OnClick", function() UI.click() if b.go then b.go() end end)
  UI.press(b, b.text)
  HB.says(b, function() return b.words end)
  rest()
  return b
end
local function buildFan(p)
  p:ClearAllPoints()   -- (the whole window under the header, edge to edge)
  p:SetPoint("TOPLEFT", p:GetParent(), "TOPLEFT", -17, TOP + 8 - HEAD)
  p:SetSize(W - 2, FH)
  p.back = CreateFrame("Frame", nil, p)   -- the pictures
  p.back:SetAllPoints()
  p.seams = CreateFrame("Frame", nil, p)
  p.seams:SetAllPoints()
  p.seams:SetFrameLevel(p.back:GetFrameLevel() + 1)
  for _, z in ipairs({ { 0.16, 0.46, 0, 0.66 }, { 0.46, 1, 0.66, 1 } }) do   -- dark under the words: two soft steps down to the window's own colour
    local t = p.seams:CreateTexture(nil, "BACKGROUND")
    t:SetPoint("TOPLEFT", 0, -FH * z[1])
    t:SetPoint("TOPRIGHT", 0, -FH * z[1])
    t:SetHeight(FH * (z[2] - z[1]))
    fade(t, "VERTICAL", "navy", z[4], z[3])
  end
  p.panels, p.lines, p.sig = {}, {}, ""
  for i, key in ipairs(FAN) do
    local b = CreateFrame("Button", nil, p)
    b:SetFrameLevel(p.back:GetFrameLevel() + 2)
    b.key = key
    b.art = p.back:CreateTexture(nil, "BORDER")
    b.art:SetVertexColor(0.84, 0.84, 0.84)
    b.lit = function(on) local v = on and 1 or 0.84 b.art:SetVertexColor(v, v, v) end
    b:SetScript("OnEnter", function() b.lit(true) end)
    b:SetScript("OnLeave", function() b.lit(false) end)
    b:SetScript("OnHide", function() b.lit(false) end)
    b:SetScript("OnClick", function() UI.click() HB.section(key) end)
    HB.says(b, function() return sectionSays(key) end)
    b.name = word(b, 21)
    b.name:SetHeight(28)
    b.name.go = function() HB.section(key) end
    b.now = text(b, 13)
    b.pages = {}
    for j = 1, MOST do b.pages[j] = word(b, 13) b.pages[j]:SetHeight(LINE - 3) end
    p.panels[i] = b
    p.lines[i] = p.seams.CreateLine and p.seams:CreateLine(nil, "ARTWORK") or false
    if p.lines[i] then
      p.lines[i]:SetTexture(UI.MEDIA .. "Seam")
      p.lines[i]:SetThickness(6)
      UI.onTheme(function() p.lines[i]:SetVertexColor(UI.rgb("navy", 1)) end)
    end
  end
end
local function layoutFan(p)
  local on, sig = {}, {}
  for _, b in ipairs(p.panels) do
    b:SetShown(#HB.tabsOf(b.key) > 0)
    b.art:SetShown(false)
    if b:IsShown() then on[#on + 1] = b sig[#sig + 1] = b.key end
  end
  sig = table.concat(sig, " ")
  local n = #on
  local w = (W - 2 + (n - 1) * (K - GAP)) / n
  for i, b in ipairs(on) do   -- (the files a dungeon's picture is in can come late: looked at every time)
    local a = ART[b.key]
    local file = a and IT.art(a[1])
    b.art:SetShown(file ~= nil)
    b.x, b.w, b.first = (i - 1) * (w - K + GAP), w, i == 1
    if file then
      b.art:SetTexture(file)
      cut(b.art, p.back, b.x, 0, w, FH, i > 1 and K or 0, 0, 0, i < n and K or 0, crop(file, w / FH, a[2], a[3]))
    end
  end
  for i, l in ipairs(p.lines) do
    if l then
      local b = on[i + 1]
      l:SetShown(b ~= nil)
      if b then
        l:SetStartPoint("TOPLEFT", p.seams, b.x + K - GAP / 2, 0)
        l:SetEndPoint("TOPLEFT", p.seams, b.x - GAP / 2, -FH)
      end
    end
  end
  if sig == p.sig then return end
  p.sig = sig
  for i, b in ipairs(on) do
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", b.x + (i > 1 and K / 2 or 0), 0)
    b:SetSize(w - (i > 1 and K / 2 or 0) - (i < n and K / 2 or 0), FH)
  end
end
local function put(b, w, x, y, h)   -- a word at x of the fan, its middle at y; the panel's own left edge leans
  w:ClearAllPoints()
  w:SetPoint("LEFT", b, "TOPLEFT", x - (b.first and 0 or K / 2), -y)
  w:SetWidth(h)
end
local function refreshFan(p)
  HB.notes()
  lines, ready = {}, 0
  if HB.nextLines and ns.MarginHome.nextOn() then lines, ready = HB.nextLines() end
  layoutFan(p)
  for _, b in ipairs(p.panels) do
    if b:IsShown() then
      local function at(y) return b.first and 17 or 13 + K * (1 - y / FH) end
      local room = b.w - K - 16
      setText(b.name.text, SECTION[b.key][1])
      b.name.words = sectionSays(b.key)
      put(b, b.name, at(NY), NY, room)
      b.now:ClearAllPoints()
      b.now:SetPoint("LEFT", b, "TOPLEFT", at(VY) - (b.first and 0 or K / 2), -VY)
      setText(b.now, live(b.key))
      local rows = {}
      if b.key == "plan" then   -- what's ready for you, each straight to where you do it
        for _, l in ipairs(lines) do
          if #rows < 4 then rows[#rows + 1] = { l.short or l.name, l.go or function() HB.go("home") end, l.name .. "." } end
        end
        if #rows == 0 then rows[1] = { "What pays now", function() HB.go("home") end, pageSays("home") } end
      else
        local t = HB.tabsOf(b.key)
        for _, x in ipairs(#t > 1 and t or {}) do rows[#rows + 1] = { x.label, function() HB.go(x.key) end, pageSays(x.key) } end
        if #rows == 0 and t[1] then rows[1] = { t[1].label, function() HB.go(t[1].key) end, pageSays(t[1].key) } end
      end
      for j, l in ipairs(b.pages) do
        local r = rows[j]
        l:SetShown(r ~= nil)
        if r then
          local y = LY + (j - 1) * LINE
          l.go, l.words = r[2], r[3]
          l.text:SetPoint("RIGHT")
          setText(l.text, r[1])
          put(b, l, at(y), y, room)
        end
      end
    end
  end
end
HB.add("all", { key = "all", hidden = true, label = "All", build = buildFan, refresh = refreshFan })

-- ---------------------------------------------------------------- the bar
-- The window folded up: its first line is the row that was on top of your page (or what pays most), then every name. A name
-- unfolds it on that section, in the same spot. It stays up until its x, also after a /reload; Esc leaves it alone.
local BARH = TOP + 2
local barAt, moved = nil, false   -- where the bar was before it unfolded, and whether the window was dragged since
function HB.pin()   -- by its top left corner, so folding never moves the line you're looking at
  local f = HB.window()
  local l, t = f and f.GetLeft and f:GetLeft(), f and f.GetTop and f:GetTop()
  if not (type(l) == "number" and type(t) == "number") then return end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
  return l, t
end
function HB.moved() moved = true end
function HB.buildBar(f)
  local b = CreateFrame("Frame", nil, f)
  b:SetPoint("TOPLEFT", 1, -1)
  b:SetPoint("TOPRIGHT", -1, -1)
  b:SetHeight(HEAD)
  b:SetFrameLevel(f:GetFrameLevel() + 1)
  f.bar = b
  b.art = b:CreateTexture(nil, "BACKGROUND")
  b.art:SetAllPoints()
  b.art:SetVertexColor(0.8, 0.8, 0.8)
  for _, z in ipairs({ { "LEFT", 0.42, 1, 0.25 }, { "RIGHT", 0.58, 0.25, 0.92 } }) do
    local t = b:CreateTexture(nil, "BORDER")
    t:SetPoint("TOP" .. z[1])
    t:SetPoint("BOTTOM" .. z[1])
    t:SetWidth((W - 2) * z[2])
    fade(t, "HORIZONTAL", "navy", z[3], z[4])
  end
  b.key = false
  b.name = text(b, 15, "white")
  b.name:SetPoint("TOPLEFT", 49, -7)
  b.line = text(b, 11)
  b.line:SetPoint("TOPLEFT", 49, -26)
  b.unfold = HB.link(b, "Unfold", function() HB.fold(false) end)
  b.unfold:SetPoint("RIGHT", -40, 0)
  b.go = HB.link(b, "Open it", function() if b.what and b.what.go then HB.fold(false) b.what.go() end end)
  b.go.word = "Open it"
  UI.before(b.go, b.unfold)
  b.unit = text(b, 12)
  b.unit:SetPoint("RIGHT", b.go, "LEFT", -14, -1)
  b.value = text(b, 17, nil, "RIGHT")
  b.value:SetPoint("RIGHT", b.unit, "LEFT", -6, 1)
  b.gear = HB.iconButton(b, "NavSettings", function() HB.fold(false) HB.go("settings") end, "")
  b.gear:SetPoint("RIGHT", f, "TOPRIGHT", -14, -HEAD - 1 - SH / 2)
  b.find = HB.iconButton(b, "Interface\\Common\\UI-Searchbox-Icon", function() HB.find("") end, "")
  b.find:SetPoint("RIGHT", b.gear, "LEFT", -2, 0)
  b.what = false
  b:Hide()
end
function HB.drawBar()
  local f = HB.window()
  local b = f.bar
  local w = HB.picked or HB.answer and HB.answer() or nil
  b.what = w or false
  HB.paintStrip()
  setText(b.name, w and w.name or "Margin Tools")
  setText(b.value, w and w.value or "")
  setText(b.unit, w and w.unit or "")
  b.go:SetShown(w ~= nil and w.go ~= nil)
  b.unit:ClearAllPoints()
  b.unit:SetPoint("RIGHT", b.go:IsShown() and b.go or b.unfold, "LEFT", -14, -1)
  local open = w and w.open or "Open it"
  if b.go.word ~= open then b.go.word = open b.go:SetLabel(open) UI.fit(b.go, b.go.text, 24, 34) end
  setText(b.line, w and HB.firstFit(W - 330 - b.unit:GetStringWidth(), w.line or "", "") or grey("Pick your auction house and what pays most shows here."))
  local sec = w and w.page and pages[w.page] and pages[w.page].section or "plan"
  local file = w and w.art or ART[sec] and IT.art(ART[sec][1]) or ART.plan and IT.art(ART.plan[1])
  b.art:SetShown(file ~= nil)
  if file and b.key ~= file then
    b.key = file
    b.art:SetTexture(file)
    b.art:SetTexCoord(crop(file, (W - 2) / HEAD, 0.5, 0.45))
  end
end
local function dress(on)   -- what shows as a bar and what as a window
  local f = HB.window()
  f.folded = on
  f.head:SetShown(not on)
  f.low:SetShown(not on)
  f.main:SetShown(not on)
  f.bar:SetShown(on)
  if f.grip then f.grip:SetShown(not on) end
  f:SetFrameStrata(on and "MEDIUM" or "FULLSCREEN")
  UI.escape(f, not on)
  ns.MarginController.rest(f, on)
  if on then f.band:Hide() if UI.homeClosed then UI.homeClosed() end else HB.band() end
  HB.layoutStrip()
end
local FULL
function HB.fold(on, quick)
  local f = HB.window()
  on = on and true or false
  if not f or f.folded == on then return end
  FULL = FULL or f:GetHeight()
  local d = gdb()
  if d then d.hubFold, d.barUp = on or nil, on and f:IsShown() or nil end
  local l, t = HB.pin()
  if on and barAt and not moved then   -- back to where the bar was (near the bottom of the screen the window had to move up)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", barAt[1], barAt[2])
  elseif not on then barAt = l and { l, t } or nil end
  moved = false
  dress(on)
  local to = on and BARH or FULL
  if quick or not f:IsShown() then f:SetHeight(to)
  else
    UI.tween("hubfold", f:GetHeight(), to, 0.16, function(v) f:SetHeight(v) end)
  end
  if f:IsShown() then HB.refresh(not on) end
end
function HB.showBar()
  local f = HB.window()
  if not f then return end
  HB.fold(true, true)
  local d = gdb()
  if d then d.hubFold, d.barUp = true, true end
  f:Show()
end
