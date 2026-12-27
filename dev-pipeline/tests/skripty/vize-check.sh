#!/usr/bin/env bash
# Funkční testy scripts/vize-check.py nad syntetickou vizí: správný tvar projde (exit 0, součet odhadů a délka běhu),
# každá vada dá exit 1 s řádkem problému (i Cíl, který by scripts/zprava.py nepřečetl), upozornění exit nemění
# (i počet zápisů v Povolení); chybějící soubor exit 2. Řádek Cesta běhu (lehká jen pro jeden řez pod prahem) a odhad délky
# běhu včetně finální fáze (1.13.0, A1 a C). Režim --udrzba nad stálým dokumentem údržbového běhu (B2). Řádky Zveřejnění
# (rovnou, nebo za flag se jménem flagu a datem „zmizet do“) a počet funkcí za flagem v souhrnu.
# Spusť: dev-pipeline/tests/skripty/vize-check.sh
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../spolecne.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); plugin=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/vize-check-test.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); }; ko() { fail=$((fail+1)); echo "FAIL $*"; }
vc() { python3 -I "$plugin/scripts/vize-check.py" "$1" 2>&1; }

cat > "$tmp/v.md" <<'EOF'
# Vize v

## 1. Proč

Problém a pro koho.

## 2. Cíle

- **C1 Řazení.** Seznamy jsou abecedně česky.
- **C2 Česká URL.** Veřejné adresy jsou česky,
  i ve vyhledávání.

## 3. Ne-cíle

- Redakční pořadí zemí **není** součástí vize (R1).
- Přesměrování starých adres **nikdy** nemaže historii.

## 4. Uživatelské scénáře

### S1 Návštěvník hledá

Tok.

## 5. Funkční požadavky

### F1 Řazení

- **F1.1 Abeceda.** Řadí se podle české kolace. Kritérium: test nad vzorkem.
- **F1.2** Země zůstávají. Kritérium: pořadí zemí beze změny.

### F2 Česká URL

- **F2.1 Slugy.** Slug je česky,
  bez diakritiky. Kritérium: test slugů.

## 5b. Tvar UI a UI plochy

### P1 Seznam zájezdů

Hierarchie.

## 6. Technické mantinely

### Řazení

Text.

## 7. Rizika a rozhodnutí

- **R1 Abeceda obrací pořadí zemí.** Rozhodnuto: země zůstávají.

## 8. Mantinely a Povolení

Bez mantinelů; bez zápisu do živých systémů.

## 8b. Provozní poznámky pro orchestrátora

- **Čekání na čas:** žádné
- **Cesta běhu:** plná (tři řezy)
- **Merge do main po běhu:** ano

## 9. Plán řezů

| # | Název | Body vize | Odhad řádků | Definice hotového | Závislosti | Poznámka |
|---|---|---|---|---|---|---|
| 1 | Řazení | C1; F1.1 až F1.2; R1; plocha P1 | ~3 k | seznam je abecedně | – | |
| 2 | Česká URL | C2; F2.1 | 4 500 | adresy jsou česky | 1 | |
| 3 | Úklid | C1 | ~2,5 k | staré řazení pryč | 1, 2 | |
EOF
zmen() { python3 - "$tmp/v.md" "$tmp/$1.md" "$2" "$3" <<'PY'
import sys
src, dst, a, b = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
assert a in s, a
open(dst, "w", encoding="utf-8").write(s.replace(a, b, 1))
PY
}
# vada: soubor, očekávaný řádek výstupu
vada() { local o; o=$(vc "$tmp/$1.md"); local rc=$?; [ $rc -eq 1 ] && printf '%s' "$o" | grep -qF -- "$2" && ok || ko "$1: rc=$rc čekáno „$2“: $o"; }

# 1. správná vize
o=$(vc "$tmp/v.md"); rc=$?
# odhad délky (1.13.0, C): tři řezy = 3 × 1,5 h pevné části + 10 000 ř. po hodině na tisíc; plná cesta 2 h + 1,5 h mini-řez
[ $rc -eq 0 ] && [ "$o" = 'vize-check: chyb 0, upozornění 0; součet odhadů 10000 ř.; odhad délky běhu: řezy ~14,5 h + finální fáze ~3,5 h (cesta plná) = ~18,0 h; do prvního nasazení ~4,5 h; bez čekání na čas a stání na limitu' ] && ok || ko "spravna: rc=$rc $o"

# 2. vady plánu
zmen bez-odhadu '| # | Název | Body vize | Odhad řádků |' '| # | Název | Body vize | Rozsah |'; vada bez-odhadu 'chyba: tabulka plánu bez sloupce „Odhad řádků“'
zmen velky '| ~3 k |' '| 6 000 |'; vada velky 'chyba: řez 1: odhad 6000 ř. je nad ~5 k'
zmen necitelny '| ~3 k |' '| hodně |'; vada necitelny 'chyba: řez 1: odhad řádků chybí nebo nejde přečíst'
zmen odkaz 'C2; F2.1 |' 'C2; F2.1, F9.9 |'; vada odkaz 'chyba: řez 2: odkaz na neexistující značku F9.9'
zmen rozsah 'F1.1 až F1.2' 'F1.1 až F1.7'; vada rozsah 'chyba: řez 1: rozsah končí neexistující značkou F1.7'
zmen pokryti '| 2 | Česká URL | C2; F2.1 |' '| 2 | Česká URL | F2.1 |'; vada pokryti 'chyba: Cíl C2 nemá v plánu žádný řez'
zmen zavislost '| 1, 2 |' '| 1, 7 |'; vada zavislost 'chyba: řez 3: závislost na neexistujícím řádku 7'
zmen dvojity-rez '| 3 | Úklid |' '| 2 | Úklid |'; vada dvojity-rez 'chyba: řez 2 je v plánu dvakrát'
zmen bez-tabulky '| # | Název |' '| Číslo | Název |'; vada bez-tabulky 'chyba: Plán řezů nemá tabulku se sloupcem „#“'

# 3. vady Cílů, Ne-cílů, F, R a sekcí
zmen cil-tvar '- **C1 Řazení.** Seznamy' '- C1: Řazení. Seznamy'; vada cil-tvar 'chyba: odrážka v Cílech mimo tvar'
zmen cil-dvakrat '- **C1 Řazení.** Seznamy jsou abecedně česky.' '- **C1 Řazení.** Seznamy jsou abecedně česky.
- **C1 Znovu.** Text.'; vada cil-dvakrat 'chyba: Cíl C1 je dvakrát'
zmen necil 'Redakční pořadí zemí **není** součástí vize (R1).' 'Redakční pořadí zemí se neřeší.'; vada necil 'chyba: Ne-cíl bez tučného záporu'
zmen f-oblast '### F2 Česká URL' '### Česká URL'; vada f-oblast 'chyba: požadavky F2.x nemají oblast `### F2 Název`'
zmen f-tvar '- **F1.2** Země' '- **F1.2 Země zůstávají Kritérium: x'; vada f-tvar 'chyba: požadavek mimo tvar'
zmen r-dvakrat '- **R1 Abeceda obrací pořadí zemí.** Rozhodnuto: země zůstávají.' '- **R1 Abeceda.** A.
- **R1 Znovu.** B.'; vada r-dvakrat 'chyba: rozhodnutí R1 je dvakrát'
zmen otazky '## 9. Plán řezů' '## Otevřené otázky

- Jak řadit země?

## 9. Plán řezů'; vada otazky 'chyba: sekce Otevřené otázky není prázdná'
zmen provoz '- **Merge do main po běhu:** ano' '- Ostatní.'; vada provoz 'chyba: Provozní poznámky bez řádku „**Merge do main po běhu:** ano | ne“'
zmen bez-sekce '## 4. Uživatelské scénáře' '## 4. Scénáře uživatelů'; vada bez-sekce 'chyba: chybí sekce „Uživatelské scénáře“'

# 4. křížová kontrola se zprava.py (cile): Cíl, který zpráva nepřečte, i Cíl, který zpráva čte navíc
zmen cil-zalomeny '- **C2 Česká URL.** Veřejné' '- **C2 Česká URL s dlouhým
  názvem.** Veřejné'; vada cil-zalomeny 'chyba: Cíl C2: zpráva by Cíle nepřečetla'
zmen cil-navic '### S1 Návštěvník hledá' '### C3 Návštěvník hledá'; vada cil-navic 'chyba: zpráva by Cíle nepřečetla: čte navíc C3'

# 5. upozornění exit nemění
zmen hrana '| ~3 k |' '| 5 200 |'
o=$(vc "$tmp/hrana.md"); rc=$?; [ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'upozornění: řez 1: odhad 5200 ř. je na hraně ~5 k' && ok || ko "hrana: rc=$rc $o"
zmen bez-kriteria 'Řadí se podle české kolace. Kritérium: test nad vzorkem.' 'Řadí se podle české kolace.'
o=$(vc "$tmp/bez-kriteria.md"); rc=$?; [ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'upozornění: požadavek F1.1 bez věty s kritériem' && ok || ko "bez-kriteria: rc=$rc $o"

# 6. Povolení s počtem zápisů jen upozorní (exit 0): odrážky pod podnadpisem Povolení i se značkou PV bez podnadpisu,
# pokračovací řádek odrážky se svým číslem řádku; částka s měnou, procenta a ochranné mechanismy (M1 …) se nehlásí
BEZ='## 8. Mantinely a Povolení

Bez mantinelů; bez zápisu do živých systémů.'
VETA='nahraď účelem a hranicemi; číselný strop jen u peněz nebo jako pojistku, kterou vyslovil majitel'
zmen povoleni "$BEZ" '## 8. Mantinely a Povolení

### Ochranné mechanismy (uzavřený seznam)

- **M1 Meze pravomoci.** Navýšení rozpočtu nejvýš 15 % za týden, negativa nejvýš 3 zápisy za den a 2× kontrola.

### Povolení (trvalá, po celý běh)

- **PV1 Google Ads, jen účet X (AUD).** Přímé změny přes API nejvýš 10 za běh; meze: nejvýš 20 zápisů za den, rozpočet nejvýš 5 AUD/den, navýšení nejvýš o 15 % do 5 AUD.
- **PV2 Útrata LLM.** Strop **100 USD vlastní útraty za celý běh**, denní strop 10 USD na klienta, nejvýš 100 CZK za den, kvóta 15 000 operací/den projektu.
- **PV3 MCP plocha.** Odevzdání přes `submit_result`,
  každé nejvýš 3× a nejvýš 30 provedení a 2 000 operací API za pražský den.
- **PV4 Produkční databáze.** Účel: ověřit převod paměti (F1.1). Hranice: jen tabulky, které zavádí tato vize; mazat smí běh jen to, co sám založil.'
o=$(vc "$tmp/povoleni.md"); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'vize-check: chyb 0, upozornění 2;' && ok || ko "povoleni: rc=$rc $o"
printf '%s\n' "$o" | grep -qxF "60: upozornění: Povolení nese počet zápisů (ř. 60: „nejvýš 10 za běh“, „nejvýš 20 zápisů za den“): $VETA" && ok || ko "povoleni-pv1: $o"
printf '%s\n' "$o" | grep -qxF "63: upozornění: Povolení nese počet zápisů (ř. 63: „3×“, „nejvýš 30 provedení a 2 000 operací API za pražský den“): $VETA" && ok || ko "povoleni-pokracovani: $o"
printf '%s\n' "$o" | grep -qE '^(56|61|62|64): ' && ko "povoleni-falesny-poplach (mantinel, měna, procenta, účel): $o" || ok
zmen povoleni-znacka "$BEZ" '## 8. Mantinely a Povolení

- **M1 Brzda.** Nejvýš 3 zápisy za den.
- **PV1 Sklik.** Sonda, nejvýš **4 kusy** za den.
- **Povolení: produkční DB.** Reseed nejvýš 6 za celou vizi.
- Obsah z podkladů: nejvýš 5 zpráv za den.'
o=$(vc "$tmp/povoleni-znacka.md"); rc=$?
[ $rc -eq 0 ] && [ "$(printf '%s\n' "$o" | grep -c 'Povolení nese počet zápisů')" = 2 ] && printf '%s\n' "$o" | grep -qF '(ř. 55: „nejvýš 4 kusy za den“)' && printf '%s\n' "$o" | grep -qF '(ř. 56: „nejvýš 6 za celou vizi“)' && ok || ko "povoleni-znacka: rc=$rc $o"
zmen povoleni-penize "$BEZ" '## 8. Mantinely a Povolení

### Povolení

- **PV1 Útrata.** Rozpočet nejvýš 5 AUD/den, nejvýš 100 CZK za den, strop 100 USD za běh, navýšení nejvýš 15 % za den, nejvýš 2 000 Kč za běh.'
o=$(vc "$tmp/povoleni-penize.md"); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'vize-check: chyb 0, upozornění 0;' && ok || ko "povoleni-penize: rc=$rc $o"
# počet bez „nejvýš“ a druhy operací reseed, synchronizace, spuštění a běh; mantinel s týmž tvarem a desetinné číslo ne
zmen povoleni-bez-stropu "$BEZ" '## 8. Mantinely a Povolení

- **M1 Brzda.** Reseed 2 za běh, 20 zápisů za den.
- **PV1 Sklik.** Meze: 20 zápisů za den.
- **PV2 Produkční DB.** Reseed produkční DB 7 za běh, nejvýš 3 reseedy za běh.
- **PV3 Synchronizace.** Ruční 4 synchronizace za den, 2 spuštění na řez a 2× za běh.
- **PV4 Noční vlna.** Nejvýš 5 běhů za den.
- **PV5 Útrata.** Strop 100 USD za běh, rozpočet 3,5 za den.'
o=$(vc "$tmp/povoleni-bez-stropu.md"); rc=$?
[ $rc -eq 0 ] && [ "$(printf '%s\n' "$o" | grep -c 'Povolení nese počet zápisů')" = 4 ] && ok || ko "povoleni-bez-stropu-pocet: rc=$rc $o"
printf '%s\n' "$o" | grep -qF '(ř. 55: „20 zápisů za den“)' && printf '%s\n' "$o" | grep -qF '(ř. 56: „7 za běh“, „nejvýš 3 reseedy za běh“)' \
  && printf '%s\n' "$o" | grep -qF '(ř. 57: „4 synchronizace za den“, „2 spuštění na řez“, „2×“)' && printf '%s\n' "$o" | grep -qF '(ř. 58: „Nejvýš 5 běhů za den“)' && ok || ko "povoleni-bez-stropu: $o"
printf '%s\n' "$o" | grep -qE '^(54|59): ' && ko "povoleni-bez-stropu-falesny-poplach (mantinel, měna, desetinné číslo): $o" || ok

# 6b. (1.13.0, A1) řádek Cesta běhu: chybí (chyba), jiné první slovo (chyba), lehká se třemi i dvěma řezy (chyba), lehká nad
# prahem 1 000 ř. (chyba), plná a lehká v pořádku (exit 0), lehká s čekáním na čas (upozornění); a (C) odhad délky běhu
CESTA='- **Cesta běhu:** plná (tři řezy)'
zmen bez-cesty "$CESTA" '- Ostatní.'; vada bez-cesty 'chyba: Provozní poznámky bez řádku „**Cesta běhu:** lehká | plná (<důvody>)“'
o=$(vc "$tmp/bez-cesty.md"); printf '%s' "$o" | grep -q 'finální fáze ~3,5 h (cesta plná) = ~18,0 h' && ok || ko "bez-cesty-odhad-plna: $o"
zmen cesta-slovo "$CESTA" '- **Cesta běhu:** rychlá (jeden řez)'; vada cesta-slovo 'chyba: řádek Cesta běhu: první slovo za dvojtečkou musí být „lehká“ nebo „plná“ (je „rychlá“)'
zmen cesta-mimo "$CESTA" '- Ostatní.'; python3 - "$tmp/cesta-mimo.md" <<'PY2'
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
open(p, "w", encoding="utf-8").write(s.replace("Problém a pro koho.", "Problém a pro koho.\n\n**Cesta běhu:** plná (mimo Provozní poznámky)", 1))
PY2
vada cesta-mimo 'chyba: Provozní poznámky bez řádku „**Cesta běhu:**'
zmen lehka-tri "$CESTA" '- **Cesta běhu:** lehká (omylem)'; vada lehka-tri 'chyba: cesta lehká, ale plán má víc řezů (3): lehká cesta je jen pro běh o jednom řezu, napiš plná'
vada lehka-tri 'chyba: cesta lehká, ale odhad řezu 2 je 4500 ř., práh lehké cesty je 1000 ř.: napiš plná'
# vize o jednom, dvou a čtyřech řezech z téže kostry: jeden_rez <jméno> <cesta> <odhad> [čekání]
plan_vize() { python3 - "$tmp/v.md" "$tmp/$1.md" "$2" "$3" "$4" <<'PY2'
import sys
src, dst, cesta, radky, cekani = sys.argv[1:6]
s = open(src, encoding="utf-8").read()
hlava, _, _ = s.partition("| 1 | Řazení |")
hlava = hlava.replace("- **Cesta běhu:** plná (tři řezy)", cesta, 1).replace("- **Čekání na čas:** žádné", cekani, 1)
tab = []
for i, o in enumerate(radky.split(";"), 1):
    body = "C1; C2; F1.1 až F1.2; F2.1; R1; plocha P1" if i == 1 else "C1"
    tab.append(f"| {i} | Řez {i} | {body} | {o} | hotovo | {'–' if i == 1 else i - 1} | |")
open(dst, "w", encoding="utf-8").write(hlava + "\n".join(tab) + "\n")
PY2
}
ZADNE='- **Čekání na čas:** žádné'
plan_vize lehka-dva '- **Cesta běhu:** lehká (dva malé řezy)' '~400;~300' "$ZADNE"; vada lehka-dva 'chyba: cesta lehká, ale plán má víc řezů (2)'
plan_vize lehka-nad '- **Cesta běhu:** lehká (jeden řez)' '1 500' "$ZADNE"; vada lehka-nad 'chyba: cesta lehká, ale odhad řezu 1 je 1500 ř., práh lehké cesty je 1000 ř.: napiš plná'
plan_vize lehka '- **Cesta běhu:** lehká (jeden řez, bez migrace, mimo kritické cesty, odhad ~800 ř.)' '~800' "$ZADNE"
o=$(vc "$tmp/lehka.md"); rc=$?
[ $rc -eq 0 ] && [ "$o" = 'vize-check: chyb 0, upozornění 0; součet odhadů 800 ř.; odhad délky běhu: řezy ~2,3 h + finální fáze ~0,5 h (cesta lehká) = ~2,8 h; do prvního nasazení ~2,3 h; bez čekání na čas a stání na limitu' ] && ok || ko "lehka: rc=$rc $o"
plan_vize lehka-prah 'Cesta: **Cesta běhu:** Lehká (bez odrážky, velké písmeno, přesně na prahu)' '1 000' "$ZADNE"
o=$(vc "$tmp/lehka-prah.md"); rc=$?; [ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'řezy ~2,5 h + finální fáze ~0,5 h (cesta lehká) = ~3,0 h' && ok || ko "lehka-prah: rc=$rc $o"
plan_vize plna-jeden '- **Cesta běhu:** plná (řez nese migraci)' '~800' "$ZADNE"
o=$(vc "$tmp/plna-jeden.md"); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'řezy ~2,3 h + finální fáze ~3,5 h (cesta plná) = ~5,8 h; do prvního nasazení ~2,3 h; bez čekání na čas a stání na limitu$' && ok || ko "plna-jeden: rc=$rc $o"
# čtyři řezy: pevná část se sečte čtyřikrát (4 × 1,5 h + 2 000 ř.), do prvního nasazení jen první řádek; půlka desetiny nahoru
plan_vize plna-ctyri '- **Cesta běhu:** plná (čtyři řezy)' '~500;~500;~500;~500' "$ZADNE"
o=$(vc "$tmp/plna-ctyri.md"); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'součet odhadů 2000 ř.; odhad délky běhu: řezy ~8,0 h + finální fáze ~3,5 h (cesta plná) = ~11,5 h; do prvního nasazení ~2,0 h;' && ok || ko "plna-ctyri: rc=$rc $o"
plan_vize zaokrouhleni '- **Cesta běhu:** lehká (jeden řez)' '850' "$ZADNE"
o=$(vc "$tmp/zaokrouhleni.md"); printf '%s' "$o" | grep -q 'řezy ~2,4 h + finální fáze ~0,5 h (cesta lehká) = ~2,9 h; do prvního nasazení ~2,4 h' && ok || ko "zaokrouhleni: $o"
plan_vize lehka-cekani '- **Cesta běhu:** lehká (jeden řez)' '~800' '- **Čekání na čas:** 12 h na noční import (rozhodl majitel)'
o=$(vc "$tmp/lehka-cekani.md"); rc=$?
[ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'upozornění: cesta lehká a Čekání na čas není „žádné“' && printf '%s' "$o" | grep -q 'chyb 0, upozornění 1;' && ok || ko "lehka-cekani: rc=$rc $o"
plan_vize plna-cekani '- **Cesta běhu:** plná (čekání na import)' '~800' '- **Čekání na čas:** 12 h na noční import (rozhodl majitel)'
o=$(vc "$tmp/plna-cekani.md"); rc=$?; [ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'chyb 0, upozornění 0;' && ok || ko "plna-cekani: rc=$rc $o"
# dva řádky Cesta běhu s různou hodnotou: setup čte první, lint chce jediný
plan_vize cesta-dvakrat '- **Cesta běhu:** lehká (jeden řez)
- **Cesta běhu:** plná (omylem druhý řádek)' '~800' "$ZADNE"; vada cesta-dvakrat 'chyba: řádek Cesta běhu je ve vizi vícekrát s různou hodnotou'

# 6c. (1.13.0, B2) --udrzba: stálý dokument údržbového běhu docs/udrzba.md má povinné sekce Cíle, Ne-cíle, Mantinely a Povolení
# a Provozní poznámky s řádkem Merge do main po běhu; volitelný řádek Velikost běhu (čitelnost 0 až 5, opravy 0 až 3) v jiném
# tvaru nebo mimo rozsah je chyba; plán, F, Cesta běhu a Čekání na čas se nekontrolují a odhad délky se nevypisuje
vu() { python3 -I "$plugin/scripts/vize-check.py" --udrzba "$1" 2>&1; }
cat > "$tmp/udrzba.md" <<'EOF'
# Údržba projektu

## Cíle

- **C1 Dluh klesá.** Počet otevřených položek s osudem oprava po běhu klesne.
- **C2 Chování se nemění.** Mimo opravené položky se chování aplikace nemění.

## Ne-cíle

- Nová funkce **není** součást údržby.
- Kontrakt API se **nemění**.
- Migrace databáze **není** součást údržby.

## Mantinely a Povolení

### Povolení

- **PV1 Nasazení.** Účel: nasadit opravy dluhu. Hranice: stejné podmínky jako běh funkce.

## Provozní poznámky

- **Merge do main po běhu:** ano
- **Velikost běhu:** čitelnost 2 várky, opravy 1 várka
EOF
zmenu() { python3 - "$tmp/udrzba.md" "$tmp/$1.md" "$2" "$3" <<'PY2'
import sys
src, dst, a, b = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
assert a in s, a
open(dst, "w", encoding="utf-8").write(s.replace(a, b, 1))
PY2
}
vadau() { local o; o=$(vu "$tmp/$1.md"); local rc=$?; [ $rc -eq 1 ] && printf '%s' "$o" | grep -qF -- "$2" && ok || ko "$1: rc=$rc čekáno „${2}“: $o"; }
VEL='- **Velikost běhu:** čitelnost 2 várky, opravy 1 várka'
o=$(vu "$tmp/udrzba.md"); rc=$?
[ $rc -eq 0 ] && [ "$o" = 'vize-check: chyb 0, upozornění 0; údržba: várek čitelnosti nejvýš 2, várek oprav nejvýš 1 (řádek Velikost běhu)' ] && ok || ko "udrzba: rc=$rc $o"
printf '%s' "$o" | grep -q 'odhad délky' && ko "udrzba-bez-odhadu: $o" || ok
o=$(python3 -I "$plugin/scripts/vize-check.py" "$tmp/udrzba.md" --udrzba 2>&1); [ $? -eq 0 ] && ok || ko "udrzba-volba-za-souborem: $o"
zmenu u-bez-velikosti "$VEL" '- Ostatní.'
o=$(vu "$tmp/u-bez-velikosti.md"); rc=$?
[ $rc -eq 0 ] && [ "$o" = 'vize-check: chyb 0, upozornění 0; údržba: várek čitelnosti nejvýš 5, várek oprav nejvýš 3 (výchozí, řádek Velikost běhu chybí)' ] && ok || ko "udrzba-bez-velikosti: rc=$rc $o"
zmenu u-nuly "$VEL" '**Velikost běhu:** Čitelnost 0 várek, opravy 3 várky (jen opravy, rozhodl majitel)'
o=$(vu "$tmp/u-nuly.md"); rc=$?; [ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'várek čitelnosti nejvýš 0, várek oprav nejvýš 3 (řádek Velikost běhu)' && ok || ko "udrzba-nuly: rc=$rc $o"
zmenu u-citelnost-6 "$VEL" '- **Velikost běhu:** čitelnost 6 várek, opravy 1 várka'; vadau u-citelnost-6 '23: chyba: řádek Velikost běhu: čitelnost 6 várek je mimo rozsah 0 až 5'
zmenu u-opravy-4 "$VEL" '- **Velikost běhu:** čitelnost 5 várek, opravy 4 várky'; vadau u-opravy-4 'chyba: řádek Velikost běhu: opravy 4 várek jsou mimo rozsah 0 až 3'
zmenu u-tvar "$VEL" '- **Velikost běhu:** malá'; vadau u-tvar 'chyba: řádek Velikost běhu mimo tvar „**Velikost běhu:** čitelnost <N> várek, opravy <M> várek“'
o=$(vu "$tmp/u-tvar.md"); printf '%s' "$o" | grep -q 'údržba: velikost běhu nejde přečíst$' && ok || ko "udrzba-tvar-souhrn: $o"
zmenu u-poradi "$VEL" '- **Velikost běhu:** opravy 1 várka, čitelnost 2 várky'; vadau u-poradi 'chyba: řádek Velikost běhu mimo tvar'
zmenu u-zaporne "$VEL" '- **Velikost běhu:** čitelnost -1 várek, opravy 1 várka'; vadau u-zaporne 'chyba: řádek Velikost běhu mimo tvar'
zmenu u-bez-merge '- **Merge do main po běhu:** ano' '- Ostatní.'; vadau u-bez-merge 'chyba: Provozní poznámky bez řádku „**Merge do main po běhu:** ano | ne“'
zmenu u-bez-necilu '## Ne-cíle' '## Co neděláme'; vadau u-bez-necilu 'chyba: chybí sekce „Ne-cíle“'
zmenu u-bez-povoleni '## Mantinely a Povolení' '## Pravidla'; vadau u-bez-povoleni 'chyba: chybí sekce „Mantinely a Povolení“'
zmenu u-bez-provozu '## Provozní poznámky' '## Provoz'; vadau u-bez-provozu 'chyba: chybí sekce „Provozní poznámky pro orchestrátora“'
zmenu u-cil-tvar '- **C1 Dluh klesá.** Počet' '- C1: Dluh klesá. Počet'; vadau u-cil-tvar 'chyba: odrážka v Cílech mimo tvar'
zmenu u-necil '- Kontrakt API se **nemění**.' '- Kontrakt API zůstává.'; vadau u-necil 'chyba: Ne-cíl bez tučného záporu'
o=$(vu "$tmp/u-bez-necilu.md"); printf '%s' "$o" | grep -q -e 'Funkční požadavky' -e 'Plán řezů' -e 'Cesta běhu' -e 'Čekání na čas' -e 'Proč' && ko "udrzba-nechce-sekce-vize: $o" || ok
# plán, Funkční požadavky ani řádek Cesta běhu se v údržbovém dokumentu nekontrolují, ani když tam jsou
printf '%s\n' '' '- **Cesta běhu:** rychlá' '' '## Funkční požadavky' '' '- **F9.9 bez oblasti' '' '## Plán řezů' '' '| # | Název |' '|---|---|' '| x | bez odhadu |' >> "$tmp/u-nuly.md"
o=$(vu "$tmp/u-nuly.md"); rc=$?; [ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'chyb 0, upozornění 0; údržba:' && ok || ko "udrzba-plan-se-nekontroluje: rc=$rc $o"
# tentýž dokument bez --udrzba je vize bez povinných sekcí
o=$(vc "$tmp/udrzba.md"); rc=$?; [ $rc -eq 1 ] && printf '%s' "$o" | grep -q 'chyba: chybí sekce „Plán řezů“' && ok || ko "udrzba-jako-vize: rc=$rc $o"
o=$(vu "$tmp/neni.md"); [ $? -eq 2 ] && ok || ko "udrzba-chybi-soubor: $o"
o=$(python3 -I "$plugin/scripts/vize-check.py" --udrzba 2>&1); [ $? -eq 2 ] && ok || ko "udrzba-bez-souboru: $o"

# 6d. řádky Zveřejnění `**Zveřejnění<volitelná značka>:** rovnou | za flag `<jméno>`, zmizet do <datum>` kdekoli ve vizi mimo
# bloky kódu: jiná první slova, „za flag“ bez jména flagu ve zpětných apostrofech nebo bez „zmizet do <datum>“ (RRRR-MM-DD,
# D. M. RRRR) a neplatné datum jsou chyba; vize bez řádku je v pořádku (souhrn se nemění); souhrn nese počet funkcí za flagem
MERGE='- **Merge do main po běhu:** ano'
SOUHRN='vize-check: chyb 0, upozornění 0; součet odhadů 10000 ř.; odhad délky běhu: řezy ~14,5 h + finální fáze ~3,5 h (cesta plná) = ~18,0 h; do prvního nasazení ~4,5 h; bez čekání na čas a stání na limitu'
zmen zver "$MERGE" "$MERGE"'
- **Zveřejnění F1:** rovnou (řazení se jen opravuje)
- **Zveřejnění F2:** za flag `ceska-url`, zmizet do 2027-03-31 (potřebuje ukázku majiteli)'
o=$(vc "$tmp/zver.md"); rc=$?
[ $rc -eq 0 ] && [ "$o" = "$SOUHRN; funkcí za flagem 1, rovnou 1" ] && ok || ko "zverejneni: rc=$rc $o"
# řádek bez značky, bez odrážky a mimo Provozní poznámky; české datum s mezerami i bez; velké písmeno; pokračovací řádek odrážky
zmen zver-tvary '### F2 Česká URL' '### F2 Česká URL

**Zveřejnění:** Za flag `ceska-url`, zmizet do 1. 3. 2027.'
python3 - "$tmp/zver-tvary.md" <<'PY2'
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
s = s.replace("- **Merge do main po běhu:** ano", "- **Merge do main po běhu:** ano\n- **Zveřejnění (Řazení, F1.1 až F1.2):** za flag `razeni-cesky`, protože potřebuje texty od redakce;\n  zmizet do **31.3.2027**\n- **Zveřejnění úklidu:** rovnou", 1)
open(p, "w", encoding="utf-8").write(s)
PY2
o=$(vc "$tmp/zver-tvary.md"); rc=$?
[ $rc -eq 0 ] && [ "$o" = "$SOUHRN; funkcí za flagem 2, rovnou 1" ] && ok || ko "zverejneni-tvary: rc=$rc $o"
zmen zver-rovnou "$MERGE" "$MERGE"'
- **Zveřejnění:** rovnou'
o=$(vc "$tmp/zver-rovnou.md"); rc=$?; [ $rc -eq 0 ] && [ "$o" = "$SOUHRN; funkcí za flagem 0, rovnou 1" ] && ok || ko "zverejneni-jen-rovnou: rc=$rc $o"
# vize bez řádku (projekt bez flagů) a řádek jen v bloku kódu: souhrn beze změny
o=$(vc "$tmp/v.md"); printf '%s' "$o" | grep -q 'za flagem' && ko "zverejneni-bez-radku: $o" || ok
zmen zver-kod '## 6. Technické mantinely' '```
**Zveřejnění:** později
```

## 6. Technické mantinely'
o=$(vc "$tmp/zver-kod.md"); rc=$?; [ $rc -eq 0 ] && [ "$o" = "$SOUHRN" ] && ok || ko "zverejneni-v-bloku-kodu: rc=$rc $o"
# vady: řádek 61 vize je první řádek za Merge do main
zver_vada() { zmen "$1" "$MERGE" "$MERGE"'
'"$2"; vada "$1" "$3"; }
zver_vada zver-slovo '- **Zveřejnění F2:** později, až bude obsah' '61: chyba: řádek Zveřejnění: první slova za dvojtečkou musí být „rovnou“ nebo „za flag“ (je „později, až“)'
zver_vada zver-flagem '- **Zveřejnění:** za flagem `ceska-url`, zmizet do 2027-03-31' 'chyba: řádek Zveřejnění: první slova za dvojtečkou musí být „rovnou“ nebo „za flag“ (je „za flagem“)'
zver_vada zver-prazdny '- **Zveřejnění F2:**' 'chyba: řádek Zveřejnění: první slova za dvojtečkou musí být „rovnou“ nebo „za flag“ (je „“)'
zver_vada zver-bez-flagu '- **Zveřejnění F2:** za flag ceska-url, zmizet do 2027-03-31' '61: chyba: řádek Zveřejnění: „za flag“ bez jména flagu ve zpětných apostrofech (za flag `<jméno flagu>`)'
zver_vada zver-flag-je-datum '- **Zveřejnění F2:** za flag, zmizet do `2027-03-31`' 'chyba: řádek Zveřejnění: „za flag“ bez jména flagu ve zpětných apostrofech'
zver_vada zver-bez-data '- **Zveřejnění F2:** za flag `ceska-url`' '61: chyba: řádek Zveřejnění: „za flag“ bez „zmizet do <datum>“ (datum RRRR-MM-DD nebo D. M. RRRR)'
zver_vada zver-datum-slovy '- **Zveřejnění F2:** za flag `ceska-url`, zmizet do konce března 2027' 'chyba: řádek Zveřejnění: „za flag“ bez „zmizet do <datum>“'
zver_vada zver-datum-kratke '- **Zveřejnění F2:** za flag `ceska-url`, zmizet do 2027-3-1' 'chyba: řádek Zveřejnění: „za flag“ bez „zmizet do <datum>“'
zver_vada zver-datum-neplatne '- **Zveřejnění F2:** za flag `ceska-url`, zmizet do 2027-02-30' 'chyba: řádek Zveřejnění: „zmizet do 2027-02-30“ není platné datum'
zver_vada zver-datum-neplatne-cs '- **Zveřejnění F2:** za flag `ceska-url`, zmizet do 31. 4. 2027' 'chyba: řádek Zveřejnění: „zmizet do 31. 4. 2027“ není platné datum'
zver_vada zver-dvojtecka '- **Zveřejnění F2**: za flag `ceska-url`, zmizet do 2027-03-31' '61: chyba: řádek Zveřejnění mimo tvar „**Zveřejnění<značka>:** rovnou | za flag `<jméno>`, zmizet do <datum>“ (jediná dvojtečka patří na konec tučného štítku, značka ji nenese)'
# značka s dvojtečkou a celý řádek v tučném: chyba tvaru, ne tiché přeskočení
zver_vada zver-znacka-s-dvojteckou '- **Zveřejnění F2: filtr:** za flag `ceska-url`, zmizet do 2027-03-31' '61: chyba: řádek Zveřejnění mimo tvar „**Zveřejnění<značka>:** rovnou'
zver_vada zver-vse-tucne '- **Zveřejnění F2: za flag `ceska-url`, zmizet do 2027-03-31**' '61: chyba: řádek Zveřejnění mimo tvar'
o=$(vc "$tmp/zver-znacka-s-dvojteckou.md"); printf '%s' "$o" | grep -q 'chyb 1, upozornění 0;' && ok || ko "zverejneni-znacka-s-dvojteckou-jedna-chyba: $o"
# tučné Zveřejnění bez dvojtečky je próza, ne štítek
zmen zver-proza 'Problém a pro koho.' 'Problém a pro koho. **Zveřejnění** nové funkce řeší redakce.'
o=$(vc "$tmp/zver-proza.md"); rc=$?; [ $rc -eq 0 ] && [ "$o" = "$SOUHRN" ] && ok || ko "zverejneni-proza-bez-dvojtecky: rc=$rc $o"
# pokračovací řádek končí na řádku, který začíná dalším tučným štítkem: flag a datum se z něj nepřevezmou
zmen zver-stitek-pod "$MERGE" "$MERGE"'

**Zveřejnění F2:** za flag (obsah od redakce)
**Poznámka:** viz `lehka` cesta; zmizet do 2027-01-01'
o=$(vc "$tmp/zver-stitek-pod.md"); rc=$?
[ $rc -eq 1 ] && printf '%s\n' "$o" | grep -q '^62: chyba: řádek Zveřejnění: „za flag“ bez jména flagu' && printf '%s\n' "$o" | grep -q '^62: chyba: řádek Zveřejnění: „za flag“ bez „zmizet do <datum>“' && printf '%s' "$o" | grep -q 'chyb 2, upozornění 0;' && ok || ko "zverejneni-pokracovani-konci-na-stitku: rc=$rc $o"
# „za flag“ bez flagu i bez data jsou dvě chyby téhož řádku; souhrn i u vady nese počet funkcí za flagem
o=$(vc "$tmp/zver-bez-data.md"); printf '%s' "$o" | grep -q 'chyb 1, upozornění 0; .*; funkcí za flagem 1, rovnou 0$' && ok || ko "zverejneni-souhrn-u-vady: $o"
zver_vada zver-holy '- **Zveřejnění:** za flag' 'bez jména flagu'
o=$(vc "$tmp/zver-holy.md"); printf '%s' "$o" | grep -q 'chyb 2, upozornění 0;' && [ "$(printf '%s\n' "$o" | grep -c '^61: chyba: řádek Zveřejnění')" = 2 ] && ok || ko "zverejneni-dve-chyby: $o"
# údržbový dokument funkce nemá: řádky Zveřejnění se v režimu --udrzba nekontrolují
printf '%s\n' '' '- **Zveřejnění:** později' >> "$tmp/udrzba.md"
o=$(vu "$tmp/udrzba.md"); rc=$?; [ $rc -eq 0 ] && ! printf '%s' "$o" | grep -q -e 'Zveřejnění' -e 'za flagem' && ok || ko "zverejneni-udrzba: rc=$rc $o"

# 7. chybějící soubor, nápověda
o=$(vc "$tmp/neni.md"); [ $? -eq 2 ] && ok || ko "chybi-soubor: $o"
o=$(python3 -I "$plugin/scripts/vize-check.py" --help); [ $? -eq 0 ] && printf '%s' "$o" | grep -q 'Odhad řádků' && printf '%s' "$o" | grep -q 'Cesta běhu' && printf '%s' "$o" | grep -q -- 'vize-check.py --udrzba <docs/udrzba.md>' && printf '%s' "$o" | grep -q 'Zveřejnění<volitelná značka>' && ok || ko "help"
o=$(python3 -I "$plugin/scripts/vize-check.py" 2>&1); [ $? -eq 2 ] && ok || ko "bez-argumentu: $o"

echo "vize-check: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
