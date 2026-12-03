-- GoldFlip: Wie verlässlich ist ein Snipe? (ab 1.35)
-- Aus GoldFlip.lua ausgelagert: jede Datei hat ihr eigenes Limit von 200 lokalen Variablen.
---------------------------------------------------------------------------
-- Der übliche Preis eines Snipes ist der Median der Billigstpreise früherer Scans. Bei seltener Ausrüstung
-- (vor allem mit Zufallswert, "... des Affen") ist das oft der Preis eines einzelnen Angebots, das liegen
-- bleibt: Niemand kauft es, der Verkäufer stellt es neu ein, und GoldFlip hält diesen Wunschpreis für üblich.
-- An echten Daten (2.12.2026, 968 Kandidaten an einem Tag) traf das auf die meisten Snipes zu.
-- Darum bekommt jeder Snipe Gründe zum Zweifeln (deal.doubts); hat er einen, ist er unsicher (deal.unsure):
--   family  Variante mit Zufallswert, mehr als FAMILY_FACTOR-mal so teuer wie die anderen Varianten des Items
--   stale   der übliche Preis kommt von einem Angebot, das in vielen Scans unverändert das billigste war
--   nosales kaum Verkäufe gesehen (Median der Messfenster 0)
-- Unsichere Snipes stehen in der Liste hinten, melden keinen "Großer Deal!" und lassen sich ausblenden.
-- Bewusst kein Grund: wenig Verlauf (regelt "Benötigte frühere Scans") und unbekannter Abverkauf (sonst wären in
-- den ersten Stunden nach der Installation alle Snipes unsicher; "Mindest-Abverkauf" blendet sie aus).
local _, ns = ...
local Market = ns.Market
local core = Market.core
local Median, GetInstant = core.Median, core.GetInstant
local db
Market.Bind(function(d) db = d end)

local S = {}
Market.Snipes = S

S.FAMILY_FACTOR = 3   -- so viel teurer als der Median der anderen Varianten ist verdächtig
S.FAMILY_MIN = 3      -- so viele andere Varianten mit Preisverlauf braucht der Vergleich
S.STALE_MIN = 4       -- so oft muss derselbe Preis das günstigste Angebot gewesen sein ...
S.STALE_SHARE = 0.5   -- ... und mindestens in diesem Anteil der gespeicherten Scans

local scanList, family

-- Zu Beginn jeder Auswertung: Einträge des aktuellen Scans merken. Der Index der Varianten entsteht erst,
-- wenn ein Snipe mit Zufallswert ihn braucht (eine Runde über den Scan).
function S.Begin(list)
    scanList, family = list, nil
end

local function Variants(itemID)
    if not family then
        family = {}
        for _, e in ipairs(scanList or {}) do
            if e.med and e.suffix and e.suffix ~= 0 then
                local f = family[e.itemID]
                if not f then f = {}; family[e.itemID] = f end
                f[#f + 1] = e
            end
        end
    end
    return family[itemID]
end

-- Ausrüstung? Nur dort ist "derselbe Preis in vielen Scans" verdächtig; bei Massenware (Stoff, Erz)
-- bleibt der billigste Preis auch dann gleich, wenn laufend gekauft wird.
local function IsGear(e)
    if e.suffix and e.suffix ~= 0 then return true end
    local loc = GetInstant and GetInstant(e.itemID)
    return type(loc) == "string" and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP_IGNORE"
end

-- Häufigster Preis im Verlauf (gleicher Kupferbetrag = sehr wahrscheinlich dieselbe Auktion), wie oft er vorkam
-- und wie viele Scans der Verlauf insgesamt zählt (gewichtet wie der übliche Preis, siehe Prices.lua)
local function Plateau(h)
    local units = Market.Prices.Units(h)
    local count, mode, best, total = {}, nil, 0, 0
    for i, v in ipairs(h) do
        local c = (count[v] or 0) + units[i]
        count[v] = c
        total = total + units[i]
        if c > best or (c == best and v > mode) then mode, best = v, c end
    end
    local steps = Market.Prices.STEPS
    return mode, best / steps, total / steps
end

-- Gründe zum Zweifeln an einem Snipe eintragen. deal: fertiger Snipe (target, rate, instant), e: Eintrag des Scans.
function S.Judge(deal, e)
    local doubts = {}
    local target = deal.target or 0
    if e.suffix and e.suffix ~= 0 then
        local others = {}
        for _, o in ipairs(Variants(e.itemID) or {}) do
            if o.key ~= e.key then others[#others + 1] = o.med end
        end
        if #others >= S.FAMILY_MIN then
            local fm = Median(others)
            if fm and fm > 0 and target > fm * S.FAMILY_FACTOR then
                doubts[#doubts + 1] = "family"
                deal.famMed, deal.famN = fm, #others
            end
        end
    end
    local h = db and db.history and db.history[e.key]
    if type(h) == "table" and #h > 0 and not deal.instant and IsGear(e) then
        local mode, n, total = Plateau(h)
        if n >= S.STALE_MIN and n >= total * S.STALE_SHARE and mode >= target * 0.9 then
            doubts[#doubts + 1] = "stale"
            deal.staleScans, deal.staleOf = math.floor(n + 0.5), math.floor(total + 0.5)
            deal.stalePrice = mode
        end
    end
    if deal.rate and deal.rate <= 0.01 then
        doubts[#doubts + 1] = "nosales"
    end
    if #doubts > 0 then
        deal.doubts, deal.unsure = doubts, true
    else
        deal.doubts, deal.unsure = nil, nil
    end
    return deal.unsure
end

-- Erklärungen für den Tooltip, eine Zeile je Grund
function S.DoubtLines(d)
    local out = {}
    local Money = core.Money
    for _, code in ipairs(d.doubts or {}) do
        if code == "family" then
            out[#out + 1] = string.format("Andere Varianten dieses Items kosten im Median %s (%d Varianten); "
                .. "diese soll %.0f-mal so viel bringen.", Money(math.floor(d.famMed + 0.5)), d.famN,
                (d.target or 0) / d.famMed)
        elseif code == "stale" then
            out[#out + 1] = string.format("Der übliche Preis kommt von einem Angebot zu %s, das in %d von %d Scans "
                .. "unverändert das günstigste war. Zu diesem Preis hat offenbar niemand gekauft.",
                Money(d.stalePrice), d.staleScans, d.staleOf)
        elseif code == "nosales" then
            out[#out + 1] = "In deinen Scans hat sich kaum etwas davon verkauft."
        end
    end
    return out
end

-- Wie viele Snipes sind sicher?
function S.CountSure(list)
    local n = 0
    for _, d in ipairs(list or {}) do if not d.unsure then n = n + 1 end end
    return n
end
