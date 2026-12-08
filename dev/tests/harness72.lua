-- Ab 1.35.3: Der neueste Scan liefert den niedrigsten Preis und die Menge im AH, auch ein übernommener Gildenscan,
-- wenn er neuer ist als der eigene letzte Scan. Ein neuerer eigener Scan gilt wieder vor ihm.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
function IsShiftKeyDown() return false end
C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 1, 7, 5 end
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  if id == 100 then return "Leinenstoff", "[l]", 1, 5, 1, "", "", 20, "", 1, 13 end
  if id == 101 then return "Wollstoff", "[w]", 1, 5, 1, "", "", 20, "", 1, 20 end
  return oldInfo(id)
end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local M = ns.Market
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
local F = GoldFlipFrame
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
local function scan(rows)
  local page = {}
  for _, r in ipairs(rows) do
    page[#page + 1] = { itemKey = { itemID = r[1], itemLevel = 5, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = r[2],
                        totalQuantity = r[3] }
  end
  AH.pages = { page }
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
local function guild(t, rows, from)
  local list = {}
  for _, r in ipairs(rows) do list[#list + 1] = { id = r[1], l = 5, s = 0, p = r[2], q = r[3] } end
  return M.GuildImport({ from = from or "Deralas Flinkfuss", id = t, t = t, n = #list }, M.GuildEncode(list))
end
local L100, L101 = "100:5:0:0", "101:5:0:0"
local LINK = "|cffffffff|Hitem:100::::::::60:::::|h[Leinenstoff]|h|r"

-- eigener Scan: Leinen 100 (400 Stück), Wolle 300
scan({ { 100, 100, 400 }, { 101, 300, 50 } })
local own = d.lastScanAt
local m = M.Index().byKey[L100]
assert(m.live and m.price == 100 and m.qty == 400, "eigener Scan")

-- 1) Gildenscan 20 Minuten später: Leinen 90 (350 Stück); Wolle fehlt (nicht mehr im AH)
CLOCK = CLOCK + 1200
guild(CLOCK - 60, { { 100, 90, 350 } })
m = M.Index().byKey[L100]
assert(m.live and m.price == 90 and m.qty == 350 and m.t == CLOCK - 60, "neuester Scan: der Gildenscan")
local w = M.Index().byKey[L101]
assert(not (w and w.live), "im neuesten Scan nicht dabei: kein aktuelles Angebot")
-- Tooltip: Preis und Alter aus dem Gildenscan
local lines = {}
for _, l in ipairs(M.Tooltip.Lines(LINK, 1, false)) do lines[l[1]] = l[2] end
assert(lines["AH niedrigstes"]:find("90c") and lines["AH niedrigstes"]:find("gerade eben"), "Tooltip: " .. lines["AH niedrigstes"])
assert(lines["Im AH"] == "350 Stück", "Menge aus dem Gildenscan")
CLOCK = CLOCK + 600
lines = {}
for _, l in ipairs(M.Tooltip.Lines(LINK, 1, false)) do lines[l[1]] = l[2] end
assert(lines["AH niedrigstes"]:find("vor 11 Min."), "Alter des Gildenscans: " .. lines["AH niedrigstes"])

-- 2) älterer Gildenscan (vor dem eigenen): ändert den aktuellen Stand nicht
guild(own - 300, { { 100, 50, 999 } }, "Mara Alt")
m = M.Index().byKey[L100]
assert(m.price == 90 and m.qty == 350, "älterer Scan zählt nicht als aktuell")

-- 3) ein noch neuerer Gildenscan ersetzt den vorigen
guild(CLOCK - 30, { { 100, 95, 300 }, { 101, 280, 40 } }, "Kai Neu")
m = M.Index().byKey[L100]
assert(m.price == 95 and M.Index().byKey[L101].price == 280 and M.Index().byKey[L101].live, "neuester Gildenscan")

-- 4) eigener Scan danach: gilt wieder
CLOCK = CLOCK + 300
scan({ { 100, 120, 410 }, { 101, 310, 45 } })
m = M.Index().byKey[L100]
assert(m.price == 120 and m.qty == 410 and not m.t, "eigener Scan ist wieder der neueste")
-- ein Gildenscan, der älter ist als der eigene, ändert daran nichts
guild(CLOCK - 200, { { 100, 70, 1 } }, "Uwe Spät")
assert(M.Index().byKey[L100].price == 120, "älter als der eigene: nicht aktuell")

-- 5) Tagespreise aus einem Gildenscan erscheinen sofort (nicht erst nach dem nächsten eigenen Scan)
local idx = M.Index()
guild(CLOCK - 100, { { 555, 4242, 3 } }, "Ole Alt")
assert(M.Index() ~= idx and M.Index().byKey["555:5:0:0"] and M.Index().byKey["555:5:0:0"].price == 4242,
  "Preisübersicht nach der Übernahme neu")
print("ALLE TESTS ZUM NEUESTEN SCAN OK")
