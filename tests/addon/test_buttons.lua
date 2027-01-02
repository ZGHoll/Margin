-- Margin Tools: where a page's buttons go (Zach, 01/01/2027: "Could button placement be better?", "Go with 2"): one spot on
-- every page, across from its name, and the one thing you can do with a list's row on the row itself. Run from the repo root.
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

HB.toggle()
-- ================ one spot on every page
local function shown(l) local o = {} for _, b in ipairs(l) do if b:IsShown() then o[#o + 1] = b end end return o end
local function row(name, p, y, list, want)
  local s = shown(list)
  check(name .. ": " .. want .. " showing", #s == want, #s)
  local last = s[#s]
  if not last then return end
  local a = last.point
  check(name .. ": the last one at the page's edge, across from its name", a[1] == "BOTTOMRIGHT" and a[2] == p and a[3] == "TOPRIGHT" and a[4] == 0 and a[5] == -y - 78, table.concat({ tostring(a[1]), tostring(a[3]), tostring(a[4]), tostring(a[5]) }, " "))
  for i = 1, #s - 1 do
    local b = s[i].point
    check(name .. ": " .. i .. " slots into the next", b[1] == "RIGHT" and b[2] == s[i + 1] and b[3] == "LEFT", b[1])
  end
end
local function open(k, arg) HB.open(k, arg) UI.finishTweens() errs(k) return HB.pages[k].frame end
local p = open("gold") row("gold per hour", p, p.h.top, { p.pause, p.new, p.win, p.code }, 4)
check("gold per hour: its line stops before them", p.h.low == false or p.h.sub:GetWidth() < HB.PW - 2 - p.h.wide, p.h.sub:GetWidth())
p = open("here") row("in this zone", p, p.h.top, { p.all }, 1)
p = open("house") row("your auction house", p, p.h.top, { p.keep }, 1)
p = open("de") row("disenchant", p, p.h.top, { p.open }, 1)
p = open("ledger") row("ledger", p, p.h.top, { p.sw }, 1)
p = open("trade") row("buy and sell", p, p.h.top, { p.paste, p.de }, 1)
MarginShop.addTable({ make = {}, buy = { { 2447, 4 } } })
p = open("list") row("shopping list", p, p.h.top, { p.paste, p.clear }, 2)
MarginShop.clear() HB.refresh()
MarginShop.undo = nil HB.refresh()
check("an empty list: its own buttons, in the middle", not p.paste:IsShown() and not p.clear:IsShown() and p.none:IsShown())
p = open("crates") row("crates", p, p.h.top, { p.add, p.mine }, 1)
p = open("goal") row("goal", p, p.h.top, { p.change, p.hide }, 1)
check("what's on a page starts under them", p.h.top + 78 < p.top + 56 and p.top == p.h.top + 30, p.top)
for _, k in ipairs({ "gold", "list", "trade", "bags", "money", "auctions", "yours", "craft", "route", "dungeon", "crates", "raid", "farm", "here", "house", "de", "ledger", "ahday", "goal" }) do
  if not HB.pages[k].frame then HB.open(k, k == "craft" and "First" or k == "dungeon" and "Scholomance" or k == "farm" and "Zul'Farrak" or k == "route" and MarginRoutes and MarginRoutes[1] and MarginRoutes[1].id or nil) errs(k) end
  local h = HB.pages[k].frame and HB.pages[k].frame.h
  check(k .. ": its name, its number and its line where every page has them", h and h.name.point[3] == -h.top and h.big.point[3] == -h.top - 31 and (h.sub.point == nil or h.sub.point[3] == -h.top - 57 or h.sub.point[3] == -h.top - 33))
end

-- ================ a list's row
local house = d.house
local was = MarginPrices.best[house]
local function item(name, id, n) return { name, n, "Alchemy", 300, 1, id, 1000, n + 1000, { { 2447, "Peacebloom", 4, 1000 } }, 200 } end
MarginPrices.best[house] = { crafts = { item("First", 5, 90000), item("Second", 765, 50000), item("Third", 2447, 30000) } }
local after, wait = C_Timer.After, {}
C_Timer.After = function(_, fn) wait[#wait + 1] = fn end
local function rest() local l = wait wait = {} for _, fn in ipairs(l) do fn() end end
p = open("crafts") HB.refresh(true)
local h = p.hero
local one, two, three = p.L.rows[1], p.L.rows[2], p.L.rows[3]
check("the first row has it to begin with", h.row == one and h.also:IsShown() and h.also.word == "Add to list", h.also.word)
check("nothing at the top any more: a click on the row opens it", rawget(h, "go") == nil and one.r.go ~= nil)
check("in front of the row's number, and its words stop before it", h.also.point[1] == "RIGHT" and h.also.point[2] == one.value and h.also.point[4] < 0 and one.name.point[2] < two.name.point[2], one.name.point[2])
two.scripts.OnEnter(two) rest()
check("it goes with your mouse", h.row == two and h.also.point[2] == two.value and one.name.point[2] == three.name.point[2])
two.scripts.OnLeave(two) fire(h.also, "OnEnter")
HB.refresh()
check("your mouse on it: the row stays the one", h.row == two and two.hot:IsShown())
local wide = h.also:GetWidth()
MarginShop.clear()
h.also.scripts.OnClick(h.also)
check("it puts that row's materials on the list, and never gets smaller under your mouse", h.also.word == "Added 1" and h.also:GetWidth() >= wide and MarginShop.list().buy[1][2] == 4 and HB.current() == "crafts", h.also.word)
fire(h.also, "OnLeave")
two.scripts.OnClick(two)
check("the row itself opens the craft", HB.current() == "craft" and select(2, HB.current()) == "Second", tostring(select(2, HB.current())))
MarginShop.clear()
MarginPrices.best[house] = was
C_Timer.After = after
errs("a list's row")
do   -- a low row: its middle words go while its button is on it, and come back (01/01/2027)
  HB.open("routes")
  local L, al = HB.pages.routes.frame.L, {}
  for i, b in ipairs(L.rows) do b.mid.SetAlpha = function(_, v) al[i] = v end end
  L.rows[1].leave(70)
  local off = al[1]
  L.rows[1].leave(0)
  check("a button on a low row: nothing sticks out beside it", off == 0 and al[1] == 1, tostring(off) .. " " .. tostring(al[1]))
end
-- the light behind the picked row is behind it: under the list, and the list under its rows (it covered the price, 01/01/2027)
local seen, low = 0, nil
for _, p in pairs(HB.pages) do
  local L = p.frame and rawget(p.frame, "L")
  if type(L) == "table" and L.clip and L.hi then
    seen = seen + 1
    for _, b in ipairs(L.rows) do if not (b:GetFrameLevel() > L.clip:GetFrameLevel() and L.clip:GetFrameLevel() > L.hi:GetFrameLevel() + 1) then low = p.key end end
  end
end
check("the light never covers a row's words", seen >= 1 and low == nil, seen .. " " .. tostring(low))
done()
