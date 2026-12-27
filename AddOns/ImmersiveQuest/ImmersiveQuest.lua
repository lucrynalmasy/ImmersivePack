-- Modified by LUCRYN for ImmersiveQuest (2026): renamed from StoryQuest, see CHANGES.md.
-- Original: StoryQuest by nezroy, Apache License 2.0 (see LICENSE).
local _, PKG = ...
local Debug = PKG.Debug

-- global API for this addon
IMMERSIVEQUEST_ADDON = {}
IMMERSIVEQUEST_ADDON.VERSION_STRING = "ImmersiveQuest 1.6.10"
IMMERSIVEQUEST_ADDON.VERSION = "1.6.10"

-- setup slash commands
_G["SLASH_IMMERSIVEQUEST1"] = "/iq"
_G["SLASH_IMMERSIVEQUEST2"] = "/immersivequest"
_G["SLASH_IMMERSIVEQUEST3"] = "/immersionquest" -- the old name still works
SlashCmdList["IMMERSIVEQUEST"] = function(msg)
    local cmd, args = msg:match("^(%S*)%s*(.-)$")
    Debug("slash command:", cmd, "args:", args)
    if cmd == "cid" then
        --PKG.QUESTVIEW_DEBUG_CREATURE_ID = tonumber(args)
    elseif cmd == "full" then
        ImmersiveQuestFrame:ToggleFullScreen()
    elseif cmd == "close" then
        -- emergency exit if a window ever stays up: closes it, ends the talk and gives
        -- Blizzard's own frames back
        ImmersiveQuestFrame:forceClose("manual")
        DEFAULT_CHAT_FRAME:AddMessage("ImmersiveQuest: window closed.")
    elseif cmd == "form" then
        IMMERSIONQUEST_DB = IMMERSIONQUEST_DB or {}
        local on = PKG.Settings.Get("ShowForm") == false
        IMMERSIONQUEST_DB.ShowForm = on
        DEFAULT_CHAT_FRAME:AddMessage("ImmersiveQuest: your character " .. (on and "talks in its form (shapeshift, fish and so on)." or "shows its normal shape.") .. " Takes effect the next time the window opens.")
    elseif cmd == "talk" then
        IMMERSIONQUEST_DB = IMMERSIONQUEST_DB or {}
        local on = PKG.Settings.Get("TalkChain") == false
        IMMERSIONQUEST_DB.TalkChain = on
        DEFAULT_CHAT_FRAME:AddMessage("ImmersiveQuest: talk gestures on long text " .. (on and "on." or "off."))
    elseif cmd == "book" then
        IMMERSIONQUEST_DB = IMMERSIONQUEST_DB or {}
        local n = tonumber(args)
        if args == "off" then
            IMMERSIONQUEST_DB.ReadBook = "off"
        elseif args == "auto" then
            IMMERSIONQUEST_DB.ReadBook = nil
        elseif n and n > 0 then
            IMMERSIONQUEST_DB.ReadBook = n
        end
        local b = PKG.ReadBook()
        DEFAULT_CHAT_FRAME:AddMessage("ImmersiveQuest: reading book is " .. (b and ("item " .. b) or "off or none found") .. ". /iq book <itemID>, auto or off.")
    elseif cmd == "scroll" then
        IMMERSIONQUEST_DB = IMMERSIONQUEST_DB or {}
        local cur, nextv = PKG.ReadKit(), nil
        local n = tonumber(args)
        if args == "off" then
            nextv = "off"
        elseif n and n > 0 then
            nextv = n
        else
            -- cycle 29521 > 230853 > off > 29521
            local kits = PKG.READ_KITS
            if not cur then
                nextv = kits[1]
            else
                nextv = "off"
                for i, k in ipairs(kits) do
                    if k == cur then
                        nextv = kits[i + 1] or "off"
                    end
                end
            end
        end
        IMMERSIONQUEST_DB.ReadKit = nextv
        DEFAULT_CHAT_FRAME:AddMessage("ImmersiveQuest: reading scroll " ..
            (nextv == "off" and "off" or ("kit " .. nextv)) .. ". Shows on the next quest you read.")
    elseif cmd == "errors" then
        local list = type(IMMERSIONQUEST_DB) == "table" and IMMERSIONQUEST_DB.QuestErrors
        if type(list) ~= "table" or #list == 0 then
            DEFAULT_CHAT_FRAME:AddMessage("ImmersiveQuest: no quest errors written down.")
        else
            for _, r in ipairs(list) do
                DEFAULT_CHAT_FRAME:AddMessage("ImmersiveQuest: " .. tostring(r.when or "") .. " " .. PKG.QuestErrorLine(r))
            end
        end
    elseif cmd == "size" then
        ImmersiveQuestFrame:SizeCommand(args)
    elseif cmd == "pose" then
        ImmersiveQuestFrame:PoseCommand(args)
    elseif cmd == "model" then
        ImmersiveQuestFrame:ModelReport()
    elseif cmd == "" or cmd == "settings" or cmd == "options" then
        PKG.OpenSettings()
    elseif cmd == "bar" then
        local bar = PKG.bar
        if not (bar and bar.kind) then
            DEFAULT_CHAT_FRAME:AddMessage("ImmersiveQuest: no minimap here for the bar button.")
        else
            bar.SetShown(not bar.Shown())
            DEFAULT_CHAT_FRAME:AddMessage(bar.Shown() and "ImmersiveQuest: bar button shown."
                or "ImmersiveQuest: bar button hidden. /iq bar brings it back.")
        end
    else
        DEFAULT_CHAT_FRAME:AddMessage("ImmersiveQuest: invalid command")
    end
end

-- Added for LUCRYN's setup (2026), our own code: the settings page, a button
-- for minimap button bars (OneForAll's bar at the bottom right), and the
-- addon list button by the minimap. Click: settings. Right-click: switch
-- between full screen and a window.
function PKG.OpenSettings()
    local c = PKG.SettingsCategory
    local S = rawget(_G, "Settings")
    if c and S and S.OpenToCategory then
        local id = c.GetID and c:GetID() or c.ID
        if PKG.Try("opening the settings", S.OpenToCategory, id) then return true end
    end
    DEFAULT_CHAT_FRAME:AddMessage("ImmersiveQuest: the settings are under Esc, Options, AddOns, ImmersiveQuest.")
    return false
end

local function barClick(button)
    if button == "RightButton" then
        ImmersiveQuestFrame:ToggleFullScreen()
        DEFAULT_CHAT_FRAME:AddMessage(PKG.Settings.Get("FullScreen") and "ImmersiveQuest: full screen."
            or "ImmersiveQuest: in a window.")
    else
        PKG.OpenSettings()
    end
end

if PKG.BarButton then
    PKG.bar = PKG.BarButton.New({
        name = "ImmersiveQuest",
        title = "ImmersiveQuest",
        icon = "Interface\\AddOns\\ImmersiveQuest\\textures\\BarIcon",
        angle = 215,
        store = function()
            if type(IMMERSIONQUEST_DB) ~= "table" then IMMERSIONQUEST_DB = {} end
            if type(IMMERSIONQUEST_DB.minimap) ~= "table" then IMMERSIONQUEST_DB.minimap = {} end
            return IMMERSIONQUEST_DB.minimap
        end,
        click = function(_, button) barClick(button) end,
        tooltip = function(tt)
            tt:AddLine("Click: settings.", 1, 1, 1)
            tt:AddLine("Right-click: " .. (PKG.Settings.Get("FullScreen") and "back to a window." or "full screen."), 1, 1, 1)
        end,
    })
end

function ImmersiveQuest_OnAddonCompartmentClick(_, button)
    barClick(button)
end
