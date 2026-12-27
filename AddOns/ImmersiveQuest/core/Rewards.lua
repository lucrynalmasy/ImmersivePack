-- ImmersiveQuest (LUCRYN, 2026): our own reward panel for quest offers and turn-ins.
-- StoryQuest borrowed Blizzard's reward frame as is: plain text, and its item buttons
-- stayed muted with the rest of Blizzard's quest frame, so a reward choice couldn't be
-- clicked, and its Accept/Complete button hung under the window (off the screen in
-- full screen). This panel sits between the models with its own button.
-- 1.4.3: no boxes or red buttons. It's a soft dark fade with thin gold lines, and the
-- actions (Accept, Decline, Complete) and reward choices are numbered text rows like
-- the NPC choice list. Rows light up on mouse hover only, so nothing looks pre-picked.
local _, PKG = ...

local Rewards = {}
PKG.Rewards = Rewards

Rewards.WIDTH = 440
local PAD = 12
local ROW_H = 30
local ROW_MIN = 0.85 -- rows shrink to 85% at most before the reward choices scroll
local GRID_FROM = 4 -- this many reward choices or more: two columns
local GAP = 8 -- between the two columns
local ICON_SZ = 24 -- the compact line of guaranteed rewards
Rewards.SPACE = 264 -- same room as the choice list: never over the dialogue line
local GOLD = { 0.77, 0.63, 0.35 }
local ICON_PATH = "Interface/AddOns/ImmersiveQuest/textures/icons/"
local MAX_KEYS = 9 -- number keys 1 to 9

local function call(f, ...)
    if type(f) == "function" then
        return f(...)
    end
end

-- A value we can show: hidden values (Forever, in instances) count as missing.
local function safe(v)
    if v == nil or PKG.Hidden(v) then
        return nil
    end
    return v
end

local function readItems(kind, n)
    local out = {}
    for i = 1, n or 0 do
        local name, tex, count, quality, usable, id = call(GetQuestItemInfo, kind, i)
        out[#out + 1] = {
            kind = kind,
            index = i,
            name = safe(name),
            tex = safe(tex),
            count = tonumber(safe(count)) or 1,
            quality = tonumber(safe(quality)) or 1,
            usable = usable ~= false,
            id = tonumber(safe(id)),
        }
    end
    return out
end

-- A number we can show, or nil (hidden, missing, or not a number).
local function num(v)
    return tonumber(safe(v))
end

-- Run a read; a client without that API, or one that errors (said in chat once, 1.6.5),
-- gives nothing.
local function try(f)
    local ok, res = PKG.Try("reading the rewards", f)
    if ok then
        return res
    end
    return nil
end

-- Currencies (1.4.8): Merchant's Favor on Forever's supply turn-ins and the like.
-- C_QuestOffer's table when the client has it, else the old GetQuestCurrencyInfo.
local function readCurrencies()
    local out = {}
    local n = num(call(GetNumRewardCurrencies)) or 0
    for i = 1, n do
        local name, tex, amount, id
        local info = C_QuestOffer and C_QuestOffer.GetQuestRewardCurrencyInfo
            and try(function() return C_QuestOffer.GetQuestRewardCurrencyInfo("reward", i) end)
        if type(info) == "table" then
            name, tex, id = safe(info.name), safe(info.texture), num(info.currencyID)
            amount = num(info.totalRewardAmount) or num(info.baseRewardAmount) or num(info.amount)
        else
            local n2, t2, a2 = call(GetQuestCurrencyInfo, "reward", i)
            name, tex, amount = safe(n2), safe(t2), num(a2)
            id = num(try(function() return call(GetQuestCurrencyID, "reward", i) end))
        end
        if type(name) == "string" and name ~= "" and amount and amount > 0 then
            out[#out + 1] = { kind = "currency", index = i, id = id, name = name, tex = tex, count = amount }
        end
    end
    return out
end

-- Spell or ability rewards: GetNumRewardSpells + GetRewardSpell(i) on newer clients,
-- a single GetRewardSpell() on older ones.
local function readSpells()
    local out = {}
    local function add(i, tex, name)
        tex, name = safe(tex), safe(name)
        if type(name) == "string" and name ~= "" then
            out[#out + 1] = { kind = "spell", index = i, name = name, tex = tex }
        end
    end
    local n = num(call(GetNumRewardSpells))
    if n then
        for i = 1, n do
            add(i, call(GetRewardSpell, i))
        end
    elseif GetRewardSpell then
        add(1, call(GetRewardSpell))
    end
    return out
end

-- Reputation, if the client says (retail's major factions API).
local function readReps()
    local out = {}
    local list = C_QuestOffer and C_QuestOffer.GetQuestOfferMajorFactionReputationRewards
        and try(C_QuestOffer.GetQuestOfferMajorFactionReputationRewards)
    if type(list) ~= "table" then
        return out
    end
    for _, r in ipairs(list) do
        local id, amount = num(r.factionID), num(r.rewardAmount)
        local name
        if id then
            local data = C_MajorFactions and C_MajorFactions.GetMajorFactionData
                and try(function() return C_MajorFactions.GetMajorFactionData(id) end)
            name = type(data) == "table" and safe(data.name) or nil
            if not name then
                local fd = C_Reputation and C_Reputation.GetFactionDataByID
                    and try(function() return C_Reputation.GetFactionDataByID(id) end)
                name = type(fd) == "table" and safe(fd.name) or safe(call(GetFactionInfoByID, id))
            end
        end
        if type(name) == "string" and name ~= "" and amount and amount ~= 0 then
            out[#out + 1] = { name = name, count = amount }
        end
    end
    return out
end

-- How many rewards there are to pick from right now, or nil when the game won't say.
function Rewards.LiveCount()
    local ok, n = PKG.Try("reading the rewards", GetNumQuestChoices)
    if not ok or n == nil or PKG.Hidden(n) or type(n) ~= "number" then
        return nil
    end
    return n
end

-- The same from the quest log, or nil.
function Rewards.LogCount(questID)
    if type(questID) ~= "number" or PKG.Hidden(questID) then
        return nil
    end
    local ok, n = PKG.Try("reading the quest log's rewards", GetNumQuestLogChoices, questID, true)
    if not ok or n == nil or PKG.Hidden(n) or type(n) ~= "number" then
        return nil
    end
    return n
end

-- What the quest gives, read from the game. state is "OFFER" or "COMPLETE".
function Rewards.Gather(state)
    local d = { state = state }
    if state == "OFFER" then
        d.objective = safe(call(GetObjectiveText))
        if d.objective == "" then
            d.objective = nil
        end
    end
    local n = Rewards.LiveCount()
    d.unknown = n == nil -- the game hides it: not the same as none (1.6.6)
    d.choices = readItems("choice", n or 0)
    d.items = readItems("reward", tonumber(safe(call(GetNumQuestRewards))) or 0)
    d.money = tonumber(safe(call(GetRewardMoney))) or 0
    d.xp = tonumber(safe(call(GetRewardXP))) or 0
    -- 1.4.8: everything else the client offers; each part on its own so one
    -- missing or hidden API can't take the rest down
    d.currencies = try(readCurrencies) or {}
    d.spells = try(readSpells) or {}
    d.reps = try(readReps) or {}
    d.honor = try(function() return num(call(GetRewardHonor)) end) or 0
    local title = try(function() return safe(call(GetRewardTitle)) end)
    d.title = type(title) == "string" and title ~= "" and title or nil
    return d
end

function Rewards.HasRewards(d)
    return d and (#d.choices > 0 or #d.items > 0 or d.money > 0 or d.xp > 0
        or #(d.currencies or {}) > 0 or #(d.spells or {}) > 0 or #(d.reps or {}) > 0
        or (d.honor or 0) > 0 or d.title ~= nil) or false
end

-- Does the player have to pick one before turning in?
function Rewards.NeedsChoice(d)
    return d and d.state == "COMPLETE" and #d.choices > 1 or false
end

-- Is it the same item? By ID; without IDs only a loaded, equal name counts.
local function sameItem(a, b)
    if not a or not b then
        return false
    end
    if a.id or b.id then
        return a.id == b.id
    end
    return a.name ~= nil and a.name ~= "" and a.name == b.name
end

-- Is reward choice k still the item we show?
function Rewards.StillThere(d, k)
    local now = readItems("choice", k)[k]
    local was = d.choices[k]
    if was and was.id and now and now.id then
        return was.id == now.id
    end
    return true -- no IDs to compare
end

-- Everything the panel shows as one text, to see if anything changed.
function Rewards.Signature(d)
    local t = { d.state, tostring(d.unknown), tostring(d.objective), d.money, d.xp, d.honor, tostring(d.title) }
    for _, list in ipairs({ d.choices, d.items, d.currencies, d.spells, d.reps }) do
        t[#t + 1] = "#"
        for _, it in ipairs(list) do
            t[#t + 1] = table.concat({ tostring(it.id), tostring(it.name), tostring(it.tex), tostring(it.count),
                tostring(it.quality), tostring(it.usable) }, ",")
        end
    end
    return table.concat(t, ";")
end

-- New data for the quest the panel is on (1.6.6). Your pick stays only if that slot is
-- still the same item. True if the rewards to pick from changed.
function Rewards.Update(panel, d)
    local old = panel.data
    if not old then
        return false -- never drawn yet: Rewards.Show gets the new data
    end
    local changed = #old.choices ~= #d.choices
    for k, it in ipairs(d.choices) do
        changed = changed or not sameItem(old.choices[k], it)
    end
    local k = panel.choice
    if k and not (#old.choices > 1 and sameItem(old.choices[k], d.choices[k])) then
        panel.choice = nil
    end
    if d.state == "COMPLETE" and #d.choices == 1 then
        panel.choice = 1
    end
    if changed then
        panel.offset = 0
        panel.shownAt = GetTime() -- Space has to arm again
    end
    panel.data = d
    if panel:IsShown() then
        Rewards.Draw(panel)
    end
    return changed
end

local function moneyText(c)
    if GetCoinTextureString then
        return GetCoinTextureString(c)
    end
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local t = {}
    if g > 0 then t[#t + 1] = g .. "g" end
    if s > 0 then t[#t + 1] = s .. "s" end
    if k > 0 or #t == 0 then t[#t + 1] = k .. "c" end
    return table.concat(t, " ")
end

Rewards.MoneyText = moneyText

local function qualityColor(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then
        return c.r, c.g, c.b
    end
    return 1, 1, 1
end

----------------------------------------------------------------------------
-- The panel
----------------------------------------------------------------------------
-- A text row: number badge, icon, text. kind "choice" rows pick a reward; "go" and
-- "back" rows are the quest's actions.
local function row_OnEnter(b)
    if b.enabled then
        b.hl:Show()
    end
    if GameTooltip and b.data then
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        local it = b.data
        if it.kind == "currency" then
            if GameTooltip.SetQuestCurrency then
                GameTooltip:SetQuestCurrency("reward", it.index)
            else
                GameTooltip:SetText(it.name)
            end
        elseif it.kind == "spell" then
            if GameTooltip.SetQuestRewardSpell then
                GameTooltip:SetQuestRewardSpell(it.index)
            else
                GameTooltip:SetText(it.name)
            end
        else
            GameTooltip:SetQuestItem(it.kind, it.index)
            if it.best then
                GameTooltip:AddLine("Highest vendor price of your choices", 1, 0.82, 0.2)
            end
        end
        GameTooltip:Show()
    end
end

local function row_OnLeave(b)
    b.hl:Hide()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

local function makeRow(panel)
    local b = CreateFrame("Button", nil, panel)
    b:SetSize(Rewards.WIDTH - PAD * 2, ROW_H)
    b:RegisterForClicks("LeftButtonUp")

    b.sel = b:CreateTexture(nil, "BACKGROUND")
    b.sel:SetAllPoints()
    b.sel:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.3)
    b.sel:Hide()

    b.hl = b:CreateTexture(nil, "BORDER")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.22)
    b.hl:Hide()

    b.num = b:CreateTexture(nil, "ARTWORK")
    b.num:SetSize(20, 20)
    b.num:SetPoint("LEFT", 6, 0)

    b.edge = b:CreateTexture(nil, "ARTWORK")
    b.edge:SetSize(26, 26)
    b.edge:SetPoint("LEFT", 32, 0)

    b.icon = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.icon:SetSize(24, 24)
    b.icon:SetPoint("CENTER", b.edge, "CENTER")

    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 2, -1)

    b.text = b:CreateFontString(nil, "ARTWORK", "ImmersiveQuestChoiceFont")
    b.text:SetPoint("LEFT", 66, 0)
    b.text:SetPoint("RIGHT", -8, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)


    b:SetScript("OnEnter", row_OnEnter)
    b:SetScript("OnLeave", row_OnLeave)
    b:SetScript("OnClick", function(self)
        Rewards.ClickRow(panel, self)
    end)
    return b
end

local function getRow(panel)
    panel.rowUsed = panel.rowUsed + 1
    local b = panel.rows[panel.rowUsed]
    if not b then
        b = makeRow(panel)
        panel.rows[panel.rowUsed] = b
    end
    b:ClearAllPoints()
    b.data, b.kind, b.key = nil, nil, nil
    b.sel:Hide()
    b.hl:Hide()
    b.count:SetText("")
    b:Show()
    return b
end

local function getText(panel, font)
    panel.textUsed = panel.textUsed + 1
    local t = panel.texts[panel.textUsed]
    if not t then
        t = panel:CreateFontString(nil, "OVERLAY", font)
        panel.texts[panel.textUsed] = t
    end
    t:SetFontObject(font)
    t:SetJustifyH("LEFT")
    t:SetWidth(Rewards.WIDTH - PAD * 2)
    t:ClearAllPoints()
    t:Show()
    return t
end

local function rule(panel, key, point, y)
    local t = panel:CreateTexture(nil, "BORDER")
    t:SetTexture("Interface/AddOns/ImmersiveQuest/textures/uistuff/rule.png")
    t:SetHeight(4)
    t:SetPoint(point .. "LEFT", panel, point .. "LEFT", 16, y)
    t:SetPoint(point .. "RIGHT", panel, point .. "RIGHT", -16, y)
    panel[key] = t
end

-- Builds the panel on the window's container. owner is the ImmersiveQuest frame.
function Rewards.Create(owner)
    local panel = CreateFrame("Frame", nil, owner.container)
    panel:Hide()
    panel:SetFrameLevel(9)
    panel:SetSize(Rewards.WIDTH, 100)
    panel:SetPoint("TOP", owner.container, "TOP", 0, -100)
    panel:EnableMouse(true) -- a click on the panel isn't a click on the dialog
    panel.owner = owner
    panel.texts, panel.rows, panel.icons = {}, {}, {}
    panel.textUsed, panel.rowUsed, panel.iconUsed = 0, 0, 0
    panel.offset = 0
    panel.thumb = panel:CreateTexture(nil, "OVERLAY")
    panel.thumb:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.8)
    panel.thumb:SetWidth(3)
    panel.thumb:Hide()
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(self, delta)
        Rewards.Scroll(self, -delta)
    end)

    -- a dark fade with soft edges that runs a bit past the panel, so it melts into
    -- the scene instead of reading as a box
    panel.bg = panel:CreateTexture(nil, "BACKGROUND", nil, -1)
    panel.bg:SetTexture("Interface/AddOns/ImmersiveQuest/textures/uistuff/panel_soft.png")
    panel.bg:SetPoint("TOPLEFT", panel, "TOPLEFT", -50, 18)
    panel.bg:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 50, -18)
    panel.bg:SetAlpha(0.75)
    rule(panel, "lineTop", "TOP", 2)
    rule(panel, "lineBottom", "BOTTOM", -2)
    rule(panel, "lineMid", "TOP", 0)

    owner.container.rewards = panel
    return panel
end

local function textHeight(t, fallback)
    local h = t.GetStringHeight and t:GetStringHeight()
    if type(h) ~= "number" or h <= 0 then
        return fallback
    end
    return h
end

-- Reward choices as numbered rows (numbers only when you get to pick). Returns the new y.
-- How many lines the reward choices take: one column up to 3, then two columns.
local function choiceLines(n)
    if n >= GRID_FROM then
        return math.ceil(n / 2), 2
    end
    return n, 1
end

-- Reward choices as numbered rows (numbers only when you get to pick). Four or more
-- go in two columns, so six fit in three lines at full size. rowH is the row height
-- after any shrinking; vis is how many lines show (nil = all), from panel.offset.
-- Returns the new y.
-- 1.4.16 (LUCRYN: other addons mark the best vendor price): the reward choice that sells
-- for the most gets a gold coin after its name. Sell price comes from the item's link
-- (GetItemInfo, 11th value) times its stack; an item the client hasn't cached yet means we
-- wait for GET_ITEM_INFO_RECEIVED and redraw once, never guess. All reads in pcall, hidden
-- values count as unknown. Needs 2 or more choices and a real difference.
local COIN = " |TInterface\\MoneyFrame\\UI-GoldIcon:14:14:2:0|t"
local function markBestSell(panel, list)
    for _, it in ipairs(list) do
        it.best = nil
    end
    if #list < 2 or PKG.Settings.Get("BestSell") == false then
        return
    end
    local best, bestV, pending, differ = nil, nil, false, false
    for _, it in ipairs(list) do
        local v
        local ok, link = PKG.Try("reading sell prices", GetQuestItemLink, it.kind, it.index)
        if ok and link and not PKG.Hidden(link) and GetItemInfo then
            local ok2, price = PKG.Try("reading sell prices", function() return select(11, GetItemInfo(link)) end)
            if ok2 and type(price) == "number" and not PKG.Hidden(price) then
                v = price * (it.count or 1)
            else
                pending = true
            end
        else
            pending = true
        end
        it.sell = v
        if v then
            if bestV and v ~= bestV then
                differ = true
            end
            if not bestV or v > bestV then
                best, bestV = it, v
            end
        end
    end
    if pending then
        if not panel.sellWatch and panel.RegisterEvent then
            panel.sellWatch = true
            panel:RegisterEvent("GET_ITEM_INFO_RECEIVED")
            panel:SetScript("OnEvent", function(p)
                if p:IsShown() and p.data then
                    Rewards.Draw(p)
                end
            end)
        end
        return
    end
    if best and differ and bestV > 0 then
        best.best = true
    end
end

local function choiceGrid(panel, list, y, pick, rowH, vis)
    markBestSell(panel, list)
    local lines, cols = choiceLines(#list)
    vis = math.min(vis or lines, lines)
    local off = 0
    if vis < lines then
        off = math.max(0, math.min(panel.offset or 0, lines - vis))
        panel.offset = off
    end
    panel.lines, panel.vis = lines, vis
    local w = Rewards.WIDTH - PAD * 2
    local cw = cols == 2 and (w - GAP) / 2 or w
    for k, it in ipairs(list) do
        local ln = math.floor((k - 1) / cols)
        local col = (k - 1) % cols
        if ln >= off and ln < off + vis then
            local b = getRow(panel)
            b:SetSize(cw, rowH)
            b:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + col * (cw + GAP), -(y + (ln - off) * rowH))
            b.kind, b.data, b.enabled = "choice", it, pick
            b.icon:SetTexture(it.tex or "Interface/Icons/INV_Misc_QuestionMark")
            if it.usable then
                b.icon:SetVertexColor(1, 1, 1)
            else
                b.icon:SetVertexColor(0.9, 0.25, 0.25)
            end
            b.icon:SetAlpha(1)
            local r, g, bl = qualityColor(it.quality)
            b.edge:SetColorTexture(r, g, bl, 0.9)
            b.edge:Show()
            b.icon:Show()
            b.text:SetText((it.name or "") .. (it.best and COIN or ""))
            b.text:SetTextColor(r, g, bl)
            b.count:SetText(it.count > 1 and tostring(it.count) or "")
            if pick and k <= MAX_KEYS then
                b.key = k
                b.num:SetTexture(ICON_PATH .. "num" .. k .. ".png")
                b.num:SetAlpha(1)
                b.num:Show()
            else
                b.num:Hide()
            end
            b.sel:SetShown(pick and panel.choice == k or false)
        end
    end
    -- a thin gold bar on the right when they scroll
    if vis < lines then
        local inner = vis * rowH
        local h = math.max(10, inner * vis / lines)
        local top = (inner - h) * off / (lines - vis)
        panel.thumb:ClearAllPoints()
        panel.thumb:SetHeight(h)
        panel.thumb:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -2, -(y + top))
        panel.thumb:Show()
    else
        panel.thumb:Hide()
    end
    return y + vis * rowH
end

-- Guaranteed rewards on one compact line: item icons (tooltip on hover, count in the
-- corner), then money and XP. Returns the new y.
local function icon_OnEnter(b)
    if GameTooltip and b.data then
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetQuestItem(b.data.kind, b.data.index)
        GameTooltip:Show()
    end
end

local function getIcon(panel)
    panel.iconUsed = panel.iconUsed + 1
    local b = panel.icons[panel.iconUsed]
    if not b then
        b = CreateFrame("Button", nil, panel)
        b:SetSize(ICON_SZ, ICON_SZ)
        b:RegisterForClicks("LeftButtonUp")
        b.edge = b:CreateTexture(nil, "ARTWORK")
        b.edge:SetAllPoints()
        b.icon = b:CreateTexture(nil, "ARTWORK", nil, 1)
        b.icon:SetPoint("TOPLEFT", 1, -1)
        b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -1)
        b:SetScript("OnEnter", icon_OnEnter)
        b:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        b:SetScript("OnClick", function(self)
            Rewards.ClickItem(panel, self)
        end)
        panel.icons[panel.iconUsed] = b
    end
    b:ClearAllPoints()
    b:Show()
    return b
end

local function compactLine(panel, d, y)
    local x = PAD
    local function addIcon(it, tex, r, g, bl, count)
        local b = getIcon(panel)
        b.data = it
        b:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -y)
        b.icon:SetTexture(tex or "Interface/Icons/INV_Misc_QuestionMark")
        b.edge:SetColorTexture(r, g, bl, 0.9)
        b.count:SetText(count and count > 1 and tostring(count) or "")
        x = x + ICON_SZ + 6
    end
    for _, it in ipairs(d.items) do
        local r, g, bl = qualityColor(it.quality)
        addIcon(it, it.tex, r, g, bl, it.count)
    end
    -- currencies and spells get icons too (tooltips on hover); their names go in the text
    for _, c in ipairs(d.currencies or {}) do
        addIcon(c, c.tex, GOLD[1], GOLD[2], GOLD[3])
    end
    for _, sp in ipairs(d.spells or {}) do
        addIcon(sp, sp.tex, 0.6, 0.8, 1)
    end
    local bits = {}
    if d.money > 0 then
        bits[#bits + 1] = moneyText(d.money)
    end
    if d.xp > 0 then
        bits[#bits + 1] = d.xp .. " " .. (XP or "XP")
    end
    for _, c in ipairs(d.currencies or {}) do
        bits[#bits + 1] = c.count .. " " .. c.name
    end
    if (d.honor or 0) > 0 then
        bits[#bits + 1] = d.honor .. " " .. (HONOR or "Honor")
    end
    for _, r in ipairs(d.reps or {}) do
        bits[#bits + 1] = (r.count > 0 and "+" or "") .. r.count .. " " .. r.name
    end
    for _, sp in ipairs(d.spells or {}) do
        bits[#bits + 1] = sp.name
    end
    if d.title then
        bits[#bits + 1] = (PKG.L_TITLE or "Title") .. ": " .. d.title
    end
    local iconsH = (x > PAD) and ICON_SZ or 0
    if #bits == 0 then
        return iconsH > 0 and (y + ICON_SZ + 6) or y
    end
    local t = getText(panel, "ImmersiveQuestRewardFont")
    local room = Rewards.WIDTH - PAD - x
    local below = room < 180 -- too many icons: the text goes on its own line under them
    local tx = below and PAD or (x + (x > PAD and 4 or 0))
    t:SetWidth(Rewards.WIDTH - PAD - tx)
    t:SetWordWrap(true)
    t:SetText(table.concat(bits, "     "))
    local th = textHeight(t, 16)
    if below then
        t:SetPoint("TOPLEFT", panel, "TOPLEFT", tx, -(y + ICON_SZ + 4))
        return y + ICON_SZ + 4 + th + 6
    end
    if th <= ICON_SZ then
        t:SetPoint("LEFT", panel, "TOPLEFT", tx, -(y + ICON_SZ / 2))
        return y + ICON_SZ + 6
    end
    t:SetPoint("TOPLEFT", panel, "TOPLEFT", tx, -y)
    return y + th + 6
end

-- An action row: Accept, Decline, Complete, Cancel.
local function actionRow(panel, kind, label, icon, y, key, enabled, rowH)
    local b = getRow(panel)
    b:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -y)
    b.kind, b.enabled = kind, enabled
    b:SetSize(Rewards.WIDTH - PAD * 2, rowH)
    b.edge:Hide()
    b.icon:SetTexture(ICON_PATH .. icon .. ".png")
    b.icon:SetVertexColor(1, 1, 1)
    b.icon:SetAlpha(enabled and 1 or 0.4)
    b.icon:Show()
    b.text:SetText(label)
    if not enabled then
        b.text:SetTextColor(0.55, 0.53, 0.5)
    elseif kind == "go" then
        b.text:SetTextColor(1.0, 0.9, 0.6)
    else
        b.text:SetTextColor(0.78, 0.77, 0.73)
    end
    if key and key <= MAX_KEYS then
        b.key = key
        b.num:SetTexture(ICON_PATH .. "num" .. key .. ".png")
        b.num:Show()
        b.num:SetAlpha(enabled and 1 or 0.4)
    else
        b.num:Hide()
    end
    panel[kind] = b
    return y + rowH
end

local function line(panel, font, str, y, gap)
    local t = getText(panel, font)
    t:SetText(str)
    t:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -y)
    return y + textHeight(t, 18) + (gap or 4)
end

-- Space picks option 1 (1.4.7, LUCRYN): Accept, or Complete Quest when there's no
-- reward to choose. Never when there's a pick to make. Armed only after the rows
-- have been up for ARM seconds, so a press meant for the last page can't land on it.
Rewards.ARM = 0.5

-- The row Space would pick, ignoring the time (nil if none).
function Rewards.SpaceTarget(panel)
    if not panel or not panel:IsShown() or not panel.data then
        return nil
    end
    if PKG.Settings and PKG.Settings.Get and PKG.Settings.Get("SpacePicks") == false then
        return nil
    end
    if Rewards.NeedsChoice(panel.data) then
        return nil
    end
    local b = panel.go
    if b and b.enabled and b:IsShown() then
        return b
    end
    return nil
end

function Rewards.SpaceArmed(panel)
    return Rewards.SpaceTarget(panel) ~= nil and (GetTime() - (panel.shownAt or 0)) >= Rewards.ARM
end

-- Space on the panel: true if it picked.
function Rewards.Space(panel)
    if not Rewards.SpaceArmed(panel) then
        return false
    end
    PlaySound(SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_SELECT or 875)
    Rewards.ClickRow(panel, panel.go)
    return true
end

-- Draws the panel for this quest. d comes from Rewards.Gather.
function Rewards.Show(panel, d)
    if not panel:IsShown() then
        panel.shownAt = GetTime()
    end
    panel.data = d
    if not panel.choice or panel.choice > #d.choices then
        panel.choice = nil
    end
    if d.state == "COMPLETE" and #d.choices == 1 then
        panel.choice = 1
    end
    Rewards.Draw(panel)
    panel:Show()
end

-- One full layout at row size f (1 = normal), showing vis lines of reward choices
-- (nil = all). Returns the height it needs.
local function layout(panel, f, vis)
    local d = panel.data
    for _, t in ipairs(panel.texts) do t:Hide() end
    for _, b in ipairs(panel.rows) do b:Hide() end
    for _, b in ipairs(panel.icons) do b:Hide() end
    panel.textUsed, panel.rowUsed, panel.iconUsed = 0, 0, 0
    panel.go, panel.back = nil, nil
    panel.thumb:Hide()
    panel.lines, panel.vis = 0, 0
    local rowH = math.floor(ROW_H * f + 0.5)
    panel.rowH = rowH
    local y = PAD

    if d.objective then
        y = line(panel, "ImmersiveQuestPanelHeaderFont", QUEST_OBJECTIVES or "Quest Objectives", y, 2)
        y = line(panel, "ImmersiveQuestRewardFont", d.objective, y, 10)
    end
    if Rewards.HasRewards(d) then
        y = line(panel, "ImmersiveQuestPanelHeaderFont", REWARDS or "Rewards", y, 4)
        local pick = d.state == "COMPLETE" and #d.choices > 1
        if #d.choices > 0 then
            local label = #d.choices > 1 and (REWARD_CHOICES or "Choose one of these rewards:")
                or (REWARD_ITEMS_ONLY or "You will receive:")
            y = line(panel, "ImmersiveQuestRewardFont", label, y, 2)
            y = choiceGrid(panel, d.choices, y, pick, rowH, vis) + 6
        end
        y = compactLine(panel, d, y)
    end

    -- the actions, under a thin gold line. Keys: 1 Accept / 2 Decline, or after the
    -- reward choices' numbers when there's a pick to make.
    y = y + 6
    panel.lineMid:ClearAllPoints()
    panel.lineMid:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -y)
    panel.lineMid:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -y)
    y = y + 6
    local key = 1
    if Rewards.NeedsChoice(d) then
        key = math.min(#d.choices, MAX_KEYS) + 1
    end
    local needPick = Rewards.NeedsChoice(d) and not panel.choice
    if d.state == "COMPLETE" then
        local label = needPick and (PKG.L_CHOOSE_REWARD or "Choose a reward") or (COMPLETE_QUEST or "Complete Quest")
        y = actionRow(panel, "go", label, "accept", y, key, not needPick, rowH)
    else
        y = actionRow(panel, "go", ACCEPT or "Accept", "accept", y, key, true, rowH)
    end
    if not (QuestFrame and QuestFrame.autoQuest) then
        if d.state == "COMPLETE" then
            y = actionRow(panel, "back", CANCEL or "Cancel", "back", y, key + 1, true, rowH)
        else
            y = actionRow(panel, "back", DECLINE or "Decline", "decline", y, key + 1, true, rowH)
        end
    end
    y = y + PAD
    panel:SetHeight(y)
    return y
end

-- The panel grows down as it needs, but never over the dialogue line: past that the
-- rows shrink, to 85% at most, and then the reward choices scroll.
function Rewards.Draw(panel)
    local space = panel.space or Rewards.SPACE
    panel.scale = 1
    local h = layout(panel, 1)
    if h <= space then
        return
    end
    -- the smallest size that fits, but not under the floor
    local lines = choiceLines(#panel.data.choices)
    local rows = lines + (panel.back and 2 or 1)
    local f = math.max(ROW_MIN, 1 - (h - space) / (rows * ROW_H))
    f = math.floor(f * 100) / 100
    h = layout(panel, f)
    panel.scale = f
    if h <= space or lines < 2 then
        return
    end
    local cutN = math.ceil((h - space) / panel.rowH)
    layout(panel, f, math.max(1, lines - cutN))
end

-- Mouse wheel: move the reward choices by lines (positive = down).
function Rewards.Scroll(panel, n)
    if not panel.data or not panel.vis or panel.vis >= (panel.lines or 0) then
        return
    end
    local off = math.max(0, math.min(panel.lines - panel.vis, panel.offset + n))
    if off ~= panel.offset then
        panel.offset = off
        layout(panel, panel.scale or 1, panel.vis)
    end
end

-- A click on a row: pick a reward or do the action.
function Rewards.ClickRow(panel, b)
    if b.kind == "choice" then
        Rewards.ClickItem(panel, b)
    elseif b.kind == "go" then
        if b.enabled then
            panel.owner:RewardsGo()
        end
    elseif b.kind == "back" then
        panel.owner:RewardsBack()
    end
end

-- A number key: the row with that number. True if a row took it.
function Rewards.Key(panel, k)
    if not panel:IsShown() or not panel.data then
        return false
    end
    -- a reward choice's number works even when it's scrolled out of view
    if Rewards.NeedsChoice(panel.data) and k <= #panel.data.choices then
        return Rewards.Pick(panel, k)
    end
    for i = 1, panel.rowUsed do
        local b = panel.rows[i]
        if b.key == k and b:IsShown() then
            if b.kind == "choice" then
                return Rewards.Pick(panel, k)
            end
            if b.kind == "go" and not b.enabled then
                return true -- eaten, still needs a pick
            end
            PlaySound(SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_SELECT or 875)
            Rewards.ClickRow(panel, b)
            return true
        end
    end
    return false
end

-- Pick reward choice k (turn-in only).
function Rewards.Pick(panel, k)
    local d = panel.data
    if not d or d.state ~= "COMPLETE" or not d.choices[k] or #d.choices < 2 then
        return false
    end
    if panel.owner and panel.owner.moneyHide then
        panel.owner:moneyHide() -- it asked about the old pick
    end
    panel.choice = k
    PlaySound(SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_SELECT or 875)
    local ln = math.floor((k - 1) / select(2, choiceLines(#d.choices)))
    if panel.vis and panel.vis < (panel.lines or 0) then
        if ln < panel.offset then
            panel.offset = ln
        elseif ln >= panel.offset + panel.vis then
            panel.offset = ln - panel.vis + 1
        end
    end
    Rewards.Draw(panel)
    return true
end

function Rewards.ClickItem(panel, b)
    local it = b.data
    if not it then
        return
    end
    if it.kind == "currency" or it.kind == "spell" then
        return
    end
    if IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick and GetQuestItemLink then
        local link = GetQuestItemLink(it.kind, it.index)
        if link and HandleModifiedItemClick(link) then
            return
        end
    end
    if it.kind == "choice" then
        Rewards.Pick(panel, it.index)
    end
end

-- The reward to hand to GetQuestReward: 0 for none, nil if one must still be picked.
function Rewards.Choice(panel)
    local d = panel and panel.data
    if not d or #d.choices == 0 then
        return 0
    end
    if #d.choices == 1 then
        return 1
    end
    return panel.choice
end

function Rewards.Hide(panel)
    if panel then
        panel.spaceToken = (panel.spaceToken or 0) + 1
        panel:Hide()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end
end

function Rewards.Clear(panel)
    if panel then
        panel.spaceToken = (panel.spaceToken or 0) + 1
        panel:Hide()
        panel.data = nil
        panel.choice = nil
        panel.offset = 0
    end
end
