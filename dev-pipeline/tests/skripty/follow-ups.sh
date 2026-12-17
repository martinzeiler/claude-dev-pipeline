#!/usr/bin/env bash
# Funkční testy scripts/follow-ups.py nad syntetickým docs/follow-ups.md: značka osudu jako druhý token, položky bez osudu,
# přeškrtnuté se nepočítají, řez z nadpisu, kolečko, víceřádková položka, cesty, filtry --osud/--oblast/--rez/--text a --json,
# položky vzniklé od commitu (--od-commitu proti verzi souboru v commitu včetně necommitnutých, --beh s hashem z markeru běhu;
# stará položka přepsaná archivací odkazů, přeformátovaná, přesunutá nebo s dopsaným osudem nová není).
# Spusť: dev-pipeline/tests/skripty/follow-ups.sh
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); plugin=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/follow-ups-test.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
proj="$tmp/proj"; mkdir -p "$proj/docs"
pass=0; fail=0
ok() { pass=$((pass+1)); }; ko() { fail=$((fail+1)); echo "FAIL $*"; }
fu() { python3 -I "$plugin/scripts/follow-ups.py" "$@" 2>&1; }

cat > "$proj/docs/follow-ups.md" <<'EOF'
# Follow-ups

Kontinuální backlog napříč vizemi.

## Řez 03 Knihovna

- [řez 03 · api] [oprava] Odstranit past: roll-up v `apps/web/src/lib/hotelDestinationOptions.ts` bere
  jen první zemi; druhý řádek položky.
- [řez 03 · api] [oprava] `apps/web/src/lib/slugy.ts` nehlídá diakritiku.
- [řez 03 · web] [rozhodnutí] Majitel rozhodne, jestli „Další destinace“ řadit podle počtu zájezdů (Povolení P2).
- [řez 03 · obsah] [obsah] Texty pro 6 hotelů bez podkladů dodá majitel.
- ~~[řez 03 · web] [oprava] Hotovo `apps/web/src/a.ts`~~ VYŘEŠENO 2026-10-19: kolečko
- [řez 03 · web] Položka bez osudu ze staršího běhu v `apps/web/src/b.ts`.

## Řez 06 Lidé

- [E2E kosmetika řez 06] `ohlasy.mjs plochy` hlásí na `/` úsek `ohlasy-uvod`
- [řez 06 · web] [nápad] Rozbalovací medailonek by mohl mít animaci.
- Položka bez značky pod nadpisem řezu 06.

## Kolečko

- [kolečko · bezpečnost] [oprava] `apps/api/src/auth.ts` loguje token.
- [oprava] [kolečko · web] Osud jako první značka v `apps/web/src/c.ts`.
- [oprava] N3 (FOLLOW-UP z review) holý osud bez řezu v `apps/web/src/d.ts`.
- [nápad] [oprava] Dvě značky osudu: druhá se nebere jako oblast.
EOF

# 1. přehled: počty, uzavřené, seznam rozhodnutí
o=$(fu "$proj"); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q '^follow-ups: 12 otevřených položek, 1 uzavřených' && ok || ko "prehled-hlava: rc=$rc $o"
printf '%s' "$o" | grep -q '^\[rozhodnutí\] (1):' && printf '%s' "$o" | grep -q -- '- řez 03 · web: Majitel rozhodne' && ok || ko "prehled-rozhodnuti: $o"
printf '%s' "$o" | grep -q '3 položek bez osudu' && ok || ko "prehled-bez-osudu: $o"
printf '%s' "$o" | grep -E '^api ' | grep -q '  2$' && ok || ko "prehled-tabulka-api: $o"

# 2. --json: pole položek, řez z nadpisu, kolečko, víceřádková položka, cesty
j=$(fu "$proj" --json); rc=$?
[ $rc -eq 0 ] && [ "$(printf '%s' "$j" | jq -r '[.otevrene, .uzavrene, (.polozky | length)] | @csv')" = '12,1,12' ] && ok || ko "json-pocty: rc=$rc $j"
# osud jako první značka, holý osud bez řezu (řez z nadpisu, oblast ?), dvě značky osudu
[ "$(printf '%s' "$j" | jq -r '.polozky[] | select(.text | test("první značka")) | [.rez, .oblast, .osud] | @csv')" = '"kolecko","web","oprava"' ] && ok || ko "json-osud-prvni: $(printf '%s' "$j" | jq -c '.polozky[] | select(.text | test("první značka"))')"
[ "$(printf '%s' "$j" | jq -r '.polozky[] | select(.text | test("holý osud")) | [.rez, .oblast, .osud] | @csv')" = '"kolecko","?","oprava"' ] && ok || ko "json-osud-holy: $(printf '%s' "$j" | jq -c '.polozky[] | select(.text | test("holý osud"))')"
[ "$(printf '%s' "$j" | jq -r '.polozky[] | select(.text | test("Dvě značky")) | [.rez, .oblast, .osud, (.text | startswith("[oprava]"))] | @csv')" = '"kolecko","?","nápad",true' ] && ok || ko "json-osud-dvakrat: $(printf '%s' "$j" | jq -c '.polozky[] | select(.text | test("Dvě značky"))')"
[ "$(printf '%s' "$j" | jq -r '[.polozky[].oblast] | map(select(. == "oprava" or . == "nápad")) | length')" = 0 ] && ok || ko "json-osud-neni-oblast"
[ "$(printf '%s' "$j" | jq -r '.polozky[0] | [.rez, .oblast, .osud, (.cesty | join(",")), (.text | test("druhý řádek položky"))] | @csv')" = '"03","api","oprava","apps/web/src/lib/hotelDestinationOptions.ts",true' ] && ok || ko "json-prvni: $(printf '%s' "$j" | jq -c '.polozky[0]')"
[ "$(printf '%s' "$j" | jq -r '.polozky[] | select(.text | test("Položka bez značky")) | [.rez, .oblast, .osud] | @csv')" = '"06","?","bez osudu"' ] && ok || ko "json-bez-znacky"
[ "$(printf '%s' "$j" | jq -r '.polozky[] | select(.text | test("ohlasy.mjs")) | [.rez, .oblast] | @csv')" = '"06","E2E kosmetika"' ] && ok || ko "json-e2e-znacka: $(printf '%s' "$j" | jq -c '.polozky[] | select(.text | test("ohlasy"))')"
[ "$(printf '%s' "$j" | jq -r '.polozky[] | select(.oblast == "bezpečnost") | [.rez, .osud] | @csv')" = '"kolecko","oprava"' ] && ok || ko "json-kolecko"
[ "$(printf '%s' "$j" | jq -r '.pocty.api.oprava')" = 2 ] && ok || ko "json-pocty-api"

# 3. --osud oprava: seskupení podle oblasti a adresáře cesty
o=$(fu "$proj" --osud oprava); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q '^follow-ups: 5 otevřených' && printf '%s' "$o" | grep -q '^## api (2)' && printf '%s' "$o" | grep -q '^### apps/web/src/lib (2)' && printf '%s' "$o" | grep -q '^### apps/api/src (1)' && printf '%s' "$o" | grep -q '^## ? (1)' && ok || ko "osud-oprava: rc=$rc $o"
o=$(fu "$proj" --osud napad); printf '%s' "$o" | grep -q '^follow-ups: 2 otevřených' && ok || ko "osud-bez-diakritiky: $o"
o=$(fu "$proj" --osud 'bez osudu' --json); [ "$(printf '%s' "$o" | jq -r '.otevrene')" = 3 ] && ok || ko "osud-bez-osudu: $o"
o=$(fu "$proj" --osud neznamy); [ $? -eq 2 ] && ok || ko "osud-neznamy: $o"

# 4. --rez a --oblast
o=$(fu "$proj" --rez 6 --json); [ "$(printf '%s' "$o" | jq -r '.otevrene')" = 3 ] && ok || ko "rez-6: $o"
o=$(fu "$proj" --rez kolecko --json); [ "$(printf '%s' "$o" | jq -r '.otevrene')" = 4 ] && ok || ko "rez-kolecko: $o"
o=$(fu "$proj" --oblast WEB --json); [ "$(printf '%s' "$o" | jq -r '.otevrene')" = 4 ] && ok || ko "oblast-web: $o"

# 4b. --text: podřetězec textu za značkami bez ohledu na velikost písmen, v kombinaci s --osud; várky čitelnosti kolečka
cat > "$tmp/cit.md" <<'EOF'
## Řez 04 Přehled

- [řez 04 · E2E] [oprava] čitelnost: Přehled klienta: „hodnota 0“ bez jednotky (čte se jako nula korun)
- [řez 04 · E2E] [nápad] Čitelnost: nápad se stejným slovem, ale jiným osudem.
- [řez 04 · api] [oprava] `apps/api/src/a.ts` vrací 500.
- ~~[řez 04 · E2E] [oprava] čitelnost: Inbox: uzavřená položka~~ VYŘEŠENO 2026-11-01: kolečko

## Kolečko

- [kolečko · E2E] [oprava] čitelnost: Strategie: datum bez roku
EOF
o=$(fu "$proj" --soubor "$tmp/cit.md" --osud oprava --text 'čitelnost:' --json); rc=$?
[ $rc -eq 0 ] && [ "$(printf '%s' "$o" | jq -r '[.otevrene, ([.polozky[].rez] | join(","))] | @csv')" = '2,"04,kolecko"' ] && ok || ko "text-s-osudem: rc=$rc $o"
o=$(fu "$proj" --soubor "$tmp/cit.md" --text 'ČITELNOST:' --json); [ "$(printf '%s' "$o" | jq -r '.otevrene')" = 3 ] && ok || ko "text-velikost-pismen: $o"
o=$(fu "$proj" --soubor "$tmp/cit.md" --text 'nic takového' --json); [ "$(printf '%s' "$o" | jq -r '.otevrene')" = 0 ] && ok || ko "text-nic: $o"
o=$(fu "$proj" --text); [ $? -eq 2 ] && ok || ko "text-bez-hodnoty: $o"

# 4c. --od-commitu (1.13.0, B1): jen položky, které verze souboru v commitu neměla, včetně necommitnutých;
# starší položky se nevrátí, i když nesou stejné číslo řezu (číslo se mezi vizemi opakuje); kombinace s --osud a --text;
# neexistující hash a projekt bez gitu jsou kód 2 s hláškou, ne prázdný seznam
g="$tmp/git"; mkdir -p "$g/docs"
git -C "$g" init -q -b main; git -C "$g" config user.email t@t; git -C "$g" config user.name t; git -C "$g" config commit.gpgsign false
cat > "$g/docs/follow-ups.md" <<'EOF'
# Follow-ups

## Řez 01 Stará vize

- [řez 01 · api] [oprava] Stará oprava z minulé vize v `apps/api/src/stara.ts`.
- [řez 01 · web] [rozhodnutí] rozhodne orchestrátor: staré rozhodnutí.
- [řez 01 · E2E] [oprava] čitelnost: stará vada čitelnosti
EOF
git -C "$g" add -A; git -C "$g" commit -qm 'vize A'
start=$(git -C "$g" rev-parse HEAD)
cat >> "$g/docs/follow-ups.md" <<'EOF'

## Řez 01 Nová vize

- [řez 01 · api] [oprava] Nová oprava z běhu v `apps/api/src/nova.ts`,
  druhý řádek položky.
- [řez 01 · web] [rozhodnutí] rozhodne orchestrátor: nové rozhodnutí.
EOF
git -C "$g" add -A; git -C "$g" commit -qm 'vize B: řez 01'
printf '%s\n' '- [řez 01 · E2E] [oprava] čitelnost: necommitnutá vada čitelnosti' '- [kolečko · web] [nápad] Necommitnutý nápad.' >> "$g/docs/follow-ups.md"
o=$(fu "$g" --json); [ "$(printf '%s' "$o" | jq -r '[.otevrene, has("od_commitu")] | @csv')" = '7,false' ] && ok || ko "od-commitu-zaklad: $o"
o=$(fu "$g" --od-commitu "$start" --json); rc=$?
[ $rc -eq 0 ] && [ "$(printf '%s' "$o" | jq -r --arg h "$start" '[.otevrene, ([.polozky[].text | test("Nov|nové|necommitnut|Necommitnut")] | all), (.od_commitu == $h)] | @csv')" = '4,true,true' ] && ok || ko "od-commitu: rc=$rc $o"
printf '%s' "$o" | jq -e '[.polozky[].text] | any(test("Star|staré|stará"))' > /dev/null && ko "od-commitu-stare: $o" || ok
o=$(fu "$g" --od-commitu "$start" --osud oprava --json); [ "$(printf '%s' "$o" | jq -r '[.otevrene, ([.polozky[].radek] | join(","))] | @csv')" = '2,"11,14"' ] && ok || ko "od-commitu-osud: $o"
o=$(fu "$g" --od-commitu "$start" --osud oprava --text 'čitelnost:' --json); [ "$(printf '%s' "$o" | jq -r '[.otevrene, .polozky[0].text] | @csv')" = '1,"čitelnost: necommitnutá vada čitelnosti"' ] && ok || ko "od-commitu-osud-text: $o"
o=$(fu "$g" --od-commitu "$start" --osud rozhodnutí --text 'rozhodne orchestrátor' --rez 1 --json); [ "$(printf '%s' "$o" | jq -r '[.otevrene, .polozky[0].text] | @csv')" = '1,"rozhodne orchestrátor: nové rozhodnutí."' ] && ok || ko "od-commitu-rozhodnuti: $o"
o=$(fu "$g" --od-commitu "${start:0:10}"); rc=$?
[ $rc -eq 0 ] && printf '%s\n' "$o" | grep -q "^follow-ups: 4 otevřených položek, 0 uzavřených (docs/follow-ups.md); jen položky přidané od commitu ${start:0:10}\$" && ok || ko "od-commitu-text: rc=$rc $o"
# proti HEAD jen necommitnuté; bez změny od commitu nic (kód 0, prázdný seznam je tu pravda)
o=$(fu "$g" --od-commitu HEAD --json); [ "$(printf '%s' "$o" | jq -r '.otevrene')" = 2 ] && ok || ko "od-commitu-head: $o"
git -C "$g" add -A; git -C "$g" commit -qm 'vize B: follow-ups'
o=$(fu "$g" --od-commitu HEAD --json); rc=$?; [ $rc -eq 0 ] && [ "$(printf '%s' "$o" | jq -r '.otevrene')" = 0 ] && ok || ko "od-commitu-beze-zmeny: rc=$rc $o"
o=$(fu "$g" --od-commitu 0123456789abcdef0123456789abcdef01234567); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'follow-ups: --od-commitu: commit 0123456789abcdef0123456789abcdef01234567 v repozitáři .* neexistuje' && ok || ko "od-commitu-neexistuje: rc=$rc $o"
o=$(fu "$proj" --od-commitu "$start"); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'není git repozitář' && ok || ko "od-commitu-bez-gitu: rc=$rc $o"
o=$(fu "$g" --od-commitu); [ $? -eq 2 ] && ok || ko "od-commitu-bez-hodnoty: $o"
o=$(fu "$g" --od-commitu ''); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'chybí hash commitu' && ok || ko "od-commitu-prazdny: rc=$rc $o"
# soubor, který commit ještě neměl (první vize projektu, follow-ups vznikl v běhu): přidaný je celý
g2="$tmp/git2"; mkdir -p "$g2/docs"
git -C "$g2" init -q -b main; git -C "$g2" config user.email t@t; git -C "$g2" config user.name t; git -C "$g2" config commit.gpgsign false
echo x > "$g2/README.md"; git -C "$g2" add -A; git -C "$g2" commit -qm start
printf '%s\n' '# Follow-ups' '' '- [řez 01 · api] [oprava] První položka projektu.' > "$g2/docs/follow-ups.md"
o=$(fu "$g2" --od-commitu HEAD --json); rc=$?; [ $rc -eq 0 ] && [ "$(printf '%s' "$o" | jq -r '.otevrene')" = 1 ] && ok || ko "od-commitu-novy-soubor: rc=$rc $o"

# projekt v podadresáři repozitáře (monorepo): cesta souboru se bere od kořene repozitáře
g3="$tmp/git3"; mkdir -p "$g3/projekt/docs"
git -C "$g3" init -q -b main; git -C "$g3" config user.email t@t; git -C "$g3" config user.name t; git -C "$g3" config commit.gpgsign false
printf '%s\n' '# Follow-ups' '' '- [řez 01 · api] [oprava] Stará položka.' > "$g3/projekt/docs/follow-ups.md"
git -C "$g3" add -A; git -C "$g3" commit -qm start
printf '%s\n' '- [řez 02 · api] [oprava] Nová položka.' >> "$g3/projekt/docs/follow-ups.md"
o=$(fu "$g3/projekt" --od-commitu HEAD --json); rc=$?; [ $rc -eq 0 ] && [ "$(printf '%s' "$o" | jq -r '[.otevrene, .polozky[0].rez] | @csv')" = '1,"02"' ] && ok || ko "od-commitu-podadresar: rc=$rc $o"

# 4d. --beh: hash vezme z docs/.orchestrator-run (start_commit); bez markeru, bez start_commit a spolu s --od-commitu kód 2
o=$(fu "$g" --beh); rc=$?
[ $rc -eq 2 ] && [ "$o" = 'follow-ups: --beh: chybí docs/.orchestrator-run (běh neběží nebo je uklizený); hash dej přes --od-commitu <hash>' ] && ok || ko "beh-bez-markeru: rc=$rc $o"
jq -n '{session_id:"s", vize:"docs/vize/v.md", slug:"v"}' > "$g/docs/.orchestrator-run"
o=$(fu "$g" --beh); rc=$?
[ $rc -eq 2 ] && [ "$o" = 'follow-ups: --beh: docs/.orchestrator-run nenese start_commit (běh založil starší setup); hash dej přes --od-commitu <hash>' ] && ok || ko "beh-bez-start-commit: rc=$rc $o"
echo '{neni' > "$g/docs/.orchestrator-run"
o=$(fu "$g" --beh); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q -- '--beh: docs/.orchestrator-run není čitelný JSON' && ok || ko "beh-nevalidni-marker: rc=$rc $o"
jq -n --arg c "$start" '{session_id:"s", vize:"docs/vize/v.md", slug:"v", start_commit:$c, cesta:"plna"}' > "$g/docs/.orchestrator-run"
o=$(fu "$g" --beh --json); rc=$?
[ $rc -eq 0 ] && [ "$(printf '%s' "$o" | jq -r --arg h "$start" '[.otevrene, (.od_commitu == $h)] | @csv')" = '4,true' ] && ok || ko "beh: rc=$rc $o"
o=$(fu "$g" --beh --osud oprava --text 'čitelnost:' --json); [ "$(printf '%s' "$o" | jq -r '.otevrene')" = 1 ] && ok || ko "beh-s-filtry: $o"
o=$(fu "$g" --beh --rez kolecko --oblast web); rc=$?; [ $rc -eq 0 ] && printf '%s' "$o" | grep -q '^follow-ups: 1 otevřených položek' && ok || ko "beh-rez-oblast: rc=$rc $o"
o=$(fu "$g" --beh --od-commitu "$start"); rc=$?
[ $rc -eq 2 ] && [ "$o" = 'follow-ups: --beh a --od-commitu nejdou dohromady (--beh bere hash z docs/.orchestrator-run)' ] && ok || ko "beh-s-od-commitu: rc=$rc $o"
jq -n '{session_id:"s", start_commit:"0123456789abcdef0123456789abcdef01234567"}' > "$g/docs/.orchestrator-run"
o=$(fu "$g" --beh); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q -- 'follow-ups: --beh: commit 0123456789abcdef0123456789abcdef01234567 .* neexistuje' && ok || ko "beh-neexistujici-commit: rc=$rc $o"

# 4e. položka vzniklá v běhu se pozná podle textu, ne podle čísla řádku (review 1.13.0, C1): setup bere start_commit před svým
# commitem a v něm odkazy-archivu.py přepíše v živém follow-ups odkazy na archiv; formátovač a sklizeň staré položky
# přeformátují a přesunou. Nic z toho starou položku nedělá novou
g4="$tmp/git4"; mkdir -p "$g4/docs/e2e" "$g4/docs/prd" "$g4/docs/vize"
gg() { git -C "$g4" "$@"; }
gg init -q -b main; gg config user.email t@t; gg config user.name t; gg config commit.gpgsign false
printf 'scénář\n' > "$g4/docs/e2e/rez-01.md"; printf 'prd\n' > "$g4/docs/prd/rez-01-a.md"
cat > "$g4/docs/follow-ups.md" <<'EOF'
# Follow-ups

## Řez 01 Stará vize

- [řez 01 · web] [oprava] stará položka, viz docs/e2e/rez-01.md
- [řez 01 · api] [oprava] jiná stará položka podle `docs/prd/rez-01-a.md` a dávného docs/archive/pradavna/e2e/rez-07.md
* [řez 01 · api] [oprava] stará položka s hvězdičkou a dlouhým textem,
  který pokračuje na druhém řádku
  a na třetím řádku v `apps/api/src/a.ts`
- [řez 01 · web] Stará položka bez osudu.
- [řez 01 · web] [oprava] Stará položka, kterou běh přeškrtne.
- [řez 01 · web] [oprava] Položka se stejným začátkem: původní znění.
- [řez 01 · web] [nápad] Stejný text dvakrát.

## Řez 02 Stará vize

- [řez 02 · web] [oprava] Stará položka, kterou sklizeň přesune.
EOF
gg add -A; gg commit -qm 'vize v1'
sc4=$(gg rev-parse HEAD)
# setup: přepis odkazů skriptem (volá ho orchestrate-setup.sh před přesunem dokumentů) a archivace v1, jedním commitem
oa=$(python3 -I "$plugin/scripts/odkazy-archivu.py" "$g4" v1 docs/vize/v2.md 2>&1)
mkdir -p "$g4/docs/archive/v1"; gg mv docs/e2e docs/archive/v1/e2e; gg mv docs/prd docs/archive/v1/prd
grep -q 'viz docs/archive/v1/e2e/rez-01.md' "$g4/docs/follow-ups.md" && grep -q '`docs/archive/v1/prd/rez-01-a.md`' "$g4/docs/follow-ups.md" && ok || ko "archivace-prepsala-follow-ups: $oa $(cat "$g4/docs/follow-ups.md")"
gg add -A; gg commit -qm 'běh: start vize v2 (archiv:v1)'
o=$(fu "$g4" --od-commitu "$sc4" --json); rc=$?
[ $rc -eq 0 ] && [ "$(printf '%s' "$o" | jq -r '.otevrene')" = 0 ] && ok || ko "po-archivaci-nic-noveho: rc=$rc $o"
# běh: formátovač (jiná odrážka, mezery, zalomení a odsazení pokračování), dopsaný osud, přeškrtnutí, přesun a nové položky
cat > "$g4/docs/follow-ups.md" <<'EOF'
# Follow-ups

## Řez 02 Stará vize

## Řez 01 Stará vize

-   [řez 01 · web] [oprava] stará položka, viz docs/archive/v1/e2e/rez-01.md
- [řez 01 · api] [oprava] jiná stará položka podle `docs/archive/v1/prd/rez-01-a.md`
    a dávného docs/archive/pradavna/e2e/rez-07.md
- [řez 01 · api] [oprava] stará položka s hvězdičkou a dlouhým textem, který pokračuje
    na druhém řádku a na třetím řádku
    v `apps/api/src/a.ts`
- [řez 01 · web] [nápad] Stará položka bez osudu.
- ~~[řez 01 · web] [oprava] Stará položka, kterou běh přeškrtne.~~ VYŘEŠENO 2026-12-17: kolečko
- [řez 01 · web] [oprava] Položka se stejným začátkem: původní znění.
- [řez 01 · web] [nápad] Stejný text dvakrát.
- [řez 02 · web] [oprava] Stará položka, kterou sklizeň přesune.

## Řez 01 Nová vize

- [řez 01 · web] [oprava] Položka se stejným začátkem: nové znění z běhu.
- [řez 01 · web] [oprava] Nová položka běhu, viz docs/e2e/rez-01.md
- [řez 01 · web] [nápad] Stejný text dvakrát.
EOF
gg add -A; gg commit -qm 'feat: řez 01'
printf '%s\n' '- [řez 01 · api] [oprava] Necommitnutá položka běhu.' >> "$g4/docs/follow-ups.md"
o=$(fu "$g4" --od-commitu "$sc4" --json); rc=$?
[ $rc -eq 0 ] && [ "$(printf '%s' "$o" | jq -c '[.polozky[].text]')" = '["Položka se stejným začátkem: nové znění z běhu.","Nová položka běhu, viz docs/e2e/rez-01.md","Stejný text dvakrát.","Necommitnutá položka běhu."]' ] && ok || ko "jen-nove-podle-textu: rc=$rc $(printf '%s' "$o" | jq -c '[.polozky[].text]')"
[ "$(printf '%s' "$o" | jq -c '[.polozky[].radek]')" = '[21,22,23,24]' ] && ok || ko "nove-radky: $(printf '%s' "$o" | jq -c '[.polozky[] | [.radek, .text]]')"
for t in 'stará položka, viz' 'jiná stará položka' 'hvězdičkou' 'bez osudu' 'přeškrtne' 'původní znění' 'sklizeň přesune'; do
  printf '%s' "$o" | jq -e --arg t "$t" '[.polozky[].text] | any(contains($t))' > /dev/null && ko "stara-polozka-jako-nova ($t): $(printf '%s' "$o" | jq -c '[.polozky[].text]')" || ok
done
o=$(fu "$g4" --od-commitu "$sc4" --osud oprava); rc=$?
[ $rc -eq 0 ] && printf '%s\n' "$o" | grep -q '^follow-ups: 3 otevřených položek, 1 uzavřených (docs/follow-ups.md); jen položky přidané od commitu ' && ok || ko "jen-nove-opravy: rc=$rc $o"
# --beh jde stejnou cestou (hash z markeru); bez volby je vidět všech 11 otevřených
jq -n --arg c "$sc4" '{session_id:"s", vize:"docs/vize/v2.md", slug:"v2", start_commit:$c, cesta:"plna"}' > "$g4/docs/.orchestrator-run"
o=$(fu "$g4" --beh --json); [ "$(printf '%s' "$o" | jq -r '.otevrene')" = 4 ] && ok || ko "beh-podle-textu: $o"
o=$(fu "$g4" --json); [ "$(printf '%s' "$o" | jq -r '[.otevrene, .uzavrene] | @csv')" = '11,1' ] && ok || ko "bez-volby-vse: $o"

# 5. chybějící soubor a --help
o=$(fu "$tmp/neni"); [ $? -eq 2 ] && ok || ko "chybi-soubor: $o"
o=$(fu --help); [ $? -eq 0 ] && printf '%s' "$o" | grep -q -- '--osud' && printf '%s' "$o" | grep -q -- '--od-commitu <hash> | --beh' && ok || ko "help: $o"

echo "follow-ups: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
