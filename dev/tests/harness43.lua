local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Magier", "MAGE", 8 end
function UnitLevel() return 60 end
C_AddOns = C_AddOns or {}
C_AddOns.GetAddOnMetadata = function(_, k) if k == "Version" then return "1.32.0" end end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "Changelog", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
assert(ns.CHANGELOG[1].version == "1.32.0", "neueste Version oben")
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(2)
local F = GoldFlipFrame
assert(F.newsBtn and F.newsBtn.active, "Neu-Knopf leuchtet bei ungesehener Version")
F.newsBtn.scripts.OnClick(F.newsBtn); run(1)
assert(F.changelog and F.changelog.shown, "Protokoll offen")
assert(GoldFlipDB.seenVersion == "1.32.0" and not F.newsBtn.active, "gesehen, Knopf normal")
F.newsBtn.scripts.OnClick(F.newsBtn)
assert(not F.changelog.shown, "zweiter Klick schließt")
-- Versionen absteigend sortiert (nur numerische Einträge prüfen)
local function num(v) local a, b, c = string.match(v, "^(%d+)%.(%d+)%.?(%d*)") return a and (tonumber(a) * 10000 + tonumber(b) * 100 + (tonumber(c) or 0)) end
local last = math.huge
for _, e in ipairs(ns.CHANGELOG) do local n = num(e.version); if n then assert(n <= last, "Reihenfolge: " .. e.version); last = n end end
print("ALLE CHANGELOG-TESTS OK")
