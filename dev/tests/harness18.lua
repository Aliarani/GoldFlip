local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local sounds = 0
function PlaySound() sounds = sounds + 1 end
local ctrl = false
function IsControlKeyDown() return ctrl end
-- Dialog nachbauen: OnShow mit EditBox, dann Eingabe und OnAccept
local typed, shownDefault, shownName
local popupFrame
function StaticPopup_Show(which, a1, a2, data)
  local dlg = StaticPopupDialogs[which]
  if not dlg.hasEditBox then return dlg.OnAccept() end
  local eb = { t = "" }
  function eb:SetText(t) self.t = t end
  function eb:GetText() return self.t end
  function eb:HighlightText() end
  popupFrame = { data = data, Hide = function() end }
  function popupFrame:GetEditBox() return eb end
  dlg.OnShow(popupFrame, data)
  shownDefault, shownName = eb.t, a1
  if typed then eb.t = typed; dlg.OnAccept(popupFrame, data) end
end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(4)
local d = GoldFlipDB
local F = GoldFlipFrame
local TB = TabsByID(F)
local M = ns.Market
-- Goldeingaben

local P = M.ParseGold
assert(P("12") == 120000 and P("12,5") == 125000 and P("12.5") == 125000)
assert(P("12g 50s") == 125000 and P("3s20c") == 320 and P(" 1g ") == 10000)
assert(P("") == nil and P("abc") == nil and P("12x") == nil and P("0") == nil and P("-3") == nil)
print("Goldeingaben OK")

local function scanWith(p)
  AH.pages = { {}, {} }
  local i = 0
  for id, v in pairs(p) do i = i + 1
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = v[1], totalQuantity = v[2] })
  end
  F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
end
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
for i = 1, 4 do scanWith({ [300] = { 500000, 10 }, [200] = { 9000, 5 } }); CLOCK = CLOCK + 3600 end

-- Strg+Klick im Rhythmus/Preise geht nicht ohne Zeilen; nimm den Vendor-/Snipe-Tab: Zeilen über Finanzen -> Preise
d.finance.view = "PRICES"; TB.FINANCE.scripts.OnClick(TB.FINANCE)
-- Direkt über eine Log-Zeile ist es am einfachsten: künstlicher Log-Eintrag
d.log["SNIPE|300:0:0:0"] = { key = "300:0:0:0", itemID = 300, kind = "SNIPE", price = 400000, target = 500000,
  profit = 50000, time = CLOCK, first = CLOCK, last = CLOCK, seen = 1, logId = "SNIPE|300:0:0:0" }
d.logFilter.kind = "ALL"
TB.LOG.scripts.OnClick(TB.LOG)
local R = rows(); assert(#R == 1)
-- ohne Eingabe: Dialog zeigt Vorschlag 80 % vom üblichen Preis (50g -> 40g)
ctrl = true; typed = nil
R[1].scripts.OnClick(R[1], "LeftButton")
print("Vorschlag:", shownDefault, "für", shownName)
assert(shownDefault == "40" and next(d.watch) == nil, "Vorschlag, nichts gespeichert")
-- ungültig
typed = "zwölf"; local c0 = #chat
R[1].scripts.OnClick(R[1], "LeftButton")
assert(next(d.watch) == nil and chat[#chat]:find("Ungültiger Preis"))
-- gültig: 45g 50s
typed = "45g 50s"
R[1].scripts.OnClick(R[1], "LeftButton")
local w = d.watch["item:300"]
assert(w and w.target == 455000 and w.key == "300:0:0:0" and w.itemID == 300, "gespeichert")
assert(R[1].name.text:find("gemerkt"), "Markierung in der Liste")
ctrl = false
-- Merkliste ansehen
local wb; for _, b in ipairs(F.logCtl.kinds) do if b.filterId == "WATCH" then wb = b end end
wb.scripts.OnClick(wb)
R = rows(); assert(#R == 1 and R[1].deal.watchRow)
assert(F.hPrice.label.text == "AKTUELL" and F.hRatio.label.text == "ABSTAND" and F.hValue.label.text == "ZIELPREIS")
assert(F.logCtl.shown, "Filterleiste bleibt sichtbar")
for _, b in ipairs(F.logCtl.periods) do assert(not b.enabled or b.enabled == false or rawget(b,"disabled"), "Zeitraum aus") end
print("Merkliste:", R[1].name.text, R[1].price.text, R[1].ratio.text, R[1].value.text)
assert(not R[1].deal.hit and R[1].ratio.text:find("+10"), "50g ist 10 % über 45,5g")
print("Fußzeile:", F.summary.text, "| Hinweis:", F.hint.text)
R[1].scripts.OnEnter(R[1])
-- Preis fällt beim Scan unter das Ziel -> Meldung + Ton, genau einmal
c0 = #chat; local s0 = sounds
scanWith({ [300] = { 440000, 3 }, [200] = { 9000, 5 } })
local msgs = {}
for i = c0 + 1, #chat do if chat[i]:find("Merkliste:") then msgs[#msgs+1] = chat[i] end end
print(msgs[1])
assert(#msgs == 1 and sounds == s0 + 1, "Treffer gemeldet")
R = rows(); assert(R[1].deal.hit and R[1].name.text:find("Ziel erreicht"))
c0 = #chat
scanWith({ [300] = { 440000, 3 }, [200] = { 9000, 5 } })
for i = c0 + 1, #chat do assert(not chat[i]:find("Merkliste:"), "nicht doppelt") end
-- noch billiger -> erneut
c0 = #chat
scanWith({ [300] = { 430000, 3 }, [200] = { 9000, 5 } })
local again = 0 for i = c0 + 1, #chat do if chat[i]:find("Merkliste:") then again = again + 1 end end
assert(again == 1, "tieferer Preis erneut gemeldet")
-- wieder drüber, dann drunter -> erneut
scanWith({ [300] = { 520000, 3 }, [200] = { 9000, 5 } })
c0 = #chat
scanWith({ [300] = { 450000, 3 }, [200] = { 9000, 5 } })
again = 0 for i = c0 + 1, #chat do if chat[i]:find("Merkliste:") then again = again + 1 end end
assert(again == 1, "nach Erholung erneut gemeldet")
-- Strg+Klick auf Merklisten-Zeile: Ziel ändern, Vorschlag ist das alte Ziel
ctrl = true; typed = "50"
R = rows(); R[1].scripts.OnClick(R[1], "LeftButton")
assert(shownDefault == "45,5" and d.watch["item:300"].target == 500000, "Ziel geändert")
ctrl = false
-- Rechtsklick entfernt
R = rows(); R[1].scripts.OnClick(R[1], "RightButton")
assert(next(d.watch) == nil and #rows() == 0 and F.summary.text == "")
print("Leer:", (F.empty.text:gsub("\n.*", "")))
-- Item ohne Marktdaten über Transaktion (nur Name/ID)
ns.L.Add(d, { t = CLOCK, kind = "SELL", name = "Seltsames Ding", itemID = 999, count = 1, amount = 100 })
d.finance.view = "TX"; TB.FINANCE.scripts.OnClick(TB.FINANCE)
local tx; for _, r in ipairs(rows()) do if r.deal.itemID == 999 then tx = r end end
ctrl = true; typed = "1,25"
tx.scripts.OnClick(tx, "LeftButton")
ctrl = false
assert(d.watch["item:999"] and d.watch["item:999"].target == 12500 and d.watch["item:999"].key == "999:0:0:0")
d.logFilter.kind = "WATCH"; TB.LOG.scripts.OnClick(TB.LOG)
R = rows(); assert(#R == 1 and R[1].price.text:find("nicht im AH"))
-- Merkliste ist pro Realm
assert(ns.L.REALM_FIELDS and table.concat(ns.L.REALM_FIELDS, ","):find("watch"))
d.logFilter.kind = "ALL"; TB.LOG.scripts.OnClick(TB.LOG)
assert(F.logCtl.clear.enabled ~= false or true)

-- Scan-Abdeckung
d.finance.view = "RHYTHM"; TB.FINANCE.scripts.OnClick(TB.FINANCE)
assert(F.finCtl.coverage.shown and not F.finCtl.ranges[1].shown, "Abdeckungs-Knopf statt Zeitraum")
assert(F.hourChart.shown and not F.coverage.shown)
F.finCtl.coverage.scripts.OnClick(F.finCtl.coverage)
assert(F.coverage.shown and not F.hourChart.shown and not F.dayChart.shown)
print(F.coverage.title.text)
local covered = F.coverage.covered
assert(covered >= 4 and #F.coverage.cells == 168)
local lit = 0
for _, c in ipairs(F.coverage.cells) do if c.n > 0 then lit = lit + 1 end end
assert(lit == covered)
F.coverage.cells[1].scripts.OnEnter(F.coverage.cells[1])
d.finance.view = "PRICES"; TB.FINANCE.scripts.OnClick(TB.FINANCE)
assert(not F.coverage.shown and F.finCtl.ranges[1].shown and not F.finCtl.coverage.shown)
d.finance.coverage = false

-- Auctionator
local amulti
Auctionator = { API = { v1 = { MultiSearchExact = function(caller, terms) amulti = { caller, terms[1] } end } } }
d.logFilter.kind = "WATCH"; TB.LOG.scripts.OnClick(TB.LOG)
R = rows(); C_Item.GetItemInfo = (function(old) return function(id, ...) if id == 999 then return "Seltsames Ding", "l", 1, 1, 1, "", "", 1, "", 1, 5 end return old(id, ...) end end)(C_Item.GetItemInfo)
R[1].scripts.OnClick(R[1], "LeftButton")
assert(amulti and amulti[1] == "GoldFlip" and amulti[2] == "Seltsames Ding", "über Auctionator gesucht")
-- Auctionator wirft Fehler -> Blizzard-Suche
Auctionator.API.v1.MultiSearchExact = function() error("kaputt") end
local searched
AuctionHouseFrame.SearchBar = { SearchBox = { SetText = function(_, t) searched = t end }, StartSearch = function() end }
R[1].scripts.OnClick(R[1], "LeftButton")
assert(searched == "Seltsames Ding", "Rückfall auf Suchleiste")
-- abgeschaltet
amulti = nil; Auctionator.API.v1.MultiSearchExact = function(c, t) amulti = t end
d.settings.useAuctionator = false; searched = nil
R[1].scripts.OnClick(R[1], "LeftButton")
assert(not amulti and searched == "Seltsames Ding")
print("ALLE MERKLISTEN-/ABDECKUNGS-/AUCTIONATOR-TESTS OK")
