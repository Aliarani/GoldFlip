#!/usr/bin/env python3
"""GoldFlip-API-Server: stellt die Daten des WoW-Addons GoldFlip als REST-Schnittstelle bereit.

WoW-Addons können kein Netzwerk öffnen. GoldFlip schreibt darum einen gegliederten Export in
die gespeicherte Variable ``GoldFlipExport`` (Datei ``WTF/Account/<Account>/SavedVariables/
GoldFlip.lua``). Das Spiel schreibt diese Datei bei ``/reload`` und beim Ausloggen. Dieser
Server liest sie, merkt Änderungen automatisch und beantwortet die Anfragen aus
``openapi.yaml``.

Nur Python 3.8+ und die Standardbibliothek, keine weiteren Pakete.

    python goldflip_api.py --wtf "C:/Program Files/World of Warcraft/_classic_era_/WTF"
    python goldflip_api.py --file ".../SavedVariables/GoldFlip.lua" --port 8765
"""
import argparse
import glob
import json
import os
import re
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, unquote, urlparse

API_PREFIX = "/api/v1"
SERVER_VERSION = "1.0.0"


# ---------------------------------------------------------------------------
# Lesen der SavedVariables-Datei (Lua-Tabellen, wie WoW sie schreibt)
# ---------------------------------------------------------------------------

class LuaParseError(ValueError):
    pass


_TOKEN = re.compile(r"""
    (?P<ws>\s+)
  | (?P<comment>--\[(?P<eq>=*)\[.*?\](?P=eq)\]|--[^\n]*)
  | (?P<string>"(?:[^"\\]|\\.|\\\n)*"|'(?:[^'\\]|\\.|\\\n)*')
  | (?P<number>-?(?:0[xX][0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)|-?(?:inf|nan)\b)
  | (?P<name>[A-Za-z_][A-Za-z0-9_]*)
  | (?P<op>[{}\[\]=,;])
""", re.VERBOSE | re.DOTALL)

_ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "a": "\a", "b": "\b", "f": "\f", "v": "\v",
            "\\": "\\", '"': '"', "'": "'", "\n": "\n"}


def _unescape(body):
    out, i = [], 0
    while i < len(body):
        c = body[i]
        if c != "\\":
            out.append(c)
            i += 1
            continue
        i += 1
        if i >= len(body):
            break
        e = body[i]
        if e.isdigit():  # \ddd (dezimal, Bytes)
            m = re.match(r"\d{1,3}", body[i:])
            out.append(chr(int(m.group(0))))
            i += len(m.group(0))
        else:
            out.append(_ESCAPES.get(e, e))
            i += 1
    # WoW schreibt UTF-8-Bytes; \ddd-Escapes als einzelne Bytes zurück zusammensetzen
    s = "".join(out)
    try:
        return s.encode("latin-1").decode("utf-8")
    except (UnicodeEncodeError, UnicodeDecodeError):
        return s


def _tokens(text):
    pos, n = 0, len(text)
    while pos < n:
        m = _TOKEN.match(text, pos)
        if not m:
            raise LuaParseError("Unerwartetes Zeichen bei Position %d: %r" % (pos, text[pos:pos + 20]))
        pos = m.end()
        kind = m.lastgroup
        if kind in ("ws", "comment", "eq"):
            continue
        yield kind, m.group(kind)


class _Parser:
    def __init__(self, text):
        self.toks = list(_tokens(text))
        self.i = 0

    def peek(self, k=0):
        j = self.i + k
        return self.toks[j] if j < len(self.toks) else (None, None)

    def take(self):
        t = self.peek()
        self.i += 1
        return t

    def expect(self, value):
        kind, v = self.take()
        if v != value:
            raise LuaParseError("Erwartet %r, gefunden %r" % (value, v))

    def value(self):
        kind, v = self.take()
        if kind == "string":
            return _unescape(v[1:-1])
        if kind == "number":
            low = v.lower()
            if "inf" in low or "nan" in low:
                return None  # nicht als JSON darstellbar
            if low.startswith(("0x", "-0x")):
                return int(v, 16)
            if re.fullmatch(r"-?\d+", v):
                return int(v)
            return float(v)
        if kind == "name":
            if v == "true":
                return True
            if v == "false":
                return False
            if v == "nil":
                return None
            raise LuaParseError("Unbekannter Name %r" % v)
        if v == "{":
            return self.table()
        raise LuaParseError("Unerwartetes Token %r" % v)

    def table(self):
        result, index = {}, 1
        while True:
            kind, v = self.peek()
            if v == "}":
                self.take()
                break
            if v == "[":
                self.take()
                key = self.value()
                self.expect("]")
                self.expect("=")
                result[key] = self.value()
            elif kind == "name" and self.peek(1)[1] == "=":
                self.take()
                self.take()
                result[v] = self.value()
            else:
                result[index] = self.value()
                index += 1
            kind, v = self.peek()
            if v in (",", ";"):
                self.take()
        return result

    def assignments(self):
        out = {}
        while self.peek()[0] is not None:
            kind, name = self.take()
            if kind != "name":
                raise LuaParseError("Erwartet Variablenname, gefunden %r" % name)
            self.expect("=")
            out[name] = self.value()
        return out


def _to_json(v):
    """Lua-Tabellen in Listen (Schlüssel 1..n) bzw. Objekte umwandeln."""
    if isinstance(v, dict):
        if not v:
            return []
        keys = list(v.keys())
        if all(isinstance(k, int) for k in keys) and sorted(keys) == list(range(1, len(keys) + 1)):
            return [_to_json(v[k]) for k in range(1, len(keys) + 1)]
        return {str(k): _to_json(x) for k, x in v.items()}
    return v


def parse_saved_variables(text):
    return {k: _to_json(v) for k, v in _Parser(text).assignments().items()}


# ---------------------------------------------------------------------------
# Datenquelle mit automatischem Neuladen
# ---------------------------------------------------------------------------

class ExportStore:
    def __init__(self, path):
        self.path = path
        self._mtime = None
        self._data = None
        self._error = None
        self._lock = threading.Lock()

    def get(self):
        with self._lock:
            try:
                mtime = os.path.getmtime(self.path)
            except OSError as e:
                self._error = "Datei nicht gefunden: %s (%s)" % (self.path, e)
                return None, self._error
            if mtime != self._mtime:
                try:
                    with open(self.path, "r", encoding="utf-8", errors="replace") as f:
                        parsed = parse_saved_variables(f.read())
                    export = parsed.get("GoldFlipExport")
                    if not isinstance(export, dict):
                        self._data, self._error = None, ("GoldFlipExport fehlt in der Datei. In WoW: Einstellungen > "
                                                         "Allgemein > Schnittstelle einschalten (oder einmalig "
                                                         "/gf export), dann /reload.")
                    else:
                        self._data, self._error = export, None
                except (LuaParseError, OSError) as e:
                    self._data, self._error = None, "Datei konnte nicht gelesen werden: %s" % e
                self._mtime = mtime
            return self._data, self._error


# ---------------------------------------------------------------------------
# HTTP
# ---------------------------------------------------------------------------

class ApiError(Exception):
    def __init__(self, status, code, message):
        super().__init__(message)
        self.status, self.code, self.message = status, code, message


def _int(q, name, default, lo=0, hi=None):
    raw = q.get(name, [None])[0]
    if raw is None or raw == "":
        return default
    try:
        v = int(raw)
    except ValueError:
        raise ApiError(400, "bad_parameter", "%s muss eine ganze Zahl sein" % name)
    if v < lo or (hi is not None and v > hi):
        raise ApiError(400, "bad_parameter", "%s außerhalb des erlaubten Bereichs" % name)
    return v


def _num(q, name):
    raw = q.get(name, [None])[0]
    if raw is None or raw == "":
        return None
    try:
        return float(raw)
    except ValueError:
        raise ApiError(400, "bad_parameter", "%s muss eine Zahl sein" % name)


def _bool(q, name, default=False):
    raw = q.get(name, [None])[0]
    if raw is None:
        return default
    return raw.lower() in ("1", "true", "yes", "ja")


def _str(q, name):
    raw = q.get(name, [None])[0]
    return raw if raw not in (None, "") else None


def _page(items, q, default_limit=100):
    limit = _int(q, "limit", default_limit, 1, 5000)
    offset = _int(q, "offset", 0, 0)
    return {"total": len(items), "limit": limit, "offset": offset, "items": items[offset:offset + limit]}


def _sorted(items, q, allowed, default=None):
    key = _str(q, "sort") or default
    if not key:
        return items
    desc = key.startswith("-")
    field = key[1:] if desc else key
    if field not in allowed:
        raise ApiError(400, "bad_parameter", "sort erlaubt: %s" % ", ".join(sorted(allowed)))
    present = [i for i in items if i.get(field) is not None]
    missing = [i for i in items if i.get(field) is None]
    return sorted(present, key=lambda i: i[field], reverse=desc) + missing


class Api:
    """Routen: (Muster, Funktion). Muster mit {name}-Platzhaltern."""

    def __init__(self, store):
        self.store = store
        self.routes = []
        r = self.route
        r("/health", self.health)
        r("/meta", self.meta)
        r("/realms", self.realms)
        r("/realms/{realm}", self.realm_summary)
        r("/realms/{realm}/market/items", self.market_items)
        r("/realms/{realm}/market/items/{key}", self.market_item)
        r("/realms/{realm}/market/last-scan", self.market_last_scan)
        r("/realms/{realm}/deals", self.deals_overview)
        r("/realms/{realm}/deals/{type}", self.deals_list)
        r("/realms/{realm}/rhythm/patterns", self.rhythm_patterns)
        r("/realms/{realm}/rhythm/coverage", self.rhythm_coverage)
        r("/realms/{realm}/velocity", self.velocity)
        r("/realms/{realm}/ledger/transactions", self.ledger_transactions)
        r("/realms/{realm}/ledger/stock", self.ledger_stock)
        r("/realms/{realm}/finance/summary", self.finance_summary)
        r("/realms/{realm}/finance/periods/{period}", self.finance_period)
        r("/realms/{realm}/log", self.log)
        r("/realms/{realm}/character", self.character)
        r("/realms/{realm}/recipes", self.recipes)
        r("/realms/{realm}/settings", self.settings)

    def route(self, pattern, fn):
        rx = "^" + re.sub(r"\{(\w+)\}", r"(?P<\1>[^/]+)", re.escape(pattern).replace(r"\{", "{").replace(r"\}", "}")) + "$"
        self.routes.append((re.compile(rx), fn, pattern))

    def dispatch(self, path, q):
        if not path.startswith(API_PREFIX):
            raise ApiError(404, "not_found", "Unbekannter Pfad (alle Pfade beginnen mit %s)" % API_PREFIX)
        sub = path[len(API_PREFIX):] or "/"
        for rx, fn, _ in self.routes:
            m = rx.match(sub)
            if m:
                return fn(q, **{k: unquote(v) for k, v in m.groupdict().items()})
        raise ApiError(404, "not_found", "Unbekannter Pfad: %s" % path)

    # -- Daten -------------------------------------------------------------
    def export(self):
        data, err = self.store.get()
        if data is None:
            raise ApiError(503, "no_export", err or "Kein Export vorhanden")
        return data

    def realm(self, name):
        ex = self.export()
        realms = ex.get("realms") or {}
        if name in ("current", "_current", "aktuell"):
            name = ex.get("lastRealm")
        r = realms.get(name) if isinstance(realms, dict) else None
        if r is None:
            raise ApiError(404, "unknown_realm", "Realm/Fraktion %r nicht im Export. Vorhanden: %s"
                           % (name, ", ".join(realms.keys()) if isinstance(realms, dict) else "-"))
        return r

    @staticmethod
    def section(r, name):
        v = r.get(name)
        return v if isinstance(v, dict) else {}

    # -- Endpunkte ---------------------------------------------------------
    def health(self, q):
        data, err = self.store.get()
        return {"status": "ok" if data is not None else "no_export", "file": self.store.path,
                "serverVersion": SERVER_VERSION, "error": err}

    def meta(self, q):
        ex = self.export()
        realms = ex.get("realms") or {}
        return {"schema": ex.get("schema"), "updatedAt": ex.get("updatedAt"), "lastRealm": ex.get("lastRealm"),
                "realms": sorted(realms.keys()) if isinstance(realms, dict) else [],
                "serverVersion": SERVER_VERSION}

    def realms(self, q):
        ex = self.export()
        out = []
        for key, r in sorted((ex.get("realms") or {}).items()):
            m = r.get("meta") or {}
            out.append({"realmKey": key, "generatedAt": m.get("generatedAt"), "addonVersion": m.get("addonVersion"),
                        "current": key == ex.get("lastRealm")})
        return {"items": out}

    def realm_summary(self, q, realm):
        r = self.realm(realm)
        deals = self.section(r, "deals")
        return {
            "meta": r.get("meta"),
            "counts": {
                "marketItems": len(self.section(r, "market").get("items") or []),
                "snipes": len(deals.get("snipes") or []), "vendor": len(deals.get("vendor") or []),
                "upgrades": len(deals.get("upgrades") or []), "crafting": len(deals.get("crafting") or []),
                "sell": len(deals.get("sell") or []), "ownAuctions": len(deals.get("ownAuctions") or []),
                "rhythmPatterns": len(self.section(r, "rhythm").get("patterns") or []),
                "velocityItems": len(self.section(r, "velocity").get("items") or []),
                "transactions": len(self.section(r, "ledger").get("transactions") or []),
                "logEntries": len(self.section(r, "log").get("entries") or []),
            },
        }

    def market_items(self, q, realm):
        items = list(self.section(self.realm(realm), "market").get("items") or [])
        search = (_str(q, "search") or "").lower()
        item_id = _int(q, "itemId", None, 1)
        category = _str(q, "category")
        min_samples = _int(q, "minSamples", 0, 0)
        if search:
            items = [i for i in items if search in (i.get("name") or "").lower()]
        if item_id is not None:
            items = [i for i in items if i.get("itemID") == item_id]
        if category:
            items = [i for i in items if i.get("category") == category]
        if min_samples:
            items = [i for i in items if (i.get("samples") or 0) >= min_samples]
        items = _sorted(items, q, {"key", "median", "samples", "last", "min", "max", "name"})
        return _page(items, q)

    def market_item(self, q, realm, key):
        for i in self.section(self.realm(realm), "market").get("items") or []:
            if i.get("key") == key:
                return i
        raise ApiError(404, "unknown_item", "Item %r nicht im Preisverlauf" % key)

    def market_last_scan(self, q, realm):
        return self.section(self.realm(realm), "market").get("lastScan") or {}

    DEAL_TYPES = {"snipes", "vendor", "upgrades", "crafting", "sell", "ownAuctions"}

    def deals_overview(self, q, realm):
        deals = self.section(self.realm(realm), "deals")
        out = {}
        for t in sorted(self.DEAL_TYPES):
            lst = deals.get(t) or []
            profits = [d.get("profit") for d in lst if isinstance(d.get("profit"), (int, float))]
            out[t] = {"count": len(lst), "bestProfit": max(profits) if profits else None,
                      "totalProfit": sum(profits) if profits else None}
        return out

    def deals_list(self, q, realm, type):
        if type not in self.DEAL_TYPES:
            raise ApiError(404, "unknown_deal_type", "Erlaubt: %s" % ", ".join(sorted(self.DEAL_TYPES)))
        items = list(self.section(self.realm(realm), "deals").get(type) or [])
        min_profit = _num(q, "minProfit")
        if min_profit is not None:
            items = [d for d in items if (d.get("profit") or 0) >= min_profit]
        if _bool(q, "topOnly"):
            items = [d for d in items if d.get("top")]
        search = (_str(q, "search") or "").lower()
        if search:
            items = [d for d in items if search in (d.get("name") or "").lower()]
        items = _sorted(items, q, {"profit", "price", "pct", "gain", "ratio", "name", "score"})
        return _page(items, q)

    def rhythm_patterns(self, q, realm):
        items = list(self.section(self.realm(realm), "rhythm").get("patterns") or [])
        if not _bool(q, "includePreliminary", True):
            items = [p for p in items if not p.get("preliminary")]
        return _page(items, q)

    def rhythm_coverage(self, q, realm):
        return self.section(self.realm(realm), "rhythm").get("coverage") or {}

    def velocity(self, q, realm):
        items = list(self.section(self.realm(realm), "velocity").get("items") or [])
        min_rate = _num(q, "minPerDay")
        if min_rate is not None:
            items = [v for v in items if (v.get("perDay") or 0) >= min_rate]
        return _page(items, q)

    def ledger_transactions(self, q, realm):
        items = list(self.section(self.realm(realm), "ledger").get("transactions") or [])
        kind = _str(q, "kind")
        t_from, t_to = _int(q, "from", None, 0), _int(q, "to", None, 0)
        item_id = _int(q, "itemId", None, 1)
        if kind:
            items = [t for t in items if t.get("kind") == kind.upper()]
        if t_from is not None:
            items = [t for t in items if (t.get("t") or 0) >= t_from]
        if t_to is not None:
            items = [t for t in items if (t.get("t") or 0) <= t_to]
        if item_id is not None:
            items = [t for t in items if t.get("itemID") == item_id]
        items = sorted(items, key=lambda t: t.get("t") or 0, reverse=True)
        return _page(items, q)

    def ledger_stock(self, q, realm):
        return self.section(self.realm(realm), "ledger").get("stock") or {"items": [], "totalCost": 0}

    def finance_summary(self, q, realm):
        periods = self.section(self.realm(realm), "finance").get("periods") or []
        return {"periods": [{k: v for k, v in p.items() if k != "days"} for p in periods]}

    def finance_period(self, q, realm, period):
        for p in self.section(self.realm(realm), "finance").get("periods") or []:
            if p.get("period") == period:
                return p
        raise ApiError(404, "unknown_period", "Erlaubt: today, 7d, 30d, all")

    def log(self, q, realm):
        return _page(list(self.section(self.realm(realm), "log").get("entries") or []), q)

    def character(self, q, realm):
        return self.section(self.realm(realm), "character")

    def recipes(self, q, realm):
        rec = self.section(self.realm(realm), "recipes")
        items = list(rec.get("recipes") or [])
        search = (_str(q, "search") or "").lower()
        if search:
            items = [r for r in items if search in json.dumps(r, ensure_ascii=False).lower()]
        page = _page(items, q)
        page["vendorPrices"] = rec.get("vendorPrices") or {}
        return page

    def settings(self, q, realm):
        return self.section(self.realm(realm), "settings")


def make_handler(api, token, cors):
    class Handler(BaseHTTPRequestHandler):
        server_version = "GoldFlipAPI/" + SERVER_VERSION

        def log_message(self, fmt, *args):
            sys.stderr.write("%s %s\n" % (self.address_string(), fmt % args))

        def _send(self, status, body):
            raw = json.dumps(body, ensure_ascii=False).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            if cors:
                self.send_header("Access-Control-Allow-Origin", cors)
                self.send_header("Access-Control-Allow-Headers", "Authorization")
            self.end_headers()
            self.wfile.write(raw)

        def do_OPTIONS(self):
            self._send(204 if cors else 405, {})

        def do_GET(self):
            url = urlparse(self.path)
            if url.path in ("/openapi.yaml", "/api/v1/openapi.yaml"):
                return self._spec()
            if token and url.path != API_PREFIX + "/health":
                if self.headers.get("Authorization", "") != "Bearer " + token:
                    return self._send(401, {"error": {"code": "unauthorized", "message": "Bearer-Token fehlt oder falsch"}})
            try:
                self._send(200, api.dispatch(url.path.rstrip("/") or "/", parse_qs(url.query)))
            except ApiError as e:
                self._send(e.status, {"error": {"code": e.code, "message": e.message}})
            except Exception as e:  # pragma: no cover - Schutz vor Absturz
                self._send(500, {"error": {"code": "internal", "message": str(e)}})

        def _spec(self):
            path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "openapi.yaml")
            try:
                with open(path, "rb") as f:
                    raw = f.read()
            except OSError:
                return self._send(404, {"error": {"code": "not_found", "message": "openapi.yaml fehlt"}})
            self.send_response(200)
            self.send_header("Content-Type", "application/yaml; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

    return Handler


def find_saved_variables(wtf):
    hits = glob.glob(os.path.join(wtf, "Account", "*", "SavedVariables", "GoldFlip.lua"))
    if not hits:
        raise SystemExit("Keine GoldFlip.lua unter %s/Account/*/SavedVariables gefunden." % wtf)
    return max(hits, key=os.path.getmtime)


def main(argv=None):
    p = argparse.ArgumentParser(description="REST-Schnittstelle für die Daten des WoW-Addons GoldFlip")
    src = p.add_mutually_exclusive_group(required=True)
    src.add_argument("--file", help="Pfad zu SavedVariables/GoldFlip.lua")
    src.add_argument("--wtf", help="WTF-Ordner; die zuletzt geänderte GoldFlip.lua aller Accounts wird genommen")
    p.add_argument("--host", default="127.0.0.1", help="Adresse (Standard 127.0.0.1, nur dieser PC)")
    p.add_argument("--port", type=int, default=8765)
    p.add_argument("--token", default=os.environ.get("GOLDFLIP_API_TOKEN"),
                   help="optionaler Bearer-Token (oder Umgebungsvariable GOLDFLIP_API_TOKEN)")
    p.add_argument("--cors", default=None, help="Access-Control-Allow-Origin, z. B. * oder http://localhost:3000")
    a = p.parse_args(argv)
    path = a.file or find_saved_variables(a.wtf)
    api = Api(ExportStore(path))
    srv = ThreadingHTTPServer((a.host, a.port), make_handler(api, a.token, a.cors))
    print("GoldFlip-API läuft auf http://%s:%d%s  (Datei: %s)" % (a.host, a.port, API_PREFIX, path))
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
