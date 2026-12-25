-- ImmersiveMap: the marks of other addons on the tiles (ADR 0143). Questie, GatherLite and TomTom keep their minimap pins in
-- HereBeDragons with world coordinates, which fit any view. Their frames follow the player, so in the tiles mode they stay
-- out of sight and this file draws a copy of each. A copy is only a picture and takes no mouse; with the cursor over it, the
-- addon's own pin is asked for its tooltip.

local M = ImmersiveMap

local LIBRARIES = { "HereBeDragonsQuestie-Pins-2.0", "HereBeDragons-Pins-2.0" }

-- The pin libraries in use. Questie 12 keeps its own copy of HereBeDragons-Pins as a Questie module ("HBDPins") instead
-- of a LibStub library, so its quest givers, turn-ins and objectives were missing from the far map (bksen on
-- CurseForge, 2026-11-26). The module is looked up until it is there; ImportModule may hand out an empty table early.
local questiePins
local found = {}
local function pinLibraries()
    for i = #found, 1, -1 do found[i] = nil end
    if LibStub and LibStub.GetLibrary then
        for _, name in ipairs(LIBRARIES) do
            local library = LibStub:GetLibrary(name, true)
            if library then table.insert(found, library) end
        end
    end
    if not questiePins and type(QuestieLoader) == "table" and QuestieLoader.ImportModule then
        local ok, module = pcall(QuestieLoader.ImportModule, QuestieLoader, "HBDPins")
        if ok and type(module) == "table" and type(module.minimapPins) == "table" then questiePins = module end
    end
    if questiePins then
        local already = false
        for _, library in ipairs(found) do if library == questiePins then already = true end end
        if not already then table.insert(found, questiePins) end
    end
    return found
end
M.pinLibraries = pinLibraries   -- for the tests

-- Which libraries there are changes only while addons load: looked up once a second.
local LIBRARY_SECONDS = 1
local lookedUp = -LIBRARY_SECONDS
local function libraries()
    local time = GetTime()
    if time - lookedUp >= LIBRARY_SECONDS then
        lookedUp = time
        pinLibraries()
    end
    return found
end
local MAX_MARKS = 400
local LOOK_SECONDS = 1      -- addons reuse their frames, so a look is copied again this often
local MARGIN = 6
local QUESTIE_GLOW = 1.13   -- the size of Questie's glow to its pin

local cleared = {}          -- pins floating on the edge of the game's square inside the map -> their own opacity (clearFloating)
local marks = {}            -- the textures in use or spare
local used = 0
local lookTimer = 0
local hovered               -- the pin whose tooltip shows
local grown = setmetatable({}, { __mode = "k" })   -- pin -> { w, h, setW }: its owner's size and the size it got here
local growTimer = 0

-- The size a pin's addon gave it, before "Icon size" grew it. An addon that sets the size again starts over from there.
function M.pinBaseSize(pin)
    local w, h = pin:GetWidth(), pin:GetHeight()
    local g = grown[pin]
    if g and w and math.abs(w - g.setW) < 0.01 then return g.w, g.h end
    grown[pin] = nil
    return w, h
end

-- "Icon size" for the other addons' pins on the game's own map (the plain and hybrid modes, the default zoom): their
-- frames grow; the game's own marks (tracking, party) have no size of their own and follow only Edit Mode's map size.
-- Once a second, as addons add and reuse pins, and at once when the setting changes. At 100 % there is nothing to grow, so
-- the pins, thousands with Questie, are left alone.
function M.sizeAddonPins(elapsed, now)
    growTimer = growTimer + (elapsed or 0)
    if not now and growTimer < LOOK_SECONDS then return end
    growTimer = 0
    local factor = (M.db().iconSize or 100) / 100
    if factor == 1 and next(grown) == nil then return end
    for _, library in ipairs(libraries()) do
        for pin in pairs(library.minimapPins or {}) do
            local w, h = M.pinBaseSize(pin)
            if w and h and w > 0 and h > 0 then
                if factor == 1 then
                    if grown[pin] then pin:SetSize(w, h) grown[pin] = nil end
                elseif not grown[pin] or grown[pin].setW ~= w * factor then
                    pin:SetSize(w * factor, h * factor)
                    grown[pin] = { w = w, h = h, setW = w * factor }
                end
            end
        end
    end
end

local function markAt(index)
    local mark = marks[index]
    if not mark then
        mark = M.overlay:CreateTexture(nil, "ARTWORK")
        marks[index] = mark
    end
    return mark
end

-- Alpha comes from the pin alone: Questie fades a far pin through the texture, and on this map a far pin is what you look for.
local function copyLook(mark, source, width, alpha)
    mark.source = source
    local atlas = source.GetAtlas and source:GetAtlas()
    if atlas then
        mark:SetAtlas(atlas)
    else
        mark:SetTexture(source:GetTexture())
        mark:SetTexCoord(source:GetTexCoord())
    end
    local r, g, b = source:GetVertexColor()
    mark:SetVertexColor(r or 1, g or 1, b or 1, 1)
    mark:SetBlendMode(source:GetBlendMode() or "BLEND")
    mark:SetAlpha(alpha)
end

-- All the copies hang on this point. A step of a few units only moves the point (slideMarks); the copies themselves are
-- picked and placed again after more than that.
local slider
local SLIDE = 4
local laid = {}   -- the view they were placed for
local slideX, slideY = 0, 0

local function slideMarks()
    if not slider or laid.north == nil or laid.scale ~= M.scale or laid.map ~= M.map or laid.mode ~= M.mode or laid.half ~= M.nativeHalf
        or laid.rotation ~= M.rotation or laid.free ~= M.free or laid.width ~= M.shownRadius then return false end
    local x, y = M.screenOffset(laid.north, laid.west, M.viewNorth, M.viewWest, M.scale)
    if math.abs(x) > SLIDE or math.abs(y) > SLIDE then return false end
    slideX, slideY = x, y
    slider:SetPoint("CENTER", M.overlay, "CENTER", x, y)
    return true
end

local function marksLaid(on)
    if not on then laid.north = nil return end
    laid.north, laid.west, laid.scale, laid.map, laid.mode = M.viewNorth, M.viewWest, M.scale, M.map, M.mode
    laid.half, laid.rotation, laid.free, laid.width = M.nativeHalf, M.rotation, M.free, M.shownRadius
end

local function place(source, width, sublevel, pin, dx, dy, again)
    if used >= MAX_MARKS or not source or not source:IsShown() then return end
    used = used + 1
    local mark = markAt(used)
    if again or mark.source ~= source then
        copyLook(mark, source, width, cleared[pin] or pin:GetAlpha())
        mark:SetDrawLayer("ARTWORK", sublevel)
    end
    if mark.width ~= width then mark:SetSize(width, width) end
    mark:SetPoint("CENTER", slider, "CENTER", dx, dy)
    mark.pin, mark.dx, mark.dy, mark.width = pin, dx, dy, width
    mark:Show()
end

-- An icon anchored to a pin that was never in the game's view has no size of its own yet, and tells the picture's size instead.
local function iconWidth(icon, pinWidth)
    local own = icon and icon:GetWidth()
    if not own or own <= 0 then return pinWidth end
    return math.min(own, pinWidth)
end

-- The libraries float a far pin (floatOnEdge: TomTom's arrow, Questie's tracked quest) on the edge of the game's square,
-- which on a wide map or a far zoom lies inside the map. Such a pin goes clear (clearFloating below) and a copy stands
-- where it belongs: on its spot (drawLibrary), or on the map's own edge toward it. The copy takes the opacity it had.
-- The library's pins near the view and those that float, picked in one go once a second (LOOK_SECONDS) and when the map
-- jumps: Questie holds thousands on a continent, too many to walk on every frame you move.
local nearby = {}   -- library -> { list = { pin, ... }, floats = { pin, ... }, north, west, reach, map }
local PICK_YARDS = 50
local PICK_SLICE = 250   -- pins looked at in one go while the picked ones still do

-- Goes on with the pass through a library's pins for `near.coming`; true when it is through. The library may add and
-- drop pins meanwhile, after which Lua may not find its place again: then the pass starts over.
local function walk(coming, most)
    local north, west, map, reach = coming.north, coming.west, coming.map, coming.reach
    local list, floats, count = coming.list, coming.floats, 0
    for pin, where in next, coming.pins, coming.at do
        if where.instanceID == map then
            local y, x = where.y - north, where.x - west
            if y < reach and y > -reach and x < reach and x > -reach then list[#list + 1] = pin end
            if where.floatOnEdge then floats[#floats + 1] = pin end
        end
        count = count + 1
        if count >= most then coming.at = pin return false end
    end
    return true
end

local function pick(near, most)
    local coming = near.coming
    local ok, through = pcall(walk, coming, most)
    if not ok then near.coming = nil return false end
    if not through then return false end
    near.list, near.floats, near.coming = coming.list, coming.floats, nil
    near.north, near.west, near.reach, near.map, near.pins = coming.north, coming.west, coming.reach, coming.map, coming.pins
    M.pinPicks = (M.pinPicks or 0) + 1   -- for the tests
    return true
end

local function startPick(near, library)
    near.coming = { list = {}, floats = {}, north = M.viewNorth, west = M.viewWest, reach = M.shownRadius * 1.5 + 100,
        map = M.map, pins = library.minimapPins }
end

-- A bit of the pass on each run, so that no single frame pays for thousands of pins; a new one starts once a second.
local function pickOn()
    if not M.viewNorth or not M.shownRadius then return end
    local time = GetTime()
    for _, near in pairs(nearby) do
        if not near.coming and time - near.started >= LOOK_SECONDS and near.library.minimapPins then
            near.started = time
            startPick(near, near.library)
        end
        if near.coming then pick(near, PICK_SLICE) end
    end
end

local function nearPins(library)
    local near = nearby[library]
    if near and near.map == M.map and near.pins == library.minimapPins
        and near.reach >= M.shownRadius * 1.42 + PICK_YARDS
        and math.abs(near.north - M.viewNorth) < PICK_YARDS and math.abs(near.west - M.viewWest) < PICK_YARDS then
        return near
    end
    -- Nothing that still holds: all in one go.
    near = near or { library = library }
    nearby[library] = near
    near.started = GetTime()
    for _ = 1, 3 do
        startPick(near, library)
        if pick(near, 1e6) then return near end
    end
    near.list, near.floats, near.map = {}, {}, nil
    return near
end

local function drawFloating(library, again)
    for _, pin in ipairs(nearPins(library).floats) do
        local where = library.minimapPins[pin]
        if where and where.instanceID == M.map and not pin.hidden then
            local dx, dy = M.screenOffset(where.y, where.x, M.viewNorth, M.viewWest, M.scale)
            if not M.inside(dx, dy, MARGIN) and M.edgePointToward then
                local x, y = M.edgePointToward(dx, dy, MARGIN)
                local width = M.iconSize(M.pinBaseSize(pin) or 16)
                place(pin.texture, width, 1, pin, x, y, again)
                place(pin.icon, iconWidth(pin.icon, width), 1, pin, x, y, again)
            end
        end
    end
end

local function drawLibrary(library, again)
    for _, pin in ipairs(nearPins(library).list) do
        local where = library.minimapPins[pin]
        -- "hidden": both Questie and GatherLite say so when their own filters take a pin away. HereBeDragons's Hide only means
        -- out of the game's view, which is why IsShown of the pin says nothing here.
        if where and where.instanceID == M.map and not pin.hidden then
            -- HereBeDragons: x = west, y = north.
            local dx, dy = M.screenOffset(where.y, where.x, M.viewNorth, M.viewWest, M.scale)
            -- Questie's townsfolk flight master: the map draws the flight point itself, with its discovery.
            if M.inside(dx, dy, MARGIN) and not M.covers(dx, dy, true) and not (M.isFlightIcon(pin.texture) and M.flightPlaceNear(where.y, where.x)) then
                local width = M.iconSize(M.pinBaseSize(pin) or 16)
                place(pin.glowTexture, width * QUESTIE_GLOW, 0, pin, dx, dy, again)
                place(pin.texture, width, 1, pin, dx, dy, again)
                place(pin.icon, iconWidth(pin.icon, width), 1, pin, dx, dy, again)   -- TomTom, GatherLite's fishing
            end
        end
    end
end

-- The pin of the mark under the cursor, the nearest centre wins, and where the cursor is from the map's centre.
local function pinUnderCursor()
    if not M.overlay:IsShown() or not M.overlay:IsMouseOver() then return nil end
    local centreX, centreY = M.overlay:GetCenter()
    if not centreX then return nil end
    local x, y = GetCursorPosition()
    local scale = M.overlay:GetEffectiveScale()
    x, y = x / scale - centreX, y / scale - centreY
    local markX, markY = x - slideX, y - slideY
    local best, bestDistance
    for i = 1, used do
        local mark = marks[i]
        local half = mark.width / 2
        local distance = (markX - mark.dx) ^ 2 + (markY - mark.dy) ^ 2
        if distance <= half * half and (not bestDistance or distance < bestDistance) then best, bestDistance = mark, distance end
    end
    return best and best.pin, x, y
end

-- Another addon's script may fail; that must not stop the map.
local function leave()
    if not hovered then return end
    local onLeave = hovered:GetScript("OnLeave")
    if onLeave then pcall(onLeave, hovered) end
    hovered = nil
end

-- Questie fades a pin far from you to nothing, and its own hover then shows no tooltip; and a pin out of the game's view is
-- hidden by HereBeDragons, so a tooltip it owns never shows. On this map a far pin is what you look for. Questie's tooltip
-- module shows such a pin when given an owner, as Questie does for a hovered patrol path. It lists only the pins HereBeDragons
-- shows, so the pin itself is given as one to list wherever it is.
local function questieFarTooltip(pin)
    if not (pin.miniMapIcon and pin.data and pin.texture and QuestieLoader and QuestieLoader.ImportModule) then return false end
    local _, _, _, alpha = pin.texture:GetVertexColor()
    if alpha ~= 0 and pin:IsShown() then return false end
    local ok, tooltip = pcall(QuestieLoader.ImportModule, QuestieLoader, "MapIconTooltip")
    if not ok or type(tooltip) ~= "table" or not tooltip.ShowOnTooltip then return false end
    pcall(tooltip.ShowOnTooltip, pin, GameTooltip, M.overlay, { pin })
    return true
end

local function hover()
    local pin, x, y
    if M.drawMarks and not M.isPressing() then pin, x, y = pinUnderCursor() end
    if pin == hovered then return end
    leave()
    local onEnter = pin and pin:GetScript("OnEnter")
    if not onEnter then return end
    hovered = pin
    if not questieFarTooltip(pin) then pcall(onEnter, pin) end
    -- The pin itself lies out of sight; a tooltip anchored to it moves next to the copy.
    if GameTooltip:IsShown() and GameTooltip:GetOwner() == pin and GameTooltip:GetAnchorType() ~= "ANCHOR_CURSOR" then
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("BOTTOMLEFT", M.overlay, "CENTER", x + 12, y + 12)
    end
end
M.hoveredPin = function() return hovered end   -- for the tests

-- After the map changes size, the libraries place their pins again. On their own they notice only a move, a zoom or a
-- scale, so Questie's, GatherLite's and TomTom's marks stayed at the old size beside the game's own icons.
function M.replacePins()
    for _, library in ipairs(libraries()) do
        if library.SetMinimapObject then pcall(library.SetMinimapObject, library, library.Minimap) end
    end
end

-- See drawFloating: the libraries' pins that float on the square's edge inside the map go clear, and get their own opacity
-- back once the square shows their spot, the square fills the map, or their library lets them go.
local seenPins = {}
local floatTimer = 0
local FLOAT_SECONDS = 0.25
local activeBefore
local function clearFloating(elapsed)
    local active = M.drawMarks and M.mode ~= "tiles" and M.viewNorth and not M.combatHidden and true or false
    floatTimer = floatTimer + (elapsed or 0)
    if active == activeBefore and floatTimer < FLOAT_SECONDS then return end
    activeBefore = active
    if not active and next(cleared) == nil then return end
    floatTimer = 0
    for pin in pairs(seenPins) do seenPins[pin] = nil end
    if active then
        for _, library in ipairs(libraries()) do
            for _, pin in ipairs(type(library.minimapPins) == "table" and nearPins(library).floats or {}) do
                local where = library.minimapPins[pin]
                if where and where.floatOnEdge and where.instanceID == M.map then
                    local dx, dy = M.screenOffset(where.y, where.x, M.viewNorth, M.viewWest, M.scale)
                    if not M.covers(dx, dy, true) then
                        seenPins[pin] = true
                        local alpha = M.plain(pin:GetAlpha()) or 1
                        -- Its addon may have made it seen again meanwhile: that opacity is the one to give back.
                        if alpha > 0 then
                            cleared[pin] = alpha
                            pin:SetAlpha(0)
                        elseif cleared[pin] == nil then
                            cleared[pin] = alpha
                        end
                    end
                end
            end
        end
    end
    for pin, alpha in pairs(cleared) do
        if not seenPins[pin] then
            pin:SetAlpha(alpha)
            cleared[pin] = nil
        end
    end
end
M.clearFloating = clearFloating
M.clearedPins = function() return cleared end   -- for the tests

-- Runs every frame, but lays the marks again only when the map moved or zoomed, or twice a second when the libraries'
-- pins may have changed (ADR 0180); the hover follows the cursor every frame.
function M.updateMarks(elapsed)
    clearFloating(elapsed)
    local wanted = M.drawMarks and M.viewNorth and not M.combatHidden
    local again = false
    if wanted then
        lookTimer = lookTimer + elapsed
        again = lookTimer >= LOOK_SECONDS
        if again then lookTimer = 0 end
        pickOn()
        if not again and M.marksShown and (M.layoutDue == false or slideMarks()) then
            hover()
            return
        end
        if not slider then
            slider = CreateFrame("Frame", nil, M.overlay)
            slider:SetSize(1, 1)
        end
        slideX, slideY = 0, 0
        slider:SetPoint("CENTER", M.overlay, "CENTER", 0, 0)
    end
    marksLaid(wanted)
    local before = used
    used = 0
    if wanted then
        for _, library in ipairs(libraries()) do
            if library.minimapPins then
                drawLibrary(library, again)
                if M.mode ~= "tiles" then drawFloating(library, again) end
            end
        end
    end
    for i = used + 1, before do marks[i]:Hide() end
    M.marksShown = used
    hover()
end
