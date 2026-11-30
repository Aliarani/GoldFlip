-- Fremde Berufe: Ein im Chat verlinkter Beruf (oder Gilde/NPC) wird nicht als eigener übernommen;
-- früher so übernommene Rezepte werden beim Login von Charakteren gelöst, die den Beruf nicht haben.
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 56 end
function GetInventoryItemLink() return nil end
function UnitName() return "Aliarani" end
function GetRealmName() return "Everlook" end
local ME, ALT = "Aliarani-Everlook", "Twink-Everlook"
local recipes = {
  [9001] = { learned = true, sch = { name = "Verzaubertes Leder", outputItemID = 600, quantityMin = 1,
             reagentSlotSchematics = { { quantityRequired = 1, reagents = { { itemID = 500 } } } } } },
  [9002] = { learned = false, sch = { name = "Ungelernt", outputItemID = 601, quantityMin = 1,
             reagentSlotSchematics = { { quantityRequired = 1, reagents = { { itemID = 500 } } } } } },
}
local linked, profName = true, "Verzauberkunst"
C_TradeSkillUI = {
  GetAllRecipeIDs = function() return { 9001, 9002 } end,
  GetRecipeInfo = function(id) return { recipeID = id, learned = recipes[id].learned } end,
  GetRecipeSchematic = function(id) return recipes[id].sch end,
  GetBaseProfessionInfo = function() return { professionName = profName } end,
  IsTradeSkillLinked = function() return linked, linked and "Fremder" or nil end,
}
-- Fertigkeiten des Charakters: Schmiedekunst und Kochkunst, keine Verzauberkunst
local skills = { { "Berufe", true, true }, { "Schmiedekunst", false }, { "Kochkunst", false },
                 { "Waffenfertigkeiten", true, true }, { "Schwerter", false } }
function GetNumSkillLines() return #skills end
function GetSkillLineInfo(i) local s = skills[i] return s[1], s[2], s[3] end

local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
local L = ns.L
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(8)
local d = GoldFlipDB

-- 1) verlinkter Beruf: nichts übernommen
local c0 = #chat
fire("TRADE_SKILL_SHOW"); run(2)
assert(not next(d.recipes), "verlinkter Beruf wird nicht übernommen")
for i = c0 + 1, #chat do assert(not chat[i]:find("Rezepte"), "keine Meldung") end
-- Gilde und NPC ebenso
linked = false
C_TradeSkillUI.IsTradeSkillGuild = function() return true end
assert(L.IsForeignTradeSkill() and L.CaptureRecipes(d, ME) == 0)
C_TradeSkillUI.IsTradeSkillGuild = nil
C_TradeSkillUI.IsNPCCrafting = function() return true end
assert(L.IsForeignTradeSkill())
C_TradeSkillUI.IsNPCCrafting = nil

-- 2) eigener Beruf: übernommen
profName = "Schmiedekunst"
fire("TRADE_SKILL_SHOW"); run(2)
assert(d.recipes[9001] and d.recipes[9001].chars[ME] and d.recipes[9002].unlearned[ME], "eigener Beruf übernommen")

-- 3) Altdaten wie im Spiel: Verzauberkunst Aliarani zugeschrieben, ein Rezept kann auch ein Twink
d.recipes = {
  [1] = { name = "A", out = 600, reagents = { { id = 500, n = 1 } }, prof = "Verzauberkunst", chars = { [ME] = true }, diff = { [ME] = 1 }, unlearned = {} },
  [2] = { name = "B", out = 601, reagents = { { id = 500, n = 1 } }, prof = "Verzauberkunst", chars = {}, unlearned = { [ME] = true } },
  [3] = { name = "C", out = 602, reagents = { { id = 500, n = 1 } }, prof = "Verzauberkunst", chars = { [ME] = true, [ALT] = true }, unlearned = {} },
  [4] = { name = "D", out = 603, reagents = { { id = 500, n = 1 } }, prof = "Schmiedekunst", chars = { [ME] = true }, unlearned = {} },
  [5] = { name = "E", out = 604, reagents = { { id = 500, n = 1 } }, prof = "Verhüttung", chars = { [ME] = true }, unlearned = {} },
  [6] = { name = "F", out = 605, reagents = { { id = 500, n = 1 } }, chars = { [ME] = true }, unlearned = {} }, -- ohne Beruf
}
skills[#skills + 1] = { "Bergbau", false }
local profs = L.PlayerProfessions()
assert(profs and profs.Schmiedekunst and not profs.Verzauberkunst)
c0 = #chat
fire("PLAYER_LOGIN"); run(8)
local said
for i = c0 + 1, #chat do if chat[i]:find("Rezepte aus Berufen entfernt") then said = chat[i] end end
print(said)
assert(said and said:find("^.-3 Rezepte"), "Meldung mit Anzahl")
assert(not d.recipes[1] and not d.recipes[2], "fremde Rezepte entfernt")
assert(d.recipes[3] and not d.recipes[3].chars[ME] and d.recipes[3].chars[ALT], "Twink behält sein Rezept")
assert(d.recipes[4] and d.recipes[5] and d.recipes[6], "eigene Berufe, Verhüttung (Bergbau) und Rezepte ohne Beruf bleiben")

-- 4) zugeklappte Gruppe: Berufe nicht sicher lesbar, nichts wird gelöscht
skills[1][3] = false
assert(L.PlayerProfessions() == nil)
d.recipes[7] = { name = "G", out = 606, reagents = { { id = 500, n = 1 } }, prof = "Verzauberkunst", chars = { [ME] = true }, unlearned = {} }
fire("PLAYER_LOGIN"); run(8)
assert(d.recipes[7], "nichts gelöscht, wenn die Liste unvollständig ist")
print("ALLE FREMDBERUF-TESTS OK")
