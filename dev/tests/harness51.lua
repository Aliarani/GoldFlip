-- Leere Rhythmus-Liste erklärt konkret, woran es liegt: eine Uhrzeit allein (2 Tage, gleiche Zeit)
-- reicht nicht; Uhrzeiten bei verschiedenen Items reichen nicht; genug Daten, aber kein Unterschied.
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
local function show()
  d.finance.view = "RHYTHM"; d.finance.coverage = false
  GoldFlipFrame.tabs[7].scripts.OnClick(GoldFlipFrame.tabs[7])
  return GoldFlipFrame.empty.text, #ns.L.SeasonRows(d)
end

-- 1) An zwei Tagen zur gleichen Zeit gescannt: nur 13 Uhr zählt
d.coverage, d.season = {}, {}
rec("300:0:0:0", 27, 13, 1000); rec("300:0:0:0", 28, 13, 1100)
local text, n = show()
print(text)
assert(n == 0 and text:find("Zählt schon: 13 Uhr") and text:find("Eine Uhrzeit allein reicht nicht"), "eine Uhrzeit erklärt")
local enough = ns.Market.RhythmHints(L.RhythmProgress(d))
assert(not enough, "rotes X")

-- 2) 13 Uhr zählt bei Item A, 15 Uhr bei Item B: noch kein Item mit 2 Uhrzeiten
d.coverage, d.season = {}, {}
rec("300:0:0:0", 27, 13, 1000); rec("300:0:0:0", 28, 13, 1100)
rec("301:0:0:0", 27, 15, 1000); rec("301:0:0:0", 28, 15, 1100)
local pr = L.RhythmProgress(d)
assert(#pr.hoursOk == 2 and pr.itemsReady == 0)
local status
enough, status = ns.Market.RhythmHints(pr)
print(status)
assert(not enough and status:find("verschiedenen Items") and #status < 90, "verschiedene Items: noch rot")

-- 3) Ein Item hat 13 und 15 Uhr, aber gleiche Preise: genug Daten, kein Rhythmus
d.coverage, d.season = {}, {}
for _, day in ipairs({ 27, 28 }) do rec("300:0:0:0", day, 13, 1000); rec("300:0:0:0", day, 15, 1010) end
text, n = show()
print(text)
assert(n == 0 and text:find("1 Item hat genug Daten") and text:find("weniger als 5 %%"), "kein Unterschied erklärt")

-- 4) Mit Unterschied erscheint das Item
d.coverage, d.season = {}, {}
for _, day in ipairs({ 27, 28 }) do rec("300:0:0:0", day, 13, 1000); rec("300:0:0:0", day, 15, 1300) end
text, n = show()
assert(n == 1, "Item mit Rhythmus erscheint")
print("ALLE RHYTHMUS-LEER-TESTS OK")
