-- Margin Tools: collect auction mail (1.6.0). A slim bar on top of the mailbox: how much your sales brought in and
-- what's waiting (bought items, expired or cancelled auctions), and one Collect all button. It only opens mail from
-- the auction house, one at a time, and stops when your bags are full; personal mail is left alone. The gold
-- ledger counts the gold as auction sales. Settings > Auction house, or /margin mail on|off.
MarginMail = MarginMail or {}
local MM = MarginMail

local GOLD = MarginUI.C.gold
local GOLDC, GREYC, GREENC = "|cffd6b26a", "|cff9d9d9d", "|cff6bd978"
MarginUI.onTheme(function(S) GOLDC = S.gold end)   -- colour theme
local STEP = 0.35   -- seconds between mails (the server needs a moment for each)

local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
function MM.on() local d = gdb() return not (d and d.mailCollect == false) end
local function say(t) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. t) end
local function coins(c) return MarginGold and MarginGold.coins and MarginGold.coins(c, true) or tostring(c) end

-- Is mail i from the auction house? Returns its kind: "sold", "bought", "returned" (expired, cancelled, outbid), or nil.
local AH_SENDERS
local function ahSender(sender)
  if not AH_SENDERS then
    AH_SENDERS = { ["Auction House"] = true }
    for _, k in ipairs({ "AUCTION_HOUSE_MAIL_SENDER", "BUTTON_LAG_AUCTIONHOUSE", "AUCTION_HOUSE" }) do
      local v = _G[k]
      if type(v) == "string" and v ~= "" then AH_SENDERS[v] = true end
    end
  end
  if not sender then return false end
  if AH_SENDERS[sender] then return true end
  -- Forever's houses send as "Horde Auction House", "Alliance Auction House", "Blackwater Auction House"
  return sender:find("Auction House", 1, true) ~= nil
end
function MM.kind(i)
  local _, _, sender, _, money, cod, _, items = GetInboxHeaderInfo(i)
  if (cod or 0) > 0 then return nil end   -- never pay cash on delivery for you
  local invoice = GetInboxInvoiceInfo and GetInboxInvoiceInfo(i)
  if invoice == "seller" then return "sold", money or 0, items or 0 end
  if invoice == "buyer" then return "bought", money or 0, items or 0 end
  if ahSender(sender) then
    -- no invoice yet (Forever only fills it in once the mail's been looked at): money from the house is a sale,
    -- items are something bought or something back
    if (money or 0) > 0 then return "sold", money, items or 0 end
    return "returned", money or 0, items or 0
  end
  return nil
end

-- What's waiting: { sold = n, gold = copper, bought = n, returned = n, total = n }
function MM.summary()
  local s = { sold = 0, gold = 0, bought = 0, returned = 0, total = 0 }
  for i = 1, (GetInboxNumItems and GetInboxNumItems() or 0) do
    local kind, money, items = MM.kind(i)
    if kind and ((money or 0) > 0 or (items or 0) > 0) then
      s[kind] = s[kind] + 1
      s.total = s.total + 1
      if kind == "sold" then s.gold = s.gold + (money or 0) end
    end
  end
  return s
end

local function freeSlots()
  local n = 0
  local get = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
  if not get then return 99 end
  for bag = 0, 4 do n = n + (select(1, get(bag)) or 0) end
  return n
end

-- Collect all: newest index first so the list doesn't shift under us; one mail per step.
local run = nil   -- { gold = collected copper, mails = n }
function MM.collecting() return run ~= nil end
local function finish(reason)
  if not run then return end
  local r = run
  run = nil
  if r.mails > 0 then
    say("collected " .. r.mails .. (r.mails == 1 and " auction mail" or " auction mails") ..
      (r.gold > 0 and (", " .. GREENC .. "+" .. coins(r.gold) .. "|r from sales") or "") .. "." .. (reason or ""))
  elseif reason then
    say(reason:gsub("^ ", ""))
  end
  MM.refresh()
end
local function step()
  if not run then return end
  if not (MailFrame and MailFrame:IsShown()) then finish() return end
  -- a safety stop: if the server keeps refusing a mail (it can, when busy), don't try forever
  run.steps = (run.steps or 0) + 1
  if run.steps > (run.limit or 60) then finish(" The mailbox stopped answering: click Collect all again in a moment.") return end
  for i = (GetInboxNumItems() or 0), 1, -1 do
    local kind, money, items = MM.kind(i)
    if kind and ((money or 0) > 0 or (items or 0) > 0) then
      if (items or 0) > 0 and freeSlots() == 0 then finish(" Your bags are full: make room and click Collect all again.") return end
      if (money or 0) > 0 and TakeInboxMoney then
        TakeInboxMoney(i)
        if kind == "sold" then run.gold = run.gold + money end
      elseif AutoLootMailItem then
        AutoLootMailItem(i)
      end
      run.mails = run.mails + 1
      MM.refresh()
      if C_Timer and C_Timer.After then C_Timer.After(STEP, step) else step() end
      return
    end
  end
  finish()
end
function MM.collect()
  if run then return end
  run = { gold = 0, mails = 0, limit = MM.summary().total * 3 + 10 }
  step()
end

-- ---------------------------------------------------------------- the bar
local bar
-- Under the mailbox, just below its Inbox and Send Mail tabs (which hang below the window). Worked out each time
-- the bar shows, since the tabs' height can differ between game versions and UI addons.
-- The window you actually see. On Forever, MailFrame can be shown but have no place on screen (the inbox is drawn
-- by another frame), so look for one that has a size: the inbox, or whatever holds Open All or the tabs.
local function mailWindow()
  local function placed(f)
    if not (f and f.GetRect and f.IsShown and f:IsShown()) then return nil end
    local l, btm, w, h = f:GetRect()
    if l and w and w > 100 and h and h > 100 then return f end
  end
  local open = _G.OpenAllMail
  local tab = _G.MailFrameTab1
  return placed(_G.MailFrame) or placed(_G.InboxFrame) or placed(open and open.GetParent and open:GetParent())
    or placed(tab and tab.GetParent and tab:GetParent()) or placed(_G.MailFrameInset)
end
MM.mailWindow = mailWindow
local function placeBar(b)
  local win = mailWindow()
  b:ClearAllPoints()
  if not win then   -- nothing with a place on screen to follow: top middle of the screen
    b:SetWidth(360)
    b:SetPoint("TOP", UIParent, "TOP", 0, -120)
    return
  end
  local tab, gap = _G.MailFrameTab1, 34
  if tab and tab.GetBottom and tab:GetBottom() and win:GetBottom() then
    gap = math.max(0, win:GetBottom() - tab:GetBottom()) + 4
  end
  b:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 0, -gap)
  b:SetPoint("TOPRIGHT", win, "BOTTOMRIGHT", 0, -gap)
end
local function build()
  if bar or not MailFrame then return bar end
  -- Parented to the screen, not the mailbox: Forever's mailbox cuts off anything drawn outside its own edges, which
  -- hid the bar below it. It still follows the mailbox (anchored to it) and closes with it.
  local b = CreateFrame("Frame", "MarginToolsMailBar", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  b:SetHeight(46)
  b:SetFrameStrata("HIGH")
  b:SetClampedToScreen(true)
  if MailFrame.HookScript then MailFrame:HookScript("OnHide", function() b:Hide() end) end
  -- Placed under the mailbox, just below its Inbox and Send Mail tabs (see placeBar).
  if b.SetBackdrop then
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(MarginUI.rgb("navy2", 0.97))
    b:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.95)
  end
  if MarginUI then MarginUI.round(b, 6) end
  b.title = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  if MARGIN_TITLE_FONT then b.title:SetFont(MARGIN_TITLE_FONT, 9, "") end
  b.title:SetTextColor(MarginUI.rgb("goldDim"))
  b.title:SetPoint("TOPLEFT", 10, -8)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.text:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -4)
  b.text:SetPoint("RIGHT", b, "RIGHT", -110, 0)
  b.text:SetJustifyH("LEFT")
  b.text:SetWordWrap(false)
  local G = MarginAuction and MarginAuction.goldButton
  b.go = G and G(b, "Collect all", function() MM.collect() end) or CreateFrame("Button", nil, b)
  b.go:SetPoint("RIGHT", b, "RIGHT", -10, 0)
  bar = b
  return b
end

function MM.refresh()
  if not (MailFrame and MailFrame:IsShown()) then return end
  local b = build()
  if not b then return end
  local s = MM.summary()
  if MarginUndercut and MarginUndercut.saveMail then pcall(MarginUndercut.saveMail, s.gold, s.sold) end   -- for the home screen
  if not MM.on() then b:Hide() return end
  if s.total == 0 and not run then b:Hide() return end
  local set = function(fs, t) if MarginUI then MarginUI.setText(fs, t) else fs:SetText(t) end end
  set(b.title, "MAILBOX \194\183 " .. s.total .. (s.total == 1 and " AUCTION MAIL" or " AUCTION MAILS"))
  local parts = {}
  if s.sold > 0 then parts[#parts + 1] = s.sold .. " sold " .. GREENC .. "+" .. coins(s.gold) .. "|r" end
  if s.bought > 0 then parts[#parts + 1] = s.bought .. " bought" end
  if s.returned > 0 then parts[#parts + 1] = s.returned .. " back from the auction house" end
  if run then parts = { GREYC .. "Collecting... " .. run.mails .. " done|r" } end
  set(b.text, #parts > 0 and table.concat(parts, GREYC .. " \194\183 |r") or (GREYC .. "All collected.|r"))
  if b.go.SetLabel then b.go:SetLabel(run and "Collecting" or "Collect all") end
  placeBar(b)   -- every time: the mailbox can move, and its window only has a place once it's drawn
  if C_Timer and C_Timer.After then C_Timer.After(0.2, function() if b:IsShown() then placeBar(b) end end) end
  b:Show()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
  if event == "MAIL_CLOSED" then if run then finish() end if bar then bar:Hide() end return end
  if MarginUI then MarginUI.timed("mailbox bar", MM.refresh) else MM.refresh() end
end)

function MM.command(rest)
  local d = gdb()
  if not d then return end
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "debug" then   -- what Margin sees at the mailbox (open it first)
    local mf = _G.MailFrame
    say(string.format("mail frame: %s, shown %s · mails %s · bar %s",
      mf and (mf.GetName and mf:GetName() or "?") or "none", tostring(mf and mf:IsShown()),
      tostring(GetInboxNumItems and GetInboxNumItems()), bar and (bar:IsShown() and "shown" or "hidden") or "not built"))
    for i = 1, math.min(3, GetInboxNumItems and GetInboxNumItems() or 0) do
      local _, _, sender, subject, money, cod, _, items = GetInboxHeaderInfo(i)
      local inv = GetInboxInvoiceInfo and GetInboxInvoiceInfo(i)
      say(string.format("mail %d: from %q · money %s · items %s · cod %s · invoice %s · kind %s", i, tostring(sender),
        tostring(money), tostring(items), tostring(cod), tostring(inv), tostring((MM.kind(i)))))
    end
    if bar then
      local l, btm, w, h = bar:GetRect()
      local win = mailWindow()
      say("following: " .. (win and (win.GetName and win:GetName() or "a frame without a name") or "nothing (top of screen)"))
      say(string.format("bar at %s,%s size %sx%s · alpha %.2f · visible %s · mailbox clips %s", tostring(l and math.floor(l)), tostring(btm and math.floor(btm)),
        tostring(w and math.floor(w)), tostring(h and math.floor(h)), bar:GetEffectiveAlpha() or 1, tostring(bar:IsVisible()),
        tostring(mf and mf.DoesClipChildren and mf:DoesClipChildren())))
    end
    local s = MM.summary()
    say(string.format("auction mail: %d (%d sold, %d bought, %d back) · setting %s", s.total, s.sold, s.bought, s.returned, MM.on() and "on" or "off"))
    return
  end
  if a == "on" then d.mailCollect = nil elseif a == "off" then d.mailCollect = false end
  say("Collect all at the mailbox is " .. (d.mailCollect == false and "OFF" or "ON") .. ". /margin mail on|off")
  MM.refresh()
end
