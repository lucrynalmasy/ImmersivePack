-- The glow and number badge we lay over a talent button. Our own frame on top of the button: the button itself is
-- never changed, and nothing is stored in its table.
local _, ns = ...
local Glow = {}
ns.Glow = Glow

local overlays = setmetatable({}, { __mode = "k" })
local RING = "Interface\\Buttons\\UI-ActionButton-Border" -- the game's own action button glow ring
local GOLD, RED = { 1, 0.82, 0.2 }, { 1, 0.25, 0.2 }

local function make(btn)
  local o = CreateFrame("Frame", nil, btn)
  o:SetAllPoints(btn)
  o:SetFrameLevel((btn:GetFrameLevel() or 1) + 10)
  local ring = o:CreateTexture(nil, "OVERLAY")
  ring:SetTexture(RING)
  ring:SetBlendMode("ADD")
  ring:SetPoint("CENTER", o, "CENTER", 0, 0)
  o.ring = ring
  local badge = o:CreateTexture(nil, "OVERLAY", nil, 6)
  badge:SetPoint("TOPLEFT", o, "TOPLEFT", -7, 7)
  badge:SetSize(18, 18)
  badge:SetColorTexture(0.05, 0.04, 0.02, 0.85)
  o.badge = badge
  local num = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  num:SetDrawLayer("OVERLAY", 7)
  num:SetPoint("CENTER", badge, "CENTER", 0, 0)
  o.num = num
  local ag = ring:CreateAnimationGroup()
  ag:SetLooping("BOUNCE")
  local a = ag:CreateAnimation("Alpha")
  a:SetFromAlpha(1); a:SetToAlpha(0.35); a:SetDuration(0.8)
  o.pulse = ag
  overlays[btn] = o
  return o
end

-- kind: "first" (the next point, pulses), "later" (points after it), "off" (spent off plan)
function Glow.Show(btn, text, kind)
  local o = overlays[btn] or make(btn)
  local w, h = btn:GetSize()
  local s = math.max(w or 36, h or 36) * 1.85
  o.ring:SetSize(s, s)
  local c = kind == "off" and RED or GOLD
  o.ring:SetVertexColor(c[1], c[2], c[3])
  o.num:SetText(text)
  o.num:SetTextColor(c[1], c[2], c[3])
  o.badge:SetWidth(math.max(18, (o.num:GetStringWidth() or 8) + 8))
  if kind == "first" then
    o.ring:SetAlpha(1); o.pulse:Play()
  else
    o.pulse:Stop(); o.ring:SetAlpha(kind == "later" and 0.5 or 0.9)
  end
  o.kind, o.text = kind, text
  o:Show()
end

function Glow.Hide(btn)
  local o = overlays[btn]
  if o then o.pulse:Stop(); o:Hide() end
end

function Glow.Get(btn) return overlays[btn] end

-- What a window shows: { [button] = { text, kind } } from the guide's state and that window's buttons by node.
function Glow.Map(state, byNode)
  local map = {}
  if not state then return map end
  for node, nums in pairs(state.labels) do
    local b = byNode[node]
    if b then map[b] = { text = ns.Plan.Label(nums), kind = nums[1] == 1 and "first" or "later" } end
  end
  for _, o in ipairs(state.result.off) do
    local b = byNode[o.node]
    if b then map[b] = { text = "!", kind = "off" } end
  end
  return map
end

-- One group per window: Apply shows this pass's glows and hides the rest.
function Glow.NewGroup()
  local g = { cur = {} }
  function g:Apply(map)
    for b in pairs(self.cur) do if not map[b] then Glow.Hide(b) end end
    for b, v in pairs(map) do Glow.Show(b, v.text, v.kind) end
    self.cur = map
  end
  function g:Clear() self:Apply({}) end
  return g
end
