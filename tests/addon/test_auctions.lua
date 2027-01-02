-- Your auctions, all of them (12/23/2026, Zach: "We need to show ALL auctions in the auctions tab, not just undercuts"):
-- undercut ones first, then the rest; any row can be put on the Cancel button; it's grey while the house is busy.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginScannerDB.gold.house = "1:113"
local MU, MA, S = MarginUndercut, MarginAuction, MarginUndercut.state
SELL:Hide()
local T, ready = 5000, true
GetTime = function() return T end
local AH = C_AuctionHouse
AH.IsThrottledMessageSystemReady = function() return ready end
local OWN, asked, gone, looks = {}, 0, {}, {}
local function auction(id, item, qty, price, more)
  local a = { auctionID = id, itemKey = { itemID = item }, status = 0, quantity = qty, buyoutAmount = price, timeLeftSeconds = 7200 }
  for k, v in pairs(more or {}) do a[k] = v end
  return a
end
AH.GetNumOwnedAuctions = function() return #OWN end
AH.GetOwnedAuctionInfo = function(i) return OWN[i] end
AH.GetItemKeyInfo = function() return { isCommodity = true } end
AH.QueryOwnedAuctions = function() asked = asked + 1 end
AH.SendSearchQuery = function(k) looks[#looks + 1] = k.itemID end
AH.CancelAuction = function(id) gone[#gone + 1] = id end
C_Item.GetItemNameByID = function(id) return "Thing " .. id end
AUCTIONS = CreateFrame("Frame")
AuctionHouseFrame.AuctionsFrame = AUCTIONS
AUCTIONS:Hide()
BAGS = { [0] = {} }
MarginHouse.detected, MarginHouse.how = "1:113", "saved"

for i = 1, 12 do OWN[i] = auction(100 + i, 60000 + i, 1, i * 1000) end   -- 10s to 1g 20s
OWN[13] = auction(113, 60001, 2, 1000)                                  -- a second stack of the first
OWN[14] = auction(114, 60050, 20, 30000, { status = 1 })                -- sold
OWN[15] = auction(115, 60060, 1, 0, { bidAmount = 500 })                -- no buyout, only bids
local function answer(id, cheapest, mine)
  LISTINGS[id] = { { unitPrice = cheapest, quantity = 5, numOwnerItems = mine and 5 or 0 } }
  fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", id)
end
local W
local function tick(sec) T = T + (sec or 0.1) MU.tick() end
local function shown() local n = 0 for _, r in ipairs(W.rows) do if r.shown then n = n + 1 end end return n end
local function ids() local t = {} for _, r in ipairs(W.rows) do if r.shown then t[#t + 1] = r.entry.id - 60000 end end return table.concat(t, " ") end
local function text(f) return (tostring(f.text):gsub("|T[^|]*|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- opened with nothing to sell or buy: the list, but the house is left to you (you may be about to search)
fireAll("AUCTION_HOUSE_SHOW")
MA.redraw()
W = MU.window()
check("nothing to sell or buy: your auctions are what shows", W and W.shown and not PANEL.shown)
check("before the game answers: says it's reading them", text(W.info.text):find("Reading") and W.button.ready == false, text(W.info.text))
tick()
check("asked for once", asked == 1, asked)
fireAll("OWNED_AUCTIONS_UPDATED") tick()
check("all of them, not only undercut ones: 14 listed", text(W.total):find("^14 listed"), text(W.total))
check("the sold one is counted apart", text(W.done):find("1 sold", 1, true), text(W.done))
check("no price looked up until you ask", #looks == 0, #looks)
check("the button offers it", W.button.text.text == "Check prices" and W.button.ready == true, W.button.text.text)
check("the dearest first, as many as fit", ids() == "12 11 10 9 8 7 6", ids())
check("nothing up: no gold ring", W.idle == true)
tick(5) tick(5)
check("and never asked again meanwhile", asked == 1 and #looks == 0, asked)
W.button.scripts.OnClick(W.button)
check("clicked: that's the Auctions tab picked", MA.pickedTab() == "auctions" and MU.watching())
tick()
check("the first price goes out", #looks == 1, #looks)
check("says how many are left", text(W.done):find("12 to check", 1, true) and W.bar.shown, text(W.done))
-- the answers: 3 and 8 undercut, the rest cheapest (yours, or nobody's cheaper)
for i = 1, 12 do answer(60000 + i, (i == 3 and 2500) or (i == 8 and 7000) or i * 1000, not (i == 3 or i == 8)) tick() end
check("one search at a time, each once", #looks == 12, #looks)
check("undercut ones first, the biggest loss on top", ids() == "3 8 12 11 10 9 7" or ids() == "8 3 12 11 10 9 7", ids())
check("counted", text(W.done):find("^2 undercut"), text(W.done))
check("the bar goes when it's done", not W.bar.shown and not W.fill.shown)
local first = W.rows[1].entry.id
check("Cancel names the first one", W.button.text.text == "Cancel Thing " .. first and W.button.ready, W.button.text.text)
check("the ring is back", W.idle == false)
check("undercut prices are red, the others aren't", W.rows[1].value.text:find("e0806b", 1, true) and W.rows[2].value.text:find("e0806b", 1, true) and not W.rows[3].value.text:find("e0806b", 1, true))
check("the line under the button: yours and the cheapest", text(W.info.text):find("Yours", 1, true) and text(W.info.text):find("cheapest", 1, true), text(W.info.text))

-- the one on the button stays there while a bigger one is found
local other = W.rows[2].entry.id
answer(other, 100) tick()
check("a bigger loss found meanwhile: the button doesn't change under your mouse", W.rows[1].entry.id == first and W.button.text.text == "Cancel Thing " .. first, ids())

-- scrolling: 14 lines (12 items, the bid-only one, and what sold under them), 7 rows; the one on the button stays on top
check("a bar when there's more", W.track.shown and W.thumb.shown and W.more.text == "+7 more, scroll", W.more.text)
W.scripts.OnMouseWheel(W, -1)
check("the wheel moves three", S.off == 3 and W.rows[1].entry.id == first, S.off)
W.scripts.OnMouseWheel(W, -1) W.scripts.OnMouseWheel(W, -1) W.scripts.OnMouseWheel(W, -1)
check("stops at the end", S.off == 7 and shown() == 7, S.off)
check("the end of yours is the cheapest, bids too", W.rows[6].entry.id == 60060, W.rows[6].entry.id)
check("under it what sold, and when its gold comes", W.rows[7].entry.id == 60050 and text(W.rows[7].value) == "gold in 1 hour" and tostring(W.rows[7].count.text) == "20", text(W.rows[7].value))
W.rows[7].scripts.OnClick(W.rows[7], "LeftButton") W.rows[7].scripts.OnClick(W.rows[7], "RightButton")
check("a click on it does nothing", W.rows[1].entry.id == first and #gone == 0)
local sc = MU.cardInfo(W.rows[7].entry)
check("its card: what it sold for and after the cut", sc.id == 60050 and sc.rows[1][1] == "Sold for" and #sc.rows == 3, #sc.rows)
check("nothing moves past the end", MU.scroll(1) == false and W.more.text == "", W.more.text)

-- pick a row nobody undercut
local bid = W.rows[6]
bid.scripts.OnClick(bid, "LeftButton")
check("picked: it's on the button", W.rows[1].entry.id == 60060 and W.button.text.text == "Cancel Thing 60060", W.button.text.text)
check("no buyout: says so", text(W.info.text):find("no buyout", 1, true), text(W.info.text))
W.rows[1].scripts.OnClick(W.rows[1], "RightButton")
check("right-click: it stays up, back to the undercut one", W.rows[1].entry.id == first, W.rows[1].entry.id)
MU.scroll(-99)
local r12 for _, r in ipairs(W.rows) do if r.shown and r.entry.id == 60012 then r12 = r end end
r12.scripts.OnClick(r12, "LeftButton")
check("one that's the cheapest", W.button.text.text == "Cancel Thing 60012" and text(W.info.text):find("nobody's cheaper", 1, true), text(W.info.text))

-- canceling: one auction a click, grey until the house is free again
T = T + 5
W.button.scripts.OnClick(W.button)
check("cancels that one", gone[#gone] == 112 and #gone == 1, gone[#gone])
check("it leaves the list at once", W.rows[1].entry.id == first and text(W.total):find("^13 listed"), text(W.total))
check("grey while it's on its way", W.button.ready == false)
T = T + 0.7 W.button.scripts.OnClick(W.button)   -- (the mock's house is free: a click still works, as in Buy)
check("a click that finds it free cancels the next", #gone == 2 and gone[2] == 100 + first - 60000, gone[2])
local before = MU.snapshot().listed
ready = false fireAll("AUCTION_CANCELED", 112) tick()
check("busy: still grey", W.button.ready == false)
check("Home's numbers are right at once, before the house is asked again", before == 14 and MU.snapshot().listed == 12 and #MU.snapshot().list == MU.snapshot().items + #S.bids, before .. " " .. MU.snapshot().listed)
T = T + 0.7 W.button.scripts.OnClick(W.button)
check("a click then cancels nothing", #gone == 2, #gone)
MarginHouse.quiet() MarginHouse.quietAt = T + 0.1 tick()
check("busy with a question of Margin's own: Cancel stays as it is", W.button.ready == true)
T = T + 0.7 W.button.scripts.OnClick(W.button) tick()
check("...and a click just then says why nothing happened", #gone == 2 and W.button.ready == false and W.info.text.text:find("Click again", 1, true) ~= nil, W.info.text.text)
T = T + 1.6 tick()
check("...for a moment", W.info.text.text:find("Click again", 1, true) == nil, W.info.text.text)
MarginHouse.quietAt = nil
ready = true tick()
check("free: yours again", W.button.ready == true)
local a0 = asked
tick() tick()
check("your auctions aren't asked for while you click", asked == a0, asked - a0)
tick(3.1) tick()
check("once, when you've stopped", asked == a0 + 1, asked - a0)

-- two auctions of one item: one goes, the other stays
for i = #OWN, 1, -1 do if OWN[i].auctionID == 112 or OWN[i].auctionID == 100 + first - 60000 then table.remove(OWN, i) end end
fireAll("OWNED_AUCTIONS_UPDATED") tick()
S.pick = 60001 MU.refresh()
check("three of it in two auctions", W.rows[1].entry.id == 60001 and tostring(W.rows[1].count.text) == "3", W.rows[1].count.text)
T = T + 5 W.button.scripts.OnClick(W.button) tick()
check("the first one's gone, two left on the button", W.rows[1].entry.id == 60001 and tostring(W.rows[1].count.text) == "2", W.rows[1].count.text)
fireAll("AUCTION_CANCELED", 101)

-- a cancel the game refuses: they're read again
T = T + 5 W.button.scripts.OnClick(W.button)
check("and gone when both are", W.rows[1].entry.id ~= 60001, W.rows[1].entry.id)
a0 = asked fireAll("AUCTION_HOUSE_SHOW_ERROR", 1) tick(3.2)
check("an error: asked again", asked == a0 + 1, asked - a0)
fireAll("OWNED_AUCTIONS_UPDATED") tick()
local back = false for _, e in ipairs(S.order) do if e.id == 60001 then back = true end end
check("so it's back in the list", back)

-- a cancel the game never answers: not lost from the list for good
S.pick = 60001 MU.refresh() T = T + 5
W.button.scripts.OnClick(W.button)
T = T + 0.7 W.button.scripts.OnClick(W.button)
a0 = asked tick(4.1) tick(3.1) tick()
check("no answer in 4 seconds: asked again", asked > a0, asked - a0)
fireAll("OWNED_AUCTIONS_UPDATED") tick()

-- a bid-only one kept up says nothing about the same item with a buyout
OWN = { auction(190, 60075, 1, 5000), auction(191, 60075, 1, 0, { bidAmount = 300 }) }
fireAll("OWNED_AUCTIONS_UPDATED") answer(60075, 4000) tick()
S.pick = "bid:60075" MU.refresh()
W.keep.scripts.OnClick(W.keep) tick()
check("the one with a buyout is still up to cancel", W.button.text.text == "Cancel Thing 60075" and text(W.done):find("^1 undercut"), text(W.done))

-- someone has bid: canceling costs gold, so it takes a second click
OWN = { auction(201, 60070, 1, 5000, { bidder = "Someone" }), auction(202, 60071, 1, 4000) }
AH.GetCancelCost = function(id) return id == 201 and 250 or 0 end
fireAll("OWNED_AUCTIONS_UPDATED") answer(60070, 4900) answer(60071, 3900) tick()
S.pick = 60070 MU.refresh()
check("says what canceling costs", text(W.info.text):find("costs", 1, true), text(W.info.text))
local n = #gone
T = T + 5 W.button.scripts.OnClick(W.button)
check("the first click only asks", #gone == n and W.button.text.text:find("Cancel anyway", 1, true), W.button.text.text)
T = T + 0.2 W.button.scripts.OnClick(W.button)
check("a double-click isn't a yes", #gone == n)
T = T + 0.7 W.button.scripts.OnClick(W.button)
check("the second does it", gone[#gone] == 201, gone[#gone])
fireAll("AUCTION_CANCELED", 201)
T = T + 5
check("no bid: one click, as always", W.rows[1].entry.id == 60071)
W.button.scripts.OnClick(W.button)
check("gone", gone[#gone] == 202, gone[#gone])
fireAll("AUCTION_CANCELED", 202)
OWN = {} fireAll("OWNED_AUCTIONS_UPDATED") tick()
check("all gone: says where they went", W.button.text.text == "Nothing listed" and text(W.info.text):find("your mail", 1, true), text(W.info.text))
check("no rows, no bar", shown() == 0 and not W.track.shown)

-- Keep, and everything the cheapest
OWN = { auction(301, 60080, 1, 5000), auction(302, 60081, 1, 4000) }
fireAll("AUCTION_HOUSE_CLOSED")
check("closed: hidden, nothing kept from this visit", not W.shown and #S.order == 0 and S.pick == nil and S.read == false)
fireAll("AUCTION_HOUSE_SHOW") MA.pickTab("auctions") T = T + 10 tick()
fireAll("OWNED_AUCTIONS_UPDATED") tick() answer(60080, 4500) tick() answer(60081, 4000, true) tick()
check("one undercut", W.button.text.text == "Cancel Thing 60080", W.button.text.text)
W.keep.scripts.OnClick(W.keep) tick()
check("Keep: still listed, nothing on the button", W.button.text.text == "Nothing undercut" and shown() == 2 and W.button.ready == false, W.button.text.text)
check("its row stays red, dimmed, and nothing is on the bar", W.rows[1].entry.id == 60080 and W.rows[1].entry.color and W.rows[1].entry.alpha < 1 and not W.rows[1].bar.on and not W.rows[2].entry.color)
check("and it doesn't claim that none is", text(W.done):find("^1 kept") and text(W.info.text) == "Nothing else is undercut.", text(W.done))
answer(60080, 5000, true) S.skipped = {} S.dirty = true tick()
check("the cheapest on everything: says so", text(W.info.text):find("cheapest on everything", 1, true) and text(W.done):find("none undercut", 1, true), text(W.info.text))

-- posted another: it's asked for once you've stopped posting
a0 = asked fireAll("AUCTION_HOUSE_AUCTION_CREATED", 303) tick()
check("just posted: not asked right away", asked == a0)
tick(3.1) check("then it is", asked == a0 + 1, asked - a0)
a0 = asked fireAll("AUCTION_HOUSE_AUCTION_CREATED", 304) MarginHouse.clicked = T
W.ahTabs.auctions.scripts.OnClick(W.ahTabs.auctions) tick()
check("the tab clicked right after posting: at once", asked == a0 + 1, asked - a0)

-- Margin's Auctions tab beside a page you're searching: prices aren't looked up again by themselves, only when you click it
fireAll("OWNED_AUCTIONS_UPDATED") tick()
looks = {}
for _ = 1, 30 do tick(10) fireAll("OWNED_AUCTIONS_UPDATED") end
check("5 minutes of searching: no price looked up", #looks == 0, #looks)
W.ahTabs.auctions.scripts.OnClick(W.ahTabs.auctions) tick() fireAll("OWNED_AUCTIONS_UPDATED") tick()
check("the tab clicked again: they are", #looks == 1, #looks)
answer(60080, 5000, true) answer(60081, 4000, true) tick()
AUCTIONS:Show() looks = {}
tick(121) fireAll("OWNED_AUCTIONS_UPDATED") tick()
check("on the game's own Auctions tab they keep themselves fresh", #looks == 1, #looks)
answer(60080, 5000, true) answer(60081, 4000, true) tick() AUCTIONS:Hide()

-- a name too long for the button: never cut off, the ringed row names it
local named, gw = C_Item.GetItemNameByID, W.button.GetWidth
W.button.GetWidth = function() return 200 end
C_Item.GetItemNameByID = function(id) return id == 60080 and "Formula: Enchant Two-Handed Weapon, Greater Something" or named(id) end
S.pick = 60080 MU.refresh()
check("too long: Cancel this auction", W.button.text.text == "Cancel this auction", W.button.text.text)
C_Item.GetItemNameByID, W.button.GetWidth, S.pick = named, gw, nil
MU.refresh()

-- the card under the mouse: four lines at most
local info = MU.cardInfo({ e = S.order[1] })
check("the card: yours, the cheapest, how long it has left", #info.rows <= 4 and info.rows[1][1] == "Yours" and info.rows[2][1] == "Cheapest now" and info.rows[#info.rows][2] == "2 hours", #info.rows)

-- the panel still has what the list hasn't: a house to settle, and the paste box without the Buy window
MarginHouse.detected = "1:114" MA.redraw()
check("another house recognised: the panel asks first", PANEL.shown and not W.shown)
MarginHouse.detected = "1:113" MA.redraw()
check("settled: the list", W.shown and not PANEL.shown)
-- posted one and closed the house right after: Home has it (Zach, 12/23/2026: 4 canceled, /reload, still "4 listed")
local s0 = MU.snapshot().listed
MU.notePosted(60099, 5, 700, 1) MU.notePosted(60099, 5, 650, 1)
local last = MU.snapshot().list[#MU.snapshot().list]
check("a post counts at once, two of one item on one line", MU.snapshot().listed == s0 + 2 and last[1] == 60099 and last[2] == 10 and last[3] == 650 and last[4] == nil, last[1])
MU.notePosted(60099, nil, 700) MU.notePosted(nil, 1, 1)
check("nothing odd is counted", MU.snapshot().listed == s0 + 2)
fireAll("AUCTION_HOUSE_CLOSED")
check("and stays when you close it", MU.snapshot().listed == s0 + 2)
fireAll("AUCTION_HOUSE_SHOW")
check("open again: it's there with the house, not a moment later", W.shown and not PANEL.shown)
MarginScannerDB.gold.undercut = false MA.redraw()
check("switched off: the panel, as before", PANEL.shown and not W.shown)
MarginScannerDB.gold.undercut = nil
MarginScannerDB.gold.sellQueue, MarginScannerDB.gold.buyQueue = false, false MA.redraw()
check("both quick windows off: the old panel while you browse", PANEL.shown and not W.shown)
AUCTIONS:Show() MA.redraw()
check("and the list on the game's own Auctions tab", W.shown and not PANEL.shown)
done()
