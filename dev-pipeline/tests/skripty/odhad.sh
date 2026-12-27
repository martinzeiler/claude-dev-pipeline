#!/usr/bin/env bash
# Testy scripts/odhad.py: rozsah nad čtyřmi změřenými běhy, odhad běhu z tabulky plánu v handoffu a odhadů vize (plán, tempo podle
# hotových řezů a jeho meze, rozdělaný krok, mini-řez přidaný ve finále, vypuštěný řez, lehká cesta, stojící běh) a kdy odhad není
# (bez plánu, údržba, po závěrečné zprávě). Řádek vize-check.py drží testy vize-check.sh.
# Spusť: bash dev-pipeline/tests/skripty/odhad.sh
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../spolecne.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); plugin=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/odhad-test.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); }; ko() { fail=$((fail+1)); echo "FAIL $*"; }
modul() { python3 -I - "$plugin/scripts/odhad.py" "$@" <<'PYEOF'
import importlib.util, json, sys
s = importlib.util.spec_from_file_location("odhad", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
if sys.argv[2] == "rozsah":
    print(*m.rozsah(float(sys.argv[3]), float(sys.argv[4])))
else:
    cwd, started, ted, stoji = sys.argv[3:7]
    print(json.dumps(m.odhad_behu(cwd, {"vize": "docs/vize/v.md", "started": started}, ted, stoji=stoji == "1"), ensure_ascii=False))
PYEOF
}

# změřené běhy: odhad řezů, finále a skutečnost v hodinách (whatsapp-v-nastaveni bez stání)
while read -r jmeno rezy finale skutecne; do
  read -r od do <<< "$(modul rozsah "$rezy" "$finale")"
  [ "$od" -le "$skutecne" ] && [ "$skutecne" -le "$do" ] && ok || ko "rozsah-$jmeno: skutečně $skutecne h, odhad $od až $do h"
done <<'BEHY'
hotel-poptavka 19.7 3.5 19
mobilni-poptavka 10.2 3.5 11
whatsapp-v-nastaveni 2.3 3.5 5
sklad-a-prepnuti 153.3 3.5 118
BEHY
[ "$(modul rozsah 4 2)" = '3 10' ] && [ "$(modul rozsah 0 0.1)" = '0 1' ] && ok || ko "rozsah-zaokrouhleni: $(modul rozsah 4 2) / $(modul rozsah 0 0.1)"

p="$tmp/p"; mkdir -p "$p/docs/vize"
printf '# Vize\n\n## Plán řezů\n\n| # | Název | Body vize | Odhad řádků | Definice hotového | Závislosti |\n|---|---|---|---|---|---|\n| 1 | první | C1 | ~2 k | d | – |\n| 2 | druhý | C2 | 1 500 | d | 1 |\n| 3 | třetí | C3 | ~500 ř. | d | – |\n' > "$p/docs/vize/v.md"
handoff() { # cesta, řádky plánu „číslo|název|stav“…; živá kopie plánu sloupec odhadu nemá
  { printf '# Běh vize v\nstav běhu: běží\ncesta: %s\n\n## Plán\n\n| # | název | stav | commit |\n|---|---|---|---|\n' "$1"; shift
    for r in "$@"; do IFS='|' read -r c n s <<< "$r"; printf '| %s | %s | %s | – |\n' "$c" "$n" "$s"; done; printf '\n## Změny plánu\n\n| # | jiná tabulka |\n|---|---|\n| 9 | x |\n'; } > "$p/docs/handoff.md"
}
hotovy() { touch -t "$2" "$p/docs/.vysledek-stavba-$1.json"; }   # řez, místní čas
beh() { modul beh "$p" 2026-12-21T08:00:00Z "$1" "${2:-0}"; }
pole() { jq -c "$1"; }
export TZ=UTC

# plán: 3 × 1,5 h + 4 h na 4 000 řádků = 8,5 h řezů a 3,5 h finále; projekt bez slotu končí koncem běhu
handoff plná '1|první|' '2|druhý|' '3|třetí|'
o=$(beh 2026-12-21T08:00:00Z)
[ "$(pole . <<< "$o")" = '{"do":"konec","rezu_zbyva":3,"hodin_od":6,"hodin_do":19,"hotovo_od":"2026-12-21T14:00:00Z","hotovo_do":"2026-12-22T03:00:00Z","zaklad":"plan","kdy":"2026-12-21T08:00:00Z"}' ] && ok || ko "plan: $o"
echo '{"slot":{"tabulka":"sloty.json"}}' > "$p/docs/.run-args.json"; [ "$(beh 2026-12-21T08:00:00Z | pole .do)" = '"slot"' ] && ok || ko "do-slot"
echo '[]' > "$p/docs/.run-args.json"; [ "$(beh 2026-12-21T08:00:00Z | pole .do)" = '"konec"' ] && ok || ko "args-vadne"
# běžící řez se zkracuje o odpracovaný čas (3,5 h na řez 1), nejvýš o tři čtvrtiny
[ "$(beh 2026-12-21T10:00:00Z | pole '[.hodin_od, .hodin_do]')" = '[5,17]' ] && [ "$(beh 2026-12-22T10:00:00Z | pole '[.hodin_od, .hodin_do]')" = '[5,16]' ] && ok || ko "odpracovano: $(beh 2026-12-21T10:00:00Z) $(beh 2026-12-22T10:00:00Z)"
# tempo: řez 1 s odhadem 3,5 h trval 7 h, zbylých 5 h se zdvojnásobí
handoff plná '1|první|hotovo (2 pokusy)' '2|druhý|' '3|třetí|'; hotovy 01 202612211500
o=$(beh 2026-12-21T15:00:00Z); [ "$(pole '[.rezu_zbyva, .zaklad, .hodin_od, .hodin_do]' <<< "$o")" = '[2,"tempo",7,21]' ] && ok || ko "tempo: $o"
hotovy 01 202612230800; [ "$(beh 2026-12-23T08:00:00Z | pole '[.hodin_od, .hodin_do]')" = '[7,21]' ] && ok || ko "tempo-horni-mez: $(beh 2026-12-23T08:00:00Z)"
hotovy 01 202612210806; [ "$(beh 2026-12-21T08:06:00Z | pole '[.hodin_od, .hodin_do]')" = '[3,12]' ] && ok || ko "tempo-dolni-mez: $(beh 2026-12-21T08:06:00Z)"
# hotový řez bez souboru výsledku: zůstává plán; vypuštěný a sloučený řez nezbývá
rm "$p/docs/.vysledek-stavba-01.json"; handoff plná '1|první|hotovo' '2|druhý|vypuštěn' '3|třetí|sloučen do 1'
[ "$(beh 2026-12-21T08:00:00Z | pole '[.rezu_zbyva, .zaklad, .hodin_od, .hodin_do]')" = '[0,"plan",2,9]' ] && ok || ko "vypusteny: $(beh 2026-12-21T08:00:00Z)"
# mini-řez z finále odhad řádků nemá a finále už ho podruhé nepočítá; lehká cesta má krátké finále
handoff plná '1|první|hotovo' '4|Mini-řez: dodělávky|'; [ "$(beh 2026-12-21T08:00:00Z | pole '[.rezu_zbyva, .hodin_od, .hodin_do]')" = '[1,2,7]' ] && ok || ko "mini-rez: $(beh 2026-12-21T08:00:00Z)"
handoff lehká '1|první|'; [ "$(beh 2026-12-21T08:00:00Z | pole '[.hodin_od, .hodin_do]')" = '[2,6]' ] && ok || ko "lehka: $(beh 2026-12-21T08:00:00Z)"
# stojící běh čas konce nemá
[ "$(beh 2026-12-21T08:00:00Z 1 | pole '[.hodin_od, .hotovo_od, .hotovo_do]')" = '[2,null,null]' ] && ok || ko "stoji: $(beh 2026-12-21T08:00:00Z 1)"
# po závěrečné zprávě zbývají jen nedodělané řezy, bez nich odhad není
echo zpráva > "$p/docs/zaverecna-zprava.md"; handoff plná '1|první|hotovo' '4|Mini-řez: připomínka|'
[ "$(beh 2026-12-21T08:00:00Z | pole '[.rezu_zbyva, .hodin_od, .hodin_do]')" = '[1,0,2]' ] && ok || ko "pripominka: $(beh 2026-12-21T08:00:00Z)"
handoff plná '1|první|hotovo'; [ "$(beh 2026-12-21T08:00:00Z)" = null ] && ok || ko "po-zprave: $(beh 2026-12-21T08:00:00Z)"
rm "$p/docs/zaverecna-zprava.md"; printf '# Údržbový běh u\nstav běhu: běží\ncesta: údržba\n\n## Změny plánu\n' > "$p/docs/handoff.md"; [ "$(beh 2026-12-21T08:00:00Z)" = null ] && ok || ko "udrzba"
rm "$p/docs/handoff.md"; [ "$(beh 2026-12-21T08:00:00Z)" = null ] && ok || ko "bez-handoffu"
o=$(python3 -I "$plugin/scripts/odhad.py" "$p"); [ $? -eq 0 ] && [ "$o" = null ] && python3 -I "$plugin/scripts/odhad.py" --help 2>&1 | grep -q 'odhad.py <cwd>' && ok || ko "rucne: $o"

echo "odhad: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
