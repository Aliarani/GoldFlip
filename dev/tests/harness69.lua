-- Gilde, ab 1.35: derselbe Scan bei mehreren Charakteren eines Accounts (Twinks teilen das Archiv, gleiche ID, Zeit
-- und Item-Zahl). Kein doppeltes Übernehmen, ein abgebrochener Download geht beim Twink weiter, wo er aufhörte;
-- ein Abbruch ohne Antwort stuft komprimiert nicht mehr auf Format 1 herab, wenn schon Stücke ankamen.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function UnitName(u) if u == "player" then return "Aliarani" end end
function GetInventoryItemLink() return nil end
function IsInGuild() return true end
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, 7, 0 end end
C_EncodingUtil = {
  CompressString = function(s)
    local out, sum = { "\0\1Z" }, 0
    for i = 1, #s do local b = s:byte(i); sum = (sum + b * i) % 256; out[#out + 1] = string.char((b + 128) % 256) end
    out[#out + 1] = string.char(sum)
    return table.concat(out)
  end,
  DecompressString = function(z)
    assert(z:sub(1, 3) == "\0\1Z", "Kopf")
    local body, o, sum = z:sub(4, -2), {}, 0
    for i = 1, #body do local b = (body:byte(i) - 128) % 256; o[i] = string.char(b); sum = (sum + b * i) % 256 end
    assert(sum == z:byte(-1), "Prüfsumme")
    return table.concat(o)
  end,
}
local sent = {}
local function msg(text, channel, sender) fire("CHAT_MSG_ADDON", "GoldFlip", text, channel, sender) end
C_ChatInfo = {
  RegisterAddonMessagePrefix = function() return true end,
  SendAddonMessage = function(_, text, channel, target)
    sent[#sent + 1] = { text = text, channel = channel, target = target }
    if channel == "GUILD" then C_Timer.After(0.2, function() msg(text, "GUILD", "Aliarani Ithildin") end) end
    return 0
  end,
}
-- Gildenliste: wer online ist
local online = {}
function GetNumGuildMembers() local n = 0 for _ in pairs(online) do n = n + 1 end return math.max(n, 1) end
function GetGuildRosterInfo(i)
  local names = {}
  for name in pairs(online) do names[#names + 1] = name end
  table.sort(names)
  local name = names[i] or "Niemand Da"
  return name, nil, nil, nil, nil, nil, nil, nil, online[name] == true
end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local M = ns.Market
local G, X = M.Guild, M.GuildCodec
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
d.settings.guildFill = false -- Lückenfüllen hier nicht dazwischen
run(15)
assert(G.wire == true, "Leitungsprobe bestanden")
run(30)
local function count(pat) local n = 0 for _, s in ipairs(sent) do if s.text:find(pat) then n = n + 1 end end return n end
local function lines()
  local o = {}
  for _, l in ipairs(M.GuildStatusLines()) do o[#o + 1] = l[1] end
  return table.concat(o, "\n")
end

-- Scan des Accounts: Main "Mia Main" und Twink "Tim Twink" bieten ihn an (gleiche ID, Zeit, Item-Zahl)
d.lastScanAt = CLOCK - 7200
local list = {}
for i = 1, 300 do list[i] = { id = 700 + i, l = 0, s = 0, p = 5000 + i, q = 3 } end
local T = CLOCK - 60
local payload = X.Pack(M.GuildEncode2(list))
local total = math.ceil(#payload / 230)
assert(total >= 4, "mehrere Stücke")
local function chunk(i) return payload:sub((i - 1) * 230 + 1, i * 230) end
local function E(i, from, tot) msg(string.format("E|%d|%d|%d|%s", T, i, tot or total, chunk(i)), "GUILD", from) end

-- 1) Main kündigt an, Download startet komprimiert, die Hälfte kommt an
online["Mia Main"] = true
sent = {}
msg(string.format("B|%d|%d|K|%d", T, T, #list), "GUILD", "Mia Main")
msg(string.format("A|%d|%d|K|%d|99999", T, T, #list), "GUILD", "Mia Main")
local miaKey, timKey = "Mia Main:" .. T, "Tim Twink:" .. T
assert(G.downloads[miaKey] and G.downloads[miaKey].v2 and count("^Q|Mia Main|" .. T .. "$") == 1, "komprimiert angefragt")
local half = math.floor(total / 2)
for i = 1, half do E(i, "Mia Main") end
assert(G.downloads[miaKey].got == half, "Hälfte da")

-- 2) Main loggt aus (Gildenliste): Download weg, Stücke aufgehoben, Hinweis im Tooltip
online["Mia Main"] = nil
CLOCK = CLOCK + 200
fire("GUILD_ROSTER_UPDATE")
local ident = M.GuildIdent({ id = T, t = T, n = #list })
assert(not G.downloads[miaKey] and not G.list[miaKey], "Main offline: aus der Liste")
assert(G.partial[ident] and G.partial[ident].got == half and G.partial[ident].v2 == true, "Stücke aufgehoben")
assert(lines():find("Angehalten: Scan von Mia Main") and lines():find(math.floor(half / total * 100) .. " %%"),
  "Tooltip: angehalten\n" .. lines())

-- 3) Twink loggt ein und kündigt an (nur "A", seine Leitungsprobe läuft noch): weiter ab dem ersten fehlenden Stück,
--    komprimiert wie angefangen
online["Tim Twink"] = true
sent = {}
msg(string.format("A|%d|%d|K|%d|99999", T, T, #list), "GUILD", "Tim Twink")
local dl = G.downloads[timKey]
assert(dl and dl.v2 and dl.resumed and dl.got == half, "beim Twink fortgesetzt")
assert(count("^Q|Tim Twink|" .. T .. "|" .. (half + 1) .. "%-$") == 1, "nur die fehlenden Stücke angefragt")
assert(count("^R|") == 0 and count("^Q|Mia") == 0, "nicht neu angefangen")
assert(not G.partial[ident], "aufgehobene Stücke übernommen")
assert(lines():find("Lädt: Scan von Tim Twink") and lines():find("fortgesetzt"), "Tooltip: fortgesetzt\n" .. lines())
for i = half + 1, total do E(i, "Tim Twink") end
assert(not G.downloads[timKey], "vollständig")
M.FlushStore()
assert(M.GuildImported(G.list[timKey]), "übernommen")
assert(d.history["701:0:0:0"] and d.history["701:0:0:0"][#d.history["701:0:0:0"]] == 5001, "Daten stimmen")
assert(d.guildImported["#" .. ident], "als Scan des Accounts gemerkt")

-- 4) Main kommt zurück und kündigt denselben Scan an: nicht noch einmal holen
online["Mia Main"] = true
G.lastAuto = {}
sent = {}
msg(string.format("B|%d|%d|K|%d", T, T, #list), "GUILD", "Mia Main")
msg(string.format("A|%d|%d|K|%d|99999", T, T, #list), "GUILD", "Mia Main")
assert(M.GuildImported(G.list[miaKey]), "Main: derselbe Scan gilt als übernommen")
assert(count("^[QR]|") == 0 and not next(G.downloads), "nicht doppelt geladen")
assert(not M.GuildRequest(G.list[miaKey]), "auch von Hand nicht doppelt")

-- 5) gespeicherte Daten der Beta (nur "Name:ID" gemerkt): derselbe Scan vom Twink gilt trotzdem als übernommen
local T2 = CLOCK - 3000
d.guildImported["Olga Alt:" .. T2] = CLOCK - 100
G.list["Olga Alt:" .. T2] = { from = "Olga Alt", id = T2, t = T2, n = 42, kind = "scan", seen = CLOCK }
local otto = { from = "Otto Twink", id = T2, t = T2, n = 42, kind = "scan", seen = CLOCK }
G.list["Otto Twink:" .. T2] = otto
assert(M.GuildImported(otto), "Beta-Merker gilt für den Twink")
assert(not M.GuildImported({ from = "Otto Twink", id = T2, t = T2, n = 43 }), "andere Item-Zahl: anderer Scan")

-- 6) Lücken: derselbe Scan von Main und Twink zählt nur einmal
local T3 = CLOCK - 2 * 86400
d.coverage, d.coverageShared = {}, {}
online["Paul Main"], online["Pia Twink"] = true, true
msg(string.format("A|%d|%d|S|10|100", T3, T3, 10), "GUILD", "Paul Main")
msg(string.format("A|%d|%d|S|10|100", T3, T3, 10), "GUILD", "Pia Twink")
local n3 = 0
for _, g in ipairs(M.GuildGaps()) do if g.entry.id == T3 then n3 = n3 + 1 end end
assert(n3 == 1, "Lücke nur einmal: " .. n3)

-- 7) anders gepackt (andere Stückzahl): die aufgehobenen Stücke passen nicht, neu beginnen
G.downloads = {}
local T4 = CLOCK - 500
online["Rita Main"], online["Rolf Twink"] = true, true
G.list["Rolf Twink:" .. T4] = { from = "Rolf Twink", id = T4, t = T4, n = #list, kind = "scan", seen = CLOCK, v = 2 }
G.partial[M.GuildIdent({ id = T4, t = T4, n = #list })] = { parts = { "x", "y" }, got = 2, total = total + 3, v2 = true,
  at = CLOCK, from = "Rita Main", t = T4 }
assert(M.GuildResume(), "aufgehobener Download fortgesetzt")
local rk = "Rolf Twink:" .. T4
assert(G.downloads[rk].resumed and G.downloads[rk].got == 2, "mit den aufgehobenen Stücken")
msg(string.format("E|%d|1|%d|%s", T4, total, chunk(1)), "GUILD", "Rolf Twink")
assert(G.downloads[rk].got == 1 and G.downloads[rk].total == total and not G.downloads[rk].resumed, "neu begonnen")

-- 8) keine Antwort mehr: Stücke kamen komprimiert an -> bleibt komprimiert, Stücke aufgehoben
run(4 * 26)
assert(not G.downloads[rk], "aufgegeben")
assert(G.list[rk].v == 2, "komprimiert bleibt (es kamen Stücke an)")
local p = G.partial[M.GuildIdent(G.list[rk])]
assert(p and p.got == 1 and p.v2, "Stücke aufgehoben")
-- kam gar nichts an: beim nächsten Mal Format 1 (wie bisher)
local T5 = CLOCK - 400
online["Sara Stumm"] = true
G.lastAuto = {}
d.lastScanAt = CLOCK - 7200
msg(string.format("B|%d|%d|S|5", T5, T5), "GUILD", "Sara Stumm")
local sk = "Sara Stumm:" .. T5
if not G.downloads[sk] then G.partial = {}; M.GuildRequest(G.list[sk]) end
assert(G.downloads[sk] and G.downloads[sk].v2, "komprimiert angefragt")
run(4 * 26)
assert(not G.downloads[sk] and G.list[sk].v == nil, "nichts angekommen: Format 1")
print("ALLE TWINK-TESTS OK")
