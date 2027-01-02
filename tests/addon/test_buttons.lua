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
  check(name .. ": the last one at the page's edge, across from its name", a[1] == "BOTTOMRIGHT" and a[2] == p and a[3] == "TOPRIGHT" and a[4] == 0 and a[5] == -y - ((type(rawget(p, "h")) == "table" and not p.h.low) and 53 or 78), table.concat({ tostring(a[1]), tostring(a[3]), tostring(a[4]), tostring(a[5]) }, " "))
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
check("at the end of the bar, and it goes with it", h.also.point[1] == "RIGHT" and h.also.point[2] == p.L.hi and h.also.point[4] < 0 and h.also:GetHeight() ~= nil)
check("every row leaves it room, so it never covers a word", p.L.tail >= 78 + 14 and one.value.point[2] == -16 - p.L.tail and two.value.point[2] == one.value.point[2] and one.name.point[2] == two.name.point[2], p.L.tail)
two.scripts.OnEnter(two)
check("it's on the row under your mouse at once", h.row == two and h.also:IsShown() and p.L.hiTo == -p.L.top - p.L.high, p.L.hiTo)
check("what's big at the top waits until you rest there", h.r.name == one.r.name)
rest()
check("...then it's that one", h.r.name == two.r.name)
local lit = false
h.also.LockHighlight, h.also.UnlockHighlight = function() lit = true end, function() lit = false end
h.also.IsMouseOver = function() return true end
p.L.glide(p.L.hi, 0.01)
check("your mouse on it: it lights up, and the row is still the one", lit and h.row == two and two.hot:IsShown())
HB.refresh()
check("...also after a redraw", lit and h.row == two)
local wide = h.also:GetWidth()
MarginShop.clear()
two.scripts.OnMouseDown(two, "LeftButton")
check("held: it sinks", UI.isHeld(h.also))
two.scripts.OnMouseUp(two, "LeftButton")
check("...and comes back", not UI.isHeld(h.also))
two.scripts.OnClick(two, "LeftButton")
check("it puts that row's materials on the list, and never gets smaller under your mouse", h.also.word == "Added 1" and h.also:GetWidth() >= wide and MarginShop.list().buy[1][2] == 4 and HB.current() == "crafts", h.also.word)
two.scripts.OnLeave(two) three.scripts.OnEnter(three)
check("on to the next row while still on the button's place: it's that row's now", h.row == three and p.L.hiTo == -p.L.top - 2 * p.L.high)
three.scripts.OnLeave(three)
check("off the list: bar and button are the picked row's again, so a click can't hit the one you left", h.row == two and p.L.hiTo == -p.L.top - p.L.high and not lit)
h.also.IsMouseOver = function() return false end
wait = {}
two.scripts.OnEnter(two)
two.scripts.OnClick(two)
check("the row itself opens the craft", HB.current() == "craft" and select(2, HB.current()) == "Second", tostring(select(2, HB.current())))
MarginShop.clear()
MarginPrices.best[house] = was
C_Timer.After = after
errs("a list's row")
do   -- Gathering: Start route is up top, across from the zone's name, for the route that's shown there (Zach, 01/01/2027: "option 4")
  HB.open("routes") UI.finishTweens()
  local q = HB.pages.routes.frame
  local h, L = q.hero, q.L
  local function big() return plain(h.name:GetText()) end
  row("farm routes", q, q.top - HB.HERO, { h.also }, 1)
  check("its rows have the whole width again", L.tail == 0 and L.rows[1].value.point[2] == -9, L.rows[1].value.point[2])
  check("it starts what's on top", h.also.word == "Start route" and big() == plain(L.data[1].name) and not h.onto(L.rows[1]), h.also.word)
  local started, run, real, stop, at = nil, MarginRoute.running, MarginRoute.start, MarginRoute.stop, GetCursorPosition
  MarginRoute.running = function() return started end
  MarginRoute.start = function(r) started = r end
  MarginRoute.stop = function() started = nil end
  local word, press = MarginRoute.word, MarginRoute.press
  MarginRoute.word = function(r) return started == r and "Stop route" or "Start route" end
  MarginRoute.press = function(r) started = started ~= r and r or nil end
  local y, queue, after = 500, {}, C_Timer.After
  GetCursorPosition = function() return 400, y end
  C_Timer.After = function(_, fn) queue[#queue + 1] = fn end
  local function wait() local l = queue queue = {} for _, fn in ipairs(l) do fn() end end
  local function on(i) L.rows[i].scripts.OnEnter(L.rows[i]) end
  local function off(i) L.rows[i].scripts.OnLeave(L.rows[i]) end
  on(3) wait()
  check("resting on a row puts it on top", big() == plain(L.data[3].name), big())
  off(3) on(2) y = y + 20 wait()
  check("only passing one on the way up to the button: nothing changes", big() == plain(L.data[3].name), big())
  off(2) on(1) y = y + 20 wait() off(1) wait()
  h.also.scripts.OnClick(h.also) wait()
  check("so the click starts the one you picked", started == L.data[3].route and big() == plain(L.data[3].name), started and started.zone)
  check("and the button stops it then, in the same place", h.also.word == "Stop route" and h.also.point[1] == "BOTTOMRIGHT" and h.also.point[2] == q, h.also.word)
  h.also.scripts.OnClick(h.also) wait()
  check("stopped", started == nil and h.also.word == "Start route", h.also.word)
  on(2) y = y + 20 wait() wait()
  check("passing slowly, then standing still: that one", big() == plain(L.data[2].name), big())
  L.rows[2].scripts.OnClick(L.rows[2])
  check("a click on the row opens its loop, with the button in the same spot", HB.current() == "route" and HB.pages.route.frame.start.text:GetText() == "Start route", HB.current())
  off(2)
  MarginRoute.word, MarginRoute.press = word, press
  MarginRoute.running, MarginRoute.start, MarginRoute.stop, GetCursorPosition, C_Timer.After = run, real, stop, at, after
  errs("the button up top")
end
do   -- the bar on its way: under the mouse itself, then onto the row, in one even move (Zach's recording, 01/01/2027: "Lots of hitching")
  HB.open("routes") UI.finishTweens()
  local L = HB.pages.routes.frame.L
  check("rows to move over", #L.data >= 6 and L.rows[6]:IsShown(), #L.data)
  local R, at, real = L.high, 0, GetCursorPosition
  L.panel.GetEffectiveScale, L.panel.GetTop = function() return 1 end, function() return 1000 end
  GetCursorPosition = function() return 0, 1000 - L.top - at end
  local function move() if L.hi.scripts.OnUpdate then L.hi.scripts.OnUpdate(L.hi, 1 / 60) end end
  at = R * 0.5
  local on = 1
  L.rows[1].scripts.OnEnter(L.rows[1]) for _ = 1, 60 do move() end
  check("resting: exactly on its row", L.hiY == -L.top, L.hiY)
  local speeds, behind, was = {}, 0, L.hiY
  for f = 1, 30 do   -- five rows down in half a second, at one speed
    at = at + R / 6
    local now = math.min(6, math.floor(at / R) + 1)
    if now ~= on then L.rows[on].scripts.OnLeave(L.rows[on]) L.rows[now].scripts.OnEnter(L.rows[now]) on = now end
    move()
    if f > 12 and f < 30 then speeds[#speeds + 1] = was - L.hiY end
    was = L.hiY
    behind = math.max(behind, math.abs((-L.top - at + R / 2) - L.hiY))
  end
  local lo, hi = math.huge, 0
  for _, v in ipairs(speeds) do lo, hi = math.min(lo, v), math.max(hi, v) end
  check("at one speed while your hand is", hi < lo * 1.15, lo .. " to " .. hi)
  check("never more than half a row behind", behind < R * 0.55, behind / R)
  for _ = 1, 30 do move() end
  check("and it stands on the row you stopped at", L.hiY == -L.top - (on - 1) * R, L.hiY)
  L.rows[on].scripts.OnLeave(L.rows[on])
  for _ = 1, 60 do if L.hi.scripts.OnUpdate then move() end end
  check("off the list: back on the picked row, and then it rests", L.hi.scripts.OnUpdate == nil and L.hiY == L.hiTo, L.hiY)
  d.fade, L.tail = false, 92   -- (as on Crafts, with a button on the bar)
  L.rows[3].scripts.OnEnter(L.rows[3])
  check("animations off: there at once", L.hiY == -L.top - 2 * R, L.hiY)
  at = at + R * 0.4 move()
  check("...and it stays there while your mouse moves on the row", L.hiY == -L.top - 2 * R, L.hiY)
  L.rows[3].scripts.OnLeave(L.rows[3]) d.fade, L.tail = nil, 0
  GetCursorPosition = real
  L.panel.GetEffectiveScale, L.panel.GetTop = nil, nil
  errs("the bar on its way")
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
