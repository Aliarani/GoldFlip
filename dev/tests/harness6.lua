local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local ns = {}
local function load() for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; fire("ADDON_LOADED", "GoldFlip") end
load(); fire("PLAYER_LOGIN")
local d = GoldFlipDB
local F = GoldFlipFrame
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
local function countLog() local n = 0 for _ in pairs(d.log) do n = n + 1 end return n end
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local function scanWith(p)
  AH.pages = { {}, {} }
  local ids = {} for id in pairs(p) do ids[#ids+1] = id end table.sort(ids)
  for i, id in ipairs(ids) do
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = p[id], totalQuantity = 3 })
  end
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
local T = F.tabs
assert(#T == 7 and T[6].tab.id == "LOG" and T[7].tab.id == "FINANCE", "7 Tabs")

for i = 1, 3 do scanWith({ [100]=20, [200]=8000, [300]=500000, [400]=30000 }); CLOCK = CLOCK + 600 end
assert(countLog() == 0, "noch keine Deals, kein Log")
scanWith({ [100]=20, [200]=3000, [300]=200000, [400]=15000 })
print("Log nach Scan 4:", countLog())
assert(countLog() == 4, "2 Snipes + 2 Vendor im Log (inkl. nachgeladenem Item)")
assert(d.log["SNIPE|300:0:0:0"].seen == 1 and d.log["VENDOR|400:0:0:0"].seen == 1, "einmal pro Scan gezählt")
assert(d.log["VENDOR|400:0:0:0"].name == "Langsames Item", "Name nach Nachladen gespeichert")

-- Regler bewegen erzeugt keine neuen Sichtungen
F.gearBtn.scripts.OnClick(F.gearBtn)
local S = {} for _, f in ipairs(allFrames) do if rawget(f, "opts") then S[f.opts.label] = f end end
S["Vendor-Flips anzeigen ab"].slider:SetValue(5); run(1); S["Vendor-Flips anzeigen ab"].slider:SetValue(1); run(1)
assert(d.log["VENDOR|200:0:0:0"].seen == 1, "Regler zählen nicht als Sichtung")

-- Nächster Scan: gleicher Deal nochmal, Arkanit noch billiger
CLOCK = CLOCK + 3600
local t5 = CLOCK
scanWith({ [100]=20, [200]=3000, [300]=150000, [400]=15000 })
local ark = d.log["SNIPE|300:0:0:0"]
assert(d.log["VENDOR|200:0:0:0"].seen == 2 and ark.seen == 2, "zweite Sichtung")
assert(ark.price == 150000 and ark.time == t5, "besserer Fund ersetzt den alten")
local before = ark.profit
-- zwei Scans zum üblichen Preis dazwischen, sonst gilt der Markt als gefallen (drei tiefe Scans in Folge)
for _ = 1, 2 do CLOCK = CLOCK + 600; scanWith({ [100]=20, [200]=3000, [300]=500000, [400]=15000 }) end
CLOCK = CLOCK + 60
scanWith({ [100]=20, [200]=3000, [300]=180000, [400]=15000 })
assert(ark.profit == before and ark.price == 150000 and ark.seen == 3 and ark.last == CLOCK, "schlechterer Fund ändert Bestwert nicht")

-- Log-Tab
T[6].scripts.OnClick(T[6])
assert(F.logCtl.shown and not F.upCtl.shown, "Log-Leiste sichtbar")
assert(T[6].count == 4 and T[6].active)
local R = rows()
assert(#R == 4 and R[1].deal.itemID == 300, "nach Gewinn sortiert")
for i = 2, #R do assert(R[i-1].deal.profit >= R[i].deal.profit) end
print("Log-Zeile 1:", R[1].name.text, "|", R[1].ratio.text, "|", R[1].value.text)
assert(R[1].ratio.text:find("%d%d:%d%d"), "Uhrzeit heute")
assert(R[1].name.text:find("3x"), "Anzahl Sichtungen")
assert(F.hRatio.label.text == "ZEIT" and F.hRatio.shown)
print("Summary:", F.summary.text); assert(F.summary.text:find("4 Einträge"))
-- Tooltip
R[1].scripts.OnEnter(R[1])
-- Filter Art
local K, P = F.logCtl.kinds, F.logCtl.periods
K[2].scripts.OnClick(K[2]); R = rows(); assert(#R == 2 and K[2].active, "nur Snipes")
for _, r in ipairs(R) do assert(r.deal.kind == "SNIPE") end
K[3].scripts.OnClick(K[3]); R = rows(); assert(#R == 2 and R[1].deal.kind == "VENDOR", "nur Vendor")
K[1].scripts.OnClick(K[1])
-- Zeitraum
CLOCK = CLOCK + 2 * 86400
F.tabs[6].scripts.OnClick(F.tabs[6])
P[1].scripts.OnClick(P[1]); R = rows(); assert(#R == 0 and F.empty.text:find("Zeitraum"), "heute nichts")
P[2].scripts.OnClick(P[2]); R = rows(); assert(#R == 4, "7 Tage")
print("Datum statt Uhrzeit:", R[1].ratio.text); assert(R[1].ratio.text:find("%d%d%.%d%d%."))
CLOCK = CLOCK + 8 * 86400
P[2].scripts.OnClick(P[2]); assert(#rows() == 0, "älter als 7 Tage")
P[3].scripts.OnClick(P[3]); assert(#rows() == 4, "alles")
-- Sortieren nach Zeit
F.hRatio.scripts.OnClick(F.hRatio); R = rows(); assert(R[1].deal.time <= R[#R].deal.time, "nach Zeit")
F.hRatio.scripts.OnClick(F.hRatio); F.hRatio.scripts.OnClick(F.hRatio)
-- Suche im Log mit gespeichertem Namen
rawset(F.search, "text", "langsam"); F.search.scripts.OnTextChanged(F.search)
assert(#rows() == 2, "Suche im Log"); rawset(F.search, "text", ""); F.search.scripts.OnTextChanged(F.search)
-- Rechtsklick entfernt
R = rows(); local gone = R[1].deal.logId
R[1].scripts.OnClick(R[1], "RightButton")
assert(d.log[gone] == nil and #rows() == 3 and T[6].count == 3, "Rechtsklick entfernt")
assert(not next(d.ignore), "Entfernen im Log ignoriert das Item nicht")
-- Linksklick sucht im AH
rows()[1].scripts.OnClick(rows()[1], "LeftButton")
-- Persistenz: Neu laden
load()
d = GoldFlipDB
assert(countLog() == 3, "Log bleibt nach Neuladen")
F = GoldFlipFrame
-- Prune auf LOG_MAX
for i = 1, 400 do d.log["SNIPE|f" .. i] = { kind = "SNIPE", itemID = 9000 + i, key = "f" .. i, logId = "SNIPE|f" .. i,
  profit = i * 100, price = 1, target = 1, qty = 1, time = CLOCK, first = CLOCK, last = CLOCK, seen = 1, name = "Fake" .. i } end
fire("AUCTION_HOUSE_SHOW")
scanWith({ [100]=20, [200]=3000, [300]=150000, [400]=15000 })
print("Nach Kürzen:", countLog())
assert(countLog() == 300, "auf 300 gekürzt")
assert(d.log["SNIPE|300:0:0:0"] and d.log["SNIPE|f400"] and not d.log["SNIPE|f1"], "die profitabelsten bleiben")
-- Log leeren mit Abfrage
F.tabs[6].scripts.OnClick(F.tabs[6])
F.logCtl.clear.scripts.OnClick(F.logCtl.clear)
assert(countLog() == 0 and F.logCtl.clear.enabled == false and F.tabs[6].count == 0, "Log geleert")
assert(F.empty.text:find("Noch keine Einträge"))
-- Minimap-Tooltip
GoldFlipMinimapButton.scripts.OnEnter(GoldFlipMinimapButton)
print("ALLE LOG-TESTS OK")
