-- Gewichte 1.31 (Wowhead + wowtbc.gg) und Zauberschaden: Heil-Items melden Heilung und Schaden getrennt
-- (ITEM_MOD_SPELL_HEALING_DONE_SHORT 18 / ITEM_MOD_SPELL_DAMAGE_DONE_SHORT 6, ingame geprüft).
-- Für Heiler zählt der Schadensanteil nicht, "Schaden und Heilung" (SPELL_POWER) voll.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
local CLASS, SPEC = "PRIEST", 2
function UnitClass() return "Priester", CLASS, 5 end
function UnitLevel() return 56 end
function GetSpecialization() return SPEC end
function GetInventoryItemLink() return nil end
Enum.ItemClass = { Weapon = 2, Armor = 4 }
local DB = {
  [7001] = { "Robe der Heilung", { ITEM_MOD_SPELL_HEALING_DONE_SHORT = 30, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 10 } },
  [7002] = { "Robe der Zauberei", { ITEM_MOD_SPELL_POWER_SHORT = 30 } },
}
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  local x = DB[id]; if not x then return oldInfo(id) end
  return x[1], "|cff1eff00|Hitem:" .. id .. "|h[" .. x[1] .. "]|h|r", 3, 55, 50, "", "", 1, "INVTYPE_CHEST", 0, 20000
end
C_Item.GetItemInfoInstant = function(v)
  local id = type(v) == "number" and v or tonumber(string.match(v, "item:(%d+)"))
  if not DB[id] then return nil end
  return id, "", "", "INVTYPE_CHEST", 0, 4, 1
end
C_Item.GetItemStats = function(link)
  local id = tonumber(string.match(link, "item:(%d+)"))
  local x = DB[id]; if not x then return nil end
  local c = {} for k, v in pairs(x[2]) do c[k] = v end
  return c
end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end

-- Zuordnung der Client-Schlüssel
local function keyOf(raw) for _, p in ipairs(ns.STAT_PATTERNS) do if raw:find(p[1], 1, true) then return p[2] end end end
assert(keyOf("ITEM_MOD_SPELL_DAMAGE_DONE_SHORT") == "sd", "Schadensanteil eigener Wert")
assert(keyOf("ITEM_MOD_SPELL_HEALING_DONE_SHORT") == "heal")
assert(keyOf("ITEM_MOD_SPELL_POWER_SHORT") == "sp")
assert(ns.FinishWeights({ heal = 1, sp = 1 }).sd == 0, "Heiler: Zauberschaden zählt nicht")
assert(ns.FinishWeights({ sp = 0.82 }).sd == 0.82, "sonst wie Zaubermacht")

-- Gewichte laut Wowhead/wowtbc
local function spec(cls, id) for _, s in ipairs(ns.CLASSES[cls].specs) do if s.id == id then return s end end end
for _, prof in ipairs({ "DEF", "BAL", "OFF" }) do
  local w = spec("PALADIN", "PROT").pw[prof]
  assert(math.abs(w.hit / w.sp - 21) < 0.3 and math.abs(w.exp / w.sp - 15) < 0.3 and math.abs(w.crit / w.sp - 12) < 0.3,
    "Schutz-Paladin " .. prof .. ": 1 % Treffer = 21, Expertise = 15, Krit = 12 Zaubermacht")
end
local ret = spec("PALADIN", "RET").w
assert(math.abs(ret.hit / ret.ap - 71.4) < 1 and math.abs(ret.wskill / ret.ap - 32) < 1, "Vergelter: Wowhead-Umrechnung")
assert(spec("WARRIOR", "PROT").w.hit == 24 and spec("WARRIOR", "PROT").w.exp == 18)
assert(spec("ROGUE", "ASSA").w.exp == 12 and spec("ROGUE", "COMBAT").w.wskill == 10, "Schurken: Expertise und Waffenfertigkeit")
assert(spec("WARRIOR", "FURY").w.wskill == 12 and spec("WARRIOR", "FURY").w.crit == 15)
for _, id in ipairs({ "AFFLI", "DEMO", "DESTRO" }) do
  local w = spec("WARLOCK", id).w
  assert(w.sta == 0.1 and w.int == 0.2 and w.spen == 1.0, "Hexer " .. id)
end
for _, c in ipairs({ { "MAGE", "ARCANE" }, { "MAGE", "FIRE" }, { "MAGE", "FROST" }, { "SHAMAN", "ELE" }, { "DRUID", "BALANCE" }, { "PRIEST", "SHADOW" } }) do
  assert(spec(c[1], c[2]).w.spen == 1.0, "Zauberdurchschlag " .. c[2])
end
for _, c in ipairs({ { "PRIEST", "HOLY" }, { "PRIEST", "DISC" }, { "PALADIN", "HOLY" }, { "SHAMAN", "RESTO" }, { "DRUID", "RESTO" } }) do
  assert(spec(c[1], c[2]).w.sp == 1, "Heiler: Schaden und Heilung zählt voll " .. c[1] .. " " .. c[2])
end

-- im Upgrades-Tab: Heilig-Priester und Schatten-Priester sehen dieselben Roben verschieden
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local function scores(specId)
  d.upgrade.class, d.upgrade.spec = "PRIEST", specId
  local T = tabs(); T[4].scripts.OnClick(T[4])
  AH.pages = { {
    { itemKey = { itemID = 7001, itemLevel = 55, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 20000, totalQuantity = 1 },
    { itemKey = { itemID = 7002, itemLevel = 55, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 20000, totalQuantity = 1 },
  } }
  GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
  local o = {}
  for _, x in ipairs(visible()) do o[x.itemID] = x.score end
  return o
end
local holy = scores("HOLY")
print(string.format("Heilig: Heil-Robe %.1f, Zauber-Robe %.1f", holy[7001] or -1, holy[7002] or -1))
assert(holy[7001] and holy[7002] and math.abs(holy[7001] - holy[7002]) < 0.01, "Heiler: 30 Heilung = 30 Schaden und Heilung, Schadensanteil zählt nicht")
local shadow = scores("SHADOW")
print(string.format("Schatten: Heil-Robe %s, Zauber-Robe %.1f", tostring(shadow[7001]), shadow[7002] or -1))
assert(shadow[7002] and (not shadow[7001] or shadow[7001] < shadow[7002] / 2), "Schatten: nur der Schadensanteil zählt")
print("ALLE GEWICHTE-1.31-TESTS OK")
