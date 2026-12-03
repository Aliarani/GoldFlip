-- GoldFlip: Gildenscans kompakt kodieren und komprimieren (ab 1.35)
-- Aus Guild.lua ausgelagert: jede Datei hat ihr eigenes Limit von 200 lokalen Variablen.
---------------------------------------------------------------------------
-- Ein Scan ist eine Liste { id, l (Stufe), s (Zufallswert), p (Preis), q (Menge) }, sortiert nach id, l, s.
--   Format 1 (bis 1.34): "ID-Abstand:Stufe:Suffix:Preis:Menge;" je Item in Basis 62. So steht der Scan auch im
--     Archiv (db.scanArchive), und so senden Versionen ohne Kompression.
--   Format 2 (ab 1.35, nur über die Leitung): "G2|Anzahl" und fünf Spalten (ID-Abstand, Stufe, Zufallswert,
--     Preis, Menge), Werte durch Komma getrennt. Bei gleicher ID wie davor (Varianten mit Zufallswert, an echten
--     Daten 27.000 von 34.500 Items) steht die Stufe nur, wenn sie sich ändert (Stufe + 1), der Zufallswert als
--     Abstand. Danach komprimiert der Client (C_EncodingUtil.CompressString, Zlib mit Prüfsumme) und das Nullbyte
--     wird ersetzt (\0 -> \1\2, \1 -> \1\3); Addon-Nachrichten dürfen alle anderen Bytes enthalten.
--     An einem echten Scan (34.529 Items): 434.000 Zeichen Format 1, 118.000 komprimiert.
-- Umwandeln und Übernehmen laufen als Jobs in Häppchen von etwa 8 ms je Bild (eine Übernahme kostet sonst
-- über 200 ms am Stück). Achtung Lua 5.1: Step() darf nie innerhalb von pcall, table.sort oder gsub-Rückrufen
-- aufgerufen werden (kein yield über C-Grenzen).
local _, ns = ...
local Market = ns.Market
local core = Market.core
local Print = core.Print

local X = {}
Market.GuildCodec = X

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
X.e62, X.d62 = e62, d62

local function Before(a, b)
    if a.id ~= b.id then return a.id < b.id end
    if a.l ~= b.l then return a.l < b.l end
    return a.s < b.s
end
local function SortList(list)
    for i = 2, #list do
        if Before(list[i], list[i - 1]) then table.sort(list, Before) return end
    end
end

-- Format 1: Liste -> Text; Text -> Liste (step: in Jobs alle 250 Items aufrufen)
function Market.GuildEncode(list)
    SortList(list)
    local out, prev = {}, 0
    for i, it in ipairs(list) do
        out[i] = e62(it.id - prev) .. ":" .. e62(it.l) .. ":" .. e62(it.s) .. ":" .. e62(it.p) .. ":" .. e62(it.q) .. ";"
        prev = it.id
    end
    return table.concat(out)
end
function Market.GuildDecode(str, step)
    local out, id = {}, 0
    for a, l, s, p, q in string.gmatch(str or "", "([^:;]*):([^:;]*):([^:;]*):([^:;]*):([^:;]*);") do
        id = id + d62(a)
        local it = { id = id, l = d62(l), s = d62(s), p = d62(p), q = d62(q) }
        it.key = string.format("%d:%d:%d:0", it.id, it.l, it.s)
        local n = #out + 1
        out[n] = it
        if step and n % 250 == 0 then step() end
    end
    return out
end

-- Format 2: spaltenweise
function Market.GuildEncode2(list, step)
    SortList(list)
    local c1, c2, c3, c4, c5 = {}, {}, {}, {}, {}
    local pid, pl, ps = 0, 0, 0
    for i, it in ipairs(list) do
        local d = it.id - pid
        c1[i] = e62(d)
        if d == 0 then
            c2[i] = it.l == pl and "" or e62(it.l + 1)
            c3[i] = e62(it.s - ps)
        else
            c2[i] = e62(it.l)
            c3[i] = e62(it.s)
        end
        c4[i], c5[i] = e62(it.p), e62(it.q)
        pid, pl, ps = it.id, it.l, it.s
        if step and i % 250 == 0 then step() end
    end
    return "G2|" .. #list .. "\n" .. table.concat(c1, ",") .. "\n" .. table.concat(c2, ",") .. "\n"
        .. table.concat(c3, ",") .. "\n" .. table.concat(c4, ",") .. "\n" .. table.concat(c5, ",")
end
-- nil, Grund bei kaputtem Text
function Market.GuildDecode2(str, step)
    local n, rest = string.match(str or "", "^G2|(%d+)\n(.*)$")
    n = tonumber(n)
    if not n then return nil, "kein Format 2" end
    if n == 0 then return {} end
    local cols = {}
    for line in string.gmatch(rest .. "\n", "([^\n]*)\n") do cols[#cols + 1] = line end
    if #cols ~= 5 then return nil, "Spalten fehlen" end
    local vals = {}
    for k = 1, 5 do
        local t, m = {}, 0
        for v in string.gmatch(cols[k] .. ",", "([^,]*),") do m = m + 1; t[m] = v end
        if m ~= n then return nil, "Spalte " .. k .. " unvollständig" end
        vals[k] = t
        if step then step() end
    end
    local ids, lvls, sufs, prices, qtys = vals[1], vals[2], vals[3], vals[4], vals[5]
    local out, id, l, s = {}, 0, 0, 0
    for i = 1, n do
        local d = d62(ids[i])
        id = id + d
        if d == 0 then
            if lvls[i] ~= "" then l = d62(lvls[i]) - 1 end
            s = s + d62(sufs[i])
        else
            l, s = d62(lvls[i]), d62(sufs[i])
        end
        out[i] = { id = id, l = l, s = s, p = d62(prices[i]), q = d62(qtys[i]),
                   key = string.format("%d:%d:%d:0", id, l, s) }
        if step and i % 250 == 0 then step() end
    end
    return out
end

---------------------------------------------------------------------------
-- Kompression (Client) und Nullbyte ersetzen
---------------------------------------------------------------------------
function X.CanCompress()
    local cu = C_EncodingUtil
    return type(cu) == "table" and type(cu.CompressString) == "function" and type(cu.DecompressString) == "function"
end
local function Method() local e = Enum and Enum.CompressionMethod return e and e.Zlib or 1 end
local function Level() local e = Enum and Enum.CompressionLevel return e and e.OptimizeForSize or 2 end

-- Lua 5.1 kennt \0 in Mustern nur als %z, neuere Versionen (Tests) direkt
local NUL = string.find("\0", "%z") and "%z" or "\0"
local ESC_PAT = "[" .. NUL .. "\1]"
local ESC = { ["\0"] = "\1\2", ["\1"] = "\1\3" }
local UNESC = { ["\2"] = "\0", ["\3"] = "\1" }
function X.Escape(s) return (string.gsub(s, ESC_PAT, ESC)) end
function X.Unescape(s) return (string.gsub(s, "\1([\2\3])", UNESC)) end

-- Text -> sendefertige Daten (nil, wenn der Client nicht komprimieren kann)
function X.Pack(text)
    if not X.CanCompress() then return nil end
    local ok, z = pcall(C_EncodingUtil.CompressString, text, Method(), Level())
    if not ok or type(z) ~= "string" or z == "" then return nil end
    return X.Escape(z)
end
-- empfangene Daten -> Text (nil bei falscher Prüfsumme oder ohne Kompression)
function X.Unpack(payload)
    if not X.CanCompress() then return nil end
    local ok, text = pcall(C_EncodingUtil.DecompressString, X.Unescape(payload), Method())
    if not ok or type(text) ~= "string" then return nil end
    return text
end

---------------------------------------------------------------------------
-- Jobs: nacheinander, je Bild etwa BUDGET ms (ohne Uhr: alle 2000 Items eine Pause)
---------------------------------------------------------------------------
local BUDGET = 8
local jobs, ticking, running = {}, false, nil
X.jobs = jobs

local function Resume(job)
    running = job
    X.deadline = debugprofilestop and (debugprofilestop() + BUDGET) or nil
    X.count = 0
    local ok, err = coroutine.resume(job.co)
    running = nil
    if not ok then
        job.dead = true
        Print("|cffff6060Gilde:|r " .. tostring(err))
    elseif coroutine.status(job.co) == "dead" then
        job.dead = true
    end
end
local function Tick()
    ticking = false
    while jobs[1] and jobs[1].dead do table.remove(jobs, 1) end
    local job = jobs[1]
    if not job then return end
    Resume(job)
    if job.dead then table.remove(jobs, 1) end
    if jobs[1] then
        ticking = true
        C_Timer.After(0, Tick)
    end
end
function X.AddJob(kind, fn)
    jobs[#jobs + 1] = { kind = kind, co = coroutine.create(fn) }
    if not ticking then
        ticking = true
        C_Timer.After(0, Tick)
    end
end
-- in einem Job alle 250 Items aufrufen: Pause bis zum nächsten Bild, wenn die Zeit dieses Bildes um ist
function X.Step()
    if not running then return end
    X.count = X.count + 1
    if X.deadline then
        if debugprofilestop() < X.deadline then return end
    elseif X.count % 8 ~= 0 then
        return
    end
    coroutine.yield()
end
function X.Busy(kind)
    for _, j in ipairs(jobs) do
        if not j.dead and (not kind or j.kind == kind) then return true end
    end
    return false
end
-- Jobs sofort zu Ende bringen (Ausloggen, vor dem nächsten eigenen Scan, vor "Preisverlauf löschen").
-- Aus einem laufenden Job heraus nicht: der läuft danach ohnehin weiter.
function X.Flush(kind)
    if running then return end
    for _, job in ipairs(jobs) do
        if not job.dead and (not kind or job.kind == kind) then
            while not job.dead do Resume(job) end
        end
    end
end
-- Übernahmen aus der Gilde schreiben Verlauf, Tagespreise und Rhythmus: Market.FlushStore bringt sie mit zu Ende
function Market.GuildFlush() X.Flush("import") end
