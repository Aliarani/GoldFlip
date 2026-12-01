#!/usr/bin/env bash
# Startet alle Test-Harnesses gegen das Addon. Aufruf aus dem Repo-Root:
#   bash dev/tests/run_tests.sh            (nutzt "lua", sonst "texlua")
#   LUA=lua5.1 bash dev/tests/run_tests.sh
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ADDON="$(cd "$HERE/../../GoldFlip" && pwd)"
LUA="${LUA:-$(command -v lua || command -v lua5.1 || command -v texlua)}"
[ -n "$LUA" ] || { echo "Kein Lua gefunden (lua, lua5.1 oder texlua)"; exit 2; }
fail=0
for f in "$HERE"/harness3b.lua $(for n in $(seq 4 61); do echo "$HERE/harness$n.lua"; done); do
  name="$(basename "$f" .lua)"
  if out="$(cd "$HERE" && "$LUA" "$f" "$ADDON" "$HERE" 2>&1)"; then
    echo "OK    $name"
  else
    echo "FEHLER $name"; echo "$out" | tail -5 | sed 's/^/      /'; fail=$((fail+1))
  fi
done
echo; [ $fail -eq 0 ] && echo "Alle Tests bestanden." || echo "$fail Harness(es) fehlgeschlagen."
exit $fail
