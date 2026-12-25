-- ImmersiveMap: the strip editor (ADR 0228). Asked on CurseForge: "everything in the strip should be resizable and
-- moveable". While it is open every part of the strip (zone name, coordinates, heading, clock, money, calendar, mail,
-- and the home button and the magnifier when they are on it)
-- wears a gold frame: drag it to move it, the mouse wheel sizes it, a right click puts it back. A small bar by the strip
-- has "Reset all" and "Done"; Esc and combat end it too. The moves are saved in db.stripParts, see Info.lua.

local M = ImmersiveMap
local skin = M.skin

local MIN_SIZE, MAX_SIZE, SIZE_STEP = 50, 250, 10
local REACH = 300            -- how far a part may wander from its usual place, in UI units
local ACCENT = skin.ACCENT

local bar, handles

-- The frame or text each part is drawn with.
local function regionOf(part)
    if part == "zone" then return M.zoneText end
    if part == "coords" then return M.strip and M.strip.coordsText end
    if part == "heading" then return M.headingText end
    if part == "clock" then return M.clockText end
    if part == "money" then return M.moneyText end
    if part == "calendar" then return GameTimeFrame end
    if part == "mail" then return M.mailButton end
    if part == "home" then return M.home end
    if part == "tracking" then return M.trackingButton() end
end

local ICONS = { calendar = true, mail = true, home = true, tracking = true }
local function isText(part) return not ICONS[part] end

local function partsTable()
    local db = M.db()
    if type(db.stripParts) ~= "table" then db.stripParts = {} end
    return db.stripParts
end

-- Changes one part; an entry back at its usual place and size is dropped.
function M.setStripPart(part, x, y, size)
    local parts = partsTable()
    local p = parts[part] or {}
    if x ~= nil then p.x = math.max(-REACH, math.min(REACH, math.floor(x + 0.5))) end
    if y ~= nil then p.y = math.max(-REACH, math.min(REACH, math.floor(y + 0.5))) end
    if size ~= nil then p.size = math.max(MIN_SIZE, math.min(MAX_SIZE, size)) end
    if (p.x or 0) == 0 and (p.y or 0) == 0 and (p.size or 100) == 100 then p = nil end
    parts[part] = p
    if size ~= nil then M.relayStrip() else M.relayStripPlace() end
end

function M.resetStripPart(part)
    partsTable()[part] = nil
    M.relayStrip()
end

function M.resetStripParts()
    M.db().stripParts = {}
    M.relayStrip()
end

-- A part is shown (and can be edited) when it is on and has something to show.
local function partShown(part)
    local region = regionOf(part)
    if not region or not region:IsShown() then return false end
    if (part == "home" or part == "tracking") and M.buttonPlace(part) ~= "strip" then return false end
    if isText(part) then
        local text = region:GetText()
        return text ~= nil and text ~= ""
    end
    return true
end

local function tipLines(part)
    local p = M.stripPart(part)
    return {
        "Drag: move it.  Mouse wheel: size it (" .. ((p and p.size) or 100) .. " %).",
        "Right click: back to its usual place and size.",
    }
end

-- While dragged, the part follows the mouse.
local function follow(handle)
    local cx, cy = GetCursorPosition()
    if not cx then return end
    local scale = M.strip:GetEffectiveScale() or 1
    M.setStripPart(handle.part, handle.fromX + (cx - handle.startX) / scale, handle.fromY + (cy - handle.startY) / scale)
end

local function buildHandle(part)
    local h = CreateFrame("Button", nil, M.strip)
    h.part = part
    h:SetFrameLevel(M.strip:GetFrameLevel() + 20)
    h.fill = h:CreateTexture(nil, "BACKGROUND")
    h.fill:SetAllPoints()
    h.fill:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.12)
    h.edges = skin.outline(h, 0.8, "OVERLAY")
    skin.edgeColor(h.edges, ACCENT[1], ACCENT[2], ACCENT[3], 0.8)
    h:EnableMouse(true)
    h:EnableMouseWheel(true)
    h:RegisterForDrag("LeftButton")
    h:RegisterForClicks("RightButtonUp")
    h:SetScript("OnDragStart", function(self)
        local p = M.stripPart(part)
        self.startX, self.startY = GetCursorPosition()
        self.fromX, self.fromY = p and p.x or 0, p and p.y or 0
        self.dragging = true
    end)
    h:SetScript("OnDragStop", function(self)
        if self.dragging then follow(self) end
        self.dragging = nil
    end)
    h:SetScript("OnMouseWheel", function(_, delta)
        local p = M.stripPart(part)
        M.setStripPart(part, nil, nil, ((p and p.size) or 100) + delta * SIZE_STEP)
        if GameTooltip and GameTooltip:IsOwned(h) then h:GetScript("OnEnter")(h) end
    end)
    h:SetScript("OnClick", function(_, mouse) if mouse == "RightButton" then M.resetStripPart(part) end end)
    h:SetScript("OnEnter", function(self)
        self.fill:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.28)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(M.STRIP_PART_NAMES[part])
        for _, line in ipairs(tipLines(part)) do GameTooltip:AddLine(line, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function(self)
        self.fill:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.12)
        if GameTooltip then GameTooltip:Hide() end
    end)
    h:SetScript("OnUpdate", function(self) if self.dragging then follow(self) end end)
    return h
end

-- Each handle hugs its part: a text's letters, an icon's frame.
local function fitHandles()
    for _, part in ipairs(M.STRIP_PARTS) do
        local h, region = handles[part], regionOf(part)
        local shown = partShown(part)
        h:SetShown(shown)
        if shown then
            h:ClearAllPoints()
            if isText(part) then
                local w = region.GetStringWidth and region:GetStringWidth() or 0
                local ht = region.GetStringHeight and region:GetStringHeight() or 0
                if type(w) ~= "number" or w <= 0 then w = 40 end
                if type(ht) ~= "number" or ht <= 0 then ht = 12 end
                local justify = part == "coords" and "LEFT" or (part == "clock" and "RIGHT") or "CENTER"
                if justify == "CENTER" then
                    h:SetPoint("CENTER", region, "CENTER", 0, 0)
                else
                    h:SetPoint(justify, region, justify, justify == "LEFT" and -3 or 3, 0)
                end
                h:SetSize(w + 6, ht + 4)
            else
                h:SetAllPoints(region)
            end
        end
    end
end

local function buildBar()
    bar = CreateFrame("Frame", "ImmersiveMapStripEditor", UIParent)
    skin.panel(bar, 0.94, 0.16)
    bar:SetSize(290, 30)
    bar:SetFrameStrata(M.strip:GetFrameStrata())
    bar:SetFrameLevel(M.strip:GetFrameLevel() + 25)
    bar:EnableMouse(true)
    bar:SetClampedToScreen(true)
    bar.title = skin.label(bar, "GameFontNormalSmall")
    bar.title:SetPoint("LEFT", bar, "LEFT", 8, 0)
    bar.title:SetText("Editing the strip")
    bar.title:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
    bar.done = skin.button(bar, 64, 20, "Done", function() M.editStrip(false) end, "Keeps what you moved and sized.", "primary")
    bar.done:SetPoint("RIGHT", bar, "RIGHT", -5, 0)
    bar.reset = skin.button(bar, 72, 20, "Reset all", function() M.resetStripParts() end,
        "Every part back to its usual place and size. The size sliders on the Strip page stay as they are.")
    bar.reset:SetPoint("RIGHT", bar.done, "LEFT", -5, 0)
    -- Esc closes it, like the game's windows.
    if UISpecialFrames then table.insert(UISpecialFrames, "ImmersiveMapStripEditor") end
    bar:SetScript("OnHide", function() if M.stripEditing then M.editStrip(false) end end)
    bar:RegisterEvent("PLAYER_REGEN_DISABLED")
    bar:SetScript("OnEvent", function() M.editStrip(false) end)
    bar:SetScript("OnUpdate", function() fitHandles() end)
    handles = {}
    for _, part in ipairs(M.STRIP_PARTS) do handles[part] = buildHandle(part) end
end

-- The bar sits on the strip's far side from the map, so it covers neither; with no room there (the strip at the
-- screen's edge) it goes to the map's other side (Tomáš, 2026-11-23). It never leaves the screen.
local BAR_ROOM = 40
local function placeBar()
    bar:ClearAllPoints()
    local gap = 6 + (M.borderWidth and M.borderWidth() or 0)
    local top, bottom = M.strip:GetTop(), M.strip:GetBottom()
    local screen = UIParent:GetTop() or UIParent:GetHeight()
    if M.db().stripPlace == "above" then
        if top and screen and top + BAR_ROOM > screen then
            bar:SetPoint("TOPRIGHT", M.window or Minimap, "BOTTOMRIGHT", 0, -gap)
        else
            bar:SetPoint("BOTTOMRIGHT", M.strip, "TOPRIGHT", 0, 6)
        end
    elseif bottom and bottom - BAR_ROOM < 0 then
        bar:SetPoint("BOTTOMRIGHT", M.window or Minimap, "TOPRIGHT", 0, gap)
    else
        bar:SetPoint("TOPRIGHT", M.strip, "BOTTOMRIGHT", 0, -6)
    end
end
M.placeStripEditorBar = function() if bar then placeBar() end end   -- for the tests

-- Opens or closes the editor; with no argument it toggles. Not in combat.
function M.editStrip(on)
    if on == nil then on = not M.stripEditing end
    if on and InCombatLockdown and M.plain(InCombatLockdown()) then
        M.print("the strip editor waits until the fight is over.")
        return
    end
    if on and M.db().badges then
        M.print("the badges of the gilded look stand in for the strip: turn them off first (Frame and buttons page).")
        return
    end
    if on and not M.db().strip then
        M.print("turn the strip on first (Strip page of the settings).")
        return
    end
    if not M.strip then return end
    if on and not bar then buildBar() end
    M.stripEditing = on and true or nil
    if bar then
        if on then bar:Show() else bar:Hide() end
        for _, h in pairs(handles) do
            h.dragging = nil
            if not on then h:Hide() end
        end
    end
    M.relayStrip()
    M.updateTexts()
    if on then placeBar() fitHandles() end
end

M.stripEditorHandles = function() return handles end   -- for the tests
