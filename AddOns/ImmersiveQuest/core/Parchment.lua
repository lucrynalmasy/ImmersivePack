-- ImmersiveQuest: the parchment (1.6.0, LUCRYN's idea). When there's no NPC to talk to (an
-- item, a sign, a quest that starts by itself), the quest's own text is written on a
-- parchment that unrolls across from your character. With Spoken reading it, the word
-- being read is red, what's read is dark ink and the rest waits, faded. At the end the
-- parchment shrinks to the right and Accept, the rewards or the choices take the middle.
-- Our own code and art. The pages work like every other text: the window's page list
-- (questString) holds one entry per sheet plus an empty last one, "put aside", so clicks,
-- Space, Backspace, Skip and the voice need nothing special.
local _, PKG = ...

local Parchment = {}
PKG.Parchment = Parchment

-- sizes and places in the window's container (950 x 474)
local W, H = 314, 299 -- the sheet
local ROLL_W, ROLL_H = 345, 41 -- its rolled ends
local BIG = { scale = 1, x = 580, y = 66 } -- middle and top while reading
local SMALL = { scale = 0.58, x = 820, y = 120 } -- put aside
local MARGIN = 36 -- left and right of the text
local TITLE_Y, RULE_Y, FIRST_Y, NEXT_Y, BOTTOM = 34, 64, 76, 34, 26
local TITLE_SIZE = 18
local SEAL, SEAL_Y = 50, 28 -- its size, and how far above the sheet's end
local WAIT, UNROLL, REROLL, MOVE, INK = 0.3, 0.7, 0.4, 0.45, 0.3 -- seconds
local ART = "Interface/AddOns/ImmersiveQuest/textures/uistuff/"

local DARK, RED, FADED = "ff341e0e", "ffa81c14", "ff806038"
Parchment.COLORS = { dark = DARK, red = RED, faded = FADED }

local function clamp(v)
    return math.max(0, math.min(1, v))
end

local function ease(v)
    return 1 - (1 - clamp(v)) ^ 3
end

local function setFont(fs, object, size)
    local file, flags
    local o = _G[object]
    if type(o) == "table" and o.GetFont then
        file, _, flags = o:GetFont()
    end
    if not file then
        file, _, flags = fs:GetFont()
    end
    if file then
        fs:SetFont(file, size, flags or "")
    end
end

-- The text's size: a bit smaller in full screen, where the whole window is scaled up,
-- times the "Talk Text Size" setting (it is the talk text, just written down).
function Parchment.TextSize()
    local full = PKG.Settings.Get("FullScreen")
    return (full and 11 or 12) * (tonumber(PKG.Settings.Get("TalkSize")) or 1)
end

local function create(qv)
    local f = CreateFrame("Frame", nil, qv.container)
    f:Hide()
    f:SetFrameLevel(6) -- over the scene and its dark edges, under the choices and rewards
    f:SetSize(ROLL_W, H + ROLL_H)
    f.shadow = f:CreateTexture(nil, "BACKGROUND")
    f.shadow:SetTexture(ART .. "panel_soft.png")
    f.shadow:SetVertexColor(0, 0, 0)
    f.shadow:SetAlpha(0.7)
    f.body = f:CreateTexture(nil, "BORDER")
    f.body:SetTexture(ART .. "scroll_body.png")
    f.body:SetWidth(W)
    f.body:SetPoint("TOP", f, "TOP", 0, -ROLL_H / 2)
    f.shadow:SetPoint("TOPLEFT", f.body, "TOPLEFT", -26, 26)
    f.shadow:SetPoint("BOTTOMRIGHT", f.body, "BOTTOMRIGHT", 30, -34)
    for _, side in ipairs({ "TOP", "BOTTOM" }) do
        local r = f:CreateTexture(nil, "OVERLAY")
        r:SetTexture(ART .. "scroll_roll.png")
        r:SetSize(ROLL_W, ROLL_H)
        r:SetPoint("CENTER", f.body, side, 0, 0)
        r:SetVertexColor(0.94, 0.92, 0.9)
        f["roll" .. side] = r
    end
    f.body:SetVertexColor(0.94, 0.92, 0.9)

    -- the writing sits on its own frame, so it can fade in once the sheet is open
    local ink = CreateFrame("Frame", nil, f)
    ink:SetPoint("TOP", f, "TOP", 0, -ROLL_H / 2)
    ink:SetSize(W, H)
    f.ink = ink
    f.title = ink:CreateFontString(nil, "ARTWORK", "ImmersiveQuestDialogFont")
    f.title:SetPoint("TOP", ink, "TOP", 0, -TITLE_Y)
    f.title:SetWidth(W - MARGIN * 2)
    f.title:SetHeight(RULE_Y - TITLE_Y)
    f.title:SetJustifyV("MIDDLE")
    f.title:SetTextColor(0.36, 0.1, 0.06)
    f.title:SetShadowColor(0, 0, 0, 0)
    f.rule = ink:CreateTexture(nil, "ARTWORK")
    f.rule:SetColorTexture(0.31, 0.2, 0.09, 0.65)
    f.rule:SetSize(150, 1)
    f.rule:SetPoint("TOP", ink, "TOP", 0, -RULE_Y)
    f.text = ink:CreateFontString(nil, "ARTWORK", "ImmersiveQuestDialogFont")
    f.text:SetWidth(W - MARGIN * 2)
    f.text:SetJustifyH("LEFT")
    f.text:SetJustifyV("TOP")
    f.text:SetTextColor(0.204, 0.118, 0.055)
    f.text:SetShadowColor(0, 0, 0, 0)
    f.text:SetSpacing(2)
    f.seal = ink:CreateTexture(nil, "OVERLAY")
    f.seal:SetTexture(ART .. "scroll_seal.png")
    f.seal:SetSize(SEAL, SEAL)
    f.seal:SetPoint("BOTTOMRIGHT", ink, "BOTTOMRIGHT", -34, SEAL_Y)
    -- never shown: measures text while the sheets are laid out
    f.ruler = ink:CreateFontString(nil, "ARTWORK", "ImmersiveQuestDialogFont")
    f.ruler:SetWidth(W - MARGIN * 2)
    f.ruler:SetSpacing(2)
    f.ruler:SetPoint("TOP", ink, "TOP")
    f.ruler:SetAlpha(0) -- see-through, not hidden: a hidden text may not be measured
    qv.parchment = f
    return f
end

function Parchment.Active(qv)
    return qv.parchment ~= nil and qv.parchment.on == true
end

-- Laying out ------------------------------------------------------------------

local function height(f, text)
    f.ruler:SetText(text)
    local h = f.ruler.GetStringHeight and f.ruler:GetStringHeight()
    if type(h) ~= "number" or PKG.Hidden(h) or h <= 0 then
        -- the client can't say: a careful guess
        local perLine = (W - MARGIN * 2) / (f.size * 0.52)
        h = math.ceil(#text / perLine + 0.5) * (f.size * 1.2 + 2)
    end
    return h
end

-- A sentence too long for a sheet of its own is cut between words.
local function pieces(f, lines, room)
    local out = {}
    for _, line in ipairs(lines) do
        while height(f, line) > room do
            local fit
            for at in line:gmatch("()%s") do
                if height(f, line:sub(1, at - 1)) > room then
                    break
                end
                fit = at
            end
            if not fit or fit <= 1 then
                break -- one endless word: let it run over
            end
            out[#out + 1] = line:sub(1, fit - 1)
            line = line:sub(fit + 1)
        end
        out[#out + 1] = line
    end
    return out
end

-- Fills sheets with whole sentences, keeping the quest's paragraphs. The first sheet has
-- the title on it. Returns { { text, from } }: from = the first piece on that sheet.
local function layout(f, lines, breaks)
    local first, rest = H - FIRST_Y - BOTTOM, H - NEXT_Y - BOTTOM
    local list = pieces(f, lines, first)
    local sheets, cur = {}, nil
    for i, line in ipairs(list) do
        local sep = (i > 1 and breaks and breaks[list[i - 1]]) and "\n\n" or " "
        local with = cur and (cur.text .. sep .. line)
        if with and height(f, with) <= (#sheets == 1 and first or rest) then
            cur.text = with
        else
            cur = { text = line, from = i }
            sheets[#sheets + 1] = cur
        end
    end
    f.sealFits = height(f, cur.text) <= (#sheets == 1 and first or rest) - (SEAL + SEAL_Y - BOTTOM)
    return sheets
end

local function blank(lines)
    for _, l in ipairs(lines or {}) do
        if l:find("%S") then
            return false
        end
    end
    return true
end

-- The page list the window works with: the sheets, then "put aside".
local function pageList(sheets)
    local t = {}
    for i, sh in ipairs(sheets) do
        t[i] = sh.text
    end
    t[#t + 1] = ""
    return t
end

local function build(qv)
    local f = qv.parchment
    f.size = Parchment.TextSize()
    setFont(f.text, "QuestFont", f.size)
    setFont(f.ruler, "QuestFont", f.size)
    f.sheets = layout(f, f.lines, f.breaks)
    f.ruler:SetText("")
end

-- The title on one line: a long one gets smaller.
local function writeTitle(f, text)
    local room = W - MARGIN * 2
    f.title:SetWidth(0)
    f.title:SetText(text)
    for size = TITLE_SIZE, 11, -1 do
        setFont(f.title, "QuestTitleFont", size)
        local w = f.title:GetStringWidth()
        if type(w) ~= "number" or w <= room then
            break
        end
    end
    f.title:SetWidth(room)
end

-- Drawing ---------------------------------------------------------------------

local function place(f)
    local k = f.aside or 0
    local s = BIG.scale + (SMALL.scale - BIG.scale) * k
    local x = BIG.x + (SMALL.x - BIG.x) * k
    local y = BIG.y + (SMALL.y - BIG.y) * k
    f:SetScale(s)
    f:ClearAllPoints()
    f:SetPoint("TOP", f:GetParent(), "TOPLEFT", x / s, -y / s)
end

local function unroll(f, k)
    k = math.max(0.02, math.min(1, k))
    f.body:SetHeight(H * k)
    f.body:SetTexCoord(0, 1, 0, k) -- uncovered from the top, not stretched
end

local function step(qv, f, elapsed)
    f.t = f.t + elapsed
    local k = clamp(f.t / f.openTime)
    unroll(f, f.openFrom + (1 - f.openFrom) * ease(k))
    f.ink:SetAlpha(clamp((f.t - f.openTime * 0.6) / INK))
    if f.alpha < 1 then
        f.alpha = clamp(f.alpha + elapsed / WAIT)
        f:SetAlpha(f.alpha)
    end
    if f.move < 1 then
        f.move = clamp(f.move + elapsed / MOVE)
        f.aside = f.moveFrom + (f.moveTo - f.moveFrom) * ease(f.move)
        place(f)
        -- the title is on the sheet; the window's own comes back when it's put aside
        qv.container.floaty.title:SetAlpha(f.aside)
    end
    if k >= 1 and f.alpha >= 1 and f.move >= 1 and f.t >= f.openTime * 0.6 + INK then
        f:SetScript("OnUpdate", nil)
    end
end

local function animate(qv, f)
    f:SetScript("OnUpdate", function(_, elapsed)
        step(qv, f, elapsed or 0)
    end)
end

local function open(f, from, time, delay)
    f.t = -(delay or 0)
    f.openFrom, f.openTime = from, time
    unroll(f, from)
    f.ink:SetAlpha(0)
end

local function moveTo(qv, f, to)
    if f.moveTo == to then
        return
    end
    f.moveFrom, f.moveTo, f.move = f.aside or 0, to, 0
    animate(qv, f)
end

-- Text ink: lit = { first, last } bytes of the word being read, or nil for plain ink.
local function write(f, lit)
    local text = f.sheets[f.sheet].text
    if not lit then
        f.text:SetText(text)
        return
    end
    local before, word, after = text:sub(1, lit.first - 1), text:sub(lit.first, lit.last), text:sub(lit.last + 1)
    f.text:SetText(before .. "|c" .. RED .. word .. "|r" .. (after ~= "" and ("|c" .. FADED .. after .. "|r") or ""))
end

local function showSheet(qv, f, n)
    f.sheet = n
    f.lit = nil
    writeTitle(f, qv:titleText() or "")
    f.title:SetShown(n == 1)
    f.rule:SetShown(n == 1)
    f.text:ClearAllPoints()
    f.text:SetPoint("TOP", f.ink, "TOP", 0, -(n == 1 and FIRST_Y or NEXT_Y))
    f.seal:SetShown(n == #f.sheets and f.sealFits)
    write(f)
end

-- The window's side -----------------------------------------------------------

-- A text is about to be shown. Takes it over when your character is reading; lines is
-- the usual list of sentences, breaks marks the ones that end a paragraph.
function Parchment.Begin(qv)
    local lines = qv.questString
    if not qv.reading or PKG.Settings.Get("ReadScroll") == false or blank(lines) then
        Parchment.Close(qv)
        return false
    end
    local f = qv.parchment or create(qv)
    f.lines, f.breaks = {}, lines.breaks
    for i, l in ipairs(lines) do
        f.lines[i] = l
    end
    build(qv)
    qv.questString = pageList(f.sheets)
    qv.questStringInt = 0
    f.on = true
    f.sheet, f.aside, f.moveTo, f.move, f.alpha = nil, 0, 0, 1, 0
    f:SetAlpha(0)
    qv.container.floaty.title:SetAlpha(0)
    qv.container.dialog.text:SetText("")
    place(f)
    f:Show()
    return true
end

-- Page n of the window's list came up. True if the parchment shows it.
function Parchment.Page(qv, n)
    local f = qv.parchment
    if not Parchment.Active(qv) then
        return false
    end
    qv.container.dialog.text:SetText("")
    if n > #f.sheets then
        if not f.sheet then
            showSheet(qv, f, #f.sheets)
            open(f, 1, 0.01)
        end
        f.lit = nil
        write(f)
        moveTo(qv, f, 1)
        animate(qv, f)
        return true
    end
    -- objectives of a quest in progress wait until you've read it
    qv.container.summary:Hide()
    if f.sheet ~= n then
        local fresh = f.sheet == nil
        showSheet(qv, f, n)
        if fresh then
            open(f, 0, UNROLL, WAIT)
        else
            open(f, 0.1, REROLL)
        end
        animate(qv, f)
    end
    moveTo(qv, f, 0)
    return true
end

-- The text size or the window's mode changed: lay it out again, on the same place.
function Parchment.Refit(qv)
    local f = qv.parchment
    if not Parchment.Active(qv) or f.size == Parchment.TextSize() then
        return
    end
    local aside = (qv.questStringInt or 0) > #f.sheets
    local at = f.sheets[f.sheet or 1].from
    build(qv)
    local n = 1
    for i, sh in ipairs(f.sheets) do
        if sh.from <= at then
            n = i
        end
    end
    if aside then
        n = #f.sheets
    end
    qv.questString = pageList(f.sheets)
    qv.questStringInt = aside and #qv.questString or n
    showSheet(qv, f, n)
end

function Parchment.Close(qv)
    local f = qv.parchment
    if not f or not f.on then
        return
    end
    f.on = false
    f:SetScript("OnUpdate", nil)
    f:Hide()
    qv.container.floaty.title:SetAlpha(1)
end

-- The setting was switched while a text is up: show the same text the other way.
function Parchment.Toggle(qv, on)
    local f = qv.parchment
    if on then
        if qv.reading and qv:IsShown() and not Parchment.Active(qv) and Parchment.Begin(qv) then
            qv:hideEnd()
            qv:nextGossip(true)
        end
    elseif Parchment.Active(qv) then
        Parchment.Close(qv)
        qv.questString = f.lines
        qv.questStringInt = 0
        qv:hideEnd()
        qv:nextGossip(true)
    end
end

-- Spoken ----------------------------------------------------------------------

-- The voice is on word i of its line; map leads to our sheets' words. Only the sheet the
-- voice is on is marked: any other is plain ink, so you can read ahead.
function Parchment.Follow(qv, st, caption)
    local f = qv.parchment
    if not Parchment.Active(qv) or not f.sheet then
        return
    end
    if not st.ink then
        local paras = {}
        for i, sh in ipairs(f.sheets) do
            paras[i] = { words = PKG.SpokenSync.Words(sh.text) }
        end
        st.ink = { map = PKG.SpokenSync.Match(caption.words, paras) or {}, paras = paras }
    end
    local hit
    if caption.highlight ~= false then
        for i = caption.activeWord, 1, -1 do
            hit = st.ink.map[i]
            if hit then
                break
            end
        end
    end
    local word = hit and hit.p == f.sheet and (qv.questStringInt or 0) <= #f.sheets
        and st.ink.paras[hit.p].words[hit.w] or nil
    if word ~= f.lit then
        f.lit = word
        write(f, word)
    end
end

-- The voice stopped: everything back to plain ink.
function Parchment.Plain(qv)
    local f = qv.parchment
    if Parchment.Active(qv) and f.lit and f.sheet then
        f.lit = nil
        write(f)
    end
end
