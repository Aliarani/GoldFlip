local SP = arg[2]
dofile(SP .. "/stubs.lua")
local cls = "PALADIN"
function UnitClass() return "Paladin", cls, cls == "PALADIN" and 2 or 11 end
function UnitLevel() return 54 end
function GetInventoryItemLink() return nil end
GetTalentTabInfo, GetNumTalentTabs, GetNumTalents, GetTalentInfo = nil, nil, nil, nil
GetActiveTalentGroup, GetPrimaryTalentTree, GetSpecialization = nil, nil, nil
-- Wie in deiner Diagnose
C_SpecializationInfo = {
  GetActiveSpecGroup = function() return 1 end,
  GetSpecialization = function() return 1 end,
  GetNumSpecializationsForClassID = function() return 1 end,
  GetSpecializationInfo = function(i)
    if i == 1 then return 1486, "Paladin", "", 626003, "DAMAGER", 4, 0, nil, 0 end
    return 0, nil, nil, nil, nil, nil, 0, nil, 0
  end,
  GetTalentInfo = function(q) if not q.tier then error("C_SpecializationInfo.GetTalent: query.tier must be specified") end return nil end,
}
-- Traits wie im Forever-API-Dokument: ein Baum, drei Gruppen, 0-Punkte-Gruppen fehlen
local names = { "Heilig", "Schutz", "Vergeltung" }
local spent = { [11601] = 0, [11602] = 32, [11603] = 13 }
C_ClassTalents = { GetActiveConfigID = function() return 55 end }
C_Traits = {
  GetConfigInfo = function(id) assert(id == 55); return { ID = 55, type = 4, name = "Paladin", treeIDs = { 1110 } } end,
  GetGroupDisplayInfoByTreeID = function(tree)
    assert(tree == 1110)
    -- absichtlich nicht sortiert
    return { { groupID = 11603, displayName = names[3], orderIndex = 2 },
             { groupID = 11601, displayName = names[1], orderIndex = 0 },
             { groupID = 11602, displayName = names[2], orderIndex = 1 } }
  end,
  GetGroupCurrencyInfo = function(configID, ids)
    assert(configID == 55 and #ids == 3)
    local out = {}
    for _, gid in ipairs(ids) do
      if spent[gid] > 0 then
        out[#out + 1] = { traitNodeGroupID = gid, currencyInfos = { { traitCurrencyID = 3820, spent = spent[gid], quantity = 0 } } }
      end
    end
    return out
  end,
}
local ns = {}
local function load() for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; fire("ADDON_LOADED", "GoldFlip") end
GoldFlipDB = { upgrade = { class = "PALADIN", spec = "HOLY", profile = "DEF", level = 54, initialized = true } }
load(); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
print("Forever (Traits):", d.upgrade.spec); assert(d.upgrade.spec == "PROT", "Schutz über Traits")

-- Umskillen auf Vergeltung 40 -> Ereignis aus dem Traits-System
spent = { [11601] = 0, [11602] = 5, [11603] = 40 }
fire("TRAIT_CONFIG_UPDATED", 55); run(1)
print("nach Umskillen:", d.upgrade.spec, chat[#chat]); assert(d.upgrade.spec == "RET")
spent = { [11601] = 0, [11602] = 32, [11603] = 13 }
fire("TRAIT_TREE_CURRENCY_INFO_UPDATED", 1110); run(1); assert(d.upgrade.spec == "PROT")

-- Englischer Client: Namen passen nicht -> Reihenfolge entscheidet
names = { "Holy", "Protection", "Retribution" }
d.upgrade.spec = "HOLY"; fire("PLAYER_TALENT_UPDATE"); run(1)
assert(d.upgrade.spec == "PROT", "Reihenfolge als Ersatz")
names = { "Heilig", "Schutz", "Vergeltung" }

-- Tooltip und Diagnose
AuctionHouseFrame = CreateFrame("Frame", nil); fire("AUCTION_HOUSE_SHOW")
local F = GoldFlipFrame
F.tabs[4].scripts.OnClick(F.tabs[4])
local up = F.upCtl
up.me.scripts.OnEnter(up.me)
local c0 = #chat
SlashCmdList.GOLDFLIP("talente")
for i = c0 + 1, #chat do print("   " .. chat[i]) end
assert(chat[#chat]:find("Ergebnis: Baum 2 über Talentpunkte"))

-- Druide: "Wilder Kampf" passt zu Katze und Bär; Bär bleibt Bär
cls = "DRUID"
names = { "Gleichgewicht", "Wilder Kampf", "Wiederherstellung" }
spent = { [11601] = 5, [11602] = 31, [11603] = 15 }
d.upgrade.class = "DRUID"; d.upgrade.spec = "BEAR"; d.upgrade.manualSpec = false
fire("PLAYER_TALENT_UPDATE"); run(1)
assert(d.upgrade.spec == "BEAR", "Bär bleibt")
d.upgrade.spec = "RESTO"; fire("PLAYER_TALENT_UPDATE"); run(1)
assert(d.upgrade.spec == "CAT", "Wilder Kampf -> Katze")
-- Traits nicht lesbar: Forever-"Spezialisierung" (= Klasse) darf nicht zu Heilig führen
cls = "PALADIN"; d.upgrade.class = "PALADIN"; d.upgrade.spec = "PROT"; d.upgrade.manualSpec = false
C_ClassTalents.GetActiveConfigID = function() return nil end
fire("PLAYER_TALENT_UPDATE"); run(1)
print("ohne Traits:", d.upgrade.spec); assert(d.upgrade.spec == "PROT", "keine Rückkehr zu Heilig")
print("ALLE TRAITS-TESTS OK")
