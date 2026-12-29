-- The feed: rows that slide in, stack, bump, and leave one by one.
local ADDON, ns = ...
local F = {}
ns.Feed = F
local I = ns.Item

local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\"
F.ROW_W, F.ROW_H, F.GAP = 300, 36, 4
local IN_TIME, OUT_TIME, LEAVE_GAP, PULSE_TIME = 0.25, 0.35, 0.15, 0.5
local ICON, FRAME = 28, 34          -- the icon, and the frame around it
local SHINE_TIME, SHINE_W, STAR_TIME = 0.9, 80, 0.45
local SHINE_FROM = 24              -- the light starts here (from the icon side)...
local SHINE_RUN = F.ROW_W - 58     -- ...and goes this far
local RARE, EPIC, LEGENDARY, ARTIFACT = 3, 4, 5, 6
local MONEY_ICON = "Interface\\Icons\\INV_Misc_Coin_01"

F.rows = {}      -- oldest first
local pool = {}
local frame, box, nextLeave = nil, nil, 0

local function db() return ns.db or ns.DEFAULTS end

-- OnUpdate runs only while something moves: a row sliding in or out, gliding
-- to its place, a count pulsing. A row that is just waiting out its hold time
-- needs nothing every frame, so the frame sleeps and one timer wakes it when
-- the next row is due. An empty or settled feed does nothing at all.
local function onUpdate(_, elapsed) F.Update(elapsed) end
local wakeToken = 0
local pendingAt           -- when the one planned wake-up fires
function F.Awake() return frame and frame:GetScript("OnUpdate") ~= nil or false end
function F.Wake()
  if not frame or frame:GetScript("OnUpdate") then return end
  wakeToken = wakeToken + 1          -- a timer still waiting is out of date
  pendingAt = nil
  frame:SetScript("OnUpdate", onUpdate)
end
function F.Sleep() if frame then frame:SetScript("OnUpdate", nil) end end
-- look again at a given time (a row's hold time running out); one is already
-- planned early enough, nothing new is made
function F.WakeAt(at, now)
  now = now or ns.Now()
  if pendingAt and pendingAt <= at + 0.001 then return end
  wakeToken = wakeToken + 1
  local token = wakeToken
  local delay = math.max(0.02, at - now + 0.01)
  pendingAt = now + delay
  C_Timer.After(delay, function()
    if token == wakeToken then pendingAt = nil; F.Wake() end
  end)
end
local function canTime()
  local t = rawget(_G, "C_Timer")
  return t and t.After and true or false
end

---------------------------------------------------------------------------
-- Money text: the game's coin string if it has one, else our own colors
---------------------------------------------------------------------------
function F.MoneyText(copper)
  copper = math.floor(tonumber(copper) or 0)
  local f = rawget(_G, "GetCoinTextureString")
  if f then
    local s = ns.Call(f, copper)
    if type(s) == "string" then return s end
  end
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. "|cffe6c35cg|r" end
  if s > 0 then out[#out + 1] = s .. "|cffc8c8d2s|r" end
  if c > 0 or #out == 0 then out[#out + 1] = c .. "|cffbe6e32c|r" end
  return table.concat(out, " ")
end

---------------------------------------------------------------------------
-- Row frames
---------------------------------------------------------------------------
-- Our own text only, never the game's font objects. SetFont is told once per
-- size (the pulse asks for half-point steps), its answer is checked, and a
-- font that won't load falls back to Friz, then to the game's font object, so
-- text never goes blank.
local FALLBACK_FONT = "Fonts\\FRIZQT__.TTF"
local function setFontSize(fs, size, flags)
  flags = flags or "OUTLINE"
  size = math.floor(size * 2 + 0.5) / 2
  if fs._ok and fs._size == size and fs._flags == flags then return end
  local font = fs._font or (rawget(_G, "STANDARD_TEXT_FONT") or FALLBACK_FONT)
  if fs:SetFont(font, size, flags) == false then
    font = FALLBACK_FONT
    if fs:SetFont(font, size, flags) == false then
      font = nil
      fs:SetFontObject("GameFontNormal")
    end
  end
  fs._font, fs._size, fs._flags, fs._ok = font, size, flags, true
end

local function onEnter(self)
  ns.History.Over()
  local r = self.data
  if not r then return end
  r.hovered = true
  local tip = rawget(_G, "GameTooltip")
  if not tip then return end
  tip:SetOwner(self, "ANCHOR_LEFT")
  if r.kind == "item" and r.link then
    tip:SetHyperlink(r.link)
  elseif r.kind == "currency" and r.id and tip.SetCurrencyByID then
    tip:SetCurrencyByID(r.id)
  elseif r.kind == "money" then
    tip:SetText("Money")
    tip:AddLine(F.MoneyText(r.count), 1, 1, 1)
  else
    tip:SetText(r.name or "?")
  end
  if r.beats and db().upgrade then
    tip:AddLine(r.beats > 0 and ("Item level " .. r.ilvl .. ", you're wearing " .. r.beats) or "You're wearing nothing there", 0.35, 0.9, 0.25)
  end
  local ago = r.past and ns.History.Ago(r.past)
  if ago then tip:AddLine(ago, 0.6, 0.6, 0.6) end
  tip:Show()
end

local function onLeave(self)
  ns.History.Out()
  local r = self.data
  if r then
    r.hovered = false
    r.holdUntil = math.max(r.holdUntil or 0, ns.Now() + 1.5)
  end
  local tip = rawget(_G, "GameTooltip")
  if tip then tip:Hide() end
  F.Update(0)   -- the hold time runs again: the feed plans its next look
end

local function onClick(self)
  local r = self.data
  if not (r and r.kind == "item" and r.link) then return end
  local mod = rawget(_G, "IsModifiedClick")
  local shift = (mod and mod("CHATLINK")) or (rawget(_G, "IsShiftKeyDown") and IsShiftKeyDown())
  if shift then
    local ins = rawget(_G, "ChatEdit_InsertLink")
    if ins then ins(r.link) end
  end
end

-- Soft shadow instead of a hard outline: names and counts.
local function soft(fs)
  fs:SetShadowColor(0, 0, 0, 1)
  fs:SetShadowOffset(1, -1)
end

-- One row's parts, for the right side of the screen (icon left, count at the
-- right edge) or mirrored for the left side. Only called when the side changes.
function F.LayoutRow(b, left)
  b.left = left and true or false
  local near, far = left and "RIGHT" or "LEFT", left and "LEFT" or "RIGHT"
  local s = left and -1 or 1          -- toward the count
  local u1, u2 = left and 1 or 0, left and 0 or 1
  for _, t in ipairs({ b.back, b.wash, b.top, b.bottom, b.glow, b.shine }) do t:SetTexCoord(u1, u2, 0, 1) end
  for _, t in ipairs({ b.icon, b.ilvl, b.arrow, b.count, b.name, b.glow, b.shine }) do t:ClearAllPoints() end
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.icon:SetPoint("CENTER", b, near, (11 + ICON / 2) * s, 0)   -- by its middle: it pops in place
  b.ilvl:SetPoint("BOTTOM" .. far, b.icon, "BOTTOM" .. far, s, 0)
  b.arrow:SetPoint("CENTER", b.icon, "TOP" .. far, -s, -1)
  b.count:SetPoint(far, b, far, -14 * s, 0)
  b.count:SetJustifyH(far)
  -- the name stops where the count starts, whatever the count's size or digits
  b.name:SetPoint(near, b, near, (11 + ICON + 12) * s, 0)
  b.name:SetPoint(far, b.count, near, -8 * s, 0)
  b.name:SetJustifyH(near)
  b.glow:SetPoint("CENTER", b.count, "CENTER", 0, 0)
  b.shine:SetPoint("CENTER", b, near, SHINE_FROM * s, 0)
  if b.run then b.run:SetOffset(SHINE_RUN * s, 0) end
  if b.clash then for _, g in ipairs(b.clash.groups) do g:Stop() end end   -- it was set up for the other side
end

-- The two looks: the icon's frame, and the thin gold lines.
function F.StyleRow(b, look)
  b.look = look
  local bronze = look ~= "clean"
  b.edge:SetTexture(ART .. (bronze and "FrameBronze" or "FrameClean"))
  b.border:SetTexture(ART .. (bronze and "RingBronze" or "RingClean"))
  b.top:SetShown(bronze)
  b.bottom:SetShown(bronze)
end

-- The glint, the star at the end of the name and the epic glow's slow pulse
-- run on the game's own animations: nothing of ours ticks while they play.
local function alphaStep(group, from, to, time, delay)
  local a = group:CreateAnimation("Alpha")
  a:SetFromAlpha(from)
  a:SetToAlpha(to)
  a:SetDuration(time)
  a:SetStartDelay(delay or 0)
  return a
end
local function setDelay(b, wait)
  b.run:SetStartDelay(wait)
  b.shineIn:SetStartDelay(wait)
  b.shineOut:SetStartDelay(wait + SHINE_TIME - 0.25)
end
local function makeEffects(b)
  local g = b.shine:CreateAnimationGroup()
  b.run = g:CreateAnimation("Translation")
  b.run:SetDuration(SHINE_TIME)
  b.shineIn = alphaStep(g, 0, 1, 0.12)
  b.shineOut = alphaStep(g, 1, 0, 0.25, SHINE_TIME - 0.25)
  g:SetScript("OnFinished", function()
    local r = b.data
    if r and (b.passes or 0) > 0 then F.Glint(r, b.passes, 0.6) end
  end)
  b.shineGroup = g
  local st = b.star:CreateAnimationGroup()
  b.starIn = alphaStep(st, 0, 1, 0.1)
  b.starOut = alphaStep(st, 1, 0, STAR_TIME - 0.1, 0.1)
  b.starTurn = st:CreateAnimation("Rotation")
  b.starTurn:SetDegrees(-60)
  b.starTurn:SetDuration(STAR_TIME)
  b.starGroup = st
  local h = b.halo:CreateAnimationGroup()
  h:SetLooping("BOUNCE")
  alphaStep(h, 1, 0.5, 0.9)
  b.haloGroup = h
end

-- One pass of light, from the icon across the name to the count. Epic and
-- better get a star where the name ends, as the light gets there.
function F.Glint(r, passes, wait)
  local b = r.frame
  if not (b and b.shineGroup) then return end
  b.passes = (passes or 1) - 1
  b.shineGroup:Stop()
  setDelay(b, wait or 0.2)
  b.shineGroup:Play()
  b.starGroup:Stop()
  if r.quality >= EPIC then
    local w = ns.Call(b.name.GetStringWidth, b.name)
    w = math.min(type(w) == "number" and w or 120, 220) + 2
    local s = b.left and -1 or 1
    b.star:ClearAllPoints()
    b.star:SetPoint("CENTER", b, b.left and "RIGHT" or "LEFT", (11 + ICON + 12 + w) * s, 6)
    -- the light moves at one speed: when it reaches the end of the name
    local at = (wait or 0.2) + SHINE_TIME * math.min(1, (11 + ICON + 12 + w - SHINE_FROM) / SHINE_RUN)
    b.starIn:SetStartDelay(at)
    b.starTurn:SetStartDelay(at)
    b.starOut:SetStartDelay(at + 0.1)
    b.starGroup:Play()
  end
end

---------------------------------------------------------------------------
-- Legendary: the clash. One light runs to the far end and turns back, a second
-- leaves the icon as it does, they meet in the middle, flash, throw sparks,
-- and are knocked back the way they came. Made the first time a row needs it.
---------------------------------------------------------------------------
local OUT, BACK, APART = 0.7, 0.35, 0.5    -- seconds: across, to the middle, thrown apart
local SPARKS = { { 34, 20 }, { 46, 5 }, { 30, -17 }, { -34, 19 }, { -47, -4 }, { -28, -18 }, { 10, 27 }, { -12, 25 } }

local function part(group, kind, order, time, delay)
  local a = group:CreateAnimation(kind)
  a:SetOrder(order)
  a:SetDuration(time)
  if delay then a:SetStartDelay(delay) end
  return a
end
local function fade(group, order, from, to, time, delay)
  local a = part(group, "Alpha", order, time, delay)
  a:SetFromAlpha(from)
  a:SetToAlpha(to)
end
local function move(group, order, time, smoothing, delay)
  local a = part(group, "Translation", order, time, delay)
  if smoothing then a:SetSmoothing(smoothing) end
  return a
end

local function makeClash(b)
  local c = { groups = {}, sparks = {} }
  local function tex(name, w, h, r, g, bl)
    local t = b.fx:CreateTexture(nil, "OVERLAY")
    t:SetTexture(ART .. name)
    t:SetBlendMode("ADD")
    t:SetSize(w, h)
    t:SetVertexColor(r, g, bl)
    t:SetAlpha(0)
    local a = t:CreateAnimationGroup()
    c.groups[#c.groups + 1] = a
    return t, a
  end
  local g
  -- the first light, gold: out, back to the middle, out again
  c.one, g = tex("Shine", SHINE_W, F.ROW_H, 1, 0.72, 0.30)
  c.out1 = move(g, 1, OUT, nil, 0.2)
  fade(g, 1, 0, 1, 0.12, 0.2)
  c.back1 = move(g, 2, BACK, "IN")
  fade(g, 2, 1, 1, BACK)
  c.apart1 = move(g, 3, APART, "OUT")
  fade(g, 3, 1, 0, APART)
  -- the second, white hot: from the icon to the middle, and back to the icon
  c.two, g = tex("Shine", SHINE_W, F.ROW_H, 1, 0.95, 0.82)
  c.back2 = move(g, 1, BACK, "IN", 0.2 + OUT)
  fade(g, 1, 0, 1, 0.1, 0.2 + OUT)
  c.apart2 = move(g, 2, APART, "OUT")
  fade(g, 2, 1, 0, APART)
  -- where they meet
  local hit = 0.2 + OUT + BACK
  c.burst, g = tex("Burst", 104, 104, 1, 0.80, 0.45)
  fade(g, 1, 0, 1, 0.04, hit - 0.04)
  fade(g, 2, 1, 0, 0.42)
  for i, to in ipairs(SPARKS) do
    local t, sg = tex("Star", 13, 13, 1, 0.70 + 0.03 * i, 0.30)
    fade(sg, 1, 0, 1, 0.03, hit - 0.03)
    c.sparks[i] = { t = t, fly = move(sg, 2, 0.55 + 0.04 * (i % 3), "OUT"), to = to }
    fade(sg, 2, 1, 0, 0.55 + 0.04 * (i % 3))
  end
  c.main = c.groups[1]     -- the longest one: while it plays, the clash is on
  b.clash = c
end

local function stopClash(b)
  if b.clash then for _, g in ipairs(b.clash.groups) do g:Stop() end end
end

function F.Clash(r)
  local b = r.frame
  if not b.clash then
    if b.noClash or not ns.Try("making the legendary shine", makeClash, b) then
      b.noClash = true
      return F.Glint(r, 2)
    end
  end
  local c = b.clash
  stopClash(b)
  local s, near = b.left and -1 or 1, b.left and "RIGHT" or "LEFT"
  local half = SHINE_RUN / 2
  for _, t in ipairs({ c.one, c.two }) do
    t:SetTexCoord(b.left and 1 or 0, b.left and 0 or 1, 0, 1)
    t:ClearAllPoints()
    t:SetPoint("CENTER", b, near, SHINE_FROM * s, 0)
  end
  c.out1:SetOffset(SHINE_RUN * s, 0)
  c.back1:SetOffset(-half * s, 0)
  c.apart1:SetOffset(half * s, 0)
  c.back2:SetOffset(half * s, 0)
  c.apart2:SetOffset(-half * s, 0)
  c.burst:ClearAllPoints()
  c.burst:SetPoint("CENTER", b, near, (SHINE_FROM + half) * s, 0)
  for _, k in ipairs(c.sparks) do
    k.t:ClearAllPoints()
    k.t:SetPoint("CENTER", b, near, (SHINE_FROM + half) * s, 0)
    k.fly:SetOffset(k.to[1] * s, k.to[2])
  end
  for _, g in ipairs(c.groups) do g:Play() end
end

local function shining(b)
  return (b.shineGroup and b.shineGroup:IsPlaying()) or (b.clash and b.clash.main:IsPlaying()) or false
end

local function quiet(b)
  stopClash(b)
  b.passes = 0
  b.halo:SetAlpha(0)
  if not b.shineGroup then return end
  b.shineGroup:Stop()
  b.starGroup:Stop()
  b.haloGroup:Stop()
end

-- Rare and better: glow on the icon while the row is up, and the light (one
-- glint for rare, two for epic, the clash for legendary) the first time and
-- each time the count goes up.
local function dazzle(r, again)
  local b = r.frame
  if not b then return end
  if not db().shine or r.kind ~= "item" or (r.quality or 1) < RARE then
    if b.lit then quiet(b); b.lit = nil end
    return
  end
  local epic = r.quality >= EPIC
  local legendary = (r.quality == LEGENDARY or r.quality == ARTIFACT) and db().legendary ~= "glint"
  local key = legendary and "legendary" or epic and "epic" or "rare"
  if b.lit ~= key then
    if b.lit then quiet(b) end      -- the setting changed: the other kind stops
    b.lit = key
    b.halo:SetAlpha(epic and 0.95 or 0.55)
    if b.haloGroup then
      b.haloGroup:Stop()
      if epic then b.haloGroup:Play() end
    end
    if legendary and b.shineGroup then F.Clash(r) else F.Glint(r, epic and 2 or 1) end
  elseif again and b.shineGroup and not shining(b) then
    if legendary then F.Clash(r) else F.Glint(r, 1) end
  end
end

-- parent: the live feed, or the recent loot view
function F.NewRowFrame(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(F.ROW_W, F.ROW_H)
  b:RegisterForClicks("LeftButtonUp")
  local function tex(layer, name, w, h, sub)
    local t = b:CreateTexture(nil, layer, nil, sub)
    if name then t:SetTexture(ART .. name) end
    if w then t:SetSize(w, h) end
    return t
  end
  b.back = tex("BACKGROUND", "RowBack")
  b.back:SetAllPoints()
  b.wash = tex("BORDER", "RowWash")
  b.wash:SetAllPoints()
  b.top = tex("BORDER", "Hairline", F.ROW_W, 1, 1)
  b.top:SetPoint("TOP", b, "TOP", 0, -1)
  b.bottom = tex("BORDER", "Hairline", F.ROW_W, 1, 1)
  b.bottom:SetPoint("BOTTOM", b, "BOTTOM", 0, 1)
  b.icon = tex("ARTWORK", nil, ICON, ICON)
  b.shade = tex("BORDER", "Halo", FRAME + 28, FRAME + 28, 2)     -- the frame's shadow
  b.shade:SetPoint("CENTER", b.icon, "CENTER")
  b.shade:SetVertexColor(0, 0, 0, 0.6)
  b.halo = tex("BORDER", "Halo", FRAME + 28, FRAME + 28, 3)
  b.halo:SetPoint("CENTER", b.icon, "CENTER")
  b.halo:SetAlpha(0)
  b.edge = tex("OVERLAY", nil, FRAME, FRAME, 1)
  b.edge:SetPoint("CENTER", b.icon, "CENTER")
  b.border = tex("OVERLAY", nil, FRAME, FRAME, 2)                -- quality line inside it
  b.border:SetPoint("CENTER", b.icon, "CENTER")
  b.framed = { b.edge, b.border }
  b.arrow = tex("OVERLAY", "Arrow", 15, 15, 3)
  b.arrow:Hide()
  b.ilvl = b:CreateFontString(nil, "OVERLAY")
  setFontSize(b.ilvl, 10)
  b.count = b:CreateFontString(nil, "OVERLAY")
  setFontSize(b.count, 14, "")
  b.count:SetTextColor(1, 0.88, 0.59)
  soft(b.count)
  b.name = b:CreateFontString(nil, "OVERLAY")
  setFontSize(b.name, 14, "")
  b.name:SetWordWrap(false)
  soft(b.name)
  b.glow = tex("ARTWORK", "Glow", 92, 50)
  b.glow:SetBlendMode("ADD")
  b.glow:SetAlpha(0)
  -- the light lies over the letters, so it has its own frame above them
  b.fx = CreateFrame("Frame", nil, b)
  b.fx:SetAllPoints()
  b.shine = b.fx:CreateTexture(nil, "OVERLAY")
  b.shine:SetTexture(ART .. "Shine")
  b.shine:SetBlendMode("ADD")
  b.shine:SetSize(SHINE_W, F.ROW_H)
  b.shine:SetAlpha(0)
  -- the pop: a flash and a glint over the icon and its frame
  b.flash = b.fx:CreateTexture(nil, "OVERLAY")
  b.flash:SetColorTexture(1, 0.96, 0.85)
  b.glint = b.fx:CreateTexture(nil, "OVERLAY")
  b.glint:SetTexture(ART .. "IconGlint")
  for _, t in ipairs({ b.flash, b.glint }) do
    t:SetBlendMode("ADD")
    t:SetPoint("CENTER", b.icon, "CENTER")
    t:SetSize(FRAME, FRAME)
    t:SetAlpha(0)
    b.framed[#b.framed + 1] = t
  end
  b.star = b.fx:CreateTexture(nil, "OVERLAY")
  b.star:SetTexture(ART .. "Star")
  b.star:SetBlendMode("ADD")
  b.star:SetSize(30, 30)
  b.star:SetAlpha(0)
  if not ns.Try("making the shine", makeEffects, b) then b.shineGroup = nil end
  F.LayoutRow(b, db().flip)
  F.StyleRow(b, db().look)
  b:SetScript("OnEnter", onEnter)
  b:SetScript("OnLeave", onLeave)
  b:SetScript("OnClick", onClick)
  return b
end

-- Quality blue and purple are dark on a dark row: lift them a little.
local function lift(c, k) return c * (1 - k) + k end

local function paint(r)
  local b = r.frame
  local q = r.quality or 1
  local rr, gg, bb = I.QualityColor(q)
  b.icon:SetTexture(r.icon or MONEY_ICON)
  if q >= 2 then
    b.border:SetVertexColor(lift(rr, 0.18), lift(gg, 0.18), lift(bb, 0.18))
    b.wash:SetVertexColor(rr, gg, bb, q == 2 and 0.15 or 0.27)
  else
    b.border:SetVertexColor(0.59, 0.55, 0.49)
    b.wash:SetVertexColor(0, 0, 0, 0)
  end
  b.halo:SetVertexColor(lift(rr, 0.2), lift(gg, 0.2), lift(bb, 0.2))
  b.shine:SetVertexColor(lift(rr, 0.55), lift(gg, 0.55), lift(bb, 0.55))
  if r.kind == "money" then
    b.name:SetText(F.MoneyText(r.count))
    b.name:SetTextColor(1, 1, 1)
    b.count:SetText("")
  else
    local k = q >= RARE and 0.14 or 0
    b.name:SetText(r.name or "?")
    b.name:SetTextColor(lift(rr, k), lift(gg, k), lift(bb, k))
    b.count:SetText(r.count > 1 and ("x" .. r.count) or "")
  end
  -- item level on the icon: gear only
  b.ilvl:SetText((r.kind == "item" and r.ilvl) and tostring(r.ilvl) or "")
  b.arrow:SetShown(r.beats ~= nil and db().upgrade and true or false)
end

F.Paint, F.RowEnter = paint, onEnter

---------------------------------------------------------------------------
-- Adding rows
---------------------------------------------------------------------------
-- The row already showing this thing. One that's on its way out comes back
-- in (GW2 UI's feed does the same), so a batch of crafts or a slow stream of
-- the same drop stays one row with its count going up.
-- Test rows and real loot never share a row, or the count would be wrong and
-- the real one would be missing from recent loot.
local function findRow(key, sample)
  local gone
  for _, r in ipairs(F.rows) do
    if r.key == key and not r.sample == not sample then
      if not r.leaving then return r end
      gone = gone or r
    end
  end
  if gone then
    gone.leaving, gone.leftAt = nil, nil
    gone.born = ns.Now()   -- slides back in
    return gone
  end
end

-- Casting right now (a craft in progress): rows of things you made wait.
function F.Casting()
  local name = ns.Plain(ns.Call(rawget(_G, "UnitCastingInfo"), "player"))
  if name ~= nil then return true end
  local ch = ns.Plain(ns.Call(rawget(_G, "UnitChannelInfo"), "player"))
  return ch ~= nil
end

---------------------------------------------------------------------------
-- The pop: more of something you already have a row for. The icon is pressed
-- in and springs back, a glint crosses it, and the number lands white and big
-- and cools to gold. Half a second, on the feed's own frames, then all still.
---------------------------------------------------------------------------
local PRESS = { { 0, 1 }, { 0.06, 0.86 }, { 0.16, 1.14 }, { 0.27, 0.97 }, { 0.35, 1 } }   -- seconds, size
local function along(keys, t)
  for i = 2, #keys do
    local a, z = keys[i - 1], keys[i]
    if t < z[1] then
      local k = (t - a[1]) / (z[1] - a[1])
      return a[2] + (z[2] - a[2]) * k * k * (3 - 2 * k)
    end
  end
  return 1
end
local function sizeIcon(b, k)
  b.icon:SetSize(ICON * k, ICON * k)
  for _, t in ipairs(b.framed) do t:SetSize(FRAME * k, FRAME * k) end
end
local function settle(b)
  setFontSize(b.count, 14, "")
  setFontSize(b.name, 14, "")
  b.count:SetTextColor(1, 0.88, 0.59)
  b.glow:SetAlpha(0)
  b.glint:SetAlpha(0)
  b.flash:SetAlpha(0)
  sizeIcon(b, 1)
  b.popping = nil
end
local function pop(r, t)
  local b = r.frame
  local text = r.kind == "money" and b.name or b.count
  local p = t / PULSE_TIME
  if not db().pop then      -- just the plain little bump of the number
    if b.popping then settle(b) end
    setFontSize(text, 14 * (1 + 0.35 * math.sin(math.pi * math.min(1, p * 1.4))), "")
    b.glow:SetAlpha(0.8 * (1 - p))
    return
  end
  b.popping = true
  local hit = math.max(0, 1 - math.max(0, t - 0.06) / 0.34)    -- 1 as it lands, 0 when it has cooled
  hit = hit * hit
  setFontSize(text, 14 * (1 + 0.5 * hit), "")
  if text == b.count then text:SetTextColor(1, 0.88 + 0.12 * hit, 0.59 + 0.41 * hit) end
  b.glow:SetAlpha((1 - p) * (1 - p))
  sizeIcon(b, along(PRESS, t))
  b.flash:SetAlpha(0.35 * math.max(0, 1 - math.abs(t - 0.08) / (t < 0.08 and 0.08 or 0.16)))
  local g = math.max(0, math.min(1, (t - 0.06) / 0.36))        -- away from the screen's edge, toward the name
  local u = 0.75 * (b.left and g or 1 - g)
  b.glint:SetTexCoord(u, u + 0.25, 0, 1)
  b.glint:SetAlpha(1)
end
---------------------------------------------------------------------------
-- Something new: a small landing. The row slides in, goes a hair too far and
-- settles back, and the icon comes down into its place. Quieter than the pop:
-- no light, no number, and over in under half a second.
---------------------------------------------------------------------------
local SLIDE, LAND_TIME, LEAN = 0.36, 0.46, 1.15      -- LEAN: how far past its spot (about 3 of 60)
local LAND = { { 0, 1.16 }, { 0.12, 1.16 }, { 0.26, 0.93 }, { 0.37, 1.03 }, { LAND_TIME, 1 } }
local function slideIn(t)
  local p = math.min(1, t / SLIDE) - 1
  return -60 * ((LEAN + 1) * p * p * p + LEAN * p * p)
end
-- the light behind the number: a money row's number is where the name goes
local function placeGlow(r)
  local b = r.frame
  setFontSize(b.name, 14, "")      -- measured at its own size, not in the middle of the last pop
  b.glow:ClearAllPoints()
  if r.kind == "money" then
    local w = ns.Call(b.name.GetStringWidth, b.name)
    b.glow:SetPoint("CENTER", b.name, b.left and "RIGHT" or "LEFT", (type(w) == "number" and w or 60) / 2 * (b.left and -1 or 1), 0)
  else
    b.glow:SetPoint("CENTER", b.count, "CENTER", 0, 0)
  end
end

-- sample: a test row, which never goes into recent loot
local function bump(r, n, sample)
  if not sample then ns.History.Bump(r, n) end
  local now = ns.Now()
  r.count = r.count + n
  r.holdUntil = now + db().hold
  r.pulseAt, r.landing = now, nil     -- the pop takes over
  paint(r)
  placeGlow(r)
  dazzle(r, true)
  F.Wake()
  return r
end

local function push(r, sample)
  local now = ns.Now()
  r.born = now
  r.landing = db().pop or nil
  r.sample = sample or nil
  r.holdUntil = now + db().hold
  r.count = r.count or 1
  r.frame = table.remove(pool) or F.NewRowFrame(F.Live)
  r.frame.data = r
  r.slotY = nil
  paint(r)
  r.frame:SetAlpha(0)
  r.frame:Show()
  dazzle(r)
  F.rows[#F.rows + 1] = r
  if not sample then ns.History.Add(r) end
  if frame then frame:Show() end
  F.Wake()
  F.Update(0)
  return r
end

-- force: the sample rows ignore "lowest quality" without touching the setting
function F.AddItem(id, n, link, q, made, force)
  if not id or (n or 0) <= 0 then return end
  local key = "i:" .. id
  local r = findRow(key, force)
  if r then
    if made then r.made = true end
    return bump(r, n, force)
  end
  local d = I.Describe(id, link)
  if type(q) == "number" and q >= 0 then d.quality = q end
  if not force and (d.quality or 1) < (db().minQuality or 0) then return end
  return push({ key = key, kind = "item", id = id, link = d.link, name = d.name, quality = d.quality,
    icon = d.icon, ilvl = d.ilvl, done = d.done, beats = d.beats, count = n, made = made or nil }, force)
end

function F.AddMoney(copper, sample)
  if (copper or 0) <= 0 or not db().money then return end
  local r = findRow("money", sample)
  if r then return bump(r, copper, sample) end
  return push({ key = "money", kind = "money", quality = 1, icon = MONEY_ICON, count = copper }, sample)
end

function F.AddCurrency(key, id, n, name, icon, q)
  if (n or 0) <= 0 or not db().currency then return end
  local k = "c:" .. tostring(key)
  local r = findRow(k)
  if r then return bump(r, n) end
  return push({ key = k, kind = "currency", id = id, name = name or "Currency", icon = icon,
    quality = tonumber(q) or 1, count = n })
end

-- Item info that arrives late fills in the row (name, icon, item level).
ns.On("GET_ITEM_INFO_RECEIVED", function(id)
  if ns.History.open then ns.History.Refresh() end
  if #F.rows == 0 then return end   -- it fires for every item any addon looks up
  id = tonumber(ns.Plain(id))
  for _, r in ipairs(F.rows) do
    if r.kind == "item" and not r.done and (not id or r.id == id) then
      local d = I.Describe(r.id, r.link)
      r.name, r.icon, r.ilvl, r.done, r.beats = d.name, d.icon or r.icon, d.ilvl, d.done, d.beats
      if d.done and type(d.quality) == "number" then r.quality = d.quality end
      if r.frame then paint(r); dazzle(r) end
    end
  end
end)

---------------------------------------------------------------------------
-- Motion: slide in, glide, pulse, leave one by one
---------------------------------------------------------------------------
local function ease(t) t = math.max(0, math.min(1, t)); return 1 - (1 - t) * (1 - t) end

local function startLeaving(r, now)
  r.leaving = true
  r.leftAt = now
end

local function removeRow(i)
  local r = table.remove(F.rows, i)
  local b = r.frame
  if b then
    quiet(b)
    if r.pulseAt or r.landing then settle(b) end     -- gone in the middle of a pop
    b.lit = nil
    b:Hide()
    b.data = nil
    pool[#pool + 1] = b
    local tip = rawget(_G, "GameTooltip")
    if r.hovered and tip then tip:Hide() end
  end
  r.frame = nil
end

function F.Update(elapsed)
  local now = ns.Now()
  local d = db()
  local busy, wakeAt = false, nil   -- something moving / the next time a waiting row is due
  local function due(t) if t and (not wakeAt or t < wakeAt) then wakeAt = t end end
  -- finished leaving: gone, and the rest glide into place (first, so what
  -- is left is judged as it stands now)
  for i = #F.rows, 1, -1 do
    local r = F.rows[i]
    if r.leaving and now - r.leftAt >= OUT_TIME then removeRow(i) end
  end
  if #F.rows == 0 then F.Sleep(); return end
  -- too many rows: the oldest go now
  local active = 0
  for _, r in ipairs(F.rows) do if not r.leaving then active = active + 1 end end
  for _, r in ipairs(F.rows) do
    if active <= d.maxRows then break end
    if not r.leaving then startLeaving(r, now); active = active - 1 end
  end
  -- one at a time, oldest first, when its time is up and it isn't hovered.
  -- A row of things you made stays while you're still casting (the rest of
  -- the batch is coming), and the rows behind it don't wait for it.
  local anyLeaving = false
  for _, r in ipairs(F.rows) do if r.leaving then anyLeaving = true break end end
  if not anyLeaving then
    local casting
    for _, r in ipairs(F.rows) do
      if not r.leaving then
        local waits = false
        if r.made and now >= (r.holdUntil or 0) then
          if casting == nil then casting = F.Casting() end
          if casting then r.holdUntil = now + 1; waits = true end
        end
        if waits then
          due(r.holdUntil)                     -- look again in a second
        else
          if r.hovered then break end          -- held under the mouse: OnLeave wakes the feed
          if now < (r.holdUntil or 0) then
            due(r.holdUntil)
          elseif now >= nextLeave then
            startLeaving(r, now)
            nextLeave = now + OUT_TIME + LEAVE_GAP
          else
            due(nextLeave)
          end
          break
        end
      end
    end
  end
  -- place every row (a row's points and alpha are only set when they change)
  local up = d.grow ~= "down"
  local left = d.flip and true or false
  local stepY = F.ROW_H + F.GAP
  local k = math.min(1, (elapsed or 0) * 12)
  for i, r in ipairs(F.rows) do
    local b = r.frame
    local target = (i - 1) * stepY
    if r.slotY == nil then r.slotY = target end
    local diff = target - r.slotY
    if diff > 0.25 or diff < -0.25 then r.slotY = r.slotY + diff * k; busy = true else r.slotY = target end
    local x, a = 0, 1
    local tin = (now - r.born) / IN_TIME
    if tin < 1 then x = 60 * (1 - ease(tin)); a = ease(tin); busy = true end
    if r.landing then
      local t = now - r.born
      if t < LAND_TIME and d.pop then x = slideIn(t); sizeIcon(b, along(LAND, t)); busy = true
      else sizeIcon(b, 1); r.landing = nil end
    end
    if r.leaving then
      local t = (now - r.leftAt) / OUT_TIME
      x = 80 * ease(t); a = 1 - ease(t); busy = true
    end
    if b.left ~= left then F.LayoutRow(b, left) end
    if b.look ~= d.look then F.StyleRow(b, d.look) end
    if r.pup ~= up or r.pleft ~= left or r.px ~= x or r.py ~= r.slotY then
      b:ClearAllPoints()
      local ox = left and -x or x   -- rows slide in and out toward the near edge
      if up then
        b:SetPoint(left and "BOTTOMLEFT" or "BOTTOMRIGHT", frame, left and "BOTTOMLEFT" or "BOTTOMRIGHT", ox, r.slotY)
      else
        b:SetPoint(left and "TOPLEFT" or "TOPRIGHT", frame, left and "TOPLEFT" or "TOPRIGHT", ox, -r.slotY)
      end
      r.pup, r.pleft, r.px, r.py = up, left, x, r.slotY
    end
    if r.pa ~= a then b:SetAlpha(a); r.pa = a end
    -- the count went up
    if r.pulseAt then
      if now - r.pulseAt < PULSE_TIME then pop(r, now - r.pulseAt); busy = true
      else settle(b); r.pulseAt = nil end
    end
  end
  if busy then F.Wake(); return end
  -- nothing moves: sleep, and wake when the next waiting row is due
  if wakeAt and not canTime() then return end   -- no timers on this client: keep ticking
  F.Sleep()
  if wakeAt then F.WakeAt(wakeAt, now) end
end

---------------------------------------------------------------------------
-- The frame, its spot, moving it
---------------------------------------------------------------------------
function F.Height() return db().maxRows * (F.ROW_H + F.GAP) - F.GAP end

-- Default spot: bottom right, just above the minimap and its gold tracker when
-- the minimap sits low on the screen; otherwise bottom right above the bars.
function F.DefaultPos()
  local up, scale = UIParent, db().scale or 1
  -- Immersive Map is wider than the game's minimap, which shrinks inside it on a
  -- far zoom: sit above the whole map, not on it.
  local mm = rawget(_G, "ImmersiveMapWindow") or rawget(_G, "Minimap")
  local uw, uh = ns.Call(up.GetWidth, up), ns.Call(up.GetHeight, up)
  if mm and uw and uh and ns.Call(mm.IsShown, mm) then
    local top, right = ns.Call(mm.GetTop, mm), ns.Call(mm.GetRight, mm)
    local ms = ns.Call(mm.GetEffectiveScale, mm) or 1
    local us = ns.Call(up.GetEffectiveScale, up) or 1
    if top and right then
      top, right = top * ms / us, right * ms / us
      if top < uh / 2 then
        return { point = "BOTTOMRIGHT", x = (right - uw) / scale, y = (top + 40) / scale }
      end
    end
  end
  return { point = "BOTTOMRIGHT", x = -40 / scale, y = 260 / scale }
end

function F.CurrentPos()
  local d = db()
  if ns.EditMode and ns.EditMode.active then
    local p = ns.EditMode.LayoutPos()
    if p then return p end
  end
  return d.point or F.DefaultPos()
end

function F.ApplyPosition()
  if not frame then return end
  local p = F.CurrentPos()
  frame:ClearAllPoints()
  frame:SetPoint(p.point, UIParent, p.point, p.x, p.y)
end

function F.SavePosition(point, x, y)
  local p = { point = point, x = x, y = y }
  if ns.EditMode and ns.EditMode.active then
    ns.EditMode.SaveLayoutPos(p)
  else
    db().point = p
  end
end

function F.ResetPosition()
  db().point = nil
  if ns.EditMode and ns.EditMode.active then ns.EditMode.SaveLayoutPos(nil) end
  F.ApplyPosition()
end

-- Size, rows, lock, growth: all of it in one go.
function F.Apply()
  if not frame then return end
  local d = db()
  frame:SetScale(d.scale)
  frame:SetSize(F.ROW_W, F.Height())
  F.ApplyPosition()
  local unlocked = not d.locked
  frame:SetMovable(true)
  frame:EnableMouse(unlocked)
  box:SetShown(unlocked)
  if unlocked then frame:Show() end
  ns.History.Apply()
  for _, r in ipairs(F.rows) do paint(r); dazzle(r) end   -- arrow and shine switched on or off
  F.Update(0)
end

function F.Setup()
  if frame then return end
  frame = CreateFrame("Frame", "ImmersiveLootFeedFrame", UIParent)
  frame.editModeName = "Loot Feed"
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) if not db().locked then self:StartMoving() end end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, _, x, y = self:GetPoint(1)
    if point then F.SavePosition(point, x, y) end
    F.ApplyPosition()
  end)

  ns.History.Setup(frame, setFontSize)       -- under the rows: it notices the mouse where there are none
  F.Live = CreateFrame("Frame", nil, frame)  -- the live rows, hidden while old ones show
  F.Live:SetAllPoints()
  F.Live:SetFrameLevel(frame:GetFrameLevel() + 2)

  -- the labeled box shown while unlocked (/ilf move, or Lock off in settings)
  box = CreateFrame("Frame", nil, frame)
  box:SetAllPoints()
  box.bg = box:CreateTexture(nil, "BACKGROUND")
  box.bg:SetAllPoints()
  box.bg:SetColorTexture(0.1, 0.45, 0.85, 0.25)
  for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
                          { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local t = box:CreateTexture(nil, "BORDER")
    t:SetColorTexture(0.47, 0.75, 1, 0.9)
    t:SetPoint(side[1]); t:SetPoint(side[2])
    if side[1] == "TOPLEFT" and side[2] == "BOTTOMLEFT" or side[1] == "TOPRIGHT" then t:SetWidth(2) else t:SetHeight(2) end
  end
  box.label = box:CreateFontString(nil, "OVERLAY")
  setFontSize(box.label, 13)
  box.label:SetPoint("CENTER")
  box.label:SetText("Loot Feed\n|cffccccccdrag to move, /ilf lock when done|r")
  box:Hide()
  F.Box = box
  F.Frame = frame
  F.Apply()
end

-- Sample rows, to see the feed (also shown while moving it).
function F.Test()
  F.AddItem(2589, 3, nil, nil, nil, true)     -- cloth
  F.AddMoney(12450, true)
  F.AddItem(2866, 1, nil, nil, nil, true)     -- green leggings, so the item level shows
  F.AddItem(1482, 1, nil, nil, nil, true)     -- Shadowfang: rare, one glint
  F.AddItem(2244, 1, nil, nil, nil, true)     -- Krol Blade: epic, two glints and the star
  F.AddItem(19019, 1, nil, nil, nil, true)    -- Thunderfury: legendary, the clash
  F.AddItem(2589, 2, nil, nil, nil, true)     -- the cloth again: its count bumps
  if canTime() then                           -- and three more, like crafting a batch
    for i = 1, 3 do C_Timer.After(1.2 * i, function() F.AddItem(2589, 1, nil, nil, nil, true) end) end
  end
end
