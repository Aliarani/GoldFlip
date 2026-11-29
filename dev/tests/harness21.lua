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
  function GetRealmName() return "Everlook" end
  function UnitFactionGroup() return "Alliance", "Allianz" end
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

-- Daten im neuen Modell (ab 1.30) als Tabellen in der Hauptdatei (wie vor dem Umzug in die eigene Datei)
local KEY = "Everlook - Alliance"
local function newMain(n)
  local season, cov = {}, { last = CLOCK0 }
  for id = 1, n or 300 do
    local s = { v = 2, all = { n = 12, p = 1000 + id + 0.123456789, q = 40.987654321 }, h = {}, w = {}, lv = {}, last = CLOCK0 }
    for h = 0, 23 do s.h[h] = { n = 3, s = (h % 6) / 20 - 0.1, ss = 0.0123456, qs = 0.5 } end
    for w = 0, 6 do s.w[w] = { n = 2, s = w / 30 - 0.1, ss = 0.004, qs = 0.1 } end
    for d = 1, 3 do s.lv[d] = { t = CLOCK0 - d * 86400, p = 6.9 + d / 100, q = 3.7 } end
    season[id .. ":0:0:0"] = s
  end
  for w = 0, 6 do cov[w] = {} for h = 0, 23 do cov[w][h] = (w + h) % 3 end end
  return ser({ realmMigrated = true, settings = {}, created = CLOCK0 - 86400,
    realms = { [KEY] = { season = season, coverage = cov, history = {}, log = {} } } })
end
-- Daten im alten Modell (bis 1.29): werden nur gesichert
local function oldMain()
  local season, cov = {}, { last = CLOCK0 }
  for id = 1, 50 do
    local s = { all = { n = 12, p = 1000 + id, q = 40 }, h = {}, w = {}, last = CLOCK0 }
    for h = 0, 23 do s.h[h] = { n = 2, p = 1000 + id, q = 30, d = 2 } end
    season[id .. ":0:0:0"] = s
  end
  cov[3] = { [13] = 2 }
  return ser({ realmMigrated = true, settings = {}, created = CLOCK0 - 86400,
    realms = { [KEY] = { season = season, coverage = cov, history = {}, log = {} } } })
end

-- A0) Altes Modell: gesichert, Abdeckung bleibt, Hinweis
local _, rh0, chat0 = session({ main = oldMain(), addon = true }, function(ns, d)
  assert(next(d.season) == nil, "alte Muster werden nicht weiterverwendet")
  assert(d.coverage[3][13] == 2, "Abdeckung bleibt")
end)
assert(said(chat0, "sammelt neu") and said(chat0, "50 Items sind gesichert"), "Hinweis auf Umstellung")
local R0 = des(rh0)
local cnt = 0 for _ in pairs(R0.realms[KEY].seasonOld) do cnt = cnt + 1 end
assert(cnt == 50 and next(R0.realms[KEY].season) == nil, "Sicherung in der Rhythmus-Datei")
-- altes Modell schon in der Datei (Update von 1.29 auf 1.30)
local oldFile = ser({ realms = { [KEY] = { season = { ["5:0:0:0"] = "1|0|3,100,5|" .. string.rep(";", 23) .. "|" .. string.rep(";", 6) },
  coverage = R0.realms[KEY].coverage } }, mainCreated = CLOCK0 })
local _, rh0b, chat0b = session({ main = nil, rhythm = oldFile, addon = true }, function(ns, d)
  assert(next(d.season) == nil)
end)
assert(said(chat0b, "1 Items sind gesichert"))
assert(des(rh0b).realms[KEY].seasonOld["5:0:0:0"]:sub(1, 2) == "1|", "alte Zeile unverändert gesichert")
local _, _, chat0c = session({ main = nil, rhythm = rh0b, addon = true }, nil)
assert(not said(chat0c, "sammelt neu"), "Hinweis nur einmal")

-- A) Übernahme aus der Hauptdatei in die eigene Datei
local main0 = newMain()
local main1, rh1, chat1 = session({ main = main0, addon = true }, function(ns, d, F)
  assert(d.season["5:0:0:0"] and d.season["5:0:0:0"].h[3].n == 3, "Daten verfügbar")
  d.finance.view = "RHYTHM"; TabsByID(F).FINANCE.scripts.OnClick(TabsByID(F).FINANCE)
  assert(F.summary.text:find("eigene Datei"), F.summary.text)
end)
assert(said(chat1, "Rhythmus%-Daten von 300 Items in die eigene Datei übernommen"))
local M1, R1 = des(main1), des(rh1)
assert(M1.realms[KEY].season == nil and M1.realms[KEY].coverage == nil, "Hauptdatei entlastet")
assert(type(R1.realms[KEY].season["5:0:0:0"]) == "string", "kompakt als Text")
print("Beispielzeile:", R1.realms[KEY].season["5:0:0:0"]:sub(1, 90) .. " ...")
print(string.format("Größe Rhythmus: vorher %d Zeichen in der Hauptdatei, jetzt %d in eigener Datei; Hauptdatei %d -> %d",
  #main0 - #ser({ realmMigrated = true, settings = {}, created = 0, realms = { [KEY] = { history = {}, log = {} } } }),
  #rh1, #main0, #main1))
assert(#rh1 < #main0 / 2)
assert(M1.rhythmFile == true and R1.mainCreated == M1.created)

-- B) Nächste Sitzung: gleiche Daten, weitere Messungen kommen dazu
local main2, rh2 = session({ main = main1, rhythm = rh1, addon = true, clock = CLOCK0 + 7200 }, function(ns, d)
  local s = d.season["5:0:0:0"]
  assert(s.all.n == 12 and s.h[3].n == 3 and math.abs(s.h[3].s - 0.05) < 1e-3, "unverändert geladen")
  assert(d.coverage[2][4] == (2 + 4) % 3 or (d.coverage[2][4] == nil and (2 + 4) % 3 == 0))
  ns.L.RecordSeason(d, "5:0:0:0", 5, 1500, 20, CLOCK0 + 7200)
  ns.L.RecordCoverage(d, CLOCK0 + 7200)
end)
local R2 = des(rh2)
local after = R2.realms[KEY].season["5:0:0:0"]
assert(after:match("^2|%d+|13,"), "neue Messung gespeichert: " .. after:sub(1, 30))

-- C) Ohne Begleit-Addon: Ersatz in der Hauptdatei, später Umzug ohne doppelte Zählung
local main3, _, chat3 = session({ main = main2, addon = false, clock = CLOCK0 + 14400 }, function(ns, d)
  assert(next(d.season) == nil, "Datei nicht da: leer begonnen")
  ns.L.RecordSeason(d, "5:0:0:0", 5, 1400, 25, CLOCK0 + 14400)
  ns.L.RecordSeason(d, "999:0:0:0", 999, 50, 5, CLOCK0 + 14400)
end)
assert(said(chat3, "GoldFlip_Rhythmus ist nicht aktiv"))
local M3 = des(main3)
assert(M3.rhythmFallback and M3.rhythmFallback.realms[KEY].season["999:0:0:0"], "Ersatzfach gefüllt")
local main4, rh4, chat4 = session({ main = main3, rhythm = rh2, addon = true, clock = CLOCK0 + 18000 }, function(ns, d)
  assert(d.season["5:0:0:0"].all.n == 14, "zusammengeführt: 13 + 1")
  assert(d.season["999:0:0:0"].all.n == 1, "neues Item übernommen")
end)
assert(des(main4).rhythmFallback == nil, "Ersatzfach geleert")
local main5, rh5 = session({ main = main4, rhythm = rh4, addon = true, clock = CLOCK0 + 19000 }, function(ns, d)
  assert(d.season["5:0:0:0"].all.n == 14, "nicht doppelt gezählt")
end)
-- Hinweis auf fehlendes Begleit-Addon nur einmal
local _, _, chat3b = session({ main = main3, addon = false }, nil)
assert(not said(chat3b, "nicht aktiv"), "Hinweis nur einmal")

-- D) Hauptdatei verloren (z. B. nicht ladbar): Rhythmus bleibt, Warnung mit Sicherung
local _, rh6, chat6 = session({ main = nil, rhythm = rh5, addon = true }, function(ns, d)
  assert(d.season["5:0:0:0"].all.n == 14, "Rhythmus überlebt")
end)
assert(said(chat6, "Hauptdaten von GoldFlip.*nicht geladen") and said(chat6, "GoldFlip%.lua%.bak"))
-- E) Rhythmus-Datei verloren: Warnung
local _, _, chat7 = session({ main = main5, rhythm = nil, addon = true }, nil)

assert(said(chat7, "Rhythmus%-Daten konnten nicht geladen werden") and said(chat7, "GoldFlip_Rhythmus%.lua%.bak"))
-- Ganz neue Installation: keine Warnungen
local _, _, chat8 = session({ main = nil, rhythm = nil, addon = true }, nil)
assert(not said(chat8, "Achtung"), "keine Fehlalarme bei Neuinstallation")

-- F) Geprüfte Muster zuerst, Tendenzen nach 2 Tagen markiert; nur geprüfte zählen für Snipes
session({ main = main5, rhythm = rh5, addon = true }, function(ns, d, F)
  wipe(d.season)
  local base = os.time({ year = 2026, month = 11, day = 2, hour = 0, min = 10, sec = 0 }) -- lokale Mitternacht
  -- deutlich: 4 Tage zu 4 Uhrzeiten, 2 Uhr immer 20 % billiger
  for day = 0, 3 do for _, h in ipairs({ 2, 8, 14, 20 }) do
    ns.L.RecordSeason(d, "700:0:0:0", 700, h == 2 and 800 or 1000, 10, base + day * 86400 + h * 3600)
  end end
  -- erste Tendenz: 2 Tage zu 2 Uhrzeiten
  for day = 0, 1 do for _, h in ipairs({ 3, 15 }) do
    ns.L.RecordSeason(d, "701:0:0:0", 701, h == 3 and 500 or 1000, 10, base + day * 86400 + h * 3600)
  end end
  ns.L.FinalizeSeasonDays(d, base + 5 * 86400)
  local rows = ns.L.SeasonRows(d, base + 5 * 86400)
  local by = {} for _, r in ipairs(rows) do by[r.key] = r end
  assert(by["700:0:0:0"] and not by["700:0:0:0"].preliminary and by["700:0:0:0"].hourDays == 4, "geprüftes Muster")
  assert(by["701:0:0:0"] and by["701:0:0:0"].preliminary and by["701:0:0:0"].hourDays == 2, "Tendenz nach 2 Tagen")
  d.finance.view = "RHYTHM"; TabsByID(F).FINANCE.scripts.OnClick(TabsByID(F).FINANCE)
  local shown = {}
  for _, r in ipairs(F.rows) do if r.shown and type(rawget(r, "deal")) == "table" then shown[#shown + 1] = r end end
  assert(#shown == 2 and shown[1].deal.key == "700:0:0:0" and not shown[1].name.text:find("Tendenz"), "geprüft zuerst")
  assert(shown[2].name.text:find("Tendenz"), "Tendenz markiert")
  shown[1].scripts.OnEnter(shown[1]); shown[2].scripts.OnEnter(shown[2])
  print("Fußzeile:", F.summary.text)
  assert(F.summary.text:find("1 davon Tendenz"), F.summary.text)
  assert(ns.L.SeasonFactor(d, "701:0:0:0", base + 6 * 86400 + 3 * 3600) == nil, "Tendenz: kein Faktor")
  assert(ns.L.SeasonFactor(d, "700:0:0:0", base + 6 * 86400 + 2 * 3600) < 0.9, "Faktor um 2 Uhr")
end)

-- G) Kodierung und Zusammenführen
dofile(SP .. "/stubs.lua")
local ns = {}
assert(loadfile(DIR .. "/Ledger.lua"))("GoldFlip", ns)
local L = ns.L
local s = { v = 2, all = { n = 3, p = 100.4, q = 2.25 }, h = { [0] = { n = 1, s = -0.05, ss = 0.0025, qs = 0.1 }, [23] = { n = 2, s = 0.1, ss = 0.006, qs = -0.2 } },
  w = { [6] = { n = 3, s = 0.12, ss = 0.005, qs = 0 } }, lv = { { t = 100, p = 4.6, q = 1.1 } }, last = 123 }
local e = L.EncodeSeason(s)
local back = L.DecodeSeason(e)
assert(back.all.n == 3 and back.all.p == 100 and back.h[0].s == -0.05 and back.h[23].n == 2 and back.h[23].qs == -0.2)
assert(back.w[6].n == 3 and back.last == 123 and back.h[5] == nil and back.h[24] == nil and back.lv[1].p == 4.6)
assert(L.EncodeSeason(back) == e, "stabil")
local m = L.MergeSeason(L.DecodeSeason(e), { v = 2, all = { n = 1, p = 200, q = 6.25 }, h = { [0] = { n = 1, s = 0.05, ss = 0.0025, qs = 0 } }, w = {},
  lv = { { t = 100, p = 4.6, q = 1.1 }, { t = 200, p = 4.7, q = 1 } }, last = 500 })
assert(m.all.n == 4 and m.all.p == 125 and m.h[0].n == 2 and math.abs(m.h[0].s) < 1e-9 and m.last == 500 and #m.lv == 2)
assert(L.DecodeSeason("kaputt") == nil and L.DecodeSeason(nil) == nil)
local c = L.DecodeCoverage(L.EncodeCoverage({ last = 9, [0] = { [0] = 2 }, [6] = { [23] = 5 } }))
assert(c[0][0] == 2 and c[6][23] == 5 and c.last == 9)
local mc = L.MergeCoverage(c, { [6] = { [23] = 1 }, last = 10 })
assert(mc[6][23] == 6 and mc.last == 10)
print("ALLE RHYTHMUS-DATEI-TESTS OK")
