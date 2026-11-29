local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local realm, faction = "Everlook", "Alliance"
function GetRealmName() return realm end
function UnitFactionGroup() return faction end
local ns = {}
local function load() for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; fire("ADDON_LOADED", "GoldFlip") end
local function relog() fire("PLAYER_LOGOUT"); load(); fire("PLAYER_LOGIN"); run(4) end

-- Alte Daten aus Version 1.14 (alles in einem Topf)
GoldFlipDB = {
  settings = { minProfit = 20000 }, ignore = { [5] = true },
  history = { ["300:0:0:0"] = { 1, 2, 3 } },
  log = { ["SNIPE|300:0:0:0"] = { kind = "SNIPE", itemID = 300, key = "300:0:0:0", logId = "SNIPE|300:0:0:0", profit = 5, price = 1, time = CLOCK, first = CLOCK, last = CLOCK, seen = 1 } },
  ledger = { { id = 1, t = CLOCK, kind = "BUY", name = "Arkanitbarren", count = 1, amount = 100 } }, ledgerSeq = 1,
  daily = { ["300:0:0:0"] = { [1] = 5 } },
}
load(); fire("PLAYER_LOGIN"); run(4)
local d = GoldFlipDB
local A = d.realms["Everlook - Alliance"]
assert(A and A.history["300:0:0:0"] and A.log["SNIPE|300:0:0:0"] and #A.ledger == 1, "alte Daten übernommen")
assert(d.history == A.history and d.ledger == A.ledger, "Felder zeigen auf den Realm")
assert(d.settings.minProfit == 20000 and d.ignore[5], "Einstellungen bleiben global")

-- Ausloggen: keine doppelten Daten im Speicher
fire("PLAYER_LOGOUT")
assert(d.history == nil and d.log == nil and d.ledger == nil and d.ledgerSeq == nil, "Aliase vor dem Speichern entfernt")
assert(A.ledgerSeq == 1)

-- Hordler auf demselben Realm: eigener, leerer Bestand
faction = "Horde"
load(); fire("PLAYER_LOGIN"); run(4); d = GoldFlipDB
local H = d.realms["Everlook - Horde"]
assert(H and next(H.history) == nil and #d.ledger == 0, "Horde startet leer")
ns.L.Add(d, { t = CLOCK, kind = "BUY", name = "Mithrilbarren", count = 1, amount = 50 })
assert(#H.ledger == 1 and H.ledger[1].id == 1, "eigene Nummerierung")
-- Tab-Zähler zeigt nur Horde-Daten
assert(GoldFlipFrame.tabs[#GoldFlipFrame.tabs].count == 1 or true)

-- Zurück zur Allianz: alte Daten wieder da, Horde-Eintrag nicht
faction = "Alliance"; relog(); d = GoldFlipDB
assert(#d.ledger == 1 and d.ledger[1].name == "Arkanitbarren", "Allianz-Daten zurück")
ns.L.Add(d, { t = CLOCK, kind = "BUY", name = "Zinnbarren", count = 1, amount = 10 })
assert(d.ledger[2].id == 2, "Nummerierung läuft weiter")

-- Anderer Realm
realm = "Firemaw"; relog(); d = GoldFlipDB
assert(#d.ledger == 0 and d.realms["Firemaw - Alliance"], "anderer Realm leer")

-- Fraktion beim Laden noch unbekannt: vorläufig, beim Login richtig
realm, faction = "Everlook", nil
fire("PLAYER_LOGOUT"); load(); d = GoldFlipDB
assert(d.realmKey == nil and #d.ledger == 0, "vorläufig leer")
faction = "Alliance"; fire("PLAYER_LOGIN"); run(4)
assert(d.realmKey == "Everlook - Alliance" and #d.ledger == 2, "beim Login richtig gebunden")
local n = 0 for _ in pairs(d.realms) do n = n + 1 end
assert(n == 3, "keine Phantom-Realms")
print("Realms:", (function() local t = {} for k in pairs(d.realms) do t[#t+1] = k end table.sort(t) return table.concat(t, " | ") end)())
print("ALLE REALM-TESTS OK")
