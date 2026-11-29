-- Einführung: startet beim ersten Öffnen, führt durch die Tabs, merkt sich "gesehen"
local SP = arg[2]
dofile(SP .. "/stubs.lua")
function UnitClass() return "Krieger", "WARRIOR", 1 end
function UnitLevel() return 54 end
function GetInventoryItemLink() return nil end
local ns = {}
for _, f in ipairs({ "Theme", "Specs", "Ledger", "GoldFlip" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("GoldFlip", ns) end
fire("ADDON_LOADED", "GoldFlip"); fire("PLAYER_LOGIN"); run(5)
local d = GoldFlipDB
local F = GoldFlipFrame
local M = ns.Market
-- im Spiel sind Rahmen standardmäßig sichtbar; die Testumgebung startet sie versteckt
for _, f in ipairs({ F.scanBtn, F.loopBtn, F.gearBtn, F.helpBtn }) do f.shown = true end
for _, b in ipairs(F.tabs) do b.shown = true end
assert(not d.tutorialSeen)
F:Show(); run(1)
local active, step = M.TutorialActive()
assert(active and step == 1, "startet beim ersten Öffnen")
-- Box finden
local box
for _, f in ipairs(allFrames) do if rawget(f, "title") and type(f.title) == "table" and f.title.text == "Willkommen bei GoldFlip" then box = f end end
assert(box and box.shown and box.count.text == "1 / " .. #M.TUTORIAL_STEPS)
assert(box.back.enabled == false, "Zurück am Anfang aus")
-- alle Schritte durchgehen und prüfen, dass Tab und Ziel stimmen
local seenTabs = {}
for i = 2, #M.TUTORIAL_STEPS do
  box.next.scripts.OnClick(box.next)
  local a, s, target = M.TutorialActive()
  local st = M.TUTORIAL_STEPS[i]
  assert(a and s == i, "Schritt " .. i)
  if st.tab then seenTabs[st.tab] = true end
  if st.target then assert(target ~= nil, "Ziel sichtbar bei: " .. st.title) end
  assert(box.title.text == st.title and #box.text.text > 40)
  print(string.format("%2d %-22s %s", i, st.title, target and "markiert" or "-"))
end
for _, t in ipairs({ "SNIPE", "VENDOR", "CRAFT", "UPGRADE", "SELL", "LOG", "FINANCE" }) do assert(seenTabs[t], "Tab " .. t) end
assert(box.next.text == "Los geht's" and not box.skip.shown)
-- Zurück
box.back.scripts.OnClick(box.back)
assert(select(2, M.TutorialActive()) == #M.TUTORIAL_STEPS - 1)
box.next.scripts.OnClick(box.next); box.next.scripts.OnClick(box.next)
assert(not M.TutorialActive() and d.tutorialSeen, "fertig und gemerkt")
-- nächstes Öffnen: nicht mehr automatisch
F:Hide(); F:Show(); run(1)
assert(not M.TutorialActive())
-- über den ?-Knopf und per Befehl jederzeit
F.helpBtn.scripts.OnClick(F.helpBtn)
assert(M.TutorialActive())
box.skip.scripts.OnClick(box.skip)
assert(not M.TutorialActive())
SlashCmdList.GOLDFLIP("tutorial")
assert(M.TutorialActive())
-- Fenster schließen beendet die Einführung
F.scripts.OnHide(F)
assert(not M.TutorialActive())
-- Neuer Spieler schließt früh: kommt beim nächsten Öffnen wieder
d.tutorialSeen = nil
F:Show(); run(1)
assert(M.TutorialActive())
F.scripts.OnHide(F)
assert(not d.tutorialSeen, "zu früh geschlossen: nicht als gesehen gemerkt")
print("ALLE EINFÜHRUNGS-TESTS OK")
