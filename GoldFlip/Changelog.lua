-- GoldFlip: Änderungsprotokoll (neueste Version zuerst). Wird im Fenster über den
-- Knopf "Neu" oben rechts angezeigt.
local _, ns = ...

ns.CHANGELOG = {
    { version = "1.35.3", items = {
        "Niedrigster Preis und Menge im AH kommen jetzt immer aus dem neuesten Scan. Ist ein übernommener Gildenscan "
            .. "neuer als dein eigener, gilt er (Tooltip, Verkaufen, Handwerk, Merkliste, Unterboten-Prüfung), das Alter im Tooltip ist das des "
            .. "Gildenscans. Scannst du danach selbst, gilt wieder dein Scan.",
        "Preise aus Gildenscans erscheinen sofort nach der Übernahme, nicht erst nach deinem nächsten eigenen Scan.",
    } },
    { version = "1.35.2", items = {
        "Gilde: Je Gildenmitglied nur noch eine Anfrage zur selben Zeit (es sendet ohnehin einen Scan nach dem "
            .. "anderen). Weitere Scans von ihm, angeklickt oder vom letzten Mal angefangen, stehen als \"vorgemerkt\" "
            .. "in der Liste und kommen von selbst dran, sobald es frei ist.",
        "Gilde: Jedes Mitglied hebt nur seine 6 neuesten Scans auf. Ältere verschwinden jetzt aus der Liste, statt "
            .. "ewig auf \"angefragt\" zu stehen; wer 1.35.2 hat, antwortet außerdem \"nicht mehr da\".",
        "Gilde: Ankündigungen und Antworten warten beim Absender nicht mehr hinter einem ganzen Scan.",
        "Gilde: Scans, die neuer sind als deine Daten, holt GoldFlip auch dann automatisch, wenn sie schon vor dem "
            .. "Login bekannt waren (je Mitglied höchstens einer alle 15 Minuten).",
    } },
    { version = "1.35.1", items = {
        "Gilde: Twinks desselben Accounts bieten dieselben Scans an. GoldFlip erkennt das jetzt und übernimmt einen "
            .. "Scan nicht mehr doppelt. Bricht ein Download ab, weil der Absender ausloggt oder nicht mehr antwortet, "
            .. "bleiben die Stücke eine halbe Stunde aufgehoben; meldet sich er oder ein Twink, geht es dort weiter, wo "
            .. "es aufgehört hat. Funktioniert auch mit Gildenmitgliedern auf 1.34 und 1.35.0.",
        "Gilde: Ein Gildenmitglied sendet einen Scan nach dem anderen. Wer dahinter wartet, gibt nicht mehr nach "
            .. "anderthalb Minuten auf (danach lud der Scan bisher im langsamen alten Format), sondern wartet, bis er "
            .. "dran ist. Das Fenster zeigt dann \"wartet\".",
        "Gilde: Von verschiedenen Gildenmitgliedern lädt GoldFlip jetzt gleichzeitig (bis zu drei), beim Lückenfüllen "
            .. "und beim automatischen Holen. Das geht deutlich schneller, weil jedes Mitglied sein eigenes Sendetempo hat.",
        "Gilde: Mitlesen. Die Daten eines Scans gehen an die ganze Gilde. Holt jemand anderes gerade einen Scan, der "
            .. "dir eine Lücke füllt oder neuer ist als deine Daten, liest GoldFlip einfach mit und fragt danach nur "
            .. "nach dem Anfang, den es verpasst hat. Das spart viel Zeit, wenn mehrere in der Gilde GoldFlip nutzen.",
        "Gilde: Ein Abbruch ohne Antwort stellt einen komprimierten Scan nicht mehr auf das langsame alte Format um, "
            .. "wenn schon Stücke angekommen waren.",
    } },
    { version = "1.35.0", items = {
        "Preise im Item-Tooltip wie bei Auctionator: Jeder Item-Tooltip (Taschen, Bank, Auktionshaus, Chat-Links) zeigt "
            .. "das niedrigste Angebot im AH mit dem Alter des Scans, den Median aus deinen Scans, die Menge im AH, den "
            .. "Abverkauf pro Tag und den Händlerpreis. Mit gedrückter Umschalttaste gelten die Preise für den ganzen Stapel. "
            .. "Abschaltbar unter Einstellungen, Fenster und Suche.",
        "Gilde: Scans gehen jetzt etwa viermal so schnell über die Leitung. GoldFlip schreibt sie spaltenweise und lässt "
            .. "sie vom Spiel komprimieren; ein großer Scan (35.000 Items) braucht etwa 8 statt 30 Minuten. Beim Einloggen "
            .. "prüft GoldFlip einmal, ob der Gildenkanal die Daten unverändert überträgt, sonst geht es wie bisher. Ältere "
            .. "Versionen bekommen die Scans weiter im alten Format.",
        "Gilde: Lücken füllen. GoldFlip holt nach und nach ältere Gildenscans aus Stunden, in denen du noch keine Daten "
            .. "hast, und aus Uhrzeiten, die für den Rhythmus noch Tage brauchen. Immer nur einer zur selben Zeit, im "
            .. "Hintergrund. Das Fenster der Gildenscans markiert passende Scans als \"Lücke\" oder \"für Rhythmus\" und "
            .. "zeigt beim Laden die Restzeit. Abschaltbar unter Einstellungen, Gilde.",
        "Gilde: Ein empfangener Scan wird in kleinen Häppchen übernommen statt am Stück. Das Spiel ruckelt dabei nicht "
            .. "mehr. Kommt ein Scan beschädigt an, wird er nicht übernommen und im Chat gemeldet.",
        "Gilde: Der Tooltip über \"Gilde\" in der Fußzeile ist wieder lesbar (eine Angabe je Zeile) und zeigt, was "
            .. "gerade lädt und wie viele Lücken die Gilde noch füllen kann.",
        "Rhythmus: Uhrzeiten mit 2 Tagen bekommen in der Scan-Abdeckung einen hellgrünen Streifen (Tendenz). Grün "
            .. "bleibt für geprüfte Uhrzeiten (3 Tage). So passt die Anzeige zum grünen OK bei \"Erste Tendenzen möglich\".",
        "Beim Wechsel des Reiters wird die Suche oben geleert, weil sich der Zusammenhang ändert.",
        "Snipes: Fragliche Snipes sind jetzt orange als \"unsicher\" markiert. Unsicher heißt: Der übliche Preis "
            .. "stammt von einem einzelnen Angebot, das über viele Scans liegen blieb (zu diesem Preis kauft offenbar "
            .. "niemand), andere Varianten desselben Items (z. B. \"der Eule\" statt \"des Affen\") sind viel billiger, "
            .. "oder das Item verkauft sich laut deinen Scans kaum. Die Gründe stehen im Tooltip.",
        "Unsichere Snipes stehen am Ende der Liste und melden keinen \"Großer Deal!\" mehr. Der Knopf \"Nur sichere\" "
            .. "rechts neben der Seltenheit blendet sie ganz aus.",
        "Fehler behoben: \"Mindest-Abverkauf pro Tag\" ließ Items ohne Abverkauf-Daten durch. Bei einem hohen Wert "
            .. "blieben dadurch fast nur Ladenhüter übrig. Jetzt blendet der Regler sie ebenfalls aus. Ausrüstung "
            .. "verkauft sich selten mehr als 1-2 Stück am Tag.",
        "Log: Beim Kürzen auf 300 Einträge gehen unsichere Snipes zuerst, damit ihre Wunschpreise nicht alles "
            .. "andere verdrängen.",
        "Filter ohne Treffer zeigen \"Kein Treffer mit den gewählten Filtern\" statt einer leeren Suche.",
        "Schnittstelle: GetDeal und der Export nennen bei Snipes unsure und die Gründe (doubts).",
        "Üblicher Preis (Median): Scans kurz hintereinander zählen nur anteilig. Ein Wert zählt voll, wenn bis zum "
            .. "nächsten Scan des Items 3 Stunden vergehen, nach 1 Stunde ein Drittel. Fünf Hand-Scans in zehn Minuten "
            .. "bestimmen so nicht mehr den halben Median, und der Dauerscan schreibt jede Runde mit (bisher nur alle 30 "
            .. "Minuten). Der neueste Wert zählt immer voll, der Trend bleibt aktuell.",
        "Ist der Verlauf voll, werden Scans kurz hintereinander zusammengelegt, statt alte Werte zu verdrängen. Der "
            .. "Verlauf reicht so etwa 3 Stunden je gemerktem Scan zurück.",
        "Scans aus der Gilde zählen jetzt auch dann im Preisverlauf, wenn sie kurz vor deinem eigenen Scan liegen "
            .. "(bisher nur, wenn sie neuer waren).",
        "Ausrüstung: Dasselbe Angebot, das in mehreren Scans hintereinander das billigste ist, zählt beim üblichen "
            .. "Preis nur einmal. Ein liegengebliebener Wunschpreis wird so nicht mehr zum üblichen Preis.",
        "\"Benötigte frühere Scans\" zählt die Scans gewichtet. Bis ein Item als verlässlich gilt, braucht es also "
            .. "Scans über mehrere Stunden.",
        "Handwerk rechnet mit dem niedrigeren von üblichem und aktuellem Preis des Produkts. Ein einzelnes teures "
            .. "Angebot macht ein Rezept nicht mehr lohnend. Der Tooltip nennt beide Preise.",
        "Verkaufen, Merkliste und die Schnittstelle (GetPrice, Export) nutzen denselben üblichen Preis.",
    } },
    { version = "1.34.1", items = {
        "Fehler behoben: Der Minimap-Knopf zeigte kein Symbol. Er ist jetzt wie die Knöpfe anderer Addons "
            .. "(LibDBIcon) aufgebaut und zeigt wieder die Goldmünze.",
    } },
    { version = "1.34.0", items = {
        "Neu (Test): Scans mit der Gilde teilen. Wer in der Gilde GoldFlip hat, bekommt eure kompletten "
            .. "Scans (alle Items) und füllt damit Preisverlauf, Median und Rhythmus. Ein großer Scan braucht beim "
            .. "Übertragen ein paar Minuten.",
        "Neue Scans aus der Gilde werden automatisch geholt, ältere im Fenster \"Scans aus der Gilde\" "
            .. "(/gf gilde oder Einstellungen > Allgemein > Gilde).",
        "In der Scan-Abdeckung markiert ein violetter Punkt Stunden mit Daten aus der Gilde.",
        "Fußzeile: \"Gilde: 19:42 von Bob erhalten\" bzw. \"an Bob gesendet\" zeigt den letzten Austausch; "
            .. "ein Klick öffnet die Scans aus der Gilde.",
        "Schneller: Am Ende eines großen Scans ruckelt das Spiel nicht mehr. Die Auswertung läuft in kleinen "
            .. "Häppchen; beim Ausloggen oder vor dem nächsten Scan wird sie sofort fertig gespeichert.",
        "Der Export für die REST-Schnittstelle ist jetzt standardmäßig aus. Er machte die gespeicherte Datei etwa "
            .. "doppelt so groß und das Ausloggen langsamer. Bei Bedarf: Einstellungen > Allgemein > Schnittstelle "
            .. "oder einmalig /gf export.",
        "Weniger Ruckeln beim Scannen: Der Komplett-Scan verarbeitet höchstens etwa 8 ms je Bild, der Zwischenstand "
            .. "während eines normalen Scans entfällt, sobald er selbst ruckeln würde, und das Scan-Ende verteilt sich "
            .. "auf mehrere Bilder.",
        "Gilde: Wer ausloggt, verschwindet aus der Liste (ein laufender Download wird abgebrochen). Alle 15 Minuten "
            .. "fragt GoldFlip die Gilde nach neuen Scans.",
        "Kein Flackern mehr in den Listen nach einem großen Scan: Gleich gute Einträge behalten ihre Reihenfolge, "
            .. "und neu gezeichnet wird nur, wenn ein angezeigtes Item seine Daten bekommt.",
        "Fehler behoben: Im Export fehlten Handwerk, Verkaufen und eigene Auktionen.",
        "Upgrades: Bei Ringen, Schmuck und Einhandwaffen (Haupt- oder Nebenhand) wählt GoldFlip den Platz jetzt "
            .. "erst, nachdem Treffer und Verteidigung über dem Ziel abgezogen sind. Ein Ring mit verschwendetem "
            .. "Treffer wird dadurch richtig als der schwächere erkannt; vorher fielen solche Upgrades weg.",
        "Schnittstelle: GoldFlipAPI.v1.GetUpgrade rechnet jetzt genau wie der Upgrades-Reiter (Obergrenzen, "
            .. "Nebenhand, Effekte) und meldet zusätzlich, ob das Item tragbar ist.",
        "Fehler behoben: Beim ersten Öffnen der Einstellungen meldeten die Regler Lua-Fehler "
            .. "(\"attempt to compare nil with number\", sichtbar z. B. mit BugSack).",
    } },
    { version = "1.33.0", items = {
        "Vendor-Flips: neuer Regler \"Vendor-Flips anzeigen ab\" (Einstellungen > Flips) mit feinen Schritten: "
            .. "1-99 Kupfer, 1-99 Silber, dann Gold. Mit - und + oder dem Mausrad genau einstellen.",
        "Schnittstelle für andere Addons erweitert: GoldFlipAPI.v1.GetPrice, GetDeal, GetSellSuggestion, "
            .. "GetRhythm und GetUpgrade liefern gezielt Werte für ein Item, RegisterCallback meldet fertige Scans.",
    } },
    { version = "1.32.0", items = {
        "Upgrades erkennen jetzt selbst, ob du levelst oder im Endgame bist: GoldFlip merkt sich die Stufe der "
            .. "Gegner, gegen die du kämpfst, und rechnet danach, bis wohin Treffer und Verteidigung voll zählen.",
        "Gegen grüne Gegner zählt Treffer nur bis etwa 4,4 %, gegen gleichstufige bis 5 %, gegen Bosse wie bisher "
            .. "bis 8 % (Zauber 17 %). Kämpfst du gemischt, liegt das Ziel dazwischen.",
        "Anzeige rechts neben der Spielweise (z. B. \"Leveln: grün\"); der Tooltip zeigt, wie sich deine Kämpfe "
            .. "verteilen. Ältere Kämpfe zählen mit der Zeit weniger.",
        "Das Verteidigungs-Ziel richtet sich nach deiner Stufe und deinen Gegnern statt fest 440.",
    } },
    { version = "1.31.0", items = {
        "Stat-Gewichte überarbeitet nach den WoW-Forever-Guides von Wowhead und den BiS-Listen von wowtbc.gg "
            .. "(alle 31 Specs nachgerechnet).",
        "Krit zählt für physische DPS (Jäger, Schurken, Krieger, Katze) rund 40 % mehr.",
        "Zauberdurchschlag zählt jetzt für Magier, Hexer, Elementar, Eule und Schatten (wie Zaubermacht).",
        "Schutz-Paladin: Treffer, Expertise, Krit und Tempo nach den Wowhead-Umrechnungen "
            .. "(1 % Treffer = 21 Zaubermacht), in allen drei Spielweisen.",
        "Schutz-Krieger: Treffer und Expertise zählen deutlich mehr (Bedrohung). Vergelter: komplette "
            .. "Wowhead-Umrechnung.",
        "Waffenfertigkeit zählt für Krieger, Vergelter und Schurken; Meucheln und Kampf werten jetzt Expertise.",
        "Hexer: Ausdauer und Intelligenz zählen weniger.",
        "Heiler: Bei Heil-Items zählt nur noch die Heilung, nicht der zusätzliche Schadensanteil. "
            .. "\"Schaden und Heilung\" zählt voll wie Heilung.",
        "Die Änderungen jeder Version stehen jetzt auch in WowUp beim Update.",
    } },
    { version = "1.30.3", items = {
        "Upgrades: Procs mit dem Text \"Trefferchance: ... 75 Punkt(e) Schaden\" (z. B. Hanzo-Schwert) werden jetzt "
            .. "erkannt und eingerechnet.",
        "Handwerk: Ein im Chat verlinkter Beruf (ebenso Gilden- oder NPC-Berufsfenster) wird nicht mehr als "
            .. "eigener übernommen.",
        "Rezepte, die so früher übernommen wurden, werden beim Einloggen von Charakteren entfernt, die den "
            .. "Beruf gar nicht haben.",
    } },
    { version = "1.30.2", items = {
        "Finanzen: Beim Umschalten vom Rhythmus auf die Übersicht blieben Scan-Abdeckung bzw. Diagramme "
            .. "dahinter sichtbar. Behoben.",
    } },
    { version = "1.30.1", items = {
        "Rhythmus schneller: Nach 2 Tagen mit Scans zu 2 Uhrzeiten erscheint eine erste Tendenz (orange "
            .. "markiert), ab 3 Tagen ist sie geprüft und wird mit jedem Tag genauer.",
        "Eine Tendenz braucht an allen Tagen dieselbe Richtung und mindestens 5 % Unterschied. Für Snipes "
            .. "zählen weiterhin nur geprüfte Muster.",
        "Wochentage: erste Tendenz nach etwa einer Woche, geprüft nach etwa zwei.",
    } },
    { version = "1.30.0", items = {
        "Rhythmus neu berechnet: Uhrzeiten werden nur noch am selben Tag verglichen. Ein teurer Samstag "
            .. "erscheint so nicht mehr als \"13 Uhr ist teuer\". Wochentage werden mit der Woche davor verglichen.",
        "Ein Muster erscheint erst, wenn der Unterschied deutlich größer ist als die übliche Preisschwankung. "
            .. "Keine vorläufigen Muster mehr mit Zufallswerten wie -50 % / +50 %.",
        "Dafür: an einem Tag zu 2 Uhrzeiten scannen (z. B. mittags und abends), und das an 3 Tagen. "
            .. "Die Scan-Abdeckung zeigt, was heute schon gescannt ist und was noch fehlt.",
        "Die alten Rhythmus-Daten passen nicht zum neuen Modell und sind gesichert; die Scan-Abdeckung bleibt.",
        "Snipes: Markt-Trend und Rhythmus wirken jetzt zusammen statt gegeneinander.",
    } },
    { version = "1.29.6", items = {
        "Rhythmus: Messungen aus älteren Versionen gingen beim nächsten Scan verloren, sodass z. B. zwei Tage "
            .. "um 19 Uhr nur als einer zählten. Behoben; vorhandene Daten werden beim Einloggen einmalig repariert.",
    } },
    { version = "1.29.5", items = {
        "Snipes: Ist der Markt gefallen (die letzten 3 Scans waren billiger als der Median), wird mit dem "
            .. "neuen Preis gerechnet statt mit dem alten Median. Der Tooltip zeigt \"Letzte 3 Scans\".",
        "Snipes: Die Auctionator-Gegenprobe greift schon ab dem doppelten Preis, das übrige Angebot aus dem "
            .. "Komplett-Scan gilt 6 Stunden als Obergrenze.",
        "Rhythmus: Ein angehaltener Scan (Klick auf eine Zeile, Suche über Auctionator) zählt jetzt auch für "
            .. "die Items, nicht nur für die Abdeckung.",
        "Rhythmus: Ist die Liste leer, steht dort der konkrete Grund (erst eine Uhrzeit, verschiedene Items "
            .. "oder kein Preisunterschied). Das grüne OK kommt erst, wenn ein Item selbst genug Daten hat.",
    } },
    { version = "1.29.4", items = {
        "Scan-Abdeckung lesbarer: Ein rotes Kästchen mit X heißt \"noch zu wenig Daten\", ein grünes \"OK\" heißt "
            .. "\"genug für ein Muster\". Mit der Maus darauf steht, welche Zeiten noch fehlen.",
        "Vorschläge zum Nachscannen bevorzugen Zeiten tagsüber und nah an deinem letzten Scan, nicht mehr die Nacht.",
        "Wochentage werden nur noch gelb markiert, wenn du an ihnen auch gescannt hast.",
    } },
    { version = "1.29.3", items = {
        "Schadens-Procs (z. B. \"Chance, ... 64 bis 90 Feuerschaden\") werden jetzt grob eingerechnet: "
            .. "Durchschnittsschaden bei etwa 1,5 Auslösungen pro Minute. Solche Upgrades sind nicht mehr unsicher.",
        "Andere Effekte (Heilung, Benutzen, Procs ohne Schadenszahl) bleiben unbewertet und mit \"?\" markiert.",
        "Rhythmus nach deinen Spielzeiten: Die Scan-Abdeckung zeigt, welche Uhrzeiten (grüner Streifen) und "
            .. "Wochentage schon zählen, und schlägt nur Zeiten vor, zu denen du schon online warst, statt "
            .. "\"am meisten fehlt morgens\".",
        "Wochentage: Hinweis, dass ein Scan pro Tag reicht, egal zu welcher Uhrzeit.",
        "Rhythmus: Ein Scan kurz nach Mitternacht zählte fälschlich als eigener Tag; jetzt gilt das Datum "
            .. "nach Ortszeit.",
    } },
    { version = "1.29.2", items = {
        "Effekte wie \"Anlegen: Chance, ...\", \"Chance bei Treffer\" oder \"Benutzen\" stecken nicht in der Wertung. "
            .. "Hat dein getragenes Item so einen Effekt, ist das Upgrade jetzt mit \"?\" markiert, wird kein "
            .. "Top-Deal und der Tooltip nennt den Effekt.",
        "Schutz-Paladin: Die schnelle Haupthand zählt deutlich weniger (Wert 15 statt 50), damit das Tempo "
            .. "nicht allein entscheidet.",
    } },
    { version = "1.29.1", items = {
        "Waffentempo zählt bei Upgrades: Waffen-Krieger, Vergeltung, Verstärkung und Jäger bevorzugen langsame "
            .. "Waffen, Schutz-Krieger und Schutz-Paladin eine schnelle Haupthand, Schurken eine schnelle Nebenhand "
            .. "(Gifte). Die Höhe richtet sich nach deiner Angriffskraft.",
        "Einhandwaffen werden bei Beidhändigkeit für Haupt- und Nebenhand geprüft; der Tooltip zeigt, welche Hand "
            .. "sie ersetzen.",
        "Expertise wird richtig umgerechnet (10 Wertung = 1 %) statt zehnfach gezählt.",
        "Waffenfertigkeit (z. B. \"Schwerter +1\") wird erkannt und zählt nur für Waffenarten deines Builds.",
        "Caster haben jetzt den Zauber-Treffer-Cap von 17 %; darüber zählt Treffer kaum noch.",
    } },
    { version = "1.29.0", items = {
        "Schnittstelle: Alle ermittelten Daten werden gegliedert exportiert (Markt, Deals, Rhythmus, Abverkauf, "
            .. "Kassenbuch, Finanzen, Log, Charakter, Rezepte, Einstellungen).",
        "Neuer GoldFlip-API-Server (Ordner GoldFlip-API) stellt den Export als REST-Schnittstelle bereit, "
            .. "beschrieben in openapi.yaml.",
        "Andere Addons erreichen die Daten live über GoldFlipAPI.v1.Get(\"deals\") usw.",
        "Neuer Befehl /gf export; Schalter unter Einstellungen > Allgemein > Schnittstelle.",
    } },
    { version = "1.28.6", items = {
        "Neuer Knopf \"Neu\" oben rechts: zeigt dieses Änderungsprotokoll. Er leuchtet, solange du die "
            .. "neuesten Änderungen noch nicht angesehen hast.",
    } },
    { version = "1.28.5", items = {
        "Minimap-Knopf: wird einmalig eingeblendet und auf die Standardposition gesetzt; kaputte Positionen werden abgefangen.",
        "Meldet sich bei Minimap-Sammlern (LibDBIcon) und im Addon-Menü der Minimap an, falls vorhanden.",
        "Neuer Befehl /gf minimap holt den Knopf jederzeit zurück.",
    } },
    { version = "1.28.4", items = {
        "Prozent-Boni, die der Client als Wertung meldet (z. B. 14 Krit-Wertung = 1 %), werden richtig in Prozent umgerechnet.",
    } },
    { version = "1.28.3", items = {
        "Kategorie-Knöpfe in Snipes/Vendor werden so breit wie ihr Inhalt, große Zahlen werden nicht mehr abgeschnitten.",
    } },
    { version = "1.28.2", items = {
        "Snipes und Vendor bekommen dasselbe aufgeräumte Raster wie der Upgrades-Tab (Beschriftungen links, \"Alle\" vorn).",
    } },
    { version = "1.28.1", items = {
        "Snipes: Gegenprobe mit Auctionator. Wirkt der Median unrealistisch hoch (lange nur ein überteuertes Angebot), "
            .. "wird mit dem Auctionator-Preis gerechnet.",
        "Tooltip zeigt den Auctionator-Preis.",
    } },
    { version = "1.28.0", items = {
        "Upgrades-Leiste neu geordnet: Charakter, Spielweise und Filter in einem sauberen Raster.",
    } },
    { version = "1.27.8", items = {
        "Fußzeile zweizeilig: Fortschritt der Zufallswerte bekommt eine eigene Zeile.",
    } },
    { version = "1.27.7", items = {
        "Top-Deals stehen immer oben, egal wie sortiert ist (abschaltbar).",
        "Neuer Knopf \"Nur Top-Deals\" im Upgrades-Tab.",
    } },
    { version = "1.27.6", items = {
        "Fortschrittsanzeige mit Kreisel: \"Zufallswerte prüfen: 13 von 40\", danach \"x echt, y geschätzt\".",
    } },
    { version = "1.27.5", items = {
        "Geschätzte Zufallswerte werden im Hintergrund per Auktionssuche durch echte Werte ersetzt.",
    } },
    { version = "1.27.4", items = {
        "Getragene Items, deren Daten noch nicht geladen sind, zählen nicht mehr als \"ohne Werte\" (\"Getragen 0.0\").",
    } },
    { version = "1.27.3", items = {
        "Verzauberungen getragener Items werden eingerechnet, weil sie beim Tausch verloren gehen.",
    } },
    { version = "1.27.2", items = {
        "Top-Deal: je Platz nur das stärkste Schnäppchen.",
        "Echte Links werden auch im neuen Auktionsfenster mitgelesen.",
    } },
    { version = "1.27.1", items = {
        "Top-Deals: starke Upgrades fast zum Händlerpreis werden golden hervorgehoben (abschaltbar).",
    } },
    { version = "1.27.0", items = {
        "Zufallswerte (\"... des Tigers\"): echte Werte über gelernte Links (Komplett-Scan, Auktionsfenster), "
            .. "Tooltip, sonst Schätzung aus dem Namen.",
    } },
    { version = "1.26.x", items = {
        "Stat-Gewichte für alle Specs nach den Forever-Guides (Icy Veins, Warcraft Tavern), abgeglichen mit den "
            .. "BiS-Listen von wowtbc.gg; neue Builds Shockadin und Überleben (Nahkampf).",
        "Waffen laut Build (z. B. Schutz-Paladin: Einhand + Schild), abschaltbar.",
        "Ringe/Schmuck: Vergleich mit beiden Plätzen, Hinweis bei Effekt-Schmuck.",
        "Obergrenzen mit deinen echten Werten (Treffer 8 %, Verteidigung 440), eigene Profile für Schutz-Paladin.",
        "\"Charakter insgesamt\" im Tooltip als realistische Verbesserung.",
        "Angezogene AH-Käufe verlassen den Verkaufen-Bestand automatisch; Rechtsklick = selbst genutzt.",
        "Rhythmus: Ausreißer gefiltert, Muster erst nach Messungen an mehreren Tagen; klarere Spalten.",
        "Abverkauf: robuste Schätzung über Messfenster und Median.",
        "Dauerscan färbt die Rhythmus-Kacheln jetzt zuverlässig.",
    } },
    { version = "1.25.0", items = {
        "Einstellungen neu gestaltet: Seiten, Karten, Stufenregler mit -/+ und Voreinstellungen.",
    } },
    { version = "1.24.0", items = {
        "Tabs passen sich dem Inhalt an, Itemlevel-Spalte und Seltenheitsfilter bei Upgrades.",
    } },
    { version = "1.23.0", items = {
        "Knöpfe sauber ausgerichtet; ungelernte Rezepte, die beim Händler oder im AH Gewinn bringen.",
    } },
    { version = "1.21 – 1.22", items = {
        "Einführung (Tutorial) hinter dem ?-Knopf.",
        "Rezeptsuche im Handwerk-Tab: lohnt sich das Herstellen mit Materialien aus dem AH?",
    } },
    { version = "1.20.x", items = {
        "Items mit Zufallswerten werden im Auktionshaus direkt gefunden.",
        "Kategorie-Filter für Snipes und Vendor; flüssigere Regler.",
    } },
    { version = "1.19.x", items = {
        "Weniger Ruckler beim Scannen (virtuelle Liste, Zwischenspeicher).",
        "Fehlerschutz beim Scan-Ende, /gf daten zur Diagnose.",
    } },
    { version = "1.18.x", items = {
        "Klick auf eine Zeile pausiert den Scan statt ihn zu löschen; \"Leeren\" als eigener Knopf.",
        "Abdeckung/Rhythmus wird bei jedem Scan aufgezeichnet; Datenverlust durch leeren Realmnamen behoben.",
    } },
    { version = "1.17.x", items = {
        "Rhythmus-Daten in eigener Datei (GoldFlip_Rhythmus), bleiben bei Updates erhalten.",
        "Gekaufte Mengen werden richtig gezählt.",
    } },
    { version = "1.16.0", items = {
        "Dauerscan und Komplett-Scan mit Live-Vorschau.",
    } },
    { version = "1.0 – 1.15", items = {
        "Grundfunktionen: Snipes, Vendor-Flips, Upgrades, Handwerk, Verkaufen, Log und Finanzen.",
    } },
}
