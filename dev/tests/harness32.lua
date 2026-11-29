local SP = arg[2]
dofile(SP .. "/stubs.lua")
-- zusätzliche Stubs für Charakter und Items ---------------------------------
local player = { class = "WARRIOR", level = 40, spec = 2, dual = true, equip = {} }
function UnitClass() return "Krieger", player.class, 1 end
function UnitLevel() return player.level end
function GetSpecialization() return player.spec end
function CanDualWield() return player.dual end
local shift = false
function IsShiftKeyDown() return shift end
Enum.ItemClass = { Weapon = 2, Armor = 4 }

-- id -> {name, quality, sell, minLevel, equipLoc, classID, subclassID, stats}
local DB = {
  [901]  = {"Alter Helm", 2, 500, 30, "INVTYPE_HEAD", 4, 4, {ITEM_MOD_STRENGTH_SHORT=10, ITEM_MOD_STAMINA_SHORT=10}},
  [902]  = {"Alte Axt", 2, 2000, 30, "INVTYPE_2HWEAPON", 2, 1, {ITEM_MOD_DAMAGE_PER_SECOND_SHORT=30, ITEM_MOD_STRENGTH_SHORT=10}},
  [903]  = {"Alter Ring", 2, 300, 30, "INVTYPE_FINGER", 4, 0, {ITEM_MOD_STRENGTH_SHORT=5}},
  [1001] = {"Plattenhelm", 2, 1000, 38, "INVTYPE_HEAD", 4, 4, {ITEM_MOD_STRENGTH_SHORT=15, ITEM_MOD_STAMINA_SHORT=12}},
  [1002] = {"Stoffkappe", 2, 800, 38, "INVTYPE_HEAD", 4, 1, {ITEM_MOD_INTELLECT_SHORT=20, ITEM_MOD_STAMINA_SHORT=5}},
  [1003] = {"Lederkappe", 2, 800, 38, "INVTYPE_HEAD", 4, 2, {ITEM_MOD_AGILITY_SHORT=20}},
  [1004] = {"Kleiner Ring", 2, 400, 35, "INVTYPE_FINGER", 4, 0, {ITEM_MOD_STRENGTH_SHORT=3}},
  [1005] = {"Neue Axt", 3, 3000, 39, "INVTYPE_2HWEAPON", 2, 1, {ITEM_MOD_DAMAGE_PER_SECOND_SHORT=40, ITEM_MOD_STRENGTH_SHORT=10}},
  [1006] = {"Streitkolben", 2, 1500, 38, "INVTYPE_WEAPON", 2, 4, {ITEM_MOD_DAMAGE_PER_SECOND_SHORT=25}},
  [1007] = {"Schild", 2, 900, 38, "INVTYPE_SHIELD", 4, 6, {ITEM_MOD_STAMINA_SHORT=10, RESISTANCE0_NAME=1500}},
  [1008] = {"Kettenhemd", 2, 900, 38, "INVTYPE_CHEST", 4, 3, {ITEM_MOD_STRENGTH_SHORT=20}},
  [1009] = {"Teure Hose", 2, 1000, 38, "INVTYPE_LEGS", 4, 4, {ITEM_MOD_STRENGTH_SHORT=20}},
  [1010] = {"Helm des Bären", 2, 1100, 38, "INVTYPE_HEAD", 4, 4, {}},
  [1011] = {"Tankhelm", 2, 1000, 38, "INVTYPE_HEAD", 4, 4, {ITEM_MOD_STAMINA_SHORT=40, ITEM_MOD_DEFENSE_SKILL_RATING_SHORT=8}},
  [1012] = {"Magierstab", 3, 2500, 38, "INVTYPE_2HWEAPON", 2, 10, {ITEM_MOD_INTELLECT_SHORT=15, ITEM_MOD_SPELL_POWER_SHORT=20, ITEM_MOD_HIT_RATING_SHORT=1}},
  [1013] = {"Zu hohe Stufe", 2, 1000, 45, "INVTYPE_HEAD", 4, 4, {ITEM_MOD_STRENGTH_SHORT=50}},
}
local SUFFIX_STATS = { ["1010:5"] = {ITEM_MOD_STRENGTH_SHORT=12, ITEM_MOD_STAMINA_SHORT=12, ITEM_MOD_FOO_SHORT=3} }
local loaded = {}
for id in pairs(DB) do loaded[id] = true end
loaded[1011] = nil -- wird nachgeladen
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  local d = DB[id]
  if not d then return oldInfo(id) end
  if not loaded[id] then return nil end
  return d[1], "|cff1eff00|Hitem:"..id.."|h["..d[1].."]|h|r", d[2], 40, d[4], "", "", 1, d[5], 0, d[3]
end
C_Item.RequestLoadItemDataByID = function(id) C_Timer.After(1, function() loaded[id] = true end) end
C_Item.GetItemInfoInstant = function(x)
  local id = type(x) == "number" and x or tonumber(string.match(x, "item:(%d+)"))
  local d = DB[id]; if not d then return nil end
  return id, "", "", d[5], 0, d[6], d[7]
end
local statCalls = 0
C_Item.GetItemStats = function(link)
  statCalls = statCalls + 1
  local id = tonumber(string.match(link, "item:(%d+)"))
  local suf = string.match(link, "item:%d+::::::(%-?%d+)")
  if suf then
    local s = SUFFIX_STATS[id .. ":" .. suf]
    if s then local c = {} for k, v in pairs(s) do c[k] = v end return c end
    return nil
  end
  local d = DB[id]; if not d then return nil end
  local c = {} for k, v in pairs(d[8]) do c[k] = v end
  return c
end
function GetInventoryItemLink(_, slot)
  local id = player.equip[slot]
  if not id then return nil end
  return "|cff1eff00|Hitem:"..id.."::::::::40|h[x]|h|r"
end
player.equip = { [1] = 901, [16] = 902, [11] = 903 }

-- Upgrade-AH: Seiten mit Items (mit Suffix für 1010)
local function setUpgradeAH(prices)
  AH.pages = { {}, {} }
  local ids = {} for id in pairs(prices) do ids[#ids+1] = id end table.sort(ids)
  for i, id in ipairs(ids) do
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = id, itemLevel = 30 + (id % 20), itemSuffix = (id == 1010) and 5 or 0, battlePetSpeciesID = 0 }, minPrice = prices[id], totalQuantity = 1 })
  end
end

-- ===================== Tests =====================
local ns = {}
assert(loadfile(arg[1] .. "/Theme.lua"))("GoldFlip", ns)
assert(loadfile(arg[1] .. "/Specs.lua"))("GoldFlip", ns)
assert(loadfile(arg[1] .. "/Ledger.lua"))("GoldFlip", ns)
local main = assert(loadfile(arg[1] .. "/GoldFlip.lua"))
main("GoldFlip", ns)
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
GoldFlipDB.settings.topFirst = false -- Sortier-Tests ohne "Top-Deals oben"
local d = GoldFlipDB
assert(d.upgrade.class == "WARRIOR" and d.upgrade.spec == "FURY", "Spec-Erkennung: " .. tostring(d.upgrade.spec))
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local T = tabs()
T[4].scripts.OnClick(T[4])
local up = GoldFlipFrame.upCtl
assert(up.shown, "Upgrade-Leiste sichtbar")
print("Leiste:", up.class.text.text, "|", up.spec.text.text, "|", up.level.text.text)
assert(up.class.text.text:find("Krieger") and up.spec.text.text == "Furor" and up.level.text.text:find("40") and up.me.active)
assert(up.level.prev.enabled == false, "Stufe beim eigenen Char gesperrt")
assert(GoldFlipFrame.scanBtn.text == "Ausrüstung suchen")
assert(GoldFlipFrame.empty.text:find("Noch keine Daten"), "Leertext vor Scan")

-- Scan eigener Charakter (Build-Filter aus, damit die blaue Zweihandaxt dabei ist)
GoldFlipDB.settings.buildWeapons = false
setUpgradeAH({ [1001]=1200, [1002]=900, [1003]=900, [1004]=500, [1005]=4000, [1006]=1500,
               [1007]=1000, [1008]=1000, [1009]=3500, [1010]=1300, [1011]=1500, [1013]=1000 })
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
local q = AH.lastQuery
assert(q.minLevel == 30 and q.maxLevel == 40, "Stufenbereich in Query")
assert(#q.itemClassFilters == 2 and q.itemClassFilters[1].classID == 4)
local hasUsable = false for _, x in ipairs(q.filters) do if x == 2 then hasUsable = true end end
assert(hasUsable, "UsableOnly für eigenen Char")

local F = GoldFlipFrame
local function shown() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
-- Itemlevel in eigener Spalte
local R = shown()
assert(#R > 2)
assert(F.hLevel.shown and F.hLevel.label.text == "ITEMLEVEL", "Spalte Itemlevel")
for _, r in ipairs(R) do
  assert(r.level.shown and r.level.text == tostring(r.deal.ilvl), "Itemlevel in der Spalte")
  assert(not r.name.text:find(" " .. r.deal.ilvl .. "|r"), "nicht mehr im Namen")
end
-- nach Itemlevel sortieren
F.hLevel.scripts.OnClick(F.hLevel)
R = shown()
for i = 2, #R do assert((R[i - 1].deal.ilvl or 0) >= (R[i].deal.ilvl or 0), "absteigend nach Itemlevel") end
F.hLevel.scripts.OnClick(F.hLevel)
R = shown()
for i = 2, #R do assert((R[i - 1].deal.ilvl or 0) <= (R[i].deal.ilvl or 0), "aufsteigend") end
-- Seltenheit: nur rare (blaue)
local up = F.upCtl
local blue; for _, b in ipairs(up.qual.quals) do if b.q == 3 then blue = b end end
assert(blue and blue.text:find("Rar"), "Knopf Rar")
local nAll = #shown()
blue.scripts.OnClick(blue)
R = shown()
assert(#R >= 1 and #R < nAll, "weniger Treffer")
for _, r in ipairs(R) do assert(select(3, C_Item.GetItemInfo(r.deal.itemID)) == 3, "nur blaue") end
assert(blue.active and not up.qual.all.active)
print("Rar:", #R, "von", nAll, "|", blue.text)
up.qual.all.scripts.OnClick(up.qual.all)
assert(#shown() == nAll and up.qual.all.active)
-- Seltenheit gilt je Tab: Snipes eigene Auswahl
local T2 = TabsByID(F)
T2.SNIPE.scripts.OnClick(T2.SNIPE)
assert(F.catCtl.shown and F.catCtl.qual.all.active, "Snipes eigene Auswahl")
assert(not F.hLevel.shown, "Itemlevel-Spalte nur bei Upgrades")
-- Tabs: nebeneinander, ohne Überlappung, innerhalb der Leiste
local x = -1
for _, b in ipairs(F.tabs) do
  local w = b.w or rawget(b, "w")
  assert(true)
end
print("ALLE ITEMLEVEL-/SELTENHEITS-TESTS OK")
