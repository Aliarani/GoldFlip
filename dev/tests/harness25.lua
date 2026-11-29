-- Rhythmus in eigener Datei: Speichern/Laden über mehrere Sitzungen, Übernahme, Zusammenführen
local DIR, SP = arg[1], arg[2]

local function ser(v, seen)
  seen = seen or {}
  local t = type(v)
  if t == "number" then return string.format("%.17g", v)
  elseif t == "string" then return string.format("%q", v)
  elseif t == "boolean" then return tostring(v)
  elseif t == "table" then
    assert(not seen[v], "Zyklus in den gespeicherten Daten")
    seen[v] = true
    local parts = {}
    for k, x in pairs(v) do parts[#parts + 1] = "[" .. ser(k, seen) .. "]=" .. ser(x, seen) end
    seen[v] = nil
    return "{" .. table.concat(parts, ",") .. "}"
  end
  error("nicht speicherbar: " .. t)
end
local function des(str) if not str then return nil end return load("return " .. str)() end

local CLOCK0 = 1764180000
local chatAll
-- Eine Spielsitzung: Dateien laden, einloggen, fn ausführen, ausloggen, Dateien zurückgeben
local function session(opts, fn)
  dofile(SP .. "/stubs.lua")
  CLOCK = opts.clock or CLOCK0
  function UnitClass() return "Magier", "MAGE", 8 end
  function UnitLevel() return 60 end
  function GetInventoryItemLink() return nil end
  function GetRealmName() return opts.realm or "Everlook" end
  function UnitFactionGroup() return opts.faction, opts.faction end
  C_AddOns = { IsAddOnLoaded = function(n) return n == "GoldFlip_Rhythmus" and opts.addon or false end }
  C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 1, 7, 0 end -- Handwerkswaren
  GoldFlipDB = des(opts.main)
  GoldFlipRhythmDB = opts.addon and des(opts.rhythm) or nil
  local ns = {}
  for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(DIR .. "/" .. f .. ".lua"))("GoldFlip", ns) end
  fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(6)
  chatAll = chat
  if fn then fn(ns, GoldFlipDB, GoldFlipFrame) end
  fire("PLAYER_LOGOUT")
  local main = ser(GoldFlipDB)
  local rh = opts.addon and GoldFlipRhythmDB and ser(GoldFlipRhythmDB) or opts.rhythm
  return main, rh, chat
end
local function said(chat, pat) for _, l in ipairs(chat) do if l:find(pat) then return l end end end


-- Spielstand von vor 1.15: alles noch als Altdaten beiseitegelegt, nie zugeordnet
local legacyMain = ser({ realmMigrated = true, settings = {},
  legacy = { history = { ["300:0:0:0"] = { 1, 2, 3 } }, log = { ["SNIPE|300:0:0:0"] = { kind = "SNIPE", itemID = 300, key = "300:0:0:0", profit = 5, time = CLOCK0 } },
             ledger = { { id = 1, t = CLOCK0, kind = "BUY", name = "Arkanitbarren", itemID = 300, count = 1, amount = 100 } }, ledgerSeq = 1 } })

-- 1) Fraktion nicht abfragbar (wie bei dir): trotzdem wird ein Ordner angelegt und gespeichert
local m1, r1, chat1 = session({ main = legacyMain, faction = nil, addon = false }, function(ns, d)
  assert(d.realmKey == "Everlook", "Ordner ohne Fraktion: " .. tostring(d.realmKey))
  assert(#d.history["300:0:0:0"] == 3 and #d.ledger == 1, "Altdaten zurück")
  ns.L.Add(d, { t = CLOCK0 + 10, kind = "BUY", name = "Weicher buschiger Schweif", itemID = 4582, count = 5, amount = 500 })
  d.history["101:0:0:0"] = { 7 }
  ns.L.RecordCoverage(d, CLOCK0)
  SlashCmdList.GOLDFLIP("daten")
end)
for _, l in ipairs(chat1) do if l:find("Datenstand") or l:find("Realm laut") or l:find("Gespeicherte") then print(l) end end
local M1 = des(m1)
assert(M1.realms.Everlook and M1.legacy == nil, "gespeichert, Altdaten zugeordnet")
-- 2) nächste Sitzung: alles noch da
local m2 = session({ main = m1, faction = nil, addon = false }, function(ns, d)
  assert(#d.ledger == 2 and d.history["101:0:0:0"] and select(2, ns.L.Coverage(d)) == 1, "nach Neuladen erhalten")
end)
-- 3) später doch mit Fraktion: derselbe Ordner wird übernommen, nicht leer neu angelegt
local m3 = session({ main = m2, faction = "Alliance", addon = false }, function(ns, d)
  assert(d.realmKey == "Everlook - Alliance" and #d.ledger == 2 and select(2, ns.L.Coverage(d)) == 1, "übernommen")
end)
local M3 = des(m3)
assert(M3.realms["Everlook - Alliance"] and not M3.realms.Everlook)
-- 4) und wieder ohne Fraktion: der vorhandene Fraktions-Ordner wird weiterbenutzt
session({ main = m3, faction = nil, addon = false }, function(ns, d)
  assert(d.realmKey == "Everlook - Alliance" and #d.ledger == 2, "weiterbenutzt")
end)
-- 5) weder Realm noch Fraktion: "Standard"
local m5 = session({ main = nil, faction = nil, realm = "", addon = false }, function(ns, d)
  assert(d.realmKey == "Standard")
  ns.L.Add(d, { t = CLOCK0, kind = "SELL", name = "X", itemID = 1, count = 1, amount = 1 })
end)
session({ main = m5, faction = nil, realm = "", addon = false }, function(ns, d) assert(#d.ledger == 1) end)
print("ALLE SPEICHER-TESTS OHNE FRAKTION OK")
