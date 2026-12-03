local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local sounds = 0
function PlaySound() sounds = sounds + 1 end
-- Eigene Auktionen
local owned = {}
local queries = 0
C_AuctionHouse.QueryOwnedAuctions = function(sorts) queries = queries + 1; C_Timer.After(0.2, function() fire("OWNED_AUCTIONS_UPDATED") end) end
C_AuctionHouse.GetNumOwnedAuctions = function() return #owned end
C_AuctionHouse.GetOwnedAuctionInfo = function(i) return owned[i] end
C_AuctionHouse.GetItemKeyInfo = function(ik) return { itemID = ik.itemID, itemName = "x", isCommodity = (ik.itemID == 300) } end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; ns.Market.Prices.GAP = 0 -- jeder Scan zählt voll (wie bis 1.34)
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(4)
local d = GoldFlipDB
local F = GoldFlipFrame
local TB = TabsByID(F)
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
assert(queries == 1, "eigene Auktionen beim Öffnen abgefragt")
local function scanWith(p)
  AH.pages = { {}, {} }
  local i = 0
  for id, v in pairs(p) do i = i + 1
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = v[1], totalQuantity = v[2] })
  end
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
for i = 1, 3 do scanWith({ [300] = { 500000, 10 }, [200] = { 9000, 5 } }); CLOCK = CLOCK + 3600 end
-- Gekauft: 2 Arkanit zu je 20g, 1 Schwert zu 1g (teurer als Markt -> Mindestpreis)
ns.L.Add(d, { t = CLOCK, kind = "BUY", name = "Arkanitbarren", itemID = 300, count = 2, amount = 400000 })
ns.L.Add(d, { t = CLOCK, kind = "BUY", name = "Grünes Schwert", itemID = 200, count = 1, amount = 10000 })
-- Markt aktuell: Arkanit 48g (normal), Schwert 90s
scanWith({ [300] = { 480000, 10 }, [200] = { 9000, 5 } })
TB.SELL.scripts.OnClick(TB.SELL)
local ctl = F.tabs and nil
local R = rows()
local by = {} for _, r in ipairs(R) do by[r.deal.itemID] = r end
assert(by[300] and by[200], "beide im Bestand")
local a = by[300].deal
print(string.format("Arkanit: Vorschlag %d, Gewinn %.0f, Hinweis: %s", a.suggest, a.profit, a.note))
assert(a.suggest == 479999 and a.count == 2, "knapp unterbieten")
assert(math.abs(a.profit - (479999 * 0.95 - a.deposit - 200000) * 2) < 1)
local sw = by[200].deal
print(string.format("Schwert: Vorschlag %d (Einkauf %d), Hinweis: %s", sw.suggest, sw.unit, sw.note))
assert(sw.atFloor and sw.suggest >= (10000 + sw.deposit) / 0.95, "nicht unter Einkaufspreis")
assert(F.hPrice.label.text == "VORSCHLAG" and F.hValue.label.text == "ERW. GEWINN")
print("Fußzeile:", F.summary.text)
for _, r in ipairs(R) do r.scripts.OnEnter(r) end
-- Markt gerade billig: zum üblichen Preis statt Ausverkauf
scanWith({ [300] = { 300000, 10 }, [200] = { 9000, 5 } })
TB.SELL.scripts.OnClick(TB.SELL)
by = {} for _, r in ipairs(rows()) do by[r.deal.itemID] = r end
assert(by[300].deal.suggest == 500000 and by[300].deal.note:find("billig"), "nicht verschleudern")

-- Eigene Auktion: 2 Arkanit zu je 49g; Markt 48g -> unterboten
scanWith({ [300] = { 480000, 10 }, [200] = { 9000, 5 } })
owned = {
  { auctionID = 11, itemKey = { itemID = 300, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 },
    itemLink = "|cffffffff|Hitem:300|h[Arkanitbarren]|h|r", status = 0, quantity = 2, buyoutAmount = 490000, timeLeftSeconds = 40000 },
  { auctionID = 12, itemKey = { itemID = 200, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 },
    itemLink = "|cffffffff|Hitem:200|h[Grünes Schwert]|h|r", status = 0, quantity = 1, buyoutAmount = 9000 },
  { auctionID = 13, itemKey = { itemID = 100, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 },
    itemLink = "|cffffffff|Hitem:100|h[Leinenstoff]|h|r", status = 1, quantity = 5, buyoutAmount = 100 }, -- verkauft
}
local c0, s0 = #chat, sounds
local ctlBtn
for _, f in ipairs(allFrames) do if rawget(f, "text") == "Auktionen prüfen" then ctlBtn = f end end
ctlBtn.scripts.OnClick(ctlBtn); run(2)
assert(d.sellView == "OWN")
R = rows()
assert(#R == 2, "nur aktive Auktionen")
assert(R[1].deal.itemID == 300 and R[1].deal.undercut and R[1].ratio.text:find("unterboten"), "unterboten zuerst")
assert(not R[2].deal.undercut and R[2].ratio.text:find("günstigstes"))
local warned = 0 for i = c0 + 1, #chat do if chat[i]:find("Unterboten") then warned = warned + 1; print(chat[i]) end end
assert(warned == 1 and sounds == s0 + 1, "genau eine Warnung mit Ton")
assert(F.hPrice.label.text == "DEIN PREIS")
print("Fußzeile:", F.summary.text)
for _, r in ipairs(R) do r.scripts.OnEnter(r); r.scripts.OnClick(r, "LeftButton") end
-- Nach dem nächsten Scan keine doppelte Warnung für denselben Preis
c0 = #chat
scanWith({ [300] = { 480000, 10 }, [200] = { 9000, 5 } })
for i = c0 + 1, #chat do assert(not chat[i]:find("Unterboten"), "nicht doppelt") end
-- Neuer, noch günstigerer Konkurrent -> erneute Warnung
c0 = #chat
scanWith({ [300] = { 470000, 10 }, [200] = { 9000, 5 } })
local again = false for i = c0 + 1, #chat do if chat[i]:find("Unterboten") then again = true end end
assert(again, "neue Unterbietung gemeldet")
-- Bestand zeigt, was schon eingestellt ist
d.sellView = "STOCK"; TB.SELL.scripts.OnClick(TB.SELL)
by = {} for _, r in ipairs(rows()) do by[r.deal.itemID] = r end
assert(by[300].deal.listed == 2 and by[300].name.text:find("eingestellt"), "eingestellt angezeigt")
-- Warnung abschaltbar
d.settings.undercutWarn = false; c0 = #chat
scanWith({ [300] = { 460000, 10 }, [200] = { 9000, 5 } })
for i = c0 + 1, #chat do assert(not chat[i]:find("Unterboten"), "abgeschaltet") end
print("Tab-Zähler Verkaufen:", TB.SELL.count)
print("ALLE VERKAUFEN-TESTS OK")
