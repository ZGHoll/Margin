-- Watching (12/29/2026): items with a price of your own, what's under it first, the Scan bar's line and the login line.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local A = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
local clicked
hooksecurefunc = function(name, fn) if name == "HandleModifiedItemClick" then clicked = fn end end
HandleModifiedItemClick = function() end
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginRaidList", "MarginRequests", "MarginWatch" }) do dofile(A .. f .. ".lua") end
fireAll("PLAYER_LOGIN")
local W, HB, IT = MarginWatch, MarginHub, MarginItems
local g = MarginGold.db()
g.house, g.startDone, MarginHouse.detected = "1:113", true, "1:113"
local function plain(t) return (tostring(t or ""):gsub("|T[^|]*|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- what you type
for t, c in pairs({ ["6g 50s"] = 65000, ["6.5"] = 65000, ["6 50"] = 65000, ["38s"] = 3800, ["1g2s3c"] = 10203, ["12G"] = 120000, ["6,5"] = 65000, ["45c"] = 45 }) do
  check("typed: " .. t, W.parse(t) == c, W.parse(t))
end
check("not a price", W.parse("") == nil and W.parse("abc") == nil and W.parse("0") == nil and W.parse("1 2 3 4") == nil)

local NOW_AT = { [1] = 66400, [2] = 4321, [3] = 90, [4] = 250000 }
IT.today = function(id) return NOW_AT[id] end
MarginAuction.normal = function(id) return id == 5 and 777 or nil, "rough" end
IT.names = function()
  return { { id = 1, q = 2, name = "Black Lotus", low = "black lotus" }, { id = 2, q = 1, name = "Dreamfoil", low = "dreamfoil" }, { id = 3, q = 1, name = "Lotus Tea", low = "lotus tea" },
    { id = 4, q = 2, name = "Arcanite Bar", low = "arcanite bar" }, { id = 6, q = 1, name = "Lotus Ghost", low = "lotus ghost" } }
end
IT.name = function(id) for _, e in ipairs(IT.names()) do if e.id == id then return e.name, e.q end end return "Item " .. id, 1 end
check("starts 10% under today's price, whole silver", W.add(1) and W.entry(1)[2] == 59700)
check("under a silver: copper", W.add(3) and W.entry(3)[2] == 81)
check("twice is once", W.add(1) and #W.list() == 2)
check("no price: can't be watched", W.add(6) == false and #W.list() == 2)
W.set(1, 70000)
check("under your price", W.hits() == 1 and W.bar() == "1 you watch is cheap now")
W.set(3, 100) W.set(2, 5000)
check("two of them, and one not on the list changes nothing", W.hits() == 2 and W.bar() == "2 you watch are cheap now" and #W.list() == 2)
NOW_AT[1] = 80000 GT = (GT or 0) + 10
if GetTime() < 5 then GetTime = function() return GT end end
W.hitsAt = nil
check("the price moved on", W.hits() == 1)
NOW_AT[1] = 66400 W.changed()
g.house = "1:114"
check("each auction house has its own list", #W.list() == 0)
g.house = "1:113" W.changed()

-- by name
local f = W.find("lotus")
check("found: a whole word in front, what has no price left out", #f == 2 and f[1] == 3 and f[2] == 1)
check("one letter finds nothing, a link does", #W.find("l") == 0 and W.find("|Hitem:4:0|h[x]|h")[1] == 4)

-- the login line
local said = {}
for _, x in ipairs(MarginHome.loginParts()) do said[x[1]] = x[3] end
check("said at login", said.watch == "2 items you watch are under your price.")

-- the page
W.add(2)
HB.open("watch")
local p = HB.pages.watch.frame
check("what's under its price on top, then the closest", p.rows[1].id == 3 and p.rows[2].id == 1 and p.rows[3].id == 2 and not p.rows[4]:IsShown())
check("away from the auction house: said, no Buy", not p.rows[1].buy:IsShown() and plain(p.rows[1].togo:GetText()) == "cheap now" and plain(p.rows[3].togo:GetText()):find("to go") ~= nil)
check("seen: the Scan bar goes back to its own words", W.bar() == nil)
W.set(2, 5000)
check("...until another one is", W.bar() == "3 you watch are cheap now")
W.set(2, 3800) HB.refresh()
AuctionHouseFrame = CreateFrame("Frame") AuctionHouseFrame:Show()
local tab, first
MarginAuction.pickTab = function(k) tab = k end
MarginBuyQueue = MarginBuyQueue or {} MarginBuyQueue.first = function(id) first = id end
MarginShop.owned = function(id) return id == 1 and 4 or 0 end
HB.refresh()
check("at the auction house: Buy", p.rows[2].buy:IsShown() and not p.rows[3].buy:IsShown())
p.rows[2].buy.scripts.OnClick(p.rows[2].buy)
check("Buy: one more than you have, on the Buy tab, first", tab == "buy" and first == 1 and MarginShop.missing(1) == 1)
p.rows[2].buy.scripts.OnClick(p.rows[2].buy)
check("pressed again: still one", MarginShop.missing(1) == 1)
-- your price: click, type, Enter
p.rows[2].price.scripts.OnClick(p.rows[2].price)
local box = p.rows[2].type
check("its box opens with the price in it", box:IsShown() and box:GetText() == "7g" and not p.rows[2].price:IsShown())
box:SetText("6g") box.scripts.OnEnterPressed(box)
check("Enter keeps it", W.entry(1)[2] == 60000 and not p.edit)
HB.refresh()
local r
for _, b in ipairs(p.rows) do if b.id == 1 then r = b end end
r.price.scripts.OnClick(r.price) r.type:SetText("1g") r.type.scripts.OnEscapePressed(r.type)
check("Esc doesn't", W.entry(1)[2] == 60000 and r.price:IsShown())
r.price.scripts.OnClick(r.price) r.type:SetText("hello") r.type.scripts.OnEnterPressed(r.type)
check("nonsense changes nothing", W.entry(1)[2] == 60000)
-- adding by name, and by shift+click
p.name:SetText("arcanite") p.look()
check("its best match beside the box", p.hits[1].id == 4 and p.hits[1]:IsShown() and not p.hits[2]:IsShown() and not p.about:IsShown())
p.name.scripts.OnEnterPressed(p.name)
check("Enter adds it, its price open", W.entry(4) ~= nil and p.edit and p.edit.id == 4 and p.name:GetText() == "")
p.edit.box.scripts.OnEnterPressed(p.edit.box)
W.remove(4) HB.refresh()
p.name.HasFocus, p.IsVisible = function() return true end, function() return true end
clicked("|cff1eff00|Hitem:4:0:0|h[Arcanite Bar]|h|r")
check("shift+click adds it too", W.entry(4) ~= nil)
if p.edit then p.edit.box.scripts.OnEscapePressed(p.edit.box) end
p.name.HasFocus = function() return false end
W.remove(4)
clicked("|cff1eff00|Hitem:4:0:0|h[Arcanite Bar]|h|r")
check("...only while the box has the cursor", W.entry(4) == nil)
HB.refresh()
p.rows[1].scripts.OnClick(p.rows[1], "RightButton")
check("right-click stops watching", W.entry(3) == nil and #W.list() == 2)
HB.open("home") HB.open("watch", 2)
check("from an item's page: its price open", p.edit and p.edit.id == 2)
p.edit.box.scripts.OnEscapePressed(p.edit.box)
W.remove(1) W.remove(2) HB.refresh()
check("nothing yet: says how, and what to start with", p.none:IsShown() and p.none.title:GetText() == "Nothing watched yet" and not p.box:IsShown() and not p.foot:IsShown())
for i = 10, 80 do NOW_AT[i] = 1000 W.add(i) end
check("fifty at most", #W.list() == 50)
HB.refresh()
p.box.scripts.OnMouseWheel(p.box, -1)
check("the wheel goes on", p.first == 2 and (p.box.note:GetText() or ""):find("^2%-") ~= nil)
check("a thousand with a comma, and one and a half", W.parse("1,000g") == 10000000 and W.parse("1,500,000") == nil or W.parse("1,000g") == 10000000 and W.parse("1,5g") == 15000)
check("...", W.parse("1,5g") == 15000 and W.parse("12,345") == 123450000 and W.parse("2,50") == 25000, W.parse("2,50"))
done()
