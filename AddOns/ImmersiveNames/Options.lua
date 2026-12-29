-- Settings: Esc > Options > AddOns > ImmersiveNames, or /inames. A short main
-- page with one page each for meeting people, names, strangers and who you've met.
local _, ns = ...
local O = {}
ns.Options = O

local page, people, icons, category
local pages = {}
O.pages = pages
O.checks = {}
local syncers = {}
local ROWS = 12
O.offset = 0

local function db() return ns.db end
local function label(parent, x, y, text, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
  fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  fs:SetText(text)
  return fs
end
local function button(parent, x, y, w, text, fn)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  b:SetText(text)
  b:SetScript("OnClick", fn)
  return b
end
-- usable: greyed out and not clickable while this says no; the setting is kept
local function check(parent, y, text, key, after, x, usable)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 16, y + 5)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fs:SetPoint("LEFT", cb, "RIGHT", 4, 1)
  fs:SetText(text)
  cb:SetScript("OnClick", function(self) O.Set(key, self:GetChecked() and true or false, after) end)
  syncers[#syncers + 1] = function()
    cb:SetChecked(db()[key])
    if not usable then return end
    local on = usable() and true or false
    cb:SetEnabled(on)
    if on then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(0.5, 0.5, 0.5) end
  end
  O.checks[key] = { box = cb, text = fs }
end
local function stepper(parent, y, text, show, step, usable)
  local name = label(parent, 20, y, text)
  local val = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  val:SetPoint("TOPLEFT", parent, "TOPLEFT", 200, y)
  val:SetWidth(130)
  val:SetJustifyH("CENTER")
  local less = button(parent, 172, y + 4, 24, "<", function() step(-1); ns.Changed() end)
  local more = button(parent, 334, y + 4, 24, ">", function() step(1); ns.Changed() end)
  syncers[#syncers + 1] = function()
    val:SetText(show())
    if not usable then return end
    local on = usable() and true or false
    less:SetEnabled(on); more:SetEnabled(on)
    if on then name:SetTextColor(1, 1, 1); val:SetTextColor(1, 0.82, 0)
    else name:SetTextColor(0.5, 0.5, 0.5); val:SetTextColor(0.5, 0.5, 0.5) end
  end
  return val
end

function O.Set(key, value, after)
  db()[key] = value
  if after then after() end
  ns.Changed()
end
local function around(i, dir, n) return (i - 1 + dir) % n + 1 end
local function turn(key, list, dir)
  for i, v in ipairs(list) do
    if v == db()[key] then db()[key] = list[around(i, dir, #list)]; return end
  end
end
O.Step = {
  size = function(dir) db().size = math.max(10, math.min(40, db().size + dir * 2)) end,
  diaryTimes = function(dir) db().diaryTimes = math.max(1, math.min(20, db().diaryTimes + dir)) end,
  -- "2 under met", "Same as met", 10, 12 ... 40
  strangerSize = function(dir)
    local size = db().strangerSize
    if size < 10 then
      if dir > 0 then size = size < 0 and 0 or 10 else size = -2 end
    else
      size = math.min(40, size + dir * 2)
      if size < 10 then size = 0 end
    end
    db().strangerSize = size
  end,
  font = function(dir) db().font = around(db().font, dir, #ns.FONTS) end,
  color = function(dir) turn("color", ns.COLORS, dir) end,
  glance = function(dir) turn("glance", ns.GLANCES, dir) end,
  targetIcon = function(dir)
    -- from where you dragged it, the first click just puts it back
    if next(db().targetSpot) then db().targetSpot = {} else turn("targetIcon", ns.TARGET_ICONS, dir) end
  end,
  targetSize = function(dir) db().targetSize = math.max(50, math.min(250, db().targetSize + dir * 10)) end,
}
local GLANCE_NAMES = { icon = "Name and icon", only = "Icon only", hide = "No name", game = "Name" }
local TARGET_NAMES = { portrait = "On the portrait", name = "By the name", off = "Off" }
local COLOR_NAMES = { gold = "Gold", class = "Class color", white = "White" }

function O.Sync()
  if not page then return end
  for _, f in ipairs(syncers) do f() end
end

local function newPage(name, title, about)
  local p = CreateFrame("Frame")
  p.name = name
  label(p, 16, -16, title, "GameFontNormalLarge")
  local fs = label(p, 16, -40, about, "GameFontHighlightSmall")
  fs:SetWidth(580)
  fs:SetJustifyH("LEFT")
  p:SetScript("OnShow", O.Sync)
  pages[#pages + 1] = p
  return p
end

local function buildMain()
  page = newPage("ImmersiveNames", "ImmersiveNames", "You don't know anyone's name until you've met them. Version " .. ns.VERSION)
  check(page, -76, "On", "enabled", ns.Update)
  check(page, -104, "Show the health bar while someone is hurt", "hurtBars")
  check(page, -132, "Nameplates on friendly NPCs", "npcPlates", ns.Update)
  button(page, 20, -172, 150, "Fix game settings", function() ns.Fix() end)
  local more = label(page, 20, -216, "More on the pages under this one: how you meet people, how their names look, the icon on strangers, and everyone you've met.", "GameFontHighlightSmall")
  more:SetWidth(560)
  more:SetJustifyH("LEFT")
end

local function buildMeeting()
  local p = newPage("Meeting people", "Meeting people", "You can always right-click someone and pick Meet, or type /meet.")
  local y = -76
  label(p, 16, y, "By listening", "GameFontNormal"); y = y - 26
  check(p, y, "Learn a name when they say it: \"I'm Malakor\"", "hear"); y = y - 28
  check(p, y, "Listen in group chat too", "hearGroup"); y = y - 28
  check(p, y, "Ask me first before remembering them", "askFirst"); y = y - 28
  check(p, y, "Friends introduce friends: \"This is my friend Kira\" (asks you)", "friendIntros"); y = y - 28
  check(p, y, "Names they go by: \"Call me Red\" (asks you)", "rpNames"); y = y - 34
  button(p, 20, y, 200, "Show me the question box", function() ns.Popup.Test() end)
  label(p, 232, y - 4, "Drag it where you want it.", "GameFontHighlightSmall"); y = y - 44
  label(p, 16, y, "Already count as met", "GameFontNormal"); y = y - 26
  check(p, y, "Group members", "group"); y = y - 28
  check(p, y, "Guildmates", "guild"); y = y - 28
  check(p, y, "Friends", "friends"); y = y - 44
  label(p, 16, y, "By running into them", "GameFontNormal"); y = y - 26
  check(p, y, "Social Diary: Ask about people you keep running into", "diary", nil, nil, ns.Diary.Here); y = y - 28
  O.diaryTimes = stepper(p, y, "How many times", function() return tostring(db().diaryTimes) end, O.Step.diaryTimes, ns.Diary.Here)
end

local function buildNames()
  local p = newPage("How names look", "How names look", "Over the heads of people you've met.")
  local y = -76
  stepper(p, y, "Size", function() return tostring(db().size) end, O.Step.size); y = y - 28
  stepper(p, y, "Color", function() return COLOR_NAMES[db().color] end, O.Step.color); y = y - 28
  stepper(p, y, "Font", function() return ns.FONTS[db().font][1] end, O.Step.font); y = y - 44
  local sample = label(p, 20, y, "")
  syncers[#syncers + 1] = function()
    ns.Plates.SetFont(sample)
    local c = db().color
    if c == "white" then sample:SetTextColor(1, 1, 1) elseif c == "class" then sample:SetTextColor(0.78, 0.61, 0.43)
    else sample:SetTextColor(1, 0.82, 0) end
    sample:SetText(db().surname and "Tamsin Thornwell" or "Tamsin")
  end
  y = y - 60
  check(p, y, "Last names", "surname"); y = y - 28
  check(p, y, "Guild under the name", "guildLine"); y = y - 28
  check(p, y, "Show their whole nameplate instead of just the name", "metBars")
end

-- Pick the icon that marks a stranger
local COLS = 4
local function buildIcons()
  icons = newPage("Strangers", "Strangers", "What you see when you mouse over or target someone you haven't met. Click an icon to use it.")
  stepper(icons, -72, "Looking at a stranger", function() return GLANCE_NAMES[db().glance] end, O.Step.glance)
  stepper(icons, -98, "Size over their head", function()
    return db().strangerSize > 0 and tostring(db().strangerSize) or db().strangerSize < 0 and "2 under met" or "Same as met"
  end, O.Step.strangerSize)
  stepper(icons, -124, "On the target frame", function()
    if db().targetIcon ~= "off" and next(db().targetSpot) then return "Where you put it" end
    return TARGET_NAMES[db().targetIcon]
  end, O.Step.targetIcon)
  label(icons, 372, -124, "Shift-drag moves it, Shift-right-click resets.", "GameFontHighlightSmall")
  stepper(icons, -150, "Its size there", function() return db().targetSize .. "%" end, O.Step.targetSize)
  check(icons, -176, "Hide a stranger's guild in the tooltip", "hideGuild")
  local function trp() return ns.Tooltip.trpHooked end
  check(icons, -176, "TRP 3: Hide strangers' profiles", "trp3", nil, 330, trp)
  check(icons, -202, "TRP 3: Keep Currently and OOC notes", "trpNotes", nil, 330, trp)
  O.icons = {}
  for i, icon in ipairs(ns.ICONS) do
    local x, y = 24 + ((i - 1) % COLS) * 142, -232 - math.floor((i - 1) / COLS) * 112
    local b = CreateFrame("Button", nil, icons)
    b:SetSize(132, 108)
    b:SetPoint("TOPLEFT", icons, "TOPLEFT", x, y)
    b.back = b:CreateTexture(nil, "BACKGROUND")
    b.back:SetAllPoints(b)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetSize(64, 64)
    b.tex:SetPoint("TOP", b, "TOP", 0, -8)
    b.tex:SetTexture(ns.Glance.Icon(icon[1]))
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("BOTTOM", b, "BOTTOM", 0, 10)
    b.text:SetText(icon[2])
    local function shade(over)
      if db().icon == icon[1] then b.back:SetColorTexture(1, 0.82, 0, 0.28)
      else b.back:SetColorTexture(1, 1, 1, over and 0.12 or 0.04) end
    end
    b:SetScript("OnEnter", function() shade(true) end)
    b:SetScript("OnLeave", function() shade(false) end)
    b:SetScript("OnClick", function() O.Set("icon", icon[1]) end)
    syncers[#syncers + 1] = function() shade(false) end
    O.icons[icon[1]] = b
  end
end

function O.Describe(r)
  local parts = { ns.People.HOW[r.how] or "met" }
  if r.how == "friend" and r.by then parts[1] = "introduced by " .. r.by end
  if r.how == "diary" and r.times then parts[1] = parts[1] .. (r.times == 1 and " once" or " " .. r.times .. " times")
  elseif r.where then parts[#parts + 1] = r.where end
  if r.at then parts[#parts + 1] = date("%b %d", r.at) end
  return table.concat(parts, ", ")
end
local function buildPeople()
  people = newPage("People you've met", "People you've met", "On this character. To give someone a nickname, target them and type /meet and the nickname.")
  local rows = {}
  for i = 1, ROWS do
    local y = -66 - (i - 1) * 28
    local row = { name = label(people, 20, y, "", "GameFontNormal"), how = label(people, 230, y, "", "GameFontHighlightSmall") }
    row.name:SetWidth(200); row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)
    row.how:SetWidth(270); row.how:SetJustifyH("LEFT"); row.how:SetWordWrap(false)
    row.forget = button(people, 510, y + 5, 80, "Forget", function() if row.guid then ns.People.Forget(row.guid) end end)
    rows[i] = row
  end
  O.rows = rows
  local foot = -66 - ROWS * 28 - 6
  local back = button(people, 20, foot, 80, "Newer", function() O.offset = O.offset - ROWS; O.Sync() end)
  local more = button(people, 106, foot, 80, "Older", function() O.offset = O.offset + ROWS; O.Sync() end)
  local count = label(people, 200, foot - 4, "", "GameFontHighlightSmall")
  syncers[#syncers + 1] = function()
    local list = ns.People.List()
    O.offset = math.max(0, math.min(O.offset, math.floor(math.max(0, #list - 1) / ROWS) * ROWS))
    for i, row in ipairs(rows) do
      local item = list[O.offset + i]
      row.guid = item and item.guid
      row.name:SetText(item and (item.r.nick and (item.r.nick .. " (" .. item.r.name .. ")") or item.r.name) or "")
      row.how:SetText(item and O.Describe(item.r) or "")
      row.forget:SetShown(item ~= nil)
    end
    back:SetEnabled(O.offset > 0)
    more:SetEnabled(O.offset + ROWS < #list)
    count:SetText(#list == 0 and "Nobody yet. Go say hello." or (#list .. " met"))
  end
end

function O.Build()
  if page then return end
  buildMain()
  buildMeeting()
  buildNames()
  buildIcons()
  buildPeople()
  O.Sync()
  local S = rawget(_G, "Settings")
  if S and S.RegisterCanvasLayoutCategory and S.RegisterAddOnCategory then
    ns.Try("the settings page", function()
      category = S.RegisterCanvasLayoutCategory(page, page.name)
      if S.RegisterCanvasLayoutSubcategory then 
        for i = 2, #pages do S.RegisterCanvasLayoutSubcategory(category, pages[i], pages[i].name) end
      end
      S.RegisterAddOnCategory(category)
    end)
  end
end
function O.Open()
  local S = rawget(_G, "Settings")
  if not (category and S and S.OpenToCategory) or InCombatLockdown() then return false end
  return (ns.Try("opening the settings", S.OpenToCategory, category.GetID and category:GetID() or category.ID))
end
