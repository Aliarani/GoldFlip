
function TabsByID(F) local o = {} for _, b in ipairs(F.tabs) do o[b.tab.id] = b end return o end
CLOCK = 1764180000
function time(t) if t then return os.time(t) end return CLOCK end
function date(fmt, t) return os.date(fmt or "%c", t or CLOCK) end
local timers, now = {}, 0
function GetTime() return now end
C_Timer = { After = function(d, fn) timers[#timers+1] = {t = now + d, fn = fn} end }
local function run(dt)
  local upto = now + (dt or 10)
  while true do
    table.sort(timers, function(a,b) return a.t < b.t end)
    local t = timers[1]
    if not t or t.t > upto then break end
    table.remove(timers, 1); now = t.t; t.fn()
  end
  now = upto
end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
tinsert = table.insert
UISpecialFrames, SlashCmdList, StaticPopupDialogs = {}, {}, {}
local popups = 0
function StaticPopup_Show(n) popups = popups + 1; StaticPopupDialogs[n].OnAccept() end
local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat+1] = m end }
ITEM_QUALITY_COLORS = { [0]={hex="a"}, [1]={hex="b"}, [2]={hex="c"}, [3]={hex="d"} }
local sounds = 0
SOUNDKIT = { RAID_WARNING = 8959 }
function PlaySound() sounds = sounds + 1 end

local allFrames = {}
local function newObj()
  local o = { shown = false, scripts = {}, events = {}, enabled = true }
  return setmetatable(o, { __index = function(self, k)
    local M = {
      Show = function(s) s.shown = true; if s.scripts.OnShow then s.scripts.OnShow(s) end end,
      Hide = function(s) s.shown = false end,
      IsShown = function(s) return s.shown end,
      SetScript = function(s, n, f) s.scripts[n] = f end,
      GetScript = function(s, n) return s.scripts[n] end,
      RegisterEvent = function(s, e) s.events[e] = true end,
      UnregisterEvent = function(s, e) s.events[e] = nil end,
      SetText = function(s, t) rawset(s, "text", t) end,
      GetText = function(s) return rawget(s, "text") end,
      GetCenter = function() return 100, 100 end,
      GetEffectiveScale = function() return 1 end,
      SetTexture = function(s, t) rawset(s, "tex", t) end,
      LockHighlight = function(s) rawset(s, "locked", true) end,
      UnlockHighlight = function(s) rawset(s, "locked", false) end,
      Enable = function(s) s.enabled = true end,
      Disable = function(s) s.enabled = false end,
      SetMinMaxValues = function(s, a, b) rawset(s, "min", a); rawset(s, "max", b) end,
      SetValue = function(s, v)
        local mn, mx = rawget(s, "min"), rawget(s, "max")
        if v < mn then v = mn elseif v > mx then v = mx end
        rawset(s, "val", v)
        if s.scripts.OnValueChanged then s.scripts.OnValueChanged(s, v, false) end
      end,
      GetValue = function(s) return rawget(s, "val") end,
      GetMinMaxValues = function(s) return rawget(s, "min"), rawget(s, "max") end,
      GetWidth = function() return 200 end,
      GetHeight = function() return 520 end,
      CreateFontString = function() return newObj() end,
      CreateTexture = function() return newObj() end,
      CreateLine = function() return newObj() end,
    }
    return M[k] or function() end
  end })
end
function CreateFrame(kind, name)
  local f = newObj(); f.kind = kind; allFrames[#allFrames+1] = f
  if name then _G[name] = f end
  return f
end
UIParent, GameTooltip = newObj(), newObj()
Minimap = newObj()
function GetCursorPosition() return 100, 200 end
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
STANDARD_TEXT_FONT = 'Fonts\\FRIZQT__.TTF'
function UnitClass() return 'Magier','MAGE',8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end

Enum = {
  AuctionHouseSortOrder = { Price = 0, Name = 1 },
  AuctionHouseFilter = { UsableOnly = 2, UpgradesOnly = 4, PoorQuality = 6, CommonQuality = 7,
                         UncommonQuality = 8, RareQuality = 9, EpicQuality = 10 },
}
local ITEMS = {
  [100] = {"Leinenstoff", 1, 13}, [200] = {"Grünes Schwert", 2, 5000},
  [300] = {"Arkanitbarren", 1, 0}, [400] = {"Langsames Item", 1, 20000},
  [500] = {"Upgrade-Helm", 2, 10000}, [600] = {"Upgrade-Ring", 3, 4000},
  [700] = {"Teures Upgrade", 3, 1000}, [800] = {"Langsames Upgrade", 2, 8000},
}
local loaded = { [100]=true, [200]=true, [300]=true, [500]=true, [600]=true, [700]=true }
C_Item = {
  GetItemInfo = function(id)
    local it = ITEMS[id]; if not it or not loaded[id] then return nil end
    return it[1], "[l]", it[2], 1,1,"","",1,"",1, it[3]
  end,
  RequestLoadItemDataByID = function(id) C_Timer.After(1, function() loaded[id] = true end) end,
  GetItemIconByID = function(id) return 1000 + id end,
}
local AH = { pages = {}, delivered = 0, results = {}, sent = 0, ready = true }
local function fire(ev, ...) for _, f in ipairs(allFrames) do
  if f.events[ev] and f.scripts.OnEvent then f.scripts.OnEvent(f, ev, ...) end end end
local function deliver()
  AH.delivered = AH.delivered + 1
  for _, r in ipairs(AH.pages[AH.delivered]) do AH.results[#AH.results+1] = r end
  fire(AH.delivered == 1 and "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or "AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
end
C_AuctionHouse = {
  IsThrottledMessageSystemReady = function() return AH.ready end,
  SendBrowseQuery = function(q) AH.lastQuery = q; AH.sent = AH.sent + 1; AH.delivered = 0; AH.results = {}; C_Timer.After(0.3, deliver) end,
  RequestMoreBrowseResults = function() C_Timer.After(0.3, deliver) end,
  HasFullBrowseResults = function() return AH.delivered >= #AH.pages end,
  GetBrowseResults = function() return AH.results end,
}
local function setAH(prices)
  AH.pages = { {}, {} }
  local ids = {} for id in pairs(prices) do ids[#ids+1] = id end table.sort(ids)
  for i, id in ipairs(ids) do
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = id, itemLevel = id >= 500 and 20 or 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = prices[id], totalQuantity = 5 })
  end
end
local function visible()
  local out = {}
  for _, f in ipairs(allFrames) do local dl = rawget(f, "deal"); if type(dl)=="table" and f.shown then out[#out+1] = dl end end
  table.sort(out, function(a, b) return (a.profit or -a.ratio) > (b.profit or -b.ratio) end)
  return out
end
local function tabs() local o = {} for _, f in ipairs(allFrames) do if rawget(f, "tab") then o[#o+1] = f end end return o end
local function sliders() local o = {} for _, f in ipairs(allFrames) do if rawget(f, "opts") then o[rawget(f,"opts").label] = f end end return o end
local function buttonByText(pat) for _, f in ipairs(allFrames) do local t = rawget(f, "text"); if f.kind=="Button" and type(t)=="string" and t:find(pat) then return f end end end

-- Laden
local ns = {}
assert(loadfile(arg[1] .. "/Theme.lua"))("GoldFlip", ns)
assert(loadfile(arg[1] .. "/Specs.lua"))("GoldFlip", ns)
assert(loadfile(arg[1] .. "/Ledger.lua"))("GoldFlip", ns)
-- GoldFlip.lua und die Dateien danach in TOC-Reihenfolge (dieser Test hat eigene Stubs)
local main
do
  local chunks, started = {}, false
  for line in io.lines(arg[1] .. "/GoldFlip.toc") do
    local f = string.match(line, "^([%w_]+)%.lua%s*$")
    if f == "GoldFlip" then started = true end
    if f and started then chunks[#chunks + 1] = assert(loadfile(arg[1] .. "/" .. f .. ".lua")) end
  end
  main = function(...) for _, c in ipairs(chunks) do c(...) end end
end
local function chunk() main("GoldFlip", ns) end
chunk(); ns.Market.Prices.GAP = 0; fire("ADDON_LOADED", "GoldFlip")
local d = GoldFlipDB
assert(GoldFlipSettingsFrame, "Einstellungs-Panel fehlt")

-- Vor AH: Scan-Button gesperrt
local scanBtn = GoldFlipFrame.scanBtn
assert(scanBtn.enabled == false, "Scan-Button ohne AH muss gesperrt sein")

-- AH öffnen: AH-Button, Auto-Öffnen
AuctionHouseFrame = CreateFrame("Frame", nil)
AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
assert(GoldFlipFrame.shown, "Auto-Öffnen")
assert(scanBtn.enabled and scanBtn.text == "Markt scannen")
local ahb = buttonByText("^GoldFlip$")
assert(ahb, "AH-Button fehlt")
ahb.scripts.OnClick(ahb); assert(not GoldFlipFrame.shown); ahb.scripts.OnClick(ahb); assert(GoldFlipFrame.shown)
fire("AUCTION_HOUSE_SHOW"); assert(#(function() local n={} for _,f in ipairs(allFrames) do if rawget(f,"text")=="GoldFlip" and f.kind=="Button" then n[#n+1]=f end end return n end)() == 1, "AH-Button nur einmal")

-- Markt-Scans per Button
for i = 1, 3 do setAH({ [100]=20, [200]=8000, [300]=500000 + i*1000, [400]=30000 }); scanBtn.scripts.OnClick(scanBtn)
  assert(scanBtn.enabled == false and scanBtn.text == "Scan läuft ...", "Button während Scan gesperrt"); run() end
assert(scanBtn.enabled)
loaded[400] = nil
setAH({ [100]=20, [200]=3000, [300]=200000, [400]=15000 }); scanBtn.scripts.OnClick(scanBtn); run()
print(chat[#chat])
local soundsAfterScan = sounds
assert(soundsAfterScan == 1, "genau 1 Alarm (Arkanit) erwartet, bekam " .. sounds)

-- Tabs per Klick
local T = tabs()
T[1].scripts.OnClick(T[1]); local v = visible()
assert(#v == 2 and v[1].kind == "SNIPE" and v[1].itemID == 300)
assert(T[1].active and not T[2].active)
T[2].scripts.OnClick(T[2]); v = visible(); assert(#v == 2 and v[1].kind == "VENDOR")
print("Tabs:", T[1].tabLabel, T[1].count, T[2].tabLabel, T[2].count, T[4].tabLabel, T[4].count)
-- Icons
for _, f in ipairs(allFrames) do local dl = rawget(f,"deal"); if type(dl)=="table" and f.shown then assert(rawget(f.icon,"tex") == 1000 + dl.itemID) end end

-- Einstellungs-Panel öffnen
local gear = GoldFlipFrame.gearBtn
gear.scripts.OnClick(gear); assert(GoldFlipSettingsFrame.shown)
local S = sliders()
local n = 0 for _ in pairs(S) do n = n + 1 end
assert(n == 14, "14 Regler erwartet, bekam " .. n)
-- Regler spiegeln Einstellungen
assert(S["Mindestgewinn"].valueText.text == "1 g" and S["Rabatt zum üblichen Preis"].valueText.text == "mind. 30 %")
assert(S["Höchstpreis (× Händlerpreis)"].valueText.text == "2 x" and S["Großer-Deal-Meldung ab"].valueText.text == "5 g")
print("Wertanzeige:", S["Preisgrenze"].valueText.text, "|", S["Vendor-Flips anzeigen ab"].valueText.text)
assert(S["Preisgrenze"].valueText.text == "keine")

-- Live-Filter: Vendor-Mindestgewinn auf 30s -> nur noch Item 400 (50s)
S["Vendor-Flips anzeigen ab"]:SetActual(2500); run(1)
assert(d.settings.minVendorProfit == 2500)
T[2].scripts.OnClick(T[2]); v = visible(); assert(#v == 1 and v[1].itemID == 400, "Live-Filter Vendor")
assert(sounds == soundsAfterScan, "Regler dürfen keinen Alarm auslösen")
-- Snipe-Rabatt 70% -> Arkanit (60% unter Median) fällt raus
S["Rabatt zum üblichen Preis"]:SetActual(70); run(1)
T[1].scripts.OnClick(T[1]); v = visible(); for _, x in ipairs(v) do assert(x.itemID ~= 300) end
S["Rabatt zum üblichen Preis"]:SetActual(30); run(1)
-- Samples auf 5 -> keine Snipes (nur 3 frühere Scans)
S["Benötigte frühere Scans"]:SetActual(5); run(1); T[1].scripts.OnClick(T[1]); assert(#visible() == 0)
S["Benötigte frühere Scans"]:SetActual(3); run(1); assert(#visible() == 2)
-- Mausrad + Rundung
local HF = S["Höchstpreis (× Händlerpreis)"]
HF.slider.scripts.OnMouseWheel(HF.slider, 1)
assert(d.settings.upgradeFactor == 3, "Mausrad: nächste Stufe")
HF.minus.scripts.OnClick(HF.minus)
assert(d.settings.upgradeFactor == 2, "Minus-Knopf")
HF:SetActual(1.37)
assert(d.settings.upgradeFactor == 1.25, "nächste Stufe, bekam " .. d.settings.upgradeFactor)
HF:SetActual(2)

-- Snipes/Vendor überleben den Upgrade-Scan
T[1].scripts.OnClick(T[1]); assert(#visible() == 2)

-- Rechtsklick ignorieren, Button zurückholen
local row; for _, f in ipairs(allFrames) do local dl = rawget(f,"deal"); if type(dl)=="table" and f.shown and dl.itemID==300 then row = f end end
row.scripts.OnClick(row, "RightButton"); assert(#visible() == 1 and d.ignore[300])
GoldFlipSettingsFrame:Sync()
local ub = GoldFlipSettingsFrame.unignoreBtn
assert(ub.enabled and ub.text:find("%(1%)"), "Zurückholen-Button zeigt Anzahl")
ub.scripts.OnClick(ub); assert(#visible() == 2, "zurückgeholt ohne neuen Scan"); assert(ub.enabled == false)

-- Auto-Öffnen umschalten
local ab = GoldFlipSettingsFrame.autoToggle; ab.scripts.OnClick(ab)
assert(d.settings.autoShow == false and ab.on == false)
GoldFlipFrame:Hide(); fire("AUCTION_HOUSE_SHOW"); assert(not GoldFlipFrame.shown, "Auto-Öffnen aus")
ab.scripts.OnClick(ab); assert(d.settings.autoShow)

-- Standardwerte
S["Mindestgewinn"]:SetActual(500000); S["Großer-Deal-Meldung ab"]:SetActual(0)
assert(d.settings.minProfit == 500000 and d.settings.alertProfit == 0)
local def = GoldFlipSettingsFrame.defaultsBtn; def.scripts.OnClick(def)
assert(d.settings.minProfit == 10000 and d.settings.alertProfit == 50000 and S["Mindestgewinn"].valueText.text == "1 g")
-- Voreinstellungen
local pre = GoldFlipSettingsFrame.presets
assert(pre[2].active, "Ausgewogen = Standard")
pre[1].scripts.OnClick(pre[1])
assert(d.settings.discount == 0.40 and d.settings.minSamples == 5 and pre[1].active and not pre[2].active)
pre[2].scripts.OnClick(pre[2])
-- Seiten
local SF = GoldFlipSettingsFrame
for _, b in ipairs(SF.navs) do b.scripts.OnClick(b); assert(SF.current.id == b.pageId and b.active) end
SF.navs[1].scripts.OnClick(SF.navs[1])
-- Seite zurücksetzen
S["Vendor-Flips anzeigen ab"]:SetActual(5000)
SF.pageReset.scripts.OnClick(SF.pageReset)
assert(d.settings.minVendorProfit == 100, "Seite zurückgesetzt")

-- Verlauf löschen mit Popup
local rb = buttonByText("Verlauf löschen"); rb.scripts.OnClick(rb)
assert(popups == 1 and next(d.history) == nil)
T[1].scripts.OnClick(T[1]); assert(#visible() == 0, "nach Löschen keine Snipes")
T[2].scripts.OnClick(T[2]); assert(#visible() >= 1, "Vendor bleibt")

-- Tooltips in allen Tabs + Linksklick
T[4].scripts.OnClick(T[4])
for _, f in ipairs(allFrames) do if type(rawget(f,"deal"))=="table" and f.shown then f.scripts.OnEnter(f); f.scripts.OnClick(f, "LeftButton") end end
for _, h in pairs(S) do if h.scripts.OnEnter then h.scripts.OnEnter(h); h.slider.scripts.OnEnter(h.slider) end end

-- AH schließen: Scan bricht ab, Button gesperrt
setAH({ [100] = 20 }); scanBtn.scripts.OnClick(scanBtn); fire("AUCTION_HOUSE_CLOSED"); run(100)
assert(scanBtn.enabled == false and scanBtn.text ~= "Scan läuft ...")

-- Slash-Befehle
for _, c in ipairs({"", "", "config", "scan", "upgrades", "quatsch"}) do SlashCmdList.GOLDFLIP(c) end

-- Alte DB laden
GoldFlipDB = { settings = { minProfit = 1 }, history = {} }
chunk(); ns.Market.Prices.GAP = 0; fire("ADDON_LOADED", "GoldFlip")
assert(GoldFlipDB.settings.alertProfit == 50000 and type(GoldFlipDB.ignore) == "table")
print("ALLE TESTS OK")
