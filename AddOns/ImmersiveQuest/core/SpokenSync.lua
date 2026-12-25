-- ImmersiveQuest: turn the dialogue pages in time with Spoken's voice.
-- New in ImmersiveQuest, written from scratch against Spoken's API (docs/spoken/API.md in
-- github.com/rusty-key/spoken-wow): GetCaption, SplitCaption, RegisterCallback, and WordMarks
-- when that Spoken has it. Without Spoken this does nothing.
local _, PKG = ...
local Debug = PKG.Debug

local Sync = {}
PKG.SpokenSync = Sync

Sync.TICK = 0.05        -- how often we look at where the voice is
Sync.LOOKAHEAD = 6      -- our own matcher: words a caption word may skip to find its match
Sync.MIN_SHARE = 0.6    -- below this share of the voice's words found on our pages, it's another line

local function spoken()
    local S = _G.Spoken
    if type(S) ~= "table" or type(S.GetCaption) ~= "function" or type(S.SplitCaption) ~= "function" then
        return nil
    end
    if S.IsCompatible and not S:IsCompatible(1) then
        return nil
    end
    return S
end
Sync.GetSpoken = spoken

-- A word as compared: lower case, no punctuation, nil for escapes and pure punctuation.
local function key(text)
    if type(text) ~= "string" or text:find("|", 1, true) then
        return nil
    end
    local k = text:lower():gsub("%p", "")
    if k == "" then
        return nil
    end
    return k
end
Sync.Key = key

-- A text's words with their places in it (first and last byte).
function Sync.Words(text)
    local out = {}
    for first, word, after in text:gmatch("()(%S+)()") do
        out[#out + 1] = { text = word, first = first, last = after - 1 }
    end
    return out
end

-- Our own matcher, for a Spoken without WordMarks. Walks the voice's words through the
-- pages' words in order; each may skip a few of ours (a name, a word that differs).
-- Returns map[i] = { p = page, w = word on it } for the voice words found, or nil when it isn't our text.
function Sync.Match(words, paragraphs)
    local tokens = {}
    for p, para in ipairs(paragraphs) do
        for wi, w in ipairs(para.words) do
            tokens[#tokens + 1] = { p = p, w = wi, key = key(w.text) }
        end
    end
    local map, found, counted, nextTok = {}, 0, 0, 1
    for i, w in ipairs(words) do
        local k = key(w.text)
        if k then
            counted = counted + 1
            for t = nextTok, math.min(#tokens, nextTok + Sync.LOOKAHEAD) do
                if tokens[t].key == k then
                    map[i] = { p = tokens[t].p, w = tokens[t].w }
                    found = found + 1
                    nextTok = t + 1
                    break
                end
            end
        end
    end
    if found == 0 or found < math.min(3, counted) or found < counted * Sync.MIN_SHARE then
        return nil
    end
    return map
end

local function buildMap(S, caption, pages)
    local marks = S.WordMarks and S:WordMarks()
    local paragraphs = {}
    for i, text in ipairs(pages) do
        local words = S:SplitCaption(text) or {}
        if marks and marks.MarkLinks then
            words = marks.MarkLinks(text, words)
        end
        paragraphs[i] = { text = text, words = words }
    end
    if marks and type(marks.Align) == "function" then
        local ok, map = PKG.Try("following Spoken's voice", marks.Align, caption.words, paragraphs)
        if ok then
            return map
        end
        Debug("spoken: WordMarks.Align failed, using our matcher")
    end
    return Sync.Match(caption.words, paragraphs)
end

-- The page the voice is on: the page of the word being read, or of the last word before it we found.
function Sync.PageFor(map, index)
    if not map or not index then
        return nil
    end
    for i = index, 1, -1 do
        if map[i] then
            return map[i].p
        end
    end
    return nil
end

local SYNC_STATES = { GOSSIP = true, OFFER = true, PROGRESS = true, COMPLETE = true }

-- One look at the voice. qv is the window.
function Sync.Tick(qv)
    if not qv:IsShown() or not PKG.Settings.Get("SpokenSync") or not SYNC_STATES[qv.questState] then
        return
    end
    local S = spoken()
    if not S then
        return
    end
    Sync.Listen(qv, S)
    local caption = S:GetCaption()
    if not (caption and caption.speaking and caption.clip and caption.words and caption.activeWord) then
        if not (caption and caption.speaking) then
            PKG.Parchment.Plain(qv)
        end
        return
    end
    if S.IsPaused and S:IsPaused() then
        return
    end
    local pages = qv.questString
    if not pages or #pages == 0 then
        return
    end

    local text = table.concat(pages, "\n")
    local st = qv.spokenState
    if not st or st.clip ~= caption.clip or st.text ~= text then
        st = { clip = caption.clip, text = text, map = buildMap(S, caption, pages) }
        qv.spokenState = st
        Debug("spoken: matched", st.map and "yes" or "no", "pages:", #pages)
    end
    if not st.map then
        return
    end

    local target = Sync.PageFor(st.map, caption.activeWord)
    if not target or target > #pages then
        return
    end
    Sync.Turn(qv, target)
    PKG.Parchment.Follow(qv, st, caption)
end

function Sync.Turn(qv, target)
    -- the player turned to this page themselves: leave it until the voice gets here
    if qv.spokenHold then
        if target == qv.spokenHold then
            qv.spokenHold = nil
        end
        return
    end
    if target ~= qv.questStringInt then
        qv:gotoPage(target)
    end
end

-- The player clicked or pressed a key to turn the page.
function Sync.ManualTurn(qv)
    qv.spokenHold = qv.questStringInt
end

-- A new dialog: start following again.
function Sync.Reset(qv)
    qv.spokenHold = nil
    qv.spokenState = nil
end

function Sync.Attach(qv)
    local driver = CreateFrame("Frame", nil, qv)
    local since = 0
    driver:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < Sync.TICK then
            return
        end
        since = 0
        Sync.Tick(qv)
    end)
    qv.spokenDriver = driver
end

-- Once Spoken is there (it can load after us), drop an old match as soon as a new line starts.
function Sync.Listen(qv, S)
    if Sync.listening or type(S.RegisterCallback) ~= "function" then
        return
    end
    Sync.listening = true
    PKG.Try("following Spoken's voice", S.RegisterCallback, S, "CLIP_STARTED", function()
        qv.spokenState = nil
    end)
end

-- 1.4.16 (LUCRYN): Spoken pins its speaker (mute this NPC) and Listen buttons to the corner
-- of Blizzard's own gossip and quest frames. Ours mutes those frames but doesn't move
-- them, so the buttons floated over the black part of our window. While our window is up
-- they sit in its top left corner instead (the window's own top left, or the screen's in
-- full screen), and Spoken's own placing is left alone for everything else. Spoken's own
-- buttons are only moved, never changed or copied.
function PKG.SpokenDock()
    local V = _G.VoiceOver
    local D = type(V) == "table" and rawget(V, "DialogPlayButton")
    local qv = _G.ImmersiveQuestFrame
    if type(D) ~= "table" or not qv or not qv:IsShown() then
        return
    end
    local full = PKG.Settings.Get("FullScreen") and true or false
    local anchor, x, y = qv.container, 40, -14
    if full then
        anchor, x, y = UIParent, 24, -24
    end
    local mute, play = D.muteButton, D.button
    local nextX = x
    local sc = full and 1.6 or 1 -- Spoken's buttons are small next to a full screen window
    for _, b in ipairs({ mute, play }) do
        if b and b.IsShown and b:IsShown() then
            if b.SetScale then
                b:SetScale(sc)
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", anchor, "TOPLEFT", nextX / sc, y / sc)
            if b.SetFrameStrata then
                b:SetFrameStrata("FULLSCREEN_DIALOG")
            end
            nextX = nextX + ((b:GetWidth() or 24) + 4) * sc
            if qv.chromeKeep then
                qv:chromeHook(b)
                qv:chromeKeep(b)
            end
        end
    end
end

-- Spoken re-places its buttons on every refresh; follow it each time.
function PKG.SpokenDockHook()
    local V = _G.VoiceOver
    local D = type(V) == "table" and rawget(V, "DialogPlayButton")
    if type(D) ~= "table" or D.iqDocked then
        return
    end
    D.iqDocked = true
    for _, name in ipairs({ "Position", "PositionMute", "Refresh", "RefreshMute" }) do
        local orig = D[name]
        if type(orig) == "function" then
            D[name] = function(...)
                local r1, r2 = orig(...)
                PKG.Try("moving Spoken's buttons", PKG.SpokenDock)
                return r1, r2
            end
        end
    end
end
