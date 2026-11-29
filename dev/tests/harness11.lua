local SP = arg[2]
dofile(SP .. "/stubs.lua")
local cls, level = "PALADIN", 54
function UnitClass() return "Paladin", cls, 2 end
function UnitLevel() return level end
function GetInventoryItemLink() return nil end
-- Talent-Stubs, umschaltbar
local mode = "new"          -- "new" (ID, Name, Beschr., Icon, Punkte), "classic" (Name, Icon, Punkte), "ranks", "none"
local groups = { [1] = { 0, 32, 13 }, [2] = { 40, 5, 0 } }
local active = 1
local specAnswer = 1        -- moderne Abfrage liefert (fälschlich) 1
function GetActiveTalentGroup() return active end
function GetNumTalentTabs() return 3 end
function GetSpecialization() return specAnswer end
function GetTalentTabInfo(i, _, _, group)
  local pts = groups[group or active][i]
  if mode == "new" then return 400 + i, "Baum" .. i, "Beschreibung", 12345, pts, "bg", 0, true end
  if mode == "classic" then return "Baum" .. i, "icon", pts, "bg" end
  return nil
end
function GetNumTalents(i) if mode == "ranks" then return 3 end return 0 end
function GetTalentInfo(i, j, _, _, group)
  local pts = groups[group or active][i]
  -- Punkte auf 3 Talente verteilt
  local r = math.floor(pts / 3) + ((j <= pts % 3) and 1 or 0)
  return "T" .. j, "icon", 1, j, r, 5
end
local ns = {}
local function load() for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end; fire("ADDON_LOADED", "GoldFlip") end

-- A) Dein Fall: neues Format, moderne Abfrage sagt fälschlich 1
GoldFlipDB = nil
load(); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
print("A) neues Format:", d.upgrade.spec); assert(d.upgrade.spec == "PROT", "Schutz erkannt trotz falscher Spec-Abfrage")

-- H) Alte gespeicherte falsche Wahl (HOLY aus 1.9) wird beim Login korrigiert
GoldFlipDB = { upgrade = { class = "PALADIN", spec = "HOLY", profile = "DEF", level = 54, initialized = true } }
load(); fire("PLAYER_LOGIN")
assert(GoldFlipDB.upgrade.spec == "HOLY"); run(5)
print("H) alte Wahl korrigiert:", GoldFlipDB.upgrade.spec); assert(GoldFlipDB.upgrade.spec == "PROT")
d = GoldFlipDB

-- B) klassisches Format
mode = "classic"; d.upgrade.spec = "HOLY"; d.upgrade.manualSpec = false
fire("PLAYER_TALENT_UPDATE"); run(1)
print("B) klassisch:", d.upgrade.spec); assert(d.upgrade.spec == "PROT")

-- C) nur Einzeltalente verfügbar
mode = "ranks"; d.upgrade.spec = "HOLY"
fire("CHARACTER_POINTS_CHANGED"); run(1)
print("C) Talentränge:", d.upgrade.spec); assert(d.upgrade.spec == "PROT")

-- E) Wechsel auf Sekundär (40 Heilig) -> automatisch Heilig, mit Chatmeldung
mode = "new"; active = 2
fire("ACTIVE_TALENT_GROUP_CHANGED"); run(1)
print("E) Sekundär:", d.upgrade.spec, chat[#chat]); assert(d.upgrade.spec == "HOLY" and chat[#chat]:find("Heilig"))
active = 1; fire("ACTIVE_TALENT_GROUP_CHANGED"); run(1); assert(d.upgrade.spec == "PROT")

-- Manuelle Wahl bleibt bei Talentänderungen erhalten
fire("AUCTION_HOUSE_SHOW"); AuctionHouseFrame = CreateFrame("Frame", nil)
local F = GoldFlipFrame
F.tabs[4].scripts.OnClick(F.tabs[4])
local up = F.upCtl
up.spec.next.scripts.OnClick(up.spec.next)          -- Schutz -> Vergeltung
assert(d.upgrade.spec == "RET" and d.upgrade.manualSpec)
fire("PLAYER_TALENT_UPDATE"); run(1)
assert(d.upgrade.spec == "RET", "manuelle Wahl bleibt")
-- Tooltip "Mein Charakter" zeigt Punkte
up.me.scripts.OnEnter(up.me)
-- Mein Charakter übernimmt wieder die Talente
up.me.scripts.OnClick(up.me)
assert(d.upgrade.spec == "PROT" and not d.upgrade.manualSpec, "Mein Charakter -> Talente")
print("Anzeige:", up.spec.text.text)

-- D) keine Punkte verteilt -> moderne Abfrage als letzte Möglichkeit
groups[1] = { 0, 0, 0 }; specAnswer = 3; d.upgrade.manualSpec = false
fire("PLAYER_TALENT_UPDATE"); run(1)
print("D) ohne Punkte:", d.upgrade.spec); assert(d.upgrade.spec == "RET")
-- ganz ohne Information: nichts ändern
specAnswer = 0; d.upgrade.spec = "PROT"
fire("PLAYER_TALENT_UPDATE"); run(1)
assert(d.upgrade.spec == "PROT", "ohne Info keine Änderung")

-- F) Druide: Bär bleibt Bär (gleicher Baum wie Katze)
cls = "DRUID"; groups[1] = { 5, 31, 15 }
d.upgrade.class = "DRUID"; d.upgrade.spec = "BEAR"; d.upgrade.manualSpec = false
fire("PLAYER_TALENT_UPDATE"); run(1)
assert(d.upgrade.spec == "BEAR", "Bär bleibt")
up.me.scripts.OnClick(up.me); assert(d.upgrade.spec == "BEAR", "Mein Charakter behält Bär")
d.upgrade.spec = "BALANCE"; fire("PLAYER_TALENT_UPDATE"); run(1)
assert(d.upgrade.spec == "CAT", "von Gleichgewicht auf Wilder Kampf -> Katze")
-- G) Client mag keine Zusatzparameter: nur GetTalentTabInfo(i) funktioniert
cls = "PALADIN"; d.upgrade.class = "PALADIN"; d.upgrade.spec = "HOLY"; d.upgrade.manualSpec = false
groups[1] = { 0, 32, 13 }; active = 1; mode = "new"; specAnswer = 1
local realTab = GetTalentTabInfo
GetTalentTabInfo = function(i, ...) if select("#", ...) > 0 then error("Usage: GetTalentTabInfo(tabIndex)") end return realTab(i) end
fire("PLAYER_TALENT_UPDATE"); run(1)
print("G) nur ein Parameter:", d.upgrade.spec); assert(d.upgrade.spec == "PROT")
GetTalentTabInfo = realTab

-- I) Nur der primäre Talentbaum (Cataclysm-Stil) ist abfragbar
local savedTab, savedNum = GetTalentTabInfo, GetNumTalents
GetTalentTabInfo, GetNumTalents = nil, nil
function GetPrimaryTalentTree() return 2 end
d.upgrade.spec = "HOLY"
fire("PLAYER_TALENT_UPDATE"); run(1)
print("I) Primärbaum:", d.upgrade.spec); assert(d.upgrade.spec == "PROT")

-- Diagnose per Shift+Klick: läuft, ändert nichts
local c0 = #chat
local shift = true; IsShiftKeyDown = function() return shift end
d.upgrade.spec = "RET"; d.upgrade.manualSpec = true
up.me.scripts.OnClick(up.me); shift = false
assert(d.upgrade.spec == "RET" and d.upgrade.manualSpec, "Diagnose ändert nichts")
for i = c0 + 1, #chat do print("   " .. chat[i]) end
assert(#chat - c0 >= 4, "Diagnose geschrieben")
-- Diagnose, wenn der Client gar keine Talent-Funktionen hat
GetPrimaryTalentTree, GetSpecialization, GetActiveTalentGroup, GetNumTalentTabs, GetTalentInfo = nil, nil, nil, nil, nil
SlashCmdList.GOLDFLIP("talente")
assert(chat[#chat]:find("Ergebnis: Baum nil"), "Diagnose ohne Funktionen")
up.me.scripts.OnEnter(up.me)
-- Mein Charakter ohne Talentinfo: Spec bleibt
up.me.scripts.OnClick(up.me)
assert(d.upgrade.spec == "RET" and not d.upgrade.manualSpec, "ohne Talentinfo bleibt die Spec")
print("ALLE SPEC-TESTS OK")
