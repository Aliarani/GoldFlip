-- Mehrere gleiche Rechnungen: jede zählt
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local NAMES = { ["Weicher buschiger Schweif"] = 4582, ["Leinenstoff"] = 2589 }
C_Item.GetItemInfoInstant = function(x) if type(x) == "string" then return NAMES[x] end return x end
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  if id == 4582 then return "Weicher buschiger Schweif", "l", 0, 1, 1, "", "", 20, "", 1, 120 end
  return oldInfo(id)
end
local mails = {}
function GetInboxNumItems() return #mails end
function GetInboxHeaderInfo(i) local m = mails[i]
  return nil, nil, "Auktionshaus", "Betreff", m.money or 0, 0, (m.expiry - CLOCK) / 86400 end
function GetInboxInvoiceInfo(i) local m = mails[i]
  return m.type, m.name, "Spieler", m.bid, m.bid, 0, m.cut or 0, 0, 0, 0, m.count end
local money = 1000000
function GetMoney() return money end
local bag = {}
NUM_BAG_SLOTS = 0
C_Container = {
  GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end,
  GetContainerItemInfo = function(b, s) local it = bag[s]; if not it then return nil end
    return { itemID = it[1], stackCount = it[2], hasNoValue = false,
             hyperlink = "|cff9d9d9d|Hitem:" .. it[1] .. "|h[Weicher buschiger Schweif]|h|r" } end,
}
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
local function buys() local n, c, a = 0, 0, 0 for _, e in ipairs(d.ledger) do if e.kind == "BUY" then n = n + 1; c = c + e.count; a = a + e.amount end end return n, c, a end

-- 5 einzelne Auktionen à 1 Stück für je 1s gekauft: 5 identische Briefe, gleichzeitig
local exp = CLOCK + 30 * 86400 - 120
for i = 1, 5 do mails[i] = { type = "buyer", name = "Weicher buschiger Schweif", bid = 100, count = 1, expiry = exp + (i % 2) } end
local c0 = #chat
fire("MAIL_SHOW"); run(1)
local n, c, a = buys()
print("Käufe:", n, "Stück:", c, "Betrag:", a)
assert(n == 5 and c == 5 and a == 500, "alle 5 Briefe erfasst")
local msgs = {} for i = c0 + 1, #chat do msgs[#msgs + 1] = chat[i] end
print(msgs[1]); assert(#msgs == 1 and msgs[1]:find("x5"), "eine zusammengefasste Meldung")
-- erneut lesen, später: keine Doppelung
CLOCK = CLOCK + 600
fire("MAIL_INBOX_UPDATE"); run(1); fire("MAIL_INBOX_UPDATE"); run(1)
assert(select(1, buys()) == 5, "keine Doppelung")
-- zwei Briefe genommen: nichts ändert sich
table.remove(mails, 1); table.remove(mails, 1)
fire("MAIL_INBOX_UPDATE"); run(1)
assert(select(1, buys()) == 5)
-- eine Stunde später nochmal dasselbe gekauft: kommt dazu
CLOCK = CLOCK + 3600
table.insert(mails, { type = "buyer", name = "Weicher buschiger Schweif", bid = 100, count = 1, expiry = CLOCK + 30 * 86400 - 30 })
fire("MAIL_INBOX_UPDATE"); run(1)
assert(select(1, buys()) == 6, "neue Lieferung erfasst")
-- Ablaufzeit schwankt beim Lesen leicht (Rundung): keine Doppelung
CLOCK = CLOCK + 37
for _, m in ipairs(mails) do m.expiry = m.expiry + 7 end
fire("MAIL_INBOX_UPDATE"); run(1)
assert(select(1, buys()) == 6, "Rundung führt nicht zu Doppelungen")

-- Händler: 6 Stück verkaufen (Händlerpreis 1s20c) -> Flip mit 6 x 20c Gewinn
bag = { [1] = { 4582, 6 } }
fire("MERCHANT_SHOW")
bag[1] = nil; money = money + 6 * 120
fire("BAG_UPDATE_DELAYED"); fire("PLAYER_MONEY"); run(1)
local v; for _, e in ipairs(d.ledger) do if e.kind == "VENDOR" then v = e end end
assert(v and v.count == 6 and v.amount == 720, "alle 6 als Vendor-Flip")
fire("MERCHANT_CLOSED")

ns.L.Compute(d, 0, CLOCK + 1)
print("Flip-Gewinn:", v.profit)
assert(v.profit == 120, "Gewinn 6 x 20c")

-- Übergang von alter Version: Briefe noch im Briefkasten, alt nur einmal erfasst
dofile(SP .. "/stubs.lua")
function GetInboxNumItems() return #mails end
function GetInboxHeaderInfo(i) local m = mails[i]
  return nil, nil, "Auktionshaus", "Betreff", m.money or 0, 0, (m.expiry - CLOCK) / 86400 end
function GetInboxInvoiceInfo(i) local m = mails[i]
  return m.type, m.name, "Spieler", m.bid, m.bid, 0, m.cut or 0, 0, 0, 0, m.count end
C_Item.GetItemInfoInstant = function(x) if type(x) == "string" then return NAMES[x] end return x end
local L2 = {}
assert(loadfile(arg[1] .. "/Ledger.lua"))("GoldFlip", L2)
local db2 = { ledger = {}, seenMail = {} }
mails = {}
local e2 = CLOCK + 30 * 86400 - 300
for i = 1, 5 do mails[i] = { type = "buyer", name = "Leinenstoff", bid = 50, count = 1, expiry = e2 } end
db2.seenMail["buyer|Leinenstoff|50|1|" .. math.floor(e2 / 900)] = CLOCK - 100 -- alte Version: einmal erfasst
local added = L2.L.ScanMail(db2)
assert(#added == 4, "nur die 4 fehlenden nachgetragen: " .. #added)
assert(#L2.L.ScanMail(db2) == 0, "danach stabil")
-- Verkäufe genauso
mails = {}
for i = 1, 3 do mails[i] = { type = "seller", name = "Leinenstoff", bid = 100, cut = 5, money = 95, count = 1, expiry = e2 + 5000 } end
assert(#L2.L.ScanMail(db2) == 3, "3 gleiche Verkäufe")
print("ALLE BRIEFKASTEN-MENGEN-TESTS OK")
