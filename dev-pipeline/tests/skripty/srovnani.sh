#!/usr/bin/env bash
# Testy scripts/srovnani.py nad dvojicí běhů z téhož základu: obě větve odložily předchozí vizi do archivu a mají vlastní
# dokumenty stejných jmen, main se mezitím posunul povýšením běhu b. Hlídá, že se žádný dokument ani položka follow-ups
# neztratí (prosté git merge je ztratí) ani při zápisu během srovnání, odkazy z main, kolizi migrací s nástrojem projektu,
# konflikty v kódu, návrat, navázání po selhání a po zabití, neověřené srovnání a nepushnuté commity v main. Mnoho konfliktů: práh,
# kontrola rozboru, střet, pořadí a souběh skupin, navázání po pádu agenta a rozdělení review.
# Podvrhy nástrojů projektu drží chování skutečných: přečíslování odmítne konflikt v indexu i sloučení s jiným commitem než místní
# main, obnova slotu píše důvod selhání na stderr a po úspěchu končí pokynem ke keši.
# Spusť: dev-pipeline/tests/skripty/srovnani.sh
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../spolecne.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); plugin=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/srovnani-test.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null HOME="$tmp/home"; mkdir -p "$HOME"
pass=0; fail=0
ok() { pass=$((pass+1)); }; ko() { fail=$((fail+1)); echo "FAIL $*"; }
g() { git -C "$r" "$@"; }
sr() { o=$(python3 -I "$plugin/scripts/srovnani.py" "$1" "$r" "${@:2}" 2>&1); rc=$?; }
posledni() { printf '%s\n' "$o" | tail -1; }
je() { [ $rc -eq "$1" ] && printf '%s' "$(posledni)" | grep -q -- "$2"; }   # návratovka a poslední řádek
over_kolecko() { jq -n --arg c "$(g rev-parse HEAD)" '{overeno:$c, follow_ups:[]}' > "$r/docs/.dalkove/vysledek-srovnani.json"; }
git_s() { # co udělá git po začátku sloučení, nebo po jiném slovesu $3 příkazu $4 (podvrh v PATH, $PPID je skript)
  mkdir -p "$tmp/bin"; printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = '"${3:-merge}"' ] && slucuje=1; done\n[ -n "$slucuje" ] && [ "%s" = misto ] && { kill -9 $PPID; exit; }\n"%s" "$@"; k=$?\n[ -n "$slucuje" ] && { %s; }\nexit $k\n' "$1" "$(command -v git)" "$2" > "$tmp/bin/git"; chmod +x "$tmp/bin/git"
  o=$(PATH="$tmp/bin:$PATH" python3 -I "$plugin/scripts/srovnani.py" "${4:-zacni}" "$r" 2>&1); rc=$?
}
commit() { g add -A; g commit -q -m "$1"; }
handoff() { printf '# Běh vize %s\nstav běhu: %s\ncesta: plná\n' "$1" "$2" > "$r/docs/handoff.md"; }
# dokumenty běhu: slug, značka obsahu; jména souborů mají oba běhy stejná
dokumenty() {
  mkdir -p "$r/docs/prd" "$r/docs/e2e"; handoff "$1" 'čeká: výběr dalšího řezu'
  for f in journal vize-spory zaverecna-zprava; do printf '# %s %s\n\nprvní řádek\ndruhý řádek\n%s\n' "$f" "$1" "$2" > "$r/docs/$f.md"; done
  for f in prd/rez-01-prvni e2e/rez-01 e2e/rez-02; do printf -- '---\nvize: docs/vize/%s.md\n---\n# %s\n\nspolečný řádek 1\nspolečný řádek 2\nspolečný řádek 3\n%s\n' "$1" "$f" "$2" > "$r/docs/$f.md"; done
}
do_archivu() { # slug: co dělá setup dalšího běhu
  mkdir -p "$r/docs/archive/$1/prd" "$r/docs/archive/$1/e2e"
  for f in handoff journal vize-spory zaverecna-zprava; do g mv "docs/$f.md" "docs/archive/$1/$f.md"; done
  g mv docs/prd/rez-01-prvni.md "docs/archive/$1/prd/"; g mv docs/e2e/rez-01.md docs/e2e/rez-02.md "docs/archive/$1/e2e/"
}
migrace() { # tag, index
  printf 'CREATE TABLE %s (id integer);\n' "$1" > "$r/db/$1.sql"
  jq --arg t "$1" --argjson i "$2" '.entries += [{idx:$i, tag:$t}]' "$r/db/meta/_journal.json" > "$tmp/j"; cp "$tmp/j" "$r/db/meta/_journal.json"
}
zaklad() { # jméno repa; main = povýšený běh b, vize/a = běh a
  r="$tmp/$1"; mkdir -p "$r/docs" "$r/src" "$r/db/meta"; git -C "$r" init -q -b main; g config user.name t; g config user.email t@t
  printf '%s\n' docs/.orchestrator-run docs/.run-args.json docs/.dalkove/ > "$r/.gitignore"
  dokumenty z 'obsah z'; echo '# Pasti' > "$r/docs/e2e/pasti.md"; printf '# Pojmy\n\n- **Jedna:** původní.\n\nkonec\n' > "$r/docs/pojmy.md"
  printf '# Follow-ups\n\n## Řez 01 Staré\n\n- [řez 01 · api] [oprava] stará jedna\n- [řez 01 · api] [oprava] stará dvě\n- [řez 01 · web] stará tři\n- [řez 01 · web] [oprava] stará čtyři, viz docs/e2e/rez-01.md\n' > "$r/docs/follow-ups.md"
  printf 'a\nb\nc\nd\ne\n' > "$r/src/spolecny.ts"; echo jedna > "$r/src/a.ts"; echo zmizi > "$r/src/mizi.ts"; seq 1 9 > "$r/src/oba.ts"
  echo '{"entries":[{"idx":0,"tag":"0000_z"}]}' > "$r/db/meta/_journal.json"; echo 'CREATE TABLE z (id integer);' > "$r/db/0000_z.sql"
  printf 'export const z = {\n  id: 1,\n};\n' > "$r/db/schema.ts"
  [ -z "${ZMENY_Z:-}" ] || eval "$ZMENY_Z"; commit zaklad; ZAKLAD=$(g rev-parse HEAD)
  # běh b na main
  do_archivu z; dokumenty b 'obsah b'
  sed -i.bak -e 's/^- \(\[řez 01 · api\] \[oprava\] stará jedna\)$/- ~~\1~~ VYŘEŠENO 2026-12-20: řez 01/' -e 's/^- \[řez 01 · web\] stará tři/- [řez 01 · web] [nápad] stará tři/' -e 's#docs/e2e/rez-01.md#docs/archive/z/e2e/rez-01.md#' "$r/docs/follow-ups.md"; rm "$r/docs/follow-ups.md.bak"
  printf '\n## Řez 01 První\n\n- [řez 01 · web] [oprava] nová b, viz docs/e2e/rez-01.md\n  druhý řádek\n- ~~[řez 01 · web] [oprava] uzavřená b~~ VYŘEŠENO 2026-12-20: řez 02\n\nPróza b.\n' >> "$r/docs/follow-ups.md"
  printf -- '- past b\n' >> "$r/docs/e2e/pasti.md"; sed -i.bak 's/původní/podle b/' "$r/docs/pojmy.md"; rm "$r/docs/pojmy.md.bak"
  echo 'b' > "$r/docs/navod.md"
  printf '// scénář docs/e2e/rez-01.md\n' > "$r/src/b.ts"; printf '// docs/e2e/rez-01.md\n' > "$r/src/b.test.ts"; [ -z "${ZMENY_B:-}" ] || eval "$ZMENY_B"
  commit 'běh b'; B=$(g rev-parse HEAD)
  # běh a na své větvi
  g checkout -q -b vize/a "$ZAKLAD"; do_archivu z; commit 'běh: start vize a'; START=$(g rev-parse HEAD~1); dokumenty a 'obsah a'
  sed -i.bak -e 's/^- \(\[řez 01 · api\] \[oprava\] stará dvě\)$/- ~~\1~~ VYŘEŠENO 2026-12-21: řez 02/' -e 's#docs/e2e/rez-01.md#docs/archive/z/e2e/rez-01.md#' "$r/docs/follow-ups.md"; rm "$r/docs/follow-ups.md.bak"
  printf '\n## Řez 01 Jiný\n\n- [řez 01 · api] [oprava] nová a, viz docs/e2e/rez-01.md\n' >> "$r/docs/follow-ups.md"
  printf -- '- past a\n' >> "$r/docs/e2e/pasti.md"
  printf '// scénář docs/e2e/rez-01.md (a)\n' > "$r/src/c.ts"; echo dva >> "$r/src/a.ts"; commit 'rez 01: první'
  echo x > "$r/src/d.ts"; [ -z "${ZMENY_A:-}" ] || eval "$ZMENY_A"; commit 'rez 02: druhý'
  jq -n --arg s "$START" '{slug:"a", start_commit:$s}' > "$r/docs/.orchestrator-run"; mkdir -p "$r/docs/.dalkove"
}
stejne() { cmp -s "$r/$1" <(g show "$2") && ok || ko "$3: $1 není $2"; }

# ---- proč to nedělá git merge: dokumenty běhu a se v něm ztratí
ZMENY_A= ZMENY_B= zaklad git; g merge -q --no-edit main > /dev/null 2>&1
ztraceno=0; for f in handoff journal prd/rez-01-prvni e2e/rez-01; do cmp -s "$r/docs/$f.md" <(g show "vize/a@{0}:docs/$f.md" 2>/dev/null) || ztraceno=1; g show "$(g rev-list --no-merges -1 HEAD --grep='rez 01'):docs/$f.md" > "$tmp/x"; cmp -s "$r/docs/$f.md" "$tmp/x" || ztraceno=2; done
[ $ztraceno = 2 ] && ok || ko "git-merge: dokumenty větve přežily, skript by nebyl potřeba"

# ---- bez společných souborů kódu: dokumenty, follow-ups, odkazy, commit
zaklad cisty; A=$(g rev-parse HEAD); sr stav
[ $rc -eq 1 ] && printf '%s' "$(posledni)" | grep -q "^srovnani: nutne · main ${B:0:8} · konfliktů v kódu 0 · kolizí migrací 0$" && [ -z "$(g status --porcelain)" ] && [ "$(g rev-parse HEAD)" = "$A" ] && ok || ko "stav: rc=$rc $o"
sr stav --json; [ "$(printf '%s\n' "$o" | head -1 | jq -c '[.slug,.konflikty,.kolize,.spolecne,.rezy,.commitu]')" = '["b",[],[],[],[],1]' ] && ok || ko "stav-json: $o"
echo 'zápis mezi bloky' >> "$r/docs/journal.md"; sr zacni
[ $rc -eq 0 ] && printf '%s' "$(posledni)" | grep -q '^srovnani: pripraveno · ' && [ "$(g log -1 --format=%s)" = 'docs: stav běhu před srovnáním s main' ] && ok || ko "zacni: rc=$rc $o"
PRED=$(g rev-parse HEAD)
for f in handoff journal vize-spory zaverecna-zprava prd/rez-01-prvni e2e/rez-01 e2e/rez-02; do
  stejne "docs/$f.md" "$PRED:docs/$f.md" zivy; stejne "docs/archive/b/$f.md" "main:docs/$f.md" archiv-b; stejne "docs/archive/z/$f.md" "$ZAKLAD:docs/$f.md" archiv-z
done
[ "$(cat "$r/docs/e2e/pasti.md")" = "$(printf '# Pasti\n- past a\n- past b')" ] && [ ! -e "$r/docs/archive/b/e2e/pasti.md" ] && ok || ko "pasti: $(cat "$r/docs/e2e/pasti.md")"
stejne docs/pojmy.md main:docs/pojmy.md pojmy-jen-main; stejne docs/navod.md main:docs/navod.md novy-dokument
cat > "$tmp/fu" <<'FU'
# Follow-ups

## Řez 01 Staré

- ~~[řez 01 · api] [oprava] stará jedna~~ VYŘEŠENO 2026-12-20: řez 01
- ~~[řez 01 · api] [oprava] stará dvě~~ VYŘEŠENO 2026-12-21: řez 02
- [řez 01 · web] [nápad] stará tři
- [řez 01 · web] [oprava] stará čtyři, viz docs/archive/z/e2e/rez-01.md

## Řez 01 Jiný

- [řez 01 · api] [oprava] nová a, viz docs/e2e/rez-01.md

## Řez 01 První (b)

- [řez 01 · web] [oprava] nová b, viz docs/archive/b/e2e/rez-01.md
  druhý řádek

Próza b.
FU
cmp -s "$r/docs/follow-ups.md" "$tmp/fu" && ok || ko "follow-ups: $(diff "$tmp/fu" "$r/docs/follow-ups.md")"
[ "$(cat "$r/docs/archive/b/follow-ups-uzavrene.md")" = '- ~~[řez 01 · web] [oprava] uzavřená b~~ VYŘEŠENO 2026-12-20: řez 02' ] && ok || ko "uzavrene-b: $(cat "$r/docs/archive/b/follow-ups-uzavrene.md" 2>&1)"
[ "$(cat "$r/src/b.ts")" = '// scénář docs/archive/b/e2e/rez-01.md' ] && [ "$(cat "$r/src/c.ts")" = '// scénář docs/e2e/rez-01.md (a)' ] && [ "$(cat "$r/src/b.test.ts")" = '// docs/e2e/rez-01.md' ] && ok || ko "odkazy: $(cat "$r/src/b.ts" "$r/src/c.ts" "$r/src/b.test.ts")"
printf '%s' "$o" | grep -q 'nepřepsáno (migrace nebo test): src/b.test.ts' && ok || ko "odkazy-test: $o"
sr zacni; [ $rc -eq 2 ] && printf '%s' "$(posledni)" | grep -q 'už je rozdělané' && ok || ko "zacni-podruhe: rc=$rc $o"
echo 'zápis během srovnání' >> "$r/docs/journal.md"; sr dokonci
[ $rc -eq 0 ] && printf '%s' "$(posledni)" | grep -q "^srovnani: hotovo · $(g rev-parse --short=8 HEAD) · konfliktů 0 · společných souborů 0 · řezy k ověření: žádné$" && [ -z "$(g status --porcelain)" ] && ok || ko "dokonci: rc=$rc $o $(g status --porcelain)"
[ "$(g rev-list --parents -1 HEAD | cut -d' ' -f2-)" = "$PRED $B" ] && g show HEAD:docs/journal.md | grep -q 'zápis během srovnání' && ok || ko "commit: $(g log -1 --format='%P %s')"
# položky z main v běhu nevznikly, i když marker mezitím přepsalo navázání jinou session
jq -n --arg s "$START" '{session_id:"jina", slug:"a", start_commit:$s}' > "$r/docs/.orchestrator-run"
nove_v_behu() { python3 -I "$plugin/scripts/follow-ups.py" "$r" --beh --json | jq -c '[.polozky[].text]'; }
[ "$(nove_v_behu)" = '["nová a, viz docs/e2e/rez-01.md"]' ] && ok || ko "beh-po-srovnani: $(nove_v_behu)"
# běh má závěrečnou zprávu, finále už nepřijde: krok 7 smí až po ověření kolečkem, výsledek jiného sloučení neplatí
sr stav; je 1 "^srovnani: neovereno · sloučení $(g rev-parse --short=8 HEAD) " && ok || ko "stav-neovereno: rc=$rc $o"
sr zacni; je 1 '^srovnani: neovereno · ' && ok || ko "zacni-neovereno: rc=$rc $o"
jq -n --arg c "$B" '{overeno:$c}' > "$r/docs/.dalkove/vysledek-srovnani.json"; sr stav; je 1 '^srovnani: neovereno · ' && ok || ko "stav-jiny-vysledek: rc=$rc $o"
over_kolecko; sr stav; je 0 '^srovnani: nic · ' && ok || ko "stav-po: rc=$rc $o"
echo kolecko > "$r/src/kolecko.ts"; commit 'kolecko: závěr'; sr stav; je 0 '^srovnani: nic · ' && ok || ko "stav-po-dalsim-commitu: rc=$rc $o"
g reset -q --hard HEAD~1
sr dokonci; [ $rc -eq 0 ] && printf '%s' "$(posledni)" | grep -q '^srovnani: hotovo · ' && ok || ko "dokonci-znovu: rc=$rc $o"
# druhé srovnání: main povýšil další běh c, který b odložil do archivu; dokumenty a dál živé
A2=$(g rev-parse HEAD); g checkout -q main; do_archivu b; dokumenty c 'obsah c'; printf -- '- [řez 01 · web] [oprava] nová c\n' >> "$r/docs/follow-ups.md"; commit 'běh c'; g checkout -q vize/a; sr zacni; r1=$rc; sr dokonci
[ $r1 -eq 0 ] && [ $rc -eq 0 ] && [ -z "$(g status --porcelain)" ] && ok || ko "podruhe: $r1 $rc $o"
stejne docs/handoff.md "$A2:docs/handoff.md" podruhe; stejne docs/e2e/rez-01.md "$A2:docs/e2e/rez-01.md" podruhe
stejne docs/archive/c/e2e/rez-01.md main:docs/e2e/rez-01.md podruhe; stejne docs/archive/b/journal.md main:docs/archive/b/journal.md podruhe
grep -q 'nová c$' "$r/docs/follow-ups.md" && [ "$(nove_v_behu)" = '["nová a, viz docs/e2e/rez-01.md"]' ] && [ "$(printf '%s' "$(posledni)" | grep -c 'společných souborů 0')" = 1 ] && ok || ko "podruhe-polozky: $(nove_v_behu) $o"
# main se posunul dřív, než srovnání někdo ověřil: nové srovnání nese i to minulé, po zahození platí zase ono
k_overeni() { python3 -I -c 'import importlib.util,json,sys; s=importlib.util.spec_from_file_location("s",sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); print(json.dumps(m.k_overeni(sys.argv[2]),ensure_ascii=False,separators=(",",":")))' "$plugin/scripts/srovnani.py" "$r"; }
jq '.spolecne = ["src/a.ts"] | .rezy = ["01"]' "$r/docs/.dalkove/srovnani.json" > "$tmp/z" && cp "$tmp/z" "$r/docs/.dalkove/srovnani.json"; MINULE=$(k_overeni)
g checkout -q main; echo 'přímo' >> "$r/src/d2.ts"; commit 'další na main'; g checkout -q vize/a; sr stav; je 1 '^srovnani: nutne · ' && ok || ko "neoverene-a-nutne: rc=$rc $o"
sr zacni; sr zahod; je 0 '^srovnani: zahozeno' && [ "$(k_overeni)" = "$MINULE" ] && ok || ko "zahod-vrati-minule: rc=$rc $o $(k_overeni)"
sr zacni; sr dokonci; [ $rc -eq 0 ] && [ "$(k_overeni)" = "{\"commit\":\"$(g rev-parse HEAD)\",\"soubory\":[\"src/a.ts\"],\"rezy\":[\"01\"]}" ] && ok || ko "prevzate-neoverene: rc=$rc $(k_overeni)"
sr stav; je 1 '^srovnani: neovereno · ' && over_kolecko && sr stav && je 0 '^srovnani: nic · ' && ok || ko "prevzate-stav: rc=$rc $o"
# před finále se sloučení neověřuje zvlášť, změří ho finále; kolečko zastavené před nasazením neviděla společné soubory
zaklad rozpracovany; g rm -q docs/zaverecna-zprava.md; commit 'bez zprávy'; sr zacni; sr dokonci; sr stav; je 0 '^srovnani: nic · ' && ok || ko "pred-finale: rc=$rc $o"
for v in '[] 0' '["src/a.ts"] 1'; do
  zaklad "kolecko${v##* }"; g rm -q docs/zaverecna-zprava.md; printf 'docs/.kolecko.json\n' >> "$r/.gitignore"; commit 'bez zprávy'; echo '{}' > "$r/docs/.kolecko.json"; sr zacni
  jq --argjson s "${v% *}" '.spolecne = $s' "$r/docs/.dalkove/srovnani.json" > "$tmp/z" && cp "$tmp/z" "$r/docs/.dalkove/srovnani.json"; sr dokonci; sr stav; [ $rc -eq "${v##* }" ] && ok || ko "z-kolecka $v: rc=$rc $o"
done
# označení řezu s písmenem má tvar jména souboru scénářů
ZMENY_A='echo x >> "$r/src/oba.ts"; commit "rez 04a: oprava"; echo y > "$r/src/e.ts"' ZMENY_B='echo b >> "$r/src/oba.ts"'
zaklad pismeno; unset ZMENY_A ZMENY_B; sr stav; printf '%s' "$o" | grep -q '^řezy, jejichž soubory změnil main: 04a$' && ok || ko "rez-s-pismenem: $o"

# ---- zápis do docs/ během zacni a zabité zacni: nic se neztratí
zaklad zapis; printf '#!/bin/sh\necho "mezi commitem a sloučením" >> docs/journal.md\n' > "$r/.git/hooks/post-commit"; chmod +x "$r/.git/hooks/post-commit"
echo 'rozepsáno' >> "$r/docs/journal.md"; sr zacni
je 2 'do docs/ mezitím někdo zapsal (docs/journal.md); nic se nesloučilo, spusť zacni znovu$' && [ ! -e "$r/.git/MERGE_HEAD" ] && [ "$(tail -1 "$r/docs/journal.md")" = 'mezi commitem a sloučením' ] && ok || ko "zapis-pred-sloucenim: rc=$rc $o"
rm "$r/.git/hooks/post-commit"; commit 'docs: zápis'; A=$(g rev-parse HEAD)
git_s '' 'echo "celý nový journal" > docs/journal.md; echo nove > docs/prd/rez-09.md'
je 2 'do docs/ během sloučení někdo zapsal (docs/journal.md, docs/prd/rez-09.md); sloučení je vrácené, zápis zůstal' && [ ! -e "$r/.git/MERGE_HEAD" ] && [ "$(g rev-parse HEAD)" = "$A" ] && [ "$(g status --porcelain --untracked-files=all)" = "$(printf ' M docs/journal.md\n?? docs/prd/rez-09.md')" ] && [ "$(cat "$r/docs/journal.md")" = 'celý nový journal' ] && ok || ko "zapis-behem-slouceni: rc=$rc $o $(g status --porcelain)"
sr zacni; r1=$rc; echo pozdeji > "$r/docs/prd/rez-10.md"; sr zahod
[ $r1 -eq 0 ] && [ "$(cat "$r/docs/prd/rez-10.md")" = pozdeji ] && [ "$(g status --porcelain --untracked-files=all)" = '?? docs/prd/rez-10.md' ] && ok || ko "zahod-novy-dokument: $r1 rc=$rc $o $(g status --porcelain)"
sr zacni; sr dokonci; [ $rc -eq 0 ] && g show HEAD:docs/prd/rez-09.md | grep -q nove && g show HEAD:docs/prd/rez-10.md | grep -q pozdeji && ok || ko "zapis-po-zopakovani: rc=$rc $o"
zaklad zabite; A=$(g rev-parse HEAD); git_s misto :
[ $rc -eq 137 ] && [ ! -e "$r/.git/MERGE_HEAD" ] && [ -s "$r/docs/.dalkove/srovnani.json" ] && sr stav; je 1 '^srovnani: nutne · ' && ok || ko "zabite-pred-sloucenim: rc=$rc $o"
git_s '' 'kill -9 $PPID'; [ $rc -eq 137 ] && [ -e "$r/.git/MERGE_HEAD" ] && grep -q '<<<<' "$r/docs/handoff.md" && ok || ko "zabite: rc=$rc $o"
for p in stav zacni dokonci; do sr $p; je 2 'přerušilo dřív, než skript složil dokumenty; vrať strom příkazem zahod' && [ -e "$r/.git/MERGE_HEAD" ] && ok || ko "zabite-$p: rc=$rc $o"; done
sr zahod; je 0 '^srovnani: zahozeno · .*docs/.dalkove/srovnani-odlozene$' && [ -z "$(g status --porcelain)" ] && [ "$(g rev-parse HEAD)" = "$A" ] && grep -q '<<<<' "$r/docs/.dalkove/srovnani-odlozene/handoff.md" && ok || ko "zabite-zahod: rc=$rc $o $(g status --porcelain)"
sr zacni; sr dokonci; [ $rc -eq 0 ] && stejne docs/handoff.md "$A:docs/handoff.md" zabite-znovu || ko "zabite-znovu: rc=$rc $o"
# zacni zabité uprostřed skládání dokumentů: dokument druhého běhu, který větev nemá, po zahod nezůstane
for kdy in misto ''; do
  ZMENY_B='echo b > "$r/docs/prd/rez-05-b.md"' zaklad "skladani${kdy:-po}"; unset ZMENY_B; A=$(g rev-parse HEAD); git_s "$kdy" 'kill -9 $PPID' update-index
  [ $rc -eq 137 ] && [ -e "$r/.git/MERGE_HEAD" ] && sr zahod && je 0 '^srovnani: zahozeno · ' && [ -z "$(g status --porcelain --untracked-files=all)" ] && [ ! -e "$r/docs/prd/rez-05-b.md" ] && [ "$(g rev-parse HEAD)" = "$A" ] && ok || ko "skladani-zabite ${kdy:-po}: rc=$rc $o $(g status --porcelain --untracked-files=all)"
done
# zahod zabité kolem resetu: zápisky z doby srovnání leží na disku a další zahod je vrátí; mezitím nic nezačne a běh nepokračuje
zapisky() { echo 'zápis během srovnání' >> "$r/docs/journal.md"; echo pozdeji > "$r/docs/prd/rez-10.md"; echo stav >> "$r/docs/handoff.md"; }
prekazka() { python3 -I -c 'import importlib.util,sys; s=importlib.util.spec_from_file_location("s",sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); print(*(m.prekazka(sys.argv[2]) or ["zadna"]))' "$plugin/scripts/srovnani.py" "$r"; }
for kdy in misto ''; do
  zaklad "vraceni${kdy:-po}"; A=$(g rev-parse HEAD); sr zacni; zapisky; git_s "$kdy" 'kill -9 $PPID' reset zahod; r1=$rc
  for p in stav zacni dokonci; do sr $p; je 2 'vracení sloučení s hlavní větví se přerušilo, .*dokonči ho příkazem zahod$' && ok || ko "vraceni-$p ${kdy:-po}: rc=$rc $o"; done
  if [ -z "$kdy" ]; then [ "$(prekazka)" = 'nedokonceno vracení sloučení s hlavní větví se přerušilo, zápisky běhu jsou stranou; dokonči ho příkazem zahod' ] && ok || ko "vraceni-prekazka: $(prekazka)"; echo 'nový stav' >> "$r/docs/handoff.md"; fi
  sr zahod; [ $r1 -eq 137 ] && je 0 '^srovnani: zahozeno · ' && [ ! -e "$r/.git/MERGE_HEAD" ] && [ "$(g rev-parse HEAD)" = "$A" ] && [ "$(tail -1 "$r/docs/journal.md")" = 'zápis během srovnání' ] && [ "$(cat "$r/docs/prd/rez-10.md")" = pozdeji ] && [ ! -e "$r/docs/.dalkove/srovnani.json" ] && [ ! -e "$r/docs/.dalkove/srovnani-odlozene/vratit" ] && ok || ko "vraceni-zahod ${kdy:-po}: $r1 rc=$rc $o $(g status --porcelain)"
  [ "$(g status --porcelain --untracked-files=all)" = "$(printf ' M docs/handoff.md\n M docs/journal.md\n?? docs/prd/rez-10.md')" ] && ok || ko "vraceni-strom ${kdy:-po}: $(g status --porcelain --untracked-files=all)"
done
# handoff mezitím někdo přepsal: jeho znění zůstane, odložené jde stranou a výpis to řekne
[ "$(tail -1 "$r/docs/handoff.md")" = 'nový stav' ] && [ "$(tail -1 "$r/docs/.dalkove/srovnani-odlozene/handoff.md")" = stav ] && printf '%s' "$o" | grep -q '^pozor: docs/handoff.md se mezitím změnil' && ok || ko "vraceni-prepsane: $o $(cat "$r/docs/handoff.md")"
sr zahod; je 2 'žádné rozdělané srovnání tu není' && ok || ko "vraceni-podruhe: rc=$rc $o"
# živý dokument mimo handoff a journal zapsaný v době srovnání zůstane taky; dřív odložené znění další odložení nepřepíše
sr zacni; echo 'z doby srovnání' >> "$r/docs/prd/rez-01-prvni.md"; echo druhy >> "$r/docs/handoff.md"; sr zahod
je 0 '^srovnani: zahozeno · ' && [ "$(tail -1 "$r/docs/prd/rez-01-prvni.md")" = 'z doby srovnání' ] && ok || ko "zahod-zivy-dokument: rc=$rc $o $(g status --porcelain)"
sr zacni; echo treti >> "$r/docs/handoff.md"; git_s '' 'kill -9 $PPID' reset zahod; echo ctvrty >> "$r/docs/handoff.md"; sr zahod
[ "$(tail -qn 1 "$r"/docs/.dalkove/srovnani-odlozene/handoff*.md | sort | tr '\n' ' ')" = 'stav treti ' ] && printf '%s' "$o" | grep -q 'zápisky z doby srovnání jsou v docs/.dalkove/srovnani-odlozene/handoff-2.md$' && ok || ko "odlozene-neprepsane: $o $(ls "$r/docs/.dalkove/srovnani-odlozene")"
# kopie po zahod, které spadlo před resetem, a strom vrátil někdo ručně: nové srovnání ji nesmaže
g checkout -q -- docs; mkdir -p "$r/docs/.dalkove/srovnani-odlozene/vratit/docs"; echo kopie > "$r/docs/.dalkove/srovnani-odlozene/vratit/docs/vize-spory.md"; sr zacni
[ $rc -eq 0 ] && [ "$(cat "$r/docs/.dalkove/srovnani-odlozene/vize-spory.md")" = kopie ] && [ ! -e "$r/docs/.dalkove/srovnani-odlozene/vratit" ] && ok || ko "zbyla-kopie: rc=$rc $o"

# ---- konflikty v kódu, kolize migrací, obnova slotu, pojmy změněné oběma stranami
ZMENY_B='echo "// b: docs/e2e/rez-01.md" >> "$r/src/oba.ts"; printf "a\nB\nc\nd\ne\n" > "$r/src/spolecny.ts"; migrace 0001_b 1; g rm -q src/mizi.ts; sed -i.bak "s/^};/  b: 1,\n};/" "$r/db/schema.ts"; rm "$r/db/schema.ts.bak"; printf "%s\n" "- **R7 Rozhodnutí b**" >> "$r/docs/pojmy.md"'
ZMENY_A='{ echo "// a: docs/e2e/rez-01.md"; seq 1 9; } > "$r/src/oba.ts"; printf "a\nA\nc\nd\ne\n" > "$r/src/spolecny.ts"; migrace 0001_a 1; echo zmena >> "$r/src/mizi.ts"; sed -i.bak "s/^};/  a: 1,\n};/" "$r/db/schema.ts"; rm "$r/db/schema.ts.bak"; sed -i.bak "s/původní/podle a/" "$r/docs/pojmy.md"; rm "$r/docs/pojmy.md.bak"; printf "%s\n" "- **R7 Rozhodnutí a**" >> "$r/docs/pojmy.md"'
nastroje() { # nástroje projektu: přečíslování složí journal z main, obnova zapíše slot
  cat > "$tmp/precisluj.sh" <<NASTROJ
#!/bin/sh
echo "\$*" >> "$tmp/volani"; echo '(node:1) ExperimentalWarning: SQLite is an experimental feature' >&2
[ "\$(cat "\$(git rev-parse --git-path MERGE_HEAD)" 2>/dev/null)" = "\$(git rev-parse main)" ] || { echo 'precislovani: zastaveno · rozdělané sloučení není s místním main'; exit 1; }
k=\$(git diff --name-only --diff-filter=U -- db/schema.ts '*.sql'); [ -n "\$k" ] && { echo "precislovani: zastaveno · nejdřív vyřeš konflikt: \$k"; exit 1; }
[ -f "$tmp/precisluj-nic" ] && { echo 'precislovani: nic · migrace větve už navazují na main, nebo žádnou nemá'; exit 0; }
git mv db/0001_a.sql db/0002_a.sql; echo 'stará jména zmiňuje: docs/journal.md'
echo '{"entries":[{"idx":0,"tag":"0000_z"},{"idx":1,"tag":"0001_b"},{"idx":2,"tag":"0002_a"}]}' > db/meta/_journal.json
git add db; echo 'precislovani: hotovo · 0001_a → 0002_a'
NASTROJ
  printf '#!/bin/sh\necho "obnov $*" >> "%s/volani"; echo "schéma z produkce"\n[ -f "%s/obnov-selze" ] && { echo "obnova slotu $1 selhala: D1 neodpovídá" >&2; exit 1; }\necho "obnova slotu $1 hotová (12 s)"; echo "keš dat Workeru API slotu srovná ruční promazání keše"\n' "$tmp" "$tmp" > "$tmp/obnov.sh"
  jq -n --arg t "$tmp" '{srovnani:{precislovani:("sh "+$t+"/precisluj.sh"), obnova_slotu:("sh "+$t+"/obnov.sh")}}' > "$r/docs/.run-args.json"; : > "$tmp/volani"
}
zaklad konflikt; A=$(g rev-parse HEAD); sr zacni
[ $rc -eq 2 ] && printf '%s' "$(posledni)" | grep -q 'srovnani.precislovani ve stálých args: db: větev 0001_a × main 0001_b$' && [ -z "$(g status --porcelain)" ] && [ "$(g rev-parse HEAD)" = "$A" ] && ok || ko "bez-nastroje: rc=$rc $o"
nastroje; echo '{"slot":"zk1"}' > "$r/docs/.dalkove/slot.json"; sr zacni
[ $rc -eq 1 ] && printf '%s' "$(posledni)" | grep -q "^srovnani: konflikty · main ${B:0:8} · db/schema.ts, src/mizi.ts, src/spolecny.ts$" && ok || ko "konflikty: rc=$rc $o"
printf '%s' "$o" | grep -q '^řezy, jejichž soubory změnil main: 02$' && ok || ko "dotcene-rezy: $o"
printf '%s' "$o" | grep -q '^postup: konfliktů 3, práh 6 · jeden agent$' && ok || ko "pod-prahem: $o"
printf '%s' "$o" | grep -q 'docs/pojmy.md:3: tytéž řádky změnily obě strany' && printf '%s' "$o" | grep -q 'docs/pojmy.md: číslo R7 přidaly obě strany' && grep -q 'podle a' "$r/docs/pojmy.md" && grep -q 'podle b' "$r/docs/pojmy.md" && ! grep -q '<<<<' "$r/docs/pojmy.md" && ok || ko "k-posouzeni: $o $(cat "$r/docs/pojmy.md")"
[ "$(sed -n '1p;$p' "$r/src/oba.ts")" = "$(printf '// a: docs/e2e/rez-01.md\n// b: docs/archive/b/e2e/rez-01.md')" ] && ok || ko "odkazy-spolecny: $(cat "$r/src/oba.ts")"
sr stav; [ $rc -eq 1 ] && printf '%s' "$(posledni)" | grep -q 'zbývá konfliktů 3$' && printf '%s' "$o" | grep -q '^postup: .* jeden agent$' && printf '%s' "$o" | grep -q '^  docs/pojmy.md: číslo R7' && ok || ko "stav-rozdelany: rc=$rc $o"
printf 'a\nAB\nc\nd\ne\n' > "$r/src/spolecny.ts"; printf 'export const z = {\n  id: 1,\n  a: 1,\n  b: 1,\n};\n' > "$r/db/schema.ts"; sr dokonci
[ $rc -eq 1 ] && printf '%s' "$o" | grep -q 'src/mizi.ts (konflikt bez značek: srovnani.py rozhodni)' && ! grep -q . "$tmp/volani" && ok || ko "bez-znacek: rc=$rc $o"
# soubory vyřešil agent bez commitu a bez git add: do indexu je dá skript, jinak je přečíslování odmítne. Main se mezitím pohnul.
g rm -q -f src/mizi.ts; g branch -q -f main main~1; sr dokonci --bez-commitu
je 2 'přečíslování migrací skončilo 1: precislovani: zastaveno · rozdělané sloučení není s místním main$' && ok || ko "precisluj-selhal: rc=$rc $o"
g branch -q -f main "$B"; sr dokonci --bez-commitu
[ $rc -eq 0 ] && printf '%s' "$(posledni)" | grep -q '^srovnani: pripraveno · ' && [ "$(g rev-parse HEAD)" = "$A" ] && [ -f "$r/db/0002_a.sql" ] && [ "$(grep -c -- '--zapis' "$tmp/volani")" = 2 ] && ok || ko "bez-commitu: rc=$rc $o $(cat "$tmp/volani")"
STROM=$(g write-tree); touch "$tmp/obnov-selze"; cp "$r/docs/.dalkove/srovnani.json" "$tmp/pred-commitem"; sr dokonci
je 2 'obnova slotu zk1 skončila 1: obnova slotu zk1 selhala: D1 neodpovídá | schéma z produkce; zopakuj dokonci$' && [ "$(g rev-parse 'HEAD^{tree}')" = "$STROM" ] && ok || ko "obnova-selhala: rc=$rc $o"
C=$(g rev-parse HEAD)
# dokonci zabité hned po commitu: záznam ho ještě nezná a HEAD mezitím poskočil. Nedokončené srovnání nesmí projít jako nic.
cp "$tmp/pred-commitem" "$r/docs/.dalkove/srovnani.json"; echo dal >> "$r/docs/journal.md"; commit 'docs: další zápis'; C2=$(g rev-parse HEAD)
sr stav; je 0 "^srovnani: pripraveno · sloučení ${C:0:8} je commitnuté, slot zk1 čeká na obnovu databáze; pusť dokonci$" && ok || ko "stav-nedokonceno: rc=$rc $o"
sr zacni; je 2 "minulé srovnání není dokončené: sloučení ${C:0:8}" && ok || ko "zacni-nedokonceno: rc=$rc $o"
[ ! -e "$r/docs/.dalkove/slot-obnoven" ] && ok || ko "slot-obnoven-po-selhani"
rm "$tmp/obnov-selze"; sr dokonci
# čas obnovy databáze: podle něj blok stavby pozná doklad pořízený nad starou databází
grep -Eq '^20[0-9]{2}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z zk1$' "$r/docs/.dalkove/slot-obnoven" && ok || ko "slot-obnoven: $(cat "$r/docs/.dalkove/slot-obnoven" 2>&1)"
je 0 "^srovnani: hotovo · ${C:0:8} · konfliktů 3 · společných souborů 5 · řezy k ověření: 02$" && printf '%s' "$o" | grep -q '^slot zk1 obnoven: keš dat' && [ "$(g rev-parse HEAD)" = "$C2" ] && [ "$(grep -c '^obnov zk1$' "$tmp/volani")" = 2 ] && [ "$(grep -c -- '--zapis' "$tmp/volani")" = 2 ] && ok || ko "obnova-znovu: rc=$rc $o $(cat "$tmp/volani")"
[ "$(k_overeni | jq -c '[.commit, .rezy]')" = "[\"$C\",[\"01\",\"02\"]]" ] && ok || ko "kolize-vsechny-rezy: $(k_overeni)"
g reset -q --hard "$C"; sr dokonci; je 0 '^srovnani: hotovo · ' && [ "$(grep -c '^obnov zk1$' "$tmp/volani")" = 2 ] && ok || ko "hotove-znovu: rc=$rc $o"
# přečíslování jména nezměnilo: migrace větve jsou na slotu použité dřív než ty z main, databáze se obnovuje taky
zaklad kolize-nic; nastroje; touch "$tmp/precisluj-nic"; echo '{"slot":"zk1"}' > "$r/docs/.dalkove/slot.json"; sr zacni
printf 'a\nAB\nc\nd\ne\n' > "$r/src/spolecny.ts"; printf 'export const z = {\n  id: 1,\n};\n' > "$r/db/schema.ts"; g rm -q -f src/mizi.ts; sr dokonci
[ $rc -eq 0 ] && [ "$(grep -c '^obnov zk1$' "$tmp/volani")" = 1 ] && ok || ko "obnova-bez-precislovani: rc=$rc $o"; rm "$tmp/precisluj-nic"

# ---- zahod: strom před sloučením, zápisky běhu zůstanou
zaklad zahod; nastroje; A=$(g rev-parse HEAD); sr zacni; echo 'zápis během srovnání' >> "$r/docs/journal.md"; echo rozdelano > "$r/src/novy.ts"; sr zahod
[ $rc -eq 0 ] && printf '%s' "$(posledni)" | grep -q '^srovnani: zahozeno · ' && [ "$(g status --porcelain)" = ' M docs/journal.md' ] && [ "$(tail -1 "$r/docs/journal.md")" = 'zápis během srovnání' ] && [ "$(g rev-parse HEAD)" = "$A" ] && ok || ko "zahod: rc=$rc $o $(g status --porcelain)"
sr zahod; [ $rc -eq 2 ] && ok || ko "zahod-podruhe: rc=$rc $o"
sr zacni; [ $rc -eq 1 ] && ok || ko "zacni-po-zahozeni: rc=$rc $o"
# přečíslování čte místní main: když je za origin/main, nejdřív se posune
sr zahod; g reset -q --hard "$A"; g checkout -q main; git clone -q --bare "$r" "$tmp/origin-migrace.git"; g remote add origin "$tmp/origin-migrace.git"
g reset -q --hard "$ZAKLAD"; g checkout -q vize/a; sr zacni
[ $rc -eq 2 ] && printf '%s' "$(posledni)" | grep -q 'je za origin/main; nejdřív: git fetch . origin/main:main$' && [ -z "$(g status --porcelain)" ] && ok || ko "kolize-main-pozadu: rc=$rc $o"
unset ZMENY_A ZMENY_B

# ---- konflikt na cestě, kterou jedna strana ve svém commitu nemá: git ho vede na novém jménu přejmenovaného souboru nebo vedle složky
binarni() { { printf '\0'; seq 1 400; echo "$1"; } > "$r/src/$2.png"; }
ZMENY_Z='binarni puvodni stare; binarni puvodni pryc; seq 1 50 > "$r/src/x"' ZMENY_B='binarni z-main stare; g rm -q src/pryc.png; g rm -q src/x; mkdir -p "$r/src/x"; echo slozka > "$r/src/x/index.ts"'
ZMENY_A='g mv src/stare.png src/nove.png; binarni z-vetve nove; g mv src/pryc.png src/jinde.png; binarni z-vetve jinde; echo z-vetve >> "$r/src/x"'
zaklad prejmenovane; unset ZMENY_Z ZMENY_A ZMENY_B; sr zacni; X=$(g ls-files -u -- src | cut -f2 | grep -m1 '^src/x~'); je 1 "^srovnani: konflikty · main ${B:0:8} · src/jinde.png, src/nove.png, " && [ -n "$X" ] && ok || ko "prejmenovane: rc=$rc $o"
sr rozhodni src/nove.png main; je 0 '^srovnani: skupina · src/nove.png: platí znění main$' && [ "$(tail -1 "$r/src/nove.png")" = z-main ] && ok || ko "prejmenovany-main: rc=$rc $o"
sr rozhodni src/nove.png vetev; [ "$(tail -1 "$r/src/nove.png")" = z-vetve ] && ok || ko "prejmenovany-vetev: rc=$rc $o"; sr rozhodni src/nove.png main
sr rozhodni "$X" vetev; je 0 'platí znění vetev$' && [ "$(tail -1 "$r/$X")" = z-vetve ] && ok || ko "vedle-slozky: rc=$rc $o"
sr rozhodni src/jinde.png main; je 0 'src/jinde.png: platí znění main, soubor je smazaný$' && [ ! -e "$r/src/jinde.png" ] && ok || ko "smazany-pod-jinym-jmenem: rc=$rc $o"
sr dokonci; [ $rc -eq 0 ] && [ "$(g show HEAD:src/nove.png | tail -1)" = z-main ] && [ "$(g show "HEAD:$X" | tail -1)" = z-vetve ] && ok || ko "prejmenovane-dokonci: rc=$rc $o $(g status --porcelain)"

# ---- obě strany připojily oddíl na konec dokumentu: mezi bloky, které vedle sebe postavilo až sloučení, patří prázdný řádek (jinak padá
# formátovač projektu); sousedství z jedné strany a blok kódu zůstanou beze změny
ZMENY_Z='printf "# Rozhodnutí\n\n## Staré\n\nPůvodní.\n" > "$r/docs/rozhodnuti.md"'
ZMENY_B='printf "\n## Oddíl b\nTěsně pod nadpisem.\n\n| a | b |\n|---|---|\n| 1 | 2 |\n" >> "$r/docs/rozhodnuti.md"'
ZMENY_A='printf "\n## Oddíl a\n\nOdstavec a.\n\n\`\`\`\n# komentář\nkod\n\`\`\`\n" >> "$r/docs/rozhodnuti.md"'
zaklad oddily; unset ZMENY_Z ZMENY_A ZMENY_B; sr zacni
python3 -I - "$r/docs/rozhodnuti.md" <<'PY' && ok || ko "oddily: rc=$rc $(cat "$r/docs/rozhodnuti.md")"
import sys
r = open(sys.argv[1], encoding="utf-8").read().split("\n")
def pred(x):
    return r[r.index(x) - 1]
assert pred("## Oddíl a") == "" and pred("## Oddíl b") == "", "nadpis bez prázdného řádku"
assert pred("Těsně pod nadpisem.") == "## Oddíl b", "sousedství z jedné strany"
i = r.index("# komentář")
assert r[i - 1:i + 3] == ["```", "# komentář", "kod", "```"], "blok kódu"
assert r.count("") == len([x for x in r if not x.strip()]) and not any(a == b == "" for a, b in zip(r, r[1:-1])), "dva prázdné řádky"
PY
sr dokonci; [ $rc -eq 0 ] && ok || ko "oddily-dokonci: rc=$rc $o"

# ---- kdy nezačne
zaklad klid; echo x > "$r/src/a.ts"; sr zacni; [ $rc -eq 2 ] && printf '%s' "$(posledni)" | grep -q 'pracovní strom není čistý: src/a.ts' && ok || ko "spinavy: rc=$rc $o"
g checkout -q src/a.ts; handoff a 'běží workflow blok-stavby (task x)'; commit stav; sr zacni; [ $rc -eq 2 ] && printf '%s' "$(posledni)" | grep -q 'žádný blok neběží' && ok || ko "bezi: rc=$rc $o"
handoff a 'běží agent slouceni vše (task x)'; commit stav; sr zacni; je 2 'žádný blok neběží' && ok || ko "bezi-slouceni: rc=$rc $o"
# vlastní stav srovnání, se kterým smí tah skončit, dokud zacni běží na pozadí
for s in 'běží srovnání s hlavní větví' 'běží agent srovnání s main (srovnani.py zacni na pozadí)'; do
  handoff a "$s"; commit stav; sr zacni; je 0 '^srovnani: pripraveno · ' && sr zahod && ok || ko "bezi-srovnani „$s“: rc=$rc $o"
done
# zpráva sloučení jmenuje poslední commit s kódem z main, ne běh, jehož dokumenty main nese, ani pozdější commit jen s dokumenty
g checkout -q main; echo kod > "$r/src/oprava.ts"; commit 'staré adresy: 14 zájezdů vede na svůj detail'; echo zapis >> "$r/docs/navod.md"; commit 'docs: zápis po povýšení'; g checkout -q vize/a
sr zacni; sr dokonci; [ $rc -eq 0 ] && [ "$(g log -1 --format=%s)" = "merge: srovnání s main $(g rev-parse --short=8 main) (staré adresy: 14 zájezdů vede na svůj detail)" ] && ok || ko "zprava-slouceni: rc=$rc $(g log -1 --format=%s) $o"
g checkout -q main; sr zacni; [ $rc -eq 2 ] && printf '%s' "$(posledni)" | grep -q 'srovnává se větev běhu, tady je main' && ok || ko "na-main: rc=$rc $o"
o=$(python3 -I "$plugin/scripts/srovnani.py" stav "$tmp" 2>&1); [ $? -eq 2 ] && ok || ko "mimo-git: $o"
sr stav --jinak; [ $rc -eq 2 ] && ok || ko "volba: rc=$rc $o"

# ---- main nese commity, které nejsou pushnuté: povýšení jiného běhu ještě běží nebo neprošlo. Větev je vzít nesmí.
zaklad ceka; A=$(g rev-parse HEAD); g branch -q vize/b main; git clone -q --bare "$r" "$tmp/ceka.git"; git -C "$tmp/ceka.git" update-ref refs/heads/main "$ZAKLAD"; g remote add origin "$tmp/ceka.git"
g checkout -q main; g reset -q --hard "$ZAKLAD"; g merge -q --no-ff -m 'merge: vize b' vize/b; M=$(g rev-parse HEAD); g checkout -q vize/a
for p in stav zacni; do sr $p; je 3 "^srovnani: ceka · main nese nepushnuté commity (1): $(g rev-parse --short "$M") merge: vize b · poslední před 0 min, nejspíš se ještě nasazují$" && [ "$(g rev-parse HEAD)" = "$A" ] && [ -z "$(g status --porcelain)" ] && ok || ko "ceka-$p: rc=$rc $o"; done
# oprava commitnutá přímo do main se pushne až s nasazením; po hodině řádek řekne, co má udělat majitel
PRED3H="$(date -u -v-3H +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '-3 hours' +%Y-%m-%dT%H:%M:%SZ)"
g checkout -q main; echo oprava > "$r/src/oprava.ts"; g add -A; GIT_COMMITTER_DATE="$PRED3H" g commit -q -m 'fix: přímo v main'; g checkout -q vize/a; sr stav
je 3 '(2): .* fix: přímo v main; .* merge: vize b · poslední před 1[78][0-9] min · majitel: co se nasazuje, dokonči; co se nenasazuje, jen pushni (git push origin main); sloučení, které na produkci nepůjde, vrať nástrojem projektu$' && ok || ko "ceka-dlouho: rc=$rc $o"
# čerstvá vize na main stáří opravy nezakryje a mezi čekajícími commity není
g checkout -q main; echo '# c' > "$r/docs/vize-c.md"; commit 'vize: c'; g checkout -q vize/a; sr stav
je 3 '(2): [0-9a-f]* fix: přímo v main; .* · poslední před 1[78][0-9] min · majitel: ' && ! printf '%s' "$o" | grep -q 'vize: c' && ok || ko "ceka-pod-vizi: rc=$rc $o"
# sloučení cizího běhu a jeho revert mají rozdíl nulový, historii by si větev odnesla; totéž revert uvnitř sloučené větve
g branch -q -f main "$M"; g checkout -q main; g revert --no-edit -m 1 "$M" > /dev/null; [ -z "$(g diff --name-only "$ZAKLAD" main)" ] && ok || ko "ceka-revert-rozdil: $(g diff --stat "$ZAKLAD" main)"
g checkout -q vize/a; sr stav; je 3 '^srovnani: ceka · main nese nepushnuté commity (2): ' && ok || ko "ceka-revert: rc=$rc $o"
g checkout -q -b vize/c "$ZAKLAD"; echo x > "$r/src/x.ts"; commit 'rez 01: x'; g revert --no-edit HEAD > /dev/null; g checkout -q main; g reset -q --hard "$ZAKLAD"; g merge -q --no-ff -m 'merge: vize c' vize/c; g checkout -q vize/a; sr stav
je 3 '^srovnani: ceka · main nese nepushnuté commity (1): [0-9a-f]* merge: vize c · ' && ok || ko "ceka-revert-ve-vetvi: rc=$rc $o"
g branch -q -f main "$ZAKLAD"; sr stav; je 0 '^srovnani: nic · ' && ok || ko "ceka-vracene-slouceni: rc=$rc $o"
g branch -q -f main "$M"; g push -q origin main; sr stav; je 1 "^srovnani: nutne · main ${M:0:8} " && ok || ko "ceka-po-pushi: rc=$rc $o"
# vlastní nepushnuté sloučení (povýšení téže větve neprošlo) není jiný běh
git -C "$tmp/ceka.git" update-ref refs/heads/main "$ZAKLAD"; g update-ref refs/remotes/origin/main "$ZAKLAD"; g checkout -q main; g reset -q --hard "$ZAKLAD"; g merge -q --no-ff -m 'merge: vize a' vize/a; g checkout -q vize/a
sr stav; je 0 '^srovnani: nic · ' && [ "$(prekazka)" = zadna ] && ok || ko "vlastni-slouceni: rc=$rc $o $(prekazka)"
# castecne s pushem: nástroj sloučení pushnul, větev smazal a složka stojí na odpojeném main, není co srovnávat
A=$(g rev-parse HEAD); P=$(g rev-parse main); g push -q origin main; g checkout -q --detach main; g branch -q -D vize/a; sr stav; je 0 '^srovnani: nic · ' && [ "$(prekazka)" = zadna ] && ok || ko "castecne: rc=$rc $o $(prekazka)"
# zůstala-li větev, brána chce i pushnuté sloučení z ní: stačí jedno srovnání
g checkout -q -b vize/a "$A"; sr stav; je 1 "^srovnani: nutne · main ${P:0:8} " && [ "$(prekazka)" = "nutne větev nemá commit ${P:0:12} hlavní větve, mezitím v ní přibylo jen sloučení" ] && ok || ko "castecne-vetev: rc=$rc $o $(prekazka)"
sr zacni; sr dokonci; over_kolecko; [ $rc -eq 0 ] && sr stav; je 0 '^srovnani: nic · ' && [ "$(prekazka)" = zadna ] && ok || ko "castecne-vetev-srovnana: rc=$rc $o $(prekazka)"
# bez origin je vlastní sloučení nepushnuté vždy
g remote remove origin; g checkout -q main; g merge -q --no-ff -m 'merge: vize a' vize/a; g checkout -q vize/a; [ "$(prekazka)" = zadna ] && ok || ko "vlastni-slouceni-bez-origin: $(prekazka)"
# nepushnutá vize a follow-ups na main (jen docs/): běh nečeká, srovná se s místním main, protože ten chce ve větvi brána projektu
zaklad ceka-docs; g checkout -q main; git clone -q --bare "$r" "$tmp/ceka-docs.git"; g remote add origin "$tmp/ceka-docs.git"; g fetch -q origin
g checkout -q vize/a; sr zacni; sr dokonci; over_kolecko; sr stav; je 0 '^srovnani: nic · ' || ko "ceka-docs-zaklad: rc=$rc $o"
g checkout -q main; mkdir -p "$r/docs/vize"; echo '# c' > "$r/docs/vize/c.md"; commit 'vize: c'; echo '- [vize · web] [oprava] z vize c' >> "$r/docs/follow-ups.md"; commit 'docs(follow-ups): c'; D=$(g rev-parse HEAD); g checkout -q vize/a
sr stav; je 1 "^srovnani: nutne · main ${D:0:8} · konfliktů v kódu 0 · kolizí migrací 0$" && [ "$(prekazka)" = "nutne větev nemá commit ${D:0:12} hlavní větve, mezitím v ní přibyly dokumenty" ] && ok || ko "ceka-docs-stav: rc=$rc $o $(prekazka)"
sr zacni; r1=$rc; sr dokonci; [ $r1 -eq 0 ] && [ $rc -eq 0 ] && g merge-base --is-ancestor main HEAD && [ "$(prekazka)" = zadna ] && grep -q 'z vize c$' "$r/docs/follow-ups.md" && [ -f "$r/docs/vize/c.md" ] && ok || ko "ceka-docs-srovnani: $r1 rc=$rc $o $(prekazka)"

# ---- nepushnutá vize přepsaná na main přes commit --amend: předkem je znění, které větev už nese, takže se nezdvojí
vize_c() { printf '# Vize c\n\n## Cíle\n\n- C1: %s\n\n## Rozhodnutí\n\n- R1: %s\n' "$1" "$2"; }
zaklad amend; g checkout -q main; mkdir -p "$r/docs/vize"; vize_c 'první znění' 'zelená' > "$r/docs/vize/c.md"; echo x > "$r/docs/vize/omyl.md"; commit 'vize: c'
printf '# Vize a\n\nprvní\n\nmezi\n\nposlední\n' > "$r/docs/vize/a.md"; commit 'vize: a'; PRVNI=$(g rev-parse HEAD); g branch vize/nova; g checkout -q vize/a; sr zacni; sr dokonci; [ $rc -eq 0 ] || ko "amend-zaklad: rc=$rc $o"
sed -i '' 's/^první$/první, upřesnil běh/' "$r/docs/vize/a.md"; commit 'docs: upřesnění vize'
prepis() { # main se vrátí před vizi a dostane ji znovu v jiném znění, jako po commit --amend
  g checkout -q main; g reset -q --hard "$PRVNI~2"; mkdir -p "$r/docs/vize"; vize_c 'druhé znění' 'modrá' > "$r/docs/vize/c.md"; printf '# Vize a\n\nprvní\n\nmezi\n\nposlední, upřesnila vize\n' > "$r/docs/vize/a.md"; commit 'vize: c a a'; DRUHY=$(g rev-parse HEAD); g checkout -q "$1"
}
prepis vize/a; sr zacni
[ $rc -eq 0 ] && stejne docs/vize/c.md "$DRUHY:docs/vize/c.md" amend-cizi-vize && printf '%s' "$o" | grep -q "^přepsané v main, platí jeho znění: docs/vize/c.md (řádků pryč 2; dřívější: git show ${PRVNI:0:8}:docs/vize/c.md)$" && ! printf '%s' "$o" | grep -q '^  docs/vize/c\.md' && ok || ko "amend-cizi: rc=$rc $o $(cat "$r/docs/vize/c.md")"
# dokument, který main odebral celý, neliší od commitu zahozeného přes reset na origin: zůstane a výpis ho jmenuje
[ -f "$r/docs/vize/omyl.md" ] && printf '%s' "$o" | grep -q '^  docs/vize/omyl.md: větev ho převzala z main, který tuhle změnu mezitím nemá („x“); zůstalo znění větve, změnu odeber, jen když ji main zahodil schválně$' && ok || ko "amend-odebrany: $o"
# vlastní vize, kterou běh upravil: úpravy obou stran zůstanou, každá jednou
[ "$(cat "$r/docs/vize/a.md")" = "$(printf '# Vize a\n\nprvní, upřesnil běh\n\nmezi\n\nposlední, upřesnila vize')" ] && ok || ko "amend-vlastni: $(cat "$r/docs/vize/a.md")"
sr dokonci; [ $rc -eq 0 ] && g merge-base --is-ancestor main HEAD && ok || ko "amend-dokonci: rc=$rc $o"
# totéž u větve, která starou vizi nese od svého založení, a s vyprázdněným reflogem: bez předka zůstanou obě znění a výpis to řekne
g checkout -q vize/nova; echo n > "$r/src/n.ts"; commit 'rez 01: n'; N=$(g rev-parse HEAD); sr zacni; [ $rc -eq 0 ] && stejne docs/vize/c.md "$DRUHY:docs/vize/c.md" amend-od-zalozeni || ko "amend-od-zalozeni: rc=$rc $o"
sr zahod; [ "$(g rev-parse HEAD)" = "$N" ] || ko "amend-zahod: $o"; g reflog expire --expire=all --expire-unreachable=all refs/heads/main; sr zacni
[ $rc -eq 0 ] && grep -q 'první znění' "$r/docs/vize/c.md" && grep -q 'druhé znění' "$r/docs/vize/c.md" && printf '%s' "$o" | grep -q 'docs/vize/c.md: založily ho obě strany různě, jsou v něm obě znění; nech platné (u vize jiného běhu to z main), nebo je spoj$' && ! printf '%s' "$o" | grep -q 'číslo R1' && ok || ko "amend-bez-reflogu: rc=$rc $o"
# práce větve, kterou main přijal přímo a pak vrátil, předkem není: dokument z ní nezmizí
zaklad vraceny; echo '- **Dvě:** z větve a.' >> "$r/docs/pojmy.md"; echo a > "$r/docs/jen-a.md"; commit 'docs: a'; A=$(g rev-parse HEAD); g branch -q -f main "$A"; g branch -q -f main "$B"; sr zacni
[ $rc -eq 0 ] && [ -f "$r/docs/jen-a.md" ] && grep -q 'z větve a' "$r/docs/pojmy.md" && grep -q 'podle b' "$r/docs/pojmy.md" && ok || ko "vraceny-main: rc=$rc $o"

# ---- vize commitnutá na main a nepushnutá, na origin mezitím přibyl běh b: main a origin se rozejdou a srovná je člověk. Ať to udělá
# jakkoli, z větve nezmizí vize, řádky v docs/pojmy.md ani položka follow-ups, aniž by to výpis řekl
rozesly() { # jméno repa; vize a na main, z ní větev běhu, na origin/main běh b
  zaklad "$1"; g checkout -q main; git clone -q --bare "$r" "$tmp/$1.git"; g remote add origin "$tmp/$1.git"; g reset -q --hard "$ZAKLAD"
  mkdir -p "$r/docs/vize"; printf '# Vize a\n\n- C1: hotel\n' > "$r/docs/vize/a.md"; echo '- **Hotel:** z vize a.' >> "$r/docs/pojmy.md"
  printf '# Follow-ups\n\n## Vize a\n\n- [vize · web] [nápad] z vize a\n\n%s\n' "$(sed 1,2d "$r/docs/follow-ups.md")" > "$tmp/fu-a"; cp "$tmp/fu-a" "$r/docs/follow-ups.md"
  commit 'vize: a'; VIZE=$(g rev-parse HEAD); g checkout -q -B vize/a; do_archivu z; dokumenty a 'obsah a'; echo x > "$r/src/d.ts"; commit 'rez 01: první'
  sr stav; je 2 'main .* a origin/main .* se rozešly; srovnat je musí člověk$' || ko "$1-rozesly: rc=$rc $o"
}
srovnej_main() { # sled, kterým člověk srovná main s origin
  g checkout -q main; g fetch -q origin
  case "$1" in
    pull) g pull -q --no-rebase --no-edit origin main ;;
    rebase) g pull -q --rebase origin main ;;
    cherry-pick) g reset -q --hard origin/main; g cherry-pick "$VIZE" > /dev/null ;;
    reset) g reset -q --hard origin/main ;;
  esac > "$tmp/sled" 2>&1 || ko "$1: main se nesrovnal: $(cat "$tmp/sled")"
  g checkout -q vize/a
}
kolikrat() { grep -c -- "$1" "$r/$2"; }
obsah_a() { stejne docs/vize/a.md "$VIZE:docs/vize/a.md" "$1"; [ "$(kolikrat 'z vize a' docs/pojmy.md)$(kolikrat 'podle b' docs/pojmy.md)$(kolikrat 'z vize a' docs/follow-ups.md)" = 111 ] && ok || ko "$1-obsah: $(cat "$r/docs/pojmy.md" "$r/docs/follow-ups.md")"; }
for sled in pull rebase cherry-pick reset; do
  rozesly "rozesly-$sled"; srovnej_main $sled; sr zacni; r1=$rc; o1=$o; sr dokonci; [ $r1 -eq 0 ] && [ $rc -eq 0 ] && ok || ko "$sled: $r1 $rc $o1 $o"; obsah_a "$sled"
  if [ $sled = reset ]; then
    for f in docs/vize/a.md docs/pojmy.md docs/follow-ups.md; do printf '%s' "$o1" | grep -q "^  $f: větev ho převzala z main, který tuhle změnu mezitím nemá (" && ok || ko "reset-vypis $f: $o1"; done
  else ! printf '%s' "$o1" | grep -q 'k posouzení' && ok || ko "$sled-vypis: $o1"; fi
  # brána projektu chce ve větvi celý místní main, i sloučení, které na něm nechal git pull
  over_kolecko; sr stav; je 0 '^srovnani: nic · ' && g merge-base --is-ancestor main HEAD && [ "$(prekazka)" = zadna ] && ok || ko "$sled-brana: rc=$rc $o $(prekazka)"
done
# main nese vlastní nedokončené povýšení větve a git pull nad ním: brána projektu větev odmítne a sloučení už nevrátí. Srovnání skončí
# s pokynem, ať větev běh b už nese, nebo ne; jakmile člověk main srovná (vrátí, nebo pushne), jede dál a nic se neztratí
for konec in vratit pushnout; do
  rozesly "rozesly-povyseni-$konec"; g checkout -q main; g merge -q --no-ff -m 'merge: vize a' vize/a; V=$(g rev-parse main); g merge -q --no-edit -X ours origin/main > /dev/null 2>&1; M=$(g rev-parse main); g checkout -q vize/a
  [ $konec = vratit ] || { g merge -q --no-edit -X ours origin/main > /dev/null 2>&1; g merge-base --is-ancestor origin/main HEAD || ko 'povyseni-a-pull: běh b ve větvi'; }
  A=$(g rev-parse HEAD); veta="main nese nedokončené povýšení téhle větve (${V:0:8}) a nad ním sloučení z git pull (${M:0:8}), které nástroj projektu nedokončí ani nevrátí; main musí srovnat člověk: "
  for p in stav zacni; do sr $p; je 2 "^srovnani: zastaveno · $veta" && [ "$(g rev-parse HEAD)" = "$A" ] && [ -z "$(g status --porcelain)" ] && ok || ko "povyseni-a-pull-$konec-$p: rc=$rc $o"; done
  case "$(prekazka)" in "zastaveno $veta"*) ok ;; *) ko "povyseni-a-pull-$konec-prekazka: $(prekazka)" ;; esac
  if [ $konec = vratit ]; then g branch -q -f main origin/main; else g push -q origin main; fi
  sr zacni; r1=$rc; o1=$o; sr dokonci; [ $r1 -eq 0 ] && [ $rc -eq 0 ] && g merge-base --is-ancestor main HEAD && [ "$(prekazka)" = zadna ] && ok || ko "povyseni-a-pull-$konec-dal: $r1 $rc $o1 $o $(prekazka)"
  [ $konec = vratit ] && obsah_a "povyseni-$konec"
done
# sloučení z git pull samo: větev už vizi i běh b nese, na main přibyl jen slučovací commit
zaklad pull-potom; g checkout -q main; git clone -q --bare "$r" "$tmp/pull-potom.git"; g remote add origin "$tmp/pull-potom.git"; g fetch -q origin
g checkout -q vize/a; sr zacni; sr dokonci; over_kolecko; g checkout -q main; g reset -q --hard "$ZAKLAD"; mkdir -p "$r/docs/vize"; echo '# c' > "$r/docs/vize/c.md"; commit 'vize: c'
g checkout -q vize/a; g merge -q --no-edit main; srovnej_main pull; P=$(g rev-parse main)
sr stav; je 1 "^srovnani: nutne · main ${P:0:8} " && [ "$(prekazka)" = "nutne větev nemá commit ${P:0:12} hlavní větve, mezitím v ní přibylo jen sloučení" ] && ok || ko "pull-potom: rc=$rc $o $(prekazka)"
# totéž, když je sloučení už pushnuté, ať je místní main s origin shodný, nebo za ním; po jednom srovnání už nic nechybí
g push -q origin main; for kde in shodny pozadu; do
  [ $kde = shodny ] || g branch -q -f main "$P^1"
  sr stav; je 1 "^srovnani: nutne · main ${P:0:8} " && [ "$(prekazka)" = "nutne větev nemá commit ${P:0:12} hlavní větve, mezitím v ní přibylo jen sloučení" ] && ok || ko "pull-pushnuty-$kde: rc=$rc $o $(prekazka)"
done; g branch -q -f main "$P"
sr zacni; sr dokonci; [ $rc -eq 0 ] && g merge-base --is-ancestor main HEAD && ok || ko "pull-potom-dokonci: rc=$rc $o"
over_kolecko; for p in stav zacni; do sr $p; je 0 '^srovnani: nic · ' && [ "$(prekazka)" = zadna ] && ok || ko "pull-potom-smycka-$p: rc=$rc $o $(prekazka)"; done
# cizí vize, kterou větev převzala dřívějším srovnáním, řádek odebraný týmž commitem a změna značky v položce, kterou běh b nechal být
ZMENY_Z='seq 1 9 > "$r/docs/seznam.md"' ZMENY_B='seq 0 9 > "$r/docs/seznam.md"' rozesly rozesly-cizi; unset ZMENY_Z ZMENY_B
g checkout -q main; echo '# c' > "$r/docs/vize/c.md"; seq 1 8 > "$r/docs/seznam.md"; sed -i.bak 's/^\(- \[řez 01 · api\] \[\)oprava\(\] stará dvě\)$/\1nápad\2/' "$r/docs/follow-ups.md"; rm "$r/docs/follow-ups.md.bak"; commit 'vize: c'
g checkout -q vize/a; g merge -q --no-edit main; [ -f "$r/docs/vize/c.md" ] || ko 'rozesly-cizi: převzetí'
srovnej_main reset; sr zacni; r1=$rc; o1=$o; sr dokonci; [ $r1 -eq 0 ] && [ $rc -eq 0 ] && [ "$(cat "$r/docs/vize/c.md")" = '# c' ] && printf '%s' "$o1" | grep -q '^  docs/vize/c.md: větev ho převzala z main' && ok || ko "cizi-vize: $r1 $rc $o1"
[ "$(tr -d '\n' < "$r/docs/seznam.md")" = 012345678 ] && printf '%s' "$o1" | grep -qE '^  docs/seznam.md: větev ho převzala z main, který tuhle změnu mezitím nemá \(git diff [0-9a-f]{8} [0-9a-f]{8} -- docs/seznam.md\); zůstalo' && ok || ko "cizi-odebrany-radek: $(cat "$r/docs/seznam.md") $o1"
grep -q '^- \[řez 01 · api\] \[nápad\] stará dvě$' "$r/docs/follow-ups.md" && ok || ko "cizi-znacka: $(cat "$r/docs/follow-ups.md")"; obsah_a cizi
# další srovnání: předkem je commit main, který větev převzala naposled, ne starší podoba z reflogu
over_kolecko; g checkout -q main; sed -i.bak 's/podle b/podle d/' "$r/docs/pojmy.md"; rm "$r/docs/pojmy.md.bak"; g rm -q docs/navod.md; commit 'běh d'; g push -q origin main; g checkout -q vize/a; sr zacni
[ $rc -eq 0 ] && [ "$(kolikrat '^- \*\*Jedna' docs/pojmy.md)$(kolikrat 'podle d' docs/pojmy.md)$(kolikrat 'z vize a' docs/pojmy.md)" = 111 ] && [ -f "$r/docs/vize/a.md" ] && ! printf '%s' "$o" | grep -q 'k posouzení' && ok || ko "potreti: rc=$rc $o $(cat "$r/docs/pojmy.md")"
# dokument smazaný v main a ve větvi beze změny zmizí, výpis ho jmenuje
[ ! -e "$r/docs/navod.md" ] && printf '%s' "$o" | grep -q '^smazané podle main: docs/navod.md$' && ok || ko "smazany-v-main: $o"
# commit na main, který řádky jen přesune (pod jiný nadpis, uvnitř oddílu), zopakuje, nebo k přesunu přidá nový (ten main dostane i jinudy): po reset zůstanou, jak je
# větev má, a výpis dokumenty jmenuje; po cherry-pick je main nese, takže není co posuzovat a nic se nezdvojí. Běh b mění týž soubor jinde
rozhodnuti() { printf '# %s\n\n%s\n\n## Návrhy\n\n%s\n\n## Schválené\n\n%s\n\nkonec\n' "$1" "$2" "$3" "$4" > "$r/docs/$1.md"; }
trojice() { printf '%s\n' "$@"; }
VSE="$(trojice '- N1: slevy' '- N2: mapa' '- N3: fotky')"; S='- S1: ceny'
dokumenty_n() { rozhodnuti pod-nadpis "$1" "${2:-$VSE}" "${3:-$S}"; rozhodnuti poradi "$1" "${4:-$VSE}" "$S"; rozhodnuti opakovani "$1" "$VSE" "${5:-$S}"; rozhodnuti smes "$1" "${6:-$VSE}" "$S"; }
for sled in reset cherry-pick; do
  ZMENY_Z='dokumenty_n úvod' ZMENY_B='dokumenty_n "úvod podle b"' rozesly "presun-$sled"; unset ZMENY_Z ZMENY_B; g checkout -q main
  dokumenty_n úvod "$(trojice '- N2: mapa' '- N3: fotky')" "$(trojice "$S" '- N1: slevy')" "$(trojice '- N3: fotky' '- N1: slevy' '- N2: mapa')" "$(trojice "$S" '- N2: mapa')" "$(trojice '- N2: mapa' '- N1: slevy' '- N3: fotky' '- N4: nový')"
  commit 'docs: přesuny'; PRESUN=$(g rev-parse HEAD); g checkout -q vize/a; g merge -q --no-edit main; srovnej_main reset
  g checkout -q main
  if [ $sled = reset ]; then rozhodnuti smes 'úvod podle b' "$(trojice "$VSE" '- N4: nový')" "$S"; commit 'docs: nový bez přesunu'
  else g cherry-pick "$VIZE" "$PRESUN" > /dev/null 2>&1 || ko "presun: cherry-pick"; fi; g checkout -q vize/a
  sr zacni; o1=$o; [ $rc -eq 0 ] || ko "presun-$sled: rc=$rc $o"
  for f in pod-nadpis poradi opakovani smes; do
    [ "$(cat "$r/docs/$f.md")" = "$(g show "$PRESUN:docs/$f.md" | sed 's/^úvod$/úvod podle b/')" ] && ok || ko "presun-$sled-$f: $(cat "$r/docs/$f.md")"
    if [ $sled = reset ]; then printf '%s' "$o1" | grep -q "^  docs/$f.md: větev ho převzala z main, který tuhle změnu mezitím nemá (" && ok || ko "presun-vypis-$f: $o1"; fi
  done
  if [ $sled = reset ]; then printf '%s' "$o1" | grep -qF 'docs/pod-nadpis.md: větev ho převzala z main, který tuhle změnu mezitím nemá („- N1: slevy“); ' && printf '%s' "$o1" | grep -qF "(git diff ${ZAKLAD:0:8} ${PRESUN:0:8} -- docs/poradi.md); " && ok || ko "presun-citace: $o1"
  else ! printf '%s' "$o1" | grep -q 'k posouzení' && ok || ko "presun-cherry-pick-vypis: $o1"; fi
done
# totéž, když běh b změnil sousední řádek a změnu sloučit bez konfliktu nejde: přesun v oddílu, přesun s řádkem, který main má taky, a odebraný řádek
krizeni() { rozhodnuti krizeni-poradi úvod "$1" "$S"; rozhodnuti krizeni-nadpis úvod "$2" "${3:-$S}"; rozhodnuti krizeni-odebrany úvod "${4:-$1}" "$S"; }; N2B="$(trojice '- N1: slevy' '- N2: mapa podle b' '- N3: fotky')"
ZMENY_Z='krizeni "$VSE" "$VSE"' ZMENY_B='krizeni "$N2B" "$(trojice "$N2B" "- N4: nový")"' rozesly presun-krizeni; unset ZMENY_Z ZMENY_B; g checkout -q main
krizeni "$(trojice '- N3: fotky' '- N1: slevy' '- N2: mapa')" "$(trojice '- N2: mapa' '- N3: fotky' '- N4: nový')" "$(trojice "$S" '- N1: slevy')" "$(trojice '- N2: mapa' '- N3: fotky')"; commit 'docs: přesuny'; g checkout -q vize/a; g merge -q --no-edit main; srovnej_main reset; sr zacni
for f in krizeni-poradi krizeni-nadpis krizeni-odebrany; do [ $rc -eq 0 ] && printf '%s' "$o" | grep -q "^  docs/$f.md: větev ho převzala z main, který tuhle změnu mezitím nemá (" && grep -q 'mapa podle b' "$r/docs/$f.md" && ok || ko "presun-$f: rc=$rc $o $(cat "$r/docs/$f.md")"; done
[ "$(sed -n '/^## Schválené/,$p' "$r/docs/krizeni-nadpis.md" | grep -c 'N1: slevy')" = 1 ] && ok || ko "presun-krizeni-nadpis: $(cat "$r/docs/krizeni-nadpis.md")"
# hláška cituje řádek, který main opravdu nemá: ze dvou vizí ve stejném dokumentu se na main vrátila jen první
rozesly citace; g checkout -q main; echo '- **Cesta:** z vize c.' >> "$r/docs/pojmy.md"; commit 'vize: c'; g checkout -q vize/a; g merge -q --no-edit main; srovnej_main reset; g checkout -q main; g cherry-pick "$VIZE" > /dev/null; g checkout -q vize/a; sr zacni
[ $rc -eq 0 ] && printf '%s' "$o" | grep -qF '  docs/pojmy.md: větev ho převzala z main, který tuhle změnu mezitím nemá („- **Cesta:** z vize c.“); ' && ok || ko "citace: rc=$rc $o"

# ---- main pozadu za origin/main: bere se origin, rozešlé větve srovná člověk
zaklad origin; g checkout -q main; git clone -q --bare "$r" "$tmp/origin.git"; g remote add origin "$tmp/origin.git"; g reset -q --hard "$ZAKLAD"; g checkout -q vize/a; sr stav
[ $rc -eq 1 ] && printf '%s' "$(posledni)" | grep -q "main ${B:0:8}" && printf '%s' "$o" | grep -q '^pozor: místní main je za origin/main; před povýšením: git fetch . origin/main:main$' && ok || ko "origin-dal: rc=$rc $o"
g checkout -q main; echo jina > "$r/src/jina.ts"; commit 'přímo v main'; g checkout -q vize/a; sr zacni
[ $rc -eq 2 ] && printf '%s' "$(posledni)" | grep -q 'se rozešly' && ok || ko "rozesle: rc=$rc $o"
g remote set-url origin "$tmp/neni.git"; g update-ref refs/remotes/origin/main "$B"; g branch -q -f main "$B"; sr stav; [ $rc -eq 1 ] && printf '%s' "$o" | grep -q '^pozor: git fetch origin main selhal' && ok || ko "bez-site: rc=$rc $o"

# ---- mnoho konfliktů: osm souborů založených oběma stranami, smazaný soubor, lockfile a jeden soubor sloučený gitem
ma() { [[ "$o" == *"$1"* ]]; }; radek() { grep -q -- "$1" <<< "$o"; }   # bez roury: grep -q ji zavře dřív, než printf dopíše
stav_ma() { sr stav; [ $rc -eq 1 ] && ma "$1"; }
ZMENY_B='for i in 1 2 3 4 5 6 7 8; do echo "b$i" > "$r/src/k$i.ts"; done; echo "lock b" > "$r/pnpm-lock.yaml"; g rm -q src/mizi.ts; echo "// b" >> "$r/src/oba.ts"'
ZMENY_A='for i in 1 2 3 4 5 6 7 8; do echo "a$i" > "$r/src/k$i.ts"; done; echo "lock a" > "$r/pnpm-lock.yaml"; echo zmena >> "$r/src/mizi.ts"; { echo "// a"; seq 1 9; } > "$r/src/oba.ts"'
zaklad mnoho; R="docs/.dalkove/srovnani-rozbor-${B:0:8}.json"; sr zacni
je 1 '^srovnani: konflikty · ' && radek "^postup: konfliktů 9, práh 6 · rozbor do $R\$" && ok || ko "nad-prahem: rc=$rc $o"
skupina() { jq -cn --arg id "$1" --arg n "$2" '{id:$id, nazev:$n, soubory:$ARGS.positional, zamer_vetve:"a", zamer_main:"b", vysledek:"obojí"}' --args "${@:3}"; }
rozbor() { printf '%s\n' "${@:2}" | jq -s "{skupiny:., beze_zmeny:[\"src/oba.ts\"]} | $1" > "$r/$R"; }   # jq úprava, skupiny
K=$(skupina kontrakt Typy src/k1.ts src/k2.ts); S1=$(skupina S1 Filtry src/k3.ts src/k4.ts src/k5.ts src/a.ts); S2=$(skupina S2 Formulář src/k6.ts src/k7.ts src/k8.ts src/mizi.ts)
# rozbor, ve kterém by dva agenti dostali týž soubor nebo by soubor zapadl, nikoho nepustí
rozbor 'del(.beze_zmeny)' "$K" "$(skupina S1 Filtry src/k1.ts src/k3.ts pnpm-lock.yaml docs/pojmy.md)"
stav_ma "postup: konfliktů 9, práh 6 · rozbor $R má vady (" && ok || ko "rozbor-vady: rc=$rc $o"
for v in 'src/k8.ts (konflikt) nemá v rozboru místo' 'src/oba.ts (změnily ho obě strany) nemá v rozboru místo' 'src/k1.ts je na víc místech: kontrakt, S1' 'pnpm-lock.yaml je na víc místech: S1, generovane' 'docs/pojmy.md skládá skript'; do
  ma "  vada: $v" && ok || ko "vada ${v}: $o"; done
rozbor '.beze_zmeny += ["src/k8.ts"]' "$K" "$S1" "$(skupina S2 Formulář src/k6.ts src/k7.ts src/mizi.ts)"; stav_ma 'vada: src/k8.ts je v konfliktu, mezi beze_zmeny nepatří' && ok || ko "beze-zmeny-konflikt: $o"
rozbor '.skupiny[0].vysledek = ""' "$K" "$S1" "$S2"; stav_ma 'vada: kontrakt: chybí vysledek' && ok || ko "rozbor-bez-vysledku: $o"
echo '{"skupiny":' > "$r/$R"; stav_ma 'vada: soubor není platný JSON objekt' && ok || ko "rozbor-neni-json: $o"
sr hotovo S1; je 2 'skupiny určuje platný rozbor' && ok || ko "hotovo-bez-rozboru: rc=$rc $o"
# střet s vizí má přednost před prací i před nedopsaným rozdělením; po návratu začíná rozbor znovu a starý je jen podklad
rozbor '.strety = [{soubory:["src/k1.ts"], zamer_vetve:"cena s DPH", zamer_main:"cena bez DPH", otazka:"která platí"}]' "$K"
stav_ma 'střet s vizí (1), nikdo neopravuje' && radek '^  střet: src/k1.ts · větev: cena s DPH · main: cena bez DPH · rozhodnout: která platí$' && ! radek 'na řadě' && ok || ko "stret: rc=$rc $o"
for i in 1 2 3 4 5 6 7 8; do echo "ab$i" > "$r/src/k$i.ts"; done; sr dokonci; je 1 'střet s vizí čeká na rozhodnutí$' && ok || ko "stret-dokonci: rc=$rc $o"
sr zahod; [ $rc -eq 0 ] && [ -f "$r/$R" ] && [ -z "$(g status --porcelain)" ] && ok || ko "stret-zahod: rc=$rc $o"
# agent, který by po zahod ještě psal, zašpiní vrácený strom a další zacni skončí: návod je nejdřív zastaví
echo dopsal > "$r/src/k6.ts"; sr zacni; je 2 'pracovní strom není čistý: src/k6.ts$' && ok || ko "stret-pisici-agent: rc=$rc $o"; g checkout -q src/k6.ts
grep 'střet s vizí\*\*' "$plugin/skills/orchestrate/SROVNANI.md" | grep -q 'TaskStop.*zahod' && ok || ko 'stret-navod: SROVNANI.md před zahod nezastavuje běžící agenty'
sr zacni; je 1 '^srovnani: konflikty' && ma "rozbor do $R (leží tam rozbor z vráceného pokusu)" && ok || ko "rozbor-minuly: rc=$rc $o"
# platný rozbor: kontrakt první a sám, pak skupiny naráz, spojeni poslední
rozbor . "$S2" "$S1" "$K"; stav_ma 'práh 6 · skupiny hotové 0 z 4, na řadě kontrakt' && printf '%s' "$(posledni)" | grep -q 'zbývá konfliktů 10, nehotové skupiny: kontrakt, S1, S2, spojeni$' && ok || ko "na-rade-kontrakt: rc=$rc $o"
sr stav --json; [ "$(printf '%s\n' "$o" | head -1 | jq -c '.postup | [.konfliktu, .prah, .krok, .na_rade, (.skupiny | map(.id)), .skupiny[3].soubory, .predani]')" = '[9,6,"skupiny",["kontrakt"],["kontrakt","S1","S2","spojeni"],["pnpm-lock.yaml"],"docs/reviews/srovnani-'"${B:0:8}"'-<id>.md"]' ] && ok || ko "postup-json: $o"
sr hotovo kontrakt; je 1 '^srovnani: konflikty · skupina kontrakt: zbývá konfliktů 2$' && ok || ko "hotovo-s-konfliktem: rc=$rc $o"
echo ab1 > "$r/src/k1.ts"; echo ab2 > "$r/src/k2.ts"; sr hotovo kontrakt; je 0 '^srovnani: skupina · kontrakt hotová · hotové 1 z 4$' && ok || ko "hotovo-kontrakt: rc=$rc $o"
stav_ma 'skupiny hotové 1 z 4, na řadě S1, S2' && radek '^  kontrakt Typy (souborů 2, hotová)$' && ok || ko "na-rade-skupiny: $o"
sr hotovo S9; je 2 'skupina S9 v rozboru není: kontrakt, S1, S2, spojeni$' && ok || ko "hotovo-cizi: rc=$rc $o"
# konflikt bez značek: na index obsazený jiným gitem se čeká; jiná znění a cizí cesta neprojdou
sr rozhodni src/k3.ts strom; je 2 'nese značku konfliktu' && ok || ko "rozhodni-znacka: rc=$rc $o"
sr rozhodni src/a.ts main; je 2 'mezi konflikty srovnání není' && ok || ko "rozhodni-cizi: rc=$rc $o"
sr rozhodni src/mizi.ts nase; je 2 'znění je vetev, main nebo strom' && ok || ko "rozhodni-zneni: rc=$rc $o"
sr rozhodni src/mizi.ts; je 2 'rozhodni chce argumentů za <cwd>: 2$' && ok || ko "rozhodni-argumenty: rc=$rc $o"
touch "$r/.git/index.lock"; { sleep 1; rm "$r/.git/index.lock"; } & sr rozhodni src/mizi.ts vetev; wait
je 0 '^srovnani: skupina · src/mizi.ts: platí znění vetev$' && grep -q zmena "$r/src/mizi.ts" && [ -z "$(g ls-files -u -- src/mizi.ts)" ] && ok || ko "rozhodni-index: rc=$rc $o"
sr rozhodni src/mizi.ts main; je 0 'src/mizi.ts: platí znění main, soubor je smazaný$' && [ ! -e "$r/src/mizi.ts" ] && [ -z "$(g ls-files -- src/mizi.ts)" ] && ok || ko "rozhodni-main: rc=$rc $o"
# dvě skupiny skončí ve stejnou chvíli: záznam nese obě; agent, který spadl před ohlášením, je dál na řadě
for i in 3 4 5 6 7 8; do echo "ab$i" > "$r/src/k$i.ts"; done; echo volajici > "$r/src/a.ts"
stav_ma 'skupiny hotové 1 z 4, na řadě S1, S2' && ok || ko "pad-agenta: $o"
for s in S1 S2; do python3 -I "$plugin/scripts/srovnani.py" hotovo "$r" $s > /dev/null 2>&1 & done; wait
hotove() { jq -c '.hotove | keys' "$r/docs/.dalkove/srovnani.json"; }
[ "$(hotove)" = '["S1","S2","kontrakt"]' ] && ok || ko "hotovo-naraz: $(hotove)"
# jiný agent drží zámek a záznam přečetl dřív: hlášení počká, jinak by ho přepsal
python3 -I - "$r/docs/.dalkove" "$tmp/drzi" <<'DRZITEL' &
import fcntl, json, sys, time
with open(sys.argv[1] + "/srovnani.zamek", "w") as f:
    fcntl.flock(f, fcntl.LOCK_EX)
    z = json.load(open(sys.argv[1] + "/srovnani.json"))
    z["hotove"].pop("S2", None)
    open(sys.argv[2], "w").close()
    time.sleep(1.5)
    with open(sys.argv[1] + "/srovnani.json", "w") as ven:
        json.dump(z, ven)
DRZITEL
for i in $(seq 100); do [ -e "$tmp/drzi" ] && break; sleep 0.05; done; sr hotovo S2; wait
[ "$(hotove)" = '["S1","S2","kontrakt"]' ] && ok || ko "hotovo-zamek: $(hotove)"
stav_ma 'skupiny hotové 3 z 4, na řadě spojeni' && ok || ko "na-rade-spojeni: $o"
# rozbor přidal skupině soubor: hotová není, spojeni počká
rozbor . "$K" "$S1" "$(skupina S2 Formulář src/k6.ts src/k7.ts src/k8.ts src/mizi.ts src/b.ts)"; stav_ma 'skupiny hotové 2 z 4, na řadě S2' && ok || ko "zmeneny-rozbor: $o"
rozbor . "$K" "$S1" "$S2"; echo 'lock ab' > "$r/pnpm-lock.yaml"; sr dokonci; je 1 '^srovnani: konflikty · zbývá 0, nehotové skupiny: spojeni$' && ok || ko "dokonci-bez-spojeni: rc=$rc $o"
jq 'del(.hotove.S2)' "$r/docs/.dalkove/srovnani.json" > "$tmp/j"; cp "$tmp/j" "$r/docs/.dalkove/srovnani.json"; sr hotovo spojeni; je 2 'spojeni je poslední, nehotové skupiny: S2$' && ok || ko "spojeni-predbehlo: rc=$rc $o"
sr hotovo S2; sr hotovo spojeni; je 0 'spojeni hotová · hotové 4 z 4$' && sr stav && je 0 '^srovnani: pripraveno · ' && ! radek '^postup:' && ok || ko "vse-hotove: rc=$rc $o"
[ "$(jq -c '.odkazy | keys' "$r/docs/.dalkove/srovnani.json")" = '["src/b.ts"]' ] && ok || ko "odkazy-v-zaznamu: $(cat "$r/docs/.dalkove/srovnani.json")"
echo navic >> "$r/src/b.test.ts"; echo prohlidka > "$r/docs/zaverecna-zprava.md"; sr dokonci; je 0 '^srovnani: hotovo · .* · konfliktů 10 · ' && ok || ko "mnoho-dokonci: rc=$rc $o"
# review po skupinách: každý soubor jednou, i volající, do kterého sáhl agent, a soubor, který v rozboru není; src/b.ts změnil jen přepis odkazu
[ "$(k_overeni | jq -c '[has("soubory"), .rozbor, (.skupiny | map([.nazev, .soubory]))]')" = "[false,\"$R\",[[\"Typy\",[\"src/k1.ts\",\"src/k2.ts\"]],[\"Filtry\",[\"src/a.ts\",\"src/k3.ts\",\"src/k4.ts\",\"src/k5.ts\"]],[\"Formulář\",[\"src/k6.ts\",\"src/k7.ts\",\"src/k8.ts\",\"src/mizi.ts\"]],[\"mimo skupiny rozboru\",[\"pnpm-lock.yaml\",\"src/b.test.ts\",\"src/oba.ts\"]]]]" ] && ok || ko "review-skupiny: $(k_overeni)"

echo "srovnani: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
