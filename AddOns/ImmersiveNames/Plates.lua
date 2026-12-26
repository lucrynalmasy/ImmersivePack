-- What hangs over people's heads. Everything on a stranger's nameplate is held
-- at zero alpha, whoever drew it. Someone you've met gets a floating name of
-- ours instead. A hurt person's health bar is let back in.
-- Nothing here polls the game: a plate is looked at when it appears, when its
-- own unit changes, and when who you know changes.
local _, ns = ...
local L = {}
ns.Plates = L

local records = setmetatable({}, { __mode = "k" })  -- plate -> record, reused with the plate
local byUnit = {}                                   -- "nameplate7" -> record in use
local held = {}                                     -- records holding something at zero
L.byUnit = byUnit

local function usable(o)
  return o and not (o.IsForbidden and o:IsForbidden())
end
local function alphaOf(o) return ns.Plain(o:GetAlpha()) end
local function setAlpha(o, v) return (ns.Try("a nameplate", o.SetAlpha, o, v)) end

---------------------------------------------------------------------------
-- Is this person hurt? "no", "yes", or "sealed" plus a value the game worked
-- out itself (1 hurt, 0 healthy) that can only be handed straight to SetAlpha.
---------------------------------------------------------------------------
local curve
function L.Hurt(unit)
  if ns.Ask(UnitIsDeadOrGhost, unit) then return "no" end
  local now, most = ns.Ask(UnitHealth, unit), ns.Ask(UnitHealthMax, unit)
  if type(now) == "number" and type(most) == "number" then
    return now > 0 and now < most and "yes" or "no"
  end
  local percent, util = rawget(_G, "UnitHealthPercent"), rawget(_G, "C_CurveUtil")
  local step = Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step
  if not (percent and util and util.CreateCurve and step) then return "no" end
  if not curve then
    curve = util.CreateCurve()
    curve:SetType(step)
    curve:AddPoint(0, 1)
    curve:AddPoint(0.9995, 0)
  end
  local ok, value = ns.Try("reading health", percent, unit, false, curve)
  if not ok or value == nil then return "no" end
  return "sealed", value
end

---------------------------------------------------------------------------
-- Holding a plate hidden, and handing it back the way it was
---------------------------------------------------------------------------
local driver = CreateFrame("Frame")
driver:Hide()
L.driver = driver
local function track(r)
  held[r] = (r.hide or next(r.names)) and true or nil
  driver:SetShown(next(held) ~= nil)
end

-- The game pools its unit frames, and Threat Plates moves labels between
-- plates, so anything that left this plate is handed back, not held.
local function gather(r, all)
  local c, g, frame = r.plate:GetNumChildren(), r.plate:GetNumRegions(), r.plate.UnitFrame
  if not all and r.c == c and r.g == g and r.frame == frame then return end
  r.c, r.g, r.frame = c, g, frame
  for o, part in pairs(r.parts) do
    if not usable(o) or o:GetParent() ~= r.plate then
      if part.on and usable(o) then setAlpha(o, part.alpha) end
      r.parts[o] = nil
    end
  end
  local function add(...)
    for i = 1, select("#", ...) do
      local o = select(i, ...)
      if o ~= r.overlay and usable(o) and not r.parts[o] then r.parts[o] = {} end
    end
  end
  add(r.plate:GetChildren())
  add(r.plate:GetRegions())
end

local function hold(r)
  for o, part in pairs(r.parts) do
    if usable(o) then
      local a = alphaOf(o)
      if not part.on then part.on, part.alpha = true, a or 1
      elseif a and a ~= 0 then part.alpha = a end
      if r.hide == "sealed" and part.alpha ~= 0 then setAlpha(o, r.value)
      elseif a ~= 0 then setAlpha(o, 0) end
    end
  end
end
local function letGo(r)
  for o, part in pairs(r.parts) do
    if part.on and usable(o) then
      local a = part.alpha
      -- caught mid fade-in: 0 would leave the plate invisible for good
      if a == 0 and o == r.plate.UnitFrame then a = 1 end
      if setAlpha(o, a) then part.on = nil end
    end
  end
end

-- Names and guild lines written on the plate itself, by the game or another
-- nameplate addon, for when the bar shows and the name mustn't.
local function hideName(r, o)
  if r.names[o] ~= nil or not usable(o) then return end
  local a = alphaOf(o)
  r.names[o] = (a and a ~= 0) and a or 1
  setAlpha(o, 0)
end
local function giveNamesBack(r)
  for o, a in pairs(r.names) do
    if not usable(o) or setAlpha(o, a) then r.names[o] = nil end
  end
end
local function hideNames(r, unit)
  local frame = r.plate.UnitFrame
  if usable(frame) and frame.name then hideName(r, frame.name) end
  local wanted, any = {}, false
  local first, last = ns.People.Names(unit)
  if first then
    wanted[first], any = true, true
    if last then wanted[first .. " " .. last], wanted[first .. "-" .. last] = true, true end
  end
  local guild = ns.Ask(GetGuildInfo, unit)
  if type(guild) == "string" and guild ~= "" then wanted[guild], wanted["<" .. guild .. ">"], any = true, true, true end
  if not any then return end
  local function walk(o, depth)
    if not usable(o) then return end
    for _, region in ipairs({ o:GetRegions() }) do
      if usable(region) and region.GetText then
        local text = ns.Plain(region:GetText())
        if type(text) == "string" and wanted[(text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))] then hideName(r, region) end
      end
    end
    if depth == 0 then return end
    for _, child in ipairs({ o:GetChildren() }) do
      if child ~= r.overlay then walk(child, depth - 1) end
    end
  end
  walk(r.plate, 4)
end

-- The game and other addons write alpha too. Runs only while something is
-- hidden, and writes only what changed.
driver:SetScript("OnUpdate", function()
  for r in pairs(held) do
    if not usable(r.plate) then held[r] = nil
    else
      if r.hide then gather(r); hold(r) end      -- gather: Threat Plates adds its bar a moment late
      for o in pairs(r.names) do
        if usable(o) then
          local a = alphaOf(o)
          if a ~= 0 then
            if a then r.names[o] = a end
            setAlpha(o, 0)
          end
        end
      end
    end
  end
end)

---------------------------------------------------------------------------
-- Our floating name
---------------------------------------------------------------------------
function L.SetFont(fs, scale, base)
  local f = ns.FONTS[ns.db.font] or ns.FONTS[1]
  local size = math.max(6, math.floor((base or ns.db.size) * (f[3] or 1) * (scale or 1) + 0.5))
  local path = f[2] or STANDARD_TEXT_FONT
  local key = path .. size
  if fs.key == key then return end
  if fs:SetFont(path, size, "OUTLINE") == false then fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE") end
  fs.key = key
end
local function color(unit)
  if ns.db.color == "white" then return 1, 1, 1 end
  if ns.db.color == "class" then
    local _, class = ns.Ask(UnitClass, unit)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
  end
  return 1, 0.82, 0
end
local function write(r, unit, name, stranger)
  local frame = r.plate.UnitFrame
  local bar = usable(frame) and (frame.healthBar or frame.HealthBarsContainer)
  if not (usable(bar) and bar:IsVisible()) then bar = nil end
  if r.spot ~= (bar or r.plate) then
    r.spot = bar or r.plate
    r.label:ClearAllPoints()
    if bar then r.label:SetPoint("BOTTOM", bar, "TOP", 0, 4)
    else r.label:SetPoint("CENTER", r.plate, "CENTER", 0, 0) end
  end
  L.SetFont(r.label, 1, stranger and ns.Glance.Size() or nil)
  if stranger then r.label:SetTextColor(0.72, 0.72, 0.72) else r.label:SetTextColor(color(unit)) end
  r.label:SetText(name)
  r.label:Show()
  local guild = not stranger and ns.db.guildLine and ns.Ask(GetGuildInfo, unit)
  if type(guild) == "string" and guild ~= "" then
    L.SetFont(r.guild, 0.7)
    r.guild:SetText("<" .. guild .. ">")
    r.guild:Show()
  else
    r.guild:Hide()
  end
end

---------------------------------------------------------------------------
-- One plate
---------------------------------------------------------------------------
local function clear(r)
  r.label:Hide()
  r.guild:Hide()
  r.hide, r.value = nil, nil
  letGo(r)
  giveNamesBack(r)
  track(r)
end

-- "stranger", "met", or nil for anything that's none of our business
function L.Who(unit)
  if ns.Ask(UnitIsFriend, "player", unit) ~= true then return nil end
  if ns.People.IsPlayer(unit) then
    if ns.Ask(UnitIsUnit, unit, "player") ~= false then return nil end
    local guid = ns.Ask(UnitGUID, unit)
    return ns.People.Knows(guid, unit) and "met" or "stranger", guid
  end
  -- a stranger's pet would give away that someone is there
  if ns.Ask(UnitPlayerControlled, unit) == true and ns.Ask(UnitIsUnit, unit, "pet") == false then
    local owner = ns.Ask(rawget(_G, "UnitOwnerGUID"), unit)
    if owner and ns.People.Knows(owner) then return nil end
    return "pet"
  end
end

local function hide(r, unit, bars)
  local hurt, value = "no", nil
  if bars and ns.db.hurtBars then hurt, value = L.Hurt(unit) end
  r.hurt = hurt
  giveNamesBack(r)
  if hurt == "yes" then
    r.hide, r.value = nil, nil
    letGo(r)
  else
    r.hide, r.value = hurt == "sealed" and "sealed" or "all", value
    gather(r, true)
    hold(r)
  end
  if hurt ~= "no" then hideNames(r, unit) end
  track(r)
end

local function paint(r)
  local unit = r.unit
  local who, guid = L.Who(unit)
  r.who = who
  if not who or (who == "met" and ns.db.metBars) then
    r.hurt = nil
    clear(r)
    return
  end
  hide(r, unit, who ~= "pet")
  local name = who == "met" and ns.People.Label(guid, unit)
  local stranger = who == "stranger"
  if stranger and ns.Glance.At(r) then name = ns.Glance.Text(unit) end
  if name then write(r, unit, name, stranger) else r.label:Hide(); r.guild:Hide() end
end
local function safePaint(r)
  if r.unit and not ns.Try("drawing a nameplate", paint, r) then clear(r) end
end

L.Draw = safePaint

local function onUnitEvent(self, event)
  local r = self.record
  if not r.unit then return end
  if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
    if not r.hurt or r.who == "pet" or not ns.db.hurtBars then return end
    local hurt, value = L.Hurt(r.unit)
    if hurt == "sealed" and r.hurt == "sealed" then r.value = value; return end
    if hurt == r.hurt then return end
  end
  safePaint(r)
end

local UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_FACTION" }
function L.Added(unit)
  unit = ns.Plain(unit)
  if type(unit) ~= "string" then return end
  local plate = ns.Ask(C_NamePlate.GetNamePlateForUnit, unit)
  if not usable(plate) then return end
  local r = records[plate]
  if r and r.unit and r.unit ~= unit then L.Removed(r.unit) end
  -- Mobs and vendors never get a record.
  if not L.Who(unit) then
    if r then r.unit = nil end
    return
  end
  if not r then
    local overlay = CreateFrame("Frame", nil, plate)
    overlay:SetAllPoints(plate)
    r = { plate = plate, overlay = overlay, parts = {}, names = {} }
    r.label = overlay:CreateFontString(nil, "OVERLAY")
    r.label:SetWordWrap(false)
    r.guild = overlay:CreateFontString(nil, "OVERLAY")
    r.guild:SetPoint("TOP", r.label, "BOTTOM", 0, -1)
    r.guild:SetTextColor(0.85, 0.85, 0.85)
    L.SetFont(r.label); L.SetFont(r.guild, 0.7)     -- a font string without a font can't take text
    overlay.record = r
    overlay:SetScript("OnEvent", onUnitEvent)
    records[plate] = r
  end
  r.unit = unit
  byUnit[unit] = r
  ns.Glance.Arrived(r)
  for _, e in ipairs(UNIT_EVENTS) do r.overlay:RegisterUnitEvent(e, unit) end
  safePaint(r)
  L.Later()
end
function L.Removed(unit)
  unit = ns.Plain(unit)
  local r = unit and byUnit[unit]
  if not r then return end
  byUnit[unit] = nil
  ns.Glance.Gone(r)
  r.overlay:UnregisterAllEvents()
  r.unit, r.who, r.hurt = nil, nil, nil
  clear(r)
end

function L.Refresh()
  for _, r in pairs(byUnit) do safePaint(r) end
end
-- Other nameplate addons write their name a moment after the plate appears.
local later
function L.Later()
  if later then return end
  later = true
  C_Timer.After(0.1, function()
    later = nil
    if not ns.active then return end
    for _, r in pairs(byUnit) do
      if r.hurt and r.hurt ~= "no" then safePaint(r) end
    end
  end)
end

-- Plates already up when we start. The game's own list can come back empty on
-- Forever, so each nameplate unit is asked for by name too.
function L.Start()
  for i = 1, 60 do
    local unit = "nameplate" .. i
    if not byUnit[unit] and usable((ns.Ask(C_NamePlate.GetNamePlateForUnit, unit))) then L.Added(unit) end
  end
  L.Refresh()
end
function L.Stop()
  for unit in pairs(byUnit) do L.Removed(unit) end
end

function L.Count()
  local c = { strangers = 0, met = 0, hurt = 0, showing = 0 }
  for _, r in pairs(byUnit) do
    if r.who == "met" then c.met = c.met + 1 elseif r.who == "stranger" then c.strangers = c.strangers + 1 end
    if r.hurt == "yes" then c.hurt = c.hurt + 1 end
    if r.hide == "all" then
      for o in pairs(r.parts) do
        local a = usable(o) and o:IsVisible() and alphaOf(o)
        if a and a > 0 then c.showing = c.showing + 1; break end
      end
    end
  end
  return c
end
