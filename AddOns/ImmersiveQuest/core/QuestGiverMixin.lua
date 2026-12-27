-- Modified by LUCRYN for ImmersiveQuest (2026): renamed from StoryQuest, see CHANGES.md.
-- Original: StoryQuest by nezroy, Apache License 2.0 (see LICENSE).
local _, PKG = ...
local Debug = PKG.Debug

local model_tweaks = PKG.MODEL_TWEAKS
local npc_tweaks = PKG.NPC_TWEAKS
local emotes = PKG.EMOTES
local board_types = PKG.BOARD_TYPES

ImmersiveQuestGiverModelMixin = {}
local QuestGiverMixin = ImmersiveQuestGiverModelMixin

-- ImmersiveQuest 1.4.12: talking that fits the line (ours; StoryQuest picked Talk,
-- Talk2, Yes, No or Point at random, so a sad page could get a cheerful nod).
-- 1) The tone of the whole quest text is read once (sad, angry, happy or plain).
-- 2) Each page gets emotes from a pool that fits that tone, and Yes, No and Point
--    only when the sentence says so (agreement, refusal, a direction).
-- 3) Pages long enough to take a few seconds to read (TALK_MIN characters) get a
--    short chain of emotes instead of one, so the NPC keeps talking while you read.
--    Short pages keep one emote. Sad text only ever gets the calm Talk, with pauses.
-- Only animations the model has are used; no dancing, ever. Setting "TalkChain".
local TALK_MIN = 70 -- characters on a page before it counts as long
local TALK_PER = 28 -- about one emote per this many characters
local TALK_MAX = 6
local TONE_WORDS = {
    sad = { "died", "dead", "death", "dying", "grave", "funeral", "buried", "mourn", "grief", "grieve",
        "sorrow", "tears", "weep", "wept", "loss", "suffer", "agony", "tragic", "tragedy", "regret",
        "sorry", "apolog", "forgive", "haunt", "doom", "misery", "hopeless", "despair", "orphan",
        "widow", "sadly", "unfortunately", "lonely", "perish", "bereave", "anguish" },
    angry = { "rage", "fury", "furious", "vengeance", "revenge", "traitor", "betray", "scum", "vermin",
        "filth", "damn", "destroy", "crush", "slaughter", "butcher", "wretch", "fools", "how dare",
        "hate", "despise", "enrage", "wrath", "punish", "bastard", "menace" },
    happy = { "thank", "grateful", "wonderful", "excellent", "splendid", "marvelous", "magnificent",
        "delighted", "glad", "pleased", "celebrate", "congratulat", "joy", "hooray", "fantastic",
        "well done", "good news", "at last", "victory", "triumph", "praise", "bless", "festiv",
        "cheer", "merry" },
}
local AGREE = { "yes", "indeed", "of course", "certainly", "very well", "agreed", "aye", "exactly",
    "absolutely", "precisely", "right you are" }
local REFUSE = { "no,", "no.", "no!", "never", "cannot", "can't", "won't", "refuse", "don't", "do not",
    "must not", "forbid", "mustn't", "not allowed", "out of the question" }
local DIRECTION = { "over there", "that way", "yonder", "north", "south", "east", "west", "across the",
    "behind", "beyond", "just ahead", "look at", "look there", "up the", "down the", "toward", "towards" }

local function hasWord(low, list)
    local n = 0
    for _, w in ipairs(list) do
        if low:find("%f[%a]" .. w:gsub("%p", "%%%0")) then
            n = n + 1
        end
    end
    return n
end

-- "sad", "angry", "happy" or "plain" for the whole text. A tie goes to the more
-- serious one, so a mixed text never gets cheerful emotes.
function PKG.TalkTone(text)
    local low = (text or ""):lower()
    local sad, angry, happy = hasWord(low, TONE_WORDS.sad), hasWord(low, TONE_WORDS.angry), hasWord(low, TONE_WORDS.happy)
    if sad == 0 and angry == 0 and happy == 0 then
        return "plain"
    end
    if sad >= angry and sad >= happy then
        return "sad"
    elseif angry >= happy then
        return "angry"
    end
    return "happy"
end

-- The emote for one sentence. tone is the text's tone; prev the last one used.
local function sentenceEmote(sentence, tone, prev, has)
    local low = sentence:lower()
    local last = sentence:match("([%.%!%?…])[%s\"'%)]*$") or ""
    local pick
    if last == "?" then
        pick = "TalkQuestion"
    elseif last == "!" and tone ~= "sad" then
        pick = "TalkExclamation"
    elseif tone ~= "sad" and hasWord(low, DIRECTION) > 0 then
        pick = "Point"
    elseif (tone == "plain" or tone == "happy") and hasWord(low, AGREE) > 0 then
        pick = "Yes"
    elseif (tone == "plain" or tone == "angry") and hasWord(low, REFUSE) > 0 then
        pick = "No"
    end
    if pick and (pick == prev or not has(pick)) then
        pick = nil -- never the same emote twice in a row, and only ones the model has
    end
    if not pick then
        -- plain talking: Talk, with Talk2 for variety (never Talk2 in sad text)
        if prev == "Talk" and tone ~= "sad" and has("Talk2") then
            pick = "Talk2"
        elseif has("Talk") then
            pick = "Talk"
        elseif tone ~= "sad" and has("Talk2") then
            pick = "Talk2"
        end
    end
    return pick
end

-- The emotes for one page: a list of { name, gap } (gap = seconds of calm idle
-- before it starts). text is the whole quest text, page this page's text, last true
-- on the final page, has(name) says whether the model has that emote.
function PKG.TalkPlan(page, text, last, has, chain)
    local tone = PKG.TalkTone(text)
    local sentences = {}
    for sent in page:gmatch("[^%.%!%?…]+[%.%!%?…]*") do
        if sent:find("%a") then
            sentences[#sentences + 1] = sent
        end
    end
    if #sentences == 0 then
        sentences[1] = page
    end
    local n = 1
    if chain and #page >= TALK_MIN then
        n = math.max(2, math.min(TALK_MAX, math.floor(#page / TALK_PER)))
    end
    local plan, prev = {}, nil
    for i = 1, n do
        -- sentences in order; once they run out, plain talking fills the rest
        local sent = sentences[i] or ""
        local name = (sent ~= "") and sentenceEmote(sent, tone, prev, has) or sentenceEmote(".", tone, prev, has)
        if name then
            plan[#plan + 1] = { name = name, gap = (i > 1 and tone == "sad") and 0.9 or (i > 1 and 0.25 or 0) }
            prev = name
        end
    end
    -- a bow or salute to sign off, only when the text isn't sad or angry
    if last and (tone == "plain" or tone == "happy") and #plan > 0 then
        local sign = (math.random(1, 2) == 1) and "Bow" or "Salute"
        if has(sign) then
            plan[#plan] = { name = sign, gap = plan[#plan].gap }
        end
    end
    return plan, tone
end

local function playEmote(self, name)
    local id = emotes[(self.half_kits and "Half" or "") .. name]
    if not id then
        return
    end
    if self.half_kits then
        self:PlayAnimKit(id)
    else
        self:SetAnimation(id)
    end
end

-- Next emote in the chain once one finishes (or the idle gap after it ends).
local function playNext(self)
    local q = self.talk_queue
    if q and #q > 0 then
        local nxt = table.remove(q, 1)
        if nxt.gap and nxt.gap > 0 and not self.half_kits and self.idle_anim ~= -1 then
            self.in_gap = true
            self:SetAnimation(self.idle_anim)
            local token = self.talk_token
            C_Timer.After(nxt.gap, function()
                if self.talk_token == token and self.is_loaded and self:IsShown() then
                    self.in_gap = false
                    playEmote(self, nxt.name)
                end
            end)
        else
            self.in_gap = false
            playEmote(self, nxt.name)
        end
        return true
    end
    return false
end

-- Waiting for you (1.4.13, LUCRYN: the NPC just stood there while he picked a reply):
-- while no talk is playing, a calm Talk every 8 to 14 seconds so the NPC isn't frozen.
-- Only Talk, never a gesture that reacts to something. Stops the moment a page plays,
-- the window closes or the model changes.
local WAIT_EVERY = { 8, 14 }
local poseArrived -- getting up and lying down, below

function QuestGiverMixin:StopWaiting()
    self.wait_token = (self.wait_token or 0) + 1
end

-- 1.5.6: the waiting Talk plays to its end (it was cut after 2.2 seconds, which snapped
-- the NPC back to standing). OnAnimFinished ends it; the timer is only a net.
function QuestGiverMixin:EndWaitTalk()
    self.wait_talk = nil
    if not self.is_loaded or self.anim_playing or self.walking then
        return
    end
    if self.talk_queue and #self.talk_queue > 0 then
        -- you turned the page meanwhile: its talk starts now
        self.anim_playing = true
        playNext(self)
    elseif self.idle_anim ~= -1 then
        self:SetAnimation(self.idle_anim)
    end
end

function QuestGiverMixin:StartWaiting()
    self:StopWaiting()
    if PKG.Settings.Get("IdleGestures") == false or self.half_kits then
        return
    end
    local token = self.wait_token
    local function tick()
        if self.wait_token ~= token or not self.is_loaded or not self.do_anims or not self:IsShown() then
            return
        end
        if not self.anim_playing and not self.in_gap and not self.walking
            and emotes.Talk and self:HasAnimation(emotes.Talk) then
            local started = {}
            self.wait_talk = started
            self.wait_at = GetTime()
            self:SetAnimation(emotes.Talk)
            C_Timer.After(PKG.EMOTE_CAP, function()
                if self.wait_talk == started then
                    self:EndWaitTalk()
                end
            end)
        end
        C_Timer.After(math.random(WAIT_EVERY[1], WAIT_EVERY[2]), tick)
    end
    C_Timer.After(math.random(WAIT_EVERY[1], WAIT_EVERY[2]), tick)
end

function QuestGiverMixin:OnAnimFinished()
    if self.walking then
        -- walking in (1.4.6): keep walking until the walk is done
        if PKG.WalkPose then
            PKG.WalkPose(self)
        end
        return
    end
    if self.pose_state == "rising" or self.pose_state == "lowering" then
        if GetTime() - (self.pose_at or 0) >= PKG.EMOTE_MIN then
            poseArrived(self)
        end
        return
    end
    if self.in_gap then
        return
    end
    if self.wait_talk then
        if GetTime() - (self.wait_at or 0) >= PKG.EMOTE_MIN then
            self:EndWaitTalk()
        end
        return
    end
    if self.anim_playing then
        if playNext(self) then
            return
        end
        self.anim_playing = false
        if not self.half_kits and self.idle_anim ~= -1 then
            self:SetAnimation(self.idle_anim)
        end
        if not self:PoseRest() then
            self:StartWaiting()
        end
    end
end

function QuestGiverMixin:setQuestGiverAnimation(count, qString, qStringInt)
    if qString == nil or qString[qStringInt] == nil then
        return
    end

    if not self.is_loaded or not self.do_anims then
        return
    end
    if self.walking then
        -- still walking in: talk once arrived (1.4.6)
        self.walk_pending = { count, qString, qStringInt }
        return
    end

    if self:PoseTalk(count, qString, qStringInt) then
        return
    end

    local has = function(name)
        return emotes[name] ~= nil and self:HasAnimation(emotes[name]) and true or false
    end
    local chain = PKG.Settings.Get("TalkChain") ~= false
    local plan = PKG.TalkPlan(qString[qStringInt], table.concat(qString, " "), qStringInt >= count, has, chain)
    -- a new page replaces whatever was queued, and cancels a pause in progress
    self.talk_token = (self.talk_token or 0) + 1
    self.talk_queue = plan
    self:StopWaiting()
    if #plan == 0 then
        if not self:PoseRest() then
            self:StartWaiting()
        end
        return
    end
    -- don't interrupt an emote that's playing (spastic on click-through); the new
    -- page's chain starts when it finishes
    if self.wait_talk or (self.anim_playing and not self.in_gap) then
        return
    end
    self.anim_playing = true
    self.in_gap = false
    playNext(self)
end

local function getCreatureID(target)
    if not target then
        return 0
    end
    -- ImmersiveQuest (1.4.5): in instances Forever can hide the id or the GUID, and a
    -- string match on a hidden GUID errors, which stopped the window mid-open
    if UnitCreatureID then
        local id = UnitCreatureID(target)
        if PKG.Hidden(id) then
            return nil
        end
        return id
    end
    local guid = UnitGUID and UnitGUID(target)
    if guid == nil or PKG.Hidden(guid) or type(guid) ~= "string" then
        return nil
    end
    return tonumber(string.match(guid, "Creature%-.-%-.-%-.-%-.-%-(.-)%-"))
end


-- How an NPC is posed (1.6.1, LUCRYN: a man lying in bed stood up in our window). In order:
-- what you set with /iq pose, the built-in list, then the quest's own stage directions,
-- "<The man lying before you shifts uncomfortably.>". A hint counts for that NPC until you
-- log out, so the pages and quests that don't mention it match. Hints are English only.
local LYING = { "lying", "lies in", "lies on", "lies before", "lies there", "asleep", "sleeping", "slumber",
    "unconscious", "bedridden", "passed out" }
local UP = { "wake", "awake", "woke", "rises", "stands", "standing", "sits up", "gets up" }
local hinted = {}

function PKG.PoseHint(text)
    for note in (text or ""):gmatch("<([^>]*)>") do
        local low = note:lower()
        if hasWord(low, LYING) > 0 and hasWord(low, UP) == 0 then
            return "sleep"
        end
    end
    return nil
end

function PKG.NpcPose(id, text)
    local mine = type(IMMERSIONQUEST_DB) == "table" and type(IMMERSIONQUEST_DB.NpcPoses) == "table" and id
        and IMMERSIONQUEST_DB.NpcPoses[id]
    if mine then
        return mine ~= "stand" and mine or nil
    end
    if id and PKG.NPC_POSES[id] then
        return PKG.NPC_POSES[id]
    end
    local hint = PKG.PoseHint(text)
    if id and id ~= 0 then
        hinted[id] = hint or hinted[id]
        return hinted[id]
    end
    return hint
end

-- The NPC in front of you, or nil when the game won't say.
function PKG.NpcID()
    local ok, id = PKG.Try("reading who the NPC is", getCreatureID, PKG.NpcUnit())
    return ok and type(id) == "number" and id ~= 0 and id or nil
end

-- Getting up to talk (1.6.2, LUCRYN's idea). An NPC in a pose starts in it, gets up at the
-- first page with something said on it (a page that's only "<stage directions>" isn't),
-- talks on their feet like anyone, and settles back down a moment after the last page.
-- Going back a page or on to the next quest gets them up again.
-- pose_state: down > rising > up > lowering > down; pose_k: 0 down .. 1 up, for the place
-- in the scene, which slides along with the animation.
local POSE_GLIDE = 1.2 -- seconds the slide takes
local POSE_CAP = 2.5 -- the animation's end not told by then: go on anyway
local POSE_REST = 1.5 -- after the last word, before lying back down

local function placePose(self)
    local a, b = self.pose_down, self.pose_up
    local k = self.pose_k
    k = k * k * (3 - 2 * k)
    self:SetViewTranslation(a.x + (b.x - a.x) * k, a.z + (b.z - a.z) * k)
    self:SetFacing(a.f + (b.f - a.f) * k)
    self:SetPitch(a.p + (b.p - a.p) * k)
end

function poseArrived(self)
    if self.poseFrame then
        self.poseFrame:SetScript("OnUpdate", nil)
    end
    self.pose_token = (self.pose_token or 0) + 1
    local up = self.pose_state == "rising"
    self.pose_state = up and "up" or "down"
    self.pose_k = up and 1 or 0
    placePose(self)
    self.idle_anim = up and emotes.Idle or self.pose_anim
    self:SetAnimation(self.idle_anim)
    local w = self.pose_pending
    self.pose_pending = nil
    if up and w then
        self:setQuestGiverAnimation(w[1], w[2], w[3])
    end
end

local function poseMove(self, state)
    local pose = PKG.POSES[self.pose]
    local up = state == "rising"
    self.pose_state = state
    self.pose_at = GetTime()
    self.pose_token = (self.pose_token or 0) + 1
    self.anim_playing, self.wait_talk, self.in_gap, self.talk_queue = false, nil, false, nil
    self.talk_token = (self.talk_token or 0) + 1
    self:StopWaiting()
    local anim = up and pose.up or pose.down
    if self:HasAnimation(anim) then
        self:SetAnimation(anim)
    else
        self:SetAnimation(up and emotes.Idle or self.pose_anim)
    end
    self.poseFrame = self.poseFrame or CreateFrame("Frame", nil, self)
    self.poseFrame:SetScript("OnUpdate", function(_, elapsed)
        local step = (elapsed or 0) / POSE_GLIDE
        self.pose_k = math.max(0, math.min(1, self.pose_k + (up and step or -step)))
        placePose(self)
    end)
    local token = self.pose_token
    C_Timer.After(POSE_CAP, function()
        if self.pose_token == token and self.is_loaded then
            poseArrived(self)
        end
    end)
end

-- A page came up. True: they're not on their feet yet, the talk waits (or stays silent).
function QuestGiverMixin:PoseTalk(count, qString, n)
    if not self.pose_state then
        return false
    end
    if PKG.POSES[self.pose].stay then
        return true
    end
    self.pose_last = n >= count
    self.pose_token = self.pose_state == "up" and (self.pose_token or 0) + 1 or self.pose_token -- stay up a while longer
    if self.pose_state == "up" then
        return false
    end
    local said = qString[n]:gsub("<[^>]*>", "")
    if not said:find("%w") and not said:find("[\128-\255]") then
        return true -- only stage directions: nothing said yet
    end
    self.pose_pending = { count, qString, n }
    if self.pose_state ~= "rising" then
        poseMove(self, "rising")
    end
    return true
end

-- Done talking. True: they're settling back down, so no idle gestures.
function QuestGiverMixin:PoseRest()
    if self.pose_state ~= "up" or not self.pose_last then
        return false
    end
    self.pose_token = (self.pose_token or 0) + 1
    local token = self.pose_token
    C_Timer.After(POSE_REST, function()
        if self.pose_token == token and self.pose_state == "up" and self.is_loaded then
            poseMove(self, "lowering")
        end
    end)
    return true
end

-- Your own size for an NPC (1.6.8, /iq size): percent of the normal size, and a nudge right
-- and up. By NPC ID and per character, since how tall you stand here depends on your race.
-- Always read through here, so a broken saved table can't break the model.
PKG.SIZE_MIN, PKG.SIZE_MAX, PKG.SIZE_NUDGE = 30, 300, 2000

local function within(v, low, high, default)
    if type(v) ~= "number" or v ~= v then
        return default
    end
    return math.max(low, math.min(high, v))
end

-- The size without one of your own: normal for nearly everyone, see TALL_SIZES (1.6.9).
function PKG.DefaultSize(id)
    local pct = 100
    if type(id) == "number" and not PKG.Hidden(id) and PKG.TALL_SIZES[id] and UnitRace then
        local _, race = UnitRace("player")
        if race ~= nil and not PKG.Hidden(race) and not PKG.SHORT_RACES[race] then
            pct = PKG.TALL_SIZES[id]
        end
    end
    return { pct = pct, x = 0, z = 0 }
end

function PKG.NpcSize(id)
    local usual = PKG.DefaultSize(id)
    local all = type(IMMERSIONQUEST_CHAR_DB) == "table" and IMMERSIONQUEST_CHAR_DB.NpcSize
    local mine = type(all) == "table" and id and id ~= 0 and all[id]
    if type(mine) ~= "table" then
        return usual
    end
    local n = PKG.SIZE_NUDGE
    return { pct = within(mine.pct, PKG.SIZE_MIN, PKG.SIZE_MAX, usual.pct), x = within(mine.x, -n, n, 0), z = within(mine.z, -n, n, 0) }
end

-- Where the model belongs right now, pose and your size included.
function QuestGiverMixin:Place()
    if self.pose_state then
        placePose(self)
    else
        self:SetViewTranslation(self.base.x + self.size.x, self.base.z + self.size.z)
    end
end

-- The saved size changed while they're on screen. Worked out from the normal size every
-- time, so it never adds up, and whatever they're doing goes on.
function QuestGiverMixin:ApplySize()
    if not self.is_loaded or not self.base then
        return -- OnModelLoaded reads it
    end
    local old, new = self.size, PKG.NpcSize(self.creature_id)
    self.size = new
    if self.pose_state then
        for _, p in ipairs({ self.pose_up, self.pose_down }) do
            p.x, p.z = p.x + new.x - old.x, p.z + new.z - old.z
        end
    end
    self.want_scale = self.base.sf * new.pct / 100
    self:SetModelScale(self.want_scale)
    self:Place()
end

-- The same check as your character's (1.4.22): put the size back if something changed it.
function QuestGiverMixin:Reassert()
    if not self.is_loaded or not self.want_scale or not self.GetModelScale then
        return false
    end
    local ok, cur = PKG.Try("checking the NPC's size", self.GetModelScale, self)
    if not ok or PKG.Hidden(cur) or type(cur) ~= "number" or math.abs(cur - self.want_scale) <= 0.01 then
        return false
    end
    self:SetModelScale(self.want_scale)
    self:Place()
    return true
end

-- Set before the model loads; on a loaded one it takes effect right away.
function QuestGiverMixin:SetPose(pose, again)
    if self.pose == pose and not again then
        return
    end
    self.pose = pose
    if self.is_loaded then
        self.anim_playing = false
        self.talk_queue = nil
        self.in_gap = false
        self.talk_token = (self.talk_token or 0) + 1
        self:StopWaiting()
        self:OnModelLoaded()
    end
end

function QuestGiverMixin:SetQuestUnit(creature_id, display_id)
    self.is_clear = false

    -- SetCreature/SetUnit will immediately call OnModelLoaded if there
    -- is no load delay, BEFORE completing execution here
    if creature_id ~= nil then
        self.creature_id = creature_id
        self:SetCreature(creature_id, display_id or 0)
        return true
    else
        -- we do it this way to get equipped weapon; otherwise we could just set by creature ID
        local unit = PKG.NpcUnit()
        self.creature_id = getCreatureID(unit)
        if self.creature_id and PKG.DID_OVERRIDE[self.creature_id] then
            self:SetCreature(self.creature_id, PKG.DID_OVERRIDE[self.creature_id] or 0)
            return true
        end
        local did_set_unit = self:SetUnit(unit)
        if not did_set_unit then
            self.creature_id = 0
        end
        return did_set_unit
    end
end

function QuestGiverMixin:OnModelLoaded()
    if self.is_clear then
        return
    end
    local fileID = self.file_id ~= nil and self.file_id or self:GetModelFileID()
    local tweaks = nil
    local tweak_opts = nil
    local creatureID = self.creature_id

    local z = 50
    local x = -100
    local p = 0.0
    local f = -0.5

    local c_tweaks = creatureID and npc_tweaks[creatureID]
    local m_tweaks = fileID and model_tweaks[fileID]
    if c_tweaks ~= nil and type(c_tweaks) ~= 'table' and m_tweaks and type(m_tweaks) == 'table' then
        -- the creature's scalar sf with the rest of the model's tweaks. A copy (1.6.8):
        -- writing it into the model's own table changed everyone else with that model
        tweaks = {}
        for k, v in pairs(m_tweaks) do
            tweaks[k] = v
        end
        tweaks.sf = c_tweaks
    elseif c_tweaks then
        tweaks = c_tweaks
    elseif m_tweaks then
        tweaks = m_tweaks
    end
    if tweaks ~= nil and type(tweaks) == 'table' then
        tweak_opts = tweaks
    end
    local mod_sf = -20 -- default if not changed results in sf of 0.8
    if tweak_opts ~= nil then
        if tweak_opts['sf'] ~= nil then
            mod_sf = tweak_opts['sf']
        end
    elseif tweaks ~= nil then
        mod_sf = tweaks
    end
    local sf = 1.0 + (mod_sf/100)

    self.idle_anim = emotes.Idle
    self.wait_talk = nil
    PKG.BlendAnims(self)

    if tweak_opts ~= nil then
        if tweak_opts.x then
            x = x + tweak_opts.x
        end
        if tweak_opts.z then
            z = z + tweak_opts.z
        end
        if tweak_opts.p ~= nil then
            p = tweak_opts.p
        end
        if tweak_opts.f ~= nil then
            f = tweak_opts.f
        end
        if tweak_opts.ia ~= nil then
            self.idle_anim = tweak_opts.ia
        end
        if tweak_opts.ik ~= nil then
            self.idle_kit = tweak_opts.ik
        end
        if tweak_opts.hk ~= nil then
            self.half_kits = tweak_opts.hk
        end
    end

    -- your own size and place for them, on top of the normal ones (1.6.8)
    self.base = { sf = sf, x = x, z = z }
    self.size = PKG.NpcSize(creatureID)
    sf = sf * self.size.pct / 100
    x, z = x + self.size.x, z + self.size.z
    self.want_scale = sf

    -- lying, sitting or kneeling: start in that pose (they get up to talk, see PoseTalk)
    local pose = self.pose and PKG.POSES[self.pose]
    local pose_anim
    for _, a in ipairs(pose and pose.anims or {}) do
        if self:HasAnimation(a) then
            pose_anim = a
            break
        end
    end
    self.pose_state, self.pose_pending = nil, nil
    self.pose_token = (self.pose_token or 0) + 1
    if self.poseFrame then
        self.poseFrame:SetScript("OnUpdate", nil)
    end
    if pose_anim then
        local n = type(IMMERSIONQUEST_DB) == "table" and type(IMMERSIONQUEST_DB.PoseNudge) == "table"
            and IMMERSIONQUEST_DB.PoseNudge[self.pose] or {}
        self.pose_state, self.pose_k, self.pose_anim = "down", 0, pose_anim
        self.pose_up = { x = x, z = z, f = f, p = p }
        self.idle_anim, self.idle_kit, self.half_kits = pose_anim, -1, false
        x = x + pose.x + (n.x or 0)
        z = z + pose.z + (n.z or 0)
        f = pose.f + (n.f or 0)
        p = 0
        self.pose_down = { x = x, z = z, f = f, p = p }
    end

    Debug("giver model - fileID:", fileID, "| creatureID:", creatureID, "| sf:", sf, "| dID:", self:GetDisplayInfo(), "| f:", f)

    self.do_anims = self.idle_anim ~= -1 and true or false
    self.rest_facing = f
    self:SetPitch(p)
    self:SetFacing(f)
    if self.idle_kit ~= -1 then
        self:PlayAnimKit(self.idle_kit, true)
    elseif self.idle_anim ~= -1 then
        self:SetAnimation(self.idle_anim)
    end
    self:SetModelScale(sf)
    self:SetViewTranslation(x, z)

    self.is_loaded = true
    self.FadeIn:Play()
    if self.walking and PKG.WalkPose then
        PKG.WalkPose(self)
    end
end

-- Back to standing after walking in (1.4.6): idle, then any talk that was waiting.
function QuestGiverMixin:WalkDone()
    if not self.is_loaded then
        return
    end
    if self.idle_kit and self.idle_kit ~= -1 then
        self:PlayAnimKit(self.idle_kit, true)
    elseif self.idle_anim and self.idle_anim ~= -1 then
        self:SetAnimation(self.idle_anim)
    end
    self.anim_playing = false
    local w = self.walk_pending
    self.walk_pending = nil
    if w then
        self:setQuestGiverAnimation(w[1], w[2], w[3])
    end
end

function QuestGiverMixin:SetBoardUnit(board_type, map_id)
    self.is_clear = false
    self.do_anims = false
    local board_id = board_types[board_type]
    if board_id ~= nil then
        if type(board_id) == "table" then
            if map_id and board_id[map_id] then
                return self:SetQuestUnit(board_id[map_id])
            else
                self.file_id = board_types["genericplayerchoice"]
            end
        else
            self.file_id = board_id
        end
    else
        self.file_id = board_types["genericplayerchoice"]
    end
    self:SetModel(self.file_id)
    return true
end

function QuestGiverMixin:SetModelUnit(file_id)
    self.is_clear = false
    self.do_anims = false
    self.file_id = file_id
    self:SetModel(self.file_id)
end

function QuestGiverMixin:SetupModel()
    self:ClearAll()
    self:SetFacingLeft(true)
end

function QuestGiverMixin:OnHide()
    self:ClearAll()
end

function QuestGiverMixin:ClearAll()
    self.creature_id = 0
    self.pose, self.pose_state, self.pose_pending = nil, nil, nil
    self.pose_token = (self.pose_token or 0) + 1
    if self.poseFrame then
        self.poseFrame:SetScript("OnUpdate", nil)
    end
    self.file_id = nil
    self.do_anims = false
    self.idle_anim = emotes.Idle
    self.idle_kit = -1
    self.half_kits = false
    self.anim_next = -1
    self.anim_playing = false
    self.talk_queue = nil
    self.wait_talk = nil
    self.in_gap = false
    self.talk_token = (self.talk_token or 0) + 1
    self:StopWaiting()
    self.is_clear = true
    self.is_loaded = false
    self.base, self.size, self.want_scale = nil, nil, nil

    self:SetUnit("none")
    self:SetAlpha(0)

    self:SetFacing(0)
    self:SetPitch(0)
    self:SetModelScale(1.0)
    self:ClearTransform()
end
