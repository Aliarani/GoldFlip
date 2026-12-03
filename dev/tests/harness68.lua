-- Preise im Item-Tooltip wie bei Auctionator (ab 1.35): niedrigstes Angebot mit Alter, Median mit Zahl der Scans,
-- Menge im AH, Abverkauf, Händlerpreis; mit Umschalt für den ganzen Stapel; nicht in GoldFlips eigenem Fenster.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local shift = false
function IsShiftKeyDown() return shift end
C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 1, 7, 5 end
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  if id == 100 then return "Leinenstoff", "[l]", 1, 5, 1, "", "", 20, "", 1, 13 end
  return oldInfo(id)
end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local M = ns.Market
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
local F = GoldFlipFrame
local TT = M.Tooltip
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
local function scan(price, qty)
  AH.pages = { { { itemKey = { itemID = 100, itemLevel = 5, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = price,
                   totalQuantity = qty } } }
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
scan(100, 400); CLOCK = CLOCK + 4 * 3600
scan(110, 380); CLOCK = CLOCK + 4 * 3600
scan(120, 340)
local LINK = "|cffffffff|Hitem:100::::::::60:::::|h[Leinenstoff]|h|r"
assert(TT.KeyOf(LINK) == "100:5:0:0", "Schlüssel wie im Scan: " .. tostring(TT.KeyOf(LINK)))

local function byLabel(lines) local o = {} for _, l in ipairs(lines) do o[l[1]] = l[2] end return o end
-- 1) einzelnes Item
local L1 = byLabel(TT.Lines(LINK, 20, false))
assert(L1["AH niedrigstes"] and L1["AH niedrigstes"]:find("1s") and L1["AH niedrigstes"]:find("20c"), "niedrigstes: " .. tostring(L1["AH niedrigstes"]))
assert(L1["AH niedrigstes"]:find("gerade eben"), "Alter des Scans")
assert(L1["AH Median"] and L1["AH Median"]:find("1s") and L1["AH Median"]:find("10c") and L1["AH Median"]:find("3 Scans"),
  "Median: " .. tostring(L1["AH Median"]))
assert(L1["Im AH"] == "340 Stück", "Menge: " .. tostring(L1["Im AH"]))
assert(L1["Händler"] and L1["Händler"]:find("13c"), "Händlerpreis")
-- Reihenfolge wie bei Auctionator: Auktionspreise oben, Händler unten
local raw = TT.Lines(LINK, 20, false)
assert(raw[1][1] == "AH niedrigstes" and raw[#raw][1] == "Händler", "Reihenfolge")

-- 2) mit Umschalt: ganzer Stapel
local L2 = byLabel(TT.Lines(LINK, 20, true))
assert(L2["AH niedrigstes x20"] and L2["AH niedrigstes x20"]:find("24s"), "Stapel: " .. tostring(L2["AH niedrigstes x20"]))
assert(L2["AH Median x20"] and L2["AH Median x20"]:find("22s"), "Median Stapel")
assert(L2["Händler x20"] and L2["Händler x20"]:find("2s") and L2["Händler x20"]:find("60c"), "Händler Stapel")
assert(not byLabel(TT.Lines(LINK, 1, true))["AH niedrigstes x1"], "Einzelstück: kein x1")

-- 3) älterer Preis (nicht aus diesem Scan): Alter aus dem Preisverlauf
CLOCK = CLOCK + 5 * 3600
local L3 = byLabel(TT.Lines(LINK, 1, false))
assert(L3["AH niedrigstes"]:find("vor 5 Std."), "Alter: " .. L3["AH niedrigstes"])

-- 4) Ausrüstung mit Zufallswert: Schlüssel mit Suffix aus dem Link
d.history["200:1:-14:0"] = { 5000, 5200, 5100 }
local GEAR = "|cff1eff00|Hitem:200:0:0:0:0:0:-14:0:60|h[Grünes Schwert des Tigers]|h|r"
assert(TT.KeyOf(GEAR) == "200:1:-14:0", "Zufallswert aus dem Link: " .. tostring(TT.KeyOf(GEAR)))
local L4 = byLabel(TT.Lines(GEAR, 1, false))
assert(L4["AH Median"] and L4["AH Median"]:find("51s"), "Median der Variante")
assert(not L4["AH niedrigstes"], "nicht im Scan: kein aktueller Preis")
-- ohne Daten und ohne Händlerpreis: keine Zeilen
assert(#TT.Lines("|Hitem:300::::::::60|h[Arkanitbarren]|h", 1, false) == 0, "nichts zu zeigen")

-- 5) Einbau in den Tooltip: hellblaue Beschriftung, nicht in GoldFlips Fenster, abschaltbar
local function fakeTip(owner)
  local t = { lines = {} }
  function t:GetOwner() return owner end
  function t:AddDoubleLine(a, b, r, g, bb) self.lines[#self.lines + 1] = { a, b, r, g, bb } end
  function t:Show() end
  return t
end
local other = { GetParent = function() return nil end }
local tip = fakeTip(other)
TT.Add(tip, LINK, 20)
assert(#tip.lines >= 4 and tip.lines[1][1] == "AH niedrigstes" and tip.lines[1][3] < tip.lines[1][5], "Zeilen im Tooltip")
shift = true
tip = fakeTip(other); TT.Add(tip, LINK, 20)
assert(tip.lines[1][1] == "AH niedrigstes x20", "Umschalt: Stapel")
shift = false
local row = { GetParent = function() return F end }
tip = fakeTip(row); TT.Add(tip, LINK, 20)
assert(#tip.lines == 0, "nicht in GoldFlips Fenster")
d.settings.tipPrices = false
tip = fakeTip(other); TT.Add(tip, LINK, 20)
assert(#tip.lines == 0, "abgeschaltet")
d.settings.tipPrices = true
print("ALLE TOOLTIP-TESTS OK")
