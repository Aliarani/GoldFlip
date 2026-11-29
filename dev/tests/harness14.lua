local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
function GetInventoryItemLink() return nil end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
-- Entsättigung mitschreiben
local desat = {}
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN")
local F = GoldFlipFrame
for _, b in ipairs(F.tabs) do b.icon.SetDesaturated = function(self, v) desat[self] = v end end
local expected = { "SniperShot", "Coin_02", "Trade_BlackSmithing", "Chest_Plate06", "Bag_10", "Scroll_03", "Note_01" }
for step = 1, 7 do
  F.tabs[step].scripts.OnClick(F.tabs[step])
  for i, b in ipairs(F.tabs) do
    local tex = rawget(b.icon, "tex")
    assert(tex and tex:find(expected[i], 1, true), "Icon Tab " .. i)
    assert(b.icon.shown, "Icon sichtbar")
    assert(desat[b.icon] == (i ~= step), "nur aktiver Tab farbig")
  end
end
print("Icons:", rawget(F.tabs[1].icon, "tex"), "|", rawget(F.tabs[7].icon, "tex"))
print("ALLE TAB-ICON-TESTS OK")
