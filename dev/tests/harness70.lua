-- Gilde, ab 1.35.1: Ein Absender sendet einen Scan nach dem anderen. Wer wartet, während er einen anderen Scan sendet
-- (seine Stücke sieht jeder im Gildenkanal), gibt nicht auf. Von verschiedenen Absendern wird parallel geladen.
-- Stücke eines Scans, den jemand anderes angefragt hat, liest GoldFlip mit, wenn der Scan etwas bringt.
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
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local M = ns.Market
local G, X = M.Guild, M.GuildCodec
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
d.settings.guildFill = false
run(15)
assert(G.wire == true, "Leitungsprobe bestanden")
run(30)
local function count(pat) local n = 0 for _, s in ipairs(sent) do if s.text:find(pat) then n = n + 1 end end return n end
local function status()
  local o = {}
  for _, l in ipairs(M.GuildStatusLines()) do o[#o + 1] = l[1] end
  return table.concat(o, "\n")
end
local function scan(base, n)
  local l = {}
  for i = 1, n do l[i] = { id = base + i, l = 0, s = 0, p = 4000 + i, q = 2 } end
  local pay = X.Pack(M.GuildEncode2(l))
  return pay, math.ceil(#pay / 230)
end
local function chunk(pay, i) return pay:sub((i - 1) * 230 + 1, i * 230) end
d.lastScanAt = CLOCK - 7200

-- 1) Warten: Ann sendet gerade einen anderen Scan (für jemand anderen); unser Download gibt nicht auf
local TA = CLOCK - 60
local payA, totA = scan(800, 300)
sent = {}
msg(string.format("B|%d|%d|S|300", TA, TA), "GUILD", "Ann Send")
local aKey = "Ann Send:" .. TA
assert(G.downloads[aKey] and count("^Q|Ann Send|" .. TA .. "$") == 1, "angefragt")
-- Ann sendet 11 Minuten lang Stücke eines anderen Scans (nicht in unserer Liste)
for s = 1, 660 do
  msg(string.format("E|%d|%d|900|%s", TA - 999, s, "xyz"), "GUILD", "Ann Send")
  run(1)
end
local dl = G.downloads[aKey]
assert(dl and dl.tries == 0 and dl.waiting, "wartet, kein Fehlversuch, nicht verfallen")
assert(count("^Q|Ann Send|") >= 2, "zwischendurch erneut angefragt (falls die Anfrage verloren ging)")
assert(status():find("wartet, er sendet gerade einen anderen Scan"), "Tooltip: wartet\n" .. status())
assert(G.list[aKey].v == 2, "weiter komprimiert")
-- dann ist unser Scan dran
for i = 1, totA do msg(string.format("E|%d|%d|%d|%s", TA, i, totA, chunk(payA, i)), "GUILD", "Ann Send") end
M.FlushStore()
assert(M.GuildImported(G.list[aKey]) and not dl.waiting, "nach dem Warten übernommen")
-- sendet er gar nichts mehr, gibt der Download nach 3 Versuchen auf (wie bisher)
local TA2 = CLOCK - 30
G.lastAuto = {}
msg(string.format("B|%d|%d|S|5", TA2, TA2), "GUILD", "Ann Send")
assert(G.downloads["Ann Send:" .. TA2], "zweiter Scan angefragt")
run(4 * 26)
assert(not G.downloads["Ann Send:" .. TA2], "ohne Lebenszeichen aufgegeben")

-- 2) parallel: zwei Absender gleichzeitig, vom selben Absender nur einer
G.downloads, G.lastAuto, G.failed = {}, {}, {}
local TB, TC = CLOCK - 50, CLOCK - 40
sent = {}
msg(string.format("B|%d|%d|S|10", TB, TB), "GUILD", "Bert Eins")
msg(string.format("B|%d|%d|S|10", TC, TC), "GUILD", "Carl Zwei")
assert(G.downloads["Bert Eins:" .. TB] and G.downloads["Carl Zwei:" .. TC], "zwei Absender parallel")
G.lastAuto = {}
msg(string.format("B|%d|%d|S|11", TB + 5, TB + 5), "GUILD", "Bert Eins")
assert(not G.downloads["Bert Eins:" .. (TB + 5)], "vom selben Absender nur einer")
assert(M.GuildBusy() == false and M.GuildBusy("Bert Eins"), "Busy je Absender")

-- 3) Mitlesen: Dana sendet einen Scan, den jemand anderes angefragt hat; er füllt bei uns eine Lücke
G.downloads, G.lastAuto = {}, {}
d.settings.guildFill, d.settings.guildAuto = true, false
local function at(daysAgo, hour)
  local t = os.date("*t", CLOCK - daysAgo * 86400); t.hour, t.min, t.sec = hour, 7, 0
  return os.time(t)
end
local TD = at(3, 4)
d.coverage, d.coverageShared = {}, {}
msg(string.format("B|%d|%d|S|300", TD, TD), "GUILD", "Dana Teil")
local dKey = "Dana Teil:" .. TD
G.downloads = {} -- (Lückenfüllen hätte ihn nach 30 s selbst geholt; hier: jemand anderes fragt)
G.fillAt = true -- Lückenfüllen nicht dazwischen
local payD, totD = scan(1200, 300)
sent = {}
for i = 4, totD do msg(string.format("E|%d|%d|%d|%s", TD, i, totD, chunk(payD, i)), "GUILD", "Dana Teil") end
local dd = G.downloads[dKey]
assert(dd and dd.along and dd.got == totD - 3, "mitgelesen: " .. tostring(dd and dd.got))
assert(count("^Q|Dana") == 0, "ohne eigene Anfrage")
assert(status():find("liest mit"), "Tooltip: liest mit\n" .. status())
run(26)
assert(count("^Q|Dana Teil|" .. TD .. "|1%-3$") == 1, "danach nur die Stücke vom Anfang angefragt")
for i = 1, 3 do msg(string.format("E|%d|%d|%d|%s", TD, i, totD, chunk(payD, i)), "GUILD", "Dana Teil") end
M.FlushStore()
assert(M.GuildImported(G.list[dKey]), "übernommen")
assert(d.history["1201:0:0:0"], "Daten da")

-- nichts Lohnendes (schon übernommen, unbekannt, Lückenfüllen aus): nicht mitlesen
local TE = at(4, 5)
msg(string.format("B|%d|%d|S|300", TE, TE), "GUILD", "Emil Alt")
d.settings.guildFill = false
G.downloads = {}
msg(string.format("E|%d|1|9|%s", TE, "abc"), "GUILD", "Emil Alt")
assert(not G.downloads["Emil Alt:" .. TE], "keine Lücke gewünscht: nicht mitgelesen")
msg(string.format("E|%d|1|9|%s", TD, "abc"), "GUILD", "Dana Teil")
assert(not next(G.downloads), "schon übernommen: nicht mitgelesen")
print("ALLE WARTE-, PARALLEL- UND MITLESE-TESTS OK")
