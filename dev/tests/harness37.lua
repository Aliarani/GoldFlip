local SP = arg[2]
dofile(SP .. "/stubs.lua")
local ns = {}
C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 0, 7, 0 end -- Handwerkswaren
assert(loadfile(arg[1] .. "/Ledger.lua"))("GoldFlip", ns)
local L = ns.L
local fri15 = os.time({ year = 2026, month = 11, day = 27, hour = 15, min = 0 })
local sat00 = os.time({ year = 2026, month = 11, day = 28, hour = 0, min = 0 })
local function rec(db, key, t, p) L.RecordSeason(db, key, 1, p, 10, t) end
local function row(db, key) for _, r in ipairs(L.SeasonRows(db, sat00 + 8 * 86400)) do if r.key == key then return r end end end
-- 1) zwei Messzeiten, eine davon mit Fehlpreis (40x billiger): kein Muster
local db = { season = {} }
for i = 0, 2 do rec(db, "A", fri15 + i * 1300, 400) ; rec(db, "A", sat00 + i * 1300, 10000) end
local r = row(db, "A")
print("Fehlpreis:", r and string.format("%s %+.0f / %s %+.0f / %.0f", r.buyLabel, r.buyPct, r.sellLabel, r.sellPct, r.spread) or "kein Muster")
assert(not r, "Ausreißer ergibt kein Muster")
-- 2) zwei Messzeiten, 80 vs 100: nur eine Sicht, nicht doppelt
db = { season = {} }
-- nur ein Tag (Dauerscan): keine Muster, egal wie viele Scans
for i = 0, 2 do rec(db, "B", fri15 + i * 1300, 80) ; rec(db, "B", sat00 + i * 1300, 100) end
assert(not row(db, "B"), "ein Tag mit vielen Scans ist kein Muster")
-- eine Woche später zu denselben Zeiten wieder: jetzt vorläufiges Muster
for i = 0, 2 do rec(db, "B", fri15 + 7 * 86400 + i * 1300, 80) ; rec(db, "B", sat00 + 7 * 86400 + i * 1300, 100) end
r = row(db, "B")
assert(r and r.preliminary, "vorläufiges Muster")
print("Zwei Zeiten:", r.buyLabel, string.format("%+.1f", r.buyPct), r.sellLabel, string.format("%+.1f", r.sellPct), string.format("%.1f", r.spread))
assert(math.abs(r.spread - 25) < 0.5, "100 statt 80 = 25 % teurer")
assert(r.buyPct > -12 and r.sellPct < 12, "nicht doppelt gezählt")
assert(not (r.buyLabel:find("Uhr") and r.buyLabel:find("^%a%a ")), "nur Uhrzeit oder nur Tag: " .. r.buyLabel)
-- Kodierung behält die Tage
local enc = L.EncodeSeason(db.season.B)
local dec = L.DecodeSeason(enc)
assert(dec.h[15].d == 2 and dec.h[15].ld == db.season.B.h[15].ld, "Tage gespeichert: " .. enc)
assert(L.DecodeSeason("1|0|3,100,5|" .. string.rep(";", 23) .. "|" .. string.rep(";", 6)).all.p == 100, "altes Format lesbar")
-- 3) Abweichungen nie unter -100 %
for _, x in ipairs(L.SeasonRows(db, sat00)) do assert(x.buyPct > -100) end
print("ALLE RHYTHMUS-TESTS OK")
