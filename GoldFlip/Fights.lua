-- GoldFlip: Leveln oder Endgame erkennen (Stufen der Gegner, gegen die du kämpfst).
-- Aus GoldFlip.lua ausgelagert: jede Datei hat ihr eigenes Limit von 200 lokalen Variablen.
local _, ns = ...
local Market = ns.Market
local MAX_LEVEL = Market.core.MAX_LEVEL
local db
Market.Bind(function(d) db = d end)

-- Bei Kampfbeginn und bei jedem Zielwechsel im Kampf wird das Ziel einmal gezählt (je Gegner nur
-- einmal), als Stufe des Gegners minus eigene Stufe (-3 bis +3; Bosse und "??" als +3). Ältere Kämpfe
-- verblassen (Faktor 0,98 je neuem Kampf), so folgt das Ergebnis deiner aktuellen Spielweise.
local DECAY, MIN_FIGHTS = 0.98, 12
local seen, seenN = {}, 0
local function charKey()
    return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
end
Market.FIGHT_MIN = MIN_FIGHTS

function Market.RecordFight(unit)
    unit = unit or "target"
    if not db or not (UnitExists and UnitExists(unit)) then return false end
    if UnitIsPlayer and UnitIsPlayer(unit) then return false end
    if UnitCanAttack and not UnitCanAttack("player", unit) then return false end
    if UnitIsDead and UnitIsDead(unit) then return false end
    local guid = UnitGUID and UnitGUID(unit)
    if guid then
        if seen[guid] then return false end
        seen[guid] = true
        seenN = seenN + 1
        if seenN > 500 then wipe(seen); seenN = 0 end
    end
    local lvl, me = UnitLevel(unit), UnitLevel("player")
    if type(lvl) ~= "number" or type(me) ~= "number" or me <= 0 then return false end
    local cls = UnitClassification and UnitClassification(unit)
    local d
    if lvl < 0 or cls == "worldboss" then d = 3 else d = math.max(-3, math.min(3, lvl - me)) end
    if type(db.fights) ~= "table" then db.fights = {} end
    local f = db.fights[charKey()]
    if type(f) ~= "table" then f = { n = 0, c = {} }; db.fights[charKey()] = f end
    for k, v in pairs(f.c) do f.c[k] = v * DECAY end
    f.c[d] = (f.c[d] or 0) + 1
    f.n, f.t = (f.n or 0) + 1, time()
    return true
end

-- Ergebnis für die Upgrades: Ziele für Treffer/Verteidigung und eine kurze Beschreibung.
-- Zu wenig Kämpfe (oder andere Klasse): auf Stufe 60 Endgame (Bosse), darunter gleichstufige Gegner.
function Market.FightProfile(level, own)
    local f = own and db and type(db.fights) == "table" and db.fights[charKey()]
    local endgame = (level or 60) >= MAX_LEVEL
    local p = { n = f and f.n or 0, endgame = endgame }
    local total, share = 0, { green = 0, yellow = 0, orange = 0, boss = 0 }
    if f and (f.n or 0) >= MIN_FIGHTS then
        for d, v in pairs(f.c) do
            d = tonumber(d)
            total = total + v
            -- Farben wie im Spiel: grün mehr als 2 Stufen tiefer, gelb bis 2 darüber; +3 und "??" beim
            -- Leveln orange, im Endgame Bosse
            local k = d <= -3 and "green" or (d <= 2 and "yellow" or (endgame and "boss" or "orange"))
            share[k] = share[k] + v
        end
    end
    if total > 0 then
        p.caps = ns.FightCaps(f.c, level)
        p.detected = true
        for k, v in pairs(share) do share[k] = v / total end
        p.share = share
        local top, best = "yellow", -1
        for _, k in ipairs({ "green", "yellow", "orange", "boss" }) do
            if share[k] > best then top, best = k, share[k] end
        end
        local word = { green = "grüne Gegner", yellow = "gelbe Gegner", orange = "orange Gegner", boss = "Bosse" }
        p.label = (endgame and "Endgame" or "Leveln") .. ", meist " .. word[top]
        p.top = top
    else
        p.caps = ns.TargetCaps(endgame and 3 or 0, level)
        p.label = endgame and "Endgame" or "Leveln"
    end
    p.long = p.label .. (p.detected and " (aus deinen letzten Kämpfen)" or " (noch zu wenig Kämpfe erfasst)")
    return p
end

local ff = CreateFrame("Frame")
ff:RegisterEvent("PLAYER_REGEN_DISABLED")
ff:RegisterEvent("PLAYER_TARGET_CHANGED")
ff:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_TARGET_CHANGED" and not (UnitAffectingCombat and UnitAffectingCombat("player")) then return end
    pcall(Market.RecordFight, "target")
end)
