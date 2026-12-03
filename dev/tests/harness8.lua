local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
-- Eisenhautschild (ID 700) mit Zufallswerten
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  if id == 700 then return "Eisenhautschild", "[l]", 2, 51, 46, "", "", 1, "INVTYPE_SHIELD", 1, 2500 end
  if type(id) == "string" then return nil end
  return oldInfo(id)
end
local SUFFIX = { [11] = "der Eule", [22] = "der Beweglichkeit" }
local keyInfoReady = false
local keyCalls = 0
C_AuctionHouse.GetItemKeyInfo = function(ik)
  keyCalls = keyCalls + 1
  if not keyInfoReady then return nil end -- Server liefert erst später
  return { itemID = ik.itemID, itemName = "Eisenhautschild " .. SUFFIX[ik.itemSuffix], quality = 2 }
end
local tipCalls = {}
GameTooltip.SetItemKey = function(_, id, lvl, suf) tipCalls[#tipCalls + 1] = { id, lvl, suf } end
local searched
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
AuctionHouseFrame.SearchBar = { SearchBox = { SetText = function(_, t) searched = t end }, StartSearch = function() end }

local ns = {}
local function load() for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; ns.Market.Prices.GAP = 0; fire("ADDON_LOADED", "GoldFlip") end
load(); fire("PLAYER_LOGIN")
local d = GoldFlipDB
local F = GoldFlipFrame
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
fire("AUCTION_HOUSE_SHOW")
local function scanWith(list)
  AH.pages = { {}, {} }
  for i, it in ipairs(list) do
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = it[1], itemLevel = 51, itemSuffix = it[2], battlePetSpeciesID = 0 }, minPrice = it[3], totalQuantity = 1 })
  end
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
d.settings.alertProfit = 10000
-- Preise bewegen sich (derselbe Preis einer Ausrüstung in Folge zählt nur einmal)
for i = 1, 3 do scanWith({ { 700, 11, 40000 + i * 100 }, { 700, 22, 40000 + i * 100 } }) end
scanWith({ { 700, 11, 39990 }, { 700, 22, 7493 } })
F.tabs[1].scripts.OnClick(F.tabs[1])
local R = rows()
assert(#R == 1 and R[1].deal.key == "700:51:22:0", "nur die Beweglichkeit-Variante ist ein Snipe")
print("vor dem Laden:", R[1].name.text)
assert(R[1].name.text:find("Eisenhautschild") and R[1].name.text:find("Variante lädt"), "Platzhalter solange Name lädt")

-- Server liefert die Namen
keyInfoReady = true
fire("ITEM_KEY_ITEM_INFO_RECEIVED", 700); run(1)
R = rows()
print("nach dem Laden:", R[1].name.text)
assert(R[1].name.text:find("Eisenhautschild der Beweglichkeit") and not R[1].name.text:find("lädt"), "voller Name")
assert(d.keyNames["700:51:22:0"] == "Eisenhautschild der Beweglichkeit", "Name gespeichert")
-- Tooltip zeigt genau die Variante
R[1].scripts.OnEnter(R[1])
local tc = tipCalls[#tipCalls]
assert(tc and tc[1] == 700 and tc[2] == 51 and tc[3] == 22, "Tooltip mit Zufallswerten")
-- Klick sucht den Grundnamen (die AH-Suche kennt den Zusatz nicht)
R[1].scripts.OnClick(R[1], "LeftButton")
print("AH-Suche:", searched); assert(searched == "Eisenhautschild")
-- Eigene Suche findet den Zusatz
rawset(F.search, "text", "beweglich"); F.search.scripts.OnTextChanged(F.search)
assert(#rows() == 1, "Suche nach Zusatz"); rawset(F.search, "text", ""); F.search.scripts.OnTextChanged(F.search)
-- Log bekommt den vollen Namen
local le = d.log["SNIPE|700:51:22:0"]
print("Log:", le and le.name)
-- beim nächsten Scan wird der Name im Log vervollständigt
scanWith({ { 700, 11, 39990 }, { 700, 22, 7493 } })
assert(d.log["SNIPE|700:51:22:0"].name == "Eisenhautschild der Beweglichkeit", "Log-Name vollständig")
-- Chat-Alarm mit vollem Namen (Gewinn > 5g)
local found = false for _, m in ipairs(chat) do if m:find("Großer Deal") and m:find("der Beweglichkeit") then found = true end end
assert(found, "Alarm mit vollem Namen")

-- Rechtsklick ignoriert nur diese Variante
R = rows(); R[1].scripts.OnClick(R[1], "RightButton")
assert(d.ignore["700:51:22:0"] and not d.ignore[700], "nur die Variante ignoriert")
print(chat[#chat])
-- Die Eule-Variante wird weiter ausgewertet: jetzt billig -> Snipe
scanWith({ { 700, 11, 5000 }, { 700, 22, 5000 } })
R = rows()
assert(#R == 1 and R[1].deal.key == "700:51:11:0" and R[1].name.text:find("der Eule"), "andere Variante weiter sichtbar")
-- Nach Neuladen sofort mit Namen (aus dem Speicher)
keyInfoReady = false
load()
F = GoldFlipFrame
fire("AUCTION_HOUSE_SHOW")
scanWith({ { 700, 11, 5000 } })
-- Snipe braucht Verlauf; prüfen über DisplayName im Log-Tab
F.tabs[6].scripts.OnClick(F.tabs[6])
local names = {} for _, r in ipairs(rows()) do names[#names+1] = r.name.text end
print("Log nach Neuladen:", table.concat(names, " | "))
for _, n in ipairs(names) do assert(not n:find("lädt"), "Namen aus Speicher") end
-- Items ohne Zufallswerte unverändert
assert(GoldFlipDB.keyNames["700:51:11:0"])
print("ALLE NAMENS-TESTS OK")
