-- ImmersiveMap: your party and raid on the dragged or far zoomed map, where the game's own dots are out of sight (ADR 0157).
-- While the game draws, it shows them itself.

local M = ImmersiveMap

local dots = {}

local function classColour(unit)
    local _, class = UnitClass(unit)
    local colour = M.plain(class) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if colour then return colour.r, colour.g, colour.b end
    return 0.8, 0.8, 0.8
end

-- The group's units other than you.
function M.groupUnits()
    local units = {}
    if M.plain(IsInRaid()) then
        for i = 1, M.plain(GetNumGroupMembers()) or 0 do
            local unit = "raid" .. i
            if not M.plain(UnitIsUnit(unit, "player")) then table.insert(units, unit) end
        end
    else
        for i = 1, M.plain(GetNumSubgroupMembers()) or 0 do table.insert(units, "party" .. i) end
    end
    return units
end

local function showTooltip(dot)
    local name = M.plain(UnitName(dot.unit))
    if not name then return end
    GameTooltip:SetOwner(dot, "ANCHOR_RIGHT")
    GameTooltip:SetText(name, classColour(dot.unit))
    local level, class = M.plain(UnitLevel(dot.unit)), M.plain((UnitClass(dot.unit)))
    if level and level > 0 and class then
        GameTooltip:AddLine("Level " .. level .. " " .. class, 1, 1, 1)
    end
    if UnitIsConnected and M.plain(UnitIsConnected(dot.unit)) == false then
        GameTooltip:AddLine("Offline", 0.6, 0.6, 0.6)
    elseif UnitIsDeadOrGhost and M.plain(UnitIsDeadOrGhost(dot.unit)) then
        GameTooltip:AddLine("Dead", 1, 0.3, 0.3)
    end
    if M.known and dot.north then
        GameTooltip:AddLine(M.distance(M.playerNorth, M.playerWest, dot.north, dot.west) .. " yards away", 0.31, 0.7, 0.85)
    end
    GameTooltip:Show()
end

local PARTY_ART = "Interface\\AddOns\\ImmersiveMap\\art\\party\\"
local DOT, PARTY_DOT = 14, 22
local NEAR_YOU = 14   -- this close to your own arrow (units) a member is only a ring, so that the arrow stays in sight

-- The dots follow the map's size: right on the first map (450 x 248), they covered a small one (a friend of LUCRYN's,
-- 2026-12-25). By the area, so that a square map of the same width does not get far bigger ones. On top of that the
-- "Party dot size" setting. In half units, so that a map growing under the mouse does not set them anew on every frame.
local RIGHT_FOR = math.sqrt(450 * 248)
local LEAST, MOST, SMALLEST = 0.4, 2, 6
local function dotScale()
    local width, height = M.window:GetWidth(), M.window:GetHeight()
    local follow = math.sqrt(math.max(width * height, 1)) / RIGHT_FOR
    return math.max(LEAST, math.min(MOST, follow)) * (M.db().partySize or 100) / 100
end
local function sized(base, scale)
    return math.max(SMALLEST, math.floor(base * scale * 2 + 0.5) / 2)
end

local function dotAt(index)
    local dot = dots[index]
    if dot then return dot end
    dot = CreateFrame("Button", nil, M.overlay)
    dot.edge = dot:CreateTexture(nil, "ARTWORK")
    dot.edge:SetAllPoints(dot)
    dot.edge:SetTexture(M.ROUND_FILE)
    dot.edge:SetVertexColor(0, 0, 0, 0.9)
    dot.fill = dot:CreateTexture(nil, "OVERLAY")
    dot.fill:SetPoint("CENTER", dot, "CENTER", 0, 0)
    dot.fill:SetTexture(PARTY_ART .. "Disc.tga", nil, nil, "TRILINEAR")
    -- The highlight: a gold ring, and a glow in the class colour that breathes. The game runs the breath, not the addon.
    dot.ring = dot:CreateTexture(nil, "OVERLAY", nil, 2)
    dot.ring:SetAllPoints(dot)
    dot.ring:SetTexture(PARTY_ART .. "Ring.tga", nil, nil, "TRILINEAR")
    dot.glow = dot:CreateTexture(nil, "BACKGROUND")
    dot.glow:SetPoint("CENTER", dot, "CENTER", 0, 0)
    dot.glow:SetTexture(PARTY_ART .. "Glow.tga")
    dot.glow:SetBlendMode("ADD")
    local breath = dot.glow:CreateAnimationGroup()
    breath:SetLooping("BOUNCE")
    local fade = breath:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.35)
    fade:SetDuration(0.9)
    fade:SetSmoothing("IN_OUT")
    dot.breath = breath
    dot:SetScript("OnEnter", showTooltip)
    dot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Clicks go on to the map: a click pings there, a drag looks around.
    dot:SetScript("OnMouseDown", function(_, button) local down = M.input:GetScript("OnMouseDown") if down then down(M.input, button) end end)
    dot:SetScript("OnMouseUp", function(_, button) local up = M.input:GetScript("OnMouseUp") if up then up(M.input, button) end end)
    dots[index] = dot
    return dot
end

-- Sets the parts of a dot; only what changed.
local function dress(dot, lit, near, size, r, g, b)
    local look = (lit and "lit" or "plain") .. (near and "near" or "") .. size
    if dot.look ~= look then
        dot.look = look
        dot:SetSize(size, size)
        dot:SetFrameLevel(M.overlay:GetFrameLevel() + (lit and 7 or 4))   -- lit: over the quests, places and flags
        dot.edge:SetShown(not lit)
        dot.ring:SetShown(lit)
        dot.glow:SetShown(lit and not near)
        dot.glow:SetSize(size * 2.1, size * 2.1)
        dot.fill:SetShown(not (lit and near))
        dot.fill:SetSize(size * (lit and 0.72 or 0.71), size * (lit and 0.72 or 0.71))
        if lit and not near then dot.breath:Play() else dot.breath:Stop() end
    end
    if dot.r ~= r or dot.g ~= g or dot.b ~= b then
        dot.r, dot.g, dot.b = r, g, b
        dot.fill:SetVertexColor(r, g, b)
        dot.glow:SetVertexColor(r, g, b)
    end
end

-- Your party, or in a raid your own group of it: the whole raid lit up would hide the map.
local function inYourParty(unit)
    if string.sub(unit, 1, 5) == "party" then return true end
    return UnitInParty ~= nil and M.plain(UnitInParty(unit)) and true or false
end

function M.partyLit()
    return M.db().partyGlow and M.db().groupDots and true or false
end

function M.inGroup()
    return (M.plain(GetNumSubgroupMembers and GetNumSubgroupMembers()) or 0) > 0 or M.plain(IsInRaid()) and true or false
end

-- The button on the frame, and the setting.
function M.togglePartyGlow()
    local on = not M.partyLit()
    if on and not M.db().groupDots then M.setOption("groupDots", true) end
    M.setOption("partyGlow", on)
end

-- Beside the game's own square only (M.covers), but your lit party everywhere, over the game's small dots: ten times a
-- second, or at once when the map moved or zoomed (ADR 0180).
local GROUP_SECONDS = 0.1
local groupTimer = GROUP_SECONDS
function M.updateGroup(elapsed)
    groupTimer = groupTimer + (elapsed or GROUP_SECONDS)
    if groupTimer < GROUP_SECONDS and M.layoutDue == false and M.groupShown then return end
    groupTimer = 0
    local used = 0
    local lit = M.partyLit()
    if (M.drawMarks or lit) and M.db().groupDots and M.viewNorth and M.scale and not M.combatHidden and M.inGroup() then
        local youX, youY
        local scale = dotScale()
        if lit and M.known then youX, youY = M.screenOffset(M.playerNorth, M.playerWest, M.viewNorth, M.viewWest, M.scale) end
        for _, unit in ipairs(M.groupUnits()) do
            local north, west, _, map = UnitPosition(unit)
            north, west, map = M.plain(north), M.plain(west), M.plain(map)
            if north and west and map == M.map then
                local glows = lit and inYourParty(unit)
                local size = sized(glows and M.iconSize(PARTY_DOT) or DOT, scale)
                local dx, dy = M.screenOffset(north, west, M.viewNorth, M.viewWest, M.scale)
                if M.inside(dx, dy, glows and size / 2 or 5) and (glows or M.drawMarks and not M.covers(dx, dy)) then
                    used = used + 1
                    local dot = dotAt(used)
                    dot.unit, dot.north, dot.west = unit, north, west
                    local near = glows and youX and (dx - youX) ^ 2 + (dy - youY) ^ 2 < NEAR_YOU * NEAR_YOU or false
                    dress(dot, glows, near, size, classColour(unit))
                    dot:SetPoint("CENTER", M.overlay, "CENTER", dx, dy)
                    dot:Show()
                end
            end
        end
    end
    for i = used + 1, #dots do dots[i]:Hide() end
    M.groupShown = used
end
M.groupMarks = function() return dots end   -- for the tests
