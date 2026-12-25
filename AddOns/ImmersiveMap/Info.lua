-- ImmersiveMap: what lies over the map and under it: your arrow, the facing line, the compass letters, the recentre
-- button, the resize grip, the coordinates line, and the opacity by state.

local M = ImmersiveMap

local STRIP_RADIUS = 8     -- fits the strip of one line, 18 high
local STRIP_ICON = 18      -- the mail and the calendar at the strip's right end
local STRIP_ARC = "Interface\\AddOns\\ImmersiveMap\\art\\strip-arc"   -- a quarter ring, 1 px at the strip's corner
local stripMiddle, stripRounded, stripEdges, stripArcs
local arrow, line, letters, zoneText, coordsText, headingText, clockText, moneyText
local mailButton, iconsWidth, laidOut
local slowTimer = 0

-- Whether a point at this offset from the centre lies on the map, this many units inside its edge. The view is the
-- window: as high as it is wide, or lower for the wide shape.
-- It is asked hundreds of times while you move, so the view's size is read once per redraw (M.noteView).
local viewWidth, viewHeight
function M.noteView()
    viewWidth, viewHeight = M.view:GetWidth(), M.view:GetHeight()
    return viewWidth, viewHeight
end

function M.inside(dx, dy, margin)
    if not viewWidth then M.noteView() end
    local half = viewWidth / 2 - (margin or 0)
    local halfHeight = viewHeight / 2 - (margin or 0)
    local shape = M.db().shape
    if shape == "round" then return dx * dx + dy * dy <= half * half end
    local x, y = math.abs(dx), math.abs(dy)
    if x > half or y > halfHeight then return false end
    if shape == "rounded" then
        local radius = M.ROUNDED_RADIUS * viewWidth
        local cornerX, cornerY = x - (half - radius), y - (half - radius)
        if cornerX > 0 and cornerY > 0 then return cornerX * cornerX + cornerY * cornerY <= radius * radius end
    end
    return true
end

-- ---- the recentre button (ADR 0197) -------------------------------------------------------------------------------
-- Painted layers stacked on its centre: the plate, a reticle that turns, the dot of where you are, and a shine drawn
-- additively. At rest it stands still; with the map away from you the reticle turns slowly and the shine breathes; the
-- mouse over it brightens it, and a click spins the reticle, pulses the dot and clicks.

local HOME_ART = "Interface\\AddOns\\ImmersiveMap\\art\\home-"
local TURN_HOVER = math.pi * 2 / 3
local SPIN = math.pi * 2.5             -- what a click adds, slowing to nothing
local SPIN_SECONDS, PULSE_SECONDS = 0.6, 0.3
local home = { angle = 0, time = 0, spin = 0, pulse = 0 }

function M.makeHomeArt()
    local function layer(name, drawLayer, scale)
        local texture = M.home:CreateTexture(nil, drawLayer)
        texture:SetSize(30 * scale, 30 * scale)
        texture:SetPoint("CENTER", M.home, "CENTER", 0, 0)
        texture:SetTexture(HOME_ART .. name)
        return texture
    end
    home.plate = layer("plate", "BACKGROUND", 1)
    home.reticle = layer("reticle", "ARTWORK", 1)
    home.pip = layer("pip", "OVERLAY", 1)
    home.shine = layer("shine", "OVERLAY", 1)
    home.shine:SetBlendMode("ADD")
    home.shine:SetAlpha(0)
end

function M.homeClicked()
    home.spin, home.pulse = SPIN_SECONDS, PULSE_SECONDS
    if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end
end

-- Every frame; does nothing while the button rests.
function M.updateHome(elapsed, away)
    elapsed = elapsed or 0
    local hover = M.home:IsMouseOver()
    if not away and not hover and home.spin <= 0 and home.pulse <= 0 then
        if home.lit then
            home.lit = false
            home.shine:SetAlpha(0)
            home.pip:SetSize(30, 30)
        end
        return
    end
    home.lit = true
    home.time = home.time + elapsed
    local speed = hover and TURN_HOVER or 0   -- turns under the mouse only (Tomáš, 2026-11-17)
    if home.spin > 0 then
        -- The click's spin slows evenly to nothing: its share of this frame.
        local before = home.spin / SPIN_SECONDS
        home.spin = math.max(0, home.spin - elapsed)
        local after = home.spin / SPIN_SECONDS
        home.angle = home.angle - SPIN * (before * before - after * after)
    end
    home.angle = (home.angle - speed * elapsed) % (math.pi * 2)
    if home.reticle.SetRotation then home.reticle:SetRotation(home.angle) end
    local shine = hover and 0.75 or away and (0.2 + 0.2 * math.sin(home.time * math.pi)) or 0
    if home.pulse > 0 then
        home.pulse = math.max(0, home.pulse - elapsed)
        local t = 1 - home.pulse / PULSE_SECONDS
        shine = math.max(shine, 1 - t)
        local size = 30 * (1 + 0.6 * math.sin(t * math.pi))
        home.pip:SetSize(size, size)
    else
        home.pip:SetSize(30, 30)
    end
    home.shine:SetAlpha(shine)
end
M.homeArt = home   -- for the tests

-- The resize grips. x, y = which way outwards is. The game's grabber picture points to the bottom right.
local GRIP_CORNERS = {
    { point = "BOTTOMLEFT", x = -1, y = -1, left = 1, right = 0, top = 0, bottom = 1 },
    { point = "BOTTOMRIGHT", x = 1, y = -1, left = 0, right = 1, top = 0, bottom = 1 },
    { point = "TOPLEFT", x = -1, y = 1, left = 1, right = 0, top = 1, bottom = 0 },
    { point = "TOPRIGHT", x = 1, y = 1, left = 0, right = 1, top = 1, bottom = 0 },
}

local function letter(text, point, x, y, bright)
    local s = M.overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    s:SetPoint(point, M.overlay, point, x, y)
    s.home = { point, x, y }
    s:SetText(text)
    if bright then s:SetTextColor(1, 0.82, 0.2) else s:SetTextColor(0.85, 0.85, 0.85) end
    return s
end

-- The strip's back: a middle, and for the rounded shape two sides and four corners cut from the map's own mask, whose
-- outer 10 % on each side are exactly one corner's arc. It stays sharp at any strip size, which the whole mask stretched would not.
local function buildStripBack(strip)
    local function flat()
        local piece = strip:CreateTexture(nil, "BACKGROUND")
        piece:SetColorTexture(0, 0, 0, 0.6)
        return piece
    end
    stripMiddle = flat()
    local left, right = flat(), flat()
    left:SetPoint("TOPLEFT", strip, "TOPLEFT", 0, -STRIP_RADIUS)
    left:SetPoint("BOTTOMRIGHT", strip, "BOTTOMLEFT", STRIP_RADIUS, STRIP_RADIUS)
    right:SetPoint("TOPLEFT", strip, "TOPRIGHT", -STRIP_RADIUS, -STRIP_RADIUS)
    right:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", 0, STRIP_RADIUS)
    stripRounded = { left, right }
    M.stripCorners = stripRounded   -- for the tests
    local arc = M.ROUNDED_RADIUS
    for _, corner in ipairs({
        { point = "TOPLEFT", l = 0, r = arc, t = 0, b = arc },
        { point = "TOPRIGHT", l = 1 - arc, r = 1, t = 0, b = arc },
        { point = "BOTTOMLEFT", l = 0, r = arc, t = 1 - arc, b = 1 },
        { point = "BOTTOMRIGHT", l = 1 - arc, r = 1, t = 1 - arc, b = 1 },
    }) do
        local piece = strip:CreateTexture(nil, "BACKGROUND")
        piece:SetSize(STRIP_RADIUS, STRIP_RADIUS)
        piece:SetPoint(corner.point, strip, corner.point, 0, 0)
        piece:SetTexture(M.ROUNDED_FILE)
        piece:SetTexCoord(corner.l, corner.r, corner.t, corner.b)
        piece:SetVertexColor(0, 0, 0, 0.6)
        piece.corner = true
        table.insert(stripRounded, piece)
    end
    -- Its edge, a thin light line; on the rounded shape four arcs join the straight parts at the corners.
    stripEdges = {}
    M.stripEdges = stripEdges
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = strip:CreateTexture(nil, "BORDER")
        edge:SetColorTexture(1, 0.86, 0.5, 0.35)
        edge.side = side
        table.insert(stripEdges, edge)
    end
    stripArcs = {}
    M.stripArcs = stripArcs
    for _, corner in ipairs({
        { point = "TOPLEFT", l = 0, r = 1, t = 0, b = 1 },
        { point = "TOPRIGHT", l = 1, r = 0, t = 0, b = 1 },
        { point = "BOTTOMLEFT", l = 0, r = 1, t = 1, b = 0 },
        { point = "BOTTOMRIGHT", l = 1, r = 0, t = 1, b = 0 },
    }) do
        local arc = strip:CreateTexture(nil, "BORDER")
        arc:SetSize(STRIP_RADIUS, STRIP_RADIUS)
        arc:SetPoint(corner.point, strip, corner.point, 0, 0)
        arc:SetTexture(STRIP_ARC)
        arc:SetTexCoord(corner.l, corner.r, corner.t, corner.b)
        arc:SetVertexColor(1, 0.86, 0.5, 0.35)
        table.insert(stripArcs, arc)
    end
end

function M.applyStripShape()
    local db = M.db()
    local rounded = db.shape == "rounded"
    local inset = rounded and STRIP_RADIUS or 0
    stripMiddle:ClearAllPoints()
    stripMiddle:SetPoint("TOPLEFT", M.strip, "TOPLEFT", inset, 0)
    stripMiddle:SetPoint("BOTTOMRIGHT", M.strip, "BOTTOMRIGHT", -inset, 0)
    -- The back's opacity (Strip page): 0 leaves the texts alone on whatever lies behind them.
    local alpha = (db.stripAlpha or 60) / 100
    stripMiddle:SetColorTexture(0, 0, 0, alpha)
    for _, piece in ipairs(stripRounded) do
        piece:SetShown(rounded)
        if piece.corner then piece:SetVertexColor(0, 0, 0, alpha) else piece:SetColorTexture(0, 0, 0, alpha) end
    end
    for _, edge in ipairs(stripEdges) do
        local side = edge.side
        edge:ClearAllPoints()
        if side == "TOP" or side == "BOTTOM" then
            edge:SetPoint(side .. "LEFT", M.strip, side .. "LEFT", inset, 0)
            edge:SetPoint(side .. "RIGHT", M.strip, side .. "RIGHT", -inset, 0)
            edge:SetHeight(1)
        else
            edge:SetPoint("TOP" .. side, M.strip, "TOP" .. side, 0, -inset)
            edge:SetPoint("BOTTOM" .. side, M.strip, "BOTTOM" .. side, 0, inset)
            edge:SetWidth(1)
        end
        edge:SetShown(db.stripFrame and true or false)
    end
    for _, arc in ipairs(stripArcs) do arc:SetShown(db.stripFrame and rounded and true or false) end
end

-- The strip shows unless the badges of the gilded look stand in for it (Chrome.lua).
function M.stripOn()
    local db = M.db()
    return db.strip and not db.badges and true or false
end

-- Just under the border, or just over it (Strip page), whichever border is chosen.
function M.placeStrip()
    if not M.strip then return end
    local gap = M.borderWidth() + 1
    local map = M.window or Minimap
    M.strip:ClearAllPoints()
    if M.db().stripPlace == "above" then
        M.strip:SetPoint("BOTTOMLEFT", map, "TOPLEFT", 0, gap)
        M.strip:SetPoint("BOTTOMRIGHT", map, "TOPRIGHT", 0, gap)
    else
        M.strip:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 0, -gap)
        M.strip:SetPoint("TOPRIGHT", map, "BOTTOMRIGHT", 0, -gap)
    end
end

-- ---- new mail on the strip (ADR 0203) -----------------------------------------------------------------------------
-- A painted letter at the strip's right end while new mail waits in the mailbox; the mouse over it names who sent it
-- (the game tells at most the last three). It glows twice when the mail comes.

local MAIL_ART = "Interface\\AddOns\\ImmersiveMap\\art\\mail"

function M.mailSenders()
    local senders = {}
    if not GetLatestThreeSenders then return senders end
    for _, name in ipairs({ GetLatestThreeSenders() }) do
        name = M.plain(name)
        if type(name) == "string" and name ~= "" then table.insert(senders, name) end
    end
    return senders
end

function M.hasNewMail()
    return HasNewMail and M.plain(HasNewMail()) and true or false
end

local function buildMail(strip)
    mailButton = CreateFrame("Button", "ImmersiveMapMail", strip)
    mailButton:SetSize(STRIP_ICON, STRIP_ICON)
    mailButton.icon = mailButton:CreateTexture(nil, "ARTWORK")
    mailButton.icon:SetAllPoints(mailButton)
    mailButton.icon:SetTexture(MAIL_ART)
    mailButton.glow = mailButton:CreateTexture(nil, "OVERLAY")
    mailButton.glow:SetPoint("CENTER", mailButton, "CENTER", 0, 0)
    mailButton.glow:SetSize(STRIP_ICON * 1.6, STRIP_ICON * 1.6)
    mailButton.glow:SetTexture(MAIL_ART .. "-glow")
    mailButton.glow:SetBlendMode("ADD")
    mailButton.glow:SetAlpha(0)
    local pulse = mailButton.CreateAnimationGroup and mailButton:CreateAnimationGroup()
    if pulse then
        for order, alpha in ipairs({ { 0, 1 }, { 1, 0 }, { 0, 1 }, { 1, 0 } }) do
            local step = pulse:CreateAnimation("Alpha")
            if step then
                step:SetTarget(mailButton.glow)
                step:SetFromAlpha(alpha[1])
                step:SetToAlpha(alpha[2])
                step:SetDuration(0.45)
                step:SetOrder(order)
            end
        end
        mailButton.pulse = pulse
    end
    mailButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("New mail")
        local senders = M.mailSenders()
        if #senders == 0 then
            GameTooltip:AddLine("Waits in your mailbox.", 1, 1, 1)
        else
            GameTooltip:AddLine("Waits in your mailbox, from:", 1, 1, 1)
            for _, name in ipairs(senders) do GameTooltip:AddLine("  " .. name, 1, 0.82, 0.2) end
        end
        GameTooltip:Show()
    end)
    mailButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mailButton:Hide()
    M.mailButton = mailButton
end

-- Each part of the strip may be moved and sized on its own in the strip editor (ADR 0228): db.stripParts[part] =
-- { x, y, size }, x and y in UI units from its usual place, size in % on top of its group's slider. Missing = usual.
M.STRIP_PARTS = { "zone", "coords", "heading", "clock", "money", "calendar", "mail", "tracking", "home" }
M.STRIP_PART_NAMES = { zone = "Zone name", coords = "Coordinates", heading = "Heading", clock = "Clock", money = "Money",
    calendar = "Calendar", mail = "New mail", tracking = "Tracking", home = "Home button" }
function M.stripPart(part)
    local parts = M.db().stripParts
    return type(parts) == "table" and parts[part] or nil
end
local function partOffset(part)
    local p = M.stripPart(part)
    return p and p.x or 0, p and p.y or 0
end
local function partScale(part)
    local p = M.stripPart(part)
    return (p and p.size or 100) / 100
end

-- Each text has its own size slider on the Strip page (Tomáš, 2026-11-23); the line it sits on is as tall as its
-- largest text, 14 px at 100 %.
local LINE = 14
M.STRIP_SIZE_KEYS = { zone = "stripZoneSize", coords = "stripCoordsSize", heading = "stripHeadingSize",
    clock = "stripClockSize", money = "stripMoneySize" }
local function groupScale(part) return (M.db()[M.STRIP_SIZE_KEYS[part]] or 100) / 100 end
local function lineOf(part) return math.floor(LINE * groupScale(part) + 0.5) end
local function heightOf(part) return math.floor(LINE * groupScale(part) * partScale(part) + 0.5) end

-- The strip's icons: the calendar and the mail share one size on the Strip page, the home button and the magnifier have
-- their own (ADR 0266); each also takes its own size from the editor.
local ICON_SIZE_KEYS = { home = "stripHomeSize", tracking = "stripTrackingSize" }
local function stripIcon(part)
    local size = STRIP_ICON * (M.db()[ICON_SIZE_KEYS[part] or "stripIconSize"] or 100) / 100
    if part then size = size * partScale(part) end
    return math.floor(size + 0.5)
end

-- The game's calendar button, when chosen, on the strip.
local function fitTo(frame, size)
    local h = frame:GetHeight()
    if type(h) == "number" and h > 0 then frame:SetScale(size / h) end
end

function M.applyGameParts()
    local db = M.db()
    local calendar = M.stripOn() and db.calendar and GameTimeFrame
    if GameTimeFrame then
        M.keepHidden(GameTimeFrame, not calendar)
        if calendar then
            GameTimeFrame:SetParent(M.strip)
            GameTimeFrame:SetFrameLevel(M.strip:GetFrameLevel() + 2)
            fitTo(GameTimeFrame, stripIcon("calendar"))
        end
    end
    -- The addon draws its own sun and moon (Chrome.lua, M.placeDial).
    M.keepHidden(MinimapCluster and MinimapCluster.DielFrame)
    if M.placeDial then M.placeDial() end
    local gameMail = MinimapCluster and MinimapCluster.IndicatorFrame and MinimapCluster.IndicatorFrame.MailFrame
    if gameMail then
        -- Ours stands in for it on the strip or on the frame (the gilded look's round mail button).
        local ours = (db.mail and M.stripOn()) or (M.rimOn and M.rimOn("mail")) or false
        M.keepHidden(gameMail, ours)
        -- Given back, it shows only with mail, as the game decides.
        if not ours and not M.hasNewMail() then gameMail:Hide() end
    end
    M.placeMapButtons()
    laidOut = nil   -- lays the strip out again
end

-- The home button and the game's tracking magnifier, each on the map (top right), at the strip's right end, or hidden
-- (asked on CurseForge, ADR 0266). On the strip they need the strip: with it off they stay on the map.
-- With the round buttons of the gilded look on, each of the two may sit on the frame instead ("rim", Chrome.lua).
function M.buttonPlace(part)
    local db = M.db()
    if M.rimOn and M.rimOn(part) then return "rim" end
    local place = db[part .. "Place"]
    if place == "hidden" then return "hidden" end
    if place == "strip" and M.stripOn() then return "strip" end
    return "map"
end

-- The magnifier, once M.hideGameParts took it over.
function M.trackingButton()
    local tracking = MinimapCluster and MinimapCluster.Tracking
    return tracking and tracking.foreverMinimapTaken and tracking or nil
end

-- Under the gilded frame's round tracking button: the game's magnifier frame with all its art hidden (the round button
-- draws the magnifier itself), taking no mouse, under the button. It is only where the game's menu opens from: the round
-- button takes the clicks and the slides. Set again each time, in case the game gave it the mouse back. Elsewhere it is
-- the game's again.
local GLASS_SHARE = 20 / 26   -- the magnifier as big in the button as the other buttons' glyphs
local function dressTracking(tracking, onRim)
    local alpha = onRim and 0 or 1
    if tracking.Background then tracking.Background:SetAlpha(alpha) end
    local button = tracking.Button
    if button then
        button:SetAlpha(alpha)   -- its art are textures of its own that the game sets again on every hover
        if button.EnableMouse then button:EnableMouse(not onRim) end
    end
    if onRim and tracking.EnableMouse then tracking:EnableMouse(false) end
    tracking.foreverMinimapDressed = onRim
end

-- The round button's click: the game's own tracking menu, opened on the magnifier, or closed again. A click that
-- just closed it (the game closes a menu on any click outside it) does not open it again.
local trackingClosedAt = 0
local function trackingMenuOpen(button)
    return button.IsMenuOpen and M.plain(button:IsMenuOpen()) and true or false
end
function M.toggleTrackingMenu()
    local tracking = M.trackingButton()
    local button = tracking and tracking.Button
    if not button then return false end
    if not button.foreverMinimapWatched and type(button.OnMenuClosed) == "function" then
        button.foreverMinimapWatched = true
        hooksecurefunc(button, "OnMenuClosed", function() trackingClosedAt = GetTime() end)
    end
    if trackingMenuOpen(button) then
        if button.CloseMenu then button:CloseMenu() end
        return false
    end
    if GetTime() - trackingClosedAt < 0.25 then return false end
    if button.OpenMenu then
        button:OpenMenu()
    else
        local down = button:GetScript("OnMouseDown")   -- an older dropdown opens on the press
        if down then down(button, "LeftButton") end
    end
    return true
end

-- The magnifier's art is larger than its frame, so the largest of its parts is what has to fit.
local function trackingHeight(tracking)
    local height = 0
    for _, part in pairs({ tracking, tracking.Background or false, tracking.Button or false }) do
        local h = part and part.GetHeight and M.plain(part:GetHeight())
        if type(h) == "number" and h > height then height = h end
    end
    return height
end

local HOME_SIZE = 30
function M.placeMapButtons()
    local home, tracking = M.home, M.trackingButton()
    if not home then return end
    local function hang(frame, place)
        local parent = place == "strip" and M.strip or place == "rim" and M.chrome or M.overlay
        frame:SetParent(parent)
        frame:SetFrameStrata(parent:GetFrameStrata())
        frame:SetFrameLevel(parent:GetFrameLevel() + 10)
        frame:SetScale(1)
    end
    -- On the strip they are only sized here; layStrip places them.
    local homePlace = M.buttonPlace("home")
    hang(home, homePlace == "rim" and "map" or homePlace)
    -- On the frame the round home button of the gilded look stands in for this one.
    home:SetShown(homePlace ~= "hidden" and homePlace ~= "rim")
    if homePlace == "map" then
        home:ClearAllPoints()
        home:SetPoint("TOPRIGHT", M.overlay, "TOPRIGHT", -26, -5)
    elseif homePlace == "strip" then
        home:SetScale(stripIcon("home") / HOME_SIZE)
    end
    if not tracking then return end
    local place = M.buttonPlace("tracking")
    hang(tracking, place)
    dressTracking(tracking, place == "rim")
    M.keepHidden(tracking, place == "hidden")
    if place == "rim" then
        -- In the round tracking button (Chrome.lua), the size of the other buttons' glyphs, over its body.
        local spot = M.rimSpot and M.rimSpot("tracking")
        local size = spot and M.plain(spot:GetWidth()) or (M.db().rimSize or 26)
        local glass = tracking.Button and M.plain(tracking.Button:GetHeight()) or 0
        if not (type(glass) == "number" and glass > 0) then glass = trackingHeight(tracking) end
        local scale = glass > 0 and size * GLASS_SHARE / glass or 1
        tracking:SetScale(scale)
        tracking:ClearAllPoints()
        if spot then
            -- The menu opens from here: on the button's part of a pill, as the glyphs are (Chrome.lua paint).
            local joined = spot.joined
            tracking:SetPoint("CENTER", spot, "CENTER", (joined and joined.x or 0) / scale,
                (joined and joined.y or 0) / scale)
            -- Under the round button, so the button gets the mouse whatever the game does with its own.
            local level = math.max(0, spot:GetFrameLevel() - 4)
            tracking:SetFrameLevel(level)
            if tracking.Button then tracking.Button:SetFrameLevel(level + 1) end
        end
        local away = spot == nil or spot.noRoom == true or not spot:IsShown()
        M.keepHidden(tracking, away)   -- no room left on a tiny map's frame, or the button is off
    elseif place == "map" then
        tracking:ClearAllPoints()
        if homePlace == "map" then
            tracking:SetPoint("RIGHT", home, "LEFT", -6, 0)
        else
            tracking:SetPoint("RIGHT", M.overlay, "TOPRIGHT", -26, -5 - HOME_SIZE / 2)   -- in the home button's place
        end
    elseif place == "strip" then
        local height = trackingHeight(tracking)
        if height > 0 then tracking:SetScale(stripIcon("tracking") / height) end
    end
end

-- The strip's clock: 15:05, or 3:05 PM with the 12-hour clock (asked on CurseForge, ADR 0266).
function M.clockLine()
    if not M.db().clock12 then return date("%H:%M") end
    local hour = tonumber(date("%H")) or 0
    local twelve = hour % 12
    if twelve == 0 then twelve = 12 end
    return string.format("%d:%s %s", twelve, date("%M"), hour < 12 and "AM" or "PM")
end

-- Lays the strip's parts out. Their usual places at the usual height `base`: the zone on top, coordinates, heading and
-- clock on the middle line (raised over the money line), the money at the bottom, the mail and the calendar at the right
-- end, where the texts end. Each part then moves by its offset from the editor, and outside the editor the strip shrinks
-- or grows to hold just what is on it (Tomáš, 2026-11-23). Done again only when something in it changed.
local function layStrip(shown)
    local lower = shown.coords or shown.heading or shown.clock
    local middle = 0
    for _, part in ipairs({ "coords", "heading", "clock" }) do
        if shown[part] then middle = math.max(middle, lineOf(part)) end
    end
    local raise = shown.money and lineOf("money") or 0
    local base = 4 + (shown.zone and lineOf("zone") or 0) + middle + raise
    if not (shown.zone or lower or shown.money) then base = 4 + LINE end
    base = math.max(base, stripIcon())
    local width = 0
    for _, part in ipairs({ "mail", "calendar", "tracking", "home" }) do
        if shown[part] then width = width + stripIcon(part) + 4 end
    end
    local key = base .. ":" .. raise .. ":" .. width .. ":" .. tostring(M.stripEditing)
    for _, part in ipairs(M.STRIP_PARTS) do key = key .. (shown[part] and "1" or "0") end
    if key == laidOut then return end
    laidOut = key
    iconsWidth = width

    -- How far below the strip's top each part's top lies at the usual height, its height, and its margins.
    local spots = {}
    if shown.zone then
        local _, y = partOffset("zone")
        spots.zone = { top = 3 - y, h = heightOf("zone") - 1, above = 3, below = 2 }
    end
    for _, part in ipairs({ "coords", "heading", "clock", "money" }) do
        if shown[part] then
            local _, y = partOffset(part)
            local h = heightOf(part)
            spots[part] = { top = base - (3 + (part == "money" and 0 or raise) + y) - h, h = h, above = 3, below = 3 }
        end
    end
    for _, part in ipairs({ "calendar", "mail", "tracking", "home" }) do
        if shown[part] then
            local _, y = partOffset(part)
            local h = stripIcon(part)
            spots[part] = { top = base / 2 - h / 2 - y, h = h, above = 0, below = 0 }
        end
    end
    -- In the editor the strip keeps its usual height, so a dragged part follows the mouse.
    local height, shift = base, 0
    if not M.stripEditing then
        local low, high
        for _, spot in pairs(spots) do
            low = math.min(low or math.huge, spot.top - spot.above)
            high = math.max(high or -math.huge, spot.top + spot.h + spot.below)
        end
        if low then height, shift = math.max(math.floor(high - low + 0.5), 4), low end
    end
    local strip = M.strip
    strip:SetHeight(height)
    local function fromBottom(part) local spot = spots[part] return height - (spot.top - shift) - spot.h end
    local function fromCentre(part) local spot = spots[part] return height / 2 - (spot.top - shift + spot.h / 2) end

    local x = partOffset("zone")
    if spots.zone then
        zoneText:SetPoint("TOPLEFT", strip, "TOPLEFT", 5 + x, shift - spots.zone.top)
        zoneText:SetPoint("TOPRIGHT", strip, "TOPRIGHT", -5 - width + x, shift - spots.zone.top)
    end
    x = partOffset("coords")
    if spots.coords then coordsText:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", 5 + x, fromBottom("coords")) end
    x = partOffset("heading")
    if spots.heading then headingText:SetPoint("BOTTOM", strip, "BOTTOM", x, fromBottom("heading")) end
    x = partOffset("clock")
    if spots.clock then clockText:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", -5 - width + x, fromBottom("clock")) end
    x = partOffset("money")
    if spots.money then moneyText:SetPoint("BOTTOM", strip, "BOTTOM", x, fromBottom("money")) end
    local right = -4
    -- At the far right the home button, left of it the magnifier. Their offsets count in their own scale.
    for _, icon in ipairs({ { "home", M.home }, { "tracking", M.trackingButton() } }) do
        local part, frame = icon[1], icon[2]
        if spots[part] then
            x = partOffset(part)
            local scale = frame:GetScale() or 1
            frame:ClearAllPoints()
            frame:SetPoint("RIGHT", strip, "RIGHT", (right + x) / scale, fromCentre(part) / scale)
            right = right - stripIcon(part) - 4
        end
    end
    if spots.calendar then
        x = partOffset("calendar")
        local scale = GameTimeFrame:GetScale() or 1
        GameTimeFrame:ClearAllPoints()
        GameTimeFrame:SetPoint("RIGHT", strip, "RIGHT", (right + x) / scale, fromCentre("calendar") / scale)
        right = right - stripIcon("calendar") - 4
    end
    if spots.mail then
        x = partOffset("mail")
        mailButton:ClearAllPoints()
        mailButton:SetPoint("RIGHT", strip, "RIGHT", right + x, fromCentre("mail"))
    end
end

-- A click on the zone name opens the game's map, as on the game's own minimap (asked on CurseForge, ADR 0257). Only
-- the words count: the rest of the strip stays the handle that moves the map.
function M.overZoneName()
    local s = M.zoneText
    if not (s and s:IsVisible() and (s:GetText() or "") ~= "") then return false end
    local x, y = GetCursorPosition()
    local cx, cy = s:GetCenter()
    if not (x and cx) then return false end
    local scale = s:GetEffectiveScale() or 1
    x, y = x / scale, y / scale
    local halfWidth = (s:GetStringWidth() or 0) / 2 + 4
    local halfHeight = (s:GetHeight() or 13) / 2 + 2
    return math.abs(x - cx) <= halfWidth and math.abs(y - cy) <= halfHeight
end

function M.openWorldMap()
    if ToggleWorldMap then ToggleWorldMap() end
end

function M.buildInfo()
    local overlay = CreateFrame("Frame", "ImmersiveMapOverlay", UIParent)
    overlay:SetAllPoints(M.window or Minimap)
    overlay:SetFrameStrata(M.strataOverMap())   -- over the tiles, and no button on the game's frame takes its clicks
    overlay:SetFrameLevel(20)
    overlay:SetClipsChildren(true)
    M.overlay = overlay
    -- The Christmas lights (Lights.lua) hang past the map's edge, where the overlay cuts off what it holds: they lie on a
    -- frame of their own over the map, which follows the overlay's opacity and visibility.
    local dialHolder = CreateFrame("Frame", "ImmersiveMapDialHolder", UIParent)
    dialHolder:SetAllPoints(overlay)
    dialHolder:SetFrameStrata(overlay:GetFrameStrata())
    dialHolder:SetFrameLevel(overlay:GetFrameLevel() + 9)
    M.dialHolder = dialHolder
    if M.placeLights then M.placeLights() end

    M.input = CreateFrame("Frame", nil, overlay)
    M.input:SetAllPoints(overlay)
    M.input:Hide()

    line = overlay:CreateLine(nil, "ARTWORK")
    line:SetThickness(1.5)
    line:SetColorTexture(1, 0.82, 0.2, 0.55)
    line:Hide()

    arrow = overlay:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(32, 32)
    arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
    arrow:Hide()

    letters = { letter("N", "TOP", 0, -3, true), letter("E", "RIGHT", -4, 0), letter("S", "BOTTOM", 0, 3),
        letter("W", "LEFT", 4, 0) }
    for i, way in ipairs({ { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } }) do letters[i].way = way end

    -- Above the input frame, so that it gets the click.
    M.home = CreateFrame("Button", "ImmersiveMapRecentre", overlay)
    M.home:SetSize(30, 30)
    M.home:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -26, -5)
    M.home:SetFrameLevel(overlay:GetFrameLevel() + 10)
    M.makeHomeArt()

    M.grips = {}
    for _, corner in ipairs(GRIP_CORNERS) do
        local grip = CreateFrame("Frame", nil, overlay)
        grip:SetSize(22, 22)
        grip:SetPoint(corner.point, overlay, corner.point, 0, 0)
        grip:SetFrameLevel(overlay:GetFrameLevel() + 11)
        grip:EnableMouse(true)
        grip.x, grip.y = corner.x, corner.y
        local back = grip:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints(grip)
        back:SetColorTexture(0, 0, 0, 0.55)
        local mark = grip:CreateTexture(nil, "OVERLAY")
        mark:SetAllPoints(grip)
        mark:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
        mark:SetTexCoord(corner.left, corner.right, corner.top, corner.bottom)
        grip:Hide()
        table.insert(M.grips, grip)
    end

    -- Under the map, outside the clipped overlay.
    local strip = CreateFrame("Frame", "ImmersiveMapStrip", UIParent)
    strip:SetHeight(32)
    -- Over the map's strata: above the map the game's frame keeps its header (difficulty, mail, crafting order
    -- indicators), whose frames would take the strip's clicks (ADR 0203).
    strip:SetFrameStrata(M.strataOverMap())
    strip:SetFrameLevel(overlay:GetFrameLevel() + 8)
    M.strip = strip
    M.placeStrip()
    buildStripBack(strip)
    zoneText = strip:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    zoneText:SetPoint("TOPLEFT", strip, "TOPLEFT", 5, -3)
    zoneText:SetPoint("TOPRIGHT", strip, "TOPRIGHT", -5, -3)
    zoneText:SetHeight(13)
    coordsText = strip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    strip.coordsText = coordsText   -- for the tests
    coordsText:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", 5, 3)
    headingText = strip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    headingText:SetPoint("BOTTOM", strip, "BOTTOM", 0, 3)
    clockText = strip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    clockText:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", -5, 3)
    moneyText = strip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    moneyText:SetPoint("BOTTOM", strip, "BOTTOM", 0, 3)
    M.moneyText = moneyText
    M.zoneText, M.headingText, M.clockText = zoneText, headingText, clockText
    for _, s in ipairs({ zoneText, coordsText, headingText, clockText, moneyText }) do s.baseFont = { s:GetFont() } end
    buildMail(strip)
    M.applyStripSizes()
end

-- On the turned map the letters go round the edge, each where its direction now points (ADR 0192).
-- The S letter rises over the lower badge of the gilded look.
local LETTER_INSET = 9
local lettersTurned, lettersWidth, lettersHeight, lettersLift
local function layLetters()
    local width, height = M.view:GetWidth(), M.view:GetHeight()
    local lift = M.badgeLift and M.badgeLift() or 0
    if M.rotation == 0 and lettersTurned == 0 and lift == lettersLift then return end
    if M.rotation == lettersTurned and width == lettersWidth and height == lettersHeight and lift == lettersLift then return end
    lettersTurned, lettersWidth, lettersHeight, lettersLift = M.rotation, width, height, lift
    local reachX, reachY = width / 2 - LETTER_INSET, height / 2 - LETTER_INSET
    for _, s in ipairs(letters) do
        s:ClearAllPoints()
        if M.rotation == 0 then
            local y = s.home[3]
            if s.way[2] < 0 then y = y + lift end
            s:SetPoint(s.home[1], M.overlay, s.home[1], s.home[2], y)
        else
            local x, y = M.turn(s.way[1], s.way[2])
            -- Out to the edge in that direction: the circle, or the rectangle (square or wide).
            local far = M.db().shape == "round" and 1 or math.max(math.abs(x) * reachY / reachX, math.abs(y))
            local reach = M.db().shape == "round" and reachX or reachY
            s:SetPoint("CENTER", M.overlay, "CENTER", x * reach / far, y * reach / far)
        end
    end
end
M.letters = function() return letters end   -- for the tests

-- Runs every frame: the arrow and the line follow the player, set again only when the view or the facing changed.
local facedBefore
function M.updateOverlay()
    local facing = M.plain(GetPlayerFacing())
    if facing == facedBefore and M.layoutDue == false then return end
    facedBefore = facing
    layLetters()
    local dx, dy
    if M.known and M.viewNorth then
        dx, dy = M.screenOffset(M.playerNorth, M.playerWest, M.viewNorth, M.viewWest, M.scale)
    end
    local onMap = dx ~= nil and M.inside(dx, dy, 4)

    -- While the game draws its own arrow, a second one would only hide it.
    if M.mode == "tiles" and onMap then
        arrow:ClearAllPoints()
        arrow:SetPoint("CENTER", M.overlay, "CENTER", dx, dy)
        if facing then arrow:SetRotation(facing) end
        arrow:Show()
    else
        arrow:Hide()
    end

    if M.db().faceLine and onMap and facing then
        local length = M.view:GetWidth() / 2
        line:SetStartPoint("CENTER", M.overlay, dx, dy)
        local aheadX, aheadY = M.turn(-math.sin(facing), math.cos(facing))
        line:SetEndPoint("CENTER", M.overlay, dx + aheadX * length, dy + aheadY * length)
        line:Show()
    else
        line:Hide()
    end
end

function M.stateAlpha()
    local db = M.db()
    if M.combatHidden then return 0 end
    if M.hovering or (M.holdsFullAlpha and M.holdsFullAlpha()) then return 1 end
    if M.plain(InCombatLockdown()) then return db.alphaCombat / 100 end
    local speed = M.plain(GetUnitSpeed("player"))
    if speed and speed > 0 then return db.alphaMoving / 100 end
    if M.plain(IsResting()) then return db.alphaResting / 100 end
    return db.alphaNormal / 100
end

-- The zone's map coordinates as text, or nil where the game has none.
function M.coordsLine()
    local map = M.plain(C_Map.GetBestMapForUnit("player"))
    local position = map and M.plain(C_Map.GetPlayerMapPosition(map, "player"))
    if not position then return nil end
    local x, y = position:GetXY()
    x, y = M.plain(x), M.plain(y)
    if not x or not y then return nil end
    return string.format("%.1f, %.1f", x * 100, y * 100)
end

-- "Bloodhoof Village, Mulgore 45.7, 64.8", or as much of it as the game knows here.
function M.locationLine()
    local spot, zone = M.plain(GetMinimapZoneText()), M.plain(GetZoneText())
    local place = spot ~= "" and spot or nil
    if zone and zone ~= "" and zone ~= spot then place = place and (place .. ", " .. zone) or zone end
    local coords = M.coordsLine()
    if place and coords then return place .. " " .. coords end
    return place or coords
end

-- Into the chat line, not sent: Enter sends it, in the channel you choose. Plain text, as the map pin links are not sure to
-- work in this client. A chat line already open keeps what is typed in it.
function M.shareLocation()
    local text = M.locationLine()
    if not text then return end
    local insert = ChatEdit_InsertLink or (ChatFrameUtil and ChatFrameUtil.InsertLink)
    if insert and insert(text) then return end
    local open = ChatFrame_OpenChat or (ChatFrameUtil and ChatFrameUtil.OpenChat)
    if open then open(text) end
end

-- Your money with the game's coin icons, as the bags show it; written again only when it changes.
local moneyShown
function M.moneyLine()
    local copper = M.plain(GetMoney and GetMoney()) or 0
    if moneyShown and moneyShown.copper == copper then return moneyShown.text end
    local text
    if GetMoneyString then
        local ok, s = pcall(GetMoneyString, copper, true)
        if ok and type(s) == "string" then text = s end
    end
    if not text and GetCoinTextureString then text = GetCoinTextureString(copper) end
    text = text or string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
    moneyShown = { copper = copper, text = text }
    return text
end

local function sizeFont(s, scale)
    local font, size, flags = s.baseFont[1], s.baseFont[2], s.baseFont[3]
    if font and size then s:SetFont(font, math.floor(size * scale + 0.5), flags or "") end
end

-- The text and icon sizes of the Strip page (asked on CurseForge).
function M.applyStripSizes()
    local db = M.db()
    for part, s in pairs({ zone = zoneText, coords = coordsText, heading = headingText, clock = clockText, money = moneyText }) do
        sizeFont(s, groupScale(part) * partScale(part))
    end
    zoneText:SetHeight(heightOf("zone") - 1)
    local icon = stripIcon("mail")
    mailButton:SetSize(icon, icon)
    mailButton.glow:SetSize(icon * 1.6, icon * 1.6)
    if GameTimeFrame and M.stripOn() and db.calendar then fitTo(GameTimeFrame, stripIcon("calendar")) end
    laidOut = nil   -- lays the strip out again
    if M.strip and M.updateTexts and coordsText then M.updateTexts() end
end

-- After the editor moved a part.
function M.relayStripPlace()
    laidOut = nil
    M.updateTexts()
end

-- After the editor sized a part.
function M.relayStrip()
    M.applyStripSizes()
    M.applyGameParts()
end

function M.updateTexts()
    local db = M.db()
    -- The strip setting turns off all its lines at once and keeps which ones you chose.
    local strip = M.stripOn()
    local zone, coords = strip and db.zone, strip and db.coords
    local heading, clock = strip and db.heading, strip and db.clock
    zoneText:SetText(zone and (M.plain(GetMinimapZoneText()) or "") or "")
    coordsText:SetText(coords and (M.coordsLine() or "--, --") or "")
    local facing = M.plain(GetPlayerFacing())
    headingText:SetText(heading and facing and (M.compassDegrees(facing) .. "\194\176") or "")
    clockText:SetText(clock and M.clockLine() or "")
    local money = strip and db.money
    moneyText:SetText(money and M.moneyLine() or "")
    local lower = coords or heading or clock
    -- In the editor the letter shows even without mail, to be moved.
    local mail = strip and db.mail and (M.hasNewMail() or M.stripEditing) and true or false
    if mail and not mailButton:IsShown() and mailButton.pulse then mailButton.pulse:Play() end
    mailButton:SetShown(mail)
    local calendar = strip and db.calendar and GameTimeFrame and true or false
    local home = M.home and M.buttonPlace("home") == "strip" or false
    local tracking = M.trackingButton() and M.buttonPlace("tracking") == "strip" or false
    layStrip({ zone = zone, coords = coords, heading = heading, clock = clock, money = money, mail = mail,
        calendar = calendar, home = home, tracking = tracking })
    M.stripWanted = (zone or lower or money or mail or calendar or home or tracking) and true or false
    -- All texts off or hidden in combat: the strip is invisible and must not catch clicks.
    M.strip:EnableMouse(M.stripWanted and not M.combatHidden and not M.otherHidden() and true or false)
    for _, s in ipairs(letters) do s:SetShown(db.compass) end
end

-- Combat opacity 0 means hidden: nothing shows, not even under the mouse, and nothing there takes a click. Alpha and the mouse
-- are allowed in combat whatever hangs on the game's frames, while Hide on those frames could be blocked.
local function applyCombatHidden()
    local hidden = M.db().alphaCombat == 0 and M.plain(InCombatLockdown()) and true or false
    if hidden == (M.combatHidden or false) then return end
    M.combatHidden = hidden
    Minimap:EnableMouse(not hidden)
    MinimapCluster:SetAlpha(hidden and 0 or 1)
    M.overlay:SetShown(M.overlayWanted())
    M.dialHolder:SetShown(M.overlay:IsShown())
end

-- ---- another addon's fade (ADR 0264) -----------------------------------------------------------------------------

-- Another addon may fade the game's minimap (Cinematic does between fights, and moves the hidden map under the mouse for
-- a moment to read its dots). The map, strip and marks here hang on it but are not its children, so they fade with it:
-- the opacity another addon last gave the game's frame, 1 until one does. At 0 nothing of the map shows and nothing of it
-- takes a click; the game's own frame and its mouse stay that addon's.
M.otherAlpha = 1
function M.otherHidden() return (M.otherAlpha or 1) <= 0.01 end

function M.overlayWanted()
    return not M.combatHidden and not M.otherHidden() and Minimap:IsVisible() and true or false
end

-- The opacity of everything here: the state's (M.alpha) times another addon's fade.
function M.applyAlphas()
    local seen = (M.alpha or 1) * (M.otherAlpha or 1)
    M.applyFrameAlpha()
    M.view:SetAlpha(seen)
    M.overlay:SetAlpha(seen)
    M.overlay:SetShown(M.overlayWanted())
    M.dialHolder:SetAlpha(seen)
    M.dialHolder:SetShown(M.overlay:IsShown())
    M.edge:SetAlpha(seen * M.terrainAlpha())   -- the border fades with the land too (Canvas.lua)
    if M.showChrome then M.showChrome(seen) end   -- the gilded frame, badges and round buttons (Chrome.lua)
    M.strip:SetAlpha(M.stripEditing and 1 or (M.stripWanted and seen or 0))
    M.strip:EnableMouse(M.stripWanted and not M.combatHidden and not M.otherHidden() and true or false)
end

-- At once, not on the next slow update: a map moved under the mouse for one frame must not show for that frame.
function M.watchOtherFade()
    M.otherAlpha = M.plain(Minimap:GetAlpha()) or 1
    hooksecurefunc(Minimap, "SetAlpha", function(_, alpha)
        if M.settingFrameAlpha then return end
        alpha = M.plain(alpha)
        if type(alpha) ~= "number" or alpha == M.otherAlpha then return end
        M.otherAlpha = alpha
        M.applyAlphas()
    end)
end

-- Runs a few times a second: the texts, the hover state and the opacity.
function M.updateSlow(elapsed)
    slowTimer = slowTimer + elapsed
    if slowTimer < 0.2 then return end
    slowTimer = 0
    applyCombatHidden()
    M.zoneMap = M.plain(C_Map.GetBestMapForUnit("player"))
    -- Over the gilded frame's badges and buttons counts too: the map stays solid while you use them.
    M.hovering = not M.combatHidden and M.overlay:IsShown()
        and (M.overlay:IsMouseOver() or (M.chromeHovered and M.chromeHovered()) or false)
    for _, grip in ipairs(M.grips) do grip:SetShown(M.hovering and not M.db().locked) end
    M.alpha = M.stateAlpha()
    M.updateTexts()
    if M.updateChrome then M.updateChrome() end
    M.applyAlphas()
    M.restoreLevel()
end
