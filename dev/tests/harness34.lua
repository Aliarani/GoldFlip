local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 54 end
local equip, bag = {}, {}
function GetInventoryItemLink(_, slot)
  local e = equip[slot]; if not e then return nil end
  return "|cff1eff00|Hitem:" .. e[1] .. "::::::" .. (e[3] or 0) .. ":::54|h[" .. e[2] .. "]|h|r"
end
C_Container = C_Container or {}
C_Container.GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end
C_Container.GetContainerItemInfo = function(b, s)
  local e = b == 0 and bag[s]; if not e then return nil end
  return { itemID = e[1], stackCount = e[3] or 1, hyperlink = "|Hitem:" .. e[1] .. "|h[" .. e[2] .. "]|h" }
end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local d
-- Käufe vor dem Login: Umhang (angezogen), Gürtel (angezogen), Signet (in der Tasche), Erz x5 (Tasche)
fire("ADDON_LOADED", "GoldFlip")
d = GoldFlipDB
ns.L.Add(d, { t = CLOCK - 100, kind = "BUY", name = "Quecksilbriger Umhang des Affen", itemID = 501, count = 1, amount = 27500 })
ns.L.Add(d, { t = CLOCK - 100, kind = "BUY", name = "Gürtel der Ehre", itemID = 502, count = 1, amount = 39000 })
ns.L.Add(d, { t = CLOCK - 100, kind = "BUY", name = "Flammenversengtes Signet", itemID = 503, count = 1, amount = 33900 })
ns.L.Add(d, { t = CLOCK - 100, kind = "BUY", name = "Thoriumerz", itemID = 504, count = 5, amount = 5000 })
equip[15] = { 501, "Quecksilbriger Umhang des Affen", 1017 }
equip[6] = { 502, "Gürtel der Ehre" }
bag[1] = { 503, "Flammenversengtes Signet" }
bag[2] = { 504, "Thoriumerz", 5 }
local function stock() local o = {} for _, r in ipairs(ns.L.OpenStockDetail(d)) do o[r.matchKey] = r.count end return o end
assert(stock()["gürtel der ehre"] == 1)
fire("PLAYER_LOGIN"); run(8)
local S = stock()
assert(not S["quecksilbriger umhang des affen"] and not S["gürtel der ehre"], "angezogene Items raus")
assert(S["flammenversengtes signet"] == 1 and S["thoriumerz"] == 5, "Taschen-Items bleiben")
local msg = table.concat(chat, "\n")
assert(msg:find("Angezogen: Gürtel der Ehre"), "Chatmeldung")
print(chat[#chat])
-- kein Flip-Gewinn, keine Einnahme
local st = ns.L.Compute(d, 0, math.huge)
assert(st.income == 0 and st.realized == 0 and st.sells == 0, "selbst genutzt ist kein Verkauf")
-- erneutes Anlegen-Ereignis: nicht doppelt
local n0 = #d.ledger
fire("PLAYER_EQUIPMENT_CHANGED"); run(3)
assert(#d.ledger == n0, "nicht doppelt verbucht")
-- Signet anziehen (aus der Tasche) -> raus
bag[1] = nil; equip[11] = { 503, "Flammenversengtes Signet" }
fire("PLAYER_EQUIPMENT_CHANGED"); run(3)
assert(not stock()["flammenversengtes signet"], "Signet nach dem Anziehen raus")
-- Ring getragen, aber zweites gekauftes Exemplar liegt in der Tasche: bleibt im Bestand
ns.L.Add(d, { t = CLOCK, kind = "BUY", name = "Flammenversengtes Signet", itemID = 503, count = 1, amount = 30000 })
bag[1] = { 503, "Flammenversengtes Signet" }
fire("PLAYER_EQUIPMENT_CHANGED"); run(3)
assert(stock()["flammenversengtes signet"] == 1, "Kopie in der Tasche bleibt verkaufbar")

-- Verkaufen-Tab: Rechtsklick = selbst genutzt
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); run(3)
local F = GoldFlipFrame
local TB = TabsByID(F)
TB.SELL.scripts.OnClick(TB.SELL); run(1)
local function rows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r end end return o end
local R = rows()
assert(#R == 2, "Signet + Erz im Bestand: " .. #R)
local ore; for _, r in ipairs(R) do if r.deal.matchKey == "thoriumerz" then ore = r end end
ore.scripts.OnEnter(ore)
ore.scripts.OnClick(ore, "RightButton"); run(1)
assert(not stock()["thoriumerz"] and #rows() == 1, "Erz per Rechtsklick raus")
assert(chat[#chat]:find("Thoriumerz x5 aus dem Bestand"), chat[#chat])

-- Finanzen > Transaktionen: Eintrag sichtbar, Rechtsklick holt zurück
d.finance.view = "TX"; d.finance.range = 7
TB.FINANCE.scripts.OnClick(TB.FINANCE); run(1)
local use
for _, r in ipairs(rows()) do if r.deal.kind == "USE" and r.deal.name == "Thoriumerz" then use = r end end
assert(use, "Selbst-genutzt-Eintrag in den Transaktionen")
assert(use.price.text:find("selbst genutzt"), use.price.text)
use.scripts.OnEnter(use)
use.scripts.OnClick(use, "RightButton"); run(1)
assert(stock()["thoriumerz"] == 5, "Löschen holt das Erz zurück in den Bestand")
print("ALLE SELBST-GENUTZT-TESTS OK")
