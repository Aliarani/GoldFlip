local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; ns.Market.Prices.GAP = 0 -- jeder Scan zählt voll (wie bis 1.34)
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(4)
local d = GoldFlipDB
local F = GoldFlipFrame
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local function scanWith(p)
  AH.pages = { {} }
  for id, v in pairs(p) do
    table.insert(AH.pages[1], { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = v, totalQuantity = 1 })
  end
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
-- Lange lag nur ein überteuertes Angebot (99g) im AH
for i = 1, 4 do scanWith({ [400] = 990000, [200] = 80000 }); CLOCK = CLOCK + 3600 end
-- jetzt: billige Angebote
scanWith({ [400] = 10000, [200] = 20000 })
local function snipes() local o = {} for _, x in ipairs(visible()) do o[x.itemID] = x end return o end
F.tabs[1].scripts.OnClick(F.tabs[1]); run(1)
local S = snipes()
assert(S[400] and S[400].profit > 500000, "ohne Auctionator: großer (falscher) Snipe")
-- mit Auctionator: Marktpreis 1,5g für 400, 8g für 200
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) return ({ [400] = 15000, [200] = 80000 })[id] end } } }
CLOCK = CLOCK + 3600
scanWith({ [400] = 10000, [200] = 20000 })
S = snipes()
print("400:", S[400] and S[400].profit, S[400] and S[400].apCap, " 200:", S[200] and S[200].profit, S[200] and S[200].apCap)
assert(not S[400] or (S[400].apCap and S[400].profit < 10000), "unrealistischer Median begrenzt")
assert(S[200] and not S[200].apCap, "echter Snipe bleibt")
for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then r.scripts.OnEnter(r) end end
print("ALLE AUCTIONATOR-GEGENPROBE-TESTS OK")
