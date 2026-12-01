-- Gilde: Zonenwechsel mit Ladebildschirm während einer Übertragung (ab 1.34, Branch gilden-komplettscans).
-- Absender: hält im Ladebildschirm an und sendet danach weiter, ohne Verlust und ohne Doppeltes.
-- Empfänger: fragt nach dem Ladebildschirm sofort nur nach den fehlenden Stücken ("R|Ziel|id|6-8,12").
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function UnitName(u) if u == "player" then return "Aliarani" end end
function GetInventoryItemLink() return nil end
function IsInGuild() return true end
C_Item.GetItemInfoInstant = function(x) if type(x) == "number" then return x, "", "", "", 0, 4, 0 end end
local sent = {}
C_ChatInfo = {
  RegisterAddonMessagePrefix = function() return true end,
  SendAddonMessage = function(_, text, channel, target) sent[#sent + 1] = { text = text, channel = channel, target = target } return 0 end,
}
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local M = ns.Market
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD"); run(25)
local d = GoldFlipDB
local function seqs(id)
  local out = {}
  for _, s in ipairs(sent) do
    local i = s.text:match("^D|" .. id .. "|(%d+)|")
    if i then out[#out + 1] = tonumber(i) end
  end
  return out
end
local function msg(text, channel, sender) fire("CHAT_MSG_ADDON", "GoldFlip", text, channel, sender) end

-- eigener großer Scan zum Teilen
AuctionHouseFrame = CreateFrame("Frame", nil); AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW")
AH.pages = { {} }
for i = 0, 499 do
  table.insert(AH.pages[1], { itemKey = { itemID = 2000 + i, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = 7000 + i, totalQuantity = 1 })
end
GoldFlipFrame.scanBtn.scripts.OnClick(GoldFlipFrame.scanBtn); run(10)
local mine = d.scanArchive[1]
local total = math.ceil(#mine.data / 230)
assert(total >= 20, "genug Stücke: " .. total)

-- 1) Absender wechselt mitten in der Übertragung die Zone
sent = {}
msg("R|Aliarani|" .. mine.id, "GUILD", "Malthael Nachtbann"); run(3)
local before = #seqs(mine.id)
assert(before > 0 and before < total, "läuft: " .. before .. "/" .. total)
fire("PLAYER_LEAVING_WORLD")
run(20)
assert(#seqs(mine.id) == before, "im Ladebildschirm wird nichts gesendet")
fire("PLAYER_ENTERING_WORLD")
run(60)
local got = seqs(mine.id)
assert(#got == total, "danach weiter bis zum Ende, nichts doppelt: " .. #got .. "/" .. total)
for i, s in ipairs(got) do assert(s == i, "in der richtigen Reihenfolge") end

-- 2) Lückenanfrage: nur die genannten Stücke, offene Bereiche bis zum Ende
sent = {}
msg("R|Aliarani|" .. mine.id .. "|3-4,7," .. (total - 1) .. "-", "GUILD", "Malthael Nachtbann"); run(30)
got = seqs(mine.id)
assert(#got == 5 and got[1] == 3 and got[2] == 4 and got[3] == 7 and got[4] == total - 1 and got[5] == total,
  "nur die Lücken: " .. table.concat(got, ","))
-- Lückenanfrage während das Stück noch in der Warteschlange steht: nicht doppelt
sent = {}
msg("R|Aliarani|" .. mine.id, "GUILD", "Bob Kurz")
msg("R|Aliarani|" .. mine.id .. "|" .. total, "GUILD", "Bob Kurz")
run(60)
assert(#seqs(mine.id) == total, "Stücke aus der Warteschlange nicht doppelt")

-- 3) Empfänger wechselt die Zone: fragt danach sofort nach genau den fehlenden Stücken
local t = CLOCK + 3600
CLOCK = t + 60
local parts = {}
for i = 1, 12 do parts[i] = string.format("%d:::%s:1;", i == 1 and 900 or 1, "a" .. i) end
local data = table.concat(parts)
local size = math.ceil(#data / 12)
msg(string.format("A|%d|%d|S|12|%d", t, t, #data), "GUILD", "Malthael Nachtbann")
assert(M.Guild.downloads["Malthael Nachtbann:" .. t], "angefragt")
local function chunk(i) return string.format("D|%d|%d|12|%s", t, i, data:sub((i - 1) * size + 1, i * size)) end
for _, i in ipairs({ 1, 2, 3, 4, 5, 9, 10, 11 }) do msg(chunk(i), "GUILD", "Malthael Nachtbann") end
fire("PLAYER_LEAVING_WORLD")
sent = {}
fire("PLAYER_ENTERING_WORLD")
local r = sent[#sent]
assert(r and r.text == "R|Malthael Nachtbann|" .. t .. "|6-8,12-", "sofort nur die Lücken: " .. tostring(r and r.text))
for _, i in ipairs({ 6, 7, 8, 12 }) do msg(chunk(i), "GUILD", "Malthael Nachtbann") end
assert(M.GuildImported({ from = "Malthael Nachtbann", id = t }), "danach vollständig übernommen")

-- 4) Sehr viele Lücken: passt nicht in eine Nachricht, dann ab der ersten Lücke
local t2 = t + 100
msg(string.format("A|%d|%d|S|1|1", t2, t2), "GUILD", "Dora Lang")
M.GuildRequest(M.Guild.list["Dora Lang:" .. t2])
for i = 1, 300, 2 do msg(string.format("D|%d|%d|300|x", t2, i), "GUILD", "Dora Lang") end
sent = {}
fire("PLAYER_ENTERING_WORLD")
r = sent[#sent]
assert(r and r.text == "R|Dora Lang|" .. t2 .. "|2-" and #r.text <= 255, "ab der ersten Lücke: " .. tostring(r and r.text))
print("ALLE ZONENWECHSEL-TESTS OK")
