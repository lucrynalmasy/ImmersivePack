-- ImmersiveNames: you don't know anyone's name until you've met them.
-- Core: sealed-value guards, error reports, saved settings, events.
local ADDON, ns = ...
ns.VERSION = "1.5.11"
ns.ADDON = ADDON

---------------------------------------------------------------------------
-- Sealed values: Forever hands some game values to addons sealed. Comparing
-- or matching one throws, so they become nil here before anything uses them.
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

function ns.Print(msg)
  local cf = rawget(_G, "DEFAULT_CHAT_FRAME")
  if cf then cf:AddMessage("|cffe8be5cNames:|r " .. msg) end
end

-- A real error is said once, never swallowed. Five different ones at most.
local told, toldCount = {}, 0
ns.errorCount = 0
function ns.Report(where, err)
  ns.errorCount = ns.errorCount + 1
  local ok, text = pcall(tostring, err)
  if not ok or ns.Secret(text) then text = "a sealed value was used" end
  text = text:sub(1, 220)
  local key = where .. "|" .. text
  if told[key] or toldCount >= 5 then return end
  told[key] = true
  toldCount = toldCount + 1
  ns.lastError = where .. ": " .. text
  ns.Print("error in " .. ns.lastError)
end
function ns.Try(where, f, ...)
  local ok, a, b = pcall(f, ...)
  if not ok then ns.Report(where, a); return false end
  return true, a, b
end
-- Ask the game something. A sealed answer, or a call this client doesn't
-- have, is nil. Up to three answers.
function ns.Ask(f, ...)
  if type(f) ~= "function" then return nil end
  local ok, a, b, c = pcall(f, ...)
  if not ok then ns.Report("a game call", a); return nil end
  return ns.Plain(a), ns.Plain(b), ns.Plain(c)
end

---------------------------------------------------------------------------
-- /inames perf: our share of the time. Whatever runs often goes through
-- ns.Timed, which only looks at the clock while a measurement is on.
---------------------------------------------------------------------------
local perf          -- { left, elapsed, frames, inside, [part] = ms } while measuring
local meter = CreateFrame("Frame")
meter:Hide()
ns.PERF = { "checks", "put back", "events", "timers", "tooltip" }
function ns.Timed(part, f)
  return function(...)
    if not perf or perf.inside then return f(...) end
    local clock = debugprofilestop
    perf.inside = true
    local started = clock()
    f(...)
    perf[part] = (perf[part] or 0) + clock() - started
    perf.inside = nil
  end
end
function ns.StartPerf(seconds)
  if not rawget(_G, "debugprofilestop") then ns.Print("this client can't measure time."); return end
  seconds = math.max(1, math.min(120, seconds or 10))
  perf = { left = seconds, elapsed = 0, frames = 0 }
  meter:Show()
  ns.Print(string.format("measuring for %d s ...", seconds))
end
meter:SetScript("OnUpdate", function(_, elapsed)
  perf.inside = nil        -- an error may have left it set
  perf.frames, perf.elapsed, perf.left = perf.frames + 1, perf.elapsed + elapsed, perf.left - elapsed
  if perf.left > 0 then return end
  local total, line = 0, {}
  for _, part in ipairs(ns.PERF) do
    total = total + (perf[part] or 0)
    line[#line + 1] = string.format("%s %.3f", part, (perf[part] or 0) / perf.frames)
  end
  ns.Print(string.format("ms per frame over %d frames: %.3f in all; %s", perf.frames, total / perf.frames, table.concat(line, ", ")))
  ns.Print(string.format("that is %.2f %% of the time, with %d nameplates looked after", total / (perf.elapsed * 10), ns.Plates.Held()))
  perf = nil
  meter:Hide()
end)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
ns.DEFAULTS = {
  enabled = true,
  hurtBars = true,    -- anyone hurt shows their health bar
  metBars = false,    -- people you've met keep their whole nameplate
  hear = true,        -- hearing someone say their name counts as meeting them
  hearGroup = true,   -- listens in party and raid chat too
  askFirst = false,   -- hearing it asks you before remembering them
  friendIntros = true,  -- someone you know introduces someone standing near you
  rpNames = true,     -- "call me Red" offers Red as their nickname
  guild = true,       -- guildmates, group and friends count as met
  group = true,
  friends = true,
  glance = "icon",    -- a stranger you mouse over or target: "icon" their name with the
                      -- stranger icon, "only" just the icon, "hide" no name in the
                      -- tooltip, "game" as the game has it
  icon = "ironportrait",
  targetIcon = "name",  -- on the target frame: "name", "portrait" or "off"
  targetSize = 100,   -- percent
  hideGuild = false,  -- a stranger's guild stays out of the tooltip
  trp3 = true,        -- strangers stay strangers in Total RP 3's tooltip and target bar
  trpNotes = true,    -- with their Currently and OOC notes, their name taken out
  npcPlates = false,  -- nameplates on friendly NPCs
  surname = true,
  guildLine = false,
  size = 20,
  diary = true,       -- Social Diary: ask about people you keep running into
  diaryTimes = 3,     -- how many times that takes
  strangerSize = -2,  -- over a stranger's head: 0 is the same as people you've met, -2 is 2 under that
  color = "gold",     -- gold, class, white
  font = 1,
}
ns.GLANCES = { "icon", "only", "hide", "game" }
ns.TARGET_ICONS = { "name", "portrait", "off" }
-- Art/Who/<id>.tga, and the name on the picker page
ns.ICONS = {
  { "ironportrait", "Iron portrait" }, { "goldportrait", "Gold portrait" }, { "badge", "Portrait, ? badge" },
  { "hoodedportrait", "Hooded portrait" }, { "square", "Square portrait" }, { "hooded", "Hooded stranger" },
  { "silver", "Worn silver ?" }, { "oldgold", "Old gold ?" }, { "arcane", "Arcane ?" }, { "silveriron", "Silver ? in iron" },
}
ns.COLORS = { "gold", "class", "white" }
local DIR = "Interface\\AddOns\\ImmersiveNames\\Fonts\\"
-- New fonts only ever go on the end: the setting is a place in this list.
ns.FONTS = {
  { "Default" },
  { "Morpheus", "Fonts\\MORPHEUS.TTF" },
  { "Skurri", "Fonts\\SKURRI.TTF" },
  { "Caveat", DIR .. "Caveat.ttf", 1.2 },
  { "Dancing Script", DIR .. "DancingScript.ttf", 1.15 },
  { "Kalam", DIR .. "Kalam.ttf" },
  { "MedievalSharp", DIR .. "MedievalSharp.ttf" },
}

local function number(v, lo, hi, d)
  v = tonumber(v)
  if not v or v ~= v then return d end
  return math.max(lo, math.min(hi, math.floor(v + 0.5)))
end
local function oneOf(v, list, d)
  for _, x in ipairs(list) do if v == x then return v end end
  return d
end
function ns.FillDB(db)
  local fresh = next(db) == nil
  if db.tooltip ~= nil then            -- 1.0.0 had a tooltip on/off switch
    if db.tooltip == false then db.glance = "game" end
    db.tooltip = nil
  end
  -- Strangers only start 2 smaller on a fresh install. Up to 1.5.5 there was no size of their own.
  if not fresh and type(db.strangerSize) ~= "number" then db.strangerSize = 0 end
  for k, v in pairs(ns.DEFAULTS) do
    if type(db[k]) ~= type(v) then db[k] = v end
  end
  db.size = number(db.size, 10, 40, 20)
  if db.strangerSize ~= -2 then
    db.strangerSize = number(db.strangerSize, 0, 40, 0)
    if db.strangerSize < 10 then db.strangerSize = 0 end
  end
  db.diaryTimes = number(db.diaryTimes, 1, 20, 3)
  db.font = number(db.font, 1, #ns.FONTS, 1)
  db.color = oneOf(db.color, ns.COLORS, "gold")
  db.glance = oneOf(db.glance, ns.GLANCES, ns.DEFAULTS.glance)
  db.targetIcon = oneOf(db.targetIcon, ns.TARGET_ICONS, "name")
  if not db.byName then                -- 1.4.0 started on the portrait: move that over once
    if db.targetIcon == "portrait" then db.targetIcon = "name" end
    db.byName = true
  end
  db.targetSize = number(db.targetSize, 50, 250, 100)
  if type(db.targetSpot) ~= "table" then db.targetSpot = {} end   -- where you dragged it, per target frame
  local ids = {}
  for i, icon in ipairs(ns.ICONS) do ids[i] = icon[1] end
  db.icon = oneOf(db.icon, ids, "ironportrait")
  if type(db.game) ~= "table" then db.game = {} end       -- your own game settings, kept to put back
  if type(db.minimap) ~= "table" then db.minimap = {} end
  return db
end
function ns.FillCharDB(db)
  if type(db.met) ~= "table" then db.met = {} end
  return db
end

---------------------------------------------------------------------------
-- Events. An event this client doesn't know is skipped: registering one
-- throws and would stop the rest of the file.
---------------------------------------------------------------------------
local handlers = {}
local ev = CreateFrame("Frame")
ns.EventFrame = ev
ns.missingEvents = {}
function ns.On(event, fn)
  if not handlers[event] then
    local valid = rawget(_G, "C_EventUtils") and C_EventUtils.IsEventValid
    if (valid and not valid(event)) or not pcall(ev.RegisterEvent, ev, event) then
      table.insert(ns.missingEvents, event)
      return false
    end
    handlers[event] = {}
  end
  table.insert(handlers[event], fn)
  return true
end
ev:SetScript("OnEvent", ns.Timed("events", function(_, event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], ...)
    if not ok then ns.Report(event, err) end
  end
end))
