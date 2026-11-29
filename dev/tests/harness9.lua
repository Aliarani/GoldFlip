local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
-- Arkanit (300) = Handwerksware (Klasse 7), Schwert (200) = Waffe (2)
local CLASS = { [100] = 7, [200] = 2, [300] = 7, [400] = 0 }
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, CLASS[x] or 15, 0 end end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
local F = GoldFlipFrame
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local function at(day, hour) -- Montag 1.12.2025 + day, lokale Zeit
  return os.time({ year = 2025, month = 12, day = 1 + day, hour = hour, min = 5, sec = 0 })
end
local function scanWith(p)
  AH.pages = { {}, {} }
  local i = 0
  for id, v in pairs(p) do i = i + 1
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = v[1], totalQuantity = v[2] })
  end
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
-- Eine Woche: nachts billig + viel Ware, abends teuer + knapp
local PROFILE = { [4] = { 400000, 50 }, [12] = { 500000, 20 }, [20] = { 600000, 5 } }
for day = 0, 6 do
  for _, hour in ipairs({ 4, 12, 20 }) do
    CLOCK = at(day, hour)
    local p = PROFILE[hour]
    scanWith({ [300] = p, [200] = { 8000, 1 } })
  end
end
local s300 = d.season["300:0:0:0"]
assert(s300 and s300.all.n == 21, "21 Messungen")
assert(d.season["200:0:0:0"] == nil, "Waffen werden nicht erfasst")
-- Zweiter Scan innerhalb von 20 Minuten zählt nicht
CLOCK = CLOCK + 600; scanWith({ [300] = { 999999, 1 } })
assert(s300.all.n == 21, "Doppel-Scan ignoriert")

-- Rhythmus-Ansicht
F.tabs[7].scripts.OnClick(F.tabs[7])
local V = F.finCtl.views
assert(#V == 4 and V[4].viewId == "RHYTHM")
V[4].scripts.OnClick(V[4])
local R = rows()
assert(#R == 1 and R[1].deal.key == "300:0:0:0", "nur Arkanit mit Muster")
local dl = R[1].deal
print("Kaufen:", dl.buyLabel, string.format("%.1f", dl.buyPct), "Verkaufen:", dl.sellLabel, string.format("%.1f", dl.sellPct), "Spanne:", string.format("%.1f", dl.spread))
assert(dl.buyLabel:find("04 Uhr") and dl.sellLabel:find("20 Uhr"), "richtige Zeiten")
assert(dl.buyPct < -15 and dl.sellPct > 15 and dl.spread > 35, "deutliche Spanne")
print("Zeile:", R[1].price.text, "|", R[1].ratio.text, "|", R[1].value.text)
assert(F.hPrice.label.text == "GÜNSTIG UM" and F.hRatio.label.text == "UNTERSCHIED" and F.hValue.label.text == "TEUER UM")
assert(F.hourChart.shown and F.dayChart.shown and not F.priceChart.shown)
local hd = F.hourChart.data
assert(#hd.bars == 24 and hd.bars[5] < -15 and hd.bars[21] > 15 and hd.bars[1] == false, "Stundenprofil")
assert(hd.line[5] > 50 and hd.line[21] < -50, "Angebot nachts hoch, abends niedrig")
print("Tooltip 04 Uhr:", hd.tip(5)[1][1], hd.tip(5)[4][2])
hd.tip(1)
local dd = F.dayChart.data
assert(#dd.bars == 7, "7 Wochentage")
dd.tip(1)
print("Legende:", F.hourChart.legend.text)
print("Summary:", F.summary.text)
R[1].scripts.OnEnter(R[1])
for _, h in ipairs(F.hourChart.hits) do if h.shown then h.scripts.OnEnter(h); h.scripts.OnLeave(h) end end
-- Klick wählt aus
R[1].scripts.OnClick(R[1], "LeftButton"); assert(d.finance.seasonKey == "300:0:0:0")

-- Snipe mit Muster: um 04 Uhr ist 33g normal billig, kein echter Schnapper
CLOCK = at(7, 4)
scanWith({ [300] = { 330000, 50 }, [200] = { 8000, 1 } })
F.tabs[1].scripts.OnClick(F.tabs[1])
local snipes = {} for _, r in ipairs(rows()) do snipes[r.deal.itemID] = r.deal end
assert(not snipes[300], "nachts kein Fehlalarm dank Rhythmus")
-- Ohne Muster wäre es ein Snipe
d.settings.useSeason = false; F.gearBtn.scripts.OnClick(F.gearBtn); GoldFlipSettingsFrame:Sync()
assert(GoldFlipSettingsFrame.seasonToggle.on == false)
GoldFlipSettingsFrame.seasonToggle.scripts.OnClick(GoldFlipSettingsFrame.seasonToggle) -- wieder an
assert(d.settings.useSeason == true)
GoldFlipSettingsFrame.seasonToggle.scripts.OnClick(GoldFlipSettingsFrame.seasonToggle) -- aus
run(1)
snipes = {} for _, r in ipairs(rows()) do snipes[r.deal.itemID] = r.deal end
assert(snipes[300], "ohne Rhythmus: Snipe")
GoldFlipSettingsFrame.seasonToggle.scripts.OnClick(GoldFlipSettingsFrame.seasonToggle); run(1) -- wieder an
-- Abends ist derselbe Preis ein echter Schnapper
CLOCK = at(7, 20)
scanWith({ [300] = { 330000, 5 }, [200] = { 8000, 1 } })
snipes = {} for _, r in ipairs(rows()) do snipes[r.deal.itemID] = r end
assert(snipes[300], "abends echter Snipe")
local sd = snipes[300].deal
print(string.format("Snipe abends: erwartet %.0f (Median %.0f, Faktor %.2f), Gewinn %.0f", sd.target, sd.median, sd.season, sd.profit))
assert(sd.season >= 1.05 and sd.target > sd.median, "Erwartung höher als Median")
snipes[300].scripts.OnEnter(snipes[300])
print("ALLE RHYTHMUS-TESTS OK")
