-- A small question near the top of the screen: "Malakor told you their name.
-- Remember them?" One at a time, never in a fight, gone by itself if you
-- don't answer. No means no: the same thing isn't asked again this session.
local _, ns = ...
local A = {}
ns.Popup = A         -- ns.Ask is the safe game call

A.WAIT = 40          -- seconds a question stays up
A.MOST = 5           -- questions waiting at once
local queue, declined = {}, {}
local frame, current, serial = nil, nil, 0
A.queue = queue

local function place()
  local spot = ns.db.askSpot
  frame:ClearAllPoints()
  if type(spot) == "table" and type(spot.x) == "number" and type(spot.y) == "number" then
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", spot.x, spot.y)
  else
    frame:SetPoint("TOP", UIParent, "TOP", 0, -150)
  end
end
local function build()
  frame = CreateFrame("Frame", "ImmersiveNamesQuestion", UIParent, "BackdropTemplate")
  frame:Hide()
  frame:SetSize(390, 104)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    if x and y then ns.db.askSpot = { x = x, y = y } end
    place()
  end)
  if frame.SetBackdrop then
    frame:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
      tile = true, tileSize = 32, edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 } })
  end
  frame.icon = frame:CreateTexture(nil, "ARTWORK")
  frame.icon:SetSize(48, 48)
  frame.icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -16)
  frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  frame.text:SetPoint("TOPLEFT", frame, "TOPLEFT", 78, -16)
  frame.text:SetSize(294, 48)
  frame.text:SetJustifyH("LEFT")
  local function button(x, text, answer)
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    b:SetSize(100, 22)
    b:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", x, 14)
    b:SetText(text)
    b:SetScript("OnClick", function() A.Answer(answer) end)
    return b
  end
  frame.yes = button(78, "Yes", true)
  frame.no = button(186, "No", false)
  A.frame = frame
end

local function nextOne()
  current = nil
  if frame then frame:Hide() end
  if InCombatLockdown() or not ns.active then return end
  while queue[1] do
    local q = table.remove(queue, 1)
    if not q.stale or not q.stale(true) then current = q; break end
  end
  if not current then return end
  if not frame then build() end
  place()
  frame.icon:SetTexture(ns.Glance.Icon())
  frame.text:SetText(current.text)
  frame:Show()
  serial = serial + 1
  local mine = serial
  C_Timer.After(A.WAIT, function() if serial == mine and current then nextOne() end end)
end

-- q: key (what makes it the same question), text, yes(), stale(showing) true when
-- it no longer needs asking, no() when it remembers a No by itself
function A.Add(q)
  if declined[q.key] or (current and current.key == q.key) then return false end
  for _, other in ipairs(queue) do if other.key == q.key then return false end end
  if #queue >= A.MOST then return false end
  queue[#queue + 1] = q
  if not current then nextOne() end
  return true
end
function A.Answer(yes)
  local q = current
  if not q then return end
  if yes then
    if not (q.stale and q.stale()) then ns.Try("answering", q.yes) end
  elseif q.no then ns.Try("answering", q.no)
  elseif not q.test then
    declined[q.key] = true
  end
  nextOne()
end
-- A fight starts: the question steps aside and comes back after.
function A.Fight()
  if not current then return end
  table.insert(queue, 1, current)
  current = nil
  frame:Hide()
end
function A.Resume() if not current then nextOne() end end
function A.Clear()
  for i = #queue, 1, -1 do queue[i] = nil end
  current = nil
  if frame then frame:Hide() end
end
function A.Current() return current end
function A.Test()
  A.Add({ key = "test", test = true, text = "This is where questions show up. Drag it where you want it.", yes = function() end })
end
