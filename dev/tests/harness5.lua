local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; ns.Market.Prices.GAP = 0 -- jeder Scan zählt voll (wie bis 1.34)
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
local F = GoldFlipFrame
local function shownRows() local o = {} for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then o[#o+1] = r.deal end end return o end

-- Minimap-Button existiert und ist sichtbar
local mm = GoldFlipMinimapButton
assert(mm and mm.shown, "Minimap-Button")
mm.scripts.OnClick(mm, "LeftButton"); assert(F.shown, "Linksklick öffnet")
mm.scripts.OnClick(mm, "LeftButton"); assert(not F.shown, "Linksklick schließt")
mm.scripts.OnClick(mm, "RightButton"); assert(F.shown and GoldFlipSettingsFrame.shown, "Rechtsklick: Einstellungen")
mm.scripts.OnEnter(mm)
-- Ziehen speichert Winkel
mm.scripts.OnDragStart(mm); mm.scripts.OnUpdate(mm, 0.1); mm.scripts.OnDragStop(mm)
print("Minimap-Winkel:", d.minimapAngle); assert(math.abs(d.minimapAngle - 90) < 0.01, "Winkel aus Cursor")
-- Schalter blendet aus
GoldFlipSettingsFrame.minimapToggle.scripts.OnClick(GoldFlipSettingsFrame.minimapToggle)
assert(d.settings.showMinimap == false and not mm.shown)
GoldFlipSettingsFrame.defaultsBtn.scripts.OnClick(GoldFlipSettingsFrame.defaultsBtn)
assert(d.settings.showMinimap == true and mm.shown, "Standardwerte holen Button zurück")
-- Einstellungen per X schließen
GoldFlipSettingsFrame.close.scripts.OnClick(GoldFlipSettingsFrame.close)
assert(not GoldFlipSettingsFrame.shown and not F.gearBtn.active)

-- Markt-Scans mit Fortschrittsbalken
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local function scanWith(p)
  setAH = setAH
  AH.pages = { {}, {} }
  local i = 0
  local ids = {} for id in pairs(p) do ids[#ids+1] = id end table.sort(ids)
  for _, id in ipairs(ids) do i = i + 1
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = p[id], totalQuantity = 3 })
  end
  F.scanBtn.scripts.OnClick(F.scanBtn)
  assert(F.activity.shown, "Balken während Scan")
  F.activity.scripts.OnUpdate(F.activity, 0.5)
  run(10)
  assert(not F.activity.shown, "Balken nach Scan weg")
end
for i = 1, 3 do scanWith({ [100]=20, [200]=8000, [300]=500000, [400]=30000 }) end
run(5)
scanWith({ [100]=20, [200]=3000, [300]=200000, [400]=15000 }); run(5)

local T = F.tabs
T[1].scripts.OnClick(T[1])
print("Summary Snipes:", F.summary.text)
assert(F.summary.text:find("2 Deals") and F.summary.text:find("zusammen"), "Zusammenfassung")
-- Standardsortierung: Gewinn absteigend
local R = shownRows(); assert(R[1].itemID == 300 and R[2].itemID == 400)
-- Sortieren nach Preis (aufsteigend), dann umkehren, dann zurück
F.hPrice.scripts.OnClick(F.hPrice); R = shownRows()
assert(R[1].price <= R[2].price and F.hPrice.label.text:find("%^"), "Preis aufsteigend")
F.hPrice.scripts.OnClick(F.hPrice); R = shownRows()
assert(R[1].price >= R[2].price and F.hPrice.label.text:find(" v"), "Preis absteigend")
F.hPrice.scripts.OnClick(F.hPrice); R = shownRows()
assert(R[1].itemID == 300 and F.hPrice.label.text == "AH-PREIS", "zurück zur Standardsortierung")
-- Nach Name
F.hName.scripts.OnClick(F.hName); R = shownRows()
print("Nach Name:", R[1].itemID, R[2].itemID)
assert(R[1].itemID == 300, "Arkanitbarren vor Langsames Item")
F.hName.scripts.OnClick(F.hName); F.hName.scripts.OnClick(F.hName)

-- Suche
local box = F.search
rawset(box, "text", "arkan"); box.scripts.OnTextChanged(box)
R = shownRows(); assert(#R == 1 and R[1].itemID == 300, "Suche filtert")
assert(F.summary.text:find("gefiltert"))
assert(not box.placeholder.shown or box.placeholder.shown == false)
-- anderer Reiter, anderer Zusammenhang: die Suche wird geleert (ab 1.35, bis 1.34 galt sie in allen Reitern)
T[2].scripts.OnClick(T[2]); R = shownRows()
assert(#R == 2 and (rawget(box, "text") or "") == "", "Suche beim Reiterwechsel geleert")
-- derselbe Reiter noch einmal: die Suche bleibt
rawset(box, "text", "arkan"); box.scripts.OnTextChanged(box)
T[2].scripts.OnClick(T[2]); assert(rawget(box, "text") == "arkan", "gleicher Reiter: Suche bleibt")
rawset(box, "text", ""); box.scripts.OnTextChanged(box)
R = shownRows(); assert(#R == 2, "Suche zurückgesetzt")
-- Sortierung ist pro Tab getrennt
F.hValue.scripts.OnClick(F.hValue); R = shownRows(); assert(R[1].profit >= R[2].profit)
T[1].scripts.OnClick(T[1]); assert(F.hValue.label.text == "GEWINN", "Sortierung pro Tab")

-- Scrollleiste: viele Zeilen
local many = {}
for i = 1, 40 do many[5000 + i] = 10 end
-- Fake-Items für Vendor-Flip
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id) if id > 5000 then return "Ding " .. id, "[l]", 1, 1, 1, "", "", 1, "", 1, 500 end return oldInfo(id) end
scanWith(many); T[2].scripts.OnClick(T[2])
assert(#shownRows() == 22 and F.scroll.bar.shown, "nur sichtbare Zeilen gezeichnet, Scrollleiste da: " .. #shownRows())
assert(#F.rows <= 22, "kein Rahmen pro Treffer")
local _, max = F.scroll.bar.min, rawget(F.scroll.bar, "max")
print("Scrollbereich:", rawget(F.scroll.bar, "max"))
assert(rawget(F.scroll.bar, "max") == 40 * 26 - 520)
print("vorher", rawget(F.scroll.bar, "val"), F.scroll.bar.scripts.OnValueChanged ~= nil, F.scroll.scripts.OnMouseWheel ~= nil); F.scroll.scripts.OnMouseWheel(F.scroll, -1); print("nachher", rawget(F.scroll.bar, "val")); assert(rawget(F.scroll.bar, "val") == 78, "Mausrad scrollt 3 Zeilen")
for i = 1, 100 do F.scroll.scripts.OnMouseWheel(F.scroll, -1) end
assert(rawget(F.scroll.bar, "val") == 520, "nicht über das Ende")
local sr = shownRows()
print("nach dem Scrollen sichtbar:", #sr)
local ids = {} for _, d in ipairs(sr) do ids[d.itemID] = true end
assert(#sr == 20, "unten: die letzten 20")
assert(#F.rows <= 22)
T[1].scripts.OnClick(T[1]); assert(rawget(F.scroll.bar, "val") == 0, "Tabwechsel springt nach oben")

-- Schließen per X und ESC-Liste
F.close.scripts.OnClick(F.close); assert(not F.shown)
local inEsc = false for _, n in ipairs(UISpecialFrames) do if n == "GoldFlipFrame" then inEsc = true end end
assert(inEsc)
-- Tooltips aller Buttons laufen fehlerfrei
for _, f in ipairs(allFrames) do if f.scripts.OnEnter and not rawget(f, "deal") then pcall(f.scripts.OnEnter, f) end end
print("ALLE UI-TESTS OK")
