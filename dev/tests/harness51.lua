-- Leere Rhythmus-Liste erklärt konkret, woran es liegt (Modell 2): heute erst eine Uhrzeit; heute
-- zwei Uhrzeiten (zählt ab morgen); Uhrzeiten bei verschiedenen Items; genug Daten, aber kein
-- deutlicher Unterschied.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function GetInventoryItemLink() return nil end
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, 7, 0 end end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local L = ns.L
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
local function at(day, hour) return os.time({ year = 2026, month = 11, day = day, hour = hour, min = 30, sec = 0 }) end
local function rec(key, day, hour, price)
  local t = at(day, hour)
  L.RecordCoverage(d, t); L.RecordSeason(d, key, 300, price, 10, t)
end
local function show(day)
  CLOCK = at(day, 22)
  d.finance.view = "RHYTHM"; d.finance.coverage = false
  GoldFlipFrame.tabs[7].scripts.OnClick(GoldFlipFrame.tabs[7])
  return GoldFlipFrame.empty.text, #L.SeasonRows(d)
end

-- 1) heute erst eine Uhrzeit
d.coverage, d.season = {}, {}
rec("300:0:0:0", 27, 13, 1000)
local text, n = show(27)
print(text)
assert(n == 0 and text:find("am selben Tag") and text:find("Heute erst um 13 Uhr"), "eine Uhrzeit erklärt")

-- 2) heute zwei Uhrzeiten: zählt ab morgen
rec("300:0:0:0", 27, 19, 1100)
text = show(27)
assert(text:find("Heute schon 13 und 19 Uhr: zählt ab deinem ersten Scan morgen"), text)

-- 3) zwei Tage mit Vergleich, morgen der dritte
rec("300:0:0:0", 28, 13, 1000); rec("300:0:0:0", 28, 19, 1100); rec("300:0:0:0", 29, 12, 1000)
text = show(29)
print(text)
assert(text:find("Bisher 2 Tage mit 2 Uhrzeiten"), "Fortschritt")
assert(not ns.Market.RhythmHints(L.RhythmProgress(d, at(29, 22))), "noch rotes X")

-- 4) Uhrzeiten zählen bei verschiedenen Items
d.coverage, d.season = {}, {}
for day = 24, 26 do rec("300:0:0:0", day, 13, 1000); rec("300:0:0:0", day, 12, 1000) end
for day = 24, 26 do rec("301:0:0:0", day, 15, 1000); rec("301:0:0:0", day, 16, 1000) end
L.FinalizeSeasonDays(d, at(27, 12))
local pr = L.RhythmProgress(d, at(27, 12))
assert(#pr.hoursOk == 4 and pr.itemsReady == 2)
d.season["300:0:0:0"].h[12] = nil; d.season["301:0:0:0"].h[16] = nil -- je Item nur noch eine Uhrzeit
pr = L.RhythmProgress(d, at(27, 12))
assert(#pr.hoursOk == 2 and pr.itemsReady == 0)
local enough, status = ns.Market.RhythmHints(pr)
print(status)
assert(not enough and status:find("verschiedenen Items") and #status < 90, "verschiedene Items: noch rot")

-- 5) genug Daten, aber kein deutlicher Unterschied
d.coverage, d.season = {}, {}
for day = 24, 27 do rec("300:0:0:0", day, 13, 1000); rec("300:0:0:0", day, 19, 1010) end
text, n = show(28)
L.FinalizeSeasonDays(d, at(28, 12)); text, n = show(28)
print(text)
assert(n == 0 and text:find("1 Item hat genug Daten") and text:find("übliche Preisschwankung"), "kein Unterschied erklärt")

-- 6) mit deutlichem Unterschied erscheint das Item
d.coverage, d.season = {}, {}
for day = 24, 27 do rec("300:0:0:0", day, 13, 1000); rec("300:0:0:0", day, 19, 1300) end
L.FinalizeSeasonDays(d, at(28, 12))
text, n = show(28)
assert(n == 1, "Item mit Rhythmus erscheint")
print("ALLE RHYTHMUS-LEER-TESTS OK")
