-- Kein Flackern der Liste (ab 1.34): gleich gute Einträge behalten ihre Reihenfolge (Gleichstand nach
-- Schlüssel), und Itemdaten für Items, die nicht in der Liste stehen, lösen kein Neuzeichnen aus.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local NAMES = { [9001] = "Alpha", [9002] = "Beta", [9003] = "Gamma" }
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  if NAMES[id] then return NAMES[id], "|cffffffff|Hitem:" .. id .. "|h[x]|h|r", 1, 10, 1, "", "", 20, "", 0, 5000 end
  return oldInfo(id)
end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(4)
local F = GoldFlipFrame
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
GoldFlipDB.settings.minVendorProfit = 1
local function entry(id) return { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 3000, totalQuantity = 1 } end
-- drei Vendor-Flips mit genau gleichem Gewinn (5000 - 3000), absichtlich in umgekehrter Reihenfolge geliefert
AH.pages = { { entry(9003), entry(9002), entry(9001) } }
local T = tabs(); T[2].scripts.OnClick(T[2])
F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
local function order() local o = {} for _, x in ipairs(visible()) do o[#o + 1] = x.itemID end return table.concat(o, ",") end
assert(order() == "9001,9002,9003", "Gleichstand nach Schlüssel: " .. order())
for _ = 1, 5 do ns.Market.QueueEvaluate("MARKET"); run(1); assert(order() == "9001,9002,9003", "bleibt stabil: " .. order()) end

-- Itemdaten: nur Items der angezeigten Liste zeichnen neu
local renders = 0
local orig = ns.Market.RenderRows
ns.Market.RenderRows = function(...) renders = renders + 1 return orig(...) end
for id = 20000, 20200 do fire("GET_ITEM_INFO_RECEIVED", id, true) end -- Tausende fremde Items nach dem Scan
run(2)
assert(renders == 0, "fremde Items: kein Neuzeichnen (" .. renders .. ")")
ns.Market.core.RefreshUI()
local perRefresh = renders -- Zeilen je Neuzeichnen (die Bildlaufleiste zieht einmal nach)
renders = 0
fire("GET_ITEM_INFO_RECEIVED", 9002, true); fire("GET_ITEM_INFO_RECEIVED", 9003, true)
run(2)
assert(perRefresh > 0 and renders == perRefresh, "Item aus der Liste: einmal neu zeichnen (gebündelt): " .. renders)
print("ALLE FLACKER-TESTS OK")
