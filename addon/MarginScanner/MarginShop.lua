-- Margin Tools shopping list. On margintools.app, "Send to Margin Tools" copies a short code with a craft's
-- auction house materials; in game, /margin list opens a box to paste it. The list shows in the auction house
-- panel (MarginAuction.lua) with a Search button per material, and counts what's in your bags. It stays until
-- everything's bought (cleared when you close the auction house) or you clear it.
-- An Auctionator list works too: Name^"Rough Stone";;;;;;;;;;;;;46^"Linen Cloth";...;50 (names, looked up in the price file).
-- Code (house=eu:113 for a European one): MARGIN1;house=113;make=<crafted item>x<crafts>,...;buy=<item>x<qty>,...

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local MS = {}
-- Forever has only C_Item.GetItemInfo (the old global is gone); older clients and the tests the global.
local function GetItemInfo(id) local f = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo if f then return f(id) end end
ns.MarginShop = MS

local GOLDC, GREYC = "|cffd6b26a", "|cff9ba2b8"
ns.MarginUI.onTheme(function(S) GOLDC = S.gold GREYC = S.grey end)   -- colour theme
local function say(t) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. t) end
local function db() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end

-- The list: { make = { {id, n}, ... }, buy = { {id, n}, ... } } (kept in the order it was pasted).
function MS.list()
  local d = db()
  local l = d and d.shop
  if type(l) == "table" and type(l.buy) == "table" and #l.buy > 0 then return l end
  return nil
end

-- Auctionator's export: the list's name, then ^ and an item each: its name (in quotes for an exact search), settings
-- between semicolons, how many at the end (none: 1). Several lists come a line each. unknown = names Margin doesn't know.
local byName
local function idOf(name)
  if not byName then
    byName = {}
    for _, e in ipairs(ns.MarginItems and ns.MarginItems.names() or {}) do byName[e.low] = byName[e.low] or e.id end
    if not next(byName) then byName = nil return nil end   -- (no price file yet)
  end
  return byName[name:lower()]
end
local function parseAuctionator(text)
  if not text:find("%^") or #text > 60000 then return nil end
  local out, at = { make = {}, buy = {}, unknown = {} }, {}
  for line in text:gmatch("[^\r\n]+") do
    local first = true
    for part in line:gmatch("[^%^]+") do
      if not first then
        local name = part:match('^%s*"([^"]*)"') or part:match("^%s*([^;]*)")
        name = name:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
        local n = tonumber(part:match(";%s*(%d+)%s*$")) or 1
        local id = name ~= "" and idOf(name)
        if id and n > 0 and n <= 100000 then
          if at[id] then at[id][2] = at[id][2] + n
          else at[id] = { id, n } out.buy[#out.buy + 1] = at[id] end
        elseif name ~= "" then out.unknown[#out.unknown + 1] = name end
      end
      first = false
    end
  end
  if #out.buy == 0 then return nil end
  return out
end

function MS.parse(text)
  if not tostring(text or ""):gsub("%s", ""):lower():find("margin1;", 1, true) then return parseAuctionator(tostring(text or "")) end
  text = tostring(text or ""):gsub("%s", "")
  local body = text:match("MARGIN1;(.+)$") or text:match("margin1;(.+)$")
  if not body then return nil end
  local out = { make = {}, buy = {} }
  for part in body:gmatch("[^;]+") do
    local key, val = part:match("^(%a+)=(.*)$")
    key = key and key:lower()
    if key == "house" then   -- the site's house (used if you haven't picked one here); "eu:113" is a European one
      local side, n = val:lower():match("^(%a*):?(%d+)$")
      if n and (side == "eu") == (ns.MarginUI.region() == "eu") then out.house = tonumber(n) end
    elseif key == "make" or key == "buy" then
      for id, n in val:gmatch("(%d+)[xX](%d+)") do
        id, n = tonumber(id), tonumber(n)
        if id and n and n > 0 and n <= 100000 and id < 10000000 then out[key][#out[key] + 1] = { id, n } end
      end
    end
  end
  if #out.buy == 0 then return nil end
  return out
end

local function merge(into, from)
  for _, e in ipairs(from) do
    local found = false
    for _, x in ipairs(into) do
      if x[1] == e[1] and x[3] == e[3] then x[2], x.r = x[2] + e[2], x.r or e.r found = true break end
    end
    if not found then into[#into + 1] = { e[1], e[2], e[3], r = (tonumber(e[1]) or 0) == 0 and e.r or nil } end   -- e[3]: a name, for crafts with no item (enchants)
  end
end

-- Adds a pasted code to the list. Returns the number of materials added, or nil if the code isn't a Margin list.
function MS.add(text)
  if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("list") end
  local p = MS.parse(text)
  local n = MS.addTable(p)
  if n and p.unknown and #p.unknown > 0 then
    say("left out, not an item Margin knows: " .. table.concat(p.unknown, ", ", 1, math.min(#p.unknown, 8)) .. (#p.unknown > 8 and " and " .. #p.unknown - 8 .. " more" or "") .. ".")
  end
  -- the code says which auction house the site priced it at: with none picked here yet, that's yours now (one step
  -- fewer for a new player). A house you picked is never changed by a list.
  local d = db()
  local G = ns.MarginGold
  if n and p.house and d and not d.house and G and G.houseChoices and G.setHouse then
    for _, h in ipairs(G.houseChoices() or {}) do
      if tostring(h.key):match(":(%d+)$") == tostring(p.house) then G.setHouse(h.key) break end
    end
  end
  return n
end

-- Adds { make = { {id, n, name?, ask?}, ... }, buy = { {id, n}, ... } } (a pasted code, a recipe from the profession window,
-- or a craft request: ask = { key, who, mats, brings }, whose craft it is and what they bring). A craft's r = { many, mats =
-- { { id, n }, ... } } is what one takes, for a recipe none of your characters may have.
local entry, needs, dues, takeOff   -- (below)
function MS.addTable(p)
  local d = db()
  if not (p and d) then return nil end
  local l = MS.list() or { make = {}, buy = {}, due = {} }
  local due, before, had = dues(l), needs(), {}
  for _, e in ipairs(l.buy) do had[e[1]] = e[2] end
  merge(l.make, p.make)
  merge(l.buy, p.buy)
  if type(p.ask) == "table" and p.ask.key then   -- what a craft request put here, so exactly that can go again (MS.dropAsk)
    local mine = { make = {} }   -- (its materials: dues)
    for _, e in ipairs(p.make) do mine.make[e[1]] = (mine.make[e[1]] or 0) + e[2] end
    l.asks = type(l.asks) == "table" and l.asks or {}
    l.asks[p.ask.key] = mine
  end
  d.shop = #l.buy > 0 and l or nil   -- (crafts whose buyer brings everything: nothing to buy, they're in MS.crafts)
  MS.addCrafts(p.make)
  -- what the crafts need of it, all of them: some may be waiting for what's in your bags already (the list cleared itself
  -- once it was bought), and five more bags need another five bags' worth, not "you have it"
  if #(p.make or {}) > 0 and #l.buy > 0 then
    local need, seen = needs(), {}
    for _, b in ipairs(p.buy) do
      local id = b[1]
      local e, want = entry(l, id), need[id] or 0
      if e and want > 0 and not seen[id] then
        seen[id] = true
        local other = (had[id] or 0) - (due[id] or 0)   -- the raid page's, a pasted list's
        local extra = e[2] - (had[id] or 0) - (want - (before[id] or 0))   -- (more than these crafts take)
        e[2], due[id] = math.max(0, other) + math.max(0, extra) + want, want
      end
    end
  end
  if ns.MarginAuction and ns.MarginAuction.redraw then ns.MarginAuction.redraw() end
  MS.addedAt = GetTime and GetTime() or nil   -- (the main window says it landed: MarginHubFan.lua)
  return #p.buy
end

-- A part of the list that belongs to something you can change afterwards (2.0's Raid page: "raid:Priest|Holy"). Setting
-- it again swaps its old counts for the new ones, so a changed raid never leaves its old items behind or counts twice;
-- what crafts or a pasted list put there stays. wants: { {id, n}, ... }.
function entry(l, id) for i, e in ipairs(l and l.buy or {}) do if e[1] == id then return e, i end end end
function MS.part(name)
  local l = MS.list()
  return l and type(l.parts) == "table" and l.parts[name] or nil
end
function MS.setPart(name, wants)
  local d = db()
  if not d then return end
  local l = MS.list() or { make = {}, buy = {}, due = {} }
  l.parts = type(l.parts) == "table" and l.parts or {}
  local old, new, ids, seen = l.parts[name] or {}, {}, {}, {}
  for _, w in ipairs(wants) do new[w[1]] = w[2] ids[#ids + 1] = w[1] seen[w[1]] = true end
  for id in pairs(old) do if not seen[id] then ids[#ids + 1] = id end end
  for _, id in ipairs(ids) do
    local e, at = entry(l, id)
    local n = math.max(0, (e and e[2] or 0) - (old[id] or 0)) + (new[id] or 0)   -- (taken off the list by hand: nothing to swap)
    if e and n == 0 then table.remove(l.buy, at)
    elseif e then e[2] = n
    elseif n > 0 then l.buy[#l.buy + 1] = { id, n } end
  end
  l.parts[name] = next(new) and new or nil
  d.shop = #l.buy > 0 and l or nil
  if next(new) then MS.addedAt = GetTime and GetTime() or nil end
  if ns.MarginAuction and ns.MarginAuction.redraw then ns.MarginAuction.redraw() end
end
-- Whether the list already holds exactly this part.
function MS.partDone(name, wants)
  local old, l = MS.part(name), MS.list()
  if not old or #wants == 0 then return false end
  local n = 0
  for _ in pairs(old) do n = n + 1 end
  for _, w in ipairs(wants) do
    local e = entry(l, w[1])
    if old[w[1]] ~= w[2] or not e or e[2] < w[2] then return false end
  end
  return n == #wants
end

-- keepCrafts: the list cleared itself because everything was bought, so what you meant to craft stays queued.
-- Cleared by you (no keepCrafts): for 10 seconds every Clear link reads Undo and puts it all back (12/16).
local UNDO_FOR = 10
local function copy(t)
  if type(t) ~= "table" then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = copy(v) end
  return o
end
local function now() return GetTime and GetTime() or time() end
-- Every window that shows the list (or its Clear link): redrawn after Clear, Undo, and when Undo runs out.
function MS.redrawAll()
  if ns.MarginAuction and ns.MarginAuction.redraw then pcall(ns.MarginAuction.redraw) end
  if ns.MarginBuyQueue and ns.MarginBuyQueue.refresh then pcall(ns.MarginBuyQueue.refresh) end
  if ns.MarginHome and ns.MarginHome.refresh then pcall(ns.MarginHome.refresh) end
  if ns.MarginProfession and ns.MarginProfession.refreshAll then pcall(ns.MarginProfession.refreshAll) end
end
function MS.canUndo()
  local u = MS.undo
  if not u then return false end
  local d = db()
  if MS.list() or d and type(d.crafts) == "table" and #d.crafts > 0 or now() - u.at > UNDO_FOR then MS.undo = nil return false end   -- a new list ends it too
  return true
end
-- "List cleared (3 materials)."
function MS.undoText()
  local u = MS.canUndo() and MS.undo
  if not u then return nil end
  if u.n == 0 then return "Crafts cleared." end
  return "List cleared (" .. u.n .. (u.n == 1 and " material" or " materials") .. ")."
end
function MS.undoClear()
  if not MS.canUndo() then return false end
  local u, d = MS.undo, db()
  MS.undo = nil
  if not d then return false end
  d.shop, d.crafts = u.shop, u.crafts
  MS.forgetFor()
  MS.redrawAll()
  return true
end
function MS.clear(keepCrafts)
  MS.justBought = nil
  local d = db()
  if not keepCrafts and d and (MS.list() or #MS.crafts() > 0) then
    local at = now()
    MS.undo = { shop = copy(d.shop), crafts = copy(d.crafts), n = MS.list() and #d.shop.buy or 0, at = at }
    if C_Timer and C_Timer.After then
      C_Timer.After(UNDO_FOR + 0.1, function()
        if MS.undo and MS.undo.at == at and now() - at >= UNDO_FOR then MS.undo = nil MS.redrawAll() end
      end)
    end
  end
  if d then d.shop = nil if not keepCrafts then d.crafts = nil end end
  MS.forgetFor()
  MS.lastSearch = nil
  if ns.MarginAuction and ns.MarginAuction.redraw then ns.MarginAuction.redraw() end
end

-- ---------------------------------------------------------------- crafts to make (1.6.0, "Ready to craft")
-- What the shopping list was for: { {id = crafted item, n = crafts, name?, made = items made since, last = { [character] =
-- how many they had when last looked }, at = time, asks = { { key, who, mats, brings, n }, ... } }, ... }: asks are the
-- crafts among n that a craft request is for. Kept after the list itself is bought and cleared; an entry goes when you've
-- crafted it (your bags show the items), when you dismiss it, or after 7 days. Shared by your characters like the list.
local function onList(id)   -- its materials are still to be bought: not forgotten after a week
  local l = MS.list()
  for _, e in ipairs(l and type(l.make) == "table" and l.make or {}) do if e[1] == id then return true end end
  return false
end
function MS.crafts()
  local d = db()
  if not d then return {} end
  d.crafts = type(d.crafts) == "table" and d.crafts or {}
  local now = time()
  for i = #d.crafts, 1, -1 do
    if now - (d.crafts[i].at or now) > 7 * 86400 and not onList(d.crafts[i].id) then table.remove(d.crafts, i) end
  end
  return d.crafts
end
-- Counted as your bags change, each character from what they had: handing the potions over doesn't bring the craft back, and
-- switching to a character who carries some doesn't finish it. (With the bank: putting some away and back isn't making them.)
local meKey   -- (below)
local function held(id)
  local all = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, true)) or (GetItemCount and GetItemCount(id, true)) or 0
  return math.max(MS.have(id), tonumber(all) or 0)
end
local function fresh(c)   -- made since it was last looked at
  if MS.loading then return 0 end   -- (just logged in: the counts can still be 0)
  local me, n = meKey() or "?", held(c.id)
  if type(c.last) ~= "table" then c.last = {} c.made = math.max(0, MS.have(c.id) - (c.base or 0)) end   -- (from before 2.0.9)
  c.last[me] = c.last[me] or n
  return math.max(0, n - c.last[me])
end
local function tally(c)
  if MS.loading then return end
  c.made = (tonumber(c.made) or 0) + fresh(c)
  c.last[meKey() or "?"] = held(c.id)
end
function MS.addCrafts(make)
  local list = MS.crafts()
  for _, e in ipairs(make or {}) do
    local id, n = tonumber(e[1]), tonumber(e[2]) or 1
    if id and id > 0 then
      local found
      for _, c in ipairs(list) do if c.id == id then found = c break end end
      if found then found.n, found.at = found.n + n, time()
      else found = { id = id, n = n, name = e[3], base = MS.have(id), made = 0, last = { [meKey() or "?"] = held(id) }, at = time() } list[#list + 1] = found end
      if type(e.r) == "table" then found.r = e.r end
      local a = e[4]
      if type(a) == "table" then
        found.asks = type(found.asks) == "table" and found.asks or {}
        found.asks[#found.asks + 1] = { key = a.key, who = a.who, mats = a.mats, brings = a.brings, n = n }
      end
    end
  end
  MS.forgetFor()
end
-- What an item is made of, when Margin knows: { many, mats = { { id, n }, ... } }.
local function recipeOf(id) return ns.MarginRequests and ns.MarginRequests.matsOf and ns.MarginRequests.matsOf(id) or nil end
local function recipeFor(c) return recipeOf(c.id) or type(c.r) == "table" and type(c.r.mats) == "table" and c.r or nil end   -- (or what it was added with)
-- Crafts still to make of an entry, given how many the recipe makes each time.
function MS.craftsLeft(c, perCraft)
  if not perCraft then local r = recipeOf(c.id) perCraft = r and r.many end
  local more = fresh(c)   -- (first: it brings an older entry up to date)
  return math.max(0, c.n - math.floor(((tonumber(c.made) or 0) + more) / math.max(perCraft or 1, 1)))
end
-- A request that's done (or no longer yours to do): its crafts go, what you had made of them, and what it had you buy.
function MS.dropAsk(key)
  local list, was = MS.crafts(), MS.list()
  if was then dues(was) end   -- (a list from before: what it asked for while the request still stood)
  for i = #list, 1, -1 do
    local c = list[i]
    local r = type(c.asks) == "table" and recipeOf(c.id)
    local many = r and r.many or 1
    tally(c)
    local made = c.n - MS.craftsLeft(c, many)
    for k = 1, type(c.asks) == "table" and #c.asks or 0 do
      local a = c.asks[k]
      if a and a.key == key then
        local mine = math.min(made, a.n)   -- (the oldest ask's are made first, as MS.toCraft counts them)
        c.n, c.made = c.n - a.n, math.max(0, (c.made or 0) - mine * many)
        table.remove(c.asks, k)
        break
      end
      made = math.max(0, made - a.n)
    end
    if c.n <= 0 then table.remove(list, i) end
  end
  takeOff()
  -- and from what the list says it's for ("Flask x5")
  local l = MS.list()
  local mine = l and type(l.asks) == "table" and l.asks[key]
  if type(mine) == "table" then
    l.asks[key] = nil
    for i = #l.make, 1, -1 do
      local e = l.make[i]
      if not e[3] then e[2] = e[2] - (type(mine.make) == "table" and tonumber(mine.make[e[1]]) or 0) end   -- (one with a name came from elsewhere)
      if e[2] <= 0 then table.remove(l.make, i) end
    end
  end
  if ns.MarginAuction and ns.MarginAuction.redraw then ns.MarginAuction.redraw() end
  MS.forgetFor()
end
-- What's left to craft, a line per craft and buyer, with its materials (option 1 of Zach's mockup, 12/27/2026):
-- { { id, name?, n = crafts, many, who?, mats? = { { id, n, how }, ... } }, ... }. how: "bring" (the buyer brings it),
-- "have" (you do, not counted twice between crafts) or "buy". got: a "bring" you could already make it with.
local function lines()
  local out = {}
  local function line(c, r, n, a)
    if n <= 0 then return end
    local x = { id = c.id, name = c.name, n = n, many = r and r.many or 1, who = a and (a.who or "?") or nil }
    out[#out + 1] = x
    if not r or #r.mats == 0 then return end
    x.mats = {}
    for i, m in ipairs(r.mats) do
      local id, need = m[1], m[2] * n
      local bring = a and (a.mats == "h" or a.mats == "s" and type(a.brings) == "table" and a.brings[id] == true) or false
      x.mats[i] = { id, need, bring and "bring" or "buy" }
    end
  end
  for _, c in ipairs(MS.crafts()) do
    local r = recipeFor(c)
    local made, own = c.n - MS.craftsLeft(c, r and r.many), c.n
    for _, a in ipairs(type(c.asks) == "table" and c.asks or {}) do
      local done = math.min(made, a.n)
      made, own = made - done, own - a.n
      line(c, r, a.n - done, a)
    end
    line(c, r, own - math.min(made, math.max(0, own)))
  end
  -- crafts with no item of their own (enchants) are only on the list itself
  local l = MS.list()
  for _, e in ipairs(l and l.make or {}) do
    if not (tonumber(e[1]) and tonumber(e[1]) > 0) then line({ id = 0, name = e[3] }, type(e.r) == "table" and type(e.r.mats) == "table" and e.r or nil, e[2]) end
  end
  return out
end
function MS.toCraft()
  local out, pool = lines(), {}
  for _, x in ipairs(out) do for _, m in ipairs(x.mats or {}) do pool[m[1]] = pool[m[1]] or MS.owned(m[1]) end end
  -- what you own goes to the crafts you supply yourself first, in order; what's over could stand in for a buyer's
  for _, how in ipairs({ "buy", "bring" }) do
    for _, x in ipairs(out) do for _, m in ipairs(x.mats or {}) do
      if m[3] == how and pool[m[1]] >= m[2] then
        pool[m[1]] = pool[m[1]] - m[2]
        if how == "buy" then m[3] = "have" else m.got = true end
      end
    end end
  end
  return out
end
-- How much of each material what's left to craft takes, without what a buyer brings: { [id] = n }.
function needs()
  local t = {}
  for _, x in ipairs(lines()) do
    for _, m in ipairs(x.mats or {}) do if m[3] ~= "bring" then t[m[1]] = (t[m[1]] or 0) + m[2] end end
  end
  return t
end
-- How much of what a list asks for is for the crafts: { [material] = n }. The rest is the raid page's, a pasted list's or
-- yours, and stays whatever the crafts do. A material that isn't in it isn't on the list for a craft.
function dues(l)
  if type(l.due) ~= "table" then   -- (a list from before 12/29/2026)
    l.due = {}
    local need = type(l.make) == "table" and #l.make > 0 and needs() or {}
    for _, e in ipairs(l.buy) do if need[e[1]] then l.due[e[1]] = math.min(e[2], need[e[1]]) end end
  end
  return l.due
end
-- What you've made takes its own materials off the list (Zach, 12/29/2026: "Fix it"): they're used up, and asking for them
-- again would have you buy too much. A craft you're not making any more takes them along too. True when the list asks for less now.
function takeOff()
  local d, l = db(), MS.list()
  if not l or MS.loading then return false end
  local due, need, less = dues(l), needs(), false
  for i = #l.buy, 1, -1 do
    local e = l.buy[i]
    local was, want = due[e[1]], need[e[1]] or 0
    if was and want < was then
      e[2], due[e[1]], less = e[2] - (was - want), want > 0 and want or nil, true
      if e[2] <= 0 then table.remove(l.buy, i) end
    end
  end
  if #l.buy == 0 then d.shop = nil end
  return less
end
-- How many more of something to craft (the Shopping list's minus and plus, Zach, 12/29/2026). x: a line of MS.toCraft that
-- nobody asked you for, n: crafts, 0 takes it off. What's left to buy follows, and only by what this craft takes: what the
-- raid page or a pasted list put there stays. A material you took off the list, or that was left out because a vendor
-- sells it, isn't put back. False when nothing changed, or when Margin doesn't know what it's made of.
function MS.setCraft(x, n)
  local d = db()
  n = math.max(0, math.floor(tonumber(n) or 0))
  if not d or x.who then return false end
  local function same(id, name) return (tonumber(id) or 0) == x.id and (x.id > 0 or name == x.name) end
  local now
  for _, y in ipairs(MS.toCraft()) do if not y.who and same(y.id, y.name) then now = y end end
  if not (now and now.mats) or n == now.n then return false end
  local by = n - now.n
  local l = MS.list() or { make = {}, buy = {}, due = {} }
  l.make = type(l.make) == "table" and l.make or {}
  local due = dues(l)
  for i = #MS.crafts(), 1, -1 do
    local c = MS.crafts()[i]
    if x.id > 0 and c.id == x.id then
      c.n, c.at = c.n + by, time()
      if n == 0 and not (type(c.asks) == "table" and #c.asks > 0) then table.remove(MS.crafts(), i) end
    end
  end
  local mine = false   -- on the list it was added with
  for i = #l.make, 1, -1 do
    local e = l.make[i]
    if same(e[1], e[3]) then
      mine, e[2] = true, e[2] + by
      if e[2] <= 0 then table.remove(l.make, i) end
    end
  end
  if not mine and by > 0 then l.make[#l.make + 1] = { x.id, by } end
  local after = needs()
  for _, m in ipairs(now.mats) do
    local id = m[1]
    local want = after[id] or 0
    local e, at = entry(l, id)
    if e and (by > 0 or due[id]) then
      e[2], due[id] = math.max(e[2] - (due[id] or 0), 0) + want, want > 0 and want or nil
      if e[2] <= 0 then table.remove(l.buy, at) end
    elseif not e and by > 0 and not mine then l.buy[#l.buy + 1], due[id] = { id, want }, want end
  end
  d.shop = #l.buy > 0 and l or nil
  MS.forgetFor()
  MS.redrawAll()
  return true
end
-- What a material on the list is for: "for Major Mana Potion", "for 2 crafts", nil when it's for no craft Margin knows.
-- Buy redraws many times a second, so it's worked out when the crafts change, else every 5 seconds (names load late).
local forWhat, forAt
function MS.forgetFor() forWhat = nil end
function MS.forText(id)
  if not forWhat or now() - forAt > 5 or now() < forAt then
    forWhat, forAt = {}, now()
    local crafts, by, all = MS.toCraft(), {}, 0
    local seen = {}
    for _, x in ipairs(crafts) do
      if not seen[x.id .. (x.name or "")] then seen[x.id .. (x.name or "")] = true all = all + 1 end
      for _, m in ipairs(x.mats or {}) do
        if m[3] ~= "bring" then
          by[m[1]] = by[m[1]] or {}
          local t = by[m[1]]
          local k = x.id > 0 and x.id or x.name or 0
          if t[#t] ~= k then t[#t + 1] = k end
        end
      end
    end
    for mat, t in pairs(by) do
      local names = {}
      for i, c in ipairs(t) do names[i] = type(c) == "string" and c or MS.name(c) end
      forWhat[mat] = { #t == 1 and ("for " .. names[1]) or #t == all and all > 2 and ("for all " .. all .. " crafts") or ("for " .. #t .. " crafts"), names }
    end
  end
  local f = forWhat[id]
  if f then return f[1], f[2] end
end
-- Takes one material off the list (Buy your list: Shift+right-click). The list clears itself once nothing's left.
function MS.dropBuy(id)
  local l = MS.list()
  if not l then return end
  for i = #l.buy, 1, -1 do if l.buy[i][1] == id then table.remove(l.buy, i) end end
  dues(l)[id] = nil
  if #l.buy == 0 then MS.clear(true) end
  if ns.MarginAuction and ns.MarginAuction.redraw then ns.MarginAuction.redraw() end
end
function MS.dropCraft(id)
  local list, was = MS.crafts(), MS.list()
  if was then dues(was) end
  for i = #list, 1, -1 do if list[i].id == id then table.remove(list, i) end end
  takeOff()
  MS.forgetFor()
end

function MS.name(id)
  local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  if not name and GetItemInfo then name = GetItemInfo(id) end
  if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  return name or ("Item " .. id)
end

-- How many you carry (bags only).
function MS.have(id)
  local n = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or (GetItemCount and GetItemCount(id)) or 0
  return n or 0
end

-- What you own of an item for the list: your bags, plus what you bought at the auction house that is still in
-- the mail (WoW sends auction purchases to the mailbox). When you collect it, your bags catch up and that counts.
-- What you have elsewhere (1.7.6): this character's bank and every other character's bags and bank, from Margin's
-- counts (MarginBags). The list asks you to buy only what's left. Settings: "Count your bank and alts".
function MS.elsewhere(id)
  local d = db()
  if d and d.shopAlts == false then return 0, {} end
  if not (ns.MarginBags and ns.MarginBags.counts and ns.MarginBags.on and ns.MarginBags.on()) then return 0, {} end
  local _, rows = ns.MarginBags.counts(id)
  local n, where, byKey = 0, {}, {}
  -- only characters who can bring it to this auction house: same faction and same server (a character whose
  -- faction isn't known yet still counts, until they log in once with this version)
  local myFaction = ns.MarginBags.myFaction and ns.MarginBags.myFaction()
  local myRealm = (GetRealmName and GetRealmName()) or ""
  for _, r in ipairs(rows or {}) do
    if not r.me and ((myFaction and r.faction and r.faction ~= myFaction) or (r.realm and r.realm ~= myRealm)) then
      r = nil
    end
    if r then
      local extra = r.me and (r.bank or 0) or ((r.bags or 0) + (r.bank or 0))
      if extra > 0 then
        n = n + extra
        where[#where + 1] = { name = r.me and "your bank" or r.name, n = extra }
        byKey[r.key or r.name] = extra
      end
    end
  end
  return n, where, byKey
end
function meKey() return ns.MarginBags and ns.MarginBags.who and ns.MarginBags.who() or nil end
local function altsOn()
  local d = db()
  return not (d and d.shopAlts == false) and ns.MarginBags and ns.MarginBags.counts and ns.MarginBags.on and ns.MarginBags.on() and true or false
end
-- What you own of it for the list: this character's bags and bank, your other characters (MS.elsewhere), and
-- purchases still in the mail. A purchase is kept per character who bought it ({ base = what they had, qty }) and
-- counts only until it shows up in that character's counts (mail collected), then the record goes: the counts carry
-- it from there. (8 Dec triple check: a bank alt's purchase was counted twice, as bought and again in its bags, so
-- the list could say done while you were short; a second buyer's purchase replaced the first one's.)
function MS.owned(id)
  local have = MS.have(id)
  local extra, _, byKey = MS.elsewhere(id)
  byKey = byKey or {}
  local l = MS.list()
  local rec = l and type(l.bought) == "table" and l.bought[id]
  if type(rec) ~= "table" then return have + extra end
  if rec.qty ~= nil then   -- a purchase noted before 1.8.2 (this character's bags then)
    local want = (rec.base or 0) + (rec.qty or 0)
    if have >= want then l.bought[id] = nil return have + extra end
    return want + extra
  end
  local me, alts = meKey(), altsOn()
  local pending = 0
  for w, b in pairs(rec) do
    if type(b) == "table" then
      local want = (b.base or 0) + (b.qty or 0)
      local now
      if w == me then now = have + (byKey[me] or 0)
      elseif alts then now = byKey[w] or 0 end
      if now and now >= want then rec[w] = nil   -- arrived: the counts have it now
      elseif now then pending = pending + (want - now)
      else pending = pending + (b.qty or 0) end   -- (other characters not counted: just what they bought)
    end
  end
  if not next(rec) then l.bought[id] = nil end
  return have + extra + pending
end
-- "12 on Zachalt, 3 in your bank" for a row's tooltip, or nil.
function MS.whereText(id)
  local n, where = MS.elsewhere(id)
  if n == 0 then return nil end
  local parts = {}
  for _, w in ipairs(where) do parts[#parts + 1] = w.n .. (w.name == "your bank" and " in your bank" or (" on " .. w.name)) end
  return table.concat(parts, ", ")
end
local function noteBought(id, qty)
  local l = MS.list()
  if not l then return end
  l.bought = type(l.bought) == "table" and l.bought or {}
  local me = meKey() or "?"
  local rec = l.bought[id]
  if type(rec) ~= "table" or rec.qty ~= nil then rec = {} l.bought[id] = rec end   -- (an old-style record: started over)
  local b = rec[me]
  if type(b) ~= "table" then
    local _, _, byKey = MS.elsewhere(id)
    b = { base = MS.have(id) + ((byKey or {})[me] or 0), qty = 0 }   -- what you had (bags and bank) before buying
    rec[me] = b
  end
  b.qty = b.qty + qty
end
MS.noteBought = noteBought
-- Bags changed (mail collected, items mailed on): purchases that have arrived let go now, before they could move on
-- to another character and be counted twice.
function MS.settle()
  local crafts = MS.crafts()
  for i = #crafts, 1, -1 do
    tally(crafts[i])
    if recipeOf(crafts[i].id) and MS.craftsLeft(crafts[i]) == 0 then table.remove(crafts, i) MS.forgetFor() end   -- all made
  end
  if takeOff() then MS.forgetFor() MS.redrawAll() end
  local l = MS.list()
  if not (l and type(l.bought) == "table") then return end
  for id in pairs(l.bought) do MS.owned(id) end
end

function MS.done()
  local l = MS.list()
  if not l then return false end
  for _, e in ipairs(l.buy) do if MS.owned(e[1]) < e[2] then return false end end
  return true
end

-- "Runecloth Bag ×5", or "Runecloth Bag ×5, Mooncloth Robe ×2", or "3 crafts".
function MS.title()
  local l = MS.list()
  if not l then return nil end
  if #l.make == 0 then return nil end
  if #l.make > 2 then return #l.make .. " crafts" end
  local parts = {}
  for _, e in ipairs(l.make) do parts[#parts + 1] = (e[3] or MS.name(e[1])) .. " \195\151" .. e[2] end
  return table.concat(parts, ", ")
end

-- Search: open the item's listings in the auction house (Buy tab), or fall back to typing its name in the search bar.
local gotResults = {}   -- item ID -> results arrived since our last search for it

-- The auction house takes one search at a time: a click while the last search is still out would be dropped.
-- So a click then waits its turn (MS.queued) and goes through as soon as the auction house is ready.
MS.busy, MS.busyAt, MS.queued = nil, 0, nil
local function ready()
  if MS.busy and now() - MS.busyAt < 2 then return false end
  MS.busy = nil
  local AH = C_AuctionHouse
  if AH and AH.IsThrottledMessageSystemReady then
    local ok, r = pcall(AH.IsThrottledMessageSystemReady)
    if ok and r == false then return false end
  end
  return true
end
local function refreshPanel() if ns.MarginAuction and ns.MarginAuction.redraw then ns.MarginAuction.redraw() end end
local function run(kind, id)
  if kind == "buy" then MS.buy(id) else MS.search(id) end
end
-- Search and Buy buttons call this.
-- A queued click goes out the moment the auction house is ready: on its "ready" event, or at the latest when
-- this short retry sees it ready (the busy wait can end without an event).
local retrying, tries = false, 0
local function retry()
  tries = tries + 1
  if not MS.queued or tries > 30 then retrying = false return end   -- 3 s at most; the safety net covers the rest
  MS.tick()
  if MS.queued and C_Timer and C_Timer.After then C_Timer.After(0.1, retry) else retrying = false end
end
function MS.click(kind, id)
  -- "Get price" must ask inside the click, so it never waits in the queue
  if kind == "buy" and MS.pending and MS.pending.id == id and MS.pending.state == "click" then
    MS.queued = nil
    run(kind, id)
    refreshPanel()
    return
  end
  if ready() then MS.queued = nil run(kind, id)
  else
    MS.queued = { kind = kind, id = id }
    if not retrying and C_Timer and C_Timer.After then retrying, tries = true, 0 C_Timer.After(0.1, retry) end
  end
  refreshPanel()
end
function MS.tick()
  local q = MS.queued
  if q and ready() then
    MS.queued = nil
    run(q.kind, q.id)
    refreshPanel()
  end
end
function MS.search(id, retry)
  -- An open purchase (Buy without Confirm) holds up new searches: cancel it first, unless it's this item's own Buy.
  if MS.pending and not (MS.pending.id == id and MS.pending.state == "starting") then
    if C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
    MS.pending = nil
  end
  MS.lastSearch = id
  -- Already showing this item's listings: no new search (the auction house wouldn't send one), just the quantity.
  local bf = AuctionHouseFrame and AuctionHouseFrame.CommoditiesBuyFrame
  if type(bf) == "table" and bf.IsShown and bf:IsShown() and type(bf.GetItemID) == "function" and bf:GetItemID() == id then
    MS.fillQuantity(id)
    return
  end
  gotResults[id] = nil
  MS.busy, MS.busyAt = id, now()
  -- Searches sent close together can be held back by the auction house: if nothing comes back, ask once more.
  if not retry and C_Timer and C_Timer.After then
    C_Timer.After(3, function()
      local AH = C_AuctionHouse
      if gotResults[id] or MS.lastSearch ~= id or not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then return end
      if AH and AH.SendSearchQuery and AH.MakeItemKey then
        local sorts = { { sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0, reverseSort = false } }
        pcall(AH.SendSearchQuery, AH.MakeItemKey(id), sorts, false)
      end
    end)
  end
  local A, AH = AuctionHouseFrame, C_AuctionHouse
  if not (A and AH) then return end
  local key = AH.MakeItemKey and AH.MakeItemKey(id)
  local info = key and AH.GetItemKeyInfo and AH.GetItemKeyInfo(key)
  if info and A.SelectBrowseResult then
    local low = ns.MarginHouse and ns.MarginHouse.lowest and ns.MarginHouse.lowest[id] or 0
    if pcall(A.SelectBrowseResult, A, { itemKey = key, minPrice = low, totalQuantity = 0 }) then
      if info.isCommodity then MS.fillQuantity(id) end
      return
    end
  end
  local bar = A.SearchBar
  if bar and bar.SearchBox then
    pcall(function()
      if A.SetDisplayMode and AuctionHouseFrameDisplayMode then A:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy) end
      bar.SearchBox:SetText(MS.name(id))
      if bar.StartSearch then bar:StartSearch() end
    end)
  end
end

-- How many of an item the list still needs (0 if it's not on the list or you have enough).
function MS.missing(id)
  local l = MS.list()
  if not l then return 0 end
  for _, e in ipairs(l.buy) do
    if e[1] == id then return math.max(0, e[2] - MS.owned(id)) end
  end
  return 0
end

-- Whether any auction house has a price for it. What none has ever had (Brilliant Mana Oil, 12/23/2026) can't be bought
-- there. Remembered for as long as the price file is the same.
local anywhere, anywhereFrom = {}, nil
function MS.soldAnywhere(id)
  if anywhereFrom ~= ns.MarginPrices then anywhere, anywhereFrom = {}, ns.MarginPrices end
  if anywhere[id] == nil then
    local P, found = ns.MarginPrices or {}, false
    for _, t in ipairs({ P.normal or {}, type(P.raid) == "table" and P.raid.prices or {} }) do
      for _, line in pairs(t) do
        if type(line) == "string" and (line:find("," .. id .. ":", 1, true) or line:find("^" .. id .. ":")) then found = true break end
      end
    end
    for _, row in pairs(P.prices or {}) do if type(row) == "table" and row[id] then found = true break end end
    anywhere[id] = found
  end
  return anywhere[id]
end

-- Is it a commodity (cloth, ore, herbs...: bought by quantity, not listing by listing)? nil while the game looks it up.
function MS.isCommodity(id)
  local AH = C_AuctionHouse
  local key = AH and AH.MakeItemKey and AH.MakeItemKey(id)
  local info = key and AH.GetItemKeyInfo and AH.GetItemKeyInfo(key)
  if not info then return nil end   -- not looked up yet
  return info.isCommodity and true or false   -- (gear: false; "info.isCommodity or false or nil" gave nil)
end

-- After Search opens a commodity, put how many you still need in Blizzard's Quantity box (it resets when the
-- listings arrive, so set it again a moment later).
function MS.fillQuantity(id)
  local function set()
    local n = MS.missing(id)
    local bf = AuctionHouseFrame and AuctionHouseFrame.CommoditiesBuyFrame
    local d = type(bf) == "table" and bf.BuyDisplay
    if n <= 0 or type(d) ~= "table" or not (type(bf.GetItemID) == "function" and bf:GetItemID() == id) then return end
    if type(d.SetQuantitySelected) == "function" and pcall(d.SetQuantitySelected, d, n) then return end
    local q = d.QuantityInput
    if type(q) == "table" and type(q.SetQuantity) == "function" then pcall(q.SetQuantity, q, n) end
  end
  MS.wantFill = id
  if C_Timer and C_Timer.After then
    C_Timer.After(0.2, set)
    C_Timer.After(1.0, set)
  else set() end
end
-- When the listings arrive Blizzard resets the box to 1: fill it again right after.
local function fillAfterResults(id)
  if not id or MS.wantFill ~= id then return end
  if C_Timer and C_Timer.After then
    C_Timer.After(0.05, function() MS.fillQuantity(id) end)
    C_Timer.After(0.5, function() MS.fillQuantity(id) MS.wantFill = nil end)
  end
end

-- Buy: two clicks, like Blizzard's own. Buy asks the auction house for the price of what's still missing; the
-- panel then shows the total and a Confirm button. Only commodities, only the missing amount.
MS.pending = nil   -- { id, qty, state = "asking" | "ready" | "buying", unit, total }
-- The price is asked for once the item's listings have arrived (asking while the search is still out can be
-- dropped by the auction house, leaving "Getting the price..." forever). No listings after 1.5 s: ask anyway.
-- No price after 4 s: ask once more; after 8 s: give up and say so.
local function askPrice(p)
  local AH = C_AuctionHouse
  if MS.pending ~= p or p.state ~= "starting" then return end
  p.state, p.askedAt = "asking", now()
  local ok = pcall(AH.StartCommoditiesPurchase, p.id, p.qty)
  if not ok then MS.pending = nil say("couldn't ask the auction house for a price. Try Search and Blizzard's Buy button.") end
  if ns.MarginAuction and ns.MarginAuction.redraw then ns.MarginAuction.redraw() end
  if not (ok and C_Timer and C_Timer.After) then return end
  -- No answer in 2.5 s: on Forever an ask that didn't come straight from a click can go unanswered. Say so, and
  -- turn Buy into "Get price": that click asks again from the click itself, which the auction house answers.
  C_Timer.After(2.5, function()
    if MS.pending ~= p or p.state ~= "asking" or now() - p.askedAt < 2.4 then return end
    if AH.CancelCommoditiesPurchase then pcall(AH.CancelCommoditiesPurchase) end
    p.state = "click"
    if ns.MarginAuction and ns.MarginAuction.redraw then ns.MarginAuction.redraw() end
  end)
end
MS.askPrice = askPrice

function MS.buy(id)
  local AH = C_AuctionHouse
  local n = MS.missing(id)
  if n <= 0 or not (AH and AH.StartCommoditiesPurchase) then return end
  -- "Get price" (the last ask went unanswered): ask again, now, from this click
  local q = MS.pending
  if q and q.id == id and q.state == "click" then
    q.qty, q.state = n, "starting"
    askPrice(q)
    return
  end
  if MS.pending and AH.CancelCommoditiesPurchase then pcall(AH.CancelCommoditiesPurchase) end
  local p = { id = id, qty = n, state = "starting", at = now() }
  MS.pending = p
  pcall(MS.search, id)   -- show the item's listings in the auction house window while you confirm
  if ns.MarginAuction and ns.MarginAuction.redraw then ns.MarginAuction.redraw() end
  -- Its listings are already showing (after Search, or Blizzard's own window is on it): ask for the price right
  -- now, inside your click. No new search goes out in that case, so there'd be no "results arrived" to wait for,
  -- and an ask from a timer later can go unanswered on Forever.
  local bf = AuctionHouseFrame and AuctionHouseFrame.CommoditiesBuyFrame
  local showing = type(bf) == "table" and bf.IsShown and bf:IsShown() and type(bf.GetItemID) == "function" and bf:GetItemID() == id
  if showing or (gotResults[id] and MS.lastSearch == id and MS.busy ~= id) then askPrice(p) return end
  if C_Timer and C_Timer.After then
    C_Timer.After(1.5, function() askPrice(p) end)
  else
    askPrice(p)
  end
end

-- The next material still to buy that can be bought by quantity (for "Buy next").
function MS.nextToBuy()
  local l = MS.list()
  if not l then return nil end
  for _, e in ipairs(l.buy) do
    if MS.missing(e[1]) > 0 and MS.isCommodity(e[1]) == true and not (ns.MarginVendor and ns.MarginVendor.handles(e[1])) then return e[1] end
  end
  return nil
end

function MS.confirm()
  if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("buy") end
  local p, AH = MS.pending, C_AuctionHouse
  if not (p and p.state == "ready" and AH and AH.ConfirmCommoditiesPurchase) then return end
  p.state = "buying"
  pcall(AH.ConfirmCommoditiesPurchase, p.id, p.qty)
  if ns.MarginAuction and ns.MarginAuction.redrawSoon then ns.MarginAuction.redrawSoon() end
end

function MS.cancel()
  if MS.pending and C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
  MS.pending = nil
  if ns.MarginAuction and ns.MarginAuction.redraw then ns.MarginAuction.redraw() end
end

local buyEv = CreateFrame("Frame")
for _, e in ipairs({ "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_SUCCEEDED",
    "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_CLOSED" }) do
  pcall(buyEv.RegisterEvent, buyEv, e)
end
buyEv:SetScript("OnEvent", function(_, event, a1, a2)
  -- Settings > Features (1.9): off does nothing here, except tidy up when the auction house closes
  if event ~= "AUCTION_HOUSE_CLOSED" and ns.MarginUI.on and not ns.MarginUI.on("ah") then return end
  if event == "AUCTION_HOUSE_CLOSED" then MS.justBought = nil end
  if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then   -- (comes for every page of a scan: drawn again only when something waited for it)
    local waited = MS.queued or MS.pending or MS.busy
    MS.tick()
    if waited then ns.MarginAuction.redrawSoon() end
    return
  end
  if event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED" then
    local id = (event == "COMMODITY_SEARCH_RESULTS_UPDATED" and a1) or (type(a1) == "table" and a1.itemID) or nil
    if id then gotResults[id] = true end
    if id and MS.busy == id then MS.busy = nil end
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then fillAfterResults(id) end
    local p = MS.pending
    if p and p.state == "starting" and id == p.id then askPrice(p) end
    MS.tick()
    ns.MarginAuction.redrawSoon()
    return
  end
  local p = MS.pending
  if not p then return end
  -- The answer names no item: one that can't be for this many (a late answer to an ask before, for more) is left
  -- out. A new price while you're on Confirm replaces the shown one, so Confirm never goes ahead on an old total.
  local unit, total = tonumber(a1), tonumber(a2)
  if event == "COMMODITY_PRICE_UPDATED" and unit and total and total > unit * p.qty * 2 + p.qty then return end   -- (2x: room for any reading of "unit")
  if event == "COMMODITY_PRICE_UPDATED" and p.state == "ready" and unit and total then
    p.unit, p.total = unit, total
  elseif event == "COMMODITY_PRICE_UPDATED" and p.state == "asking" then
    p.unit, p.total, p.state = a1, a2, "ready"
    -- the quick buy window buys right away when the price is what the listings showed (MarginBuyQueue.onPrice)
    if ns.MarginHouse.time then ns.MarginHouse.time("buy", "price", p.id) end
    if p.quick and ns.MarginBuyQueue and ns.MarginBuyQueue.onPrice then pcall(ns.MarginBuyQueue.onPrice, p) end
  elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
    MS.pending = nil
    say("that price is gone: the listings changed. Click Buy again for the new price.")
  elseif event == "COMMODITY_PURCHASE_SUCCEEDED" and p.state == "buying" then
    MS.pending = nil
    noteBought(p.id, p.qty)
    MS.justBought = { id = p.id, qty = p.qty, total = p.total }
    if ns.MarginHouse.time then ns.MarginHouse.time("buy", "done", p.id) end
    say("bought " .. p.qty .. " " .. MS.name(p.id) .. (p.total and (" for " .. ((ns.MarginGold and ns.MarginGold.coins and ns.MarginGold.coins(p.total, true)) or p.total)) or "") .. ".")
  elseif event == "COMMODITY_PURCHASE_FAILED" then
    MS.pending = nil
    say("the purchase didn't go through (listings may have sold). Click Buy to try again.")
  elseif event == "AUCTION_HOUSE_CLOSED" then
    MS.pending = nil
    MS.justBought = nil
  end
  -- the quick buy window moves on in this very frame (the next item, its price, a button to press)
  if p.quick and ns.MarginBuyQueue and ns.MarginBuyQueue.answered then pcall(ns.MarginBuyQueue.answered) end
  ns.MarginAuction.redrawSoon()
end)

-- ---------------------------------------------------------------- the paste window (/margin list)
local box
local function build()
  local MA = ns.MarginAuction
  local f = CreateFrame("Frame", "MarginToolsShopPaste", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(320, 168)
  f:SetPoint("CENTER", 0, 120)
  if ns.MarginUI then ns.MarginUI.fade(f) end
  f:SetFrameStrata("FULLSCREEN_DIALOG")   -- above the home screen it opens from
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if ns.MarginUI then ns.MarginUI.place(f, "paste") end
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  if ns.MarginUI then ns.MarginUI.round(f, 6) end
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  if ns.MARGIN_TITLE_FONT then f.title:SetFont(ns.MARGIN_TITLE_FONT, 11, "") end
  f.title:SetText(("MARGIN TOOLS  " .. ns.MarginUI.S.grey .. "\194\183 SHOPPING LIST|r"))
  f.band = ns.MarginUI.titleBand(f, f.title, 10, 11)
  ns.MarginUI.close(f)
  f.help = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.help:SetPoint("TOPLEFT", 10, -31)
  f.help:SetWidth(300)
  f.help:SetJustifyH("LEFT")
  f.help:SetText("Press " .. GOLDC .. "Send to Margin Tools|r on margintools.app, then paste it here (Ctrl+V).")
  local e = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
  e:SetSize(206, 22)
  e:SetPoint("TOPLEFT", 16, -64)
  e:SetAutoFocus(true)
  e:SetMaxLetters(0)
  e:SetScript("OnEscapePressed", function() f:Hide() end)
  -- pasted: a Margin list adds itself (no Add or Enter needed); anything else waits for Add
  -- only a paste (a whole code at once), never a code typed by hand: half-typed, "x1" of "x10" is already a list
  e:SetScript("OnTextChanged", function(self, user)
    f.err:SetText("")
    local t = self:GetText() or ""
    local grew = #t - (MS.pasteLen or 0)
    MS.pasteLen = #t
    if user and grew >= 8 and not MS.askingAgain and (MS.parse(t) or ns.MarginHubRaid and ns.MarginHubRaid.isCode and ns.MarginHubRaid.isCode(t)) then MS.addFromBox() end
  end)
  f.add = MA and MA.goldButton and MA.goldButton(f, "Add", function() MS.addFromBox() end) or CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  if not (MA and MA.goldButton) then f.add:SetSize(70, 22) f.add:SetText("Add") f.add:SetScript("OnClick", function() MS.addFromBox() end) end
  f.add:SetPoint("LEFT", e, "RIGHT", 10, 0)
  e:SetScript("OnEnterPressed", function() MS.addFromBox() end)
  f.edit = e
  f.err = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.err:SetPoint("TOPLEFT", 10, -108)
  f.note = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.note:SetPoint("TOPLEFT", 12, -91)
  f.note:SetText(GREYC .. "Auctionator codes can also be used.|r")
  f.err:SetWidth(300)
  f.err:SetJustifyH("LEFT")
  f.err:SetTextColor(1, 0.55, 0.35)
  f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.status:SetPoint("BOTTOMLEFT", 10, 12)
  f.status:SetWidth(230)
  f.status:SetJustifyH("LEFT")
  f.clear = MA and MA.goldButton and MA.goldButton(f, "Clear list", function() MS.clear() say("shopping list cleared.") MS.updateBox() end, true)
  if f.clear then f.clear:SetPoint("BOTTOMRIGHT", -10, 8) end
  if f.clear then ns.MarginUI.small(f.clear) ns.MarginUI.small(f.add) end
  if ns.MarginGold and ns.MarginGold.sizeOf then f:SetScale(ns.MarginGold.sizeOf(f)) end
  if ns.MarginUI and ns.MarginUI.escapable then ns.MarginUI.escapable(f) else tinsert(UISpecialFrames, "MarginToolsShopPaste") end
  f:Hide()
  return f
end

function MS.updateBox()
  if not box then return end
  local l = MS.list()
  if l then
    local left = 0
    for _, e in ipairs(l.buy) do if MS.owned(e[1]) < e[2] then left = left + 1 end end
    local t = MS.title()
    box.status:SetText(GREYC .. "On your list: " .. #l.buy .. (#l.buy == 1 and " material" or " materials") ..
      (t and (" for " .. t) or "") .. ", " .. left .. " still to buy. Pasting another adds to it.|r")
    if box.clear then box.clear:Show() end
  else
    box.status:SetText(GREYC .. "Your list is empty.|r")
    if box.clear then box.clear:Hide() end
  end
end

-- The same list pasted again within 5 minutes: asked first (a second paste used to double every amount).
local lastAdded, lastAddedAt = nil, 0
function MS.addFromBox()
  if not box then return end
  local text = tostring(box.edit:GetText() or "")
  if ns.MarginHubRaid and ns.MarginHubRaid.paste then   -- a friend's raid list: shown before anything is added
    local ok, why = ns.MarginHubRaid.paste(text)
    if ok then box.edit:SetText("") box:Hide() return end
    if why then box.err:SetText(why) return end
  end
  local t = time and time() or 0
  if MS.parse(text) and text == lastAdded and t - lastAddedAt < 300 and not MS.askingAgain then
    MS.askingAgain = true
    box.err:SetText("That list is already on yours. Press Add to add it again (doubles the amounts).")
    return
  end
  MS.askingAgain = nil
  local n = MS.add(text)
  if n then lastAdded, lastAddedAt = text, t end
  if not n then
    box.err:SetText("That isn't a list Margin can read. Copy it again from margintools.app or Auctionator, then paste it here.")
    return
  end
  box.edit:SetText("")
  box:Hide()
  local atAH = AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown()
  say("added " .. n .. (n == 1 and " material" or " materials") .. " to your shopping list. " ..
    (atAH and "It's on the Buy tab." or "Open the auction house: it's on the Buy tab of the Margin window."))
  if atAH and ns.MarginAuction then
    if ns.MarginAuction.pickTab then ns.MarginAuction.pickTab("buy") elseif ns.MarginAuction.redraw then ns.MarginAuction.redraw() end
  end
end

function MS.open()
  box = box or build()
  MS.askingAgain, MS.pasteLen = nil, 0   -- (an empty box: the next paste is all new text)
  box.edit:SetText("")
  box.err:SetText("")
  MS.updateBox()
  box:Show()
  box:Raise()
  box.edit:SetFocus()
end

-- /margin list, /margin list clear
function MS.command(rest)
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "clear" then MS.clear() say("shopping list cleared.") return end
  MS.open()
end

-- Until a few seconds after login the counts can still be 0: nothing is counted as made.
if IsLoggedIn and not IsLoggedIn() then MS.loading = true end
-- Finished lists clear when you close the auction house.
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "AUCTION_HOUSE_CLOSED")
pcall(ev.RegisterEvent, ev, "BAG_UPDATE_DELAYED")
pcall(ev.RegisterEvent, ev, "PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    MS.loading = true
    C_Timer.After(5, function() MS.loading = nil end)
    return
  end
  if event == "BAG_UPDATE_DELAYED" then pcall(MS.settle) return end
  if MS.done() then
    MS.clear(true)
    say("everything on your shopping list is bought, so it's cleared.")
  end
end)
