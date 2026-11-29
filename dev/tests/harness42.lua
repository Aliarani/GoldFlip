local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
-- 2) mit LibDBIcon: Registrierung statt eigenem Knopf
local reg, shown = {}, {}
local libs = {
  ["LibDataBroker-1.1"] = { NewDataObject = function(_, name, t) reg.obj = t; return t end },
  ["LibDBIcon-1.0"] = { Register = function(_, name, obj, cfg) reg.name, reg.cfg = name, cfg end,
                        Show = function(_, n) shown[n] = true end, Hide = function(_, n) shown[n] = false end },
}
LibStub = setmetatable({}, { __call = function(_, n) return libs[n] end })
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(2)
assert(reg.name == "GoldFlip" and reg.obj.OnClick and shown.GoldFlip, "bei LibDBIcon registriert")
local tt = { lines = {} }
function tt:AddLine(t) self.lines[#self.lines + 1] = t end
function tt:AddDoubleLine(a, b) self.lines[#self.lines + 1] = a .. b end
reg.obj.OnTooltipShow(tt)
assert(tt.lines[1] == "GoldFlip")
reg.obj.OnClick(nil, "LeftButton")
GoldFlipDB.settings.showMinimap = false
SlashCmdList.GOLDFLIP("minimap")
assert(shown.GoldFlip and not GoldFlipDB.ldbIcon.hide, "/gf minimap über LibDBIcon")
print("ALLE MINIMAP-TESTS (2) OK")
