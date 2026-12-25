-- ImmersiveMap: other addons' routes on the tiles: Shortest Path Forever and Polestar.
local M = ImmersiveMap

-- Shortest Path Forever and Polestar draw their journey on a frame of their own over the game's minimap, centred on the
-- player at the game's zoom. In the tiles mode that frame goes clear with the game's frame, so it moves onto the tiles
-- instead: as big as the game's view radius at this map's scale, centred where the player stands on the tiles. The
-- addon keeps drawing the same part of the route (the game's view around the player), only in the right place and size.
--
-- Shortest Path draws to its frame's own size, so the frame is sized. Polestar draws to the game's minimap's size
-- (Polestar.RouteLines.GetMinimapFrame(), asked for on CurseForge by SerAgridal, 2026-12-07; ADR 0253), so its frame
-- keeps that size and is scaled instead.

local LEVEL_OVER_TILES = 3   -- the tiles' world frame sits at level 2, the marks on the overlay at 20 and up

local CARRIED = {
    { name = "Shortest Path", sized = true,
      frame = function() return _G.ShortestPathImmersiveMapRoute end },
    -- Only where Guide.lua does not draw its route itself (a Polestar without the painters it needs).
    { name = "Polestar", sized = false, skip = function() return M.drawsRoute and M.drawsRoute() end,
      frame = function()
          local routes = type(Polestar) == "table" and type(Polestar.RouteLines) == "table" and Polestar.RouteLines
          if not routes or type(routes.GetMinimapFrame) ~= "function" then return nil end
          local ok, frame = pcall(routes.GetMinimapFrame)
          return ok and type(frame) == "table" and frame.SetParent and frame or nil
      end },
}

local moved = {}   -- frame -> its original strata and level while it is on the tiles

-- The view clips only to its rectangle: on a round or rounded map the route's lines take the canvas' mask as the tiles do.
-- Shortest Path adds lines as the route grows, so each layout looks at them all (at least four times a second, ADR 0180).
local function maskList(list, cut)
    if type(list) ~= "table" then return end
    for _, line in pairs(list) do pcall(M.maskTexture, line, cut) end
end

local function maskLines(frame, cut)
    maskList(frame.lines, cut)
    maskList(frame.underlines, cut)
    maskList(frame.outlines, cut)   -- Polestar's
    if frame.GetRegions then maskList({ frame:GetRegions() }, cut) end
end

-- A canvas of our own (Guide.lua) on a round or rounded map: its lines are made as the route needs them.
function M.maskRoute(frame)
    local cut = M.shapeFile() ~= M.SQUARE_FILE
    if frame.routeCut ~= cut then frame.routeCut, frame.routeMasked = cut, 0 end
    for i = frame.routeMasked + 1, #frame.lines do
        pcall(M.maskTexture, frame.lines[i], cut)
        pcall(M.maskTexture, frame.outlines[i], cut)
    end
    frame.routeMasked = #frame.lines
end

local function restore(frame)
    maskLines(frame, false)
    frame:SetParent(Minimap)
    frame:ClearAllPoints()
    if frame.SetScale then frame:SetScale(1) end
    frame:SetAllPoints(Minimap)
    frame:SetFrameStrata(moved[frame].strata)
    frame:SetFrameLevel(moved[frame].level)
    moved[frame] = nil
end

-- Shortest Path can draw as far as the map shows (usesForeverMinimapView): its frame lies on the tiles whenever part of
-- the map is beside the game's square, north up. The others follow the game's square, which sits right at every zoom.
local function onTiles(whole)
    return (M.mode == "tiles" or (whole and M.drawMarks and M.rotation == 0)) and M.known and M.viewNorth ~= nil and M.playerNorth ~= nil and not M.combatHidden
        and M.scale ~= nil and M.scale > 0
end

-- The whole trail on the far zoom (wizkraft on CurseForge, 2026-11-29): Shortest Path draws only inside the radius it
-- is given, the game's view radius by default. A route frame that sets `usesForeverMinimapView` asks
-- ImmersiveMap.routeView() instead and gets the yards round the player that reach every corner of the map shown,
-- with north up (the tiles never turn). At the game's own zoom it returns nil and the game's view stays.
function M.routeView()
    if not onTiles(true) then return nil end
    local dx, dy = M.screenOffset(M.playerNorth, M.playerWest, M.viewNorth, M.viewWest, M.scale)
    local width, height = M.view:GetWidth(), M.view:GetHeight()
    local pixels = math.sqrt(dx * dx + dy * dy) + math.sqrt(width * width + height * height) / 2
    return pixels / M.scale, 0
end

local function carry(one)
    local frame = one.frame()
    if not frame then return end
    local radius
    if not (one.skip and one.skip()) and onTiles(one.sized and frame.usesForeverMinimapView) then
        radius = one.sized and frame.usesForeverMinimapView and M.routeView() or M.plain(C_Minimap.GetViewRadius())
    end
    if not (radius and radius > 0) then
        if moved[frame] then restore(frame) end
        return
    end
    if moved[frame] and M.layoutDue == false then return end   -- nothing moved since the last layout (ADR 0180)
    if not moved[frame] then
        moved[frame] = { strata = frame:GetFrameStrata(), level = frame:GetFrameLevel() }
        frame:SetParent(M.view)   -- the view clips it to the map, and its opacity follows the map's
        frame:SetFrameStrata(M.view:GetFrameStrata())
        frame:SetFrameLevel(M.view:GetFrameLevel() + LEVEL_OVER_TILES)
    end
    local size = 2 * radius * M.scale
    local dx, dy = M.screenOffset(M.playerNorth, M.playerWest, M.viewNorth, M.viewWest, M.scale)
    frame:ClearAllPoints()
    if one.sized then
        frame:SetPoint("CENTER", M.view, "CENTER", dx, dy)
        frame:SetSize(size, size)
    else
        -- Drawn to the game's minimap's size: that size, scaled to the view's yards. A point's offset is in the
        -- frame's own (scaled) units.
        local width, height = Minimap:GetWidth(), Minimap:GetHeight()
        local scale = width and width > 0 and size / width or 1
        frame:SetScale(scale)
        frame:SetSize(width, height)
        frame:SetPoint("CENTER", M.view, "CENTER", dx / scale, dy / scale)
    end
    maskLines(frame, M.shapeFile() ~= M.SQUARE_FILE)
end

function M.updateRoute()
    for _, one in ipairs(CARRIED) do carry(one) end
end

-- For the tests: whether a route (Shortest Path's when no frame is given) lies on the tiles.
function M.routeOnTiles(frame)
    frame = frame or _G.ShortestPathImmersiveMapRoute
    return frame ~= nil and moved[frame] ~= nil
end
