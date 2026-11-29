-- Rhythmus-Modell 2: Uhrzeiten nur am selben Tag vergleichen, Effekte prüfen, Ausreißer kappen,
-- Speicherformat, altes Format wird erkannt.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
local ns = {}
C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 0, 7, 0 end -- Handwerkswaren
assert(loadfile(arg[1] .. "/Ledger.lua"))("GoldFlip", ns)
local L = ns.L
local function at(day, hour) return os.time({ year = 2026, month = 11, day = day, hour = hour, min = 10, sec = 0 }) end
local function rec(db, key, t, p, q) L.RecordSeason(db, key, 1, p, q or 10, t) end
local function row(db, key, t) for _, r in ipairs(L.SeasonRows(db, t)) do if r.key == key then return r end end end
local function finish(db, day) L.FinalizeSeasonDays(db, at(day, 12)) end

-- 1) Uhrzeit und Tag vermischt (wie im Spiel: 19 Uhr nur Fr/So, 13 Uhr nur Sa/So): der teure Samstag
--    darf nicht als "13 Uhr ist teuer" erscheinen
local db = { season = {} }
rec(db, "A", at(27, 19), 1000)              -- Fr
rec(db, "A", at(28, 13), 3000)              -- Sa (teurer Tag)
rec(db, "A", at(29, 13), 1000); rec(db, "A", at(29, 19), 1000) -- So: gleich
finish(db, 30)
assert(not row(db, "A"), "vermischte Tage ergeben kein Muster")
assert(db.season.A.h[13].n == 1 and db.season.A.h[19].n == 1, "nur der Sonntag ist ein Vergleich")

-- 2) Echter Uhrzeit-Effekt: an 3 Tagen ist 19 Uhr 20 % billiger als 13 Uhr, das Tagesniveau schwankt
db = { season = {} }
for i, lvl in ipairs({ 1000, 1500, 800 }) do
  rec(db, "B", at(23 + i, 13), lvl * 1.1); rec(db, "B", at(23 + i, 19), lvl * 0.9)
end
finish(db, 27)
local r = row(db, "B", at(27, 19))
assert(r, "Muster nach 3 Tagen")
print("Uhrzeit:", r.buyLabel, string.format("%+.1f", r.buyPct), r.sellLabel, string.format("%+.1f", r.sellPct), string.format("%.1f", r.spread), r.hourDays)
assert(r.buyLabel == "19 Uhr" and r.sellLabel == "13 Uhr" and r.hourDays == 3)
assert(math.abs(r.spread - 22.2) < 0.5, "1,1 / 0,9 = 22 % teurer")
assert(not r.preliminary)
assert(L.SeasonFactor(db, "B", at(28, 19)) < 0.95, "Faktor um 19 Uhr")
-- erst 2 Tage: Tendenz, noch nicht geprüft und ohne Faktor
local db2 = { season = {} }
for i = 1, 2 do rec(db2, "B", at(23 + i, 13), 1100); rec(db2, "B", at(23 + i, 19), 900) end
finish(db2, 26)
local r2 = row(db2, "B")
assert(r2 and r2.preliminary and r2.hourDays == 2, "Tendenz nach 2 Tagen")
assert(L.SeasonFactor(db2, "B", at(28, 19)) == nil, "Tendenz zählt nicht für Snipes")
-- 2 Tage mit wechselnder Richtung: keine Tendenz
local db3 = { season = {} }
rec(db3, "B", at(24, 13), 1100); rec(db3, "B", at(24, 19), 900); rec(db3, "B", at(25, 13), 900); rec(db3, "B", at(25, 19), 1100)
finish(db3, 26)
assert(not row(db3, "B"), "Richtung muss an beiden Tagen stimmen")
-- 2 Tage mit nur 2 % Unterschied: keine Tendenz
local db4 = { season = {} }
for i = 1, 2 do rec(db4, "B", at(23 + i, 13), 1010); rec(db4, "B", at(23 + i, 19), 990) end
finish(db4, 26)
assert(not row(db4, "B"), "zu kleiner Unterschied")

-- 3) Zufall statt Muster: Richtung wechselt von Tag zu Tag
db = { season = {} }
for i, f in ipairs({ 1.3, 0.75, 1.25, 0.8 }) do
  rec(db, "C", at(20 + i, 13), 1000 * f); rec(db, "C", at(20 + i, 19), 1000)
end
finish(db, 25)
assert(not row(db, "C"), "wechselnde Richtung ist kein Muster")

-- 4) Ein Lockangebot (40x billiger) an einem Tag, sonst kein Unterschied: wird gekappt
db = { season = {} }
for i = 1, 5 do
  rec(db, "D", at(20 + i, 13), 1000); rec(db, "D", at(20 + i, 19), i == 3 and 25 or 1000)
end
finish(db, 26)
local s, se, sig = L.SeasonStats(db.season.D.h[19], 3)
print(string.format("Ausreißer: Mittel %.3f, Fehler %.3f", s, se))
assert(s > math.log(1 / 1.5) / 5 - 1e-9, "Abweichung gekappt")
assert(not row(db, "D"), "ein Ausreißer macht kein Muster")

-- 5) Viele Scans in einer Stunde zählen als ein Wert
db = { season = {} }
rec(db, "E", at(24, 13), 1000); rec(db, "E", at(24, 13) + 1500, 1200)
assert(db.season.E.day.h[13].n == 2 and math.abs(db.season.E.day.h[13].p - 1100) < 1)

-- 6) Speicherformat: alles bleibt erhalten, laufender Tag eingeschlossen
db = { season = {} }
for i = 1, 3 do rec(db, "F", at(23 + i, 13), 1100, 20); rec(db, "F", at(23 + i, 19), 900, 5) end
rec(db, "F", at(27, 13), 1000, 12) -- laufender Tag
local enc = L.EncodeSeason(db.season.F)
print("Format:", enc:sub(1, 120))
local dec = L.DecodeSeason(enc)
assert(dec.v == 2 and dec.h[13].n == 3 and dec.day.d == 20261127 and dec.day.h[13].p == 1000 and #dec.lv == 3)
assert(math.abs(dec.h[19].s - db.season.F.h[19].s) < 1e-3)
assert(L.EncodeSeason(dec) == enc, "stabil")
-- altes Format (bis 1.29) wird erkannt und nicht gelesen
local old = "1|0|3,100,5|" .. string.rep(";", 23) .. "|" .. string.rep(";", 6)
assert(L.IsOldSeason(old) and L.DecodeSeason(old) == nil and not L.IsOldSeason(enc))
assert(L.IsOldSeason({ all = {}, h = {}, w = {} }), "alte Tabellen ebenso")
-- Zusammenführen: Fächer addieren sich
local m = L.MergeSeason(L.DecodeSeason(enc), L.DecodeSeason(enc))
assert(m.h[13].n == 6 and #m.lv == 3, "Fächer addiert, Tagesniveaus nicht doppelt")
print("ALLE RHYTHMUS-TESTS OK")
