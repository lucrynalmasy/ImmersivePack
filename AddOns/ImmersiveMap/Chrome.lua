-- ImmersiveMap: the gilded look (asked by LUCRYN, 2026-12-20): OpenMiniMap's frame on this map, without OpenMap or
-- Questie. A gold and dark band round the map with a soft shadow behind it and a shade just inside it, the zone name on a
-- plate over the map's top edge, the coordinates and the clock on one under its bottom edge, and round gold buttons that
-- sit on the frame and slide along it. The art is OpenMiniMap's (MIT, art/omm/LICENSE-MIT.txt); the sizes are its own:
-- the map 8 inside the frame box, the band from 3 outside that box, badges 17 out from it, buttons 6 inside it.
--
-- Each part is a setting: the gilded border (Map page, "Gilded"), the badges (badges) and the round buttons (rim, and
-- rim<Key> each). Laid out again only when something it depends on changed (layoutKey); the texts are read a few times
-- a second with the strip's (M.updateSlow). Nothing here runs every frame except a button while it is dragged.

local M = ImmersiveMap
local skin = M.skin

local ART = "Interface\\AddOns\\ImmersiveMap\\art\\omm\\"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local FALLBACK_FONT = "Fonts\\FRIZQT__.TTF"
local TEXT = { 242 / 255, 210 / 255, 122 / 255 }
local SEPARATOR = { 111 / 255, 90 / 255, 48 / 255 }
local BOX = 8            -- the frame box reaches this far out of the map
local BAND_OUT = 3       -- the band's art reaches this far out of the frame box
local BADGE_OUT = 17     -- the badges' outer edge, this far out of the frame box
local RIM_IN = 6         -- the round buttons' centres, this far inside the frame box
local PAD = 4            -- room round the badges and between buttons

local chrome, box, bandHost, shadowHost, vignetteHost
local band, shadow, vignette
local title, footer, zoneLabel
local footerParts = {}   -- coords, heading, clock: { label, separator }
local buttons, order = {}, {}
local layoutKey
local cursorBadge, cursorMeasure

M.RIM_KEYS = { calendar = "rimCalendar", mail = "rimMail", party = "rimParty", addons = "rimAddons",
    layers = "rimLayers", home = "rimHome", tracking = "rimTracking" }

-- Whether a round button is on: the round buttons, and that one. The addon grid stays off while another addon's
-- collector (OneForAll) holds the addons' buttons: its bar has them already (LUCRYN: "we have 2 addon buttons").
function M.rimOn(part)
    local key = M.RIM_KEYS[part]
    local db = M.db()
    if part == "addons" and M.otherCollector and M.otherCollector() then return false end
    return key ~= nil and db.rim and db[key] and true or false
end

-- How far the round buttons reach out of the map, for what lies beside it (Buttons.lua's column).
function M.rimReach()
    if not M.db().rim then return 0 end
    return BOX - RIM_IN + (M.db().rimSize or 26) * 32 / 26 / 2   -- the addon grid's bigger disc
end

-- How far the gilded frame, its badges and its buttons reach out of the window: to the sides, up and down. The window
-- keeps that much from the screen's edge (Map.lua, M.screenMargins).
function M.chromeReach()
    if not chrome then return 0, 0, 0 end
    local db = M.db()
    local side = M.borderStyle().gilded and (BOX + BAND_OUT) or 0
    local rim = M.rimReach()
    side = math.max(side, rim)
    local top, bottom = side, side
    if db.badges then
        top = math.max(top, BOX + BADGE_OUT)
        bottom = math.max(bottom, BOX + BADGE_OUT)
        -- On a small map a long zone name or the coordinates reach past its sides.
        for _, badge in ipairs({ title, footer }) do
            if badge and badge:IsShown() then side = math.max(side, (badge:GetWidth() - chrome:GetWidth()) / 2) end
        end
    end
    return math.ceil(side), math.ceil(top), math.ceil(bottom)
end

-- ---- pieces ---------------------------------------------------------------------------------------------------------

-- A picture cut in nine: corners keep their size, edges stretch one way, the middle both. uv: the corner's share of the
-- picture. The pieces lie on `host` itself.
local function panel(host, asset, uv, layer, sublevel)
    local pieces = {}
    local stops = { 0, uv, 1 - uv, 1 }
    for row = 1, 3 do
        for column = 1, 3 do
            local t = host:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
            t:SetTexture(ART .. asset .. ".tga")
            t:SetTexCoord(stops[column], stops[column + 1], stops[row], stops[row + 1])
            if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
            if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
            pieces[(row - 1) * 3 + column] = t
        end
    end
    local p = { pieces = pieces }
    function p:SetEdge(edge)
        if self.edge == edge then return end
        self.edge = edge
        for _, t in ipairs(pieces) do t:ClearAllPoints() end
        for i, point in pairs({ [1] = "TOPLEFT", [3] = "TOPRIGHT", [7] = "BOTTOMLEFT", [9] = "BOTTOMRIGHT" }) do
            pieces[i]:SetPoint(point, host, point, 0, 0)
            pieces[i]:SetSize(edge, edge)
        end
        pieces[2]:SetPoint("TOPLEFT", host, "TOPLEFT", edge, 0)
        pieces[2]:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", -edge, -edge)
        pieces[8]:SetPoint("TOPLEFT", host, "BOTTOMLEFT", edge, edge)
        pieces[8]:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -edge, 0)
        pieces[4]:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -edge)
        pieces[4]:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", edge, edge)
        pieces[6]:SetPoint("TOPLEFT", host, "TOPRIGHT", -edge, -edge)
        pieces[6]:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, edge)
        pieces[5]:SetPoint("TOPLEFT", host, "TOPLEFT", edge, -edge)
        pieces[5]:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -edge, edge)
    end
    function p:SetShown(on) for _, t in ipairs(pieces) do t:SetShown(on) end end
    return p
end

-- A text in the badges' gold. SetFont can fail on a font this client lacks: then the game's Friz.
local function setFont(fs, size)
    local font = FONT
    if fs.fontSize == size and fs.fontFace then return end
    if not fs:SetFont(font, size, "") then
        font = FALLBACK_FONT
        if not fs:SetFont(font, size, "") and GameFontNormal then fs:SetFontObject(GameFontNormal) end
    end
    fs.fontSize, fs.fontFace = size, font
end

local function label(parent, size)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    setFont(fs, size)
    fs:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
    fs:SetWordWrap(false)
    fs:SetJustifyH("CENTER")
    fs:SetShadowColor(0, 0, 0, 0.9)
    fs:SetShadowOffset(1, -1)
    return fs
end

-- A text's width as drawn, whatever width it was given before.
local function textWidth(fs)
    local width
    if fs.GetUnboundedStringWidth then width = M.plain(fs:GetUnboundedStringWidth()) end
    if type(width) ~= "number" or width <= 0 then width = M.plain(fs:GetStringWidth()) end
    return type(width) == "number" and math.ceil(width) or 0
end

-- Whether the cursor is over a text (a click on the clock opens the game's clock).
local function overText(fs)
    if not (fs and fs:IsVisible()) then return false end
    local x, y = GetCursorPosition()
    local cx, cy = fs:GetCenter()
    if not (x and cx) then return false end
    local scale = fs:GetEffectiveScale() or 1
    x, y = x / scale, y / scale
    return math.abs(x - cx) <= textWidth(fs) / 2 + 4 and math.abs(y - cy) <= (fs.fontSize or 13) / 2 + 4
end

-- ---- the round buttons ----------------------------------------------------------------------------------------------

-- The rim the buttons sit on: a rectangle `RIM_IN` inside the frame box, walked clockwise from its top left corner.
-- t (0 .. 1) is a share of the way round; a dragged button keeps its t, so it keeps its side when the map is sized.
-- Everything here counts in the chrome's own units (UIParent's): the window's are scaled by Edit Mode's minimap size.
-- The window's own size (in the chrome's units), set a line earlier while the map grows: a frame that hangs on it may
-- still tell the last one.
local function chromeWidth() return M.window:GetWidth() * M.window:GetEffectiveScale() / chrome:GetEffectiveScale() end
local function chromeHeight() return M.window:GetHeight() * M.window:GetEffectiveScale() / chrome:GetEffectiveScale() end
local function rimHalf()
    local hw = chromeWidth() / 2 + BOX - RIM_IN
    local hh = chromeHeight() / 2 + BOX - RIM_IN
    return hw, hh
end

function M.rimPoint(t, hw, hh)
    local w, h = 2 * hw, 2 * hh
    local s = (t % 1) * 2 * (w + h)
    if s < w then return -hw + s, hh end
    s = s - w
    if s < h then return hw, hh - s end
    s = s - h
    if s < w then return hw - s, -hh end
    return -hw, -hh + (s - w)
end

-- The t of the rim's point nearest to x, y (from the map's centre).
function M.rimT(x, y, hw, hh)
    x, y = math.max(-hw, math.min(hw, x)), math.max(-hh, math.min(hh, y))
    local w, h = 2 * hw, 2 * hh
    local top, right, bottom, left = math.abs(y - hh), math.abs(x - hw), math.abs(y + hh), math.abs(x + hw)
    local nearest = math.min(top, right, bottom, left)
    local s
    if nearest == top then s = x + hw
    elseif nearest == right then s = w + (hh - y)
    elseif nearest == bottom then s = w + h + (hw - x)
    else s = 2 * w + h + (y + hh) end
    return (s / (2 * (w + h))) % 1
end

-- Where each button sits until it is dragged, like OpenMiniMap's: the arrows on the top edge's left part, the calendar
-- and the mail toward its right end, the addon grid on the left side, the layers pin on the right side, the home button
-- and the tracking magnifier low on the right and the left.
local function defaultT(key, hw, hh, k)
    local low = -math.min(hh * 0.6, hh - 44 * k)
    local x, y   -- no table: this runs for each button on every frame while the map grows
    if key == "calendar" then x, y = hw - 40 * k, hh
    elseif key == "mail" then x, y = hw - 70 * k, hh
    elseif key == "party" then x, y = hw - 100 * k, hh
    elseif key == "addons" then x, y = -hw, 3
    elseif key == "layers" then x, y = hw, 0
    elseif key == "home" then x, y = hw, low
    else x, y = -hw, low end   -- the tracking
    return M.rimT(x, y, hw, hh)
end

-- The badges as rectangles from the map's centre: { left, right, bottom, top }.
local function badgeBoxes()
    local list = {}
    local hwBox, hhBox = chromeWidth() / 2 + BOX, chromeHeight() / 2 + BOX
    for _, badge in ipairs({ title, footer }) do
        if badge and badge:IsShown() then
            local w, h = badge:GetWidth() / 2, badge:GetHeight() / 2
            local cy = badge == title and (hhBox + BADGE_OUT - h) or (-hhBox - BADGE_OUT + h)
            table.insert(list, { -w - PAD, w + PAD, cy - h - PAD, cy + h + PAD })
        end
    end
    -- The cursor's badge shows only under the mouse, but its spot at the bottom left is kept free for it.
    if M.cursorBadgeOn() then
        local w, h = M.cursorBadgeSize()
        local left = -hwBox + M.CURSOR_BADGE_IN
        local cy = -hhBox - BADGE_OUT + h / 2
        table.insert(list, { left - PAD, left + w + PAD, cy - h / 2 - PAD, cy + h / 2 + PAD })
    end
    return list
end
M.badgeBoxes = badgeBoxes   -- for the tests

-- The nearest free t to `t`: no badge and no button already placed under the button. The rim is walked both ways in
-- small steps; nil when the whole rim has no room (a tiny map, whose badges take its top and bottom edges).
local function freeT(t, half, hw, hh, taken)
    local length = 4 * (hw + hh)
    local function free(at)
        local x, y = M.rimPoint(at, hw, hh)
        for _, b in ipairs(taken) do
            -- A hair of slack: two spots exactly side by side stay so whatever the sums round to at this UI scale.
            if x + half > b[1] + 0.05 and x - half < b[2] - 0.05 and y + half > b[3] + 0.05 and y - half < b[4] - 0.05 then return false end
        end
        return true
    end
    if free(t) then return t end
    local step = 2 / length
    for i = 1, math.floor(length / 4) do
        if free(t + i * step) then return (t + i * step) % 1 end
        if free(t - i * step) then return (t - i * step) % 1 end
    end
    return nil
end

local function glyphFile(b, state)
    local size = (b.glyphSize or 20) * b:GetWidth() / 26
    local pixels = size * (b:GetEffectiveScale() or 1)
    local bucket = pixels <= 36 and "32" or "64"
    if b.ownGlyph then return b.ownGlyph() .. bucket .. ".tga" end
    return ART .. "Glyphs\\" .. bucket .. "\\" .. b.glyph .. state .. ".tga"
end

-- The button's look for its state: its body, the hover rim, and the glyph a little bigger under the mouse. A button
-- joined with its neighbours (b.joined, see joinButtons) takes its part of the shared pill instead.
local function paint(b)
    local state = b.pressed and "Pressed" or b.hovered and "Hover" or ""
    local joined = b.joined
    local body = joined and (ART .. joined.asset .. state .. ".tga")
        or (ART .. b.body .. (b.pressed and "Pressed" or b.hovered and "HoverBody" or "") .. ".tga")
    if b.bodyFile ~= body then
        b.bodyFile = body
        b.bodyTexture:SetTexture(body, nil, nil, "TRILINEAR")
    end
    local shape = joined and (joined.x .. ":" .. joined.y .. ":" .. joined.width .. ":" .. joined.height) or "round"
    if b.bodyShape ~= shape then
        b.bodyShape = shape
        b.bodyTexture:ClearAllPoints()
        if joined then
            b.bodyTexture:SetPoint("CENTER", b, "CENTER", joined.x, joined.y)
            b.bodyTexture:SetSize(joined.width, joined.height)
        else
            b.bodyTexture:SetAllPoints(b)
        end
    end
    b.rimHover:SetShown(b.hovered and not b.pressed and not joined and true or false)
    b.shadow:SetShown(not joined)
    if b.divider then b.divider:SetShown(joined and joined.divider and true or false) end
    if b.glyph then
        local file = glyphFile(b, state)
        if b.glyphFile ~= file then
            b.glyphFile = file
            b.icon:SetTexture(file, nil, nil, "TRILINEAR")
        end
        if b.dimmed then b.icon:SetAlpha(b.dimmed() and 0.4 or 1) end
        local size = (b.glyphSize or 20) * b:GetWidth() / 26 * (b.pressed and 0.94 or b.hovered and 1.05 or 1)
        b.icon:SetSize(size, size)
        b.icon:ClearAllPoints()
        b.icon:SetPoint("CENTER", b, "CENTER", joined and joined.x or 0, (joined and joined.y or 0) - (b.pressed and 1 or 0))
    elseif b.gameIcon then
        -- The game's own magnifier art, drawn by this button: the game's frame lies under it only for its menu, so this
        -- button takes the mouse and slides like the others (LUCRYN, 2026-12-20: it could not be moved).
        local game = M.trackingButton and M.trackingButton()
        local button = game and game.Button
        local source = button and (button.StateTexture or button.GetNormalTexture and button:GetNormalTexture())
        local atlas = source and source.GetAtlas and source:GetAtlas()
        local file = not atlas and source and source.GetTexture and source:GetTexture()
        local art = atlas or file
        if b.iconArt ~= art then
            b.iconArt = art
            if atlas then
                b.icon:SetAtlas(atlas)
            elseif file then
                b.icon:SetTexture(file)
                b.icon:SetTexCoord(source:GetTexCoord())
            end
        end
        b.icon:SetShown(art ~= nil)
        local ratio = 1
        local info = atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
        if info and info.width and info.height and info.height > 0 then ratio = info.width / info.height end
        local size = 20 * b:GetWidth() / 26 * (b.pressed and 0.94 or b.hovered and 1.05 or 1)
        b.icon:SetSize(ratio >= 1 and size or size * ratio, ratio >= 1 and size / ratio or size)
        b.icon:ClearAllPoints()
        b.icon:SetPoint("CENTER", b, "CENTER", joined and joined.x or 0, (joined and joined.y or 0) - (b.pressed and 1 or 0))
    end
end

local function showTip(b)
    if not b.tip or b.sliding then return end
    GameTooltip:SetOwner(b, "ANCHOR_LEFT")
    local lines = b.tip()
    GameTooltip:SetText(lines[1] or "", 1, 0.82, 0)
    for i = 2, #lines do GameTooltip:AddLine(lines[i], 1, 1, 1, true) end
    GameTooltip:Show()
end

-- While dragged, a button follows the cursor round the rim (only then does it run every frame).
local function slide(b)
    local cx, cy = GetCursorPosition()
    local mx, my = chrome:GetCenter()
    if not (cx and mx) then return end
    local scale = chrome:GetEffectiveScale() or 1
    local hw, hh = rimHalf()
    local t = M.rimT(cx / scale - mx, cy / scale - my, hw, hh)
    local db = M.db()
    if type(db.rimSpots) ~= "table" then db.rimSpots = {} end
    db.rimSpots[b.key] = math.floor(t * 10000 + 0.5) / 10000
    M.layoutChrome(true)
end

-- move: a button that is not on the rim (the day and night dial) and how it follows the mouse instead.
local function rimButton(key, glyph, onClick, tip, big, move)
    local b = CreateFrame("Button", "ImmersiveMapRim" .. key:sub(1, 1):upper() .. key:sub(2), chrome)
    b.key, b.glyph, b.tip = key, glyph, tip
    b.body = big and "MiniAddonButton" or "MiniSmallButton"
    b.sizeShare = big and 32 / 26 or 1
    b:SetSize(26, 26)
    b:SetFrameLevel(chrome:GetFrameLevel() + 9)
    b:RegisterForClicks("AnyUp")
    b:RegisterForDrag("LeftButton")
    b.shadow = b:CreateTexture(nil, "BACKGROUND", nil, -1)
    b.shadow:SetTexture(ART .. "MiniButtonShadow.tga")
    b.bodyTexture = b:CreateTexture(nil, "ARTWORK")
    b.bodyTexture:SetAllPoints(b)
    b.rimHover = b:CreateTexture(nil, "OVERLAY", nil, 1)
    b.rimHover:SetTexture(ART .. b.body .. "Hover.tga", nil, nil, "TRILINEAR")
    b.rimHover:Hide()
    if glyph then
        b.icon = b:CreateTexture(nil, "OVERLAY", nil, 7)
        b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    end
    b.divider = b:CreateTexture(nil, "OVERLAY", nil, 6)
    b.divider:Hide()
    b.dot = b:CreateTexture(nil, "OVERLAY", nil, 7)
    b.dot:SetTexture(ART .. "MiniNotification.tga")
    b.dot:SetPoint("TOPRIGHT", b, "TOPRIGHT", 2, 2)
    b.dot:Hide()
    b:HookScript("OnEnter", function(self) self.hovered = true paint(self) showTip(self) end)
    b:HookScript("OnLeave", function(self)
        self.hovered = false
        if not self.sliding then self.pressed = false end
        paint(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    b:HookScript("OnMouseDown", function(self, mouse)
        self.dragged = nil
        if mouse == "LeftButton" or mouse == "RightButton" then self.pressed = true paint(self) end
    end)
    b:HookScript("OnMouseUp", function(self)
        self.pressed = false
        self.hovered = self:IsMouseOver()
        paint(self)
    end)
    b:HookScript("OnHide", function(self) self.hovered, self.pressed = false, false paint(self) end)
    b:SetScript("OnDragStart", function(self)
        if M.db().locked then return end
        self.sliding, self.dragged = true, true
        GameTooltip:Hide()
        self:SetScript("OnUpdate", move or slide)
    end)
    b:SetScript("OnDragStop", function(self)
        if not self.sliding then return end
        self.sliding = nil
        self:SetScript("OnUpdate", nil)
        ;(move or slide)(self)
        self.pressed = false
        paint(self)
    end)
    if onClick then b:SetScript("OnClick", function(self, mouse)
        if self.dragged then self.dragged = nil return end
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end
        onClick(self, mouse)
    end) end
    if move then return b end
    paint(b)
    buttons[key] = b
    table.insert(order, key)
    return b
end

-- The spot of a button on the frame, for a frame of the game's that stands there (the tracking magnifier, Info.lua).
function M.rimSpot(key)
    return buttons[key]
end

-- ---- what the buttons do ----------------------------------------------------------------------------------------------

local function calendarDay()
    if C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime then
        local ok, now = pcall(C_DateAndTime.GetCurrentCalendarTime)
        local day = ok and now and M.plain(now.monthDay)
        if type(day) == "number" then return day end
    end
    return tonumber(date("%d")) or 1
end

local function pendingInvites()
    local count
    if C_Calendar and C_Calendar.GetNumPendingInvites then
        local ok, n = pcall(C_Calendar.GetNumPendingInvites)
        count = ok and M.plain(n)
    elseif CalendarGetNumPendingInvites then
        local ok, n = pcall(CalendarGetNumPendingInvites)
        count = ok and M.plain(n)
    end
    return type(count) == "number" and count or 0
end

local function openCalendar()
    if ToggleCalendar then
        ToggleCalendar()
        return
    end
    if not Calendar_Toggle and C_AddOns and C_AddOns.LoadAddOn and not InCombatLockdown() then
        pcall(C_AddOns.LoadAddOn, "Blizzard_Calendar")
    end
    if Calendar_Toggle then Calendar_Toggle() end
end

local function openClock()
    if not TimeManager_Toggle and C_AddOns and C_AddOns.LoadAddOn and not InCombatLockdown() then
        pcall(C_AddOns.LoadAddOn, "Blizzard_TimeManager")
    end
    if TimeManager_Toggle then TimeManager_Toggle() end
    M.hideGameParts()   -- loading the clock's addon shows its button again
end

-- The layers menu (the pin on the right side): what shows on the map, at a click, and the waypoint.
local LAYERS = {
    { key = "groupDots", label = "Your group" },
    { key = "partyGlow", label = "Highlight your party" },
    { key = "places", label = "Flight points and dungeons" },
    { key = "quests", label = "Quests" },
    { key = "questNames", label = "Quest names" },
    { key = "corpse", label = "Your corpse" },
    { key = "vignettes", label = "Rares and treasures" },
    { key = "edgeArrows", label = "Arrows on the edge" },
    { key = "curiosPins", label = "Collectibles you miss" },
    { key = "compass", label = "Compass letters" },
    { key = "cursorCoords", label = "Coordinates under the cursor" },
}
local layers, layersCatcher
local ROW = 22

local function syncLayers()
    if not layers then return end
    for _, row in ipairs(layers.rows) do
        if row.key then row:SetChecked(M.db()[row.key] and true or false) end
    end
end

local function buildLayers()
    layers = CreateFrame("Frame", "ImmersiveMapLayers", UIParent)
    layers:SetFrameStrata("FULLSCREEN_DIALOG")
    layers:SetToplevel(true)
    layers:SetClampedToScreen(true)
    skin.panel(layers, 0.97, 0.16)
    layers.rows = {}
    local heading = skin.heading(layers, "On the map", 160)
    heading:SetPoint("TOPLEFT", layers, "TOPLEFT", 10, -10)
    local y = -30
    for _, layer in ipairs(LAYERS) do
        local row = skin.check(layers, layer.label, nil, function(self) M.setOption(layer.key, self:GetChecked()) end)
        row:SetPoint("TOPLEFT", layers, "TOPLEFT", 12, y)
        row.key = layer.key
        table.insert(layers.rows, row)
        y = y - ROW
    end
    local note = skin.label(layers, "GameFontDisableSmall", 210)
    note:SetPoint("TOPLEFT", layers, "TOPLEFT", 12, y - 2)
    note:SetText("Most show on the dragged or far zoomed map; at the game's own zoom the game draws its own.")
    note:SetJustifyV("TOP")
    note:SetHeight(26)
    y = y - 32
    local set = skin.button(layers, 104, 22, "Set waypoint", function()
        layers:Hide()
        M.waypointArmed = true
        M.print("click the map where the waypoint goes (Ctrl + click does it too).")
    end, "Then click the map where it goes.")
    set:SetPoint("TOPLEFT", layers, "TOPLEFT", 10, y)
    local clear = skin.button(layers, 104, 22, "Clear waypoint", function()
        layers:Hide()
        M.waypointArmed = nil
        M.clearWaypoint()
    end)
    clear:SetPoint("LEFT", set, "RIGHT", 6, 0)
    layers:SetSize(234, -y + 32)
    layers:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "ImmersiveMapLayers") end
    layersCatcher = CreateFrame("Button", nil, UIParent)
    layersCatcher:SetFrameStrata("FULLSCREEN")
    layersCatcher:SetAllPoints(UIParent)
    layersCatcher:RegisterForClicks("AnyUp")
    layersCatcher:SetScript("OnClick", function() layers:Hide() end)
    layersCatcher:Hide()
    layers:SetScript("OnHide", function() layersCatcher:Hide() end)
    M.layersMenu = layers
end

function M.toggleLayers(anchor)
    if not layers then buildLayers() end
    if layers:IsShown() then layers:Hide() return end
    syncLayers()
    layers:ClearAllPoints()
    local x = anchor and anchor:GetCenter()
    if x and x > UIParent:GetWidth() / 2 then
        layers:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
    else
        layers:SetPoint("LEFT", anchor or UIParent, anchor and "RIGHT" or "CENTER", 6, 0)
    end
    layersCatcher:Show()
    layers:Show()
end
M.syncLayers = syncLayers

local PARTY_ART = "Interface\\AddOns\\ImmersiveMap\\art\\party\\"
function M.paintParty()
    if buttons.party then paint(buttons.party) end
end

local function buildButtons()
    local calendar = rimButton("calendar", "MiniCalendar", function(_, mouse)
        if mouse == "RightButton" then M.openOptions("frame") return end
        openCalendar()
    end, function()
        local lines = { "Calendar", "Click: open the calendar." }
        local invites = pendingInvites()
        if invites > 0 then table.insert(lines, invites .. (invites == 1 and " invitation waits." or " invitations wait.")) end
        return lines
    end)
    calendar.day = calendar:CreateFontString(nil, "OVERLAY")
    setFont(calendar.day, 9)
    calendar.day:SetTextColor(243 / 255, 214 / 255, 125 / 255)
    calendar.day:SetShadowColor(0, 0, 0, 0.95)
    calendar.day:SetShadowOffset(1, -1)
    calendar.day:SetPoint("CENTER", calendar, "CENTER", 0, -3)

    rimButton("mail", "MiniMail", function(self) showTip(self) end, function()
        local lines = { "New mail" }
        local senders = M.mailSenders()
        if #senders == 0 then
            table.insert(lines, "Waits in your mailbox.")
        else
            table.insert(lines, "Waits in your mailbox, from:")
            for _, name in ipairs(senders) do table.insert(lines, "  " .. name) end
        end
        return lines
    end)

    -- Only while you are in a group. Dim: the highlight is off.
    local party = rimButton("party", "MiniIndicator", function(self, mouse)
        if mouse == "RightButton" then M.openOptions("far") return end
        M.togglePartyGlow()
        showTip(self)
    end, function()
        return { M.partyLit() and "Your party is highlighted" or "Highlight your party",
            M.partyLit() and "Click: back to the game's small dots." or "Click: a big glowing dot for each of them, in their class colour.",
            "Right-click: the settings." }
    end)
    party.ownGlyph = function() return PARTY_ART .. "People" end
    party.dimmed = function() return not M.partyLit() end
    paint(party)

    rimButton("addons", "MiniAddonGlyph", function(self, mouse)
        if mouse == "RightButton" then M.openOptions("buttons") return end
        M.toggleButtonBar(self)
    end, function()
        return { "Addon buttons", "Click: the box of other addons' buttons; click again to close it.",
            "Right-click: their settings.", "Drag: slide this button along the frame." }
    end, true)
    buttons.addons.glyphSize = 20

    rimButton("layers", "MiniIndicator", function(self, mouse)
        if mouse == "RightButton" then M.openOptions("far") return end
        M.toggleLayers(self)
    end, function()
        return { "What shows on the map", "Click: turn your group, quests, flight points and more on or off, or set a waypoint.",
            "Right-click: the far map's settings." }
    end)

    rimButton("home", "MiniRecenter", function(_, mouse)
        if mouse == "RightButton" then M.panHome() return end
        M.homeClicked()
        M.goHome()
    end, function()
        return { "Back to you", "Click: back to your position and the home zoom.", "Right-click: only back to you.",
            "A middle click on the map does the same." }
    end)

    -- A round button like the others with the game's own magnifier art in it (paint copies it): it slides and joins its
    -- neighbours into a pill like the mail and the calendar, and a click opens the game's own tracking menu. The game's
    -- frame lies under it, its art hidden and taking no mouse, only for the menu to open from (Info.lua). LUCRYN,
    -- 2026-12-20: "don't redraw the whole icon, just a square around it".
    local tracking = rimButton("tracking", nil, function() M.toggleTrackingMenu() end, function()
        return { "Tracking", "Click: what the minimap finds for you, such as herbs, minerals, flight masters and mailboxes." }
    end)
    tracking.gameIcon = true
    tracking.icon = tracking:CreateTexture(nil, "OVERLAY", nil, 7)
    tracking.icon:SetPoint("CENTER", tracking, "CENTER", 0, 0)
    paint(tracking)
end

-- The shadow, the hover rim and the dot of a round button, for its size (scale 1: 26 units).
local function fitArt(b, scale)
    b.shadow:ClearAllPoints()
    b.shadow:SetPoint("TOPLEFT", b, "TOPLEFT", -8 * scale, 6 * scale)
    b.shadow:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 8 * scale, -10 * scale)
    b.rimHover:ClearAllPoints()
    b.rimHover:SetPoint("TOPLEFT", b, "TOPLEFT", -6 * scale, 6 * scale)
    b.rimHover:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 6 * scale, -6 * scale)
    b.dot:SetSize(10 * scale, 10 * scale)
end

local function buttonSize() return math.max(20, math.min(40, tonumber(M.db().rimSize) or 26)) end

-- ---- the day and night dial ---------------------------------------------------------------------------------------
-- A sun by day and a moon by night on the round buttons' own disc, inside the map (asked by LUCRYN, 2026-12-22). It can
-- be dragged anywhere on the map: `db.dialSpot` holds the corner nearest to it and how far its centre lies in from that
-- corner, so it stays put there when the map grows or changes size. Both looks (`db.dialStyle`) are the addon's own art.
local DIAL_ART = "Interface\\AddOns\\ImmersiveMap\\art\\dial\\"
local DIAL_IN = 16   -- from the map's corner to the dial's edge at first: clear of the resize grip and the calendar
local dial

local function isDay()
    local day = C_DateAndTime and C_DateAndTime.IsDayTime and M.plain(C_DateAndTime.IsDayTime())
    return day ~= false
end

-- The spot nearest to x, y (from the map's centre) where a disc `reach` wide to each side lies whole inside the map.
function M.dialInside(x, y, width, height, radius, reach)
    local hw, hh = math.max(0, width / 2 - reach), math.max(0, height / 2 - reach)
    x, y = math.max(-hw, math.min(hw, x)), math.max(-hh, math.min(hh, y))
    local r = math.max(0, radius - reach)
    local cx, cy = math.max(0, hw - r), math.max(0, hh - r)
    local dx, dy = math.abs(x) - cx, math.abs(y) - cy
    local far = math.sqrt(dx * dx + dy * dy)
    if r > 0 and dx > 0 and dy > 0 and far > r then   -- in a round corner
        x = (x < 0 and -1 or 1) * (cx + dx * r / far)
        y = (y < 0 and -1 or 1) * (cy + dy * r / far)
    end
    return x, y
end

function M.placeDial()
    if not dial then return end
    local db = M.db()
    dial:SetShown(db.dial and true or false)
    if not db.dial then return M.placeQueueEye() end
    local size = buttonSize()
    local width, height = M.window:GetWidth(), M.window:GetHeight()
    local spot = type(db.dialSpot) == "table" and tonumber(db.dialSpot.x) and tonumber(db.dialSpot.y) and db.dialSpot
    if not spot then
        -- The top right corner, or the left one while the home button or the magnifier lie on the map at the right.
        local taken = M.buttonPlace("home") == "map" or M.buttonPlace("tracking") == "map"
        spot = { right = not taken, top = true, x = size / 2 + DIAL_IN, y = size / 2 + DIAL_IN }
    end
    local x, y = M.dialInside((spot.right and 1 or -1) * (width / 2 - spot.x), (spot.top and 1 or -1) * (height / 2 - spot.y),
        width, height, M.cornerRadius(), size / 2 + 2)
    dial:SetSize(size, size)
    dial:ClearAllPoints()
    dial:SetPoint("CENTER", M.window, (spot.top and "TOP" or "BOTTOM") .. (spot.right and "RIGHT" or "LEFT"),
        x - (spot.right and 1 or -1) * width / 2, y - (spot.top and 1 or -1) * height / 2)
    fitArt(dial, size / 26)
    paint(dial)
    M.placeQueueEye()   -- it keeps clear of the dial
end

local function moveDial()
    local cx, cy = GetCursorPosition()
    local mx, my = M.window:GetCenter()
    if not (cx and mx) then return end
    local scale = M.window:GetEffectiveScale() or 1
    local width, height = M.window:GetWidth(), M.window:GetHeight()
    local x, y = M.dialInside(cx / scale - mx, cy / scale - my, width, height, M.cornerRadius(), buttonSize() / 2 + 2)
    M.db().dialSpot = { right = x >= 0, top = y >= 0,
        x = math.floor((width / 2 - math.abs(x)) * 10 + 0.5) / 10, y = math.floor((height / 2 - math.abs(y)) * 10 + 0.5) / 10 }
    M.placeDial()
end

local function buildDial()
    dial = rimButton("dial", "Dial", nil, function()
        return { dial.day and "Day" or "Night", M.db().locked and "The map is locked." or "Drag it anywhere on the map." }
    end, nil, moveDial)
    dial.day = isDay()
    dial.ownGlyph = function()
        return DIAL_ART .. (dial.day and "Sun" or "Moon") .. (M.db().dialStyle == "line" and "Line" or "Solid")
    end
    M.dial = dial
    M.placeDial()
end

-- ---- the group finder's eye -----------------------------------------------------------------------------------------
-- The game hangs its group finder button (QueueStatusButton) 68 units down and left of its minimap's centre, the rim of
-- its own round map: on this map that is in the middle of the land (LUCRYN's screenshot, 2026-12-26). It goes to the
-- bottom left corner instead, over the land on every zoom. Only its anchor and its layer are touched; clicks, menu and
-- tooltip stay the game's. Moved in Edit Mode, or by another addon, it is theirs: only the game's own spot is replaced.
local EYE_IN = 16    -- from the map's edges to the eye, as the dial: clear of the resize grip
local EYE_GAP = 6    -- between the eye and the dial
local eye, eyeKey, eyeLate
local eyeHome        -- the game's own anchor and layer, for when the setting goes off

local function eyeIsOurs()
    local _, relative = eye:GetPoint(1)
    if relative ~= Minimap and relative ~= M.window then return false end
    return not eye.IsInDefaultPosition or eye:IsInDefaultPosition() ~= false
end

-- Edit Mode wraps SetPoint and ClearAllPoints with its own bookkeeping; the plain ones leave that alone.
local function hangEye(...)
    (eye.ClearAllPointsBase or eye.ClearAllPoints)(eye)
    ;(eye.SetPointBase or eye.SetPoint)(eye, ...)
end

function M.placeQueueEye()
    if not eye then return end
    if eye:IsProtected() and InCombatLockdown() then eyeLate = true return end
    eyeLate = nil
    if not eyeIsOurs() then
        if eyeKey then   -- Edit Mode took it: its layer goes back to the game's
            eyeKey = nil
            eye:SetFrameStrata(eyeHome.strata)
            eye:SetFrameLevel(eyeHome.level)
        end
        return
    end
    if not M.db().queueCorner then
        if eyeKey then
            eyeKey = nil
            hangEye(unpack(eyeHome.point))
            eye:SetFrameStrata(eyeHome.strata)
            eye:SetFrameLevel(eyeHome.level)
        end
        return
    end
    local k = eye:GetEffectiveScale() / M.window:GetEffectiveScale()   -- the eye has a size of its own in Edit Mode
    local half = eye:GetWidth() * k / 2
    local width, height = M.window:GetWidth(), M.window:GetHeight()
    local radius = M.cornerRadius()
    local x, y = M.dialInside(half + EYE_IN - width / 2, half + EYE_IN - height / 2, width, height, radius, half + 2)
    if dial and dial:IsShown() then
        local mx, my = M.window:GetCenter()
        local dx, dy = dial:GetCenter()
        local apart = half + dial:GetWidth() / 2 + EYE_GAP
        if dx and mx and (dx - mx - x) ^ 2 + (dy - my - y) ^ 2 < apart * apart then   -- both are discs
            dx, dy = dx - mx, dy - my
            x = dx + math.sqrt(math.max(0, apart * apart - (dy - y) ^ 2))   -- beside it, toward the middle
            x, y = M.dialInside(x, y, width, height, radius, half + 2)
        end
    end
    local key = string.format("%.2f:%.2f:%.3f", x + width / 2, y + height / 2, k)
    if key == eyeKey then return end
    eyeKey = key
    hangEye("CENTER", M.window, "BOTTOMLEFT", (x + width / 2) / k, (y + height / 2) / k)
    eye:SetFrameStrata(chrome:GetFrameStrata())   -- on the far zoom the land lies over the game's own layer
    eye:SetFrameLevel(chrome:GetFrameLevel() + 9)
end

-- What had to wait for the end of a fight.
function M.queueEyeAfterFight()
    if eyeLate then M.placeQueueEye() end
end

local function takeEye()
    eye = QueueStatusButton
    if type(eye) ~= "table" or not eye.GetPoint then eye = nil return end
    eyeHome = { strata = eye:GetFrameStrata(), level = eye:GetFrameLevel(), point = { "CENTER", Minimap, "CENTER", -68, -68 } }
    local function note(point, relative, relativePoint, x, y)
        if relative == "Minimap" then relative = Minimap end
        if relative == Minimap then eyeHome.point = { point, relative, relativePoint, x, y } end
        return relative
    end
    note(eye:GetPoint(1))
    -- Edit Mode puts it back with every layout and size change.
    hooksecurefunc(eye, "SetPoint", function(_, ...)
        local relative = note(...)
        if relative == Minimap or relative == M.window then eyeKey = eyeKey and "" end
        M.placeQueueEye()
    end)
end

-- ---- building -------------------------------------------------------------------------------------------------------

function M.buildChrome()
    -- Over the map and what other addons hang on the game's frame, above the overlay's marks (20 + up to 6), under its
    -- home button (+10); the badges and buttons above the column of addon buttons beside the map (+12).
    chrome = CreateFrame("Frame", "ImmersiveMapChrome", UIParent)
    chrome:SetFrameStrata(M.overlay:GetFrameStrata())
    chrome:SetFrameLevel(M.overlay:GetFrameLevel() + 7)
    chrome:SetAllPoints(M.window)
    M.chrome = chrome

    box = CreateFrame("Frame", nil, chrome)
    box:SetPoint("TOPLEFT", M.window, "TOPLEFT", -BOX, BOX)
    box:SetPoint("BOTTOMRIGHT", M.window, "BOTTOMRIGHT", BOX, -BOX)
    M.chromeBox = box

    bandHost = CreateFrame("Frame", nil, chrome)
    bandHost:SetPoint("TOPLEFT", box, "TOPLEFT", -BAND_OUT, BAND_OUT)
    bandHost:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", BAND_OUT, -BAND_OUT)
    band = panel(bandHost, "MiniFrame", 0.25, "ARTWORK")
    band:SetEdge(14)

    -- The shadow lies under everything of the map (it shows only round it).
    shadowHost = CreateFrame("Frame", "ImmersiveMapChromeShadow", UIParent)
    shadowHost:SetFrameStrata("BACKGROUND")
    shadowHost:SetFrameLevel(0)
    shadowHost:SetPoint("TOPLEFT", box, "TOPLEFT", -20, 12)
    shadowHost:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 20, -28)
    shadow = panel(shadowHost, "MiniShadow", 0.25)
    shadow:SetEdge(28)
    -- Its middle is solid dark: under the map it is never meant to show, and it must not wherever the map leaves a gap.
    shadow.pieces[5]:SetAlpha(0)
    M.chromeShadow = shadowHost

    -- The shade just inside the band: over the land, under the route and the marks (Canvas.lua keeps its level).
    vignetteHost = CreateFrame("Frame", nil, M.view)
    vignetteHost:SetAllPoints(M.view)
    vignetteHost:EnableMouse(false)
    vignette = panel(vignetteHost, "MiniVignette", 0.25)
    vignette:SetEdge(26)
    M.vignetteHost = vignetteHost
    M.layVignette()

    title = CreateFrame("Button", "ImmersiveMapTitle", chrome)
    title:SetFrameLevel(chrome:GetFrameLevel() + 8)
    title:EnableMouse(true)
    title.bg = panel(title, "MiniBadge", 0.125)
    title.bg:SetEdge(4)
    zoneLabel = label(title, 14)
    zoneLabel:SetPoint("CENTER", title, "CENTER", 0, 0)
    title:SetSize(80, 22)
    M.hookHandle(title, function() M.openWorldMap() end)
    title:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(zoneLabel:GetText() or "", 1, 0.82, 0)
        local zone = M.plain(GetZoneText())
        if zone and zone ~= "" and zone ~= zoneLabel:GetText() then GameTooltip:AddLine(zone, 1, 1, 1) end
        GameTooltip:AddLine("Click: the world map.  Drag: move the map.", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Right-click: settings.  Shift + click: your location into chat.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    title:HookScript("OnLeave", function() GameTooltip:Hide() end)
    M.titleBadge, M.zoneBadgeText = title, zoneLabel

    footer = CreateFrame("Button", "ImmersiveMapFooter", chrome)
    footer:SetFrameLevel(chrome:GetFrameLevel() + 8)
    footer:EnableMouse(true)
    footer.bg = panel(footer, "MiniBadge", 0.125)
    footer.bg:SetEdge(4)
    for _, part in ipairs({ "coords", "heading", "clock" }) do
        local separator = footer:CreateTexture(nil, "ARTWORK")
        separator:SetColorTexture(SEPARATOR[1], SEPARATOR[2], SEPARATOR[3], 1)
        separator:SetSize(1, 12)
        footerParts[part] = { label = label(footer, 13), separator = separator }
    end
    footer:SetSize(80, 21)
    M.hookHandle(footer, function()
        if overText(footerParts.clock.label) then openClock() end
    end)
    footer:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(M.locationLine() or "", 1, 0.82, 0)
        GameTooltip:AddLine("Click the clock: the game's clock and alarm.  Drag: move the map.", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Right-click: settings.  Shift + click: your location into chat.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    footer:HookScript("OnLeave", function() GameTooltip:Hide() end)
    M.footerBadge, M.footerParts = footer, footerParts

    -- The spot under the cursor, at the frame's bottom left while the mouse is over the map (asked by LUCRYN,
    -- 2026-12-20: a line over the map read as the same coordinates twice). The badges' plate, font and gold, with a
    -- small crosshair so it is not taken for where you stand.
    cursorBadge = CreateFrame("Frame", "ImmersiveMapCursorBadge", chrome)
    cursorBadge:SetFrameLevel(chrome:GetFrameLevel() + 8)
    cursorBadge:EnableMouse(false)
    cursorBadge.bg = panel(cursorBadge, "MiniBadge", 0.125)
    cursorBadge.bg:SetEdge(4)
    cursorBadge.icon = cursorBadge:CreateTexture(nil, "OVERLAY")
    cursorBadge.icon:SetTexture(ART .. "Glyphs\\32\\MiniRecenter.tga", nil, nil, "TRILINEAR")
    cursorBadge.text = label(cursorBadge, 13)
    cursorBadge.text:SetJustifyH("LEFT")
    cursorBadge:Hide()
    cursorMeasure = label(chrome, 13)
    cursorMeasure:SetAlpha(0)
    M.cursorBadge = cursorBadge

    buildButtons()
    takeEye()
    buildDial()
    M.rimButtons = buttons
    M.layoutChrome(true)
end

-- The shade's level over the land: the canvas moves its layer with the mode (Canvas.lua, M.setCanvasLayer).
function M.layVignette()
    if not vignetteHost then return end
    vignetteHost:SetFrameStrata(M.view:GetFrameStrata())
    vignetteHost:SetFrameLevel(M.view:GetFrameLevel() + 2)
end

-- ---- laying out -----------------------------------------------------------------------------------------------------

-- How far the S letter and the cursor's coordinates rise so that the lower badge does not cover them; 0 while it lies
-- below the map, as it does at its usual size.
function M.badgeLift()
    if not (footer and footer:IsShown()) then return 0 end
    return math.max(0, footer:GetHeight() - BADGE_OUT - BOX + 2)
end

local function badgesOn()
    local db = M.db()
    return db.badges and true or false
end

-- The texts of the badges: the zone (in its PvP colour if chosen) and the coordinates, heading and clock.
local function fillBadges()
    local db = M.db()
    local on = badgesOn()
    local zone = on and db.zone and (M.plain(GetMinimapZoneText()) or "") or ""
    if zone == "" and on and db.zone then zone = M.plain(GetZoneText()) or "" end
    title:SetShown(on and db.zone and zone ~= "" and true or false)
    setFont(zoneLabel, tonumber(db.badgeZoneSize) or 14)
    if zoneLabel:GetText() ~= zone then zoneLabel:SetText(zone) end
    local r, g, b = TEXT[1], TEXT[2], TEXT[3]
    if db.badgePvp and GetZonePVPInfo then
        local kind = M.plain((GetZonePVPInfo()))
        if kind == "sanctuary" then r, g, b = 0.41, 0.8, 0.94
        elseif kind == "friendly" then r, g, b = 0.1, 1, 0.1
        elseif kind == "hostile" then r, g, b = 1, 0.1, 0.1
        elseif kind == "contested" then r, g, b = 1, 0.7, 0 end
    end
    zoneLabel:SetTextColor(r, g, b)
    local zoneSize = zoneLabel.fontSize or 14
    title:SetSize(math.max(40, textWidth(zoneLabel) + 38), zoneSize + 8)

    local texts = {
        coords = on and db.coords and (M.coordsLine() or "--, --") or nil,
        heading = on and db.heading and (function()   -- the Strip page's choices, like the zone, coords and clock
            local facing = M.plain(GetPlayerFacing())
            return facing and (M.compassDegrees(facing) .. "\194\176") or nil
        end)() or nil,
        clock = on and db.clock and M.clockLine() or nil,
    }
    local size = tonumber(db.badgeInfoSize) or 13
    local x, first, shown = 10, true, false
    for _, part in ipairs({ "coords", "heading", "clock" }) do
        local p = footerParts[part]
        local text = texts[part]
        p.label:SetShown(text ~= nil)
        p.separator:Hide()
        if text then
            shown = true
            setFont(p.label, size)
            if p.label:GetText() ~= text then p.label:SetText(text) end
            if not first then
                p.separator:ClearAllPoints()
                p.separator:SetPoint("LEFT", footer, "LEFT", x + 6, 0)
                p.separator:SetHeight(math.max(8, size - 1))
                p.separator:Show()
                x = x + 13
            end
            p.label:ClearAllPoints()
            p.label:SetPoint("LEFT", footer, "LEFT", x, 0)
            x = x + textWidth(p.label)
            first = false
        end
    end
    footer:SetShown(shown)
    footer:SetSize(math.max(40, x + 10), size + 8)
end

-- Which buttons show now.
local function shownButtons()
    local db = M.db()
    local list = {}
    if not db.rim then return list end
    list.calendar = db.rimCalendar and true or nil
    list.mail = db.rimMail and M.hasNewMail() and true or nil
    list.party = db.rimParty and M.inGroup() and true or nil
    list.addons = M.rimOn("addons") or nil
    list.layers = db.rimLayers and true or nil
    list.home = db.rimHome and (db.rimHomeAlways or M.away) and true or nil
    list.tracking = db.rimTracking and M.trackingButton and M.trackingButton() and true or nil
    return list
end

-- Neighbours in a straight line on the rim, no more than JOIN_GAP apart, share one pill like OpenMiniMap's (the mail
-- and the calendar at the top right): the first gets the pill's left or top end, the last its other end, any between its
-- middle, each stretched to meet the next, with a thin line between them and one soft shadow under the whole pill. The
-- addon grid keeps its own bigger disc.
local JOIN_GAP = 8
local pillShadows = {}
local function joinButtons(list)
    for _, item in ipairs(list) do item.button.joined = nil end
    local used, groups = {}, {}
    for _, axis in ipairs({ "H", "V" }) do
        local sorted = {}
        for _, item in ipairs(list) do sorted[#sorted + 1] = item end
        table.sort(sorted, function(a, c)
            if axis == "H" then return a.x < c.x end
            return a.y > c.y   -- top first
        end)
        for _, first in ipairs(sorted) do
            if not used[first] then
                local run, last = { first }, first
                for _, item in ipairs(sorted) do
                    if item ~= first and not used[item] then
                        local along = axis == "H" and item.x - last.x or last.y - item.y
                        local across = math.abs(axis == "H" and item.y - first.y or item.x - first.x)
                        local gap = along - (item.size + last.size) / 2
                        if along > 0 and across <= 2 and gap >= -1 and gap <= JOIN_GAP then
                            run[#run + 1] = item
                            last = item
                        end
                    end
                end
                if #run > 1 then
                    for _, item in ipairs(run) do used[item] = true end
                    groups[#groups + 1] = { axis = axis, items = run }
                end
            end
        end
    end
    for g, group in ipairs(groups) do
        local run, axis = group.items, group.axis
        for i, item in ipairs(run) do
            local before, after = run[i - 1], run[i + 1]
            local function half(other)
                if not other then return 0 end
                local along = axis == "H" and math.abs(other.x - item.x) or math.abs(other.y - item.y)
                return (along - (item.size + other.size) / 2) / 2
            end
            local a, z = half(before), half(after)
            local part = i == 1 and (axis == "H" and "Left" or "Top") or i == #run and (axis == "H" and "Right" or "Bottom")
                or "Middle"
            local joined = { asset = "MiniJoin" .. axis .. part,
                width = item.size + (axis == "H" and a + z or 0), height = item.size + (axis == "V" and a + z or 0),
                x = axis == "H" and (z - a) / 2 or 0, y = axis == "V" and (a - z) / 2 or 0, divider = after ~= nil }
            local b = item.button
            b.joined = joined
            if after then
                b.divider:ClearAllPoints()
                local thin = 1
                if axis == "H" then
                    b.divider:SetTexture(ART .. "MiniJoinDivider.tga", nil, nil, "TRILINEAR")
                    b.divider:SetPoint("CENTER", b, "CENTER", joined.x + joined.width / 2, 0)
                    b.divider:SetSize(thin * 2, item.size * 0.54)
                else
                    b.divider:SetTexture(ART .. "MiniJoinDividerHorizontal.tga", nil, nil, "TRILINEAR")
                    b.divider:SetPoint("CENTER", b, "CENTER", 0, joined.y - joined.height / 2)
                    b.divider:SetSize(item.size * 0.54, thin * 2)
                end
            end
        end
        -- One shadow under the whole pill, in three pieces: two round ends and the stretched middle.
        local shadow = pillShadows[g]
        if not shadow then
            shadow = {}
            for i = 1, 3 do
                shadow[i] = chrome:CreateTexture(nil, "BACKGROUND")
                shadow[i]:SetAlpha(0.55)
            end
            pillShadows[g] = shadow
        end
        local first, last = run[1], run[#run]
        local thickness = first.size + 16
        local length = (axis == "H" and math.abs(last.x - first.x) or math.abs(last.y - first.y)) + first.size + 16
        local cap = thickness / 2
        local cx, cy = (first.x + last.x) / 2, (first.y + last.y) / 2 - 2
        local cursor = -length / 2
        for i, piece in ipairs(shadow) do
            local extent = i == 2 and math.max(1, length - 2 * cap) or cap
            local along = cursor + extent / 2
            piece:SetTexture(ART .. "MiniJoinShadow" .. axis .. i .. ".tga", nil, nil, "TRILINEAR")
            piece:ClearAllPoints()
            piece:SetPoint("CENTER", M.window, "CENTER", cx + (axis == "H" and along or 0), cy + (axis == "V" and -along or 0))
            piece:SetSize(axis == "H" and extent or thickness, axis == "V" and extent or thickness)
            piece:Show()
            cursor = cursor + extent
        end
    end
    for g = #groups + 1, #pillShadows do
        for _, piece in ipairs(pillShadows[g]) do piece:Hide() end
    end
    M.buttonPills = groups   -- for the tests
end

local function layButtons(shown)
    local db = M.db()
    local hw, hh = rimHalf()
    local size = buttonSize()
    local k = size / 26
    local taken = badgeBoxes()
    local spots = type(db.rimSpots) == "table" and db.rimSpots or {}
    for _, key in ipairs(order) do
        local b = buttons[key]
        local wanted = spots[key] or defaultT(key, hw, hh, k)
        local own = size * (b.sizeShare or 1)
        local t = freeT(wanted, own / 2 + PAD / 2, hw, hh, taken)
        -- No room left on the frame: the button stays away rather than lie on another one (buttons come in `order`,
        -- so the calendar, mail, grid and pin keep their places before the home button and the tracking).
        b.noRoom = t == nil and shown[key] and true or nil
        if not t then t = wanted end
        local x, y = M.rimPoint(t, hw, hh)
        b:SetSize(own, own)
        b:ClearAllPoints()
        b:SetPoint("CENTER", M.window, "CENTER", x, y)
        b.t = t
        if not b.isSpot then
            fitArt(b, own / 26)
            b:SetShown(shown[key] and not b.noRoom and true or false)
            paint(b)
        end
        -- A button that shows keeps its spot; one that is off leaves room for the others.
        if shown[key] and not b.noRoom then
            local half = own / 2
            table.insert(taken, { x - half, x + half, y - half, y + half })
        end
    end
    local joinable = {}
    for _, key in ipairs(order) do
        local b = buttons[key]
        if shown[key] and not b.noRoom and not b.isSpot and key ~= "addons" then
            local x, y = M.rimPoint(b.t, hw, hh)
            table.insert(joinable, { button = b, x = x, y = y, size = b:GetWidth() })
        end
    end
    joinButtons(joinable)
    for _, key in ipairs(order) do
        if not buttons[key].isSpot then paint(buttons[key]) end
    end
    if buttons.calendar.day then setFont(buttons.calendar.day, 9 * k) end
end

-- Lays everything out again when something it depends on changed; force: at once.
function M.layoutChrome(force)
    if not chrome then return end
    local db = M.db()
    local gilded = M.borderStyle().gilded and true or false
    band:SetShown(gilded)
    vignette:SetShown(gilded)
    shadowHost:SetShown(gilded and chrome:IsShown())
    fillBadges()
    title:ClearAllPoints()
    title:SetPoint("TOP", box, "TOP", 0, BADGE_OUT)
    footer:ClearAllPoints()
    footer:SetPoint("BOTTOM", box, "BOTTOM", 0, -BADGE_OUT)
    local shown = shownButtons()
    local key = string.format("%.1f:%.1f:%s:%s:%.1f:%.1f:%s:%s", M.window:GetWidth(), M.window:GetHeight(),
        tostring(db.rimSize), tostring(gilded), title:IsShown() and title:GetWidth() or 0,
        footer:IsShown() and footer:GetWidth() or 0, tostring(title:GetHeight()), tostring(footer:GetHeight()))
    for _, name in ipairs(order) do key = key .. (shown[name] and "1" or "0") end
    for name, t in pairs(type(db.rimSpots) == "table" and db.rimSpots or {}) do key = key .. name .. t end
    if not force and key == layoutKey then return end
    layoutKey = key
    layButtons(shown)
    M.placeDial()
    if M.trackingButton and M.trackingButton() and M.placeMapButtons then M.placeMapButtons() end
    if cursorBadge:IsShown() then M.showCursorBadge(cursorBadge.text:GetText(), true) end
    if M.hangWindow then M.hangWindow() end   -- what reaches out of the window stays on the screen
    M.chromeLaidOut = (M.chromeLaidOut or 0) + 1   -- for the tests
end

-- While the map grows or shrinks under the mouse (Map.lua, followGrow), on every frame of that moment: what stands at a
-- distance from the map's middle goes along with the frame. The rest hangs on the frame itself, and M.layoutChrome lays
-- it all once the size has landed. (LUCRYN's screenshot, 2026-12-28: the buttons stood in the air beside the map.)
function M.rideChrome()
    if chrome and chrome:IsShown() then
        layButtons(shownButtons())
        M.placeDial()
    end
    if M.rideLights then M.rideLights() end
end

-- A few times a second (M.updateSlow): the texts, the mail, the calendar's day and invitations, the home button and
-- the arrows' glow; the layout only when one of them changed its size or what shows.
function M.updateChrome()
    if not chrome then return end
    local db = M.db()
    if buttons.calendar.day then
        local day = tostring(calendarDay())
        if buttons.calendar.day:GetText() ~= day then buttons.calendar.day:SetText(day) end
        buttons.calendar.dot:SetShown(pendingInvites() > 0)
    end
    buttons.home:SetAlpha(M.away and 1 or 0.7)
    if db.dial and dial.day ~= isDay() then
        dial.day = not dial.day
        paint(dial)
        if GameTooltip:GetOwner() == dial then showTip(dial) end
    end
    M.layoutChrome(false)
end

-- Shows the frame with the map and gives it the map's opacity (Info.lua, M.applyAlphas); seen nil: visibility only.
function M.showChrome(seen)
    if not chrome then return end
    local on = M.overlay:IsShown()
    chrome:SetShown(on)
    if seen then chrome:SetAlpha(seen) end
    shadowHost:SetShown(on and M.borderStyle().gilded and true or false)
    if seen then shadowHost:SetAlpha(seen * M.terrainAlpha()) end
end

-- ---- the cursor's badge -------------------------------------------------------------------------------------------

M.CURSOR_BADGE_IN = 18   -- its left edge, this far in from the frame box's left edge

-- With the badges on, the cursor's coordinates go on their own badge instead of the line over the map.
function M.cursorBadgeOn()
    local db = M.db()
    return chrome ~= nil and db.badges and db.cursorCoords and true or false
end

local function cursorFontSize() return tonumber(M.db().badgeInfoSize) or 13 end

-- The badge's size for a text (the widest coordinates when none is given).
function M.cursorBadgeSize(text)
    local size = cursorFontSize()
    setFont(cursorMeasure, size)
    cursorMeasure:SetText(text or "88.8, 88.8")
    local icon = size
    return 8 + icon + 5 + textWidth(cursorMeasure) + 9, size + 8, icon
end

-- Shows the badge with this text, or hides it (nil). Returns whether the badge stands in for the line over the map.
-- force: lay it out again with the same text (a size changed).
function M.showCursorBadge(text, force)
    if not cursorBadge then return false end
    local on = M.cursorBadgeOn()
    if not on or not text or text == "" then
        cursorBadge:Hide()
        return on
    end
    if force or cursorBadge.text:GetText() ~= text or not cursorBadge:IsShown() then
        local size = cursorFontSize()
        setFont(cursorBadge.text, size)
        cursorBadge.text:SetText(text)
        local width, height, icon = M.cursorBadgeSize(text)
        cursorBadge:SetSize(width, height)
        cursorBadge.icon:SetSize(icon, icon)
        cursorBadge.icon:ClearAllPoints()
        cursorBadge.icon:SetPoint("LEFT", cursorBadge, "LEFT", 8, 0)
        cursorBadge.text:ClearAllPoints()
        cursorBadge.text:SetPoint("LEFT", cursorBadge.icon, "RIGHT", 5, 0)
        cursorBadge:ClearAllPoints()
        cursorBadge:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", M.CURSOR_BADGE_IN, -BADGE_OUT)
        -- On a small map it would run into the coordinates and clock: then it stands just left of them.
        if footer:IsShown() then
            local right = -chromeWidth() / 2 - BOX + M.CURSOR_BADGE_IN + width
            if right > -footer:GetWidth() / 2 - PAD then
                cursorBadge:ClearAllPoints()
                cursorBadge:SetPoint("BOTTOMRIGHT", footer, "BOTTOMLEFT", -PAD, 0)
            end
        end
    end
    cursorBadge:Show()
    return true
end

-- Whether the mouse is over the frame round the map, a badge or a round button.
function M.chromeHovered()
    if not (chrome and chrome:IsShown()) then return false end
    if box:IsMouseOver() or title:IsMouseOver() or footer:IsMouseOver() then return true end
    for _, b in pairs(buttons) do
        if not b.isSpot and b:IsShown() and b:IsMouseOver() then return true end
    end
    return false
end

-- Puts the dragged buttons back where they start.
function M.resetRimButtons()
    M.db().rimSpots = nil
    M.db().dialSpot = nil
    M.layoutChrome(true)
end
