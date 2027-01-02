-- Margin Tools: getting around the window (MarginHubFan.lua): the fan it opens on, the strip of names with their pictures, the
-- row on top of a list, and the bar it folds into.
dofile((arg and arg[0] or ""):match("^(.*[/\\])") and (arg[0]:match("^(.*[/\\])") .. "setup.lua") or "tests/addon/setup.lua")
local A = (ROOT and ROOT .. "/addon/MarginScanner/") or ADDON
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginHubBags", "MarginHubNext", "MarginRaidList", "MarginRequests", "MarginLevels", "MarginLevel", "MarginHubLevel", "MarginWatch", "MarginHubCrates", "MarginHubGoal", "MarginHubMoney", "MarginHubFarms" }) do dofile(A .. f .. ".lua") end
local HB, UI = MarginHub, MarginUI
local d = MarginGold.db()
d.startDone, d.house = true, "1:113"
local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function errs(n) check(n, HB.lastError == nil, HB.lastError) HB.lastError = nil end
local function fire(f, ev)   -- a script and everything hooked onto it, as the game runs them
  if f.scripts[ev] then f.scripts[ev](f) end
  local h = f.hooks and rawget(f.hooks, ev)
  if type(h) == "function" then h(f) elseif type(h) == "table" then for _, fn in ipairs(h) do fn(f) end end
end
-- pictures: every dungeon has one
GetFileIDFromPath = function() return 1 end
MarginItems.reset()

-- ================ it opens on the fan
HB.toggle()
local F, P = MarginToolsHub, HB.pages.all.frame
check("opens on the fan", HB.shown() and HB.current() == "all")
errs("the fan")
check("no strip there: it has every name itself", not F.strip:IsShown())
do   -- every page there is: its section, its name, its pick. Two clicks from the fan at the most
  local goes, missing = {}, {}
  for _, b in ipairs(P.panels) do
    if b:IsShown() then
      for _, l in ipairs(b.pages) do
        if l:IsShown() and l.go then
          l.scripts.OnClick(l) UI.finishTweens()
          local page = HB.current()
          goes[page] = true
          for i = 1, #F.picks do   -- (each from its tab's own page, as you'd click it)
            HB.go(page)
            local k = F.picks[i]
            if k:IsShown() then k.scripts.OnClick(k) goes[HB.current()] = true end
          end
          HB.go("all")
        end
      end
      b.scripts.OnClick(b) UI.finishTweens() goes[HB.current()] = true HB.go("all")
    end
  end
  for key, s in pairs(HB.pages) do
    if not s.hidden and s.section ~= "settings" and not goes[key] and HB.usable(key) then missing[#missing + 1] = key end
  end
  table.sort(missing)
  check("every page is two clicks away at the most", #missing == 0, table.concat(missing, ","))
  errs("going everywhere from the fan")
end
do   -- what each page is for, said while the mouse is on its name
  local none = {}
  for key, s in pairs(HB.pages) do if not s.hidden and s.section ~= "settings" and not HB.SAYS[key] then none[#none + 1] = key end end
  check("every page says what it's for", #none == 0, table.concat(none, ","))
  local l for _, b in ipairs(P.panels) do if b.key == "prices" then l = b.pages[1] end end
  check("the first under Prices is Buy low", plain(l.text:GetText()) == "Buy low", l.text:GetText())
  fire(l, "OnEnter")
  check("its hint is at the bottom of the window", F.hint:IsShown() and F.hint:GetText() == "Buy low: listed well under what they usually go for." and not F.yours:IsShown(), F.hint:GetText())
  fire(l, "OnLeave")
  check("and your market is back after it", not F.hint:IsShown() and F.yours:IsShown())
end

-- ================ the strip
local NAMES = { "all", "crafting", "gathering", "dungeons", "raid", "prices", "trade", "gold" }
local function strip()   -- the buttons showing, in order, and where the last one ends
  local out, x = {}, 0
  for _, k in ipairs(NAMES) do
    local b = F.nav[k]
    if b:IsShown() then out[#out + 1] = b x = b.point[2] + b:GetWidth() end
  end
  return out, x
end
HB.go("crafts")
check("inside a page the strip is there", F.strip:IsShown())
local all, fin = strip()
check("every section on it, and no more", #all == 8, #all)
check("from edge to edge", math.abs(fin - HB.PW) < 0.5, fin)
do   -- each one's point sits in the next one's notch, 3 px apart
  local ok = true
  for i = 2, #all do if math.abs(all[i].point[2] - (all[i - 1].point[2] + all[i - 1]:GetWidth() - 10 + 3)) > 0.01 then ok = false end end
  check("each slots into the next", ok)
end
do   -- the pictures go right into the points (Zach, 01/01/2027): an upper and a lower half that meet in the middle
  local bad = {}
  local seen = {}
  for _, b in ipairs(all) do
    if b.key ~= "all" then
      for _, t in ipairs({ b.a, b.b }) do t.v = {} t.SetVertexOffset = function(s, i, x, y) s.v[i] = { x, y } end t.SetSize = function(s, w, h) s.W, s.H = w, h end t.SetTexCoord = function(s, ...) s.u = { ... } end end
    end
  end
  F.sig = "" HB.layoutStrip()
  for i, b in ipairs(all) do
    if b.key ~= "all" and b.a:IsShown() then
      seen[#seen + 1] = b.key
      local w = b:GetWidth()
      -- the four corners of the lower edge of the upper half and the upper edge of the lower half: notch at 10, point at the very end
      if b.a.W ~= w or b.b.W ~= w or b.a.H * 2 ~= 30 or b.a.v[4][1] ~= 0 or b.b.v[3][1] ~= 0 or b.a.v[2][1] ~= 10 or b.b.v[1][1] ~= 10 or b.a.v[3][1] ~= -10 or b.b.v[4][1] ~= -10 or b.a.v[1][1] ~= 0 or b.b.v[2][1] ~= 0 then bad[#bad + 1] = b.key end
      -- a corner that moved shows the part of the picture under it, so nothing is skewed
      local u, L = b.a.u, b.a.u[1]
      local per = (u[7] - L) / w   -- (upper left at 0, lower right at w)
      if math.abs(u[3] - (L + per * 10)) > 1e-6 or math.abs(u[5] - (L + per * (w - 10))) > 1e-6 then bad[#bad + 1] = b.key .. " skewed" end
      if b.a.u[4] ~= b.b.u[2] then bad[#bad + 1] = b.key .. " halves" end
      for _, x in ipairs(b.a.u) do if x < 0 or x > 1 then bad[#bad + 1] = b.key .. " outside" end end
    end
  end
  check("a picture on every one", #seen == 7, table.concat(seen, ","))
  check("into the notch and right into the point", #bad == 0, table.concat(bad, ","))
end
UI.setFeature("dungeons", false) UI.setFeature("gather", false)
do
  local now, x = strip()
  check("a part that's off leaves no hole", #now == 6 and math.abs(x - HB.PW) < 0.5 and not F.nav.gathering:IsShown() and not F.nav.dungeons:IsShown(), #now .. " " .. x)
  HB.go("all")
  local n = 0 for _, b in ipairs(P.panels) do if b:IsShown() then n = n + 1 end end
  check("nor in the fan", n == 5 and P.panels[7].x > P.panels[5].x and math.abs(P.panels[7].x + P.panels[7].w - (HB.W - 2)) < 0.5, n)
end
UI.setFeature("dungeons", true) UI.setFeature("gather", true)
for _, k in ipairs({ "gather", "ah", "dungeons", "raid", "gold", "ledger", "moves", "de", "cds" }) do UI.setFeature(k, false) end
HB.go("all") HB.refresh(true)
errs("nearly everything off")
for _, k in ipairs({ "gather", "ah", "dungeons", "raid", "gold", "ledger", "moves", "de", "cds" }) do UI.setFeature(k, true) end
HB.go("all") HB.refresh(true)
errs("and on again")

-- ================ the row on top
do
  local house = d.house
  MarginPrices.best = MarginPrices.best or {}
  local was = MarginPrices.best[house]
  local function craft(n, p) return { n, p, "Tailoring", 260, 1, 100 + p % 97, 1000, p + 1000, { { 14047, "Runecloth", 4, 1000 } }, 50 } end
  MarginPrices.best[house] = { crafts = { craft("First", 90000), craft("Second", 50000), craft("Third", 10000) } }
  local after, wait = C_Timer.After, {}
  C_Timer.After = function(_, fn) wait[#wait + 1] = fn end
  local function rest() local l = wait wait = {} for _, fn in ipairs(l) do fn() end end
  HB.open("crafts") HB.refresh(true)
  local p = HB.pages.crafts.frame
  local h = p.hero
  check("the first row is on top", plain(h.name:GetText()) == "First" and plain(h.value:GetText()):find("9", 1, true) ~= nil and h.unit:GetText() == "profit each", h.name:GetText())
  local two, three = p.L.rows[2], p.L.rows[3]
  two.scripts.OnEnter(two)
  check("not at once: you may only be passing", plain(h.name:GetText()) == "First")
  two.scripts.OnLeave(two) three.scripts.OnEnter(three) rest()
  check("the one the mouse rests on goes up", plain(h.name:GetText()) == "Third", h.name:GetText())
  three.scripts.OnLeave(three) two.scripts.OnEnter(two) two.scripts.OnLeave(two) rest()
  check("passing over another on the way to the button changes nothing", plain(h.name:GetText()) == "Third", h.name:GetText())
  check("its row stays marked", three.hot:IsShown() and not two.hot:IsShown())
  MarginPrices.best[house].crafts[3][2] = 20000
  HB.refresh()
  check("a redraw keeps it, with its new number", plain(h.name:GetText()) == "Third" and plain(h.value:GetText()):find("2", 1, true) ~= nil, h.value:GetText())
  MarginShop.clear()
  check("its button is at the end of its bar", h.also:IsShown() and h.also.word == "Add to list" and h.row == three and h.also.point[2] == three.list.hi, h.also.word)
  h.also.scripts.OnClick(h.also) h.also.scripts.OnClick(h.also)
  check("it puts the materials on the list, once a click", h.also.word == "Added 2" and MarginShop.list().buy[1][2] == 8, h.also.word)
  check("the strip counts what's to buy", F.nav.trade.note:GetText() == "1", F.nav.trade.note:GetText())
  MarginShop.clear()
  three.scripts.OnClick(three)
  check("its row opens it", HB.current() == "craft" and select(2, HB.current()) == "Third")
  MarginPrices.best[house] = { crafts = {} }
  HB.open("crafts") HB.refresh(true)
  check("nothing to show: what the page is for", h.name:GetText() == "Crafts" and h.line:GetText() == "What sells for more than its materials cost." and not h.also:IsShown(), h.line:GetText())
  MarginPrices.best[house] = was
  C_Timer.After = after
  errs("the row on top")
end

-- ================ the bar
do
  local house = d.house
  local was = MarginPrices.best[house]
  MarginPrices.best[house] = { crafts = { { "First", 90000, "Tailoring", 260, 1, 103, 1000, 91000, { { 14047, "Runecloth", 4, 1000 } }, 50 } } }
  local function esc() for _, f in ipairs(UI.escStack()) do if f == F then return true end end return false end
  HB.open("crafts") HB.refresh(true)
  check("Esc closes the window", esc())
  F.foldB.scripts.OnClick(F.foldB)
  check("folded: the bar, no page, no footer", F.folded and F:IsShown() and F.bar:IsShown() and not F.main:IsShown() and not F.low:IsShown() and not F.head:IsShown() and not F.band:IsShown())
  check("it says what was on top", plain(F.bar.name:GetText()) == "First" and F.bar.unit:GetText() == "profit each", F.bar.name:GetText())
  check("the names are still there", F.strip:IsShown() and select(2, strip()) <= HB.PW - 60 + 0.5, select(2, strip()))
  check("for the rest of Margin no page is open", not HB.shown())
  check("Esc leaves it alone", not esc())
  check("kept for next time", d.hubFold == true and d.barUp == true)
  F.nav.prices.scripts.OnClick(F.nav.prices)
  check("a name unfolds it there", not F.folded and F.main:IsShown() and HB.shown() and HB.pages[HB.current()].section == "prices" and esc())
  check("open again: nothing kept folded", d.hubFold == nil and d.barUp == nil)
  HB.open("crafts") HB.fold(true)
  F.bar.go.scripts.OnClick(F.bar.go)
  check("its button opens the thing itself", not F.folded and HB.current() == "craft")
  HB.fold(true) HB.shut()
  check("the x closes it", not F:IsShown() and d.barUp == nil and d.hubFold == true)
  HB.prebuild()
  check("closed: a /reload doesn't bring it back", not F:IsShown())
  HB.toggle()
  check("the minimap button brings back what you had", F:IsShown() and F.folded)
  HB.toggle()
  check("and closes it", not F:IsShown())
  d.barUp = true HB.prebuild()
  check("left up: back after a /reload", F:IsShown() and F.folded)
  HB.open("dungeons")
  check("a page opened from elsewhere unfolds it", not F.folded and HB.shown() and HB.current() == "dungeons")
  HB.fold(true) MarginHome.find("ledger")
  check("so does searching", not F.folded and F.find:GetText() == "ledger")
  F.find:SetText("")
  HB.fold(true) MarginHome.bring()
  check("and Open Margin", not F.folded and HB.shown())
  MarginPrices.best[house] = nil
  HB.open("gold") HB.fold(true) HB.refresh()
  errs("a bar with nothing to say")
  HB.fold(false)
  MarginPrices.best[house] = was
  -- dragged, or not: where it goes back to
  local at
  F.GetLeft, F.GetTop = function() return 100 end, function() return at end
  local put = {}
  F.SetPoint = function(_, ...) put = { ... } end
  at = 90 HB.fold(true) HB.fold(false)          -- a bar near the bottom of the screen; unfolding, the window is moved up
  at = 620 HB.fold(true)
  check("the bar goes back to where it was", put[5] == 90, put[5])
  at = 90 HB.fold(false) at = 620 HB.moved() HB.fold(true)
  check("unless you moved the window: then it stays by it", put[5] == 620, put[5])
  errs("the bar")
end
-- a controller doesn't get stuck on a bar that's always up
do
  HB.fold(false) HB.open("home")
  local n = #FRAMES
  HB.fold(true) HB.fold(false) HB.fold(true) HB.fold(false)
  check("folding makes nothing new", #FRAMES == n, #FRAMES - n)
  errs("at the end")
end
-- All has a picture too: the whole world's map, from the game's own squares (Zach, 01/01/2027: "Use the world map.")
do
  local b, real, fade = F.nav.all, C_Map and C_Map.GetMapArtLayerTextures, d.fade
  d.fade = nil
  C_Map = C_Map or {}
  local function grow() HB.restStrip() HB.aimStrip(b) UI.finishTweens() end
  local asked
  C_Map.GetMapArtLayerTextures = function(m) asked = m return {} end
  HB.go("crafts") UI.finishTweens() b.tiles = false grow()
  errs("a map the game doesn't have: no picture, no error")
  C_Map.GetMapArtLayerTextures = function(m) asked = m local o = {} for n = 1, 12 do o[n] = 1000 + n end return o end
  b.tiles = false grow()
  check("it's the world's", asked == 947 and #b.tiles == 8, #b.tiles)
  local got = {}
  for n, x in ipairs(b.tiles) do
    got[n] = { v = {} }
    x.SetPoint = function(_, _, _, _, px, py) got[n].x, got[n].y = px, py end
    x.SetSize = function(_, w, h) got[n].w, got[n].h = w, h end
    x.SetVertexOffset = function(_, k, v) got[n].v[k] = v end
    x.SetTexCoord = function(_, ...) got[n].u = { ... } end
  end
  for _, go in ipairs({ HB.restStrip, grow }) do
    go()
    local x, bad = 0, {}
    for c = 1, 4 do
      local up, low = got[c], got[c + 4]
      if math.abs(up.x - x) > 0.01 or math.abs(low.x - x) > 0.01 then bad[#bad + 1] = "gap" .. c end
      if up.u[4] ~= 1 or low.u[2] ~= 0 then bad[#bad + 1] = "middle" .. c end
      for _, v in ipairs(up.u) do if v < -1e-6 or v > 1 + 1e-6 then bad[#bad + 1] = "outside" .. c end end
      if c < 4 and (up.v[3] ~= 0 and up.v[3] ~= -0 or low.v[4] ~= 0 and low.v[4] ~= -0) then bad[#bad + 1] = "cut" .. c end
      x = x + up.w
    end
    if got[4].v[3] ~= -10 or got[8].v[4] ~= -10 or got[4].w < 10 then bad[#bad + 1] = "point" end
    check("its squares meet, fill the arrow and go into its point", #bad == 0 and math.abs(x - b.w) < 0.01, table.concat(bad, ",") .. " " .. x .. " of " .. b.w)
  end
  local v
  b.tiles[1].SetVertexColor = function(_, _, _, _, a) v = a end
  HB.paintStrip() local rest = v
  b.hot = true HB.paintStrip()
  check("dim, and lit under the mouse, like the sections' own", rest < 0.5 and v > rest, tostring(rest) .. " " .. tostring(v))
  b.hot = false HB.paintStrip()
  C_Map.GetMapArtLayerTextures, d.fade = real, fade
  HB.restStrip() b.tiles = false
  errs("All's picture")
end
-- what each section's number is of: said at the bottom while the mouse is on it, not written under it ("Feels like it's cluttered with it")
do
  HB.fold(false) HB.open("all")
  local was = HB.top
  HB.top = function(k) if k == "gathering" then return { key = "route1", name = "|cffffffffWestern Plaguelands|r", num = 410000, value = "41g", line = "Herbalism 285+, a 9 minute loop.", go = function() end } end end
  HB.refresh(true)
  local g, c for _, b in ipairs(P.panels) do if b.key == "gathering" then g = b elseif b.key == "crafting" then c = b end end
  check("only its number and two words on the picture", g.now:GetText():find("an hour", 1, true) ~= nil and not g.now:GetText():find("Western", 1, true) and #g.all == 1 + #g.pages, g.now:GetText())
  fire(g, "OnEnter")
  check("the mouse on it: whose number that is, and how", plain(F.hint:GetText()):find("an hour: Western Plaguelands%.") ~= nil and HB.sectionSays("gathering"):find("an hour: Western Plaguelands%. Herbalism 285%+, a 9 minute loop%.$") ~= nil, HB.sectionSays("gathering"))
  fire(g, "OnLeave") fire(c, "OnEnter")
  check("one without: what it's for", F.hint:GetText():find("^Crafting: ") ~= nil, F.hint:GetText())
  fire(c, "OnLeave")
  HB.go("crafts") fire(F.nav.gathering, "OnEnter")
  check("on a page its arrow still says what the section is", F.hint:GetText():find("^Gathering: ") ~= nil, F.hint:GetText())
  fire(F.nav.gathering, "OnLeave") UI.finishTweens() HB.go("all")
  for _, b in ipairs(P.panels) do for _, x in ipairs(b.all) do   -- (a name that went nearly black once the page had been away)
    local v x.text.SetTextColor = function(_, r) v = r end
    fire(x, "OnHide")
    if not (v and v > 0.8) then check("a name on the opening screen is too dark", false, b.key .. " " .. tostring(x.text:GetText()) .. " " .. tostring(v)) end
  end end
  HB.top = was
  HB.refresh(true)
  errs("what the numbers are of")
end
-- the bottom row never stands on the pages above it, and everything on it is inside the window
do
  local low = P.low
  local most = 0
  for _, b in ipairs(P.panels) do for _, l in ipairs(b.pages) do if l:IsShown() then most = math.max(most, -l.point[5] + 14) end end end
  check("the row along the bottom is under every page's name", most > 0 and most <= -low.point[3], most .. " " .. -low.point[3])
end
-- the panel under the mouse grows, the others make room as far as their words leave it (Zach, 01/01/2027)
do
  if F.folded then HB.fold(false) end
  HB.open("all") UI.finishTweens()
  local p = HB.pages.all.frame
  local function on() local t = {} for _, b in ipairs(p.panels) do if b:IsShown() then t[#t + 1] = b end end return t end
  local P = on()
  local n, rest = #P, P[1].w
  local function edge() local b = P[n] return math.abs(b.x + b.w - (HB.W - 2)) < 0.5 and P[1].x == 0 end
  local function fits() for _, b in ipairs(P) do if b ~= p.near then local w = b.name.text:GetStringWidth() if b.w < math.min(rest, w + 60) - 0.5 then return false end end end return true end
  local same = true
  for _, b in ipairs(P) do if math.abs(b.w - rest) > 0.01 then same = false end end
  check("no mouse on them: all as wide as each other", n > 3 and same and edge())
  local b = P[3]
  b.scripts.OnEnter(b)
  local step = UI.tweenFrame.scripts.OnUpdate
  step(UI.tweenFrame, 0.06)
  local half = b.w
  check("it grows, step by step, edge to edge all the way", half > rest + 1 and edge(), half - rest)
  UI.finishTweens()
  local wide, x, w = b.w, b.x, b.w
  check("the one under the mouse is wider, its picture closer", wide > half and wide <= rest + 90.01 and b.near == 1, wide - rest)
  check("the others gave way, never into their own words", edge() and fits() and P[1].back == 1)
  local least = true
  for _, x in ipairs(P) do if x.name:GetWidth() > x.w - 60 + (x == P[n] and 14 or 0) + 0.01 or x.name:GetWidth() < x.name.text:GetStringWidth() then least = false end end
  check("every word has its room, also in those that gave way", least)
  HB.refresh()
  check("a redraw leaves it as it stands", b.w == w and b.x == x and p.near == b)
  b.scripts.OnLeave(b) b.pages[1].scripts.OnEnter(b.pages[1]) UI.finishTweens()
  check("onto one of its own words: it stays", b.w == w and p.near == b, b.w)
  b.pages[1].scripts.OnLeave(b.pages[1])
  P[2].scripts.OnEnter(P[2]) UI.finishTweens()
  check("the next one takes over", P[2].w > rest + 1 and b.w <= rest and p.near == P[2] and edge())
  P[2].scripts.OnLeave(P[2]) UI.finishTweens()
  local back = true
  for _, x in ipairs(P) do if math.abs(x.w - rest) > 0.01 or x.near ~= 0 or x.back ~= 0 then back = false end end
  check("the mouse gone: as they were", back and not p.near)
  P[1].scripts.OnEnter(P[1]) UI.finishTweens()
  p.back.scripts.OnHide(p.back)
  check("closed with the mouse on one: as they were next time", math.abs(P[1].w - rest) < 0.01 and not p.near and not p.over)
  MarginGold.db().fade = false
  b.scripts.OnEnter(b)
  check("Animations off: it lights up and nothing moves", math.abs(b.w - rest) < 0.01 and p.over == b)
  b.scripts.OnLeave(b)
  MarginGold.db().fade = nil
  errs("the growing panels")
  -- ======== a fast sweep: one even movement, and a frame of it only moves things (Zach, 01/01/2027: "perfectly smooth no matter what")
  local function rides(fps, each, open)   -- the mouse over all of them and back, each of them for that long
    if open ~= false then HB.open("all") UI.finishTweens() p.back.scripts.OnHide(p.back) end
    local now, on, dt, w, jolt, most, right = 0, nil, 1 / fps, {}, 0, 0, true
    for i, x in ipairs(P) do w[i] = { x.w, 0 } end
    while now < each * n * 2 + 0.6 do
      local at = math.floor(now / each) + 1
      at = at > n and n * 2 + 1 - at or at
      local to = P[at] or false
      if to ~= on then
        if on then fire(on, "OnLeave") end
        if to then fire(to, "OnEnter") end
        on = to
      end
      local f = UI.tweenFrame.scripts.OnUpdate
      if f then f(UI.tweenFrame, dt) end
      for i, x in ipairs(P) do
        local v = (x.w - w[i][1]) / dt
        jolt, most = math.max(jolt, math.abs(v - w[i][2]) / dt), math.max(most, x.w - rest)
        w[i][1], w[i][2] = x.w, v
      end
      right = right and edge()
      now = now + dt
    end
    return jolt, most, right
  end
  local jolt, most, right = rides(144, 0.03)
  check("crossing them in a fifth of a second: never a jolt", jolt < 90 * 24 * 24 * 1.05, jolt)
  check("edge to edge in every frame of it", right)
  check("and at rest again after", math.abs(P[1].w - rest) < 0.01 and math.abs(P[n].w - rest) < 0.01 and not p.near)
  local a = { rides(30, 0.25) } local z = { rides(240, 0.25) }
  check("the same move at 30 frames a second as at 240", math.abs(a[2] - z[2]) < 2, a[2] .. " " .. z[2])
  -- nothing is worked out, measured, cut or drawn again on the way
  local calls, undo = {}, {}
  local function watch(name, on, key)
    local real = on[key]
    calls[name] = 0
    on[key] = function(...) calls[name] = calls[name] + 1 return real(...) end
    undo[#undo + 1] = function() on[key] = real end
  end
  rides(60, 0.03)   -- (each line at the bottom is measured once)
  watch("best", HB, "top") watch("refresh", HB, "refresh") watch("fit", HB, "firstFit") watch("raid", MarginHubRaid, "missing")
  for _, x in ipairs(P) do for _, l in ipairs(x.all) do watch("width " .. x.key .. " " .. tostring(l), l, "SetWidth") end watch("number " .. x.key, x.now, "SetText") watch("corner " .. x.key, x.art, "SetVertexOffset") end
  rides(144, 0.03, false)
  local did = {} for k, v in pairs(calls) do if v > 0 then did[#did + 1] = k .. " " .. v end end
  for _, fn in ipairs(undo) do fn() end
  check("a sweep only moves things", #did == 0, table.concat(did, ", "))
  -- what redraws by itself waits for the mouse to stand still
  local real, x, y, draws = GetCursorPosition, 10, 10, 0
  local draw = HB.refresh
  HB.refresh = function(...) draws = draws + 1 return draw(...) end
  GetCursorPosition = function() return x, y end
  local tick = F.scripts.OnUpdate
  tick(F, 0.5) draws = 0
  for _ = 1, 110 do x = x + 3 tick(F, 0.1) end
  check("the redraw every ten seconds waits while your mouse is on its way", draws == 0 and not HB.calm(), draws)
  HB.later()
  check("so does one for a price or a name that came in", draws == 0)
  tick(F, 0.1) tick(F, 0.1) tick(F, 0.1) check("not yet", draws == 0) tick(F, 0.15)
  check("and comes once it stands still, once", draws == 1 and HB.calm(), draws)
  tick(F, 0.1) check("only once", draws == 1, draws)
  HB.later() check("with the mouse still it's there at once", draws == 2, draws)
  HB.refresh, GetCursorPosition = draw, real
  tick(F, 1)
  errs("a fast sweep")
end
-- ...and the row of sections the same way
do
  HB.go("crafts") UI.finishTweens()
  local R = strip()
  local rest = {}
  for i, b in ipairs(R) do rest[i] = b.w end
  local function row()   -- edge to edge, every point in the next one's notch
    local x = 0
    for _, b in ipairs(R) do if math.abs(b.point[2] - x) > 0.01 then return false end x = x + b:GetWidth() - 7 end
    return math.abs(x + 7 - HB.PW) < 0.5
  end
  local b = R[4]
  b.scripts.OnEnter(b)
  UI.tweenFrame.scripts.OnUpdate(UI.tweenFrame, 0.05)
  check("the section under the mouse grows, the row stays whole", b.w > rest[4] + 1 and row(), b.w - rest[4])
  UI.finishTweens()
  local wide, ok = b.w, true
  for i, x in ipairs(R) do if x ~= b and (x.w >= rest[i] or x.w < x.fix + 2) then ok = false end end
  check("the others make room, never into a name", ok and row() and wide > rest[4] + 20 and wide <= rest[4] + 60.01, wide - rest[4])
  check("its name stays in the middle", math.abs(b.name.point[2] - (10 + (b.w - b.fix) / 2)) < 0.01, b.name.point[2])
  HB.refresh()
  check("a redraw leaves it", b.w == wide)
  b.scripts.OnLeave(b) UI.finishTweens()
  local back = true
  for i, x in ipairs(R) do if math.abs(x.w - rest[i]) > 0.01 or x.near ~= 0 then back = false end end
  check("the mouse gone: as it was", back and row() and not F.wide)
  R[2].scripts.OnEnter(R[2]) R[2].scripts.OnLeave(R[2]) R[3].scripts.OnEnter(R[3]) UI.finishTweens()
  check("onto the next one: that one", F.wide == R[3] and R[3].w > rest[3] and R[2].w < rest[2] and row())
  F.strip.scripts.OnHide(F.strip)
  check("hidden meanwhile: as it was next time", not F.wide and math.abs(R[3].w - rest[3]) < 0.01 and row())
  R[3].hot = false
  MarginGold.db().fade = false
  b.scripts.OnEnter(b) check("Animations off: nothing moves", math.abs(b.w - rest[4]) < 0.01 and row()) b.scripts.OnLeave(b)
  MarginGold.db().fade = nil
  errs("the growing row")
end
done()
