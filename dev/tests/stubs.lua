CLOCK = 1764180000
function time(t) if t then return os.time(t) end return CLOCK end
function date(fmt, t) return os.date(fmt or "%c", t or CLOCK) end
local timers, now = {}, 0
function GetTime() return now end
C_Timer = { After = function(d, fn) timers[#timers+1] = {t = now + d, fn = fn} end }
function run(dt)
  local upto = now + (dt or 10)
  while true do
    table.sort(timers, function(a,b) return a.t < b.t end)
    local t = timers[1]
    if not t or t.t > upto then break end
    table.remove(timers, 1); now = t.t; t.fn()
  end
  now = upto
end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
tinsert = table.insert
UISpecialFrames, SlashCmdList, StaticPopupDialogs = {}, {}, {}
local popups = 0
function StaticPopup_Show(n) popups = popups + 1; StaticPopupDialogs[n].OnAccept() end
chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat+1] = m end }
ITEM_QUALITY_COLORS = { [0]={hex="a"}, [1]={hex="b"}, [2]={hex="c"}, [3]={hex="d"} }
local sounds = 0
SOUNDKIT = { RAID_WARNING = 8959 }
function PlaySound() sounds = sounds + 1 end

allFrames = {}
local function newObj()
  local o = { shown = false, scripts = {}, events = {}, enabled = true }
  return setmetatable(o, { __index = function(self, k)
    local M = {
      Show = function(s) s.shown = true; if s.scripts.OnShow then s.scripts.OnShow(s) end end,
      Hide = function(s) s.shown = false end,
      IsShown = function(s) return s.shown end,
      SetScript = function(s, n, f) s.scripts[n] = f end,
      GetScript = function(s, n) return s.scripts[n] end,
      RegisterEvent = function(s, e) s.events[e] = true end,
      UnregisterEvent = function(s, e) s.events[e] = nil end,
      SetText = function(s, t) rawset(s, "text", t) end,
      GetText = function(s) return rawget(s, "text") end,
      GetCenter = function() return 100, 100 end,
      GetEffectiveScale = function() return 1 end,
      SetTexture = function(s, t) rawset(s, "tex", t) end,
      LockHighlight = function(s) rawset(s, "locked", true) end,
      UnlockHighlight = function(s) rawset(s, "locked", false) end,
      Enable = function(s) s.enabled = true end,
      Disable = function(s) s.enabled = false end,
      SetMinMaxValues = function(s, a, b) rawset(s, "min", a); rawset(s, "max", b) end,
      SetValue = function(s, v)
        local mn, mx = rawget(s, "min"), rawget(s, "max")
        if v < mn then v = mn elseif v > mx then v = mx end
        rawset(s, "val", v)
        if s.scripts.OnValueChanged then s.scripts.OnValueChanged(s, v, false) end
      end,
      GetValue = function(s) return rawget(s, "val") end,
      GetMinMaxValues = function(s) return rawget(s, "min"), rawget(s, "max") end,
      GetWidth = function() return 200 end,
      GetHeight = function() return 520 end,
      CreateFontString = function() return newObj() end,
      CreateTexture = function() return newObj() end,
      CreateLine = function() return newObj() end,
    }
    return M[k] or function() end
  end })
end
function CreateFrame(kind, name)
  local f = newObj(); f.kind = kind; allFrames[#allFrames+1] = f
  if name then _G[name] = f end
  return f
end
UIParent, GameTooltip = newObj(), newObj()
Minimap = newObj()
function GetCursorPosition() return 100, 200 end
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
STANDARD_TEXT_FONT = 'Fonts\\FRIZQT__.TTF'

Enum = {
  AuctionHouseSortOrder = { Price = 0, Name = 1 },
  AuctionHouseFilter = { UsableOnly = 2, UpgradesOnly = 4, PoorQuality = 6, CommonQuality = 7,
                         UncommonQuality = 8, RareQuality = 9, EpicQuality = 10 },
}
local ITEMS = {
  [100] = {"Leinenstoff", 1, 13}, [200] = {"Grünes Schwert", 2, 5000},
  [300] = {"Arkanitbarren", 1, 0}, [400] = {"Langsames Item", 1, 20000},
  [500] = {"Upgrade-Helm", 2, 10000}, [600] = {"Upgrade-Ring", 3, 4000},
  [700] = {"Teures Upgrade", 3, 1000}, [800] = {"Langsames Upgrade", 2, 8000},
}
local loaded = { [100]=true, [200]=true, [300]=true, [500]=true, [600]=true, [700]=true }
C_Item = {
  GetItemInfo = function(id)
    local it = ITEMS[id]; if not it or not loaded[id] then return nil end
    return it[1], "[l]", it[2], 1,1,"","",1,"",1, it[3]
  end,
  RequestLoadItemDataByID = function(id) C_Timer.After(1, function() loaded[id] = true end) end,
  GetItemIconByID = function(id) return 1000 + id end,
}
AH = { pages = {}, delivered = 0, results = {}, sent = 0, ready = true }
function fire(ev, ...) for _, f in ipairs(allFrames) do
  if f.events[ev] and f.scripts.OnEvent then f.scripts.OnEvent(f, ev, ...) end end end
local function deliver()
  AH.delivered = AH.delivered + 1
  for _, r in ipairs(AH.pages[AH.delivered]) do AH.results[#AH.results+1] = r end
  fire(AH.delivered == 1 and "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or "AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
end
C_AuctionHouse = {
  IsThrottledMessageSystemReady = function() return AH.ready end,
  SendBrowseQuery = function(q) AH.lastQuery = q; AH.sent = AH.sent + 1; AH.delivered = 0; AH.results = {}; C_Timer.After(0.3, deliver) end,
  RequestMoreBrowseResults = function() C_Timer.After(0.3, deliver) end,
  HasFullBrowseResults = function() return AH.delivered >= #AH.pages end,
  GetBrowseResults = function() return AH.results end,
}
local function setAH(prices)
  AH.pages = { {}, {} }
  local ids = {} for id in pairs(prices) do ids[#ids+1] = id end table.sort(ids)
  for i, id in ipairs(ids) do
    table.insert(AH.pages[(i % 2) + 1], { itemKey = { itemID = id, itemLevel = id >= 500 and 20 or 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = prices[id], totalQuantity = 5 })
  end
end
function visible()
  local out = {}
  for _, f in ipairs(allFrames) do local dl = rawget(f, "deal"); if type(dl)=="table" and f.shown then out[#out+1] = dl end end
  table.sort(out, function(a, b) return (a.profit or -a.ratio) > (b.profit or -b.ratio) end)
  return out
end
function tabs() local o = {} for _, f in ipairs(allFrames) do if rawget(f, "tab") then o[#o+1] = f end end return o end
function sliders() local o = {} for _, f in ipairs(allFrames) do if rawget(f, "opts") then o[rawget(f,"opts").label] = f end end return o end
function buttonByText(pat) for _, f in ipairs(allFrames) do local t = rawget(f, "text"); if f.kind=="Button" and type(t)=="string" and t:find(pat) then return f end end end


function TabsByID(F) local o = {} for _, b in ipairs(F.tabs) do o[b.tab.id] = b end return o end

-- Addon-Dateien in der Reihenfolge der TOC (Namen ohne .lua), z. B. ipairs(tocFiles()) in den Tests
function tocFiles(dir)
  dir = dir or arg[1]
  local out = {}
  for line in io.lines(dir .. "/GoldFlip.toc") do
    local f = string.match(line, "^([%w_]+)%.lua%s*$")
    if f then out[#out + 1] = f end
  end
  return out
end

-- GoldFlip.lua und alle Dateien danach als ein Aufruf (für Tests, die die Hauptdatei mehrfach laden)
function mainChunk(dir)
  dir = dir or arg[1]
  local chunks, started = {}, false
  for _, f in ipairs(tocFiles(dir)) do
    if f == "GoldFlip" then started = true end
    if started then chunks[#chunks + 1] = assert(loadfile(dir .. "/" .. f .. ".lua")) end
  end
  return function(...) for _, c in ipairs(chunks) do c(...) end end
end
