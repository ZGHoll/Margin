-- 1.9 (12/18/2026): settings per character, share codes, the full window reset, the game's menus.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local UI, SH = MarginUI, MarginShare
local d = MarginGold.db()
d.house = "1:113"

-- ---- the text coding
for _, s in ipairs({ "", "a", "ab", "abc", "abcd", "Margin \0\255 ok", string.rep("xyz!", 200) }) do
  check("b64 round trip, " .. #s .. " bytes", SH.unb64(SH.b64(s)) == s)
end
check("b64 refuses other letters", SH.unb64("ab$d") == nil)

-- ---- a settings code carries the settings and nothing else
d.features = { gather = false, de = false }
d.priceTip = false
d.sparkleRange = 40
d.doingOff = { ["feat:gather"] = true, ["Gold sparkle on nodes"] = true }
d.boardName = "Thornwick"
local code = SH.settingsCode()
check("a settings code starts MARGINSET1;", code:find("^MARGINSET1;[A-Za-z0-9+/=]+$") ~= nil, code)
check("the same settings make the same code", SH.settingsCode() == code)
local t = SH.decode(code)
check("it reads back", t and t.priceTip == false and t.sparkleRange == 40 and t.features.gather == false and t.doingOff["Gold sparkle on nodes"] == true)
check("no data in it", t.boardName == nil and t.runs == nil and t.house == nil and t.nodes == nil and t.pos == nil)
check("pasted with spaces and line breaks still reads", SH.decode("  " .. code:sub(1, 30) .. "\n " .. code:sub(31) .. " ") ~= nil)
local _, why = SH.decode(code:sub(1, #code - 6))
check("a cut-off code says so", why and why:find("missing") ~= nil, why)
local swapped = code:sub(1, 20) .. (code:sub(21, 21) == "A" and "B" or "A") .. code:sub(22)
check("a changed code is refused", SH.decode(swapped) == nil)
check("something else isn't a code", SH.decode("hello") == nil and SH.read("hello") == nil)
check("an empty box says nothing", select(2, SH.read("  ")) == "")

-- ---- reading shows what would change; nothing changes until it's used
local mine = UI.takeSettings(d)
d.features = nil
d.priceTip = nil
d.sparkleRange = nil
d.doingOff = nil
local r = SH.read(code)
check("read: settings, 4 changes", r and r.kind == "settings" and r.changes == 4, r and r.changes)
check("read: names the parts it turns off", table.concat(r.off, ",") == "Gathering,Disenchanting" and #r.on == 0, table.concat(r.off, ","))
check("reading changed nothing", d.features == nil and d.priceTip == nil)
local a, b = SH.describe(r)
check("described plainly", a == "Settings: changes 4 of yours." and b == "Turns off: Gathering, Disenchanting.", a .. " | " .. b)
check("use it", SH.apply(r) and d.priceTip == false and d.features.gather == false and not UI.on("gather") and d.sparkleRange == 40)
check("the same code again changes nothing", SH.read(code).changes == 0 and SH.describe(SH.read(code)) == "These are the settings you already have.")
check("undo is offered", SH.canUndo())
check("undo puts yours back", SH.undo() and d.priceTip == nil and d.features == nil and UI.on("gather") and not SH.canUndo())
check("data was never touched", d.boardName == "Thornwick" and d.house == "1:113")

-- ---- a made-up code can't put anything else in
local evil = SH.encode({ priceTip = "yes", house = "9:9", runs = {}, scale = 5, sparkleRange = 99999,
  features = { gather = false, bad = "x", [string.rep("k", 90)] = true }, homeTiles = { deep = { deeper = true } } })
local e = SH.read(evil)
check("only known settings of the right kind get in", e and e.set.priceTip == nil and e.set.house == nil and e.set.runs == nil and e.set.scale == nil
  and e.set.sparkleRange == nil and e.set.features.gather == false and e.set.features.bad == nil and e.set.homeTiles == nil)
local n = 0
for _ in pairs(e.set.features) do n = n + 1 end
check("long keys are dropped", n == 1, n)
local deep = "MARGINSET1;" .. SH.b64("00000000{S1:a{S1:b{S1:c{S1:dT}}}}")
check("a code nested too deep is refused", SH.decode(deep) == nil)

-- ---- shopping lists: the same code the site makes
check("no list, no code", SH.listCode() == nil and SH.listCount() == 0)
MarginShop.add("MARGIN1;make=2996x2;buy=2589x4,2592x1")
local lc = SH.listCode()
check("a list code", lc == "MARGIN1;make=2996x2;buy=2589x4,2592x1", lc)
local lr = SH.read(lc)
check("read: a list of 2", lr and lr.kind == "list" and lr.n == 2)
check("described", SH.describe(lr) == "A shopping list: 2 items.")
check("adding it adds, removes nothing", SH.apply(lr) and MarginShop.list().buy[1][2] == 8 and #MarginShop.list().buy == 2)

-- ---- pasted into the home window's search box
local hits = MarginHome.search(lc)
check("search offers the pasted list", #hits == 1 and hits[1].kind == "Code" and hits[1].name == "Add this shopping list (2 items)", hits[1] and hits[1].name)
hits[1].go()
check("picking it adds it", MarginShop.list().buy[1][2] == 12)
hits = MarginHome.search(code)
check("search sends a settings code to Share", #hits == 1 and hits[1].name:find("Settings code") ~= nil)
check("a broken code offers nothing", #MarginHome.search("MARGIN1;buy=") == 0)
d.features = { ah = false }
check("no list offer with the auction house off", #MarginHome.search(lc) == 0)
d.features = nil

-- ---- settings per character
UnitName = function() return "Thornwick Vale" end
GetRealmName = function() return "Forever" end
local who = "Thornwick Vale-Forever"
check("shared by default", not UI.settingsOwn() and d.settingsOwner == nil)
d.priceTip = false
check("switching to this character changes nothing yet", UI.setSettingsOwn(true) == false and UI.settingsOwn() and d.priceTip == false)
d.features = { gather = false }   -- this character's own choice
d.priceTip = nil
check("back to all characters: the shared ones return", UI.setSettingsOwn(false) == true and d.features == nil and d.priceTip == false and not UI.settingsOwn())
check("this character's copy is kept", d.charSet[who].features.gather == false)
check("and comes back", UI.setSettingsOwn(true) == true and d.features.gather == false and d.priceTip == nil)
-- another character logs in: the shared settings, untouched by the first one's
UnitName = function() return "Bram" end
check("another character gets the shared settings", UI.charSettings(d, UI.who()) == true and d.features == nil and d.priceTip == false and d.settingsOwner == nil)
d.quiet = true   -- changed on Bram: a shared setting
UnitName = function() return "Thornwick Vale" end
check("the first one logs back in to its own", UI.charSettings(d, UI.who()) == true and d.features.gather == false and d.quiet == nil)
check("the same character again: nothing to do", UI.charSettings(d, UI.who()) == false)
UnitName = function() return "Mira" end
d.own = d.own or {}
d.own["Mira-Forever"] = true
check("a new own character starts as a copy of the shared ones, not the last character's", UI.charSettings(d, UI.who()) == true and d.features == nil and d.quiet == true and d.settingsOwner == "Mira-Forever")
check("data is never per character", d.boardName == "Thornwick" and d.house == "1:113" and MarginShop.list() ~= nil)
UnitName = function() return "Unknown" end
check("no name yet: nothing happens", UI.who() == nil and UI.charSettings(d, UI.who()) == false)
UnitName = function() return "Mira" end
UI.setSettingsOwn(false)
check("all shared again", d.own == nil or d.own["Mira-Forever"] == nil)

-- ---- Settings: the line at the top, and the two new pages
MarginSettings.open()
local W = MarginToolsSettings
check("Settings for: All characters picked", W.forAll ~= nil and W.forOwn.text.text == "Only Mira", W.forOwn and W.forOwn.text.text)
W.forOwn.scripts.OnClick(W.forOwn)
check("clicking Only Mira makes them hers", UI.settingsOwn())
W.forAll.scripts.OnClick(W.forAll)
check("and back", not UI.settingsOwn())
local names = {}
for _, tb in ipairs(W.tabs) do names[#names + 1] = tb.text.text end
check("Look and Share in the sidebar", table.concat(names, ","):find("Tooltips,Look,Share,General", 1, true) ~= nil, table.concat(names, ","))
local function row(label) for _, g in ipairs(MarginSettings.GROUPS) do for _, sp in ipairs(g[2]) do if sp.label == label then return sp, g[1] end end end end
check("Theme, size and positions are on Look", select(2, row("Theme")) == "LOOK" and select(2, row("Window size")) == "LOOK" and select(2, row("Window positions")) == "LOOK")
local P = SH.page()
check("the Share page is built", P ~= nil and P.out ~= nil and P.inp ~= nil)
SH.refresh()
-- 12/19: the page has to say what each box is for (its hints never drew in the game: wrapped text with no height)
check("the copy box says what to do", P.hint.text:find("Ctrl+C", 1, true) ~= nil, P.hint.text)
check("the paste box says what goes in it", P.what.text:find("settings or their shopping list", 1, true) ~= nil, P.what.text)
local said = P.hint.text
SH.freshText()
check("set again once shown, word for word", P.hint.text == said and P.what.text ~= "" and P.note.text ~= "")
check("the chips say whose", P.setChip.text.text == "My settings" and P.listChip.text.text:find("My shopping list", 1, true) == 1)
check("it shows your settings code", P.out.text == SH.settingsCode(), P.out.text)
P.listChip.scripts.OnClick(P.listChip)
check("the list chip shows the list code", P.out.text == SH.listCode() and P.kind == "list")
P.out.text = "typed over"
P.out.scripts.OnTextChanged(P.out, true)
check("the code can't be edited", P.out.text == SH.listCode(), P.out.text)
check("nothing pasted: no button", not P.go.shown)
P.inp.text = "MARGIN1;buy=2589x1"
P.inp.scripts.OnTextChanged(P.inp, true)
check("a pasted list: Add to my list", P.go.shown and P.go.text.text == "Add to my list", P.go.text.text)
local before = MarginShop.list().buy[1][2]
P.go.scripts.OnClick(P.go)
check("the button adds it and says so", MarginShop.list().buy[1][2] == before + 1 and P.what.text:find("Added 1 item") ~= nil and P.inp.text == "", P.what.text)
d.priceTip = nil
P.inp.text = code
P.inp.scripts.OnTextChanged(P.inp, true)
check("pasted settings: Use these settings", P.go.shown and P.go.text.text == "Use these settings" and P.what.text:find("Turns off: Gathering, Disenchanting", 1, true) ~= nil, P.what.text)
P.go.scripts.OnClick(P.go)
check("used, with an undo", d.features and d.features.gather == false and P.undo.shown)
P.undo.scripts.OnClick(P.undo)
check("undone", d.features == nil and not P.undo.shown and P.what.text:find("back as they were") ~= nil)
P.inp.text = "MARGINSET1;abc"
P.inp.scripts.OnTextChanged(P.inp, true)
check("a bad code says why, with no button", not P.go.shown and P.what.text:find("missing") ~= nil, P.what.text)

-- ---- every window back where it started
d.pos = { auction = { "TOPLEFT", "BOTTOMLEFT", 5, 5 }, sellQueue = { 1, 2 }, run = { "CENTER", "CENTER", 0, 0 } }
d.point = { "CENTER", "CENTER", 900, 900 }
d.arrowPoint = { "TOP", "TOP", 0, -9000 }
row("Window positions").run()
check("the reset forgets every saved place", d.pos == nil and d.point == nil and d.arrowPoint == nil)
d.point = { "CENTER", "CENTER", 1, 1 }
CHAT = {}
SlashCmdList.MARGINSCANNER("reset windows")
check("/margin reset windows too", d.point == nil and tostring(CHAT[#CHAT]):find("back where it started", 1, true) ~= nil, CHAT[#CHAT])
d.scale = nil
MarginGold.setScale(1.2)
check("the size reaches Settings too", d.scale == 1.2)
MarginGold.setScale(1)

-- ---- the game's addon drawer does what the minimap button does
check("the drawer's functions exist", type(MarginTools_OnAddonCompartmentClick) == "function" and type(MarginTools_OnAddonCompartmentEnter) == "function" and type(MarginTools_OnAddonCompartmentLeave) == "function")
local toc = io.open("addon/MarginScanner/MarginScanner.toc"):read("*a")
check("the .toc names them", toc:find("## AddonCompartmentFunc: MarginTools_OnAddonCompartmentClick", 1, true) ~= nil and toc:find("MarginShare.lua", 1, true) ~= nil)
local was = MarginToolsHome and MarginToolsHome:IsShown()
MarginTools_OnAddonCompartmentClick("MarginScanner", "LeftButton", {})
check("a click opens (or closes) the home window", (MarginToolsHome and MarginToolsHome:IsShown()) ~= was)
MarginTools_OnAddonCompartmentClick("MarginScanner", "RightButton", {})
check("a right-click opens the menu", MarginToolsMinimapMenu and MarginToolsMinimapMenu:IsShown())
MarginToolsMinimapMenu:Hide()
done()
