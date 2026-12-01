-- Minimap-Knopf mit Symbol (ab 1.34.1): Aufbau wie LibDBIcon im Classic-Client, ohne Masken.
-- Vorher: Farbfläche plus SetMask für Hintergrund und Symbol, ingame war kein Symbol zu sehen.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function GetInventoryItemLink() return nil end
-- Texturen des Minimap-Knopfs mitschreiben
local textures, masked, colored = {}, 0, 0
local origCreate = CreateFrame
CreateFrame = function(kind, name, parent, ...)
  local f = origCreate(kind, name, parent, ...)
  if name == "GoldFlipMinimapButton" then
    rawset(f, "CreateTexture", function(_, _, layer)
      local t = origCreate("Texture")
      local rec = { layer = layer }
      textures[#textures + 1] = rec
      rawset(t, "SetTexture", function(_, p) rec.tex = p end)
      rawset(t, "SetColorTexture", function() colored = colored + 1 end)
      rawset(t, "SetMask", function() masked = masked + 1 end)
      rawset(t, "AddMaskTexture", function() masked = masked + 1 end)
      rawset(t, "SetTexCoord", function(_, ...) rec.coord = { ... } end)
      rawset(t, "SetSize", function(_, w, h) rec.w, rec.h = w, h end)
      return t
    end)
  end
  return f
end
local ns = {}
for _, f in ipairs(tocFiles()) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(4)
CreateFrame = origCreate

local mm = GoldFlipMinimapButton
assert(mm and mm.shown, "Minimap-Knopf sichtbar")
local by = {}
for _, r in ipairs(textures) do by[r.layer] = r end
assert(masked == 0, "keine Masken (" .. masked .. ")")
assert(colored == 0, "keine Farbfläche als Hintergrund")
local icon = by.ARTWORK
assert(icon and icon.tex == "Interface\\Icons\\INV_Misc_Coin_01", "Symbol gesetzt: " .. tostring(icon and icon.tex))
assert(icon.coord and icon.coord[1] == 0.05 and icon.coord[4] == 0.95, "Symbol-Rand abgeschnitten")
assert(icon.w == 17 and icon.h == 17, "Symbolgröße wie LibDBIcon")
assert(by.BACKGROUND and by.BACKGROUND.tex == "Interface\\Minimap\\UI-Minimap-Background", "Hintergrund-Grafik")
assert(by.OVERLAY and by.OVERLAY.tex == "Interface\\Minimap\\MiniMap-TrackingBorder", "Rand")
assert(rawget(mm, "icon") and rawget(mm, "border") and rawget(mm, "background"), "Felder für Minimap-Sammler")
print("ALLE MINIMAP-SYMBOL-TESTS OK")
