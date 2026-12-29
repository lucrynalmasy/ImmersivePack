-- Settings page: Esc > Options > AddOns > ImmersiveLootFeed (or /ilf).
local _, ns = ...
local O = {}
ns.Options = O

local panel, category
local syncers = {}

local QUALITY = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }

local function db() return ns.db end
local function changed() ns.Feed.Apply(); O.Sync() end

local function label(parent, x, y, text, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
  fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  fs:SetText(text)
  return fs
end

-- "< value >" row
local function stepper(parent, y, text, show, step)
  label(parent, 20, y, text)
  local val = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  val:SetPoint("TOPLEFT", parent, "TOPLEFT", 260, y)
  val:SetWidth(90)
  val:SetJustifyH("CENTER")
  local function btn(dx, sym, dir)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(24, 20)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", dx, y + 3)
    b:SetText(sym)
    b:SetScript("OnClick", function() step(dir); changed() end)
    return b
  end
  btn(232, "<", -1)
  btn(352, ">", 1)
  syncers[#syncers + 1] = function() val:SetText(show()) end
  return val
end

local function check(parent, y, text, get, set)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y + 5)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fs:SetPoint("LEFT", cb, "RIGHT", 4, 1)
  fs:SetText(text)
  cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false); changed() end)
  syncers[#syncers + 1] = function() cb:SetChecked(get() and true or false) end
  return cb
end

local function button(parent, x, y, w, text, fn)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  b:SetText(text)
  b:SetScript("OnClick", fn)
  return b
end

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-- Setting changes, kept apart from the widgets so they can be tested.
O.Step = {
  quality = function(dir) local d = db(); d.minQuality = clamp(d.minQuality + dir, 0, 5) end,
  rows = function(dir) local d = db(); d.maxRows = clamp(d.maxRows + dir, 1, 12) end,
  hold = function(dir) local d = db(); d.hold = clamp(d.hold + dir, 1, 30) end,
  size = function(dir) local d = db(); d.scale = clamp(math.floor(d.scale * 20 + 0.5 + dir) / 20, 0.5, 2) end,
  grow = function() local d = db(); d.grow = (d.grow == "up") and "down" or "up" end,
  look = function() local d = db(); d.look = (d.look == "clean") and "bronze" or "clean" end,
  history = function(dir)               -- the next amount up or down, from wherever it is
    local d, steps = db(), ns.History.STEPS
    if dir > 0 then
      for _, n in ipairs(steps) do if n > d.history then d.history = n; return end end
    else
      for i = #steps, 1, -1 do if steps[i] < d.history then d.history = steps[i]; return end end
    end
  end,
  legendary = function() local d = db(); d.legendary = (d.legendary == "glint") and "clash" or "glint" end,
}

function O.Sync()
  for _, f in ipairs(syncers) do f() end
end

function O.Build()
  if panel then return end
  panel = CreateFrame("Frame")
  panel.name = "ImmersiveLootFeed"
  label(panel, 16, -16, "ImmersiveLootFeed", "GameFontNormalLarge")
  label(panel, 16, -40, "Loot, money and currency at the bottom right. Version " .. ns.VERSION, "GameFontHighlightSmall")

  local y = -72
  stepper(panel, y, "Look", function() return db().look == "clean" and "Clean" or "Bronze" end, O.Step.look)
  y = y - 28
  stepper(panel, y, "Lowest quality to show", function() return QUALITY[db().minQuality] or "?" end, O.Step.quality)
  y = y - 28
  stepper(panel, y, "Max rows", function() return tostring(db().maxRows) end, O.Step.rows)
  y = y - 28
  stepper(panel, y, "Hold time", function() return db().hold .. " s" end, O.Step.hold)
  y = y - 28
  stepper(panel, y, "Recent loot to scroll back", function() return db().history > 0 and db().history .. " lines" or "Off" end, O.Step.history)
  y = y - 28
  stepper(panel, y, "Size", function() return math.floor(db().scale * 100 + 0.5) .. "%" end, O.Step.size)
  y = y - 28
  stepper(panel, y, "Grow", function() return db().grow == "down" and "Down" or "Up" end, O.Step.grow)
  y = y - 28
  check(panel, y, "Flip for the left side of the screen", function() return db().flip end, function(v) db().flip = v; ns.Feed.Apply() end)
  y = y - 36
  check(panel, y, "Shine on rare and better", function() return db().shine end, function(v) db().shine = v end)
  y = y - 28
  stepper(panel, y, "Legendary shine", function() return db().legendary == "glint" and "Two passes" or "Clash" end, O.Step.legendary)
  y = y - 28
  check(panel, y, "Small motion when loot lands or stacks up", function() return db().pop end, function(v) db().pop = v end)
  y = y - 28
  check(panel, y, "Green arrow on a higher item level than you're wearing", function() return db().upgrade end, function(v) db().upgrade = v end)
  y = y - 28
  check(panel, y, "Show money", function() return db().money end, function(v) db().money = v end)
  y = y - 28
  check(panel, y, "Hide money from vendor sales", function() return db().hideVendor end, function(v) db().hideVendor = v end)
  y = y - 28
  check(panel, y, "Show currency", function() return db().currency end, function(v) db().currency = v end)
  y = y - 28
  check(panel, y, "Lock position (untick to drag the feed)", function() return db().locked end,
    function(v) db().locked = v end)
  y = y - 40
  button(panel, 20, y, 130, "Reset position", function() ns.Feed.ResetPosition(); changed() end)
  button(panel, 160, y, 130, "Show test rows", function() ns.Feed.Test() end)
  local em = button(panel, 300, y, 130, "Open Edit Mode", function()
    if ns.EditMode then ns.EditMode.Open() end
  end)
  syncers[#syncers + 1] = function() em:SetShown(ns.EditMode and ns.EditMode.active or false) end
  y = y - 34
  local hint = label(panel, 20, y, "", "GameFontHighlightSmall")
  hint:SetWidth(560)
  hint:SetJustifyH("LEFT")
  syncers[#syncers + 1] = function()
    if ns.EditMode and ns.EditMode.active then
      hint:SetText("The feed is in Edit Mode too: drag it there, and each Edit Mode layout keeps its own spot.")
    else
      hint:SetText("No Edit Mode on this client: untick Lock (or /ilf move) and drag the box.")
    end
  end

  panel:SetScript("OnShow", O.Sync)
  O.Sync()

  local S = rawget(_G, "Settings")
  if S and S.RegisterCanvasLayoutCategory and S.RegisterAddOnCategory then
    ns.Try("registering the settings page", function()
      category = S.RegisterCanvasLayoutCategory(panel, panel.name)
      S.RegisterAddOnCategory(category)
    end)
  elseif rawget(_G, "InterfaceOptions_AddCategory") then
    ns.Try("registering the settings page", InterfaceOptions_AddCategory, panel)
  end
end

function O.Open()
  local S = rawget(_G, "Settings")
  if category and S and S.OpenToCategory then
    local id = category.GetID and category:GetID() or category.ID
    return ns.Try("opening the settings", S.OpenToCategory, id) and true or false
  end
  local f = rawget(_G, "InterfaceOptionsFrame_OpenToCategory")
  if f and panel then ns.Try("opening the settings", f, panel); ns.Try("opening the settings", f, panel); return true end
  return false
end
