-- Kategorien bei Snipes/Vendor; Auctionator-Suche für Items mit Namenszusatz
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local sounds = 0
function PlaySound() sounds = sounds + 1 end
-- 201 Waffe, 202 Rüstung, 203 Handwerk, 204 Trank, 205 Rezept, 206 Haustier (Sonstiges/2), 207 Tasche, 208 Reittier
local CLS = { [201] = { 2, 7 }, [202] = { 4, 2 }, [203] = { 7, 5 }, [204] = { 0, 1 }, [205] = { 9, 1 },
              [206] = { 15, 2 }, [207] = { 1, 0 }, [208] = { 15, 5 }, [700] = { 4, 6 } }
C_Item.GetItemInfoInstant = function(id) local c = CLS[id] or { 15, 4 } return id, "", "", "", 1, c[1], c[2] end
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  if id == 700 then return "Meisterhandschuhe", "[l]", 2, 50, 45, "", "", 1, "INVTYPE_HAND", 1, 3000 end
  if CLS[id] then return "Ding " .. id, "l", 2, 1, 1, "", "", 1, "", 1, 10 end
  return oldInfo(id)
end
C_AuctionHouse.GetItemKeyInfo = function(ik) if ik.itemID == 700 then return { itemID = 700, itemName = "Meisterhandschuhe des feurigen Zorns" } end return { itemID = ik.itemID, itemName = "Ding " .. ik.itemID } end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; ns.Market.Prices.GAP = 0 -- jeder Scan zählt voll (wie bis 1.34)
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
local F = GoldFlipFrame
local TB = TabsByID(F)
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
local function E(id, price, suf) return { itemKey = { itemID = id, itemLevel = id == 700 and 50 or 0, itemSuffix = suf or 0, battlePetSpeciesID = 0 }, minPrice = price, totalQuantity = 3 } end
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
-- Verlauf, damit alles Snipes werden
local all = { 201, 202, 203, 204, 205, 206, 207, 208 }
local function scan(price)
  AH.pages = { {}, {} }
  for i, id in ipairs(all) do table.insert(AH.pages[(i % 2) + 1], E(id, price)) end
  table.insert(AH.pages[1], E(700, price, 1234))
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
d.settings.minProfit = 0
-- Preise schwanken (sonst wäre der übliche Preis ein liegengebliebenes Angebot: unsicher, ohne Meldung, ab 1.35)
for i = 1, 4 do scan(100000 + i * 1000); CLOCK = CLOCK + 3600 end
d.settings.alertProfit = 1
local c0 = #chat
d.catFilter.SNIPE = { GEAR = true } -- Meldungen nur für Ausrüstung
scan(20000)
local alerts = {}
for i = c0 + 1, #chat do if chat[i]:find("Großer Deal") then alerts[#alerts + 1] = chat[i] end end
print("Meldungen:", #alerts)
assert(#alerts == 3, "nur Ausrüstung gemeldet (Waffe, Rüstung, Handschuhe)")
wipe(d.catFilter.SNIPE)
TB.SNIPE.scripts.OnClick(TB.SNIPE)
assert(F.catCtl.shown and #rows() == 9, "ohne Auswahl alles: " .. #rows())
assert(F.catCtl.all.active, "Alle aktiv")
local function btn(id) for _, b in ipairs(F.catCtl.cats) do if b.cat == id then return b end end end
print("Knöpfe:", btn("GEAR").text, "|", btn("PET").text)
assert(btn("GEAR").text:find("3") and btn("PET").text:find("2"), "Anzahl je Kategorie")
-- Handwerk wählen
btn("TRADE").scripts.OnClick(btn("TRADE"))
local R = rows()
assert(#R == 1 and R[1].deal.itemID == 203 and btn("TRADE").active and not F.catCtl.all.active)
-- zusätzlich Haustiere
btn("PET").scripts.OnClick(btn("PET"))
R = rows(); local ids = {} for _, r in ipairs(R) do ids[r.deal.itemID] = true end
assert(#R == 3 and ids[203] and ids[206] and ids[208], "Mehrfachauswahl, Reittier zählt zu Haustieren")
print("Fußzeile:", F.summary.text)
-- Handwerk wieder abwählen
btn("TRADE").scripts.OnClick(btn("TRADE"))
assert(#rows() == 2)
-- Rezepte, Verbrauch, Sonstiges
btn("PET").scripts.OnClick(btn("PET"))
btn("RECIPE").scripts.OnClick(btn("RECIPE")); assert(#rows() == 1 and rows()[1].deal.itemID == 205)
btn("RECIPE").scripts.OnClick(btn("RECIPE"))
btn("OTHER").scripts.OnClick(btn("OTHER")); assert(#rows() == 1 and rows()[1].deal.itemID == 207)
-- Alle setzt zurück
F.catCtl.all.scripts.OnClick(F.catCtl.all)
assert(#rows() == 9 and F.catCtl.all.active)
-- Vendor hat eine eigene Auswahl
btn("GEAR").scripts.OnClick(btn("GEAR"))
TB.VENDOR.scripts.OnClick(TB.VENDOR)
assert(F.catCtl.shown and F.catCtl.all.active, "Vendor eigene Auswahl")
TB.SNIPE.scripts.OnClick(TB.SNIPE)
assert(btn("GEAR").active and #rows() == 3)
-- nicht in Log, Finanzen ...
TB.LOG.scripts.OnClick(TB.LOG); assert(not F.catCtl.shown)
TB.SNIPE.scripts.OnClick(TB.SNIPE)

-- Auctionator: Variante -> normale Suche mit Grundnamen, sonst exakt
local multi, exact
Auctionator = { API = { v1 = {
  MultiSearch = function(c, t) multi = t[1] end,
  MultiSearchExact = function(c, t) exact = t[1] end } } }
local glove; for _, r in ipairs(rows()) do if r.deal.itemID == 700 then glove = r end end
c0 = #chat
glove.scripts.OnClick(glove, "LeftButton")
print("Variante:", multi, exact, chat[#chat])
assert(multi == "Meisterhandschuhe" and exact == nil, "alle Varianten suchen")
assert(chat[#chat]:find("gesucht ist: Meisterhandschuhe des feurigen Zorns"))
multi, exact = nil, nil
local sword; for _, r in ipairs(rows()) do if r.deal.itemID == 201 then sword = r end end
sword.scripts.OnClick(sword, "LeftButton")
assert(exact == "Ding 201" and multi == nil, "ohne Zusatz exakt")
-- ältere Auctionator-Version ohne MultiSearch: exakte Suche als Ersatz
Auctionator.API.v1.MultiSearch = nil; multi, exact = nil, nil
glove.scripts.OnClick(glove, "LeftButton")
assert(exact == "Meisterhandschuhe")
print("ALLE KATEGORIE-/VARIANTEN-TESTS OK")
-- Varianten direkt in Blizzards Kaufen-Ansicht öffnen
local opened, tabClicked
AuctionHouseFrameBuyTab = { Click = function() tabClicked = true end }
AuctionHouseFrame.SelectBrowseResult = function(self, br) opened = br end
multi, exact = nil, nil
glove.scripts.OnClick(glove, "LeftButton")
assert(opened and opened.itemKey.itemID == 700 and opened.itemKey.itemSuffix == 1234 and opened.itemKey.itemLevel == 50, "genau diese Variante")
assert(tabClicked and not multi and not exact, "Kaufen-Reiter, keine Textsuche")
-- Items ohne Zusatz weiter über Auctionator exakt
opened = nil
sword.scripts.OnClick(sword, "LeftButton")
assert(not opened and exact == "Ding 201")
-- schlägt das Öffnen fehl: Auctionator-Suche als Ersatz
AuctionHouseFrame.SelectBrowseResult = function() error("geht nicht") end
Auctionator.API.v1.MultiSearch = function(c, t) multi = t[1] end
multi = nil
glove.scripts.OnClick(glove, "LeftButton")
assert(multi == "Meisterhandschuhe")
print("ALLE DIREKT-ÖFFNEN-TESTS OK")
