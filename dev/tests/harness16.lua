local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
C_AuctionHouse.CalculateCommodityDeposit = function(itemID) if itemID == 300 then return 1234 end error("kein Massenware") end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(4)
local d = GoldFlipDB
local F = GoldFlipFrame
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local function scanWith(p)
  AH.pages = { {}, {} }
  local i = 0
  for id, v in pairs(p) do i = i + 1
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = v[1], totalQuantity = v[2] })
  end
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
local function rowsByID() local o = {} for _, r in ipairs(F.rows) do local dl = rawget(r, "deal"); if r.shown and type(dl) == "table" then o[dl.itemID] = r end end return o end
-- Ein Tag, alle 4 Stunden: Item 400 verkauft sich (20 -> 5), Schwert und Arkanit liegen nur rum
local qty400 = { 20, 15, 10, 5 }
for i = 1, 3 do
  scanWith({ [400] = { 30000, qty400[i] }, [200] = { 80000, 50 }, [300] = { 500000, 10 } })
  CLOCK = CLOCK + 4 * 3600
end
local rate = ns.L.Velocity(d, "400:0:0:0")
print(string.format("Abverkauf Item 400: %.1f/Tag", rate))
assert(rate > 20 and rate < 31, "~30 Stück/Tag")
assert(ns.L.Velocity(d, "200:0:0:0") == 0, "Schwert: nichts verkauft")
-- Jetzt Schnäppchen
scanWith({ [400] = { 12000, qty400[4] }, [200] = { 20000, 50 }, [300] = { 200000, 10 } })
F.tabs[1].scripts.OnClick(F.tabs[1])
local R = rowsByID()
assert(R[400] and R[200] and R[300], "drei Snipes")
local s400, s200, s300 = R[400].deal, R[200].deal, R[300].deal
print(string.format("400: Gebühr %d x%d, Gewinn %.0f | 200: x%d langsam=%s | 300: Gebühr %d", s400.deposit, s400.listings, s400.profit, s200.listings, tostring(s200.slow), s300.deposit))
assert(s400.deposit == 3000 and s400.listings == 1 and math.abs(s400.profit - (28500 - 12000 - 3000)) < 1, "Gebühr aus Händlerpreis")
assert(s200.listings == 5 and s200.slow and R[200].name.text:find("langsam"), "Ladenhüter: 5x Gebühr und markiert")
assert(math.abs(s200.profit - (76000 - 20000 - 750 * 5)) < 1)
assert(s300.deposit == 1234, "Massenware: Gebühr vom AH")
R[200].scripts.OnEnter(R[200]); R[400].scripts.OnEnter(R[400])

-- Ladenhüter-Filter
F.gearBtn.scripts.OnClick(F.gearBtn)
local S = {} for _, f in ipairs(allFrames) do if rawget(f, "opts") then S[f.opts.label] = f end end
S["Mindest-Abverkauf pro Tag"]:SetActual(1); run(1)
R = rowsByID()
assert(not R[200] and not R[300] and R[400], "Ladenhüter ausgeblendet")
print("Regler:", S["Mindest-Abverkauf pro Tag"].valueText.text)
S["Mindest-Abverkauf pro Tag"]:SetActual(0); run(1)

-- Budget: 10g, davon 4g in offenen Käufen gebunden
ns.L.Add(d, { t = CLOCK, kind = "BUY", name = "Zeug", count = 2, amount = 40000 })
S["Budget für offene Flips"]:SetActual(100000); run(1)
R = rowsByID()
assert(not R[400].deal.overBudget and not R[200].deal.overBudget, "unter Budget")
assert(R[300].deal.overBudget and R[300].name.text:find("über Budget"), "Arkanit über Budget")
print("Fußzeile:", F.summary.text)
assert(F.summary.text:find("Budget frei"), "freies Budget in der Fußzeile")
R[300].scripts.OnEnter(R[300])
-- Einstellgebühr-Regler wirkt live
S["Einstellgebühr (geschätzt)"]:SetActual(0); run(1)
R = rowsByID(); assert(R[400].deal.deposit == 0, "Gebühr 0 %")
-- Item verschwindet ganz (ausverkauft) -> zählt als Verkauf
CLOCK = CLOCK + 4 * 3600
scanWith({ [200] = { 80000, 50 }, [300] = { 500000, 10 } })
print(string.format("nach Ausverkauf: %.1f/Tag", ns.L.Velocity(d, "400:0:0:0")))
assert(ns.L.Velocity(d, "400:0:0:0") > rate * 0.9, "ausverkauft = verkauft")
-- Einstellungen scrollen
assert(GoldFlipSettingsFrame.scroll.bar.shown, "Einstellungen scrollbar")
print("ALLE KOSTEN-TESTS OK")
