local SP = arg[2]
dofile(SP .. "/stubs.lua")
local player = { class = "PALADIN", level = 54, spec = 2, dual = false, equip = {}, def = 300 }
function UnitClass() return "Paladin", player.class, 2 end
function UnitLevel() return player.level end
function GetSpecialization() return player.spec end
function CanDualWield() return player.dual end
function UnitDefense() return player.def, 0 end
function IsShiftKeyDown() return false end
Enum.ItemClass = { Weapon = 2, Armor = 4 }
local S = function(t) return t end
-- id -> {name, quality, sell, minLevel, equipLoc, classID, subclassID, stats}
local DB = {
  -- getragen
  [801] = {"Alter Streitkolben", 2, 2000, 45, "INVTYPE_WEAPON", 2, 4, {ITEM_MOD_DAMAGE_PER_SECOND_SHORT=30, ITEM_MOD_STAMINA_SHORT=5}},
  [802] = {"Alter Schild", 2, 1500, 45, "INVTYPE_SHIELD", 4, 6, {ITEM_MOD_STAMINA_SHORT=10, RESISTANCE0_NAME=1500}},
  [803] = {"Ring der Ausdauer", 2, 800, 45, "INVTYPE_FINGER", 4, 0, {ITEM_MOD_STAMINA_SHORT=20}},
  [804] = {"Schwacher Ring", 2, 800, 45, "INVTYPE_FINGER", 4, 0, {ITEM_MOD_STAMINA_SHORT=4}},
  [805] = {"Gutes Abzeichen", 2, 800, 45, "INVTYPE_TRINKET", 4, 0, {ITEM_MOD_STAMINA_SHORT=15}},
  [806] = {"Benutzen-Schmuck", 2, 800, 45, "INVTYPE_TRINKET", 4, 0, {}},
  -- im AH
  [1101] = {"Große Zweihandaxt", 3, 4000, 50, "INVTYPE_2HWEAPON", 2, 1, {ITEM_MOD_DAMAGE_PER_SECOND_SHORT=80, ITEM_MOD_STRENGTH_SHORT=30, ITEM_MOD_STAMINA_SHORT=30}},
  [1102] = {"Neuer Streitkolben", 2, 2500, 50, "INVTYPE_WEAPON", 2, 4, {ITEM_MOD_DAMAGE_PER_SECOND_SHORT=40, ITEM_MOD_STAMINA_SHORT=8}},
  [1103] = {"Neuer Schild", 2, 1800, 50, "INVTYPE_SHIELD", 4, 6, {ITEM_MOD_STAMINA_SHORT=20, RESISTANCE0_NAME=1800}},
  [1104] = {"Kugel der Weisheit", 2, 1000, 50, "INVTYPE_HOLDABLE", 4, 0, {ITEM_MOD_INTELLECT_SHORT=40, ITEM_MOD_STAMINA_SHORT=30}},
  [1105] = {"Mittlerer Ring", 2, 900, 50, "INVTYPE_FINGER", 4, 0, {ITEM_MOD_STAMINA_SHORT=10}},
  [1106] = {"Starker Ring", 2, 900, 50, "INVTYPE_FINGER", 4, 0, {ITEM_MOD_STAMINA_SHORT=30}},
  [1107] = {"Neues Abzeichen", 2, 900, 50, "INVTYPE_TRINKET", 4, 0, {ITEM_MOD_STAMINA_SHORT=8}},
  [1108] = {"Verteidigerhelm", 2, 1000, 50, "INVTYPE_HEAD", 4, 4, {ITEM_MOD_DEFENSE_SKILL_RATING_SHORT=20}},
  [1109] = {"Dolch", 2, 1000, 50, "INVTYPE_WEAPON", 2, 15, {ITEM_MOD_DAMAGE_PER_SECOND_SHORT=50}},
  [803+1000] = {"Ring der Ausdauer", 2, 800, 45, "INVTYPE_FINGER", 4, 0, {ITEM_MOD_STAMINA_SHORT=20}},
}
local ALIAS = { [1803] = 803 } -- gleiches Item wie getragen (andere Auktions-ID im Test nicht möglich -> eigene Prüfung unten)
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  local x = DB[id]; if not x then return oldInfo(id) end
  return x[1], "|cff1eff00|Hitem:"..id.."|h["..x[1].."]|h|r", x[2], 50, x[4], "", "", 1, x[5], 0, x[3]
end
C_Item.GetItemInfoInstant = function(v)
  local id = type(v) == "number" and v or tonumber(string.match(v, "item:(%d+)"))
  local x = DB[id]; if not x then return nil end
  return id, "", "", x[5], 0, x[6], x[7]
end
C_Item.GetItemStats = function(link)
  local id = tonumber(string.match(link, "item:(%d+)"))
  local x = DB[id]; if not x then return nil end
  local c = {} for k, v in pairs(x[8]) do c[k] = v end
  return c
end
C_Item.GetItemSpell = function(link)
  local id = tonumber(string.match(link, "item:(%d+)"))
  if id == 806 then return "Wut", 1234 end
  return nil
end
function GetInventoryItemLink(_, slot)
  local id = player.equip[slot]
  if not id then return nil end
  return "|cff1eff00|Hitem:"..id.."::::::::54|h["..DB[id][1].."]|h|r"
end
player.equip = { [16] = 801, [17] = 802, [11] = 803, [12] = 804, [13] = 805, [14] = 806 }
local function setUpgradeAH(prices)
  AH.pages = { {} }
  local ids = {} for id in pairs(prices) do ids[#ids+1] = id end table.sort(ids)
  for _, id in ipairs(ids) do
    table.insert(AH.pages[1], { itemKey = { itemID = id, itemLevel = 50, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = prices[id], totalQuantity = 1 })
  end
end

local ns = {}
assert(loadfile(arg[1] .. "/Theme.lua"))("GoldFlip", ns)
assert(loadfile(arg[1] .. "/Specs.lua"))("GoldFlip", ns)
assert(loadfile(arg[1] .. "/Ledger.lua"))("GoldFlip", ns)
mainChunk(arg[1])("GoldFlip", ns)
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
assert(d.upgrade.class == "PALADIN" and d.upgrade.spec == "PROT", "Spec: " .. tostring(d.upgrade.spec))
assert(d.settings.buildWeapons == true, "Build-Filter standardmäßig an")
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local T = tabs(); T[4].scripts.OnClick(T[4])
local all = {}
for id in pairs(DB) do if id > 1100 and id < 1200 then all[id] = DB[id][3] end end
setUpgradeAH(all)
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
local function ids() local o = {} for _, x in ipairs(visible()) do o[x.itemID] = x end return o end
local I = ids()
for id, x in pairs(I) do print("  ", id, x.slotLabel, string.format("%.1f -> %.1f", x.equipped or -1, x.score), x.unsure and "unsicher" or "") end

-- Schutz-Paladin: Einhand + Schild
assert(not I[1101], "keine Zweihandwaffe für Schutz-Paladin")
assert(I[1102] and I[1102].slotLabel == "Haupthand", "Einhand-Streitkolben gegen Haupthand")
assert(I[1103] and I[1103].slotLabel == "Nebenhand", "Schild gegen Schild")
assert(not I[1104], "kein Nebenhand-Gegenstand (nur Schild)")
assert(not I[1109], "kein Dolch im Paladin-Build")
-- Ringe: gegen den schwächeren, beide Plätze im Ergebnis
assert(I[1105] and I[1105].alts and #I[1105].alts == 2, "Ring hat Vergleich mit beiden Plätzen")
assert(I[1105].slotLabel == "Ring 2: Schwacher Ring", "ersetzt den schwächeren: " .. tostring(I[1105].slotLabel))
assert(not I[1105].beatsAll and I[1106].beatsAll, "besser als beide nur beim starken Ring")
-- Schmuck: schwächerer hat Benutzen-Effekt -> unsicher
assert(I[1107] and I[1107].unsure and I[1107].slotLabel:find("Benutzen%-Schmuck"), "Effekt-Schmuck: unsicher")
local effectAlt; for _, a in ipairs(I[1107].alts) do if a.effect then effectAlt = a end end
assert(effectAlt and effectAlt.slot == 14 and effectAlt.replace)
-- Zeile zeigt Fragezeichen
local row; for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r, "deal")) == "table" and r.deal.itemID == 1107 then row = r end end
assert(row and row.value.text:find("%?"), "Fragezeichen bei unsicherem Tausch: " .. tostring(row and row.value.text))
-- Tooltip ohne Fehler
for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r, "deal")) == "table" then r.scripts.OnEnter(r) end end

-- Verteidigung über 440: zählt kaum noch (Ziel gegen Bosse; unter Stufe 60 wäre automatisch "gleichstufig")
local fkey = (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
d.fights = { [fkey] = { n = 20, c = { [3] = 20 } } } -- nur Kämpfe gegen Bosse (+3): auf Stufe 54 liegt das Ziel bei 410 (auf 60: 440)
local helmBefore = I[1108].score
player.def = 415
fire("PLAYER_EQUIPMENT_CHANGED"); run(2)
I = ids()
print("Helm über 440:", I[1108] and I[1108].score, helmBefore)
assert(I[1108] and math.abs(I[1108].score - helmBefore * 0.72 / 1.02) < 0.01, "über dem Ziel zählt Verteidigung weniger (Guide: 'Defense after 440')")
assert(I[1108].capNotes and I[1108].capNotes[1].cur == 415 and I[1108].capNotes[1].useful == 0)
-- knapp unter dem Ziel: nur der fehlende Rest zählt
player.def = 400
fire("PLAYER_EQUIPMENT_CHANGED"); run(2)
I = ids()
local n = I[1108].capNotes[1]
print("Helm bei 430 Verteidigung:", n.cand, "->", n.useful, string.format("%.1f", I[1108].score))
assert(n.useful == 10 and math.abs(I[1108].score - (10 * 1.02 + 10 * 0.72)) < 0.01, "10 voll, 10 nach dem Ziel")
d.fights = nil
-- Profile: Offensiv nimmt die Offensiv-Liste (Zaubermacht vorn), Defensiv die Defensiv-Liste
local function profScore(p) d.upgrade.profile = p; fire("PLAYER_EQUIPMENT_CHANGED"); run(2); return ids() end
local off = profScore("OFF"); local def = profScore("DEF"); profScore("BAL")
print("Kugel/Helm OFF vs DEF:", off[1108] and off[1108].score, def[1108] and def[1108].score)
assert(def[1108].score > off[1108].score, "Verteidigung zählt defensiv mehr")
for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r, "deal")) == "table" then r.scripts.OnEnter(r) end end
player.def = 300
fire("PLAYER_EQUIPMENT_CHANGED"); run(2)

-- Build-Filter aus: Zweihand, Kugel und Dolch-frei (Paladin kann keine Dolche), Zweihand gegen Einhand+Schild
GoldFlipFrame.gearBtn.scripts.OnClick(GoldFlipFrame.gearBtn)
local found = false
for _, f in ipairs(allFrames) do local t = rawget(f, "text"); if type(t) == "string" and t:find("Nur Waffen laut Build") then found = true end end
for _, f in ipairs(allFrames) do for _, k in ipairs({"label","title","txt"}) do local o = rawget(f, k); if type(o) == "table" and type(rawget(o,"text")) == "string" and o.text:find("Nur Waffen laut Build") then found = true end end end
assert(found, "Schalter in den Einstellungen")
d.settings.buildWeapons = false
fire("PLAYER_EQUIPMENT_CHANGED"); run(2)
I = ids()
assert(I[1101] and I[1101].slotLabel == "Haupt- + Nebenhand", "ohne Build: Zweihand gegen Haupt+Neben")
assert(not I[1104], "Kugel bleibt schlechter als der Schild")
assert(not I[1109], "Paladin kann keine Dolche")
d.settings.buildWeapons = true

-- Gleicher Ring wie getragen: nur dieser Platz
player.equip[12] = 1106
fire("PLAYER_EQUIPMENT_CHANGED"); run(2)
I = ids()
assert(not I[1106], "getragener Ring ist kein Upgrade mehr")

-- Andere Specs: Waffenregeln
for _, cls in ipairs(ns.CLASS_ORDER) do for _, sp in ipairs(ns.CLASSES[cls].specs) do
  assert(sp.gear, "Build-Waffen fehlen: " .. cls .. " " .. sp.id)
  for _, list in ipairs({ sp.gear.one or {}, sp.gear.two or {}, sp.gear.ranged or {} }) do
    for _, sub in ipairs(list) do
      local ok = false for _, w in ipairs(ns.CLASSES[cls].weapons) do if w == sub then ok = true end end
      assert(ok, "Build-Waffe nicht tragbar: " .. cls .. " " .. sp.id .. " " .. sub)
    end
  end
end end
local function spec(c, id) for _, s in ipairs(ns.CLASSES[c].specs) do if s.id == id then return s end end end
assert(ns.SpecAllows(spec("PALADIN", "RET"), "INVTYPE_2HWEAPON", 2, 1) == true)
assert(ns.SpecAllows(spec("PALADIN", "RET"), "INVTYPE_WEAPON", 2, 4) == false)
assert(ns.SpecAllows(spec("ROGUE", "ASSA"), "INVTYPE_WEAPON", 2, 7) == false)
assert(ns.SpecAllows(spec("ROGUE", "ASSA"), "INVTYPE_WEAPONOFFHAND", 2, 15) == true)
assert(ns.SpecAllows(spec("MAGE", "FIRE"), "INVTYPE_HOLDABLE", 4, 0) == true)
assert(ns.SpecAllows(spec("MAGE", "FIRE"), "INVTYPE_RANGEDRIGHT", 2, 19) == true)
assert(ns.SpecAllows(spec("SHAMAN", "ELE"), "INVTYPE_SHIELD", 4, 6) == true)
assert(ns.SpecAllows(spec("SHAMAN", "ENH"), "INVTYPE_SHIELD", 4, 6) == false)
assert(ns.SpecAllows(spec("HUNTER", "BM"), "INVTYPE_THROWN", 2, 16) == false)
assert(ns.SpecAllows(spec("PALADIN", "PROT"), "INVTYPE_HEAD", 4, 4) == nil)
assert(spec("HUNTER", "BM").w.dps == 0, "Jäger: Nahkampfwaffe nur Werte-Träger")
-- Top-Deals
d.settings.buildWeapons = true
player.equip[12] = 804
fire("PLAYER_EQUIPMENT_CHANGED"); run(2)
I = ids()
local tops = {} for id, x in pairs(I) do if x.top then tops[#tops + 1] = id end print("  top?", id, x.pct and math.floor(x.pct), x.charPct and string.format("%.1f", x.charPct), x.ratio, x.top) end
assert(#tops > 0, "Top-Deals markiert")
assert(not I[1107].top, "unsicherer Schmuck ist kein Top-Deal")
local trow; for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r, "deal")) == "table" and r.deal.top then trow = r end end
assert(trow and trow.name.text:find("TOP%-DEAL") and trow.topGlow.shown, "golden markiert")
trow.scripts.OnEnter(trow)
assert(GoldFlipFrame.summary.text:find("Top%-Deal"), GoldFlipFrame.summary.text)
-- Top-Deals oben, auch bei Sortierung nach Preis
local function shownList() local o = {} for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o + 1] = r.deal end end return o end
GoldFlipFrame.hPrice.scripts.OnClick(GoldFlipFrame.hPrice); run(1) -- nach Preis sortieren
local L1 = shownList()
print("Reihenfolge:", (function() local t = {} for _, x in ipairs(L1) do t[#t + 1] = x.itemID .. (x.top and "*" or "") .. "=" .. x.price end return table.concat(t, " ") end)())
local seenRest = false
for _, x in ipairs(L1) do if not x.top then seenRest = true else assert(not seenRest, "Top-Deals stehen oben") end end
-- Nur-Top-Knopf
GoldFlipFrame.upCtl.topOnly.scripts.OnClick(GoldFlipFrame.upCtl.topOnly); run(1)
local L2 = shownList()
assert(#L2 == #tops, "nur Top-Deals: " .. #L2 .. " von " .. #tops)
for _, x in ipairs(L2) do assert(x.top) end
assert(GoldFlipFrame.upCtl.topOnly.text:find("Nur Top%-Deals"), tostring(GoldFlipFrame.upCtl.topOnly.text))
GoldFlipFrame.upCtl.topOnly.scripts.OnClick(GoldFlipFrame.upCtl.topOnly); run(1)
assert(#shownList() > #tops, "wieder alle")
d.settings.topDeals = false
fire("PLAYER_EQUIPMENT_CHANGED"); run(2)
for _, x in pairs(ids()) do assert(not x.top, "abschaltbar") end
d.settings.topDeals = true
-- Verzauberung des getragenen Schilds geht beim Tausch verloren
ENCHANTED_TOOLTIP_LINE = "Verzaubert: %s"
ITEM_MOD_STAMINA_SHORT = "Ausdauer"
RESISTANCE0_NAME = "Rüstung"
local before = ids()[1103].equipped
local oldLink = GetInventoryItemLink
GetInventoryItemLink = function(u, slot)
  if slot == 17 then return "|cff1eff00|Hitem:802:1234::::::::54|h[Alter Schild]|h|r" end
  return oldLink(u, slot)
end
C_TooltipInfo = C_TooltipInfo or {}
C_TooltipInfo.GetHyperlink = function(link)
  if string.find(link, "item:802:1234", 1, true) then
    return { lines = { { leftText = "Alter Schild" }, { leftText = "|cff00ff00Verzaubert: Ausdauer +4 und Rüstung +32|r" } } }
  end
  return { lines = {} }
end
fire("PLAYER_EQUIPMENT_CHANGED"); run(2)
local sh = ids()[1103]
print("Schild getragen vorher/nachher:", before, sh.equipped)
assert(math.abs(sh.equipped - before - (4 * 1.0 + 32 * 0.08)) < 0.01, "Verzauberung eingerechnet")
assert(sh.lostEnchant and sh.lostEnchant[1].counted and sh.lostEnchant[1].text:find("Ausdauer %+4"), "Hinweis Verzauberung")
for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r, "deal")) == "table" then r.scripts.OnEnter(r) end end
GetInventoryItemLink = oldLink
-- Itemdaten der getragenen Teile direkt nach dem Login noch nicht geladen: nicht als "ohne Werte" merken
local realStats = C_Item.GetItemStats
local loaded = false
C_Item.GetItemStats = function(link)
  if not loaded and string.find(link, "item:803:", 1, true) then return nil end
  return realStats(link)
end
fire("PLAYER_EQUIPMENT_CHANGED"); run(1)
I = ids()
assert(not I[1105] or I[1105].equipped ~= 0 or not I[1105].alts, "kein falscher Nullwert")
loaded = true
run(6)
I = ids()
local r1; for _, a in ipairs(I[1106].alts) do if a.slot == 11 then r1 = a end end
print("Ring 1 nach dem Nachladen:", r1 and r1.score)
assert(r1 and r1.score > 0, "nach dem Nachladen richtig bewertet")
C_Item.GetItemStats = realStats
-- Prozent-Boni als Wertung (14 Krit-Wertung = 1 %)
local rs = C_Item.GetItemStats
C_Item.GetItemStats = function(link)
  local r = rs(link)
  if r and string.find(link, "item:1108", 1, true) then r.ITEM_MOD_CRIT_RATING_SHORT = 14; r.ITEM_MOD_BLOCK_RATING_SHORT = 2 end
  return r
end
fire("PLAYER_EQUIPMENT_CHANGED"); run(2)
local hp = {} for _, p in ipairs(ids()[1108].parts) do hp[p.id] = p.value end
print("Helm: Krit", hp.crit, "Block", hp.block)
assert(math.abs((hp.crit or 0) - 1) < 0.001, "14 Krit-Wertung = 1 %")
assert(hp.block == 2, "kleine Werte bleiben Prozent")
C_Item.GetItemStats = rs
assert(not ns.Market.WriteExport(), "Export ist standardmäßig aus")
GoldFlipDB.settings.apiExport = true -- wer den REST-Server nutzt, schaltet ihn ein
assert(ns.Market.WriteExport(), "Export")
local r = GoldFlipExport.realms[GoldFlipExport.lastRealm]
assert(#r.deals.upgrades > 0 and r.deals.upgrades[1].statParts, "Upgrades im Export")
assert(#r.character.equipped > 0, "Ausrüstung im Export")
dofile(SP .. "/ser.lua")(GoldFlipExport, SP .. "/api_fixture2/GoldFlip.lua")
print("ALLE BUILD-/DOPPELSLOT-TESTS OK")
