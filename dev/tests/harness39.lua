-- Wie im Spiel: Suffix-Nummer positiv (14303), GetItemStats/Tooltip zum ItemKey ohne Zufallswerte
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 55 end
function GetSpecialization() return 3 end
function CanDualWield() return false end
function UnitDefense() return 280, 0 end
function IsShiftKeyDown() return false end
function GetInventoryItemLink() return nil end
Enum.ItemClass = { Weapon = 2, Armor = 4 }
local DB = { [2001] = {"Schneidenaxt", 2, 51740, 50, "INVTYPE_2HWEAPON", 2, 1} }
local NAMES = { [14303] = "Schneidenaxt des Tigers", [14338] = "Schneidenaxt des Adlers", [14400] = "Schneidenaxt des Ritters" }
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  if type(id) ~= "number" then return nil end
  local x = DB[id]; if not x then return oldInfo(id) end
  return x[1], "|cff1eff00|Hitem:"..id.."|h["..x[1].."]|h|r", x[2], 59, x[4], "", "", 1, x[5], 0, x[3]
end
C_Item.GetItemInfoInstant = function(v)
  local id = type(v) == "number" and v or tonumber(string.match(v, "item:(%d+)"))
  local x = DB[id]; if not x then return nil end
  return id, "", "", x[5], 0, x[6], x[7]
end
-- nur ein vollständiger Link mit Eindeutigkeitsfeldern liefert die Zufallswerte
C_Item.GetItemStats = function(link)
  local s = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 45.8 }
  if string.find(link, "item:2001:0:0:0:0:0:14338:12345", 1, true) then
    s.ITEM_MOD_STAMINA_SHORT, s.ITEM_MOD_INTELLECT_SHORT = 15, 14
  end
  return s
end
C_AuctionHouse.GetItemKeyInfo = function(ik) return { itemName = NAMES[ik.itemSuffix] or "Schneidenaxt" } end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
d.upgrade.spec = "RET"
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local T = tabs(); T[4].scripts.OnClick(T[4])
AH.pages = { {} }
for _, sfx in ipairs({ 14303, 14338, 14400 }) do
  table.insert(AH.pages[1], { itemKey = { itemID = 2001, itemLevel = 59, itemSuffix = sfx, battlePetSpeciesID = 0 }, minPrice = 55000, totalQuantity = 1 })
end
local function scan() GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
  local by = {} for _, x in ipairs(visible()) do by[x.suffix] = x end return by end
local by = scan()
for s, x in pairs(by) do print(s, x.score, x.approx and "geschätzt" or "echt") end
print("Anzahl", #visible()); for _, l in ipairs(chat) do print(l) end
assert(by[14303].approx and by[14303].score > by[14400].score, "Tiger aus dem Namen geschätzt (Stärke+Bew.)")
assert(by[14338].approx and by[14338].score ~= by[14303].score, "Adler anders geschätzt")
assert(by[14400].approx, "Ritter: unbekannt, nur Grundwerte")
-- Blizzard-Auktionsfenster zeigt die Adler-Axt: echter Link wird gelernt
GetNumAuctionItems = function() return 1 end
GetAuctionItemLink = function() return "|cff1eff00|Hitem:2001:0:0:0:0:0:14338:12345:55|h[Schneidenaxt des Adlers]|h|r" end
fire("AUCTION_ITEM_LIST_UPDATE"); run(2)
assert(d.suffixLinks["schneidenaxt des adlers"], "Link gemerkt")
by = {} for _, x in ipairs(visible()) do by[x.suffix] = x end
print("Adler nach Link:", by[14338].score, by[14338].approx and "geschätzt" or "echt")
assert(not by[14338].approx, "Adler jetzt mit echten Werten")
local sta; for _, p in ipairs(by[14338].parts) do if p.id == "sta" then sta = p.value end end
assert(sta == 15, "echte Ausdauer 15")
for _, r in ipairs(GoldFlipFrame.rows) do if r.shown and type(rawget(r, "deal")) == "table" then r.scripts.OnEnter(r) end end
-- modernes Auktionsfenster: Suchergebnis zur Tiger-Axt liefert den Link
local tigerLink = "|cff1eff00|Hitem:2001:0:0:0:0:0:14303:12345:55|h[Schneidenaxt des Tigers]|h|r"
local oldStats = C_Item.GetItemStats
C_Item.GetItemStats = function(link)
  if string.find(link, "14303:12345", 1, true) then return { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 45.8, ITEM_MOD_STRENGTH_SHORT = 11, ITEM_MOD_AGILITY_SHORT = 12 } end
  return oldStats(link)
end
C_AuctionHouse.GetNumItemSearchResults = function() return 1 end
C_AuctionHouse.GetItemSearchResultInfo = function() return { itemLink = tigerLink } end
fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 2001, itemLevel = 59, itemSuffix = 14303, battlePetSpeciesID = 0 }); run(2)
by = {} for _, x in ipairs(visible()) do by[x.suffix] = x end
print("Tiger nach Suche:", by[14303].score, by[14303].approx and "geschätzt" or "echt")
assert(not by[14303].approx, "Tiger echt nach Auktionssuche")
-- Hintergrund-Abfrage: Ritter-Axt (geschätzt) wird automatisch gesucht, Link kommt zurück
local queried = {}
local ritterLink = "|cff1eff00|Hitem:2001:0:0:0:0:0:14400:999:55|h[Schneidenaxt des Ritters]|h|r"
local st2 = C_Item.GetItemStats
C_Item.GetItemStats = function(link)
  if string.find(link, "14400:999", 1, true) then return { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 45.8, ITEM_MOD_STAMINA_SHORT = 20 } end
  return st2(link)
end
C_AuctionHouse.SendSearchQuery = function(ik)
  queried[#queried + 1] = ik.itemSuffix
  C_Timer.After(0.3, function()
    C_AuctionHouse.GetItemSearchResultInfo = function() return { itemLink = (ik.itemSuffix == 14400) and ritterLink or tigerLink } end
    fire("ITEM_SEARCH_RESULTS_UPDATED", ik)
  end)
end
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(1.6)
print("Fußzeile während der Abfrage:", GoldFlipFrame.status2.text)
assert(GoldFlipFrame.status2.text:find("Zufallswerte prüfen: %d von %d"), "Fortschritt sichtbar")
run(15)
print("Fußzeile danach:", GoldFlipFrame.status2.text)
assert(GoldFlipFrame.status2.text:find("Zufallswerte alle echt"), "fertig: alle echt")
by = {} for _, x in ipairs(visible()) do by[x.suffix] = x end
print("abgefragt:", table.concat(queried, ","), "Ritter:", by[14400] and by[14400].score, by[14400] and by[14400].approx)
assert(#queried >= 1 and by[14400] and not by[14400].approx, "Ritter-Axt per Hintergrund-Abfrage echt")
print("ALLE SUFFIX-LINK-TESTS OK")
