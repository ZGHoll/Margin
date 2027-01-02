-- Margin Tools: how you get around the window (Zach's pick, 01/01/2027: "Fan with Bar").
--  * It opens on the fan: a slanted picture for each section with its name, the best thing in it right now and every page in it, and
--    what's ready for you along the bottom (MarginHubPlan.lua; it was a section of its own, Plan, at first).
--  * Inside a page the fan is a strip along the top: every section's name, always in the same place, each on its own picture.
--  * Fold up makes the window a bar that can stay on screen while you play: the row you had on top of your page, and the names.
--  * What's under the mouse is said in plain words at the bottom of the window.
-- The pictures are the game's own loading screens and maps, cut to shape by moving their corners: no files of ours.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT, UI = ns.MarginHub, ns.MarginItems, ns.MarginUI
local S, coins, text, setText = HB.S, HB.coins, HB.text, UI.setText
local W, HEAD, TOP = HB.W, HB.HEAD, HB.TOP
local pages, SECTION = HB.pages, HB.SECTION
local FAN = { "crafting", "gathering", "dungeons", "raid", "prices", "trade", "gold" }
local GREEN, RED = "|cff6bd978", "|cffff9d97"   -- (on pictures: a lighter red than elsewhere)
local function soft(t) return HB.S("soft") .. t .. "|r" end
UI.onTheme(function(s) GREEN = s.green or GREEN end)
local function grey(t) return S("grey") .. t .. "|r" end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- What each page is for, in a few plain words (shown while the mouse is on its name).
local SAYS = {
  crafts = "what sells for more than its materials cost", yours = "cooldowns on all your characters, and what's waiting to be made",
  requests = "players who want something you can make", level = "the cheapest way to raise a profession", crates = "the cheapest way to fill each Waylaid Crate",
  where = "what each dungeon pays an hour, with a group and alone, best first",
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
local ART = { crafting = { "Blackrock Depths", 0.22, 0.45 }, gathering = { "Maraudon", 0.5, 0.45 }, dungeons = { "Zul'Farrak", 0.6, 0.45 }, raid = { "Blackrock Spire", 0.72, 0.42 }, prices = { "Scarlet Monastery", 0.5, 0.35 },
  trade = { "The Deadmines", 0.42, 0.45 }, gold = { "Scholomance", 0.9, 0.45 }, settings = { "Gnomeregan", 0.2, 0.45 } }
function HB.sectionArt(key) local a = ART[key] return a and IT.art(a[1]) or nil end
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
  if t.SetVertexOffset then
    local s = (r - l) / w
    t:SetVertexOffset(1, ul, 0)
    t:SetVertexOffset(2, ll, 0)
    t:SetVertexOffset(3, -ur, 0)
    t:SetVertexOffset(4, -lr, 0)
    t:SetTexCoord(l + s * ul, u, l + s * ll, d, r - s * ur, u, r - s * lr, d)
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
HB.arrow = arrow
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
local fits, known, leaving = {}, 0, false   -- (words measured before; the mouse left something and isn't on the next yet)
local function wipe()
  if not leaving then return end
  leaving = false
  local f = HB.window()
  setText(f.hint, "")
  f.hint:Hide()
  f.yours:Show()
end
function HB.hint(words)
  local f = HB.window()
  if not f then return end
  if words == nil then   -- (a frame later: from one thing straight onto the next, only its words change)
    if not leaving then leaving = true C_Timer.After(0, wipe) end
    return
  end
  leaving = false
  local t = fits[words]
  if not t then
    if known > 200 then fits, known = {}, 0 end
    t = HB.firstFit(HB.SAYROOM, words, words:match("^.-%.%f[%s]") or words)   -- (too long: its first sentence)
    fits[words], known = t, known + 1
  end
  setText(f.hint, t)
  f.hint:Show()
  f.yours:Hide()
end
function HB.says(b, words)   -- words: the text, or what gives it
  b:HookScript("OnEnter", function() HB.hint(type(words) == "function" and words() or words) end)
  b:HookScript("OnLeave", function() HB.hint() end)
  b:HookScript("OnHide", function() if HB.window() and HB.window().hint:IsShown() then HB.hint() end end)
end
local function pageSays(key, own) return own or pages[key].label .. ": " .. (SAYS[key] or "") .. "." end   -- (own: a pick that says it itself)
-- For the search: every page you can go to, with the names it had before.
local OLD = { all = "home plan today's best pays most ready for you", crafts = "best crafts", yours = "your crafts mooncloth transmute", where = "best dungeons farm gold", routes = "farm routes herbs ore gathering",
  here = "zone", nodes = "found spots", dungeons = "best dungeons", farms = "solo farms alone", boards = "records", flips = "flips deals", moves = "price moves moving today", watch = "price alerts",
  trade = "buy sell side by side", bags = "to sell", list = "to buy", auctions = "up now undercut", de = "dust shards enchanting", raid = "raid consumables", money = "gold today week", goal = "saving" }
local NAMED = { all = "Everything at a glance", where = "Best gold in dungeons", trade = "Buy & sell", money = "Gold", runs = "Dungeon runs", dungeons = "Dungeons with a group", farms = "Farming a dungeon alone", raid = "Raid supplies" }   -- (a tab's own word says too little by itself)
function HB.searchPages()
  local out = {}
  for key, s in pairs(pages) do
    if OLD[key] and HB.usable(key) and (key ~= "goal" or not s.show or s.show()) then
      out[#out + 1] = { key = key, name = NAMED[key] or s.label, section = (SECTION[s.section] or { "All" })[1], old = OLD[key], go = function() HB.open(key) end }
    end
  end
  for _, key in ipairs({ "level", "crates", "runs", "requests" }) do
    if pages[key] and HB.usable(key) then out[#out + 1] = { key = key, name = pages[key].label, section = SECTION[pages[key].section][1], go = function() HB.open(key) end } end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end
-- What a section is for, and what the number beside its name counts.
local SECTIONSAYS = { crafting = "what to make, what's off cooldown, and the cheapest way up", gathering = "loops for herbs and ore, and what there is where you are", dungeons = "what pays the most, with a group or alone", raid = "what to bring for your class, and what you still need",
  prices = "what's cheap right now, and what every item goes for", trade = "your shopping list, your bags and your auctions, side by side" }
local best   -- (what its number is of: below, with the numbers)
local function sectionSays(key)
  local x = HB.current() == "all" and best(key)
  if x then return x end
  local t, f = HB.tabsOf(key), HB.window()
  local more = ""
  if key == "trade" and f and (f.under or 0) > 0 then more = " " .. plural(f.under, "auction", "auctions") .. " undercut."
  elseif key == "trade" and f and (f.todo or 0) > 0 then more = " " .. plural(f.todo, "thing", "things") .. " still to buy."
  elseif key == "crafting" and f and (f.asks or 0) > 0 then more = " " .. plural(f.asks, "player wants", "players want") .. " something made." end
  return SECTION[key][1] .. ": " .. (SECTIONSAYS[key] or SAYS[t[1] and t[1].key or ""] or "") .. "." .. more
end
HB.pageSays, HB.sectionSays = pageSays, sectionSays

-- ---------------------------------------------------------------- the picture behind a page
-- Its section's, or the dungeon or zone of the row that's on top, behind the whole page: clear at the top right, dark where the
-- words are and under the list (Zach, 01/01/2027, "polished"). A page that's one big answer (spec.whole) leaves more of it to see.
-- Another picture fades in over the one before.
local BAND = 8 + HB.PH
local function flat(t, a) UI.onTheme(function() local r, g, b = UI.rgb("navy") t:SetColorTexture(r, g, b, a) end) end
function HB.buildBand(f)
  local b = CreateFrame("Frame", nil, f)
  b:SetPoint("TOPLEFT", 1, -TOP)
  b:SetPoint("TOPRIGHT", -1, -TOP)
  b:SetHeight(BAND)
  local level = f:GetFrameLevel()
  b.pics = {}
  for i = 1, 2 do
    local p = CreateFrame("Frame", nil, b)
    p:SetAllPoints()
    p:SetFrameLevel(level + i)
    p.art = p:CreateTexture(nil, "BACKGROUND")
    p.art:SetAllPoints()
    p.zone = HB.zoneArt and HB.zoneArt(p, 0, W - 2, nil, BAND, "BACKGROUND") or false
    p:Hide()
    b.pics[i] = p
  end
  local s = CreateFrame("Frame", nil, b)   -- the dark over it
  s:SetAllPoints()
  s:SetFrameLevel(level + 3)
  local function side(parent, x, w, a0, a1)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetPoint("TOPLEFT", x, 0)
    t:SetPoint("BOTTOMLEFT", x, 0)
    t:SetWidth(w)
    fade(t, "HORIZONTAL", "navy", a0, a1)
    return t
  end
  b.list = CreateFrame("Frame", nil, s)
  b.list:SetAllPoints()
  side(b.list, 0, W * 0.7, 0.94, 0)
  local all = b.list:CreateTexture(nil, "ARTWORK")
  all:SetAllPoints()
  flat(all, 0.28)
  b.right = side(b.list, W * 0.6 - 2, W * 0.4, 0, 0.66)   -- (under a page's number, at the right)
  b.whole = CreateFrame("Frame", nil, s)
  b.whole:SetAllPoints()
  side(b.whole, 0, W * 0.34, 0.96, 0.74)
  side(b.whole, W * 0.34, W * 0.42, 0.74, 0.03)
  b.veil, b.deep, b.low = s:CreateTexture(nil, "ARTWORK", nil, 2), s:CreateTexture(nil, "ARTWORK", nil, 2), s:CreateTexture(nil, "ARTWORK", nil, 3)
  fade(b.veil, "VERTICAL", "navy", 0.9, 0)
  flat(b.deep, 0.9)
  b.deep:SetPoint("BOTTOMRIGHT")
  b.low:SetPoint("BOTTOMLEFT")
  b.low:SetPoint("BOTTOMRIGHT")
  b.low:SetHeight(90)
  fade(b.low, "VERTICAL", "navy", 1, 0)
  b.cur, b.key, b.at = 1, false, false
  f.band = b
end
local function dark(b, from, tall)   -- where it goes from see-through to dark
  local at = from .. " " .. tall
  if b.at == at then return end
  b.at = at
  b.veil:SetPoint("TOPLEFT", 0, -from)
  b.veil:SetPoint("TOPRIGHT", 0, -from)
  b.veil:SetHeight(tall)
  b.deep:SetPoint("TOPLEFT", 0, -from - tall)
end
function HB.band(art, route)
  local f = HB.window()
  if not f then return end
  local b, key = f.band, HB.current()
  local spec = key and pages[key]
  if not spec or spec.section == "all" or f.folded then b:Hide() return end
  local p = spec.frame
  if p and not art and not route then art, route = rawget(p, "bandArt") or nil, rawget(p, "bandRoute") or nil end   -- (a page about one of them)
  local whole = spec.whole or p and rawget(p, "bandWhole") or false
  b.list:SetShown(not whole)
  b.whole:SetShown(whole and true or false)
  b.right:SetShown(not spec.hero)
  if whole then dark(b, 150, 150)
  else   -- the list starts here
    local top = p and p.top or 0
    local clear = p and rawget(p, "bandHigh") or spec.hero and top + 12 or p and rawget(p, "headed") and top + 70 or math.max(64, top + 44)
    dark(b, math.max(0, clear - 74), math.min(clear, 74) + 26)
  end
  local was = b:IsShown()
  b:Show()
  local a = ART[HB.tabOf(key).section]
  local map = not art and route and "map " .. tostring(route.id or route.map) or nil
  if map and b.key == map then return end
  local other = b.cur == 1 and 2 or 1
  local pic = b.pics[other]
  if map then UI.land("band") end
  if not (map and pic.zone and pic.zone(route.map, route, 1.25)) then   -- (no map of it, or not there yet: asked again at the next redraw)
    map = nil
    local file = art or a and IT.art(a[1]) or nil
    local is = file and tostring(file) or "none"
    if b.key == is then return end
    UI.land("band")
    if pic.zone then pic.zone() end
    pic.art:SetShown(file ~= nil)
    if file then
      pic.art:SetTexture(file)
      pic.art:SetTexCoord(crop(file, (W - 2) / BAND, 0.5, not art and a and a[3] or 0.42))
    end
    b.key = is
  else
    pic.art:Hide()
    b.key = map
  end
  local old, level = b.pics[b.cur], f:GetFrameLevel()
  b.cur = other
  old:SetFrameLevel(level + 1)
  pic:SetFrameLevel(level + 2)
  pic:Show()
  UI.tween("band", was and f:IsShown() and not HB.cover and 0 or 1, 1, 0.24, function(v) pic:SetAlpha(v) end, function() old:Hide() end)
end

-- ---------------------------------------------------------------- the strip
local NOTCH, GAP, SH = 10, 3, 30   -- a point's depth, the gap round it, the strip's height
local function stripButton(f, key)
  local b = CreateFrame("Button", nil, f)
  b:SetHeight(SH)
  b.key, b.hot = key, false
  b.w, b.to, b.rest, b.fix, b.near = 0, 0, 0, 0, 0   -- how wide: now, where it's going, with no mouse on it, without any room round its name
  b.shape = arrow(b, NOTCH)
  b.a, b.b = b:CreateTexture(nil, "BORDER"), b:CreateTexture(nil, "BORDER")   -- its picture: the upper and the lower half
  b.art, b.tiles = false, false
  b.name = text(b, 13)
  b.note = text(b, 13)
  for _, t in ipairs({ b.name, b.note }) do
    if t.SetShadowOffset then t:SetShadowOffset(1, -1) t:SetShadowColor(0, 0, 0, 0.9) end
  end
  b.note:SetPoint("LEFT", b.name, "RIGHT", 5, 0)
  setText(b.name, key == "all" and "All" or SECTION[key][1])
  b:SetScript("OnEnter", function(self) self.hot = true HB.paintStrip() HB.aimStrip(self) end)
  b:SetScript("OnLeave", function(self)
    self.hot = false
    HB.paintStrip()
    C_Timer.After(0.05, function() if HB.window().wide == self and not self.hot then HB.aimStrip() end end)   -- (straight onto the next one: that one takes over)
  end)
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
  f.strip, f.nav, f.sig, f.addedAt, f.gold, f.grow = s, { all = stripButton(s, "all") }, "", false, false, false
  f.row, f.wide = {}, false   -- the ones that show, left to right, and the one the mouse made wider
  s:SetScript("OnHide", function() HB.restStrip() end)
  for _, key in ipairs(FAN) do f.nav[key] = stripButton(s, key) end
end
-- All's picture: the whole world's map (Zach, 01/01/2027: "it doesn't look good with our icon behind it. Use the world map."), from
-- the game's own files. It comes in squares of 256, 4 by 3: the first two rows meet in the middle of the arrow, so each square is
-- cut like half a picture, and both continents fit in.
local WORLD = 947
local function world(b, w)
  if b.tiles == false then
    local files = C_Map and C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(WORLD, 1)
    b.tiles = {}
    if type(files) ~= "table" or #files < 8 then return end
    local mask = b.CreateMaskTexture and b:CreateMaskTexture() or nil   -- (the arrow's round corners at its left)
    if mask and mask.SetTexture then
      mask:SetTexture(UI.MEDIA .. "ButtonBody", "CLAMP", "CLAMP")
      mask:SetPoint("TOPLEFT")
      mask:SetSize(SH, SH)
    end
    for n = 1, 8 do
      local t = b:CreateTexture(nil, "BORDER")
      t:SetTexture(files[n])
      if mask and t.AddMaskTexture then t:AddMaskTexture(mask) end
      b.tiles[n] = t
    end
  end
  if not b.tiles[1] then return end
  local across = math.max(860, math.min(930, 290 * w / SH)) * (1 - 0.1 * b.near)   -- (closer while the mouse is on it)
  local left, half = 500 - across / 2, across * SH / w / 2
  for c = 0, 3 do
    local from, to = math.max(left, c * 256), math.min(left + across, (c + 1) * 256)
    local x, wide, l, r, point = (from - left) / across * w, (to - from) / across * w, from / 256 - c, to / 256 - c, c == 3 and NOTCH or 0
    cut(b.tiles[c + 1], b, x, 0, wide, SH / 2, 0, 0, point, 0, l, r, 1 - half / 256, 1)
    cut(b.tiles[c + 5], b, x, SH / 2, wide, SH / 2, 0, 0, 0, point, l, r, 0, half / 256)
  end
end
local function face(b, w, joined)   -- the picture, cut to the button's own arrow
  if b.key == "all" then return world(b, w) end
  local a = ART[b.key]
  local file = a and IT.art(a[1]) or nil
  b.a:SetShown(file ~= nil)
  b.b:SetShown(file ~= nil)
  if not file then return end
  local l, r, u, d = crop(file, w / SH, a[2], a[3])
  local zx, zy = (r - l) * 0.06 * b.near, (d - u) * 0.06 * b.near   -- (closer while the mouse is on it)
  l, r, u, d = l + zx, r - zx, u + zy, d - zy
  b.a:SetTexture(file)
  b.b:SetTexture(file)
  local n, mid = joined and NOTCH or 0, (u + d) / 2
  cut(b.a, b, 0, 0, w, SH / 2, 0, n, NOTCH, 0, l, r, u, mid)
  cut(b.b, b, 0, SH / 2, w, SH / 2, n, 0, 0, NOTCH, l, r, mid, d)
end
-- The one under the mouse grows and the others make room, as on the opening screen (Zach, 01/01/2027: "Is it possible to do
-- that here too?"): each gives up at most this much of the room round its name.
local STRETCH, GIVE = 60, 0.55
local function drawStrip(f)   -- as they stand right now
  local x = 0
  for i, b in ipairs(f.row) do
    local joined = i > 1
    b:SetPoint("TOPLEFT", x, 0)
    b:SetWidth(b.w)
    b.name:SetPoint("LEFT", (joined and NOTCH or 0) + (b.w - b.fix) / 2, 0)
    face(b, b.w, joined)
    x = x + b.w - NOTCH + GAP
  end
end
local function stripGoals(f)
  local spare = 0
  for _, b in ipairs(f.row) do if b ~= f.wide then spare = spare + math.max(0, b.rest - b.fix) * GIVE end end
  local more = f.wide and math.min(STRETCH, spare) or 0
  for _, b in ipairs(f.row) do b.to = b == f.wide and b.rest + more or b.rest - (spare > 0 and more * math.max(0, b.rest - b.fix) * GIVE / spare or 0) end
end
function HB.aimStrip(b)
  local f = HB.window()
  b = UI.motion() and b or false
  if f.wide == b then return end
  f.wide = b
  stripGoals(f)
  for _, x in ipairs(f.row) do x.w0, x.near0 = x.w, x.near end
  UI.tween("strip", 0, 1, 0.2, function(k)
    for _, x in ipairs(f.row) do
      x.w = x.w0 + (x.to - x.w0) * k
      x.near = x.near0 + ((x == f.wide and 1 or 0) - x.near0) * k
    end
    drawStrip(f)
  end)
end
function HB.restStrip()   -- (hidden: the next time it shows, all as they were)
  local f = HB.window()
  if not f or not f.wide then return end
  UI.drop("strip")
  f.wide = false
  for _, b in ipairs(f.row) do b.w, b.to, b.near = b.rest, b.rest, 0 end
  drawStrip(f)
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
  UI.drop("strip")
  f.row = list
  if f.wide and not f.wide.hot then f.wide = false end
  for i, b in ipairs(list) do
    b.fix = (i > 1 and NOTCH or 0) + b.need + NOTCH
    b.rest = b.fix + pad
    b:ClearAllPoints()
    b.shape.join(i > 1)
    b:Show()
  end
  stripGoals(f)
  for _, b in ipairs(list) do b.w, b.near = b.to, b == f.wide and 1 or 0 end   -- (a number on one changed: as wide as they should be, at once)
  drawStrip(f)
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
    local a, v = (picked or b.hot) and 0.85 or 0.3, (picked or b.hot) and 0.95 or 0.8   -- (the one you're on is lit, the rest step back)
    b.a:SetVertexColor(v, v, v, a)
    b.b:SetVertexColor(v, v, v, a)
    for _, t in ipairs(b.tiles or {}) do t:SetVertexColor(v, v, v, a) end
    local r, g, c = UI.rgb("btnText")
    if picked or b.hot then b.name:SetTextColor(1, 1, 1, 1) else b.name:SetTextColor(r, g, c, 0.78) end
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
  local at = ns.MarginShop and ns.MarginShop.addedAt
  if at and at ~= f.addedAt then
    f.addedAt = at
    if GetTime() - at < 1 then HB.landed(todo > 0 and todo .. " to buy" or "You have it all") end
  end
end

-- ---------------------------------------------------------------- the fan
local K, FH, LY = 44, 478, 224   -- how far a panel leans, how high it is, where its pages start
local LOW = 410                  -- where the row along the bottom is
local NY, VY = 146, 176           -- where its name is, and what it has for you: with its pages a little under the middle between the header and the bottom row, because most have only one to three (they stood low, with "a lot of negative space above": Zach, 01/01/2027)
local WIDER, CLOSER = 90, 0.07   -- the one under the mouse: how much wider at the most, how much closer its picture comes
local function part(b)   -- the part of its picture a panel shows right now
  local a = ART[b.key]
  local l, r, u, d = crop(b.file, b.w / FH, a[2], a[3])
  local x, y = (r - l) * CLOSER * b.near / 2, (d - u) * CLOSER * b.near / 2
  return l + x, r - x, u + y, d - y
end
local LINE, MOST = 30, 5
-- What each section has for you now, in two or three words (nil: nothing to say).
local LIVE = {}
local function per(key, word, sign)
  return function() local x = HB.top(key) return x and x.num > 0 and GREEN .. (sign or "") .. ns.MarginGold.coinsRound(x.num) .. " " .. word .. "|r" or nil end
end
LIVE.crafting, LIVE.gathering, LIVE.dungeons = per("crafting", "a craft", "+"), per("gathering", "an hour"), per("dungeons", "an hour")
local flip = per("prices", "a flip", "+")
function LIVE.prices()
  local t = flip()
  if t then return t end
  local _, order = IT.moves()
  return #order > 0 and soft(plural(#order, "big move", "big moves")) or nil
end
function LIVE.raid()
  local n = ns.MarginHubRaid.missing()
  return n and (n > 0 and RED .. n .. " missing|r" or GREEN .. "All packed|r") or grey("By class")
end
function LIVE.trade()   -- undercut first, then what's in your bags, then what's left to buy
  local f = HB.window()
  if (f.under or 0) > 0 then return RED .. f.under .. " undercut|r" end
  local A = ns.MarginUI.on("ah") and ns.MarginBags and ns.MarginBags.answers and ns.MarginBags.answers()
  if A and #A.sell > 0 then return GREEN .. ns.MarginGold.coinsRound(A.sell.total) .. " to post|r" end
  return grey((f.todo or 0) > 0 and f.todo .. " to buy" or "All clear")
end
function LIVE.gold()
  local t = ns.MarginLedger and ns.MarginUI.on("ledger") and (not ns.MarginLedger.on or ns.MarginLedger.on()) and ns.MarginLedger.totals(1)
  local up = t and t.total or 0   -- (the same number as the page's)
  if up ~= 0 then return (up > 0 and GREEN .. "+" or RED .. "-") .. ns.MarginGold.coinsRound(math.abs(up)) .. " today|r" end
  return grey("Nothing yet today")
end
HB.LIVE = LIVE   -- (for tests)
local function live(key) local ok, t = pcall(LIVE[key]) return ok and t or "" end
-- What that number is of, said at the bottom while the mouse is on the section (under the number itself it was clutter: Zach, 01/01/2027).
function best(key)
  local name, line
  if key == "raid" then
    local n, spec = ns.MarginHubRaid.missing()
    if n then name, line = spec, "What you ticked for your raids, and what you still need of it." end
  else
    local x = HB.top(key)
    if x and x.num > 0 then name, line = x.name, x.line end
  end
  local now = name and live(key) or ""
  return now ~= "" and ((now .. ": " .. name):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. ". " .. (line or "")) or nil
end
-- ---------------------------------------------------------------- going in
-- A section opens out of its own slanted picture (Zach, 01/01/2027): it grows over the window, then the page comes through it.
-- The picture is the page's own one too, so nothing jumps. go: what opens the page, once it's covered.
function HB.grow(b, go)
  local f, a = HB.window(), ART[b.key]
  local file = a and IT.art(a[1])
  HB.settleGrow()
  if not (UI.motion() and file and b.file == file and f:IsShown()) then go() return end
  local g = f.grow
  if not g then
    g = CreateFrame("Frame", nil, f)
    g:SetPoint("TOPLEFT", 1, -HEAD)
    g:SetSize(W - 2, FH)
    g:SetFrameLevel(f:GetFrameLevel() + 30)
    g.art = g:CreateTexture(nil, "ARTWORK")
    g.art:SetVertexColor(0.9, 0.9, 0.9)
    f.grow = g
  end
  g.art:SetTexture(file)
  g:SetAlpha(1)
  g:Show()
  local x, w, ul, lr = b.x, b.w, b.first and 0 or K, b.last and 0 or K
  local l0, r0, u0, d0 = part(b)
  local l1, r1, u1, d1 = crop(file, (W - 2) / FH, 0.5, a[3])
  HB.growing = true
  UI.tween("grow", 0, 1, 0.18, function(k)
    local m, v = 1 - k, 1 - 0.1 * k   -- (as bright as the panel was under the mouse)
    g.art:SetVertexColor(v, v, v)
    cut(g.art, g, x * m, 0, w * m + (W - 2) * k, FH, ul * m, 0, 0, lr * m, l0 * m + l1 * k, r0 * m + r1 * k, u0 * m + u1 * k, d0 * m + d1 * k)
  end, function()
    HB.growing, HB.cover = false, true
    pcall(go)
    HB.cover = false
    UI.tween("grow", 1, 0, 0.2, function(v) g:SetAlpha(v) end, function() g:Hide() end)
  end)
end
function HB.settleGrow()   -- (you went somewhere else meanwhile, or closed the window)
  if not HB.growing then return end
  HB.growing = false
  UI.drop("grow")
  HB.window().grow:Hide()
end
-- What you put on the shopping list shows where it landed: Buy & sell turns gold for a second and says what's left to buy.
local landing = 0
function HB.landed(words)
  local f = HB.window()
  local b = f and f.nav.trade
  if not (b and b:IsShown() and f.strip:IsShown() and not f.folded) then return end
  local g = f.gold
  if not g then
    g = CreateFrame("Button", nil, f.strip)
    g:EnableMouse(false)
    g:SetFrameLevel(b:GetFrameLevel() + 3)
    g.shape = arrow(g, NOTCH)
    g.text = text(g, 13, "onGold", "CENTER")
    g.text:SetPoint("CENTER", 2, 0)
    f.gold = g
  end
  g:SetAllPoints(b)
  g.shape.join(b.shape.joined)
  g.shape.color("btnMain")
  setText(g.text, words)
  g:Show()
  landing = landing + 1
  local mine = landing
  if not UI.motion() then
    g:SetAlpha(1)
    C_Timer.After(1, function() if mine == landing then g:Hide() end end)
    return
  end
  UI.tween("landed", 0, 1, 1.1, function(e)
    local k = 1 - (1 - e) ^ (1 / 3)   -- (the time itself: in quickly, there for a moment, out)
    g:SetAlpha(k < 0.08 and k / 0.08 or k < 0.74 and 1 or math.max(0, 1 - (k - 0.74) / 0.26))
  end, function() g:Hide() end)
end

local function word(parent, size)   -- a word that's a button, at the left of its own room
  local b = CreateFrame("Button", nil, parent)
  b.text = text(b, size)
  b.text:SetPoint("LEFT")
  if b.text.SetShadowOffset then b.text:SetShadowOffset(1, -1) b.text:SetShadowColor(0, 0, 0, 0.9) end
  b.go, b.words, b.rest = false, false, "btnText"
  local function rest() b.text:SetTextColor(UI.rgb(b.rest)) end
  b:SetScript("OnEnter", function() b.text:SetTextColor(UI.rgb("goldHi")) parent.lit(true) end)   -- (its picture stays lit under it)
  b:SetScript("OnLeave", function() rest() parent.lit(false) end)
  b:SetScript("OnHide", rest)
  b:SetScript("OnClick", function() UI.click() if b.go then b.go() end end)
  UI.press(b, b.text)
  HB.says(b, function() return b.words end)
  rest()
  return b
end
-- The panel under the mouse grows and the others make room (Zach, 01/01/2027: "Enlarge the hovered panel?"), each only as far
-- as its own words leave it, so nothing gets cut. w: how wide a panel is now, to: where it's going; near: 1 = the one under the
-- mouse; back: 1 = one that made room; the three v's: how fast each is changing.
-- However fast the mouse crosses them it's one even move: where they're going changes, where they are and how fast they go never
-- jumps (each new panel used to start the move over: "a little bit of frame loss if you move too quickly"). A frame of it only
-- moves things: no words are measured, cut or set.
local SWIFT = 24   -- there in about a fifth of a second
local exp, floor, abs = math.exp, math.floor, math.abs
local function rooms(p)   -- what their words get is the least they'll ever have, so it never has to change on the way
  local all = 0
  for _, b in ipairs(p.on) do all = all + b.spare end
  for _, b in ipairs(p.on) do
    local least = p.w
    for _, c in ipairs(p.on) do
      local spare = all - c.spare
      if c ~= b and spare > 0 then least = math.min(least, p.w - math.min(WIDER, spare) * b.spare / spare) end
    end
    local w = floor(least) - K - 16 + b.more
    if b.room ~= w then
      b.room = w
      for _, x in ipairs(b.all) do x:SetWidth(w) end
    end
  end
end
local function spread(p)   -- every panel as it is right now: its picture, the line beside it, where its words stand
  local x, n, back, dot = 0, #p.on, p.back, p.dot
  for i = 1, n do
    local b = p.on[i]
    local w, l, r = b.w, i > 1 and K or 0, i < n and K or 0
    b.x = x
    if b.file then
      local art, v = b.art, p.over == b and not UI.motion() and 1 or 0.84 + 0.16 * b.near - 0.22 * b.back
      local a, z, u, d = part(b)
      local s = (z - a) / w
      art:SetVertexColor(v, v, v)
      art:SetPoint("TOPLEFT", back, "TOPLEFT", x, 0)
      art:SetWidth(w)
      art:SetTexCoord(a + s * l, u, a, d, z, u, z - s * r, d)
    end
    b:SetPoint("TOPLEFT", floor((x + l / 2) / dot + 0.5) * dot, 0)   -- (whole dots of the screen: its words step together)
    b:SetWidth(w - l / 2 - r / 2)
    local s = p.lines[i - 1]
    if s then
      s:SetStartPoint("TOPLEFT", p.seams, x + K - GAP / 2, 0)
      s:SetEndPoint("TOPLEFT", p.seams, x - GAP / 2, -FH)
    end
    x = x + w - K + GAP
  end
end
local function goals(p, near)   -- how wide each should be with the mouse on that one (false: on none)
  local spare = 0
  for _, b in ipairs(p.on) do if b ~= near then spare = spare + b.spare end end
  local more = near and math.min(WIDER, spare) or 0
  for _, b in ipairs(p.on) do b.to = b == near and p.w + more or p.w - (spare > 0 and more * b.spare / spare or 0) end
  p.near = near
end
local function ease(x, v, to, dt, e)   -- a spring that never swings past: where it is and how fast it goes after dt, whatever the frame rate
  local d = x - to
  local j = (v + SWIFT * d) * dt
  return to + (d + j) * e, (v - SWIFT * j) * e
end
local function stand(p)   -- where they're going, at once
  goals(p, UI.motion() and p.over or false)
  for _, b in ipairs(p.on) do
    b.w, b.near, b.back = b.to, b == p.near and 1 or 0, p.near and b ~= p.near and 1 or 0
    b.vw, b.vn, b.vb = 0, 0, 0
  end
  spread(p)
end
local function step(p, dt)   -- a frame further; true: they stand
  if p.over then p.away = 0 if p.near ~= p.over then goals(p, p.over) end
  else
    p.away = p.away + dt
    if p.near and p.away > 0.05 then goals(p, false) end   -- (onto one of its words: it stays)
  end
  local e, there = exp(-SWIFT * dt), p.over ~= false or not p.near
  for _, b in ipairs(p.on) do
    local n, k = b == p.near and 1 or 0, p.near and b ~= p.near and 1 or 0
    b.w, b.vw = ease(b.w, b.vw, b.to, dt, e)
    b.near, b.vn = ease(b.near, b.vn, n, dt, e)
    b.back, b.vb = ease(b.back, b.vb, k, dt, e)
    if abs(b.w - b.to) > 0.1 or abs(b.vw) > 2 or abs(b.near - n) > 0.004 or abs(b.back - k) > 0.004 then there = false end
  end
  if there then stand(p) return true end
  spread(p)
end
local function still(p)   -- as they stand with no mouse on them, at once
  UI.drop("fan")
  p.over = false
  stand(p)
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
  p.low = CreateFrame("Frame", nil, p)   -- what's ready for you, over the pictures
  p.low:SetPoint("TOPLEFT", 17, -LOW)
  p.low:SetSize(HB.PW, FH - LOW)
  p.low:SetFrameLevel(p.back:GetFrameLevel() + 6)
  HB.buildLow(p.low)
  p.dark = false
  for _, z in ipairs({ { 130, 0, 0.58 }, { 186, 0.58, 0.62 }, { FH - 316, 0.62, 1 } }) do   -- dark under the words: soft steps down to the window's own colour
    local t = p.seams:CreateTexture(nil, "BACKGROUND")
    if p.dark then t:SetPoint("TOPLEFT", p.dark, "BOTTOMLEFT") t:SetPoint("TOPRIGHT", p.dark, "BOTTOMRIGHT") else t:SetPoint("TOPLEFT") t:SetPoint("TOPRIGHT") end   -- (each starts where the one before ends: no line between them)
    p.dark = t
    t:SetHeight(z[1])
    fade(t, "VERTICAL", "navy", z[3], z[2])
  end
  p.panels, p.lines, p.sig, p.on, p.w, p.near, p.over, p.away, p.dot = {}, {}, "", {}, 0, false, false, 0, 1
  p.move = { step = function(dt) return step(p, dt) end, finish = function() stand(p) end }
  p.back:SetScript("OnHide", function() still(p) end)
  for i, key in ipairs(FAN) do
    local b = CreateFrame("Button", nil, p)
    b:SetFrameLevel(p.back:GetFrameLevel() + 2)
    b.key = key
    b.art = p.back:CreateTexture(nil, "BORDER")
    b.art:SetVertexColor(0.84, 0.84, 0.84)
    UI.free(b.art)
    b.lit = function(on)   -- the mouse came onto it or a word of it, or went
      if on then p.over = b elseif p.over == b then p.over = false end
      if not UI.motion() then local v = on and 1 or 0.84 b.art:SetVertexColor(v, v, v) return end
      UI.follow("fan", p.move)
    end
    b:SetScript("OnEnter", function() b.lit(true) end)
    b:SetScript("OnLeave", function() b.lit(false) end)
    local function open() HB.grow(b, function() HB.section(key) end) end
    b.x, b.w, b.to, b.near, b.back, b.spare, b.file, b.first, b.last = 0, 0, 0, 0, 0, 0, false, false, false
    b.vw, b.vn, b.vb, b.room, b.says, b.more = 0, 0, 0, false, false, 0
    b:SetHeight(FH)
    b.art:SetHeight(FH)
    b:SetScript("OnClick", function() UI.click() open() end)
    HB.says(b, function() return b.says end)   -- (worked out when the page is drawn, never while the mouse moves)
    b.name = word(b, 18)   -- (20 left "Dungeons" no room: the game draws letters a little wider than they measure here)
    b.name:SetHeight(28)
    b.name.go = open
    b.now = text(b, 13)
    if b.now.SetShadowOffset then b.now:SetShadowOffset(1, -1) b.now:SetShadowColor(0, 0, 0, 0.9) end
    b.pages = {}
    b.all = { b.name }
    for j = 1, MOST do b.pages[j] = word(b, 13) b.pages[j]:SetHeight(LINE - 3) b.all[#b.all + 1] = b.pages[j] end
    p.panels[i] = b
    p.lines[i] = p.seams.CreateLine and p.seams:CreateLine(nil, "ARTWORK") or false
    if p.lines[i] then
      p.lines[i]:SetTexture(UI.MEDIA .. "Seam")
      p.lines[i]:SetThickness(6)
      UI.free(p.lines[i])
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
  p.on, p.w = on, (W - 2 + (n - 1) * (K - GAP)) / math.max(1, n)
  for i, b in ipairs(on) do   -- (the files a dungeon's picture is in can come late: looked at every time)
    b.file = ART[b.key] and IT.art(ART[b.key][1]) or false
    b.first, b.last = i == 1, i == n
    b.more = i == n and floor(K * NY / FH) or 0   -- (its right edge is the window's: it doesn't lean away)
    b.art:SetShown(b.file ~= false)
    if b.file then b.art:SetTexture(b.file) end
    if b.art.SetVertexOffset then   -- (its corners: upper left and lower right)
      b.art:SetVertexOffset(1, i > 1 and K or 0, 0)
      b.art:SetVertexOffset(4, i < n and -K or 0, 0)
    end
  end
  p.dot = UI.dot(p)
  for i, l in ipairs(p.lines) do if l then l:SetShown(on[i + 1] ~= nil) end end
  if sig ~= p.sig then
    p.sig = sig
    for _, b in ipairs(on) do b:ClearAllPoints() b.art:ClearAllPoints() end
    still(p)
  else spread(p) end
end
local function put(b, w, x, y)   -- a word at x of its panel, its middle at y; the panel's own left edge leans
  w:ClearAllPoints()
  w:SetPoint("LEFT", b, "TOPLEFT", x - (b.first and 0 or K / 2), -y)
end
-- A section with one tab shows that tab's own pages instead.
local LISTS = { trade = { { "list", "Shopping list" }, { "bags", "Your bags" }, { "auctions", "Auctions" }, { "de", "Disenchant" } },
  gold = { { "money", "Today & week" }, { "ahday", "AH today" }, { "ledger", "Ledger" }, { "gold", "Gold per hour" } } }
local function drawFan(p)
  HB.notes()
  layoutFan(p)
  for _, b in ipairs(p.panels) do
    if b:IsShown() then
      local function at(y) return b.first and 17 or 13 + K * (1 - y / FH) end
      setText(b.name.text, SECTION[b.key][1])
      local widest = b.name.text:GetStringWidth()
      b.says = sectionSays(b.key)
      b.name.words = b.says
      put(b, b.name, at(NY), NY)
      b.now:ClearAllPoints()
      b.now:SetPoint("LEFT", b, "TOPLEFT", at(VY) - (b.first and 0 or K / 2), -VY)
      setText(b.now, live(b.key))
      widest = math.max(widest, b.now:GetStringWidth())
      local rows = {}
      local function into(k) return function() HB.grow(b, function() HB.go(k) end) end end
      for _, l in ipairs(LISTS[b.key] or {}) do if HB.usable(l[1]) then rows[#rows + 1] = { l[2], into(l[1]), pageSays(l[1]) } end end
      if #rows == 0 then for _, l in ipairs(HB.tabsOf(b.key)) do rows[#rows + 1] = { l.label, into(l.key), pageSays(l.key) } end end
      for j, l in ipairs(b.pages) do
        local r = rows[j]
        l:SetShown(r ~= nil)
        if r then
          local y = LY + (j - 1) * LINE
          l.go, l.words = r[2], r[3]
          l.text:SetPoint("RIGHT")
          setText(l.text, r[1])
          put(b, l, at(y), y)
          widest = math.max(widest, HB.wide(r[1], 13))
        end
      end
      b.spare = math.max(0, p.w - K - 16 + b.more - widest - 2)   -- (a word too long for it anyway: it gives nothing)
    end
  end
  p.low.draw()
  rooms(p)
  if p.near then goals(p, p.near) UI.follow("fan", p.move) end   -- (its words changed under the mouse)
end
HB.add("all", { key = "all", hidden = true, label = "All", build = buildFan, refresh = function(p) HB.oneDraw(drawFan, p) end, tick = function(p) p.low.tick() end })

-- ---------------------------------------------------------------- the bar
-- The window folded up: its first line is the row that was on top of your page (or what's ready for you, or pays most), then every name. A name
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
  b.line = text(b, 12)
  b.line:SetPoint("TOPLEFT", 49, -26)
  b.unfold = HB.link(b, "Unfold", function() HB.fold(false) end)
  b.unfold:SetPoint("RIGHT", -40, 0)
  b.go = HB.link(b, "Open it", function() if b.what and b.what.go then HB.fold(false) b.what.go() end end)
  b.go.word = "Open it"
  UI.before(b.go, b.unfold)
  b.unit = text(b, 12)
  b.unit:SetPoint("RIGHT", b.go, "LEFT", -14, -1)
  b.value = text(b, 18, nil, "RIGHT")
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
  local sec = w and (w.section or w.page and pages[w.page] and pages[w.page].section)
  local file = w and w.art or IT.art((ART[sec] or ART.crafting)[1])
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
  if on then HB.band() if UI.homeClosed then UI.homeClosed() end else HB.band() end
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
