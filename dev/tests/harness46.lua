-- Waffentempo: langsame Waffen bekommen bei Specs mit spec.swing einen Zuschlag, schnelle einen Abzug.
-- Tempo kommt aus dem Tooltip (rechte Spalte "Tempo 3,80"), die Angriffskraft vom Charakter.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Krieger", "WARRIOR", 1 end
function UnitLevel() return 60 end
function GetSpecialization() return 1 end
function CanDualWield() return true end
function IsShiftKeyDown() return false end
function UnitAttackPower() return 1200, 200, 0 end
function UnitRangedAttackPower() return 300, 0, 0 end
SPEED = "Tempo"
Enum.ItemClass = { Weapon = 2, Armor = 4 }
-- id = { Name, Platz, Unterklasse, Tempo-Text (rechte Spalte) }
local DB = {
  [4001] = {"Langsame Axt", "INVTYPE_2HWEAPON", 1, "Tempo 3,80"},
  [4002] = {"Schnelle Axt", "INVTYPE_2HWEAPON", 1, "Tempo 2.60"},
  [4003] = {"Axt ohne Tooltip", "INVTYPE_2HWEAPON", 1, nil},
  [4004] = {"Langsames Schwert", "INVTYPE_WEAPON", 7, "|cffffffffTempo 2,90|r"},
  [4005] = {"Langsame Nebenhand", "INVTYPE_WEAPONOFFHAND", 7, "Tempo 2,90"},
  [4006] = {"Langsamer Dolch", "INVTYPE_WEAPON", 15, "Tempo 1,90"},
}
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  local x = DB[id]; if not x then return oldInfo(id) end
  return x[1], "|cff1eff00|Hitem:"..id.."|h["..x[1].."]|h|r", 3, 60, 55, "", "", 1, x[2], 0, 100000
end
C_Item.GetItemInfoInstant = function(v)
  local id = type(v) == "number" and v or tonumber(string.match(v, "item:(%d+)"))
  local x = DB[id]; if not x then return nil end
  return id, "", "", x[2], 0, 2, x[3]
end
C_Item.GetItemStats = function(link)
  local id = tonumber(string.match(link, "item:(%d+)"))
  if not DB[id] then return nil end
  return { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = DB[id][5] or 50 }
end
C_TooltipInfo = { GetHyperlink = function(link)
  local id = tonumber(string.match(link, "item:(%d+)"))
  local x = DB[id]; if not x then return { lines = {} } end
  local lines = { { leftText = x[1] }, { leftText = "Zweihändig", rightText = "Axt" } }
  if x[4] then lines[#lines + 1] = { leftText = "90 - 150 Schaden", rightText = x[4] } end
  return { lines = lines }
end }
function GetInventoryItemLink() return nil end

local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end

-- Tempo lesen: Komma und Punkt, Farbcodes, kein Tempo
assert(ns.WeaponSpeed("item:4001") == 3.8, "Tempo 3,80")
assert(ns.WeaponSpeed("item:4002") == 2.6, "Tempo 2.60")
assert(ns.WeaponSpeed("item:4004") == 2.9, "Farbcodes entfernt")
assert(ns.WeaponSpeed("item:4003") == nil, "ohne Tempo-Zeile kein Wert")

fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
d.settings.buildWeapons = false -- alle Waffenarten bewerten, auch Einhand und Nebenhand
local function scan(class, spec)
  d.upgrade.class, d.upgrade.spec = class, spec
  AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
  fire("AUCTION_HOUSE_SHOW")
  local T = tabs(); T[4].scripts.OnClick(T[4])
  AH.pages = { {} }
  for id in pairs(DB) do
    table.insert(AH.pages[1], { itemKey = { itemID = id, itemLevel = 60, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 101000, totalQuantity = 1 })
  end
  GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
  local by = {}
  for _, x in ipairs(visible()) do by[x.itemID] = x end
  return by
end
local function part(x, id) for _, p in ipairs(x and x.parts or {}) do if p.id == id then return p end end end

-- Waffen-Krieger: Zweihand mit Tempo-Gewicht
local by = scan("WARRIOR", "ARMS")
assert(ns.swingAP.melee == 1400, "echte Angriffskraft: " .. tostring(ns.swingAP.melee))
local slow, fast, none = by[4001], by[4002], by[4003]
assert(slow and fast and none, "alle Zweihandäxte bewertet")
print(string.format("Waffen: langsam %.1f, schnell %.1f, ohne Tempo %.1f", slow.score, fast.score, none.score))
assert(slow.score > none.score and none.score > fast.score, "langsam > ohne Tempo > schnell")
local w2 = ns.CLASSES.WARRIOR.specs[1].swing.two * ns.CLASSES.WARRIOR.specs[1].w.dps
local expect = w2 * (3.8 - 3.3) * (50 + 1400 / 14)
local sp = part(slow, "speed")
assert(sp and sp.value == 3.8, "Tempo im Tooltip-Teil")
assert(math.abs((slow.score - none.score) - expect) < 0.5,
  string.format("Zuschlag %.2f, erwartet etwa %.2f", slow.score - none.score, expect))
assert(part(fast, "speed").score < 0, "schnelle Waffe: Abzug")
assert(not part(none, "speed"), "ohne Tempo kein Teil")

-- Furor: Einhand zählt, reine Nebenhand nicht, Dolch gegen Bezugstempo 1,7
by = scan("WARRIOR", "FURY")
assert(by[4004] and part(by[4004], "speed") and part(by[4004], "speed").score > 0, "Haupthand langsam: Zuschlag")
assert(by[4005] and not part(by[4005], "speed"), "Nebenhand: Tempo zählt nicht")
local dg = part(by[4006], "speed")
assert(dg and dg.score > 0, "Dolch 1,9 liegt über dem Dolch-Bezug 1,7")

-- Schutz-Krieger: schnelle Haupthand ist besser (Heldenhafter Stoß, Wut pro Treffer)
d.settings.buildWeapons = true -- Schild-Build: keine Beidhändigkeit
DB[4008] = {"Flinkes Schwert", "INVTYPE_WEAPON", 7, "Tempo 1,60"}
by = scan("WARRIOR", "PROT")
local pf, ps = part(by[4006], "speed"), part(by[4004], "speed")
assert(pf and pf.score > 0, "Schutz: Dolch 1,9 schneller als 2,4 -> Zuschlag")
assert(ps and ps.score < 0, "Schutz: Schwert 2,9 langsamer als 2,4 -> Abzug")
local pw = ns.CLASSES.WARRIOR.specs[3]
assert(math.abs(pf.score - pw.swing.fastOne * pw.w.dps * (1 / 1.9 - 1 / 2.4)) < 0.01, "Formel schnell")

-- Schutz-Paladin: ebenfalls schnell (eigene Gewichte je Profil)
function UnitClass() return "Paladin", "PALADIN", 2 end
by = scan("PALADIN", "PROT")
assert(by[4004] and part(by[4004], "speed").score < 0 and part(by[4008], "speed").score > 0, "Paladin: schnell besser")
d.settings.buildWeapons = false

-- Kampf-Schurke: getragen langsames Schwert (Haupthand) und schneller Dolch (Nebenhand)
function UnitClass() return "Schurke", "ROGUE", 4 end
DB[4010] = {"Getragenes Schwert", "INVTYPE_WEAPON", 7, "Tempo 2,70", 45}
DB[4011] = {"Getragener Dolch", "INVTYPE_WEAPON", 15, "Tempo 1,40", 45}
DB[4007] = {"Flinker Dolch", "INVTYPE_WEAPON", 15, "Tempo 1,30"}
function GetInventoryItemLink(_, slot)
  if slot == 16 then return "|cff1eff00|Hitem:4010|h[Getragenes Schwert]|h|r" end
  if slot == 17 then return "|cff1eff00|Hitem:4011|h[Getragener Dolch]|h|r" end
end
by = scan("ROGUE", "COMBAT")
for id, x in pairs(by) do print(id, x.slotLabel, string.format("%.1f", x.score)) end
assert(by[4004] and by[4004].slotLabel == "Haupthand", "langsames Schwert ersetzt die Haupthand, nicht den Dolch")
assert(by[4007] and by[4007].slotLabel == "Nebenhand", "schneller Dolch ersetzt die Nebenhand")
assert(part(by[4007], "speed").score > 0, "Nebenhand schnell: Zuschlag")
function GetInventoryItemLink() return nil end
function UnitClass() return "Krieger", "WARRIOR", 1 end

-- Tooltips ohne Fehler (auch negatives Vorzeichen)
scan("WARRIOR", "ARMS")
for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r, "deal")) == "table" then r.scripts.OnEnter(r) end end
print("ALLE WAFFENTEMPO-TESTS OK")
