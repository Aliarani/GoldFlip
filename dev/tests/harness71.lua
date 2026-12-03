-- Gilde, ab 1.35.2: je Absender eine Anfrage (weitere vorgemerkt, danach von selbst), veraltete Scans verschwinden
-- ("N" = nicht mehr da, höchstens 6 je Absender), kurze Nachrichten vor Datenstücken, bekannte neuere Scans werden
-- auch nach dem Login automatisch geholt.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function UnitName(u) if u == "player" then return "Aliarani" end end
function GetInventoryItemLink() return nil end
function IsInGuild() return true end
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, 7, 0 end end
local sent = {}
local function msg(text, channel, sender) fire("CHAT_MSG_ADDON", "GoldFlip", text, channel, sender) end
C_ChatInfo = {
  RegisterAddonMessagePrefix = function() return true end,
  SendAddonMessage = function(_, text, channel, target)
    sent[#sent + 1] = { text = text, channel = channel, target = target }
    return 0
  end,
}
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local M = ns.Market
local G = M.Guild
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local d = GoldFlipDB
run(40) -- Probe ohne Echo (Format 1), "L" an die Gilde
local function count(pat) local n = 0 for _, s in ipairs(sent) do if s.text:find(pat) then n = n + 1 end end return n end
local function items(base, n)
  local l = {}
  for i = 1, n do l[i] = { id = base + i, l = 0, s = 0, p = 3000 + i, q = 1 } end
  return M.GuildEncode(l)
end
local function deliver(from, id, data)
  local total = math.ceil(#data / 230)
  for i = 1, total do msg(string.format("D|%d|%d|%d|%s", id, i, total, data:sub((i - 1) * 230 + 1, i * 230)), "GUILD", from) end
end
d.settings.guildFill = false
d.lastScanAt = CLOCK - 3 * 86400

-- 1) je Absender eine Anfrage: der zweite Scan von Deralas ist vorgemerkt und kommt danach von selbst
local T1, T2 = CLOCK - 600, CLOCK - 3600
d.settings.guildAuto = false
sent = {}
msg(string.format("A|%d|%d|S|20|100", T1, T1), "GUILD", "Deralas Flinkfuss")
msg(string.format("A|%d|%d|S|20|100", T2, T2), "GUILD", "Deralas Flinkfuss")
local k1, k2 = "Deralas Flinkfuss:" .. T1, "Deralas Flinkfuss:" .. T2
assert(M.GuildRequest(G.list[k1]), "erster angefragt")
assert(not M.GuildRequest(G.list[k2]), "zweiter vom selben Absender nicht")
assert(G.list[k2].want and not G.downloads[k2] and count("^R|Deralas Flinkfuss|" .. T2) == 0, "vorgemerkt")
-- Fenster und Tooltip zeigen "vorgemerkt"
M.ShowGuildWindow()
local lines = {}
for _, l in ipairs(M.GuildStatusLines()) do lines[#lines + 1] = l[1] end
assert(table.concat(lines, "\n"):find("Vorgemerkt: 1 Scan"), "Tooltip: vorgemerkt")
-- von einem anderen Absender parallel
local T3 = CLOCK - 900
msg(string.format("A|%d|%d|S|20|100", T3, T3), "GUILD", "Mara Andere")
assert(M.GuildRequest(G.list["Mara Andere:" .. T3]), "anderer Absender parallel")
-- erster fertig: der vorgemerkte kommt gleich danach dran
deliver("Deralas Flinkfuss", T1, items(100, 20))
assert(M.GuildImported(G.list[k1]), "erster übernommen")
run(3)
assert(G.downloads[k2] and count("^R|Deralas Flinkfuss|" .. T2) == 1, "danach der vorgemerkte")
deliver("Deralas Flinkfuss", T2, items(200, 20))
assert(M.GuildImported(G.list[k2]), "zweiter übernommen")

-- 2) gespeicherte Merker aus der letzten Sitzung: nach dem Login meldet sich der Absender, nur einer wird angefragt
local T4, T5 = CLOCK - 300, CLOCK - 200
G.list["Kai Alt:" .. T4] = { from = "Kai Alt", id = T4, t = T4, n = 20, kind = "scan", seen = CLOCK - 9000, want = true, wantAt = 1 }
G.list["Kai Alt:" .. T5] = { from = "Kai Alt", id = T5, t = T5, n = 20, kind = "scan", seen = CLOCK - 9000, want = true, wantAt = 2 }
sent = {}
msg(string.format("A|%d|%d|S|20|100", T5, T5), "GUILD", "Kai Alt")
msg(string.format("A|%d|%d|S|20|100", T4, T4), "GUILD", "Kai Alt")
assert(count("^R|Kai Alt|") == 1, "nur eine Anfrage an Kai: " .. count("^R|Kai Alt|"))

-- 3) "N": der Absender hat den Scan nicht mehr -> aus der Liste, der nächste vorgemerkte kommt dran
local kaiFirst = G.downloads["Kai Alt:" .. T5] and T5 or T4
local kaiOther = kaiFirst == T5 and T4 or T5
msg("N|" .. kaiFirst, "GUILD", "Kai Alt")
assert(not G.list["Kai Alt:" .. kaiFirst] and not G.downloads["Kai Alt:" .. kaiFirst], "nicht mehr da: entfernt")
run(3)
assert(G.downloads["Kai Alt:" .. kaiOther], "danach der andere")
-- N von jemand anderem für einen Scan, den wir nicht kennen: nichts passiert
msg("N|12345", "GUILD", "Fremd Name")

-- 4) als Absender: Anfrage nach einem Scan, den es nicht mehr gibt -> "N" (einmal je Minute)
sent = {}
msg("R|Aliarani|777", "GUILD", "Bob Frag")
msg("Q|Aliarani|777", "GUILD", "Cleo Frag")
run(3)
assert(count("^N|777$") == 1, "einmal nicht mehr da")
CLOCK = CLOCK + 61
msg("R|Aliarani|777", "GUILD", "Bob Frag"); run(3)
assert(count("^N|777$") == 2, "nach einer Minute wieder")

-- 5) höchstens 6 je Absender: ältere fallen weg (sie hat er nicht mehr)
for i = 1, 8 do
  local t = CLOCK - i * 1800
  msg(string.format("A|%d|%d|S|5|50", t, t), "GUILD", "Vera Viel")
end
local nV = 0
for _, e in pairs(G.list) do if e.from == "Vera Viel" then nV = nV + 1 end end
assert(nV == 6, "nur die 6 neuesten: " .. nV)
assert(not G.list["Vera Viel:" .. (CLOCK - 8 * 1800)] and G.list["Vera Viel:" .. (CLOCK - 1800)], "die ältesten weg")
-- Liste aus der letzten Sitzung: beim Laden aufgeräumt
for i = 1, 9 do
  local t = CLOCK - i * 1700
  d.guildSeen["Wim Voll:" .. t] = { from = "Wim Voll", id = t, t = t, n = 5, kind = "scan", seen = CLOCK }
end
assert(M.GuildPruneStale("Wim Voll") == 3, "drei veraltete")

-- 6) kurze Nachrichten vor Datenstücken
G.out = {}
G.pumping = true -- Warteschlange anhalten, nur die Reihenfolge prüfen
for i = 1, 5 do M.GuildSend("GUILD", nil, "D|1|" .. i .. "|5|x", "D1", i) end
M.GuildSend("GUILD", nil, "A|9|9|S|1|1")
M.GuildSend("GUILD", nil, "B|9|9|S|1")
assert(G.out[1].text == "D|1|1|5|x" and G.out[2].text == "A|9|9|S|1|1" and G.out[3].text == "B|9|9|S|1"
  and G.out[4].text == "D|1|2|5|x", "Ankündigungen vor den Stücken, Platz 1 bleibt, Reihenfolge bleibt")
G.out, G.pumping = {}, false

-- 7) nach dem Login: schon bekannter Scan, neuer als die eigenen Daten, wird automatisch geholt (auch ohne Lückenfüllen)
G.downloads, G.lastAuto = {}, {}
for k in pairs(G.list) do G.list[k] = nil end -- nur die Scans dieses Abschnitts
d.settings.guildAuto, d.settings.guildFill = true, false
d.lastScanAt = CLOCK - 7200
local T6, T7 = CLOCK - 120, CLOCK - 3000
G.list["Nora Neu:" .. T6] = { from = "Nora Neu", id = T6, t = T6, n = 5, kind = "scan", seen = CLOCK }
G.list["Nora Neu:" .. T7] = { from = "Nora Neu", id = T7, t = T7, n = 5, kind = "scan", seen = CLOCK }
G.list["Otto Alt:" .. (CLOCK - 9000)] = { from = "Otto Alt", id = CLOCK - 9000, t = CLOCK - 9000, n = 5, kind = "scan", seen = CLOCK }
sent = {}
assert(M.GuildFillNext(), "etwas geholt")
assert(G.downloads["Nora Neu:" .. T6] and not G.downloads["Nora Neu:" .. T7], "der neueste von Nora, einer je Absender")
assert(not G.downloads["Otto Alt:" .. (CLOCK - 9000)], "älter als die eigenen Daten: nicht")
-- fertig: der nächste neuere von Nora erst nach 15 Minuten (sonst lädt ein Dauerscan ständig)
deliver("Nora Neu", T6, items(400, 5))
run(3)
assert(not G.downloads["Nora Neu:" .. T7], "nicht sofort der nächste")
CLOCK = CLOCK + 901
M.GuildFillNext()
assert(G.downloads["Nora Neu:" .. T7], "nach 15 Minuten")
d.settings.guildAuto = false
print("ALLE TESTS ZU VORMERKEN, VERALTETEN SCANS UND REIHENFOLGE OK")
