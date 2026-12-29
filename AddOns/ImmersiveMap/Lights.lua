-- ImmersiveMap: Christmas lights round the map (ADR 0204). From 1 December to 6 January small coloured bulbs hang
-- all round the map's border, pointing outwards, and blink. "Seasonal surprises" on the Map page or /imap lights turns them off and on again.
-- They blink, or only breathe: all of them glow up and fade slowly together (ADR 0251). While they are off in their
-- season, a small bulb on the map's corner says they are there: a click lights them, a right click hides it for good.

local M = ImmersiveMap

local BULB = "Interface\\AddOns\\ImmersiveMap\\art\\bulb"
local GLOW = "Interface\\AddOns\\ImmersiveMap\\art\\bulb-glow"
local BULB_SIZE = 10
local GLOW_SIZE = 18
local SPACING = 22          -- units between two bulbs along the edge
local BLINK_SECONDS = 0.8
local BREATH_SECONDS = 4    -- one slow breath of all the bulbs together
local BREATH_STEP = 0.05    -- how often a breath repaints, so that it costs little
local HINT_SIZE = 14        -- the three bulbs on the corner that offer the lights
M.LIGHT_COLOURS = { { 0.95, 0.22, 0.18 }, { 0.3, 0.88, 0.32 }, { 1, 0.8, 0.22 }, { 0.32, 0.58, 1 } }

local holder
local bulbs = {}
local phase, waited = 0, 0
local breath, breathWaited = 0, 0
local hint
M.lightBulbs = bulbs   -- for the tests

-- "blink" (the default) or "breathe".
function M.lightsStyle()
    return M.db().lightsStyle == "breathe" and "breathe" or "blink"
end

-- The season: December, and January up to Twelfth Night. Local time.
function M.lightsSeason(month, day)
    if not month then
        local now = date("*t")
        month, day = now.month, now.day
    end
    return month == 12 or (month == 1 and day <= 6)
end

-- `/imap lights test` shows them out of season too, until the next /reload.
function M.lightsOn()
    if M.lightsTest then return true end
    return M.lightsSeason() and M.db().easterEggs ~= false
end

-- The path round the map: a rounded square with half side `half` and corner radius `radius` (0 = square, half =
-- circle), walked clockwise from the top's middle. Pieces are straight lines (with their outward angle) and arcs.
-- With halfHeight (the wide shape) the path is that rectangle, as high as twice halfHeight.
local function pathPieces(half, radius, halfHeight)
    local hh = halfHeight or half
    local s, t = half - radius, hh - radius
    return {
        { line = true, x0 = 0, y0 = hh, x1 = s, y1 = hh, out = 90 },
        { cx = s, cy = t, a0 = 90, a1 = 0 },
        { line = true, x0 = half, y0 = t, x1 = half, y1 = -t, out = 0 },
        { cx = s, cy = -t, a0 = 0, a1 = -90 },
        { line = true, x0 = s, y0 = -hh, x1 = -s, y1 = -hh, out = -90 },
        { cx = -s, cy = -t, a0 = -90, a1 = -180 },
        { line = true, x0 = -half, y0 = -t, x1 = -half, y1 = t, out = 180 },
        { cx = -s, cy = t, a0 = 180, a1 = 90 },
        { line = true, x0 = -s, y0 = hh, x1 = 0, y1 = hh, out = 90 },
    }
end

local function pieceLength(piece, radius)
    if piece.line then return math.abs(piece.x1 - piece.x0) + math.abs(piece.y1 - piece.y0) end
    return math.rad(math.abs(piece.a1 - piece.a0)) * radius
end

function M.lightsPathLength(half, radius, halfHeight)
    return 4 * (half - radius) + 4 * ((halfHeight or half) - radius) + 2 * math.pi * radius
end

-- The point `distance` along the path: x, y from the map's centre and the outward angle in degrees.
function M.lightsPathPoint(distance, half, radius, halfHeight, pieces)
    pieces = pieces or pathPieces(half, radius, halfHeight)
    for i, piece in ipairs(pieces) do
        local length = pieceLength(piece, radius)
        if distance <= length or i == #pieces then
            local t = length > 0 and math.min(distance / length, 1) or 0
            if piece.line then
                return piece.x0 + (piece.x1 - piece.x0) * t, piece.y0 + (piece.y1 - piece.y0) * t, piece.out
            end
            local angle = piece.a0 + (piece.a1 - piece.a0) * t
            local r = math.rad(angle)
            return piece.cx + radius * math.cos(r), piece.cy + radius * math.sin(r), angle
        end
        distance = distance - length
    end
end

-- How bright the breath is now, 0 to 1: a soft wave that starts dark.
function M.lightsBreath()
    return 0.5 - 0.5 * math.cos(2 * math.pi * breath / BREATH_SECONDS)
end

local function paint()
    if M.lightsStyle() == "breathe" then
        local glow = M.lightsBreath()
        local dim = 0.45 + 0.55 * glow
        for i, bulb in ipairs(bulbs) do
            local colour = M.LIGHT_COLOURS[(i - 1) % #M.LIGHT_COLOURS + 1]
            bulb.glass:SetVertexColor(colour[1] * dim, colour[2] * dim, colour[3] * dim, 1)
            bulb.glow:SetAlpha(0.8 * glow)
            bulb.bright = glow >= 0.5
        end
        return
    end
    for i, bulb in ipairs(bulbs) do
        local colour = M.LIGHT_COLOURS[(i - 1) % #M.LIGHT_COLOURS + 1]
        local bright = (i + phase) % 2 == 0
        local dim = bright and 1 or 0.45
        bulb.glass:SetVertexColor(colour[1] * dim, colour[2] * dim, colour[3] * dim, 1)
        bulb.glow:SetAlpha(bright and 0.8 or 0)
        bulb.bright = bright
    end
end

-- The blink: every BLINK_SECONDS the lit and the dark bulbs swap. The breath: all of them glow up and fade together.
function M.lightsTick(elapsed)
    if M.lightsStyle() == "breathe" then
        breath = (breath + (elapsed or 0)) % BREATH_SECONDS
        breathWaited = breathWaited + (elapsed or 0)
        if breathWaited < BREATH_STEP then return end
        breathWaited = 0
        paint()
        return
    end
    waited = waited + (elapsed or 0)
    if waited < BLINK_SECONDS then return end
    waited = 0
    phase = (phase + 1) % 2
    paint()
end

local function bulbAt(i)
    local bulb = bulbs[i]
    if bulb then return bulb end
    bulb = {}
    bulb.glow = holder:CreateTexture(nil, "OVERLAY", nil, 1)
    bulb.glow:SetTexture(GLOW)
    bulb.glow:SetBlendMode("ADD")
    bulb.glow:SetSize(GLOW_SIZE, GLOW_SIZE)
    bulb.glass = holder:CreateTexture(nil, "OVERLAY", nil, 2)
    bulb.glass:SetTexture(BULB)
    bulb.glass:SetSize(BULB_SIZE, BULB_SIZE)
    local colour = M.LIGHT_COLOURS[(i - 1) % #M.LIGHT_COLOURS + 1]
    bulb.glow:SetVertexColor(colour[1], colour[2], colour[3], 1)
    bulbs[i] = bulb
    return bulb
end

-- The hint: in the season, while the lights are off and the player has not hidden it, one bulb hangs on the map's
-- top left corner (three of them, red, green and gold, fanned out) and glows slowly. It goes once the lights have been on, so it never asks twice.
function M.lightsHintWanted()
    local db = M.db()
    return M.lightsSeason() and not M.lightsOn() and not db.lightsHintDone
end

local function buildHint()
    hint = CreateFrame("Button", "ImmersiveMapLightsHint", M.dialHolder)
    hint:SetSize(36, 36)
    hint:SetPoint("CENTER", M.dialHolder, "TOPLEFT", 0, 0)
    hint:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    hint.bulbs = {}
    -- Pointing up and to the left, out of the corner: red, green, gold.
    for i, out in ipairs({ 165, 135, 105 }) do
        local colour = M.LIGHT_COLOURS[i == 3 and 3 or i]
        local r = math.rad(out)
        local x, y = 7 * math.cos(r), 7 * math.sin(r)
        local glow = hint:CreateTexture(nil, "ARTWORK", nil, 1)
        glow:SetTexture(GLOW)
        glow:SetBlendMode("ADD")
        glow:SetSize(HINT_SIZE * 1.9, HINT_SIZE * 1.9)
        glow:SetPoint("CENTER", hint, "CENTER", x, y)
        glow:SetVertexColor(colour[1], colour[2], colour[3], 1)
        local glass = hint:CreateTexture(nil, "ARTWORK", nil, 2)
        glass:SetTexture(BULB)
        glass:SetSize(HINT_SIZE, HINT_SIZE)
        glass:SetPoint("CENTER", hint, "CENTER", x, y)
        glass:SetVertexColor(colour[1], colour[2], colour[3], 1)
        if glass.SetRotation then glass:SetRotation(math.rad(out + 90)) end
        hint.bulbs[i] = { glow = glow, glass = glass }
    end
    hint.age = 0
    hint:SetScript("OnUpdate", function(self, elapsed)
        self.age = (self.age + (elapsed or 0)) % BREATH_SECONDS
        local glow = 0.35 + 0.55 * (0.5 - 0.5 * math.cos(2 * math.pi * self.age / BREATH_SECONDS))
        for _, bulb in ipairs(self.bulbs) do bulb.glow:SetAlpha(glow) end
    end)
    hint:SetScript("OnClick", function(_, button) M.lightsHintClick(button) end)
    hint:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Christmas lights")
        GameTooltip:AddLine("Lights round the map until 6 January, blinking or slowly breathing.", 1, 1, 1, true)
        GameTooltip:AddLine("Click: switch them on", 0.2, 1, 0.2)
        GameTooltip:AddLine("Right click: hide this bulb", 0.2, 1, 0.2)
        GameTooltip:AddLine("Seasonal surprises on the Map page turns them off again.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    hint:SetScript("OnLeave", function() GameTooltip:Hide() end)
    M.lightsHint = hint
end

function M.lightsHintClick(button)
    M.db().lightsHintDone = true
    if button ~= "RightButton" then
        M.setOption("easterEggs", true)
        M.print("Christmas lights on. Seasonal surprises on the Map page turns them off; Christmas lights there makes them breathe.")
    end
    if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
    M.placeLights()
end

local function placeHint()
    local wanted = M.lightsHintWanted()
    if wanted and not hint then buildHint() end
    if hint then hint:SetShown(wanted) end
end

-- Hangs the bulbs along the middle of the border (on the map's edge when there is none), for the map's size now.
local function hangBulbs()
    local band = M.borderWidth() / 2
    -- The window's own size (in the bulbs' units), set a line earlier while the map grows: the frames that hang on it may
    -- still tell the last one.
    local map = M.window or M.overlay or Minimap
    local k = map:GetEffectiveScale() / holder:GetEffectiveScale()
    local half = map:GetWidth() * k / 2 + band
    local halfHeight = map:GetHeight() * k / 2 + band
    local radius = math.min(M.cornerRadius() + band, half, halfHeight)
    local length = M.lightsPathLength(half, radius, halfHeight)
    local count = math.max(8, math.floor(length / SPACING + 0.5))
    local step = length / count
    local pieces = pathPieces(half, radius, halfHeight)   -- once for all the bulbs
    for i = 1, count do
        local bulb = bulbAt(i)
        local x, y, out = M.lightsPathPoint((i - 0.5) * step, half, radius, halfHeight, pieces)
        bulb.glass:SetPoint("CENTER", holder, "CENTER", x, y)
        bulb.glow:SetPoint("CENTER", holder, "CENTER", x, y)
        if bulb.out ~= out and bulb.glass.SetRotation then
            -- The bulb is painted hanging down; turned so that it points away from the map.
            local turn = math.rad(out + 90)
            bulb.glass:SetRotation(turn)
            bulb.glow:SetRotation(turn)
        end
        if i > (M.lightCount or 0) then
            bulb.glass:Show()
            bulb.glow:Show()
        end
        bulb.x, bulb.y, bulb.out = x, y, out
    end
    for i = count + 1, M.lightCount or 0 do
        bulbs[i].glass:Hide()
        bulbs[i].glow:Hide()
    end
    local more = count > (M.lightCount or 0)
    M.lightCount = count
    return more
end

-- Called whenever the border, the shape or the size changes.
function M.placeLights()
    if not M.dialHolder then return end
    if not holder then
        holder = CreateFrame("Frame", "ImmersiveMapLights", M.dialHolder)
        holder:SetAllPoints(M.dialHolder)
        holder:SetScript("OnUpdate", function(_, elapsed) M.lightsTick(elapsed) end)
        M.lightsHolder = holder
    end
    local on = M.lightsOn()
    if on and not M.lightsTest then M.db().lightsHintDone = true end   -- seen them: the hint has done its job
    placeHint()
    holder:SetShown(on)
    if not on then return end
    hangBulbs()
    paint()
end

-- On every frame while the map grows or shrinks under the mouse (Chrome.lua, M.rideChrome).
function M.rideLights()
    if not (holder and holder:IsShown()) then return end
    if hangBulbs() then paint() end   -- a bulb that is new has no light yet
end

function M.setLightsStyle(style)
    M.db().lightsStyle = style == "breathe" and "breathe" or "blink"
    breath, breathWaited, waited = 0, 0, 0
    if holder and holder:IsShown() then paint() end
end

function M.toggleLights(rest)
    if rest == "breathe" or rest == "blink" then
        M.setLightsStyle(rest)
        return "Christmas lights " .. (rest == "breathe" and "breathe" or "blink")
            .. (M.lightsOn() and "" or " (turn them on with /imap lights)")
    end
    if rest == "test" then
        M.lightsTest = not M.lightsTest
        M.placeLights()
        return M.lightsTest and "Christmas lights test on, until /reload" or "Christmas lights test off"
    end
    M.setOption("easterEggs", M.db().easterEggs == false)
    if not M.db().easterEggs then return "Christmas lights off (Seasonal surprises off)" end
    if M.lightsSeason() then return "Christmas lights on" end
    return "Christmas lights on, they shine from 1 December to 6 January"
end
