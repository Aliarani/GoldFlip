-- Rhythmus-Fortschritt nach Spielzeiten (Modell 2): Eine Uhrzeit zählt nach 3 Tagen, an denen sie
-- zusammen mit einer anderen Uhrzeit desselben Tages gescannt wurde. Vorschläge nur zu Zeiten, zu
-- denen man schon online war, tagsüber vor nachts.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function GetInventoryItemLink() return nil end
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, 7, 0 end end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local L = ns.L

local db = { coverage = {}, season = {} }
local function at(day, hour) return os.time({ year = 2026, month = 11, day = day, hour = hour, min = 30, sec = 0 }) end
local function scan(day, hour, price)
  local t = at(day, hour)
  L.RecordCoverage(db, t)
  L.RecordSeason(db, "300:0:0:0", 300, price or (1000 + hour), 10, t)
end
-- wie im Spiel: Fr 15/16/19, Sa 0/2/3/4/12/13, So 13/17/19/20
for _, s in ipairs({ { 27, { 15, 16, 19 } }, { 28, { 0, 2, 3, 4, 12, 13 } }, { 29, { 13, 17, 19, 20 } } }) do
  for _, h in ipairs(s[2]) do scan(s[1], h) end
end
local now = at(29, 20) + 600
local p = L.RhythmProgress(db, now)
assert(#p.hoursOk == 0 and p.needHours == 2, "noch keine Uhrzeit mit 3 Tagen")
assert(p.pairDays == 2, "Fr und Sa ausgewertet: 2 Tage mit Vergleich")
assert(p.hourDays[15] == 1 and p.hourDays[13] == 1 and p.hourDays[20] == nil, "So läuft noch")
assert(p.todayHours == 4 and table.concat(p.todayList, ",") == "13,17,19,20", "heute 4 Uhrzeiten")
for h = 5, 11 do assert(not p.hourOnce[h], "nie gespielte Uhrzeit: " .. h) end
assert(#p.suggest == 3)
for _, h in ipairs(p.suggest) do assert(h >= 7, "keine Nachtzeit vorgeschlagen: " .. h) end

local function tipText(tip) local o = {} for _, l in ipairs(tip) do o[#o + 1] = type(l) == "table" and l[1] or "" end return table.concat(o, "\n") end
local enough, status, legend, tip = ns.Market.RhythmHints(p)
print(status); print(legend); print(tipText(tip))
assert(not enough and status:find("zu wenig Daten"), "rotes X")
assert(#status < 90 and #legend < 110, "kurze Zeilen")
local tt = tipText(tip)
assert(tt:find("am selben Tag") and tt:find("Heute gescannt: 13, 17, 19 und 20 Uhr") and tt:find("15 Uhr %(1 von 3%)"))
assert(not tt:find("    0 Uhr") and not tt:find("    3 Uhr"), "keine Nachtzeiten im Vorschlag")

-- zwei weitere Tage mit 13 und 19 Uhr: beide Uhrzeiten zählen, das Item ist bereit
scan(30, 13); scan(30, 19); scan(1 + 30, 13) -- 1.12. ist Tag 31 nach os.time-Normalisierung
scan(31, 19); scan(32, 12)
p = L.RhythmProgress(db, at(32, 12) + 600)
print("zählt:", table.concat(p.hoursOk, ","), "bereit:", p.itemsReady)
assert(p.hourOk[13] and p.hourOk[19] and p.needHours == 0 and p.itemsReady == 1, "13 und 19 Uhr zählen")
for h = 0, 23 do
  if p.hourTend[h] then assert(p.hourOnce[h] and not p.hourOk[h] and p.hourDays[h] == 2, "Tendenz: 2 Tage " .. h) end
  if p.hourOnce[h] and (p.hourDays[h] or 0) == 2 then assert(p.hourTend[h], "2 Tage = hellgrün " .. h) end
end
enough, status = ns.Market.RhythmHints(p)
assert(enough and status:find("Genug Daten"), "grünes OK")

-- leere Daten
enough, status = ns.Market.RhythmHints(L.RhythmProgress({ coverage = {}, season = {} }))
assert(not enough and status:find("Noch keine Scans"))

-- im Fenster: Streifen und Hinweise sichtbar
CLOCK = at(32, 12) + 600
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
d.coverage, d.season = db.coverage, db.season
d.finance.view = "RHYTHM"; d.finance.coverage = true
local F = GoldFlipFrame
F.tabs[7].scripts.OnClick(F.tabs[7])
assert(F.coverage.shown, "Abdeckung sichtbar")
assert(F.coverage.marks[13].shown and F.coverage.marks[15].shown and not F.coverage.marks[8].shown, "Streifen je Uhrzeit")
assert(F.coverage.hintH.text:find("Genug Daten"), "Statuszeile")
assert(F.coverage.badge.label.text == "OK", "grünes Kästchen bei genug Daten")
F.coverage.badge.scripts.OnEnter(F.coverage.badge)
d.coverage, d.season = { [6] = { [13] = 1 } }, {}
ns.Market.RefreshCoverage(F.coverage)
assert(F.coverage.badge.label.text == "X" and F.coverage.hintH.text:find("zu wenig Daten"), "rotes X")
F.coverage.badge.scripts.OnEnter(F.coverage.badge)
for _, c in ipairs(F.coverage.cells) do if c.h == 16 then c.scripts.OnEnter(c) break end end
-- Umschalten auf die Übersicht blendet Abdeckung und Diagramme aus
local V = F.finCtl.views
assert(V[1].viewId == "OVERVIEW")
V[1].scripts.OnClick(V[1])
assert(not F.coverage.shown and not F.hourChart.shown and not F.dayChart.shown, "Rhythmus-Teile hinter der Übersicht")
-- auch aus der Diagramm-Ansicht des Rhythmus heraus
d.finance.coverage = false
V[4].scripts.OnClick(V[4]); assert(F.hourChart.shown)
V[1].scripts.OnClick(V[1])
assert(not F.hourChart.shown and not F.dayChart.shown and not F.empty.shown, "Diagramme ausgeblendet")
print("ALLE RHYTHMUS-FORTSCHRITT-TESTS OK")
