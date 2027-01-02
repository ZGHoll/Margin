-- Report a bug (12/23/2026): Margin's Discord ready to copy, and a summary that never has a character name or gold in it.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local ADDON = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
UnitName = function() return "Mira Vale" end
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginHubBags", "MarginHubNext", "MarginRaidList", "MarginRequests", "MarginReport" }) do dofile(ADDON .. f .. ".lua") end
local d, MR = MarginGold.db(), MarginReport
d.house, d.features = nil, nil
MarginScannerDB.errors = nil
local s = MR.summary()
check("a new player's summary", s:match("^Margin Tools ") and s:find("Level 52 Mage", 1, true) and s:find("No auction house picked", 1, true)
  and s:find("Turned off: nothing", 1, true) and s:find("Margin errors: none", 1, true), s)

d.house, d.features = "1:113", { note = false }
for i = 1, 5 do MarginErrors.note("Interface/AddOns/MarginScanner/MarginHub.lua:" .. i .. ": attempt to index a nil value") end
MarginScannerDB.errors[1] = "2|1.0|1|an old one"
s = MR.summary()
check("the market, without the house in brackets", s:find("Horde PvP", 1, true) and not s:find("(", 1, true), s)
check("what's turned off, by its own name", s:find("Turned off: Sticky note", 1, true), s)
check("this week's errors counted, the newest three shown", s:find("Margin errors: 4 this week", 1, true) and select(2, s:gsub("1x in ", "")) == 3 and not s:find("an old one", 1, true), s)
check("no name in it", not s:find("Mira", 1, true) and not s:find("Vale", 1, true), s)
check("nothing the edit box reads as a code", not s:find("|", 1, true), s)

MarginHub.open("settings")
local set = MarginHub.pages.settings.frame
check("Settings has the link", MarginToolsHubSettings.report ~= nil and MarginToolsHubSettings.report.text:GetText() == "Report a bug")
MarginToolsHubSettings.report.scripts.OnClick(MarginToolsHubSettings.report)
local w = MR.window()
check("it opens the window", w and w:IsShown() and MarginHub.lastError == nil, MarginHub.lastError)
check("the address is in the box", w.box:GetText() == "margintools.app/discord")
check("and the summary under it", w.text:GetText() == s)
w.box:SetText("oops") w.box.scripts.OnTextChanged(w.box, true)
check("typed over: the address comes back", w.box:GetText() == "margintools.app/discord")
w.text:SetText("") w.text.scripts.OnTextChanged(w.text, true)
check("and the summary too", w.text:GetText() == s)
local tall, now = 0, 0
w.SetHeight = function(_, h) now = h end
MR.open() tall = now
MarginScannerDB.errors = nil w:Hide()
check("/margin bug opens it", MarginGold.command("bug") == true and w:IsShown())
check("shorter with no errors", now < tall and now > 180, now .. " / " .. tall)
done()
