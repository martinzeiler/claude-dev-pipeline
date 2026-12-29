#!/usr/bin/env bash
# dev-pipeline: setup autonomního běhu vize. Spouští orchestrátor na začátku /dev-pipeline:orchestrate.
#   orchestrate-setup.sh <cesta k vizi>
#   orchestrate-setup.sh --udrzba      údržbový běh nad stálým dokumentem docs/udrzba.md (bez něj kód 2: dokument píše
#                                      majitel ve vize session). Všechno jako u vize, jen: slug udrzba-<RRRR-MM-DD>, větev
#                                      udrzba/<RRRR-MM-DD>, marker s cesta "udrzba" a vize "docs/udrzba.md", handoff
#                                      „# Údržbový běh <slug>“ bez tabulky plánu s řádkem „cesta: údržba“ a stavem
#                                      „čeká: kolečko nad dluhem“; plán řezů se nehledá (kód 3 nenastane). Na údržbový
#                                      běh s živým markerem navazuje vždy, i přes půlnoc (slug a větev z markeru; finále
#                                      marker maže). Bez živého markeru zakládá běh se slugem dnešního dne a doběhlý běh
#                                      archivuje jako každý předchozí; další běh týž den dostane slug a větev s -2, -3, …
#                                      (větev dnešního dokončeného běhu se znovu nepoužije).
#   orchestrate-setup.sh --srovnani    srovnání doběhlé vize s hlavní větví, když se mezitím povýšil jiný běh: běh, větev
#                                      a dokument vezme z docs/handoff.md, nic nearchivuje ani nezakládá, jen vrátí marker,
#                                      smaže docs/.vize-done a stav nastaví na „čeká: srovnání s hlavní větví“. Je-li marker
#                                      živý, jen naváže a stav nechá.
# Rozdělané srovnání (otevřené sloučení, které začal scripts/srovnani.py) navázání nechá, jak je: index, strom ani větev
# nemění a necommituje, převezme jen marker a řádek session v handoffu. S jiným otevřeným sloučením setup nezačne.
# Co udělá (deterministicky, bez otázek):
#   1. ověří identitu orchestrátorské session (docs/.orchestrator-session od UserPromptSubmit hooku),
#   2. vyžaduje čistý pracovní strom (kromě vize samé, .gitignore, markerů běhu, složky řízení na dálku docs/.dalkove/
#      a .claude/settings.local.json; při navázání na tutéž vizi i docs/); větev, která teprve vznikne, nesmí odnést nepushnutý
#      kód z main (scripts/srovnani.py start, jen projekt se slotem): kód 2 s řádkem „srovnani: ceka · …“, nic se nezmění,
#   3. stav předchozí vize (handoff, journal, vize-spory, prd/, e2e/, zpráva, marker) přesune do docs/archive/<slug>/,
#      reporty z docs/reviews/ do docs/reviews/_archiv/<slug>/, z follow-ups odloží přeškrtnuté položky;
#      stejná vize = navázání, nic se nearchivuje; trvalé soubory projektu (TRVALE_SOUBORY níže) zůstávají na místě,
#   4. doplní .gitignore (a .prettierignore, když projekt prettier používá), vytvoří větev vize/<slug>, stavové soubory
#      a založí docs/follow-ups.md, docs/pojmy.md a docs/rozhodnuti.md, když chybí,
#   5. zapíše marker docs/.orchestrator-run (JSON: session_id, started, vize, slug, branch, start_commit = HEAD při startu
#      setupu před jeho commitem; started i start_commit při navázání beze změny; claude_args, claude_pid a config_dir ze souboru identity;
#      cesta = lehka | plna z řádku „**Cesta běhu:**“ vize, při navázání z řádku „cesta:“ handoffu; při navázání z jiné
#      session predchozi_session, historie_session (všechny předchozí session běhu se složkou účtu, pole {id,
#      config_dir}, nejstarší první) a převzetí běhu skriptem prevzeti-session.sh) a docs/handoff.md s řádkem „cesta:“ pod
#      stavem běhu a s tabulkou plánu z vize; smaže razítko cronu docs/.cron-od (cron kontroly stavu patřil minulé session,
#      orchestrátor založí nový a razítko zapíše sám) a záznam docs/.limit,
#   6. všechno (gitignore, vize, archiv, stavové soubory) commitne JEDNÍM commitem: projekty s pomalou
#      pre-commit bránou platí bránu jednou, ne čtyřikrát; soubor identity maže až po úspěšném commitu. Selhaný commit
#      nechá index k ručnímu commitu a řádek stavu v handoffu přepíše na „zastaveno: setup, …“ (Stop hook pak konec tahu
#      pustí); další spuštění po ručním commitu naváže a stav vrátí,
#   7. vypíše mapu sekcí vize (řádky) pro orchestrátora, stav nastavení Claude Code, na kterém běh závisí
#      (autoContinueAtUsageLimit, zápis do ~/dev-pipeline-feedback.md ze sandboxu; autocompact jen jako informace,
#      varuje nad 400k; do ~/.claude nezapisuje, jen hlásí), varování o velikosti souborů a řádek
#      „hlídač limitu: …“ (jestli se při vyčerpaném limitu účtu spustí sám).
# Návratové kódy: 0 ok · 2 chybí předpoklad (zpráva na stderr) · 3 vize nemá sekci Plán řezů (u --udrzba nenastane).
# Poslední řádek stdout je vždy „hotovo: rc=<kód>“ (úspěch, die, kód 3 i neočekávaný konec): orchestrátor pouští setup
# samotný na pozadí a výsledek čte odtud; notifikace úlohy nese kód posledního členu složeného příkazu, ne skriptu.
# Po dobu běhu drží příznak <adresář gitu>/dev-pipeline-setup-bezi (mimo pracovní strom) a maže ho při každém konci: tah
# orchestrátora končí dřív, než setup na pozadí doběhne, a Stop hook podle příznaku konec tahu pustí.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)

commit_log=""; priznak=""; zamceno=0
odemkni() { [ "$zamceno" = 0 ] || { python3 -I -c 'import fcntl; fcntl.flock(9, fcntl.LOCK_UN)'; exec 9>&-; zamceno=0; }; }
konec() { local k=$?; odemkni; [ -n "$commit_log" ] && rm -f "$commit_log"; [ -n "$priznak" ] && rm -f "$priznak"; echo "hotovo: rc=$k"; }
trap konec EXIT
die() { echo "orchestrate-setup: $*" >&2; exit 2; }

# Trvalé soubory projektu v docs/prd a docs/e2e: patří projektu napříč vizemi, takže je setup nearchivuje a odkazy na ně
# se nepřepisují (seznam dostane i odkazy-archivu.py jako argumenty). docs/e2e/pasti.md doplňuje uzavření každého řezu.
TRVALE_SOUBORY=(docs/e2e/pasti.md)
je_trvaly() { local t; for t in "${TRVALE_SOUBORY[@]}"; do [ "$t" = "$1" ] && return 0; done; return 1; }
# dokumenty adresáře, které se archivují (bez trvalých)
k_archivaci() { local g; for g in "$1"/*.md; do [ -f "$g" ] || continue; je_trvaly "$g" || printf '%s\n' "$g"; done; }

# Řádek stavu v docs/handoff.md je první řádek „stav běhu:“, stejně ho hledá Stop hook. Po selhaném commitu ho setup
# přepíše na zastaveno (jen v pracovním stromu; index zůstává k ručnímu commitu), navázání ho vrátí: bez toho by Stop hook
# se stavem „čeká“ hnal orchestrátora dál, ačkoli má říct chybu a skončit. Při navázání nese původní stav závorka.
STAV_RE='^[*_[:space:]]*stav běhu[*_[:space:]]*:'
ZAST_START="zastaveno: setup, commit archivace selhal v pre-commit bráně"
ZAST_NAVAZANI="zastaveno: setup, commit navázání selhal v pre-commit bráně"
stav_handoffu() { grep -m1 -iE "$STAV_RE" docs/handoff.md 2>/dev/null | sed -E 's/^[^:]*:[*_[:space:]]*//; s/[[:space:]]+$//'; }
prepis_stav() { # nový stav (text za „stav běhu: “)
  local n
  n=$(grep -m1 -n -iE "$STAV_RE" docs/handoff.md 2>/dev/null | cut -d: -f1)
  [ -n "$n" ] || return 1
  n="$n" t="stav běhu: $1" awk 'NR == ENVIRON["n"] + 0 { print ENVIRON["t"]; next } { print }' docs/handoff.md > docs/handoff.tmp \
    && mv docs/handoff.tmp docs/handoff.md
}
zastav_handoff() {
  local pred
  [ -f docs/handoff.md ] || return 0
  if [ "$resume" = 1 ]; then
    pred=$(stav_handoffu)
    case "$pred" in "zastaveno: setup, commit "*) return 0 ;; esac
    prepis_stav "$ZAST_NAVAZANI (předtím: ${pred})"
  else
    prepis_stav "$ZAST_START"
  fi
}
vrat_stav_handoffu() {
  local s; s=$(stav_handoffu)
  case "$s" in
    "$ZAST_NAVAZANI (předtím: "*")") s=${s#"$ZAST_NAVAZANI (předtím: "}; s=${s%)} ;;
    "zastaveno: setup, commit "*) s=$STAV_START ;;
    *) return 0 ;;
  esac
  prepis_stav "$s" && echo "handoff: stav běhu vrácen po selhaném commitu setupu (${s})"
}

proj=$(git rev-parse --show-toplevel 2>/dev/null) || die "nejsi v git repozitáři"
cd "$proj" || die "nelze vstoupit do $proj"
# HEAD při startu setupu, před jeho commitem: marker ho nese jako start_commit a kolečko s finální fází podle něj berou jen
# follow-ups vzniklé v běhu. Při navázání platí ten z markeru (níže).
head_start=$(git rev-parse -q --verify HEAD 2>/dev/null || true)
# Příznak běžícího setupu pro Stop hook (hooks/on-stop.sh): čerstvý (do 30 minut) pouští konec tahu bez blokace.
gd=$(git rev-parse --absolute-git-dir 2>/dev/null) && priznak="$gd/dev-pipeline-setup-bezi" && : > "$priznak"
[ $# -ge 1 ] || die "použití: orchestrate-setup.sh <cesta k vizi> | --udrzba | --srovnani"
now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
today=$(date +%Y-%m-%d)
# Rozdělané srovnání s hlavní větví: sloučení je v indexu a handoff ve stromě smí být směs od gitu, záhlaví se čte z commitu.
slucovany=$(git rev-parse -q --verify MERGE_HEAD 2>/dev/null || true)
slucuje=0
[ -n "$slucovany" ] && [ "$(jq -r 'select(.stav == "rozdelano" or .stav == "zacato") | .main // empty' docs/.dalkove/srovnani.json 2>/dev/null)" = "$slucovany" ] && slucuje=1
handoff_behu() { if [ "$slucuje" = 1 ]; then git show HEAD:docs/handoff.md 2>/dev/null; else cat docs/handoff.md 2>/dev/null; fi; }
# slug běhu ze záhlaví handoffu (běh vize i údržbový běh)
slug_handoffu() { handoff_behu | sed -n -E 's/^# (Běh vize|Údržbový běh)[[:space:]]*//p' | head -1; }
udrzba=0; srovnani=0
if [ "$1" = "--srovnani" ]; then
  [ $# -eq 1 ] || die "použití: orchestrate-setup.sh --srovnani (bez cesty k vizi: běh určuje docs/handoff.md)"
  srovnani=1; slug=$(slug_handoffu)
  hlavicka=$(handoff_behu | sed -n -E 's/^branch: ([^ ]+) · vize: (.+) · start: .*/\1 \2/p' | head -1)
  branch=${hlavicka%% *}; vize_rel=${hlavicka#* }; vize_in=$vize_rel; vize_abs="$proj/$vize_rel"
  { [ -n "$slug" ] && [ -n "$branch" ]; } || die "docs/handoff.md nenese běh ani jeho větev (řádek „branch: … · vize: …“): není co srovnávat"
  [ -f "$vize_abs" ] || die "dokument běhu $vize_rel z docs/handoff.md neexistuje"
  git show-ref --verify --quiet "refs/heads/$branch" || die "větev $branch běhu $slug neexistuje (nejspíš je povýšená): není co srovnávat"
  if [ -n "$(handoff_behu | sed -n '1s/^# Údržbový běh/&/p')" ]; then udrzba=1; CO="údržby"; else CO="vize"; fi
  STAV_START="čeká: srovnání s hlavní větví"
elif [ "$1" = "--udrzba" ]; then
  # Údržbový běh: místo vize stálý dokument projektu. Živý marker údržby (cesta "udrzba") znamená navázání vždy, bez
  # ohledu na datum (běh přes půlnoc; finále marker maže): slug a větev jdou z markeru. Slug s dnešním dnem se zakládá
  # jen bez živého markeru údržby.
  [ $# -eq 1 ] || die "použití: orchestrate-setup.sh --udrzba (bez cesty k vizi: údržbový běh řídí docs/udrzba.md)"
  udrzba=1; vize_in=docs/udrzba.md; vize_abs="$proj/docs/udrzba.md"; vize_rel=docs/udrzba.md
  [ -f "$vize_abs" ] || die "chybí docs/udrzba.md: stálý dokument údržbového běhu (Cíle, Ne-cíle, Mantinely a Povolení, Provozní poznámky) má majitel napsat ve vize session (/dev-pipeline:vize); tvar hlídá vize-check.py --udrzba docs/udrzba.md"
  slug=$(jq -r 'select(.cesta == "udrzba") | .slug // empty' docs/.orchestrator-run 2>/dev/null || true)
  case "$slug" in
    udrzba-?*) ;;
    *)
      # dnešní slug je obsazený, když jeho větev, archiv nebo stav v docs/ už existuje (dnešní běh doběhl a marker nemá)
      obsazeno() { git show-ref --verify --quiet "refs/heads/udrzba/${1#udrzba-}" || [ -e "docs/archive/$1" ] || [ "$(slug_handoffu)" = "$1" ]; }
      slug="udrzba-$today"; n=2
      while obsazeno "$slug"; do slug="udrzba-$today-$n"; n=$((n + 1)); done ;;
  esac
  branch="udrzba/${slug#udrzba-}"; CO="údržby"; STAV_START="čeká: kolečko nad dluhem"
else
  vize_in=$1
  case "$vize_in" in /*) vize_abs=$vize_in ;; *) vize_abs="$proj/$vize_in" ;; esac
  [ -f "$vize_abs" ] || die "vize $vize_in neexistuje"
  vize_rel=${vize_abs#"$proj"/}
  slug=$(basename "$vize_abs" .md)
  branch="vize/$slug"; CO="vize"; STAV_START="čeká: výběr prvního řezu"
fi

# 1. identita session
sess_file="docs/.orchestrator-session"
[ -f "$sess_file" ] || die "chybí $sess_file: /dev-pipeline:orchestrate musí uživatel napsat jako prompt (hook si z něj uloží session_id); spuštěno jinak se běh nemá čeho chytit"
sid=$(jq -r '.session_id // empty' "$sess_file" 2>/dev/null)
[ -n "$sid" ] || die "$sess_file neobsahuje session_id"
# příkazová řádka procesu claude, jeho PID a CLAUDE_CONFIG_DIR (zapisuje hook prompt-submit.sh; hook běží mimo sandbox,
# setup v Bash sandboxu ps nevidí): jdou do markeru, hlídač limitu účtu podle nich session restartuje pod jiným účtem
claude_args=$(jq -r '.claude_args // empty' "$sess_file" 2>/dev/null)
claude_pid=$(jq -r '.claude_pid // empty' "$sess_file" 2>/dev/null)
config_dir=$(jq -r '.config_dir // empty' "$sess_file" 2>/dev/null)

# 2. čistý strom (vize, .gitignore, markery a stavové soubory běhu smí být rozpracované), pak gitignore a vize do indexu.
# Navázání na tutéž vizi (marker nese její slug, typicky nová session po restartu): rozpracované smí být celé docs/.
# Uzavření řezu dokumenty běhu necommituje (commituje je další řez), takže mezi bloky v nich vždy něco leží; přibalí je
# commit navázání. Kód mimo docs/ start dál zastaví. Výjimka je .claude/settings.local.json: Claude Code do něj zapisuje
# udělená oprávnění i během práce, takže sledovaný gitem je rozpracovaný pořád; start nezastaví, setup jen řekne, že do
# gitu nepatří (commit setupu ho nebere).
navazani=0
[ -f docs/.orchestrator-run ] && [ "$(jq -r '.slug // empty' docs/.orchestrator-run 2>/dev/null)" = "$slug" ] && navazani=1
if [ -n "$slucovany" ]; then
  { [ "$slucuje" = 1 ] && [ "$navazani$srovnani" != 00 ] && [ "$(git symbolic-ref -q --short HEAD)" = "$branch" ]; } \
    || die "ve stromě je otevřené sloučení ${slucovany:0:8}, které k navázání běhu $slug nepatří: dokonči ho nebo zruš a spusť setup znovu"
fi
bez_docs_navazani() { if [ "$navazani" = 1 ] || [ "$srovnani" = 1 ]; then grep -v -E '^.. "?docs/' || true; else cat; fi; }
dirty=$(git status --porcelain --untracked-files=all | grep -v -E ' docs/(\.orchestrator-session|\.orchestrator-run|\.vize-done|\.review-passed|\.deploy-unlocked|\.verify-passed|\.cron-od|\.kontext\.jsonl|\.run-args\.json|\.stavba-[^/]*\.json|\.prd-[^/]*\.json|\.kolecko\.json|\.vysledek-stavba-[^/]*\.json|\.vysledek-kolecko\.json|\.limit|\.hlidac|\.hlidac\.log|\.dalkove/|\.vyhled/|reviews/)' \
  | grep -v -E '^.. \.gitignore$' | grep -v -E '^.. "?\.claude/settings\.local\.json"?$' | grep -v -F -- " $vize_rel" | grep -v -F -- " docs/vize/$slug/" | bez_docs_navazani || true)
[ -z "$dirty" ] || [ "$slucuje" = 1 ] || die "pracovní strom není čistý, běh startuje z čistého stavu (při navázání na tutéž vizi smí být rozpracované jen docs/):
$dirty"
git ls-files --error-unmatch .claude/settings.local.json >/dev/null 2>&1 \
  && echo "pozor: .claude/settings.local.json je sledovaný gitem a mění se s oprávněními, vyřaď ho z gitu"
# Větev založená uprostřed povýšení jiného běhu by si odnesla jeho sloučení, i kdyby ho nástroj projektu potom vrátil. Ptá se jen
# start běhu (větev ještě není) a dřív, než setup cokoli změní; nepushnutá vize a jiné commity jen s dokumenty projdou.
if [ "$srovnani" = 0 ] && ! git show-ref --verify --quiet "refs/heads/$branch"; then
  start=$(python3 -I "$here/srovnani.py" start "$proj" 2>&1); kod=$?
  printf '%s\n' "$start" | grep -E '^(pozor:|srovnani: ceka )'
  [ $kod -ne 3 ] || die "main nese nepushnutý kód (řádek srovnani: výš) a nová větev $branch by si ho odnesla; až bude pushnutý, spusť setup znovu"
  [ $kod -eq 0 ] || echo "pozor: kontrola nepushnutého kódu v main neproběhla: $(printf '%s\n' "$start" | tail -1)"
fi
# Strop souběžných běhů na tomto počítači (DEV_PIPELINE_BEHU_NA_STROJI, výchozí 1): živé markery v ostatních pracovních složkách
# téhož repozitáře. Běh, který stojí (zastaveno, čeká na připomínky) nebo skončil, se nepočítá, navázání na vlastní běh se neptá.
# Zastavení, které se za chvíli obnoví samo („(obnova cronem)“: nepushnutá hlavní větev, výpadek platformy), místo drží dál: po
# obnově by jinak běžely dva. Limit účtu a odklad nasazení na víc než hodinu místo pouští.
# Běhy jiných projektů odtud vidět nejsou, stroj před nimi drží jen fronta těžkých příkazů. Srovnání hotové vize se jen ohlásí:
# lidé na ně čekají a nic velkého nestaví. Od počítání po zápis markeru a handoffu drží setup zámek společný všem složkám
# (flock na deskriptoru 9, po pádu ho pustí jádro), jinak by dva souběžné starty strop přešly oba.
strop_behu=${DEV_PIPELINE_BEHU_NA_STROJI:-1}
case "$strop_behu" in ''|0|*[!0-9]*) strop_behu=1 ;; esac
stoji_beh() { # $1 = text stavu běhu; 0 = místo ve stropu nedrží
  case "$1" in [Hh]otovo*) return 0 ;; [Zz]astaveno*) ;; *) return 1 ;; esac
  case "$1" in *'(obnova cronem)'*) ;; *) return 0 ;; esac
  case "$1" in *'limit účtu'*) return 0 ;; esac
  python3 -I -c '
import datetime, re, sys
m = re.search(r"\d{4}-\d\d-\d\dT\d\d:\d\d(?::\d\d)?(?:\.\d+)?(Z|[+-]\d\d:?\d\d)?", sys.argv[1])
if not m:
    sys.exit(1)
zona = (m.group(1) or "").replace("Z", "+0000").replace(":", "")
kdy = datetime.datetime.strptime(m.group(0)[:16] + zona, "%Y-%m-%dT%H:%M" + ("%z" if zona else "")).timestamp()
sys.exit(0 if kdy > datetime.datetime.now().timestamp() + 3600 else 1)' "$1" 2>/dev/null
}
if [ "$navazani" = 0 ]; then
  if { exec 9>"$(git rev-parse --git-common-dir)/dev-pipeline-setup.zamek"; } 2>/dev/null; then
    zamceno=1
    python3 -I -c '
import fcntl, sys, time
for _ in range(300):
    try:
        fcntl.flock(9, fcntl.LOCK_EX | fcntl.LOCK_NB)
        sys.exit(0)
    except OSError:
        time.sleep(0.2)
sys.exit(1)' || die "v jiné pracovní složce projektu běží setup déle než minutu; počkej na jeho konec a spusť setup znovu"
  else echo "pozor: zámek setupu nejde založit, strop běhů neplatí pro dva starty naráz"; fi
  bezi=""; behu=0
  while IFS= read -r slozka; do
    [ "$slozka" -ef "$proj" ] && continue
    [ -f "$slozka/docs/.orchestrator-run" ] || continue
    stav_jineho=$(grep -m1 -iE "$STAV_RE" "$slozka/docs/handoff.md" 2>/dev/null | sed -E 's/^[^:]*:[[:space:]*_]*//')
    stoji_beh "$stav_jineho" && continue
    behu=$((behu + 1)); bezi="$bezi
$(jq -r '.slug // "?"' "$slozka/docs/.orchestrator-run" 2>/dev/null) ve složce $slozka (stav běhu: ${stav_jineho:-neuveden})"
  done < <(git worktree list --porcelain 2>/dev/null | sed -n 's/^worktree //p')
  if [ "$behu" -ge "$strop_behu" ]; then
    nad_strop="na tomto počítači už běží běhů: $behu, strop je $strop_behu (proměnná DEV_PIPELINE_BEHU_NA_STROJI):$bezi"
    [ "$srovnani" = 1 ] || die "$nad_strop
Počkej na jeho konec nebo zastavení, nebo strop zvedni, když stroj víc běhů unese."
    echo "pozor: $nad_strop"
  fi
fi
obsah=""
if [ "$slucuje" = 0 ]; then
  gi_changed=0
  # docs/.kontext.jsonl píše hlídač kontextu (a session-start-handoff compacty orchestrátora), docs/.run-args.json a args bloků
  # (docs/.stavba-*.json, docs/.prd-*.json, docs/.kolecko.json) orchestrátor přes scripts/args-bloku.py; bloky je čtou
  # načítacím agentem a po compactu z nich orchestrátor navazuje. docs/.vysledek-stavba-*.json píše uzavření řezu (i seznamy
  # zastaveného bloku, -zastaveno.json), docs/.vysledek-kolecko.json závěr kolečka.
  # docs/e2e/*-vykon/ jsou surové výstupy měřidel (JSON, HAR, snímky); do commitu jde jen doklad se souhrnem.
  # docs/.cron-od je razítko cronu kontroly stavu (epocha v sekundách): píše ho orchestrátor po CronCreate, čte Stop hook.
  # docs/.limit píše hook StopFailure (chyba API session běhu), docs/.hlidac a docs/.hlidac.log hlídač limitu účtu.
  # docs/.dalkove/ je složka řízení na dálku (scripts/dalkove.py): stav, otázky, odpovědi a hlášení session, snímky ze slotu
  # a zadání od bota. Vzniká už při registraci session (před setupem) a píše se do ní celý běh, strom kvůli ní špinavý není.
  # docs/.vyhled/ nese dokumenty řezu, který se teprve bude stavět (projekt se zkušebním slotem): scripts/args-bloku.py je před stavbou přesune.
  for e in docs/.orchestrator-run docs/.orchestrator-session docs/.deploy-unlocked docs/.vize-done docs/.review-passed docs/.verify-passed docs/.cron-od docs/.limit docs/.hlidac docs/.hlidac.log docs/.dalkove/ docs/.vyhled/ docs/reviews/ docs/.kontext.jsonl docs/.run-args.json "docs/.stavba-*.json" "docs/.prd-*.json" docs/.kolecko.json "docs/.vysledek-stavba-*.json" docs/.vysledek-kolecko.json "docs/e2e/*-vykon/" "CLAUDE-SECURITY-*/"; do
    grep -qxF -- "$e" .gitignore 2>/dev/null || { echo "$e" >> .gitignore; gi_changed=1; }
  done
  if [ "$gi_changed" = 1 ] || [ -n "$(git status --porcelain -- .gitignore)" ]; then git add .gitignore; obsah="$obsah gitignore"; fi
  # .prettierignore: stavové soubory běhu a výstupy agentů, když projekt prettier používá. Píší je agenti za běhu;
  # formátovací pre-check deploye by je přeformátoval a necommitnutou práci orchestrátora zničil.
  if ls .prettierrc* >/dev/null 2>&1 || grep -q '"prettier"' package.json 2>/dev/null; then
    pi_changed=0
    for e in docs/handoff.md docs/journal.md docs/vize-spory.md docs/follow-ups.md docs/zaverecna-zprava.md docs/prd/ docs/e2e/ docs/reviews/ docs/archive/; do
      if ! grep -qxF -- "$e" .prettierignore 2>/dev/null; then
        [ "$pi_changed" = 0 ] && printf '\n# dev-pipeline: stavové soubory běhu a výstupy agentů (píší je agenti za běhu; přeformátování by zničilo necommitnutou práci)\n' >> .prettierignore
        echo "$e" >> .prettierignore; pi_changed=1
      fi
    done
    if [ "$pi_changed" = 1 ]; then git add .prettierignore; obsah="$obsah prettierignore"; echo "prettierignore: doplněny stavové soubory běhu"; fi
  fi
  if [ -n "$(git status --porcelain -- "$vize_rel" "docs/vize/$slug" 2>/dev/null)" ]; then
    git add -- "$vize_rel"; [ -d "docs/vize/$slug" ] && git add -- "docs/vize/$slug"
    if [ "$udrzba" = 1 ]; then obsah="$obsah dokument údržby"; else obsah="$obsah vize"; fi
  fi
fi

# 3. předchozí běh
old_slug=""
resume=0
if [ -f docs/.orchestrator-run ]; then
  old_slug=$(jq -r '.slug // empty' docs/.orchestrator-run 2>/dev/null || true)
fi
if [ -z "$old_slug" ]; then
  first_prd=$(ls docs/prd/*.md 2>/dev/null | head -1 || true)
  if [ -n "$first_prd" ]; then
    old_slug=$(sed -n 's/^vize:[[:space:]]*//p' "$first_prd" | head -1 | xargs -n1 basename 2>/dev/null | sed 's/\.md$//')
  fi
fi
if [ -z "$old_slug" ] && [ -f docs/handoff.md ]; then
  old_slug=$(slug_handoffu)
fi
[ "$srovnani$slucuje" = 00 ] || old_slug=$slug
stare=""
for f in docs/handoff.md docs/journal.md docs/vize-spory.md docs/zaverecna-zprava.md docs/.orchestrator-run; do [ -e "$f" ] && stare="$stare $f"; done
[ -n "$(k_archivaci docs/prd)" ] && stare="$stare docs/prd"
[ -n "$(k_archivaci docs/e2e)" ] && stare="$stare docs/e2e"

if [ -n "$stare" ]; then
  if [ "$old_slug" = "$slug" ]; then
    resume=1
    if [ "$udrzba" = 1 ]; then echo "navázání: v projektu běží údržbový běh ($slug), nic se nearchivuje"
    else echo "navázání: v projektu je stav téže vize ($slug), nic se nearchivuje"; fi
  else
    [ -n "$old_slug" ] || old_slug="predchozi-$today"
    arch="docs/archive/$old_slug"
    # Odkazy z kódu a z follow-ups na docs/prd a docs/e2e minulých vizí přepíše na archiv vize, ve které vznikly, dřív než
    # se dokumenty přesunou: jinak pre-commit brána odmítne commit setupu kvůli odkazům na přesunuté soubory, nebo odkaz
    # tiše ukazuje na stejnojmenný dokument pozdější vize. Změny skript dá do indexu.
    python3 -I "$here/odkazy-archivu.py" "$proj" "$old_slug" "$vize_rel" "${TRVALE_SOUBORY[@]}" || echo "odkazy na archiv: kontrola selhala, odkazy zůstaly beze změny"
    mkdir -p "$arch"
    for f in $stare; do
      base=$(basename "$f")
      if [ -d "$f" ]; then
        mkdir -p "$arch/$base"
        for g in "$f"/*.md; do
          je_trvaly "$g" && continue
          if git ls-files --error-unmatch "$g" >/dev/null 2>&1; then git mv -k "$g" "$arch/$base/"; else mv "$g" "$arch/$base/"; fi
        done
      else
        if git ls-files --error-unmatch "$f" >/dev/null 2>&1; then git mv -k "$f" "$arch/$base"; else mv "$f" "$arch/$base"; fi
      fi
    done
    if [ -f docs/follow-ups.md ] && grep -q '~~' docs/follow-ups.md; then
      python3 -I "$here/follow-ups.py" odloz "$proj" "$arch/follow-ups-uzavrene.md" || echo "follow-ups: odložení uzavřených položek selhalo, zůstaly v seznamu"
    fi
    rm -f docs/.vize-done docs/.review-passed docs/.deploy-unlocked
    # reporty předchozí vize (gitignorované) stranou, ať se jména řezů dvou vizí v docs/reviews nemíchají
    if ls docs/reviews/*.md >/dev/null 2>&1; then
      mkdir -p "docs/reviews/_archiv/$old_slug"
      mv docs/reviews/*.md "docs/reviews/_archiv/$old_slug/" 2>/dev/null || true
      echo "reporty: docs/reviews/*.md → docs/reviews/_archiv/$old_slug/"
    fi
    # dokumenty řezů, které předchozí vize už nepostavila: řez téhož čísla nové vize by se s nimi pletl
    if [ -d docs/.vyhled ]; then
      mkdir -p "docs/reviews/_archiv/$old_slug"; rm -rf "docs/reviews/_archiv/${old_slug:?}/vyhled"
      mv docs/.vyhled "docs/reviews/_archiv/$old_slug/vyhled"
    fi
    # měření kontextu a args bloků předchozí vize (gitignorované) tamtéž: souhrn kontextu v co-dela i args po compactu
    # patří jen k běžící vizi
    for f in docs/.kontext.jsonl docs/.run-args.json docs/.stavba-*.json docs/.prd-*.json docs/.kolecko.json docs/.vysledek-stavba-*.json docs/.vysledek-kolecko.json; do
      [ -f "$f" ] || continue
      mkdir -p "docs/reviews/_archiv/$old_slug"; mv "$f" "docs/reviews/_archiv/$old_slug/${f#docs/.}"
    done
    git add -A docs/archive docs/follow-ups.md 2>/dev/null
    git add -A docs/prd docs/e2e docs/handoff.md docs/journal.md docs/vize-spory.md docs/zaverecna-zprava.md 2>/dev/null
    obsah="$obsah archiv:$old_slug"
    echo "archiv: $old_slug → $arch"
  fi
fi

# 4. větev, stavové soubory
if [ "$slucuje" = 0 ]; then
  if git show-ref --verify --quiet "refs/heads/$branch"; then
    git checkout -q "$branch" || die "přepnutí na $branch selhalo (rozpracované změny vize/gitignore se s větví bijí); commitni je ručně a spusť setup znovu"
  else
    git checkout -q -b "$branch" || die "vytvoření větve $branch selhalo"
  fi
  echo "větev: $branch"

  mkdir -p docs/prd docs/e2e docs/reviews
  [ -f docs/follow-ups.md ] || printf '# Follow-ups\n\nKontinuální backlog napříč vizemi. Jedna odrážka = jedna položka: `[řez NN · <oblast>] [<osud>] text` (osud: rozhodnutí, oprava, nápad, obsah); vyřešené se přeškrtávají s `VYŘEŠENO <datum>: <čím>`. Přehled dává `scripts/follow-ups.py <cwd>` z pluginu, celý soubor nikdo nečte.\n' > docs/follow-ups.md
  # Slovník a rozhodnutí projektu (TVAR-DOKUMENTU, sekce Pojmy a rozhodnutí): píše je vize session (pojmy i sklizeň běhu),
  # během běhu jsou jen ke čtení; paměť Claude Code tím přestává být úložištěm rozhodnutí.
  [ -f docs/pojmy.md ] || printf '# Pojmy projektu\n\nTermíny projektu, u každého 1–2 věty bez cest k souborům. Píše vize session a sklizeň běhu (nové termíny z kostry PRD); během běhu jen ke čtení.\n' > docs/pojmy.md
  [ -f docs/rozhodnuti.md ] || printf '# Rozhodnutí projektu\n\nDatovaná rozhodnutí s „proč“ a „místo čeho“ (R1, R2, …). Nové rozhodnutí staré označí „překonáno <datum> kým“, nikdy ho nepřepíše. Píše jen vize session; během běhu jen ke čtení.\n' > docs/rozhodnuti.md
  if [ "$udrzba" = 1 ]; then deniku="údržbového běhu"; sporu="k údržbovému běhu"; else deniku="běhu vize"; sporu="k vizi"; fi
  [ -f docs/journal.md ] || printf '# Deník %s %s\n\nZačátek %s.\n' "$deniku" "$slug" "$today" > docs/journal.md
  [ -f docs/vize-spory.md ] || printf '# Spory a předpoklady %s %s\n\nZapisuje kdokoli v běhu. Formát: datum | řez | agent · Rozpor · Jak jsem se zachoval · Co by to rozhodlo.\n' "$sporu" "$slug" > docs/vize-spory.md
fi

# 5. marker a handoff
# start_commit: nový běh = HEAD při startu setupu; navázání = hodnota z markeru téže vize. Marker bez pole (běh začal na
# starší verzi pluginu, nebo marker někdo smazal) ho dostane z historie: rodič commitu „běh: start vize <slug>“
# (u údržbového běhu „běh: start údržby <slug>“).
m_stary() { [ "$navazani" = 1 ] && jq -r "$1 // empty" docs/.orchestrator-run 2>/dev/null; }
if [ "$resume" = 1 ]; then
  start_commit=$(m_stary '.start_commit')
  if [ -z "$start_commit" ]; then
    while IFS=' ' read -r h predmet; do
      case "$predmet" in "běh: start $CO $slug"|"běh: start $CO $slug ("*) start_commit=$(git rev-parse -q --verify "$h^" 2>/dev/null || true); break ;; esac
    done < <(git log --format='%H %s' -F --grep="běh: start $CO $slug" 2>/dev/null)
    if [ -n "$start_commit" ]; then echo "marker: start_commit doplněn z historie (${start_commit:0:8}, rodič commitu startu běhu)"
    else echo "pozor: start běhu se nepodařilo určit (marker nemá start_commit a commit startu běhu v historii není)"; fi
  fi
else
  start_commit=$head_start
fi
# Cesta běhu (lehka | plna; údržbový běh má vždy udrzba): určuje složení finální fáze. Nový běh ji bere z řádku
# „**Cesta běhu:** lehká | plná (…)“ vize (první slovo za značkou, bez ohledu na velikost písmen; vize bez řádku je plná).
# Při navázání platí řádek „cesta:“ handoffu, kam přechod na plnou zapisuje orchestrátor; handoff bez řádku je plná
# a řádek dostane. Marker nese cestu bez diakritiky, handoff česky hned pod řádkem stavu.
cesta_cz() { case "$1" in lehka) printf 'lehká' ;; udrzba) printf 'údržba' ;; *) printf 'plná' ;; esac; }
if [ "$udrzba" = 1 ]; then
  cesta=udrzba; cesta_odkud="údržbový běh"
elif [ "$resume" = 1 ] && [ -f docs/handoff.md ]; then
  radek_cesty=$(handoff_behu | grep -m1 -E '^cesta:' || true)
  case "$(printf '%s' "${radek_cesty#cesta:}" | sed 's/^[[:space:]]*//')" in
    [Ll][Ee][Hh][Kk]*) cesta=lehka ;;
    údržba*|udrzba*) cesta=udrzba ;;
    *) cesta=plna ;;
  esac
  cesta_odkud="z handoffu"; [ -n "$radek_cesty" ] || cesta_odkud="handoff řádek cesta: neměl"
else
  radek_cesty=$(sed -n 's/.*\*\*Cesta běhu:\*\*[[:space:]]*//p' "$vize_abs" | head -1)
  case "$radek_cesty" in [Ll][Ee][Hh][Kk]*) cesta=lehka ;; *) cesta=plna ;; esac
  cesta_odkud="z vize"; grep -qF '**Cesta běhu:**' "$vize_abs" || cesta_odkud="vize řádek Cesta běhu nemá"
fi
echo "cesta běhu: $(cesta_cz "$cesta") (${cesta_odkud})"
# Navázání z jiné session (restart stroje, jiný účet): převzetí dělá týž skript jako hooky po /login. Staré ID jde do
# predchozi_session, řádek session: v handoffu dostane nové a běhy Workflow staré session se propojí do adresáře nové
# (obnova přes resumeFromRunId hledá journal jen tam); vypíše řádek „převzetí: …“.
# Marker vede historii předchozích session běhu i se složkou účtu každé z nich (historie_session, nejstarší první):
# čte ji co-dela.sh (cena běhu přes všechny session), hooky subagentů (agent rozběhnutý před převzetím) a opakované
# převzetí. Připisuje ji skript převzetí; když selže, připíše starou session setup.
predchozi=$(m_stary '.predchozi_session')
stara_session=$(m_stary '.session_id'); stary_config=$(m_stary '.config_dir'); prevzato=""
if [ -n "$stara_session" ] && [ "$stara_session" != "$sid" ]; then
  if [ -n "$config_dir" ]; then CLAUDE_CONFIG_DIR="$config_dir" bash "$here/prevzeti-session.sh" "$proj" "$sid"
  else bash "$here/prevzeti-session.sh" "$proj" "$sid"; fi
  case $? in 0|3) ;; *) echo "převzetí: skript převzetí selhal, marker zapíše setup, běhy Workflow staré session propojeny nejsou" ;; esac
  predchozi=$stara_session; prevzato=$stara_session
fi
historie='[]'
if [ "$navazani" = 1 ]; then
  historie=$(jq -c '.historie_session // (if (.predchozi_session // "") != "" and .predchozi_session != .session_id then [{id: .predchozi_session, config_dir: (.config_dir // "")}] else [] end) | if type == "array" then . else [] end' docs/.orchestrator-run 2>/dev/null) || historie='[]'
  [ -n "$historie" ] || historie='[]'
fi
# started je začátek běhu, ne poslední navázání: závěrečná zpráva z něj počítá délku běhu
started=$(m_stary '.started'); started=${started:-$now}
jq -n --arg s "$sid" --arg t "$started" --arg v "$vize_rel" --arg g "$slug" --arg b "$branch" --arg sc "$start_commit" \
  --arg ps "$predchozi" --arg ca "$claude_args" --arg cp "$claude_pid" --arg cd "$config_dir" --arg ce "$cesta" \
  --argjson hs "$historie" --arg pz "$prevzato" --arg pc "$stary_config" \
  '($hs | map(select(.id != $s)) | if $pz != "" and ((last | .id?) != $pz) then map(select(.id != $pz)) + [{id:$pz, config_dir:$pc}] else . end) as $h
   | {session_id:$s, started:$t, vize:$v, slug:$g, branch:$b} + (if $sc == "" then {} else {start_commit:$sc} end)
   + {cesta:$ce} + (if $ps == "" then {} else {predchozi_session:$ps} end)
   + {claude_args:$ca, claude_pid:($cp | tonumber? // null), config_dir:$cd}
   + (if ($h | length) > 0 then {historie_session:$h} else {} end)' > docs/.orchestrator-run
# Razítko cronu patřilo minulé session (cron je vázaný na proces): orchestrátor po setupu zakládá nový a razítko zapíše sám.
# Záznam chyby API docs/.limit patřil minulému tahu: hlídač limitu ho po navázání nemá vyřizovat.
rm -f docs/.cron-od docs/.limit
# Razítko hlídače limitu z minulého běhu (čekání na reset, vyřízený limit) do nového běhu nepatří: nový hlídač by podle něj
# po „resetu“ zasáhl do session, která s tím čekáním nemá nic společného. Razítko živého hlídače zůstává (hlídač se tím
# neshazuje a razítko si každý průchod píše sám); při navázání zůstává taky.
if [ "$resume" = 0 ] && [ -f docs/.hlidac ]; then
  hlidac_pid=$(sed -n 's/^pid=\([0-9][0-9]*\)$/\1/p' docs/.hlidac 2>/dev/null | head -1)
  { [ -n "$hlidac_pid" ] && kill -0 "$hlidac_pid" 2>/dev/null; } || rm -f docs/.hlidac
fi

rc=0
if [ "$slucuje" = 1 ]; then
  rm -f docs/.vize-done
  sed -i '' -E "s/^(session:).*/\1 $sid/" docs/handoff.md 2>/dev/null || true
  echo "srovnání: sloučení ${slucovany:0:8} je rozdělané, setup nic necommituje; kde stojí, řekne scripts/srovnani.py stav"
elif [ "$resume" = 1 ] && [ -f docs/handoff.md ]; then
  vrat_stav_handoffu
  if [ "$srovnani" = 1 ]; then
    rm -f docs/.vize-done
    [ "$navazani" = 1 ] || prepis_stav "$STAV_START"
  fi
  sed -i '' -E "s/^(session:).*/\1 $sid/" docs/handoff.md 2>/dev/null || true
  if ! grep -q -E '^cesta:' docs/handoff.md; then
    n=$(grep -m1 -n -iE "$STAV_RE" docs/handoff.md 2>/dev/null | cut -d: -f1)
    n="${n:-1}" t="cesta: $(cesta_cz "$cesta")" awk '{ print } NR == ENVIRON["n"] + 0 { print ENVIRON["t"] }' docs/handoff.md > docs/handoff.tmp \
      && mv docs/handoff.tmp docs/handoff.md
  elif [ "$udrzba" = 1 ] && ! grep -q -E '^cesta:[[:space:]]*údržba' docs/handoff.md; then
    # údržbový běh jinou cestu nemá: řádek, který ji neříká, se srovná
    awk '!hotovo && /^cesta:/ { print "cesta: údržba"; hotovo = 1; next } { print }' docs/handoff.md > docs/handoff.tmp && mv docs/handoff.tmp docs/handoff.md
  fi
  echo "handoff: ponechán (navázání), $(wc -c < docs/handoff.md | tr -d ' ') B"
  git add docs/handoff.md 2>/dev/null
  if [ "$navazani$srovnani" != 00 ] && [ -n "$(git status --porcelain -- docs/ 2>/dev/null)" ]; then git add -A -- docs/; obsah="$obsah dokumenty běhu"; fi
  zprava="běh: navázání $CO $slug"; [ "$srovnani" = 1 ] && zprava="běh: srovnání $CO $slug"
elif [ "$udrzba" = 1 ]; then
  # Údržbový běh nemá řezy: handoff bez tabulky plánu, první krok je kolečko nad dluhem (skills/orchestrate/UDRZBA.md).
  {
    printf '# Údržbový běh %s\n' "$slug"
    printf 'stav běhu: %s\ncesta: údržba\n' "$STAV_START"
    printf 'branch: %s · vize: %s · start: %s\nsession: %s\n\n' "$branch" "$vize_rel" "$today" "$sid"
    printf '## Změny plánu\n\n(zatím žádné)\n\n## Poznámky pro navázání\n\n(prázdné)\n'
  } > docs/handoff.md
  echo "handoff: nový, $(wc -c < docs/handoff.md | tr -d ' ') B, údržbový běh bez tabulky plánu"
  zprava="běh: start $CO $slug"
else
  # Sekce „Plán řezů“ končí až na nadpisu stejné nebo vyšší úrovně (podnadpisy uvnitř ji nekončí, jinak by parser
  # skončil na prvním podnadpisu a hlásil PLÁN NENALEZEN). Plán je tabulka se sloupcem „#“; sekce může mít i jiné tabulky.
  sekce=$(awk 'BEGIN{p=0;lvl=0} /^#{1,4} /{ if (p) { match($0,/^#+/); if (RLENGTH<=lvl) exit } else if (tolower($0) ~ /pl[aá]n [rř]ez/) { match($0,/^#+/); lvl=RLENGTH; p=1; next } } p{print}' "$vize_abs")
  plan=$(printf '%s\n' "$sekce" | awk '
    function konec() { if (inb) { if (chosen == "" && first ~ /^\|[[:space:]]*#[[:space:]]*\|/) chosen = blk; else if (fallback == "" && n >= 3) fallback = blk } inb = 0; blk = ""; n = 0 }
    /^\|/ { if (!inb) { inb = 1; first = $0 } blk = blk $0 "\n"; n++; next }
    { konec() }
    END { konec(); printf "%s", (chosen != "" ? chosen : fallback) }')
  radku=$(printf '%s\n' "$plan" | grep -c '^|' || true)
  if [ -z "$plan" ] || [ "$radku" -lt 3 ]; then
    plan="PLÁN NENALEZEN: vize nemá sekci „Plán řezů“ s tabulkou. Bez plánu běh nestartuje; doplň ho ve /vize session."
    rc=3
  fi
  {
    printf '# Běh vize %s\n' "$slug"
    printf 'stav běhu: %s\ncesta: %s\n' "$STAV_START" "$(cesta_cz "$cesta")"
    printf 'branch: %s · vize: %s · start: %s\nsession: %s\n\n' "$branch" "$vize_rel" "$today" "$sid"
    printf '## Plán (živá kopie; výchozí z vize, sloupec stav a pozn. vede orchestrátor)\n\n%s\n\n' "$plan"
    printf '## Změny plánu\n\n(zatím žádné)\n\n## Poznámky pro navázání\n\n(prázdné)\n'
  } > docs/handoff.md
  echo "handoff: nový, $(wc -c < docs/handoff.md | tr -d ' ') B, řádků plánu: $((radku > 2 ? radku - 2 : 0))"
  zprava="běh: start $CO $slug"
fi
odemkni
# 6. jediný commit: gitignore + vize + archiv + stavové soubory
if [ "$udrzba" = 1 ]; then NAVAZE="běh naváže"; else NAVAZE="vizi naváže"; fi
[ "$slucuje" = 1 ] || git add docs/handoff.md docs/journal.md docs/vize-spory.md docs/follow-ups.md docs/pojmy.md docs/rozhodnuti.md 2>/dev/null
if [ "$slucuje" = 0 ] && ! git diff --cached --quiet; then
  [ -n "$obsah" ] && zprava="$zprava (${obsah# })"
  # Výstup hooku jde přes soubor, opakování se rozhoduje podle něj: stráž blízko limitu padá timeoutem ve vlastní plné suitě
  # a samostatně prochází. Opakuje se jednou a jen tehdy, když je timeout jediné selhání: řádek s Test timed out je, žádná
  # asertace ani jiná chyba a řádků FAIL nejvýš tolik co timeoutů. ERR_PNPM_…_FAIL není test.
  commit_log=$(mktemp "${TMPDIR:-/tmp}/setup-commit.XXXXXX") || { zastav_handoff; die "nelze založit dočasný soubor pro výstup commitu; index zůstal připravený, commitni ho zprávou „${zprava}“ a spusť setup znovu: ${NAVAZE}"; }
  zkus_commit() { local k; [ -n "$priznak" ] && touch "$priznak"; git commit -q -m "$zprava" > "$commit_log" 2>&1; k=$?; cat "$commit_log"; return $k; }
  jen_timeout() {
    awk '/Test timed out/ { t++; next }
      /AssertionError|expect\(received\)|Error:|Unhandled|error TS[0-9]/ { jine++ }
      /(^|[^A-Z_])FAIL([^A-Z_]|$)/ { f++ }
      END { exit !(t > 0 && !jine && f <= t) }' "$commit_log"
  }
  commit_ok=0
  if zkus_commit; then commit_ok=1
  elif jen_timeout; then
    echo "commit: timeout v plné suitě, přeměř; commit se jednou opakuje"
    zkus_commit && commit_ok=1
  fi
  if [ "$commit_ok" = 0 ]; then
    predpona=""; jen_timeout && predpona="timeout v plné suitě, přeměř; opakovaný commit spadl taky. "
    zastav_handoff
    die "${predpona}commit selhal (pre-commit brána?). Archiv, stavové soubory a přepsané odkazy zůstaly v indexu a handoff nese „stav běhu: zastaveno: setup“. Orchestrátor kód needituje: když bránu shodilo místo, které přepsala archivace (řádky „odkazy na archiv“ a „pozor:“ výše), dej ho opravit agentovi dev-pipeline:fix s výstupem brány; jinou příčinu řekni uživateli a skonči. Po opravě přidej opravené soubory do indexu (git add <soubory>) a commitni na pozadí zprávou „${zprava}“, pak spusť setup znovu: ${NAVAZE} a stav vrátí."
  fi
  echo "commit: $zprava"
fi
# Soubor identity až po úspěšném commitu: po selhaném commitu z něj další spuštění setupu v téže session čte session_id.
rm -f "$sess_file"

# 7. mapa sekcí vize: orchestrátor čte sekce po řádcích (sed -n), Funkční požadavky a Tvar UI jsou pro PRD agenty;
# dokument údržby čte orchestrátor celý
if [ "$udrzba" = 1 ]; then echo "sekce dokumentu údržby $vize_rel (řádky od-do; orchestrátor čte celý dokument):"
else echo "sekce vize (řádky od-do; orchestrátor čte všechny kromě označených, ty jsou pro PRD agenty):"; fi
awk '/^## /{ if (h != "") vypis(st, NR - 1, h); st = NR; h = $0 } END { if (h != "") vypis(st, NR, h) }
  function vypis(a, b, t,   l) { l = tolower(t); printf "  %d-%d  %s%s\n", a, b, t, (l ~ /funk|tvar ui|ui plochy/ ? "   (PRD agentům, orchestrátor nečte)" : "") }' "$vize_abs"

# nastavení Claude Code, na kterém běh závisí: jen kontrola a výpis, skript do ~/.claude nezapisuje
cfgdir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"; sfile="$cfgdir/settings.json"; chybi=""
if [ "$(jq -r '.autoContinueAtUsageLimit // empty' "$sfile" 2>/dev/null)" = "true" ]; then echo "nastavení: autoContinueAtUsageLimit: true"
else echo "nastavení: autoContinueAtUsageLimit CHYBÍ (Workflow po usage limitu nepokračuje): do $sfile přidej \"autoContinueAtUsageLimit\": true"; chybi="$chybi;autoContinueAtUsageLimit"; fi
# Zápis do feedback souboru: sandbox může zapínat i projekt (.claude/settings.local.json) a user settings pak allowWrite
# nemají; setup běží v témže sandboxu jako orchestrátor, takže zkušební zápis měří přesně to, co orchestrátor potká.
fb="$HOME/dev-pipeline-feedback.md"
if [ -e "$fb" ]; then { : >> "$fb"; } 2>/dev/null; fbrc=$?
else { : >> "$fb"; } 2>/dev/null; fbrc=$?; [ "$fbrc" = 0 ] && rm -f "$fb"; fi
if [ "$fbrc" = 0 ]; then echo "nastavení: zápis do ~/dev-pipeline-feedback.md funguje"
else echo "nastavení: zápis do ~/dev-pipeline-feedback.md SELHAL (sandbox bez allowWrite): přidej \"~/dev-pipeline-feedback.md\" do sandbox.filesystem.allowWrite v nastavení, které sandbox zapíná"; chybi="$chybi;zápis do ~/dev-pipeline-feedback.md (sandbox bez allowWrite)"; fi
# Autocompact orchestrátora: bez stropu roste kontext k 1 M a compact na plném okně ztrácí víc; stav je na disku, compact
# kolem 370 k proběhl za běh dvakrát bez ztráty. Práh se hledá v příkazové řádce procesu claude z docs/.orchestrator-session
# (hook), v přepínači procesu podle CLAUDE_PID (bez sandboxu), v env a v settings nahoře i per model (modelSettings.<model>,
# kam ho ukládá /autocompact; model ze settings.model bez přípony [1m], jinak první model s prahem). Settings se čtou v pořadí,
# v jakém platí: místní a společné projektu, pak uživatelské; session z Orcy přepínač nemá a práh nese jen projekt. Bez
# nalezeného prahu je to chybějící nastavení s příkazem: /autocompact v session by zůstal trvale a stropoval i ruční sessions.
ac=""; acz=""
ac_z() { printf '%s' "$1" | sed -nE 's/.*--autocompact[= ]+([0-9]+[kK]?).*/\1/p'; }
if [ -n "$claude_args" ]; then ac=$(ac_z "$claude_args"); [ -n "$ac" ] && acz="claude --autocompact"; fi
if [ -z "$ac" ] && [ -n "${CLAUDE_PID:-}" ]; then
  ac=$(ac_z "$(ps -o args= -p "$CLAUDE_PID" 2>/dev/null)")
  [ -n "$ac" ] && acz="claude --autocompact"
fi
if [ -z "$ac" ] && [ -n "${CLAUDE_CODE_AUTO_COMPACT_WINDOW:-}" ]; then ac=$CLAUDE_CODE_AUTO_COMPACT_WINDOW; acz="env CLAUDE_CODE_AUTO_COMPACT_WINDOW"; fi
for f in .claude/settings.local.json .claude/settings.json "$sfile"; do
  [ -z "$ac" ] || break
  ac=$(jq -r '.autoCompactWindow // empty' "$f" 2>/dev/null)
  [ -n "$ac" ] && { acz="settings autoCompactWindow"; [ "$f" = "$sfile" ] || acz="$f projektu"; }
done
if [ -z "$ac" ]; then
  acm=$(jq -r '(.model // "" | sub("\\[.*$"; "")) as $m | (.modelSettings // {}) | to_entries | map(select(.value.autoCompactWindow? != null)) | (map(select(.key == $m)) + .) | first // empty | "\(.key) \(.value.autoCompactWindow)"' "$sfile" 2>/dev/null)
  if [ -n "$acm" ]; then ac=${acm#* }; acz="settings modelSettings.${acm%% *}.autoCompactWindow, stropuje i ruční sessions na tom modelu"; fi
fi
acn=${ac%[kK]}; case "$acn" in ''|*[!0-9]*) acn="" ;; esac
[ -n "$acn" ] && [ "$acn" != "$ac" ] && acn=$((acn * 1000))
if [ -z "$acn" ]; then
  echo "nastavení: autocompact CHYBÍ (orchestrátor bez stropu compactu): ukonči session a spusť claude --autocompact 400k (přepínač platí jen pro tu session; /autocompact v session by zůstal trvale a stropoval i ruční sessions)"
  chybi="$chybi;autocompact (spusť claude --autocompact 400k)"
elif [ "$acn" -gt 400000 ]; then echo "nastavení: autocompact $ac ($acz) je nad 400k: orchestrátor spouštěj s claude --autocompact 400k"
else echo "nastavení: autocompact $ac ($acz)"; fi
[ -n "$chybi" ] && echo "nastaveni_chybi: $(printf '%s' "${chybi#;}" | sed 's/;/; /g')"

# varování
vsize=$(wc -c < "$vize_abs" | tr -d ' ')
[ "$udrzba" = 0 ] && [ "$vsize" -gt 87040 ] && echo "varování: vize má $vsize B; doporučení je tělo kolem 85 kB a podklady v přílohách docs/vize/$slug/ (rozhodnutí se neškrtají, vize se kvůli délce nedělí)"
if [ -f CLAUDE.md ]; then
  cl=$(wc -l < CLAUDE.md | tr -d ' '); cb=$(wc -c < CLAUDE.md | tr -d ' ')
  { [ "$cl" -gt 400 ] || [ "$cb" -gt 20480 ]; } && echo "varování: CLAUDE.md projektu má $cl řádků a $cb B (doporučený strop 400 řádků a ~20 kB), každý agent ho nese v preambuli; historie a stavy patří do docs/"
fi
hs=$(wc -c < docs/handoff.md | tr -d ' '); [ "$hs" -gt 4096 ] && echo "varování: handoff má $hs B, po compactu se injektují jen první 4 096 B"
# Strop forků z fronty těžkých příkazů projde turbem 2 jen deklarovaný (strict env mode); turbo 1 a envMode loose propouštějí
# všechno. Vitest 3 čte VITEST_MAX_FORKS, Vitest 4 VITEST_MAX_WORKERS; verze se bere z nainstalovaného vitestu (kořen, apps/*,
# packages/*), bez instalace jsou potřeba obě jména. Bez stropu jede suita s plným počtem workerů a každý smí růst do limitu haldy Node.
if [ -f turbo.json ] && ! grep -qE '"envMode"[[:space:]]*:[[:space:]]*"loose"' turbo.json; then
  tv=$(jq -r '.version // empty' node_modules/turbo/package.json 2>/dev/null); vitest=0
  for f in package.json apps/*/package.json packages/*/package.json; do [ -f "$f" ] && grep -q '"vitest"' "$f" && { vitest=1; break; }; done
  if [ "${tv%%.*}" != 1 ] && [ "$vitest" = 1 ]; then
    potreba=""
    for f in node_modules/vitest/package.json apps/*/node_modules/vitest/package.json packages/*/node_modules/vitest/package.json; do
      [ -f "$f" ] || continue
      mv=$(jq -r '.version // empty' "$f" 2>/dev/null); mv=${mv%%.*}
      case "$mv" in ''|*[!0-9]*) continue ;; esac
      if [ "$mv" -ge 4 ]; then n=VITEST_MAX_WORKERS; else n=VITEST_MAX_FORKS; fi
      case " $potreba " in *" $n "*) ;; *) potreba="$potreba $n" ;; esac
    done
    [ -n "$potreba" ] || potreba=" VITEST_MAX_FORKS VITEST_MAX_WORKERS"
    nepropousti=""
    for n in $potreba; do grep -q "\"$n\"" turbo.json || nepropousti="${nepropousti:+$nepropousti, }$n"; done
    [ -n "$nepropousti" ] && echo "varování: turbo.json nepropouští $nepropousti (turbo 2 předává úlohám jen deklarované proměnné), takže strop forků z fronty těžkých příkazů se k vitestu nedostane a suita poběží s plným počtem workerů; doplň $nepropousti do \"globalPassThroughEnv\" v turbo.json (Vitest 3 čte VITEST_MAX_FORKS, Vitest 4 VITEST_MAX_WORKERS)"
  fi
fi
# Hlídač limitu účtu spouští hook on-stop-failure.sh při prvním vyčerpaném limitu (tytéž podmínky jako tam).
nespusti=""
if [ "${DEV_PIPELINE_HLIDAC:-}" = ne ]; then nespusti="DEV_PIPELINE_HLIDAC=ne"; elif [ -z "${ORCA_TERMINAL_HANDLE:-}" ]; then nespusti="session neběží v terminálu Orcy"; fi
if [ -n "$nespusti" ]; then echo "hlídač limitu: nespustí se ($nespusti), vyčerpaný limit účtu běh zastaví do resetu"
else echo "hlídač limitu: spustí se sám při prvním vyčerpaném limitu účtu"; fi
echo "marker: docs/.orchestrator-run (session $sid, start $started)"
exit $rc   # řádek „hotovo: rc=…“ tiskne konec() při výstupu
