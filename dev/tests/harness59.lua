-- Platzwahl mit Obergrenze (ab 1.34): Bei Ringen und Schmuck wird der Platz erst nach der
-- Treffer-/Verteidigungs-Obergrenze gewählt. Und GoldFlipAPI.v1.GetUpgrade rechnet wie der Reiter.
-- Furor-Krieger Stufe 60 mit 10 % Treffer (Ziel gegen Bosse 8 %), 1 % Treffer = 14, 1 Stärke = 1.
-- Getragen: Ring A (+2 % Treffer, 2 Stärke; linear 30, über dem Ziel aber nur 4,8), Ring B (10 Stärke).
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Krieger", "WARRIOR", 1 end
function UnitLevel() return 60 end
function GetHitModifier() return 10 end
function GetSpecialization() return 2 end
function CanDualWield() return true end
function IsShiftKeyDown() return false end
Enum.ItemClass = { Weapon = 2, Armor = 4 }
local DB = {
  [7101] = { "Ring A (Treffer)", { ITEM_MOD_HIT_RATING_SHORT = 2, ITEM_MOD_STRENGTH_SHORT = 2 } },
  [7102] = { "Ring B (Stärke)", { ITEM_MOD_STRENGTH_SHORT = 10 } },
  [7103] = { "Ring C (Stärke)", { ITEM_MOD_STRENGTH_SHORT = 9 } },
  [7104] = { "Ring D (Treffer)", { ITEM_MOD_HIT_RATING_SHORT = 1, ITEM_MOD_STRENGTH_SHORT = 3 } },
  [7105] = { "Ring E (Stufe 62)", { ITEM_MOD_STRENGTH_SHORT = 30 }, 62 },
}
local function link(id) return "|cff1eff00|Hitem:" .. id .. "|h[" .. DB[id][1] .. "]|h|r" end
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  local x = DB[id]; if not x then return oldInfo(id) end
  return x[1], link(id), 2, 55, x[3] or 50, "", "", 1, "INVTYPE_FINGER", 0, 20000
end
C_Item.GetItemInfoInstant = function(v)
  local id = type(v) == "number" and v or tonumber(string.match(v, "item:(%d+)"))
  if not DB[id] then return nil end
  return id, "", "", "INVTYPE_FINGER", 0, 4, 0
end
C_Item.GetItemStats = function(l)
  local x = DB[tonumber(string.match(l, "item:(%d+)"))]; if not x then return nil end
  local c = {} for k, v in pairs(x[2]) do c[k] = v end
  return c
end
C_TooltipInfo = { GetHyperlink = function(l)
  local x = DB[tonumber(string.match(l, "item:(%d+)"))]
  return { lines = { { leftText = x and x[1] or "?" } } }
end }
function GetInventoryItemLink(_, slot)
  if slot == 11 then return link(7101) elseif slot == 12 then return link(7102) end
end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(4)
local d = GoldFlipDB
d.upgrade.class, d.upgrade.spec = "WARRIOR", "FURY"
d.settings.minUpgrade = -100
local ctx = ns.Market.core.UpgradeContext()
assert(ctx.w.hit == 14 and ctx.w.str == 1 and ctx.tiers.hit[1][1] == 8 and ctx.capCur.hit == 10, "Ausgangslage")
local function near(a, b) return a and math.abs(a - b) < 0.05 end

-- Upgrades-Reiter
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local T = tabs(); T[4].scripts.OnClick(T[4])
local function entry(id) return { itemKey = { itemID = id, itemLevel = 55, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 20000, totalQuantity = 1 } end
AH.pages = { { entry(7103), entry(7104) } }
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
local shown = {}
for _, x in ipairs(visible()) do shown[x.itemID] = x end
local c = shown[7103]
assert(c, "Ring C ist ein Upgrade (gegen Ring A, dessen Treffer über dem Ziel liegt)")
print(string.format("Ring C: ersetzt %s, Gewinn %+.1f", c.slotLabel, c.gain))
assert(c.slotLabel:find("Ring A") and near(c.gain, 4.2), "ersetzt Ring A mit +4,2")
for _, a in ipairs(c.alts) do assert((a.replace == true) == (a.slot == 11), "Markierung am ersetzten Ring") end
assert(not shown[7104], "Ring D ist kein Upgrade: sein Treffer läge über dem Ziel")

-- Schnittstelle: dieselben Zahlen wie der Reiter
local api = GoldFlipAPI.v1
local rc = api.GetUpgrade(link(7103))
assert(rc.usable and rc.own and rc.slot:find("Ring A") and near(rc.gain, 4.2), "GetUpgrade wie der Reiter: Ring C")
local rd = api.GetUpgrade(link(7104))
print(string.format("GetUpgrade Ring D: ersetzt %s, Gewinn %+.1f", rd.slot, rd.gain))
assert(rd.gain <= 0 and rd.caps and rd.caps[1].stat == "hit" and rd.caps[1].target == 8, "Ring D: kein Upgrade, Obergrenze genannt")
assert(api.GetUpgrade(link(7105)).usable == false, "Stufe 62: nicht tragbar")
-- Beidhändig: Haupthand mit +2 % Treffer (über dem Ziel), Nebenhand ohne. Eine neue Einhandwaffe ersetzt
-- die Hand mit dem größten tatsächlichen Gewinn, also die Haupthand (vorher: die linear schwächere Nebenhand).
DB[7201] = { "Schwert A (Treffer)", { ITEM_MOD_HIT_RATING_SHORT = 2, ITEM_MOD_STRENGTH_SHORT = 2 } }
DB[7202] = { "Schwert B (Stärke)", { ITEM_MOD_STRENGTH_SHORT = 10 } }
DB[7203] = { "Schwert C (Stärke)", { ITEM_MOD_STRENGTH_SHORT = 9 } }
local instant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(v)
  local id = type(v) == "number" and v or tonumber(string.match(v, "item:(%d+)"))
  if id and id >= 7200 then return id, "", "", "INVTYPE_WEAPON", 0, 2, 7 end
  return instant(v)
end
function GetInventoryItemLink(_, slot)
  if slot == 16 then return link(7201) elseif slot == 17 then return link(7202) end
end
local core = ns.Market.core
local wctx = core.UpgradeContext()
local wstats = core.StatsOfLink(link(7203))
local cmp = ns.Market.CompareEquipped(wctx, wstats, "INVTYPE_WEAPON", 7203, core.Score(wstats, wctx.w, "INVTYPE_WEAPON"))
print(string.format("Schwert C: ersetzt %s, Gewinn %+.1f", cmp.label, cmp.gain))
assert(cmp.label == "Haupthand" and cmp.hand == nil and cmp.gain > 0, "ersetzt die Haupthand mit dem verschwendeten Treffer")
GetInventoryItemLink = function(_, slot)
  if slot == 11 then return link(7101) elseif slot == 12 then return link(7102) end
end

-- fremde Klasse im Reiter: kein Vergleich mit deiner Ausrüstung
d.upgrade.class, d.upgrade.spec = "MAGE", "FIRE"
local rm = api.GetUpgrade(link(7103))
assert(rm and rm.own == false and rm.gain == nil and rm.equipped == nil, "andere Klasse: nur die Wertung")
print("ALLE TESTS ZUR PLATZWAHL OK")
