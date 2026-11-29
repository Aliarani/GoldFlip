"""Vertragstest: jeder Pfad aus openapi.yaml antwortet, und die Antwort passt zum Schema.

    python tests/test_contract.py <Pfad zu GoldFlip.lua>
Startet den Server auf einem freien Port, ruft alle Pfade ab und prüft sie mit jsonschema
(falls installiert; sonst nur Statuscodes und JSON).
"""
import json
import os
import re
import socket
import sys
import threading
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import goldflip_api as g  # noqa: E402

try:
    import yaml
except ImportError:  # pragma: no cover
    yaml = None
try:
    import jsonschema
except ImportError:  # pragma: no cover
    jsonschema = None


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


def resolve(schema, spec):
    """$ref auflösen, damit jsonschema mit dem Komponenten-Block arbeitet."""
    return {"$ref": schema["$ref"], "components": spec["components"]} if "$ref" in schema else \
        dict(schema, components=spec["components"])


def main(fixture):
    with open(os.path.join(os.path.dirname(HERE), "openapi.yaml"), encoding="utf-8") as f:
        spec = yaml.safe_load(f) if yaml else None
    port = free_port()
    api = g.Api(g.ExportStore(fixture))
    srv = g.ThreadingHTTPServer(("127.0.0.1", port), g.make_handler(api, None, None))
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    base = "http://127.0.0.1:%d/api/v1" % port

    # konkrete Werte für Platzhalter
    first = json.load(urllib.request.urlopen(base + "/realms/current/market/items?limit=1"))["items"]
    first_key = first[0]["key"] if first else None
    values = {"realm": "current", "key": first_key, "type": None, "period": "7d"}
    deal_types = spec["components"]["schemas"]["DealType"]["enum"]

    # alle Routen des Servers müssen dokumentiert sein und umgekehrt
    server_paths = {p for _, _, p in api.routes}
    spec_paths = set(spec["paths"].keys())
    assert server_paths == spec_paths, ("Abweichung", server_paths ^ spec_paths)

    checked = 0
    for path, item in spec["paths"].items():
        op = item["get"]
        schema = op["responses"]["200"]["content"]["application/json"]["schema"]
        variants = [values]
        if "{key}" in path and not first_key:
            continue  # kein Preisverlauf in dieser Datei
        if "{type}" in path:
            variants = [dict(values, type=t) for t in deal_types]
        for v in variants:
            url = base + re.sub(r"\{(\w+)\}", lambda m: urllib.request.quote(str(v[m.group(1)]), safe=""), path)
            body = json.load(urllib.request.urlopen(url))
            if jsonschema:
                jsonschema.validate(body, resolve(schema, spec))
            checked += 1

    # Fehlerfälle
    for url, status in [(base + "/realms/Unbekannt", 404), (base + "/realms/current/deals/foo", 404),
                        (base + "/realms/current/market/items?limit=abc", 400), (base + "/gibtsnicht", 404)]:
        try:
            urllib.request.urlopen(url)
            raise AssertionError("kein Fehler bei " + url)
        except urllib.error.HTTPError as e:
            assert e.code == status, (url, e.code)
            body = json.load(e)
            if jsonschema:
                jsonschema.validate(body, resolve({"$ref": "#/components/schemas/Error"}, spec))

    # Token-Schutz
    srv2 = g.ThreadingHTTPServer(("127.0.0.1", 0), g.make_handler(api, "geheim", None))
    threading.Thread(target=srv2.serve_forever, daemon=True).start()
    b2 = "http://127.0.0.1:%d/api/v1" % srv2.server_address[1]
    assert json.load(urllib.request.urlopen(b2 + "/health"))["status"] == "ok"
    try:
        urllib.request.urlopen(b2 + "/meta")
        raise AssertionError("ohne Token erlaubt")
    except urllib.error.HTTPError as e:
        assert e.code == 401
    req = urllib.request.Request(b2 + "/meta", headers={"Authorization": "Bearer geheim"})
    assert json.load(urllib.request.urlopen(req))["schema"] == 1

    # Parser: Sonderfälle aus echten SavedVariables
    t = 'X = {\n\t["a\\"b"] = "Zeile\\nzwei", -- Kommentar\n\t"G\\195\\188rtel", -- [1]\n\t[2] = -1.5e+03,\n\t["n"] = nil,\n\tok = true,\n}\n'
    x = g.parse_saved_variables(t)["X"]
    assert x["a\"b"] == "Zeile\nzwei" and x["1"] == "Gürtel" and x["2"] == -1500.0 and x["ok"] is True, x
    print("ALLE API-VERTRAGSTESTS OK (%d Antworten geprüft%s)" % (checked, ", Schema validiert" if jsonschema else ""))


if __name__ == "__main__":
    main(sys.argv[1])
