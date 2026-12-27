#!/usr/bin/env bash
# Testy scripts/odkazy-archivu.py a jeho napojení v orchestrate-setup.sh (archivace předchozí vize). Každý případ
# v dočasném git repu; skutečný projekt se nedotkne. Historie: vize A (rez-01 A), archivace A, vize B (rez-01 B),
# nová vize C. Odkaz z doby A musí vést do archivu A, odkaz z doby B do archivu B (běh sonnet-5-5-a-cache, Surya).
# Migrace se nepřepisují, vzor cesty v regexu se jen ohlásí a trvalý soubor projektu (docs/e2e/pasti.md) zůstává na místě
# i s odkazy na něj (běh strategie-a-pamet, Surya). Testy a fixtury se nepřepisují a přepsaný datový soubor .json se ohlásí
# (1.13.0, E10: archivace přepsala fixtury a brána projektu byla červená od startu běhu).
set -u
. "$(dirname "${BASH_SOURCE[0]}")/../spolecne.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
plugin=$(cd "$here/../.." && pwd)
skript="$plugin/scripts/odkazy-archivu.py"
setup="${SETUP_SKRIPT:-$plugin/scripts/orchestrate-setup.sh}"
pass=0; fail=0
ok() { pass=$((pass + 1)); }
ko() { fail=$((fail + 1)); echo "FAIL: $*"; }
ma() { grep -qF -- "$2" "$1" && ok || ko "$1 nemá: $2"; }
nema() { grep -qF -- "$2" "$1" && ko "$1 nemá mít: $2" || ok; }

repo() {
  r=$(mktemp -d "${TMPDIR:-/tmp}/odkazy-archivu.XXXXXX")
  cd "$r" || exit 1
  git init -q -b main
  git config user.email t@t; git config user.name t; git config commit.gpgsign false
  mkdir -p docs/e2e docs/prd src
  printf '# Běh vize A\n' > docs/handoff.md
  printf 'A rez-01\n' > docs/e2e/rez-01.md
  printf 'A prd\n' > docs/prd/rez-01-a.md
  git add -A; git commit -qm 'vize A: řez 01'
  printf '// viz docs/e2e/rez-01.md\n' > src/a.ts
  printf '// PRD `docs/prd/rez-01-a.md`\n' > src/p.ts
  git add -A; git commit -qm 'vize A: kód'
  mkdir -p docs/archive/A/e2e docs/archive/A/prd
  git mv docs/e2e/rez-01.md docs/archive/A/e2e/rez-01.md
  git mv docs/prd/rez-01-a.md docs/archive/A/prd/rez-01-a.md
  printf '# Běh vize B\n' > docs/handoff.md
  git add -A; git commit -qm 'běh: start vize B (archiv:A)'
  printf 'B rez-01\n' > docs/e2e/rez-01.md
  printf 'B rez-02\n' > docs/e2e/rez-02.md
  printf '// konvence `docs/e2e/rez-01.md` a docs/e2e/rez-02.md\n' > src/b.ts
  printf -- '- [řez 01] viz docs/e2e/rez-01.md\n' > docs/follow-ups.md
  printf 'deník docs/e2e/rez-01.md\n' > docs/journal.md
  printf '// neexistuje docs/e2e/rez-99.md\n' > src/z.ts
  git add -A; git commit -qm 'vize B: řez 01'
  mkdir -p docs/vize/C
  printf '# Vize C\nE2E docs/e2e/rez-01.md\n' > docs/vize/C.md
  printf 'příloha docs/e2e/rez-01.md\n' > docs/vize/C/priloha.md
  git add -A; git commit -qm 'vize: C'
  mkdir -p dist; printf 'docs/e2e/rez-01.md\n' > dist/x.js   # netrackovaný build
}

# 1. samotný skript: cíl podle vize, ve které odkaz vznikl
repo
out=$(python3 -I "$skript" "$r" B docs/vize/C.md); rc=$?
[ "$rc" -eq 0 ] && ok || ko "rc=$rc"
ma src/a.ts 'docs/archive/A/e2e/rez-01.md'
ma src/p.ts '`docs/archive/A/prd/rez-01-a.md`'
ma src/b.ts '`docs/archive/B/e2e/rez-01.md`'
ma src/b.ts 'docs/archive/B/e2e/rez-02.md'
ma docs/follow-ups.md 'docs/archive/B/e2e/rez-01.md'
ma docs/journal.md 'deník docs/e2e/rez-01.md'          # historický dokument v docs/ zůstává
ma docs/vize/C.md 'E2E docs/e2e/rez-01.md'              # nová vize mluví o svém budoucím dokumentu
ma docs/vize/C/priloha.md 'příloha docs/e2e/rez-01.md'
ma dist/x.js 'docs/e2e/rez-01.md'                       # netrackovaný soubor se neprohledává
ma src/z.ts 'docs/e2e/rez-99.md'                        # nevyřešené zůstává
printf '%s\n' "$out" | grep -q 'nevyřešeno: src/z.ts' && ok || ko "chybí nevyřešené src/z.ts: $out"
printf '%s\n' "$out" | grep -q 'přepsáno 5 v 4 souborech' && ok || ko "souhrn: $out"
git diff --cached --name-only | grep -qx 'src/a.ts' && ok || ko "src/a.ts není v indexu"
git diff --cached --name-only | grep -qx 'docs/journal.md' && ko "journal nemá být v indexu" || ok
# druhý běh nic nepřepíše (archivní cesta docs/e2e/ neobsahuje)
out2=$(python3 -I "$skript" "$r" B docs/vize/C.md)
printf '%s\n' "$out2" | grep -q 'přepsáno 0 v 0 souborech' && ok || ko "druhý běh přepisoval: $out2"
cd /; rm -rf "$r"

# 2. bez odkazů a se špatnými argumenty
r=$(mktemp -d "${TMPDIR:-/tmp}/odkazy-archivu.XXXXXX"); cd "$r"; git init -q -b main
out=$(python3 -I "$skript" "$r" B docs/vize/C.md); [ "$out" = "odkazy na archiv: žádné" ] && ok || ko "prázdné repo: $out"
python3 -I "$skript" "$r" 2>/dev/null; [ $? -eq 2 ] && ok || ko "bez argumentů nemá rc 2"
cd /; rm -rf "$r"

# 3. migrace, test, vzor cesty v regexu a trvalý soubor: migrace i test beze změny a mimo index, regex jen ohlášen, odkaz na
# trvalý soubor zůstává a ostatní odkazy téhož řádku se přepíšou
dalsi_soubory() {
  mkdir -p db/migrations src/migrations
  printf -- '-- viz docs/e2e/rez-01.md\n' > db/migrations/0002_b.sql
  printf '// viz docs/e2e/rez-02.md a docs/e2e/rez-01.md\n' > src/migrations/003-b.ts
  printf -- '-- seed podle docs/e2e/rez-02.md\n' > src/seed.SQL
  printf '%s\n' 'const jeSonda = (s) => /`docs\/e2e\/[^`]+\.md`/.test(s);' 'jeSonda("`docs/e2e/rez-02.md`");' > src/sonda.test.ts
  printf '# Pasti projektu\n' > docs/e2e/pasti.md
  printf '// pasti docs/e2e/pasti.md, scénář docs/e2e/rez-02.md\n' > src/c.ts
  printf -- '- [řez 02] past zapsat do docs/e2e/pasti.md\n' >> docs/follow-ups.md
  git add db src docs; git commit -qm 'vize B: řez 02'   # dist/ zůstává netrackovaný
}
repo; dalsi_soubory
out=$(python3 -I "$skript" "$r" B docs/vize/C.md docs/e2e/pasti.md); rc=$?
[ "$rc" -eq 0 ] && ok || ko "rc=$rc"
printf '%s\n' "$out" | grep -q 'přepsáno 6 v 5 souborech, nevyřešeno 1, migrace beze změny 3, testy a fixtury beze změny 1$' && ok || ko "souhrn s migracemi: $out"
ma db/migrations/0002_b.sql '-- viz docs/e2e/rez-01.md'
ma src/migrations/003-b.ts '// viz docs/e2e/rez-02.md a docs/e2e/rez-01.md'
ma src/seed.SQL 'podle docs/e2e/rez-02.md'
for m in 'db/migrations/0002_b.sql (odkazů: 1)' 'src/migrations/003-b.ts (odkazů: 2)' 'src/seed.SQL (odkazů: 1)'; do
  printf '%s\n' "$out" | grep -qF "  nepřepsáno (migrace): $m" && ok || ko "chybí nepřepsáno (migrace): $m v: $out"
done
git diff --cached --name-only | grep -qE 'migrations|seed' && ko "migrace nemá být v indexu: $(git diff --cached --name-only)" || ok
ma src/sonda.test.ts '/`docs\/e2e\/[^`]+\.md`/'                 # regex zůstal
ma src/sonda.test.ts 'jeSonda("`docs/e2e/rez-02.md`")'             # literál v testu zůstal (E10)
printf '%s\n' "$out" | grep -qxF '  nepřepsáno (test nebo fixtura): src/sonda.test.ts (odkazů: 1)' && ok || ko "chybí nepřepsáno (test): $out"
git diff --cached --name-only | grep -q 'sonda' && ko "test nemá být v indexu: $(git diff --cached --name-only)" || ok
printf '%s\n' "$out" | grep -qxF '  pozor: vzor cesty v regexu, přepis ho nezmění: src/sonda.test.ts:1' && ok || ko "chybí pozor na regex: $out"
[ "$(printf '%s\n' "$out" | grep -c 'pozor:')" = 1 ] && ok || ko "pozor má být jeden: $out"
ma src/c.ts '// pasti docs/e2e/pasti.md, scénář docs/archive/B/e2e/rez-02.md'
ma docs/follow-ups.md 'past zapsat do docs/e2e/pasti.md'
printf '%s\n' "$out" | grep -q 'pasti' && ko "trvalý soubor nemá být ve výpisu: $out" || ok
# druhý běh nic nepřepíše, takže regex nehlásí; migrace vypíše dál
out2=$(python3 -I "$skript" "$r" B docs/vize/C.md docs/e2e/pasti.md)
printf '%s\n' "$out2" | grep -q 'přepsáno 0 v 0 souborech, nevyřešeno 1, migrace beze změny 3, testy a fixtury beze změny 1$' && ok || ko "druhý běh s migracemi: $out2"
printf '%s\n' "$out2" | grep -q 'pozor:' && ko "druhý běh hlásí regex: $out2" || ok
cd /; rm -rf "$r"
# bez seznamu trvalých souborů by odkaz na pasti šel do archivu: seznam nese setup (TRVALE_SOUBORY), ne skript
repo; dalsi_soubory
python3 -I "$skript" "$r" B docs/vize/C.md > /dev/null
ma src/c.ts '// pasti docs/archive/B/e2e/pasti.md'
cd /; rm -rf "$r"

# 3b. (1.13.0, E10) test, fixtura, JSON a obyčejný zdroják: soubor *.test.* a *.spec.* a soubor pod fixtures, __fixtures__
# a __snapshots__ zůstane beze změny a mimo index s řádkem „nepřepsáno (test nebo fixtura)“; datový .json mimo fixtury se
# přepíše s řádkem „pozor: přepsán datový soubor“; obyčejný zdroják se přepíše bez řádku pozor
testy_a_data() {
  mkdir -p src/__snapshots__ src/__fixtures__ tests/fixtures/vstup data src/fixtures-popis
  printf 'it("cte scenar", () => expect(cti("docs/e2e/rez-01.md")).toBe(1));\n' > src/cteni.spec.tsx
  printf 'exports[`odkaz 1`] = `viz docs/e2e/rez-02.md`;\n' > src/__snapshots__/odkaz.test.ts.snap
  printf '{"scenar": "docs/e2e/rez-01.md", "prd": "docs/prd/rez-01-a.md"}\n' > src/__fixtures__/vstup.json
  printf 'vstup parseru: docs/e2e/rez-02.md\n' > tests/fixtures/vstup/odkaz.md
  printf '{\n  "scenare": ["docs/e2e/rez-01.md", "docs/e2e/rez-02.md"],\n  "jiny": "docs/e2e/rez-02.md"\n}\n' > data/odkazy.json
  printf '// popis fixtur: docs/e2e/rez-02.md\n' > src/fixtures-popis/a.ts   # adresář se jen podobně jmenuje: obyčejný zdroják
  printf '// spec řezu docs/e2e/rez-01.md\n' > src/spec.ts                    # jméno bez .spec. uprostřed: obyčejný zdroják
  git add src tests data; git commit -qm 'vize B: testy a data'
}
repo; testy_a_data
out=$(python3 -I "$skript" "$r" B docs/vize/C.md); rc=$?
[ "$rc" -eq 0 ] && ok || ko "rc=$rc"
printf '%s\n' "$out" | grep -q 'přepsáno 10 v 7 souborech, nevyřešeno 1, testy a fixtury beze změny 4$' && ok || ko "souhrn s testy: $out"
ma src/cteni.spec.tsx 'cti("docs/e2e/rez-01.md")'
ma src/__snapshots__/odkaz.test.ts.snap 'viz docs/e2e/rez-02.md'
ma src/__fixtures__/vstup.json '"scenar": "docs/e2e/rez-01.md", "prd": "docs/prd/rez-01-a.md"'
ma tests/fixtures/vstup/odkaz.md 'vstup parseru: docs/e2e/rez-02.md'
for t in 'src/__fixtures__/vstup.json (odkazů: 2)' 'src/__snapshots__/odkaz.test.ts.snap (odkazů: 1)' 'src/cteni.spec.tsx (odkazů: 1)' 'tests/fixtures/vstup/odkaz.md (odkazů: 1)'; do
  printf '%s\n' "$out" | grep -qxF "  nepřepsáno (test nebo fixtura): $t" && ok || ko "chybí nepřepsáno (test nebo fixtura): $t v: $out"
done
git diff --cached --name-only | grep -qE 'spec\.tsx|__snapshots__|__fixtures__|tests/fixtures' && ko "test nebo fixtura nemá být v indexu: $(git diff --cached --name-only)" || ok
ma data/odkazy.json '"scenare": ["docs/archive/B/e2e/rez-01.md", "docs/archive/B/e2e/rez-02.md"]'
ma data/odkazy.json '"jiny": "docs/archive/B/e2e/rez-02.md"'
printf '%s\n' "$out" | grep -qxF '  pozor: přepsán datový soubor data/odkazy.json (odkazů: 3)' && ok || ko "chybí pozor na datový soubor: $out"
[ "$(printf '%s\n' "$out" | grep -c 'pozor:')" = 1 ] && ok || ko "pozor má být jeden (jen datový soubor): $out"
ma src/fixtures-popis/a.ts '// popis fixtur: docs/archive/B/e2e/rez-02.md'
ma src/spec.ts '// spec řezu docs/archive/B/e2e/rez-01.md'
ma src/b.ts '`docs/archive/B/e2e/rez-01.md`'
git diff --cached --name-only | grep -qx 'data/odkazy.json' && ok || ko "datový soubor není v indexu"
# druhý běh: nic k přepsání, testy a fixtury vypíše dál, pozor na datový soubor už ne
out2=$(python3 -I "$skript" "$r" B docs/vize/C.md)
printf '%s\n' "$out2" | grep -q 'přepsáno 0 v 0 souborech, nevyřešeno 1, testy a fixtury beze změny 4$' && ok || ko "druhý běh s testy: $out2"
printf '%s\n' "$out2" | grep -q 'pozor:' && ko "druhý běh hlásí pozor: $out2" || ok
cd /; rm -rf "$r"
# jen test s odkazem (nic k přepsání): výpis není „žádné“, test jmenuje
r=$(mktemp -d "${TMPDIR:-/tmp}/odkazy-archivu.XXXXXX"); cd "$r"; git init -q -b main
git config user.email t@t; git config user.name t; git config commit.gpgsign false
mkdir -p src docs/e2e; printf 'A\n' > docs/e2e/rez-01.md; printf 'expect("docs/e2e/rez-01.md")\n' > src/a.test.ts
git add -A; git commit -qm 'vize A'
out=$(python3 -I "$skript" "$r" A docs/vize/C.md)
printf '%s\n' "$out" | sed -n 1p | grep -qx 'odkazy na archiv: přepsáno 0 v 0 souborech, testy a fixtury beze změny 1' && printf '%s\n' "$out" | grep -qxF '  nepřepsáno (test nebo fixtura): src/a.test.ts (odkazů: 1)' && ok || ko "jen test: $out"
ma src/a.test.ts 'expect("docs/e2e/rez-01.md")'
cd /; rm -rf "$r"

# 4. celý setup: archivace B s přepsanými odkazy projde jedním commitem; trvalý soubor zůstává a odkaz na něj taky
repo; dalsi_soubory
printf '# Vize C\n\n## Plán řezů\n\n| # | název | body vize | definice hotového | závislosti | poznámka |\n|---|---|---|---|---|---|\n| 01 | první | C1 | funguje | – | – |\n' > docs/vize/C.md
mkdir -p docs/prd; printf -- '---\nvize: docs/vize/B.md\n---\n# PRD B\n' > docs/prd/rez-01-b.md
git add -A; git commit -qm 'vize: C (plán)'
printf '{"session_id":"test-sid"}\n' > docs/.orchestrator-session
printf '{"session_id":"stara","slug":"B"}\n' > docs/.orchestrator-run
log=$(mktemp); HOME="$r/home" bash "$setup" docs/vize/C.md > "$log" 2>&1; rc=$?
[ "$rc" -eq 0 ] && ok || { ko "setup rc=$rc"; sed -n '1,30p' "$log"; }
ma "$log" 'odkazy na archiv: přepsáno'
ma src/b.ts '`docs/archive/B/e2e/rez-01.md`'
ma src/a.ts 'docs/archive/A/e2e/rez-01.md'
[ -f docs/archive/B/e2e/rez-01.md ] && ok || ko "archiv B nevznikl"
[ -z "$(git status --porcelain -- src docs/archive docs/e2e)" ] && ok || ko "necommitnuto: $(git status --porcelain | head -5)"
git log -1 --format=%s | grep -q 'start vize C' && ok || ko "poslední commit: $(git log -1 --format=%s)"
git show --stat HEAD | grep -q 'src/b.ts' && ok || ko "odkazy nejsou v commitu setupu"
[ -f docs/e2e/pasti.md ] && [ ! -e docs/archive/B/e2e/pasti.md ] && [ -f docs/archive/B/e2e/rez-02.md ] && ok || ko "trvalý soubor: $(ls docs/e2e docs/archive/B/e2e 2>&1)"
ma src/c.ts '// pasti docs/e2e/pasti.md, scénář docs/archive/B/e2e/rez-02.md'
ma db/migrations/0002_b.sql '-- viz docs/e2e/rez-01.md'
ma "$log" 'nepřepsáno (migrace): db/migrations/0002_b.sql (odkazů: 1)'
ma "$log" 'pozor: vzor cesty v regexu, přepis ho nezmění: src/sonda.test.ts:1'
ma "$log" 'nepřepsáno (test nebo fixtura): src/sonda.test.ts (odkazů: 1)'
ma src/sonda.test.ts 'jeSonda("`docs/e2e/rez-02.md`")'
rm -f "$log"; cd /; rm -rf "$r"

echo "odkazy-archivu: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
