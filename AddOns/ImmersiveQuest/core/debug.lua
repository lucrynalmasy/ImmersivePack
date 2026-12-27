-- Modified by LUCRYN for ImmersiveQuest (2026): renamed from StoryQuest, see CHANGES.md.
-- Original: StoryQuest by nezroy, Apache License 2.0 (see LICENSE).
local _, PKG = ...

local D = DLAPI

local function Debug(...)
    local msg = ""
    for i = 1, select("#", ...) do
        local arg = select(i, ...)
        msg = msg .. tostring(arg) .. " "
    end
    D.DebugLog("ImmersiveQuest", "%s", msg)
end

local function Trace()
    D.DebugLog("SQTrace", "%s", "------------------------- Trace -------------------------")
    for i,v in ipairs({("\n"):split(debugstack(2))}) do
        if v ~= "" then
            D.DebugLog("SQTrace", "%d: %s", i, v)
        end
    end
    D.DebugLog("SQTrace", "%s", "---------------------------------------------------------")
end

local function EmptyFunc()
end

if D then
    PKG.Debug = Debug
    PKG.Trace = Trace
    PKG.inDebug = true
    C_CVar.SetCVar("fstack_preferParentKeys", "0")
    Debug("debug log initialized")
else
    PKG.Debug = EmptyFunc
    PKG.Trace = EmptyFunc
    PKG.inDebug = false
end

-- ImmersiveQuest: the NPC we're talking to. "questnpc" only exists while a quest window is
-- open; for gossip (guards, vendors, innkeepers) it's "npc".
function PKG.NpcUnit()
    if UnitExists and UnitExists("questnpc") then
        return "questnpc"
    end
    return "npc"
end

-- Is it another player who's handing you this quest (1.6.10, a shared one)? Not you: quests
-- that start by themselves name you as the giver.
function PKG.IsShared()
    local unit = PKG.NpcUnit()
    local function yes(f, ...)
        if type(f) ~= "function" then
            return false
        end
        local v = f(...)
        return not PKG.Hidden(v) and v and true or false
    end
    return yes(UnitIsPlayer, unit) and not yes(UnitIsUnit, unit, "player")
end

-- Forever hides some values in instances ("secret" values). Any string work on
-- one errors, so check before touching it.
function PKG.Hidden(v)
    if v == nil then
        return false
    end
    if issecretvalue and issecretvalue(v) then
        return true
    end
    if canaccessvalue and not canaccessvalue(v) then
        return true
    end
    return false
end

-- 1.6.5 (LUCRYN: when something errored the addon recovered, but nobody saw what went
-- wrong). A real error is said in chat once, five different ones at most until a reload.
-- Normal handoffs (combat, hidden text) aren't errors and never come through here.
local MAX_REPORTS, MAX_TEXT = 5, 220
local SEALED = "a sealed value was used"
PKG.reported = { n = 0 }

-- The error as text that is safe to print. A sealed error (or one that turns into sealed
-- text) can't be read, so it gets a stand-in.
local function errorText(err)
    if PKG.Hidden(err) then
        return SEALED
    end
    local text = tostring(err)
    if type(text) ~= "string" or PKG.Hidden(text) then
        return SEALED
    end
    text = text:gsub("[\r\n]+", " ")
    if #text > MAX_TEXT then
        text = text:sub(1, MAX_TEXT):gsub("[\192-\255][\128-\191]*$", "") -- no half letters
    end
    return (text:gsub("|", "||")) -- or chat reads it as a color or link code
end

function PKG.Report(where, err)
    local ok, text = pcall(errorText, err)
    if not ok then
        text = SEALED
    end
    PKG.Debug("error in", where, "-", text)
    local told, key = PKG.reported, where .. "|" .. text
    if told[key] or told.n >= MAX_REPORTS then
        return
    end
    told[key] = true
    told.n = told.n + 1
    print("|cffe8be5cImmersiveQuest:|r error in " .. where .. ": " .. text)
end

local function settle(where, ok, ...)
    if ok then
        return true, ...
    end
    PKG.Report(where, (...))
    return false
end

-- pcall that reports. A function this client doesn't have is not an error: just false.
function PKG.Try(where, f, ...)
    if type(f) ~= "function" then
        return false
    end
    return settle(where, pcall(f, ...))
end

-- 1.6.6 (a friend got "you don't meet the requirements" once, and nobody could make it
-- happen again). For 2 seconds after you pick a quest, continue or complete one, the game's
-- red error text is written down with what we did: the last 5 in IMMERSIONQUEST_DB
-- .QuestErrors, one chat line per different error. It says what happened, never why.
local WATCH, KEEP, FOREIGN_AGE = 2, 5, 5
PKG.questTold = { n = 0 }
local watch = CreateFrame("Frame")
local watchToken = 0
local action, foreign -- our last action; the last hand-in call that wasn't ours
local ours = false

-- A value that can be saved and compared: text or a number, or "hidden", or nil.
local function plain(v)
    if PKG.Hidden(v) then
        return "hidden"
    end
    local t = type(v)
    if t == "string" or t == "number" or t == "boolean" then
        return v
    end
    return nil
end

local function save(rec)
    if type(IMMERSIONQUEST_DB) ~= "table" then
        return
    end
    local list = IMMERSIONQUEST_DB.QuestErrors
    if type(list) ~= "table" then
        list = {}
        IMMERSIONQUEST_DB.QuestErrors = list
    end
    list[#list + 1] = rec
    while #list > KEEP do
        table.remove(list, 1)
    end
end

local function show(v)
    return v == nil and "?" or errorText(v)
end

function PKG.QuestErrorLine(r)
    local line = '"' .. show(r.text) .. '" (quest ' .. show(r.quest) .. " " .. show(r.name) .. ", " .. show(r.npc)
        .. ", pressed " .. show(r.pressed) .. ", page " .. show(r.state)
    if r.saved ~= nil then
        line = line .. ", rewards to pick " .. show(r.saved) .. " shown and " .. show(r.live) .. " in the game"
    end
    if r.sent ~= nil then
        line = line .. ", sent " .. show(r.sent)
    end
    if r.other then
        line = line .. ", another addon or button called " .. show(r.other)
    end
    return line .. ", version " .. show(r.version) .. ")"
end

local function record(text, id)
    local r = {}
    for k, v in pairs(action or {}) do
        r[k] = plain(v)
    end
    r.at = nil
    r.text, r.id = plain(text), plain(id)
    r.live = PKG.Rewards and PKG.Rewards.LiveCount() or nil
    r.version = IMMERSIVEQUEST_ADDON and IMMERSIVEQUEST_ADDON.VERSION
    r.when = date and date("%Y-%m-%d %H:%M") or nil
    if foreign and GetTime() - foreign.at <= FOREIGN_AGE then
        r.other = foreign.what
    end
    save(r)
    return r
end

-- Written down without a chat line: something was off, but no error was shown.
function PKG.QuestNote(info, text)
    local keep = action
    action = info
    record(text)
    action = keep
end

watch:SetScript("OnEvent", function(_, _, id, message)
    if message == nil then -- older clients send just the text
        id, message = nil, id
    end
    local r = record(PKG.Hidden(message) and "a hidden message" or message, id)
    local told, key = PKG.questTold, tostring(r.text)
    if told[key] or told.n >= MAX_REPORTS then
        return
    end
    told[key] = true
    told.n = told.n + 1
    print("|cffe8be5cImmersiveQuest:|r the game said " .. PKG.QuestErrorLine(r))
end)

-- We're about to do something with a quest: remember what, and listen for a moment.
function PKG.QuestAction(info)
    action = info
    watchToken = watchToken + 1
    local token = watchToken
    watch:RegisterEvent("UI_ERROR_MESSAGE")
    C_Timer.After(WATCH, function()
        if token == watchToken then
            watch:UnregisterEvent("UI_ERROR_MESSAGE")
        end
    end)
end
PKG.questWatch = watch -- for the tests

-- Our own hand-in calls, so the hooks below can tell them from anyone else's.
function PKG.Ours(where, f, ...)
    ours = true
    local ok = PKG.Try(where, f, ...)
    ours = false
    return ok
end

function PKG.NoteCall(what, arg)
    if not ours then
        foreign = { what = what .. "(" .. tostring(plain(arg) or "") .. ")", at = GetTime() }
    end
end
PKG.Try("watching hand-ins", hooksecurefunc, "GetQuestReward", function(arg) PKG.NoteCall("GetQuestReward", arg) end)
PKG.Try("watching hand-ins", hooksecurefunc, "CompleteQuest", function() PKG.NoteCall("CompleteQuest") end)
