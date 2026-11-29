-- Rhythmus-Fortschritt nach Spielzeiten: welche Uhrzeiten/Wochentage zählen, was als Nächstes
-- gescannt werden sollte (nie Zeiten, zu denen man nicht online war; tagsüber vor nachts).
-- Nachgestellt: Abdeckung aus dem Spiel (Fr 15/16/19, Sa 0/2/3/4/12/13, So 13/17 Uhr).
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function GetInventoryItemLink() return nil end
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, 7, 0 end end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local L = ns.L

local db = { coverage = {}, season = {} }
local function at(day, hour) return os.time({ year = 2026, month = 11, day = day, hour = hour, min = 30, sec = 0 }) end
assert(os.date("%w", at(29, 12)) == "0", "29.11.2026 ist ein Sonntag")
local scans = { { 27, { 15, 16, 19 } }, { 28, { 0, 2, 3, 4, 12, 13 } }, { 29, { 13, 17 } } }
for _, s in ipairs(scans) do
  for _, h in ipairs(s[2]) do
    local t = at(s[1], h)
    L.RecordCoverage(db, t)
    L.RecordSeason(db, "300:0:0:0", 300, 1000 + h, 10, t)
  end
end

local p = L.RhythmProgress(db)
assert(#p.hoursOk == 1 and p.hoursOk[1] == 13, "nur 13 Uhr zählt (Sa und So)")
assert(p.needHours == 1, "für ein Muster fehlt noch 1 Uhrzeit")
assert(#p.hoursOnce == 9, "9 Uhrzeiten erst an einem Tag")
assert(table.concat(p.suggest, ",") == "15,16,17", "Vorschlag tagsüber, nah am letzten Scan: " .. table.concat(p.suggest, ","))
for h = 5, 11 do assert(not p.hourOk[h] and not p.hourOnce[h], "nie gespielte Uhrzeit wird nicht vorgeschlagen: " .. h) end
assert(#p.daysOk == 0 and #p.daysOnce == 3, "Fr, Sa, So erst je eine Woche")

local hText, dText = ns.Market.RhythmHints(p)
print(hText); print(dText)
assert(hText:find("Uhrzeiten, die zählen: 13 Uhr") and hText:find("fehlt noch 1") and hText:find("15, 16 oder 17 Uhr"))
assert(not hText:find("morgens") and not hText:find(" 0 ") , "keine Nachtzeiten")
assert(dText:find("ein Scan pro Tag") and dText:find("Fr, Sa und So: in der nächsten Woche"))

-- eine Woche später: Freitag 20 Uhr und Montag 18 Uhr gescannt
L.RecordCoverage(db, at(30, 18)); L.RecordSeason(db, "300:0:0:0", 300, 1100, 10, at(30, 18))
local fri = os.time({ year = 2026, month = 12, day = 4, hour = 15, min = 30, sec = 0 })
L.RecordCoverage(db, fri); L.RecordSeason(db, "300:0:0:0", 300, 1100, 10, fri)
p = L.RhythmProgress(db)
assert(p.hourOk[15] and p.hourOk[13] and #p.hoursOk == 2 and p.needHours == 0, "15 Uhr zählt jetzt auch")
assert(p.dayOk[5] and #p.daysOk == 1, "Freitag zählt (zwei Freitage)")
hText, dText = ns.Market.RhythmHints(p)
print(hText); print(dText)
assert(hText:find("Reicht für ein erstes Muster") and dText:find("Wochentag, der zählt: Fr"))

-- Tageszählung nach Ortszeit: 0:30 und 13:30 am selben Samstag sind ein Tag
assert(db.season["300:0:0:0"].w[6].d == 1, "Samstag nur ein Tag, auch mit Scan um 0:30")
-- alte Daten mit UTC-Tag (L.Day) werden umgerechnet und nicht doppelt gezählt
local old = { season = {} }
local t0 = at(28, 13)
L.RecordSeason(old, "300:0:0:0", 300, 1000, 10, t0)
local b = old.season["300:0:0:0"].h[13]
b.ld = L.Day(t0) -- so hätte es eine ältere Version gespeichert
old.season["300:0:0:0"].last = nil
L.RecordSeason(old, "300:0:0:0", 300, 1000, 10, t0 + 3600 * 0 + 60 * 25)
assert(b.d == 1, "alter UTC-Tag umgerechnet, gleicher Tag zählt nicht doppelt: " .. tostring(b.d))

-- leere Daten
hText, dText = ns.Market.RhythmHints(L.RhythmProgress({ coverage = {}, season = {} }))
assert(hText:find("Noch keine Scans"))

-- im Fenster: Streifen und Hinweise sichtbar
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
d.coverage, d.season = db.coverage, db.season
d.finance.view = "RHYTHM"; d.finance.coverage = true
local F = GoldFlipFrame
F.tabs[7].scripts.OnClick(F.tabs[7])
assert(F.coverage.shown, "Abdeckung sichtbar")
assert(F.coverage.marks[13].shown and F.coverage.marks[15].shown and not F.coverage.marks[8].shown, "Streifen je Uhrzeit")
assert(F.coverage.hintH.text:find("Uhrzeiten, die zählen"), "Hinweis Uhrzeiten")
assert(not F.coverage.title.text:find("am meisten fehlt"), "kein Nacht-/Morgen-Hinweis mehr")
for _, c in ipairs(F.coverage.cells) do if c.h == 16 then c.scripts.OnEnter(c) break end end
print("ALLE RHYTHMUS-FORTSCHRITT-TESTS OK")
