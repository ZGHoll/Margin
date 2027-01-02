-- Your bags, one answer each (12/29/2026): what goes where, the page, and the vendor's one click.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local A = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginHubBags", "MarginHubNext", "MarginRaidList", "MarginRequests" }) do dofile(A .. f .. ".lua") end
fireAll("PLAYER_LOGIN")
local MB, MV, HB, MA, DQ = MarginBags, MarginVendor, MarginHub, MarginAuction, MarginDEQueue
local d = MarginGold.db()
d.house = "1:113"
MarginHouse.detected = "1:113"
-- name, quality, vendor, class, auction house price
local I = { [101] = { "Runecloth", 1, 200, 7, 5000 }, [102] = { "Broken Fang", 0, 120, 7 }, [103] = { "Old Leather Belt", 1, 900, 4, 700 }, [104] = { "Heavy Runecloth Bandage", 1, 1500, 0, 800 },
  [105] = { "Blue Sword", 3, 9000, 2, 5000 }, [2901] = { "Mining Pick", 1, 81, 2, 50 }, [106] = { "Rune Thread", 1, 1250, 7, 900 }, [107] = { "Unpriced Thing", 1, 400, 7 },
  [108] = { "Green Belt", 2, 3000, 4, 6000 }, [109] = { "Felcloth", 1, 500, 7, 20000 }, [110] = { "Cheap Dust", 1, 0, 7, 20 }, [111] = { "Gray Sword", 0, 2500, 2 } }
local info = function(x) local id = tonumber(x) or tonumber(tostring(x):match("item:(%d+)")) local i = I[id] if not i then return nil end
  return i[1], "|Hitem:" .. id .. "|h[x]|h", i[2], 50, 1, "", "", 20, "", "i" .. id, i[3], i[4] end
C_Item.GetItemInfo, GetItemInfo = info, info
C_Item.GetItemNameByID = function(id) return I[id] and I[id][1] end
C_Item.GetItemQualityByID = function(id) return I[id] and I[id][2] or 1 end
MA.normal = function(id) return I[id] and I[id][5] or nil, "solid" end
MarginPrices.stock = "106:5000"
local BAG = {}
local function put(id, n, more) local s = { itemID = id, stackCount = n or 1, quality = I[id][2], hyperlink = "|Hitem:" .. id .. "|h[x]|h" } for k, v in pairs(more or {}) do s[k] = v end BAG[#BAG + 1] = s end
local used = {}
C_Container = { GetContainerNumSlots = function(b) return b == 0 and #BAG or 0 end, GetContainerItemInfo = function(b, s) return b == 0 and BAG[s] or nil end,
  UseContainerItem = function(b, s) used[#used + 1] = BAG[s].itemID BAG[s] = false end }
local knows = false
DQ.knowsDE = function() return knows end
DQ.scan = function() local q = {} for s, i in ipairs(BAG) do if i and i.itemID == 108 then q[1] = { id = 108, bag = 0, slot = s, de = 7000 } end end return q, {} end
local function names(g) local t = {} for _, e in ipairs(g) do t[#t + 1] = I[e.id][1] .. (e.count > 1 and " " .. e.count or "") end return table.concat(t, ", ") end

put(101, 20) put(102, 5) put(103) put(104, 10) put(105) put(2901) put(106, 5) put(107) put(108) put(109, 2) put(110, 3) put(111) put(102, 3, { isBound = true }) put(101, 10)
local a = MB.answers()
check("sell: what brings more there, stacks together, most first", names(a.sell) == "Runecloth 30, Felcloth 2, Green Belt", names(a.sell))
check("...after the cut", a.sell[1].value == 4750 * 30 and a.sell.total == 4750 * 30 + 19000 * 2 + 5700, a.sell.total)
check("vendor: gray, and what the auction house pays less for", names(a.vendor) == "Gray Sword, Old Leather Belt, Broken Fang 5", names(a.vendor))
check("never what you use, blues, tools, soulbound or what has no price", a.vendor.total == 2500 + 900 + 600, a.vendor.total)
check("an enchanter only: disenchant", #a.de == 0)
knows = true a = MB.answers()
check("an enchanter: the green goes to dust", names(a.de) == "Green Belt" and not names(a.sell):find("Belt"), names(a.de))
check("the total is all three", a.total == a.sell.total + a.de.total + a.vendor.total and a.stacks == 7 and a.unsure == 6, a.stacks .. " " .. a.unsure)
do   -- today's price counts, as on the item's own page; a dip never sends anything to a vendor
  local now, today = {}, MarginItems.today
  MarginItems.today = function(id) return now[id] end
  local function val(id) for _, k in ipairs({ "sell", "vendor" }) do for _, e in ipairs(MB.answers()[k]) do if e.id == id then return k, e.value / e.count end end end end
  now[101] = 4000 local k, v = val(101) check("today's price, after the cut", k == "sell" and v == 3800, v)
  now[101] = 40000 k, v = val(101) check("one odd listing far above the usual: the usual price", v == 4750, v)
  now[101] = 100 k, v = val(101) check("a dip under what a vendor pays: kept for its usual price", k == "sell" and v == 4750, tostring(k) .. v)
  now[101] = nil now[103] = 1050 k = val(103) check("usually under the vendor, more today: sell", k == "sell", k)
  MarginItems.today = today
end
-- what vendors always stock isn't offered back to them
local keep = MarginPrices.stock MarginPrices.stock = "106:5000,103:4500"
check("bought from a vendor on purpose: left alone", not names(MB.answers().vendor):find("Leather"))
MarginPrices.stock = keep
-- the shopping list
MarginShop.addTable({ make = {}, buy = { { 109, 5 }, { 101, 12 } } })
a = MB.answers()
check("your list: what it needs is kept, the rest still sells", names(a.keep) == "Runecloth 12, Felcloth 2" and names(a.sell) == "Runecloth 18", names(a.keep) .. " | " .. names(a.sell))
check("counted", a.keep.list == 2 and a.keep.raid == 0)
MarginSellQueue.forgetList()
do
  local bl = MA.bagList
  MA.bagList = function() return { { id = 109, value = 9 }, { id = 108, value = 8 }, { id = 101, value = 7 }, { id = 103, value = 6 } } end
  local t = {} for _, e in ipairs(MarginSellQueue.queue()) do t[#t + 1] = e.id .. (e.needed and "*" or "") end
  check("on Sell they come last, and say so", table.concat(t, " ") == "108 103 109* 101*", table.concat(t, " "))
  MA.bagList = bl
end
MarginShop.clear()
MarginSellQueue.forgetList()

-- the page
HB.open("bags")
local p = HB.pages.bags.frame
local function plain(f) return (tostring(f.text or ""):gsub("|T[^|]*|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
check("four groups for an enchanter", p.g[1].shown and p.g[2].shown and p.g[3].shown and p.g[4].shown)
check("says how many stacks", plain(p.h.sub) == "7 stacks sorted, 6 left alone (no price, or yours to use)", plain(p.h.sub))
local s = p.g[3].slots[1]
check("an icon a thing", s.shown and s.entry.id == 111 and p.g[3].slots[3].entry.id == 102 and plain(p.g[3].slots[3].n) == "5")
s.scripts.OnClick(s, "RightButton")
check("right-click: always kept, the same list as Never", d.neverSell[111] == true and p.g[3].slots[1].entry.id == 103 and p.g[4].slots[1].entry.id == 111)
local k = p.g[4].slots[1]
k.scripts.OnClick(k, "RightButton")
check("again: let go", not d.neverSell[111] and p.g[3].slots[1].entry.id == 111)
p.g[1].slots[1].scripts.OnClick(p.g[1].slots[1], "LeftButton")
check("click: its price page", HB.current() == "item" and select(2, HB.current()) == 101)
HB.back()
p.g[1].go.scripts.OnClick(p.g[1].go)
check("away from the auction house: what each would go for", HB.current() == "bagsell" and #HB.pages.bagsell.frame.L.data == 2, HB.current())
HB.back()
local picked = MA.pickTab
AuctionHouseFrame = CreateFrame("Frame") AuctionHouseFrame:Show()
local tab MA.pickTab = function(t) tab = t end
p.g[1].go.scripts.OnClick(p.g[1].go)
check("at the auction house: Sell", tab == "sell" and HB.current() == "bags")
MA.pickTab = picked AuctionHouseFrame = nil
local q = DQ.open local did DQ.open = function() did = true end
p.g[2].go.scripts.OnClick(p.g[2].go) DQ.open = q
check("the disenchant queue", did == true)
knows = false HB.refresh()
check("not an enchanter: three groups", not p.g[2].shown and p.g[1].shown and p.g[4].shown)
local was = BAG BAG = {} fireAll("BAG_UPDATE_DELAYED")
check("empty bags: says so, no buttons", plain(p.h.sub) == "Nothing to sort" and not p.g[1].go.shown and not p.g[1].slots[1].shown, plain(p.h.sub))
BAG = was HB.refresh()

-- at a vendor
MerchantFrame = CreateFrame("Frame") MerchantFrame:Show()
GetMerchantNumItems = function() return 0 end
MV.setSells(false) fireAll("MERCHANT_SHOW")
local bar = MarginToolsVendorBar
check("switched off: no bar", not (bar and bar.shown))
MV.setSells(true)
bar = MarginToolsVendorBar
check("one line: what's to sell and for how much", bar.shown and bar.sell.shown and not bar.btn.shown and plain(bar.sellText):find("^3 things to sell, "), plain(bar.sellText))
bar.sell.scripts.OnClick(bar.sell)
table.sort(used)
check("one click sells those and nothing else", table.concat(used, " ") == "102 103 111", table.concat(used, " "))
check("says what it brought", plain(bar.sellText):find("^Sold 3 things for") and not bar.sell.shown, plain(bar.sellText))
-- a vendor who refuses: nothing claimed
BAG = {} for _ = 1, 15 do put(102, 5) end
used = {} C_Container.UseContainerItem = function(_, sl) used[#used + 1] = sl end
fireAll("MERCHANT_CLOSED") fireAll("MERCHANT_SHOW")
bar.sell.scripts.OnClick(bar.sell)
check("at most 12 a click, so all of it can be bought back", #used == 12, #used)
check("refused: doesn't say it sold", not plain(bar.sellText):find("Sold"), plain(bar.sellText))
-- an item that moved since the bar was drawn isn't sold by mistake
BAG[1] = { itemID = 105, stackCount = 1 } used = {}
bar.sell.scripts.OnClick(bar.sell)
local hit = false for _, sl in ipairs(used) do if sl == 1 then hit = true end end
check("only what's still there", not hit and #used == 12)
fireAll("MERCHANT_CLOSED")
check("closed: the bar goes", not bar.shown)
-- a click at a vendor sells whole stacks: never one your list needs part of (12/29/2026)
do
  BAG = {} MarginShop.clear() put(103, 20)
  check("nothing needs it: to the vendor", #MB.toVendor() == 1)
  MarginShop.addTable({ make = {}, buy = { { 103, 12 } } })
  local a = MB.answers()
  check("the list needs 12 of those 20: none of that stack goes", #MB.toVendor() == 0 and #a.vendor == 0 and a.keep[1].count == 12)
  put(103, 5)
  local v = MB.toVendor()
  check("a stack it doesn't need still does", #v == 1 and v[1].n == 5, #v)
  MarginShop.clear()
  local was = MA.normal
  MA.normal = function(id) return I[id] and I[id][5] or nil, "rough" end
  check("a rough price sends nothing to a vendor", #MB.toVendor() == 0)
  MA.normal = was
  d.inv, d.purse, d.skills = { ["Bram Stone-X"] = {} }, { ["Bram Stone-X"] = 5, ["Lina-X"] = 7 }, { ["Bram Stone-X"] = "Cooking:1" }
  MB.command("forget Bram Stone")
  if d.inv["Bram Stone-X"] then MB.command("forget Bram Stone-X") end
  check("a character forgotten is out of the goal too", d.inv["Bram Stone-X"] == nil and d.purse["Bram Stone-X"] == nil and d.purse["Lina-X"] == 7 and d.skills["Bram Stone-X"] == nil)
end
done()
