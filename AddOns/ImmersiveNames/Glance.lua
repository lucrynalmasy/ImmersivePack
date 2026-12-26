-- Looking at a stranger: mouse over or target them and you see the name, with
-- an icon beside it that says you haven't met, so don't use it. Over their
-- head, in the tooltip and on the target frame.
local _, ns = ...
local G = {}
ns.Glance = G

local DIR = "Interface\\AddOns\\ImmersiveNames\\Art\\Who\\"
function G.Icon(id) return DIR .. (id or ns.db.icon) end
-- the icon as part of a line of text
function G.Mark(size) return string.format("|T%s:%d:%d|t", G.Icon(), size, size) end
function G.Marked(text) return text:find(DIR, 1, true) ~= nil end

-- how big it is over their head: its own size, or the one for people you've met
function G.Size()
  local own = ns.db.strangerSize
  return own > 0 and own or ns.db.size + own
end
function G.On() return ns.active and (ns.db.glance == "icon" or ns.db.glance == "only") end
-- What goes over a stranger you're looking at, or nil
function G.Text(unit)
  if not G.On() then return nil end
  if ns.db.glance == "only" then return G.Mark(math.floor(G.Size() * 1.7 + 0.5)) end
  local name = ns.People.FullName(unit)
  return name and G.Mark(math.floor(G.Size() * 1.2 + 0.5)) .. " " .. name
end

-- The plates you're looking at. Only these two are ever drawn for it.
local looking = {}            -- "target" / "mouseover" -> plate record
function G.At(r) return looking.target == r or looking.mouseover == r end

local function find(token)
  if not ns.active then return nil end
  for unit, r in pairs(ns.Plates.byUnit) do
    if ns.Ask(UnitIsUnit, unit, token) == true then return r end
  end
end
local function look(token, r)
  local old = looking[token]
  if old == r then return end
  looking[token] = r
  if old then ns.Plates.Draw(old) end
  if r then ns.Plates.Draw(r) end
end
function G.Gone(r)
  if looking.target == r then looking.target = nil end
  if looking.mouseover == r then looking.mouseover = nil end
end
-- a plate can turn up after you've already targeted them
function G.Arrived(r)
  for _, token in ipairs({ "target", "mouseover" }) do
    if ns.Ask(UnitIsUnit, r.unit, token) == true then looking[token] = r end
  end
end

-- The game says when the mouse finds someone, not when it leaves. This asks
-- only while the mouse is on somebody.
local watching
local function watch()
  if watching or not looking.mouseover then return end
  watching = true
  C_Timer.After(0.15, ns.Timed("timers", function()
    watching = nil
    local r = looking.mouseover
    if not r then return end
    if not r.unit or ns.Ask(UnitIsUnit, r.unit, "mouseover") ~= true then look("mouseover", find("mouseover")) end
    watch()
  end))
end

---------------------------------------------------------------------------
-- The icon on the target frame: small after the name, or on the portrait,
-- straight above (or below) the level bubble. Hold Shift to drag it anywhere on
-- the frame, Shift-right-click puts it back.
---------------------------------------------------------------------------
local signs = {}
-- each target frame we know: its name text, its portrait, its level bubble
local function targetFrames()
  local out = {}
  local ours = rawget(_G, "ImmersiveTargetFrameTarget")
  local itf = ours and ours.itf
  if itf and itf.name then out[#out + 1] = { key = "ours", name = itf.name, portrait = itf.portrait, level = itf.badge } end
  local tf = rawget(_G, "TargetFrame")
  if tf then
    local main = tf.TargetFrameContent and tf.TargetFrameContent.TargetFrameContentMain
    local name = main and main.Name or tf.name or tf.Name
    local box = tf.TargetFrameContainer
    if name then
      out[#out + 1] = { key = "game", name = name,
        portrait = box and box.Portrait or tf.portrait or tf.Portrait or rawget(_G, "TargetFramePortrait"),
        level = main and main.LevelText or tf.levelText or tf.LevelText or rawget(_G, "TargetFrameTextureFrameLevelText") }
    end
  end
  return out
end
local function setSize(sign, size)
  size = size * ns.db.targetSize / 100
  sign:SetSize(size, size)
end
local function byName(sign, text)
  setSize(sign, 13)
  local width = ns.Ask(text.GetStringWidth, text)
  local side = ns.Ask(text.GetJustifyH, text)
  local room = ns.Ask(text.GetWidth, text)
  if width and room and room > 0 then width = math.min(width, room) end
  if width and side == "LEFT" then sign:SetPoint("LEFT", text, "LEFT", width + 3, 0)
  elseif width and side == "CENTER" then sign:SetPoint("LEFT", text, "CENTER", width / 2 + 3, 0)
  else sign:SetPoint("LEFT", text, "RIGHT", 3, 0) end
end
local function onPortrait(sign, t)
  local p = t.portrait
  local level = t.level and ns.Ask(t.level.IsShown, t.level) and t.level or nil
  local size = p and ns.Ask(p.IsShown, p) and ns.Ask(p.GetWidth, p)
  if not size or size <= 0 then
    -- a portrait we can't find: straight up from the level instead
    if p or not level then return false end
    setSize(sign, 18)
    sign:SetPoint("CENTER", level, "CENTER", 0, 48)
    return true
  end
  local x, y = size * 0.41, size * 0.41            -- the top right of the ring
  local px, py = ns.Ask(p.GetCenter, p)
  local lx, ly
  if level then lx, ly = ns.Ask(level.GetCenter, level) end
  -- the level bubble's own side, turned over: right above it, or right below
  -- when the frame is flipped. A level written somewhere else on the frame
  -- (by the name) doesn't count.
  if px and py and lx and ly then
    local dx, dy = lx - px, py - ly
    local far = math.sqrt(dx * dx + dy * dy)
    if far > size * 0.3 and far < size * 0.95 then
      -- a level halfway up the side would be covered: go to the corner above it
      if math.abs(dy) < size * 0.3 then x, y = (dx < 0 and -0.4 or 0.4) * size, size * 0.46
      else x, y = dx, dy end
    end
  end
  setSize(sign, 18)
  sign:SetPoint("CENTER", p, "CENTER", x, y)
  return true
end
function G.Describe()
  local out = {}
  for _, t in ipairs(targetFrames()) do
    out[#out + 1] = (t.key == "game" and "the game's" or "ours") .. " (portrait " .. (t.portrait and "found" or "not found") .. ", level "
      .. (t.level and "found" or "not found") .. ")"
  end
  return #out > 0 and table.concat(out, ", ") or "none I know"
end
-- The mouse goes through the icon to the target frame, except with Shift held.
local function grab()
  local shift = ns.Ask(IsShiftKeyDown) == true
  for _, sign in pairs(signs) do sign:EnableMouse(shift and sign:IsShown()) end
end
local function makeSign(t)
  local parent = t.name:GetParent()
  local sign = CreateFrame("Frame", nil, parent)
  sign:SetFrameLevel(parent:GetFrameLevel() + 5)
  sign.tex = sign:CreateTexture(nil, "OVERLAY")
  sign.tex:SetAllPoints(sign)
  sign:SetMovable(true)
  sign:EnableMouse(false)
  sign:RegisterForDrag("LeftButton")
  sign:SetScript("OnDragStart", sign.StartMoving)
  sign:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y = ns.Ask(self.GetCenter, self)
    local px, py = ns.Ask(parent.GetCenter, parent)
    if x and y and px and py then ns.db.targetSpot[t.key] = { x = x - px, y = y - py } end
    ns.Changed()
  end)
  sign:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then ns.db.targetSpot[t.key] = nil; ns.Changed() end
  end)
  return sign
end
local function dragged(sign, t)
  local spot = ns.db.targetSpot[t.key]
  if type(spot) ~= "table" or type(spot.x) ~= "number" or type(spot.y) ~= "number" then return false end
  setSize(sign, ns.db.targetIcon == "name" and 13 or 18)
  sign:SetPoint("CENTER", t.name:GetParent(), "CENTER", spot.x, spot.y)
  return true
end
function G.Sign()
  local on = G.On() and ns.db.targetIcon ~= "off" and ns.Plates.Who("target") == "stranger"
  if not on then
    for _, sign in pairs(signs) do sign:Hide() end
    return
  end
  for _, t in ipairs(targetFrames()) do
    local sign = signs[t.name]
    if not sign then sign = makeSign(t); signs[t.name] = sign end
    sign.tex:SetTexture(G.Icon())
    sign:ClearAllPoints()
    if not dragged(sign, t) and (ns.db.targetIcon == "name" or not onPortrait(sign, t)) then byName(sign, t.name) end
    sign:Show()
  end
  grab()
end
G.signs = signs

function G.Target()
  look("target", find("target"))
  -- after the frame itself has written the new name
  C_Timer.After(0, function() ns.Try("the target frame", G.Sign) end)
end
function G.Mouse()
  look("mouseover", find("mouseover"))
  watch()
end
function G.Reset()
  looking.target, looking.mouseover = nil, nil
  if ns.active then G.Target() else G.Sign() end
end
function G.Install()
  ns.On("PLAYER_TARGET_CHANGED", G.Target)
  ns.On("UPDATE_MOUSEOVER_UNIT", G.Mouse)
  ns.On("MODIFIER_STATE_CHANGED", function(key) if key == "LSHIFT" or key == "RSHIFT" then grab() end end)
end
