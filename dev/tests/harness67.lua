-- Gilde, ab 1.35: komprimierte Übertragung ("B" ankündigen, "Q" anfragen, "E" Stücke), Übernahme in Häppchen,
-- Leitungsprobe und Lücken füllen. Der Client komprimiert mit C_EncodingUtil; hier ein Ersatz, der wie Zlib eine
-- Prüfsumme hat und Nullbytes und hohe Bytes erzeugt (die Nachrichten müssen sie maskiert transportieren).
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function UnitName(u) if u == "player" then return "Aliarani" end end
function GetInventoryItemLink() return nil end
function IsInGuild() return true end
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, x < 600 and 7 or 4, 0 end end
local packCalls = 0
C_EncodingUtil = {
  CompressString = function(s)
    packCalls = packCalls + 1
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
-- Der Gildenkanal schickt eigene Nachrichten zurück (mit Nachnamen); mangle verändert sie unterwegs
local sent, mangle = {}, nil
local function msg(text, channel, sender) fire("CHAT_MSG_ADDON", "GoldFlip", text, channel, sender) end
C_ChatInfo = {
  RegisterAddonMessagePrefix = function() return true end,
  SendAddonMessage = function(_, text, channel, target)
    sent[#sent + 1] = { text = text, channel = channel, target = target }
    if channel == "GUILD" then
      local echo = mangle and mangle(text) or text
      C_Timer.After(0.2, function() msg(echo, "GUILD", "Aliarani Ithildin") end)
    end
    return 0
  end,
}
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local M = ns.Market
local G, X = M.Guild, M.GuildCodec
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
local function count(pat) local n = 0 for _, s in ipairs(sent) do if s.text:find(pat) then n = n + 1 end end return n end
local function find(pat) for _, s in ipairs(sent) do if s.text:find(pat) then return s end end end

-- 1) Codec: Format 2 hin und zurück, Maskierung von \0 und \1
local list = {}
for i = 1, 150 do list[#list + 1] = { id = 2000 + i * 3, l = 0, s = 0, p = 1000 + i * 77, q = i % 7 + 1 } end
for v = 1, 40 do list[#list + 1] = { id = 9000, l = 40 + v % 3, s = 1000 + v * 5, p = 20000 + v, q = 1 } end -- Varianten
list[#list + 1] = { id = 9001, l = 0, s = -77, p = 5, q = 0 }
local text = M.GuildEncode2(list)
local back = assert(M.GuildDecode2(text))
assert(#back == #list, "alle Items zurück")
local byKey = {}
for _, it in ipairs(list) do byKey[string.format("%d:%d:%d:0", it.id, it.l, it.s)] = it end
for _, it in ipairs(back) do
  local o = byKey[it.key]
  assert(o and o.p == it.p and o.q == it.q, "Item " .. it.key)
end
assert(#text < #M.GuildEncode(list), "Format 2 kleiner als Format 1")
assert(not M.GuildDecode2("G2|3\n1,2\n\n\n\n"), "kaputter Text: nil")
local raw = "a\0b\1c\1\2\0"
assert(X.Unescape(X.Escape(raw)) == raw and not X.Escape(raw):find("%z"), "Maskierung ohne Nullbyte")

-- 2) Leitungsprobe: kommt unverändert zurück -> komprimiert erlaubt
assert(G.wire == nil, "vor der Probe unbekannt")
run(15)
assert(count("^T|1|") == 1 and count("^T|2|") == 1, "Probe gesendet")
assert(G.wire == true, "Probe bestanden")
run(30) -- "L" an die Gilde

-- 3) eigener Scan: "B" vor "A", auf "Q" kommen "E"-Stücke (erst bei Anfrage gepackt)
sent = {}
local results = {}
for _, it in ipairs(list) do
  results[#results + 1] = { itemKey = { itemID = it.id, itemLevel = it.l, itemSuffix = it.s }, minPrice = it.p > 0 and it.p or 1,
                            totalQuantity = it.q }
end
M.GuildArchive(results, true)
local mine = d.scanArchive[1]
assert(mine and mine.n == #list, "archiviert")
local bi, ai
for i, s in ipairs(sent) do
  if s.text:find("^B|" .. mine.id .. "|") then bi = i end
  if s.text:find("^A|" .. mine.id .. "|") then ai = i end
end
assert(bi and ai and bi < ai, "B vor A")
assert(packCalls == 0 and not G.packed[mine.id], "noch nicht gepackt")
sent = {}
msg("Q|Aliarani Ithildin|" .. mine.id, "GUILD", "Malthael Nachtbann")
msg("Q|Aliarani|" .. mine.id, "GUILD", "Bob Kurz") -- während des Packens: wartet mit
run(1)
assert(packCalls == 1 and G.packed[mine.id], "einmal gepackt")
run(120)
local parts, total = {}, nil
for _, s in ipairs(sent) do
  local id, i, n, chunk = s.text:match("^E|(%d+)|(%d+)|(%d+)|(.*)$")
  if id then
    assert(not parts[tonumber(i)], "jedes Stück einmal: " .. i)
    parts[tonumber(i)], total = chunk, tonumber(n)
    assert(#s.text <= 255, "Nachricht passt: " .. #s.text)
  end
end
assert(total and total > 3 and #parts == total, "alle Stücke gesendet")
assert(count("^D|") == 0, "kein Format 1")
local got = assert(M.GuildDecode2(X.Unpack(table.concat(parts))), "Empfänger kann es lesen")
assert(#got == #list)
-- nur die fehlenden Stücke
sent = {}
msg("Q|Aliarani|" .. mine.id .. "|2-3", "GUILD", "Bob Kurz"); run(30)
assert(count("^E|" .. mine.id .. "|2|") == 1 and count("^E|" .. mine.id .. "|3|") == 1 and count("^E|") == 2, "nur 2 und 3")
-- ältere Version fragt mit "R": Format 1
sent = {}
msg("R|Aliarani|" .. mine.id, "GUILD", "Opa Alt"); run(200)
assert(count("^D|" .. mine.id .. "|") == math.ceil(#mine.data / 230) and count("^E|") == 0, "Format 1 für ältere")

-- 4) Empfangen: "B" dann "A", Anfrage mit "Q", Stücke "E", Übernahme in Häppchen
d.lastScanAt = CLOCK - 7200
local bobList = {}
for i = 1, 300 do bobList[i] = { id = 500 + i, l = 0, s = 0, p = 3000 + i, q = 2 } end
local bobT = CLOCK - 60
local payload = X.Pack(M.GuildEncode2(bobList))
local bobTotal = math.ceil(#payload / 230)
assert(bobTotal >= 4, "mehrere Stücke")
local function chunk(i) return payload:sub((i - 1) * 230 + 1, i * 230) end
sent = {}
msg(string.format("B|%d|%d|K|%d", bobT, bobT, #bobList), "GUILD", "Bob Stumm")
msg(string.format("A|%d|%d|K|%d|99999", bobT, bobT, #bobList), "GUILD", "Bob Stumm")
local bobKey = "Bob Stumm:" .. bobT
local be = G.list[bobKey]
assert(be and be.v == 2 and be.size == 99999, "B und A: Format 2 gemerkt")
assert(count("^Q|Bob Stumm|" .. bobT .. "$") == 1 and count("^R|Bob") == 0, "komprimiert angefragt")
-- Format 1 wird für diesen Download verworfen
msg(string.format("D|%d|1|1|abc", bobT), "GUILD", "Bob Stumm")
assert(G.downloads[bobKey].got == 0, "falsches Format verworfen")
for i = 1, bobTotal do if i ~= 2 then msg(string.format("E|%d|%d|%d|%s", bobT, i, bobTotal, chunk(i)), "GUILD", "Bob Stumm") end end
-- Status im Tooltip
local lines = {}
GameTooltip.AddLine = function(_, t) lines[#lines + 1] = t end
GameTooltip.AddDoubleLine = function(_, a) assert(a ~= "", "keine zweispaltige Zeile mit leerer linker Seite") end
M.GuildInfoTooltip(GoldFlipFrame)
local all = table.concat(lines, "\n")
assert(all:find("Lädt: Scan von Bob Stumm") and all:find("%d+ %%"), "Fortschritt im Tooltip:\n" .. all)
-- Stück 2 fehlt: nach 25 Sekunden gezielt nachgefragt
sent = {}
run(26)
assert(count("^Q|Bob Stumm|" .. bobT .. "|2$") == 1, "nur Stück 2 nachgefragt")
msg(string.format("E|%d|2|%d|%s", bobT, bobTotal, chunk(2)), "GUILD", "Bob Stumm")
assert(not G.downloads[bobKey] and G.importing[bobKey], "fertig geladen, Übernahme läuft")
assert(not M.GuildImported(be), "noch nicht übernommen (Häppchen)")
-- Ausloggen o. ä.: FlushStore bringt die Übernahme sofort zu Ende
M.FlushStore()
assert(M.GuildImported(be), "übernommen")
assert(not next(G.importing), "keine Übernahme mehr")
assert(d.history["501:0:0:0"] and d.history["501:0:0:0"][#d.history["501:0:0:0"]] == 3001, "Preisverlauf gefüllt")

-- 5) beschädigt angekommen: nicht übernommen, gemerkt
local caT = CLOCK - 120
local caList = { { id = 1777, l = 0, s = 0, p = 4242, q = 1 } }
local caPay = X.Pack(M.GuildEncode2(caList))
local bad = caPay:sub(1, 5) .. string.char((caPay:byte(6) + 1) % 256) .. caPay:sub(7)
G.lastAuto = {}
msg(string.format("B|%d|%d|S|1", caT, caT), "GUILD", "Carla Stumm")
local caKey = "Carla Stumm:" .. caT
if not G.downloads[caKey] then M.GuildRequest(G.list[caKey]) end
msg(string.format("E|%d|1|1|%s", caT, bad), "GUILD", "Carla Stumm")
run(1)
assert(not M.GuildImported(G.list[caKey]) and G.failed[caKey] and not d.history["1777:0:0:0"], "beschädigt: verworfen")
assert(not next(G.importing), "Übernahme beendet")

-- 6) Lücken füllen: Reihenfolge und einer nach dem anderen
d.settings.guildAuto = false
G.lastAuto = {}
local function at(daysAgo, hour)
  local t = os.date("*t", CLOCK - daysAgo * 86400); t.hour, t.min, t.sec = hour, 5, 0
  return os.time(t)
end
local wd = function(t) return tonumber(os.date("%w", t)) end
local tGap, tGapOld = at(2, 3), at(3, 4)   -- Stunden ohne Daten
local tRhy, tOk, tKnown = at(2, 15), at(2, 16), at(1, 15)
d.coverage = { [wd(tRhy)] = { [15] = 2, [16] = 1 }, [wd(tKnown)] = { [15] = 1 } }
d.coverageShared = {}
-- 16 Uhr ist für den Rhythmus schon geprüft (3 Tage), 15 Uhr nicht
d.season = { ["1:0:0:0"] = { v = 2, h = { [16] = { n = 3 }, [15] = { n = 1 } }, w = {} } }
-- eigener Scan gestern 15 Uhr im Archiv: diese Stunde ist bekannt
table.insert(d.scanArchive, { id = tKnown, t = tKnown, kind = "scan", n = 1, data = M.GuildEncode({ { id = 1, l = 0, s = 0, p = 1, q = 1 } }) })
for name, t in pairs({ Gap = tGap, GapOld = tGapOld, Rhy = tRhy, Ok = tOk, Known = tKnown }) do
  msg(string.format("A|%d|%d|S|10|100", t, t), "GUILD", "Dora " .. name)
end
local gaps = M.GuildGaps()
local order = {}
for i, g in ipairs(gaps) do order[i] = g.entry.from .. "=" .. g.prio end
assert(table.concat(order, ",") == "Dora Gap=1,Dora GapOld=1,Dora Rhy=2", "Reihenfolge: " .. table.concat(order, ","))
-- nach der Pause holt GoldFlip die Lücken, von verschiedenen Absendern parallel (höchstens 3), Format 1 (nur A)
sent = {}
run(31)
assert(G.downloads["Dora Gap:" .. tGap] and G.downloads["Dora GapOld:" .. tGapOld] and G.downloads["Dora Rhy:" .. tRhy],
  "drei Absender parallel")
assert(count("^R|Dora Gap|") >= 1 and count("^R|Dora Ok|") == 0 and count("^R|Dora Known|") == 0, "nur Lücken geholt")
assert(not M.GuildFillNext(), "höchstens 3 zur selben Zeit")
-- Fenster: Lücken markiert, Fortschritt
M.ShowGuildWindow()
-- ausgeschaltet: nichts mehr
G.downloads = {}
for _, e in pairs(G.list) do e.want = nil end -- (vorgemerkte holt GoldFlip auch ohne Lückenfüllen)
d.settings.guildFill = false
assert(not M.GuildFillNext(), "Lücken füllen aus")
d.settings.guildFill = true

-- 7) Probe kommt verändert zurück: nur noch Format 1, "B" wird nicht mehr als Format 2 gemerkt
G.wire = nil
mangle = function(t) if t:find("^T|2|") then return t:sub(1, 50) .. "?" .. t:sub(52) end return t end
M.GuildSendProbe(); run(1)
assert(G.wire == false, "Probe fehlgeschlagen")
sent = {}
M.GuildArchive(results, true)
assert(count("^B|") == 0 and count("^A|") == 1, "nur noch A")
msg(string.format("B|%d|%d|S|1", CLOCK, CLOCK), "GUILD", "Emil Neu")
assert(not G.list["Emil Neu:" .. CLOCK].v, "B ohne funktionierende Leitung: Format 1")
print("ALLE GILDEN-KOMPRESSIONS-TESTS OK")
