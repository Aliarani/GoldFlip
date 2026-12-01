-- Gilde: Wer offline geht, verschwindet aus der Liste (laufender Download wird abgebrochen), und alle
-- 15 Minuten fragt GoldFlip die Gilde nach neuen Scans (ab 1.34, Branch gilden-komplettscans).
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function UnitName(u) if u == "player" then return "Aliarani" end end
function GetInventoryItemLink() return nil end
function IsInGuild() return true end
-- Gildenliste: Name (im Format des Clients), online?
local roster = { { "Aliarani-Everlook", true }, { "Malthael-Everlook", true }, { "Dora-Everlook", true } }
function GetNumGuildMembers() return #roster end
function GetGuildRosterInfo(i) local r = roster[i]; return r[1], "", 0, 60, "", "", "", "", r[2] end
local rosterCalls = 0
C_GuildInfo = { GuildRoster = function() rosterCalls = rosterCalls + 1 end }
local sent = {}
C_ChatInfo = {
  RegisterAddonMessagePrefix = function() return true end,
  SendAddonMessage = function(_, text, channel) sent[#sent + 1] = { text = text, channel = channel } return 0 end,
}
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local M = ns.Market
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local function count(pat) local n = 0 for _, s in ipairs(sent) do if s.text:find(pat) then n = n + 1 end end return n end
local function msg(text, channel, sender) fire("CHAT_MSG_ADDON", "GoldFlip", text, channel, sender) end

-- 1) Nach dem Einloggen fragen, danach alle 15 Minuten; die Gildenliste jede Minute auffrischen
run(25)
assert(count("^L$") == 1, "beim Einloggen gefragt")
run(900)
assert(count("^L$") == 2, "nach 15 Minuten erneut")
run(900)
assert(count("^L$") == 3, "und wieder")
assert(rosterCalls >= 25, "Gildenliste regelmäßig aufgefrischt: " .. rosterCalls)

-- 2) Scans von Malthael und Dora in der Liste, Malthaels wird gerade geladen
local t = CLOCK + 3600
CLOCK = t + 60
msg(string.format("A|%d|%d|S|20|400", t, t), "GUILD", "Malthael Nachtbann")
msg(string.format("A|%d|%d|S|30|600", t + 1, t + 1), "GUILD", "Dora Lang")
local mKey, dKey = "Malthael Nachtbann:" .. t, "Dora Lang:" .. (t + 1)
assert(M.Guild.downloads[mKey], "Malthaels Scan wird geholt")
assert(M.Guild.list[mKey] and M.Guild.list[dKey])

-- 3) Malthael loggt aus: gerade erst gemeldet, darum noch nicht entfernt (Gildenliste kann hinterherhinken)
roster[2][2] = false
fire("GUILD_ROSTER_UPDATE")
assert(M.Guild.list[mKey] and M.Guild.downloads[mKey], "zwei Minuten Schonfrist nach der Meldung")
-- ein paar Minuten später: Eintrag weg, Download abgebrochen, Doras Scan bleibt
CLOCK = CLOCK + 300
fire("GUILD_ROSTER_UPDATE")
assert(not M.Guild.list[mKey] and not M.Guild.downloads[mKey], "ausgeloggt: Eintrag und Download weg")
assert(M.Guild.list[dKey], "wer online ist, bleibt")
-- Stücke, die danach noch eintrudeln, werden verworfen
msg(string.format("D|%d|1|2|abc", t), "GUILD", "Malthael Nachtbann")
assert(not M.GuildImported({ from = "Malthael Nachtbann", id = t }), "nichts übernommen")
-- leere Gildenliste (noch nicht geladen): nichts entfernen
local saved = roster
roster = {}
CLOCK = CLOCK + 300
fire("GUILD_ROSTER_UPDATE")
assert(M.Guild.list[dKey], "ohne geladene Gildenliste bleibt alles")
roster = saved

-- 4) Malthael kommt wieder: neue Ankündigung, wird wieder angeboten und geholt
roster[2][2] = true
msg(string.format("A|%d|%d|S|20|400", t, t), "GUILD", "Malthael Nachtbann")
assert(M.Guild.list[mKey], "wieder in der Liste")
print("ALLE GILDEN-ONLINE-TESTS OK")
