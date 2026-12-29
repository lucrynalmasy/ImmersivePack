-- Immersive Map, LUCRYN's minimap for WoW Forever. Built from ForeverMinimap 0.5.15 by TomLabs (GPL-3.0) with
-- OpenMiniMap's frame art (MIT); see NOTICE.md. This file holds the namespace, the saved settings and the pure sums the
-- other files use. Forever runs Lua 5.1. "ADR" and CurseForge notes in the comments are ForeverMinimap's own history.

ImmersiveMap = {}
local M = ImmersiveMap

M.NAME = "ImmersiveMap"
M.TITLE = "Immersive Map"
M.ICON = "Interface\\AddOns\\ImmersiveMap\\icon"
M.TILE_YARDS = 1600 / 3            -- one tile of the world grid
M.MIN_SIZE, M.MAX_SIZE = 140, 1600  -- map width in UI units: at pixel perfect on a 4K or 5K screen one unit is one pixel
M.DEFAULT_SIZE = 280
M.WIDE_SIZE = 450     -- the wide shape's first size: OpenMiniMap's
-- The radii past the game's own zoom levels, in yards. The last one shows 24 tiles across, most of a continent.
M.FAR_RADII = { 200, 300, 400, 533, 800, 1066, 1600, 2133, 3200, 4266, 6400 }

-- Saved settings with their defaults; ImmersiveMapDB is account wide. place = where the map hangs, in screen pixels from
-- the nearest corner or edge (Map.lua), nil = where the game's minimap sits. level = the zoom step, see Map.lua.
-- homeZoom: where "Zoom back after" and the home button bring the zoom, in steps from the game's widest (0); above 0 the
-- far steps of M.FAR_RADII, below it the game's closer ones (ADR 0254).
local DEFAULTS = { size = M.WIDE_SIZE, shape = "wide", autoZoom = 30, homeZoom = 0, coords = true, heading = false, zone = true,
    clock = true, strip = true, border = "gilded", compass = false, faceLine = true, curiosPins = true, targetsOnly = false, locked = false, cursorCoords = true, groupDots = true, places = true, quests = true, questNames = false, corpse = true, vignettes = true, groupPings = true, edgeArrows = true, smoothZoom = true, iconSize = 100, partySize = 100,
    hoverGrow = false, hoverGrowBy = 40, hoverGrowArea = 50, alphaNormal = 100,
    terrainAlpha = 100,              -- the terrain alone, see-through for a HUD look (asked on CurseForge)
    alphaMoving = 100, alphaCombat = 100, alphaResting = 100,
    -- The strip (ADR 0203): under or above the map, its edge and back, the calendar and the new mail on it.
    stripPlace = "below", stripFrame = false, stripAlpha = 60, calendar = true, mail = true,
    money = false,                   -- your gold, silver and copper on the strip's last line (asked on CurseForge)
    -- Sizes on the strip in % (asked on CurseForge): each text, and the calendar and the mail together.
    stripZoneSize = 100, stripCoordsSize = 100, stripHeadingSize = 100, stripClockSize = 100, stripMoneySize = 100,
    stripIconSize = 100,
    -- Zooms in when you go indoors and back out after (LUCRYN, 2026-12-23); indoorStep: how close, in steps from the
    -- game's widest. outsideLevel (no default) = the zoom that waits outside, there only while you are inside.
    indoorZoom = true, indoorStep = -3,
    -- Your party's dots big and glowing, over the game's own too, and the button on the frame for it (LUCRYN, 2026-12-23).
    partyGlow = true, rimParty = true,
    dial = false,                    -- a gold sun or moon on the map (Chrome.lua); dialSpot = where it was dragged
    dialStyle = "solid",             -- its icon: "solid" gold or "line"
    queueCorner = true,              -- the group finder's eye in the map's bottom left corner (Chrome.lua)
    easterEggs = false,              -- seasonal surprises, such as Christmas lights in December; off until turned on (ADR 0239)
    lightsStyle = "blink",           -- the Christmas lights blink, or "breathe" slowly together (ADR 0251)
    lightsHintDone = false,          -- the bulb on the corner that offers the lights has been used or hidden (ADR 0251)
    -- Other addons' buttons (ADR 0203): "game" leaves them where they are, "edge" puts them round the map, "bar" into
    -- a bar from a button you can drag, "menu" only into the menu. The menu opens with menuKey on the strip.
    buttons = "game", menuKey = "middle", buttonScale = 100,
    -- The strip's clock in 12 hours with AM/PM. The home button and the game's tracking magnifier, each "map" (top right
    -- of the map), "strip" (its right end) or "hidden", and their sizes on the strip in % (ADR 0266).
    clock12 = false, homePlace = "map", trackingPlace = "map", stripHomeSize = 100, stripTrackingSize = 100,
    -- The gilded look (OpenMiniMap's frame, badges and round buttons, art under art/omm). wideHeight: the wide shape's
    -- height in % of its width. badges: the zone name on a plate over the map's top edge and the coordinates and
    -- clock on one under its bottom edge, in place of the strip. rim: round buttons on the frame; rim<Key> each one,
    -- rimSize their size in UI units.
    wideHeight = 55, badges = true, badgePvp = false, badgeZoneSize = 14, badgeInfoSize = 13,
    rim = true, rimSize = 26, rimMail = true, rimCalendar = true, rimAddons = true,
    rimLayers = true, rimHome = true, rimTracking = true, rimHomeAlways = false }
M.DEFAULTS = DEFAULTS   -- for the tests

-- The two looks the settings switch between in one click. Only these keys change; everything else stays as set.
M.LOOKS = {
    -- OpenMiniMap's frame, badges and buttons. No compass letters, as there: the side buttons would cover E and W.
    gilded = { border = "gilded", badges = true, rim = true, compass = false, heading = false },
    classic = { border = "thin", badges = false, rim = false, compass = true, heading = true },
}

-- An icon's size on the map: its own size times the "Icon size" setting. The game's Edit Mode size of the minimap scales
-- them too, with the whole map; this one is for the icons alone (asked on CurseForge, 2026-11-17).
function M.iconSize(base)
    return base * (M.db().iconSize or 100) / 100
end

-- The settings are checked and filled once per table: M.db() is asked hundreds of times a frame (every mark's
-- M.inside), and walking the defaults each time grew with every setting. A table the game loads anew is filled again.
local filled
function M.db()
    if ImmersiveMapDB ~= nil and ImmersiveMapDB == filled then return ImmersiveMapDB end
    if type(ImmersiveMapDB) ~= "table" then ImmersiveMapDB = {} end
    for key, value in pairs(DEFAULTS) do
        if ImmersiveMapDB[key] == nil then ImmersiveMapDB[key] = value end
    end
    filled = ImmersiveMapDB
    return ImmersiveMapDB
end

-- ---- the wide shape -------------------------------------------------------------------------------------------------
-- The game draws its minimap only as a square, and it keeps that whole square on the screen: whatever part of it hangs
-- past an edge, even one a mask has cut away, makes the game push its map, arrow, nodes and quest marks aside (EllesmereUI
-- and WindTools note the same). So the game's square is never bigger than the map: in the wide shape it is as wide as
-- the map is HIGH and stands in its middle, over the addon's own land, which fills the whole width. Nothing of it can
-- hang past the map, so the map goes anywhere on the screen and the game never moves anything. The square covers just
-- what the game's own minimap covers at that zoom step; the sides beside it are extra land, with the addon's copies of
-- the marks there. Zoomed out past the game's steps the square shrinks with the land, so its nodes stay on their spots.

function M.isWide()
    return M.db().shape == "wide"
end

-- The wide shape's height as a share of its width.
function M.wideShare()
    local value = tonumber(M.db().wideHeight) or 60
    return math.max(40, math.min(math.floor(value / 5 + 0.5) * 5, 90)) / 100
end

-- The window's width and height for a map of this `size` (its width).
function M.windowSize(size)
    if not M.isWide() then return size, size end
    return size, size * M.wideShare()
end

-- Puts one of the looks on (M.LOOKS).
function M.applyLook(name)
    local look = M.LOOKS[name]
    if not look then return nil end
    local db = M.db()
    for key, value in pairs(look) do db[key] = value end
    if M.setBorder then M.setBorder(db.border) end
    if M.applyGameParts then M.applyGameParts() end
    if M.layoutChrome then M.layoutChrome(true) end
    if M.updateTexts then M.updateTexts() end
    return name
end

-- One stratum over the game's frame: what lies there covers the frame and everything other addons hang on it.
local STRATA_ABOVE = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG", DIALOG = "FULLSCREEN" }
function M.strataOverMap()
    return STRATA_ABOVE[Minimap:GetFrameStrata()] or "MEDIUM"
end

function M.print(line)
    DEFAULT_CHAT_FRAME:AddMessage("|cfff2d27aImmersive Map|r: " .. line)
end

-- A value the addon may read: secret values (Forever hides some in combat) count as missing.
local function plain(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end
M.plain = plain

-- Yards north and west of the world's centre plus the map ID, or nil when the game does not say (instances).
function M.playerPosition()
    local north, west, z, map = UnitPosition("player")
    north, west, z, map = plain(north), plain(west), plain(z), plain(map)
    if not north or not west or not map then return nil end
    return north, west, map, z
end

-- The instance map of the dungeon or raid you are in, which the game tells although it hides your position there.
function M.dungeonMap()
    if not IsInInstance or not GetInstanceInfo then return nil end
    local inside, kind = IsInInstance()
    if not plain(inside) or (kind ~= "party" and kind ~= "raid") then return nil end
    return plain((select(8, GetInstanceInfo())))
end

-- Fractional column and row in the map's 64 x 64 grid of tiles; columns grow to the east, rows to the south.
function M.gridOf(north, west)
    return 32 - west / M.TILE_YARDS, 32 - north / M.TILE_YARDS
end

-- The tile's FileDataID, or the file a local pack of sharper tiles (ForeverMinimap_HD, never published: the art is
-- Blizzard's) has for it.
function M.tileId(map, column, row)
    local key = column * 100 + row
    local sharper = ForeverMinimap_HD and ForeverMinimap_HD[map]
    if sharper and sharper[key] then return sharper[key] end
    local tiles = ImmersiveMap_Tiles[map]
    return tiles and tiles[key]
end

-- Islands in the sky: nothing but black round their land, so the backdrop is black there instead of the sea's dark blue.
M.SKY_MAPS = { [2991] = true }   -- Zephras Isle

function M.hasTiles(map)
    return map ~= nil and ImmersiveMap_Tiles[map] ~= nil
end

-- The game's facing in radians (0 = north, growing to the left) as compass degrees (0 = north, 90 = east).
function M.compassDegrees(facing)
    return math.floor(360 - math.deg(facing) + 0.5) % 360
end

-- How far the map is turned: 0 = north up; with "Rotate with you" on, your facing, so that ahead is up (ADR 0192).
M.rotation = 0

-- Turns an offset on a north-up map into one on the turned map, and back.
function M.turn(x, y)
    local r = M.rotation
    if r == 0 then return x, y end
    local c, s = math.cos(r), math.sin(r)
    return x * c + y * s, y * c - x * s
end

function M.unturn(x, y)
    local r = M.rotation
    if r == 0 then return x, y end
    local c, s = math.cos(r), math.sin(r)
    return x * c - y * s, x * s + y * c
end

-- Where a world point lies from the view's centre, in UI units; x grows to the right, y up.
function M.screenOffset(north, west, centerNorth, centerWest, scale)
    return M.turn((centerWest - west) * scale, (north - centerNorth) * scale)
end
