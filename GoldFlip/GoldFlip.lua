-- GoldFlip 1.29 - Auktionshaus-Flips für WoW: Forever (Interface 16001)
-- Drei getrennte Listen (Tabs):
--   * Snipes:   Mindestpreis liegt deutlich unter dem Median früherer Scans
--   * Vendor:   Mindestpreis liegt unter dem Händler-Verkaufspreis
--   * Upgrades: Ausrüstung, bewertet nach den Stat-Prioritäten einer Spec
--               (Daten in Specs.lua), für deinen Charakter oder jede andere
--               Klasse/Spec, offensiv, ausgewogen oder defensiv gewichtet
-- Alles wird per Maus bedient. Die Listen werden beim Verstellen live neu
-- berechnet. Gekauft wird NICHT automatisch: Ein Klick auf eine Zeile sucht
-- das Item im normalen Auktionshaus-Fenster, dort kaufst du selbst.

local ADDON_NAME, ns = ...

local DEFAULTS = {
    minProfit       = 10000, -- Mindestgewinn Snipe in Kupfer (1g)
    minVendorProfit = 100,   -- Mindestgewinn Vendor-Flip pro Stück in Kupfer (1s)
    discount        = 0.30,  -- Snipe: mind. 30 % unter Median
    minSamples      = 3,     -- so viele frühere Scans braucht ein Item für Snipes
    maxHistory      = 10,    -- so viele Scans pro Item werden gespeichert
    ahCut           = 0.05,  -- Auktionshaus-Gebühr beim Verkauf (5 %)
    autoShow        = true,  -- Fenster beim Öffnen des AH zeigen
    upgradeFactor   = 2.0,   -- Upgrade: höchstens 2x Händlerpreis
    upgradeMaxPrice = 0,     -- Upgrade: absolute Preisgrenze in Kupfer (0 = aus)
    minUpgrade      = 3,     -- Upgrade: mind. 3 % besser als die getragene Ausrüstung
    levelRange      = 10,    -- Upgrade: Items bis zu 10 Stufen unter der Zielstufe
    alertProfit     = 50000, -- Sound + Chat-Hinweis ab diesem Gewinn (5g, 0 = aus)
    showMinimap     = true,  -- Button an der Minimap
    useSeason       = true,  -- Snipes mit Tageszeit-/Wochentags-Muster vergleichen
    depositPct      = 15,    -- Einstellgebühr in % vom Händlerpreis (pro 48-Std.-Auktion, geschätzt)
    minSales        = 0,     -- Snipes: mind. so viele verkaufte Stück pro Tag (0 = aus)
    budget          = 0,     -- Budget für offene Flips in Kupfer (0 = aus)
    undercutWarn    = true,  -- bei unterbotenen eigenen Auktionen warnen
    useAuctionator  = true,  -- Klick auf eine Zeile sucht über Auctionator, falls installiert
    useReplicate    = true,  -- Komplett-Scan (alle Auktionen auf einmal), wenn verfügbar
    loopPause       = 30,    -- Dauerscan: Sekunden Pause zwischen zwei Scans
    buildWeapons    = true,  -- Upgrades: nur Waffen/Nebenhand, die der Build der Spec vorsieht
    topDeals        = true,  -- Upgrades: starke Verbesserung fast zum Händlerpreis hervorheben
    topFirst        = true,  -- Upgrades: Top-Deals immer oben, egal wie sortiert ist
    apiExport       = true,  -- Schnittstelle: Export für den GoldFlip-API-Server beim Ausloggen/Reload
    guildShare      = true,  -- Gilde: eigene Scans anbieten und Scans der Gilde annehmen
    guildAuto       = true,  -- Gilde: neue Scans automatisch holen, wenn sie neuer sind als die eigenen
    guildNotify     = true,  -- Gilde: Hinweis im Chat bei geteilten und übernommenen Scans
}

local SCAN_TIMEOUT = 90 -- Sekunden, danach wird mit Teilergebnissen ausgewertet
local MAX_LEVEL = 60

local TABS = {
    { id = "SNIPE",   label = "Snipes",   color = "|cff66bbff", icon = "Interface\\Icons\\Ability_Hunter_SniperShot" },
    { id = "VENDOR",  label = "Vendor",   color = "|cff20ff20", icon = "Interface\\Icons\\INV_Misc_Coin_02" },
    { id = "CRAFT",   label = "Handwerk", color = "|cff5cdbd1", icon = "Interface\\Icons\\Trade_BlackSmithing" },
    { id = "UPGRADE", label = "Upgrades", color = "|cffff9933", icon = "Interface\\Icons\\INV_Chest_Plate06" },
    { id = "SELL",    label = "Verkaufen", color = "|cffc28fff", icon = "Interface\\Icons\\INV_Misc_Bag_10" },
    { id = "LOG",     label = "Log",      color = "|cfff5b52a", icon = "Interface\\Icons\\INV_Scroll_03" },
    { id = "FINANCE", label = "Finanzen", color = "|cff52dc7a", icon = "Interface\\Icons\\INV_Misc_Note_01" },
}

local LOG_MAX = 300 -- so viele Einträge behält der Log (die profitabelsten)

local db             -- GoldFlipDB
local ahOpen = false
local scan = { active = false, started = 0, token = 0, mode = "MARKET", alerted = {}, logged = {} }
local deals = { SNIPE = {}, VENDOR = {}, UPGRADE = {}, CRAFT = {}, SELL = {} }
-- Rohdaten des letzten Scans je Modus, damit Regler live neu filtern können
local lastScan = { MARKET = {}, UPGRADE = {} }
local upgradeScanMeta    -- Klasse/Stufe, für die der letzte Upgrade-Scan lief
local currentTab = "SNIPE"
local ui             -- Hauptfenster
local settingsUI     -- Einstellungs-Panel
local ahButton       -- Button am Auktionshaus-Fenster
local statsCache = {}
local VIEWS = {}  -- eigenständige Ansichten (Verkaufen, Handwerk), weiter unten gefüllt
local Market = {} -- Marktpreise und eigene Auktionen, weiter unten gefüllt
ns.Market = Market -- auch für Tests erreichbar
Market.medCache = setmetatable({}, { __mode = "k" }) -- Median je Preisreihe
Market.seasonCache = {}  -- Tageszeit-Faktor je Item und Stunde
Market.depositMiss = {}  -- Items ohne Rohstoff-Einstellgebühr (nicht jedes Mal neu fragen)
Market.countCache = {}   -- Tab-Zähler der Ansichten während eines Scans

---------------------------------------------------------------------------
-- Hilfsfunktionen
---------------------------------------------------------------------------

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd100GoldFlip:|r " .. tostring(msg))
end

local function Money(copper)
    copper = math.floor((copper or 0) + 0.5)
    local neg = copper < 0
    if neg then copper = -copper end
    local g = math.floor(copper / 10000)
    local s = math.floor(copper / 100) % 100
    local c = copper % 100
    local out
    if g > 0 then
        out = string.format("|cffffd700%dg|r |cffc7c7cf%ds|r |cffeda55f%dc|r", g, s, c)
    elseif s > 0 then
        out = string.format("|cffc7c7cf%ds|r |cffeda55f%dc|r", s, c)
    else
        out = string.format("|cffeda55f%dc|r", c)
    end
    return (neg and "-" or "") .. out
end

local function ItemKeyString(itemKey)
    return string.format("%d:%d:%d:%d",
        itemKey.itemID or 0, itemKey.itemLevel or 0,
        itemKey.itemSuffix or 0, itemKey.battlePetSpeciesID or 0)
end

-- Liefert name, link, quality, sellPrice, minLevel oder nil, wenn noch nicht im Cache
local function GetInfo(itemID)
    local name, link, quality, _, minLevel, _, _, _, _, _, sellPrice = C_Item.GetItemInfo(itemID)
    if not name then
        if C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(itemID)
        end
        return nil
    end
    return name, link, quality, sellPrice or 0, minLevel or 0
end

-- equipLoc, classID, subclassID ohne Server-Anfrage
local function GetInstant(itemID)
    if not C_Item.GetItemInfoInstant then return nil end
    local _, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
    return equipLoc, classID, subclassID
end

local function GetIcon(itemID)
    if C_Item.GetItemIconByID then
        return C_Item.GetItemIconByID(itemID)
    end
end

---------------------------------------------------------------------------
-- Vollständige Namen inkl. Zufallswerten ("Eisenhautschild der Beweglichkeit")
---------------------------------------------------------------------------

local keyNames = {}

local function ParseKey(key)
    local id, lvl, suf, pet = string.match(key or "", "^(%-?%d+):(%-?%d+):(%-?%d+):(%-?%d+)$")
    if not id then return nil end
    return { itemID = tonumber(id), itemLevel = tonumber(lvl), itemSuffix = tonumber(suf),
             battlePetSpeciesID = tonumber(pet) }
end

local function KeySuffix(key)
    return key and tonumber(string.match(key, "^%-?%d+:%-?%d+:(%-?%d+)")) or 0
end

-- Name zu einem AH-Item-Schlüssel mit Zufallswerten; nil, solange der Client
-- ihn noch lädt (dann kommt ITEM_KEY_ITEM_INFO_RECEIVED)
local function KeyName(key)
    local cached = keyNames[key] or (db and db.keyNames and db.keyNames[key])
    if cached then return cached end
    local ik = ParseKey(key)
    if not ik then return nil end
    local name
    if C_AuctionHouse and C_AuctionHouse.GetItemKeyInfo then
        local ok, info = pcall(C_AuctionHouse.GetItemKeyInfo, ik)
        if ok and type(info) == "table" and type(info.itemName) == "string" and info.itemName ~= "" then
            name = info.itemName
        end
    end
    if not name and ik.itemSuffix ~= 0 then
        -- Ersatzweg: Item-Link mit Zusatz; nur übernehmen, wenn der Name sich unterscheidet
        local ok, n = pcall(C_Item.GetItemInfo, string.format("item:%d::::::%d", ik.itemID, ik.itemSuffix))
        local base = GetInfo(ik.itemID)
        if ok and type(n) == "string" and base and n ~= base then name = n end
    end
    if name then
        keyNames[key] = name
        if db and db.keyNames then db.keyNames[key] = name end
    end
    return name
end

-- Anzeigename eines Eintrags. Zweiter Rückgabewert: false, wenn der
-- Zusatz ("der Eule") noch nicht bekannt ist.
local function DisplayName(d)
    if KeySuffix(d.key) ~= 0 then
        local n = KeyName(d.key)
        if n then return n, true end
        return (d.itemID and GetInfo(d.itemID)) or d.name, false
    end
    return (d.itemID and GetInfo(d.itemID)) or d.name, true
end

-- Tooltip für genau diese Variante (mit ihren Zufallswerten)
local function SetTooltipItem(d)
    local ik = ParseKey(d.key)
    -- echter Link bekannt (Komplett-Scan / Blizzard-Auktionsfenster): zeigt die echten Zufallswerte
    local real = ik and ik.itemSuffix ~= 0 and Market.SuffixLink and Market.SuffixLink(DisplayName(d))
    if real and pcall(GameTooltip.SetHyperlink, GameTooltip, real) then return end
    if ik and ik.itemSuffix ~= 0 and GameTooltip.SetItemKey then
        if pcall(GameTooltip.SetItemKey, GameTooltip, ik.itemID, ik.itemLevel, ik.itemSuffix) then return end
    end
    GameTooltip:SetItemByID(d.itemID)
end

local function IsIgnored(e)
    return db.ignore[e.itemID] or (e.key and db.ignore[e.key])
end

local function Median(list)
    local n = #list
    if n == 0 then return nil end
    local c = Market.medCache[list]
    if c and c.n == n and c.last == list[n] and c.first == list[1] then return c.med end
    local t = {}
    for i = 1, n do t[i] = list[i] end
    table.sort(t)
    local med
    if n % 2 == 1 then
        med = t[(n + 1) / 2]
    else
        med = (t[n / 2] + t[n / 2 + 1]) / 2
    end
    -- gemerkt, bis sich die Reihe ändert (beim Scan wird jede Reihe sonst mehrfach sortiert)
    Market.medCache[list] = { n = n, first = list[1], last = list[n], med = med }
    return med
end

local function TabLabel(id)
    for _, t in ipairs(TABS) do
        if t.id == id then return t.label end
    end
    return id
end

local function CountKeys(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

local function IndexOf(list, value)
    for i, v in ipairs(list) do
        if v == value then return i end
    end
end

---------------------------------------------------------------------------
-- Charakter, Klasse, Spec
---------------------------------------------------------------------------

local function PlayerClass()
    local _, classFile = UnitClass("player")
    return classFile
end

local function PlayerLevel()
    return UnitLevel("player") or MAX_LEVEL
end

local function FindSpec(classFile, specID)
    local cls = ns.CLASSES[classFile]
    if not cls then return nil end
    for i, s in ipairs(cls.specs) do
        if s.id == specID then return s, i end
    end
    return cls.specs[1], 1
end

-- Talentbaum mit den meisten Punkten ermitteln. Probiert die moderne und die
-- klassische API, jeweils geschützt, weil Forever eine Mischung aus beiden ist.
local Talent = {} -- Spec-Erkennung, nach außen nur über diese Tabelle
do
-- Was zuletzt erkannt wurde (für den Tooltip von "Mein Charakter")
local lastDetect = { points = nil, method = nil }

-- Neuere Clients (Classic Era ab 1.15.8, Forever) haben die Talent-Funktionen
-- in C_SpecializationInfo; die drei Talentbäume heißen dort Spezialisierung 1-3.
local SI = C_SpecializationInfo

local function ActiveTalentGroup()
    if SI and SI.GetActiveSpecGroup then
        local ok, g = pcall(SI.GetActiveSpecGroup, false, false)
        if ok and type(g) == "number" then return g end
    end
    if GetActiveTalentGroup then
        local ok, g = pcall(GetActiveTalentGroup, false, false)
        if ok and type(g) == "number" then return g end
    end
    return nil
end

-- specId, name, description, icon, role, primaryStat, pointsSpent, ...
-- In WoW: Forever ist die "Spezialisierung" die ganze Klasse (Name = Klassenname);
-- solche Werte sagen nichts über die Talentbäume und werden ignoriert.
local function IsClassWideSpec(name)
    local className = UnitClass("player")
    return type(name) == "string" and (name == "" or name == className)
end

local function ParseSpecInfo(ok, id, name, _, _, _, _, points)
    if ok and type(name) == "string" and type(points) == "number" and not IsClassWideSpec(name) then
        return points
    end
    return nil
end

-- Punkte eines Talentbaums. Das Rückgabeformat unterscheidet sich je nach
-- Client: klassisch (Name, Icon, Punkte, ...) oder neuer, mit Primär/Sekundär
-- (ID, Name, Beschreibung, Icon, Punkte, ...). Beides wird erkannt.
local function ParseTabInfo(ok, a, b, c, _, e)
    if not ok then return nil end
    if type(a) == "number" and type(b) == "string" and type(e) == "number" then return e end
    if type(a) == "string" and type(c) == "number" then return c end
    return nil
end

local function TabPoints(i, group)
    if SI and SI.GetSpecializationInfo then
        local p = ParseSpecInfo(pcall(SI.GetSpecializationInfo, i, false, false, nil, nil, group))
            or ParseSpecInfo(pcall(SI.GetSpecializationInfo, i))
        if p then return p end
    end
    if not GetTalentTabInfo then return nil end
    -- Verschiedene Aufrufvarianten, weil Clients zusätzliche Parameter unterschiedlich mögen
    return ParseTabInfo(pcall(GetTalentTabInfo, i, false, false, group))
        or ParseTabInfo(pcall(GetTalentTabInfo, i, nil, nil, group))
        or ParseTabInfo(pcall(GetTalentTabInfo, i))
end

-- Ersatzweg: Ränge aller Talente des Baums zusammenzählen
local function TabPointsByTalents(i, group)
    if SI and SI.GetTalentInfo then
        local sum, found = 0, false
        for j = 1, 60 do
            local ok, info = pcall(SI.GetTalentInfo, { specializationIndex = i, talentIndex = j, groupIndex = group })
            if not ok or type(info) ~= "table" or not info.name then break end
            found = true
            sum = sum + (info.rank or 0)
        end
        if found then return sum end
    end
    if not (GetNumTalents and GetTalentInfo) then return nil end
    local okN, n = pcall(GetNumTalents, i, false, false, group)
    if not okN or type(n) ~= "number" then return nil end
    local sum = 0
    for j = 1, n do
        local ok, _, _, _, _, rank = pcall(GetTalentInfo, i, j, false, false, group)
        if ok and type(rank) == "number" then sum = sum + rank end
    end
    return sum
end

-- WoW: Forever: Talente liegen im Traits-System. Ein Baum pro Klasse, die drei
-- Reiter sind Gruppen darin. Punkte pro Reiter liefert GetGroupCurrencyInfo;
-- Reiter ohne Punkte fehlen in der Antwort (= 0).
local function TraitsTabPoints()
    local CT, TR = C_ClassTalents, C_Traits
    if not (CT and CT.GetActiveConfigID and TR and TR.GetConfigInfo
            and TR.GetGroupDisplayInfoByTreeID and TR.GetGroupCurrencyInfo) then
        return nil
    end
    local ok, configID = pcall(CT.GetActiveConfigID)
    if not ok or type(configID) ~= "number" then return nil end
    local ok2, info = pcall(TR.GetConfigInfo, configID)
    if not ok2 or type(info) ~= "table" or type(info.treeIDs) ~= "table" or not info.treeIDs[1] then return nil end
    local ok3, groups = pcall(TR.GetGroupDisplayInfoByTreeID, info.treeIDs[1])
    if not ok3 or type(groups) ~= "table" or #groups == 0 then return nil end
    local sorted = {}
    for _, g in ipairs(groups) do
        if type(g) == "table" and g.groupID then sorted[#sorted + 1] = g end
    end
    if #sorted == 0 then return nil end
    table.sort(sorted, function(a, b) return (a.orderIndex or 0) < (b.orderIndex or 0) end)
    local ids = {}
    for i, g in ipairs(sorted) do ids[i] = g.groupID end
    local ok4, cur = pcall(TR.GetGroupCurrencyInfo, configID, ids)
    if not ok4 or type(cur) ~= "table" then return nil end
    local spent = {}
    for _, c in ipairs(cur) do
        local sum = 0
        for _, ci in ipairs(c.currencyInfos or {}) do sum = sum + (ci.spent or 0) end
        if c.traitNodeGroupID then spent[c.traitNodeGroupID] = sum end
    end
    local points, names = {}, {}
    for i, g in ipairs(sorted) do
        points[i] = spent[g.groupID] or 0
        names[i] = g.displayName
    end
    return points, names
end

-- Reiter-Reihenfolge des Clients auf unsere Baum-Nummern abbilden: per Name
-- ("Schutz"), sonst in der angezeigten Reihenfolge
local function MapTabsToTrees(points, names)
    local cls = ns.CLASSES[PlayerClass()]
    if not cls or not names then return points end
    local byTree, matched = {}, 0
    for i, name in ipairs(names) do
        local lname = type(name) == "string" and string.lower(name) or nil
        local tree
        if lname then
            for _, sp in ipairs(cls.specs) do
                local base = string.lower((string.gsub(sp.name, " %(.*%)", "")))
                if base == lname then tree = sp.tree; break end
            end
        end
        if tree and not byTree[tree] then
            byTree[tree] = points[i]
            matched = matched + 1
        end
    end
    -- Nur übernehmen, wenn jeder Reiter eindeutig einem Baum zugeordnet wurde
    if matched < #points then return points end
    for i = 1, #points do byTree[i] = byTree[i] or 0 end
    return byTree
end

local function DetectTree()
    local group = ActiveTalentGroup()
    local n = 3
    if GetNumTalentTabs then
        local okN, num = pcall(GetNumTalentTabs, false, false)
        if okN and type(num) == "number" and num > 0 then n = num end
    elseif SI and SI.GetNumSpecializationsForClassID then
        local _, _, classID = UnitClass("player")
        local okN, num = pcall(SI.GetNumSpecializationsForClassID, classID)
        if okN and type(num) == "number" and num > 0 then n = num end
    end
    local points, method = {}, nil
    local tp, tn = TraitsTabPoints()
    if tp then
        points = MapTabsToTrees(tp, tn)
        n = #points
        method = "Talentpunkte"
        lastDetect.names = tn
    end
    if not method then
        for i = 1, n do points[i] = TabPoints(i, group) end
        if points[1] then method = "Talentpunkte" end
    end
    if not method then
        for i = 1, n do points[i] = TabPointsByTalents(i, group) end
        if points[1] then method = "Talentränge" end
    end
    if method then
        local best, bestPoints = nil, 0
        for i = 1, n do
            if (points[i] or 0) > bestPoints then best, bestPoints = i, points[i] end
        end
        if best then
            lastDetect.points, lastDetect.method = points, method
            return best
        end
    end
    -- Talentfenster im Cataclysm-Stil: gewählter Primärbaum
    if GetPrimaryTalentTree then
        local ok, idx = pcall(GetPrimaryTalentTree, false, false, group)
        if ok and type(idx) == "number" and idx >= 1 and idx <= n then
            lastDetect.points, lastDetect.method = points, "Primärer Talentbaum"
            return idx
        end
    end
    -- Keine Punkte verteilt: Spec-Abfrage als letzte Möglichkeit (nicht, wenn die
    -- "Spezialisierung" nur die Klasse ist wie in Forever)
    local classWide = false
    if SI and SI.GetSpecializationInfo then
        local ok1, _, name1 = pcall(SI.GetSpecializationInfo, 1)
        classWide = ok1 and IsClassWideSpec(name1)
    end
    if SI and SI.GetSpecialization and not classWide then
        local ok, idx = pcall(SI.GetSpecialization, false, false, group)
        if ok and type(idx) == "number" and idx >= 1 and idx <= n then
            lastDetect.points, lastDetect.method = points, "Spezialisierung"
            return idx
        end
    end
    if GetSpecialization and not classWide then
        local ok, idx = pcall(GetSpecialization)
        if ok and type(idx) == "number" and idx >= 1 and idx <= n then
            lastDetect.points, lastDetect.method = points, "Spezialisierung"
            return idx
        end
    end
    lastDetect.points, lastDetect.method = points, nil
    return nil
end

-- Spec-ID aus den Talenten; nil, wenn nichts erkennbar ist.
-- keepSpec: aktuelle Wahl behalten, wenn sie im selben Baum liegt (Bär statt Katze)
local function DetectSpecID(classFile, keepSpec)
    local cls = ns.CLASSES[classFile]
    if not cls then return nil end
    local tree = DetectTree()
    if not tree then return nil end
    for _, s in ipairs(cls.specs) do
        if s.id == keepSpec and s.tree == tree then return s.id end
    end
    for _, s in ipairs(cls.specs) do
        if s.tree == tree then return s.id end -- erste Spec im Baum (z. B. Katze vor Bär)
    end
    return nil
end

-- Schreibt in den Chat, welche Talent-Funktionen der Client hat und was sie liefern
local function ShowRet(ok, ...)
    if not ok then return "Fehler: " .. tostring((...)) end
    local n = select("#", ...)
    if n == 0 then return "(nichts)" end
    local out = {}
    for i = 1, math.min(n, 9) do
        local v = select(i, ...)
        local t = type(v)
        if t == "string" then
            v = '"' .. (string.len(v) > 18 and (string.sub(v, 1, 18) .. "...") or v) .. '"'
        else
            v = tostring(v)
        end
        out[#out + 1] = v
    end
    return table.concat(out, ", ")
end

local function TalentDiagnose()
    Print("Talent-Diagnose (bitte an den Entwickler schicken):")
    local _, classFile = UnitClass("player")
    Print("  Klasse: " .. tostring(classFile) .. ", Stufe " .. tostring(UnitLevel("player")))
    local names = { "GetTalentTabInfo", "GetNumTalentTabs", "GetNumTalents", "GetTalentInfo",
                    "GetActiveTalentGroup", "GetPrimaryTalentTree", "GetSpecialization",
                    "GetSpecializationInfo", "C_SpecializationInfo", "C_ClassTalents", "C_Traits", "C_Talents" }
    local have = {}
    for _, n in ipairs(names) do
        have[#have + 1] = n .. "=" .. ((_G[n] ~= nil) and "ja" or "nein")
    end
    Print("  " .. table.concat(have, "  "))
    local group = ActiveTalentGroup()
    if GetActiveTalentGroup then
        Print("  GetActiveTalentGroup: " .. ShowRet(pcall(GetActiveTalentGroup, false, false)))
    end
    if GetNumTalentTabs then Print("  GetNumTalentTabs: " .. ShowRet(pcall(GetNumTalentTabs, false, false))) end
    if GetTalentTabInfo then
        for i = 1, 3 do
            Print(string.format("  TabInfo(%d): %s", i, ShowRet(pcall(GetTalentTabInfo, i))))
            Print(string.format("  TabInfo(%d,..,Gruppe): %s", i, ShowRet(pcall(GetTalentTabInfo, i, false, false, group))))
        end
    end
    if GetNumTalents then Print("  GetNumTalents(1): " .. ShowRet(pcall(GetNumTalents, 1, false, false, group))) end
    if GetTalentInfo then Print("  GetTalentInfo(1,1): " .. ShowRet(pcall(GetTalentInfo, 1, 1, false, false, group))) end
    if GetPrimaryTalentTree then Print("  GetPrimaryTalentTree: " .. ShowRet(pcall(GetPrimaryTalentTree, false, false, group))) end
    if GetSpecialization then Print("  GetSpecialization: " .. ShowRet(pcall(GetSpecialization))) end
    if SI then
        if SI.GetActiveSpecGroup then Print("  SI.GetActiveSpecGroup: " .. ShowRet(pcall(SI.GetActiveSpecGroup, false, false))) end
        if SI.GetSpecialization then Print("  SI.GetSpecialization: " .. ShowRet(pcall(SI.GetSpecialization, false, false, group))) end
        if SI.GetSpecializationInfo then
            for i = 1, 3 do
                Print(string.format("  SI.SpecInfo(%d): %s", i,
                    ShowRet(pcall(SI.GetSpecializationInfo, i, false, false, nil, nil, group))))
            end
        end
        if SI.GetTalentInfo then
            local ok, info = pcall(SI.GetTalentInfo, { specializationIndex = 1, talentIndex = 1, groupIndex = group })
            Print("  SI.GetTalentInfo(1,1): " .. (ok and type(info) == "table"
                and string.format("name=%s rank=%s/%s", tostring(info.name), tostring(info.rank), tostring(info.maxRank))
                or ShowRet(ok, info)))
        end
    end
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
        Print("  Traits configID: " .. ShowRet(ok, configID))
        if ok and type(configID) == "number" and C_Traits and C_Traits.GetConfigInfo then
            local ok2, info = pcall(C_Traits.GetConfigInfo, configID)
            if ok2 and type(info) == "table" then
                Print(string.format("  Traits config: typ=%s name=%s trees=%s", tostring(info.type),
                    tostring(info.name), table.concat(info.treeIDs or {}, ",")))
            else
                Print("  Traits config: " .. ShowRet(ok2, info))
            end
        end
        local tp, tn = TraitsTabPoints()
        if tp then
            local parts = {}
            for i, v in ipairs(tp) do parts[i] = tostring(tn and tn[i] or i) .. " " .. tostring(v) end
            Print("  Traits Punkte: " .. table.concat(parts, "  ·  "))
        else
            Print("  Traits Punkte: nicht lesbar")
        end
    end
    local tree = DetectTree()
    Print("  Ergebnis: Baum " .. tostring(tree) .. " über " .. tostring(lastDetect.method or "nichts"))
end

    Talent.DetectTree, Talent.DetectSpecID = DetectTree, DetectSpecID
    Talent.Diagnose, Talent.last = TalentDiagnose, lastDetect
end

local function IsOwnClass()
    return db.upgrade.class == PlayerClass()
end

local function TargetLevel()
    if IsOwnClass() then return PlayerLevel() end
    return db.upgrade.level
end

local function SetToPlayer()
    local cls = PlayerClass()
    if not ns.CLASSES[cls] then return end
    local keep = (db.upgrade.class == cls) and db.upgrade.spec or nil
    db.upgrade.class = cls
    db.upgrade.spec = Talent.DetectSpecID(cls, keep) or keep or ns.CLASSES[cls].specs[1].id
    db.upgrade.level = PlayerLevel()
    db.upgrade.manualSpec = false
end

-- Nach Umskillen oder Wechsel Primär/Sekundär: Spec nachziehen, außer du hast
-- sie selbst per Pfeil gewählt. Gibt true zurück, wenn sich etwas geändert hat.
local function AutoUpdateSpec()
    if not db or db.upgrade.manualSpec then return false end
    local cls = PlayerClass()
    if db.upgrade.class ~= cls then return false end
    local spec = Talent.DetectSpecID(cls, db.upgrade.spec)
    if spec and spec ~= db.upgrade.spec then
        db.upgrade.spec = spec
        return true
    end
    return false
end

local function ProfileOf(id)
    for _, p in ipairs(ns.PROFILES) do
        if p.id == id then return p end
    end
    return ns.PROFILES[2]
end

---------------------------------------------------------------------------
-- Item-Stats und Bewertung
---------------------------------------------------------------------------

local function ParseStats(raw)
    local out, unknown = {}, nil
    for key, value in pairs(raw) do
        local id = ns.WeaponSkillOf(key)
        for _, p in ipairs(id and {} or ns.STAT_PATTERNS) do
            if string.find(key, p[1], 1, true) then
                id = p[2]
                break
            end
        end
        if id and type(value) == "number" then
            out[id] = (out[id] or 0) + value
        else
            unknown = unknown or {}
            unknown[key] = value
        end
    end
    -- Manche Clients liefern "+1 % kritische Trefferchance" als Wertung (14 statt 1). Die Gewichte
    -- gelten pro Prozent: große Werte mit der Umrechnung auf Stufe 60 in Prozent zurückrechnen.
    for id, rate in pairs(ns.RATING_PER_PCT) do
        local v = out[id]
        if v and v >= rate * 0.5 then out[id] = v / rate end
    end
    return out, unknown
end

local function RawStats(link)
    if not link or not C_Item.GetItemStats then return nil end
    local ok, raw = pcall(C_Item.GetItemStats, link)
    if ok and type(raw) == "table" then return raw end
    return nil
end

-- Stats eines Items. Bei Zufallswerten ("... des Bären") wird erst ein Link mit
-- Suffix probiert; klappt das nicht, gelten die Grundwerte (approx = true).
local function ItemStats(itemID, suffix, ilvl, vname)
    local cacheKey = itemID .. ":" .. (suffix or 0)
    local c = statsCache[cacheKey]
    -- geschätzte Zufallswerte nach 15 s neu versuchen (Tooltip war evtl. noch nicht geladen)
    if c and not (c.approx and c.at and time() - c.at > 15) then return c.stats, c.approx, c.unknown end

    local name, link = GetInfo(itemID)
    if not name then return nil end
    local raw, approx, src = nil, false, nil
    if suffix and suffix ~= 0 then
        -- Zufallswerte: Tooltip zum ItemKey zeigt die echten Werte (der Link aus dem
        -- Browse-Ergebnis fehlt, ohne ihn liefert GetItemStats nur die Grundwerte)
        local plain = RawStats(link)
        local function differs(r)
            if not r then return false end
            if not plain then return next(r) ~= nil end
            for k, v in pairs(r) do if plain[k] ~= v then return true end end
            for k, v in pairs(plain) do if r[k] ~= v then return true end end
            return false
        end
        local function withTip(tipRaw)
            local out = {}
            for k, v in pairs(plain or {}) do out[k] = v end
            for k, v in pairs(tipRaw) do out[k] = v end
            return out
        end
        -- 1) echter Link aus einem Komplett-Scan oder dem Blizzard-Auktionsfenster (über den Namen)
        local real = vname and Market.SuffixLink(vname)
        local candidates = {}
        if real then candidates[#candidates + 1] = real end
        -- 2) selbst gebaute Links mit dem Suffix
        candidates[#candidates + 1] = string.format("item:%d::::::%d", itemID, suffix)
        candidates[#candidates + 1] = string.format("item:%d:0:0:0:0:0:%d", itemID, suffix)
        candidates[#candidates + 1] = string.format("|cffffffff|Hitem:%d:0:0:0:0:0:%d|h[%s]|h|r", itemID, suffix,
            vname or name)
        for _, l in ipairs(candidates) do
            local r = RawStats(l)
            if differs(r) then raw = r; src = (l == real) and "Link" or "Suffix-Link"; break end
            local tipRaw = ns.TooltipItemKeyStats(itemID, ilvl, suffix, l)
            if tipRaw and differs(withTip(tipRaw)) then
                raw = withTip(tipRaw); src = (l == real) and "Link (Tooltip)" or "Suffix-Link (Tooltip)"; break
            end
        end
        -- 3) Tooltip zum ItemKey
        if not raw then
            local tipRaw = ns.TooltipItemKeyStats(itemID, ilvl, suffix)
            if tipRaw and differs(withTip(tipRaw)) then raw = withTip(tipRaw); src = "Tooltip" end
        end
        -- 4) Notlösung: aus dem Namen schätzen
        if not raw then
            approx = true
            local _, _, quality = GetInfo(itemID)
            local est = ns.SuffixEstimate(vname, ilvl, quality, (GetInstant(itemID)))
            if est then raw = withTip(est); src = "Name (geschätzt)" end
        end
    end
    raw = raw or RawStats(link) or {}
    local stats, unknown = ParseStats(raw)
    ns.AddWeaponSpeed(stats, link)
    ns.AddProc(stats, link)
    statsCache[cacheKey] = { stats = stats, approx = approx, unknown = unknown, raw = raw, at = time(), src = src }
    return stats, approx, unknown
end

local function StatsOfLink(link)
    if not link then return nil end
    local c = statsCache[link]
    if not c then
        local raw = RawStats(link)
        if not raw or (next(raw) == nil and not GetInfo(tonumber(string.match(link, "item:(%d+)")) or 0)) then
            -- Itemdaten noch nicht geladen (z. B. direkt nach dem Einloggen): nicht merken,
            -- sonst zählt das getragene Teil dauerhaft als "ohne Werte"
            Market.eqMissing = true
            return {}
        end
        local stats, unknown = ParseStats(raw)
        ns.AddWeaponSpeed(stats, link)
        ns.AddProc(stats, link)
        -- Verzauberung zählt mit: sie geht beim Austauschen verloren
        local ench, text = ns.EnchantRaw(link)
        if ench then
            for k, v in pairs((ParseStats(ench))) do stats[k] = (stats[k] or 0) + v end
        end
        c = { stats = stats, unknown = unknown, enchant = text, enchantCounted = ench ~= nil }
        statsCache[link] = c
    end
    return c.stats
end

-- Effektive Gewichte für eine Spec und ein Profil
local function BuildWeights(spec, profile)
    -- eigene Gewichte je Spielweise (aus den Prioritätslisten des Guides): direkt übernehmen
    local own = spec.pw and spec.pw[profile.id]
    if own then
        local w = {}
        for k, v in pairs(own) do w[k] = v end
        return ns.FinishWeights(w, spec)
    end
    local w = {}
    for k, v in pairs(ns.BASE_DEFENSE) do w[k] = v end
    for k, v in pairs(spec.w) do w[k] = v end
    if spec.caster then
        -- allgemeiner Treffer/Krit zählt für Zauberwirker als Zauberwert
        w.hit = w.hit or w.shit
        w.crit = w.crit or w.scrit
    end
    local off, def = profile.offense, profile.defense
    if spec.tank then off, def = profile.tankOffense or 1, profile.tankDefense or 1 end
    for k, v in pairs(w) do
        if ns.DEFENSIVE_STATS[k] then
            w[k] = v * def
        else
            w[k] = v * off
        end
    end
    return ns.FinishWeights(w, spec)
end

local function Score(stats, w, equipLoc, parts, hand)
    if not stats then return 0 end
    local ranged = ns.RANGED_LOCS[equipLoc]
    local total = 0
    -- Waffenfertigkeit: von mehreren Waffenarten zählt nur die beste
    local wsScore, wsValue = 0, 0
    for id, value in pairs(stats) do
        local weight
        if string.sub(id, 1, 3) == "ws:" then
            local v = value * (w[id] or 0)
            if v > wsScore then wsScore, wsValue = v, value end
        elseif id == "dps" then
            weight = ranged and w.rdps or w.dps
        elseif id == "procdps" then
            weight = ns.ProcWeight(w)
        else
            weight = w[id]
        end
        if weight and weight ~= 0 then
            local v = value * weight
            total = total + v
            if parts then parts[#parts + 1] = { id = (id == "dps" and ranged) and "rdps" or id, value = value, score = v } end
        end
    end
    if wsScore > 0 then
        total = total + wsScore
        if parts then parts[#parts + 1] = { id = "wskill", value = wsValue, score = wsScore } end
    end
    -- Waffentempo: langsame Waffen bringen mehr pro Fähigkeit (nur Specs mit spec.swing)
    local sb = ns.SwingBonus(stats, w, equipLoc, hand)
    if sb ~= 0 then
        total = total + sb
        if parts then parts[#parts + 1] = { id = "speed", value = stats.speed, score = sb } end
    end
    return total
end

-- Darf die Klasse das Item auf dieser Stufe tragen?
local function CanUse(cls, level, equipLoc, classID, subclassID, spec, strict)
    local slots = ns.EQUIP_SLOTS[equipLoc]
    if not slots then return false end
    -- Waffen und Nebenhand nur, wenn der Build der Spec sie vorsieht
    if strict and ns.SpecAllows(spec, equipLoc, classID, subclassID) == false then return false end
    local A = ns.ARMOR_SUB
    local armorClass = (Enum.ItemClass and Enum.ItemClass.Armor) or 4
    local weaponClass = (Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    if classID == weaponClass then
        return IndexOf(cls.weapons, subclassID) ~= nil
    elseif classID == armorClass then
        if equipLoc == "INVTYPE_CLOAK" or subclassID == A.MISC then return true end
        if subclassID == A.SHIELD then return cls.shield == true end
        if subclassID == A.LIBRAM or subclassID == A.IDOL or subclassID == A.TOTEM then
            return cls.relic == subclassID
        end
        -- nur die beste Rüstungsart, die die Klasse auf dieser Stufe trägt
        local best = cls.armor[1][2]
        for _, a in ipairs(cls.armor) do
            if level >= a[1] then best = a[2] end
        end
        return subclassID == best
    end
    return false
end

-- Score der aktuell getragenen Ausrüstung im passenden Slot (nur eigener Char).
-- Gibt Wertung, Beschriftung und bei Ring/Schmuck die Liste beider Plätze zurück.
local SLOT_NAMES = { [11] = "Ring 1", [12] = "Ring 2", [13] = "Schmuck 1", [14] = "Schmuck 2" }
-- 5. Rückgabewert: ersetzte Items als { {link, Anteil}, ... } (für Obergrenzen wie Treffer)
local function EquippedScore(equipLoc, w, ctx, itemID, cand)
    local function slotScore(slot)
        local link = GetInventoryItemLink("player", slot)
        if not link then return 0, nil end
        local _, _, _, loc = C_Item.GetItemInfoInstant(link)
        return Score(StatsOfLink(link), w, loc, nil, slot == 17 and "oh" or nil), loc, link
    end
    local canDual, twoOK = ctx.canDual, ctx.twoOK ~= false
    local mh, mhLoc, mhLink = slotScore(16)
    local twoHanded = mhLoc == "INVTYPE_2HWEAPON"
    -- Build ohne Zweihand, aber Zweihand getragen: die neue Waffe ersetzt nur ihren Anteil
    local share = ctx.dualBuild and 0.5 or 0.6

    if equipLoc == "INVTYPE_2HWEAPON" then
        if twoHanded then return mh, "Haupt- + Nebenhand", nil, nil, { { mhLink, 1 } } end
        local oh, _, ohLink = slotScore(17)
        return mh + oh, "Haupt- + Nebenhand", nil, nil, { { mhLink, 1 }, { ohLink, 1 } }
    elseif equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONMAINHAND" then
        if twoHanded then
            if twoOK then return mh, "Haupthand", nil, nil, { { mhLink, 1 } } end
            return mh * share, "Anteil der Zweihandwaffe", nil, nil, { { mhLink, share } }
        end
        if equipLoc == "INVTYPE_WEAPONMAINHAND" or not canDual then
            return mh, "Haupthand", nil, nil, { { mhLink, 1 } }
        end
        local oh, _, ohLink = slotScore(17)
        -- Tempo je Hand (z. B. Haupthand langsam, Nebenhand schnell): die Waffe in beiden Händen
        -- werten und die Hand mit dem größeren Gewinn nehmen. 6. Rückgabewert "oh" = Nebenhand.
        if cand and ns.HandSpeedMatters(w) then
            local asMH, asOH = Score(cand, w, equipLoc), Score(cand, w, equipLoc, nil, "oh")
            if asOH - oh > asMH - mh then return oh, "Nebenhand", nil, nil, { { ohLink, 1 } }, "oh" end
            return mh, "Haupthand", nil, nil, { { mhLink, 1 } }
        end
        if oh < mh then return oh, "Nebenhand", nil, nil, { { ohLink, 1 } }, "oh" end
        return mh, "Haupthand", nil, nil, { { mhLink, 1 } }
    elseif equipLoc == "INVTYPE_WEAPONOFFHAND" or equipLoc == "INVTYPE_SHIELD"
        or equipLoc == "INVTYPE_HOLDABLE" then
        if twoHanded then
            if twoOK then return nil end -- würde die Zweihandwaffe ersetzen
            return mh * (1 - share), "Anteil der Zweihandwaffe", nil, nil, { { mhLink, 1 - share } }
        end
        local oh, _, ohLink = slotScore(17)
        return oh, "Nebenhand", nil, nil, { { ohLink, 1 } }
    end

    local slots = ns.EQUIP_SLOTS[equipLoc]
    if #slots == 1 then
        local sc, _, link = slotScore(slots[1])
        return sc, nil, nil, link ~= nil, { { link, 1 } }
    end
    -- Ringe und Schmuck: beide Plätze ansehen
    local alts, pick = {}, nil
    for _, slot in ipairs(slots) do
        local sc, _, link = slotScore(slot)
        local a = { slot = slot, label = SLOT_NAMES[slot] or ("Slot " .. slot), score = sc, link = link }
        if link then
            a.itemID = tonumber(string.match(link, "item:(%d+)"))
            a.name = string.match(link, "|h%[(.-)%]|h")
            -- Benutzen-/Treffer-Effekte stecken nicht in den Werten
            if C_Item.GetItemSpell then
                local ok, spell = pcall(C_Item.GetItemSpell, link)
                a.effect = ok and spell ~= nil
            end
        end
        alts[#alts + 1] = a
    end
    -- gleiches Item schon getragen: kann (meist einzigartig) nur dieses ersetzen
    for _, a in ipairs(alts) do
        if itemID and a.itemID == itemID then pick = a; pick.same = true end
    end
    if not pick then
        for _, a in ipairs(alts) do
            if not pick or a.score < pick.score then pick = a end
        end
    end
    pick.replace = true
    local label = pick.label .. (pick.name and (": " .. pick.name) or " (leer)")
    return pick.score, label, alts, pick.link ~= nil, { { pick.link, 1 } }
end

---------------------------------------------------------------------------
-- Datenbank
---------------------------------------------------------------------------

local function InitDB()
    local fresh = type(GoldFlipDB) ~= "table"
    if fresh then GoldFlipDB = {} end
    db = GoldFlipDB
    if type(db.settings) ~= "table" then db.settings = {} end
    for k, v in pairs(DEFAULTS) do
        if db.settings[k] == nil then db.settings[k] = v end
    end
    if type(db.ignore) ~= "table" then db.ignore = {} end
    -- Realm-/Fraktionsdaten: bisherige gemeinsame Daten einmalig übernehmen
    ns.L.PrepareLegacy(db)
    local realmKey = ns.L.RealmKey()
    if realmKey then
        ns.L.AdoptRealm(db, realmKey)
        ns.L.BindRealm(db, realmKey)
    else
        ns.L.BindTemp(db)
    end
    -- Rhythmus und Abdeckung: eigene Datei (Begleit-Addon), Altbestände übernehmen
    local store, isFile = ns.L.RhythmStore(db)
    local storeEmpty = not next(store.realms or {})
    local moved, oldMoved = ns.L.MigrateRhythm(db, store, isFile)
    local oldRhythm = oldMoved or 0
    if realmKey then oldRhythm = oldRhythm + (ns.L.BindRhythm(db, store, realmKey, isFile) or 0) else ns.L.BindRhythmTemp(db) end
    ns.L.Init(db)
    -- Hinweise erst nach dem Login in den Chat (dann ist er sicher bereit)
    local notes = {}
    if fresh and isFile and store.mainCreated then
        notes[#notes + 1] = "|cffff6060Achtung:|r Die Hauptdaten von GoldFlip (Preisverlauf, Log, Finanzen) konnten "
            .. "nicht geladen werden. WoW hat eine Sicherung angelegt: WTF\\Account\\<Account>\\SavedVariables\\"
            .. "GoldFlip.lua.bak. Kopiere sie jetzt, bevor du dich ausloggst, sonst wird sie überschrieben."
    end
    if isFile and db.rhythmFile and moved == 0 and storeEmpty then
        notes[#notes + 1] = "|cffff6060Achtung:|r Die Rhythmus-Daten konnten nicht geladen werden. Sicherung: "
            .. "WTF\\Account\\<Account>\\SavedVariables\\GoldFlip_Rhythmus.lua.bak (vor dem Ausloggen kopieren)."
    end
    if not isFile and not db.rhythmHintShown then
        db.rhythmHintShown = true
        notes[#notes + 1] = "Das Begleit-Addon GoldFlip_Rhythmus ist nicht aktiv. Rhythmus-Daten liegen vorerst in der "
            .. "Hauptdatei und ziehen automatisch um, sobald du den Ordner GoldFlip_Rhythmus nach Interface\\AddOns "
            .. "kopierst und aktivierst."
    end
    if moved > 0 then
        notes[#notes + 1] = string.format("Rhythmus-Daten von %d Items in die eigene Datei übernommen.", moved)
    end
    if oldRhythm > 0 then
        notes[#notes + 1] = string.format("Der Rhythmus rechnet jetzt genauer (Uhrzeiten werden am selben Tag "
            .. "verglichen) und sammelt neu. Die alten Daten von %d Items sind gesichert. Die Scan-Abdeckung "
            .. "bleibt erhalten.", oldRhythm)
    end
    db.created = db.created or time()
    if isFile then store.mainCreated = db.created end
    Market.notes = notes
    if type(db.keyNames) ~= "table" then db.keyNames = {} end
    if type(db.finance) ~= "table" then db.finance = {} end
    db.finance.view = db.finance.view or "OVERVIEW"
    db.finance.range = db.finance.range or 7
    if type(db.logFilter) ~= "table" then db.logFilter = {} end
    if type(db.catFilter) ~= "table" then db.catFilter = {} end
    if type(db.qualFilter) ~= "table" then db.qualFilter = {} end
    for _, k in ipairs({ "SNIPE", "VENDOR", "UPGRADE" }) do
        if type(db.qualFilter[k]) ~= "table" then db.qualFilter[k] = {} end
    end
    for _, k in ipairs({ "SNIPE", "VENDOR" }) do
        if type(db.catFilter[k]) ~= "table" then db.catFilter[k] = {} end
    end
    db.logFilter.kind = db.logFilter.kind or "ALL"
    db.logFilter.period = db.logFilter.period or "ALL"
    if type(db.upgrade) ~= "table" then db.upgrade = {} end
    local u = db.upgrade
    if not ns.CLASSES[u.class or ""] then
        u.class = nil
        SetToPlayer()
    end
    if not u.class then u.class = "WARRIOR" end
    local _, idx = FindSpec(u.class, u.spec)
    u.spec = ns.CLASSES[u.class].specs[idx].id
    if not u.profile then u.profile = "BAL" end
    if type(u.level) ~= "number" then u.level = PlayerLevel() end
end

local function AddSample(key, price)
    local h = db.history[key]
    if not h then
        h = {}
        db.history[key] = h
    end
    h[#h + 1] = price
    while #h > db.settings.maxHistory do
        table.remove(h, 1)
    end
end

---------------------------------------------------------------------------
-- Auswertung
---------------------------------------------------------------------------

local RefreshUI -- forward

local alertsEnabled = false -- nur bei Scan-Auswertung, nicht beim Regler-Ziehen

local function Alert(deal)
    if not alertsEnabled then return end
    if not Market.CatAllowed(deal.kind, deal.itemID) then return end
    local s = db.settings
    if s.alertProfit <= 0 or not deal.profit or deal.profit < s.alertProfit then return end
    local id = deal.kind .. deal.key
    if scan.alerted[id] then return end -- pro Scan nur einmal melden
    local name = DisplayName(deal)
    if not name then return end -- kommt beim Nachladen nochmal
    scan.alerted[id] = true
    Print(string.format("|cffff4040Großer Deal!|r %s (%s): %s Gewinn",
        name, TabLabel(deal.kind), Money(deal.profit)))
    if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
        pcall(PlaySound, SOUNDKIT.RAID_WARNING)
    end
end

-- Log: pro Item und Art der beste Fund, dazu wann und wie oft er auftauchte
local function LogDeal(deal)
    local id = deal.kind .. "|" .. deal.key
    local now = time()
    local e = db.log[id]
    if not e then
        e = { kind = deal.kind, itemID = deal.itemID, key = deal.key, logId = id, first = now, seen = 0 }
        db.log[id] = e
    end
    if not scan.logged[id] then -- pro Scan nur einmal zählen
        scan.logged[id] = true
        e.seen = e.seen + 1
    end
    e.last = now
    if not e.profit or deal.profit > e.profit then
        e.profit, e.price, e.target, e.qty, e.time = deal.profit, deal.price, deal.target, deal.qty, now
    end
    local name, complete = DisplayName(deal)
    if name and (complete or not e.name) then e.name = name end
end

local function PruneLog()
    local list = {}
    for id, e in pairs(db.log) do list[#list + 1] = { id = id, profit = e.profit or 0, time = e.time or 0 } end
    if #list <= LOG_MAX then return end
    table.sort(list, function(a, b)
        if a.profit ~= b.profit then return a.profit < b.profit end
        return a.time < b.time
    end)
    for i = 1, #list - LOG_MAX do db.log[list[i].id] = nil end
end

local function AddDeal(deal)
    local list = deals[deal.kind]
    list[#list + 1] = deal
    Alert(deal)
    if alertsEnabled and (deal.kind == "SNIPE" or deal.kind == "VENDOR") then
        LogDeal(deal)
    end
end

local function SortDeals()
    table.sort(deals.SNIPE, function(a, b) return a.profit > b.profit end)
    table.sort(deals.VENDOR, function(a, b) return a.profit > b.profit end)
    table.sort(deals.UPGRADE, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank end
        return a.price < b.price
    end)
end

-- Upgrade-Bewertung eines Eintrags. Gibt false zurück, wenn Itemdaten fehlen.
local function EvaluateUpgrade(e, ctx)
    local name, _, _, sellPrice, minLevel = GetInfo(e.itemID)
    if not name then return false end
    local s = db.settings
    local equipLoc, classID, subclassID = GetInstant(e.itemID)
    if not equipLoc or not CanUse(ctx.cls, ctx.level, equipLoc, classID, subclassID, ctx.spec, ctx.strict) then
        return true
    end
    if minLevel > ctx.level then return true end

    -- Preis nahe am Händlerwert
    if sellPrice <= 0 then return true end
    local ratio = e.price / sellPrice
    if ratio > s.upgradeFactor then return true end
    if s.upgradeMaxPrice > 0 and e.price > s.upgradeMaxPrice then return true end

    local stats, approx = ItemStats(e.itemID, e.suffix, e.ilvl, (e.suffix or 0) ~= 0 and DisplayName(e) or nil)
    if not stats then return false end
    local parts = {}
    local score = Score(stats, ctx.w, equipLoc, parts)
    -- Einhandwaffe bei Beidhändigkeit: zählt das Tempo je Hand, auch als Nebenhand werten
    local ohParts, ohScore = nil, nil
    if equipLoc == "INVTYPE_WEAPON" and ctx.canDual and ns.HandSpeedMatters(ctx.w) then
        ohParts = {}
        ohScore = Score(stats, ctx.w, equipLoc, ohParts, "oh")
        if not ctx.own and ohScore > score then score, parts = ohScore, ohParts end
    end
    if score <= 0 and not (ohScore and ohScore > 0) then return true end

    local deal = {
        kind = "UPGRADE", itemID = e.itemID, key = e.key, ilvl = e.ilvl, qty = e.qty,
        suffix = e.suffix, price = e.price, target = sellPrice, ratio = ratio, extra = e.price - sellPrice,
        score = score, parts = parts, approx = approx, equipLoc = equipLoc,
        weapon = classID == ((Enum.ItemClass and Enum.ItemClass.Weapon) or 2) or equipLoc == "INVTYPE_SHIELD"
            or equipLoc == "INVTYPE_HOLDABLE",
    }
    deal.effectNew = ns.ItemEffect((select(2, GetInfo(e.itemID))))
    if ctx.own then
        Market.eqMissing = false
        local eqScore, slotLabel, alts, occupied, repl, hand = EquippedScore(equipLoc, ctx.w, ctx, e.itemID,
            ohScore and stats or nil)
        if Market.eqMissing then ctx.eqMissing = true; return false end -- später nochmal
        if not eqScore then return true end
        if hand == "oh" and ohScore then
            score, parts = ohScore, ohParts
            deal.score, deal.parts = score, parts
        end
        if score <= 0 then return true end
        for _, r in ipairs(repl or {}) do
            -- Proc/Benutzen-Effekt des getragenen Items steckt nicht in der Wertung: unsicher, kein Top-Deal
            local fx = r[1] and ns.ItemEffect(r[1])
            -- Schadens-Procs sind geschätzt eingerechnet (stats.procdps); andere Effekte bleiben unsicher
            if fx then
                deal.effectLost = fx
                if ns.EffectProcDps(fx) then deal.effectLostValued = true else deal.unsure = true end
            end
            local c = r[1] and statsCache[r[1]]
            if c and c.enchant then
                deal.lostEnchant = deal.lostEnchant or {}
                table.insert(deal.lostEnchant, { text = c.enchant, counted = c.enchantCounted })
            end
        end
        -- Obergrenzen mit deinen aktuellen Werten: was über das Ziel hinausgeht, zählt kaum
        if ctx.capCur and repl then
            local tiers = ctx.tiers or ns.Tiers(ctx.spec)
            for k, cur in pairs(ctx.capCur) do
                local list, wk = tiers[k], ctx.w[k] or 0
                local candV = stats[k] or 0
                local replV = 0
                for _, r in ipairs(repl) do
                    local rs = r[1] and StatsOfLink(r[1])
                    replV = replV + (rs and rs[k] or 0) * r[2]
                end
                if list and wk > 0 and (candV > 0 or replV > 0) then
                    -- linear gerechneten Anteil durch den Stufenwert ersetzen
                    local base = cur - replV
                    score = score - candV * wk + ns.TierValue(list, ctx.w, base, candV)
                    eqScore = eqScore - replV * wk + ns.TierValue(list, ctx.w, base, replV)
                    deal.capNotes = deal.capNotes or {}
                    deal.capTarget = ctx.fight and ctx.fight.long
                    table.insert(deal.capNotes, { stat = k, cur = cur, cap = list[1][1], cand = candV,
                        useful = math.max(0, math.min(candV, list[1][1] - base)), after = #list > 1 })
                end
            end
            deal.score = score
            if score <= 0 then return true end
        end
        local gain = score - eqScore
        if gain <= 0 then return true end
        if alts then
            -- unsicher, wenn das ersetzte Item einen Effekt hat, der nicht in der Wertung steckt
            local better = 0
            for _, a in ipairs(alts) do
                if a.replace and a.effect then deal.unsure = true end
                if score > a.score then better = better + 1 end
            end
            deal.alts = alts
            deal.beatsAll = better == #alts
        end
        local pct = eqScore > 0 and (gain / eqScore * 100) or nil
        if pct and pct < s.minUpgrade then return true end
        deal.equipped = eqScore
        deal.gain = gain
        deal.pct = pct          -- nil = Slot ist leer oder getragenes Item ohne Werte
        -- wie viel besser wird der ganze Charakter? (realistischer als nur das eine Teil)
        if ctx.total == nil then
            Market.eqMissing = false
            local total = 0
            for slot = 1, 18 do
                if slot ~= 4 then
                    local link = GetInventoryItemLink("player", slot)
                    if link then
                        local _, _, _, loc = C_Item.GetItemInfoInstant(link)
                        total = total + Score(StatsOfLink(link), ctx.w, loc, nil, slot == 17 and "oh" or nil)
                    end
                end
            end
            ctx.total = total
            if Market.eqMissing then ctx.eqMissing = true; ctx.total = 0 end
        end
        deal.charPct = ctx.total > 0 and (gain / ctx.total * 100) or nil
        -- Top-Deal: deutliche Verbesserung (Platz und ganzer Charakter) und kaum teurer als beim Händler
        if s.topDeals ~= false and ratio <= ns.TOP_DEAL.ratio and not deal.unsure then
            local strong = (pct and pct >= ns.TOP_DEAL.pct) or (not pct and not deal.noStats)
            local matters = not deal.charPct or deal.charPct >= ns.TOP_DEAL.char
            deal.topCand = strong and matters or nil
        end
        deal.noStats = pct == nil and occupied == true
        deal.slotLabel = slotLabel
        deal.rank = pct or (deal.noStats and 1e8 or 1e9)
    else
        deal.rank = score
    end
    AddDeal(deal)
    return true
end

local function UpgradeContext()
    local u = db.upgrade
    local cls = ns.CLASSES[u.class]
    local spec = FindSpec(u.class, u.spec)
    local own = IsOwnClass()
    local canDual = cls.dual == true
    if own and CanDualWield then
        local ok, v = pcall(CanDualWield)
        if ok and v ~= nil then canDual = v and true or false end
    end
    local strict = db.settings.buildWeapons ~= false and ns.Gear(spec) ~= nil
    local dualBuild = ns.GearOffhand(spec, "dual")
    if strict and not dualBuild then canDual = false end
    local w = BuildWeights(spec, ProfileOf(u.profile))
    -- Leveln oder Endgame, erkannt an den Gegnern deiner letzten Kämpfe: bestimmt, bis wohin Treffer
    -- und Verteidigung voll zählen
    local fight = Market.FightProfile(TargetLevel(), own)
    local tiers = ns.TiersFor(spec, fight.caps)
    -- Obergrenzen (z. B. Verteidigung 440, Treffer 8 %): aktuelle Werte deines Charakters
    local capCur
    local c = own and ns.Tiers(spec)
    if c then
        if c.def and w.def and UnitDefense then
            local ok, base, mod = pcall(UnitDefense, "player")
            if ok and type(base) == "number" then
                capCur = capCur or {}
                capCur.def = base + (tonumber(mod) or 0)
            end
        end
        if c.hit and w.hit and GetHitModifier then
            local ok, hit = pcall(GetHitModifier)
            if ok and type(hit) == "number" and hit >= 0 and hit < 40 then
                capCur = capCur or {}
                capCur.hit = hit
            end
        end
        -- Zaubertreffer (Caster): allgemeiner Treffer zählt mit. GetSpellHitModifier gilt nur, wenn
        -- der Wert plausibel ist und nicht unter dem Nahkampf-Treffer liegt (sonst API-Fehler).
        if c.shit and w.shit then
            local cur = capCur and capCur.hit
            if GetSpellHitModifier then
                local ok, v = pcall(GetSpellHitModifier)
                if ok and type(v) == "number" and v >= 0 and v < 40 and v >= (cur or 0) then cur = v end
            end
            if cur then
                capCur = capCur or {}
                capCur.shit = cur
                if spec.caster then capCur.hit = cur end
            end
        end
    end
    -- Angriffskraft für den Tempo-Zuschlag: eigene Werte, sonst grob nach Stufe geschätzt
    do
        local est = TargetLevel() * 18
        local function ap(fn)
            if not own or not fn then return est end
            local ok, base, pos, neg = pcall(fn, "player")
            if not ok or type(base) ~= "number" then return est end
            local v = base + (tonumber(pos) or 0) + (tonumber(neg) or 0)
            return v > 0 and v or est
        end
        ns.swingAP.melee, ns.swingAP.ranged = ap(UnitAttackPower), ap(UnitRangedAttackPower)
    end
    return {
        cls = cls, spec = spec, own = own, canDual = canDual, strict = strict, dualBuild = dualBuild,
        twoOK = not strict or ns.GearTwoHand(spec), capCur = capCur,
        level = TargetLevel(), w = w, tiers = tiers, fight = fight,
    }
end

-- Passt der letzte Upgrade-Scan zur aktuellen Auswahl (Klasse/Stufe)?
local function UpgradeScanMatches()
    local m = upgradeScanMeta
    return m and m.class == db.upgrade.class and m.level == TargetLevel()
end

-- Bewertet die Rohdaten eines Modus mit den aktuellen Einstellungen neu.
-- Gibt zurück, wie viele Items noch auf Itemdaten warten.
-- Einstellgebühr pro Auktion (48 Std.). Für Massenware fragt GoldFlip das AH
-- direkt; sonst Schätzung über den Händlerpreis (Prozentsatz einstellbar).
local depositCache = {}
local function Deposit(itemID, sellPrice)
    local c = depositCache[itemID]
    if c then return c end
    local dep
    if C_AuctionHouse and C_AuctionHouse.CalculateCommodityDeposit and not Market.depositMiss[itemID] then
        local ok, v = pcall(C_AuctionHouse.CalculateCommodityDeposit, itemID, 3, 1)
        if ok and type(v) == "number" and v >= 0 then dep = v else Market.depositMiss[itemID] = true end
    end
    if not dep then
        dep = math.floor((sellPrice or 0) * (db.settings.depositPct or 0) / 100 + 0.5)
    else
        depositCache[itemID] = dep
    end
    return dep
end

-- Wie lange dauert es, das aktuelle Angebot abzuverkaufen? (Tage, geschätzt)
-- Stück pro Tag lesbar ("12", "0,4")
local function RateText(rate)
    if rate >= 10 then return tostring(math.floor(rate + 0.5)) end
    return (string.format("%.1f", rate):gsub("%.", ","))
end

local function SellTime(key, qty)
    local rate = ns.L.Velocity(db, key)
    if not rate then return nil, nil end
    if rate <= 0.01 then return math.huge, rate end
    return (qty or 0) / rate, rate
end

-- Gebundenes Kapital in offenen Flips und freies Budget (nil = kein Budget)
local function BudgetState()
    local _, capital = ns.L.OpenStockDetail(db)
    local b = db.settings.budget or 0
    if b <= 0 then return capital, nil end
    return capital, b - capital
end

local function Evaluate(mode)
    local s = db.settings
    local missing = 0
    if mode == "UPGRADE" then
        wipe(deals.UPGRADE)
        if not UpgradeScanMatches() then return 0 end
        local ctx = UpgradeContext()
        for _, e in ipairs(lastScan.UPGRADE) do
            if not IsIgnored(e) and not EvaluateUpgrade(e, ctx) then
                missing = missing + 1
            end
        end
        -- Top-Deal: je Platz nur das stärkste Schnäppchen (sonst wäre bei schwacher Ausrüstung alles "top")
        local best = {}
        for _, d in ipairs(deals.UPGRADE) do
            if d.topCand then
                local g = ns.SLOT_GROUP[d.equipLoc] or d.equipLoc
                local cur = best[g]
                local val = d.gain or d.score
                if not cur or val > (cur.gain or cur.score) or (val == (cur.gain or cur.score) and d.price < cur.price) then
                    best[g] = d
                end
            end
        end
        for _, d in pairs(best) do d.top = true end
        SortDeals()
        if Market.FetchRealStats then Market.FetchRealStats(deals.UPGRADE) end
        -- getragene Items noch nicht geladen: gleich nochmal bewerten (begrenzt)
        if ctx.eqMissing then
            Market.eqRetries = (Market.eqRetries or 0) + 1
            if Market.eqRetries <= 10 then C_Timer.After(2, function() Market.QueueEvaluate("UPGRADE") end) end
        else
            Market.eqRetries = 0
        end
        return missing
    end

    wipe(deals.SNIPE)
    wipe(deals.VENDOR)
    local _, budgetFree = BudgetState()
    -- Übriges Angebot aus dem Komplett-Scan: allein 30 Minuten gültig, als Deckel für den
    -- Median 6 Stunden (Auktionen laufen 12 bis 48 Stunden, so tief bleibt der Markt meist)
    local instantRefs = lastScan.instant
    local instantAge = time() - (lastScan.instantAt or 0)
    if instantRefs and instantAge > 6 * 3600 then instantRefs = nil end
    for _, e in ipairs(lastScan.MARKET) do
        if not IsIgnored(e) then
            -- Snipe: Vergleich mit dem Median VOR diesem Scan und, nach einem Komplett-Scan,
            -- mit dem Rest des aktuellen Angebots (wirkt sofort, ganz ohne Verlauf)
            local ref = instantRefs and instantRefs[e.key]
            local hasHist = e.med and e.samples >= s.minSamples
            if ref and not hasHist and instantAge > 1800 then ref = nil end
            if hasHist or ref then
                -- Zur Uhrzeit/am Wochentag des Scans üblicher Preis, falls ein Muster bekannt ist
                local factor = (hasHist and s.useSeason and e.season) or 1
                local capped, trend = false, false
                -- Die letzten Scans waren deutlich billiger: der Markt ist gefallen, der alte Median gilt
                -- nicht mehr. Verglichen ohne Rhythmus-Faktor, der gilt danach für beide gleich.
                local base = e.med
                if hasHist and e.recent and e.recent < e.med * 0.9 then
                    base, trend = e.recent, true
                end
                local expected = hasHist and base * factor or ref
                if hasHist and ref and ref < expected then
                    expected, capped = ref, true -- der Markt ist gerade billiger als üblich
                end
                -- Gegenprobe mit Auctionator: Lag lange nur ein überteuertes Angebot im AH, ist der
                -- Median der Billigstpreise unrealistisch hoch. Nur für mögliche Snipes (spart Zeit).
                local apPrice, apCap
                if hasHist and not capped and e.price <= expected * (1 - s.discount) and Market.AuctionatorPrice then
                    local ap, exact = Market.AuctionatorPrice(e)
                    if ap then
                        apPrice = ap
                        if expected > ap * (exact and 2 or 3) then expected, apCap = ap, true end
                    end
                end
                -- Einstellgebühr, ggf. mehrfach, wenn das Item lange braucht, bis es weggeht
                local vendorPrice = e.sell
                if vendorPrice == nil then vendorPrice = select(4, GetInfo(e.itemID)) end
                local dep = Deposit(e.itemID, vendorPrice)
                local days, rate = SellTime(e.key, e.qty)
                local listings = 1
                if days then listings = math.max(1, math.min(5, math.ceil(days / 2))) end
                local profit = expected * (1 - s.ahCut) - e.price - dep * listings
                local tooSlow = s.minSales > 0 and rate and rate < s.minSales
                if e.price <= expected * (1 - s.discount) and profit >= s.minProfit and not tooSlow then
                    AddDeal({
                        kind = "SNIPE", itemID = e.itemID, key = e.key, ilvl = e.ilvl,
                        price = e.price, target = expected, profit = profit, qty = e.qty,
                        median = hasHist and e.med or nil, season = (factor ~= 1 and not capped) and factor or nil, trend = trend and e.recent or nil,
                        instant = not hasHist, capped = capped, ref = ref, auctionator = apPrice, apCap = apCap,
                        deposit = dep, listings = listings, days = days, rate = rate,
                        slow = days and days > 7 or false,
                        overBudget = budgetFree and e.price > budgetFree or false,
                    })
                end
            end

            -- Name/Händlerpreis ändern sich nicht: nach dem ersten Treffer am Eintrag merken
            local name, sellPrice = e.sell ~= nil, e.sell
            if not name then
                local n, _, _, sp = GetInfo(e.itemID)
                if n then e.sell, name, sellPrice = sp, true, sp end
            end
            if not name then
                missing = missing + 1
            elseif sellPrice > 0 then
                local profit = sellPrice - e.price
                if profit > 0 and profit >= s.minVendorProfit then
                    AddDeal({
                        kind = "VENDOR", itemID = e.itemID, key = e.key, ilvl = e.ilvl,
                        price = e.price, target = sellPrice, profit = profit, qty = e.qty,
                        overBudget = budgetFree and e.price > budgetFree or false,
                    })
                end
            end
        end
    end
    SortDeals()
    return missing
end

local function EvaluateAll()
    Evaluate("MARKET")
    Evaluate("UPGRADE")
    RefreshUI()
end

-- Live-Neuberechnung beim Verschieben der Regler, gebündelt
local evalQueue = { token = 0, modes = {} }
local function QueueEvaluate(mode)
    if mode then evalQueue.modes[mode] = true else evalQueue.modes.MARKET, evalQueue.modes.UPGRADE = true, true end
    evalQueue.token = evalQueue.token + 1
    local tk = evalQueue.token
    C_Timer.After(0.25, function()
        if tk ~= evalQueue.token then return end -- wird noch verändert
        local m = evalQueue.modes
        evalQueue.modes = {}
        if m.MARKET then Evaluate("MARKET") end
        if m.UPGRADE then Evaluate("UPGRADE") end
        RefreshUI()
    end)
end
Market.QueueEvaluate = QueueEvaluate

-- preview: Zwischenstand während des Scans, wird nicht aufgezeichnet.
-- Im Dauerscan fließt höchstens alle 30 Minuten ein Scan in Verlauf und Muster ein,
-- sonst würden ein paar Minuten Daten den Median bestimmen.
local function StoreResults(results, mode, complete, preview)
    local list = {}
    local seen = {}
    -- Rhythmus, Tagespreise, Verkaufsrate und Abdeckung haben eigene Mindestabstände (20 Min.)
    -- und zählen bei jedem fertigen Scan, auch im Dauerscan. Nur der Median-Verlauf nimmt im
    -- Dauerscan höchstens alle 30 Minuten einen Wert auf, sonst bestimmen ihn ein paar Minuten.
    local record = mode == "MARKET" and not preview
    local recordHist = record and (not scan.auto or time() - (db.lastRecordAt or 0) >= 1800)
    local hourStamp = math.floor(time() / 3600)
    for _, r in ipairs(results) do
        local itemKey = r.itemKey
        local price = r.minPrice
        if itemKey and itemKey.itemID and price and price > 0 then
            local key = ItemKeyString(itemKey)
            local e = {
                itemID = itemKey.itemID, key = key, price = price,
                qty = r.totalQuantity or 0, ilvl = itemKey.itemLevel,
                suffix = itemKey.itemSuffix,
            }
            if mode == "MARKET" then
                local h = db.history[key]
                e.samples = h and #h or 0
                e.med = h and Median(h) or nil
                -- Median der letzten drei Scans: fällt der Markt, hinkt der Gesamt-Median tagelang hinterher
                if h and #h > 3 then
                    local a, b, c = h[#h - 2], h[#h - 1], h[#h]
                    e.recent = a + b + c - math.max(a, b, c) - math.min(a, b, c)
                end
                -- Preisverlauf nur aus vollen Markt-Scans, damit er vergleichbar bleibt
                if recordHist then AddSample(key, price) end
                if record then ns.L.RecordDaily(db, key, price) end
                local sc = Market.seasonCache[key]
                if sc and sc.h == hourStamp then
                    e.season = sc.f
                else
                    e.season = ns.L.SeasonFactor(db, key)
                    Market.seasonCache[key] = { h = hourStamp, f = e.season }
                end
                if record then
                    if ns.L.RecordSeason(db, key, itemKey.itemID, price, r.totalQuantity or 0) then
                        Market.seasonCache[key] = nil
                    end
                    seen[key] = (seen[key] or 0) + (r.totalQuantity or 0)
                end
            end
            list[#list + 1] = e
        end
    end
    if record then
        ns.L.RecordVelocity(db, seen, complete)
        ns.L.RecordCoverage(db)
        db.lastScanAt = time()
    end
    if recordHist then db.lastRecordAt = time() end
    if preview then
        -- Noch nicht gesehene Items behalten ihren alten Stand, bis der Scan fertig ist
        local have = {}
        for _, e in ipairs(list) do have[e.key] = true end
        for _, e in ipairs(lastScan[mode] or {}) do
            if not have[e.key] then list[#list + 1] = e end
        end
    end
    lastScan[mode] = list
    return #list, recordHist
end

local function SetStatus(text)
    if ui then ui.status:SetText(text) end
end

local function DealSummary(mode)
    if mode == "UPGRADE" then
        return string.format("%d passende Upgrades", #deals.UPGRADE)
    end
    return string.format("%d Snipes, %d Vendor-Flips", #deals.SNIPE, #deals.VENDOR)
end

-- Items, deren Daten erst nachgeladen werden mussten, erneut prüfen
local function RetryPending(attempt, mode)
    alertsEnabled = true
    local missing = Evaluate(mode)
    alertsEnabled = false
    PruneLog()
    RefreshUI()
    SetStatus(DealSummary(mode) .. (missing > 0 and " (lade Itemdaten ...)" or "."))
    if missing > 0 and attempt < 5 then
        C_Timer.After(2, function() RetryPending(attempt + 1, mode) end)
    end
end

---------------------------------------------------------------------------
-- Scan
---------------------------------------------------------------------------

-- Query erst zur Laufzeit bauen und nur Filter verwenden, die der Client kennt
-- (fehlende Enum-Werte würden sonst Löcher in die Tabelle reißen).
local function BuildBrowseQuery(mode)
    local F = Enum.AuctionHouseFilter or {}
    local filters = {}
    local names
    local query = { searchString = "" }
    if mode == "UPGRADE" then
        names = { "CommonQuality", "UncommonQuality", "RareQuality", "EpicQuality" }
        -- Blizzards Benutzbarkeitsfilter gilt nur für den eigenen Charakter
        if IsOwnClass() then table.insert(names, 1, "UsableOnly") end
        local level = TargetLevel()
        query.minLevel = math.max(1, level - db.settings.levelRange)
        query.maxLevel = level
        local IC = Enum.ItemClass or {}
        query.itemClassFilters = {
            { classID = IC.Armor or 4 },
            { classID = IC.Weapon or 2 },
        }
    else
        names = { "PoorQuality", "CommonQuality", "UncommonQuality",
                  "RareQuality", "EpicQuality" }
    end
    for _, name in ipairs(names) do
        if F[name] ~= nil then filters[#filters + 1] = F[name] end
    end
    local S = Enum.AuctionHouseSortOrder
    query.sorts = {
        { sortOrder = S.Price, reverseSort = false },
        { sortOrder = S.Name,  reverseSort = false },
    }
    query.filters = filters
    return query
end

local function FinishScanBody(partial)
    if not scan.active then return end
    scan.active = false
    local mode = scan.mode
    local rep = scan.kind == "REPLICATE"
    local res = scan.results or (not rep and C_AuctionHouse.GetBrowseResults()) or {}
    local n = StoreResults(res, mode, not partial)
    scan.results, scan.acc = nil, nil
    wipe(Market.countCache)
    if mode == "UPGRADE" then upgradeScanMeta = scan.meta end
    alertsEnabled = true
    local missing = Evaluate(mode)
    alertsEnabled = false
    PruneLog()
    if mode == "MARKET" then
        Market.CheckUndercuts(true)
        Market.CheckWatch(true)
    end
    local msg
    if rep then
        msg = string.format("Komplett-Scan: %d Items aus %d Auktionen: %s.", n, scan.repCount or 0, DealSummary(mode))
    else
        msg = string.format("%d Items gescannt: %s%s.", n, DealSummary(mode), partial and " (unvollständig)" or "")
    end
    if scan.loop and not scan.paused then
        Market.ScheduleLoop()
        SetStatus(string.format("%s  ·  Dauerscan: nächster Scan in %d s", msg, db.settings.loopPause))
        if not scan.auto then Print(msg) end
    else
        Print(msg)
        SetStatus(msg)
    end
    RefreshUI()
    db.lastScanInfo = { t = time(), kind = rep and "Komplett-Scan" or "Scan", state = msg }
    if Market.FireCallbacks then
        Market.FireCallbacks("SCAN_FINISHED", mode == "UPGRADE" and "upgrade" or "market", rep and "replicate" or "browse")
    end
    if mode == "MARKET" and not partial and Market.GuildArchive then
        local ok, err = pcall(Market.GuildArchive, res, rep)
        if not ok then Print("Gilde: Scan konnte nicht archiviert werden: " .. tostring(err)) end
    end
    if missing > 0 then
        C_Timer.After(2, function() RetryPending(1, mode) end)
    end
end

-- Ein Fehler beim Auswerten darf den Scan nicht hängen lassen; er wird gemeldet
local function FinishScan(partial)
    local ok, err = pcall(FinishScanBody, partial)
    if not ok then
        scan.active, scan.results, scan.acc = false, nil, nil
        db.lastScanInfo = { t = time(), kind = scan.kind == "REPLICATE" and "Komplett-Scan" or "Scan",
                            state = "Fehler: " .. tostring(err) }
        Print("|cffff6060Fehler beim Auswerten des Scans:|r " .. tostring(err))
        Print("Schick mir gern einen Screenshot dieser Meldung.")
        SetStatus("|cffff6060Scan-Auswertung fehlgeschlagen (Details im Chat).|r")
        RefreshUI()
    end
end

local function WhenReady(fn)
    if C_AuctionHouse.IsThrottledMessageSystemReady() then
        fn()
    else
        C_Timer.After(0.5, function()
            if scan.active and ahOpen then WhenReady(fn) end
        end)
    end
end

local function ContinueScan()
    if not scan.active or scan.kind == "REPLICATE" then return end
    scan.requesting = false -- Server hat geantwortet
    if C_AuctionHouse.HasFullBrowseResults() then
        FinishScan(false)
        return
    end
    -- Die Liste aller Ergebnisse vom Client zu holen, kopiert jedes Mal alles; deshalb nur
    -- einmal am Anfang und danach die neu hinzugekommenen Seiten anhängen
    if not scan.acc then scan.acc = C_AuctionHouse.GetBrowseResults() or {} end
    local results = scan.acc
    local n = #results
    SetStatus(string.format("Scanne ... %d Items", n))
    -- Zwischenstand auswerten (ohne Aufzeichnung); je größer die Liste, desto seltener
    if n > 0 and GetTime() >= (scan.previewAt or 0) then
        local t0 = debugprofilestop and debugprofilestop()
        StoreResults(results, scan.mode, false, true)
        if scan.mode == "UPGRADE" then upgradeScanMeta = scan.meta end
        Evaluate(scan.mode)
        RefreshUI()
        SetStatus(string.format("Scanne ... %d Items  ·  %s", n, DealSummary(scan.mode)))
        local cost = t0 and (debugprofilestop() - t0) / 1000 or 0 -- Sekunden
        scan.previewAt = GetTime() + math.max(1.5, cost * 15)
    end
    if scan.requesting then return end
    scan.requesting = true
    WhenReady(function()
        if scan.active then C_AuctionHouse.RequestMoreBrowseResults() end
    end)
end

-- auto: vom Dauerscan gestartet; passive: Komplett-Scan eines anderen Addons mitlesen
local function StartScan(mode, auto, passive)
    mode = mode or "MARKET"
    if not ahOpen then
        SetStatus("|cffff6060Öffne zuerst das Auktionshaus.|r")
        Print("Öffne zuerst das Auktionshaus.")
        return
    end
    if scan.active then
        Print("Scan läuft bereits.")
        return
    end
    scan.active = true
    scan.requesting = false
    scan.mode = mode
    scan.meta = (mode == "UPGRADE") and { class = db.upgrade.class, level = TargetLevel() } or nil
    scan.auto = auto and true or false
    scan.paused = false
    if not auto and not scan.keepAlerts then -- im Dauerscan/beim Fortsetzen jeden Deal nur einmal melden
        scan.alerted = {}
        scan.logged = {}
    end
    scan.keepAlerts = nil
    scan.started = GetTime()
    scan.previewAt = 0 -- die erste Seite sofort zeigen
    scan.results, scan.acc = nil, nil
    scan.repStarted = false
    scan.kind = (mode == "MARKET" and (passive or Market.CanReplicate())) and "REPLICATE" or "BROWSE"
    scan.token = scan.token + 1
    local token = scan.token
    if mode == "MARKET" then
        db.lastScanInfo = { t = time(), kind = scan.kind == "REPLICATE" and "Komplett-Scan" or "Scan", state = "gestartet" }
    end
    SetStatus(mode == "UPGRADE" and "Suche Ausrüstung ..."
        or (scan.kind == "REPLICATE" and "Komplett-Scan startet ...") or "Scan startet ...")
    if ui then RefreshUI() end
    if passive then
        db.replicateAt = time()
        scan.repStarted = true
        Market.ProcessReplicate(token)
    else
        WhenReady(function()
            if not (scan.active and scan.token == token) then return end
            if scan.kind == "REPLICATE" then
                Market.RequestReplicate(token)
            else
                scan.sending = true
                pcall(C_AuctionHouse.SendBrowseQuery, BuildBrowseQuery(mode))
                scan.sending = false
            end
        end)
    end
    C_Timer.After(SCAN_TIMEOUT, function()
        -- ein laufender Komplett-Scan ist schon ausgewertet, er beendet sich selbst
        if scan.active and scan.token == token and not (scan.kind == "REPLICATE" and scan.repStarted) then
            FinishScan(true)
        end
    end)
end

local function AbortScan(reason)
    if scan.active then
        scan.active = false
        db.lastScanInfo = { t = time(), kind = scan.kind == "REPLICATE" and "Komplett-Scan" or "Scan",
                            state = "abgebrochen" .. (reason and (": " .. reason) or "") }
        SetStatus("Scan abgebrochen" .. (reason and (": " .. reason) or ""))
        RefreshUI()
    end
end

local function IgnoreItem(deal)
    -- Items mit Zufallswerten nur in dieser Variante ignorieren
    if KeySuffix(deal.key) ~= 0 then
        db.ignore[deal.key] = true
    else
        db.ignore[deal.itemID] = true
    end
    local name = DisplayName(deal) or ("Item #" .. deal.itemID)
    Print(name .. " wird ignoriert.")
    EvaluateAll()
end

-- Shift-Klick: rohe Stat-Schlüssel eines Items in den Chat (zur Fehlersuche)
local function DumpStats(deal)
    local name = DisplayName(deal) or ("Item #" .. deal.itemID)
    local cacheKey = deal.itemID .. ":" .. (deal.suffix or 0)
    if not statsCache[cacheKey] then ItemStats(deal.itemID, deal.suffix, deal.ilvl, DisplayName(deal)) end
    local c = statsCache[cacheKey]
    Print("Rohwerte für " .. name .. ":")
    if not c or not c.raw or next(c.raw) == nil then
        Print("  (keine Stats vom Client erhalten)")
        return
    end
    for k, v in pairs(c.raw) do
        local mapped = ns.WeaponSkillOf(k) and ns.STAT_NAMES.wskill or "nicht erkannt"
        for _, p in ipairs(ns.WeaponSkillOf(k) and {} or ns.STAT_PATTERNS) do
            if string.find(k, p[1], 1, true) then mapped = ns.STAT_NAMES[p[2]] or p[2]; break end
        end
        Print(string.format("  %s = %s  -> %s", k, tostring(v), mapped))
    end
    if (deal.suffix or 0) ~= 0 then
        Print(string.format("  Zufallswerte (Suffix %d): %s", deal.suffix,
            c.src and ("Quelle: " .. c.src) or "nicht lesbar, nur Grundwerte"))
        local real = Market.SuffixLink(name)
        Print("  Echter Link bekannt: " .. (real and string.gsub(real, "|", "||") or "nein"))
        if c.approx then
            Print("  Echte Werte: Item einmal im Blizzard-Auktionsfenster anzeigen lassen oder einen "
                .. "Komplett-Scan (Markt scannen) machen.")
        end
    end
end

---------------------------------------------------------------------------
-- Oberfläche (Design-Kit in Theme.lua)
---------------------------------------------------------------------------

local T = ns.T
local C = T.C

local ROW_HEIGHT = 26
local FRAME_W, FRAME_H = 900, 654
local SIDE_W = 360
local PAD = 14

-- Spalten (rechte Kante relativ zur Zeile)
local COL_PRICE_R, COL_RATIO_R, COL_VALUE_R = 600, 722, 850
local COL_LEVEL_R = 470 -- Itemlevel-Spalte im Upgrade-Tab

local TAB_COLORS = { SNIPE = C.blue, VENDOR = C.green, UPGRADE = C.orange, LOG = C.accent, FINANCE = C.green,
                     CRAFT = C.teal, SELL = C.purple }
local TX_COLORS = { BUY = C.red, SELL = C.green, VENDOR = C.blue, USE = C.muted }

local TX_NAMES = { BUY = "AH-Kauf", SELL = "AH-Verkauf", VENDOR = "Händlerverkauf", USE = "Selbst genutzt" }

-- Kurze Goldangabe für Achsen: "12g", "1,5k g", "50s"
local function CompactGold(v)
    local neg = v < 0
    v = math.abs(v)
    local out
    if v >= 10000000 then
        out = string.format("%.1fk g", v / 10000000)
    elseif v >= 10000 then
        out = string.format("%dg", math.floor(v / 10000 + 0.5))
    elseif v >= 100 then
        out = string.format("%ds", math.floor(v / 100 + 0.5))
    else
        out = string.format("%dc", math.floor(v + 0.5))
    end
    out = string.gsub(out, "%.", ",")
    return (neg and "-" or "") .. out
end

local WEEKDAYS = { "Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag" }
local function DayTitle(t)
    return WEEKDAYS[tonumber(date("%w", t)) + 1] .. ", " .. date("%d.%m.", t)
end

local function SignedMoney(v)
    if v >= 0 then return T.Hex(C.green) .. "+|r" .. Money(v) end
    return T.Hex(C.red) .. "-|r" .. Money(-v)
end

-- Beginn des Tages (lokal) vor n-1 Tagen
local function RangeStart(days)
    local t = date("*t", time() - (days - 1) * 86400)
    t.hour, t.min, t.sec = 0, 0, 0
    return time(t)
end


local searchText = ""
local sortState = {}   -- je Tab: { key = "name"|"price"|"ratio"|"value", asc = bool }

local function SectionHeader(parent, y, text)
    local fs = T.Text(parent, 11, C.accent)
    fs:SetPoint("TOPLEFT", PAD, y)
    fs:SetText(string.upper(text))
    local line = T.Line(parent)
    line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", parent, "RIGHT", -PAD, 0)
    return fs
end

---------------------------------------------------------------------------
-- Einstellungs-Panel
---------------------------------------------------------------------------

local function GoldFmt(zeroText)
    return function(v)
        if v <= 0 and zeroText then return zeroText end
        return string.format("%d g", v)
    end
end

local function SetupResetPopup()
    if not StaticPopupDialogs then return end
    StaticPopupDialogs["GOLDFLIP_CLEAR_LOG"] = {
        text = "GoldFlip: Den kompletten Log löschen?",
        button1 = "Löschen",
        button2 = "Abbrechen",
        OnAccept = function()
            wipe(db.log)
            RefreshUI()
            Print("Log gelöscht.")
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
    StaticPopupDialogs["GOLDFLIP_RESET_HISTORY"] = {
        text = "GoldFlip: Den kompletten Preisverlauf löschen?\nSnipes brauchen danach wieder mehrere Scans.",
        button1 = "Löschen",
        button2 = "Abbrechen",
        OnAccept = function()
            wipe(db.history)
            for _, e in ipairs(lastScan.MARKET) do e.med = nil; e.samples = 0 end
            lastScan.instant = nil
            EvaluateAll()
            Print("Preisverlauf gelöscht.")
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

local UpdateMinimapButton -- forward

local function CreateSettings(parent)
    local f = CreateFrame("Frame", "GoldFlipSettingsFrame", parent)
    f:SetSize(SIDE_W, FRAME_H)
    f:SetPoint("TOPLEFT", parent, "TOPRIGHT", 6, 0)
    f:EnableMouse(true)
    T.Panel(f, C.bg)
    f:Hide()

    local title = T.Text(f, 15, C.text)
    title:SetPoint("TOPLEFT", PAD, -12)
    title:SetText("Einstellungen")
    local sub = T.Text(f, 11, C.muted)
    sub:SetPoint("LEFT", title, "RIGHT", 8, -1)
    sub:SetText("gelten für alle Charaktere")
    f.close = T.CloseButton(f, function() f:Hide(); RefreshUI() end)
    f.close:SetPoint("TOPRIGHT", -6, -6)

    local s = db.settings
    f.sliders, f.pages, f.navs = {}, {}, {}

    -- Inhalt scrollt, Seitenwahl oben und Knöpfe unten bleiben stehen
    local sf = T.ScrollList(f, 40)
    sf:SetPoint("TOPLEFT", 0, -78)
    sf:SetPoint("BOTTOMRIGHT", -12, 46)
    local body = sf.content
    body:SetWidth(SIDE_W - 12)
    f.scroll = sf
    local cardW = SIDE_W - 12 - 2 * PAD
    local innerW = cardW - 24

    ---------------------------------------------------------------------------
    -- Bausteine: Seite, Karte, Regler, Schalter
    ---------------------------------------------------------------------------
    local page, card
    local function Page(id, label)
        page = CreateFrame("Frame", nil, body)
        page:SetPoint("TOPLEFT", 0, 0)
        page:SetWidth(SIDE_W - 12)
        page.id, page.label, page.y, page.keys = id, label, -4, {}
        page:Hide()
        f.pages[#f.pages + 1] = page
        return page
    end
    local function Card(titleText, descText)
        card = CreateFrame("Frame", nil, page)
        card:SetPoint("TOPLEFT", PAD, page.y)
        card:SetWidth(cardW)
        T.Panel(card, C.panel)
        local t = T.Text(card, 11, C.accent)
        t:SetPoint("TOPLEFT", 12, -10)
        t:SetText(string.upper(titleText))
        card.y = -28
        if descText then
            local d = T.Text(card, 11, C.muted)
            d:SetPoint("TOPLEFT", 12, card.y)
            d:SetWidth(innerW)
            d:SetJustifyH("LEFT")
            d:SetText(descText)
            local h = d.GetStringHeight and d:GetStringHeight()
            card.y = card.y - ((type(h) == "number" and h > 0) and h or 14) - 10
        end
        return card
    end
    local function EndCard()
        local h = -card.y + 6
        card:SetHeight(h)
        page.y = page.y - h - 10
    end
    local function Gap(px) card.y = card.y - px end
    local function Slider(o, key, mode)
        o.onChange = function() QueueEvaluate(mode) end
        local h = T.StepSlider(card, o)
        h:SetPoint("TOPLEFT", 12, card.y)
        local hh = h:Layout(innerW)
        card.y = card.y - hh - 14
        f.sliders[#f.sliders + 1] = h
        if key then page.keys[#page.keys + 1] = key end
        return h
    end
    local function Toggle(label, desc, key, onSet)
        local t = T.Toggle(card, label, function() return s[key] end, function(v)
            s[key] = v
            if onSet then onSet(v) end
        end)
        t:SetPoint("TOPLEFT", 12, card.y)
        t:SetWidth(innerW)
        card.y = card.y - 24
        if desc then
            local d = T.Text(card, 11, C.muted)
            d:SetPoint("TOPLEFT", 12, card.y)
            d:SetWidth(innerW - 44)
            d:SetJustifyH("LEFT")
            d:SetText(desc)
            local h = d.GetStringHeight and d:GetStringHeight()
            card.y = card.y - ((type(h) == "number" and h > 0) and h or 14) - 2
        end
        card.y = card.y - 12
        page.keys[#page.keys + 1] = key
        return t
    end

    -- Wertanzeige
    local function MoneyFmt(zeroText)
        return function(v)
            if v <= 0 then return zeroText end
            if v >= 10000 then
                local g = v / 10000
                return (g == math.floor(g)) and string.format("%d g", g) or string.format("%.1f g", g)
            end
            if v >= 100 then return string.format("%d s", math.floor(v / 100)) end
            return string.format("%d c", v)
        end
    end
    local function Pct(zeroText) return function(v) return (v <= 0 and zeroText) or string.format("%d %%", v) end end
    local G, SV = 10000, 100

    ---------------------------------------------------------------------------
    -- Seite: Flips (Snipes, Vendor, Geld, Meldungen)
    ---------------------------------------------------------------------------
    Page("FLIPS", "Flips")
    local PRESETS = {
        { label = "Vorsichtig", tip = "Nur deutliche Schnäppchen mit gutem Gewinn, die sich auch verkaufen.",
          v = { discount = 0.40, minProfit = 2 * G, minSamples = 5, minSales = 1 } },
        { label = "Ausgewogen", tip = "Die Standardwerte: guter Kompromiss aus Anzahl und Sicherheit.",
          v = { discount = 0.30, minProfit = 1 * G, minSamples = 3, minSales = 0 } },
        { label = "Mutig", tip = "Mehr Treffer, auch kleine Gewinne und Items mit wenig Verlauf. Genauer hinschauen!",
          v = { discount = 0.20, minProfit = 25 * SV, minSamples = 2, minSales = 0 } },
    }
    Card("Schnell einstellen", "Ein Klick setzt die vier Snipe-Regler darunter. Feinjustieren kannst du danach.")
    f.presets = {}
    local pw = math.floor((innerW - 8) / 3)
    for i, p in ipairs(PRESETS) do
        local b = T.Button(card, p.label, pw, 26)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * (pw + 4), card.y)
        b:SetScript("OnClick", function()
            for k, v in pairs(p.v) do s[k] = v end
            if s.maxHistory < s.minSamples then s.maxHistory = s.minSamples end
            f:Sync()
            QueueEvaluate("MARKET")
        end)
        T.Tooltip(b, p.label, p.tip)
        b.preset = p
        f.presets[i] = b
    end
    card.y = card.y - 26 - 10
    EndCard()

    Card("Snipes")
    Slider({ label = "Mindestgewinn", steps = { 0, 10 * SV, 25 * SV, 50 * SV, 1 * G, 2 * G, 3 * G, 5 * G, 10 * G, 25 * G, 50 * G, 100 * G },
        get = function() return s.minProfit end, set = function(v) s.minProfit = v end, fmt = MoneyFmt("jeder Gewinn"),
        desc = "Nach AH-Gebühr und Einstellgebühr, pro Stück." }, "minProfit", "MARKET")
    Slider({ label = "Rabatt zum üblichen Preis", steps = { 10, 15, 20, 25, 30, 35, 40, 50, 60, 70 },
        get = function() return math.floor(s.discount * 100 + 0.5) end, set = function(v) s.discount = v / 100 end,
        fmt = function(v) return string.format("mind. %d %%", v) end,
        desc = "So viel billiger als sonst muss ein Angebot sein. Weniger = mehr Treffer, mehr Risiko." }, "discount", "MARKET")
    Slider({ label = "Benötigte frühere Scans", steps = { 1, 2, 3, 4, 5, 7, 10 },
        get = function() return s.minSamples end,
        set = function(v) s.minSamples = v; if s.maxHistory < v then s.maxHistory = v end end,
        fmt = function(v) return v == 1 and "1 Scan" or (v .. " Scans") end,
        desc = "Erst dann gilt ein üblicher Preis als verlässlich. Komplett-Scans erkennen Snipes auch früher." },
        "minSamples", "MARKET")
    Slider({ label = "Mindest-Abverkauf pro Tag", steps = { 0, 0.5, 1, 2, 3, 5, 10, 20 },
        get = function() return s.minSales end, set = function(v) s.minSales = v end,
        fmt = function(v) return v <= 0 and "aus" or (string.gsub(string.format("%g Stk.", v), "^(%d+)%.", "%1,")) end,
        desc = "Blendet Ladenhüter aus, die sich laut deinen Scans kaum verkaufen." }, "minSales", "MARKET")
    f.seasonToggle = Toggle("Tageszeit-Muster beachten", "Regelmäßige Angebotswellen (z. B. abends billiger) gelten "
        .. "nicht als Schnäppchen.", "useSeason", function() QueueEvaluate("MARKET") end)
    EndCard()

    Card("Vendor-Flips")
    do
        -- feine Stufen: 1-99 Kupfer, dann 1-99 Silber, dann 1-100 Gold (Pfeile/Mausrad für Einzelschritte)
        local steps = { 0 }
        for c = 1, 99 do steps[#steps + 1] = c end
        for sv = 1, 99 do steps[#steps + 1] = sv * SV end
        for g = 1, 100 do steps[#steps + 1] = g * G end
        Slider({ label = "Vendor-Flips anzeigen ab", steps = steps,
            get = function() return s.minVendorProfit end, set = function(v) s.minVendorProfit = v end,
            fmt = function(v)
                if v <= 0 then return "jeder Gewinn" end
                if v >= G then return string.format("%d g", math.floor(v / G)) end
                if v >= SV then return string.format("%d s", math.floor(v / SV)) end
                return string.format("%d c", v)
            end,
            majorTick = function(v) return v == 0 or v == SV or v == G or v == 10 * G or v == 100 * G end,
            desc = "Mindestgewinn pro Stück: Abstand zwischen AH-Preis und dem, was der Händler zahlt. "
                .. "Schritte: 1-99 Kupfer, 1-99 Silber, dann Gold. Mit - und + oder dem Mausrad genau einstellen." },
            "minVendorProfit", "MARKET")
    end
    EndCard()

    Card("Geld")
    Slider({ label = "Budget für offene Flips", steps = { 0, 10 * G, 25 * G, 50 * G, 100 * G, 200 * G, 500 * G, 1000 * G, 2000 * G, 5000 * G },
        get = function() return s.budget or 0 end, set = function(v) s.budget = v end, fmt = MoneyFmt("aus"),
        desc = "Höchstens so viel Gold soll in gekauften, noch nicht verkauften Items stecken. Teurere Deals "
            .. "werden markiert." }, "budget", "MARKET")
    Slider({ label = "Einstellgebühr (geschätzt)", steps = { 0, 5, 10, 15, 20, 25, 30, 40, 50, 60 },
        get = function() return s.depositPct end, set = function(v) s.depositPct = v end, fmt = Pct("keine"),
        desc = "Anteil vom Händlerpreis pro Einstellen. Nur für Items, bei denen das AH die Gebühr nicht selbst nennt." },
        "depositPct", "MARKET")
    EndCard()

    Card("Meldungen")
    Slider({ label = "Großer-Deal-Meldung ab", steps = { 0, 1 * G, 2 * G, 5 * G, 10 * G, 25 * G, 50 * G, 100 * G },
        get = function() return s.alertProfit end, set = function(v) s.alertProfit = v end, fmt = MoneyFmt("aus"),
        desc = "Ab diesem Gewinn gibt es Chatmeldung und Ton (gilt für die gewählten Kategorien)." }, "alertProfit")
    EndCard()
    page:SetHeight(-page.y)
    page.contentH = -page.y

    ---------------------------------------------------------------------------
    -- Seite: Upgrades
    ---------------------------------------------------------------------------
    Page("UPGRADE", "Upgrades")
    Card("Preis", "Upgrades sind Ausrüstung nahe am Händlerpreis: günstig tragen, später fast verlustfrei verkaufen.")
    Slider({ label = "Höchstpreis (× Händlerpreis)", steps = { 0.5, 0.75, 1, 1.25, 1.5, 2, 3, 5, 10 },
        get = function() return s.upgradeFactor end, set = function(v) s.upgradeFactor = v end,
        fmt = function(v) return (string.gsub(string.format("%g x", v), "%.", ",")) end,
        desc = "1 x = kostet so viel, wie der Händler zahlt. Darunter verdienst du beim Weiterverkauf sogar." },
        "upgradeFactor", "UPGRADE")
    Slider({ label = "Preisgrenze", steps = { 0, 50 * SV, 1 * G, 2 * G, 5 * G, 10 * G, 25 * G, 50 * G, 100 * G, 250 * G },
        get = function() return s.upgradeMaxPrice end, set = function(v) s.upgradeMaxPrice = v end, fmt = MoneyFmt("keine"),
        desc = "Teurere Items werden ausgeblendet, egal wie gut sie sind." }, "upgradeMaxPrice", "UPGRADE")
    EndCard()
    Card("Bewertung")
    Slider({ label = "Mindestens besser als getragen", steps = { 0, 1, 2, 3, 5, 10, 15, 20, 30 },
        get = function() return s.minUpgrade end, set = function(v) s.minUpgrade = v end,
        fmt = function(v) return v <= 0 and "jede Verbesserung" or string.format("+%d %%", v) end,
        desc = "Nur für deinen eigenen Charakter: so viel höher muss die Wertung sein als bei deinem Item." },
        "minUpgrade", "UPGRADE")
    Slider({ label = "Stufenbereich", steps = { 3, 5, 7, 10, 15, 20 },
        get = function() return s.levelRange end, set = function(v) s.levelRange = v end,
        fmt = function(v) return string.format("bis %d darunter", v) end,
        desc = "Gesucht werden Items von Zielstufe minus diesem Wert bis zur Zielstufe. Gilt ab dem nächsten Scan." },
        "levelRange", "UPGRADE")
    EndCard()
    Card("Waffen")
    f.buildToggle = Toggle("Nur Waffen laut Build", "Zeigt nur Waffen und Nebenhand, die Guides für die Spec vorsehen, "
        .. "z. B. Schutz-Paladin: Einhand + Schild. Aus: alles, was die Klasse tragen kann.", "buildWeapons",
        function() QueueEvaluate("UPGRADE") end)
    EndCard()
    Card("Hervorheben")
    f.topToggle = Toggle("Top-Deals hervorheben", string.format("Markiert je Platz das stärkste Schnäppchen golden: "
        .. "mind. +%d %% am Platz, +%g %% für den ganzen Charakter, höchstens %.2fx Händlerpreis.",
        ns.TOP_DEAL.pct, ns.TOP_DEAL.char, ns.TOP_DEAL.ratio), "topDeals", function() QueueEvaluate("UPGRADE") end)
    f.topFirstToggle = Toggle("Top-Deals immer oben", "Schiebt die Top-Deals an den Anfang der Liste, egal nach "
        .. "welcher Spalte sortiert ist. Darunter bleibt die gewählte Sortierung.", "topFirst", function() RefreshUI() end)
    EndCard()
    page:SetHeight(-page.y)
    page.contentH = -page.y

    ---------------------------------------------------------------------------
    -- Seite: Scan
    ---------------------------------------------------------------------------
    Page("SCAN", "Scan")
    Card("Scannen")
    f.replicateToggle = Toggle("Komplett-Scan nutzen", "Holt alle Auktionen auf einmal und erkennt Snipes sofort. "
        .. "Der Server erlaubt das alle 15 Minuten; dazwischen läuft der normale Scan.", "useReplicate")
    Slider({ label = "Pause im Dauerscan", steps = { 10, 15, 20, 30, 45, 60, 90, 120, 180, 300 },
        get = function() return s.loopPause end, set = function(v) s.loopPause = v end,
        fmt = function(v) return v >= 60 and string.format("%g min", v / 60) or string.format("%d s", v) end,
        desc = "Wartezeit zwischen zwei Scans. Kürzer findet Deals schneller, ruckelt aber eher." }, "loopPause")
    EndCard()
    Card("Preisverlauf")
    Slider({ label = "Gemerkte Scans je Item", steps = { 5, 10, 15, 20, 30, 50 },
        get = function() return s.maxHistory end,
        set = function(v) s.maxHistory = math.max(v, s.minSamples) end,
        fmt = function(v) return v .. " Scans" end,
        desc = "Aus so vielen Scans wird der übliche Preis gebildet. Mehr = ruhiger, aber reagiert langsamer auf "
            .. "Preisänderungen." }, "maxHistory", "MARKET")
    EndCard()
    page:SetHeight(-page.y)
    page.contentH = -page.y

    ---------------------------------------------------------------------------
    -- Seite: Allgemein
    ---------------------------------------------------------------------------
    Page("GENERAL", "Allgemein")
    Card("Fenster und Suche")
    f.autoToggle = Toggle("Mit dem Auktionshaus öffnen", nil, "autoShow")
    f.minimapToggle = Toggle("Minimap-Knopf anzeigen", nil, "showMinimap",
        function() if UpdateMinimapButton then UpdateMinimapButton() end end)
    f.undercutToggle = Toggle("Unterboten-Warnung", "Prüft deine Auktionen beim Öffnen des AH und nach jedem Scan.",
        "undercutWarn")
    f.auctionatorToggle = Toggle("Suche über Auctionator", "Klick auf eine Zeile sucht in Auctionators Einkaufsliste, "
        .. "falls installiert.", "useAuctionator")
    EndCard()

    Card("Schnittstelle")
    f.apiToggle = Toggle("Export für die REST-Schnittstelle", "Schreibt alle ermittelten Daten gegliedert nach "
        .. "GoldFlipExport (SavedVariables\\GoldFlip.lua) bei /reload und beim Ausloggen. Der GoldFlip-API-Server "
        .. "stellt sie dann als REST bereit. /gf export bereitet ihn sofort vor.", "apiExport")
    EndCard()

    Card("Gilde", "Scans mit der Gilde teilen: Wer GoldFlip hat, bekommt eure Scans (Handwerkswaren, Verbrauchsgüter, "
        .. "Reagenzien) und füllt damit Preisverlauf, Median und Rhythmus. In der Scan-Abdeckung markiert ein "
        .. "violetter Punkt Stunden mit Daten aus der Gilde. /gf gilde zeigt alle Scans der Gilde.")
    f.guildToggle = Toggle("Scans mit der Gilde teilen", "Eigene Scans anbieten und Scans von Gildenmitgliedern annehmen.",
        "guildShare")
    f.guildAutoToggle = Toggle("Neue Scans automatisch holen", "Holt einen Gildenscan von selbst, wenn er neuer ist als "
        .. "deine eigenen Daten. Ältere Scans holst du im Fenster \"Scans aus der Gilde\".", "guildAuto")
    f.guildNotifyToggle = Toggle("Hinweis im Chat", "Meldet geteilte und übernommene Scans im Chat.", "guildNotify")
    do
        local b = T.Button(card, "Scans aus der Gilde", 180, 24)
        b:SetPoint("TOPLEFT", 12, card.y)
        b:SetScript("OnClick", function() Market.ShowGuildWindow() end)
        card.y = card.y - 24 - 10
    end
    EndCard()

    Card("Daten")
    local bw = innerW
    local function CardButton(text, w, x)
        local b = T.Button(card, text, w, 26)
        b:SetPoint("TOPLEFT", 12 + (x or 0), card.y)
        return b
    end
    local unignore = CardButton("", bw)
    unignore:SetScript("OnClick", function()
        wipe(db.ignore)
        EvaluateAll()
        f:Sync()
        Print("Ignorierliste geleert.")
    end)
    T.Tooltip(unignore, "Ignorierte Items", "Rechtsklick auf eine Zeile ignoriert ein Item. Hier holst du alle zurück.")
    f.unignoreBtn = unignore
    card.y = card.y - 32
    local half = math.floor((innerW - 6) / 2)
    local tut = CardButton("Einführung zeigen", half)
    tut:SetScript("OnClick", function() Market.StartTutorial() end)
    local reset = CardButton("Verlauf löschen", half, half + 6)
    reset.label:SetTextColor(C.red[1], C.red[2], C.red[3])
    reset:SetScript("OnClick", function() if StaticPopup_Show then StaticPopup_Show("GOLDFLIP_RESET_HISTORY") end end)
    T.Tooltip(reset, "Preisverlauf löschen", "Löscht alle gespeicherten Preise (mit Sicherheitsabfrage).")
    f.resetBtn = reset
    card.y = card.y - 32
    local defaults = CardButton("Alle Einstellungen zurücksetzen", bw)
    defaults:SetScript("OnClick", function()
        for k, v in pairs(DEFAULTS) do s[k] = v end
        f:Sync()
        if UpdateMinimapButton then UpdateMinimapButton() end
        EvaluateAll()
        Print("Alle Einstellungen auf Standard gesetzt.")
    end)
    T.Tooltip(defaults, "Standardwerte", "Setzt alle Einstellungen zurück. Preisverlauf, Log und Ignorierliste bleiben.")
    f.defaultsBtn = defaults
    card.y = card.y - 34
    EndCard()
    page:SetHeight(-page.y)
    page.contentH = -page.y

    ---------------------------------------------------------------------------
    -- Seitenwahl oben, Zurücksetzen unten
    ---------------------------------------------------------------------------
    local nav = CreateFrame("Frame", nil, f)
    nav:SetPoint("TOPLEFT", PAD, -40)
    nav:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    nav:SetHeight(28)
    local nw = math.floor((SIDE_W - 2 * PAD - (#f.pages - 1) * 4) / #f.pages)
    for i, p in ipairs(f.pages) do
        local b = T.Button(nav, p.label, nw, 28)
        b:SetPoint("LEFT", (i - 1) * (nw + 4), 0)
        b:SetScript("OnClick", function() f:ShowPage(p.id) end)
        b.pageId = p.id
        f.navs[i] = b
    end

    local foot = CreateFrame("Frame", nil, f)
    foot:SetPoint("BOTTOMLEFT", 0, 0)
    foot:SetPoint("BOTTOMRIGHT", 0, 0)
    foot:SetHeight(46)
    local footLine = T.Line(foot)
    footLine:SetPoint("TOPLEFT", PAD, 0); footLine:SetPoint("TOPRIGHT", -PAD, 0)
    f.pageReset = T.Button(foot, "Diese Seite zurücksetzen", SIDE_W - 2 * PAD, 26)
    f.pageReset:SetPoint("BOTTOMLEFT", PAD, 10)
    f.pageReset:SetScript("OnClick", function()
        local p = f.current
        if not p then return end
        for _, k in ipairs(p.keys) do s[k] = DEFAULTS[k] end
        if s.maxHistory < s.minSamples then s.maxHistory = s.minSamples end
        f:Sync()
        if UpdateMinimapButton then UpdateMinimapButton() end
        EvaluateAll()
    end)
    T.Tooltip(f.pageReset, "Zurücksetzen", "Setzt nur die Werte auf dieser Seite auf Standard.")

    function f:ShowPage(id)
        db.settingsPage = id
        for i, p in ipairs(self.pages) do
            local on = p.id == id
            if on then p:Show(); self.current = p else p:Hide() end
            self.navs[i]:SetActive(on)
        end
        local p = self.current
        sf:UpdateRange(p and p.contentH or 0)
        sf:ScrollToTop()
        self.pageReset:SetText("„" .. (p and p.label or "") .. "“ zurücksetzen")
        if p and #p.keys == 0 then self.pageReset:Disable() else self.pageReset:Enable() end
    end

    function f:Sync()
        for _, h in ipairs(self.sliders) do h:Sync() end
        self.autoToggle:Sync()
        self.minimapToggle:Sync()
        self.apiToggle:Sync()
        self.guildToggle:Sync(); self.guildAutoToggle:Sync(); self.guildNotifyToggle:Sync()
        self.seasonToggle:Sync()
        self.undercutToggle:Sync()
        self.auctionatorToggle:Sync()
        self.replicateToggle:Sync()
        self.buildToggle:Sync()
        self.topToggle:Sync()
        self.topFirstToggle:Sync()
        for _, b in ipairs(self.presets) do
            local match = true
            for k, v in pairs(b.preset.v) do
                if math.abs((s[k] or 0) - v) > 1e-6 then match = false end
            end
            b:SetActive(match)
        end
        local n = CountKeys(db.ignore)
        self.unignoreBtn:SetText(string.format("Ignorierte Items zurückholen (%d)", n))
        if n == 0 then self.unignoreBtn:Disable() else self.unignoreBtn:Enable() end
    end
    f:SetScript("OnShow", function(self)
        self:Sync()
        self:ShowPage(db.settingsPage or "FLIPS")
    end)
    -- Regler ändern auch die Voreinstellungs-Markierung
    for _, h in ipairs(f.sliders) do
        local o = h.opts
        local orig = o.onChange
        o.onChange = function(v)
            if orig then orig(v) end
            for _, b in ipairs(f.presets) do
                local match = true
                for k, pv in pairs(b.preset.v) do
                    if math.abs((s[k] or 0) - pv) > 1e-6 then match = false end
                end
                b:SetActive(match)
            end
        end
    end
    SetupResetPopup()
    f:ShowPage(db.settingsPage or "FLIPS")
    return f
end

---------------------------------------------------------------------------
-- Zeilen
---------------------------------------------------------------------------

-- Sucht im Auktionshaus; mit Auctionator über dessen Einkaufsliste, sonst über
-- die Suchleiste. Gesucht wird der Grundname (Zufallswerte zeigt das AH dann
-- als Varianten), weil die Suche den Namenszusatz nicht kennt.
local function SearchInAH(deal)
    Market.PauseScan("Suche im Auktionshaus")
    local name = DisplayName(deal)
    if not name then
        Print("Itemdaten noch nicht geladen, bitte nochmal klicken.")
        return
    end
    local term = (deal.itemID and GetInfo(deal.itemID)) or name
    local ok = false
    local ahShown = AuctionHouseFrame and AuctionHouseFrame:IsShown()
    -- Items mit Zusatz ("... des feurigen Zorns"): exakt nach dem Grundnamen findet nichts,
    -- weil das AH die Varianten mit vollem Namen führt. Darum dort die normale Suche,
    -- die alle Varianten zeigt; sonst exakt, damit nur genau dieses Item kommt.
    local variant = term ~= name
    -- Varianten direkt in Blizzards Kaufen-Ansicht öffnen: dort stehen genau die Angebote
    -- dieser Variante (die Textsuche findet sonst nur alle Varianten zusammen)
    local openFn = ahShown and variant and rawget(AuctionHouseFrame, "SelectBrowseResult") -- Blizzard-Mixin
    if type(openFn) == "function" then
        local id, ilvl, suf, pet = string.match(deal.key or "", "^(%d+):(%-?%d+):(%-?%d+):(%-?%d+)$")
        if id then
            local tabs = rawget(AuctionHouseFrame, "Tabs")
            local tab = AuctionHouseFrameBuyTab or (type(tabs) == "table" and tabs[1])
            if type(tab) == "table" and tab.Click then pcall(tab.Click, tab) end -- falls z. B. Auctionator offen ist
            ok = pcall(openFn, AuctionHouseFrame, {
                itemKey = { itemID = tonumber(id), itemLevel = tonumber(ilvl), itemSuffix = tonumber(suf),
                            battlePetSpeciesID = tonumber(pet) },
                minPrice = deal.price, totalQuantity = deal.qty or 1,
            })
            if ok then return end
        end
    end
    if ahShown and db.settings.useAuctionator then
        local api = Auctionator and Auctionator.API and Auctionator.API.v1
        if api and variant and api.MultiSearch then
            ok = pcall(api.MultiSearch, "GoldFlip", { term })
        elseif api and api.MultiSearchExact then
            ok = pcall(api.MultiSearchExact, "GoldFlip", { term })
        end
    end
    if not ok and ahShown and AuctionHouseFrame.SearchBar then
        ok = pcall(function()
            AuctionHouseFrame.SearchBar.SearchBox:SetText(term)
            AuctionHouseFrame.SearchBar:StartSearch()
        end)
    end
    if not ok then
        Print("Suche im AH nach: " .. term)
    elseif variant then
        Print(string.format("Suche nach allen Varianten von %s, gesucht ist: %s", term, name))
    end
end

local function ShowLogTooltip(row, d)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    SetTooltipItem(d)
    GameTooltip:AddLine(" ")
    local kindColor = TAB_COLORS[d.kind]
    GameTooltip:AddDoubleLine("Art:", d.kind == "SNIPE" and "Snipe" or "Vendor-Flip",
        1, 1, 1, kindColor[1], kindColor[2], kindColor[3])
    GameTooltip:AddDoubleLine("Bester Fund:", date("%d.%m.%Y %H:%M", d.time), 1, 1, 1)
    GameTooltip:AddDoubleLine("AH-Preis damals:", Money(d.price), 1, 1, 1)
    GameTooltip:AddDoubleLine(d.kind == "SNIPE" and "Üblicher Preis:" or "Händlerpreis:", Money(d.target), 1, 1, 1)
    GameTooltip:AddDoubleLine("Gewinn:", Money(d.profit), 1, 1, 1)
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Als Deal gesehen:", (d.seen or 1) .. (d.seen == 1 and " Scan" or " Scans"), 1, 1, 1)
    GameTooltip:AddDoubleLine("Zuerst:", date("%d.%m. %H:%M", d.first), 1, 1, 1)
    GameTooltip:AddDoubleLine("Zuletzt:", date("%d.%m. %H:%M", d.last), 1, 1, 1)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Linksklick: im Auktionshaus suchen", 0.5, 0.8, 1)
    GameTooltip:AddLine("Rechtsklick: aus dem Log entfernen", 0.5, 0.8, 1)
    GameTooltip:Show()
end

local function ShowTxTooltip(row, d)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if d.itemID then SetTooltipItem(d); GameTooltip:AddLine(" ")
    else GameTooltip:AddLine(d.name or "?", 1, 1, 1) end
    local col = TX_COLORS[d.kind]
    GameTooltip:AddDoubleLine("Art:", TX_NAMES[d.kind], 1, 1, 1, col[1], col[2], col[3])
    GameTooltip:AddDoubleLine("Zeitpunkt:", date("%d.%m.%Y %H:%M", d.t), 1, 1, 1)
    GameTooltip:AddDoubleLine("Anzahl:", tostring(d.count or 1), 1, 1, 1)
    if d.kind == "USE" then
        GameTooltip:AddLine(d.src == "equip" and "Angezogen: aus dem Verkaufen-Bestand genommen. Zählt nicht als "
            .. "Verkauf und nicht in den Flip-Gewinn." or "Als selbst genutzt markiert: aus dem Verkaufen-Bestand "
            .. "genommen. Zählt nicht als Verkauf.", 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Rechtsklick: Eintrag löschen (zurück in den Bestand)", 0.5, 0.8, 1)
        GameTooltip:Show()
        return
    end
    GameTooltip:AddDoubleLine(d.kind == "BUY" and "Bezahlt:" or "Erhalten:", Money(d.amount), 1, 1, 1)
    if d.kind == "VENDOR" and d.effAmount and d.effAmount < d.amount then
        GameTooltip:AddDoubleLine("Davon als Flip gezählt:", Money(d.effAmount), 1, 1, 1)
    end
    if (d.count or 1) > 1 then
        GameTooltip:AddDoubleLine("Pro Stück:", Money(d.amount / d.count), 1, 1, 1)
    end
    if d.cut and d.cut > 0 then GameTooltip:AddDoubleLine("AH-Gebühr:", Money(d.cut), 1, 1, 1) end
    if d.profit then
        GameTooltip:AddDoubleLine("Flip-Gewinn:", SignedMoney(d.profit), 1, 1, 1)
        if d.matched and d.matched < (d.count or 1) then
            GameTooltip:AddLine(string.format("Nur %d von %d Stück einem Kauf zugeordnet.", d.matched, d.count),
                0.7, 0.7, 0.7, true)
        end
    elseif d.kind ~= "BUY" then
        GameTooltip:AddLine("Kein passender AH-Kauf gefunden (z. B. selbst gefarmt).", 0.7, 0.7, 0.7, true)
    end
    GameTooltip:AddDoubleLine("Quelle:", d.src == "mail" and "Briefkasten" or "Händler", 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    if d.src == "mail" then
        GameTooltip:AddLine("Zeitpunkt aus der Ablaufzeit der Post geschätzt.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Rechtsklick: Eintrag löschen", 0.5, 0.8, 1)
    GameTooltip:Show()
end

local function ShowSeasonTooltip(row, d)
    local p = d.profile
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if d.itemID then SetTooltipItem(d); GameTooltip:AddLine(" ") end
    local avg = p.avgPrice or 0
    GameTooltip:AddDoubleLine("Durchschnittspreis:", Money(avg), 1, 1, 1)
    GameTooltip:AddDoubleLine("Am günstigsten:", string.format("%s  ~%s (%+.0f %%)", d.buyLabel,
        Money(math.floor(avg * (1 + d.buyPct / 100) + 0.5)), d.buyPct), 1, 1, 1, C.green[1], C.green[2], C.green[3])
    GameTooltip:AddDoubleLine("Am teuersten:", string.format("%s  ~%s (%+.0f %%)", d.sellLabel,
        Money(math.floor(avg * (1 + d.sellPct / 100) + 0.5)), d.sellPct), 1, 1, 1, C.yellow[1], C.yellow[2], C.yellow[3])
    GameTooltip:AddLine(string.format("Zur teuren Zeit kostet es also rund %.0f %% mehr als zur günstigen.", d.spread),
        0.8, 0.8, 0.8, true)
    local supply = ns.L.TimeLabel(p.supplyDay, p.supplyHour)
    if supply ~= "" then GameTooltip:AddDoubleLine("Meiste Ware im AH:", supply, 1, 1, 1) end
    if p.nowPct then
        local c = p.nowPct <= 0 and C.green or C.red
        GameTooltip:AddDoubleLine("Jetzt üblich:", string.format("%+.0f %% ggü. Schnitt", p.nowPct),
            1, 1, 1, c[1], c[2], c[3])
    end
    GameTooltip:AddLine(" ")
    if p.hourDays then
        GameTooltip:AddDoubleLine("Uhrzeit verglichen an:", string.format("%d Tagen", p.hourDays),
            0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    end
    if p.dayWeeks then
        GameTooltip:AddDoubleLine("Wochentag verglichen in:", string.format("%d Wochen", p.dayWeeks),
            0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    end
    GameTooltip:AddDoubleLine("Abgedeckt:", string.format("%d von 24 Stunden, %d von 7 Tagen",
        p.hoursCovered, p.daysCovered), 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    if d.preliminary then
        GameTooltip:AddLine("Erste Tendenz: Die Richtung stimmt an allen bisherigen Tagen, ist aber noch nicht "
            .. "geprüft. Mit jedem weiteren Tag wird sie genauer; für Snipes zählt sie erst, wenn sie geprüft ist.",
            C.orange[1], C.orange[2], C.orange[3], true)
    else
        GameTooltip:AddLine("Geprüft: Der Unterschied ist deutlich größer als die übliche Preisschwankung. Uhrzeiten "
            .. "werden nur am selben Tag verglichen.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine("Faustregel: in der günstigen Zeit kaufen, in der teuren Zeit verkaufen.", 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Klick: Muster im Diagramm anzeigen", 0.5, 0.8, 1)
    GameTooltip:AddLine("Shift+Klick: im Auktionshaus suchen", 0.5, 0.8, 1)
    GameTooltip:Show()
end

local function ShowPriceTooltip(row, d)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if d.itemID then SetTooltipItem(d); GameTooltip:AddLine(" ") end
    GameTooltip:AddDoubleLine("Heute:", Money(d.price), 1, 1, 1)
    GameTooltip:AddDoubleLine("Vor " .. db.finance.range .. " Tagen:", Money(d.before), 1, 1, 1)
    local c = d.change >= 0 and C.green or C.red
    GameTooltip:AddDoubleLine("Veränderung:", string.format("%+.1f %%", d.change), 1, 1, 1, c[1], c[2], c[3])
    GameTooltip:AddLine("Günstigster Preis des jeweiligen Tages aus deinen Scans.", 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Klick: Verlauf im Diagramm anzeigen", 0.5, 0.8, 1)
    GameTooltip:AddLine("Shift+Klick: im Auktionshaus suchen", 0.5, 0.8, 1)
    GameTooltip:Show()
end

local function ShowRowTooltip(row)
    local d = row.deal
    if not d then return end
    if d.viewRow then return VIEWS[d.viewRow].tooltip(row, d) end
    if d.logId then return ShowLogTooltip(row, d) end
    if d.amount then return ShowTxTooltip(row, d) end
    if d.priceRow then return ShowPriceTooltip(row, d) end
    if d.seasonRow then return ShowSeasonTooltip(row, d) end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    SetTooltipItem(d)
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("AH-Mindestpreis:", Money(d.price), 1, 1, 1)
    if d.overBudget then
        local _, free = BudgetState()
        GameTooltip:AddLine(string.format("Über Budget: noch %s frei.", Money(math.max(0, free or 0))), C.red[1], C.red[2], C.red[3])
    end
    if d.kind == "VENDOR" then
        GameTooltip:AddDoubleLine("Händlerpreis:", Money(d.target), 1, 1, 1)
        GameTooltip:AddDoubleLine("Gewinn pro Stück:", Money(d.profit), 1, 1, 1)
    elseif d.kind == "SNIPE" then
        if d.median then
            GameTooltip:AddDoubleLine("Median früherer Scans:", Money(d.median), 1, 1, 1)
        end
        if d.trend then
            GameTooltip:AddDoubleLine("Letzte 3 Scans:", Money(d.trend), 1, 1, 1)
        end
        if d.ref then
            GameTooltip:AddDoubleLine("Übriges Angebot jetzt:", Money(d.ref), 1, 1, 1)
        end
        if d.auctionator then
            GameTooltip:AddDoubleLine("Auctionator-Preis:", Money(d.auctionator), 1, 1, 1)
        end
        if d.apCap then
            GameTooltip:AddLine("Der Median wirkt unrealistisch hoch (vermutlich lag lange nur ein überteuertes "
                .. "Angebot im AH). Gerechnet wird darum mit dem Auctionator-Preis.", 1, 0.69, 0.25, true)
        end
        if d.instant then
            GameTooltip:AddLine("Noch kein Preisverlauf: Vergleich mit den übrigen Auktionen aus dem Komplett-Scan.",
                0.7, 0.7, 0.7, true)
        elseif d.trend and not d.capped and not d.apCap then
            GameTooltip:AddLine("Die letzten Scans waren billiger als der Median: Der Markt ist gefallen, "
                .. "gerechnet wird mit ihrem Preis.", 0.7, 0.7, 0.7, true)
        elseif d.capped then
            GameTooltip:AddLine("Der Markt ist gerade billiger als üblich, daher zählt das aktuelle Angebot.",
                0.7, 0.7, 0.7, true)
        end
        if d.season then
            local pct = (d.season - 1) * 100
            GameTooltip:AddDoubleLine("Üblich um diese Zeit:", Money(d.target), 1, 1, 1)
            GameTooltip:AddLine(string.format("Zu dieser Uhrzeit/an diesem Wochentag ist das Item meist %d %% %s.",
                math.floor(math.abs(pct) + 0.5), pct < 0 and "günstiger" or "teurer"), 0.7, 0.7, 0.7, true)
        end
        if d.deposit and d.deposit > 0 then
            GameTooltip:AddDoubleLine("Einstellgebühr:", Money(d.deposit) .. ((d.listings or 1) > 1
                and string.format(" x%d", d.listings) or ""), 1, 1, 1)
        end
        GameTooltip:AddDoubleLine("Gewinn nach Gebühren:", Money(d.profit), 1, 1, 1)
        if d.rate then
            local daysTxt = (d.days == math.huge) and "kaum Verkäufe"
                or string.format("%s für %d Stück", ns.L.FormatDuration(d.days), d.qty or 0)
            GameTooltip:AddDoubleLine("Abverkauf (geschätzt):", string.format("%s/Tag  ·  %s", RateText(d.rate), daysTxt),
                1, 1, 1, d.slow and C.orange[1] or 1, d.slow and C.orange[2] or 1, d.slow and C.orange[3] or 1)
        else
            GameTooltip:AddDoubleLine("Abverkauf:", "noch keine Daten", 1, 1, 1, 0.6, 0.6, 0.6)
        end
    else
        local u = db.upgrade
        local cls = ns.CLASSES[u.class]
        local spec = FindSpec(u.class, u.spec)
        GameTooltip:AddDoubleLine("Händlerpreis:", Money(d.target), 1, 1, 1)
        GameTooltip:AddDoubleLine("Preis / Händlerpreis:", string.format("%.2fx", d.ratio), 1, 1, 1)
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Bewertet für:", string.format("|c%s%s|r %s (%s)",
            cls.color, cls.name, spec.name, ProfileOf(u.profile).label), 1, 1, 1)
        if d.weapon and ns.GearText(spec) then
            GameTooltip:AddDoubleLine("Waffen laut Build:", ns.GearText(spec)
                .. (db.settings.buildWeapons == false and " (aus)" or ""), 1, 1, 1, 0.8, 0.8, 0.8)
        end
        GameTooltip:AddDoubleLine("Wertung:", string.format("%.1f", d.score), 1, 1, 1)
        if d.alts then
            -- Ring/Schmuck: beide Plätze zeigen, welcher ersetzt würde
            GameTooltip:AddLine("Vergleich mit beiden Plätzen:", 1, 1, 1)
            for _, a in ipairs(d.alts) do
                local diff = d.score - a.score
                local right = string.format("%.1f  %s%+.1f|r", a.score, diff > 0 and "|cff20ff20" or "|cffff6060", diff)
                local left = "  " .. a.label .. ": " .. (a.name or "leer")
                    .. (a.effect and " |cffffb040(Effekt)|r" or "") .. (a.replace and "  |cff66bbff< ersetzen|r" or "")
                GameTooltip:AddDoubleLine(left, right, 0.9, 0.9, 0.9, 1, 1, 1)
            end
            GameTooltip:AddDoubleLine("Verbesserung (dieser Platz):", d.pct and string.format("|cff20ff20+%.0f %%|r", d.pct)
                or (d.noStats and string.format("|cff20ff20+%.1f Wertung|r", d.gain)) or "|cff20ff20Platz ist leer|r",
                1, 1, 1)
            local same
            for _, a in ipairs(d.alts) do if a.replace and a.same then same = true end end
            if same then
                GameTooltip:AddLine("Das gleiche Item trägst du schon; es kann nur dieses ersetzen.", 0.7, 0.7, 0.7, true)
            elseif d.unsure then
                GameTooltip:AddLine("Das schwächere Item hat einen Benutzen-/Trefferbonus, der nicht in die Wertung "
                    .. "eingeht. Prüf selbst, welches du tauschst.", 1, 0.69, 0.25, true)
            elseif d.beatsAll then
                GameTooltip:AddLine("Besser als beide getragenen, egal welches du tauschst.", 0.4, 0.85, 0.4, true)
            end
        elseif d.equipped then
            GameTooltip:AddDoubleLine("Getragen" .. (d.slotLabel and (" (" .. d.slotLabel .. ")") or "") .. ":",
                string.format("%.1f", d.equipped), 1, 1, 1)
            GameTooltip:AddDoubleLine("Verbesserung (dieser Platz):", d.pct and string.format("|cff20ff20+%.0f %%|r", d.pct)
                or (d.noStats and string.format("|cff20ff20+%.1f Wertung|r", d.gain)) or "|cff20ff20Slot ist leer|r",
                1, 1, 1)
            if d.slotLabel == "Anteil der Zweihandwaffe" then
                GameTooltip:AddLine("Dein Build nutzt keine Zweihandwaffe; verglichen wird mit dem Anteil, den "
                    .. "dieses Teil ersetzt.", 0.7, 0.7, 0.7, true)
            end
        end
        if d.lostEnchant then
            for _, le in ipairs(d.lostEnchant) do
                GameTooltip:AddLine("Verzauberung geht verloren: " .. le.text .. (le.counted and " (eingerechnet)"
                    or " (nicht eingerechnet)"), 1, 0.69, 0.25, true)
            end
        end
        local procNote = string.format(" (geschätzt mit %.1f Auslösungen pro Minute)", ns.PROC_PPM)
        if d.effectLost and d.effectLostValued and not d.unsure then
            GameTooltip:AddLine("Getragen, eingerechnet" .. procNote .. ": " .. d.effectLost, 0.7, 0.7, 0.7, true)
        elseif d.effectLost then
            GameTooltip:AddLine("Getragen, nicht bewertet: " .. d.effectLost .. " Prüf selbst, ob dir der Effekt "
                .. "mehr bringt.", 1, 0.69, 0.25, true)
        end
        if d.effectNew then
            local valued = ns.EffectProcDps(d.effectNew)
            GameTooltip:AddLine((valued and ("Eingerechnet" .. procNote .. ": ") or "Nicht bewertet: ") .. d.effectNew,
                0.7, 0.7, 0.7, true)
        end
        if d.top then
            GameTooltip:AddLine(string.format("TOP-DEAL: das stärkste Schnäppchen für diesen Platz (nur %.2fx Händlerpreis).",
                d.ratio),
                C.yellow[1], C.yellow[2], C.yellow[3], true)
        end
        if d.charPct then
            GameTooltip:AddDoubleLine("Charakter insgesamt:", string.format("|cff20ff20+%.1f %%|r", d.charPct), 1, 1, 1)
            if d.pct and d.pct > 100 then
                GameTooltip:AddLine("Großer Sprung, weil das getragene Teil für deine Spec kaum passende Werte hat.",
                    0.7, 0.7, 0.7, true)
            end
        end
        if d.capNotes then
            for _, n in ipairs(d.capNotes) do
                local isHit = n.stat == "hit" or n.stat == "shit"
                local fmt = isHit and "%.1f %%" or "%d"
                local label = n.stat == "shit" and "Zaubertreffer" or (isHit and "Treffer" or "Verteidigung")
                local line = string.format("%s: du hast " .. fmt .. ", Ziel " .. fmt .. ".", label, n.cur, n.cap)
                if n.cand > 0 then
                    if n.useful < n.cand then
                        line = line .. string.format(" Von +" .. fmt .. " zählen +" .. fmt .. " voll, der Rest %s.",
                            n.cand, n.useful, n.after and "weniger" or "kaum")
                    else
                        line = line .. " Zählt voll."
                    end
                end
                GameTooltip:AddLine(line, 0.7, 0.7, 0.7, true)
            end
            if d.capTarget then
                GameTooltip:AddLine("Ziele gelten für: " .. d.capTarget .. ".", 0.6, 0.6, 0.6, true)
            end
        end
        table.sort(d.parts, function(a, b) return a.score > b.score end)
        for i = 1, math.min(3, #d.parts) do
            local p = d.parts[i]
            local val = p.value == math.floor(p.value) and tostring(p.value) or string.format("%.1f", p.value)
            GameTooltip:AddDoubleLine("  " .. (ns.STAT_NAMES[p.id] or p.id) .. " " .. val,
                string.format("%+.1f", p.score), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
        end
        if d.approx then
            GameTooltip:AddLine("Zufallswerte nur aus dem Namen geschätzt. Echte Werte: Zeile anklicken (öffnet die "
                .. "Auktion, GoldFlip liest dabei den echten Link mit) oder Komplett-Scan machen.", 1, 0.5, 0.25, true)
        end
    end
    if d.ilvl and d.ilvl > 0 then
        GameTooltip:AddDoubleLine("Itemlevel:", tostring(d.ilvl), 1, 1, 1)
    end
    GameTooltip:AddDoubleLine("Angebot gesamt:", tostring(d.qty), 1, 1, 1)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Linksklick: im Auktionshaus suchen", 0.5, 0.8, 1)
    GameTooltip:AddLine("Rechtsklick: Item ignorieren", 0.5, 0.8, 1)
    if d.kind == "UPGRADE" then
        GameTooltip:AddLine("Shift+Klick: Rohwerte in den Chat (Fehlersuche)", 0.5, 0.8, 1)
    end
    GameTooltip:Show()
end

local function CreateRow(parent, i)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
    row:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    row.stripe = T.Fill(row, C.stripe)
    if i % 2 == 1 then row.stripe:Hide() end
    T.Fill(row, C.hover, "HIGHLIGHT")
    row.topGlow = T.Fill(row, { C.yellow[1], C.yellow[2], C.yellow[3], 0.10 })
    row.topGlow:Hide()
    row.accent = row:CreateTexture(nil, "ARTWORK")
    row.accent:SetPoint("TOPLEFT"); row.accent:SetPoint("BOTTOMLEFT")
    row.accent:SetWidth(2)

    row.iconBorder = row:CreateTexture(nil, "ARTWORK")
    row.iconBorder:SetSize(22, 22)
    row.iconBorder:SetPoint("LEFT", 6, 0)
    row.icon = row:CreateTexture(nil, "OVERLAY")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("CENTER", row.iconBorder, "CENTER")
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.name = T.Text(row, 12, C.text)
    row.name:SetPoint("LEFT", 34, 0)
    row.name:SetWidth(COL_PRICE_R - 34 - 118)
    row.name:SetWordWrap(false)

    row.price = T.Text(row, 12, C.text)
    row.price:SetPoint("RIGHT", row, "LEFT", COL_PRICE_R, 0)
    row.price:SetJustifyH("RIGHT")

    row.level = T.Text(row, 12, C.text)
    row.level:SetPoint("RIGHT", row, "LEFT", COL_LEVEL_R, 0)
    row.level:SetJustifyH("RIGHT")
    row.level:Hide()

    row.ratio = T.Text(row, 12, C.text)
    row.ratio:SetPoint("RIGHT", row, "LEFT", COL_RATIO_R, 0)
    row.ratio:SetJustifyH("RIGHT")

    row.value = T.Text(row, 12, C.text)
    row.value:SetPoint("RIGHT", row, "LEFT", COL_VALUE_R - 6, 0)
    row.value:SetJustifyH("RIGHT")

    row:SetScript("OnClick", function(self, button)
        if not self.deal then return end
        local d = self.deal
        if button == "LeftButton" and IsControlKeyDown and IsControlKeyDown() and not d.mixed
            and (d.itemID or d.key or d.name) then
            Market.AskWatch(d)
            return
        end
        if d.viewRow then
            VIEWS[d.viewRow].click(d, button)
            return
        end
        if d.priceRow or d.seasonRow then
            if IsShiftKeyDown and IsShiftKeyDown() then
                SearchInAH(d)
            elseif button == "LeftButton" then
                if d.seasonRow then db.finance.seasonKey = d.key else db.finance.priceKey = d.key end
                RefreshUI()
            end
            return
        end
        if d.amount then -- Transaktion
            if button == "RightButton" then
                GameTooltip:Hide()
                ns.L.Remove(db, d.id)
                RefreshUI()
            elseif d.name and not d.mixed then
                SearchInAH(d)
            end
            return
        end
        if button == "RightButton" then
            GameTooltip:Hide()
            if self.deal.logId then
                db.log[self.deal.logId] = nil
                RefreshUI()
            else
                IgnoreItem(self.deal)
            end
        elseif IsShiftKeyDown and IsShiftKeyDown() and self.deal.kind == "UPGRADE" then
            DumpStats(self.deal)
        else
            SearchInAH(self.deal)
        end
    end)
    row:SetScript("OnEnter", ShowRowTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

---------------------------------------------------------------------------
-- Upgrade-Auswahl
---------------------------------------------------------------------------

local function SelectTab(id)
    currentTab = id
    if ui then ui.scroll:ScrollToTop() end
    RefreshUI()
end

local function ToggleSettings()
    if not settingsUI then return end
    if settingsUI:IsShown() then settingsUI:Hide() else settingsUI:Show() end
    RefreshUI()
end

-- Spec/Profil brauchen keinen neuen Scan, Klasse/Stufe schon (siehe Leertext)
local function OnUpgradeSelectionChanged()
    Evaluate("UPGRADE") -- Snipes/Vendor hängen nicht von Klasse/Spec ab
    RefreshUI()
end

local function StepClass(dir)
    local order = ns.CLASS_ORDER
    local i = IndexOf(order, db.upgrade.class) or 1
    i = (i - 1 + dir) % #order + 1
    local cls = order[i]
    db.upgrade.class = cls
    db.upgrade.manualSpec = false
    if cls == PlayerClass() then
        db.upgrade.spec = Talent.DetectSpecID(cls) or ns.CLASSES[cls].specs[1].id
    else
        db.upgrade.spec = ns.CLASSES[cls].specs[1].id
    end
    OnUpgradeSelectionChanged()
end

local function StepSpec(dir)
    local specs = ns.CLASSES[db.upgrade.class].specs
    local _, i = FindSpec(db.upgrade.class, db.upgrade.spec)
    i = (i - 1 + dir) % #specs + 1
    db.upgrade.spec = specs[i].id
    db.upgrade.manualSpec = true -- bewusst gewählt: nicht automatisch überschreiben
    OnUpgradeSelectionChanged()
end

local function StepLevel(dir)
    if IsOwnClass() then return end
    local lvl = db.upgrade.level + dir * 5
    if dir > 0 then lvl = math.floor(lvl / 5) * 5 else lvl = math.ceil(lvl / 5) * 5 end
    if lvl < 5 then lvl = 5 elseif lvl > MAX_LEVEL then lvl = MAX_LEVEL end
    db.upgrade.level = lvl
    OnUpgradeSelectionChanged()
end

local function CreateUpgradeControls(f)
    local c = CreateFrame("Frame", nil, f)
    c:SetPoint("TOPLEFT", PAD, -128)
    c:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    c:SetHeight(56)
    T.Panel(c, C.panel)

    -- Raster: links eine Spalte mit Beschriftungen, rechts die Bedienelemente; die rechte
    -- Spalte (Mein Charakter / Nur Top-Deals) ist in Zeile 1 und 3 gleich breit und bündig
    local inner = FRAME_W - 2 * PAD - 12
    local LW = 86                      -- Beschriftungsspalte
    local X0 = 6 + LW                  -- Beginn der Bedienelemente
    local CW = inner - LW              -- Breite der Bedienelemente
    local RW = 150                     -- rechte Spalte
    local LEFTW = CW - RW - 4          -- linker Block (Zeile 1 und 3)
    local ROW = { -5, -32, -59 }
    local function label(text, y)
        local l = T.Text(c, 10, C.muted)
        l:SetPoint("TOPLEFT", 10, y - 7)
        l:SetText(text)
        return l
    end
    label("CHARAKTER", ROW[1]); label("SPIELWEISE", ROW[2]); label("FILTER", ROW[3])
    local cyw = math.floor((LEFTW - 8) / 3)
    c.class = T.Cycler(c, cyw, StepClass)
    c.class:SetPoint("TOPLEFT", X0, ROW[1])
    T.Tooltip(c.class, "Klasse", "Für welche Klasse Ausrüstung gesucht wird. Mausrad oder Pfeile.")

    c.spec = T.Cycler(c, cyw, StepSpec)
    c.spec:SetPoint("LEFT", c.class, "RIGHT", 4, 0)
    T.Tooltip(c.spec, "Spezialisierung", "Bestimmt, welche Stats wie stark zählen (nach Icy-Veins-Prioritäten).")

    c.me = T.Button(c, "Mein Charakter", RW, 24)
    c.me:SetPoint("TOPLEFT", X0 + CW - RW, ROW[1])
    c.me:SetScript("OnClick", function()
        if IsShiftKeyDown and IsShiftKeyDown() then
            Talent.Diagnose()
            return
        end
        SetToPlayer()
        OnUpgradeSelectionChanged()
    end)
    c.me:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Mein Charakter", C.accent[1], C.accent[2], C.accent[3])
        GameTooltip:AddLine("Setzt Klasse, Spec und Stufe auf deinen aktuellen Charakter. "
            .. "Die Spec wird aus deinen Talentpunkten erkannt und nach dem Umskillen automatisch "
            .. "nachgezogen, solange du sie nicht selbst per Pfeil gewählt hast.", 1, 1, 1, true)
        Talent.DetectTree()
        local cls = ns.CLASSES[PlayerClass()]
        local pts = Talent.last.points
        if cls and pts and pts[1] then
            local parts = {}
            for i, n in ipairs(pts) do
                local name
                for _, sp in ipairs(cls.specs) do
                    if sp.tree == i then name = (string.gsub(sp.name, " %(.*%)", "")); break end
                end
                parts[#parts + 1] = (name or ("Baum " .. i)) .. " " .. tostring(n)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Erkannt aus " .. (Talent.last.method or "?") .. ":", 0.7, 0.7, 0.7)
            GameTooltip:AddLine(table.concat(parts, "  ·  "), 1, 1, 1)
        elseif Talent.last.method then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Erkannt über: " .. Talent.last.method, 0.7, 0.7, 0.7)
        else
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Talente konnten nicht ausgelesen werden. Die Spec bleibt, wie sie ist; "
                .. "ändere sie bei Bedarf per Pfeil.", 1, 0.5, 0.25, true)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Shift+Klick: Talent-Diagnose in den Chat", 0.5, 0.8, 1)
        if db.upgrade.manualSpec and db.upgrade.class == PlayerClass() then
            GameTooltip:AddLine("Spec gerade manuell gewählt. Klick übernimmt wieder die Talente.", 0.6, 0.6, 0.6, true)
        end
        GameTooltip:Show()
    end)
    c.me:SetScript("OnLeave", function() GameTooltip:Hide() end)

    c.profiles = {}
    local pw = math.floor((LEFTW - 8) / 3) -- drei gleich breite Knöpfe, rechts die Gegner-Auswahl
    for i, p in ipairs(ns.PROFILES) do
        local b = T.Button(c, p.label, i == 3 and (LEFTW - 2 * (pw + 4)) or pw, 24)
        b:SetPoint("TOPLEFT", X0 + (i - 1) * (pw + 4), ROW[2])
        b:SetScript("OnClick", function()
            db.upgrade.profile = p.id
            OnUpgradeSelectionChanged()
        end)
        b.profile = p
        c.profiles[i] = b
    end
    T.Tooltip(c.profiles[1], "Offensiv", "Schaden bzw. Heilung zählt mehr, Ausdauer und Rüstung kaum. "
        .. "Bei Tanks: etwas mehr Bedrohung, Überleben bleibt Hauptsache.")
    T.Tooltip(c.profiles[2], "Ausgewogen", "Die Gewichtung so, wie die Spec-Prioritäten sie vorgeben. "
        .. "Schutz-Paladin: alle drei Profile folgen den drei Prioritätslisten des Guides.")
    T.Tooltip(c.profiles[3], "Defensiv", "Ausdauer, Rüstung, Verteidigung und Vermeidung zählen deutlich mehr. "
        .. "Gut zum Leveln. Bei Tanks: etwas mehr Überleben.")

    -- Leveln oder Endgame: erkannt an den Gegnern deiner Kämpfe (nur Anzeige, keine Auswahl)
    c.target = CreateFrame("Frame", nil, c)
    c.target:SetSize(RW, 24)
    c.target:SetPoint("TOPLEFT", X0 + CW - RW, ROW[2])
    T.Panel(c.target, C.panel2)
    c.target.text = T.Text(c.target, 11, C.text)
    c.target.text:SetPoint("LEFT", 6, 0)
    c.target.text:SetPoint("RIGHT", -6, 0)
    c.target.text:SetJustifyH("CENTER")
    c.target.text:SetWordWrap(false)
    c.target:EnableMouse(true)
    c.target:SetScript("OnEnter", function(self)
        local p = Market.FightProfile(TargetLevel(), IsOwnClass())
        local caps = p.caps
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Leveln oder Endgame", C.accent[1], C.accent[2], C.accent[3])
        GameTooltip:AddLine("GoldFlip merkt sich, gegen welche Gegner du kämpfst, und rechnet danach, bis wohin "
            .. "Treffer und Verteidigung voll zählen. Gegen tiefere Gegner reicht viel weniger als gegen Bosse.",
            1, 1, 1, true)
        GameTooltip:AddLine(" ")
        if p.detected then
            local s = p.share
            GameTooltip:AddLine(string.format("Aus deinen letzten Kämpfen (%d erfasst):", p.n), 1, 0.82, 0.2)
            GameTooltip:AddDoubleLine("grüne / gelbe Gegner:", string.format("%d %% / %d %%",
                math.floor(s.green * 100 + 0.5), math.floor(s.yellow * 100 + 0.5)), 0.8, 0.8, 0.8, 1, 1, 1)
            GameTooltip:AddDoubleLine(p.endgame and "Bosse:" or "orange Gegner und Bosse:", string.format("%d %%",
                math.floor((s.orange + s.boss) * 100 + 0.5)), 0.8, 0.8, 0.8, 1, 1, 1)
        else
            GameTooltip:AddLine(string.format("Noch zu wenig Kämpfe erfasst (%d von %d). Bis dahin gilt: %s.",
                p.n, Market.FIGHT_MIN, p.endgame and "Endgame mit Bossen" or "Leveln gegen gleichstufige Gegner"),
                1, 0.82, 0.2, true)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Treffer zählt voll bis (Nahkampf / Zauber):", string.format("%.1f %% / %.1f %%",
            caps.hit, caps.shit), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("Verteidigung gegen Krits:", tostring(caps.def), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Ältere Kämpfe zählen mit der Zeit weniger, so passt sich das an, wenn du z. B. von "
            .. "Questen zu Dungeons wechselst.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    c.target:SetScript("OnLeave", function() GameTooltip:Hide() end)


    c.level = T.Cycler(c, LEFTW - 2 * (cyw + 4), StepLevel)
    c.level:SetPoint("LEFT", c.spec, "RIGHT", 4, 0)
    c:SetHeight(88)
    c.qual = Market.CreateQualRow(c, X0, ROW[3], LEFTW, function() return "UPGRADE" end, 1)
    c.topOnly = T.Button(c, "Nur Top-Deals", RW, 24)
    c.topOnly:SetPoint("TOPLEFT", X0 + CW - RW, ROW[3])
    c.topOnly:SetScript("OnClick", function()
        db.upTopOnly = not db.upTopOnly or nil
        ui.scroll:ScrollToTop()
        RefreshUI()
    end)
    T.Tooltip(c.topOnly, "Nur Top-Deals", "Zeigt nur die golden markierten Top-Deals: je Platz das stärkste "
        .. "Schnäppchen fast zum Händlerpreis. Nochmal klicken zeigt wieder alles.")
    T.Tooltip(c.level, "Stufe", "Für andere Klassen: gesucht werden Items bis zu dieser Stufe. "
        .. "Für deinen eigenen Charakter gilt immer deine aktuelle Stufe.")
    return c
end

---------------------------------------------------------------------------
-- Hauptfenster
---------------------------------------------------------------------------

local LOG_KINDS = {
    { id = "ALL", label = "Alle" }, { id = "SNIPE", label = "Snipes" }, { id = "VENDOR", label = "Vendor" },
    { id = "WATCH", label = "Merkliste" },
}
local LOG_PERIODS = {
    { id = "TODAY", label = "Heute" }, { id = "WEEK", label = "7 Tage" }, { id = "ALL", label = "Alles" },
}

local function CreateLogControls(f)
    local c = CreateFrame("Frame", nil, f)
    c:SetPoint("TOPLEFT", PAD, -128)
    c:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    c:SetHeight(34)
    T.Panel(c, C.panel)
    c.kinds, c.periods = {}, {}
    local x = 6
    for _, k in ipairs(LOG_KINDS) do
        local b = T.Button(c, k.label, 84, 24)
        b:SetPoint("LEFT", x, 0)
        b:SetScript("OnClick", function() db.logFilter.kind = k.id; ui.scroll:ScrollToTop(); RefreshUI() end)
        b.filterId = k.id
        if k.id == "WATCH" then
            T.Tooltip(b, "Merkliste", "Items mit Zielpreis. Strg+Klick auf ein Item in einer beliebigen Liste setzt es "
                .. "auf die Merkliste; nach jedem Markt-Scan meldet GoldFlip, wenn der Preis am Ziel ist.")
        end
        c.kinds[#c.kinds + 1] = b
        x = x + 88
    end
    x = x + 12
    for _, p in ipairs(LOG_PERIODS) do
        local b = T.Button(c, p.label, 76, 24)
        b:SetPoint("LEFT", x, 0)
        b:SetScript("OnClick", function() db.logFilter.period = p.id; ui.scroll:ScrollToTop(); RefreshUI() end)
        b.filterId = p.id
        c.periods[#c.periods + 1] = b
        x = x + 80
    end
    c.clear = T.Button(c, "Log leeren", 110, 24)
    c.clear:SetPoint("RIGHT", -6, 0)
    c.clear.label:SetTextColor(C.red[1], C.red[2], C.red[3])
    c.clear:SetScript("OnClick", function()
        if StaticPopup_Show then StaticPopup_Show("GOLDFLIP_CLEAR_LOG") end
    end)
    T.Tooltip(c.clear, "Log leeren", "Löscht alle Log-Einträge (mit Sicherheitsabfrage).")
    return c
end

---------------------------------------------------------------------------
-- Finanzen
---------------------------------------------------------------------------

local FIN_VIEWS = {
    { id = "OVERVIEW", label = "Übersicht" }, { id = "TX", label = "Transaktionen" }, { id = "PRICES", label = "Preise" },
    { id = "RHYTHM", label = "Rhythmus" },
}
local FIN_RANGES = { 7, 14, 30 }

local function CreateFinanceControls(f)
    local c = CreateFrame("Frame", nil, f)
    c:SetPoint("TOPLEFT", PAD, -128)
    c:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    c:SetHeight(34)
    T.Panel(c, C.panel)
    c.views, c.ranges = {}, {}
    local x = 6
    for _, v in ipairs(FIN_VIEWS) do
        local b = T.Button(c, v.label, 110, 24)
        b:SetPoint("LEFT", x, 0)
        b:SetScript("OnClick", function()
            db.finance.view = v.id
            ui.scroll:ScrollToTop()
            RefreshUI()
        end)
        b.viewId = v.id
        c.views[#c.views + 1] = b
        x = x + 114
    end
    for i = #FIN_RANGES, 1, -1 do
        local days = FIN_RANGES[i]
        local b = T.Button(c, days .. " Tage", 76, 24)
        b:SetPoint("RIGHT", -6 - (#FIN_RANGES - i) * 80, 0)
        b:SetScript("OnClick", function()
            db.finance.range = days
            RefreshUI()
        end)
        b.days = days
        c.ranges[#c.ranges + 1] = b
    end
    c.coverage = T.Button(c, "Scan-Abdeckung", 156, 24)
    c.coverage:SetPoint("RIGHT", -6, 0)
    c.coverage:SetScript("OnClick", function()
        db.finance.coverage = not db.finance.coverage
        RefreshUI()
    end)
    c.coverage:Hide()
    T.Tooltip(c.coverage, "Scan-Abdeckung", "Zeigt, zu welchen Wochentagen und Uhrzeiten du schon gescannt hast. "
        .. "Muster nach Tageszeit sind nur so gut wie die Abdeckung: Lücken zeigen, wann ein Scan noch fehlt.")
    T.Tooltip(c.ranges[#c.ranges], "Zeitraum",
        "Übersicht und Transaktionen: die letzten X Tage. Preise: Vergleich heute gegen vor X Tagen.")
    return c
end

local function CreateFinanceOverview(f)
    local o = CreateFrame("Frame", nil, f)
    o:SetPoint("TOPLEFT", PAD, -170)
    o:SetPoint("BOTTOMRIGHT", -PAD, 52)
    local cw = (FRAME_W - 2 * PAD - 18) / 4
    o.cards = {}
    local titles = { "Einnahmen", "Ausgaben", "Netto", "Flip-Gewinn" }
    for i, title in ipairs(titles) do
        local card = T.StatCard(o, title)
        card:SetSize(cw, 62)
        card:SetPoint("TOPLEFT", (i - 1) * (cw + 6), 0)
        o.cards[i] = card
    end
    T.Tooltip(o.cards[4], "Flip-Gewinn",
        "Gewinn aus Verkäufen, denen ein vorheriger AH-Kauf desselben Items zugeordnet werden konnte "
        .. "(zuerst gekauft, zuerst verkauft). Selbst gefarmte Items zählen hier nicht mit.")
    o.chart = T.Chart(o)
    o.chart:SetPoint("TOPLEFT", 0, -70)
    o.chart:SetPoint("BOTTOMRIGHT", 0, 0)
    o:Hide()
    return o
end

local function RefreshOverview()
    local o = ui.finOverview
    local days = db.finance.range
    local from = RangeStart(days)
    local st = ns.L.Compute(db, from, time())
    o.cards[1].value:SetText(Money(st.income))
    o.cards[1].sub:SetText(string.format("%d Verkäufe  ·  AH-Gebühr %s", st.sells, CompactGold(st.cut)))
    o.cards[2].value:SetText(Money(st.expense))
    o.cards[2].sub:SetText(string.format("%d Käufe", st.buys))
    o.cards[3].value:SetText(SignedMoney(st.net))
    o.cards[3].sub:SetText("Einnahmen minus Ausgaben")
    o.cards[4].value:SetText(SignedMoney(st.realized))
    o.cards[4].sub:SetText("aus zugeordneten Käufen")

    local bars, line, labels, keys = {}, {}, {}, {}
    local cum = 0
    for i = days - 1, 0, -1 do
        local t = time() - i * 86400
        local key = ns.L.DayKey(t)
        local v = st.byDay[key] or 0
        cum = cum + v
        bars[#bars + 1] = v
        line[#line + 1] = cum
        labels[#labels + 1] = date("%d.%m.", t)
        keys[#keys + 1] = { key = key, t = t }
    end
    o.chart.title:SetText("Gewinn pro Tag")
    o.chart.legend:SetText(T.Hex(C.green) .. "Plus|r  " .. T.Hex(C.red) .. "Minus|r  "
        .. T.Hex(C.accent) .. "Summe|r")
    o.chart:SetData({
        bars = bars, line = line, labels = labels, fmtY = CompactGold,
        emptyText = "Noch keine Transaktionen in diesem Zeitraum.\n"
            .. "Käufe und Verkäufe werden erfasst, sobald du den Briefkasten öffnest.",
        tip = function(i)
            local k = keys[i]
            return {
                { DayTitle(k.t) },
                { "Einnahmen", Money(st.byDayIn[k.key] or 0) },
                { "Ausgaben", Money(st.byDayOut[k.key] or 0) },
                { "Netto", SignedMoney(st.byDay[k.key] or 0) },
                { "Flip-Gewinn", SignedMoney(st.byDayFlip[k.key] or 0) },
                { "Summe bis hier", SignedMoney(line[i]) },
            }
        end,
    })
    -- leer, wenn es im Zeitraum gar nichts gab
    if st.buys + st.sells == 0 then o.chart:SetData({ bars = {}, emptyText = "Noch keine Transaktionen in diesem Zeitraum.\n"
        .. "Käufe und Verkäufe werden erfasst, sobald du den Briefkasten öffnest." }) end
    return st
end

local function RefreshPriceChart(list)
    local chart = ui.priceChart
    local sel
    for _, d in ipairs(list) do
        if d.key == db.finance.priceKey then sel = d break end
    end
    sel = sel or list[1]
    if not sel then
        chart.title:SetText("Preisverlauf")
        chart.legend:SetText("")
        chart:SetData({ line = {}, emptyText = "Noch keine Preisdaten. Jeder Markt-Scan speichert den Tagespreis." })
        return
    end
    local days = math.max(db.finance.range + 1, 8)
    local values, stamps = ns.L.PriceSeries(db, sel.key, days)
    local labels = {}
    for i, t in ipairs(stamps) do labels[i] = date("%d.%m.", t) end
    local name = DisplayName(sel) or ("Item #" .. tostring(sel.itemID))
    chart.title:SetText(name)
    local c = sel.change >= 0 and C.green or C.red
    chart.legend:SetText(string.format("vor %d Tagen %s  ->  heute %s  %s%+.0f %%|r",
        db.finance.range, CompactGold(sel.before), CompactGold(sel.price), T.Hex(c), sel.change))
    chart:SetData({
        line = values, labels = labels, fmtY = CompactGold, lineColor = C.accent,
        tip = function(i)
            return {
                { DayTitle(stamps[i]) },
                { "Günstigster Preis", values[i] and Money(values[i]) or "kein Scan" },
            }
        end,
    })
end

local function PctFmt(v) return string.format("%+.0f%%", v) end

local function RefreshSeasonCharts(list)
    local sel
    for _, d in ipairs(list) do
        if d.key == db.finance.seasonKey then sel = d break end
    end
    sel = sel or list[1]
    local hc, dc = ui.hourChart, ui.dayChart
    if not sel then
        hc.title:SetText("Nach Uhrzeit")
        hc.legend:SetText("")
        hc:SetData({ bars = {}, emptyText = "Noch keine Muster erkannt." })
        dc.title:SetText("Nach Wochentag")
        dc.legend:SetText("")
        dc:SetData({ bars = {}, emptyText = "" })
        return
    end
    local p = sel.profile
    local name = DisplayName(sel) or "?"
    hc.title:SetText(name)
    local nowTxt = p.nowPct and string.format("  ·  jetzt %s%+.0f %%|r",
        T.Hex(p.nowPct <= 0 and C.green or C.red), p.nowPct) or ""
    hc.legend:SetText(T.Hex(C.green) .. "billiger|r  " .. T.Hex(C.red) .. "teurer|r  "
        .. T.Hex(C.accent) .. "Angebot|r" .. nowTxt)
    local hourLabels = {}
    for h = 0, 23 do hourLabels[h + 1] = string.format("%02d", h) end
    local function tipFor(devs, qtys, buckets, label, unit)
        return function(i)
            local b = buckets[i]
            if not b then return { { label(i) }, { "Keine Daten", "" } } end
            return {
                { label(i) },
                { "Preis im Schnitt", Money(b.p) },
                { "Ggü. Durchschnitt", string.format("%+.0f %% (±%.0f %%)", devs[i], (math.exp(b.se or 0) - 1) * 100) },
                { "Angebot im Schnitt", string.format("%d Stück (%+.0f %%)", math.floor((b.q or 0) + 0.5), qtys[i]) },
                { "Verglichen", string.format("%d %s", b.n or 0, unit) },
                { "Bewertung", b.sig and "geprüft" or (b.tend and "erste Tendenz" or "im Rahmen der Schwankung") },
            }
        end
    end
    hc:SetData({
        bars = p.hourDev, line = p.hourQty, labels = hourLabels, fmtY = PctFmt,
        barPos = C.red, barNeg = C.green, lineColor = C.accent,
        emptyText = "Noch zu wenige Uhrzeiten gescannt.",
        tip = tipFor(p.hourDev, p.hourQty, p.hourBuckets, function(i) return string.format("%02d:00 - %02d:59 Uhr", i - 1, i - 1) end, "Tage"),
    })
    local dayLabels = {}
    for w = 0, 6 do dayLabels[w + 1] = ns.L.WEEKDAYS_SHORT[w] end
    dc.title:SetText("Nach Wochentag")
    dc.legend:SetText("")
    dc:SetData({
        bars = p.dayDev, line = p.dayQty, labels = dayLabels, fmtY = PctFmt,
        barPos = C.red, barNeg = C.green, lineColor = C.accent,
        emptyText = "Noch zu wenige Wochentage gescannt.",
        tip = tipFor(p.dayDev, p.dayQty, p.dayBuckets, function(i)
            local names = { "Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag" }
            return names[i]
        end, "Wochen"),
    })
end

local function CreateSortHeader(parent, text, key, anchorRight, justify)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(22)
    b.label = T.Text(b, 11, C.muted)
    b.label:SetText(string.upper(text))
    b.label:SetJustifyH(justify or "LEFT")
    b.label:SetAllPoints()
    b.key = key
    b.baseText = string.upper(text)
    b:SetScript("OnClick", function(self)
        local st = sortState[currentTab]
        if st and st.key == self.key then
            if st.asc == self.defaultAsc then
                st.asc = not st.asc
            else
                sortState[currentTab] = nil -- dritter Klick: zurück zur Standardsortierung
            end
        else
            sortState[currentTab] = { key = self.key, asc = self.defaultAsc }
        end
        RefreshUI()
    end)
    T.Tooltip(b, "Sortieren", "Klicken zum Sortieren, nochmal klicken kehrt die Richtung um, ein dritter Klick setzt zurück.")
    return b
end

local function CreateUI()
    local f = CreateFrame("Frame", "GoldFlipFrame", UIParent)
    f:SetSize(FRAME_W, FRAME_H)
    f:SetPoint("CENTER", -60, 0)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    T.Panel(f, C.bg)
    f:Hide()
    tinsert(UISpecialFrames, "GoldFlipFrame") -- ESC schließt

    -- Titelleiste (zum Verschieben)
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(40)
    T.Fill(bar, C.panel)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() f:StartMoving() end)
    bar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    local coin = bar:CreateTexture(nil, "ARTWORK")
    coin:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    coin:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    coin:SetSize(22, 22)
    coin:SetPoint("LEFT", PAD, 0)
    local title = T.Text(bar, 16, C.accent)
    title:SetPoint("LEFT", coin, "RIGHT", 8, 0)
    title:SetText("GoldFlip")
    local sub = T.Text(bar, 11, C.muted)
    sub:SetPoint("LEFT", title, "RIGHT", 8, -1)
    sub:SetText("Auktionshaus-Flips")

    f.close = T.CloseButton(bar, function() f:Hide() end)
    f.close:SetPoint("RIGHT", -6, 0)
    local gear = T.Button(bar, "Einstellungen", 120, 24)
    gear:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
    gear:SetScript("OnClick", ToggleSettings)
    f.gearBtn = gear
    local help = T.Button(bar, "?", 28, 24)
    help:SetPoint("RIGHT", gear, "LEFT", -6, 0)
    help:SetScript("OnClick", function() Market.StartTutorial() end)
    T.Tooltip(help, "Einführung", "Zeigt Schritt für Schritt, wie GoldFlip funktioniert (etwa 2 Minuten).")
    f.helpBtn = help
    local news = T.Button(bar, "Neu", 50, 24)
    news:SetPoint("RIGHT", help, "LEFT", -6, 0)
    news:SetScript("OnClick", function() Market.ToggleChangelog() end)
    T.Tooltip(news, "Was ist neu?", "Alle Änderungen nach Versionsnummer. Leuchtet, solange du die neuesten "
        .. "Änderungen noch nicht angesehen hast.")
    f.newsBtn = news
    f:SetScript("OnShow", function()
        Market.TutorialAutoStart()
        if Market.RefreshNewsButton then Market.RefreshNewsButton() end
    end)
    f:SetScript("OnHide", function() Market.StopTutorial(true) end)

    -- Tabs
    local tabBar = CreateFrame("Frame", nil, f)
    tabBar:SetPoint("TOPLEFT", 1, -41)
    tabBar:SetPoint("TOPRIGHT", -1, -41)
    tabBar:SetHeight(34)
    local tabLine = T.Line(tabBar)
    tabLine:SetPoint("BOTTOMLEFT"); tabLine:SetPoint("BOTTOMRIGHT")
    f.tabs = {}
    for i, t in ipairs(TABS) do
        local b = T.Tab(tabBar, 122)
        b:SetPoint("BOTTOMLEFT", PAD - 6 + (i - 1) * 124, 0)
        b:SetScript("OnClick", function() SelectTab(t.id) end)
        b.tab = t
        f.tabs[i] = b
    end
    local TAB_TIPS = {
        SNIPE = "Items deutlich unter ihrem üblichen Preis. Kaufen und teurer wieder einstellen.",
        VENDOR = "Items, die im AH billiger sind als beim Händler. Kaufen und direkt an den NPC verkaufen.",
        CRAFT = "Rezepte, bei denen das Endprodukt mehr bringt, als die Materialien im AH kosten.",
        UPGRADE = "Ausrüstung nahe am Händlerpreis, bewertet nach Klasse, Spec und Spielweise.",
        SELL = "Was du gekauft und noch nicht verkauft hast, mit Preisvorschlag, und deine eigenen Auktionen.",
        LOG = "Die profitabelsten Funde aus all deinen Scans, mit Zeitpunkt, und deine Merkliste.",
        FINANCE = "Echte Käufe und Verkäufe, Gewinn-Diagramme und wie sich Preise entwickelt haben.",
    }
    for _, b in ipairs(f.tabs) do T.Tooltip(b, b.tab.label, TAB_TIPS[b.tab.id]) end

    -- Werkzeugleiste: Scan, Status, Suche
    local btn = T.Button(f, "", 160, 30, "primary")
    btn:SetPoint("TOPLEFT", PAD, -86)
    btn.label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 13, "")
    btn:SetScript("OnClick", function()
        local mode = currentTab == "UPGRADE" and "UPGRADE" or "MARKET"
        if scan.paused and scan.pausedMode == mode then
            Market.ResumeScan()
        else
            StartScan(mode)
        end
    end)
    f.scanBtn = btn
    T.Tooltip(btn, "Scannen", "Markt: Kann der Client einen Komplett-Scan, holt GoldFlip alle Auktionen auf einmal "
        .. "(höchstens alle 15 Minuten, vom Server begrenzt) und erkennt Snipes sofort, auch ohne Preisverlauf. "
        .. "Sonst blättert der normale Scan das AH durch; Treffer erscheinen schon während des Scans.")

    local loopBtn = T.Button(f, "Dauerscan", 120, 30)
    loopBtn:SetPoint("LEFT", btn, "RIGHT", 4, 0)
    loopBtn:SetScript("OnClick", function() Market.ToggleLoop() end)
    T.Tooltip(loopBtn, "Dauerscan", "Scannt den Markt immer wieder, solange das Auktionshaus offen ist, mit einer "
        .. "Pause dazwischen (einstellbar). Neue Deals werden einmal gemeldet. Gekauft wird nie automatisch. "
        .. "Endet beim Schließen des Auktionshauses oder mit erneutem Klick.")
    f.loopBtn = loopBtn

    f.search = T.SearchBox(f, 200, "Item suchen ...", function(text)
        searchText = string.lower(text or "")
        if ui then ui.scroll:ScrollToTop(); RefreshUI() end
    end, 30)
    f.search:SetPoint("TOPRIGHT", -PAD, -86)

    local clearBtn = T.Button(f, "Leeren", 90, 30)
    clearBtn:SetPoint("RIGHT", f.search, "LEFT", -4, 0)
    clearBtn:SetScript("OnClick", function() Market.ClearResults() end)
    T.Tooltip(clearBtn, "Liste leeren", "Entfernt die aktuellen Scan-Ergebnisse dieser Liste (Snipes und Vendor "
        .. "gemeinsam, Upgrades getrennt) und bricht einen laufenden oder angehaltenen Scan ab. Preisverlauf, "
        .. "Rhythmus, Log und Finanzen bleiben erhalten.")
    f.clearBtn = clearBtn

    f.status = T.Text(f, 12, C.text)
    f.status:SetPoint("TOPLEFT", loopBtn, "TOPRIGHT", 12, -4)
    f.status:SetPoint("RIGHT", clearBtn, "LEFT", -12, 0)
    f.status:SetWordWrap(false)
    f.status:SetText("Bereit.")
    f.subStatus = T.Text(f, 11, C.muted)
    f.subStatus:SetPoint("TOPLEFT", f.status, "BOTTOMLEFT", 0, -3)
    f.subStatus:SetPoint("RIGHT", clearBtn, "LEFT", -12, 0)
    f.subStatus:SetWordWrap(false)
    f.activity = T.Activity(f, FRAME_W - 2 * PAD - (160 + 4 + 120) - (200 + 4 + 90) - 24)
    f.activity:SetPoint("BOTTOMLEFT", loopBtn, "BOTTOMRIGHT", 12, 0)

    f.upCtl = CreateUpgradeControls(f)
    f.logCtl = CreateLogControls(f)
    f.catCtl = Market.CreateCatControls(f)
    for _, v in pairs(VIEWS) do
        if v.create then v.ctl = v.create(f) end
    end
    f.finCtl = CreateFinanceControls(f)
    f.finOverview = CreateFinanceOverview(f)
    f.priceChart = T.Chart(f)
    f.priceChart:SetPoint("TOPLEFT", PAD, -170)
    f.priceChart:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    f.priceChart:SetHeight(144)
    f.priceChart:Hide()
    -- Rhythmus: links nach Uhrzeit, rechts nach Wochentag
    local avail = FRAME_W - 2 * PAD - 6
    f.hourChart = T.Chart(f)
    f.hourChart:SetPoint("TOPLEFT", PAD, -170)
    f.hourChart:SetSize(math.floor(avail * 0.66), 144)
    f.hourChart:Hide()
    f.dayChart = T.Chart(f)
    f.dayChart:SetPoint("TOPLEFT", f.hourChart, "TOPRIGHT", 6, 0)
    f.dayChart:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    f.dayChart:SetHeight(144)
    f.dayChart:Hide()
    f.coverage = Market.CreateCoverage(f)

    -- Spaltenköpfe (sortierbar)
    f.header = CreateFrame("Frame", nil, f)
    f.header:SetHeight(22)
    f.hName = CreateSortHeader(f.header, "Item", "name")
    f.hName:SetPoint("LEFT", 34, 0); f.hName:SetWidth(200)
    f.hName.defaultAsc = true
    f.hLevel = CreateSortHeader(f.header, "Itemlevel", "ilvl", true, "RIGHT")
    f.hLevel:SetPoint("RIGHT", f.header, "LEFT", COL_LEVEL_R, 0); f.hLevel:SetWidth(80)
    f.hLevel.defaultAsc = false
    f.hLevel:Hide()
    f.hPrice = CreateSortHeader(f.header, "AH-Preis", "price", true, "RIGHT")
    f.hPrice:SetPoint("RIGHT", f.header, "LEFT", COL_PRICE_R, 0); f.hPrice:SetWidth(100)
    f.hPrice.defaultAsc = true
    f.hRatio = CreateSortHeader(f.header, "x Händl.", "ratio", true, "RIGHT")
    f.hRatio:SetPoint("RIGHT", f.header, "LEFT", COL_RATIO_R, 0); f.hRatio:SetWidth(60)
    f.hRatio.defaultAsc = true
    f.hValue = CreateSortHeader(f.header, "Gewinn", "value", true, "RIGHT")
    f.hValue:SetPoint("RIGHT", f.header, "LEFT", COL_VALUE_R - 6, 0); f.hValue:SetWidth(100)
    f.hValue.defaultAsc = false
    local headLine = T.Line(f.header)
    headLine:SetPoint("BOTTOMLEFT"); headLine:SetPoint("BOTTOMRIGHT")

    -- Liste
    local sf = T.ScrollList(f, ROW_HEIGHT)
    f.scroll = sf
    sf.onScroll = function() Market.RenderRows() end -- beim Scrollen nur die Zeilen neu zeichnen
    f.content = sf.content
    f.rows = {}
    f.empty = T.Text(sf.content, 12, C.muted)
    f.empty:SetPoint("TOPLEFT", 8, -14)
    f.empty:SetWidth(FRAME_W - 2 * PAD - 30)
    f.empty:SetWordWrap(true)
    f.empty:SetSpacing(3)

    -- Fußleiste
    local foot = CreateFrame("Frame", nil, f)
    foot:SetPoint("BOTTOMLEFT", 1, 1)
    foot:SetPoint("BOTTOMRIGHT", -1, 1)
    foot:SetHeight(44)
    T.Fill(foot, C.panel)
    -- Zeile 1: Zusammenfassung; Zeile 2: Fortschritt (z. B. Zufallswerte) links, Bedienhinweis rechts
    f.summary = T.Text(foot, 11, C.text)
    f.summary:SetPoint("TOPLEFT", PAD, -7)
    f.status2 = T.Text(foot, 11, C.text)
    f.status2:SetPoint("BOTTOMLEFT", PAD, 7)
    f.hint = T.Text(foot, 11, C.muted)
    f.hint:SetPoint("BOTTOMRIGHT", -PAD, 7)
    f.hint:SetPoint("LEFT", f.status2, "RIGHT", 16, 0)
    f.hint:SetJustifyH("RIGHT")
    f.hint:SetWordWrap(false)
    -- Zeile 1 rechts: letzter Austausch mit der Gilde; Klick öffnet "Scans aus der Gilde"
    local gi = CreateFrame("Button", nil, foot)
    gi:SetPoint("TOPRIGHT", -PAD, -5)
    gi:SetSize(300, 16)
    gi.text = T.Text(gi, 11, C.muted)
    gi.text:SetPoint("RIGHT", 0, 0)
    gi.text:SetJustifyH("RIGHT")
    gi:SetScript("OnClick", function() if Market.ShowGuildWindow then Market.ShowGuildWindow() end end)
    gi:SetScript("OnEnter", function(self) if Market.GuildInfoTooltip then Market.GuildInfoTooltip(self) end end)
    gi:SetScript("OnLeave", function() GameTooltip:Hide() end)
    gi:Hide()
    f.guildInfo = gi
    f.foot = foot
    return f
end

-- Liste beginnt im Upgrade-Tab tiefer, weil dort die Auswahl-Leiste sitzt
local function LayoutList(upgradeTab, logTab, finView, view)
    local catTab = currentTab == "SNIPE" or currentTab == "VENDOR"
    local top = (upgradeTab and -224) or (catTab and -198) or ((logTab or view) and -170)
        or ((finView == "PRICES" or finView == "RHYTHM") and -322) or (finView and -170) or -132
    ui.header:ClearAllPoints()
    ui.header:SetPoint("TOPLEFT", PAD, top)
    ui.header:SetPoint("RIGHT", ui, "RIGHT", -PAD - 10, 0)
    ui.scroll:ClearAllPoints()
    ui.scroll:SetPoint("TOPLEFT", PAD, top - 24)
    ui.scroll:SetPoint("BOTTOMRIGHT", -PAD - 10, 52)
end

local HINTS = {
    SNIPE   = "Klick: im AH suchen  ·  Strg+Klick: Merkliste  ·  Rechtsklick: ignorieren",
    VENDOR  = "Klick: im AH suchen  ·  Strg+Klick: Merkliste  ·  Rechtsklick: ignorieren",
    UPGRADE = "Klick: im AH suchen  ·  Strg+Klick: Merkliste  ·  Rechtsklick: ignorieren",
    LOG     = "Klick: im AH suchen  ·  Strg+Klick: Merkliste  ·  Rechtsklick: aus dem Log entfernen",
    OVERVIEW = "Fahre über einen Tag für Details",
    TX      = "Klick: im AH suchen  ·  Rechtsklick: Eintrag löschen",
    PRICES  = "Klick: Verlauf anzeigen  ·  Shift+Klick: im AH suchen",
    RHYTHM  = "% = ggü. Durchschnittspreis  ·  Klick: Muster  ·  Shift+Klick: im AH suchen",
}

local EMPTY_TEXT = {
    SNIPE   = "Keine Snipes.\n\nSnipes brauchen Preisverlauf: Jedes Item muss in mindestens %d "
           .. "früheren Scans gesehen worden sein. Scanne regelmäßig, dann füllt sich die Liste.",
    VENDOR  = "Keine Vendor-Flips.\n\nAuktionshaus öffnen und \"Markt scannen\" klicken.",
    TX      = "Noch keine Transaktionen in diesem Zeitraum.\n\nKäufe und Verkäufe im Auktionshaus werden erfasst, "
           .. "sobald du den Briefkasten öffnest. Händlerverkäufe werden direkt beim Verkaufen erfasst.",
    RHYTHM  = "Noch kein Rhythmus erkennbar.\n\nFür Handwerksmaterialien und Verbrauchsgüter vergleicht GoldFlip die Preise "
           .. "verschiedener Uhrzeiten am selben Tag. Scanne an einem Tag zu 2 Uhrzeiten, und das an 3 Tagen. "
           .. "Ein Muster erscheint erst, wenn der Unterschied deutlich größer ist als die übliche Schwankung.",
    PRICES  = "Noch keine Vergleichsdaten.\n\nJeder Markt-Scan speichert den günstigsten Preis pro Item und Tag. "
           .. "Sobald es Scans von heute und von vor %d Tagen gibt, siehst du hier, was sich verändert hat.",
    LOG     = "Noch keine Einträge in diesem Zeitraum.\n\nJeder Markt-Scan trägt die gefundenen Snipes und "
           .. "Vendor-Flips hier ein. Pro Item wird der beste Fund gespeichert, dazu wie oft es auftauchte.",
}

local function UpgradeEmptyText()
    if not UpgradeScanMatches() then
        return "Noch keine Daten für diese Auswahl.\n\nKlicke \"Ausrüstung suchen\". "
            .. "Nach einem Wechsel von Klasse oder Stufe ist ein neuer Scan nötig, "
            .. "Spec und Spielweise kannst du ohne neuen Scan umschalten."
    end
    if IsOwnClass() then
        return "Nichts gefunden, das besser ist als deine Ausrüstung.\n\n"
            .. "Probier einen höheren Faktor oder eine kleinere Mindestverbesserung in den Einstellungen."
    end
    return "Nichts Passendes gefunden.\n\nProbier einen höheren Faktor in den Einstellungen."
end

local function RefreshUpgradeControls()
    local c = ui.upCtl
    local u = db.upgrade
    local cls = ns.CLASSES[u.class]
    local spec = FindSpec(u.class, u.spec)
    local own = IsOwnClass()
    c.class.text:SetText(string.format("|c%s%s|r", cls.color, cls.name))
    c.spec.text:SetText(spec.name .. (spec.tank and (T.Hex(C.muted) .. "  Tank|r") or ""))
    c.spec:SetEnabledState(#cls.specs > 1)
    if own then
        c.level.text:SetText("Stufe " .. PlayerLevel() .. T.Hex(C.muted) .. "  (du)|r")
        c.level:SetEnabledState(false)
        c.me:SetActive(true)
    else
        c.level.text:SetText(string.format("Stufe %d", u.level))
        c.level:SetEnabledState(true)
        c.me:SetActive(false)
    end
    for _, b in ipairs(c.profiles) do
        b:SetActive(b.profile.id == u.profile)
    end
    local p = Market.FightProfile(TargetLevel(), own)
    local short = p.detected and ({ green = "grün", yellow = "gelb", orange = "orange", boss = "Bosse" })[p.top] or nil
    local col = ({ green = "ff40d040", yellow = "ffffd100", orange = "ffff8020", boss = "ffff4040" })[p.top or "yellow"]
    c.target.text:SetText((p.endgame and "Endgame" or "Leveln")
        .. (short and (": |c" .. col .. short .. "|r") or (T.Hex(C.muted) .. " (lernt noch)|r")))
end


-- Sichtbare Einträge: Suchfilter und vom Nutzer gewählte Sortierung
local function ItemName(d)
    return (DisplayName(d))
end

local function SortValue(d, key)
    if key == "name" then return string.lower(ItemName(d) or "") end
    if key == "ilvl" then return d.ilvl or 0 end
    if d.viewRow then return VIEWS[d.viewRow].sortValue(d, key) end
    if d.seasonRow then
        if key == "price" then return d.buyPct end
        if key == "ratio" then return d.spread end
        return d.sellPct
    end
    if d.priceRow then
        if key == "price" then return d.price end
        if key == "ratio" then return d.change end
        return d.before
    end
    if d.amount then -- Transaktion
        if key == "price" then return d.amount end
        if key == "ratio" then return d.t end
        return d.profit or -math.huge
    end
    if key == "price" then return d.price end
    if key == "ratio" then return d.logId and (d.time or 0) or (d.ratio or 0) end
    if d.kind == "UPGRADE" then return d.rank or 0 end
    return d.profit or 0
end

local function IsToday(t)
    return date("%Y%m%d", t) == date("%Y%m%d")
end

local function LogEntries()
    local f = db.logFilter
    local now = time()
    local out = {}
    for _, e in pairs(db.log) do
        local okKind = f.kind == "ALL" or e.kind == f.kind
        local t = e.time or 0
        local okTime = f.period == "ALL"
            or (f.period == "TODAY" and IsToday(t))
            or (f.period == "WEEK" and now - t <= 7 * 86400)
        if okKind and okTime then out[#out + 1] = e end
    end
    return out
end

local function FormatTime(t)
    if not t then return "" end
    if IsToday(t) then return date("%H:%M", t) end
    return date("%d.%m.", t)
end

-- Anzahl Transaktionen ohne ausgeschlossene Händlerverkäufe
local function CountFinance()
    local n = 0
    for _, e in ipairs(db.ledger) do if not e.excluded then n = n + 1 end end
    return n
end

local function TxEntries()
    local from = RangeStart(db.finance.range)
    ns.L.Compute(db, 0, 0) -- ordnet Käufe zu, damit jede Zeile ihren Flip-Gewinn kennt
    local out = {}
    for _, e in ipairs(db.ledger) do
        -- Händlerverkäufe ohne zugeordneten AH-Kauf sind kein Flip und bleiben draußen
        if e.t >= from and not e.excluded then out[#out + 1] = e end
    end
    return out
end

local function FinanceSource()
    local v = db.finance.view
    if v == "TX" then return TxEntries() end
    if v == "PRICES" then return ns.L.PriceChanges(db, db.finance.range, 100) end
    if v == "RHYTHM" then return ns.L.SeasonRows(db) end
    return {}
end

local function SortKey(d) return d.key or tostring(d.id or "") end

local function VisibleDeals()
    local av = Market.View()
    local src = (av and av.rows()) or (currentTab == "LOG" and LogEntries())
        or (currentTab == "FINANCE" and FinanceSource()) or deals[currentTab]
    local list = {}
    local cats = (currentTab == "SNIPE" or currentTab == "VENDOR") and db.catFilter[currentTab]
    if cats and not next(cats) then cats = nil end
    local quals = db.qualFilter[currentTab]
    if quals and not next(quals) then quals = nil end
    local topOnly = currentTab == "UPGRADE" and db.upTopOnly and db.settings.topDeals ~= false
    for _, d in ipairs(src) do
        if topOnly and not d.top then
            -- nur Top-Deals gewünscht
        elseif cats and not cats[Market.Category(d.itemID)] then
            -- nicht in den gewählten Kategorien
        elseif quals and not quals[Market.Quality(d.itemID) or -1] then
            -- andere Seltenheit
        elseif searchText == "" then
            list[#list + 1] = d
        else
            local name = ItemName(d)
            if name and string.find(string.lower(name), searchText, 1, true) then
                list[#list + 1] = d
            end
        end
    end
    local st = sortState[currentTab]
    if st then
        table.sort(list, function(a, b)
            local va, vb = SortValue(a, st.key), SortValue(b, st.key)
            if va == vb then return SortKey(a) < SortKey(b) end
            if st.asc then return va < vb end
            return va > vb
        end)
    elseif av then
        table.sort(list, av.sort)
    elseif currentTab == "FINANCE" and db.finance.view == "TX" then
        table.sort(list, function(a, b)
            if a.t ~= b.t then return a.t > b.t end
            return a.id > b.id
        end)
    elseif currentTab == "FINANCE" and db.finance.view == "RHYTHM" then
        table.sort(list, function(a, b)
            if (a.preliminary or false) ~= (b.preliminary or false) then return not a.preliminary end
            if a.spread ~= b.spread then return a.spread > b.spread end
            return a.key < b.key
        end)
    elseif currentTab == "FINANCE" then
        table.sort(list, function(a, b)
            if a.change ~= b.change then return a.change > b.change end
            return a.key < b.key
        end)
    elseif currentTab == "LOG" then
        table.sort(list, function(a, b)
            if a.profit ~= b.profit then return a.profit > b.profit end
            return a.key < b.key
        end)
    end
    -- Top-Deals nach oben (Reihenfolge innerhalb beider Gruppen bleibt wie sortiert)
    if currentTab == "UPGRADE" and db.settings.topFirst ~= false and db.settings.topDeals ~= false then
        local tops, rest = {}, {}
        for _, d in ipairs(list) do
            if d.top then tops[#tops + 1] = d else rest[#rest + 1] = d end
        end
        if #tops > 0 then
            for _, d in ipairs(rest) do tops[#tops + 1] = d end
            list = tops
        end
    end
    return list, #src
end

local function Summary(list)
    local n = #list
    if n == 0 then return "" end
    local av = Market.View()
    if av then return av.summary(list) end
    if currentTab == "FINANCE" and db.finance.view == "TX" then
        local net = 0
        for _, e in ipairs(list) do
            local a = e.effAmount or e.amount
            net = net + ((e.kind == "BUY") and -a or a)
        end
        return string.format("%d Transaktionen  ·  Netto %s", n, SignedMoney(net))
    elseif currentTab == "FINANCE" and db.finance.view == "RHYTHM" then
        local best, early = nil, 0
        for _, d in ipairs(list) do
            if d.preliminary then
                early = early + 1
            elseif not best or d.spread > best.spread then
                best = d
            end
        end
        local isFile = ns.L.RhythmInfo()
        local where = isFile and (T.Hex(C.muted) .. "eigene Datei|r")
            or (T.Hex(C.orange) .. "Hauptdatei (GoldFlip_Rhythmus fehlt)|r")
        return string.format("%d Items mit Muster%s%s  ·  Ablage: %s", n,
            early > 0 and string.format(" (%d davon Tendenz)", early) or "",
            best and string.format("  ·  größter Unterschied %d %% (%s)", math.floor(best.spread + 0.5),
                DisplayName(best) or "?") or "", where)
    elseif currentTab == "FINANCE" then
        local up, down = 0, 0
        for _, d in ipairs(list) do if d.change > 0 then up = up + 1 elseif d.change < 0 then down = down + 1 end end
        return string.format("%d Items  ·  %s%d teurer|r  ·  %s%d günstiger|r", n,
            T.Hex(C.green), up, T.Hex(C.red), down)
    end
    if currentTab == "UPGRADE" then
        local cheapest = list[1].price
        for _, d in ipairs(list) do if d.price < cheapest then cheapest = d.price end end
        local tops = 0
        for _, d in ipairs(list) do if d.top then tops = tops + 1 end end
        return string.format("%d %s  ·  günstigstes ab %s%s", n, n == 1 and "Treffer" or "Treffer", Money(cheapest),
            tops > 0 and string.format("  ·  %s%d Top-Deal%s|r", T.Hex(C.yellow), tops, tops == 1 and "" or "s") or "")
    end
    local total, best = 0, 0
    for _, d in ipairs(list) do
        total = total + d.profit
        if d.profit > best then best = d.profit end
    end
    local out = string.format("%d %s  ·  bester %s  ·  zusammen %s", n,
        currentTab == "LOG" and "Einträge" or "Deals", Money(best), Money(total))
    if currentTab == "SNIPE" or currentTab == "VENDOR" then
        local _, free = BudgetState()
        if free then out = out .. "  ·  Budget frei " .. Money(math.max(0, free)) end
    end
    return out
end

local function UpdateHeaders(up, log, finView, view)
    local st = sortState[currentTab]
    local vp, vr, vv
    if view then vp, vr, vv = view.headers() end
    for _, h in ipairs({ ui.hName, ui.hLevel, ui.hPrice, ui.hRatio, ui.hValue }) do
        local text = h.baseText
        if h == ui.hValue then text = up and (IsOwnClass() and "VERBESSERUNG" or "WERTUNG") or "GEWINN" end
        if h == ui.hRatio and log then text = "ZEIT" end
        if view then
            if h == ui.hPrice then text = vp elseif h == ui.hRatio then text = vr
            elseif h == ui.hValue then text = vv end
        end
        if finView == "TX" then
            if h == ui.hPrice then text = "BETRAG" elseif h == ui.hRatio then text = "ZEIT"
            elseif h == ui.hValue then text = "FLIP-GEWINN" end
        elseif finView == "PRICES" then
            if h == ui.hPrice then text = "HEUTE" elseif h == ui.hRatio then text = "ÄNDERUNG"
            elseif h == ui.hValue then text = "VOR " .. db.finance.range .. " TAGEN" end
        elseif finView == "RHYTHM" then
            if h == ui.hPrice then text = "GÜNSTIG UM" elseif h == ui.hRatio then text = "UNTERSCHIED"
            elseif h == ui.hValue then text = "TEUER UM" end
        end
        if st and st.key == h.key then
            h.label:SetText(text .. (st.asc and " ^" or " v"))
            h.label:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
        else
            h.label:SetText(text)
            h.label:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
        end
    end
    if up or log or finView or view then ui.hRatio:Show() else ui.hRatio:Hide() end
    if up then ui.hLevel:Show() else ui.hLevel:Hide() end
end

do -- Marktpreise, eigene Auktionen, Ansichten Verkaufen und Handwerk
---------------------------------------------------------------------------
-- Marktpreise nachschlagen (aktueller Scan, sonst letzte Tagespreise)
---------------------------------------------------------------------------

local marketIdx = {}
function Market.Index()
    local today = ns.L.Day()
    if marketIdx.src == lastScan.MARKET and marketIdx.n == #lastScan.MARKET and marketIdx.day == today
        and marketIdx.realm == db.realmKey then
        return marketIdx
    end
    local byKey, byName, byID = {}, {}, {}
    for key, h in pairs(db.daily) do
        local p, day = ns.L.PriceOn(h, today, 6)
        if p then byKey[key] = { price = p, fresh = (day == today) } end
    end
    for _, e in ipairs(lastScan.MARKET) do
        byKey[e.key] = { price = e.price, qty = e.qty, fresh = true, live = true }
    end
    -- Namen für alle Items nachzuschlagen ist teuer; nur bei Bedarf (erster Zugriff)
    setmetatable(byName, { __index = function(t, k)
        setmetatable(t, nil)
        for key in pairs(byKey) do
            local name = DisplayName({ key = key, itemID = tonumber(string.match(key, "^(%d+)")) })
            if name then rawset(t, string.lower(name), key) end
        end
        return rawget(t, k)
    end })
    for key, m in pairs(byKey) do
        local id = tonumber(string.match(key, "^(%d+)"))
        if id and KeySuffix(key) == 0 then
            local cur = byID[id]
            if not cur or m.price < byKey[cur].price then byID[id] = key end
        end
    end
    marketIdx = { src = lastScan.MARKET, n = #lastScan.MARKET, day = today, realm = db.realmKey,
                  byKey = byKey, byName = byName, byID = byID }
    return marketIdx
end

function Market.PriceOfItem(itemID)
    local idx = Market.Index()
    local key = itemID and idx.byID[itemID]
    return key and idx.byKey[key].price or nil, key
end

---------------------------------------------------------------------------
-- Eigene Auktionen und Unterboten-Warnung
---------------------------------------------------------------------------

local ownedAuctions, ownedLoaded, undercutWarned = {}, false, {}

function Market.ReadOwned()
    local A = C_AuctionHouse
    if not (A and A.GetNumOwnedAuctions and A.GetOwnedAuctionInfo) then return end
    local list = {}
    local okN, n = pcall(A.GetNumOwnedAuctions)
    for i = 1, (okN and type(n) == "number") and n or 0 do
        local ok, a = pcall(A.GetOwnedAuctionInfo, i)
        -- status 0 = aktiv (1 = verkauft, wartet auf Post)
        if ok and type(a) == "table" and a.itemKey and (a.status == nil or a.status == 0)
            and (a.buyoutAmount or 0) > 0 then
            local key = ItemKeyString(a.itemKey)
            local qty = math.max(1, a.quantity or 1)
            local commodity = false
            if A.GetItemKeyInfo then
                local okI, info = pcall(A.GetItemKeyInfo, a.itemKey)
                commodity = okI and type(info) == "table" and info.isCommodity or false
            end
            -- Massenware: Preis pro Stück; sonst Sofortkauf für den ganzen Stapel
            local unit = commodity and a.buyoutAmount or (a.buyoutAmount / qty)
            local name = (a.itemLink and string.match(a.itemLink, "%[(.-)%]"))
                or DisplayName({ key = key, itemID = a.itemKey.itemID })
            list[#list + 1] = { auctionID = a.auctionID, key = key, itemID = a.itemKey.itemID, name = name,
                                unit = unit, quantity = qty, timeLeft = a.timeLeftSeconds }
        end
    end
    ownedAuctions, ownedLoaded = list, true
end

-- Prüft eigene Auktionen gegen die aktuellen Preise; meldet neue Unterbietungen
function Market.CheckUndercuts(alert)
    if not ownedLoaded then return 0 end
    local idx = Market.Index()
    local n, newOnes = 0, 0
    for _, a in ipairs(ownedAuctions) do
        local m = idx.byKey[a.key]
        if m and (m.live or m.fresh) and m.price < a.unit then
            n = n + 1
            local id = tostring(a.auctionID) .. ":" .. m.price
            if alert and db.settings.undercutWarn and not undercutWarned[id] then
                undercutWarned[id] = true
                newOnes = newOnes + 1
                Print(string.format("|cffff6060Unterboten:|r %s  -  du: %s, günstigstes: %s",
                    a.name or "?", Money(a.unit), Money(m.price)))
            end
        end
    end
    if newOnes > 0 and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
        pcall(PlaySound, SOUNDKIT.RAID_WARNING)
    end
    return n
end

local ownedQueryPending = false
function Market.QueryOwned()
    if not ahOpen or not (C_AuctionHouse and C_AuctionHouse.QueryOwnedAuctions) then return false end
    if ownedQueryPending then return true end
    ownedQueryPending = true
    local tries = 0
    local function attempt()
        tries = tries + 1
        if not ahOpen then ownedQueryPending = false return end
        if scan.active or not C_AuctionHouse.IsThrottledMessageSystemReady() then
            if tries < 40 then C_Timer.After(0.5, attempt) else ownedQueryPending = false end
            return
        end
        ownedQueryPending = false
        pcall(C_AuctionHouse.QueryOwnedAuctions, {})
    end
    attempt()
    return true
end

local function OwnedCount(matchKey)
    local n = 0
    for _, a in ipairs(ownedAuctions) do
        if a.name and string.lower(a.name) == matchKey then n = n + a.quantity end
    end
    return n
end

---------------------------------------------------------------------------
-- Ansicht: Verkaufen (Bestand mit Preisvorschlag, eigene Auktionen)
---------------------------------------------------------------------------

local function StockRows()
    local idx = Market.Index()
    local s = db.settings
    local stock = ns.L.OpenStockDetail(db)
    for _, r in ipairs(stock) do
        r.viewRow = "SELL"
        -- über die Item-ID ist es billig; nur Varianten mit Namenszusatz brauchen die Namensliste
        local base = r.itemID and GetInfo(r.itemID)
        local variant = type(r.matchKey) == "string" and (not base or string.lower(base) ~= r.matchKey)
        local key = (type(r.matchKey) == "number" and idx.byID[r.matchKey])
            or (not variant and r.itemID and idx.byID[r.itemID])
            or (type(r.matchKey) == "string" and idx.byName[r.matchKey])
            or (r.itemID and idx.byID[r.itemID])
        r.key = key
        r.itemID = r.itemID or (key and tonumber(string.match(key, "^(%d+)")))
        local m = key and idx.byKey[key]
        local h = key and db.history[key]
        r.median = (h and #h > 0) and Median(h) or nil
        r.cur, r.curLive = m and m.price, m and m.live
        local _, _, _, vendor = GetInfo(r.itemID or 0)
        r.deposit = r.itemID and Deposit(r.itemID, vendor) or 0
        local base = r.median or r.cur
        local floor = (r.unit + r.deposit) / (1 - s.ahCut)
        r.atFloor = false
        if not base then
            r.suggest, r.note = nil, "Keine Marktdaten. Scanne einmal den Markt."
        elseif r.cur and r.cur >= base * 0.9 then
            r.suggest, r.note = math.max(1, r.cur - 1), "Knapp unter dem günstigsten Angebot."
        elseif r.cur then
            r.suggest, r.note = base, "Der Markt ist gerade billig. Zum üblichen Preis einstellen oder abwarten."
        else
            r.suggest, r.note = base, "Üblicher Preis aus deinen Scans."
        end
        if r.suggest and r.suggest < floor then
            r.suggest = math.ceil(floor)
            r.note = "Darunter wäre es Verlust. Zum Mindestpreis einstellen und Geduld haben."
            r.atFloor = true
        end
        r.profit = r.suggest and (r.suggest * (1 - s.ahCut) - r.deposit - r.unit) * r.count or nil
        local p = key and ns.L.SeasonProfile(db, key)
        r.bestTime, r.bestPct, r.nowPct = nil, nil, nil
        if p and (p.sellHour or p.sellDay) then
            r.bestTime, r.bestPct, r.nowPct = ns.L.TimeLabel(p.sellDay, p.sellHour), p.sellPct, p.nowPct
        end
        r.listed = type(r.matchKey) == "string" and OwnedCount(r.matchKey) or 0
    end
    return stock
end

local function OwnRows()
    local idx = Market.Index()
    local out = {}
    for _, a in ipairs(ownedAuctions) do
        local m = idx.byKey[a.key]
        local cur = m and m.price
        out[#out + 1] = {
            viewRow = "SELL", ownRow = true, key = a.key, itemID = a.itemID, name = a.name, id = a.auctionID,
            unit = a.unit, count = a.quantity, cur = cur, curLive = m and m.live, timeLeft = a.timeLeft,
            undercut = (cur and (m.live or m.fresh) and cur < a.unit) and true or false,
        }
    end
    return out
end

local SELL_VIEWS = { { id = "STOCK", label = "Bestand" }, { id = "OWN", label = "Meine Auktionen" } }

VIEWS.SELL = {
    sub = "Gekauftes zum besten Preis wieder verkaufen",
    create = function(f)
        local c = CreateFrame("Frame", nil, f)
        c:SetPoint("TOPLEFT", PAD, -128)
        c:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
        c:SetHeight(34)
        T.Panel(c, C.panel)
        c.views = {}
        for i, v in ipairs(SELL_VIEWS) do
            local b = T.Button(c, v.label, 140, 24)
            b:SetPoint("LEFT", 6 + (i - 1) * 144, 0) -- 4 px Abstand
            b:SetScript("OnClick", function() db.sellView = v.id; ui.scroll:ScrollToTop(); RefreshUI() end)
            b.viewId = v.id
            c.views[i] = b
        end
        c.check = T.Button(c, "Auktionen prüfen", 156, 24)
        c.check:SetPoint("RIGHT", -6, 0)
        c.check:SetScript("OnClick", function()
            db.sellView = "OWN"
            if Market.QueryOwned() then SetStatus("Frage deine Auktionen ab ...") end
            RefreshUI()
        end)
        T.Tooltip(c.check, "Auktionen prüfen", "Holt deine aktiven Auktionen und vergleicht sie mit den aktuellen Preisen. "
            .. "Für frische Preise vorher den Markt scannen.")
        return c
    end,
    refreshCtl = function(c)
        local v = db.sellView or "STOCK"
        for _, b in ipairs(c.views) do b:SetActive(b.viewId == v) end
        if ahOpen then c.check:Enable() else c.check:Disable() end
    end,
    count = function()
        local stock = ns.L.OpenStockDetail(db)
        return #stock + Market.CheckUndercuts(false)
    end,
    rows = function()
        if (db.sellView or "STOCK") == "OWN" then return OwnRows() end
        return StockRows()
    end,
    sort = function(a, b)
        if a.ownRow then
            if a.undercut ~= b.undercut then return a.undercut end
            return (a.name or "") < (b.name or "")
        end
        return (a.profit or -math.huge) > (b.profit or -math.huge)
    end,
    sortValue = function(d, key)
        if d.ownRow then
            if key == "price" then return d.unit end
            if key == "ratio" then return d.undercut and 1 or 0 end
            return d.cur or 0
        end
        if key == "price" then return d.suggest or 0 end
        if key == "ratio" then return d.bestPct or 0 end
        return d.profit or -math.huge
    end,
    headers = function()
        if (db.sellView or "STOCK") == "OWN" then return "DEIN PREIS", "STATUS", "GÜNSTIGSTES" end
        return "VORSCHLAG", "WANN", "ERW. GEWINN"
    end,
    hint = function()
        if (db.sellView or "STOCK") == "OWN" then return "Klick: im AH suchen" end
        return "Klick: im AH suchen  ·  Rechtsklick: selbst genutzt  ·  Preise pro Stück"
    end,
    accent = function(d)
        if d.ownRow then return d.undercut and C.red or C.green end
        return d.atFloor and C.orange or C.purple
    end,
    render = function(row, d, text)
        if (d.count or 1) > 1 then text = text .. T.Hex(C.muted) .. "  x" .. d.count .. "|r" end
        if not d.ownRow and (d.listed or 0) > 0 then
            text = text .. T.Hex(C.muted) .. "  (" .. d.listed .. " eingestellt)|r"
        end
        row.name:SetText(text)
        row.ratio:Show()
        if d.ownRow then
            row.price:SetText(Money(d.unit))
            if d.undercut then
                row.ratio:SetText(T.Hex(C.red) .. "unterboten|r")
            elseif d.cur then
                row.ratio:SetText(T.Hex(C.green) .. "günstigstes|r")
            else
                row.ratio:SetText(T.Hex(C.muted) .. "?|r")
            end
            row.value:SetText(d.cur and Money(d.cur) or (T.Hex(C.muted) .. "-|r"))
        else
            row.price:SetText(d.suggest and Money(d.suggest) or (T.Hex(C.muted) .. "-|r"))
            row.ratio:SetText(T.Hex(C.muted) .. (d.bestTime or "jederzeit") .. "|r")
            row.value:SetText(d.profit and SignedMoney(d.profit) or (T.Hex(C.muted) .. "-|r"))
        end
    end,
    tooltip = function(row, d)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        if d.itemID then SetTooltipItem(d); GameTooltip:AddLine(" ") else GameTooltip:AddLine(d.name or "?", 1, 1, 1) end
        if d.ownRow then
            GameTooltip:AddDoubleLine("Dein Preis pro Stück:", Money(d.unit), 1, 1, 1)
            GameTooltip:AddDoubleLine("Menge:", tostring(d.count), 1, 1, 1)
            GameTooltip:AddDoubleLine("Günstigstes Angebot:", d.cur and Money(d.cur) or "unbekannt", 1, 1, 1)
            if d.timeLeft then
                GameTooltip:AddDoubleLine("Restlaufzeit:", string.format("%.0f Std.", d.timeLeft / 3600), 1, 1, 1)
            end
            if d.undercut then
                GameTooltip:AddLine("Jemand bietet günstiger an. Abbrechen und knapp darunter neu einstellen "
                    .. "lohnt sich meist, wenn die Einstellgebühr klein ist.", 1, 0.5, 0.5, true)
            end
            if d.cur and not d.curLive then
                GameTooltip:AddLine("Preis aus einem früheren Scan; für den aktuellen Stand den Markt scannen.", 0.6, 0.6, 0.6, true)
            end
        else
            GameTooltip:AddDoubleLine("Im Bestand:", tostring(d.count), 1, 1, 1)
            GameTooltip:AddDoubleLine("Einkauf pro Stück:", Money(d.unit), 1, 1, 1)
            if d.since then GameTooltip:AddDoubleLine("Gekauft:", date("%d.%m. %H:%M", d.since), 1, 1, 1) end
            GameTooltip:AddDoubleLine("Üblicher Preis:", d.median and Money(d.median) or "unbekannt", 1, 1, 1)
            GameTooltip:AddDoubleLine("Günstigstes Angebot:", d.cur and (Money(d.cur) .. (d.curLive and "" or " (älter)"))
                or "unbekannt", 1, 1, 1)
            if d.deposit > 0 then GameTooltip:AddDoubleLine("Einstellgebühr:", Money(d.deposit), 1, 1, 1) end
            if d.suggest then
                GameTooltip:AddDoubleLine("Vorschlag pro Stück:", Money(d.suggest), 1, 1, 1, C.purple[1], C.purple[2], C.purple[3])
                GameTooltip:AddDoubleLine("Erwarteter Gewinn:", SignedMoney(d.profit), 1, 1, 1)
            end
            GameTooltip:AddLine(d.note, 0.8, 0.8, 0.8, true)
            if d.bestTime then
                GameTooltip:AddDoubleLine("Beste Zeit zum Verkaufen:", string.format("%s (%+.0f %%)", d.bestTime, d.bestPct),
                    1, 1, 1, C.green[1], C.green[2], C.green[3])
                if d.nowPct then
                    GameTooltip:AddDoubleLine("Jetzt:", string.format("%+.0f %% ggü. Schnitt", d.nowPct), 1, 1, 1)
                end
            end
            if (d.listed or 0) > 0 then
                GameTooltip:AddLine(string.format("%d Stück davon sind schon eingestellt.", d.listed), 0.7, 0.7, 0.7)
            end
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Klick: im Auktionshaus suchen", 0.5, 0.8, 1)
        if not d.ownRow then
            GameTooltip:AddLine("Rechtsklick: selbst genutzt (aus dem Bestand nehmen)", 0.5, 0.8, 1)
        end
        GameTooltip:Show()
    end,
    click = function(d, button)
        if button == "LeftButton" then
            SearchInAH(d)
        elseif button == "RightButton" and d.stockRow then
            -- z. B. selbst getragen oder verbraucht: nicht mehr zum Verkaufen vorschlagen
            GameTooltip:Hide()
            ns.L.AddUse(db, d.itemID, d.name, d.count, "manual")
            Print(string.format("%s%s aus dem Bestand genommen (selbst genutzt). Rückgängig: Finanzen > "
                .. "Transaktionen, Rechtsklick auf den Eintrag.", d.name or "?", d.count > 1 and (" x" .. d.count) or ""))
            RefreshUI()
        end
    end,
    summary = function(list)
        if (db.sellView or "STOCK") == "OWN" then
            local u = 0
            for _, d in ipairs(list) do if d.undercut then u = u + 1 end end
            return string.format("%d Auktionen  ·  %s%d unterboten|r", #list, T.Hex(u > 0 and C.red or C.muted), u)
        end
        local capital, profit = 0, 0
        for _, d in ipairs(list) do capital = capital + d.cost; profit = profit + (d.profit or 0) end
        local out = string.format("%d Items  ·  gebunden %s  ·  erwartet %s", #list, Money(capital), SignedMoney(profit))
        local _, free = BudgetState()
        if free then out = out .. "  ·  Budget frei " .. Money(math.max(0, free)) end
        return out
    end,
    empty = function()
        if (db.sellView or "STOCK") == "OWN" then
            if not ownedLoaded then
                return "Noch nicht abgefragt.\n\nÖffne das Auktionshaus und klicke \"Auktionen prüfen\". "
                    .. "Mit eingeschalteter Unterboten-Warnung passiert das beim Öffnen automatisch."
            end
            return "Keine aktiven Auktionen."
        end
        return "Kein offener Bestand.\n\nHier erscheinen Items, die du im Auktionshaus gekauft und noch nicht "
            .. "wieder verkauft hast. Käufe werden erfasst, sobald du den Briefkasten öffnest."
    end,
}

---------------------------------------------------------------------------
-- Ansicht: Handwerk (Materialkosten gegen Produktwert)
---------------------------------------------------------------------------

local function MyCharKey()
    return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
end

local function CharList(chars)
    local out = {}
    for who in pairs(chars or {}) do out[#out + 1] = (string.match(who, "^(.-)%-") or who) end
    table.sort(out)
    return table.concat(out, ", ")
end

-- Materialpreis: günstigster von AH und Händler (Händlerware merkt sich GoldFlip beim Händlerbesuch)
local function ReagentPrice(id)
    local ah = Market.PriceOfItem(id)
    local vendor = db.vendorBuy and db.vendorBuy[id]
    if ah and vendor then
        if vendor <= ah then return vendor, "vendor" end
        return ah, "ah"
    end
    if vendor then return vendor, "vendor" end
    if ah then return ah, "ah" end
    return nil, nil
end

local DIFF_COLORS = { [0] = { 1, 0.5, 0.25 }, [1] = { 1, 1, 0 }, [2] = { 0.25, 0.75, 0.25 } }
local DIFF_LABELS = { [0] = "Skillpunkt sicher", [1] = "Skillpunkt möglich", [2] = "Skillpunkt selten" }

local function CraftFilter()
    if type(db.craft) ~= "table" then db.craft = {} end
    return db.craft
end

-- Alle Berufe, für die Rezepte erfasst sind (für die Auswahl)
function Market.CraftProfessions()
    local seen, out = {}, {}
    for _, r in pairs(db.recipes or {}) do
        local p = r.prof or "Unbekannt"
        if not seen[p] then seen[p] = true; out[#out + 1] = p end
    end
    table.sort(out)
    return out
end

-- Rezept-Items im AH ("Muster: Runenstoffhose"), nach Rezeptname
local recipeItemIdx = { src = nil }
local function RecipeItems()
    local idx = Market.Index()
    if recipeItemIdx.src == idx then return recipeItemIdx.map end
    local map = {}
    for key, m in pairs(idx.byKey) do
        local id = tonumber(string.match(key, "^(%d+)"))
        if id and Market.Category(id) == "RECIPE" then
            local rn = ns.L.RecipeItemName(DisplayName({ key = key, itemID = id }))
            if rn then
                local k = string.lower(rn)
                if not map[k] or m.price < map[k].price then map[k] = { key = key, itemID = id, price = m.price, live = m.live } end
            end
        end
    end
    recipeItemIdx.src, recipeItemIdx.map = idx, map
    return map
end

local function CraftRows()
    local s = db.settings
    local me = MyCharKey()
    local flt = CraftFilter()
    local out = {}
    local recipeItems = flt.unlearned and RecipeItems() or nil
    for recipeID, r in pairs(db.recipes or {}) do
        local chars = type(r.chars) == "table" and r.chars or {}
        local unl = type(r.unlearned) == "table" and r.unlearned or {}
        local mine = (not next(chars) and not next(unl)) or chars[me]
        local include
        if flt.unlearned then
            -- noch nicht gelernt: vom eingeloggten Charakter (mit "Nur meine" aus: von irgendeinem)
            include = (unl[me] and not chars[me]) or (not flt.mine and next(unl) ~= nil and not next(chars))
        else
            include = (next(chars) ~= nil or not next(unl)) and (not flt.mine or mine)
        end
        local profOk = not flt.prof or (r.prof or "Unbekannt") == flt.prof
        local productPrice = Market.PriceOfItem(r.out)
        local _, _, _, sellPrice = GetInfo(r.out)
        if include and profOk and (productPrice or (sellPrice or 0) > 0) then
            local cost, missing, parts, fromVendor = 0, {}, {}, 0
            for _, rg in ipairs(r.reagents) do
                local p, src = ReagentPrice(rg.id)
                parts[#parts + 1] = { id = rg.id, n = rg.n, price = p, src = src }
                if p then
                    cost = cost + p * rg.n
                    if src == "vendor" then fromVendor = fromVendor + 1 end
                else
                    missing[#missing + 1] = rg.id
                end
            end
            local qty = r.qty or 1
            -- Verkauf im AH (nach Gebühren) oder beim Händler: das Bessere zählt
            local dep = Deposit(r.out, sellPrice)
            local ahValue = productPrice and (productPrice * qty * (1 - s.ahCut) - dep) or nil
            local vendorValue = (sellPrice or 0) > 0 and sellPrice * qty or nil
            local sellTo = (vendorValue and (not ahValue or vendorValue >= ahValue)) and "vendor" or "ah"
            local value = sellTo == "vendor" and vendorValue or ahValue
            local profit = value - cost
            local complete = #missing == 0
            local margin = cost > 0 and profit / cost * 100 or nil
            -- Lohnt sich: alle Preise bekannt, Gewinn über dem Snipe-Mindestgewinn (mind. 1s), Marge ab 10 %
            local worth = complete and profit >= math.max(s.minProfit or 0, 100) and (margin or 0) >= 10
            local days = sellTo == "ah" and select(1, SellTime(Market.Index().byID[r.out] or "", 1)) or nil
            local diff = type(r.diff) == "table" and r.diff[me] or nil
            -- Was kostet das Rezept, und nach wie vielen Herstellungen ist es bezahlt?
            local learnCost, learnSrc, learnItem
            if flt.unlearned then
                local nm = string.lower(r.name or "")
                local pn = string.lower(GetInfo(r.out) or "")
                local ri = recipeItems[nm] or recipeItems[pn]
                local vp = db.vendorRecipes and (db.vendorRecipes[nm] or db.vendorRecipes[pn])
                if vp and (not ri or vp <= ri.price) then
                    learnCost, learnSrc = vp, "vendor"
                elseif ri then
                    learnCost, learnSrc, learnItem = ri.price, "ah", ri
                end
            end
            local payback = learnCost and profit > 0 and math.ceil(learnCost / profit) or nil
            if (complete or not db.craftComplete) and (worth or not flt.good) then
                out[#out + 1] = {
                    viewRow = "CRAFT", craftRow = true, key = tostring(recipeID), itemID = r.out, name = r.name,
                    qty = qty, cost = cost, value = value, profit = profit, productPrice = productPrice,
                    margin = margin, parts = parts, complete = complete, deposit = dep, fromVendor = fromVendor,
                    worth = worth, slow = days and days > 7 or false, sellDays = days, prof = r.prof,
                    diff = (not flt.unlearned and mine) and diff or nil,
                    sellTo = sellTo, ahValue = ahValue, vendorValue = vendorValue,
                    unlearned = flt.unlearned or nil, learnCost = learnCost, learnSrc = learnSrc,
                    learnItem = learnItem, payback = payback, learnable = flt.unlearned and CharList(unl) or nil,
                    chars = r.chars, alt = (not flt.unlearned and next(chars) and not chars[me])
                        and CharList(chars) or nil,
                }
            end
        end
    end
    return out
end

-- Materialien im AH suchen: mit Auctionator alle auf einmal als Einkaufsliste
local function SearchMats(d)
    local names, best, bestCost = {}, nil, -1
    for _, p in ipairs(d.parts) do
        if p.src ~= "vendor" then
            local n = GetInfo(p.id)
            if n then
                names[#names + 1] = n
                local c = (p.price or 0) * p.n
                if c > bestCost then best, bestCost = p, c end
            end
        end
    end
    if #names == 0 then
        Print("Alle Materialien gibt es beim Händler.")
        return
    end
    Market.PauseScan("Suche im Auktionshaus")
    local ahShown = AuctionHouseFrame and AuctionHouseFrame:IsShown()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if ahShown and db.settings.useAuctionator and api and api.MultiSearchExact
        and pcall(api.MultiSearchExact, "GoldFlip", names) then
        Print("Materialien für " .. (GetInfo(d.itemID) or d.name or "?") .. ": " .. table.concat(names, ", "))
        return
    end
    -- ohne Auctionator: das teuerste Material suchen, die übrigen im Chat
    SearchInAH({ itemID = best.id, key = best.id .. ":0:0:0", name = GetInfo(best.id) })
    Print("Materialien: " .. table.concat(names, ", "))
end

VIEWS.CRAFT = {
    sub = "Materialien kaufen, herstellen, Produkt verkaufen",
    create = function(f)
        local c = CreateFrame("Frame", nil, f)
        c:SetPoint("TOPLEFT", PAD, -128)
        c:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
        c:SetHeight(34)
        T.Panel(c, C.panel)
        c.prof = T.Cycler(c, 210, function(dir)
            local list = Market.CraftProfessions()
            local flt = CraftFilter()
            local idx = 0
            for i, p in ipairs(list) do if p == flt.prof then idx = i end end
            idx = (idx + dir) % (#list + 1)
            flt.prof = list[idx] -- 0 = alle
            ui.scroll:ScrollToTop()
            RefreshUI()
        end)
        c.prof:SetPoint("LEFT", 6, 0)
        T.Tooltip(c.prof, "Beruf", "Nur Rezepte eines Berufs zeigen. Erfasst werden die Berufe, deren Fenster du "
            .. "geöffnet hast.")
        c.mine = T.Toggle(c, "Nur meine", function() return CraftFilter().mine end,
            function(v) CraftFilter().mine = v; RefreshUI() end)
        c.mine:SetPoint("LEFT", c.prof, "RIGHT", 18, 0)
        c.mine:FitWidth()
        T.Tooltip(c.mine, "Nur meine", "Nur Rezepte des eingeloggten Charakters (ohne die deiner Twinks).")
        c.good = T.Toggle(c, "Nur lohnende", function() return CraftFilter().good end,
            function(v) CraftFilter().good = v; RefreshUI() end)
        c.good:SetPoint("LEFT", c.mine, "RIGHT", 22, 0)
        c.good:FitWidth()
        T.Tooltip(c.good, "Nur lohnende", "Nur Rezepte, bei denen alle Preise bekannt sind und Herstellen mit im AH "
            .. "gekauften Materialien mindestens den Snipe-Mindestgewinn (wenigstens 1s) und 10 % Marge bringt.")
        c.complete = T.Toggle(c, "Alle Preise", function() return db.craftComplete end,
            function(v) db.craftComplete = v; RefreshUI() end)
        c.complete:SetPoint("LEFT", c.good, "RIGHT", 22, 0)
        c.complete:FitWidth()
        c.unl = T.Toggle(c, "Ungelernte", function() return CraftFilter().unlearned end,
            function(v) CraftFilter().unlearned = v; ui.scroll:ScrollToTop(); RefreshUI() end)
        c.unl:SetPoint("LEFT", c.complete, "RIGHT", 22, 0)
        c.unl:FitWidth()
        T.Tooltip(c.unl, "Ungelernte Rezepte", "Zeigt Rezepte deines Berufs, die du noch nicht kannst, und ob sich "
            .. "Herstellen lohnen würde, beim Verkauf im AH oder an den Händler. Steht das Rezept im AH oder beim "
            .. "Händler, siehst du den Preis und nach wie vielen Herstellungen es sich bezahlt macht.\n\n"
            .. "GoldFlip kennt die Rezepte, die dein Berufsfenster auflistet; schalte dort gegebenenfalls den Filter "
            .. "für nicht erlernte Rezepte ein und öffne es einmal.")
        T.Tooltip(c.complete, "Nur mit allen Preisen", "Rezepte ausblenden, bei denen für ein Material weder ein AH- "
            .. "noch ein Händlerpreis bekannt ist. Händlerpreise (Fäden, Phiolen ...) merkt sich GoldFlip, sobald du "
            .. "einen Händler öffnest, der sie verkauft.")
        return c
    end,
    refreshCtl = function(c)
        local flt = CraftFilter()
        c.prof.text:SetText(flt.prof and flt.prof or "Alle Berufe")
        c.mine:Sync()
        c.good:Sync()
        c.complete:Sync()
        c.unl:Sync()
    end,
    count = function()
        local n = 0
        for _, r in ipairs(CraftRows()) do if r.worth then n = n + 1 end end
        return n
    end,
    rows = CraftRows,
    sort = function(a, b)
        if a.worth ~= b.worth then return a.worth end
        if a.complete ~= b.complete then return a.complete end
        return a.profit > b.profit
    end,
    sortValue = function(d, key)
        if key == "price" then return d.cost end
        if key == "ratio" then return d.margin or -math.huge end
        return d.profit
    end,
    headers = function() return "KOSTEN", "MARGE", "GEWINN" end,
    hint = function()
        if CraftFilter().unlearned then
            return "Klick: Rezept/Materialien suchen  ·  Shift+Klick: Produkt"
        end
        return "Klick: Materialien suchen  ·  Shift+Klick: Produkt  ·  Strg+Klick: Merkliste"
    end,
    accent = function(d)
        if not d.complete then return C.muted end
        if d.worth then return C.green end
        return d.profit > 0 and C.teal or C.red
    end,
    render = function(row, d, text)
        if (d.qty or 1) > 1 then text = text .. T.Hex(C.muted) .. string.format("  x%g", d.qty) .. "|r" end
        if d.worth then text = text .. T.Hex(C.green) .. "  lohnt sich|r" end
        if d.unlearned then
            text = text .. T.Hex(C.orange) .. "  nicht gelernt|r"
            if d.learnCost then
                text = text .. T.Hex(C.muted) .. "  Rezept " .. (d.learnSrc == "vendor" and "Händler " or "AH ")
                    .. Money(d.learnCost) .. "|r"
            end
        end
        if d.sellTo == "vendor" then text = text .. T.Hex(C.muted) .. "  an Händler|r" end
        if not d.complete then text = text .. T.Hex(C.orange) .. "  Preise fehlen|r" end
        if d.slow then text = text .. T.Hex(C.orange) .. "  verkauft sich langsam|r" end
        if d.diff and DIFF_COLORS[d.diff] then text = text .. T.Hex(DIFF_COLORS[d.diff]) .. "  Skill|r" end
        if d.alt then text = text .. T.Hex(C.muted) .. "  (" .. d.alt .. ")|r" end
        row.name:SetText(text)
        row.price:SetText(Money(d.cost) .. (d.complete and "" or T.Hex(C.orange) .. "+?|r"))
        row.ratio:Show()
        if d.margin then
            row.ratio:SetText(string.format("%s%+.0f %%|r", T.Hex(d.margin >= 0 and C.green or C.red), d.margin))
        else
            row.ratio:SetText(T.Hex(C.muted) .. "-|r")
        end
        row.value:SetText(SignedMoney(d.profit))
    end,
    tooltip = function(row, d)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(d.itemID)
        GameTooltip:AddLine(" ")
        if d.prof then GameTooltip:AddDoubleLine("Beruf:", d.prof, 1, 1, 1) end
        GameTooltip:AddLine("Materialien:", C.accent[1], C.accent[2], C.accent[3])
        for _, p in ipairs(d.parts) do
            local name = GetInfo(p.id) or ("Item #" .. p.id)
            local right = p.price and (Money(p.price * p.n) .. T.Hex(C.muted)
                .. (p.src == "vendor" and "  Händler|r" or "  AH|r")) or "kein Preis"
            GameTooltip:AddDoubleLine(string.format("  %dx %s", p.n, name), right, 1, 1, 1,
                1, p.price and 1 or 0.5, p.price and 1 or 0.3)
        end
        GameTooltip:AddDoubleLine("Materialkosten:", Money(d.cost) .. (d.complete and "" or " +?"), 1, 1, 1)
        GameTooltip:AddLine(" ")
        local ahC = d.sellTo == "ah" and 1 or 0.6
        local vC = d.sellTo == "vendor" and 1 or 0.6
        if d.ahValue then
            GameTooltip:AddDoubleLine("Im AH verkauft (nach Gebühren):", Money(d.ahValue)
                .. ((d.qty or 1) ~= 1 and string.format(" für %g", d.qty) or ""), 1, 1, 1, ahC, ahC, ahC)
        else
            GameTooltip:AddDoubleLine("Im AH:", "kein Preis bekannt", 1, 1, 1, 0.6, 0.6, 0.6)
        end
        if d.vendorValue then
            GameTooltip:AddDoubleLine("An den Händler verkauft:", Money(d.vendorValue), 1, 1, 1, vC, vC, vC)
        end
        GameTooltip:AddDoubleLine("Besser:", d.sellTo == "vendor" and "an den Händler" or "im Auktionshaus", 1, 1, 1)
        local c = d.profit >= 0 and C.green or C.red
        GameTooltip:AddDoubleLine("Gewinn pro Herstellung:", SignedMoney(d.profit), 1, 1, 1, c[1], c[2], c[3])
        if d.margin then GameTooltip:AddDoubleLine("Marge:", string.format("%+.0f %%", d.margin), 1, 1, 1) end
        if d.sellDays then
            GameTooltip:AddDoubleLine("Abverkauf (geschätzt):", d.sellDays == math.huge and "kaum Verkäufe"
                or string.format("%s/Tag  ·  1 Stück %s", RateText(1 / d.sellDays), ns.L.FormatDuration(d.sellDays)),
                1, 1, 1)
            GameTooltip:AddLine("Gezählt wird, was zwischen deinen Scans aus dem AH verschwindet. Abgelaufene "
                .. "Auktionen sehen genauso aus, die Zahl ist also eher zu hoch.", 0.6, 0.6, 0.6, true)
        end
        if d.unlearned then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Noch nicht gelernt" .. (d.learnable and d.learnable ~= "" and (" (" .. d.learnable .. ")") or ""),
                C.orange[1], C.orange[2], C.orange[3])
            if d.learnCost then
                GameTooltip:AddDoubleLine(d.learnSrc == "vendor" and "Rezept beim Händler:" or "Rezept im AH:",
                    Money(d.learnCost), 1, 1, 1)
                if d.payback then
                    GameTooltip:AddDoubleLine("Bezahlt nach:", d.payback == 1 and "1 Herstellung"
                        or (d.payback .. " Herstellungen"), 1, 1, 1)
                end
            else
                GameTooltip:AddLine("Rezept weder im AH noch bei einem besuchten Händler gesehen; vielleicht beim "
                    .. "Lehrer oder als Beute.", 0.7, 0.7, 0.7, true)
            end
        end
        if d.diff and DIFF_LABELS[d.diff] then
            local dc = DIFF_COLORS[d.diff]
            GameTooltip:AddDoubleLine("Beim Herstellen:", DIFF_LABELS[d.diff], 1, 1, 1, dc[1], dc[2], dc[3])
        end
        if type(d.chars) == "table" and next(d.chars) then
            GameTooltip:AddDoubleLine("Herstellbar von:", CharList(d.chars), 1, 1, 1)
        end
        GameTooltip:AddLine(" ")
        if d.worth then
            GameTooltip:AddLine("Lohnt sich: Materialien im AH kaufen, herstellen und das Produkt einstellen.",
                C.green[1], C.green[2], C.green[3], true)
        elseif not d.complete then
            GameTooltip:AddLine("Für manche Materialien ist kein Preis bekannt. Scanne den Markt oder öffne einen "
                .. "Händler, der sie verkauft.", 1, 0.6, 0.3, true)
        elseif d.profit > 0 then
            GameTooltip:AddLine("Kleiner Gewinn: lohnt sich vor allem, wenn du dabei Skillpunkte bekommst.", 0.7, 0.7, 0.7, true)
        else
            GameTooltip:AddLine("Lohnt sich nicht: das Produkt bringt weniger als die Materialien kosten.", 1, 0.4, 0.4, true)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Klick: Materialien im Auktionshaus suchen", 0.5, 0.8, 1)
        GameTooltip:AddLine("Shift+Klick: Produkt im Auktionshaus suchen", 0.5, 0.8, 1)
        GameTooltip:Show()
    end,
    click = function(d, button)
        if button ~= "LeftButton" then return end
        if IsShiftKeyDown and IsShiftKeyDown() then
            SearchInAH(d)
        elseif d.unlearned and d.learnItem then
            SearchInAH({ itemID = d.learnItem.itemID, key = d.learnItem.key }) -- erst das Rezept kaufen
        else
            SearchMats(d)
        end
    end,
    summary = function(list)
        local good, best = 0, nil
        for _, d in ipairs(list) do
            if d.worth then
                good = good + 1
                if not best or d.profit > best.profit then best = d end
            end
        end
        local out = string.format("%d Rezepte  ·  %s%d lohnen sich|r", #list, T.Hex(good > 0 and C.green or C.muted), good)
        if best then out = out .. "  ·  bestes: " .. (DisplayName(best) or "?") .. " " .. SignedMoney(best.profit) end
        return out
    end,
    empty = function()
        if not next(db.recipes or {}) then
            return "Noch keine Rezepte bekannt.\n\nÖffne einmal dein Berufsfenster (z. B. Schmiedekunst). GoldFlip übernimmt "
                .. "dann alle Rezepte, die du kannst, und prüft, ob Herstellen mit Materialien aus dem AH Gewinn bringt."
        end
        local flt = CraftFilter()
        if flt.unlearned then
            return "Keine ungelernten Rezepte bekannt.\n\nÖffne dein Berufsfenster und lass dort auch nicht erlernte "
                .. "Rezepte anzeigen (Filter im Berufsfenster). GoldFlip merkt sie sich dann und rechnet aus, ob sich "
                .. "Herstellen lohnen würde. Ein Markt-Scan liefert die Preise, ein Händlerbesuch die Händlerware."
        end
        if flt.good or flt.mine or flt.prof then
            return "Keine Rezepte für diese Auswahl.\n\nSchalte \"Nur lohnende\" oder \"Nur dieser Charakter\" aus "
                .. "oder wähle einen anderen Beruf. Ein neuer Markt-Scan bringt aktuelle Preise."
        end
        return "Für deine Rezepte fehlen noch Preise.\n\nScanne den Markt, damit GoldFlip Material- und Produktpreise kennt."
            .. (db.craftComplete and " Oder schalte \"Nur mit allen Preisen\" aus." or "")
    end,
}

end

do -- Merkliste und Scan-Abdeckung
---------------------------------------------------------------------------
-- Merkliste: Items mit Zielpreis beobachten
---------------------------------------------------------------------------

-- "12", "12,5", "12.5" = Gold; "12g 50s 3c" auch einzeln. Liefert Kupfer oder nil.
function Market.ParseGold(text)
    local s = string.gsub(string.lower(tostring(text or "")), "%s+", "")
    if s == "" then return nil end
    if string.find(s, "[gsc]") then
        local rest = string.gsub(s, "[%d%.,]+[gsc]", "")
        if rest ~= "" then return nil end
        local total = 0
        for num, unit in string.gmatch(s, "([%d%.,]+)([gsc])") do
            local v = tonumber((string.gsub(num, ",", ".")))
            if not v then return nil end
            total = total + v * ((unit == "g" and 10000) or (unit == "s" and 100) or 1)
        end
        total = math.floor(total + 0.5)
        return total > 0 and total or nil
    end
    local v = tonumber((string.gsub(s, ",", ".")))
    if not v or v <= 0 then return nil end
    return math.floor(v * 10000 + 0.5)
end

local function GoldText(copper)
    local s = string.format("%.2f", copper / 10000)
    s = string.gsub(s, "0+$", "")
    s = string.gsub(s, "%.$", "")
    return (string.gsub(s, "%.", ","))
end

local function IsMarketKey(k)
    return type(k) == "string" and string.match(k, "^%d+:%-?%d+:%-?%d+:%-?%d+$") ~= nil
end

-- Merklisten-ID: Varianten mit Zufallswerten einzeln, alles andere pro Item
local function WatchID(key, itemID)
    if KeySuffix(key) ~= 0 then return key end
    return itemID and ("item:" .. itemID) or nil
end

-- Marktschlüssel, Item-ID und Name zu einer beliebigen Listenzeile
local function WatchSubject(d)
    local key = (not d.craftRow and IsMarketKey(d.key)) and d.key or nil
    local itemID = d.itemID or (key and tonumber(string.match(key, "^(%d+)")))
    if not key then
        local idx = Market.Index()
        key = (itemID and idx.byID[itemID]) or (d.name and idx.byName[string.lower(d.name)])
        itemID = itemID or (key and tonumber(string.match(key, "^(%d+)")))
    end
    if not itemID then return nil end
    key = key or string.format("%d:0:0:0", itemID)
    local name = DisplayName({ key = key, itemID = itemID, name = d.name }) or d.name
    return key, itemID, name
end

local function WatchPrice(w, idx)
    local key = (KeySuffix(w.key) ~= 0 and w.key) or (w.itemID and idx.byID[w.itemID]) or w.key
    return key and idx.byKey[key], key
end

function Market.IsWatched(d)
    if not (db and db.watch) or d.watchRow then return false end
    local id = WatchID(d.key, d.itemID)
    return id and db.watch[id] ~= nil or false
end

function Market.AcceptWatch(text, data)
    if type(data) ~= "table" or not data.id then return end
    local target = Market.ParseGold(text)
    if not target then
        Print("Ungültiger Preis: \"" .. tostring(text or "") .. "\". Beispiele: 12  ·  12,5  ·  12g 50s")
        return
    end
    local w = db.watch[data.id] or { added = time() }
    w.key, w.itemID, w.name, w.target, w.alerted = data.key, data.itemID, data.name, target, nil
    db.watch[data.id] = w
    Print(string.format("%s auf der Merkliste, Zielpreis %s.", data.name or "?", Money(target)))
    Market.CheckWatch(false)
    RefreshUI()
end

local function PopupEditBox(self)
    if not self then return nil end
    if self.GetEditBox then
        local ok, eb = pcall(self.GetEditBox, self)
        if ok and eb then return eb end
    end
    return self.editBox or self.EditBox
end

local function EnsureWatchPopup()
    if not StaticPopupDialogs or StaticPopupDialogs.GOLDFLIP_WATCH then return end
    StaticPopupDialogs.GOLDFLIP_WATCH = {
        text = "Zielpreis für %s\n(Gold, z. B. 12 oder 12,5 oder 12g 50s):",
        button1 = "Merken", button2 = "Abbrechen",
        hasEditBox = true, maxLetters = 24,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        OnShow = function(self, data)
            data = data or self.data
            local eb = PopupEditBox(self)
            if eb and data and data.default then
                eb:SetText(data.default)
                if eb.HighlightText then eb:HighlightText() end
            end
        end,
        OnAccept = function(self, data)
            local eb = PopupEditBox(self)
            Market.AcceptWatch(eb and eb:GetText(), data or self.data)
        end,
        EditBoxOnEnterPressed = function(eb, data)
            local p = eb:GetParent()
            Market.AcceptWatch(eb:GetText(), data or (p and p.data))
            if p and p.Hide then p:Hide() end
        end,
        EditBoxOnEscapePressed = function(eb)
            local p = eb:GetParent()
            if p and p.Hide then p:Hide() end
        end,
    }
end

-- Strg+Klick auf eine Zeile: Zielpreis abfragen
function Market.AskWatch(d)
    local key, itemID, name = WatchSubject(d)
    if not key then
        Print("Für diese Zeile gibt es kein eindeutiges Item.")
        return
    end
    local id = WatchID(key, itemID)
    local cur = db.watch[id]
    local default = cur and cur.target
    if not default then
        local h = db.history[key]
        local m = Market.Index().byKey[key]
        local base = (h and #h > 0 and Median(h)) or (m and m.price) or d.price
        if base then default = math.max(1, math.floor(base * 0.8 / 100 + 0.5) * 100) end
    end
    local data = { id = id, key = key, itemID = itemID, name = name, default = default and GoldText(default) or "" }
    EnsureWatchPopup()
    if StaticPopup_Show then
        StaticPopup_Show("GOLDFLIP_WATCH", name or "?", nil, data)
    else
        Print("Merkliste braucht das Standard-Dialogfenster.")
    end
end

-- Prüft die Merkliste gegen die aktuellen Preise; meldet neue Treffer aus dem letzten Scan
function Market.CheckWatch(alert)
    if not (db and db.watch) then return 0 end
    local idx = Market.Index()
    local hits, fresh = 0, 0
    for _, w in pairs(db.watch) do
        local m = WatchPrice(w, idx)
        if m and (m.live or m.fresh) and m.price <= w.target then
            hits = hits + 1
            if alert and m.live and (not w.alerted or m.price < w.alerted) then
                w.alerted = m.price
                fresh = fresh + 1
                Print(string.format("|cff40d0c0Merkliste:|r %s für %s  (Ziel %s)",
                    w.name or "?", Money(m.price), Money(w.target)))
            end
        elseif m and m.live and w.alerted then
            w.alerted = nil -- wieder über dem Ziel: die nächste Unterschreitung wird erneut gemeldet
        end
    end
    if fresh > 0 and PlaySound and SOUNDKIT then
        local snd = SOUNDKIT.UI_BNET_TOAST or SOUNDKIT.TELL_MESSAGE or SOUNDKIT.RAID_WARNING
        if snd then pcall(PlaySound, snd) end
    end
    return hits
end

local function WatchRows()
    local idx = Market.Index()
    local out = {}
    for id, w in pairs(db.watch) do
        local m, key = WatchPrice(w, idx)
        local cur = m and m.price
        out[#out + 1] = {
            viewRow = "WATCH", watchRow = true, wid = id, key = key or w.key, itemID = w.itemID, name = w.name,
            target = w.target, cur = cur, live = m and m.live, qty = m and m.qty, added = w.added,
            hit = (cur and (m.live or m.fresh) and cur <= w.target) and true or false,
            gap = cur and (cur - w.target) / w.target * 100 or nil,
        }
    end
    return out
end

VIEWS.WATCH = {
    sub = "Items mit Zielpreis beobachten",
    count = function() return CountKeys(db.watch) end,
    rows = WatchRows,
    sort = function(a, b)
        if a.hit ~= b.hit then return a.hit end
        local ga, gb = a.gap or math.huge, b.gap or math.huge
        if ga ~= gb then return ga < gb end
        return (a.name or "") < (b.name or "")
    end,
    sortValue = function(d, key)
        if key == "price" then return d.cur or math.huge end
        if key == "ratio" then return d.gap or math.huge end
        return d.target
    end,
    headers = function() return "AKTUELL", "ABSTAND", "ZIELPREIS" end,
    hint = function() return "Klick: im AH suchen  ·  Strg+Klick: Ziel ändern  ·  Rechtsklick: entfernen" end,
    accent = function(d) return d.hit and C.green or C.teal end,
    render = function(row, d, text)
        if d.hit then text = text .. T.Hex(C.green) .. "  Ziel erreicht|r" end
        row.name:SetText(text)
        row.price:SetText(d.cur and (Money(d.cur) .. (d.live and "" or T.Hex(C.muted) .. "*|r"))
            or (T.Hex(C.muted) .. "nicht im AH|r"))
        row.ratio:Show()
        if d.gap then
            row.ratio:SetText(string.format("%s%+.0f %%|r", T.Hex(d.hit and C.green or C.muted), d.gap))
        else
            row.ratio:SetText(T.Hex(C.muted) .. "-|r")
        end
        row.value:SetText(Money(d.target))
    end,
    tooltip = function(row, d)
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        if d.itemID then SetTooltipItem(d); GameTooltip:AddLine(" ") else GameTooltip:AddLine(d.name or "?", 1, 1, 1) end
        GameTooltip:AddDoubleLine("Zielpreis:", Money(d.target), 1, 1, 1, C.teal[1], C.teal[2], C.teal[3])
        GameTooltip:AddDoubleLine("Günstigstes Angebot:", d.cur and (Money(d.cur) .. (d.live and "" or " (älter)"))
            or "unbekannt", 1, 1, 1)
        if d.qty then GameTooltip:AddDoubleLine("Angebot:", d.qty .. " Stück", 1, 1, 1) end
        local h = db.history[d.key]
        if h and #h > 0 then GameTooltip:AddDoubleLine("Üblicher Preis:", Money(Median(h)), 1, 1, 1) end
        if d.added then GameTooltip:AddDoubleLine("Gemerkt seit:", date("%d.%m.%Y", d.added), 1, 1, 1) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Fällt der Preis bei einem Markt-Scan auf das Ziel oder darunter, meldet "
            .. "GoldFlip das im Chat mit Ton.", 0.7, 0.7, 0.7, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Klick: im Auktionshaus suchen", 0.5, 0.8, 1)
        GameTooltip:AddLine("Strg+Klick: Zielpreis ändern", 0.5, 0.8, 1)
        GameTooltip:AddLine("Rechtsklick: von der Merkliste nehmen", 0.5, 0.8, 1)
        GameTooltip:Show()
    end,
    click = function(d, button)
        if button == "RightButton" then
            GameTooltip:Hide()
            db.watch[d.wid] = nil
            RefreshUI()
        elseif button == "LeftButton" then
            SearchInAH(d)
        end
    end,
    summary = function(list)
        local hits = 0
        for _, d in ipairs(list) do if d.hit then hits = hits + 1 end end
        return string.format("%d auf der Merkliste  ·  %s%d am Ziel|r", #list, T.Hex(hits > 0 and C.green or C.muted), hits)
    end,
    empty = function()
        return "Deine Merkliste ist leer.\n\nStrg+Klick auf ein Item in einer beliebigen Liste (Snipes, Vendor, Log, "
            .. "Preise, Rhythmus, Handwerk ...) setzt es mit einem Zielpreis auf die Merkliste. Fällt der Preis bei "
            .. "einem Markt-Scan auf das Ziel oder darunter, meldet GoldFlip das im Chat mit Ton."
    end,
}

-- Im Log-Tab zeigt der Filter "Merkliste" diese Ansicht
function Market.View()
    if currentTab == "LOG" and db.logFilter.kind == "WATCH" then return VIEWS.WATCH end
    return VIEWS[currentTab]
end

---------------------------------------------------------------------------
-- Scan-Abdeckung: Wochentag x Stunde
---------------------------------------------------------------------------

local COVER_DAYS = { 1, 2, 3, 4, 5, 6, 0 } -- Mo bis So

function Market.CreateCoverage(f)
    local o = CreateFrame("Frame", nil, f)
    o:SetPoint("TOPLEFT", PAD, -170)
    o:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    o:SetHeight(144)
    T.Panel(o, C.panel)
    o.title = T.Text(o, 12, C.text)
    o.title:SetPoint("TOPLEFT", 10, -8)
    o.title:SetPoint("RIGHT", o, "RIGHT", -10, 0)
    o.title:SetWordWrap(false)
    local cellW = math.floor((FRAME_W - 2 * PAD - 60) / 24)
    local cellH = 10
    o.cells = {}
    o.dayLabels = {}
    for i, w in ipairs(COVER_DAYS) do
        local y = -26 - (i - 1) * cellH
        local lbl = T.Text(o, 9, C.muted)
        lbl:SetPoint("TOPLEFT", 12, y + 1)
        lbl:SetText(ns.L.WEEKDAYS_SHORT[w])
        o.dayLabels[w] = lbl
        for h = 0, 23 do
            local cell = CreateFrame("Frame", nil, o)
            cell:SetSize(cellW - 2, cellH - 2)
            cell:SetPoint("TOPLEFT", 40 + h * cellW, y)
            cell.tex = cell:CreateTexture(nil, "ARTWORK")
            cell.tex:SetAllPoints()
            -- violetter Punkt: Scan aus der Gilde in dieser Stunde
            cell.dot = cell:CreateTexture(nil, "OVERLAY")
            cell.dot:SetSize(4, 4)
            cell.dot:SetPoint("TOPRIGHT", -1, -1)
            cell.dot:SetColorTexture(0.75, 0.45, 1, 1)
            cell.dot:Hide()
            cell.w, cell.h = w, h
            cell:EnableMouse(true)
            cell:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(string.format("%s, %02d-%02d Uhr", ns.L.WEEKDAYS_SHORT[self.w], self.h, (self.h + 1) % 24), 1, 1, 1)
                local n = self.n or 0
                if n > 0 then
                    GameTooltip:AddLine(n == 1 and "1 Scan" or (n .. " Scans"), C.teal[1], C.teal[2], C.teal[3])
                else
                    GameTooltip:AddLine("Noch nie gescannt", C.muted[1], C.muted[2], C.muted[3])
                end
                if (self.shared or 0) > 0 then
                    GameTooltip:AddLine(self.shared == 1 and "1 Scan aus der Gilde" or (self.shared .. " Scans aus der Gilde"),
                        0.75, 0.45, 1)
                end
                local pr = Market.rhythmProgress
                if pr and pr.hourOk[self.h] then
                    GameTooltip:AddLine(string.format("%02d Uhr zählt schon für den Rhythmus.", self.h), 0.4, 0.85, 0.4, true)
                elseif pr and pr.hourOnce[self.h] then
                    GameTooltip:AddLine(string.format("%02d Uhr erst an einem Tag gescannt: an einem anderen Tag "
                        .. "nochmal scannen, dann zählt die Uhrzeit.", self.h), 1, 0.82, 0.2, true)
                end
                GameTooltip:Show()
            end)
            cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
            o.cells[#o.cells + 1] = cell
        end
    end
    -- Streifen unter jeder Spalte: grün = Uhrzeit zählt, gelb = erst ein Tag (nochmal scannen lohnt)
    local markY = -26 - 7 * cellH - 1
    o.marks = {}
    for h = 0, 23 do
        local m = o:CreateTexture(nil, "ARTWORK")
        m:SetSize(cellW - 2, 3)
        m:SetPoint("TOPLEFT", 40 + h * cellW, markY)
        m:Hide()
        o.marks[h] = m
    end
    for h = 0, 23, 3 do
        local lbl = T.Text(o, 9, C.muted)
        lbl:SetPoint("TOPLEFT", 40 + h * cellW, markY - 5)
        lbl:SetText(string.format("%02d", h))
    end
    -- Status-Kästchen: rot mit X = zu wenig Daten, grün mit OK = genug; Maus drüber zeigt, was fehlt
    local badge = CreateFrame("Frame", nil, o)
    badge:SetSize(26, 14)
    badge:SetPoint("TOPLEFT", 12, markY - 17)
    badge.bg = badge:CreateTexture(nil, "ARTWORK")
    badge.bg:SetAllPoints()
    badge.label = T.Text(badge, 10, C.text)
    badge.label:SetPoint("CENTER", 0, 0)
    badge:EnableMouse(true)
    badge:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        for _, l in ipairs(Market.rhythmTip or {}) do
            if l == "" or l[1] == "" then
                GameTooltip:AddLine(" ")
            else
                GameTooltip:AddLine(l[1], l[2][1], l[2][2], l[2][3], true)
            end
        end
        GameTooltip:Show()
    end)
    badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    o.badge = badge
    -- Zwei Zeilen: Status (neben dem Kästchen) und Legende der Streifen
    o.hintH = T.Text(o, 10, C.text)
    o.hintH:SetPoint("LEFT", badge, "RIGHT", 8, 0)
    o.hintH:SetPoint("RIGHT", o, "RIGHT", -10, 0)
    o.hintH:SetWordWrap(false)
    o.hintD = T.Text(o, 10, C.muted)
    o.hintD:SetPoint("TOPLEFT", 12, markY - 33)
    o.hintD:SetPoint("RIGHT", o, "RIGHT", -10, 0)
    o.hintD:SetWordWrap(false)
    o:Hide()
    return o
end

-- Hinweistexte zum Rhythmus-Fortschritt (nur Spielzeiten, nie Zeiten, zu denen du nicht online warst)
-- Rückgabe: enough (genug Daten für ein Muster), Statuszeile, Legende, Tooltip-Zeilen
-- ({ text, Farbe } bzw. "" für eine Leerzeile).
-- Leere Rhythmus-Liste: sagen, woran es konkret liegt, statt nur die allgemeine Erklärung
function Market.RhythmEmptyText()
    local L = ns.L
    local pr = L.RhythmProgress(db)
    local enough = Market.RhythmHints(pr)
    local function hours(list, word)
        local o = {}
        for i, h in ipairs(list) do o[i] = string.format("%d", h) end
        return L.JoinList(o, word) .. " Uhr"
    end
    local out = { "Noch kein Rhythmus erkennbar." }
    if enough then
        out[#out + 1] = string.format("%d %s genug Daten, aber der Unterschied zwischen den Zeiten ist nicht "
            .. "deutlich größer als die übliche Preisschwankung. Dann ist es egal, wann du kaufst oder verkaufst. Mit weiteren Tagen "
            .. "kann sich das noch ändern.", pr.itemsReady or 0, (pr.itemsReady == 1) and "Item hat" or "Items haben")
    elseif #pr.playHours == 0 then
        out[#out + 1] = "Für Handwerksmaterialien und Verbrauchsgüter merkt sich GoldFlip bei jedem Markt-Scan Preis "
            .. "und Angebot. Scanne an einem Tag zu 2 verschiedenen Uhrzeiten: Nach " .. pr.tendDays .. " solchen Tagen "
            .. "gibt es eine erste Tendenz, ab " .. pr.hourMin .. " Tagen ist sie geprüft."
    else
        out[#out + 1] = "Der Rhythmus vergleicht Uhrzeiten am selben Tag, damit ein teurer oder billiger Tag nicht "
            .. "als Uhrzeit-Effekt durchgeht. Scanne also an einem Tag zu 2 verschiedenen Uhrzeiten (z. B. mittags "
            .. "und abends). Nach " .. pr.tendDays .. " solchen Tagen gibt es eine erste Tendenz, ab " .. pr.hourMin
            .. " Tagen ist sie geprüft und wird mit jedem Tag genauer."
        local now = {}
        if pr.pairDays > 0 then
            now[#now + 1] = string.format("Bisher %d %s mit 2 Uhrzeiten.", pr.pairDays, pr.pairDays == 1 and "Tag" or "Tage")
        end
        if pr.todayHours >= 2 then
            now[#now + 1] = "Heute schon " .. hours(pr.todayList, "und") .. ": zählt ab deinem ersten Scan morgen."
        elseif pr.todayHours == 1 then
            now[#now + 1] = "Heute erst um " .. hours(pr.todayList, "und") .. ": scanne heute noch zu einer anderen Uhrzeit."
        end
        if #now > 0 then out[#out + 1] = table.concat(now, " ") end
    end
    return table.concat(out, "\n\n")
end

function Market.RhythmHints(pr)
    local L = ns.L
    local function hours(list, word)
        local o = {}
        for i, h in ipairs(list) do o[i] = string.format("%d", h) end
        return L.JoinList(o, word) .. " Uhr"
    end
    local function days(list)
        local o = {}
        for i, w in ipairs(list) do o[i] = L.WEEKDAYS_SHORT[w] end
        return L.JoinList(o)
    end
    -- geprüft werden kann, sobald ein Item selbst 2 Uhrzeiten oder 2 Wochentage hat
    local spread = #pr.hoursOk >= 2 or #pr.daysOk >= 2
    local enough = (pr.itemsReady or 0) > 0
    local status
    if enough then
        status = #pr.hoursOk >= 2 and "Genug Daten: Muster werden geprüft und mit jedem Tag genauer."
            or "Erste Tendenzen möglich. Geprüft ab " .. pr.hourMin .. " Tagen, danach immer genauer."
    elseif spread then
        status = "Noch zu wenig Daten: Die Uhrzeiten zählen bei verschiedenen Items. Weiter scannen."
    elseif #pr.playHours == 0 then
        status = "Noch keine Scans erfasst."
    else
        status = "Noch zu wenig Daten für einen Rhythmus. Zeig mit der Maus auf das Kästchen."
    end
    local legend = string.format("Streifen: grün = Uhrzeit geprüft (%d Tage), gelb = noch zu wenige Tage. Punkt: Gilde.", pr.hourMin)

    local GREEN, YELLOW, GREY, WHITE = { 0.4, 0.85, 0.4 }, { 1, 0.82, 0.2 }, { 0.7, 0.7, 0.7 }, { 1, 1, 1 }
    local tip = {}
    local function add(text, col) tip[#tip + 1] = { text, col or GREY } end
    add("Uhrzeiten", WHITE)
    add("Verglichen werden Uhrzeiten am selben Tag. Nach " .. pr.tendDays .. " Tagen mit derselben Uhrzeit und "
        .. "einer weiteren gibt es eine erste Tendenz, ab " .. pr.hourMin .. " Tagen ist sie geprüft.")
    if pr.pairDays > 0 then
        add(string.format("Tage mit 2 Uhrzeiten bisher: %d", pr.pairDays), pr.pairDays >= pr.hourMin and GREEN or GREY)
    end
    if #pr.hoursOk > 0 then add("Geprüft: " .. hours(pr.hoursOk, "und"), GREEN) end
    -- weitest fortgeschrittene Uhrzeiten, tagsüber zuerst, höchstens 4
    local cand = {}
    for _, h in ipairs(pr.hoursOnce) do if (pr.hourDays[h] or 0) > 0 then cand[#cand + 1] = h end end
    table.sort(cand, function(a, b)
        local da, db_ = pr.hourDays[a], pr.hourDays[b]
        if da ~= db_ then return da > db_ end
        if (a < 7) ~= (b < 7) then return b < 7 end
        return a < b
    end)
    local progress = {}
    for i = 1, math.min(4, #cand) do
        progress[i] = string.format("%d Uhr (%d von %d)", cand[i], pr.hourDays[cand[i]], pr.hourMin)
    end
    if #progress > 0 then add("Auf dem Weg: " .. table.concat(progress, ", "), YELLOW) end
    if pr.todayHours >= 2 then
        add("Heute gescannt: " .. hours(pr.todayList, "und") .. ". Zählt ab deinem ersten Scan morgen.", GREEN)
    elseif pr.todayHours == 1 then
        add("Heute erst um " .. hours(pr.todayList, "und") .. ". Scanne heute noch zu einer anderen Uhrzeit.", YELLOW)
    end
    if pr.needHours > 0 and #pr.suggest > 0 then
        add("Gut passen (da warst du schon online):", GREY)
        for _, h in ipairs(pr.suggest) do add(string.format("    %d Uhr", h), YELLOW) end
    elseif #pr.playHours == 0 then
        add("Scanne zu deinen üblichen Spielzeiten, mittags und abends, an mehreren Tagen.", YELLOW)
    end
    add("")
    add("Wochentage", WHITE)
    add("Ein Tag wird mit den Tagen davor verglichen. Erste Tendenz nach etwa 1 Woche, geprüft nach etwa "
        .. pr.dayMin .. " Wochen; ein Scan pro Tag reicht.")
    if #pr.daysOk > 0 then add("Geprüft: " .. days(pr.daysOk), GREEN) end
    if #pr.daysOnce > 0 then add("Noch zu wenige Wochen: " .. days(pr.daysOnce), YELLOW) end
    add("")
    add("Tendenzen erscheinen früh und werden mit jedem Tag genauer. Für Snipes zählt ein Muster erst, wenn es geprüft ist.")
    return enough, status, legend, tip
end

function Market.RefreshCoverage(o)
    local grid, covered, gaps = ns.L.Coverage(db)
    local max = 1
    for w = 0, 6 do for h = 0, 23 do if grid[w][h] > max then max = grid[w][h] end end end
    for _, cell in ipairs(o.cells) do
        local n = grid[cell.w][cell.h]
        cell.n = n
        local sh = db.coverageShared and db.coverageShared[cell.w] and db.coverageShared[cell.w][cell.h] or 0
        cell.shared = sh
        if sh > 0 then cell.dot:Show() else cell.dot:Hide() end
        if n > 0 then
            cell.tex:SetColorTexture(C.teal[1], C.teal[2], C.teal[3], 0.35 + 0.65 * (n / max))
        else
            cell.tex:SetColorTexture(C.border[1], C.border[2], C.border[3], 0.6)
        end
    end
    local last = db.coverage and db.coverage.last
    local lastTxt = last and ("zuletzt erfasst " .. (date("%d.%m.", last) == date("%d.%m.") and "heute" or date("%d.%m.", last))
        .. date(" %H:%M", last)) or "noch kein Scan erfasst"
    local text
    if covered >= 168 then
        text = string.format("Scan-Abdeckung: alle 168 Stunden  ·  %s", lastTxt)
    else
        text = string.format("Scan-Abdeckung: %d von 168 Stunden  ·  %s", covered, lastTxt)
    end
    text = text .. T.Hex(C.muted) .. "  ·  " .. (db.realmKey or "?") .. "|r"
    o.title:SetText(text)
    -- Fortschritt zum Rhythmus: Spalten markieren, Wochentage einfärben, Hinweise
    local pr = ns.L.RhythmProgress(db)
    Market.rhythmProgress = pr
    for h = 0, 23 do
        local m = o.marks[h]
        if pr.hourOk[h] then
            m:SetColorTexture(0.4, 0.85, 0.4, 0.9); m:Show()
        elseif pr.hourOnce[h] then
            m:SetColorTexture(1, 0.82, 0.2, 0.8); m:Show()
        else
            m:Hide()
        end
    end
    for w, lbl in pairs(o.dayLabels) do
        local col = pr.dayOk[w] and { 0.4, 0.85, 0.4 } or (pr.dayOnce[w] and { 1, 0.82, 0.2 }) or C.muted
        lbl:SetTextColor(col[1], col[2], col[3])
    end
    local enough, status, legend, tip = Market.RhythmHints(pr)
    Market.rhythmTip, Market.rhythmEnough = tip, enough
    if enough then
        o.badge.bg:SetColorTexture(0.2, 0.55, 0.25, 0.95)
        o.badge.label:SetText("OK")
    else
        o.badge.bg:SetColorTexture(0.75, 0.15, 0.15, 0.95)
        o.badge.label:SetText("X")
    end
    o.hintH:SetText(status)
    o.hintD:SetText(legend)
    o.covered, o.gaps = covered, gaps
    return covered, gaps
end

end

do -- Komplett-Scan (ReplicateItems) und Dauerscan
local REPLICATE_CD = 15 * 60 + 5 -- Server: einmal pro 15 Minuten und Account
local CHUNK = 1500               -- Auktionen pro Frame (der Client verträgt ~2000 Nachlade-Ereignisse je Frame)

function Market.CanReplicate()
    local A = C_AuctionHouse
    return db.settings.useReplicate and A.ReplicateItems and A.GetNumReplicateItems and A.GetReplicateItemInfo
        and (time() - (db.replicateAt or 0)) >= REPLICATE_CD and true or false
end

-- Minuten bis zum nächsten möglichen Komplett-Scan (0 = jetzt)
function Market.ReplicateWait()
    return math.max(0, math.ceil((REPLICATE_CD - (time() - (db.replicateAt or 0))) / 60))
end

local function FallbackBrowse(token, why)
    if not (scan.active and scan.token == token) then return end
    scan.kind = "BROWSE"
    scan.token = scan.token + 1
    local tk = scan.token
    db.lastScanInfo = { t = time(), kind = "Scan", state = "Komplett-Scan nicht möglich"
        .. (why and (" (" .. why .. ")") or "") .. ", normaler Scan gestartet" }
    SetStatus("Komplett-Scan nicht möglich" .. (why and (" (" .. why .. ")") or "") .. ", normaler Scan ...")
    WhenReady(function()
        if scan.active and scan.token == tk then
            scan.sending = true
            pcall(C_AuctionHouse.SendBrowseQuery, BuildBrowseQuery(scan.mode))
            scan.sending = false
        end
    end)
    C_Timer.After(SCAN_TIMEOUT, function()
        if scan.active and scan.token == tk then FinishScan(true) end
    end)
end

function Market.RequestReplicate(token)
    local ok = pcall(C_AuctionHouse.ReplicateItems)
    if not ok then return FallbackBrowse(token, "Fehler") end
    db.replicateAt = time()
    SetStatus("Komplett-Scan: warte auf alle Auktionen ...")
    -- Kommt keine Antwort (z. B. weil ein anderes Addon den Komplett-Scan gerade verbraucht hat), normal scannen
    C_Timer.After(15, function()
        if scan.active and scan.token == token and scan.kind == "REPLICATE" and not scan.repStarted then
            FallbackBrowse(token, "keine Antwort")
        end
    end)
end

-- Marktschlüssel wie beim normalen Scan ("ID:Itemlevel:Zusatz:0"); vorhandene Schlüssel aus dem
-- Verlauf haben Vorrang, damit beide Scan-Arten dieselbe Preisreihe fortschreiben
local function KeyMap()
    local map = {}
    for key in pairs(db.history) do
        local id, suf = string.match(key, "^(%d+):%-?%d+:(%-?%d+):")
        if id then map[id .. ":" .. suf] = key end
    end
    return map
end

local function ParseSuffix(link)
    if not link then return nil end
    return tonumber(string.match(link, "|Hitem:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:(%-?%d+)")) or 0
end

-- Echte Links von Items mit Zufallswerten merken (Name -> Link). Aus dem Browse-Ergebnis
-- kommt nur ItemKey + Suffix-Nummer, mit der der Client keine Werte herausgibt; mit dem
-- echten Link (Komplett-Scan, Blizzard-Auktionsfenster) klappt es.
function Market.RememberLink(link)
    if not link or not db then return false end
    local name = string.match(link, "|h%[(.-)%]|h")
    if not name then return false end
    if (ParseSuffix(link) or 0) == 0 then
        -- manche Clients tragen den Zusatz anders ein: dann zählt, ob der Name vom Grund-Item abweicht
        local id = tonumber(string.match(link, "item:(%d+)"))
        local base = id and GetInfo(id)
        if not base or base == name then return false end
    end
    local k = string.lower(name)
    local store = db.suffixLinks
    if type(store) ~= "table" then store = {}; db.suffixLinks = store; db.suffixLinksN = 0 end
    if store[k] == link then return false end
    if not store[k] then
        if (db.suffixLinksN or 0) >= 8000 then return false end
        db.suffixLinksN = (db.suffixLinksN or 0) + 1
    end
    store[k] = link
    return true
end

function Market.SuffixLink(name)
    local store = db and db.suffixLinks
    return type(store) == "table" and name and store[string.lower(name)] or nil
end

-- neue Links: geschätzte Zufallswerte verwerfen und Upgrades neu bewerten
local function LinksLearned()
    for k, c in pairs(statsCache) do
        if type(c) == "table" and c.approx then statsCache[k] = nil end
    end
    QueueEvaluate("UPGRADE")
end
Market.LinksLearned = LinksLearned

-- Für Upgrades mit nur geschätzten Zufallswerten die Auktion im Hintergrund abfragen: das
-- Suchergebnis enthält den echten Link (wird oben mitgelesen). Langsam, eine Abfrage nach der
-- anderen, nur wenn GoldFlip gerade nicht selbst scannt.
local fetch = { queue = {}, tried = {}, queued = {}, running = false, done = 0, total = 0, spin = 0 }
local SPIN = { "-", "\\", "||", "/" }

-- Fußzeilen-Text: Fortschritt der Abfrage bzw. wie viele Zufallswerte echt sind
function Market.FetchText()
    if fetch.running and fetch.total > 0 then
        return string.format("%s%s Zufallswerte prüfen: %d von %d|r", T.Hex(C.accent), SPIN[fetch.spin % 4 + 1],
            fetch.done, fetch.total)
    end
    local real, est = 0, 0
    for _, d in ipairs(deals.UPGRADE) do
        if d.key and KeySuffix(d.key) ~= 0 then
            if d.approx then est = est + 1 else real = real + 1 end
        end
    end
    if real + est == 0 then return "" end
    if est == 0 then return string.format("%sZufallswerte alle echt|r", T.Hex(C.muted)) end
    return string.format("Zufallswerte: %d echt, %s%d geschätzt|r", real, T.Hex(C.orange), est)
end

-- Kreisel drehen und nur die Fußzeile neu schreiben (kein ganzes Neuzeichnen)
local function SpinTick()
    if not fetch.running then
        if ui and currentTab == "UPGRADE" then ui.status2:SetText(Market.FetchText()) end
        return
    end
    fetch.spin = fetch.spin + 1
    if ui and ui:IsShown() and currentTab == "UPGRADE" then ui.status2:SetText(Market.FetchText()) end
    C_Timer.After(0.25, SpinTick)
end

local function FetchStep()
    local A = C_AuctionHouse
    if not ahOpen or not A or not A.SendSearchQuery or #fetch.queue == 0 then
        fetch.running = false
        fetch.queue, fetch.queued, fetch.done, fetch.total = {}, {}, 0, 0
        SpinTick()
        return
    end
    if scan.active or (A.IsThrottledMessageSystemReady and not A.IsThrottledMessageSystemReady()) then
        C_Timer.After(1.5, FetchStep)
        return
    end
    local d = table.remove(fetch.queue, 1)
    fetch.done = fetch.done + 1
    fetch.tried[d.key] = true
    local ik = ParseKey(d.key)
    if ik then
        local sorts = { { sortOrder = (Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0,
                          reverseSort = false } }
        pcall(A.SendSearchQuery, ik, sorts, true)
    end
    C_Timer.After(1.2, FetchStep)
end

function Market.FetchRealStats(list)
    if not ahOpen then return end
    for _, d in ipairs(list) do
        if d.approx and d.key and KeySuffix(d.key) ~= 0 and not fetch.tried[d.key] and not fetch.queued[d.key]
            and #fetch.queue < 40 then
            fetch.queued[d.key] = true
            fetch.queue[#fetch.queue + 1] = d
            fetch.total = fetch.total + 1
        end
    end
    if #fetch.queue > 0 and not fetch.running then
        fetch.running = true
        C_Timer.After(1, FetchStep)
        SpinTick()
    end
end

do -- Blizzard-Auktionsfenster: Links der angezeigten Auktionen mitlesen (klassisch und modern)
    local lf = CreateFrame("Frame")
    pcall(lf.RegisterEvent, lf, "AUCTION_ITEM_LIST_UPDATE")
    pcall(lf.RegisterEvent, lf, "ITEM_SEARCH_RESULTS_UPDATED")
    pcall(lf.RegisterEvent, lf, "ITEM_SEARCH_RESULTS_ADDED")
    lf:SetScript("OnEvent", function(_, event, itemKey)
        if not db then return end
        if event ~= "AUCTION_ITEM_LIST_UPDATE" then
            local A = C_AuctionHouse
            if type(itemKey) ~= "table" or not A or not A.GetNumItemSearchResults or not A.GetItemSearchResultInfo then
                return
            end
            local ok, n = pcall(A.GetNumItemSearchResults, itemKey)
            if not ok or type(n) ~= "number" then return end
            local learned = false
            for i = 1, math.min(n, 50) do
                local ok2, info = pcall(A.GetItemSearchResultInfo, itemKey, i)
                if ok2 and type(info) == "table" and Market.RememberLink(info.itemLink) then learned = true end
            end
            if learned then LinksLearned() end
            return
        end
        if not GetNumAuctionItems or not GetAuctionItemLink then return end
        local ok, n = pcall(GetNumAuctionItems, "list")
        if not ok or type(n) ~= "number" then return end
        local learned = false
        for i = 1, math.min(n, 200) do
            local ok2, link = pcall(GetAuctionItemLink, "list", i)
            if ok2 and Market.RememberLink(link) then learned = true end
        end
        if learned then LinksLearned() end
    end)
end

-- Marktpreis laut Auctionator (falls installiert): exakt per Link bei Zufallswerten, sonst per Item.
-- Zweiter Rückgabewert: true, wenn der Preis genau zu dieser Variante gehört.
function Market.AuctionatorPrice(e)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if type(api) ~= "table" then return nil end
    local suffix = e.key and KeySuffix(e.key) or 0
    if suffix ~= 0 then
        local real = Market.SuffixLink(DisplayName(e))
        if real and api.GetAuctionPriceByItemLink then
            local ok, p = pcall(api.GetAuctionPriceByItemLink, "GoldFlip", real)
            if ok and type(p) == "number" and p > 0 then return p, true end
        end
    end
    if api.GetAuctionPriceByItemID then
        local ok, p = pcall(api.GetAuctionPriceByItemID, "GoldFlip", e.itemID)
        if ok and type(p) == "number" and p > 0 then return p, suffix == 0 end
    end
    return nil
end

local function IsGear(itemID)
    local equipLoc = GetInstant(itemID)
    return equipLoc ~= nil and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE"
end

local function BuildKey(map, itemID, suffix, link)
    local k = map[itemID .. ":" .. suffix]
    if k then return k end
    local ilvl = 0
    if IsGear(itemID) then
        local _, _, _, base = C_Item.GetItemInfo(itemID)
        ilvl = base or 0
        if ilvl == 0 and C_Item.GetDetailedItemLevelInfo then
            local ok, lv = pcall(C_Item.GetDetailedItemLevelInfo, link or itemID)
            if ok and lv then ilvl = lv end
        end
    end
    k = string.format("%d:%d:%d:0", itemID, ilvl, suffix)
    map[itemID .. ":" .. suffix] = k
    return k
end

-- Vergleichspreis aus dem aktuellen Angebot: Ohne die billigste Auktion, Preis, unter dem
-- ein Viertel der übrigen Stückzahl liegt. Liegt das billigste Angebot deutlich darunter,
-- ist es ein Ausreißer und damit ein Snipe; liegen mehrere Angebote ähnlich tief, nicht.
function Market.RefPrice(list)
    table.sort(list, function(a, b) return a[1] < b[1] end)
    if #list < 3 then return nil end
    local rest = 0
    for i = 2, #list do rest = rest + list[i][2] end
    local need, cum = rest * 0.25, 0
    for i = 2, #list do
        cum = cum + list[i][2]
        if cum >= need then return list[i][1] end
    end
    return list[#list][1]
end

local function FinishReplicate(token, groups, order, total)
    if not (scan.active and scan.token == token) then return end
    local results, instant = {}, {}
    for _, key in ipairs(order) do
        local g = groups[key]
        local id, ilvl, suf = string.match(key, "^(%d+):(%-?%d+):(%-?%d+)")
        local ref = Market.RefPrice(g.list) -- sortiert auch
        results[#results + 1] = {
            itemKey = { itemID = tonumber(id), itemLevel = tonumber(ilvl), itemSuffix = tonumber(suf), battlePetSpeciesID = 0 },
            minPrice = math.max(1, math.floor(g.list[1][1] + 0.5)), totalQuantity = g.units,
        }
        if ref then instant[key] = math.floor(ref + 0.5) end
    end
    scan.results = results
    scan.repCount = total
    lastScan.instant, lastScan.instantAt = instant, time()
    FinishScan(false)
end

function Market.ProcessReplicate(token)
    local A = C_AuctionHouse
    local total = A.GetNumReplicateItems() or 0
    local map = KeyMap()
    local groups, order, pending = {}, {}, {}
    local learnedLinks = false
    -- final: fehlt der Link noch immer, ohne Zusatz zählen
    local function add(i, final)
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID, hasAll = A.GetReplicateItemInfo(i)
        if not itemID or not count or count <= 0 or not buyout or buyout <= 0 then return true end -- nur Gebote
        local link = A.GetReplicateItemLink and A.GetReplicateItemLink(i)
        if link and not string.find(link, "|Hitem:") then return true end -- Kampfhaustiere u. Ä.
        local suffix = ParseSuffix(link)
        if not suffix then
            if not final and not hasAll and IsGear(itemID) then return false end -- Zufallswerte noch unbekannt
            suffix = 0
        end
        if suffix ~= 0 and Market.RememberLink(link) then learnedLinks = true end
        local key = BuildKey(map, itemID, suffix, link)
        local g = groups[key]
        if not g then
            g = { list = {}, units = 0 }
            groups[key] = g
            order[#order + 1] = key
        end
        g.list[#g.list + 1] = { buyout / count, count }
        g.units = g.units + count
        return true
    end
    local function fail(err)
        Print("Komplett-Scan fehlgeschlagen: " .. tostring(err))
        FallbackBrowse(token, "Fehler")
    end
    local function retry(tries)
        if not (scan.active and scan.token == token) then return end
        local still = {}
        local final = tries >= 5
        local ok, err = pcall(function()
            for _, i in ipairs(pending) do if not add(i, final) then still[#still + 1] = i end end
        end)
        if not ok then return fail(err) end
        pending = still
        if #pending > 0 then
            SetStatus(string.format("Komplett-Scan: lade %d Itemdaten nach ...", #pending))
            C_Timer.After(1, function() retry(tries + 1) end)
        else
            local ok, err = pcall(FinishReplicate, token, groups, order, total)
            if not ok then fail(err) end
            if learnedLinks then LinksLearned() end
        end
    end
    local i = 0
    local function step()
        if not (scan.active and scan.token == token) then return end
        local ok, err = pcall(function()
            local stop = math.min(total, i + CHUNK)
            while i < stop do
                if not add(i) then pending[#pending + 1] = i end
                i = i + 1
            end
        end)
        if not ok then return fail(err) end
        SetStatus(string.format("Komplett-Scan: %d / %d Auktionen", i, total))
        if i < total then
            C_Timer.After(0, step)
        elseif #pending > 0 then
            C_Timer.After(1, function() retry(1) end)
        else
            local ok, err = pcall(FinishReplicate, token, groups, order, total)
            if not ok then fail(err) end
            if learnedLinks then LinksLearned() end
        end
    end
    step()
end

function Market.OnReplicate()
    if scan.active then
        if scan.kind == "REPLICATE" and not scan.repStarted then
            scan.repStarted = true
            local token = scan.token
            Market.ProcessReplicate(token)
            -- Hängt die Verarbeitung (z. B. Itemdaten kommen nie), normal weiterscannen
            C_Timer.After(120, function()
                if scan.active and scan.token == token and scan.kind == "REPLICATE" then
                    FallbackBrowse(token, "zu langsam")
                end
            end)
        end
        return
    end
    -- Ein anderes Addon (z. B. Auctionator) hat gerade einen Komplett-Scan geholt: mitlesen.
    -- Nachlade-Ereignisse danach kommen innerhalb der Sperrzeit und werden ignoriert.
    if ahOpen and db.settings.useReplicate and time() - (db.replicateAt or 0) >= 600
        and (C_AuctionHouse.GetNumReplicateItems() or 0) > 0 then
        StartScan("MARKET", scan.loop, true)
    end
end

---------------------------------------------------------------------------
-- Dauerscan
---------------------------------------------------------------------------

function Market.ScheduleLoop()
    if not scan.loop then return end
    scan.loopToken = (scan.loopToken or 0) + 1
    local tk = scan.loopToken
    C_Timer.After(db.settings.loopPause, function()
        if scan.loop and tk == scan.loopToken and ahOpen and not scan.active and not scan.paused then
            StartScan("MARKET", true)
        end
    end)
end

-- Klick auf eine Zeile oder eine andere AH-Suche: Scan anhalten, Treffer behalten.
-- Die AH-Suche ersetzt die Browse-Ergebnisse; weiterblättern geht danach nicht.
-- "Scan fortsetzen" startet die Abfrage neu, bisherige Treffer bleiben dabei stehen.
function Market.RecordPartialSeason(results)
    for _, r in ipairs(results) do
        local itemKey = r.itemKey
        if itemKey and itemKey.itemID and r.minPrice and r.minPrice > 0 then
            local key = ItemKeyString(itemKey)
            if ns.L.RecordSeason(db, key, itemKey.itemID, r.minPrice, r.totalQuantity or 0) then
                Market.seasonCache[key] = nil
            end
        end
    end
end

function Market.PauseScan(reason)
    if scan.paused then return end
    if scan.active and scan.kind ~= "REPLICATE" then
        -- schon gesehene Seiten zählen für die Abdeckung: in dieser Stunde wurde gescannt
        -- und die Items darauf für den Rhythmus (jedes Item steht mit seinem Mindestpreis nur
        -- einmal in der Liste, die Werte sind also auch bei halbem Scan vollständig). Sonst ist
        -- die Stunde im Raster markiert, zählt aber für kein Item.
        if scan.mode == "MARKET" and scan.acc and #scan.acc > 0 then
            pcall(ns.L.RecordCoverage, db)
            pcall(Market.RecordPartialSeason, scan.acc)
        end
        scan.pausedMode, scan.pausedAuto = scan.mode, scan.auto
        scan.active = false
        scan.token = scan.token + 1 -- ausstehende Seiten und Zeitlimits verwerfen
    elseif scan.loop then
        -- Dauerscan wartet gerade oder holt einen Komplett-Scan (der läuft zu Ende)
        scan.pausedMode, scan.pausedAuto = "MARKET", true
    else
        return
    end
    scan.paused = true
    scan.loopToken = (scan.loopToken or 0) + 1
    db.lastScanInfo = { t = time(), kind = "Scan", state = "angehalten (" .. reason .. ")" }
    SetStatus("Scan angehalten (" .. reason .. "): Treffer bleiben stehen. „Scan fortsetzen“ macht weiter.")
    RefreshUI()
end

function Market.ResumeScan()
    local mode, auto = scan.pausedMode or "MARKET", scan.pausedAuto
    scan.paused = false
    scan.keepAlerts = true
    StartScan(mode, (auto or (scan.loop and mode == "MARKET")) and true or false)
end

function Market.ClearResults()
    local m = currentTab == "UPGRADE" and "UPGRADE" or "MARKET"
    if scan.active and scan.mode == m then AbortScan("Liste geleert") end
    if scan.paused and scan.pausedMode == m then scan.paused = false end
    wipe(lastScan[m])
    if m == "MARKET" then
        lastScan.instant = nil
        wipe(deals.SNIPE)
        wipe(deals.VENDOR)
    else
        wipe(deals.UPGRADE)
    end
    SetStatus("Liste geleert. Preisverlauf, Rhythmus, Log und Finanzen bleiben erhalten.")
    RefreshUI()
end

-- Sucht jemand anderes im AH (Blizzard-Suchleiste, Auctionator ...), hält das den Scan an,
-- statt dessen Ergebnisse als Scan zu werten
if hooksecurefunc and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
    pcall(hooksecurefunc, C_AuctionHouse, "SendBrowseQuery", function()
        if not scan.sending and scan.active and scan.kind ~= "REPLICATE" then
            Market.PauseScan("andere Suche im AH")
        end
    end)
end

function Market.ToggleLoop()
    if scan.loop then
        scan.loop = false
        if scan.paused and not scan.active and scan.pausedMode == "MARKET" and scan.pausedAuto then
            scan.pausedAuto = false
        end
        scan.loopToken = (scan.loopToken or 0) + 1
        Print("Dauerscan beendet.")
        if not scan.active then SetStatus("Dauerscan beendet.") end
    else
        if not ahOpen then
            Print("Öffne zuerst das Auktionshaus.")
            return
        end
        scan.loop = true
        scan.alerted, scan.logged = {}, {}
        if scan.paused then
            scan.paused = false
            scan.keepAlerts = true
        end
        Print(string.format("Dauerscan läuft, %d s Pause zwischen den Scans. Neue Deals werden einmal gemeldet.",
            db.settings.loopPause))
        if scan.active then
            scan.auto = true
        else
            StartScan("MARKET", true)
        end
    end
    RefreshUI()
end

end

do -- Liste: nur die sichtbaren Zeilen zeichnen (bei Hunderten Treffern sonst sehr langsam)
local function RenderRow(row, d, i, ctx)
    local log, finView, tabColor = ctx.log, ctx.finView, ctx.tabColor
    row.deal = d
    if i % 2 == 0 then row.stripe:Show() else row.stripe:Hide() end
        local rowColor = (d.viewRow and VIEWS[d.viewRow].accent(d)) or (log and TAB_COLORS[d.kind])
            or (finView == "TX" and TX_COLORS[d.kind]) or tabColor
        row.accent:SetColorTexture(rowColor[1], rowColor[2], rowColor[3], 0.7)
        if d.top then
            row.topGlow:Show(); row.accent:SetWidth(4)
            row.accent:SetColorTexture(C.yellow[1], C.yellow[2], C.yellow[3], 1)
        else
            row.topGlow:Hide(); row.accent:SetWidth(2)
        end
        row.icon:SetTexture((d.itemID and GetIcon(d.itemID))
            or (d.mixed and "Interface\\Icons\\INV_Misc_Coin_01") or "Interface\\Icons\\INV_Misc_QuestionMark")
        local name, quality, complete = nil, nil, true
        if d.itemID then quality = select(3, GetInfo(d.itemID)) end
        name, complete = DisplayName(d)
        local qc = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
        if qc and qc.r then
            row.iconBorder:SetColorTexture(qc.r, qc.g, qc.b, 0.9)
        else
            row.iconBorder:SetColorTexture(C.border[1], C.border[2], C.border[3], 1)
        end
        local text
        if name then
            text = qc and qc.hex and (qc.hex .. name .. "|r") or name
        else
            text = T.Hex(C.muted) .. "Lade Item #" .. tostring(d.itemID) .. " ...|r"
        end
        if not complete then
            text = text .. T.Hex(C.muted) .. "  (Variante lädt ...)|r"
        end
        if d.slow then text = text .. T.Hex(C.orange) .. "  langsam|r" end
        if d.instant then text = text .. T.Hex(C.muted) .. "  ohne Verlauf|r" end
        if d.seasonRow and d.preliminary then text = text .. T.Hex(C.orange) .. "  Tendenz|r" end
        if d.overBudget then text = text .. T.Hex(C.red) .. "  über Budget|r" end
        if d.top then text = text .. T.Hex(C.yellow) .. "  TOP-DEAL|r" end
        if Market.IsWatched(d) then text = text .. T.Hex(C.teal) .. "  gemerkt|r" end
        if d.kind == "UPGRADE" then
            row.level:SetText((d.ilvl and d.ilvl > 0) and tostring(d.ilvl) or (T.Hex(C.muted) .. "-|r"))
            row.level:Show()
            row.name:SetWidth(COL_LEVEL_R - 34 - 70)
        else
            row.level:Hide()
            row.name:SetWidth(COL_PRICE_R - 34 - 118)
        end
        if log and (d.seen or 0) > 1 then
            text = text .. T.Hex(C.muted) .. "  " .. d.seen .. "x|r"
        end
        if finView == "TX" and (d.count or 1) > 1 then
            text = text .. T.Hex(C.muted) .. "  x" .. d.count .. "|r"
        end
        if d.viewRow then
            VIEWS[d.viewRow].render(row, d, text)
        else
        row.name:SetText(text)
        if d.price then row.price:SetText(Money(d.price)) end
        if finView == "TX" then
            local a = d.effAmount or d.amount
            row.price:SetText((d.kind == "USE") and (T.Hex(C.muted) .. "selbst genutzt|r")
                or (d.kind == "BUY") and SignedMoney(-a) or SignedMoney(a))
            row.ratio:SetText(T.Hex(C.muted) .. FormatTime(d.t) .. "|r")
            row.ratio:Show()
            row.value:SetText(d.profit and SignedMoney(d.profit) or (T.Hex(C.muted) .. "-|r"))
        elseif finView == "RHYTHM" then
            row.price:SetText(string.format("%s  %s%+.0f %%|r", d.buyLabel, T.Hex(C.green), d.buyPct))
            row.ratio:SetText(string.format("%s+%.0f %%|r", T.Hex(C.accent), d.spread))
            row.ratio:Show()
            row.value:SetText(string.format("%s  %s%+.0f %%|r", d.sellLabel, T.Hex(C.yellow), d.sellPct))
        elseif finView == "PRICES" then
            row.price:SetText(Money(d.price))
            local c = d.change > 0.5 and C.green or (d.change < -0.5 and C.red or C.muted)
            row.ratio:SetText(string.format("%s%+.0f %%|r", T.Hex(c), d.change))
            row.ratio:Show()
            row.value:SetText(Money(d.before))
        elseif log then
            row.ratio:SetText(T.Hex(C.muted) .. FormatTime(d.time) .. "|r")
            row.ratio:Show()
            row.value:SetText(Money(d.profit))
        elseif d.kind == "UPGRADE" then
            local c = d.ratio <= 1 and C.green or (d.ratio <= 1.5 and C.yellow or C.orange)
            row.ratio:SetText(string.format("%s%.2fx|r", T.Hex(c), d.ratio))
            row.ratio:Show()
            if d.equipped then
                local hex = T.Hex(d.unsure and C.orange or C.green)
                local q = d.unsure and "?" or ""
                if d.pct then
                    row.value:SetText(string.format("%s+%.0f %%%s|r", hex, d.pct, q))
                elseif d.noStats then
                    row.value:SetText(string.format("%s+%.0f%s|r", hex, d.gain, q))
                else
                    row.value:SetText(T.Hex(C.green) .. "leerer Slot|r")
                end
            else
                row.value:SetText(string.format("%.0f", d.score))
            end
        else
            row.ratio:Hide()
            row.value:SetText(Money(d.profit))
        end
        end
        row:Show()
end

function Market.RenderRows()
    local ctx = ui and ui.renderCtx
    if not ctx then return end
    local list, rows = ctx.list, ui.rows
    local top = ui.scroll.bar:GetValue() or 0
    local h = ui.scroll:GetHeight() or 0
    if h < ROW_HEIGHT then h = 30 * ROW_HEIGHT end
    local first = math.max(1, math.floor(top / ROW_HEIGHT) + 1)
    local last = math.min(#list, first + math.ceil(h / ROW_HEIGHT) + 1)
    local used = 0
    for i = first, last do
        used = used + 1
        local row = rows[used]
        if not row then
            row = CreateRow(ui.content, used)
            rows[used] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
        row:SetPoint("RIGHT", ui.content, "RIGHT", 0, 0)
        RenderRow(row, list[i], i, ctx)
    end
    for j = used + 1, #rows do
        rows[j].deal = nil
        rows[j]:Hide()
    end
end
end

do -- Kategorien für Snipes und Vendor (Mehrfachauswahl; keine Auswahl = alles)
Market.CATS = {
    { id = "GEAR",   label = "Ausrüstung", tip = "Waffen, Rüstung, Schmuck" },
    { id = "TRADE",  label = "Handwerk",   tip = "Handwerkswaren: Stoff, Erz, Leder, Kräuter, Edelsteine ..." },
    { id = "CONS",   label = "Verbrauch",  tip = "Tränke, Essen, Verbände, Schriftrollen, Munition, Reagenzien" },
    { id = "RECIPE", label = "Rezepte",    tip = "Rezepte, Muster, Pläne, Formeln, Bücher" },
    { id = "PET",    label = "Haustiere",  tip = "Haustiere und Reittiere" },
    { id = "OTHER",  label = "Sonstiges",  tip = "Taschen, Köcher, Questitems, Schlüssel und alles andere" },
}
local CLASS_CAT = { [2] = "GEAR", [4] = "GEAR", [7] = "TRADE", [3] = "TRADE", [0] = "CONS", [5] = "CONS",
                    [6] = "CONS", [8] = "CONS", [9] = "RECIPE", [17] = "PET" }
local catCache = {}

function Market.Category(itemID)
    if not itemID then return "OTHER" end
    local c = catCache[itemID]
    if c then return c end
    local _, classID, subclassID = GetInstant(itemID)
    if classID == nil then return "OTHER" end -- noch unbekannt: nicht merken
    if classID == 15 and (subclassID == 2 or subclassID == 5) then
        c = "PET"
    else
        c = CLASS_CAT[classID] or "OTHER"
    end
    catCache[itemID] = c
    return c
end

-- Tabs nach Inhalt verteilen: jeder so breit wie Icon, Name und Zähler, Rest gleichmäßig
function Market.LayoutTabs()
    local tabs = ui.tabs
    local avail, gap = FRAME_W - 2 * (PAD - 6), 2
    local nat, sum = {}, 0
    for i, b in ipairs(tabs) do
        nat[i] = b:Measure()
        sum = sum + nat[i]
    end
    local pad = (avail - sum - gap * (#tabs - 1)) / #tabs -- Innenabstand je Tab
    if pad < 8 and not Market.tabsSmall then
        -- zu eng (große Zahlen oder breite Schrift): Tab-Schrift eine Stufe kleiner
        Market.tabsSmall = true
        for _, b in ipairs(tabs) do
            local font = b.label.GetFont and b.label:GetFont()
            if font then b.label:SetFont(font, 12, "") end
        end
        return Market.LayoutTabs()
    end
    local x = PAD - 6
    for i, b in ipairs(tabs) do
        local w = math.floor(nat[i] + math.max(pad, 4))
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", x, 0)
        b:Layout()
        x = x + w + gap
    end
end

function Market.CatAllowed(kind, itemID)
    local q = db and db.qualFilter and db.qualFilter[kind]
    if q and next(q) and not q[Market.Quality(itemID) or -1] then return false end
    local sel = db and db.catFilter and db.catFilter[kind]
    if not sel or not next(sel) then return true end
    return sel[Market.Category(itemID)] == true
end

-- Seltenheit (0 grau ... 4 episch); nil, solange das Item nicht geladen ist
function Market.Quality(itemID)
    if not itemID then return nil end
    return select(3, GetInfo(itemID))
end

Market.QUALS = {
    { q = 0, label = "Schlecht", color = { 0.62, 0.62, 0.62 } },
    { q = 1, label = "Gewöhnlich", color = { 1, 1, 1 } },
    { q = 2, label = "Selten", color = { 0.12, 1, 0 } },
    { q = 3, label = "Rar", color = { 0, 0.44, 0.87 } },
    { q = 4, label = "Episch", color = { 0.64, 0.21, 0.93 } },
}

-- Eine Reihe Seltenheits-Knöpfe (Mehrfachauswahl; keine Auswahl = alle)
-- allW/allLabel: optional schmaler "Alle"-Knopf vorn (die übrigen teilen sich den Rest)
function Market.CreateQualRow(parent, x, y, width, tabFn, from, allW, allLabel)
    local row = { quals = {} }
    local list = {}
    for _, q in ipairs(Market.QUALS) do if q.q >= (from or 0) then list[#list + 1] = q end end
    local n = #list + 1
    local bw = math.floor((width - (n - 1) * 4) / n)
    local aw = allW or bw
    if allW then bw = math.floor((width - aw - #list * 4) / #list) end
    row.all = T.Button(parent, allLabel or "Alle Seltenheiten", aw, 24)
    row.all:SetPoint("TOPLEFT", x, y)
    row.all:SetScript("OnClick", function()
        wipe(db.qualFilter[tabFn()])
        ui.scroll:ScrollToTop()
        RefreshUI()
    end)
    T.Tooltip(row.all, "Alle Seltenheiten", "Zeigt wieder Items jeder Seltenheit. Mit den farbigen Knöpfen daneben "
        .. "nur bestimmte, z. B. nur rare (blaue); mehrere gleichzeitig möglich.")
    for i, q in ipairs(list) do
        -- letzter Knopf nimmt den Rest, damit die Reihe bündig mit den Zeilen darüber abschließt
        local bx = aw + 4 + (i - 1) * (bw + 4)
        local b = T.Button(parent, "", (i == #list) and (width - bx) or bw, 24)
        b:SetPoint("TOPLEFT", x + bx, y)
        b.q, b.qLabel = q.q, string.format("|cff%02x%02x%02x%s|r", math.floor(q.color[1] * 255),
            math.floor(q.color[2] * 255), math.floor(q.color[3] * 255), q.label)
        b:SetText(b.qLabel)
        b:SetScript("OnClick", function()
            local sel = db.qualFilter[tabFn()]
            sel[q.q] = (not sel[q.q]) or nil
            ui.scroll:ScrollToTop()
            RefreshUI()
        end)
        row.quals[#row.quals + 1] = b
    end
    function row:Refresh(dealList)
        local sel = db.qualFilter[tabFn()] or {}
        local counts = {}
        for _, d in ipairs(dealList or {}) do
            local qq = Market.Quality(d.itemID)
            if qq then counts[qq] = (counts[qq] or 0) + 1 end
        end
        self.all:SetActive(not next(sel))
        for _, b in ipairs(self.quals) do
            local c = counts[b.q] or 0
            b:SetText(c > 0 and string.format("%s  %s%d|r", b.qLabel, T.Hex(C.muted), c) or b.qLabel)
            b:SetActive(sel[b.q] == true)
        end
    end
    return row
end

function Market.CreateCatControls(f)
    local c = CreateFrame("Frame", nil, f)
    c:SetPoint("TOPLEFT", PAD, -128)
    c:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    c:SetHeight(34)
    T.Panel(c, C.panel)
    c:SetHeight(62)
    -- gleiches Raster wie im Upgrades-Tab: Beschriftungen links, vorn je ein schmaler "Alle"-Knopf
    local inner = FRAME_W - 2 * PAD - 12
    local LW, AW = 86, 70
    local X0, CW = 6 + LW, inner - LW
    for i, text in ipairs({ "KATEGORIE", "SELTENHEIT" }) do
        local l = T.Text(c, 10, C.muted)
        l:SetPoint("TOPLEFT", 10, (i == 1 and -5 or -33) - 7)
        l:SetText(text)
    end
    local bw = math.floor((CW - AW - #Market.CATS * 4) / #Market.CATS)
    c.gridX0, c.gridAW, c.gridCW = X0, AW, CW
    c.all = T.Button(c, "Alle", AW, 24)
    c.all:SetPoint("TOPLEFT", X0, -5)
    c.all:SetScript("OnClick", function()
        wipe(db.catFilter[currentTab])
        ui.scroll:ScrollToTop()
        RefreshUI()
    end)
    T.Tooltip(c.all, "Alle Kategorien", "Zeigt wieder alles. Mit den Knöpfen daneben kannst du eine oder mehrere "
        .. "Kategorien auswählen; dann gelten auch die Großer-Deal-Meldungen nur für diese.")
    c.cats = {}
    local x = X0 + AW + 4
    for ci, cat in ipairs(Market.CATS) do
        -- letzter Knopf nimmt den Rest (bündig mit der Seltenheits-Reihe darunter)
        local b = T.Button(c, cat.label, (ci == #Market.CATS) and (6 + inner - x) or bw, 24)
        b:SetPoint("TOPLEFT", x, -5)
        b.cat, b.catLabel = cat.id, cat.label
        b:SetScript("OnClick", function()
            local sel = db.catFilter[currentTab]
            sel[cat.id] = (not sel[cat.id]) or nil
            ui.scroll:ScrollToTop()
            RefreshUI()
        end)
        T.Tooltip(b, cat.label, cat.tip .. ". Klick wählt die Kategorie an oder ab, mehrere sind möglich.")
        c.cats[#c.cats + 1] = b
        x = x + bw + 4
    end
    c.qual = Market.CreateQualRow(c, X0, -33, CW, function() return currentTab end, 0, AW, "Alle")
    c:Hide()
    return c
end

function Market.RefreshCatControls(c)
    local sel = db.catFilter[currentTab] or {}
    local counts = {}
    for _, d in ipairs(deals[currentTab] or {}) do
        local k = Market.Category(d.itemID)
        counts[k] = (counts[k] or 0) + 1
    end
    c.all:SetActive(not next(sel))
    for _, b in ipairs(c.cats) do
        local n = counts[b.cat] or 0
        b:SetText(n > 0 and string.format("%s  %s%d|r", b.catLabel, T.Hex(C.muted), n) or b.catLabel)
        b:SetActive(sel[b.cat] == true)
    end
    -- Breiten nach Inhalt (große Zahlen wie "Ausrüstung 1239" sonst abgeschnitten), Rest gleichmäßig
    if c.gridX0 then
        local nat, sum = {}, 0
        for i, b in ipairs(c.cats) do
            local l = b.label
            local w = (l.GetUnboundedStringWidth and l:GetUnboundedStringWidth()) or l:GetStringWidth() or 0
            nat[i] = w + 12
            sum = sum + nat[i]
        end
        local n = #c.cats
        local x0 = c.gridX0 + c.gridAW + 4
        local avail = c.gridCW - c.gridAW - 4 - (n - 1) * 4
        local extra = math.max(0, (avail - sum) / n)
        local x = x0
        for i, b in ipairs(c.cats) do
            local w = (i == n) and (x0 + avail + (n - 1) * 4 - x) or math.floor(nat[i] + extra)
            b:SetWidth(w)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", x, -5)
            x = x + w + 4
        end
    end
    c.qual:Refresh(deals[currentTab])
end
end

do -- Änderungsprotokoll ("Neu"-Knopf oben rechts)
local function CurrentVersion()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = pcall(get or function() end, ADDON_NAME, "Version")
    if ok and type(v) == "string" and v ~= "" then return v end
    return ns.CHANGELOG and ns.CHANGELOG[1] and ns.CHANGELOG[1].version or "?"
end
Market.CurrentVersion = CurrentVersion

-- Knopf leuchten lassen, solange die aktuelle Version noch nicht angesehen wurde
function Market.RefreshNewsButton()
    if not ui or not ui.newsBtn then return end
    ui.newsBtn:SetActive(db.seenVersion ~= CurrentVersion())
end

local function Build()
    local p = CreateFrame("Frame", nil, ui)
    p:SetPoint("TOPLEFT", 1, -41)
    p:SetPoint("BOTTOMRIGHT", -1, 1)
    p:SetFrameLevel((ui:GetFrameLevel() or 0) + 40)
    p:EnableMouse(true)
    T.Panel(p, { C.bg[1], C.bg[2], C.bg[3], 1 })
    local title = T.Text(p, 16, C.accent)
    title:SetPoint("TOPLEFT", PAD, -14)
    title:SetText("Was ist neu?")
    local sub = T.Text(p, 11, C.muted)
    sub:SetPoint("LEFT", title, "RIGHT", 10, -1)
    sub:SetText("Installiert: Version " .. CurrentVersion())
    local close = T.Button(p, "Schließen", 100, 24)
    close:SetPoint("TOPRIGHT", -PAD, -10)
    close:SetScript("OnClick", function() p:Hide() end)

    local sf = T.ScrollList(p, 20)
    sf:SetPoint("TOPLEFT", PAD, -48)
    sf:SetPoint("BOTTOMRIGHT", -PAD - 10, PAD)
    local content = sf.content
    local w = FRAME_W - 2 * PAD - 30
    local y = 0
    for i, entry in ipairs(ns.CHANGELOG or {}) do
        local head = T.Text(content, 14, i == 1 and C.accent or C.text)
        head:SetPoint("TOPLEFT", 0, -y)
        head:SetText("Version " .. entry.version .. (i == 1 and "  " .. T.Hex(C.muted) .. "(aktuell)|r" or ""))
        y = y + 22
        for _, item in ipairs(entry.items) do
            local dot = T.Text(content, 12, C.accent)
            dot:SetPoint("TOPLEFT", 6, -y)
            dot:SetText("•")
            local t = T.Text(content, 12, C.text)
            t:SetPoint("TOPLEFT", 20, -y)
            t:SetWidth(w - 20)
            t:SetJustifyH("LEFT")
            t:SetWordWrap(true)
            t:SetText(item)
            local h = t:GetStringHeight()
            if not h or h < 14 then h = 14 end
            y = y + h + 5
        end
        y = y + 12
        if i < #ns.CHANGELOG then
            local line = T.Line(content, C.border)
            line:SetPoint("TOPLEFT", 0, -(y - 7))
            line:SetPoint("RIGHT", content, "RIGHT", 0, 0)
        end
    end
    sf:UpdateRange(y)
    p.scroll = sf
    p:Hide()
    return p
end

local panel
function Market.ToggleChangelog(show)
    if not ui then return end
    if not panel then panel = Build(); ui.changelog = panel end
    local p = panel
    if show == nil then show = not p:IsShown() end
    if show then
        p:Show()
        p.scroll:ScrollToTop()
        db.seenVersion = CurrentVersion()
        Market.RefreshNewsButton()
    else
        p:Hide()
    end
end
end

do -- Einführung: Schritt für Schritt durch die Oberfläche
local function TabButton(id)
    for _, b in ipairs(ui.tabs) do if b.tab.id == id then return b end end
end

local STEPS = {
    { title = "Willkommen bei GoldFlip",
      text = "GoldFlip sucht im Auktionshaus nach Gelegenheiten, Gold zu verdienen: Items unter Wert (Snipes), "
          .. "Items, die der Händler teurer ankauft (Vendor-Flips), günstige Upgrades und lohnende Rezepte.\n\n"
          .. "Diese Einführung zeigt dir in etwa zwei Minuten das Wichtigste. Du findest sie jederzeit wieder "
          .. "hinter dem ?-Knopf oben rechts." },
    { tab = "SNIPE", target = function() return ui.scanBtn end, title = "Markt scannen",
      text = "Öffne das Auktionshaus und klicke hier. GoldFlip holt alle Angebote, wenn möglich per Komplett-Scan "
          .. "in wenigen Sekunden, sonst Seite für Seite. Treffer erscheinen schon während des Scans, und jeder "
          .. "Scan macht die Preise genauer." },
    { tab = "SNIPE", target = function() return ui.loopBtn end, title = "Dauerscan",
      text = "Scannt immer wieder, solange das Auktionshaus offen ist. Neue Deals meldet GoldFlip einmal im Chat, "
          .. "mit Ton. Gekauft wird nie automatisch, das machst immer du." },
    { tab = "SNIPE", target = function() return TabButton("SNIPE") end, title = "Snipes",
      text = "Items deutlich unter ihrem üblichen Preis. Der übliche Preis stammt aus deinen früheren Scans; nach "
          .. "einem Komplett-Scan erkennt GoldFlip Snipes auch sofort („ohne Verlauf“). Der Gewinn ist schon nach "
          .. "AH-Gebühr und Einstellgebühr gerechnet." },
    { tab = "SNIPE", target = function() return ui.scroll end, inside = true, title = "Die Liste bedienen",
      text = "Klick: im AH suchen; Items mit Zusatz („... des Adlers“) öffnen direkt zum Kaufen. Ein laufender "
          .. "Scan wird dabei nur angehalten.\nRechtsklick: Item ignorieren.\nStrg+Klick: mit Zielpreis auf die "
          .. "Merkliste.\nMaus drüber: Details. Klick auf eine Spaltenüberschrift sortiert." },
    { tab = "SNIPE", target = function() return ui.catCtl end, title = "Kategorien",
      text = "Zeige nur Ausrüstung, Handwerk, Rezepte, Haustiere und so weiter, darunter nach Seltenheit (z. B. nur "
          .. "rare, also blaue Items). Mehrere gleichzeitig möglich, „Alle“ zeigt wieder alles. Die Großer-Deal-"
          .. "Meldungen richten sich ebenfalls danach." },
    { tab = "VENDOR", target = function() return TabButton("VENDOR") end, title = "Vendor-Flips",
      text = "Items, die im AH billiger sind als beim Händler. Kaufen, beim nächsten Händler verkaufen: sicherer "
          .. "Gewinn ohne Warten." },
    { tab = "CRAFT", target = function() return TabButton("CRAFT") end, title = "Handwerk",
      text = "Öffne einmal dein Berufsfenster, dann prüft GoldFlip für jedes deiner Rezepte, ob Herstellen mit "
          .. "Materialien aus dem AH Gewinn bringt, beim Verkauf im AH oder an den Händler („lohnt sich“). Filter: "
          .. "Beruf, nur meine, nur lohnende. „Ungelernte“ zeigt Rezepte, die du noch lernen könntest, mit Rezeptpreis "
          .. "und wann es sich bezahlt macht. Klick sucht die Materialien im AH." },
    { tab = "UPGRADE", target = function() return ui.upCtl end, title = "Upgrades",
      text = "Günstige Ausrüstung nahe am Händlerpreis, bewertet für Klasse, Spec und Spielweise (Offensiv, "
          .. "Ausgewogen, Defensiv). „Mein Charakter“ übernimmt deine Werte. Darunter filterst du nach Seltenheit; "
          .. "das Itemlevel hat eine eigene, sortierbare Spalte. Hier sucht der Scan-Knopf gezielt nach Ausrüstung." },
    { tab = "SELL", target = function() return TabButton("SELL") end, title = "Verkaufen",
      text = "Was du gekauft und noch nicht verkauft hast, mit Preisvorschlag und der besten Zeit zum Einstellen. "
          .. "Unter „Meine Auktionen“ siehst du, ob dich jemand unterboten hat; GoldFlip warnt auch im Chat." },
    { tab = "LOG", target = function() return TabButton("LOG") end, title = "Log und Merkliste",
      text = "Die besten Funde aller Scans. Der Filter „Merkliste“ zeigt Items, die du per Strg+Klick mit "
          .. "Zielpreis gemerkt hast. Fällt der Preis aufs Ziel, meldet GoldFlip das." },
    { tab = "FINANCE", target = function() return TabButton("FINANCE") end, title = "Finanzen",
      text = "Echte Käufe und Verkäufe: GoldFlip liest die Rechnungen im Briefkasten und deine Verkäufe beim "
          .. "Händler, also öffne nach dem Kaufen kurz den Briefkasten. Dazu Gewinn-Diagramme, Preisentwicklung "
          .. "und der Rhythmus: wann Items billig oder teuer sind." },
    { tab = "SNIPE", target = function() return ui.clearBtn end, title = "Leeren",
      text = "Entfernt die aktuelle Trefferliste und bricht einen Scan ab. Preisverlauf, Rhythmus, Log und "
          .. "Finanzen bleiben erhalten." },
    { target = function() return ui.gearBtn end, title = "Einstellungen",
      text = "Vier Seiten: Flips, Upgrades, Scan und Allgemein. Unter jedem Regler steht, was er bewirkt; mit - und "
          .. "+ gehst du eine Stufe weiter. Für Snipes gibt es fertige Voreinstellungen (Vorsichtig, Ausgewogen, Mutig)." },
    { target = function() return ui.helpBtn end, title = "Fertig!",
      text = "Viel Erfolg beim Flippen! Diese Einführung findest du jederzeit hinter dem ?-Knopf.\n\n"
          .. "Nützlich im Chat: /gf öffnet das Fenster, /gf daten zeigt deinen Datenstand." },
}
Market.TUTORIAL_STEPS = STEPS

local tut = { step = 0 }

local function Build()
    if tut.box then return end
    local box = CreateFrame("Frame", nil, ui)
    box:SetFrameStrata("DIALOG")
    box:SetSize(360, 200)
    T.Panel(box, C.bg, C.accent)
    box:EnableMouse(true)
    box.title = T.Text(box, 14, C.accent)
    box.title:SetPoint("TOPLEFT", 14, -12)
    box.count = T.Text(box, 11, C.muted)
    box.count:SetPoint("TOPRIGHT", -14, -14)
    box.text = T.Text(box, 12, C.text)
    box.text:SetPoint("TOPLEFT", 14, -36)
    box.text:SetWidth(332)
    box.text:SetJustifyV("TOP")
    if box.text.SetSpacing then box.text:SetSpacing(2) end
    box.skip = T.Button(box, "Überspringen", 100, 24, "ghost")
    box.skip:SetPoint("BOTTOMLEFT", 8, 10)
    box.skip:SetScript("OnClick", function() Market.StopTutorial() end)
    box.next = T.Button(box, "Weiter", 96, 24, "primary")
    box.next:SetPoint("BOTTOMRIGHT", -12, 10)
    box.next:SetScript("OnClick", function() Market.TutorialStep(tut.step + 1) end)
    box.back = T.Button(box, "Zurück", 80, 24)
    box.back:SetPoint("RIGHT", box.next, "LEFT", -6, 0)
    box.back:SetScript("OnClick", function() Market.TutorialStep(tut.step - 1) end)
    box:Hide()
    tut.box = box

    -- Rahmen um das gezeigte Element, leicht pulsierend
    local hl = CreateFrame("Frame", nil, ui)
    hl:SetFrameStrata("DIALOG")
    local function edge() local t = hl:CreateTexture(nil, "OVERLAY"); t:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1); return t end
    local a, b, c, d = edge(), edge(), edge(), edge()
    a:SetPoint("TOPLEFT"); a:SetPoint("TOPRIGHT"); a:SetHeight(2)
    b:SetPoint("BOTTOMLEFT"); b:SetPoint("BOTTOMRIGHT"); b:SetHeight(2)
    c:SetPoint("TOPLEFT"); c:SetPoint("BOTTOMLEFT"); c:SetWidth(2)
    d:SetPoint("TOPRIGHT"); d:SetPoint("BOTTOMRIGHT"); d:SetWidth(2)
    hl.t = 0
    hl:SetScript("OnUpdate", function(self, elapsed)
        self.t = self.t + (elapsed or 0)
        self:SetAlpha(0.55 + 0.45 * math.abs(math.sin(self.t * 3)))
    end)
    hl:Hide()
    tut.hl = hl
end

-- Hinweis neben das Element setzen: darunter, wenn es oben liegt, sonst darüber; immer im Fenster
local function Place(box, target, inside)
    box:ClearAllPoints()
    local uL, uT, uB, uR = ui:GetLeft(), ui:GetTop(), ui:GetBottom(), ui:GetRight()
    local tL, tT, tB = target and target:GetLeft(), target and target:GetTop(), target and target:GetBottom()
    if not (target and uL and uT and uB and uR and tL and tT and tB) then
        box:SetPoint("CENTER", ui, "CENTER", 0, 30)
        return
    end
    local w, h = box:GetWidth() or 360, box:GetHeight() or 200
    local x = math.max(8, math.min(tL - uL, (uR - uL) - w - 8))
    local y
    if inside then
        x = math.max(8, ((uR - uL) - w) / 2)
        y = (tT - 30) - uT
    elseif (tT + tB) / 2 > (uT + uB) / 2 - 60 then
        y = (tB - 12) - uT
    else
        y = (tT + 12 + h) - uT
    end
    y = math.min(-8, math.max(y, -((uT - uB) - h - 8)))
    box:SetPoint("TOPLEFT", ui, "TOPLEFT", x, y)
end

function Market.TutorialStep(i)
    Build()
    if i < 1 then i = 1 end
    if i > #STEPS then return Market.StopTutorial() end
    tut.step = i
    local st = STEPS[i]
    if settingsUI and settingsUI:IsShown() and st.target ~= nil then settingsUI:Hide() end
    if st.tab and currentTab ~= st.tab then SelectTab(st.tab) end
    local box, hl = tut.box, tut.hl
    box.title:SetText(st.title)
    box.count:SetText(string.format("%d / %d", i, #STEPS))
    box.text:SetText(st.text)
    local th = box.text.GetStringHeight and box.text:GetStringHeight()
    box:SetHeight(36 + (type(th) == "number" and th > 0 and th or 90) + 52)
    if i == 1 then box.back:Disable() else box.back:Enable() end
    box.next:SetText(i == #STEPS and "Los geht's" or "Weiter")
    if i == #STEPS then box.skip:Hide() else box.skip:Show() end
    local target = st.target and st.target()
    if target and target.IsShown and target:IsShown() then
        hl:ClearAllPoints()
        hl:SetPoint("TOPLEFT", target, "TOPLEFT", -4, 4)
        hl:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 4, -4)
        hl:Show()
    else
        target = nil
        hl:Hide()
    end
    tut.target = target
    Place(box, target, st.inside)
    box:Show()
end

function Market.StartTutorial()
    if not ui then return end
    if not ui:IsShown() then ui:Show() end
    Market.TutorialStep(1)
end

-- quiet: Fenster wurde geschlossen; dann nicht als "gesehen" merken, wenn kaum angefangen
function Market.StopTutorial(quiet)
    if not tut.box or not tut.box:IsShown() then return end
    tut.box:Hide()
    tut.hl:Hide()
    if not quiet or tut.step >= 3 then db.tutorialSeen = true end
    tut.step = 0
end

function Market.TutorialActive()
    return tut.box ~= nil and tut.box:IsShown(), tut.step, tut.target
end

-- Beim allerersten Öffnen des Fensters von selbst starten
function Market.TutorialAutoStart()
    if db and not db.tutorialSeen and not (tut.box and tut.box:IsShown()) then
        C_Timer.After(0.3, function()
            if ui and ui:IsShown() and not db.tutorialSeen and not (tut.box and tut.box:IsShown()) then
                Market.StartTutorial()
            end
        end)
    end
end
end

RefreshUI = function()
    if not ui then return end
    local up = currentTab == "UPGRADE"
    local log = currentTab == "LOG"
    local fin = currentTab == "FINANCE"
    local finView = fin and db.finance.view or nil
    local view = Market.View()
    local watch = view == VIEWS.WATCH
    if watch then log = false end

    for _, b in ipairs(ui.tabs) do
        local t = b.tab
        local count
        if t.id == "LOG" then count = CountKeys(db.log)
        elseif t.id == "FINANCE" then count = CountFinance()
        elseif VIEWS[t.id] then
            count = (scan.active and t.id ~= currentTab and Market.countCache[t.id]) or VIEWS[t.id].count()
            Market.countCache[t.id] = count
        else count = #deals[t.id] end
        b:SetTab(t.label, count, TAB_COLORS[t.id], t.id == currentTab, t.icon)
    end
    Market.LayoutTabs()
    ui.gearBtn:SetActive(settingsUI and settingsUI:IsShown() or false)

    ui.loopBtn:SetActive(scan.loop and true or false)
    if currentTab == "SNIPE" or currentTab == "VENDOR" or currentTab == "UPGRADE" then
        ui.clearBtn:Show()
        local m = up and "UPGRADE" or "MARKET"
        if #lastScan[m] > 0 or (scan.active and scan.mode == m) or (scan.paused and scan.pausedMode == m) then
            ui.clearBtn:Enable()
        else
            ui.clearBtn:Disable()
        end
    else
        ui.clearBtn:Hide()
    end
    ui.loopBtn:SetText(scan.loop and (scan.paused and "Dauer: Pause" or "Dauerscan an") or "Dauerscan")
    if ahOpen or scan.loop then ui.loopBtn:Enable() else ui.loopBtn:Disable() end
    if scan.active then
        ui.scanBtn:SetText(scan.kind == "REPLICATE" and "Komplett-Scan ..." or "Scan läuft ...")
        ui.scanBtn:Disable()
        ui.activity:Show()
    else
        ui.activity:Hide()
        local pausedHere = scan.paused and scan.pausedMode == (up and "UPGRADE" or "MARKET")
        ui.scanBtn:SetText(pausedHere and "Scan fortsetzen" or (up and "Ausrüstung suchen" or "Markt scannen"))
        if ahOpen then ui.scanBtn:Enable() else ui.scanBtn:Disable() end
        if not ahOpen then SetStatus("Öffne das Auktionshaus, um zu scannen.") end
    end
    if up then
        local u = db.upgrade
        local cls = ns.CLASSES[u.class]
        ui.subStatus:SetText(string.format("für |c%s%s|r %s, %s", cls.color, cls.name,
            FindSpec(u.class, u.spec).name, ProfileOf(u.profile).label))
    elseif log then
        ui.subStatus:SetText("Die besten Funde aus all deinen Scans")
    elseif fin then
        ui.subStatus:SetText("Käufe/Verkäufe kommen aus dem Briefkasten und vom Händler")
    elseif view then
        ui.subStatus:SetText(view.sub)
    else
        ui.subStatus:SetText(scan.active and "" or "Snipes und Vendor-Flips in einem Durchgang")
    end

    LayoutList(up, log, finView, view)
    for id, v in pairs(VIEWS) do
        if v.ctl then
            if id == currentTab then v.ctl:Show(); v.refreshCtl(v.ctl) else v.ctl:Hide() end
        end
    end
    if up then
        ui.upCtl:Show()
        ui.upCtl.qual:Refresh(deals.UPGRADE)
        local tops = 0
        for _, d in ipairs(deals.UPGRADE) do if d.top then tops = tops + 1 end end
        local tb = ui.upCtl.topOnly
        local on = db.settings.topDeals ~= false
        tb:SetText(on and (tops > 0 and string.format("Nur Top-Deals  %s%d|r", T.Hex(C.muted), tops) or "Nur Top-Deals")
            or (T.Hex(C.muted) .. "Top-Deals aus|r"))
        tb:SetActive(on and db.upTopOnly == true)
        RefreshUpgradeControls()
    else
        ui.upCtl:Hide()
    end
    if currentTab == "SNIPE" or currentTab == "VENDOR" then
        ui.catCtl:Show()
        Market.RefreshCatControls(ui.catCtl)
    else
        ui.catCtl:Hide()
    end
    if currentTab == "LOG" then
        ui.logCtl:Show()
        for _, b in ipairs(ui.logCtl.kinds) do b:SetActive(b.filterId == db.logFilter.kind) end
        for _, b in ipairs(ui.logCtl.periods) do
            b:SetActive(not watch and b.filterId == db.logFilter.period)
            if watch then b:Disable() else b:Enable() end
        end
        if next(db.log) and not watch then ui.logCtl.clear:Enable() else ui.logCtl.clear:Disable() end
    else
        ui.logCtl:Hide()
    end
    if fin then
        ui.finCtl:Show()
        for _, b in ipairs(ui.finCtl.views) do b:SetActive(b.viewId == finView) end
        local rhythm = finView == "RHYTHM"
        for _, b in ipairs(ui.finCtl.ranges) do
            b:SetActive(b.days == db.finance.range)
            if rhythm then b:Hide() else b:Show() end
        end
        if rhythm then
            ui.finCtl.coverage:Show()
            ui.finCtl.coverage:SetActive(db.finance.coverage and true or false)
        else
            ui.finCtl.coverage:Hide()
        end
    else
        ui.finCtl:Hide()
    end
    UpdateHeaders(up, log, finView, view)
    ui.hint:SetText(view and view.hint() or HINTS[finView or currentTab])

    -- Finanz-Übersicht ersetzt die Liste
    if finView == "OVERVIEW" then
        ui.header:Hide()
        ui.scroll:Hide()
        ui.scroll.bar:Hide()
        ui.priceChart:Hide()
        -- Rhythmus-Teile ausblenden (sonst bleiben sie nach dem Umschalten hinter der Übersicht stehen)
        ui.coverage:Hide()
        ui.hourChart:Hide()
        ui.dayChart:Hide()
        ui.empty:Hide()
        ui.finOverview:Show()
        local st = RefreshOverview()
        ui.summary:SetText(string.format("Letzte %d Tage  ·  %d Transaktionen", db.finance.range, st.buys + st.sells))
        ui.status2:SetText("")
        return
    end
    ui.finOverview:Hide()
    ui.header:Show()
    ui.scroll:Show()

    local list, total = VisibleDeals()
    ui.renderCtx = { list = list, log = log, finView = finView, tabColor = TAB_COLORS[currentTab] }
    ui.scroll:UpdateRange(#list * ROW_HEIGHT)
    Market.RenderRows()
    if finView == "PRICES" then
        ui.priceChart:Show()
        RefreshPriceChart(list)
    else
        ui.priceChart:Hide()
    end
    if finView == "RHYTHM" and db.finance.coverage then
        ui.hourChart:Hide()
        ui.dayChart:Hide()
        ui.coverage:Show()
        Market.RefreshCoverage(ui.coverage)
    elseif finView == "RHYTHM" then
        ui.coverage:Hide()
        ui.hourChart:Show()
        ui.dayChart:Show()
        RefreshSeasonCharts(list)
    else
        ui.coverage:Hide()
        ui.hourChart:Hide()
        ui.dayChart:Hide()
    end

    if #list == 0 then
        if total > 0 then
            ui.empty:SetText("Kein Treffer für \"" .. searchText .. "\".")
        elseif view then
            ui.empty:SetText(view.empty())
        elseif up then
            ui.empty:SetText(UpgradeEmptyText())
        elseif finView == "RHYTHM" and Market.RhythmEmptyText then
            ui.empty:SetText(Market.RhythmEmptyText())
        elseif finView then
            ui.empty:SetText(string.format(EMPTY_TEXT[finView], db.finance.range))
        else
            ui.empty:SetText(string.format(EMPTY_TEXT[currentTab], db.settings.minSamples))
        end
        ui.empty:Show()
        ui.summary:SetText("")
        ui.status2:SetText("")
    else
        ui.empty:Hide()
        ui.summary:SetText(Summary(list) .. ((#list < total) and (T.Hex(C.muted) .. "  (gefiltert)|r") or ""))
        ui.status2:SetText((currentTab == "UPGRADE" and Market.FetchText) and Market.FetchText() or "")
    end
end

---------------------------------------------------------------------------
-- Button am Auktionshaus und an der Minimap
---------------------------------------------------------------------------

local function ToggleMain()
    if ui:IsShown() then ui:Hide() else ui:Show(); RefreshUI() end
end

local function AttachAHButton()
    if ahButton or not AuctionHouseFrame then return end
    local ok, b = pcall(function()
        local btn = T.Button(AuctionHouseFrame, "GoldFlip", 100, 22, "primary")
        btn:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "TOPRIGHT", -4, 2)
        btn:SetScript("OnClick", ToggleMain)
        T.Tooltip(btn, "GoldFlip", "Fenster ein- oder ausblenden.")
        return btn
    end)
    if ok then ahButton = b end
end

local minimapButton
local function PlaceMinimapButton()
    if not minimapButton or not Minimap then return end
    local a = tonumber(db.minimapAngle)
    if not a or a ~= a or a == math.huge or a == -math.huge then a = 200; db.minimapAngle = nil end -- NaN abfangen
    local angle = math.rad(a)
    local w = Minimap:GetWidth()
    if not w or w <= 0 or w ~= w then w = 140 end
    local r = (w / 2) + 6
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

UpdateMinimapButton = function()
    -- Minimap-Sammler (LibDBIcon) bevorzugen, falls vorhanden
    if Market.ldbIcon then
        local icon = Market.ldbIcon
        db.ldbIcon = db.ldbIcon or {}
        db.ldbIcon.hide = not db.settings.showMinimap
        if db.settings.showMinimap then pcall(icon.Show, icon, "GoldFlip") else pcall(icon.Hide, icon, "GoldFlip") end
        if minimapButton then minimapButton:Hide() end
        return
    end
    if not minimapButton then return end
    if db.settings.showMinimap then
        minimapButton:Show()
        PlaceMinimapButton()
    else
        minimapButton:Hide()
    end
end

local function MinimapTooltip(tt)
    tt:AddLine("GoldFlip", C.accent[1], C.accent[2], C.accent[3])
    local n = #deals.SNIPE + #deals.VENDOR
    if n > 0 then tt:AddLine(string.format("%d Deals aus dem letzten Scan", n), 1, 1, 1) end
    local best
    for _, e in pairs(db.log) do
        if e.time and IsToday(e.time) and (not best or e.profit > best.profit) then best = e end
    end
    if best then
        tt:AddDoubleLine("Bester Fund heute:", (best.name or ("Item #" .. best.itemID))
            .. "  " .. Money(best.profit), 1, 1, 1, 1, 1, 1)
    end
    tt:AddLine("Linksklick: Fenster ein/aus", 0.8, 0.8, 0.8)
    tt:AddLine("Rechtsklick: Einstellungen", 0.8, 0.8, 0.8)
end

local function MinimapClick(button)
    if button == "RightButton" then
        ui:Show()
        settingsUI:Show()
        RefreshUI()
    else
        ToggleMain()
    end
end
Market.MinimapClick = MinimapClick

-- Bibliotheken anderer Addons nutzen, falls geladen: dann sammeln Minimap-Addons den Knopf mit ein
local function TryLibDBIcon()
    local LS = LibStub
    if type(LS) ~= "table" and type(LS) ~= "function" then return false end
    local okB, ldb = pcall(LS, "LibDataBroker-1.1", true)
    local okI, icon = pcall(LS, "LibDBIcon-1.0", true)
    if not (okB and ldb and okI and icon) then return false end
    local ok, obj = pcall(ldb.NewDataObject, ldb, "GoldFlip", {
        type = "launcher", text = "GoldFlip", icon = "Interface\\Icons\\INV_Misc_Coin_01",
        OnClick = function(_, button) MinimapClick(button) end,
        OnTooltipShow = function(tt) MinimapTooltip(tt) end,
    })
    if not ok or not obj then return false end
    db.ldbIcon = db.ldbIcon or { hide = not db.settings.showMinimap }
    if not pcall(icon.Register, icon, "GoldFlip", obj, db.ldbIcon) then return false end
    Market.ldbIcon = icon
    return true
end

local function CreateMinimapButton()
    if minimapButton or not Minimap then return end
    -- einmalig: Knopf sichtbar machen und Position zurücksetzen (war bei manchen unsichtbar)
    if not db.minimapFix then
        db.minimapFix = true
        db.settings.showMinimap = true
        db.minimapAngle = nil
    end
    if TryLibDBIcon() then UpdateMinimapButton(); return end
    local b = CreateFrame("Button", "GoldFlipMinimapButton", Minimap)
    b:SetSize(32, 32)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(math.max(8, (Minimap:GetFrameLevel() or 0) + 5))
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(26, 26)
    bg:SetPoint("CENTER")
    bg:SetColorTexture(C.bg[1], C.bg[2], C.bg[3], 1)
    if bg.SetMask then pcall(bg.SetMask, bg, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    if icon.SetMask then pcall(icon.SetMask, icon, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    local ring = b:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(54, 54)
    ring:SetPoint("TOPLEFT")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    b:SetScript("OnClick", function(_, button) MinimapClick(button) end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            db.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
            PlaceMinimapButton()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        MinimapTooltip(GameTooltip)
        GameTooltip:AddLine("Ziehen: verschieben", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    minimapButton = b
    UpdateMinimapButton()
end


---------------------------------------------------------------------------
-- Schnittstelle: alle ermittelten Daten als sauber gegliederter Export
---------------------------------------------------------------------------
-- WoW-Addons können kein Netzwerk öffnen. Darum schreibt GoldFlip einen lesbaren Export
-- in die gespeicherte Variable GoldFlipExport (Datei SavedVariables\GoldFlip.lua, das Spiel
-- schreibt sie beim Ausloggen und bei /reload). Der beiliegende GoldFlip-API-Server liest
-- diese Datei und stellt sie als REST-Schnittstelle bereit (siehe api/openapi.yaml).
-- Andere Addons erreichen dieselben Daten live über GoldFlipAPI.v1.
do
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
            -- nur Items, die in den letzten Tagen gescannt wurden (hält die Datei klein)
            if daily or not (type(dh) == "table" and next(dh)) then items[#items + 1] = {
                key = key, itemID = id, itemLevel = ilvl, suffix = suffix,
                name = db.keyNames and db.keyNames[key] or nil,
                category = id and Market.Category(id) or nil,
                samples = #h, median = Median(h), min = lo, max = hi, last = h[#h],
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
        local okC, craft = pcall(CraftRows)
        local okS, stock = pcall(StockRows)
        local okO, own = pcall(OwnRows)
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
function Market.WriteExport()
    if not db or not db.realmKey or db.settings.apiExport == false then return false end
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
    local h = db.history[key]
    local _, rate = SellTime(key, m and m.qty or 0)
    return { itemID = id or tonumber(string.match(key, "^(%d+)")), key = key, price = m and m.price or nil,
             quantity = m and m.qty or nil, live = m and m.live or false,
             median = (h and #h > 0) and Median(h) or nil, samples = h and #h or 0, salesPerDay = rate }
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
    local stats = StatsOfLink(link)
    local _, _, _, loc = C_Item.GetItemInfoInstant(link)
    if not stats or not loc or loc == "" or not ns.EQUIP_SLOTS[loc] then return nil end
    local score = Score(stats, ctx.w, loc)
    local eq, slot = EquippedScore(loc, ctx.w, ctx, tonumber(string.match(link, "item:(%d+)")), stats)
    local r = { score = score, equipped = eq, slot = slot, class = db.upgrade.class, spec = db.upgrade.spec,
                profile = db.upgrade.profile }
    if eq then
        r.gain = score - eq
        r.gainPct = eq > 0 and (score - eq) / eq * 100 or nil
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
        -- Wertung eines Items für die Auswahl im Upgrades-Tab (Klasse/Spec/Spielweise)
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
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
local infoQueued = false

-- Neue Transaktionen kurz im Chat melden und Anzeige auffrischen
local function ReportTransactions(added)
    if #added == 0 then return end
    -- Gleiches Item derselben Art zusammenfassen (z. B. fünf Briefe à 1 Stück)
    local groups, order = {}, {}
    for _, e in ipairs(added) do
        local k = (e.kind or "") .. "|" .. (e.name or "?")
        local g = groups[k]
        if not g then
            g = { kind = e.kind, name = e.name, count = 0, amount = 0 }
            groups[k] = g
            order[#order + 1] = k
        end
        g.count = g.count + (e.count or 1)
        g.amount = g.amount + (e.amount or 0)
    end
    for i, k in ipairs(order) do
        if i > 5 then
            Print(string.format("... und %d weitere.", #order - 5))
            break
        end
        local g = groups[k]
        Print(string.format("%s erfasst: %s%s für %s", TX_NAMES[g.kind] or g.kind, g.name or "?",
            g.count > 1 and (" x" .. g.count) or "", Money(g.amount)))
    end
    if ui and ui:IsShown() then RefreshUI() end
end

local mailQueued, merchantQueued, specQueued, recipeQueued = false, false, false, false
local function QueueMailScan()
    if mailQueued then return end
    mailQueued = true
    C_Timer.After(0.5, function()
        mailQueued = false
        ReportTransactions(ns.L.ScanMail(db))
    end)
end
local function QueueReconcile()
    if merchantQueued or not ns.L.MerchantIsOpen() then return end
    merchantQueued = true
    C_Timer.After(0.4, function()
        merchantQueued = false
        ReportTransactions(ns.L.Reconcile(db))
    end)
end

-- Angezogene AH-Käufe aus dem Verkaufen-Bestand nehmen
local function CheckEquippedStock()
    if not db then return end
    local ok, added = pcall(ns.L.CheckEquipped, db)
    if not ok or type(added) ~= "table" or #added == 0 then return end
    for _, e in ipairs(added) do
        Print(string.format("Angezogen: %s – nicht mehr im Verkaufen-Bestand.", e.name or "?"))
    end
    if ui and ui:IsShown() then RefreshUI() end
end

local function OnGearOrSpecChanged()
    C_Timer.After(1, CheckEquippedStock)
    statsCache = {}
    if not db or not IsOwnClass() then return end
    if not infoQueued then
        infoQueued = true
        C_Timer.After(0.5, function()
            infoQueued = false
            EvaluateAll()
        end)
    end
end

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            InitDB()
            ui = CreateUI()
            settingsUI = CreateSettings(ui)
            CreateMinimapButton()
            RefreshUI()
            Market.RefreshNewsButton()
            events:UnregisterEvent("ADDON_LOADED")
        end
    elseif event == "MAIL_SHOW" or event == "MAIL_INBOX_UPDATE" then
        QueueMailScan()
    elseif event == "MERCHANT_SHOW" then
        ns.L.MerchantShow()
        pcall(ns.L.CaptureMerchantPrices, db)
    elseif event == "MERCHANT_CLOSED" then
        if ns.L.MerchantIsOpen() then ReportTransactions(ns.L.MerchantClosed(db)) end
    elseif event == "PLAYER_MONEY" or event == "BAG_UPDATE_DELAYED" then
        QueueReconcile()
    elseif event == "PLAYER_TALENT_UPDATE" or event == "CHARACTER_POINTS_CHANGED"
        or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "TRAIT_CONFIG_UPDATED"
        or event == "TRAIT_TREE_CURRENCY_INFO_UPDATED" then
        if not specQueued then
            specQueued = true
            C_Timer.After(0.5, function()
                specQueued = false
                if AutoUpdateSpec() then
                    Print("Spec erkannt: " .. FindSpec(db.upgrade.class, db.upgrade.spec).name)
                    EvaluateAll()
                end
            end)
        end
    elseif event == "PLAYER_LOGOUT" then
        if db then
            pcall(Market.WriteExport) -- vor dem Lösen der Realm-Daten
            ns.L.UnbindRhythm(db)
            ns.L.UnbindRealm(db)
        end
    elseif event == "PLAYER_LOGIN" then
        -- Fraktion ist spätestens jetzt bekannt: richtigen Realm-Ordner nehmen
        -- notfalls ohne Fraktion: ohne Ordner würde nichts gespeichert
        local key = db and ns.L.RealmKey(true, db)
        if db and key and key ~= db.realmKey then
            ns.L.SaveRhythm(db)
            ns.L.AdoptRealm(db, key)
            ns.L.BindRealm(db, key)
            local store, isFile = ns.L.RhythmStore(db)
            ns.L.MigrateRhythm(db, store, isFile)
            ns.L.BindRhythm(db, store, key, isFile)
            ns.L.Init(db)
            wipe(lastScan.MARKET); wipe(lastScan.UPGRADE)
            EvaluateAll()
        end
        if db then ns.L.PruneDaily(db) end
        if Market.notes and #Market.notes > 0 then
            local notes = Market.notes
            Market.notes = nil
            C_Timer.After(4, function() for _, n in ipairs(notes) do Print(n) end end)
        end
        -- Talente sind kurz nach dem Login verfügbar
        C_Timer.After(3, function() if AutoUpdateSpec() then EvaluateAll() end end)
        C_Timer.After(5, CheckEquippedStock)
        -- Rezepte aus Berufen, die dieser Charakter nicht hat (z. B. aus einem im Chat verlinkten
        -- Beruf übernommen), wieder lösen
        C_Timer.After(6, function()
            if not db then return end
            local who = (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
            local n = ns.L.PruneForeignRecipes(db, who, ns.L.PlayerProfessions())
            if n > 0 then
                Print(string.format("%d Rezepte aus Berufen entfernt, die dieser Charakter nicht hat (z. B. aus "
                    .. "einem im Chat verlinkten Beruf).", n))
                if ui and ui:IsShown() then RefreshUI() end
            end
        end)
        -- Klasse/Spec sind erst jetzt sicher bekannt; beim ersten Start übernehmen
        if db and not db.upgrade.initialized then
            SetToPlayer()
            db.upgrade.initialized = true
            RefreshUI()
        end
    elseif event == "OWNED_AUCTIONS_UPDATED" then
        Market.ReadOwned()
        Market.CheckUndercuts(true)
        if ui and ui:IsShown() then RefreshUI() end
    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
        C_Timer.After(1, function() Market.QueryOwned() end)
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE"
        or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" then
        if not recipeQueued then
            recipeQueued = true
            C_Timer.After(1, function()
                recipeQueued = false
                local function learned()
                    local n, u = 0, 0
                    for _, r in pairs(db.recipes) do
                        if type(r.chars) == "table" and next(r.chars) then n = n + 1 else u = u + 1 end
                    end
                    return n, u
                end
                local before, ubefore = learned()
                ns.L.CaptureRecipes(db, (UnitName and UnitName("player") or "?") .. "-"
                    .. (GetRealmName and GetRealmName() or ""))
                local after, uafter = learned()
                if after > before or uafter > ubefore then
                    Print(string.format("%d Rezepte für Handwerks-Flips übernommen%s.", after - before,
                        uafter > ubefore and string.format(", dazu %d noch nicht gelernte", uafter - ubefore) or ""))
                end
                if ui and ui:IsShown() then RefreshUI() end
            end)
        end
    elseif event == "AUCTION_HOUSE_SHOW" then
        ahOpen = true
        if db.settings.undercutWarn then
            C_Timer.After(1.5, function() Market.QueryOwned() end)
        end
        AttachAHButton()
        SetStatus("Bereit.")
        if db.settings.autoShow and ui then ui:Show() end
        RefreshUI()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ahOpen = false
        if scan.loop then
            scan.loop = false
            scan.loopToken = (scan.loopToken or 0) + 1
            Print("Dauerscan beendet (Auktionshaus geschlossen).")
        end
        AbortScan("Auktionshaus geschlossen")
        scan.paused = false
        RefreshUI()
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        if scan.active and scan.kind ~= "REPLICATE" then scan.acc = nil end -- komplett neu holen
        ContinueScan()
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        local added = arg1
        if scan.active and scan.kind ~= "REPLICATE" then
            if scan.acc and type(added) == "table" then
                for _, r in ipairs(added) do scan.acc[#scan.acc + 1] = r end
            else
                scan.acc = nil
            end
        end
        ContinueScan()
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        Market.OnReplicate()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_LEVEL_UP" then
        OnGearOrSpecChanged()
    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
        if ui and ui:IsShown() and not infoQueued then
            infoQueued = true
            C_Timer.After(0.5, function()
                infoQueued = false
                RefreshUI()
            end)
        end
    end
end)

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
events:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
pcall(events.RegisterEvent, events, "ITEM_KEY_ITEM_INFO_RECEIVED") -- nur im modernen AH vorhanden
pcall(events.RegisterEvent, events, "REPLICATE_ITEM_LIST_UPDATE")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("MAIL_SHOW")
events:RegisterEvent("MAIL_INBOX_UPDATE")
events:RegisterEvent("MERCHANT_SHOW")
events:RegisterEvent("MERCHANT_CLOSED")
events:RegisterEvent("PLAYER_MONEY")
events:RegisterEvent("BAG_UPDATE_DELAYED")
for _, ev in ipairs({ "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
                     "TRAIT_CONFIG_UPDATED", "TRAIT_TREE_CURRENCY_INFO_UPDATED",
                     "OWNED_AUCTIONS_UPDATED", "AUCTION_HOUSE_AUCTION_CREATED",
                     "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED" }) do
    pcall(events.RegisterEvent, events, ev) -- je nach Client gibt es nicht alle
end

do -- Leveln oder Endgame: Stufen der Gegner, gegen die du kämpfst
-- Bei Kampfbeginn und bei jedem Zielwechsel im Kampf wird das Ziel einmal gezählt (je Gegner nur
-- einmal), als Stufe des Gegners minus eigene Stufe (-3 bis +3; Bosse und "??" als +3). Ältere Kämpfe
-- verblassen (Faktor 0,98 je neuem Kampf), so folgt das Ergebnis deiner aktuellen Spielweise.
local DECAY, MIN_FIGHTS = 0.98, 12
local seen, seenN = {}, 0
local function charKey()
    return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
end
Market.FIGHT_MIN = MIN_FIGHTS

function Market.RecordFight(unit)
    unit = unit or "target"
    if not db or not (UnitExists and UnitExists(unit)) then return false end
    if UnitIsPlayer and UnitIsPlayer(unit) then return false end
    if UnitCanAttack and not UnitCanAttack("player", unit) then return false end
    if UnitIsDead and UnitIsDead(unit) then return false end
    local guid = UnitGUID and UnitGUID(unit)
    if guid then
        if seen[guid] then return false end
        seen[guid] = true
        seenN = seenN + 1
        if seenN > 500 then wipe(seen); seenN = 0 end
    end
    local lvl, me = UnitLevel(unit), UnitLevel("player")
    if type(lvl) ~= "number" or type(me) ~= "number" or me <= 0 then return false end
    local cls = UnitClassification and UnitClassification(unit)
    local d
    if lvl < 0 or cls == "worldboss" then d = 3 else d = math.max(-3, math.min(3, lvl - me)) end
    if type(db.fights) ~= "table" then db.fights = {} end
    local f = db.fights[charKey()]
    if type(f) ~= "table" then f = { n = 0, c = {} }; db.fights[charKey()] = f end
    for k, v in pairs(f.c) do f.c[k] = v * DECAY end
    f.c[d] = (f.c[d] or 0) + 1
    f.n, f.t = (f.n or 0) + 1, time()
    return true
end

-- Ergebnis für die Upgrades: Ziele für Treffer/Verteidigung und eine kurze Beschreibung.
-- Zu wenig Kämpfe (oder andere Klasse): auf Stufe 60 Endgame (Bosse), darunter gleichstufige Gegner.
function Market.FightProfile(level, own)
    local f = own and db and type(db.fights) == "table" and db.fights[charKey()]
    local endgame = (level or 60) >= MAX_LEVEL
    local p = { n = f and f.n or 0, endgame = endgame }
    local total, share = 0, { green = 0, yellow = 0, orange = 0, boss = 0 }
    if f and (f.n or 0) >= MIN_FIGHTS then
        for d, v in pairs(f.c) do
            d = tonumber(d)
            total = total + v
            -- Farben wie im Spiel: grün mehr als 2 Stufen tiefer, gelb bis 2 darüber; +3 und "??" beim
            -- Leveln orange, im Endgame Bosse
            local k = d <= -3 and "green" or (d <= 2 and "yellow" or (endgame and "boss" or "orange"))
            share[k] = share[k] + v
        end
    end
    if total > 0 then
        p.caps = ns.FightCaps(f.c, level)
        p.detected = true
        for k, v in pairs(share) do share[k] = v / total end
        p.share = share
        local top, best = "yellow", -1
        for _, k in ipairs({ "green", "yellow", "orange", "boss" }) do
            if share[k] > best then top, best = k, share[k] end
        end
        local word = { green = "grüne Gegner", yellow = "gelbe Gegner", orange = "orange Gegner", boss = "Bosse" }
        p.label = (endgame and "Endgame" or "Leveln") .. ", meist " .. word[top]
        p.top = top
    else
        p.caps = ns.TargetCaps(endgame and 3 or 0, level)
        p.label = endgame and "Endgame" or "Leveln"
    end
    p.long = p.label .. (p.detected and " (aus deinen letzten Kämpfen)" or " (noch zu wenig Kämpfe erfasst)")
    return p
end

local ff = CreateFrame("Frame")
ff:RegisterEvent("PLAYER_REGEN_DISABLED")
ff:RegisterEvent("PLAYER_TARGET_CHANGED")
ff:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_TARGET_CHANGED" and not (UnitAffectingCombat and UnitAffectingCombat("player")) then return end
    pcall(Market.RecordFight, "target")
end)
end

do -- Gilde: Scans teilen (eigene Funktion: ihre Locals zählen nicht zur Dateiebene, Lua-Grenze 200)
local function GuildModule()
-- Nach jedem vollständigen Markt-Scan landet ein kompaktes Abbild (nur Handwerkswaren, Verbrauchsgüter,
-- Reagenzien: die zählen für Rhythmus und Preise) im Archiv (db.scanArchive, je Realm, höchstens
-- 6 Scans aus 7 Tagen; im Dauerscan höchstens einer je 30 Minuten). GoldFlip kündigt es im Gildenkanal
-- an (unsichtbare Addon-Nachricht "A"). Wer es haben will, fragt per Gildenkanal ("R" mit Zielname),
-- die Daten kommen per Flüstern in Stücken ("D"). Beim Einloggen fragt GoldFlip, wer was hat ("L").
-- Eine eigene Drossel hält das Sendetempo (Stoß von 8, dann 1,5 Nachrichten pro Sekunde); meldet das
-- Spiel eine Drosselung, wird später erneut gesendet. Übernommen wird nur von Gildenmitgliedern und nur,
-- was angefragt wurde; Preise weit außerhalb des eigenen Medians werden verworfen.
local PREFIX, CHUNK, KEEP, KEEP_DAYS, BURST, RATE = "GoldFlip", 230, 6, 7, 8, 1.5
local G = { list = {}, out = {}, downloads = {}, tokens = BURST, lastAnnounce = 0, lastList = 0 }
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

local function SendRaw(m)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return true end -- ohne Schnittstelle verwerfen
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, m.text, m.channel, m.target)
    if not ok then return true end
    return res == nil or res == true or res == 0
        or (Enum and Enum.SendAddonMessageResult and res == Enum.SendAddonMessageResult.Success) or false
end
local function Pump()
    G.pumping = false
    local now = GetTime and GetTime() or time()
    G.tokens = math.min(BURST, G.tokens + (now - (G.refill or now)) * RATE)
    G.refill = now
    while G.tokens >= 1 and #G.out > 0 do
        if not SendRaw(G.out[1]) then G.tokens = 0; G.backoff = now break end -- gedrosselt: später nochmal
        table.remove(G.out, 1)
        G.tokens = G.tokens - 1
    end
    if #G.out > 0 then
        G.pumping = true
        C_Timer.After(G.backoff == now and 3 or 0.5, Pump)
    end
end
local function Send(channel, target, text)
    G.out[#G.out + 1] = { channel = channel, target = target, text = text }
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
    if not db or db.settings.guildShare == false then return end
    local list = {}
    for _, r in ipairs(results or {}) do
        local ik = r.itemKey
        if ik and ik.itemID and r.minPrice and r.minPrice > 0 and ns.L.IsSeasonal(ik.itemID) then
            list[#list + 1] = { id = ik.itemID, l = ik.itemLevel or 0, s = ik.itemSuffix or 0, p = r.minPrice,
                                q = r.totalQuantity or 0 }
        end
    end
    if #list == 0 then return end
    local now = time()
    if type(db.scanArchive) ~= "table" then db.scanArchive = {} end
    local arch = {}
    for _, e in ipairs(db.scanArchive) do
        if type(e) == "table" and now - (e.t or 0) <= KEEP_DAYS * 86400 then arch[#arch + 1] = e end
    end
    table.sort(arch, function(a, b) return a.t > b.t end)
    local entry = { id = now, t = now, kind = complete and "complete" or "scan", n = #list, data = Market.GuildEncode(list) }
    -- Dauerscan: höchstens ein Abbild je 30 Minuten (das jüngste wird ersetzt, Komplett-Scans bleiben)
    if arch[1] and now - arch[1].t < 1800 and (arch[1].kind ~= "complete" or complete) then table.remove(arch, 1) end
    table.insert(arch, 1, entry)
    while #arch > KEEP do table.remove(arch) end
    db.scanArchive = arch
    if enabled() and now - G.lastAnnounce >= 600 or (enabled() and complete) then
        G.lastAnnounce = now
        Announce(entry)
    end
end

-- Scan aus der Gilde übernehmen
function Market.GuildImport(entry, data)
    if not db then return 0 end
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

function Market.GuildRequest(entry)
    if not enabled() or not entry then return false end
    Market.GuildPurge()
    local dl = G.downloads[entry.from .. ":" .. entry.id]
    if dl then return false end
    G.downloads[entry.from .. ":" .. entry.id] = { entry = entry, parts = {}, got = 0, started = time() }
    Send("GUILD", nil, string.format("R|%s|%d", entry.from, entry.id))
    if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
    return true
end

function Market.GuildAsk()
    if not enabled() then return false end
    G.lastList = time()
    Send("GUILD", nil, "L")
    return true
end

local function Imported(e) return db and type(db.guildImported) == "table" and db.guildImported[e.from .. ":" .. e.id] end
Market.GuildImported = Imported

local function OnMessage(text, channel, sender)
    local from = shortName(sender)
    if from == me() or not db then return end
    local kind = string.sub(text, 1, 1)
    Market.GuildPurge()
    if kind == "A" and channel == "GUILD" then
        local id, t, k, n, size = string.match(text, "^A|(%d+)|(%d+)|(%a)|(%d+)|(%d+)$")
        if not id then return end
        local key = from .. ":" .. id
        local isNew = not G.list[key]
        local e = G.list[key] or { from = from, id = tonumber(id) }
        e.t, e.kind, e.n, e.size, e.seen = tonumber(t), k, tonumber(n), tonumber(size), time()
        G.list[key] = e
        if isNew and not Imported(e) then
            local recent = time() - e.t < 7200
            if recent and db.settings.guildNotify ~= false then
                Print(string.format("%s hat einen %s geteilt (%s, %d Items). /gf gilde zeigt alle Scans der Gilde.",
                    from, KIND_NAME[k] or "Scan", date("%d.%m. %H:%M", e.t), e.n))
            end
            -- automatisch holen, wenn neuer als deine eigenen Daten und gerade nichts anderes lädt
            if db.settings.guildAuto ~= false and e.t > (db.lastScanAt or 0) + 600 and not next(G.downloads) then
                Market.GuildRequest(e)
            end
        end
        if Market.RefreshGuildWindow then Market.RefreshGuildWindow() end
    elseif kind == "L" and channel == "GUILD" then
        if not enabled() or time() - (G.lastAnswer or 0) < 60 then return end
        G.lastAnswer = time()
        C_Timer.After(1 + math.random() * 4, function()
            for _, e in ipairs(db.scanArchive or {}) do Announce(e) end
        end)
    elseif kind == "R" and channel == "GUILD" then
        local target, id = string.match(text, "^R|([^|]+)|(%d+)$")
        if target ~= me() or not enabled() then return end
        for _, e in ipairs(db.scanArchive or {}) do
            if e.id == tonumber(id) then
                Market.GuildRemember("out", from, e.t, e.n)
                local total = math.ceil(#e.data / CHUNK)
                for i = 1, total do
                    Send("WHISPER", sender, string.format("D|%d|%d|%d|%s", e.id, i, total,
                        string.sub(e.data, (i - 1) * CHUNK + 1, i * CHUNK)))
                end
                break
            end
        end
    elseif kind == "D" and channel == "WHISPER" then
        local id, seq, total, payload = string.match(text, "^D|(%d+)|(%d+)|(%d+)|(.*)$")
        local dl = id and G.downloads[from .. ":" .. id]
        if not dl then return end -- nicht angefragt: verwerfen
        seq, total = tonumber(seq), tonumber(total)
        if not dl.parts[seq] then dl.parts[seq], dl.got = payload, dl.got + 1 end
        dl.last = time()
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
gf:SetScript("OnEvent", function(_, event, prefix, text, channel, sender)
    if event == "PLAYER_LOGIN" then
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
        C_Timer.After(20, function() if enabled() then Market.GuildAsk() end end)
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
    for _, e in pairs(G.list) do list[#list + 1] = e end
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
end
GuildModule()
end

---------------------------------------------------------------------------
-- Slash-Befehle (optional, alles geht auch per Maus)
---------------------------------------------------------------------------

-- Addon-Sammelmenü an der Minimap (neuere Clients); harmlos, wenn es das nicht gibt
function GoldFlip_OnAddonCompartmentClick(_, button)
    if ui then Market.MinimapClick(button) end
end

SLASH_GOLDFLIP1 = "/goldflip"
SLASH_GOLDFLIP2 = "/gf"
SlashCmdList["GOLDFLIP"] = function(msg)
    local cmd = string.lower(string.match(msg or "", "^%s*(%S*)") or "")
    if cmd == "scan" then
        ui:Show()
        if currentTab == "UPGRADE" then SelectTab("SNIPE") end
        StartScan("MARKET")
    elseif cmd == "upgrades" then
        ui:Show()
        SelectTab("UPGRADE")
        StartScan("UPGRADE")
    elseif cmd == "talente" or cmd == "talent" then
        Talent.Diagnose()
    elseif cmd == "export" then
        if Market.WriteExport() then
            Print("Export vorbereitet. Das Spiel schreibt ihn mit /reload oder beim Ausloggen in "
                .. "SavedVariables\\GoldFlip.lua; danach liest der GoldFlip-API-Server ihn neu ein.")
        else
            Print("Export ist aus (Einstellungen > Allgemein > Schnittstelle) oder Realm noch unbekannt.")
        end
    elseif cmd == "minimap" then
        db.settings.showMinimap = true
        db.minimapAngle = nil
        UpdateMinimapButton()
        Print("Minimap-Knopf eingeblendet und an die Standardposition gesetzt.")
    elseif cmd == "tutorial" or cmd == "hilfe" or cmd == "einführung" or cmd == "einfuehrung" then
        ui:Show()
        Market.StartTutorial()
    elseif cmd == "daten" then
        local isFile = ns.L.RhythmInfo()
        local _, covered = ns.L.Coverage(db)
        local function ago(t) return t and string.format("%s (vor %d Min.)", date("%d.%m. %H:%M", t),
            math.floor((time() - t) / 60)) or "nie" end
        Print("Datenstand für " .. (db.realmKey or "?") .. ":")
        local fac = UnitFactionGroup and UnitFactionGroup("player")
        Print(string.format("  Realm laut Spiel: \"%s\", Fraktion: \"%s\"", tostring(GetRealmName and GetRealmName()),
            tostring(fac)))
        if type(db.legacy) == "table" then
            Print(string.format("  Noch nicht zugeordnete Altdaten: %d Preisreihen, %d Log, %d Finanzen",
                CountKeys(db.legacy.history or {}), CountKeys(db.legacy.log or {}), #(db.legacy.ledger or {})))
        end
        Print(string.format("  Rhythmus: %d Items, Abdeckung %d/168 Stunden, Ablage: %s", CountKeys(db.season),
            covered, isFile and "eigene Datei (GoldFlip_Rhythmus)" or "Hauptdatei (GoldFlip_Rhythmus nicht aktiv)"))
        Print(string.format("  Preisverlauf: %d Items, Log: %d, Finanzen: %d Einträge", CountKeys(db.history),
            CountKeys(db.log), #db.ledger))
        Print("  Letzter fertiger Markt-Scan: " .. ago(db.lastScanAt))
        local li = db.lastScanInfo
        if li then Print(string.format("  Letzter Scan-Versuch: %s, %s: %s", ago(li.t), li.kind or "?", li.state or "?")) end
        Print(string.format("  Scan läuft: %s%s", scan.active and ("ja (" .. (scan.kind or "?") .. ")") or "nein",
            scan.paused and ", angehalten" or ""))
        Print("  Hauptdaten angelegt: " .. (db.created and date("%d.%m.%Y %H:%M", db.created) or "?"))
        local realms = {}
        for k in pairs(db.realms or {}) do realms[#realms + 1] = k end
        table.sort(realms)
        Print("  Gespeicherte Realms/Fraktionen: " .. (#realms > 0 and table.concat(realms, ", ") or "-"))
    elseif cmd == "gilde" or cmd == "guild" then
        Market.ShowGuildWindow()
    elseif cmd == "config" or cmd == "einstellungen" then
        ui:Show()
        settingsUI:Show()
        RefreshUI()
    elseif cmd == "" then
        if ui:IsShown() then ui:Hide() else ui:Show(); RefreshUI() end
    else
        Print("/gf öffnet das Fenster. Alles Weitere geht per Maus.")
        Print("Kurzbefehle: /gf scan, /gf upgrades, /gf config, /gf gilde, /gf tutorial, /gf talente, /gf daten")
    end
end
