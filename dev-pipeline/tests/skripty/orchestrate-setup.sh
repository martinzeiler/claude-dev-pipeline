#!/usr/bin/env bash
# Testy commitu v scripts/orchestrate-setup.sh nad dočasným repem s pre-commit hookem: jedno opakování, když výstup hooku nese
# jako selhání jen Test timed out, jinak hned chyba s hotovou zprávou commitu (pod set -u, past $zprava před ne-ASCII).
# Dál poslední řádek stdout „hotovo: rc=<kód>“, stav po selhaném commitu (soubor identity, handoff „zastaveno: setup“)
# a navázání po ručním commitu, razítko cronu docs/.cron-od, trvalé soubory projektu při archivaci a příznak běžícího
# setupu v adresáři gitu (Stop hook podle něj pouští konec tahu): během commitu existuje, po konci nezůstane.
# Dál marker (start_commit, identita pro hlídač limitu, cesta běhu, převzetí z jiné session), čistý strom se
# settings.local.json a údržbový běh (--udrzba) včetně druhé strany: args-bloku.py kolecko a zprava.py nad jeho stavem.
# Spusť: bash dev-pipeline/tests/skripty/orchestrate-setup.sh
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../spolecne.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); plugin=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/orchestrate-setup-test.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home" "$tmp/cfg"
pass=0; fail=0
ok() { pass=$((pass+1)); }; ko() { fail=$((fail+1)); echo "FAIL $*"; }

novy_repo() { # jméno; hook N-tého běhu vypíše $h/vystup-N a skončí 1, bez souboru projde
  r="$tmp/$1"; h="$tmp/$1-hook"; mkdir -p "$r/docs/vize" "$h"
  git -C "$r" init -q; git -C "$r" config user.name t; git -C "$r" config user.email t@t
  echo x > "$r/README.md"; git -C "$r" add -A; git -C "$r" commit -q -m start
  printf '# Vize\n\n## Plán řezů\n\n| # | název | stav |\n|---|---|---|\n| 01 | první | |\n' > "$r/docs/vize/v.md"
  jq -n '{session_id:"sess-setup"}' > "$r/docs/.orchestrator-session"
  cat > "$r/.git/hooks/pre-commit" <<HOOK
#!/bin/sh
n=\$((\$(cat "$h/n" 2>/dev/null || echo 0) + 1)); echo \$n > "$h/n"
[ -f "$r/.git/dev-pipeline-setup-bezi" ] && echo \$n >> "$h/priznak"
[ -f "$h/vystup-\$n" ] || exit 0
cat "$h/vystup-\$n"; exit 1
HOOK
  chmod +x "$r/.git/hooks/pre-commit"
}
setup() { o=$(cd "$r" && HOME="$tmp/home" CLAUDE_CONFIG_DIR="$tmp/cfg" bash "$plugin/scripts/orchestrate-setup.sh" "${1:-docs/vize/v.md}" 2>&1); rc=$?; }
# jen stdout: poslední řádek nese kód i bez stderr (hlášku chyby nese stderr)
setup_stdout() { o=$(cd "$r" && HOME="$tmp/home" CLAUDE_CONFIG_DIR="$tmp/cfg" bash "$plugin/scripts/orchestrate-setup.sh" "${1:-docs/vize/v.md}" 2>/dev/null); rc=$?; }
posledni() { printf '%s\n' "$o" | tail -1; }
stav() { grep -m1 '^stav běhu:' "$r/docs/handoff.md"; }
behu() { cat "$h/n" 2>/dev/null; }
zprava() { git -C "$r" log -1 --format=%s; }
TIMEOUT=' FAIL  src/a.test.ts > stráž > drží hranici
Error: Test timed out in 5000ms.
If this is a long-running test, pass a timeout value as the last argument or configure it globally with "testTimeout".
   × stráž > drží hranici 5003ms
     → Test timed out in 5000ms.
 Test Files  1 failed | 105 passed (106)
      Tests  1 failed | 900 passed (901)
ELIFECYCLE  Test failed.
ERR_PNPM_RECURSIVE_RUN_FIRST_FAIL  @x/api@1.0.0 test: `vitest run`
husky - pre-commit script failed (code 1)'

# jen timeout, napodruhé zelená: jeden commit, hláška bez „zátěže stroje“
novy_repo jednou; printf '%s\n' "$TIMEOUT" > "$h/vystup-1"; setup
[ $rc -eq 0 ] && [ "$(behu)" = 2 ] && [ "$(zprava)" = 'běh: start vize v (gitignore vize)' ] && ok || ko "jednou: rc=$rc behu=$(behu) $(zprava) $o"
printf '%s' "$o" | grep -qF 'timeout v plné suitě, přeměř' && ok || ko "jednou-hlaska: $o"
printf '%s' "$o" | grep -q 'zátěž' && ko "jednou-zatez: $o" || ok
printf '%s' "$o" | grep -qF 'Test timed out in 5000ms' && ok || ko "jednou-vystup-hooku: $o"

# jen timeout dvakrát: dvakrát a dost, chyba nese hlášku a celou zprávu commitu (set -u, ${zprava})
novy_repo dvakrat; printf '%s\n' "$TIMEOUT" > "$h/vystup-1"; printf '%s\n' "$TIMEOUT" > "$h/vystup-2"; printf '%s\n' "$TIMEOUT" > "$h/vystup-3"; setup
[ $rc -eq 2 ] && [ "$(behu)" = 2 ] && [ "$(zprava)" = start ] && ok || ko "dvakrat: rc=$rc behu=$(behu) $(zprava) $o"
printf '%s' "$o" | grep -qF 'orchestrate-setup: timeout v plné suitě, přeměř; opakovaný commit spadl taky. commit selhal' && ok || ko "dvakrat-hlaska: $o"
printf '%s' "$o" | grep -qF 'přidej opravené soubory do indexu (git add <soubory>) a commitni na pozadí zprávou „běh: start vize v (gitignore vize)“' && ok || ko "dvakrat-zprava: $o"
printf '%s' "$o" | grep -q 'unbound variable' && ko "dvakrat-unbound: $o" || ok

# asertace vedle timeoutu: bez opakování, bez hlášky o timeoutu
novy_repo asertace; printf '%s\n FAIL  src/b.test.ts > počty\nAssertionError: expected 1 to be 2 // Object.is equality\n' "$TIMEOUT" > "$h/vystup-1"; setup
[ $rc -eq 2 ] && [ "$(behu)" = 1 ] && ok || ko "asertace: rc=$rc behu=$(behu) $o"
printf '%s' "$o" | grep -q 'přeměř' && ko "asertace-hlaska: $o" || ok
# jiná chyba vedle timeoutu
novy_repo jina; printf '%s\n FAIL  src/b.test.ts [ src/b.test.ts ]\nError: Cannot find module x\n' "$TIMEOUT" > "$h/vystup-1"; setup
[ $rc -eq 2 ] && [ "$(behu)" = 1 ] && ok || ko "jina-chyba: rc=$rc behu=$(behu) $o"
# FAIL bez důvodu navíc (runner tiskne jen jméno testu): víc FAIL než timeoutů se neopakuje
novy_repo fail-navic; printf ' FAIL a\n FAIL b\nError: Test timed out in 5000ms.\n' > "$h/vystup-1"; setup
[ $rc -eq 2 ] && [ "$(behu)" = 1 ] && ok || ko "fail-navic: rc=$rc behu=$(behu) $o"
# chyba typecheck vedle timeoutu
novy_repo tsc; printf 'src/a.ts(1,2): error TS2345: x\nError: Test timed out in 5000ms.\n' > "$h/vystup-1"; setup
[ $rc -eq 2 ] && [ "$(behu)" = 1 ] && ok || ko "tsc: rc=$rc behu=$(behu) $o"
# bez timeoutu: bez opakování, chyba s celou zprávou
novy_repo bez; printf 'husky - pre-commit script failed (code 1)\n' > "$h/vystup-1"; setup
[ $rc -eq 2 ] && [ "$(behu)" = 1 ] && printf '%s' "$o" | grep -qF 'orchestrate-setup: commit selhal' && printf '%s' "$o" | grep -qF 'zprávou „běh: start vize v' && ok || ko "bez-timeoutu: rc=$rc behu=$(behu) $o"
# napodruhé jiné selhání: žádné třetí, chyba bez hlášky o timeoutu
novy_repo druhy-jiny; printf '%s\n' "$TIMEOUT" > "$h/vystup-1"; printf 'AssertionError: x\n' > "$h/vystup-2"; setup
[ $rc -eq 2 ] && [ "$(behu)" = 2 ] && printf '%s' "$o" | grep -qF 'orchestrate-setup: commit selhal' && ok || ko "druhy-jiny: rc=$rc behu=$(behu) $o"
# zelený hook: běží jednou, žádná hláška
novy_repo zeleny; setup
[ $rc -eq 0 ] && [ "$(behu)" = 1 ] && printf '%s' "$o" | grep -qF 'commit: běh: start vize v' && ok || ko "zeleny: rc=$rc behu=$(behu) $o"
printf '%s' "$o" | grep -q 'přeměř' && ko "zeleny-hlaska: $o" || ok

# poslední řádek stdout je vždy „hotovo: rc=<kód>“: úspěch, die před commitem i po něm, vize bez plánu (kód 3)
[ "$(posledni)" = 'hotovo: rc=0' ] && [ "$(printf '%s\n' "$o" | grep -c '^hotovo: rc=')" = 1 ] && ok || ko "hotovo-rc0: $(posledni)"
[ "$(cat "$h/priznak" 2>/dev/null)" = 1 ] && [ ! -e "$r/.git/dev-pipeline-setup-bezi" ] && ok || ko "priznak-po-uspechu: při commitu $(cat "$h/priznak" 2>/dev/null), po konci $(ls "$r/.git" | grep setup)"
[ ! -e "$r/docs/.orchestrator-session" ] && ok || ko "identita-po-uspechu: soubor identity zůstal"
novy_repo bez-identity; rm "$r/docs/.orchestrator-session"; setup_stdout
[ $rc -eq 2 ] && [ "$o" = 'hotovo: rc=2' ] && [ ! -e "$r/.git/dev-pipeline-setup-bezi" ] && ok || ko "hotovo-rc2-die: rc=$rc $o"
novy_repo bez-planu; printf '# Vize\n\n## Cíle\n\ntext\n' > "$r/docs/vize/v.md"; setup_stdout
[ $rc -eq 3 ] && [ "$(posledni)" = 'hotovo: rc=3' ] && ok || ko "hotovo-rc3: rc=$rc $(posledni)"
novy_repo spatna-vize; setup_stdout docs/vize/neni.md
[ $rc -eq 2 ] && [ "$o" = 'hotovo: rc=2' ] && ok || ko "hotovo-rc2-vize: rc=$rc $o"

# selhaný commit: kód 2 na posledním řádku, soubor identity zůstává, handoff nese zastaveno (Stop hook konec tahu pustí),
# index čeká na ruční commit; po něm setup naváže bez zásahu do stavových souborů a stav vrátí
novy_repo selhany; printf 'AssertionError: expected false to be true\n' > "$h/vystup-1"; setup
[ $rc -eq 2 ] && [ "$(posledni)" = 'hotovo: rc=2' ] && ok || ko "selhany-rc: rc=$rc $(posledni)"
[ "$(cat "$h/priznak" 2>/dev/null)" = 1 ] && [ ! -e "$r/.git/dev-pipeline-setup-bezi" ] && ok || ko "priznak-po-selhani: při commitu $(cat "$h/priznak" 2>/dev/null), po konci $(ls "$r/.git" | grep setup)"
[ "$(jq -r .session_id "$r/docs/.orchestrator-session" 2>/dev/null)" = sess-setup ] && ok || ko "selhany-identita: soubor identity po selhaném commitu chybí"
[ "$(stav)" = 'stav běhu: zastaveno: setup, commit archivace selhal v pre-commit bráně' ] && ok || ko "selhany-handoff: $(stav)"
printf '%s' "$o" | grep -qF 'dej ho opravit agentovi dev-pipeline:fix s výstupem brány; jinou příčinu řekni uživateli a skonči. Po opravě přidej opravené soubory do indexu (git add <soubory>) a commitni na pozadí zprávou „běh: start vize v (gitignore vize)“, pak spusť setup znovu: vizi naváže a stav vrátí.' && ok || ko "selhany-hlaska: $o"
[ "$(git -C "$r" show :docs/handoff.md | grep -m1 '^stav běhu:')" = 'stav běhu: čeká: výběr prvního řezu' ] && ok || ko "selhany-index: zastaveno nemá jít do indexu"
printf 'x\n' > "$h/vystup-3"   # kdyby navázání commitovalo, hook by ho shodil: po ručním commitu není co commitovat
git -C "$r" commit -q -m 'běh: start vize v (gitignore vize)' && setup
[ $rc -eq 0 ] && [ "$(posledni)" = 'hotovo: rc=0' ] && printf '%s' "$o" | grep -qF 'navázání: v projektu je stav téže vize (v)' && ok || ko "selhany-navazani: rc=$rc $o"
[ "$(stav)" = 'stav běhu: čeká: výběr prvního řezu' ] && printf '%s' "$o" | grep -qF 'handoff: stav běhu vrácen po selhaném commitu setupu (čeká: výběr prvního řezu)' && ok || ko "selhany-navazani-stav: $(stav) $o"
[ -z "$(git -C "$r" status --porcelain)" ] && [ "$(behu)" = 2 ] && [ ! -e "$r/docs/.orchestrator-session" ] && ok || ko "selhany-navazani-strom: behu=$(behu) $(git -C "$r" status --porcelain)"
# postup z hlášky: oprava mimo docs/ v pracovním stromu, git add opravených souborů, commit, nové spuštění setupu naváže
novy_repo selhany-oprava; printf 'AssertionError: expected false to be true\n' > "$h/vystup-1"; setup
echo opraveno > "$r/README.md"; git -C "$r" add README.md && git -C "$r" commit -q -m 'běh: start vize v (gitignore vize)' && setup
[ $rc -eq 0 ] && [ "$(stav)" = 'stav běhu: čeká: výběr prvního řezu' ] && [ -z "$(git -C "$r" status --porcelain)" ] && [ "$(git -C "$r" show HEAD:README.md)" = opraveno ] && ok || ko "selhany-oprava-navazani: rc=$rc $(stav) $(git -C "$r" status --porcelain) $o"
[ ! -e "$r/.git/dev-pipeline-setup-bezi" ] && ok || ko "selhany-oprava-priznak: příznak zůstal"
# selhaný commit navázání: původní stav (s id běhu Workflow a podtržítky) přežije v závorce a navázání ho vrátí
novy_repo selhany-navazani; setup; nova_session() { jq -n --arg s "$1" '{session_id:$s}' > "$r/docs/.orchestrator-session"; }
PUV='běží workflow blok-stavby řez 01 (wf_1a2b_3c-4d)'
sed -i '' "s/^stav běhu:.*/**Stav běhu:** $PUV/" "$r/docs/handoff.md"; nova_session sess-2; printf 'AssertionError: x\n' > "$h/vystup-2"; setup
[ $rc -eq 2 ] && [ "$(grep -m1 -i 'stav běhu' "$r/docs/handoff.md")" = "stav běhu: zastaveno: setup, commit navázání selhal v pre-commit bráně (předtím: $PUV)" ] && ok || ko "selhany-navazani-handoff: rc=$rc $(grep -m1 -i 'stav běhu' "$r/docs/handoff.md")"
git -C "$r" commit -q -m 'běh: navázání vize v (dokumenty běhu)' && setup
[ $rc -eq 0 ] && [ "$(stav)" = "stav běhu: $PUV" ] && [ -z "$(git -C "$r" status --porcelain)" ] && ok || ko "selhany-navazani-vraceno: rc=$rc $(stav) $(git -C "$r" status --porcelain) $o"

# razítko cronu docs/.cron-od: gitignorované, rozpracovaný strom nedělá a setup staré maže (nový i navázání)
novy_repo cron; echo 1700000000 > "$r/docs/.cron-od"; setup
[ $rc -eq 0 ] && [ ! -e "$r/docs/.cron-od" ] && grep -qxF 'docs/.cron-od' "$r/.gitignore" && ok || ko "cron-novy: rc=$rc $(ls -a "$r/docs") $o"
nova_session sess-2; date +%s > "$r/docs/.cron-od"; setup
[ $rc -eq 0 ] && [ ! -e "$r/docs/.cron-od" ] && [ -z "$(git -C "$r" status --porcelain)" ] && ok || ko "cron-navazani: rc=$rc $(git -C "$r" status --porcelain) $o"

# trvalé soubory projektu (docs/e2e/pasti.md) se s předchozí vizí nearchivují; ostatní dokumenty ano
novy_repo trvale; setup
printf '# Vize w\n\n## Plán řezů\n\n| # | název | stav |\n|---|---|---|\n| 01 | první | |\n' > "$r/docs/vize/w.md"
printf '# Pasti projektu\n\n- past jedna\n' > "$r/docs/e2e/pasti.md"; echo '# E2E 01' > "$r/docs/e2e/rez-01.md"; echo '# PRD 01' > "$r/docs/prd/rez-01-x.md"
printf '%s\n' '- ~~[řez 01 · api] [oprava] první řádek' '  prostřední' '  poslední~~ VYŘEŠENO 2026-12-01: řez 02' '- [řez 01 · web] [oprava] otevřená' >> "$r/docs/follow-ups.md"
git -C "$r" add -A; git -C "$r" commit -q -m 'vize v: řez 01, vize w'; nova_session sess-3; setup docs/vize/w.md
[ $rc -eq 0 ] && printf '%s' "$o" | grep -qF 'archiv: v → docs/archive/v' && ok || ko "trvale-archiv: rc=$rc $o"
[ "$(cat "$r/docs/e2e/pasti.md" 2>/dev/null)" = "$(printf '# Pasti projektu\n\n- past jedna')" ] && [ ! -e "$r/docs/archive/v/e2e/pasti.md" ] && ok || ko "trvale-pasti: $(ls "$r/docs/e2e" "$r/docs/archive/v/e2e" 2>&1)"
[ -f "$r/docs/archive/v/e2e/rez-01.md" ] && [ ! -e "$r/docs/e2e/rez-01.md" ] && [ -f "$r/docs/archive/v/prd/rez-01-x.md" ] && [ -z "$(git -C "$r" status --porcelain)" ] && ok || ko "trvale-ostatni: $(git -C "$r" status --porcelain) $(ls "$r/docs/e2e")"
# uzavřená položka follow-ups na víc řádků jde do archivu celá
o=$(cat "$r/docs/archive/v/follow-ups-uzavrene.md" 2>&1)
[ "$(printf '%s\n' "$o" | wc -l | tr -d ' ')" = 3 ] && printf '%s' "$o" | grep -q 'prostřední' && ! grep -q 'prostřední' "$r/docs/follow-ups.md" && grep -q 'otevřená' "$r/docs/follow-ups.md" && ok || ko "archiv-uzavrene: $o"
# v docs/e2e zůstal jen trvalý soubor: další vize kvůli němu nezakládá prázdný archiv e2e
printf '# Vize z\n\n## Plán řezů\n\n| # | název | stav |\n|---|---|---|\n| 01 | první | |\n' > "$r/docs/vize/z.md"
git -C "$r" add -A; git -C "$r" commit -q -m 'vize z'; nova_session sess-4; setup docs/vize/z.md
[ $rc -eq 0 ] && [ -f "$r/docs/e2e/pasti.md" ] && [ ! -e "$r/docs/archive/w/e2e" ] && [ -f "$r/docs/archive/w/handoff.md" ] && ok || ko "trvale-jen-pasti: rc=$rc $(ls "$r/docs/archive/w" 2>&1) $o"

# navázání na tutéž vizi v nové session: rozpracované docs/ projdou a přibalí je commit navázání; kód mimo docs/ ne
rozpracuj_docs() { echo "- řez 01 uzavřen" >> "$r/docs/journal.md"; echo "# PRD 02" > "$r/docs/prd/rez-02-žluťoučký.md"; echo "# E2E" > "$r/docs/e2e/rez-02.md"; }
novy_repo navazani; setup; nova_session sess-2; rozpracuj_docs; setup
[ $rc -eq 0 ] && printf '%s' "$o" | grep -qF 'navázání: v projektu je stav téže vize (v)' && [ "$(zprava)" = 'běh: navázání vize v (dokumenty běhu)' ] && ok || ko "navazani-docs: rc=$rc $(zprava) $o"
[ -z "$(git -C "$r" status --porcelain -- docs/)" ] && git -C "$r" show --name-only --format= HEAD | grep -q 'rez-02' && grep -q '^session: sess-2' "$r/docs/handoff.md" && ok || ko "navazani-docs-strom: $(git -C "$r" status --porcelain) $(git -C "$r" show --name-only --format= HEAD)"
novy_repo navazani-kod; setup; nova_session sess-2; rozpracuj_docs; echo y >> "$r/README.md"; setup
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'pracovní strom není čistý' && printf '%s' "$o" | grep -qF ' README.md' && ! printf '%s' "$o" | grep -q 'journal' && ok || ko "navazani-kod: rc=$rc $o"
novy_repo jina-vize; setup; nova_session sess-2; rozpracuj_docs; jq '.slug = "jina"' "$r/docs/.orchestrator-run" > "$r/m.json" && mv "$r/m.json" "$r/docs/.orchestrator-run"; setup
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'docs/journal.md' && ok || ko "jina-vize-docs: rc=$rc $o"

# turbo bez propuštěné proměnné stropu: varování jen u turbo 2 (nebo neznámé verze) s vitestem; jméno podle verze vitestu
# (3 → VITEST_MAX_FORKS, 4 → VITEST_MAX_WORKERS, bez instalace obě)
turbo_repo() { # jméno turbo.json package.json [verze turba] [verze vitestu v kořeni] [verze vitestu v apps/web]
  novy_repo "$1"; printf '%s\n' "$2" > "$r/turbo.json"; printf '%s\n' "$3" > "$r/package.json"; echo node_modules > "$r/.gitignore"
  if [ -n "${4:-}" ]; then mkdir -p "$r/node_modules/turbo"; printf '{"version":"%s"}\n' "$4" > "$r/node_modules/turbo/package.json"; fi
  if [ -n "${5:-}" ]; then mkdir -p "$r/node_modules/vitest"; printf '{"version":"%s"}\n' "$5" > "$r/node_modules/vitest/package.json"; fi
  if [ -n "${6:-}" ]; then mkdir -p "$r/apps/web/node_modules/vitest"; printf '{"version":"%s"}\n' "$6" > "$r/apps/web/node_modules/vitest/package.json"; fi
  git -C "$r" add -A; git -C "$r" commit -q -m turbo; setup
}
VITEST='{"devDependencies":{"vitest":"^3.2.0","turbo":"^2.8.0"}}'
TASKS='"tasks":{"test":{"cache":false}}'
varuje() { printf '%s' "$o" | grep -qF "varování: turbo.json nepropouští $1 ("; }
nevaruje() { ! printf '%s' "$o" | grep -q 'nepropouští'; }
turbo_repo turbo-strict "{$TASKS}" "$VITEST" 2.8.9 3.2.7
[ $rc -eq 0 ] && varuje VITEST_MAX_FORKS && printf '%s' "$o" | grep -qF 'doplň VITEST_MAX_FORKS do "globalPassThroughEnv"' && ok || ko "turbo-strict: rc=$rc $o"
turbo_repo turbo-bez-verze "{$TASKS}" "$VITEST"
varuje 'VITEST_MAX_FORKS, VITEST_MAX_WORKERS' && ok || ko "turbo-bez-verze: $o"
turbo_repo turbo-propousti "{\"globalPassThroughEnv\":[\"VITEST_MAX_FORKS\"],$TASKS}" "$VITEST" 2.8.9 3.2.7
nevaruje && ok || ko "turbo-propousti: $o"
turbo_repo turbo-propousti-bez-instalace "{\"globalPassThroughEnv\":[\"VITEST_MAX_FORKS\"],$TASKS}" "$VITEST" 2.8.9
varuje VITEST_MAX_WORKERS && ok || ko "turbo-propousti-bez-instalace: $o"
turbo_repo vitest4-jen-forks "{\"globalPassThroughEnv\":[\"VITEST_MAX_FORKS\"],$TASKS}" "$VITEST" 2.8.9 4.0.18
varuje VITEST_MAX_WORKERS && ok || ko "vitest4-jen-forks: $o"
turbo_repo vitest4-workers "{\"globalPassThroughEnv\":[\"CLOUDFLARE_API_TOKEN\",\"VITEST_MAX_WORKERS\"],$TASKS}" "$VITEST" 2.8.9 4.0.18
nevaruje && ok || ko "vitest4-workers: $o"
turbo_repo vitest-smisene "{\"globalPassThroughEnv\":[\"VITEST_MAX_FORKS\"],$TASKS}" "$VITEST" 2.8.9 3.2.7 4.0.18
varuje VITEST_MAX_WORKERS && ok || ko "vitest-smisene: $o"
turbo_repo turbo-loose "{\"envMode\": \"loose\",$TASKS}" "$VITEST" 2.8.9 4.0.18
nevaruje && ok || ko "turbo-loose: $o"
turbo_repo turbo-1 '{"pipeline":{"test":{}}}' "$VITEST" 1.13.4 3.2.7
nevaruje && ok || ko "turbo-1: $o"
turbo_repo turbo-bez-vitestu "{$TASKS}" '{"devDependencies":{"jest":"^29.0.0"}}' 2.8.9
nevaruje && ok || ko "turbo-bez-vitestu: $o"

# marker nese start_commit: HEAD při startu setupu (před jeho commitem); navázání ho nemění, i když HEAD mezitím postoupil;
# marker bez pole (běh ze starší verze pluginu) ho při navázání dostane z historie jako rodiče commitu startu běhu
m() { jq -r "$1 // empty" "$r/docs/.orchestrator-run"; }
novy_repo start-commit; h0=$(git -C "$r" rev-parse HEAD); setup
[ $rc -eq 0 ] && [ "$(m .start_commit)" = "$h0" ] && [ "$(git -C "$r" rev-parse HEAD)" != "$h0" ] && ok || ko "start-commit-novy: rc=$rc marker=$(m .start_commit) h0=$h0"
echo "- řez 01 uzavřen" >> "$r/docs/journal.md"; git -C "$r" add -A; git -C "$r" commit -q -m 'rez 01'; nova_session sess-2; setup
[ $rc -eq 0 ] && [ "$(m .start_commit)" = "$h0" ] && [ "$(m .session_id)" = sess-2 ] && ok || ko "start-commit-navazani: rc=$rc marker=$(m .start_commit) h0=$h0 $o"
jq 'del(.start_commit)' "$r/docs/.orchestrator-run" > "$r/m.json" && mv "$r/m.json" "$r/docs/.orchestrator-run"; nova_session sess-3; setup
[ $rc -eq 0 ] && [ "$(m .start_commit)" = "$h0" ] && printf '%s' "$o" | grep -qF 'marker: start_commit doplněn z historie' && ok || ko "start-commit-z-historie: rc=$rc marker=$(m .start_commit) h0=$h0 $o"
# historie bez commitu startu běhu (přepsaná zpráva): pole chybí a setup to řekne řádkem pozor:
novy_repo start-commit-neni; setup; git -C "$r" commit -q --amend -m 'jiná zpráva'
jq 'del(.start_commit)' "$r/docs/.orchestrator-run" > "$r/m.json" && mv "$r/m.json" "$r/docs/.orchestrator-run"; nova_session sess-2; setup
[ $rc -eq 0 ] && [ -z "$(m .start_commit)" ] && printf '%s' "$o" | grep -qF 'pozor: start běhu se nepodařilo určit' && ok || ko "start-commit-neurcen: rc=$rc marker=$(m .start_commit) $o"

# hlídač limitu účtu: marker nese claude_args, claude_pid a config_dir ze souboru identity; docs/.limit, docs/.hlidac
# a docs/.hlidac.log jsou v .gitignore a čistý strom neruší; setup řekne, jestli se hlídač při limitu spustí sám
novy_repo hlidac
jq -n '{session_id:"sess-setup", at:"2026-12-17T08:00:00Z", claude_args:"claude --dangerously-skip-permissions --autocompact 400k", claude_pid:4242, config_dir:"/ucty/druhy ucet/home"}' > "$r/docs/.orchestrator-session"
echo '{}' > "$r/docs/.limit"; date +%s > "$r/docs/.hlidac"; echo x > "$r/docs/.hlidac.log"; setup
[ $rc -eq 0 ] && [ "$(jq -c '[.claude_args, .claude_pid, .config_dir]' "$r/docs/.orchestrator-run")" = '["claude --dangerously-skip-permissions --autocompact 400k",4242,"/ucty/druhy ucet/home"]' ] && ok || ko "hlidac-marker: rc=$rc $(cat "$r/docs/.orchestrator-run") $o"
for e in docs/.limit docs/.hlidac docs/.hlidac.log; do grep -qxF "$e" "$r/.gitignore" && ok || ko "hlidac-gitignore: $e"; done
[ -z "$(git -C "$r" status --porcelain)" ] && [ -f "$r/docs/.hlidac.log" ] && ok || ko "hlidac-cisty-strom: $(git -C "$r" status --porcelain)"
printf '%s\n' "$o" | grep -qxF 'hlídač limitu: nespustí se (session neběží v terminálu Orcy), vyčerpaný limit účtu běh zastaví do resetu' && ok || ko "hlidac-radek-mimo-orcu: $(printf '%s\n' "$o" | grep 'hlídač')"
printf '%s' "$o" | grep -qF 'nastavení: autocompact 400k (claude --autocompact)' && ok || ko "hlidac-autocompact-z-identity: $o"
# práh jen v nastavení projektu (session z Orcy přepínač nemá): platí před uživatelským; dřív setup hlásil „autocompact CHYBÍ“
setup_bez_prahu() { o=$(cd "$r" && env -u CLAUDE_PID -u CLAUDE_CODE_AUTO_COMPACT_WINDOW HOME="$tmp/home" CLAUDE_CONFIG_DIR="$tmp/cfg" bash "$plugin/scripts/orchestrate-setup.sh" docs/vize/v.md 2>&1); rc=$?; }
novy_repo prah-projektu; mkdir -p "$r/.claude"; echo '{"autoCompactWindow": 400000}' > "$r/.claude/settings.local.json"
printf '%s\n' '.claude/settings.local.json' > "$r/.git/info/exclude"; setup_bez_prahu
[ $rc -eq 0 ] && printf '%s\n' "$o" | grep -qxF 'nastavení: autocompact 400000 (.claude/settings.local.json projektu)' && ! printf '%s\n' "$o" | grep '^nastaveni_chybi:' | grep -q autocompact && ok || ko "prah-projektu: rc=$rc $(printf '%s\n' "$o" | grep -E 'autocompact|chybi')"
echo '{"autoCompactWindow": 900000}' > "$tmp/cfg/settings.json"; nova_session sess-prah; setup_bez_prahu
printf '%s\n' "$o" | grep -qxF 'nastavení: autocompact 400000 (.claude/settings.local.json projektu)' && ok || ko "prah-projektu-pred-uzivatelem: $(printf '%s\n' "$o" | grep autocompact)"
rm -f "$r/.claude/settings.local.json"; echo '{"autoCompactWindow": 300000}' > "$r/.claude/settings.json"
git -C "$r" add .claude/settings.json; git -C "$r" commit -q -m nastaveni; nova_session sess-prah2; setup_bez_prahu
printf '%s\n' "$o" | grep -qxF 'nastavení: autocompact 300000 (.claude/settings.json projektu)' && ok || ko "prah-projektu-spolecny: $(printf '%s\n' "$o" | grep autocompact)"
rm -f "$tmp/cfg/settings.json"; novy_repo prah-nikde; setup_bez_prahu
printf '%s\n' "$o" | grep '^nastaveni_chybi:' | grep -q 'autocompact (spusť claude --autocompact 400k)' && ok || ko "prah-nikde: $o"
# identita ze starší verze hooku (jen session_id): pole v markeru jsou, PID null
novy_repo hlidac-stara-identita; setup
[ "$(jq -c '[.claude_args, .claude_pid, .config_dir]' "$r/docs/.orchestrator-run")" = '["",null,""]' ] && ok || ko "hlidac-marker-bez-identity: $(cat "$r/docs/.orchestrator-run")"
# v terminálu Orcy (a v cestě s mezerou) se hlídač spustí sám, s DEV_PIPELINE_HLIDAC=ne ne
novy_repo "s mezerou"; ORCA_TERMINAL_HANDLE=term_t setup
[ $rc -eq 0 ] && printf '%s\n' "$o" | grep -qxF 'hlídač limitu: spustí se sám při prvním vyčerpaném limitu účtu' && ok || ko "hlidac-radek-orca: rc=$rc $(printf '%s\n' "$o" | grep 'hlídač')"
novy_repo hlidac-vypnuty; ORCA_TERMINAL_HANDLE=term_t DEV_PIPELINE_HLIDAC=ne setup
printf '%s\n' "$o" | grep -qxF 'hlídač limitu: nespustí se (DEV_PIPELINE_HLIDAC=ne), vyčerpaný limit účtu běh zastaví do resetu' && ok || ko "hlidac-radek-vypnuty: rc=$rc $(printf '%s\n' "$o" | grep 'hlídač')"

# navázání z jiné session (restart, jiný účet): staré ID do predchozi_session, řádek session: v handoffu, běhy Workflow
# staré session propojené do adresáře nové (journal běžícího bloku, doběhlý blok se stavovým souborem a skriptem),
# řádek „převzetí: …“; další navázání z téže session predchozi_session nechá, z třetí session ho posune
novy_repo prevzeti; setup
tr="$tmp/prevzeti-tr"; ds="$tr/-p/sess-setup"; mkdir -p "$ds/workflows/scripts" "$ds/subagents/workflows/wf_bezi-1" "$ds/subagents/workflows/wf_hotovo-2"
echo '{"type":"started","agentId":"a1"}' > "$ds/subagents/workflows/wf_bezi-1/journal.jsonl"; echo x > "$ds/workflows/scripts/blok-stavby-wf_bezi-1.js"
echo '{}' > "$ds/subagents/workflows/wf_hotovo-2/journal.jsonl"; echo '{"status":"completed"}' > "$ds/workflows/wf_hotovo-2.json"; echo x > "$ds/workflows/scripts/blok-prd-wf_hotovo-2.js"
nova_session sess-2; rozpracuj_docs; DEV_PIPELINE_TRANSCRIPTS="$tr" setup
[ $rc -eq 0 ] && [ "$(jq -c '[.session_id, .predchozi_session]' "$r/docs/.orchestrator-run")" = '["sess-2","sess-setup"]' ] && grep -qxF 'session: sess-2' "$r/docs/handoff.md" && ok || ko "prevzeti-marker: rc=$rc $(cat "$r/docs/.orchestrator-run") $o"
printf '%s\n' "$o" | grep -qxF 'převzetí: session sess-setup → sess-2; běhy Workflow staré session propojeny do nové (běhů 2, odkazů 5)' && ok || ko "prevzeti-radek: $(printf '%s\n' "$o" | grep 'převzetí')"
dn="$tr/-p/sess-2"
[ "$(cat "$dn/subagents/workflows/wf_bezi-1/journal.jsonl" 2>/dev/null)" = '{"type":"started","agentId":"a1"}' ] && [ -L "$dn/subagents/workflows/wf_bezi-1" ] && [ -L "$dn/workflows/scripts/blok-stavby-wf_bezi-1.js" ] && [ -L "$dn/workflows/wf_hotovo-2.json" ] && [ -L "$dn/subagents/workflows/wf_hotovo-2" ] && ok || ko "prevzeti-odkazy: $(ls -la "$dn" "$dn/workflows" "$dn/subagents/workflows" 2>&1)"
[ -z "$(git -C "$r" status --porcelain)" ] && ok || ko "prevzeti-strom: $(git -C "$r" status --porcelain)"
nova_session sess-2; DEV_PIPELINE_TRANSCRIPTS="$tr" setup
[ $rc -eq 0 ] && [ "$(jq -c '[.session_id, .predchozi_session]' "$r/docs/.orchestrator-run")" = '["sess-2","sess-setup"]' ] && ! printf '%s' "$o" | grep -q '^převzetí:' && ok || ko "prevzeti-tataz-session: rc=$rc $(cat "$r/docs/.orchestrator-run") $o"
nova_session sess-3; DEV_PIPELINE_TRANSCRIPTS="$tr" setup
[ $rc -eq 0 ] && [ "$(jq -c '[.session_id, .predchozi_session]' "$r/docs/.orchestrator-run")" = '["sess-3","sess-2"]' ] && [ -f "$tr/-p/sess-3/subagents/workflows/wf_bezi-1/journal.jsonl" ] && ok || ko "prevzeti-treti-session: rc=$rc $(cat "$r/docs/.orchestrator-run") $o"
# marker vede historii všech předchozích session se složkou účtu (čte ji co-dela.sh a hooky subagentů)
[ "$(jq -c '[.historie_session[] | .id, (.config_dir | type)]' "$r/docs/.orchestrator-run")" = '["sess-setup","string","sess-2","string"]' ] && ok || ko "prevzeti-historie: $(cat "$r/docs/.orchestrator-run")"
# záznam chyby API z minulého tahu (docs/.limit) setup maže, hlídač limitu ho po navázání nevyřizuje
echo '{"at":"x"}' > "$r/docs/.limit"; nova_session sess-3; setup
[ $rc -eq 0 ] && [ ! -e "$r/docs/.limit" ] && ok || ko "limit-smazan: rc=$rc $(ls -a "$r/docs")"

# .claude/settings.local.json sledovaný gitem a změněný (Claude Code do něj píše oprávnění): start nezastaví, setup
# vypíše řádek pozor: a do svého commitu ho nevezme; jiný změněný soubor mimo docs/ zastaví jako dřív
# (git add -f: globální gitignore Claude Code soubor ignoruje, v projektu bývá sledovaný z dřívějška)
PZ='pozor: .claude/settings.local.json je sledovaný gitem a mění se s oprávněními, vyřaď ho z gitu'
novy_repo nastaveni; mkdir -p "$r/.claude"; echo '{"permissions":{}}' > "$r/.claude/settings.local.json"; echo '{}' > "$r/.claude/settings.json"
git -C "$r" add -f .claude/settings.local.json .claude/settings.json; git -C "$r" commit -q -m nastaveni; echo '{"permissions":{"allow":["Bash(ls:*)"]}}' > "$r/.claude/settings.local.json"; setup
[ $rc -eq 0 ] && printf '%s\n' "$o" | grep -qxF "$PZ" && ok || ko "nastaveni-zmenene: rc=$rc $o"
[ "$(git -C "$r" status --porcelain)" = ' M .claude/settings.local.json' ] && ! git -C "$r" show --name-only --format= HEAD | grep -q settings && ok || ko "nastaveni-mimo-commit: $(git -C "$r" status --porcelain) | $(git -C "$r" show --name-only --format= HEAD)"
# navázání se změněným souborem projde taky
nova_session sess-2; rozpracuj_docs; setup
[ $rc -eq 0 ] && printf '%s\n' "$o" | grep -qxF "$PZ" && ok || ko "nastaveni-navazani: rc=$rc $o"
# jiný soubor v .claude/ (sdílené nastavení projektu) i jiný soubor mimo docs/ start zastaví
novy_repo nastaveni-jine; mkdir -p "$r/.claude"; echo '{}' > "$r/.claude/settings.json"; git -C "$r" add -A .claude; git -C "$r" commit -q -m nastaveni; echo '{"x":1}' > "$r/.claude/settings.json"; setup
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'pracovní strom není čistý' && printf '%s' "$o" | grep -qF ' .claude/settings.json' && ! printf '%s' "$o" | grep -q '^pozor:' && ok || ko "nastaveni-jine: rc=$rc $o"
novy_repo nastaveni-a-kod; mkdir -p "$r/.claude"; echo '{}' > "$r/.claude/settings.local.json"; git -C "$r" add -f .claude/settings.local.json; git -C "$r" commit -q -m nastaveni
echo '{"a":1}' > "$r/.claude/settings.local.json"; echo y >> "$r/README.md"; setup
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF ' README.md' && ! printf '%s' "$o" | grep -qF 'M .claude/settings.local.json' && ok || ko "nastaveni-a-kod: rc=$rc $o"
# nesledovaný (gitignorovaný ani ne) settings.local.json start taky nezastaví; řádek pozor: se netiskne, sledovaný není
novy_repo nastaveni-nesledovane; mkdir -p "$r/.claude"; echo '{}' > "$r/.claude/settings.local.json"; setup
[ $rc -eq 0 ] && ! printf '%s' "$o" | grep -q '^pozor:' && ok || ko "nastaveni-nesledovane: rc=$rc $o"

# cesta běhu: řádek „**Cesta běhu:**“ vize jde do handoffu (řádek cesta: hned pod stavem běhu) a do markeru (bez
# diakritiky); odrážka i velké písmeno platí, vize bez řádku je plná
vize_s() { printf '# Vize\n\n## Provozní poznámky\n\n%s\n- **Merge do main po běhu:** ano\n\n## Plán řezů\n\n| # | název | stav |\n|---|---|---|\n| 01 | první | |\n' "$1" > "$r/docs/vize/v.md"; }
pod_stavem() { awk '/^stav běhu:|^\*\*Stav běhu:\*\*/ { getline; print; exit }' "$r/docs/handoff.md"; }
novy_repo cesta-lehka; vize_s '**Cesta běhu:** lehká (jeden řez, bez migrace, mimo kritické cesty, odhad ~800 ř.)'; setup
[ $rc -eq 0 ] && [ "$(pod_stavem)" = 'cesta: lehká' ] && [ "$(m .cesta)" = lehka ] && printf '%s\n' "$o" | grep -qxF 'cesta běhu: lehká (z vize)' && ok || ko "cesta-lehka: rc=$rc pod stavem „$(pod_stavem)“ marker $(m .cesta) $o"
novy_repo cesta-plna; vize_s '- **Cesta běhu:** Plná (dva řezy, migrace)'; setup
[ "$(pod_stavem)" = 'cesta: plná' ] && [ "$(m .cesta)" = plna ] && ok || ko "cesta-plna: „$(pod_stavem)“ $(m .cesta)"
novy_repo cesta-odrazka-velka; vize_s '- **Cesta běhu:** LEHKÁ (jeden řez)'; setup
[ "$(pod_stavem)" = 'cesta: lehká' ] && [ "$(m .cesta)" = lehka ] && ok || ko "cesta-odrazka-velka: „$(pod_stavem)“ $(m .cesta)"
novy_repo cesta-starsi-vize; setup
[ "$(pod_stavem)" = 'cesta: plná' ] && [ "$(m .cesta)" = plna ] && printf '%s\n' "$o" | grep -qxF 'cesta běhu: plná (vize řádek Cesta běhu nemá)' && ok || ko "cesta-starsi-vize: „$(pod_stavem)“ $(m .cesta) $o"
# navázání: handoff zůstává (přechod na plnou zapsal orchestrátor, vize dál říká lehká), marker bere cestu z handoffu
novy_repo cesta-prechod; vize_s '**Cesta běhu:** lehká (jeden řez)'; setup
sed -i '' 's/^cesta: lehká$/cesta: plná (od 17. 12.: diff 3 100 ř. nad prahem)/' "$r/docs/handoff.md"; nova_session sess-2; setup
[ $rc -eq 0 ] && [ "$(pod_stavem)" = 'cesta: plná (od 17. 12.: diff 3 100 ř. nad prahem)' ] && [ "$(m .cesta)" = plna ] && printf '%s\n' "$o" | grep -qxF 'cesta běhu: plná (z handoffu)' && ok || ko "cesta-prechod: rc=$rc „$(pod_stavem)“ $(m .cesta) $o"
# navázání lehkého běhu cestu drží
novy_repo cesta-navazani-lehka; vize_s '**Cesta běhu:** lehká (jeden řez)'; setup; nova_session sess-2; rozpracuj_docs; setup
[ $rc -eq 0 ] && [ "$(pod_stavem)" = 'cesta: lehká' ] && [ "$(m .cesta)" = lehka ] && [ "$(grep -c '^cesta:' "$r/docs/handoff.md")" = 1 ] && ok || ko "cesta-navazani-lehka: rc=$rc „$(pod_stavem)“ $(m .cesta)"
# navázání na handoff bez řádku (běh ze starší verze pluginu, stav tučně): řádek cesta: plná přibude pod stav
novy_repo cesta-handoff-bez; vize_s '**Cesta běhu:** lehká (jeden řez)'; setup
grep -v '^cesta:' "$r/docs/handoff.md" | sed 's/^stav běhu: .*/**Stav běhu:** běží workflow blok-stavby řez 01/' > "$r/h.md" && mv "$r/h.md" "$r/docs/handoff.md"; nova_session sess-2; setup
[ $rc -eq 0 ] && [ "$(pod_stavem)" = 'cesta: plná' ] && [ "$(m .cesta)" = plna ] && [ "$(sed -n 2p "$r/docs/handoff.md")" = '**Stav běhu:** běží workflow blok-stavby řez 01' ] && [ -z "$(git -C "$r" status --porcelain)" ] && ok || ko "cesta-handoff-bez: rc=$rc „$(pod_stavem)“ $(m .cesta) $(head -4 "$r/docs/handoff.md")"

# --- údržbový běh (--udrzba): stálý dokument docs/udrzba.md místo vize, slug a větev podle dne, marker s cesta "udrzba",
# handoff bez tabulky plánu. Den dává stub date na PATH ($DEN), ať jde zkusit druhý běh v jiný den.
mkdir -p "$tmp/den"; printf '%s\n' '#!/bin/sh' 'case "$*" in "+%Y-%m-%d") echo "${DEN:?}" ;; *) exec /bin/date "$@" ;; esac' > "$tmp/den/date"; chmod +x "$tmp/den/date"
setup_u() { local den=$1; shift; o=$(cd "$r" && DEN="$den" PATH="$tmp/den:$PATH" HOME="$tmp/home" CLAUDE_CONFIG_DIR="$tmp/cfg" bash "$plugin/scripts/orchestrate-setup.sh" --udrzba "$@" 2>&1); rc=$?; }
dokument_u() { cat > "$r/docs/udrzba.md" <<'EOF'
# Údržba projektu

## Cíle

- **C1 Dluh klesá.** Počet otevřených položek s osudem oprava po běhu klesne.
- **C2 Chování se nemění.** Mimo opravené položky se chování aplikace nemění.

## Ne-cíle

- Nová funkce **není** součást údržby.

## Mantinely a Povolení

### Povolení

- **PV1 Nasazení.** Účel: nasadit opravy dluhu. Hranice: stejné podmínky jako běh funkce.

## Provozní poznámky

- **Merge do main po běhu:** ano
- **Velikost běhu:** čitelnost 2 várky, opravy 1 várka
EOF
}
vetev() { git -C "$r" rev-parse --abbrev-ref HEAD; }
novy_repo_u() { novy_repo "$1"; rm -rf "$r/docs/vize"; dokument_u; }   # projekt bez rozepsané vize, s dokumentem údržby
# bez dokumentu: kód 2 s hláškou, kdo ho má napsat; nic se nezaloží
novy_repo udrzba-bez-dokumentu; rm -rf "$r/docs/vize"; setup_u 2026-12-17
[ $rc -eq 2 ] && [ "$(posledni)" = 'hotovo: rc=2' ] && printf '%s' "$o" | grep -qF 'orchestrate-setup: chybí docs/udrzba.md: stálý dokument údržbového běhu (Cíle, Ne-cíle, Mantinely a Povolení, Provozní poznámky) má majitel napsat ve vize session (/dev-pipeline:vize); tvar hlídá vize-check.py --udrzba docs/udrzba.md' && ok || ko "udrzba-bez-dokumentu: rc=$rc $o"
[ ! -e "$r/docs/.orchestrator-run" ] && [ ! -e "$r/docs/handoff.md" ] && [ "$(vetev)" != udrzba/2026-12-17 ] && ok || ko "udrzba-bez-dokumentu-stav: $(vetev) $(ls -a "$r/docs")"
novy_repo_u udrzba-argument-navic; setup_u 2026-12-17 docs/vize/v.md
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'použití: orchestrate-setup.sh --udrzba' && ok || ko "udrzba-argument-navic: rc=$rc $o"
# rozepsaná nesledovaná vize v docs/ start údržbového běhu zastaví jako každý jiný rozpracovaný soubor
novy_repo udrzba-s-vizi; dokument_u; setup_u 2026-12-17
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'pracovní strom není čistý' && printf '%s' "$o" | grep -qF ' docs/vize/v.md' && ! printf '%s' "$o" | grep -qF 'docs/udrzba.md' && ok || ko "udrzba-s-rozepsanou-vizi: rc=$rc $o"
# nový údržbový běh: větev, marker, handoff, commit, mapa sekcí dokumentu; kód 3 se nevyhodnocuje (plán dokument nemá)
novy_repo_u udrzba; h0=$(git -C "$r" rev-parse HEAD)
o=$(python3 -I "$plugin/scripts/vize-check.py" --udrzba "$r/docs/udrzba.md" 2>&1) && ok || ko "udrzba-dokument-tvar: $o"
setup_u 2026-12-17
[ $rc -eq 0 ] && [ "$(posledni)" = 'hotovo: rc=0' ] && [ "$(vetev)" = udrzba/2026-12-17 ] && ok || ko "udrzba-novy: rc=$rc větev $(vetev) $o"
[ "$(jq -c '[.session_id, .vize, .slug, .branch, .cesta, .start_commit, has("predchozi_session")]' "$r/docs/.orchestrator-run")" = "[\"sess-setup\",\"docs/udrzba.md\",\"udrzba-2026-12-17\",\"udrzba/2026-12-17\",\"udrzba\",\"$h0\",false]" ] && ok || ko "udrzba-marker: $(cat "$r/docs/.orchestrator-run")"
HU='# Údržbový běh udrzba-2026-12-17
stav běhu: čeká: kolečko nad dluhem
cesta: údržba
branch: udrzba/2026-12-17 · vize: docs/udrzba.md · start: 2026-12-17
session: sess-setup

## Změny plánu

(zatím žádné)

## Poznámky pro navázání

(prázdné)'
[ "$(cat "$r/docs/handoff.md")" = "$HU" ] && ok || ko "udrzba-handoff: $(cat "$r/docs/handoff.md")"
for radek in 'větev: udrzba/2026-12-17' 'cesta běhu: údržba (údržbový běh)' 'commit: běh: start údržby udrzba-2026-12-17 (gitignore dokument údržby)' 'sekce dokumentu údržby docs/udrzba.md (řádky od-do; orchestrátor čte celý dokument):' '  3-7  ## Cíle' '  18-21  ## Provozní poznámky' "hlídač limitu: nespustí se (session neběží v terminálu Orcy), vyčerpaný limit účtu běh zastaví do resetu"; do
  printf '%s\n' "$o" | grep -qxF -- "$radek" && ok || ko "udrzba-vystup: chybí řádek „${radek}“ v: $o"
done
printf '%s\n' "$o" | grep -qE '^handoff: nový, [0-9]+ B, údržbový běh bez tabulky plánu$' && ! printf '%s' "$o" | grep -qE 'PLÁN NENALEZEN|sekce vize|Cesta běhu nemá' && ok || ko "udrzba-vystup-handoff: $o"
[ -z "$(git -C "$r" status --porcelain)" ] && git -C "$r" show --name-only --format= HEAD | grep -qx 'docs/udrzba.md' && [ "$(sed -n 1p "$r/docs/journal.md")" = '# Deník údržbového běhu udrzba-2026-12-17' ] && ok || ko "udrzba-commit: $(git -C "$r" status --porcelain) $(git -C "$r" show --name-only --format= HEAD)"
# druhá strana nad skutečným stavem po setupu: args-bloku.py kolecko zapíše údržbové args, zprava.py pozná údržbový běh
# a cesta-behu.py cestu neměří (kód 2)
o2=$(DEV_PIPELINE_TRANSCRIPTS="$tmp/tr-udrzba" CLAUDE_CONFIG_DIR="$tmp/cfg" python3 -I "$plugin/scripts/args-bloku.py" kolecko "$r" --doplnit '{"base":"main"}' 2>&1); rc2=$?
[ $rc2 -eq 0 ] && [ "$(jq -c '[.faze, .dluh, has("od_commitu"), .rezim, .varky_citelnosti, .varky_dluhu, (.vize | endswith("/docs/udrzba.md")), .base]' "$r/docs/.kolecko.json" 2>/dev/null)" = '[["dluh","bezpecnost"],"vse",false,"udrzba",2,1,true,"main"]' ] && printf '%s' "$o2" | grep -qF 'údržbový běh: faze dluh, bezpecnost; dluh vse; várky čitelnosti 2, várky oprav 1' && ok || ko "udrzba-args-bloku: rc=$rc2 $o2 $(cat "$r/docs/.kolecko.json" 2>&1)"
o2=$(cd "$r" && CLAUDE_CONFIG_DIR="$tmp/cfg" python3 -I "$plugin/scripts/zprava.py" "$r" --plugin-root "$plugin" --bez-cisel 2>&1); rc2=$?; zz="$r/docs/zaverecna-zprava.md"
[ $rc2 -eq 0 ] && [ "$(sed -n 1p "$zz")" = '# Závěrečná zpráva: údržbový běh udrzba-2026-12-17' ] && sed -n 3p "$zz" | grep -q '^vize: `docs/udrzba.md` · .* · větev `udrzba/2026-12-17` · cesta údržba$' && grep -qx '## Cíle údržby' "$zz" && grep -q '^- \*\*C1\*\* (Dluh klesá)$' "$zz" && grep -qx '## Údržba' "$zz" && ok || ko "udrzba-zprava: rc=$rc2 $o2 $(sed -n 1,3p "$zz" 2>&1)"
o2=$(python3 -I "$plugin/scripts/cesta-behu.py" diff "$r" 2>&1); [ $? -eq 2 ] && ok || ko "udrzba-cesta-behu: $o2"
rm -f "$zz" "$r/docs/.kolecko.json"
# týž den s živým markerem z jiné session: navázání (handoff zůstává, start_commit a started se nemění, převzetí session)
sed -i '' 's/^stav běhu:.*/stav běhu: běží workflow blok-kolecko (task w1)/' "$r/docs/handoff.md"; echo '- várka 1 hotová' >> "$r/docs/journal.md"
st0=$(jq -r .started "$r/docs/.orchestrator-run"); nova_session sess-u2; setup_u 2026-12-17
[ $rc -eq 0 ] && printf '%s\n' "$o" | grep -qxF 'navázání: v projektu běží údržbový běh (udrzba-2026-12-17), nic se nearchivuje' && [ "$(vetev)" = udrzba/2026-12-17 ] && ok || ko "udrzba-navazani: rc=$rc $o"
[ "$(jq -c '[.session_id, .predchozi_session, .slug, .cesta, .start_commit, .started]' "$r/docs/.orchestrator-run")" = "[\"sess-u2\",\"sess-setup\",\"udrzba-2026-12-17\",\"udrzba\",\"$h0\",\"$st0\"]" ] && ok || ko "udrzba-navazani-marker: $(cat "$r/docs/.orchestrator-run")"
[ "$(sed -n 2,3p "$r/docs/handoff.md")" = "$(printf '%s\n' 'stav běhu: běží workflow blok-kolecko (task w1)' 'cesta: údržba')" ] && grep -qxF 'session: sess-u2' "$r/docs/handoff.md" && [ "$(zprava)" = 'běh: navázání údržby udrzba-2026-12-17 (dokumenty běhu)' ] && [ ! -d "$r/docs/archive" ] && ok || ko "udrzba-navazani-handoff: $(head -5 "$r/docs/handoff.md") | $(zprava)"
# navázání na handoff, kterému řádek cesta: chybí nebo říká jinou cestu: srovná se na údržbu
grep -v '^cesta:' "$r/docs/handoff.md" > "$r/h.md" && mv "$r/h.md" "$r/docs/handoff.md"; nova_session sess-u2; setup_u 2026-12-17
[ $rc -eq 0 ] && [ "$(sed -n 3p "$r/docs/handoff.md")" = 'cesta: údržba' ] && ok || ko "udrzba-navazani-bez-cesty: $(head -4 "$r/docs/handoff.md")"
sed -i '' 's/^cesta: údržba$/cesta: plná/' "$r/docs/handoff.md"; nova_session sess-u2; setup_u 2026-12-17
[ $rc -eq 0 ] && [ "$(grep -c '^cesta:' "$r/docs/handoff.md")" = 1 ] && [ "$(sed -n 3p "$r/docs/handoff.md")" = 'cesta: údržba' ] && [ "$(jq -r .cesta "$r/docs/.orchestrator-run")" = udrzba ] && ok || ko "udrzba-navazani-jina-cesta: $(head -4 "$r/docs/handoff.md")"
# S1: živý marker údržby znamená navázání vždy, i přes půlnoc. Běh z předchozího dne s rozpracovanými dokumenty běhu
# (journal, handoff) po restartu session druhý den naváže: slug, větev, start_commit a started z markeru, převzetí
# session, nic se nearchivuje a rozpracované docs/ přibalí commit navázání
sed -i '' 's/^stav běhu:.*/stav běhu: běží workflow blok-kolecko (task w2)/' "$r/docs/handoff.md"; echo '- várka 2 rozpracovaná' >> "$r/docs/journal.md"
nova_session sess-u3; setup_u 2026-12-18
[ $rc -eq 0 ] && [ "$(posledni)" = 'hotovo: rc=0' ] && [ "$(vetev)" = udrzba/2026-12-17 ] && printf '%s\n' "$o" | grep -qxF 'navázání: v projektu běží údržbový běh (udrzba-2026-12-17), nic se nearchivuje' && ! printf '%s' "$o" | grep -qE '^archiv:|není čistý' && ok || ko "udrzba-pres-pulnoc: rc=$rc $(vetev) $o"
[ "$(jq -c '[.session_id, .predchozi_session, .slug, .branch, .cesta, .start_commit, .started]' "$r/docs/.orchestrator-run")" = "[\"sess-u3\",\"sess-u2\",\"udrzba-2026-12-17\",\"udrzba/2026-12-17\",\"udrzba\",\"$h0\",\"$st0\"]" ] && ok || ko "udrzba-pres-pulnoc-marker: $(cat "$r/docs/.orchestrator-run")"
[ "$(sed -n 1,2p "$r/docs/handoff.md")" = "$(printf '%s\n' '# Údržbový běh udrzba-2026-12-17' 'stav běhu: běží workflow blok-kolecko (task w2)')" ] && grep -qxF 'session: sess-u3' "$r/docs/handoff.md" && [ ! -d "$r/docs/archive" ] && [ -z "$(git -C "$r" status --porcelain)" ] && [ "$(zprava)" = 'běh: navázání údržby udrzba-2026-12-17 (dokumenty běhu)' ] && git -C "$r" show HEAD:docs/journal.md | grep -qxF -- '- várka 2 rozpracovaná' && ok || ko "udrzba-pres-pulnoc-stav: $(head -3 "$r/docs/handoff.md") | $(zprava) | $(git -C "$r" status --porcelain)"
# druhý běh je až běh bez živého markeru (finále ho smazalo): jiný den dostane slug a větev toho dne, první běh jde do archivu
rm "$r/docs/.orchestrator-run"; h1=$(git -C "$r" rev-parse HEAD); nova_session sess-u3; setup_u 2026-12-18
[ $rc -eq 0 ] && [ "$(vetev)" = udrzba/2026-12-18 ] && printf '%s\n' "$o" | grep -qxF 'archiv: udrzba-2026-12-17 → docs/archive/udrzba-2026-12-17' && ! printf '%s' "$o" | grep -q '^navázání:' && ok || ko "udrzba-jiny-den: rc=$rc $(vetev) $o"
[ "$(jq -c '[.session_id, .slug, .branch, .start_commit, has("predchozi_session")]' "$r/docs/.orchestrator-run")" = "[\"sess-u3\",\"udrzba-2026-12-18\",\"udrzba/2026-12-18\",\"$h1\",false]" ] && [ "$(sed -n 1,2p "$r/docs/handoff.md")" = "$(printf '%s\n' '# Údržbový běh udrzba-2026-12-18' 'stav běhu: čeká: kolečko nad dluhem')" ] && ok || ko "udrzba-jiny-den-marker: $(cat "$r/docs/.orchestrator-run") $(head -2 "$r/docs/handoff.md")"
grep -qxF '# Údržbový běh udrzba-2026-12-17' "$r/docs/archive/udrzba-2026-12-17/handoff.md" && [ -f "$r/docs/archive/udrzba-2026-12-17/journal.md" ] && [ -f "$r/docs/udrzba.md" ] && [ -z "$(git -C "$r" status --porcelain)" ] && ok || ko "udrzba-jiny-den-archiv: $(ls "$r/docs/archive/udrzba-2026-12-17" 2>&1) $(git -C "$r" status --porcelain)"
# týž den po dokončeném běhu (marker smazala finální fáze, handoff zůstal): nový běh se slugem a větví -2, bez navázání
rm "$r/docs/.orchestrator-run"; nova_session sess-u4; setup_u 2026-12-18
[ $rc -eq 0 ] && [ "$(vetev)" = udrzba/2026-12-18-2 ] && [ "$(jq -r .slug "$r/docs/.orchestrator-run")" = udrzba-2026-12-18-2 ] && [ -f "$r/docs/archive/udrzba-2026-12-18/handoff.md" ] && [ "$(sed -n 1p "$r/docs/handoff.md")" = '# Údržbový běh udrzba-2026-12-18-2' ] && ok || ko "udrzba-tyz-den-po-dokonceni: rc=$rc $(vetev) $o"
# a na ten s živým markerem týž den naváže
nova_session sess-u5; setup_u 2026-12-18
[ $rc -eq 0 ] && [ "$(vetev)" = udrzba/2026-12-18-2 ] && [ "$(jq -c '[.slug, .predchozi_session]' "$r/docs/.orchestrator-run")" = '["udrzba-2026-12-18-2","sess-u4"]' ] && ok || ko "udrzba-tyz-den-navazani-2: rc=$rc $(vetev) $(cat "$r/docs/.orchestrator-run")"
# běh vize po údržbovém běhu bez markeru ho archivuje pod jeho slugem (záhlaví „# Údržbový běh <slug>“)
rm "$r/docs/.orchestrator-run"; nova_session sess-u6; mkdir -p "$r/docs/vize"; printf '# Vize\n\n## Plán řezů\n\n| # | název | stav |\n|---|---|---|\n| 01 | první | |\n' > "$r/docs/vize/v.md"; setup
[ $rc -eq 0 ] && printf '%s\n' "$o" | grep -qxF 'archiv: udrzba-2026-12-18-2 → docs/archive/udrzba-2026-12-18-2' && [ "$(vetev)" = vize/v ] && [ "$(sed -n 1p "$r/docs/handoff.md")" = '# Běh vize v' ] && [ "$(jq -r .cesta "$r/docs/.orchestrator-run")" = plna ] && ok || ko "udrzba-pak-vize: rc=$rc $o"
# selhaný commit startu údržbového běhu: handoff zastaven, hláška nese zprávu commitu; po ručním commitu navázání vrátí stav
novy_repo_u udrzba-selhany; printf 'AssertionError: x\n' > "$h/vystup-1"; setup_u 2026-12-17
[ $rc -eq 2 ] && [ "$(stav)" = 'stav běhu: zastaveno: setup, commit archivace selhal v pre-commit bráně' ] && printf '%s' "$o" | grep -qF 'commitni na pozadí zprávou „běh: start údržby udrzba-2026-12-17 (gitignore dokument údržby)“, pak spusť setup znovu: běh naváže a stav vrátí.' && ok || ko "udrzba-selhany: rc=$rc $(stav) $o"
git -C "$r" commit -q -m 'běh: start údržby udrzba-2026-12-17 (gitignore dokument údržby)' && setup_u 2026-12-17
[ $rc -eq 0 ] && [ "$(stav)" = 'stav běhu: čeká: kolečko nad dluhem' ] && [ -z "$(git -C "$r" status --porcelain)" ] && ok || ko "udrzba-selhany-navazani: rc=$rc $(stav) $o"
# navázání vize drží začátek běhu (started) z markeru
novy_repo started; setup; st0=$(jq -r .started "$r/docs/.orchestrator-run"); sleep 1; nova_session sess-2; setup
[ $rc -eq 0 ] && [ "$(jq -r .started "$r/docs/.orchestrator-run")" = "$st0" ] && ok || ko "started-navazani: $st0 → $(jq -r .started "$r/docs/.orchestrator-run")"

# razítko hlídače limitu z minulého běhu (hlídač už neběží) setup při startu nového běhu uklidí; razítko živého hlídače
# a razítko při navázání nechá
novy_repo razitko-stare; printf '%s\npid=99999\nceka_do=1700000000\nceka_session=stara\nceka_limit=x\n' "$(date +%s)" > "$r/docs/.hlidac"; setup
[ $rc -eq 0 ] && [ ! -e "$r/docs/.hlidac" ] && ok || ko "razitko-stare: rc=$rc $(cat "$r/docs/.hlidac" 2>&1)"
printf '%s\npid=99999\nceka_do=1700000000\n' "$(date +%s)" > "$r/docs/.hlidac"; nova_session sess-2; setup
[ $rc -eq 0 ] && grep -qx 'ceka_do=1700000000' "$r/docs/.hlidac" && ok || ko "razitko-navazani: rc=$rc $(cat "$r/docs/.hlidac" 2>&1)"
novy_repo razitko-zive; sleep 60 & zivy=$!; printf '%s\npid=%s\n' "$(date +%s)" "$zivy" > "$r/docs/.hlidac"; setup; kill "$zivy" 2>/dev/null; wait "$zivy" 2>/dev/null
[ $rc -eq 0 ] && grep -qx "pid=$zivy" "$r/docs/.hlidac" && ok || ko "razitko-zive: rc=$rc $(cat "$r/docs/.hlidac" 2>&1)"

# --- řízení na dálku: složka docs/.dalkove/ (stav, otázky, hlášení session, zadání od bota) vzniká už při registraci
# session, před setupem. Čistý strom neruší, setup ji dá do .gitignore a do žádného commitu ji nevezme.
novy_repo dalkove; mkdir -p "$r/docs/.dalkove/otazky"; echo '{"stav":"pracuje"}' > "$r/docs/.dalkove/stav.json"
echo 'zadání z vlákna' > "$r/docs/.dalkove/zadani.md"; echo '{}' > "$r/docs/.dalkove/otazky/0001.json"; setup
[ $rc -eq 0 ] && grep -qxF 'docs/.dalkove/' "$r/.gitignore" && ok || ko "dalkove-cisty-strom-a-gitignore: rc=$rc $o"
[ -z "$(git -C "$r" status --porcelain)" ] && [ "$(cat "$r/docs/.dalkove/zadani.md")" = 'zadání z vlákna' ] && ! git -C "$r" ls-files | grep -q 'dalkove' && ok || ko "dalkove-mimo-commit: $(git -C "$r" status --porcelain) | $(git -C "$r" ls-files | grep dalkove)"
# navázání se složkou, do které se mezitím psalo: projde a commit navázání ji nenese
nova_session sess-2; echo '{}' > "$r/docs/.dalkove/otazky/0002.json"; echo '{"stav":"ceka-na-agenty"}' > "$r/docs/.dalkove/stav.json"; rozpracuj_docs; setup
[ $rc -eq 0 ] && [ "$(zprava)" = 'běh: navázání vize v (dokumenty běhu)' ] && ! git -C "$r" ls-files | grep -q 'dalkove' && [ -z "$(git -C "$r" status --porcelain)" ] && [ -f "$r/docs/.dalkove/otazky/0002.json" ] && ok || ko "dalkove-navazani: rc=$rc $(zprava) $(git -C "$r" status --porcelain) $o"
# složka výhledu PRD (projekt se slotem): gitignorovaná, start nezastaví; po výměně vize jde se zbytkem řezů do archivu reportů
novy_repo vyhled; mkdir -p "$r/docs/.vyhled/prd"; setup; echo 'nepostavený řez' > "$r/docs/.vyhled/prd/rez-03-x.md"
[ $rc -eq 0 ] && grep -qxF 'docs/.vyhled/' "$r/.gitignore" && [ -z "$(git -C "$r" status --porcelain)" ] && ok || ko "vyhled-gitignore: rc=$rc $(git -C "$r" status --porcelain) $o"
printf '# Vize\n\n## Plán řezů\n\n| # | název | stav |\n|---|---|---|\n| 01 | první | |\n' > "$r/docs/vize/w.md"; nova_session sess-w; git -C "$r" add -A docs; git -C "$r" commit -q -m w; setup docs/vize/w.md
[ $rc -eq 0 ] && [ "$(cat "$r/docs/reviews/_archiv/v/vyhled/prd/rez-03-x.md" 2>/dev/null)" = 'nepostavený řez' ] && [ ! -e "$r/docs/.vyhled" ] && ok || ko "vyhled-archiv: rc=$rc $o"
# výjimka je jen docs/.dalkove/: jiná nesledovaná složka v docs/ start dál zastaví
novy_repo dalkove-jina-slozka; mkdir -p "$r/docs/.dalkove-jine"; echo x > "$r/docs/.dalkove-jine/a.json"; setup
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'pracovní strom není čistý' && printf '%s' "$o" | grep -qF ' docs/.dalkove-jine/a.json' && ok || ko "dalkove-jina-slozka: rc=$rc $o"
# registrace session skriptem před setupem (dělá ji hook promptu): složka je mimo strom přes info/exclude gitu, setup projde
novy_repo dalkove-registrace; python3 -I "$plugin/scripts/dalkove.py" registruj "$r" --session sess-setup --druh beh > /dev/null
[ -z "$(git -C "$r" status --porcelain -- docs/.dalkove)" ] && grep -qxF 'docs/.dalkove/' "$r/.git/info/exclude" && ok || ko "dalkove-registrace-exclude: $(git -C "$r" status --porcelain)"
setup; [ $rc -eq 0 ] && [ "$(jq -r '.druh + " " + .stav' "$r/docs/.dalkove/stav.json")" = 'beh pracuje' ] && [ -z "$(git -C "$r" status --porcelain)" ] && grep -qxF 'docs/.dalkove/' "$r/.gitignore" && ok || ko "dalkove-registrace-setup: rc=$rc $(git -C "$r" status --porcelain) $o"

# --- srovnání doběhlé vize s hlavní větví (--srovnani): finále smazalo marker a založilo docs/.vize-done. Setup vezme běh, větev a vizi
# z handoffu, nic nearchivuje, vrátí marker (start_commit z historie, cesta z handoffu) a stav nastaví na srovnání
novy_repo srovnani; setup; sc=$(jq -r .start_commit "$r/docs/.orchestrator-run")
sed -i '' -e 's/^stav běhu:.*/stav běhu: hotovo/' -e 's/^cesta:.*/cesta: lehká/' "$r/docs/handoff.md"; echo x > "$r/docs/prd/rez-01-a.md"; echo zpráva > "$r/docs/zaverecna-zprava.md"
git -C "$r" add -A; git -C "$r" commit -q -m 'konec běhu: v'; rm "$r/docs/.orchestrator-run"; touch "$r/docs/.vize-done"; echo '{"slot":{}}' > "$r/docs/.run-args.json"
nova_session sess-srv; setup --srovnani
[ $rc -eq 0 ] && [ "$(posledni)" = 'hotovo: rc=0' ] && [ "$(vetev)" = vize/v ] && [ ! -d "$r/docs/archive" ] && [ -f "$r/docs/prd/rez-01-a.md" ] && [ -f "$r/docs/zaverecna-zprava.md" ] && [ ! -e "$r/docs/.vize-done" ] && [ -f "$r/docs/.run-args.json" ] && ok || ko "srovnani: rc=$rc $o"
[ "$(jq -c '[.session_id, .slug, .branch, .vize, .cesta, .start_commit]' "$r/docs/.orchestrator-run")" = "[\"sess-srv\",\"v\",\"vize/v\",\"docs/vize/v.md\",\"lehka\",\"$sc\"]" ] && ok || ko "srovnani-marker: $(cat "$r/docs/.orchestrator-run")"
[ "$(stav)" = 'stav běhu: čeká: srovnání s hlavní větví' ] && grep -qxF 'session: sess-srv' "$r/docs/handoff.md" && [ "$(zprava)" = 'běh: srovnání vize v (dokumenty běhu)' ] && [ -z "$(git -C "$r" status --porcelain)" ] && ok || ko "srovnani-handoff: $(stav) $(zprava) $(git -C "$r" status --porcelain)"
# živý marker (restart uprostřed srovnání): jen navázání, stav zůstává
sed -i '' 's/^stav běhu:.*/stav běhu: běží workflow blok-kolecko (task w9)/' "$r/docs/handoff.md"; nova_session sess-srv2; setup --srovnani
[ $rc -eq 0 ] && [ "$(stav)" = 'stav běhu: běží workflow blok-kolecko (task w9)' ] && [ "$(jq -r .predchozi_session "$r/docs/.orchestrator-run")" = sess-srv ] && ok || ko "srovnani-navazani: rc=$rc $(stav) $o"
# údržbový běh má v handoffu svůj dokument a větev; bez handoffu, bez větve (povýšená) a s argumentem navíc není co srovnávat
novy_repo_u srovnani-udrzba; setup_u 2026-12-17; rm "$r/docs/.orchestrator-run"; sed -i '' 's/^stav běhu:.*/stav běhu: hotovo/' "$r/docs/handoff.md"; nova_session sess-srv3; setup --srovnani
[ $rc -eq 0 ] && [ "$(jq -c '[.slug, .branch, .cesta, .vize]' "$r/docs/.orchestrator-run")" = '["udrzba-2026-12-17","udrzba/2026-12-17","udrzba","docs/udrzba.md"]' ] && [ "$(stav)" = 'stav běhu: čeká: srovnání s hlavní větví' ] && ok || ko "srovnani-udrzba: rc=$rc $(cat "$r/docs/.orchestrator-run") $o"
novy_repo srovnani-bez-handoffu; setup --srovnani; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'docs/handoff.md nenese běh ani jeho větev' && [ ! -e "$r/docs/.orchestrator-run" ] && ok || ko "srovnani-bez-handoffu: rc=$rc $o"
novy_repo srovnani-povysena; setup; sed -i '' 's#^branch: vize/v #branch: vize/smazana #' "$r/docs/handoff.md"; nova_session sess-srv4; setup --srovnani; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'větev vize/smazana běhu v neexistuje' && ok || ko "srovnani-povysena: rc=$rc $o"

# --- běhy téhož projektu ve dvou pracovních složkách: strop živých běhů na počítači (DEV_PIPELINE_BEHU_NA_STROJI, výchozí 1)
novy_repo dve-slozky; setup; hlavni=$r; git -C "$hlavni" worktree add -q -b druha "$tmp/dve-slozky-wt" 2>/dev/null
druha_slozka() { # druhá pracovní složka s vlastní vizí w, session a čistým stromem
  r="$tmp/dve-slozky-wt"; h="$tmp/dve-slozky-hook"; mkdir -p "$r/docs/vize"; sed 's/první/druhý/' "$hlavni/docs/vize/v.md" > "$r/docs/vize/w.md"; jq -n '{session_id:"sess-w"}' > "$r/docs/.orchestrator-session"
}
stav_hlavni() { sed -i '' "s/^stav běhu:.*/stav běhu: $1/" "$hlavni/docs/handoff.md"; }
druha_slozka; setup docs/vize/w.md
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'už běží běhů: 1, strop je 1 (proměnná DEV_PIPELINE_BEHU_NA_STROJI)' && printf '%s' "$o" | grep -qE '^v ve složce .*/dve-slozky \(stav běhu: čeká: výběr prvního řezu\)$' && [ ! -e "$r/docs/.orchestrator-run" ] && [ -z "$(git -C "$r" status --porcelain -- .gitignore)" ] && ok || ko "strop-behu-1: rc=$rc $o"
export DEV_PIPELINE_BEHU_NA_STROJI=nesmysl; setup docs/vize/w.md; [ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'strop je 1 ' && ok || ko "strop-behu-nesmysl: rc=$rc $o"
export DEV_PIPELINE_BEHU_NA_STROJI=2; setup docs/vize/w.md; unset DEV_PIPELINE_BEHU_NA_STROJI
[ $rc -eq 0 ] && [ "$(vetev)" = vize/w ] && [ "$(git -C "$hlavni" symbolic-ref --short HEAD)" = vize/v ] && [ "$(jq -r .slug "$hlavni/docs/.orchestrator-run")" = v ] && ok || ko "strop-behu-2: rc=$rc $o"
# navázání na vlastní běh se na strop neptá, i když vedle něj běží jiný
jq -n '{session_id:"sess-w2"}' > "$r/docs/.orchestrator-session"; setup docs/vize/w.md; [ $rc -eq 0 ] && printf '%s' "$o" | grep -q 'navázání' && ok || ko "strop-behu-navazani: rc=$rc $o"
# stojící běh (čeká na připomínky, na slot, na uživatele) se nepočítá
za_dve() { python3 -I -c 'import datetime, sys; print((datetime.datetime.now().astimezone() + datetime.timedelta(minutes=int(sys.argv[1]))).isoformat(timespec=sys.argv[2]))' "$1" "$2"; }
for s in 'zastaveno: čeká na připomínky ke slotu zk1' 'hotovo' 'zastaveno: limit účtu do 14:30 (obnova cronem)' "zastaveno: odklad řez 03 do $(za_dve 120 seconds) (obnova cronem)" \
  "zastaveno: odklad řez 03 do 2099-01-01T06:00Z (obnova cronem)"; do
  rm -f "$r/docs/.orchestrator-run"; stav_hlavni "$s"; jq -n '{session_id:"sess-w3"}' > "$r/docs/.orchestrator-session"; setup docs/vize/w.md
  [ $rc -eq 0 ] && ok || ko "strop-behu-stojici „$s“: rc=$rc $o"
done
# krátký odklad, který se obnoví sám, místo drží: po obnově by jinak běžely dva běhy
for s in 'zastaveno: hlavní větev není pushnutá (obnova cronem)' "zastaveno: odklad řez 03 do $(za_dve 30 seconds) (obnova cronem)" "zastaveno: odklad řez 03 do $(za_dve 30 minutes) (obnova cronem)" 'zastaveno: odklad řez 03 do večera (obnova cronem)'; do
  rm -f "$r/docs/.orchestrator-run"; stav_hlavni "$s"; jq -n '{session_id:"sess-w3"}' > "$r/docs/.orchestrator-session"; setup docs/vize/w.md
  [ $rc -eq 2 ] && printf '%s' "$o" | grep -qF "(stav běhu: $s)" && [ ! -e "$r/docs/.orchestrator-run" ] && ok || ko "strop-behu-odklad „$s“: rc=$rc $o"
done
# srovnání hotové vize vedle běžícího běhu strop jen ohlásí: lidé na ně čekají
rm -f "$r/docs/.orchestrator-run"; stav_hlavni 'čeká: výběr prvního řezu'; sed -i '' 's/^stav běhu:.*/stav běhu: hotovo/' "$r/docs/handoff.md"; nova_session sess-w4; setup --srovnani
[ $rc -eq 0 ] && printf '%s' "$o" | grep -qF 'pozor: na tomto počítači už běží běhů: 1, strop je 1 ' && [ "$(stav)" = 'stav běhu: čeká: srovnání s hlavní větví' ] && ok || ko "strop-behu-srovnani: rc=$rc $o"
# dva starty naráz: jiný setup drží zámek a ještě nezapsal marker; tenhle počká a jeho běh už do stropu započítá
rm -f "$r/docs/.orchestrator-run"; mv "$hlavni/docs/.orchestrator-run" "$tmp/marker-v"; nova_session sess-w5
python3 -I -c 'import fcntl, os, sys, time
f = open(sys.argv[1], "w"); fcntl.flock(f, fcntl.LOCK_EX); open(sys.argv[2], "w").close()
while not os.path.exists(sys.argv[3]): time.sleep(0.05)' "$hlavni/.git/dev-pipeline-setup.zamek" "$tmp/drzi" "$tmp/pust" &
until [ -e "$tmp/drzi" ]; do sleep 0.05; done
( setup docs/vize/w.md; printf '%s\n' "$rc" "$o" > "$tmp/druhy-start" ) &
sleep 3; [ ! -e "$tmp/druhy-start" ] && [ ! -e "$r/docs/.orchestrator-run" ] && ok || ko "strop-zamek-neceka: $(cat "$tmp/druhy-start")"
mv "$tmp/marker-v" "$hlavni/docs/.orchestrator-run"; touch "$tmp/pust"; wait
[ "$(head -1 "$tmp/druhy-start")" = 2 ] && grep -qF 'už běží běhů: 1, strop je 1 ' "$tmp/druhy-start" && [ ! -e "$r/docs/.orchestrator-run" ] && ok || ko "strop-dva-starty: $(cat "$tmp/druhy-start")"
# zámek po setupu nezůstane, ani když ho zastavil strop
python3 -I -c 'import fcntl, sys; fcntl.flock(open(sys.argv[1], "w"), fcntl.LOCK_EX | fcntl.LOCK_NB)' "$hlavni/.git/dev-pipeline-setup.zamek" 2>/dev/null && ok || ko 'strop-zamek-zustal'

# --- restart session uprostřed srovnání: setup nechá otevřené sloučení být (index, větev, commity, řešené soubory), převezme jen marker
novy_repo rozdelane; setup; git -C "$r" branch -q -f main HEAD~1 2>/dev/null || git -C "$r" branch -q main HEAD~1
git -C "$r" checkout -q main; mkdir -p "$r/docs"; printf '# Běh vize b\nstav běhu: hotovo\n' > "$r/docs/handoff.md"; echo b > "$r/kod.ts"; git -C "$r" add docs/handoff.md kod.ts; git -C "$r" commit -q -m 'běh b'
git -C "$r" checkout -q vize/v; echo v > "$r/kod.ts"; git -C "$r" add kod.ts; git -C "$r" commit -q -m 'rez 01: v'
sr=$(HOME="$tmp/home" python3 -I "$plugin/scripts/srovnani.py" zacni "$r" 2>&1); printf '%s\n' "$sr" | tail -1 | grep -q '^srovnani: konflikty · .*kod.ts$' && ok || ko "rozdelane-zacni: $sr"
printf '<<<<<<< HEAD\nv\n=======\nvb\n>>>>>>> b\n' > "$r/kod.ts"   # agent konflikt zrovna řeší
otisk() { git -C "$r" rev-parse HEAD MERGE_HEAD; git -C "$r" symbolic-ref HEAD; git -C "$r" ls-files -s | shasum; cat "$r/kod.ts"; grep -v '^session:' "$r/docs/handoff.md"; }
pred=$(otisk); n=$(behu)
for p in docs/vize/v.md --srovnani; do
  nova_session "sess-$p"; setup "$p"
  [ $rc -eq 0 ] && [ "$(otisk)" = "$pred" ] && [ "$(behu)" = "$n" ] && printf '%s' "$o" | grep -q '^srovnání: sloučení [0-9a-f]* je rozdělané, setup nic necommituje' && [ "$(jq -r .session_id "$r/docs/.orchestrator-run")" = "sess-$p" ] && grep -qxF "session: sess-$p" "$r/docs/handoff.md" && [ ! -e "$r/docs/.orchestrator-session" ] && ok || ko "rozdelane-navazani $p: rc=$rc $o $(otisk)"
done
# zacni zabité mezi sloučením a složením dokumentů: handoff ve stromě je směs, běh určuje commit
jq '.stav = "zacato"' "$r/docs/.dalkove/srovnani.json" > "$tmp/z" && cp "$tmp/z" "$r/docs/.dalkove/srovnani.json"; { echo '<<<<<<< HEAD'; cat "$r/docs/handoff.md"; } > "$tmp/h" && cp "$tmp/h" "$r/docs/handoff.md"; pred=$(otisk); nova_session sess-smes; setup --srovnani
[ $rc -eq 0 ] && [ "$(otisk)" = "$pred" ] && [ "$(jq -c '[.session_id, .slug, .branch]' "$r/docs/.orchestrator-run")" = '["sess-smes","v","vize/v"]' ] && ok || ko "rozdelane-smes: rc=$rc $o"
# otevřené sloučení, které srovnani.py nezačal, setup nepřikryje commitem
jq '.main = "0"' "$r/docs/.dalkove/srovnani.json" > "$tmp/z" && cp "$tmp/z" "$r/docs/.dalkove/srovnani.json"; cp "$tmp/h" "$r/docs/handoff.md"; printf 'vb\n' > "$r/kod.ts"; git -C "$r" add -A; pred=$(otisk); nova_session sess-cizi; setup
[ $rc -eq 2 ] && printf '%s' "$o" | grep -q 'je otevřené sloučení [0-9a-f]*, které k navázání běhu v nepatří' && [ "$(otisk)" = "$pred" ] && [ "$(jq -r .session_id "$r/docs/.orchestrator-run")" = sess-smes ] && ok || ko "rozdelane-cizi: rc=$rc $o"

# --- nová větev uprostřed povýšení jiného běhu: nepushnutý kód z main si neodnese, nepushnutá vize a follow-ups projdou.
# Hlavní složka drží main a stálé args se slotem, vize začíná v připojené složce založené z main.
novy_repo start; hs=$r; gh() { git -C "$hs" "$@"; }; gh branch -M main; git clone -q --bare "$hs" "$tmp/start.git" 2>/dev/null; gh remote add origin "$tmp/start.git"; gh fetch -q origin; ZS=$(gh rev-parse HEAD)
mkdir -p "$hs/docs"; echo '{"slot":{"tabulka":"sloty.json"}}' > "$hs/docs/.run-args.json"
slozka_startu() { # nová složka z main s vizí v; výsledek setupu v $rc a $o
  gh worktree remove --force "$tmp/start-wt" 2>/dev/null; gh branch -q -D slozka vize/v 2>/dev/null; gh worktree add -q -b slozka "$tmp/start-wt" main; r="$tmp/start-wt"; h="$tmp/start-hook"
  [ -f "$r/docs/vize/v.md" ] || { mkdir -p "$r/docs/vize"; cp "$tmp/start-vize.md" "$r/docs/vize/v.md"; }
}
cp "$hs/docs/vize/v.md" "$tmp/start-vize.md"
zastavi() { [ $rc -eq 2 ] && printf '%s\n' "$o" | grep -q "^srovnani: ceka · main nese nepushnuté commity $1.* majitel: .*git push origin main" && printf '%s' "$o" | grep -q 'nová větev vize/v by si ho odnesla; až bude pushnutý, spusť setup znovu' && ! git -C "$r" show-ref -q --verify refs/heads/vize/v && [ ! -e "$r/docs/.orchestrator-run" ] && [ -z "$(git -C "$r" status --porcelain -- .gitignore docs/handoff.md)" ] && [ "$(vetev)" = slozka ]; }
mkdir -p "$hs/docs/vize"; echo '# Vize c' > "$hs/docs/vize/c.md"; echo '# Follow-ups' > "$hs/docs/follow-ups.md"; gh add docs/vize/c.md docs/follow-ups.md; gh commit -q -m 'vize: c'; DS=$(gh rev-parse HEAD)
slozka_startu; nova_session sess-s1; setup; [ $rc -eq 0 ] && [ "$(vetev)" = vize/v ] && git -C "$r" merge-base --is-ancestor "$DS" HEAD && ! printf '%s' "$o" | grep -qE '^(srovnani:|pozor: .*nepushnut)' && ok || ko "start-jen-docs: rc=$rc $o"
gh checkout -q -b vize/b; echo b > "$hs/b.ts"; gh add b.ts; gh commit -q -m 'rez 01: b'; gh checkout -q main; gh merge -q --no-ff -m 'merge: vize b' vize/b; MS=$(gh rev-parse HEAD)
slozka_startu; nova_session sess-s2; setup; zastavi '(1): [0-9a-f]* merge: vize b' && ok || ko "start-nepushnute: rc=$rc $o"
gh revert --no-edit -m 1 "$MS" > /dev/null; slozka_startu; nova_session sess-s3; setup; zastavi '(2): ' && ok || ko "start-revert: rc=$rc $o"
# založená větev se při navázání neptá; projekt bez slotu main po povýšení nevrací, start proto nestojí
gh reset -q --hard "$MS"; mv "$hs/docs/.run-args.json" "$tmp/start-args"; slozka_startu; nova_session sess-s4; setup; r1=$rc; mv "$tmp/start-args" "$hs/docs/.run-args.json"; nova_session sess-s5; setup
[ $r1 -eq 0 ] && [ $rc -eq 0 ] && ! printf '%s' "$o" | grep -q '^srovnani:' && ok || ko "start-bez-slotu: $r1 rc=$rc $o"
# složka založená během povýšení, které nástroj vrátil: kód v main není, setup ho ohlásí a rozhodnutí nechá na člověku
slozka_startu; gh reset -q --hard "$DS"; nova_session sess-s6; setup; [ $rc -eq 0 ] && printf '%s\n' "$o" | grep -q '^pozor: nová větev ponese kód, který není v main, .*(1): [0-9a-f]* merge: vize b$' && ok || ko "start-vracene: rc=$rc $o"
gh reset -q --hard "$MS"; gh push -q origin main; slozka_startu; nova_session sess-s7; setup; [ $rc -eq 0 ] && ! printf '%s' "$o" | grep -qE '^(srovnani:|pozor: nová)' && ok || ko "start-pushnute: rc=$rc $o"

echo "orchestrate-setup: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
