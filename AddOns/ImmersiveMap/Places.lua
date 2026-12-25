-- ImmersiveMap: flight points, dungeon entrances and the flag a city guard sets when you ask the way, on the dragged or
-- far zoomed map, where the game's own icons are out of sight. The client gives them in map fractions, as the world map
-- shows them; they are turned into world points once per continent, again when a flight point is learned and when a
-- guard sets or clears the flag.

local M = ImmersiveMap

local CONTINENT_MAP = 2   -- Enum.UIMapType.Continent
local ICON_SIZE = 16
local FACTION = { [1] = "Horde", [2] = "Alliance" }   -- Enum.FlightPathFaction; 0 is neutral
local FLIGHT_ICON = "Interface\\Minimap\\Tracking\\FlightMaster"
local SAME_SPOT = 60   -- yards: two flight points this close are one flight master
local POI_ICONS = "Interface\\Minimap\\POIIcons"
-- The capital cities: a guard's flag belongs to the city's map, also while you stand in the zone round it.
local CITY_MAPS = { 1453, 1454, 1455, 1456, 1457, 1458 }   -- Stormwind, Orgrimmar, Ironforge, Thunder Bluff, Darnassus, Undercity

local places          -- { { north, west, name, atlas, note } } of the continent in M.map
local placesMap       -- the M.map they were read for
local icons = {}

-- The continent's world map: up the parents of the map you stand on. Zephras Isle lies on no continent: its own zone map
-- then, and true.
local function continentMap()
    local zone
    local uiMap = M.plain(C_Map.GetBestMapForUnit("player"))
    for _ = 1, 6 do
        if not uiMap then return zone, true end
        local info = C_Map.GetMapInfo(uiMap)
        local kind = info and M.plain(info.mapType)
        if kind == CONTINENT_MAP then return uiMap end
        if not kind or kind < CONTINENT_MAP then return zone, true end
        zone = uiMap
        uiMap = info and M.plain(info.parentMapID)
    end
    return zone, true
end

local function worldPoint(uiMap, position)
    if not position then return nil end
    local ok, continent, world = pcall(C_Map.GetWorldPosFromMapPos, uiMap, position)
    if not ok or M.plain(continent) ~= M.map or not world then return nil end
    return M.plain(world.x), M.plain(world.y)
end

local function add(list, uiMap, info, note)
    local north, west = worldPoint(uiMap, info.position)
    local name = M.plain(info.name)
    if north and west and name then
        local place = { north = north, west = west, name = name, atlas = M.plain(info.atlasName), note = note }
        table.insert(list, place)
        return place
    end
end

-- The Forever client lists some flight masters twice, a little apart (seen at the Crossroads, 2026-11-17): one flight
-- point per name or spot, the discovered one if either is.
local function sameFlight(list, place)
    for _, other in ipairs(list) do
        if other.flight and (other.name == place.name
            or math.abs(other.north - place.north) < SAME_SPOT and math.abs(other.west - place.west) < SAME_SPOT) then
            return other
        end
    end
end

-- The flag a guard set when you asked the way (the game's gossip point of interest), on the map you stand on, the maps
-- round it up to the continent and the capital cities.
local function addGuardFlags(list, continent)
    if not (C_GossipInfo and C_GossipInfo.GetPoiForUiMapID and C_GossipInfo.GetPoiInfo) then return end
    local maps, seen = {}, {}
    local uiMap = M.plain(C_Map.GetBestMapForUnit("player"))
    for _ = 1, 6 do
        if not uiMap or uiMap == continent then break end
        table.insert(maps, uiMap)
        local info = C_Map.GetMapInfo(uiMap)
        uiMap = info and M.plain(info.parentMapID)
    end
    for _, city in ipairs(CITY_MAPS) do table.insert(maps, city) end
    for _, map in ipairs(maps) do
        local okId, id = pcall(C_GossipInfo.GetPoiForUiMapID, map)
        id = okId and M.plain(id)
        if id and not seen[id] then
            local okInfo, info = pcall(C_GossipInfo.GetPoiInfo, map, id)
            if okInfo and type(info) == "table" then
                -- The game's own icon from the minimap's POI sheet (the red flag); without it there is nothing to draw.
                local index = M.plain(info.textureIndex)
                local texCoords = C_Minimap and C_Minimap.GetPOITextureCoords or GetPOITextureCoords
                local coords = index and texCoords and { texCoords(index) }
                local place = coords and coords[1] and add(list, map, info, "Where the guard pointed you")
                if place then
                    seen[id] = true
                    place.guard, place.coords = true, coords
                end
            end
        end
    end
end

-- Reads the continent's flight points, dungeon entrances and a guard's flag.
function M.readPlaces()
    places = {}
    local uiMap, alone = continentMap()
    if not uiMap then return end   -- asked again on the next frame
    placesMap = M.map
    local faction = M.plain((UnitFactionGroup("player")))
    if C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap then
        local ok, nodes = pcall(C_TaxiMap.GetTaxiNodesForMap, uiMap)
        local flights = {}
        for _, node in ipairs(ok and type(nodes) == "table" and nodes or {}) do
            local owner = FACTION[M.plain(node.faction)]
            if not owner or owner == faction then
                local undiscovered = M.plain(node.isUndiscovered) and true or false
                local place = add(flights, uiMap, node, undiscovered and "Flight point, not discovered" or "Flight point")
                if place then
                    place.flight, place.undiscovered = true, undiscovered
                    local other = sameFlight(places, place)
                    if not other then
                        table.insert(places, place)
                    elseif other.undiscovered and not undiscovered then
                        other.undiscovered, other.note = false, place.note
                    end
                end
            end
        end
    end
    if C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap then
        local ok, entrances = pcall(C_EncounterJournal.GetDungeonEntrancesForMap, uiMap)
        for _, entrance in ipairs(ok and type(entrances) == "table" and entrances or {}) do
            add(places, uiMap, entrance, "Dungeon entrance")
        end
    end
    addGuardFlags(places, not alone and uiMap or nil)
end

-- Whether the map shows a flight point of its own near this world point: Questie's townsfolk flight masters stand a few
-- yards from it with the same icon, and showed it twice (2026-11-17).
function M.flightPlaceNear(north, west)
    if not (places and placesMap == M.map and M.db().places) then return false end
    for _, place in ipairs(places) do
        if place.flight and math.abs(place.north - north) < SAME_SPOT and math.abs(place.west - west) < SAME_SPOT then
            return true
        end
    end
    return false
end

-- Whether a texture shows the flight master icon (a path or, in newer clients, a file ID).
local flightFile
function M.isFlightIcon(texture)
    local file = texture and texture.GetTexture and texture:GetTexture()
    if not file then return false end
    if type(file) == "string" then return file:lower():find("tracking\\flightmaster", 1, true) ~= nil end
    if flightFile == nil then
        local probe = M.overlay:CreateTexture()
        probe:SetTexture(FLIGHT_ICON)
        flightFile = probe:GetTexture() or false
        probe:Hide()
    end
    return file == flightFile
end

-- A flight point learned or the map changed: read again on the next frame that needs them.
function M.forgetPlaces()
    places, placesMap = nil, nil
end

local function showTooltip(icon)
    GameTooltip:SetOwner(icon, "ANCHOR_RIGHT")
    GameTooltip:SetText(icon.place.name, 1, 0.82, 0)
    GameTooltip:AddLine(icon.place.note, 1, 1, 1)
    if M.known then
        GameTooltip:AddLine(M.distance(M.playerNorth, M.playerWest, icon.place.north, icon.place.west) .. " yards away", 0.31, 0.7, 0.85)
    end
    GameTooltip:Show()
end

local function iconAt(index)
    local icon = icons[index]
    if icon then return icon end
    icon = CreateFrame("Button", nil, M.overlay)
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetFrameLevel(M.overlay:GetFrameLevel() + 3)   -- under the group's dots and the other addons' marks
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

-- Beside the game's own square only (M.covers), when the map moved or zoomed or the places were read again (ADR 0180).
function M.updatePlaces()
    if M.layoutDue == false and M.placesShown and placesMap == M.map then return end
    local used = 0
    local size = M.iconSize(ICON_SIZE)
    if M.drawMarks and M.db().places and M.viewNorth and not M.combatHidden and M.map then
        if placesMap ~= M.map then M.readPlaces() end
        for _, place in ipairs(places) do
            local dx, dy = M.screenOffset(place.north, place.west, M.viewNorth, M.viewWest, M.scale)
            if M.inside(dx, dy, size / 2) and not M.covers(dx, dy) then
                used = used + 1
                local icon = iconAt(used)
                if icon.place ~= place then
                    icon.place = place
                    -- Flight points get the minimap's own flight master icon, grey while not discovered: the client's
                    -- atlases colour them by faction (a red wyvern for the Horde's), which reads as "enemy".
                    local known = not place.flight and place.atlas and C_Texture and C_Texture.GetAtlasInfo
                        and C_Texture.GetAtlasInfo(place.atlas)
                    icon.texture:SetTexCoord(0, 1, 0, 1)
                    if place.guard then
                        -- The game's own red flag, cut from the minimap's sheet of POI icons.
                        icon.texture:SetTexture(POI_ICONS)
                        icon.texture:SetTexCoord(unpack(place.coords))
                    elseif known then icon.texture:SetAtlas(place.atlas) else icon.texture:SetTexture(FLIGHT_ICON) end
                    if icon.texture.SetDesaturated then icon.texture:SetDesaturated(place.undiscovered == true) end
                    icon.texture:SetAlpha(place.undiscovered and 0.6 or 1)
                end
                icon:SetSize(size, size)
                icon:SetFrameLevel(M.overlay:GetFrameLevel() + (place.guard and 6 or 3))   -- the flag over the town's icons
                icon:ClearAllPoints()
                icon:SetPoint("CENTER", M.overlay, "CENTER", dx, dy)
                icon:Show()
            end
        end
    end
    for i = used + 1, #icons do icons[i]:Hide() end
    M.placesShown = used
end

local events = CreateFrame("Frame")
events:RegisterEvent("TAXI_NODE_STATUS_CHANGED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(events.RegisterEvent, events, "DYNAMIC_GOSSIP_POI_UPDATED")   -- a guard set or cleared the flag
events:SetScript("OnEvent", function() M.forgetPlaces() end)
