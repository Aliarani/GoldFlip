-- GoldFlip: Kassenbuch (echte Käufe/Verkäufe) und Preisverlauf pro Tag.
--
-- Quellen für echte Transaktionen:
--   * Briefkasten: Jede AH-Transaktion kommt als Rechnung per Post
--     ("Auktion gewonnen" / "Auktion erfolgreich"). GetInboxInvoiceInfo liefert
--     Item, Anzahl und Betrag. Das ist dieselbe Quelle, die etablierte
--     Gold-Addons nutzen. Erfasst wird, sobald du den Briefkasten öffnest.
--   * Händler: Solange ein Händlerfenster offen ist, wird Geldzuwachs mit den
--     Items abgeglichen, die dabei aus den Taschen verschwunden sind.

local _, ns = ...
local L = {}
ns.L = L

local MAIL_DAYS = 30        -- AH-Post bleibt 30 Tage im Briefkasten
local LEDGER_MAX = 3000     -- älteste Einträge fallen danach raus
local SEEN_KEEP = 45 * 86400
L.PRICE_DAYS = 35           -- so lange wird der Tagespreis gespeichert

function L.Init(db)
    for _, k in ipairs({ "ledger", "seenMail", "daily", "season", "velocity", "coverage", "watch", "recipes" }) do
        if type(db[k]) ~= "table" then db[k] = {} end
    end
end

-- Kalendertag (lokal) als Schlüssel, z. B. "20261126"
function L.DayKey(t)
    return date("%Y%m%d", t or time())
end

-- Tagesnummer für Preisverlauf (fortlaufend)
function L.Day(t)
    return math.floor((t or time()) / 86400)
end

---------------------------------------------------------------------------
-- Kassenbuch
---------------------------------------------------------------------------

function L.Add(db, e)
    db.ledgerSeq = (db.ledgerSeq or 0) + 1
    e.id = db.ledgerSeq
    db.ledger[#db.ledger + 1] = e
    if #db.ledger > LEDGER_MAX then
        table.sort(db.ledger, function(a, b) return a.t < b.t end)
        while #db.ledger > LEDGER_MAX do table.remove(db.ledger, 1) end
    end
    return e
end

function L.Remove(db, id)
    for i, e in ipairs(db.ledger) do
        if e.id == id then
            table.remove(db.ledger, i)
            return true
        end
    end
    return false
end

-- Item-ID zu einem Namen, falls der Client das Item kennt
local function ResolveID(name)
    if not name then return nil end
    if C_Item.GetItemInfoInstant then
        local ok, id = pcall(C_Item.GetItemInfoInstant, name)
        if ok and type(id) == "number" then return id end
    end
    local _, link = C_Item.GetItemInfo(name)
    if link then return tonumber(string.match(link, "item:(%d+)")) end
    return nil
end
L.ResolveID = ResolveID

-- Liest AH-Rechnungen aus dem Briefkasten. Gibt neue Einträge zurück.
-- Mehrere gleiche Rechnungen (gleiches Item, gleicher Betrag, gleiche Menge) sind
-- normal, z. B. fünf einzelne Auktionen à 1 Stück zum selben Preis. Sie kommen
-- gleichzeitig an und sehen identisch aus. Deshalb wird gezählt, wie viele davon
-- gleichzeitig im Briefkasten liegen, und nur der Zuwachs erfasst.
local MAIL_WINDOW = 20 * 60 -- Sekunden: so weit dürfen Ablaufzeiten derselben Lieferung auseinanderliegen

-- Wie viele Briefe dieser Lieferung sind schon erfasst?
local function SeenMail(db, base, expiry)
    local list = db.seenMail["v2|" .. base]
    if type(list) == "table" then
        for _, e in ipairs(list) do
            if math.abs((e.e or 0) - expiry) <= MAIL_WINDOW then return e.k or 1, e end
        end
    end
    -- Erfasst von einer älteren Version (dort zählte jede Lieferung nur einmal)
    local bucket = math.floor(expiry / 900)
    for b = bucket - 1, bucket + 1 do
        if db.seenMail[base .. "|" .. b] then return 1, nil end
    end
    return 0, nil
end

local function RememberMail(db, base, expiry, k, now, entry)
    if entry then
        entry.k, entry.t = math.max(entry.k or 0, k), now
        return
    end
    local key = "v2|" .. base
    if type(db.seenMail[key]) ~= "table" then db.seenMail[key] = {} end
    table.insert(db.seenMail[key], { e = expiry, k = k, t = now })
end

function L.ScanMail(db)
    local added = {}
    if not GetInboxNumItems or not GetInboxInvoiceInfo or not GetInboxHeaderInfo then return added end
    local now = time()
    for sig, v in pairs(db.seenMail) do
        if type(v) == "table" then
            for i = #v, 1, -1 do
                if now - (v[i].t or 0) > SEEN_KEEP then table.remove(v, i) end
            end
            if #v == 0 then db.seenMail[sig] = nil end
        elseif type(v) ~= "number" or now - v > SEEN_KEEP then
            db.seenMail[sig] = nil
        end
    end
    -- Rechnungen einsammeln und gleiche zusammenfassen
    local groups, order = {}, {}
    for i = 1, (GetInboxNumItems() or 0) do
        local invoiceType, itemName, _, bid, _, _, consignment, _, _, _, count = GetInboxInvoiceInfo(i)
        if (invoiceType == "buyer" or invoiceType == "seller") and itemName then
            local _, _, _, _, money, _, daysLeft = GetInboxHeaderInfo(i)
            daysLeft = daysLeft or MAIL_DAYS
            count = (count and count > 0) and count or 1
            local amount
            if invoiceType == "buyer" then
                amount = bid or 0
            else
                amount = (money and money > 0) and money or ((bid or 0) - (consignment or 0))
            end
            if amount > 0 then
                local base = table.concat({ invoiceType, itemName, amount, count }, "|")
                local g = groups[base]
                if not g then
                    g = {}
                    groups[base] = g
                    order[#order + 1] = base
                end
                g[#g + 1] = { expiry = now + daysLeft * 86400, invoiceType = invoiceType, itemName = itemName,
                              count = count, amount = amount, consignment = consignment or 0 }
            end
        end
    end
    for _, base in ipairs(order) do
        local g = groups[base]
        table.sort(g, function(a, b) return a.expiry < b.expiry end)
        local i = 1
        while i <= #g do
            -- eine Lieferung: Briefe mit fast gleicher Ablaufzeit
            local j = i
            while j < #g and g[j + 1].expiry - g[i].expiry <= MAIL_WINDOW do j = j + 1 end
            local m = g[i]
            local k = j - i + 1
            local known, entry = SeenMail(db, base, m.expiry)
            if k > known then
                local sent = math.min(now, m.expiry - MAIL_DAYS * 86400)
                for _ = 1, k - known do
                    added[#added + 1] = L.Add(db, {
                        t = sent, kind = (m.invoiceType == "buyer") and "BUY" or "SELL",
                        name = m.itemName, itemID = ResolveID(m.itemName), count = m.count,
                        amount = m.amount, cut = (m.invoiceType == "seller") and m.consignment or 0,
                        src = "mail",
                    })
                end
            end
            if k > known or not entry then RememberMail(db, base, m.expiry, math.max(k, known), now, entry) end
            i = j + 1
        end
    end
    return added
end

---------------------------------------------------------------------------
-- Händlerverkäufe
---------------------------------------------------------------------------

local merchant = { open = false }

local function ContainerSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    if GetContainerNumSlots then return GetContainerNumSlots(bag) or 0 end
    return 0
end

local function ContainerItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then return info.itemID, info.stackCount or 1, info.hasNoValue, info.hyperlink end
        return nil
    end
    if GetContainerItemInfo then
        local _, count, _, _, _, _, link, _, noValue, itemID = GetContainerItemInfo(bag, slot)
        return itemID, count or 1, noValue, link
    end
end

-- Taschen-Inhalt, getrennt nach Item und vollem Namen (Zufallswerte stehen im Link)
function L.BagCounts()
    local counts = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, ContainerSlots(bag) do
            local id, count, noValue, link = ContainerItem(bag, slot)
            if id and not noValue then
                local name = link and string.match(link, "%[(.-)%]")
                local k = id .. "\t" .. (name or "")
                local c = counts[k]
                if not c then
                    c = { id = id, name = name, count = 0 }
                    counts[k] = c
                end
                c.count = c.count + count
            end
        end
    end
    return counts
end

local function SellPrice(id)
    local name, _, _, _, _, _, _, _, _, _, sell = C_Item.GetItemInfo(id)
    return sell or 0, name
end

-- Was Händler unbegrenzt für Gold verkaufen, als Einkaufspreis merken (für Handwerk)
-- "Muster: Runenstoffhose" -> "Runenstoffhose" (Rezept-Items heißen je Beruf anders)
local RECIPE_PREFIXES = { "Muster", "Pläne", "Rezept", "Formel", "Bauplan", "Schema", "Handbuch", "Anleitung",
                          "Pattern", "Plans", "Recipe", "Formula", "Schematic", "Manual" }
L.RECIPE_PREFIXES = RECIPE_PREFIXES
function L.RecipeItemName(name)
    if type(name) ~= "string" then return nil end
    local pre, rest = string.match(name, "^([^:]+):%s*(.+)$")
    if not pre then return nil end
    for _, p in ipairs(RECIPE_PREFIXES) do if p == pre then return rest end end
    return nil
end

local function MerchantItem(i)
    if GetMerchantItemInfo then
        local ok, _, _, price, quantity, numAvailable, _, _, extendedCost = pcall(GetMerchantItemInfo, i)
        if ok then return price, quantity, numAvailable, extendedCost end
    end
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
        if ok and type(info) == "table" then
            return info.price, info.stackCount, info.numAvailable, info.hasExtendedCost
        end
    end
end

function L.CaptureMerchantPrices(db)
    if not (GetMerchantNumItems and GetMerchantItemID) then return 0 end
    if type(db.vendorBuy) ~= "table" then db.vendorBuy = {} end
    local n = 0
    for i = 1, (GetMerchantNumItems() or 0) do
        local price, quantity, numAvailable, extendedCost = MerchantItem(i)
        local okI = price ~= nil
        local okD, id = pcall(GetMerchantItemID, i)
        local okN, rname = pcall(GetMerchantItemInfo or function() end, i)
        if okN and type(rname) == "string" and price and price > 0 and not extendedCost and L.RecipeItemName(rname) then
            if type(db.vendorRecipes) ~= "table" then db.vendorRecipes = {} end
            db.vendorRecipes[string.lower(L.RecipeItemName(rname))] = price
        end
        if okI and okD and id and price and price > 0 and (numAvailable == -1 or numAvailable == nil)
            and not extendedCost then
            db.vendorBuy[id] = price / math.max(1, quantity or 1)
            n = n + 1
        end
    end
    return n
end

function L.MerchantShow()
    merchant.open = true
    merchant.money = GetMoney()
    merchant.bags = L.BagCounts()
end

function L.MerchantIsOpen() return merchant.open end

-- Gleicht Geld und Taschen seit dem letzten Stand ab. Gibt neue Einträge zurück.
function L.Reconcile(db)
    local added = {}
    if not merchant.open then return added end
    local money = GetMoney()
    local bags = L.BagCounts()
    local delta = money - merchant.money

    local items, expected = {}, 0
    for k, before in pairs(merchant.bags) do
        local now = bags[k] and bags[k].count or 0
        if now < before.count then
            local sell, baseName = SellPrice(before.id)
            if sell > 0 then
                local n = before.count - now
                items[#items + 1] = { id = before.id, name = before.name or baseName, count = n, sell = sell }
                expected = expected + sell * n
            end
        end
    end

    if delta > 0 and expected > 0 then
        -- Nur echte Flips: Verkäufe ohne vorherigen AH-Kauf (Müll, Gefarmtes)
        -- werden nicht erfasst; bei mehr Stück als gekauft nur der gekaufte Teil
        local t = time()
        local open = L.OpenStock(db)
        for _, it in ipairs(items) do
            local key = L.MatchKey(it)
            local n = math.min(it.count, open[key] or 0)
            if n > 0 then
                open[key] = open[key] - n
                added[#added + 1] = L.Add(db, {
                    t = t, kind = "VENDOR", itemID = it.id, name = it.name or ("Item #" .. it.id),
                    count = n, amount = it.sell * n, src = "merchant",
                })
            end
        end
        merchant.money, merchant.bags = money, bags
    elseif delta ~= 0 or expected == 0 then
        -- Einkauf, Reparatur oder Taschen umgeräumt: neuer Ausgangsstand
        merchant.money, merchant.bags = money, bags
    end
    -- Items weg, aber Geld noch nicht da: alten Stand behalten und warten
    return added
end

function L.MerchantClosed(db)
    local added = L.Reconcile(db)
    merchant.open = false
    return added
end

---------------------------------------------------------------------------
-- Auswertung: Einnahmen, Ausgaben, Flip-Gewinn (FIFO)
---------------------------------------------------------------------------

-- Ordnet jedem Verkauf die passenden Einkäufe zu (zuerst gekauft, zuerst
-- verkauft) und summiert alles im Zeitraum [from, to].
-- Schlüssel, über den Käufe und Verkäufe zusammenfinden: der volle Name
-- (inkl. Zufallswerten), sonst die Item-ID
function L.MatchKey(e)
    if e.name and e.name ~= "" then return string.lower(e.name) end
    return e.itemID
end

-- Ordnet alle Verkäufe den Käufen zu (zuerst gekauft, zuerst verkauft) und
-- gibt die noch nicht verkauften Käufe pro Schlüssel zurück.
local function MatchAll(db)
    table.sort(db.ledger, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return a.id < b.id
    end)
    local queues = {}
    for _, e in ipairs(db.ledger) do
        local key = L.MatchKey(e)
        if e.kind == "BUY" then
            local q = queues[key]
            if not q then q = {}; queues[key] = q end
            q.name, q.itemID = e.name or q.name, e.itemID or q.itemID
            q[#q + 1] = { unit = e.amount / e.count, left = e.count, t = e.t }
            e.profit, e.matched, e.excluded = nil, nil, nil
            e.effAmount = e.amount
        else
            local q = queues[key]
            local need, cost, matched = e.count, 0, 0
            while need > 0 and q and q[1] do
                local take = math.min(need, q[1].left)
                cost = cost + take * q[1].unit
                q[1].left = q[1].left - take
                need = need - take
                matched = matched + take
                if q[1].left <= 0 then table.remove(q, 1) end
            end
            if matched > 0 then
                e.profit = e.amount * (matched / e.count) - cost
                e.matched = matched
            else
                e.profit, e.matched = nil, nil
            end
            -- Händlerverkäufe zählen nur als Flip: ohne zugeordneten Kauf gar nicht,
            -- bei Teilzuordnung nur der zugeordnete Anteil
            if e.kind == "USE" then
                -- selbst genutzt (angezogen): verlässt den Bestand, ist aber kein Verkauf
                e.profit, e.excluded, e.effAmount = nil, nil, 0
            elseif e.kind == "VENDOR" then
                e.excluded = matched == 0
                e.effAmount = e.amount * (matched / e.count)
            else
                e.excluded = nil
                e.effAmount = e.amount
            end
        end
    end
    L.lastQueues = queues
    return queues
end

function L.OpenQueues(db)
    return L.lastQueues or MatchAll(db)
end

-- Noch nicht verkaufte AH-Käufe (Stück) pro Schlüssel
function L.OpenStock(db)
    local open = {}
    for key, q in pairs(MatchAll(db)) do
        local n = 0
        for _, b in ipairs(q) do n = n + b.left end
        if n > 0 then open[key] = n end
    end
    return open
end

-- Selbst genutzt: nimmt Stück aus dem offenen Bestand, ohne Einnahme
function L.AddUse(db, itemID, name, count, src)
    return L.Add(db, { t = time(), kind = "USE", itemID = itemID, name = name or ("Item #" .. tostring(itemID)),
                       count = count, amount = 0, src = src or "manual" })
end

-- Angezogene Items, die noch als offener Bestand zählen, als selbst genutzt
-- verbuchen. Nur so viele Stück, wie nicht mehr in den Taschen liegen.
function L.CheckEquipped(db)
    if not GetInventoryItemLink then return {} end
    local open = L.OpenStock(db)
    if not next(open) then return {} end
    local bags, added = nil, {}
    for slot = 1, 19 do
        local link = GetInventoryItemLink("player", slot)
        local id = link and tonumber(string.match(link, "item:(%d+)"))
        if id then
            local name = string.match(link, "|h%[(.-)%]|h") or string.match(link, "%[(.-)%]")
            local key = L.MatchKey({ name = name, itemID = id })
            if (open[key] or 0) > 0 then
                if not bags then
                    bags = {}
                    for _, c in pairs(L.BagCounts()) do
                        local k = L.MatchKey({ name = c.name, itemID = c.id })
                        bags[k] = (bags[k] or 0) + c.count
                    end
                end
                if open[key] > (bags[key] or 0) then
                    added[#added + 1] = L.AddUse(db, id, name, 1, "equip")
                    open[key] = open[key] - 1
                end
            end
        end
    end
    if #added > 0 then MatchAll(db) end
    return added
end

function L.Compute(db, from, to)
    MatchAll(db)
    local st = { income = 0, expense = 0, realized = 0, cut = 0, buys = 0, sells = 0,
                 byDay = {}, byDayIn = {}, byDayOut = {}, byDayFlip = {} }
    for _, e in ipairs(db.ledger) do
        if not e.excluded and e.kind ~= "USE" and e.t >= from and e.t <= to then
            local day = L.DayKey(e.t)
            local amount = e.effAmount or e.amount
            local signed = (e.kind == "BUY") and -amount or amount
            st.byDay[day] = (st.byDay[day] or 0) + signed
            if e.kind == "BUY" then
                st.expense = st.expense + amount
                st.buys = st.buys + 1
                st.byDayOut[day] = (st.byDayOut[day] or 0) + amount
            else
                st.income = st.income + amount
                st.cut = st.cut + (e.cut or 0)
                st.sells = st.sells + 1
                st.byDayIn[day] = (st.byDayIn[day] or 0) + amount
                if e.profit then
                    st.realized = st.realized + e.profit
                    st.byDayFlip[day] = (st.byDayFlip[day] or 0) + e.profit
                end
            end
        end
    end
    st.net = st.income - st.expense
    return st
end

---------------------------------------------------------------------------
-- Preisverlauf: günstigster AH-Preis pro Item und Tag
---------------------------------------------------------------------------

function L.RecordDaily(db, key, price, t)
    local day = L.Day(t)
    local h = db.daily[key]
    if not h then
        h = {}
        db.daily[key] = h
    end
    local old = h[day]
    if not old or price < old then h[day] = price end
end

function L.PruneDaily(db, t)
    local oldest = L.Day(t) - L.PRICE_DAYS
    for key, h in pairs(db.daily) do
        local any = false
        for day in pairs(h) do
            if day < oldest then h[day] = nil else any = true end
        end
        if not any then db.daily[key] = nil end
    end
end

-- Preis an einem Tag oder dem nächsten früheren Tag (bis zu `tolerance` Tage)
function L.PriceOn(h, day, tolerance)
    for d = day, day - (tolerance or 0), -1 do
        if h[d] then return h[d], d end
    end
    return nil
end

-- Vergleich jetzt gegen vor `daysAgo` Tagen für alle Items mit Daten
function L.PriceChanges(db, daysAgo, minPrice, t)
    local today = L.Day(t)
    local out = {}
    for key, h in pairs(db.daily) do
        local now = L.PriceOn(h, today, 2)
        local before = L.PriceOn(h, today - daysAgo, 2)
        if now and before and before >= (minPrice or 0) then
            out[#out + 1] = {
                priceRow = true, key = key, itemID = tonumber(string.match(key, "^(%d+)")),
                price = now, before = before, change = (now - before) / before * 100,
            }
        end
    end
    return out
end

-- Reihe der Tagespreise für das Diagramm (nil = kein Scan an dem Tag)
function L.PriceSeries(db, key, days, t)
    local h = db.daily[key] or {}
    local today = L.Day(t)
    local values, stamps = {}, {}
    for i = days - 1, 0, -1 do
        values[#values + 1] = h[today - i] or false
        stamps[#stamps + 1] = (today - i) * 86400 + 43200
    end
    return values, stamps
end

---------------------------------------------------------------------------
-- Rhythmus: Preis und Angebot nach Uhrzeit und Wochentag
---------------------------------------------------------------------------
-- Für Handwerksmaterialien, Verbrauchsgüter und Reagenzien. Pro Item gibt es
-- 24 Stunden- und 7 Wochentags-Fächer mit gleitendem Mittel von Preis und
-- Angebotsmenge. Mehrere Scans innerhalb von 20 Minuten zählen nur einmal,
-- damit lange Sitzungen die Werte nicht verzerren.

L.WEEKDAYS_SHORT = { [0] = "So", "Mo", "Di", "Mi", "Do", "Fr", "Sa" }
local SEASON_CLASSES = { [0] = true, [5] = true, [7] = true } -- Verbrauch, Reagenz, Handwerk
local MIN_GAP = 20 * 60
local MIN_BUCKET = 2   -- so viele Messungen braucht ein Fach, um zu zählen

function L.IsSeasonal(itemID)
    if not C_Item.GetItemInfoInstant then return false end
    local ok, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, itemID)
    return ok and SEASON_CLASSES[classID] == true
end

-- d = an wie vielen verschiedenen Tagen das Fach gemessen wurde. Viele Scans in derselben
-- Stunde (Dauerscan) sind keine unabhängigen Messungen; ein Muster braucht mehrere Tage.
-- day = lokales Datum als Zahl (20261128). Ältere Daten speicherten den UTC-Tag (L.Day, ~20000):
-- dann wechselte der Tag um 1 Uhr nachts, und ein Scan um 0:30 zählte als eigener Tag.
-- Alte Werte werden beim nächsten Messen umgerechnet.
local function Blend(b, price, qty, day)
    if b.ld and b.ld < 1000000 then b.ld = tonumber(date("%Y%m%d", b.ld * 86400 + 43200)) end
    -- Messungen aus Versionen ohne Tageszählung: mindestens ein (früherer) Tag, sonst gingen sie
    -- beim nächsten Messen verloren und ein zweiter Tag zählte nur als erster
    if not b.d and (b.n or 0) > 0 then b.d = 1 end
    if day and b.ld ~= day then b.d, b.ld = (b.d or 0) + 1, day end
    b.n = (b.n or 0) + 1
    local a = math.max(1 / b.n, 0.15) -- erst Mittelwert, später gleitend
    b.p = b.p and (b.p + (price - b.p) * a) or price
    b.q = b.q and (b.q + (qty - b.q) * a) or qty
end

-- Mindestabstand zwischen zwei Aufzeichnungen, außer es hat eine neue Stunde begonnen:
-- sonst fiele z. B. ein Scan um 19:05 nach einem um 18:50 komplett unter den Tisch
local function TooSoon(last, t)
    if not last or t - last >= MIN_GAP then return false end
    return math.floor(last / 3600) == math.floor(t / 3600) and date("%H", last) == date("%H", t)
end
L.TooSoon = TooSoon

function L.RecordSeason(db, key, itemID, price, qty, t)
    if type(db.season) ~= "table" then db.season = {} end
    if not L.IsSeasonal(itemID) then return false end
    t = t or time()
    local s = db.season[key]
    if not s then
        s = { all = {}, h = {}, w = {} }
        db.season[key] = s
    end
    if TooSoon(s.last, t) then return false end
    s.last = t
    -- Ausreißer (Fehlpreis, einzelnes Lockangebot) auf das Dreifache/Drittel des Schnitts begrenzen
    if (s.all.n or 0) >= 3 and s.all.p and s.all.p > 0 then
        price = math.max(s.all.p / 3, math.min(s.all.p * 3, price))
    end
    local hour, wday = tonumber(date("%H", t)), tonumber(date("%w", t))
    s.h[hour] = s.h[hour] or {}
    s.w[wday] = s.w[wday] or {}
    local day = tonumber(date("%Y%m%d", t)) -- lokales Datum, passend zu Stunde und Wochentag
    Blend(s.all, price, qty, day)
    Blend(s.h[hour], price, qty, day)
    Blend(s.w[wday], price, qty, day)
    return true
end

local MIN_EFFECT = 5 -- Prozent; kleinere Unterschiede gelten als Zufall

-- Fach zählt: an mind. 2 verschiedenen Tagen gemessen und kein Ausreißer (mehr als das
-- Doppelte bzw. unter der Hälfte des Mittelpunkts: das ist Zufall im Angebot, kein Rhythmus)
local MIN_DAYS = 2
L.SEASON_MIN_DAYS = MIN_DAYS
local function Usable(b, base)
    if not b or (b.n or 0) < MIN_BUCKET or not b.p or (b.d or 1) < MIN_DAYS then return false end
    if not base or base <= 0 then return true end
    local r = b.p / base
    return r >= 0.5 and r <= 2
end
L.SeasonUsable = Usable

-- Mittelpunkt über alle ausreichend gefüllten Fächer (jedes Fach zählt gleich,
-- damit Zeiten, zu denen du oft scannst, den Schnitt nicht verschieben). Für den
-- Preis der Median, damit ein Ausreißer-Fach den Maßstab nicht verschiebt.
local function BucketBase(buckets, from, to)
    local ps, sq, n = {}, 0, 0
    for k = from, to do
        local b = buckets[k]
        if Usable(b) then
            ps[#ps + 1] = b.p
            sq, n = sq + (b.q or 0), n + 1
        end
    end
    if n == 0 then return nil end
    table.sort(ps)
    local med = n % 2 == 1 and ps[(n + 1) / 2] or (ps[n / 2] + ps[n / 2 + 1]) / 2
    return med, sq / n, n
end


-- Spanne der Abweichungen in Prozent (für "ist der Effekt echt?")
local function EffectRange(buckets, from, to, base)
    local lo, hi
    for k = from, to do
        local b = buckets[k]
        if Usable(b, base) then
            local dev = (b.p / base - 1) * 100
            lo = (not lo or dev < lo) and dev or lo
            hi = (not hi or dev > hi) and dev or hi
        end
    end
    return lo and (hi - lo) or 0
end

-- Erwarteter Preisfaktor zu einem Zeitpunkt (1 = wie im Schnitt), oder nil
function L.SeasonFactor(db, key, t)
    local s = db.season and db.season[key]
    if not s or (s.all.n or 0) < 6 then return nil end
    t = t or time()
    local f, used = 1, false
    local hBase, _, hN = BucketBase(s.h, 0, 23)
    local hb = s.h[tonumber(date("%H", t))]
    if hBase and hN >= 3 and Usable(hb, hBase)
        and EffectRange(s.h, 0, 23, hBase) >= MIN_EFFECT then
        f, used = f * hb.p / hBase, true
    end
    local wBase, _, wN = BucketBase(s.w, 0, 6)
    local wb = s.w[tonumber(date("%w", t))]
    if wBase and wN >= 3 and Usable(wb, wBase)
        and EffectRange(s.w, 0, 6, wBase) >= MIN_EFFECT then
        f, used = f * wb.p / wBase, true
    end
    if not used then return nil end
    if f < 0.5 then f = 0.5 elseif f > 1.5 then f = 1.5 end
    return f
end

-- Auswertung für ein Item: Abweichung je Fach, beste Kauf- und Verkaufszeit
function L.SeasonProfile(db, key, t)
    local s = db.season and db.season[key]
    if not s or not s.all.p then return nil end
    local hBaseP, hBaseQ = BucketBase(s.h, 0, 23)
    local wBaseP, wBaseQ = BucketBase(s.w, 0, 6)
    local p = { avgPrice = hBaseP or s.all.p, avgQty = hBaseQ or s.all.q or 0, samples = s.all.n or 0,
                hoursCovered = 0, daysCovered = 0 }
    local function scan(buckets, from, to, outP, outQ, outN, avgP, avgQ)
        avgP = avgP or s.all.p
        avgQ = math.max(avgQ or s.all.q or 0, 1)
        local lo, hi, loK, hiK, supK, supV, covered = nil, nil, nil, nil, nil, nil, 0
        for k = from, to do
            local b = buckets[k]
            if Usable(b, avgP) then
                covered = covered + 1
                local dev = (b.p / avgP - 1) * 100
                outP[#outP + 1] = dev
                outQ[#outQ + 1] = ((b.q or 0) / avgQ - 1) * 100
                outN[#outN + 1] = b
                if not lo or dev < lo then lo, loK = dev, k end
                if not hi or dev > hi then hi, hiK = dev, k end
                if not supV or (b.q or 0) > supV then supV, supK = b.q or 0, k end
            else
                outP[#outP + 1] = false
                outQ[#outQ + 1] = false
                outN[#outN + 1] = false
            end
        end
        return lo, hi, loK, hiK, supK, covered
    end
    p.hourDev, p.hourQty, p.hourBuckets = {}, {}, {}
    p.dayDev, p.dayQty, p.dayBuckets = {}, {}, {}
    local hLo, hHi, hLoK, hHiK, hSup, hCov = scan(s.h, 0, 23, p.hourDev, p.hourQty, p.hourBuckets, hBaseP, hBaseQ)
    local dLo, dHi, dLoK, dHiK, dSup, dCov = scan(s.w, 0, 6, p.dayDev, p.dayQty, p.dayBuckets, wBaseP, wBaseQ)
    p.hoursCovered, p.daysCovered = hCov, dCov
    -- Nur Effekte ab MIN_EFFECT Prozent Spanne gelten; sonst ist es Zufall
    local hourReal = hCov >= 2 and hLo and (hHi - hLo) >= MIN_EFFECT
    local dayReal = dCov >= 2 and dLo and (dHi - dLo) >= MIN_EFFECT
    p.hourEffect, p.dayEffect = hourReal and true or false, dayReal and true or false
    p.buyHour = hourReal and hLoK or nil
    p.sellHour = hourReal and hHiK or nil
    p.buyDay = dayReal and dLoK or nil
    p.sellDay = dayReal and dHiK or nil
    p.supplyHour = hourReal and hSup or nil
    p.supplyDay = dayReal and dSup or nil
    -- Bei wenigen Messzeiten stecken Uhrzeit und Wochentag in denselben Scans (z. B. nur
    -- "Fr 15 Uhr" und "Sa 0 Uhr"): dann nur eine Sicht nehmen, sonst zählt der Effekt doppelt
    if hourReal and dayReal and (hCov < 3 or dCov < 3) then
        if dCov > hCov then hourReal = false else dayReal = false end
        p.hourEffect, p.dayEffect = hourReal and true or false, dayReal and true or false
        if not hourReal then p.buyHour, p.sellHour, p.supplyHour = nil, nil, nil end
        if not dayReal then p.buyDay, p.sellDay, p.supplyDay = nil, nil, nil end
    end
    -- Ersparnis/Aufschlag: Stunden- und Tageseffekt zusammen (als Faktoren, nicht addiert)
    local buyF = (1 + (hourReal and hLo or 0) / 100) * (1 + (dayReal and dLo or 0) / 100)
    local sellF = (1 + (hourReal and hHi or 0) / 100) * (1 + (dayReal and dHi or 0) / 100)
    p.buyPct = (buyF - 1) * 100
    p.sellPct = (sellF - 1) * 100
    -- Unterschied: so viel teurer ist das Item zur teuren Zeit als zur günstigen
    p.spread = buyF > 0 and (sellF / buyF - 1) * 100 or 0
    local f = L.SeasonFactor(db, key, t)
    p.nowPct = f and (f - 1) * 100 or nil
    return p
end

local function TimeLabel(day, hour)
    local parts = {}
    if day then parts[#parts + 1] = L.WEEKDAYS_SHORT[day] end
    if hour then parts[#parts + 1] = string.format("%02d Uhr", hour) end
    return table.concat(parts, " ")
end
L.TimeLabel = TimeLabel

-- Zeilen für die Rhythmus-Ansicht (nur Items mit genug Daten)
function L.SeasonRows(db, t)
    local out = {}
    for key in pairs(db.season or {}) do
        local p = L.SeasonProfile(db, key, t)
        -- solide: genug Messungen und Fächer; vorläufig: erste Hinweise, werden mit
        -- jedem weiteren Scan genauer (für Snipes zählen nur solide Muster)
        local solid = p and (p.hoursCovered >= 3 or p.daysCovered >= 3) and p.samples >= 6
        local early = p and (p.hoursCovered >= 2 or p.daysCovered >= 2) and p.samples >= 3
        if p and (solid or early) and (p.hourEffect or p.dayEffect) then
            out[#out + 1] = {
                seasonRow = true, key = key, itemID = tonumber(string.match(key, "^(%d+)")),
                preliminary = not solid,
                profile = p, spread = p.spread, buyPct = p.buyPct, sellPct = p.sellPct,
                price = p.avgPrice,
                buyLabel = TimeLabel(p.buyDay, p.buyHour), sellLabel = TimeLabel(p.sellDay, p.sellHour),
            }
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Realm und Fraktion: getrennte Daten
---------------------------------------------------------------------------
-- Preise, Muster, Log, Kassenbuch usw. gelten nur für einen Realm und eine
-- Fraktion. Beim Laden werden die gewohnten Felder (db.history, db.log, ...)
-- auf den passenden Unterordner gelenkt; beim Ausloggen wieder gelöst, damit
-- nichts doppelt gespeichert wird.

L.REALM_FIELDS = { "history", "log", "ledger", "seenMail", "daily",
                   "velocity", "watch" }
-- Rhythmus und Scan-Abdeckung liegen in einer eigenen Datei (siehe unten)
L.RHYTHM_FIELDS = { "season", "coverage" }

-- "Realmname - Alliance"; nil, solange die Fraktion noch nicht bekannt ist
-- final: beim Login auf jeden Fall einen Schlüssel liefern, auch wenn Realm oder
-- Fraktion nicht abfragbar sind (sonst würde nichts gespeichert)
function L.RealmKey(final, db)
    local realm = GetRealmName and (GetRealmName() or "") or "Standard"
    if realm == "" and GetNormalizedRealmName then realm = GetNormalizedRealmName() or "" end
    local faction
    if UnitFactionGroup then
        faction = UnitFactionGroup("player")
        if faction == "" then faction = nil end
    else
        faction = "Alle"
    end
    if realm ~= "" and faction then return realm .. " - " .. faction end
    if not final then return nil end
    if realm == "" then realm = "Standard" end
    if faction then return realm .. " - " .. faction end
    -- Fraktion unbekannt: einen vorhandenen Ordner dieses Realms weiterbenutzen, sonst nur den Realm
    if db and type(db.realms) == "table" then
        local found, n = nil, 0
        for k in pairs(db.realms) do
            if k == realm then return k end
            if string.sub(k, 1, #realm + 3) == realm .. " - " then found, n = k, n + 1 end
        end
        if n == 1 then return found end
    end
    return realm
end

-- Ordner ohne Fraktion (von einem Login, bei dem die Fraktion fehlte) übernehmen,
-- sobald die Fraktion bekannt ist, statt einen leeren neuen anzulegen
function L.AdoptRealm(db, key)
    local realm = string.match(key or "", "^(.-) %- [^%-]+$")
    if not realm or type(db.realms) ~= "table" then return end
    if db.realms[realm] and not db.realms[key] then
        db.realms[key], db.realms[realm] = db.realms[realm], nil
        local store = L.RhythmStore(db)
        if type(store.realms) == "table" and store.realms[realm] and not store.realms[key] then
            store.realms[key], store.realms[realm] = store.realms[realm], nil
        end
    end
end

-- Daten aus der Zeit vor der Realm-Trennung beiseitelegen (einmalig)
function L.PrepareLegacy(db)
    if db.realmMigrated then return end
    if type(db.realms) == "table" and next(db.realms) then
        db.realmMigrated = true
        return
    end
    local legacy = {}
    local any = false
    for _, list in ipairs({ L.REALM_FIELDS, L.RHYTHM_FIELDS }) do
        for _, f in ipairs(list) do
            if type(db[f]) == "table" then legacy[f] = db[f]; any = true end
            db[f] = nil
        end
    end
    legacy.ledgerSeq = db.ledgerSeq
    db.ledgerSeq = nil
    if any then db.legacy = legacy end
    db.realmMigrated = true
end

function L.BindRealm(db, key)
    if type(db.realms) ~= "table" then db.realms = {} end
    local r = db.realms[key]
    if not r then
        r = {}
        db.realms[key] = r
        -- Alte gemeinsame Daten gehören zum ersten Realm, auf dem du spielst
        if type(db.legacy) == "table" then
            for _, f in ipairs(L.REALM_FIELDS) do r[f] = db.legacy[f] end
            for _, f in ipairs(L.RHYTHM_FIELDS) do r[f] = db.legacy[f] end -- zieht gleich in die Rhythmus-Datei
            r.ledgerSeq = db.legacy.ledgerSeq
            db.legacy = nil
        end
    end
    for _, f in ipairs(L.REALM_FIELDS) do
        if type(r[f]) ~= "table" then r[f] = {} end
        db[f] = r[f]
    end
    db.ledgerSeq = r.ledgerSeq
    db.realmKey, db.realmData = key, r
end

-- Vorläufig, bis Realm und Fraktion bekannt sind (wird nicht gespeichert)
function L.BindTemp(db)
    for _, f in ipairs(L.REALM_FIELDS) do db[f] = {} end
    db.ledgerSeq, db.realmKey, db.realmData = nil, nil, nil
end

function L.UnbindRealm(db)
    local r = db.realmData
    if r then r.ledgerSeq = db.ledgerSeq end
    for _, f in ipairs(L.REALM_FIELDS) do db[f] = nil end
    db.ledgerSeq, db.realmData = nil, nil
end

---------------------------------------------------------------------------
-- Rhythmus-Datei: eigenes Addon GoldFlip_Rhythmus mit eigener Datei
---------------------------------------------------------------------------
-- WoW speichert pro Addon eine Datei (WTF/Account/<Name>/SavedVariables/).
-- Rhythmus und Scan-Abdeckung liegen deshalb im Begleit-Addon GoldFlip_Rhythmus:
-- Geht eine Datei kaputt oder wird zu groß, bleibt die andere erhalten. Jedes
-- Item ist dort eine kurze Textzeile statt vieler Kommazahlen, das hält die
-- Datei klein. Fehlt das Begleit-Addon, landen die Daten ersatzweise in der
-- Hauptdatei und werden übernommen, sobald es da ist. Zusammengeführt wird
-- immer gewichtet nach Messungen, nie überschrieben.

local RHYTHM_ADDON = "GoldFlip_Rhythmus"
L.RHYTHM_ADDON = RHYTHM_ADDON
local rhythm = { store = nil, key = nil, file = false }

local function FmtNum(v)
    local str = string.format("%.1f", v or 0)
    return (string.gsub(str, "%.0$", ""))
end

local function EncBucket(b)
    if type(b) ~= "table" or not b.n or b.n <= 0 or not b.p then return "" end
    local out = string.format("%d,%d,%s", b.n, math.floor(b.p + 0.5), FmtNum(b.q))
    if b.d then out = out .. string.format(",%d,%d", b.d, b.ld or 0) end
    return out
end

local function DecBucket(str)
    local n, p, q, rest = string.match(str or "", "^(%d+),(%-?%d+),(%-?[%d%.]+)(.*)$")
    if not n then return nil end
    local b = { n = tonumber(n), p = tonumber(p), q = tonumber(q) }
    local d, ld = string.match(rest, "^,(%d+),(%d+)$")
    if d then b.d, b.ld = tonumber(d), tonumber(ld) end
    if ld == "0" then b.ld = nil end
    return b
end

function L.EncodeSeason(s)
    local h, w = {}, {}
    for k = 0, 23 do h[k + 1] = EncBucket(s.h and s.h[k]) end
    for k = 0, 6 do w[k + 1] = EncBucket(s.w and s.w[k]) end
    return string.format("1|%d|%s|%s|%s", s.last or 0, EncBucket(s.all), table.concat(h, ";"), table.concat(w, ";"))
end

local function SplitBuckets(str, out, first)
    local k = first
    for part in string.gmatch((str or "") .. ";", "([^;]*);") do
        out[k] = DecBucket(part)
        k = k + 1
    end
end

-- Auch alte Tabellen werden angenommen (Daten aus früheren Versionen)
function L.DecodeSeason(v)
    if type(v) == "table" then
        if type(v.all) ~= "table" then v.all = {} end
        if type(v.h) ~= "table" then v.h = {} end
        if type(v.w) ~= "table" then v.w = {} end
        return v
    end
    if type(v) ~= "string" then return nil end
    local ver, last, all, hs, ws = string.match(v, "^(%d+)|(%d+)|([^|]*)|([^|]*)|([^|]*)$")
    if not ver then return nil end
    local s = { all = DecBucket(all) or {}, h = {}, w = {} }
    last = tonumber(last)
    if last and last > 0 then s.last = last end
    SplitBuckets(hs, s.h, 0)
    SplitBuckets(ws, s.w, 0)
    s.h[24], s.w[7] = nil, nil
    return s
end

local function MergeBucket(a, b)
    if type(b) ~= "table" or not b.n or not b.p then return a end
    if type(a) ~= "table" or not a.n or not a.p then return { n = b.n, p = b.p, q = b.q, d = b.d, ld = b.ld } end
    local n = a.n + b.n
    local d = (a.d or b.d) and math.max(a.d or 0, b.d or 0) or nil
    local ld = (a.ld or b.ld) and math.max(a.ld or 0, b.ld or 0) or nil
    return { n = n, p = (a.p * a.n + b.p * b.n) / n, q = ((a.q or 0) * a.n + (b.q or 0) * b.n) / n, d = d, ld = ld }
end

-- b in a einrechnen (gewichtet nach Zahl der Messungen)
function L.MergeSeason(a, b)
    if not a then return b end
    if not b then return a end
    a.all = MergeBucket(a.all, b.all) or {}
    for k = 0, 23 do a.h[k] = MergeBucket(a.h[k], b.h[k]) end
    for k = 0, 6 do a.w[k] = MergeBucket(a.w[k], b.w[k]) end
    local last = math.max(a.last or 0, b.last or 0)
    a.last = last > 0 and last or nil
    return a
end

-- Abdeckung: 168 Zahlen (So 0 Uhr ... Sa 23 Uhr)
function L.EncodeCoverage(c)
    c = c or {}
    local out = {}
    for w = 0, 6 do
        for h = 0, 23 do out[#out + 1] = tostring((c[w] and c[w][h]) or 0) end
    end
    return string.format("1|%d|%s", c.last or 0, table.concat(out, ","))
end

function L.DecodeCoverage(v)
    if type(v) == "table" then return v end
    local c = {}
    if type(v) ~= "string" then return c end
    local last, cells = string.match(v, "^1|(%d+)|(.*)$")
    if not last then return c end
    last = tonumber(last)
    if last and last > 0 then c.last = last end
    local i = 0
    for num in string.gmatch(cells, "(%d+)") do
        local n = tonumber(num)
        if n and n > 0 and i < 168 then
            local w, h = math.floor(i / 24), i % 24
            c[w] = c[w] or {}
            c[w][h] = n
        end
        i = i + 1
    end
    return c
end

function L.MergeCoverage(a, b)
    a, b = a or {}, b or {}
    for w = 0, 6 do
        for h = 0, 23 do
            local n = b[w] and b[w][h]
            if n and n > 0 then
                a[w] = a[w] or {}
                a[w][h] = (a[w][h] or 0) + n
            end
        end
    end
    local last = math.max(a.last or 0, b.last or 0)
    a.last = last > 0 and last or nil
    return a
end

local function AddonLoaded(name)
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not f then return false end
    local ok, loaded = pcall(f, name)
    return ok and loaded and true or false
end

-- Ablage wählen: Datei des Begleit-Addons, sonst Ersatzfach in der Hauptdatei
function L.RhythmStore(db)
    if AddonLoaded(RHYTHM_ADDON) then
        if type(GoldFlipRhythmDB) ~= "table" then GoldFlipRhythmDB = {} end
        return GoldFlipRhythmDB, true
    end
    if type(db.rhythmFallback) ~= "table" then db.rhythmFallback = {} end
    return db.rhythmFallback, false
end

local function StoreRealm(store, key)
    if type(store.realms) ~= "table" then store.realms = {} end
    local r = store.realms[key]
    if type(r) ~= "table" then
        r = {}
        store.realms[key] = r
    end
    if type(r.season) ~= "table" then r.season = {} end
    return r
end

-- Rhythmus eines Realms (Tabelle key -> Item) in die Ablage einrechnen
local function MergeIntoStore(store, key, season, coverage)
    local r = StoreRealm(store, key)
    for item, v in pairs(season or {}) do
        local add = L.DecodeSeason(v)
        if add then
            local merged = L.MergeSeason(L.DecodeSeason(r.season[item]), add)
            r.season[item] = L.EncodeSeason(merged)
        end
    end
    if coverage then
        r.coverage = L.EncodeCoverage(L.MergeCoverage(L.DecodeCoverage(r.coverage), L.DecodeCoverage(coverage)))
    end
end

-- Alles, was noch an anderer Stelle liegt, in die Ablage holen (einmalig je Quelle)
function L.MigrateRhythm(db, store, isFile)
    local moved = 0
    if type(db.realms) == "table" then
        for key, r in pairs(db.realms) do
            if type(r.season) == "table" or type(r.coverage) == "table" then
                for _ in pairs(r.season or {}) do moved = moved + 1 end
                MergeIntoStore(store, key, r.season, r.coverage)
                r.season, r.coverage = nil, nil
            end
        end
    end
    if isFile and type(db.rhythmFallback) == "table" and type(db.rhythmFallback.realms) == "table" then
        for key, r in pairs(db.rhythmFallback.realms) do
            for _ in pairs(r.season or {}) do moved = moved + 1 end
            MergeIntoStore(store, key, r.season, r.coverage)
        end
        db.rhythmFallback = nil
    end
    return moved
end

function L.BindRhythm(db, store, key, isFile)
    local r = StoreRealm(store, key)
    local season = {}
    for item, v in pairs(r.season) do season[item] = L.DecodeSeason(v) end
    db.season = season
    db.coverage = L.DecodeCoverage(r.coverage)
    rhythm.store, rhythm.key, rhythm.file = store, key, isFile and true or false
    if not r.dayFix then
        L.RepairSeasonDays(season, db.coverage)
        r.dayFix = 1
    end
end

-- Einmalige Reparatur (1.29.6): Fächer, deren erste Messung aus einer Version ohne Tageszählung
-- stammte, zählten nach der zweiten Messung nur 1 Tag. Wurde die Stunde laut Abdeckung an
-- mehreren Wochentagen gescannt, waren es verschiedene Tage.
function L.RepairSeasonDays(season, coverage)
    local wk = {}
    for w = 0, 6 do
        for h = 0, 23 do
            if coverage and coverage[w] and (coverage[w][h] or 0) > 0 then wk[h] = (wk[h] or 0) + 1 end
        end
    end
    local fixed = 0
    for _, s in pairs(season or {}) do
        if type(s) == "table" and type(s.h) == "table" then
            for h, b in pairs(s.h) do
                if type(b) == "table" and (b.n or 0) >= 2 and (b.d or 1) <= 1 and (wk[h] or 0) >= 2 then
                    b.d = math.min(b.n, wk[h])
                    fixed = fixed + 1
                end
            end
        end
    end
    return fixed
end

-- Vorläufig, bis Realm und Fraktion bekannt sind (wird nicht gespeichert)
function L.BindRhythmTemp(db)
    db.season, db.coverage = {}, {}
    rhythm.store, rhythm.key = nil, nil
end

-- Laufende Daten zurück in die Ablage schreiben (beim Ausloggen und /reload)
function L.SaveRhythm(db)
    local store, key = rhythm.store, rhythm.key
    if not (store and key and type(db.season) == "table") then return false end
    local r = StoreRealm(store, key)
    local enc = {}
    for item, s in pairs(db.season) do
        if type(s) == "table" and s.all and s.all.n then enc[item] = L.EncodeSeason(s) end
    end
    r.season = enc
    r.coverage = L.EncodeCoverage(db.coverage)
    r.saved = time()
    return true
end

function L.UnbindRhythm(db)
    local saved = L.SaveRhythm(db)
    if saved and rhythm.file then db.rhythmFile = true end -- Merker: die eigene Datei wird benutzt
    db.season, db.coverage = nil, nil
    rhythm.store, rhythm.key = nil, nil
    return saved
end

function L.RhythmInfo()
    return rhythm.file, rhythm.key ~= nil
end

---------------------------------------------------------------------------
-- Verkaufsrate: wie viel verschwindet zwischen zwei vollständigen Scans
---------------------------------------------------------------------------
-- Geschätzt: Weniger Angebot als beim letzten Scan = verkauft (oder
-- zurückgezogen/abgelaufen). Neue Angebote verdecken Verkäufe, deshalb ist das
-- eher eine Untergrenze. Nur Scan-Abstände zwischen 10 Minuten und 3 Tagen.

-- Abverkauf: GoldFlip sieht keine Käufe anderer Spieler, nur wie viele Stück gelistet sind.
-- Was zwischen zwei Scans verschwindet, gilt als verkauft (abgelaufene oder zurückgezogene
-- Auktionen sehen leider genauso aus). Die Abnahmen werden über ein Messfenster von mind.
-- 3 Stunden gesammelt; aus den letzten Fenstern zählt der Median, damit ein einzelner
-- abgelaufener Stapel oder ein Aufkäufer die Schätzung nicht verzerrt.
local VEL_WINDOW = 3 * 3600      -- Länge eines Messfensters
local VEL_MAX_GAP = 2 * 86400    -- längere Scan-Pause: Fenster verwerfen
local VEL_KEEP = 9               -- so viele Fenster merken
L.VEL_MIN_WINDOWS = 2

local function closeWindow(e, t)
    local span = t - (e.ws or t)
    if span >= VEL_WINDOW then
        e.r = e.r or {}
        table.insert(e.r, (e.acc or 0) / span * 86400)
        while #e.r > VEL_KEEP do table.remove(e.r, 1) end
        e.span = (e.span or 0) + span
        e.ws, e.acc = t, 0
    end
end

function L.RecordVelocity(db, seen, complete, t)
    t = t or time()
    local v = db.velocity
    for key, qty in pairs(seen) do
        local e = v[key]
        if not e or e.rate then -- neu oder altes Format (überschätzte Werte): neu anfangen
            v[key] = { q = qty, t = t, ws = t, acc = 0 }
        else
            local dt = t - (e.t or t)
            if dt < 0 or dt > VEL_MAX_GAP then
                e.ws, e.acc = t, 0       -- Lücke: Fenster neu beginnen
            elseif dt >= 60 then
                e.acc = (e.acc or 0) + math.max(0, (e.q or 0) - qty)
            end
            if dt >= 60 or dt < 0 or dt > VEL_MAX_GAP then
                e.q, e.t = qty, t
                closeWindow(e, t)
            end
        end
    end
    -- Bei vollständigen Scans: nicht mehr gelistete Items sind ausverkauft
    if complete then
        for key, e in pairs(v) do
            if not seen[key] and not e.rate then
                local dt = t - (e.t or t)
                if dt >= 60 and dt <= VEL_MAX_GAP then
                    e.acc = (e.acc or 0) + (e.q or 0)
                    e.q, e.t = 0, t
                    closeWindow(e, t)
                elseif dt > 14 * 86400 then
                    v[key] = nil -- lange nicht gesehen: aufräumen
                end
            elseif e.rate and (t - (e.t or t)) > 14 * 86400 then
                v[key] = nil
            end
        end
    end
end

-- Stück pro Tag (Median der Messfenster) und Anzahl Fenster; nil, solange weniger als
-- zwei Fenster (also mind. 6 Stunden mit Scans) vorliegen
function L.Velocity(db, key)
    local e = db.velocity and db.velocity[key]
    if not e or type(e.r) ~= "table" or #e.r < L.VEL_MIN_WINDOWS then return nil end
    local sorted = {}
    for i, r in ipairs(e.r) do sorted[i] = r end
    table.sort(sorted)
    local n = #sorted
    local med = n % 2 == 1 and sorted[(n + 1) / 2] or (sorted[n / 2] + sorted[n / 2 + 1]) / 2
    return med, n
end

-- Dauer lesbar: "~3 Std.", "~2,5 Tage", "unter 1 Std."
function L.FormatDuration(days)
    if not days then return "?" end
    if days == math.huge then return "kaum Verkäufe" end
    local h = days * 24
    if h < 1 then return "unter 1 Std." end
    if h < 36 then return string.format("~%d Std.", math.floor(h + 0.5)) end
    return (string.format("~%.1f Tage", days):gsub("%.", ","))
end

---------------------------------------------------------------------------
-- Scan-Abdeckung: wann (Wochentag x Stunde) wurde schon gescannt
---------------------------------------------------------------------------

function L.RecordCoverage(db, t)
    t = t or time()
    local c = db.coverage
    if TooSoon(c.last, t) then return end
    c.last = t
    local w, h = tonumber(date("%w", t)), tonumber(date("%H", t))
    c[w] = c[w] or {}
    c[w][h] = (c[w][h] or 0) + 1
end

-- Gitter [0..6][0..23] mit Anzahl Scans, Zahl abgedeckter Stunden, größte Lücken
function L.Coverage(db)
    local c = db.coverage or {}
    local covered = 0
    local grid = {}
    local byPart = {}
    local parts = {
        { "nachts (0-6 Uhr)", 0, 5 }, { "morgens (6-12 Uhr)", 6, 11 },
        { "nachmittags (12-18 Uhr)", 12, 17 }, { "abends (18-24 Uhr)", 18, 23 },
    }
    for w = 0, 6 do
        grid[w] = {}
        for h = 0, 23 do
            local n = c[w] and c[w][h] or 0
            grid[w][h] = n
            if n > 0 then covered = covered + 1 end
        end
    end
    local gaps = {}
    for _, p in ipairs(parts) do
        local miss = 0
        for w = 0, 6 do for h = p[2], p[3] do if grid[w][h] == 0 then miss = miss + 1 end end end
        gaps[#gaps + 1] = { label = p[1], miss = miss, total = 7 * (p[3] - p[2] + 1) }
    end
    local weekend, weekendMiss = 0, 0
    for _, w in ipairs({ 0, 6 }) do
        for h = 0, 23 do weekend = weekend + 1; if grid[w][h] == 0 then weekendMiss = weekendMiss + 1 end end
    end
    gaps[#gaps + 1] = { label = "Wochenende", miss = weekendMiss, total = weekend }
    table.sort(gaps, function(a, b) return a.miss / a.total > b.miss / b.total end)
    return grid, covered, gaps
end

-- Fortschritt zum Rhythmus, bezogen auf deine Spielzeiten: Welche Uhrzeiten und Wochentage
-- haben schon Messungen an 2 verschiedenen Tagen (zählen), welche erst an einem (nochmal
-- scannen lohnt)? Spielzeiten = Uhrzeiten, zu denen du schon einmal gescannt hast; es werden
-- nie Zeiten vorgeschlagen, zu denen du nicht online warst.
-- Die Tage stammen aus den Rhythmus-Fächern der Items (b.d), das Maximum über alle Items.
function L.RhythmProgress(db)
    local hourD, dayD = {}, {}
    -- itemsReady: Items, die selbst 2 Uhrzeiten oder 2 Wochentage haben (nur die können ein
    -- Muster zeigen; zählt 13 Uhr bei Item A und 15 Uhr bei Item B, reicht das noch nicht)
    local itemsReady = 0
    for _, s in pairs(db.season or {}) do
        if type(s) == "table" then
            local nh, nw = 0, 0
            for h, b in pairs(s.h or {}) do
                if type(b) == "table" and b.n then
                    hourD[h] = math.max(hourD[h] or 0, b.d or 1)
                    if Usable(b) then nh = nh + 1 end
                end
            end
            for w, b in pairs(s.w or {}) do
                if type(b) == "table" and b.n then
                    dayD[w] = math.max(dayD[w] or 0, b.d or 1)
                    if Usable(b) then nw = nw + 1 end
                end
            end
            if nh >= 2 or nw >= 2 then itemsReady = itemsReady + 1 end
        end
    end
    local c = db.coverage or {}
    local hourScans, dayScans = {}, {}
    for w = 0, 6 do
        for h = 0, 23 do
            local n = c[w] and c[w][h] or 0
            if n > 0 then
                hourScans[h] = (hourScans[h] or 0) + n
                dayScans[w] = (dayScans[w] or 0) + n
            end
        end
    end
    -- "gespielt" (gelb markierbar) nur, was auch im Raster zu sehen ist; die Item-Fächer allein
    -- zählen nur, wenn es noch gar keine Abdeckung gibt (z. B. ältere Daten)
    local hasCover = next(hourScans) ~= nil
    local p = { hoursOk = {}, hoursOnce = {}, daysOk = {}, daysOnce = {}, playHours = {}, itemsReady = itemsReady }
    for h = 0, 23 do
        local played = (hourScans[h] or 0) > 0 or (not hasCover and (hourD[h] or 0) > 0)
        if played then p.playHours[#p.playHours + 1] = h end
        if (hourD[h] or 0) >= MIN_DAYS then
            p.hoursOk[#p.hoursOk + 1] = h
        elseif played then
            p.hoursOnce[#p.hoursOnce + 1] = h
        end
    end
    for _, w in ipairs({ 1, 2, 3, 4, 5, 6, 0 }) do -- Mo bis So
        if (dayD[w] or 0) >= MIN_DAYS then
            p.daysOk[#p.daysOk + 1] = w
        elseif (dayScans[w] or 0) > 0 or (not hasCover and (dayD[w] or 0) > 0) then
            p.daysOnce[#p.daysOnce + 1] = w
        end
    end
    -- Vorschlag: Uhrzeiten mit nur einem Tag; zuerst tagsüber (ab 7 Uhr) statt nachts, dann nah
    -- an deinem letzten Scan (da bist du typischerweise online), dann häufig gespielte
    local lastH = c.last and tonumber(date("%H", c.last))
    local function dist(h)
        if not lastH then return 0 end
        local d = math.abs(h - lastH)
        return math.min(d, 24 - d)
    end
    local sug = {}
    for _, h in ipairs(p.hoursOnce) do sug[#sug + 1] = h end
    table.sort(sug, function(a, b)
        local ya, yb = a < 7, b < 7
        if ya ~= yb then return yb end
        if dist(a) ~= dist(b) then return dist(a) < dist(b) end
        local na, nb = hourScans[a] or 0, hourScans[b] or 0
        if na ~= nb then return na > nb end
        return a < b
    end)
    p.suggest = {}
    for i = 1, math.min(3, #sug) do p.suggest[i] = sug[i] end
    table.sort(p.suggest)
    p.needHours = math.max(0, 2 - #p.hoursOk)
    p.hourOk, p.hourOnce = {}, {}
    for _, h in ipairs(p.hoursOk) do p.hourOk[h] = true end
    for _, h in ipairs(p.hoursOnce) do p.hourOnce[h] = true end
    p.dayOk, p.dayOnce = {}, {}
    for _, w in ipairs(p.daysOk) do p.dayOk[w] = true end
    for _, w in ipairs(p.daysOnce) do p.dayOnce[w] = true end
    return p
end

-- "15, 16 oder 17" / "Fr, Sa und So"
function L.JoinList(items, last)
    local n = #items
    if n == 0 then return "" end
    if n == 1 then return tostring(items[1]) end
    local head = {}
    for i = 1, n - 1 do head[i] = tostring(items[i]) end
    return table.concat(head, ", ") .. " " .. (last or "und") .. " " .. tostring(items[n])
end

---------------------------------------------------------------------------
-- Offener Bestand: gekauft, aber noch nicht verkauft (mit Einkaufspreis)
---------------------------------------------------------------------------

function L.OpenStockDetail(db)
    L.Compute(db, 0, 0) -- ordnet zu und liefert die Restmengen über OpenQueues
    local out, total = {}, 0
    for key, q in pairs(L.OpenQueues(db)) do
        local count, cost, first = 0, 0, nil
        for _, b in ipairs(q) do
            count = count + b.left
            cost = cost + b.left * b.unit
            first = first or b.t
        end
        if count > 0 then
            out[#out + 1] = { stockRow = true, matchKey = key, name = q.name, itemID = q.itemID,
                              count = count, cost = cost, unit = cost / count, since = first }
            total = total + cost
        end
    end
    return out, total
end

---------------------------------------------------------------------------
-- Rezepte (Berufsfenster) für Handwerks-Flips
---------------------------------------------------------------------------

-- Liest die bekannten Rezepte des gerade offenen Berufsfensters.
-- Gibt die Anzahl neu/aktualisiert erfasster Rezepte zurück.
-- who: Charaktername; ein Rezept merkt sich, welche Charaktere es können
-- Name des gerade offenen Berufs (je nach Client über verschiedene Funktionen)
local function ProfessionName(TS)
    if TS.GetBaseProfessionInfo then
        local ok, info = pcall(TS.GetBaseProfessionInfo)
        if ok and type(info) == "table" and info.professionName and info.professionName ~= "" then
            return info.professionName
        end
    end
    if TS.GetTradeSkillLine then
        local ok, name = pcall(TS.GetTradeSkillLine)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    if GetTradeSkillLine then
        local ok, name = pcall(GetTradeSkillLine)
        if ok and type(name) == "string" and name ~= "" and name ~= "UNKNOWN" then return name end
    end
    return nil
end

-- 0 = orange (sicherer Skillpunkt), 1 = gelb, 2 = grün, 3 = grau
local DIFF_NAMES = { optimal = 0, medium = 1, easy = 2, trivial = 3 }
local function Difficulty(info)
    local d = info.relativeDifficulty
    if type(d) == "number" then return d end
    d = info.difficulty or info.type
    if type(d) == "string" then return DIFF_NAMES[d] end
    return nil
end

function L.CaptureRecipes(db, who)
    if type(db.recipes) ~= "table" then db.recipes = {} end
    local TS = C_TradeSkillUI
    local n = 0
    if TS and TS.GetAllRecipeIDs and TS.GetRecipeSchematic then
        local prof = ProfessionName(TS)
        local ok, ids = pcall(TS.GetAllRecipeIDs)
        if ok and type(ids) == "table" then
            for _, recipeID in ipairs(ids) do
                local learned, diff = true, nil
                if TS.GetRecipeInfo then
                    local okI, info = pcall(TS.GetRecipeInfo, recipeID)
                    if okI and type(info) == "table" then
                        if info.learned == false then learned = false end
                        diff = Difficulty(info)
                    end
                end
                local okS, sch = pcall(TS.GetRecipeSchematic, recipeID, false)
                -- auch noch nicht gelernte Rezepte merken (Suche nach lohnenden Rezepten zum Lernen)
                if okS and type(sch) == "table" and sch.outputItemID and sch.outputItemID > 0 then
                    local reagents = {}
                    for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
                        local r = slot.reagents and slot.reagents[1]
                        if r and r.itemID and (slot.quantityRequired or 0) > 0 then
                            reagents[#reagents + 1] = { id = r.itemID, n = slot.quantityRequired }
                        end
                    end
                    if #reagents > 0 then
                        local prev = db.recipes[recipeID]
                        local chars = (prev and type(prev.chars) == "table") and prev.chars or {}
                        local diffs = (prev and type(prev.diff) == "table") and prev.diff or {}
                        local unl = (prev and type(prev.unlearned) == "table") and prev.unlearned or {}
                        if who then
                            if learned then
                                chars[who], unl[who] = true, nil
                                diffs[who] = diff
                            elseif not chars[who] then
                                unl[who] = true
                            end
                        end
                        db.recipes[recipeID] = {
                            name = sch.name, out = sch.outputItemID,
                            qty = ((sch.quantityMin or 1) + (sch.quantityMax or sch.quantityMin or 1)) / 2,
                            reagents = reagents, chars = chars, diff = diffs, unlearned = unl,
                            prof = prof or (prev and prev.prof),
                        }
                        if learned then n = n + 1 end
                    end
                end
            end
        end
    end
    return n
end
