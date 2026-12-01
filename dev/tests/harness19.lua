local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local me = "Lichtbart"
function UnitName() return me end
function GetRealmName() return "Everlook" end
-- Items: 500 Arkanitbarren, 501 Thoriumbarren, 502 Faden (Händlerware), 600 Arkanitreif (Produkt), 601 Trank (x2-4), 602 Unverkäuflich
local names = { [500] = "Arkanitbarren", [501] = "Thoriumbarren", [502] = "Grober Faden", [600] = "Arkanitreif",
  [601] = "Großer Heiltrank", [602] = "Schrottding" }
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id) if names[id] then return names[id], "l", 2, 40, 40, "", "", 20, "", 1, 100 end return oldInfo(id) end
-- Berufsfenster
local recipes = {
  [9001] = { learned = true, sch = { name = "Arkanitreif", outputItemID = 600, quantityMin = 1, quantityMax = 1,
             reagentSlotSchematics = { { quantityRequired = 2, reagents = { { itemID = 500 } } },
                                       { quantityRequired = 3, reagents = { { itemID = 501 } } } } } },
  [9002] = { learned = true, sch = { name = "Großer Heiltrank", outputItemID = 601, quantityMin = 2, quantityMax = 4,
             reagentSlotSchematics = { { quantityRequired = 1, reagents = { { itemID = 501 } } },
                                       { quantityRequired = 1, reagents = { { itemID = 502 } } } } } },
  [9003] = { learned = false, sch = { name = "Ungelernt", outputItemID = 600, reagentSlotSchematics = { { quantityRequired = 1, reagents = { { itemID = 500 } } } } } },
  [9004] = { learned = true, sch = { name = "Verzauberung", outputItemID = 0, reagentSlotSchematics = { { quantityRequired = 1, reagents = { { itemID = 500 } } } } } },
}
C_TradeSkillUI = {
  GetAllRecipeIDs = function() local o = {} for id in pairs(recipes) do o[#o+1] = id end table.sort(o) return o end,
  GetRecipeInfo = function(id) return { recipeID = id, learned = recipes[id].learned } end,
  GetRecipeSchematic = function(id, recraft) assert(recraft == false) return recipes[id].sch end,
}
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(4)
local d = GoldFlipDB
local F = GoldFlipFrame
local TB = TabsByID(F)
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end

TB.CRAFT.scripts.OnClick(TB.CRAFT)
assert(#rows() == 0 and F.empty.text:find("Noch keine Rezepte"))
-- Berufsfenster öffnen: Ereignisse kommen gehäuft, erfasst wird einmal
local c0 = #chat
fire("TRADE_SKILL_SHOW"); fire("TRADE_SKILL_LIST_UPDATE"); fire("TRADE_SKILL_LIST_UPDATE"); run(2)
local msgs = 0 for i = c0 + 1, #chat do if chat[i]:find("Rezepte") then msgs = msgs + 1; print(chat[i]) end end
assert(msgs == 1 and d.recipes[9001] and d.recipes[9002] and d.recipes[9003] and not next(d.recipes[9003].chars) and d.recipes[9003].unlearned["Lichtbart-Everlook"] and not d.recipes[9004])
assert(d.recipes[9002].qty == 3 and d.recipes[9001].chars["Lichtbart-Everlook"])
-- noch keine Preise
TB.CRAFT.scripts.OnClick(TB.CRAFT)
-- ohne AH-Preise zählt der Händlerpreis des Produkts; Materialpreise fehlen noch
do local R0 = rows(); assert(#R0 == 2, "Händlerwert: " .. #R0)
  for _, r in ipairs(R0) do assert(r.deal.sellTo == "vendor" and not r.deal.complete and r.name.text:find("an Händler")) end end
-- Export und Schnittstelle sehen die Handwerk-Zeilen (früher immer leer)
assert(#GoldFlipAPI.v1.Get("deals").crafting == 2, "Handwerk im Export")
d.craftComplete = true; TB.CRAFT.scripts.OnClick(TB.CRAFT)
assert(#rows() == 0 and F.empty.text:find("fehlen noch Preise"))
d.craftComplete = false

local function scanWith(p)
  AH.pages = { {}, {} }
  local i = 0
  for id, v in pairs(p) do i = i + 1
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = v[1], totalQuantity = v[2] })
  end
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
-- Arkanit 20g, Thorium 1g, Reif 60g, Trank 50s (Faden nicht im AH)
scanWith({ [500] = { 200000, 20 }, [501] = { 10000, 50 }, [600] = { 600000, 2 }, [601] = { 5000, 40 } })
TB.CRAFT.scripts.OnClick(TB.CRAFT)
local R = rows()
local by = {} for _, r in ipairs(R) do by[r.deal.itemID] = r end
assert(#R == 2 and by[600] and by[601])
local reif = by[600].deal
local cut = d.settings.ahCut
local dep = reif.deposit
print(string.format("Reif: Kosten %d, Wert %.0f, Gewinn %.0f, Marge %.0f %%", reif.cost, reif.value, reif.profit, reif.margin))
assert(reif.cost == 2 * 200000 + 3 * 10000)
assert(math.abs(reif.value - (600000 * (1 - cut) - dep)) < 1 and math.abs(reif.profit - (reif.value - reif.cost)) < 1)
assert(reif.complete and R[1].deal.itemID == 600, "vollständige zuerst")
local trank = by[601].deal
assert(not trank.complete and trank.cost == 10000 and by[601].name.text:find("Preise fehlen") and by[601].price.text:find("+?", 1, true))
assert(math.abs(trank.value - (5000 * 3 * (1 - cut) - trank.deposit)) < 1, "Menge pro Herstellung")
assert(F.hPrice.label.text == "KOSTEN" and F.hRatio.label.text == "MARGE")
print("Fußzeile:", F.summary.text)
print("Zähler:", TB.CRAFT.count)
assert(TB.CRAFT.count == 1)
for _, r in ipairs(R) do r.scripts.OnEnter(r) end
-- Nur mit allen Preisen
F.craftCtl = nil
local tog; for _, f in ipairs(allFrames) do if rawget(f, "text") == "Nur mit allen Preisen" or (rawget(f,"label") and type(f.label)=="table" and f.label.text == "Nur mit allen Preisen") then tog = f end end
d.craftComplete = true; TB.CRAFT.scripts.OnClick(TB.CRAFT)
assert(#rows() == 1 and rows()[1].deal.itemID == 600)
d.craftComplete = false
-- Klick sucht das Produkt
local searched
AuctionHouseFrame.SearchBar = { SearchBox = { SetText = function(_, t) searched = t end }, StartSearch = function() end }
TB.CRAFT.scripts.OnClick(TB.CRAFT)
R = rows(); R[1].scripts.OnClick(R[1], "LeftButton")
assert(searched == "Arkanitbarren", "Klick sucht das teuerste Material: " .. tostring(searched))
local shift = true
function IsShiftKeyDown() return shift end
R[1].scripts.OnClick(R[1], "LeftButton")
assert(searched == "Arkanitreif", "Shift+Klick sucht das Produkt")
shift = false
-- Rezept eines anderen Charakters wird markiert
me = "Twink"
recipes = { [9002] = recipes[9002] }
fire("TRADE_SKILL_SHOW"); run(2)
assert(d.recipes[9002].chars["Twink-Everlook"] and d.recipes[9002].chars["Lichtbart-Everlook"])
TB.CRAFT.scripts.OnClick(TB.CRAFT)
by = {} for _, r in ipairs(rows()) do by[r.deal.itemID] = r end
print("Als Twink:", by[600].name.text)
assert(by[600].name.text:find("%(Lichtbart%)") and not by[601].name.text:find("%(Lichtbart"), "Alt-Markierung")
-- Rezepte sind nicht realmgebunden, Daten bleiben nach Neu-Bindung erhalten
assert(not table.concat(ns.L.REALM_FIELDS, ","):find("recipes"))
-- Strg+Klick auf ein Rezept merkt das Produkt
function IsControlKeyDown() return true end
local tdata
function StaticPopup_Show(w, a1, a2, data) tdata = data end
rows()[1].scripts.OnClick(rows()[1], "LeftButton")
assert(tdata and tdata.id == "item:600" and tdata.key == "600:0:0:0", "Produkt gemerkt")
print("ALLE HANDWERK-TESTS OK")
