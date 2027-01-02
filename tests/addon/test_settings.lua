-- Settings window: every switch reads and writes the same saved setting the slash commands use.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
dofile(ROOT .. "/addon/MarginScanner/MarginLevel.lua")
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()
d.house = "1:113"
local S = MarginSettings
S.open()
check("window opens", MarginToolsSettings ~= nil and MarginToolsSettings:IsShown())

local function spec(label)
  for _, g in ipairs(S.GROUPS) do for _, s in ipairs(g[2]) do if s.label == label and not s.feature then return s end end end
end
local function flip(label) local s = spec(label) s.set(d, not s.get(d)) S.refresh() return s.get(d) end

check("price tooltip on by default", spec("Prices on items").get(d) == true)
check("price tooltip off", flip("Prices on items") == false and d.priceTip == false)
local lines = {}
local tip = { GetItem = function() return "x", "|Hitem:10620::|h" end, AddDoubleLine = function(_, l) lines[#lines + 1] = l end,
  AddLine = function(_, l) lines[#lines + 1] = l end, Show = function() end }
MarginAuction.tooltipLine(tip)
check("no price line when off", #lines == 0, #lines)
check("costs on recipes went off with it", spec("Costs on recipes").get(d) == false and d.recipeTip == nil)
check("...and can be turned on alone", flip("Costs on recipes") == true and d.recipeTip == true and d.priceTip == false)
flip("Prices on items")
check("costs on recipes off, prices stay", flip("Costs on recipes") == false and spec("Prices on items").get(d) == true)
d.recipeTip = nil
MarginAuction.tooltipLine(tip)
check("price line back when on", #lines > 0, #lines)

local de = spec("Disenchant value")
de.set(d, "full") check("disenchant full", d.deFull == true and d.deTooltip == nil)
de.set(d, "off") check("disenchant off", d.deTooltip == false and de.get(d) == "off")
de.set(d, "line") check("disenchant one line", d.deTooltip == nil and not d.deFull and de.get(d) == "line")

check("auction panel off", flip("Margin panel at the auction house") == false and d.ahHelp == false)
check("profession panel off", flip("Profit panel in the profession window") == false and d.profHelp == false)
check("sparkle off", flip("Gold sparkle on nodes") == false and d.sparkle == false)
local range = spec("Gold sparkle on nodes").slider
range.set(d, 60) check("sparkle range (in the sparkle row)", d.sparkleRange == 60 and range.get(d) == 60)
-- merged rows (8 Dec streamline): one switch sets both, and either one on shows it on
local share = spec("Share with Margin")
share.set(d, false) check("share off: spots and class both off", d.nodeLog == false and d.recordClass == false and not share.get(d))
share.set(d, true) check("share on: both on", d.nodeLog == true and d.recordClass == true and share.get(d))
local anim = spec("Animations and sounds")
anim.set(d, false) check("animations off: fade and click off", d.fade == false and d.clickSound == nil and not anim.get(d))
d.clickSound = true check("click sound alone counts as on", anim.get(d))
anim.set(d, true) check("animations on", d.fade == true and d.clickSound == true)

local count = spec("Count")
count.set(d, "dungeon", true) check("count dungeons", d.sources.dungeon == true and count.get(d, "dungeon"))
count.set(d, "dungeon", false) check("stop counting dungeons", d.sources.dungeon == false)

d.ledger = { x = 1 }
check("ledger off clears it", flip("Gold ledger") == false and d.ledger == nil)
check("ledger back on", flip("Gold ledger") == true and d.ledgerOn == nil)

check("minimap off", flip("Minimap button") == false and d.minimap == false)
check("rescan after patch off", flip("Rescan items after a game patch") == false and MarginScannerDB.auto == false)
spec("Window size").set(d, 120) check("window size", spec("Window size").get(d) == 120, d.scale)

do local gt = GetTime GetTime = function() return gt() + 5 end end
SlashCmdList.MARGINSCANNER("settings")
check("/margin settings toggles it closed", not MarginToolsSettings:IsShown())
SlashCmdList.MARGINSCANNER("settings")
check("and open again", MarginToolsSettings:IsShown())
-- 1.7.21: tabs, one group at a time; the tab is remembered; search opens a setting's tab
local W = MarginToolsSettings
local function shownPage() for gi, p in ipairs(W.pages) do if p:IsShown() then return S.GROUPS[gi][1] end end end
check("nine groups, Features first, then Auction house", #W.tabs == 9 and W.tabs[1].text.text == "Features" and W.tabs[2].text.text == "Auction house", W.tabs[1] and W.tabs[1].text.text)
W.tabs[4].scripts.OnClick(W.tabs[4])
check("a tab opens its group alone", shownPage() == "ROUTES AND GATHERING", shownPage())
check("the tab is remembered", d.settingsTab == "ROUTES AND GATHERING")
S.openAt("TOOLTIPS")
check("search result opens its setting's tab", shownPage() == "TOOLTIPS", shownPage())
local tiles
for _, r in ipairs(W.rows) do if r.spec.label == "Also on the opening screen" then tiles = r end end
check("home tiles: one checklist of the six", tiles and tiles.chips.ledger == nil and tiles.chips.gold ~= nil and tiles.chips.cds ~= nil)
-- 12/19: names were blank in the game (set while their page had no place yet): set after the page is placed, every time
for gi, g in ipairs(S.GROUPS) do
  local placed, early, named, rows = false, 0, {}, 0
  local pg = W.pages[gi]
  local oldPoint = pg.SetPoint
  pg.SetPoint = function(s, ...) placed = true return oldPoint(s, ...) end
  for i, r in ipairs(W.rows) do
    if r.page == gi and r.label then
      rows = rows + 1
      local old = r.label.SetText
      r.label.SetText = function(s, t) if not placed then early = early + 1 end named[i] = t return old(s, t) end
    end
  end
  S.select(gi)
  local ok = 0
  for i, r in ipairs(W.rows) do if r.page == gi and named[i] == r.spec.label then ok = ok + 1 end end
  check("names set once the page is placed: " .. g[1], ok == rows and early == 0, ok .. "/" .. rows .. " early " .. early)
end
done()
