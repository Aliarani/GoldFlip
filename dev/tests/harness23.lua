-- Klick auf eine Zeile hält den Scan an, statt die Liste zu ersetzen; Leeren als eigener Knopf
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
function hooksecurefunc(t, name, fn)
  local orig = t[name]
  t[name] = function(...) local r = table.pack(orig(...)); fn(...); return table.unpack(r, 1, r.n) end
end
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  if id >= 100 and id < 200 then return "Ding " .. id, "l", 0, 1, 1, "", "", 20, "", 1, 120 end
  return oldInfo(id)
end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
local F = GoldFlipFrame
local TB = TabsByID(F)
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
local function E(id, price) return { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = price, totalQuantity = 5 } end
local function fullPages() return { { E(101, 20), E(102, 30) }, { E(103, 40), E(104, 50) }, { E(105, 60), E(106, 10000) } } end
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
-- Blizzard-Suchleiste: schickt eine eigene Browse-Anfrage (ersetzt die Ergebnisse)
local searched
AuctionHouseFrame.SearchBar = { SearchBox = { SetText = function(_, t) searched = t end },
  StartSearch = function() AH.pages = { { E(101, 20) }, {}, {} }; C_AuctionHouse.SendBrowseQuery({ searchString = searched }) end }
fire("AUCTION_HOUSE_SHOW"); run(3)
d.settings.minVendorProfit = 0
TB.VENDOR.scripts.OnClick(TB.VENDOR)

-- 1) Klick während des Scans
AH.pages = fullPages()
F.scanBtn.scripts.OnClick(F.scanBtn)
run(0.35) -- erste Seite da
local R = rows()
assert(#R == 2, "Zwischenstand: 2 Vendor-Flips")
R[2].scripts.OnClick(R[2], "LeftButton")
assert(searched and searched:find("Ding"), "im AH gesucht")
run(5)
R = rows()
print("nach Klick:", #R, F.status.text)
assert(#R == 2, "Treffer bleiben stehen")
assert(F.scanBtn.text == "Scan fortsetzen" and F.status.text:find("angehalten"))
assert(not d.history["101:0:0:0"], "angehaltener Scan zeichnet nichts auf")
assert(next(d.velocity) == nil, "keine falschen Verkäufe aus der Teilsuche")
assert(F.clearBtn.shown and F.clearBtn.enabled ~= false)
-- weitere Klicks: bleibt angehalten, nichts geht verloren
R[1].scripts.OnClick(R[1], "LeftButton"); run(3)
assert(#rows() == 2)
-- 2) Fortsetzen: startet die Abfrage neu, alte Treffer bleiben sichtbar, am Ende vollständig
AH.pages = fullPages()
F.scanBtn.scripts.OnClick(F.scanBtn)
assert(F.scanBtn.text == "Scan läuft ...")
run(0.35)
assert(#rows() >= 2, "während des Fortsetzens nichts verloren")
run(5)
R = rows()
print("nach Fortsetzen:", #R, F.status.text)
assert(#R == 5 and F.status.text:find("6 Items gescannt"))
assert(#d.history["101:0:0:0"] == 1, "einmal aufgezeichnet")

-- 3) Fremde Suche im AH (z. B. Suchleiste von Hand) während des Scans
AH.pages = fullPages()
F.scanBtn.scripts.OnClick(F.scanBtn); run(0.35)
AH.pages = { { E(150, 5) }, {}, {} }
C_AuctionHouse.SendBrowseQuery({ searchString = "Etwas anderes" })
run(5)
assert(F.scanBtn.text == "Scan fortsetzen", "fremde Suche hält an")
assert(#rows() == 5 and #d.history["101:0:0:0"] == 1, "Liste unverändert, keine Aufzeichnung")
-- Upgrade-Tab: dort startet der Knopf einen eigenen Scan, die Pause gilt dem Markt
TB.UPGRADE.scripts.OnClick(TB.UPGRADE)
assert(F.scanBtn.text == "Ausrüstung suchen")
d.settings.minVendorProfit = 0
TB.VENDOR.scripts.OnClick(TB.VENDOR)
assert(F.scanBtn.text == "Scan fortsetzen")

-- 4) Leeren als eigener Knopf
F.clearBtn.scripts.OnClick(F.clearBtn)
assert(#rows() == 0 and F.scanBtn.text == "Markt scannen")
assert(F.status.text:find("Liste geleert") and #d.history["101:0:0:0"] == 1, "Verlauf bleibt")
assert(F.clearBtn.enabled == false, "nichts mehr zu leeren")
TB.LOG.scripts.OnClick(TB.LOG); assert(not F.clearBtn.shown, "nur in Scan-Listen")
d.settings.minVendorProfit = 0
TB.VENDOR.scripts.OnClick(TB.VENDOR)

-- 5) Klick ohne laufenden Scan ändert nichts
AH.pages = fullPages()
F.scanBtn.scripts.OnClick(F.scanBtn); run(5)
assert(#rows() == 5)
R = rows(); R[1].scripts.OnClick(R[1], "LeftButton"); run(5)
assert(#rows() == 5 and F.scanBtn.text == "Markt scannen", "keine Pause ohne Scan")

-- 6) Dauerscan: Klick in der Wartezeit pausiert, Fortsetzen läuft weiter
d.settings.loopPause = 30
AH.pages = fullPages()
F.loopBtn.scripts.OnClick(F.loopBtn); run(5)
local sent = AH.sent
R = rows(); R[1].scripts.OnClick(R[1], "LeftButton"); run(3)
sent = AH.sent
assert(F.loopBtn.text == "Dauer: Pause" and F.scanBtn.text == "Scan fortsetzen")
run(120)
assert(AH.sent == sent, "pausiert: keine weiteren Scans, AH-Ansicht bleibt deine")
assert(#rows() == 5)
AH.pages = fullPages()
F.scanBtn.scripts.OnClick(F.scanBtn); run(5)
assert(F.loopBtn.text == "Dauerscan an" and F.status.text:find("nächster Scan in 30 s"), F.status.text)
AH.pages = fullPages()
run(31); run(5)
assert(AH.sent == sent + 2, "Dauerscan läuft nach dem Fortsetzen weiter")
-- Klick mitten im Dauerscan-Scan
AH.pages = fullPages()
run(30.35)
R = rows(); R[1].scripts.OnClick(R[1], "LeftButton"); run(100)
assert(F.loopBtn.text == "Dauer: Pause" and #rows() == 5)
-- Dauerscan ausschalten hebt die Pause des Dauerscans auf, ein normaler Scan bleibt möglich
F.loopBtn.scripts.OnClick(F.loopBtn)
assert(F.loopBtn.text == "Dauerscan")
AH.pages = fullPages()
F.scanBtn.scripts.OnClick(F.scanBtn); run(5)
assert(F.status.text:find("Items gescannt"))
-- AH schließen hebt die Pause auf
AH.pages = fullPages()
F.scanBtn.scripts.OnClick(F.scanBtn); run(0.35)
R = rows(); R[1].scripts.OnClick(R[1], "LeftButton"); run(1)
AuctionHouseFrame.shown = false; fire("AUCTION_HOUSE_CLOSED"); run(1)
AuctionHouseFrame.shown = true; fire("AUCTION_HOUSE_SHOW"); run(2)
assert(F.scanBtn.text == "Markt scannen" and #rows() == 5, "Treffer bleiben, Pause weg")
print("ALLE PAUSE-/LEEREN-TESTS OK")
