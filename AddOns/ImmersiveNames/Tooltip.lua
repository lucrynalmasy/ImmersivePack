-- A stranger's tooltip: their name with the stranger icon, or no name at all.
local _, ns = ...
local T = {}
ns.Tooltip = T

function T.Text(unit)
  local race = unit and ns.Ask(UnitRace, unit)
  return type(race) == "string" and race ~= "" and (race .. " stranger") or "Stranger"
end
local GREY = "|cffb8b8b8"
local NOTE = "You haven't met."
local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- Is this line the guild? Other tooltip addons color it, bracket it and add
-- the rank or realm. The level line has a number in it and is never taken.
local function isGuild(text, guild)
  text = plain(text):match("^[%s<%[]*(.-)[%s>%]]*$")
  if text == guild or text:sub(1, #guild + 1) == guild .. "-" then return true end
  if text:find("%d") then return false end
  local from, to = text:find(guild, 1, true)
  if not from then return false end
  return not text:sub(from - 1, from - 1):find("%w") and not text:sub(to + 1, to + 1):find("%w") or false
end
local function guildLine(unit)
  local guild = ns.Ask(GetGuildInfo, unit)
  if type(guild) ~= "string" or guild == "" then return nil end
  for i = 2, 3 do
    local line = rawget(_G, "GameTooltipTextLeft" .. i)
    local text = line and ns.Ask(line.GetText, line)
    if type(text) == "string" and isGuild(text, guild) then return line end
  end
end

-- The unit in the tooltip when it's a stranger we have something to say about
local function strangerIn(tt)
  if not ns.active or ns.db.glance == "game" or tt ~= rawget(_G, "GameTooltip") then return nil end
  if tt.IsForbidden and tt:IsForbidden() then return nil end
  local _, unit = ns.Ask(tt.GetUnit, tt)
  if type(unit) ~= "string" or ns.Plates.Who(unit) ~= "stranger" then return nil end
  return unit
end

local NOTED = GREY .. NOTE .. "|r"
local busy
-- true if it changed anything
local function fix(tt)
  local unit = strangerIn(tt)
  local line = unit and rawget(_G, "GameTooltipTextLeft1")
  if not line then return false end
  -- Keep the game's own line, title and all, when it can be read.
  local text = ns.Ask(line.GetText, line)
  if type(text) ~= "string" then text = nil end
  local guild = ns.db.hideGuild and guildLine(unit)
  -- Our name line is there already: only a guild that came back is left to do.
  local done = text and (ns.Glance.Marked(text) or ns.db.glance == "hide" and text == T.Text(unit))
  if done then
    if not guild then return false end
    local at = text:find("\n" .. NOTED, 1, true)
    if at then line:SetText(text:sub(1, at - 1)) end
    guild:SetText(NOTED)
    return true
  end
  if ns.db.glance == "hide" then
    line:SetText(T.Text(unit))
    if guild then guild:SetText(NOTED) end
    return true
  end
  if ns.db.glance == "only" then text = T.Text(unit) end
  if not text or text == "" then text = ns.People.FullName(unit) end
  if not text then return false end
  text = ns.Glance.Mark(18) .. " " .. GREY .. plain(text) .. "|r"
  -- The note goes right under the name: in the guild's place when that's
  -- hidden or already swapped, else as a second row of the name line.
  local second = rawget(_G, "GameTooltipTextLeft2")
  local swapped = ns.db.hideGuild and second and ns.Ask(second.GetText, second) == NOTED
  if guild then guild:SetText(NOTED)
  elseif not swapped then text = text .. "\n" .. NOTED end
  line:SetText(text)
  return true
end
function T.Fix(tt)
  if busy then return false end
  busy = true
  local _, changed = ns.Try("the tooltip", fix, tt)
  busy = nil
  return changed == true
end
-- Other tooltip addons (Leatrix Plus and the like) write the name and guild
-- again after us. Whoever writes last, a stranger stays a stranger.
local function watchLines()
  local function again() if not busy and ns.active then T.Fix(rawget(_G, "GameTooltip")) end end
  for i = 1, 3 do
    local line = rawget(_G, "GameTooltipTextLeft" .. i)
    for _, how in ipairs({ "SetText", "SetFormattedText" }) do
      if line and line[how] then hooksecurefunc(line, how, ns.Timed("tooltip", again)) end
    end
  end
  local tt = rawget(_G, "GameTooltip")
  if tt and tt.Show then
    hooksecurefunc(tt, "Show", function(self)
      if busy or not T.Fix(self) then return end
      busy = true
      ns.Try("the tooltip", self.Show, self)     -- fits the box to the new text
      busy = nil
    end)
  end
end

---------------------------------------------------------------------------
-- Total RP 3 draws its own tooltip and its own bar for your target, with the
-- roleplay name on both. A stranger is a stranger there too: their profile
-- shows once you've met. Works on what TRP3 has just written, so nothing here
-- runs unless it does.
---------------------------------------------------------------------------
local function trpOn() return ns.active and ns.db.trp3 and ns.db.glance ~= "game" end
-- the first line for a stranger, from the name TRP3 or the game would show
local function nameLine(unit, name, size)
  local mode = ns.db.glance
  if mode == "hide" then return GREY .. T.Text(unit) .. "|r" end
  if type(name) == "string" and mode ~= "only" then
    name = plain(name):gsub("|T.-|t", ""):gsub("|A.-|a", ""):match("^%s*(.-)%s*$")
  else name = nil end
  if mode ~= "only" and (not name or name == "") then name = ns.People.FullName(unit) end
  return ns.Glance.Mark(size) .. " " .. GREY .. (name or T.Text(unit)) .. "|r"
end

-- Their Currently and OOC notes, as TRP3 has just written them: a heading with
-- the note on the line under it. TRP3's own settings already chose which ones
-- show and how long they are.
local function line(i) return rawget(_G, "TRP3_CharacterTooltipTextLeft" .. i) end
local function written(i)
  local fs = line(i)
  local text = fs and ns.Ask(fs.GetText, fs)
  if type(text) ~= "string" then return nil end
  local _, size = ns.Ask(fs.GetFont, fs)
  return text, size
end
local function trpNames(unit)
  local names = {}
  local function add(first, last)
    first = type(first) == "string" and first ~= "" and first or nil
    last = type(last) == "string" and last ~= "" and last or nil
    if first and last then names[#names + 1] = first .. " " .. last end
    names[#names + 1] = first
    names[#names + 1] = last
  end
  add(ns.People.Names(unit))
  local api = rawget(_G, "AddOn_TotalRP3")
  local player = api and api.Player and ns.Ask(api.Player.CreateFromUnit, unit)
  if player then add(ns.Ask(player.GetFirstName, player), (ns.Ask(player.GetLastName, player))) end
  return names
end
local function trpNotes(tt, unit)
  if not ns.db.trpNotes then return nil end
  local loc = rawget(_G, "TRP3_API") and TRP3_API.loc or {}
  local heads = { [loc.DB_STATUS_CURRENTLY or "Currently"] = true, [loc.DB_STATUS_CURRENTLY_OOC or "Other information (OOC)"] = true }
  local count, notes, names = ns.Ask(tt.NumLines, tt) or 0, {}, nil
  local i = 2
  while i < count do
    local head, headSize = written(i)
    if head and heads[plain(head)] then
      local text, size = written(i + 1)
      if text then
        names = names or trpNames(unit)
        local color = text:match("^|c%x%x%x%x%x%x%x%x") or "|cffffffff"
        notes[#notes + 1] = { head = head, headSize = headSize, size = size,
          text = color .. ns.Hearing.WithoutName(plain(text), names) .. "|r" }
      end
      i = i + 1
    end
    i = i + 1
  end
  return notes
end
local function addNotes(tt, notes)
  local util = rawget(_G, "TRP3_TooltipUtil")
  local function add(text, size, wrap)
    tt:AddLine(text, 1, 1, 1, wrap)
    if util and util.SetLineFontOptions and size then util.SetLineFontOptions(tt, tt:NumLines(), size) end
  end
  for _, note in ipairs(notes) do
    add(" ", note.headSize)
    add(note.head, note.headSize)
    add(note.text, note.size, true)
  end
end

local writing
local function trpTooltip(tt)
  if writing or not trpOn() then return end
  local unit = ns.Plain(tt.targetType)
  if type(unit) ~= "string" then return end
  local who = ns.Plates.Who(unit)
  if who ~= "stranger" and who ~= "pet" then return end
  local first = rawget(_G, "TRP3_CharacterTooltipTextLeft1")
  local name = first and ns.Ask(first.GetText, first)
  writing = true
  ns.Try("Total RP's tooltip", function()
    local notes = who == "stranger" and trpNotes(tt, unit)
    tt:ClearLines()
    if who == "pet" then
      tt:AddLine(type(name) == "string" and name or "Companion", 1, 1, 1)
      tt:AddLine(GREY .. "A stranger's companion.|r", 1, 1, 1)
    else
      tt:AddLine(nameLine(unit, name, 18), 1, 1, 1)
      tt:AddLine(GREY .. NOTE .. "|r", 1, 1, 1)
      local guild = not ns.db.hideGuild and ns.Ask(GetGuildInfo, unit)
      if type(guild) == "string" and guild ~= "" then tt:AddLine("<" .. guild .. ">", 1, 1, 1) end
      local level = ns.Ask(UnitLevel, unit)
      tt:AddLine(string.format("Level %s %s %s", type(level) == "number" and level > 0 and level or "??",
        ns.Ask(UnitRace, unit) or "", ns.Ask(UnitClass, unit) or ""), 1, 1, 1)
      if notes then addNotes(tt, notes) end
    end
    tt:Show()          -- fits the box to the shorter text
  end)
  writing = nil
end
-- the second tooltip above it: the name and story of what they're riding
local function trpMount(tt)
  if not trpOn() then return end
  local unit = ns.Plain(tt.targetType)
  if type(unit) == "string" and ns.Plates.Who(unit) == "stranger" then tt:Hide() end
end

-- The title on TRP3's target bar. What it wrote is kept, to put back when you meet.
local title, titling
function T.Bar()
  local bar = rawget(_G, "TRP3_TargetFrame")
  if not bar or not T.barHooked or title == nil then return end
  local text = title
  if trpOn() and ns.Plates.Who("target") == "stranger" then text = nameLine("target", title, 14) end
  titling = true
  ns.Try("Total RP's target bar", bar.SetTitleText, bar, text)
  titling = nil
end
-- TRP3 makes its target bar while it starts, so this is asked again until it's there.
function T.HookTRP()
  local tt, mount, bar = rawget(_G, "TRP3_CharacterTooltip"), rawget(_G, "TRP3_CompanionTooltip"), rawget(_G, "TRP3_TargetFrame")
  if tt and not T.trpHooked then
    T.trpHooked = true
    hooksecurefunc(tt, "Show", ns.Timed("tooltip", function(self) ns.Try("Total RP's tooltip", trpTooltip, self) end))
    if mount then hooksecurefunc(mount, "Show", function(self) ns.Try("Total RP's tooltip", trpMount, self) end) end
  end
  if bar and bar.SetTitleText and not T.barHooked then
    T.barHooked = true
    title = bar.GetTitleText and ns.Ask(bar.GetTitleText, bar)
    hooksecurefunc(bar, "SetTitleText", function(_, text)
      if titling then return end
      title = ns.Plain(text)
      T.Bar()
    end)
    T.Bar()
  end
end

function T.Install()
  local tdp = rawget(_G, "TooltipDataProcessor")
  local kind = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit
  if tdp and tdp.AddTooltipPostCall and kind then
    tdp.AddTooltipPostCall(kind, ns.Timed("tooltip", function(tt) T.Fix(tt) end))
    ns.Try("the tooltip", watchLines)
    return true
  end
  return false
end
