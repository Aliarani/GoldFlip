-- GoldFlip: Preise im Item-Tooltip, im Stil von Auctionator (ab 1.35). Überall, wo das Spiel einen Item-Tooltip
-- zeigt (Taschen, Bank, Auktionshaus, Chat-Links), außer in GoldFlips eigenem Fenster (dort stehen die Preise schon):
--   AH niedrigstes  billigstes Angebot aus dem letzten Scan, sonst aus den Tagespreisen, mit Alter
--   AH Median       üblicher Preis (gewichteter Median des Preisverlaufs, Market.Prices.Usual), mit Zahl der Scans
--   Im AH           Angebotsmenge aus dem letzten Scan
--   Abverkauf       geschätzte Verkäufe pro Tag (ns.L.Velocity)
--   Händler         Verkaufspreis beim Händler
-- Mit gedrückter Umschalttaste gelten die Preise für den ganzen Stapel (wie bei Auctionator).
-- Aus GoldFlip.lua ausgelagert: jede Datei hat ihr eigenes Limit von 200 lokalen Variablen.
local _, ns = ...
local Market = ns.Market
local core = Market.core
local db, ui
Market.Bind(function(d, u) db, ui = d, u end)

local TT = {}
Market.Tooltip = TT

local LABEL = { 0.4, 0.78, 1 }  -- Beschriftung links (hellblau wie bei Auctionator)
local MUTED = "|cff9a9a9a"

-- Geld mit Münzsymbolen (wie im Spiel), sonst GoldFlips Textform
local function Coins(c)
    c = math.floor((c or 0) + 0.5)
    if GetMoneyString then
        local ok, s = pcall(GetMoneyString, c, true)
        if ok and type(s) == "string" and s ~= "" then return s end
    end
    if GetCoinTextureString then
        local ok, s = pcall(GetCoinTextureString, c)
        if ok and type(s) == "string" and s ~= "" then return s end
    end
    return core.Money(c)
end
TT.Coins = Coins

-- "id:Stufe:Zufallswert:0" aus einem Item-Link; die Stufe ist die des Items (wie beim Scan im Auktionshaus)
function TT.KeyOf(link)
    if type(link) ~= "string" then return nil end
    local id = tonumber(string.match(link, "item:(%d+)"))
    if not id then return nil end
    local suffix = tonumber(string.match(link, "item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:(%-?%d+)")) or 0
    local _, _, _, ilvl = C_Item.GetItemInfo(id)
    local key = ilvl and string.format("%d:%d:%d:0", id, ilvl, suffix)
    if key and db and (db.history[key] or db.daily[key]) then return key, id, suffix end
    -- Stufe nicht wie im Scan (oder Item noch nicht im Cache): ohne Zufallswert das billigste bekannte Angebot
    if suffix == 0 then
        local alt = Market.Index().byID[id]
        if alt then return alt, id, suffix end
    end
    return key, id, suffix
end

-- "vor 3 Std." / "gestern"
local function Age(t)
    local d = time() - t
    if d < 120 then return "gerade eben" end
    if d < 3600 then return string.format("vor %d Min.", math.floor(d / 60)) end
    if d < 86400 then return string.format("vor %d Std.", math.floor(d / 3600)) end
    local days = math.floor(d / 86400)
    return days == 1 and "gestern" or string.format("vor %d Tagen", days)
end

-- Zeilen für ein Item: { links, rechts }. count = Stapelgröße, stack = ganzen Stapel rechnen
function TT.Lines(link, count, stack)
    local out = {}
    if not db then return out end
    local key, id = TT.KeyOf(link)
    if not id then return out end
    local mult = (stack and (count or 1) > 1) and count or 1
    local tag = mult > 1 and string.format(" x%d", mult) or ""
    local m = key and Market.Index().byKey[key]
    if m and m.price then
        local when
        if m.live and (m.t or db.lastScanAt) then
            when = Age(m.t or db.lastScanAt) -- m.t: aus einem Gildenscan, der neuer ist als der eigene
        else
            local h = db.history[key]
            local p, day = ns.L.PriceOn(db.daily[key] or {}, ns.L.Day(), 14)
            if type(h) == "table" and h.t then when = Age(h.t)
            elseif p and day then when = Age(day * 86400 + 43200) end
        end
        out[#out + 1] = { "AH niedrigstes" .. tag, Coins(m.price * mult) .. (when and (MUTED .. "  " .. when .. "|r") or "") }
    end
    local usual, samples = Market.Prices.Usual(key)
    if usual then
        local n = math.floor((samples or 0) + 1e-9)
        out[#out + 1] = { "AH Median" .. tag, Coins(usual * mult) .. MUTED .. "  " .. (n == 1 and "1 Scan" or (n .. " Scans")) .. "|r" }
    end
    if m and m.live and m.qty then
        out[#out + 1] = { "Im AH", string.format("%d Stück", m.qty) }
    end
    if key then
        local _, rate = core.SellTime(key, m and m.qty or 0)
        if rate then
            local txt = rate <= 0.01 and "kaum Verkäufe"
                or (rate < 1 and string.format("etwa 1 alle %d Tage", math.floor(1 / rate + 0.5))
                or (string.gsub(string.format("etwa %.1f pro Tag", rate), "%.", ",")))
            out[#out + 1] = { "Abverkauf", txt }
        end
    end
    local sell = select(11, C_Item.GetItemInfo(id))
    if type(sell) == "number" and sell > 0 then
        out[#out + 1] = { "Händler" .. tag, Coins(sell * mult) }
    end
    return out
end

-- Gehört der Tooltip zu GoldFlips Fenster? Dort stehen die Preise schon in der Liste.
local function Ours(tip)
    local owner = tip and tip.GetOwner and tip:GetOwner()
    local n = 0
    while type(owner) == "table" and n < 12 do
        if owner == ui then return true end
        owner = owner.GetParent and owner:GetParent() or nil
        n = n + 1
    end
    return false
end

function TT.Add(tip, link, count)
    if not db or db.settings.tipPrices == false or type(link) ~= "string" or Ours(tip) then return end
    local stack = IsShiftKeyDown and IsShiftKeyDown()
    local lines = TT.Lines(link, count, stack)
    if #lines == 0 then return end
    for _, l in ipairs(lines) do tip:AddDoubleLine(l[1], l[2], LABEL[1], LABEL[2], LABEL[3], 1, 1, 1) end
    if tip.Show and not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall) then tip:Show() end
end

-- Stapelgröße aus der Quelle des Tooltips, wenn bekannt
local function CountFrom(getter, args)
    if type(args) ~= "table" then return 1 end
    if getter == "GetBagItem" and args[1] and args[2] then
        local CC = C_Container
        if CC and CC.GetContainerItemInfo then
            local ok, info = pcall(CC.GetContainerItemInfo, args[1], args[2])
            if ok and type(info) == "table" then return info.stackCount or 1 end
        end
    elseif getter == "GetInventoryItem" and GetInventoryItemCount and args[1] and args[2] then
        local ok, n = pcall(GetInventoryItemCount, args[1], args[2])
        if ok and type(n) == "number" and n > 0 then return n end
    end
    return 1
end
TT.CountFrom = CountFrom

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip)
        if tip ~= GameTooltip and tip ~= ItemRefTooltip then return end
        local _, link = tip:GetItem()
        local info = tip.info or tip.processingInfo
        local count = info and CountFrom(info.getterName, info.getterArgs) or 1
        TT.Add(tip, link, count)
    end)
else
    -- ältere Clients: nach jedem gesetzten Item; Taschen mit Stapelgröße
    local bagCount = nil
    if GameTooltip and hooksecurefunc then
        pcall(hooksecurefunc, GameTooltip, "SetBagItem", function(_, bag, slot)
            bagCount = CountFrom("GetBagItem", { bag, slot })
        end)
    end
    for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tip and tip.HookScript then
            pcall(tip.HookScript, tip, "OnTooltipSetItem", function(self)
                local _, link = self:GetItem()
                TT.Add(self, link, bagCount or 1)
                bagCount = nil
            end)
        end
    end
end
