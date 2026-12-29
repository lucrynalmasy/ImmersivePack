-- Immersive Map: the game's minimap frame and the three ways the addon shows it:
--   plain  = the game draws the land too: buildings, dungeons, or where the addon has no tiles
--   hybrid = own tiles under the game's frame, centred on you, so the game still draws its nodes, quests and dots
--   tiles  = own tiles over the game's frame: dragged away from you, or zoomed so far out that the game's square would
--            be a speck
-- In the hybrid mode the game's frame is always sized so that its yards match the tiles' (M.fitNative): at the game's own
-- zoom steps it is as high as the map, past them it shrinks with the land. So its marks lie on the right spots at every
-- zoom, and its square never reaches out of the map (Core.lua, the wide shape).

local M = ImmersiveMap

M.mode = "plain"
M.level = 1          -- zoom step: 1 .. levels = the game's zoom, closest first; above that, M.FAR_RADII
M.free = false       -- dragged away from the player
M.known = false      -- the player's position is known
M.nativeRadii = {}   -- yards per game zoom level, as read from the game
M.nativeRadius = nil -- yards from the centre to the edge of the game's own square, now
M.nativeHalf = 0     -- half the game's square, in the view's units; 0 while it is clear (tiles)
M.baseRadius = nil   -- yards from the map's centre to its top edge; M.shownRadius is to its side
M.MIN_NATIVE = 44    -- the game's square is not shown smaller than this, in units
local press          -- the mouse button held on the map: pan, move or resize
local idle, shownBefore = 0, nil

local function zoomLevels() return Minimap:GetZoomLevels() end

-- Radius of a zoom step in yards. A level the game has not shown yet gets a guess from the steps seen in game.
function M.levelRadius(level)
    local levels = zoomLevels()
    if level > levels then return M.FAR_RADII[level - levels] end
    local zoom = levels - level
    return M.nativeRadii[zoom] or 150 - 20 * zoom
end

function M.maxLevel()
    local levels = zoomLevels()
    if (M.hasTiles(M.map) and not M.gameMapOnly()) or M.indoorHere() then return levels + #M.FAR_RADII end
    return levels
end

-- The home zoom (ADR 0254, asked on CurseForge): the step "Zoom back after" and the home button bring the map to. The
-- game's widest by default; a far one where the tiles can show it, else the game's widest (inside, a city's own map).
function M.homeLevel()
    local levels = zoomLevels()
    local waiting = M.db().outsideLevel
    if waiting then return M.indoorLevel(waiting) end   -- indoors, with "Zoom in indoors"
    local level = levels + (tonumber(M.db().homeZoom) or 0)
    return math.max(1, math.min(M.maxLevel(), level))
end

-- The zoom step indoors: the one set, or the one you had outside when that is closer still.
function M.indoorLevel(outside)
    return math.max(1, math.min(outside, zoomLevels() + (tonumber(M.db().indoorStep) or -3), zoomLevels()))
end

-- Whether the home button has something to bring back: a dragged map, a zoom wider than home, or any other zoom when
-- home is a far one. With the game's widest as home a closer zoom is the player's own, as before.
local function awayFromHome()
    local home = M.homeLevel()
    return M.free or M.level > home or (home > zoomLevels() and M.level ~= home)
end

function M.setLevel(level)
    level = math.max(1, math.min(M.maxLevel(), level))
    M.level = level
    M.db().level = level
    local levels = zoomLevels()
    local zoom = level <= levels and levels - level or 0
    if Minimap:GetZoom() ~= zoom then Minimap:SetZoom(zoom) end
    if M.wake then M.wake() end
end

-- A zoom on the tiles glides from the radius shown to the new one. The game's own steps keep its jump: a glide there
-- showed the tiles in place of the game's frame for a moment, which looked worse than the jump (ADR 0196).
local ZOOM_SECONDS = 0.2
local OUT_SECONDS = 1.5   -- the slow way back out after a building (LUCRYN, 2026-12-23: "a slow move back not abrupt")
local glide   -- { from = radius, age = seconds } while a zoom glides; slow = true on the way out of a building
local homing  -- { north, west, age } while the view glides back onto you

local function smooth() return M.db().smoothZoom ~= false end

function M.zoomTo(level)
    local from, before = M.baseRadius, M.level
    glide = nil
    M.setLevel(level)
    local far = before > zoomLevels() or M.level > zoomLevels()
    if from and far and smooth() and M.levelRadius(M.level) ~= from then glide = { from = from, age = 0 } end
end

-- Out of a building: the land widens slowly to the step you had. The game's own zoom follows step by step (slowZoom), so
-- its square and its nodes stay on the land all the way.
local function zoomOutSlowly(level)
    local from = M.baseRadius
    if not (from and smooth()) then M.zoomTo(level) return end
    M.level = math.max(1, math.min(M.maxLevel(), level))
    M.db().level = M.level
    from = math.max(from, M.levelRadius(1))   -- the game shows no less than this outside
    if from >= M.levelRadius(M.level) then M.zoomTo(level) return end
    glide = { from = from, age = 0, slow = true }
end

-- The game's widest step that still lies inside the map at this radius; at the end of the way the step itself.
local function slowZoom(radius)
    if not glide then M.setLevel(M.level) return end
    local levels = zoomLevels()
    for level = math.min(M.level, levels), 1, -1 do
        if level == 1 or M.levelRadius(level) <= radius + 0.01 then
            if Minimap:GetZoom() ~= levels - level then Minimap:SetZoom(levels - level) end
            return
        end
    end
end

function M.wheel(delta)
    idle = 0
    if delta > 0 then M.zoomTo(M.level - 1) elseif delta < 0 then M.zoomTo(M.level + 1) end
end

-- The radius for the tiles: the step's own, or on the way to it, evenly in scale (as the eye sees a zoom).
local function tilesRadius(elapsed)
    local target = M.levelRadius(M.level)
    if not glide then return target end
    glide.age = glide.age + math.min(elapsed or ZOOM_SECONDS, glide.slow and 0.1 or 1)   -- a loading hitch does not skip it
    local t = math.min(1, glide.age / (glide.slow and OUT_SECONDS or ZOOM_SECONDS))
    if t >= 1 or glide.from <= 0 then glide = nil return target end
    if glide.slow then t = t * t * (3 - 2 * t) else t = 1 - (1 - t) * (1 - t) end   -- eases in and out, or only out
    return math.exp(math.log(glide.from) + (math.log(target) - math.log(glide.from)) * t)
end
M.isGliding = function() return glide ~= nil end   -- for the tests
M.slowGlide = function() return glide ~= nil and glide.slow or false end

function M.recentre()
    M.free = false
    M.centerNorth, M.centerWest = nil, nil
    homing = nil
end

-- Back onto you: the dragged view glides there, and is then the game's own again.
local HOME_SECONDS = 0.4
function M.panHome()
    if M.free and M.centerNorth and M.playerNorth and smooth() then
        homing = { north = M.centerNorth, west = M.centerWest, age = 0 }
    else
        M.recentre()
    end
end

local function followHome(elapsed)
    if not homing then return end
    if not M.free or press or not M.playerNorth then homing = nil return end
    homing.age = homing.age + (elapsed or HOME_SECONDS)
    local t = math.min(1, homing.age / HOME_SECONDS)
    if t >= 1 then M.recentre() return end
    t = 1 - (1 - t) * (1 - t)   -- eases out
    M.centerNorth = homing.north + (M.playerNorth - homing.north) * t
    M.centerWest = homing.west + (M.playerWest - homing.west) * t
end
M.isHoming = function() return homing ~= nil end   -- for the tests

-- Whether the map turns with you: the game's own "Rotate Minimap", which the settings here switch too (ADR 0192).
function M.rotating()
    return GetCVar and GetCVar("rotateMinimap") == "1" or false
end

function M.setRotating(on)
    if SetCVar and M.rotating() ~= (on and true or false) then SetCVar("rotateMinimap", on and "1" or "0") end
end

-- Edit Mode keeps its own "Rotate Minimap" in each layout and writes it into rotateMinimap whenever a layout is applied:
-- at every login and when the layout changes (the gamepad UI style has its own). A player's choice here went back to
-- north up after a relog (reported on CurseForge, 0.3.1). So the choice is kept in the addon's settings and put back
-- after Edit Mode; a change made in Edit Mode's own window is taken over as the new choice.
function M.keepRotating()
    local wanted = M.db().rotate
    if wanted ~= nil then M.setRotating(wanted) end
end

function M.rotateChanged()
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then M.db().rotate = M.rotating() end
end

-- Turned only while the game draws the map around you: dragged or zoomed past the game's steps, north stays up.
-- The game redoes its frame when rotateMinimap changes: it shows its compass ring and puts its own round mask back
-- (seen in game 2026-11-17: the map went round, and the turned tiles stayed dark until the shape was chosen again).
-- So on every change the shape, the ring and the tiles are put back as the addon has them.
local wasRotating
function M.applyRotating()
    local now = M.rotating()
    if now == wasRotating then return end
    wasRotating = now
    for _, part in ipairs({ MinimapCompassTexture, MinimapCompassTextureUnderlay, MinimapNorthTag }) do
        if part then part:Hide() part:SetAlpha(0) end
    end
    if M.applyShape then M.applyShape() end
    M.clearTiles()
end

local function readRotation(mode)
    if mode == "tiles" or not M.rotating() then return 0 end
    return M.plain(GetPlayerFacing()) or M.rotation
end

-- The button: back on you, and from a far zoom back to the game's widest. A right click only recentres.
function M.goHome()
    idle = 0
    M.panHome()
    local home = M.homeLevel()
    if M.level > home or (home > zoomLevels() and M.level ~= home) then M.zoomTo(home) end
end

-- Where only the game's own map fits: inside, the game shows the building's own map, which the tiles do not have.
-- Ironforge counts as outdoors (you may mount there), yet the game draws the city's own map, not the mountain above it
-- (reported on Discord 2026-11-15); a dungeon or raid has its own map too. There a far zoom or a drag showed the land
-- outside instead (Tomáš and CurseForge, 2026-11-23). Where the addon has the place's indoor map (Indoor.lua: the
-- cities, dungeons and raids) a far zoom and a drag draw that; elsewhere the map keeps to the game's zoom and stays on you.
function M.gameMapOnly()
    if IsIndoors() or M.CITY_MAPS[M.zoneMap] then return true end
    if IsInInstance then
        local inside, kind = IsInInstance()
        if M.plain(inside) and kind ~= "pvp" and kind ~= "arena" then return true end
    end
    return false
end

-- Where the game's map alone fits, the indoor map the addon can draw there itself (Indoor.lua), or nil.
function M.indoorHere()
    return M.gameMapOnly() and M.indoorPlaces() or nil
end

-- Which way to show the map now.
function M.pickMode()
    M.indoor = M.indoorHere()
    if not M.indoor and (M.gameMapOnly() or not M.hasTiles(M.map)) then return "plain" end
    if M.free then return "tiles" end
    if not M.known and not M.indoor then return "plain" end
    if M.level > zoomLevels() and (M.indoor or not M.nativeFits(M.level)) then return "tiles" end
    -- At the game's own zoom its frame draws the indoor map best, with its blips.
    if M.indoor then return "plain" end
    return "hybrid"
end

function M.applyMode(mode)
    M.mode = mode
    C_Minimap.SetDrawGroundTextures(mode == "plain")
    -- The game turns its own frame when its rotateMinimap is on; the tiles turn with it under the frame (ADR 0192).
    C_Minimap.SetIgnoreRotateMinimap(mode == "tiles")
    M.view:SetShown(M.viewWanted())
    M.applyBackground(mode == "plain")
    if mode == "tiles" then
        -- Over the game's frame and all that other addons hang on it: those follow the player, not this view. Marks.lua copies pins.
        M.setCanvasLayer(M.strataOverMap(), 1)
    else
        M.setCanvasLayer("BACKGROUND", 1)
    end
    if mode == "plain" then M.clearTiles() end
    M.input:SetShown(mode == "tiles")
    M.applyFrameAlpha()
end

-- In the tiles mode the game's frame goes clear too: other addons' marks float on its edge and stick out past the tiles.
-- While another addon has faded the game's frame (M.otherAlpha, Info.lua), its opacity is that addon's: setting it back
-- here made a faded map show (Cinematic, reported on CurseForge 2026-12-09, ADR 0264).
function M.applyFrameAlpha()
    local want = M.mode == "tiles" and 0 or (M.alpha or 1)
    if (M.otherAlpha or 1) < 1 and want > 0 then return end
    M.settingFrameAlpha = true
    Minimap:SetAlpha(want)
    M.settingFrameAlpha = false
end

-- ---- size, shape and place ---------------------------------------------------------------------------------------

-- The screen in UIParent's units, and one screen pixel in them. The game's screen is always 768 units high at scale 1,
-- whatever the monitor, so a UI scale of 768 / 2160 makes one unit one pixel on a 5120 x 2160 screen ("pixel perfect").
function M.screenSize()
    local scale = UIParent:GetEffectiveScale()
    local wide, high
    if GetPhysicalScreenSize then wide, high = GetPhysicalScreenSize() end
    wide, high = M.plain(wide), M.plain(high)
    if not (type(wide) == "number" and type(high) == "number" and wide > 0 and high > 0 and scale > 0) then
        return UIParent:GetWidth(), UIParent:GetHeight(), 1
    end
    local height = 768 / scale
    return height * wide / high, height, height / high
end

local function windowScale()
    return M.window:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

-- A length of the window's own units, made an even number of whole screen pixels: the edges are sharp and the centre,
-- where the game's square hangs, falls between two pixels.
local function evenPixels(length)
    local _, _, pixel = M.screenSize()
    local unit = pixel / windowScale()
    return math.max(2, math.floor(length / unit / 2 + 0.5) * 2) * unit
end

-- The map's width on the screen: the saved one, or more while the mouse is over the map and the setting grows it; never
-- so big that the map with what hangs round it (the frame, the badges and the buttons) does not fit on the screen.
function M.displaySize()
    local db = M.db()
    local size = db.size
    if M.grown then size = size * (1 + (db.hoverGrowBy or 0) / 100) end
    size = math.floor(size + 0.5)
    if M.window then
        local side, top, bottom = M.screenMargins()
        local share = M.isWide() and M.wideShare() or 1
        local screenW, screenH, pixel = M.screenSize()
        screenW, screenH = screenW - 3 * pixel, screenH - 3 * pixel   -- room for the rounding to whole pixels
        local fit = math.min((screenH - top - bottom) / share, screenW - 2 * side) / windowScale()
        if fit > 0 then size = math.min(size, math.floor(fit)) end
    end
    return size
end

-- Whether the game's square would still be worth showing at a far step (M.MIN_NATIVE).
function M.nativeFits(level)
    if not M.view or M.keepsNativeSize() then return false end
    local widest = M.nativeRadii[0] or M.levelRadius(zoomLevels())
    return M.view:GetHeight() * widest / M.levelRadius(level) >= M.MIN_NATIVE
end

-- With other addons' buttons left hanging round the game's square ("Leave them where they are"), the square must keep the
-- map's size or it would pull them in: a far zoom then clears it, as before.
function M.keepsNativeSize()
    return M.buttonMode ~= nil and M.buttonMode() == "game" and not (M.otherCollector and M.otherCollector())
end

-- Sizes the game's square so that its yards match the map's, never bigger than the map is high. The game draws its map
-- at a new size only when the scale changes, and the pin libraries (HereBeDragons) notice a new size only when told, so
-- both follow once the size has settled.
local nativeUnsettled = false
local PINS_SECONDS = 0.15   -- while the size glides the pin libraries place their thousands of pins no more often than this
local pinsDue, pinsPlaced = false, 0
function M.fitNative(now)
    local height = M.window:GetHeight()
    local share = 1
    if M.mode == "hybrid" and M.nativeRadius and M.baseRadius and M.baseRadius > 0 then
        share = math.min(1, M.nativeRadius / M.baseRadius)
        if share > 0.999 then share = 1 end
    end
    local side = height * share
    M.nativeHalf = M.mode == "tiles" and 0 or M.view and M.view:GetHeight() * share / 2 or 0
    local changed = math.abs(Minimap:GetWidth() - side) > 0.01 or math.abs(Minimap:GetHeight() - side) > 0.01
    if changed then
        Minimap:SetSize(side, side)
        nativeUnsettled = true
    end
    if now or (nativeUnsettled and not changed) or (changed and M.slowGlide()) then
        nativeUnsettled = false
        Minimap:SetScale(1.001)
        Minimap:SetScale(1)
        pinsDue = true
    end
    if pinsDue and M.replacePins then
        local time = GetTime()
        if time - pinsPlaced >= PINS_SECONDS or not (M.slowGlide() or M.isGrowing()) then
            pinsDue, pinsPlaced = false, time
            M.replacePins()
        end
    end
end

-- The window at `size` (its width), and the game's square in it.
function M.sizeFrames(size)
    local width, height = M.windowSize(size)
    M.window:SetSize(evenPixels(width), evenPixels(height))
    if M.view and M.noteView then M.noteView() end
    -- The game's square lies whole inside the map: nothing of it to cut from the mouse or from Polestar's pins.
    if Minimap.SetHitRectInsets then Minimap:SetHitRectInsets(0, 0, 0, 0) end
    M.hangWindow()
    M.fitNative(true)
end

-- How much room what hangs round the map (the gilded frame, badges and buttons) needs: at the sides, above and below, in
-- UIParent's units.
function M.screenMargins()
    if M.chromeReach then return M.chromeReach() end
    return 0, 0, 0
end

-- ---- the place on the screen ---------------------------------------------------------------------------------------
-- Kept as whole screen pixels from the nearest corner or edge: { h = "LEFT" | "CENTER" | "RIGHT", v = "BOTTOM" |
-- "CENTER" | "TOP", x, y }. So the map stays where it is put whatever the UI scale is or becomes (a pixel perfect addon
-- sets it only after login), on any screen shape, and a size change grows it away from the corner it sits in.

-- The place of a rectangle given by its left and bottom edge, in UIParent's units.
local function placeOf(left, bottom, width, height)
    local screenW, screenH, pixel = M.screenSize()
    local function side(at, length, whole, low, high)
        local middle = at + length / 2
        if middle < whole / 3 then return low, at end
        if middle > whole * 2 / 3 then return high, whole - at - length end
        return "CENTER", middle - whole / 2
    end
    local h, x = side(left, width, screenW, "LEFT", "RIGHT")
    local v, y = side(bottom, height, screenH, "BOTTOM", "TOP")
    return { h = h, v = v, x = math.floor(x / pixel + 0.5), y = math.floor(y / pixel + 0.5) }
end

-- A place's left and bottom edge for a map of this size, in UIParent's units.
local function edgesOf(place, width, height)
    local screenW, screenH, pixel = M.screenSize()
    local x, y = (tonumber(place.x) or 0) * pixel, (tonumber(place.y) or 0) * pixel
    local left = place.h == "LEFT" and x or place.h == "RIGHT" and screenW - width - x or (screenW - width) / 2 + x
    local bottom = place.v == "BOTTOM" and y or place.v == "TOP" and screenH - height - y or (screenH - height) / 2 + y
    return left, bottom
end

-- The window's size in UIParent's units.
local function windowSpan()
    local scale = windowScale()
    return M.window:GetWidth() * scale, M.window:GetHeight() * scale
end

-- Keeps the map with what hangs round it on the screen, and its edges on whole pixels.
local function clampEdges(left, bottom, width, height)
    local screenW, screenH, pixel = M.screenSize()
    local side, top, low = M.screenMargins()
    left = math.max(side, math.min(left, screenW - side - width))
    bottom = math.max(low, math.min(bottom, screenH - top - height))
    -- Rounded toward the middle of the screen, so that the rounding never takes it over the edge again.
    local function snap(value, middle) return (value < middle and math.ceil(value / pixel - 0.001) or math.floor(value / pixel + 0.001)) * pixel end
    return snap(left, (screenW - width) / 2), snap(bottom, (screenH - height) / 2)
end

-- Puts the window's edges there. UIParent may be narrower than the screen (a 16:9 interface on an ultrawide): its own
-- offset is taken off.
local function hangAt(left, bottom)
    local scale = windowScale()
    local ownScale = UIParent:GetEffectiveScale()
    local parentLeft = (M.plain(UIParent:GetLeft()) or 0)
    local parentBottom = (M.plain(UIParent:GetBottom()) or 0)
    if ownScale <= 0 then return end
    M.window:ClearAllPoints()
    M.window:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", (left - parentLeft) / scale, (bottom - parentBottom) / scale)
end

-- Where the window hangs: the saved place, or the game's own minimap spot, kept on the screen.
function M.hangWindow()
    local window = M.window
    if not window then return end
    local width, height = windowSpan()
    local place = M.db().place
    local left, bottom
    if type(place) == "table" then
        left, bottom = edgesOf(place, width, height)
    else
        -- The top right corner of the game's own 198 x 198 map, so that the map grows to the left and down.
        window:ClearAllPoints()
        window:SetPoint("TOPRIGHT", MinimapCluster, "TOPRIGHT", -19, -44)
        local x, y = window:GetRect()
        if not x then return end
        local scale = windowScale()
        left, bottom = x * scale, y * scale
    end
    hangAt(clampEdges(left, bottom, width, height))
end

-- Moves the map so that its top right corner is at right, top (UIParent's units), as far as the screen allows, and keeps
-- that place. The place kept is where the map really is: dragging past an edge stores nothing extra.
function M.setPlace(right, top)
    local width, height = windowSpan()
    local left, bottom = clampEdges(right - width, top - height, width, height)
    M.db().place = placeOf(left, bottom, width, height)
    M.applyPlace()
end

-- Moves the map by whole screen pixels (the arrows on the settings' Map page).
function M.bumpPlace(dx, dy)
    local left, bottom, width, height = M.window:GetRect()
    if not left then return end
    local scale = windowScale()
    local _, _, pixel = M.screenSize()
    M.setPlace((left + width) * scale + dx * pixel, (bottom + height) * scale + dy * pixel)
end

function M.applySize()
    M.sizeFrames(M.displaySize())
    M.clearTiles()
    M.applyBorder()   -- its corners are sized in units
end

function M.setSize(value)
    local size = math.floor(tonumber(value) or M.db().size)
    M.db().size = math.max(M.MIN_SIZE, math.min(M.MAX_SIZE, size))
    M.applySize()
    return M.db().size
end

function M.applyShape()
    Minimap:SetMaskTexture(M.shapeFile())
    M.applyCanvasShape()
    M.applyStripShape()
end

local SHAPE_KEYS = { square = true, rounded = true, round = true, wide = true }
function M.setShape(shape)
    local db = M.db()
    local was = db.shape
    db.shape = SHAPE_KEYS[shape] and shape or "wide"
    -- Between the wide map and the others the height stays: a wide map made square would else fill half the screen.
    if (was == "wide") ~= (db.shape == "wide") then
        local share = M.wideShare()
        db.size = math.floor(math.max(M.MIN_SIZE, math.min(M.MAX_SIZE, was == "wide" and db.size * share or db.size / share)) + 0.5)
    end
    M.applyShape()
    M.applySize()      -- the window's height follows the shape
    M.applyPlace()
    if M.placeDial then M.placeDial() end   -- the dial stays inside the new shape
    return db.shape
end

-- The wide shape's height, in % of its width.
function M.setWideHeight(value)
    local share = tonumber(value) or M.db().wideHeight or 60
    M.db().wideHeight = math.max(40, math.min(90, math.floor(share / 5 + 0.5) * 5))
    M.applySize()
    M.applyPlace()
    return M.db().wideHeight
end

-- Other addons ask this to place their buttons and pins along the edge of the game's square. Not while another minimap
-- addon runs the map (Options.lua, M.rivalMap): then the answer is its own.
if not (C_AddOns.IsAddOnLoaded("ForeverMinimap") or C_AddOns.IsAddOnLoaded("OpenMiniMap")) then
    function GetMinimapShape()
        return M.db().shape == "round" and "ROUND" or "SQUARE"
    end
end

-- The cluster holds the game's zone text and buttons; it stays just above the corner of a moved map.
local placing
function M.placeCluster()
    if placing or not M.db().place or InCombatLockdown() then return end
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then return end
    local right, top = M.window:GetRight(), M.window:GetTop()
    if not right then return end
    placing = true
    local own = windowScale()
    local scale = MinimapCluster:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local parentLeft, parentBottom = M.plain(UIParent:GetLeft()) or 0, M.plain(UIParent:GetBottom()) or 0
    MinimapCluster:ClearAllPoints()
    MinimapCluster:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", (right * own - parentLeft + 19) / scale,
        (top * own - parentBottom + 44) / scale)
    placing = false
end

-- The window goes to its place, and the game's frame onto the window's centre, as its child.
function M.applyPlace()
    if not M.window then return end
    M.hangWindow()
    M.placeCluster()
    M.adoptMinimap()
    M.anchoringMap = true
    Minimap:ClearAllPoints()
    Minimap:SetPoint("CENTER", M.window, "CENTER", 0, 0)
    M.anchoringMap = nil
end

-- Lays the map out again on the next frame: the UI scale, the screen or Edit Mode's minimap size changed (full), or
-- something hung the game's frame elsewhere than the window's centre (Blizzard's minimap layout, another addon).
local refreshDue, refreshFull
function M.refreshPlace(full)
    if full then refreshFull = true end
    if refreshDue then return end
    refreshDue = true
    C_Timer.After(0, function()
        refreshDue = nil
        local whole = refreshFull
        refreshFull = nil
        if whole then M.applySize() end
        M.applyPlace()
    end)
end

local function mapOffWindow()
    if M.anchoringMap or not M.window then return end
    local point, relative = Minimap:GetPoint(1)
    if Minimap:GetNumPoints() ~= 1 or point ~= "CENTER" or relative ~= M.window then M.refreshPlace() end
end

-- The hooks for M.refreshPlace, once at login.
function M.watchPlace()
    hooksecurefunc(Minimap, "SetPoint", mapOffWindow)
    hooksecurefunc(Minimap, "SetAllPoints", mapOffWindow)
    hooksecurefunc(Minimap, "SetParent", function() if not M.adopting then M.refreshPlace() end end)
    -- With no saved place the window hangs on the cluster: where the cluster goes, it is kept on the screen again.
    hooksecurefunc(MinimapCluster, "SetPoint", function() if not M.db().place then M.refreshPlace() end end)
end

-- Every frame, as cheap as three reads: a UI scale addon sets UIParent's scale without any event, Edit Mode scales the
-- minimap's container, and the window's resolution may change. Whatever it was, the map is laid out again for it.
local scaleSeen, containerSeen, highSeen, wideSeen
local onePixel = 1   -- a screen pixel in the map's units
local function watchScale()
    local scale, own = UIParent:GetEffectiveScale(), M.window:GetEffectiveScale()
    local wide, high
    if GetPhysicalScreenSize then wide, high = GetPhysicalScreenSize() end
    if scale == scaleSeen and own == containerSeen and wide == wideSeen and high == highSeen then return end
    local first = scaleSeen == nil
    scaleSeen, containerSeen, wideSeen, highSeen = scale, own, wide, high
    high = M.plain(high)
    onePixel = type(high) == "number" and high > 0 and own > 0 and 768 / high / own or 1
    if not first then
        M.applySize()
        M.applyPlace()
    end
end

function M.resetPlace()
    local db = M.db()
    db.place = nil
    db.size = M.isWide() and M.WIDE_SIZE or M.DEFAULT_SIZE   -- the wide map's first size is OpenMiniMap's
    M.applySize()
    M.applyPlace()
    if EditModeManagerFrame and C_EditMode and EditModeManagerFrame.layoutInfo then
        C_EditMode.SetActiveLayout(EditModeManagerFrame.layoutInfo.activeLayout)   -- gives the cluster its place back
    end
end

-- Keeps a game frame hidden, or lets it show again (hide = false): the calendar, the dial and the mail indicator are
-- choices on the Strip and Map pages (ADR 0203).
function M.keepHidden(frame, hide)
    if not frame then return end
    if hide == nil then hide = true end
    if not frame.foreverMinimapHook then
        frame.foreverMinimapHook = true
        frame:HookScript("OnShow", function(self) if self.foreverMinimapHidden then self:Hide() end end)
    end
    local was = frame.foreverMinimapHidden
    frame.foreverMinimapHidden = hide
    if hide then frame:Hide() elseif was then frame:Show() end
end
local keepHidden = M.keepHidden

-- The game's round frame and zoom buttons do not fit a resized map, and the strip under it replaces the header:
-- the zone bar, the clock (its addon may load later), the calendar and the day and night dial.
function M.hideGameParts()
    -- The game shows its compass ring again whenever rotateMinimap changes (Rotate with you, ADR 0192): clear, not only hidden.
    for _, part in ipairs({ MinimapCompassTexture, MinimapCompassTextureUnderlay, MinimapNorthTag }) do
        part:Hide()
        part:SetAlpha(0)
    end
    keepHidden(Minimap.ZoomIn)
    keepHidden(Minimap.ZoomOut)
    keepHidden(MinimapCluster.ZoneTextButton)
    keepHidden(MinimapCluster.BorderTop)
    keepHidden(TimeManagerClockButton)
    keepHidden(AddonCompartmentFrame)   -- the "13": ForeverTaskbar and the game's AddOns list open the same things
    -- The magnifier hung on the zone bar. On the map it is at hand and no tile covers it.
    -- It goes next to the home button, wherever that is (M.placeMapButtons, called from M.applyGameParts below).
    local tracking = MinimapCluster.Tracking
    if tracking then tracking.foreverMinimapTaken = true end
    local coords = (M.mapParent or Minimap:GetParent()).PlayerCoords   -- the game's own line would lie under the addon's
    if coords then coords:Hide() end
    Minimap:SetArchBlobRingScalar(0)
    Minimap:SetQuestBlobRingScalar(0)
    Minimap:SetTaskBlobRingScalar(0)
    M.applyGameParts()   -- the calendar, the day and night dial and the game's mail indicator, as chosen
end

-- ---- mouse -------------------------------------------------------------------------------------------------------

local function cursor()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    return x / scale, y / scale
end

-- While a button is held on the map, nothing under the cursor shows a tooltip.
function M.isPressing()
    return press ~= nil
end

local function pressStart(kind, grip)
    if kind ~= "pan" and M.db().locked then return end
    if kind ~= "pan" and M.grown then M.setGrown(false, true) end   -- moving or resizing works on the saved size
    local x, y = cursor()
    press = { kind = kind, x = x, y = y, moved = false, size = M.db().size, width = M.view:GetWidth(),
        share = M.view:GetHeight() / math.max(M.view:GetWidth(), 1),
        right = M.view:GetRight(), top = M.view:GetTop(), north = M.viewNorth, west = M.viewWest, scale = M.scale,
        grip = grip }
end

-- Other addons' pins (HereBeDragons) reread the map's width only when you move or the zoom changes.
local function retellZoom()
    local zoom = Minimap:GetZoom()
    M.retelling = true
    Minimap:SetZoom(zoom > 0 and zoom - 1 or zoom + 1)
    Minimap:SetZoom(zoom)
    M.retelling = false
end

local function onMouseDown(_, button)
    if button == "LeftButton" then pressStart(IsShiftKeyDown() and not M.db().locked and "move" or "pan") end
end

-- A press that did not drag is a click, which the game's frame turns into a ping. With Ctrl it sets a waypoint instead,
-- and a Ctrl + right click clears it. A right click only brings the map back onto you; the middle one is the home button,
-- also while that is hidden (Tomáš, 2026-12-15).
local function onMouseUp(frame, button, gameUp)
    local ctrl = IsControlKeyDown and IsControlKeyDown()
    if button == "RightButton" then
        if ctrl then M.clearWaypoint() else M.panHome() end
    elseif button == "MiddleButton" then
        M.homeClicked()
        M.goHome()
    elseif button == "LeftButton" then
        local clicked = press and not press.moved and press.kind == "pan"
        press = nil
        if clicked and M.waypointArmed then
            M.waypointArmed = nil   -- the "Set a waypoint" entry of the layers menu (Chrome.lua)
            M.setWaypointAtCursor()
        elseif clicked and ctrl then
            M.setWaypointAtCursor()
        elseif clicked and IsAltKeyDown and IsAltKeyDown() then
            M.shareSpotAtCursor()
        elseif clicked and M.mode == "tiles" then
            M.pingAtCursor()   -- the game's frame is clear and centred elsewhere: the addon works out the spot itself
        elseif clicked and gameUp then
            gameUp(frame, button)
        elseif clicked then
            M.pingAtCursor()   -- beside the game's square
        end
    end
end

local function followPress()
    if not IsMouseButtonDown("LeftButton") then
        press = nil
        return
    end
    local x, y = cursor()
    local dx, dy = x - press.x, y - press.y
    if not press.moved and math.abs(dx) < 4 and math.abs(dy) < 4 then return end
    if press.kind == "pan" then
        local canPan = M.indoorHere() or (M.hasTiles(M.map) and not M.gameMapOnly())
        if not canPan or not press.north then return end
        press.moved = true
        M.free = true
        -- The map follows the mouse: dragged to the right, it shows more of the west.
        M.centerWest = press.west + dx / press.scale
        M.centerNorth = press.north - dy / press.scale
    elseif press.kind == "move" then
        press.moved = true
        M.setPlace(press.right + dx, press.top + dy)
    elseif press.kind == "resize" then
        press.moved = true
        local unitsPerSize = press.width / press.size
        -- A wide map is lower than it is wide: a drag up or down changes its height by that much.
        local size = M.setSize(press.size + math.max(press.grip.x * dx, press.grip.y * dy / press.share) / unitsPerSize)
        -- The corner opposite the grip stays where it is, as far as the screen allows.
        local width, height = windowSpan()
        M.setPlace(press.grip.x > 0 and press.right - press.width + width or press.right,
            press.grip.y > 0 and press.top - press.width * press.share + height or press.top)
    end
end

-- A handle of the map (the strip, the badges of the gilded look): a drag moves the map, a right click opens the
-- settings, the chosen click the menu of addon buttons, Shift + click puts your location into chat. onClick: what a
-- plain click does besides.
function M.hookHandle(frame, onClick)
    frame:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then pressStart("move") end end)
    frame:SetScript("OnMouseUp", function(self, button)
        local dragged = press and press.moved
        press = nil
        if M.isMenuClick(button) then
            M.toggleButtonMenu(self)
        elseif button == "RightButton" then
            M.toggleOptions()
        elseif button == "LeftButton" and not dragged and IsShiftKeyDown() then
            M.shareLocation()
        elseif button == "LeftButton" and not dragged and onClick then
            onClick(self)
        end
    end)
end

local function hookMouse()
    local gameUp = Minimap:GetScript("OnMouseUp")
    Minimap:HookScript("OnMouseDown", onMouseDown)
    Minimap:SetScript("OnMouseUp", function(frame, button) onMouseUp(frame, button, gameUp) end)
    Minimap:EnableMouseWheel(true)
    Minimap:SetScript("OnMouseWheel", function(_, delta) M.wheel(delta) end)

    -- In the tiles mode this frame takes the mouse from the game's frame, whose blips are out of sight but still answer.
    M.input:EnableMouse(true)
    M.input:EnableMouseWheel(true)
    M.input:SetScript("OnMouseDown", onMouseDown)
    M.input:SetScript("OnMouseUp", function(frame, button) onMouseUp(frame, button) end)
    M.input:SetScript("OnMouseWheel", function(_, delta) M.wheel(delta) end)

    -- The window takes the mouse beside the game's square: the wide map's sides work like its middle.
    M.window:EnableMouse(true)
    M.window:EnableMouseWheel(true)
    M.window:SetScript("OnMouseDown", onMouseDown)
    M.window:SetScript("OnMouseUp", function(frame, button) onMouseUp(frame, button) end)
    M.window:SetScript("OnMouseWheel", function(_, delta) M.wheel(delta) end)

    -- The strip under the map is its handle.
    M.hookHandle(M.strip, function() if M.overZoneName() then M.openWorldMap() end end)

    for _, grip in ipairs(M.grips) do
        grip:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then pressStart("resize", grip) end end)
        grip:SetScript("OnMouseUp", function()
            local resized = press and press.moved
            press = nil
            if resized then retellZoom() end
        end)
    end
    M.home:SetScript("OnClick", function() M.homeClicked() M.goHome() end)
    M.home:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Back to my position and the home zoom")
        GameTooltip:AddLine("A middle click on the map does the same.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    M.home:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- ---- every frame -------------------------------------------------------------------------------------------------

-- Reads the position; a change of map ends any panning.
local function readPosition()
    local north, west, map, z = M.playerPosition()
    if not north then
        M.known = false
        M.playerNorth, M.playerWest, M.playerZ = nil, nil, nil
        -- In a dungeon or raid the game hides where you are, but says which one it is: its indoor map can still be
        -- looked at from a far zoom or a drag, only without you on it (Tomáš in the Deadmines, 2026-11-24).
        local dungeon = M.dungeonMap()
        if dungeon and dungeon ~= M.map then
            M.recentre()
            M.clearTiles()
            M.map = dungeon
        end
        return
    end
    local moved = map ~= M.map
    if moved then
        M.recentre()
        M.clearTiles()
    end
    M.known, M.map, M.playerNorth, M.playerWest, M.playerZ = true, map, north, west, z
    if moved then M.applyBackground(M.mode == "plain") end   -- each world has its own backdrop
end

-- "Zoom back after": once the mouse has been off the map that long, a dragged, far zoomed or closer zoomed map comes back
-- onto you at the home zoom (the game's widest step unless "Home zoom" says otherwise, ADR 0254). Before 0.2.0 it only
-- undid a closer zoom (ADR 0196).
local function autoZoom(elapsed)
    local seconds = M.db().autoZoom or 0
    local levels = M.homeLevel()
    local away = M.free or M.level ~= levels
    if seconds <= 0 or not away or M.hovering or press or homing then
        idle = 0
        return
    end
    idle = idle + elapsed
    if idle >= seconds then
        idle = 0
        M.panHome()
        if M.level ~= levels then M.zoomTo(levels) end
    end
end

-- The yards from the map's centre to its top edge now. The game's own word for its square counts, and is remembered per
-- zoom step; past the game's steps the radius is the step's own.
local steady = { frames = 0 }
local crossedAgo   -- seconds since you went in or out (zoom in indoors, below)
local function currentRadius(elapsed)
    local told = M.plain(C_Minimap.GetViewRadius())
    local zoom = Minimap:GetZoom()
    if type(told) ~= "number" or told <= 0 then told = nil end
    -- Remembered only once it has stood still: right after a zoom or a door the game still tells the last one's yards.
    if M.mode == "hybrid" and zoom == steady.zoom and told == steady.told then steady.frames = steady.frames + 1
    else steady.zoom, steady.told, steady.frames = zoom, told, 0 end
    if told and M.mode == "hybrid" and steady.frames >= 2 and crossedAgo() > 0.1 then M.nativeRadii[zoom] = told end
    M.nativeRadius = told or M.levelRadius(zoomLevels() - zoom)
    if M.mode == "plain" then
        if glide and glide.slow then glide = nil M.setLevel(M.level) end   -- no land here to glide over
        glide = nil
        return M.nativeRadius
    end
    local slow = glide and glide.slow
    local radius = tilesRadius(elapsed)
    if slow then slowZoom(radius) end   -- counts from the next frame on: the game tells its new radius then
    return radius
end

-- ---- what the game's square shows ------------------------------------------------------------------------------------

-- Whether the game's own frame shows this spot (an offset from the centre): there it draws its marks itself, so the
-- addon draws none. The game's marks fill the square's circle; the pin libraries (HereBeDragons) and Polestar the whole
-- square (exact = true). A mark drawn twice near the corners lies on itself.
function M.covers(dx, dy, exact)
    local half = M.nativeHalf
    if half <= 0 then return false end
    if exact and M.db().shape ~= "round" then return math.abs(dx) <= half and math.abs(dy) <= half end
    half = half * 0.9   -- past this the game shows its arrow on the rim instead of the mark
    return dx * dx + dy * dy <= half * half
end

-- Whether part of the map lies beside the game's square, where the addon's own marks stand in.
function M.marksWanted()
    if M.mode == "tiles" then return true end
    if M.mode == "plain" and not M.indoor then return false end
    return M.viewNorth ~= nil and M.nativeHalf * 2 < math.max(M.view:GetWidth(), M.view:GetHeight()) - 1
end

-- The canvas shows with the tiles, and in the wide shape always: black sides beside the game's own indoor map, or the
-- rest of a city or dungeon the addon has an indoor map of.
function M.viewWanted()
    return M.mode ~= "plain" or M.isWide()
end

-- ---- grow under the mouse ----------------------------------------------------------------------------------------

-- With the setting on, the map grows to the left and down while the mouse is over it: it hangs from its top right
-- corner. A short wait on the way in and out keeps a mouse passing by from making it jump.
-- With Smooth zoom on, the size glides there: only the frame's size each frame, and all that hangs on the size once it
-- has landed (ADR 0196).
local GROW_DELAY, SHRINK_DELAY = 0.2, 0.5
local GROW_SECONDS = 0.15
local hoverTime = 0
local growing   -- { from = size, age = seconds } while the size glides

-- The game builds the inside of a building on its frame anew only while the frame is fully opaque: redrawn at a
-- rest-area opacity of 50 % after the map shrank back, the inn's map stayed blank (Tomáš, 2026-12-04; a zoom nudge at
-- 50 % did not bring it back). So the frame keeps full opacity while it is grown or growing and a moment after the
-- last redraw, and fades to the state's opacity after that (Info.lua, M.stateAlpha).
local REDRAW_HOLD = 0.3
local redrawHold = 0

local function redrawAtSize()
    M.applySize()
    retellZoom()
    redrawHold = REDRAW_HOLD
end

-- The saved size and place once more, a moment after loading: another addon may have sized or moved the map after
-- enterWorld, and Edit Mode may have changed the scale the place was worked out with (reported on CurseForge,
-- 2026-12-10: a bigger map came back small after a reload). Once only, so it never fights another addon.
function M.keepSizeAndPlace()
    if press or M.isGrowing() then return end   -- both end with the right size themselves
    if (M.otherAlpha or 1) < 1 then return end   -- another addon has hidden the map, maybe by shrinking it: its call
    local size = M.displaySize()
    local width, height = M.windowSize(size)
    if math.abs(Minimap:GetScale() - 1) > 0.01 or math.abs(M.window:GetWidth() - evenPixels(width)) > 0.01
        or math.abs(M.window:GetHeight() - evenPixels(height)) > 0.01 then
        redrawAtSize()
    end
    -- Edit Mode may have hung the game's frame back on its own container: it goes back onto the window.
    M.applyPlace()
end

function M.holdsFullAlpha()
    return M.grown or growing ~= nil or redrawHold > 0
end

function M.setGrown(grown, now)
    if (M.grown or false) == grown then return end
    M.grown = grown
    if M.wake then M.wake() end
    hoverTime = 0
    local from = M.window:GetWidth()
    if not now and smooth() and from and from > 0 then
        growing = { from = from, age = 0 }
        return
    end
    growing = nil
    redrawAtSize()
end

local function followGrow(elapsed)
    if not growing then return end
    growing.age = growing.age + (elapsed or GROW_SECONDS)
    local t = math.min(1, growing.age / GROW_SECONDS)
    if t >= 1 then
        growing = nil
        redrawAtSize()
        return
    end
    t = 1 - (1 - t) * (1 - t)   -- eases out
    local size = growing.from + (M.displaySize() - growing.from) * t
    M.sizeFrames(size)   -- the game redraws its frame at a new size only when the scale changes; this does that too
    if M.rideChrome then M.rideChrome() end   -- the round buttons and the lights stay on the frame
end

M.isGrowing = function() return growing ~= nil end   -- for the tests

-- Growing starts only with the mouse near the map's middle (LUCRYN, 2026-12-28: "not just anywhere on the map"), in the
-- share of its width and height set by hoverGrowArea: reaching for a button on the frame leaves the map as it is. Once
-- it has grown, it stays so while the mouse is anywhere on it, on a round button or a badge, or just beside its frame:
-- the buttons stand on the frame, and the outer half of them moved away from the mouse (LUCRYN, 2026-12-29).
local GROWN_PAD = 28   -- from the map's edge: the frame (8) and a bit more
local function mouseGrows()
    local map = M.window or Minimap
    if M.grown then
        return map:IsMouseOver(GROWN_PAD, -GROWN_PAD, -GROWN_PAD, GROWN_PAD) or (M.chromeHovered and M.chromeHovered())
    end
    local out = (1 - math.max(10, math.min(100, tonumber(M.db().hoverGrowArea) or 50)) / 100) / 2
    local x, y = map:GetWidth() * out, map:GetHeight() * out
    return map:IsMouseOver(-y, y, x, -x)
end

local function updateHover(elapsed)
    if redrawHold > 0 then redrawHold = redrawHold - (elapsed or 0) end
    if press then hoverTime = 0 return end   -- a drag keeps the size it started with
    local db = M.db()
    -- Not while another addon has faded the map: one that moves the hidden map under the mouse is not you hovering it.
    local want = db.hoverGrow and not M.combatHidden and (M.otherAlpha or 1) >= 1
        and not InCombatLockdown() and mouseGrows() and true or false
    if want == (M.grown or false) then hoverTime = 0 return end
    hoverTime = hoverTime + (elapsed or 0)
    if hoverTime >= (want and GROW_DELAY or SHRINK_DELAY) then M.setGrown(want) end
end

-- ---- zoom in indoors --------------------------------------------------------------------------------------------------

-- Through a door the map zooms in, and back out to the very step it had when you leave, the far ones too. The game keeps
-- a zoom of its own for inside and one for outside and swaps them at the door, a moment before or after IsIndoors() says
-- so, and tells with MINIMAP_UPDATE_ZOOM: around a crossing that swap is not taken for a zoom of yours (M.onZoomChanged).
local CROSS_SECONDS = 1      -- the game's swap may come this long after the crossing
local CROSS_REST = 0.5       -- standing in a doorway does not make the map jump more often than this
local crossedFor = CROSS_SECONDS   -- seconds since the last crossing
local swapDue = false        -- the game changed its zoom at a door; put right once in or out is settled
local swapped                -- { level = the step before the game changed the zoom itself, age = seconds }
local opaqueWaits = 0

crossedAgo = function() return crossedFor end

local function wantsIndoors()
    return M.db().indoorZoom and M.plain(IsIndoors()) and true or false
end

local function followIndoors(elapsed)
    local db = M.db()
    crossedFor = crossedFor + (elapsed or 0)
    if swapped then
        swapped.age = swapped.age + (elapsed or 0)
        if swapped.age > CROSS_REST then swapped = nil end
    end
    local inside = wantsIndoors()
    if inside == (db.outsideLevel ~= nil) then
        opaqueWaits = 0
        if swapDue then   -- one step into the doorway and back
            swapDue = false
            if not M.slowGlide() then M.setLevel(M.level) end
        end
        return
    end
    if M.savedLevel and M.map then return end   -- just logged in: the saved zoom comes back first
    if db.indoorZoom and crossedFor < CROSS_REST then return end
    -- Just out of a dungeon the game may not say yet where you are: a far step waits for the land it needs.
    if not inside and not M.known and db.outsideLevel > M.maxLevel() and not (IsInInstance and M.plain((IsInInstance()))) then return end
    -- The game draws a building's inside anew only on an opaque frame (see REDRAW_HOLD): a faded map turns solid first.
    if inside and Minimap:GetAlpha() < 0.99 and opaqueWaits < 10 then
        opaqueWaits = opaqueWaits + 1
        redrawHold = REDRAW_HOLD
        return
    end
    opaqueWaits, crossedFor, swapDue = 0, 0, false
    if inside then
        redrawHold = REDRAW_HOLD
        local outside = M.savedLevel or swapped and swapped.level or M.level
        db.outsideLevel = outside
        M.zoomTo(M.indoorLevel(outside))
    else
        local outside = db.outsideLevel
        db.outsideLevel = nil
        if db.indoorZoom then zoomOutSlowly(outside) else M.zoomTo(outside) end
    end
    M.savedLevel, swapped = nil, nil
end

-- The slider: shown at once when you are inside.
function M.setIndoorStep(step)
    M.db().indoorStep = step
    if M.db().outsideLevel then M.zoomTo(M.homeLevel()) end
end

-- ---- what changed since the last frame (ADR 0180) -----------------------------------------------------------------

-- Pins, nodes, places, the group and the route are laid out again only when the view moved, zoomed, changed size or
-- mode, or this often, for what moves on its own (group members, new pins, a learned flight point).
local REFRESH_SECONDS = 1
local SETTLE_SECONDS = 0.25   -- standing still again: the last bit of a pixel
local STEP_PIXELS = 0.4       -- a move smaller than this on the screen is not drawn yet: you could not see it
local seen = {}
local sinceLayout = REFRESH_SECONDS

-- The next frame lays everything out (a setting changed, the tiles were cleared, data was read again).
function M.forceLayout()
    sinceLayout = REFRESH_SECONDS
    if M.wake then M.wake() end
end

local function layoutDue(elapsed)
    sinceLayout = sinceLayout + (elapsed or 0)
    local width, height = M.noteView()
    local yards = STEP_PIXELS * onePixel / (M.scale or 1)
    local function far(a, b) return a ~= b and (not a or not b or math.abs(a - b) >= yards) end
    if far(seen.north, M.viewNorth) or far(seen.west, M.viewWest) or seen.scale ~= M.scale or seen.map ~= M.map
        or seen.mode ~= M.mode or seen.native ~= M.nativeHalf or seen.width ~= width or seen.height ~= height or seen.hidden ~= M.combatHidden
        or seen.free ~= M.free
        or far(seen.playerNorth, M.playerNorth) or far(seen.playerWest, M.playerWest)
        or seen.rotation ~= M.rotation then
        seen.north, seen.west, seen.scale, seen.map, seen.mode = M.viewNorth, M.viewWest, M.scale, M.map, M.mode
        seen.width, seen.height, seen.hidden, seen.free = width, height, M.combatHidden, M.free
        seen.playerNorth, seen.playerWest = M.playerNorth, M.playerWest
        seen.rotation = M.rotation
        seen.native = M.nativeHalf
        sinceLayout = 0
        return true
    end
    local exact = seen.north == M.viewNorth and seen.west == M.viewWest and seen.playerNorth == M.playerNorth
        and seen.playerWest == M.playerWest
    if sinceLayout >= (exact and REFRESH_SECONDS or SETTLE_SECONDS) then
        seen.north, seen.west, seen.playerNorth, seen.playerWest = M.viewNorth, M.viewWest, M.playerNorth, M.playerWest
        sinceLayout = 0
        return true
    end
    return false
end

-- ---- time spent, for /imap perf -------------------------------------------------------------------------------------

local PARTS = { "position", "tiles", "overlay", "pins", "gather", "marks", "guide", "route", "places", "tracked", "quests", "group", "cursor", "extras", "slow" }
local perf   -- { started, frames, [part] = ms } while measuring
local clock = debugprofilestop

local function measure(part, started)
    if not perf then return end
    local now = clock()
    perf[part] = (perf[part] or 0) + now - started
    return now
end

-- Measures for seconds and prints the milliseconds per frame of each part of the tick.
function M.startPerf(seconds)
    if not clock then M.print("this client cannot measure time") return end
    perf = { left = seconds or 10, frames = 0, seconds = seconds or 10 }
    M.print(string.format("measuring for %d s ...", perf.left))
end

local function finishPerf(elapsed)
    if not perf then return end
    perf.left = perf.left - (elapsed or 0)
    if perf.left > 0 then return end
    local total, line = 0, {}
    for _, part in ipairs(PARTS) do
        local ms = (perf[part] or 0) / perf.frames
        total = total + ms
        table.insert(line, string.format("%s %.3f", part, ms))
    end
    M.print(string.format("ms per frame over %d frames: %.3f in all; %s", perf.frames, total, table.concat(line, ", ")))
    M.print(string.format("that is %.2f %% of the time", total * perf.frames / (perf.seconds * 10)))
    perf = nil
end
M.perfParts = PARTS   -- for the tests

-- Not every frame (LUCRYN, 2026-12-23: up to 7 % of the CPU). What your hand or a glide moves runs on every frame; while
-- you walk, or the mouse is on the map, 30 times a second, and 20 while all stands still. M.wake: on the next frame.
local ACTIVE_SECONDS, STILL_SECONDS = 1 / 30, 1 / 20
local waited, awake, active = 0, true, false

function M.wake() awake = true end

local function everyFrame()
    return awake or press or glide or growing or homing or M.rotation ~= 0 or M.savedLevel ~= nil
end

function M.tick(elapsed)
    waited = waited + elapsed
    if perf then perf.frames = perf.frames + 1 end
    if not everyFrame() and waited < (active and ACTIVE_SECONDS or STILL_SECONDS) - 0.002 then
        if shownBefore then
            M.layoutDue = false
            M.updateOverlay()   -- the facing line turns with you on every frame; nothing else in it runs
        end
        return
    end
    awake = false
    local whole = waited
    waited = 0
    local north, west = M.playerNorth, M.playerWest
    M.runTick(whole, elapsed)
    active = north ~= M.playerNorth or west ~= M.playerWest or M.free or M.hovering or M.tilesLoading
        or (M.pinging and M.pinging()) or M.overlay:IsMouseOver()
end

-- elapsed: since the last run; frame: since the last frame, for what glides.
function M.runTick(elapsed, frame)
    local shown = Minimap:IsVisible()
    if shown ~= shownBefore then
        shownBefore = shown
        M.overlay:SetShown(M.overlayWanted())
        if M.dialHolder then M.dialHolder:SetShown(M.overlay:IsShown()) end
        M.strip:SetShown(shown)
        M.edge:SetShown(shown)
        if M.showChrome then M.showChrome() end
        M.view:SetShown(shown and M.viewWanted())
    end
    if not shown then return end

    watchScale()
    local t = perf and clock()
    readPosition()
    if press then followPress() end
    followHome(frame)
    followIndoors(elapsed)
    updateHover(elapsed)
    followGrow(elapsed)
    -- A view dragged away outdoors comes back onto you indoors, where the game's frame (centred on you) is all there is.
    if M.free and M.gameMapOnly() and not M.indoorHere() then M.recentre() end
    local mode = M.pickMode()
    if mode ~= M.mode then M.applyMode(mode) end
    local away = awayFromHome()
    M.away = away   -- the round home button of the gilded look shows only then (Chrome.lua)
    local homeAlpha = away and 1 or 0.6
    if homeAlpha ~= M.homeAlpha then
        M.homeAlpha = homeAlpha
        M.home:SetAlpha(homeAlpha)
    end
    M.updateHome(elapsed, away)

    M.applyRotating()
    M.rotation = readRotation(mode)
    M.baseRadius = currentRadius(frame)
    M.scale = M.view:GetHeight() / (2 * M.baseRadius)
    M.shownRadius = M.view:GetWidth() / (2 * M.scale)
    M.fitNative()
    M.viewNorth = M.free and M.centerNorth or M.playerNorth
    M.viewWest = M.free and M.centerWest or M.playerWest
    if not M.known and not M.free then
        M.viewNorth, M.viewWest = nil, nil
        -- A dungeon: the part the game names you in, else the dungeon's middle.
        if M.indoor then
            local area = M.indoorArea(M.indoor)
            M.viewNorth, M.viewWest = M.indoorCentre(M.indoor, area)
            if not M.viewNorth then M.viewNorth, M.viewWest = M.indoorCentre(M.indoor) end
        end
    end
    M.layoutDue = layoutDue(elapsed)
    M.drawMarks = M.marksWanted()
    t = measure("position", t)
    if M.layoutDue and M.viewNorth and (mode ~= "plain" or (M.indoor and M.isWide())) then
        if M.indoor then
            if M.activeTileCount() > 0 then M.clearTiles() end   -- the land over the rooms goes
            M.drawIndoor(M.indoor, M.viewNorth, M.viewWest, M.playerZ, M.scale)
        else
            if M.indoorDrawn > 0 then M.clearIndoor() end
            M.drawTiles(M.map, M.viewNorth, M.viewWest, M.scale)
        end
    end
    t = measure("tiles", t)

    M.updateOverlay()
    t = measure("overlay", t)
    M.updatePins(elapsed)
    t = measure("pins", t)
    M.updateGather(elapsed)
    t = measure("gather", t)
    M.updateMarks(elapsed)
    M.sizeAddonPins(elapsed)
    t = measure("marks", t)
    M.updateGuide(elapsed)
    t = measure("guide", t)
    M.updateRoute()
    t = measure("route", t)
    M.updatePlaces()
    t = measure("places", t)
    M.updateTracked(elapsed)
    t = measure("tracked", t)
    M.updateQuests(elapsed)
    t = measure("quests", t)
    M.updateGroup(elapsed)
    t = measure("group", t)
    M.updateCursor(elapsed)
    t = measure("cursor", t)
    M.updateExtras(elapsed)
    t = measure("extras", t)
    M.updateButtons(elapsed)
    M.updateTileIndicator(elapsed)
    M.updateLoading(elapsed)
    M.updateSlow(elapsed)
    autoZoom(elapsed)
    measure("slow", t)
    finishPerf(elapsed)
end

function M.onZoomChanged()
    if M.retelling then return end
    local levels, zoom = zoomLevels(), Minimap:GetZoom()
    if M.level > levels and zoom == 0 then return end  -- beyond the game's levels it stays at its widest
    if M.level == levels - zoom or (glide and glide.slow) then return end
    if M.db().indoorZoom then
        if wantsIndoors() ~= (M.db().outsideLevel ~= nil) then swapDue = true return end   -- a crossing: followIndoors sets the zoom
        if crossedFor < CROSS_SECONDS then M.setLevel(M.level) return end   -- the game's swap came after it
        swapped = { level = M.level, age = 0 }                              -- or it comes before
    end
    M.level = levels - zoom
    M.db().level = M.level
end

function M.enterWorld()
    if M.wake then M.wake() end
    M.recentre()
    M.zoneMap = M.plain(C_Map.GetBestMapForUnit("player"))
    M.map = nil
    M.clearTiles()
    M.applyShape()     -- also after other addons that set the mask while loading
    M.applySize()      -- the player's size and place come first: an error in the rest must not cost them
    M.applyPlace()
    M.hideGameParts()
    M.scanPins()
    M.applyButtons()
end

function M.setUpMap()
    hookMouse()
    M.watchPlace()
    M.watchOtherFade()
    hooksecurefunc(MinimapCluster, "SetPoint", M.placeCluster)
    M.level = zoomLevels() - Minimap:GetZoom()
    M.savedLevel = M.db().level
    if type(M.db().stepYards) ~= "table" then M.db().stepYards = {} end
    M.nativeRadii = M.db().stepYards   -- kept, so the first way out of a building after a login is right too
    M.applyBackground(M.mode == "plain")   -- logging in where there is no land to draw changes no mode
end

-- A level past the game's own needs the tiles, so it can come back only once the map is known.
function M.restoreLevel()
    if M.savedLevel and M.map then
        M.setLevel(M.savedLevel)
        M.savedLevel = nil
    end
end
