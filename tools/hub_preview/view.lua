-- run from Margin-2.0: lua view.lua <theme> ; writes ops.json for draw.py
arg = { [0] = "./tests/addon/x.lua", arg[1] }
local HERE = os.getenv("HERE")
dofile(HERE .. "/widths.lua")   -- WID[font][char] at size 1
local real = dofile
local uid = 0
ALL = {}
local function strip(t) return tostring(t or "") end
local function twidth(o)
  local t = strip(o.text)
  local size, f = o.F and o.F[2] or 12, (o.F and tostring(o.F[1]):find("Cinzel")) and WID.C or WID.I
  t = t:gsub("|T[^|]-:(%d+):?(%d*)[^|]*|t", function(h, w) local n = tonumber(w ~= "" and w or h) or 0 return string.rep("\1", math.floor(n > 0 and n or 12)) end)
  t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  local w = 0
  for ch in t:gmatch("[%z\1-\127\194-\244][\128-\191]*") do w = w + (ch == "\1" and 1 or (f[ch] or 0.6) * size) end
  return w
end
local rect
local FX = { LEFT = 0, RIGHT = 1, CENTER = .5, TOP = .5, BOTTOM = .5, TOPLEFT = 0, BOTTOMLEFT = 0, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local FY = { TOP = 0, TOPLEFT = 0, TOPRIGHT = 0, LEFT = .5, RIGHT = .5, CENTER = .5, BOTTOM = 1, BOTTOMLEFT = 1, BOTTOMRIGHT = 1 }
function rect(o, depth)   -- x0,y0,x1,y1 (y down)
  depth = depth or 0
  if o == UIParent or type(o) ~= 'table' then return 0, 0, 1600, 900 end
  if depth > 60 then return 0, 0, 0, 0 end
  local xs, ys = {}, {}
  for _, a in ipairs(o.P or {}) do
    local r = a[2] or rawget(o, 'parent') or UIParent
    if type(r) == "string" then r = _G[r] or UIParent end
    local x0, y0, x1, y1 = rect(r, depth + 1)
    if x0 then
      local ax, ay = x0 + (x1 - x0) * FX[a[3]] + a[4], y0 + (y1 - y0) * FY[a[3]] - a[5]
      local px, py = FX[a[1]], FY[a[1]]
      if a[1] ~= "TOP" and a[1] ~= "BOTTOM" or not xs[.5] then xs[px] = xs[px] or ax end
      if a[1] ~= "LEFT" and a[1] ~= "RIGHT" or not ys[.5] then ys[py] = ys[py] or ay end
    end
  end
  if not next(xs) then return nil end
  local w = o.w0
  local h = o.h0
  if o.fs then w = w and w > 0 and w or twidth(o) + 0.5
    local lines = 1
    if o.wrap ~= false and (o.w0 or (xs[0] and xs[1])) then lines = math.max(1, math.ceil(twidth(o) / math.max(1, o.w0 or xs[1] - xs[0]))) end
    h = (o.F and o.F[2] or 12) * 1.2 * lines end
  w, h = w or 0, h or 0
  local function span(t, s)
    if t[0] and t[1] then return t[0], t[1] end
    if t[0] then return t[0], t[0] + s end
    if t[1] then return t[1] - s, t[1] end
    if t[.5] then return t[.5] - s / 2, t[.5] + s / 2 end
    return 0, s
  end
  local a, b = span(xs, w)
  local c, d = span(ys, h)
  return a, c, b, d
end
local function track(o, kind, parent, layer, sub)
  uid = uid + 1
  o.uid, o.kind, o.parent, o.shown, o.layer, o.sub = uid, kind, parent, true, layer, sub or 0
  o.kids, o.P = {}, {}
  for _, k in ipairs({ 'w0', 'h0', 'F', 'tc', 'vc', 'ct', 'tex', 'uv', 'slice', 'grad', 'al', 'j', 'L1', 'L2', 'th', 'fs' }) do o[k] = false end
  o.wrap = true
  if parent and rawget(parent, 'kids') then parent.kids[#parent.kids + 1] = o end
  local function m(n, f) rawset(o, n, f) end
  m("SetPoint", function(s, p, a, b, c, d)
    local r, rp, x, y
    if type(a) == "number" then r, rp, x, y = nil, p, a, b or 0
    elseif type(b) == "number" then r, rp, x, y = a, p, b, c or 0
    else r, rp, x, y = a, b or p, c or 0, d or 0 end
    s.P = s.P or {}
    for i, q in ipairs(s.P) do if q[1] == p then table.remove(s.P, i) break end end
    s.P[#s.P + 1] = { p, r, rp, x, y } s.point = { p, a, b, c, d }
  end)
  m("SetAllPoints", function(s, r) s.P = { { "TOPLEFT", r, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0 } } end)
  m("ClearAllPoints", function(s) s.P = {} end)
  m("SetWidth", function(s, w) s.w0 = w rawset(s, "_w", w) end)
  m("SetHeight", function(s, h) s.h0 = h end)
  m("SetSize", function(s, w, h) s.w0, s.h0 = w, h end)
  m("GetWidth", function(s) local a, _, b = rect(s) return a and b - a or s.w0 or 0 end)
  m("GetHeight", function(s) local _, a, _, b = rect(s) return a and b - a or s.h0 or 0 end)
  m("GetStringWidth", function(s) return twidth(s) end)
  m("GetStringHeight", function(s) return (s.F and s.F[2] or 12) * 1.2 end)
  m("GetUnboundedStringWidth", function(s) return twidth(s) end)
  m("SetFont", function(s, f, z) s.F = { f, z } end)
  m("GetFont", function(s) return s.F and s.F[1] or "Inter", s.F and s.F[2] or 12, "" end)
  m("SetTextColor", function(s, r, g, b, a) s.tc = { r, g, b, a or 1 } end)
  m("SetJustifyH", function(s, j) s.j = j end)
  m("SetWordWrap", function(s, v) s.wrap = v end)
  m("SetTexture", function(s, t) s.tex, s.ct = t or false, false return true end)
  m("SetColorTexture", function(s, r, g, b, a) s.ct, s.tex = { r, g, b, a or 1 }, false end)
  m("SetVertexColor", function(s, r, g, b, a) s.vc = { r, g, b, a or 1 } s.color = s.vc end)
  m("SetTexCoord", function(s, ...) s.uv = { ... } end)
  m("GetVertexColor", function(s) if s.vc then return unpack(s.vc) end return 1, 1, 1, 1 end)
  m("SetTextureSliceMargins", function(s, ...) s.slice = { ... } end)
  m("SetGradient", function(s, dir, a, b) s.grad = { dir, a, b } end)
  m("SetAlpha", function(s, a) s.al = a end)
  m("GetAlpha", function(s) return s.al or 1 end)
  m("GetTexture", function(s) return s.tex end)
  m("GetParent", function(s) return s.parent end)
  m("IsVisible", function(s) local p = s while p and p ~= UIParent do if not p.shown then return false end p = p.parent end return true end)
  m("SetStartPoint", function(s, p, r, x, y) s.L1 = { p, r, x, y } end)
  m("SetEndPoint", function(s, p, r, x, y) s.L2 = { p, r, x, y } end)
  m("SetThickness", function(s, t) s.th = t end)
  local mk = function(k) return function(s, _, l, _, sb) local n = OBJ() track(n, k, s, l or "ARTWORK", sb) if k == "text" then n.fs = true end return n end end
  m("CreateTexture", mk("tex")) m("CreateFontString", mk("text")) m("CreateLine", mk("line")) m("CreateMaskTexture", mk("mask"))
  ALL[#ALL + 1] = o
  return o
end
dofile = function(p)
  real(p)
  if p:find("wow%.lua$") then
    local raw = CreateFrame
    OBJ = function() local f = raw("Frame") FRAMES[#FRAMES] = nil return f end
    track(UIParent, "frame")
    CreateFrame = function(k, name, parent) local f = raw(k, name) return track(f, k, parent or UIParent) end
    CreateColor = function(r, g, b, a) return { r, g, b, a or 1 } end
  end
end
dofile("tests/addon/setup.lua")
local A = "addon/MarginScanner/"
AuctionHouseFrame = nil
NAMES = {}
if arg[1] == "graphite" then MarginUI.applyTheme("graphite") end
real(os.getenv("PRICES"))
MarginGold.renameMarkets()
MarginItems.reset()
dofile(A .. "MarginHub.lua") dofile(A .. "MarginHubPages.lua") dofile(A .. "MarginHubRaid.lua") dofile(A .. "MarginRaidList.lua") dofile(A .. "MarginRequests.lua") dofile(A .. "MarginReport.lua")
local d, now = MarginGold.db(), time()
d.startDone, d.house = true, "1:113"
MarginScannerDB = MarginScannerDB or {}
MarginScannerDB.scanned = now
C_Item.GetItemNameByID = function() end
C_Item.GetItemInfo = function() end
MarginDEQueue.knowsDE = function() return true end
local function J(v)
  if type(v) == "table" then
    if v[1] ~= nil or next(v) == nil then local o = {} for i = 1, #v do o[i] = J(v[i]) end return "[" .. table.concat(o, ",") .. "]" end
    local o = {} for k, x in pairs(v) do o[#o + 1] = J(tostring(k)) .. ":" .. J(x) end return "{" .. table.concat(o, ",") .. "}"
  elseif type(v) == "number" then return v ~= v and "0" or string.format("%.4f", v) elseif type(v) == "boolean" then return tostring(v)
  elseif v == nil then return "null" end
  return '"' .. tostring(v):gsub('[\\"]', "\\%0"):gsub("%c", " ") .. '"'
end
local LAY = { BACKGROUND = 0, BORDER = 1, ARTWORK = 2, OVERLAY = 3, HIGHLIGHT = 9 }
local function dump(root)
  local ops = {}
  local function walk(o, al)
    if not o.shown then return end
    if o ~= root then al = al * (o.al or 1) end
    local x0, y0, x1, y1 = rect(o)
    local regs, frs = {}, {}
    for _, k in ipairs(o.kids) do if k.shown then if k.kind == "tex" or k.kind == "text" or k.kind == "line" then regs[#regs + 1] = k elseif k.kind ~= "mask" then frs[#frs + 1] = k end end end
    table.sort(regs, function(a, b) local p, q = LAY[a.layer] or 2, LAY[b.layer] or 2 if p ~= q then return p < q end if a.sub ~= b.sub then return a.sub < b.sub end return a.uid < b.uid end)
    for _, k in ipairs(regs) do
      local a = al * (k.al or 1)
      if k.kind == "line" and k.L1 and k.L2 then
        local function pt(L) local p, q, r, s = rect(L[2]) return p + (r - p) * FX[L[1]] + L[3], q + (s - q) * FY[L[1]] - L[4] end
        local p, q = pt(k.L1) local r, s = pt(k.L2)
        ops[#ops + 1] = { k = "line", r = { p, q, r, s }, c = k.ct or { 1, 1, 1, 1 }, w = k.th or 1, a = a }
      elseif k.layer ~= "HIGHLIGHT" then
        local p, q, r, s = rect(k)
        if p and k.kind == "text" and strip(k.text) ~= "" then
          ops[#ops + 1] = { k = "text", r = { p, q, r, s }, t = k.text, c = k.tc or { 1, 1, 1, 1 }, f = tostring(k.F and k.F[1] or "Inter"), z = k.F and k.F[2] or 12, j = k.j or "CENTER", nat = twidth(k), wrap = k.wrap ~= false, a = a, id = k.uid }
        elseif p and k.kind == "tex" and (k.ct or k.tex) then
          ops[#ops + 1] = { k = "tex", r = { p, q, r, s }, ct = k.ct, tex = k.tex and tostring(k.tex), vc = k.vc, uv = k.uv, sl = k.slice, g = k.grad, a = a }
        end
      end
    end
    for _, k in ipairs(frs) do walk(k, al) end
  end
  walk(root, 1)
  return ops
end
local out = {}
local function shot(name, key, a) HB_ = MarginHub MarginHub.open(key, a) if MarginHub.lastError then print("ERROR", key, MarginHub.lastError) MarginHub.lastError = nil end
  out[#out + 1] = J(name) .. ":" .. J(dump(MarginToolsHub)) end
local B = MarginPrices.best["1:113"]
-- a price file from before 12/21/2026: made-up amounts, so the pages can be looked at
for i, f in ipairs(B.flips or {}) do if not f[9] then f[9] = (i * 7) % 23 + 1 f[10] = f[9] * f[6] end end
if B.flip and not B.flip[9] and B.flips then B.flip = B.flips[1] end
for i, c in ipairs(B.crafts or {}) do if not c[10] then c[10] = i % 9 == 0 and -1 or i % 5 == 0 and 4 or 30 + i * 13 end end
if arg[1] ~= "graphite" then
  d.startDone = nil shot("start", "home") d.startDone = true
  shot("empty_home", "home") shot("empty_gold", "gold") shot("empty_auctions", "auctions") shot("empty_list", "list")
end
-- a busy player
d.nodes = {} for i = 1, 60 do d.nodes[i] = "1428,0.5,0.5," .. ({ 13463, 13464, 13465, 13466, 13467, 13468, 10620, 12363 })[i % 8 + 1] .. "," .. (now - i * 9000) end
d.runs = {}
for i, w in ipairs({ "Blackrock Spire: Lower", "Stratholme: Live", "Dire Maul: North", "Scholomance", "Blackrock Depths" }) do
  d.runs[i] = { i = w:match("^[^:]+"), w = w, secs = 2300 + i * 200, clear = i ~= 2 and 2240 + i * 190 or nil, value = 210000 * i, cv = 200000 * i, start = now - 90000 * i, b = {} } end
d.history = {} for i = 1, 6 do d.history[i] = { by = { gather = 250000 * i, skin = 9000 }, money = 12000, active = 1800 + i * 300, zone = ({ "Burning Steppes", "Felwood", "Winterspring" })[i % 3 + 1], start = now - 86400 * i } end
d.current = { by = { gather = 412000, mobs = 23000 }, money = 8123, active = 2400, zone = "Burning Steppes", zones = { ["Burning Steppes"] = 9 }, n = { herb = 30, ore = 11 }, lastAt = now, start = now - 2400, loots = 40, items = {} }
d.sales = {} for i = 1, 5 do d.sales[i] = (now - i * 4000) .. ",1,113," .. ({ 13468, 13463, 12359, 14047, 13510 })[i] .. "," .. i * 2 .. ",15300" end
d.ledger = {} for i = 0, 29 do d.ledger[date("%Y-%m-%d", now - i * 86400)] = { ["A-"] = { ah = 900000 * ((i * 7) % 5), loot = 60000, quest = 20000, vendor = 30000, spent = -500000 * ((i * 3) % 4), ahbuy = -90000 } } end
d.myAuctions = { ["Suln-"] = { listed = 9, sold = 1, under = 2, checked = 4, items = 4, at = now - 4000, mail = 0, list = { { 13468, 1, 1530000, 1 }, { 13463, 20, 15300, 0 }, { 14047, 40, 2300 }, { 13510, 2, 990000, 1 } } } }
MarginMail.onWay = function() return 1234500, 3, 1, 900, {} end
MarginScannerDB.disenchant = { ["d:1"] = "3;11176:7:3,16204:4:2", ["d:2"] = "3;14344:2:2" }
MarginCooldowns.list = function() return { { key = "mooncloth", name = "Mooncloth", char = "Alt", readyAt = now + 90000 }, { key = "r:Transmute: Arcanite", name = "Transmute: Arcanite", char = "Suln", me = true, ready = true, readyAt = now } } end
local c = B.crafts[1]
local buy = {} for _, m in ipairs(c[9]) do buy[#buy + 1] = { m[1], m[3] } end
MarginShop.addTable({ make = { { c[6], 1, c[1] } }, buy = buy })
BAG[c[9][1][1]] = 99
local rid = B.route[1]
for _, x in ipairs({ { "home", "home" }, { "house", "house" }, { "crafts", "crafts" }, { "craft", "craft", c[1] }, { "yours", "yours" }, { "routes", "routes" }, { "route", "route", rid }, { "here", "here" }, { "nodes", "nodes" },
  { "market", "market" }, { "flips", "flips" }, { "flip", "flip", B.flips[1][1] }, { "item", "item", 13468 }, { "moves", "moves" }, { "de", "de" }, { "dungeons", "dungeons" }, { "dungeon", "dungeon", "Blackrock Spire: Lower" }, { "runs", "runs" }, { "boards", "boards" },
  { "list", "list" }, { "auctions", "auctions" }, { "gold", "gold" }, { "ledger", "ledger" }, { "settings", "settings", "FEATURES" }, { "settings_look", "settings", "LOOK" }, { "settings_ah", "settings", "AUCTION HOUSE" }, { "settings_prof", "settings", "PROFESSIONS" }, { "settings_gath", "settings", "ROUTES AND GATHERING" }, { "settings_gold", "settings", "GOLD PER HOUR" }, { "settings_share", "settings", "SHARE" }, { "settings_gen", "settings", "GENERAL" }, { "settings_tips", "settings", "TOOLTIPS" } }) do shot(x[1], x[2], x[3]) end
d.gatherShow = { [MarginBags.who()] = "ore" } shot("routes_ore", "routes") d.gatherShow = nil
-- the Raid page: as it opens, a row opened, another class
UnitClass = function() return "Priest", "PRIEST" end
BAG[250337], BAG[13444], BAG[20520] = 4, 4, 6
d.raid = { who = { [MarginBags.who()] = "Priest|Holy" } }
shot("raid", "raid")
local R = MarginHub.pages.raid.frame
R.open, R.follow = 13444, 13444 MarginHub.refresh() out[#out + 1] = J("raid_open") .. ":" .. J(dump(MarginToolsHub))
R.add.scripts.OnClick(R.add) d.raid.c = { ["Priest|Holy"] = { off = { [13511] = true }, n = {}, sw = { [13444] = 13443 } } } R.open = nil MarginHub.refresh() out[#out + 1] = J("raid_changed") .. ":" .. J(dump(MarginToolsHub))
R.choosing = true MarginHub.refresh() out[#out + 1] = J("raid_class") .. ":" .. J(dump(MarginToolsHub))
d.raid.who[MarginBags.who()] = "Mage|Fire" shot("raid_mage", "raid")
local f = io.open(HERE .. "/ops.json", "w") f:write("{" .. table.concat(out, ",") .. "}") f:close()
print("pages", #out)
