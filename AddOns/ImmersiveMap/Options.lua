-- ImmersiveMap: the settings window, the slash commands and the start-up (ADR 0138, ADR 0203).
--
-- The settings live in our own window, `ImmersiveMapOptions`, built from the game's own frame, check boxes, sliders,
-- drop-downs and buttons, so it looks like the game's settings: pages on the left (Map, On the far map, Strip, Addon
-- buttons, Size and opacity, About), the settings of one page on the right. The map stays in sight and every change
-- shows at once; opening it never goes through the game's settings panel, which addon code could taint, so it also
-- opens in combat. The game's AddOns list keeps a small page with a button that opens it.

local M = ImmersiveMap
local skin = M.skin

local W, H, NAV, PAD, TOP = 680, 590, 170, 20, 64
local CW = W - NAV - 2 * PAD   -- width of a page
local BESIDE = 230             -- the second column of short checks
local GOLD = "|cffffd100"

M.OPTION_PAGES = {
    { key = "map", label = "Map" },
    { key = "frame", label = "Frame and buttons" },
    { key = "far", label = "On the far map" },
    { key = "strip", label = "Strip" },
    { key = "buttons", label = "Addon buttons" },
    { key = "size", label = "Size and opacity" },
    { key = "about", label = "About" },
}

-- What a check does besides saving itself.
local APPLY = {
    rotate = function() M.setRotating(M.db().rotate) end,
    hoverGrow = function() M.setGrown(false) end,
    curiosPins = function() M.scanPins() end,
    targetsOnly = function() M.scanPins() end,
    strip = function() M.applyGameParts() M.updateTexts() end,
    calendar = function() M.applyGameParts() M.updateTexts() end,
    mail = function() M.applyGameParts() M.updateTexts() end,
    dial = function() M.placeDial() end,
    queueCorner = function() M.placeQueueEye() end,
    clock12 = function() M.updateTexts() end,
    stripFrame = function() M.applyStripShape() end,
    easterEggs = function() if M.placeLights then M.placeLights() end end,
}
-- The gilded look's badges and round buttons (Chrome.lua): the strip, the game's mail and calendar and the home and
-- tracking buttons depend on them.
local function applyChrome()
    M.applyGameParts()
    M.updateTexts()
    M.layoutChrome(true)
    M.applyAlphas()
end
for _, key in ipairs({ "badges", "badgePvp", "rim", "rimCalendar", "rimMail", "rimAddons",
    "rimLayers", "rimHome", "rimTracking", "rimHomeAlways", "rimParty" }) do
    APPLY[key] = applyChrome
end
-- The round grid button stands in for the bar button (Buttons.lua).
for _, key in ipairs({ "rim", "rimAddons" }) do
    APPLY[key] = function() applyChrome() M.applyButtons() end
end
-- The Strip page's texts the gilded look's badges take too.
local BADGE_TEXTS = { zone = true, coords = true, heading = true, clock = true, clock12 = true }
for _, key in ipairs({ "zone", "coords", "heading", "clock", "clock12", "compass", "groupDots", "partyGlow", "places", "quests",
    "questNames", "corpse", "vignettes", "edgeArrows", "curiosPins", "cursorCoords" }) do
    local before = APPLY[key]
    APPLY[key] = function()
        if before then before() end
        if BADGE_TEXTS[key] then
            if M.updateChrome then M.updateChrome() end
            M.layoutChrome(true)
        end
        if M.syncLayers then M.syncLayers() end
        if key == "groupDots" or key == "partyGlow" then M.paintParty() M.forceLayout() end
    end
end

local SHAPES = { { key = "wide", label = "Wide (rectangle)" }, { key = "square", label = "Square" },
    { key = "rounded", label = "Rounded corners" }, { key = "round", label = "Round" } }
local BORDER_LABELS = { none = "None", thin = "Thin", thick = "Thick", gold = "Gold", silver = "Silver", bronze = "Bronze",
    class = "Class colour", brass = "Painted brass", frost = "Frosted silver", wood = "Carved wood",
    garland = "Pine garland", gilded = "Gilded (OpenMiniMap)" }
local DIAL_STYLES = { { key = "solid", label = "Solid gold" }, { key = "line", label = "Gold outline" } }
local LIGHT_STYLES = { { key = "blink", label = "Blink" }, { key = "breathe", label = "Breathe slowly" } }
local STRIP_PLACES = { { key = "below", label = "Under the map" }, { key = "above", label = "Above the map" } }
local MAP_BUTTON_PLACES = { { key = "map", label = "On the map" }, { key = "strip", label = "On the strip" },
    { key = "hidden", label = "Hidden" } }

local function borderChoices()
    local list = {}
    for _, style in ipairs(M.BORDERS) do table.insert(list, { key = style.key, label = BORDER_LABELS[style.key] or style.key }) end
    return list
end

local opt   -- the window
M.optionsWindow = function() return opt end   -- for the tests

-- The game's template when the client has it, else a plain frame (the caller then dresses it).
local function make(kind, name, parent, templates)
    for _, template in ipairs(templates or {}) do
        local ok, frame = pcall(CreateFrame, kind, name, parent, template)
        if ok and frame then return frame, template end
    end
    return CreateFrame(kind, name, parent), nil
end

function M.version()
    return C_AddOns.GetAddOnMetadata(M.NAME, "Version")
end

-- ---- sync -----------------------------------------------------------------------------------------------------------

local function syncOptions()
    if not opt or not opt.ready then return end
    local db = M.db()
    opt.syncing = true
    for _, check in ipairs(opt.checks) do
        local on = db[check.key]
        if check.key == "rotate" and on == nil then on = M.rotating() end   -- until chosen here, the game's own setting
        check:SetChecked(on and true or false)
        -- A line under a check that is off stays settable, only dimmed.
        -- The texts on the Strip page also pick the badges' texts: with the badges on they are live, strip or no strip.
        local dimmed = check.under and not db[check.under] and not (check.under == "strip" and db.badges and BADGE_TEXTS[check.key])
        skin.muted(check.label, dimmed)
    end
    for _, s in ipairs(opt.sliders) do
        s:SetValue(db[s.key])
        s.paintFill(s, db[s.key])
        s.showValue(db[s.key])
    end
    for _, d in ipairs(opt.drops) do d:sync() end
    opt.syncing = false
    if opt.buttonsNote then
        local other = M.otherCollector()
        if other then
            opt.buttonsNote:SetText(other .. "'s minimap collector is on and holds the addons' buttons, so they are left "
                .. "to it. The menu still works. Turn it off in " .. other .. " to use the choice above.")
        else
            local all = M.buttonEntries()
            local shown = #M.shownButtonEntries(all)
            opt.buttonsNote:SetText(#all .. " addon buttons found" .. (shown < #all and (", " .. (#all - shown) .. " of them taken off") or "")
                .. ". A taskbar addon (ForeverTaskbar) may hold them too; "
                .. "leave them where they are then.")
        end
    end
    if opt.buttonList then opt.buttonList() end
    if M.syncLayers then M.syncLayers() end
    if opt.stripNote then
        opt.stripNote:SetText(M.db().badges
            and "|cffffd200The gilded look's badges stand in for the strip.|r Zone name, Coordinates, Heading, Clock and 12-hour clock below pick their texts. Their sizes are on Frame and buttons."
            or "")
    end
    if opt.wideNote then
        local gridded = M.rimOn and M.rimOn("addons")
        opt.wideNote:SetText(M.db().buttons == "game" and not M.otherCollector() and (M.isWide() or gridded)
            and (gridded and "The addons' own buttons are in the box the grid button on the frame opens."
                or "On the wide map the addons' own buttons would hang in its middle, so they are in the menu instead.")
            or "")
    end
    if opt.menuHelp then
        opt.menuHelp:SetText(GOLD .. M.menuKeyLabel() .. "|r on the strip opens the menu of addon buttons, in every "
            .. "choice above. A right click on the strip stays these settings.")
    end
end
M.syncOptions = syncOptions

function M.setOption(key, on)
    M.db()[key] = on and true or false
    if APPLY[key] then APPLY[key]() end
    if M.forceLayout then M.forceLayout() end
    syncOptions()
end

-- A choice from a drop-down.
local SET_CHOICE = {
    shape = function(value) M.setShape(value) end,
    border = function(value) M.setBorder(value) end,
    stripPlace = function(value) M.db().stripPlace = value M.placeStrip() end,
    buttons = function(value) M.db().buttons = value M.applyButtons() end,
    menuKey = function(value) M.db().menuKey = value end,
    lightsStyle = function(value) M.setLightsStyle(value) end,
    dialStyle = function(value) M.db().dialStyle = value M.placeDial() end,
    homePlace = function(value) M.db().homePlace = value M.applyGameParts() M.updateTexts() end,
    trackingPlace = function(value) M.db().trackingPlace = value M.applyGameParts() M.updateTexts() end,
}
function M.setChoice(key, value)
    SET_CHOICE[key](value)
    if M.forceLayout then M.forceLayout() end
    syncOptions()
end

-- ---- rows -----------------------------------------------------------------------------------------------------------

-- Each row remembers how far down its page reaches, so a page longer than the window scrolls (see buildWindow).
local function reach(page, y, h)
    if type(h) ~= "number" or h < 24 then h = 24 end
    page.depth = math.max(page.depth or 0, -y + h)
end

local function at(widget, page, x, y)
    widget:SetPoint("TOPLEFT", page, "TOPLEFT", x, y)
    reach(page, y, widget.GetHeight and widget:GetHeight())
    return widget
end

-- A section heading as in the game's settings: gold text and a faint gold line to the page's right edge.
local function heading(page, title, y)
    local fs = at(skin.label(page, "GameFontNormal"), page, 0, y)
    fs:SetText(title)
    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetColorTexture(1, 0.82, 0, 0.25)
    line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", page, "RIGHT", -10, 0)
    fs.line = line
    return y - 26
end

local function note(page, y, text, h)
    local fs = at(skin.label(page, "GameFontHighlightSmall", CW - 30), page, 2, y)
    fs:SetText(text)
    fs:SetTextColor(skin.MUTED[1], skin.MUTED[2], skin.MUTED[3])
    fs:SetSpacing(2)
    -- A note of more lines gets its height, so the game wraps it instead of cutting it off.
    if h and h > 18 then
        fs:SetJustifyV("TOP")
        fs:SetHeight(h - 2)
    end
    reach(page, y, h)
    return fs, y - (h or 18)
end

-- The game's check box with a white label; a click on the label toggles it too.
local function gameCheck(page, label, tipText, onClick)
    local c, template = make("CheckButton", nil, page, { "UICheckButtonTemplate" })
    if not template then return skin.check(page, label, tipText, onClick) end
    c:SetSize(26, 26)
    c.label = skin.label(c, "GameFontHighlight")
    c.label:SetPoint("LEFT", c, "RIGHT", 2, 1)
    c.label:SetText(label or "")
    local w = ({ c.label:GetStringWidth() })[1]
    if type(w) == "number" and w > 0 then c:SetHitRectInsets(0, -(w + 6), 0, 0) end
    c:SetScript("OnClick", function(self, ...)
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
            PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        end
        onClick(self, ...)
    end)
    if tipText then skin.tip(c, label, tipText) end
    return c
end

-- The game's drop-down (WowStyle1DropdownTemplate): one radio per choice. It keeps the API of skin.dropdown that the
-- tests and syncOptions use: `choices`, `sync()`, `choose(label)` and `selectedLabel()`.
local function gameDropdown(page, w, choices, get, set, title, tipText)
    local d, template = make("DropdownButton", nil, page, { "WowStyle1DropdownTemplate" })
    if not template or not d.SetupMenu then
        if d.Hide then d:Hide() end
        d = skin.dropdown(page, w, choices, get, set, title, tipText)
        function d:selectedLabel() return self:labelOf(get()) end
        return d
    end
    d:SetWidth(w)
    d.choices = choices
    d:SetupMenu(function(_, root)
        for _, choice in ipairs(choices) do
            root:CreateRadio(choice.label, function() return get() == choice.key end, function() set(choice.key) end)
        end
    end)
    function d:selectedLabel()
        for _, c in ipairs(choices) do if c.key == get() then return c.label end end
        return "?"
    end
    function d:sync() if self.GenerateMenu then self:GenerateMenu() end end
    function d:choose(label)
        for _, c in ipairs(choices) do
            if c.label == label then
                set(c.key)
                self:sync()
                return true
            end
        end
        return false
    end
    if tipText then skin.tip(d, title or "", tipText) end
    return d
end

-- The game's thin slider (MinimalSliderTemplate), as the game's settings use; the wheel steps it too.
local function gameSlider(page, name, w, low, high, step, onChange)
    local s, template = make("Slider", name, page, { "MinimalSliderTemplate" })
    if not template then
        if s.Hide then s:Hide() end
        return skin.slider(page, name, w, low, high, step, onChange)
    end
    s:SetSize(w, 19)
    s:SetMinMaxValues(low, high)
    s:SetValueStep(step or 1)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s.paintFill = function() end
    s:SetScript("OnValueChanged", function(self, v) if onChange then onChange(self, v) end end)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta)
        local scroll = page.scroll
        if scroll and (scroll:GetVerticalScrollRange() or 0) > 0 then
            scroll:GetScript("OnMouseWheel")(scroll, delta)
            return
        end
        self:SetValue(math.max(low, math.min(high, (self:GetValue() or low) + delta * (step or 1))))
    end)
    return s
end

-- The game's red push button.
local function button(page, w, label, onClick, tipText)
    local b, template = make("Button", nil, page, { "UIPanelButtonTemplate" })
    if not template then return skin.button(page, w, 24, label, onClick, tipText) end
    b:SetSize(w, 24)
    b:SetText(label)
    b:SetScript("OnClick", function(self, mouse) if onClick then onClick(self, mouse) end end)
    if tipText then skin.tip(b, label, tipText) end
    return b
end

-- A check; `under` indents it below the one it depends on, `beside` puts it in the second column of the row above.
local function check(page, y, key, label, tipText, under, beside)
    if beside then y = y + 26 end
    local x = (under and 22 or 0) + (beside and BESIDE or 0)
    local c = at(gameCheck(page, label, tipText, function(self) M.setOption(key, self:GetChecked()) end), page, x - 2, y + 4)
    c.key, c.under = key, under
    table.insert(opt.checks, c)
    return c, y - 26
end

local function dropRow(page, y, label, key, choices, tipText)
    at(skin.label(page, "GameFontHighlight"), page, 2, y - 6):SetText(label)
    local d = at(gameDropdown(page, 230, choices, function() return M.db()[key] end,
        function(value) M.setChoice(key, value) end, label, tipText), page, 170, y)
    table.insert(opt.drops, d)
    return d, y - 34
end

local function sliderRow(page, y, setting)
    local title = at(skin.label(page, "GameFontHighlight"), page, 2, y)
    title:SetText(setting.label)
    local value = skin.label(page, "GameFontNormal")
    value:SetPoint("TOPRIGHT", page, "TOPLEFT", 330, y)
    local s = at(gameSlider(page, "ImmersiveMapOptions_" .. setting.key, 326, setting.min, setting.max, setting.step,
        function(self, v)
            if opt.syncing then return end
            v = math.floor(v + 0.5)
            if setting.apply then setting.apply(v) else M.db()[setting.key] = v end
            self.showValue(M.db()[setting.key])
        end), page, 2, y - 18)
    s.key = setting.key
    s.showValue = function(v)
        if setting.show then value:SetText(setting.show(v)) return end
        value:SetText((v == 0 and setting.zero) or (v .. setting.unit))
    end
    -- A mark under the track where the setting used to be fixed (Home zoom: the game's widest).
    if setting.mark then
        local share = (setting.mark - setting.min) / (setting.max - setting.min)
        local tick = s:CreateTexture(nil, "OVERLAY")
        tick:SetColorTexture(1, 0.82, 0, 0.9)
        tick:SetSize(2, 7)
        tick:SetPoint("TOP", s, "BOTTOMLEFT", 8 + share * (326 - 16), 1)
        local label = skin.label(page, "GameFontDisableSmall")
        label:SetPoint("TOP", tick, "BOTTOM", 0, -1)
        label:SetText(setting.markLabel or "")
        s.mark, s.markLabel = tick, label
        y = y - 8
    end
    if setting.tip then
        skin.tip(s, setting.label, setting.tip)
        skin.tip(title, setting.label, setting.tip)
    end
    table.insert(opt.sliders, s)
    return s, y - 50
end

-- ---- pages ----------------------------------------------------------------------------------------------------------

local build = {}

function build.map(page)
    local y = heading(page, "Look", 0)
    at(button(page, 180, "Gilded look", function() M.applyLook("gilded") syncOptions() end,
        "OpenMiniMap's look: the gold frame, the zone and coordinates badges and the round buttons on the frame. The shape stays as it is."),
        page, 2, y)
    at(button(page, 180, "Classic look", function() M.applyLook("classic") syncOptions() end,
        "A plain look: a thin border and the strip under the map. The shape stays as it is."), page, 192, y)
    y = y - 34
    opt.shape, y = dropRow(page, y, "Shape", "shape", SHAPES)
    _, y = sliderRow(page, y, { key = "wideHeight", label = "Wide map's height", min = 40, max = 90, step = 5, unit = " % of its width",
        apply = function(value) M.setWideHeight(value) end,
        tip = "How high the wide shape is next to its width. The width stays; the land keeps the same yards from top to bottom." })
    opt.border, y = dropRow(page, y, "Border", "border", borderChoices())
    at(button(page, 180, "Reset size and place", function() M.resetPlace() syncOptions() end,
        "The map goes back to the game's minimap spot and its first size."), page, 2, y)
    y = y - 34
    -- Small steps for the last pixels (LUCRYN, 2026-12-20: "i'd rather have a bump down right left up arrow").
    for i, way in ipairs({ { "Left", -1, 0 }, { "Right", 1, 0 }, { "Up", 0, 1 }, { "Down", 0, -1 } }) do
        at(button(page, 88, way[1], function()
            local step = IsShiftKeyDown() and 1 or 5
            M.bumpPlace(way[2] * step, way[3] * step)
        end, "Moves the map 5 screen pixels; 1 with Shift held."), page, 2 + (i - 1) * 95, y)
    end
    y = y - 38
    y = heading(page, "On the map", y)
    _, y = check(page, y, "locked", "Lock position and size",
        "The mouse no longer moves or resizes the map. Dragging to look around still works.")
    _, y = check(page, y, "compass", "Compass letters")
    _, y = check(page, y, "faceLine", "A line where you face", nil, nil, true)
    _, y = check(page, y, "rotate", "Rotate with you",
        "The map turns so that where you face is up, as the game's own Rotate Minimap. Dragged or zoomed out past the game's own zoom, north stays up.")
    _, y = check(page, y, "smoothZoom", "Smooth zoom",
        "On the dragged or far zoomed map the mouse wheel glides to the next step; the way back onto you and growing under the mouse glide too.",
        nil, true)
    _, y = check(page, y, "hoverGrow", "Grow under the mouse",
        "With the mouse near the middle of the map, it grows away from its corner of the screen, and goes back when the mouse leaves it. How much, and how near the middle: Size and opacity page.")
    _, y = check(page, y, "indoorZoom", "Zoom in indoors",
        "Through a door the map zooms in, and eases back out to where it was when you leave. How close: Indoor zoom on the Size and opacity page.",
        nil, true)
    _, y = check(page, y, "cursorCoords", "Coordinates under the cursor",
        "Over the map, the zone coordinates of the spot under the mouse.")
    _, y = check(page, y, "dial", "Day and night dial",
        "A gold sun by day and a moon by night, on the map. Drag it anywhere inside the frame; it keeps to its corner when the map grows or changes size. It is as big as the round buttons.")
    _, y = check(page, y, "queueCorner", "Group finder in the corner",
        "The eye that shows while you look for a group sits in the map's bottom left corner. Off: the game's own spot, on the land. If you moved it in Edit Mode, it stays where you put it.",
        nil, true)
    _, y = dropRow(page, y, "Sun and moon", "dialStyle", DIAL_STYLES,
        "How the day and night dial is drawn: filled with gold, or thin gold lines like the calendar and the pin.")
    _, y = check(page, y, "easterEggs", "Seasonal surprises",
        "Small surprises on holidays. In December and up to 6 January: Christmas lights all round the map's frame. Off: none of them.")
    _, y = dropRow(page, y, "Christmas lights", "lightsStyle", LIGHT_STYLES,
        "How the lights round the map shine from 1 December to 6 January: blinking in turn, or all of them glowing up and fading slowly together.")
    y = heading(page, "Mouse on the map", y - 8)
    note(page, y, GOLD .. "Drag|r look around   " .. GOLD .. "Wheel|r zoom   " .. GOLD .. "Right click|r back to you\n"
        .. GOLD .. "Middle click|r or the home button: back to you and the home zoom\n"
        .. GOLD .. "Corners|r resize   " .. GOLD .. "Ctrl click|r waypoint, " .. GOLD .. "Ctrl right click|r clear it\n"
        .. GOLD .. "Alt click|r send the spot to your group", 72)
end

function build.frame(page)
    local y = heading(page, "Badges", 0)
    _, y = check(page, y, "badges", "Zone and coordinates badges",
        "The zone's name on a plate over the map's top edge, and the coordinates and the clock on one under its bottom edge, in place of the strip. Drag either to move the map; click the zone for the world map, the clock for the game's clock.")
    _, y = check(page, y, "badgePvp", "Zone in PvP colours", "Sanctuary blue, friendly green, hostile red, contested orange.", "badges")
    _, y = note(page, y, "Which texts show follows the Strip page's choices: zone name, coordinates, heading and clock (and its 12-hour clock).", 32)
    for _, setting in ipairs({
        { key = "badgeZoneSize", label = "Zone name size", min = 10, max = 20, step = 1, unit = "" },
        { key = "badgeInfoSize", label = "Coordinates and clock size", min = 10, max = 20, step = 1, unit = "" },
    }) do
        local key = setting.key
        setting.apply = function(v) M.db()[key] = v M.layoutChrome(true) end
        _, y = sliderRow(page, y, setting)
    end
    y = heading(page, "Round buttons on the frame", y)
    _, y = check(page, y, "rim", "Show them",
        "Round gold buttons that sit on the map's frame. Drag one to slide it along the frame (not while the map is locked).")
    _, y = check(page, y, "rimCalendar", "Calendar", "Today's date; a dot when an invitation waits.", "rim")
    _, y = check(page, y, "rimMail", "New mail", "Shows while new mail waits; the mouse over it names who sent it.", "rim", true)
    _, y = check(page, y, "rimAddons", "Addon buttons (grid)",
        "Opens the box of other addons' buttons, and stands in for the bar button. While OneForAll's minimap collector holds them, its bar has them and this button stays off.", "rim")
    _, y = check(page, y, "rimLayers", "What shows (pin)", "Turn your group, quests, flight points and more on or off, and set a waypoint.", "rim", true)
    _, y = check(page, y, "rimHome", "Back to you", "Shows while the map is dragged or zoomed away from home.", "rim")
    _, y = check(page, y, "rimTracking", "Tracking", "The game's tracking magnifier, on the frame.", "rim", true)
    _, y = check(page, y, "rimHomeAlways", "Back to you always shows", nil, "rim")
    _, y = check(page, y, "rimParty", "Your party", "Shows while you are in a group: turns the highlight of your party on and off.", "rim", true)
    _, y = sliderRow(page, y, { key = "rimSize", label = "Button size", min = 20, max = 40, step = 2, unit = " px",
        apply = function(v) M.db().rimSize = v M.layoutChrome(true) M.applyGameParts() end })
    at(button(page, 180, "Put the buttons back", function() M.resetRimButtons() end,
        "The round buttons go back to where they start on the frame, and the day and night dial to its corner."), page, 2, y)
    y = y - 38
    opt.wideNote = note(page, y, "", 46)
end

function build.far(page)
    local y = heading(page, "Marks beside the game's own minimap", 0)
    _, y = note(page, y, "The game draws its nodes, quests and dots in the map's middle, as far as it can see. Beside that, and on a dragged map, the addon draws these.", 32)
    _, y = check(page, y, "groupDots", "Your group",
        "Your party and raid as dots in class colours.")
    _, y = check(page, y, "places", "Flight points and dungeons", "Flight points and dungeon entrances.", nil, true)
    _, y = check(page, y, "partyGlow", "Highlight your party",
        "A big dot in the class colour with a gold ring and a soft glow for each of your party, over the game's own small dots too. In a raid: your own group. The round button with the two people on the frame does the same.", "groupDots")
    _, y = check(page, y, "quests", "Quests",
        "Your quests' objectives and areas, where the game's own quest marks are out of sight. The mouse over an area names its quest.")
    _, y = check(page, y, "questNames", "Quest names on the map", "Each quest's name under its mark, without the mouse.", "quests")
    _, y = check(page, y, "questAreasWithQuestie", "Quest areas with Questie",
        "With Questie its own quest marks show on this map, and the blue quest areas are left off. Tick this to show the areas as well. Without Questie the areas always show.", "quests")
    _, y = check(page, y, "corpse", "Your corpse", "While you are dead, your corpse; the mouse over it tells how far it is.")
    _, y = check(page, y, "vignettes", "Rares and treasures",
        "Rare monsters and treasures the game knows of nearby; the mouse over one names it.", nil, true)
    _, y = check(page, y, "groupPings", "Group pings", "A ring where someone in your group pings the minimap.")
    _, y = check(page, y, "edgeArrows", "Arrows on the edge",
        "Arrows on the map's edge toward your group, your corpse and the waypoint while they lie outside it, with the distance.",
        nil, true)
    y = heading(page, "ForeverCurios", y - 8)
    _, y = check(page, y, "curiosPins", "Pins of collectibles you miss", "Needs the ForeverCurios addon.")
    _, y = check(page, y, "targetsOnly", "Only those marked as targets", nil, "curiosPins")
end

function build.strip(page)
    local y = 0
    -- With the gilded look the strip stays hidden: say so, and which choices here the badges take.
    opt.stripNote, y = note(page, y, "", 46)
    y = heading(page, "The strip", y)
    _, y = check(page, y, "strip", "Show the strip", "Off hides all of it; the choices below are kept for when it is back.")
    opt.stripPlace, y = dropRow(page, y - 2, "Place", "stripPlace", STRIP_PLACES,
        "Under the map or above it. Either way it is the map's handle: drag it to move the map.")
    _, y = check(page, y, "stripFrame", "A thin edge round it")
    _, y = sliderRow(page, y, { key = "stripAlpha", label = "Background", min = 0, max = 100, step = 5, unit = " %", zero = "none",
        apply = function(v) M.db().stripAlpha = v M.applyStripShape() end,
        tip = "How dark the strip's back is. None leaves the texts alone over what lies behind." })
    y = heading(page, "On it", y)
    _, y = check(page, y, "zone", "Zone name", nil, "strip")
    _, y = check(page, y, "coords", "Coordinates", nil, "strip", true)
    _, y = check(page, y, "heading", "Heading", nil, "strip")
    _, y = check(page, y, "clock", "Clock", nil, "strip", true)
    _, y = check(page, y, "money", "Money", "Your gold, silver and copper on the strip's last line.", "strip")
    _, y = check(page, y, "calendar", "Calendar",
        "The game's calendar button at the strip's right end: today's date, and it lights up with an invitation. Click it to open the calendar.",
        "strip")
    _, y = check(page, y, "mail", "New mail",
        "A letter at the strip's right end while new mail waits in your mailbox; the mouse over it names who sent it. The game's own mail icon is then hidden.",
        "strip", true)
    _, y = check(page, y, "clock12", "12-hour clock", "3:05 PM instead of 15:05.", "strip")
    opt.homePlace, y = dropRow(page, y - 2, "Home button", "homePlace", MAP_BUTTON_PLACES,
        "The button that brings the map back to you: at the map's top right, at the strip's right end, or hidden. With the strip off it stays on the map.")
    opt.trackingPlace, y = dropRow(page, y, "Tracking", "trackingPlace", MAP_BUTTON_PLACES,
        "The game's tracking magnifier: at the map's top right, at the strip's right end, or hidden. With the strip off it stays on the map.")
    y = heading(page, "Size", y - 8)
    for _, setting in ipairs({
        { key = "stripZoneSize", label = "Zone name" },
        { key = "stripCoordsSize", label = "Coordinates" },
        { key = "stripHeadingSize", label = "Heading" },
        { key = "stripClockSize", label = "Clock" },
        { key = "stripMoneySize", label = "Money" },
        { key = "stripIconSize", label = "Calendar and mail" },
        { key = "stripHomeSize", label = "Home button" },
        { key = "stripTrackingSize", label = "Tracking" },
    }) do
        setting.min, setting.max, setting.step, setting.unit = 60, 200, 10, " %"
        local key = setting.key
        setting.apply = function(v) M.db()[key] = v M.applyStripSizes() M.applyGameParts() end
        _, y = sliderRow(page, y, setting)
    end
    at(button(page, 180, "Edit the strip...", function() M.editStrip(true) end,
        "Move and size each part of the strip on its own: drag it, the mouse wheel sizes it, a right click puts it back. Also /imap strip."),
        page, 2, y)
    y = y - 34
    y = heading(page, "Mouse on the strip", y - 8)
    opt.stripHelp = note(page, y, GOLD .. "Drag|r move the map   " .. GOLD .. "Right click|r these settings   "
        .. GOLD .. "Shift click|r your location into chat\n" .. GOLD .. "Click the zone name|r the world map", 40)
end

function build.buttons(page)
    local y = heading(page, "Other addons' buttons", 0)
    opt.buttons, y = dropRow(page, y, "Show them", "buttons", M.BUTTON_MODES,
        "Leave them where they are: the addons' own buttons stay on the game's minimap.\nBeside the map: a column just outside this map, on the side of the screen with more room.\nIn a bar from a button: a button you can drag anywhere opens a bar with them.\nOnly in the menu: hidden, and in the menu from the strip.")
    opt.buttonsNote, y = note(page, y, "", 46)
    y = heading(page, "Menu", y)
    opt.menuKey, y = dropRow(page, y, "Opens with", "menuKey", M.MENU_KEYS,
        "Which click on the strip opens the list of addon buttons. Shift click and Shift drag on the strip are taken already.")
    opt.menuHelp, y = note(page, y, "", 34)
    at(button(page, 180, "Show the menu now", function(self) M.openButtonMenu(self) end), page, 2, y)
    y = y - 38
    y = heading(page, "Size", y)
    _, y = sliderRow(page, y, { key = "buttonScale", label = "Button size", min = 50, max = 200, step = 10, unit = " %",
        apply = function(v) M.db().buttonScale = v M.applyButtons() end,
        tip = "The icons beside the map and in the bar; left where they are, the addons' own buttons on the map's edge." })
    y = heading(page, "Which addons", y)
    _, y = note(page, y, "Untick an addon to keep it out of the column, the bar and the menu. Its own minimap button "
        .. "stays hidden too.", 32)
    -- One check per addon, in two columns; the list is laid again whenever the page shows, as addons come and go.
    local top, checks = y, {}
    opt.buttonList = function()
        local all = M.buttonEntries()
        for i, entry in ipairs(all) do
            local c = checks[i]
            if not c then
                c = gameCheck(page, "", nil, function(self) M.setButtonHidden(self.entryKey, not self:GetChecked()) syncOptions() end)
                c:SetPoint("TOPLEFT", page, "TOPLEFT", -2 + ((i - 1) % 2) * BESIDE, top + 4 - math.floor((i - 1) / 2) * 26)
                checks[i] = c
            end
            c.entryKey = entry.key
            local icon = entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark"
            local mark = entry.atlas and ("|A:" .. entry.atlas .. ":16:16|a")
                or ("|T" .. tostring(icon) .. ":16:16:0:0:64:64:4:60:4:60|t")
            c.label:SetText(mark .. " " .. entry.title)
            c.label:SetWidth(BESIDE - 36)
            c.label:SetWordWrap(false)
            c:SetHitRectInsets(0, -(BESIDE - 34), 0, 0)
            c:SetChecked(not M.buttonHidden(entry.key))
            c:Show()
        end
        for i = #all + 1, #checks do checks[i]:Hide() end
        local depth = -top + math.ceil(math.max(1, #all) / 2) * 26
        page.depth = math.max(page.depth or 0, depth)
        if page.view then page:SetHeight(math.max(page.view, page.depth + 12)) end
        M.buttonChecks = checks
    end
end

local SIZE_SLIDERS = {
    { key = "size", label = "Map size", min = M.MIN_SIZE, max = M.MAX_SIZE, step = 10, unit = " px",
      apply = function(value) M.setSize(value) end },
    { key = "hoverGrowBy", label = "Grow under the mouse by", min = 10, max = 100, step = 5, unit = " %",
      apply = function(value) M.db().hoverGrowBy = value M.applySize() end },
    { key = "hoverGrowArea", label = "Grow area", min = 20, max = 100, step = 10, unit = " %",
      show = function(v) return v >= 100 and "whole map" or v .. " %" end,
      tip = "How close to the map's middle the mouse has to be before the map grows: this much of its width and height. Once grown, it stays big while the mouse is anywhere on it or on a button of its frame." },
    -- Flight points, dungeons, quests, tracked services and other addons' marks on the dragged or far zoomed map, and
    -- the other addons' pins on the game's own map.
    { key = "iconSize", label = "Icon size", min = 50, max = 200, step = 10, unit = " %",
      tip = "Zoomed out past the game's own zoom or dragged: all icons on the map grow. At the game's own zoom only other addons' pins grow (Questie, GatherLite, TomTom); the game's own icons there follow only the minimap size in Edit Mode.",
      apply = function(value) M.db().iconSize = value M.sizeAddonPins(0, true) M.forceLayout() end },
    -- A friend of LUCRYN's found the party's dots too big (2026-12-25).
    { key = "partySize", label = "Party dot size", min = 40, max = 150, step = 10, unit = " %",
      tip = "Only the dots of your party and raid, which also follow the map's size by themselves. The other icons stay as they are; Icon size above still sizes your highlighted party along with the rest.",
      apply = function(value) M.db().partySize = value M.forceLayout() end },
    { key = "autoZoom", label = "Zoom back after", min = 0, max = 120, step = 5, unit = " s", zero = "never",
      tip = "After you zoom or drag, the map goes back to you and the home zoom after this long." },
    -- The home zoom (ADR 0254): steps from the game's widest, the mark shows where it was before the setting.
    { key = "homeZoom", label = "Home zoom", min = -5, max = #M.FAR_RADII, step = 1, unit = "", mark = 0,
      markLabel = "game's widest",
      show = function(v) return M.homeZoomLabel(v) end,
      tip = "The zoom that \"Zoom back after\" and the home button bring the map back to. The mark is the game's widest zoom, the old home. Further right the map rests zoomed out past it, so you can zoom in for a moment (to find someone in town) and it comes back out by itself. Inside buildings, dungeons and cities with their own map the game's zoom stays.",
      apply = function(value) M.db().homeZoom = value end },
    { key = "indoorStep", label = "Indoor zoom", min = -5, max = 0, step = 1, unit = "", mark = -3, markLabel = "default",
      show = function(v) return v == 0 and "game's widest" or (-v .. (v == -1 and " step closer" or " steps closer")) end,
      tip = "How far \"Zoom in indoors\" (Map page) zooms in when you walk into a building or a cave. You can still zoom with the wheel in there; Zoom back after brings the map back to this.",
      apply = function(value) M.setIndoorStep(value) end },
}

-- The home zoom's yards on the slider: the step's radius, `~` for the game's own steps (read from the game once seen).
function M.homeZoomLabel(v)
    local levels = Minimap:GetZoomLevels()
    local level = math.max(1, levels + v)
    local yards = math.floor(M.levelRadius(level) + 0.5)
    if v == 0 then return yards .. " yd, game's widest" end
    return (v < 0 and "~" or "") .. yards .. " yd"
end
-- The terrain alone: the pins, the route and the game's blips stay solid (a HUD look, asked on CurseForge).
local TERRAIN_SLIDER = { key = "terrainAlpha", label = "Terrain", min = 0, max = 100, step = 5, unit = " %", zero = "HUD, pins only",
    tip = "Fades only the land under the pins: GatherLite's nodes, Questie's marks, the route and the game's own icons stay solid; the border fades with the land. In dungeons and buildings the game draws the map itself and this does not apply.",
    apply = function(value) M.db().terrainAlpha = value M.applyTerrainAlpha() end }
local OPACITY_SLIDERS = {
    { key = "alphaNormal", label = "At rest", min = 10, max = 100, step = 5, unit = " %" },
    { key = "alphaMoving", label = "While moving", min = 10, max = 100, step = 5, unit = " %" },
    { key = "alphaCombat", label = "In combat", min = 0, max = 100, step = 5, unit = " %", zero = "hidden" },
    { key = "alphaResting", label = "In a rest area", min = 10, max = 100, step = 5, unit = " %" },
}

-- Two opacity sliders side by side, so the page fits.
local function sliderPair(page, y, left, right)
    local half = { 0, 236 }
    for column, setting in ipairs({ left, right }) do
        local x = half[column]
        local title = at(skin.label(page, "GameFontHighlight"), page, x + 2, y)
        title:SetText(setting.label)
        local value = skin.label(page, "GameFontNormal")
        value:SetPoint("TOPRIGHT", page, "TOPLEFT", x + 214, y)
        local s = at(gameSlider(page, "ImmersiveMapOptions_" .. setting.key, 212, setting.min, setting.max, setting.step,
            function(self, v)
                if opt.syncing then return end
                v = math.floor(v + 0.5)
                M.db()[setting.key] = v
                self.showValue(v)
            end), page, x + 2, y - 18)
        s.key = setting.key
        s.showValue = function(v) value:SetText((v == 0 and setting.zero) or (v .. setting.unit)) end
        table.insert(opt.sliders, s)
    end
    return y - 50
end

function build.size(page)
    local y = heading(page, "Size and zoom", 0)
    for _, setting in ipairs(SIZE_SLIDERS) do _, y = sliderRow(page, y, setting) end
    y = heading(page, "Opacity", y)
    y = sliderPair(page, y, OPACITY_SLIDERS[1], OPACITY_SLIDERS[2])
    y = sliderPair(page, y, OPACITY_SLIDERS[3], OPACITY_SLIDERS[4])
    _, y = note(page, y, "Under the mouse the map is always solid. In combat at 0 % it is hidden and takes no clicks.", 18)
    _, y = sliderRow(page, y - 14, TERRAIN_SLIDER)
end

M.COMMANDS = {
    "/imap - these settings",
    "/imap center - the map back onto you",
    "/imap look gilded | classic - the gold frame, or a thin border and the strip",
    "/imap shape wide | square | rounded | round",
    "/imap height 60 - the wide map's height in % of its width",
    "/imap border gilded | none | thin | thick | gold | silver | bronze | class | brass | frost | wood | garland",
    "/imap size 280 - the map's size in UI units",
    "/imap buttons - the menu of addon buttons",
    "/imap reset - size and place back to the start",
    "/imap check - is everything where it should be",
    "/imap debug | perf [seconds] | tiles - for bug reports",
}

function build.about(page)
    local y = heading(page, M.TITLE .. " " .. (M.version() or ""), 0)
    _, y = note(page, y, "LUCRYN's wide minimap: the game's own nodes, quests and dots in the middle, more land at the sides, "
        .. "anywhere on the screen. Built from ForeverMinimap by TomLabs (GPL-3.0). The gold frame, badges and buttons are "
        .. "OpenMiniMap's art (MIT, by the OpenMap contributors). Neither addon is needed.", 48)
    y = heading(page, "Commands", y - 4)
    for _, line in ipairs(M.COMMANDS) do
        local fs = at(skin.label(page, "GameFontHighlightSmall", CW), page, 2, y)
        fs:SetText((string.gsub(line, "^(%S+%s?%S*)", GOLD .. "%1|r", 1)))
        y = y - 16
    end
end

-- ---- the window -----------------------------------------------------------------------------------------------------

local function selectPage(key)
    if not opt.pages[key] then key = "map" end
    for k, page in pairs(opt.pages) do
        if k == key then page:Show() else page:Hide() end
        if page.scroll then
            if k == key then page.scroll:Show() else page.scroll:Hide() end
            page.scroll:SetVerticalScroll(0)
        end
        opt.nav[k]:SetChosen(k == key)
    end
    opt.current = key
    M.db().optionsPage = key
end

-- A page in the list on the left, as the game's settings list: gold text, a light bar under the mouse, the chosen page
-- lit and white.
local function navButton(parent, w, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 22)
    b.chosenBar = b:CreateTexture(nil, "BACKGROUND")
    b.chosenBar:SetAllPoints()
    b.chosenBar:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
    b.chosenBar:SetBlendMode("ADD")
    b.chosenBar:SetVertexColor(1, 0.82, 0, 0.55)
    b.chosenBar:Hide()
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    hover:SetBlendMode("ADD")
    b.label = skin.label(b, "GameFontNormal")
    b.label:SetPoint("LEFT", b, "LEFT", 10, 0)
    b.label:SetText(label)
    function b:SetChosen(on)
        self.chosen = on and true or nil
        self.chosenBar:SetShown(on and true or false)
        if on then self.label:SetFontObject("GameFontHighlight") else self.label:SetFontObject("GameFontNormal") end
    end
    b:SetScript("OnClick", function()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION) end
        onClick()
    end)
    return b
end

-- A page scrolls with the game's scroll bar when it is longer than the window (Tomáš, 2026-11-23); the bar hides while
-- everything fits. Without the template the mouse wheel still scrolls it.
local SCROLL_STEP = 26
local function scrollFrame(name, parent)
    local ok, scroll = pcall(CreateFrame, "ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
    if ok and scroll then
        scroll.scrollBarHideable = true
        return scroll
    end
    scroll = CreateFrame("ScrollFrame", name, parent)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        self:SetVerticalScroll(math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - delta * SCROLL_STEP)))
    end)
    return scroll
end

local function buildWindow()
    local template
    opt, template = make("Frame", "ImmersiveMapOptions", UIParent, { "PortraitFrameTemplate", "BasicFrameTemplateWithInset" })
    opt.checks, opt.sliders, opt.drops = {}, {}, {}
    M.options = opt
    opt.panel = opt
    opt:SetSize(W, H)
    opt:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    opt:SetFrameStrata("DIALOG")
    opt:SetToplevel(true)
    opt:SetClampedToScreen(true)
    opt:EnableMouse(true)
    opt:SetMovable(true)
    opt:RegisterForDrag("LeftButton")
    opt:SetScript("OnDragStart", function(self) self:StartMoving() end)
    opt:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    opt:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "ImmersiveMapOptions") end   -- Esc closes it

    local titleText = M.TITLE .. "  |cffa0a0a0" .. (M.version() or "") .. "|r"
    if not template then
        -- No game frame in this client: the dark panel and our own title and close button.
        skin.panel(opt, 0.97, 0.12)
        local title = skin.label(opt, "GameFontNormal")
        title:SetPoint("TOP", opt, "TOP", 0, -6)
        title:SetText(titleText)
        opt.close = skin.closeButton(opt, function() opt:Hide() end)
        opt.close:SetPoint("TOPRIGHT", opt, "TOPRIGHT", -4, -4)
    else
        if opt.SetTitle then opt:SetTitle(titleText)
        elseif opt.TitleText then opt.TitleText:SetText(titleText) end
        if opt.SetPortraitToAsset then pcall(opt.SetPortraitToAsset, opt, "Interface\\AddOns\\ImmersiveMap\\icon") end
        opt.close = opt.CloseButton
        if opt.Inset then opt.Inset:Hide() end
    end
    local sub = skin.label(opt, "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", opt, "TOPLEFT", 66, -34)
    sub:SetText("Settings. Every change shows on the map at once.")
    sub:SetTextColor(skin.MUTED[1], skin.MUTED[2], skin.MUTED[3])

    -- The page list on the left and the page on the right, each in the game's inset.
    local navBox = make("Frame", nil, opt, { "InsetFrameTemplate" })
    navBox:SetPoint("TOPLEFT", opt, "TOPLEFT", 8, -TOP)
    navBox:SetPoint("BOTTOMLEFT", opt, "BOTTOMLEFT", 8, 8)
    navBox:SetWidth(NAV - 14)
    local pageBox = make("Frame", nil, opt, { "InsetFrameTemplate" })
    pageBox:SetPoint("TOPLEFT", opt, "TOPLEFT", NAV, -TOP)
    pageBox:SetPoint("BOTTOMRIGHT", opt, "BOTTOMRIGHT", -8, 8)
    opt.navBox, opt.pageBox = navBox, pageBox

    opt.pages, opt.nav = {}, {}
    for i, p in ipairs(M.OPTION_PAGES) do
        local b = navButton(navBox, NAV - 26, p.label, function() selectPage(p.key) end)
        b:SetPoint("TOPLEFT", navBox, "TOPLEFT", 6, -8 - (i - 1) * 24)
        opt.nav[p.key] = b
        -- The scroll bar sits right of the page, inside the inset.
        local view = H - TOP - 12 - PAD
        local scroll = scrollFrame("ImmersiveMapOptionsScroll_" .. p.key, opt)
        scroll:SetPoint("TOPLEFT", opt, "TOPLEFT", NAV + PAD - 6, -TOP - 12)
        scroll:SetSize(CW - 24, view)
        local page = CreateFrame("Frame", "ImmersiveMapOptions_" .. p.key, scroll)
        page:SetSize(CW - 24, view)
        page.scroll = scroll
        build[p.key](page)
        page:SetHeight(math.max(view, (page.depth or 0) + 12))
        page.view = view
        scroll:SetScrollChild(page)
        page:Hide()
        scroll:Hide()
        opt.pages[p.key] = page
    end

    opt:SetScript("OnShow", function()
        syncOptions()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_OPEN then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN) end
    end)
    opt:SetScript("OnHide", function()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_CLOSE then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) end
    end)
    opt.ready = true
    selectPage(M.db().optionsPage or "map")
    syncOptions()
end

-- The game's AddOns list: a small page that opens our window.
local function buildSettingsPage()
    local page = CreateFrame("Frame", "ImmersiveMapSettingsPage")
    page.name = M.TITLE
    local t = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -16)
    t:SetText(M.TITLE .. "  |cff808080" .. (M.version() or "") .. "|r")
    local help = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    help:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -48)
    help:SetWidth(560)
    help:SetJustifyH("LEFT")
    help:SetText("The settings of Immersive Map have their own window. Open it here, with /imap, a right click on the "
        .. "strip or badge of the map, or the addon's icon.")
    local open = CreateFrame("Button", "ImmersiveMapSettingsPageOpen", page, "UIPanelButtonTemplate")
    open:SetSize(240, 26)
    open:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -96)
    open:SetText("Open Immersive Map settings")
    open:SetScript("OnClick", function() M.openOptions() end)
    page.open = open
    if Settings and Settings.RegisterCanvasLayoutCategory then
        local category = Settings.RegisterCanvasLayoutCategory(page, page.name)
        Settings.RegisterAddOnCategory(category)
        M.category = category
    end
    M.settingsPage = page
end

-- Opens the settings window on a page (the last one used when none is given).
function M.openOptions(page)
    if page then selectPage(page) end
    opt:Show()
    if opt.Raise then opt:Raise() end
end

function M.toggleOptions(page)
    if opt:IsShown() and (not page or page == opt.current) then opt:Hide() else M.openOptions(page) end
end

-- The AddOns menu, and ForeverTaskbar, call this.
function ImmersiveMap_OnCompartment()
    M.toggleOptions()
end

-- What /imap debug prints: enough to compare the addon's sums with the game's.
function M.debugLines()
    local lines = { string.format("mode %s, level %d, %d tiles, %d pins, %.2f units per yard", M.mode, M.level,
        M.activeTileCount(), M.pinsShown or 0, M.scale or 0) }
    for _, line in ipairs(M.checkLines()) do table.insert(lines, line) end
    if not M.known then
        table.insert(lines, "the game gives no position here")
        return lines
    end
    local column, row = M.gridOf(M.playerNorth, M.playerWest)
    table.insert(lines, string.format("map %d, north %.1f, west %.1f, grid %.2f, %.2f, tile %s", M.map, M.playerNorth,
        M.playerWest, column, row, tostring(M.tileId(M.map, math.floor(column), math.floor(row)))))
    local uiMap = M.plain(C_Map.GetBestMapForUnit("player"))
    local position = uiMap and M.plain(C_Map.GetPlayerMapPosition(uiMap, "player"))
    if position then
        local _, world = C_Map.GetWorldPosFromMapPos(uiMap, position)
        if world then table.insert(lines, string.format("from the zone map: north %.1f, west %.1f", world.x, world.y)) end
    end
    return lines
end

local function slash(text)
    local command, rest = strtrim(text or ""):match("^(%S*)%s*(.-)$")
    command = command:lower()
    if command == "" then
        M.toggleOptions()
    elseif command == "center" or command == "centre" then
        M.recentre()
    elseif command == "shape" then
        M.print("shape " .. M.setShape(rest:lower()))
    elseif command == "look" then
        local look = M.applyLook(rest:lower())
        M.print(look and ("the " .. look .. " look") or "/imap look gilded | classic")
    elseif command == "height" then
        M.print("wide map's height " .. M.setWideHeight(rest) .. " %")
    elseif command == "border" then
        M.print("border " .. M.setBorder(rest:lower()))
    elseif command == "size" then
        M.print("size " .. M.setSize(rest))
    elseif command == "buttons" then
        M.toggleButtonMenu(M.strip)
    elseif command == "reset" then
        M.resetPlace()
    elseif command == "check" then
        for _, line in ipairs(M.checkLines()) do M.print(line) end
    elseif command == "debug" then
        for _, line in ipairs(M.debugLines()) do M.print(line) end
    elseif command == "perf" then
        M.startPerf(tonumber(rest) or 10)
    elseif command == "lights" then
        M.print(M.toggleLights(rest:lower()))
    elseif command == "strip" then
        M.editStrip()
    elseif command == "tiles" then
        M.print("tile indicator " .. (M.toggleTileIndicator() and "on" or "off"))
    else
        M.print("/imap, /imap center, /imap look gilded|classic, /imap shape wide|square|rounded|round, /imap height <40-90>, /imap border gilded|none|thin|thick|gold|silver|bronze|class|brass|frost|wood|garland, /imap size <px>, /imap buttons, /imap strip, /imap reset, /imap check, /imap debug, /imap perf [seconds], /imap tiles, /imap lights [breathe|blink]")
    end
    if M.forceLayout then M.forceLayout() end
    syncOptions()
end
M.slash = slash

-- What /imap check prints: whether the game's square sits where the design puts it, in screen pixels.
function M.checkLines()
    local lines, wrong = {}, 0
    local function say(ok, text, ...)
        if not ok then wrong = wrong + 1 end
        table.insert(lines, (ok and "|cff60d060ok|r  " or "|cffff5040WRONG|r  ") .. string.format(text, ...))
    end
    local _, _, pixel = M.screenSize()
    local own = UIParent:GetEffectiveScale()
    local function pixels(frame)
        local x, y, w, h = frame:GetRect()
        if not x then return end
        local k = frame:GetEffectiveScale() / own / pixel
        return x * k, y * k, w * k, h * k
    end
    local wide, high = GetPhysicalScreenSize()
    local x, y, w, h = pixels(M.window)
    local gx, gy, gw, gh = pixels(Minimap)
    if not (x and gx) then return { "the map has no place yet" } end
    say(true, "screen %d x %d, UI scale %.4f, map %.0f x %.0f px at %.0f, %.0f", wide, high, own, w, h, x, y)
    local dx, dy = gx + gw / 2 - x - w / 2, gy + gh / 2 - y - h / 2
    say(math.abs(dx) < 1 and math.abs(dy) < 1, "the game's map is %.1f, %.1f px off the middle", dx, dy)
    say(gx >= x - 1 and gy >= y - 1 and gx + gw <= x + w + 1 and gy + gh <= y + h + 1,
        "the game's square (%.0f px) lies inside the map", gw)
    say(gx >= -1 and gy >= -1 and gx + gw <= wide + 1 and gy + gh <= high + 1, "all of it is on the screen")
    say(Minimap:GetParent() == M.window, "the game may draw its nodes over the whole square")
    if M.mode == "hybrid" and M.nativeRadius then
        local yards = gw / 2 / (M.scale / pixel)
        say(math.abs(yards - M.nativeRadius) < 1, "its marks fit the land: %.1f yards drawn as %.1f", M.nativeRadius, yards)
    end
    for part, why in pairs(M.guideFailures()) do say(false, "Polestar's %s stays on the game's square: %s", part, why) end
    table.insert(lines, string.format("mode %s, zoom step %d, the game sees %.0f yards round you, the map %.0f to the sides",
        tostring(M.mode), M.level, M.nativeRadius or 0, M.shownRadius or 0))
    M.checkWrong = wrong   -- for the tests
    return lines
end

-- ForeverMinimap (the original or the gilded builds) works on the same frame: with both on, neither is right. This addon
-- then stays out of the way and offers to turn the other off.
function M.rivalMap()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if loaded and loaded("ForeverMinimap") then return "ForeverMinimap" end
    if loaded and loaded("OpenMiniMap") then return "OpenMiniMap" end
    return nil
end

function M.askAboutRival(rival)
    M.print(rival .. " is on too, so Immersive Map stays off. Turn " .. rival .. " off in the AddOns list, then /reload.")
    if not (StaticPopupDialogs and StaticPopup_Show and C_AddOns.DisableAddOn) then return end
    StaticPopupDialogs.IMMERSIVEMAP_RIVAL = {
        text = "Immersive Map and %s both run the minimap. Turn %s off and reload?",
        button1 = "Turn it off", button2 = "Not now",
        OnAccept = function()
            C_AddOns.DisableAddOn(rival)
            ReloadUI()
        end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
    StaticPopup_Show("IMMERSIVEMAP_RIVAL", rival, rival)
end

-- Other addons that move, size or reshape the game's minimap. With one of them on, the size, place or shape set here
-- may not stick (ADR 0265). on(): for a suite whose minimap part is a setting, whether that part is on.
local OTHER_MINIMAP_ADDONS = {
    { name = "EllesmereUIMinimap", title = "EllesmereUI (its Minimap module)" },
    { name = "ElvUI", title = "ElvUI (its Minimap module)", on = function()
        local engine = type(ElvUI) == "table" and ElvUI[1]
        local private = type(engine) == "table" and engine.private
        local minimap = type(private) == "table" and type(private.general) == "table" and private.general.minimap
        if type(minimap) == "table" and minimap.enable ~= nil then return minimap.enable ~= false end
        return true
    end },
    { name = "OpenMiniMap", title = "OpenMiniMap" },
    { name = "SexyMap", title = "SexyMap" },
    { name = "BasicMinimap", title = "BasicMinimap" },
    { name = "Chinchilla", title = "Chinchilla Minimap" },
    { name = "Leatrix_Plus", title = "Leatrix Plus (its Enhance minimap option)", on = function()
        return type(LeaPlusDB) == "table" and LeaPlusDB.MinimapModder == "On"
    end },
}

-- The titles of the other minimap addons that are on right now.
function M.otherMinimapAddons()
    local found = {}
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if not loaded then return found end
    for _, other in ipairs(OTHER_MINIMAP_ADDONS) do
        local okLoaded, isLoaded = pcall(loaded, other.name)
        if okLoaded and isLoaded then
            local okOn, on = true, true
            if other.on then okOn, on = pcall(other.on) end
            if not okOn or on then table.insert(found, other.title) end
        end
    end
    return found
end

-- One chat line when another minimap addon is on; again only when that set of addons changes.
function M.noteOtherMinimapAddons()
    local db = M.db()
    local found = M.otherMinimapAddons()
    local key = table.concat(found, ", ")
    if key == (db.otherMinimapNoted or "") then return end
    db.otherMinimapNoted = key ~= "" and key or nil
    if key == "" then return end
    M.print(key .. (#found > 1 and " also change" or " also changes") .. " the minimap, so the size, place or shape"
        .. " you set here may not stick. Turn off its minimap part if that happens.")
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("MINIMAP_UPDATE_ZOOM")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("CVAR_UPDATE")
pcall(events.RegisterEvent, events, "EDIT_MODE_LAYOUTS_UPDATED")
-- The screen or the UI scale changed: the map's place and the room it needs from the screen's edge are worked out again.
pcall(events.RegisterEvent, events, "UI_SCALE_CHANGED")
pcall(events.RegisterEvent, events, "DISPLAY_SIZE_CHANGED")
events:SetScript("OnEvent", function(_, event, addon)
    if event == "PLAYER_LOGIN" then
        M.db()
        local rival = M.rivalMap()
        if rival then return M.askAboutRival(rival) end   -- two of them would fight over the game's minimap
        M.buildCanvas()
        M.buildInfo()
        M.buildCursor()
        M.buildExtras()
        M.buildButtons()
        M.buildChrome()
        M.setUpMap()
        buildWindow()
        buildSettingsPage()
        SLASH_IMMERSIVEMAP1 = "/imap"
        SlashCmdList.IMMERSIVEMAP = slash
        events:SetScript("OnUpdate", function(_, elapsed) M.tick(elapsed) end)
        -- A moment after login, once suites such as ElvUI have read their settings.
        if C_Timer and C_Timer.After then C_Timer.After(5, M.noteOtherMinimapAddons) end
    elseif not M.view then
        return
    elseif event == "ADDON_LOADED" then
        if addon == "Blizzard_TimeManager" then M.hideGameParts() end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "EDIT_MODE_LAYOUTS_UPDATED" then
        if event == "PLAYER_ENTERING_WORLD" then M.enterWorld() end
        -- Edit Mode applies its layout around these events; once more a moment later, after it.
        M.keepRotating()
        if C_Timer and C_Timer.After then
            C_Timer.After(1, M.keepRotating)
            C_Timer.After(1, M.keepSizeAndPlace)
        end
    elseif event == "CVAR_UPDATE" then
        if addon == "rotateMinimap" then M.rotateChanged() syncOptions() end
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        M.refreshPlace(true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        M.applyPlace()   -- what had to wait for the end of the fight: the cluster's place, the minimap's parent
        M.queueEyeAfterFight()
    elseif event == "MINIMAP_UPDATE_ZOOM" then
        M.onZoomChanged()
    elseif event == "PLAYER_LOGOUT" then
        C_Minimap.SetDrawGroundTextures(true)
    end
end)

-- ForeverGather, Shortest Path Forever and ForeverTaskbar look for ForeverMinimap by its name: this map answers for it
-- when the original is not there.
if ForeverMinimap == nil then ForeverMinimap = M end
