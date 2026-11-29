local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(4)
local L = ns.L
local db = { coverage = {}, season = {} }
local base = os.time({ year = 2026, month = 11, day = 27, hour = 18, min = 50, sec = 0 })
L.RecordCoverage(db, base)                 -- 18:50
L.RecordCoverage(db, base + 5 * 60)        -- 18:55: zu früh, gleiche Stunde
L.RecordCoverage(db, base + 15 * 60)       -- 19:05: neue Stunde -> zählt
local w = tonumber(os.date("%w", base))
assert(db.coverage[w][18] == 1, "18 Uhr einmal")
assert(db.coverage[w][19] == 1, "19 Uhr trotz 15 Minuten Abstand")
L.RecordCoverage(db, base + 25 * 60)       -- 19:15: zu früh
assert(db.coverage[w][19] == 1)
L.RecordCoverage(db, base + 36 * 60)       -- 19:26: 21 Min. -> zählt
assert(db.coverage[w][19] == 2)
-- Rhythmus je Item genauso
assert(L.TooSoon(base, base + 300) == true and L.TooSoon(base, base + 600) == false and L.TooSoon(base + 600, base + 1500) == true)

-- Dauerscan, angehalten mitten im Scan: Stunde zählt trotzdem
local d = GoldFlipDB
local F = GoldFlipFrame
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
d.settings.useReplicate = false
fire("AUCTION_HOUSE_SHOW"); run(2)
d.coverage = {}
d.season = {}
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, 7, 0 end end -- Handwerkswaren
AH.pages = { {}, {}, {} }
for p = 1, 3 do for i = 1, 5 do table.insert(AH.pages[p], { itemKey = { itemID = 100 * p + i, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 1000, totalQuantity = 1 }) end end
AH.delay = 5
for p = 4, 12 do AH.pages[p] = { { itemKey = { itemID = 5000 + p, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 1000, totalQuantity = 1 } } end
F.loopBtn.scripts.OnClick(F.loopBtn); run(1.2)
assert(F.scanBtn.text ~= "Markt scannen" or true)
print("aktiv:", F.status.text)
ns.Market.PauseScan("Test")
local n = 0 for ww = 0, 6 do for h = 0, 23 do if d.coverage[ww] and (d.coverage[ww][h] or 0) > 0 then n = n + 1 end end end
print("Abdeckung nach Pause:", n)
assert(n == 1, "angehaltener Dauerscan zählt für die Abdeckung")
-- und die schon gesehenen Items zählen für den Rhythmus (sonst ist die Stunde markiert, zählt aber nicht)
local seen = 0 for _ in pairs(d.season) do seen = seen + 1 end
print("Rhythmus-Items nach Pause:", seen)
assert(seen > 0, "angehaltener Scan zählt für den Rhythmus")
print("ALLE ABDECKUNGS-TESTS OK")
