-- Zauber-Treffer-Cap 17 % für Caster-Specs: Werte über dem Cap zählen kaum noch.
-- Aktueller Wert aus GetSpellHitModifier, sonst (unplausibel oder kleiner) aus GetHitModifier.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
local melee, spell = 3, 15
function UnitClass() return "Priester", "PRIEST", 5 end
function UnitLevel() return 60 end
function GetSpecialization() return 3 end
function IsShiftKeyDown() return false end
function GetHitModifier() return melee end
function GetSpellHitModifier() return spell end
Enum.ItemClass = { Weapon = 2, Armor = 4 }
local DB = {
  -- +3 % Zaubertreffer (Wertung 24) und +2 % allgemeiner Treffer (Wertung 20)
  [5001] = {"Kapuze des Zielens", {ITEM_MOD_HIT_SPELL_RATING_SHORT = 24}},
  [5002] = {"Kapuze der Treffsicherheit", {ITEM_MOD_HIT_RATING_SHORT = 20}},
  [5003] = {"Kapuze der Macht", {ITEM_MOD_SPELL_POWER_SHORT = 20}},
}
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  local x = DB[id]; if not x then return oldInfo(id) end
  return x[1], "|cff1eff00|Hitem:"..id.."|h["..x[1].."]|h|r", 3, 60, 55, "", "", 1, "INVTYPE_HEAD", 0, 10000
end
C_Item.GetItemInfoInstant = function(v)
  local id = type(v) == "number" and v or tonumber(string.match(v, "item:(%d+)"))
  if not DB[id] then return nil end
  return id, "", "", "INVTYPE_HEAD", 0, 4, 1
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

local shadow = ns.CLASSES.PRIEST.specs[3]
local t = ns.Tiers(shadow)
assert(t and t.shit and t.shit[1][1] == 17 and t.hit[1][1] == 17, "Schatten: Cap 17 % für Zauber- und allgemeinen Treffer")
assert(ns.Tiers(ns.CLASSES.PRIEST.specs[2]) == nil, "Heiler ohne Zaubertreffer-Gewicht: kein Cap")

fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
local function scan()
  d.upgrade.class, d.upgrade.spec = "PRIEST", "SHADOW"
  AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
  fire("AUCTION_HOUSE_SHOW")
  local T = tabs(); T[4].scripts.OnClick(T[4])
  AH.pages = { {} }
  for id in pairs(DB) do
    table.insert(AH.pages[1], { itemKey = { itemID = id, itemLevel = 60, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 10500, totalQuantity = 1 })
  end
  GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
  local by = {}
  for _, x in ipairs(visible()) do by[x.itemID] = x end
  return by
end
local function note(x, stat) for _, n in ipairs(x and x.capNotes or {}) do if n.stat == stat then return n end end end

-- 15 % Zaubertreffer: von +3 % zählen nur 2 % voll
local by = scan()
local n = note(by[5001], "shit")
assert(n and n.cur == 15 and n.cap == 17 and math.abs(n.useful - 2) < 1e-9, "Zaubertreffer: 2 von 3 % voll")
local w = shadow.w.shit
local expect = 2 * w + 1 * 0.1 * w
assert(math.abs(by[5001].score - expect) < 0.01, string.format("Wertung %.2f, erwartet %.2f", by[5001].score, expect))
-- allgemeiner Treffer zählt für Caster gegen denselben Cap
local nh = note(by[5002], "hit")
assert(nh and nh.cur == 15 and math.abs(nh.useful - 2) < 1e-9, "allgemeiner Treffer: auch Cap 17 %, Stand 15 %")

-- unplausibler Zauberwert -> Nahkampf-Treffer (3 %) gilt, alles zählt voll
spell = 250
by = scan()
n = note(by[5001], "shit")
assert(n and n.cur == 3 and n.useful == 3, "Fallback auf GetHitModifier")
-- Zauberwert kleiner als Nahkampf (API-Fehler) -> Nahkampf
melee, spell = 5, 1
by = scan()
assert(note(by[5001], "shit").cur == 5, "kleinerer Zauberwert wird ignoriert")

-- Tooltip ohne Fehler, mit "Zaubertreffer"
melee, spell = 3, 15
scan()
local seen
local oldAdd = GameTooltip.AddLine
GameTooltip.AddLine = function(self, text, ...) if type(text) == "string" and text:find("^Zaubertreffer: du hast 15.0 %%, Ziel 17.0 %%") then seen = true end return oldAdd(self, text, ...) end
for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r, "deal")) == "table" then r.scripts.OnEnter(r) end end
assert(seen, "Tooltip zeigt den Zaubertreffer-Stand")
print("ALLE CASTER-CAP-TESTS OK")
