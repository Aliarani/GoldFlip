local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Paladin", "PALADIN", 2 end
function UnitLevel() return 54 end
function GetInventoryItemLink() return nil end
-- Forever: keine alten Talent-Funktionen, nur C_SpecializationInfo
GetTalentTabInfo, GetNumTalentTabs, GetNumTalents, GetTalentInfo = nil, nil, nil, nil
GetActiveTalentGroup, GetPrimaryTalentTree, GetSpecialization = nil, nil, nil
local groups = { [1] = { 0, 32, 13 }, [2] = { 40, 5, 0 } }
local active = 1
local NAMES = { "Heilig", "Schutz", "Vergeltung" }
local useSpecInfo = true
C_SpecializationInfo = {
  GetActiveSpecGroup = function() return active end,
  GetNumSpecializationsForClassID = function(classID) assert(classID == 2); return 3 end,
  GetSpecialization = function() return 1 end, -- liefert bei Forever nicht den Baum mit den meisten Punkten
  GetSpecializationInfo = function(i, _, _, _, _, group)
    if not useSpecInfo then return nil end
    local pts = groups[group or 1][i]
    return 380 + i, NAMES[i], "Beschreibung", 12345, "TANK", 1, pts, "bg", 0, true
  end,
  GetTalentInfo = function(q)
    if q.talentIndex > 9 then return nil end
    local pts = groups[q.groupIndex or 1][q.specializationIndex]
    local r = math.floor(pts / 9) + ((q.talentIndex <= pts % 9) and 1 or 0)
    return { name = "Talent" .. q.talentIndex, rank = r, maxRank = 5 }
  end,
}
C_ClassTalents, C_Traits = {}, {}
local ns = {}
local function load() for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; fire("ADDON_LOADED", "GoldFlip") end

-- Gespeichert ist noch das falsche "Heilig"
GoldFlipDB = { upgrade = { class = "PALADIN", spec = "HOLY", profile = "DEF", level = 54, initialized = true } }
load(); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
print("Forever, Primär:", d.upgrade.spec); assert(d.upgrade.spec == "PROT", "Schutz über C_SpecializationInfo")

-- Wechsel auf Sekundär
active = 2; fire("ACTIVE_TALENT_GROUP_CHANGED"); run(1)
print("Forever, Sekundär:", d.upgrade.spec, chat[#chat]); assert(d.upgrade.spec == "HOLY")
active = 1; fire("ACTIVE_TALENT_GROUP_CHANGED"); run(1); assert(d.upgrade.spec == "PROT")

-- Ersatzweg über einzelne Talente, falls GetSpecializationInfo keine Punkte liefert
useSpecInfo = false; d.upgrade.spec = "HOLY"
fire("PLAYER_TALENT_UPDATE"); run(1)
print("Forever, Talentränge:", d.upgrade.spec); assert(d.upgrade.spec == "PROT")
useSpecInfo = true

-- Tooltip und Diagnose
AuctionHouseFrame = CreateFrame("Frame", nil); fire("AUCTION_HOUSE_SHOW")
local F = GoldFlipFrame
F.tabs[4].scripts.OnClick(F.tabs[4])
local up = F.upCtl
up.me.scripts.OnEnter(up.me)
local c0 = #chat
SlashCmdList.GOLDFLIP("talente")
for i = c0 + 1, #chat do print("   " .. chat[i]) end
assert(chat[#chat]:find("Ergebnis: Baum 2 über Talentpunkte"), "Diagnose-Ergebnis")
print("ALLE FOREVER-SPEC-TESTS OK")
