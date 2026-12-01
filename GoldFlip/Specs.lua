-- GoldFlip: Klassen-, Spec- und Stat-Gewichtungsdaten für WoW: Forever
--
-- Die Reihenfolge der Stats folgt den WoW-Forever-Stat-Prioritäten von Icy Veins
-- (Stand November 2026, dort selbst als vorläufig markiert; Waffen-Setups zusätzlich nach den Warcraft-Tavern-Guides). Die Zahlen sind
-- Richtwerte, die aus dieser Reihenfolge abgeleitet sind, keine Simulationen.
--
-- Einheiten der Gewichte (bezogen auf den Wert, den das Item liefert):
--   Primärstats, Rüstung, AP, Zauber-/Heilmacht, MP5, Verteidigung: pro Punkt
--   hit, shit, crit, scrit, haste, exp, dodge, parry, block: pro 1 %
--   dps (Nahkampfwaffe) / rdps (Fernkampfwaffe): pro 1 Schaden pro Sekunde
-- Der Hauptstat einer Spec hat ungefähr den Wert 1.

local _, ns = ...

-- Waffen-Unterklassen (Enum.ItemWeaponSubclass)
local AXE1, AXE2, BOW, GUN, MACE1, MACE2, POLE, SWORD1, SWORD2 = 0, 1, 2, 3, 4, 5, 6, 7, 8
local STAFF, FIST, DAGGER, THROWN, XBOW, WAND = 10, 13, 15, 16, 18, 19
-- Rüstungs-Unterklassen (Enum.ItemArmorSubclass)
local CLOTH, LEATHER, MAIL, PLATE = 1, 2, 3, 4
local SHIELD, LIBRAM, IDOL, TOTEM = 6, 7, 8, 9

ns.ARMOR_SUB = { MISC = 0, CLOTH = CLOTH, LEATHER = LEATHER, MAIL = MAIL, PLATE = PLATE,
                 SHIELD = SHIELD, LIBRAM = LIBRAM, IDOL = IDOL, TOTEM = TOTEM }

-- Defensive Stats: werden durch das Profil (offensiv/defensiv) skaliert
ns.DEFENSIVE_STATS = { sta = true, armor = true, def = true, dodge = true,
                       parry = true, block = true, bv = true }

-- Grundwerte für Defensiv-Stats, falls eine Spec sie nicht selbst festlegt
ns.BASE_DEFENSE = { sta = 0.25, armor = 0.005, def = 0.3, dodge = 3, parry = 3, block = 1, bv = 0.05 }

-- Für Schadens- und Heil-Specs verschieben die Profile nur die kleinen Grundwerte für
-- Überleben (BASE_DEFENSE). Bei Tanks SIND Ausdauer, Rüstung & Co. die Hauptwerte; dort
-- verschieben die Profile nur leicht zwischen Bedrohung und Überleben (tank*-Faktoren).
-- Plätze, die sich ein Item teilen (für "ein Top-Deal je Platz")
ns.SLOT_GROUP = {
    INVTYPE_ROBE = "INVTYPE_CHEST", INVTYPE_WEAPONMAINHAND = "INVTYPE_WEAPON",
    INVTYPE_RANGEDRIGHT = "INVTYPE_RANGED", INVTYPE_THROWN = "INVTYPE_RANGED",
    INVTYPE_SHIELD = "OFFHAND", INVTYPE_HOLDABLE = "OFFHAND", INVTYPE_WEAPONOFFHAND = "OFFHAND",
}

-- Schwellen für "Top-Deal" bei Upgrades
ns.TOP_DEAL = { pct = 25, char = 1.5, ratio = 1.3 }

ns.PROFILES = {
    { id = "OFF", label = "Offensiv",   offense = 1.15, defense = 0.25, tankOffense = 1.25, tankDefense = 0.8 },
    { id = "BAL", label = "Ausgewogen", offense = 1.0,  defense = 1.0,  tankOffense = 1.0,  tankDefense = 1.0 },
    { id = "DEF", label = "Defensiv",   offense = 0.7,  defense = 2.5,  tankOffense = 0.8,  tankDefense = 1.25 },
}

-- Deutsche Namen der Stats für Tooltips
ns.STAT_NAMES = {
    str = "Stärke", agi = "Beweglichkeit", sta = "Ausdauer", int = "Intelligenz",
    spi = "Willenskraft", armor = "Rüstung", ap = "Angriffskraft", rap = "Distanz-AP",
    hit = "Trefferchance", shit = "Zaubertreffer", crit = "Kritisch", scrit = "Zauberkritisch",
    haste = "Tempo", exp = "Expertise", sp = "Zaubermacht", sd = "Zauberschaden", heal = "Heilmacht",
    mp5 = "MP5", def = "Verteidigung", dodge = "Ausweichen", parry = "Parieren",
    block = "Blocken", bv = "Blockwert", spen = "Zauberdurchschlag", dps = "Waffen-DPS",
    rdps = "Fernkampf-DPS", wskill = "Waffenfertigkeit", speed = "Waffentempo", procdps = "Proc (geschätzt)",
}

-- caster = true: allgemeiner Treffer-/Krit zählt als Zauber-Treffer/-Krit
-- tree = Index des Talentbaums (für die automatische Erkennung)
-- gear = Waffen laut Build (Icy Veins / Warcraft Tavern, WoW: Forever):
--   one = Einhandwaffen-Arten (Haupthand), two = Zweihandwaffen-Arten,
--   oh  = Nebenhand: "dual" (zweite Einhandwaffe), "shield", "hold" (Nebenhand-Gegenstand)
--         oder eine Kombination wie "shield,hold"; nil = keine Nebenhand,
--   ranged = Fernkampf-Arten (auch Zauberstäbe und Wurfwaffen)
-- caps = Obergrenzen, ab denen ein Stat kaum noch zählt (hit in %, def als Fertigkeit)

-- häufige Waffenlisten
local W_STR1 = { AXE1, MACE1, SWORD1, FIST, DAGGER }       -- Einhand für Furor (BiS: Persuader + Felstriker)
local W_STR2 = { AXE2, MACE2, SWORD2, POLE }               -- Zweihand für Krieger/Paladin-Builds
local R_PHYS = { BOW, GUN, XBOW, THROWN }                  -- Werte-Träger im Fernkampfplatz
local CASTER_GEAR = { two = { STAFF }, one = { DAGGER, SWORD1 }, oh = "hold", ranged = { WAND } }
local HUNTER_GEAR = { two = { AXE2, SWORD2, POLE, STAFF }, one = { AXE1, SWORD1, FIST, DAGGER }, oh = "dual",
                      ranged = { BOW, GUN, XBOW } }

ns.CLASSES = {
    WARRIOR = {
        name = "Krieger", color = "ffc79c6e", dual = true,
        armor = { { 1, MAIL }, { 40, PLATE } }, shield = true,
        weapons = { AXE1, AXE2, BOW, GUN, MACE1, MACE2, POLE, SWORD1, SWORD2, STAFF, FIST, DAGGER, THROWN, XBOW },
        specs = {
            -- Waffenschaden > Treffer > Expertise > Krit > Stärke; Zweihandwaffe
            { id = "ARMS", name = "Waffen", tree = 1, src = "arms-warrior-melee-dps", swing = { two = 0.3 },
              gear = { two = W_STR2, ranged = R_PHYS }, caps = { hit = 8 },
              w = { dps = 7, hit = 14, exp = 12, crit = 15, wskill = 12, str = 1, agi = 0.55, ap = 0.5, haste = 6, rdps = 0.3 } },
            -- Waffenschaden > Treffer > Expertise > Krit > Stärke; zwei Einhandwaffen
            { id = "FURY", name = "Furor", tree = 2, src = "fury-warrior-melee-dps", swing = { one = 0.1 },
              gear = { one = W_STR1, oh = "dual", ranged = R_PHYS }, caps = { hit = 8 },
              w = { dps = 6, hit = 14, exp = 12, crit = 15, wskill = 12, str = 1, agi = 0.55, ap = 0.5, haste = 7, rdps = 0.3 } },
            -- offensiv: Treffer, Expertise, Bew., Stärke, Ausd. | defensiv: Ausd., Rüstung, Bew., Ausw./Parieren, Vert.
            { id = "PROT", name = "Schutz", tree = 3, tank = true, src = "protection-warrior-tank", swing = { fastOne = 60 },
              gear = { one = { AXE1, MACE1, SWORD1, FIST, DAGGER }, oh = "shield", ranged = R_PHYS },
              caps = { hit = 8, def = 440 },
              w = { hit = 24, exp = 18, haste = 8.4, agi = 1.0, str = 0.8, ap = 0.4, dps = 2.5, crit = 5,
                    sta = 1.5, armor = 0.08, def = 1.0, dodge = 14, parry = 13, block = 6, bv = 0.5, rdps = 0.2 } },
        },
    },
    PALADIN = {
        name = "Paladin", color = "fff58cba",
        armor = { { 1, MAIL }, { 40, PLATE } }, shield = true, relic = LIBRAM,
        weapons = { AXE1, AXE2, MACE1, MACE2, POLE, SWORD1, SWORD2 },
        specs = {
            -- Heilung > Int > Willenskraft > MP5 > Krit; Einhand + Schild oder Nebenhand (keine Stäbe)
            { id = "HOLY", name = "Heilig", tree = 1, caster = true, src = "holy-paladin-healer",
              gear = { one = { MACE1, SWORD1, AXE1 }, oh = "shield,hold" },
              w = { heal = 1, sp = 1, int = 0.9, spi = 0.7, mp5 = 0.6, scrit = 6 } },
            -- Immer Einhand + Schild, Waffen-DPS zählt (Zauberwaffen meist schlecht).
            -- Eigene Gewichte je Spielweise nach den drei Prioritätslisten des Forever-Guides
            -- (Defensiv / Ausgewogen / Offensiv), mit Stufen: Treffer bis 8 % (Nahkampf), dann
            -- bis 17 % (Zauber); Expertise bis 6,5 %, dann bis 14 %; Verteidigung bis 440, danach weniger.
            { id = "PROT", name = "Schutz", tree = 2, tank = true, src = "protection-paladin-tank", swing = { fastOne = 15 },
              gear = { one = { MACE1, SWORD1, AXE1 }, oh = "shield" },
              tiers = { hit = { { 8, "hit" }, { 17, "hit2" } }, exp = { { 6.5, "exp" }, { 14, "exp2" } },
                        def = { { 440, "def" }, { math.huge, "def2" } } },
              w = { sta = 1.0, sp = 0.82, hit = 17.2, hit2 = 7.4, shit = 7.4, def = 1.02, def2 = 0.72, armor = 0.08,
                    exp = 12.3, exp2 = 6.2, agi = 0.7, block = 3.25, parry = 6.6, dodge = 6.0, crit = 9.8,
                    haste = 5.7, str = 0.25, int = 0.2, bv = 0.1, dps = 2.5 },
              pw = {
                  DEF = { sta = 1.0, def = 1.14, def2 = 0.9, armor = 0.09, agi = 0.85, block = 4.0, sp = 0.6,
                          parry = 7.8, dodge = 7.2, str = 0.55, hit = 12.6, hit2 = 5.4, shit = 5.4, exp = 9,
                          exp2 = 4.5, crit = 7.2, haste = 4.2, int = 0.2, bv = 0.15, dps = 1.5 },
                  BAL = { sta = 1.0, sp = 0.82, hit = 17.2, hit2 = 7.4, shit = 7.4, def = 1.02, def2 = 0.72, armor = 0.08,
                          exp = 12.3, exp2 = 6.2, agi = 0.7, block = 3.25, parry = 6.6, dodge = 6.0, crit = 9.8,
                          haste = 5.7, str = 0.25, int = 0.2, bv = 0.1, dps = 2.5 },
                  OFF = { sp = 0.86, hit = 18.1, hit2 = 7.7, shit = 7.7, exp = 12.9, exp2 = 6.5, crit = 10.3, sta = 0.8,
                          haste = 6.0, str = 0.6, agi = 0.55, def = 0.6, def2 = 0.42, armor = 0.045, block = 2.0,
                          parry = 3.6, dodge = 3.0, int = 0.2, bv = 0.08, dps = 3.5 },
              } },
            -- Twist: Waffenschaden > Treffer (8 %) > Expertise (6,5 %) > Zaubermacht > Stärke; Zweihandwaffe
            { id = "RET", name = "Vergeltung", tree = 3, src = "retribution-paladin-melee-dps", swing = { two = 0.15 },
              gear = { two = W_STR2 }, caps = { hit = 8 },
              w = { dps = 6.3, hit = 32, exp = 24, crit = 17, haste = 16.6, wskill = 14, str = 1.08, sp = 0.86,
                    agi = 0.86, int = 0.68, spen = 0.23, ap = 0.45 } },
            -- Shockadin: Waffen-DPS > Treffer > Zaubermacht > Krit > Expertise; Zweihand
            -- (BiS: The Unstoppable Force, Zaubermacht-Verzauberungen)
            { id = "SHOCK", name = "Vergeltung (Shockadin)", tree = 3, src = "retribution-paladin-melee-dps", swing = { two = 0.1 },
              gear = { two = W_STR2 }, caps = { hit = 8 },
              w = { dps = 6, hit = 13, sp = 1.1, crit = 9, exp = 8, str = 0.6, agi = 0.45, int = 0.5, ap = 0.35 } },
        },
    },
    HUNTER = {
        name = "Jäger", color = "ffabd473", dual = true,
        armor = { { 1, LEATHER }, { 40, MAIL } },
        weapons = { AXE1, AXE2, BOW, GUN, POLE, SWORD1, SWORD2, STAFF, FIST, DAGGER, THROWN, XBOW },
        specs = {
            -- Fernkampfwaffe > Treffer > Krit > Bew. > AP; Nahkampfwaffe nur Werte-Träger
            { id = "BM", name = "Tierherrschaft", tree = 1, src = "beast-mastery-hunter-ranged-dps", swing = { ranged = 0.15 },
              gear = HUNTER_GEAR, caps = { hit = 8 },
              w = { rdps = 6, hit = 12, crit = 14, agi = 1, ap = 0.45, rap = 0.45, int = 0.3, dps = 0 } },
            -- wie Tierherrschaft, Int etwas über AP (Sorgfältiges Zielen)
            { id = "MM", name = "Treffsicherheit", tree = 2, src = "marksmanship-hunter-ranged-dps", swing = { ranged = 0.2 },
              gear = HUNTER_GEAR, caps = { hit = 8 },
              w = { rdps = 6, hit = 12, crit = 14, agi = 1, ap = 0.45, rap = 0.45, int = 0.5, dps = 0 } },
            -- Waffenschaden > Treffer > Krit > Bew. > AP, Int wichtig; Nahkampf möglich
            { id = "SV", name = "Überleben", tree = 3, src = "survival-hunter-melee-dps", swing = { ranged = 0.15 },
              gear = HUNTER_GEAR, caps = { hit = 8 },
              w = { rdps = 6, hit = 12, crit = 14, agi = 1, int = 0.6, ap = 0.45, rap = 0.45, dps = 2 } },
            -- Überleben im Nahkampf (eigene BiS-Liste): zwei Einhandwaffen (Sword of Zeal + Distracting
            -- Dagger), Nahkampf-DPS zählt, Fernkampfwaffe nur noch Werte-Träger
            { id = "SVM", name = "Überleben (Nahkampf)", tree = 3, src = "survival-hunter-melee-dps", swing = { one = 0.2 },
              gear = HUNTER_GEAR, caps = { hit = 8 },
              w = { dps = 5, hit = 12, crit = 14, agi = 1, ap = 0.5, rap = 0.25, int = 0.5, rdps = 1.5, str = 0.3 } },
        },
    },
    ROGUE = {
        name = "Schurke", color = "fffff569", dual = true,
        armor = { { 1, LEATHER } },
        weapons = { BOW, GUN, MACE1, SWORD1, FIST, DAGGER, THROWN, XBOW },
        specs = {
            -- Treffer > Bew. > Waffe > Krit > Tempo; zwei Dolche
            { id = "ASSA", name = "Meucheln", tree = 1, src = "assassination-rogue-melee-dps", swing = { one = 0.2, fastOh = 30 },
              gear = { one = { DAGGER }, oh = "dual", ranged = R_PHYS }, caps = { hit = 8 },
              w = { hit = 14, exp = 12, wskill = 10, agi = 1, dps = 5, crit = 14, haste = 6, ap = 0.5, str = 0.5, rdps = 0.3 } },
            -- Treffer > Bew. > Waffenschaden > Krit/Tempo; jede Waffenart, beidhändig
            { id = "COMBAT", name = "Kampf", tree = 2, src = "combat-rogue-melee-dps", swing = { one = 0.25, fastOh = 30 },
              gear = { one = { SWORD1, MACE1, FIST, DAGGER }, oh = "dual", ranged = R_PHYS }, caps = { hit = 8 },
              w = { hit = 14, exp = 12, wskill = 10, agi = 1, dps = 5, crit = 13, haste = 9, ap = 0.5, str = 0.5, rdps = 0.3 } },
            -- Waffenschaden > Expertise > Treffer > Waffenkunde > Bew.; Krit niedrig
            { id = "SUB", name = "Täuschung", tree = 3, src = "subtlety-rogue-melee-dps", swing = { one = 0.2, fastOh = 30 },
              gear = { one = { DAGGER, SWORD1, MACE1, FIST }, oh = "dual", ranged = R_PHYS }, caps = { hit = 8 },
              w = { dps = 6, exp = 13, hit = 12, wskill = 10, agi = 1, ap = 0.5, crit = 8.5, haste = 6,
                    str = 0.4, sta = 0.3, rdps = 0.3 } },
        },
    },
    PRIEST = {
        name = "Priester", color = "ffffffff",
        armor = { { 1, CLOTH } },
        weapons = { MACE1, STAFF, DAGGER, WAND },
        specs = {
            -- Heilung > MP5 > Willenskraft > Int > Krit
            { id = "DISC", name = "Disziplin", tree = 1, caster = true, src = "discipline-priest-healer",
              gear = { two = { STAFF }, one = { MACE1, DAGGER }, oh = "hold", ranged = { WAND } },
              w = { heal = 1, sp = 1, mp5 = 1.4, spi = 0.8, int = 0.7, scrit = 5, rdps = 0.3 } },
            { id = "HOLY", name = "Heilig", tree = 2, caster = true, src = "holy-priest-healer",
              gear = { two = { STAFF }, one = { MACE1, DAGGER }, oh = "hold", ranged = { WAND } },
              w = { heal = 1, sp = 1, mp5 = 1.4, spi = 0.8, int = 0.7, scrit = 4, rdps = 0.3 } },
            -- Treffer (17 %) > Zaubermacht > Krit > Zauberdurchschlag > Willenskraft
            { id = "SHADOW", name = "Schatten", tree = 3, caster = true, src = "shadow-priest-ranged-dps",
              gear = { two = { STAFF }, one = { MACE1, DAGGER }, oh = "hold", ranged = { WAND } },
              w = { shit = 14, sp = 1, scrit = 8, spen = 1.0, spi = 0.4, int = 0.3, haste = 5, rdps = 0.5 } },
        },
    },
    SHAMAN = {
        name = "Schamane", color = "ff0070de",
        armor = { { 1, LEATHER }, { 40, MAIL } }, shield = true, relic = TOTEM,
        weapons = { AXE1, AXE2, MACE1, MACE2, STAFF, FIST, DAGGER },
        specs = {
            -- Zaubermacht > Treffer (17 %) > Krit > Int > MP5; Einhand + Schild oder Nebenhand (BiS: Witchblade + Therazane's Touch), Stab
            { id = "ELE", name = "Elementar", tree = 1, caster = true, src = "elemental-shaman-ranged-dps",
              gear = { one = { MACE1, AXE1, FIST, DAGGER }, oh = "shield,hold", two = { STAFF } },
              w = { sp = 1, shit = 13, scrit = 9, spen = 1.0, int = 0.5, mp5 = 0.45, haste = 5 } },
            -- Waffenschaden > Treffer > Expertise > Krit > Stärke > Int; langsame Zweihandwaffe
            { id = "ENH", name = "Verstärkung", tree = 2, src = "enhancement-shaman-melee-dps", swing = { two = 0.2 },
              gear = { two = { AXE2, MACE2 } }, caps = { hit = 8 },
              w = { dps = 7, hit = 13, exp = 11, crit = 10, str = 1, int = 0.7, agi = 0.5, sp = 0.3, ap = 0.5 } },
            -- Heilung > Krit > Int > Willenskraft > MP5; Einhand + Schild oder Nebenhand (BiS: Gift of the Elven Magi + Penelope's Rose), Stab
            { id = "RESTO", name = "Wiederherstellung", tree = 3, caster = true, src = "restoration-shaman-healer",
              gear = { one = { MACE1, AXE1, FIST, DAGGER }, oh = "shield,hold", two = { STAFF } },
              w = { heal = 1, sp = 1, scrit = 11, int = 0.8, spi = 0.6, mp5 = 0.5 } },
        },
    },
    MAGE = {
        name = "Magier", color = "ff69ccf0",
        armor = { { 1, CLOTH } },
        weapons = { SWORD1, STAFF, DAGGER, WAND },
        specs = {
            -- alle Magier: Treffer (17 %) > Zaubermacht > Krit > Int > MP5 > Willenskraft
            { id = "ARCANE", name = "Arkan", tree = 1, caster = true, src = "arcane-mage-ranged-dps",
              gear = CASTER_GEAR,
              w = { shit = 14, sp = 1, scrit = 9, spen = 1.0, int = 0.5, mp5 = 0.4, spi = 0.25, haste = 6, rdps = 0.5 } },
            { id = "FIRE", name = "Feuer", tree = 2, caster = true, src = "fire-mage-ranged-dps",
              gear = CASTER_GEAR,
              w = { shit = 14, sp = 1, scrit = 10, spen = 1.0, int = 0.45, mp5 = 0.4, spi = 0.25, haste = 6, rdps = 0.5 } },
            { id = "FROST", name = "Frost", tree = 3, caster = true, src = "frost-mage-ranged-dps",
              gear = CASTER_GEAR,
              w = { shit = 14, sp = 1, scrit = 9, spen = 1.0, int = 0.45, mp5 = 0.4, spi = 0.25, haste = 6, rdps = 0.5 } },
        },
    },
    WARLOCK = {
        name = "Hexenmeister", color = "ff9482c9",
        armor = { { 1, CLOTH } },
        weapons = { SWORD1, STAFF, DAGGER, WAND },
        specs = {
            -- Treffer > Zaubermacht > Krit > Tempo > Int
            { id = "AFFLI", name = "Gebrechen", tree = 1, caster = true, src = "affliction-warlock-ranged-dps",
              gear = CASTER_GEAR,
              w = { shit = 14, sp = 1, scrit = 8, haste = 7, spen = 1.0, int = 0.2, sta = 0.1, rdps = 0.5 } },
            { id = "DEMO", name = "Dämonologie", tree = 2, caster = true, src = "demonology-warlock-ranged-dps",
              gear = CASTER_GEAR,
              w = { shit = 14, sp = 1, scrit = 8, haste = 7, spen = 1.0, int = 0.2, sta = 0.1, rdps = 0.5 } },
            -- Treffer > Zaubermacht > Tempo > Krit > Int
            { id = "DESTRO", name = "Zerstörung", tree = 3, caster = true, src = "destruction-warlock-ranged-dps",
              gear = CASTER_GEAR,
              w = { shit = 14, sp = 1, haste = 8, scrit = 7, spen = 1.0, int = 0.2, sta = 0.1, rdps = 0.5 } },
        },
    },
    DRUID = {
        name = "Druide", color = "ffff7d0a",
        armor = { { 1, LEATHER } }, relic = IDOL,
        weapons = { MACE1, MACE2, STAFF, FIST, DAGGER },
        specs = {
            -- Treffer (17 %) > Krit > Zaubermacht > Int
            { id = "BALANCE", name = "Gleichgewicht", tree = 1, caster = true, src = "balance-druid-ranged-dps",
              gear = { two = { STAFF }, one = { MACE1, DAGGER }, oh = "hold" },
              w = { shit = 14, scrit = 11, sp = 1, spen = 1.0, int = 0.6, mp5 = 0.4 } },
            -- Waffen-DPS > Expertise > Treffer > Bew./Stärke (Krit/AP etwa gleich); in Gestalt zählen nur
            -- Grund-DPS und Werte der Waffe, darum Zweihand (Stab/Streitkolben) mit Werten
            { id = "CAT", name = "Wilder Kampf (Katze)", tree = 2, src = "feral-druid-melee-dps-and-tank",
              gear = { two = { STAFF, MACE2 } }, caps = { hit = 8 },
              w = { dps = 4, exp = 13, hit = 12, agi = 1, str = 0.85, crit = 14, ap = 0.5 } },
            -- Rüstung > Verteidigung > Ausdauer > Bew. > Ausweichen
            { id = "BEAR", name = "Wilder Kampf (Bär)", tree = 2, tank = true, src = "feral-druid-melee-dps-and-tank",
              gear = { two = { STAFF, MACE2 } }, caps = { def = 440 },
              w = { armor = 0.14, def = 1.6, sta = 1.3, agi = 1, dodge = 12, hit = 6, exp = 5, str = 0.5, ap = 0.3, dps = 1 } },
            -- Heilung > Int > Willenskraft > MP5 > Krit
            { id = "RESTO", name = "Wiederherstellung", tree = 3, caster = true, src = "restoration-druid-healer",
              gear = { two = { STAFF }, one = { MACE1, DAGGER }, oh = "hold" },
              w = { heal = 1, sp = 1, int = 0.85, spi = 0.9, mp5 = 0.7, scrit = 5 } },
        },
    },
}

ns.CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

-- Ausrüstungsplatz -> Inventar-Slots
ns.EQUIP_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
ns.RANGED_LOCS = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }

-- Item-Stat-Schlüssel (von C_Item.GetItemStats) -> interne Stat-IDs.
-- Reihenfolge ist wichtig: spezifische Muster vor allgemeinen.
-- Wertung pro 1 % auf Stufe 60 (wenn ein Client Prozent-Boni als Wertung meldet)
-- Expertise ingame geprüft: "Verringert die Chance ... ausweichen oder parieren, um 1.0%" = 10.
ns.RATING_PER_PCT = { hit = 10, crit = 14, shit = 8, scrit = 14, dodge = 12, parry = 20, block = 5, haste = 10,
                      exp = 10 }

-- Waffenfertigkeit je Waffenart ("Anlegen: Schwerter +1." = ITEM_MOD_SWORDS_SHORT 1).
-- Wird als "ws:<Unterklasse>" geführt und zählt nur für Waffenarten, die der Build nutzt;
-- bei mehreren Arten auf einem Item zählt nur die beste (man führt nur eine davon).
-- Zweihand vor Einhand, weil "TWO_HANDED_SWORDS" auch "SWORDS" enthält.
ns.WSKILL_KEYS = {
    { "TWO_HANDED_SWORDS", SWORD2 }, { "TWO_HANDED_AXES", AXE2 }, { "TWO_HANDED_MACES", MACE2 },
    { "SWORDS", SWORD1 }, { "AXES", AXE1 }, { "MACES", MACE1 }, { "DAGGERS", DAGGER },
    { "FIST_WEAPONS", FIST }, { "UNARMED", FIST }, { "POLEARMS", POLE }, { "STAVES", STAFF },
    { "CROSSBOWS", XBOW }, { "BOWS", BOW }, { "GUNS", GUN },
}
function ns.WeaponSkillOf(key)
    if type(key) ~= "string" or not string.find(key, "^ITEM_MOD_") then return nil end
    for _, p in ipairs(ns.WSKILL_KEYS) do
        if string.find(key, "ITEM_MOD_" .. p[1], 1, true) then return "ws:" .. p[2] end
    end
    return nil
end
-- Gewichte "ws:<Unterklasse>" aus wskill für die Waffenarten des Builds (ohne Build: alle)
function ns.ExpandWeaponSkill(w, spec)
    local v = w.wskill
    if not v or v == 0 then return w end
    local gear = spec and spec.gear
    local function has(list, x)
        for _, y in ipairs(list or {}) do if y == x then return true end end
        return false
    end
    for _, p in ipairs(ns.WSKILL_KEYS) do
        local sub = p[2]
        if not gear or has(gear.one, sub) or has(gear.two, sub) or has(gear.ranged, sub) then
            w["ws:" .. sub] = v
        end
    end
    return w
end

ns.STAT_PATTERNS = {
    { "SPELL_HEALING", "heal" }, { "HEALING_DONE", "heal" },
    { "HIT_SPELL", "shit" }, { "SPELL_HIT", "shit" },
    { "CRIT_SPELL", "scrit" }, { "SPELL_CRIT", "scrit" },
    { "SPELL_PENETRATION", "spen" },
    { "SPELL_DAMAGE", "sd" }, { "SPELL_POWER", "sp" }, -- DAMAGE_DONE: nur Schaden (Heil-Items melden ihn getrennt)
    { "RANGED_ATTACK_POWER", "rap" }, { "ATTACK_POWER", "ap" },
    { "MANA_REGENERATION", "mp5" }, { "POWER_REGEN0", "mp5" },
    { "DEFENSE", "def" }, { "DODGE", "dodge" }, { "PARRY", "parry" },
    { "BLOCK_VALUE", "bv" }, { "BLOCK", "block" },
    { "EXPERTISE", "exp" }, { "HASTE", "haste" }, { "HIT", "hit" }, { "CRIT", "crit" },
    { "DAMAGE_PER_SECOND", "dps" }, { "WEAPON_SKILL", "wskill" },
    { "STRENGTH", "str" }, { "AGILITY", "agi" }, { "STAMINA", "sta" },
    { "INTELLECT", "int" }, { "SPIRIT", "spi" }, { "RESISTANCE0", "armor" },
}

---------------------------------------------------------------------------
-- Waffen laut Build
---------------------------------------------------------------------------
local WEAPON_CLASS, ARMOR_CLASS = 2, 4
local function inList(list, v)
    if not list then return false end
    for _, x in ipairs(list) do if x == v then return true end end
    return false
end
local function ohHas(gear, kind)
    return gear ~= nil and gear.oh ~= nil
        and string.find("," .. gear.oh .. ",", "," .. kind .. ",", 1, true) ~= nil
end

-- Build-Waffen einer Spec (nil = keine Angaben)
function ns.Gear(spec) return spec and spec.gear end
-- Hat der Build diese Nebenhand-Art? ("dual", "shield", "hold")
function ns.GearOffhand(spec, kind) return ohHas(spec and spec.gear, kind) end
-- Erlaubt der Build Zweihandwaffen?
function ns.GearTwoHand(spec) local g = spec and spec.gear; return g == nil or g.two ~= nil end

-- true/false: passt das Item in den Build der Spec? nil: Build sagt dazu nichts
-- (Rüstung, Schmuck, Relikte); dann gelten nur die Klassenregeln.
function ns.SpecAllows(spec, equipLoc, classID, subclassID)
    local gear = spec and spec.gear
    if not gear then return nil end
    if classID == WEAPON_CLASS then
        if ns.RANGED_LOCS[equipLoc] then return inList(gear.ranged, subclassID) end
        if equipLoc == "INVTYPE_2HWEAPON" then return inList(gear.two, subclassID) end
        if equipLoc == "INVTYPE_WEAPONOFFHAND" then return ohHas(gear, "dual") and inList(gear.one, subclassID) end
        if equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONMAINHAND" then
            return inList(gear.one, subclassID)
        end
        return nil
    elseif classID == ARMOR_CLASS then
        if equipLoc == "INVTYPE_SHIELD" or subclassID == SHIELD then return ohHas(gear, "shield") end
        if equipLoc == "INVTYPE_HOLDABLE" then return ohHas(gear, "hold") end
    end
    return nil
end

-- Kurzbeschreibung der Waffen eines Builds (für Tooltip und Einstellungen)
function ns.GearText(spec)
    local gear = spec and spec.gear
    if not gear then return nil end
    local parts = {}
    if gear.one then
        if ohHas(gear, "dual") then
            parts[#parts + 1] = "zwei Einhandwaffen"
        else
            local oh = {}
            if ohHas(gear, "shield") then oh[#oh + 1] = "Schild" end
            if ohHas(gear, "hold") then oh[#oh + 1] = "Nebenhand" end
            parts[#parts + 1] = "Einhand" .. (#oh > 0 and (" + " .. table.concat(oh, "/")) or "")
        end
    end
    if gear.two then
        local staffOnly = #gear.two == 1 and gear.two[1] == STAFF
        parts[#parts + 1] = staffOnly and "Stab" or "Zweihand"
    end
    return table.concat(parts, " oder ")
end

---------------------------------------------------------------------------
-- Stufen/Obergrenzen: ein Stat zählt bis zu einer Grenze voll, danach anders
---------------------------------------------------------------------------
-- Liste je Stat: { {bis, Gewichts-Schlüssel}, ... }; nach der letzten Stufe zählt nur noch
-- ein Zehntel des ersten Gewichts. Einfache caps = { hit = 8 } werden zu einer Stufe.
-- Zauber-Treffer-Cap gegen Schlachtzugbosse laut Charakterfenster (ingame): 17 %. Allgemeiner
-- Treffer zählt auf Forever auch für Zauber, deshalb gilt der Cap für beide Schlüssel.
ns.SPELL_HIT_CAP = 17
function ns.Tiers(spec)
    if not spec then return nil end
    if spec.tiers then return spec.tiers end
    if not spec.caps and spec.caster and spec.w and (spec.w.shit or 0) > 0 then
        spec.caps = { hit = ns.SPELL_HIT_CAP, shit = ns.SPELL_HIT_CAP }
    end
    if not spec.caps then return nil end
    local t = {}
    for k, cap in pairs(spec.caps) do t[k] = { { cap, k } } end
    spec.tiers = t
    return t
end

-- Gegen welche Gegner wird gekämpft? Die Caps oben gelten gegen Bosse (+3 Stufen). Beim Leveln
-- kämpft man meist gegen tiefere oder gleichstufige Gegner: dort reicht viel weniger Treffer.
-- Werte laut Wowhead (Forever, Charakterfenster): Nahkampf 5 / 5,5 / 6 / 8 %, Zauber 4 / 6 / 11 / 17 %
-- gegen gleiche Stufe bis +3. Tiefere Gegner: Nahkampf 5 % - 0,04 % je fehlendem Waffenfertigkeitspunkt
-- (5 je Stufe), Zauber 1 % weniger je Stufe bis zum Mindest-Fehlschlag von 1 %. Ausweichen/Parieren
-- normaler Gegner wie der Nahkampf-Fehlschlag, Bosse 6,5 / 14 %. Verteidigung gegen Krits:
-- Waffenfertigkeit des Gegners (5 je Stufe) + 125. diff = Stufe des Gegners minus eigene Stufe (-3 bis +3).
local CAP_MELEE = { [-3] = 4.4, [-2] = 4.6, [-1] = 4.8, [0] = 5, [1] = 5.5, [2] = 6, [3] = 8 }
local CAP_SPELL = { [-3] = 1, [-2] = 2, [-1] = 3, [0] = 4, [1] = 6, [2] = 11, [3] = 17 }
local CAP_DODGE = { [-3] = 4.4, [-2] = 4.6, [-1] = 4.8, [0] = 5, [1] = 5.5, [2] = 6, [3] = 6.5 }
local CAP_PARRY = { [-3] = 4.4, [-2] = 4.6, [-1] = 4.8, [0] = 5, [1] = 5.5, [2] = 6, [3] = 14 }

function ns.TargetCaps(diff, level)
    diff = CAP_MELEE[diff] and diff or 3
    level = level or 60
    return { hit = CAP_MELEE[diff], shit = CAP_SPELL[diff], exp = CAP_DODGE[diff], exp2 = CAP_PARRY[diff],
             def = 5 * (level + diff) + 125 }
end

-- Ziele aus einer Verteilung der Kämpfe ({ [diff] = Gewicht }): gewichteter Mittelwert, damit z. B.
-- "meist grün, ab und zu gelb" zwischen beiden Zielen liegt
function ns.FightCaps(dist, level)
    local out, total = { hit = 0, shit = 0, exp = 0, exp2 = 0, def = 0 }, 0
    for d, wgt in pairs(dist or {}) do
        if type(wgt) == "number" and wgt > 0 then
            local c = ns.TargetCaps(tonumber(d), level)
            for k in pairs(out) do out[k] = out[k] + c[k] * wgt end
            total = total + wgt
        end
    end
    if total <= 0 then return nil end
    for k, v in pairs(out) do out[k] = v / total end
    out.def = math.floor(out.def + 0.5)
    return out
end

-- Stufen eines Specs auf die Caps einer Gegnerart umrechnen (die Grundwerte gelten gegen Bosse auf 60)
local tierCache = setmetatable({}, { __mode = "k" })
function ns.TiersFor(spec, caps)
    local base = ns.Tiers(spec)
    if not base or not caps then return base end
    local function r1(x) return math.floor(x * 10 + 0.5) / 10 end
    caps = { hit = r1(caps.hit), shit = r1(caps.shit), exp = r1(caps.exp), exp2 = r1(caps.exp2),
             def = math.floor(caps.def + 0.5) }
    local key = string.format("%.1f/%.1f/%.1f/%.1f/%d", caps.hit, caps.shit, caps.exp, caps.exp2, caps.def)
    local byKey = tierCache[spec] or {}
    tierCache[spec] = byKey
    if byKey[key] then return byKey[key] end
    local map = { [8] = caps.hit, [ns.SPELL_HIT_CAP] = caps.shit, [6.5] = caps.exp, [14] = caps.exp2, [440] = caps.def }
    local out = {}
    for stat, list in pairs(base) do
        local t, prev = {}, -math.huge
        for i, tier in ipairs(list) do
            local hi = map[tier[1]] or tier[1]
            if hi < prev then hi = prev end -- aufsteigend halten (z. B. Zauber-Cap unter Nahkampf-Cap)
            t[i] = { hi, tier[2] }
            prev = hi
        end
        out[stat] = t
    end
    byKey[key] = out
    return out
end

-- Wert von "amount" Punkten eines Stats, wenn man schon "from" hat
function ns.TierValue(list, w, from, amount)
    if amount <= 0 then return 0 end
    local to, lo, total = from + amount, -math.huge, 0
    for _, tier in ipairs(list) do
        local hi, wk = tier[1], w[tier[2]] or 0
        local a, b = math.max(lo, from), math.min(hi, to)
        if b > a then total = total + (b - a) * wk end
        lo = hi
    end
    if to > lo then total = total + (to - math.max(lo, from)) * 0.1 * (w[list[1][2]] or 0) end
    return total
end

---------------------------------------------------------------------------
-- Zufallswerte ("... des Tigers") aus dem Tooltip lesen
---------------------------------------------------------------------------
-- Bei Items mit Zufalls-Suffix liefert GetItemStats ohne vollständigen Link (der aus dem
-- Browse-Ergebnis fehlt) nur die Grundwerte, also z. B. nur die Waffen-DPS. Der Tooltip zum
-- ItemKey zeigt dagegen die echten Werte. Die Zeilen werden mit den Formaten des Spiels
-- (ITEM_MOD_*, in der Sprache des Clients) zurück in Stat-Schlüssel übersetzt.
local tipPatterns
local function BuildTipPatterns()
    tipPatterns = {}
    for name, fmt in pairs(_G) do
        if type(name) == "string" and type(fmt) == "string" and string.sub(name, 1, 9) == "ITEM_MOD_"
            and not string.find(name, "_SHORT$") and string.find(fmt, "%%") then
            local letters = string.gsub(fmt, "%%%d?%$?[cdsf]", "")
            if string.len(string.gsub(letters, "[%p%s]", "")) >= 3 then
                -- Platzhalter erst markieren, dann Sonderzeichen schützen, dann ersetzen
                local pat = string.gsub(fmt, "%%%d?%$?c", "\1")
                pat = string.gsub(pat, "%%%d?%$?%.?%d?f", "\3")
                pat = string.gsub(pat, "%%%d?%$?[ds]", "\2")
                pat = string.gsub(pat, "([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
                pat = string.gsub(pat, "\1", "([%%+%%-])")
                pat = string.gsub(pat, "\2", "(%%d+)")
                pat = string.gsub(pat, "\3", "([%%d%%.,]+)")
                tipPatterns[#tipPatterns + 1] = { "^" .. pat .. "$", name .. "_SHORT" }
            end
        end
    end
end

-- Zeilen eines versteckten Tooltips; set(tip) füllt ihn (SetItemKey oder SetHyperlink)
local function ScanTip(set)
    local lines = {}
    if not CreateFrame then return lines end
    ns.scanTip = ns.scanTip or CreateFrame("GameTooltip", nil, nil, "GameTooltipTemplate")
    local tip = ns.scanTip
    pcall(tip.SetOwner, tip, WorldFrame, "ANCHOR_NONE")
    pcall(tip.ClearLines, tip)
    if not pcall(set, tip) then return lines end
    for _, region in ipairs({ tip:GetRegions() }) do
        if region and region.GetObjectType and region:GetObjectType() == "FontString" then
            local t = region:GetText()
            if t and t ~= "" then lines[#lines + 1] = t end
        end
    end
    pcall(tip.Hide, tip)
    return lines
end

local function TipLines(itemID, ilvl, suffix, link)
    if link then
        local TI = C_TooltipInfo
        if TI and TI.GetHyperlink then
            local ok, data = pcall(TI.GetHyperlink, link)
            if ok and type(data) == "table" and type(data.lines) == "table" and #data.lines > 0 then
                local lines = {}
                for _, l in ipairs(data.lines) do
                    if type(l) == "table" and l.leftText then lines[#lines + 1] = l.leftText end
                end
                return lines
            end
        end
        return ScanTip(function(tip) tip:SetHyperlink(link) end)
    end
    local lines = {}
    local TI = C_TooltipInfo
    if TI and TI.GetItemKey then
        local ok, data = pcall(TI.GetItemKey, itemID, ilvl or 0, suffix or 0)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            for _, l in ipairs(data.lines) do
                if type(l) == "table" and l.leftText then lines[#lines + 1] = l.leftText end
            end
            if #lines > 0 then return lines end
        end
    end
    return ScanTip(function(tip) tip:SetItemKey(itemID, ilvl or 0, suffix or 0) end)
end

---------------------------------------------------------------------------
-- Waffentempo: je nach Spec und Hand ist langsam oder schnell besser
---------------------------------------------------------------------------
-- "langsam" (spec.swing.one/two/ranged = Fähigkeiten pro Sekunde mit Waffenschaden):
--   Tödlicher Stoß, Zerschmettern, Finsterer Stoß usw. richten einen Waffenschlag plus Bonus an.
--   Pro Schlag zählt Waffenschaden + AP/14 * Tempo. Gegenüber einer Waffe mit Bezugstempo bringt
--   Tempo s pro Fähigkeit zusätzlich (s - Bezug) * (DPS + AP/14).
-- "schnell" (spec.swing.fastOne/fastOh = Schaden bzw. Bedrohung pro Treffer, in Schadenspunkten):
--   Gifte, Heldenhafter Stoß auf jedem Schlag, Siegel usw. lösen pro Treffer aus. Mehr Treffer pro
--   Sekunde bringen: Wert pro Treffer * (1/s - 1/2,4).
-- Hände: "one" = Haupthand (auch Einhand), "oh" = Nebenhand, "two" = Zweihand, "ranged" = Fernkampf.
-- Richtwerte, keine Simulation.
ns.SPEED_REF = { one = 2.4, dagger = 1.7, two = 3.3, ranged = 2.8 } -- wie die Normalisierung ab TBC
ns.swingAP = { melee = 1000, ranged = 1000 } -- wird mit den echten Werten des Charakters überschrieben

local function speedHand(equipLoc)
    if equipLoc == "INVTYPE_2HWEAPON" then return "two" end
    if equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONMAINHAND" then return "one" end
    if equipLoc == "INVTYPE_WEAPONOFFHAND" then return "oh" end
    if ns.RANGED_LOCS[equipLoc] then return "ranged" end
    return nil
end

-- Tempo aus dem Tooltip ("Tempo 1.80", steht rechts neben dem Waffentyp)
function ns.WeaponSpeed(link)
    if not link then return nil end
    local lines = {}
    local TI = C_TooltipInfo
    if TI and TI.GetHyperlink then
        local ok, data = pcall(TI.GetHyperlink, link)
        if ok and type(data) == "table" and type(data.lines) == "table" then
            for _, l in ipairs(data.lines) do
                if type(l) == "table" then
                    if l.leftText then lines[#lines + 1] = l.leftText end
                    if l.rightText then lines[#lines + 1] = l.rightText end
                end
            end
        end
    end
    if #lines == 0 then lines = ScanTip(function(tip) tip:SetHyperlink(link) end) end
    local words = { "Tempo", "Speed" }
    if type(SPEED) == "string" and SPEED ~= "" then table.insert(words, 1, SPEED) end
    for _, t in ipairs(lines) do
        if type(t) == "string" then
            t = string.gsub(string.gsub(t, "|c%x%x%x%x%x%x%x%x", ""), "|r", "")
            for _, wd in ipairs(words) do
                local v = string.match(t, "^%s*" .. wd .. "%s+([%d%.,]+)%s*$")
                v = v and tonumber((string.gsub(v, ",", ".")))
                if v and v >= 1 and v <= 5 then return v end
            end
        end
    end
    return nil
end

-- Effekt, der nicht in den Werten steckt (Proc oder Benutzen), aus dem Tooltip; nil = keiner.
-- Zählt: "Benutzen: ...", "Chance bei Treffer: ..." und "Anlegen: Chance, ..." (Proc).
-- Nicht: "Anlegen: Verringert die Chance, ..." oder "Erhöht Eure Chance ..." (das sind Werte).
local effectCache = {}
function ns.ItemEffect(link)
    if not link then return nil end
    local c = effectCache[link]
    if c ~= nil then return c or nil end
    local lines, got = {}, false
    local TI = C_TooltipInfo
    if TI and TI.GetHyperlink then
        local ok, data = pcall(TI.GetHyperlink, link)
        if ok and type(data) == "table" and type(data.lines) == "table" and #data.lines > 0 then
            got = true
            for _, l in ipairs(data.lines) do
                if type(l) == "table" and l.leftText then lines[#lines + 1] = l.leftText end
            end
        end
    end
    if not got then
        lines = ScanTip(function(tip) tip:SetHyperlink(link) end)
        got = #lines > 0
    end
    local function word(g, fallback) return (type(g) == "string" and g ~= "") and g or fallback end
    local use = word(ITEM_SPELL_TRIGGER_ONUSE, "Benutzen:")
    local proc = word(ITEM_SPELL_TRIGGER_ONPROC, "Trefferchance:")
    local proc2 = "Chance bei Treffer:" -- ältere Schreibweise
    local equip = word(ITEM_SPELL_TRIGGER_ONEQUIP, "Anlegen:")
    local found
    for _, t in ipairs(lines) do
        if type(t) == "string" then
            t = string.gsub(string.gsub(t, "|c%x%x%x%x%x%x%x%x", ""), "|r", "")
            local function starts(p) return string.sub(t, 1, string.len(p)) == p end
            if starts(use) or starts(proc) or starts(proc2) then found = t; break end
            if starts(equip) then
                local rest = string.gsub(string.sub(t, string.len(equip) + 1), "^%s+", "")
                if string.find(rest, "^Chance") then found = t; break end
            end
        end
    end
    -- leerer Tooltip (Itemdaten fehlen): nicht merken, später nochmal versuchen
    if got then effectCache[link] = found or false end
    return found
end

-- Schadens-Procs grob bewerten: Durchschnittsschaden * 1,5 Auslösungen pro Minute = Schaden pro
-- Sekunde. Der Wert stammt aus Spielerberichten zu Galganns Feuerhammer auf Forever (1-2 % Chance,
-- etwa 1 % des Gesamtschadens). Benutzen-Effekte und Procs ohne Schadenszahl bleiben unbewertet.
ns.PROC_PPM = 1.5
function ns.EffectProcDps(text)
    if type(text) ~= "string" then return nil end
    local use = (type(ITEM_SPELL_TRIGGER_ONUSE) == "string" and ITEM_SPELL_TRIGGER_ONUSE ~= "") and ITEM_SPELL_TRIGGER_ONUSE
        or "Benutzen:"
    if string.sub(text, 1, string.len(use)) == use then return nil end
    local lower = string.lower(text)
    if not (string.find(lower, "schaden", 1, true) or string.find(lower, "damage", 1, true)) then return nil end
    local a, b = string.match(text, "(%d+) bis (%d+)")
    if not a then a, b = string.match(text, "(%d+) to (%d+)") end
    local avg
    if a then
        avg = (tonumber(a) + tonumber(b)) / 2
    else
        -- "75 Schaden", "75 Feuerschaden", "75 Punkt(e) Schaden" (Text dazwischen ohne Ziffern)
        local n = string.match(text, "(%d+)[^%d]-[Ss]chaden") or string.match(text, "(%d+)[^%d]-damage")
        avg = tonumber(n)
    end
    if not avg or avg <= 0 then return nil end
    return avg * ns.PROC_PPM / 60
end

-- Ergänzt stats um procdps (geschätzter Schaden pro Sekunde eines Schadens-Procs)
function ns.AddProc(stats, link)
    if not stats or not link then return stats end
    local v = ns.EffectProcDps(ns.ItemEffect(link))
    if v then stats.procdps = v end
    return stats
end

-- Gewicht für Proc-Schaden: wie Waffen-DPS, bei Zauberwirkern über Zaubermacht
-- (Dauerzaubern: 1 Zaubermacht bringt grob 0,33 Schaden pro Sekunde, also 1 DPS = 3 Zaubermacht).
function ns.ProcWeight(w)
    return math.max(w.dps or 0, w.rdps or 0, 3 * (w.sp or 0))
end

-- Ergänzt stats um speed und speedRef (nur Waffen mit DPS, deren Tempo zählen kann)
function ns.AddWeaponSpeed(stats, link)
    if not stats or not stats.dps or not link or not C_Item or not C_Item.GetItemInfoInstant then return stats end
    local ok, _, _, _, equipLoc, _, _, subclassID = pcall(C_Item.GetItemInfoInstant, link)
    local hand = ok and speedHand(equipLoc)
    if not hand then return stats end
    local speed = ns.WeaponSpeed(link)
    if not speed then return stats end
    stats.speed = speed
    if hand == "oh" then hand = "one" end
    stats.speedRef = (hand == "one" and subclassID == DAGGER) and ns.SPEED_REF.dagger or ns.SPEED_REF[hand]
    return stats
end

-- Zuschlag (oder Abzug) für das Tempo. hand: "oh" für die Nebenhand, sonst aus equipLoc.
-- w.swing_<hand> = Rate * DPS-Gewicht (langsam besser), w.fast_<hand> = Wert pro Treffer * DPS-Gewicht.
function ns.SwingBonus(stats, w, equipLoc, hand)
    if not stats or not stats.speed or not stats.speedRef or not stats.dps then return 0 end
    hand = hand or speedHand(equipLoc)
    if not hand then return 0 end
    local bonus = 0
    local slow = w["swing_" .. hand]
    if slow and slow ~= 0 then
        local ap = hand == "ranged" and ns.swingAP.ranged or ns.swingAP.melee
        bonus = bonus + slow * (stats.speed - stats.speedRef) * (stats.dps + (ap or 0) / 14)
    end
    local fast = w["fast_" .. hand]
    if fast and fast ~= 0 then
        bonus = bonus + fast * (1 / stats.speed - 1 / ns.SPEED_REF.one)
    end
    return bonus
end

-- Hat das Tempo bei diesen Gewichten für Einhandwaffen überhaupt Einfluss?
function ns.HandSpeedMatters(w)
    return (w.swing_one or 0) ~= 0 or (w.fast_one or 0) ~= 0 or (w.fast_oh or 0) ~= 0
end

-- Letzter Schritt beim Bauen der Gewichte: Waffenfertigkeit je Waffenart, Tempo je Hand
function ns.FinishWeights(w, spec)
    ns.ExpandWeaponSkill(w, spec)
    -- Zauberschaden (Schadensanteil von Heil-Items, reine Schadens-Items): wie Zaubermacht, außer bei
    -- Heilern; der Client meldet ihn bei Heil-Items getrennt von der Heilung (ingame geprüft)
    if w.sd == nil then w.sd = ((w.heal or 0) > 0) and 0 or (w.sp or 0) end
    local sw = spec and spec.swing
    if sw then
        if sw.one then w.swing_one = sw.one * (w.dps or 0) end
        if sw.two then w.swing_two = sw.two * (w.dps or 0) end
        if sw.ranged then w.swing_ranged = sw.ranged * (w.rdps or 0) end
        if sw.fastOne then w.fast_one = sw.fastOne * (w.dps or 0) end
        if sw.fastOh then w.fast_oh = sw.fastOh * (w.dps or 0) end
    end
    return w
end

-- Rohwerte wie bei GetItemStats ({ ITEM_MOD_STRENGTH_SHORT = 8, ... }) oder nil
-- link: stattdessen den Tooltip eines Item-Links lesen
function ns.TooltipItemKeyStats(itemID, ilvl, suffix, link)
    if not tipPatterns then BuildTipPatterns() end
    if #tipPatterns == 0 then return nil end
    local raw, n = {}, 0
    for _, line in ipairs(TipLines(itemID, ilvl, suffix, link)) do
        line = string.gsub(line, "|c%x%x%x%x%x%x%x%x", "")
        line = string.gsub(line, "|r", "")
        for _, p in ipairs(tipPatterns) do
            local a, b = string.match(line, p[1])
            if a then
                local sign, num = 1, a
                if a == "+" or a == "-" then sign, num = (a == "-") and -1 or 1, b end
                num = tonumber((string.gsub(num or "", ",", ".")))
                if num then
                    raw[p[2]] = (raw[p[2]] or 0) + sign * num
                    n = n + 1
                end
                break
            end
        end
    end
    if n == 0 then return nil end
    return raw
end

---------------------------------------------------------------------------
-- Notlösung: Zufallswerte aus dem Namen schätzen ("... des Tigers" = Stärke + Beweglichkeit)
---------------------------------------------------------------------------
-- Nur wenn das Spiel die echten Werte nicht herausgibt. Die Höhe folgt grob dem Wertebudget
-- eines Items (Stufe, Qualität, Platz); die Art der Werte ist sicher, die Höhe geschätzt.
ns.SUFFIX_STATS = {
    ["des bären"] = { "STRENGTH", "STAMINA" }, ["des tigers"] = { "STRENGTH", "AGILITY" },
    ["des affen"] = { "AGILITY", "STAMINA" }, ["des gorillas"] = { "STRENGTH", "INTELLECT" },
    ["des ebers"] = { "STRENGTH", "SPIRIT" }, ["des falken"] = { "AGILITY", "INTELLECT" },
    ["des wolfes"] = { "AGILITY", "SPIRIT" }, ["des adlers"] = { "STAMINA", "INTELLECT" },
    ["des wals"] = { "STAMINA", "SPIRIT" }, ["der eule"] = { "INTELLECT", "SPIRIT" },
    ["der macht"] = { "STRENGTH" }, ["der stärke"] = { "STRENGTH" }, ["der beweglichkeit"] = { "AGILITY" },
    ["der ausdauer"] = { "STAMINA" }, ["der intelligenz"] = { "INTELLECT" }, ["der willenskraft"] = { "SPIRIT" },
    ["der verteidigung"] = { "DEFENSE_SKILL_RATING" }, ["der heilung"] = { "SPELL_HEALING_DONE" },
    ["der zauberei"] = { "SPELL_POWER" }, ["der magie"] = { "SPELL_POWER" },
    ["des zauberers"] = { "STAMINA", "INTELLECT", "SPELL_POWER" },
    ["des propheten"] = { "INTELLECT", "SPIRIT", "SPELL_HEALING_DONE" },
    ["des hierophanten"] = { "STAMINA", "SPIRIT", "SPELL_HEALING_DONE" },
    ["des banditen"] = { "AGILITY", "STAMINA", "ATTACK_POWER" },
    ["der kraft"] = { "ATTACK_POWER" },
}
local SLOT_MOD = {
    INVTYPE_HEAD = 1, INVTYPE_CHEST = 1, INVTYPE_ROBE = 1, INVTYPE_LEGS = 1, INVTYPE_2HWEAPON = 1,
    INVTYPE_SHOULDER = 0.77, INVTYPE_HAND = 0.77, INVTYPE_WAIST = 0.77, INVTYPE_FEET = 0.77,
    INVTYPE_WRIST = 0.56, INVTYPE_NECK = 0.56, INVTYPE_CLOAK = 0.56, INVTYPE_FINGER = 0.56,
    INVTYPE_SHIELD = 0.56, INVTYPE_HOLDABLE = 0.56, INVTYPE_TRINKET = 0.7,
    INVTYPE_WEAPON = 0.42, INVTYPE_WEAPONMAINHAND = 0.42, INVTYPE_WEAPONOFFHAND = 0.42,
    INVTYPE_RANGED = 0.32, INVTYPE_RANGEDRIGHT = 0.32, INVTYPE_THROWN = 0.32,
}
local STAT_COST = { SPELL_POWER = 0.86, SPELL_HEALING_DONE = 0.45, ATTACK_POWER = 0.5, DEFENSE_SKILL_RATING = 1 }

function ns.SuffixEstimate(name, ilvl, quality, equipLoc)
    if not name or not ilvl or ilvl <= 0 then return nil end
    local lname = string.lower(name)
    local stats
    for suffix, list in pairs(ns.SUFFIX_STATS) do
        local tail = " " .. suffix
        if string.sub(lname, -string.len(tail)) == tail then stats = list; break end
    end
    if not stats then return nil end
    local budget
    if quality == 4 then budget = (ilvl - 1.3) / 1.3
    elseif quality == 3 then budget = (ilvl - 1.84) / 1.6
    else budget = (ilvl - 4) / 2 end
    budget = math.max(1, budget * (SLOT_MOD[equipLoc] or 0.6))
    -- Budget auf n Werte gleich verteilt (Wertebudget-Formel mit Exponent 1,5)
    local each = budget / ((#stats) ^ (1 / 1.5))
    local raw = {}
    for _, key in ipairs(stats) do
        raw["ITEM_MOD_" .. key .. "_SHORT"] = math.floor(each / (STAT_COST[key] or 1) + 0.5)
    end
    return raw
end

---------------------------------------------------------------------------
-- Verzauberung eines getragenen Items (geht beim Austauschen verloren)
---------------------------------------------------------------------------
local enchantNames
local function BuildEnchantNames()
    enchantNames = {}
    for name, label in pairs(_G) do
        if type(name) == "string" and type(label) == "string" and string.sub(name, 1, 9) == "ITEM_MOD_"
            and string.find(name, "_SHORT$") and not string.find(label, "%%") and string.len(label) >= 3 then
            enchantNames[#enchantNames + 1] = { label, name }
        end
    end
    if type(RESISTANCE0_NAME) == "string" then enchantNames[#enchantNames + 1] = { RESISTANCE0_NAME, "RESISTANCE0_NAME" } end
    -- längere Namen zuerst ("Zauberkritische Trefferwertung" vor "Kritische Trefferwertung")
    table.sort(enchantNames, function(a, b) return string.len(a[1]) > string.len(b[1]) end)
end

-- Rohwerte der Verzauberung ({ ITEM_MOD_STAMINA_SHORT = 4, RESISTANCE0_NAME = 32 }) und ihr Text
function ns.EnchantRaw(link)
    if type(link) ~= "string" then return nil end
    local ench = tonumber(string.match(link, "item:%d+:(%d+)"))
    if not ench or ench == 0 then return nil end
    local prefix = type(ENCHANTED_TOOLTIP_LINE) == "string" and string.match(ENCHANTED_TOOLTIP_LINE, "^(.-)%%s") or nil
    if not prefix or prefix == "" then return nil end
    if not enchantNames then BuildEnchantNames() end
    for _, line in ipairs(TipLines(nil, nil, nil, link)) do
        line = string.gsub(string.gsub(line, "|c%x%x%x%x%x%x%x%x", ""), "|r", "")
        if string.sub(line, 1, string.len(prefix)) == prefix then
            local text = string.sub(line, string.len(prefix) + 1)
            local rest, raw, n = " " .. text .. " ", {}, 0
            for _, e in ipairs(enchantNames) do
                local esc = string.gsub(e[1], "([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
                for _, pat in ipairs({ "%+(%d+)%s+" .. esc, esc .. "%s+%+(%d+)" }) do
                    local s, f, num = string.find(rest, pat)
                    if s then
                        raw[e[2]] = (raw[e[2]] or 0) + tonumber(num)
                        n = n + 1
                        rest = string.sub(rest, 1, s - 1) .. " " .. string.sub(rest, f + 1)
                    end
                end
            end
            if n > 0 then return raw, text end
            return nil, text
        end
    end
    return nil
end
