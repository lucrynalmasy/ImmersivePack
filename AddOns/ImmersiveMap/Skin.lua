-- ImmersiveMap: the dark flat look of the settings window and the addon-button menu (ADR 0203). Taken from
-- ForeverBags' skin (ADR 0202): near-black panels, 1 px light edges, gold for what is chosen.

local M = ImmersiveMap
local skin = {}
M.skin = skin

skin.ACCENT = { 1, 0.78, 0.2 }
skin.BG = { 0.035, 0.04, 0.055 }
skin.TEXT = { 0.9, 0.91, 0.94 }
skin.MUTED = { 0.55, 0.58, 0.64 }
local ACCENT, TEXT, MUTED = skin.ACCENT, skin.TEXT, skin.MUTED

function skin.label(parent, font, w)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    if w then fs:SetWidth(w) end
    return fs
end

-- A 1 px frame around `f`; returns the four edges.
function skin.outline(f, a, layer)
    local edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = f:CreateTexture(nil, layer or "BORDER")
        t:SetColorTexture(1, 1, 1, a or 0.08)
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT", f, side .. "LEFT", 0, 0)
            t:SetPoint(side .. "RIGHT", f, side .. "RIGHT", 0, 0)
            t:SetHeight(1)
        else
            t:SetPoint("TOP" .. side, f, "TOP" .. side, 0, 0)
            t:SetPoint("BOTTOM" .. side, f, "BOTTOM" .. side, 0, 0)
            t:SetWidth(1)
        end
        table.insert(edges, t)
    end
    return edges
end

function skin.edgeColor(edges, r, g, b, a)
    for _, t in ipairs(edges) do t:SetColorTexture(r, g, b, a) end
end

-- A tooltip: `lines` is a string, a list of strings or a function that returns the list.
function skin.tip(widget, title, lines)
    widget:HookScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(type(title) == "function" and title() or title)
        local list = type(lines) == "function" and lines() or lines
        if type(list) == "string" then list = { list } end
        for _, line in ipairs(list or {}) do GameTooltip:AddLine(line, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

-- A dark panel: background and edge.
function skin.panel(f, a, edge)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(skin.BG[1], skin.BG[2], skin.BG[3], a or 0.96)
    f.edges = skin.outline(f, edge or 0.1)
    return f
end

-- A flat button with a text; gold while chosen. kind "primary" is gold with dark text.
function skin.button(parent, w, h, label, onClick, tipText, kind)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h or 24)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.edges = skin.outline(b, 0.1)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.label:SetText(label or "")
    b.kind = kind
    function b:SetText(t) self.label:SetText(t) end
    function b:GetText() return self.label:GetText() end
    b.paint = function(self)
        local hover, off = self.hovered, self.disabled
        if self.kind == "primary" and not off then
            self.bg:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], hover and 1 or 0.86)
            self.label:SetTextColor(0.08, 0.06, 0.02)
            skin.edgeColor(self.edges, 1, 0.9, 0.55, hover and 0.6 or 0.25)
            return
        end
        self.bg:SetColorTexture(1, 1, 1, (hover and not off) and 0.11 or (self.chosen and 0.08 or 0.05))
        if off then
            self.label:SetTextColor(0.4, 0.42, 0.46)
        elseif self.chosen then
            self.label:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
        else
            self.label:SetTextColor(hover and 1 or TEXT[1], hover and 1 or TEXT[2], hover and 1 or TEXT[3])
        end
        if self.chosen then skin.edgeColor(self.edges, ACCENT[1], ACCENT[2], ACCENT[3], 0.55)
        else skin.edgeColor(self.edges, 1, 1, 1, (hover and not off) and 0.18 or 0.1) end
    end
    function b:SetChosen(on) self.chosen = on and true or nil self:paint() end
    -- Our own enabled state, so a disabled button still shows its tooltip.
    function b:SetEnabled(on) self.disabled = not on or nil self:paint() end
    function b:IsEnabled() return not self.disabled end
    b:SetScript("OnEnter", function(self) self.hovered = true self:paint() end)
    b:SetScript("OnLeave", function(self) self.hovered = false self:paint() end)
    b:SetScript("OnClick", function(self, mouse) if not self.disabled and onClick then onClick(self, mouse) end end)
    b:paint()
    if tipText then skin.tip(b, label, tipText) end
    return b
end

-- A flat check box with its label; a click on the text toggles it too.
function skin.check(parent, label, tipText, onClick)
    local c = CreateFrame("CheckButton", nil, parent)
    c:SetSize(16, 16)
    c.box = c:CreateTexture(nil, "BACKGROUND")
    c.box:SetAllPoints()
    c.box:SetColorTexture(0, 0, 0, 0.45)
    c.edges = skin.outline(c, 0.22)
    c.fill = c:CreateTexture(nil, "ARTWORK")
    c.fill:SetPoint("TOPLEFT", c, "TOPLEFT", 3, -3)
    c.fill:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -3, 3)
    c.fill:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    c:SetCheckedTexture(c.fill)
    c.label = skin.label(c, "GameFontHighlight")
    c.label:SetPoint("LEFT", c, "RIGHT", 8, 0)
    c.label:SetText(label or "")
    c.label:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
    local w = c.label:GetStringWidth() or 0
    if type(w) == "number" and w > 0 then c:SetHitRectInsets(0, -(w + 10), -3, -3) end
    c:HookScript("OnEnter", function(self) skin.edgeColor(self.edges, ACCENT[1], ACCENT[2], ACCENT[3], 0.7) end)
    c:HookScript("OnLeave", function(self) skin.edgeColor(self.edges, 1, 1, 1, 0.22) end)
    c:SetScript("OnClick", onClick)
    if tipText then skin.tip(c, label, tipText) end
    return c
end

-- A section heading: small gold capitals and a faint line to the right.
function skin.heading(parent, text, w)
    local fs = skin.label(parent, "GameFontNormalSmall")
    fs:SetText(string.upper(text))
    fs:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
    local line = parent:CreateTexture(nil, "BORDER")
    line:SetHeight(1)
    line:SetColorTexture(1, 1, 1, 0.07)
    line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    line:SetWidth(w or 200)
    fs.line = line
    return fs
end

-- A square close button with a thin x; red on hover.
function skin.closeButton(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(24, 24)
    b.hover = b:CreateTexture(nil, "BACKGROUND")
    b.hover:SetAllPoints()
    b.hover:SetColorTexture(0.85, 0.22, 0.18, 0.85)
    b.hover:Hide()
    b.x = skin.label(b, "GameFontHighlight")
    b.x:SetPoint("CENTER", b, "CENTER", 0, 1)
    b.x:SetText("x")
    b.x:SetTextColor(0.7, 0.72, 0.76)
    b:SetScript("OnEnter", function(self) self.hover:Show() self.x:SetTextColor(1, 1, 1) end)
    b:SetScript("OnLeave", function(self) self.hover:Hide() self.x:SetTextColor(0.7, 0.72, 0.76) end)
    b:SetScript("OnClick", onClick)
    return b
end

-- A flat slider: a thin track, a gold fill up to the value, a gold thumb; the value on the right of the label.
function skin.slider(parent, name, w, low, high, step, onChange)
    local s = CreateFrame("Slider", name, parent)
    s:SetSize(w, 16)
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(low, high)
    s:SetValueStep(step or 1)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)
    s.track = s:CreateTexture(nil, "BACKGROUND")
    s.track:SetPoint("LEFT", s, "LEFT", 0, 0)
    s.track:SetPoint("RIGHT", s, "RIGHT", 0, 0)
    s.track:SetHeight(4)
    s.track:SetColorTexture(1, 1, 1, 0.12)
    s.fill = s:CreateTexture(nil, "BORDER")
    s.fill:SetPoint("LEFT", s, "LEFT", 0, 0)
    s.fill:SetHeight(4)
    s.fill:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.55)
    s.thumb = s:CreateTexture(nil, "ARTWORK")
    s.thumb:SetSize(8, 16)
    s.thumb:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    s:SetThumbTexture(s.thumb)
    s.paintFill = function(self, v)
        local share = (high > low) and ((v - low) / (high - low)) or 0
        self.fill:SetWidth(math.max(1, w * share))
    end
    s:SetScript("OnValueChanged", function(self, v)
        self:paintFill(v)
        if onChange then onChange(self, v) end
    end)
    s:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(math.max(low, math.min(high, (self:GetValue() or low) + delta * (step or 1))))
    end)
    return s
end

-- A flat drop-down (docs/addon-rules.md "Dropdowns"): a field with the chosen label and a gold arrow; a click opens
-- the list under it, a click anywhere else closes it. `choices` is { { key, label } }.
function skin.dropdown(parent, w, choices, get, set, title, tipText)
    local d = CreateFrame("Button", nil, parent)
    d:SetSize(w, 24)
    d.bg = d:CreateTexture(nil, "BACKGROUND")
    d.bg:SetAllPoints()
    d.bg:SetColorTexture(0, 0, 0, 0.4)
    d.edges = skin.outline(d, 0.12)
    d.text = skin.label(d, "GameFontHighlightSmall")
    d.text:SetPoint("LEFT", d, "LEFT", 9, 0)
    d.text:SetPoint("RIGHT", d, "RIGHT", -24, 0)
    d.arrow = skin.label(d, "GameFontHighlightSmall")
    d.arrow:SetPoint("RIGHT", d, "RIGHT", -9, 0)
    d.arrow:SetText("v")
    d.arrow:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
    d.choices = choices

    function d:labelOf(key)
        for _, c in ipairs(choices) do if c.key == key then return c.label end end
        return "?"
    end
    function d:sync() self.text:SetText(self:labelOf(get())) end

    local list = CreateFrame("Frame", nil, d)
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetToplevel(true)
    list:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -2)
    list:SetSize(w, #choices * 22 + 2)
    skin.panel(list, 0.98, 0.16)
    list:Hide()
    d.list = list
    local catcher = CreateFrame("Button", nil, d)
    catcher:SetFrameStrata("FULLSCREEN")
    catcher:SetAllPoints(UIParent)
    catcher:SetScript("OnClick", function() list:Hide() end)
    catcher:Hide()
    list:SetScript("OnHide", function() catcher:Hide() end)

    d.rows = {}
    for i, c in ipairs(choices) do
        local r = CreateFrame("Button", nil, list)
        r:SetHeight(22)
        r:SetPoint("TOPLEFT", list, "TOPLEFT", 1, -1 - (i - 1) * 22)
        r:SetPoint("TOPRIGHT", list, "TOPRIGHT", -1, -1 - (i - 1) * 22)
        r.hover = r:CreateTexture(nil, "BACKGROUND")
        r.hover:SetAllPoints()
        r.hover:SetColorTexture(1, 1, 1, 0.08)
        r.hover:Hide()
        r.label = skin.label(r, "GameFontHighlightSmall")
        r.label:SetPoint("LEFT", r, "LEFT", 9, 0)
        r.label:SetText(c.label)
        r.key = c.key
        r:SetScript("OnEnter", function(self) self.hover:Show() end)
        r:SetScript("OnLeave", function(self) self.hover:Hide() end)
        r:SetScript("OnClick", function(self)
            list:Hide()
            set(self.key)
            d:sync()
        end)
        d.rows[i] = r
    end

    function d:open()
        local now = get()
        for _, r in ipairs(self.rows) do
            if r.key == now then r.label:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
            else r.label:SetTextColor(TEXT[1], TEXT[2], TEXT[3]) end
        end
        catcher:Show()
        list:Show()
    end
    -- Picks a choice by its label, as a click on its row does.
    function d:choose(label)
        for _, c in ipairs(choices) do
            if c.label == label then
                list:Hide()
                set(c.key)
                self:sync()
                return true
            end
        end
        return false
    end
    d:SetScript("OnClick", function(self) if list:IsShown() then list:Hide() else self:open() end end)
    d:SetScript("OnEnter", function(self) skin.edgeColor(self.edges, ACCENT[1], ACCENT[2], ACCENT[3], 0.6) end)
    d:SetScript("OnLeave", function(self) skin.edgeColor(self.edges, 1, 1, 1, 0.12) end)
    d:SetScript("OnHide", function() list:Hide() end)
    if tipText then skin.tip(d, title or "", tipText) end
    d:sync()
    return d
end

-- Grey text for a row that does nothing right now.
function skin.muted(fs, on)
    if on then fs:SetTextColor(MUTED[1], MUTED[2], MUTED[3]) else fs:SetTextColor(TEXT[1], TEXT[2], TEXT[3]) end
end
