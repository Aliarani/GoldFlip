local SP = arg[2]
dofile(SP .. "/stubs.lua")
local ns = {}
assert(loadfile(arg[1] .. "/Ledger.lua"))("GoldFlip", ns)
local L = ns.L
local db = { velocity = {} }
local t = 1764000000
local K = "1:0:0:0"
-- Dauerscan alle 10 Minuten, 2 Tage lang: echter Abverkauf 1 Stück alle 2 Stunden,
-- Nachschub hält die Menge bei ~20; einmal läuft ein Stapel von 20 ab
local q = 20
for step = 1, 6 * 48 do
  t = t + 600
  if step % 12 == 0 then q = q - 1 end            -- 1 Verkauf / 2 Std. = 12/Tag
  if step % 24 == 0 then q = q + 2 end            -- Nachschub
  local seenQ = q
  if step == 100 then q = q - 20 end               -- abgelaufener Stapel
  if step == 101 then q = q + 20 end               -- neu eingestellt
  L.RecordVelocity(db, { [K] = q }, true, t)
end
local rate, n = L.Velocity(db, K)
print(string.format("geschätzt %.1f/Tag aus %d Fenstern", rate, n))
assert(n >= 5 and rate >= 7 and rate <= 17, "robust gegen abgelaufenen Stapel")
-- altes Format wird verworfen
db.velocity.old = { q = 5, t = t - 3600, n = 5, rate = 999, span = 99999 }
assert(L.Velocity(db, "old") == nil)
L.RecordVelocity(db, { old = 5 }, false, t)
assert(db.velocity.old.rate == nil and L.Velocity(db, "old") == nil, "altes Format neu begonnen")
-- zu wenig Daten
local db2 = { velocity = {} }
L.RecordVelocity(db2, { [K] = 10 }, true, t); L.RecordVelocity(db2, { [K] = 5 }, true, t + 1800)
assert(L.Velocity(db2, K) == nil, "nach 30 Min. noch keine Schätzung")
assert(L.FormatDuration(0.02) == "unter 1 Std." and L.FormatDuration(0.25) == "~6 Std." and L.FormatDuration(2.5) == "~2,5 Tage")
print("ALLE ABVERKAUFS-TESTS OK")
