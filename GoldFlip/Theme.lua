-- GoldFlip: eigenes, flaches UI-Kit (dunkel, Goldakzent).
-- Nutzt ausschließlich Basis-Widgets (Frame, Button, Slider, EditBox,
-- ScrollFrame) und Farbtexturen, keine Blizzard-Templates. Dadurch sieht es
-- überall gleich aus und bricht nicht, wenn Blizzard Templates umbaut.

local _, ns = ...
local T = {}
ns.T = T

local C = {
    bg        = { 0.055, 0.063, 0.082, 0.97 },
    panel     = { 0.090, 0.102, 0.129, 1 },
    panel2    = { 0.125, 0.141, 0.176, 1 },
    border    = { 0.200, 0.220, 0.275, 1 },
    accent    = { 0.961, 0.710, 0.165, 1 },
    accentDim = { 0.961, 0.710, 0.165, 0.16 },
    text      = { 0.925, 0.933, 0.953, 1 },
    muted     = { 0.580, 0.612, 0.678, 1 },
    dark      = { 0.090, 0.070, 0.020, 1 },
    green     = { 0.320, 0.860, 0.480, 1 },
    red       = { 0.950, 0.400, 0.400, 1 },
    blue      = { 0.420, 0.710, 1.000, 1 },
    orange    = { 1.000, 0.600, 0.220, 1 },
    yellow    = { 1.000, 0.900, 0.300, 1 },
    purple    = { 0.760, 0.560, 1.000, 1 },
    teal      = { 0.360, 0.860, 0.820, 1 },
    hover     = { 1, 1, 1, 0.06 },
    stripe    = { 1, 1, 1, 0.025 },
}
T.C = C

local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

-- Farbe als Chat-Farbcode, z. B. T.Hex(C.green) .. "Text|r"
function T.Hex(c)
    local function b(v) return math.floor(v * 255 + 0.5) end
    return string.format("|cff%02x%02x%02x", b(c[1]), b(c[2]), b(c[3]))
end

function T.Fill(frame, c, layer)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    return t
end

function T.Border(frame, c)
    c = c or C.border
    local function edge()
        local t = frame:CreateTexture(nil, "BORDER")
        t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
        return t
    end
    local top, bottom, left, right = edge(), edge(), edge(), edge()
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(1)
    bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(1)
    left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(1)
    right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(1)
    frame.borderEdges = { top, bottom, left, right }
end

function T.SetBorderColor(frame, c)
    for _, e in ipairs(frame.borderEdges or {}) do e:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end
end

function T.Panel(frame, bg, border)
    frame.bgTex = T.Fill(frame, bg or C.panel)
    T.Border(frame, border)
end

function T.Text(parent, size, color, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(FONT, size or 12, "")
    color = color or C.text
    fs:SetTextColor(color[1], color[2], color[3], color[4] or 1)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.75)
    fs:SetJustifyH("LEFT")
    return fs
end

function T.Line(parent, c)
    local t = parent:CreateTexture(nil, "ARTWORK")
    c = c or C.border
    t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    t:SetHeight(1)
    return t
end

function T.Tooltip(frame, title, text)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, C.accent[1], C.accent[2], C.accent[3])
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

---------------------------------------------------------------------------
-- Buttons: style = "primary" (gold), "default" (grau), "ghost" (transparent)
---------------------------------------------------------------------------

function T.Button(parent, text, w, h, style)
    style = style or "default"
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h or 24)
    local base = (style == "primary" and C.accent) or (style == "ghost" and { 0, 0, 0, 0 }) or C.panel2
    b.bg = T.Fill(b, base)
    if style ~= "ghost" then T.Border(b, style == "primary" and { 1, 0.82, 0.35, 1 } or C.border) end
    b.hl = T.Fill(b, style == "primary" and { 1, 1, 1, 0.18 } or C.hover, "HIGHLIGHT")
    b.label = T.Text(b, 12, style == "primary" and C.dark or C.text)
    b.label:SetPoint("LEFT", 6, 0)
    b.label:SetPoint("RIGHT", -6, 0)
    b.label:SetJustifyH("CENTER")
    b.label:SetWordWrap(false)
    b.style = style
    b.text = text

    -- SetText/GetText auf das eigene Label umleiten
    function b:SetText(t) self.text = t; self.label:SetText(t) end
    function b:GetText() return self.text end
    b:SetText(text or "")

    b:SetScript("OnEnable", function(self) self.label:SetAlpha(1); self.bg:SetAlpha(1) end)
    b:SetScript("OnDisable", function(self) self.label:SetAlpha(0.35); self.bg:SetAlpha(0.45) end)

    -- Für Tabs, Profilwahl usw.: aktiver Zustand mit Goldakzent
    function b:SetActive(on)
        self.active = on
        if self.style == "primary" then return end
        if on then
            self.bg:SetColorTexture(C.accentDim[1], C.accentDim[2], C.accentDim[3], C.accentDim[4])
            self.label:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
            if self.borderEdges then T.SetBorderColor(self, { C.accent[1], C.accent[2], C.accent[3], 0.6 }) end
        else
            local c = (self.style == "ghost") and { 0, 0, 0, 0 } or C.panel2
            self.bg:SetColorTexture(c[1], c[2], c[3], c[4])
            self.label:SetTextColor(C.text[1], C.text[2], C.text[3])
            if self.borderEdges then T.SetBorderColor(self, C.border) end
        end
    end
    return b
end

-- Kleiner Schließen-Button (X)
function T.CloseButton(parent, onClick)
    local b = T.Button(parent, "X", 24, 24, "ghost")
    b.label:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    b:SetScript("OnClick", onClick)
    return b
end

---------------------------------------------------------------------------
-- Tab-Leiste mit Unterstrich und Zähler
---------------------------------------------------------------------------

function T.Tab(parent, w)
    local b = T.Button(parent, "", w, 32, "ghost")
    b.underline = b:CreateTexture(nil, "ARTWORK")
    b.underline:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
    b.underline:SetPoint("BOTTOMLEFT", 8, 0)
    b.underline:SetPoint("BOTTOMRIGHT", -8, 0)
    b.underline:SetHeight(2)
    b.underline:Hide()
    b.label:SetFont(FONT, 13, "")

    -- Icon vor dem Namen; Ausschnitt ohne den eingebauten Rahmen der Spiel-Icons
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.icon:Hide()

    b.badge = CreateFrame("Frame", nil, b)
    b.badge:SetSize(24, 16)
    b.badge.bg = T.Fill(b.badge, C.panel2)
    b.badge.text = T.Text(b.badge, 10, C.muted)
    b.badge.text:SetPoint("CENTER")
    b.badge.text:SetJustifyH("CENTER")

    -- Platzbedarf: Icon + Name + Zähler (der Zähler wächst mit der Ziffernzahl)
    function b:Measure()
        local iconW = self.hasIcon and (18 + 6) or 0
        local labelW = self.label.GetStringWidth and self.label:GetStringWidth()
        if type(labelW) ~= "number" or labelW <= 0 then labelW = string.len(self.tabLabel or "") * 7.5 end
        local cw = self.badge.text.GetStringWidth and self.badge.text:GetStringWidth()
        if type(cw) ~= "number" or cw <= 0 then cw = string.len(tostring(self.count or "")) * 6 end
        local badgeW = math.max(20, math.ceil(cw + 10))
        self.badge:SetWidth(badgeW)
        return iconW + labelW + 6 + badgeW
    end

    -- Icon, Name und Zähler als Gruppe mittig im Tab
    function b:Layout()
        local total = self:Measure()
        local left = math.max(4, ((self:GetWidth() or total) - total) / 2)
        self.label:ClearAllPoints()
        if self.hasIcon then
            self.icon:ClearAllPoints()
            self.icon:SetPoint("LEFT", left, 1)
            self.label:SetPoint("LEFT", self.icon, "RIGHT", 6, 0)
        else
            self.label:SetPoint("LEFT", left, 1)
        end
        self.badge:ClearAllPoints()
        self.badge:SetPoint("LEFT", self.label, "RIGHT", 6, 0)
    end

    function b:SetTab(label, count, color, active, icon)
        self.tabLabel = label
        self.label:SetText(label)
        self.badge.text:SetText(tostring(count))
        self.count = count
        self.active = active
        self.hasIcon = icon ~= nil
        if icon then
            self.icon:SetTexture(icon)
            self.icon:Show()
        else
            self.icon:Hide()
        end
        self:Layout()

        if active then
            self.underline:Show()
            self.label:SetTextColor(color[1], color[2], color[3])
            self.badge.bg:SetColorTexture(color[1], color[2], color[3], 0.25)
            self.badge.text:SetTextColor(color[1], color[2], color[3])
            if self.icon.SetDesaturated then self.icon:SetDesaturated(false) end
            self.icon:SetAlpha(1)
        else
            self.underline:Hide()
            self.label:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
            self.badge.bg:SetColorTexture(C.panel2[1], C.panel2[2], C.panel2[3], 1)
            self.badge.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
            if self.icon.SetDesaturated then self.icon:SetDesaturated(true) end
            self.icon:SetAlpha(0.6)
        end
    end
    return b
end

---------------------------------------------------------------------------
-- Auswahlfeld mit Pfeilen: [<]  Text  [>]
---------------------------------------------------------------------------

function T.Cycler(parent, width, onStep)
    local c = CreateFrame("Frame", nil, parent)
    c:SetSize(width, 24)
    T.Panel(c, C.panel2)
    c.prev = T.Button(c, "<", 24, 24, "ghost")
    c.prev:SetPoint("LEFT", 0, 0)
    c.prev:SetScript("OnClick", function() onStep(-1) end)
    c.next = T.Button(c, ">", 24, 24, "ghost")
    c.next:SetPoint("RIGHT", 0, 0)
    c.next:SetScript("OnClick", function() onStep(1) end)
    c.text = T.Text(c, 12, C.text)
    c.text:SetPoint("LEFT", 26, 0)
    c.text:SetPoint("RIGHT", -26, 0)
    c.text:SetJustifyH("CENTER")
    c.text:SetWordWrap(false)
    c:EnableMouseWheel(true)
    c:SetScript("OnMouseWheel", function(_, delta) onStep(delta > 0 and -1 or 1) end)
    function c:SetEnabledState(on)
        if on then self.prev:Enable(); self.next:Enable() else self.prev:Disable(); self.next:Disable() end
    end
    return c
end

---------------------------------------------------------------------------
-- Schalter (An/Aus)
---------------------------------------------------------------------------

function T.Toggle(parent, label, get, set)
    local f = CreateFrame("Button", nil, parent)
    f:SetHeight(24)
    f.label = T.Text(f, 12, C.text)
    f.label:SetPoint("LEFT", 0, 0)
    f.label:SetText(label)
    f.track = CreateFrame("Frame", nil, f)
    f.track:SetSize(34, 16)
    f.track:SetPoint("RIGHT", 0, 0)
    f.track.bg = T.Fill(f.track, C.panel2)
    T.Border(f.track)
    f.knob = f.track:CreateTexture(nil, "ARTWORK")
    f.knob:SetSize(12, 12)
    function f:Sync()
        local on = get()
        f.on = on
        f.knob:ClearAllPoints()
        if on then
            f.knob:SetPoint("RIGHT", -2, 0)
            f.knob:SetColorTexture(C.dark[1], C.dark[2], C.dark[3], 1)
            f.track.bg:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
        else
            f.knob:SetPoint("LEFT", 2, 0)
            f.knob:SetColorTexture(C.muted[1], C.muted[2], C.muted[3], 1)
            f.track.bg:SetColorTexture(C.panel2[1], C.panel2[2], C.panel2[3], 1)
        end
    end
    f:SetScript("OnClick", function(self)
        set(not get())
        self:Sync()
    end)
    -- so breit wie Beschriftung + Schalter (für Leisten mit mehreren Schaltern)
    function f:FitWidth()
        local w = math.ceil((f.label:GetStringWidth() or 0) + 10 + 34)
        f:SetWidth(w)
        return w
    end
    f:Sync()
    return f
end

---------------------------------------------------------------------------
-- Schieberegler
---------------------------------------------------------------------------

-- o = { label, min, max, step, get, set, fmt, tip, onChange }
function T.Slider(parent, o)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(36)
    holder:EnableMouse(true)

    holder.label = T.Text(holder, 12, C.text)
    holder.label:SetPoint("TOPLEFT", 0, 0)
    holder.label:SetText(o.label)
    holder.valueText = T.Text(holder, 12, C.accent)
    holder.valueText:SetPoint("TOPRIGHT", 0, 0)
    holder.valueText:SetJustifyH("RIGHT")

    local s = CreateFrame("Slider", nil, holder)
    s:SetOrientation("HORIZONTAL")
    s:SetHeight(14)
    s:SetPoint("TOPLEFT", 0, -18)
    s:SetPoint("TOPRIGHT", 0, -18)
    s:SetMinMaxValues(o.min, o.max)
    s:SetValueStep(o.step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)

    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(C.panel2[1], C.panel2[2], C.panel2[3], 1)
    track:SetPoint("LEFT", 0, 0)
    track:SetPoint("RIGHT", 0, 0)
    track:SetHeight(4)
    local fill = s:CreateTexture(nil, "ARTWORK")
    fill:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.85)
    fill:SetPoint("LEFT", 0, 0)
    fill:SetHeight(4)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(C.text[1], C.text[2], C.text[3], 1)
    thumb:SetSize(8, 14)
    s:SetThumbTexture(thumb)

    holder.slider = s
    holder.opts = o

    local function Round(v)
        return math.floor((v - o.min) / o.step + 0.5) * o.step + o.min
    end
    local function UpdateVisual(v)
        holder.valueText:SetText(o.fmt(v))
        local w = s:GetWidth() or 0
        local frac = (o.max > o.min) and (v - o.min) / (o.max - o.min) or 0
        if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
        fill:SetWidth(math.max(1, w * frac))
    end

    function holder:Sync()
        holder.syncing = true
        local v = o.get()
        s:SetValue(v)
        holder.syncing = false
        UpdateVisual(v)
    end

    s:SetScript("OnValueChanged", function(_, value)
        if holder.syncing then return end
        value = Round(value)
        o.set(value)
        UpdateVisual(value)
        if o.onChange then o.onChange(value) end
    end)
    s:SetScript("OnMouseWheel", function(self, delta)
        local v = Round(self:GetValue() + delta * o.step)
        if v < o.min then v = o.min elseif v > o.max then v = o.max end
        self:SetValue(v)
    end)
    s:SetScript("OnSizeChanged", function() UpdateVisual(Round(s:GetValue() or o.min)) end)

    T.Tooltip(holder, o.label, o.tip)
    s:SetScript("OnEnter", function() holder:GetScript("OnEnter")(holder) end)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return holder
end

---------------------------------------------------------------------------
-- Suchfeld
---------------------------------------------------------------------------

function T.SearchBox(parent, w, placeholder, onChange, h)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(w, h or 26)
    e:SetAutoFocus(false)
    e:SetFont(FONT, 12, "")
    e:SetTextColor(C.text[1], C.text[2], C.text[3])
    e:SetTextInsets(24, 8, 0, 0)
    e:SetMaxLetters(60)
    T.Panel(e, C.panel2)
    local icon = e:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    icon:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", 6, -1)
    e.placeholder = T.Text(e, 12, C.muted)
    e.placeholder:SetPoint("LEFT", 24, 0)
    e.placeholder:SetText(placeholder)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEditFocusGained", function(self) T.SetBorderColor(self, C.accent) end)
    e:SetScript("OnEditFocusLost", function(self) T.SetBorderColor(self, C.border) end)
    e:SetScript("OnTextChanged", function(self)
        local t = self:GetText() or ""
        if t == "" then self.placeholder:Show() else self.placeholder:Hide() end
        onChange(t)
    end)
    return e
end

---------------------------------------------------------------------------
-- Scroll-Liste mit schmaler Leiste und Mausrad
---------------------------------------------------------------------------

function T.ScrollList(parent, step)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(1, 1)
    sf:SetScrollChild(content)

    local bar = CreateFrame("Slider", nil, parent)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(6)
    bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 4, 0)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    T.Fill(bar, C.panel2)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(C.muted[1], C.muted[2], C.muted[3], 0.8)
    thumb:SetSize(6, 40)
    bar:SetThumbTexture(thumb)
    bar:SetScript("OnValueChanged", function(_, v)
        sf:SetVerticalScroll(v)
        if sf.onScroll then sf.onScroll(v) end
    end)
    bar:Hide()

    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(_, delta)
        local _, max = bar:GetMinMaxValues()
        local v = (bar:GetValue() or 0) - delta * step * 3
        if v < 0 then v = 0 elseif v > (max or 0) then v = max or 0 end
        bar:SetValue(v)
    end)
    sf:SetScript("OnSizeChanged", function(self, w)
        content:SetWidth(w)
        if self.lastHeight then self:UpdateRange(self.lastHeight) end
    end)

    function sf:UpdateRange(contentHeight)
        self.lastHeight = contentHeight
        content:SetHeight(math.max(1, contentHeight))
        local max = math.max(0, contentHeight - (self:GetHeight() or 0))
        bar:SetMinMaxValues(0, max)
        if (bar:GetValue() or 0) > max then bar:SetValue(max) end
        if max > 0 then bar:Show() else bar:Hide(); bar:SetValue(0) end
    end
    function sf:ScrollToTop() bar:SetValue(0) end

    sf.content = content
    sf.bar = bar
    return sf
end

---------------------------------------------------------------------------
-- Regler mit festen Stufen (z. B. 10s, 25s, 50s, 1g, 2g ...), Erklärtext und -/+
---------------------------------------------------------------------------
-- o: label, desc, tip, steps (aufsteigend), get, set, fmt(value), onChange(value)

function T.StepSlider(parent, o)
    local steps = o.steps
    local n = #steps
    local holder = CreateFrame("Frame", nil, parent)
    holder:EnableMouse(true)
    holder.opts = o

    holder.label = T.Text(holder, 12, C.text)
    holder.label:SetPoint("TOPLEFT", 0, 0)
    holder.label:SetText(o.label)
    holder.valueText = T.Text(holder, 12, C.accent)
    holder.valueText:SetPoint("TOPRIGHT", 0, 0)
    holder.valueText:SetJustifyH("RIGHT")
    holder.desc = T.Text(holder, 11, C.muted)
    holder.desc:SetPoint("TOPLEFT", 0, -17)
    holder.desc:SetJustifyH("LEFT")
    holder.desc:SetText(o.desc or "")

    holder.minus = T.Button(holder, "-", 22, 18)
    holder.minus:SetPoint("BOTTOMLEFT", 0, 0)
    holder.plus = T.Button(holder, "+", 22, 18)
    holder.plus:SetPoint("BOTTOMRIGHT", 0, 0)

    local s = CreateFrame("Slider", nil, holder)
    s:SetOrientation("HORIZONTAL")
    s:SetHeight(18)
    s:SetPoint("BOTTOMLEFT", holder.minus, "BOTTOMRIGHT", 8, 0)
    s:SetPoint("BOTTOMRIGHT", holder.plus, "BOTTOMLEFT", -8, 0)
    s:SetMinMaxValues(1, n)
    -- WoW liefert vor dem ersten SetValue 0 (nicht nil); OnSizeChanged kann schon beim ersten
    -- Anzeigen kommen, bevor Sync die echten Werte setzt. Noch ohne OnValueChanged: ändert nichts.
    s:SetValue(1)
    s:SetValueStep(1)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(C.panel2[1], C.panel2[2], C.panel2[3], 1)
    track:SetPoint("LEFT", 0, 0)
    track:SetPoint("RIGHT", 0, 0)
    track:SetHeight(4)
    local fill = s:CreateTexture(nil, "ARTWORK")
    fill:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.85)
    fill:SetPoint("LEFT", 0, 0)
    fill:SetHeight(4)
    -- kleine Markierungen für jede Stufe; bei sehr vielen Stufen nur die, die o.majorTick wünscht
    local ticks = {}
    for i = 1, n do
      if n <= 40 or (o.majorTick and o.majorTick(steps[i])) then
        local t = s:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(C.muted[1], C.muted[2], C.muted[3], 0.6)
        t:SetSize(1, 8)
        ticks[i] = t
      end
    end
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(C.text[1], C.text[2], C.text[3], 1)
    thumb:SetSize(10, 16)
    s:SetThumbTexture(thumb)
    holder.slider = s

    local function Nearest(v)
        local best, bd = 1, math.huge
        for i, sv in ipairs(steps) do
            local dd = math.abs(sv - (v or 0))
            if dd < bd then best, bd = i, dd end
        end
        return best
    end
    local function UpdateVisual(i)
        if not i or i < 1 then i = 1 elseif i > n then i = n end -- nie eine Stufe außerhalb der Liste
        holder.valueText:SetText(o.fmt(steps[i]))
        local w = s:GetWidth() or 0
        local frac = n > 1 and (i - 1) / (n - 1) or 0
        fill:SetWidth(math.max(1, w * frac))
        for k, t in pairs(ticks) do
            t:ClearAllPoints()
            t:SetPoint("CENTER", s, "LEFT", n > 1 and w * (k - 1) / (n - 1) or 0, 0)
        end
        if i <= 1 then holder.minus:Disable() else holder.minus:Enable() end
        if i >= n then holder.plus:Disable() else holder.plus:Enable() end
    end

    -- Höhe passend zum Erklärtext (bei schmaler Breite zwei Zeilen)
    function holder:Layout(width)
        self:SetWidth(width)
        self.desc:SetWidth(width)
        local dh = 0
        if o.desc and o.desc ~= "" then
            dh = self.desc.GetStringHeight and self.desc:GetStringHeight() or 0
            if type(dh) ~= "number" or dh <= 0 then dh = 14 end
            dh = dh + 4
        end
        local h = 17 + dh + 22
        self:SetHeight(h)
        return h
    end

    function holder:Sync()
        holder.syncing = true
        local cur = o.get()
        local i = Nearest(cur)
        s:SetValue(i)
        holder.syncing = false
        -- Werte zwischen den Stufen (aus älteren Versionen) auf die nächste Stufe setzen,
        -- damit Anzeige und tatsächlicher Wert übereinstimmen
        if cur ~= steps[i] then o.set(steps[i]) end
        UpdateVisual(i)
    end
    -- für Tests und Voreinstellungen: auf den nächstgelegenen Wert setzen
    function holder:SetActual(v) s:SetValue(Nearest(v)) end

    s:SetScript("OnValueChanged", function(_, value)
        local i = math.floor(value + 0.5)
        if i < 1 then i = 1 elseif i > n then i = n end
        if holder.syncing then return end
        o.set(steps[i])
        UpdateVisual(i)
        if o.onChange then o.onChange(steps[i]) end
    end)
    s:SetScript("OnMouseWheel", function(self, delta)
        local i = math.floor((self:GetValue() or 1) + 0.5) + (delta > 0 and 1 or -1)
        if i < 1 then i = 1 elseif i > n then i = n end
        self:SetValue(i)
    end)
    s:SetScript("OnSizeChanged", function() UpdateVisual(math.floor((s:GetValue() or 1) + 0.5)) end)
    holder.minus:SetScript("OnClick", function() s:SetValue(math.max(1, math.floor((s:GetValue() or 1) + 0.5) - 1)) end)
    holder.plus:SetScript("OnClick", function() s:SetValue(math.min(n, math.floor((s:GetValue() or 1) + 0.5) + 1)) end)

    if o.tip then
        T.Tooltip(holder, o.label, o.tip)
        s:SetScript("OnEnter", function() holder:GetScript("OnEnter")(holder) end)
        s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return holder
end

---------------------------------------------------------------------------
-- Laufender Balken während eines Scans
---------------------------------------------------------------------------

function T.Activity(parent, w)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, 2)
    if f.SetClipsChildren then f:SetClipsChildren(true) end
    T.Fill(f, C.panel2)
    local seg = f:CreateTexture(nil, "ARTWORK")
    seg:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
    seg:SetSize(w * 0.25, 2)
    seg:SetPoint("LEFT", 0, 0)
    local t = 0
    f:SetScript("OnUpdate", function(self, elapsed)
        t = (t + (elapsed or 0) * 0.8) % 1
        local width = self:GetWidth() or w
        seg:SetPoint("LEFT", (width * 1.25) * t - width * 0.25, 0)
    end)
    f:Hide()
    return f
end

---------------------------------------------------------------------------
-- Diagramm: Balken (z. B. Gewinn pro Tag) und/oder Linie (z. B. Summe, Preis)
---------------------------------------------------------------------------
-- chart:SetData({
--   bars   = { Zahl, ... },          -- optional, Lücken als false
--   line   = { Zahl, ... },          -- optional, Lücken als false
--   labels = { "26.11.", ... },      -- x-Achse
--   fmtY   = function(v) -> Text,    -- Achsenbeschriftung
--   tip    = function(i) -> { {links, rechts}, ... }  -- Tooltip pro Spalte
--   lineColor = Farbe, barPos = Farbe, barNeg = Farbe,
-- })

function T.Chart(parent)
    local c = CreateFrame("Frame", nil, parent)
    T.Panel(c, C.panel)
    c.title = T.Text(c, 12, C.text)
    c.title:SetPoint("TOPLEFT", 10, -8)
    c.legend = T.Text(c, 11, C.muted)
    c.legend:SetPoint("TOPRIGHT", -10, -8)
    c.legend:SetJustifyH("RIGHT")

    local plot = CreateFrame("Frame", nil, c)
    plot:SetPoint("TOPLEFT", 62, -30)
    plot:SetPoint("BOTTOMRIGHT", -12, 24)
    c.plot = plot
    c.empty = T.Text(c, 12, C.muted)
    c.empty:SetPoint("CENTER", plot, "CENTER")
    c.empty:SetJustifyH("CENTER")

    c.grid, c.ylabels, c.bars, c.hits, c.lines, c.dots, c.xlabels = {}, {}, {}, {}, {}, {}, {}
    for i = 1, 5 do
        local g = plot:CreateTexture(nil, "BACKGROUND")
        g:SetColorTexture(C.border[1], C.border[2], C.border[3], 0.6)
        g:SetHeight(1)
        c.grid[i] = g
        local y = T.Text(c, 10, C.muted)
        y:SetJustifyH("RIGHT")
        c.ylabels[i] = y
    end
    c.zero = plot:CreateTexture(nil, "ARTWORK")
    c.zero:SetColorTexture(C.muted[1], C.muted[2], C.muted[3], 0.7)
    c.zero:SetHeight(1)

    local function pool(list, i, make)
        local o = list[i]
        if not o then o = make(); list[i] = o end
        return o
    end

    local function hideFrom(list, n)
        for i = n, #list do list[i]:Hide() end
    end

    function c:Draw()
        local d = self.data
        local w, h = plot:GetWidth() or 0, plot:GetHeight() or 0
        if not d or w <= 0 or h <= 0 then return end
        local bars, line = d.bars, d.line
        local n = math.max(bars and #bars or 0, line and #line or 0)

        -- Wertebereich
        local lo, hi, any = math.huge, -math.huge, false
        local function scan(list, withZero)
            if not list then return end
            for _, v in ipairs(list) do
                if v then
                    any = true
                    if v < lo then lo = v end
                    if v > hi then hi = v end
                end
            end
            if withZero and any then
                if lo > 0 then lo = 0 end
                if hi < 0 then hi = 0 end
            end
        end
        scan(bars, true)
        scan(line, bars ~= nil)
        if not any or n == 0 then
            self.empty:SetText(d.emptyText or "Noch keine Daten")
            self.empty:Show()
            hideFrom(self.bars, 1); hideFrom(self.hits, 1); hideFrom(self.lines, 1)
            hideFrom(self.dots, 1); hideFrom(self.xlabels, 1)
            for i = 1, 5 do self.grid[i]:Hide(); self.ylabels[i]:Hide() end
            self.zero:Hide()
            return
        end
        self.empty:Hide()
        if hi == lo then
            local pad = math.abs(hi) * 0.1 + 1
            hi, lo = hi + pad, lo - pad
            if bars and lo < 0 and hi > 0 and (d.forceZeroMin) then lo = 0 end
        end
        local function Y(v) return (v - lo) / (hi - lo) * h end

        -- Raster und Achse
        for i = 1, 5 do
            local v = lo + (hi - lo) * (i - 1) / 4
            local g = self.grid[i]
            g:ClearAllPoints()
            g:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", 0, Y(v))
            g:SetPoint("BOTTOMRIGHT", plot, "BOTTOMRIGHT", 0, Y(v))
            g:Show()
            local lab = self.ylabels[i]
            lab:ClearAllPoints()
            lab:SetPoint("RIGHT", plot, "BOTTOMLEFT", -6, Y(v))
            lab:SetText(d.fmtY and d.fmtY(v) or tostring(math.floor(v + 0.5)))
            lab:Show()
        end
        if bars and lo < 0 and hi > 0 then
            self.zero:ClearAllPoints()
            self.zero:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", 0, Y(0))
            self.zero:SetPoint("BOTTOMRIGHT", plot, "BOTTOMRIGHT", 0, Y(0))
            self.zero:Show()
        else
            self.zero:Hide()
        end

        local slot = w / n
        local function X(i) return (i - 0.5) * slot end

        -- Balken
        local nb = 0
        if bars then
            local pos, neg = d.barPos or C.green, d.barNeg or C.red
            for i, v in ipairs(bars) do
                if v and v ~= 0 then
                    nb = nb + 1
                    local b = pool(self.bars, nb, function() return plot:CreateTexture(nil, "ARTWORK") end)
                    local col = v >= 0 and pos or neg
                    b:SetColorTexture(col[1], col[2], col[3], 0.85)
                    local y0, y1 = Y(0), Y(v)
                    b:ClearAllPoints()
                    b:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", X(i) - slot * 0.32, math.min(y0, y1))
                    b:SetSize(math.max(2, slot * 0.64), math.max(1, math.abs(y1 - y0)))
                    b:Show()
                end
            end
        end
        hideFrom(self.bars, nb + 1)

        -- Linie mit Punkten (Lücken werden übersprungen)
        local nl, nd = 0, 0
        if line then
            local col = d.lineColor or C.accent
            local px, py
            for i, v in ipairs(line) do
                if v then
                    local x, y = X(i), Y(v)
                    nd = nd + 1
                    local dot = pool(self.dots, nd, function() return plot:CreateTexture(nil, "OVERLAY") end)
                    dot:SetColorTexture(col[1], col[2], col[3], 1)
                    dot:SetSize(5, 5)
                    dot:ClearAllPoints()
                    dot:SetPoint("CENTER", plot, "BOTTOMLEFT", x, y)
                    dot:Show()
                    if px and plot.CreateLine then
                        nl = nl + 1
                        local ln = pool(self.lines, nl, function() return plot:CreateLine(nil, "OVERLAY") end)
                        if ln then
                            ln:SetThickness(2)
                            ln:SetColorTexture(col[1], col[2], col[3], 0.9)
                            ln:SetStartPoint("BOTTOMLEFT", plot, px, py)
                            ln:SetEndPoint("BOTTOMLEFT", plot, x, y)
                            ln:Show()
                        end
                    end
                    px, py = x, y
                end
            end
        end
        hideFrom(self.lines, nl + 1)
        hideFrom(self.dots, nd + 1)

        -- x-Beschriftung (höchstens ~8 Stück)
        local step = math.max(1, math.ceil(n / 8))
        local nx = 0
        for i = 1, n do
            if (i - 1) % step == 0 or i == n then
                nx = nx + 1
                local lab = pool(self.xlabels, nx, function()
                    local t = T.Text(c, 10, C.muted)
                    t:SetJustifyH("CENTER")
                    return t
                end)
                lab:ClearAllPoints()
                lab:SetPoint("TOP", plot, "BOTTOMLEFT", X(i), -6)
                lab:SetText(d.labels and d.labels[i] or "")
                lab:Show()
            end
        end
        hideFrom(self.xlabels, nx + 1)

        -- Unsichtbare Spalten für Tooltips
        for i = 1, n do
            local hit = pool(self.hits, i, function()
                local f = CreateFrame("Frame", nil, plot)
                f:EnableMouse(true)
                f.hl = T.Fill(f, { 1, 1, 1, 0.05 }, "HIGHLIGHT")
                f:SetScript("OnEnter", function(self2)
                    self2.hl:Show()
                    local dd = c.data
                    if not dd or not dd.tip then return end
                    GameTooltip:SetOwner(self2, "ANCHOR_RIGHT")
                    for k, ln in ipairs(dd.tip(self2.index) or {}) do
                        if k == 1 then
                            GameTooltip:AddLine(ln[1], C.accent[1], C.accent[2], C.accent[3])
                        else
                            GameTooltip:AddDoubleLine(ln[1], ln[2], 1, 1, 1, 1, 1, 1)
                        end
                    end
                    GameTooltip:Show()
                end)
                f:SetScript("OnLeave", function(self2) self2.hl:Hide(); GameTooltip:Hide() end)
                f.hl:Hide()
                return f
            end)
            hit.index = i
            hit:ClearAllPoints()
            hit:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", (i - 1) * slot, 0)
            hit:SetSize(slot, h)
            hit:Show()
        end
        hideFrom(self.hits, n + 1)
    end

    function c:SetData(d)
        self.data = d
        self:Draw()
    end
    c:SetScript("OnSizeChanged", function(self) self:Draw() end)
    plot:SetScript("OnSizeChanged", function() c:Draw() end)
    return c
end

-- Kennzahl-Karte: Titel klein, Wert groß
function T.StatCard(parent, title)
    local f = CreateFrame("Frame", nil, parent)
    T.Panel(f, C.panel)
    f.title = T.Text(f, 11, C.muted)
    f.title:SetPoint("TOPLEFT", 10, -8)
    f.title:SetText(string.upper(title))
    f.value = T.Text(f, 16, C.text)
    f.value:SetPoint("TOPLEFT", 10, -26)
    f.value:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    f.value:SetWordWrap(false)
    f.sub = T.Text(f, 10, C.muted)
    f.sub:SetPoint("BOTTOMLEFT", 10, 7)
    f.sub:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    f.sub:SetWordWrap(false)
    return f
end
