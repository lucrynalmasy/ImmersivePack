-- Modified by LUCRYN for ImmersiveQuest (2026): renamed from StoryQuest, see CHANGES.md.
-- Original: StoryQuest by nezroy, Apache License 2.0 (see LICENSE).
local _, PKG = ...

-- 1.4.14 (LUCRYN): up to nearly the whole screen. The most the window can grow is what
-- fits the screen's width and height (a little under, so the edges stay visible).
function PKG.MaxScale()
    local w, h = 950, 474
    local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
    if type(uw) ~= "number" or type(uh) ~= "number" or uw <= 0 or uh <= 0 then
        return 2.0
    end
    local m = math.min(uw / w, uh / h) * 0.97
    return math.max(2.0, math.floor(m * 20) / 20)
end

local Debug = PKG.Debug

local DEFAULT_DB = {
    ["LockFrame"] = false,
    ["ScaleFrame"] = 1.0,
    ["HelmetMode"] = 1,
    ["ScalePlayer"] = 1.0,
    ["WeaponMode"] = 1,
    ["TitleStyle"] = 1,
    ["TalkWindow"] = true,
    ["SpokenSync"] = true,
    ["FullScreen"] = false,
    ["WalkIn"] = true,
    ["SpacePicks"] = true,
    ["TalkChain"] = true,
    ["IdleGestures"] = true,
    ["BestSell"] = true,
    ["ShowForm"] = true,
    ["FadeIn"] = true,
    ["FadeButtons"] = true,
    ["ChoiceSize"] = 1.0,
    ["TitleSize"] = 1.0,
    ["TalkSize"] = 1.0,
    ["ReadScroll"] = true,
}

local callback = nil
local function OnSettingChanged(setting, value)
    if callback and type(callback) == "function" then
        callback(setting, value)
    end
end

local function ScaleFormatter(value)
    return string.format("%.2f", value)
end

local function Setup(use_callback)
    callback = use_callback
    local category = Settings.RegisterVerticalLayoutCategory("ImmersiveQuest")
    PKG.SettingsCategory = category   -- the bar button opens it

    do
        local var = "LockFrame"
        local name = "Lock Size and Position"
        local tooltip = "Holds the ImmersiveQuest window at its size and place: no moving, no resizing, and it puts itself back if another addon changes the UI scale. The padlock in the window's top left does the same."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        PKG.LockSetting = setting
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    do
        local var = "ScaleFrame"
        local name = "Scale Window"
        -- (also set by dragging the window's corner grip)
        local tooltip = "Adjusts the size of the ImmersiveQuest window."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        local opts = Settings.CreateSliderOptions(0.5, (PKG.MaxScale and PKG.MaxScale()) or 2.0, 0.05)
        opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, ScaleFormatter)
        PKG.ScaleSetting = setting
        Settings.CreateSlider(category, setting, opts, tooltip)
    end

    do
        local var = "ChoiceSize"
        local name = "Middle Text Size"
        local tooltip = "Sizes everything between the characters: choices, quest objectives, required items and rewards. The title and talk text have their own sliders."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        local opts = Settings.CreateSliderOptions(0.3, 1.5, 0.05)
        opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, ScaleFormatter)
        Settings.CreateSlider(category, setting, opts, tooltip)
    end

    do
        local var = "TitleSize"
        local name = "Title Size"
        local tooltip = "Sizes the title at the top of the window."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        local opts = Settings.CreateSliderOptions(0.5, 1.5, 0.05)
        opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, ScaleFormatter)
        Settings.CreateSlider(category, setting, opts, tooltip)
    end

    do
        local var = "TalkSize"
        local name = "Talk Text Size"
        local tooltip = "Sizes the talk text at the bottom of the window."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        local opts = Settings.CreateSliderOptions(0.5, 1.2, 0.05)
        opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, ScaleFormatter)
        Settings.CreateSlider(category, setting, opts, tooltip)
    end

    do
        local var = "TitleStyle"
        local name = "Title Style"
        local tooltip = "Adjusts the style of the title bar."
        local defVal = DEFAULT_DB[var]

        local function GetOptions()
            local container = Settings.CreateControlTextContainer()
            container:Add(1, "Default")
            container:Add(2, "Thin")
            container:Add(3, "Transparent")
            return container:GetData()
        end

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateDropdown(category, setting, GetOptions, tooltip)
    end

    do
        local var = "TalkWindow"
        local name = "Use for all NPC talk"
        local tooltip = "Opens this window whenever you talk to an NPC, with their greeting and a numbered list of their quests and options. Off: only quests use it."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    do
        local var = "SpokenSync"
        local name = "Follow Spoken's voice"
        local tooltip = "With the Spoken addon installed, the pages turn as the NPC's voice reads them. Clicking or pressing a key to turn a page yourself stops following for that page."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    do
        local var = "WalkIn"
        local name = "Walk in"
        local tooltip = "When the window opens, you walk in from the left and the NPC from the right, then you turn to face each other. Skipped for boards and objects."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    do
        local var = "SpacePicks"
        local name = "Space picks option 1"
        local tooltip = "At the end of the text, Space accepts a new quest, continues a progress page or completes a turn-in. Not when you have a reward to choose, and never in NPC menus."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    do
        local var = "ShowForm"
        local name = "Talk in my form"
        local tooltip = "If you are in a shapeshift form (a druid form, a Deviate Fish and so on), your character talks in it. Turn this off to always show your normal shape. Takes effect the next time the window opens."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    do
        local var = "BestSell"
        local name = "Mark the best vendor price"
        local tooltip = "When you pick a quest reward, the choice that sells for the most gets a gold coin after its name."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    do
        local var = "IdleGestures"
        local name = "Idle movement while you decide"
        local tooltip = "While you pick a reply or read, the NPC talks calmly now and then and your character nods now and then, so nobody stands frozen."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    do
        local var = "FadeIn"
        local name = "Fade the window in"
        local tooltip = "The window eases in over a quarter second instead of popping on."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    do
        local var = "ReadScroll"
        local name = "Parchment while reading"
        local tooltip = "When there's no NPC (an item, a sign or a quest that starts by itself), its text is written on a parchment. With Spoken, the word being read is marked. The text follows the Talk Text Size setting."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    do
        local var = "FadeButtons"
        local name = "Hide the window's buttons while talking"
        local tooltip = "The padlock, full screen and resize buttons (and Spoken's buttons) fade away a moment after the talk starts. Point at one to bring it back."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    do
        local var = "TalkChain"
        local name = "Talk gestures on long text"
        local tooltip = "On long lines the NPC keeps talking with gestures that fit what is said (calm for sad text, a question gesture for questions). Short lines get one gesture. Off: one gesture per line."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    do
        local var = "FullScreen"
        local name = "Full Screen"
        local tooltip = "Blows the window up to fill the screen, with black around it. The button in the window's top right corner does the same."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
        PKG.FullScreenSetting = setting
    end

    do
        local var = "HelmetMode"
        local name = "Head Slot Behavior (global)"
        local tooltip = "Determines the default head slot visibility behavior for all characters."
        local defVal = DEFAULT_DB[var]

        local function GetOptions()
            local container = Settings.CreateControlTextContainer()
            container:Add(1, "Show Head Slot")
            container:Add(2, "Hide Head Slot")
            return container:GetData()
        end

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateDropdown(category, setting, GetOptions, tooltip)
    end

    do
        local var = "HelmetMode"
        local name = "Head Slot Behavior (character)"
        local tooltip = "Determines the head slot visibility behavior for the current character."
        local defVal = DEFAULT_DB[var]

        local function GetOptions()
            local container = Settings.CreateControlTextContainer()
            container:Add(1, "Use Global Setting")
            container:Add(2, "Show Head Slot")
            container:Add(3, "Hide Head Slot")
            return container:GetData()
        end

        local setting = Settings.RegisterAddOnSetting(category, "Char" .. var, var, IMMERSIONQUEST_CHAR_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateDropdown(category, setting, GetOptions, tooltip)
    end

    do
        local var = "WeaponMode"
        local name = "Weapon Behavior (global)"
        local tooltip = "Determines the default weapon behavior for all characters."
        local defVal = DEFAULT_DB[var]

        local function GetOptions()
            local container = Settings.CreateControlTextContainer()
            container:Add(1, "Stow Weapons")
            container:Add(2, "Draw Weapons")
            container:Add(3, "Hide Weapons")
            return container:GetData()
        end

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateDropdown(category, setting, GetOptions, tooltip)
    end

    do
        local var = "WeaponMode"
        local name = "Weapon Behavior (character)"
        local tooltip = "Determines the weapon behavior for the current character."
        local defVal = DEFAULT_DB[var]

        local function GetOptions()
            local container = Settings.CreateControlTextContainer()
            container:Add(1, "Use Global Setting")
            container:Add(2, "Stow Weapons")
            container:Add(3, "Draw Weapons")
            container:Add(4, "Hide Weapons")
            return container:GetData()
        end

        local setting = Settings.RegisterAddOnSetting(category, "Char" .. var, var, IMMERSIONQUEST_CHAR_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        Settings.CreateDropdown(category, setting, GetOptions, tooltip)
    end

    do
        local var = "ScalePlayer"
        local name = "Scale Player Model"
        local tooltip = "Adjusts the size of the player model for the current character."
        local defVal = DEFAULT_DB[var]

        local setting = Settings.RegisterAddOnSetting(category, var, var, IMMERSIONQUEST_CHAR_DB, type(defVal), name, defVal)
        setting:SetValueChangedCallback(OnSettingChanged)
        local opts = Settings.CreateSliderOptions(0.5, 2.0, 0.05)
        opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, ScaleFormatter)
        Settings.CreateSlider(category, setting, opts, tooltip)
    end

    Settings.RegisterAddOnCategory(category)
end

local function Get(name, only_global)
    if not only_global and IMMERSIONQUEST_CHAR_DB[name] ~= nil then
        return IMMERSIONQUEST_CHAR_DB[name]
    elseif IMMERSIONQUEST_DB[name] ~= nil then
        return IMMERSIONQUEST_DB[name]
    else
        return DEFAULT_DB[name]
    end
end

PKG.Settings = {
    ["Setup"] = Setup,
    ["Get"] = Get
}
