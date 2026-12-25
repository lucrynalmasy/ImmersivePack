-- ImmersiveQuest: NPC greetings and the choice list.
-- New in ImmersiveQuest (not part of StoryQuest). Written from scratch.
local _, PKG = ...
local Debug = PKG.Debug

local Dialogue = {}
PKG.Dialogue = Dialogue

local ICON_PATH = "Interface/AddOns/ImmersiveQuest/textures/icons/"
Dialogue.ICON_PATH = ICON_PATH
Dialogue.MAX_KEYS = 9

-- Gossip option icons (file IDs and old type names) to our own icons.
local ICON_BY_FILEID = {
    [132050] = "banker",
    [132051] = "battle",
    [132052] = "binder",
    [132053] = "gossip",
    [132054] = "gossip",
    [132055] = "tabard", -- petition (guild charter)
    [132056] = "tabard",
    [132057] = "flight",
    [132058] = "trainer",
    [132059] = "trainer", -- unlearn
    [132060] = "vendor",
}
local ICON_BY_TYPE = {
    banker = "banker",
    battlemaster = "battle",
    binder = "binder",
    gossip = "gossip",
    healer = "gossip",
    petition = "tabard",
    tabard = "tabard",
    taxi = "flight",
    trainer = "trainer",
    unlearn = "trainer",
    vendor = "vendor",
}
-- texture names like "Interface\GossipFrame\VendorGossipIcon"
local ICON_BY_NAME = {
    { "banker", "banker" },
    { "battlemaster", "battle" },
    { "binder", "binder" },
    { "petition", "tabard" },
    { "tabard", "tabard" },
    { "taxi", "flight" },
    { "trainer", "trainer" },
    { "unlearn", "trainer" },
    { "vendor", "vendor" },
}

function Dialogue.IconForGossip(icon, optType)
    if type(icon) == "number" and ICON_BY_FILEID[icon] then
        return ICON_BY_FILEID[icon]
    end
    if type(icon) == "string" then
        local low = icon:lower()
        for _, pair in ipairs(ICON_BY_NAME) do
            if low:find(pair[1], 1, true) then
                return pair[2]
            end
        end
    end
    if type(optType) == "string" and ICON_BY_TYPE[optType:lower()] then
        return ICON_BY_TYPE[optType:lower()]
    end
    return "gossip"
end

-- Innkeepers: their "make this inn your home" option uses the binder icon,
-- but players think of it as the innkeeper, so it gets the mug.
function Dialogue.FixInnkeeper(choices)
    for _, c in ipairs(choices) do
        if c.kind == "option" and c.icon == "binder" then
            c.icon = "innkeeper"
        end
    end
end

local function questIcon(q, active)
    if active then
        return q.isComplete and "quest_ready" or "quest_progress"
    end
    if q.isTrivial then
        return "quest_low"
    end
    if q.repeatable or (q.frequency and q.frequency ~= 0) then
        return "quest_repeat"
    end
    return "quest_available"
end

-- Order: ready to turn in, available, in progress, then the NPC's own options.
local ORDER = { quest_ready = 1, available = 2, quest_progress = 3, option = 4, goodbye = 5 }
local function rank(c)
    if c.kind == "active" then
        return c.icon == "quest_ready" and ORDER.quest_ready or ORDER.quest_progress
    elseif c.kind == "available" then
        return ORDER.available
    elseif c.kind == "goodbye" then
        return ORDER.goodbye
    end
    return ORDER.option
end

function Dialogue.Sort(choices)
    for i, c in ipairs(choices) do
        c._pos = i
    end
    table.sort(choices, function(a, b)
        local ra, rb = rank(a), rank(b)
        if ra ~= rb then
            return ra < rb
        end
        return a._pos < b._pos
    end)
    for _, c in ipairs(choices) do
        c._pos = nil
    end
    return choices
end

-- Read what the NPC offers right now. source = "GOSSIP" or "GREETING".
-- Returns greeting text and a sorted list of choices.
-- Returns nil, nil, true if Forever hides any of it (see PKG.Hidden): then the
-- caller leaves this NPC to Blizzard's frame.
function Dialogue.Gather(source)
    local choices = {}
    local text = ""
    local hidden = false
    local function ok(...)
        for k = 1, select("#", ...) do
            if PKG.Hidden((select(k, ...))) then
                hidden = true
            end
        end
        return not hidden
    end

    if source == "GREETING" then
        text = GetGreetingText and GetGreetingText() or ""
        ok(text)
        for i = 1, (GetNumActiveQuests and GetNumActiveQuests() or 0) do
            local title, isComplete = GetActiveTitle(i)
            ok(title)
            local q = { title = title, isComplete = isComplete }
            if isComplete == nil and IsActiveQuestComplete then
                q.isComplete = IsActiveQuestComplete(i)
            end
            choices[#choices + 1] = { kind = "active", title = title, icon = questIcon(q, true), index = i }
        end
        for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests() or 0) do
            local title = GetAvailableTitle(i)
            ok(title)
            local q = {
                isTrivial = IsAvailableQuestTrivial and IsAvailableQuestTrivial(i),
                repeatable = GetAvailableQuestInfo and select(3, GetAvailableQuestInfo(i)),
            }
            choices[#choices + 1] = { kind = "available", title = title, icon = questIcon(q, false), index = i }
        end
    elseif C_GossipInfo and C_GossipInfo.GetOptions then
        text = C_GossipInfo.GetText() or ""
        ok(text)
        for i, q in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
            ok(q.title)
            choices[#choices + 1] = { kind = "active", title = q.title, icon = questIcon(q, true), questID = q.questID, index = i }
        end
        for i, q in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
            ok(q.title)
            choices[#choices + 1] = { kind = "available", title = q.title, icon = questIcon(q, false), questID = q.questID, index = i }
        end
        local opts = C_GossipInfo.GetOptions() or {}
        table.sort(opts, function(a, b) return (a.orderIndex or 0) < (b.orderIndex or 0) end)
        for i, o in ipairs(opts) do
            if not ok(o.name, o.icon, o.type) then
                break
            end
            choices[#choices + 1] = {
                kind = "option", title = o.name, icon = Dialogue.IconForGossip(o.icon, o.type),
                optionID = o.gossipOptionID, orderIndex = o.orderIndex, index = i,
            }
        end
    else
        -- old gossip API: flat lists
        text = GetGossipText and GetGossipText() or ""
        ok(text)
        local a = { GetGossipActiveQuests() }
        local n = GetNumGossipActiveQuests and GetNumGossipActiveQuests() or 0
        local step = n > 0 and math.floor(#a / n) or 0
        for i = 1, n do
            local base = (i - 1) * step
            local q = { title = a[base + 1], isComplete = a[base + 4] }
            ok(q.title)
            choices[#choices + 1] = { kind = "active", title = q.title, icon = questIcon(q, true), index = i }
        end
        local v = { GetGossipAvailableQuests() }
        n = GetNumGossipAvailableQuests and GetNumGossipAvailableQuests() or 0
        step = n > 0 and math.floor(#v / n) or 0
        for i = 1, n do
            local base = (i - 1) * step
            ok(v[base + 1])
            local q = { title = v[base + 1], isTrivial = v[base + 3], frequency = v[base + 4], repeatable = v[base + 5] }
            choices[#choices + 1] = { kind = "available", title = q.title, icon = questIcon(q, false), index = i }
        end
        local o = { GetGossipOptions() }
        for i = 1, math.floor(#o / 2) do
            local name, typ = o[i * 2 - 1], o[i * 2]
            if not ok(name, typ) then
                break
            end
            choices[#choices + 1] = { kind = "option", title = name, icon = Dialogue.IconForGossip(nil, typ), index = i }
        end
    end

    if hidden then
        return nil, nil, true
    end
    Dialogue.FixInnkeeper(choices)
    Dialogue.Sort(choices)
    choices[#choices + 1] = { kind = "goodbye", title = GOODBYE or "Goodbye", icon = "goodbye" }
    return text, choices
end

-- Act on a choice. Returns true if something was done.
function Dialogue.Pick(source, c)
    if not c then
        return false
    end
    Debug("pick", source, c.kind, c.title)
    if c.kind == "goodbye" then
        if source == "GREETING" then
            CloseQuest()
        elseif C_GossipInfo and C_GossipInfo.CloseGossip then
            C_GossipInfo.CloseGossip()
        else
            CloseGossip()
        end
        return true
    end
    if source == "GREETING" then
        if c.kind == "active" then
            SelectActiveQuest(c.index)
        elseif c.kind == "available" then
            SelectAvailableQuest(c.index)
        end
        return true
    end
    if C_GossipInfo and C_GossipInfo.SelectOption then
        if c.kind == "active" then
            C_GossipInfo.SelectActiveQuest(c.questID)
        elseif c.kind == "available" then
            C_GossipInfo.SelectAvailableQuest(c.questID)
        elseif c.optionID then
            C_GossipInfo.SelectOption(c.optionID)
        elseif C_GossipInfo.SelectOptionByIndex then
            C_GossipInfo.SelectOptionByIndex(c.orderIndex or c.index)
        end
    else
        if c.kind == "active" then
            SelectGossipActiveQuest(c.index)
        elseif c.kind == "available" then
            SelectGossipAvailableQuest(c.index)
        else
            SelectGossipOption(c.index)
        end
    end
    return true
end

-- Hide Blizzard's own frame while ours is up. It has to stay shown (it owns the
-- events and the close logic), so it goes see-through and its buttons stop
-- taking clicks, so a click on an empty part of the screen can't pick an option.
local muted = {}
local function muteTree(f)
    if f.IsMouseEnabled and f:IsMouseEnabled() then
        muted[#muted + 1] = f
        f:EnableMouse(false)
    end
    for _, kid in ipairs({ f:GetChildren() }) do
        muteTree(kid)
    end
end
function Dialogue.MuteBlizz(frame)
    -- In combat we can't stop its buttons taking clicks, so leave it alone
    -- entirely (we don't take over in combat anyway).
    if not frame or InCombatLockdown() then
        return
    end
    frame:SetAlpha(0)
    muteTree(frame)
end
function Dialogue.UnmuteBlizz(frame)
    if frame then
        frame:SetAlpha(1)
    end
    if InCombatLockdown() then
        return
    end
    for i = #muted, 1, -1 do
        muted[i]:EnableMouse(true)
        muted[i] = nil
    end
end

----------------------------------------------------------------------------
-- The choice list UI
----------------------------------------------------------------------------
local PAD = 8
-- Room for the list: from its top (100 below the window's top) down to just above the
-- greeting line at the bottom.
Dialogue.LIST_SPACE = 264
-- One column, centered between the two models. Long lists scroll with the mouse wheel.
Dialogue.LIST_WIDTH = 420
local ROW_HEIGHTS = { 34, 28 }
-- How to lay out n choices: row height, rows on screen, and whether it scrolls.
function Dialogue.Layout(n, space)
    space = space or Dialogue.LIST_SPACE
    local fit
    for _, rowH in ipairs(ROW_HEIGHTS) do
        -- 1.4.33 (LUCRYN): never more than 9 rows on screen, so every row you see has a
        -- number key; at a small "Choice Text Size" the box shrinks instead of growing
        fit = math.min(math.floor((space - PAD * 2) / rowH), Dialogue.MAX_KEYS)
        if n <= fit then
            return { cols = 1, rowH = rowH, per = math.max(n, 1), colW = Dialogue.LIST_WIDTH, scroll = false }
        end
    end
    local rowH = ROW_HEIGHTS[#ROW_HEIGHTS]
    return { cols = 1, rowH = rowH, per = fit, colW = Dialogue.LIST_WIDTH, scroll = true }
end

local function row_OnEnter(self)
    self.hl:Show()
end
local function row_OnLeave(self)
    self.hl:Hide()
end

local function makeRow(list, i)
    local b = CreateFrame("Button", nil, list)
    b:RegisterForClicks("LeftButtonUp")

    b.hl = b:CreateTexture(nil, "BACKGROUND")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(0.77, 0.63, 0.35, 0.22)
    b.hl:Hide()

    b.num = b:CreateTexture(nil, "ARTWORK")
    b.num:SetSize(20, 20)
    b.num:SetPoint("LEFT", 6, 0)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(26, 26)
    b.icon:SetPoint("LEFT", 32, 0)

    b.text = b:CreateFontString(nil, "ARTWORK", "ImmersiveQuestChoiceFont")
    b.text:SetPoint("LEFT", 66, 0)
    b.text:SetPoint("RIGHT", -8, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)

    b:SetScript("OnEnter", row_OnEnter)
    b:SetScript("OnLeave", row_OnLeave)
    b:SetScript("OnClick", function(self)
        list.owner:PickChoice(self.choiceIndex)
    end)
    return b
end

local TEXT_COLORS = {
    quest_ready = { 1.0, 0.9, 0.6 },
    quest_available = { 1.0, 0.9, 0.6 },
    quest_repeat = { 0.75, 0.88, 1.0 },
    quest_progress = { 0.7, 0.7, 0.7 },
    quest_low = { 0.7, 0.7, 0.7 },
    goodbye = { 0.78, 0.77, 0.73 },
}
local DEFAULT_COLOR = { 0.94, 0.92, 0.88 }

local function setupScroll(list)
    if list.scrollReady then
        return
    end
    list.scrollReady = true
    list.thumb = list:CreateTexture(nil, "OVERLAY")
    list.thumb:SetColorTexture(0.77, 0.63, 0.35, 0.8)
    list.thumb:SetWidth(3)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, delta)
        Dialogue.Scroll(self, -delta)
    end)
end

-- Draws the rows from list.offset down.
function Dialogue.Render(list)
    local lay, choices = list.layout, list.items or {}
    local first = list.offset + 1
    local last = math.min(#choices, list.offset + lay.per)
    local slot = 0
    for i = first, last do
        slot = slot + 1
        local b = list.rows[slot] or makeRow(list, slot)
        list.rows[slot] = b
        b:ClearAllPoints()
        b:SetSize(lay.colW - 12, lay.rowH)
        b:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -PAD - (slot - 1) * lay.rowH)
        local c = choices[i]
        b.choiceIndex = i
        b.icon:SetTexture(ICON_PATH .. c.icon .. ".png")
        -- 1.4.26 (LUCRYN: scrolled to the bottom of a guard's list, no rows had a key).
        -- Keys number the rows on screen, not the whole list, so after a scroll the
        -- top row you see is 1 again.
        if slot <= Dialogue.MAX_KEYS then
            b.num:SetTexture(ICON_PATH .. "num" .. slot .. ".png")
            b.num:Show()
        else
            b.num:Hide()
        end
        local col = TEXT_COLORS[c.icon] or DEFAULT_COLOR
        b.text:SetTextColor(col[1], col[2], col[3])
        b.text:SetText(c.title or "")
        b.hl:Hide()
        b:Show()
    end
    for i = slot + 1, #list.rows do
        list.rows[i]:Hide()
    end
    -- a thin bar on the right shows where you are in a long list
    if lay.scroll then
        local inner = lay.per * lay.rowH
        local h = math.max(12, inner * lay.per / #choices)
        local top = (inner - h) * list.offset / (#choices - lay.per)
        list.thumb:ClearAllPoints()
        list.thumb:SetHeight(h)
        list.thumb:SetPoint("TOPRIGHT", list, "TOPRIGHT", -2, -PAD - top)
        list.thumb:Show()
    else
        list.thumb:Hide()
    end
end

-- Moves the list by some rows (positive = down). Stops at the ends.
function Dialogue.Scroll(list, rows)
    if not list.layout or not list.layout.scroll then
        return
    end
    local most = #list.items - list.layout.per
    local off = math.max(0, math.min(most, list.offset + rows))
    if off ~= list.offset then
        list.offset = off
        Dialogue.Render(list)
    end
end

function Dialogue.ShowList(list, choices)
    list.rows = list.rows or {}
    setupScroll(list)
    local lay = Dialogue.Layout(#choices, list.space)
    list.layout = lay
    list.items = choices
    list.offset = 0
    Dialogue.Render(list)
    list:SetWidth(lay.colW)
    list:SetHeight(PAD * 2 + lay.per * lay.rowH)
    list:Show()
    list.FadeIn:Play()
end

function Dialogue.HideList(list)
    list:Hide()
end

-- Which choice a number key picks: the nth row on screen (the list may be scrolled).
function Dialogue.KeyChoice(list, n)
    if not n then
        return nil
    end
    local i = (list and list.offset or 0) + n
    local per = list and list.layout and list.layout.per
    if per and n > per then
        return nil
    end
    return i
end

-- Which number key was pressed, or nil. Handles the number row and the numpad.
function Dialogue.KeyToIndex(key)
    if type(key) ~= "string" then
        return nil
    end
    local n = tonumber(key:match("^(%d)$") or key:match("^NUMPAD(%d)$"))
    if n and n >= 1 and n <= Dialogue.MAX_KEYS then
        return n
    end
    return nil
end
