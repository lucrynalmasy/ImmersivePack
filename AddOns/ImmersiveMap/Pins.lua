-- ImmersiveMap: pins of the collectibles you still miss, read from ForeverCurios when that addon is on (ADR 0138).
-- The spots are the NPCs and places ForeverCurios knows with coordinates; a spot with several items gets one pin.

local M = ImmersiveMap

local PIN_TEXTURE = "Interface\\WorldMap\\WorldMapPartyIcon"
local MAX_PINS = 40
local SCAN_SECONDS = 15
local CANNOT_HAVE = { never = true, check = true }

local pins = {}                -- the pin frames
local spots = {}               -- what to pin since the last scan, per map ID
local worldOfPlace = {}        -- place -> { map, north, west }, or false where the game cannot place it
local scanTimer = 0
local fresh = false            -- the spots were read again since the last layout

local function placeInWorld(place)
    local known = worldOfPlace[place]
    if known ~= nil then return known end
    worldOfPlace[place] = false
    if not place.uiMap or not place.x then return false end
    local map, position = C_Map.GetWorldPosFromMapPos(place.uiMap, CreateVector2D(place.x / 100, place.y / 100))
    map, position = M.plain(map), M.plain(position)
    if not map or not position then return false end
    local north, west = M.plain(position.x), M.plain(position.y)
    if not north or not west then return false end
    worldOfPlace[place] = { map = map, north = north, west = west }
    return worldOfPlace[place]
end

-- Rebuilds the list of spots from what you have now.
function M.scanPins()
    scanTimer = 0
    fresh = true
    spots = {}
    local items, places, collect = ForeverCurios_Items, ForeverCurios_Places, ForeverCurios_Collect
    if not M.db().curiosPins or not items or not places or not collect then return end
    local targets = ForeverCuriosDB and ForeverCuriosDB.targets
    for _, entry in ipairs(items) do
        local place = places[entry.p or entry.n]
        local wanted = place and place.x and not CANNOT_HAVE[entry.m] and collect.Listed(entry) and not collect.Have(entry)
        if wanted and M.db().targetsOnly then wanted = targets and targets[entry.n] end
        local world = wanted and placeInWorld(place)
        if world then
            local list = spots[world.map]
            if not list then
                list = { byPlace = {} }
                spots[world.map] = list
            end
            local spot = list.byPlace[place]
            if not spot then
                spot = { place = place, world = world, names = {} }
                list.byPlace[place] = spot
                table.insert(list, spot)
            end
            table.insert(spot.names, entry.n)
        end
    end
end

-- The spots of a map, for the tests.
function M.spotsOn(map)
    return spots[map] or {}
end

function M.distance(north1, west1, north2, west2)
    local a, b = north1 - north2, west1 - west2
    return math.floor(math.sqrt(a * a + b * b) + 0.5)
end

local function showTooltip(pin)
    local spot = pin.spot
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    GameTooltip:SetText(spot.place.npc or spot.place.zone or "Curios", 1, 0.82, 0)
    for _, name in ipairs(spot.names) do GameTooltip:AddLine(name, 1, 1, 1) end
    if M.known then
        local yards = M.distance(M.playerNorth, M.playerWest, spot.world.north, spot.world.west)
        GameTooltip:AddLine(yards .. " yards away", 0.31, 0.7, 0.85)
    end
    GameTooltip:Show()
end

local function pinAt(index)
    local pin = pins[index]
    if pin then return pin end
    pin = CreateFrame("Button", nil, M.overlay)
    pin:SetSize(16, 16)
    pin:SetFrameLevel(M.overlay:GetFrameLevel() + 5)
    local dot = pin:CreateTexture(nil, "OVERLAY")
    dot:SetAllPoints(pin)
    dot:SetTexture(PIN_TEXTURE)
    dot:SetVertexColor(0.45, 0.85, 1)
    pin:SetScript("OnEnter", showTooltip)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pins[index] = pin
    return pin
end

-- Places the pins of the spots in view when the map moved, zoomed or the spots were read again (ADR 0180).
function M.updatePins(elapsed)
    scanTimer = scanTimer + elapsed
    if scanTimer >= SCAN_SECONDS then M.scanPins() end
    if not fresh and M.layoutDue == false and M.pinsShown then return end
    fresh = false
    local used = 0
    local list = M.viewNorth and M.map and spots[M.map]
    if list then
        for _, spot in ipairs(list) do
            local dx, dy = M.screenOffset(spot.world.north, spot.world.west, M.viewNorth, M.viewWest, M.scale)
            if used < MAX_PINS and M.inside(dx, dy, 6) then
                used = used + 1
                local pin = pinAt(used)
                pin.spot = spot
                pin:ClearAllPoints()
                pin:SetPoint("CENTER", M.overlay, "CENTER", dx, dy)
                pin:Show()
            end
        end
    end
    for i = used + 1, #pins do pins[i]:Hide() end
    M.pinsShown = used
end
