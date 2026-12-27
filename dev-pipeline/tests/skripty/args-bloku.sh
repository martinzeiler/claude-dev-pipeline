#!/usr/bin/env bash
# Funkční testy scripts/args-bloku.py nad dočasnými soubory: pokračování bloku PRD přes skript (základ z minulého volání),
# odmítnutí neschváleného výsledku PRD, profil do stavby, záložní cesta přes soubor .output z notifikace, odmítnutí obnova
# v --doplnit (s návodem na pokus), vynechání prázdných hodnot, _pole, podpříkaz rozhodnuti, odmítnutí args pro řez, jehož blok
# běží (kód 6, --i-kdyz-bezi), stálá pole .run-args.json v souboru bloku a bez_review kolečka z výsledků stavby. 1.13.0: dluh
# a od_commitu kolečka z markeru, faze, hypotezy.nasazeni, kriticke_cesty_seznam, bezpecnostni_dosah, zúžené puvodni,
# podpříkaz prepocet, varování na zpětné lomítko a args kolečka údržbového běhu. Stálé pole slot (projekt se zkušebním
# slotem): do souboru všech tří bloků, tvar. 1.15.0: přesun dokumentů ze složky výhledu a pole kontrola. Spusť: dev-pipeline/tests/skripty/args-bloku.sh
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../spolecne.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); plugin=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/args-bloku-test.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
proj="$tmp/proj"; mkdir -p "$proj/docs"
wfd="$tmp/tr/-p/sess-x/workflows"; mkdir -p "$wfd"
pass=0; fail=0
ok() { pass=$((pass+1)); }; ko() { fail=$((fail+1)); echo "FAIL $*"; }
ab() { DEV_PIPELINE_TRANSCRIPTS="$tmp/tr" python3 -I "$plugin/scripts/args-bloku.py" "$@" 2>&1; }
j() { jq -c "$1" "$2" 2>/dev/null; }
jq -n '{vize:"/p/docs/vize/v.md", produkt:"/p/docs/produkt.md", ne_cile:"y"}' > "$proj/docs/.run-args.json"

ROW='{"rez":5,"nazev":"Řez pět","body":["F1"]}'
STAVBA='{rez:"05", profil:"lehky", prd_path:"/p/docs/prd/rez-05.md", casti:[{id:"K1"},{id:"K2"}], e2e_sekce:[{nazev:"A",kriterii:3}], hypotezy:{ids:["N1"]}}'
jq -n "{status:\"completed\", workflowName:\"blok-prd\", args:{cwd:\"$proj\", rez:5, args_file:\"docs/.prd-05.json\"}, result:{ok:true, rez:\"05\", faze:\"architekt\", rozdelit_navrh:\"děl\", prd_path:\"/p/docs/prd/rez-05.md\", stavba:$STAVBA}}" > "$wfd/wf_arch-1.json"
jq -n "{status:\"completed\", workflowName:\"blok-prd\", args:{cwd:\"$proj\", rez:5, args_file:\"docs/.prd-05.json\"}, result:{ok:true, rez:\"05\", profil:\"lehky\", prd_path:\"/p/docs/prd/rez-05.md\", stavba:$STAVBA}}" > "$wfd/wf_full-2.json"
jq -n '{status:"completed", workflowName:"blok-prd", args:{cwd:"/x", rez:5, plan_row:{rez:5, nazev:"Z args běhu"}, hypotezy:["h-args"]}, result:{ok:true, rez:"05", prd_path:"/p/x.md", stavba:{rez:"05", prd_path:"/p/x.md"}}}' > "$wfd/wf_args-3.json"
jq -n '{status:"completed", workflowName:"blok-prd", result:{ok:false, rez:"05", duvod:"autor části K2 nevrátil výsledek", prd_path:"/p/x.md"}}' > "$wfd/wf_fail-4.json"
jq -n '{status:"completed", workflowName:"blok-prd", result:{ok:true, rez:"05", stavba:{rez:"05", casti:[]}}}' > "$wfd/wf_bezprd-5.json"
jq -n '{status:"completed", workflowName:"blok-prd", result:{ok:true, rez:"05", profil:"lehky", stavba:{rez:"05", prd_path:"/p/y.md"}}}' > "$wfd/wf_profil-6.json"

# 1. první volání bloku PRD: pole volání do .prd-05.json
o=$(ab prd "$proj" 5 --doplnit "{\"plan_row\":$ROW,\"hypotezy\":[\"h1\"],\"profil\":\"lehky\",\"prd_lehke\":true,\"follow_ups\":\"/p/f.md\"}"); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.rez, .plan_row.nazev, .profil, .prd_lehke]' "$proj/docs/.prd-05.json")" = '["05","Řez pět","lehky",true]' ] && ok || ko "prd-prvni: rc=$rc $o"

# 2. pokračování od autorů podle šablony skillu (jen od_faze + --puvodni-run): plan_row a ostatní pole volání ze základu (N2)
o=$(ab prd "$proj" 5 --puvodni-run wf_arch-1 --doplnit '{"od_faze":"autori"}'); rc=$?
# puvodni nese jen pole, která blok čte (1.13.0, E1): části a cesty ve stavba ano, faze a rozdelit_navrh ne
k=$(j '[.plan_row.nazev, .hypotezy, .profil, .prd_lehke, .follow_ups, .od_faze, (.puvodni | has("faze")), .puvodni.stavba.casti[1].id, .puvodni.stavba.prd_path]' "$proj/docs/.prd-05.json")
[ $rc -eq 0 ] && [ "$k" = '["Řez pět",["h1"],"lehky",true,"/p/f.md","autori",false,"K2","/p/docs/prd/rez-05.md"]' ] && printf '%s' "$o" | grep -q 'z minulého volání' && ok || ko "prd-od-faze-zaklad: rc=$rc $o $k"

# 3. zapracování podle šablony skillu: plan_row zůstává, od_faze z minula do základu nejde
o=$(ab prd "$proj" 5 --puvodni-run wf_full-2 --doplnit '{"rezim":"zapracovani","prd_path":"/p/docs/prd/rez-05.md","e2e_path":"/p/docs/e2e/rez-05.md","nalezy":["chybí pokrytí F1"]}'); rc=$?
k=$(j '[.plan_row.nazev, .rezim, .nalezy, has("od_faze"), .profil, (.puvodni | has("profil")), .puvodni.stavba.e2e_sekce[0].nazev]' "$proj/docs/.prd-05.json")
[ $rc -eq 0 ] && [ "$k" = '["Řez pět","zapracovani",["chybí pokrytí F1"],false,"lehky",false,"A"]' ] && ok || ko "prd-zapracovani-zaklad: rc=$rc $o $k"

# 4. nový plan_row v --doplnit nahradí starý celý (neslučuje se)
o=$(ab prd "$proj" 5 --puvodni-run wf_full-2 --doplnit '{"rezim":"zapracovani","prd_path":"/p","nalezy":["x"],"plan_row":{"rez":5,"nazev":"Nový"}}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '.plan_row' "$proj/docs/.prd-05.json")" = '{"rez":5,"nazev":"Nový"}' ] && ok || ko "prd-novy-plan-row: rc=$rc $o"

# 5. bez .prd-05.json: základ z args předchozího běhu
rm -f "$proj/docs/.prd-05.json"
o=$(ab prd "$proj" 5 --puvodni-run wf_args-3 --doplnit '{"od_faze":"autori"}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.plan_row.nazev, .hypotezy]' "$proj/docs/.prd-05.json")" = '["Z args běhu",["h-args"]]' ] && ok || ko "prd-zaklad-z-args-behu: rc=$rc $o"

# 6. bez základu: zápis projde, hláška varuje před chybějícím plan_row
rm -f "$proj/docs/.prd-05.json"
o=$(ab prd "$proj" 5 --puvodni-run wf_arch-1 --doplnit '{"od_faze":"autori"}'); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'POZOR: plan_row' && ok || ko "prd-bez-zakladu: rc=$rc $o"

# 7. základ jiného řezu se nebere
jq -n "{rez:\"06\", plan_row:{rez:6}}" > "$proj/docs/.prd-05.json"
o=$(ab prd "$proj" 5 --puvodni-run wf_arch-1 --doplnit '{"od_faze":"autori"}'); rc=$?
[ $rc -eq 0 ] && [ "$(j 'has("plan_row")' "$proj/docs/.prd-05.json")" = 'false' ] && ok || ko "prd-zaklad-jiny-rez: rc=$rc $o"

# 8. stavba odmítne neschválený výsledek PRD (N5): ok false, konec po architektovi, stavba bez prd_path
o=$(ab stavba "$proj" 5 --prd-run wf_fail-4); [ $? -eq 5 ] && printf '%s' "$o" | grep -q 'ok: false' && ok || ko "stavba-ok-false: $o"
o=$(ab stavba "$proj" 5 --prd-run wf_arch-1); [ $? -eq 5 ] && printf '%s' "$o" | grep -q 'po architektovi' && ok || ko "stavba-architekt: $o"
o=$(ab stavba "$proj" 5 --prd-run wf_bezprd-5); [ $? -eq 5 ] && printf '%s' "$o" | grep -q 'prd_path' && ok || ko "stavba-bez-prd-path: $o"
[ ! -e "$proj/docs/.stavba-05.json" ] && ok || ko "stavba-odmitnuta-nezapsala"

# 9. profil do stavby: ze stavba, u staršího výsledku z pole profil nahoře
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.profil, .casti[1].id, .e2e_sekce[0].nazev]' "$proj/docs/.stavba-05.json")" = '["lehky","K2","A"]' ] && ok || ko "stavba-profil: rc=$rc $o"
o=$(ab stavba "$proj" 5 --prd-run wf_profil-6); rc=$?
[ $rc -eq 0 ] && [ "$(j '.profil' "$proj/docs/.stavba-05.json")" = '"lehky"' ] && ok || ko "stavba-profil-nahore: rc=$rc $o"

# 10. záložní cesta přes soubor .output z notifikace ({summary, agentCount, logs, result})
jq -n "{summary:\"blok PRD\", agentCount:9, logs:[], result:{ok:true, rez:\"05\", souhrn:\"s\", stavba:$STAVBA}, totalTokens:1}" > "$tmp/wfx.output"
o=$(ab stavba "$proj" 5 --prd-vysledek "$tmp/wfx.output"); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.prd_path, .casti[0].id]' "$proj/docs/.stavba-05.json")" = '["/p/docs/prd/rez-05.md","K1"]' ] && ok || ko "stavba-output: rc=$rc $o"
o=$(ab prd "$proj" 5 --puvodni-vysledek "$tmp/wfx.output" --doplnit "{\"rezim\":\"zapracovani\",\"prd_path\":\"/p\",\"nalezy\":[\"x\"],\"plan_row\":$ROW}"); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.puvodni.souhrn, (.puvodni | has("ok")), .puvodni.stavba.casti[0].id, .plan_row.nazev]' "$proj/docs/.prd-05.json")" = '["s",false,"K1","Řez pět"]' ] && ok || ko "prd-puvodni-output: rc=$rc $o"
o=$(ab stavba "$proj" 5 --prd-run wf_nic-0); [ $? -eq 3 ] && printf '%s' "$o" | grep -q '\.output' && ok || ko "zaloha-hlaska-output: $o"
o=$(ab prd "$proj" 5 --puvodni-run wf_nic-0); [ $? -eq 3 ] && printf '%s' "$o" | grep -q -- '--puvodni-vysledek' && ok || ko "zaloha-puvodni-hlaska: $o"

# 11. skutečný soubor .output staršího běhu (jen čtení, když na stroji je): starý tvar výsledku se rozbalí
real=/private/tmp/claude-501/-Users-martinzeiler-Desktop-CK-Go2/b73320b0-1bca-4aa1-9727-1474b3b81387/tasks/wf1wa23ij.output
if [ -r "$real" ]; then
  rr=$(jq -r '.result.rez // empty' "$real")
  o=$(ab stavba "$proj" "$rr" --prd-vysledek "$real"); rc=$?
  [ $rc -eq 0 ] && [ "$(j '.prd_path | length > 0' "$proj/docs/.stavba-$rr.json")" = 'true' ] && ok || ko "stavba-skutecny-output: rc=$rc $o"
fi

# 12. obnova patří do volání bloku: --doplnit s ní skončí kódem 2 a soubor nevznikne ani nepřepíše starý; bez pokus ≥ 1
# hláška říká, odkud pokus vzít (číslo přerušeného pokusu, nikdy +1), s pokusem říká, že obnova patří do volání
rm -f "$proj/docs/.stavba-05.json"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"obnova":{}}'); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'obnova bez pokus ≥ 1' && printf '%s' "$o" | grep -q 'číslo přerušeného pokusu' && printf '%s' "$o" | grep -q 'nikdy +1' && [ ! -e "$proj/docs/.stavba-05.json" ] && ok || ko "obnova-bez-pokusu: rc=$rc $o"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"obnova":{"od_faze":"deploy","znacka":"x","pokus":0}}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'bez pokus' && ok || ko "obnova-pokus-nula: $o"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"obnova":{"od_faze":"deploy","znacka":"x","pokus":"2"}}'); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'obnova patří do volání bloku' && printf '%s' "$o" | grep -q '"pokus": "2"' && [ ! -e "$proj/docs/.stavba-05.json" ] && ok || ko "obnova-s-pokusem: rc=$rc $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","obnova":{"od_faze":"deploy"}}'); [ $? -eq 2 ] && ok || ko "obnova-kolecko-odmitnuta: $o"
# 1.9.0: obnova.bez_cache (bool) a obnova.app_pristup (řetězec) projdou tvarem (hláška je opíše do volání bloku); jiný tvar
# a neznámý klíč skončí vlastní hláškou; app_pristup nad 1 500 znaků skončí kódem 2 v --doplnit, v obnově i v .run-args.json
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"obnova":{"od_faze":"deploy","znacka":"x","pokus":2,"bez_cache":true,"app_pristup":"nové heslo v 1Password"}}'); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'obnova patří do volání bloku' && printf '%s' "$o" | grep -q '"bez_cache": true' && printf '%s' "$o" | grep -q '"app_pristup": "nové heslo' && ok || ko "obnova-bez-cache-projde: rc=$rc $o"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"obnova":{"od_faze":"deploy","pokus":2,"bez_cache":"ano"}}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'bez_cache musí být true nebo false' && ok || ko "obnova-bez-cache-tvar: $o"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"obnova":{"od_faze":"deploy","pokus":2,"cache":false}}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'neznámé klíče cache' && ok || ko "obnova-neznamy-klic: $o"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"obnova":{"od_faze":"deploy","pokus":2,"rozhodnuti_majitele":["2026-10-26 10:00 nasazuj hned"]}}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'obnova patří do volání bloku' && printf '%s' "$o" | grep -q 'nasazuj hned' && ok || ko "obnova-rozhodnuti-projde: $o"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"obnova":{"od_faze":"deploy","pokus":2,"rozhodnuti_majitele":"nasazuj hned"}}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'rozhodnuti_majitele musí být seznam řetězců' && ok || ko "obnova-rozhodnuti-tvar: $o"
dlouhy=$(head -c 1600 /dev/zero | tr '\0' 'a')
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit "{\"obnova\":{\"od_faze\":\"deploy\",\"pokus\":2,\"app_pristup\":\"$dlouhy\"}}"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'app_pristup má 1600 znaků, strop je 1500' && ok || ko "obnova-app-pristup-dlouhy: $o"
rm -f "$proj/docs/.stavba-05.json"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit "{\"app_pristup\":\"$dlouhy\"}"); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q -- '--doplnit: app_pristup má 1600 znaků' && printf '%s' "$o" | grep -q 'runbook' && [ ! -e "$proj/docs/.stavba-05.json" ] && ok || ko "doplnit-app-pristup-dlouhy: rc=$rc $o"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"app_pristup":"heslo v 1Password, položka web"}'); [ $? -eq 0 ] && ok || ko "doplnit-app-pristup-kratky: $o"
jq -n --arg a "$dlouhy" '{vize:"/p/docs/vize/v.md", app_pristup:$a}' > "$proj/docs/.run-args.json"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'docs/.run-args.json: app_pristup má 1600 znaků' && ok || ko "run-args-app-pristup-dlouhy: $o"
jq -n '{vize:"/p/docs/vize/v.md", produkt:"/p/docs/produkt.md", ne_cile:"y"}' > "$proj/docs/.run-args.json"
o=$(ab --help); [ $? -eq 0 ] && printf '%s' "$o" | grep -q 'args-bloku.py stavba' && ok || ko "help: $o"

# 13. (1.7.0) prázdné hodnoty (null, "", [], {}) se nepíšou, rez vždy; soubor nese i neprázdná stálá pole .run-args.json
# (spec H1, agent opisuje jediný soubor); _pole = klíče sloučeného souboru
jq -n '{vize:"/p/docs/vize/v.md", produkt:"", ne_cile:"y", rozhodnuti_majitele:["2026-10-06 12:50 bez čekání"], rychle_kontroly:"pnpm verify:arch", _pole:["stare"]}' > "$proj/docs/.run-args.json"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"prd_stale":[],"mazane_pozdeji":null,"hypotezy":{"text":[]},"profil":"","max_pokusu":1,"runtime_dopad":false}'); rc=$?
k=$(j '[has("prd_stale"), has("mazane_pozdeji"), .hypotezy.ids, .hypotezy.text, has("profil"), .max_pokusu, .runtime_dopad, .rez]' "$proj/docs/.stavba-05.json")
# profil z výsledku PRD je "lehky", prázdný --doplnit ho přepíše na "" a prázdné pole se nepíše; hypotezy {ids, text:[]} zůstává objektem
[ $rc -eq 0 ] && [ "$k" = '[false,false,["N1"],[],false,1,false,"05"]' ] && ok || ko "prazdne-hodnoty: rc=$rc $o $k"
p=$(j '._pole' "$proj/docs/.stavba-05.json")
ex=$(jq -c --argjson f "$(jq -c 'del(._pole, ._delky) | keys' "$proj/docs/.stavba-05.json")" -n '$f + ["ne_cile","rozhodnuti_majitele","rychle_kontroly","vize"] | unique')
[ "$p" = "$ex" ] && ! printf '%s' "$p" | grep -q -e '"produkt"' -e '"_pole"' -e '"stare"' && ok || ko "pole-sjednoceni: $p (čekáno $ex)"
printf '%s' "$o" | grep -q '_pole' && ko "pole-ve-vypisu: $o" || ok
k=$(j '[.vize, .ne_cile, .rychle_kontroly, .rozhodnuti_majitele, has("produkt"), (._pole == (del(._pole, ._delky) | keys))]' "$proj/docs/.stavba-05.json")
[ "$k" = '["/p/docs/vize/v.md","y","pnpm verify:arch",["2026-10-06 12:50 bez čekání"],false,true]' ] && ok || ko "stala-v-souboru: $k"
o=$(ab prd "$proj" 5 --doplnit "{\"plan_row\":$ROW,\"ne_cile\":\"z doplnit\"}"); [ "$(j '.ne_cile' "$proj/docs/.prd-05.json")" = '"z doplnit"' ] && ok || ko "stala-prednost-doplnit: $o"
# rozhodnutí majitele a rychlé kontroly jsou stálá pole: ze stavby z výsledku PRD se vynechají (mohla zastarat) a soubor je
# nese z .run-args.json
jq -n "{status:\"completed\", workflowName:\"blok-prd\", result:{ok:true, rez:\"05\", stavba:{rez:\"05\", prd_path:\"/p/z.md\", rozhodnuti_majitele:[\"x\"], rychle_kontroly:\"y\", obnova:{}}}}" > "$wfd/wf_stala-7.json"
o=$(ab stavba "$proj" 5 --prd-run wf_stala-7); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.rozhodnuti_majitele, .rychle_kontroly, has("obnova")]' "$proj/docs/.stavba-05.json")" = '[["2026-10-06 12:50 bez čekání"],"pnpm verify:arch",false]' ] && ok || ko "stala-ze-stavby: rc=$rc $o"
# bez .run-args.json: _pole jen klíče souboru
rm -f "$proj/docs/.run-args.json"
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '._pole == (del(._pole, ._delky) | keys)' "$proj/docs/.kolecko.json")" = 'true' ] && ok || ko "pole-bez-run-args: rc=$rc $o"

# 14. (1.7.0) podpříkaz rozhodnuti: připíše citaci s časem do .run-args.json, ostatní pole nechá, vypíše jen počet
jq -n '{vize:"/p/v.md", ne_cile:"y"}' > "$proj/docs/.run-args.json"
o=$(ab rozhodnuti "$proj" --text 've vizi jsme žádné   čekání neměli; "spouštěj ručně"'); rc=$?
[ $rc -eq 0 ] && [ "$o" = 'docs/.run-args.json: rozhodnuti_majitele 1 položek' ] && ok || ko "rozhodnuti-prvni: rc=$rc $o"
o=$(ab rozhodnuti "$proj" --text 'druhé'); rc=$?
k=$(j '[.vize, .ne_cile, (.rozhodnuti_majitele | length), (.rozhodnuti_majitele[0] | test("^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2} ve vizi jsme žádné čekání neměli; \"spouštěj ručně\"$")), (.rozhodnuti_majitele[1] | endswith(" druhé"))]' "$proj/docs/.run-args.json")
[ $rc -eq 0 ] && [ "$k" = '["/p/v.md","y",2,true,true]' ] && ok || ko "rozhodnuti-druhe: rc=$rc $o $k"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); [ $? -eq 0 ] && [ "$(j '._pole | index("rozhodnuti_majitele") != null' "$proj/docs/.stavba-05.json")" = 'true' ] && ok || ko "rozhodnuti-v-pole: $o"
o=$(ab rozhodnuti "$proj" --text '   '); [ $? -eq 2 ] && ok || ko "rozhodnuti-prazdne: $o"
o=$(ab rozhodnuti "$proj" 've vizi'); [ $? -eq 2 ] && ok || ko "rozhodnuti-bez-text: $o"
echo '{neni' > "$proj/docs/.run-args.json"
o=$(ab rozhodnuti "$proj" --text 'x'); [ $? -eq 2 ] && [ "$(cat "$proj/docs/.run-args.json")" = '{neni' ] && ok || ko "rozhodnuti-nevalidni-nepreps: $o"
rm -f "$proj/docs/.run-args.json"
o=$(ab rozhodnuti "$proj" --text 'bez souboru'); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'založen' && [ "$(j '.rozhodnuti_majitele | length' "$proj/docs/.run-args.json")" = 1 ] && ok || ko "rozhodnuti-bez-souboru: rc=$rc $o"

# běžící blok téhož typu a řezu (co-dela.sh --bezici nad session z markeru): kód 6 a soubor se nezapíše; jiný řez, jiný
# typ, doběhlý blok, blok bez známého řezu a --i-kdyz-bezi projdou; zombie (journal i agenti mlčí přes 2 h, stejně vypadá
# čekání na usage limit) blokuje s vlastní hláškou
jq -n '{session_id:"sess-x", started:"2026-10-29T10:00:00Z", vize:"docs/vize/v.md", slug:"v"}' > "$proj/docs/.orchestrator-run"
sx="$tmp/tr/-p/sess-x"; mkdir -p "$sx/workflows/scripts"
bezi() { # wf blok label(prázdný = jen launched)
  mkdir -p "$sx/subagents/workflows/$1"; printf "phases: [\n  { title: 'Vstup' },\n]\n" > "$sx/workflows/scripts/$2-$1.js"
  { jq -cn '{type:"launched"}'; [ -n "$3" ] && jq -cn --arg l "$3" '{type:"started", agentId:"a-\($l)", key:"k", label:$l, phase:"Vstup"}'; } > "$sx/subagents/workflows/$1/journal.jsonl"
}
bezi wf_bezi-7 blok-prd 'args:řez 07'
o=$(ab prd "$proj" 7 --doplnit "{\"plan_row\":$ROW}"); rc=$?
[ $rc -eq 6 ] && printf '%s' "$o" | grep -q 'co-dela.sh --kratce' && printf '%s' "$o" | grep -q 'wf_bezi-7' && [ ! -e "$proj/docs/.prd-07.json" ] && ok || ko "bezi-stejny-rez: rc=$rc $o"
o=$(ab prd "$proj" 7 --i-kdyz-bezi --doplnit "{\"plan_row\":$ROW}"); [ $? -eq 0 ] && [ -e "$proj/docs/.prd-07.json" ] && ok || ko "bezi-i-kdyz: $o"
o=$(ab prd "$proj" 8 --doplnit "{\"plan_row\":$ROW}"); [ $? -eq 0 ] && ok || ko "bezi-jiny-rez: $o"
o=$(ab stavba "$proj" 7 --prd-run wf_full-2); [ $? -eq 4 ] && ok || ko "bezi-jiny-typ (projde kontrolou, padne až na řezu výsledku): $o"
jq -n '{status:"completed", workflowName:"blok-prd", result:{ok:true}}' > "$sx/workflows/wf_bezi-7.json"
touch -t 202610290900 "$sx/subagents/workflows/wf_bezi-7/journal.jsonl"
o=$(ab prd "$proj" 7 --doplnit "{\"plan_row\":$ROW}"); [ $? -eq 0 ] && ok || ko "dobehly-neblokuje: $o"
bezi wf_bezi-8 blok-prd ''
o=$(ab prd "$proj" 9 --doplnit "{\"plan_row\":$ROW}"); [ $? -eq 0 ] && ok || ko "bez-rezu-neblokuje: $o"
rm -rf "$sx/subagents/workflows/wf_bezi-8"
# rez z args stavového souboru obnoveného běhu (journal o víc než 5 s novější než stavový soubor = běží)
bezi wf_bezi-10 blok-stavby ''
jq -n '{status:"completed", workflowName:"blok-stavby", args:{rez:"11", args_file:"docs/.stavba-11.json"}, result:{ok:true, vysledek:"zastaveno"}}' > "$sx/workflows/wf_bezi-10.json"
touch -t 202610290900 "$sx/workflows/wf_bezi-10.json"
o=$(ab stavba "$proj" 11 --prd-run wf_full-2); [ $? -eq 6 ] && ok || ko "rez-z-args-obnovy: $o"
rm -rf "$sx/subagents/workflows/wf_bezi-10" "$sx/workflows/wf_bezi-10.json" "$sx/workflows/scripts/blok-stavby-wf_bezi-10.js"
# zombie: journal i agent bez výsledku mlčí přes 2 h; blokuje, hláška zmíní usage limit a --i-kdyz-bezi
bezi wf_bezi-11 blok-prd 'args:řez 12'
touch -t 202610280900 "$sx/subagents/workflows/wf_bezi-11/journal.jsonl"
o=$(ab prd "$proj" 12 --doplnit "{\"plan_row\":$ROW}"); rc=$?
[ $rc -eq 6 ] && printf '%s' "$o" | grep -q 'mlčí přes 2 h' && printf '%s' "$o" | grep -q 'usage limit' && printf '%s' "$o" | grep -q -- '--i-kdyz-bezi' && ok || ko "zombie-blokuje: rc=$rc $o"
o=$(ab prd "$proj" 12 --i-kdyz-bezi --doplnit "{\"plan_row\":$ROW}"); [ $? -eq 0 ] && ok || ko "zombie-i-kdyz: $o"
rm -rf "$sx/subagents/workflows/wf_bezi-11"
bezi wf_bezi-9 blok-kolecko 'thermo:kolečko'
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); [ $? -eq 6 ] && ok || ko "bezi-kolecko: $o"
rm -rf "$sx/subagents/workflows/wf_bezi-9"

# kolecko: bez_review ze souborů výsledku stavby (.vysledek-stavba-NN.json i -zastaveno.json, podle řezu, commit jednou,
# rez ze souboru, jinak z jména); --doplnit přepíše
jq -n '{rez:"07", vysledek:"hotovo", bez_review:[{commit:"bbb", popis:"oprava po E2E 40 ř."}, {commit:"aaa", popis:"znovu"}]}' > "$proj/docs/.vysledek-stavba-07.json"
jq -n '{rez:"05", vysledek:"hotovo", bez_review:[{commit:"aaa", popis:"fix brány po review"}]}' > "$proj/docs/.vysledek-stavba-05.json"
jq -n '{bez_review:[{commit:"ddd", popis:"pokus 1 nasadil"}], follow_ups:[]}' > "$proj/docs/.vysledek-stavba-10-zastaveno.json"
jq -n '{rez:"08", vysledek:"hotovo"}' > "$proj/docs/.vysledek-stavba-08.json"
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); rc=$?
k=$(j '[(.bez_review | map(.rez + ":" + .commit)), (._pole | index("bez_review") != null)]' "$proj/docs/.kolecko.json")
[ $rc -eq 0 ] && [ "$k" = '[["05:aaa","07:bbb","10:ddd"],true]' ] && printf '%s' "$o" | grep -q 'bez_review: 3 commitů' && ok || ko "kolecko-bez-review: rc=$rc $o $k"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","bez_review":[{"commit":"ccc","popis":"ručně"}]}'); [ "$(j '[.bez_review[].commit]' "$proj/docs/.kolecko.json")" = '["ccc"]' ] && ok || ko "kolecko-bez-review-doplnit: $o"
rm -f "$proj/docs/.vysledek-stavba-"*.json
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); [ "$(j 'has("bez_review")' "$proj/docs/.kolecko.json")" = 'false' ] && ok || ko "kolecko-bez-review-zadne: $o"
rm -f "$proj/docs/.orchestrator-run"

# _delky (spec E2): shoda s JSON.stringify v UTF-16 jednotkách, i pro emoji, uvozovky, řídicí znaky a celé číslo jako float
o=$(ab kolecko "$proj" --doplnit '{"base":"main","rozhodnuti_majitele":["věta s „uvozovkami“, 😀 a \"\\ \n\t\u0001"],"pole":{"b":[1.0,2.5,true,null],"a":"č"},"cislo":3.0}'); rc=$?
s=$(node -e 'const d=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));const c=Object.keys(d).filter(k=>!["_pole","_delky"].includes(k));console.log(c.every(k=>JSON.stringify(d[k]).length===d._delky[k])&&c.length===Object.keys(d._delky).length&&d._delky._pole===undefined)' "$proj/docs/.kolecko.json")
[ $rc -eq 0 ] && [ "$s" = 'true' ] && ok || ko "delky-utf16: rc=$rc s=$s $o"
printf '%s' "$o" | grep -q '_delky' && ko "delky-ve-vypisu: $o" || ok
# číslo, které Python a JS zapíší jinak (exponent, nad 2^53), by dalo falešné „opis nesedí“: takové pole se délkou nekontroluje, ostatní ano
o=$(ab kolecko "$proj" --doplnit '{"base":"main","a_exp":[0.00005],"a_mez":1e-7,"a_velke":1e21,"a_int":12345678901234567890,"a_float":1.25,"a_cele":3.0,"a_vnoreni":{"x":[1,2.5]}}'); rc=$?
k=$(j '._delky | [has("a_exp"), has("a_mez"), has("a_velke"), has("a_int"), has("a_float"), has("a_cele"), has("a_vnoreni")]' "$proj/docs/.kolecko.json")
[ $rc -eq 0 ] && [ "$k" = '[false,false,false,false,true,true,true]' ] && ok || ko "delky-cisla-js: rc=$rc $k $o"
s=$(node -e 'const d=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));console.log(Object.keys(d._delky).every(k=>JSON.stringify(d[k]).length===d._delky[k]))' "$proj/docs/.kolecko.json")
[ "$s" = 'true' ] && ok || ko "delky-cisla-shoda: $s"

# rozhodnuti (spec E1): překročení stropu 8 000 znaků hlásí, kolik položek bloky nedostanou
jq -n '{vize:"/p/v.md", rozhodnuti_majitele:[]}' > "$proj/docs/.run-args.json"
for i in 1 2 3; do ab rozhodnuti "$proj" --text "$(printf 'x%.0s' $(seq 1 3000))" > /dev/null; done
o=$(ab rozhodnuti "$proj" --text "nová"); [ $? -eq 0 ] && printf '%s' "$o" | grep -q 'POZOR: nad strop 8000 znaků bloky nedostanou 1 nejstarších' && ok || ko "rozhodnuti-strop: $o"
jq -n '{vize:"/p/v.md"}' > "$proj/docs/.run-args.json"
o=$(ab rozhodnuti "$proj" --text "krátké"); printf '%s' "$o" | grep -q 'POZOR' && ko "rozhodnuti-pod-stropem: $o" || ok

# prd_lehke z výsledku PRD do stavby (spec H7), deploy_podminky a nové klíče obnovy (spec I2, G2)
jq -n '{status:"completed", workflowName:"blok-prd", result:{ok:true, rez:"05", prd_path:"/p/x.md", prd_lehke:true}}' > "$wfd/wf_lehke-7.json"
o=$(ab stavba "$proj" 5 --prd-run wf_lehke-7); [ $? -eq 0 ] && [ "$(j '.prd_lehke' "$proj/docs/.stavba-05.json")" = 'true' ] && ok || ko "prd-lehke-do-stavby: $o"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"deploy_podminky":[{"popis":"neběží import","kontrola":"psql","pravidlo":"0"}]}'); [ $? -eq 0 ] && [ "$(j '.deploy_podminky[0].popis' "$proj/docs/.stavba-05.json")" = '"neběží import"' ] && ok || ko "podminky: $o"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"deploy_podminky":["neběží import"]}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'deploy_podminky musí být' && ok || ko "podminky-tvar: $o"
# deploy_podminky[].plati: jen vzdy nebo pri-zasahu, do souboru beze změny (chybějící skript nedoplňuje, výchozí řeší blok);
# jiná hodnota končí kódem 2 a soubor args nepřepíše
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"deploy_podminky":[{"popis":"doměření běží","kontrola":"dotaz C1","pravidlo":"nezapisuj do 9 tabulek","plati":"pri-zasahu"},{"popis":"mimo okno","plati":"vzdy"},{"popis":"neběží import"}]}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.deploy_podminky[] | [.popis, .plati, has("plati")]]' "$proj/docs/.stavba-05.json")" = '[["doměření běží","pri-zasahu",true],["mimo okno","vzdy",true],["neběží import",null,false]]' ] && ok || ko "podminky-plati: rc=$rc $o $(j '.deploy_podminky' "$proj/docs/.stavba-05.json")"
pred=$(cat "$proj/docs/.stavba-05.json")
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"deploy_podminky":[{"popis":"a"},{"popis":"b","plati":"pri zasahu"}]}'); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'args-bloku: deploy_podminky[1].plati musí být "vzdy" nebo "pri-zasahu", ne "pri zasahu"; bez pole platí podmínka vždy' && ok || ko "podminky-plati-neplatne: rc=$rc $o"
[ "$(cat "$proj/docs/.stavba-05.json")" = "$pred" ] && ok || ko "podminky-plati-neplatne-soubor: soubor args se po chybě změnil"
for v in 'null' '""' 'true' '["vzdy"]' '"Vzdy"'; do
  o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit "{\"deploy_podminky\":[{\"popis\":\"a\",\"plati\":$v}]}"); [ $? -eq 2 ] && printf '%s' "$o" | grep -qF 'deploy_podminky[0].plati musí být' && ok || ko "podminky-plati-$v: $o"
done
o=$(ab kolecko "$proj" --doplnit '{"obnova":{"od_faze":"deploy","pokus":1,"jen_kriteria":["AK2"],"pokyn_orchestratora":"x"}}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'patří do volání' && ok || ko "obnova-nove-klice: $o"
o=$(ab kolecko "$proj" --doplnit '{"obnova":{"od_faze":"deploy","pokus":1,"jen_kriteria":"AK2"}}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'jen_kriteria musí být' && ok || ko "obnova-jen-tvar: $o"

# ---------- 1.13.0 ----------
# B1: kolečko bere dluh jen z běhu. start_commit z markeru (kontrakt: docs/.orchestrator-run nese start_commit a cesta) jde do
# souboru jako dluh "beh" a od_commitu; --doplnit je smí přepsat; marker bez start_commit pole nezapíše a vypíše pozor:
rm -f "$proj/docs/.run-args.json" "$proj/docs/handoff.md"
jq -n '{session_id:"sess-bez-behu", started:"2026-12-17T08:00:00Z", vize:"docs/vize/v.md", slug:"v", start_commit:"3d9bfd2aa0c1", cesta:"plna"}' > "$proj/docs/.orchestrator-run"
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); rc=$?
k=$(j '[.dluh, .od_commitu, (._pole | index("dluh") != null), (._pole | index("od_commitu") != null), ._delky.dluh]' "$proj/docs/.kolecko.json")
[ $rc -eq 0 ] && [ "$k" = '["beh","3d9bfd2aa0c1",true,true,5]' ] && ok || ko "kolecko-dluh-beh: rc=$rc $o $k"
printf '%s' "$o" | grep -q '^pozor:' && ko "kolecko-dluh-beh-bez-pozor: $o" || ok
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"vse"}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '.dluh' "$proj/docs/.kolecko.json")" = '"vse"' ] && ok || ko "kolecko-dluh-doplnit-vse: rc=$rc $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","od_commitu":"abc1234"}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.dluh, .od_commitu]' "$proj/docs/.kolecko.json")" = '["beh","abc1234"]' ] && ok || ko "kolecko-od-commitu-doplnit: rc=$rc $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"vse","od_commitu":""}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.dluh, has("od_commitu")]' "$proj/docs/.kolecko.json")" = '["vse",false]' ] && ok || ko "kolecko-dluh-vse-bez-commitu: rc=$rc $o"
pred=$(cat "$proj/docs/.kolecko.json")
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"vize"}'); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'args-bloku: kolecko: dluh musí být "beh" (položky follow-ups vzniklé v běhu) nebo "vse", ne "vize"' && [ "$(cat "$proj/docs/.kolecko.json")" = "$pred" ] && ok || ko "kolecko-dluh-neznamy: rc=$rc $o"
jq -n '{session_id:"sess-bez-behu", vize:"docs/vize/v.md", slug:"v"}' > "$proj/docs/.orchestrator-run"
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[has("dluh"), has("od_commitu")]' "$proj/docs/.kolecko.json")" = '[false,false]' ] && printf '%s\n' "$o" | grep -q '^pozor: docs/.orchestrator-run nenese start_commit' && printf '%s\n' "$o" | sed -n 1p | grep -q '^docs/.kolecko.json: ' && ok || ko "kolecko-bez-start-commit: rc=$rc $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"beh"}'); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'dluh "beh" potřebuje od_commitu' && ok || ko "kolecko-beh-bez-commitu: rc=$rc $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"beh","od_commitu":"abc1234"}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.dluh, .od_commitu]' "$proj/docs/.kolecko.json")" = '["beh","abc1234"]' ] && ! printf '%s' "$o" | grep -q '^pozor:' && ok || ko "kolecko-beh-z-doplnit: rc=$rc $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"beh","od_commitu":"HEAD~3"}'); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'od_commitu musí být hash commitu (7 až 40 šestnáctkových znaků)' && ok || ko "kolecko-od-commitu-neni-hash: rc=$rc $o"
# stavba ani PRD pole dluh nedostanou
o=$(ab prd "$proj" 5 --doplnit "{\"plan_row\":$ROW}"); [ "$(j '[has("dluh"), has("od_commitu")]' "$proj/docs/.prd-05.json")" = '[false,false]' ] && ok || ko "dluh-jen-kolecko: $o"

# A4: faze kolečka jen z hodnot thermo, kolo 1, dluh, bezpecnost; neznámá hodnota, prázdný seznam a jiný tvar kód 2 a soubor
# se nepřepíše; na lehké cestě (handoff, jinak marker) bez faze řádek pozor:
jq -n '{session_id:"sess-bez-behu", vize:"docs/vize/v.md", slug:"v", start_commit:"3d9bfd2aa0c1", cesta:"lehka"}' > "$proj/docs/.orchestrator-run"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","faze":["bezpecnost"]}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.faze, (._pole | index("faze") != null)]' "$proj/docs/.kolecko.json")" = '[["bezpecnost"],true]' ] && ! printf '%s' "$o" | grep -q '^pozor:' && ok || ko "faze-bezpecnost: rc=$rc $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","faze":["thermo","kolo 1","dluh","bezpecnost"]}'); [ $? -eq 0 ] && [ "$(j '.faze | length' "$proj/docs/.kolecko.json")" = 4 ] && ok || ko "faze-vsechny: $o"
pred=$(cat "$proj/docs/.kolecko.json")
o=$(ab kolecko "$proj" --doplnit '{"base":"main","faze":["bezpecnost","kolo1"]}'); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'args-bloku: kolecko: faze nese neznámou hodnotu "kolo1"; povolené: thermo, kolo 1, dluh, bezpecnost' && [ "$(cat "$proj/docs/.kolecko.json")" = "$pred" ] && ok || ko "faze-neznama: rc=$rc $o"
for v in '[]' '"bezpecnost"' '[1]' '{"a":1}'; do
  o=$(ab kolecko "$proj" --doplnit "{\"base\":\"main\",\"faze\":$v}"); [ $? -eq 2 ] && printf '%s' "$o" | grep -qF 'faze musí být neprázdný seznam z hodnot thermo, kolo 1, dluh, bezpecnost' && ok || ko "faze-tvar-$v: $o"
done
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); rc=$?
[ $rc -eq 0 ] && printf '%s\n' "$o" | grep -q '^pozor: běh je na lehké cestě a soubor kolečka nemá faze' && ok || ko "faze-lehka-bez-faze: rc=$rc $o"
# přechod na plnou zapisuje orchestrátor do handoffu: handoff má před markerem přednost
printf '%s\n' '# Běh vize v' 'stav běhu: čeká: finální fáze' 'cesta: plná (od 2026-12-17: diff 2 700 ř. nad prahem)' 'branch: vize/v' > "$proj/docs/handoff.md"
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); printf '%s' "$o" | grep -q '^pozor:' && ko "faze-handoff-plna: $o" || ok
printf '%s\n' '# Běh vize v' 'stav běhu: čeká: finální fáze' 'cesta: lehká' 'branch: vize/v' > "$proj/docs/handoff.md"
jq -n '{session_id:"sess-bez-behu", vize:"docs/vize/v.md", slug:"v", start_commit:"3d9bfd2aa0c1", cesta:"plna"}' > "$proj/docs/.orchestrator-run"
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); printf '%s\n' "$o" | grep -q '^pozor: běh je na lehké cestě' && ok || ko "faze-handoff-lehka: $o"
rm -f "$proj/docs/handoff.md"

# E5: hypotezy.nasazeni (pokyny orchestrátora k nasazení) jde do souboru kolečka i stavby; ve stavbě se slučuje s hypotezy
# z bloku PRD; nad 1 500 znaků a jiný typ než řetězec kód 2
o=$(ab kolecko "$proj" --doplnit '{"base":"main","faze":["bezpecnost"],"hypotezy":{"nasazeni":"nasaď i Worker úloh (apps/jobs), API s --env production"}}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.hypotezy.nasazeni, (._pole | index("hypotezy") != null)]' "$proj/docs/.kolecko.json")" = '["nasaď i Worker úloh (apps/jobs), API s --env production",true]' ] && ok || ko "nasazeni-kolecko: rc=$rc $o"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"hypotezy":{"text":["h"],"nasazeni":"API vždy s --env production"}}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.hypotezy.ids, .hypotezy.text, .hypotezy.nasazeni]' "$proj/docs/.stavba-05.json")" = '[["N1"],["h"],"API vždy s --env production"]' ] && ok || ko "nasazeni-stavba: rc=$rc $o"
pred=$(cat "$proj/docs/.stavba-05.json")
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit "{\"hypotezy\":{\"nasazeni\":\"$dlouhy\"}}"); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q -- '--doplnit: hypotezy.nasazeni má 1600 znaků, strop je 1500' && [ "$(cat "$proj/docs/.stavba-05.json")" = "$pred" ] && ok || ko "nasazeni-dlouhe: rc=$rc $o"
o=$(ab kolecko "$proj" --doplnit "{\"base\":\"main\",\"hypotezy\":{\"nasazeni\":\"$dlouhy\"}}"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'hypotezy.nasazeni má 1600 znaků' && ok || ko "nasazeni-dlouhe-kolecko: $o"
# text jako pole vět (tvar stavby) kolečko spojí; pole s něčím jiným než řetězci odmítne
o=$(ab kolecko "$proj" --doplnit '{"base":"main","hypotezy":{"text":["bublina přes cenu;"," ","řazení"]}}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '.hypotezy.text' "$proj/docs/.kolecko.json")" = '"bublina přes cenu; řazení"' ] && ok || ko "hypotezy-text-pole-kolecko: rc=$rc $o $(j .hypotezy "$proj/docs/.kolecko.json")"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","hypotezy":{"text":[{"a":1}]}}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'řetězec nebo pole řetězců' && ok || ko "hypotezy-text-pole-vadne: $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","hypotezy":{"nasazeni":["a"]}}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'hypotezy.nasazeni musí být řetězec' && ok || ko "nasazeni-tvar: $o"
# 1.16.0, A3: kolečko čte jen {text, nasazeni}; pole vět (tvar bloku PRD) prošlo a blok skončil na „opis nesedí“
o=$(ab kolecko "$proj" --doplnit '{"base":"main","hypotezy":{"text":"přepočet cen u dětí dává jinou částku","nasazeni":"API první"}}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '.hypotezy' "$proj/docs/.kolecko.json" | tr -d ' \n')" = '{"text":"přepočetcenudětídávájinoučástku","nasazeni":"APIprvní"}' ] && ok || ko "hypotezy-text-kolecko: rc=$rc $o"
pred=$(cat "$proj/docs/.kolecko.json")
for v in '["h1","h2"]' '"h1"' '{"ids":["N1"]}' '{"text":{"a":"h1"}}'; do
  o=$(ab kolecko "$proj" --doplnit "{\"base\":\"main\",\"hypotezy\":$v}"); rc=$?
  [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'v kolečku je hypotezy objekt {"text"' && [ "$(cat "$proj/docs/.kolecko.json")" = "$pred" ] && ok || ko "hypotezy-tvar-kolecko $v: rc=$rc $o"
done
o=$(ab kolecko "$proj" --doplnit "{\"base\":\"main\",\"hypotezy\":{\"text\":\"$dlouhy$dlouhy\"}}"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'hypotezy.text má 3200 znaků, strop je 2000' && ok || ko "hypotezy-text-dlouhy: $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","hypotezy":[]}'); rc=$?
[ $rc -eq 0 ] && [ "$(j 'has("hypotezy")' "$proj/docs/.kolecko.json")" = false ] && ok || ko "hypotezy-prazdne-kolecko: rc=$rc $o"
jq '.hypotezy = ["h1"]' "$proj/docs/.kolecko.json" > "$tmp/kol.json" && cp "$tmp/kol.json" "$proj/docs/.kolecko.json"
o=$(ab prepocet "$proj/docs/.kolecko.json"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'v kolečku je hypotezy objekt' && ok || ko "hypotezy-prepocet-kolecko: $o"
# stavba bere dál i seznam vět (hypotezy.text)
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"hypotezy":{"text":["h1","h2"]}}'); [ $? -eq 0 ] && ok || ko "hypotezy-stavba-text: $o"
rm -f "$proj/docs/.orchestrator-run"

# A5: stálé pole kriticke_cesty_seznam (cesta k seznamu kritických cest od kořene projektu) se z docs/.run-args.json přenese
# do souboru každého bloku; hodnotu z výsledku PRD (mohla zastarat) stavba nebere
jq -n '{vize:"/p/docs/vize/v.md", kriticke_cesty_seznam:"ops/kriticke-cesty.json"}' > "$proj/docs/.run-args.json"
jq -n '{status:"completed", workflowName:"blok-prd", result:{ok:true, rez:"05", migrace:false, bezpecnostni_dosah:{ano:true, duvod:"řez mění přihlášení"}, stavba:{rez:"05", prd_path:"/p/z.md", kriticke_cesty_seznam:"stara/cesta.json", bezpecnostni_dosah:{ano:true, duvod:"řez mění přihlášení"}, soubory_rezu:["apps/api/src/auth/login.ts"]}}}' > "$wfd/wf_dosah-8.json"
o=$(ab stavba "$proj" 5 --prd-run wf_dosah-8); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.kriticke_cesty_seznam, (._pole | index("kriticke_cesty_seznam") != null)]' "$proj/docs/.stavba-05.json")" = '["ops/kriticke-cesty.json",true]' ] && ok || ko "kriticke-cesty-stavba: rc=$rc $o"
o=$(ab prd "$proj" 5 --doplnit "{\"plan_row\":$ROW}"); [ "$(j '.kriticke_cesty_seznam' "$proj/docs/.prd-05.json")" = '"ops/kriticke-cesty.json"' ] && ok || ko "kriticke-cesty-prd: $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"vse"}'); [ "$(j '.kriticke_cesty_seznam' "$proj/docs/.kolecko.json")" = '"ops/kriticke-cesty.json"' ] && ok || ko "kriticke-cesty-kolecko: $o"
# kontrakt 7: bezpecnostni_dosah ze stavba návratu PRD jde do souboru stavby; výsledek, který ho má jen nahoře (starší tvar
# stavba, nebo výsledek bez pole stavba), ho stavbě předá taky
o=$(ab stavba "$proj" 5 --prd-run wf_dosah-8); [ "$(j '[.bezpecnostni_dosah.ano, .bezpecnostni_dosah.duvod, (._pole | index("bezpecnostni_dosah") != null)]' "$proj/docs/.stavba-05.json")" = '[true,"řez mění přihlášení",true]' ] && ok || ko "dosah-ze-stavba: $o"
jq -n '{status:"completed", workflowName:"blok-prd", result:{ok:true, rez:"05", bezpecnostni_dosah:{ano:true, duvod:"vstup od návštěvníka"}, stavba:{rez:"05", prd_path:"/p/z.md"}}}' > "$wfd/wf_dosah-9.json"
o=$(ab stavba "$proj" 5 --prd-run wf_dosah-9); [ "$(j '.bezpecnostni_dosah.duvod' "$proj/docs/.stavba-05.json")" = '"vstup od návštěvníka"' ] && ok || ko "dosah-shora: $o"
jq -n '{status:"completed", workflowName:"blok-prd", result:{ok:true, rez:"05", prd_path:"/p/x.md", bezpecnostni_dosah:{ano:false, duvod:""}}}' > "$wfd/wf_dosah-10.json"
o=$(ab stavba "$proj" 5 --prd-run wf_dosah-10); [ "$(j '.bezpecnostni_dosah' "$proj/docs/.stavba-05.json")" = '{"ano":false,"duvod":""}' ] && ok || ko "dosah-stary-tvar: $o"
jq -n '{vize:"/p/v.md"}' > "$proj/docs/.run-args.json"

# E1: puvodni zúžené na pole, která blok PRD z předchozího návratu čte (pu = návrat přeložený podobjektem stavba). Pole, která
# blok nečte (spory, přehledy, návrh rozdělení, kontrola, fáze, profil …), do souboru nejdou; pole pro stavbu zůstávají ve
# stavba a nahoře se neopakují; nová pole návratu (migrace, bezpecnostni_dosah, soubory_rezu) projdou. Texty, které blok čte
# (cil, souhrn, popisy lešení a zápisu, odchylky, doklad), zůstávají a useknuté slovo před „…“ se odřízne na poslední celé
cat > "$tmp/navrat.json" <<'EOF'
{"ok": true, "rez": "05", "faze": "architekt", "rezim": "novy", "profil": "plny",
 "prd_path": "/p/docs/prd/rez-05.md", "e2e_path": "/p/docs/e2e/rez-05.md",
 "cil": "Správce vidí stav připojení WhatsApp v nastavení a umí ho obnov…", "kriteria": 14,
 "souhrn": "Řez přidává kartu stavu do nastavení a endpoint, který stav čte z provi…",
 "lesen": true, "lesen_popis": "dočasný přepínač za proměnnou prostř…", "zapis_do_ziveho": true, "zapis_popis": "zkušební zpráva na číslo maji…",
 "runtime_dopad": true, "nove_ui_plochy": ["Karta stavu v nastavení"], "pokryte_body_vize": ["C1", "F1.1", "F1.2"],
 "odchylky_od_planu": "endpoint stavu už existuje, řez ho jen rozši…", "spory": ["vize neříká, kdo smí obnovit připoj…"],
 "oblasti": ["web"], "doklad_pred": true, "doklad_popis": "Zachytí se počty řádků v tabulce whatsapp_spoj…",
 "kontrakt_rez": null, "odhad_radku": 2600, "kontrakt_potreba": true, "casti_pocet": 2, "casti_prehled": "K1 900 ř. · K2 1 100 ř. ← K1",
 "casti_nad_stropem": [], "rozdelit_navrh": "rozděl na řez stavu a řez obno…",
 "cekani": [{"kriterium": "AK9 stav po výpadku provi…", "potreba": "rozhodnutí majitele, jestli čekat na noční synchroniz…", "odhad_h": 12}],
 "prostredi": [], "nove_pojmy": ["stav připojení"], "kroky_po_nasazeni": {"pocet": 2, "doba_min": 10},
 "kontrola": {"verdikt": "ok", "bez_kontroly": []}, "odmitnute_nalezy": 0, "odmitnute_ids": [], "predavky": 1,
 "migrace": true, "bezpecnostni_dosah": {"ano": true, "duvod": "řez mění oprávnění správce"},
 "stavba": {"rez": "05", "profil": "plny", "prd_path": "/p/docs/prd/rez-05.md", "e2e_path": "/p/docs/e2e/rez-05.md", "kriteria": 14,
  "runtime_dopad": true, "doklad_pred": true,
  "casti": [{"id": "K1", "nazev": "Endpoint stavu", "soubory": ["apps/api/src/whatsapp/stav.ts"], "kriteria": ["AK1"], "odhad_radku": 900, "zavisi_na": [], "prd_path": "/p/docs/prd/rez-05-cast-K1.md"},
            {"id": "K2", "nazev": "Karta v nastavení", "soubory": ["apps/web/src/app/[slug]/nastaveni.tsx"], "kriteria": ["AK2"], "odhad_radku": 1100, "zavisi_na": ["K1"], "prd_path": "/p/docs/prd/rez-05-cast-K2.md"}],
  "kontrakt_potreba": true, "kontrakt_odhad_radku": 300, "e2e_sekce": [{"nazev": "A", "kriterii": 14, "doba_min": 20}],
  "hypotezy": {"report": "/p/docs/reviews/rez-05-prd-check.md", "ids": ["N1"], "overit_prvni": [{"id": "N2", "kriterium": "AK3", "hypoteza": "stav se čte z mezipaměti a po výpadku zůstane zastara…"}]},
  "oblasti": ["web", "api"], "casti_nad_stropem": [], "nove_pojmy": ["stav připojení"],
  "bezpecnostni_dosah": {"ano": true, "duvod": "řez mění oprávnění správce"},
  "soubory_rezu": ["apps/api/src/whatsapp/stav.ts", "apps/web/src/app/[slug]/nastaveni.tsx"]}}
EOF
jq -n --slurpfile r "$tmp/navrat.json" '{status:"completed", workflowName:"blok-prd", args:{rez:"05"}, result:$r[0]}' > "$wfd/wf_plny-11.json"
rm -f "$proj/docs/.prd-05.json"
o=$(ab prd "$proj" 5 --puvodni-run wf_plny-11 --doplnit "{\"od_faze\":\"autori\",\"plan_row\":$ROW}"); rc=$?
pf="$proj/docs/.prd-05.json"
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'jen pole, která blok čte' && ok || ko "puvodni-zuzene: rc=$rc $o"
# nahoře: jen pole, která stavba nenese; řídicí pole a přehledy pryč
[ "$(j '.puvodni | del(.stavba) | keys' "$pf")" = '["cekani","cil","doklad_popis","kroky_po_nasazeni","lesen","lesen_popis","migrace","nove_ui_plochy","odchylky_od_planu","odhad_radku","pokryte_body_vize","rez","souhrn","zapis_do_ziveho","zapis_popis"]' ] && ok || ko "puvodni-nahore: $(j '.puvodni | del(.stavba) | keys' "$pf")"
[ "$(j '.puvodni.stavba | keys' "$pf")" = '["bezpecnostni_dosah","casti","doklad_pred","e2e_path","e2e_sekce","hypotezy","kontrakt_odhad_radku","kontrakt_potreba","kriteria","oblasti","prd_path","runtime_dopad","soubory_rezu"]' ] && ok || ko "puvodni-stavba: $(j '.puvodni.stavba | keys' "$pf")"
for t in ok spory casti_prehled casti_pocet rozdelit_navrh faze rezim kontrola nove_pojmy profil prostredi predavky; do
  [ "$(j "[.puvodni, .puvodni.stavba] | map(has(\"$t\")) | any" "$pf")" = 'false' ] && ok || ko "puvodni-bez-$t"
done
# pohled bloku (pu = {...puvodni, ...puvodni.stavba}) nese u ponechaných polí totéž co nad celým návratem; pole stavby mají přednost
node -e '
const fs = require("fs"); const d = JSON.parse(fs.readFileSync(process.argv[1], "utf8")); const r = JSON.parse(fs.readFileSync(process.argv[2], "utf8"))
const pu = { ...d.puvodni, ...d.puvodni.stavba }, cele = { ...r, ...r.stavba }
const stejne = ["prd_path", "e2e_path", "kriteria", "casti", "e2e_sekce", "kontrakt_potreba", "kontrakt_odhad_radku", "doklad_pred", "odhad_radku", "kroky_po_nasazeni", "lesen", "zapis_do_ziveho", "runtime_dopad", "nove_ui_plochy", "pokryte_body_vize", "oblasti", "migrace", "bezpecnostni_dosah", "soubory_rezu"]
const vady = stejne.filter(k => JSON.stringify(pu[k]) !== JSON.stringify(cele[k]))
console.log(vady.length ? "jine: " + vady.join(",") : (pu.oblasti.length === 2 && JSON.stringify(d.puvodni).length === d._delky.puvodni ? "ok" : "delka nebo prednost stavby"))
' "$pf" "$tmp/navrat.json" | grep -qx ok && ok || ko "puvodni-pohled-bloku"
# text, který blok usekl uprostřed slova, končí posledním celým slovem (agent useknuté slovo dopisoval); platí i pro texty, které
# pokračování od autorů vrací orchestrátorovi (podle zapis_popis rozhoduje o zastavení)
[ "$(j '[.puvodni.cil, .puvodni.souhrn, .puvodni.lesen_popis, .puvodni.zapis_popis, .puvodni.odchylky_od_planu]' "$pf")" = '["Správce vidí stav připojení WhatsApp v nastavení a umí ho …","Řez přidává kartu stavu do nastavení a endpoint, který stav čte z …","dočasný přepínač za proměnnou …","zkušební zpráva na číslo …","endpoint stavu už existuje, řez ho jen …"]' ] && ok || ko "puvodni-texty-pro-orchestratora: $(j '[.puvodni.cil, .puvodni.souhrn, .puvodni.lesen_popis, .puvodni.zapis_popis, .puvodni.odchylky_od_planu]' "$pf")"
[ "$(j '[.puvodni.doklad_popis, .puvodni.cekani[0].kriterium, .puvodni.cekani[0].potreba, .puvodni.cekani[0].odhad_h, .puvodni.stavba.hypotezy.overit_prvni[0].hypoteza]' "$pf")" = '["Zachytí se počty řádků v tabulce …","AK9 stav po výpadku …","rozhodnutí majitele, jestli čekat na noční …",12,"stav se čte z mezipaměti a po výpadku zůstane …"]' ] && ok || ko "puvodni-cele-slovo: $(j '[.puvodni.doklad_popis, .puvodni.cekani, .puvodni.stavba.hypotezy.overit_prvni]' "$pf")"
[ "$(j '[.puvodni.nove_ui_plochy, .puvodni.stavba.casti[1].soubory, .puvodni.stavba.hypotezy.ids]' "$pf")" = '[["Karta stavu v nastavení"],["apps/web/src/app/[slug]/nastaveni.tsx"],["N1"]]' ] && ok || ko "puvodni-texty-beze-zmeny"
# starší tvar návratu (bez podobjektu stavba): pole zůstávají nahoře
jq -n '{status:"completed", workflowName:"blok-prd", result:{ok:true, rez:"05", souhrn:"s", prd_path:"/p/x.md", casti:[{id:"K1"},{id:"K2"}], hypotezy_pro_stavbu:{ids:["N3"]}, kriteria:7}}' > "$wfd/wf_stary-12.json"
o=$(ab prd "$proj" 5 --puvodni-run wf_stary-12 --doplnit "{\"od_faze\":\"autori\",\"plan_row\":$ROW}"); rc=$?
[ $rc -eq 0 ] && [ "$(j '.puvodni' "$pf")" = '{"rez":"05","prd_path":"/p/x.md","kriteria":7,"souhrn":"s","casti":[{"id":"K1"},{"id":"K2"}],"hypotezy_pro_stavbu":{"ids":["N3"]}}' ] && ok || ko "puvodni-stary-tvar: rc=$rc $(j '.puvodni' "$pf")"

# E1: varování na zpětné lomítko v textech --doplnit (soubor se zapíše, kód 0, řádek pozor: jmenuje pole)
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"hypotezy":{"text":["v pořádku","regex \\d+ v cestě C:\\tmp"]},"prd_stale":[{"rez":"04","duvod":"cesta apps\\web"}]}'); rc=$?
[ $rc -eq 0 ] && printf '%s\n' "$o" | sed -n 1p | grep -q '^docs/.stavba-05.json: ' && printf '%s\n' "$o" | grep -q '^pozor: --doplnit nese zpětné lomítko v poli hypotezy.text\[1\], prd_stale\[0\].duvod: ' && printf '%s' "$o" | grep -q 'opis nesedí' && ok || ko "lomitko-pozor: rc=$rc $o"
[ "$(j '.hypotezy.text[1]' "$proj/docs/.stavba-05.json")" = '"regex \\d+ v cestě C:\\tmp"' ] && ok || ko "lomitko-soubor-zapsany: $(j '.hypotezy.text' "$proj/docs/.stavba-05.json")"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"hypotezy":{"text":["cesta apps/web a nový\nřádek, \"uvozovky\""]}}'); rc=$?
[ $rc -eq 0 ] && ! printf '%s' "$o" | grep -q 'pozor:' && ok || ko "lomitko-bez-pozor: rc=$rc $o"

# E1: podpříkaz prepocet přepočítá _pole a _delky po ruční úpravě souboru; prázdná pole vypustí; obnova a pole v jiném tvaru
# končí kódem 2 a soubor zůstane, jak byl
sf="$proj/docs/.stavba-05.json"
jq '.hypotezy.text = ["ručně přepsaná hypotéza s „uvozovkami“ a 😀"] | .max_pokusu = 2 | .prd_stale = [] | .nove = {"a": [1.0, "č"]}' "$sf" > "$tmp/s.json" && mv "$tmp/s.json" "$sf"
shoda() { node -e 'const d=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));const c=Object.keys(d).filter(k=>!["_pole","_delky"].includes(k)).sort();console.log(JSON.stringify(c)===JSON.stringify(d._pole)&&c.every(k=>JSON.stringify(d[k]).length===d._delky[k])&&c.length===Object.keys(d._delky).length)' "$1"; }
[ "$(shoda "$sf")" = 'false' ] && ok || ko "prepocet-pred: po ruční úpravě má soubor nesedět"
o=$(ab prepocet "$sf"); rc=$?
[ $rc -eq 0 ] && [ "$(shoda "$sf")" = 'true' ] && [ "$(j '[.max_pokusu, has("prd_stale"), .nove.a[1], (._pole | index("nove") != null), (._pole | index("prd_stale"))]' "$sf")" = '[2,false,"č",true,null]' ] && ok || ko "prepocet: rc=$rc $o $(shoda "$sf")"
printf '%s' "$o" | grep -q "^$sf: [0-9]* B; pole: .*max_pokusu.*; _pole a _delky přepočteny (prázdná pole vypuštěna: prd_stale)\$" && ok || ko "prepocet-vystup: $o"
o=$(ab prepocet "$sf"); rc=$?; [ $rc -eq 0 ] && [ "$(shoda "$sf")" = 'true' ] && ! printf '%s' "$o" | grep -q 'vypuštěna' && ok || ko "prepocet-podruhe: rc=$rc $o"
jq '.hypotezy.text = ["cesta C:\\tmp"]' "$sf" > "$tmp/s.json" && mv "$tmp/s.json" "$sf"
o=$(ab prepocet "$sf"); rc=$?; [ $rc -eq 0 ] && [ "$(shoda "$sf")" = 'true' ] && printf '%s\n' "$o" | grep -q "^pozor: $sf nese zpětné lomítko v poli hypotezy.text\[0\]: " && ok || ko "prepocet-lomitko: rc=$rc $o"
jq '.obnova = {"od_faze": "deploy", "pokus": 1}' "$sf" > "$tmp/s.json" && mv "$tmp/s.json" "$sf"; pred=$(cat "$sf")
o=$(ab prepocet "$sf"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'obnova patří do volání bloku' && [ "$(cat "$sf")" = "$pred" ] && ok || ko "prepocet-obnova: rc=$rc $o"
jq --arg a "$dlouhy" 'del(.obnova) | .hypotezy.nasazeni = $a' "$sf" > "$tmp/s.json" && mv "$tmp/s.json" "$sf"; pred=$(cat "$sf")
o=$(ab prepocet "$sf"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'hypotezy.nasazeni má 1600 znaků, strop je 1500' && [ "$(cat "$sf")" = "$pred" ] && ok || ko "prepocet-nasazeni-dlouhe: rc=$rc $o"
kf="$proj/docs/.kolecko.json"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"vse","faze":["dluh","bezpecnost"]}'); jq '.faze = ["dluh", "zaver"]' "$kf" > "$tmp/k.json" && mv "$tmp/k.json" "$kf"; pred=$(cat "$kf")
o=$(ab prepocet "$kf"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'faze nese neznámou hodnotu "zaver"' && [ "$(cat "$kf")" = "$pred" ] && ok || ko "prepocet-kolecko-faze: rc=$rc $o"
jq '.faze = ["bezpecnost"]' "$kf" > "$tmp/k.json" && mv "$tmp/k.json" "$kf"
o=$(ab prepocet "$kf"); rc=$?; [ $rc -eq 0 ] && [ "$(shoda "$kf")" = 'true' ] && [ "$(j '[.faze, .rez]' "$kf")" = '[["bezpecnost"],"kolecko"]' ] && ok || ko "prepocet-kolecko: rc=$rc $o"
echo '{neni' > "$tmp/vadny.json"
o=$(ab prepocet "$tmp/vadny.json"); [ $? -eq 2 ] && [ "$(cat "$tmp/vadny.json")" = '{neni' ] && ok || ko "prepocet-nevalidni: $o"
echo '[1]' > "$tmp/vadny.json"; o=$(ab prepocet "$tmp/vadny.json"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'nenese JSON objekt' && ok || ko "prepocet-neni-objekt: $o"
o=$(ab prepocet "$tmp/neni.json"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'neexistuje' && ok || ko "prepocet-chybi: $o"
o=$(ab prepocet); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'použití: args-bloku.py prepocet <soubor' && ok || ko "prepocet-bez-souboru: $o"
o=$(ab --help); printf '%s' "$o" | grep -q 'args-bloku.py prepocet <soubor>' && ok || ko "help-prepocet"

# B2: údržbový běh. Marker s cesta "udrzba" (kontrakt: vize docs/udrzba.md) dá souboru kolečka faze dluh a bezpecnost,
# dluh "vse" bez od_commitu, rezim "udrzba" a z řádku Velikost běhu dokumentu údržby varky_citelnosti a varky_dluhu (bez řádku
# je nezapíše); --doplnit je smí přepsat; rezim jiný než "udrzba" a várky mimo rozsah kód 2
jq -n '{session_id:"sess-udrzba", vize:"docs/udrzba.md", slug:"udrzba-2026-12-18", branch:"udrzba/2026-12-18", start_commit:"3d9bfd2aa0c1", cesta:"udrzba"}' > "$proj/docs/.orchestrator-run"
udrzba() { printf '%s\n' '# Údržba' '' '## Cíle' '' '- **C1 Dluh klesá.** Text.' '' '## Provozní poznámky' '' '- **Merge do main po běhu:** ano' "$@" > "$proj/docs/udrzba.md"; }
udrzba '- **Velikost běhu:** čitelnost 2 várky, opravy 1 várka'
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); rc=$?
k=$(j '[.faze, .dluh, has("od_commitu"), .rezim, .varky_citelnosti, .varky_dluhu, ([("faze","dluh","rezim","varky_citelnosti","varky_dluhu") as $p | ._pole | index($p) != null] | all), ._delky.varky_dluhu]' "$kf")
[ $rc -eq 0 ] && [ "$k" = '[["dluh","bezpecnost"],"vse",false,"udrzba",2,1,true,1]' ] && ok || ko "udrzba-kolecko: rc=$rc $o $k"
printf '%s' "$o" | grep -q '(údržbový běh: faze dluh, bezpecnost; dluh vse; várky čitelnosti 2, várky oprav 1)' && ! printf '%s' "$o" | grep -q '^pozor:' && ok || ko "udrzba-vystup: $o"
[ "$(shoda "$kf")" = 'true' ] && ok || ko "udrzba-pole-a-delky"
udrzba
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.faze, .dluh, .rezim, has("varky_citelnosti"), has("varky_dluhu")]' "$kf")" = '[["dluh","bezpecnost"],"vse","udrzba",false,false]' ] && printf '%s' "$o" | grep -q 'várky čitelnosti výchozí, várky oprav výchozí' && ok || ko "udrzba-bez-velikosti: rc=$rc $o"
udrzba '**Velikost běhu:** čitelnost 0 várek, opravy 3 várky'
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.varky_citelnosti, .varky_dluhu, (._pole | index("varky_citelnosti") != null)]' "$kf")" = '[0,3,true]' ] && ok || ko "udrzba-nula-se-zapise: rc=$rc $o $(j '.' "$kf")"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","varky_dluhu":2,"faze":["dluh"],"hypotezy":{"nasazeni":"jen web"}}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.faze, .varky_citelnosti, .varky_dluhu, .rezim, .hypotezy.nasazeni]' "$kf")" = '[["dluh"],0,2,"udrzba","jen web"]' ] && printf '%s' "$o" | grep -q 'faze dluh; dluh vse; várky čitelnosti 0, várky oprav 2' && ok || ko "udrzba-doplnit-prepise: rc=$rc $o"
pred=$(cat "$kf")
udrzba '- **Velikost běhu:** čitelnost 9 várek, opravy 1 várka'
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'args-bloku: kolecko: docs/udrzba.md:10: řádek Velikost běhu: čitelnost 9 várek je mimo rozsah 0 až 5; oprav řádek (kontrola: vize-check.py --udrzba docs/udrzba.md)' && [ "$(cat "$kf")" = "$pred" ] && ok || ko "udrzba-velikost-mimo-rozsah: rc=$rc $o"
udrzba '- **Velikost běhu:** malá'
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'docs/udrzba.md:10: řádek Velikost běhu mimo tvar' && ok || ko "udrzba-velikost-tvar: $o"
rm -f "$proj/docs/udrzba.md"
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'dokument údržbového běhu docs/udrzba.md nejde přečíst' && ok || ko "udrzba-bez-dokumentu: $o"
# marker bez pole vize: dokument je docs/udrzba.md
udrzba '- **Velikost běhu:** čitelnost 1 várka, opravy 1 várka'
jq 'del(.vize)' "$proj/docs/.orchestrator-run" > "$tmp/m.json" && mv "$tmp/m.json" "$proj/docs/.orchestrator-run"
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); [ $? -eq 0 ] && [ "$(j '[.varky_citelnosti, .varky_dluhu]' "$kf")" = '[1,1]' ] && ok || ko "udrzba-marker-bez-vize: $o"
# rezim a stropy várek: jiný rezim a várky mimo rozsah nebo v jiném typu kód 2, soubor se nepřepíše
pred=$(cat "$kf")
o=$(ab kolecko "$proj" --doplnit '{"base":"main","rezim":"rychly"}'); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'args-bloku: kolecko: rezim musí být "udrzba" (údržbový běh), jiný režim kolečko nemá; ne "rychly"' && [ "$(cat "$kf")" = "$pred" ] && ok || ko "rezim-neznamy: rc=$rc $o"
for v in '{"varky_citelnosti":6}' '{"varky_dluhu":4}' '{"varky_dluhu":-1}' '{"varky_dluhu":"2"}' '{"varky_citelnosti":true}' '{"varky_citelnosti":1.5}'; do
  o=$(ab kolecko "$proj" --doplnit "$v"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'musí být celé číslo 0 až [35] (0 = ten druh várek se nepouští)' && ok || ko "varky-mimo-rozsah-$v: $o"
done
jq '.rezim = "jiny"' "$kf" > "$tmp/k.json" && mv "$tmp/k.json" "$kf"
o=$(ab prepocet "$kf"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'rezim musí být "udrzba"' && ok || ko "prepocet-rezim: $o"
# mimo údržbový běh skript rezim ani várky nezapisuje; rezim "udrzba" jde dát ručně přes --doplnit
jq -n '{session_id:"sess-bez-behu", vize:"docs/vize/v.md", slug:"v", start_commit:"3d9bfd2aa0c1", cesta:"plna"}' > "$proj/docs/.orchestrator-run"
o=$(ab kolecko "$proj" --doplnit '{"base":"main"}'); [ "$(j '[.dluh, has("rezim"), has("faze"), has("varky_dluhu")]' "$kf")" = '["beh",false,false,false]' ] && ok || ko "plna-bez-rezimu: $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","rezim":"udrzba","dluh":"vse","faze":["dluh","bezpecnost"],"varky_dluhu":1}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.rezim, .dluh, .varky_dluhu]' "$kf")" = '["udrzba","vse",1]' ] && ok || ko "rezim-rucne: rc=$rc $o"
rm -f "$proj/docs/.orchestrator-run" "$proj/docs/udrzba.md"

# ---------- řízení na dálku: stálé pole slot ----------
# Projekt se zkušebním slotem nese v docs/.run-args.json stálé pole slot {tabulka, stav, doklad, jmeno}: jde do souboru všech
# tří bloků (i do _pole a _delky), hodnotu z výsledku PRD stavba nebere (mohla zastarat), --doplnit má přednost a nahrazuje
# celý objekt. Jiný tvar (není objekt, chybí nebo je prázdná tabulka či stav, doklad nebo jmeno není řetězec, neznámý klíč)
# končí kódem 2 a soubor bloku se nepřepíše; platí pro docs/.run-args.json, --doplnit i prepocet
SLOT='{"tabulka":"packages/shared/src/sloty.json","stav":"node scripts/slot/slot.mjs stav","doklad":".cache/nasazeni/slot-<slot>-*.json","jmeno":"zk1"}'
ra_slot() { jq -n --argjson s "$1" '{vize:"/p/docs/vize/v.md", slot:$s}' > "$proj/docs/.run-args.json"; }
ra_slot "$SLOT"
jq -n '{status:"completed", workflowName:"blok-prd", result:{ok:true, rez:"05", stavba:{rez:"05", prd_path:"/p/z.md", slot:{tabulka:"stara/tabulka.json", stav:"stary prikaz"}}}}' > "$wfd/wf_slot-13.json"
o=$(ab stavba "$proj" 5 --prd-run wf_slot-13); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.slot, (._pole | index("slot") != null)]' "$sf")" = "[$SLOT,true]" ] && [ "$(shoda "$sf")" = 'true' ] && ok || ko "slot-stavba: rc=$rc $o $(j '.slot' "$sf")"
o=$(ab prd "$proj" 5 --doplnit "{\"plan_row\":$ROW}"); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.slot.tabulka, .slot.jmeno, (._pole | index("slot") != null)]' "$proj/docs/.prd-05.json")" = '["packages/shared/src/sloty.json","zk1",true]' ] && ok || ko "slot-prd: rc=$rc $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"vse"}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '.slot' "$kf")" = "$SLOT" ] && [ "$(shoda "$kf")" = 'true' ] && ok || ko "slot-kolecko: rc=$rc $o"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"slot":{"tabulka":"t.json","stav":"s"}}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '.slot' "$sf")" = '{"tabulka":"t.json","stav":"s"}' ] && ok || ko "slot-doplnit-prednost: rc=$rc $o $(j '.slot' "$sf")"
# jen povinné klíče a prázdný volitelný řetězec projdou; null je projekt bez slotu (pole se nepíše)
ra_slot '{"tabulka":"sloty.json","stav":"node slot.mjs stav","jmeno":""}'
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?
[ $rc -eq 0 ] && [ "$(j '.slot' "$sf")" = '{"tabulka":"sloty.json","stav":"node slot.mjs stav","jmeno":""}' ] && ok || ko "slot-jen-povinne: rc=$rc $o"
ra_slot 'null'
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?
[ $rc -eq 0 ] && [ "$(j '[has("slot"), (._pole | index("slot"))]' "$sf")" = '[false,null]' ] && ok || ko "slot-null-bez-slotu: rc=$rc $o"
pred=$(cat "$sf")
# vada_slotu <hodnota slot v .run-args.json> <očekávaný úryvek hlášky>
vada_slotu() {
  ra_slot "$1"; local o rc; o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?
  [ $rc -eq 2 ] && printf '%s' "$o" | grep -qF -- "args-bloku: docs/.run-args.json: $2" && [ "$(cat "$sf")" = "$pred" ] && ok || ko "slot-vada $1: rc=$rc $o"
}
vada_slotu '"zk1"' 'slot musí být objekt {tabulka, stav, doklad, jmeno, rezervuj, pust} (tabulka slotů projektu a příkaz stavu slotu), ne "zk1"; projekt bez slotu pole nemá'
vada_slotu '["zk1"]' 'slot musí být objekt {tabulka, stav, doklad, jmeno, rezervuj, pust}'
vada_slotu 'true' 'slot musí být objekt {tabulka, stav, doklad, jmeno, rezervuj, pust}'
vada_slotu '{}' 'slot.tabulka musí být neprázdný řetězec'
vada_slotu '{"stav":"s"}' 'slot.tabulka musí být neprázdný řetězec'
vada_slotu '{"tabulka":"t.json"}' 'slot.stav musí být neprázdný řetězec'
vada_slotu '{"tabulka":"t.json","stav":"  "}' 'slot.stav musí být neprázdný řetězec'
vada_slotu '{"tabulka":["t.json"],"stav":"s"}' 'slot.tabulka musí být neprázdný řetězec'
vada_slotu '{"tabulka":"t.json","stav":"s","doklad":null}' 'slot.doklad musí být řetězec'
vada_slotu '{"tabulka":"t.json","stav":"s","jmeno":1}' 'slot.jmeno musí být řetězec'
vada_slotu '{"tabulka":"t.json","stav":"s","adresy":{"web":"x"},"vetev":"v"}' 'slot nese neznámé klíče adresy, vetev; povolené: tabulka, stav, doklad, jmeno, rezervuj, pust'
# rezervace slotu: dvojice příkazů bez jména slotu a větve
vada_slotu '{"tabulka":"t.json","stav":"s","rezervuj":"node slot.mjs rezervuj"}' 'slot.rezervuj nejde bez druhého z dvojice rezervuj a pust'
vada_slotu '{"tabulka":"t.json","stav":"s","rezervuj":"node slot.mjs rezervuj <slot> --vetev <větev>","pust":"node slot.mjs pust"}' 'slot.rezervuj je příkaz bez jména slotu a větve'
vada_slotu '{"tabulka":"t.json","stav":"s","rezervuj":"r","pust":["p"]}' 'slot.pust musí být řetězec'
ra_slot '{"tabulka":"sloty.json","stav":"node slot.mjs stav","rezervuj":"node slot.mjs rezervuj","pust":"node slot.mjs pust"}'
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.slot.rezervuj, .slot.pust]' "$sf")" = '["node slot.mjs rezervuj","node slot.mjs pust"]' ] && ok || ko "slot-rezervace: rc=$rc $o"
pred=$(cat "$sf")
# vadný slot zastaví i blok PRD a kolečko; v --doplnit a při prepocet hláška jmenuje svůj zdroj
ra_slot '"zk1"'
o=$(ab prd "$proj" 5 --doplnit "{\"plan_row\":$ROW}"); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'docs/.run-args.json: slot musí být objekt' && ok || ko "slot-vada-prd: $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"vse"}'); [ $? -eq 2 ] && printf '%s' "$o" | grep -q 'docs/.run-args.json: slot musí být objekt' && ok || ko "slot-vada-kolecko: $o"
ra_slot "$SLOT"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2 --doplnit '{"slot":{"jmeno":"zk2"}}'); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF -- 'args-bloku: --doplnit: slot.tabulka musí být neprázdný řetězec' && [ "$(cat "$sf")" = "$pred" ] && ok || ko "slot-vada-doplnit: rc=$rc $o"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); jq '.slot.stav = ""' "$sf" > "$tmp/s.json" && mv "$tmp/s.json" "$sf"; pred=$(cat "$sf")
o=$(ab prepocet "$sf"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -qF -- "args-bloku: $sf: slot.stav musí být neprázdný řetězec" && [ "$(cat "$sf")" = "$pred" ] && ok || ko "slot-vada-prepocet: rc=$rc $o"
jq '.slot.stav = "node slot.mjs stav" | .slot.jmeno = "zk2"' "$sf" > "$tmp/s.json" && mv "$tmp/s.json" "$sf"
o=$(ab prepocet "$sf"); rc=$?; [ $rc -eq 0 ] && [ "$(shoda "$sf")" = 'true' ] && [ "$(j '.slot.jmeno' "$sf")" = '"zk2"' ] && ok || ko "slot-prepocet: rc=$rc $o"
o=$(ab --help); printf '%s' "$o" | grep -q 'Stálé pole `slot`' && ok || ko "help-slot"
jq -n '{vize:"/p/v.md"}' > "$proj/docs/.run-args.json"

# ---------- 1.15.0: složka výhledu a pole kontrola ----------
# Projekt se slotem píše dokumenty řezu do docs/.vyhled/; stavba je před složením args přesune na místo, spory připíše a cesty
# srovná v souborech i v args. Cizí řez (06, 05b) a jeho dokumenty zůstávají. Druhé volání nic nepřesouvá a cesty dá stejné.
V="$proj/docs/.vyhled"; mkdir -p "$V/prd" "$V/e2e"
jq -n --arg p "$proj" '{status:"completed", workflowName:"blok-prd", result:{ok:true, rez:"05", stavba:{rez:"05", prd_path:($p+"/docs/.vyhled/prd/rez-05-sucho.md"), e2e_path:($p+"/docs/.vyhled/e2e/rez-05.md"), casti:[{id:"K1", prd_path:($p+"/docs/.vyhled/prd/rez-05-cast-K1.md")}]}}}' > "$wfd/wf_vyhled-9.json"
nasyp() {
  rm -rf "$proj/docs/prd" "$proj/docs/e2e" "$proj/docs/vize-spory.md"; mkdir -p "$V/prd" "$V/e2e"
  echo 'viz docs/.vyhled/prd/rez-05-cast-K1.md a docs/e2e/rez-05-doklad-pred.md' > "$V/prd/rez-05-sucho.md"
  echo 'část' > "$V/prd/rez-05-cast-K1.md"; echo 'scénáře' > "$V/e2e/rez-05.md"
  echo 'jiný řez' > "$V/prd/rez-06-jiny.md"; echo 'varianta b' > "$V/prd/rez-05b-jiny.md"
  printf '# Spory\n\n## starý\n' > "$proj/docs/vize-spory.md"; printf '\n## 2026-12-21 | řez 05 | prd\nviz docs/.vyhled/prd/rez-05-sucho.md\n' > "$V/vize-spory.md"
}
nasyp
o=$(ab stavba "$proj" 5 --prd-run wf_vyhled-9); rc=$?; sf="$proj/docs/.stavba-05.json"
[ $rc -eq 0 ] && [ "$(j '[.prd_path, .e2e_path, .casti[0].prd_path]' "$sf")" = "[\"$proj/docs/prd/rez-05-sucho.md\",\"$proj/docs/e2e/rez-05.md\",\"$proj/docs/prd/rez-05-cast-K1.md\"]" ] && ok || ko "vyhled-cesty: rc=$rc $o"
[ "$(cat "$proj/docs/prd/rez-05-sucho.md")" = 'viz docs/prd/rez-05-cast-K1.md a docs/e2e/rez-05-doklad-pred.md' ] && [ -f "$proj/docs/prd/rez-05-cast-K1.md" ] && [ -f "$proj/docs/e2e/rez-05.md" ] && ok || ko "vyhled-presun"
[ -f "$V/prd/rez-06-jiny.md" ] && [ -f "$V/prd/rez-05b-jiny.md" ] && [ ! -e "$V/prd/rez-05-sucho.md" ] && [ ! -e "$V/vize-spory.md" ] && ok || ko "vyhled-cizi-rez: $(ls "$V/prd")"
grep -q '^## starý' "$proj/docs/vize-spory.md" && grep -q '^viz docs/prd/rez-05-sucho.md$' "$proj/docs/vize-spory.md" && ok || ko "vyhled-spory: $(cat "$proj/docs/vize-spory.md")"
printf '%s' "$o" | grep -q 'z docs/.vyhled/ přesunuto: docs/prd/rez-05-cast-K1.md, docs/prd/rez-05-sucho.md, docs/e2e/rez-05.md, nové spory' && ok || ko "vyhled-hlaska: $o"
pred=$(cat "$sf"); spory=$(cat "$proj/docs/vize-spory.md")
o=$(ab stavba "$proj" 5 --prd-run wf_vyhled-9); rc=$?
[ $rc -eq 0 ] && [ "$(cat "$sf")" = "$pred" ] && [ "$(cat "$proj/docs/vize-spory.md")" = "$spory" ] && ok || ko "vyhled-podruhe: rc=$rc $o"
# nový blok PRD téhož řezu po začátku stavby: platí verze z --prd-run, starší PRD, část navíc i scénáře jdou do archivu, doklady zůstávají
A="$proj/docs/reviews/_archiv/rez-05-verze-1"; echo 'část navíc' > "$proj/docs/prd/rez-05-cast-K2.md"; echo 'starý slug' > "$proj/docs/prd/rez-05-stary.md"
echo 'doklad' > "$proj/docs/e2e/rez-05-doklad-pred.md"; echo 'cizí' > "$proj/docs/prd/rez-05b-jiny.md"
echo 'nová verze' > "$V/prd/rez-05-sucho.md"; echo 'nové scénáře' > "$V/e2e/rez-05.md"; echo 'opuštěný návrh' > "$V/prd/rez-05-opusteny.md"
o=$(ab stavba "$proj" 5 --prd-run wf_vyhled-9); rc=$?
[ $rc -eq 0 ] && [ "$(cat "$proj/docs/prd/rez-05-sucho.md")" = 'nová verze' ] && [ "$(cat "$proj/docs/e2e/rez-05.md")" = 'nové scénáře' ] && [ "$(cd "$proj/docs/prd" && ls | tr '\n' ' ')" = 'rez-05-cast-K1.md rez-05-sucho.md rez-05b-jiny.md ' ] && ok || ko "vyhled-nova-verze: rc=$rc $o $(ls "$proj/docs/prd")"
[ "$(cat "$A/prd/rez-05-sucho.md")" = 'viz docs/prd/rez-05-cast-K1.md a docs/e2e/rez-05-doklad-pred.md' ] && [ -f "$A/prd/rez-05-cast-K2.md" ] && [ -f "$A/prd/rez-05-stary.md" ] && [ "$(cat "$A/e2e/rez-05.md")" = 'scénáře' ] && [ -f "$A/vyhled/prd/rez-05-opusteny.md" ] && [ ! -e "$V/prd/rez-05-opusteny.md" ] && ok || ko "vyhled-archiv-verze: $(find "$A" -type f)"
[ "$(cat "$proj/docs/e2e/rez-05-doklad-pred.md")" = 'doklad' ] && printf '%s' "$o" | grep -q 'starší verze (.*) do docs/reviews/_archiv/rez-05-verze-1/' && ok || ko "vyhled-archiv-doklad: $o"
o=$(ab stavba "$proj" 5 --prd-run wf_vyhled-9); [ $? -eq 0 ] && [ ! -e "$proj/docs/reviews/_archiv/rez-05-verze-2" ] && [ "$(cat "$proj/docs/prd/rez-05-sucho.md")" = 'nová verze' ] && ok || ko "vyhled-nova-verze-podruhe: $o"
# platné PRD už leží v docs/ a ve složce je jen návrh jiného bloku: jeho scénáře platné nepřepíšou, jdou s ním do archivu
echo 'cizí návrh' > "$V/prd/rez-05-cizi.md"; echo 'cizí scénáře' > "$V/e2e/rez-05.md"
o=$(ab stavba "$proj" 5 --prd-run wf_vyhled-9); rc=$?; A2="$proj/docs/reviews/_archiv/rez-05-verze-2/vyhled"
[ $rc -eq 0 ] && [ "$(cat "$proj/docs/e2e/rez-05.md")" = 'nové scénáře' ] && [ "$(cat "$A2/e2e/rez-05.md")" = 'cizí scénáře' ] && [ -f "$A2/prd/rez-05-cizi.md" ] && ok || ko "vyhled-cizi-scenare: rc=$rc $o"
# netextový soubor se přesune, jak je; spory z přesunu, který spadl uprostřed, se připíšou
printf '\211PNG\r\n\377' > "$V/e2e/rez-05-snimek.png"; printf '\n## zbytek po pádu\n' > "$V/vize-spory.md.presun-123"
o=$(ab stavba "$proj" 5 --prd-run wf_vyhled-9); rc=$?
[ $rc -eq 0 ] && [ "$(od -An -tx1 "$proj/docs/e2e/rez-05-snimek.png" | tr -d ' \n')" = 89504e470d0aff ] && [ ! -e "$V/e2e/rez-05-snimek.png" ] && ok || ko "vyhled-snimek: rc=$rc $o"
grep -q '^## zbytek po pádu' "$proj/docs/vize-spory.md" && [ ! -e "$V/vize-spory.md.presun-123" ] && ok || ko "vyhled-spory-po-padu: $o"
# dvě různé verze dokladu a chybějící PRD: kód 2, nic se nepřesune
echo 'jiný doklad' > "$V/e2e/rez-05-doklad-pred.md"
o=$(ab stavba "$proj" 5 --prd-run wf_vyhled-9); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'se liší' && [ "$(cat "$V/e2e/rez-05-doklad-pred.md")" = 'jiný doklad' ] && [ "$(cat "$proj/docs/e2e/rez-05-doklad-pred.md")" = 'doklad' ] && ok || ko "vyhled-dva-doklady: rc=$rc $o"
rm -rf "$V/e2e" "$proj/docs/prd" "$proj/docs/reviews"
o=$(ab stavba "$proj" 5 --prd-run wf_vyhled-9); rc=$?
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'PRD řezu 05 není v docs/.vyhled/prd/ ani na místě' && ok || ko "vyhled-chybi: rc=$rc $o"
# vadné --doplnit skončí dřív, než se něco přesune
nasyp
o=$(ab stavba "$proj" 5 --prd-run wf_vyhled-9 --doplnit '{"slot":"zk1"}'); rc=$?
[ $rc -eq 2 ] && [ -f "$V/prd/rez-05-sucho.md" ] && [ ! -e "$proj/docs/prd" ] && ok || ko "vyhled-vadne-doplnit: rc=$rc $o"
# stavba jiného řezu běží: přesun by zašpinil strom, který její nasazení chce čistý (kód 6), soubory zůstanou; po jejím konci projde
jq -n '{session_id:"sess-x", started:"2026-10-29T10:00:00Z", vize:"docs/vize/v.md", slug:"v"}' > "$proj/docs/.orchestrator-run"
bezi wf_bezi-13 blok-stavby 'implement:řez 04:1'
o=$(ab stavba "$proj" 5 --prd-run wf_vyhled-9); rc=$?
[ $rc -eq 6 ] && printf '%s' "$o" | grep -q 'stavba řezu 04 v session běží' && [ -f "$V/prd/rez-05-sucho.md" ] && [ ! -e "$proj/docs/prd" ] && ok || ko "vyhled-stavba-bezi: rc=$rc $o"
# spadlá stavba bez stavového souboru vypadá jako běžící napořád: --i-kdyz-bezi platí i pro přesun
o=$(ab stavba "$proj" 5 --prd-run wf_vyhled-9 --i-kdyz-bezi); rc=$?
[ $rc -eq 0 ] && [ -f "$proj/docs/prd/rez-05-sucho.md" ] && [ ! -e "$V/vize-spory.md" ] && ok || ko "vyhled-i-kdyz-bezi: rc=$rc $o"
nasyp
rm -rf "$sx/subagents/workflows/wf_bezi-13" "$sx/workflows/scripts/blok-stavby-wf_bezi-13.js"
o=$(ab stavba "$proj" 5 --prd-run wf_vyhled-9); [ $? -eq 0 ] && [ -f "$proj/docs/prd/rez-05-sucho.md" ] && ok || ko "vyhled-po-stavbe: $o"
# zapracování PRD řezu, jehož stavba už začala: všechny cesty míří do docs/, odkud ho čte obnova stavby; před stavbou zůstávají ve složce
ZAPR="{\"rezim\":\"zapracovani\",\"plan_row\":{\"rez\":5},\"prd_path\":\"$proj/docs/.vyhled/prd/rez-05-sucho.md\",\"e2e_path\":\"$proj/docs/.vyhled/e2e/rez-05.md\",\"nalezy\":[\"AK3 v docs/.vyhled/prd/rez-05-sucho.md\"]}"
cesty='[.prd_path, .e2e_path, .puvodni.stavba.prd_path, .puvodni.stavba.casti[0].prd_path, .nalezy[0]]'
o=$(ab prd "$proj" 5 --puvodni-run wf_vyhled-9 --doplnit "$ZAPR"); rc=$?
[ $rc -eq 0 ] && [ "$(j "$cesty" "$proj/docs/.prd-05.json")" = "[\"$proj/docs/prd/rez-05-sucho.md\",\"$proj/docs/e2e/rez-05.md\",\"$proj/docs/prd/rez-05-sucho.md\",\"$proj/docs/prd/rez-05-cast-K1.md\",\"AK3 v docs/prd/rez-05-sucho.md\"]" ] && ok || ko "vyhled-zapracovani-po-stavbe: rc=$rc $o $(j "$cesty" "$proj/docs/.prd-05.json")"
nasyp
o=$(ab prd "$proj" 5 --puvodni-run wf_vyhled-9 --doplnit "$ZAPR"); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.prd_path, .puvodni.stavba.casti[0].prd_path]' "$proj/docs/.prd-05.json")" = "[\"$proj/docs/.vyhled/prd/rez-05-sucho.md\",\"$proj/docs/.vyhled/prd/rez-05-cast-K1.md\"]" ] && ok || ko "vyhled-zapracovani-pred-stavbou: rc=$rc $o"
# spory řezu, který se už nepostaví: kolečko je přesune, jinak by v závěrečné zprávě chyběly; dokumenty řezů nechá
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"vse"}'); rc=$?
[ $rc -eq 0 ] && grep -q '^viz docs/prd/rez-05-sucho.md$' "$proj/docs/vize-spory.md" && [ ! -e "$V/vize-spory.md" ] && [ -f "$V/prd/rez-05-sucho.md" ] && printf '%s' "$o" | grep -q 'nové spory do docs/vize-spory.md' && ok || ko "vyhled-kolecko-spory: rc=$rc $o"
nasyp
# kontrakt_prd bloku PRD dalšího řezu: PRD stavěného řezu už leží na místě
o=$(ab prd "$proj" 6 --doplnit "{\"plan_row\":{\"rez\":6},\"kontrakt_prd\":\"$proj/docs/.vyhled/prd/rez-04-hotovy.md\",\"kontrakt_rez\":4}"); rc=$?
[ $rc -eq 0 ] && [ "$(j '.kontrakt_prd' "$proj/docs/.prd-06.json")" = "\"$proj/docs/prd/rez-04-hotovy.md\"" ] && ok || ko "vyhled-kontrakt: rc=$rc $o"
o=$(ab prd "$proj" 6 --doplnit "{\"plan_row\":{\"rez\":6},\"kontrakt_prd\":\"$proj/docs/.vyhled/prd/rez-05-sucho.md\",\"kontrakt_rez\":5}"); rc=$?
[ $rc -eq 0 ] && [ "$(j '.kontrakt_prd' "$proj/docs/.prd-06.json")" = "\"$proj/docs/.vyhled/prd/rez-05-sucho.md\"" ] && ok || ko "vyhled-kontrakt-ve-slozce: rc=$rc $o"
rm -rf "$V" "$proj/docs/prd" "$proj/docs/e2e" "$proj/docs/vize-spory.md"
# kontrola: stálé pole všech tří bloků; jiný tvar kód 2
jq -n '{vize:"/p/v.md", kontrola:"node provoz/nasad.mjs kontrola"}' > "$proj/docs/.run-args.json"
ab stavba "$proj" 5 --prd-run wf_full-2 > /dev/null; ab prd "$proj" 5 --doplnit "{\"plan_row\":$ROW}" > /dev/null; ab kolecko "$proj" --doplnit '{"base":"main","dluh":"vse"}' > /dev/null
for f in .stavba-05.json .prd-05.json .kolecko.json; do [ "$(j '.kontrola' "$proj/docs/$f")" = '"node provoz/nasad.mjs kontrola"' ] && [ "$(j '._pole | index("kontrola") != null' "$proj/docs/$f")" = 'true' ] && ok || ko "kontrola-pole $f"; done
for v in '["a"]' '"a\nb"' '"   "' 'true'; do
  jq -n --argjson v "$v" '{vize:"/p/v.md", kontrola:$v}' > "$proj/docs/.run-args.json"
  o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'kontrola (docs/.run-args.json) musí být jeden příkaz' && ok || ko "kontrola-vada $v: rc=$rc $o"
done
# Složený příkaz fronta těžkých příkazů nepozná; předpona proměnných a ./ projdou.
while IFS= read -r v; do
  jq -n --arg v "$v" '{vize:"/p/v.md", kontrola:$v}' > "$proj/docs/.run-args.json"
  o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'musí být jediný příkaz bez' && ok || ko "kontrola-slozena $v: rc=$rc $o"
done <<'SLOZENE'
pnpm check && node a.mjs
pnpm check; node a.mjs
pnpm check | tail -5
pnpm check > log.txt
node a.mjs $(git rev-parse HEAD)
SLOZENE
jq -n '{vize:"/p/v.md", kontrola:"CI=1 ./scripts/kontrola.sh --vse"}' > "$proj/docs/.run-args.json"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?; [ $rc -eq 0 ] && ok || ko "kontrola-jednoduchy: rc=$rc $o"
jq -n '{vize:"/p/v.md"}' > "$proj/docs/.run-args.json"

# runId schváleného PRD: zapisuje ho SKILL.md a po compactu čte PO-COMPACTU.md, týž soubor; handoff ho nenese (za běhu stavby se do sledovaných
# souborů nepíše). Definice agentů ustupují zadání bloku (výjimka z pre-checků, cesty dokumentů řezu).
S="$plugin/skills/orchestrate"; F='docs/.prd-schvalene.json'
grep -qF "$F" "$S/SKILL.md" && grep -qF "$F" "$S/PO-COMPACTU.md" && ! grep -q 'Poznámek pro navázání `PRD řezu' "$S/SKILL.md" && ok || ko "schvalene-prd-soubor"
grep -q 'Pre-checky projektu\*\* vynech jen podle zadání' "$plugin/agents/deploy.md" && grep -q 'Režim i cesty určí zadání' "$plugin/agents/prd.md" && ok || ko "agenti-zadani-prednost"
grep -q '`z_cache` není true' "$plugin/agents/verify.md" && ! grep -q 'nic z cache' "$plugin/agents/verify.md" && ok || ko "verify-z-cache"

# ---------- 1.16.0: srovnání s hlavní větví ----------
# Projekt se slotem, mezi řezy se povýšil jiný běh: stavba a kolečko args nesloží (kód 7) a soubor bloku nechají; PRD smí. Projekt
# bez slotu a commit-only se kontroly netýká. Po sloučení projde. Stálé pole srovnani (příkazy projektu) do bloku nejde.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
gp() { git -C "$proj" "$@"; }
gp init -q -b main; gp config user.name t; gp config user.email t@t; printf 'docs/.*\n' > "$proj/.gitignore"; mkdir -p "$proj/docs/e2e"
echo x > "$proj/kod.ts"; gp add -A; gp commit -q -m zaklad; gp checkout -q -b vize/v; echo a >> "$proj/kod.ts"; gp commit -q -am 'rez 01: a'
ra_srovnani() { jq -n --argjson s "$SLOT" --argjson n "$1" '{vize:"/p/docs/vize/v.md", slot:$s, srovnani:$n}' > "$proj/docs/.run-args.json"; }
PRIKAZY='{"precislovani":"node provoz/migrace.mjs precisluj","obnova_slotu":"node slot.mjs obnov"}'
ra_srovnani "$PRIKAZY"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?
[ $rc -eq 0 ] && [ "$(j 'has("srovnani")' "$sf")" = false ] && ok || ko "srovnani-stale-pole-mimo-blok: rc=$rc $o"
gp checkout -q main; echo b > "$proj/b.ts"; gp add -A; gp commit -q -m 'jiný běh'; B=$(gp rev-parse HEAD); gp checkout -q vize/v; pred=$(cat "$sf"); predk=$(cat "$kf")
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?
[ $rc -eq 7 ] && printf '%s' "$o" | grep -qF "stavba: větev nemá commit ${B:0:12} hlavní větve" && printf '%s' "$o" | grep -qF 'SROVNANI.md' && [ "$(cat "$sf")" = "$pred" ] && ok || ko "srovnani-kod-7-stavba: rc=$rc $o"
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"vse"}'); rc=$?
[ $rc -eq 7 ] && [ "$(cat "$kf")" = "$predk" ] && ok || ko "srovnani-kod-7-kolecko: rc=$rc $o"
o=$(ab prd "$proj" 5 --doplnit "{\"plan_row\":$ROW}"); rc=$?; [ $rc -eq 0 ] && ok || ko "srovnani-prd-se-netyka: rc=$rc $o"
jq '.deploy_mode = "commit-only"' "$proj/docs/.run-args.json" > "$tmp/r.json" && cp "$tmp/r.json" "$proj/docs/.run-args.json"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?; [ $rc -eq 0 ] && ok || ko "srovnani-commit-only: rc=$rc $o"
jq -n '{vize:"/p/docs/vize/v.md"}' > "$proj/docs/.run-args.json"
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?; [ $rc -eq 0 ] && ok || ko "srovnani-projekt-bez-slotu: rc=$rc $o"
ra_srovnani "$PRIKAZY"
# ověření srovnané vize: args z dokladu srovnání
o=$(ab kolecko "$proj" --srovnani --doplnit '{"base":"main"}'); rc=$?; [ $rc -eq 7 ] && ok || ko "srovnani-kolecko-pred-sloucenim: rc=$rc $o"
gp merge -q --no-ff -m 'merge: srovnání s main' main; M=$(gp rev-parse HEAD); mkdir -p "$proj/docs/.dalkove"; D="$proj/docs/.dalkove/srovnani.json"
o=$(ab kolecko "$proj" --srovnani --doplnit '{"base":"main"}'); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'nenese commitnuté srovnání' && ok || ko "srovnani-bez-dokladu: rc=$rc $o"
zaznam_s() { jq -n --arg p "$(gp rev-parse "$M^1")" --arg m "$B" "{stav:\"commitnuto\", vetev:\"vize/v\", pred:\$p, main:\$m, konflikty:[\"kod.ts\"], spolecne:[\"kod.ts\",\"web.ts\"], rezy:[\"01\"], dokonceno:true} | $1" > "$D"; }
# nedokončené srovnání (dokonci se přerušilo po commitu) nepustí stavbu, finále ani ověření
zaznam_s 'del(.dokonceno)'
for v in 'stavba 5 --prd-run wf_full-2' 'kolecko --doplnit {"base":"main","dluh":"vse"}' 'kolecko --srovnani'; do set -- $v; pred=$(cat "$sf" "$kf"); o=$(ab "$1" "$proj" "${@:2}"); rc=$?
  [ $rc -eq 7 ] && printf '%s' "$o" | grep -q "srovnání s hlavní větví není dokončené: sloučení ${M:0:8} je commitnuté" && [ "$(cat "$sf" "$kf")" = "$pred" ] && ok || ko "srovnani-nedokonceno $1: rc=$rc $o"; done
zaznam_s .
printf '# Běh vize v\nstav běhu: čeká: x\ncesta: lehká\n' > "$proj/docs/handoff.md"; for f in rez-01 rez-02 rez-02-pred kolecko; do echo x > "$proj/docs/e2e/$f.md"; done
echo "{\"slug\":\"v\",\"start_commit\":\"$B\",\"cesta\":\"lehka\"}" > "$proj/docs/.orchestrator-run"
o=$(ab kolecko "$proj" --srovnani --doplnit '{"base":"main"}'); rc=$?
[ $rc -eq 0 ] && [ "$(j '[.srovnani, has("dluh"), has("od_commitu"), has("faze"), has("bez_review"), .base]' "$kf")" = "[{\"commit\":\"$M\",\"soubory\":[\"kod.ts\",\"web.ts\"],\"rezy\":[\"01\"]},false,false,false,false,\"main\"]" ] && [ "$(shoda "$kf")" = true ] && ! printf '%s' "$o" | grep -q '^pozor:' && ok || ko "srovnani-kolecko: rc=$rc $o $(cat "$kf")"
# po kolizi migrací je databáze slotu nová, i když přečíslování jméno nezměnilo: E2E všech řezů i kolečka
zaznam_s '.kolize = [{slozka:"db"}] | .precislovano = "precislovani: nic · migrace větve už navazují na main"'
o=$(ab kolecko "$proj" --srovnani --doplnit '{"base":"main"}'); rc=$?; [ $rc -eq 0 ] && [ "$(j '.srovnani.rezy' "$kf")" = '["01","02","kolecko"]' ] && ok || ko "srovnani-precislovano-vsechny-rezy: rc=$rc $o $(j .srovnani "$kf")"
# sloučení s rozborem: review dostane skupiny místo seznamu souborů, soubor mimo skupiny nezapadne
zaznam_s '.rozbor = "docs/.dalkove/srovnani-rozbor-x.json" | .skupiny = [{nazev:"Typy", soubory:["kod.ts","jinde.ts"]}]'
o=$(ab kolecko "$proj" --srovnani --doplnit '{"base":"main"}'); rc=$?
[ $rc -eq 0 ] && [ "$(j .srovnani "$kf")" = "{\"commit\":\"$M\",\"rezy\":[\"01\"],\"skupiny\":[{\"nazev\":\"Typy\",\"soubory\":[\"kod.ts\"]},{\"nazev\":\"mimo skupiny rozboru\",\"soubory\":[\"web.ts\"]}],\"rozbor\":\"docs/.dalkove/srovnani-rozbor-x.json\"}" ] && [ "$(shoda "$kf")" = true ] && printf '%s' "$o" | grep -q 'souborů 2 ve skupinách 2, řezy 01' && ok || ko "srovnani-skupiny: rc=$rc $o $(j .srovnani "$kf")"
pred=$(cat "$kf")
for v in '{"faze":["bezpecnost"]}' '{"dluh":"vse"}' '{"rezim":"udrzba"}'; do
  o=$(ab kolecko "$proj" --srovnani --doplnit "$v"); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'má rozsah dané samo' && [ "$(cat "$kf")" = "$pred" ] && ok || ko "srovnani-kolecko-navic $v: rc=$rc $o"
done
o=$(ab kolecko "$proj" --doplnit '{"base":"main","dluh":"vse","srovnani":{"commit":"abc"}}'); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'srovnani skládá jen kolecko --srovnani' && ok || ko "srovnani-rucne: rc=$rc $o"
o=$(ab stavba "$proj" 5 --srovnani --prd-run wf_full-2); rc=$?; [ $rc -eq 2 ] && ok || ko "srovnani-u-stavby: rc=$rc $o"
# main napřed o nepushnutý commit jiného běhu: stavba počká, větev ho vzít nesmí
gp clone -q --bare . "$tmp/args.git"; gp remote add origin "$tmp/args.git"; gp checkout -q main; echo c > "$proj/c.ts"; gp add -A; gp commit -q -m 'nepushnuté'; gp checkout -q vize/v
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?; [ $rc -eq 7 ] && printf '%s' "$o" | grep -q 'stavba: main nese nepushnuté commity (1): [0-9a-f]* nepushnuté · .*SROVNANI.md' && ok || ko "srovnani-ceka: rc=$rc $o"
# nepushnutá vize na main (jen docs/) není důvod čekat: args chtějí jen srovnání
gp checkout -q main; gp reset -q --hard "$B"; mkdir -p "$proj/docs/vize"; echo '# c' > "$proj/docs/vize/c.md"; gp add -f docs/vize/c.md; gp commit -q -m 'vize: c'; D=$(gp rev-parse HEAD); gp checkout -q vize/v
o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?; [ $rc -eq 7 ] && printf '%s' "$o" | grep -q "stavba: větev nemá commit ${D:0:12} hlavní větve, mezitím v ní přibyly dokumenty\. " && ok || ko "srovnani-jen-docs: rc=$rc $o"
gp branch -q -f main "$B"
for v in '"x"' '{"precislovani":"node m.mjs precisluj --zapis"}' '{"precislovani":"a && b"}' '{"jiny":"x"}' '{"obnova_slotu":""}'; do
  ra_srovnani "$v"; o=$(ab stavba "$proj" 5 --prd-run wf_full-2); rc=$?; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'docs/.run-args.json: srovnani' && ok || ko "srovnani-vada $v: rc=$rc $o"
done

echo "args-bloku: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
