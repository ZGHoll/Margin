-- How many to craft (Zach, 12/29/2026: "Need to be able to increase craft qty here AND on the shopping list window"): the
-- craft's page adds as many as you pick, the Shopping list takes more or fewer, and what's left to buy follows exactly.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local ADDON = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function() return 0 end }
IsInGuild = function() return true end
IsInRaid = function() return false end
PlaySoundFile = function() end
UnitName = function() return "Mira Vale" end
local clock, tick = 1800000000, 1000
GetServerTime = function() return clock end
time = function() return clock end
GetTime = function() return tick end
for _, f in ipairs({ "MarginHub", "MarginHubPages", "MarginHubRaid", "MarginRaidList", "MarginRequests" }) do dofile(ADDON .. f .. ".lua") end
MarginHouse.detected, MarginHouse.confirmed = "1:113", true
local d, RQ, HB, MS, S = MarginGold.db(), MarginRequests, MarginHub, MarginShop, MarginUI.S
d.house = "1:113"
MarginBags.who = function() return "Mira Vale-Forever" end
MarginBags.on = function() return false end
local N = { [1] = "Herb Bag", [2] = "Potion", [3] = "Robe", [11] = "Bolt", [12] = "Lotus", [13] = "Thread", [14] = "Vial" }
C_Item.GetItemNameByID = function(id) return N[id] end
GetItemInfo = function(id) return N[id], nil, 1 end
local PRICE = { [11] = 3000, [12] = 400, [13] = 5000, [14] = 10 }
MarginAuction.normal = function(id) return PRICE[id] end
local HAVE = {}
MS.have = function(id) return HAVE[id] or 0 end
C_Item.GetItemCount = function(id) return HAVE[id] or 0 end
MarginPrices.raid = { hours = 4, items = {}, prices = {}, recipes = { [2] = "2:12*3+14*1" }, specs = {} }
-- the price file's best crafts: a bag nobody here can make, and a potion that comes two at a time
local crafts = { { "Herb Bag", 12000, "Tailoring", 300, 1, 1, 27000, 39000, { { 11, false, 5, 15000 }, { 12, false, 5, 2000 }, { 13, false, 2, 10000 } } },
  { "Potion", 500, "Alchemy", 200, 1, 2, 1210, 1710, { { 12, false, 3, 1200 }, { 14, false, 1, 10 } } } }
MarginPrices.best["1:113"] = MarginPrices.best["1:113"] or {}
MarginPrices.best["1:113"].crafts = crafts
local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T[^|]*|t", "*")) end
local function buys() local o = {} for _, e in ipairs((MS.list() or { buy = {} }).buy) do o[#o + 1] = e[1] .. "x" .. e[2] end table.sort(o) return table.concat(o, " ") end
local function todo() local o = {} for _, c in ipairs(MS.toCraft()) do o[#o + 1] = c.n .. " " .. (N[c.id] or c.name) .. (c.who and " for " .. c.who or "") end return table.concat(o, ", ") end
local function line(name) for _, c in ipairs(MS.toCraft()) do if (N[c.id] or c.name) == name and not c.who then return c end end end
local function wipe() MS.clear() MS.undo = nil d.shop, d.crafts = nil, nil HAVE = {} end
local function click(b) if rawget(b, "off_") then return end b.scripts.OnClick(b) end
local function type_(box, t) box.scripts.OnEditFocusGained(box) box:SetText(t) box.scripts.OnTextChanged(box, true) end

-- ---- the craft's page
HB.open("craft", "Herb Bag")
local p = HB.pages.craft.frame
check("no page error", HB.lastError == nil, HB.lastError)
if not p.craft then print("no craft: " .. plain(p.h.title and p.h.title:GetText())) end
local function sum(i) return plain(p.L.data[3 + i].value) end   -- under the three materials: in all, sells for, you make
check("it starts at one", p.step.n == 1 and p.step.box:GetText() == "1" and p.add.text:GetText() == "Add to shopping list" and p.box.label:GetText() == "ONE CRAFT", p.add.text:GetText())
check("fewer than one can't be picked", rawget(p.step.less, "off_") == true and p.step.less.text:GetText() == "\226\128\147")
local one = { plain(p.L.data[1].value), sum(1), sum(2), sum(3) }
for _ = 1, 4 do click(p.step.more) end
check("plus: five", p.step.n == 5 and p.step.box:GetText() == "5" and p.add.text:GetText() == "Add 5 to shopping list" and p.box.label:GetText() == "MATERIALS FOR 5 CRAFTS", p.add.text:GetText())
check("the materials, their cost and what you make are for all five", plain(p.L.data[1].sub) == "x25" and plain(p.L.data[3].sub) == "x10"
  and plain(p.L.data[1].value) == plain(HB.coins(75000)) and sum(1) == plain(HB.coins(135000)) and sum(2) == plain(HB.coins(195000)) and sum(3) == "+" .. plain(HB.coins(60000)), sum(3))
check("the big number stays for one", plain(p.h.value and p.h.value:GetText() or p.h.big and p.h.big:GetText() or "+" .. plain(HB.coins(12000))) == "+" .. plain(HB.coins(12000)))
click(p.step.less)
check("minus: four", p.step.n == 4 and plain(p.L.data[1].sub) == "x20")
type_(p.step.box, "12")
check("typing counts at once: Add is right without Enter", p.n == 12 and p.add.text:GetText() == "Add 12 to shopping list" and p.step.box:GetText() == "12", p.add.text:GetText())
type_(p.step.box, "")
check("nothing typed yet: still the last number", p.n == 12)
type_(p.step.box, "0")
check("0 isn't a number of crafts", p.n == 12)
p.step.box.scripts.OnEditFocusLost(p.step.box)
check("left empty or 0: the box shows it again", p.step.box:GetText() == "12")
type_(p.step.box, "5")
local wide = p.add:GetWidth()
click(p.add)
check("Added is as wide as Add was, so a second click lands on it too", p.add:GetWidth() == wide and wide > 60, p.add:GetWidth())
check("five on the list, with the materials for five", buys() == "11x25 12x25 13x10" and todo() == "5 Herb Bag", buys() .. " | " .. todo())
check("it says how many you added", p.add.text:GetText() == "Added 5", p.add.text:GetText())
click(p.add)
check("again: five more", p.add.text:GetText() == "Added 10" and buys() == "11x50 12x50 13x20" and todo() == "10 Herb Bag", buys())
click(p.step.less)
check("...and fits its words again after", p.add:GetWidth() <= wide)
check("another number: it's Add again", p.add.text:GetText() == "Add 4 to shopping list")
check("a recipe none of yours has keeps what it takes, for the list", RQ.matsOf(1) == nil and line("Herb Bag").mats and line("Herb Bag").mats[1][2] == 50)
HB.open("craft", "Potion")
check("another craft starts at one again, here two at a time", p.n == 1 and p.step.n == 2 and p.step.step == 2 and p.box.label:GetText() == "ONE CRAFT MAKES 2" and p.add.text:GetText() == "Add 2 to shopping list", p.add.text:GetText())
click(p.step.more)
check("two crafts make four", p.step.n == 4 and p.box.label:GetText() == "MATERIALS FOR 4" and plain(p.L.data[1].sub) == "x6")
type_(p.step.box, "5")
p.step.box.scripts.OnEnterPressed(p.step.box)
check("five potions take three crafts, which make six", p.n == 3 and p.step.box:GetText() == "6" and plain(p.L.data[1].sub) == "x9", p.step.box:GetText())
for _ = 1, 5200 do click(p.step.more) end
check("never past what the box can show", p.step.n <= 9999 and p.step.n % 2 == 0, p.step.n)

-- ---- the Shopping list
wipe()
MS.addTable({ make = { { 1, 2, "Herb Bag", r = { mats = { { 11, 5 }, { 12, 5 }, { 13, 2 } } } }, { 2, 3 } }, buy = { { 11, 10 }, { 12, 19 }, { 13, 4 }, { 14, 3 } } })
HB.go("list")
local l = HB.pages.list.frame
local function row(name, who) for _, b in ipairs(l.C) do local c = rawget(b, "c") if c and (N[c.id] or c.name) == name and (c.who or false) == (who or false) then return b end end end
local bag, potion = row("Herb Bag"), row("Potion")
check("each craft has its own number", bag.step.n == 2 and potion.step.n == 6 and potion.step.step == 2 and bag.step.less:IsShown(), potion.step.n)
click(bag.step.more)
check("one more bag: its materials follow, the potions' stay", buys() == "11x15 12x24 13x6 14x3" and row("Herb Bag").step.n == 3, buys())
click(row("Potion").step.less)
check("two potions fewer", buys() == "11x15 12x21 13x6 14x2" and row("Potion").step.n == 4, buys())
type_(bag.step.box, "10")
check("on the list a number counts once you're done typing", line("Herb Bag").n == 3)
HB.refresh()
check("...and isn't lost when the page redraws meanwhile", bag.step.box:GetText() == "10")
bag.step.box.scripts.OnEnterPressed(bag.step.box)
check("ten", line("Herb Bag").n == 10 and buys() == "11x50 12x56 13x20 14x2", buys())
type_(bag.step.box, "3")
bag.step.box.scripts.OnEscapePressed(bag.step.box)
check("Esc leaves it", line("Herb Bag").n == 10 and bag.step.box:GetText() == "10")
type_(bag.step.box, "0") bag.step.box.scripts.OnEnterPressed(bag.step.box)
check("0 doesn't take it off by accident", line("Herb Bag").n == 10)
type_(bag.step.box, "2") click(bag.step.more)
check("typed, then plus: from what you typed", line("Herb Bag").n == 3, line("Herb Bag").n)
check("title follows", MS.title() == "Herb Bag \195\1513, Potion \195\1512", MS.title())
click(bag.step.less) click(bag.step.less)
check("at one the minus is an x", bag.step.n == 1 and bag.step.less.text:GetText() == "x")
click(bag.step.less)
check("clicking down fast stops at one", line("Herb Bag") ~= nil)
tick = tick + 1
click(bag.step.less)
check("then x takes it off, with what only it needed", todo() == "2 Potion" and buys() == "12x6 14x2", buys())
tick = tick + 1
click(row("Potion").step.less) tick = tick + 1 click(row("Potion").step.less)
check("the last one off: an empty list", MS.list() == nil and #MS.crafts() == 0 and todo() == "" and HB.lastError == nil, HB.lastError)

-- ---- what else is on the list stays
wipe()
local R = { mats = { { 11, 5 }, { 12, 5 }, { 13, 2 } } }
MS.setPart("raid:x", { { 12, 7 } })
MS.addTable({ make = { { 1, 2, "Herb Bag", r = R } }, buy = { { 11, 10 }, { 12, 10 }, { 13, 4 } } })
MS.setCraft(line("Herb Bag"), 6)
check("the raid's seven stay on top", buys() == "11x30 12x37 13x12", buys())
MS.setCraft(line("Herb Bag"), 0)
check("...and are all that's left without the bags", buys() == "12x7" and MS.part("raid:x")[12] == 7, buys())
wipe()
MS.addTable({ make = { { 1, 2, "Herb Bag", r = R } }, buy = { { 11, 10 }, { 12, 10 }, { 13, 4 } } })
MS.dropBuy(13)
MS.setCraft(line("Herb Bag"), 4)
check("a material you took off yourself isn't put back", buys() == "11x20 12x20", buys())
wipe()
MS.addTable({ make = { { 1, 2, "Herb Bag", r = R } }, buy = { { 11, 10 }, { 12, 10 } } })   -- (a pasted list leaves out what vendors sell)
MS.setCraft(line("Herb Bag"), 3)
check("nor one a pasted list left out", buys() == "11x15 12x15", buys())

-- ---- bought already: the list cleared itself, the crafts wait
wipe()
MS.addTable({ make = { { 1, 2, "Herb Bag", r = R } }, buy = { { 11, 10 }, { 12, 10 }, { 13, 4 } } })
HAVE = { [11] = 10, [12] = 10, [13] = 4 }
MS.clear(true)
check("nothing to buy, two bags to make", MS.list() == nil and todo() == "2 Herb Bag")
MS.setCraft(line("Herb Bag"), 3)
check("one more: exactly one bag's worth left to buy", MS.missing(11) == 5 and MS.missing(12) == 5 and MS.missing(13) == 2, buys())
MS.setCraft(line("Herb Bag"), 2)
check("back to two: nothing left to buy", MS.missing(11) == 0 and MS.missing(13) == 0, buys())
MS.clear(true)
MS.addTable({ make = { { 1, 5, "Herb Bag", r = R } }, buy = { { 11, 25 }, { 12, 25 }, { 13, 10 } } })
check("added again from its page: what's in your bags is for the first two", MS.missing(11) == 25 and MS.missing(13) == 10, MS.missing(11))

-- ---- what somebody asked for
wipe()
local ask = { key = "k", who = "Lina", mats = "s", brings = { [12] = true } }
MS.addTable({ make = { { 2, 2, nil, ask } }, buy = { { 14, 2 } } })
HB.go("list") HB.refresh()
check("one somebody asked for has no plus", row("Potion", "Lina") and not row("Potion", "Lina").step.more:IsShown() and not row("Potion", "Lina").step.box:IsShown())
check("...and isn't changed", MS.setCraft(MS.toCraft()[1], 5) == false and todo() == "2 Potion for Lina")
MS.addTable({ make = { { 2, 1 } }, buy = { { 12, 3 }, { 14, 1 } } })
HB.refresh()
check("yours beside hers", todo() == "2 Potion for Lina, 1 Potion" and buys() == "12x3 14x3", buys())
MS.setCraft(line("Potion"), 3)
check("more of yours: hers stays, and she still brings the lotus", todo() == "2 Potion for Lina, 3 Potion" and buys() == "12x9 14x5", buys())
MS.setCraft(line("Potion"), 0)
check("yours off: hers stays", todo() == "2 Potion for Lina" and buys() == "14x2" and MS.crafts()[1].n == 2, buys())

-- ---- a craft with no item of its own, and one nobody knows the recipe of
wipe()
MS.addTable({ make = { { 0, 2, "Enchant Cloak", r = { many = 1, mats = { { 12, 4 } } } }, { 3, 1 } }, buy = { { 12, 8 }, { 11, 9 } } })
HB.refresh()
check("an enchant can be changed too", row("Enchant Cloak").step.more:IsShown() and MS.setCraft(line("Enchant Cloak"), 5) and buys() == "11x9 12x20", buys())
check("...and Buy names what it's for", (MS.forText(12)) == "for Enchant Cloak", MS.forText(12))
check("a recipe Margin doesn't know: no number to change, rather than a wrong list", not row("Robe").step.more:IsShown() and MS.setCraft(line("Robe"), 4) == false and buys() == "11x9 12x20")
MS.setCraft(line("Enchant Cloak"), 0)
check("the enchant off", todo() == "1 Robe" and buys() == "11x9", buys())

-- ---- what you've made takes its own materials off the list (12/29/2026, Zach: "Fix it")
local function bag(n)   -- n bags made: materials gone, bags there
  for _, m in ipairs(R.mats) do HAVE[m[1]] = (HAVE[m[1]] or 0) - n * m[2] end
  HAVE[1] = (HAVE[1] or 0) + n
  fireAll("BAG_UPDATE_DELAYED")
end
wipe()
MS.setPart("raid:x", { { 12, 7 } })
MS.addTable({ make = { { 1, 5, "Herb Bag", r = R } }, buy = { { 11, 25 }, { 12, 25 }, { 13, 10 } } })
HAVE = { [11] = 25, [12] = 10, [13] = 10 }
fireAll("BAG_UPDATE_DELAYED")
check("bought some: the list is as it was", buys() == "11x25 12x32 13x10" and MS.missing(12) == 22 and MS.missing(11) == 0, buys())
bag(2)
check("two of five made: the list is for three and the raid", todo() == "3 Herb Bag" and buys() == "11x15 12x22 13x6", buys())
check("...so there's nothing more to buy than before", MS.missing(11) == 0 and MS.missing(12) == 22 and MS.missing(13) == 0, MS.missing(11) .. " " .. MS.missing(12))
MS.loading = true
HAVE[1] = 0 fireAll("BAG_UPDATE_DELAYED") HAVE[1] = 2
check("just logged in: nothing is counted yet", buys() == "11x15 12x22 13x6", buys())
MS.loading = nil fireAll("BAG_UPDATE_DELAYED")
check("...nor counted twice after", todo() == "3 Herb Bag" and buys() == "11x15 12x22 13x6", todo() .. " " .. buys())
HAVE[1] = 0 fireAll("BAG_UPDATE_DELAYED")
check("the bags sold: still three to make", todo() == "3 Herb Bag" and buys() == "11x15 12x22 13x6")
MS.setCraft(line("Herb Bag"), 4)
check("one more after making some", buys() == "11x20 12x27 13x8", buys())
HAVE[12] = 20 bag(4)
check("all made: only the raid's is left", todo() == "" and buys() == "12x7" and MS.part("raid:x")[12] == 7, todo() .. " " .. buys())

wipe()
MS.addTable({ make = { { 1, 2, "Herb Bag", r = R } }, buy = { { 11, 10 }, { 12, 10 }, { 13, 4 } } })
HAVE = { [11] = 10, [12] = 10, [13] = 4 }
MS.clear(true)
MS.setPart("raid:x", { { 12, 7 } })
bag(2)
check("bought and cleared, then a raid list: making the bags doesn't touch it", buys() == "12x7", buys())
MS.addTable({ make = { { 1, 1, "Herb Bag", r = R } }, buy = { { 11, 5 }, { 12, 5 }, { 13, 2 } } })
check("another bag on top of it", buys() == "11x5 12x12 13x2", buys())
MS.setCraft(line("Herb Bag"), 0)
check("...and off again", buys() == "12x7", buys())

wipe()
MS.addTable({ make = { { 1, 2, "Herb Bag", r = R } }, buy = { { 11, 10 }, { 12, 10 }, { 13, 4 } } })
HAVE = { [11] = 10, [12] = 10, [13] = 4 }
MS.clear(true)
MS.addTable({ make = {}, buy = { { 12, 30 } } })
MS.setCraft(line("Herb Bag"), 1)
check("lotus you put there yourself stays, whatever the waiting bags do", buys() == "12x30", buys())
MS.setCraft(line("Herb Bag"), 3)
check("...and more bags come on top of it", buys() == "11x15 12x45 13x6", buys())

wipe()
MS.addTable({ make = { { 1, 5, "Herb Bag", r = R } }, buy = { { 11, 25 }, { 12, 30 }, { 13, 10 } } })
check("a pasted list that asks for more than its crafts take keeps the rest", buys() == "11x25 12x30 13x10")
d.shop.due = nil   -- a list from before this version
HAVE = { [11] = 25, [12] = 25, [13] = 10 } fireAll("BAG_UPDATE_DELAYED")
bag(1)
check("a list from before: the same", buys() == "11x20 12x25 13x8", buys())
clock = clock + 8 * 86400
check("still on the list after a week: not forgotten", todo() == "4 Herb Bag" and buys() == "11x20 12x25 13x8", todo())
MS.clear(true)
check("...but it is once nothing's left to buy", todo() == "", todo())

wipe()
MS.addTable({ make = { { 2, 2, nil, { key = "k", who = "Lina", mats = "s", brings = { [12] = true } } } }, buy = { { 14, 2 } } })
MS.addTable({ make = { { 2, 3 } }, buy = { { 12, 9 }, { 14, 3 } } })
HAVE = { [14] = 5, [12] = 15 } fireAll("BAG_UPDATE_DELAYED")
HAVE[14], HAVE[12], HAVE[2] = 4, 12, 2 fireAll("BAG_UPDATE_DELAYED")
check("a potion for her made: your own lotus stays on the list", todo() == "1 Potion for Lina, 3 Potion" and buys() == "12x9 14x4", todo() .. " | " .. buys())
MS.dropAsk("k")
check("her request gone: what it still needed goes too", todo() == "3 Potion" and buys() == "12x9 14x3", todo() .. " | " .. buys())
d.shop.due = nil   -- (a list from before this version)
MS.dropCraft(2)
check("crossed off as done: nothing left to buy for it", MS.list() == nil and todo() == "", buys())

-- ---- any order of clicks: the list always covers the crafts exactly
math.randomseed(7)
local ok, why = true, nil
for round = 1, 120 do
  wipe()
  local raid = round % 2 == 0 and 7 or 0
  if raid > 0 then MS.setPart("raid:x", { { 12, raid } }) end
  local made = 0
  for _ = 1, 25 do
    local what, n = math.random(6), math.random(9)
    if what == 1 then MS.addTable({ make = { { 1, n, "Herb Bag", r = R } }, buy = { { 11, 5 * n }, { 12, 5 * n }, { 13, 2 * n } } })
    elseif what == 2 then MS.addTable({ make = { { 2, n } }, buy = { { 12, 3 * n }, { 14, n } } })
    elseif what == 6 then
      local c = line("Herb Bag")
      if c then for _, m in ipairs(R.mats) do HAVE[m[1]] = (HAVE[m[1]] or 0) + m[2] end bag(1) made = made + 1 end
    else local c = MS.toCraft() c = c[math.random(math.max(1, #c))] if c then MS.setCraft(c, what == 5 and 0 or n) end end
    local a, b = line("Herb Bag"), line("Potion")
    a, b = a and a.n or 0, b and b.n or 0
    local want = {}
    for _, x in ipairs({ { 11, 5 * a }, { 12, 5 * a + 3 * b + raid }, { 13, 2 * a }, { 14, b } }) do if x[2] > 0 then want[#want + 1] = x[1] .. "x" .. x[2] end end
    if buys() ~= table.concat(want, " ") then ok, why = false, "round " .. round .. ": " .. buys() .. " instead of " .. table.concat(want, " ") end
  end
end
check("any order of clicks and crafts made: exactly what is left to make takes, and the raid", ok, why)
done()
