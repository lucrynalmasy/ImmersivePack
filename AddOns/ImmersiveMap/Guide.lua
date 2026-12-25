-- ImmersiveMap: Polestar's pins and route over the whole map.
local M = ImmersiveMap

-- Polestar lays its marks out on the game's own minimap, whose square stands in the middle of the wide map. A target past
-- that square was parked on the square's rim, in the middle of ours, and the route's dots stopped there (LUCRYN,
-- 2026-12-24, Westfall); on the far zoom, where the square is clear, both were gone. So:
--   the pins Polestar keeps in sight from afar (its "edge" layers: the guide's target, While you're here, your corpse)
--   are drawn here on their own spot, or on the map's edge toward it, and Polestar's own copy goes clear meanwhile;
--   the route is drawn over the whole map. Polestar's own frame for it rests, so it is not worked out twice.
-- Only read and called, with Polestar's own painters (Pins.BuildLook, ApplyLook; RouteLines.NewCanvas, Look, Paint), so
-- the look and the settings stay Polestar's. Without one of them (another version), Polestar's marks stay as they are.

local PINS_SECONDS = 0.5      -- which pins Polestar shows is asked this often, and at once when it sets a layer
local MARGIN = 5
local REACH, BESIDE = 60, 22  -- Polestar's own: how near its walk you are on it, and how far beside it you still are
local GOAL_GAP = 10           -- the dots keep clear of the pin at the route's end
local MOST_STROKES = 600

local failed = {}   -- part -> why it was given up for this session

local function able(part, ...)
    if failed[part] then return false end
    for i = 1, select("#", ...) do
        if type((select(i, ...))) ~= "function" then return false end
    end
    return true
end

local function setting(key)
    if type(Polestar.Get) ~= "function" then return nil end
    return Polestar.Get(key)
end

-- ---- the pins -------------------------------------------------------------------------------------------------------

local edgeLayers = {}   -- Polestar's layers whose pins stay in sight from afar
local hooked = false
local asked, frames = PINS_SECONDS, {}
local parked = {}       -- Polestar's frames that are clear now -> the pin they showed
local copies = {}
local spots = setmetatable({}, { __mode = "k" })   -- pin -> { map, north, west }

local function hookLayers()
    local pins = type(Polestar) == "table" and Polestar.Pins
    if hooked or type(pins) ~= "table" or type(pins.SetLayer) ~= "function" then return end
    hooked = true
    hooksecurefunc(pins, "SetLayer", function(name, _, opts)
        if type(name) ~= "string" then return end
        edgeLayers[name] = type(opts) == "table" and opts.edge == true and opts.minimap ~= false or nil
        asked = PINS_SECONDS
        if edgeLayers[name] then M.wake() end
    end)
end
hookLayers()   -- Polestar loads before this addon (OptionalDeps), and sets its layers after the login

local function spotOf(pin)
    local spot = spots[pin]
    if spot == nil then
        local map, north, west = pin.c, pin.wx, pin.wy
        if not (map and north and west) and Polestar.Compat and pin.map and pin.x and pin.y then
            map, north, west = Polestar.Compat.MapToWorld(pin.map, pin.x, pin.y, pin.f)
        end
        spot = map and north and west and { map = map, north = north, west = west } or false
        spots[pin] = spot
    end
    return spot
end

local function park(frame, pin)
    parked[frame] = pin
    if frame:GetAlpha() > 0 then frame:SetAlpha(0) end
    if frame:IsMouseEnabled() then frame:EnableMouse(false) end
end

local function unpark(frame)
    local pin = parked[frame]
    parked[frame] = nil
    frame:SetAlpha(type(frame.fade) == "number" and frame.fade or 1)
    -- A frame Polestar has given to another pin meanwhile got its mouse from it.
    if frame.pin == pin then
        frame:EnableMouse(pin.tooltip ~= nil or pin.onClick ~= nil or pin.onMinimapClick ~= nil)
    end
end

local function forward(script)
    return function(self, ...)
        local source = self.source and self.source:GetScript(script)
        if source then pcall(source, self, ...) end
    end
end

local function copyAt(index)
    local copy = copies[index]
    if not copy then
        copy = CreateFrame("Frame", nil, M.overlay)
        copy:SetFrameLevel(M.overlay:GetFrameLevel() + 5)
        Polestar.Pins.BuildLook(copy)
        copy:EnableMouse(true)
        copy:SetScript("OnEnter", forward("OnEnter"))   -- Polestar's tooltip and clicks, which read .pin and .layer
        copy:SetScript("OnMouseUp", forward("OnMouseUp"))
        copy:SetScript("OnLeave", function() GameTooltip:Hide() end)
        copy:Hide()
        copies[index] = copy
    end
    return copy
end

local function dropCopies(from)
    for i = from, #copies do
        local copy = copies[i]
        if copy:IsShown() then
            if GameTooltip:GetOwner() == copy then GameTooltip:Hide() end
            copy:Hide()
            copy.pin, copy.source, copy.layer = nil, nil, nil
        end
    end
end

local function drawCopy(index, frame, pin, dx, dy, reach)
    local copy = copyAt(index)
    local size = frame.size
    if copy.pin ~= pin or copy.drawnSize ~= size or copy.drawnVersion ~= frame.version then
        copy.pin, copy.drawnSize, copy.drawnVersion, copy.atEdge = pin, size, frame.version, nil
        Polestar.Pins.ApplyLook(copy, pin, size)
    end
    copy.source, copy.layer = frame, frame.layer
    local out = not M.inside(dx, dy, reach)
    local x, y = dx, dy
    if out then x, y = M.edgePointToward(dx, dy, reach + MARGIN) end
    if copy.mapMark and copy.edge then
        -- On the map's edge: the pointer toward the spot, and no rings, as Polestar does it on the rim.
        if copy.atEdge ~= out then
            copy.atEdge = out
            copy.edge:SetShown(out)
            copy.glow:SetShown(not out and pin.glow and true or false)
            copy.mark:SetShown(not out and copy.ringOn and true or false)
        end
        if out and copy.edgeReach then
            local angle = math.atan2(dy, dx)
            copy.edge:SetRotation(angle - math.pi / 2)
            copy.edge:SetPoint("CENTER", copy, "CENTER", math.cos(angle) * copy.edgeReach, math.sin(angle) * copy.edgeReach)
        end
    end
    copy:SetPoint("CENTER", M.overlay, "CENTER", x, y)
    copy:Show()
end

local function askFrames(pins)
    for i = #frames, 1, -1 do frames[i] = nil end
    for name in pairs(edgeLayers) do
        for _, frame in ipairs(pins.GetMinimapFrames(name)) do frames[#frames + 1] = frame end
    end
end

-- Whether Polestar shows this spot itself: past the rim it keeps a pin's width inside.
local function shownByPolestar(dx, dy, reach)
    local half = M.nativeHalf - reach
    if half <= 0 then return false end
    if M.db().shape == "round" then return dx * dx + dy * dy <= half * half end
    return math.abs(dx) <= half and math.abs(dy) <= half
end

local function drawPins(elapsed, on)
    local used = 0
    local pins = on and Polestar.Pins
    if pins then
        asked = asked + elapsed
        if asked >= PINS_SECONDS then
            asked = 0
            askFrames(pins)
        end
        for _, frame in ipairs(frames) do
            local pin = frame.pin
            local name = frame.layer and frame.layer.name   -- a frame may serve another layer by now
            local spot = pin and frame.size and name and edgeLayers[name] and spotOf(pin)
            if spot and spot.map == M.map then
                local dx, dy = M.screenOffset(spot.north, spot.west, M.viewNorth, M.viewWest, M.scale)
                local reach = frame.size * (frame.mapMark and 0.7 or 0.35)
                if not shownByPolestar(dx, dy, reach) then
                    used = used + 1
                    park(frame, pin)
                    drawCopy(used, frame, pin, dx, dy, reach)
                elseif parked[frame] then
                    unpark(frame)
                end
            end
        end
    end
    for frame, pin in pairs(parked) do
        if not on or frame.pin ~= pin then unpark(frame) end
    end
    dropCopies(used + 1)
    M.guidePins = used
end

-- ---- the route ------------------------------------------------------------------------------------------------------

local canvas, strokes
local view = {}
local resting        -- Polestar's own frame while it rests
local first, live    -- the walk you are on, and its first point still ahead
local pace
local laid = {}      -- the view, the route and the look its strokes were laid out for
local SLIDE = 4      -- a step of so many units only slides the canvas
local LOOK_SECONDS = 1   -- Polestar's settings may have changed

local function route()
    if type(Polestar) ~= "table" or type(Polestar.RouteLines) ~= "table" or type(Polestar.RouteStrokes) ~= "table" then return nil end
    local lines, layout = Polestar.RouteLines, Polestar.RouteStrokes
    if not able("route", lines.NewCanvas, lines.Look, lines.Paint, lines.GetPaths, lines.GetMinimapFrame, lines.Shown, lines.Refresh,
        lines.Style, layout.New, layout.Minimap, layout.Live, layout.Flow, Polestar.Get) then return nil end
    return lines, layout
end

local function rest(frame)
    if resting ~= frame then
        resting = frame
        if not frame.immersiveMapHook then
            frame.immersiveMapHook = true
            frame:HookScript("OnShow", function(self) if resting == self then self:Hide() end end)
        end
    end
    if frame:IsShown() then frame:Hide() end
end

local function letGo(lines)
    if canvas and canvas:IsShown() then canvas:Hide() end
    laid.route = nil
    if not resting then return end
    resting = nil
    pcall(lines.Refresh)   -- shows its frame again where there is a route, drawn for where you are now
end

-- The dots walk toward the goal at Polestar's pace; still with its Reduce motion on.
local function phaseOf(lines, layout)
    if lines.Style() ~= "dots" then return 0, false end
    if setting("ui.reduceMotion") then return 0.5, false end
    if not pace then
        local sparkle = Polestar.RouteSparkle
        local style = sparkle and sparkle.Style and sparkle.DEFAULTS and sparkle.Style(function(key) return sparkle.DEFAULTS[key] end)
        pace = style and style.flow and style.spacing and style.flow * style.spacing or (layout.SPACING or 9) / 1.5
    end
    return (GetTime() * pace / (view.spacing or 9)) % 1, true
end

-- The walk you are on starts at you, not where it was planned from.
local function startAtPlayer(paths, layout)
    local path = paths[1]
    if path ~= first then first, live = path, nil end
    view.from = false
    if not (path and path.kind == "walk" and not path.later and M.known) then return end
    local north, west = M.playerNorth, M.playerWest
    local index, nearNorth, nearWest = layout.Live(path, M.map, north, west, nil, REACH)
    if not index or (nearNorth - north) ^ 2 + (nearWest - west) ^ 2 > BESIDE * BESIDE then
        local walk = Polestar.Nav and Polestar.Nav.walk
        local map, aimNorth, aimWest
        if walk and walk.SightAim then map, aimNorth, aimWest = walk.SightAim() end
        if not (map == M.map and aimNorth) and not index and walk and walk.LastAim then map, aimNorth, aimWest = walk.LastAim() end
        if map == M.map and aimNorth then north, west = aimNorth, aimWest end
    end
    live = layout.Live(path, M.map, north, west, live, REACH) or (live and path.c[live] == M.map and live) or nil
    if live then
        view.from, view.fromIndex, view.fromC, view.fromX, view.fromY = true, live, M.map, M.playerNorth, M.playerWest
    end
end

-- Under every mark: Polestar's own pins on the game's square and ours on the overlay; on the far zoom just over the land.
local function layCanvas()
    local far = M.mode == "tiles"
    local strata = far and M.overlay:GetFrameStrata() or Minimap:GetFrameStrata()
    local level = far and math.max(1, M.overlay:GetFrameLevel() - 10) or Minimap:GetFrameLevel() + 3
    if canvas:GetFrameStrata() ~= strata then canvas:SetFrameStrata(strata) end
    if canvas:GetFrameLevel() ~= level then canvas:SetFrameLevel(level) end
end

local guesses, starts = {}, {}
local function drawRoute(on)
    local lines, layout = route()
    if not lines then return end
    local theirs = lines.GetMinimapFrame()
    local paths = lines.GetPaths()
    if not (on and theirs and #paths > 0 and lines.Shown() and setting("nav.minimapPins") and setting("nav.minimapRoute") ~= false) then
        letGo(lines)
        return
    end
    if not canvas then
        canvas = CreateFrame("Frame", nil, M.overlay)
        lines.NewCanvas(canvas)
        strokes = layout.New(MOST_STROKES)
    end
    rest(theirs)
    layCanvas()
    canvas:Show()
    local phase, moving = phaseOf(lines, layout)
    local style = lines.Style()
    local sparkles = style == "sparkle"
    local width, height = M.view:GetWidth(), M.view:GetHeight()
    local shape = M.db().shape
    -- Nothing but you, the dots or both moved: the canvas slides, and the dots go on along the strokes as they lie.
    if laid.route == paths[1] and laid.last == paths[#paths] and laid.count == #paths and laid.style == style and laid.moving == moving
        and laid.scale == M.scale and laid.map == M.map and laid.rotation == M.rotation and laid.width == width and laid.height == height
        and laid.shape == shape and GetTime() - laid.at < LOOK_SECONDS and not sparkles then
        local x, y = M.screenOffset(laid.north, laid.west, M.viewNorth, M.viewWest, M.scale)
        if math.abs(x) <= SLIDE and math.abs(y) <= SLIDE then
            local ok = true
            if moving and phase ~= laid.phase then
                ok = layout.Flow(strokes, phase)
                if ok then lines.Paint(canvas, strokes) laid.phase = phase end
            end
            if ok then
                if x ~= laid.x or y ~= laid.y then
                    laid.x, laid.y = x, y
                    canvas:SetPoint("CENTER", M.view, "CENTER", x, y)
                end
                return
            end
        end
    end
    laid.route, laid.last, laid.count, laid.style, laid.moving = paths[1], paths[#paths], #paths, style, moving
    laid.scale, laid.map, laid.rotation, laid.width, laid.height = M.scale, M.map, M.rotation, width, height
    laid.shape, laid.at, laid.north, laid.west, laid.phase, laid.x, laid.y = shape, GetTime(), M.viewNorth, M.viewWest, phase, 0, 0
    canvas:SetSize(width, height)
    canvas:SetPoint("CENTER", M.view, "CENTER", 0, 0)
    M.routeLaid = (M.routeLaid or 0) + 1   -- for the tests
    view.c, view.x, view.y, view.facing = M.map, M.viewNorth, M.viewWest, M.rotation
    view.radius = math.min(width, height) / 2 / M.scale
    view.square = shape ~= "round"
    view.width, view.height, view.cropX, view.cropY = width, height, 0, 0
    canvas.opacity = lines.Look(view, "minimap", canvas:GetEffectiveScale())
    view.phase, view.record = phase, moving
    startAtPlayer(paths, layout)
    local goal
    for i = #paths, 1, -1 do
        if paths[i].kind ~= "danger" then goal = paths[i] break end
    end
    view.goalC, view.goalRadius = nil, GOAL_GAP
    if goal and goal.n > 0 and not sparkles then view.goalC, view.goalX, view.goalY = goal.c[goal.n], goal.x[goal.n], goal.y[goal.n] end
    local drawn = paths
    if sparkles then
        -- Only the walks with no known way are lines there; the rest twinkles.
        for i = #guesses, 1, -1 do guesses[i] = nil end
        for _, path in ipairs(paths) do if path.guess then guesses[#guesses + 1] = path end end
        drawn = guesses
        if guesses[1] ~= paths[1] then view.from = false end
        local _, runs = lines.GetSparkles("minimap")
        starts[1] = nil
        local nearest = Polestar.RouteSparkle and Polestar.RouteSparkle.Nearest
        if runs and runs[1] and not runs[1].later and nearest and M.known then
            local along, off = nearest(runs[1], M.map, M.playerNorth, M.playerWest)
            if along and off <= REACH then starts[1] = along end
        end
        lines.MinimapSparkles(canvas, runs or {}, starts, M.map, view.x, view.y, view.radius, view.facing, view.square, width, height,
            lines.MinimapSize(), canvas.opacity)
    elseif lines.ClearSparkles then
        lines.ClearSparkles(canvas)
    end
    layout.Minimap(strokes, drawn, view)
    lines.Paint(canvas, strokes)
    M.maskRoute(canvas)
end

-- ---- each run -------------------------------------------------------------------------------------------------------

local function giveUp(part, why)
    failed[part] = tostring(why)
    if part == "pins" then
        for frame in pairs(parked) do pcall(unpark, frame) parked[frame] = nil end
        dropCopies(1)
        M.guidePins = 0
    else
        if canvas then canvas:Hide() end
        if resting then
            resting = nil
            pcall(Polestar.RouteLines.Refresh)
        end
    end
end
M.guideFailures = function() return failed end   -- /imap check and the tests

-- Whether Polestar's route is drawn here (then Route.lua leaves its frame alone).
function M.drawsRoute() return resting ~= nil end
M.guideParts = function() return copies, canvas, strokes, parked end   -- for the tests

function M.updateGuide(elapsed)
    if type(Polestar) ~= "table" then return end
    hookLayers()
    local on = M.drawMarks and M.viewNorth ~= nil and M.map ~= nil and M.scale and M.scale > 0 and not M.combatHidden
        and not (type(Polestar.Hidden) == "function" and Polestar.Hidden()) and true or false
    local pins = Polestar.Pins
    if type(pins) == "table" and able("pins", pins.BuildLook, pins.ApplyLook, pins.GetMinimapFrames) then
        local ok, why = pcall(drawPins, elapsed or 0, on)
        if not ok then giveUp("pins", why) end
    end
    if not failed.route then
        local ok, why = pcall(drawRoute, on)
        if not ok then giveUp("route", why) end
    end
end
