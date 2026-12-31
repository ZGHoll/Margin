-- Margin Tools: quiet error reports.
-- Lua errors that come from Margin Tools' own files are noted in the saved file (never shown, never other addons'),
-- the last 20 different ones with how often each happened. They ride along with the next upload code ("e=") and
-- full uploads, so bugs get found and fixed without anyone sending screenshots. /margin errors lists them.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginErrors = ns.MarginErrors or {}
local ME = ns.MarginErrors
local KEEP = 20

local function db()
  if type(MarginScannerDB) ~= "table" then return nil end
  MarginScannerDB.errors = type(MarginScannerDB.errors) == "table" and MarginScannerDB.errors or {}
  return MarginScannerDB.errors
end

local function version()
  local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local v = get and get("MarginScanner", "Version")
  local s = tostring(v or ""):gsub("[^%d.]", "")
  return s ~= "" and s or "0"
end

-- One line, no paths before the file name, no colour codes or characters the code or file format use.
function ME.clean(msg)
  local s = tostring(msg or "")
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  s = s:gsub("[^\n]*[/\\]AddOns[/\\]MarginScanner[/\\]", ""):gsub("Interface[/\\]AddOns[/\\]MarginScanner[/\\]", "")
  s = s:gsub("[%c|\"\\;/=~*]", " "):gsub("%s+", " ")
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  return s:sub(1, 160)
end

-- Entries are "count|version|last time|message".
function ME.note(msg)
  local list = db()
  if not list then return end
  local text = ME.clean(msg)
  if text == "" then return end
  local v, now = version(), time()
  for i, e in ipairs(list) do
    local n, ev, _, m = tostring(e):match("^(%d+)|([^|]*)|(%d+)|(.*)$")
    if m == text and ev == v then
      list[i] = (tonumber(n) + 1) .. "|" .. v .. "|" .. now .. "|" .. text
      return
    end
  end
  list[#list + 1] = "1|" .. v .. "|" .. now .. "|" .. text
  while #list > KEEP do table.remove(list, 1) end
end

function ME.list()
  local out = {}
  for _, e in ipairs(db() or {}) do
    local n, v, t, m = tostring(e):match("^(%d+)|([^|]*)|(%d+)|(.*)$")
    if n then out[#out + 1] = { n = tonumber(n), v = v, t = tonumber(t), msg = m } end
  end
  return out
end

-- For the upload code: "count*version*time*message~..." (only this week's, so old fixed bugs stop coming back).
function ME.code()
  local parts, since = {}, time() - 7 * 86400
  for _, e in ipairs(ME.list()) do
    if e.t >= since then parts[#parts + 1] = e.n .. "*" .. e.v .. "*" .. e.t .. "*" .. e.msg end
  end
  return table.concat(parts, "~"), #parts
end

function ME.clear() if type(MarginScannerDB) == "table" then MarginScannerDB.errors = {} end end

local function ours(msg)
  local s = tostring(msg or "")
  return s:find("MarginScanner", 1, true) ~= nil
end
ME.ours = ours

-- Chain onto whatever error handler is in place (the game's, or an error-catching addon's): note ours, pass all on.
if geterrorhandler and seterrorhandler then
  local before = geterrorhandler()
  seterrorhandler(function(msg, ...)
    if ours(msg) then pcall(ME.note, msg) end
    if before then return before(msg, ...) end
  end)
end
