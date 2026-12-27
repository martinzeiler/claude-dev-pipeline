#!/usr/bin/env bash
# README repa a popis pluginu proti pluginu: popis v plugin.json jmenuje každého agenta, verze z plugin.json má nahoře v Změnách svůj záznam, každý skript a každý napojený hook je v README
# jmenovaný a klíče rozhraní (stav.json, pole slot stálých args) jsou tytéž jako v kódu. Čtenář rozhraní (bot) čte README, ne kód.
# Spusť: bash dev-pipeline/tests/skripty/dokumentace.sh
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../spolecne.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); plugin=$(cd "$here/../.." && pwd); readme="$plugin/../README.md"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/dokumentace-test.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); }; ko() { fail=$((fail+1)); echo "FAIL $*"; }
[ -f "$readme" ] || { echo "FAIL chybí $readme"; exit 1; }

verze=$(jq -r .version "$plugin/.claude-plugin/plugin.json")
zapsana=$(sed -n '/^## Změny/,$p' "$readme" | sed -n 's/^- \*\*\([0-9][0-9.]*\) (.*/\1/p' | sed -n 1p)
[ "$verze" = "$zapsana" ] && ok || ko "verze: plugin.json $verze, první záznam Změn $zapsana"

chybi=$(popis=$(jq -r .description "$plugin/.claude-plugin/plugin.json"); for f in "$plugin"/agents/*.md; do a=$(basename "$f" .md); grep -qE "(^|[^a-z-])$a([^a-z-]|\$)" <<< "$popis" || echo "$a"; done)
[ -z "$chybi" ] && ok || ko "agenti mimo popis v plugin.json: $chybi"
chybi=$(cd "$plugin" && for f in scripts/*.py scripts/*.sh scripts/*.mjs; do grep -qF "$f" "$readme" || echo "$f"; done)
[ -z "$chybi" ] && ok || ko "skripty mimo README: $chybi"
chybi=$(jq -r '.. | .command? // empty' "$plugin/hooks/hooks.json" | grep -oE '[a-z-]+\.sh' | sort -u | while IFS= read -r h; do grep -qF "\`$h\`" "$readme" || echo "$h"; done)
[ -z "$chybi" ] && ok || ko "hooky mimo README: $chybi"

# dokumenty a sloučení po git pull větev z místního main bere, čeká jen na kód
! grep -qE 'nepushnuté commity `main` si větev nevezme|Commity, které nese jen místní `main` [^:]*větev nebere' "$readme" && ok || ko 'README: větev nebere nepushnutý kód, ne každý nepushnutý commit'

git -C "$tmp" init -q p; mkdir -p "$tmp/p/docs"
python3 -I "$plugin/scripts/dalkove.py" registruj "$tmp/p" --session s1 --druh beh > /dev/null
kod=$(jq -r 'keys_unsorted | join(", ")' "$tmp/p/docs/.dalkove/stav.json"); popis=$(sed -n 's/^| `stav\.json` |[^{]*{\([^}]*\)}.*/\1/p' "$readme")
[ -n "$kod" ] && [ "$kod" = "$popis" ] && ok || ko "stav.json: kód $kod / README $popis"
kod=$(python3 -I - "$plugin/scripts/args-bloku.py" <<'PYEOF'
import importlib.util, sys
s = importlib.util.spec_from_file_location("a", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(", ".join(m.SLOT_POVINNE + m.SLOT_VOLITELNE))
PYEOF
)
grep -qF "\`slot\` (\`{$kod}\`" "$readme" && ok || ko "pole slot: kód $kod"

echo "dokumentace: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
