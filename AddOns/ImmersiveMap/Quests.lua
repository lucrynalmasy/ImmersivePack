-- ImmersiveMap: your quests on the dragged or far zoomed map (ADR 0192). There the game's frame is out of sight, and with
-- it the quest marks and quest areas the game draws on its minimap. The client tells where each quest in the log is on a
-- zone map (C_QuestLog.GetQuestsOnMap); those points become world points, as the flight points do. The areas are drawn by
-- the game's own QuestPOIFrame, laid over the zone's rectangle on the tiles.

local M = ImmersiveMap

local ZONE_MAP, CONTINENT_MAP = 3, 2   -- Enum.UIMapType
local TWIN = { [2521] = 2665, [2665] = 2521 }   -- Zephras Isle has two maps of the same place: its quests may be on either
local ICON_SIZE = 18
local READ_SECONDS = 20                -- objectives move on: read again this often, and at once on a quest event
local MAX_ZONES = 40
local DONE_ICON = "Interface\\GossipFrame\\ActiveQuestIcon"   -- the yellow ?: ready to turn in
local OPEN_ICON = "Interface\\COMMON\\Indicator-Yellow"       -- not done yet
local AREA_FILL = "Interface\\WorldMap\\UI-QuestBlob-Inside"
local AREA_EDGE = "Interface\\WorldMap\\UI-QuestBlob-Outside"

local quests           -- { { id, north, west, done } } of the zones read
local zones            -- { { uiMap, north, west, south, east } }: the zones read and their corners in world yards
local readFor          -- the map (M.map) they were read on
local stale = false     -- a quest event came; read again, at most once a second
local sinceRead = 0
local shownBefore
local icons, areas = {}, {}
local layer            -- holds the areas: over the tiles, under every mark; cuts them off at the map's edge
local holder           -- the layer's scroll child: the areas' parent

local function plain(value) return M.plain(value) end

local function call(fn, ...)
    if not fn then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end

-- The zone you stand in: up the parents of the map you stand on, to a zone or the continent.
local function zoneAround()
    local uiMap = plain(call(C_Map.GetBestMapForUnit, "player"))
    for _ = 1, 6 do
        if not uiMap then return nil end
        local info = call(C_Map.GetMapInfo, uiMap)
        local kind = info and plain(info.mapType)
        if not kind or kind <= ZONE_MAP then return uiMap, kind, info and plain(info.parentMapID) end
        uiMap = info and plain(info.parentMapID)
    end
end

-- A map point (0 .. 1) as a world point on the map you are on, or nil.
local function worldPoint(uiMap, x, y)
    if not x or not y then return nil end
    local continent, world = call(C_Map.GetWorldPosFromMapPos, uiMap, CreateVector2D(x, y))
    if plain(continent) ~= M.map or not world then return nil end
    return plain(world.x), plain(world.y)
end

-- The zone you stand in and the other zones of its continent: far zoomed out the map shows several.
-- Only those that reach into the view and a bit round it are read (M.readQuests): the client builds a list for each.
local childrenOf = {}   -- continent -> its zones, as the client tells them
local cornersOf = {}    -- zone -> { map, north, west, south, east }
local readRound         -- { north, west, half }: the square of yards the read zones cover
local READ_MARGIN = 300

local function corners(uiMap)
    local known = cornersOf[uiMap]
    if known and known.map == M.map then return known end
    local north, west = worldPoint(uiMap, 0, 0)
    local south, east = worldPoint(uiMap, 1, 1)
    if not north or not south then return nil end
    known = { map = M.map, north = north, west = west, south = south, east = east }
    cornersOf[uiMap] = known
    return known
end

local function reaches(box, round)
    return not round or (box.south <= round.north + round.half and box.north >= round.north - round.half
        and box.east <= round.west + round.half and box.west >= round.west - round.half)
end

-- The view has left what was read.
local function leftRead()
    if not readRound then return false end
    local reach = (M.shownRadius or 0) * 1.42
    return math.abs(M.viewNorth - readRound.north) + reach > readRound.half
        or math.abs(M.viewWest - readRound.west) + reach > readRound.half
end

local function zonesToRead()
    local zone, kind, parent = zoneAround()
    if not zone then return {} end
    local list, seen = { zone }, { [zone] = true }
    if TWIN[zone] then list[2], seen[TWIN[zone]] = TWIN[zone], true end
    local continent = kind == CONTINENT_MAP and zone or parent
    local children = continent and childrenOf[continent]
    if continent and not children then
        children = call(C_Map.GetMapChildrenInfo, continent, ZONE_MAP)
        if type(children) == "table" and #children > 0 then childrenOf[continent] = children end
    end
    for _, child in ipairs(type(children) == "table" and children or {}) do
        local id = plain(child.mapID)
        if id and not seen[id] and #list < MAX_ZONES then
            seen[id] = true
            table.insert(list, id)
        end
    end
    return list
end

local function isDone(id)
    return C_QuestLog.IsComplete and call(C_QuestLog.IsComplete, id) == true or false
end

function M.readQuests()
    quests, zones, sinceRead, stale = {}, {}, 0, false
    readFor = M.map
    readRound = M.viewNorth and M.shownRadius
        and { north = M.viewNorth, west = M.viewWest, half = M.shownRadius * 1.5 + READ_MARGIN } or nil
    if not (C_QuestLog and C_QuestLog.GetQuestsOnMap) then return end
    local seen = {}
    for index, uiMap in ipairs(zonesToRead()) do
        local box = corners(uiMap)
        local north, west, south, east
        if box then north, west, south, east = box.north, box.west, box.south, box.east end
        -- The zone you are in always; another one when it reaches into the view.
        local found = (index == 1 or TWIN[uiMap] or box and reaches(box, readRound)) and call(C_QuestLog.GetQuestsOnMap, uiMap)
        local here = false
        for _, entry in ipairs(type(found) == "table" and found or {}) do
            local id = plain(entry.questID)
            if id and not seen[id] then
                local n, w = worldPoint(uiMap, plain(entry.x), plain(entry.y))
                if n and w then
                    seen[id] = true
                    here = true
                    table.insert(quests, { id = id, uiMap = uiMap, north = n, west = w, done = isDone(id) })
                end
            end
        end
        if here and north and south then
            table.insert(zones, { uiMap = uiMap, north = north, west = west, south = south, east = east })
        end
    end
end

function M.questList() return quests or {} end   -- for the tests

-- A quest changed or you moved on: read again on the next frame that needs them.
function M.forgetQuests()
    stale = true
end

local function questTooltip(quest, owner, anchor)
    GameTooltip:SetOwner(owner, anchor)
    GameTooltip:SetText(plain(call(C_QuestLog.GetTitleForQuestID, quest.id)) or ("Quest " .. quest.id), 1, 0.82, 0)
    if quest.done then
        GameTooltip:AddLine("Ready to turn in", 0.3, 1, 0.3)
    else
        local objectives = call(C_QuestLog.GetQuestObjectives, quest.id)
        for _, objective in ipairs(type(objectives) == "table" and objectives or {}) do
            local text = plain(objective.text)
            if text and text ~= "" then
                if objective.finished then GameTooltip:AddLine(text, 0.5, 0.5, 0.5) else GameTooltip:AddLine(text, 1, 1, 1) end
            end
        end
    end
    if M.known then
        GameTooltip:AddLine(M.distance(M.playerNorth, M.playerWest, quest.north, quest.west) .. " yards away", 0.31, 0.7, 0.85)
    end
    GameTooltip:Show()
end

local function showTooltip(icon)
    questTooltip(icon.quest, icon, "ANCHOR_RIGHT")
end

local function iconAt(index)
    local icon = icons[index]
    if icon then return icon end
    icon = CreateFrame("Button", nil, M.overlay)
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetFrameLevel(M.overlay:GetFrameLevel() + 3)   -- with the flight points: under the group's dots and other marks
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

-- One QuestPOIFrame per zone, or false where the client has none.
local function areaAt(index)
    local area = areas[index]
    if area ~= nil then return area or nil end
    if not layer then
        -- A scroll frame cuts what it holds to its rectangle; the shape's mask does not reach a QuestPOIFrame.
        layer = CreateFrame("ScrollFrame", nil, M.view)
        layer:SetPoint("CENTER", M.view, "CENTER")
        layer:EnableMouse(false)
        holder = CreateFrame("Frame", nil, layer)
        holder:SetSize(1, 1)
        call(layer.SetScrollChild, layer, holder)
    end
    local ok, frame = pcall(CreateFrame, "QuestPOIFrame", nil, holder)
    if not ok or not frame or not frame.DrawBlob or not frame.SetMapID then
        areas[index] = false
        return nil
    end
    frame:EnableMouse(false)
    call(frame.SetFillTexture, frame, AREA_FILL)
    call(frame.SetBorderTexture, frame, AREA_EDGE)
    call(frame.SetFillAlpha, frame, 60)
    call(frame.SetBorderAlpha, frame, 200)
    call(frame.SetBorderScalar, frame, 0.5)
    areas[index] = frame
    return frame
end

-- The largest square that the map's shape holds whole: a quest area is cut off at its edge (a square cut, as the
-- shape's own mask does not reach a QuestPOIFrame), so that no area reaches out of a round map.
local function clipSide()
    local width = M.view:GetWidth()
    local shape = M.db().shape
    if shape == "round" then return width / math.sqrt(2) end
    if shape == "rounded" then return width - 2 * M.ROUNDED_RADIUS * width * (1 - 1 / math.sqrt(2)) end
    if shape == "wide" then return width, M.view:GetHeight() end   -- the window itself
    return width
end

local AREA_SECONDS = 0.15
-- The areas lie flat under the marks; the tiles' layer moves with the mode, and the areas with it.
local function layAreas(show)
    local used = 0
    if show then
        for _, zone in ipairs(zones) do
            local area = areaAt(used + 1)
            if not area then break end
            used = used + 1
            local left, top = M.screenOffset(zone.north, zone.west, M.viewNorth, M.viewWest, M.scale)
            local right, bottom = M.screenOffset(zone.south, zone.east, M.viewNorth, M.viewWest, M.scale)
            local width, height = right - left, top - bottom
            area:SetPoint("TOPLEFT", M.view, "CENTER", left, top)
            -- Told apart by more than the rounding of the sums: that alone had every area drawn anew while you walked. While
            -- a zoom or the map's size glides, no more than a few times a second.
            local other = area.zone ~= zone or not area.width or math.abs(area.width - width) > 0.05
                or math.abs(area.height - height) > 0.05
            if other and area.zone == zone and (M.isGliding() or M.isGrowing()) and GetTime() - (area.drawn or 0) < AREA_SECONDS then
                other = false
            end
            if other then
                area:SetSize(width, height)
                area.drawn = GetTime()
                -- Drawn on the next frame: a QuestPOIFrame draws for the size it had when the frame began, so a blob
                -- drawn right after SetSize came out empty until the next read (as the game's QuestBlobPin waits too).
                local ids, key = {}, zone.uiMap
                for _, quest in ipairs(quests) do
                    if not quest.done and quest.uiMap == zone.uiMap then
                        table.insert(ids, quest.id)
                        key = key .. "," .. quest.id
                    end
                end
                if area.key ~= key and #ids > 0 then M.startLoading() end   -- new areas: the edge light runs
                area.zone, area.width, area.height, area.key, area.ids, area.due = zone, width, height, key, ids, true
            end
            area:Show()
        end
        if layer then
            local strata, level = M.view:GetFrameStrata(), M.view:GetFrameLevel() + 3
            if layer.strata ~= strata or layer.level ~= level then
                layer.strata, layer.level = strata, level
                layer:SetFrameStrata(strata)
                layer:SetFrameLevel(level)
            end
            local side, height = clipSide()
            height = height or side
            if layer.side ~= side or layer.high ~= height then
                layer.side, layer.high = side, height
                layer:SetSize(side, height)
                holder:SetSize(side, height)
            end
        end
    end
    for i = used + 1, #areas do
        if areas[i] then areas[i]:Hide() end
    end
    M.questAreasShown = used
end

-- In the tiles mode only (the game draws its own quests otherwise), when the map moved or zoomed or the quests were read
-- again (ADR 0180).
-- Questie puts its own quest pins on the minimap, and this map copies them (ADR 0143): then the marks here would only
-- double them. Its pins now cover the quests well enough that the areas are left off too, unless "Quest areas with
-- Questie" is on (Tomáš, 2026-11-26); without Questie they always show with the quests.
local questieBefore
local function questieShowsQuests()
    local profile = type(Questie) == "table" and type(Questie.db) == "table" and Questie.db.profile
    if type(profile) ~= "table" then return false end
    return profile.enabled ~= false and profile.enableMiniMapIcons ~= false
end

-- The areas laid on the frame before: draw their blobs now that their size holds.
local function drawDueAreas()
    for _, area in ipairs(areas) do
        if area and area.due then
            area.due = nil
            call(area.SetMapID, area, area.zone.uiMap)
            call(area.DrawNone, area)
            for _, id in ipairs(area.ids) do call(area.DrawBlob, area, id, true) end
        end
    end
end

-- The quest whose area lies under the mouse: the client tells it from the blobs a QuestPOIFrame drew, as the world map's
-- quest areas do (asked on CurseForge, 2026-11-17: the areas alone did not say whose they are).
local function questUnderMouse()
    if not M.overlay:IsMouseOver() then return nil end
    if GetMouseFoci then
        local foci = GetMouseFoci()
        if foci and foci[1] and foci[1] ~= M.input and foci[1] ~= M.window then return nil end   -- a mark lies over the area: its own tooltip
    end
    local north, west = M.cursorWorld()
    if not north then return nil end
    for _, area in ipairs(areas) do
        local zone = area and area:IsShown() and not area.due and area.zone
        if zone and area.UpdateMouseOverTooltip and #area.ids > 0 then
            local x = (zone.west - west) / (zone.west - zone.east)
            local y = (zone.north - north) / (zone.north - zone.south)
            if x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                local id = plain(call(area.UpdateMouseOverTooltip, area, x, y))
                if id then
                    for _, quest in ipairs(quests or {}) do
                        if quest.id == id then return quest end
                    end
                end
            end
        end
    end
end

local hovered
local function updateAreaTooltip(show)
    local quest = show and questUnderMouse() or nil
    local catcher = M.input:IsShown() and M.input or M.window   -- what has the mouse there: a tooltip needs a shown owner
    if quest then
        local owner = GameTooltip:GetOwner()
        if owner and owner ~= catcher and GameTooltip:IsShown() then return end
        if quest ~= hovered or not GameTooltip:IsShown() then questTooltip(quest, catcher, "ANCHOR_CURSOR_RIGHT") end
    elseif hovered and GameTooltip:GetOwner() == catcher then
        GameTooltip:Hide()
    end
    hovered = quest
end

-- "Quest names on the map": each quest's title under its point, without the mouse (asked 2026-11-17). They hang on the
-- areas' layer where it is, so a name is cut off at the map's edge as the areas are; with Questie on its pins stand there.
local NAME_WIDTH = 140
local BUBBLE_PAD, BUBBLE_ALPHA = 2, 0.65
local names, nameFrame = {}, nil

local function nameAt(index)
    if not nameFrame then
        nameFrame = CreateFrame("Frame", nil, holder or M.overlay)
        nameFrame:SetAllPoints(M.view)
        nameFrame:EnableMouse(false)
    end
    local label = names[index]
    if label then return label end
    label = nameFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetWordWrap(false)
    label:SetShadowOffset(1, -1)
    label:SetShadowColor(0, 0, 0, 1)
    -- A dark pill behind the name (asked 2026-11-18), so it reads on any ground: two half discs and a band.
    local function piece(l, r)
        local t = nameFrame:CreateTexture(nil, "ARTWORK")
        if l then
            t:SetTexture(M.ROUND_FILE)
            t:SetTexCoord(l, r, 0, 1)
        else
            t:SetColorTexture(1, 1, 1, 1)
        end
        t:SetVertexColor(0, 0, 0, BUBBLE_ALPHA)
        return t
    end
    label.left, label.middle, label.right = piece(0, 0.5), piece(), piece(0.5, 1)
    label.middle:SetPoint("TOPLEFT", label, "TOPLEFT", -2, BUBBLE_PAD)
    label.middle:SetPoint("BOTTOMRIGHT", label, "BOTTOMRIGHT", 2, -BUBBLE_PAD)
    label.left:SetPoint("TOPRIGHT", label.middle, "TOPLEFT", 0, 0)
    label.left:SetPoint("BOTTOMRIGHT", label.middle, "BOTTOMLEFT", 0, 0)
    label.right:SetPoint("TOPLEFT", label.middle, "TOPRIGHT", 0, 0)
    label.right:SetPoint("BOTTOMLEFT", label.middle, "BOTTOMRIGHT", 0, 0)
    names[index] = label
    return label
end

local function showName(label, shown)
    label:SetShown(shown)
    label.left:SetShown(shown)
    label.middle:SetShown(shown)
    label.right:SetShown(shown)
end

-- Zoomed out further than this (yards from the centre to the edge), the names would pile up into an unreadable heap,
-- so they hide; the marks stay (Tomáš, 2026-11-18).
M.QUEST_NAMES_MAX_RADIUS = 1066

local function layNames(list, size)
    local used = 0
    for _, quest in ipairs(list or {}) do
        local dx, dy = M.screenOffset(quest.north, quest.west, M.viewNorth, M.viewWest, M.scale)
        if M.inside(dx, dy, size / 2) then
            quest.title = quest.title or plain(call(C_QuestLog.GetTitleForQuestID, quest.id))
            if quest.title then
                used = used + 1
                local label = nameAt(used)
                if label.title ~= quest.title then   -- measuring a text costs far more than moving it
                label.title = quest.title
                label:SetWidth(NAME_WIDTH)
                label:SetText(quest.title)
                -- Only as wide as the name, so the bubble fits it; a long one is cut at NAME_WIDTH.
                local width
                if label.GetUnboundedStringWidth then width = ({ label:GetUnboundedStringWidth() })[1] else width = ({ label:GetStringWidth() })[1] end
                if type(width) == "number" and width > 0 then label:SetWidth(math.min(NAME_WIDTH, math.ceil(width) + 1)) end
                local textHeight = ({ label:GetStringHeight() })[1]
                local cap = (type(textHeight) == "number" and textHeight > 0 and textHeight or 10) + 2 * BUBBLE_PAD
                label.left:SetWidth(cap / 2)
                label.right:SetWidth(cap / 2)
                end
                if quest.done then label:SetTextColor(0.3, 1, 0.3) else label:SetTextColor(1, 0.82, 0) end
                label:SetPoint("TOP", M.view, "CENTER", dx, dy - size / 2 - BUBBLE_PAD)
                showName(label, true)
            end
        end
    end
    if nameFrame then
        nameFrame:SetFrameStrata(M.view:GetFrameStrata())
        nameFrame:SetFrameLevel(M.view:GetFrameLevel() + 4)
    end
    for i = used + 1, #names do showName(names[i], false) end
    M.questNamesShown = used
    M.questNameLabels = names
end

-- The game draws the quest areas of its own square too. Where the addon's lie under it they would shade twice, so the
-- game's go clear, and come back with the same look as the addon's once it needs them again.
local gameAreasShown = true
local function gameAreas(on)
    if on == gameAreasShown then return end
    gameAreasShown = on
    call(Minimap.SetQuestBlobInsideAlpha, Minimap, on and 60 or 0)
    call(Minimap.SetQuestBlobOutsideAlpha, Minimap, on and 200 or 0)
end
M.gameQuestAreas = function() return gameAreasShown end   -- for the tests

function M.updateQuests(elapsed)
    drawDueAreas()
    updateAreaTooltip(M.drawMarks and M.db().quests and (M.questAreasShown or 0) > 0)
    local show = (M.drawMarks and M.db().quests and M.viewNorth and not M.combatHidden and M.map) and true or false
    sinceRead = sinceRead + (elapsed or 0)
    local read = false
    if show and (readFor ~= M.map or sinceRead >= READ_SECONDS or (stale and sinceRead >= 1)
        or (sinceRead >= 0.5 and leftRead())) then
        M.readQuests()
        read = true
    end
    local questie = questieShowsQuests()
    if not read and M.layoutDue == false and show == shownBefore and questie == questieBefore then return end
    shownBefore, questieBefore = show, questie
    local used = 0
    local size = M.iconSize(ICON_SIZE)
    if show and quests and not questie then
        for _, quest in ipairs(quests) do
            local dx, dy = M.screenOffset(quest.north, quest.west, M.viewNorth, M.viewWest, M.scale)
            if M.inside(dx, dy, size / 2) and not M.covers(dx, dy) then
                used = used + 1
                local icon = iconAt(used)
                if icon.quest ~= quest then
                    icon.quest = quest
                    icon.texture:SetTexture(quest.done and DONE_ICON or OPEN_ICON)
                end
                icon:SetSize(size, size)
                icon:SetPoint("CENTER", M.overlay, "CENTER", dx, dy)
                icon:Show()
            end
        end
    end
    for i = used + 1, #icons do icons[i]:Hide() end
    M.questsShown = used
    local withAreas = show and (not questie or M.db().questAreasWithQuestie) and zones and true or false
    layAreas(withAreas)
    gameAreas(not (withAreas and (M.questAreasShown or 0) > 0))
    local near = (M.shownRadius or 0) <= M.QUEST_NAMES_MAX_RADIUS
    layNames(show and M.db().questNames and near and quests, size)
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_POI_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_ENTERING_WORLD" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function() M.forgetQuests() end)
