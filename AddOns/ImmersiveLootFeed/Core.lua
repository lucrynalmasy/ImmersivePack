-- ImmersiveLootFeed: a small loot feed at the bottom right of the screen.
-- Core: sealed-value guards, saved settings, events, slash command.
local ADDON, ns = ...
ns.VERSION = "1.2.4"
ns.NAME = "ImmersiveLootFeed"

---------------------------------------------------------------------------
-- Sealed values. WoW Forever hands some values to addons sealed (loot chat
-- inside instances, for one). Comparing, matching or indexing with one throws,
-- so every game value goes through these before it's used. A sealed value is
-- never read: it becomes nil.
---------------------------------------------------------------------------
local issecret = rawget(_G, "issecretvalue")
function ns.Secret(v)
  if not issecret then return false end
  local ok, r = pcall(issecret, v)
  return ok and r == true
end
function ns.Plain(v)
  if ns.Secret(v) then return nil end
  return v
end
local function strip(ok, ...)
  if not ok then ns.Report("a game call", (...)); return nil end
  local n = select("#", ...)
  if n == 0 then return nil end
  local t = { ... }
  for i = 1, n do
    if ns.Secret(t[i]) then t[i] = nil end
  end
  return unpack(t, 1, n)
end
-- Call a game function safely: sealed values become nil, and an error becomes
-- nil too, but it is reported once (see ns.Report), never swallowed.
function ns.Call(f, ...)
  if type(f) ~= "function" then return nil end
  return strip(pcall(f, ...))
end
function ns.Now() return GetTime() end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
ns.DEFAULTS = {
  minQuality = 1,     -- 0 poor, 1 common, 2 uncommon, 3 rare, 4 epic
  maxRows = 6,
  hold = 5,           -- seconds a row stays before it may leave
  scale = 1.0,
  money = true,
  hideVendor = true,  -- money from selling at a vendor doesn't show
  currency = true,
  locked = true,
  grow = "up",        -- "up": newest on top, oldest leaves from the bottom; "down": flipped
  flip = false,       -- true: mirrored rows, for a feed on the left side of the screen
  look = "bronze",    -- "bronze": worn bronze icon frame, thin gold lines; "clean": neither
  shine = true,       -- a glint runs across rare and better, their icon glows
  pop = true,         -- new loot lands with a small motion; more of the same pops, with a glint and a flare
  legendary = "clash",  -- orange: "clash" (two lights collide) or "glint" (two passes, like epic)
  upgrade = true,     -- green arrow: higher item level than what you're wearing
  history = 100,      -- lines of recent loot kept to scroll back through (0 = off)
  point = nil,        -- nil = default spot (above the minimap if it's low on screen)
}

local function fill(db)
  for k, v in pairs(ns.DEFAULTS) do
    if db[k] == nil then db[k] = v end
  end
  if db.grow ~= "up" and db.grow ~= "down" then db.grow = "up" end
  db.flip = db.flip == true
  if db.legendary ~= "clash" and db.legendary ~= "glint" then db.legendary = "clash" end
  db.history = math.max(0, math.min(200, math.floor(tonumber(db.history) or 100)))
  if not db.historyLong then            -- 1.2.0 kept 20 by default: move that up once
    if db.history == 20 then db.history = 100 end
    db.historyLong = true
  end
  if db.look ~= "bronze" and db.look ~= "clean" then db.look = "bronze" end
  db.maxRows = math.max(1, math.min(12, tonumber(db.maxRows) or 6))
  db.hold = math.max(1, math.min(30, tonumber(db.hold) or 5))
  db.scale = math.max(0.5, math.min(2, tonumber(db.scale) or 1))
  db.minQuality = math.max(0, math.min(5, tonumber(db.minQuality) or 1))
  return db
end
ns.FillDB = fill

function ns.Print(msg)
  local cf = rawget(_G, "DEFAULT_CHAT_FRAME")
  if cf then cf:AddMessage("|cffe8be5cLoot feed:|r " .. msg) end
end

-- /ilf debug log: say what the addon sees, as it sees it.
function ns.Trace(msg)
  if ns.debug then ns.Print("|cff9a9a9a" .. msg .. "|r") end
end

---------------------------------------------------------------------------
-- Errors are never swallowed. A real error is said once in chat the day it
-- happens (the same one again stays quiet, and only a handful of different
-- ones are shown), so it gets noticed and sent to LUCRYN.
---------------------------------------------------------------------------
local told, toldCount = {}, 0
ns.errorCount = 0
function ns.Report(where, err)
  ns.errorCount = ns.errorCount + 1
  local ok, text = pcall(tostring, err)
  if not ok then text = "a sealed value was used" end
  text = text:sub(1, 220)
  local key = tostring(where) .. "|" .. text
  if told[key] or toldCount >= 5 then return end
  told[key] = true
  toldCount = toldCount + 1
  ns.Print("error in " .. tostring(where) .. ": " .. text)
end

-- pcall for a call that may fail on this client: true plus its results, or
-- false after reporting why.
function ns.Try(where, f, ...)
  local ok, a, b = pcall(f, ...)
  if not ok then ns.Report(where, a); return false end
  return true, a, b
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local handlers = {}
local ev = CreateFrame("Frame")
ns.EventFrame = ev
function ns.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    ev:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end
ev:SetScript("OnEvent", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], ...)
    if not ok then ns.Report(event, err) end
  end
end)

ns.On("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  ImmersiveLootFeedDB = fill(type(ImmersiveLootFeedDB) == "table" and ImmersiveLootFeedDB or {})
  ns.db = ImmersiveLootFeedDB
  if ns.Feed then ns.Feed.Setup() end
  if ns.Options then ns.Options.Build() end
end)

---------------------------------------------------------------------------
-- /ilf
---------------------------------------------------------------------------
SLASH_IMMERSIVELOOTFEED1 = "/ilf"
SlashCmdList.IMMERSIVELOOTFEED = function(msg)
  msg = (type(msg) == "string" and msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "test" then
    ns.Feed.Test()
  elseif msg == "move" then
    if ns.EditMode and ns.EditMode.Open() then return end
    ns.db.locked = false; ns.Feed.Apply(); ns.Feed.Test()
    ns.Print("drag the Loot Feed box, then /ilf lock.")
  elseif msg == "unlock" then
    ns.db.locked = false; ns.Feed.Apply(); ns.Print("unlocked: drag the box, then /ilf lock.")
  elseif msg == "lock" then
    ns.db.locked = true; ns.Feed.Apply(); ns.Print("locked.")
  elseif msg == "reset" then
    ns.Feed.ResetPosition(); ns.Print("position reset.")
  elseif msg == "clear" then
    ns.History.Clear(); ns.Print("recent loot cleared.")
  elseif msg == "bar" then
    if not (ns.bar and ns.bar.kind) then
      ns.Print("no minimap here for the bar button.")
    else
      ns.bar.SetShown(not ns.bar.Shown())
      ns.Print(ns.bar.Shown() and "bar button shown." or "bar button hidden. /ilf bar brings it back.")
    end
  elseif msg == "debug" then
    for _, line in ipairs(ns.Sources.Report()) do ns.Print(line) end
  elseif msg == "debug log" then
    ns.debug = not ns.debug
    ns.Print("debug log " .. (ns.debug and "on: every sighting is printed. /ilf debug log turns it off." or "off."))
  else
    if ns.Options and ns.Options.Open() then return end
    ns.Print("/ilf move, /ilf test, /ilf unlock, /ilf lock, /ilf reset, /ilf clear, /ilf bar, /ilf debug")
  end
end

---------------------------------------------------------------------------
-- The bar button: minimap button bars (OneForAll's bar at the bottom right)
-- collect it, or it sits on the minimap's edge. Click: settings. Right-click:
-- a few test rows. Shift-click: move the feed (Edit Mode). The same clicks
-- work from the addon list button by the minimap.
---------------------------------------------------------------------------
local function barClick(button)
  if button == "RightButton" then
    ns.Feed.Test()
  elseif IsShiftKeyDown and IsShiftKeyDown() then
    SlashCmdList.IMMERSIVELOOTFEED("move")
  else
    if not (ns.Options and ns.Options.Open()) then
      ns.Print("the settings are under Esc, Options, AddOns, ImmersiveLootFeed.")
    end
  end
end

if ns.BarButton then
  ns.bar = ns.BarButton.New({
    name = "ImmersiveLootFeed",
    title = "ImmersiveLootFeed",
    icon = "Interface\\AddOns\\ImmersiveLootFeed\\Art\\BarIcon",
    angle = 230,
    store = function()
      local db = ns.db or ImmersiveLootFeedDB
      if type(db) ~= "table" then ImmersiveLootFeedDB = {} db = ImmersiveLootFeedDB end
      if type(db.minimap) ~= "table" then db.minimap = {} end
      return db.minimap
    end,
    click = function(_, button) barClick(button) end,
    tooltip = function(tt)
      tt:AddLine("Click: settings.", 1, 1, 1)
      tt:AddLine("Right-click: show test rows.", 1, 1, 1)
      tt:AddLine("Shift-click: move the feed.", 0.8, 0.8, 0.8)
    end,
  })
end

function ImmersiveLootFeed_OnAddonCompartmentClick(_, button)
  barClick(button)
end
