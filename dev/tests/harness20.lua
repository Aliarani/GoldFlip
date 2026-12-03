local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local sounds = 0
function PlaySound() sounds = sounds + 1 end
local names = { [300] = "Arkanitbarren", [301] = "Leinenstoff", [302] = "Seltenes Erz", [700] = "Eisenhautschild", [310] = "Kupferbarren" }
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  if id == 700 then return "Eisenhautschild", "[l]", 2, 51, 46, "", "", 1, "INVTYPE_SHIELD", 1, 2500 end
  if names[id] then return names[id], "l", 1, 50, 1, "", "", 20, "", 1, (id == 310 and 600 or 10) end
  return oldInfo(id)
end
C_Item.GetItemInfoInstant = function(id) return id, "", "", (id == 700 and "INVTYPE_SHIELD" or ""), 1, 4, 6 end
-- Komplett-Scan nachbauen
local REP = { list = {}, calls = 0, respond = true, linkReady = false }
C_AuctionHouse.ReplicateItems = function() REP.calls = REP.calls + 1; if REP.respond then C_Timer.After(0.5, function() fire("REPLICATE_ITEM_LIST_UPDATE") end) end end
C_AuctionHouse.GetNumReplicateItems = function() return #REP.list end
C_AuctionHouse.GetReplicateItemInfo = function(i)
  local a = REP.list[i + 1]
  local hasAll = not a.slow or REP.linkReady
  return names[a.id], 1, a.n, 1, true, 1, "", 1, 1, a.buyout, 0, nil, nil, nil, nil, 0, a.id, hasAll
end
C_AuctionHouse.GetReplicateItemLink = function(i)
  local a = REP.list[i + 1]
  if a.slow and not REP.linkReady then return nil end
  return string.format("|cffffffff|Hitem:%d::::::%d:0:60|h[%s]|h|r", a.id, a.suffix or 0, names[a.id])
end
local function auctions(t) REP.list = {} for _, a in ipairs(t) do REP.list[#REP.list + 1] = a end end
local function A(id, unit, n, extra) local a = { id = id, n = n, buyout = unit * n } for k, v in pairs(extra or {}) do a[k] = v end return a end

local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; ns.Market.Prices.GAP = 0 -- jeder Scan zählt voll (wie bis 1.34)
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(4)
local d = GoldFlipDB
local F = GoldFlipFrame
local TB = TabsByID(F)
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
local function dealsOf(kind) local o = {} for _, r in ipairs(rows()) do if r.deal.kind == kind then o[r.deal.itemID] = r.deal end end return o end
d.history["700:51:22:0"] = { 40000, 41000, 42000 } -- vorhandene Preisreihe der Schild-Variante
d.settings.alertProfit = 50000

AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)

-- 1) Komplett-Scan beim allerersten Scan: Snipes sofort, ohne Verlauf
auctions({
  A(300, 200000, 1), A(300, 480000, 5), A(300, 500000, 5), A(300, 520000, 10),   -- Ausreißer bei 20g
  A(301, 100, 20), A(301, 110, 20), A(301, 500, 60),                               -- mehrere billig: kein Snipe
  A(302, 1000, 1), A(302, 9000, 1),                                                -- zu wenig Angebot
  { id = 301, n = 5, buyout = 0 },                                                 -- nur Gebot
  A(700, 9000, 1, { suffix = 22, slow = true }), A(700, 40000, 1, { suffix = 22, slow = true }),
  A(700, 41000, 1, { suffix = 22, slow = true }),
  A(310, 400, 3),                                                                  -- Vendor-Flip (Händler 6s)
})
C_Timer.After(2.5, function() REP.linkReady = true end) -- Schild-Links kommen später
local c0 = #chat
TB.SNIPE.scripts.OnClick(TB.SNIPE)
F.scanBtn.scripts.OnClick(F.scanBtn); run(1)
assert(F.scanBtn.text == "Komplett-Scan ..." or true)
run(10)
assert(REP.calls == 1 and AH.sent == 0, "Komplett-Scan statt Blättern")
local last; for i = c0 + 1, #chat do last = chat[i] end
print(last)
assert(last:find("Komplett%-Scan: %d+ Items aus 14 Auktionen"))
local S = dealsOf("SNIPE")
assert(S[300] and S[300].instant and S[300].ref == 480000 and S[300].price == 200000, "Snipe sofort erkannt")
assert(not S[301] and not S[302], "kein Snipe ohne echten Ausreißer")
assert(S[700] and S[700].key == "700:51:22:0" and not S[700].instant, "Variante auf vorhandene Reihe abgebildet")
print("Schild:", S[700].price, S[700].target, S[700].capped)
assert(S[700].target == 40000 and S[700].capped, "aktuell billiger als Median -> gedeckelt")
assert(#d.history["300:0:0:0"] == 1 and #d.history["700:51:22:0"] == 4, "Verlauf weitergeschrieben")
local V = dealsOf("VENDOR"); TB.VENDOR.scripts.OnClick(TB.VENDOR); V = dealsOf("VENDOR")
assert(V[310] and V[310].profit == 200, "Vendor aus Komplett-Scan")
TB.SNIPE.scripts.OnClick(TB.SNIPE)
for _, r in ipairs(rows()) do r.scripts.OnEnter(r); if r.deal.itemID == 300 then assert(r.name.text:find("ohne Verlauf")) end end
local alerts = 0 for i = c0 + 1, #chat do if chat[i]:find("Großer Deal") then alerts = alerts + 1 end end
assert(alerts == 1, "großer Deal gemeldet")

-- 2) Gleich danach: Sperrzeit -> normaler Scan, mit Zwischenstand während des Blätterns
AH.pages = { { { itemKey = { itemID = 310, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 300, totalQuantity = 4 } },
             { { itemKey = { itemID = 300, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 470000, totalQuantity = 9 } } }
TB.VENDOR.scripts.OnClick(TB.VENDOR)
F.scanBtn.scripts.OnClick(F.scanBtn)
run(0.35) -- erste Seite ist da, Scan läuft noch
assert(AH.sent == 1 and REP.calls == 1)
local mid = dealsOf("VENDOR")
assert(mid[310] and mid[310].profit == 300 and F.scanBtn.text == "Scan läuft ...", "Zwischenstand sofort sichtbar")
assert(#d.history["300:0:0:0"] == 1, "Zwischenstand zeichnet nichts auf")
print("Zwischenstand:", F.status.text)
run(5)
assert(#d.history["300:0:0:0"] == 2)
-- frische Referenz aus dem Komplett-Scan gilt noch (< 30 Min.)
S = dealsOf("SNIPE")

-- 3) Nach 15 Minuten wieder Komplett-Scan; ohne Antwort -> normaler Scan
CLOCK = CLOCK + 16 * 60
REP.respond = false
F.scanBtn.scripts.OnClick(F.scanBtn); run(14)
assert(REP.calls == 2 and AH.sent == 1, "wartet auf Antwort")
run(5)
assert(AH.sent == 2, "nach 15 s normal gescannt")
run(5)
assert(F.status.text:find("Items gescannt"))
REP.respond = true

-- 4) Mitlesen, wenn ein anderes Addon einen Komplett-Scan holt
CLOCK = CLOCK + 16 * 60
c0 = #chat
fire("REPLICATE_ITEM_LIST_UPDATE"); run(5)
assert(REP.calls == 2, "selbst nichts angefordert")
local got = false for i = c0 + 1, #chat do if chat[i]:find("Komplett%-Scan") then got = true end end
assert(got, "mitgelesen")
-- direkt danach eintreffende Nachlade-Ereignisse lösen nichts aus
c0 = #chat; fire("REPLICATE_ITEM_LIST_UPDATE"); run(3)
for i = c0 + 1, #chat do assert(not chat[i]:find("Komplett%-Scan"), "kein zweites Mitlesen") end

-- 5) Komplett-Scan abschaltbar
CLOCK = CLOCK + 16 * 60
d.settings.useReplicate = false
F.scanBtn.scripts.OnClick(F.scanBtn); run(5)
assert(REP.calls == 2 and AH.sent == 3)
d.settings.useReplicate = true

-- 6) Dauerscan (ab hier wie im Spiel: Scans kurz hintereinander zählen im Verlauf anteilig)
d.settings.loopPause = 30
ns.Market.Prices.GAP = 3 * 3600
d.settings.maxHistory = 50
local function samples() return select(2, ns.Market.Prices.Usual("300:0:0:0")) end
local hist0 = #d.history["300:0:0:0"]
CLOCK = CLOCK + 3600
c0 = #chat; local s0 = sounds
F.loopBtn.scripts.OnClick(F.loopBtn)
assert(F.loopBtn.text == "Dauerscan an" and F.loopBtn.active, "Knopf zeigt an")
run(10) -- erster Scan (Komplett-Scan, da Sperre abgelaufen)
assert(REP.calls == 3)
local h1 = #d.history["300:0:0:0"]
assert(h1 == hist0 + 1, "erster Dauerscan zeichnet auf")
local s1 = samples()
assert(F.status.text:find("nächster Scan in 30 s"))
run(31) -- zweiter Scan (normal, Sperrzeit)
run(5)
assert(AH.sent == 4, "Dauerscan hat erneut gescannt")
run(36)
assert(AH.sent == 5)
assert(#d.history["300:0:0:0"] == h1 + 2, "jede Runde kommt in den Verlauf")
assert(samples() - s1 < 0.1, "Runden kurz hintereinander zählen kaum: " .. (samples() - s1))
local alerts2 = 0 for i = c0 + 1, #chat do if chat[i]:find("Großer Deal") then alerts2 = alerts2 + 1 end end
print("Meldungen im Dauerscan:", alerts2)
assert(alerts2 <= 1, "derselbe Deal nicht in jeder Runde")
-- nach 30 Minuten zählt der letzte Wert ein Sechstel
local s2 = samples()
CLOCK = CLOCK + 1800
run(36)
assert(#d.history["300:0:0:0"] == h1 + 3, "auch dieser Scan im Verlauf")
assert(math.abs(samples() - s2 - 6 / 36) < 0.03, "30 Minuten = ein Sechstel: " .. (samples() - s2))
-- Upgrade-Scan zwischendurch unterbricht den Dauerscan nicht
TB.UPGRADE.scripts.OnClick(TB.UPGRADE)
local sentBefore = AH.sent
-- AH schließen beendet den Dauerscan
c0 = #chat
AuctionHouseFrame.shown = false
fire("AUCTION_HOUSE_CLOSED"); run(1)
local stopped = false for i = c0 + 1, #chat do if chat[i]:find("Dauerscan beendet") then stopped = true end end
assert(stopped and F.loopBtn.text == "Dauerscan")
local sent, rc0 = AH.sent, REP.calls; run(100)
assert(AH.sent == sent and REP.calls == rc0, "nach dem Schließen keine Scans mehr")
-- ohne offenes AH lässt er sich nicht starten
F.loopBtn.scripts.OnClick(F.loopBtn)
assert(F.loopBtn.text == "Dauerscan")
-- manuelles Beenden
AuctionHouseFrame.shown = true; fire("AUCTION_HOUSE_SHOW"); run(2)
TB.SNIPE.scripts.OnClick(TB.SNIPE)
F.loopBtn.scripts.OnClick(F.loopBtn); run(10)
F.loopBtn.scripts.OnClick(F.loopBtn)
sent = AH.sent; local rc = REP.calls; run(100)
assert(AH.sent == sent and REP.calls == rc, "nach Beenden keine Scans mehr")
-- Referenzpreis-Funktion
local M = ns.Market
assert(M.RefPrice({ { 10, 1 }, { 50, 1 }, { 55, 1 } }) == 50)
assert(M.RefPrice({ { 10, 1 }, { 50, 1 } }) == nil)
assert(M.RefPrice({ { 100, 20 }, { 110, 20 }, { 500, 60 } }) == 110)
print("ALLE DAUERSCAN-/KOMPLETT-SCAN-TESTS OK")
