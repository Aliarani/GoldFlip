# GoldFlip – Übergabe für Claude Code

Antworte immer auf **Deutsch**. Texte im Addon sind ebenfalls deutsch (der Client ist deDE).

## Worum es geht

GoldFlip ist ein Auktionshaus-Addon für **WoW: Forever**, einen Classic+-Server mit Stufe 60
als Obergrenze und deutschem Client. Das Addon wurde bis Version **1.29.0** in einem Chat
entwickelt. Diese Datei fasst zusammen, was du zum Weiterarbeiten wissen musst.

Wer es nutzt:
- Hauptnutzerin spielt eine **Schutz-Paladin** (Stufe 54–55).
- Ein Freund spielt **Furor-Krieger**.
- Weitere Freunde bekommen das Addon über WowUp (siehe Verteilung).

Was das Addon kann:
- **Snipes:** Angebote weit unter dem Median, gegengeprüft mit Auctionator, falls installiert.
- **Vendor-Flips:** AH-Preis unter dem Händlerpreis.
- **Upgrades:** günstige Ausrüstung, bewertet mit Stat-Gewichten pro Klasse und Spec, inklusive
  Top-Deals und Zufallswerten („… des Tigers“).
- **Handwerk:** lohnt sich das Herstellen, auch für ungelernte Rezepte.
- **Verkaufen:** Bestand aus dem Kassenbuch, Abverkaufs-Schätzung.
- **Log und Finanzen.**
- **Rhythmus:** Preis- und Mengenmuster nach Wochentag und Stunde.
- **Dauerscan und Komplett-Scan.**
- **Changelog-Knopf, Minimap-Knopf.**
- **Export** für die REST-API und die Lua-API `GoldFlipAPI.v1`.

## Repo-Struktur

```
.github/workflows/release.yml   Release-Workflow (Zip bauen + GitHub-Release)
GoldFlip/                       das Addon
  GoldFlip.toc                  Version, SavedVariables: GoldFlipDB, GoldFlipExport
  Theme.lua                     Farben, Schriften, UI-Bausteine
  Specs.lua                     Klassen/Specs, Stat-Gewichte, Waffen laut Build, Caps, Zufallswerte
  Ledger.lua                    Kassenbuch, Rhythmus (Season), Abverkauf (Velocity)
  Changelog.lua                 ns.CHANGELOG, neueste Version zuerst
  GoldFlip.lua                  Hauptdatei (~6900 Zeilen): Scan, Deals, UI, Einstellungen
  Coverage.lua                  Scan-Abdeckung (Raster, Marker) und Hinweise zum Rhythmus-Fortschritt
  Fights.lua                    Leveln/Endgame: Stufen der Gegner aus den Kämpfen (Market.FightProfile)
  Api.lua                       Export (GoldFlipExport) und Lua-Schnittstelle GoldFlipAPI.v1
  Guild.lua                     Scans mit der Gilde teilen (Addon-Nachrichten, Archiv, Fenster)
  Prices.lua                    Preisverlauf und üblicher Preis (Gewicht nach Zeitabstand, Market.Prices)
  Snipes.lua                    Verlässlichkeit der Snipes (unsicher: liegengebliebenes Angebot, teure Variante)
  GuildCodec.lua                Gildenscans kodieren (Format 1/2), komprimieren, Jobs in Häppchen (Market.GuildCodec)
  Tooltip.lua                   Preise im Item-Tooltip wie Auctionator (Market.Tooltip)
GoldFlip_Rhythmus/              Mini-Addon, nur damit GoldFlipRhythmDB in einer eigenen Datei landet
GoldFlip-API/                   Python-REST-Server (nur stdlib) + openapi.yaml (OpenAPI 3.1) + Vertragstest
dev/tests/                      Lua-Test-Harnesses mit WoW-Stubs, Render-Skripte
```

Ins Release-Zip kommen nur `GoldFlip/` und `GoldFlip_Rhythmus/`.

## Harte Regeln für den Lua-Code

- **WoW nutzt Lua 5.1.** Pro Funktion sind höchstens **200 lokale Variablen** und **60 Upvalues**
  erlaubt. `GoldFlip.lua` ist auf Dateiebene fast am Limit (178 dauerhafte Datei-Locals, Spitze 190).
  **Neue Funktionen kommen in eigene Dateien** (jede Datei hat ihr eigenes Limit), eingetragen in der
  TOC **nach** `GoldFlip.lua`. Muster siehe `Coverage.lua`, `Fights.lua`, `Api.lua`, `Guild.lua`:
  - `local Market = ns.Market`; interne Bausteine aus `GoldFlip.lua` stehen in `Market.core`
    (Print, Median, Money, GetInstant, GetInfo, DisplayName, PlayerLevel, ProfileOf, BuildWeights, Score,
    StatsOfLink, EquippedScore, UpgradeContext, Deposit, SellTime, deals, RefreshUI, QueueEvaluate,
    PAD, FRAME_W, MAX_LEVEL). Fehlt etwas, dort ergänzen.
  - `db` und `ui` kommen über `Market.Bind(function(d, u) db, ui = d, u end)`; `GoldFlip.lua` ruft
    `Market.ShareState()` nach `InitDB` und nach `CreateUI`.
  - Was `GoldFlip.lua` aus den Dateien braucht, läuft über `Market.X` (erst zur Laufzeit).
  - Kleinere Ergänzungen in `GoldFlip.lua` weiterhin in `do ... end`-Blöcke packen.
  - Prüfen: `luac -l` darf in keiner Datei einen Namen als Global lesen, der nur als Local in
    `GoldFlip.lua` existiert (sonst ist er zur Laufzeit nil).
- **Erlaubte Globals:**
  - `GoldFlipDB`, `GoldFlipRhythmDB`, `GoldFlipExport`
  - die `SLASH_*`-Globals
  - `GoldFlipAPI`, `GoldFlip_OnAddonCompartmentClick`
  - der Frame `GoldFlipFrame`

  Keine weiteren anlegen.
- Wird eine Funktion vor ihrer Definition gebraucht, eine Vorwärtsreferenz über
  `Market.Name` anlegen (Beispiel: `Market.QueueEvaluate`).
- **SavedVariables** schreibt WoW nur bei `/reload` oder Logout.
  - `PLAYER_LOGOUT` bringt zuerst eine laufende Scan-Auswertung zu Ende (`pcall(Market.FlushStore)`),
    schreibt dann den Export nur, wenn `apiExport` an ist oder `/gf export` in dieser Sitzung lief
    (`Market.exportWanted`; sonst `GoldFlipExport = nil`), und ruft danach `UnbindRhythm` und `UnbindRealm`.
  - **Verworfen (1.34):** Preisverlauf, Tagespreise und Abverkauf als Textzeilen speichern. An echten Daten
    (50.000 Items) verlustfrei und halb so groß (11,2 statt 20,6 MB), aber Packen kostete etwa 0,45 s beim
    Ausloggen und Entpacken 0,3 s beim Laden; die kleinere Datei spart nur etwa 0,2 s beim Einlesen. Nicht
    erneut vorschlagen, solange Ladezeit wichtiger ist als Dateigröße.
  - **Realm-Felder** (`L.REALM_FIELDS`: history, log, ledger, daily, velocity, watch, scanArchive, guildImported,
    guildSeen …) sind Verweise: `db.feld` ist dieselbe Tabelle wie `db.realms[key].feld`. Nie `db.feld = {...}`
    zuweisen, sondern in der Tabelle ändern (`wipe` und neu füllen), sonst geht die Änderung beim Speichern
    verloren (so verschwand bis 1.34 das Gildenarchiv bei jedem /reload).
  - Rhythmus-Daten liegen in `GoldFlipRhythmDB`. Fehlt das Addon `GoldFlip_Rhythmus`, gibt es
    eine Warnung und eine Sicherung.
- **Kompatibilität:** Forever nutzt die **moderne AH-Oberfläche**. Verwendet werden
  `C_AuctionHouse.SendSearchQuery`, `GetItemSearchResultInfo` und
  `ITEM_SEARCH_RESULTS_UPDATED`. Die Fallbacks für das alte AH (`AUCTION_ITEM_LIST_UPDATE`,
  `GetAuctionItemLink`) bleiben drin.

## Forever-Besonderheiten

- **Prozent-Boni als Wertung:** Auf Stufe 60 meldet der Client Prozent-Boni als Wertung.
  `ns.RATING_PER_PCT` rechnet sie um:
  `{hit=10, crit=14, shit=8, scrit=14, dodge=12, parry=20, block=5, haste=10, exp=10}`.
  Beispiel: „+1 % Krit“ kommt als 14 an und wird auf 1 % zurückgerechnet. Expertise
  („Verringert die Chance, dass Gegner … ausweichen oder parieren, um 1,0 %“) kommt als
  `ITEM_MOD_EXPERTISE_RATING_SHORT 10` an (ingame geprüft).
- **Waffenfertigkeit:** „Schwerter +1.“ kommt als `ITEM_MOD_SWORDS_SHORT 1` an (ebenso `AXES`,
  `DAGGERS` …). `ns.WeaponSkillOf` macht daraus `ws:<Unterklasse>`, `ns.ExpandWeaponSkill` setzt
  das Gewicht `wskill` nur für Waffenarten des Builds, und `Score` zählt pro Item nur die beste
  Waffenart. `ITEM_MOD_PHYSICAL_DAMAGE_DONE_SHORT` („+1 Waffenschaden“) wird noch nicht gewertet.
- **Waffentempo:** `ns.AddWeaponSpeed` liest „Tempo 3,80“ aus dem Tooltip (rechte Spalte,
  `C_TooltipInfo.GetHyperlink`) und legt `stats.speed` und `stats.speedRef` ab. Die Bezugswerte
  `ns.SPEED_REF` sind 2,4 (Einhand), 1,7 (Dolch), 3,3 (Zweihand) und 2,8 (Fernkampf).
  `ns.SwingBonus` kennt zwei Arten, beide pro Spec in `spec.swing`:
  - **langsam** (`one`, `two`, `ranged` = Fähigkeiten pro Sekunde mit Waffenschaden):
    `Rate × DPS-Gewicht × (Tempo − Bezug) × (DPS + AP/14)`.
  - **schnell** (`fastOne`, `fastOh` = Wert pro Treffer in Schadenspunkten, z. B. Gifte,
    Heldenhafter Stoß, Siegel): `Wert × DPS-Gewicht × (1/Tempo − 1/2,4)`. Schutz-Krieger 60,
    Schutz-Paladin 15 (in 1.29.2 von 50 gesenkt, weil das Tempo sonst allein entschied; beim
    Siegel der Rechtschaffenheit gleicht sich das Tempo teils aus), Schurken-Nebenhand 30.
- **Effekte:** `ns.ItemEffect(link)` findet im Tooltip Zeilen mit „Benutzen:“, „Chance bei
  Treffer:“ oder „Anlegen: Chance, …“ (nicht „Anlegen: Verringert die Chance …“, das ist ein Wert).
  **Schadens-Procs** (Zahl plus „Schaden“, kein Benutzen) schätzt `ns.EffectProcDps`:
  Durchschnittsschaden × `ns.PROC_PPM` (1,5 pro Minute) / 60. Das passt zu Spielerberichten zu
  Galganns Feuerhammer auf Forever (1–2 % Chance, etwa 1 % des Gesamtschadens). `ns.AddProc` legt
  das als `stats.procdps` ab, gewichtet mit `ns.ProcWeight` = max(DPS-Gewicht, 3 × Zaubermacht).
  Hat ein ersetztes getragenes Item einen anderen Effekt, setzt `EvaluateUpgrade`
  `deal.effectLost` und `deal.unsure` (Zeile mit „?“, kein Top-Deal); bei einem geschätzten
  Schadens-Proc stattdessen `deal.effectLostValued`. `deal.effectNew` ist der Effekt des
  angebotenen Items. Der Tooltip nennt beide.

  Die AP kommt aus `UnitAttackPower` und wird sonst als Stufe × 18 geschätzt (`ns.swingAP`).
  `Score` hat einen 5. Parameter `hand` (`"oh"` = Nebenhand); getragene Items in Slot 17 werden
  als Nebenhand gewertet. Bei Beidhändigkeit wird eine Einhandwaffe als Haupt- und als
  Nebenhand geprüft (`ns.HandSpeedMatters`), `EquippedScore` gibt als 6. Wert `"oh"` zurück, wenn
  die Nebenhand den größeren Gewinn bringt. Ob Forever Fähigkeiten normalisiert wie ab TBC, ist
  nicht geprüft; falls ja, müssten die Raten für „langsam“ deutlich runter.
- **Treffer-Caps** laut Charakterfenster (ingame): gegen Schlachtzugbosse 8 % Nahkampf, 17 %
  Zauber. Allgemeiner Treffer erhöht Nahkampf- und Zaubertreffer gleichermaßen.
- **Zufallswerte:** Browse-ItemKeys haben `itemSuffix` wie 14303. Ohne echten Link liefert der
  Client dafür keine Werte. Deshalb probiert `ItemStats` der Reihe nach:
  1. den gelernten echten Link (`Market.RememberLink`, gelernt beim Komplett-Scan oder im
     AH-Fenster),
  2. selbst gebaute Links,
  3. den Tooltip,
  4. eine Schätzung aus dem Namen (`ns.SuffixEstimate`, markiert als „geschätzt“).

  `Market.FetchRealStats` holt die echten Werte im Hintergrund per Auktionssuche nach. Die
  Fußzeile zeigt dazu „Zufallswerte prüfen: x von y“. Ingame verifiziert (29.11.2026):
  Nach einem Komplett-Scan erscheinen echte Werte statt „geschätzt“.
- **Leveln / Endgame (ab 1.32, automatisch):** `Market.RecordFight` (eigener Frame, Ereignisse
  `PLAYER_REGEN_DISABLED` und `PLAYER_TARGET_CHANGED` im Kampf) zählt jeden Gegner einmal (GUID) als
  Stufenabstand -3 bis +3 (`UnitLevel` -1 oder `worldboss` = +3; Spieler und Freunde nicht) in
  `db.fights[Name-Realm] = { n, c = { [diff] = Gewicht } }`, ältere Kämpfe verblassen (×0,98 je Kampf).
  `Market.FightProfile(level, own)` liefert ab 12 Kämpfen die gewichteten Ziele (`ns.FightCaps`), sonst
  Stufe 60 = Bosse, darunter gleichstufig. `ns.TargetCaps(diff, level)`: Nahkampf 4,4–5 / 5,5 / 6 / 8 %,
  Zauber 1–4 / 6 / 11 / 17 %, Verteidigung 5 × (Stufe + diff) + 125. `ns.TiersFor` rechnet die Stufen der
  Specs (Grundwerte gegen Bosse auf 60: 8, 17, 6,5, 14, 440) darauf um; `UpgradeContext` legt `ctx.tiers`
  und `ctx.fight` ab. Anzeige rechts neben der Spielweise (`upCtl.target`), keine Auswahl. Expertise wird
  nicht ausgelesen, ihre Stufen greifen daher weiterhin nicht.
- **Caps:** Die Caps werden mit den echten Charakterwerten verrechnet
  (`GetHitModifier`, `UnitDefense`):
  - Treffer 8 %, Verteidigung 440 bei Schutz-Paladin.
  - Die Stufen stehen in `ns.Tiers` und `ns.TierValue`.
  - Caster-Specs mit Zaubertreffer-Gewicht bekommen in `ns.Tiers` automatisch den Cap
    `ns.SPELL_HIT_CAP` (17 %) für `hit` und `shit`. Der aktuelle Wert kommt aus
    `GetSpellHitModifier`, aber nur wenn er plausibel ist (0 bis 40) und nicht unter
    `GetHitModifier` liegt; sonst gilt der Nahkampf-Treffer. Ingame noch nicht geprüft, ob
    `GetSpellHitModifier` auf Forever brauchbare Werte liefert.

## Wichtige Bausteine

### Specs.lua
- `ns.CLASSES`: pro Spec Gewichte `w`, `caps` und `gear`. In `gear` stehen `one`, `two`,
  `oh` und `ranged`; `oh` ist eine Kombination aus `"dual"`, `"shield"` und `"hold"`.
- Schutz-Paladin hat drei Profile: `pw = {DEF, BAL, OFF}`.
- Neue Specs: `SHOCK` (Shockadin) und `SVM` (Überleben Nahkampf).
- Hilfsfunktionen: `ns.Gear`, `ns.SpecAllows`, `ns.GearText`, `ns.TOP_DEAL`, `ns.SLOT_GROUP`,
  `ns.PROFILES`, `ns.SUFFIX_STATS`, `ns.TooltipItemKeyStats`, `ns.EnchantRaw`.
- Die Gewichte stammen aus den Forever-Guides (Icy Veins, Warcraft Tavern) und wurden mit
  wowtbc.gg/warcraftforever/bis-list abgeglichen.
- **1.31:** Gewichte gegen Wowhead (Forever-Guides, Stat-Seiten) und die simulierten Pre-Raid-Listen von
  wowtbc.gg geprüft (Daten unter `/page-data/warcraftforever/bis-list/<spec>/page-data.json`: Ranglisten
  mit Abstand in %, Forever-Werte jedes Items; Heiler-Listen sind nicht simuliert). Übernommen nur, was die
  Übereinstimmung verbessert: Krit ×1,4 (phys. DPS), Zauberdurchschlag 1,0 (Caster), Schutz-Paladin
  Treffer/Expertise/Krit/Tempo = 21/15/12/7 × Zaubermacht (nach Cap 9/7,5), Schutz-Krieger Treffer 24,
  Expertise 18, Vergelter komplett nach Wowhead (in AP umgerechnet), Waffenfertigkeit 10–14, Hexer
  Ausdauer 0,1 / Int 0,2. Heiler: `sp` = 1.
- **Zauberschaden `sd`:** `ITEM_MOD_SPELL_DAMAGE_DONE_SHORT` ist nur der Schadensanteil (Heil-Items melden
  Heilung und Schaden getrennt, ingame geprüft). `ns.FinishWeights` setzt `w.sd` = 0 für Heiler (`heal` > 0),
  sonst = `w.sp`. `SPELL_POWER` („Schaden und Heilung“) bleibt `sp`.
- **Release-Text:** `.github/scripts/release_notes.pl` macht aus dem Changelog-Eintrag der Version die
  Release-Notizen (WowUp zeigt sie an). Fehlt der Eintrag, bricht der Workflow ab.

### GoldFlip.lua – Upgrades
- `EvaluateUpgrade`, `EquippedScore` und `UpgradeContext` (Feld `strict` = Waffen laut Build).
- **Platzwahl mit Obergrenze (ab 1.34):** `Market.CompareEquipped(ctx, stats, loc, itemID, score, ohScore)`
  rechnet jede Tauschmöglichkeit (beide Ring-/Schmuckplätze, bei Beidhändigkeit Haupt- und Nebenhand,
  sonst die von `EquippedScore`) mit der Obergrenzen-Korrektur (`CapAdjust`: Treffer/Verteidigung über dem
  Ziel per `ns.TierValue`, `base` = aktueller Wert minus Wert des ersetzten Items) und nimmt den größten
  Gewinn. Rückgabe `{ score, equipped, gain, label, hand, repl, alts, occupied, capNotes, rawScore }`.
  Upgrades-Reiter und `GoldFlipAPI.v1.GetUpgrade` nutzen beide diese Funktion (Test: harness59).
- Ringe und Schmuck werden mit beiden Plätzen verglichen. Verzauberungen getragener Items
  zählen als Verlust beim Tausch. „Charakter insgesamt“ (`charPct`) gibt die realistische
  Verbesserung an.
- **Top-Deal:** je Slot-Gruppe nur der beste. Die Schwellen stehen in `ns.TOP_DEAL`. Die
  Optionen `topDeals`, `topFirst` und `db.upTopOnly` steuern Hervorhebung, Sortierung und
  Filter.

### GoldFlip.lua – Snipes
- **Preisverlauf (ab 1.35, `Prices.lua`):** `db.history[key]` = Billigstpreise je Scan (höchstens `maxHistory`),
  `h.t` = Zeit des neuesten Werts, `h.w` = Gewichte als Text, ein Zeichen je Wert in 36steln (`"0"` = 1/36 …
  `"z"` = voll; fehlt `h.w`, zählen alle voll, so sieht auch ein Verlauf von vor 1.35 aus). Ein Wert zählt nach dem
  Abstand zum nächsten Wert des Items, voll ab `Prices.GAP` = 3 Std. (gerundet, mindestens 1/36); der neueste
  zählt immer voll. **Verworfen (1.35):** je Item höchstens ein Wert je 3 Std. (der neueste ersetzte den Wert des
  Abschnitts) – das warf Messungen weg, vor allem Gildenscans kurz vor dem eigenen. Nicht erneut vorschlagen.
  - `Market.Prices.Record(key, preis, t)` hängt an; ist der Verlauf voll, legt `Trim` die zwei leichtesten Nachbarn
    (ohne den neuesten, zusammen höchstens voll) zusammen (Preis des schwereren, gleich schwer: der neuere), sonst
    fällt der älteste weg. Der Dauerscan schreibt jede Runde (die 30-Min.-Drossel bis 1.34 ist weg).
  - `Market.Prices.RecordShared` (Gilde): neuer als `h.t` = anhängen; bis 3 Std. älter = vor dem neuesten einfügen
    (der Wert davor verliert das Gewicht); älter = nicht einzuordnen. Ohne `h.t`: nur, wenn neuer als `db.lastRecordAt`.
  - `Market.Prices.Stats(h, itemID, suffix)` → gewichteter Median (bei genau halbem Gewicht die Mitte), Summe der
    Gewichte (`samples`, vergleicht mit `minSamples`), `recent`. Ausrüstung (`Prices.IsGear`: Zufallswert oder
    `GetInstant` mit Platz): gleiche Preise in Folge zählen zusammen höchstens voll. Zwischengespeichert je Reihe.
  - `Market.Prices.Usual(key)` = üblicher Preis für Verkaufen, Merkliste, Tooltip eigener Auktionen, `GetPrice` und
    Export (`samples` dort abgerundet, ganzzahlig). Handwerk: Produktwert = min(üblich, aktuell)
    (`productUsual`, `productNow`, Zeile im Tooltip).
  - Tests: Alte Scan-Tests setzen nach dem Laden `ns.Market.Prices.GAP = 0` (jeder Scan zählt voll wie bis 1.34);
    die Gewichtung selbst prüft harness66.
- Erwarteter Preis = üblicher Preis (s. o.) vor diesem Scan (× Rhythmus-Faktor). Gedeckelt durch:
  - `e.recent` (gewichteter Median der letzten 3 vollen Werte, ab 4 vollen), wenn unter 90 % des Medians: Markt
    gefallen (`deal.trend`); der Rhythmus-Faktor gilt danach zusätzlich.
    Ein Angebot, das etwa 9 Stunden lang tief liegt, ist darum kein Snipe mehr (ein paar schnelle Scans reichen nicht).
  - das übrige Angebot aus dem Komplett-Scan (`lastScan.instant`): allein 30 Min. gültig, als
    Deckel 6 Std. (`deal.capped`).
  - Auctionator, wenn der Median mehr als das 2-fache (exakt) bzw. 3-fache beträgt (`deal.apCap`).
- **Verlässlichkeit (ab 1.35, `Snipes.lua`):** `Market.Snipes.Begin(lastScan.MARKET)` zu Beginn von Evaluate,
  `Market.Snipes.Judge(deal, e)` vor `AddDeal`. Gründe in `deal.doubts`, dann `deal.unsure`:
  - `family`: Zufallswert-Variante, Ziel mehr als 3-mal der Median der anderen Varianten desselben Items im
    aktuellen Scan (mind. 3 mit Verlauf; `famMed`, `famN`).
  - `stale`: nur Ausrüstung (Zufallswert oder `GetInstant` mit Platz): der häufigste exakte Preis im Verlauf
    zählt (gewichtet wie der Median) mind. 4 und mind. die Hälfte der Scans und liegt bei mind. 90 % des Ziels (`staleScans`,
    `staleOf`, `stalePrice`). Bei Massenware bleibt der Billigstpreis auch bei Käufen gleich, darum nicht dort.
  - `nosales`: Abverkauf bekannt und ≤ 0,01/Tag.
  - Bewusst kein Grund: wenig Verlauf, unbekannter Abverkauf (sonst nach der Installation alles unsicher).
  Unsichere: hinten sortiert (`SortDeals`), kein „Großer Deal!“ (`Alert`), Markierung „unsicher“, Gründe im
  Tooltip (`Market.Snipes.DoubtLines`), Knopf „Nur sichere“ (`db.snipeSureOnly`, `catCtl.sure`, nur im
  Snipes-Tab), im Log `e.unsure` und beim Kürzen zuerst weg. Export/`GetDeal`: `unsure`, `doubts`.
  Ausgewertet an echten Daten (2.12.2026): 968 Kandidaten an einem Tag, 657 stale, 209 family, 234 ohne Grund.
- **Mindest-Abverkauf (`minSales`):** ab 1.35 fallen auch Items ohne Abverkauf-Daten heraus (vorher kamen
  genau sie durch; bei 20/Tag blieben nur Ladenhüter mit Zufallswert). Ausrüstung schafft selten über 1–2/Tag.
- **Scan-Auswertung in Häppchen (ab 1.34):** `FinishScanBody` legt einen Job an (`Market.StoreBegin`,
  in `scan.job`), `Market.RunStore` verarbeitet je Bild etwa 8 ms (`debugprofilestop`, ohne Uhr 2000 Items)
  über `Market.StoreStep`, danach `Market.FinishScanTail` (`StoreDone` tauscht erst dann `lastScan` aus,
  dann Evaluate, Meldung, Gilde). Alle Häppchen nutzen dieselbe Scan-Zeit `job.now`. `Market.FlushStore`
  bringt einen laufenden Job sofort zu Ende: in `StartScan`, `PLAYER_LOGOUT`, `/gf export`, `ClearResults`,
  „Preisverlauf löschen“ und `Market.GuildImport`. Wer neue Stellen ergänzt, die Verlauf, Tagespreise,
  Rhythmus oder Abverkauf schreiben, ruft vorher `Market.FlushStore()`. Vorschauen während des Scans bleiben
  synchron (`StoreResults`). `Market.CheckWatch` baut den Preisindex nur bei nicht leerer Merkliste.
  Großer Scan (mehr als ein Häppchen): `StoreDone` und
  `FinishScanTail` laufen je in einem eigenen Bild (`job.phase` "store", "tail"). Komplett-Scan: höchstens `CHUNK`
  Auktionen und etwa 8 ms je Bild. Zwischenstand im normalen Scan entfällt, sobald er über 25 ms kostet
  (`scan.noPreview`). Gemessen (30.000 Items, Desktop-Lua): längstes Bild rund 30 ms statt rund 260 ms.

### GoldFlip.lua – Oberfläche
- `FRAME_H` 654, zweizeilige Fußzeile (`f.status2`).
- **Kein Flackern (ab 1.34):** `SortDeals` entscheidet Gleichstand nach `key` (`table.sort` ist nicht stabil).
  `GET_ITEM_INFO_RECEIVED` zeichnet nur neu, wenn das Item in der angezeigten Liste steht (`Market.listedIDs`,
  gefüllt in `VisibleDeals`); nach einem großen Scan kommen sonst Daten für Tausende Items. Test: harness62.
- Ein Reiterwechsel leert die Suche oben (`SelectTab`, ab 1.35; der Zusammenhang wechselt).
- Kontrollraster in den Tabs Upgrades, Snipes und Vendor. Knopfbreiten richten sich nach dem
  Inhalt (`RefreshCatControls`).
- Einstellungen in Seiten und Karten. Schalter werden in `f:Sync` synchronisiert.
- `T.StepSlider` mit mehr als 40 Stufen zeichnet nur Markierungen, die `o.majorTick(wert)` wünscht
  (Regler „Vendor-Flips anzeigen ab“: 299 Stufen Kupfer/Silber/Gold).

### GoldFlip.lua – Export
- `Market.WriteExport` schreibt `GoldFlipExport` mit diesen Abschnitten:
  - `market`, `deals`, `rhythm`, `velocity`, `ledger`
  - `finance`, `log`, `character`, `recipes`, `settings`
- Das Format ist `schema: 1`. `GoldFlipAPI.v1` bietet `Version`, `Sections`, `Get` und `Meta`.
- **Gezielte Abfragen (ab 1.33):** `GoldFlipAPI.v1.GetPrice/GetDeal/GetSellSuggestion/GetRhythm/GetUpgrade(item)`
  und `RegisterCallback/UnregisterCallback` (Ereignis `SCAN_FINISHED` aus `FinishScanBody` über
  `Market.FireCallbacks`). Export und Schnittstelle stehen in `Api.lua`; Handwerk, Verkaufen und eigene
  Auktionen holt der Export über `Market.CraftRows/StockRows/OwnRows`. Doku in der README.
- Befehle: `/gf export` erzeugt den Export einmalig (der Schalter `apiExport` ist ab 1.34 standardmäßig aus;
  ein alter Spielstand wird einmalig umgestellt, `db.exportOptIn`), `/gf minimap` holt den Minimap-Knopf zurück,
  `/gf daten` gibt Diagnosedaten aus.

### Ledger.lua
- **Rhythmus (Modell 2, ab 1.30):**
  - **Uhrzeiten nur am selben Tag vergleichen:** `RecordSeason` sammelt pro Item den laufenden Tag
    (`s.day`, Preis/Menge je Stunde, mehrere Scans einer Stunde gemittelt). Beim ersten Scan eines
    neuen Tages (oder beim Laden: `L.FinalizeSeasonDays` in `BindRhythm`) wertet `Finalize` den Vortag
    aus: Jede Stunde bekommt ihren log-Abstand zum Tagesmedian, gekappt auf ±50 % (Menge Faktor 4).
    Nur Tage mit mindestens 2 Uhrzeiten liefern einen Vergleich (`s.pd` zählt sie).
  - **Wochentage:** Das Tagesniveau (um deutliche Uhrzeit-Effekte bereinigt, Liste `s.lv`) wird mit
    dem Median der Tage im 8-Tage-Fenster davor verglichen, mindestens 3 frühere Tage.
  - **Fächer** `s.h[0..23]`, `s.w[0..6]` speichern `n, s, ss, qs` (Anzahl, Summe, Quadratsumme,
    Mengen-Summe). `L.SeasonStats` liefert Mittel, Standardfehler und „deutlich“: |Mittel| ≥ 3 % und
    ≥ 2 Standardfehler (Mindeststreuung 3 %). Eine Uhrzeit braucht `SEASON_HOUR_MIN` = 3 Tage, ein
    Wochentag `SEASON_DAY_MIN` = 2 Wochen. Ein Muster braucht 2 solche Fächer und ein deutliches.
  - **Tendenz (ab 1.30.1):** Vorher, solange Tage fehlen, zeigt ein Fach eine Tendenz: Uhrzeit ab 2 Tagen
    mit gleicher Richtung (|Mittel| ≥ Standardfehler) und ≥ 5 %, Wochentag ab 1 Vergleich mit ≥ 10 %
    (`L.SEASON_TEND_HOURS/WEEKS`). Solche Zeilen sind `preliminary` (orange „Tendenz“), geprüfte stehen
    zuerst. `SeasonFactor` (Snipes) nutzt nur geprüfte Effekte. `itemsReady` zählt ab Tendenz.
  - `SeasonProfile`, `SeasonRows`, `SeasonFactor` haben dieselbe Form wie vorher; neu sind `hourDays`,
    `dayWeeks`, `hourSure`, `daySure`.
  - **Format** `"2|last|n,p,q[,pd]|datum,t,wtag:h=p/q/n,...|t=p/q,...|24 Fächer|7 Fächer"`.
    Daten des alten Modells (bis 1.29, `L.IsOldSeason`) werden nicht gelesen, sondern einmalig nach
    `realms[key].seasonOld` gesichert (Hinweis im Chat). Die Sicherung kann ab 1.31 entfallen.
  - Snipes: Der Markt-Trend (`e.recent` < 90 % des Medians) ersetzt den Median, der
    Rhythmus-Faktor gilt danach zusätzlich.
  - `L.RhythmProgress(db, t)` liefert `hoursOk` (Uhrzeiten mit 3 Tagen, Maximum über alle Items),
    `hourDays`, `pairDays`, `todayHours`/`todayList` (heute gescannt, zählt ab morgen),
    `itemsReady` und Vorschläge nur zu Spielzeiten (tagsüber zuerst). Die Scan-Abdeckung zeigt
    Streifen (grün = geprüft, `hourOk`; hellgrün = Tendenz ab `L.SEASON_TEND_HOURS` Tagen, `hourTend`, ab 1.35;
    gelb noch zu wenige Tage), farbige Wochentage und das Kästchen (rot X /
    grün OK = `itemsReady > 0`). `Market.RhythmHints` liefert `enough, status, legend, tip`;
    `Market.RhythmEmptyText` erklärt eine leere Liste konkret.
- **Abverkauf:**
  - `L.Velocity` wertet Messfenster aus (3 h, Lücke höchstens 2 d, höchstens 9 Fenster) und
    nimmt den Median.
  - Ein Wert erscheint erst ab 2 Fenstern.
- **Gilde (ab 1.34, Branch `gilden-austausch`, komplette Scans in `gilden-komplettscans`):** in `Guild.lua`. Präfix `GoldFlip`, Nachrichten: `A|id|t|K/S|n|bytes`
  (Ankündigung, Gilde), `L` (wer hat was, Gilde), `R|Ziel|id` (Anfrage, Gilde), `D|id|nr|gesamt|daten`
  (über den Gildenkanal; Flüstern wird nur noch angenommen). **Namen:** Forever schickt als Absender
  „Vorname Nachname“ (z. B. „Malthael Nachtbann“), `UnitName` liefert nur den Vornamen. Verglichen wird darum
  nur der Vorname (`baseName`, `isMe`): eigene Nachrichten, Ziel einer Anfrage. Läuft eine Übertragung schon
  (`G.sending[id]`), wird nicht doppelt gesendet; wer mitten drin fragt, liest mit. Ohne Stück 25 s lang fragt
  der Empfänger erneut (höchstens 3-mal, `Watch`). Bekannte Gildenscans stehen im Realm-Feld `db.guildSeen`
  (überstehen /reload, älter als 7 Tage fallen weg); `entry.want` merkt einen angefangenen Download, er läuft weiter,
  sobald sich der Absender wieder meldet. **Online:** Bei `GUILD_ROSTER_UPDATE` (Gildenliste jede Minute angefordert) verschwinden Scans von
  Mitgliedern, die offline sind, laufende Downloads brechen ab (`Market.GuildDropOffline`; 2 Min. Schonfrist nach
  einer Meldung, leere Gildenliste = nichts tun). Alle 15 Min. (`ASK_EVERY`) fragt GoldFlip die Gilde („L“),
  automatisch geholt wird je Absender ebenso höchstens alle 15 Min. **Zonenwechsel:** Bei `PLAYER_LEAVING_WORLD` hält die Warteschlange an (`G.paused`), bei
  `PLAYER_ENTERING_WORLD` geht sie weiter; der Empfänger fragt dann sofort nur nach den fehlenden Stücken
  (`R|Ziel|id|6-8,12-`, `Missing`; über 200 Zeichen ab der ersten Lücke). Auch `Watch` fragt nur nach Lücken. Der
  Absender sendet bei Bereichen genau diese Stücke, nichts, was schon in der Warteschlange steht (`G.queued`). Archiv `db.scanArchive` (Realm-Feld: nur in derselben Tabelle ändern, eine neue Tabelle ginge beim Speichern
  verloren; nur mit Gilde, 6 Scans / 7 Tage;) ein
  normaler Scan höchstens alle 30 Min., das vorhandene Abbild bleibt dabei gültig, weil es schon angekündigt
  sein kann; alle Items, Basis-62-Text `Market.GuildEncode/Decode`, ab 1.35 in `GuildCodec.lua`). Drossel (ab 1.35):
  Stoß 10, dann 1/s wie das Spiel je Präfix, nach einer gemeldeten Drosselung 2 s Pause; nur echte Drosselung (Ergebnis 3/8 bzw. false) wird wiederholt, höchstens 10-mal, andere Fehler
  werden verworfen. Automatisch geholt wird je Absender höchstens alle 15 Min.; Stücke mit ungültiger
  Nummer werden ignoriert. Übernahme `Market.GuildImport`: nur angefragte Daten,
  Preise außerhalb Median ×10 / ÷10 verworfen; Preisverlauf über `Market.Prices.RecordShared`;
  `L.RecordDaily`, `L.RecordSeasonShared` (vergangene Tage in `s.ext`, ausgewertet von `L.FinalizeShared`
  nach 2 Min. Ruhe und beim Speichern), `L.RecordCoverageShared` → `db.coverageShared` (in der Ablage
  `r.shared`, violetter Punkt). `db.guildImported` merkt übernommene Scans. Einstellungen `guildShare`,
  `guildAuto`, `guildNotify`. Downloads ohne Antwort verfallen nach 10 Min. Fußzeile rechts oben: letzter Austausch
  (`db.guildLast`, `Market.RefreshGuildInfo`, Klick öffnet das Gildenfenster). Ingame noch nicht geprüft:
  Drossel auf Forever, Empfang über den Gildenkanal.
- **Gilde ab 1.35 (komprimiert, Häppchen, Lücken):**
  - **Leitungsprobe:** 10 s nach dem Login (danach bei jedem „L“-Takt, solange offen) sendet GoldFlip
    `T|1|<Bytes 1-127>` und `T|2|<Bytes 128-255>` an die Gilde. Kommt das eigene Echo unverändert zurück,
    gilt `G.wire = true`; verändert `false`; ohne Echo bleibt es `nil` (nur Format 1). Ingame noch nicht geprüft.
  - **Format 2:** Spalten (ID-Abstand, Stufe, Zufallswert, Preis, Menge; Varianten derselben ID mit Abstand),
    `C_EncodingUtil.CompressString` (Zlib), Nullbyte maskiert (Byte 0 wird Byte 1 + Byte 2, Byte 1 wird Byte 1 +
    Byte 3, `Codec.Escape`). An echten Daten
    434 KB → 118 KB, rund 500 statt 1.900 Nachrichten (etwa 8 statt 31 Min.). Nachrichten: `B|id|t|K/S|n`
    (Ankündigung, nur mit `G.wire == true`, immer vor dem alten `A` für ältere Versionen), `Q|Ziel|id[|Bereiche]`
    (Anfrage), `E|id|nr|gesamt|daten` (Stücke). Der Absender packt erst bei der ersten Anfrage (Job „pack“,
    `G.packed[id]`, Anfragen währenddessen in `G.packWait`), Warteschlangen je Format (`"E"..id`, `"D"..id`).
    Der Empfänger nimmt `B` nur, wenn er selbst komprimieren kann und `G.wire ~= false` (`entry.v = 2`).
    Gibt `Watch` bei Format 2 auf, ohne dass in diesem Download ein Stück kam (`dl.fresh == 0`), gilt der Scan danach
    als Format 1; `G.failed` sperrt ihn 1 Std. fürs Lückenfüllen und für `Resume`.
  - **Twinks / Weiterladen (ab 1.35, ohne Protokolländerung):** `GoldFlipDB` gilt für den Account, Twinks auf demselben
    Realm haben dasselbe `scanArchive` und kündigen dieselben Scans an. `Ident(e)` = `ID:Zeit:Item-Zahl` erkennt sie.
    Übernommen wird zusätzlich als `db.guildImported["#"..Ident]` gemerkt; `Imported(e)` prüft `Name:ID`, `#Ident` und
    (für Daten der Beta) Einträge mit gleicher ID in `guildSeen`. `GuildRequest` lehnt ab, wenn derselbe Scan schon
    lädt, übernommen wird oder übernommen ist (`DownloadOf`, `ImportingSame`). Abgebrochene Downloads (Absender
    offline in `GuildDropOffline`, `Watch` gibt auf, `GuildPurge`) landen mit ihren Stücken in `G.partial[Ident]`
    (nur im Speicher, 30 Min., `Park`/`Unpark`); `Seen`, `Resume` (nach Abbrüchen, vor dem Lückenfüllen) und
    `GuildRequest` setzen dort fort, angefangen komprimiert auch beim Twink, der nur `A` angekündigt hat. Andere
    Stückzahl beim Fortsetzen = neu beginnen (`dl.resumed`); gleiche Stückzahl, andere Bytes fängt die Prüfsumme.
    `GuildGaps` zählt denselben Scan nur einmal. Bewusst keine Account-Kennung in den Nachrichten: `A` und `B`
    werden in 1.34 bzw. der 1.35-Beta streng geprüft (`^…$`), ein Zusatzfeld machte sie unlesbar. Test: harness69.
  - **Übernahme in Häppchen:** `E`-Downloads laufen als Job „import“ (`Codec.AddJob`, je Bild etwa 8 ms,
    `Codec.Step` alle 250 Items): `Unpack` → `GuildDecode2` → `ImportItems` → `ImportTail`. Beschädigt
    (Prüfsumme) = Meldung im Chat, `G.failed`. Format 1 (`D`) bleibt am Stück (`Market.GuildImport`, auch für
    Tests). `Market.FlushStore(ownOnly)` bringt laufende Übernahmen mit zu Ende (`Market.GuildFlush`), außer bei
    `StartScan` (`ownOnly`, sonst Ruckler im Dauerscan; eigener Scan und Übernahme ordnen beide nach Zeit ein).
    **Lua 5.1:** `Codec.Step` (yield) nie innerhalb von `pcall`, `table.sort` oder gsub-Rückrufen aufrufen; die
    Tests laufen unter 5.4 und merken das nicht.
  - **Lücken füllen** (`guildFill`, Standard an): `Market.GuildGaps()` liefert Gildenscans, die etwas bringen:
    Stufe 1 = in dieser Wochentag-Stunde weder eigene noch Gildendaten (`db.coverage`, `db.coverageShared`),
    Stufe 2 = Uhrzeit für den Rhythmus noch nicht geprüft. Ausgenommen: dieselbe Stunde desselben Tages ist schon
    bekannt (eigenes Archiv, `db.lastScanAt`, übernommene oder ladende Gildenscans), übernommen, gerade geladen,
    `G.failed` jünger als 1 Std. Neueste zuerst. `Market.GuildFillNext` setzt zuerst angehaltene Downloads fort
    (`Resume`), dann je Absender einen, von verschiedenen Absendern parallel bis `MAX_DL` = 3 (`Busy(from, limit)`:
    true, wenn von `from` schon einer lädt oder das Limit erreicht ist; ebenso beim automatischen Holen in `Seen`).
    `ScheduleFill` mit 30 s Pause nach Ankündigungen, Übernahmen, Abbrüchen und im 15-Min.-Takt.
  - **Warten und Mitlesen (ab 1.35.1):** Anfragen sind adressiert, Stücke (`D`/`E`) nicht: Sie gehen an die ganze
    Gilde, jeder sieht sie. Ein Absender hat eine Warteschlange (1 Nachricht/s), sendet also einen Scan nach dem
    anderen. `G.active[Absender]` = Zeit seines letzten Stücks (irgendeines Scans). `Watch` zählt keinen Fehlversuch,
    solange er sendet (`Sending`, 25 s), höchstens `WAIT_MAX` = 30 Min.; `dl.waiting` („wartet“), `dl.alive` hält
    `GuildPurge` ab, alle 4 Runden wird erneut angefragt (der Absender schickt nichts doppelt). Mitlesen (`Along`):
    Stück eines Scans ohne eigenen Download, der in `guildSeen` steht und lohnt (neuer als `lastScanAt` + 10 Min. bei
    `guildAuto` oder Lücke laut `GuildGaps` bei `guildFill`) → `GuildRequest(e, nil, { v2 = Format des Stücks })`
    ohne eigene Anfrage, bis `MAX_ALONG` = 6 Downloads; Entscheidung je Scan höchstens alle 5 Min. (`G.along`).
    Nach der Übertragung fragt `Watch` nur nach den Stücken vor dem Einstieg. Test: harness70.
  - **Vormerken, veraltete Scans (ab 1.35.2):** `GuildRequest` fragt je Absender nur einen Scan an (`Busy(from,
    math.huge)`); sonst `e.want`/`e.wantAt` („vorgemerkt“ im Fenster und Tooltip). `Market.GuildFillNext` (über
    `ScheduleFill(Sekunden)`, ein früherer Termin ersetzt einen späteren; `G.fillAt = true` sperrt in Tests) holt
    der Reihe nach: `Resume`, vorgemerkte (nach `wantAt`), neuer als `lastScanAt` + 10 Min. (`guildAuto`, auch schon
    bekannte Scans nach dem Login, je Absender höchstens alle 15 Min. über `G.lastAuto`), Lücken (`guildFill`).
    Nach jedem fertigen, aufgegebenen oder „N“-Download `ScheduleFill(2)`. Jeder Absender hebt nur `KEEP` = 6 Scans
    auf (alle Versionen): `PruneStale(from)` entfernt beim Empfänger die älteren (in `Seen` und beim Login),
    `Forget(key)` samt Download und Stücken. Anfrage nach einem Scan, den der Absender nicht mehr hat: `N|id`
    (höchstens einmal je Minute und Scan, `G.gone`; ältere Versionen ignorieren es). `Send` stellt Nachrichten ohne
    Stücknummer vor die Datenstücke (Platz 1 bleibt). Test: harness71.
    Fenster: Markierung „Lücke“/„für Rhythmus“, Fortschritt mit Restzeit; Tooltip der Fußzeile über
    `Market.GuildStatusLines` (nur einspaltige Zeilen: `AddDoubleLine` mit leerer linker Seite lief ineinander).
- **Item-Tooltip (ab 1.35, `Tooltip.lua`):** `TooltipDataProcessor.AddTooltipPostCall` (sonst `OnTooltipSetItem`)
  hängt Zeilen an GameTooltip und ItemRefTooltip, nicht in GoldFlips Fenster (`Ours`): „AH niedrigstes“
  (`Market.Index`, Alter aus `db.lastScanAt`, `h.t` oder Tagespreis), „AH Median“ (`Market.Prices.Usual`, Scans),
  „Im AH“, „Abverkauf“ (`core.SellTime`), „Händler“. Umschalt = ganzer Stapel (`C_Container.GetContainerItemInfo`).
  Schlüssel aus dem Link: `id:Stufe aus GetItemInfo:Zufallswert (8. Feld):0`, ohne Treffer `Index().byID`.
  Einstellung `tipPrices`. Test: harness68.
- **Neuester Scan = aktueller Preis (ab 1.35.3):** `Market.Index()` nimmt Billigstpreis und Menge (`live`) aus dem
  neuesten Scan. `ImportItems` (Guild.lua) merkt einen übernommenen Gildenscan, der neuer ist als `db.lastScanAt` und als
  der bisherige, in `Market.guildLatest = { t, from, realm, items[key] = { p, q } }` (nur im Speicher); dann gilt er statt
  `lastScan.MARKET` (Einträge mit `t`, `from`; Tooltip-Alter aus `m.t`). Ein neuerer eigener Scan gilt wieder. Jede
  Übernahme zählt `Market.priceVer` hoch, damit der Index die neuen Tagespreise sofort zeigt. Snipes und Deals bleiben
  beim eigenen Scan. Test: harness72.
- **Rezepte:** `L.CaptureRecipes` übernimmt nichts aus fremden Berufsfenstern (`L.IsForeignTradeSkill`:
  im Chat verlinkt, Gilde, NPC). Beim Login löst `L.PruneForeignRecipes` den Charakter von Rezepten aus
  Berufen, die er laut `L.PlayerProfessions` (Fertigkeiten-Liste) nicht hat; ist eine Gruppe zugeklappt,
  gilt die Liste als unsicher und nichts wird gelöscht. `Verhüttung` zählt als Bergbau.
- **Kassenbuch:** Art `USE` für selbst genutzte Käufe. `L.CheckEquipped` nimmt angezogene
  AH-Käufe aus dem Verkaufen-Bestand.

## Tests

Die Harnesses laden die echten Addon-Dateien gegen WoW-Stubs (`dev/tests/stubs.lua`). Du
brauchst dafür irgendein Lua 5.1 bis 5.4, unter Windows z. B. `winget install DEVCOM.Lua`.
Entwickelt wurde mit `texlua`.

```powershell
powershell -ExecutionPolicy Bypass -File dev\tests\run_tests.ps1
```
```bash
bash dev/tests/run_tests.sh
```

Einzeln aus `dev/tests` heraus: `lua harness44.lua ../../GoldFlip .`
(1. Argument Addon-Ordner, 2. Argument Testordner).

- **Laden in Tests:** Die Harnesses laden die Addon-Dateien in TOC-Reihenfolge über
  `for _, f in ipairs(tocFiles()) do ... end` bzw. `mainChunk(arg[1])` (Hauptdatei und alle Dateien
  danach, für Tests, die sie mehrfach laden), beides in `stubs.lua`. Neue Dateien in der TOC werden
  so automatisch mitgeladen. `harness3b` hat eigene Stubs und liest die TOC selbst.
- **Stub-Eigenheit:** Stub-Frames geben für **jedes unbekannte Feld eine Funktion** zurück.
  Zustand deshalb nicht als Feld auf Frames ablegen (`ui.foo`). Stattdessen lokale Upvalues
  oder `Market.foo` verwenden, und in Tests `rawget(frame, "feld")` nehmen.
- **Neu laden im Test:** `fire()` erreicht alle je erzeugten Frames, auch die einer früheren Sitzung
  (deren `PLAYER_LOGOUT` liefe zuerst). Tests, die mehrfach laden, leeren vorher `f.events` aller
  Frames (siehe `session()` in harness58).
- **Neue Features** bekommen einen neuen `harnessNN.lua`. Danach die Liste in beiden
  Run-Skripten erweitern; dort steht jeweils `4..72` (harness66: Preisverlauf nach Zeit gewichtet, harness67: Gilde komprimiert und
  Lücken füllen, harness68: Item-Tooltip, harness69: Twinks und Weiterladen, harness70: Warten, parallel, Mitlesen, harness71: Vormerken und veraltete Scans, harness72: neuester Scan für den aktuellen Preis).
- **Version im Test:** `harness43.lua` prüft die Versionsnummer, sie muss beim Hochzählen
  mitgeändert werden.
- **Render-Check (optional):** `lua render.lua <Addon> <tests> <tests>/render` schreibt
  HTML-Nachbauten der Tabs. `node shot.js UPGRADES SNIPES ...` macht daraus PNGs; dafür
  braucht es Playwright.
- **API-Vertragstest:** `harness33` erzeugt `dev/tests/api_fixture2/GoldFlip.lua`. Danach:
  `python GoldFlip-API/tests/test_contract.py dev/tests/api_fixture2/GoldFlip.lua`.
  Prüft das Schema, wenn `jsonschema` installiert ist.

## Neue Version veröffentlichen

1. Die Version an allen Stellen hochzählen:
   - `GoldFlip/GoldFlip.toc` (`## Version:`)
   - `GoldFlip_Rhythmus/GoldFlip_Rhythmus.toc`
   - oben einen neuen Eintrag in `GoldFlip/Changelog.lua`
   - `dev/tests/harness43.lua`
   - das Beispiel in `GoldFlip-API/README.md` und `GoldFlip-API/openapi.yaml` (`addonVersion`-Beispiel)
2. Die Tests laufen lassen.
3. Committen und pushen:
   `git add . ; git commit -m "GoldFlip X.Y.Z" ; git push`
4. Release auslösen:
   - entweder auf GitHub unter **Actions → Release → Run workflow** (liest die Version selbst
     aus der TOC und legt den Tag `vX.Y.Z` an)
   - oder einen Tag pushen: `git tag vX.Y.Z ; git push origin vX.Y.Z`. Passt der Tag nicht zur
     TOC, bricht der Workflow absichtlich ab.
5. Ergebnis: Release mit `GoldFlip-X.Y.Z-forever.zip`. WowUp zeigt allen das Update an.

## Verteilung

- Repo: `https://github.com/Aliarani/GoldFlip`, lokal unter `F:\GitHub\GoldFlip`. Das Repo
  liegt direkt in diesem Ordner, nicht in `F:\GitHub`.
- Die Freunde installieren über WowUp:
  1. Forever-Installation hinzufügen.
  2. **Get Addons → Install from URL** mit der Repo-Adresse.
- CurseForge kennt keine privaten Projekte und kommt deshalb nicht in Frage.
- **Release 1.29.0 ist erfolgreich gebaut** (Actions-Lauf #1, 29.11.2026).
- Der Import über WowUp funktioniert (getestet am 29.11.2026). Der Zip-Name passt.

## Offene Punkte / nicht verifiziert

- Ob WowUp private Repos lesen kann, ist unklar. Das Repo sollte vorerst öffentlich bleiben.
  Als Plan B gibt es die Idee eines PowerShell-Update-Skripts mit Token; es ist noch nicht
  gebaut.
- Ingame noch zu prüfen: Waffentempo (Tooltip-Zeile, Werte der Raten, Normalisierung auf
  Forever), Haupt-/Nebenhand-Zuordnung bei Schurken und `GetSpellHitModifier` für Caster.

## Verlauf

Die Versionsgeschichte steht in `GoldFlip/Changelog.lua` (wird im Spiel über den Knopf „Neu“
angezeigt).

Die größten Schritte zuletzt:
- **1.26:** Stat-Gewichte und Waffen laut Build.
- **1.27:** Zufallswerte, Top-Deals, Fortschrittsanzeige.
- **1.28:** aufgeräumte Leisten, Auctionator-Gegenprobe, Rating-Umrechnung, Minimap,
  Changelog.
- **1.29:** Export, REST-API und OpenAPI.
- **1.30:** Rhythmus neu: Uhrzeiten am selben Tag verglichen, Effekte statistisch geprüft.
