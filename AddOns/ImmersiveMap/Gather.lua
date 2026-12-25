-- ImmersiveMap: the herb and ore nodes of ForeverGather on this map, in every mode (ADR 0183). ForeverGather
-- hands out the nodes around a spot (ForeverGather.nodesNear) and its own pin look; while this file is loaded
-- ForeverGather leaves the game's minimap to it (ForeverGather.minimapHandledElsewhere).

local M = ImmersiveMap

local MAX_PINS = 80
local SCAN_SECONDS = 0.25      -- while the map moves
local IDLE_SCAN_SECONDS = 2    -- while it stands still: only new or gathered nodes can change the list (ADR 0180)
local pins = {}
local near = {}
local scanTimer = IDLE_SCAN_SECONDS

local function gather()
    local G = ForeverGather
    if type(G) == "table" and G.nodesNear and G.newPin and G.dressPin then return G end
    return nil
end

-- Dresses a pin only when its node, skill colour, size or learned mark changed; the distance for the tooltip is set in place.
local function dress(G, pin, entry, yards, size)
    if pin.dressedNode == entry.node and pin.dressedColor == entry.color and pin.dressedLearned == entry.learned
        and pin.dressedSize == size then
        if pin.point then pin.point.yards = yards end
        return
    end
    G.dressPin(pin, { node = entry.node, learned = entry.learned, yards = yards }, size)
    pin.dressedNode, pin.dressedColor, pin.dressedLearned, pin.dressedSize = entry.node, entry.color, entry.learned, size
end

-- Places the node pins in view when the map moved, zoomed or the list was read again (ADR 0180). The list is read
-- four times a second while the map moves, every two seconds while it stands still.
function M.updateGather(elapsed)
    local G = gather()
    if not (G and G.db().minimap and M.viewNorth and M.scale and M.shownRadius and not M.combatHidden) then
        for i = 1, #pins do pins[i]:Hide() end
        M.gatherShown = 0
        return
    end
    scanTimer = scanTimer + (elapsed or 0)
    local scanned = false
    if scanTimer >= IDLE_SCAN_SECONDS or (scanTimer >= SCAN_SECONDS and M.layoutDue ~= false) then
        scanTimer = 0
        near = G.nodesNear(M.viewNorth, M.viewWest, M.map, M.shownRadius * 1.5)
        scanned = true
    end
    if not scanned and M.layoutDue == false and M.gatherShown then return end
    local used = 0
    local size = math.max(8, G.db().pinSize - 2)
    for _, entry in ipairs(near) do
        local dx, dy = M.screenOffset(entry.north, entry.west, M.viewNorth, M.viewWest, M.scale)
        local yards = M.playerNorth and M.distance(M.playerNorth, M.playerWest, entry.north, entry.west)
        -- Inside the game's own square it draws its own dot for a tracked node near you; the pin
        -- steps aside for it (ForeverGather.gameDotShown).
        local gameDot = M.covers(dx, dy) and G.gameDotShown ~= nil and G.gameDotShown(entry.node, yards)
        if used < MAX_PINS and not gameDot and M.inside(dx, dy, 4) then
            used = used + 1
            local pin = pins[used]
            if not pin then
                pin = G.newPin(M.overlay)
                pin:SetFrameLevel(M.overlay:GetFrameLevel() + 4)
                pins[used] = pin
            end
            dress(G, pin, entry, yards, size)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", M.overlay, "CENTER", dx, dy)
            pin:Show()
        end
    end
    for i = used + 1, #pins do pins[i]:Hide() end
    M.gatherShown = used
end
