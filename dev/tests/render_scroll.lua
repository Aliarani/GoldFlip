-- Zeichnet die Oberfläche als HTML nach (zum Prüfen der Ausrichtung)
local DIR, SP, OUT = arg[1], arg[2], arg[3]
dofile(SP .. "/stubs_layout.lua")
function UnitClass() return "Krieger", "WARRIOR", 1 end
function UnitLevel() return 54 end
function UnitName() return "Aliarani" end
function GetRealmName() return "" end
function UnitFactionGroup() return "Alliance" end
function GetInventoryItemLink() return nil end
function IsShiftKeyDown() return false end
C_Item.GetItemInfoInstant = function(id) local c = ({ 4, 7, 0, 9, 15, 2 })[id % 6 + 1] return id, "", "", c == 4 and "INVTYPE_CHEST" or "", 1, c, c == 15 and 2 or 0 end
local oldInfo = C_Item.GetItemInfo
local NAMES = { "Runenstoff", "Arkanitbarren", "Großer Heiltrank", "Muster: Runenstoffhose", "Winziger Welpling", "Geschwungener Dolch des Adlers" }
C_Item.GetItemInfo = function(id) if id >= 10000 then return NAMES[id % 6 + 1] .. " " .. id, "l", 2, 40, 40, "", "", 20, "", 1, 500 end return oldInfo(id) end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "Changelog", "GoldFlip" }) do assert(loadfile(DIR .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
d.tutorialSeen = true
local F = GoldFlipFrame
AuctionHouseFrame = CreateFrame("Frame", nil, UIParent)
fire("AUCTION_HOUSE_SHOW"); run(3)
local function E(id, p) return { itemKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, minPrice = p, totalQuantity = 7 } end
AH.pages = { {}, {} }
for i = 1, 60 do table.insert(AH.pages[i % 2 + 1], E(10000 + i, 300)) end
for _ = 1, 3 do F.scanBtn.scripts.OnClick(F.scanBtn); run(10); CLOCK = CLOCK + 3600 end
for i = 1, 60 do AH.pages[i % 2 + 1][math.floor((i - 1) / 2) + 1].minPrice = (i % 3 == 0) and 100 or 300 end
F.scanBtn.scripts.OnClick(F.scanBtn); run(10)
d.recipes = { [1] = { name = "Runenstoffhose", out = 10003, qty = 1, reagents = { { id = 10001, n = 5 } }, prof = "Schneiderei", chars = { ["Aliarani-"] = true }, diff = { ["Aliarani-"] = 0 } } }
ns.L.Add(d, { t = CLOCK, kind = "BUY", name = "Runenstoff 10001", itemID = 10001, count = 5, amount = 1500 })

local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }
local function vis(o) local f = o while f do if not f.shown then return false end f = f.parent end return true end
local function under(o, root) local f = o while f do if f == root then return true end f = f.parent end return false end
local function plain(t) t = tostring(t or ""); return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")) end
local function esc(t) return (t:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub("\n", "<br>")) end
local function rgba(c) return string.format("rgba(%d,%d,%d,%.2f)", math.floor((c[1] or 0) * 255), math.floor((c[2] or 0) * 255), math.floor((c[3] or 0) * 255), c[4] or 1) end
local function scrollClip(o)
  local f = o.parent
  while f do if f.scrollChild then return f end f = f.parent end
end
local function render(name, roots)
  NewLayoutFrame()
  local rl, rb, rw, rh = F:Rect()
  local top = rb + rh
  local out = { string.format('<div class="frame" style="width:%dpx;height:%dpx">', rw + 380, rh) }
  for _, o in ipairs(allObjs) do
    local inRoot = false
    for _, r in ipairs(roots) do if under(o, r) then inRoot = true end end
    if inRoot and vis(o) and o.layer ~= "HIGHLIGHT" then
      local l, b, w, h = o:Rect()
      local sc = scrollClip(o)
      local ok = l and w > 0 and h > 0
      if ok and sc then
        local sl, sb, sw, sh = sc:Rect()
        if not sl or b + h > sb + sh + 1 or b < sb - 1 then ok = false end
      end
      if ok then
        local z = (o.strata == "DIALOG" or (o.parent and o.parent.strata == "DIALOG")) and 100000 + o.order or o.order * 10 + (LAYER[o.layer] or 3)
        local x, y = l - rl, top - (b + h)
        if o.kind == "Texture" and (o.fill or o.icon) then
          local bg = o.fill and rgba(o.fill) or "rgba(120,110,90,0.9)"
          out[#out + 1] = string.format('<div style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;background:%s;z-index:%d"></div>', x, y, w, h, bg, z)
        elseif o.kind == "FontString" and rawget(o, "text") and plain(rawget(o, "text")) ~= "" then
          local raw = tostring(rawget(o, "text"))
          local hex = raw:match("^|c%x%x(%x%x%x%x%x%x)")
          local color = hex and ("#" .. hex) or (o.color and rgba(o.color) or "#eee")
          local just = (o.justify == "CENTER" and "center") or (o.justify == "RIGHT" and "flex-end") or "flex-start"
          out[#out + 1] = string.format('<div class="t" style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;color:%s;font-size:%dpx;justify-content:%s;%sz-index:%d">%s</div>',
            x, y, w, h, color, o.fontSize or 12, just, o.nowrap and "white-space:nowrap;overflow:hidden;" or "", z, esc(plain(raw)))
        end
      end
    end
  end
  out[#out + 1] = "</div>"
  local fh = io.open(OUT .. "/" .. name .. ".html", "w")
  fh:write('<html><head><meta charset="utf-8"><style>body{margin:0;background:#2a2620}.frame{position:relative;margin:10px}.frame div{position:absolute;box-sizing:border-box}.t{font-family:Arial,sans-serif;line-height:1.25;display:flex;align-items:center}</style></head><body>')
  fh:write(table.concat(out, "\n"))
  fh:write("</body></html>")
  fh:close()
end
local TB = TabsByID(F)
local roots = { F }
for _, id in ipairs({ "SNIPE", "VENDOR", "CRAFT", "UPGRADE", "SELL", "LOG", "FINANCE" }) do
  TB[id].scripts.OnClick(TB[id]); run(1)
  render(id, roots)
end
d.finance.view = "RHYTHM"; TB.FINANCE.scripts.OnClick(TB.FINANCE); render("RHYTHM", roots)
d.finance.view = "TX"; TB.FINANCE.scripts.OnClick(TB.FINANCE); render("TX", roots)
-- Einstellungen
TB.SNIPE.scripts.OnClick(TB.SNIPE)
F.gearBtn.scripts.OnClick(F.gearBtn); run(1)
local S
S = GoldFlipSettingsFrame
render("SETTINGS", { F, S })
for _, b in ipairs(S.navs) do b.scripts.OnClick(b); render("SET_" .. b.pageId, { F, S })
  if b.pageId == "UPGRADE" then local p = S.current; p:ClearAllPoints(); p:SetPoint("TOPLEFT", p:GetParent(), "TOPLEFT", 0, 300); render("SET_UPGRADE_SCROLL", { F, S }) end
end
F.gearBtn.scripts.OnClick(F.gearBtn)
-- Einführung
F.helpBtn.scripts.OnClick(F.helpBtn); run(1)
local box = select(1, ns.Market.TutorialActive())
for _ = 1, 4 do end
render("TUTORIAL", roots)
print("ok")
