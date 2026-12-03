-- GoldFlip: Export (GoldFlipExport) und Lua-Schnittstelle für andere Addons (GoldFlipAPI.v1).
-- Aus GoldFlip.lua ausgelagert: jede Datei hat ihr eigenes Limit von 200 lokalen Variablen.
---------------------------------------------------------------------------
-- WoW-Addons können kein Netzwerk öffnen. Darum schreibt GoldFlip einen lesbaren Export
-- in die gespeicherte Variable GoldFlipExport (Datei SavedVariables\GoldFlip.lua, das Spiel
-- schreibt sie beim Ausloggen und bei /reload). Der beiliegende GoldFlip-API-Server liest
-- diese Datei und stellt sie als REST-Schnittstelle bereit (siehe api/openapi.yaml).
-- Andere Addons erreichen dieselben Daten live über GoldFlipAPI.v1.
local _, ns = ...
local Market = ns.Market
local core = Market.core
local Median, GetInfo, DisplayName, PlayerLevel = core.Median, core.GetInfo, core.DisplayName, core.PlayerLevel
local ProfileOf, BuildWeights, Score, StatsOfLink = core.ProfileOf, core.BuildWeights, core.Score, core.StatsOfLink
local UpgradeContext, CanUse = core.UpgradeContext, core.CanUse
local Deposit, SellTime, deals = core.Deposit, core.SellTime, core.deals
local db
Market.Bind(function(d) db = d end)

local EXPORT_SCHEMA = 1
local DAILY_DAYS = 14

-- nur einfache Werte übernehmen (Zahlen, Text, Wahrheitswerte), Tabellen bis zu einer Tiefe
local function Clean(v, depth)
    local t = type(v)
    if t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return nil end -- NaN/unendlich: kein JSON
        return v
    elseif t == "string" or t == "boolean" then
        return v
    elseif t == "table" and (depth or 0) > 0 then
        local out, any = {}, false
        for k, x in pairs(v) do
            local kt = type(k)
            if kt == "string" or kt == "number" then
                local c = Clean(x, depth - 1)
                if c ~= nil then out[k] = c; any = true end
            end
        end
        return any and out or nil
    end
    return nil
end

local function KeyParts(key)
    local id, ilvl, suffix = string.match(key or "", "^(%d+):(%-?%d+):(%-?%d+)")
    return tonumber(id), tonumber(ilvl), tonumber(suffix)
end

local function DealList(list, kind)
    local out = {}
    for _, d in ipairs(list or {}) do
        local e = Clean(d, 1) or {}
        e.parts, e.alts, e.profile, e.capNotes, e.lostEnchant = nil, nil, nil, nil, nil
        e.kind = kind
        e.name = DisplayName(d)
        if type(d.doubts) == "table" then
            e.doubts = {}
            for i, code in ipairs(d.doubts) do e.doubts[i] = code end
        end
        if d.key then
            local _, ilvl, suffix = KeyParts(d.key)
            e.itemLevelKey, e.suffix = ilvl, suffix
        end
        if d.parts then
            e.statParts = {}
            for _, p in ipairs(d.parts) do
                e.statParts[#e.statParts + 1] = { stat = p.id, value = Clean(p.value), score = Clean(p.score) }
            end
        end
        out[#out + 1] = e
    end
    return out
end

local function Market_()
    local items = {}
    local today = ns.L.Day()
    for key, h in pairs(db.history or {}) do
        if type(h) == "table" and #h > 0 then
            local id, ilvl, suffix = KeyParts(key)
            local lo, hi = math.huge, 0
            for _, v in ipairs(h) do
                if v < lo then lo = v end
                if v > hi then hi = v end
            end
            local daily
            local dh = db.daily and db.daily[key]
            if type(dh) == "table" then
                for i = DAILY_DAYS - 1, 0, -1 do
                    local v = dh[today - i]
                    if v then
                        daily = daily or {}
                        daily[#daily + 1] = { date = date("%Y-%m-%d", (today - i) * 86400 + 43200), price = v }
                    end
                end
            end
            -- üblicher Preis wie überall (nach Zeit gewichtet; samples = zählende Scans, abgerundet)
            local med, samples = Market.Prices.Stats(h, id, suffix)
            -- nur Items, die in den letzten Tagen gescannt wurden (hält die Datei klein)
            if daily or not (type(dh) == "table" and next(dh)) then items[#items + 1] = {
                key = key, itemID = id, itemLevel = ilvl, suffix = suffix,
                name = db.keyNames and db.keyNames[key] or nil,
                category = id and Market.Category(id) or nil,
                samples = math.floor(samples + 1e-9), median = med,
                min = lo, max = hi, last = h[#h],
                daily = daily,
            } end
        end
    end
    table.sort(items, function(a, b) return a.key < b.key end)
    local info = db.lastScanInfo
    return { items = items, lastScan = Clean(info, 1) }
end

local function Rhythm_()
    local patterns = {}
    for _, r in ipairs(ns.L.SeasonRows(db)) do
        patterns[#patterns + 1] = {
            key = r.key, itemID = r.itemID, name = db.keyNames and db.keyNames[r.key] or nil,
            preliminary = r.preliminary, averagePrice = Clean(r.price),
            cheapAt = r.buyLabel, cheapPct = Clean(r.buyPct),
            expensiveAt = r.sellLabel, expensivePct = Clean(r.sellPct),
            spreadPct = Clean(r.spread), hourDays = r.hourDays, weekdayWeeks = r.dayWeeks,
        }
    end
    table.sort(patterns, function(a, b) return (a.spreadPct or 0) > (b.spreadPct or 0) end)
    local grid, covered, gaps = ns.L.Coverage(db)
    local cells = {}
    for w = 0, 6 do
        for h = 0, 23 do cells[#cells + 1] = { weekday = w, hour = h, scans = grid[w][h] } end
    end
    return { patterns = patterns, coverage = { coveredHours = covered, totalHours = 168, cells = cells,
             gaps = Clean(gaps, 2) } }
end

local function Velocity_()
    local out = {}
    for key, e in pairs(db.velocity or {}) do
        local rate, windows = ns.L.Velocity(db, key)
        if rate then
            out[#out + 1] = { key = key, itemID = (KeyParts(key)), perDay = rate, windows = windows,
                              listedNow = Clean(e.q) }
        end
    end
    table.sort(out, function(a, b) return a.perDay > b.perDay end)
    return { items = out }
end

local function Ledger_()
    local tx = {}
    for _, e in ipairs(db.ledger or {}) do
        local c = Clean(e, 1) or {}
        tx[#tx + 1] = c
    end
    local stock, total = ns.L.OpenStockDetail(db)
    local st = {}
    for _, r in ipairs(stock) do
        st[#st + 1] = { key = r.matchKey, itemID = r.itemID, name = r.name, count = r.count,
                        cost = Clean(r.cost), unitCost = Clean(r.unit), since = r.since }
    end
    return { transactions = tx, stock = { items = st, totalCost = Clean(total) } }
end

local function Finance_()
    local now = time()
    local function period(label, from)
        local st = ns.L.Compute(db, from, now)
        local days = {}
        for day, v in pairs(st.byDay) do
            days[#days + 1] = { day = day, net = v, income = st.byDayIn[day] or 0, expense = st.byDayOut[day] or 0,
                                flipProfit = st.byDayFlip[day] or 0 }
        end
        table.sort(days, function(a, b) return tostring(a.day) < tostring(b.day) end)
        return { period = label, from = from, to = now, income = st.income, expense = st.expense, net = st.net,
                 realizedProfit = st.realized, auctionCut = st.cut, buys = st.buys, sells = st.sells, days = days }
    end
    local startToday = now - (tonumber(date("%H", now)) * 3600 + tonumber(date("%M", now)) * 60 + tonumber(date("%S", now)))
    return { periods = {
        period("today", startToday), period("7d", now - 7 * 86400),
        period("30d", now - 30 * 86400), period("all", 0),
    } }
end

local function Log_()
    local out = {}
    for id, e in pairs(db.log or {}) do
        local c = Clean(e, 1) or {}
        c.id = c.id or id
        out[#out + 1] = c
    end
    table.sort(out, function(a, b) return (a.time or 0) > (b.time or 0) end)
    return { entries = out }
end

local function Character_()
    local u = db.upgrade or {}
    local cls = ns.CLASSES[u.class or ""]
    local spec
    for _, sp in ipairs(cls and cls.specs or {}) do if sp.id == u.spec then spec = sp end end
    local weights = spec and Clean(BuildWeights(spec, ProfileOf(u.profile)), 1) or nil
    local equipped = {}
    if GetInventoryItemLink and weights then
        local w = BuildWeights(spec, ProfileOf(u.profile))
        for slot = 1, 19 do
            local link = GetInventoryItemLink("player", slot)
            if link then
                local _, _, _, loc = C_Item.GetItemInfoInstant(link)
                equipped[#equipped + 1] = { slot = slot, itemID = tonumber(string.match(link, "item:(%d+)")),
                    name = string.match(link, "|h%[(.-)%]|h"), link = link, equipLoc = loc,
                    score = Clean(Score(StatsOfLink(link), w, loc, nil, slot == 17 and "oh" or nil)) }
            end
        end
    end
    local name = UnitName and UnitName("player") or nil
    local _, classFile = UnitClass and UnitClass("player")
    return {
        name = name, class = classFile, level = PlayerLevel(),
        faction = UnitFactionGroup and UnitFactionGroup("player") or nil,
        upgradeTarget = { class = u.class, spec = u.spec, profile = u.profile, level = u.level },
        weights = weights, equipped = equipped,
    }
end

local function Recipes_()
    local out = {}
    for id, r in pairs(db.recipes or {}) do
        local c = Clean(r, 4) or {}
        c.recipeID = c.recipeID or id
        out[#out + 1] = c
    end
    return { recipes = out, vendorPrices = Clean(db.vendorBuy, 2) }
end

local SECTIONS = {
    market = Market_, rhythm = Rhythm_, velocity = Velocity_, ledger = Ledger_, finance = Finance_,
    log = Log_, character = Character_, recipes = Recipes_,
    deals = function()
        -- Handwerk und Verkaufen werden für die Anzeige erst beim Aufrufen berechnet
        local okC, craft = pcall(Market.CraftRows)
        local okS, stock = pcall(Market.StockRows)
        local okO, own = pcall(Market.OwnRows)
        return { snipes = DealList(deals.SNIPE, "snipe"), vendor = DealList(deals.VENDOR, "vendor"),
                 upgrades = DealList(deals.UPGRADE, "upgrade"),
                 crafting = DealList(okC and craft or {}, "craft"),
                 sell = DealList(okS and stock or {}, "sell"),
                 ownAuctions = DealList(okO and own or {}, "own-auction") }
    end,
    settings = function() return Clean(db.settings, 2) end,
}
Market.EXPORT_SECTIONS = SECTIONS

local function Meta()
    return { schema = EXPORT_SCHEMA, addonVersion = Market.CurrentVersion and Market.CurrentVersion() or nil,
             generatedAt = time(), realmKey = db.realmKey }
end

-- einen Abschnitt live bauen (für GoldFlipAPI und den Export)
function Market.BuildSection(name)
    local f = SECTIONS[name]
    if not f or not db then return nil end
    local ok, res = pcall(f)
    if ok then return res end
    return nil, res
end

-- vollständigen Export in GoldFlipExport schreiben (pro Realm/Fraktion ein Eintrag)
-- force: auch ohne den Schalter in den Einstellungen (/gf export, einmalig auf Wunsch)
function Market.WriteExport(force)
    if not db or not db.realmKey or not (force or db.settings.apiExport) then return false end
    if type(GoldFlipExport) ~= "table" then GoldFlipExport = {} end
    local ex = GoldFlipExport
    ex.schema = EXPORT_SCHEMA
    ex.realms = type(ex.realms) == "table" and ex.realms or {}
    local r = { meta = Meta() }
    for name in pairs(SECTIONS) do r[name] = Market.BuildSection(name) end
    ex.realms[db.realmKey] = r
    ex.lastRealm = db.realmKey
    ex.updatedAt = time()
    return true
end

-- Schnittstelle für andere Addons: GoldFlipAPI.v1.Get("deals"), GetPrice(itemID) usw.
-- Gezielte Abfragen je Item (wie Auctionator.API.v1): item = Item-ID, Item-Link oder GoldFlip-Schlüssel
-- ("ID:Stufe:Suffix:0"). Alle Werte in Kupfer. Ohne Daten liefern die Abfragen nil.
local A = { cb = {} } -- eine Tabelle statt vieler Datei-Locals (Lua-Grenze 200)
function Market.FireCallbacks(event, ...)
    for _, fn in ipairs(A.cb) do pcall(fn, event, ...) end
end
function A.ApiItem(item)
    local id, key
    if type(item) == "string" then
        if string.match(item, "^%d+:") then
            id, key = tonumber(string.match(item, "^(%d+)")), item
        else
            id = tonumber(string.match(item, "item:(%d+)")) or tonumber(item)
        end
    else
        id = tonumber(item)
    end
    if not key and id and db then key = Market.Index().byID[id] end
    return id, key
end
function A.ApiPrice(item)
    if not db then return nil end
    local id, key = A.ApiItem(item)
    if not key then return nil end
    local m = Market.Index().byKey[key]
    local usual, samples = Market.Prices.Usual(key)
    local _, rate = SellTime(key, m and m.qty or 0)
    return { itemID = id or tonumber(string.match(key, "^(%d+)")), key = key, price = m and m.price or nil,
             quantity = m and m.qty or nil, live = m and m.live or false,
             median = usual, samples = math.floor((samples or 0) + 1e-9), salesPerDay = rate }
end
function A.ApiDeal(item)
    if not db then return nil end
    local id, key = A.ApiItem(item)
    if not id then return nil end
    local out
    for kind, list in pairs({ snipe = deals.SNIPE, vendor = deals.VENDOR, upgrade = deals.UPGRADE }) do
        for _, d in ipairs(list) do
            if d.itemID == id and (not key or not d.key or d.key == key or kind == "upgrade") then
                out = out or {}
                out[kind] = { price = d.price, target = d.target, profit = d.profit, quantity = d.qty, key = d.key,
                              gainPct = d.pct, top = d.top or nil, unsure = d.unsure or nil }
                if d.doubts then
                    out[kind].doubts = {}
                    for i, code in ipairs(d.doubts) do out[kind].doubts[i] = code end
                end
                break
            end
        end
    end
    return out
end
function A.ApiSell(item, unitCost)
    local p = A.ApiPrice(item)
    if not p then return nil end
    local s = db.settings
    local base = p.median or p.price
    if not base then return nil end
    local price, reason, note
    if p.price and p.price >= base * 0.9 then
        price, reason, note = math.max(1, p.price - 1), "undercut", "Knapp unter dem günstigsten Angebot."
    elseif p.price then
        price, reason, note = base, "marketLow", "Der Markt ist gerade billig. Zum üblichen Preis einstellen oder abwarten."
    else
        price, reason, note = base, "median", "Üblicher Preis aus deinen Scans."
    end
    local _, _, _, vendor = GetInfo(p.itemID or 0)
    local dep = p.itemID and Deposit(p.itemID, vendor) or 0
    if type(unitCost) == "number" then
        local floor = (unitCost + dep) / (1 - s.ahCut)
        if price < floor then
            price, reason, note = math.ceil(floor), "floor", "Darunter wäre es Verlust. Zum Mindestpreis einstellen."
        end
    end
    local r = { price = price, reason = reason, note = note, deposit = dep, ahCut = s.ahCut,
                salesPerDay = p.salesPerDay }
    if type(unitCost) == "number" then r.profit = price * (1 - s.ahCut) - dep - unitCost end
    local prof = ns.L.SeasonProfile(db, p.key)
    if prof and (prof.sellHour or prof.sellDay) then
        r.bestTime, r.bestPct = ns.L.TimeLabel(prof.sellDay, prof.sellHour), prof.sellPct
    end
    return r
end
function A.ApiRhythm(item)
    if not db then return nil end
    local _, key = A.ApiItem(item)
    local p = key and ns.L.SeasonProfile(db, key)
    if not p or not (p.hourEffect or p.dayEffect) then return nil end
    return { cheapAt = ns.L.TimeLabel(p.buyDay, p.buyHour), cheapPct = p.buyPct,
             expensiveAt = ns.L.TimeLabel(p.sellDay, p.sellHour), expensivePct = p.sellPct,
             spreadPct = p.spread, nowPct = p.nowPct, preliminary = p.preliminary and true or false,
             hourDays = p.hourDays, weekdayWeeks = p.dayWeeks, averagePrice = p.avgPrice }
end
function A.ApiUpgrade(link)
    if type(link) ~= "string" or not db then return nil end
    local ok, ctx = pcall(UpgradeContext)
    if not ok or type(ctx) ~= "table" then return nil end
    -- dieselbe Rechnung wie der Upgrades-Reiter: Tragbarkeit, Nebenhand, Obergrenzen je Platz, Effekte
    local stats = StatsOfLink(link)
    local itemID = tonumber(string.match(link, "item:(%d+)"))
    local _, _, _, loc, _, classID, subclassID = C_Item.GetItemInfoInstant(link)
    if not stats or not loc or loc == "" or not ns.EQUIP_SLOTS[loc] then return nil end
    local minLevel = itemID and select(5, GetInfo(itemID))
    local usable = CanUse(ctx.cls, ctx.level, loc, classID, subclassID, ctx.spec, ctx.strict)
        and not (minLevel and minLevel > ctx.level)
    local score = Score(stats, ctx.w, loc)
    local ohScore
    if loc == "INVTYPE_WEAPON" and ctx.canDual and ns.HandSpeedMatters(ctx.w) then
        ohScore = Score(stats, ctx.w, loc, nil, "oh")
        if not ctx.own and ohScore > score then score = ohScore end
    end
    local r = { score = score, usable = usable and true or false, own = ctx.own,
                class = db.upgrade.class, spec = db.upgrade.spec, profile = db.upgrade.profile }
    -- verglichen wird mit deiner Ausrüstung nur, wenn im Upgrades-Reiter deine eigene Klasse gewählt ist
    if not ctx.own then return r end
    Market.eqMissing = false
    local cmp = Market.CompareEquipped(ctx, stats, loc, itemID, score, ohScore)
    if not cmp then return r end
    r.score, r.equipped, r.slot, r.hand = cmp.score, cmp.equipped, cmp.label, cmp.hand
    r.gain = cmp.score - cmp.equipped
    r.gainPct = cmp.equipped > 0 and r.gain / cmp.equipped * 100 or nil
    r.loading = Market.eqMissing or nil -- getragene Items noch nicht geladen: später nochmal fragen
    for _, n in ipairs(cmp.capNotes or {}) do
        r.caps = r.caps or {}
        r.caps[#r.caps + 1] = { stat = n.stat, current = n.cur, target = n.cap, item = n.cand, useful = n.useful }
    end
    for _, x in ipairs(cmp.repl or {}) do
        local fx = x[1] and ns.ItemEffect(x[1])
        if fx then
            r.effectLost = fx
            if not ns.EffectProcDps(fx) then r.unsure = true end
        end
    end
    return r
end

GoldFlipAPI = {
    v1 = {
        Version = function() return Market.CurrentVersion and Market.CurrentVersion() end,
        Sections = function()
            local out = {}
            for name in pairs(SECTIONS) do out[#out + 1] = name end
            table.sort(out)
            return out
        end,
        Get = function(name) return Market.BuildSection(name) end,
        Meta = function() return db and Meta() or nil end,
        -- Preis aus deinen Scans: price (günstigstes Angebot), quantity, median, samples, salesPerDay
        GetPrice = A.ApiPrice,
        -- aktueller Deal: { snipe = {...}, vendor = {...}, upgrade = {...} } (nur was zutrifft)
        GetDeal = A.ApiDeal,
        -- Preisvorschlag zum Einstellen; unitCost (Einkaufspreis) optional für Mindestpreis und Gewinn
        GetSellSuggestion = A.ApiSell,
        -- günstigste/teuerste Zeit, falls ein Rhythmus erkannt ist
        GetRhythm = A.ApiRhythm,
        -- Wertung eines Items wie im Upgrades-Tab (Tragbarkeit, Platz mit Obergrenzen, Effekte; README)
        GetUpgrade = A.ApiUpgrade,
        -- fn(event, ...) bei "SCAN_FINISHED" ("market" oder "upgrade", "browse" oder "replicate")
        RegisterCallback = function(fn)
            if type(fn) ~= "function" then return false end
            for _, f in ipairs(A.cb) do if f == fn then return true end end
            A.cb[#A.cb + 1] = fn
            return true
        end,
        UnregisterCallback = function(fn)
            for i, f in ipairs(A.cb) do
                if f == fn then table.remove(A.cb, i) return true end
            end
            return false
        end,
    },
}
