-- Modified by LUCRYN for ImmersiveQuest (2026): renamed from StoryQuest, see CHANGES.md.
-- Original: StoryQuest by nezroy, Apache License 2.0 (see LICENSE).
local _, PKG = ...
local Debug = PKG.Debug

local mapBGs = PKG.MAP_BGS
local instanceBGs = PKG.INSTANCE_BGS
local object_types = PKG.OBJECT_TYPES
local Dialogue = PKG.Dialogue
local SpokenSync = PKG.SpokenSync
local Parchment = PKG.Parchment
local Rewards = PKG.Rewards

ImmersiveQuestFrameMixin = {}
local ImmersiveQuest = ImmersiveQuestFrameMixin

local SKIP_TO_END = "Skip to End"
if PKG.FF.SkipToEnd then
    SKIP_TO_END = COVENANT_MISSIONS_SKIP_TO_END
end

local FULL_WIDTH = 950 -- the container's width: in full screen it spans the screen
local FULL_LIST_SCALE = 0.6 -- choice text in full screen, compared to the window
local FULL_TITLE_SCALE = 0.6 -- the title in full screen, compared to the window
local SUMMARY_TOP = 110 -- the "Quest Objectives" heading, above the window's middle
local FULL_BUTTON_SCALE = 0.45 -- the back-to-window button in full screen
local HINT_SCALE = 0.7 -- the continue prompt in full screen, of the choice list's size
local WINDOW_HINT_SCALE = 0.85
local FULL_HEIGHT = 474 -- and its height, which can run past the screen's
local TITLE_MARGIN = 8 -- full screen: at least this much above the title
local TITLE_DROP = 10 -- full screen: nudge the title down off the screen's top edge

-- The size of everything between the characters: full screen's own scale times the
-- "Middle Text Size" setting (saved as ChoiceSize). 1.4.31 sized only the choice list;
-- since 1.5.2 (LUCRYN: the objectives were still big at 0.60) it also sizes the
-- objectives, the required items and the reward panel. Never the title or talk text.
function ImmersiveQuest:applyChoiceSize(full)
    if full == nil then
        full = self.isFullScreen
    end
    local list = self.container.choices
    local cs = tonumber(PKG.Settings.Get("ChoiceSize")) or 1
    local ls = (full and FULL_LIST_SCALE or 1) * cs
    list:SetScale(ls)
    list.space = Dialogue.LIST_SPACE / ls
    list:ClearAllPoints()
    list:SetPoint("TOP", self.container, "TOP", 0, -100 / ls)
    if list:IsShown() and list.items then
        Dialogue.ShowList(list, list.items)
    end

    local sm = self.container.summary
    sm:SetScale(ls)
    sm:ClearAllPoints()
    -- its heading sits 160 above its middle: keep that heading in place at any size
    sm:SetPoint("CENTER", self.container, "CENTER", 0, SUMMARY_TOP / ls - 160)

    local rw = self.container.rewards
    if rw then
        rw:SetScale(ls)
        rw:ClearAllPoints()
        rw:SetPoint("TOP", self.container, "TOP", 0, -100 / ls)
        rw.space = Rewards.SPACE / ls -- the same room on screen, in the panel's smaller units
        if rw:IsShown() and rw.data then
            Rewards.Draw(rw)
        end
    end
end

-- Sets a text's font to its own size times scale (always from the first size seen, so
-- it doesn't pile up).
local function sizeFont(fs, scale)
    if not fs.iqFont then
        local file, size, flags = fs:GetFont()
        if not (file and size and size > 0) then
            return
        end
        fs.iqFont = { file, size, flags }
    end
    fs:SetFont(fs.iqFont[1], fs.iqFont[2] * scale, fs.iqFont[3])
end

-- The title's size (1.5.3, LUCRYN: huge in full screen, too much text and not enough
-- immersion). Full screen scales the whole window up, so the title is brought down like
-- the text between the characters, times the "Title Size" setting. Not the talk text.
function ImmersiveQuest:applyTitleSize(full)
    if full == nil then
        full = self.isFullScreen
    end
    local scale = (full and FULL_TITLE_SCALE or 1) * (tonumber(PKG.Settings.Get("TitleSize")) or 1)
    sizeFont(self.container.floaty.title, scale)
    self:placeTitle(full)
end

-- Puts the title in its style's band. In full screen the scaled window can be taller than
-- the screen (ultrawides), so its top is cut off: the whole title has to sit below that
-- cut (1.5.5, LUCRYN: the Thin style's title was sliced off by the screen's edge).
function ImmersiveQuest:placeTitle(full)
    if full == nil then
        full = self.isFullScreen
    end
    local t = self.container.floaty.title
    local down = 0
    if full then
        down = TITLE_DROP
        local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
        if type(uw) == "number" and type(uh) == "number" and uw > 0 and uh > 0 then
            local cut = math.max(0, (FULL_HEIGHT - uh * FULL_WIDTH / uw) / 2)
            local _, size = t:GetFont()
            local middle = cut + TITLE_MARGIN + (size or 24) / 2
            down = math.max(down, middle - (t:GetHeight() or 0) / 2)
        end
    end
    t:ClearAllPoints()
    t:SetPoint("TOP", self.container.floaty, "TOP", 0, -down)
end

-- The talk text at the bottom: the "Talk Text Size" setting only (1.5.4). The same size
-- in full screen as always, LUCRYN likes it there.
function ImmersiveQuest:applyTalkSize()
    local scale = tonumber(PKG.Settings.Get("TalkSize")) or 1
    local t = self.container.dialog.text
    sizeFont(t, scale)
    -- smaller text gets shorter lines instead of running across the whole window, but
    -- never less room for words than at the normal size
    self.talkWidth = scale > 1 and 750 * scale or 250 + 500 * scale
    local shown = t:GetText()
    if shown and shown ~= "" then
        self:setBalancedText(shown)
    end
    Parchment.Refit(self)
end

function ImmersiveQuest:applyFullScreen()
    local full = PKG.Settings.Get("FullScreen") and true or false
    local icon = "Interface/AddOns/ImmersiveQuest/textures/icons/" .. (full and "windowed" or "fullscreen") .. ".png"
    local fb = self.container.fullButton
    fb:SetNormalTexture(icon)
    fb:SetHighlightTexture(icon, "ADD")
    -- In full screen the window runs past the top of the screen, so the button
    -- moves to the screen's own corner. The whole window is scaled up there, so the
    -- button and the choice list are scaled back down to stay a normal size.
    fb:ClearAllPoints()
    -- 1.4.31: a close X in the corner, the full screen button just left of it
    local cb = self.container.closeButton
    if cb then
        cb:ClearAllPoints()
    end
    -- 1.4.32 (LUCRYN): the X is half the size and tucked into the corner; the full screen
    -- button sits left of it, lined up on its middle
    if full then
        fb:SetScale(FULL_BUTTON_SCALE)
        if cb then
            cb:SetScale(FULL_BUTTON_SCALE)
            cb:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -12, -14)
            fb:SetPoint("RIGHT", cb, "LEFT", -12, 0)
        else
            fb:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -10)
        end
    else
        fb:SetScale(1)
        if cb then
            cb:SetScale(1)
            cb:SetPoint("TOPRIGHT", self.container, "TOPRIGHT", -18, -20)
            fb:SetPoint("RIGHT", cb, "LEFT", -12, 0)
        else
            fb:SetPoint("TOPRIGHT", self.container, "TOPRIGHT", -12, -12)
        end
    end
    self:applyChoiceSize(full)
    self:applyTitleSize(full)
    self:applyTalkSize()
    local ls = full and FULL_LIST_SCALE or 1
    -- The red Skip/Continue/Cancel buttons hang under the window, which is off the
    -- screen in full screen. There the "click to continue" prompt and the reward
    -- panel's buttons do their job (Esc closes), so they're switched off.
    for _, b in ipairs({ self.container.acceptButton, self.container.cancelButton }) do
        -- 1.4.14 (LUCRYN): the red Continue and Cancel are gone in the window too; the
        -- "click or press Space" prompt, Skip and Esc cover them
        b:SetAlpha(0)
        b:EnableMouse(false)
    end
    local hint = self.container.hint
    if hint then
        hint:SetScale(full and ls * HINT_SCALE or WINDOW_HINT_SCALE)
        hint:ClearAllPoints()
        local k = self.container.skip
        k:SetScale(ls)
        k:ClearAllPoints()
        if full then
            -- the scaled window's bottom edge is below the screen (about 100 px on a
            -- wide screen), so in full screen these sit on the screen's own bottom
            hint:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 6)
            k:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -24, 12)
        else
            hint:SetPoint("BOTTOM", self.container, "BOTTOM", 0, 2)
            k:SetPoint("BOTTOMRIGHT", self.container, "BOTTOMRIGHT", -52, 6)
        end
    end
    self.isFullScreen = full
    self:refreshLock() -- the padlock is window mode only
    if self:IsShown() then
        self:updateHint()
    end
    if self.resizeButton then
        self.resizeButton:SetShown(not full and not PKG.Settings.Get("LockFrame")) -- window mode only, and not while locked
    end
    self.fullBackdrop:SetShown(full)
    self.border:SetShown(not full)
    if full then
        if not self.windowPoint then
            self.windowPoint = { self:GetPoint(1) }
        end
        local screenW = UIParent:GetWidth() * UIParent:GetScale()
        self:SetScale(screenW / FULL_WIDTH)
        self:SetClampedToScreen(false)
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    else
        self:SetScale(UIParent:GetScale() * PKG.Settings.Get("ScaleFrame"))
        self:SetClampedToScreen(true)
        if self.windowPoint and self.windowPoint[1] then
            self:ClearAllPoints()
            self:SetPoint(unpack(self.windowPoint))
        end
        self.windowPoint = nil
        self:applyPlace()
    end
    self.isFullScreen = full
    PKG.Try("moving Spoken's buttons", PKG.SpokenDock)
    self:applyLockFrame()
end

-- Resize grip (window mode): drag the bottom right corner to make the window bigger
-- or smaller. The top left corner stays put; the size is saved as "Scale Window".
local MIN_SCALE = 0.5

function ImmersiveQuest:ResizeStart()
    if self.isFullScreen then
        return
    end
    local eff = self:GetEffectiveScale()
    local x, y = GetCursorPosition()
    self.resizing = {
        x = x, y = y,
        left = self:GetLeft() * eff, top = self:GetTop() * eff,
        w = self:GetWidth() * eff, h = self:GetHeight() * eff,
        sf = PKG.Settings.Get("ScaleFrame") or 1,
    }
end

function ImmersiveQuest:ResizeUpdate()
    local r = self.resizing
    if not r then
        return
    end
    local x, y = GetCursorPosition()
    local ratio = ((r.w + x - r.x) / r.w + (r.h - (y - r.y)) / r.h) / 2
    local sf = math.max(MIN_SCALE, math.min(PKG.MaxScale(), r.sf * ratio))
    self.resizeValue = sf
    self:SetScale(UIParent:GetScale() * sf)
    local eff = self:GetEffectiveScale()
    -- the top left corner stays put, unless a bigger window would run off the screen
    local left, top = r.left / eff, r.top / eff
    local uw, uh = UIParent:GetWidth() / sf, UIParent:GetHeight() / sf
    local w, h = self:GetWidth(), self:GetHeight()
    if type(uw) == "number" and type(w) == "number" and w > 0 then
        left = math.max(0, math.min(left, uw - w))
        top = math.max(h, math.min(top, uh))
    end
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

function ImmersiveQuest:ResizeStop()
    if not self.resizing then
        return
    end
    self:ResizeUpdate()
    self.resizing = nil
    self:savePlace()
    local sf = math.floor((self.resizeValue or 1) * 100 + 0.5) / 100
    self.resizeValue = nil
    if PKG.ScaleSetting and PKG.ScaleSetting.SetValue then
        PKG.ScaleSetting:SetValue(sf) -- keeps the settings slider in step
    else
        IMMERSIONQUEST_DB.ScaleFrame = sf
        self:UiScaleChanged()
    end
end

-- /iq model: what the player model is doing, for bug reports
function ImmersiveQuest:ModelReport()
    local pm = self.container.playerModel
    local function v(x) return tostring(x) end
    local fid = pm.GetModelFileID and pm:GetModelFileID()
    local msg = ("ImmersiveQuest player model: shown=%s visible=%s alpha=%s unitSet=%s loaded=%s file=%s scale=%s fullScreen=%s window=%s readAnim=%s scroll=%s emoteEnd=%s blend=%s book=%s bookResult=%s"):format(
        v(pm:IsShown()), v(pm.IsVisible and pm:IsVisible()), v(pm:GetAlpha()), v(pm.is_unit_set), v(pm.is_loaded),
        v(fid), v(pm.GetModelScale and pm:GetModelScale()), v(self.isFullScreen), v(self:IsShown()),
        v(pm.Has and pm.Has(pm, 520)), v(pm.kit_on or PKG.ReadKit() or "off"),
        v(pm.tells_end), v(pm.GetDoBlend and pm:GetDoBlend()),
        v(pm.book_on or PKG.ReadBook() or "off"), v(pm.book_result))
    DEFAULT_CHAT_FRAME:AddMessage(msg)
    local gm = self.container.giverModel
    DEFAULT_CHAT_FRAME:AddMessage(("ImmersiveQuest NPC model: id=%s pose=%s loaded=%s file=%s sleepAnim=%s sitAnim=%s"):format(
        v(PKG.NpcID() or gm.creature_id), v(gm.pose or "stand"), v(gm.is_loaded), v(gm.GetModelFileID and gm:GetModelFileID()),
        v(gm.HasAnimation and gm:HasAnimation(100)), v(gm.HasAnimation and gm:HasAnimation(97))))
    local b, s = gm.base, gm.size
    if b and s then
        local race = UnitRace and select(2, UnitRace("player"))
        DEFAULT_CHAT_FRAME:AddMessage(("ImmersiveQuest NPC size: id=%s file=%s normalScale=%s x=%s z=%s size=%s%% right=%s up=%s scale=%s you=%s"):format(
            v(gm.creature_id), v(gm.GetModelFileID and gm:GetModelFileID()), v(b.sf), v(b.x), v(b.z),
            v(s.pct), v(s.x), v(s.z), v(gm.GetModelScale and gm:GetModelScale()), PKG.Hidden(race) and "hidden" or v(race)))
    end
    return msg
end

-- /iq size: make the NPC you're talking to bigger or smaller, and move them (1.6.8).
local SIZE_HELP = "/iq size 130 (percent, 30 to 300), /iq size 130 20 -10 (also right and up), /iq size reset, /iq size reset all."

function ImmersiveQuest:SizeCommand(args)
    local function say(m, short)
        DEFAULT_CHAT_FRAME:AddMessage("ImmersiveQuest: " .. m)
        if short and self:IsShown() and UIErrorsFrame then
            UIErrorsFrame:AddMessage(short, 1, 0.82, 0) -- full screen covers the chat
        end
    end
    args = strtrim and strtrim((args or ""):lower()) or (args or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if type(IMMERSIONQUEST_CHAR_DB) ~= "table" then
        IMMERSIONQUEST_CHAR_DB = { ["SettingVer"] = 1 }
    end
    local db = IMMERSIONQUEST_CHAR_DB
    local gm = self.container.giverModel
    if args:match("^reset%s+all$") then
        db.NpcSize = nil
        gm:ApplySize()
        say("every NPC is back to normal size on this character.", "Every NPC: normal size")
        return
    end
    if not self:IsShown() then
        say("talk to an NPC first. " .. SIZE_HELP)
        return
    end
    local id = gm.creature_id
    if PKG.Hidden(id) or type(id) ~= "number" or id == 0 then
        say("there's no NPC here, or the game hides who it is, so a size can't be saved.", "No NPC to size here")
        return
    end
    local now = PKG.NpcSize(id)
    local pct, x, z = args:match("^(%d+%.?%d*)%%?%s+(%-?%d+%.?%d*)%s+(%-?%d+%.?%d*)$")
    pct = tonumber(pct or args:match("^(%d+%.?%d*)%%?$"))
    x, z = tonumber(x), tonumber(z)
    local far = PKG.SIZE_NUDGE
    local usual = PKG.DefaultSize(id)
    if args == "reset" then
        now = usual
    elseif pct and pct >= PKG.SIZE_MIN and pct <= PKG.SIZE_MAX and math.abs(x or 0) <= far and math.abs(z or 0) <= far then
        now = { pct = pct, x = x or now.x, z = z or now.z } -- without a place, the old one stays
    else
        say(("NPC %d is at %s%%, right %s, up %s, on this character. %s"):format(id, now.pct, now.x, now.z, SIZE_HELP),
            args ~= "" and "/iq size 30 to 300, or reset" or ("%s%%, right %s, up %s"):format(now.pct, now.x, now.z))
        return
    end
    if type(db.NpcSize) ~= "table" then
        db.NpcSize = {}
    end
    db.NpcSize[id] = (now.pct ~= usual.pct or now.x ~= 0 or now.z ~= 0) and now or nil
    gm:ApplySize()
    local text = ("%s%%, right %s, up %s"):format(now.pct, now.x, now.z)
    say(("NPC %d is now at %s, saved for this character."):format(id, text), text)
end

-- /iq pose sleep, wounded, sit, kneel, stand or auto: how the NPC you're talking to is shown,
-- remembered. /iq pose <right> <up> <turn>: nudge the current pose (0 0 0 resets it).
function ImmersiveQuest:PoseCommand(args)
    local function say(m)
        DEFAULT_CHAT_FRAME:AddMessage("ImmersiveQuest: " .. m)
    end
    args = (args or ""):lower()
    local gm = self.container.giverModel
    local id = PKG.NpcID()
    if not self:IsShown() or not id then
        say("talk to an NPC first, then /iq pose sleep, wounded, sit, kneel, stand or auto.")
        return
    end
    IMMERSIONQUEST_DB = IMMERSIONQUEST_DB or {}
    local x, z, f = args:match("^(%-?[%d%.]+)%s+(%-?[%d%.]+)%s*(%-?[%d%.]*)$")
    if x then
        if not gm.pose then
            say("this NPC is standing. Pick a pose first, like /iq pose sleep.")
            return
        end
        IMMERSIONQUEST_DB.PoseNudge = IMMERSIONQUEST_DB.PoseNudge or {}
        IMMERSIONQUEST_DB.PoseNudge[gm.pose] = { x = tonumber(x) or 0, z = tonumber(z) or 0, f = tonumber(f) or 0 }
        gm:SetPose(gm.pose, true)
        say(("%s moved: right %s, up %s, turned %s."):format(gm.pose, x, z, f ~= "" and f or "0"))
        return
    end
    IMMERSIONQUEST_DB.NpcPoses = IMMERSIONQUEST_DB.NpcPoses or {}
    if args == "auto" then
        IMMERSIONQUEST_DB.NpcPoses[id] = nil
    elseif args == "stand" or PKG.POSES[args] then
        IMMERSIONQUEST_DB.NpcPoses[id] = args
    end
    self:poseNpc()
    say(("NPC %d is shown as: %s. /iq pose sleep, wounded, sit, kneel, stand or auto."):format(id, gm.pose or "stand"))
end

function ImmersiveQuest:ToggleFullScreen()
    local want = not PKG.Settings.Get("FullScreen")
    if PKG.FullScreenSetting and PKG.FullScreenSetting.SetValue then
        PKG.FullScreenSetting:SetValue(want) -- fires settingChanged, which applies it
    else
        IMMERSIONQUEST_DB.FullScreen = want
        self:UiScaleChanged()
    end
end

function ImmersiveQuest:UiScaleChanged()
    self:walkStop()
    self:applyFullScreen()
    local pm = self.container.playerModel
    pm:SetupModel()
    self.container.giverModel:SetupModel()
    -- SetupModel clears the player. If the window is open, load the player back in
    -- on the next frame, once the new size has settled: same steps as a fresh open.
    -- Never hide the model here: 1.3.3/1.3.4 hid it and only showed it again if the
    -- window was still open a frame later, which could leave it hidden for good.
    if self:IsShown() and pm:IsShown() then
        C_Timer.After(0, function()
            if self:IsShown() and pm:IsShown() then
                pm:OnShow()
            end
        end)
    end
    if self:IsShown() then
        -- reload internal stuff
        self:showQuestFrame()
    end
    self.defer_ui_change = false
end

local function updateMap(self)
    self.mapId = C_Map.GetBestMapForUnit("player")
    if not self.mapId and self.update_map_attempt < 6 then
        self.update_map_attempt = self.update_map_attempt + 1
        C_Timer.After(0.5, function() updateMap(self) end)
    else
        self.update_map_attempt = 0
        self.update_map_mutex = false
    end
end

function ImmersiveQuest:UpdateMapId()
    if self.update_map_mutex then
        return
    end
    self.update_map_mutex = true
    updateMap(self)
end

local pat_sep = "[\\.|!|?|\n]%s+"
local pat_uwu = "^<[^>]*>"
local function splitQuest(inputstr)
    local breaks = {} -- the sentences that end a paragraph (the parchment keeps those)
    local t = {}
    local i = 1

    -- cleanup and normalize the quest text
    inputstr = inputstr:gsub("%|n", "\n") -- normalize escape sequence to LF
    inputstr = inputstr:gsub("[\r\n]+", "\n") -- normalize to LF and collapse multi-line gaps
    inputstr = inputstr:gsub(" +\n", "\n") -- a space before a line break would swallow it below
    inputstr = inputstr:gsub("^%s+", "") -- left trim whitespace
    inputstr = inputstr:gsub("%s+$", "") -- right trim whitespace
    inputstr = inputstr:gsub(" %s+", " ") -- collapse multi-space gaps to a single space
    inputstr = inputstr:gsub("%.%.%.", "…") -- normalize elipsis
    inputstr = inputstr:gsub("%-%-", "—") -- normalize emdash
    inputstr = inputstr:gsub("(%S)—(%S)", "%1 — %2") -- as above
    inputstr = inputstr:gsub(" Co%.", " Co;,;") -- change abbrev period into a pattern we fix back later
    inputstr = inputstr:gsub(" Mk%.", " Mk;,;")

    -- split a string by separators, clean up, and add uwu caps if needed
    local sepString = function(text, uwuflag)
        local sep_s, sep_e = text:find(pat_sep)
        local uwucap = uwuflag and "<" or ""
        local uwuend = uwuflag and ">" or ""
        if sep_s then
            t[i] = uwucap .. text:sub(1, sep_s):gsub("%s+$", ""):gsub(";,;", ".") .. uwuend
            if text:sub(sep_s, sep_e):find("\n", 1, true) then
                breaks[t[i]] = true
            end
            i = i + 1
            text = text:sub(sep_s + 1):gsub("^%s+", "")
        else
            t[i] = uwucap .. text:gsub("%s+$", ""):gsub(";,;", ".") .. uwuend
            i = i + 1
            text = ""
        end
        return text
    end

    -- check for uwus and recursively split those
    while inputstr ~= "" do
        local uwu_s, uwu_e = inputstr:find(pat_uwu)
        if uwu_s then
            local uwustr = inputstr:sub(uwu_s + 1, uwu_e - 1)
            while uwustr ~= "" do
                uwustr = sepString(uwustr, true)
            end
            inputstr = inputstr:sub(uwu_e + 1)
            if inputstr:find("^ *\n") and t[i - 1] then
                breaks[t[i - 1]] = true
            end
            inputstr = inputstr:gsub("^%s+", "")
        else
            inputstr = sepString(inputstr)
        end
    end

    t.breaks = breaks
    return t
end

function ImmersiveQuest:questTextCompleted()
    -- when this text's last page first came up (Space's half-second arm, 1.4.7)
    local endKey = tostring(self.questString) .. (self.questState or "")
    if self.endKey ~= endKey then
        self.endKey = endKey
        self.endAt = GetTime()
    end
    if self.questState == "GOSSIP" then
        self.container.acceptButton:Hide()
        if not self.container.choices:IsShown() then
            Dialogue.ShowList(self.container.choices, self.choices or {})
        end
        return
    end
    if self.rewardData and self.questState ~= "PROGRESS" then
        -- offers and turn-ins: our reward panel, with its own Accept/Complete button
        self.container.acceptButton:Hide()
        self.container.cancelButton:Hide()
        if not self.container.rewards:IsShown() then
            Rewards.Show(self.container.rewards, self.rewardData)
        end
        return
    end
    if not self.container.summary:IsShown() and not self.container.summary:IsEmpty() then
        UIFrameFadeIn(self.container.summary, 0.1, 0, 1)
    end
    if self.questState == "COMPLETE" then
        self.container.acceptButton:SetText(COMPLETE_QUEST)
        self.container.acceptButton:Show()
    elseif self.questState == "PROGRESS" then
        if self.quest_can_turnin then
            self.container.acceptButton:SetText(CONTINUE)
            self.container.acceptButton:Show()
        else
            local s = string.sub(self.questString[self.questStringInt], -1)
            if s == "?" then
                self.container.playerModel:SetAction("no")
            end
            self.container.acceptButton:Hide()
        end
    else
        self.container.acceptButton:SetText(ACCEPT)
        self.container.acceptButton:Show()
    end
end

-- The "click to continue" prompt under the text: shown while there's more to read,
-- and at the end of a quest you can turn in. Clicking it does the same as clicking
-- the text. (LUCRYN, Dec 4: in full screen nothing said you had to click.)
-- 1.4.3: smaller and dimmer, low under the text, fades in after a moment, and stops
-- showing for more text once you've turned enough pages to know how it works. The
-- turn-in one always shows (in full screen it's the only way to see you can).
local HINT_MORE = "Click or press Space to continue"
local HINT_TURNIN = "Click or press Space to turn in"
local HINT_ALPHA = 0.6
local HINT_DELAY = 1.2 -- seconds before it fades in
ImmersiveQuest.HINT_LEARNED = 8 -- pages turned, then the "continue" prompt stops

function ImmersiveQuest:makeHint()
    local c = self.container
    local h = CreateFrame("Button", nil, c)
    h:SetFrameLevel(10)
    h:SetSize(360, 20)
    h:SetPoint("BOTTOM", c, "BOTTOM", 0, 2)
    h:RegisterForClicks("LeftButtonUp")
    h.text = h:CreateFontString(nil, "OVERLAY", "ImmersiveQuestHintFont")
    h.text:SetPoint("CENTER")
    h.arrow = h:CreateFontString(nil, "OVERLAY", "ImmersiveQuestHintFont")
    h.arrow:SetPoint("LEFT", h.text, "RIGHT", 6, 0)
    h.arrow:SetText(">")
    h:SetScript("OnClick", function()
        self:advanceFromHint()
    end)
    h:SetScript("OnEnter", function(b) b:SetAlpha(1) end)
    h:SetScript("OnLeave", function(b) b:SetAlpha(HINT_ALPHA) end)
    h:Hide()
    c.hint = h

    -- full screen's skip: a fast-forward in the bottom right (the window has the red
    -- Skip to End under it)
    local k = CreateFrame("Button", nil, c)
    k:SetFrameLevel(10)
    k:SetSize(80, 24)
    k:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -40, 6)
    k:RegisterForClicks("LeftButtonUp")
    k.icon = k:CreateTexture(nil, "OVERLAY")
    k.icon:SetTexture("Interface/AddOns/ImmersiveQuest/textures/icons/ffwd.png")
    k.icon:SetSize(22, 22)
    k.icon:SetPoint("RIGHT")
    k.text = k:CreateFontString(nil, "OVERLAY", "ImmersiveQuestHintFont")
    k.text:SetPoint("RIGHT", k.icon, "LEFT", -4, 0)
    k.text:SetText("Skip")
    k:SetAlpha(0.75)
    k:SetScript("OnClick", function()
        self:skipToEnd()
    end)
    k:SetScript("OnEnter", function(b)
        self:skipEnter(b)
        if GameTooltip then
            GameTooltip:SetOwner(b, "ANCHOR_TOPLEFT")
            GameTooltip:SetText("Skip to the end")
            GameTooltip:Show()
        end
    end)
    k:SetScript("OnLeave", function(b)
        self:skipLeave(b)
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    k:Hide()
    c.skip = k
end

-- How many pages you've turned (saved), so the prompt knows when to stop.
function ImmersiveQuest:hintLearn()
    if type(IMMERSIONQUEST_DB) == "table" then
        IMMERSIONQUEST_DB.HintPages = (tonumber(IMMERSIONQUEST_DB.HintPages) or 0) + 1
    end
end

function ImmersiveQuest:hintLearned()
    local n = type(IMMERSIONQUEST_DB) == "table" and tonumber(IMMERSIONQUEST_DB.HintPages) or 0
    return n >= self.HINT_LEARNED
end

function ImmersiveQuest:updateHint()
    local h = self.container.hint
    if not h then
        return
    end
    local msg
    local more = false
    local count = self.questString and #self.questString or 0
    if self.questState == "COMPLETING" or self.questState == "NONE" then
        msg = nil
    elseif (self.questStringInt or 0) < count then
        more = true
        if not self:hintLearned() or Parchment.Active(self) then
            msg = HINT_MORE
        end
    elseif self.questState == "PROGRESS" and self.quest_can_turnin then
        msg = HINT_TURNIN
    end
    if self.container.skip then
        self.container.skip:SetShown(more and true or false)
    end
    if msg then
        h.text:SetText(msg)
        h:SetWidth((h.text:GetStringWidth() or 300) + 40)
        if not h:IsShown() then
            -- wait a moment, then fade in, so it doesn't fight the words as they land
            h:SetAlpha(0)
            h:Show()
            self.hintToken = (self.hintToken or 0) + 1
            local token = self.hintToken
            C_Timer.After(HINT_DELAY, function()
                if self.hintToken == token and h:IsShown() then
                    UIFrameFadeIn(h, 0.5, 0, HINT_ALPHA)
                end
            end)
        end
    else
        h:Hide()
    end
end

local TALK_WIDTH = 750
function ImmersiveQuest:setBalancedText(text)
    local max = self.talkWidth or TALK_WIDTH
    local t = self.container.dialog.text
    t:SetWidth(max)
    t:SetText(text)
    local needed = t:GetStringWidth()
    if needed > (2 * max) then
        local balanced = math.floor(needed / 3) + 50
        if balanced < max then
            t:SetWidth(balanced)
        end
    elseif needed > max then
        local balanced = math.floor(needed / 2) + 50
        if balanced < max then
            t:SetWidth(balanced)
        end
    end
end

function ImmersiveQuest:nextGossip(silent)
    self.questStringInt = self.questStringInt + 1
    local qStringInt = self.questStringInt
    local count = #self.questString

    if qStringInt <= count then
        if not Parchment.Page(self, qStringInt) then
            self:setBalancedText(self.questString[qStringInt])
        end
        self.container.giverModel:setQuestGiverAnimation(count, self.questString, qStringInt)
        if qStringInt ~= 1 and not silent then
            PlaySound(906)
        end
        if qStringInt == count then
            self:questTextCompleted()
        else
            self.container.acceptButton:SetText(SKIP_TO_END)
            self.container.acceptButton:Show()
        end
    else
        self.questStringInt = count
        self:questTextCompleted()
    end
    self:updateHint()
end

-- Put away what the end of the text showed.
function ImmersiveQuest:hideEnd()
    self.endKey = nil
    if self.questState == "GOSSIP" then
        Dialogue.HideList(self.container.choices)
    else
        self.container.summary:Hide()
        Rewards.Hide(self.container.rewards)
    end
end

-- Jump to page n (Spoken sync). Going back hides what the end of the text showed.
function ImmersiveQuest:gotoPage(n)
    if n < self.questStringInt then
        if self.questState == "GOSSIP" then
            Dialogue.HideList(self.container.choices)
        elseif self.questState ~= "PROGRESS" then
            self.container.summary:Hide()
            Rewards.Hide(self.container.rewards)
        end
    end
    self.questStringInt = n - 1
    self:nextGossip(true)
end

function ImmersiveQuest:prevGossip()
    if self.questStringInt == 1 then
        return
    end
    self.questStringInt = max(self.questStringInt - 1, 1)
    self.endKey = nil
    local qStringInt = self.questStringInt
    local count = #self.questString

    if qStringInt <= count then
        if not Parchment.Page(self, qStringInt) then
            self:setBalancedText(self.questString[qStringInt])
        end
        self.container.giverModel:setQuestGiverAnimation(count, self.questString, qStringInt)
        if qStringInt ~= 1 then
            PlaySound(906)
        end
        self.container.acceptButton:SetText(SKIP_TO_END)
        self.container.acceptButton:Show()
        if self.questState == "GOSSIP" then
            Dialogue.HideList(self.container.choices)
        elseif self.questState ~= "PROGRESS" then
            self.container.summary:Hide()
            Rewards.Hide(self.container.rewards)
        end
    else
        self:questTextCompleted()
    end
    self:updateHint()
end

function ImmersiveQuest:HideBlizzQuestFrame()
    -- cannot actually hide it as we are stealing its elements/events and need it
    -- to remain technically shown for the duration
    Dialogue.MuteBlizz(QuestFrame)
end

function ImmersiveQuest:HideBlizzGossipFrame()
    Dialogue.MuteBlizz(GossipFrame)
    -- its option buttons are made as it fills in, so catch those a frame later too
    C_Timer.After(0, function()
        if self.questState == "GOSSIP" then
            Dialogue.MuteBlizz(GossipFrame)
        end
    end)
end

function ImmersiveQuest:UnhideBlizzQuestFrame()
    Dialogue.UnmuteBlizz(QuestFrame)
    if GossipFrame then
        GossipFrame:SetAlpha(1.0)
    end
end

function ImmersiveQuest:titleText()
    if self.questState == "GOSSIP" then
        local name = UnitName("npc")
        if canaccessvalue and not canaccessvalue(name) then
            name = ""
        end
        return name or ""
    end
    return GetTitleText()
end

local default_map = "Misc/default"

-- A map value we can use: hidden values (Forever, in instances) count as missing.
local function okNum(v)
    if v == nil or PKG.Hidden(v) or type(v) ~= "number" then
        return nil
    end
    return v
end

local function findMapBackground(self)
    local map_id = okNum(self.mapId)
    if not map_id or map_id == 0 then
        map_id = okNum(C_Map.GetBestMapForUnit("player")) or 0
    end
    if map_id == 0 then
        Debug("map - no id")
        return nil
    end
    local map_bg
    for _ = 1, 20 do -- walk up to the parent maps
        local map = C_Map.GetMapInfo(map_id)
        if not map then
            break
        end
        local mtype, mid, parent = okNum(map.mapType), okNum(map.mapID), okNum(map.parentMapID)
        Debug("map - id:", mid, "| type:", mtype, "| parent:", parent)
        if mtype and (mtype == Enum.UIMapType.Dungeon or mtype == Enum.UIMapType.Orphan) then
            local instanceID = okNum((select(8, GetInstanceInfo())))
            Debug("map - instance id:", instanceID)
            map_bg = instanceID and instanceBGs[instanceID]
        end
        if not map_bg then
            map_bg = mid and mapBGs[mid]
            local name = map.name
            if not map_bg and type(name) == "string" and not PKG.Hidden(name) then
                map_bg = PKG.MAP_NAME_BGS[name]
            end
            map_bg = map_bg or (parent and mapBGs[parent])
        end
        if map_bg or not parent or parent == 0 then
            break
        end
        map_id = parent
    end
    return map_bg
end

-- The scene's background. An instance (or place) we have no picture for uses the
-- last zone's picture, else the default one; never black (1.4.5: the default file was
-- missing, so unknown places like the Hall of Thanes showed a black scene).
local function getMapBackground(self)
    local ok, bg = PKG.Try("picking the background", findMapBackground, self)
    if ok and bg then
        self.lastMapBG = bg
        return bg
    end
    return self.lastMapBG or default_map
end

function ImmersiveQuest:showQuestFrame()
    local map_bg = getMapBackground(self)
    self.container.mapBG:SetTexture("Interface/AddOns/ImmersiveQuest/textures/backgrounds/" .. map_bg .. ".jpg")
    self.mapBGName = map_bg

    self.container.floaty.title:SetText(self:titleText())

    local unit = PKG.NpcUnit()
    local npc_name, _ = UnitName(unit)
    if PKG.Hidden(npc_name) then
        -- in some situations we cannot read this secret value, everything that
        -- checks this should have functional (though sometimes ugly) fallbacks
        npc_name = "Secret Value"
    end
    -- a hidden yes/no can't be tested either (1.4.5): treat it as no
    local is_self = UnitIsUnit(unit, "player")
    if PKG.Hidden(is_self) then
        is_self = false
    end
    local is_dead = UnitIsDead(unit)
    if PKG.Hidden(is_dead) then
        is_dead = false
    end

    local PC_kit = self.recent_player_choice and PlayerChoiceFrame and PlayerChoiceFrame.uiTextureKit
    Debug("quest giver - name:", npc_name, "| self:", is_self, "| dead:", is_dead, "| PC_kit:", PC_kit)

    self:Show()

    -- the models: if anything about the NPC is hidden and errors, the scene still
    -- shows (background, text, player), just without the NPC, and chat says why (1.6.5)
    self.reading = false
    local ok, err = pcall(self.setupModels, self, unit, npc_name, is_self, is_dead, PC_kit)
    if not ok then
        PKG.Report("showing the NPC (the window opened without them)", err)
        self.container.giverModel:ClearModel()
        self:startReading()
    end
    if not self.reading then
        Parchment.Close(self)
    end
end

-- No NPC: your character reads, and the text goes on the parchment (core/Parchment.lua).
function ImmersiveQuest:startReading()
    self.reading = true
    self.container.playerModel:SetAction("read")
end

function ImmersiveQuest:poseNpc()
    local gm = self.container.giverModel
    if gm.SetPose then
        gm:SetPose(PKG.NpcPose(PKG.NpcID(), table.concat(self.questString or {}, " ")))
    end
end

function ImmersiveQuest:setupModels(unit, npc_name, is_self, is_dead, PC_kit)
    local pm = self.container.playerModel
    local gm = self.container.giverModel
    self.walkable = false
    if PKG.FF.PlayerChoice and is_self and PC_kit then
        -- a recent player choice popup was made, use the relevant kit/board
        gm:SetBoardUnit(PC_kit, self.mapId)
    elseif is_self then
        -- typical for auto-accepted quests, story pushes, etc.; have the player read a scroll
        self:startReading()
    elseif is_dead and not self.shared then
        -- quest giver is a dead NPC; have the player kneel
        pm:SetAction("kneel")
    else
        -- attempt to set the questnpc unit, check for success
        local did_set_unit
        if self.shared then
            -- 1.6.10 (LUCRYN): whoever shares it stands there and gives it. The quest's stage
            -- directions are about its NPC, not them. Too far off to draw: the parchment.
            if gm.SetPose then
                gm:SetPose(nil)
            end
            local seen = not UnitIsVisible or UnitIsVisible(unit)
            did_set_unit = (PKG.Hidden(seen) or seen) and gm:SetQuestUnit() or false
        else
            self:poseNpc()
            did_set_unit = gm:SetQuestUnit()
        end
        Debug("attempted set unit:", did_set_unit)
        self.walkable = did_set_unit and true or false
        if did_set_unit and PKG.Settings.Get("IdleGestures") ~= false then
            -- 1.4.13: you nod now and then while you read, like the NPC gestures
            pm:StartFidget({ "Yes" })
        end
        if not did_set_unit then
            -- could not set the model automatically, try to figure out some common cases
            -- (TODO: some of these use English localized names, which only works for English clients)
            if npc_name == "Warchief's Command Board" then
                gm:SetBoardUnit("horde")
            elseif npc_name == "Hero's Call Board" then
                gm:SetBoardUnit("alliance")
            elseif object_types[npc_name] then
                gm:SetModelUnit(object_types[npc_name])
            else
                -- if we can't figure out a better option, have the player read a scroll
                self:startReading()
            end
        end
    end
end

function ImmersiveQuest:clearDialog()
    if (self.questString) then
        wipe(self.questString)
        wipe(self.questReqText)
    else
        self.questString = {}
        self.questReqText = {}
    end
    self.questStringInt = 0
end

function ImmersiveQuest:clearQuestReq()
    self.questState = "NONE"
    self.shared = false
    self.was_showing = false
    self.quest_id = nil
    self.quest_idx = nil
    self.quest_can_turnin = false
    self.update_map_attempt = 0
    self.update_map_mutex = false
    self:clearDialog()
    self.container.summary:ClearInfo()
    self.container.summary:Hide()
    self.container.acceptButton:SetText(CONTINUE)
    self.container.acceptButton:Hide()
    self.container.cancelButton:SetText(CANCEL)
    self.container.cancelButton:Hide()
    self.choices = nil
    self.source = nil
    Dialogue.HideList(self.container.choices)
    self.rewardData = nil
    Rewards.Clear(self.container.rewards)
    if self.container.hint then
        self.container.hint:Hide()
        self.container.skip:Hide()
    end
end

-- Stuck window guard (1.4.12, LUCRYN: the quest screen stayed up after walking away).
-- The game normally tells us when a talk ends (GOSSIP_CLOSED, QUEST_FINISHED), but a
-- few cases slip past that, so while the window is up it also checks every half second:
--   * the talk is over (Blizzard's frames, which stay "shown" under ours while a talk is
--     live, have both closed),
--   * you walked off (more than GUARD_RANGE yards from where the window opened, or from
--     the NPC when the game tells us where it is). Not for a quest a player shares with you
--     (1.6.10): everyone keeps moving, and closing it told them you said no,
--   * you died during the talk (a ghost at a Spirit Healer already was: 1.6.7), or a turn-in has waited GUARD_STUCK seconds without a turn-in page.
-- Closing hands Blizzard's frames back and, if the talk is still open, closes it.
local GUARD_EVERY = 0.5
local GUARD_GRACE = 1.5 -- seconds after opening before the checks count
local GUARD_RANGE = 12 -- yards walked from where the window opened
local GUARD_NPC_RANGE = 25 -- yards from the NPC, when its position is known
local GUARD_STUCK = 8 -- seconds a turn-in may take

local function unitPos(unit)
    if not UnitPosition then
        return nil
    end
    local ok, y, x = pcall(UnitPosition, unit)
    if not ok or PKG.Hidden(y) or PKG.Hidden(x) or type(y) ~= "number" or type(x) ~= "number" then
        return nil
    end
    return y, x
end

-- false only when we can tell the talk is over; unknown counts as alive.
function ImmersiveQuest:interactionAlive()
    if not (QuestFrame or GossipFrame) then
        return true
    end
    local q = QuestFrame and QuestFrame.IsShown and QuestFrame:IsShown()
    local g = GossipFrame and GossipFrame.IsShown and GossipFrame:IsShown()
    return (q or g) and true or false
end

-- Close the window for good. noApi: the talk is already over, don't ask the game to
-- close it again.
function ImmersiveQuest:forceClose(why, noApi)
    Debug("force close -", why)
    self:cancelClose()
    if not noApi then
        PKG.Try("ending the talk", function()
            if self.questState == "GOSSIP" and self.source == "GOSSIP" then
                if C_GossipInfo and C_GossipInfo.CloseGossip then
                    C_GossipInfo.CloseGossip()
                elseif CloseGossip then
                    CloseGossip()
                end
            else
                CloseQuest()
            end
        end)
    end
    self:HandOff(why)
end

local function playerDead()
    return UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") and true or false
end

function ImmersiveQuest:guardTick(token)
    if self.guardToken ~= token or not self:IsShown() then
        return -- hidden, or a newer chain took over (OnShow starts a fresh one)
    end
    local pm = self.container and self.container.playerModel
    if pm and pm.Reassert then
        PKG.Try("checking your character's size", pm.Reassert, pm)
    end
    local gm = self.container and self.container.giverModel
    if gm and gm.Reassert then
        PKG.Try("checking the NPC's size", gm.Reassert, gm)
    end
    if PKG.Settings.Get("LockFrame") and self:placeDrifted() then
        self:applyPlace() -- something else changed our size or place: put it back
    end
    local now = GetTime()
    local why, noApi
    local dead = playerDead()
    if not dead then
        self.openDead = false -- back to life: dying from here on counts again
    end
    if dead and not self.openDead then
        why = "dead"
    elseif self.questState == "COMPLETING" and now - (self.completingAt or now) > GUARD_STUCK then
        why, noApi = "turn-in never finished", true
    elseif now - (self.guardOpenedAt or now) >= GUARD_GRACE then
        if self:interactionAlive() then
            self.aliveSeen = true
            self.deadTicks = 0
        elseif self.aliveSeen then
            -- it was live, now it isn't: two checks in a row, so one odd frame can't close us
            self.deadTicks = (self.deadTicks or 0) + 1
            if self.deadTicks >= 2 then
                why, noApi = "talk ended", true
            end
        end
        if not why and self.openY and not self.shared then
            local y, x = unitPos("player")
            if y and (y - self.openY) ^ 2 + (x - self.openX) ^ 2 > GUARD_RANGE ^ 2 then
                why = "walked away"
            else
                local ny, nx = unitPos("npc")
                if y and ny and (y - ny) ^ 2 + (x - nx) ^ 2 > GUARD_NPC_RANGE ^ 2 then
                    why = "walked away"
                end
            end
        end
    end
    if why then
        self:forceClose(why, noApi)
        return
    end
    C_Timer.After(GUARD_EVERY, function() self:guardTick(token) end)
end

function ImmersiveQuest:guardStart(fresh)
    self.guardToken = (self.guardToken or 0) + 1
    local token = self.guardToken
    if fresh or not self.guardOpenedAt then
        self.guardOpenedAt = GetTime()
        self.openDead = playerDead() -- a ghost can talk to a Spirit Healer
        self.aliveSeen = false
        self.deadTicks = 0
        self.openY, self.openX = unitPos("player")
    end
    C_Timer.After(GUARD_EVERY, function() self:guardTick(token) end)
end

function ImmersiveQuest:OnShow()
    if _G.ImmersiveQuestDebugFrame then
        _G.ImmersiveQuestDebugFrame:Show()
    end
    -- the player model must never stay hidden (1.3.4 could leave it so)
    local pm = self.container.playerModel
    if not pm:IsShown() then
        pm:Show()
    end
    self:EnableKeyboard(true)
    self:SetScript("OnKeyDown", self.OnKeyDown)
    self:SetScript("OnKeyUp", self.OnKeyUp)
    self:seedHeldKeys()
    self:guardStart(not self.was_showing)
    if self.was_showing then
        -- this was just a temporary hide from the load/cinematic handler, don't setup
        return
    end
    self.container.FadeIn:Play()
    PKG.Try("moving Spoken's buttons", PKG.SpokenDockHook)
    PKG.Try("moving Spoken's buttons", PKG.SpokenDock)
    self:applyPlace()
    self:refreshLock()
    self:chromeStart()
    -- 1.4.13: the whole window eases in instead of popping on (no fade out, so a forced
    -- close is never slowed)
    if PKG.Settings.Get("FadeIn") ~= false and UIFrameFadeIn then
        PKG.Try("fading the window in", UIFrameFadeIn, self, 0.25, 0, 1)
    end
end

function ImmersiveQuest:OnHide()
    self:walkStop()
    self:unlock()
    self:moneyHide()
    self.guardToken = (self.guardToken or 0) + 1
    if _G.ImmersiveQuestDebugFrame then
        _G.ImmersiveQuestDebugFrame:Hide()
    end
    self:EnableKeyboard(false)
    self:SetScript("OnKeyDown", nil)
    self:SetScript("OnKeyUp", nil)
    if self.was_showing then
        -- this is just a temporary hide from the load/cinematic handler, don't clean up
        return
    end
    self.container.summary:ReleaseRewards()
    Parchment.Close(self)
    self:chromeStop()
    self:UnhideBlizzQuestFrame()
end

local function getQuestIndex(quest_id)
    if C_QuestLog.GetLogIndexForQuestID then
        return C_QuestLog.GetLogIndexForQuestID(quest_id)
    else
        return GetQuestLogIndexByID(quest_id)
    end
end

-- Walk in (1.4.6, LUCRYN asked; our own code, GW2 UI does something like it but has
-- no license): when the window opens on a real NPC, the player walks in from the
-- left and the NPC from the right, then they turn to face each other and go idle.
-- Since 1.4.28 only the player walks; the NPC waits on its spot.
-- The walk animation only plays if the model has it; otherwise they slide in.
-- Not for boards, objects, no-NPC quests or in combat. Setting "Walk in".
local WALK_TIME = 1.0 -- seconds moving
local TURN_TIME = 0.3 -- seconds turning to face each other
local WALK_DIST = 240 -- container units each model starts off its spot
local WALK_FACING = 1.4 -- radians, turned toward the walk (rest is about 0.5)

local function walkHas(m)
    return m.HasAnimation ~= nil and m:HasAnimation(PKG.EMOTES.Walk) and true or false
end

-- 1.4.29 (LUCRYN: the walk started outside the window and drew over its edge). The model's
-- frame stays put; the character slides inside it (its view translation), so the walk
-- comes in from the window's own edge and never draws outside the window.
local function placeModel(m, off)
    m.walk_off = off
    local w = m.want
    if w and m.SetViewTranslation then
        m:SetViewTranslation(w.x + off, w.z)
    end
end

-- Called by the models when they load or finish an animation mid-walk.
function PKG.WalkPose(m)
    if not m.walking or not m.is_loaded then
        return
    end
    m:SetFacing(m.walk_dir * WALK_FACING)
    if m.walk_off then
        placeModel(m, m.walk_off) -- it just loaded at its resting spot: back to where the walk is
    end
    if walkHas(m) then
        m:SetAnimation(PKG.EMOTES.Walk)
    end
end

function ImmersiveQuest:walkIn()
    local c = self.container
    self:walkStop()
    if not PKG.Settings.Get("WalkIn") or not self.walkable or InCombatLockdown() then
        return false
    end
    -- 1.4.28 (LUCRYN): only your character walks up; the NPC is already standing there
    local models = { { c.playerModel, 1 } }
    self.walkModels = {}
    for _, e in ipairs(models) do
        local m, dir = e[1], e[2]
        m.walking = true
        m.walk_dir = dir
        placeModel(m, -dir * WALK_DIST)
        PKG.WalkPose(m)
        self.walkModels[#self.walkModels + 1] = m
    end
    if not self.walkFrame then
        self.walkFrame = CreateFrame("Frame", nil, self)
    end
    self.walkT = 0
    self.walkFrame:SetScript("OnUpdate", function(_, elapsed)
        self:walkStep(elapsed)
    end)
    return true
end

function ImmersiveQuest:walkStep(elapsed)
    self.walkT = self.walkT + (elapsed or 0)
    local t = self.walkT
    for _, m in ipairs(self.walkModels or {}) do
        if t < WALK_TIME then
            local e = t / WALK_TIME
            e = 1 - (1 - e) * (1 - e) -- ease out: slows as they arrive
            placeModel(m, -m.walk_dir * WALK_DIST * (1 - e))
        else
            if m.walking then
                -- arrived: stand still, then turn to face each other
                m.walking = false
                placeModel(m, 0)
                if m.is_loaded then
                    if m.WalkDone then
                        m:WalkDone()
                    else
                        m:SetAnimation(PKG.EMOTES.Idle)
                    end
                end
            end
            if m.is_loaded and m.rest_facing then
                local k = math.min(1, (t - WALK_TIME) / TURN_TIME)
                local from = m.walk_dir * WALK_FACING
                m:SetFacing(from + (m.rest_facing - from) * k)
            end
        end
    end
    if t >= WALK_TIME + TURN_TIME then
        self:walkStop()
    end
end

-- End a walk now: everyone on their spot, facing each other.
function ImmersiveQuest:walkStop()
    if self.walkFrame then
        self.walkFrame:SetScript("OnUpdate", nil)
    end
    for _, m in ipairs(self.walkModels or {}) do
        local was = m.walking
        m.walking = false
        placeModel(m, 0)
        m.walk_off = nil
        if m.is_loaded and m.rest_facing then
            m:SetFacing(m.rest_facing)
        end
        if was and m.is_loaded then
            if m.WalkDone then
                m:WalkDone()
            else
                m:SetAnimation(PKG.EMOTES.Idle)
            end
        end
    end
    self.walkModels = nil
end

local function deferShow(self)
    SpokenSync.Reset(self)
    if self.in_cine or self.in_load then
        -- defer actually opening this frame until after load/cinematic finishes
        self.needs_showing = true
    else
        self.needs_showing = false
        local ok, err = pcall(function()
            local fresh = not self:IsShown()
            if fresh then
                self:showQuestFrame()
                self:walkIn()
            else
                self.container.floaty.title:SetText(self:titleText())
                if self.walkable then
                    self:poseNpc() -- the next text may say how the NPC is posed
                end
            end
            Parchment.Begin(self)
            self:nextGossip()
        end)
        if not ok then
            self:openFailed(err)
        end
    end
end

-- Something went wrong opening the window (1.4.5): close ours cleanly, give the keys
-- and Blizzard's frames back, and say so, with the error itself (1.6.5).
function ImmersiveQuest:openFailed(err)
    if not InCombatLockdown() then
        self:SetPropagateKeyboardInput(true)
    end
    self:HandOff("error")
    print("|cffe8be5cImmersiveQuest:|r couldn't open this one, so it's in the normal quest window.")
    PKG.Report("opening the window", err)
end

-- Give the NPC back to Blizzard's own frame: in combat, or when Forever hides
-- the text. Our window closes; the talk itself stays open in Blizzard's frame.
function ImmersiveQuest:HandOff(why)
    Debug("hand off -", why)
    self:cancelClose()
    self:unlock()
    self:moneyHide()
    self.questState = nil
    self.choices = nil
    Dialogue.HideList(self.container.choices)
    self.was_showing = nil
    if self:IsShown() then
        self:Hide() -- OnHide gives Blizzard's frames back
    else
        self:UnhideBlizzQuestFrame()
    end
end

-- True if we may take this dialog over. In combat, or when any of the values
-- is hidden, hands it to Blizzard instead and returns false.
function ImmersiveQuest:mayTakeOver(...)
    if InCombatLockdown() then
        self:HandOff("combat")
        return false
    end
    for k = 1, select("#", ...) do
        if PKG.Hidden((select(k, ...))) then
            self:HandOff("hidden value")
            return false
        end
    end
    return true
end

function ImmersiveQuest:evQuestProgress()
    if not self:mayTakeOver(GetProgressText(), GetTitleText()) then
        return
    end
    self:cancelClose()
    self:HideBlizzQuestFrame()
    self:clearQuestReq()

    self.questState = "PROGRESS"
    self.quest_id = GetQuestID()
    self.quest_idx = getQuestIndex(self.quest_id)
    self.quest_can_turnin = IsQuestCompletable()
    Debug("progress - questID:", self.quest_id, "| index:", self.quest_idx)
    if self.quest_idx then
        local _, objective_text = GetQuestLogQuestText(self.quest_idx)
        self.container.summary:SetObjectiveText(objective_text)
    end
    self.container.summary:UpdateInfo(self.quest_id, self.quest_idx, self.questState)
    self.questString = splitQuest(GetProgressText())
    self.container.cancelButton:SetShown(not QuestFrame.autoQuest)
    self.container.cancelButton:SetText(CANCEL)

    UIFrameFadeIn(self.container.summary, 0.1, 0, 1)
    deferShow(self)
end

function ImmersiveQuest:evQuestDetail(questStartItemID)
    if not QuestFrame:IsShown() then
        return
    end
    if not self:mayTakeOver(GetQuestText(), GetObjectiveText(), GetTitleText()) then
        return
    end
    self:cancelClose()
    if self.questState ~= "COMPLETING" then
        self:HideBlizzQuestFrame()
        self:clearQuestReq()
        self.questState = "OFFER"
        self.container.cancelButton:SetText(DECLINE)
    else
        self.questStringInt = 0
        self.container.cancelButton:SetText(CANCEL)
    end
    self.shared = PKG.IsShared()
    self.container.cancelButton:SetShown(not QuestFrame.autoQuest)
    self.quest_id = GetQuestID()
    self.quest_idx = getQuestIndex(self.quest_id)
    Debug("detail - questID:", self.quest_id, "| index:", self.quest_idx, "| auto:", QuestFrame.autoQuest)
    -- objectives and rewards go in our reward panel (not Blizzard's borrowed one)
    Rewards.Clear(self.container.rewards)
    self.rewardData = Rewards.Gather("OFFER")
    self.questString = splitQuest(GetQuestText())
    deferShow(self)
end

function ImmersiveQuest:evQuestComplete()
    if not self:mayTakeOver(GetRewardText(), GetTitleText()) then
        return
    end
    self:cancelClose()
    if (self.questState ~= "COMPLETING") then
        self:HideBlizzQuestFrame()
        self:clearQuestReq()
    else
        self.questStringInt = 0
    end
    self.container.cancelButton:SetText(CANCEL)
    self.container.cancelButton:SetShown(not QuestFrame.autoQuest)
    self.questState = "COMPLETE"
    self.rewardPage = (self.rewardPage or 0) + 1
    self.quest_id = GetQuestID()
    self.quest_idx = getQuestIndex(self.quest_id)
    Debug("complete - questID:", self.quest_id, "| index:", self.quest_idx, "| auto:", QuestFrame.autoQuest)
    self.container.summary:ClearInfo()
    Rewards.Clear(self.container.rewards)
    self.rewardData = Rewards.Gather("COMPLETE")
    self.questString = splitQuest(GetRewardText())
    local qText = self.questReqText
    if (#qText > 0) then
        for i = #qText, 1, -1 do
            tinsert(self.questString, 1, qText[i])
        end
    end
    deferShow(self)
end

-- Closing waits a moment: when one dialog hands over to the next (gossip to a
-- quest, a quest back to gossip), the next one's event cancels this and the
-- window stays up instead of blinking.
function ImmersiveQuest:cancelClose()
    self.closeToken = (self.closeToken or 0) + 1
end

function ImmersiveQuest:requestClose(delay, evenCompleting)
    self:cancelClose()
    local token = self.closeToken
    C_Timer.After(delay or 0.15, function()
        if self.closeToken == token and (evenCompleting or self.questState ~= "COMPLETING") then
            self:clearQuestReq()
            self:Hide()
        end
    end)
end

function ImmersiveQuest:evQuestFinished()
    if self.questState ~= "COMPLETING" then
        self:requestClose()
    else
        -- we expect QUEST_COMPLETE (the turn-in page) to follow shortly. If it never
        -- does (you walked off, the quest closed) the window used to stay up for good
        -- (1.4.12): QUEST_COMPLETE cancels this, otherwise it closes.
        self:requestClose(1.5, true)
    end
end

-- An NPC greets us: GOSSIP_SHOW, or QUEST_GREETING for quest-only NPCs.
function ImmersiveQuest:evGossipShow(source)
    if not PKG.Settings.Get("TalkWindow") then
        return
    end
    if source == "GREETING" and not QuestFrame:IsShown() then
        return
    end
    if not self:mayTakeOver() then
        return
    end
    -- read everything first: if Forever hides any of it, Blizzard's frame keeps this NPC
    local text, choices, hidden = Dialogue.Gather(source)
    if hidden then
        self:HandOff("hidden value")
        return
    end
    self:cancelClose()
    if source == "GREETING" then
        self:HideBlizzQuestFrame()
    else
        self:HideBlizzGossipFrame()
    end
    self:clearQuestReq()
    self.questState = "GOSSIP"
    self.source = source
    self.choices = choices
    self.questString = splitQuest(text or "")
    if #self.questString == 0 then
        self.questString = { "" }
    end
    Debug("gossip -", source, "| lines:", #self.questString, "| choices:", #self.choices)
    deferShow(self)
end

function ImmersiveQuest:evGossipClosed()
    if self.questState == "GOSSIP" then
        self:requestClose()
    end
end

function ImmersiveQuest:PickChoice(i)
    if self.questState ~= "GOSSIP" or not self.choices or not self.container.choices:IsShown() then
        return false
    end
    local c = self.choices[i]
    if not c then
        return false
    end
    -- 1.6.6: one quest pick at a time, until the game answers. Goodbye always works.
    if self.lockKind and c.kind ~= "goodbye" then
        return false
    end
    PlaySound(SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_SELECT or 875)
    if c.kind == "active" or c.kind == "available" then
        self:lock("pick")
        self:noteAction("the quest (" .. c.kind .. ")", { quest = c.questID, name = c.title })
    end
    return Dialogue.Pick(self.source, c)
end

-- 1.6.6: after a quest pick or Complete, more presses do nothing until the game answers
-- (the next quest or gossip page), the window closes, or LOCK_TIME passes.
local LOCK_TIME = 2

function ImmersiveQuest:lock(kind)
    self.lockToken = (self.lockToken or 0) + 1
    self.lockKind = kind
    local token = self.lockToken
    C_Timer.After(LOCK_TIME, function()
        if self.lockToken == token and self.lockKind then
            self:unlock()
            self:refreshRewards() -- updates waited while we did
        end
    end)
end

function ImmersiveQuest:unlock()
    self.lockToken = (self.lockToken or 0) + 1
    self.lockKind = nil
end

-- What we're about to do, for the error log in core/debug.lua.
function ImmersiveQuest:actionInfo(pressed, more)
    local d = self.rewardData
    local info = {
        pressed = pressed,
        state = self.questState,
        quest = self.quest_id,
        npc = UnitName(PKG.NpcUnit()),
        saved = d and #d.choices or nil,
    }
    if self.questState ~= "GOSSIP" then
        info.name = GetTitleText()
    end
    for k, v in pairs(more or {}) do
        info[k] = v
    end
    return info
end

function ImmersiveQuest:noteAction(pressed, more)
    PKG.QuestAction(self:actionInfo(pressed, more))
end

-- Read the rewards again (1.6.6: Blizzard's window does this too). Never moves the page.
function ImmersiveQuest:refreshRewards()
    local old = self.rewardData
    if not old or self.lockKind == "complete" or (self.questState ~= "OFFER" and self.questState ~= "COMPLETE") then
        return false
    end
    local new = Rewards.Gather(self.questState)
    if (new.unknown and not old.unknown) or Rewards.Signature(new) == Rewards.Signature(old) then
        return false
    end
    self.rewardData = new
    if Rewards.Update(self.container.rewards, new) then
        self:moneyHide()
    end
    return true
end

-- The game got more item info. It comes in bursts, so once per frame is enough.
function ImmersiveQuest:evQuestItemUpdate()
    if self.refreshPending or not self.rewardData
        or (self.questState ~= "OFFER" and self.questState ~= "COMPLETE") then
        return
    end
    self.refreshPending = true
    local data = self.rewardData
    C_Timer.After(0, function()
        self.refreshPending = nil
        if self.rewardData == data then -- still the same page
            self:refreshRewards()
        end
    end)
end

local function acceptQuest(self)
    if (QuestFlagsPVP()) then
        QuestFrame.dialog = StaticPopup_Show("CONFIRM_ACCEPT_PVP_QUEST")
    else
        if (QuestFrame.autoQuest) then
            AcknowledgeAutoAcceptQuest()
        else
            AcceptQuest()
            CloseQuest()
        end
    end
    if self:IsShown() then
        self:Hide()
    end
end

local function turnInQuest(self)
    self:noteAction("Continue")
    self.questState = "COMPLETING"
    self.completingAt = GetTime()
    self:clearDialog()
    self.container.summary:ClearInfo()
    self.container.summary:Hide()
    self.rewardData = nil
    Rewards.Clear(self.container.rewards)
    self.container.hint:Hide()
    self.container.skip:Hide()
    self.container.acceptButton:Hide()
    self.container.cancelButton:Hide()
    self.container.playerModel:SetAction("yes")
    PKG.Ours("handing in the quest", CompleteQuest)
end

local function redText(text)
    if UIErrorsFrame then
        UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1)
    end
    PlaySound(SOUNDKIT and SOUNDKIT.IG_QUEST_LOG_ABANDON_QUEST or 846)
end

local function say(text)
    print("|cffe8be5cImmersiveQuest:|r " .. text)
end

-- The page says there's nothing to pick, the quest log says there is. Handing it in now
-- would send "no reward". Ask to talk again; if that page has none either, it's Blizzard's
-- window's turn, so the quest can never get stuck on us.
local function rewardsMissing(self, logCount)
    self.missing = self.missing or {}
    local id = self.quest_id
    PKG.QuestNote(self:actionInfo("Complete"), "nothing sent: no rewards on the page, " .. logCount .. " in the quest log")
    if self.missing[id] and self.missing[id] ~= self.rewardPage then
        self.missing[id] = nil
        self:HandOff("rewards missing")
        say("the rewards still haven't loaded, so this one is in the normal quest window.")
        return
    end
    if not self.missing[id] then
        say("the rewards haven't loaded yet, so nothing was handed in. Talk to the NPC again.")
    end
    self.missing[id] = self.rewardPage
    redText("The rewards haven't loaded. Talk to the NPC again.")
end

-- 1.6.6: look at the game again before handing in, never trust only what we saved when the
-- page opened. Returns the choice to send, or nil when nothing may be sent on this press.
local function checkedChoice(self)
    local panel = self.container.rewards
    local d = panel.data
    if not d then
        return nil
    end
    local live = Rewards.LiveCount()
    if live and (d.unknown or live ~= #d.choices) then
        PKG.QuestNote(self:actionInfo("Complete"), "nothing sent: the rewards changed, showing them again")
        self:refreshRewards()
        return nil
    end
    if not live and d.unknown then
        self:HandOff("hidden value") -- we never knew if there's a pick to make
        return nil
    end
    local choice = Rewards.Choice(panel)
    if not choice then
        -- more than one reward and none picked yet
        redText(ERR_QUEST_MUST_CHOOSE or "You must choose a reward.")
        return nil
    end
    if choice > 0 and not Rewards.StillThere(d, choice) then
        self:refreshRewards()
        return nil
    end
    if #d.choices == 0 then
        local logCount = Rewards.LogCount(self.quest_id)
        if logCount and logCount > 0 then
            rewardsMissing(self, logCount)
            return nil
        end
    end
    return choice
end

-- What handing in costs: a number, or nil when the game won't say.
local function questCost()
    if type(GetQuestMoneyToGet) ~= "function" then
        return 0
    end
    local ok, cost = PKG.Try("reading what the quest costs", GetQuestMoneyToGet)
    if not ok or PKG.Hidden(cost) then
        return nil
    end
    return type(cost) == "number" and cost or 0
end

-- No CloseQuest() after this (1.6.6): Blizzard's button doesn't either. The window closes
-- when the game says QUEST_FINISHED; if it refuses, the page is still here to try again.
local function sendReward(self, choice)
    self:lock("complete")
    self:noteAction("Complete", { sent = choice })
    PKG.Ours("handing in the quest", GetQuestReward, choice)
end

-- A hand-in that costs money asks first, like Blizzard's window. Our own popup: Blizzard's
-- (CONFIRM_COMPLETE_EXPENSIVE_QUEST) would send its own window's reward pick, not ours.
local MONEY = "IMMERSIVEQUEST_COMPLETE_COSTS"

function ImmersiveQuest:moneyUp()
    local p = self.money
    return p and p.which == MONEY and p:IsShown() and true or false
end

function ImmersiveQuest:moneyHide()
    if self:moneyUp() then
        PKG.Try("closing the money question", StaticPopup_Hide, MONEY)
    end
    self.money = nil
end

function ImmersiveQuest:moneyAccepted(data)
    self.money = nil
    local now = GetQuestID()
    if not self:IsShown() or self.questState ~= "COMPLETE" or self.lockKind or self.quest_id ~= data.quest
        or (not PKG.Hidden(now) and now ~= data.quest) then
        return
    end
    -- anything different from what you were asked about: nothing is sent, press Complete again
    if checkedChoice(self) == data.choice and questCost() == data.cost then
        sendReward(self, data.choice)
    end
end

function ImmersiveQuest:moneyAsk(choice, cost)
    local shown = false
    if type(StaticPopupDialogs) == "table" then
        if not StaticPopupDialogs[MONEY] then
            local q = CONFIRM_COMPLETE_EXPENSIVE_QUEST
            if type(q) ~= "string" then
                q = "Handing in this quest costs money. Go ahead?"
            end
            StaticPopupDialogs[MONEY] = {
                text = q:gsub("%%", "%%%%") .. "\n\n%s",
                button1 = COMPLETE_QUEST or "Complete Quest",
                button2 = CANCEL or "Cancel",
                OnAccept = function(_, data) self:moneyAccepted(data) end,
                timeout = 0,
                hideOnEscape = 1,
            }
        end
        local text = cost and Rewards.MoneyText(cost) or "The game doesn't say how much."
        local ok, popup = PKG.Try("asking about the cost", StaticPopup_Show, MONEY, text, nil,
            { quest = self.quest_id, choice = choice, cost = cost })
        self.money = ok and popup or nil
        shown = self:moneyUp()
    end
    if not shown then
        self:HandOff("no money question")
        say("couldn't ask about what this costs, so it's in the normal quest window.")
    end
end

local function completeQuest(self)
    if self.lockKind or self:moneyUp() then
        return
    end
    local choice = checkedChoice(self)
    if not choice then
        return
    end
    local cost = questCost()
    if cost and cost <= 0 then
        sendReward(self, choice)
    else
        self:moneyAsk(choice, cost)
    end
end

-- The reward panel's own buttons.
function ImmersiveQuest:RewardsGo()
    local d = self.container.rewards.data
    if not d then
        return
    end
    if d.state == "COMPLETE" then
        completeQuest(self)
    else
        acceptQuest(self)
    end
end

function ImmersiveQuest:RewardsBack()
    CloseQuest()
end

-- Space, a click on the text, or the prompt: turn the page. At the end of a quest you
-- can turn in it moves on to the reward page. Clicks never accept or complete; Space
-- can (1.4.7, see spaceKey below).
local function advance(self, is_click, skip_to_end)
    local count = #self.questString
    if self.questStringInt < count then
        if not skip_to_end then
            self:hintLearn()
        end
        if skip_to_end then
            self.questStringInt = count - 1
        end
        self:nextGossip()
        SpokenSync.ManualTurn(self)
    else
        if self.questState == "PROGRESS" and self.quest_can_turnin then
            turnInQuest(self)
        end
    end
end

function ImmersiveQuest:advanceFromHint()
    advance(self, true)
end

function ImmersiveQuest:skipToEnd()
    advance(self, false, true)
    SpokenSync.ManualTurn(self)
end

-- Esc: leave the talk (the window has no close button in full screen).
function ImmersiveQuest:closeTalk()
    self:moneyHide()
    self:unlock()
    if self.questState == "GOSSIP" and self.source then
        PKG.Try("ending the talk", Dialogue.Pick, self.source, { kind = "goodbye" })
    else
        PKG.Try("ending the talk", CloseQuest)
    end
    -- Esc always gets you out (1.4.12): the game's own close events normally hide the
    -- window, but if they don't, it closes itself a moment later anyway.
    self:cancelClose()
    local token = self.closeToken
    C_Timer.After(0.3, function()
        if self.closeToken == token and self:IsShown() then
            self:forceClose("esc", true)
        end
    end)
end

-- Space (or the interact key), 1.4.7. Held keys and key repeat do nothing, so holding
-- Space can't run through pages or into the next quest. Turning pages as before; at
-- the end of the text it picks option 1 (Accept, Continue, Complete Quest) once the
-- rows have been up half a second. Not with a reward to choose; never in NPC menus.
local SPACE_ARM = 0.5

local function spaceKeys()
    local keys = { "SPACE" }
    local i1, i2 = GetBindingKey("INTERACTTARGET")
    if i1 then keys[#keys + 1] = i1 end
    if i2 then keys[#keys + 1] = i2 end
    return keys
end

-- Keys already down when the window opens count as held (not a fresh press).
function ImmersiveQuest:seedHeldKeys()
    self.keyHeld = {}
    if IsKeyDown then
        for _, k in ipairs(spaceKeys()) do
            if IsKeyDown(k) then
                self.keyHeld[k] = true
            end
        end
    end
end

function ImmersiveQuest:OnKeyUp(key)
    if self.keyHeld then
        self.keyHeld[key] = nil
    end
end

function ImmersiveQuest:spaceKey(key)
    self.keyHeld = self.keyHeld or {}
    if self.keyHeld[key] then
        return -- held down or key repeat
    end
    self.keyHeld[key] = true
    if not self.questString then
        return
    end
    if self.questStringInt < #self.questString then
        advance(self)
        return
    end
    -- the end of the text
    if self.questState == "PROGRESS" and self.quest_can_turnin then
        if self.endAt and GetTime() - self.endAt >= SPACE_ARM then
            turnInQuest(self)
        end
    elseif self.questState == "OFFER" or self.questState == "COMPLETE" then
        Rewards.Space(self.container.rewards)
    end
end

function ImmersiveQuest:OnKeyDown(key)
    local inCombat = InCombatLockdown()
    local interact1, interact2 = GetBindingKey("INTERACTTARGET")
    if self:moneyUp() then
        -- the money question is up: Esc answers no, and our keys wait (1.6.6)
        local mine = key == "SPACE" or key == "ESCAPE" or key == "BACKSPACE" or Dialogue.KeyToIndex(key)
            or (key ~= nil and (key == interact1 or key == interact2))
        if not inCombat then
            self:SetPropagateKeyboardInput(not mine)
        end
        if key == "ESCAPE" then
            self:moneyHide()
        end
        return
    end
    if key == "SPACE" or ((key == interact1 and interact1 ~= nil) or (key == interact2 and interact2 ~= nil)) then
        if not inCombat then
            self:SetPropagateKeyboardInput(false)
        end
        self:spaceKey(key)
    elseif key == "ESCAPE" and not inCombat then
        self:SetPropagateKeyboardInput(false)
        self:closeTalk()
    elseif key == "BACKSPACE" then
        if not inCombat then
            self:SetPropagateKeyboardInput(false)
        end
        self:prevGossip()
        SpokenSync.ManualTurn(self)
    elseif Dialogue.KeyToIndex(key) and (self.questState == "COMPLETE" or self.questState == "OFFER")
        and Rewards.Key(self.container.rewards, Dialogue.KeyToIndex(key)) then
        if not inCombat then
            self:SetPropagateKeyboardInput(false)
        end
    elseif Dialogue.KeyToIndex(key) and self.questState == "GOSSIP" and self.container.choices:IsShown()
        and self.choices and self.choices[Dialogue.KeyChoice(self.container.choices, Dialogue.KeyToIndex(key))] then
        if not inCombat then
            self:SetPropagateKeyboardInput(false)
        end
        self:PickChoice(Dialogue.KeyChoice(self.container.choices, Dialogue.KeyToIndex(key)))
    else
        if not inCombat then
            self:SetPropagateKeyboardInput(true)
        end
    end
end

local function dialog_OnMouseUp(self, button, isInside)
    if not isInside or (button ~= "LeftButton" and button ~= "RightButton") then
        return
    end
    local qview = self:GetParent():GetParent()
    if button == "RightButton" then
        qview:prevGossip()
        SpokenSync.ManualTurn(qview)
    else
        advance(qview, true)
    end
end

local function accept_OnClick(self)
    local qview = self:GetParent():GetParent()
    advance(qview, false, true)
end

local function cancel_OnClick()
    CloseQuest()
end

local function deferredHide(self)
    if self:IsShown() then
        self.was_showing = true
        self:Hide()
        -- the window should be back within seconds (loading screen or cinematic over);
        -- if it never is, give Blizzard's frame back instead of leaving a muted talk
        C_Timer.After(20, function()
            if self.was_showing and not self.in_load and not self.in_cine and not self:IsShown() then
                self:HandOff("stuck")
            end
        end)
    else
        self.was_showing = false
    end
end

local function deferredShow(self)
    if self.in_cine or self.in_load then
        return
    end
    if self.was_showing then
        if self:interactionAlive() == false then
            -- a loading screen or cinematic ended the talk: don't bring the window back (1.4.12)
            self:HandOff("talk ended")
            return
        end
        self:Show()
        C_Timer.After(0, function() self.was_showing = false end)
    elseif self.needs_showing then
        self.needs_showing = false
        self:HideBlizzQuestFrame()
        -- usually this path happens because a cinematic finished
        -- whatever re-shows the UI is probably doing a timed fadein
        -- so we need to re-hide the quest window again just in case
        C_Timer.After(0.11, function() self:HideBlizzQuestFrame() end)
        local ok, err = pcall(function()
            self:showQuestFrame()
            self:walkIn()
            Parchment.Begin(self)
            self:nextGossip()
        end)
        if not ok then
            self:openFailed(err)
        end
    end
end

-- 1.4.27 (LUCRYN): talking to an NPC while the game menu (Esc) is up opened our window
-- half built (no name, no NPC). A new talk started with the menu up is closed right away.
local TALK_STARTS = { QUEST_DETAIL = true, QUEST_PROGRESS = true, QUEST_COMPLETE = true,
    GOSSIP_SHOW = true, QUEST_GREETING = true }

function ImmersiveQuest:menuBlocks(event)
    if not TALK_STARTS[event] or self:IsShown() then
        return false
    end
    local gm = _G.GameMenuFrame
    if not (gm and gm.IsShown and gm:IsShown()) then
        return false
    end
    if event == "QUEST_DETAIL" and PKG.IsShared() then
        -- a friend shares a quest while you're in the menu: closing it would turn it down,
        -- so it waits in the game's own window (1.6.10)
        self:HandOff("game menu open")
        return true
    end
    PKG.Try("ending the talk", function()
        if C_GossipInfo and C_GossipInfo.CloseGossip then
            C_GossipInfo.CloseGossip()
        elseif CloseGossip then
            CloseGossip()
        end
    end)
    PKG.Try("ending the talk", CloseQuest)
    self:HandOff("game menu open")
    return true
end

function ImmersiveQuest:OnEvent(event, ...)
    Debug("event handling", event, ...)
    if self:menuBlocks(event) then
        return
    end
    if TALK_STARTS[event] then
        self:unlock() -- the game answered (1.6.6)
        self:moneyHide()
    end
    if event == "ADDON_LOADED" then
        self:evAddonLoaded(...)
    elseif event == "UI_SCALE_CHANGED" then
        if not self.defer_ui_change then
            -- pause one frame for cvars but don't queue multiple of these
            self.defer_ui_change = true
            C_Timer.After(0, function() self:UiScaleChanged() end)
        end
    elseif event == "LOADING_SCREEN_ENABLED" then
        self.in_load = true
        deferredHide(self)
    elseif event == "LOADING_SCREEN_DISABLED" then
        self.in_load = false
        self:UpdateMapId()
        deferredShow(self)
    elseif event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
        self:UpdateMapId()
    elseif event == "QUEST_PROGRESS" then
        self:evQuestProgress()
    elseif event == "QUEST_DETAIL" then
        self:evQuestDetail(...)
    elseif event == "QUEST_COMPLETE" then
        self:evQuestComplete()
    elseif event == "QUEST_ITEM_UPDATE" then
        self:evQuestItemUpdate()
    elseif event == "QUEST_FINISHED" then
        self:evQuestFinished()
    elseif event == "GOSSIP_SHOW" then
        self:evGossipShow("GOSSIP")
    elseif event == "QUEST_GREETING" then
        self:evGossipShow("GREETING")
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- runs just before combat lockdown: the last chance to let keys through
        -- and to give Blizzard's frame back, so nothing eats keys mid-fight
        self:SetPropagateKeyboardInput(true)
        if self:IsShown() then
            self:HandOff("combat")
        end
    elseif event == "GOSSIP_CLOSED" then
        self:evGossipClosed()
    elseif event == "PLAYER_DEAD" then
        if self:IsShown() then
            self:forceClose("dead")
        end
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        -- the game says an NPC interaction ended; close unless the next dialog follows
        local kind = ...
        local E = Enum and Enum.PlayerInteractionType
        if self:IsShown() and E and (kind == E.Gossip or kind == E.QuestGiver) and self.questState ~= "COMPLETING"
            and not self.shared then
            self:requestClose(0.3)
        end
    elseif event == "CINEMATIC_START" then
        local is_real = select(1, ...)
        if is_real then
            self.in_cine = true
            deferredHide(self)
        end
    elseif event == "CINEMATIC_STOP" then
        self.in_cine = false
        deferredShow(self)
    elseif event == "PLAYER_CHOICE_CLOSE" then
        self.recent_player_choice = true
        C_Timer.After(2, function () self.recent_player_choice = false end)
    end
end

-- 1.4.18 (LUCRYN: the window wouldn't stay the size he set, with Pixel Perfect UI). We keep
-- the size (ScaleFrame, a multiple of UIParent's scale) and the place (the top left corner
-- as a fraction of the screen, so a changed UI scale or screen size can't move it) ourselves,
-- put them back on every open and whenever the UI scale moves, and with the padlock on we
-- also check every half second that nothing else has changed them.
function ImmersiveQuest:wantScale()
    return UIParent:GetScale() * (PKG.Settings.Get("ScaleFrame") or 1)
end

function ImmersiveQuest:applyPlace()
    if self.isFullScreen or self.resizing then
        return
    end
    local sf = PKG.Settings.Get("ScaleFrame") or 1
    local before = self:GetScale() or 0
    self:SetScale(self:wantScale())
    if math.abs(before - (self:GetScale() or 0)) > 0.001 then
        self:refitPlayer()
    end
    local pos = IMMERSIONQUEST_DB and IMMERSIONQUEST_DB.FramePos
    local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
    if type(pos) == "table" and type(pos[1]) == "number" and type(pos[2]) == "number" and uw and uh and sf > 0 then
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1] * uw / sf, pos[2] * uh / sf)
    end
end

-- 1.4.23 (LUCRYN: the character still came up tiny now and then, fixed by reopening the
-- talk). The client fits the player model to the window's size when the model loads. If our
-- place/lock code changes the window's scale after that (on open, or putting it back after
-- another addon like Pixel Perfect UI moved it), the model kept the old fit. So when the
-- scale really changes while the window is up, load the player again on the next frame, the
-- same steps a UI scale change uses. One reload per frame at most.
function ImmersiveQuest:refitPlayer()
    if not self:IsShown() or self.refitPending then
        return
    end
    self.refitPending = true
    C_Timer.After(0, function()
        self.refitPending = nil
        local pm = self.container and self.container.playerModel
        if not (pm and self:IsShown() and pm:IsShown()) then
            return
        end
        self:walkStop()
        pm:SetupModel()
        pm:OnShow()
    end)
end

-- 1.4.24 (LUCRYN: the padlock and the other buttons take away from the talk). A moment
-- after the window opens, the padlock, the full screen button, the resize grip and Spoken's
-- two buttons fade out. Pointing at one fades that one back in; leaving fades it out again.
-- Setting "Hide the window's buttons while talking" (FadeButtons) turns it off.
local CHROME_DELAY, CHROME_OUT, CHROME_IN = 1.0, 0.4, 0.15

function ImmersiveQuest:chromeList()
    local c = self.container
    local list = {}
    local function add(b)
        if b then
            list[#list + 1] = b
        end
    end
    add(c.lockButton); add(c.fullButton); add(c.closeButton); add(self.resizeButton)
    local V = _G.VoiceOver
    local D = type(V) == "table" and rawget(V, "DialogPlayButton")
    if type(D) == "table" then
        add(D.muteButton); add(D.button)
    end
    return list
end

-- what a button shows at when nothing is faded
function ImmersiveQuest:chromeRest(b)
    if b == self.container.lockButton then
        return PKG.Settings.Get("LockFrame") and 0.6 or 0.3
    end
    return 1
end

-- a short fade of our own (Blizzard's fade shows the frame, which must not bring back a
-- hidden padlock or grip)
local function fadeTo(b, target, dur)
    if not (b and b.SetAlpha) then
        return
    end
    b.iqFade = (b.iqFade or 0) + 1
    local token, from, steps = b.iqFade, b:GetAlpha() or 1, 8
    local i = 0
    local function step()
        if b.iqFade ~= token then
            return
        end
        i = i + 1
        b:SetAlpha(from + (target - from) * i / steps)
        if i < steps then
            C_Timer.After(dur / steps, step)
        end
    end
    step()
end

function ImmersiveQuest:chromeOver(b)
    return b and b.IsMouseOver and b:IsShown() and b:IsMouseOver() and true or false
end

function ImmersiveQuest:chromeEnter(b)
    if self.chromeFaded then
        fadeTo(b, 1, CHROME_IN)
    end
end

function ImmersiveQuest:chromeLeave(b)
    if self.chromeFaded then
        fadeTo(b, 0, CHROME_OUT)
    end
end

-- hook a button's hover once (Spoken's buttons get a hook too: nothing of theirs changes)
function ImmersiveQuest:chromeHook(b)
    if not b or b.iqChrome or not b.HookScript then
        return
    end
    b.iqChrome = true
    b:HookScript("OnEnter", function() self:chromeEnter(b) end)
    b:HookScript("OnLeave", function() self:chromeLeave(b) end)
end

-- the window opened: buttons at their usual look, then fade out after a moment
function ImmersiveQuest:chromeStart()
    self.chromeToken = (self.chromeToken or 0) + 1
    self.chromeFaded = false
    for _, b in ipairs(self:chromeList()) do
        self:chromeHook(b)
        b.iqFade = (b.iqFade or 0) + 1
        b:SetAlpha(self:chromeRest(b))
    end
    self:skipStart()
    if PKG.Settings.Get("FadeButtons") == false then
        return
    end
    local token = self.chromeToken
    C_Timer.After(CHROME_DELAY, function()
        if self.chromeToken ~= token or not self:IsShown() then
            return
        end
        self.chromeFaded = true
        for _, b in ipairs(self:chromeList()) do
            if not self:chromeOver(b) then
                fadeTo(b, 0, CHROME_OUT)
            end
        end
    end)
end

-- The gold Skip fades too, but later (LUCRYN): you may want it on the first pages.
local SKIP_DELAY, SKIP_REST = 4.0, 0.75

function ImmersiveQuest:skipEnter(b)
    fadeTo(b, 1, CHROME_IN)
end

function ImmersiveQuest:skipLeave(b)
    fadeTo(b, self.skipFaded and 0 or SKIP_REST, self.skipFaded and CHROME_OUT or CHROME_IN)
end

function ImmersiveQuest:skipStart()
    local k = self.container.skip
    self.skipFaded = false
    if not k then
        return
    end
    k.iqFade = (k.iqFade or 0) + 1
    k:SetAlpha(SKIP_REST)
    if PKG.Settings.Get("FadeButtons") == false then
        return
    end
    local token = self.chromeToken
    C_Timer.After(SKIP_DELAY, function()
        if self.chromeToken ~= token or not self:IsShown() then
            return
        end
        self.skipFaded = true
        if not self:chromeOver(k) then
            fadeTo(k, 0, CHROME_OUT)
        end
    end)
end

-- the window closed: Spoken's buttons go back to normal wherever Spoken puts them
function ImmersiveQuest:chromeStop()
    self.chromeToken = (self.chromeToken or 0) + 1
    self.chromeFaded = false
    for _, b in ipairs(self:chromeList()) do
        b.iqFade = (b.iqFade or 0) + 1
        b:SetAlpha(self:chromeRest(b))
    end
end

-- keep a re-placed or re-shown button faded while the rest are
function ImmersiveQuest:chromeKeep(b)
    if self.chromeFaded and b and not self:chromeOver(b) then
        b.iqFade = (b.iqFade or 0) + 1
        b:SetAlpha(0)
    end
end

function ImmersiveQuest:savePlace()
    if self.isFullScreen then
        return
    end
    local left, top = self:GetLeft(), self:GetTop()
    local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
    if type(left) ~= "number" or type(top) ~= "number" or not uw or not uh or uw <= 0 or uh <= 0 then
        return
    end
    local eff, peff = self:GetEffectiveScale(), UIParent:GetEffectiveScale()
    IMMERSIONQUEST_DB.FramePos = { left * eff / (uw * peff), top * eff / (uh * peff) }
end

function ImmersiveQuest:placeDrifted()
    if self.isFullScreen or self.resizing or self.moving then
        return false
    end
    if math.abs((self:GetScale() or 0) - self:wantScale()) > 0.001 then
        return true
    end
    local pos = IMMERSIONQUEST_DB and IMMERSIONQUEST_DB.FramePos
    local left, top = self:GetLeft(), self:GetTop()
    local uw, uh = UIParent:GetWidth(), UIParent:GetHeight()
    if pos and type(left) == "number" and type(top) == "number" and uw and uh then
        local eff, peff = self:GetEffectiveScale(), UIParent:GetEffectiveScale()
        if math.abs(left * eff / (uw * peff) - pos[1]) > 0.002 or math.abs(top * eff / (uh * peff) - pos[2]) > 0.002 then
            return true
        end
    end
    return false
end

function ImmersiveQuest:refreshLock()
    local locked = PKG.Settings.Get("LockFrame") and true or false
    local lb = self.container and self.container.lockButton
    if lb then
        local tex = "Interface/AddOns/ImmersiveQuest/textures/icons/" .. (locked and "lock" or "unlock") .. ".png"
        lb:SetNormalTexture(tex)
        lb:SetHighlightTexture(tex, "ADD")
        lb:SetShown(not self.isFullScreen)
        lb:SetAlpha(locked and 0.6 or 0.3)
        self:chromeKeep(lb)
    end
    if self.resizeButton then
        self.resizeButton:SetShown(not self.isFullScreen and not locked)
    end
end

function ImmersiveQuest:toggleLock()
    local want = not (PKG.Settings.Get("LockFrame") and true or false)
    if want then
        self:savePlace() -- lock where it is now
    end
    if PKG.LockSetting and PKG.LockSetting.SetValue then
        PKG.LockSetting:SetValue(want)
    else
        IMMERSIONQUEST_DB.LockFrame = want
        self:applyLockFrame()
    end
end

function ImmersiveQuest:applyLockFrame()
    local lf = PKG.Settings.Get("LockFrame") or self.isFullScreen
    if not lf then
        self:RegisterForDrag("LeftButton")
        self:SetScript("OnDragStart", self.StartMoving)
        self:SetScript("OnDragStop", function(f)
            f:StopMovingOrSizing()
            f.moving = false
            f:savePlace()
        end)
        self:SetScript("OnDragStart", function(f)
            f.moving = true
            f:StartMoving()
        end)
    else
        self:SetScript("OnDragStart", nil)
        self:SetScript("OnDragStop", nil)
        self:RegisterForDrag()
    end
    self:refreshLock()
end

function ImmersiveQuest:applyTitleStyle()
    local style = PKG.Settings.Get("TitleStyle")
    if style == 2 then
        self.container.blackout_head:SetHeight(90)
        self.container.blackout_head:SetAlpha(1.0)
        self.container.floaty.title:SetHeight(48)
    elseif style == 3 then
        self.container.blackout_head:SetHeight(150)
        self.container.blackout_head:SetAlpha(0.0)
        self.container.floaty.title:SetHeight(80)
    else
        self.container.blackout_head:SetHeight(150)
        self.container.blackout_head:SetAlpha(1.0)
        self.container.floaty.title:SetHeight(96)
    end
    self:placeTitle()
end

function ImmersiveQuest:settingChanged(setting, value)
    local var = setting:GetVariable()
    Debug("setting changed - ", var, " [", value, "]")
    if var == "LockFrame" then
        self:applyLockFrame()
    elseif var == "ScaleFrame" or var == "ScalePlayer" or var == "FullScreen" then
        self:UiScaleChanged()
    elseif var == "TitleStyle" then
        self:applyTitleStyle()
    elseif var == "ChoiceSize" then
        self:applyChoiceSize()
    elseif var == "TitleSize" then
        self:applyTitleSize()
    elseif var == "TalkSize" then
        self:applyTalkSize()
    elseif var == "ReadScroll" then
        Parchment.Toggle(self, value and true or false)
    end
end

-- 1.5.0: the addon was renamed from ImmersionQuest. If the old folder is still installed,
-- both would take over the same quest windows, so say so once at login.
function ImmersiveQuest:warnOldAddon()
    local installed = false
    pcall(function()
        local A = _G.C_AddOns
        if A and A.DoesAddOnExist then
            installed = A.DoesAddOnExist("ImmersionQuest") and true or false
            return
        end
        -- 1.6.9: the game hands the name back even when there's no such addon, with the
        -- reason "MISSING", so the name alone warned everyone at every login
        local info = A and A.GetAddOnInfo or GetAddOnInfo
        if info then
            local name, _, _, _, reason = info("ImmersionQuest")
            installed = name ~= nil and reason ~= "MISSING"
        end
    end)
    if installed then
        print("|cffffd100ImmersiveQuest:|r the old |cffffd100ImmersionQuest|r addon is still installed. "
            .. "Delete its folder (Interface\\AddOns\\ImmersionQuest) so you don't get two quest windows.")
    end
    return installed
end

function ImmersiveQuest:evAddonLoaded(addon_name)
    if addon_name ~= "ImmersiveQuest" then
        return
    end
    self:UnregisterEvent("ADDON_LOADED")

    -- setup our settings
    if not IMMERSIONQUEST_DB then
        IMMERSIONQUEST_DB = {["SettingVer"] = 1}
    end
    if not IMMERSIONQUEST_CHAR_DB then
        IMMERSIONQUEST_CHAR_DB = {["SettingVer"] = 1}
    end
    PKG.Settings.Setup(function (setting, value) self:settingChanged(setting, value) end)
    self:warnOldAddon()

    self:UiScaleChanged()
    self:applyLockFrame()
    self:applyTitleStyle()
end

function ImmersiveQuest:OnLoad()
    -- first, so nothing below can leave the window stuck in place (1.3.2)
    self:SetClampedToScreen(true)
    self:SetMovable(true)
    if hooksecurefunc then
        PKG.Try("watching the UI scale", hooksecurefunc, UIParent, "SetScale", function()
            C_Timer.After(0, function()
                if self:IsShown() and not self.isFullScreen and not self.resizing then
                    self:applyPlace()
                end
            end)
        end)
    end
    self.mapId = 0
    self.updateAttempts = 0

    self.border:SetTextureSliceMargins(32, 32, 32, 32)
    self.border:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    self.container.floaty.inset:SetTextureSliceMargins(64, 64, 64, 64)
    self.container.floaty.inset:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)

    self:SetScript("OnShow", self.OnShow)
    self:SetScript("OnHide", self.OnHide)
    self:SetScript("OnEvent", self.OnEvent)

    self:RegisterEvent("ADDON_LOADED")
    self:RegisterEvent("UI_SCALE_CHANGED")
    self:RegisterEvent("LOADING_SCREEN_DISABLED")
    self:RegisterEvent("LOADING_SCREEN_ENABLED")
    self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    self:RegisterEvent("ZONE_CHANGED")
    self:RegisterEvent("ZONE_CHANGED_INDOORS")
    self:RegisterEvent("QUEST_DETAIL")
    self:RegisterEvent("QUEST_FINISHED")
    self:RegisterEvent("QUEST_COMPLETE")
    self:RegisterEvent("QUEST_PROGRESS")
    self:RegisterEvent("QUEST_ITEM_UPDATE")
    self:RegisterEvent("GOSSIP_SHOW")
    self:RegisterEvent("GOSSIP_CLOSED")
    self:RegisterEvent("PLAYER_DEAD")
    -- newer clients only; an unknown event name must not stop the window loading
    pcall(self.RegisterEvent, self, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
    self:RegisterEvent("QUEST_GREETING")
    self:RegisterEvent("PLAYER_REGEN_DISABLED")
    self:RegisterEvent("CINEMATIC_START")
    self:RegisterEvent("CINEMATIC_STOP")
    if PKG.FF.PlayerChoice then
        self:RegisterEvent("PLAYER_CHOICE_CLOSE")
        self:RegisterEvent("PLAYER_CHOICE_UPDATE")
    end

    self.container.dialog:SetScript("OnMouseUp", dialog_OnMouseUp)
    self.container.cancelButton:SetScript("OnClick", cancel_OnClick)
    self.container.acceptButton:SetScript("OnClick", accept_OnClick)
    -- 1.4.14: the red buttons stay see-through from the start (the layout pass that did
    -- this only ran when full screen was applied, so a window opened with them showing)
    for _, b in ipairs({ self.container.acceptButton, self.container.cancelButton }) do
        b:SetAlpha(0)
        b:EnableMouse(false)
    end

    self.container.choices.owner = self
    local fb = self.container.fullButton
    fb:SetScript("OnClick", function() self:ToggleFullScreen() end)
    fb:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_LEFT")
        GameTooltip:SetText(self.isFullScreen and "Back to a window" or "Full screen")
        GameTooltip:Show()
    end)
    fb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local cb = self.container.closeButton
    if cb then
        cb:SetScript("OnClick", function() self:closeTalk() end)
        cb:SetScript("OnEnter", function(b)
            GameTooltip:SetOwner(b, "ANCHOR_LEFT")
            GameTooltip:SetText("Close")
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    -- the padlock, top left, faded until you point at it (1.4.18)
    local lb = CreateFrame("Button", nil, self.container)
    lb:SetSize(22, 22)
    lb:SetPoint("TOPLEFT", self.container, "TOPLEFT", 12, -12)
    lb:SetFrameLevel((self.container:GetFrameLevel() or 1) + 20)
    lb:SetScript("OnClick", function() self:toggleLock() end)
    lb:SetScript("OnEnter", function(b)
        b:SetAlpha(1)
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        local locked = PKG.Settings.Get("LockFrame")
        GameTooltip:SetText(locked and "Size and place locked. Click to unlock." or "Click to lock the window's size and place.")
        GameTooltip:Show()
    end)
    lb:SetScript("OnLeave", function(b)
        GameTooltip:Hide()
        if self.chromeFaded then
            self:chromeLeave(b)
        else
            b:SetAlpha(PKG.Settings.Get("LockFrame") and 0.6 or 0.3)
        end
    end)
    self.container.lockButton = lb
    local rb = self.resizeButton
    if rb then
        rb:SetScript("OnMouseDown", function() self:ResizeStart() end)
        rb:SetScript("OnMouseUp", function() self:ResizeStop() end)
        rb:SetScript("OnUpdate", function() self:ResizeUpdate() end)
        rb:SetScript("OnHide", function() self:ResizeStop() end)
        rb:SetScript("OnEnter", function(b)
            GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
            GameTooltip:SetText("Drag to resize")
            GameTooltip:Show()
        end)
        rb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    Rewards.Create(self)
    self:makeHint()
    SpokenSync.Attach(self)
    self:clearQuestReq()
    self.container.playerModel:OnLoad()
end
