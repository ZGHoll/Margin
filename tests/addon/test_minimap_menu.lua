-- The minimap button's right-click menu (1.9): Margin's windows one click away, in Margin's look.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local MM = MarginMinimap
MarginScannerDB.gold.house = "1:113"
local b = MarginToolsMinimapButton
check("minimap button exists", b ~= nil)
b.scripts.OnClick(b, "RightButton")
local m = MarginToolsMinimapMenu
check("right-click opens the menu", m and m:IsShown())
local labels = {}
for _, it in ipairs(m.items) do labels[#labels + 1] = it.text.text end
local all = table.concat(labels, ",")
check("the menu's windows", all == "Home,Gold per hour,Routes,Shopping list,Disenchant,Sync with the site,Settings", all)
check("Sync says it reloads", m.items[6].note and m.items[6].note.text == "reloads")
-- Routes opens the home window on the route list
m.items[3].scripts.OnClick(m.items[3])
check("a pick closes the menu", not m:IsShown())
check("Routes: home window, route list", MarginToolsHome:IsShown() and MarginItems.shown() == "routes")
-- right-click again opens, a second right-click closes
b.scripts.OnClick(b, "RightButton")
b.scripts.OnClick(b, "RightButton")
check("right-click again closes it", not m:IsShown())
-- Shift+right-click: the sticky note, as before
local noted = false
local was = MarginNote.toggle
MarginNote.toggle = function() noted = true end
IsShiftKeyDown = function() return true end
b.scripts.OnClick(b, "RightButton")
IsShiftKeyDown = function() return false end
MarginNote.toggle = was
check("Shift+right-click: sticky note", noted and not m:IsShown())
-- the old right-click settings are gone
local cycle = false
for _, g in ipairs(MarginSettings.GROUPS) do for _, sp in ipairs(g[2]) do if sp.kind == "cycle" then cycle = true end end end
check("no Minimap right-click settings", not cycle)
-- Settings (1.9): the groups down a sidebar, the settings right of it
MarginSettings.open()
local SW = MarginToolsSettings
check("sidebar: every group in one column", SW.tabs[1].point[2] == 8 and SW.tabs[2].point[2] == 8 and SW.tabs[2].point[3] < SW.tabs[1].point[3],
  tostring(SW.tabs[2].point[2]) .. "," .. tostring(SW.tabs[2].point[3]))
check("the open group is marked", SW.tabs[1].bg.shown and SW.tabs[1].line.shown and not SW.tabs[2].bg.shown)
SW.tabs[3].scripts.OnClick(SW.tabs[3])
check("clicking a group opens it", SW.tabs[3].bg.shown and not SW.tabs[1].bg.shown and SW.pages[SW.tabs[3].gi].shown)
local hasKey, hasMoves = false, false
for _, r in ipairs(SW.rows) do
  if r.spec.which == "search" then hasKey = true end
  if r.spec.label == "What moved today (opening screen)" then hasMoves = true end
end
check("Search key and Moving today settings", hasKey and hasMoves)
done()
