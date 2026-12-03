-- Export für die REST-Schnittstelle nur auf Wunsch, Scan-Auswertung in Häppchen (ab 1.34)
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
-- viele Items: jedes dritte Handwerksware (Rhythmus), alle mit Namen und kleinem Händlerpreis
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, (x % 3 == 0) and 7 or 15, 0 end end
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  if type(id) == "number" and id > 10000 then return "Item " .. id, "|cffffffff|Hitem:" .. id .. "|h[Item]|h|r", 1, 20, 10, "", "", 20, "", 0, 5 end
  return oldInfo(id)
end
local ns = {}
local function load() for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; ns.Market.Prices.GAP = 0; fire("ADDON_LOADED", "GoldFlip") end
-- neue Sitzung; die Fenster der vorigen bekommen keine Ereignisse mehr (im Spiel gibt es nur eine)
local function session()
  for _, f in ipairs(allFrames) do f.events = {} end
  load(); fire("PLAYER_LOGIN"); run(6); return GoldFlipDB
end
local function said(pat) for _, l in ipairs(chat) do if l:find(pat) then return l end end end

-- 1) Neu installiert: Export aus, beim Ausloggen entsteht keiner
local d = session()
assert(d.settings.apiExport == false and d.exportOptIn, "Export standardmäßig aus")
fire("PLAYER_LOGOUT")
assert(GoldFlipExport == nil, "kein Export ohne Wunsch")

-- 2) /gf export: sofort und beim Ausloggen mit dem neuesten Stand, aber nur in dieser Sitzung
d = session()
SlashCmdList.GOLDFLIP("export")
assert(type(GoldFlipExport) == "table" and GoldFlipExport.realms[d.realmKey], "/gf export schreibt sofort")
assert(said("Export vorbereitet") and said("Einstellungen > Allgemein > Schnittstelle"), "Hinweis auf den Schalter")
local first = GoldFlipExport.updatedAt
CLOCK = CLOCK + 60
fire("PLAYER_LOGOUT")
assert(type(GoldFlipExport) == "table" and GoldFlipExport.updatedAt > first, "beim Ausloggen neu geschrieben")
d = session()
fire("PLAYER_LOGOUT")
assert(GoldFlipExport == nil, "nächste Sitzung ohne /gf export: alter Export weg")

-- 3) Schalter an: jedes Ausloggen schreibt
d = session()
d.settings.apiExport = true
fire("PLAYER_LOGOUT")
assert(type(GoldFlipExport) == "table", "mit Schalter bei jedem Ausloggen")

-- 4) Spielstand aus 1.33: Schalter stand (als Standard) an, ein Export lag in der Datei: einmalig aus, mit Hinweis
GoldFlipDB.exportOptIn = nil
for i = #chat, 1, -1 do chat[i] = nil end
d = session()
assert(d.settings.apiExport == false and said("REST%-Schnittstelle ist jetzt aus"), "einmalig ausgeschaltet, mit Hinweis")
d.settings.apiExport = true
fire("PLAYER_LOGOUT")
d = session()
assert(d.settings.apiExport == true, "eigene Wahl bleibt danach erhalten")
d.settings.apiExport = false

-- 5) Großer Scan: Auswertung in Häppchen
local F = GoldFlipFrame
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
d.settings.useReplicate = false
local N = 5000
local function pages(shift)
  local p1, p2 = {}, {}
  for i = 1, N do
    local r = { itemKey = { itemID = 10000 + i, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 },
                minPrice = 1000 + (i % 50) * 10 + shift, totalQuantity = 1 + i % 5 }
    if i % 2 == 0 then p1[#p1 + 1] = r else p2[#p2 + 1] = r end
  end
  return { p1, p2 }
end
-- Häppchen für das nächste Bild festhalten, um den Zwischenstand zu prüfen
local held, holding = {}, true
local after = C_Timer.After
C_Timer.After = function(dt, fn) if holding and dt == 0 then held[#held + 1] = fn else after(dt, fn) end end
local function release() while #held > 0 do table.remove(held, 1)() end end
local function count(n) local c = 0 for _, h in pairs(d.history) do if #h == n then c = c + 1 end end return c end

AH.pages = pages(0)
local scanDay = ns.L.Day(CLOCK)
F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
print("Zwischenstand:", F.status.text)
assert(#held == 1 and count(1) == 2000, "erstes Häppchen 2000 Items, der Rest folgt im nächsten Bild")
assert(F.status.text:find("Werte den Scan aus") and F.status.text:find("40 %%"), F.status.text)
-- ungerade Item-IDs kamen auf der zweiten Seite: noch nicht in der Ergebnisliste (dort steht noch
-- der Zwischenstand nach Seite 1), auch nicht als Tagespreis
assert(GoldFlipAPI.v1.GetPrice(10001) == nil, "Ergebnisliste erst am Ende ausgetauscht")
CLOCK = CLOCK + 86400 -- auch wenn das nächste Häppchen erst nach Mitternacht dran ist
release()
assert(count(1) == N and F.status.text:find(N .. " Items gescannt"), F.status.text)
local p = GoldFlipAPI.v1.GetPrice(10001)
assert(p.live and p.price == 1010, "Ergebnisliste vollständig")
for _, h in pairs(d.daily) do for day in pairs(h) do assert(day == scanDay, "alle Häppchen mit derselben Scan-Zeit") end end
assert(d.lastScanAt == CLOCK - 86400, "Scan-Zeit vom Scan-Ende")

-- 6) Neuer Scan, während die Auswertung noch läuft: erst fertig speichern, dann scannen
CLOCK = CLOCK + 3600
AH.pages = pages(5)
F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
assert(#held == 1 and count(2) == 2000, "zweiter Scan halb gespeichert")
AH.pages = pages(9)
F.scanBtn.scripts.OnClick(F.scanBtn)
assert(count(2) == N, "vor dem dritten Scan fertig gespeichert")
release()
assert(count(2) == N and count(3) == 0, "das alte Häppchen tut danach nichts mehr")
run(10)
assert(#held == 1 and count(3) == 2000, "dritter Scan: erstes Häppchen")

-- 7) Ausloggen mitten in der Auswertung: alles gespeichert
fire("PLAYER_LOGOUT")
holding = false
held = {}
d = session()
F = GoldFlipFrame
assert(count(3) == N, "nach dem Ausloggen vollständig da")

-- 8) Mit Zeitmessung: höchstens etwa 8 ms je Bild
local ms = 0
debugprofilestop = function() ms = ms + 3; return ms end -- jeder Blick auf die Uhr: 3 ms später
holding = true
fire("AUCTION_HOUSE_SHOW")
CLOCK = CLOCK + 3600
AH.pages = pages(13)
F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
assert(#held == 1 and count(4) == 750, "drei Schritte zu 250 Items, dann ist die Zeit um: " .. count(4))
release()
assert(count(4) == N, "der Rest in weiteren Bildern")
debugprofilestop = nil
holding = false
print("ALLE EXPORT-/HÄPPCHEN-TESTS OK")
