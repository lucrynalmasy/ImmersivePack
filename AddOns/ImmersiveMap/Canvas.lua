-- ImmersiveMap: the canvas of map tiles. The tile textures come from the client by FileDataID; the addon carries only
-- their IDs (Tiles.lua). One "world" frame holds the tiles and moves as a whole, so walking moves one anchor per frame.

local M = ImmersiveMap

local view, world, background, mask
local rings = {}               -- the border's textures, from the inside out
local spare, active = {}, {}   -- textures: free ones, and the ones in use by tile key
local laid = {}                -- what the active tiles were laid out for

M.SQUARE_FILE = "Interface\\ChatFrame\\ChatFrameBackground"
M.ROUND_FILE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
M.ROUNDED_FILE = "Interface\\AddOns\\ImmersiveMap\\rounded"   -- 512 x 512, corners of M.ROUNDED_RADIUS
M.ROUNDED_RADIUS = 0.10                                           -- of the map's width
M.CORNER_FILE = "Interface\\AddOns\\ImmersiveMap\\corner"     -- 256 x 256, a quarter disc for the top left corner
-- Both pictures come from tools/MinimapShapes/make_shapes.py.

-- The borders. Each ring is a filled copy of the map's shape, this many units wider on each side, behind the map, with
-- corners that keep the same centre as the map's. From the inside out; the innermost is dark, as it also shows through a
-- see-through map.
local DARK = { 0, 0, 0, 0.9 }
local function ring(width, colour) return { width = width, colour = colour } end
M.BORDERS = {
    { key = "none", rings = {} },
    { key = "thin", rings = { ring(2, DARK) } },
    { key = "thick", rings = { ring(5, DARK) } },
    { key = "gold", rings = { ring(1, DARK), ring(3, { 0.86, 0.66, 0.2, 1 }), ring(1, DARK) } },
    { key = "silver", rings = { ring(1, DARK), ring(3, { 0.72, 0.74, 0.78, 1 }), ring(1, DARK) } },
    { key = "bronze", rings = { ring(1, DARK), ring(3, { 0.62, 0.38, 0.2, 1 }), ring(1, DARK) } },
    { key = "class", rings = { ring(1, DARK), ring(3, "class"), ring(1, DARK) } },
    -- Painted frames (ADR 0204): one picture per shape, art/frame-<paint>-<shape>, a 32 px band round a 960 px opening
    -- on a 1024 px square, stretched over the map and the band, so the band is a 30th of the map's width.
    { key = "brass", paint = "brass", rings = {} },
    { key = "frost", paint = "silver", rings = {} },
    { key = "wood", paint = "wood", rings = {} },
    { key = "garland", paint = "garland", rings = {} },
    -- OpenMiniMap's frame (Chrome.lua): a gold and dark band round the map, its shadow and a soft shade inside.
    { key = "gilded", gilded = true, rings = {} },
}
M.GILDED_REACH = 11   -- how far the gilded band reaches out of the map, in UI units
M.PAINTED_BAND = 1 / 30
local PAINT_PATH = "Interface\\AddOns\\ImmersiveMap\\art\\frame-"
local MAX_RINGS = 3

function M.borderStyle()
    local key = M.db().border
    for _, style in ipairs(M.BORDERS) do
        if style.key == key then return style end
    end
    return M.BORDERS[2]
end

-- How far the border reaches out of the map.
function M.borderWidth()
    local style = M.borderStyle()
    if style.paint then return M.edge:GetWidth() * M.PAINTED_BAND end
    if style.gilded then return M.GILDED_REACH end
    local width = 0
    for _, one in ipairs(M.borderStyle().rings) do width = width + one.width end
    return width
end

local function classColour()
    local _, class = UnitClass("player")
    local colour = M.plain(class) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if colour then return colour.r, colour.g, colour.b, 1 end
    return 0.86, 0.66, 0.2, 1
end

-- The radius of the map's own corners, in UI units.
function M.cornerRadius()
    local shape, width = M.db().shape, M.edge:GetWidth()
    if shape == "round" then return width / 2 end
    if shape == "rounded" then return M.ROUNDED_RADIUS * width end
    return 0
end

-- The corners of a ring: where it sits on the map and which way the quarter disc of M.CORNER_FILE turns.
local CORNERS = {
    { point = "TOPLEFT", x = -1, y = 1, l = 0, r = 1, t = 0, b = 1 },
    { point = "TOPRIGHT", x = 1, y = 1, l = 1, r = 0, t = 0, b = 1 },
    { point = "BOTTOMLEFT", x = -1, y = -1, l = 0, r = 1, t = 1, b = 0 },
    { point = "BOTTOMRIGHT", x = 1, y = -1, l = 1, r = 0, t = 1, b = 0 },
}

-- A ring is cut like a nine slice: four corners from a sharp quarter disc, sized in units, and three bands between them.
-- Stretching one picture of the whole shape made blurred corners on a big map.
local function buildRing(sublevel)
    local one = { corners = {} }
    for _ = 1, 4 do table.insert(one.corners, M.edge:CreateTexture(nil, "BACKGROUND", nil, sublevel)) end
    one.top = M.edge:CreateTexture(nil, "BACKGROUND", nil, sublevel)
    one.middle = M.edge:CreateTexture(nil, "BACKGROUND", nil, sublevel)
    one.bottom = M.edge:CreateTexture(nil, "BACKGROUND", nil, sublevel)
    return one
end

local function band(texture, fromPoint, fromX, fromY, toPoint, toX, toY, length, colour)
    texture:ClearAllPoints()
    if length <= 0 then
        texture:Hide()
        return
    end
    texture:SetPoint("TOPLEFT", M.edge, fromPoint, fromX, fromY)
    texture:SetPoint("BOTTOMRIGHT", M.edge, toPoint, toX, toY)
    texture:SetTexture(M.SQUARE_FILE)
    texture:SetVertexColor(unpack(colour))
    texture:Show()
end

local function layRing(one, out, colour)
    local radius = M.cornerRadius() + out
    local span = M.edge:GetWidth() + 2 * out - 2 * radius   -- the straight part of each side
    local shape = M.db().shape
    local file = (shape == "square" or shape == "wide") and M.SQUARE_FILE or M.CORNER_FILE
    for i, corner in ipairs(CORNERS) do
        local texture = one.corners[i]
        texture:ClearAllPoints()
        texture:SetPoint(corner.point, M.edge, corner.point, corner.x * out, corner.y * out)
        texture:SetSize(radius, radius)
        texture:SetTexture(file)
        texture:SetTexCoord(corner.l, corner.r, corner.t, corner.b)
        texture:SetVertexColor(unpack(colour))
        texture:Show()
    end
    band(one.top, "TOPLEFT", radius - out, out, "TOPRIGHT", out - radius, out - radius, span, colour)
    band(one.middle, "TOPLEFT", -out, out - radius, "BOTTOMRIGHT", out, radius - out, span, colour)
    band(one.bottom, "BOTTOMLEFT", radius - out, radius - out, "BOTTOMRIGHT", out - radius, -out, span, colour)
end

local function hideRing(one)
    for _, texture in ipairs(one.corners) do texture:Hide() end
    one.top:Hide()
    one.middle:Hide()
    one.bottom:Hide()
end

function M.applyBorder()
    if not rings[1] then return end
    local style, out = M.borderStyle(), 0
    for i = 1, MAX_RINGS do
        local wanted = style.rings[i]
        if wanted then
            out = out + wanted.width
            local colour = wanted.colour
            if colour == "class" then colour = { classColour() } end
            layRing(rings[i], out, colour)
        else
            hideRing(rings[i])
        end
    end
    local painted = M.paintedBorder
    if style.paint then
        local width = M.borderWidth()
        painted:ClearAllPoints()
        painted:SetPoint("TOPLEFT", M.edge, "TOPLEFT", -width, width)
        painted:SetPoint("BOTTOMRIGHT", M.edge, "BOTTOMRIGHT", width, -width)
        -- The wide shape has no picture of its own: the square one, stretched to the window.
        local shape = M.db().shape == "wide" and "square" or M.db().shape
        painted:SetTexture(PAINT_PATH .. style.paint .. "-" .. shape)
        painted.file = PAINT_PATH .. style.paint .. "-" .. shape
        painted:Show()
    else
        painted:Hide()
    end
    if M.placeStrip then M.placeStrip() end
    if M.placeLights then M.placeLights() end   -- the Christmas lights follow the border
    if M.layoutChrome then M.layoutChrome(true) end   -- the gilded frame, the badges and the round buttons
end

function M.setBorder(key)
    for _, style in ipairs(M.BORDERS) do
        if style.key == key then M.db().border = key end
    end
    M.applyBorder()
    return M.db().border
end

-- The picture that cuts the addon's own map to its shape. The wide shape is the window's plain rectangle: the view
-- clips it already.
function M.shapeFile()
    local shape = M.db().shape
    if shape == "round" then return M.ROUND_FILE end
    if shape == "rounded" then return M.ROUNDED_FILE end
    return M.SQUARE_FILE
end

-- The window (see M.isWide in Core.lua): the map's visible rectangle. Everything the addon lays over or round the map
-- hangs on it, and the game's frame hangs on its centre. It is a child of the game's own parent of the minimap, so it
-- has the minimap's scale (Edit Mode's minimap size) and shows and hides with it. It draws nothing and clips nothing.
-- It takes the mouse beside the game's square (Map.lua, hookMouse): the wide map's sides, and all round the shrunken
-- square on a far zoom.
function M.buildWindow()
    M.mapParent = Minimap:GetParent() or UIParent
    local window = CreateFrame("Frame", "ImmersiveMapWindow", M.mapParent)
    window:SetFrameStrata(Minimap:GetFrameStrata())
    window:SetFrameLevel(math.max(0, Minimap:GetFrameLevel() - 1))
    window:SetSize(Minimap:GetWidth(), Minimap:GetHeight())
    window:SetPoint("TOPRIGHT", MinimapCluster or UIParent, "TOPRIGHT", -19, -44)   -- until M.applyPlace
    M.window = window
end

-- The game draws its nodes, quest marks and dots only inside the rectangle of the minimap's PARENT (EllesmereUI's
-- notes, on Forever too): under Blizzard's own container, about 215 x 226 units near the game's own spot, a bigger or
-- moved map would lose the nodes outside it. So the window becomes the parent. Not in combat, and again whenever
-- something puts the minimap back (Map.lua, M.watchPlace).
function M.adoptMinimap()
    if not M.window or Minimap:GetParent() == M.window then return true end
    if InCombatLockdown() then return false end
    local strata, level = Minimap:GetFrameStrata(), math.max(Minimap:GetFrameLevel(), M.window:GetFrameLevel() + 1)
    M.adopting = true
    Minimap:SetParent(M.window)
    M.adopting = nil
    Minimap:SetFrameStrata(strata)
    Minimap:SetFrameLevel(level)
    return true
end

function M.buildCanvas()
    if not M.window then M.buildWindow() end
    view = CreateFrame("Frame", "ImmersiveMapView", UIParent)
    view:SetAllPoints(M.window)
    view:SetClipsChildren(true)
    view:Hide()
    M.view = view

    -- The border lies outside the clipped view, on a frame of its own as big as the map.
    M.edge = CreateFrame("Frame", nil, UIParent)
    M.edge:SetAllPoints(M.window)
    M.edge:SetFrameStrata("BACKGROUND")
    M.edge:SetFrameLevel(0)
    for i = 1, MAX_RINGS do rings[i] = buildRing(MAX_RINGS + 1 - i) end   -- inner ones on top
    M.borderRings = rings   -- for the tests
    M.paintedBorder = M.edge:CreateTexture(nil, "BACKGROUND", nil, MAX_RINGS + 2)

    background = view:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(view)
    background:SetColorTexture(0.05, 0.09, 0.14, 1)

    mask = view:CreateMaskTexture()
    mask:SetAllPoints(view)

    world = CreateFrame("Frame", nil, view)
    world:SetSize(1, 1)
    M.canvasWorld = world   -- for the tests
    M.setCanvasLayer("BACKGROUND", 1)
    M.applyCanvasShape()
    M.applyTerrainAlpha()
end

-- The terrain alone goes see-through for a HUD look (gryphias on CurseForge, 2026-11-28): the tiles, the indoor rooms
-- and the dark back fade, while the marks on the overlay, the route and the game's own blips stay solid. Where the game
-- draws the map itself (the plain mode: instances, no tiles) it stays as the game draws it.
function M.terrainAlpha()
    local value = tonumber(M.db().terrainAlpha) or 100
    return math.max(0, math.min(value, 100)) / 100
end

function M.applyTerrainAlpha()
    if not world then return end
    local alpha = M.terrainAlpha()
    background:SetAlpha(alpha)
    world:SetAlpha(alpha)
    -- The border is cut from filled shapes laid one over another, so the innermost fills the whole map with its colour
    -- (seen in game 2026-11-29: at 0 % the land was gone and the map stayed black). It fades with the land.
    M.edge:SetAlpha((M.alpha or 1) * alpha)
    if M.clearIndoor then M.clearIndoor() end   -- laid again on the next frame with the new opacity
    if M.forceLayout then M.forceLayout() end
end

-- Beside the game's square while the game draws the land itself (a building, a dungeon) the wide map's sides are black, as
-- the game's own indoor map is round its rooms; so is the backdrop of an island in the sky.
function M.applyBackground(black)
    black = black or M.SKY_MAPS[M.map or -1]
    if black then background:SetColorTexture(0, 0, 0, 1) else background:SetColorTexture(0.05, 0.09, 0.14, 1) end
    M.backdropBlue = black and 0 or 0.14   -- for the tests
end

-- Under the game's frame, or over it: the frames inside do not follow a level by themselves.
function M.setCanvasLayer(strata, level)
    view:SetFrameStrata(strata)
    view:SetFrameLevel(level)
    world:SetFrameStrata(strata)
    world:SetFrameLevel(level + 1)
    if M.layVignette then M.layVignette() end   -- the gilded frame's shade, over the land (Chrome.lua)
end

local function maskOne(texture, cut)
    if cut and not texture.masked then
        texture:AddMaskTexture(mask)
        texture.masked = true
    elseif not cut and texture.masked then
        texture:RemoveMaskTexture(mask)
        texture.masked = false
    end
end
M.maskTexture = maskOne   -- for other frames drawn on the canvas (Route.lua)

function M.applyCanvasShape()
    local file = M.shapeFile()
    local cut = file ~= M.SQUARE_FILE
    M.applyBorder()
    if cut then mask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE") end
    maskOne(background, cut)
    for _, texture in pairs(active) do maskOne(texture, cut) end
    for _, texture in ipairs(spare) do maskOne(texture, cut) end
end

function M.clearTiles()
    for key, texture in pairs(active) do
        texture:Hide()
        table.insert(spare, texture)
        active[key] = nil
    end
    laid.map, laid.turned = nil, nil
    if M.clearIndoor then M.clearIndoor() end
    if M.forceLayout then M.forceLayout() end   -- lay them again on the next frame, also when nothing moved
end

local function takeTexture()
    local texture = table.remove(spare)
    if not texture then
        texture = world:CreateTexture(nil, "ARTWORK")
        -- Without this the client rounds every tile to whole pixels and thin seams show between them.
        texture:SetSnapToPixelGrid(false)
        texture:SetTexelSnappingBias(0)
        maskOne(texture, M.shapeFile() ~= M.SQUARE_FILE)
    end
    return texture
end

-- Puts the tiles of the visible columns and rows on the world frame, with the first of them at the frame's corner.
local function layTiles(map, firstColumn, lastColumn, firstRow, lastRow, tilePx)
    M.clearTiles()
    for column = firstColumn, lastColumn do
        for row = firstRow, lastRow do
            local id = M.tileId(map, column, row)
            if id then
                local texture = takeTexture()
                texture:ClearAllPoints()
                -- Neighbours share the very same numbers for their edge. An overlap would show as a brighter line on a see-through
                -- map, as each texture is blended on its own.
                if texture.turned then
                    texture:SetRotation(0)
                    texture.turned = nil
                end
                texture:SetPoint("TOPLEFT", world, "TOPLEFT", (column - firstColumn) * tilePx, -(row - firstRow) * tilePx)
                texture:SetPoint("BOTTOMRIGHT", world, "TOPLEFT", (column + 1 - firstColumn) * tilePx, -(row + 1 - firstRow) * tilePx)
                texture:SetTexture(id)
                M.noteTile(id)
                texture:Show()
                active[column * 100 + row] = texture
            end
        end
    end
    M.tileLays = (M.tileLays or 0) + 1
    laid.map, laid.firstColumn, laid.lastColumn, laid.firstRow, laid.lastRow, laid.tilePx =
        map, firstColumn, lastColumn, firstRow, lastRow, tilePx
end

-- Shows the map around a world point. scale = UI units per yard.
function M.drawTiles(map, north, west, scale)
    local half = view:GetWidth() / 2
    if half <= 0 then return end
    if M.rotation ~= 0 then return M.drawTurnedTiles(map, north, west, scale, half) end
    if laid.turned then M.clearTiles() end
    local tilePx = M.TILE_YARDS * scale
    local column, row = M.gridOf(north, west)
    local reach = half / tilePx
    local firstColumn, lastColumn = math.max(math.floor(column - reach), 0), math.min(math.floor(column + reach), 63)
    local firstRow, lastRow = math.max(math.floor(row - reach), 0), math.min(math.floor(row + reach), 63)
    if laid.map ~= map or laid.firstColumn ~= firstColumn or laid.lastColumn ~= lastColumn or laid.firstRow ~= firstRow
        or laid.lastRow ~= lastRow or laid.tilePx ~= tilePx then
        layTiles(map, firstColumn, lastColumn, firstRow, lastRow, tilePx)
    end
    world:ClearAllPoints()
    world:SetPoint("TOPLEFT", view, "CENTER", (firstColumn - column) * tilePx, (row - firstRow) * tilePx)
end

-- A tile's texture, for the tests.
function M.activeTile(column, row)
    return active[column * 100 + row]
end

-- The tile textures in use, for /imap debug and the tests.
function M.activeTileCount()
    local count = 0
    for _ in pairs(active) do count = count + 1 end
    return count
end

-- The turned map (ADR 0192): each tile is placed by its centre and turned on its own, as one frame cannot turn. A turned
-- square reaches into the view's corners, so the tiles within the view's diagonal are laid. Laid again on every layout,
-- since a turn moves every tile; the map is turned only at the game's own zoom, where that is a few dozen tiles.
local DIAGONAL = 1.415
function M.drawTurnedTiles(map, north, west, scale, half)
    local tilePx = M.TILE_YARDS * scale
    local column, row = M.gridOf(north, west)
    local reach = half * DIAGONAL / tilePx
    local firstColumn, lastColumn = math.max(math.floor(column - reach), 0), math.min(math.floor(column + reach), 63)
    local firstRow, lastRow = math.max(math.floor(row - reach), 0), math.min(math.floor(row + reach), 63)
    if not laid.turned or laid.map ~= map or laid.firstColumn ~= firstColumn or laid.lastColumn ~= lastColumn
        or laid.firstRow ~= firstRow or laid.lastRow ~= lastRow then
        M.clearTiles()
        for c = firstColumn, lastColumn do
            for r = firstRow, lastRow do
                local id = M.tileId(map, c, r)
                if id then
                    local texture = takeTexture()
                    texture:SetTexture(id)
                    M.noteTile(id)
                    texture:Show()
                    active[c * 100 + r] = texture
                end
            end
        end
        laid.map, laid.firstColumn, laid.lastColumn, laid.firstRow, laid.lastRow = map, firstColumn, lastColumn, firstRow, lastRow
        laid.turned, laid.tilePx = true, nil
        M.tileLays = (M.tileLays or 0) + 1
    end
    local size = tilePx   -- no overlap: it would show as a brighter line on a see-through map
    for key, texture in pairs(active) do
        local c, r = math.floor(key / 100), key % 100
        local dx, dy = M.screenOffset((32 - r - 0.5) * M.TILE_YARDS, (32 - c - 0.5) * M.TILE_YARDS, north, west, scale)
        texture:ClearAllPoints()
        texture:SetPoint("CENTER", view, "CENTER", dx, dy)
        texture:SetSize(size, size)
        texture:SetRotation(-M.rotation)
        texture.turned = true
    end
end

-- /imap tiles: a line on the map that tells how many tiles lie, whether they are turned, and flashes each time they
-- are laid again; to see in game when the tiles are worked out anew.
local indicator, shownLays, flash = nil, nil, 0
function M.toggleTileIndicator()
    M.tileIndicator = not M.tileIndicator
    if not indicator then
        indicator = M.overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        indicator:SetPoint("TOPLEFT", M.overlay, "TOPLEFT", 6, -6)
    end
    indicator:SetShown(M.tileIndicator)
    shownLays = nil
    return M.tileIndicator
end

function M.updateTileIndicator(elapsed)
    if not M.tileIndicator or not indicator then return end
    local lays = M.tileLays or 0
    if lays ~= shownLays then
        if shownLays then flash = 0.4 end
        shownLays = lays
    end
    flash = math.max(flash - (elapsed or 0), 0)
    indicator:SetText(string.format("%s, %d tiles %s, laid %d times, %d new, turned %d deg%s", M.mode or "?",
        M.activeTileCount(), laid.turned and "turned" or "flat", lays, M.newTiles or 0,
        math.floor(math.deg(M.rotation or 0) + 0.5), M.tilesLoading and ", loading" or ""))
    if flash > 0 then indicator:SetTextColor(1, 0.3, 0.2) else indicator:SetTextColor(1, 1, 1) end
end

-- While new tiles are loading (the client streams them in, and until then they are dark), a light runs round the map's
-- edge: along the square, the rounded corners or the circle. It starts when a lay brings a tile not shown before in
-- this session (a lay of tiles already seen is instant) and runs at least MIN_SECONDS, then until the client says every
-- tile is in: IsObjectLoaded alone says so at once in the Forever client, so the light never showed.
local GLOW = "Interface\\Cooldown\\star4"
local TRAIL = 5           -- the light and the fading lights behind it
local LAP_SECONDS = 1.6
local MIN_SECONDS = 0.8
local sparks, startsSeen, starts, sinceCheck, sinceStart, lap = {}, 0, 0, 0, 0, 0
local seenTiles = {}
M.tilesLoading = false
M.newTiles = 0

-- Something new is coming onto the map (tiles, quest areas): the light runs at least MIN_SECONDS.
function M.startLoading()
    starts = starts + 1
end

function M.noteTile(id)
    if seenTiles[id] then return end
    seenTiles[id] = true
    M.newTiles = M.newTiles + 1
    M.startLoading()
end

local function allLoaded()
    for _, texture in pairs(active) do
        if texture.IsObjectLoaded and texture:IsObjectLoaded() == false then return false end
    end
    return true
end

-- A point at fraction t (0 .. 1) of the way round a rounded square of the given width and corner radius, clockwise from
-- the top middle. Radius 0 is the square, half the width the circle. With a height (the wide shape) the path is that
-- rectangle with square corners instead.
function M.edgePoint(t, width, radius, height)
    if height and height ~= width then
        local hw, hh = width / 2, height / 2
        local length = 2 * (width + height)
        local s = ((t % 1) * length + hw) % length   -- from the top left corner, clockwise
        if s < width then return -hw + s, hh end
        s = s - width
        if s < height then return hw, hh - s end
        s = s - height
        if s < width then return hw - s, -hh end
        return -hw, -hh + (s - width)
    end
    local half = width / 2
    local straight = width - 2 * radius
    local arc = math.pi / 2 * radius
    local side = straight + arc            -- a straight edge and the corner after it
    local s = (t % 1) * 4 * side + straight / 2   -- from the top left end of the top edge
    local quarter = math.floor(s / side) % 4
    local along = s - math.floor(s / side) * side
    local x, y
    if along < straight then
        x, y = -half + radius + along, half   -- along the top edge, left to right
    else
        local angle = (along - straight) / math.max(radius, 0.001)   -- round the top right corner
        x = half - radius + math.sin(angle) * radius
        y = half - radius + math.cos(angle) * radius
    end
    for _ = 1, quarter do x, y = y, -x end   -- the top edge turned clockwise to the right, bottom, left
    return x, y
end

local function edgeRadius(width)
    local shape = M.db().shape
    if shape == "round" then return width / 2 end
    if shape == "rounded" then return M.ROUNDED_RADIUS * width end
    return 0
end

function M.updateLoading(elapsed)
    local started = starts ~= startsSeen
    if started then
        startsSeen = starts
        M.tilesLoading, sinceCheck, sinceStart = true, 0, 0   -- counted from the next frame on
    end
    if not M.tilesLoading then return end
    if not started then
        sinceCheck = sinceCheck + (elapsed or 0)
        sinceStart = sinceStart + (elapsed or 0)
    end
    if sinceCheck >= 0.1 then
        sinceCheck = 0
        M.tilesLoading = M.mode ~= "plain" and (sinceStart < MIN_SECONDS or not allLoaded())
    end
    if M.tilesLoading and not sparks[1] then
        for i = 1, TRAIL do
            local spark = M.overlay:CreateTexture(nil, "OVERLAY")
            spark:SetTexture(GLOW)
            spark:SetBlendMode("ADD")
            spark:SetVertexColor(1, 0.85, 0.45)
            local size = 22 - (i - 1) * 3
            spark:SetSize(size, size)
            spark:SetAlpha(1 - (i - 1) / TRAIL)
            sparks[i] = spark
        end
    end
    lap = (lap + (elapsed or 0) / LAP_SECONDS) % 1
    local width, height = M.view:GetWidth(), M.view:GetHeight()
    local radius = edgeRadius(width)
    for i, spark in ipairs(sparks) do
        spark:SetShown(M.tilesLoading)
        if M.tilesLoading then
            local x, y = M.edgePoint(lap - (i - 1) * 0.012, width, radius, height)
            spark:ClearAllPoints()
            spark:SetPoint("CENTER", M.view, "CENTER", x, y)
        end
    end
end
