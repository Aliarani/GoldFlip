-- Rezept-Finder: Beruf, eigener Charakter, nur lohnende, Händlerpreise, Skill-Farbe, Materialsuche
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Krieger", "WARRIOR", 1 end
function UnitLevel() return 54 end
function GetInventoryItemLink() return nil end
local me = "Aliarani"
function UnitName() return me end
function GetRealmName() return "" end
function UnitFactionGroup() return "Alliance" end
local names = { [500] = "Arkanitbarren", [501] = "Thoriumbarren", [502] = "Grober Faden", [503] = "Runenstoff",
  [600] = "Arkanitreif", [601] = "Runenstoffhose", [602] = "Billigkram", [603] = "Thoriumgürtel" }
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id) if names[id] then return names[id], "l", 2, 40, 40, "", "", 20, "", 1, 100 end return oldInfo(id) end
C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 1, 7, 0 end
local prof, recipes = "Schmiedekunst", {}
local function R(id, name, out, reag, learned, diff) recipes[id] = { learned = learned ~= false, diff = diff, sch = { name = name, outputItemID = out, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = reag } } end
local function S(id, n) return { quantityRequired = n, reagents = { { itemID = id } } } end
C_TradeSkillUI = {
  GetAllRecipeIDs = function() local o = {} for id in pairs(recipes) do o[#o+1] = id end table.sort(o) return o end,
  GetRecipeInfo = function(id) return { recipeID = id, learned = recipes[id].learned, relativeDifficulty = recipes[id].diff } end,
  GetRecipeSchematic = function(id) return recipes[id].sch end,
  GetBaseProfessionInfo = function() return { professionName = prof } end,
}
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
local F = GoldFlipFrame
local TB = TabsByID(F)
d.tutorialSeen = true
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
local function by() local o = {} for _, r in ipairs(rows()) do o[r.deal.itemID] = r end return o end
-- Schmiedekunst (orange und grau), Schneiderei vom Twink
R(1, "Arkanitreif", 600, { S(500, 2), S(501, 3) }, true, 0)
R(2, "Thoriumgürtel", 603, { S(501, 4) }, true, 3)
fire("TRADE_SKILL_SHOW"); run(2)
me = "Naehtwink"; prof = "Schneiderei"; recipes = {}
R(3, "Runenstoffhose", 601, { S(503, 5), S(502, 2) }, true, 1)
fire("TRADE_SKILL_SHOW"); run(2)
me = "Aliarani"
assert(d.recipes[1].prof == "Schmiedekunst" and d.recipes[3].prof == "Schneiderei")
assert(d.recipes[1].diff["Aliarani-"] == 0)
-- Händler verkauft Groben Faden (5c pro Stück, 20er Stapel für 1s)
function GetMoney() return 100000 end
C_Container = { GetContainerNumSlots = function() return 0 end }
GetMerchantNumItems = function() return 2 end
GetMerchantItemInfo = function(i) if i == 1 then return "Grober Faden", 1, 100, 20, -1, true, true, false else return "Spezial", 1, 500, 1, 3, true, true, false end end
GetMerchantItemID = function(i) return i == 1 and 502 or 777 end
fire("MERCHANT_SHOW"); run(1); fire("MERCHANT_CLOSED"); run(1)
assert(d.vendorBuy[502] == 5 and d.vendorBuy[777] == nil, "nur unbegrenzte Händlerware")
-- Markt: Arkanit 20g, Thorium 1g, Runenstoff 2s, Reif 60g, Gürtel 3g, Hose 2g
local function E(id, p) return { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = p, totalQuantity = 9 } end
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
AH.pages = { { E(500, 200000), E(501, 10000), E(503, 200) }, { E(600, 600000), E(603, 30000), E(601, 20000) } }
F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
TB.CRAFT.scripts.OnClick(TB.CRAFT)
local B = by()
assert(B[600] and B[603] and B[601], "alle drei Rezepte")
local hose = B[601].deal
print(string.format("Hose: Kosten %d (Faden vom Händler), Gewinn %.0f, lohnt: %s", hose.cost, hose.profit, tostring(hose.worth)))
assert(hose.complete and hose.cost == 5 * 200 + 2 * 5 and hose.fromVendor == 1, "Faden mit Händlerpreis")
assert(B[600].deal.worth and B[600].name.text:find("lohnt sich") and B[600].name.text:find("Skill"), "orange: Skill")
assert(not B[603].deal.worth and not B[603].name.text:find("Skill"), "Gürtel: Verlust, grau")
assert(B[601].name.text:find("Naehtwink"), "Twink-Rezept markiert")
for _, r in ipairs(rows()) do r.scripts.OnEnter(r) end
print("Fußzeile:", F.summary.text)
-- Filter: nur dieser Charakter
local ctl = (function() for _, f in ipairs(allFrames) do if rawget(f, "prof") and rawget(f, "mine") then return f end end end)()
ctl.mine.scripts.OnClick(ctl.mine)
B = by(); assert(B[600] and B[603] and not B[601], "nur eigene Rezepte")
ctl.mine.scripts.OnClick(ctl.mine)
-- Beruf wählen
ctl.prof.next.scripts.OnClick(ctl.prof.next)
print("Beruf:", ctl.prof.text.text)
B = by(); assert(ctl.prof.text.text == "Schmiedekunst" and B[600] and not B[601])
ctl.prof.next.scripts.OnClick(ctl.prof.next)
B = by(); assert(ctl.prof.text.text == "Schneiderei" and B[601] and not B[600])
ctl.prof.next.scripts.OnClick(ctl.prof.next)
assert(ctl.prof.text.text == "Alle Berufe" and #rows() == 3)
-- nur lohnende
ctl.good.scripts.OnClick(ctl.good)
B = by(); assert(B[600] and not B[603], "nur lohnende")
ctl.good.scripts.OnClick(ctl.good)
-- Materialien suchen: mit Auctionator alle auf einmal (ohne Händlerware)
local list
Auctionator = { API = { v1 = { MultiSearchExact = function(c, t) list = t end, MultiSearch = function() end } } }
B = by()
B[601].scripts.OnClick(B[601], "LeftButton")
assert(list and #list == 1 and list[1] == "Runenstoff", "Faden kommt vom Händler, nicht suchen")
B[600].scripts.OnClick(B[600], "LeftButton")
assert(#list == 2 and list[1] == "Arkanitbarren" and list[2] == "Thoriumbarren")
-- Tab-Zähler = lohnende Rezepte
print("Zähler:", TB.CRAFT.count)
print("ALLE REZEPT-FINDER-TESTS OK")
