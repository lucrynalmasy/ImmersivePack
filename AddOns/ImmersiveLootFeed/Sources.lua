-- Where gains come from: loot chat, the bag check, money and currency.
local _, ns = ...
local S = {}
ns.Sources = S
local L, I = ns.Ledger, ns.Item

---------------------------------------------------------------------------
-- Loot chat (only lines about you; sealed lines are never read)
---------------------------------------------------------------------------
local function toPattern(fmt)
  if type(fmt) ~= "string" then return nil end
  local p = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
  p = p:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
  return "^" .. p .. "$"
end

local patterns
local function getPatterns()
  if patterns then return patterns end
  patterns = {}
  local names = {  -- the counted ones first, so "x3" is caught
    "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF_MULTIPLE",
    "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_CREATED_SELF",
  }
  local made = { LOOT_ITEM_CREATED_SELF_MULTIPLE = true, LOOT_ITEM_CREATED_SELF = true }
  local fallback = {
    LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d.", LOOT_ITEM_SELF = "You receive loot: %s.",
    LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d.", LOOT_ITEM_PUSHED_SELF = "You receive item: %s.",
    LOOT_ITEM_CREATED_SELF_MULTIPLE = "You create: %sx%d.", LOOT_ITEM_CREATED_SELF = "You create: %s.",
  }
  for _, k in ipairs(names) do
    local p = toPattern(rawget(_G, k) or fallback[k])
    if p then patterns[#patterns + 1] = { p = p, made = made[k] or false } end
  end
  return patterns
end

-- id, count, link, and whether you made it ("You create: ...")
function S.ParseLoot(msg)
  if type(msg) ~= "string" then return nil end
  for _, p in ipairs(getPatterns()) do
    local link, n = msg:match(p.p)
    if link then
      local id = I.ID(link)
      if id then return id, tonumber(n) or 1, link, p.made end
    end
  end
end

ns.On("CHAT_MSG_LOOT", function(msg)
  if ns.Secret(msg) then
    if ns.debug then ns.Trace("chat: a sealed loot line (not read)") end
    L.Sealed(ns.Now())
    return
  end
  local id, n, link, made = S.ParseLoot(msg)
  if id then
    if ns.debug then ns.Trace("chat: " .. (I.NameFromLink(link) or id) .. " x" .. n) end
    L.FromChat(id, n, link, I.QualityFromLink(link), ns.Now(), made)
  end
end)

---------------------------------------------------------------------------
-- The bag check: bags plus what you wear, so putting gear on or off is no gain
---------------------------------------------------------------------------
local snap
S.sealedScans = 0

-- Counts what's in the bags and on your back, per item. The second result is
-- true when any slot could not be read (sealed): such a count is incomplete,
-- so it is never used to tell gains.
function S.Count()
  local out, unreadable = {}, false
  local CC = rawget(_G, "C_Container")
  local numSlots = (CC and CC.GetContainerNumSlots) or rawget(_G, "GetContainerNumSlots")
  local last = rawget(_G, "NUM_TOTAL_EQUIPPED_BAG_SLOTS") or rawget(_G, "NUM_BAG_SLOTS") or 4
  if numSlots then
    for bag = 0, last do
      local okN, n = pcall(numSlots, bag)
      if not okN then ns.Report("a game call", n); n = 0 end
      if ns.Secret(n) then unreadable = true; n = 0 end
      n = tonumber(n) or 0
      for slot = 1, n do
        local id, link, count, q
        if CC and CC.GetContainerItemInfo then
          local ok, info = pcall(CC.GetContainerItemInfo, bag, slot)
          if not ok then
            ns.Report("a game call", info); unreadable = true
          elseif ns.Secret(info) then
            unreadable = true
          elseif type(info) == "table" then
            if ns.Secret(info.itemID) or ns.Secret(info.stackCount) then unreadable = true end
            id, link, count, q = ns.Plain(info.itemID), ns.Plain(info.hyperlink), ns.Plain(info.stackCount), ns.Plain(info.quality)
          end
        else
          local _, c, _, qq, _, _, l, _, _, iid = ns.Call(rawget(_G, "GetContainerItemInfo"), bag, slot)
          id, link, count, q = iid, l, c, qq
        end
        if type(id) == "number" then
          local x = out[id]
          if not x then x = { n = 0, link = link, q = q }; out[id] = x end
          x.n = x.n + (tonumber(count) or 1)
        end
      end
    end
  end
  local worn = rawget(_G, "GetInventoryItemID")
  if worn then
    for slot = 1, 19 do
      local ok, id = pcall(worn, "player", slot)
      if not ok then
        ns.Report("a game call", id); unreadable = true
      elseif ns.Secret(id) then
        unreadable = true
      elseif type(id) == "number" then
        local x = out[id]
        if not x then x = { n = 0 }; out[id] = x end
        x.n = x.n + 1
      end
    end
  end
  return out, unreadable
end

-- A fresh starting point. If the bags are sealed right now there is none, and
-- the next readable look becomes it (nothing is shown for it).
function S.Snap()
  local cur, bad = S.Count()
  if bad then S.sealedScans = S.sealedScans + 1; snap = nil else snap = cur end
end

function S.BagCheck(now)
  local cur, bad = S.Count()
  if bad then
    -- an incomplete count would make every item look new once it's readable
    S.sealedScans = S.sealedScans + 1
    return
  end
  local before = snap
  snap = cur
  if not before then return end
  for id, x in pairs(cur) do
    local had = before[id] and before[id].n or 0
    if x.n > had then
      if ns.debug then ns.Trace("bags: " .. (x.link and I.NameFromLink(x.link) or id) .. " +" .. (x.n - had)) end
      L.FromBag(id, x.n - had, x.link, tonumber(x.q), now or ns.Now())
    end
  end
end

ns.On("BAG_UPDATE_DELAYED", function() S.BagCheck(ns.Now()) end)

---------------------------------------------------------------------------
-- Inside an instance or not
---------------------------------------------------------------------------
function S.CheckInstance()
  local inside, kind = ns.Call(rawget(_G, "IsInInstance"))
  L.inInstance = (inside and kind ~= "none") and true or false
end

local money
local merchantOpen = false
ns.On("MERCHANT_SHOW", function() merchantOpen = true end)
ns.On("MERCHANT_CLOSED", function() merchantOpen = false end)
function S.MerchantOpen() return merchantOpen end
function S.SnapMoney() money = tonumber(ns.Call(rawget(_G, "GetMoney"))) end

ns.On("PLAYER_ENTERING_WORLD", function()
  S.CheckInstance()
  S.Snap()          -- a fresh starting point, so zoning in shows nothing
  S.SnapMoney()
  S.SnapCurrency()
end)
ns.On("ZONE_CHANGED_NEW_AREA", S.CheckInstance)

---------------------------------------------------------------------------
-- Money: every gain, merged into one row while it's on screen
---------------------------------------------------------------------------
ns.On("PLAYER_MONEY", function()
  local now = tonumber(ns.Call(rawget(_G, "GetMoney")))
  if not now then return end
  local d = ns.db
  local vendor = merchantOpen and d and d.hideVendor
  if money and now > money and d and d.money and not vendor then
    if ns.debug then ns.Trace("money: +" .. (now - money)) end
    ns.Feed.AddMoney(now - money)
  end
  money = now
end)

---------------------------------------------------------------------------
-- Currency: the update's own change when it gives one, else compare amounts
---------------------------------------------------------------------------
local CC = rawget(_G, "C_CurrencyInfo")
local cur = {}

local function currencyInfo(id)
  if not (CC and CC.GetCurrencyInfo) then return nil end
  local info = ns.Call(CC.GetCurrencyInfo, id)
  if type(info) ~= "table" then return nil end
  return { name = ns.Plain(info.name), qty = ns.Plain(info.quantity), icon = ns.Plain(info.iconFileID), q = ns.Plain(info.quality) }
end

local function listAll()
  local out = {}
  if not (CC and CC.GetCurrencyListSize and CC.GetCurrencyListInfo) then return out end
  local n = tonumber(ns.Call(CC.GetCurrencyListSize)) or 0
  for i = 1, n do
    local info = ns.Call(CC.GetCurrencyListInfo, i)
    if type(info) == "table" and not ns.Plain(info.isHeader) then
      local name = ns.Plain(info.name)
      local id
      local link = CC.GetCurrencyListLink and ns.Call(CC.GetCurrencyListLink, i)
      if type(link) == "string" then id = tonumber(link:match("currency:(%d+)")) end
      id = id or ns.Plain(info.currencyTypesID) or ns.Plain(info.currencyID)
      local qty = tonumber(ns.Plain(info.quantity))
      if (id or name) and qty then
        out[id or name] = { id = id, name = name, qty = qty, icon = ns.Plain(info.iconFileID), q = ns.Plain(info.quality) }
      end
    end
  end
  return out
end

function S.SnapCurrency() cur = listAll() end

local function addCurrency(key, id, n, name, icon, q)
  if ns.db and ns.db.currency and n > 0 then ns.Feed.AddCurrency(key, id, n, name, icon, q) end
end

ns.On("CURRENCY_DISPLAY_UPDATE", function(id, qty, change)
  id, qty, change = tonumber(ns.Plain(id)), tonumber(ns.Plain(qty)), tonumber(ns.Plain(change))
  local e = id and cur[id]
  if id and change then
    if change > 0 then
      local info = currencyInfo(id) or {}
      addCurrency(id, id, change, info.name, info.icon, info.q)
    end
    if e then e.qty = qty or (e.qty + change) end
    return
  end
  if e and qty then
    -- only the new amount: the difference from the last look, no list scan
    local had = e.qty
    e.qty = qty
    if qty > had then addCurrency(id, id, qty - had, e.name, e.icon, e.q) end
    return
  end
  -- nothing to go on: compare the whole list against the last look
  local now = listAll()
  for key, c in pairs(now) do
    local had = cur[key] and cur[key].qty
    if had and c.qty > had then addCurrency(key, c.id, c.qty - had, c.name, c.icon, c.q) end
  end
  cur = now
end)

---------------------------------------------------------------------------
-- /ilf debug: what the addon sees right now
---------------------------------------------------------------------------
function S.Report()
  local out = {}
  local function add(t) out[#out + 1] = t end
  local items, stacks = 0, 0
  local c, bad = S.Count()
  for _, x in pairs(c) do items = items + 1; stacks = stacks + x.n end
  local owed, credit, pending = L.Debug()
  local function size(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
  add("debug, version " .. ns.VERSION)
  add("inside an instance: " .. (L.inInstance and "yes" or "no")
    .. ", merchant open: " .. (merchantOpen and "yes" or "no"))
  add("bags and worn gear: " .. items .. " items, " .. stacks .. " in total"
    .. (bad and ", SOME SLOTS SEALED right now" or ", all readable")
    .. ", sealed looks so far: " .. S.sealedScans)
  add("looking back at: " .. (snap and "a snapshot" or "nothing yet")
    .. ", waiting on chat/bags: " .. size(owed) .. " owed, " .. size(credit) .. " credit, " .. size(pending) .. " held")
  local H = ns.History
  add("recent loot: " .. #H.lines .. " lines, " .. (H.open and "open" or H.armed and "lit" or H.usable and "ready" or "off"))
  add("rows: " .. #ns.Feed.rows .. ", OnUpdate " .. (ns.Feed.Awake() and "running" or "off")
    .. ", errors reported: " .. ns.errorCount)
  add("Edit Mode: " .. ((ns.EditMode and ns.EditMode.active) and "on" or "off")
    .. ", /ilf debug log prints each sighting")
  return out
end
