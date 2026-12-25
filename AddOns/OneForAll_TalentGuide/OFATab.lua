-- OneForAll's Talent Trees tab. OneForAll isn't changed: we find its window (OneForAllFrame), hook the tab's
-- refresh from outside, and lay our glow over its talent buttons (each keeps its node in button.node.id).
-- The tab shows the planner's working copy, so that's the plan the glow follows here. With a plan pasted from a guide
-- it shows what to click next until the whole plan is in the planner, then what the character gets next.
local _, ns = ...
local T = {}
ns.OFATab = T

local group = ns.Glow.NewGroup()
local panel, ticker, misses = nil, nil, 0

local function findPanel()
  local f = rawget(_G, "OneForAllFrame")
  if not f then return nil end
  for _, c in ipairs({ f:GetChildren() }) do
    if type(c.RefreshTalentPlanner) == "function" then return c end
  end
end

local function collect(frame, out, depth)
  if depth > 6 then return out end
  for _, c in ipairs({ frame:GetChildren() }) do
    local n = c.node
    if type(n) == "table" and n.id and c:IsShown() then out[n.id] = c end
    collect(c, out, depth + 1)
  end
  return out
end

-- "Paste a guide" in the tab's own menu, in the free spot under "Export build". OneForAll's entries aren't touched:
-- we find "Import build" and "Export build" by their text, copy how they look, and put ours one step further down.
local ICON = "Interface\\Icons\\INV_Misc_Note_01"
local pasteBtn, tries = nil, 0

local function plain(s)
  if type(s) ~= "string" then return "" end
  return (s:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", ""):lower())
end

-- every text we care about: { ["import build"] = { fontstring, ... }, ["export build"] = { ... }, footer = fontstring }
local function findTexts(frame, out, depth)
  for _, r in ipairs({ frame:GetRegions() }) do
    if r.GetObjectType and r:GetObjectType() == "FontString" then
      local t = plain(r:GetText())
      if t == "import build" or t == "export build" then out[t] = out[t] or {}; table.insert(out[t], r)
      elseif t:find("^made by") then out.footer = out.footer or r end
    end
  end
  if depth < 8 then
    for _, c in ipairs({ frame:GetChildren() }) do findTexts(c, out, depth + 1) end
  end
  return out
end

-- The menu's two entries: showing, one straight above the other. A window title with the same words doesn't fit that.
local function findMenu()
  local all = findTexts(OneForAllFrame, {}, 0)
  for _, ex in ipairs(all["export build"] or {}) do
    local x, _, y = ex:GetLeft(), ex:GetCenter()
    for _, im in ipairs(all["import build"] or {}) do
      local ix, _, iy = im:GetLeft(), im:GetCenter()
      if x and y and ix and iy and ex:IsVisible() and im:IsVisible() and math.abs(ix - x) < 2 and iy > y then
        return { ["export build"] = ex, ["import build"] = im, footer = all.footer }
      end
    end
  end
end

-- the menu entry's icon: the small square picture just left of its text
local function iconOf(fs)
  local x, y = fs:GetLeft(), select(2, fs:GetCenter())
  local best
  for _, r in ipairs({ fs:GetParent():GetRegions() }) do
    if r.GetObjectType and r:GetObjectType() == "Texture" and r:GetTexture() then
      local w, h = r:GetSize()
      local _, cy = r:GetCenter()
      if cy and w >= 8 and w <= 48 and math.abs(w - h) < 2 and math.abs(cy - y) < h / 2 and r:GetRight() <= x + 2
        and (not best or r:GetRight() > best:GetRight()) then best = r end
    end
  end
  return best
end

-- How far under "Export build" ours goes: the menu's own step, or a bit less so it stays clear of "made by" below.
local function step(texts, half)
  local _, iy = texts["import build"]:GetCenter()
  local _, ey = texts["export build"]:GetCenter()
  if not iy or not ey or iy <= ey then return nil end
  local d = iy - ey
  if texts.footer and texts.footer:IsVisible() and texts.footer:GetTop() then
    local floor = texts.footer:GetTop() * texts.footer:GetEffectiveScale() / texts["export build"]:GetEffectiveScale()
    if floor < ey then d = math.max(half * 2 + 1, math.min(d, ey - half - floor - 2)) end
  end
  return d
end

local function placeButton()
  if ns.partOff.tabButton or not panel or not panel:IsVisible() then return end
  local b = pasteBtn
  if not b then
    local texts = findMenu()
    if not texts then
      tries = tries + 1
      if tries >= 3 then
        ns.TurnOffPart("tabButton", "Couldn't find OneForAll's Import and Export entries, so there's no \"Paste a guide\" button there. It's still in Options > AddOns > OneForAll - Talent Guide.")
      end
      return
    end
    local ex = texts["export build"]
    -- a child of the Export entry, so it shows, hides and scales with it
    b = CreateFrame("Button", nil, ex:GetParent())
    b.texts = texts
    b.fs = b:CreateFontString(nil, "OVERLAY")
    local font, size, flags = ex:GetFont()
    if not (font and b.fs:SetFont(font, size, flags)) then b.fs:SetFontObject(GameFontHighlight) end
    b.rgb = { ex:GetTextColor() }
    if not b.rgb[1] then b.rgb = { 1, 1, 1 } end
    b.fs:SetTextColor(b.rgb[1], b.rgb[2], b.rgb[3])
    b.fs:SetShadowColor(ex:GetShadowColor())
    b.fs:SetShadowOffset(ex:GetShadowOffset())
    b.src = iconOf(ex)
    local inline = (ex:GetText() or ""):match("|T[^:|]+(.-|t%s*)")
    b.fs:SetText((inline and ("|T" .. ICON .. inline) or "") .. "Paste a guide")
    if b.src then
      b.icon = b:CreateTexture(nil, "ARTWORK")
      b.icon:SetTexture(ICON)
      b.icon:SetTexCoord(b.src:GetTexCoord())
    end
    b:SetScript("OnClick", function() ns.Options.OpenPaste() end)
    b:SetScript("OnEnter", function(self)
      self.fs:SetTextColor(1, 0.82, 0.2)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText("Paste a guide")
      GameTooltip:AddLine("Paste a talent order from a website and the Talent Guide follows it. For the character you're on.", 1, 1, 1, true)
      GameTooltip:AddLine("Switch or delete plans in Options > AddOns > OneForAll - Talent Guide.", 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
      self.fs:SetTextColor(self.rgb[1], self.rgb[2], self.rgb[3])
      GameTooltip:Hide()
    end)
    pasteBtn = b
    T.pasteButton = b
  end
  local ex, src = b.texts["export build"], b.src
  local w, h = 0, ex:GetStringHeight() or 12
  if src then w, h = src:GetSize() end
  local d = step(b.texts, h / 2)
  if not d or (b.d and math.abs(b.d - d) < 0.5) then return end
  b.d = d
  b.fs:ClearAllPoints()
  b.fs:SetPoint("LEFT", ex, "LEFT", 0, -d)
  if src then
    b.icon:SetSize(w, h)
    b.icon:ClearAllPoints()
    b.icon:SetPoint("CENTER", src, "CENTER", 0, -d)
  end
  local left = src and (ex:GetLeft() - src:GetLeft()) or 0
  b:ClearAllPoints()
  b:SetPoint("LEFT", ex, "LEFT", -left, -d)
  b:SetSize(left + (b.fs:GetStringWidth() or 90) + 6, h + 2)
end

-- One quiet line at the bottom of the tab, level with "made by Smoergi": what to click, or what's wrong.
local hint
local function setHint(text, bad, byNode)
  local footer = pasteBtn and pasteBtn.texts.footer
  if not text or not footer or not footer:GetLeft() then
    if hint then hint:Hide() end
    return
  end
  if not hint then
    hint = CreateFrame("Frame", nil, panel)
    hint:SetSize(1, 1)
    hint:SetPoint("CENTER", panel, "CENTER", 0, 0)
    hint.fs = hint:CreateFontString(nil, "OVERLAY")
    local font, size, flags = footer:GetFont()
    if not (font and hint.fs:SetFont(font, size, flags)) then hint.fs:SetFontObject(GameFontHighlightSmall) end
    hint.fs:SetWordWrap(false)
    T.hint = hint
  end
  -- starts under the first talent column, wherever the window's size puts that
  local left
  for _, b in pairs(byNode) do
    local x = b:GetLeft()
    if x then x = x * b:GetEffectiveScale(); if not left or x < left then left = x end end
  end
  if not left then hint:Hide(); return end
  local dx = (left - footer:GetLeft() * footer:GetEffectiveScale()) / hint:GetEffectiveScale()
  hint.fs:ClearAllPoints()
  hint.fs:SetPoint("LEFT", footer, "LEFT", dx, 0)
  if bad then hint.fs:SetTextColor(1, 0.35, 0.3) else hint.fs:SetTextColor(1, 0.82, 0.2) end
  hint.fs:SetText(text)
  hint:Show()
end

local function hintText(state, f)
  local off = f.result.off[1]
  if off then
    return (off.choice and "Wrong side picked on " or "Too many points in ") .. ns.Live.NodeName(state.configID, off.node, off.entry)
      .. ". Right click it.", true
  end
  if f.outOfOrder then return "Point " .. f.outOfOrder .. " is out of order for this guide.", true end
  if f.all then return "All " .. f.total .. " points are in. Click Save preset." end
  return string.format("Next: %s (%d of %d)", ns.Core.Name(state, f.nextList[1].node), f.done + 1, f.total)
end

function T.TryHook()
  if panel then return true end
  panel = findPanel()
  if not panel then return false end
  hooksecurefunc(panel, "RefreshTalentPlanner", function() ns.Core.Queue(0.05) end)
  panel:HookScript("OnShow", function() ns.Core.Queue(0.05) end)
  panel:HookScript("OnHide", function() group:Clear() end)
  return true
end

-- OneForAll builds its window the first time it's opened, so look for it now and then until it's there.
function T.Start()
  if T.TryHook() or ticker or not (C_Timer and C_Timer.NewTicker) then return end
  ticker = C_Timer.NewTicker(2, function()
    if T.TryHook() then ticker:Cancel(); ticker = nil; ns.Core.Queue(0.05) end
  end)
end

function T.Apply(state)
  -- the button is an extra: if it breaks, only it goes, and it says so
  local ok, err = pcall(placeButton)
  if not ok then ns.TurnOffPart("tabButton", "The \"Paste a guide\" button in OneForAll's tab hit an error and is off: " .. tostring(err):sub(1, 160)) end
  setHint(nil)
  if not state or not ns.db.tabGlow or ns.partOff.tabGlow or not panel or not panel:IsShown() then group:Clear(); return end
  local byNode = collect(panel, {}, 0)
  if not next(byNode) then
    -- the tab is open but none of its buttons carry a node any more: OneForAll changed it
    misses = misses + 1
    if misses >= 2 then
      ns.TurnOffPart("tabGlow", "OneForAll's Talent Trees tab changed in an update, so the glow there is off. The game's talent window still works.")
    end
    group:Clear()
    return
  end
  misses = 0
  -- only for the character's own class
  local mine = false
  for id in pairs(byNode) do if state.nodeSet[id] then mine = true; break end end
  if not mine then group:Clear(); return end
  local wc, err = ns.Source.WorkingCopy(state.classID)
  if err then ns.TurnOff(err); return end
  -- following a plan pasted from a guide: what to click to fill it in here, else the same glow as the game's window
  if state.preset.pasted then
    local saved = {}
    for _, p in ipairs(state.presets) do if not p.pasted then saved[#saved + 1] = p end end
    local f = ns.Plan.Fill(state.preset, wc, saved)
    if f then local text, bad = hintText(state, f); setHint(text, bad, byNode) end
    group:Apply(ns.Glow.Map((f and not f.all) and f or state, byNode))
    return
  end
  if not wc or wc.points == 0 then group:Clear(); return end
  -- remember which saved preset the tab has open, so the game window follows it too
  for _, p in ipairs(state.presets) do
    if ns.Plan.Same(wc, p) then
      if ns.char.tabPick ~= p.index then ns.char.tabPick = p.index; ns.Core.Queue(0.05) end
      break
    end
  end
  group:Apply(ns.Glow.Map(ns.Core.StateFor(state, wc), byNode))
end

function T.Clear() group:Clear() end
