-- Effekte (Procs, Benutzen) stecken nicht in der Wertung: getragenes Item mit Effekt -> unsicher,
-- kein Top-Deal, Hinweis im Tooltip. Fall aus dem Spiel: Galganns Feuerhammer gegen Dimensionsklinge.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function GetSpecialization() return 2 end
function CanDualWield() return false end
function IsShiftKeyDown() return false end
Enum.ItemClass = { Weapon = 2, Armor = 4 }
local DB = {
  [6001] = {"Galganns Feuerhammer", 4, "Tempo 2,20", {ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20.9, ITEM_MOD_SPELL_POWER_SHORT = 54},
            {"Anlegen: Erhöht durch magische Zauber und Effekte verursachten Schaden und Heilung um bis zu 54.",
             "|cff00ff00Anlegen: Chance, beim Wirken eines Schadenszaubers, das Ziel mit 64 bis 90 Feuerschaden zu überziehen.|r"}},
  [6002] = {"Dimensionsklinge des Verteidigers", 7, "Tempo 1,60", {ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 35,
            ITEM_MOD_STAMINA_SHORT = 8, ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 3, ITEM_MOD_SPELL_POWER_SHORT = 4},
            {"Anlegen: Verteidigung +3.", "Anlegen: Verringert die Chance, dass Gegner Euren Angriffen ausweichen, um 1%."}},
}
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  local x = DB[id]; if not x then return oldInfo(id) end
  return x[1], "|cff1eff00|Hitem:"..id.."|h["..x[1].."]|h|r", 3, 59, 54, "", "", 1, "INVTYPE_WEAPON", 0, 41376
end
C_Item.GetItemInfoInstant = function(v)
  local id = type(v) == "number" and v or tonumber(string.match(v, "item:(%d+)"))
  local x = DB[id]; if not x then return nil end
  return id, "", "", "INVTYPE_WEAPON", 0, 2, x[2]
end
C_Item.GetItemStats = function(link)
  local id = tonumber(string.match(link, "item:(%d+)"))
  local x = DB[id]; if not x then return nil end
  local c = {} for k, v in pairs(x[4]) do c[k] = v end
  return c
end
local tipLines = {}
C_TooltipInfo = { GetHyperlink = function(link)
  local id = tonumber(string.match(link, "item:(%d+)"))
  local x = DB[id]
  if not x then
    local l = tipLines[link]; if not l then return { lines = {} } end
    local out = {} for _, t in ipairs(l) do out[#out + 1] = { leftText = t } end
    return { lines = out }
  end
  local out = { { leftText = x[1] }, { leftText = "Einhändig", rightText = x[3] } }
  for _, t in ipairs(x[5]) do out[#out + 1] = { leftText = t } end
  return { lines = out }
end }
function GetInventoryItemLink(_, slot)
  if slot == 16 then return "|cff1eff00|Hitem:6001|h[Galganns Feuerhammer]|h|r" end
end

local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end

-- Erkennung
assert(ns.ItemEffect("item:6001"):find("Chance, beim Wirken"), "Proc beim Hammer erkannt")
assert(ns.ItemEffect("item:6002") == nil, "\"Verringert die Chance\" ist ein Wert, kein Effekt")
tipLines["x:1"] = { "Ring", "Benutzen: Stellt 500 Mana wieder her." }
tipLines["x:2"] = { "Schwert", "Chance bei Treffer: Verursacht 100 Schaden." }
tipLines["x:3"] = { "Ring", "Anlegen: Erhöht Eure Chance, einen kritischen Treffer zu erzielen, um 1%." }
assert(ns.ItemEffect("x:1"), "Benutzen-Effekt")
assert(ns.ItemEffect("x:2"), "Chance bei Treffer")
assert(ns.ItemEffect("x:3") == nil, "Krit-Zeile ist kein Effekt")
assert(ns.ItemEffect("x:leer") == nil, "leerer Tooltip: kein Effekt")
-- Hanzo-Schwert: deutscher Proc-Text "Trefferchance:" mit "Punkt(e) Schaden"
tipLines["x:4"] = { "Hanzo-Schwert", "Trefferchance: Verwundet das Ziel und fügt ihm 75 Punkt(e) Schaden zu." }
assert(ns.ItemEffect("x:4"), "Trefferchance erkannt")
assert(math.abs(ns.EffectProcDps(ns.ItemEffect("x:4")) - 75 * 1.5 / 60) < 1e-9, "75 Punkt(e) Schaden bewertet")
assert(math.abs(ns.EffectProcDps("Chance bei Treffer: Verursacht 100 Feuerschaden.") - 2.5) < 1e-9)

-- Tempo-Wert Schutz-Paladin gesenkt
assert(ns.CLASSES.PALADIN.specs[2].swing.fastOne == 15, "Schutz-Paladin: Tempo-Wert 15")

fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
d.upgrade.class, d.upgrade.spec, d.upgrade.profile = "PALADIN", "PROT", "OFF"
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local T = tabs(); T[4].scripts.OnClick(T[4])
AH.pages = { { { itemKey = { itemID = 6002, itemLevel = 59, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 49995, totalQuantity = 1 } } }
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
local blade
for _, x in ipairs(visible()) do if x.itemID == 6002 then blade = x end end
assert(blade, "Klinge wird angezeigt")
print(string.format("Klinge %.1f, getragen %.1f, %+.0f %%", blade.score, blade.eqScore or -1, blade.pct or 0))
assert(blade.effectLost and blade.effectLost:find("Feuerschaden"), "Hammer-Proc erkannt")
assert(blade.effectLostValued and not blade.unsure, "Schadens-Proc geschätzt eingerechnet, nicht unsicher")
local pdps = ns.EffectProcDps(blade.effectLost)
assert(math.abs(pdps - 77 * 1.5 / 60) < 1e-9, "64-90 Schaden, 1,5 pro Minute: " .. tostring(pdps))
local pw = ns.CLASSES.PALADIN.specs[2].pw.OFF
local eqExpect = 20.9 * pw.dps + 54 * pw.sp + 15 * pw.dps * (1 / 2.2 - 1 / 2.4) + pdps * math.max(pw.dps, 3 * pw.sp)
local eq = blade.score / (1 + blade.pct / 100)
assert(math.abs(eq - eqExpect) < 0.05, string.format("Hammer mit Proc: %.2f, erwartet %.2f", eq, eqExpect))
assert(ns.EffectProcDps("Benutzen: Verursacht 500 Feuerschaden.") == nil, "Benutzen wird nicht geschätzt")
assert(ns.EffectProcDps("Chance bei Treffer: Heilt Euch um 50 Punkte.") == nil, "Proc ohne Schaden nicht geschätzt")
assert(math.abs(ns.EffectProcDps("Chance bei Treffer: Verursacht 100 Naturschaden.") - 2.5) < 1e-9, "einzelne Schadenszahl")
assert(blade.effectNew == nil, "Klinge selbst ohne Effekt")
local sp
for _, p in ipairs(blade.parts) do if p.id == "speed" then sp = p end end
local w = ns.CLASSES.PALADIN.specs[2].pw.OFF.dps
assert(sp and math.abs(sp.score - 15 * w * (1 / 1.6 - 1 / 2.4)) < 0.01, "Tempo-Zuschlag mit 15: " .. tostring(sp and sp.score))
-- Tooltip zeigt den Hinweis
local seen
local oldAdd = GameTooltip.AddLine
GameTooltip.AddLine = function(self, text, ...) if type(text) == "string" and text:find("^Getragen, eingerechnet") then seen = true end return oldAdd(self, text, ...) end
for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r, "deal")) == "table" then r.scripts.OnEnter(r) end end
assert(seen, "Hinweis im Tooltip")
-- Proc ohne Schadenszahl: bleibt unsicher, kein Top-Deal
DB[6003] = {"Heilhammer", 4, "Tempo 2,20", {ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20.9, ITEM_MOD_SPELL_POWER_SHORT = 54},
            {"Chance bei Treffer: Heilt Euch um 50 Punkte."}}
function GetInventoryItemLink(_, slot)
  if slot == 16 then return "|cff1eff00|Hitem:6003|h[Heilhammer]|h|r" end
end
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
blade = nil
for _, x in ipairs(visible()) do if x.itemID == 6002 then blade = x end end
assert(blade and blade.unsure and not blade.effectLostValued, "Heil-Proc: unsicher")
assert(not blade.top and not blade.topCand, "kein Top-Deal bei unbewertetem Effekt")
print("ALLE EFFEKT-TESTS OK")
