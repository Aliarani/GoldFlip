-- Fächer ohne Tageszählung (ältere Versionen): die nächste Messung an einem anderen Tag zählt als
-- 2. Tag; vorhandene Daten (zweite Messung zählte nur 1 Tag) werden einmalig über die Abdeckung repariert.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, 7, 0 end end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local L = ns.L
local function at(day, hour) return os.time({ year = 2026, month = 11, day = day, hour = hour, min = 30, sec = 0 }) end

-- 1) Neu messen: Fach aus alter Version (n=1, ohne d), dann Sonntag 19 Uhr
local db = { season = { ["300:0:0:0"] = L.DecodeSeason("1|0|1,500,10|;;;;;;;;;;;;;;;;;;;1,500,10;;;;|;;;;;1,500,10;") } }
assert(db.season["300:0:0:0"].h[19].n == 1 and not db.season["300:0:0:0"].h[19].d)
L.RecordSeason(db, "300:0:0:0", 300, 510, 10, at(29, 19))
local b = db.season["300:0:0:0"].h[19]
assert(b.n == 2 and b.d == 2, "alte Messung zählt als eigener Tag: d=" .. tostring(b.d))

-- 2) Reparatur gespeicherter Daten wie im Spiel: 19 Uhr n=2, d=1 (Fr + So), 3 Uhr n=2, d=1 (zweimal Sa)
local store = { realms = { R = {
  season = { ["300:0:0:0"] = "1|0|4,500,10,1,20261129|;;;2,500,10,1,20785;;;;;;;;;;;;;;;;2,489,53.5,1,20261129;;;;|;;;;;;" },
  coverage = nil,
} } }
local cov = { [5] = { [19] = 1 }, [0] = { [19] = 1 }, [6] = { [3] = 2 } }
store.realms.R.coverage = L.EncodeCoverage(cov)
local d2 = {}
L.BindRhythm(d2, store, "R", true)
local s = d2.season["300:0:0:0"]
assert(s.h[19].d == 2, "19 Uhr an Fr und So gescannt: 2 Tage")
assert(s.h[3].d == 1, "3 Uhr nur samstags: bleibt 1 Tag")
assert(store.realms.R.dayFix == 1, "nur einmal")
local p = L.RhythmProgress(d2)
assert(p.hourOk[19] and not p.hourOk[3])
-- zweites Binden repariert nicht nochmal
s.h[19].d = 1; L.SaveRhythm(d2)
local d3 = {}
L.BindRhythm(d3, store, "R", true)
assert(d3.season["300:0:0:0"].h[19].d == 1, "Reparatur läuft nur einmal")
print("ALLE TAGESZÄHLUNG-REPARATUR-TESTS OK")
