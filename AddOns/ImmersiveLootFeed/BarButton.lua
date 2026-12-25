-- BarButton: one small button per addon for minimap button bars (OneForAll's
-- bar at the bottom right and the like). Our own code; the same file ships in
-- RP Wheel, ImmersiveQuest and ImmersiveLootFeed (source: addon-hub
-- source/shared/BarButton.lua, copied in by each build).
--
--  * If another addon already loaded LibDataBroker and LibDBIcon, the button is
--    registered there. Button bars all know how to collect those.
--  * Otherwise it's a plain minimap button of our own, built the same way (a
--    31px Button on the Minimap with the gold tracking ring), so bars that sweep
--    the minimap's buttons take it too. Without a bar, drag it around the
--    minimap's edge.
--
-- ns.BarButton.New{
--   name = "RPWheel",               unique; the frame is <name>MinimapButton
--   title = "RP Wheel",
--   icon = "Interface\\AddOns\\...",
--   store = function() return savedTable end,   keeps hide and minimapPos
--   angle = 225,                    where it starts on the minimap (degrees)
--   click = function(self, button) end,
--   tooltip = function(tt) end,     extra tooltip lines
-- }
local _, ns = ...
ns = ns or {}
local BB = {}
ns.BarButton = BB

local RING = "Interface\\Minimap\\MiniMap-TrackingBorder"
local BACK = "Interface\\Minimap\\UI-Minimap-Background"
local HIGHLIGHT = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local function showTooltip(self, o)
  local tt = rawget(_G, "GameTooltip")
  if not tt then return end
  tt:SetOwner(self, "ANCHOR_LEFT")
  tt:SetText(o.title)
  if o.tooltip then o.tooltip(tt) end
  tt:Show()
end

local function hideTooltip()
  local tt = rawget(_G, "GameTooltip")
  if tt then tt:Hide() end
end

function BB.New(o)
  local b = { o = o }

  local function store()
    local s = o.store()
    if s.hide == nil then s.hide = false end
    if type(s.minimapPos) ~= "number" then s.minimapPos = o.angle or 225 end
    return s
  end

  -- LibDBIcon, when another addon brought it
  local function viaLibrary(s)
    local LS = rawget(_G, "LibStub")
    if type(LS) ~= "table" and type(LS) ~= "function" then return false end
    local okA, ldb = pcall(LS, "LibDataBroker-1.1", true)
    local okB, dbi = pcall(LS, "LibDBIcon-1.0", true)
    if not (okA and okB and ldb and dbi) then return false end
    local ok = pcall(function()
      local obj = ldb:GetDataObjectByName(o.name) or ldb:NewDataObject(o.name, {
        type = "launcher", text = o.title, icon = o.icon,
        OnClick = function(self, button) o.click(self, button) end,
        OnTooltipShow = function(tt)
          tt:AddLine(o.title)
          if o.tooltip then o.tooltip(tt) end
        end,
      })
      dbi:Register(o.name, obj, s)
    end)
    if not ok then return false end
    b.lib = dbi
    b.kind = "LibDBIcon"
    return true
  end

  -- our own minimap button
  local function place(f, s)
    local mm = rawget(_G, "Minimap")
    if not mm or f:GetParent() ~= mm then return end   -- a bar has it: the bar places it
    local a = math.rad(s.minimapPos)
    local r = (mm:GetWidth() or 140) / 2 + 10
    f:ClearAllPoints()
    f:SetPoint("CENTER", mm, "CENTER", math.cos(a) * r, math.sin(a) * r)
  end

  local function ownButton(s)
    local mm = rawget(_G, "Minimap")
    if not mm then return false end
    local f = CreateFrame("Button", o.name .. "MinimapButton", mm)
    f:SetSize(31, 31)
    f:SetFrameStrata("MEDIUM")
    f:SetFrameLevel(8)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:RegisterForDrag("LeftButton")
    f:SetHighlightTexture(HIGHLIGHT)
    f.background = f:CreateTexture(nil, "BACKGROUND")
    f.background:SetSize(20, 20)
    f.background:SetTexture(BACK)
    f.background:SetPoint("TOPLEFT", 7, -5)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(18, 18)
    f.icon:SetTexture(o.icon)
    f.icon:SetPoint("TOPLEFT", 7, -6)
    if f.CreateMaskTexture and f.icon.AddMaskTexture then
      local m = f:CreateMaskTexture()
      if m then
        m:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(f.icon)
        f.icon:AddMaskTexture(m)
      end
    end
    f.border = f:CreateTexture(nil, "OVERLAY")
    f.border:SetSize(53, 53)
    f.border:SetTexture(RING)
    f.border:SetPoint("TOPLEFT")

    f:SetScript("OnClick", function(self, button)
      if self.dragged then self.dragged = nil return end
      hideTooltip()
      o.click(self, button)
    end)
    f:SetScript("OnEnter", function(self) showTooltip(self, o) end)
    f:SetScript("OnLeave", hideTooltip)
    f:SetScript("OnDragStart", function(self)
      if self:GetParent() ~= mm then return end   -- in a bar: the bar decides
      hideTooltip()
      self:LockHighlight()
      self:SetScript("OnUpdate", function()
        local mx, my = mm:GetCenter()
        local cx, cy = GetCursorPosition()
        local sc = mm:GetEffectiveScale()
        if not (mx and cx and sc and sc > 0) then return end
        s.minimapPos = math.deg(math.atan2(cy / sc - my, cx / sc - mx)) % 360
        place(self, s)
      end)
    end)
    f:SetScript("OnDragStop", function(self)
      self:SetScript("OnUpdate", nil)
      self:UnlockHighlight()
      self.dragged = true
      if C_Timer and C_Timer.After then C_Timer.After(0, function() self.dragged = nil end) end
    end)
    place(f, s)
    if s.hide then f:Hide() else f:Show() end
    b.frame = f
    b.kind = "own"
    return true
  end

  function b.Create()
    if b.kind then return b.kind end
    local s = store()
    if not viaLibrary(s) then ownButton(s) end
    return b.kind
  end

  function b.Shown()
    local s = store()
    return b.kind ~= nil and not s.hide
  end

  function b.SetShown(on)
    local s = store()
    s.hide = not on
    if b.lib then
      pcall(on and b.lib.Show or b.lib.Hide, b.lib, o.name)
    elseif b.frame then
      if on then b.frame:Show() else b.frame:Hide() end
    end
  end

  -- the frame the button is drawn as, for "open above the button"
  function b.Frame()
    if b.frame then return b.frame end
    if b.lib and b.lib.GetMinimapButton then
      local ok, f = pcall(b.lib.GetMinimapButton, b.lib, o.name)
      if ok then return f end
    end
    return nil
  end

  -- made at login: by then every addon's libraries and saved settings are in
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_LOGIN")
  ev:SetScript("OnEvent", function()
    b.Create()
    if o.ready then o.ready(b) end
  end)
  return b
end
