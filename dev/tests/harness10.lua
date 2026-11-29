CLOCK = 0
function time(t) if t then return os.time(t) end return CLOCK end
function date(fmt, t) return os.date(fmt, t or CLOCK) end
C_Item = { GetItemInfoInstant = function(id) return id, "", "", "", 0, 0, 0 end } -- Verbrauchsgut
local ns = {}
assert(loadfile(arg[1] .. "/Ledger.lua"))("GoldFlip", ns)
local L, db = ns.L, {}
L.Init(db)
-- 2 Wochen, je 3 Scans/Tag; Fr/Sa teuer (Raid-Tage), Di billig, Uhrzeit egal
for day = 0, 13 do
  for _, hour in ipairs({ 9, 15, 21 }) do
    CLOCK = os.time({ year = 2025, month = 12, day = 1 + day, hour = hour, min = 0 })
    local wd = tonumber(os.date("%w", CLOCK))
    local price = (wd == 5 or wd == 6) and 12500 or (wd == 2 and 8500 or 10000)
    L.RecordSeason(db, "1:0:0:0", 1, price, 100)
  end
end
local rows = L.SeasonRows(db)
assert(#rows == 1)
local r = rows[1]
print("Kaufen:", r.buyLabel, string.format("%.0f", r.buyPct), "Verkaufen:", r.sellLabel, string.format("%.0f", r.sellPct))
assert(r.buyLabel == "Di" and (r.sellLabel == "Fr" or r.sellLabel == "Sa"), "Wochentag erkannt, Uhrzeit ignoriert")
-- Freitagabend: Erwartung höher
CLOCK = os.time({ year = 2025, month = 12, day = 19, hour = 21, min = 30 })
print("Faktor Freitag:", string.format("%.2f", L.SeasonFactor(db, "1:0:0:0")))
assert(L.SeasonFactor(db, "1:0:0:0") > 1.15)
print("WOCHENTAGS-TEST OK")
