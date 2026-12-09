-- Motion (9 Dec): rows slide up when the next item goes, totals count up, bars ease; all off with the
-- Animations and sounds setting, and never in the way of a click.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local UI = MarginUI
local function frames(n, dt) for _ = 1, n do local s = UI.tweenFrame.scripts.OnUpdate if s then s(UI.tweenFrame, dt or 0.016) end end end

-- the engine: eased, lands exactly, a newer move takes over
do
  local seen = {}
  UI.tween("k", 0, 100, 0.1, function(v) seen[#seen + 1] = v end)
  check("starts where it was", seen[1] == 0)
  frames(2, 0.02)
  local mid = seen[#seen]
  check("eased: past halfway at 40% of the time (quick start, soft landing)", mid > 50 and mid < 100, mid)
  frames(10, 0.02)
  check("lands exactly", seen[#seen] == 100, seen[#seen])
  check("stops when nothing moves", UI.tweenFrame.scripts.OnUpdate == nil)
end
-- off: everything lands at once
do
  MarginGold.db().fade = false
  local v
  UI.tween("k2", 0, 50, 0.3, function(x) v = x end)
  check("animations off: at once", v == 50 and UI.tweenFrame.scripts.OnUpdate == nil)
  MarginGold.db().fade = nil
end

-- Sell your bags: post the item up next and the rows slide up into place; the total counts up
local SQ = MarginSellQueue
MarginScannerDB.gold.house = "1:113"
BAGS = { [0] = { { itemID = 10620, stackCount = 20 }, { itemID = 2589, stackCount = 6 } }, [1] = { { itemID = 2770, stackCount = 2 } } }
C_Container = { GetContainerNumSlots = function(b) return #(BAGS[b] or {}) end,
  GetContainerItemInfo = function(b, sl) return (BAGS[b] or {})[sl] end }
ItemLocation = { CreateFromBagAndSlot = function(_, b, sl) return { bag = b, slot = sl } end }
C_Item.GetItemID = function() return nil end
local AH = C_AuctionHouse
AH.GetItemCommodityStatus = function() return 2 end
AH.GetAvailablePostCount = function(loc) local x = BAGS[loc.bag][loc.slot] return x and x.stackCount or 0 end
AH.CalculateCommodityDeposit = function(_, _, q) return 15 * q end
AH.IsThrottledMessageSystemReady = function() return true end
AH.MakeItemKey = function(id) return { itemID = id } end
AH.SendSearchQuery = function() end
AH.SearchForItemKeys = function() end
AH.HasFullBrowseResults = function() return true end
AH.PostCommodity = function(loc) BAGS[loc.bag][loc.slot] = nil return false end   -- posted: gone from the bag
SELL:Show()
fireAll("BAG_UPDATE_DELAYED")
MarginAuction.redraw()
local W = SQ.window()
if W and SQ.queue()[2] then
  for _, x in ipairs(SQ.queue()) do MarginHouse.setLow(x.id, 15037) end
  SQ.refresh()
  local r1 = W.rows[1]
  local base = r1.baseY
  SQ.post()
  fireAll("AUCTION_HOUSE_AUCTION_CREATED")
  fireAll("BAG_UPDATE_DELAYED")
  SQ.refresh()
  local p = rawget(r1, "point")
  check("the rows start lower (where the next item was)", p and -p[5] > base, p and tostring(p[5]))
  frames(20, 0.02)
  p = rawget(r1, "point")
  check("and slide into place", p and -p[5] == base, p and tostring(p[5]))
  check("the button is ready at once (the slide never waits a click)", SQ.ready(SQ.queue()[1]) ~= nil)
  -- the posted total: counts up to its new value (eased), lands exactly
  UI.finishTweens()
  local before = rawget(W, "doneShown")
  SQ.post()
  fireAll("AUCTION_HOUSE_AUCTION_CREATED")
  SQ.refresh()
  frames(2, 0.02)
  local mid = rawget(W, "doneShown")
  frames(30, 0.02)
  local after = rawget(W, "doneShown")
  check("total counts up (between the old and new totals partway)", before and mid and after and mid > before and mid < after, tostring(before) .. " | " .. tostring(mid) .. " | " .. tostring(after))
  check("and lands on the real total", after == SQ.state().total, tostring(after) .. " vs " .. tostring(SQ.state().total))
else
  check("a Sell window with two items to test", false)
end
-- Second pass (9 Dec)
do
  -- the rows clip at the window's bottom edge; nothing else of the window is clipped (Buy's paste bar hangs below it)
  local clip = W and rawget(W, "rowClip")
  check("the rows' clipping frame is there (parents aren't tracked by the mock)", clip ~= nil)
  -- two copies of one item are two rows: the first going still slides (Disenchant)
  local kit = SQ.ui
  local f = kit.build({ title = "TEST", static = true })
  f.maxRows = 5
  local function q(...) local t = {} for _, s in ipairs({ ... }) do local id, sl = s:match("(%d+):(%d+)") t[#t + 1] = { id = tonumber(id), bag = 0, slot = tonumber(sl) } end return t end
  local c, v = function() return 1 end, function() return "" end
  kit.drawRows(f, q("10:1", "10:2", "11:3"), c, v)
  UI.finishTweens()
  kit.drawRows(f, q("10:2", "11:3"), c, v)
  local p = rawget(f.rows[1], "point")
  check("same item, next copy: slides", p and -p[5] > f.rows[1].baseY, p and tostring(p[5]))
  UI.finishTweens()
  -- a partial post (same item, same slot, fewer): no slide
  kit.drawRows(f, q("10:2", "11:3"), c, v)
  p = rawget(f.rows[1], "point")
  check("same row still on top: no slide", p and -p[5] == f.rows[1].baseY)
  -- the total's "of" follows the list even mid-count
  UI.finishTweens()
  f:Show()
  kit.progress(f, "Posted", 0, 1000)
  kit.progress(f, "Posted", 600, 1000)
  frames(1, 0.02)
  kit.progress(f, "Posted", 600, 800)   -- the list changed while counting
  frames(1, 0.02)
  check("mid-count: 'of' shows the list's total now", tostring(f.total.text):find("8", 1, true) ~= nil and not tostring(f.total.text):find("of |r10", 1, true), f.total.text)
  UI.finishTweens()
end
UI.finishTweens()
done()
