#!/usr/bin/env bash
# Funkční testy scripts/zprava.py nad syntetickým projektem: kostra zprávy z handoffu, vize (Cíle), zápisů nasazení
# (Dveře · Dosah), vize-spory (dotazník otázek, pořadí Proti vizi první), follow-ups (osud) a čísel z co-dela.sh --zprava;
# opakované spuštění zachová sekce orchestrátora a odpovědi pod „Odpověď:“. Cesta běhu z handoffu v hlavičce, přechod na
# plnou v Měl bys vědět a na lehké cestě položky follow-ups vzniklé v běhu (1.13.0); zpráva údržbového běhu (Cíle z dokumentu
# údržby, sekce Údržba z docs/.vysledek-kolecko.json místo tabulky řezů, počet položek bez osudu). Sekce Zveřejnění z řádků
# vize „za flag“ a řádek hlavičky o zkušebním slotu z docs/.dalkove/slot.json. Spusť: dev-pipeline/tests/skripty/zprava.sh
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../spolecne.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); plugin=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/zprava-test.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
proj="$tmp/proj"; mkdir -p "$proj/docs/vize" "$proj/docs/e2e"
SID=sess-zprava
pass=0; fail=0
ok() { pass=$((pass+1)); }; ko() { fail=$((fail+1)); echo "FAIL $*"; }
zp() { (cd "$proj" && CLAUDE_CONFIG_DIR="$tmp/cfg" python3 -I "$plugin/scripts/zprava.py" "$proj" --plugin-root "$plugin" "$@" 2>&1); }

jq -n --arg s "$SID" '{session_id:$s, started:"2026-10-17T06:00:00Z", vize:"docs/vize/v.md", slug:"v", branch:"vize/v"}' > "$proj/docs/.orchestrator-run"
cat > "$proj/docs/handoff.md" <<'EOF'
# Běh vize v
stav běhu: čeká: finální fáze
branch: vize/v · vize: docs/vize/v.md · start: 2026-10-17
session: sess-zprava

## Plán (živá kopie)

| # | Název | Body | Záv. | Stav | Commit / E2E / pozn. |
|---|---|---|---|---|---|
| 1 | Řazení a výběr | F1 (C1) | – | hotovo | 421c0b45 · E2E 32/34 |
| 2 | Česká URL | F2 (C2) | 1 | selhalo (E2E, 1 pokus) | cc43abb0 nasazeno |
EOF
cat > "$proj/docs/vize/v.md" <<'EOF'
# Vize v

## 2. Cíle

- **C1** Seznamy, ve kterých se hledá podle jména, jsou na webu i v adminu česky abecedně; pořadí zemí zůstává.
- **C2** Veřejné adresy webu jsou česky.

## 5. Funkční požadavky

### F1 Řazení
- **F1.1** detail
### F2 Česká URL a historie slugů

## 7. Rizika a rozhodnutí

- **R1 Abeceda obrací redakční pořadí zemí** ze světového katalogu.
EOF
cat > "$proj/docs/e2e/rez-01-nasazeni.md" <<'EOF'
# Řez 01: zápis nasazení

## Nasazení 1
- commit řezu: `421c0b45`
- Dveře: obousměrné · Dosah: web

## Nasazení 2
- Dveře: jednosměrné · Dosah: data
EOF
cat > "$proj/docs/vize-spory.md" <<'EOF'
# Spory a předpoklady k vizi v

## 2026-10-17 | řez 01 | prd architekt
**Rozpor nebo předpoklad:** vize §6 chce rozpočet hlavičky 60 KiB, ale produkce je nad ním už před řezem. Druhá věta.
**Jak jsem se zachoval:** podle návrhu: řez měří přírůstek, snížení patří samostatnému řezu.
**Hledal jsem ve vizi:** §6 mantinel 10, ř. 520
**Co by to rozhodlo:** majitel řekne, jestli snížení zařadit jako vlastní řez.

## 2026-10-17 | řez 02 | orchestrátor (rozhodnutí majitele)
**Rozpor nebo předpoklad:** odpověď na otázku k URL.
**Jak jsem se zachoval:** majitel doslovně: „ano“.
**Co by to rozhodlo:** rozhodnuto majitelem.

## 2026-10-18 | řez 02 | e2e-verifier
**Rozpor nebo předpoklad:** popis fotky je mezi AI texty, vize ho tam nemá.
**Jak jsem se zachoval:** podle návrhu: popis zůstává.
**Proti vizi:** ř. 366
**Co by to rozhodlo:** majitel potvrdí popis mezi AI texty.

## 2026-10-18 | řez 02 | prd architekt
**Rozpor nebo předpoklad:** fasety mají 404 místo 301.
**Jak jsem se zachoval:** podle návrhu: 301 na kanonickou adresu.
**Co by to rozhodlo:** majitel řekne, jestli 301.
**Rozhodnuto majitelem:** „ano, 301“
EOF
cat > "$proj/docs/follow-ups.md" <<'EOF'
# Follow-ups

## Řez 01 Řazení

- [řez 01 · web] [rozhodnutí] Majitel rozhodne o řazení Populárního hledání.
- [řez 01 · api] [oprava] `apps/api/src/a.ts` past.
EOF
# session orchestrátora: transkript s usage (opus 1 M vstupních tokenů = $4), agent (sonnet 1 M výstupních = $10), hotová stavba 01
slug=$(cd "$proj" && pwd | sed 's/[^a-zA-Z0-9]/-/g')
sess="$tmp/cfg/projects/$slug/$SID"; mkdir -p "$sess/subagents/workflows/wf_s01" "$sess/workflows"
jq -cn '{type:"assistant", timestamp:"2026-10-17T06:10:00Z", message:{id:"m1", model:"claude-opus-5-5", usage:{input_tokens:500000, output_tokens:0}}}' > "$sess.jsonl"
jq -cn '{type:"assistant", timestamp:"2026-10-17T06:10:01Z", message:{id:"m1", model:"claude-opus-5-5", usage:{input_tokens:1000000, output_tokens:0}}}' >> "$sess.jsonl"
jq -cn '{type:"assistant", timestamp:"2026-10-17T06:11:00Z", message:{id:"m2", model:"<synthetic>", usage:{input_tokens:9000000, output_tokens:0}}}' >> "$sess.jsonl"
jq -cn '{type:"assistant", timestamp:"2026-10-17T07:00:00Z", message:{id:"a1", model:"claude-sonnet-5-5", usage:{input_tokens:0, output_tokens:1000000, cache_read_input_tokens:0}}}' > "$sess/subagents/workflows/wf_s01/agent-a1.jsonl"
jq -cn '{type:"started", agentId:"a1", key:"k1", label:"implement:řez 01:1", phase:"Implementace"}' > "$sess/subagents/workflows/wf_s01/journal.jsonl"
jq -cn '{type:"result", agentId:"a1"}' >> "$sess/subagents/workflows/wf_s01/journal.jsonl"
jq -n '{status:"completed", workflowName:"blok-stavby", args:{rez:"01"}, result:{ok:true, rez:"01", vysledek:"hotovo", pokusy:2, dvere:"jednosměrné", dosah:"data"}}' > "$sess/workflows/wf_s01.json"
jq -n '{status:"completed", workflowName:"blok-stavby", args:{rez:"02"}, result:{ok:true, rez:"02", vysledek:"selhalo", pokusy:1, faze:"e2e"}}' > "$sess/workflows/wf_s02.json"

# 1. co-dela --zprava: cena a bloky
c=$(cd "$proj" && CLAUDE_CONFIG_DIR="$tmp/cfg" bash "$plugin/scripts/co-dela.sh" --zprava 2>&1); rc=$?
[ $rc -eq 0 ] && [ "$(printf '%s' "$c" | jq -r '[.cena_usd, .agentu, .bloky.hotovo, .bloky.selhalo, .rezy["01"].pokusy, .rezy["02"].vysledek, .od] | @csv')" = '14.0,1,1,1,2,"selhalo","2026-10-17T06:00:00Z"' ] && ok || ko "co-dela-zprava: rc=$rc $c"

# 2. kostra zprávy
o=$(zp); rc=$?
z="$proj/docs/zaverecna-zprava.md"
[ $rc -eq 0 ] && [ -f "$z" ] && printf '%s' "$o" | grep -q 'Cílů 5, řezů 2, otázek 2 z 4 záznamů, uzavřel orchestrátor 0, follow-ups 2, čísla ano' && ok || ko "zprava-vystup: rc=$rc $o"
grep -q '^- \*\*C1\*\* (Seznamy, ve kterých se hledá…)' "$z" && grep -q '^- \*\*F2\*\* (Česká URL a historie slugů)' "$z" && grep -q '^- \*\*R1\*\* (Abeceda obrací redakční pořadí zemí)' "$z" && ok || ko "zprava-cile: $(grep -n '^\- \*\*' "$z")"
grep -q '^| 01 | Řazení a výběr | hotovo | 2 | jednosměrné · data | 421c0b45 · E2E 32/34 |' "$z" && ok || ko "zprava-rez-01: $(grep '^| 01' "$z")"
grep -q '^| 02 | Česká URL | selhalo (E2E, 1 pokus) | 1 |  | cc43abb0 nasazeno |' "$z" && ok || ko "zprava-rez-02: $(grep '^| 02' "$z")"
grep -q '^- cena: \$14 (claude-sonnet-5-5 \$10, claude-opus-5-5 \$4)' "$z" && ok || ko "zprava-cena: $(grep '^- cena' "$z")"
grep -q 'plugin dev-pipeline [0-9]' "$z" && grep -q 'větev `vize/v`' "$z" && ok || ko "zprava-hlavicka: $(sed -n 3p "$z")"
# (1.13.0, A3) handoff bez řádku „cesta:“ je plná cesta; hlavička ji nese na konci
sed -n 3p "$z" | grep -q ' · větev `vize/v` · cesta plná$' && ok || ko "hlavicka-cesta-bez-radku: $(sed -n 3p "$z")"
# otázky: Proti vizi první, rozhodnuto majitelem vynecháno, prázdná Odpověď
prvni=$(grep -n '^### ' "$z" | head -1); printf '%s' "$prvni" | grep -q 'řez 02 · popis fotky je mezi AI texty' && ok || ko "otazky-poradi: $prvni"
[ "$(grep -c '^### ' "$z")" = 2 ] && grep -q '^Proti vizi: ř. 366' "$z" && grep -q '^Hledal jsem ve vizi: §6 mantinel 10' "$z" && [ "$(grep -c '^Odpověď:$' "$z")" = 2 ] && ok || ko "otazky-tvar: $(grep -n '^###\|^Proti\|^Odpověď' "$z")"
grep -q '^4 záznamů v docs/vize-spory.md (2 otázek v Rozhodni, 2 rozhodnutých majitelem, 0 uzavřených orchestrátorem, 0 pro informaci)' "$z" && grep -q 'fasety mají 404 místo 301 (rozhodnuto majitelem: „ano, 301“)' "$z" && ok || ko "spory-souhrn: $(grep -n 'záznamů\|fasety' "$z")"
grep -q '^2 otevřených (rozhodnutí 1, oprava 1), 0 uzavřených' "$z" && grep -q '^- řez 01 · web: Majitel rozhodne' "$z" && ok || ko "follow-ups: $(grep -n 'otevřených\|Majitel' "$z")"
grep -q '<!-- orchestrátor: Stav Cílů -->' "$z" && grep -q '<!-- orchestrátor: Rozhodni -->' "$z" && grep -q '^\[rozhodnutí\] pro majitele (položky běhu nešlo oddělit, výpis je z celého projektu):' "$z" && ok || ko "sekce-orchestratora"
grep -q 'příští' "$z" && ko "dovetek-priste" || ok
# vize bez řádků Zveřejnění a projekt bez docs/.dalkove/slot.json: zpráva bez sekce Zveřejnění a bez řádku o slotu
! grep -q -e '^## Zveřejnění' -e 'nasazeno na slot' -e 'přepnutí flagu' "$z" && [ "$(sed -n 5p "$z" | cut -c1-12)" = '<!-- kostru ' ] && ok || ko "bez-flagu-a-slotu: $(sed -n 1,6p "$z")"

# 3. opakované spuštění zachová sekce orchestrátora a odpovědi
python3 - "$z" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
s = re.sub(r"(<!-- orchestrátor: Stav Cílů -->\n).*?(\n<!-- /orchestrátor -->)", r"\1C1 hotovo, C2 selhalo.\2", s, flags=re.S)
s = s.replace("Proti vizi: ř. 366\n", "Proti vizi: ř. 366\n", 1)
s = re.sub(r"(### řez 02 · popis fotky[^\n]*\n(?:[^\n]*\n)*?)Odpověď:\n", r"\1Odpověď: nech popis.\n", s, count=1)
open(p, "w", encoding="utf-8").write(s)
PY
o=$(zp --bez-cisel); rc=$?
[ $rc -eq 0 ] && grep -q '^C1 hotovo, C2 selhalo.$' "$z" && grep -q '^Odpověď: nech popis.$' "$z" && [ "$(grep -c '^Odpověď:$' "$z")" = 1 ] && printf '%s' "$o" | grep -q 'zachováno 1 sekcí a 1 odpovědí' && ok || ko "opakovani: rc=$rc $o $(grep -n '^Odpověď\|^C1 hotovo' "$z")"
grep -q '^- cena: \$14 ' "$z" && grep -q '^| 01 | Řazení a výběr | hotovo | 2 |' "$z" && printf '%s' "$o" | grep -q 'čísla z minulé zprávy' && ok || ko "bez-cisel-prevzeti: $o $(grep -n '^- cena\|^| 01' "$z")"
o=$(zp --bez-cisel --prepsat-cisla); grep -q '^- nezjištěno (co-dela.sh --zprava nevrátil čísla' "$z" && printf '%s' "$o" | grep -q 'čísla ne' && ok || ko "prepsat-cisla: $o $(grep -n 'nezjištěno' "$z")"

# 4. rozhodování orchestrátora: Uzavřel orchestrátor (i spojená duplicita a bezpředmětné) není v dotazníku, je v Rozhodl
# orchestrátor (spojené ne); Měl bys vědět je informace; Změny plánu z handoffu; dialogy jen z co-dela.sh --zprava; follow-ups
# „rozhodne orchestrátor:“ jen počtem; stará sekce ROZHODNUTÍ PRO TEBE přejde do Rozhodni
cat >> "$proj/docs/vize-spory.md" <<'EOF'

## 2026-10-19 | řez 02 | prd architekt
**Rozpor nebo předpoklad:** vize neříká, jestli „13 měsíců“ počítá běžný měsíc.
**Jak jsem se zachoval:** podle návrhu: 13 kalendářních měsíců včetně běžného.
**Co by to rozhodlo:** majitel řekne výklad.
**Uzavřel orchestrátor:** navržená odpověď platí (2026-10-19)

## 2026-10-19 | řez 02 | implement
**Rozpor nebo předpoklad:** totéž jako výklad 13 měsíců, jiná část.
**Jak jsem se zachoval:** podle návrhu: kalendářní měsíce.
**Uzavřel orchestrátor:** spojeno s 2026-10-19 řez 02 prd architekt (2026-10-19)

## 2026-10-20 | řez 02 | e2e-verifier
**Rozpor nebo předpoklad:** kritérium AK3 nejde změřit bez pozastavené kampaně.
**Jak jsem se zachoval:** podle návrhu: kritérium vynecháno.
**Uzavřel orchestrátor:** bezpředmětné: řez 03 (2026-10-21)

## 2026-10-20 | řez 02 | orchestrátor
**Měl bys vědět:** oprava po E2E řezu 02 šla do produkce bez review, projde ji kolečko.
EOF
python3 - "$proj/docs/handoff.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
s += "\n## Změny plánu\n\n- 2026-10-18 řez 02: rozdělen na 02 a 03 (izolace migrace).\n\n## Poznámky pro navázání\n\n- nic\n"
open(p, "w", encoding="utf-8").write(s)
PY
printf '%s\n' '{"ts":"2026-10-18T01:00:00Z","rez":"02","aid":"a9","typ":"dev-pipeline:e2e-verifier","udalost":"dialog","nastroj":"Bash","prikaz":"x"}' \
  '{"ts":"2026-10-18T01:05:00Z","rez":"02","aid":"","typ":"orchestrator","udalost":"dialog","nastroj":"Bash","prikaz":"y"}' \
  '{"ts":"2026-10-18T01:06:00Z","rez":"02","aid":"a9","typ":"dev-pipeline:e2e-verifier","udalost":"mereni","kontext":1}' > "$proj/docs/.kontext.jsonl"
printf '%s\n' '- [řez 02 · api] [rozhodnutí] rozhodne orchestrátor: TTL úlohy 30 min, nebo 60.' >> "$proj/docs/follow-ups.md"
sed -i.bak 's/<!-- orchestrátor: Rozhodni -->/<!-- orchestrátor: ROZHODNUTÍ PRO TEBE -->/' "$z"
python3 - "$z" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
s = re.sub(r"(<!-- orchestrátor: ROZHODNUTÍ PRO TEBE -->\n).*?(\n<!-- /orchestrátor -->)", r"\1Freshlabels: doporučuji stránkování.\2", s, flags=re.S)
open(p, "w", encoding="utf-8").write(s)
PY
o=$(zp --bez-cisel --prepsat-cisla); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'otázek 2 z 8 záznamů, uzavřel orchestrátor 3' && ok || ko "uzavrene-pocty: rc=$rc $o"
roz=$(sed -n '/^## Rozhodl orchestrátor/,/^## Řezy/p' "$z")
printf '%s' "$roz" | grep -q '13 měsíců.*→ navržená odpověď platí (2026-10-19)' && printf '%s' "$roz" | grep -q 'AK3 nejde změřit.*→ bezpředmětné: řez 03' && ! printf '%s' "$roz" | grep -q 'spojeno s' && ok || ko "rozhodl-orchestrator: $roz"
[ "$(grep -c '^### ' "$z")" = 2 ] && ! grep -q '^### .*13 měsíců' "$z" && ok || ko "dotaznik-bez-uzavrenych: $(grep -n '^### ' "$z")"
ved=$(sed -n '/^## Měl bys vědět/,/^## Rozhodl orchestrátor/p' "$z")
printf '%s' "$ved" | grep -q '^- 2026-10-18 řez 02: rozdělen na 02 a 03' && printf '%s' "$ved" | grep -q '^- 2026-10-20 · řez 02: oprava po E2E řezu 02 šla do produkce bez review' && ok || ko "mel-bys-vedet: $ved"
! grep -q 'zamítnutých dialogů' "$z" && ok || ko "dialogy-bez-cisel: $(grep -n 'dialog' "$z")"
o=$(zp --prepsat-cisla); grep -q '^- zamítnutých dialogů v běhu 2 (hook dialog-v-behu.sh)$' "$z" && ok || ko "dialogy-z-co-dela: $o $(grep -n 'dialog' "$z")"
grep -q '^\[rozhodnutí\] „rozhodne orchestrátor“: 1 ' "$z" && ! grep -q '^- řez 02 · api: rozhodne orchestrátor' "$z" && grep -q '^- řez 01 · web: Majitel rozhodne' "$z" && ok || ko "fu-rozhodne-orchestrator: $(grep -n 'rozhodne\|Majitel' "$z")"
grep -q '^Freshlabels: doporučuji stránkování.$' "$z" && grep -q '<!-- orchestrátor: Rozhodni -->' "$z" && ! grep -q 'ROZHODNUTÍ PRO TEBE' "$z" && ok || ko "stara-sekce-rozhodnuti: $(grep -n 'Rozhodni\|ROZHODNUTÍ\|Freshlabels' "$z")"
grep -q '8 záznamů v docs/vize-spory.md (2 otázek v Rozhodni, 2 rozhodnutých majitelem, 3 uzavřených orchestrátorem, 1 pro informaci)' "$z" && ok || ko "spory-souhrn-2: $(grep -n 'záznamů v docs' "$z")"

# 5. Cíle ve tvaru „**C1 Název.**“ a F s názvem v tučném; „**F1.1 …**“ není F1; vize bez C varuje
cat > "$proj/docs/vize/v.md" <<'EOF'
# Vize v

## 2. Cíle

- **C1 Konektor přes OAuth.** Uživatel organizace připojí Surya jako vlastní konektor.
- **C2 Karta schválí a provede.** Odpověď nese kartu.

## 5. Funkční požadavky

- **F1 Autorizační server.** text
- **F1.1 Chráněný zdroj.** Volání bez tokenu vrací 401.
### F2 Česká URL
### F2.1 Podbod
EOF
o=$(zp --bez-cisel --prepsat-cisla); rc=$?
[ $rc -eq 0 ] && grep -q '^- \*\*C1\*\* (Konektor přes OAuth)$' "$z" && grep -q '^- \*\*C2\*\* (Karta schválí a provede)$' "$z" && grep -q '^- \*\*F1\*\* (Autorizační server)$' "$z" && grep -q '^- \*\*F2\*\* (Česká URL)$' "$z" && [ "$(grep -c '^- \*\*F' "$z")" = 2 ] && ok || ko "cile-nazev-v-tucnem: $(grep -n '^- \*\*' "$z")"
printf '%s\n' '# Vize v' '' '- **F1 Jen F.** text' '- **R1 Riziko.** text' > "$proj/docs/vize/v.md"
o=$(zp --bez-cisel --prepsat-cisla); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'varování: vize nemá Cíle' && grep -q '^- (Cíle C se z vize nepodařilo přečíst' "$z" && grep -q '^- \*\*F1\*\* (Jen F)$' "$z" && ok || ko "bez-c-varovani: $o $(grep -n '^- ' "$z" | head -4)"

# 5b. (1.13.0, A3) cesta běhu v hlavičce z řádku „cesta:“ v handoffu; přechod z lehké na plnou je záznam ve Změnách plánu
# a zpráva ho nese v Měl bys vědět; převzatá hlavička (--bez-cisel nad minulou zprávou) dostane dnešní cestu, ne starou
python3 - "$proj/docs/handoff.md" <<'PY2'
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
s = s.replace("stav běhu: čeká: finální fáze\n", "stav běhu: čeká: finální fáze\ncesta: plná (od 2026-12-17: diff 2 700 ř. nad 2 500)\n", 1)
s = s.replace("- 2026-10-18 řez 02: rozdělen na 02 a 03 (izolace migrace).\n", "- 2026-10-18 řez 02: rozdělen na 02 a 03 (izolace migrace).\n- 2026-12-17 cesta: přechod z lehké na plnou (diff 2 700 ř. nad 2 500).\n", 1)
open(p, "w", encoding="utf-8").write(s)
PY2
o=$(zp --bez-cisel --prepsat-cisla); rc=$?
[ $rc -eq 0 ] && sed -n 3p "$z" | grep -q ' · větev `vize/v` · cesta plná (od 2026-12-17: diff 2 700 ř. nad 2 500)$' && ok || ko "hlavicka-cesta-plna: rc=$rc $(sed -n 3p "$z")"
ved=$(sed -n '/^## Měl bys vědět/,/^## Rozhodl orchestrátor/p' "$z")
printf '%s' "$ved" | grep -q '^- 2026-12-17 cesta: přechod z lehké na plnou (diff 2 700 ř. nad 2 500).$' && ok || ko "prechod-v-mel-bys-vedet: $ved"
grep -q '^Položky vzniklé v běhu' "$z" && ko "plna-bez-polozek-behu: $(grep -n 'Položky vzniklé' "$z")" || ok
grep -q '^\[rozhodnutí\] „rozhodne orchestrátor“: 1 (orchestrátor je ve finále převede na mini-řez nebo nápad)$' "$z" && ok || ko "plna-rozhodne-orchestrator: $(grep -n 'rozhodne orchestrátor' "$z")"
o=$(zp --prepsat-cisla) && grep -q '^- cena: ' "$z" || ko "cisla-pred-prevzetim: $o"
sed -i.bak 's/^cesta: plná.*$/cesta: lehká/' "$proj/docs/handoff.md"
o=$(zp --bez-cisel); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'čísla z minulé zprávy' && sed -n 3p "$z" | grep -q ' · větev `vize/v` · cesta lehká$' && [ "$(sed -n 3p "$z" | grep -o ' · cesta ' | wc -l | tr -d ' ')" = 1 ] && ok || ko "hlavicka-cesta-prevzata: rc=$rc $o $(sed -n 3p "$z")"
# lehká cesta v projektu bez gitu a bez start_commit v markeru: sekce jako dnes a věta, že položky běhu nešlo oddělit
grep -q '^2 otevřených\|^3 otevřených' "$z" && grep -q '^Položky vzniklé v běhu nešlo oddělit (docs/.orchestrator-run nenese start_commit (běh založil starší setup)); na lehké cestě se nálezy řezu neopravují a zůstávají mezi otevřenými položkami pro údržbový běh.$' "$z" && ok || ko "lehka-bez-start-commit: $(sed -n '/^## Follow-ups/,/^## Spory/p' "$z")"
grep -q '^\[rozhodnutí\] pro majitele (položky' "$z" && grep -q '^\[rozhodnutí\] „rozhodne orchestrátor“: 1 (lehká cesta mini-řezy nemá, zůstávají pro údržbový běh)$' "$z" && ok || ko "lehka-sekce-jako-dnes: $(sed -n '/^## Follow-ups/,/^## Spory/p' "$z")"

# 5c. (1.13.0, A4) lehká cesta v git repu s markerem se start_commit: sekce Follow-ups vypíše položky vzniklé v běhu
# (i necommitnuté) s větou, že je vezme údržbový běh; starší položky jmenovitě ne
lp="$tmp/lehky"; mkdir -p "$lp/docs/vize"
zpl() { (cd "$lp" && CLAUDE_CONFIG_DIR="$tmp/cfg" python3 -I "$plugin/scripts/zprava.py" "$lp" --plugin-root "$plugin" --bez-cisel "$@" 2>&1); }
git -C "$lp" init -q -b main; git -C "$lp" config user.email t@t; git -C "$lp" config user.name t; git -C "$lp" config commit.gpgsign false
printf '%s\n' '# Follow-ups' '' '## Řez 01 Stará vize' '' '- [řez 01 · api] [oprava] Stará oprava z minulé vize.' '- [řez 01 · web] [rozhodnutí] rozhodne majitel: staré rozhodnutí.' > "$lp/docs/follow-ups.md"
printf '%s\n' '# Vize w' '' '## 2. Cíle' '' '- **C1 Stav v nastavení.** Správce vidí stav připojení.' > "$lp/docs/vize/w.md"
git -C "$lp" add -A; git -C "$lp" commit -qm 'vize: w'
sc=$(git -C "$lp" rev-parse HEAD)
printf '%s\n' '# Běh vize w' 'stav běhu: čeká: finální fáze' 'cesta: lehká' 'branch: vize/w · vize: docs/vize/w.md · start: 2026-12-17' '' '## Plán (živá kopie)' '' '| # | Název | Body | Záv. | Stav | Commit / E2E / pozn. |' '|---|---|---|---|---|---|' '| 1 | Stav připojení | C1 | – | hotovo | abc1234 · E2E 9/9 |' > "$lp/docs/handoff.md"
jq -n --arg c "$sc" '{session_id:"sess-lehky", started:"2026-12-17T08:00:00Z", vize:"docs/vize/w.md", slug:"w", branch:"vize/w", start_commit:$c, cesta:"lehka"}' > "$lp/docs/.orchestrator-run"
printf '%s\n' '' '## Řez 01 Stav připojení' '' '- [řez 01 · web] [oprava] Nález review řezu v `apps/web/src/nastaveni.tsx`.' '- [řez 01 · E2E] [oprava] čitelnost: Nastavení: stav bez popisku' >> "$lp/docs/follow-ups.md"
git -C "$lp" add docs/follow-ups.md; git -C "$lp" commit -qm 'feat: řez 01'
printf '%s\n' '- [řez 01 · api] [nápad] Necommitnutý nápad z uzavření.' >> "$lp/docs/follow-ups.md"
o=$(zpl); rc=$?; zl="$lp/docs/zaverecna-zprava.md"
[ $rc -eq 0 ] && sed -n 3p "$zl" | grep -q 'vize: `docs/vize/w.md` · .* · větev `vize/w` · cesta lehká$' && ok || ko "lehka-hlavicka: rc=$rc $o $(sed -n 3p "$zl")"
fus=$(sed -n '/^## Follow-ups/,/^## Spory/p' "$zl")
printf '%s\n' "$fus" | grep -q '^5 otevřených (rozhodnutí 1, oprava 3, nápad 1), 0 uzavřených' && printf '%s\n' "$fus" | grep -qx 'Položky vzniklé v běhu (3): na lehké cestě se neopravují, vezme je údržbový běh.' && ok || ko "lehka-polozky-behu-hlava: $fus"
printf '%s\n' "$fus" | grep -qxF -- '- řez 01 · web [oprava]: Nález review řezu v `apps/web/src/nastaveni.tsx`.' && printf '%s\n' "$fus" | grep -qxF -- '- řez 01 · E2E [oprava]: čitelnost: Nastavení: stav bez popisku' && printf '%s\n' "$fus" | grep -qxF -- '- řez 01 · api [nápad]: Necommitnutý nápad z uzavření.' && ok || ko "lehka-polozky-behu: $fus"
printf '%s\n' "$fus" | grep -q 'Stará oprava' && ko "lehka-stare-polozky: $fus" || ok
# rozhodnutí celé historie zpráva nevypisuje: jen položky běhu, starší počtem s příkazem
printf '%s\n' "$fus" | grep -qx '\[rozhodnutí\] pro majitele z tohoto běhu: žádné.' && printf '%s\n' "$fus" | grep -q '^Starších \[rozhodnutí\] pro majitele: 1, .*--osud rozhodnutí --vse' && ! printf '%s\n' "$fus" | grep -q 'staré rozhodnutí' && ok || ko "lehka-rozhodnuti-behu: $fus"
# po úklidu běhu (marker smazaný) se výčet položek běhu převezme z minulé verze zprávy, jako čísla běhu
mv "$lp/docs/.orchestrator-run" "$tmp/marker-lehky.json"
o=$(zpl); rc=$?; fus=$(sed -n '/^## Follow-ups/,/^## Spory/p' "$zl")
[ $rc -eq 0 ] && printf '%s\n' "$fus" | grep -qx 'Položky vzniklé v běhu (3): na lehké cestě se neopravují, vezme je údržbový běh.' && [ "$(printf '%s\n' "$fus" | grep -c '^- řez 01 · .* \[')" = 3 ] && ! printf '%s' "$fus" | grep -q 'nešlo oddělit' && ok || ko "lehka-prevzeti-po-uklidu: rc=$rc $fus"
mv "$tmp/marker-lehky.json" "$lp/docs/.orchestrator-run"
# rozhodnutí vzniklé v běhu se vypíše na obou cestách a po úklidu běhu se převezme i s počtem starších
cp "$lp/docs/follow-ups.md" "$tmp/fu-lehky.md"; cp "$lp/docs/handoff.md" "$tmp/ho-lehky.md"; cp "$zl" "$tmp/zl-lehky.md"
printf '%s\n' '- [řez 01 · web] [rozhodnutí] rozhodne majitel: barva štítku.' >> "$lp/docs/follow-ups.md"; sed -i.bak 's/^cesta: lehká$/cesta: plná/' "$lp/docs/handoff.md"
for kolo in s-markerem po-uklidu; do
  o=$(zpl); fus=$(sed -n '/^## Follow-ups/,/^## Spory/p' "$zl")
  printf '%s\n' "$fus" | grep -qx '\[rozhodnutí\] pro majitele z tohoto běhu (1):' && printf '%s\n' "$fus" | grep -qx -- '- řez 01 · web: rozhodne majitel: barva štítku.' && printf '%s\n' "$fus" | grep -q '^Starších \[rozhodnutí\] pro majitele: 1,' && ! printf '%s\n' "$fus" | grep -q 'staré rozhodnutí' && ok || ko "rozhodnuti-behu-$kolo: $fus"
  mv "$lp/docs/.orchestrator-run" "$tmp/marker-lehky.json" 2>/dev/null
done
mv "$tmp/marker-lehky.json" "$lp/docs/.orchestrator-run"; mv "$tmp/fu-lehky.md" "$lp/docs/follow-ups.md"; mv "$tmp/ho-lehky.md" "$lp/docs/handoff.md"; mv "$tmp/zl-lehky.md" "$zl"
# běh, který žádnou položku nezaložil
git -C "$lp" add -A; git -C "$lp" commit -qm 'docs'; jq --arg c "$(git -C "$lp" rev-parse HEAD)" '.start_commit = $c' "$lp/docs/.orchestrator-run" > "$tmp/m.json" && mv "$tmp/m.json" "$lp/docs/.orchestrator-run"
o=$(zpl); grep -qx 'Položky vzniklé v běhu: žádné.' "$zl" && ok || ko "lehka-zadne-polozky: $(sed -n '/^## Follow-ups/,/^## Spory/p' "$zl")"
# tentýž běh po přechodu na plnou: položky běhu zpráva nevypisuje (opraví je kolečko a mini-řezy)
sed -i.bak 's/^cesta: lehká$/cesta: plná (od 2026-12-17: řez 02 oprava)/' "$lp/docs/handoff.md"
o=$(zpl); grep -q '^Položky vzniklé v běhu' "$zl" && ko "po-prechodu-bez-polozek: $(grep -n 'Položky' "$zl")" || ok
sed -n 3p "$zl" | grep -q ' · cesta plná (od 2026-12-17: řez 02 oprava)$' && ok || ko "po-prechodu-hlavicka: $(sed -n 3p "$zl")"

# 5d. (1.13.0, B2) údržbový běh: řádek „cesta: údržba“ v handoffu. Nadpis „údržbový běh <slug>“, Cíle z docs/udrzba.md, místo
# tabulky řezů sekce Údržba s čísly vlny dluhu a seznamem jen_testem z docs/.vysledek-kolecko.json (pole, které soubor nenese,
# je „nezjištěno“), ve Follow-ups počet otevřených položek bez osudu
up="$tmp/udrzba"; mkdir -p "$up/docs"
zpu() { (cd "$up" && CLAUDE_CONFIG_DIR="$tmp/cfg" python3 -I "$plugin/scripts/zprava.py" "$up" --plugin-root "$plugin" --bez-cisel "$@" 2>&1); }
printf '%s\n' '# Běh vize udrzba-2026-12-18' 'stav běhu: čeká: finální fáze' 'cesta: údržba' 'branch: udrzba/2026-12-18 · vize: docs/udrzba.md · start: 2026-12-18' 'session: sess-udrzba' '' '## Změny plánu' '' '## Poznámky pro navázání' '' '- nic' > "$up/docs/handoff.md"
jq -n '{session_id:"sess-udrzba", started:"2026-12-18T08:00:00Z", vize:"docs/udrzba.md", slug:"udrzba-2026-12-18", branch:"udrzba/2026-12-18", start_commit:"3d9bfd2aa0c1", cesta:"udrzba"}' > "$up/docs/.orchestrator-run"
printf '%s\n' '# Údržba projektu' '' '## Cíle' '' '- **C1 Dluh klesá.** Počet otevřených položek s osudem oprava po běhu klesne.' '- **C2 Chování se nemění.** Mimo opravené položky se chování nemění.' '' '## Ne-cíle' '' '- Nová funkce **není** součást údržby.' '' '## Mantinely a Povolení' '' '- **PV1 Nasazení.** Účel: nasadit opravy dluhu.' '' '## Provozní poznámky' '' '- **Merge do main po běhu:** ano' > "$up/docs/udrzba.md"
printf '%s\n' '# Follow-ups' '' '## Řez 03 Stará vize' '' '- [řez 03 · api] [oprava] Otevřená oprava.' '- [řez 03 · web] [rozhodnutí] rozhodne orchestrátor: TTL 30, nebo 60.' '- [řez 03 · web] Položka bez osudu jedna.' '- [řez 03 · web] Položka bez osudu dvě.' '- Položka bez osudu tři.' '- ~~[řez 03 · api] [oprava] Opraveno.~~ VYŘEŠENO 2026-12-18: kolečko' > "$up/docs/follow-ups.md"
# bez souboru výsledku kolečka (kolečko nedoběhlo k závěru)
o=$(zpu); rc=$?; zu="$up/docs/zaverecna-zprava.md"
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'Cílů 2, údržbový běh, otázek' && ok || ko "udrzba-vystup: rc=$rc $o"
[ "$(sed -n 1p "$zu")" = '# Závěrečná zpráva: údržbový běh udrzba-2026-12-18' ] && sed -n 3p "$zu" | grep -q '^vize: `docs/udrzba.md` · plugin dev-pipeline .* · větev `udrzba/2026-12-18` · cesta údržba$' && ok || ko "udrzba-hlavicka: $(sed -n 1,3p "$zu")"
grep -qx '## Cíle údržby' "$zu" && grep -q '^- \*\*C1\*\* (Dluh klesá)$' "$zu" && grep -q '^- \*\*C2\*\* (Chování se nemění)$' "$zu" && ! grep -q '^## Cíle vize' "$zu" && ok || ko "udrzba-cile: $(grep -n '^## Cíle\|^- \*\*C' "$zu")"
! grep -q '^## Řezy' "$zu" && ! grep -q '^| řez |' "$zu" && ! grep -q 'tabulka plánu' "$zu" && ok || ko "udrzba-bez-tabulky-rezu: $(grep -n 'Řezy\|řez |\|tabulka' "$zu")"
ud=$(sed -n '/^## Údržba/,/^## Čísla běhu/p' "$zu")
printf '%s\n' "$ud" | grep -qx -- '- nezjištěno (docs/.vysledek-kolecko.json chybí: kolečko nedoběhlo k závěru, nebo je běh uklizený)' && ok || ko "udrzba-bez-vysledku: $ud"
fus=$(sed -n '/^## Follow-ups/,/^## Spory/p' "$zu")
printf '%s\n' "$fus" | grep -q '^5 otevřených (rozhodnutí 1, oprava 1, bez osudu 3), 1 uzavřených' && printf '%s\n' "$fus" | grep -qx 'Otevřených položek bez osudu: 3 (vlna dluhu bere jen položky s osudem oprava; roztřídění položek bez osudu je mimo běh).' && ok || ko "udrzba-bez-osudu: $fus"
printf '%s\n' "$fus" | grep -q '^\[rozhodnutí\] „rozhodne orchestrátor“: 1 (údržbový běh je nerozhoduje, zůstávají otevřené)$' && ! printf '%s' "$fus" | grep -q 'Položky vzniklé v běhu' && ok || ko "udrzba-rozhodne-orchestrator: $fus"
# soubor výsledku podle kontraktu: objekt dluh s čísly (opraveno, odmitnuto, bez_testu, uz_vyreseno, citelnost) a seznam jen_testem
jq -n '{follow_ups:["a"], odmitnute:[{id:"x"}], reports:["docs/reviews/kolecko-dluh-1.md"], dluh_opraveno:["p1","p2","p3","p4","p5"], dluh_uz_vyreseno:["u1"],
  dluh:{polozek:9, opraveno:5, odmitnuto:3, uz_vyreseno:1, varek:1, bez_testu:2, citelnost:{polozek:12, opraveno:10, zbyva:2}},
  jen_testem:["AK4 odeslání zkušební zprávy (zápis na číslo majitele mimo stálé Povolení)", "AK7 reseed\n  produkční tabulky"]}' > "$up/docs/.vysledek-kolecko.json"
o=$(zpu); rc=$?; ud=$(sed -n '/^## Údržba/,/^## Čísla běhu/p' "$zu")
[ $rc -eq 0 ] && printf '%s\n' "$ud" | grep -qx -- '- opravy dluhu: opraveno 5, odmítnuto 3 (z toho bez testu 2), už vyřešeno dříve 1' && printf '%s\n' "$ud" | grep -qx -- '- čitelnost: opraveno 10 z 12, ve follow-ups zbývá 2' && ok || ko "udrzba-cisla-dluhu: rc=$rc $ud"
printf '%s\n' "$ud" | grep -qx -- '- jen testem (2): kritéria E2E mimo stálé Povolení, kolečko je živě neměřilo' && printf '%s\n' "$ud" | grep -qxF -- '  - AK4 odeslání zkušební zprávy (zápis na číslo majitele mimo stálé Povolení)' && printf '%s\n' "$ud" | grep -qxF -- '  - AK7 reseed produkční tabulky' && ok || ko "udrzba-jen-testem: $ud"
# po úklidu běhu (marker i soubor výsledku pryč, handoff zůstává): sekce Údržba se převezme z minulé verze zprávy
mv "$up/docs/.vysledek-kolecko.json" "$tmp/vk.json"; mv "$up/docs/.orchestrator-run" "$tmp/marker-udrzba.json"
o=$(zpu); rc=$?; ud=$(sed -n '/^## Údržba/,/^## Čísla běhu/p' "$zu")
[ $rc -eq 0 ] && printf '%s\n' "$ud" | grep -qx -- '- opravy dluhu: opraveno 5, odmítnuto 3 (z toho bez testu 2), už vyřešeno dříve 1' && [ "$(printf '%s\n' "$ud" | grep -c '^  - AK')" = 2 ] && [ "$(sed -n 1p "$zu")" = '# Závěrečná zpráva: údržbový běh udrzba-2026-12-18' ] && grep -q '^- \*\*C1\*\* (Dluh klesá)$' "$zu" && ok || ko "udrzba-po-uklidu: rc=$rc $ud $(sed -n 1p "$zu")"
mv "$tmp/marker-udrzba.json" "$up/docs/.orchestrator-run"
# starší tvar souboru (jen plné seznamy, bez objektu dluh a bez jen_testem): co nejde zjistit, je „nezjištěno“
jq 'del(.dluh, .jen_testem)' "$tmp/vk.json" > "$up/docs/.vysledek-kolecko.json"
o=$(zpu); ud=$(sed -n '/^## Údržba/,/^## Čísla běhu/p' "$zu")
printf '%s\n' "$ud" | grep -qx -- '- opravy dluhu: opraveno 5, odmítnuto nezjištěno (z toho bez testu nezjištěno), už vyřešeno dříve 1' && printf '%s\n' "$ud" | grep -qx -- '- jen testem: nezjištěno (docs/.vysledek-kolecko.json pole jen_testem nenese)' && ! printf '%s' "$ud" | grep -q 'čitelnost:' && ok || ko "udrzba-nezjisteno: $ud"
jq '.jen_testem = [] | .dluh = {opraveno: 0, odmitnuto: 0}' "$tmp/vk.json" > "$up/docs/.vysledek-kolecko.json"
o=$(zpu); ud=$(sed -n '/^## Údržba/,/^## Čísla běhu/p' "$zu")
printf '%s\n' "$ud" | grep -qx -- '- opravy dluhu: opraveno 0, odmítnuto 0 (z toho bez testu nezjištěno), už vyřešeno dříve 1' && printf '%s\n' "$ud" | grep -qx -- '- jen testem: žádné kritérium (kolečko nevynechalo žádné živé měření)' && ok || ko "udrzba-prazdne-jen-testem: $ud"
# bez položek bez osudu vypíše nulu; handoff s nadpisem „Údržbový běh“ a bez markeru dá slug i dokument údržby
printf '%s\n' '# Follow-ups' '' '- [řez 03 · api] [oprava] Otevřená oprava.' > "$up/docs/follow-ups.md"
rm -f "$up/docs/.orchestrator-run" "$zu"; sed -i.bak -e 's/^# Běh vize udrzba-2026-12-18$/# Údržbový běh udrzba-2026-12-19/' -e 's/^branch: .*$/branch: udrzba\/2026-12-19/' "$up/docs/handoff.md"
o=$(zpu); rc=$?
[ $rc -eq 0 ] && [ "$(sed -n 1p "$zu")" = '# Závěrečná zpráva: údržbový běh udrzba-2026-12-19' ] && sed -n 3p "$zu" | grep -q '^vize: `docs/udrzba.md` · ' && grep -q '^- \*\*C2\*\* (Chování se nemění)$' "$zu" && grep -qx 'Otevřených položek bez osudu: 0 (vlna dluhu bere jen položky s osudem oprava; roztřídění položek bez osudu je mimo běh).' "$zu" && ok || ko "udrzba-bez-markeru: rc=$rc $o $(sed -n 1,3p "$zu")"

# 5e. Zveřejnění a slot. Vize s řádky `**Zveřejnění<značka>:** za flag …` dá hned za Cíli sekci Zveřejnění: řádek na každou
# funkci za flagem (značka, u značky z Cílů i název, jméno flagu, datum „zmizet do“) a větu o přepnutí flagu; řádky „rovnou“
# se nevypisují. docs/.dalkove/slot.json (slot, který běh drží) dá v hlavičce řádek o nasazení na slot
sp="$tmp/slotovy"; mkdir -p "$sp/docs/vize"
zps() { (cd "$sp" && CLAUDE_CONFIG_DIR="$tmp/cfg" python3 -I "$plugin/scripts/zprava.py" "$sp" --plugin-root "$plugin" --bez-cisel "$@" 2>&1); }
printf '%s\n' '# Běh vize z' 'stav běhu: čeká: finální fáze' 'branch: vize/z · vize: docs/vize/z.md · start: 2026-12-19' '' '## Plán (živá kopie)' '' '| # | Název | Body | Záv. | Stav | Commit / E2E / pozn. |' '|---|---|---|---|---|---|' '| 1 | Poptávka | C1 | – | hotovo | abc1234 |' > "$sp/docs/handoff.md"
jq -n '{session_id:"sess-slotovy", started:"2026-12-19T08:00:00Z", vize:"docs/vize/z.md", slug:"z", branch:"vize/z"}' > "$sp/docs/.orchestrator-run"
vize_z() { printf '%s\n' '# Vize z' '' '## 2. Cíle' '' '- **C1 Poptávka.** Návštěvník odešle poptávku.' '' '## 5. Funkční požadavky' '' '### F1 Poptávkový formulář' '- **F1.1** detail' '### F2 Řazení' '' '## 8b. Provozní poznámky pro orchestrátora' '' '- **Merge do main po běhu:** ne' "$@" > "$sp/docs/vize/z.md"; }
vize_z '- **Zveřejnění F1:** za flag `nova-poptavka`, zmizet do 2027-03-31 (texty od redakce)' '- **Zveřejnění F2:** rovnou' '- **Zveřejnění mapy poboček:** za flag `mapa-pobocek`, protože ji chce vidět majitel firmy;' '  zmizet do 15. 4. 2027'
o=$(zps); rc=$?; zs="$sp/docs/zaverecna-zprava.md"
zv=$(sed -n '/^## Zveřejnění/,/^## Stav Cílů/p' "$zs")
[ $rc -eq 0 ] && [ "$zv" = '## Zveřejnění

- **F1** (Poptávkový formulář): flag `nova-poptavka`, zmizet do 2027-03-31
- **mapy poboček**: flag `mapa-pobocek`, zmizet do 15. 4. 2027

Zveřejnění je přepnutí flagu v adminu, ne nasazení.

## Stav Cílů' ] && ok || ko "zverejneni-sekce: rc=$rc $o $zv"
# sekce stojí hned za Cíli: mezi seznamem Cílů a Stavem Cílů, před Rozhodni
[ "$(grep -n '^## ' "$zs" | sed -n 1,3p | cut -d: -f2 | tr '\n' '|')" = '## Cíle vize|## Zveřejnění|## Stav Cílů|' ] && ok || ko "zverejneni-poradi: $(grep -n '^## ' "$zs" | head -4)"
! grep -q 'nasazeno na slot' "$zs" && sed -n 3p "$zs" | grep -q ' · větev `vize/z` · cesta plná$' && ok || ko "zverejneni-bez-slotu: $(sed -n 1,6p "$zs")"
# řádek bez značky a řádek, kterému chybí datum nebo jméno flagu (vize-check by ho nepustil): co řádek nenese, je „nezjištěno“
vize_z '- **Zveřejnění:** za flag `nova-poptavka`, zmizet do 2027-03-31' '- **Zveřejnění F2:** za flag `razeni`' '- **Zveřejnění F1.1:** za flag, zmizet do 1. 5. 2027'
o=$(zps); zv=$(sed -n '/^## Zveřejnění/,/^## Stav Cílů/p' "$zs")
printf '%s\n' "$zv" | grep -qxF -- '- flag `nova-poptavka`, zmizet do 2027-03-31' && printf '%s\n' "$zv" | grep -qxF -- '- **F2** (Řazení): flag `razeni`, zmizet do nezjištěno' && printf '%s\n' "$zv" | grep -qxF -- '- **F1.1**: flag nezjištěno, zmizet do 1. 5. 2027' && ok || ko "zverejneni-nezjisteno: $zv"
# čtení řádků Zveřejnění, které selže, se nepolyká: štítek mimo tvar i vize-check.py, který nejde načíst, dají v sekci řádek
# „nezjištěno (<důvod>)“ a varování na stderr; vize bez štítku Zveřejnění zůstává beze změny i s rozbitým vize-check.py
vize_z '- **Zveřejnění F1: formulář:** za flag `nova-poptavka`, zmizet do 2027-03-31' '- **Zveřejnění F2:** za flag `razeni`, zmizet do 2027-04-30'
o=$(zps); rc=$?; zv=$(sed -n '/^## Zveřejnění/,/^## Stav Cílů/p' "$zs")
[ $rc -eq 0 ] && printf '%s\n' "$zv" | grep -q '^- nezjištěno (ř. 16 vize: řádek Zveřejnění mimo tvar „\*\*Zveřejnění<značka>:\*\* rovnou' && printf '%s\n' "$zv" | grep -qxF -- '- **F2** (Řazení): flag `razeni`, zmizet do 2027-04-30' \
  && printf '%s\n' "$zv" | grep -qx 'Zveřejnění je přepnutí flagu v adminu, ne nasazení.' && printf '%s' "$o" | grep -q 'zprava: varování: řádek Zveřejnění vize (ř. 16) nejde přečíst' && ok || ko "zverejneni-mimo-tvar-nezjisteno: rc=$rc $o $zv"
vadne="$tmp/vadne-skripty"; mkdir -p "$vadne"; cp "$plugin/scripts/zprava.py" "$vadne/zprava.py"; printf 'def zverejneni(radky:\n' > "$vadne/vize-check.py"
zpv() { (cd "$sp" && CLAUDE_CONFIG_DIR="$tmp/cfg" python3 -I "$vadne/zprava.py" "$sp" --plugin-root "$plugin" --bez-cisel "$@" 2>&1); }
vize_z '- **Zveřejnění F1:** za flag `nova-poptavka`, zmizet do 2027-03-31'
o=$(zpv); rc=$?; zv=$(sed -n '/^## Zveřejnění/,/^## Stav Cílů/p' "$zs")
[ $rc -eq 0 ] && printf '%s\n' "$zv" | sed -n 3p | grep -q '^- nezjištěno (řádky Zveřejnění vize nejde přečíst: SyntaxError: .*)$' && [ "$(printf '%s\n' "$zv" | grep -c '^- ')" = 1 ] && ! printf '%s' "$zv" | grep -q 'přepnutí flagu' \
  && printf '%s' "$o" | grep -q 'zprava: varování: řádky Zveřejnění vize nejde přečíst (SyntaxError: ' && ok || ko "zverejneni-cteni-selhalo-nezjisteno: rc=$rc $o $zv"
vize_z '- **Merge do main po běhu:** ne'
o=$(zpv); rc=$?; [ $rc -eq 0 ] && ! grep -q -e '^## Zveřejnění' -e 'nezjištěno (řádky' "$zs" && ! printf '%s' "$o" | grep -q 'varování: řádky Zveřejnění' && ok || ko "bez-stitku-beze-zmeny-i-s-vadnym-vize-check: rc=$rc $o"
# jen řádky „rovnou“ a řádek v bloku kódu: sekce nevznikne
vize_z '- **Zveřejnění F1:** rovnou' '```' '- **Zveřejnění F2:** za flag `razeni`, zmizet do 2027-03-31' '```'
o=$(zps); rc=$?; [ $rc -eq 0 ] && ! grep -q -e '^## Zveřejnění' -e 'přepnutí flagu' "$zs" && ok || ko "zverejneni-jen-rovnou: rc=$rc $(grep -n 'Zveřejnění\|flag' "$zs")"
# slot: řádek hlavičky pod řádkem „vize: …“ (ten zůstává na řádku 3 a končí cestou)
mkdir -p "$sp/docs/.dalkove"
slot_json() { jq -n "$@" > "$sp/docs/.dalkove/slot.json"; }
slot_json '{verze:1, slot:"zk1", vetev:"vize/z", od:"2026-12-19T09:00:00Z", adresy:{web:"https://zk1.example.cz", admin:"https://admin-zk1.example.cz", api:"https://api-zk1.example.cz"}}'
vize_z '- **Zveřejnění F1:** za flag `nova-poptavka`, zmizet do 2027-03-31'
o=$(zps); rc=$?
[ $rc -eq 0 ] && [ "$(sed -n 5p "$zs")" = 'nasazeno na slot zk1 (web: https://zk1.example.cz, admin: https://admin-zk1.example.cz, api: https://api-zk1.example.cz); na produkci jde zvláštním krokem povýšení, větev se v běhu do main neslučuje' ] && [ -z "$(sed -n 4p "$zs")" ] && [ -z "$(sed -n 6p "$zs")" ] && ok || ko "slot-radek: rc=$rc $(sed -n 1,7p "$zs")"
sed -n 3p "$zs" | grep -q '^vize: `docs/vize/z.md` · .* · větev `vize/z` · cesta plná$' && sed -n 7p "$zs" | grep -q '^<!-- kostru ' && grep -q '^## Zveřejnění$' "$zs" && ok || ko "slot-hlavicka-kolem: $(sed -n 1,8p "$zs")"
# slot bez adres; slot, který drží jiná větev téže složky; nečitelný soubor a soubor bez jména slotu řádek nedají
slot_json '{verze:1, slot:"zk2", vetev:"vize/z", od:"2026-12-19T09:00:00Z"}'
o=$(zps); [ "$(sed -n 5p "$zs")" = 'nasazeno na slot zk2 (adresy nezjištěno); na produkci jde zvláštním krokem povýšení, větev se v běhu do main neslučuje' ] && ok || ko "slot-bez-adres: $(sed -n 5p "$zs")"
slot_json '{verze:1, slot:"zk1", vetev:"vize/jina", od:"2026-12-19T09:00:00Z", adresy:{web:"https://zk1.example.cz"}}'
o=$(zps); rc=$?; [ $rc -eq 0 ] && ! grep -q 'nasazeno na slot' "$zs" && sed -n 5p "$zs" | grep -q '^<!-- kostru ' && ok || ko "slot-jina-vetev: rc=$rc $(sed -n 1,6p "$zs")"
echo '{neni' > "$sp/docs/.dalkove/slot.json"
o=$(zps); rc=$?; [ $rc -eq 0 ] && ! grep -q 'nasazeno na slot' "$zs" && ok || ko "slot-necitelny: rc=$rc $o"
slot_json '{verze:1, vetev:"vize/z", adresy:{web:"https://zk1.example.cz"}}'
o=$(zps); rc=$?; [ $rc -eq 0 ] && ! grep -q 'nasazeno na slot' "$zs" && ok || ko "slot-bez-jmena: rc=$rc $o"
# hlavička převzatá z minulé zprávy (čísla po úklidu běhu): řádek o slotu se skládá znovu, nezdvojí se a po uvolnění slotu zmizí
mkdir -p "$proj/docs/.dalkove"
jq -n '{verze:1, slot:"zk1", vetev:"vize/v", od:"2026-12-19T09:00:00Z", adresy:{web:"https://zk1.example.cz"}}' > "$proj/docs/.dalkove/slot.json"
o=$(zp --bez-cisel); o=$(zp --bez-cisel); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'čísla z minulé zprávy' && [ "$(grep -c '^nasazeno na slot zk1 (web: https://zk1.example.cz); na produkci' "$z")" = 1 ] && sed -n 3p "$z" | grep -q '^vize: `.* · cesta lehká$' && [ "$(sed -n 5p "$z" | cut -c1-21)" = 'nasazeno na slot zk1 ' ] && ok || ko "slot-prevzata-hlavicka: rc=$rc $o $(sed -n 1,7p "$z")"
rm -rf "$proj/docs/.dalkove"
o=$(zp --bez-cisel); rc=$?; [ $rc -eq 0 ] && ! grep -q 'nasazeno na slot' "$z" && sed -n 3p "$z" | grep -q ' · cesta lehká$' && ok || ko "slot-po-uvolneni: rc=$rc $(sed -n 1,6p "$z")"
o=$(python3 -I "$plugin/scripts/zprava.py" --help); printf '%s' "$o" | grep -q 'nasazeno na slot <slot>' && printf '%s' "$o" | grep -q 'sekce Zveřejnění' && ok || ko "help-zverejneni-a-slot"

# 6. bez handoffu i markeru: kód 2; --help
rm -rf "$tmp/prazdny"; mkdir -p "$tmp/prazdny/docs"
o=$(python3 -I "$plugin/scripts/zprava.py" "$tmp/prazdny" --plugin-root "$plugin" --bez-cisel 2>&1); [ $? -eq 2 ] && ok || ko "bez-handoffu: $o"
o=$(python3 -I "$plugin/scripts/zprava.py" --help); [ $? -eq 0 ] && printf '%s' "$o" | grep -q -- '--bez-cisel' && ok || ko "help"

echo "zprava: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
