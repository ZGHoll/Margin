-- Margin Tools: gear with a random name ("Potent Belt of the Tiger", Zach, 12/29/2026). Every version sells for something
-- else, so the plain item has no price: each version has its own, matched by the bonus id in the item's link.
-- A version gets a number of its own, the item's plus a million for each bonus id, so everything that keeps a price by
-- item number (Sell, your own prices, what was just seen at the auction house) keeps one a version. An ordinary item's
-- number is under a million and stays as it is: MV.base(number) is always the item itself.
local MV = {}
MarginVersions = MV
local STEP = 1000000

function MV.base(id) return id and id > STEP and id % STEP or id end
function MV.is(id) return (id or 0) > STEP end

-- Which bonus ids are versions, and how the price file spells them (two letters each).
local LETTERS = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"
local VALUE = {}
for i = 1, 64 do VALUE[LETTERS:byte(i)] = i - 1 end
local spelled, spelledFrom
local function codes()
  local text = MarginPrices and MarginPrices.versionIds
  if type(text) ~= "string" then return {} end
  if spelledFrom ~= text then
    spelled, spelledFrom = {}, text
    local n = 0
    for b in text:gmatch("%d+") do
      local hi, lo = math.floor(n / 64) + 1, n % 64 + 1
      spelled[tonumber(b)] = LETTERS:sub(hi, hi) .. LETTERS:sub(lo, lo)
      n = n + 1
    end
  end
  return spelled
end

-- A link's number: a version's own when it's one Margin has prices of, else the item's. And the item's.
-- item:id:enchant:4 gems:suffix:unique:level:spec:modifiers:context:how many bonus ids:them...
local links = {}   -- version -> a link of it, for its name
function MV.of(link)
  local list = type(link) == "string" and link:match("item:([%d:%-]+)")
  if not list then return nil end
  local id, rest = list:match("^(%d+):?(.*)$")
  id = tonumber(id)
  local count, bonus = rest:match("^" .. ("[^:]*:"):rep(11) .. "(%d+):(.*)$")
  if not count then return id, id end
  local known, found, n = codes(), nil, 0
  for b in bonus:gmatch("([^:]*):?") do
    n = n + 1
    if n > tonumber(count) then break end
    b = tonumber(b)
    if b and known[b] then
      if found then return id, id end   -- (two at once: not one the price file knows)
      found = b
    end
  end
  if not found then return id, id end
  local v = id + found * STEP
  if link:find("%[.") and not link:find("[]", 1, true) then links[v] = link end   -- (its name can come later than the link)
  return v, id
end
-- What's in a bag slot or at an auction house location, by its link.
function MV.at(loc)
  if not (C_Item and C_Item.GetItemLink and loc) then return nil end
  local ok, link = pcall(C_Item.GetItemLink, loc)
  return ok and MV.of(link) or nil
end
function MV.link(v) return links[v] end
function MV.name(v)
  local link = links[v]
  return link and link:match("%[(.-)%]") or nil
end

-- { usual, now } of a version at a house, copper each (now: false when none was listed). From the price file: one string
-- a house, "item:" and six letters a version, read only for the item you ask about.
local cache, cacheOf = {}, nil
local function price(a, b)
  if a == 46 then return false end   -- "."
  return math.floor(100 * math.exp(0.004 * (VALUE[a] * 64 + VALUE[b])) + 0.5)
end
function MV.price(v, house)
  local all = MarginPrices and MarginPrices.versions
  local text = MV.is(v) and type(all) == "table" and all[house or ""]
  if type(text) ~= "string" then return nil end
  if cacheOf ~= text then cache, cacheOf = {}, text end
  local got = cache[v]
  if got ~= nil then return got or nil end
  cache[v] = false
  local id = v % STEP
  local at = text:find("^" .. id .. ":") and #tostring(id) + 2 or select(2, text:find(";" .. id .. ":", 1, true))
  local code = codes()[math.floor(v / STEP)]
  if not (at and code) then return nil end
  if text:byte(at) == 58 then at = at + 1 end
  local stop = (text:find(";", at, true) or #text + 1) - 1
  for i = at, stop - 5, 6 do
    if text:sub(i, i + 1) == code then
      local a, b, c, d = text:byte(i + 2, i + 5)
      cache[v] = { price(a, b), price(c, d) }
      break
    end
  end
  return cache[v] or nil
end

-- What selling one brings after the auction house's cut: its usual price, or today's when that's lower.
function MV.gets(v, house)
  local p = MV.price(v, house)
  if not p then return nil end
  local cut = MarginGold and MarginGold.cutFor and house and MarginGold.cutFor(house) or 0.05
  return math.floor(math.min(p[1], p[2] or p[1]) * (1 - cut))
end
-- What these cost is what others ask for them, and a piece can sit for days: selling has to beat disenchanting clearly.
MV.SURE = 0.6
