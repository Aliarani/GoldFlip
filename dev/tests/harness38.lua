local SP = arg[2]
dofile(SP .. "/stubs.lua")
local player = { class = "PALADIN", level = 55, spec = 3, equip = {} }
function UnitClass() return "Paladin", player.class, 2 end
function UnitLevel() return player.level end
function GetSpecialization() return player.spec end
function CanDualWield() return false end
function UnitDefense() return 280, 0 end
function IsShiftKeyDown() return false end
Enum.ItemClass = { Weapon = 2, Armor = 4 }
-- Formate des (deutschen) Clients
ITEM_MOD_STRENGTH = "%c%s Stärke"
ITEM_MOD_AGILITY = "%c%s Beweglichkeit"
ITEM_MOD_STAMINA = "%c%s Ausdauer"
ITEM_MOD_INTELLECT = "%c%s Intelligenz"
ITEM_MOD_SPELL_POWER = "Anlegen: Erhöht die Zaubermacht um %s."
ITEM_MOD_STRENGTH_SHORT = "Stärke"
local DB = {
  [2001] = {"Schneidenaxt", 2, 51740, 50, "INVTYPE_2HWEAPON", 2, 1, {ITEM_MOD_DAMAGE_PER_SECOND_SHORT=45.8}},
  [2002] = {"Schlichte Axt", 2, 50000, 50, "INVTYPE_2HWEAPON", 2, 1, {ITEM_MOD_DAMAGE_PER_SECOND_SHORT=40, ITEM_MOD_STRENGTH_SHORT=10}},
}
local TIP = {
  [-11] = { "Schneidenaxt des Tigers", "Zweihändig", "+14 Stärke", "+13 Beweglichkeit" },
  [-22] = { "Schneidenaxt des Adlers", "Zweihändig", "|cffffffff+13 Ausdauer|r", "+14 Intelligenz" },
  [-33] = { "Schneidenaxt der Magie", "Anlegen: Erhöht die Zaubermacht um 23." },
}
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  local x = DB[id]; if not x then return oldInfo(id) end
  return x[1], "|cff1eff00|Hitem:"..id.."|h["..x[1].."]|h|r", x[2], 59, x[4], "", "", 1, x[5], 0, x[3]
end
C_Item.GetItemInfoInstant = function(v)
  local id = type(v) == "number" and v or tonumber(string.match(v, "item:(%d+)"))
  local x = DB[id]; if not x then return nil end
  return id, "", "", x[5], 0, x[6], x[7]
end
-- GetItemStats ignoriert den Suffix (wie im Spiel ohne vollständigen Link)
C_Item.GetItemStats = function(link)
  local id = tonumber(string.match(link, "item:(%d+)"))
  local x = DB[id]; if not x then return nil end
  local c = {} for k, v in pairs(x[8]) do c[k] = v end
  return c
end
local tipCalls = 0
C_TooltipInfo = { GetItemKey = function(id, ilvl, suffix)
  tipCalls = tipCalls + 1
  local l = TIP[suffix]; if not l then return { lines = {} } end
  local out = {} for _, t in ipairs(l) do out[#out + 1] = { leftText = t } end
  return { lines = out }
end }
function GetInventoryItemLink() return nil end

local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
d.upgrade.spec = "RET"
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local T = tabs(); T[4].scripts.OnClick(T[4])
AH.pages = { {} }
for _, sfx in ipairs({ -11, -22, -33, -44 }) do
  table.insert(AH.pages[1], { itemKey = { itemID = 2001, itemLevel = 59, itemSuffix = sfx, battlePetSpeciesID = 0 }, minPrice = 55000, totalQuantity = 1 })
end
table.insert(AH.pages[1], { itemKey = { itemID = 2002, itemLevel = 59, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 52000, totalQuantity = 1 })
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
local by = {}
for _, x in ipairs(visible()) do by[x.key] = x; print(x.key, string.format("%.1f", x.score), x.approx and "geschätzt" or "") end
local tiger, eagle, magic, unknown = by["2001:59:-11:0"], by["2001:59:-22:0"], by["2001:59:-33:0"], by["2001:59:-44:0"]
assert(tiger and eagle and magic and unknown, "alle Varianten gelistet")
assert(not tiger.approx and tiger.score > unknown.score + 10, "Tiger: Stärke + Beweglichkeit eingerechnet")
assert(magic.score > unknown.score + 10, "Magie: Zaubermacht eingerechnet")
assert(tiger.score ~= eagle.score and eagle.score ~= magic.score, "Varianten unterscheiden sich")
assert(unknown.approx, "ohne Tooltip: als geschätzt markiert")
local hasStr; for _, p in ipairs(tiger.parts) do if p.id == "str" and p.value == 14 then hasStr = true end end
assert(hasStr, "Stärke 14 aus dem Tooltip")
-- Tooltip-Zeilen ohne Fehler, DPS schön formatiert
for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r, "deal")) == "table" then r.scripts.OnEnter(r) end end
print("ALLE ZUFALLSWERTE-TESTS OK")
