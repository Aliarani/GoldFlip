-- Expertise als Wertung (10 = 1 %) und Waffenfertigkeit je Waffenart (ITEM_MOD_SWORDS_SHORT usw.),
-- so wie der Forever-Client sie für "Handschützer des Klingenmeisters" meldet.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Schurke", "ROGUE", 4 end
function UnitLevel() return 60 end
function GetSpecialization() return 3 end
function CanDualWield() return true end
function IsShiftKeyDown() return false end
Enum.ItemClass = { Weapon = 2, Armor = 4 }
local DB = {
  -- echte Rohwerte aus dem Spiel (plus Rüstung)
  [3001] = {"Handschützer des Klingenmeisters", {RESISTANCE0_NAME = 201, ITEM_MOD_SWORDS_SHORT = 1,
            ITEM_MOD_AXES_SHORT = 1, ITEM_MOD_DAGGERS_SHORT = 1, ITEM_MOD_PHYSICAL_DAMAGE_DONE_SHORT = 1,
            ITEM_MOD_EXPERTISE_RATING_SHORT = 10}},
  [3002] = {"Handschuhe ohne Fertigkeit", {RESISTANCE0_NAME = 201, ITEM_MOD_EXPERTISE_RATING_SHORT = 10}},
  -- nur Äxte: Schurken führen keine Äxte
  [3003] = {"Axthandschuhe", {RESISTANCE0_NAME = 201, ITEM_MOD_EXPERTISE_RATING_SHORT = 10, ITEM_MOD_AXES_SHORT = 5}},
}
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  local x = DB[id]; if not x then return oldInfo(id) end
  return x[1], "|cff1eff00|Hitem:"..id.."|h["..x[1].."]|h|r", 3, 50, 44, "", "", 1, "INVTYPE_HAND", 0, 10483
end
C_Item.GetItemInfoInstant = function(v)
  local id = type(v) == "number" and v or tonumber(string.match(v, "item:(%d+)"))
  if not DB[id] then return nil end
  return id, "", "", "INVTYPE_HAND", 0, 4, 2
end
C_Item.GetItemStats = function(link)
  local id = tonumber(string.match(link, "item:(%d+)"))
  local x = DB[id]; if not x then return nil end
  local c = {} for k, v in pairs(x[2]) do c[k] = v end
  return c
end
function GetInventoryItemLink() return nil end

local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end

-- Erkennung der Schlüssel
assert(ns.WeaponSkillOf("ITEM_MOD_SWORDS_SHORT") == "ws:7", "Schwerter")
assert(ns.WeaponSkillOf("ITEM_MOD_TWO_HANDED_SWORDS_SHORT") == "ws:8", "Zweihandschwerter vor Schwertern")
assert(ns.WeaponSkillOf("ITEM_MOD_DAGGERS_SHORT") == "ws:15", "Dolche")
assert(ns.WeaponSkillOf("ITEM_MOD_STAMINA_SHORT") == nil, "Ausdauer ist keine Waffenfertigkeit")
assert(ns.WeaponSkillOf("ITEM_MOD_STAVES_SHORT") == "ws:10", "Stäbe")
assert(ns.RATING_PER_PCT.exp == 10, "Expertise 10 = 1 %")

fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
d.upgrade.class = "ROGUE"; d.upgrade.spec = "SUB"
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local T = tabs(); T[4].scripts.OnClick(T[4])
AH.pages = { {} }
for id in pairs(DB) do
  table.insert(AH.pages[1], { itemKey = { itemID = id, itemLevel = 44, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 11000, totalQuantity = 1 })
end
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
local by = {}
for _, x in ipairs(visible()) do by[x.itemID] = x; print(x.key, x.itemID, string.format("%.2f", x.score)) end
local blade, plain, axe = by[3001], by[3002], by[3003]
assert(blade and plain and axe, "alle drei Handschuhe bewertet")
local function part(x, id) for _, p in ipairs(x.parts or {}) do if p.id == id then return p end end end
local e = part(plain, "exp")
assert(e and math.abs(e.value - 1.0) < 1e-9, "Expertise als 1,0 % gezählt, nicht als 10: " .. tostring(e and e.value))
local ws = part(blade, "wskill")
assert(ws and ws.value == 1, "Waffenfertigkeit +1 erkannt")
local n = 0; for _, p in ipairs(blade.parts) do if p.id == "wskill" then n = n + 1 end end
assert(n == 1, "Schwerter und Dolche zählen nicht doppelt")
local wsk = ns.CLASSES.ROGUE.specs[3].w.wskill
assert(blade.score > plain.score and blade.score - plain.score <= wsk * 1.25 + 1e-9,
  string.format("Plus genau eine Waffenart: %.2f vs %.2f", blade.score, plain.score))
assert(math.abs(axe.score - plain.score) < 1e-9, "Äxte zählen für Schurken nicht")
-- Tooltip ohne Fehler
for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r, "deal")) == "table" then r.scripts.OnEnter(r) end end
print("ALLE EXPERTISE-/WAFFENFERTIGKEIT-TESTS OK")
