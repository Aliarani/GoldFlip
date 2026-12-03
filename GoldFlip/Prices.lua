-- GoldFlip: Preisverlauf und üblicher Preis (ab 1.35)
-- Aus GoldFlip.lua ausgelagert: jede Datei hat ihr eigenes Limit von 200 lokalen Variablen.
---------------------------------------------------------------------------
-- Der übliche Preis eines Items ist der Median seines Preisverlaufs (db.history[key], Billigstpreis je Scan,
-- höchstens settings.maxHistory Werte). Bis 1.34 zählte jeder Hand-Scan voll (fünf Scans in zehn Minuten
-- bestimmten den halben Median), im Dauerscan alle 30 Minuten (10 Werte = 5 Stunden; der Rhythmus-Faktor
-- rechnete die Tageszeit dann ein zweites Mal ein). Ab 1.35:
--   * Gewicht nach Zeit: Jeder Wert zählt so viel, wie Zeit bis zum nächsten Wert desselben Items verging,
--     voll ab GAP (3 Stunden), sonst anteilig (1 Stunde = ein Drittel, mindestens 1/36). Der neueste Wert zählt
--     immer voll, damit der Trend aktuell bleibt. Kein Wert wird verworfen, auch keiner aus der Gilde.
--     Gespeichert als Text h.w, ein Zeichen je Wert ("0" = 1/36 ... "z" = 36/36); fehlt h.w, zählen alle voll
--     (so sieht auch ein Verlauf von vor 1.35 aus). h.t = Zeit des neuesten Werts.
--   * Ist der Verlauf voll, werden zuerst die zwei leichtesten benachbarten Werte zusammengelegt (zusammen höchstens
--     ein voller Wert; Preis des schwereren, gleich schwer: der neuere), erst dann fällt der älteste weg. So deckt
--     der Verlauf auch im Dauerscan etwa maxHistory mal 3 Stunden ab.
--   * Ausrüstung: derselbe exakte Preis in aufeinanderfolgenden Werten ist dieselbe liegengebliebene Auktion und
--     zählt beim Median zusammen höchstens einmal voll. Massenware nicht: Dort bleibt der Billigstpreis gleich,
--     obwohl laufend gekauft wird.
--   * "Benötigte frühere Scans" vergleicht mit der Summe der Gewichte.
local _, ns = ...
local Market = ns.Market
local core = Market.core
local GetInstant = core.GetInstant
local db
Market.Bind(function(d) db = d end)

local P = {}
Market.Prices = P

P.GAP = 3 * 3600 -- ab diesem Abstand zum nächsten Wert zählt ein Wert voll (Tests setzen 0: jeder Wert voll)
local STEPS = 36  -- Gewichte in 36steln (bei 3 Stunden je 5 Minuten)
P.STEPS = STEPS
local ALPHA = "0123456789abcdefghijklmnopqrstuvwxyz"
local FULL = "z"

local function CharOf(u) return string.sub(ALPHA, u, u) end
local function UnitOf(s, i)
    local c = string.byte(s, i)
    return (c >= 97 and c - 87 or c - 48) + 1
end

-- Gewicht (in 36steln) eines Werts, nach dem der nächste nach gap Sekunden kam
local function GapUnits(gap)
    if not gap or P.GAP <= 0 then return STEPS end
    if gap <= 0 then return 1 end
    local u = math.floor(gap / P.GAP * STEPS + 0.5)
    if u < 1 then return 1 end
    if u > STEPS then return STEPS end
    return u
end

-- gültiger Gewichtstext (passt zur Länge des Verlaufs) oder nil = alle voll
local function WeightsOf(h, n)
    local s = h.w
    if type(s) == "string" and #s == n then return s end
    return nil
end

-- Gewichte aller Werte in 36steln; der neueste zählt voll
function P.Units(h)
    local n = #h
    local s = WeightsOf(h, n)
    local out = {}
    for i = 1, n do out[i] = s and UnitOf(s, i) or STEPS end
    if n > 0 then out[n] = STEPS end
    return out
end

-- Ausrüstung? (Zufallswert oder ein Platz zum Anlegen); je Item-ID gemerkt
local gearCache = {}
function P.IsGear(itemID, suffix)
    if suffix and suffix ~= 0 then return true end
    if not itemID then return false end
    local g = gearCache[itemID]
    if g == nil then
        local loc = GetInstant and GetInstant(itemID)
        g = type(loc) == "string" and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP_IGNORE"
        if loc ~= nil then gearCache[itemID] = g end
    end
    return g
end

-- gewichteter Median; bei genau halbem Gewicht die Mitte der beiden Nachbarn (gleiche Gewichte = üblicher Median)
local function WeightedMedian(vals, wts, m)
    local idx, total = {}, 0
    for i = 1, m do idx[i] = i; total = total + wts[i] end
    table.sort(idx, function(a, b)
        if vals[a] ~= vals[b] then return vals[a] < vals[b] end
        return a < b
    end)
    local half, cum = total / 2, 0
    for k = 1, m do
        local i = idx[k]
        cum = cum + wts[i]
        if cum > half then return vals[i] end
        if cum == half then return (vals[i] + vals[idx[k + 1]]) / 2 end
    end
    return vals[idx[m]]
end

-- je Preisreihe gemerkt, bis sie sich ändert (beim Scan wird jede Reihe sonst mehrfach ausgewertet)
local cache = setmetatable({}, { __mode = "k" })

-- Üblicher Preis aus einer Preisreihe: gewichteter Median, Summe der Gewichte (zählende Scans) und, ab 4 vollen
-- Werten, der Median der letzten drei vollen Werte (Markt gefallen?). Ohne Verlauf: nil, 0.
function P.Stats(h, itemID, suffix)
    if type(h) ~= "table" then return nil, 0, nil end
    local n = #h
    if n == 0 then return nil, 0, nil end
    local s = WeightsOf(h, n)
    local c = cache[h]
    if c and c.n == n and c.first == h[1] and c.last == h[n] and c.id == itemID and c.w == s then
        return c.med, c.samples, c.recent
    end
    local units = P.Units(h)
    local vals, wts, m = h, units, n
    local repeated = false
    for i = 2, n do
        if h[i] == h[i - 1] then repeated = true; break end
    end
    if repeated and P.IsGear(itemID, suffix) then
        vals, wts, m = { h[1] }, { units[1] }, 1
        for i = 2, n do
            if h[i] == h[i - 1] then
                wts[m] = math.min(STEPS, wts[m] + units[i])
            else
                m = m + 1
                vals[m], wts[m] = h[i], units[i]
            end
        end
    end
    local total = 0
    for i = 1, m do total = total + wts[i] end
    local med = WeightedMedian(vals, wts, m)
    local recent
    if total >= 4 * STEPS then
        local rv, rw, k, need = {}, {}, 0, 3 * STEPS
        for i = m, 1, -1 do
            local w = math.min(wts[i], need)
            k = k + 1
            rv[k], rw[k] = vals[i], w
            need = need - w
            if need <= 0 then break end
        end
        recent = math.floor(WeightedMedian(rv, rw, k) + 0.5) -- ganze Kupfer (Export: trend)
    end
    local samples = total / STEPS
    cache[h] = { n = n, first = h[1], last = h[n], id = itemID, w = s, med = med, samples = samples, recent = recent }
    return med, samples, recent
end

local function KeyParts(key)
    local id, _, suffix = string.match(key or "", "^(%d+):(%-?%d+):(%-?%d+)")
    return tonumber(id), tonumber(suffix)
end

-- Üblicher Preis eines Items (Schlüssel "ID:Stufe:Suffix:0") und wie viele Scans zählen
function P.Usual(key)
    local h = key and db and db.history and db.history[key]
    if type(h) ~= "table" then return nil, 0 end
    local id, suffix = KeyParts(key)
    local med, samples = P.Stats(h, id, suffix)
    return med, samples
end

-- Verlauf auf max Werte bringen: die zwei leichtesten Nachbarn (ohne den neuesten) zusammenlegen, solange sie
-- zusammen höchstens voll zählen, sonst den ältesten Wert streichen. s = Gewichtstext oder nil (alle voll).
local function Trim(h, s, max)
    while #h > max do
        local n = #h
        local best, bi
        if s then
            for i = 1, n - 2 do
                local u = UnitOf(s, i) + UnitOf(s, i + 1)
                if u <= STEPS and (not best or u < best) then best, bi = u, i end
            end
        end
        if bi then
            if UnitOf(s, bi) <= UnitOf(s, bi + 1) then h[bi] = h[bi + 1] end
            table.remove(h, bi + 1)
            s = string.sub(s, 1, bi - 1) .. CharOf(best) .. string.sub(s, bi + 2)
        else
            table.remove(h, 1)
            if s then s = string.sub(s, 2) end
        end
    end
    return s
end

local function Store(h, s)
    if s and string.find(s, "[^" .. FULL .. "]") then h.w = s else h.w = nil end
end

-- Neuer Wert zur Zeit t (eigener Scan): der bisher neueste zählt jetzt nach dem Abstand
function P.Record(key, price, t)
    local h = db.history[key]
    if not h then
        h = {}
        db.history[key] = h
    end
    local n = #h
    local s = WeightsOf(h, n)
    if n > 0 then
        local u = GapUnits(h.t and t - h.t)
        if u < STEPS or s then
            s = (s and string.sub(s, 1, n - 1) or string.rep(FULL, n - 1)) .. CharOf(u)
        end
    end
    h[n + 1] = price
    h.t = t
    if s then s = s .. FULL end
    Store(h, Trim(h, s, db.settings.maxHistory or 10))
end

-- Wert aus einem Gildenscan (Zeit t). Neuer als der neueste Wert: wie ein eigener Scan. Kurz davor (weniger als
-- GAP): vor dem neuesten eingefügt, er zählt bis zum neuesten Wert, der Wert davor entsprechend weniger. Älter:
-- nicht mehr einzuordnen (die Zeiten älterer Werte sind nicht gespeichert); Tagespreise und Rhythmus bekommen
-- ihn trotzdem. Verlauf von vor 1.35 (ohne h.t): nur, was neuer ist als der letzte eigene Scan.
function P.RecordShared(key, price, t)
    local h = db.history[key]
    local n = h and #h or 0
    if n == 0 then P.Record(key, price, t); return true end
    local last = h.t
    if not last then
        if t <= (db.lastRecordAt or 0) then return false end
        P.Record(key, price, t)
        return true
    end
    if t > last then P.Record(key, price, t); return true end
    local back = last - t
    if back <= 0 or P.GAP <= 0 or back >= P.GAP then return false end
    local s = WeightsOf(h, n) or string.rep(FULL, n)
    local ub = GapUnits(back)
    local prev = ""
    if n > 1 then
        local up = UnitOf(s, n - 1)
        if up < STEPS then up = math.max(1, up - ub) end
        prev = string.sub(s, 1, n - 2) .. CharOf(up)
    end
    table.insert(h, n, price)
    s = prev .. CharOf(ub) .. FULL
    Store(h, Trim(h, s, db.settings.maxHistory or 10))
    return true
end
