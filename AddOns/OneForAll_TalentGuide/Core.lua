-- Ties it together: settings, which preset to follow, events, and turning itself off when OneForAll changes.
local ADDON, ns = ...
local Core = {}
ns.Core = Core
ns.VERSION = "1.3.0"
ns.partOff = {}

local PREFIX = "|cffffd24aTalent Guide:|r "
function ns.Print(msg)
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg) end
end

ns.defaults = { gameGlow = true, tabGlow = true, popup = true, chat = false, offPlanChat = true }

local function initDB()
  if type(OneForAllTalentGuideDB) ~= "table" then OneForAllTalentGuideDB = {} end
  for k, v in pairs(ns.defaults) do
    if OneForAllTalentGuideDB[k] == nil then OneForAllTalentGuideDB[k] = v end
  end
  if type(OneForAllTalentGuideCharDB) ~= "table" then OneForAllTalentGuideCharDB = {} end
  if OneForAllTalentGuideCharDB.follow == nil then OneForAllTalentGuideCharDB.follow = "auto" end
  if type(OneForAllTalentGuideCharDB.plans) ~= "table" then OneForAllTalentGuideCharDB.plans = {} end
  local plans = OneForAllTalentGuideCharDB.plans
  for i = #plans, 1, -1 do
    local p = plans[i]
    if type(p) ~= "table" or type(p.id) ~= "number" or type(p.name) ~= "string" or type(p.steps) ~= "table" then table.remove(plans, i) end
  end
  ns.db, ns.char = OneForAllTalentGuideDB, OneForAllTalentGuideCharDB
end

-- Off for the rest of the session, with one line saying why.
function ns.TurnOff(reason)
  if ns.off then return end
  ns.off = reason
  ns.Print("turned off. " .. reason)
  ns.GameWindow.Clear(); ns.OFATab.Clear(); ns.Popup.Hide()
end

-- One part off (like the glow in OneForAll's tab), the rest keeps going.
function ns.TurnOffPart(key, reason)
  if ns.partOff[key] then return end
  ns.partOff[key] = true
  ns.Print(reason)
  if key == "tabGlow" then ns.OFATab.Clear() end
end

-- Which preset to follow: the one picked in the settings, else the one OneForAll's tab last had open, else the one
-- that fits what's been spent best (the lower number on a tie).
function Core.Pick(presets, spent)
  local function find(i) for _, p in ipairs(presets) do if p.index == i then return p end end end
  local f = ns.char.follow
  if type(f) == "number" and find(f) then return find(f) end
  if ns.char.tabPick and find(ns.char.tabPick) then return find(ns.char.tabPick) end
  local hasOFA = false
  for _, p in ipairs(presets) do if not p.pasted then hasOFA = true end end
  local best, bs
  for _, p in ipairs(presets) do
    local s = (hasOFA and p.pasted) and -math.huge or ns.Plan.Score(p, spent)
    if not bs or s > bs then best, bs = p, s end
  end
  return best
end

-- Everything the windows need, or nil when there's nothing to show (no OneForAll presets, no talent data yet).
function Core.State()
  if ns.off then return nil end
  local _, _, classID = UnitClass("player")
  if not classID then return nil end
  local presets, err = ns.Source.Presets(classID)
  if err then ns.TurnOff(err); return nil end
  local configID = ns.Live.ConfigID()
  if not configID then return nil end
  -- plans pasted from a guide are followed like OneForAll's presets
  presets = presets or {}
  for _, p in ipairs(ns.Paste.Presets(configID)) do presets[#presets + 1] = p end
  if #presets == 0 then return nil end
  local spent, total, nodeSet, chosen = ns.Live.Spent(configID)
  if not spent then return nil end
  local base = {
    classID = classID, configID = configID, presets = presets, spent = spent, total = total, nodeSet = nodeSet,
    chosen = chosen or {},
    unspent = ns.Live.Unspent(configID, total),
  }
  return Core.StateFor(base, Core.Pick(presets, spent))
end

-- The same character, another plan (OneForAll's tab follows its working copy).
function Core.StateFor(base, preset)
  local s = {}
  for k, v in pairs(base) do s[k] = v end
  s.preset = preset
  s.result = ns.Plan.Compute(preset, base.spent, base.chosen)
  s.nextList, s.labels = ns.Plan.Next(s.result, base.unspent)
  return s
end

function Core.Name(state, node)
  local e = state.preset.entries and state.preset.entries[node]
  return ns.Live.NodeName(state.configID, node, e)
end

local function presetName(p)
  if p.pasted then return "\"" .. p.name .. "\"" end
  return p.index and ("Preset " .. p.index) or "the plan"
end
Core.PresetName = presetName

-- "Off plan: Cruelty has 2 points, Preset 1 has 0 there." or nil
function Core.OffText(state)
  local off = state.result.off
  if #off == 0 then return nil end
  local parts = {}
  for _, o in ipairs(off) do
    if o.choice then
      parts[#parts + 1] = string.format("you took %s, %s has %s there",
        ns.Live.NodeName(state.configID, o.node, o.entry), presetName(state.preset), Core.Name(state, o.node))
    else
      parts[#parts + 1] = string.format("%s has %d %s, %s has %d there", Core.Name(state, o.node), o.spent,
        o.spent == 1 and "point" or "points", presetName(state.preset), o.planned)
    end
  end
  return "Off plan: " .. table.concat(parts, "; ") .. "."
end

local lastOff = ""
local function checkOff(state)
  local sig = ""
  if state then
    for _, o in ipairs(state.result.off) do sig = sig .. o.node .. "=" .. o.spent .. (o.entry and ("/" .. o.entry) or "") .. "," end
    if sig ~= "" then sig = (state.preset.index or 0) .. ":" .. sig end
  end
  if sig ~= lastOff then
    lastOff = sig
    if sig ~= "" and ns.db.offPlanChat then
      ns.Print("|cffff5a4a" .. Core.OffText(state) .. "|r The glow keeps following the rest of " .. presetName(state.preset) .. ".")
    end
  end
end

local function refresh()
  if ns.off then return end
  local state = Core.State()
  ns.GameWindow.Apply(state)
  ns.OFATab.Apply(state)
  checkOff(state)
  if ns.Options then ns.Options.Update(state) end
end

-- Never throws: anything unexpected turns the guide off with one line.
function Core.Refresh()
  local ok, err = pcall(refresh)
  if not ok then ns.TurnOff("Something it reads from OneForAll or the game changed (" .. tostring(err):sub(1, 120) .. ").") end
end

local runs = {}
function Core.Queue(delay)
  delay = delay or 0.1
  if not (C_Timer and C_Timer.After) then Core.Refresh(); return end
  local due = ((GetTime and GetTime()) or 0) + delay
  -- a burst of talent events (one per node) makes one refresh, not several
  for d in pairs(runs) do if math.abs(d - due) < 0.15 then return end end
  runs[due] = true
  C_Timer.After(delay, function() runs[due] = nil; Core.Refresh() end)
end

local ev = CreateFrame("Frame")
local function reg(e) pcall(ev.RegisterEvent, ev, e) end
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED", "TRAIT_CONFIG_UPDATED",
  "TRAIT_NODE_CHANGED", "TRAIT_TREE_CURRENCY_INFO_UPDATED", "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE",
  "ACTIVE_PLAYER_SPECIALIZATION_CHANGED" }) do reg(e) end

ev:SetScript("OnEvent", function(_, e, a)
  if e == "ADDON_LOADED" then
    if a == ADDON then initDB() elseif ns.db then ns.GameWindow.TryHook(); Core.Queue() end
  elseif e == "PLAYER_LOGIN" then
    if not ns.db then initDB() end
    if not ns.Live.Ready() then
      ns.TurnOff("This client has no talent tree API to read, so there's nothing to guide.")
      return
    end
    ns.GameWindow.TryHook()
    ns.OFATab.Start()
    if ns.Options then ns.Options.Build() end
    Core.Queue(1)
  elseif ns.off or not ns.db then
    return
  elseif e == "PLAYER_LEVEL_UP" then
    ns.Popup.Ding(a)
    Core.Queue(1)
  elseif e == "PLAYER_REGEN_ENABLED" then
    ns.Popup.TryShow()
  else
    Core.Queue()
  end
end)
