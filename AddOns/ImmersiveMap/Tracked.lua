-- ImmersiveMap: what the game's tracking menu finds (mailboxes, innkeepers, bankers, repair, trainers, ...) on the
-- dragged or far zoomed map, where the game's own marks are out of sight (ADR 0195). No API tells where the game's
-- marks are, so the points come with the addon (Services.lua, from the Forever server's world database); the tracking
-- menu's checks say which of them show, with the menu's own icons.

local M = ImmersiveMap

local ICON_SIZE = 14
local FALLBACK = "Interface\\Minimap\\Tracking\\None"

local shown            -- { { north, west, name, title, icon } }: the points of M.map that the tracking menu wants
local shownFor         -- the M.map they were picked for
local stale = true
local icons = {}

local function call(fn, ...)
    if not fn then return nil end
    local ok, a = pcall(fn, ...)
    if ok then return a end
end

-- The tracking filters that are on, as { [filter bit] = icon }.
local function activeFilters()
    local filters = {}
    local count = C_Minimap and call(C_Minimap.GetNumTrackingTypes) or 0
    for i = 1, M.plain(count) or 0 do
        local filter = call(C_Minimap.GetTrackingFilter, i)
        local info = call(C_Minimap.GetTrackingInfo, i)
        local id = filter and M.plain(filter.filterID)
        if id and info and M.plain(info.active) then filters[id] = M.plain(info.texture) or FALLBACK end
    end
    return filters
end

function M.readTracked()
    shown, shownFor, stale = {}, M.map, false
    local points = M.SERVICES and M.map and M.SERVICES[M.map]
    if not points then return end
    local filters = activeFilters()
    if not next(filters) then return end
    local faction = M.plain((UnitFactionGroup("player")))
    local side = faction == "Alliance" and "A" or faction == "Horde" and "H" or nil
    for _, point in ipairs(points) do
        local bits, owner = point[1], point[4]
        if owner == "" or owner == side then
            for filter, icon in pairs(filters) do
                if bit.band(bits, filter) ~= 0 then
                    table.insert(shown, { north = point[2], west = point[3], name = point[5], title = point[6], icon = icon })
                    break
                end
            end
        end
    end
end

-- The tracking menu changed or you moved to another map: pick the points again on the next frame that needs them.
function M.forgetTracked()
    stale = true
end

local function showTooltip(icon)
    local point = icon.point
    GameTooltip:SetOwner(icon, "ANCHOR_RIGHT")
    GameTooltip:SetText(point.name, 1, 0.82, 0)
    if point.title ~= "" then GameTooltip:AddLine(point.title, 1, 1, 1) end
    if M.known then
        GameTooltip:AddLine(M.distance(M.playerNorth, M.playerWest, point.north, point.west) .. " yards away", 0.31, 0.7, 0.85)
    end
    GameTooltip:Show()
end

local function iconAt(index)
    local icon = icons[index]
    if icon then return icon end
    icon = CreateFrame("Button", nil, M.overlay)
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetFrameLevel(M.overlay:GetFrameLevel() + 2)   -- under the flight points and quests
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetAllPoints(icon)
    icon:SetScript("OnEnter", showTooltip)
    icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Clicks go on to the map: a click pings there, a drag looks around.
    icon:SetScript("OnMouseDown", function(_, button) local down = M.input:GetScript("OnMouseDown") if down then down(M.input, button) end end)
    icon:SetScript("OnMouseUp", function(_, button) local up = M.input:GetScript("OnMouseUp") if up then up(M.input, button) end end)
    icons[index] = icon
    return icon
end

-- Beside the game's own square only (the game draws its own marks there, M.covers), when the map moved or zoomed or the tracking changed
-- (ADR 0180).
-- The points near the view, picked anew when it has moved on: the list holds a whole continent.
local near = { list = {} }
local PICK_YARDS = 100
local function nearPoints(reach, read)
    if not read and near.from == shown and near.reach >= reach + PICK_YARDS and near.reach <= 3 * (reach + PICK_YARDS)
        and math.abs(near.north - M.viewNorth) < PICK_YARDS and math.abs(near.west - M.viewWest) < PICK_YARDS then
        return near.list
    end
    near.from, near.reach, near.north, near.west, near.list = shown, reach * 1.2 + 2 * PICK_YARDS, M.viewNorth, M.viewWest, {}
    for _, point in ipairs(shown) do
        if math.abs(point.north - near.north) < near.reach and math.abs(point.west - near.west) < near.reach then
            table.insert(near.list, point)
        end
    end
    return near.list
end

function M.updateTracked()
    local show = M.drawMarks and M.viewNorth and not M.combatHidden and M.map and true or false
    local read = false
    if show and (stale or shownFor ~= M.map) then
        M.readTracked()
        read = true
    end
    if not read and M.layoutDue == false and show == M.trackedWasShown then return end
    M.trackedWasShown = show
    local used = 0
    local size = M.iconSize(ICON_SIZE)
    if show and shown then
        local reach = M.view:GetWidth() / M.scale   -- yards from the centre to past the corner, also turned
        for _, point in ipairs(nearPoints(reach, read)) do
            if math.abs(point.north - M.viewNorth) < reach and math.abs(point.west - M.viewWest) < reach then
                local dx, dy = M.screenOffset(point.north, point.west, M.viewNorth, M.viewWest, M.scale)
                if M.inside(dx, dy, size / 2) and not M.covers(dx, dy) then
                    used = used + 1
                    local icon = iconAt(used)
                    if icon.point ~= point then
                        icon.point = point
                        icon.texture:SetTexture(point.icon)
                    end
                    icon:SetSize(size, size)
                    icon:ClearAllPoints()
                    icon:SetPoint("CENTER", M.overlay, "CENTER", dx, dy)
                    icon:Show()
                end
            end
        end
    end
    for i = used + 1, #icons do icons[i]:Hide() end
    M.trackedShown = used
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "MINIMAP_UPDATE_TRACKING", "PLAYER_ENTERING_WORLD" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function() M.forgetTracked() end)
