-- ImmersiveMap: other addons' buttons (ADR 0157, ADR 0203). One list of entries from three sources:
--   ldb          a LibDBIcon minimap button: its LibDataBroker object's OnClick and tooltip, with our icon as anchor
--   button       a plain button an addon made on the minimap itself, without LibDBIcon: its click is forwarded
--                (OddHorns on Discord, 2026-11-26: FogKiller, Books Forever and Blackthorne's addons stayed round it)
--   compartment  an addon's AddonCompartmentFunc from its TOC, the game's addon menu this addon hides
-- The entries show in one of these ways, chosen in the settings ("buttons"):
--   game  the addons' own buttons stay where they are; the entries are only in the menu
--   edge  our icons in a column beside the map, where a resized or dragged map would lose the addons' own buttons
--   bar   a bar that opens from a button you can drag anywhere
--   menu  only the menu
-- The menu (a list of icon and name) opens with the chosen click on the strip (menuKey), in every mode. Our icons call
-- the addons' own code, so the addons' own buttons are hidden while ours stand in for them, and come back when the
-- mode goes back to "game". OneForAll's minimap collector moves the same buttons: while it is on, they are left to it.
-- Entries can be taken off one by one in the settings ("Which addons"): they leave the column, the bar and the menu,
-- and an addon's own LibDBIcon button stays hidden too (OddHorns on Discord, 2026-11-25: addons whose own minimap
-- button is off still came back through the game's addon menu). One slider sizes all of them (buttonScale).
-- In "game" mode the LibDBIcon buttons are put back on the map's edge whenever the map changes size: LibDBIcon only
-- places them as they load, round the small map (Photronix on CurseForge, 2026-11-25).

local M = ImmersiveMap
local skin = M.skin

local ICON, CELL, BAR_COLUMNS = 26, 32, 6
local MENU_ROW, MENU_WIDTH = 24, 220
local entries = {}
local hiddenButtons = {}     -- addon button -> true while ours stand in for it
local scanTimer = 0
local edgeIcons, barIcons, menuRows = {}, {}, {}
local holder, bar, barButton, menu, catcher

M.BUTTON_MODES = {
    { key = "game", label = "Leave them where they are" },
    { key = "edge", label = "Beside the map" },
    { key = "bar", label = "In a bar from a button" },
    { key = "menu", label = "Only in the menu" },
}
M.MENU_KEYS = {
    { key = "middle", label = "Middle click", mouse = "MiddleButton" },
    { key = "shiftRight", label = "Shift + right click", mouse = "RightButton", modifier = "shift" },
    { key = "ctrlRight", label = "Ctrl + right click", mouse = "RightButton", modifier = "ctrl" },
    { key = "altRight", label = "Alt + right click", mouse = "RightButton", modifier = "alt" },
}

function M.buttonScale()
    return math.max(0.5, math.min(2, (M.db().buttonScale or 100) / 100))
end

local function libDBIcon()
    if type(LibStub) ~= "table" or not LibStub.GetLibrary then return nil end
    local ok, lib = pcall(LibStub.GetLibrary, LibStub, "LibDBIcon-1.0", true)
    return ok and lib or nil
end

local function metadata(addon, field)
    local get = C_AddOns and C_AddOns.GetAddOnMetadata
    if not get then return nil end
    local ok, value = pcall(get, addon, field)
    value = ok and M.plain(value)
    if type(value) ~= "string" or value == "" then return nil end
    return value
end

-- OneForAll's "Collect minimap buttons" holds them in its own bar: two collectors would fight over the same buttons.
function M.otherCollector()
    local qol = type(OneForAllDB) == "table" and OneForAllDB.qol
    if type(qol) == "table" and qol.mmCollect then return "OneForAll" end
    return nil
end

-- The mode in effect: the chosen one, or "game" while another collector holds the buttons. The addons' own buttons hang
-- round the game's square, which stands in the middle of a wide map: there, and with the gilded frame's grid button on,
-- "Leave them where they are" puts them in the box instead. Only one addon button shows (LUCRYN, 2026-12-20).
function M.buttonMode()
    if M.otherCollector() then return "game" end
    local mode = M.db().buttons or "game"
    if mode == "game" and (M.isWide() or (M.rimOn and M.rimOn("addons"))) then return "menu" end
    return mode
end

local function stripColour(text)
    return (string.gsub(string.gsub(text or "", "|c%x%x%x%x%x%x%x%x", ""), "|r", ""))
end

-- ---- the list -----------------------------------------------------------------------------------------------------

-- What the TOC files say does not change while you play: read again only after an addon loaded.
local addonsKnown, compartmentKnown
local loads = CreateFrame("Frame")
loads:RegisterEvent("ADDON_LOADED")
loads:RegisterEvent("PLAYER_LOGIN")
loads:SetScript("OnEvent", function() addonsKnown, compartmentKnown = nil, nil end)

-- Loaded addons with a function for the game's addon menu in their TOC.
local function compartmentAddons()
    if compartmentKnown then return compartmentKnown end
    local list = {}
    local count = C_AddOns and C_AddOns.GetNumAddOns
    if not count then return list end
    local ok, total = pcall(count)
    total = ok and M.plain(total)
    if type(total) ~= "number" then return list end
    for i = 1, total do
        local got, name, title = pcall(C_AddOns.GetAddOnInfo, i)
        name = got and M.plain(name)
        local loaded = type(name) == "string" and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name)
        if type(name) == "string" and name ~= M.NAME and M.plain(loaded) then
            local funcName = metadata(name, "AddonCompartmentFunc")
            local func = funcName and _G[strtrim(funcName)]
            if type(func) == "function" then
                local enter, leave = metadata(name, "AddonCompartmentFuncOnEnter"), metadata(name, "AddonCompartmentFuncOnLeave")
                table.insert(list, { key = "addon:" .. name, source = "compartment", addon = name,
                    title = stripColour(type(M.plain(title)) == "string" and title or name), func = func,
                    icon = metadata(name, "IconTexture") or "Interface\\Icons\\INV_Misc_QuestionMark",
                    enter = enter and _G[strtrim(enter)], leave = leave and _G[strtrim(leave)] })
            end
        end
    end
    compartmentKnown = list
    return list
end

-- ---- plain buttons on the minimap ----------------------------------------------------------------------------------

-- Blizzard's minimap parts, map pins and our own frames are never an addon's button. Same lists as ForeverTaskbar's.
local SKIP_PREFIX = { "MiniMap", "Minimap", "GameTime", "TimeManager", "QueueStatus", "GarrisonLandingPage",
    "ExpansionLandingPage", "LFGMinimap", "BattlefieldMinimap", "AddonCompartment", "HelpOpenWeb", "FeedbackUI",
    "LibDBIcon10_", "ImmersiveMap", "ForeverTaskbar" }
local SKIP_WORD = { "Pin", "Arrow", "Ping", "Blip", "Node", "HereBeDragons", "QuestieFrame" }

local function ask(object, method, ...)
    if type(object) ~= "table" or type(object[method]) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h = pcall(object[method], object, ...)
    if not ok then return nil end
    return a, b, c, d, e, f, g, h
end

-- Loaded addons as { name, title }, our own left out.
local function loadedAddons()
    if addonsKnown then return addonsKnown end
    local list = {}
    local count = C_AddOns and C_AddOns.GetNumAddOns
    if not count then return list end
    local ok, total = pcall(count)
    total = ok and M.plain(total)
    if type(total) ~= "number" then return list end
    for i = 1, total do
        local got, name, title = pcall(C_AddOns.GetAddOnInfo, i)
        name = got and M.plain(name)
        local loaded = type(name) == "string" and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name)
        if type(name) == "string" and name ~= M.NAME and M.plain(loaded) then
            title = M.plain(title)
            table.insert(list, { name = name, title = stripColour(type(title) == "string" and title ~= "" and title or name) })
        end
    end
    addonsKnown = list
    return list
end

-- The addon a frame name belongs to: the longest addon folder the name starts with (BooksImmersiveMapButton).
local function addonOfName(name, addons)
    local lower, best = string.lower(name), nil
    for _, addon in ipairs(addons) do
        local folder = string.lower(addon.name)
        if string.len(folder) >= 3 and string.sub(lower, 1, string.len(folder)) == folder
            and (not best or string.len(folder) > string.len(best.name)) then
            best = addon
        end
    end
    return best
end

-- MiniMap-TrackingBorder, UI-Minimap-Background and UI-Minimap-ZoomButton-Highlight: the parts of a hand-made
-- minimap button round its icon. The icon itself mostly sits on ARTWORK, the disc behind it on BACKGROUND.
local RING_FILES = { [136430] = true, [136467] = true, [136477] = true }
local LAYER_RANK = { ARTWORK = 3, BORDER = 2, BACKGROUND = 1 }

local function textureOf(region)
    local texture = ask(region, "GetTexture")
    if texture ~= nil and texture ~= "" then return texture, nil end
    local atlas = ask(region, "GetAtlas")
    if type(atlas) == "string" and atlas ~= "" then return nil, atlas end
    return nil, nil
end

-- The icon a button draws, as (texture, atlas, coords): a field with a usual name, its normal texture, else its first
-- texture on the highest layer below OVERLAY that is neither the gold ring, its disc nor the highlight.
local function iconOfFrame(frame)
    local function from(region)
        local texture, atlas = textureOf(region)
        if not texture and not atlas then return nil end
        local coords = { ask(region, "GetTexCoord") }
        return texture, atlas, #coords == 8 and coords or nil
    end
    local field = frame.icon or frame.Icon
    if type(field) == "string" or type(field) == "number" then return field end
    if type(field) == "table" then
        local texture, atlas, coords = from(field)
        if texture or atlas then return texture, atlas, coords end
    end
    local normal = ask(frame, "GetNormalTexture")
    if normal then
        local texture, atlas, coords = from(normal)
        if texture or atlas then return texture, atlas, coords end
    end
    -- The client gives file IDs, not paths: the gold ring, its dark disc and the zoom highlight by ID as well.
    local highlight, best, bestRank = ask(frame, "GetHighlightTexture"), nil, 0
    local ok, regions = pcall(function() return { frame:GetRegions() } end)
    for _, region in ipairs(ok and regions or {}) do
        if region ~= highlight and ask(region, "IsObjectType", "Texture") then
            local width, layer = M.plain(ask(region, "GetWidth")) or 0, ask(region, "GetDrawLayer")
            local texture, atlas = textureOf(region)
            local named = string.lower(type(texture) == "string" and texture or atlas or "")
            local ring = RING_FILES[texture] or string.find(named, "border", 1, true)
                or string.find(named, "minimap-background", 1, true) or string.find(named, "highlight", 1, true)
            local rank = LAYER_RANK[layer or "ARTWORK"] or 0
            if (texture or atlas) and not ring and type(width) == "number" and width <= 40 and rank > bestRank then
                best, bestRank = region, rank
            end
        end
    end
    if best then return from(best) end
end

local function hasScript(frame, name)
    return ask(frame, "HasScript", name) and ask(frame, "GetScript", name) ~= nil
end

-- Whether a frame round the map is an addon's plain button we can stand in for.
-- A frame keeps its name for good: one that rules it out is not looked at again (Questie hangs hundreds on the map).
local neverButton = setmetatable({}, { __mode = "k" })
local function isPlainButton(frame, pins)
    if ask(frame, "IsForbidden") or ask(frame, "IsProtected") then return false end
    local name = ask(frame, "GetName")
    if type(name) ~= "string" or name == "" then neverButton[frame] = true return false end
    for _, prefix in ipairs(SKIP_PREFIX) do
        if string.sub(name, 1, string.len(prefix)) == prefix then neverButton[frame] = true return false end
    end
    for _, word in ipairs(SKIP_WORD) do
        if string.find(name, word, 1, true) then neverButton[frame] = true return false end
    end
    for _, library in ipairs(pins) do
        if type(library.minimapPins) == "table" and library.minimapPins[frame] then return false end
    end
    if not hasScript(frame, "OnClick") and not hasScript(frame, "OnMouseUp") then return false end
    local width, height = (M.plain(ask(frame, "GetWidth"))), (M.plain(ask(frame, "GetHeight")))
    if type(width) ~= "number" or type(height) ~= "number" then return false end
    return width >= 16 and width <= 56 and height >= 16 and height <= 56
end

-- The children of the map and the frames round it, and <Addon>MinimapButton for each addon (some sit on UIParent).
local function plainButtons(addons)
    local pins = M.pinLibraries and M.pinLibraries() or {}
    local found, seen = {}, {}
    local function add(frame)
        if not frame or neverButton[frame] or type(frame) ~= "table" or seen[frame] then return end
        seen[frame] = true
        -- Shown, or hidden by us while ours stand in for it.
        if (ask(frame, "IsShown") or hiddenButtons[frame]) and isPlainButton(frame, pins) then table.insert(found, frame) end
    end
    for _, parent in ipairs({ Minimap or false, MinimapBackdrop or false, MinimapCluster or false }) do
        local ok, children = pcall(function() return { parent:GetChildren() } end)
        for _, child in ipairs(ok and children or {}) do add(child) end
    end
    for _, addon in ipairs(addons) do
        for _, suffix in ipairs({ "MinimapButton", "_MinimapButton", "MiniMapButton" }) do add(_G[addon.name .. suffix]) end
    end
    return found
end

-- Every entry, LibDBIcon first, then plain buttons; an addon is not listed twice. Sorted by name.
function M.buttonEntries()
    local list, taken = {}, {}
    local lib = libDBIcon()
    if lib and lib.GetButtonList then
        for _, name in ipairs(lib:GetButtonList()) do
            local button = lib:GetMinimapButton(name)
            local object = button and button.dataObject
            local hiddenByAddon = button and button.db and button.db.hide
            if button and not hiddenByAddon then
                local label = object and type(object.label) == "string" and object.label ~= "" and object.label or name
                table.insert(list, { key = "ldb:" .. name, source = "ldb", name = name, title = stripColour(label),
                    button = button, object = object, icon = object and object.icon })
                taken[string.lower(name)] = true
            end
        end
    end
    local function isTaken(lower)
        if taken[lower] then return true end
        for name in pairs(taken) do
            if string.sub(name, 1, string.len(lower)) == lower then
                return true
            end
        end
        return false
    end
    local addons = loadedAddons()
    for _, frame in ipairs(plainButtons(addons)) do
        local name = frame:GetName()
        local addon = addonOfName(name, addons)
        local title = addon and addon.title
            or (string.gsub(string.gsub(name, "_?Mini[Mm]ap_?Button$", ""), "_?Button$", ""))
        local owner = string.lower(addon and addon.name or title)
        if not isTaken(owner) then
            local texture, atlas, coords = iconOfFrame(frame)
            table.insert(list, { key = "button:" .. name, source = "button", name = name, title = title, button = frame,
                addon = addon and addon.name, icon = texture or (not atlas and "Interface\\Icons\\INV_Misc_QuestionMark") or nil,
                atlas = not texture and atlas or nil, coords = coords })
            taken[owner] = true
        end
    end
    for _, entry in ipairs(compartmentAddons()) do
        local lower = string.lower(entry.addon)
        local duplicate = taken[lower] or taken[string.lower(entry.title)]
        for name in pairs(taken) do
            if string.sub(name, 1, string.len(lower)) == lower then duplicate = true end
        end
        if not duplicate then table.insert(list, entry) end
    end
    table.sort(list, function(a, b)
        local ta, tb = string.lower(a.title), string.lower(b.title)
        if ta ~= tb then return ta < tb end
        return a.key < b.key
    end)
    return list
end

-- Whether the player took this entry off in the settings.
function M.buttonHidden(key)
    local hidden = M.db().hiddenButtons
    return type(hidden) == "table" and hidden[key] and true or false
end

function M.setButtonHidden(key, hide)
    local db = M.db()
    if type(db.hiddenButtons) ~= "table" then db.hiddenButtons = {} end
    db.hiddenButtons[key] = hide and true or nil
    M.applyButtons()
end

-- The entries to show: all of them less the ones taken off.
function M.shownButtonEntries(list)
    local shown = {}
    for _, entry in ipairs(list or M.buttonEntries()) do
        if not M.buttonHidden(entry.key) then table.insert(shown, entry) end
    end
    return shown
end

-- ---- what a click and the mouse over an entry do ------------------------------------------------------------------

-- The button's own click; a frame that only takes the mouse gets a press and a release.
local function forwardButtonClick(button, mouse)
    local onClick = button:GetScript("OnClick")
    if onClick then
        onClick(button, mouse, false)
        return
    end
    local down, up = button:GetScript("OnMouseDown"), button:GetScript("OnMouseUp")
    if down then down(button, mouse) end
    if up then up(button, mouse) end
end

-- `widget` is our icon or menu row: the addon anchors its own menus and tooltips to it.
function M.clickEntry(entry, mouse, widget)
    mouse = mouse or "LeftButton"
    local ok, err = true, nil
    if entry.source == "ldb" then
        if entry.object and type(entry.object.OnClick) == "function" then
            ok, err = pcall(entry.object.OnClick, widget, mouse)
        else
            ok, err = pcall(forwardButtonClick, entry.button, mouse)
        end
    elseif entry.source == "button" then
        ok, err = pcall(forwardButtonClick, entry.button, mouse)
    else
        ok, err = pcall(entry.func, entry.addon, mouse, widget)
    end
    if not ok then M.print(entry.title .. ": the click failed: " .. tostring(err)) end
end

local function enterEntry(entry, widget)
    if not GameTooltip then return end
    local object = entry.object
    if entry.source == "ldb" and object then
        if type(object.OnTooltipShow) == "function" then
            GameTooltip:SetOwner(widget, "ANCHOR_LEFT")
            pcall(object.OnTooltipShow, GameTooltip)
            GameTooltip:Show()
            return
        elseif type(object.OnEnter) == "function" then
            pcall(object.OnEnter, widget)
            return
        end
    elseif entry.enter then
        pcall(entry.enter, entry.addon, widget)
        return
    end
    GameTooltip:SetOwner(widget, "ANCHOR_LEFT")
    GameTooltip:SetText(entry.title)
    GameTooltip:Show()
end

local function leaveEntry(entry, widget)
    if entry.source == "ldb" and entry.object and type(entry.object.OnLeave) == "function" then
        pcall(entry.object.OnLeave, widget)
    elseif entry.leave then
        pcall(entry.leave, entry.addon, widget)
    end
    if GameTooltip then GameTooltip:Hide() end
end

local function setIcon(texture, entry)
    local object = entry.object
    if entry.atlas then
        texture:SetAtlas(entry.atlas)
    else
        texture:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    end
    local coords = object and object.iconCoords
    local own = entry.coords   -- a plain button's own crop, unless it shows the whole file
    if type(own) == "table" and #own == 8 and not (own[1] == 0 and own[2] == 0 and own[7] == 1 and own[8] == 1) then
        texture:SetTexCoord(own[1], own[2], own[3], own[4], own[5], own[6], own[7], own[8])
    elseif entry.atlas then
        texture:SetTexCoord(0, 1, 0, 1)
    elseif type(coords) == "table" and #coords >= 4 then
        texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    else
        texture:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    end
    if object and object.iconR then
        texture:SetVertexColor(object.iconR, object.iconG or 1, object.iconB or 1)
    else
        texture:SetVertexColor(1, 1, 1)
    end
end

-- A dark plate with the entry's icon; every mouse button goes to the addon.
local function newIcon(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(ICON, ICON)
    b:RegisterForClicks("AnyUp")
    b.back = b:CreateTexture(nil, "BACKGROUND")
    b.back:SetAllPoints(b)
    b.back:SetColorTexture(0.035, 0.04, 0.055, 0.85)
    b.edges = skin.outline(b, 0.16)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
    b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
    b:SetScript("OnClick", function(self, mouse) if self.entry then M.clickEntry(self.entry, mouse, self) end end)
    b:SetScript("OnEnter", function(self)
        skin.edgeColor(self.edges, skin.ACCENT[1], skin.ACCENT[2], skin.ACCENT[3], 0.7)
        if self.entry then enterEntry(self.entry, self) end
    end)
    b:SetScript("OnLeave", function(self)
        skin.edgeColor(self.edges, 1, 1, 1, 0.16)
        if self.entry then leaveEntry(self.entry, self) end
    end)
    return b
end

local function fill(pool, parent, count)
    for i = 1, count do pool[i] = pool[i] or newIcon(parent) end
    for i = count + 1, #pool do pool[i]:Hide() end
end

-- ---- the addons' own buttons ----------------------------------------------------------------------------------------

local function hideAddonButton(button)
    if not button.foreverMinimapHook then
        button.foreverMinimapHook = true
        button:HookScript("OnShow", function(self) if hiddenButtons[self] then self:Hide() end end)
    end
    hiddenButtons[button] = true
    button:Hide()
end

-- Every button not in `keep` comes back.
local function showAddonButtons(keep)
    for button in pairs(hiddenButtons) do
        if not keep[button] then
            hiddenButtons[button] = nil
            if not (button.db and button.db.hide) then button:Show() end
        end
    end
end

-- "game" mode: the addons' own buttons back on the edge of the map as it is now, at the chosen size. LibDBIcon puts a
-- button at Minimap's half width plus a few pixels, so after the map grew they sat inside it. Plain buttons (no
-- LibDBIcon) that sat round the map go to the edge at the angle they had (Photronix on CurseForge, 2026-11-28: some
-- stayed inside the enlarged map).
-- A button carrying our size measures the offsets of its points in its own, scaled units, so LibDBIcon's and the
-- addons' own placing put a bigger button beyond the map. A hook on SetPoint turns every point on the map back into
-- the map's units, also when the addon places or drags it later.
local scaledButtons = {}   -- addon button -> true while it carries our size
local edgeButtons = {}     -- plain addon button -> true once we put it on the map's edge
local hookedPoints = {}
local pointing = false

-- How many of the button's own units make one unit of the map.
local function unitsPerMapUnit(button)
    local own, map = ask(button, "GetEffectiveScale"), ask(Minimap, "GetEffectiveScale")
    if type(own) ~= "number" or type(map) ~= "number" or own <= 0 then return 1 end
    return map / own
end

local function hookPoints(button)
    if hookedPoints[button] or not hooksecurefunc then return end
    hookedPoints[button] = true
    hooksecurefunc(button, "SetPoint", function(self, point, relativeTo, relativePoint, x, y)
        if pointing or not scaledButtons[self] or relativeTo ~= Minimap then return end
        if type(relativePoint) == "number" then relativePoint, x, y = point, relativePoint, x end
        local factor = unitsPerMapUnit(self)
        if factor == 1 then return end
        pointing = true
        pcall(self.SetPoint, self, point, relativeTo, relativePoint or point, (x or 0) * factor, (y or 0) * factor)
        pointing = false
    end)
end

-- Where LibDBIcon puts a button at `degrees` on a round or square map, in the map's units from its centre.
local function edgePoint(degrees)
    local angle = math.rad(degrees)
    local x, y = math.cos(angle), math.sin(angle)
    local w, h = M.window:GetWidth() / 2 + 5, M.window:GetHeight() / 2 + 5
    if GetMinimapShape and GetMinimapShape() == "SQUARE" then
        local dw, dh = math.sqrt(2 * w * w) - 10, math.sqrt(2 * h * h) - 10
        return math.max(-w, math.min(x * dw, w)), math.max(-h, math.min(y * dh, h))
    end
    return x * w, y * h
end

-- The angle of a plain button round the map in degrees, or nil when it sits well away from the map.
local function angleRoundMap(button)
    local bx, by = ask(button, "GetCenter")
    local mx, my = ask(Minimap, "GetCenter")
    if type(bx) ~= "number" or type(by) ~= "number" or type(mx) ~= "number" or type(my) ~= "number" then return nil end
    local own, map = ask(button, "GetEffectiveScale") or 1, ask(Minimap, "GetEffectiveScale") or 1
    local dx, dy = (bx * own - mx * map) / map, (by * own - my * map) / map
    local reach = math.max(M.window:GetWidth(), M.window:GetHeight()) / 2 * 1.42 + 30
    if not edgeButtons[button] and dx * dx + dy * dy > reach * reach then return nil end
    return math.deg(math.atan2 and math.atan2(dy, dx) or math.atan(dy, dx))
end

local function placeAddonButtons(list)
    local lib = libDBIcon()
    local scale = M.buttonScale()
    for _, entry in ipairs(list) do
        local button = entry.button
        if button and not hiddenButtons[button] and not button.isMoving then
            local degrees = entry.source == "button" and angleRoundMap(button)
            if scale ~= 1 or scaledButtons[button] then
                hookPoints(button)
                button:SetScale(scale)
                scaledButtons[button] = scale ~= 1 or nil
            end
            if entry.source == "ldb" then
                local position = button.db and button.db.minimapPos or 225
                if lib and lib.SetButtonToPosition then
                    pcall(lib.SetButtonToPosition, lib, button, position)
                elseif lib and lib.Refresh then
                    pcall(lib.Refresh, lib, entry.name)
                end
            elseif degrees then
                edgeButtons[button] = true
                local x, y = edgePoint(degrees)
                local factor = scaledButtons[button] and 1 or unitsPerMapUnit(button)
                button:ClearAllPoints()
                button:SetPoint("CENTER", Minimap, "CENTER", x * factor, y * factor)
            end
        end
    end
end

-- ---- beside the map -----------------------------------------------------------------------------------------------

-- A tidy column just outside the map, on the side of the screen with more room, from the map's top down; a long list
-- starts another column further out. Icons on the map's edge itself (the first try) covered the strip, the compass
-- letters and the map's own buttons (Tomáš, 2026-11-18).
local SIDE_ICON, SIDE_GAP = 24, 3

local function layEdge()
    local count = #entries
    local SIDE_ICON = math.floor(SIDE_ICON * M.buttonScale() + 0.5)
    fill(edgeIcons, holder, count)
    local height = M.overlay:GetHeight()
    local perColumn = math.max(1, math.floor((height + SIDE_GAP) / (SIDE_ICON + SIDE_GAP)))
    local x = M.overlay:GetCenter()
    local right = not x or x < UIParent:GetWidth() / 2
    -- Clear of the border and of the round buttons on the frame (Chrome.lua).
    local out = math.max(M.borderWidth and M.borderWidth() or 0, M.rimReach and M.rimReach() or 0) + 4
    for i, entry in ipairs(entries) do
        local icon = edgeIcons[i]
        icon.entry = entry
        setIcon(icon.icon, entry)
        icon:SetSize(SIDE_ICON, SIDE_ICON)
        local column, row = math.floor((i - 1) / perColumn), (i - 1) % perColumn
        local dx = out + column * (SIDE_ICON + SIDE_GAP)
        local dy = -row * (SIDE_ICON + SIDE_GAP)
        icon:ClearAllPoints()
        if right then
            icon:SetPoint("TOPLEFT", M.overlay, "TOPRIGHT", dx, dy)
        else
            icon:SetPoint("TOPRIGHT", M.overlay, "TOPLEFT", -dx, dy)
        end
        icon:Show()
    end
end
M.layButtonsBeside = layEdge

-- ---- the bar from a button ----------------------------------------------------------------------------------------

local function placeBarButton()
    local db = M.db()
    barButton:ClearAllPoints()
    if db.barX and db.barY then
        barButton:SetPoint("CENTER", UIParent, "BOTTOMLEFT", db.barX, db.barY)
    else
        barButton:SetPoint("TOPRIGHT", M.overlay, "TOPLEFT", -6, 0)
    end
end

-- The bar opens toward the middle of the screen, from the side of the button that opened it: the bar button, or the
-- round grid button on the gilded frame, which stands in for the bar button (LUCRYN liked the bar's box best,
-- 2026-12-20). barAnchor: the button it was opened from.
local barAnchor
local function layBar()
    local count = #entries
    fill(barIcons, bar, count)
    local scale = M.buttonScale()
    local ICON, CELL = math.floor(ICON * scale + 0.5), math.floor(CELL * scale + 0.5)
    local columns = math.max(1, math.min(count, BAR_COLUMNS))
    local rows = math.max(1, math.ceil(count / BAR_COLUMNS))
    bar:SetSize(8 + columns * CELL, 8 + rows * CELL)
    for i, entry in ipairs(entries) do
        local icon = barIcons[i]
        icon.entry = entry
        setIcon(icon.icon, entry)
        icon:SetSize(ICON, ICON)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", bar, "TOPLEFT", 7 + ((i - 1) % BAR_COLUMNS) * CELL, -7 - math.floor((i - 1) / BAR_COLUMNS) * CELL)
        icon:Show()
    end
    bar:ClearAllPoints()
    local anchor = barAnchor or barButton
    local x, y = anchor:GetCenter()
    local scale = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
    x, y = x and x * scale, y and y * scale
    local left = not x or x < UIParent:GetWidth() / 2
    local low = not y or y < UIParent:GetHeight() / 2
    local vertical = low and "BOTTOM" or "TOP"
    if left then
        bar:SetPoint(vertical .. "LEFT", anchor, vertical .. "RIGHT", 4, 0)
    else
        bar:SetPoint(vertical .. "RIGHT", anchor, vertical .. "LEFT", -4, 0)
    end
end

-- Opens or closes the bar's box by `anchor` (the round grid button on the gilded frame), in every mode.
function M.toggleButtonBar(anchor)
    if bar:IsShown() and barAnchor == anchor then
        bar:Hide()
        return false
    end
    barAnchor = anchor
    entries = M.shownButtonEntries()
    layBar()
    bar:Show()
    return true
end

-- ---- the menu -----------------------------------------------------------------------------------------------------

local function newMenuRow(i)
    local r = CreateFrame("Button", nil, menu)
    r:SetHeight(MENU_ROW)
    r:SetPoint("TOPLEFT", menu, "TOPLEFT", 1, -1 - (i - 1) * MENU_ROW)
    r:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -1, -1 - (i - 1) * MENU_ROW)
    r:RegisterForClicks("AnyUp")
    r.hover = r:CreateTexture(nil, "BACKGROUND")
    r.hover:SetAllPoints()
    r.hover:SetColorTexture(1, 1, 1, 0.08)
    r.hover:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", r, "LEFT", 6, 0)
    r.label = skin.label(r, "GameFontHighlightSmall")
    r.label:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.label:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    r:SetScript("OnEnter", function(self) self.hover:Show() if self.entry then enterEntry(self.entry, self) end end)
    r:SetScript("OnLeave", function(self) self.hover:Hide() if self.entry then leaveEntry(self.entry, self) end end)
    r:SetScript("OnClick", function(self, mouse)
        local entry = self.entry
        menu:Hide()
        if entry then M.clickEntry(entry, mouse, self) end
    end)
    return r
end

-- Opens the list by `anchor` (the strip), on the side with room.
function M.openButtonMenu(anchor)
    entries = M.shownButtonEntries()
    local count = math.max(1, #entries)
    for i = 1, count do menuRows[i] = menuRows[i] or newMenuRow(i) end
    for i = count + 1, #menuRows do menuRows[i]:Hide() end
    menu:SetSize(MENU_WIDTH, count * MENU_ROW + 2)
    if #entries == 0 then
        local r = menuRows[1]
        r.entry = nil
        r.icon:SetTexture(nil)
        r.label:SetText("No addon buttons")
        skin.muted(r.label, true)
        r:Show()
    end
    for i, entry in ipairs(entries) do
        local r = menuRows[i]
        r.entry = entry
        setIcon(r.icon, entry)
        r.label:SetText(entry.title)
        skin.muted(r.label, false)
        r:Show()
    end
    menu:ClearAllPoints()
    anchor = anchor or M.strip
    local _, y = anchor:GetCenter()
    if y and y < UIParent:GetHeight() / 2 then
        menu:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 4)
    else
        menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
    end
    catcher:Show()
    menu:Show()
end

function M.toggleButtonMenu(anchor)
    if menu:IsShown() then menu:Hide() else M.openButtonMenu(anchor) end
end

-- Whether this click on the strip is the one chosen to open the menu.
function M.isMenuClick(mouse)
    local key = M.db().menuKey
    for _, choice in ipairs(M.MENU_KEYS) do
        if choice.key == key and choice.mouse == mouse then
            local shift, ctrl, alt = IsShiftKeyDown(), IsControlKeyDown(), IsAltKeyDown()
            if choice.modifier == "shift" then return shift and not ctrl and not alt and true or false end
            if choice.modifier == "ctrl" then return ctrl and not shift and not alt and true or false end
            if choice.modifier == "alt" then return alt and not shift and not ctrl and true or false end
            return true
        end
    end
    return false
end

function M.menuKeyLabel()
    for _, choice in ipairs(M.MENU_KEYS) do
        if choice.key == M.db().menuKey then return choice.label end
    end
    return M.MENU_KEYS[1].label
end

-- ---- putting it together ------------------------------------------------------------------------------------------

function M.applyButtons()
    if not holder then return end
    local all = M.buttonEntries()
    entries = M.shownButtonEntries(all)
    local mode = M.buttonMode()
    -- Ours stand in for every addon button outside "game"; a button taken off stays hidden in every mode.
    local keep = {}
    for _, entry in ipairs(all) do
        if entry.button and (mode ~= "game" or M.buttonHidden(entry.key)) then
            keep[entry.button] = true
            hideAddonButton(entry.button)
        end
    end
    showAddonButtons(keep)
    if mode == "game" then placeAddonButtons(all) end
    if mode == "edge" then layEdge() else fill(edgeIcons, holder, 0) end
    -- The round grid button on the gilded frame opens the same box: then the bar button itself is not needed.
    local rimGrid = M.rimOn and M.rimOn("addons") or false
    barButton:SetShown(mode == "bar" and not rimGrid)
    if mode == "bar" and not rimGrid then
        placeBarButton()
        if barAnchor ~= barButton and bar:IsShown() then bar:Hide() end
        barAnchor = barButton
        layBar()
    elseif not rimGrid then
        bar:Hide()
    end
    M.buttonCount = #all
    M.buttonsShown = #entries
    M.appliedButtonMode = mode
    M.placedForWidth = M.window:GetWidth()
end

function M.buildButtons()
    -- Round the map: over the map's own frames, not clipped by the overlay.
    holder = CreateFrame("Frame", "ImmersiveMapButtonEdge", UIParent)
    holder:SetAllPoints(M.overlay)
    holder:SetFrameStrata(M.overlay:GetFrameStrata())
    holder:SetFrameLevel(M.overlay:GetFrameLevel() + 12)
    M.buttonEdge = holder
    M.edgeIcons = edgeIcons

    barButton = CreateFrame("Button", "ImmersiveMapButtonBarToggle", UIParent)
    barButton:SetSize(28, 28)
    barButton:SetFrameStrata("MEDIUM")
    barButton:SetFrameLevel(20)
    barButton:SetClampedToScreen(true)
    barButton:SetMovable(true)
    barButton:RegisterForDrag("LeftButton")
    barButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    skin.panel(barButton, 0.92, 0.2)
    local mark = barButton:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", barButton, "TOPLEFT", 3, -3)
    mark:SetPoint("BOTTOMRIGHT", barButton, "BOTTOMRIGHT", -3, 3)
    mark:SetTexture(M.ICON)
    barButton:SetScript("OnDragStart", function(self) self:StartMoving() end)
    barButton:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        M.db().barX, M.db().barY = x, y
        placeBarButton()
        if bar:IsShown() then layBar() end
    end)
    barButton:SetScript("OnClick", function(self, mouse)
        if mouse == "RightButton" then
            M.openOptions("buttons")
        else
            M.toggleButtonBar(self)
        end
    end)
    skin.tip(barButton, "Addon buttons", function()
        return { "Click: the bar with " .. #M.shownButtonEntries() .. " addon buttons.", "Drag: move this button.",
            "Right-click: settings." }
    end)
    barButton:Hide()
    M.barButton = barButton

    -- On UIParent, not on the bar button: the round grid button opens it too, while the bar button is hidden.
    bar = CreateFrame("Frame", "ImmersiveMapButtonBar", UIParent)
    bar:SetFrameStrata("HIGH")   -- over the gilded frame, whose strata is over the map's
    bar:SetFrameLevel(21)
    bar:SetClampedToScreen(true)
    if UISpecialFrames then table.insert(UISpecialFrames, "ImmersiveMapButtonBar") end   -- Esc closes it
    skin.panel(bar, 0.94, 0.14)
    bar:Hide()
    M.buttonBar = bar
    M.barIcons = barIcons

    menu = CreateFrame("Frame", "ImmersiveMapButtonMenu", UIParent)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetToplevel(true)
    menu:SetClampedToScreen(true)
    skin.panel(menu, 0.98, 0.16)
    menu:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "ImmersiveMapButtonMenu") end
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetFrameStrata("FULLSCREEN")
    catcher:SetAllPoints(UIParent)
    catcher:RegisterForClicks("AnyUp")
    catcher:SetScript("OnClick", function() menu:Hide() end)
    catcher:Hide()
    menu:SetScript("OnHide", function() catcher:Hide() end)
    M.buttonMenu = menu
    M.menuRows = menuRows
end

-- Addons make their buttons as they load, some late: a look every few seconds catches them. The map's height
-- and its side of the screen lay the column beside it again; it shows and fades with the map.
local edgeSize, edgeShape   -- the map's height and side of the screen the column was laid for
function M.updateButtons(elapsed)
    local mode = M.buttonMode()
    if mode ~= M.appliedButtonMode then
        M.applyButtons()
        return
    end
    if mode == "game" and M.window:GetWidth() ~= M.placedForWidth then
        M.applyButtons()   -- the map changed size: the addons' own buttons back on its edge
        return
    end
    if mode == "edge" then
        holder:SetShown(M.overlay:IsShown())
        holder:SetAlpha(M.overlay:GetAlpha())
        local x = M.overlay:GetCenter()
        local side = not x or x < UIParent:GetWidth() / 2
        if M.overlay:GetHeight() ~= edgeSize or side ~= edgeShape then
            edgeSize, edgeShape = M.overlay:GetHeight(), side
            layEdge()
        end
    end
    scanTimer = scanTimer + elapsed
    if scanTimer < 5 then return end
    scanTimer = 0
    if #M.buttonEntries() ~= (M.buttonCount or 0) then M.applyButtons() end
end
