-- Ungelernte Rezepte: lohnt sich das Lernen? Rezept im AH/beim Händler, Amortisation, Verkauf an Händler
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Krieger", "WARRIOR", 1 end
function UnitLevel() return 54 end
function GetInventoryItemLink() return nil end
function UnitName() return "Aliarani" end
function GetRealmName() return "" end
function UnitFactionGroup() return "Alliance" end
function GetMoney() return 100000 end
C_Container = { GetContainerNumSlots = function() return 0 end }
local I = { [503] = { "Runenstoff", 7, 0 }, [504] = { "Zauberstoff", 7, 0 }, [601] = { "Runenstoffhose", 4, 300 },
  [605] = { "Zauberstoffrobe", 4, 9000 }, [606] = { "Leinenhemd", 4, 10 }, [900] = { "Muster: Runenstoffhose", 9, 1000 } }
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id) local i = I[id] if i then return i[1], "l", 2, 40, 40, "", "", 20, "", 1, i[3] end return oldInfo(id) end
C_Item.GetItemInfoInstant = function(id) local i = I[id] return id, "", "", "", 1, i and i[2] or 15, 0 end
C_AuctionHouse.GetItemKeyInfo = function(ik) local i = I[ik.itemID] return i and { itemID = ik.itemID, itemName = i[1] } end
local recipes = {}
local function R(id, name, out, reag, learned) recipes[id] = { learned = learned, sch = { name = name, outputItemID = out, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = reag } } end
local function S(id, n) return { quantityRequired = n, reagents = { { itemID = id } } } end
C_TradeSkillUI = {
  GetAllRecipeIDs = function() local o = {} for id in pairs(recipes) do o[#o+1] = id end table.sort(o) return o end,
  GetRecipeInfo = function(id) return { recipeID = id, learned = recipes[id].learned } end,
  GetRecipeSchematic = function(id) return recipes[id].sch end,
  GetBaseProfessionInfo = function() return { professionName = "Schneiderei" } end,
}
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
d.tutorialSeen = true
local F = GoldFlipFrame
local TB = TabsByID(F)
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
local function by() local o = {} for _, r in ipairs(rows()) do o[r.deal.itemID] = r end return o end
R(1, "Leinenhemd", 606, { S(503, 1) }, true)
R(2, "Runenstoffhose", 601, { S(503, 5) }, false)
R(3, "Zauberstoffrobe", 605, { S(504, 2) }, false)
local c0 = #chat
fire("TRADE_SKILL_SHOW"); run(2)
print(chat[#chat])
assert(chat[#chat]:find("1 Rezepte") and chat[#chat]:find("2 noch nicht gelernte"))
-- Händler mit begrenztem Rezept (Muster: Zauberstoffrobe für 2g)
GetMerchantNumItems = function() return 1 end
GetMerchantItemInfo = function() return "Muster: Zauberstoffrobe", 1, 20000, 1, 1, true, true, false end
GetMerchantItemID = function() return 950 end
fire("MERCHANT_SHOW"); run(1); fire("MERCHANT_CLOSED"); run(1)
assert(d.vendorRecipes["zauberstoffrobe"] == 20000 and not (d.vendorBuy or {})[950], "Rezept gemerkt, nicht als Material")
-- Markt: Runenstoff 2s, Zauberstoff 50s, Hose 3g, Muster 5g (Robe nicht im AH, Händler zahlt 90s)
local function E(id, p) return { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = p, totalQuantity = 4 } end
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
AH.pages = { { E(503, 200), E(504, 5000) }, { E(601, 30000), E(900, 50000) } }
F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
TB.CRAFT.scripts.OnClick(TB.CRAFT)
local B = by()
assert(B[606] and not B[601] and not B[605], "normal: nur gelernte")
local ctl; for _, f in ipairs(allFrames) do if rawget(f, "unl") then ctl = f end end
ctl.unl.scripts.OnClick(ctl.unl)
B = by()
assert(B[601] and B[605] and not B[606], "Ungelernte zeigt nur ungelernte")
local hose, robe = B[601].deal, B[605].deal
print(string.format("Hose: Gewinn %.0f, Rezept %s %d, bezahlt nach %s", hose.profit, hose.learnSrc, hose.learnCost, tostring(hose.payback)))
print(string.format("Robe: Wert %.0f (%s), Gewinn %.0f, Rezept %s %d, bezahlt nach %s", robe.value, robe.sellTo, robe.profit, robe.learnSrc, robe.learnCost, tostring(robe.payback)))
assert(hose.learnSrc == "ah" and hose.learnCost == 50000 and hose.sellTo == "ah")
assert(hose.payback == math.ceil(50000 / hose.profit))
assert(robe.sellTo == "vendor" and robe.value == 9000 and robe.learnSrc == "vendor" and robe.learnCost == 20000)
assert(B[601].name.text:find("nicht gelernt") and B[601].name.text:find("Rezept AH"))
assert(B[605].name.text:find("an Händler") and B[605].name.text:find("Rezept Händler"))
for _, r in ipairs(rows()) do r.scripts.OnEnter(r) end
-- Klick: erst das Rezept im AH suchen
local searched
AuctionHouseFrame.SearchBar = { SearchBox = { SetText = function(_, t) searched = t end }, StartSearch = function() end }
B[601].scripts.OnClick(B[601], "LeftButton")
assert(searched == "Muster: Runenstoffhose", "Rezept gesucht: " .. tostring(searched))
-- Robe: Rezept beim Händler -> Klick sucht die Materialien
B[605].scripts.OnClick(B[605], "LeftButton")
assert(searched == "Zauberstoff")
print("Hinweis:", F.hint.text)
-- später gelernt: wandert in die normale Liste
recipes[2].learned = true
fire("TRADE_SKILL_SHOW"); run(2)
assert(d.recipes[2].chars["Aliarani-"] and not d.recipes[2].unlearned["Aliarani-"])
TB.CRAFT.scripts.OnClick(TB.CRAFT)
B = by(); assert(not B[601] and B[605])
ctl.unl.scripts.OnClick(ctl.unl)
B = by(); assert(B[601] and B[606] and not B[605])
print("ALLE UNGELERNT-TESTS OK")
