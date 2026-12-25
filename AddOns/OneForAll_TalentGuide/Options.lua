-- Settings page under Options > AddOns > OneForAll - Talent Guide. No slash command.
local _, ns = ...
local O = {}
ns.Options = O

local panel, status
local checks = {}
local rows = {}
O.rows = rows
local win, box, msg

local function check(parent, y, label, get, set)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fs:SetPoint("LEFT", cb, "RIGHT", 4, 1)
  fs:SetText(label)
  cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false); O.Sync(); ns.Core.Queue(0.05) end)
  cb.get = get
  checks[#checks + 1] = cb
  return cb
end

local function header(parent, y, text)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
  fs:SetText(text)
end

function O.Sync()
  for _, cb in ipairs(checks) do cb:SetChecked(cb.get() and true or false) end
  local plans = (ns.char and ns.char.plans) or {}
  for i, row in ipairs(rows) do
    local p = plans[i]
    row.plan = p
    row.cb:SetShown(p ~= nil)
    row.fs:SetShown(p ~= nil)
    row.del:SetShown(p ~= nil)
    if p then
      row.fs:SetText(string.format("%s (%d points)", p.name, #p.steps))
      row.cb:SetChecked(ns.char.follow == ns.Paste.BASE + p.id)
    end
  end
end

-- The paste window: a big box for the guide's talent order, and Add.
local function buildWindow()
  win = CreateFrame("Frame", "OneForAllTalentGuidePaste", UIParent)
  win:SetFrameStrata("FULLSCREEN_DIALOG")  -- over the settings window
  win:SetSize(480, 360)
  win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  win:EnableMouse(true)
  win:SetMovable(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", function(self) self:StartMoving() end)
  win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  local bg = win:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(win)
  bg:SetColorTexture(0.06, 0.05, 0.035, 0.95)
  local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -12)
  title:SetText("Paste a guide")
  local hint = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  hint:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -38)
  hint:SetWidth(450)
  hint:SetJustifyH("LEFT")
  hint:SetText("Copy the talent order from the guide's page (level by level, starting at 10), click in the box, press Ctrl+V, then Add.")
  local field = win:CreateTexture(nil, "BORDER")
  field:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -72)
  field:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, 78)
  field:SetColorTexture(0, 0, 0, 0.55)
  local sf = CreateFrame("ScrollFrame", "OneForAllTalentGuidePasteScroll", win, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", win, "TOPLEFT", 16, -76)
  sf:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -34, 82)
  box = CreateFrame("EditBox", nil, sf)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetFontObject(ChatFontNormal or GameFontHighlight)
  box:SetWidth(420)
  box:SetMaxLetters(0)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  sf:SetScrollChild(box)
  -- the box is only as tall as its text, so a click anywhere in the field counts
  sf:EnableMouse(true)
  sf:SetScript("OnMouseDown", function() box:SetFocus() end)
  msg = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  msg:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 14, 44)
  msg:SetWidth(450)
  msg:SetJustifyH("LEFT")
  local add = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
  add:SetSize(110, 24)
  add:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 14, 12)
  add:SetText("Add plan")
  add:SetScript("OnClick", function() O.Add() end)
  O.addButton, O.pasteBox, O.pasteMsg = add, box, msg
  local close = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
  close:SetSize(90, 24)
  close:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -14, 12)
  close:SetText("Close")
  close:SetScript("OnClick", function() win:Hide() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "OneForAllTalentGuidePaste") end
  win:Hide()
end

function O.OpenPaste()
  if not win then buildWindow() end
  msg:SetText("")
  win:Show()
  box:SetFocus()
end

-- Reads the box and adds the plan; what happened goes under the box.
function O.Add()
  if not box then return end
  local ok, done, text = pcall(ns.Paste.Add, box:GetText())
  if not ok then
    ns.Print("error while reading the pasted list: " .. tostring(done))
    done, text = false, "Something went wrong reading that. The error is in chat."
  end
  msg:SetText((done and "|cff6aff6a" or "|cffff5a4a") .. text .. "|r")
  if done then box:SetText(""); box:ClearFocus() end
  O.Sync()
end

function O.Build()
  if panel then return end
  panel = CreateFrame("Frame")
  panel.name = "OneForAll - Talent Guide"
  local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
  title:SetText("OneForAll - Talent Guide")
  local db = ns.db
  local function opt(key) return function() return db[key] end, function(v) db[key] = v end end

  header(panel, -50, "Glow")
  check(panel, -70, "On the game's talent window", opt("gameGlow"))
  check(panel, -96, "In OneForAll's Talent Trees tab", opt("tabGlow"))
  check(panel, -122, "Say so in chat when a point is off plan", opt("offPlanChat"))

  header(panel, -160, "When you level up (held until combat ends)")
  check(panel, -180, "Small popup", opt("popup"))
  check(panel, -206, "Chat line", opt("chat"))

  header(panel, -244, "Plan to follow")
  local function follow(v) return function() return ns.char.follow == v end, function() ns.char.follow = v end end
  check(panel, -264, "The one OneForAll's Talent Trees tab has open", follow("auto"))
  check(panel, -290, "OneForAll Preset 1", follow(1))
  check(panel, -316, "OneForAll Preset 2", follow(2))

  header(panel, -352, "Plans pasted from a guide")
  local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  open:SetSize(150, 22)
  open:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -374)
  open:SetText("Paste a guide...")
  open:SetScript("OnClick", function() O.OpenPaste() end)
  O.openButton = open
  for i = 1, ns.Paste.MAX do
    local y = -406 - (i - 1) * 26
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, y)
    local fs = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    local del = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    del:SetSize(64, 20)
    del:SetPoint("TOPLEFT", panel, "TOPLEFT", 360, y - 3)
    del:SetText("Delete")
    local row = { cb = cb, fs = fs, del = del }
    rows[i] = row
    cb:SetScript("OnClick", function()
      if row.plan then ns.char.follow = ns.Paste.BASE + row.plan.id end
      O.Sync(); ns.Core.Queue(0.05)
    end)
    del:SetScript("OnClick", function()
      if row.plan then ns.Paste.Remove(row.plan.id) end
      O.Sync(); ns.Core.Queue(0.05)
    end)
  end

  status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  status:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -496)
  status:SetWidth(560)
  status:SetJustifyH("LEFT")

  panel:SetScript("OnShow", function() O.Sync(); ns.Core.Refresh() end)
  O.Sync()

  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    pcall(function()
      local cat = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
      Settings.RegisterAddOnCategory(cat)
    end)
  elseif InterfaceOptions_AddCategory then
    pcall(InterfaceOptions_AddCategory, panel)
  end
end

function O.Update(state)
  if not status then return end
  if not state then
    status:SetText("No plan for this class yet. Make a preset in OneForAll's Talent Trees tab, or paste a guide there or here.")
    return
  end
  local nxt = state.nextList[1]
  local line = string.format("Following %s. Unspent points: %d.", ns.Core.PresetName(state.preset), state.unspent)
  if nxt then line = line .. " Next: " .. ns.Core.Name(state, nxt.node) .. ", rank " .. nxt.rank .. "." end
  status:SetText(line)
end
