-- Recent loot: rest the mouse on the feed's spot, it lights up, and the wheel
-- scrolls back through the last lines the feed showed.
local _, ns = ...
local H = {}
ns.History = H
local I = ns.Item

local ART = "Interface\\AddOns\\" .. ns.NAME .. "\\Art\\"
local REST, LINGER = 0.25, 0.8    -- mouse resting before it lights up / gone before it closes
H.STEPS = { 0, 20, 50, 100, 200 }   -- the amounts the setting offers
local NOTCH = 2                   -- lines per notch of the wheel; Shift: a whole page

H.lines = {}        -- oldest first
H.armed = false     -- lit up, the wheel is ours
H.open = false      -- showing old lines instead of the live rows
H.offset = 0        -- how many newer lines are scrolled past
H.slots = {}        -- [1] is the bottom row (the newest of what's shown)
local area, view, token = nil, nil, 0

local function db() return ns.db or ns.DEFAULTS end
local function keep() return db().history or 0 end

---------------------------------------------------------------------------
-- The lines, kept per character so a /reload doesn't lose them
---------------------------------------------------------------------------
function H.Load()
  local d = db()
  if type(d.recent) ~= "table" then d.recent = {} end
  local name = ns.Call(rawget(_G, "UnitName"), "player")
  local realm = ns.Call(rawget(_G, "GetRealmName"))
  if type(name) ~= "string" then return end     -- not saved, still works this session
  local key = name .. "-" .. tostring(realm or "")
  if type(d.recent[key]) ~= "table" then d.recent[key] = {} end
  H.lines = d.recent[key]
  for i = #H.lines, 1, -1 do                    -- a line from a bad save goes
    local e = H.lines[i]
    if type(e) ~= "table" or type(e.kind) ~= "string" or type(e.count) ~= "number" then table.remove(H.lines, i) end
  end
  H.Trim()
end

function H.Trim()
  while #H.lines > keep() do table.remove(H.lines, 1) end
end

-- A new row in the feed is a new line; a row's count going up is the same line.
function H.Add(r)
  if keep() <= 0 then return end
  local e = { kind = r.kind, id = ns.Plain(r.id), link = ns.Plain(r.link), name = ns.Plain(r.name),
    icon = ns.Plain(r.icon), quality = ns.Plain(r.quality), count = r.count, t = time() }
  r.line = e
  H.lines[#H.lines + 1] = e
  if H.open and H.offset > 0 then H.offset = H.offset + 1 end   -- what you're reading stays put
  H.Trim()
  H.Refresh()
  H.Arm()
end

function H.Bump(r, n)
  local e = r.line
  if not e then return end
  e.count, e.t = e.count + n, time()
  H.Refresh()
end

function H.Clear()
  for i = #H.lines, 1, -1 do H.lines[i] = nil end
  for _, r in ipairs(ns.Feed.rows) do r.line = nil end
  H.Close()
  H.Arm()
end

function H.Ago(t)
  local s = type(t) == "number" and time() - t
  if not s or s < 0 then return nil end
  if s < 60 then return "just now" end
  if s < 3600 then return math.floor(s / 60) .. " min ago" end
  if s < 86400 then return math.floor(s / 3600) .. " h ago" end
  return math.floor(s / 86400) .. " d ago"
end

---------------------------------------------------------------------------
-- Showing them. Newest at the bottom and older above, like chat, so
-- scrolling up goes back in time whichever way the feed grows.
---------------------------------------------------------------------------
function H.Refresh()
  if not H.open then return end
  local F, d = ns.Feed, db()
  local n, rows = #H.lines, d.maxRows
  H.offset = math.max(0, math.min(H.offset, n - rows))
  for i = 1, math.max(rows, #H.slots) do
    local e = i <= rows and H.lines[n - H.offset - (i - 1)] or nil
    local b = H.slots[i]
    if e then
      if not b then
        b = F.NewRowFrame(view)
        b:SetPoint("BOTTOM", view, "BOTTOM", 0, (i - 1) * (F.ROW_H + F.GAP))
        H.slots[i] = b
      end
      local r = { frame = b, past = e.t, kind = e.kind, id = e.id, link = e.link, name = e.name, icon = e.icon,
        quality = e.quality, count = e.count }
      if e.kind == "item" and e.id then         -- fresh from the game: name, level, and the arrow against what's worn now
        local it = I.Describe(e.id, e.link)
        r.ilvl, r.beats = it.ilvl, it.beats
        if it.done then r.name, r.icon, r.quality = it.name, it.icon or e.icon, it.quality or e.quality end
      end
      if b.left ~= (d.flip and true or false) then F.LayoutRow(b, d.flip) end
      if b.look ~= d.look then F.StyleRow(b, d.look) end
      b.data = r
      F.Paint(r)
      b.halo:SetAlpha((d.shine and e.kind == "item" and (r.quality or 1) >= 3) and 0.55 or 0)
      b:Show()
    elseif b then
      b:Hide()
      b.data = nil
    end
  end
  -- the thumb on the far edge: where you are in the list
  local tall = F.Height()
  view.thumb:SetShown(n > rows)
  if n > rows then
    local size = math.max(16, tall * rows / n)
    view.thumb:SetSize(2, size)
    view.thumb:ClearAllPoints()
    local side = d.flip and "BOTTOMLEFT" or "BOTTOMRIGHT"
    view.thumb:SetPoint(side, view, side, d.flip and -5 or 5, (tall - size) * H.offset / (n - rows))
  end
  H.Hint()
  -- another line may be under the mouse now: its tooltip, not the old one's
  local tip = rawget(_G, "GameTooltip")
  local on = tip and tip:IsShown() and tip:GetOwner()
  for _, b in ipairs(H.slots) do
    if b == on then
      if b.data then F.RowEnter(b) else tip:Hide() end
      break
    end
  end
end

function H.Hint()
  local n, rows = #H.lines, db().maxRows
  if H.open then
    local first = H.offset + 1
    area.hint:SetText("Recent loot " .. first .. " to " .. math.min(n, H.offset + rows) .. " of " .. n)
  else
    area.hint:SetText("Scroll up for recent loot")
  end
end

function H.Close()
  if not H.open then return end
  H.open, H.offset = false, 0
  view:Hide()
  ns.Feed.Live:Show()
  H.Hint()
end

function H.Scroll(delta)
  if not H.armed or #H.lines == 0 then return end
  if not H.open then
    if delta <= 0 then return end
    H.open, H.offset = true, 0
    ns.Feed.Live:Hide()       -- the live rows carry on underneath
    view:Show()
  elseif delta < 0 and H.offset == 0 then
    return H.Close()          -- down past the newest: back to the live feed
  else
    local shift = rawget(_G, "IsShiftKeyDown")
    local by = shift and shift() and db().maxRows or NOTCH
    H.offset = math.max(0, H.offset + (delta > 0 and by or -by))
  end
  H.Refresh()
end

---------------------------------------------------------------------------
-- The mouse. The spot never takes clicks, only notices the mouse, and takes
-- the wheel only while it's lit: passing over it does nothing.
---------------------------------------------------------------------------
local function over() return area:IsMouseOver() and true or false end

local function light(on)
  if H.armed == on then return end
  H.armed = on
  area:EnableMouseWheel(on)
  area.lit:SetShown(on)
  if on then H.Hint() else H.Close() end
end

-- One planned look at a time: is the mouse still here (or still gone)?
function H.Check(wait)
  token = token + 1
  local mine = token
  C_Timer.After(wait, function()
    if mine == token then light(H.usable and over() or false) end
  end)
end
function H.Over() if H.usable then H.Check(H.armed and LINGER or REST) end end
function H.Out() if H.armed or H.usable then H.Check(LINGER) end end

-- Only there when it has something to show and the feed isn't being moved.
function H.Arm()
  if not area then return end
  local use = keep() > 0 and #H.lines > 0 and db().locked and true or false
  if use == H.usable then return end
  H.usable = use
  area:SetMouseMotionEnabled(use)
  if use then
    if over() then H.Check(REST) end
  else
    light(false)
  end
end

function H.Apply()
  if not area then return end
  H.Trim()
  local d = db()
  local bronze = d.look ~= "clean"
  area.top:SetShown(bronze)
  area.bottom:SetShown(bronze)
  for _, t in ipairs({ area.back, area.top, area.bottom }) do t:SetTexCoord(d.flip and 1 or 0, d.flip and 0 or 1, 0, 1) end
  area.hint:ClearAllPoints()
  -- outside the rows, on the side with room: above, or below for a feed that hangs from the top
  if d.grow == "down" then area.hint:SetPoint("TOP", area, "BOTTOM", 0, -4) else area.hint:SetPoint("BOTTOM", area, "TOP", 0, 4) end
  H.Arm()
  H.Refresh()
end

function H.Setup(frame, fontSize)
  if area then return end
  area = CreateFrame("Frame", nil, frame)
  area:SetAllPoints()
  H.Area = area
  area:SetScript("OnEnter", H.Over)
  area:SetScript("OnLeave", H.Out)
  area:SetScript("OnMouseWheel", function(_, delta) H.Scroll(delta) end)
  -- setting those scripts switches the mouse on: clicks off for good, the
  -- wheel until it lights up, noticing the mouse until there's a line
  area:EnableMouse(false)
  area:EnableMouseWheel(false)
  H.usable = false

  local lit = CreateFrame("Frame", nil, area)
  lit:SetAllPoints()
  area.lit = lit
  area.back = lit:CreateTexture(nil, "BACKGROUND")
  area.back:SetAllPoints()
  area.back:SetTexture(ART .. "RowBack")
  area.back:SetVertexColor(1, 1, 1, 0.75)
  for name, side in pairs({ top = "TOP", bottom = "BOTTOM" }) do
    local t = lit:CreateTexture(nil, "BORDER")
    t:SetTexture(ART .. "Hairline")
    t:SetSize(ns.Feed.ROW_W, 1)
    t:SetPoint(side, lit, side, 0, 0)
    area[name] = t
  end
  area.hint = lit:CreateFontString(nil, "OVERLAY")
  fontSize(area.hint, 11, "")
  area.hint:SetShadowColor(0, 0, 0, 1)
  area.hint:SetShadowOffset(1, -1)
  area.hint:SetTextColor(0.84, 0.72, 0.45)
  lit:Hide()

  view = CreateFrame("Frame", nil, frame)
  view:SetAllPoints()
  view.thumb = view:CreateTexture(nil, "OVERLAY")
  view.thumb:SetColorTexture(0.84, 0.70, 0.41, 0.9)
  view:Hide()
  H.View = view
  -- under the live rows, so a row under the mouse gets its tooltip first
  local level = frame:GetFrameLevel()
  area:SetFrameLevel(level + 1)
  view:SetFrameLevel(level + 3)
end

-- your name is certain by now
ns.On("PLAYER_LOGIN", function() H.Load(); H.Arm() end)
