-- Lua-Schnittstelle für andere Addons (GoldFlipAPI.v1: GetPrice, GetDeal, GetSellSuggestion, GetRhythm,
-- GetUpgrade, RegisterCallback) und der feine Regler "Vendor-Flips anzeigen ab" (Kupfer, Silber, Gold).
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function GetInventoryItemLink() return nil end
Enum.ItemClass = { Weapon = 2, Armor = 4 }
-- 500 Handelsware (Händler zahlt 50s), 600 Rüstung für Upgrades
local DB = {
  [500] = { "Thoriumbarren", 5000, "", 7, 0 },
  [600] = { "Brustplatte der Probe", 20000, "INVTYPE_CHEST", 4, 4, { ITEM_MOD_STAMINA_SHORT = 20, ITEM_MOD_SPELL_POWER_SHORT = 10 } },
}
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id)
  if type(id) == "string" then id = tonumber(string.match(id, "item:(%d+)")) end
  local x = DB[id]; if not x then return oldInfo(id) end
  return x[1], "|cff1eff00|Hitem:" .. id .. "|h[" .. x[1] .. "]|h|r", 2, 50, 45, "", "", 20, x[3], 0, x[2]
end
C_Item.GetItemInfoInstant = function(v)
  local id = type(v) == "number" and v or tonumber(string.match(v, "item:(%d+)"))
  local x = DB[id]; if not x then return nil end
  return id, "", "", x[3], 0, x[4], x[5]
end
C_Item.GetItemStats = function(link)
  local id = tonumber(string.match(link, "item:(%d+)"))
  local x = DB[id]; if not (x and x[6]) then return {} end
  local c = {} for k, v in pairs(x[6]) do c[k] = v end
  return c
end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; ns.Market.Prices.GAP = 0 -- jeder Scan zählt voll (wie bis 1.34)
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(8)
local d = GoldFlipDB
local api = GoldFlipAPI.v1
assert(api.GetPrice(500) == nil, "ohne Scan keine Daten")

-- Rückruf nach jedem Scan
local events = {}
local function cb(ev, mode, kind) events[#events + 1] = ev .. "/" .. mode .. "/" .. kind end
assert(api.RegisterCallback(cb) and api.RegisterCallback(cb), "doppelt anmelden schadet nicht")
assert(api.RegisterCallback("kein Rückruf") == false)

AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local function scanWith(price, qty)
  AH.pages = { { { itemKey = { itemID = 500, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = price, totalQuantity = qty } } }
  GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10); CLOCK = CLOCK + 3600
end
for _ = 1, 4 do scanWith(8000, 20) end
scanWith(4000, 15) -- jetzt unter dem Händlerpreis (50s): Vendor-Flip mit 10s Gewinn
assert(#events == 5 and events[1] == "SCAN_FINISHED/market/browse", "Rückruf je Scan, einmal: " .. table.concat(events, ","))

-- GetPrice
local p = api.GetPrice(500)
assert(p and p.itemID == 500 and p.price == 4000 and p.quantity == 15 and p.median == 8000 and p.samples == 5 and p.live, "Preis und Median")
assert(api.GetPrice("|cffffffff|Hitem:500::::::::|h[Thoriumbarren]|h|r").price == 4000, "auch per Item-Link")
assert(api.GetPrice(p.key).price == 4000, "auch per Schlüssel")
assert(api.GetPrice(99999) == nil, "unbekanntes Item")

-- GetDeal
local deal = api.GetDeal(500)
assert(deal and deal.vendor and deal.vendor.profit == 1000 and deal.vendor.target == 5000, "Vendor-Flip erkannt")
assert(api.GetDeal(99999) == nil)

-- GetSellSuggestion: Markt gerade billig -> üblicher Preis; mit Einkaufspreis Mindestpreis und Gewinn
local sug = api.GetSellSuggestion(500)
assert(sug and sug.price == 8000 and sug.reason == "marketLow" and sug.note, "Vorschlag: üblicher Preis")
sug = api.GetSellSuggestion(500, 9000)
assert(sug.reason == "floor" and sug.price > 9000 and sug.profit >= 0 and sug.profit < 2, "Mindestpreis über dem Einkauf")
sug = api.GetSellSuggestion(500, 2000)
assert(sug.reason == "marketLow" and sug.profit > 0, "Gewinn mit Einkaufspreis")

-- GetRhythm: ohne Muster nil
assert(api.GetRhythm(500) == nil)

-- GetUpgrade: Wertung für die Auswahl im Upgrades-Tab
local up = api.GetUpgrade("|cff1eff00|Hitem:600::::::::|h[Brustplatte der Probe]|h|r")
assert(up and up.score > 0 and up.class == "PALADIN" and up.equipped == 0 and up.gain == up.score, "Upgrade-Wertung")
assert(api.GetUpgrade("|cff1eff00|Hitem:500::::::::|h[Thoriumbarren]|h|r") == nil, "kein Ausrüstungsteil")

-- Abmelden
assert(api.UnregisterCallback(cb) and not api.UnregisterCallback(cb))
scanWith(4000, 15)
assert(#events == 5, "abgemeldet: kein weiterer Rückruf")

-- Regler "Vendor-Flips anzeigen ab": 1-99 Kupfer, 1-99 Silber, 1-100 Gold
GoldFlipFrame.gearBtn.scripts.OnClick(GoldFlipFrame.gearBtn)
local S = {} for _, f in ipairs(allFrames) do if rawget(f, "opts") then S[f.opts.label] = f end end
local vs = S["Vendor-Flips anzeigen ab"]
assert(vs, "Regler vorhanden")
local steps = vs.opts.steps
assert(#steps == 1 + 99 + 99 + 100 and steps[2] == 1 and steps[100] == 99 and steps[101] == 100 and steps[199] == 9900
  and steps[200] == 10000 and steps[#steps] == 1000000, "Stufen in Kupfer, Silber, Gold")
assert(vs.opts.fmt(0) == "jeder Gewinn" and vs.opts.fmt(7) == "7 c" and vs.opts.fmt(4500) == "45 s" and vs.opts.fmt(30000) == "3 g")
vs:SetActual(1); run(1)
assert(d.settings.minVendorProfit == 1 and vs.valueText.text == "1 c")
local function vendorDeals() local n = 0 for _, x in ipairs(api.Get("deals").vendor or {}) do n = n + 1 end return n end
assert(api.GetDeal(500).vendor, "10s Gewinn ab 1 Kupfer sichtbar")
vs:SetActual(1500); run(1)
assert(d.settings.minVendorProfit == 1500 and not (api.GetDeal(500) or {}).vendor, "ab 15 Silber ausgeblendet")
vs.plus.scripts.OnClick(vs.plus); run(1)
assert(d.settings.minVendorProfit == 1600, "+ geht einen Silberschritt weiter")
vs:SetActual(9900); vs.plus.scripts.OnClick(vs.plus); run(1)
assert(d.settings.minVendorProfit == 10000, "nach 99 Silber kommt 1 Gold")

-- Im Spiel liefert ein Regler vor dem ersten SetValue 0 (nicht nil), und OnSizeChanged kommt schon
-- beim ersten Anzeigen der Einstellungen, vor Sync. Das darf nicht abstürzen (1.34-Test:
-- "attempt to compare nil with number" in fmt).
local checked = 0
for _, f in ipairs(allFrames) do
  local sl = rawget(f, "opts") and rawget(f, "slider")
  if sl then
    local o = f.opts
    rawset(sl, "val", 0)
    sl.scripts.OnSizeChanged(sl)
    assert(f.valueText.text == o.fmt(o.steps[1]), "Stufe 1 statt nil: " .. o.label)
    rawset(sl, "val", 0); f.minus.scripts.OnClick(f.minus)
    rawset(sl, "val", 0); f.plus.scripts.OnClick(f.plus)
    checked = checked + 1
  end
end
print("Regler mit Wert 0 geprüft:", checked)
assert(checked >= 10, "alle Regler der Einstellungen")
local fresh = ns.T.StepSlider(CreateFrame("Frame", nil), { label = "x", steps = { 5, 10 },
  fmt = function(v) return v .. " Stk." end, get = function() return 5 end, set = function() end })
assert(fresh.slider:GetValue() == 1, "ein neuer Regler steht auf Stufe 1, nicht auf 0")
print("ALLE SCHNITTSTELLEN-TESTS OK")
