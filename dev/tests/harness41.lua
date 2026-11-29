local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
-- 1) ohne Bibliotheken: eigener Knopf, NaN-Winkel wird abgefangen
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
GoldFlipDB = { settings = { showMinimap = false }, minimapAngle = 0/0 }
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(2)
local mm = GoldFlipMinimapButton
assert(mm and mm.shown, "Knopf nach der Korrektur sichtbar")
assert(GoldFlipDB.minimapAngle == nil, "NaN-Winkel zurückgesetzt")
GoldFlipDB.settings.showMinimap = false
SlashCmdList.GOLDFLIP("minimap")
assert(mm.shown and GoldFlipDB.settings.showMinimap, "/gf minimap blendet ein")
GoldFlip_OnAddonCompartmentClick(nil, "LeftButton")
print("ALLE MINIMAP-TESTS (1) OK")
