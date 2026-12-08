-- GoldFlip: Scans mit der Gilde teilen (Addon-Nachrichten im Gildenkanal).
-- Aus GoldFlip.lua ausgelagert: jede Datei hat ihr eigenes Limit von 200 lokalen Variablen.
local _, ns = ...
local Market = ns.Market
local core = Market.core
local T = ns.T
local C = T.C
local Print, Median = core.Print, core.Median
local RefreshUI, QueueEvaluate = core.RefreshUI, core.QueueEvaluate
local Codec = Market.GuildCodec -- Kodierung, Kompression, Jobs (GuildCodec.lua, steht in der TOC davor)
local db, ui
Market.Bind(function(d, u) db, ui = d, u end)

-- Nach jedem vollständigen Markt-Scan landet ein kompaktes Abbild aller Items im Archiv (db.scanArchive,
-- je Realm, höchstens 6 Scans aus 7 Tagen; im Dauerscan höchstens einer je 30 Minuten). GoldFlip kündigt
-- es im Gildenkanal an (unsichtbare Addon-Nachricht). Wer es haben will, fragt per Gildenkanal ("R" mit
-- Zielname), die Daten kommen in Stücken ebenfalls über den Gildenkanal: Forever hängt an Namen einen
-- Nachnamen an ("Malthael Nachtbann"), ein Flüstern an diesen Namen ist nicht sicher zustellbar. Wer
-- mitten in einer laufenden Übertragung fragt, liest mit; fehlen danach Stücke, fragt er erneut.
-- Beim Einloggen fragt GoldFlip, wer was hat ("L").
-- Zwei Formate (siehe GuildCodec.lua):
--   "A" ankündigen / "D" Stücke: Text wie im Archiv (bis 1.34, und wenn der Client nicht komprimieren kann)
--   "B" ankündigen / "E" Stücke (ab 1.35): spaltenweise und komprimiert, etwa ein Viertel so groß. Ältere
--       Versionen kennen "B" nicht und fragen darum nicht danach.
-- Eine eigene Drossel hält das Sendetempo wie das Spiel (je Präfix 10 Nachrichten Vorrat, dann 1 pro Sekunde);
-- meldet das Spiel trotzdem eine Drosselung, wird kurz darauf erneut gesendet. Übernommen wird nur von
-- Gildenmitgliedern und nur, was angefragt wurde; Preise weit außerhalb des eigenen Medians werden verworfen.
-- Lücken füllen (ab 1.35): GoldFlip holt von selbst ältere Gildenscans aus Stunden, in denen du noch keine Daten
-- hast (Scan-Abdeckung), einen nach dem anderen (Market.GuildGaps, Market.GuildFillNext).
local PREFIX, CHUNK, KEEP, KEEP_DAYS, BURST, RATE = "GoldFlip", 230, 6, 7, 10, 1
local ASK_EVERY = 900 -- alle 15 Minuten die Gilde nach neuen Scans fragen
local FILL_PAUSE = 30 -- Sekunden zwischen zwei Downloads zum Lückenfüllen
local G = { list = {}, out = {}, downloads = {}, sending = {}, queued = {}, tokens = BURST, lastAnnounce = 0, lastList = 0,
            packed = {}, packWait = {}, importing = {}, failed = {}, partial = {}, active = {}, along = {}, lastAuto = {},
            gone = {} }
Market.Guild = G

local function me() return UnitName and UnitName("player") or "?" end
local function shortName(sender) return (string.match(sender or "", "^([^%-]+)")) or sender end
-- Forever zeigt Namen mit Nachnamen ("Malthael Nachtbann"), UnitName liefert nur "Malthael": verglichen
-- wird deshalb nur der Vorname
local function baseName(n) return (string.match(n or "", "^([^%s%-]+)")) or n end
local function isMe(n) return baseName(n) == baseName(me()) end
Market.GuildBaseName = baseName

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
        C_Timer.After(G.backoff == now and 2 or 0.5, Pump)
    end
end
-- Kurze Nachrichten (Ankündigungen, Anfragen, Antworten; ohne Stücknummer) vor die Datenstücke stellen: sonst
-- warteten sie hinter einem ganzen Scan (bis zu 500 Stücke, über 8 Minuten). Ihre Reihenfolge untereinander bleibt.
local function Send(channel, target, text, id, seq)
    local m = { channel = channel, target = target, text = text, id = id, seq = seq }
    local at = #G.out + 1
    if not seq then
        for i = 2, #G.out do -- Platz 1 kann gerade gedrosselt wiederholt werden: bleibt vorn
            if G.out[i].seq then at = i break end
        end
    end
    table.insert(G.out, at, m)
    if id then G.sending[id] = (G.sending[id] or 0) + 1 end
    if id and seq then G.queued[id] = G.queued[id] or {}; G.queued[id][seq] = true end
    if not G.pumping then Pump() end
end
Market.GuildSend = Send


local KIND = { complete = "K", scan = "S" }
local KIND_NAME = { K = "Komplett-Scan", S = "Scan" }

-- Derselbe Scan bei mehreren Charakteren: GoldFlipDB gilt für den ganzen Account, Twinks auf demselben Realm
-- haben dasselbe Archiv und kündigen dieselben Scans an (gleiche ID = Scan-Zeit, gleiche Zeit und Item-Zahl).
-- Daran erkennt GoldFlip sie, ohne dass sich etwas an den Nachrichten ändert (1.34 und ältere 1.35 verstehen
-- weiter alles): kein doppeltes Übernehmen, und ein abgebrochener Download geht beim Twink weiter.
local function Ident(e) return string.format("%d:%d:%d", e.id or 0, e.t or 0, e.n or 0) end
Market.GuildIdent = Ident

-- bekannte Gildenscans: im Realm-Ordner (db.guildSeen), damit sie /reload überstehen
local function List()
    if db and type(db.guildSeen) == "table" then G.list = db.guildSeen end
    return G.list
end

-- schon übernommen? Auch derselbe Scan von einem anderen Charakter des Accounts. Die Beta von 1.35 merkte nur
-- "Name:ID", darum zusätzlich die bekannten Einträge mit gleicher ID ansehen.
local function Imported(e)
    local gi = db and db.guildImported
    if type(gi) ~= "table" or not e then return nil end
    if gi[e.from .. ":" .. e.id] or gi["#" .. Ident(e)] then return true end
    local id
    for _, s in pairs(List()) do
        if type(s) == "table" and s ~= e and s.id == e.id and s.from and gi[s.from .. ":" .. s.id] then
            id = id or Ident(e)
            if Ident(s) == id then return true end
        end
    end
    return nil
end
Market.GuildImported = Imported

-- Leitungsprobe: Kommt die eigene Nachricht mit allen Bytes 1 bis 255 unverändert zurück (der Gildenkanal schickt
-- eigene Nachrichten zurück), dürfen komprimierte Daten über die Leitung. Bis dahin (G.wire == nil) und wenn
-- etwas verändert ankommt (false), gibt es nur Format 1.
local PROBE = {}
do
    local a, b = {}, {}
    for i = 1, 127 do a[i] = string.char(i) end
    for i = 128, 255 do b[i - 127] = string.char(i) end
    PROBE[1], PROBE[2] = table.concat(a), table.concat(b)
end
local function SendProbe()
    if G.wire ~= nil or not Codec.CanCompress() or not enabled() then return end
    G.probe = {}
    Send("GUILD", nil, "T|1|" .. PROBE[1])
    Send("GUILD", nil, "T|2|" .. PROBE[2])
end
local function OnProbe(text)
    local part, data = string.match(text, "^T|(%d)|(.*)$")
    part = tonumber(part)
    if not (part and PROBE[part] and G.probe) or G.wire ~= nil then return end
    if data ~= PROBE[part] then G.wire = false return end
    G.probe[part] = true
    if G.probe[1] and G.probe[2] then G.wire = true end
end
Market.GuildSendProbe = SendProbe

-- komprimiert (Format 2) möglich? Der Absender kündigt dafür "B" an
local function V2(e) return e.v == 2 and Codec.CanCompress() and G.wire ~= false end

local function Announce(e)
    local k = KIND[e.kind] or "S"
    -- zuerst "B" (ab 1.35), dann "A" für ältere Versionen; wer beide kennt, merkt sich "B"
    if G.wire == true then Send("GUILD", nil, string.format("B|%d|%d|%s|%d", e.id, e.t, k, e.n)) end
    Send("GUILD", nil, string.format("A|%d|%d|%s|%d|%d", e.id, e.t, k, e.n, #e.data))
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
    local keep = {}
    for i, x in ipairs(arch) do store[i] = x; keep[x.id] = true end
    -- komprimierte Fassungen nur für Scans, die noch im Archiv sind
    for id in pairs(G.packed) do if not keep[id] then G.packed[id] = nil end end
    G.lastAnnounce = now
    Announce(entry)
end

---------------------------------------------------------------------------
-- Senden: Stücke eines Scans (Format 1 "D" oder Format 2 "E")
---------------------------------------------------------------------------
local function Serve(e, ranges, v2)
    local data = v2 and G.packed[e.id] or e.data
    if not data then return end
    local total = math.ceil(#data / CHUNK)
    local qk = (v2 and "E" or "D") .. e.id -- Warteschlange je Scan und Format
    local want = {}
    if ranges ~= "" then
        for a, dash, b in string.gmatch(ranges, "(%d+)(%-?)(%d*)") do
            local lo = tonumber(a)
            local hi = dash == "" and lo or (b ~= "" and tonumber(b) or total)
            for i = math.max(1, lo), math.min(total, hi) do want[i] = true end
        end
    elseif (G.sending[qk] or 0) > 0 then
        return -- läuft schon: wer jetzt fragt, liest mit und fragt danach nach den Lücken
    else
        for i = 1, total do want[i] = true end
    end
    local q = G.queued[qk] or {}
    local tag = v2 and "E" or "D"
    for i = 1, total do
        if want[i] and not q[i] then -- schon in der Warteschlange: nicht doppelt
            Send("GUILD", nil, string.format("%s|%d|%d|%d|%s", tag, e.id, i, total,
                string.sub(data, (i - 1) * CHUNK + 1, i * CHUNK)), qk, i)
        end
    end
end

-- Format 2 erst bei der ersten Anfrage bauen (in Häppchen), Anfragen bis dahin merken
local function PackAndServe(e, ranges)
    local wait = G.packWait[e.id]
    if wait then wait[#wait + 1] = ranges return end
    G.packWait[e.id] = { ranges }
    Codec.AddJob("pack", function()
        local text = Market.GuildEncode2(Market.GuildDecode(e.data, Codec.Step), Codec.Step)
        local payload = Codec.Pack(text)
        local waits = G.packWait[e.id] or {}
        G.packWait[e.id] = nil
        if not payload then G.wire = false return end -- Kompression geht nicht: ab jetzt nur noch Format 1
        G.packed[e.id] = payload
        for _, r in ipairs(waits) do Serve(e, r, true) end
    end)
end

---------------------------------------------------------------------------
-- Übernehmen
---------------------------------------------------------------------------
-- Items eines Gildenscans in Preisverlauf, Tagespreise und Rhythmus (step: in Jobs alle 250 Items)
local function ImportItems(entry, items, step)
    if Market.FlushStore then Market.FlushStore() end -- eigenen Scan erst fertig speichern
    local t, n = entry.t, 0
    -- neuer als der eigene letzte Scan und als der bisher neueste Gildenscan: wird der aktuelle Stand für den
    -- niedrigsten Preis und die Menge im AH (Market.Index), bis ein neuerer Scan kommt. Nur im Speicher.
    local gl = Market.guildLatest
    local glT = gl and gl.realm == db.realmKey and gl.t or 0
    local latest = t > (db.lastScanAt or 0) and t > glT and {} or nil
    for i, it in ipairs(items) do
        local h = db.history[it.key]
        local med = h and #h > 0 and Median(h)
        if not med or (it.p <= med * 10 and it.p >= med / 10) then
            -- in den Preisverlauf, nach Zeit gewichtet wie die eigenen Scans (siehe Prices.lua)
            Market.Prices.RecordShared(it.key, it.p, t)
            ns.L.RecordDaily(db, it.key, it.p, t)
            ns.L.RecordSeasonShared(db, it.key, it.id, it.p, it.q, t)
            if latest then latest[it.key] = { p = it.p, q = it.q } end
            n = n + 1
        end
        if step and i % 250 == 0 then step() end
    end
    -- (während der Übernahme in Häppchen kann ein eigener Scan fertig geworden sein: der wäre neuer)
    if latest and t > (db.lastScanAt or 0) then
        Market.guildLatest = { t = t, from = entry.from, realm = db.realmKey, items = latest }
    end
    Market.priceVer = (Market.priceVer or 0) + 1 -- Tagespreise geändert: Preisübersicht neu aufbauen
    return n
end

local ScheduleFill -- weiter unten
local function ImportTail(entry, n)
    local t = entry.t
    ns.L.RecordCoverageShared(db, t)
    if type(db.guildImported) ~= "table" then db.guildImported = {} end
    db.guildImported[entry.from .. ":" .. entry.id] = time()
    db.guildImported["#" .. Ident(entry)] = time() -- gilt auch für denselben Scan von einem Twink
    G.partial[Ident(entry)] = nil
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
    ScheduleFill()
end

-- Scan aus der Gilde übernehmen, Format 1, am Stück (ältere Absender; Tests)
function Market.GuildImport(entry, data)
    if not db then return 0 end
    local n = ImportItems(entry, Market.GuildDecode(data))
    ImportTail(entry, n)
    return n
end

-- läuft eine Übernahme? (ein abgebrochener Job zählt nicht mehr)
local function Importing(key)
    if G.importing[key] and not Codec.Busy("import") then G.importing[key] = nil end
    return G.importing[key]
end

-- Format 2: entpacken, lesen und übernehmen in Häppchen (sonst ein Ruckler von mehreren hundert ms)
local function ImportJob(entry, data)
    local key = entry.from .. ":" .. entry.id
    G.importing[key] = entry
    Codec.AddJob("import", function()
        local text = Codec.Unpack(data)
        local items, why
        if text then items, why = Market.GuildDecode2(text, Codec.Step) else why = "Prüfsumme falsch" end
        if not items then
            G.importing[key] = nil
            G.failed[key] = time()
            entry.want = nil
            Print(string.format("|cffff6060Gildenscan von %s kam beschädigt an|r (%s) und wurde nicht übernommen. "
                .. "\"Holen\" im Fenster der Gildenscans versucht es erneut.", entry.from, why or "?"))
            if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
            ScheduleFill()
            return
        end
        local n = ImportItems(entry, items, Codec.Step)
        G.importing[key] = nil
        ImportTail(entry, n)
    end)
    if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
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
    -- eine Angabe je Zeile (zweispaltige Zeilen mit leerer linker Seite liefen im Spiel ineinander)
    if g.inAt then
        GameTooltip:AddLine(string.format("Zuletzt erhalten: %s von %s", stamp(g.inAt), g.inFrom or "?"), 1, 1, 1)
        GameTooltip:AddLine(string.format("    Scan von %s, %d Items", stamp(g.inScan or g.inAt), g.inN or 0), 0.7, 0.7, 0.7)
    end
    if g.outAt then
        GameTooltip:AddLine(string.format("Zuletzt gesendet: %s an %s", stamp(g.outAt), g.outTo or "?"), 1, 1, 1)
        GameTooltip:AddLine(string.format("    dein Scan von %s, %d Items", stamp(g.outScan or g.outAt), g.outN or 0), 0.7, 0.7, 0.7)
    end
    if Market.GuildStatusLines then
        for _, l in ipairs(Market.GuildStatusLines()) do GameTooltip:AddLine(l[1], l[2], l[3], l[4], true) end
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

-- Abgebrochene Downloads (Absender offline, keine Antwort): die empfangenen Stücke je Scan (Ident) eine halbe
-- Stunde aufheben, nur im Speicher. Fragt GoldFlip den Scan danach erneut an, beim selben Absender oder bei einem
-- Twink desselben Accounts, geht es dort weiter, wo es aufgehört hat. Beide packen aus denselben Daten, die Stücke
-- passen also zusammen; passt die Stückzahl nicht, beginnt der Download neu, und die Prüfsumme fängt den Rest ab.
local PARTIAL_KEEP = 1800
local Resume -- weiter unten
local function Park(dl)
    if not dl or not dl.entry or not ((dl.got or 0) > 0 or dl.entry.want) or Imported(dl.entry) then return end
    G.partial[Ident(dl.entry)] = { parts = dl.parts or {}, got = dl.got or 0, total = dl.total, v2 = dl.v2 and true or false,
                                   at = time(), from = dl.entry.from, t = dl.entry.t }
end
local function Unpark(id)
    local p = G.partial[id]
    if p and time() - p.at > PARTIAL_KEEP then G.partial[id], p = nil, nil end
    return p
end
Market.GuildPark = Park

-- Downloads ohne Antwort (Absender offline, Scan inzwischen ersetzt) nach 10 Minuten aufgeben
function Market.GuildPurge()
    for k, dl in pairs(G.downloads) do
        -- wartet ein Download, weil der Absender gerade einen anderen Scan sendet, zählt das als Lebenszeichen (alive)
        if time() - math.max(dl.last or 0, dl.started, dl.alive or 0) > 600 then G.downloads[k] = nil; Park(dl) end
    end
end

-- läuft derselbe Scan schon (Download oder Übernahme), vielleicht von einem anderen Charakter des Accounts?
local function DownloadOf(e)
    local dl = G.downloads[e.from .. ":" .. e.id]
    if dl then return dl end
    local id = Ident(e)
    for _, d in pairs(G.downloads) do if Ident(d.entry) == id then return d end end
end
local function ImportingSame(e)
    local id = Ident(e)
    for k, en in pairs(G.importing) do
        if Importing(k) and (en == e or (type(en) == "table" and Ident(en) == id)) then return true end
    end
    return false
end

-- Downloads gleichzeitig: von verschiedenen Absendern parallel (jeder hat sein eigenes Sendetempo), von einem Absender
-- immer nur einer (er sendet ohnehin einen Scan nach dem anderen). Höchstens MAX_DL; Mitlesen bis MAX_ALONG.
local MAX_DL, MAX_ALONG = 3, 6
local function Busy(from, limit)
    local n = 0
    for _, dl in pairs(G.downloads) do
        n = n + 1
        if from and dl.entry.from == from then return true end
    end
    return n >= (limit or MAX_DL)
end
Market.GuildBusy = Busy
-- Sendet der Absender gerade (Stücke irgendeines Scans im Gildenkanal, auch an andere)?
local WAIT_MAX = 1800 -- so lange darf ein Download höchstens auf einen beschäftigten Absender warten
local function Sending(from) return GetTime() - (G.active[from] or -1e9) < 25 end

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
-- "R" = Format 1, "Q" = Format 2 (komprimiert)
local function AskFor(dl)
    local miss = Missing(dl)
    Send("GUILD", nil, string.format("%s|%s|%d", dl.v2 and "Q" or "R", dl.entry.from, dl.entry.id)
        .. (miss and miss ~= "" and ("|" .. miss) or ""))
end
Market.GuildMissing = Missing

-- Kommt 25 Sekunden lang kein Stück (Übertragung vorbei, Stücke verpasst), nach den fehlenden Stücken fragen; nach
-- 3 Versuchen aufgeben. Sendet der Absender gerade einen anderen Scan (seine Stücke sieht jeder im Gildenkanal),
-- steht unsere Anfrage bei ihm in der Warteschlange: Warten zählt dann nicht als Fehlversuch (höchstens WAIT_MAX).
local function Watch(key)
    C_Timer.After(25, function()
        local dl = G.downloads[key]
        if not dl then return end
        if GetTime() - dl.lastAt >= 25 and Sending(dl.entry.from) and time() - dl.started < WAIT_MAX then
            dl.waiting, dl.alive = true, time()
            dl.waits = (dl.waits or 0) + 1
            -- ab und zu nachfragen, falls die Anfrage verloren ging (steht sie schon in seiner Warteschlange,
            -- schickt der Absender nichts doppelt)
            if dl.waits % 4 == 0 then AskFor(dl) end
        elseif GetTime() - dl.lastAt >= 25 then
            dl.waiting = nil
            dl.tries = dl.tries + 1
            if dl.tries > 3 then
                G.downloads[key] = nil
                -- nicht gleich wieder automatisch holen; die Stücke bleiben aufgehoben (ein Twink kann weitermachen).
                -- Kam komprimiert gar nichts an, beim nächsten Mal Format 1; kamen Stücke an, lag es nicht am Format.
                G.failed[key] = time()
                if dl.v2 and (dl.fresh or 0) == 0 then dl.entry.v = nil end
                Park(dl)
                if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
                ScheduleFill(2) -- der nächste (vorgemerkt, Twink, Lücke)
                return
            end
            dl.lastAt = GetTime()
            AskFor(dl)
        end
        Watch(key)
    end)
end

-- fill: zum Lückenfüllen geholt (nur für die Anzeige). along: Mitlesen einer Übertragung, die jemand anderes
-- angefragt hat ({ v2 = Format der Stücke }); dann ohne eigene Anfrage, erst die Lücken danach werden angefragt.
function Market.GuildRequest(entry, fill, along)
    if not enabled() or not entry then return false end
    Market.GuildPurge()
    local key = entry.from .. ":" .. entry.id
    -- derselbe Scan lädt schon (auch von einem Twink) oder ist schon da
    if DownloadOf(entry) or Importing(key) or ImportingSame(entry) or Imported(entry) then return false end
    -- je Absender eine Anfrage: er sendet ohnehin einen Scan nach dem anderen. Weitere sind vorgemerkt und kommen
    -- dran, sobald er frei ist (Market.GuildFillNext). Mitlesen fragt nichts an und zählt nicht.
    if not along and Busy(entry.from, math.huge) then
        if not entry.want then entry.want, entry.wantAt = true, time() end
        if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
        return false
    end
    local id = Ident(entry)
    local p = Unpark(id)
    G.partial[id] = nil
    -- angefangen komprimiert: beim Twink (gleiche Installation, gleicher Stand) ebenso, auch wenn er "B" noch
    -- nicht angekündigt hat (seine Leitungsprobe läuft erst 10 s nach dem Login)
    local v2 = (V2(entry) or (p and p.v2 and p.got > 0 and Codec.CanCompress() and G.wire ~= false)) and true or false
    if along then v2 = along.v2 and true or false end
    local dl = { entry = entry, parts = {}, got = 0, started = time(), lastAt = GetTime(), tries = 0, v2 = v2,
                 fill = fill, fresh = 0, along = along and true or nil }
    if p and p.v2 == v2 and p.got > 0 then dl.parts, dl.got, dl.total, dl.resumed = p.parts, p.got, p.total, true end
    G.downloads[key] = dl
    G.failed[key] = nil
    entry.want = true -- bleibt gemerkt (auch über /reload), bis der Scan übernommen ist
    entry.wantAt = entry.wantAt or time()
    if not along then AskFor(dl) end
    Watch(key)
    if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
    return true
end

-- aufgehobenen Download fortsetzen, bei einem Charakter, der den Scan anbietet (Absender oder Twink), der gerade
-- nichts anderes für uns sendet; einer je Aufruf
Resume = function()
    if not enabled() or Busy() then return false end
    local now = time()
    for id in pairs(G.partial) do
        if Unpark(id) then
            for key, e in pairs(List()) do
                if type(e) == "table" and Ident(e) == id and now - (G.failed[key] or 0) > 3600 and not Busy(e.from)
                    and Market.GuildRequest(e) then return true end
            end
        end
    end
    return false
end
Market.GuildResume = function() return Resume() end

function Market.GuildAsk()
    if not enabled() then return false end
    G.lastList = time()
    Send("GUILD", nil, "L")
    return true
end

-- Wer laut Gildenliste offline ist (oder die Gilde verlassen hat), kann nichts mehr senden: seine Scans
-- verschwinden aus der Liste, ein laufender Download wird abgebrochen. Seine Stücke bleiben aufgehoben: bietet ein
-- Twink denselben Scan an, geht es dort weiter.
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
            if type(e) == "table" then Park(G.downloads[key] or (e.want and { entry = e, v2 = V2(e) })) end
            G.downloads[key] = nil
            dropped = dropped + 1
        end
    end
    if dropped > 0 then
        if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
        ScheduleFill(2)
    end
    return dropped
end

-- Scan aus der Liste nehmen, den der Absender nicht mehr hat (samt Download und aufgehobenen Stücken)
local function Forget(key)
    local e = List()[key]
    List()[key] = nil
    local dl = G.downloads[key]
    G.downloads[key] = nil
    if type(e) == "table" and (dl or e.want) and not Imported(e) then
        -- ein Twink desselben Accounts hat ihn genauso wenig (gleiches Archiv)
        G.partial[Ident(e)] = nil
    end
end
Market.GuildForget = Forget
-- Ein Absender hebt nur seine KEEP neuesten Scans auf (alle Versionen: 6). Kennen wir KEEP neuere von ihm, hat er
-- die älteren sicher nicht mehr: eine Anfrage bliebe unbeantwortet. Rückgabe: Zahl der entfernten.
local function PruneStale(from)
    local mine = {}
    for key, e in pairs(List()) do
        if type(e) == "table" and e.from == from and e.t then mine[#mine + 1] = { key = key, t = e.t } end
    end
    if #mine <= KEEP then return 0 end
    table.sort(mine, function(a, b) if a.t ~= b.t then return a.t > b.t end return a.key < b.key end)
    for i = KEEP + 1, #mine do Forget(mine[i].key) end
    return #mine - KEEP
end
Market.GuildPruneStale = PruneStale

---------------------------------------------------------------------------
-- Lücken füllen: welche Gildenscans bringen etwas, das du noch nicht hast?
--   1 = Lücke: in dieser Stunde (Wochentag und Uhrzeit) gibt es weder eigene noch Gildendaten
--   2 = Rhythmus: die Uhrzeit ist noch nicht geprüft (zu wenige Tage), und aus dieser Stunde dieses Tages
--       gibt es noch nichts (eigenes Archiv, letzter eigener Scan, übernommene Gildenscans)
-- Zuerst Lücken, darin die neuesten. Nicht: schon übernommen, gerade geladen, vor kurzem beschädigt angekommen.
---------------------------------------------------------------------------
local function HourKey(t) return date("%Y%m%d%H", t) end
function Market.GuildGaps()
    local out = {}
    if not db then return out end
    local cov, shared = db.coverage or {}, db.coverageShared or {}
    local pr = ns.L.RhythmProgress(db)
    local known, now = {}, time()
    for _, e in ipairs(db.scanArchive or {}) do
        if type(e) == "table" and e.t then known[HourKey(e.t)] = true end
    end
    if db.lastScanAt then known[HourKey(db.lastScanAt)] = true end
    local list = List()
    for key, e in pairs(list) do
        if type(e) == "table" and e.t and (Imported(e) or G.downloads[key] or Importing(key)) then known[HourKey(e.t)] = true end
    end
    local taken = {} -- derselbe Scan von Main und Twink nur einmal (der mit dem kleineren Schlüssel)
    for key, e in pairs(list) do
        local id = type(e) == "table" and e.t and Ident(e)
        if id and (not taken[id] or key < taken[id]) then taken[id] = key end
    end
    for key, e in pairs(list) do
        if type(e) == "table" and e.t and taken[Ident(e)] == key and not Imported(e) and not G.downloads[key]
            and not Importing(key)
            and now - (G.failed[key] or 0) > 3600 and now - e.t <= KEEP_DAYS * 86400 and not known[HourKey(e.t)] then
            local w, h = tonumber(date("%w", e.t)), tonumber(date("%H", e.t))
            local own = cov[w] and cov[w][h] or 0
            local sh = shared[w] and shared[w][h] or 0
            local prio
            if own == 0 and sh == 0 then prio = 1 elseif not pr.hourOk[h] then prio = 2 end
            if prio then out[#out + 1] = { entry = e, key = key, prio = prio } end
        end
    end
    table.sort(out, function(a, b)
        if a.prio ~= b.prio then return a.prio < b.prio end
        if a.entry.t ~= b.entry.t then return a.entry.t > b.entry.t end
        return a.key < b.key
    end)
    return out
end

-- Die nächsten Downloads (nach Abbrüchen, Übernahmen, Ankündigungen, im 15-Min.-Takt), je Absender einer, von
-- verschiedenen Absendern parallel bis MAX_DL, in dieser Reihenfolge:
--   1. angehaltene Downloads fortsetzen (Resume)
--   2. vorgemerkte (geklickt oder angefangen, auch aus der letzten Sitzung; die zuerst gemerkten zuerst)
--   3. neuer als die eigenen Daten (guildAuto; auch schon bekannte Scans, z. B. nach dem Login; der neueste zuerst,
--      je Absender höchstens alle 15 Minuten, sonst lädt ein Dauerscan ständig)
--   4. Lücken (guildFill)
-- true, wenn etwas angefangen wurde.
function Market.GuildFillNext()
    G.fillAt = nil
    if not enabled() or Busy() then return false end
    local started, now = false, time()
    while Resume() do started = true end
    local cand = {}
    for key, e in pairs(List()) do
        if type(e) == "table" and e.t and now - (G.failed[key] or 0) > 3600 and not Imported(e) and not DownloadOf(e)
            and not ImportingSame(e) then
            if e.want then
                cand[#cand + 1] = { e = e, key = key, p = 1, s = e.wantAt or 0 }
            elseif db.settings.guildAuto ~= false and e.t > (db.lastScanAt or 0) + 600
                and now - (G.lastAuto[e.from] or 0) >= ASK_EVERY then
                cand[#cand + 1] = { e = e, key = key, p = 2, s = -e.t }
            end
        end
    end
    table.sort(cand, function(a, b)
        if a.p ~= b.p then return a.p < b.p end
        if a.s ~= b.s then return a.s < b.s end
        return a.key < b.key
    end)
    for _, c in ipairs(cand) do
        if Busy() then break end
        if not Busy(c.e.from) and not (c.p == 2 and now - (G.lastAuto[c.e.from] or 0) < ASK_EVERY) then
            if c.p == 2 then G.lastAuto[c.e.from] = now end
            if Market.GuildRequest(c.e) then started = true end
        end
    end
    if db.settings.guildFill == false then return started end
    for _, gap in ipairs(Market.GuildGaps()) do
        if Busy() then break end
        if not Busy(gap.entry.from) and Market.GuildRequest(gap.entry, gap.prio) then started = true end
    end
    return started
end
-- nächsten Download nach einer kurzen Pause (mehrere Anlässe kurz hintereinander zählen einmal)
-- (ein früherer Termin ersetzt einen späteren; G.fillAt = true sperrt, nur für Tests)
ScheduleFill = function(delay)
    if not db then return end
    delay = delay or FILL_PAUSE
    local due = GetTime() + delay
    if G.fillAt and (G.fillAt == true or G.fillAt <= due) then return end
    G.fillAt = due
    C_Timer.After(delay, function() if G.fillAt == due then Market.GuildFillNext() end end)
end
Market.GuildScheduleFill = ScheduleFill

-- Zeilen für Tooltip und Fenster: was gerade läuft und was noch kommt ({ Text, r, g, b })
function Market.GuildStatusLines()
    local out = {}
    if not db then return out end
    for _, dl in pairs(G.downloads) do
        local e = dl.entry
        local txt = string.format("Lädt: Scan von %s (%s)", e.from, stamp(e.t))
        if dl.total then
            local left = math.ceil((dl.total - dl.got) / RATE / 60)
            txt = txt .. string.format(", %d %%", math.floor(dl.got / dl.total * 100))
                .. (left >= 1 and string.format(", noch etwa %d Min.", left) or "")
        end
        if dl.resumed then txt = txt .. " (fortgesetzt)" end
        if dl.along then txt = txt .. " (liest mit)" end
        if dl.waiting and not dl.along then txt = txt .. "; wartet, er sendet gerade einen anderen Scan" end
        out[#out + 1] = { txt, 0.5, 0.8, 1 }
    end
    for id in pairs(G.partial) do
        local p = Unpark(id)
        if p and p.got > 0 and p.total then
            out[#out + 1] = { string.format("Angehalten: Scan von %s (%s), %d %% da; geht weiter, sobald er oder ein "
                .. "Twink desselben Accounts ihn anbietet.", p.from or "?", stamp(p.t or p.at),
                math.floor(p.got / p.total * 100)), 0.6, 0.6, 0.6 }
        end
    end
    for key in pairs(G.importing) do
        if Importing(key) then out[#out + 1] = { "Übernimmt gerade einen Gildenscan ...", 0.5, 0.8, 1 } break end
    end
    local queued = 0
    for _, e in pairs(List()) do
        if type(e) == "table" and e.want and not DownloadOf(e) and not Imported(e) and Busy(e.from, math.huge) then
            queued = queued + 1
        end
    end
    if queued > 0 then
        out[#out + 1] = { string.format("Vorgemerkt: %d %s, je Absender einer nach dem anderen.", queued,
            queued == 1 and "Scan" or "Scans"), 0.6, 0.6, 0.6 }
    end
    if db.settings.guildFill ~= false and enabled() then
        local n = #Market.GuildGaps()
        if n > 0 then
            out[#out + 1] = { string.format("Lücken füllen: %d %s, im Hintergrund (je Absender einer).", n,
                n == 1 and "passender Gildenscan" or "passende Gildenscans"), 0.6, 0.6, 0.6 }
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Nachrichten
---------------------------------------------------------------------------
-- Ankündigung "A" (Format 1) oder "B" (Format 2) verarbeiten
local function Seen(from, id, t, k, n, size, v2)
    local key = from .. ":" .. id
    local seen = List()
    local isNew = not seen[key]
    local e = seen[key] or { from = from, id = id }
    e.t, e.kind, e.n, e.seen = t, k, n, time()
    if size then e.size = size end
    if v2 then e.v = 2 end
    seen[key] = e
    -- mehr als KEEP Scans von ihm bekannt: die ältesten hat er nicht mehr (auch dieser, wenn er dazugehört)
    if PruneStale(from) > 0 and not seen[key] then
        if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
        return
    end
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
        if db.settings.guildAuto ~= false and e.t > (db.lastScanAt or 0) + 600 and not Busy(from) and not Busy()
            and time() - (G.lastAuto[from] or 0) >= ASK_EVERY then
            G.lastAuto[from] = time()
            Market.GuildRequest(e)
        end
    end
    -- angefangen und unterbrochen (z. B. /reload): weiter holen, sobald der Absender sich meldet; ebenso, wenn ein
    -- Twink denselben Scan anbietet, dessen Download beim anderen Charakter abbrach (aufgehobene Stücke). Lädt von
    -- ihm schon etwas, bleibt er vorgemerkt (GuildRequest) und kommt danach dran.
    if ((not isNew and e.want) or Unpark(Ident(e))) and not Imported(e) and not G.downloads[key] and not Busy() then
        Market.GuildRequest(e)
    end
    ScheduleFill()
    if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
end

-- Mitlesen: Die Stücke gehen ohne Empfänger an die ganze Gilde, auch die eines Scans, den jemand anderes angefragt
-- hat. Bringt der Scan etwas (neuer als die eigenen Daten oder eine Lücke), liest GoldFlip ohne eigene Anfrage mit
-- und fragt nach der Übertragung nur nach den Stücken, die vor dem Einstieg kamen. Je Scan höchstens alle 5 Minuten
-- neu entschieden (die Lückensuche ist nicht billig).
local function Along(key, v2)
    local e = List()[key]
    if type(e) ~= "table" or not e.t or not enabled() then return nil end
    local now = GetTime()
    if now - (G.along[key] or -1e9) < 300 then return nil end
    G.along[key] = now
    if v2 and not (Codec.CanCompress() and G.wire ~= false) then return nil end
    if Busy(nil, MAX_ALONG) or time() - (G.failed[key] or 0) <= 3600 then return nil end
    local worth = db.settings.guildAuto ~= false and e.t > (db.lastScanAt or 0) + 600
    if not worth and db.settings.guildFill ~= false then
        for _, g in ipairs(Market.GuildGaps()) do if g.key == key then worth = true break end end
    end
    if not worth or not Market.GuildRequest(e, nil, { v2 = v2 }) then return nil end
    return G.downloads[key]
end

local function OnMessage(text, channel, sender)
    local from = shortName(sender)
    local kind = string.sub(text, 1, 1)
    if kind == "T" then -- Leitungsprobe: nur die eigene zählt
        if isMe(from) and channel == "GUILD" then OnProbe(text) end
        return
    end
    if isMe(from) or not db then return end -- eigene Nachrichten (der Gildenkanal schickt sie zurück)
    Market.GuildPurge()
    if kind == "A" and channel == "GUILD" then
        local id, t, k, n, size = string.match(text, "^A|(%d+)|(%d+)|(%a)|(%d+)|(%d+)$")
        if not id then return end
        Seen(from, tonumber(id), tonumber(t), k, tonumber(n), tonumber(size), false)
    elseif kind == "B" and channel == "GUILD" then
        local id, t, k, n = string.match(text, "^B|(%d+)|(%d+)|(%a)|(%d+)$")
        if not id then return end
        Seen(from, tonumber(id), tonumber(t), k, tonumber(n), nil, Codec.CanCompress() and G.wire ~= false)
    elseif kind == "L" and channel == "GUILD" then
        if not enabled() or time() - (G.lastAnswer or 0) < 60 then return end
        G.lastAnswer = time()
        C_Timer.After(1 + math.random() * 4, function()
            for _, e in ipairs(db.scanArchive or {}) do Announce(e) end
        end)
    elseif (kind == "R" or kind == "Q") and channel == "GUILD" then
        -- R|Ziel|id oder R|Ziel|id|Bereiche (nur die fehlenden Stücke, z. B. nach einem Ladebildschirm); Q = komprimiert
        local target, id, ranges = string.match(text, "^[RQ]|([^|]+)|(%d+)|?([%d,%-]*)$")
        if not target or not isMe(target) or not enabled() then return end
        local v2 = kind == "Q"
        if v2 and not Codec.CanCompress() then return end
        local found = false
        for _, e in ipairs(db.scanArchive or {}) do
            if e.id == tonumber(id) then
                found = true
                Market.GuildRemember("out", from, e.t, e.n)
                if v2 and not G.packed[e.id] then PackAndServe(e, ranges) else Serve(e, ranges, v2) end
                break
            end
        end
        -- nicht mehr im Archiv (nur die 6 neuesten bleiben): "N|id" = nicht mehr da (ab 1.35.2; ältere Versionen
        -- ignorieren es), höchstens einmal je Minute und Scan
        if not found and time() - (G.gone[id] or 0) >= 60 then
            G.gone[id] = time()
            Send("GUILD", nil, "N|" .. id)
        end
    elseif kind == "N" and channel == "GUILD" then
        -- der Absender hat diesen Scan nicht mehr: aus der Liste, ein Download dafür endet, der nächste kommt dran
        local id = string.match(text, "^N|(%d+)$")
        local key = id and (from .. ":" .. id)
        if key and List()[key] then
            Forget(key)
            if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
            ScheduleFill(2)
        end
    elseif (kind == "D" or kind == "E") and (channel == "GUILD" or channel == "WHISPER") then -- Flüstern: ältere Testversion
        local id, seq, total, payload = string.match(text, "^[DE]|(%d+)|(%d+)|(%d+)|(.*)$")
        local key = id and (from .. ":" .. id)
        if key then G.active[from] = GetTime() end -- er sendet gerade (für Watch: Warten ist kein Fehlversuch)
        local dl = key and (G.downloads[key] or Along(key, kind == "E"))
        -- nicht angefragt (und nicht lohnend zum Mitlesen) oder im anderen Format: verwerfen
        if not dl or (kind == "E") ~= (dl.v2 == true) then return end
        seq, total = tonumber(seq), tonumber(total)
        if seq < 1 or seq > total or total > 5000 then return end
        if dl.total and dl.total ~= total then
            -- fortgesetzt, aber anders gepackt: die aufgehobenen Stücke passen nicht, neu beginnen
            if not dl.resumed then return end
            dl.parts, dl.got, dl.total, dl.resumed = {}, 0, nil, nil
        end
        if not dl.parts[seq] then dl.parts[seq], dl.got = payload, dl.got + 1 end
        dl.fresh = (dl.fresh or 0) + 1
        dl.last, dl.lastAt, dl.waiting = time(), GetTime(), nil
        dl.total = total
        if dl.got >= total then
            G.downloads[key] = nil
            local data = table.concat(dl.parts, "", 1, total)
            if dl.v2 then
                ImportJob(dl.entry, data)
            else
                local ok, err = pcall(Market.GuildImport, dl.entry, data)
                if not ok then Print("|cffff6060Gildenscan konnte nicht übernommen werden:|r " .. tostring(err)) end
            end
            ScheduleFill(2) -- der Absender ist frei: der nächste (vorgemerkt, neuer, Lücke)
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
            -- je Absender nur die KEEP neuesten: ältere hat er nicht mehr (bis 1.35.1 blieben sie in der Liste)
            local senders = {}
            for _, e in pairs(db.guildSeen) do senders[e.from or "?"] = true end
            for from in pairs(senders) do PruneStale(from) end
        end
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
        -- Leitungsprobe, dann fragen, wer neue Scans hat, und das alle 15 Minuten wieder (bis die Probe geklappt
        -- hat, auch sie); jede Minute die Gildenliste auffrischen (wer offline ging, verschwindet aus der Liste)
        C_Timer.After(10, SendProbe)
        local function ask()
            if enabled() then
                if G.wire == nil then SendProbe() end
                Market.GuildAsk()
                ScheduleFill()
            end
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
local GAP_TEXT = { "Lücke", "für Rhythmus" }
function Market.RefreshGuildWindow()
    if not win or not win:IsShown() then return end
    local list = {}
    for _, e in pairs(List()) do list[#list + 1] = e end
    table.sort(list, function(a, b) return a.t > b.t end)
    local gaps = {}
    if db.settings.guildFill ~= false then
        for _, g in ipairs(Market.GuildGaps()) do gaps[g.key] = g.prio end
    end
    for i = 1, ROWS do
        local row, e = win.rows[i], list[i]
        if e then
            local key = e.from .. ":" .. e.id
            local dl = DownloadOf(e) -- auch derselbe Scan von einem Twink
            local mark = gaps[key] and ("  ·  " .. T.Hex(C.teal) .. GAP_TEXT[gaps[key]] .. "|r") or ""
            row.text:SetText(string.format("%s  %s%s|r  ·  %s  ·  %d Items%s", e.from, T.Hex(C.muted),
                ns.L.WEEKDAYS_SHORT[tonumber(date("%w", e.t))] .. date(" %d.%m. %H:%M", e.t), KIND_NAME[e.kind] or "Scan",
                e.n or 0, mark))
            if Imported(e) then
                row.btn:SetText("übernommen"); row.btn:Disable()
            elseif Importing(key) or ImportingSame(e) then
                row.btn:SetText("übernimmt ..."); row.btn:Disable()
            elseif dl then
                local txt = dl.waiting and "wartet" or "angefragt"
                if dl.total then
                    local left = math.ceil((dl.total - dl.got) / RATE / 60)
                    txt = string.format("%d %%", math.floor(dl.got / dl.total * 100)) .. (left >= 1 and (" · " .. left .. " Min.") or "")
                end
                row.btn:SetText(txt)
                row.btn:Disable()
            elseif e.want and Busy(e.from, math.huge) then
                -- von diesem Absender lädt schon ein anderer: kommt danach dran
                row.btn:SetText("vorgemerkt"); row.btn:Disable()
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
    local fill = db.settings.guildFill == false and "Lücken füllen ist aus"
        or (next(gaps) and "Lücken werden nach und nach gefüllt" or "keine Lücken, die die Gilde füllen kann")
    win.foot:SetText(string.format("Eigene Scans zum Teilen: %d  ·  %s  ·  %s", #(db and db.scanArchive or {}),
        enabled() and "Teilen ist an" or (T.Hex(C.orange) .. "Teilen ist aus oder keine Gilde|r"), fill))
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
        win.foot:SetPoint("RIGHT", win, "RIGHT", -12, 0)
        win.foot:SetJustifyH("LEFT")
        win.foot:SetWordWrap(false)
    end
    win:Show()
    Market.RefreshGuildWindow()
end
