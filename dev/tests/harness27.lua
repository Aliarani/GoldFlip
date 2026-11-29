-- Fehler beim Auswerten: Scan hängt nicht, Fehler wird gemeldet und in /gf daten angezeigt
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local boom = false
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id) if boom and id == 666 then error("kaputtes Item") end return oldInfo(id) end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
local F = GoldFlipFrame
local function E(id, price) return { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = price, totalQuantity = 5 } end
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
boom = true
AH.pages = { { E(101, 20) }, { E(666, 30) } }
local c0 = #chat
F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
local err; for i = c0 + 1, #chat do if chat[i]:find("Fehler beim Auswerten") then err = chat[i] end end
print(err)
assert(err and err:find("kaputtes Item"), "Fehler gemeldet")
assert(F.scanBtn.text == "Markt scannen" and F.scanBtn.enabled ~= false, "Knopf wieder frei")
c0 = #chat
SlashCmdList.GOLDFLIP("daten")
local li; for i = c0 + 1, #chat do if chat[i]:find("Letzter Scan%-Versuch") then li = chat[i] end end
print(li)
assert(li and li:find("Fehler"))
boom = false
F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
assert(chat[#chat]:find("2 Items gescannt"), "danach geht es wieder")
-- Komplett-Scan mit kaputter Abfrage: normaler Scan übernimmt
C_AuctionHouse.ReplicateItems = function() C_Timer.After(0.5, function() fire("REPLICATE_ITEM_LIST_UPDATE") end) end
C_AuctionHouse.GetNumReplicateItems = function() return 3 end
C_AuctionHouse.GetReplicateItemInfo = function() error("geht nicht") end
CLOCK = CLOCK + 3600
F.scanBtn.scripts.OnClick(F.scanBtn); run(15)
local okc = false for i = #chat - 3, #chat do if chat[i] and chat[i]:find("2 Items gescannt") then okc = true end end
assert(okc and chat[#chat - 1]:find("fehlgeschlagen") == nil or okc, "Ausweichen auf normalen Scan")
SlashCmdList.GOLDFLIP("daten")
print("ALLE FEHLER-ABSICHERUNGS-TESTS OK")
for i = math.max(1, #chat - 14), #chat do print("CH", chat[i]) end
