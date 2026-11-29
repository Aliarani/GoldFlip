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

allObjs = {}
local frameNo = 0
local hiddenNames = {}
local M = {}
local function newObj(kind, parent)
  local o = { shown = true, scripts = {}, events = {}, enabled = true, kind = kind or "Frame", parent = parent,
              points = {}, layer = "ARTWORK", order = #allObjs + 1 }
  allObjs[#allObjs + 1] = o
  return setmetatable(o, { __index = function(self, k)
    if M[k] then return M[k] end
    if type(k) == "string" and k:match("^%u") then return function() end end
    return nil
  end })
end
M.Show = function(s) s.shown = true; if s.scripts.OnShow then s.scripts.OnShow(s) end end
M.Hide = function(s) s.shown = false end
M.IsShown = function(s) return s.shown end
M.SetShown = function(s, v) if v then s:Show() else s:Hide() end end
M.IsVisible = function(s) local f = s while f do if not f.shown then return false end f = f.parent end return true end
M.SetScript = function(s, n, f) s.scripts[n] = f end
M.HookScript = function(s, n, f) local o = s.scripts[n]; s.scripts[n] = function(...) if o then o(...) end f(...) end end
M.GetScript = function(s, n) return s.scripts[n] end
M.RegisterEvent = function(s, e) s.events[e] = true end
M.UnregisterEvent = function(s, e) s.events[e] = nil end
M.SetText = function(s, t) rawset(s, "text", t); frameNo = frameNo + 1 end
M.GetText = function(s) return rawget(s, "text") end
M.SetFormattedText = function(s, f, ...) rawset(s, "text", string.format(f, ...)) end
M.SetFont = function(s, f, size) s.fontSize = size end
M.SetTextColor = function(s, r, g, b, a) s.color = { r, g, b, a or 1 } end
M.SetJustifyH = function(s, j) s.justify = j end
M.SetWordWrap = function(s, w) s.nowrap = not w end
M.SetColorTexture = function(s, r, g, b, a) s.fill = { r, g, b, a or 1 } end
M.SetTexture = function(s, t) rawset(s, "tex", t); if type(t) == "string" or type(t) == "number" then s.icon = true end end
M.SetAlpha = function(s, a) s.alpha = a end
M.GetCenter = function(s) local l, b, w, h = s:Rect(); if not l then return 100, 100 end return l + w / 2, b + h / 2 end
M.GetEffectiveScale = function() return 1 end
M.LockHighlight = function(s) rawset(s, "locked", true) end
M.UnlockHighlight = function(s) rawset(s, "locked", false) end
M.Enable = function(s) s.enabled = true end
M.Disable = function(s) s.enabled = false end
M.IsEnabled = function(s) return s.enabled end
M.SetMinMaxValues = function(s, a, b) rawset(s, "min", a); rawset(s, "max", b) end
M.SetValue = function(s, v)
  local mn, mx = rawget(s, "min") or 0, rawget(s, "max") or 0
  if v < mn then v = mn elseif v > mx then v = mx end
  rawset(s, "val", v)
  if s.scripts.OnValueChanged then s.scripts.OnValueChanged(s, v, false) end
end
M.GetValue = function(s) return rawget(s, "val") end
M.GetMinMaxValues = function(s) return rawget(s, "min"), rawget(s, "max") end
M.SetParent = function(s, p) s.parent = p end
M.GetParent = function(s) return s.parent end
M.SetFrameStrata = function(s, st) s.strata = st end
M.SetDrawLayer = function(s, l) s.layer = l end
M.CreateFontString = function(s, name, layer) local o = newObj("FontString", s); o.layer = layer or "OVERLAY"; o.fontSize = 12; return o end
M.CreateTexture = function(s, name, layer) local o = newObj("Texture", s); o.layer = layer or "ARTWORK"; return o end
M.CreateLine = function(s) return newObj("Texture", s) end
M.SetScrollChild = function(s, c) s.scrollChild = c; c.parent = s; c.inScroll = s; c.points = { { "TOPLEFT", s, "TOPLEFT", 0, 0 } } end
M.SetVerticalScroll = function(s, v) s.vscroll = v; if s.scrollChild then s.scrollChild.points = { { "TOPLEFT", s, "TOPLEFT", 0, v } } end end
M.GetVerticalScroll = function(s) return s.vscroll or 0 end
M.SetSize = function(s, w, h) s.w, s.h = w, h; frameNo = frameNo + 1 end
M.SetWidth = function(s, w) s.w = w; frameNo = frameNo + 1 end
M.SetHeight = function(s, h) s.h = h; frameNo = frameNo + 1 end
M.ClearAllPoints = function(s) s.points = {}; frameNo = frameNo + 1 end
M.SetPoint = function(s, p, a, b, c, d)
  local rel, rp, x, y
  if a == nil then rel, rp, x, y = s.parent, p, 0, 0
  elseif type(a) == "number" then rel, rp, x, y = s.parent, p, a, b or 0
  elseif type(a) == "string" then rel, rp, x, y = s.parent, b or p, c or 0, d or 0
  else rel = a
    if type(b) == "string" then rp, x, y = b, c or 0, d or 0
    elseif type(b) == "number" then rp, x, y = p, b, c or 0
    else rp, x, y = p, 0, 0 end
  end
  for i, q in ipairs(s.points) do if q[1] == p then table.remove(s.points, i) break end end
  s.points[#s.points + 1] = { p, rel or s.parent, rp, x, y }
  frameNo = frameNo + 1
end
M.SetAllPoints = function(s, rel) rel = rel or s.parent; s.points = { { "TOPLEFT", rel, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0 } } end
local function plain(t) t = tostring(t or ""); t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  "); return t end
M.GetStringWidth = function(s) return #plain(rawget(s, "text")):gsub("[\128-\191]", "") * (s.fontSize or 12) * 0.62 end
M.GetStringHeight = function(s)
  local w = s.w
  local tw = s:GetStringWidth()
  local lines = 1
  local txt = plain(rawget(s, "text"))
  local nl = select(2, txt:gsub("\n", "")) + 1
  if s.nowrap then lines = 1 elseif w and w > 0 then lines = math.max(nl, math.ceil(tw / w) + nl - 1) else lines = nl end
  return lines * (s.fontSize or 12) * 1.3
end
function M.Rect(s)
  if s.rectGen == frameNo then return s.rl, s.rb, s.rw, s.rh end
  if s.computing then return nil end
  s.computing = true
  local L, R, T, B, CX, CY
  for _, q in ipairs(s.points) do
    local p, rel, rp, x, y = q[1], q[2], q[3], q[4], q[5]
    local rl, rb, rw, rh = 0, 0, 1920, 1080
    if rel and rel ~= UIParent then rl, rb, rw, rh = rel:Rect() end
    if rl then
      local ax = rp:find("LEFT") and rl or (rp:find("RIGHT") and rl + rw or rl + rw / 2)
      local ay = rp:find("TOP") and rb + rh or (rp:find("BOTTOM") and rb or rb + rh / 2)
      ax, ay = ax + x, ay + y
      if p:find("LEFT") then L = ax elseif p:find("RIGHT") then R = ax else CX = ax end
      if p:find("TOP") then T = ay elseif p:find("BOTTOM") then B = ay else CY = ay end
    end
  end
  local w = s.w
  if (not w or w == 0) and s.kind == "FontString" and not (L and R) then w = s:GetStringWidth() end
  local h = s.h
  if (not h or h == 0) and s.kind == "FontString" and not (T and B) then
    if L and R then s.w = R - L end
    h = s:GetStringHeight()
  end
  w, h = w or 0, h or 0
  if L and R then w = R - L elseif L then R = L + w elseif R then L = R - w elseif CX then L = CX - w / 2 else L = nil end
  if T and B then h = T - B elseif T then B = T - h elseif B then T = B + h elseif CY then B = CY - h / 2 else B = nil end
  s.computing = false
  if not L or not B then return nil end
  s.rectGen, s.rl, s.rb, s.rw, s.rh = frameNo, L, B, w, h
  return L, B, w, h
end
M.GetLeft = function(s) local l = s:Rect(); return l end
M.GetBottom = function(s) local _, b = s:Rect(); return b end
M.GetRight = function(s) local l, _, w = s:Rect(); return l and l + w end
M.GetTop = function(s) local _, b, _, h = s:Rect(); return b and b + h end
M.GetWidth = function(s) local _, _, w = s:Rect(); return w or s.w or 0 end
M.GetHeight = function(s) local _, _, _, h = s:Rect(); return h or s.h or 0 end
function NewLayoutFrame() frameNo = frameNo + 1 end

function CreateFrame(kind, name, parent)
  local f = newObj(kind, parent); allFrames[#allFrames+1] = f
  if name then _G[name] = f end
  return f
end
UIParent, GameTooltip = newObj(), newObj()
GameTooltip.shown = false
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
