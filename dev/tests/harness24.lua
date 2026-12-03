-- Dauerscan füllt Abdeckung und Rhythmus bei jedem Scan; Verlauf nach Abstand gewichtet; /gf daten
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
function GetRealmName() return "Everlook" end
function UnitFactionGroup() return "Horde", "Horde" end
C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 1, 7, 0 end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
local F = GoldFlipFrame
local function E(id, price) return { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = price, totalQuantity = 5 } end
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
-- erst ein manueller Scan, dann sofort Dauerscan (früher: 30 Min. lang nichts erfasst)
AH.pages = { { E(101, 20) }, { E(102, 30) } }
F.scanBtn.scripts.OnClick(F.scanBtn); run(5)
d.settings.loopPause = 30
CLOCK = CLOCK + 25 * 60
F.loopBtn.scripts.OnClick(F.loopBtn); run(5)
local _, c1 = ns.L.Coverage(d)
assert(c1 >= 1)
local hist0 = #d.history["101:0:0:0"]
local s0 = select(2, ns.Market.Prices.Usual("101:0:0:0"))
-- Dauerscan über 3 Stunden, Uhr läuft mit
for i = 1, 9 do CLOCK = CLOCK + 20 * 60; run(36) end
local _, covered = ns.L.Coverage(d)
print("Abdeckung nach 3 Std. Dauerscan:", covered, "Stunden; Verlauf:", #d.history["101:0:0:0"], "Werte; Rhythmus-Messungen:", d.season["101:0:0:0"].all.n)
assert(covered >= 4, "jede Stunde zählt")
assert(d.season["101:0:0:0"].all.n >= 9, "Rhythmus bei jedem Scan (20-Min.-Abstand)")
local s1 = select(2, ns.Market.Prices.Usual("101:0:0:0"))
print("Verlauf zählt nach 3 Std. Dauerscan:", s0, "->", s1)
assert(s1 - s0 > 0.8 and s1 - s0 < 1.2, "3 Stunden Dauerscan zählen etwa wie ein voller Wert")
assert(#d.history["101:0:0:0"] <= d.settings.maxHistory, "Verlauf bleibt begrenzt")
-- Titel der Abdeckung
d.finance.view = "RHYTHM"; d.finance.coverage = true
TabsByID(F).FINANCE.scripts.OnClick(TabsByID(F).FINANCE)
print(F.coverage.title.text)
assert(F.coverage.title.text:find("zuletzt erfasst heute") and F.coverage.title.text:find("Everlook %- Horde"))
-- Diagnose
local c0 = #chat
SlashCmdList.GOLDFLIP("daten")
for i = c0 + 1, #chat do print(chat[i]) end
assert(chat[c0 + 1]:find("Everlook %- Horde") and chat[c0 + 3]:find("Abdeckung %d+/168"))
print("ALLE DAUERSCAN-ABDECKUNGS-TESTS OK")
