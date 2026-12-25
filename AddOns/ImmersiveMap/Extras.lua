-- ImmersiveMap: more of what the game's own frame shows, on the dragged or far zoomed map where that frame is out of
-- sight: your corpse, the group's pings, rares and treasures (the game's vignettes), and arrows on the map's edge toward
-- the group, your corpse and the waypoint while they lie outside the map. Asked for on 2026-11-17.

local M = ImmersiveMap

local EXTRAS_SECONDS = 0.25
local CORPSE_FILE = "Interface\\Minimap\\POIIcons"
local CORPSE_COORDS = { 0.56640625, 0.6328125, 0.001953125, 0.03515625 }   -- the game's own corpse pin
local ARROW_ATLAS = "Navigation-Tracked-Arrow"                              -- points up
local ARROW_MARGIN = 12
local WAYPOINT_COLOUR = { 1, 0.82, 0 }
local CORPSE_COLOUR = { 0.85, 0.85, 1 }

local function call(fn, ...)
    if not fn then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end

-- A point on a game map (0 .. 1) as yards north and west on the world map you stand on, or nil.
local function worldOf(uiMap, position)
    position = M.plain(position)
    if not uiMap or not position or not C_Map.GetWorldPosFromMapPos then return nil end
    local continent, world = call(C_Map.GetWorldPosFromMapPos, uiMap, position)
    continent, world = M.plain(continent), M.plain(world)
    if not continent or continent ~= M.map or not world then return nil end
    local north, west = M.plain(world.x), M.plain(world.y)
    if not north or not west then return nil end
    return north, west
end

local function playerMap()
    return M.plain(C_Map.GetBestMapForUnit("player"))
end

local function showYards(north, west)
    if M.known and north then
        GameTooltip:AddLine(M.distance(M.playerNorth, M.playerWest, north, west) .. " yards away", 0.31, 0.7, 0.85)
    end
end

-- ---- your corpse ----------------------------------------------------------------------------------------------------

local corpseMark

-- Where your corpse lies while you are dead or a ghost: asked of your zone first, then of the maps above it, as the
-- corpse may lie in the zone next door.
function M.corpseSpot()
    if not C_DeathInfo or not C_DeathInfo.GetCorpseMapPosition then return nil end
    if not M.plain(UnitIsDeadOrGhost("player")) then return nil end
    local uiMap = playerMap()
    for _ = 1, 4 do
        if not uiMap then return nil end
        local north, west = worldOf(uiMap, call(C_DeathInfo.GetCorpseMapPosition, uiMap))
        if north then return north, west end
        local info = M.plain(call(C_Map.GetMapInfo, uiMap))
        uiMap = info and M.plain(info.parentMapID)
    end
end

-- ---- rares and treasures --------------------------------------------------------------------------------------------

local vignetteMarks = {}

-- The vignettes the game knows of on your map: { name, atlas, north, west }.
function M.vignetteSpots()
    local list = {}
    if not C_VignetteInfo or not C_VignetteInfo.GetVignettes then return list end
    local uiMap = playerMap()
    if not uiMap then return list end
    for _, guid in ipairs(M.plain(call(C_VignetteInfo.GetVignettes)) or {}) do
        local info = M.plain(call(C_VignetteInfo.GetVignetteInfo, guid))
        if info and not M.plain(info.isDead) and (M.plain(info.onMinimap) or M.plain(info.onWorldMap)) then
            local north, west = worldOf(uiMap, call(C_VignetteInfo.GetVignettePosition, guid, uiMap))
            if north then
                table.insert(list, { name = M.plain(info.name), atlas = M.plain(info.atlasName), north = north, west = west })
            end
        end
    end
    return list
end

local function markTooltip(mark)
    GameTooltip:SetOwner(mark, "ANCHOR_RIGHT")
    GameTooltip:SetText(mark.title or "", mark.r or 1, mark.g or 1, mark.b or 1)
    if mark.note then GameTooltip:AddLine(mark.note, 1, 1, 1) end
    showYards(mark.north, mark.west)
    GameTooltip:Show()
end

local function newMark()
    local mark = CreateFrame("Button", nil, M.overlay)
    mark:SetFrameLevel(M.overlay:GetFrameLevel() + 4)
    mark.icon = mark:CreateTexture(nil, "ARTWORK")
    mark.icon:SetAllPoints(mark)
    mark:SetScript("OnEnter", markTooltip)
    mark:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mark:Hide()
    return mark
end

local function place(mark, dx, dy, size)
    mark:SetSize(size, size)
    mark:ClearAllPoints()
    mark:SetPoint("CENTER", M.overlay, "CENTER", dx, dy)
    mark:Show()
end

-- ---- arrows on the map's edge ---------------------------------------------------------------------------------------

local arrows = {}

local function arrowAt(index)
    local arrow = arrows[index]
    if arrow then return arrow end
    arrow = newMark()
    arrow:SetSize(18, 18)
    arrow:SetFrameLevel(M.overlay:GetFrameLevel() + 6)
    arrow.icon:SetAtlas(ARROW_ATLAS)
    arrow.yards = arrow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    arrow.yards:SetShadowOffset(1, -1)
    arrows[index] = arrow
    return arrow
end

-- The last point inside the map on the line from its centre toward dx, dy, margin units in from the edge; any shape.
local function edgePoint(dx, dy, margin)
    local inner, outer = 0, 1
    for _ = 1, 12 do
        local middle = (inner + outer) / 2
        if M.inside(dx * middle, dy * middle, margin) then inner = middle else outer = middle end
    end
    return dx * inner, dy * inner
end
M.edgePointToward = edgePoint   -- for the copied floating pins (Marks.lua)

-- An arrow for a point outside the map; the yards stand on its inner side.
local function showArrow(index, target, dx, dy)
    local arrow = arrowAt(index)
    local length = math.sqrt(dx * dx + dy * dy)
    if length <= 0 then return end
    local x, y = edgePoint(dx, dy, ARROW_MARGIN)
    local ux, uy = dx / length, dy / length
    arrow.icon:SetRotation(math.atan2(-dx, dy))
    arrow.icon:SetVertexColor(target.r, target.g, target.b, 1)
    arrow.title, arrow.note, arrow.north, arrow.west = target.title, target.note, target.north, target.west
    arrow.r, arrow.g, arrow.b = target.r, target.g, target.b
    arrow.yards:SetText(M.known and (M.distance(M.playerNorth, M.playerWest, target.north, target.west) .. " yd") or "")
    arrow.yards:ClearAllPoints()
    arrow.yards:SetPoint("CENTER", arrow, "CENTER", -ux * 22, -uy * 16)
    arrow:ClearAllPoints()
    arrow:SetPoint("CENTER", M.overlay, "CENTER", x, y)
    arrow:Show()
end

local function classColour(unit)
    local _, class = UnitClass(unit)
    local colour = M.plain(class) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if colour then return colour.r, colour.g, colour.b end
    return 0.8, 0.8, 0.8
end

-- What may get an arrow: the group, your corpse and the waypoint, on your map.
local function arrowTargets(corpseNorth, corpseWest)
    local list = {}
    for _, unit in ipairs(M.groupUnits()) do
        local north, west, _, map = UnitPosition(unit)
        north, west, map = M.plain(north), M.plain(west), M.plain(map)
        if north and west and map == M.map then
            local r, g, b = classColour(unit)
            table.insert(list, { title = M.plain(UnitName(unit)) or unit, north = north, west = west, r = r, g = g, b = b })
        end
    end
    if corpseNorth then
        table.insert(list, { title = "Your corpse", north = corpseNorth, west = corpseWest,
            r = CORPSE_COLOUR[1], g = CORPSE_COLOUR[2], b = CORPSE_COLOUR[3] })
    end
    local point = M.flagPoint
    if point and point.map == M.map then
        table.insert(list, { title = "Waypoint", note = point.text, north = point.north, west = point.west,
            r = WAYPOINT_COLOUR[1], g = WAYPOINT_COLOUR[2], b = WAYPOINT_COLOUR[3] })
    end
    return list
end

-- ---- the group's pings ----------------------------------------------------------------------------------------------

-- The game's frame keeps its last ping as an offset from you (Minimap:GetPingPosition), in the units M.pingAtCursor uses.
-- MINIMAP_PING itself belongs to the game's own code in this client (registering it gets the addon blocked), so the spot is
-- read each frame. A new ping changes both the offset and the world spot; moving or zooming changes only one of them,
-- whichever way the game keeps it. Who pinged is not told. The first reading is only noted.
local PING_MOVED_YARDS = 5
local lastX, lastY, lastNorth, lastWest

function M.pollPings()
    if not Minimap.GetPingPosition or not M.known then return end
    local x, y = call(Minimap.GetPingPosition, Minimap)
    x, y = M.plain(x), M.plain(y)
    local radius = M.nativeRadius
    local width = Minimap:GetWidth()
    if not x or not y or not radius or radius <= 0 or not width or width <= 0 then return end
    local gameScale = width / (2 * radius)
    local north, west = M.playerNorth + y / gameScale, M.playerWest - x / gameScale
    local first = lastX == nil
    local moved = not first and math.abs(x - lastX) + math.abs(y - lastY) > 0.5
        and M.distance(north, west, lastNorth, lastWest) >= PING_MOVED_YARDS
    if first or moved then lastX, lastY, lastNorth, lastWest = x, y, north, west end
    if not moved or (x == 0 and y == 0) or not M.db().groupPings then return end
    M.showRing(north, west)   -- your own ping rings again at its spot, unseen
end

-- ---- each tick ------------------------------------------------------------------------------------------------------

function M.buildExtras()
    corpseMark = newMark()
    corpseMark.icon:SetTexture(CORPSE_FILE)
    corpseMark.icon:SetTexCoord(CORPSE_COORDS[1], CORPSE_COORDS[2], CORPSE_COORDS[3], CORPSE_COORDS[4])
    corpseMark.title = "Your corpse"
    M.extraFrames = { corpse = corpseMark, vignettes = vignetteMarks, arrows = arrows }   -- for the tests
end

local timer = EXTRAS_SECONDS
local spots = {}   -- the vignettes from the last ask

-- Beside the game's own square only (M.covers): four times a second, or at once when the map moved or zoomed.
function M.updateExtras(elapsed)
    if not corpseMark then return end
    M.pollPings()
    timer = timer + (elapsed or EXTRAS_SECONDS)
    local due = timer >= EXTRAS_SECONDS
    if not due and M.layoutDue == false then return end
    local db = M.db()
    local on = M.drawMarks and M.viewNorth ~= nil and not M.combatHidden
    local corpseNorth, corpseWest
    if due then
        timer = 0
        spots = (on and db.vignettes) and M.vignetteSpots() or {}
    end
    if on and (db.corpse or db.edgeArrows) then corpseNorth, corpseWest = M.corpseSpot() end

    -- your corpse
    local corpseShown = false
    if on and db.corpse and corpseNorth then
        local dx, dy = M.screenOffset(corpseNorth, corpseWest, M.viewNorth, M.viewWest, M.scale)
        if M.inside(dx, dy, 8) and not M.covers(dx, dy) then
            corpseMark.north, corpseMark.west = corpseNorth, corpseWest
            place(corpseMark, dx, dy, M.iconSize(20))
            corpseShown = true
        end
    end
    if not corpseShown then corpseMark:Hide() end
    M.corpseShown = corpseShown

    -- rares and treasures
    local used = 0
    for _, spot in ipairs(on and spots or {}) do
        local dx, dy = M.screenOffset(spot.north, spot.west, M.viewNorth, M.viewWest, M.scale)
        if M.inside(dx, dy, 6) and not M.covers(dx, dy) then
            used = used + 1
            local mark = vignetteMarks[used] or newMark()
            vignetteMarks[used] = mark
            if spot.atlas then mark.icon:SetAtlas(spot.atlas) else mark.icon:SetTexture(M.ROUND_FILE) end
            mark.title, mark.north, mark.west = spot.name, spot.north, spot.west
            place(mark, dx, dy, M.iconSize(16))
        end
    end
    for i = used + 1, #vignetteMarks do vignetteMarks[i]:Hide() end
    M.vignettesShown = used

    -- arrows
    used = 0
    if on and db.edgeArrows then
        for _, target in ipairs(arrowTargets(db.corpse and corpseNorth, corpseWest)) do
            local dx, dy = M.screenOffset(target.north, target.west, M.viewNorth, M.viewWest, M.scale)
            if not M.inside(dx, dy, 5) then
                used = used + 1
                showArrow(used, target, dx, dy)
            end
        end
    end
    for i = used + 1, #arrows do arrows[i]:Hide() end
    M.arrowsShown = used
end
