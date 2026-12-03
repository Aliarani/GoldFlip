-- Snipes (ab 1.35): Verlässlichkeit. Unsicher ist ein Snipe, wenn sein üblicher Preis von einem Angebot stammt,
-- das liegen blieb (stale), wenn die Variante viel teurer ist als die anderen Varianten des Items (family) oder
-- wenn sich das Item laut den Scans kaum verkauft (nosales). Unsichere stehen hinten, melden sich nicht, lassen
-- sich ausblenden und gehen im Log zuerst. Mindest-Abverkauf lässt Items ohne Abverkauf-Daten nicht mehr durch.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
-- 910 Massenware, 920/950/960 Handschuhe ohne Zufallswert, 930/940 Ausrüstung mit Zufallswert
local NAMES = { [910] = "Runenstoff", [920] = "Handschuhe A", [930] = "Umhang", [940] = "Stab", [950] = "Ladenhüter",
                [960] = "Neuling" }
C_Item.GetItemInfoInstant = function(id)
  if id == 910 then return id, "", "", "", 1, 7, 5 end
  return id, "", "", "INVTYPE_HAND", 1, 4, 2
end
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  if NAMES[id] then return NAMES[id], "[l]", 2, 50, 45, "", "", 1, id == 910 and "" or "INVTYPE_HAND", 1, 10 end
  return oldInfo(id)
end
C_AuctionHouse.GetItemKeyInfo = function(ik)
  local n = NAMES[ik.itemID] or ("Ding " .. ik.itemID)
  if ik.itemSuffix and ik.itemSuffix ~= 0 then n = n .. " Variante " .. ik.itemSuffix end
  return { itemID = ik.itemID, itemName = n }
end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; ns.Market.Prices.GAP = 0 -- jeder Scan zählt voll (wie bis 1.34)
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
local F = GoldFlipFrame
local M = ns.Market
local deals = M.core.deals
local TB = TabsByID(F)
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
local function E(id, price, qty, suf)
  return { itemKey = { itemID = id, itemLevel = 50, itemSuffix = suf or 0, battlePetSpeciesID = 0 }, minPrice = price,
           totalQuantity = qty }
end
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
d.settings.minProfit = 0
d.settings.alertProfit = 1
d.settings.minSales = 0

-- i = 0..6: Verlauf (stündlich), i = 7: Scan mit den Schnäppchen
local function scan(i, final)
  local q = 40 - i * 2 -- es wird laufend verkauft
  local list = {
    E(910, final and 20000 or 50000, q * 10),                          -- Massenware, immer gleicher Preis: normal
    E(920, final and 30000 or (100000 + i * 1500), q),                 -- Ausrüstung, Preis bewegt sich: sicher
    E(930, final and 50000 or (i % 3 == 2 and 180000 + i * 1000 or 200000), q, 11), -- liegengebliebenes Angebot,
                                                                       -- ab und zu kurz ein billigeres
    E(940, 10000 + i * 100, q, 1), E(940, 11000 + i * 100, q, 2), E(940, 12000 + i * 100, q, 3),
    E(940, final and 15000 or (60000 + (i % 3) * 1500), q, 9),         -- Variante 5-mal so teuer wie die anderen
    E(950, final and 30000 or (100000 + i * 1500), 5),                 -- nichts verkauft
  }
  if i >= 4 then list[#list + 1] = E(960, final and 30000 or (90000 + i * 1000), q) end -- erst seit 3 Stunden
  AH.pages = { {}, {} }
  for k, e in ipairs(list) do table.insert(AH.pages[(k % 2) + 1], e) end
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
for i = 0, 6 do scan(i); CLOCK = CLOCK + 3600 end
local c0 = #chat
scan(7, true)

-- 1) Bewertung
local by = {}
for _, dl in ipairs(deals.SNIPE) do by[dl.key] = dl end
local function has(dl, code) for _, c in ipairs(dl.doubts or {}) do if c == code then return true end end end
local K = { com = "910:50:0:0", gear = "920:50:0:0", stale = "930:50:11:0", fam = "940:50:9:0", slow = "950:50:0:0",
            new = "960:50:0:0" }
for name, key in pairs(K) do assert(by[key], "Snipe " .. name .. " fehlt") end
assert(not by[K.com].unsure, "Massenware mit gleichem Preis ist nicht verdächtig")
assert(not by[K.gear].unsure, "Ausrüstung mit bewegtem Preis und Verkäufen: sicher")
assert(by[K.stale].unsure and has(by[K.stale], "stale") and #by[K.stale].doubts == 1, "liegengebliebenes Angebot")
assert(by[K.stale].staleScans == 5 and by[K.stale].staleOf == 8 and by[K.stale].stalePrice == 200000, "5 von 8 Scans zu 20g")
assert(by[K.fam].unsure and has(by[K.fam], "family") and not has(by[K.fam], "stale"), "teure Variante")
assert(by[K.fam].famN == 3 and math.abs(by[K.fam].famMed - 11300) < 1, "Median der anderen: " .. by[K.fam].famMed)
assert(by[K.slow].unsure and has(by[K.slow], "nosales") and by[K.slow].rate == 0, "kaum Verkäufe")
assert(not by[K.new].unsure and by[K.new].rate == nil, "unbekannter Abverkauf allein ist kein Zweifel")
for _, v in ipairs({ "1", "2", "3" }) do assert(not by["940:50:" .. v .. ":0"], "billige Varianten sind keine Snipes") end

-- 2) sichere zuerst, darin nach Gewinn
local seenUnsure = false
for i, dl in ipairs(deals.SNIPE) do
  if dl.unsure then seenUnsure = true else assert(not seenUnsure, "sichere vor unsicheren (Platz " .. i .. ")") end
  local nx = deals.SNIPE[i + 1]
  if nx and (nx.unsure or false) == (dl.unsure or false) then assert(dl.profit >= nx.profit, "nach Gewinn") end
end
assert(deals.SNIPE[1].key == K.gear, "größter sicherer Gewinn oben")

-- 3) "Großer Deal!" nur für sichere
local alerts = {}
for i = c0 + 1, #chat do if chat[i]:find("Großer Deal") then alerts[#alerts + 1] = chat[i] end end
assert(#alerts == 3, "nur die drei sicheren melden sich: " .. #alerts)
for _, a in ipairs(alerts) do assert(not a:find("Umhang") and not a:find("Stab") and not a:find("Ladenhüter"), a) end

-- 4) Anzeige: Markierung, Tooltip mit Gründen
TB.SNIPE.scripts.OnClick(TB.SNIPE)
local R = rows()
assert(#R == 6, "alle sechs gezeigt: " .. #R)
local staleRow
for _, r in ipairs(R) do
  local t = rawget(r.name, "text") or ""
  if r.deal.unsure then assert(t:find("unsicher"), "Markierung: " .. t) else assert(not t:find("unsicher"), t) end
  if r.deal.key == K.stale then staleRow = r end
end
local lines = {}
GameTooltip.AddLine = function(_, t) lines[#lines + 1] = t end
GameTooltip.AddDoubleLine = function(_, a, b) lines[#lines + 1] = tostring(a) .. " " .. tostring(b) end
staleRow.scripts.OnEnter(staleRow)
local all = table.concat(lines, "\n")
assert(all:find("Unsicher:") and all:find("unverändert") and all:find("5 von 8"), "Grund im Tooltip:\n" .. all)
local fl = M.Snipes.DoubtLines(by[K.fam])
assert(#fl == 1 and fl[1]:find("Varianten") and fl[1]:find("5%-mal"), "Familien-Grund: " .. tostring(fl[1]))

-- 5) "Nur sichere": Knopf mit Anzahl, blendet unsichere aus; bei Vendor-Flips verschwindet er
local sb = F.catCtl.sure
assert(sb.shown and rawget(sb, "text"):find("3"), "Knopf mit Anzahl: " .. tostring(rawget(sb, "text")))
sb.scripts.OnClick(sb)
R = rows()
assert(#R == 3 and d.snipeSureOnly and sb.active, "nur sichere: " .. #R)
for _, r in ipairs(R) do assert(not r.deal.unsure) end
assert(F.summary.text:find("gefiltert"), "als gefiltert gekennzeichnet")
-- keine sicheren: Leertext erklärt, warum
for _, dl in ipairs(deals.SNIPE) do dl.unsure, dl.doubts = true, { "stale" } end
M.core.RefreshUI()
assert(#rows() == 0 and F.empty.text:find("Keine sicheren Snipes") and F.empty.text:find("6 unsichere"), F.empty.text)
M.core.QueueEvaluate("MARKET"); run(1)
sb.scripts.OnClick(sb)
assert(not d.snipeSureOnly and #rows() == 6, "wieder alle")
TB.VENDOR.scripts.OnClick(TB.VENDOR)
assert(not sb.shown, "kein Knopf bei Vendor-Flips")
TB.SNIPE.scripts.OnClick(TB.SNIPE)
assert(sb.shown)

-- 6) Mindest-Abverkauf: ohne Abverkauf-Daten nicht mehr durchgelassen (bis 1.34 schon)
d.settings.minSales = 0.5
M.core.QueueEvaluate("MARKET"); run(1)
local keys = {}
for _, dl in ipairs(deals.SNIPE) do keys[dl.key] = true end
assert(not keys[K.new], "Abverkauf unbekannt: ausgeblendet")
assert(not keys[K.slow], "Ladenhüter ausgeblendet")
assert(keys[K.gear] and keys[K.com], "was sich verkauft, bleibt")
d.settings.minSales = 0
M.core.QueueEvaluate("MARKET"); run(1)

-- 7) Log: Unsicherheit wird gemerkt, beim Kürzen gehen unsichere zuerst
assert(d.log["SNIPE|" .. K.stale].unsure and not d.log["SNIPE|" .. K.gear].unsure, "im Log gemerkt")
for i = 1, 300 do
  d.log["SNIPE|f" .. i] = { kind = "SNIPE", itemID = 9000 + i, key = "f" .. i, logId = "SNIPE|f" .. i, profit = 1,
    price = 1, target = 1, qty = 1, time = CLOCK, first = CLOCK, last = CLOCK, seen = 1, name = "Fake" .. i }
end
CLOCK = CLOCK + 600
scan(7, true)
local n = 0
for _ in pairs(d.log) do n = n + 1 end
assert(n == 300, "auf 300 gekürzt: " .. n)
assert(not d.log["SNIPE|" .. K.stale] and not d.log["SNIPE|" .. K.fam] and not d.log["SNIPE|" .. K.slow],
  "unsichere zuerst weg, trotz hohem Gewinn")
assert(d.log["SNIPE|" .. K.gear] and d.log["SNIPE|" .. K.com], "sichere bleiben")

-- 8) Schnittstelle: GetDeal und Export nennen die Gründe
local api = GoldFlipAPI.v1
local g = api.GetDeal(K.stale)
assert(g and g.snipe and g.snipe.unsure and g.snipe.doubts[1] == "stale", "GetDeal")
assert(not api.GetDeal(K.gear).snipe.doubts, "sicher: keine Gründe")
local ex = api.Get("deals")
local found
for _, s in ipairs(ex.snipes) do if s.key == K.fam then found = s end end
assert(found and found.unsure and found.doubts[1] == "family" and found.famN == 3, "Export")
print("ALLE SNIPE-VERLÄSSLICHKEITS-TESTS OK")
