-- GoldFlip: Scan-Abdeckung (Wochentag x Stunde) und Hinweise zum Rhythmus-Fortschritt.
-- Aus GoldFlip.lua ausgelagert: jede Datei hat ihr eigenes Limit von 200 lokalen Variablen.
-- Gemeinsame Bausteine kommen über Market.core, db über Market.Bind (siehe GoldFlip.lua).
local _, ns = ...
local Market = ns.Market
local core = Market.core
local T = ns.T
local C = T.C
local PAD, FRAME_W = core.PAD, core.FRAME_W
local db
Market.Bind(function(d) db = d end)

local COVER_DAYS = { 1, 2, 3, 4, 5, 6, 0 } -- Mo bis So

function Market.CreateCoverage(f)
    local o = CreateFrame("Frame", nil, f)
    o:SetPoint("TOPLEFT", PAD, -170)
    o:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    o:SetHeight(144)
    T.Panel(o, C.panel)
    o.title = T.Text(o, 12, C.text)
    o.title:SetPoint("TOPLEFT", 10, -8)
    o.title:SetPoint("RIGHT", o, "RIGHT", -10, 0)
    o.title:SetWordWrap(false)
    local cellW = math.floor((FRAME_W - 2 * PAD - 60) / 24)
    local cellH = 10
    o.cells = {}
    o.dayLabels = {}
    for i, w in ipairs(COVER_DAYS) do
        local y = -26 - (i - 1) * cellH
        local lbl = T.Text(o, 9, C.muted)
        lbl:SetPoint("TOPLEFT", 12, y + 1)
        lbl:SetText(ns.L.WEEKDAYS_SHORT[w])
        o.dayLabels[w] = lbl
        for h = 0, 23 do
            local cell = CreateFrame("Frame", nil, o)
            cell:SetSize(cellW - 2, cellH - 2)
            cell:SetPoint("TOPLEFT", 40 + h * cellW, y)
            cell.tex = cell:CreateTexture(nil, "ARTWORK")
            cell.tex:SetAllPoints()
            -- violetter Punkt: Scan aus der Gilde in dieser Stunde
            cell.dot = cell:CreateTexture(nil, "OVERLAY")
            cell.dot:SetSize(4, 4)
            cell.dot:SetPoint("TOPRIGHT", -1, -1)
            cell.dot:SetColorTexture(0.75, 0.45, 1, 1)
            cell.dot:Hide()
            cell.w, cell.h = w, h
            cell:EnableMouse(true)
            cell:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(string.format("%s, %02d-%02d Uhr", ns.L.WEEKDAYS_SHORT[self.w], self.h, (self.h + 1) % 24), 1, 1, 1)
                local n = self.n or 0
                if n > 0 then
                    GameTooltip:AddLine(n == 1 and "1 Scan" or (n .. " Scans"), C.teal[1], C.teal[2], C.teal[3])
                else
                    GameTooltip:AddLine("Noch nie gescannt", C.muted[1], C.muted[2], C.muted[3])
                end
                if (self.shared or 0) > 0 then
                    GameTooltip:AddLine(self.shared == 1 and "1 Scan aus der Gilde" or (self.shared .. " Scans aus der Gilde"),
                        0.75, 0.45, 1)
                end
                local pr = Market.rhythmProgress
                if pr and pr.hourOk[self.h] then
                    GameTooltip:AddLine(string.format("%02d Uhr zählt schon für den Rhythmus.", self.h), 0.4, 0.85, 0.4, true)
                elseif pr and pr.hourTend and pr.hourTend[self.h] then
                    GameTooltip:AddLine(string.format("%02d Uhr zeigt schon eine Tendenz (%d von %d Tagen); geprüft ab %d Tagen.",
                        self.h, pr.hourDays[self.h] or 0, pr.hourMin, pr.hourMin), 0.65, 0.9, 0.45, true)
                elseif pr and pr.hourOnce[self.h] then
                    GameTooltip:AddLine(string.format("%02d Uhr erst an einem Tag gescannt: an einem anderen Tag "
                        .. "nochmal scannen, dann zählt die Uhrzeit.", self.h), 1, 0.82, 0.2, true)
                end
                GameTooltip:Show()
            end)
            cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
            o.cells[#o.cells + 1] = cell
        end
    end
    -- Streifen unter jeder Spalte: grün = Uhrzeit geprüft, hellgrün = Tendenz, gelb = noch zu wenige Tage
    local markY = -26 - 7 * cellH - 1
    o.marks = {}
    for h = 0, 23 do
        local m = o:CreateTexture(nil, "ARTWORK")
        m:SetSize(cellW - 2, 3)
        m:SetPoint("TOPLEFT", 40 + h * cellW, markY)
        m:Hide()
        o.marks[h] = m
    end
    for h = 0, 23, 3 do
        local lbl = T.Text(o, 9, C.muted)
        lbl:SetPoint("TOPLEFT", 40 + h * cellW, markY - 5)
        lbl:SetText(string.format("%02d", h))
    end
    -- Status-Kästchen: rot mit X = zu wenig Daten, grün mit OK = genug; Maus drüber zeigt, was fehlt
    local badge = CreateFrame("Frame", nil, o)
    badge:SetSize(26, 14)
    badge:SetPoint("TOPLEFT", 12, markY - 17)
    badge.bg = badge:CreateTexture(nil, "ARTWORK")
    badge.bg:SetAllPoints()
    badge.label = T.Text(badge, 10, C.text)
    badge.label:SetPoint("CENTER", 0, 0)
    badge:EnableMouse(true)
    badge:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        for _, l in ipairs(Market.rhythmTip or {}) do
            if l == "" or l[1] == "" then
                GameTooltip:AddLine(" ")
            else
                GameTooltip:AddLine(l[1], l[2][1], l[2][2], l[2][3], true)
            end
        end
        GameTooltip:Show()
    end)
    badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    o.badge = badge
    -- Zwei Zeilen: Status (neben dem Kästchen) und Legende der Streifen
    o.hintH = T.Text(o, 10, C.text)
    o.hintH:SetPoint("LEFT", badge, "RIGHT", 8, 0)
    o.hintH:SetPoint("RIGHT", o, "RIGHT", -10, 0)
    o.hintH:SetWordWrap(false)
    o.hintD = T.Text(o, 10, C.muted)
    o.hintD:SetPoint("TOPLEFT", 12, markY - 33)
    o.hintD:SetPoint("RIGHT", o, "RIGHT", -10, 0)
    o.hintD:SetWordWrap(false)
    o:Hide()
    return o
end

-- Hinweistexte zum Rhythmus-Fortschritt (nur Spielzeiten, nie Zeiten, zu denen du nicht online warst)
-- Rückgabe: enough (genug Daten für ein Muster), Statuszeile, Legende, Tooltip-Zeilen
-- ({ text, Farbe } bzw. "" für eine Leerzeile).
-- Leere Rhythmus-Liste: sagen, woran es konkret liegt, statt nur die allgemeine Erklärung
function Market.RhythmEmptyText()
    local L = ns.L
    local pr = L.RhythmProgress(db)
    local enough = Market.RhythmHints(pr)
    local function hours(list, word)
        local o = {}
        for i, h in ipairs(list) do o[i] = string.format("%d", h) end
        return L.JoinList(o, word) .. " Uhr"
    end
    local out = { "Noch kein Rhythmus erkennbar." }
    if enough then
        out[#out + 1] = string.format("%d %s genug Daten, aber der Unterschied zwischen den Zeiten ist nicht "
            .. "deutlich größer als die übliche Preisschwankung. Dann ist es egal, wann du kaufst oder verkaufst. Mit weiteren Tagen "
            .. "kann sich das noch ändern.", pr.itemsReady or 0, (pr.itemsReady == 1) and "Item hat" or "Items haben")
    elseif #pr.playHours == 0 then
        out[#out + 1] = "Für Handwerksmaterialien und Verbrauchsgüter merkt sich GoldFlip bei jedem Markt-Scan Preis "
            .. "und Angebot. Scanne an einem Tag zu 2 verschiedenen Uhrzeiten: Nach " .. pr.tendDays .. " solchen Tagen "
            .. "gibt es eine erste Tendenz, ab " .. pr.hourMin .. " Tagen ist sie geprüft."
    else
        out[#out + 1] = "Der Rhythmus vergleicht Uhrzeiten am selben Tag, damit ein teurer oder billiger Tag nicht "
            .. "als Uhrzeit-Effekt durchgeht. Scanne also an einem Tag zu 2 verschiedenen Uhrzeiten (z. B. mittags "
            .. "und abends). Nach " .. pr.tendDays .. " solchen Tagen gibt es eine erste Tendenz, ab " .. pr.hourMin
            .. " Tagen ist sie geprüft und wird mit jedem Tag genauer."
        local now = {}
        if pr.pairDays > 0 then
            now[#now + 1] = string.format("Bisher %d %s mit 2 Uhrzeiten.", pr.pairDays, pr.pairDays == 1 and "Tag" or "Tage")
        end
        if pr.todayHours >= 2 then
            now[#now + 1] = "Heute schon " .. hours(pr.todayList, "und") .. ": zählt ab deinem ersten Scan morgen."
        elseif pr.todayHours == 1 then
            now[#now + 1] = "Heute erst um " .. hours(pr.todayList, "und") .. ": scanne heute noch zu einer anderen Uhrzeit."
        end
        if #now > 0 then out[#out + 1] = table.concat(now, " ") end
    end
    return table.concat(out, "\n\n")
end

function Market.RhythmHints(pr)
    local L = ns.L
    local function hours(list, word)
        local o = {}
        for i, h in ipairs(list) do o[i] = string.format("%d", h) end
        return L.JoinList(o, word) .. " Uhr"
    end
    local function days(list)
        local o = {}
        for i, w in ipairs(list) do o[i] = L.WEEKDAYS_SHORT[w] end
        return L.JoinList(o)
    end
    -- geprüft werden kann, sobald ein Item selbst 2 Uhrzeiten oder 2 Wochentage hat
    local spread = #pr.hoursOk >= 2 or #pr.daysOk >= 2
    local enough = (pr.itemsReady or 0) > 0
    local status
    if enough then
        status = #pr.hoursOk >= 2 and "Genug Daten: Muster werden geprüft und mit jedem Tag genauer."
            or "Erste Tendenzen möglich. Geprüft ab " .. pr.hourMin .. " Tagen, danach immer genauer."
    elseif spread then
        status = "Noch zu wenig Daten: Die Uhrzeiten zählen bei verschiedenen Items. Weiter scannen."
    elseif #pr.playHours == 0 then
        status = "Noch keine Scans erfasst."
    else
        status = "Noch zu wenig Daten für einen Rhythmus. Zeig mit der Maus auf das Kästchen."
    end
    local legend = string.format("Streifen: grün = geprüft (%d Tage), hellgrün = Tendenz (%d), gelb = zu wenige Tage. Punkt: Gilde.",
        pr.hourMin, pr.tendDays)

    local GREEN, YELLOW, GREY, WHITE = { 0.4, 0.85, 0.4 }, { 1, 0.82, 0.2 }, { 0.7, 0.7, 0.7 }, { 1, 1, 1 }
    local tip = {}
    local function add(text, col) tip[#tip + 1] = { text, col or GREY } end
    add("Uhrzeiten", WHITE)
    add("Verglichen werden Uhrzeiten am selben Tag. Nach " .. pr.tendDays .. " Tagen mit derselben Uhrzeit und "
        .. "einer weiteren gibt es eine erste Tendenz, ab " .. pr.hourMin .. " Tagen ist sie geprüft.")
    if pr.pairDays > 0 then
        add(string.format("Tage mit 2 Uhrzeiten bisher: %d", pr.pairDays), pr.pairDays >= pr.hourMin and GREEN or GREY)
    end
    if #pr.hoursOk > 0 then add("Geprüft: " .. hours(pr.hoursOk, "und"), GREEN) end
    -- weitest fortgeschrittene Uhrzeiten, tagsüber zuerst, höchstens 4
    local cand = {}
    for _, h in ipairs(pr.hoursOnce) do if (pr.hourDays[h] or 0) > 0 then cand[#cand + 1] = h end end
    table.sort(cand, function(a, b)
        local da, db_ = pr.hourDays[a], pr.hourDays[b]
        if da ~= db_ then return da > db_ end
        if (a < 7) ~= (b < 7) then return b < 7 end
        return a < b
    end)
    local progress = {}
    for i = 1, math.min(4, #cand) do
        progress[i] = string.format("%d Uhr (%d von %d)", cand[i], pr.hourDays[cand[i]], pr.hourMin)
    end
    if #progress > 0 then add("Auf dem Weg: " .. table.concat(progress, ", "), YELLOW) end
    if pr.todayHours >= 2 then
        add("Heute gescannt: " .. hours(pr.todayList, "und") .. ". Zählt ab deinem ersten Scan morgen.", GREEN)
    elseif pr.todayHours == 1 then
        add("Heute erst um " .. hours(pr.todayList, "und") .. ". Scanne heute noch zu einer anderen Uhrzeit.", YELLOW)
    end
    if pr.needHours > 0 and #pr.suggest > 0 then
        add("Gut passen (da warst du schon online):", GREY)
        for _, h in ipairs(pr.suggest) do add(string.format("    %d Uhr", h), YELLOW) end
    elseif #pr.playHours == 0 then
        add("Scanne zu deinen üblichen Spielzeiten, mittags und abends, an mehreren Tagen.", YELLOW)
    end
    add("")
    add("Wochentage", WHITE)
    add("Ein Tag wird mit den Tagen davor verglichen. Erste Tendenz nach etwa 1 Woche, geprüft nach etwa "
        .. pr.dayMin .. " Wochen; ein Scan pro Tag reicht.")
    if #pr.daysOk > 0 then add("Geprüft: " .. days(pr.daysOk), GREEN) end
    if #pr.daysOnce > 0 then add("Noch zu wenige Wochen: " .. days(pr.daysOnce), YELLOW) end
    add("")
    add("Tendenzen erscheinen früh und werden mit jedem Tag genauer. Für Snipes zählt ein Muster erst, wenn es geprüft ist.")
    return enough, status, legend, tip
end

function Market.RefreshCoverage(o)
    local grid, covered, gaps = ns.L.Coverage(db)
    local max = 1
    for w = 0, 6 do for h = 0, 23 do if grid[w][h] > max then max = grid[w][h] end end end
    for _, cell in ipairs(o.cells) do
        local n = grid[cell.w][cell.h]
        cell.n = n
        local sh = db.coverageShared and db.coverageShared[cell.w] and db.coverageShared[cell.w][cell.h] or 0
        cell.shared = sh
        if sh > 0 then cell.dot:Show() else cell.dot:Hide() end
        if n > 0 then
            cell.tex:SetColorTexture(C.teal[1], C.teal[2], C.teal[3], 0.35 + 0.65 * (n / max))
        else
            cell.tex:SetColorTexture(C.border[1], C.border[2], C.border[3], 0.6)
        end
    end
    local last = db.coverage and db.coverage.last
    local lastTxt = last and ("zuletzt erfasst " .. (date("%d.%m.", last) == date("%d.%m.") and "heute" or date("%d.%m.", last))
        .. date(" %H:%M", last)) or "noch kein Scan erfasst"
    local text
    if covered >= 168 then
        text = string.format("Scan-Abdeckung: alle 168 Stunden  ·  %s", lastTxt)
    else
        text = string.format("Scan-Abdeckung: %d von 168 Stunden  ·  %s", covered, lastTxt)
    end
    text = text .. T.Hex(C.muted) .. "  ·  " .. (db.realmKey or "?") .. "|r"
    o.title:SetText(text)
    -- Fortschritt zum Rhythmus: Spalten markieren, Wochentage einfärben, Hinweise
    local pr = ns.L.RhythmProgress(db)
    Market.rhythmProgress = pr
    for h = 0, 23 do
        local m = o.marks[h]
        if pr.hourOk[h] then
            m:SetColorTexture(0.4, 0.85, 0.4, 0.9); m:Show()
        elseif pr.hourTend[h] then
            m:SetColorTexture(0.65, 0.9, 0.45, 0.55); m:Show()
        elseif pr.hourOnce[h] then
            m:SetColorTexture(1, 0.82, 0.2, 0.8); m:Show()
        else
            m:Hide()
        end
    end
    for w, lbl in pairs(o.dayLabels) do
        local col = pr.dayOk[w] and { 0.4, 0.85, 0.4 } or (pr.dayOnce[w] and { 1, 0.82, 0.2 }) or C.muted
        lbl:SetTextColor(col[1], col[2], col[3])
    end
    local enough, status, legend, tip = Market.RhythmHints(pr)
    Market.rhythmTip, Market.rhythmEnough = tip, enough
    if enough then
        o.badge.bg:SetColorTexture(0.2, 0.55, 0.25, 0.95)
        o.badge.label:SetText("OK")
    else
        o.badge.bg:SetColorTexture(0.75, 0.15, 0.15, 0.95)
        o.badge.label:SetText("X")
    end
    o.hintH:SetText(status)
    o.hintD:SetText(legend)
    o.covered, o.gaps = covered, gaps
    return covered, gaps
end
