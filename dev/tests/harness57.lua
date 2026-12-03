-- Gilde: Scans teilen. Archiv eigener Scans, Ankündigung im Gildenkanal, Anfrage und Antwort in
-- Stücken mit Drossel, Übernahme fremder Scans (Preisverlauf, Tagespreise, Rhythmus, Abdeckung mit
-- Marker), nur angefragte Daten, Fenster "Scans aus der Gilde", Schalter.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function UnitName(u) if u == "player" then return "Aliarani" end end
function GetInventoryItemLink() return nil end
function IsInGuild() return true end
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, 7, 0 end end
local sent, throttleNext, failNext = {}, 0, nil
C_ChatInfo = {
  RegisterAddonMessagePrefix = function(p) C_ChatInfo.prefix = p return true end,
  SendAddonMessage = function(prefix, text, channel, target)
    if throttleNext > 0 then throttleNext = throttleNext - 1 return 3 end -- vom Spiel gedrosselt
    if failNext then local c = failNext; failNext = nil return c end      -- anderer Fehler (z. B. offline)
    sent[#sent + 1] = { prefix = prefix, text = text, channel = channel, target = target }
    return 0
  end,
}
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; ns.Market.Prices.GAP = 0 -- jeder Scan zählt voll (wie bis 1.34)
local M = ns.Market
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
local function find(pat) for i = #sent, 1, -1 do if sent[i].text:find(pat) then return sent[i] end end end
local function said(pat) for _, l in ipairs(chat) do if l:find(pat) then return l end end end
local function msg(text, channel, sender) fire("CHAT_MSG_ADDON", "GoldFlip", text, channel, sender) end

-- Anmeldung: Präfix und nach 20 s die Frage an die Gilde
assert(C_ChatInfo.prefix == "GoldFlip")
run(25)
assert(find("^L$") and find("^L$").channel == "GUILD", "Gilde fragen beim Einloggen")

-- Kodierung: kompakt, auch mit negativem Suffix
local enc = M.GuildEncode({ { id = 12359, l = 0, s = 0, p = 4321, q = 20 }, { id = 5, l = 30, s = -123, p = 99999, q = 3 } })
local dec = M.GuildDecode(enc)
assert(#dec == 2 and dec[1].id == 5 and dec[1].s == -123 and dec[1].key == "5:30:-123:0" and dec[2].p == 4321 and dec[2].q == 20, enc)
assert(not enc:find("|"), "keine Trennzeichen der Nachrichten im Text")

-- eigener Scan: Archiv und Ankündigung
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
local function scanWith(p)
  AH.pages = { {} }
  for id, v in pairs(p) do table.insert(AH.pages[1], { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = v, totalQuantity = 10 }) end
  GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
end
scanWith({ [500] = 1000, [501] = 2000 })
assert(#d.scanArchive == 1 and d.scanArchive[1].n == 2 and d.scanArchive[1].kind == "scan", "Scan archiviert")
local a = find("^A|")
assert(a and a.channel == "GUILD" and a.text:find("|S|2|"), "angekündigt: " .. tostring(a and a.text))
local myId = d.scanArchive[1].id
-- Dauerscan-Schutz: ein zweiter Scan kurz danach ersetzt das Abbild
local firstId = myId
CLOCK = CLOCK + 600; scanWith({ [500] = 1100, [501] = 2100 })
assert(d.scanArchive[1].id == firstId, "angekündigtes Abbild bleibt gültig (Dauerscan ersetzt es nicht)")
assert(#d.scanArchive == 1, "höchstens ein Abbild je 30 Minuten")
myId = d.scanArchive[1].id

-- Gildenmitglied fragt, wer was hat: Antwort mit Ankündigungen
local before = #sent
msg("L", "GUILD", "Bob-Everlook"); run(6)
assert(#sent > before and find("^A|" .. myId .. "|"), "Antwort auf die Frage")

-- Anfrage nach meinem Scan: Daten über den Gildenkanal (Forever hängt Nachnamen an, Flüstern ist unsicher)
before = #sent
msg("R|Aliarani|" .. myId, "GUILD", "Bob-Everlook"); run(2)
local dmsg = find("^D|" .. myId .. "|1|1|")
assert(dmsg and dmsg.channel == "GUILD" and dmsg.target == nil, "Daten über den Gildenkanal")
-- Anfrage an jemand anderen: keine Antwort
before = #sent
msg("R|Carla|" .. myId, "GUILD", "Bob-Everlook"); run(2)
assert(#sent == before, "nicht an mich gerichtet")

-- Drossel: großes Abbild in 20 Stücken, Stoß von 8, dann 1,5 pro Sekunde; Drosselung durch das Spiel
d.scanArchive[1].data = string.rep("1:::a:b;", 600) -- 4800 Zeichen = 21 Stücke
before = #sent
throttleNext = 1
msg("R|Aliarani|" .. myId, "GUILD", "Bob-Everlook")
local burst = #sent - before
assert(burst == 0, "erstes Senden vom Spiel gedrosselt: " .. burst)
run(3.5)
local afterBurst = #sent - before
assert(afterBurst >= 3 and afterBurst < 21, "nach der Drosselung langsam weiter: " .. afterBurst)
run(30)
assert(#sent - before == 21, "alle Stücke kommen an: " .. (#sent - before))

-- Bob kündigt einen neueren Komplett-Scan an: Hinweis und automatische Anfrage
local bobT = CLOCK + 3600
local bobData = M.GuildEncode({ { id = 500, l = 0, s = 0, p = 1200, q = 30 }, { id = 501, l = 0, s = 0, p = 2400, q = 8 },
  { id = 502, l = 0, s = 0, p = 999999, q = 1 } })
msg(string.format("A|%d|%d|K|3|%d", bobT, bobT, #bobData), "GUILD", "Bob-Everlook")
assert(said("Bob hat einen Komplett%-Scan geteilt"), "Hinweis im Chat")
assert(find("^R|Bob|" .. bobT .. "$"), "automatisch angefragt")
-- nicht angefragte Daten werden verworfen
msg("D|777|1|1|" .. bobData, "WHISPER", "Eve-Everlook")
assert(not d.guildImported or not d.guildImported["Eve:777"], "nicht angefragt: verworfen")
-- Bobs Daten in zwei Stücken
local half = math.floor(#bobData / 2)
CLOCK = CLOCK + 60
msg(string.format("D|%d|2|2|%s", bobT, bobData:sub(half + 1)), "WHISPER", "Bob-Everlook")
assert(not d.guildImported or not d.guildImported["Bob:" .. bobT], "erst nach dem letzten Stück")
msg(string.format("D|%d|1|2|%s", bobT, bobData:sub(1, half)), "WHISPER", "Bob-Everlook")
assert(d.guildImported["Bob:" .. bobT], "übernommen")
assert(said("Scan von Bob übernommen"), "Meldung")
-- Fußzeile: letzter Austausch
local gi = rawget(GoldFlipFrame, "guildInfo")
assert(gi and gi.shown and gi.text.text:find("von Bob erhalten"), "Hinweis in der Fußzeile: " .. tostring(gi and gi.text.text))
assert(d.guildLast.outTo == "Bob" and d.guildLast.outN, "gesendet gemerkt")
gi.scripts.OnEnter(gi)
gi.scripts.OnClick(gi)
local h = d.history["500:0:0:0"]
assert(h[#h] == 1200, "neuer als der eigene Verlauf: auch in den Preisverlauf")
assert(d.history["502:0:0:0"] == nil or d.history["502:0:0:0"][1] == 999999, "neues Item ohne Median wird übernommen")
local w, hr = tonumber(os.date("%w", bobT)), tonumber(os.date("%H", bobT))
assert(d.coverageShared[w][hr] == 1, "Stunde mit Gildendaten markiert")
assert(not (d.coverage[w] and d.coverage[w][hr]), "eigene Abdeckung bleibt unberührt")

-- Ausreißer gegen den eigenen Median werden verworfen
local bad = M.GuildEncode({ { id = 500, l = 0, s = 0, p = 50000, q = 1 } })
M.GuildImport({ from = "Mallory", id = 1, t = CLOCK + 7200 }, bad)
h = d.history["500:0:0:0"]
assert(h[#h] ~= 50000, "zehnfacher Preis wird nicht übernommen")

-- Rhythmus: Gildenscans eines schon vergangenen Tages bilden einen eigenen Vergleichstag
local L = ns.L
local db2 = { season = {} }
local function at(day, hour) return os.time({ year = 2026, month = 11, day = day, hour = hour, min = 10, sec = 0 }) end
L.RecordSeason(db2, "500:0:0:0", 500, 1000, 10, at(29, 12)) -- heute läuft
L.RecordSeasonShared(db2, "500:0:0:0", 500, 1100, 10, at(28, 13))
L.RecordSeasonShared(db2, "500:0:0:0", 500, 900, 10, at(28, 19))
local s = db2.season["500:0:0:0"]
assert(s.ext and s.ext[20261128] and s.day.d == 20261129, "vergangener Tag gesammelt, heute bleibt offen")
L.FinalizeShared(db2)
assert(s.h[13].n == 1 and s.h[19].n == 1 and s.h[19].s < 0 and not s.ext and s.day.d == 20261129, "als Vergleichstag ausgewertet")
assert(s.pd == 1 and #s.lv == 1, "ein Tagesniveau")
-- neuerer Tag: zählt wie ein eigener Scan
L.RecordSeasonShared(db2, "500:0:0:0", 500, 1000, 10, at(30, 12))
assert(s.day.d == 20261130, "neuer Tag übernommen")

-- Marker in der Scan-Abdeckung
d.finance.view = "RHYTHM"; d.finance.coverage = true
local F = GoldFlipFrame
F.tabs[7].scripts.OnClick(F.tabs[7])
local cell
for _, c in ipairs(F.coverage.cells) do if c.w == w and c.h == hr then cell = c end end
assert(cell and cell.dot.shown and cell.shared == 1, "violetter Punkt")
cell.scripts.OnEnter(cell)

-- Fenster "Scans aus der Gilde"
SlashCmdList.GOLDFLIP("gilde")
-- Speichern: Abdeckung der Gilde bleibt erhalten
ns.L.SaveRhythm(d)

-- Schalter: Teilen aus
F.gearBtn.scripts.OnClick(F.gearBtn)
local tg
for _, f in ipairs(allFrames) do if rawget(f, "label") and type(f.label) == "table" and f.label.text == "Scans mit der Gilde teilen" then tg = f end end
d.settings.guildShare = false
assert(M.GuildAsk() == false, "aus: keine Fragen an die Gilde")
M.RefreshGuildInfo()
assert(not rawget(GoldFlipFrame, "guildInfo").shown, "Teilen aus: kein Hinweis")
before = #sent
scanWith({ [500] = 1000 })
assert(#sent == before, "aus: keine Ankündigung")
-- Download ohne Antwort wird nach 10 Minuten aufgegeben
d.settings.guildShare = true
local ghost = { from = "Geist", id = 42, t = CLOCK, n = 1 }
assert(M.GuildRequest(ghost) and M.Guild.downloads["Geist:42"])
assert(M.GuildRequest(ghost) == false, "nicht doppelt")
CLOCK = CLOCK + 700
M.GuildPurge()
assert(not M.Guild.downloads["Geist:42"], "aufgegeben")
-- unzustellbare Nachricht (kein Drosseln) wird verworfen und blockiert nichts
d.settings.guildShare = true
before = #sent
failNext = 6 -- TargetRequired
M.GuildSend("WHISPER", "Weg-Everlook", "D|1|1|1|x")
M.GuildSend("GUILD", nil, "L")
run(5)
assert(#sent == before + 1 and sent[#sent].text == "L", "verworfen, die nächste Nachricht geht raus")
-- automatisch höchstens alle 30 Minuten je Absender
before = #sent
local t2 = CLOCK + 60
msg(string.format("A|%d|%d|S|3|30", t2, t2), "GUILD", "Bob-Everlook")
assert(not find("^R|Bob|" .. t2 .. "$"), "Bob vor weniger als 30 Minuten automatisch geholt: nicht schon wieder")
-- Stücknummern außerhalb des Bereichs werden ignoriert
local g2 = { from = "Zed", id = 99, t = CLOCK, n = 1 }
assert(M.GuildRequest(g2))
msg("D|99|0|2|abc", "WHISPER", "Zed-Everlook")
msg("D|99|3|2|abc", "WHISPER", "Zed-Everlook")
assert(M.Guild.downloads["Zed:99"].got == 0, "ungültige Stücke zählen nicht")
msg("D|99|1|2|1:::a:b;", "WHISPER", "Zed-Everlook")
msg("D|99|2|3|xx", "WHISPER", "Zed-Everlook")
assert(M.Guild.downloads["Zed:99"].got == 1, "Gesamtzahl darf sich nicht ändern")
-- Zwischenspeicher der Stufen: gerundete Ziele, gleiche Tabelle
local protS
for _, sp in ipairs(ns.CLASSES.PALADIN.specs) do if sp.id == "PROT" then protS = sp end end
local c1 = { hit = 4.4424, shit = 1.18, exp = 4.44, exp2 = 4.44, def = 391.2 }
local c2 = { hit = 4.4431, shit = 1.21, exp = 4.43, exp2 = 4.43, def = 390.8 }
local t1 = ns.TiersFor(protS, c1)
assert(t1 == ns.TiersFor(protS, c2) and t1.hit[1][1] == 4.4 and t1.def[1][1] == 391, "gerundet und wiederverwendet")
-- Tagesniveaus bleiben nach Zeit geordnet, auch wenn ein älterer Tag nachträglich ausgewertet wird
local db3 = { season = {} }
L.RecordSeason(db3, "500:0:0:0", 500, 1000, 10, at(29, 12))
L.FinalizeSeasonDays(db3, at(30, 12))
L.RecordSeasonShared(db3, "500:0:0:0", 500, 1000, 10, at(20, 12)) -- kein offener Tag: wird zum offenen Tag
L.FinalizeSeasonDays(db3, at(30, 12))
local lv = db3.season["500:0:0:0"].lv
assert(#lv == 2 and lv[1].t < lv[2].t, "nach Zeit geordnet")
print("ALLE GILDEN-TESTS OK")
