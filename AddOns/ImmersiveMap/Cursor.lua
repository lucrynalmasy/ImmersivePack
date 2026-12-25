-- ImmersiveMap: what lies under the mouse on the map: its zone coordinates, and a waypoint by Ctrl + click (ADR 0157).

local M = ImmersiveMap

local ARRIVED_YARDS = 10
local plate, label, flag

-- The world point under the cursor, or nil when the cursor is off the map or the map shows no place.
function M.cursorWorld()
    if not M.viewNorth or not M.scale or M.scale <= 0 then return nil end
    if not M.overlay:IsShown() or not M.overlay:IsMouseOver() then return nil end
    local centreX, centreY = M.overlay:GetCenter()
    if not centreX then return nil end
    local x, y = GetCursorPosition()
    local scale = M.overlay:GetEffectiveScale()
    local dx, dy = x / scale - centreX, y / scale - centreY
    if not M.inside(dx, dy, 0) then return nil end
    dx, dy = M.unturn(dx, dy)
    return M.viewNorth + dy / M.scale, M.viewWest - dx / M.scale
end

local ZONE_MAP = 3   -- Enum.UIMapType.Zone

-- A world point on one map (the client's pick when uiMap is nil): the map and the point on it (0 .. 1), or nil.
local function projectOn(north, west, uiMap)
    local ok, found, position = pcall(C_Map.GetMapPosFromWorldPos, M.map, CreateVector2D(north, west), uiMap)
    if not ok then return nil end
    found, position = M.plain(found), M.plain(position)
    if not found or not position then return nil end
    local x, y = M.plain(position.x), M.plain(position.y)
    if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return found, x, y
end

-- The zone map at a world point of the current map, and the point's coordinates on it (0 .. 1), or nil. The client
-- may answer with the continent; then the zone under the point on it is asked for, and the point placed on that zone.
function M.mapPointAt(north, west)
    if not M.map or not C_Map.GetMapPosFromWorldPos then return nil end
    local uiMap, x, y = projectOn(north, west)
    if not uiMap or not C_Map.GetMapInfoAtPosition then return uiMap, x, y end
    for _ = 1, 3 do
        local ok, info = pcall(C_Map.GetMapInfoAtPosition, uiMap, x, y)
        local child = ok and info and M.plain(info.mapID)
        local kind = ok and info and M.plain(info.mapType)
        if not child or child == uiMap or not kind or kind > ZONE_MAP then break end
        local zone, zx, zy = projectOn(north, west, child)
        if zone ~= child then break end
        uiMap, x, y = zone, zx, zy
    end
    return uiMap, x, y
end

local function mapName(uiMap)
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(uiMap)
    return info and M.plain(info.name)
end

-- "52.3, 61.8", with the zone's name in front when it is not the zone you stand in.
function M.pointText(uiMap, x, y)
    local text = string.format("%.1f, %.1f", x * 100, y * 100)
    local here = M.plain(C_Map.GetBestMapForUnit("player"))
    local name = uiMap ~= here and mapName(uiMap)
    return name and (name .. " " .. text) or text
end

function M.buildCursor()
    plate = M.overlay:CreateTexture(nil, "OVERLAY", nil, 6)
    plate:SetColorTexture(0, 0, 0, 0.6)
    label = M.overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetDrawLayer("OVERLAY", 7)
    label:SetPoint("BOTTOM", M.overlay, "BOTTOM", 0, 18)
    plate:SetPoint("TOPLEFT", label, "TOPLEFT", -4, 3)
    plate:SetPoint("BOTTOMRIGHT", label, "BOTTOMRIGHT", 4, -3)
    label:Hide()
    plate:Hide()
    M.cursorLabel = label

    -- The own waypoint: a gold diamond with a dark edge.
    flag = CreateFrame("Frame", nil, M.overlay)
    flag:SetSize(16, 16)
    flag:SetFrameLevel(M.overlay:GetFrameLevel() + 4)
    local edge = flag:CreateTexture(nil, "ARTWORK")
    edge:SetSize(13, 13)
    edge:SetPoint("CENTER", flag, "CENTER", 0, 0)
    edge:SetColorTexture(0, 0, 0, 0.9)
    edge:SetRotation(math.pi / 4)
    local fill = flag:CreateTexture(nil, "OVERLAY")
    fill:SetSize(9, 9)
    fill:SetPoint("CENTER", flag, "CENTER", 0, 0)
    fill:SetColorTexture(1, 0.82, 0.2, 1)
    fill:SetRotation(math.pi / 4)
    flag:Hide()
    M.waypointFlag = flag
    M.buildPing()
end

-- Clears the addon's waypoint; with none, the game's own pin set on the world map, so Ctrl + right click always clears one.
function M.clearWaypoint(quiet)
    local point = M.waypoint
    M.waypoint = nil
    if not point then
        if C_Map.HasUserWaypoint and M.plain(C_Map.HasUserWaypoint()) and C_Map.ClearUserWaypoint then
            C_Map.ClearUserWaypoint()
            if not quiet then M.print("waypoint cleared") end
        end
        return
    end
    if point.native and C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
    if type(point.tomtom) == "table" and TomTom and TomTom.RemoveWaypoint then
        pcall(TomTom.RemoveWaypoint, TomTom, point.tomtom)   -- gone already when TomTom cleared it on arrival
    end
    if not quiet then M.print("waypoint cleared") end
end

-- TomTom when it is on: it draws its own arrow and marks. Otherwise the game's own waypoint where it allows one, and a mark
-- of the addon's own on the map.
function M.setWaypointAtCursor()
    local north, west = M.cursorWorld()
    local uiMap, x, y
    if north then uiMap, x, y = M.mapPointAt(north, west) end
    if not uiMap then
        M.print("no zone map here for a waypoint")
        return
    end
    local text = M.pointText(uiMap, x, y)
    M.clearWaypoint()
    if TomTom and TomTom.AddWaypoint then
        -- Its uid is kept, so Ctrl + right click removes it again.
        local uid = TomTom:AddWaypoint(uiMap, x, y, { title = text, from = M.TITLE })
        M.waypoint = { map = M.map, north = north, west = west, text = text, tomtom = uid }
        M.print("TomTom waypoint " .. text .. " (Ctrl + right click: clear)")
        return
    end
    local native = false
    if C_Map.SetUserWaypoint and UiMapPoint and C_Map.CanSetUserWaypointOnMap
        and M.plain(C_Map.CanSetUserWaypointOnMap(uiMap)) then
        native = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(uiMap, x, y))
        if native and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        end
    end
    M.waypoint = { map = M.map, north = north, west = west, text = text, native = native }
    M.print("waypoint " .. text .. " (Ctrl + right click: clear)")
end

-- A ping on the dragged or far zoomed map. The game pings by an offset from you on its own frame, in that frame's units at
-- its current zoom, so the world spot is turned into that offset; the group sees it on their maps. The game's frame is clear
-- here, so the addon draws its own ring at the spot.
local PING_SECONDS = 1.5
local ping

function M.pingAtCursor()
    local north, west = M.cursorWorld()
    if not north or not M.known then return false end
    local radius = M.nativeRadius
    local width = Minimap:GetWidth()
    if radius and radius > 0 and width and width > 0 then
        local gameScale = width / (2 * radius)
        pcall(Minimap.PingLocation, Minimap, (M.playerWest - west) * gameScale, (north - M.playerNorth) * gameScale)
    end
    M.showRing(north, west)
    return true
end

-- The ring at a world point; shared spots get it in every mode, as the game shows nothing for them. name, when given,
-- stands under the ring.
function M.showRing(north, west, everywhere, name)
    if ping then
        ping.north, ping.west, ping.age, ping.everywhere = north, west, 0, everywhere
        ping.name:SetText(name or "")
        ping.name:SetShown(name ~= nil)
    end
    M.pingSpot = { north = north, west = west }
end

function M.buildPing()
    ping = CreateFrame("Frame", nil, M.overlay)
    ping:SetSize(40, 40)
    ping:SetFrameLevel(M.overlay:GetFrameLevel() + 5)
    ping.ring = ping:CreateTexture(nil, "OVERLAY")
    ping.ring:SetPoint("CENTER", ping, "CENTER", 0, 0)
    ping.ring:SetTexture(M.ROUND_FILE)
    ping.ring:SetVertexColor(0.4, 1, 0.5, 1)
    ping.core = ping:CreateTexture(nil, "OVERLAY", nil, 1)
    ping.core:SetSize(8, 8)
    ping.core:SetPoint("CENTER", ping, "CENTER", 0, 0)
    ping.core:SetTexture(M.ROUND_FILE)
    ping.core:SetVertexColor(1, 1, 1, 1)
    ping.name = ping:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ping.name:SetPoint("TOP", ping, "CENTER", 0, -12)
    ping.name:SetShadowOffset(1, -1)
    ping.name:Hide()
    ping:Hide()
    M.pingRing = ping
end

function M.pinging() return ping ~= nil and ping.age ~= nil end

function M.updatePing(elapsed)
    if not ping or not ping.age then return end
    ping.age = ping.age + (elapsed or 0)
    local show = ping.age < PING_SECONDS and M.viewNorth ~= nil
    if show then
        local dx, dy = M.screenOffset(ping.north, ping.west, M.viewNorth, M.viewWest, M.scale)
        show = M.inside(dx, dy, 4) and (ping.everywhere or not M.covers(dx, dy))
        if show then
            local t = (ping.age % 0.75) / 0.75   -- two waves
            ping.ring:SetSize(8 + 30 * t, 8 + 30 * t)
            ping.ring:SetAlpha(1 - t)
            ping:ClearAllPoints()
            ping:SetPoint("CENTER", M.overlay, "CENTER", dx, dy)
        end
    end
    if ping.age >= PING_SECONDS then ping.age = nil end
    ping:SetShown(show and true or false)
end

-- ---- a spot for the group ------------------------------------------------------------------------------------------

-- The group's chat channel, or nil out of a group.
function M.groupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and M.plain(IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) then return "INSTANCE_CHAT" end
    if M.plain(IsInRaid()) then return "RAID" end
    if IsInGroup and M.plain(IsInGroup()) then return "PARTY" end
    return nil
end

-- Alt + click: the game's map pin at the spot, its link and the place in words to the group's chat. A click on the link
-- sets that pin for whoever got it. Out of a group, the message goes into the chat line, ready to send anywhere.
function M.shareSpotAtCursor()
    local north, west = M.cursorWorld()
    local uiMap, x, y
    if north then uiMap, x, y = M.mapPointAt(north, west) end
    if not uiMap then
        M.print("no zone map here to share")
        return nil
    end
    local name = mapName(uiMap)
    local text = string.format("%.1f, %.1f", x * 100, y * 100)
    text = name and (name .. " " .. text) or text
    local link
    if C_Map.SetUserWaypoint and UiMapPoint and C_Map.CanSetUserWaypointOnMap
        and M.plain(C_Map.CanSetUserWaypointOnMap(uiMap))
        and pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(uiMap, x, y)) then
        if M.waypoint and M.waypoint.native then M.waypoint = nil end   -- the game holds one pin: it is the shared one now
        if C_Map.GetUserWaypointHyperlink then link = M.plain(C_Map.GetUserWaypointHyperlink()) end
    end
    local message = link and (link .. " " .. text) or text
    M.showRing(north, west, true)
    local channel = M.groupChannel()
    if channel and pcall(SendChatMessage, message, channel) then
        if PlaySound and SOUNDKIT and SOUNDKIT.UI_MAP_WAYPOINT_CHAT_SHARE then PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_CHAT_SHARE) end
        return message, channel
    end
    local insert = ChatEdit_InsertLink or (ChatFrameUtil and ChatFrameUtil.InsertLink)
    if not (insert and insert(message)) then
        local open = ChatFrame_OpenChat or (ChatFrameUtil and ChatFrameUtil.OpenChat)
        if open then open(message) end
    end
    return message, nil
end

-- The game's own map pin as a world point of the current map, when the addon set none: one from a link a group member
-- sent, or from the world map. The tiles mode shows it, as the game's frame is clear there.
local pinKey, pinPoint
local function gamePin()
    if not (C_Map.HasUserWaypoint and M.plain(C_Map.HasUserWaypoint())) then pinKey, pinPoint = nil, nil return nil end
    local pin = C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()
    if not pin or not C_Map.GetWorldPosFromMapPos then return nil end
    local uiMap, position = M.plain(pin.uiMapID), pin.position
    local px, py = position and M.plain(position.x), position and M.plain(position.y)
    if not uiMap or not px or not py then return nil end
    local key = uiMap .. ":" .. px .. ":" .. py
    if key ~= pinKey then
        pinKey, pinPoint = key, nil
        local ok, continent, world = pcall(C_Map.GetWorldPosFromMapPos, uiMap, position)
        continent, world = ok and M.plain(continent), ok and M.plain(world)
        local north, west = world and M.plain(world.x), world and M.plain(world.y)
        if continent and north and west then pinPoint = { map = continent, north = north, west = west, native = true } end
    end
    return pinPoint
end

-- Every frame, but the coordinates are read again only when the cursor or the map moved, and the waypoint's mark only
-- when the map moved or the waypoint changed (ADR 0180).
local cursorX, cursorY, overBefore, waypointBefore, gamePinBefore
local labelText = false   -- false: never set; else what was shown, and where
local labelLift = 0
local function updateLabel()
    -- Over the lower badge of the gilded look (Chrome.lua) the line rises above it.
    local lift = M.badgeLift and M.badgeLift() or 0
    if lift ~= labelLift then
        labelLift = lift
        label:ClearAllPoints()
        label:SetPoint("BOTTOM", M.overlay, "BOTTOM", 0, 18 + lift)
    end
    local x, y = GetCursorPosition()
    local over = M.overlay:IsMouseOver()
    if x == cursorX and y == cursorY and over == overBefore and M.layoutDue == false then return end
    cursorX, cursorY, overBefore = x, y, over
    local text
    if M.db().cursorCoords and not M.combatHidden then
        local north, west = M.cursorWorld()
        local uiMap, px, py
        if north then uiMap, px, py = M.mapPointAt(north, west) end
        if uiMap then text = M.pointText(uiMap, px, py) end
    end
    -- With the gilded look's badges on, the coordinates go on their own badge at the frame's bottom left (Chrome.lua).
    local key = (text or "") .. (M.cursorBadgeOn and M.cursorBadgeOn() and "|badge" or "")
    if key == labelText then return end
    labelText = key
    local badge = M.showCursorBadge and M.showCursorBadge(text) or false
    label:SetText(text or "")
    label:SetShown(text ~= nil and not badge)
    plate:SetShown(text ~= nil and not badge)
end

function M.updateCursor(elapsed)
    M.updatePing(elapsed)
    updateLabel()
    local hasGamePin = C_Map.HasUserWaypoint and M.plain(C_Map.HasUserWaypoint()) or false
    if M.layoutDue == false and M.waypoint == waypointBefore and hasGamePin == gamePinBefore then return end
    waypointBefore, gamePinBefore = M.waypoint, hasGamePin

    local point = M.waypoint
    if point and type(point.tomtom) == "table" and TomTom and TomTom.IsValidWaypoint then
        local ok, valid = pcall(TomTom.IsValidWaypoint, TomTom, point.tomtom)
        if ok and not valid then M.waypoint, point = nil, nil end   -- removed in TomTom itself, or reached
    end
    if point and M.known and point.map == M.map
        and M.distance(M.playerNorth, M.playerWest, point.north, point.west) <= ARRIVED_YARDS then
        M.print("waypoint reached")
        M.clearWaypoint(true)
        point = nil
    end
    -- TomTom draws its own mark, which Marks.lua carries onto the tiles: the diamond is only for the addon's own waypoint and
    -- the game's map pin (a shared spot), which may stand beside a TomTom one.
    if point and point.tomtom then point = nil end
    point = point or gamePin()
    M.flagPoint = point   -- for the arrow on the map's edge (Extras.lua)
    -- While the game draws, it shows its own waypoint; the addon's mark is for the tiles, or where the game has none.
    local show = point and point.map == M.map and M.viewNorth
    if show then
        local dx, dy = M.screenOffset(point.north, point.west, M.viewNorth, M.viewWest, M.scale)
        show = M.inside(dx, dy, 6) and not (point.native and M.covers(dx, dy))
        if show then
            flag:ClearAllPoints()
            flag:SetPoint("CENTER", M.overlay, "CENTER", dx, dy)
        end
    end
    flag:SetShown(show and true or false)
end
