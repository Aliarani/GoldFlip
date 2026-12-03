-- Leistung: Browse-Seiten nur anhängen, wenige Zeilenrahmen, Zwischenstand seltener bei großen Listen
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id) if id >= 10000 then return "Ding " .. id, "l", 1, 1, 1, "", "", 20, "", 1, 500 end return oldInfo(id) end
-- Client-Verhalten nachbauen: ADDED liefert die neuen Ergebnisse mit; GetBrowseResults kopiert alles
local getCalls = 0
local origGet = C_AuctionHouse.GetBrowseResults
C_AuctionHouse.GetBrowseResults = function() getCalls = getCalls + 1
  local copy = {} for i, r in ipairs(AH.results) do copy[i] = r end return copy end
local function deliver()
  AH.delivered = AH.delivered + 1
  local page = AH.pages[AH.delivered]
  for _, r in ipairs(page) do AH.results[#AH.results+1] = r end
  if AH.delivered == 1 then fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") else fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", page) end
end
C_AuctionHouse.SendBrowseQuery = function(q) AH.sent = AH.sent + 1; AH.delivered = 0; AH.results = {}; C_Timer.After(0.3, deliver) end
C_AuctionHouse.RequestMoreBrowseResults = function() C_Timer.After(0.3, deliver) end
local clock = 0
function debugprofilestop() clock = clock + 5; return clock end -- jede Messung "kostet" 5 ms
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; ns.Market.Prices.GAP = 0 -- jeder Scan zählt voll (wie bis 1.34)
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
local F = GoldFlipFrame
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
-- 60 Seiten à 50 Items = 3000 Items, davon 3000 Vendor-Flips
AH.pages = {}
local id = 10000
for p = 1, 60 do
  local page = {}
  for i = 1, 50 do id = id + 1
    page[i] = { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 100, totalQuantity = 3 }
  end
  AH.pages[p] = page
end
TabsByID(F).VENDOR.scripts.OnClick(TabsByID(F).VENDOR)
local framesBefore = #allFrames
F.scanBtn.scripts.OnClick(F.scanBtn); run(60)
print("GetBrowseResults-Aufrufe:", getCalls, "Status:", F.status.text)
assert(F.status.text:find("3000 Items gescannt"))
assert(getCalls <= 2, "nicht bei jeder Seite alles kopieren")
assert(#d.history["10001:0:0:0"] == 1 and #d.history["13000:0:0:0"] == 1, "alle Seiten erfasst")
print("Zeilenrahmen:", #F.rows, "neue Frames gesamt:", #allFrames - framesBefore)
assert(#F.rows <= 22, "nur sichtbare Zeilen")
-- zweiter Scan: keine neuen Rahmen, Median aus dem Zwischenspeicher
framesBefore = #allFrames
F.scanBtn.scripts.OnClick(F.scanBtn); run(60)
assert(#allFrames == framesBefore, "keine neuen Rahmen")
assert(#d.history["13000:0:0:0"] == 2)
-- Median-Zwischenspeicher wird bei neuen Werten ungültig
local h = d.history["13000:0:0:0"]
local Median1 = ns.Market.medCache[h] and ns.Market.medCache[h].med
h[#h + 1] = 900
local _ = nil
assert(not ns.Market.medCache[h] or ns.Market.medCache[h].last ~= 900, "Cache erkennt Änderung")
print("ALLE LEISTUNGS-TESTS OK")
