#!/usr/bin/env bash
# Funkční testy scripts/povyseni.py nad dočasným git repozitářem s větví, podvrženým nástrojem povýšení (skript, kterému
# proměnná prostředí řekne, co vytisknout a čím skončit) a skutečným scripts/dalkove.py. Plán (plan, zastaveno, výstup bez
# řádku, strop, běh s markerem, slot), otázka svolení, zápis: každý koncový řádek (hotovo, hotovo s „push selhal“
# a návratovkou 1, castecne, zastaveno s návratovkou 1 i 2, výstup bez řádku povyseni:, řádek povyseni: uprostřed), zápis
# bez odpovědi, s odpovědí oprávnění zadani, s klíčem ne, po změně HEAD, podruhé; stderr o výsledku nerozhoduje. Příkaz, který
# už nese --zapis, --slot nebo --zprava, se nepustí. Nástroj se --zapis běží oddělený od kroku: krok zabitý i se svou
# skupinou procesů ho nezabije, strop čekání ho neukončí (výsledek bezi, kód 6) a další zápis na něj počká a výstup
# vyhodnotí; plán, otázka a zápis sdílí zámek kroku. Svolení je soubor odpovědi doručený `dalkove.py odpoved`.
# Spusť: bash dev-pipeline/tests/skripty/povyseni.sh
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../spolecne.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); plugin=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/povyseni-test.XXXXXX"); tmp=$(cd "$tmp" && pwd); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); }; ko() { fail=$((fail+1)); echo "FAIL $*"; }
dal="$plugin/scripts/dalkove.py"
[ -f "$dal" ] || { echo "FAIL chybí scripts/dalkove.py: testy povýšení běží nad skutečným skriptem"; echo "povyseni: pass=0 fail=1"; exit 1; }
unset DEV_PIPELINE_DALKOVE DEV_PIPELINE_POVYSENI_STROP_PLAN DEV_PIPELINE_POVYSENI_STROP_ZAPIS
pv() { python3 -I "$plugin/scripts/povyseni.py" "$@" 2>&1; }
dk() { python3 -I "$dal" "$@" 2>&1; }
j() { jq -c "$1" "$2" 2>/dev/null; }
radek() { printf '%s\n' "$1" | sed -n "${2}p"; }

# Podvržený nástroj povýšení: <příkaz> povys --slot <slot> --zprava <soubor> [--zapis]. Tvar výstupu drží skutečný nástroj
# projektu (řádky vetev:, BRÁNA:, zmenena:, slouceni:, slouceno:, push:, uvolneni slotu:, povyseni: a jeho návratovky). Běh bez --zapis řídí PODVRH_PLAN, běh se --zapis PODVRH_ZAPIS;
# každé volání připíše své argumenty do $PODVRH_LOG. hotovo opravdu sloučí větev do main se zprávou ze souboru --zprava.
# Scénář ceka zapíše svůj pid do $PODVRH_BEZI a čeká na soubor $PODVRH_POKRACUJ (nejdéle 30 s).
cat > "$tmp/nastroj.sh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$PODVRH_LOG"
slot=; zprava=; rezim=plan
while [ $# -gt 0 ]; do
  case "$1" in --slot) slot=$2; shift;; --zprava) zprava=$2; shift;; --zapis) rezim=zapis;; esac
  shift
done
[ "$rezim" = zapis ] && [ "${PODVRH_ZAPIS:-hotovo}" = nic ] && exit 3
vetev=$(git symbolic-ref --short -q HEAD); c=$(git rev-parse --short HEAD)
echo "vetev: $vetev · commit $c · slot $slot"
hotovo() { # dovětek řádku povyseni:, řádek pushe
  git switch -q main && git merge -q --no-ff -F "$zprava" "$vetev" && git branch -q -d "$vetev" || { echo "povyseni: zastaveno · sloučení selhalo"; exit 1; }
  echo "slouceno: $vetev do main · $(git rev-parse --short HEAD) (strom shodný s $c)"
  echo "nasazeni: hotovo · api · production · tag $c-t1"; echo "nasazeni: hotovo · web · production · tag $c-t1"
  echo "$2"; echo "uvolneni slotu: node scripts/slot/slot.mjs uvolni $slot --zapis"
  echo "povyseni: hotovo · api $c-t1, web $c-t1 · main $(git rev-parse --short HEAD)$1"
}
if [ "$rezim" = plan ]; then
  case "${PODVRH_PLAN:-plan}" in
    plan|varovani|ceka|posun-main)
      if [ "${PODVRH_PLAN:-plan}" = posun-main ]; then p=$(git rev-parse --short main); git update-ref refs/heads/main refs/remotes/origin/main; echo "main: posunut vpřed na GitHub · $p → $(git rev-parse --short main)"; fi
      if [ "${PODVRH_PLAN:-plan}" = ceka ]; then echo $$ > "$PODVRH_BEZI"; for i in $(seq 1 300); do [ -e "$PODVRH_POKRACUJ" ] && break; sleep 0.1; done; fi
      for a in api web; do echo "zmenena: $a · produkce 0a1b2c3d (tag 0a1b2c3d-p1) → slot $c (tag $c-s1)"; done
      echo "nezmenena: admin · produkce 0a1b2c3d (tag 0a1b2c3d-p1) · slot $c (tag $c-s1)"
      echo "slouceni: $vetev do main (git merge --no-ff), commitů: 1"; echo "  $c feat: řez 01"
      echo "povyseni: plan · změněné api, web · s --zapis se $vetev sloučí do main a nasadí api, web"
      [ "${PODVRH_PLAN:-plan}" = varovani ] && echo "(node:4242) ExperimentalWarning: nástroj varuje až po svém posledním řádku" >&2
      exit 0;;
    zastaveno) echo "BRÁNA: strom není čistý"; echo "BRÁNA: chybí doklad pnpm check pro commit $c"; echo "povyseni: zastaveno · brána neprošla (vad: 2)"; exit 1;;
    bez-radku) echo "čtu stav produkce"; echo "Error: fetch failed" >&2; exit 1;;
    dlouhy) for i in $(seq 1 400); do echo "řádek výstupu $i s textem navíc, aby byl výstup plánu delší než strop hlášení"; done
      echo "povyseni: plan · změněné api · s --zapis se $vetev sloučí do main a nasadí api"; exit 0;;
    pomaly) sleep 30; echo "povyseni: plan · pozdě"; exit 0;;
  esac
fi
case "${PODVRH_ZAPIS:-hotovo}" in
  hotovo) hotovo "" "push: hotovo · main je na GitHubu"; exit 0;;
  hotovo-push-selhal) hotovo "; push selhal, pushni main ručně" "push: selhal · git push origin main skončil 1; ověř, že main je na GitHubu, a pushni ručně"; exit 1;;
  worktree) git switch -q --detach main && git merge -q --no-ff -F "$zprava" "$vetev" && git update-ref refs/heads/main HEAD && git branch -q -D "$vetev"
    echo "povyseni: hotovo · api $c-t1 · main $(git rev-parse --short HEAD)"; exit 0;;
  castecne) echo "nasazeni: hotovo · api · production · tag $c-t1"; echo "nasazeni: vraceno · web · production · zkouška po přepnutí selhala"
    echo "push: hotovo · main je na GitHubu"; echo "povyseni: castecne · nasazeno api $c-t1, nenasazeno web · web vraceno"; exit 1;;
  zastaveno-1) echo "povyseni: zastaveno · brána neprošla (vad: 1)"; exit 1;;
  zastaveno-2) echo "povyseni: zastaveno · chybí doklad slotu pro web"; exit 2;;
  main-se-pohnul) git branch -q -f main "$PODVRH_MAIN"   # na main přibylo až po kontrole kroku; brána chce main ve větvi jako skutečná
    git merge-base --is-ancestor main HEAD || { echo "BRÁNA: větev neobsahuje main ($(git rev-parse --short main))"; echo "povyseni: zastaveno · brána neprošla (vad: 1)"; exit 1; };;
  slouceno-zastaveno) git switch -q main && git merge -q --no-ff -F "$zprava" "$vetev"; m=$(git rev-parse --short HEAD)
    echo "slouceno: $vetev do main · $m (strom shodný s $c)"; echo "nasazeni: vraceno · api · production · zkouška před přepnutím selhala"
    echo "povyseni: zastaveno · api: vraceno, nic se nenasadilo; main $m se nepushnul a větev $vetev zůstala (sloučení je jen místně: nasazení zopakuješ z main, nebo ho vrátíš \`node scripts/provoz/nasad.mjs vrat-slouceni --slouceni $m --vetev $vetev\`)"; exit 1;;
  bez-radku) echo "nasazeni: hotovo · api · production · tag $c-t1"; exit 1;;
  radek-uprostred) echo "povyseni: hotovo · api $c-t1 · main $c"; echo "uklid: dočasné soubory smazány"; exit 0;;
  plan) echo "povyseni: plan · změněné api · s --zapis se $vetev sloučí do main a nasadí api"; exit 0;;
  vyjimka) echo "nasazeni: hotovo · api · production · tag $c-t1"
    echo "povyseni: castecne · nasazeno api $c-t1, nenasazeno web · neočekávaná chyba u web (boom); její stav ověř (tag verze)"
    printf '%s\n' "Error: boom" "    at nasadAplikaci (nasad.mjs:1:1)" >&2; exit 1;;
  potomek) echo "nasazeni: hotovo · api · production · tag $c-t1"
    ( sleep 1; echo "povyseni: castecne · nasazeno api $c-t1, nenasazeno web · dopsal potomek po konci nástroje" ) &
    exit 0;;
  ceka) echo $$ > "$PODVRH_BEZI"; for i in $(seq 1 300); do [ -e "$PODVRH_POKRACUJ" ] && break; sleep 0.1; done
    hotovo "" "push: hotovo · main je na GitHubu"; exit 0;;
esac
EOF
PRIKAZ="bash '$tmp/nastroj.sh' povys"
ZPRAVA='Merge vize/x: řazení a česká URL'
PLAN_RADEK='povyseni: plan · změněné api, web · s --zapis se vize/x sloučí do main a nasadí api, web'

# Šablona projektu: git repozitář s main a větví vize/x, složka registrovaná pro povýšení, držený slot zk1. Každý případ
# dostane její kopii (zakládat repozitář a registraci pro každý případ znovu by sadu zdvojnásobilo).
sablona="$tmp/sablona"; mkdir -p "$sablona/docs"
git -C "$sablona" init -q -b main; git -C "$sablona" config user.email t@t; git -C "$sablona" config user.name t; git -C "$sablona" config commit.gpgsign false
echo a > "$sablona/a.txt"; git -C "$sablona" add -A; git -C "$sablona" commit -qm start
git -C "$sablona" switch -q -c vize/x; echo b > "$sablona/b.txt"; git -C "$sablona" add -A; git -C "$sablona" commit -qm 'feat: řez 01'
dk registruj "$sablona" --session sess-pov --druh povyseni > /dev/null
jq -n '{verze:1, slot:"zk1", vetev:"vize/x", od:"2026-12-19T08:00:00Z", adresy:{web:"https://zk1.example.cz"}}' > "$sablona/docs/.dalkove/slot.json"
cislo=0
kopie() { # šablona: $proj je její kopie, $log volání nástroje (prázdný, nebo kopie logu šablony), $kr složka kroku
  cislo=$((cislo+1)); proj="$tmp/p$cislo"; cp -R "$1" "$proj"
  log="$proj.log"; if [ -f "$1.log" ]; then cp "$1.log" "$log"; else : > "$log"; fi
  export PODVRH_LOG="$log"; kr="$proj/docs/.dalkove/povyseni"
}
novy() { kopie "$sablona"; }
plan_ok() { pv plan "$proj" --prikaz "$PRIKAZ" --zprava-text "$ZPRAVA" "$@"; }
otazka_ok() { pv otazka "$proj" --udeluje 'sloučení větve vize/x do main' --udeluje 'nasazení api a web na produkci' --udeluje 'push main'; }
odpoved_soubor() { # číslo oprávnění klíč(nebo „text:<psaná odpověď>“ bez klíče) autor
  jq -n --arg id "$1" --arg o "$2" --arg k "$3" --arg a "${4:-Martin}" '($k | startswith("text:")) as $psana |
    {verze:1, id:$id, autor:$a, opravneni:$o, zpusob:(if $psana then "text" else "tlacitko" end), klic:(if $psana then null else $k end),
     text:(if $psana then $k[5:] else "" end), kdy:"2026-12-19T10:00:00Z"}' > "$proj/docs/.dalkove/odpovedi/$1.json"
}
odpovez() { odpoved_soubor "$@"; dk odpoved "$proj" "$1" > /dev/null; }
# Projekt s prošlým plánem a zapsanou otázkou svolení $q: kopie druhé šablony, kterou sada založí po testech plánu a otázky
# (log kopie nese volání plánu ze šablony, zápis je jeho druhý řádek).
s_otazkou() { kopie "$tmp/sablona-otazka"; q=0001; }
se_svolenim() { s_otazkou; odpovez "$q" produkce ano; }
zapisu() { grep -c -- '--zapis' "$log"; }   # kolikrát nástroj běžel se --zapis
hlaseni() { ls "$proj/docs/.dalkove/hlaseni" 2>/dev/null | wc -l | tr -d ' '; }

# ---------- plán ----------
# 1. plán prošel: stdout `plán: <řádek>` a `hlášení <NNNN>`, nástroj běžel jednou bez --zapis se slotem a souborem zprávy,
# výstup v plan.txt, hlášení druhu povyseni-plan s přílohou plan.txt, stav kroku s jedenácti klíči kontraktu
novy
o=$(plan_ok); rc=$?
[ $rc -eq 0 ] && [ "$(radek "$o" 1)" = "plán: $PLAN_RADEK" ] && [ "$(radek "$o" 2)" = 'hlášení 0001' ] && [ "$(printf '%s\n' "$o" | wc -l | tr -d ' ')" = 2 ] && ok || ko "plan: rc=$rc $o"
[ "$(cat "$log")" = "povys --slot zk1 --zprava $kr/zprava.txt" ] && ok || ko "plan-volani-nastroje: $(cat "$log")"
[ "$(cat "$kr/zprava.txt")" = "$ZPRAVA" ] && ok || ko "plan-zprava: $(cat "$kr/zprava.txt")"
grep -q '^vetev: vize/x · commit [0-9a-f]* · slot zk1$' "$kr/plan.txt" && [ "$(tail -1 "$kr/plan.txt")" = "$PLAN_RADEK" ] && [ ! -e "$kr/plan.stderr.txt" ] && ok || ko "plan-vystup: $(cat "$kr/plan.txt")"
st="$kr/stav.json"
[ "$(j 'keys' "$st")" = '["commit","hlaseni","kdy","otazka","plan_radek","prikaz","slot","verze","vetev","vysledek","zprava"]' ] && ok || ko "plan-stav-klice: $(j 'keys' "$st")"
[ "$(j '[.verze, .slot, .vetev, .commit, .prikaz, .zprava, .plan_radek, .hlaseni, .otazka, .vysledek]' "$st")" = "$(jq -cn --arg c "$(git -C "$proj" rev-parse HEAD)" --arg p "$PRIKAZ" --arg r "$PLAN_RADEK" '[1, "zk1", "vize/x", $c, $p, "docs/.dalkove/povyseni/zprava.txt", $r, "0001", null, null]')" ] \
  && [ "$(j '.kdy | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$")' "$st")" = 'true' ] && ok || ko "plan-stav: $(cat "$st")"
h="$proj/docs/.dalkove/hlaseni/0001.json"
[ "$(j '[.druh, .soubory[0].cesta, (.soubory | length)]' "$h")" = '["povyseni-plan","docs/.dalkove/povyseni/plan.txt",1]' ] && ok || ko "plan-hlaseni: $(cat "$h")"
t=$(jq -r '.text' "$h")
printf '%s\n' "$t" | grep -qxF "$PLAN_RADEK" && printf '%s\n' "$t" | grep -q 'větev `vize/x`.*slot `zk1`' && [ "$(printf '%s\n' "$t" | grep -c '^```$')" = 2 ] && printf '%s\n' "$t" | grep -q '^slouceni: vize/x do main' && ok || ko "plan-hlaseni-text: $t"
[ "$(j '.hlaseni' "$proj/docs/.dalkove/stav.json")" = '"0001"' ] && [ -z "$(git -C "$proj" status --porcelain)" ] && ok || ko "plan-stav-slozky-a-cisty-strom: $(git -C "$proj" status --porcelain)"

# 2. plán neprošel (zastaveno, výstup bez řádku povyseni:): kód 5, `plán neprošel: <řádek>` a cesta k plan.txt; hlášení ani
# stav kroku nevzniknou; stderr nástroje je v plan.txt za oddělovačem
novy
o=$(PODVRH_PLAN=zastaveno plan_ok); rc=$?
[ $rc -eq 5 ] && [ "$(radek "$o" 1)" = 'plán neprošel: povyseni: zastaveno · brána neprošla (vad: 2)' ] && [ "$(radek "$o" 2)" = 'výstup: docs/.dalkove/povyseni/plan.txt (návratovka nástroje 1)' ] && ok || ko "plan-zastaveno: rc=$rc $o"
[ ! -e "$kr/stav.json" ] && [ "$(hlaseni)" = 0 ] && grep -q '^BRÁNA: strom není čistý$' "$kr/plan.txt" && ! printf '%s' "$o" | grep -q '^pozor:' && ok || ko "plan-zastaveno-nic-nezapsal: $(ls "$kr") $o"
# složka, kterou git neignoruje (session se neregistrovala): neprošlý plán to řekne, brána vidí soubory kroku jako špinavý strom
: > "$proj/.git/info/exclude"
o=$(PODVRH_PLAN=zastaveno plan_ok); rc=$?; [ $rc -eq 5 ] && radek "$o" 3 | grep -q '^pozor: docs/.dalkove/ git neignoruje, brána nástroje proto vidí soubory kroku jako špinavý strom' && ok || ko "plan-zastaveno-neignorovana-slozka: rc=$rc $o"
o=$(pv otazka "$proj" --udeluje x); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'chybí úspěšný plán' && ok || ko "otazka-po-neproslem-planu: $o"
novy
o=$(PODVRH_PLAN=bez-radku plan_ok); rc=$?
[ $rc -eq 5 ] && [ "$(radek "$o" 1)" = 'plán neprošel: čtu stav produkce' ] && [ ! -e "$kr/stav.json" ] && [ "$(hlaseni)" = 0 ] && ok || ko "plan-bez-radku: rc=$rc $o"
grep -qx -- '--- stderr ---' "$kr/plan.txt" && grep -qx 'Error: fetch failed' "$kr/plan.txt" && [ ! -e "$kr/plan.stderr.txt" ] && ok || ko "plan-stderr-v-souboru: $(cat "$kr/plan.txt")"
# varování na stderr po posledním řádku stdout o výsledku nerozhoduje
novy
o=$(PODVRH_PLAN=varovani plan_ok); rc=$?
[ $rc -eq 0 ] && [ "$(radek "$o" 1)" = "plán: $PLAN_RADEK" ] && grep -q 'ExperimentalWarning' "$kr/plan.txt" && ok || ko "plan-varovani-na-stderr: rc=$rc $o"
# dlouhý výstup: text hlášení nese řádek plánu a nejvýš posledních 6 000 znaků výstupu od celého řádku
novy
o=$(PODVRH_PLAN=dlouhy plan_ok); rc=$?
t=$(jq -r '.text' "$proj/docs/.dalkove/hlaseni/0001.json"); delka=$(jq '.text | length' "$proj/docs/.dalkove/hlaseni/0001.json")
[ $rc -eq 0 ] && [ "$delka" -lt 6400 ] && [ "$delka" -gt 5000 ] && printf '%s\n' "$t" | grep -qx '…' && printf '%s\n' "$t" | grep -q '^řádek výstupu 400 s textem' && ! printf '%s\n' "$t" | grep -q '^řádek výstupu 1 s textem' && [ "$(wc -l < "$kr/plan.txt" | tr -d ' ')" = 402 ] && ok || ko "plan-dlouhy-vystup: rc=$rc délka $delka"
# strop: nástroj, který nedoběhne, krok ukončí a plán neprošel
novy
o=$(DEV_PIPELINE_POVYSENI_STROP_PLAN=1 PODVRH_PLAN=pomaly plan_ok); rc=$?
[ $rc -eq 5 ] && printf '%s' "$o" | grep -q '^plán neprošel: nástroj nedoběhl do stropu 1 s a krok ho ukončil' && [ ! -e "$kr/stav.json" ] && ok || ko "plan-strop: rc=$rc $o"

# 3. běh s markerem: povýšení jde až po úklidu běhu, nástroj se nepustí
novy; echo '{"session_id":"sess-beh"}' > "$proj/docs/.orchestrator-run"
o=$(plan_ok); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'povyseni.py: docs/.orchestrator-run existuje: v této složce ještě neskončil běh' && [ ! -s "$log" ] && [ ! -e "$kr" ] && ok || ko "plan-s-markerem: rc=$rc $o"

# 3b. větvi chybí hlavní větev (mezitím se povýšil jiný běh): kód 10, nástroj se nepustí, hlášení druhu zastaveni a stav zastaveno
# s důvodem jine. Commit sloučení téže větve, který zbyl na main po zastaveném povýšení, jiný běh není: rozhoduje nástroj
novy; git -C "$proj" switch -q main; echo c > "$proj/c.txt"; git -C "$proj" add c.txt; git -C "$proj" commit -qm 'jiný běh'; jiny=$(git -C "$proj" rev-parse HEAD); git -C "$proj" switch -q vize/x
o=$(plan_ok); rc=$?
[ $rc -eq 10 ] && [ "$(radek "$o" 1)" = "srovnani: nutne · vize/x: větev nemá commit ${jiny:0:12} hlavní větve, mezitím se povýšil jiný běh" ] && [ ! -s "$log" ] && [ ! -e "$kr/stav.json" ] && ok || ko "plan-bez-hlavni-vetve: rc=$rc $o"
[ "$(j '[.druh, (.text | contains("/dev-pipeline:orchestrate srovnani"))]' "$proj/docs/.dalkove/hlaseni/0001.json")" = '["zastaveni",true]' ] && [ "$(j '[.stav, .duvod]' "$proj/docs/.dalkove/stav.json")" = '["zastaveno","jine"]' ] && ok || ko "plan-bez-hlavni-vetve-hlaseni: $(cat "$proj/docs/.dalkove/stav.json")"
novy; git -C "$proj" switch -q main; git -C "$proj" merge -q --no-ff -m "$ZPRAVA" vize/x; git -C "$proj" switch -q vize/x
o=$(plan_ok); rc=$?; [ $rc -eq 0 ] && [ -s "$log" ] && ok || ko "plan-vlastni-slouceni-na-main: rc=$rc $o"
# main nese nepushnutý commit jiného běhu: srovnat zatím není s čím, plán se zopakuje. Commitnuté, ale neověřené srovnání se nepovýší.
novy; git clone -q --bare "$proj" "$tmp/pv.git"; git -C "$proj" remote add origin "$tmp/pv.git"; git -C "$proj" switch -q main; echo c > "$proj/c.txt"; git -C "$proj" add c.txt; git -C "$proj" commit -qm 'jiný běh'; jiny=$(git -C "$proj" rev-parse HEAD); git -C "$proj" switch -q vize/x
o=$(plan_ok); rc=$?; [ $rc -eq 10 ] && radek "$o" 1 | grep -q '^srovnani: ceka · vize/x: main nese nepushnuté commity (1): [0-9a-f]* jiný běh · ' && [ ! -s "$log" ] && [ "$(j '[.text | contains("spusť plán znovu"), contains("jiný běh")]' "$proj/docs/.dalkove/hlaseni/0001.json")" = '[true,true]' ] && ok || ko "plan-ceka: rc=$rc $o"
# nepushnutá vize na main (jen docs/): není na co čekat, větev se s ní srovná
git -C "$proj" push -q origin main; git -C "$proj" switch -q -c zkouska; git -C "$proj" merge -q --no-ff -m m main; git -C "$proj" switch -q main; mkdir -p "$proj/docs/vize"; echo '# c' > "$proj/docs/vize/c.md"; git -C "$proj" add -f docs/vize/c.md; git -C "$proj" commit -qm 'vize: c'; git -C "$proj" switch -q vize/x; pred=$(git -C "$proj" rev-parse HEAD); git -C "$proj" merge -q --ff-only zkouska
o=$(plan_ok); rc=$?; [ $rc -eq 10 ] && radek "$o" 1 | grep -q '^srovnani: nutne · vize/x: větev nemá commit [0-9a-f]* hlavní větve, mezitím v ní přibyly dokumenty$' && [ "$(j '.text | contains("/dev-pipeline:orchestrate srovnani")' "$proj/docs/.dalkove/hlaseni/0002.json")" = true ] && ok || ko "plan-jen-docs: rc=$rc $o"
git -C "$proj" reset -q --hard "$pred"; git -C "$proj" branch -q -f main "$jiny"
git -C "$proj" merge -q --no-ff -m 'merge: srovnání' main; sl=$(git -C "$proj" rev-parse HEAD)
jq -n --arg p "$pred" --arg m "$jiny" '{vetev:"vize/x", pred:$p, main:$m, overit:true, dokonceno:true}' > "$proj/docs/.dalkove/srovnani.json"
o=$(plan_ok); rc=$?; [ $rc -eq 10 ] && radek "$o" 1 | grep -q "^srovnani: neovereno · vize/x: sloučení ${sl:0:8} " && [ ! -s "$log" ] && ok || ko "plan-neovereno: rc=$rc $o"
jq -n --arg c "${sl:0:12}" '{overeno:$c}' > "$proj/docs/.dalkove/vysledek-srovnani.json"; o=$(plan_ok); rc=$?; [ $rc -eq 0 ] && [ -s "$log" ] && ok || ko "plan-overeno: rc=$rc $o"

# na main zůstalo nedokončené povýšení téže větve a nad ním git pull: nástroj by odmítl, spraví to jen člověk. Řádek nese pokyn, stav vadu
# bez poznámky, takže se plán ani srovnání samy neopakují
novy; git clone -q --bare "$proj" "$tmp/pp.git"; git -C "$proj" remote add origin "$tmp/pp.git"; git clone -q -b main "$tmp/pp.git" "$tmp/pp"; echo c > "$tmp/pp/c.txt"; git -C "$tmp/pp" add c.txt; git -C "$tmp/pp" -c user.name=t -c user.email=t@t commit -qm 'jiný běh'; git -C "$tmp/pp" push -q origin main
git -C "$proj" switch -q main; git -C "$proj" merge -q --no-ff -m "$ZPRAVA" vize/x; git -C "$proj" pull -q --no-rebase --no-edit origin main; git -C "$proj" switch -q vize/x; o=$(plan_ok); rc=$?
[ $rc -eq 10 ] && radek "$o" 1 | grep -q '^srovnani: zastaveno · vize/x: main nese nedokončené povýšení téhle větve (.*; main musí srovnat člověk: ' && [ ! -s "$log" ] && [ ! -e "$kr/stav.json" ] && ok || ko "plan-main-rucne: rc=$rc $o"
[ "$(j '[.druh, (.text | contains("až hlavní větev nebude napřed: potom spusť plán znovu"))]' "$proj/docs/.dalkove/hlaseni/0001.json")" = '["zastaveni",true]' ] && [ "$(j '[.stav, .duvod, .poznamka]' "$proj/docs/.dalkove/stav.json")" = '["zastaveno","vada",""]' ] && ok || ko "plan-main-rucne-stav: $(cat "$proj/docs/.dalkove/hlaseni/0001.json" "$proj/docs/.dalkove/stav.json")"

# 4. slot: z --slot, jinak z docs/.dalkove/slot.json, jehož větev je aktuální větev; bez slotu kód 2
novy; rm "$proj/docs/.dalkove/slot.json"
o=$(plan_ok); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'slot není znám' && [ ! -s "$log" ] && ok || ko "plan-bez-slotu: rc=$rc $o"
o=$(plan_ok --slot zk2); rc=$?; [ $rc -eq 0 ] && grep -q '^povys --slot zk2 --zprava ' "$log" && [ "$(j '.slot' "$kr/stav.json")" = '"zk2"' ] && ok || ko "plan-slot-prepinacem: rc=$rc $o"
novy; jq '.vetev = "vize/jina"' "$proj/docs/.dalkove/slot.json" > "$tmp/s.json" && mv "$tmp/s.json" "$proj/docs/.dalkove/slot.json"
o=$(plan_ok); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'slot zk1 v docs/.dalkove/slot.json drží větev vize/jina, ne aktuální vize/x' && [ ! -s "$log" ] && ok || ko "plan-slot-jine-vetve: rc=$rc $o"

# 5. vstup: příkaz a právě jedna zpráva sloučení; --zprava-soubor; složka bez docs a bez gitu
novy
o=$(pv plan "$proj" --zprava-text x); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'chybí --prikaz' && ok || ko "plan-bez-prikazu: $o"
o=$(pv plan "$proj" --prikaz "$PRIKAZ"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'právě jedním z --zprava-text T a --zprava-soubor F' && ok || ko "plan-bez-zpravy: $o"
o=$(pv plan "$proj" --prikaz "$PRIKAZ" --zprava-text x --zprava-soubor "$tmp/nastroj.sh"); [ $? -eq 2 ] && ok || ko "plan-dve-zpravy: $o"
o=$(pv plan "$proj" --prikaz "$PRIKAZ" --zprava-text '  '); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'zpráva sloučení je prázdná' && ok || ko "plan-prazdna-zprava: $o"
o=$(pv plan "$proj" --prikaz "$PRIKAZ" --zprava-soubor "$tmp/neni.txt"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q -- '--zprava-soubor nejde přečíst' && ok || ko "plan-zprava-soubor-chybi: $o"
o=$(pv plan "$proj" --prikaz "$PRIKAZ" --zprava-text x --zapis); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'neznámý argument --zapis' && ok || ko "plan-neznamy-argument: $o"
[ ! -s "$log" ] && ok || ko "plan-vadny-vstup-nic-nepustil: $(cat "$log")"
printf 'Merge vize/x\n\nDva odstavce zprávy.\n' > "$tmp/zprava-sloučení.txt"
o=$(pv plan "$proj" --prikaz "$PRIKAZ" --zprava-soubor "$tmp/zprava-sloučení.txt"); rc=$?
[ $rc -eq 0 ] && cmp -s "$tmp/zprava-sloučení.txt" "$kr/zprava.txt" && ok || ko "plan-zprava-soubor: rc=$rc $o"
mkdir -p "$tmp/bez-docs"; o=$(pv plan "$tmp/bez-docs" --prikaz "$PRIKAZ" --zprava-text x); [ $? -eq 2 ] && printf '%s' "$o" | grep -q '/docs neexistuje' && ok || ko "plan-bez-docs: $o"
mkdir -p "$tmp/bez-gitu/docs"; o=$(cd "$tmp/bez-gitu" && GIT_CEILING_DIRECTORIES="$tmp" pv plan "$tmp/bez-gitu" --prikaz "$PRIKAZ" --zprava-text x --slot zk1); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'není git repozitář s commitem; povýšení se pouští ve složce, ve které běh skončil' && ok || ko "plan-bez-gitu: $o"

# 5b. příkaz, který už nese přepínač kroku (--zapis, --slot, --zprava; i s hodnotou za rovnítkem, v uvozovkách, složený
# z uvozovek nebo ve vnořeném příkazu shellu): kód 2 a nástroj se vůbec nepustí. Plán by jinak zapisoval na produkci bez
# otázky a bez svolení, nebo by nástroj dostal jiný slot a zprávu, než jmenuje otázka
novy
for p in "$PRIKAZ --zapis" "$PRIKAZ --zapis=1" "$PRIKAZ '--zapis'" "$PRIKAZ --za\"pis\"" "sh -c \"$PRIKAZ --zapis\"" "$PRIKAZ --slot zk2" "$PRIKAZ --slot=zk2" "$PRIKAZ --zprava /tmp/x.txt" "$PRIKAZ --zprava=/tmp/x.txt"; do
  o=$(pv plan "$proj" --prikaz "$p" --zprava-text "$ZPRAVA"); rc=$?
  [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'přepínače slotu, zprávy a zápisu (--slot, --zprava, --zapis) přidává krok sám' && [ ! -s "$log" ] && [ ! -e "$kr/stav.json" ] && ok || ko "plan-prikaz-s-prepinacem [$p]: rc=$rc $o $(cat "$log")"
done
o=$(pv plan "$proj" --prikaz "$PRIKAZ --zapis" --zprava-text "$ZPRAVA"); printf '%s' "$o" | grep -q '^povyseni.py: plan: příkaz povýšení nese --zapis; ' && ok || ko "plan-prikaz-se-zapisem-hlaska: $o"
o=$(pv plan "$proj" --prikaz "$PRIKAZ --slot zk2 --zprava x" --zprava-text "$ZPRAVA"); printf '%s' "$o" | grep -q 'příkaz povýšení nese --slot, --zprava; ' && ok || ko "plan-prikaz-se-slotem-hlaska: $o"
o=$(pv plan "$proj" --prikaz "$PRIKAZ 'neuzavřená uvozovka" --zprava-text "$ZPRAVA"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'příkaz povýšení nejde rozložit na slova' && [ ! -s "$log" ] && ok || ko "plan-prikaz-nejde-rozlozit: rc=$rc $o"
# přepínač, který jen začíná stejně, krok nezajímá
o=$(pv plan "$proj" --prikaz "$PRIKAZ --zapisovatel x" --zprava-text "$ZPRAVA"); rc=$?; [ $rc -eq 0 ] && [ "$(cat "$log")" = "povys --zapisovatel x --slot zk1 --zprava $kr/zprava.txt" ] && ok || ko "plan-prikaz-podobny-prepinac: rc=$rc $o"

# ---------- otázka ----------
# 6. otázka jen po úspěšném plánu: druh povoleni s výčtem, text nese co se povýší, řádek plánu a číslo hlášení plánu; číslo
# jde do stavu kroku; jeden plán má jednu otázku
novy
o=$(otazka_ok); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'chybí úspěšný plán' && ok || ko "otazka-pred-planem: $o"
plan_ok > /dev/null
o=$(pv otazka "$proj"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'chybí --udeluje' && ok || ko "otazka-bez-vyctu: $o"
o=$(otazka_ok); rc=$?
[ $rc -eq 0 ] && [ "$o" = 'otázka 0001' ] && ok || ko "otazka: rc=$rc $o"
qf="$proj/docs/.dalkove/otazky/0001.json"
[ "$(j '[.druh, .blokuje, .povoleni.udeluje, [.moznosti[].klic]]' "$qf")" = '["povoleni",true,["sloučení větve vize/x do main","nasazení api a web na produkci","push main"],["ano","ne"]]' ] && ok || ko "otazka-soubor: $(cat "$qf")"
t=$(jq -r '.text' "$qf")
printf '%s\n' "$t" | grep -q 'větev `vize/x` (commit `[0-9a-f]\{8\}`) ze slotu `zk1`' && printf '%s\n' "$t" | grep -qxF "$PLAN_RADEK" && printf '%s\n' "$t" | grep -q 'hlášení 0001' && printf '%s\n' "$t" | grep -qx -- '- nasazení api a web na produkci' && ok || ko "otazka-text: $t"
[ "$(j '[.otazka, .udeluje, .vysledek]' "$kr/stav.json")" = '["0001",["sloučení větve vize/x do main","nasazení api a web na produkci","push main"],null]' ] && ok || ko "otazka-stav: $(cat "$kr/stav.json")"
o=$(otazka_ok); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'už je zapsaná: 0001' && [ "$(ls "$proj/docs/.dalkove/otazky" | wc -l | tr -d ' ')" = 1 ] && ok || ko "otazka-podruhe: rc=$rc $o"
# po změně větve od plánu se otázka nezapíše
novy; plan_ok > /dev/null; echo c > "$proj/c.txt"; git -C "$proj" add -A; git -C "$proj" commit -qm 'fix: po plánu'
o=$(otazka_ok); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'větev se od plánu změnila, pusť plán znovu' && [ ! -e "$proj/docs/.dalkove/otazky/0001.json" ] && ok || ko "otazka-po-zmene-head: rc=$rc $o"

# šablona s plánem a otázkou pro další případy
novy; plan_ok > /dev/null; otazka_ok > /dev/null
[ "$(j '.otazka' "$kr/stav.json")" = '"0001"' ] && mv "$proj" "$tmp/sablona-otazka" && mv "$log" "$tmp/sablona-otazka.log" && ok || ko "sablona-s-otazkou: $(cat "$kr/stav.json" 2>/dev/null)"

# 7. nový plán ruší starý i s jeho otázkou: svolení k dřívějšímu plánu se nepřenáší; neprošlý nový plán starý stav smaže
se_svolenim
o=$(plan_ok); rc=$?
[ $rc -eq 0 ] && [ "$(radek "$o" 2)" = 'hlášení 0002' ] && [ "$(j '[.otazka, .hlaseni, has("udeluje")]' "$kr/stav.json")" = '[null,"0002",false]' ] && ok || ko "novy-plan-rusi-otazku: rc=$rc $o $(cat "$kr/stav.json")"
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'plán nemá otázku svolení' && [ "$(zapisu)" = 0 ] && ok || ko "zapis-po-novem-planu: rc=$rc $o"
se_svolenim
o=$(PODVRH_PLAN=zastaveno plan_ok); rc=$?
[ $rc -eq 5 ] && [ ! -e "$kr/stav.json" ] && ok || ko "neprosly-plan-maze-stary: rc=$rc $o"
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'chybí úspěšný plán' && [ "$(zapisu)" = 0 ] && ok || ko "zapis-po-neproslem-planu: rc=$rc $o"

# ---------- zápis: podmínky (každá nesplněná kód 2, nástroj se --zapis neběží) ----------
# 8. bez plánu, bez otázky, bez odpovědi
novy
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'chybí úspěšný plán' && ok || ko "zapis-bez-planu: rc=$rc $o"
plan_ok > /dev/null
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'plán nemá otázku svolení' && ok || ko "zapis-bez-otazky: rc=$rc $o"
otazka_ok > /dev/null
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'odpověď na otázku 0001 ještě není; čeká se na svolení majitele, nic se nepouští' && [ "$(zapisu)" = 0 ] && [ ! -e "$kr/beh-zapisu.json" ] && ok || ko "zapis-bez-odpovedi: rc=$rc $o"
# 9. odpověď s oprávněním zadani svolení nedá (dalkove.py ji odmítne, otázka zůstává otevřená); platná odpověď potom ano
s_otazkou; odpovez "$q" zadani ano Marcel
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'odpověď na otázku 0001 nepřijata (odmitnuto' && [ "$(zapisu)" = 0 ] && ok || ko "zapis-odpoved-zadani: rc=$rc $o"
odpovez "$q" produkce ano
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 0 ] && [ "$(radek "$o" 1)" = 'výsledek: hotovo' ] && [ "$(zapisu)" = 1 ] && ok || ko "zapis-platna-po-odmitnute: rc=$rc $o"
# 10. klíč ne je svolení neudělené; psaná odpověď, ze které klíč ano neplyne, také (svolení je jen klíč ano)
s_otazkou; odpovez "$q" produkce ne
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'svolení neuděleno (odpověď na otázku 0001: klíč "ne", autor Martin); nic se nepouští' && [ "$(zapisu)" = 0 ] && ok || ko "zapis-klic-ne: rc=$rc $o"
s_otazkou; odpovez "$q" produkce 'text:ano, ale až po víkendu'
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'svolení neuděleno (odpověď na otázku 0001: klíč null' && [ "$(zapisu)" = 0 ] && ok || ko "zapis-odpoved-textem: rc=$rc $o"
# 11. po změně HEAD (nový commit) i větve (jiná větev nad týmž commitem) od plánu
se_svolenim; echo c > "$proj/c.txt"; git -C "$proj" add -A; git -C "$proj" commit -qm 'fix: po svolení'
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'povyseni.py: větev se od plánu změnila, pusť plán znovu (plán: vize/x [0-9a-f]\{8\}, teď: vize/x [0-9a-f]\{8\}); nic se nepouští' && [ "$(zapisu)" = 0 ] && ok || ko "zapis-po-zmene-head: rc=$rc $o"
se_svolenim; git -C "$proj" switch -q -c vize/jina
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'větev se od plánu změnila, pusť plán znovu (plán: vize/x .*, teď: vize/jina ' && [ "$(zapisu)" = 0 ] && ok || ko "zapis-po-zmene-vetve: rc=$rc $o"
# 12. běh s markerem; otázka, která po úklidu složky patří něčemu jinému; dalkove.py, který selže
se_svolenim; echo '{"session_id":"sess-beh"}' > "$proj/docs/.orchestrator-run"
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'ještě neskončil běh' && [ "$(zapisu)" = 0 ] && ok || ko "zapis-s-markerem: rc=$rc $o"
se_svolenim; jq '.povoleni.udeluje = ["něco jiného"]' "$proj/docs/.dalkove/otazky/$q.json" > "$tmp/q.json" && mv "$tmp/q.json" "$proj/docs/.dalkove/otazky/$q.json"
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'není otázka svolení tohoto plánu' && [ "$(zapisu)" = 0 ] && ok || ko "zapis-cizi-otazka: rc=$rc $o"
# příkaz ve stavu kroku, který nese --zapis (stav poškozený rukou): zápis ho obranně odmítne
se_svolenim; jq '.prikaz += " --zapis"' "$kr/stav.json" > "$tmp/st.json" && mv "$tmp/st.json" "$kr/stav.json"
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'příkaz povýšení nese --zapis; ' && [ "$(zapisu)" = 0 ] && [ ! -e "$kr/beh-zapisu.json" ] && ok || ko "zapis-prikaz-se-zapisem: rc=$rc $o"
printf 'import sys\nsys.exit(1)\n' > "$tmp/vadny-dalkove.py"
se_svolenim
o=$(DEV_PIPELINE_DALKOVE="$tmp/vadny-dalkove.py" pv zapis "$proj"); rc=$?; [ $rc -eq 3 ] && printf '%s' "$o" | grep -q 'odpověď na otázku 0001 nejde přečíst (dalkove.py odpoved, kód 1' && [ "$(zapisu)" = 0 ] && ok || ko "zapis-vadny-dalkove: rc=$rc $o"
novy
o=$(DEV_PIPELINE_DALKOVE="$tmp/vadny-dalkove.py" plan_ok); rc=$?; [ $rc -eq 3 ] && printf '%s' "$o" | grep -q "^plán: $PLAN_RADEK" && printf '%s' "$o" | grep -q 'hlášení plánu se nezapsalo' && [ ! -e "$kr/stav.json" ] && ok || ko "plan-vadny-dalkove: rc=$rc $o"

# ---------- zápis: koncové řádky nástroje (rozhoduje řádek, ne návratovka) ----------
# 13. hotovo: kód 0, slot se v záznamu pustí a do stavu kroku jde uvolnit (slot projektu se sám neuvolňuje), řádek
# uvolneni slotu se zopakuje; nástroj dostal tentýž slot a soubor zprávy jako plán a --zapis
se_svolenim
o=$(pv zapis "$proj"); rc=$?
m=$(git -C "$proj" rev-parse --short main); c=$(j '.commit' "$kr/stav.json" | tr -d '"' | cut -c1-7)
[ $rc -eq 0 ] && [ "$o" = "výsledek: hotovo
řádek: povyseni: hotovo · api $c-t1, web $c-t1 · main $m
uvolneni slotu: node scripts/slot/slot.mjs uvolni zk1 --zapis" ] && ok || ko "zapis-hotovo: rc=$rc $o"
[ "$(sed -n 2p "$log")" = "povys --slot zk1 --zprava $kr/zprava.txt --zapis" ] && [ "$(zapisu)" = 1 ] && [ "$(git -C "$proj" log -1 --format=%s main)" = "$ZPRAVA" ] && ok || ko "zapis-hotovo-volani: $(cat "$log") / $(git -C "$proj" log -1 --format=%s main)"
[ "$(j '[.vysledek, .uvolnit, (.radek | startswith("povyseni: hotovo · api")), has("hlaseni_zapisu"), .otazka, .navratovka]' "$kr/stav.json")" = '["hotovo","zk1",true,false,"0001",0]' ] && ok || ko "zapis-hotovo-stav: $(cat "$kr/stav.json")"
[ ! -e "$proj/docs/.dalkove/slot.json" ] && [ "$(j '[.slot, .vyhrada]' "$proj/docs/.dalkove/stav.json")" = '[null,null]' ] && [ "$(hlaseni)" = 1 ] && ok || ko "zapis-hotovo-slot-pusten: $(cat "$proj/docs/.dalkove/stav.json")"
grep -qx 'push: hotovo · main je na GitHubu' "$kr/zapis.txt" && [ ! -e "$kr/zapis.stderr.txt" ] && ! grep -q -- '--- stderr ---' "$kr/zapis.txt" && ok || ko "zapis-hotovo-vystup: $(cat "$kr/zapis.txt")"
# 14. podruhé: po zapsaném výsledku se nic nepouští; otázka ani nová už nejde, nový pokus je nový plán
o=$(pv zapis "$proj"); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'povyseni.py: zapis: povýšení už proběhlo: hotovo' && [ "$(zapisu)" = 1 ] && ok || ko "zapis-podruhe: rc=$rc $o"
o=$(otazka_ok); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'zápis povýšení už byl spuštěn (výsledek: hotovo)' && ok || ko "otazka-po-zapisu: $o"
# 15. hotovo se slovy push selhal a návratovkou 1: produkce je nasazená, kód 0, výhrada push-selhal do stavu složky
se_svolenim
o=$(PODVRH_ZAPIS=hotovo-push-selhal pv zapis "$proj"); rc=$?
[ $rc -eq 0 ] && [ "$(radek "$o" 1)" = 'výsledek: hotovo-push-selhal' ] && radek "$o" 2 | grep -q '^řádek: povyseni: hotovo · api .* · main [0-9a-f]*; push selhal, pushni main ručně$' && [ "$(radek "$o" 3)" = 'uvolneni slotu: node scripts/slot/slot.mjs uvolni zk1 --zapis' ] \
  && [ "$(radek "$o" 4)" = 'pozor: produkce je nasazená, push větve main selhal; pokyn z řádku je pro majitele, krok povýšení ho sám neprovádí' ] && ok || ko "zapis-push-selhal: rc=$rc $o"
[ "$(j '[.vysledek, .uvolnit]' "$kr/stav.json")" = '["hotovo-push-selhal","zk1"]' ] && [ "$(j '[.vyhrada, .slot]' "$proj/docs/.dalkove/stav.json")" = '["push-selhal",null]' ] && [ ! -e "$proj/docs/.dalkove/slot.json" ] && [ "$(hlaseni)" = 1 ] && ok || ko "zapis-push-selhal-stav: $(cat "$kr/stav.json") $(cat "$proj/docs/.dalkove/stav.json")"
# 16. castecne: kód 7, hlášení druhu zastaveni s řádkem, větou o pokynech a přílohou zapis.txt, stav zastaveno s důvodem
# vada; slot zůstává držený a řádek uvolnění se netiskne
se_svolenim
o=$(PODVRH_ZAPIS=castecne pv zapis "$proj"); rc=$?
c=$(j '.commit' "$kr/stav.json" | tr -d '"' | cut -c1-7)
[ $rc -eq 7 ] && [ "$o" = "výsledek: castecne
řádek: povyseni: castecne · nasazeno api $c-t1, nenasazeno web · web vraceno
hlášení 0002
pozor: pokyny z řádku jsou pro majitele; krok povýšení provede jen návrat nepushnutého sloučení, když jeho příkaz řádek nese" ] && ok || ko "zapis-castecne: rc=$rc $o"
h="$proj/docs/.dalkove/hlaseni/0002.json"; t=$(jq -r '.text' "$h")
[ "$(j '[.druh, .soubory[0].cesta]' "$h")" = '["zastaveni","docs/.dalkove/povyseni/zapis.txt"]' ] && printf '%s\n' "$t" | grep -qxF "povyseni: castecne · nasazeno api $c-t1, nenasazeno web · web vraceno" \
  && printf '%s\n' "$t" | grep -qx 'Pokyny z řádku jsou pro majitele; krok povýšení provede jen návrat nepushnutého sloučení, když jeho příkaz řádek nese.' && printf '%s\n' "$t" | grep -q 'Povýšení slotu `zk1` na produkci (větev `vize/x`) skončilo: částečně' \
  && printf '%s\n' "$t" | grep -qx 'Návratovka nástroje: 1.' && ok || ko "zapis-castecne-hlaseni: $(cat "$h")"
[ "$(j '[.stav, .duvod, .slot, .hlaseni]' "$proj/docs/.dalkove/stav.json")" = '["zastaveno","vada","zk1","0002"]' ] && [ -e "$proj/docs/.dalkove/slot.json" ] && [ "$(j '[.vysledek, has("uvolnit"), .hlaseni_zapisu]' "$kr/stav.json")" = '["castecne",false,"0002"]' ] && ok || ko "zapis-castecne-stav: $(cat "$proj/docs/.dalkove/stav.json") $(cat "$kr/stav.json")"
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'povýšení už proběhlo: castecne' && [ "$(zapisu)" = 1 ] && [ "$(hlaseni)" = 2 ] && ok || ko "zapis-castecne-podruhe: rc=$rc $o"
# složka bez registrace (dalkove.py stav končí kódem 6): výsledek a jeho kód platí dál, selhání je řádek pozor:
se_svolenim; rm "$proj/docs/.dalkove/relace.json"
o=$(PODVRH_ZAPIS=castecne pv zapis "$proj"); rc=$?
[ $rc -eq 7 ] && [ "$(radek "$o" 1)" = 'výsledek: castecne' ] && printf '%s\n' "$o" | grep -q '^pozor: zápis stavu zastaveno se nepovedlo (dalkove.py stav, kód 6: ' && [ "$(j '.vysledek' "$kr/stav.json")" = '"castecne"' ] && ok || ko "zapis-castecne-bez-registrace: rc=$rc $o"
# 17. zastaveno s návratovkou 1 i 2: kód 8
for v in 1 2; do
  se_svolenim
  o=$(PODVRH_ZAPIS=zastaveno-$v pv zapis "$proj"); rc=$?
  [ $rc -eq 8 ] && [ "$(radek "$o" 1)" = 'výsledek: zastaveno' ] && radek "$o" 2 | grep -q '^řádek: povyseni: zastaveno · ' && [ "$(j '[.stav, .duvod]' "$proj/docs/.dalkove/stav.json")" = '["zastaveno","vada"]' ] \
    && [ "$(j '.druh' "$proj/docs/.dalkove/hlaseni/0002.json")" = '"zastaveni"' ] && [ "$(j '.vysledek' "$kr/stav.json")" = '"zastaveno"' ] && [ -e "$proj/docs/.dalkove/slot.json" ] && ok || ko "zapis-zastaveno-$v: rc=$rc $o"
done
# 17b. nepushnuté sloučení: příkaz návratu zůstane v řádku celý (stdout, hlášení i výstup), krok sám main nevrací a větev i slot nechá
se_svolenim; o=$(PODVRH_ZAPIS=slouceno-zastaveno pv zapis "$proj"); rc=$?; m=$(git -C "$proj" rev-parse --short main)
vrat="node scripts/provoz/nasad.mjs vrat-slouceni --slouceni $m --vetev vize/x"
[ $rc -eq 8 ] && radek "$o" 2 | grep -qF "\`$vrat\`)" && jq -r .text "$proj/docs/.dalkove/hlaseni/0002.json" | grep -qF "\`$vrat\`)" && [ "$(git -C "$proj" log -1 --format=%s main)" = "$ZPRAVA" ] && git -C "$proj" show-ref -q --verify refs/heads/vize/x && [ -e "$proj/docs/.dalkove/slot.json" ] && ok || ko "zapis-nepushnute-slouceni: rc=$rc $o"
# 17c. na main něco přibylo mezi plánem a svolením: jako plán kód 10 se srovnáním, nástroj se nepustí a nic po něm nezbude;
# když se main vrátí tam, kde byl při plánu, svolení platí dál
pohni() { # commit $1 (cesta souboru) nad main bez přepnutí složky; vypíše ho
  git -C "$proj" worktree add -q --detach "$proj.wt" main; mkdir -p "$(dirname "$proj.wt/$1")"; echo c > "$proj.wt/$1"; git -C "$proj.wt" add -f "$1"; git -C "$proj.wt" commit -qm "$1"
  git -C "$proj.wt" rev-parse HEAD; git -C "$proj" worktree remove --force "$proj.wt"
}
for v in 'docs/vize/c.md|mezitím v ní přibyly dokumenty' 'c.txt|mezitím se povýšil jiný běh'; do
  se_svolenim; pred=$(git -C "$proj" rev-parse main); jiny=$(pohni "${v%|*}"); git -C "$proj" branch -q -f main "$jiny"
  o=$(pv zapis "$proj"); rc=$?; t=$(jq -r .text "$proj/docs/.dalkove/hlaseni/0002.json")
  [ $rc -eq 10 ] && [ "$(radek "$o" 1)" = "srovnani: nutne · vize/x: větev nemá commit ${jiny:0:12} hlavní větve, ${v#*|}" ] && [ "$(zapisu)" = 0 ] && [ ! -e "$kr/beh-zapisu.json" ] && [ ! -e "$kr/zapis.txt" ] && [ "$(j .vysledek "$kr/stav.json")" = null ] && ok || ko "zapis-main-napred ${v%|*}: rc=$rc $o"
  printf '%s' "$t" | grep -q 'Svolení se nepoužilo, na produkci se nic nezměnilo\. Větev srovná .*`/dev-pipeline:orchestrate srovnani`' && [ "$(j '[.stav, .duvod, .poznamka]' "$proj/docs/.dalkove/stav.json")" = '["zastaveno","jine","čeká na srovnání s hlavní větví"]' ] && ok || ko "zapis-main-napred-hlaseni ${v%|*}: $t $(cat "$proj/docs/.dalkove/stav.json")"
done
git -C "$proj" branch -q -f main "$pred"; o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 0 ] && [ "$(radek "$o" 1)" = 'výsledek: hotovo' ] && [ "$(zapisu)" = 1 ] && ok || ko "zapis-main-zpatky: rc=$rc $o"
# místní main jen pozadu za GitHubem: nástroj si ho při plánu posune vpřed a řekne to řádkem hned pod vetev:. Větev commit z GitHubu nese,
# takže posun plán ani svolení nezruší; stejně když se main posune až mezi svolením a zápisem
for kdy in plan po-svoleni; do
  novy; git clone -q --bare "$proj" "$proj.git"; git -C "$proj" remote add origin "$proj.git"; jiny=$(pohni c.txt); git -C "$proj" push -q origin "$jiny:main"; git -C "$proj" merge -q --no-ff -m 'merge: srovnání' "$jiny"; pred=$(git -C "$proj" rev-parse main)
  [ $kdy = plan ] && r=posun-main || r=plan; o=$(PODVRH_PLAN=$r plan_ok); rc=$?; [ $rc -eq 0 ] && [ "$(radek "$o" 1)" = "plán: $PLAN_RADEK" ] && [ "$pred" != "$jiny" ] && ok || ko "posun-main-$kdy-plan: rc=$rc $o"
  if [ $kdy = plan ]; then sed -n 2p "$kr/plan.txt" | grep -q '^main: posunut vpřed na GitHub · ' && [ "$(git -C "$proj" rev-parse main)" = "$jiny" ] && ok || ko "posun-main-radek: $(cat "$kr/plan.txt")"; fi
  otazka_ok > /dev/null; odpovez 0001 produkce ano; git -C "$proj" update-ref refs/heads/main "$jiny"
  o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 0 ] && [ "$(radek "$o" 1)" = 'výsledek: hotovo' ] && [ "$(zapisu)" = 1 ] && ok || ko "posun-main-$kdy-zapis: rc=$rc $o"
done
# commit na main až po kontrole: drží brána nástroje a krok k jejímu řádku řekne, že stačí srovnání; kód i výsledek nástroje zůstávají
se_svolenim; jiny=$(pohni docs/vize/c.md); o=$(PODVRH_MAIN=$jiny PODVRH_ZAPIS=main-se-pohnul pv zapis "$proj"); rc=$?; t=$(jq -r .text "$proj/docs/.dalkove/hlaseni/0002.json")
[ $rc -eq 8 ] && [ "$(radek "$o" 1)" = 'výsledek: zastaveno' ] && [ "$(radek "$o" 3)" = "srovnani: nutne · vize/x: větev nemá commit ${jiny:0:12} hlavní větve, mezitím v ní přibyly dokumenty" ] && printf '%s' "$t" | grep -q '^povyseni: zastaveno · brána neprošla (vad: 1)$' && printf '%s' "$t" | grep -q "^Nic se nesloučilo a větev není srovnaná s hlavní: .*orchestrate srovnani" && [ "$(j '[.stav, .duvod, .poznamka]' "$proj/docs/.dalkove/stav.json")" = '["zastaveno","jine","čeká na srovnání s hlavní větví"]' ] && ok || ko "zapis-okno: rc=$rc $o $t"
# po sloučení je důvod jinde, i když na main mezitím přibyla vize: zůstává vada a rada ke srovnání nepadne
cat > "$tmp/pak-vize.sh" <<'KONEC'
#!/usr/bin/env bash
bash "$(dirname "$0")/nastroj.sh" "$@" > "$PODVRH_LOG.vystup"; k=$?
case " $* " in *" --zapis "*) mkdir -p docs/vize; echo c > docs/vize/c.md; git add -f docs/vize/c.md; git commit -qm 'vize: c'; git switch -q vize/x;; esac
cat "$PODVRH_LOG.vystup"; exit $k
KONEC
se_svolenim; jq --arg p "bash '$tmp/pak-vize.sh' povys" '.prikaz = $p' "$kr/stav.json" > "$tmp/st.json" && cp "$tmp/st.json" "$kr/stav.json"; o=$(PODVRH_ZAPIS=slouceno-zastaveno pv zapis "$proj"); rc=$?
[ $rc -eq 8 ] && [ "$(git -C "$proj" log -1 --format=%s main)" = 'vize: c' ] && ! printf '%s' "$o" | grep -q '^srovnani:' && [ "$(j '[.stav, .duvod]' "$proj/docs/.dalkove/stav.json")" = '["zastaveno","vada"]' ] && ok || ko "zapis-po-slouceni: rc=$rc $o"
# 18. výstup bez řádku povyseni:, řádek povyseni: uprostřed a jiný text na konci, řádek plan při zápisu, prázdný výstup:
# výsledek neznamy, kód 9, hlášení říká, že stav produkce není znám
neznamy() { # scénář, očekávaný řádek (vzor)
  se_svolenim
  local o rc; o=$(PODVRH_ZAPIS=$1 pv zapis "$proj"); rc=$?
  [ $rc -eq 9 ] && [ "$(radek "$o" 1)" = 'výsledek: neznamy' ] && radek "$o" 2 | grep -qx "řádek: $2" && [ "$(radek "$o" 3)" = 'hlášení 0002' ] && [ "$(j '.vysledek' "$kr/stav.json")" = '"neznamy"' ] \
    && jq -r '.text' "$proj/docs/.dalkove/hlaseni/0002.json" | grep -q 'skončilo: bez závěrečného řádku nástroje, stav produkce není znám' && [ "$(j '[.stav, .duvod]' "$proj/docs/.dalkove/stav.json")" = '["zastaveno","vada"]' ] \
    && [ -e "$proj/docs/.dalkove/slot.json" ] && ok || ko "zapis-neznamy-$1: rc=$rc $o"
}
neznamy bez-radku 'nasazeni: hotovo · api · production · tag [0-9a-f]*-t1'
neznamy radek-uprostred 'uklid: dočasné soubory smazány'
neznamy plan 'povyseni: plan · změněné api · s --zapis se vize/x sloučí do main a nasadí api'
neznamy nic '(výstup nástroje je prázdný)'
# 19. stack neočekávané chyby jde na stderr až za řádek povyseni: na stdout: rozhoduje stdout, stderr je v zapis.txt za oddělovačem
se_svolenim
o=$(PODVRH_ZAPIS=vyjimka pv zapis "$proj"); rc=$?
[ $rc -eq 7 ] && [ "$(radek "$o" 1)" = 'výsledek: castecne' ] && radek "$o" 2 | grep -q '^řádek: povyseni: castecne · .* neočekávaná chyba u web (boom); její stav ověř (tag verze)$' && ok || ko "zapis-vyjimka: rc=$rc $o"
[ "$(tail -3 "$kr/zapis.txt")" = "--- stderr ---
Error: boom
    at nasadAplikaci (nasad.mjs:1:1)" ] && [ ! -e "$kr/zapis.stderr.txt" ] && ok || ko "zapis-vyjimka-vystup: $(cat "$kr/zapis.txt")"
# 20. potomek, který nástroj přežije a píše dál: krok čeká na celou skupinu procesů nástroje, ne jen na jeho první proces
se_svolenim
o=$(PODVRH_ZAPIS=potomek pv zapis "$proj"); rc=$?
[ $rc -eq 7 ] && [ "$(radek "$o" 1)" = 'výsledek: castecne' ] && radek "$o" 2 | grep -q 'dopsal potomek po konci nástroje$' && [ "$(j '.navratovka' "$kr/stav.json")" = 0 ] && ok || ko "zapis-potomek-dopisuje: rc=$rc $o"
# 21. odpověď, kterou zápis doručí sám (prijato), a oprava odpovědi: z ne na ano svolení dává, z ano na ne ho bere
s_otazkou; odpoved_soubor "$q" produkce ano
o=$(pv stav "$proj"); [ ! -e "$proj/docs/.dalkove/doruceno.json" ] && ok || ko "stav-odpoved-nevyzvedava: $(cat "$proj/docs/.dalkove/doruceno.json" 2>/dev/null)"
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 0 ] && [ "$(radek "$o" 1)" = 'výsledek: hotovo' ] && [ "$(j '.["0001"].vysledek' "$proj/docs/.dalkove/doruceno.json")" = '"prijato"' ] && ok || ko "zapis-doruci-sam: rc=$rc $o"
s_otazkou; odpovez "$q" produkce ne; odpoved_soubor "$q" produkce ano
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 0 ] && [ "$(radek "$o" 1)" = 'výsledek: hotovo' ] && ok || ko "zapis-oprava-na-ano: rc=$rc $o"
s_otazkou; odpovez "$q" produkce ano; odpoved_soubor "$q" produkce ne
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'svolení neuděleno' && [ "$(zapisu)" = 0 ] && ok || ko "zapis-oprava-na-ne: rc=$rc $o"

# ---------- nástroj oddělený od kroku ----------
predek() { # pid hledaný: je hledaný mezi předky procesu pid?
  local p=$1 i
  for i in 1 2 3 4 5 6 7 8; do
    p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' '); [ -n "$p" ] || return 1
    [ "$p" = "$2" ] && return 0; [ "$p" -le 1 ] && return 1
  done; return 1
}
ceka_na_konec_skupiny() { local i; for i in $(seq 1 200); do kill -0 -- "-$1" 2>/dev/null || return 0; sleep 0.1; done; return 1; }
# 22. Krok skončí, zatímco nástroj se --zapis běží (TERM = signál kroku, kód 130 s hláškou; KILL = krok zabitý i se svou
# skupinou procesů, beze slova). Nástroj není potomkem kroku (dvojí fork) a běží dál; další zápis ho podruhé nepustí, počká
# na něj (po stropu čekání výsledek bezi, kód 6) a po jeho konci výstup vyhodnotí; plán přes rozdělaný zápis nejde
preruseny() { # signál
  se_svolenim
  export PODVRH_BEZI="$proj.bezi" PODVRH_POKRACUJ="$proj.pokracuj"
  # krok ve vlastní session a skupině procesů, jako úloha na pozadí: číslo jeho skupiny je jeho pid
  PODVRH_ZAPIS=ceka python3 -c 'import os, sys; os.setsid(); os.execvp(sys.argv[1], sys.argv[1:])' python3 -I "$plugin/scripts/povyseni.py" zapis "$proj" > "$proj.out" 2>&1 &
  local krok=$! o rc i nastroj pgid
  for i in $(seq 1 150); do [ -s "$PODVRH_BEZI" ] && break; sleep 0.1; done
  nastroj=$(cat "$PODVRH_BEZI"); pgid=$(j '.pgid' "$kr/beh-zapisu.json")
  for i in $(seq 1 30); do [ -z "$(pgrep -P "$krok")" ] && break; sleep 0.1; done   # prostředník skončil a krok ho sklidil
  kill -0 "$nastroj" 2>/dev/null && ! predek "$nastroj" "$krok" && [ -z "$(pgrep -P "$krok")" ] && [ -n "$pgid" ] && [ "$pgid" != "$krok" ] && [ "$(ps -o pgid= -p "$nastroj" | tr -d ' ')" = "$pgid" ] && ok \
    || ko "preruseny-$1-nastroj-neni-potomek-kroku: krok=$krok nástroj=$nastroj pgid=$pgid potomci kroku: $(pgrep -P "$krok")"
  # dokud krok čeká, drží zámek: druhý zápis ani plán nic nepustí a na soubory kroku nesáhnou
  o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'zapis: zápis povýšení už běží (od .*) a jiný krok na něj čeká; podruhé se nepouští' && ok || ko "preruseny-$1-soubezny-zapis: rc=$rc $o"
  o=$(plan_ok); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'plan: zápis povýšení už běží (od ' && [ -e "$kr/zapis.txt" ] && [ ! -e "$kr/zapis-predchozi.txt" ] && [ -e "$kr/beh-zapisu.json" ] && [ "$(j '.otazka' "$kr/stav.json")" = '"0001"' ] && ok || ko "preruseny-$1-soubezny-plan: rc=$rc $o $(ls "$kr")"
  if [ "$1" = TERM ]; then kill -TERM "$krok"; else kill -KILL -- "-$krok"; fi
  wait "$krok" 2>/dev/null; rc=$?
  if [ "$1" = TERM ]; then
    [ $rc -eq 130 ] && grep -q 'povyseni.py: krok přerušen; nástroj povýšení běží dál (krok ho neukončuje), výstup průběžně v docs/.dalkove/povyseni/zapis.txt' "$proj.out" && ok || ko "preruseny-TERM-hlaska: rc=$rc $(cat "$proj.out")"
  fi
  kill -0 "$nastroj" 2>/dev/null && ! kill -0 "$krok" 2>/dev/null && [ "$(j '.vysledek' "$kr/stav.json")" = 'null' ] && ok || ko "preruseny-$1-nastroj-prezil"
  # další zápis nástroj podruhé nepustí: počká na něj, po stropu čekání řekne, že běží dál
  o=$(DEV_PIPELINE_POVYSENI_STROP_ZAPIS=1 pv zapis "$proj"); rc=$?
  [ $rc -eq 6 ] && [ "$(radek "$o" 1)" = 'výsledek: bezi' ] && [ "$(zapisu)" = 1 ] && kill -0 "$nastroj" 2>/dev/null && [ "$(j '.vysledek' "$kr/stav.json")" = 'null' ] && ok || ko "preruseny-$1-dalsi-zapis-ceka: rc=$rc $o"
  o=$(plan_ok); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'plan: zápis povýšení právě běží (od ' && [ -e "$kr/zapis.txt" ] && ok || ko "preruseny-$1-plan-za-behu: rc=$rc $o"
  o=$(otazka_ok); rc=$?; [ $rc -eq 2 ] && ok || ko "preruseny-$1-otazka-za-behu: rc=$rc $o"
  o=$(pv stav "$proj"); printf '%s\n' "$o" | grep -q "^zápis: běží od .* (skupina procesů $pgid), výstup průběžně v docs/.dalkove/povyseni/zapis.txt" && ok || ko "preruseny-$1-stav-za-behu: $o"
  : > "$PODVRH_POKRACUJ"; ceka_na_konec_skupiny "$pgid"
  o=$(pv stav "$proj"); printf '%s\n' "$o" | grep -q '^zápis: spuštěn .*, skončil bez vyhodnocení' && ok || ko "preruseny-$1-stav-po-konci: $o"
  o=$(plan_ok); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'předchozí zápis povýšení skončil bez vyhodnocení' && [ -e "$kr/stav.json" ] && [ -e "$kr/zapis.txt" ] && ok || ko "preruseny-$1-plan-pred-vyhodnocenim: rc=$rc $o"
  o=$(pv zapis "$proj"); rc=$?
  [ $rc -eq 0 ] && [ "$(radek "$o" 1)" = 'výsledek: hotovo' ] && radek "$o" 3 | grep -q '^uvolneni slotu: ' && printf '%s\n' "$o" | grep -qx 'pozor: výsledek vyhodnocen dodatečně z výstupu nástroje (zápis spustil dřívější krok); nic se nepouštělo' \
    && [ "$(zapisu)" = 1 ] && [ "$(j '[.vysledek, .uvolnit, .navratovka]' "$kr/stav.json")" = '["hotovo","zk1",0]' ] && [ ! -e "$proj/docs/.dalkove/slot.json" ] && ok || ko "preruseny-$1-vyhodnoceni: rc=$rc $o"
  o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'povýšení už proběhlo: hotovo' && [ "$(zapisu)" = 1 ] && ok || ko "preruseny-$1-podruhe: rc=$rc $o"
}
preruseny TERM
preruseny KILL
# 23. strop čekání nástroj neukončí: krok přestane čekat, vypíše výsledek bezi (kód 6) a nic nezapíše; nástroj běží dál
# a další zápis na něj počká a výsledek vyhodnotí
se_svolenim; export PODVRH_BEZI="$proj.bezi" PODVRH_POKRACUJ="$proj.pokracuj"
o=$(DEV_PIPELINE_POVYSENI_STROP_ZAPIS=1 PODVRH_ZAPIS=ceka pv zapis "$proj"); rc=$?
[ $rc -eq 6 ] && [ "$(radek "$o" 1)" = 'výsledek: bezi' ] && radek "$o" 2 | grep -q '^řádek: vetev: vize/x · commit [0-9a-f]* · slot zk1$' \
  && [ "$(radek "$o" 3)" = 'pozor: nástroj se --zapis běží déle než strop čekání (1 s) a běží dál; krok ho neukončil a výsledek nezapsal. Další `povyseni.py zapis <cwd>` nic nepouští: počká na jeho konec a výsledek vyhodnotí' ] \
  && [ "$(printf '%s\n' "$o" | wc -l | tr -d ' ')" = 3 ] && ok || ko "zapis-strop-bezi: rc=$rc $o"
kill -0 "$(cat "$PODVRH_BEZI")" 2>/dev/null && [ "$(j '[.vysledek, has("radek")]' "$kr/stav.json")" = '[null,false]' ] && [ "$(hlaseni)" = 1 ] && [ -e "$proj/docs/.dalkove/slot.json" ] && [ "$(j '.stav' "$proj/docs/.dalkove/stav.json")" != '"zastaveno"' ] && ok || ko "zapis-strop-nic-nezapsal: $(cat "$kr/stav.json")"
: > "$PODVRH_POKRACUJ"
o=$(pv zapis "$proj"); rc=$?
[ $rc -eq 0 ] && [ "$(radek "$o" 1)" = 'výsledek: hotovo' ] && printf '%s\n' "$o" | grep -q '^pozor: výsledek vyhodnocen dodatečně' && [ "$(zapisu)" = 1 ] && ok || ko "zapis-po-stropu-docka: rc=$rc $o"
# 24. nástroj zabitý zvenčí i se svou skupinou procesů: čekající krok to pozná, výsledek neznamy a hlášení říká, že záznam
# o konci nástroje chybí
se_svolenim; export PODVRH_BEZI="$proj.bezi" PODVRH_POKRACUJ="$proj.pokracuj"
PODVRH_ZAPIS=ceka python3 -I "$plugin/scripts/povyseni.py" zapis "$proj" > "$proj.out" 2>&1 &
krok=$!
for i in $(seq 1 150); do [ -s "$PODVRH_BEZI" ] && break; sleep 0.1; done
kill -KILL -- "-$(j '.pgid' "$kr/beh-zapisu.json")"; wait "$krok"; rc=$?
[ $rc -eq 9 ] && [ "$(sed -n 1p "$proj.out")" = 'výsledek: neznamy' ] && jq -r '.text' "$proj/docs/.dalkove/hlaseni/0002.json" | grep -q '^Záznam o konci nástroje chybí' && [ "$(j '[.vysledek, .navratovka]' "$kr/stav.json")" = '["neznamy",null]' ] && ok || ko "nastroj-zabity-zvenci: rc=$rc $(cat "$proj.out")"
# 25. číslo skupiny procesů, které po konci nástroje dostal cizí proces: zápis se nevede jako běžící (skupina není naše,
# zámek živosti nikdo nedrží) a výstup se vyhodnotí
se_svolenim; jq -n --argjson g "$(ps -o pgid= -p $$ | tr -d ' ')" '{verze:1, pgid:$g, od:"2026-12-19T10:00:00Z"}' > "$kr/beh-zapisu.json"
: > "$kr/zapis.zije"; echo 'povyseni: zastaveno · brána neprošla (vad: 1)' > "$kr/zapis.txt"
o=$(pv stav "$proj"); printf '%s\n' "$o" | grep -q '^zápis: spuštěn .*, skončil bez vyhodnocení' && ok || ko "cizi-skupina-stav: $o"
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 8 ] && [ "$(radek "$o" 1)" = 'výsledek: zastaveno' ] && [ "$(zapisu)" = 0 ] && printf '%s' "$o" | grep -q 'dodatečně' && ok || ko "cizi-skupina-se-vyhodnoti: rc=$rc $o"
# 26. krok, který skončil dřív, než nástroj vznikl (záznam bez skupiny procesů a bez souboru výstupu): nic neběželo, zápis jde
# jako poprvé; se souborem výstupu nástroj běžet mohl, výstup se jen vyhodnotí
se_svolenim; jq -n '{verze:1, pgid:null, od:"2026-12-19T10:00:00Z"}' > "$kr/beh-zapisu.json"
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 0 ] && [ "$(radek "$o" 1)" = 'výsledek: hotovo' ] && [ "$(zapisu)" = 1 ] && ! printf '%s' "$o" | grep -q 'dodatečně' && ok || ko "zaznam-bez-nastroje: rc=$rc $o"
se_svolenim; jq -n '{verze:1, pgid:null, od:"2026-12-19T10:00:00Z"}' > "$kr/beh-zapisu.json"; : > "$kr/zapis.txt"
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 9 ] && [ "$(radek "$o" 1)" = 'výsledek: neznamy' ] && [ "$(zapisu)" = 0 ] && printf '%s' "$o" | grep -q 'dodatečně' && ok || ko "zaznam-s-vystupem: rc=$rc $o"
# 27. zámek kroku: dokud ho drží jiný krok, zápis, otázka ani plán nic nepustí a plán na soubory kroku nesáhne
drz_zamek() { # složka kroku: drží její zámek, dokud ho test nezabije
  python3 -c 'import fcntl, os, sys, time
fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT, 0o644); fcntl.flock(fd, fcntl.LOCK_EX); open(sys.argv[2], "w").close(); time.sleep(60)' "$1/zamek" "$1/zamceno" &
  drzitel=$!; local i; for i in $(seq 1 100); do [ -e "$1/zamceno" ] && break; sleep 0.1; done
}
se_svolenim; drz_zamek "$kr"
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'zapis: jiný krok povýšení (plán, otázka nebo vyhodnocení zápisu) nad touto složkou právě běží' && [ "$(zapisu)" = 0 ] && [ ! -e "$kr/beh-zapisu.json" ] && ok || ko "zamek-zapis: rc=$rc $o"
pred=$(cat "$kr/stav.json")
o=$(plan_ok); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'plan: jiný krok povýšení' && [ "$(cat "$kr/stav.json")" = "$pred" ] && [ "$(wc -l < "$log" | tr -d ' ')" = 1 ] && ok || ko "zamek-plan: rc=$rc $o"
kill "$drzitel"; wait "$drzitel" 2>/dev/null
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 0 ] && [ "$(zapisu)" = 1 ] && ok || ko "zamek-uvolneny-zapis: rc=$rc $o"
novy; plan_ok > /dev/null; drz_zamek "$kr"
o=$(otazka_ok); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'otazka: jiný krok povýšení' && [ ! -e "$proj/docs/.dalkove/otazky/0001.json" ] && ok || ko "zamek-otazka: rc=$rc $o"
kill "$drzitel"; wait "$drzitel" 2>/dev/null
# běžící plán drží zámek po celou dobu: druhý plán se nepustí
export PODVRH_BEZI="$proj.bezi" PODVRH_POKRACUJ="$proj.pokracuj"
PODVRH_PLAN=ceka python3 -I "$plugin/scripts/povyseni.py" plan "$proj" --prikaz "$PRIKAZ" --zprava-text "$ZPRAVA" > "$proj.out" 2>&1 &
krok=$!
for i in $(seq 1 150); do [ -s "$PODVRH_BEZI" ] && break; sleep 0.1; done
o=$(plan_ok); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'plan: jiný krok povýšení' && [ "$(wc -l < "$log" | tr -d ' ')" = 2 ] && ok || ko "zamek-druhy-plan: rc=$rc $o $(cat "$log")"
: > "$PODVRH_POKRACUJ"; wait "$krok"; rc=$?
[ $rc -eq 0 ] && grep -q "^plán: $PLAN_RADEK" "$proj.out" && ok || ko "zamek-prvni-plan-dobehl: rc=$rc $(cat "$proj.out")"

# ---------- připojená pracovní složka: main je rozbalený v hlavní, nástroj nechá složku na odpojeném main a větev smaže ----------
novy; hlavni=$proj; git -C "$hlavni" switch -q main; proj="$hlavni-wt"; git -C "$hlavni" worktree add -q "$proj" vize/x; mkdir -p "$proj/docs"; kr="$proj/docs/.dalkove/povyseni"
dk registruj "$proj" --session sess-wt --druh povyseni > /dev/null; cp "$hlavni/docs/.dalkove/slot.json" "$proj/docs/.dalkove/"
o=$(plan_ok); rc=$?; [ $rc -eq 0 ] && [ "$(j .vetev "$kr/stav.json")" = '"vize/x"' ] && ok || ko "worktree-plan: rc=$rc $o"
otazka_ok > /dev/null; odpovez 0001 produkce ano; o=$(PODVRH_ZAPIS=worktree pv zapis "$proj"); rc=$?
[ $rc -eq 0 ] && [ "$(radek "$o" 1)" = 'výsledek: hotovo' ] && [ "$(j '.uvolnit' "$kr/stav.json")" = '"zk1"' ] && [ -z "$(git -C "$proj" symbolic-ref -q HEAD)" ] && ! git -C "$proj" show-ref -q --verify refs/heads/vize/x && [ ! -e "$proj/docs/.dalkove/slot.json" ] && ok || ko "worktree-zapis: rc=$rc $o"
o=$(dk stav "$proj" hotovo); rc=$?; [ $rc -eq 0 ] && [ "$(j .stav "$proj/docs/.dalkove/stav.json")" = '"hotovo"' ] && pv stav "$proj" | grep -q '^zápis: výsledek hotovo' && ok || ko "worktree-stav: rc=$rc $o"
o=$(plan_ok --slot zk1); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'HEAD není na větvi (odpojený HEAD)' && ok || ko "worktree-po-povyseni: $o"

# ---------- stav kroku a nápověda ----------
novy
o=$(pv stav "$proj"); rc=$?; [ $rc -eq 0 ] && printf '%s' "$o" | grep -q '^povýšení: žádný plán (docs/.dalkove/povyseni/stav.json neexistuje)' && ok || ko "stav-bez-planu: rc=$rc $o"
plan_ok > /dev/null
o=$(pv stav "$proj"); rc=$?
[ $rc -eq 0 ] && printf '%s\n' "$o" | grep -q '^povýšení: slot zk1 · větev vize/x · commit [0-9a-f]\{8\}$' && printf '%s\n' "$o" | grep -qxF "příkaz: $PRIKAZ" && printf '%s\n' "$o" | grep -q "^plán: $PLAN_RADEK (.*, hlášení 0001, výstup docs/.dalkove/povyseni/plan.txt)$" \
  && printf '%s\n' "$o" | grep -q '^otázka svolení: zatím nezapsaná' && printf '%s\n' "$o" | grep -qx 'zápis: neproběhl' && ok || ko "stav-po-planu: rc=$rc $o"
otazka_ok > /dev/null
o=$(pv stav "$proj"); printf '%s\n' "$o" | grep -qx 'otázka svolení: 0001 (uděluje: sloučení větve vize/x do main; nasazení api a web na produkci; push main)' && printf '%s\n' "$o" | grep -q '^zápis: neproběhl; po svolení majitele' && ok || ko "stav-po-otazce: $o"
odpovez 0001 produkce ano; PODVRH_ZAPIS=castecne pv zapis "$proj" > /dev/null
o=$(pv stav "$proj"); printf '%s\n' "$o" | grep -q '^zápis: výsledek castecne (.*, výstup docs/.dalkove/povyseni/zapis.txt, návratovka nástroje 1, hlášení 0002)$' && printf '%s\n' "$o" | grep -q '^řádek: povyseni: castecne · ' && ! printf '%s\n' "$o" | grep -q '^uvolnit slot' && ok || ko "stav-po-castecne: $o"
# nový plán po zapsaném výsledku: výstup minulého zápisu se odloží, zápis nového plánu chce nové svolení
git -C "$proj" switch -q vize/x 2>/dev/null
o=$(plan_ok); rc=$?
[ $rc -eq 0 ] && [ -e "$kr/zapis-predchozi.txt" ] && [ ! -e "$kr/zapis.txt" ] && [ ! -e "$kr/beh-zapisu.json" ] && [ "$(j '[.vysledek, .otazka]' "$kr/stav.json")" = '[null,null]' ] && ok || ko "plan-po-vysledku: rc=$rc $o $(ls "$kr")"
o=$(otazka_ok); [ "$o" = 'otázka 0002' ] && ok || ko "otazka-noveho-planu: $o"
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'odpověď na otázku 0002 ještě není' && [ "$(zapisu)" = 1 ] && ok || ko "zapis-noveho-planu-bez-svoleni: rc=$rc $o"
odpovez 0002 produkce ano
o=$(pv zapis "$proj"); rc=$?; [ $rc -eq 0 ] && [ "$(zapisu)" = 2 ] && [ "$(j '.vysledek' "$kr/stav.json")" = '"hotovo"' ] && ok || ko "zapis-noveho-planu: rc=$rc $o"
o=$(pv stav "$proj"); printf '%s\n' "$o" | grep -q '^zápis: výsledek hotovo ' && printf '%s\n' "$o" | grep -qx 'uvolnit slot: zk1 (až na pokyn majitele; krok povýšení slot projektu sám neuvolňuje)' && ok || ko "stav-po-hotovo: $o"
o=$(pv --help); rc=$?; [ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'povyseni.py plan   <cwd> --prikaz' && printf '%s' "$o" | grep -q 'Návratové kódy: 0 v pořádku' && printf '%s' "$o" | grep -q 'Kontrakt nástroje' && printf '%s' "$o" | grep -q '6 zápis běží' && ok || ko "help: rc=$rc"
o=$(pv povys "$proj"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'použití: povyseni.py plan|otazka|zapis|stav <cwd>' && ok || ko "neznamy-prikaz: $o"
o=$(pv zapis); [ $? -eq 2 ] && ok || ko "bez-cwd: $o"
o=$(pv zapis "$proj" --vynutit); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'neznámý argument --vynutit' && ok || ko "zapis-neznamy-argument: $o"

echo "povyseni: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
