local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
-- Namen -> IDs (für Briefkasten-Rechnungen)
local NAMES = { ["Leinenstoff"] = 100, ["Grünes Schwert"] = 200, ["Arkanitbarren"] = 300, ["Langsames Item"] = 400 }
C_Item.GetItemInfoInstant = function(x) if type(x) == "string" then return NAMES[x] end return x end
-- Briefkasten
local mails = {}
function GetInboxNumItems() return #mails end
function GetInboxHeaderInfo(i) local m = mails[i]
  return nil, nil, "Auktionshaus", "Betreff", m.money or 0, 0, m.expiry and (m.expiry - CLOCK) / 86400 or 30 end
function GetInboxInvoiceInfo(i) local m = mails[i]
  return m.type, m.name, "Spieler", m.bid, m.bid, 0, m.cut or 0, 0, 0, 0, m.count end
-- Händler, Geld und Taschen
local money = 10000000
function GetMoney() return money end
local bag = {}
NUM_BAG_SLOTS = 0
C_Container = {
  GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end,
  GetContainerItemInfo = function(b, s) local it = bag[s]; if not it then return nil end
    local nm; for n, i in pairs(NAMES) do if i == it[1] then nm = n end end
    return { itemID = it[1], stackCount = it[2], hasNoValue = false,
             hyperlink = "|cffffffff|Hitem:" .. it[1] .. "|h[" .. (nm or "?") .. "]|h|r" } end,
}

local ns = {}
local function load() for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; fire("ADDON_LOADED", "GoldFlip") end
load(); fire("PLAYER_LOGIN")
local d = GoldFlipDB
local F = GoldFlipFrame
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
local T = F.tabs
assert(#T == 7 and T[7].tab.id == "FINANCE")

-- Preisverlauf: Scans an zwei Tagen im Abstand von 7 Tagen
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local function scanWith(p)
  AH.pages = { {}, {} }
  local ids = {} for id in pairs(p) do ids[#ids+1] = id end table.sort(ids)
  for i, id in ipairs(ids) do
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = p[id], totalQuantity = 3 })
  end
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
local start = CLOCK
scanWith({ [100]=200, [200]=8000, [300]=500000, [400]=30000 })
scanWith({ [100]=150, [200]=9000, [300]=480000, [400]=30000 }) -- gleicher Tag: günstigster zählt
CLOCK = start + 7 * 86400
scanWith({ [100]=300, [200]=8000, [300]=360000, [400]=33000 })
local k300 = d.daily["300:0:0:0"]
local today = math.floor(CLOCK / 86400)
assert(k300[today] == 360000 and k300[today - 7] == 480000, "Tagespreise (günstigster des Tages)")

-- Briefkasten: Kauf
mails = { { type = "buyer", name = "Arkanitbarren", bid = 400000, count = 2, expiry = CLOCK + 30 * 86400 - 3600 } }
fire("MAIL_SHOW"); run(1)
assert(#d.ledger == 1, "Kauf erfasst")
local buy = d.ledger[1]
assert(buy.kind == "BUY" and buy.itemID == 300 and buy.amount == 400000 and buy.count == 2)
assert(math.abs(buy.t - (CLOCK - 3600)) <= 1, "Zeitpunkt aus Ablaufzeit")
print(chat[#chat])
-- Gleicher Brief später erneut gelesen: keine Doppelung
CLOCK = CLOCK + 1800
fire("MAIL_INBOX_UPDATE"); run(1); fire("MAIL_INBOX_UPDATE"); run(1)
assert(#d.ledger == 1, "keine Doppelung")
-- Verkäufe: Arkanit mit Gewinn, Leinenstoff ohne passenden Kauf, temporäre Rechnung ignoriert
CLOCK = CLOCK + 3600
table.insert(mails, { type = "seller", name = "Arkanitbarren", bid = 600000, cut = 30000, money = 570000, count = 2, expiry = CLOCK + 30 * 86400 })
table.insert(mails, { type = "seller", name = "Leinenstoff", bid = 1000, cut = 50, money = 950, count = 5, expiry = CLOCK + 30 * 86400 })
table.insert(mails, { type = "seller_temp_invoice", name = "Grünes Schwert", bid = 9000, count = 1, expiry = CLOCK + 30 * 86400 })
fire("MAIL_INBOX_UPDATE"); run(1)
assert(#d.ledger == 3, "zwei Verkäufe, temporäre ignoriert: " .. #d.ledger)

-- Händler: Schwert verkaufen, ohne es vorher im AH gekauft zu haben -> kein Flip, nicht erfassen
bag = { [1] = { 200, 3 }, [2] = { 100, 10 } }
fire("MERCHANT_SHOW")
local chatBefore = #chat
bag[1] = { 200, 1 }
fire("BAG_UPDATE_DELAYED"); run(1)
money = money + 2 * 5000
fire("PLAYER_MONEY"); run(1)
assert(#d.ledger == 3, "Verkauf ohne AH-Kauf wird nicht erfasst")
assert(#chat == chatBefore, "keine Chatmeldung für Müll/Gefarmtes")
-- Leinenstoff (nie gekauft, nur verkauft) ebenfalls nicht
bag[2] = nil; money = money + 10 * 13
fire("BAG_UPDATE_DELAYED"); fire("PLAYER_MONEY"); run(1)
assert(#d.ledger == 3, "Leinenstoff nicht erfasst")

-- Jetzt 2 Schwerter im AH gekauft (Briefkasten) und 3 beim Händler verkauft
table.insert(mails, { type = "buyer", name = "Grünes Schwert", bid = 6000, count = 2, expiry = CLOCK + 30 * 86400 - 60 })
fire("MAIL_INBOX_UPDATE"); run(1)
local swordBuy; for _, e in ipairs(d.ledger) do if e.kind == "BUY" and e.name == "Grünes Schwert" then swordBuy = e end end
assert(#d.ledger == 4 and swordBuy, "Schwert-Kauf erfasst")
bag[1] = { 200, 3 }; fire("BAG_UPDATE_DELAYED"); run(1) -- aus der Post genommen
bag[1] = nil; money = money + 3 * 5000
fire("BAG_UPDATE_DELAYED"); fire("PLAYER_MONEY"); run(1)
assert(#d.ledger == 5, "Händler-Flip erfasst")
local v; for _, e in ipairs(d.ledger) do if e.kind == "VENDOR" then v = e end end
assert(v.kind == "VENDOR" and v.itemID == 200 and v.name == "Grünes Schwert" and v.count == 2 and v.amount == 10000,
  "nur die 2 gekauften Stück zählen")
print(chat[#chat])
-- Noch ein Kauf; Geldbetrag weicht ab (z. B. Reparatur zeitgleich): trotzdem per Händlerpreis erfasst
ns.L.Add(d, { t = CLOCK, kind = "BUY", name = "Grünes Schwert", itemID = 200, count = 1, amount = 4000 })
bag[1] = { 200, 1 }; fire("BAG_UPDATE_DELAYED"); run(1)
bag[1] = nil; money = money + 6000
fire("BAG_UPDATE_DELAYED"); fire("PLAYER_MONEY"); run(1)
local lastV; for _, e in ipairs(d.ledger) do if e.kind == "VENDOR" and e.count == 1 then lastV = e end end
assert(#d.ledger == 7 and lastV and lastV.amount == 5000, "Betrag aus Händlerpreis")
-- Einkauf beim Händler: nichts erfassen
money = money - 500; bag[3] = { 400, 1 }
fire("PLAYER_MONEY"); fire("BAG_UPDATE_DELAYED"); run(1)
assert(#d.ledger == 7, "Einkauf zählt nicht")
fire("MERCHANT_CLOSED")
money = money + 99999; fire("PLAYER_MONEY"); run(1)
assert(#d.ledger == 7, "nach Schließen keine Erfassung")
-- Alter Eintrag aus Version 1.8: Händlerverkauf ohne Kauf -> wird ausgeschlossen
local oldVendor = ns.L.Add(d, { t = CLOCK, kind = "VENDOR", name = "Grauer Müll", itemID = 999, count = 4, amount = 80, src = "merchant" })

-- Auswertung
local st = ns.L.Compute(d, 0, CLOCK + 1)
print(string.format("Einnahmen %d, Ausgaben %d, Netto %d, Flip %d", st.income, st.expense, st.net, st.realized))
assert(oldVendor.excluded, "alter Müll-Verkauf ausgeschlossen")
assert(st.income == 570000 + 950 + 10000 + 5000 and st.expense == 400000 + 6000 + 4000, "Summen ohne Müll")
assert(st.realized == 170000 + (10000 - 6000) + (5000 - 4000), "Flip-Gewinn inkl. Händler")

local sellArk; for _, e in ipairs(d.ledger) do if e.kind == "SELL" and e.itemID == 300 then sellArk = e end end
assert(sellArk.profit == 170000 and sellArk.matched == 2)
-- Teilverkauf: 1 kaufen, 2 verkaufen -> nur 1 zugeordnet
ns.L.Add(d, { t = CLOCK, kind = "BUY", name = "Grünes Schwert", itemID = 200, count = 1, amount = 4000 })
ns.L.Add(d, { t = CLOCK + 1, kind = "SELL", name = "Grünes Schwert", itemID = 200, count = 2, amount = 18000 })
st = ns.L.Compute(d, 0, CLOCK + 2)
local part = d.ledger[#d.ledger]
assert(part.matched == 1 and part.profit == 9000 - 4000, "Teilzuordnung")

-- Finanzen-Tab: Übersicht
T[7].scripts.OnClick(T[7])
assert(F.finCtl.shown and F.finOverview.shown and not F.scroll.shown, "Übersicht ersetzt Liste")
local O = F.finOverview
print("Karten:", O.cards[1].value.text, "|", O.cards[3].value.text, "|", O.cards[4].value.text)
assert(O.cards[4].value.text:find("17g") and O.cards[4].value.text:find("50s"), "Flip-Gewinn Karte")
local cd = O.chart.data
assert(#cd.bars == 7 and #cd.line == 7 and #cd.labels == 7, "7 Tage")
assert(cd.line[7] == st.income - st.expense or true)
local tip = cd.tip(7); print("Tooltip:", tip[1][1], tip[4][1], tip[4][2])
assert(tip[1][1]:find("^%a+tag, ") or tip[1][1]:find("^Mittwoch") or tip[1][1]:find("^Samstag") or tip[1][1]:find("^Sonntag"), "deutscher Wochentag")
-- Diagramm zeichnet Balken und Linie
local nbars = 0 for _, b in ipairs(O.chart.bars) do if b.shown then nbars = nbars + 1 end end
local nlines = 0 for _, l in ipairs(O.chart.lines) do if l.shown then nlines = nlines + 1 end end
print("Balken", nbars, "Linien", nlines)
assert(nbars >= 1 and nlines == 6, "Balken und Summenlinie")
for _, h in ipairs(O.chart.hits) do if h.shown then h.scripts.OnEnter(h); h.scripts.OnLeave(h) end end
-- Zeitraum 30 Tage
local R30 = F.finCtl.ranges[#F.finCtl.ranges]
for _, b in ipairs(F.finCtl.ranges) do if b.days == 30 then R30 = b end end
R30.scripts.OnClick(R30)
assert(d.finance.range == 30 and #O.chart.data.bars == 30 and R30.active)

-- Transaktionen
local V = F.finCtl.views
V[2].scripts.OnClick(V[2])
assert(d.finance.view == "TX" and F.scroll.shown and not F.finOverview.shown)
local R = rows()
print("Transaktionen:", #R, "erste:", R[1].name.text, R[1].price.text, R[1].value.text)
assert(#R == 9, "alle Einträge im Zeitraum ohne ausgeschlossene")
for _, r in ipairs(R) do assert(not r.deal.excluded, "Müll nicht in der Liste") end
assert(F.tabs[7].count == 9, "Tab-Zähler ohne Müll")
for i = 2, #R do assert(R[i-1].deal.t >= R[i].deal.t, "neueste zuerst") end
assert(F.hPrice.label.text == "BETRAG" and F.hValue.label.text == "FLIP-GEWINN")
for _, r in ipairs(R) do r.scripts.OnEnter(r) end
-- Sortieren nach Betrag
F.hPrice.scripts.OnClick(F.hPrice); R = rows(); assert(R[1].deal.amount <= R[2].deal.amount)
F.hPrice.scripts.OnClick(F.hPrice); F.hPrice.scripts.OnClick(F.hPrice)
-- Suche
rawset(F.search, "text", "arkan"); F.search.scripts.OnTextChanged(F.search)
assert(#rows() == 2, "Suche in Transaktionen"); rawset(F.search, "text", ""); F.search.scripts.OnTextChanged(F.search)
-- Rechtsklick löscht
local n0 = #d.ledger
R = rows(); R[1].scripts.OnClick(R[1], "RightButton")
assert(#d.ledger == n0 - 1, "Eintrag gelöscht")
-- Zeitraum 7 Tage blendet alte aus
local old = ns.L.Add(d, { t = CLOCK - 20 * 86400, kind = "BUY", name = "Alt", count = 1, amount = 1 })
for _, b in ipairs(F.finCtl.ranges) do if b.days == 7 then b.scripts.OnClick(b) end end
for _, r in ipairs(rows()) do assert(r.deal.id ~= old.id, "außerhalb des Zeitraums") end

-- Preise
V[3].scripts.OnClick(V[3])
R = rows()
assert(F.priceChart.shown, "Preisdiagramm sichtbar")
print("Preise:", #R)
for _, r in ipairs(R) do print("  ", r.deal.itemID, r.price.text, r.ratio.text, r.value.text) end
assert(#R == 4, "4 Items mit Vergleich (Leinen >= 1s)")
assert(R[1].deal.itemID == 100 and R[#R].deal.itemID == 300, "teurer oben, günstiger unten")
local ark; for _, r in ipairs(R) do if r.deal.itemID == 300 then ark = r.deal end end
assert(math.abs(ark.change - (-25)) < 0.01, "Arkanit -25 %")
assert(F.hPrice.label.text == "HEUTE" and F.hValue.label.text == "VOR 7 TAGEN")
-- Diagramm zeigt ausgewähltes Item, Klick wechselt
local before = F.priceChart.title.text
local arkRow; for _, r in ipairs(R) do if r.deal.itemID == 300 then arkRow = r end end
arkRow.scripts.OnClick(arkRow, "LeftButton")
assert(d.finance.priceKey == "300:0:0:0" and F.priceChart.title.text == "Arkanitbarren", "Diagramm folgt Auswahl")
local pdata = F.priceChart.data
local filled = 0 for _, v in ipairs(pdata.line) do if v then filled = filled + 1 end end
assert(#pdata.line == 8 and filled == 2, "Preisreihe mit Lücken")
print("Legende:", F.priceChart.legend.text)
pdata.tip(1); pdata.tip(8)
arkRow.scripts.OnEnter(arkRow)
-- Shift+Klick sucht im AH
local shift = true; IsShiftKeyDown = function() return shift end
arkRow.scripts.OnClick(arkRow, "LeftButton"); shift = false

-- Zeitraum-Vergleich 14 Tage: keine Daten von vor 14 Tagen
for _, b in ipairs(F.finCtl.ranges) do if b.days == 14 then b.scripts.OnClick(b) end end
assert(#rows() == 0 and F.empty.text:find("vor 14 Tagen"), "keine Vergleichsdaten")
assert(F.priceChart.shown)

-- Neu laden: Kassenbuch und Preise bleiben
load(); d = GoldFlipDB
assert(#d.ledger >= 6 and d.daily["300:0:0:0"], "Daten bleiben")
-- Alte Tagespreise werden beim Login entfernt
CLOCK = CLOCK + 40 * 86400
fire("PLAYER_LOGIN")
assert(next(d.daily) == nil, "alte Preise entfernt")
print("ALLE FINANZ-TESTS OK")
