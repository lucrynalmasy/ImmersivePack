-- The level up note: a small popup (or a chat line, or both). Held until combat ends; a second ding while one is
-- waiting or showing joins the same popup instead of stacking.
local _, ns = ...
local P = {}
ns.Popup = P

local pending, printed = {}, {}
local frame, scheduled, token = nil, false, 0
local W = 340

local function build()
  frame = CreateFrame("Frame", "OneForAllTalentGuidePopup", UIParent)
  frame:SetFrameStrata("DIALOG")
  frame:SetPoint("TOP", UIParent, "TOP", 0, -170)
  frame:SetSize(W, 60)
  frame:EnableMouse(true)
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(frame)
  bg:SetColorTexture(0.06, 0.05, 0.035, 0.92)
  for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" } }) do
    local t = frame:CreateTexture(nil, "BORDER")
    t:SetPoint(e[1], frame, e[1], 0, 0); t:SetPoint(e[2], frame, e[2], 0, 0); t:SetHeight(1)
    t:SetColorTexture(0.85, 0.65, 0.2, 0.9)
  end
  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -10)
  title:SetText("Talent Guide")
  frame.title = title
  local body = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  body:SetWidth(W - 24)
  body:SetJustifyH("LEFT")
  frame.body = body
  frame:SetScript("OnMouseUp", function() P.Hide() end)
  frame:SetScript("OnUpdate", function(self, elapsed)
    if not self.fading then return end
    local a = self:GetAlpha() - elapsed
    if a <= 0 then P.Hide() else self:SetAlpha(a) end
  end)
  frame:Hide()
end

-- The lines for the dings waiting: "Level 24: Improved Revenge, rank 2".
function P.Lines(state)
  local lines = {}
  local n, u = #pending, state.unspent
  table.sort(pending)
  for k = 1, n do
    local step = state.result.queue[u - n + k]
    if u - n + k >= 1 then
      if step then
        lines[#lines + 1] = string.format("Level %d: %s, rank %d", pending[k], ns.Core.Name(state, step.node), step.rank)
      else
        lines[#lines + 1] = string.format("Level %d: the plan has no more points", pending[k])
      end
    end
  end
  return lines
end

local function showNow()
  scheduled = false
  if #pending == 0 then return end
  if InCombatLockdown and InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED calls TryShow again
  local state = ns.Core.State()
  if not state then wipe(pending); wipe(printed); return end
  local lines = P.Lines(state)
  if #lines == 0 then wipe(pending); wipe(printed); return end
  local off = ns.Core.OffText(state)
  if ns.db.chat then
    for i, l in ipairs(lines) do
      if not printed[l] then printed[l] = true; ns.Print(l) end
    end
  end
  if ns.db.popup then
    if not frame then build() end
    local text = table.concat(lines, "\n")
    if off then text = text .. "\n|cffff5a4a" .. off .. "|r" end
    frame.body:SetText(text)
    frame:SetHeight(40 + (frame.body:GetStringHeight() or (14 * #lines)))
    frame.fading = false
    frame:SetAlpha(1)
    frame:Show()
    token = token + 1
    local mine = token
    if C_Timer and C_Timer.After then
      C_Timer.After(8, function() if mine == token and frame:IsShown() then frame.fading = true end end)
    end
  else
    wipe(pending); wipe(printed)
  end
end

function P.TryShow()
  if #pending == 0 or scheduled then return end
  if InCombatLockdown and InCombatLockdown() then return end
  scheduled = true
  -- a moment after the ding, so the game has added the point
  if C_Timer and C_Timer.After then C_Timer.After(1, showNow) else showNow() end
end

function P.Ding(level)
  if type(level) ~= "number" or level < 10 then return end
  pending[#pending + 1] = level
  P.TryShow()
end

function P.Hide()
  wipe(pending); wipe(printed)
  token = token + 1
  if frame then frame.fading = false; frame:Hide() end
end

function P.Pending() return pending end
function P.Frame() return frame end
