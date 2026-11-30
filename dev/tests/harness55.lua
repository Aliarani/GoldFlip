-- Leveln oder Endgame, erkannt an den Gegnern der eigenen Kämpfe: Ziele für Treffer und Verteidigung
-- je nach Stufenabstand (gegen grüne Gegner zählt Treffer nur bis 4,4 %, gegen Bosse bis 8 %).
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function GetHitModifier() return 4 end
function GetSpecialization() return 2 end
function CanDualWield() return false end
function IsShiftKeyDown() return false end
Enum.ItemClass = { Weapon = 2, Armor = 4 }
local DB = {
  [6001] = {"Galganns Feuerhammer", 4, "Tempo 2,20", {ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20.9, ITEM_MOD_SPELL_POWER_SHORT = 54},
            {"Anlegen: Erhöht durch magische Zauber und Effekte verursachten Schaden und Heilung um bis zu 54.",
             "|cff00ff00Anlegen: Chance, beim Wirken eines Schadenszaubers, das Ziel mit 64 bis 90 Feuerschaden zu überziehen.|r"}},
  [6002] = {"Klinge der Genauigkeit", 7, "Tempo 2,20", {ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 21, ITEM_MOD_HIT_RATING_SHORT = 2, ITEM_MOD_SPELL_POWER_SHORT = 54},
            {"|cff00ff00Anlegen: Chance, beim Wirken eines Schadenszaubers, das Ziel mit 64 bis 90 Feuerschaden zu überziehen.|r"}},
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

-- Ziele je Stufenabstand und aus einer Verteilung
local c = ns.TargetCaps(3, 60)
assert(c.hit == 8 and c.shit == 17 and c.exp == 6.5 and c.exp2 == 14 and c.def == 440, "Boss auf 60 wie bisher")
c = ns.TargetCaps(0, 56)
assert(c.hit == 5 and c.shit == 4 and c.def == 405, "gleichstufig auf 56")
c = ns.TargetCaps(-3, 50)
assert(c.hit == 4.4 and c.shit == 1 and c.def == 360, "drei Stufen tiefer auf 50")
c = ns.FightCaps({ [-3] = 3, [0] = 1 }, 56)
assert(math.abs(c.hit - (4.4 * 3 + 5) / 4) < 1e-9 and math.abs(c.shit - 7 / 4) < 1e-9, "gewichteter Mittelwert")
local prot
for _, s in ipairs(ns.CLASSES.PALADIN.specs) do if s.id == "PROT" then prot = s end end
local t = ns.TiersFor(prot, ns.TargetCaps(-3, 50))
assert(t.hit[1][1] == 4.4 and t.hit[2][1] == 4.4 and t.exp[1][1] == 4.4 and t.def[1][1] == 360, "Stufen umgerechnet")
assert(ns.Tiers(prot).hit[1][1] == 8, "Grundwerte bleiben")

fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
d.upgrade.class, d.upgrade.spec, d.upgrade.profile = "PALADIN", "PROT", "BAL"

-- Kämpfe erkennen: Ziel im Kampf, Stufe des Gegners
local target, inCombat = nil, true
function UnitExists(u) return u == "target" and target ~= nil end
function UnitGUID(u) return u == "target" and target and target.guid or "Player-1" end
function UnitIsPlayer(u) return u == "target" and target and target.player or false end
function UnitCanAttack() return target and not target.friend end
function UnitIsDead() return false end
function UnitClassification() return target and target.cls or "normal" end
function UnitAffectingCombat() return inCombat end
local oldLevel = UnitLevel
function UnitLevel(u) if u == "target" then return target and target.level end return oldLevel(u) end
local mobN = 0
local function fight(level, extra)
  mobN = mobN + 1
  target = { guid = "Creature-" .. mobN, level = level }
  for k, v in pairs(extra or {}) do target[k] = v end
  fire("PLAYER_TARGET_CHANGED")
end
local p = ns.Market.FightProfile(56, true)
assert(not p.detected and p.caps.hit == 5 and not p.endgame, "ohne Kämpfe: Leveln gegen gleichstufige Gegner")
assert(not ns.Market.FightProfile(60, true).detected and ns.Market.FightProfile(60, true).caps.hit == 8, "auf 60: Endgame")
for _ = 1, 10 do fight(53) end      -- grüne Gegner
fight(55)                            -- ein gelber
target = { guid = "Creature-1", level = 53 }; fire("PLAYER_TARGET_CHANGED") -- derselbe Gegner nochmal: zählt nicht
inCombat = false; fight(56); inCombat = true                                -- nur angeklickt, kein Kampf
fight(50, { player = true })                                                 -- Spieler: zählt nicht
fight(56, { friend = true })                                                 -- freundlich: zählt nicht
local key
for k in pairs(d.fights) do key = k end
assert(d.fights[key].n == 11, "11 Kämpfe gezählt: " .. tostring(d.fights[key].n))
p = ns.Market.FightProfile(56, true)
assert(not p.detected, "noch unter 12 Kämpfen")
fight(52)
p = ns.Market.FightProfile(56, true)
print(p.label, string.format("Treffer %.2f / %.2f, Verteidigung %d", p.caps.hit, p.caps.shit, p.caps.def))
assert(p.detected and p.top == "green" and p.label == "Leveln, meist grüne Gegner")
assert(p.caps.hit > 4.4 and p.caps.hit < 4.5 and p.caps.shit < 1.5, "Ziel fast wie bei grünen Gegnern")
assert(not ns.Market.FightProfile(56, false).detected, "andere Klasse: keine eigenen Kämpfe")
-- Boss ("??" = Stufe -1) und Weltboss zählen als drei Stufen höher
fight(-1); fight(58, { cls = "worldboss" })
assert(d.fights[key].c[3] and d.fights[key].c[3] > 1.9, "zwei Bosse")

-- Upgrades: gegen grüne Gegner zählen 2 % Treffer kaum (Ziel 4,4 %, du hast 4 %), gegen Bosse voll
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local T = tabs(); T[4].scripts.OnClick(T[4])
d.settings.minUpgrade = -100
local function blade(dist)
  d.fights[key] = { n = 20, c = dist }
  AH.pages = { { { itemKey = { itemID = 6002, itemLevel = 50, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 30000, totalQuantity = 1 } } }
  GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
  for _, x in ipairs(visible()) do if x.itemID == 6002 then return x end end
end
local g, b = blade({ [-3] = 20 }), blade({ [3] = 20 })
print(string.format("grün %.1f, Boss %.1f", g.score, b.score))
assert(g and b and math.abs((b.score - g.score) - (2 * 17.2 - (0.4 * 17.2 + 1.6 * 1.72))) < 0.5, "Treffer über dem Ziel zählt kaum")
local note
for _, n in ipairs(g.capNotes or {}) do if n.stat == "hit" then note = n end end
assert(note and note.cap == 4.4 and math.abs(note.useful - 0.4) < 1e-9, "Treffer-Ziel 4,4 %, davon nur 0,4 % nützlich")
assert(g.capTarget == "Leveln, meist grüne Gegner (aus deinen letzten Kämpfen)")

-- Leiste: nur Anzeige
local F = GoldFlipFrame
d.fights[key] = { n = 20, c = { [-3] = 20 } }
T[4].scripts.OnClick(T[4])
assert(F.upCtl.target.text.text:find("Leveln") and F.upCtl.target.text.text:find("grün"), F.upCtl.target.text.text)
F.upCtl.target.scripts.OnEnter(F.upCtl.target)
d.fights = {}
T[4].scripts.OnClick(T[4])
assert(F.upCtl.target.text.text:find("lernt noch"), "ohne Kämpfe")
F.upCtl.target.scripts.OnEnter(F.upCtl.target)
for _, r in ipairs(F.rows) do local dl = r.shown and rawget(r, "deal") if type(dl) == "table" then r.scripts.OnEnter(r) end end
print("ALLE LEVELN-ENDGAME-TESTS OK")
