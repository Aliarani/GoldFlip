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
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = id, itemLevel = 40, itemSuffix = (id == 1010) and 5 or 0, battlePetSpeciesID = 0 }, minPrice = prices[id], totalQuantity = 1 })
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

-- Scan eigener Charakter
setUpgradeAH({ [1001]=1200, [1002]=900, [1003]=900, [1004]=500, [1005]=4000, [1006]=1500,
               [1007]=1000, [1008]=1000, [1009]=3500, [1010]=1300, [1011]=1500, [1013]=1000 })
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
local q = AH.lastQuery
assert(q.minLevel == 30 and q.maxLevel == 40, "Stufenbereich in Query")
assert(#q.itemClassFilters == 2 and q.itemClassFilters[1].classID == 4)
local hasUsable = false for _, x in ipairs(q.filters) do if x == 2 then hasUsable = true end end
assert(hasUsable, "UsableOnly für eigenen Char")
print(chat[#chat])
local v = visible()
local ids = {} for _, x in ipairs(v) do ids[x.itemID] = x end
for _, x in ipairs(v) do print("  ", x.itemID, string.format("score=%.1f eq=%s pct=%s ratio=%.2f approx=%s", x.score, tostring(x.equipped), tostring(x.pct and math.floor(x.pct)), x.ratio, tostring(x.approx))) end
assert(ids[1001], "Plattenhelm ist Upgrade")
assert(not ids[1002] and not ids[1003], "Stoff/Leder für Krieger 40 ausgeschlossen")
assert(ids[1004] and ids[1004].pct == nil, "Ring in leeren Slot")
-- Furor laut Build: zwei Einhandwaffen -> keine Zweihandaxt, Streitkolben gegen halbe Zweihand
assert(not ids[1005], "Furor-Build: keine Zweihandaxt")
assert(ids[1006] and ids[1006].slotLabel == "Anteil der Zweihandwaffe" and math.abs(ids[1006].equipped - 95) < 0.01,
  "Einhand gegen Hälfte der Zweihand: " .. tostring(ids[1006] and ids[1006].equipped))
assert(not ids[1007], "Furor-Build: kein Schild")
-- Build-Filter aus: alles, was die Klasse tragen kann (altes Verhalten)
d.settings.buildWeapons = false
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
v = visible(); ids = {} for _, x in ipairs(v) do ids[x.itemID] = x end
assert(ids[1005], "ohne Build: bessere Zweihandaxt")
assert(not ids[1006], "ohne Build: Einhandwaffe schlechter als getragene Zweihand")
assert(not ids[1007], "ohne Build: Schild würde Zweihand ersetzen")
d.settings.buildWeapons = true
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
v = visible(); ids = {} for _, x in ipairs(v) do ids[x.itemID] = x end
assert(not ids[1008], "Kette ab 40 ausgeschlossen")
assert(not ids[1009], "zu teuer (3,5x)")
assert(ids[1010] and not ids[1010].approx and ids[1010].score > 0, "Zufallswerte per Suffix-Link")
assert(not ids[1013], "Stufe zu hoch")
-- 1011 wird nachgeladen
assert(not ids[1011]); run(10); v = visible(); ids = {} for _, x in ipairs(v) do ids[x.itemID] = x end
assert(not ids[1011], "Tankhelm ist für Furor/ausgewogen kein Upgrade")
local function shownRows() local o = {} for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r,"deal"))=="table" then o[#o+1] = r.deal end end return o end
local R = shownRows()
assert(R[1].itemID == 1004, "leerer Slot zuerst")
for i = 3, #R do assert((R[i-1].pct or 1e9) >= (R[i].pct or 1e9), "Sortierung nach Verbesserung") end
print("Reihenfolge:", R[1].itemID, R[2].itemID, R[3].itemID, R[4].itemID)
-- Profil defensiv: Tankhelm gewinnt deutlich
local P = up.profiles
P[3].scripts.OnClick(P[3]); run(1)
assert(d.upgrade.profile == "DEF" and P[3].active and not P[2].active)
v = visible(); ids = {} for _, x in ipairs(v) do ids[x.itemID] = x end
assert(ids[1011], "defensiv: nachgeladener Tankhelm ist jetzt ein Upgrade")
assert(ids[1011].pct > ids[1001].pct, "defensiv: Tankhelm vor Plattenhelm")
P[1].scripts.OnClick(P[1]); run(1)
v = visible(); ids = {} for _, x in ipairs(v) do ids[x.itemID] = x end
assert(not ids[1011] or ids[1011].score < ids[1001].score, "offensiv: Plattenhelm vor Tankhelm")
P[2].scripts.OnClick(P[2]); run(1)

-- Spec umschalten live (Schutz)
up.spec.next.scripts.OnClick(up.spec.next); run(1)
assert(d.upgrade.spec == "PROT" and up.spec.text.text:find("Schutz"))
v = visible(); ids = {} for _, x in ipairs(v) do ids[x.itemID] = x end
assert(#v > 0, "ohne neuen Scan neu bewertet")
-- Mindestverbesserung über Regler
GoldFlipFrame.gearBtn.scripts.OnClick(GoldFlipFrame.gearBtn)
local S = sliders()
local n = 0 for _ in pairs(S) do n = n + 1 end; assert(n == 14, "14 Regler")
S["Mindestens besser als getragen"]:SetActual(30); run(1)
for _, x in ipairs(visible()) do assert(x.pct == nil or x.pct >= 30) end
S["Mindestens besser als getragen"]:SetActual(3); run(1)

-- Tooltip + Shift-Klick-Dump
for _, f in ipairs(allFrames) do if type(rawget(f,"deal"))=="table" and f.shown then f.scripts.OnEnter(f) end end
local row; for _, f in ipairs(allFrames) do local dl = rawget(f,"deal"); if type(dl)=="table" and f.shown and dl.itemID == 1010 then row = f end end
shift = true; local c0 = #chat; row.scripts.OnClick(row, "LeftButton"); shift = false
local dumped = table.concat(chat, "\n", c0 + 1)
print(dumped)
assert(dumped:find("ITEM_MOD_FOO_SHORT") and dumped:find("nicht erkannt") and dumped:find("Stärke"), "Rohwerte-Dump")

-- Ausrüstung ändert sich -> neu bewerten
player.equip[1] = 1001; fire("PLAYER_EQUIPMENT_CHANGED"); run(2)
for _, x in ipairs(visible()) do assert(x.itemID ~= 1001, "getragenes Item ist kein Upgrade mehr") end

-- Andere Klasse: Magier
up.class.prev.scripts.OnClick(up.class.prev) -- Krieger -> (zyklisch) Druide
assert(d.upgrade.class == "DRUID")
for i = 1, 3 do up.class.next.scripts.OnClick(up.class.next) end -- Druide->Krieger->Paladin->Jäger
for i = 1, 4 do up.class.next.scripts.OnClick(up.class.next) end -- -> Schurke, Priester, Schamane, Magier
assert(d.upgrade.class == "MAGE", d.upgrade.class)
assert(#visible() == 0 and GoldFlipFrame.empty.text:find("Noch keine Daten"), "neuer Scan nötig")
assert(up.level.prev.enabled, "Stufe für andere Klasse einstellbar")
up.level.next.scripts.OnClick(up.level.next) -- 40 -> 45
assert(d.upgrade.level == 45)
up.level.prev.scripts.OnClick(up.level.prev) -- 45 -> 40
assert(d.upgrade.level == 40 and GoldFlipFrame.hValue.label.text == "WERTUNG" and not up.me.active)
setUpgradeAH({ [1001]=1200, [1002]=900, [1012]=3000, [1005]=4000 })
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
q = AH.lastQuery
for _, x in ipairs(q.filters) do assert(x ~= 2, "kein UsableOnly für fremde Klasse") end
v = visible(); ids = {} for _, x in ipairs(v) do ids[x.itemID] = x end
for _, x in ipairs(v) do print("  Magier:", x.itemID, string.format("%.1f", x.score)) end
assert(ids[1002] and ids[1012] and not ids[1001] and not ids[1005], "Magier: nur Stoff/Stab")
assert(GoldFlipFrame.rows[1].deal.itemID == 1012, "Stab mit Zaubermacht + Treffer zuerst")
assert(ids[1012].equipped == nil)
-- Treffer zählt beim Magier als Zaubertreffer
local hitPart = false for _, p in ipairs(ids[1012].parts) do if p.id == "hit" and p.score > 10 then hitPart = true end end
assert(hitPart, "allg. Treffer für Zauberwirker gewertet")
-- Spec-Durchlauf ohne Fehler, alle Klassen
for _, cls in ipairs(ns.CLASS_ORDER) do
  d.upgrade.class = cls
  for _, sp in ipairs(ns.CLASSES[cls].specs) do d.upgrade.spec = sp.id
    for _, pr in ipairs(ns.PROFILES) do d.upgrade.profile = pr.id; up.spec.next.scripts.OnClick(up.spec.next); up.spec.prev.scripts.OnClick(up.spec.prev); run(1) end
  end
end
-- Mein Charakter
up.me.scripts.OnClick(up.me)
assert(d.upgrade.class == "WARRIOR" and d.upgrade.spec == "FURY" and d.upgrade.level == 40)
-- Mausrad auf Klassenwahl
up.class.scripts.OnMouseWheel(up.class, -1); assert(d.upgrade.class == "PALADIN")
up.me.scripts.OnClick(up.me)

-- Andere Tabs unverändert
T[1].scripts.OnClick(T[1]); assert(not up.shown)

-- Alte 1.2-DB laden
GoldFlipDB = { settings = { minProfit = 1 }, history = {}, ignore = {} }
main("GoldFlip", ns); fire("ADDON_LOADED", "GoldFlip")
assert(GoldFlipDB.upgrade.class == "WARRIOR" and GoldFlipDB.settings.minUpgrade == 3)
-- Kaputte DB-Werte
GoldFlipDB = { upgrade = { class = "DEATHKNIGHT", spec = "XYZ" } }
main("GoldFlip", ns); fire("ADDON_LOADED", "GoldFlip")
assert(GoldFlipDB.upgrade.class == "WARRIOR" and GoldFlipDB.upgrade.spec == "FURY")
print("ALLE UPGRADE-TESTS OK")
