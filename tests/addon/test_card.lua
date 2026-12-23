-- Margin's own item card beside the Buy and Sell rows (12/23/2026): what it shows, late item text, following the list,
-- which side it opens on, and that nothing of it stays behind.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginScannerDB.gold.house = "1:113"
MarginPrices.normal = { ["1:113"] = "20520:25682,13444:13904,14047:514,99:50f" }
MarginPrices.hist = { ["1:113"] = "20520:1071:368:1763:8:9628:21319/22503/21199;13444:3959:337:1634:3:8290:21911/22421" }
MarginItems.reset()
local G, W, R = { r = 0, g = 1, b = 0 }, { r = 1, g = 1, b = 1 }, { r = 1, g = 0.125, b = 0.125 }
local U = { r = 0.1176, g = 1, b = 0 }
Enum = Enum or {}
Enum.TooltipDataLineType = { SellPrice = 11 }
local reads, loadingFor = 0, 0
local TEXT = {
  [20520] = { { leftText = "Dark Rune", leftColor = U }, { leftText = "Use: Restores 900 to 1500 mana at the cost of 600 to 1000 life. (2 Min Cooldown)", leftColor = G },
    { leftText = "", type = 11, price = 500 } },
  [13444] = { { leftText = "Major Mana Potion", leftColor = W }, { leftText = "Requires Level 49", leftColor = R }, { leftText = "Use: Restores 1350 to 2250 mana.", leftColor = G } },
  [14047] = { { leftText = "Runecloth", leftColor = W } },
}
C_TooltipInfo = {
  GetItemByID = function(id)
    reads = reads + 1
    if loadingFor > 0 then loadingFor = loadingFor - 1 return { id = id, lines = { { leftText = "Retrieving item information", leftColor = R } } } end
    return TEXT[id] and { id = id, lines = TEXT[id] } or nil
  end,
  GetBagItem = function(b, s)
    if b == 1 and s == 1 then return { id = 7001, lines = { { leftText = "Cloak of the Owl", leftColor = U }, { leftText = "Back", leftColor = W, rightText = "Cloth", rightColor = W }, { leftText = "+7 Intellect", leftColor = W } } } end
    if b == 1 and s == 2 then return { id = 5, lines = { { leftText = "Something else", leftColor = W } } } end
  end,
}
local t = 100
GetTime = function() return t end
local over = true
local function row(entry)
  local r = CreateFrame("Button", nil, UIParent)
  r.entry = entry
  r.IsVisible = function() return true end
  r.IsMouseOver = function() return over end
  r.GetEffectiveScale = function() return 0.9 end
  r.GetRight = function() return 500 end
  return r
end
UIParent.GetEffectiveScale = function() return 0.9 end
UIParent.GetRight = function() return 1600 end
local IT, BQ, SQ = MarginItems, MarginBuyQueue, MarginSellQueue
local C
local function vals() local o = {} for _, r in ipairs(C.rows) do if (r.label.text or "") ~= "" then o[#o + 1] = r.label.text .. "=" .. tostring(r.value.text):gsub("|T.-|t", "$"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end end return table.concat(o, "; ") end
local function texts() local o = {} for _, l in ipairs(C.lines) do if l.left.shown then o[#o + 1] = l.left.text end end return table.concat(o, " / ") end
local function tick(s) t = t + s C.scripts.OnUpdate(C, s) end

-- Buy
MarginHouse.setLow(20520, 24100)
local r = row({ id = 20520, need = 9, want = 10 })
IT.card(r, BQ.cardInfo)
C = IT.cardFrame()
check("Buy: shown beside the row", C and C.shown and C.point and C.point[1] == "LEFT" and C.point[2] == r)
check("Buy: its name in its quality", C.name.text == "|cff1eff00Dark Rune|r", C.name.text)
check("Buy: what it does, without the vendor price", texts() == "Use: Restores 900 to 1500 mana at the cost of 600 to 1000 life.\n(2 Min Cooldown)", texts())
check("Buy: cheapest, usual, sold a day, have", vals() == "Cheapest now=2$ 41$; Usual price=2$ 56$; Sold a day=1,071; You have=1 of 10", vals())
local n = reads
tick(0.2) tick(0.2) tick(0.2)
check("read once, not on every draw", reads == n, reads - n)
-- the list moved up: another item in this row
r.entry = { id = 13444, need = 5, want = 5 }
tick(0.1)
check("follows the list at once", C.name.text:find("Major Mana Potion", 1, true) ~= nil and vals():find("0 of 5", 1, true) ~= nil, C.name.text)
check("two lines of text now", texts():find("Requires Level 49", 1, true) ~= nil)
over = false tick(0.1)
check("mouse gone: gone", not C.shown)
over = true
-- text that arrives late
loadingFor = 2
r.entry = { id = 14047, need = 5, want = 5 }
IT.card(r, BQ.cardInfo)
check("while the game fetches it: that line isn't shown, there's still a name", texts() == "" and (C.name.text or "") ~= "" and not C.name.text:find("Retrieving", 1, true), C.name.text)
tick(0.6) tick(0.6)
check("its name once it's there, no empty text", C.name.text == "|cffffffffRunecloth|r" and texts() == "", C.name.text)
check("no sold a day when the file doesn't have it", not vals():find("Sold", 1, true), vals())
check("not seen yet", vals():find("Cheapest now=...", 1, true) == 1, vals())
-- an item with no price anywhere
r.entry = { id = 424242, need = 1, want = 1 }
IT.card(r, BQ.cardInfo)
check("nothing known: still a card", C.shown and vals() == "Cheapest now=...; You have=0 of 1", vals())
IT.cardHide(row({ id = 1 }))
check("another row's leave doesn't close it", C.shown)
IT.cardHide(r)
check("its own does", not C.shown)
tick(0.2)
check("stays closed", not C.shown)

-- Sell
local e = { id = 13444, count = 15, each = 13600, bag = 0, slot = 3 }
SQ.priceFor = function() return 13600 end
local s = row(e)
IT.card(s, SQ.cardInfo)
check("Sell: price, usual, sold a day, after the cut", vals() == "You post each at=~1$ 36$; Usual price=1$ 39$; Sold a day=3,959; All 15, after the 5% cut=~19$ 38$", vals())
s.entry = { id = 7001, count = 1, each = 13600, bag = 1, slot = 1 }
IT.card(s, SQ.cardInfo)
check("gear: that piece's own name and stats", C.name.text:find("Cloak of the Owl", 1, true) and texts() == "Back / +7 Intellect" and C.lines[1].right.text == "Cloth", texts())
check("one of it", vals():find("You post it at=~1$ 36$; After the 5% cut=~1$ 29$", 1, true) == 1, vals())
s.entry = { id = 13444, count = 2, each = 13600, bag = 1, slot = 2 }
IT.card(s, SQ.cardInfo)
check("the slot holds something else now: the item's own text", texts():find("Requires Level 49", 1, true) ~= nil, texts())
MarginAuction.cut = function() return 0.15 end
s.entry = { id = 13444, count = 3, each = 13600, bag = 0, slot = 3 }
IT.card(s, SQ.cardInfo)
check("Blackwater's bigger cut", vals():find("after the 15% cut=~3$ 46$", 1, true) ~= nil, vals())

-- known here: no "~"
MarginHouse.setLow(13444, 13700)
IT.card(s, SQ.cardInfo)
check("looked up here: exact", vals():find("~", 1, true) == nil or not SQ.fresh(13444), vals())
-- a cooldown that fits on the line it's on stays there
do
  local l = C.lines[1].left
  l.GetStringHeight = function(f) return f.text:find("\n", 1, true) and 26 or 13 end
  r.entry = { id = 20520, need = 1, want = 1 }
  IT.card(r, BQ.cardInfo)
  check("cooldown as it came when a line of its own takes more room", texts() == TEXT[20520][2].leftText, texts())
  -- a font that can't be measured yet: laid out again half a second later
  local tall, high = 0, nil
  C.SetHeight = function(_, h) high = h end
  l.GetStringHeight = function() return tall end
  r.entry = { id = 13444, need = 1, want = 1 }
  IT.card(r, BQ.cardInfo)
  local before = high
  tall = 40 tick(0.6)
  check("measured again when it couldn't be at first", high == before + 27, before .. " " .. high)
  l.GetStringHeight = nil
end

-- no room on the right: the other side; its size follows the window's
s.GetRight = function() return 1500 end
s.GetEffectiveScale = function() return 1.35 end
local scale
C.SetScale = function(_, v) scale = v end
IT.card(s, SQ.cardInfo)
check("no room: on the left", C.point[1] == "RIGHT" and C.point[2] == s)
check("as big as the window", math.abs(scale - 1.5) < 0.001, scale)
-- an entry that goes away under the mouse
s.entry = nil tick(0.2)
check("the row emptied: gone", not C.shown)
IT.card(s, SQ.cardInfo)
check("an empty row opens nothing", not C.shown)
-- with a controller the mouse is somewhere else: the card stays until the D-pad leaves the row (12/23/2026)
do
  local r = row({ id = 13444, count = 15, each = 13600, bag = 0, slot = 8 })
  over = false
  IT.card(r, SQ.cardInfo) tick(0.2) tick(1)
  check("reached with a controller: it stays", C.shown)
  IT.cardHide(r)
  check("and goes as the D-pad leaves", not C.shown)
  over = true
  IT.card(r, SQ.cardInfo) tick(0.2)
  over = false tick(0.2)
  check("with the mouse it still goes by itself", not C.shown)
  over = true
end
-- a client without the tooltip data still gets the prices
C_TooltipInfo = nil
s.entry = { id = 13444, count = 15, each = 13600, bag = 0, slot = 9 }
IT.card(s, SQ.cardInfo)
check("no item text in this client: prices still", C.shown and texts() == "" and vals():find("You post each at", 1, true) == 1, vals())
done()
