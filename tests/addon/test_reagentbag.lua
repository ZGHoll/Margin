-- The reagent bag (bag 5 on newer clients) counts as one of your bags: selling from bags, bag counts, and the bank
-- bags start one later because of it.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
Enum = Enum or {}
Enum.BagIndex = { Backpack = 0, ReagentBag = 5, Bank = -1, BankBag_1 = 6, Reagentbank = -3 }
NUM_BAG_SLOTS, NUM_BANKBAGSLOTS = 4, 7
local bags = MarginUI.carriedBags()
check("carried bags are 0-4 and the reagent bag", #bags == 6 and bags[6] == 5, table.concat(bags, ","))
local bank = MarginUI.bankBags()
check("bank: main slots, bags 6-12, reagent bank", bank[1] == -1 and bank[2] == 6 and bank[8] == 12 and bank[9] == -3, table.concat(bank, ","))
-- Sell your bags: Thorium Ore in the reagent bag is offered too (at house 1:113, which has its price)
MarginScannerDB.gold = MarginScannerDB.gold or {}
MarginScannerDB.gold.house = "1:113"
BAGS = { [0] = { { itemID = 2589, stackCount = 6 } }, [5] = { { itemID = 10620, stackCount = 20 } } }
C_Container = { GetContainerNumSlots = function(b) return #(BAGS[b] or {}) end,
  GetContainerItemInfo = function(b, sl) return (BAGS[b] or {})[sl] end }
local found
for _, e in ipairs(MarginAuction.bagItems()) do if e.id == 10620 then found = e end end
check("reagent bag items offered for sale", found and found.bag == 5 and found.count == 20, found and found.bag)
-- without the reagent bag (older clients): the old numbers
local saved = Enum.BagIndex
Enum.BagIndex = nil
check("older client: still finds bags when Enum is missing", #MarginUI.carriedBags() >= 5)
Enum.BagIndex = saved
done()
