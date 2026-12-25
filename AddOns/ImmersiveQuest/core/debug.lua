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
