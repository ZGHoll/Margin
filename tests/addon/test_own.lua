-- Margin Tools: crafts with a material nobody can sell you (Persuader's Skin of Shadow) show, with a footnote that names it
-- (Zach, 01/01/2027: "ensure the recipes will still show, but we can just add a footnote that says it also needs X item").
dofile((arg and arg[0] or ""):match("^(.*[/\\])") and (arg[0]:match("^(.*[/\\])") .. "setup.lua") or "tests/addon/setup.lua")
local A = (ROOT and ROOT .. "/addon/MarginScanner/") or ADDON
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginRaidList", "MarginRequests", "MarginLevels", "MarginLevel", "MarginHubLevel" }) do dofile(A .. f .. ".lua") end
local HB, IT, LV = MarginHub, MarginItems, MarginLevel
local d = MarginGold.db()
d.startDone, d.house = true, "1:113"
local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local SKIN, RUNE = 12753, 12662

-- the same items as the website's
do
  local h = io.open((arg[0]:match("^(.*)/tests/") or ".") .. "/data/recipe_fixes.json")
  local t = h and h:read("a") or ""
  if h then h:close() end
  local part, site, wrong = t:match('"bound": (%b{})') or "", 0, {}
  for id in part:gmatch('"(%d+)":') do site = site + 1 if not IT.own(tonumber(id)) then wrong[#wrong + 1] = id end end
  local src = io.open(A .. "MarginItems.lua"):read("a"):match("local OWN = (%b{})") or ""
  local _, mine = src:gsub("%[%d+%]", "")
  check("the same materials as on the website (data/recipe_fixes.json)", site > 5 and mine == site and #wrong == 0, mine .. " here, " .. site .. " there, missing: " .. table.concat(wrong, " "))
end

local normal, name, hist, today, stocked = MarginAuction.normal, IT.name, IT.hist, IT.today, MarginVendor and MarginVendor.stocked
local P = { [12360] = 200000, [22384] = 6400000, [22383] = 4700000, [501] = 1000, [777] = 90000, [778] = 3000000 }
MarginAuction.normal = function(id) if P[id] then return P[id], "solid" end end
IT.today = function() end
IT.hist = function(id) return { sold = id == 22384 and 8 or 1, line = {} } end
IT.name = function(id) return ({ [22384] = "Persuader", [22383] = "Sageblade", [12360] = "Arcanite Bar", [SKIN] = "Skin of Shadow", [RUNE] = "Demonic Rune" })[id] or "Thing " .. id, 4 end
if MarginVendor then MarginVendor.stocked = function(id) if id == RUNE then return 2400 end end end

check("never at a price no vendor asks", IT.cost(RUNE) == nil and IT.cost(12360) == 200000)
check("the footnote names them", IT.alsoNeeds({ { 12360, 10 }, { SKIN, 2 }, { RUNE, 1 } }) == "also needs 2 Skin of Shadow and Demonic Rune", tostring(IT.alsoNeeds({ { SKIN, 2 } })))
check("and for three of them", IT.alsoNeeds({ { SKIN, 2 } }, 2, 3) == "also needs 6 Skin of Shadow")
check("nothing to say: nil", IT.alsoNeeds({ { 12360, 10 } }) == nil and IT.alsoNeeds(nil) == nil)

-- Crafting > Crafts: yours, and the price file's
local B, keep = MarginPrices.best["1:113"], nil
keep = { d.recipes, B and B.crafts }
d.recipes = { [MarginBags.who()] = { Blacksmithing = "22384=1:12360*10+" .. SKIN .. "*2|22383=1:12360*10|778=1:12360*10+" .. SKIN .. "*1|777=1:501*1+888*1" } }
MarginPrices.best["1:113"] = B or {}
MarginPrices.best["1:113"].crafts = { { "Persuader", 4080000, "Blacksmithing", 300, 4, 22384, 2000000, 6080000, { { 12360, "Arcanite Bar", 10, 2000000 }, { SKIN, "Skin of Shadow", 2, 0 } }, 80 } }
if MarginHouse then MarginHouse.rev = (MarginHouse.rev or 0) + 1 end
HB.open("crafts") HB.refresh(true)
check("no error", HB.lastError == nil, HB.lastError)
local p = HB.pages.crafts.frame
local got = {}
for _, r in ipairs(p.M.data) do got[#got + 1] = plain(r.name) end
check("yours has it, and not one with a material that just has no price now", table.concat(got, ",") == "Persuader,Sageblade,Thing 778", table.concat(got, ","))
check("worked out here, not in the price file: the footnote, and nothing counted for the skin", plain(p.M.data[3].sub):find("also needs Skin of Shadow", 1, true) ~= nil and HB.yourCrafts()[3][7] == 2000000, plain(p.M.data[3].sub) .. " " .. tostring(HB.yourCrafts()[3][7]))
check("your row says what else it needs", plain(p.M.data[1].sub):find("also needs 2 Skin of Shadow", 1, true) ~= nil and plain(p.M.data[2].sub):find("also needs", 1, true) == nil, plain(p.M.data[1].sub))
check("so does the price file's", plain(p.L.data[1].sub):find("also needs 2 Skin of Shadow", 1, true) ~= nil, plain(p.L.data[1].sub))
check("the opening screen's number is one you can buy everything for", plain(HB.LIVE.crafting()):find("247", 1, true) ~= nil or plain(HB.LIVE.crafting()):find("246", 1, true) ~= nil, plain(HB.LIVE.crafting()))

-- its page
HB.open("craft", "Persuader")
local c = HB.pages.craft.frame
check("its page: the material can't be traded", plain(c.L.data[2].value) == "can't be traded" and plain(c.L.data[1].value) ~= "no price", plain(c.L.data[2].value))
check("and the footnote is by what you make", plain(c.T.data[3].sub) == "also needs 2 Skin of Shadow", plain(c.T.data[3].sub))

-- a recipe's tooltip
do
  local r = { item = 22384, many = 1, mats = { { 12360, 10 }, { SKIN, 2 } }, from = 1, learn = 300 }
  local cost, get, missing = LV.sums(r)
  check("its tooltip: no \"has no price\" for it", cost == 2000000 and get and missing == 0, missing)
  local _, _, other = LV.sums({ item = 22384, many = 1, mats = { { 12360, 1 }, { 888, 1 } } })
  check("one that really has no price still says so", other == 1, other)
end

-- the shopping list
MarginShop.clear()
MarginShop.addTable({ make = {}, buy = { { 12360, 10 }, { SKIN, 2 } } })
HB.open("list")
local said
for _, r in ipairs(HB.pages.list.frame.B.data) do if r.item == SKIN then said = plain(r.value) end end
check("Shopping list: can't be traded, not \"none listed\"", said == "can't be traded", said)
local asked = false
for _, x in ipairs(MarginBuyQueue and MarginBuyQueue.queue() or {}) do asked = asked or x.id == SKIN end
check("the Buy window doesn't look for it", not asked)
MarginShop.clear()
check("no error at the end", HB.lastError == nil, HB.lastError)
d.recipes = keep[1]
if B then B.crafts = keep[2] end
MarginAuction.normal, IT.name, IT.hist, IT.today = normal, name, hist, today
if MarginVendor then MarginVendor.stocked = stocked end
done()
