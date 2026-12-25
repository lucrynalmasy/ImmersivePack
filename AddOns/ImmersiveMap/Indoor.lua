-- ImmersiveMap: the game's own indoor maps (WMO minimaps) for a far zoom and a drag in Ironforge, Undercity, dungeons
-- and raids. The game's frame only draws them around you at its own zoom steps; the land tiles show the mountain above
-- Ironforge and nothing at all in a dungeon. So where WmoTiles.lua has the building, the tiles mode draws its rooms
-- instead (Tomáš, 2026-11-23: "já to chci").
--
-- Each building (a WMO) is placed in the world with a turn (yaw); its rooms (groups) carry tiles of 128 yards in the
-- building's own axes. Rooms overlap in height, so only the floor you stand on and the rooms under it are drawn, the
-- lowest first and your own room on top. See tools/WmoMinimap/README.md for the numbers.

local M = ImmersiveMap

local TILE = 128              -- yards per tile in the building's axes
local ABOVE = 4               -- a room whose floor is this far above your feet is a floor above you, not drawn
local BELOW = 40              -- rooms whose top is this far below your feet are a floor below, not drawn
local DIAGONAL = 1.415

local spare, active = {}, {}  -- textures: free ones, and the ones drawn now
M.indoorDrawn = 0             -- for the tests and /imap tiles

local function data() return ImmersiveMap_Wmo end

-- The buildings of this map that have indoor maps, or nil where the game's frame is all there is.
-- Continents have only the two cities; elsewhere indoors (an inn, a cave) the game's map stays.
-- Zones (uiMap IDs) whose minimap is a city map of their own, drawn by the game even outdoors.
M.CITY_MAPS = { [1455] = true, [1458] = true }   -- Ironforge, Undercity
function M.indoorPlaces()
    local wmo = data()
    local places = wmo and M.map and wmo.maps[M.map]
    if not places then return nil end
    if M.map == 0 or M.map == 1 then
        if not M.CITY_MAPS[M.zoneMap] then return nil end
    end
    return places
end

-- World point to a building's own axes (yards; z up).
local function toLocal(place, north, west, z)
    local dn, dw = north - place.north, west - place.west
    local c, s = math.cos(place.yaw), math.sin(place.yaw)
    local scale = place.scale or 1
    return (c * dn + s * dw) / scale, (c * dw - s * dn) / scale, ((z or place.z) - place.z) / scale
end

-- A building's point back to the world.
local function toWorld(place, x, y)
    local c, s = math.cos(place.yaw), math.sin(place.yaw)
    local scale = place.scale or 1
    x, y = x * scale, y * scale
    return place.north + c * x - s * y, place.west + s * x + c * y
end

-- In a dungeon the game hides your position but still names the part you are in (its subzone text). Rooms of that
-- name (WmoTiles.lua area, English names) are where you are, as near as the addon can tell (Tomáš, 2026-11-24).
function M.indoorArea(places)
    if M.known or not GetSubZoneText then return nil end
    local name = M.plain(GetSubZoneText())
    if not name or name == "" then return nil end
    local wmo = data()
    for _, place in ipairs(places) do
        for _, group in ipairs(wmo.models[place.model] or {}) do
            if group.area == name then return name end
        end
    end
    return nil
end

-- The middle of a place's rooms (only those of the named part, when one is given): where the view starts when the
-- game does not say where you are.
local centres = setmetatable({}, { __mode = "k" })
function M.indoorCentre(places, area)
    local key = area or ""
    centres[places] = centres[places] or {}
    local known = centres[places][key]
    if known then return known[1], known[2] end
    local wmo = data()
    local north, west, count = 0, 0, 0
    for _, place in ipairs(places) do
        for _, group in ipairs(wmo.models[place.model] or {}) do
            if not area or group.area == area then
                local n, w = toWorld(place, (group.x1 + group.x2) / 2, (group.y1 + group.y2) / 2)
                north, west, count = north + n, west + w, count + 1
            end
        end
    end
    if count == 0 then return nil end
    centres[places][key] = { north / count, west / count }
    return north / count, west / count
end

local function inside(group, x, y, z, margin)
    return x >= group.x1 - margin and x <= group.x2 + margin and y >= group.y1 - margin and y <= group.y2 + margin
        and z >= group.z1 - margin and z <= group.z2 + margin
end

-- The rooms to draw: { place, group, order } where the player's own room has the highest order.
-- The game's UnitPosition gives no height (z is always 0, seen in Ironforge 2026-11-23: the map went black). Without
-- a height every room is drawn, the highest on top, as a map seen from above.
function M.indoorRooms(places, north, west, z, area)
    local wmo = data()
    if z == 0 then z = nil end
    local rooms, mine, mineArea = {}, nil, nil
    for _, place in ipairs(places) do
        local model = wmo.models[place.model]
        local x, y, h = toLocal(place, north, west, z)
        for _, group in ipairs(model or {}) do
            if z and inside(group, x, y, h, 2) then
                local area = (group.x2 - group.x1) * (group.y2 - group.y1)
                if not mineArea or area < mineArea then mine, mineArea = group, area end
            end
            if not z or (group.z1 <= h + ABOVE and group.z2 >= h - BELOW) then
                table.insert(rooms, { place = place, group = group })
            end
        end
    end
    for _, room in ipairs(rooms) do
        room.order = room.group == mine and math.huge or room.group.z2
        -- The named part you are in: lit and on top; the rest dimmed.
        if area then
            room.lit = room.group.area == area
            room.dim = not room.lit
            if room.lit then room.order = math.huge end
        end
    end
    table.sort(rooms, function(a, b) return a.order < b.order end)
    return rooms
end

local function takeTexture()
    local texture = table.remove(spare)
    if not texture then
        texture = M.view:CreateTexture(nil, "ARTWORK")
        texture:SetSnapToPixelGrid(false)
        texture:SetTexelSnappingBias(0)
    end
    M.maskTexture(texture, M.shapeFile() ~= M.SQUARE_FILE)
    texture:SetAlpha(M.terrainAlpha())
    return texture
end

function M.clearIndoor()
    for i = #active, 1, -1 do
        active[i]:Hide()
        table.insert(spare, active[i])
        active[i] = nil
    end
    M.indoorDrawn = 0
end

-- Draws the rooms around a world point. scale = UI units per yard; z = the player's height, for the floor.
function M.drawIndoor(places, north, west, z, scale)
    M.clearIndoor()
    local half = M.view:GetWidth() / 2
    if half <= 0 then return end
    local reach = half * DIAGONAL + TILE * DIAGONAL * scale
    local rooms = M.indoorRooms(places, M.playerNorth or north, M.playerWest or west, z, M.indoorArea(places))
    M.indoorLit = 0
    local count = #rooms
    for i, room in ipairs(rooms) do
        local place, group = room.place, room.group
        -- Sixteen sublevels: the lowest rooms at the bottom, your own room at the top.
        local sublevel = room.order == math.huge and 7 or math.min(6, -8 + math.floor((i - 1) * 15 / math.max(count, 1)))
        for key, tile in pairs(group.tiles) do
            local col, row = math.floor(key / 100), key % 100
            local w, h = tile[2] / 2, tile[3] / 2   -- yards: the texture is cropped to what it shows
            local cx, cy = group.x1 + TILE * col + w / 2, group.y1 + TILE * row + h / 2
            local tn, tw = toWorld(place, cx, cy)
            local dx, dy = M.screenOffset(tn, tw, north, west, scale)
            if math.abs(dx) <= reach and math.abs(dy) <= reach then
                local texture = takeTexture()
                texture:SetDrawLayer("ARTWORK", sublevel)
                texture:SetTexture(tile[1])
                M.noteTile(tile[1])
                texture:ClearAllPoints()
                texture:SetPoint("CENTER", M.view, "CENTER", dx, dy)
                local size = place.scale or 1
                texture:SetSize(w * size * scale, h * size * scale)
                -- The texture's right is the building's +x, which points along (north, west) = (cos yaw, sin yaw); on
                -- screen north is up and west is left, so that is a turn of yaw + 90 degrees, less the map's own turn.
                texture:SetRotation(place.yaw + math.pi / 2 - (M.rotation or 0))
                local shade = room.dim and 0.45 or 1
                texture:SetVertexColor(shade, shade, shade)
                if room.lit then M.indoorLit = M.indoorLit + 1 end
                texture:Show()
                table.insert(active, texture)
            end
        end
    end
    M.indoorDrawn = #active
end
