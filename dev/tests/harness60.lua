-- Gilde mit Forever-Namen und kompletten Scans (ab 1.34, Branch gilden-komplettscans).
-- Forever schickt als Absender "Vorname Nachname" ("Malthael Nachtbann"), UnitName liefert nur
-- "Malthael". Vorher blieb deshalb jede Anfrage unbeantwortet ("angefragt", kein violetter Punkt) und
-- eigene Scans standen in der Liste. Jetzt zählt der Vorname; Daten laufen über den Gildenkanal.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function UnitName(u) if u == "player" then return "Aliarani" end end
function GetInventoryItemLink() return nil end
function IsInGuild() return true end
-- unter 600 Handwerkswaren (Rhythmus), ab 600 Rüstung (zählt nicht für den Rhythmus)
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, x < 600 and 7 or 4, 0 end end
local sent = {}
C_ChatInfo = {
  RegisterAddonMessagePrefix = function() return true end,
  SendAddonMessage = function(_, text, channel, target) sent[#sent + 1] = { text = text, channel = channel, target = target } return 0 end,
}
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local M = ns.Market
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(25)
local d = GoldFlipDB
local function count(pat) local n = 0 for _, s in ipairs(sent) do if s.text:find(pat) then n = n + 1 end end return n end
local function last(pat) for i = #sent, 1, -1 do if sent[i].text:find(pat) then return sent[i] end end end
local function msg(text, channel, sender) fire("CHAT_MSG_ADDON", "GoldFlip", text, channel, sender) end

-- 1) Komplette Scans: alle Items im Abbild, nicht nur Handwerkswaren
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
AH.pages = { { { itemKey = { itemID = 500, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 1000, totalQuantity = 5 } } }
for i = 0, 299 do
  table.insert(AH.pages[1], { itemKey = { itemID = 1000 + i, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 5000 + i, totalQuantity = 2 })
end
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
local mine = d.scanArchive[1]
assert(mine and mine.n == 301, "alle 301 Items im Abbild: " .. tostring(mine and mine.n))
local total = math.ceil(#mine.data / 230)
assert(total > 8, "groß genug für mehrere Stöße: " .. total)

-- 2) Eigene Nachrichten kommen über den Gildenkanal zurück, mit Nachnamen: ignorieren
msg(string.format("A|%d|%d|S|301|%d", mine.id, mine.t, #mine.data), "GUILD", "Aliarani Ithildin")
assert(not next(M.Guild.list), "eigener Scan steht nicht in der Liste")

-- 3) Anfrage mit Nachnamen im Ziel: wird beantwortet, über den Gildenkanal, und nur einmal gesendet
sent = {}
msg("R|Aliarani Ithildin|" .. mine.id, "GUILD", "Malthael Nachtbann")
msg("R|Aliarani Ithildin|" .. mine.id, "GUILD", "Bob Kurz") -- fragt mitten in der Übertragung: liest mit
run(60)
assert(count("^D|" .. mine.id .. "|") == total, "jedes Stück genau einmal: " .. count("^D|" .. mine.id .. "|") .. "/" .. total)
assert(last("^D|").channel == "GUILD" and last("^D|").target == nil, "Daten über den Gildenkanal")
assert(d.guildLast.outTo == "Bob Kurz", "letzter Austausch in der Fußzeile")
-- danach (Übertragung vorbei) eine neue Anfrage: wird wieder gesendet
msg("R|Aliarani|" .. mine.id, "GUILD", "Bob Kurz"); run(60)
assert(count("^D|" .. mine.id .. "|") == 2 * total, "erneute Anfrage nach dem Ende: neu gesendet")

-- 4) Scan von "Malthael Nachtbann" holen und übernehmen: Preisverlauf auch für Rüstung, violetter Punkt
local t = CLOCK + 3600
CLOCK = t + 60
local data = M.GuildEncode({ { id = 600, l = 0, s = 0, p = 4800, q = 3 }, { id = 500, l = 0, s = 0, p = 990, q = 7 } })
local half = math.floor(#data / 2)
sent = {}
msg(string.format("A|%d|%d|S|2|%d", t, t, #data), "GUILD", "Malthael Nachtbann")
local r = last("^R|")
assert(r and r.text == "R|Malthael Nachtbann|" .. t, "automatisch angefragt: " .. tostring(r and r.text))
msg(string.format("D|%d|1|2|%s", t, data:sub(1, half)), "GUILD", "Malthael Nachtbann")
-- Stück 2 verpasst: nach 25 Sekunden Stille fragt GoldFlip erneut
run(26)
assert(count("^R|Malthael Nachtbann|") == 2, "nachgefragt")
msg(string.format("D|%d|2|2|%s", t, data:sub(half + 1)), "GUILD", "Malthael Nachtbann")
assert(M.GuildImported({ from = "Malthael Nachtbann", id = t }), "übernommen")
assert(d.history["600:0:0:0"] and d.history["600:0:0:0"][#d.history["600:0:0:0"]] == 4800, "Preisverlauf auch für Rüstung")
local w, h = tonumber(date("%w", t)), tonumber(date("%H", t))
assert(d.coverageShared and d.coverageShared[w] and d.coverageShared[w][h] == 1, "violetter Punkt in der Scan-Abdeckung")

-- 5) Absender antwortet nie: dreimal nachfragen, dann aufgeben
sent = {}
msg(string.format("A|%d|%d|S|5|50", t + 5, t + 5), "GUILD", "Carla Stumm")
M.GuildRequest(M.Guild.list["Carla Stumm:" .. (t + 5)])
run(200)
assert(count("^R|Carla Stumm|") == 4, "eine Anfrage und drei Nachfragen: " .. count("^R|Carla Stumm|"))
assert(not M.Guild.downloads["Carla Stumm:" .. (t + 5)], "danach aufgegeben")
-- 6) /reload mitten im Download: eigener Scan, bekannte Gildenscans und der angefangene Download bleiben
local doraT = t + 10
local doraData = M.GuildEncode({ { id = 700, l = 0, s = 0, p = 3000, q = 1 }, { id = 701, l = 0, s = 0, p = 3100, q = 1 } })
local dh = math.floor(#doraData / 2)
msg(string.format("A|%d|%d|S|2|%d", doraT, doraT, #doraData), "GUILD", "Dora Lang")
if not M.Guild.downloads["Dora Lang:" .. doraT] then M.GuildRequest(M.Guild.list["Dora Lang:" .. doraT]) end
msg(string.format("D|%d|1|2|%s", doraT, doraData:sub(1, dh)), "GUILD", "Dora Lang")
fire("PLAYER_LOGOUT")
for _, f in ipairs(allFrames) do f.events = {} end -- im Spiel gibt es nach dem Reload nur die neue Sitzung
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(25)
M, d = ns.Market, GoldFlipDB
assert(#d.scanArchive == 1 and d.scanArchive[1].id == mine.id and d.scanArchive[1].n == 301, "eigener Scan überlebt /reload")
assert(M.Guild.list["Malthael Nachtbann:" .. t] and M.Guild.list["Dora Lang:" .. doraT], "bekannte Gildenscans überleben /reload")
assert(not M.Guild.list["Aliarani Ithildin:" .. mine.id], "eigener Scan weiterhin nicht in der Liste")
-- Dora meldet sich wieder (Antwort auf "L"): der unterbrochene Download läuft weiter
sent = {}
msg(string.format("A|%d|%d|S|2|%d", doraT, doraT, #doraData), "GUILD", "Dora Lang")
assert(last("^R|") and last("^R|").text == "R|Dora Lang|" .. doraT, "unterbrochener Download wird fortgesetzt")
msg(string.format("D|%d|1|2|%s", doraT, doraData:sub(1, dh)), "GUILD", "Dora Lang")
msg(string.format("D|%d|2|2|%s", doraT, doraData:sub(dh + 1)), "GUILD", "Dora Lang")
assert(M.GuildImported({ from = "Dora Lang", id = doraT }) and not M.Guild.list["Dora Lang:" .. doraT].want, "übernommen")
-- und das eigene Archiv antwortet nach dem Reload
sent = {}
msg("R|Aliarani|" .. mine.id, "GUILD", "Bob Kurz"); run(60)
assert(count("^D|" .. mine.id .. "|") == total, "eigener Scan nach /reload weiter abrufbar")
print("ALLE GILDEN-NAMEN-TESTS OK")
