-- Snipes bei gefallenem Markt: Lagen die letzten Scans schon tief, zählt nicht der alte Median
-- (Schützenbänder: Median 47g, im AH viele Angebote für 19 bis 26g). Auctionator deckelt ab 2-fach.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; ns.Market.Prices.GAP = 0 -- jeder Scan zählt voll (wie bis 1.34)
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(4)
local F = GoldFlipFrame
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local function scanWith(p)
  AH.pages = { {} }
  for id, v in pairs(p) do
    table.insert(AH.pages[1], { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = v, totalQuantity = 5 })
  end
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10); CLOCK = CLOCK + 3600
end
local function snipes() local o = {} for _, x in ipairs(visible()) do o[x.itemID] = x end return o end

-- 500: lange 47g, dann fällt der Markt auf 19 bis 20g. 600: stabil 47g, jetzt ein echter Ausreißer.
for _ = 1, 6 do scanWith({ [500] = 477777, [600] = 470000 }) end
for _, p in ipairs({ 200000, 195000, 192000 }) do scanWith({ [500] = p, [600] = 470000 }) end
scanWith({ [500] = 189999, [600] = 150000 })
F.tabs[1].scripts.OnClick(F.tabs[1]); run(1)
local S = snipes()
print("500:", S[500] and S[500].target, " 600:", S[600] and S[600].target)
assert(not S[500], "gefallener Markt ist kein Snipe")
assert(S[600] and S[600].target == 470000 and not S[600].trend, "echter Snipe bleibt")

-- Markt gerade erst gefallen (nur ein tiefer Scan): Auctionator sieht 19g, Median 47g (2,5-fach)
for _ = 1, 3 do scanWith({ [700] = 477777 }) end
Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) return ({ [700] = 189999 })[id] end } } }
scanWith({ [700] = 189999 })
S = snipes()
print("700:", S[700] and S[700].target)
assert(not S[700], "Auctionator deckelt ab dem 2-fachen")
Auctionator = nil

-- Tooltip mit Trend-Zeile: Markt gefallen, aber ein Angebot liegt weit darunter
for _ = 1, 3 do scanWith({ [800] = 400000 }) end
for _ = 1, 3 do scanWith({ [800] = 200000 }) end
scanWith({ [800] = 50000 })
S = snipes()
assert(S[800] and S[800].trend == 200000 and S[800].target == 200000, "Trend: Ziel ist der Preis der letzten Scans")
local shown = false
for _, r in ipairs(F.rows) do
  local d = r.shown and rawget(r, "deal")
  if type(d) == "table" and d.itemID == 800 then r.scripts.OnEnter(r); shown = true end
end
assert(shown, "Zeile mit Trend vorhanden")
print("ALLE MARKT-TREND-TESTS OK")
