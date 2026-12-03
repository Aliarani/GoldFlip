-- Preisverlauf nach Zeit gewichtet (Prices.lua, ab 1.35): Scans kurz hintereinander zählen anteilig, voller
-- Verlauf legt leichte Nachbarn zusammen, Ausrüstung mit gleichem Preis zählt einmal, Gildenwerte werden eingeordnet,
-- Snipes brauchen gewichtete Scans, Handwerk rechnet mit dem niedrigeren von üblichem und aktuellem Preis.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
-- 700 ist Ausrüstung (Brust), alles andere Handwerkswaren
C_Item.GetItemInfoInstant = function(id)
  if id == 700 then return id, "", "", "INVTYPE_CHEST", 1, 4, 2 end
  return id, "", "", "", 1, 7, 0
end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
local F = GoldFlipFrame
local M = ns.Market
local P = M.Prices
assert(P.GAP == 3 * 3600 and P.STEPS == 36, "voll ab 3 Stunden")
local H, MIN = 3600, 60
local function near(a, b, msg) assert(math.abs(a - b) < 1e-9, (msg or "") .. ": " .. tostring(a) .. " statt " .. tostring(b)) end

-- 1) Gewichte: der Abstand zum nächsten Wert zählt, der neueste zählt voll
local T = 1764000000
P.Record("1:0:0:0", 100, T)
P.Record("1:0:0:0", 100, T + 3 * H)          -- erster Wert: voll
P.Record("1:0:0:0", 100, T + 6 * H)          -- zweiter: voll
P.Record("1:0:0:0", 20, T + 6 * H + 5 * MIN)  -- dritter: 5 Minuten = 1/36
P.Record("1:0:0:0", 20, T + 6 * H + 10 * MIN)
P.Record("1:0:0:0", 20, T + 6 * H + 15 * MIN)
local h = d.history["1:0:0:0"]
assert(#h == 6 and h.t == T + 6 * H + 15 * MIN, "alle Werte bleiben, h.t = neuester")
assert(h.w == "zz000z", "Gewichte als Text: " .. tostring(h.w))
local med, samples, recent = P.Stats(h, 1, 0)
-- früher: Median von 100,100,100,20,20,20 = 60; jetzt zählen die drei schnellen Scans zusammen kaum mehr als einer
assert(med == 100, "drei Scans in 15 Minuten kippen den üblichen Preis nicht: " .. med)
near(samples, (36 + 36 + 1 + 1 + 1 + 36) / 36, "zählende Scans")
assert(recent == nil, "Trend erst ab 4 vollen Werten")
-- ein Wert nach 1 Stunde zählt ein Drittel
P.Record("2:0:0:0", 50, T); P.Record("2:0:0:0", 60, T + H)
assert(d.history["2:0:0:0"].w == "bz", "1 Stunde = 12/36: " .. d.history["2:0:0:0"].w)
near(select(2, P.Usual("2:0:0:0")), (12 + 36) / 36, "Usual zählt gewichtet")
-- gleiche Gewichte: wie der übliche Median (gerade Anzahl: Mitte)
for i = 0, 3 do P.Record("3:0:0:0", ({ 10, 40, 20, 30 })[i + 1], T + i * 4 * H) end
assert(d.history["3:0:0:0"].w == nil, "alle voll: kein Gewichtstext")
assert(P.Usual("3:0:0:0") == 25, "Median 10,20,30,40 = 25")

-- 2) Trend: fällt der Markt über Stunden, zeigt recent es; ein kurzer Ausreißer nicht
for i = 0, 3 do P.Record("4:0:0:0", 100, T + i * 3 * H) end
P.Record("4:0:0:0", 60, T + 12 * H)
P.Record("4:0:0:0", 60, T + 12 * H + 5 * MIN)
local _, s4, r4 = P.Stats(d.history["4:0:0:0"], 4, 0)
assert(s4 >= 4 and r4 == 100, "5 Minuten billiger sind noch kein Trend: " .. tostring(r4))
P.Record("4:0:0:0", 60, T + 15 * H)
P.Record("4:0:0:0", 60, T + 18 * H)
local _, _, r4b = P.Stats(d.history["4:0:0:0"], 4, 0)
assert(r4b == 60, "9 Stunden billiger: Trend " .. tostring(r4b))

-- 3) Voller Verlauf: leichte Nachbarn werden zusammengelegt, der älteste volle Wert bleibt
d.settings.maxHistory = 5
P.Record("5:0:0:0", 500, T)
P.Record("5:0:0:0", 100, T + 3 * H)
for i = 1, 6 do P.Record("5:0:0:0", 100 + i, T + 3 * H + i * 5 * MIN) end
local h5 = d.history["5:0:0:0"]
assert(#h5 == 5 and h5[1] == 500, "ältester Wert bleibt, Dauerscan-Runden zusammengelegt")
near(select(2, P.Stats(h5, 5, 0)), (36 + 6 + 36) / 36, "Zeit geht beim Zusammenlegen nicht verloren")
assert(h5[5] == 106 and string.sub(h5.w, 5) == "z", "neuester Wert unverändert und voll")
-- nur volle Werte: der älteste fällt weg
for i = 0, 6 do P.Record("6:0:0:0", 10 + i, T + i * 3 * H) end
local h6 = d.history["6:0:0:0"]
assert(#h6 == 5 and h6[1] == 12 and h6.w == nil, "ohne leichte Werte fällt der älteste weg")
d.settings.maxHistory = 10

-- 4) Ausrüstung: dieselbe liegengebliebene Auktion zählt einmal, Massenware nicht
for i, p in ipairs({ 500, 500, 500, 500, 300 }) do
  P.Record("700:50:0:0", p, T + i * 3 * H)
  P.Record("800:0:0:0", p, T + i * 3 * H)
end
local mg, sg = P.Usual("700:50:0:0")
local mc, sc = P.Usual("800:0:0:0")
assert(sg == 2 and mg == 400, "Ausrüstung: 500 einmal, 300 einmal: " .. sg .. " / " .. mg)
assert(sc == 5 and mc == 500, "Massenware zählt jeden Scan: " .. sc .. " / " .. mc)
assert(P.IsGear(900, 7) and P.IsGear(700, 0) and not P.IsGear(800, 0), "Zufallswert oder Platz = Ausrüstung")

-- 5) Gildenwerte: neuer anhängen, kurz davor einordnen, viel älter nicht
P.Record("9:0:0:0", 100, T)
P.Record("9:0:0:0", 110, T + 2 * H)            -- erster zählt 24/36
assert(P.RecordShared("9:0:0:0", 120, T + 2 * H + 30 * MIN), "neuer: anhängen")
assert(d.history["9:0:0:0"][3] == 120 and d.history["9:0:0:0"].t == T + 2 * H + 30 * MIN)
assert(d.history["9:0:0:0"].w == "n5z", "2 Std. = 24/36, 30 Min. = 6/36: " .. tostring(d.history["9:0:0:0"].w))
-- eigener Scan 1 Std. später, dann ein Gildenscan 30 Min. vor diesem eigenen Scan
P.Record("9:0:0:0", 130, T + 3 * H + 30 * MIN)  -- 120 zählt 1 Stunde = 12/36
assert(P.RecordShared("9:0:0:0", 125, T + 3 * H), "kurz davor: einordnen")
local h9 = d.history["9:0:0:0"]
assert(#h9 == 5 and h9[4] == 125 and h9[5] == 130, "vor dem neuesten eingefügt")
-- 120 galt jetzt nur 30 Min. (12 - 6 = 6/36), 125 zählt 30 Min. bis zum eigenen Scan (6/36)
assert(string.sub(h9.w, 3) == "55z", "Gewichte nach dem Einordnen: " .. h9.w)
assert(not P.RecordShared("9:0:0:0", 90, T), "älter als 3 Stunden vor dem neuesten: nicht einzuordnen")
assert(not P.RecordShared("9:0:0:0", 90, T + 3 * H + 30 * MIN), "derselbe Zeitpunkt: schon da")
assert(#d.history["9:0:0:0"] == 5)
-- Verlauf von vor 1.35 ohne Zeit: nur, was neuer ist als der letzte eigene Scan
d.history["10:0:0:0"] = { 50, 60 }
d.lastRecordAt = T + 10 * H
assert(not P.RecordShared("10:0:0:0", 70, T + 9 * H), "alter Verlauf: ältere Gildenwerte nicht")
assert(P.RecordShared("10:0:0:0", 70, T + 11 * H) and #d.history["10:0:0:0"] == 3, "alter Verlauf: neuere schon")
assert(d.history["10:0:0:0"].w == nil, "ohne Zeit zählt der alte Wert voll")
-- ohne Verlauf: jeder Gildenwert legt ihn an
assert(P.RecordShared("11:0:0:0", 80, T) and d.history["11:0:0:0"][1] == 80)
-- über die echte Übernahme aus der Gilde
local entry = { from = "Mallory", id = 77, t = T + 3 * H + 20 * MIN }
M.GuildImport(entry, M.GuildEncode({ { id = 9, l = 0, s = 0, p = 128, q = 3 } }))
assert(#d.history["9:0:0:0"] == 6 and d.history["9:0:0:0"][5] == 128, "Gildenscan 10 Min. vor dem eigenen eingeordnet")

-- 6) Snipes: "Benötigte frühere Scans" zählt gewichtet
wipe(d.history)
d.settings.minProfit = 0; d.settings.minSales = 0; d.settings.minSamples = 3
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
local function E(id, price) return { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 },
  minPrice = price, totalQuantity = 20 } end
local function scan(price)
  AH.pages = { { E(1200, price) }, { E(1201, 5000) } }
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
local function isSnipe()
  for _, dl in ipairs(M.core.deals.SNIPE) do if dl.key == "1200:0:0:0" then return true end end
  return false
end
for _ = 1, 3 do scan(10000); CLOCK = CLOCK + 5 * MIN end
scan(5000)
assert(not isSnipe(), "drei Scans in 10 Minuten reichen nicht als Verlauf")
near(select(2, P.Usual("1200:0:0:0")), (1 + 1 + 1 + 36) / 36, "vier schnelle Scans zählen etwas über einen")
CLOCK = CLOCK + 3 * H; scan(10000)
CLOCK = CLOCK + 3 * H; scan(10000)
CLOCK = CLOCK + 3 * H; scan(5000)
assert(isSnipe(), "über Stunden verteilt: Snipe")

-- 7) Handwerk: der niedrigere von üblichem und aktuellem Preis
wipe(d.history)
local G = 10000
for i = 1, 4 do
  CLOCK = CLOCK + 3 * H
  AH.pages = { { E(1300, 10 * G) }, { E(1301, 1 * G) } }
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
d.recipes = d.recipes or {}
d.recipes[4242] = { name = "Testrezept", out = 1300, qty = 1, prof = "Schmiedekunst",
                    reagents = { { id = 1301, n = 2 } }, chars = {}, unlearned = {} }
local function craftRow()
  for _, r in ipairs(M.CraftRows()) do if r.key == "4242" then return r end end
end
-- gerade teurer im AH (Wunschpreis): gerechnet wird mit dem üblichen Preis
CLOCK = CLOCK + 3 * H
AH.pages = { { E(1300, 30 * G) }, { E(1301, 1 * G) } }
F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
local r = craftRow()
assert(r and r.productNow == 30 * G and r.productUsual == 10 * G and r.productPrice == 10 * G,
  "teures Angebot: üblicher Preis zählt")
-- gerade billiger: der aktuelle Preis
CLOCK = CLOCK + 3 * H
AH.pages = { { E(1300, 6 * G) }, { E(1301, 1 * G) } }
F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
r = craftRow()
assert(r and r.productNow == 6 * G and r.productPrice == 6 * G, "billigeres Angebot: aktueller Preis zählt")
-- Tooltip erklärt, womit gerechnet wurde
local lines = {}
GameTooltip.AddLine = function(_, t) lines[#lines + 1] = tostring(t) end
GameTooltip.AddDoubleLine = function(_, a, b) lines[#lines + 1] = tostring(a) .. " " .. tostring(b) end
local TB = TabsByID(F)
TB.CRAFT.scripts.OnClick(TB.CRAFT)
local shown
for _, row in ipairs(F.rows) do
  if row.shown and type(rawget(row, "deal")) == "table" and row.deal.key == "4242" then shown = row end
end
assert(shown, "Rezept in der Liste")
shown.scripts.OnEnter(shown)
local all = table.concat(lines, "\n")
assert(all:find("Gerechnet mit dem aktuellen Preis"), "Tooltip:\n" .. all)

-- 8) API: samples als ganze zählende Scans
local p = GoldFlipAPI.v1.GetPrice(1300)
assert(p and p.median == 10 * G and p.samples == 6 and p.samples == math.floor(p.samples), "samples ganzzahlig: " .. tostring(p and p.samples))
print("ALLE PREISVERLAUF-TESTS OK")
