-- Modified by LUCRYN for ImmersiveQuest (2026): renamed from StoryQuest, see CHANGES.md.
-- Original: StoryQuest by nezroy, Apache License 2.0 (see LICENSE).
local _, PKG = ...
local Debug = PKG.Debug

local emotes = PKG.EMOTES

-- 1.5.6: let the client blend one animation into the next instead of jumping between
-- poses (PlayerModel:SetDoBlend). Set on every load; quietly skipped if it isn't there.
function PKG.BlendAnims(m)
    if m.SetDoBlend then
        PKG.Try("blending the animations", m.SetDoBlend, m, true)
    end
end

-- How long an emote may take when the client does or doesn't tell us that it ended.
PKG.EMOTE_CAP, PKG.EMOTE_GUESS = 6, 3.5
PKG.EMOTE_MIN = 0.3 -- an "ended" this early belongs to the animation before ours

ImmersiveQuestPlayerModelMixin = {}
local QuestPlayerMixin = ImmersiveQuestPlayerModelMixin

function QuestPlayerMixin:SetupModel()
    self.is_unit_set = false
    self:ClearAll()
end

function QuestPlayerMixin:ClearAll()
    self.want = nil
    self:StopFidget()
    self:DropOnce()
    self.is_loaded = false
    self.defer_action = false
    self.book_on, self.kit_on = nil, nil
    self:SetUnit("none")
    self:SetModelScale(1.0)
    self:RefreshCamera()
end

function QuestPlayerMixin:OnShow()
    if not self.is_unit_set then
        self.is_unit_set = true
    end
    -- 1.4.19 (LUCRYN): in a shapeshift form (druid forms, a Deviate Fish and the like) your
    -- character talks in it, unless "Show my form" is off: then the third argument asks
    -- for the native, unshifted model. If the client doesn't take it, plain SetUnit.
    local native = PKG.Settings.Get("ShowForm") == false
    if not pcall(self.SetUnit, self, "player", false, native) then
        self:SetUnit("player")
    end
    -- NOTE: the above SetUnit call will immediately call OnModelLoaded if
    -- there is no load delay BEFORE continuing on in here; don't add anything
    -- after those calls without considering the timing issue
end

function QuestPlayerMixin:OnHide()
    self:ClearAll()
end

-- Weapons drawn, away or hidden, per the setting.
function QuestPlayerMixin:ApplyWeapons()
    local wm = PKG.Settings.Get("WeaponMode")
    if wm == 1 then
        wm = PKG.Settings.Get("WeaponMode", true) + 1
    end
    if wm == 2 and not self:GetSheathed() then
        self:SetSheathed(true, false)
    elseif wm == 3 and self:GetSheathed() then
        self:SetSheathed(false, false)
    elseif wm == 4 then
        self:SetSheathed(true, true)
    end
end

function QuestPlayerMixin:OnModelLoaded()
    if self.skip_model_load or not self.is_unit_set then
        return
    end

    local file_id = self:GetModelFileID()
    local p_info = PKG.PLAYER_SCALES[file_id]

    local x = -70
    local z = -30
    local sf = 1.0
    local f = 0.5
    local ps = ((PKG.Settings.Get("ScalePlayer") - 1.0)/2) + 1.0

    if p_info then
        if p_info.x then
            x = x + p_info.x
        end
        if p_info.z then
            z = z + p_info.z
        end
        if p_info.sf then
            sf = 1.0 + (p_info.sf/100)
        end
        if p_info.f then
            f = f * ((100 - p_info.f)/100)
        end
    end

    Debug("player - fileID:", file_id, "| sf:", sf, "| ps:", ps, "| x:", x, "| z:", z, "| f:", f)

    self:SetModelScale(sf * ps)
    self:SetViewTranslation(x, z)
    self:SetFacing(f)
    self.want = { scale = sf * ps, x = x, z = z }

    local hm = PKG.Settings.Get("HelmetMode")
    if hm == 1 then
        hm = PKG.Settings.Get("HelmetMode", true) + 1
    end
    if hm == 3 then
        self:UndressSlot(INVSLOT_HEAD)
    end
    self:ApplyWeapons()

    PKG.BlendAnims(self)
    self:DropOnce()
    self:SetAnimation(emotes.Idle)
    self.rest_facing = f

    self.is_loaded = true
    self.FadeIn:Play()
    if self.defer_action then
        self:SetAction(self.defer_action)
    end
    if self.walking and PKG.WalkPose then
        PKG.WalkPose(self)
    end
end

-- 1.4.22 (LUCRYN: now and then the character shows up at the smallest size until the talk is
-- closed and opened again). Something resets the model's scale after our one-time setup
-- (a second load, a UI scale change, a form change), and nothing set it again. While the
-- window is up the guard now calls this twice a second: if the model's scale isn't what we
-- set, set it (and its place) again. Does nothing when it already matches or the client
-- can't tell us the scale.
function QuestPlayerMixin:Reassert()
    local w = self.want
    if not w or not self.is_loaded or not self.GetModelScale then
        return false
    end
    local ok, cur = PKG.Try("checking your character's size", self.GetModelScale, self)
    if not ok or type(cur) ~= "number" or PKG.Hidden(cur) then
        return false
    end
    if math.abs(cur - w.scale) > 0.01 then
        self:SetModelScale(w.scale)
        self:SetViewTranslation(w.x, w.z)
        return true
    end
    return false
end

-- Has the model got this animation? (False when the client can't tell.)
local function has(self, anim)
    return anim ~= nil and self.HasAnimation ~= nil and self:HasAnimation(anim) and true or false
end
QuestPlayerMixin.Has = has

-- ImmersiveQuest 1.4.6: "reading" when there's no NPC (items, boards, auto quests).
-- StoryQuest froze one frame of the Train or Sheath animation and added spell kit
-- 230853 for a scroll on clients without the reading kit. On Forever that left a
-- frozen pose with no scroll (LUCRYN, Dec 4). Now: the real reading animation if the
-- model has it (plus the scroll kit only where the client flags one), else a normal
-- breathing idle with a small gesture now and then. Nothing is ever frozen.
local FIDGETS = { "Yes", "TalkQuestion" }

-- 1.4.11: the scroll (a spell visual kit). StoryQuest uses 29521 with the reading
-- animation on modern clients and 230853 on older ones; Forever fell to 230853 and
-- showed nothing, 29521 was never tried there. Default 29521 (or the client's own
-- flag); "/iq scroll" switches 29521, 230853 and off, saved as ReadKit.
PKG.READ_KITS = { 29521, 230853 }
function PKG.ReadKit()
    local db = IMMERSIONQUEST_DB
    local v = db and db.ReadKit
    if v == "off" then
        return nil
    elseif type(v) == "number" and v > 0 then
        return v
    end
    if PKG.FF.ReadingKit and PKG.FF.ReadingKit ~= 0 then
        return PKG.FF.ReadingKit
    end
    return PKG.READ_KITS[1]
end
-- 1.4.21 (LUCRYN: the scroll still doesn't load on Forever): neither spell visual kit shows
-- there, so while reading the character also holds a book in the off hand, the way the
-- dress up window shows an item (TryOn), with the main hand taken off for the moment since
-- a two-hand weapon can't share. The book is `/iq book <itemID>`, or by default (auto) any
-- holdable off hand item already equipped or in the bags. `/iq book off` turns it off.
-- 1.5.7: it never showed, for three reasons. TryOn takes "item:ID" (a plain number is an
-- appearance ID, so it looked up something else); most characters own no such item (now one
-- of the game's own tomes is the fallback); and the weapons were sheathed, which puts away
-- what's in the off hand. TryOn can also answer "data pending": then we ask again.
PKG.BOOKS = { 19310, 19308, 19311, 19309, 13385, 13353 } -- Tome of the Ice Lord and friends
local DATA_PENDING = 3 -- Enum.ItemTryOnReason.DataPending
function PKG.ReadBook()
    local db = IMMERSIONQUEST_DB
    local v = db and db.ReadBook
    if v == "off" then
        return nil
    elseif type(v) == "number" and v > 0 then
        return v
    end
    local function holdable(id)
        if type(id) ~= "number" or not GetItemInfoInstant then
            return false
        end
        local ok, _, _, _, loc = PKG.Try("looking for a book to read", GetItemInfoInstant, id)
        return ok and loc == "INVTYPE_HOLDABLE"
    end
    local ok, eq = PKG.Try("looking for a book to read", GetInventoryItemID, "player", 17)
    if ok and holdable(eq) then
        return eq
    end
    local C = C_Container
    if C and C.GetContainerNumSlots and C.GetContainerItemID then
        for bag = 0, 4 do
            local okn, n = PKG.Try("looking for a book to read", C.GetContainerNumSlots, bag)
            for slot = 1, (okn and n) or 0 do
                local oki, id = PKG.Try("looking for a book to read", C.GetContainerItemID, bag, slot)
                if oki and holdable(id) then
                    return id
                end
            end
        end
    end
    for _, id in ipairs(PKG.BOOKS) do
        if holdable(id) then
            return id
        end
    end
    return nil
end

function QuestPlayerMixin:HoldBook(book, tries)
    if self.book_on ~= book or not self.is_loaded then
        return -- stopped reading meanwhile
    end
    PKG.Try("holding the book", self.UndressSlot, self, INVSLOT_MAINHAND or 16)
    local ok, why = PKG.Try("holding the book", self.TryOn, self, "item:" .. book, "SECONDARYHANDSLOT")
    PKG.Try("holding the book", self.SetSheathed, self, false, false) -- in the hand, not put away
    self.book_result = ok and (why or 0) or "error"
    if ok and why == DATA_PENDING and (tries or 0) < 6 then
        if C_Item and C_Item.RequestLoadItemDataByID then
            PKG.Try("holding the book", C_Item.RequestLoadItemDataByID, book)
        end
        C_Timer.After(0.3, function()
            self:HoldBook(book, (tries or 0) + 1)
        end)
    end
end

local FIDGET_EVERY = { 7, 12 } -- seconds between gestures

-- 1.5.6 (LUCRYN: after a nod the character snapped back to standing). Emotes are different
-- lengths per race, and a fixed 1.6 seconds cut the long ones off halfway. An emote now
-- plays to its end: the client tells us when (OnAnimFinished), and only then does the
-- character go back to resting. The timer is just a net: long if the client tells us,
-- shorter if this model type can't.

function QuestPlayerMixin:PlayOnce(anim)
    self.once_token = (self.once_token or 0) + 1
    local token = self.once_token
    self.once = true
    self.once_at = GetTime()
    self:SetAnimation(anim)
    C_Timer.After(self.tells_end and PKG.EMOTE_CAP or PKG.EMOTE_GUESS, function()
        if self.once and self.once_token == token then
            self:EndOnce()
        end
    end)
end

-- Something else took over the pose: the emote's end no longer matters.
function QuestPlayerMixin:DropOnce()
    self.once = false
    self.once_token = (self.once_token or 0) + 1
end

function QuestPlayerMixin:EndOnce()
    self:DropOnce()
    if self.is_loaded and not self.walking then
        self:SetAnimation(self.rest_anim or emotes.Idle)
    end
end

function QuestPlayerMixin:OnAnimFinished()
    if self.once and GetTime() - (self.once_at or 0) >= PKG.EMOTE_MIN then
        self:EndOnce()
    end
end

function QuestPlayerMixin:StopFidget()
    self.fidget_token = (self.fidget_token or 0) + 1
end

function QuestPlayerMixin:StartFidget(names)
    self:StopFidget()
    names = names or FIDGETS
    local token = self.fidget_token
    local function next()
        if self.fidget_token ~= token or not self:IsShown() then
            return
        end
        local pool = {}
        for _, name in ipairs(names) do
            if has(self, emotes[name]) then
                pool[#pool + 1] = emotes[name]
            end
        end
        if #pool > 0 and not self.walking then
            self:PlayOnce(pool[math.random(1, #pool)])
        end
        C_Timer.After(math.random(FIDGET_EVERY[1], FIDGET_EVERY[2]), next)
    end
    C_Timer.After(math.random(FIDGET_EVERY[1], FIDGET_EVERY[2]), next)
end

-- Walk-in finished: back to whatever we were doing (reading, or idle).
function QuestPlayerMixin:WalkDone()
    self:DropOnce()
    self:SetAnimation(self.rest_anim or emotes.Idle)
end

function QuestPlayerMixin:SetAction(action)
    if not self.is_loaded then
        self.defer_action = action
        return
    end
    self.defer_action = false
    self:StopFidget()
    self:DropOnce()
    self.rest_anim = nil

    if action ~= "read" and self.book_on then
        -- put the weapon back
        self.book_on = nil
        PKG.Try("putting the book away", function()
            local main = GetInventoryItemLink("player", 16)
            local off = GetInventoryItemLink("player", 17)
            if off then
                self:TryOn(off)
            elseif self.UndressSlot then
                self:UndressSlot(INVSLOT_OFFHAND or 17)
            end
            if main then
                self:TryOn(main)
            end
        end)
        self:ApplyWeapons()
    end

    if action ~= "read" and self.kit_on then
        -- drop the scroll when we stop reading (if the client lets us)
        if self.ClearSpellVisualKits then
            PKG.Try("the reading scroll", self.ClearSpellVisualKits, self)
        end
        self.kit_on = nil
    end

    if action == "read" then
        self:SetSheathed(true, false)
        local kit = PKG.ReadKit()
        if has(self, emotes.IdleRead) then
            self:SetAnimation(emotes.IdleRead)
            self.rest_anim = emotes.IdleRead
        else
            self:SetAnimation(emotes.Idle)
            self.rest_anim = emotes.Idle
            -- with a scroll in hand only nod now and then; without, nod or gesture
            self:StartFidget(kit and { "Yes" } or nil)
        end
        local book = PKG.ReadBook()
        if book and self.TryOn then
            self.book_on = book
            self:HoldBook(book)
        end
        if kit then
            -- 1.4.11: StoryQuest's scroll, back (LUCRYN). Never with a frozen pose.
            PKG.Try("the reading scroll", self.ApplySpellVisualKit, self, kit, false)
            self.kit_on = kit
        end
    elseif action == "kneel" then
        self:SetAnimation(emotes.IdleKneel)
    elseif action == "no" then
        self:PlayOnce(emotes.No)
    elseif action == "yes" then
        self:PlayOnce(emotes.Yes)
    end
end

function QuestPlayerMixin:OnEvent(event, ...)
    Debug("QuestPlayerMixin event handling", event, ...)
    if event == "BARBER_SHOP_RESULT" then
        self:SetupModel()
    end
end

function QuestPlayerMixin:OnLoad()
    self:SetScript("OnEvent", self.OnEvent)
    self:RegisterEvent("BARBER_SHOP_RESULT")
    -- set here, not in the XML: a model type without this script would error there
    if self.HasScript and self:HasScript("OnAnimFinished") then
        self:SetScript("OnAnimFinished", self.OnAnimFinished)
        self.tells_end = true
    end
end
