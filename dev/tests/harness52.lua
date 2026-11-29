-- Rhythmus-Modell 2 über Sitzungen: Der laufende Tag wird gespeichert und beim nächsten Laden
-- an einem späteren Tag ausgewertet (das Item muss dafür nicht erneut im AH stehen).
local SP = arg[2]
dofile(SP .. "/stubs.lua")
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, 7, 0 end end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local L = ns.L
local function at(day, hour) return os.time({ year = 2026, month = 11, day = day, hour = hour, min = 30, sec = 0 }) end

local store = { realms = { R = { season = {} } } }
local db = {}
CLOCK = at(27, 12)
L.BindRhythm(db, store, "R", true)
L.RecordSeason(db, "300:0:0:0", 300, 1000, 10, at(27, 13))
L.RecordSeason(db, "300:0:0:0", 300, 800, 30, at(27, 19))
assert(db.season["300:0:0:0"].day.h[19].p == 800)
L.UnbindRhythm(db)
assert(store.realms.R.season["300:0:0:0"]:find("20261127,"), "laufender Tag gespeichert")

-- gleiche Sitzung am selben Tag: noch nicht ausgewertet
CLOCK = at(27, 21)
L.BindRhythm(db, store, "R", true)
assert(db.season["300:0:0:0"].day and not db.season["300:0:0:0"].h[13], "heute noch offen")
L.UnbindRhythm(db)

-- am nächsten Tag: beim Laden ausgewertet
CLOCK = at(28, 10)
L.BindRhythm(db, store, "R", true)
local s = db.season["300:0:0:0"]
assert(not s.day and s.h[13].n == 1 and s.h[19].n == 1 and s.pd == 1 and #s.lv == 1, "Vortag ausgewertet")
assert(s.h[19].s < 0 and s.h[19].qs > 0, "19 Uhr billiger, mehr Ware")
local p = L.RhythmProgress(db)
assert(p.pairDays == 1 and p.hourDays[13] == 1 and p.todayHours == 0)
L.UnbindRhythm(db)
assert(store.realms.R.season["300:0:0:0"]:match("^2|%d+|2,%d+,[%d%.]+,1|"), "Tage mit Vergleich gespeichert")

-- Wochentage: erst nach 3 früheren Tagen im Vergleichsfenster
db = { season = {} }
for day = 1, 4 do L.RecordSeason(db, "1:0:0:0", 300, day == 4 and 1300 or 1000, 10, at(23 + day, 15)) end
L.FinalizeSeasonDays(db, at(28, 15))
local w = tonumber(os.date("%w", at(27, 15)))
assert(db.season["1:0:0:0"].w[w] and db.season["1:0:0:0"].w[w].n == 1, "4. Tag mit 3 Vortagen verglichen")
for day = 1, 3 do assert(not db.season["1:0:0:0"].w[tonumber(os.date("%w", at(23 + day, 15)))], "zu wenige Vortage") end
print("ALLE RHYTHMUS-SITZUNGS-TESTS OK")
