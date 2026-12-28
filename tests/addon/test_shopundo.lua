-- Clear has an Undo (12/16): for 10 seconds after you clear the shopping list, every Clear link reads Undo and puts
-- the list back as it was (what's bought, what's left, queued crafts). A new list or the 10 seconds end it; the
-- list clearing itself (everything bought) has no Undo.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginScannerDB.gold.house = "1:113"
local MS = MarginShop
local BQ = MarginBuyQueue
local function txt(fs) return fs and (fs.text or (fs.GetText and fs:GetText())) or "" end

MS.add("MARGIN1;house=113;make=2996x3;buy=2589x30,2592x6,14047x4")
local l = MS.list()
l.bought = { [2589] = 10 }
check("a list with crafts queued", MS.list() and #MS.crafts() == 1)

-- the Buy window
fireAll("AUCTION_HOUSE_SHOW")
MarginAuction.redraw()
local W = BQ.window()
local hb = W.pasteBar.clear
check("Buy window: Clear beside Paste a list", hb and hb.shown and txt(hb.text) == "Clear", txt(hb and hb.text))

GT = 1000
hb.scripts.OnClick(hb)
check("Clear empties the list", MS.list() == nil and #MS.crafts() == 0)
check("Clear turns into Undo in the same spot", hb.shown and txt(hb.text) == "Undo", txt(hb.text))
check("the line says what went, with Undo", txt(W.info.text):find("List cleared %(3 materials%)%.") ~= nil and txt(W.info.text):find("Undo") ~= nil, txt(W.info.text))
check("the button pastes a list", txt(W.button.text) == "Paste a shopping list", txt(W.button.text))

GT = 1005
hb.scripts.OnClick(hb)
local back = MS.list()
check("Undo puts the list back", back and #back.buy == 3 and back.buy[3][1] == 14047)
check("with what was bought", back and back.bought and back.bought[2589] == 10)
check("and the crafts queued", #MS.crafts() == 1 and MS.crafts()[1].id == 2996)
check("the link says Clear again", txt(hb.text) == "Clear", txt(hb.text))
check("Undo is used up", not MS.canUndo())

-- 10 seconds: gone
GT = 1100
MS.clear()
GT = 1110.5
BQ.refresh()
check("after 10 s: no Undo", not MS.canUndo())
-- (opened on Buy by itself: the panel goes back to its own tab, as Clear did before; picked Buy: the empty window)
check("after 10 s: back as before Undo existed", not W.shown, W.shown)
MarginAuction.pickTab("buy")
BQ.refresh()
check("Buy picked: the empty window, no link", W.shown and not hb.shown and txt(W.info.text) == "Paste a list from margintools.app or Auctionator.", txt(W.info.text))
MarginAuction.resetTab()
check("after 10 s: Undo does nothing", MS.undoClear() == false and MS.list() == nil)

-- a new list ends the Undo (it would have replaced the new one)
MS.add("MARGIN1;house=113;make=2996x1;buy=2589x5")
GT = 1200
MS.clear()
check("Undo offered", MS.canUndo())
MS.add("MARGIN1;house=113;make=2997x1;buy=2592x2")
check("pasting a new list ends it", not MS.canUndo() and MS.list().buy[1][1] == 2592)

-- the list clearing itself (all bought) and taking one item off: no Undo
MS.clear()
GT = 1300
MS.undo = nil
MS.add("MARGIN1;house=113;make=2996x1;buy=2589x5")
MS.dropBuy(2589)
check("the last item taken off: cleared, no Undo", MS.list() == nil and not MS.canUndo())
MS.clear()
check("Clear with only crafts left: they go, with Undo", #MS.crafts() == 0 and MS.canUndo() and MS.undoText() == "Crafts cleared.", MS.undoText())
MS.undoClear()
check("and they come back", #MS.crafts() == 1 and MS.list() == nil)
MS.clear() MS.undo = nil
MS.clear()
check("Clear with nothing: nothing to undo", not MS.canUndo())

-- Home tile
MS.add("MARGIN1;house=113;make=2996x1;buy=2589x5,2592x1")
MarginHome.toggle()
MarginHome.refresh()
local T = MarginHome.tiles()
local t = T.shop
check("Home: Clear shows with a list", t.clear.shown and txt(t.clear.label) == "Clear", txt(t.clear.label))
GT = 1400
t.clear.scripts.OnClick(t.clear)
check("Home: Undo in its place", t.clear.shown and txt(t.clear.label) == "Undo", txt(t.clear.label))
t.clear.scripts.OnClick(t.clear)
check("Home: Undo brings it back", MS.list() and #MS.list().buy == 2 and txt(t.clear.label) == "Clear", txt(t.clear.label))

-- the auction house panel's section (when the Buy window is off)
MarginScannerDB.gold.buyQueue = false
MarginAuction.redraw()
local S = PANEL
check("panel: the section shows the list, Clear", S.shop.shown and txt(S.shopClear.text) == "Clear", txt(S.shopClear.text))
GT = 1500
S.shopClear.scripts.OnClick(S.shopClear)
MarginAuction.redraw()
check("panel: the section stays with one line and Undo", S.shop.shown and txt(S.shopClear.text) == "Undo" and txt(S.shop.body) == "List cleared (2 materials).", txt(S.shop.body))
S.shopClear.scripts.OnClick(S.shopClear)
MarginAuction.redraw()
check("panel: Undo brings it back", MS.list() and txt(S.shopClear.text) == "Clear")
GT = 1600
MS.clear()
GT = 1611
MarginAuction.redraw()
check("panel: after 10 s the section goes", not S.shop.shown)
done()
