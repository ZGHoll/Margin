-- The bank bar (12/21/2026): under the bank, what the shopping list needs from it and what's worth selling; one stack
-- moved per click. And the bank's bags on WoW: Forever (tabs, with the keyring at -1).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local B = MarginBank
local d = MarginGold.db()
d.house = "1:113"
T = 50
GetTime = function() return T end

-- WoW: Forever's numbers, as the game listed them at the bank (12/21/2026)
Enum = Enum or {}
local savedEnum = Enum.BagIndex
Enum.BagIndex = { Keyring = -1, Characterbanktab = -2, Accountbanktab = -3, Backpack = 0, ReagentBag = 5,
  CharacterBankTab_1 = 6, CharacterBankTab_2 = 7, CharacterBankTab_3 = 8, AccountBankTab_1 = 15 }
local bank = MarginUI.bankBags()
check("bank: the character tabs only (no keyring, no warband tabs)", table.concat(bank, ",") == "6,7,8", table.concat(bank, ","))

-- bags 0 (4 slots, one free after the ore) and the bank's first tab
local ORE, LINEN, THORIUM, BOUND = 2770, 2589, 10620, 6948
local SLOTS = {
  [0] = { { ORE, 5 }, false, false, false },
  [6] = { { ORE, 10 }, { ORE, 4 }, { THORIUM, 40 }, { BOUND, 1, true }, { LINEN, 2 } },
}
local moves = {}
local cursor
local function slot(b, s) return (SLOTS[b] or {})[s] end
C_Container = {
  GetContainerNumSlots = function(b) return #(SLOTS[b] or {}) end,
  GetContainerItemInfo = function(b, s)
    local x = slot(b, s)
    return x and { itemID = x[1], stackCount = x[2], isBound = x[3] or false } or nil
  end,
  UseContainerItem = function(b, s)
    local x = slot(b, s)
    moves[#moves + 1] = "use " .. b .. ":" .. s
    for i = 1, #SLOTS[0] do if not SLOTS[0][i] then SLOTS[0][i] = x SLOTS[b][s] = false return end end
  end,
  SplitContainerItem = function(b, s, n)
    local x = slot(b, s)
    moves[#moves + 1] = "split " .. b .. ":" .. s .. " " .. n
    x[2] = x[2] - n
    cursor = { x[1], n }
  end,
  PickupContainerItem = function(b, s)
    moves[#moves + 1] = "put " .. b .. ":" .. s
    SLOTS[b][s] = cursor cursor = nil
  end,
}

-- a list that wants 12 Copper Ore (5 in the bags: 7 more) and Thorium
d.shop = { buy = { { ORE, 12 }, { THORIUM, 20 } } }
fireAll("BANKFRAME_OPENED")
local bar = B.bar()
check("bar shows at the bank", bar and bar:IsShown())
local needs = B.needs()
check("list: 7 ore and 20 thorium from the bank", #needs == 2 and needs[1].id == ORE and needs[1].n == 7 and needs[2].n == 20,
  needs[1] and needs[1].n)
check("list line says 2 items", tostring(bar.list.text:GetText()):find("2 items", 1, true), bar.list.text:GetText())
-- worth selling: Linen and the bound item are out (no price / bound), ore and thorium are on the list
local sells = B.sellable()
for _, e in ipairs(sells) do check("worth selling: not on the list or bound (" .. e.id .. ")", e.id ~= ORE and e.id ~= THORIUM and e.id ~= BOUND) end

-- Take out: 7 ore wanted, stacks of 10 and 4 -> the 10 is split, 7 into the free bag slot
T = 100
B.takeNext()
check("split the 10 for 7", moves[1] == "split 6:1 7" and moves[2] == "put 0:2", table.concat(moves, " | "))
check("bags now have 12 ore", SLOTS[0][1][2] + SLOTS[0][2][2] == 12)
-- a second click straight away waits for the first move
moves = {}
B.takeNext()
check("a fast second click waits", #moves == 0)
T = 101
B.takeNext()
check("next: the 40 thorium split for 20", moves[1] == "split 6:3 20", table.concat(moves, " | ") .. " T=" .. T .. " needs=" .. #B.needs())
T = 102
check("list needs nothing more", #B.needs() == 0)

-- bags full: a note, nothing moved
SLOTS[0][4] = { BOUND, 1, true }
d.shop = { buy = { { LINEN, 2 } } }
moves = {}
T = 103
B.takeNext()
check("bags full: nothing moved", #moves == 0, table.concat(moves, " | "))
B.refresh()
check("bags full: says so", bar.note:IsShown() and tostring(bar.note:GetText()):find("bags are full", 1, true), bar.note:GetText())

-- worth selling, with a price: Thorium off the list now (3 x 20 left... in the bank 20)
SLOTS[0][3] = false SLOTS[0][4] = false
d.shop = nil
local each = MarginAuction.normal(THORIUM)
sells = B.sellable()
local th
for _, e in ipairs(sells) do if e.id == THORIUM then th = e end end
if each and each * 20 >= 10000 then
  check("thorium worth selling", th and th.n == 20 and th.value == each * 20, th and th.value)
  B.refresh()
  check("sell line shown, list line gone", bar.sell:IsShown() and not bar.list:IsShown())
  check("rows closed until Show", not (bar.rows[1] and bar.rows[1]:IsShown()))
  bar.sell.btn.scripts.OnClick(bar.sell.btn)
  check("Show opens the rows, button says Hide", bar.rows[1] and bar.rows[1]:IsShown() and bar.sell.btn.label:GetText() == "Hide")
  moves = {}
  T = 110
  local r
  for _, x in ipairs(bar.rows) do if x.id == THORIUM then r = x end end
  r.btn.scripts.OnClick(r.btn)
  check("a row's Take out moves the whole stack", moves[1] == "use 6:3", moves[1])
else
  check("thorium has no price at 1:113 (skipped)", th == nil)
end

-- under a gold: not worth a line
d.neverSell = { [THORIUM] = true }
check("Never list: left out", #B.sellable() == 0 or B.sellable()[1].id ~= THORIUM)
d.neverSell = nil

-- Features: off hides it, on brings it back
SLOTS[6][3] = { THORIUM, 40 }
d.shop = { buy = { { THORIUM, 60 } } }
B.refresh()
check("on: shown", bar:IsShown())
MarginSettings.setFeature("bank", false)
check("Bank bar off: hidden", not bar:IsShown())
fireAll("BAG_UPDATE_DELAYED")
check("off: stays hidden", not bar:IsShown())
MarginSettings.setFeature("bank", true)
check("on again: back", bar:IsShown())

-- nothing to say: no bar
d.shop = nil
SLOTS[6] = { { BOUND, 1, true } }
B.refresh()
check("nothing to say: no bar", not bar:IsShown())
fireAll("BANKFRAME_CLOSED")
check("closed bank: no bar", not bar:IsShown())
-- a split the game refuses: the part goes back at once, not left on your cursor
fireAll("BANKFRAME_OPENED")
SLOTS[0] = { false }
SLOTS[6] = { { ORE, 10 } }
d.shop = { buy = { { ORE, 3 } } }
local cleared = false
local realPut = C_Container.PickupContainerItem
C_Container.PickupContainerItem = function() end   -- refused: still on the cursor
CursorHasItem = function() return cursor ~= nil end
ClearCursor = function() cleared = true cursor = nil end
T = 200
B.takeNext()
check("refused split: cursor cleared at once", cleared)
C_Container.PickupContainerItem = realPut
CursorHasItem, ClearCursor = nil, nil
fireAll("BANKFRAME_CLOSED")
Enum.BagIndex = savedEnum
done()
