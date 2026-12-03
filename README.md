# GoldFlip

**Auktionshaus-Addon für WoW: Forever** (Classic+, Stufe 60, deutscher Client).

GoldFlip scannt das Auktionshaus und zeigt dir, womit sich Gold verdienen lässt: Angebote weit unter
dem üblichen Preis, Items, die der Händler teurer ankauft, als sie im AH kosten, und günstige
Ausrüstung, die deinen Charakter wirklich besser macht.

## Was GoldFlip kann

| Tab | Was du siehst |
|---|---|
| **Snipes** | Angebote deutlich unter dem Median deiner früheren Scans. Gegengeprüft mit Auctionator (falls installiert), mit dem Rest des Angebots aus dem Komplett-Scan und mit dem Markttrend, damit ein gefallener Markt nicht als Schnäppchen erscheint. Fragliche Snipes (Wunschpreis eines Angebots, das liegen blieb; Variante viel teurer als die anderen; kaum Verkäufe) sind als „unsicher“ markiert, stehen hinten und lassen sich ausblenden. |
| **Vendor** | Items, die im AH billiger sind als beim Händler. Kaufen, verkaufen, fertig. |
| **Handwerk** | Lohnt sich das Herstellen mit Materialien aus dem AH? Auch für Rezepte, die du noch nicht gelernt hast. |
| **Upgrades** | Günstige Ausrüstung, bewertet mit Stat-Gewichten für jede Klasse und Spec (abgeglichen mit Wowhead und den BiS-Listen von wowtbc.gg). Berücksichtigt Treffer- und Expertise-Caps mit deinen echten Werten, Waffentempo, Waffenfertigkeit, Procs, Zufallswerte („… des Tigers“) und Verzauberungen, die beim Tausch verloren gehen. Die stärksten Schnäppchen je Platz werden als Top-Deal hervorgehoben. |
| **Verkaufen** | Dein Bestand aus dem Kassenbuch mit Preisvorschlag und geschätzter Zeit, bis die Ware weg ist. |
| **Log** | Alle gefundenen Deals der letzten Tage. |
| **Finanzen** | Einnahmen, Ausgaben, Gewinn pro Tag, Preisverläufe und der **Rhythmus**: zu welcher Uhrzeit und an welchem Wochentag Handwerkswaren und Verbrauchsgüter billig oder teuer sind. Verglichen wird am selben Tag, angezeigt werden nur Muster, die deutlich über der üblichen Preisschwankung liegen. |

Dazu:
- **Dauerscan** und **Komplett-Scan** (das ganze AH in einem Rutsch, alle 15 Minuten möglich).
- Einstellungen in übersichtlichen Seiten, Minimap-Knopf, Einführung hinter dem **?**-Knopf.
- Knopf **„Neu“** mit dem Änderungsprotokoll im Spiel.
- **Export** für eigene Auswertungen: Lua-API `GoldFlipAPI.v1` für andere Addons und ein kleiner
  REST-Server ([GoldFlip-API](GoldFlip-API/README.md), beschrieben in OpenAPI).

## Installation

### Mit WowUp (empfohlen, bekommt Updates automatisch)
1. In WowUp deine **WoW-Forever-Installation** hinzufügen.
2. **Get Addons → Install from URL** und diese Adresse eintragen:
   `https://github.com/Aliarani/GoldFlip`
3. Fertig. Neue Versionen zeigt WowUp an, samt Änderungen.

### Von Hand
1. Unter [Releases](https://github.com/Aliarani/GoldFlip/releases) die neueste Datei
   `GoldFlip-X.Y.Z-forever.zip` herunterladen.
2. Entpacken nach `World of Warcraft\_forever_\Interface\AddOns\`.
   Es entstehen zwei Ordner: **GoldFlip** und **GoldFlip_Rhythmus**.

`GoldFlip_Rhythmus` ist ein kleines Begleit-Addon. Es sorgt nur dafür, dass die Rhythmus-Daten in
einer eigenen Datei liegen und bei Updates sicher erhalten bleiben. Bitte beide Ordner aktivieren.

## Benutzung

Öffne das Auktionshaus und klicke auf **Markt scannen**. Alles Weitere geht per Maus:
Klick auf eine Zeile sucht das Item im AH, Rechtsklick blendet es aus, Strg+Klick setzt es auf die
Merkliste.

| Befehl | Wirkung |
|---|---|
| `/gf` | Fenster öffnen oder schließen |
| `/gf scan` | Markt scannen |
| `/gf upgrades` | Upgrades suchen |
| `/gf config` | Einstellungen |
| `/gf tutorial` | Einführung |
| `/gf minimap` | Minimap-Knopf zurückholen |
| `/gf export` | Export für den REST-Server einmalig vorbereiten (wird bei `/reload` oder Logout geschrieben) |
| `/gf daten` | Datenstand und Diagnose |

**Tipp für den Rhythmus:** An einem Tag zu zwei Uhrzeiten scannen (z. B. mittags und abends).
Nach zwei solchen Tagen gibt es erste Tendenzen, ab drei Tagen geprüfte Muster.

## Hinweise

- Gemacht für **WoW: Forever** mit deutschem Client und moderner AH-Oberfläche.
- Daten werden pro Realm und Fraktion getrennt gespeichert.
- Stat-Gewichte sind Schätzungen nach Guides und Simulationen. Set-Boni und die meisten
  Benutzen-Effekte von Schmuckstücken werden noch nicht bewertet.

## Für andere Addons: `GoldFlipAPI.v1`

GoldFlip stellt seine Daten anderen Addons und Makros live zur Verfügung, ohne Server und ohne Datei.
`item` ist eine Item-ID, ein Item-Link oder ein GoldFlip-Schlüssel (`"ID:Stufe:Suffix:0"`). Alle Beträge
in Kupfer. Ohne Daten liefern die Abfragen `nil`.

```lua
local api = GoldFlipAPI and GoldFlipAPI.v1

api.GetPrice(item)
-- { itemID, key, price, quantity, live, median, samples, salesPerDay }

api.GetDeal(item)
-- { snipe = {...}, vendor = {...}, upgrade = {...} }, je mit price, target, profit, quantity (nur was zutrifft)
--   Snipes zusätzlich unsure und doubts: "family" (Variante viel teurer als die anderen), "stale" (üblicher
--   Preis = Angebot, das liegen blieb), "nosales" (kaum Verkäufe)

api.GetSellSuggestion(item, unitCost)   -- unitCost (Einkaufspreis) ist optional
-- { price, reason ("undercut" | "marketLow" | "median" | "floor"), note, deposit, ahCut,
--   salesPerDay, profit, bestTime, bestPct }

api.GetRhythm(item)
-- { cheapAt, cheapPct, expensiveAt, expensivePct, spreadPct, nowPct, preliminary, hourDays, weekdayWeeks }

api.GetUpgrade(itemLink)
-- { score, usable, own, equipped, gain, gainPct, slot, hand, caps, effectLost, unsure, loading,
--   class, spec, profile }: gerechnet wie im Upgrades-Tab (Klasse/Spec/Spielweise dort). usable = die
--   Klasse kann es tragen und die Stufe reicht. Platz (Ring 1/2, Haupt-/Nebenhand) mit Obergrenzen
--   gewählt, caps nennt sie ({ stat, current, target, item, useful }). Ist dort eine andere Klasse als
--   deine gewählt (own = false), gibt es nur score, keinen Vergleich. loading = getragene Items noch
--   nicht geladen, später nochmal fragen.

api.RegisterCallback(function(event, mode, kind)
  -- event "SCAN_FINISHED", mode "market" | "upgrade", kind "browse" | "replicate"
end)
api.UnregisterCallback(fn)

-- ganze Bereiche wie im Export:
api.Sections()   -- { "character", "deals", "finance", ... }
api.Get("deals")
api.Version(); api.Meta()
```

Beispiel als Makro: `/run local p = GoldFlipAPI.v1.GetPrice(12359) print(p and p.median)`

## Entwicklung

Tests laufen gegen WoW-Stubs mit einem beliebigen Lua 5.1 bis 5.4:

```powershell
powershell -ExecutionPolicy Bypass -File dev\tests\run_tests.ps1
```

Ein neues Release entsteht, wenn ein Tag `vX.Y.Z` gepusht wird. Der Workflow baut das Zip und übernimmt
den passenden Eintrag aus `GoldFlip/Changelog.lua` als Release-Text, den WowUp beim Update anzeigt.
