-- GoldFlip: Scans mit der Gilde teilen (Addon-Nachrichten im Gildenkanal, Daten per Flüstern).
-- Aus GoldFlip.lua ausgelagert: jede Datei hat ihr eigenes Limit von 200 lokalen Variablen.
local _, ns = ...
local Market = ns.Market
local core = Market.core
local T = ns.T
local C = T.C
local Print, Median, AddSample = core.Print, core.Median, core.AddSample
local RefreshUI, QueueEvaluate = core.RefreshUI, core.QueueEvaluate
local db, ui
Market.Bind(function(d, u) db, ui = d, u end)

-- Nach jedem vollständigen Markt-Scan landet ein kompaktes Abbild aller Items im Archiv (db.scanArchive,
-- je Realm, höchstens 6 Scans aus 7 Tagen; im Dauerscan höchstens einer je 30 Minuten). GoldFlip kündigt
-- es im Gildenkanal an (unsichtbare Addon-Nachricht "A"). Wer es haben will, fragt per Gildenkanal ("R" mit
-- Zielname), die Daten kommen in Stücken ("D") ebenfalls über den Gildenkanal: Forever hängt an Namen einen
-- Nachnamen an ("Malthael Nachtbann"), ein Flüstern an diesen Namen ist nicht sicher zustellbar. Wer
-- mitten in einer laufenden Übertragung fragt, liest mit; fehlen danach Stücke, fragt er erneut.
-- Beim Einloggen fragt GoldFlip, wer was hat ("L").
-- Eine eigene Drossel hält das Sendetempo (Stoß von 8, dann 1,5 Nachrichten pro Sekunde); meldet das
-- Spiel eine Drosselung, wird später erneut gesendet. Übernommen wird nur von Gildenmitgliedern und nur,
-- was angefragt wurde; Preise weit außerhalb des eigenen Medians werden verworfen.
local PREFIX, CHUNK, KEEP, KEEP_DAYS, BURST, RATE = "GoldFlip", 230, 6, 7, 8, 1.5
local ASK_EVERY = 900 -- alle 15 Minuten die Gilde nach neuen Scans fragen
local G = { list = {}, out = {}, downloads = {}, sending = {}, queued = {}, tokens = BURST, lastAnnounce = 0, lastList = 0 }
Market.Guild = G

local DIG = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
local DV = {}
for i = 1, #DIG do DV[string.sub(DIG, i, i)] = i - 1 end
local function e62(n)
    n = math.floor(n or 0)
    if n == 0 then return "" end
    local neg = n < 0
    if neg then n = -n end
    local out = ""
    while n > 0 do
        local r = n % 62
        out = string.sub(DIG, r + 1, r + 1) .. out
        n = (n - r) / 62
    end
    return (neg and "-" or "") .. out
end
local function d62(str)
    if not str or str == "" then return 0 end
    local neg = string.sub(str, 1, 1) == "-"
    local n = 0
    for i = neg and 2 or 1, #str do n = n * 62 + (DV[string.sub(str, i, i)] or 0) end
    return neg and -n or n
end
local function me() return UnitName and UnitName("player") or "?" end
local function shortName(sender) return (string.match(sender or "", "^([^%-]+)")) or sender end
-- Forever zeigt Namen mit Nachnamen ("Malthael Nachtbann"), UnitName liefert nur "Malthael": verglichen
-- wird deshalb nur der Vorname
local function baseName(n) return (string.match(n or "", "^([^%s%-]+)")) or n end
local function isMe(n) return baseName(n) == baseName(me()) end
Market.GuildBaseName = baseName

-- Liste { id, l, s, p, q } -> Text ("ID-Abstand:Stufe:Suffix:Preis:Menge;" in Basis 62)
function Market.GuildEncode(list)
    table.sort(list, function(a, b)
        if a.id ~= b.id then return a.id < b.id end
        if a.l ~= b.l then return a.l < b.l end
        return a.s < b.s
    end)
    local out, prev = {}, 0
    for i, it in ipairs(list) do
        out[i] = e62(it.id - prev) .. ":" .. e62(it.l) .. ":" .. e62(it.s) .. ":" .. e62(it.p) .. ":" .. e62(it.q) .. ";"
        prev = it.id
    end
    return table.concat(out)
end
function Market.GuildDecode(str)
    local out, id = {}, 0
    for a, l, s, p, q in string.gmatch(str or "", "([^:;]*):([^:;]*):([^:;]*):([^:;]*):([^:;]*);") do
        id = id + d62(a)
        local it = { id = id, l = d62(l), s = d62(s), p = d62(p), q = d62(q) }
        it.key = string.format("%d:%d:%d:0", it.id, it.l, it.s)
        out[#out + 1] = it
    end
    return out
end

local function enabled() return db and db.settings.guildShare ~= false and IsInGuild and IsInGuild() end

-- true = erledigt (gesendet oder verworfen), false = gedrosselt, später nochmal. Nur Drosselung wird
-- wiederholt (höchstens 10-mal); andere Fehler (Empfänger offline, keine Gilde ...) werden verworfen,
-- sonst blockierte eine einzige unzustellbare Nachricht die ganze Warteschlange.
local THROTTLED = { [3] = true, [8] = true } -- AddonMessageThrottle, ChannelThrottle
do
    local E = Enum and Enum.SendAddonMessageResult
    if E then
        if E.AddonMessageThrottle then THROTTLED[E.AddonMessageThrottle] = true end
        if E.ChannelThrottle then THROTTLED[E.ChannelThrottle] = true end
    end
end
local function SendRaw(m)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return true end -- ohne Schnittstelle verwerfen
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, m.text, m.channel, m.target)
    if not ok or res == nil or res == true or res == 0 then return true end
    local throttled = res == false or THROTTLED[res]
    if not throttled then return true end
    m.tries = (m.tries or 0) + 1
    return m.tries > 10
end
local function Pump()
    G.pumping = false
    if G.paused then return end -- Ladebildschirm: nichts ins Leere senden, danach geht es weiter
    local now = GetTime and GetTime() or time()
    G.tokens = math.min(BURST, G.tokens + (now - (G.refill or now)) * RATE)
    G.refill = now
    while G.tokens >= 1 and #G.out > 0 do
        if not SendRaw(G.out[1]) then G.tokens = 0; G.backoff = now break end -- gedrosselt: später nochmal
        local m = table.remove(G.out, 1)
        if m.id then
            G.sending[m.id] = (G.sending[m.id] or 1) - 1
            if m.seq and G.queued[m.id] then G.queued[m.id][m.seq] = nil end
        end
        G.tokens = G.tokens - 1
    end
    if #G.out > 0 then
        G.pumping = true
        C_Timer.After(G.backoff == now and 3 or 0.5, Pump)
    end
end
local function Send(channel, target, text, id, seq)
    G.out[#G.out + 1] = { channel = channel, target = target, text = text, id = id, seq = seq }
    if id then G.sending[id] = (G.sending[id] or 0) + 1 end
    if id and seq then G.queued[id] = G.queued[id] or {}; G.queued[id][seq] = true end
    if not G.pumping then Pump() end
end
Market.GuildSend = Send

local KIND = { complete = "K", scan = "S" }
local KIND_NAME = { K = "Komplett-Scan", S = "Scan" }
local function Announce(e)
    Send("GUILD", nil, string.format("A|%d|%d|%s|%d|%d", e.id, e.t, KIND[e.kind] or "S", e.n, #e.data))
end

-- eigenen Scan archivieren und ankündigen (aus FinishScanBody, nur vollständige Markt-Scans)
function Market.GuildArchive(results, complete)
    if not enabled() then return end
    local now = time()
    if type(db.scanArchive) ~= "table" then db.scanArchive = {} end
    local arch = {}
    for _, e in ipairs(db.scanArchive) do
        if type(e) == "table" and now - (e.t or 0) <= KEEP_DAYS * 86400 then arch[#arch + 1] = e end
    end
    table.sort(arch, function(a, b) return a.t > b.t end)
    -- Dauerscan: höchstens ein Abbild je 30 Minuten. Das vorhandene bleibt (es kann schon angekündigt
    -- und angefragt sein); Komplett-Scans kommen immer dazu.
    if arch[1] and now - arch[1].t < 1800 and not complete then return end
    local list = {}
    for _, r in ipairs(results or {}) do
        local ik = r.itemKey
        if ik and ik.itemID and r.minPrice and r.minPrice > 0 then
            list[#list + 1] = { id = ik.itemID, l = ik.itemLevel or 0, s = ik.itemSuffix or 0, p = r.minPrice,
                                q = r.totalQuantity or 0 }
        end
    end
    if #list == 0 then return end
    local entry = { id = now, t = now, kind = complete and "complete" or "scan", n = #list, data = Market.GuildEncode(list) }
    table.insert(arch, 1, entry)
    while #arch > KEEP do table.remove(arch) end
    -- in derselben Tabelle ändern: db.scanArchive zeigt auf den Realm-Ordner (eine neue Tabelle ginge
    -- beim Speichern verloren)
    local store = db.scanArchive
    wipe(store)
    for i, x in ipairs(arch) do store[i] = x end
    G.lastAnnounce = now
    Announce(entry)
end

-- Scan aus der Gilde übernehmen
function Market.GuildImport(entry, data)
    if not db then return 0 end
    if Market.FlushStore then Market.FlushStore() end -- eigenen Scan erst fertig speichern
    local items = Market.GuildDecode(data)
    local t = entry.t
    local fresh = t > (db.lastRecordAt or 0) + 600 -- neuer als der eigene Preisverlauf: auch dorthin
    local n = 0
    for _, it in ipairs(items) do
        local h = db.history[it.key]
        local med = h and #h > 0 and Median(h)
        if not med or (it.p <= med * 10 and it.p >= med / 10) then
            if fresh then AddSample(it.key, it.p) end
            ns.L.RecordDaily(db, it.key, it.p, t)
            ns.L.RecordSeasonShared(db, it.key, it.id, it.p, it.q, t)
            n = n + 1
        end
    end
    ns.L.RecordCoverageShared(db, t)
    if type(db.guildImported) ~= "table" then db.guildImported = {} end
    db.guildImported[entry.from .. ":" .. entry.id] = time()
    entry.want = nil
    Market.GuildRemember("in", entry.from, t, n)
    wipe(Market.seasonCache)
    -- Tage aus der Vergangenheit erst nach einer ruhigen Minute auswerten: so passen Scans mehrerer
    -- Gildenmitglieder vom selben Tag zusammen
    G.finToken = (G.finToken or 0) + 1
    local tk = G.finToken
    C_Timer.After(120, function() if tk == G.finToken and db then ns.L.FinalizeShared(db) end end)
    QueueEvaluate("MARKET")
    if db.settings.guildNotify ~= false then
        Print(string.format("Scan von %s übernommen (%s, %d Items).", entry.from, date("%d.%m. %H:%M", t), n))
    end
    RefreshUI()
    if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
    return n
end

-- Hinweis in der Fußzeile: letzter Austausch (erhalten oder gesendet), bleibt über /reload erhalten
local function stamp(t)
    return (date("%d.%m.", t) == date("%d.%m.") and "" or date("%d.%m. ", t)) .. date("%H:%M", t)
end
function Market.RefreshGuildInfo()
    local gi = ui and rawget(ui, "guildInfo")
    if not gi then return end
    local g = db and db.guildLast
    if type(g) ~= "table" or db.settings.guildShare == false or not (g.inAt or g.outAt) then gi:Hide() return end
    local txt
    if (g.inAt or 0) >= (g.outAt or 0) then
        txt = string.format("%s von %s erhalten", stamp(g.inAt), g.inFrom or "?")
    else
        txt = string.format("%s an %s gesendet", stamp(g.outAt), g.outTo or "?")
    end
    gi.text:SetText("|cffbf73ffGilde:|r " .. txt)
    gi:Show()
end
function Market.GuildInfoTooltip(owner)
    local g = db and db.guildLast or {}
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:AddLine("Austausch mit der Gilde", 0.75, 0.45, 1)
    if g.inAt then
        GameTooltip:AddDoubleLine("Zuletzt erhalten:", string.format("%s von %s", stamp(g.inAt), g.inFrom or "?"), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("", string.format("Scan von %s, %d Items", stamp(g.inScan or g.inAt), g.inN or 0), 0.8, 0.8, 0.8, 0.7, 0.7, 0.7)
    end
    if g.outAt then
        GameTooltip:AddDoubleLine("Zuletzt gesendet:", string.format("%s an %s", stamp(g.outAt), g.outTo or "?"), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("", string.format("dein Scan von %s, %d Items", stamp(g.outScan or g.outAt), g.outN or 0), 0.8, 0.8, 0.8, 0.7, 0.7, 0.7)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Stunden mit Gildendaten markiert ein violetter Punkt in der Scan-Abdeckung.", 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine("Klick: Scans aus der Gilde", 0.5, 0.8, 1)
    GameTooltip:Show()
end
function Market.GuildRemember(field, who, scanT, n)
    if type(db.guildLast) ~= "table" then db.guildLast = {} end
    local g = db.guildLast
    if field == "in" then g.inFrom, g.inAt, g.inScan, g.inN = who, time(), scanT, n
    else g.outTo, g.outAt, g.outScan, g.outN = who, time(), scanT, n end
    Market.RefreshGuildInfo()
end

-- Downloads ohne Antwort (Absender offline, Scan inzwischen ersetzt) nach 10 Minuten aufgeben
function Market.GuildPurge()
    for k, dl in pairs(G.downloads) do
        if time() - (dl.last or dl.started) > 600 then G.downloads[k] = nil end
    end
end

-- Fehlende Stücke als Bereiche ("6-8,12,40-"); "a-" = ab a bis zum Ende. Passt die Liste nicht in eine
-- Nachricht, ab der ersten Lücke. nil: noch kein Stück da (ganzen Scan anfragen).
local function Missing(dl)
    if not dl.total then return nil end
    local out, i = {}, 1
    while i <= dl.total do
        if not dl.parts[i] then
            local j = i
            while j < dl.total and not dl.parts[j + 1] do j = j + 1 end
            out[#out + 1] = (j == dl.total and i > 1 and (i .. "-")) or (j > i and (i .. "-" .. j)) or tostring(i)
            i = j + 1
        else
            i = i + 1
        end
    end
    local s = table.concat(out, ",")
    if #s > 200 then s = string.match(s, "^(%d+)") .. "-" end
    return s
end
local function AskFor(dl)
    local miss = Missing(dl)
    Send("GUILD", nil, string.format("R|%s|%d", dl.entry.from, dl.entry.id) .. (miss and miss ~= "" and ("|" .. miss) or ""))
end
Market.GuildMissing = Missing

-- Kommt 25 Sekunden lang kein Stück (Übertragung vorbei, Stücke verpasst, Absender beschäftigt), nach den
-- fehlenden Stücken fragen; nach 3 Versuchen aufgeben
local function Watch(key)
    C_Timer.After(25, function()
        local dl = G.downloads[key]
        if not dl then return end
        if GetTime() - dl.lastAt >= 25 then
            dl.tries = dl.tries + 1
            if dl.tries > 3 then
                G.downloads[key] = nil
                if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
                return
            end
            dl.lastAt = GetTime()
            AskFor(dl)
        end
        Watch(key)
    end)
end

function Market.GuildRequest(entry)
    if not enabled() or not entry then return false end
    Market.GuildPurge()
    local key = entry.from .. ":" .. entry.id
    if G.downloads[key] then return false end
    G.downloads[key] = { entry = entry, parts = {}, got = 0, started = time(), lastAt = GetTime(), tries = 0 }
    entry.want = true -- bleibt gemerkt (auch über /reload), bis der Scan übernommen ist
    Send("GUILD", nil, string.format("R|%s|%d", entry.from, entry.id))
    Watch(key)
    if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
    return true
end

function Market.GuildAsk()
    if not enabled() then return false end
    G.lastList = time()
    Send("GUILD", nil, "L")
    return true
end

-- bekannte Gildenscans: im Realm-Ordner (db.guildSeen), damit sie /reload überstehen
local function List()
    if db and type(db.guildSeen) == "table" then G.list = db.guildSeen end
    return G.list
end

-- Wer laut Gildenliste offline ist (oder die Gilde verlassen hat), kann nichts mehr senden: seine Scans
-- verschwinden aus der Liste, ein laufender Download wird abgebrochen
function Market.GuildDropOffline()
    if not (db and GetNumGuildMembers and GetGuildRosterInfo) then return 0 end
    local count = GetNumGuildMembers() or 0
    if count == 0 then return 0 end -- Gildenliste noch nicht geladen
    local online = {}
    for i = 1, count do
        local name, _, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(i)
        if name and isOnline then online[baseName(name)] = true end
    end
    local seen, dropped = List(), 0
    for key, e in pairs(seen) do
        -- wer sich gerade gemeldet hat, ist online, auch wenn die Gildenliste das noch nicht zeigt
        if type(e) ~= "table" or (not online[baseName(e.from)] and time() - (e.seen or 0) > 120) then
            seen[key] = nil
            G.downloads[key] = nil
            dropped = dropped + 1
        end
    end
    if dropped > 0 and Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
    return dropped
end

local function Imported(e) return db and type(db.guildImported) == "table" and db.guildImported[e.from .. ":" .. e.id] end
Market.GuildImported = Imported

local function OnMessage(text, channel, sender)
    local from = shortName(sender)
    if isMe(from) or not db then return end -- eigene Nachrichten (der Gildenkanal schickt sie zurück)
    local kind = string.sub(text, 1, 1)
    Market.GuildPurge()
    if kind == "A" and channel == "GUILD" then
        local id, t, k, n, size = string.match(text, "^A|(%d+)|(%d+)|(%a)|(%d+)|(%d+)$")
        if not id then return end
        local key = from .. ":" .. id
        local seen = List()
        local isNew = not seen[key]
        local e = seen[key] or { from = from, id = tonumber(id) }
        e.t, e.kind, e.n, e.size, e.seen = tonumber(t), k, tonumber(n), tonumber(size), time()
        seen[key] = e
        if isNew and not Imported(e) then
            local recent = time() - e.t < 7200
            if recent and db.settings.guildNotify ~= false then
                Print(string.format("%s hat einen %s geteilt (%s, %d Items). /gf gilde zeigt alle Scans der Gilde.",
                    from, KIND_NAME[k] or "Scan", date("%d.%m. %H:%M", e.t), e.n))
            end
            -- automatisch holen, wenn neuer als deine eigenen Daten und gerade nichts anderes lädt
            -- je Absender höchstens alle 15 Minuten (so oft fragt GoldFlip die Gilde), sonst lädt ein
            -- Dauerscan ständig
            G.lastAuto = G.lastAuto or {}
            if db.settings.guildAuto ~= false and e.t > (db.lastScanAt or 0) + 600 and not next(G.downloads)
                and time() - (G.lastAuto[from] or 0) >= ASK_EVERY then
                G.lastAuto[from] = time()
                Market.GuildRequest(e)
            end
        end
        -- angefangen und unterbrochen (z. B. /reload): weiter holen, sobald der Absender sich meldet
        if not isNew and e.want and not Imported(e) and not G.downloads[key] then Market.GuildRequest(e) end
        if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
    elseif kind == "L" and channel == "GUILD" then
        if not enabled() or time() - (G.lastAnswer or 0) < 60 then return end
        G.lastAnswer = time()
        C_Timer.After(1 + math.random() * 4, function()
            for _, e in ipairs(db.scanArchive or {}) do Announce(e) end
        end)
    elseif kind == "R" and channel == "GUILD" then
        -- R|Ziel|id oder R|Ziel|id|Bereiche (nur die fehlenden Stücke, z. B. nach einem Ladebildschirm)
        local target, id, ranges = string.match(text, "^R|([^|]+)|(%d+)|?([%d,%-]*)$")
        if not target or not isMe(target) or not enabled() then return end
        for _, e in ipairs(db.scanArchive or {}) do
            if e.id == tonumber(id) then
                Market.GuildRemember("out", from, e.t, e.n)
                local total = math.ceil(#e.data / CHUNK)
                local want = {}
                if ranges ~= "" then
                    for a, dash, b in string.gmatch(ranges, "(%d+)(%-?)(%d*)") do
                        local lo = tonumber(a)
                        local hi = dash == "" and lo or (b ~= "" and tonumber(b) or total)
                        for i = math.max(1, lo), math.min(total, hi) do want[i] = true end
                    end
                elseif (G.sending[e.id] or 0) > 0 then
                    break -- läuft schon: wer jetzt fragt, liest mit und fragt danach nach den Lücken
                else
                    for i = 1, total do want[i] = true end
                end
                local q = G.queued[e.id] or {}
                for i = 1, total do
                    if want[i] and not q[i] then -- schon in der Warteschlange: nicht doppelt
                        Send("GUILD", nil, string.format("D|%d|%d|%d|%s", e.id, i, total,
                            string.sub(e.data, (i - 1) * CHUNK + 1, i * CHUNK)), e.id, i)
                    end
                end
                break
            end
        end
    elseif kind == "D" and (channel == "GUILD" or channel == "WHISPER") then -- Flüstern: ältere Testversion
        local id, seq, total, payload = string.match(text, "^D|(%d+)|(%d+)|(%d+)|(.*)$")
        local dl = id and G.downloads[from .. ":" .. id]
        if not dl then return end -- nicht angefragt: verwerfen
        seq, total = tonumber(seq), tonumber(total)
        if seq < 1 or seq > total or total > 5000 or (dl.total and dl.total ~= total) then return end
        if not dl.parts[seq] then dl.parts[seq], dl.got = payload, dl.got + 1 end
        dl.last, dl.lastAt = time(), GetTime()
        dl.total = total
        if dl.got >= total then
            G.downloads[from .. ":" .. id] = nil
            local ok, err = pcall(Market.GuildImport, dl.entry, table.concat(dl.parts, "", 1, total))
            if not ok then Print("|cffff6060Gildenscan konnte nicht übernommen werden:|r " .. tostring(err)) end
        end
        if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
    end
end
Market.GuildOnMessage = OnMessage

local gf = CreateFrame("Frame")
gf:RegisterEvent("CHAT_MSG_ADDON")
gf:RegisterEvent("PLAYER_LOGIN")
gf:RegisterEvent("PLAYER_LEAVING_WORLD")
gf:RegisterEvent("GUILD_ROSTER_UPDATE")
gf:RegisterEvent("PLAYER_ENTERING_WORLD")
gf:SetScript("OnEvent", function(_, event, prefix, text, channel, sender)
    -- Ladebildschirm (Zonenwechsel): Senden anhalten; danach weitersenden und als Empfänger sofort nach den
    -- Stücken fragen, die währenddessen verloren gingen
    if event == "PLAYER_LEAVING_WORLD" then G.paused = true return end
    if event == "GUILD_ROSTER_UPDATE" then Market.GuildDropOffline() return end
    if event == "PLAYER_ENTERING_WORLD" then
        G.paused = false
        if #G.out > 0 and not G.pumping then Pump() end
        for _, dl in pairs(G.downloads) do
            if dl.total and dl.got < dl.total then dl.lastAt = GetTime(); AskFor(dl) end
        end
        return
    end
    if event == "PLAYER_LOGIN" then
        -- bekannte Gildenscans überstehen /reload (Realm-Feld guildSeen); ältere als 7 Tage fallen weg
        if db and type(db.guildSeen) == "table" then
            for k, e in pairs(db.guildSeen) do
                if type(e) ~= "table" or time() - (e.t or 0) > KEEP_DAYS * 86400 then db.guildSeen[k] = nil end
            end
            G.list = db.guildSeen
        end
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
        -- nach dem Einloggen und danach alle 15 Minuten fragen, wer neue Scans hat; jede Minute die
        -- Gildenliste auffrischen (wer offline ging, verschwindet aus der Liste)
        local function ask()
            if enabled() then Market.GuildAsk() end
            C_Timer.After(ASK_EVERY, ask)
        end
        C_Timer.After(20, ask)
        local function roster()
            if enabled() then
                if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
                elseif GuildRoster then pcall(GuildRoster) end
            end
            C_Timer.After(60, roster)
        end
        C_Timer.After(5, roster)
        C_Timer.After(1, function() Market.RefreshGuildInfo() end)
        return
    end
    if prefix == PREFIX and type(text) == "string" then
        local ok, err = pcall(OnMessage, text, channel, sender)
        if not ok and db and db.debug then Print("Gilde: " .. tostring(err)) end
    end
end)

-- Fenster "Scans aus der Gilde"
local win
local ROWS = 12
function Market.RefreshGuildWindow()
    if not win or not win:IsShown() then return end
    local list = {}
    for _, e in pairs(List()) do list[#list + 1] = e end
    table.sort(list, function(a, b) return a.t > b.t end)
    for i = 1, ROWS do
        local row, e = win.rows[i], list[i]
        if e then
            local dl = G.downloads[e.from .. ":" .. e.id]
            row.text:SetText(string.format("%s  %s%s|r  ·  %s  ·  %d Items", e.from, T.Hex(C.muted),
                ns.L.WEEKDAYS_SHORT[tonumber(date("%w", e.t))] .. date(" %d.%m. %H:%M", e.t), KIND_NAME[e.kind] or "Scan", e.n or 0))
            if Imported(e) then
                row.btn:SetText("übernommen"); row.btn:Disable()
            elseif dl then
                row.btn:SetText(dl.total and string.format("lädt %d %%", math.floor(dl.got / dl.total * 100)) or "angefragt")
                row.btn:Disable()
            else
                row.btn:SetText("Holen"); row.btn:Enable()
            end
            row.entry = e
            row:Show()
        else
            row.entry = nil
            row:Hide()
        end
    end
    win.empty:SetShown(#list == 0)
    win.foot:SetText(string.format("Eigene Scans zum Teilen: %d  ·  %s", #(db and db.scanArchive or {}),
        enabled() and "Teilen ist an" or (T.Hex(C.orange) .. "Teilen ist aus oder keine Gilde|r")))
end
function Market.ShowGuildWindow()
    if not win then
        win = CreateFrame("Frame", nil, UIParent)
        win:SetSize(560, 82 + ROWS * 24)
        win:SetPoint("CENTER", 0, 40)
        win:SetFrameStrata("DIALOG")
        win:SetMovable(true)
        win:EnableMouse(true)
        win:RegisterForDrag("LeftButton")
        win:SetScript("OnDragStart", win.StartMoving)
        win:SetScript("OnDragStop", win.StopMovingOrSizing)
        T.Panel(win, C.bg or C.panel)
        local title = T.Text(win, 14, C.accent)
        title:SetPoint("TOPLEFT", 12, -10)
        title:SetText("Scans aus der Gilde")
        local close = T.Button(win, "X", 24, 22, "ghost")
        close:SetPoint("TOPRIGHT", -6, -6)
        close:SetScript("OnClick", function() win:Hide() end)
        local ask = T.Button(win, "Gilde fragen", 110, 22)
        ask:SetPoint("TOPRIGHT", close, "TOPLEFT", -6, 0)
        ask:SetScript("OnClick", function() Market.GuildAsk() end)
        T.Tooltip(ask, "Gilde fragen", "Fragt alle Gildenmitglieder mit GoldFlip, welche Scans sie haben.")
        win.rows = {}
        for i = 1, ROWS do
            local row = CreateFrame("Frame", nil, win)
            row:SetSize(536, 22)
            row:SetPoint("TOPLEFT", 12, -36 - (i - 1) * 24)
            row.text = T.Text(row, 11, C.text)
            row.text:SetPoint("LEFT", 0, 0)
            row.text:SetPoint("RIGHT", -110, 0)
            row.text:SetJustifyH("LEFT")
            row.text:SetWordWrap(false)
            row.btn = T.Button(row, "Holen", 100, 20)
            row.btn:SetPoint("RIGHT", 0, 0)
            row.btn:SetScript("OnClick", function() if row.entry then Market.GuildRequest(row.entry) end end)
            win.rows[i] = row
        end
        win.empty = T.Text(win, 11, C.muted)
        win.empty:SetPoint("TOPLEFT", 12, -40)
        win.empty:SetWidth(536)
        win.empty:SetJustifyH("LEFT")
        win.empty:SetText("Noch keine Scans aus der Gilde gesehen. Sobald ein Gildenmitglied mit GoldFlip scannt, "
            .. "erscheint es hier. \"Gilde fragen\" holt die Liste sofort.")
        win.foot = T.Text(win, 11, C.muted)
        win.foot:SetPoint("BOTTOMLEFT", 12, 10)
    end
    win:Show()
    Market.RefreshGuildWindow()
end
