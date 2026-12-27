#!/usr/bin/env bash
# Funkční testy scripts/cesta-behu.py (1.13.0, A2, A3 a A5): měření cesty běhu nad vizí, nad výsledkem bloku PRD a nad
# skutečným diffem v dočasném git repu. Řádek „cesta: lehká|plná · <důvody>“, kódy 0 (lehká drží), 10 (plná), 2 (chyba vstupu);
# prahy 1 000 / 2 000 / 2 500 řádků, migrace, kritické cesty (seznam JSON s globy), projekt bez seznamu, handoff s plnou cestou.
# Spusť: bash dev-pipeline/tests/skripty/cesta-behu.sh
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../spolecne.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); plugin=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/cesta-behu-test.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); }; ko() { fail=$((fail+1)); echo "FAIL $*"; }
cb() { DEV_PIPELINE_TRANSCRIPTS="$tmp/tr" python3 -I "$plugin/scripts/cesta-behu.py" "$@" 2>&1; }
# je <jméno> <čekaný kód> <čekaný podřetězec>…: poslední volání cb v $o a $rc
je() { local n=$1 k=$2; shift 2; local t; [ "$rc" -eq "$k" ] || { ko "$n: rc=$rc čekáno $k: $o"; return; }
  for t in "$@"; do printf '%s' "$o" | grep -qF -- "$t" || { ko "$n: chybí „${t}“: $o"; return; }; done; ok; }
neni() { printf '%s' "$o" | grep -qF -- "$2" && ko "$1: nemá nést „${2}“: $o" || ok; }

# ---------- režim vize ----------
vize() { # soubor, řádek cesty (prázdný = bez řádku), odhady oddělené středníkem
  { printf '# Vize\n\n## 2. Cíle\n\n- **C1 Cíl.** Text.\n\n## 8b. Provozní poznámky pro orchestrátora\n\n- **Čekání na čas:** žádné\n'
    [ -n "$2" ] && printf '%s\n' "$2"
    printf -- '- **Merge do main po běhu:** ano\n\n## 9. Plán řezů\n\n| # | Název | Body vize | Odhad řádků | Definice hotového | Závislosti | Poznámka |\n|---|---|---|---|---|---|---|\n'
    local i=0 x; IFS=';' read -ra xs <<< "$3"; for x in "${xs[@]}"; do i=$((i+1)); printf '| %s | Řez %s | C1 | %s | hotovo | – | |\n' "$i" "$i" "$x"; done
  } > "$tmp/$1.md"; }
vize lehka '- **Cesta běhu:** lehká (jeden řez, bez migrace, mimo kritické cesty, odhad ~800 ř.)' '~800'
o=$(cb vize "$tmp/lehka.md"); rc=$?
[ $rc -eq 0 ] && [ "$o" = 'cesta: lehká · řádek Cesta běhu: lehká · plán má jeden řez · odhad 800 ř. do 1 000' ] && ok || ko "vize-lehka: rc=$rc $o"
vize prah '**Cesta běhu:** LEHKÁ (bez odrážky, na prahu)' '1 000'
o=$(cb vize "$tmp/prah.md"); rc=$?; je vize-na-prahu 0 'cesta: lehká · ' 'odhad 1 000 ř. do 1 000'
vize nad '- **Cesta běhu:** lehká (jeden řez)' '~1,2 k'
o=$(cb vize "$tmp/nad.md"); rc=$?; je vize-nad-prahem 10 'cesta: plná · odhad řezu 1 1 200 ř. nad 1 000'
neni vize-nad-prahem-jen-duvody 'plán má jeden řez'
vize dva '- **Cesta běhu:** lehká (dva řezy)' '~400;~300'
o=$(cb vize "$tmp/dva.md"); rc=$?; je vize-dva-rezy 10 'cesta: plná · plán má víc řezů (2; lehká má jeden)'
vize plna '- **Cesta běhu:** plná (řez nese migraci)' '~800'
o=$(cb vize "$tmp/plna.md"); rc=$?; je vize-plna 10 'cesta: plná · řádek Cesta běhu: plná'
vize bez '' '~800'
o=$(cb vize "$tmp/bez.md"); rc=$?; je vize-bez-radku 10 'cesta: plná · vize nemá řádek Cesta běhu (vize bez řádku je plná)'
vize slovo '- **Cesta běhu:** rychlá (jeden řez)' '~800'
o=$(cb vize "$tmp/slovo.md"); rc=$?; je vize-jine-slovo 10 'cesta: plná · řádek Cesta běhu nese „rychlá“'
printf '# Vize\n\n## 8b. Provozní poznámky pro orchestrátora\n\n- **Cesta běhu:** lehká (bez plánu)\n' > "$tmp/bezplanu.md"
o=$(cb vize "$tmp/bezplanu.md"); rc=$?; je vize-bez-planu 2 'cesta-behu: ' 'nemá v Plánu řezů žádný řádek'
o=$(cb vize "$tmp/neni.md"); rc=$?; je vize-chybi-soubor 2 'cesta-behu: vize nejde číst'
neni vize-chyba-bez-radku-cesty 'cesta: '

# ---------- projekt: dočasné repo s větví vize ----------
p="$tmp/proj"; mkdir -p "$p/docs" "$p/apps/web/src/app/[slug]" "$p/apps/api/src/auth" "$p/apps/api/src/lib"
g() { git -C "$p" "$@"; }
g init -q -b main; g config user.email t@t; g config user.name t; g config commit.gpgsign false
printf 'a\nb\nc\n' > "$p/apps/api/src/lib/stary.ts"; echo x > "$p/README.md"; printf 'docs/.*\n' > "$p/.gitignore"
printf 'kriticke-cesty.json\nspatny.json\n' >> "$p/.git/info/exclude"   # seznamy testu nejsou součást diffu řezu
g add -A; g commit -qm start
g checkout -q -b vize/v
radky() { seq 1 "$1"; }   # soubor o N řádcích
handoff() { printf '%s\n' '# Běh vize v' 'stav běhu: běží workflow blok-stavby řez 01 (task x)' "$@" 'branch: vize/v · vize: docs/vize/v.md' '' '## Plán (živá kopie)' '' 'cesta: tenhle řádek pod nadpisem se nečte' > "$p/docs/handoff.md"; }
handoff 'cesta: lehká'

# diff pod prahem: docs/ a lock soubory se nepočítají, binární soubor má 0 řádků
radky 1300 > "$p/apps/web/src/a.ts"; radky 9000 > "$p/docs/journal.md"; radky 5000 > "$p/pnpm-lock.yaml"; radky 4000 > "$p/Cargo.lock"
printf '\000\001\002' > "$p/apps/web/obr.bin"
g add -A -f; g commit -qm 'feat: řez 01'
mb=$(g merge-base HEAD main)
o=$(cb diff "$p"); rc=$?
[ $rc -eq 0 ] && [ "$o" = "cesta: lehká · diff 1 300 ř. do 2 500 (souborů mimo docs/ a lock soubory: 2; proti main@${mb:0:8}) · bez migrace · kritické cesty: projekt seznam nemá, podmínka se neuplatní" ] && ok || ko "diff-pod-prahem: rc=$rc $o"
# necommitnutá změna se nepočítá (měří se po commitu řezu)
radky 3000 > "$p/apps/web/src/necommitnuto.ts"
o=$(cb diff "$p"); rc=$?; je diff-necommitnute 0 'diff 1 300 ř. do 2 500'
rm -f "$p/apps/web/src/necommitnuto.ts"
# přesun souboru se počítá dvakrát (smazání i přidání), změna na hraně prahu ještě drží, řádek nad ním už ne
g checkout -q -b prah
g mv apps/api/src/lib/stary.ts apps/api/src/lib/novy.ts; radky 1194 > "$p/apps/web/src/b.ts"; g add -A; g commit -qm 'refactor: přesun'
o=$(cb diff "$p"); rc=$?; je diff-na-prahu 0 'cesta: lehká · diff 2 500 ř. do 2 500 (souborů mimo docs/ a lock soubory: 5; proti main@'
echo navic >> "$p/apps/web/src/b.ts"; g commit -qam 'fix: řádek navíc'
o=$(cb diff "$p"); rc=$?; je diff-nad-prahem 10 'cesta: plná · diff 2 501 ř. nad 2 500' 'kritické cesty: projekt seznam nemá, podmínka se neuplatní'
neni diff-nad-prahem-jen-duvody 'bez migrace'
g checkout -q vize/v

# migrace: komponenta cesty migrations nebo přípona .sql (pravidlo je_migrace z odkazy-archivu.py)
g checkout -q -b migrace; mkdir -p "$p/migrations"; echo 'create table t (id int);' > "$p/migrations/0001.sql"; g add -A; g commit -qm 'feat: migrace'
o=$(cb diff "$p"); rc=$?; je diff-migrace 10 'cesta: plná · diff nese migraci (migrations/0001.sql)'
g checkout -q vize/v; g checkout -q -b migrace-ts; mkdir -p "$p/apps/api/src/db/migrations"; echo 'export const up = 1' > "$p/apps/api/src/db/migrations/003.ts"; g add -A; g commit -qm 'feat: migrace ts'
o=$(cb diff "$p"); rc=$?; je diff-migrace-adresar 10 'diff nese migraci (apps/api/src/db/migrations/003.ts)'
g checkout -q vize/v

# seznam kritických cest: JSON pole položek {nazev, soubory: [globy]}; další pole položky se nečtou, položka bez souborů se přeskočí
cat > "$p/kriticke-cesty.json" <<'EOF'
[
  {"nazev": "Přihlášení", "soubory": ["apps/api/src/auth/**", "apps/web/src/app/login/*.tsx"], "adresa": "https://example.test/login", "kroky": ["otevři"]},
  {"nazev": "Detail zájezdu", "soubory": ["apps/web/src/app/[slug]/page.tsx"]},
  {"nazev": "Platba", "soubory": ["apps/api/src/platba?.ts", "./packages/platby/"]},
  {"nazev": "Jen vnější hlídání", "adresa": "https://example.test/stav"}
]
EOF
jq -n '{vize:"/p/docs/vize/v.md", kriticke_cesty_seznam:"kriticke-cesty.json"}' > "$p/docs/.run-args.json"
o=$(cb diff "$p"); rc=$?; je diff-seznam-nezasazeny 0 'cesta: lehká · ' 'kritické cesty: změněné soubory mimo seznam (4)'
neni diff-seznam-bez-vety 'projekt seznam nemá'
zasah() { # větev, soubor, čekaný důvod (prázdný = nezasaženo)
  g checkout -q vize/v; g checkout -q -b "$1"; mkdir -p "$p/$(dirname "$2")"; echo x > "$p/$2"; g add -A; g commit -qm "feat: $1"
  o=$(cb diff "$p"); rc=$?
  if [ -n "$3" ]; then je "kriticka-$1" 10 "cesta: plná · zásah do kritické cesty ($3)"; else je "kriticka-$1" 0 'cesta: lehká · ' 'kritické cesty: změněné soubory mimo seznam (5)'; fi
  g checkout -q vize/v; }
zasah hluboko 'apps/api/src/auth/session/token.ts' 'Přihlášení: apps/api/src/auth/session/token.ts'      # ** překročí lomítko
zasah login 'apps/web/src/app/login/form.tsx' 'Přihlášení: apps/web/src/app/login/form.tsx'
zasah login-hloubeji 'apps/web/src/app/login/casti/form.tsx' ''                                             # * lomítko nepřekročí
zasah login-pripona 'apps/web/src/app/login/form.ts' ''
zasah zavorky 'apps/web/src/app/[slug]/page.tsx' 'Detail zájezdu: apps/web/src/app/[slug]/page.tsx'       # hranaté závorky doslova
zasah zavorky-jine 'apps/web/src/app/s/page.tsx' ''
zasah otaznik 'apps/api/src/platba2.ts' 'Platba: apps/api/src/platba2.ts'
zasah otaznik-vic 'apps/api/src/platba22.ts' ''
zasah adresar 'packages/platby/src/karta.ts' 'Platba: packages/platby/src/karta.ts'                          # glob adresáře platí i pod ním
zasah vedle 'apps/api/src/authx/a.ts' ''
# seznam jmenovaný a nečitelný nebo v jiném tvaru je chyba vstupu, ne tiché „projekt seznam nemá“
jq -n '{kriticke_cesty_seznam:"neni.json"}' > "$p/docs/.run-args.json"
o=$(cb diff "$p"); rc=$?; je seznam-chybi 2 'cesta-behu: seznam kritických cest neni.json nejde přečíst'
echo '{"cesty": []}' > "$p/spatny.json"; jq -n '{kriticke_cesty_seznam:"spatny.json"}' > "$p/docs/.run-args.json"
o=$(cb diff "$p"); rc=$?; je seznam-neni-pole 2 'musí být JSON pole položek {nazev, soubory: [globy]}'
echo '[{"nazev": "x", "soubory": "apps/**"}]' > "$p/spatny.json"
o=$(cb diff "$p"); rc=$?; je seznam-soubory-tvar 2 'položka 0 má soubory v jiném tvaru než seznam globů'
echo '{neni' > "$p/spatny.json"
o=$(cb diff "$p"); rc=$?; je seznam-nevalidni 2 'není validní JSON'
rm -f "$p/spatny.json"

# base: --base, jinak pole base v docs/.run-args.json, jinak main; neznámá větev a adresář bez gitu jsou chyba vstupu
g branch zaklad vize/v
jq -n '{base:"zaklad"}' > "$p/docs/.run-args.json"
o=$(cb diff "$p"); rc=$?; je base-z-run-args 0 'diff 0 ř. do 2 500 (souborů mimo docs/ a lock soubory: 0; proti zaklad@'
o=$(cb diff "$p" --base main); rc=$?; je base-z-volby 0 'diff 1 300 ř. do 2 500' 'proti main@'
o=$(cb diff "$p" --base neni-vetev); rc=$?; je base-neznama 2 'cesta-behu: git merge-base HEAD neni-vetev selhal'
o=$(cb diff "$p" --base -x); rc=$?; je base-volba 2 'base musí být jméno větve nebo commit'
rm -f "$p/docs/.run-args.json"
mkdir -p "$tmp/bezgitu/docs"
o=$(cb diff "$tmp/bezgitu"); rc=$?; je diff-bez-gitu 2 'není git repozitář'
o=$(cb diff "$tmp/neni-adresar"); rc=$?; je diff-bez-adresare 2 'není adresář projektu'
o=$(cb diff "$p" --neznama x); rc=$?; je diff-neznama-volba 2 'neznámý nebo neúplný argument --neznama'

# handoff: plná vrací 10 bez měření (zpět na lehkou se nepřechází), handoff bez řádku je plná, údržba je chyba vstupu;
# bez docs/handoff.md skript měří
handoff 'cesta: plná (od 2026-12-17: diff 2 700 ř. nad 2 500)'
o=$(cb diff "$p"); rc=$?
[ $rc -eq 10 ] && [ "$o" = 'cesta: plná · handoff nese cesta: plná (od 2026-12-17: diff 2 700 ř. nad 2 500), měření se nekoná' ] && ok || ko "handoff-plna-diff: rc=$rc $o"
handoff 'cesta: plná'
o=$(cb diff "$p"); rc=$?; [ $rc -eq 10 ] && [ "$o" = 'cesta: plná · handoff nese cesta: plná, měření se nekoná' ] && ok || ko "handoff-plna-holá: rc=$rc $o"
handoff
o=$(cb diff "$p"); rc=$?; je handoff-bez-radku 10 'cesta: plná · handoff nemá řádek cesta (běh bez řádku je na plné cestě), měření se nekoná'
handoff 'cesta: údržba'
o=$(cb diff "$p"); rc=$?; je handoff-udrzba 2 'cesta-behu: docs/handoff.md nese cesta: údržba'
rm -f "$p/docs/handoff.md"
o=$(cb diff "$p"); rc=$?; je bez-handoffu-meri 0 'cesta: lehká · diff 1 300 ř. do 2 500'
handoff 'cesta: lehká'

# ---------- režim prd: výsledek bloku PRD ze souboru běhu Workflow (návrat podle kontraktu: casti_pocet, odhad_radku,
# migrace, lesen, rozdelit_navrh nahoře, stavba.soubory_rezu) ----------
wfd="$tmp/tr/-p/sess-c/workflows"; mkdir -p "$wfd"
jq -n '{session_id:"sess-c", vize:"docs/vize/v.md", slug:"v", start_commit:"abc", cesta:"lehka"}' > "$p/docs/.orchestrator-run"
beh() { jq -n --argjson r "$2" '{status:"completed", workflowName:"blok-prd", args:{rez:"01"}, result:$r}' > "$wfd/wf_$1.json"; }
ZAKLAD='{"ok":true,"rez":"01","prd_path":"/p/docs/prd/rez-01.md","casti_pocet":0,"odhad_radku":1300,"migrace":false,"bezpecnostni_dosah":{"ano":false,"duvod":""},"lesen":false,"rozdelit_navrh":"","stavba":{"rez":"01","prd_path":"/p/docs/prd/rez-01.md","casti":[],"soubory_rezu":["apps/web/src/a.ts","`apps/web/src/b.ts` (nový)","./apps/api/src/lib/novy.ts"]}}'
uprav() { jq -cn --argjson z "$ZAKLAD" "\$z | $1"; }
beh ok "$ZAKLAD"
o=$(cb prd "$p" 1 --prd-run wf_ok); rc=$?
[ $rc -eq 0 ] && [ "$o" = 'cesta: lehká · řez bez částí · odhad PRD 1 300 ř. do 2 000 · bez migrace · není lešení · bez návrhu rozdělit · kritické cesty: projekt seznam nemá, podmínka se neuplatní' ] && ok || ko "prd-lehka: rc=$rc $o"
o=$(cb prd "$p" 01 --prd-run ok); rc=$?; je prd-run-bez-predpony 0 'cesta: lehká · '
beh casti "$(uprav '.casti_pocet = 3 | .odhad_radku = 4200')"
o=$(cb prd "$p" 1 --prd-run wf_casti); rc=$?; je prd-s-castmi 10 'cesta: plná · řez s částmi (3; lehká je řez bez částí) · odhad PRD 4 200 ř. nad 2 000'
beh odhad "$(uprav '.odhad_radku = 2001')"
o=$(cb prd "$p" 1 --prd-run wf_odhad); rc=$?; je prd-odhad-nad 10 'cesta: plná · odhad PRD 2 001 ř. nad 2 000'
beh odhad-prah "$(uprav '.odhad_radku = 2000')"
o=$(cb prd "$p" 1 --prd-run wf_odhad-prah); rc=$?; je prd-odhad-na-prahu 0 'odhad PRD 2 000 ř. do 2 000'
beh migrace "$(uprav '.migrace = true')"
o=$(cb prd "$p" 1 --prd-run wf_migrace); rc=$?; je prd-migrace 10 'cesta: plná · řez nese migraci databáze'
beh lesen "$(uprav '.lesen = true')"
o=$(cb prd "$p" 1 --prd-run wf_lesen); rc=$?; je prd-lesen 10 'cesta: plná · řez je lešení'
beh rozdelit "$(uprav '.faze = "architekt" | .rozdelit_navrh = "rozděl na dva"')"
o=$(cb prd "$p" 1 --prd-run wf_rozdelit); rc=$?; je prd-rozdelit 10 'cesta: plná · architekt navrhuje řez rozdělit'
# pole, která blok PRD ještě nenese (starší blok), a prázdné odhad_radku jsou „nezjištěno“ a cestu nemění; části se dopočítají
# ze stavba.casti
beh stary "$(uprav 'del(.casti_pocet, .migrace, .lesen, .rozdelit_navrh, .stavba.soubory_rezu) | .odhad_radku = null')"
jq -n '{kriticke_cesty_seznam:"kriticke-cesty.json"}' > "$p/docs/.run-args.json"
o=$(cb prd "$p" 1 --prd-run wf_stary); rc=$?
[ $rc -eq 0 ] && [ "$o" = 'cesta: lehká · řez bez částí · odhad řádků: nezjištěno (výsledek nese odhad_radku prázdné) · migrace: nezjištěno (výsledek pole nenese) · lesen: nezjištěno (výsledek pole nenese) · rozdelit_navrh: nezjištěno (výsledek pole nenese) · kritické cesty: nezjištěno (výsledek nenese stavba.soubory_rezu)' ] && ok || ko "prd-nezjisteno: rc=$rc $o"
# výsledek bez základních polí bloku PRD (počet nebo seznam částí, klíč odhad_radku) není „lehká s nezjištěnými poli“, ale
# chyba vstupu, která jmenuje, co chybí (review 1.13.0, C2)
beh bez-casti "$(uprav 'del(.casti_pocet, .stavba.casti)')"
o=$(cb prd "$p" 1 --prd-run wf_bez-casti); rc=$?; je prd-bez-poctu-casti 2 'cesta-behu: výsledek nenese základní pole bloku PRD: počet částí (casti_pocet) ani seznam částí (stavba.casti). Cesta se měří nad výsledkem bloku PRD'
neni prd-bez-poctu-casti-bez-radku 'cesta: '
beh bez-odhadu "$(uprav 'del(.odhad_radku)')"
o=$(cb prd "$p" 1 --prd-run wf_bez-odhadu); rc=$?; je prd-bez-odhadu 2 'cesta-behu: výsledek nenese základní pole bloku PRD: odhad_radku. Cesta se měří'
beh prazdny '{"ok":true,"rez":"01"}'
o=$(cb prd "$p" 1 --prd-run wf_prazdny); rc=$?; je prd-bez-zakladnich-poli 2 'výsledek nenese základní pole bloku PRD: počet částí (casti_pocet) ani seznam částí (stavba.casti); odhad_radku.'
echo '{}' > "$tmp/prazdny.json"
o=$(cb prd "$p" 1 --prd-vysledek "$tmp/prazdny.json"); rc=$?; je prd-vysledek-prazdny 2 'výsledek nenese základní pole bloku PRD: počet částí (casti_pocet) ani seznam částí (stavba.casti); odhad_radku.'
echo '{"casti":[]}' > "$tmp/jen-casti.json"
o=$(cb prd "$p" 1 --prd-vysledek "$tmp/jen-casti.json"); rc=$?; je prd-vysledek-bez-prd-path 2 'výsledek nenese základní pole bloku PRD'
# soubor jen s objektem stavba (tvar, který bere i args-bloku.py): části a soubory se čtou z něj, odhad_radku v něm není
echo '{"rez":"01","prd_path":"/p/x.md","casti":[{"id":"K1","soubory":["apps/api/src/auth/x.ts"]},{"id":"K2"},{"id":"K3"}],"soubory_rezu":["apps/api/src/auth/x.ts"]}' > "$tmp/st.json"
o=$(cb prd "$p" 1 --prd-vysledek "$tmp/st.json"); rc=$?
je prd-jen-stavba-s-castmi 10 'cesta: plná · řez s částmi (3; lehká je řez bez částí) · zásah do kritické cesty (Přihlášení: apps/api/src/auth/x.ts) · odhad řádků: nezjištěno (objekt stavba odhad_radku nenese)'
echo '{"rez":"01","prd_path":"/p/x.md","casti":[{"id":"K1","soubory":["apps/web/src/a.ts"]},{"id":"K2","soubory":["apps/api/src/auth/login.ts","apps/web/src/b.ts"]}]}' > "$tmp/st-bez-souboru.json"
o=$(cb prd "$p" 1 --prd-vysledek "$tmp/st-bez-souboru.json"); rc=$?; je prd-jen-stavba-soubory-casti 10 'řez s částmi (2; lehká je řez bez částí) · zásah do kritické cesty (Přihlášení: apps/api/src/auth/login.ts)'
echo '{"rez":"01","prd_path":"/p/x.md","casti":[],"soubory_rezu":["apps/web/src/a.ts"]}' > "$tmp/st-maly.json"
o=$(cb prd "$p" 1 --prd-vysledek "$tmp/st-maly.json"); rc=$?
[ $rc -eq 0 ] && [ "$o" = 'cesta: lehká · řez bez částí · odhad řádků: nezjištěno (objekt stavba odhad_radku nenese) · migrace: nezjištěno (výsledek pole nenese) · lesen: nezjištěno (výsledek pole nenese) · rozdelit_navrh: nezjištěno (výsledek pole nenese) · kritické cesty: soubory řezu podle PRD mimo seznam (1)' ] && ok || ko "prd-jen-stavba-maly-rez: rc=$rc $o"
o=$(cb prd "$p" 2 --prd-vysledek "$tmp/st-maly.json"); rc=$?; je prd-jen-stavba-jiny-rez 2 'výsledek bloku PRD patří řezu 01, ne řezu 02'
beh stary-casti "$(uprav 'del(.casti_pocet, .migrace) | .stavba.casti = [{"id":"K1"},{"id":"K2"}]')"
o=$(cb prd "$p" 1 --prd-run wf_stary-casti); rc=$?; je prd-casti-ze-stavby 10 'cesta: plná · řez s částmi (2; lehká je řez bez částí) · migrace: nezjištěno (výsledek pole nenese)'
# soubory řezu podle PRD proti seznamu kritických cest: mimo seznam, zásah souborem, zásah adresářem, pod kterým kritická cesta leží
o=$(cb prd "$p" 1 --prd-run wf_ok); rc=$?; je prd-seznam-mimo 0 'kritické cesty: soubory řezu podle PRD mimo seznam (3)'
beh kriticka "$(uprav '.stavba.soubory_rezu += ["apps/api/src/auth/login.ts (úprava)"]')"
o=$(cb prd "$p" 1 --prd-run wf_kriticka); rc=$?; je prd-kriticka 10 'cesta: plná · zásah do kritické cesty (Přihlášení: apps/api/src/auth/login.ts)'
beh kriticka-adresar "$(uprav '.stavba.soubory_rezu = ["apps/api/src/"]')"
o=$(cb prd "$p" 1 --prd-run wf_kriticka-adresar); rc=$?; je prd-kriticka-adresar 10 'zásah do kritické cesty (Přihlášení: apps/api/src/)'
beh kriticka-vedle "$(uprav '.stavba.soubory_rezu = ["apps/web/src/lib/", "apps/api/src/lib/*.ts"]')"
o=$(cb prd "$p" 1 --prd-run wf_kriticka-vedle); rc=$?; je prd-adresar-vedle 0 'kritické cesty: soubory řezu podle PRD mimo seznam (2)'
rm -f "$p/docs/.run-args.json"
# záložní cesta: soubor .output z notifikace ({summary, agentCount, logs, result})
jq -n --argjson r "$ZAKLAD" '{summary:"blok PRD", agentCount:5, logs:[], result:$r}' > "$tmp/prd.output"
o=$(cb prd "$p" 1 --prd-vysledek "$tmp/prd.output"); rc=$?; je prd-vysledek-output 0 'cesta: lehká · řez bez částí · odhad PRD 1 300 ř. do 2 000'
# chyby vstupu: jiný řez, běh nenalezen, nedokončený běh, blok skončil ok: false, chybí volba, obě volby
o=$(cb prd "$p" 2 --prd-run wf_ok); rc=$?; je prd-jiny-rez 2 'cesta-behu: výsledek bloku PRD patří řezu 01, ne řezu 02'
o=$(cb prd "$p" 1 --prd-run wf_neni); rc=$?; je prd-nenalezen 2 'cesta-behu: --prd-run: soubor běhu Workflow wf_neni nenalezen'
jq -n '{status:"running", workflowName:"blok-prd", result:null}' > "$wfd/wf_bezi.json"
o=$(cb prd "$p" 1 --prd-run wf_bezi); rc=$?; je prd-nedokonceny 2 "má stav 'running', ne completed"
beh fail '{"ok":false,"rez":"01","duvod":"PRD agent nevrátil výsledek"}'
o=$(cb prd "$p" 1 --prd-run wf_fail); rc=$?; je prd-ok-false 2 'cesta-behu: blok PRD skončil ok: false (PRD agent nevrátil výsledek)'
o=$(cb prd "$p" 1); rc=$?; je prd-bez-volby 2 'dej právě jednu z voleb --prd-run <runId> a --prd-vysledek <soubor .output>'
o=$(cb prd "$p" 1 --prd-run wf_ok --prd-vysledek "$tmp/prd.output"); rc=$?; je prd-obe-volby 2 'dej právě jednu z voleb'
o=$(cb prd "$p"); rc=$?; je prd-bez-rezu 2 'použití: cesta-behu.py prd <cwd> <NN> --prd-run <runId>'
# handoff s plnou cestou: 10 bez měření, výsledek bloku se ani nečte
handoff 'cesta: plná (od 2026-12-17: řez 02 oprava)'
o=$(cb prd "$p" 1 --prd-run wf_neni); rc=$?; je handoff-plna-prd 10 'cesta: plná · handoff nese cesta: plná (od 2026-12-17: řez 02 oprava), měření se nekoná'

# ---------- argumenty ----------
o=$(cb --help); rc=$?; je help 0 'cesta-behu.py diff <cwd> [--base <větev>]' 'PRAH_DIFF_RADKU'
o=$(cb); rc=$?; je bez-argumentu 0 'cesta-behu.py vize <vize.md>'
o=$(cb neznamy); rc=$?; je neznamy-rezim 2 'cesta-behu: neznámý režim neznamy'
# prahy jsou konstanty v hlavičce skriptu
grep -q '^PRAH_VIZE_RADKU = 1000 ' "$plugin/scripts/cesta-behu.py" && grep -q '^PRAH_PRD_RADKU = 2000 ' "$plugin/scripts/cesta-behu.py" && grep -q '^PRAH_DIFF_RADKU = 2500 ' "$plugin/scripts/cesta-behu.py" && ok || ko "prahy-v-hlavicce"

echo "cesta-behu: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
