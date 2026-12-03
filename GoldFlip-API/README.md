# GoldFlip-API

REST-Schnittstelle für alle Daten, die das WoW-Addon **GoldFlip** ermittelt. Die vollständige
Beschreibung steht in `openapi.yaml` (OpenAPI 3.1). Der laufende Server liefert sie auch unter
`http://127.0.0.1:8765/openapi.yaml` aus, zum Beispiel für Swagger UI, Postman oder einen
Client-Generator.

## So kommen die Daten an

WoW-Addons können kein Netzwerk öffnen. Darum läuft das in drei Schritten:

1. **GoldFlip** sammelt alle Daten gegliedert in der gespeicherten Variable `GoldFlipExport`.
   Der Export ist standardmäßig aus, weil er die Datei etwa doppelt so groß macht. Einschalten
   kannst du ihn unter Einstellungen → Allgemein → Schnittstelle (dann bei jedem `/reload` und
   Ausloggen), einmalig reicht `/gf export`.
2. **WoW** schreibt die Variable in die Datei
   `WTF/Account/<Account>/SavedVariables/GoldFlip.lua`.
3. **Dieser Server** liest die Datei und lädt sie automatisch neu, sobald sie sich ändert.

Die Schnittstelle ist deshalb **nur lesend** und zeigt den Stand des letzten `/reload` bzw.
Logouts. Live im Spiel erreichen andere Addons dieselben Daten über die Lua-Schnittstelle
(siehe unten).

## Starten

Du brauchst nur Python 3.8 oder neuer, keine weiteren Pakete.

```bash
# WTF-Ordner angeben: die zuletzt geänderte GoldFlip.lua aller Accounts wird genommen
python goldflip_api.py --wtf "C:/Program Files (x86)/World of Warcraft/_classic_era_/WTF"

# oder direkt die Datei
python goldflip_api.py --file "C:/.../WTF/Account/MEINACCOUNT/SavedVariables/GoldFlip.lua"
```

| Option | Standard | Bedeutung |
|---|---|---|
| `--host` | `127.0.0.1` | Nur dieser PC. `0.0.0.0` öffnet die Schnittstelle fürs Netzwerk, dann bitte mit Token. |
| `--port` | `8765` | Port |
| `--token` | – | Bearer-Token für alle Pfade außer `/health`. Geht auch über die Umgebungsvariable `GOLDFLIP_API_TOKEN`. |
| `--cors` | – | `Access-Control-Allow-Origin`, z. B. `*` für ein eigenes Web-Dashboard |

## Gliederung

Alle Pfade beginnen mit `/api/v1`. Für `{realm}` steht der Realm-/Fraktions-Schlüssel
(URL-kodiert, z. B. `Ironforge%20-%20Alliance`) oder `current` für den zuletzt gespielten.

| Bereich | Pfade |
|---|---|
| System | `/health`, `/meta` |
| Realms | `/realms`, `/realms/{realm}` |
| Markt | `/realms/{realm}/market/items`, `.../market/items/{key}`, `.../market/last-scan` |
| Deals | `/realms/{realm}/deals`, `.../deals/{snipes, vendor, upgrades, crafting, sell, ownAuctions}` |
| Rhythmus | `/realms/{realm}/rhythm/patterns`, `.../rhythm/coverage` |
| Abverkauf | `/realms/{realm}/velocity` |
| Kassenbuch | `/realms/{realm}/ledger/transactions`, `.../ledger/stock` |
| Finanzen | `/realms/{realm}/finance/summary`, `.../finance/periods/{today, 7d, 30d, all}` |
| Log | `/realms/{realm}/log` |
| Charakter | `/realms/{realm}/character` |
| Handwerk | `/realms/{realm}/recipes` |
| Einstellungen | `/realms/{realm}/settings` |

Listen kommen als Seite zurück: `{ "total", "limit", "offset", "items": [...] }`. Die Größe
steuerst du mit `limit` (Standard 100, höchstens 5000) und `offset`. Viele Listen haben
zusätzlich Filter wie `search`, `minProfit`, `topOnly`, `kind`, `from`/`to` sowie `sort`
(Feldname, mit `-` absteigend).

Geld ist immer in Kupfer angegeben (1 Gold = 10000), Zeit in Unix-Sekunden.

## Beispiele

```bash
curl http://127.0.0.1:8765/api/v1/realms/current/deals/snipes?sort=-profit&limit=10
curl http://127.0.0.1:8765/api/v1/realms/current/deals/upgrades?topOnly=true
curl http://127.0.0.1:8765/api/v1/realms/current/market/items?search=arkanit
curl http://127.0.0.1:8765/api/v1/realms/current/finance/periods/7d
```

## Lua-Schnittstelle im Spiel (für andere Addons)

```lua
local api = GoldFlipAPI and GoldFlipAPI.v1
if api then
    print(api.Version())                 -- "1.35.1"
    for _, name in ipairs(api.Sections()) do print(name) end
    local deals = api.Get("deals")       -- gleiche Struktur wie im Export
    print(#deals.snipes .. " Snipes")
end
```

Abschnitte: `market`, `deals`, `rhythm`, `velocity`, `ledger`, `finance`, `log`,
`character`, `recipes`, `settings`.

## Test

```bash
python tests/test_contract.py ".../SavedVariables/GoldFlip.lua"
```

Der Test prüft, dass jeder Pfad aus `openapi.yaml` antwortet. Ist `jsonschema` installiert,
gleicht er die Antworten zusätzlich mit den Schemas ab. Außerdem prüft er Fehlerfälle und den
Token-Schutz.

## Hinweise

- **Exportformat:** Es ist versioniert (`schema: 1`). Neue Felder können dazukommen, deshalb
  erlauben die Schemas zusätzliche Felder.
- **Dateigröße:** Der Markt-Export enthält nur Items, die in den letzten 14 Tagen gescannt
  wurden, mit Tagespreisen dieser 14 Tage. Das hält die Datei und die Logout-Zeit klein.
- **Mehrere Realms:** Jeder Realm-/Fraktions-Bereich wird beim Ausloggen eines Charakters
  dort aktualisiert. Die anderen behalten ihren letzten Stand.
