#!/usr/bin/env bash
# dev-pipeline limit-watcher: hlídač limitu účtu. Běží mimo session běhu (spouští ho hook StopFailure při prvním vyčerpaném
# limitu účtu, nebo člověk v jiném terminálu),
# model nevolá. Když session běhu narazí na vyčerpaný limit účtu, přepne ji na další účet a pustí dál; když žádný
# použitelný účet není, dá vědět do Slacku a po resetu limitu session nakopne.
#
#   limit-watcher.sh <cwd> [--terminal orca:<handle> | tmux:<session>] [--ucty <id,…>] [--slack <kanál nebo vlákno>]
#                          [--interval 60] [--cekej <pokusů>] [--zkouska]
#                                      --cekej: když terminál session při startu nejde určit, zkouší to znovu po sekundě
#   limit-watcher.sh <cwd> --bezi      nic nespouští: podle razítka docs/.hlidac vypíše „hlídač limitu: běží (razítko před
#                                      N s)“ a skončí 0 (razítko mladší 10 minut), jinak „hlídač limitu: neběží“ nebo
#                                      „hlídač limitu: neběží (razítko před N min)“ a skončí 1
#   limit-watcher.sh <cwd> --spust [--ucty …] [--slack …]   když nad projektem hlídač neběží (proces z razítka nežije),
#                                      založí mu v Orce vlastní terminál a počká, až začne hlídat. Poslední řádek „hlídač
#                                      limitu: běží (pid N)“ nebo „hlídač limitu: spuštěn (pid N)“ a kód 0, jinak
#                                      „hlídač limitu: nespuštěn (důvod)“ a kód 1. Volá ho hook on-stop-failure.sh.
#   limit-watcher.sh --je-limit < text kód 0, když text nese hlášku vyčerpaného limitu, jinak 1 (tutéž funkci volá smyčka
#                                      ovladače tmux)
#   limit-watcher.sh [session] [interval-s]   starší tvar: tmux session (výchozí pipeline) v aktuálním adresáři, interval 300
#
# Terminál založený z workeru Orcy zaniká s koncem workeru, --spust proto předává --keep-open. Příkaz v terminálu končí
# zavřením vlastní záložky: po konci běhu zmizí, po chybě zůstane s hláškou. Člověk pustí hlídač přes --spust, nebo přímo
# v jiném terminálu Orcy, než je session.
#
# Ovladač orca: (terminál Orcy). Pravidlo pro každý zásah: session se přerušuje, restartuje nebo nakopává jen s kladným
# důkazem, že stojí na limitu a že cílový terminál je její. V pochybnosti hlídač nic neposílá a dá vědět (log, Slack):
# falešné ticho je levnější než zabitá zdravá session s bloky na pozadí. Druhá půlka pravidla: když hlídač u záznamu
# limitu nezasáhne a stav session záznam nevyvrátil (session po něm prokazatelně nepokračovala), vždy to oznámí
# a záznam nevzdá.
#   Terminál session: ten, pod jehož kořenovým procesem (`orca terminal list --limit 1000 --json` a `orca diagnostics
#     memory --json`) běží proces claude z markeru (claude_pid, živý a opravdu claude). Platí to i pro --terminal: zadaný
#     handle se ověřuje stejně a při neshodě hlídač skončí. Složka projektu sama terminál neurčuje a terminál, ve kterém
#     běží hlídač, se nebere nikdy; terminál, který Orca vede jako nezapisovatelný, taky ne. Před každým zásahem se
#     terminál ověřuje znovu proti aktuálnímu markeru; po převzetí běhu jinou session nebo v jiném terminálu hlídač
#     přejde na nový. Když proces z markeru neběží, platí terminál jen tehdy, když pod ním hlídač tentýž proces dřív
#     viděl živý.
#   Smyčka po intervalu:
#   1. docs/.vize-done bez docs/.orchestrator-run = konec. Každý průchod obnoví razítko docs/.hlidac.
#   2. Limit pozná podle docs/.limit (hook StopFailure), který ještě nevyřídil (i když vznikl před startem hlídače): error
#      rate_limit, nebo celá hláška vyčerpání v detailu. Než zasáhne, ověří, že session stojí: záznam patří session
#      z markeru, docs/handoff.md se po záznamu nezměnil, model po záznamu neodpověděl (poslední skutečná odpověď
#      v přepisu session je starší) a vykreslená obrazovka terminálu neukazuje běžící tah. Když session pokračovala,
#      záznam jen zapíše jako vyřízený. Jinak záznam nevzdává:
#      - obrazovka ukazuje běžící tah: zkouší další průchody; když to trvá 10 minut od prvního nevyřízeného záznamu
#        session (po resetu z bodu 6 od času resetu) a session nepostoupila (ukazatel může patřit čekání na reset
#        limitu), jednou to oznámí;
#      - stav nejde ověřit (Orca nevrací terminály, obrazovka není k přečtení, terminál nejde určit): zkouší další
#        průchody a po pěti neúspěších za sebou to jednou oznámí.
#      Po oznámení ověřuje dál po pěti minutách: zasáhne, až session prokazatelně stojí, a když session postoupí,
#      záznam zahodí a pošle zprávu, že běh pokračuje. Oznámení je jedno na session, ne na záznam: stojící session
#      dostává s každým tahem cronu nový záznam.
#   3. Účet, pod kterým session běží (config_dir z docs/.limit nebo z markeru), zapíše jako vyčerpaný do stavového souboru
#      ~/.claude/dev-pipeline-ucty.json (DEV_PIPELINE_UCTY ho přesměruje; zápis pod zámkem): čas vyčerpání a čas resetu
#      z hlášky, jinak 5 h. Prvních 30 s od záznamu limitu nezasahuje: session bez práce na pozadí v té době přesune Orca
#      sama a hlídač by jí psal do terminálu, který zrovna zaniká. Další účet bere v pořadí z --ucty (id nebo e-mail z `orca account list --agent claude`,
#      system = přihlášení mimo Orcu; výchozí pořadí z Orcy, system poslední), účet právě vybraný v Orce ale první: Orca
#      s automatickým přepínáním volí sama a dvě volby by se přetahovaly. Session s cronem nebo s blokem na pozadí Orca
#      nepřesune (vede ji jako pracující), proto běh přepíná hlídač. Přeskočí účty ve vyčkávání, účty, jejichž
#      .claude.json nemá schválený směr přenosu z účtu session (approvedAccountMoves; dialog o cizím účtu by restart
#      zastavil), a účty, pod kterými není vidět přepis session.
#   4. Restart ukončí i bloky na pozadí, proto ho odkládá, dokud může běžet nasazovací příkaz: dokud je
#      docs/.deploy-unlocked mladší než 30 minut (agent nasazení ho zakládá příkazem touch těsně před každým nasazením,
#      další nasazení po opravě odklad obnoví). Během odkladu zůstává záznam nevyřízený, nic se neoznamuje a do logu jde
#      jeden řádek na odklad. Starší marker restart nedrží (jen leží do uzavření řezu, po spadlém bloku napořád): hlídač
#      přepne běžnou cestou a do logu napíše, že běh byl ve fázi nasazení nebo E2E a stav nasazení ověří obnova běhu.
#      Nakopnutí pod vlastním účtem se neodkládá.
#      Přepne: v terminálu session přerušení a /exit; dialog „Background work is running“ (session s blokem na pozadí nebo
#      s cronem) potvrdí, jen když kurzor stojí na „Exit and stop tasks“. Počká, až proces claude skončí (strop 60 s), pak
#      `orca account select` (pro nově spouštěné agenty; účet, který už je v Orce vybraný, nevolí), ověří, že v terminálu
#      čeká shell (pod kořenem terminálu neběží claude ani jiný program; jinak příkaz nepíše), a napíše
#      cd <cwd> && CLAUDE_CONFIG_DIR=<složka účtu> claude --resume <session_id> <přepínače z claude_args markeru> 'pokračuj'
#   5. Do 5 minut ověří restart: nepřibyl nový docs/.limit a session žije (změnil se docs/handoff.md, model odpověděl,
#      nebo obrazovka ukazuje běžící tah). Další účet zkusí jen s kladným důkazem neúspěchu. Nový docs/.limit: účet
#      zapíše jako vyčerpaný a zkouší další, dokud nějaký použitelný zbývá. Claude po příkazu neběží, nebo obrazovka
#      ukazuje dialog o cizím účtu či hlášku limitu: takový neúspěch smí nastat nejvýš dvakrát. Restart, který se
#      neověřil a session přitom běží, je jen zpráva: hlídač dál nezasahuje.
#   6. Bez použitelného účtu nic nerestartuje a dá vědět: `orca slack post <místo z --slack> --text-file <soubor>`,
#      s proměnnou DEV_PIPELINE_SLACK_WEBHOOK i příchozím webhookem Slacku (curl), k tomu osascript a docs/.hlidac.log.
#      Po nejbližším resetu rozhoduje stav session (kroky z bodu 2), ne existence záznamu: záznam mohl zmizet nebo ho
#      hook přepsal jinou chybou API. Druhá zpráva jde vždy: session, která mezitím pokračovala (sama, nebo ji někdo
#      pustil ručně), nechá být a oznámí to; běh, který převzala jiná session, taky; session, která stojí, dostane pod
#      účtem po resetu Enter a „pokračuj“ (i když její účet není v --ucty), nebo ji restartuje pod účtem, který se
#      uvolnil, a oznámí, že běh pokračuje; stav, který nejde ověřit, řeší jako v bodě 2.
#   Záložní čtení obrazovky (hook záznam nezapsal): jen oznamuje, session se podle něj nepřerušuje ani nerestartuje.
#     Bere jen celou hlášku vyčerpání od začátku řádku v posledních 15 řádcích vykreslené obrazovky u session, která
#     nepracuje ve dvou čteních po sobě; tutéž hlášku oznámí jednou. Hlášku, která na obrazovce byla už při startu
#     hlídače, oznámí s poznámkou. Hlášku záznamu, který už vyřídil, neoznamuje, dokud session běží pod účtem, pod kterým
#     přišla; po přepnutí účtu jen tehdy, když za ní na obrazovce stojí prompt hlídače („pokračuj“).
# --zkouska: zapíše zkušební docs/.limit, provede jeden průchod kroky 2 až 6 a skončí. Účty značí do zvláštního stavového
#   souboru v TMPDIR, na reset nečeká, razítko nepíše a poslední řádek říká, co se stalo a čím zpráva odešla. S čerstvým
#   docs/.deploy-unlocked nečeká: řekne, že by restart odložila, a skončí kódem 1.
# Kódy konce: 0 konec běhu, u --zkouska restart ověřen nebo zpráva odeslána, u --bezi hlídač běží · 1 u --bezi neběží,
#   u --zkouska hlídač nezasáhl nebo přepnutí neprošlo · 2 špatné argumenty nebo chybí předpoklad (marker, orca, terminál
#   session nejde ověřit) · 3 nad projektem už hlídač běží · 4 u --zkouska zpráva do Slacku neodešla.
# Ovladač tmux: přečte obsah pane; při hlášce limitu a nečinné session pošle Enter a po chvíli „pokračuj“. Účet nepřepíná.
#   Před resetem je pokus neškodný, po resetu session naváže. Skončí, když session zmizí.
# Razítko docs/.hlidac: první řádek epocha v sekundách, dál pid hlídače a jeho stav (vyřízený limit, oznámená hláška
# obrazovky, čekání na reset se session a záznamem limitu, ke kterým patří, session s oznámeným nevyřízeným záznamem); druhý hlídač
# nad týmž projektem se podle něj nespustí. Čekání z razítka přebírá nový hlídač jen pro tutéž session; novější záznam
# limitu téže session čekání ruší a vyřídí se jako nový.
# Prahy jdou změnit prostředím: DEV_PIPELINE_HLIDAC_PRACE_S (600), DEV_PIPELINE_HLIDAC_POKUSU (5),
# DEV_PIPELINE_HLIDAC_DLOUHY (300), DEV_PIPELINE_HLIDAC_NASAZENI_S (1800), DEV_PIPELINE_HLIDAC_KLID_S (30).
set -uo pipefail

# Hlášky vyčerpaného limitu: „You've hit your weekly limit · resets …“, „You've hit your limit · resets …“,
# „5-hour limit reached ∙ resets …“, starší „Claude usage limit reached. Your limit will reset at …“.
# Varování před limitem („Approaching weekly limit · resets …“) hlášku vyčerpání nenese.
LIMIT_PATTERN='limit reached|limit will reset|limit resets|hit your (.* )?limit'
BUSY_PATTERN='esc to interrupt'
je_limit() { grep -Eqi "$LIMIT_PATTERN"; }   # text na stdin

if [ "${1:-}" = "--je-limit" ]; then je_limit; exit $?; fi

CWD=""; TERMINAL=""; UCTY=""; SLACK=""; INTERVAL=""; ZKOUSKA=0; BEZI=0; SPUST=0; CEKEJ=0; P1=""; P2=""; POZIC=0
while [ $# -gt 0 ]; do
  case "$1" in
    --terminal) TERMINAL=${2:-}; shift ;;
    --ucty) UCTY=${2:-}; shift ;;
    --slack) SLACK=${2:-}; shift ;;
    --interval) INTERVAL=${2:-}; shift ;;
    --zkouska) ZKOUSKA=1 ;;
    --bezi) BEZI=1 ;;
    --spust) SPUST=1 ;;
    --cekej) CEKEJ=${2:-}; shift ;;
    -h|--help) awk 'NR > 1 && /^set /{exit} NR > 1' "$0"; exit 0 ;;
    --*) echo "limit-watcher: neznámá volba $1" >&2; exit 2 ;;
    *) POZIC=$((POZIC + 1)); if [ "$POZIC" = 1 ]; then P1=$1; elif [ "$POZIC" = 2 ]; then P2=$1; else echo "limit-watcher: nadbytečný argument $1" >&2; exit 2; fi ;;
  esac
  [ $# -gt 0 ] && shift
done
if [ -n "$P1" ] && [ -d "$P1" ]; then
  CWD=$P1
  [ -z "$P2" ] || { echo "limit-watcher: nadbytečný argument $P2" >&2; exit 2; }
  INTERVAL=${INTERVAL:-60}
else
  # starší tvar [session] [interval-s] nad aktuálním adresářem; cesta, která není složka, je překlep
  case "$P1" in */*) echo "limit-watcher: složka $P1 neexistuje" >&2; exit 2 ;; esac
  CWD=.; TERMINAL=${TERMINAL:-tmux:${P1:-pipeline}}; INTERVAL=${INTERVAL:-${P2:-300}}
fi
case "$INTERVAL" in ''|*[!0-9.]*) echo "limit-watcher: interval čeká sekundy, dostal ${INTERVAL}" >&2; exit 2 ;; esac
JA=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/limit-watcher.sh   # před cd: cesta ke skriptu smí být relativní
case "$CEKEJ" in ''|*[!0-9]*) echo "limit-watcher: --cekej čeká celé číslo, dostal ${CEKEJ}" >&2; exit 2 ;; esac
cd "$CWD" || { echo "limit-watcher: nelze vstoupit do $CWD" >&2; exit 2; }
PROJ=$(pwd)

ted() { date +%s; }
cas() { date -r "$1" "+$2" 2>/dev/null || date -d "@$1" "+$2" 2>/dev/null; }   # epocha, formát
mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }
RAZITKO=docs/.hlidac

if [ "$BEZI" = 1 ]; then
  od=""; [ -f "$RAZITKO" ] && { IFS= read -r od < "$RAZITKO" || true; }
  od=${od//[[:space:]]/}
  case "$od" in ''|*[!0-9]*|?????????????*) echo "hlídač limitu: neběží"; exit 1 ;; esac
  s=$(( $(ted) - 10#$od ))
  if [ "$s" -lt 0 ]; then echo "hlídač limitu: neběží"; exit 1; fi
  if [ "$s" -lt 600 ]; then echo "hlídač limitu: běží (razítko před $s s)"; exit 0; fi
  echo "hlídač limitu: neběží (razítko před $((s / 60)) min)"; exit 1
fi

log() {
  echo "[$(date '+%H:%M:%S')] $1"
  [ -d docs ] && echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> docs/.hlidac.log 2>/dev/null
  return 0
}
VYR_LIMIT=""; VYR_TEXT=""; CEKA_DO=0; CEKA_SESSION=""; CEKA_LIMIT=""; P_SID=""; P_OZNAMEN=0
razitko() {
  [ -d docs ] && [ "$ZKOUSKA" = 0 ] || return 0
  {
    printf '%s\npid=%s\n' "$(ted)" "$$"
    [ -n "$VYR_LIMIT" ] && printf 'limit=%s\n' "$VYR_LIMIT"
    [ -n "$VYR_TEXT" ] && printf 'text=%s\n' "$VYR_TEXT"
    [ "$CEKA_DO" -gt 0 ] && printf 'ceka_do=%s\nceka_session=%s\nceka_limit=%s\n' "$CEKA_DO" "$CEKA_SESSION" "$CEKA_LIMIT"
    [ "$P_OZNAMEN" = 1 ] && [ -n "$P_SID" ] && printf 'nevyrizen=%s\n' "$P_SID"
    true
  } > "$RAZITKO" 2>/dev/null
  return 0
}
# PID živého hlídače z razítka; bez něj kód 1 (razítko po pádu nebo restartu stroje zůstává, PID mohl dostat jiný proces).
zivy_hlidac() {
  local pid
  pid=$(sed -n 's/^pid=\([0-9][0-9]*\)$/\1/p' "$RAZITKO" 2>/dev/null | head -1)
  [ -n "$pid" ] && [ "$pid" != "$$" ] && kill -0 "$pid" 2>/dev/null || return 1
  case "$(ps -o args= -p "$pid" 2>/dev/null)" in *limit-watcher*) printf '%s' "$pid" ;; *) return 1 ;; esac
}
# Stav po předchozím hlídači a pojistka proti druhému hlídači nad týmž projektem.
nacti_razitko() {
  local l pid
  [ -f "$RAZITKO" ] || return 0
  while IFS= read -r l || [ -n "$l" ]; do
    case "$l" in
      limit=*) VYR_LIMIT=${l#limit=} ;;
      text=*) VYR_TEXT=${l#text=} ;;
      ceka_do=*) CEKA_DO=${l#ceka_do=}; case "$CEKA_DO" in ''|*[!0-9]*) CEKA_DO=0 ;; esac ;;
      ceka_session=*) CEKA_SESSION=${l#ceka_session=} ;;
      ceka_limit=*) CEKA_LIMIT=${l#ceka_limit=} ;;
      nevyrizen=*) P_SID=${l#nevyrizen=}; P_OZNAMEN=1 ;;
    esac
  done < "$RAZITKO"
  if pid=$(zivy_hlidac); then
    echo "limit-watcher: nad $PROJ už hlídač běží (pid $pid), druhý nespouštím" >&2; exit 3
  fi
}

# ---------- ovladač tmux: chování beze změny, jen s razítkem ----------
smycka_tmux() {
  local SESSION=$1 pane
  log "Hlídám tmux session '$SESSION' (interval ${INTERVAL}s). Konec: Ctrl+C, zánik session, nebo docs/.vize-done."
  while true; do
    if [ -f docs/.vize-done ] && [ ! -f docs/.orchestrator-run ]; then
      log "Běh je dokončený (.vize-done bez .orchestrator-run) — končím."
      exit 0
    fi
    razitko
    pane=$(tmux capture-pane -p -t "$SESSION" 2>/dev/null) || {
      log "tmux session '$SESSION' neexistuje — končím."
      exit 0
    }
    if je_limit <<< "$pane"; then
      if grep -Eqi "$BUSY_PATTERN" <<< "$pane"; then
        log "Limit hláška viditelná, ale session pracuje — nechávám být."
      else
        log "Limit hláška + idle session — posílám Enter a 'pokračuj'."
        tmux send-keys -t "$SESSION" Enter
        sleep 5
        tmux send-keys -t "$SESSION" "pokračuj" Enter
      fi
    fi
    sleep "$INTERVAL"
  done
}

case "$TERMINAL" in
  tmux:*) [ "$ZKOUSKA" = 0 ] || { echo "limit-watcher: --zkouska je jen pro terminál Orcy" >&2; exit 2; }; smycka_tmux "${TERMINAL#tmux:}" ;;
  orca:*|'') ;;
  *) echo "limit-watcher: --terminal čeká orca:<handle> nebo tmux:<session>, dostal ${TERMINAL}" >&2; exit 2 ;;
esac

# ---------- ovladač orca ----------
KROK=${DEV_PIPELINE_HLIDAC_KROK:-1}                    # s mezi dotazy při čekání na konec claude (60 dotazů)
KROK_OVERENI=${DEV_PIPELINE_HLIDAC_KROK_OVERENI:-10}   # s mezi dotazy při ověření restartu (30 dotazů = 5 minut)
PAUZA=${DEV_PIPELINE_HLIDAC_PAUZA:-5}                  # s mezi Enter a „pokračuj“ u session, která běží
PRUCHODU=${DEV_PIPELINE_HLIDAC_PRUCHODU:-0}            # konec po N průchodech smyčky (testy); 0 = bez konce
PET_HODIN=${DEV_PIPELINE_HLIDAC_RESET_S:-18000}      # vyčkávání účtu, když hláška čas resetu nenese (testy ho zkracují)
POKUSU=${DEV_PIPELINE_HLIDAC_POKUSU:-5}                # neúspěšných ověření stavu za sebou (Orca neodpovídá), než dá vědět
PRACE_S=${DEV_PIPELINE_HLIDAC_PRACE_S:-600}            # s běžícího tahu bez postupu session, než dá vědět
DLOUHY=${DEV_PIPELINE_HLIDAC_DLOUHY:-300}              # s mezi ověřeními nevyřízeného záznamu poté, co dal vědět
NASAZENI_S=${DEV_PIPELINE_HLIDAC_NASAZENI_S:-1800}     # s, po které od založení docs/.deploy-unlocked odkládá restart
KLID=${DEV_PIPELINE_HLIDAC_KLID_S:-30}                 # s od záznamu limitu, po které nechává přesun session na Orce
if [ "$ZKOUSKA" = 1 ]; then UCTY_STAV=${DEV_PIPELINE_UCTY:-${TMPDIR:-/tmp}/dev-pipeline-ucty-zkouska.json}
else UCTY_STAV=${DEV_PIPELINE_UCTY:-$HOME/.claude/dev-pipeline-ucty.json}; fi
T_ZADANY=${TERMINAL#orca:}; T_HANDLE=""; T_PID=""; T_KOREN=""; T_SEZNAM=""; T_MAPA=""; T_ZKRACEN=""; VLASTNI=""
# Celá hláška vyčerpání limitu (stejný vzor má hook on-stop-failure.sh): „You've hit your [X ]limit · resets …“,
# „X limit reached ∙ resets …“, „Claude usage limit reached. Your limit will reset at …“. Volnější LIMIT_PATTERN
# výše patří ovladači tmux; tady by slova „limit reached“ ve výstupu nástroje nebo v textu modelu zabila zdravou session.
HLASKA_LIMITU='(You.ve hit your ([A-Za-z0-9-]+ )?limit|[A-Za-z0-9-]+ limit reached) ?(·|∙|•) ?resets? |Claude usage limit reached\. Your limit will reset at '
DIALOG_UCTU='This session belongs to another account'

die() { echo "limit-watcher: $*" >&2; exit 2; }
m() { jq -r "$1 // empty" docs/.orchestrator-run 2>/dev/null; }
fyz() { (cd "$1" 2>/dev/null && pwd -P) || printf '%s' "$1"; }
# Uvozovky podle bajtů: v UTF-8 locale patří do rozsahu a-z i písmena s diakritikou a výsledek by závisel na stroji.
uv() { local LC_ALL=C; case "$1" in *[!A-Za-z0-9_@%+=:,./-]*) printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")" ;; '') printf "''" ;; *) printf '%s' "$1" ;; esac; }

if [ "$SPUST" = 1 ]; then
  nespusten() { log "hlídač se nespustil: $1"; echo "hlídač limitu: nespuštěn ($1)"; exit 1; }
  if pid=$(zivy_hlidac); then echo "hlídač limitu: běží (pid $pid)"; exit 0; fi
  [ -f docs/.orchestrator-run ] || nespusten "v projektu není docs/.orchestrator-run"
  command -v orca >/dev/null 2>&1 || nespusten "příkaz orca není na PATH"
  zaloz() { orca terminal create "$@" --title "hlídač limitu" --keep-open --json \
    --command "bash $(uv "$JA") $(uv "$PROJ")${UCTY:+ --ucty $(uv "$UCTY")}${SLACK:+ --slack $(uv "$SLACK")} --cekej 60 && orca terminal close --terminal \"\$ORCA_TERMINAL_HANDLE\" --tab" >/dev/null 2>&1; }
  # projekt v podsložce Orca podle cesty nezná: bez selektoru bere worktree terminálu, ze kterého se volá
  zaloz --worktree "path:$PROJ" || zaloz || nespusten "orca terminal create neprošel"
  i=0
  while [ "$i" -lt 60 ]; do
    if pid=$(zivy_hlidac); then echo "hlídač limitu: spuštěn (pid $pid)"; exit 0; fi
    sleep "${DEV_PIPELINE_HLIDAC_KROK:-1}"; i=$((i + 1))
  done
  nespusten "terminál založen, hlídač v něm nezačal hlídat; důvod ukazuje terminál"
fi
stav_behu() { grep -m1 -iE '^[*_[:space:]]*stav běhu[*_[:space:]]*:' docs/handoff.md 2>/dev/null | sed -E 's/[[:space:]]+$//'; }

# Vykreslená obrazovka terminálu session. Selže, když ji Orca nevrátí: pole source jiné než screen znamená proud výstupu
# s historií a zbytky překreslování, podle něj se nesoudí práce session ani hláška limitu.
orca_obrazovka() {
  orca terminal read --terminal "$T_HANDLE" --screen --json 2>/dev/null \
    | jq -r '.result.terminal | if ((.source // "screen") != "screen") then error("zdroj") else (.tail // [] | if type == "array" then join("\n") else tostring end) end' 2>/dev/null
}
orca_posli() { orca terminal send --terminal "$T_HANDLE" --text "$1" --enter --json >/dev/null 2>&1; }
orca_enter() { orca terminal send --terminal "$T_HANDLE" --text $'\r' --json >/dev/null 2>&1; }
orca_prerus() { orca terminal send --terminal "$T_HANDLE" --interrupt --json >/dev/null 2>&1; }

# ---------- terminál session: důkaz přes proces ----------
# Program procesu claude podle markeru (první slovo claude_args), výchozí claude.
PROG=$(m .claude_args); PROG=${PROG%% *}; PROG=${PROG##*/}; PROG=${PROG:-claude}
je_claude() { # pid → 0, když proces žije a je to claude (PID po pádu session mohl dostat jiný proces)
  local a w
  case "$1" in ''|*[!0-9]*) return 1 ;; esac
  kill -0 "$1" 2>/dev/null || return 1
  a=$(ps -o args= -p "$1" 2>/dev/null) || return 1
  w=${a%% *}; w=${w##*/}; w=${w#-}
  [ "$w" = claude ] || [ "$w" = "$PROG" ]
}
# Terminály Orcy (handle, ptyId, zapisovatelný) a kořenové procesy jejich pty (sessionId = ptyId, pid). Seznam stránkuje:
# hlídač si říká o 1000 řádků a zkrácený seznam (truncated) si pamatuje pro hlášku v T_ZKRACEN (celkový počet).
nacti_terminaly() {
  local s d
  s=$(orca terminal list --limit 1000 --json 2>/dev/null) || return 1
  d=$(orca diagnostics memory --json 2>/dev/null) || return 1
  T_ZKRACEN=$(printf '%s' "$s" | jq -r 'if .result.truncated == true then (.result.totalCount // "?" | tostring) else empty end' 2>/dev/null)
  T_SEZNAM=$(printf '%s' "$s" | jq -r '.result.terminals[]? | select(.orphaned != true) | [.handle, (.ptyId // ""), (if .writable == false then "ne" else "ano" end)] | join("\u001f")' 2>/dev/null) || return 1
  T_MAPA=$(printf '%s' "$d" | jq -r '.result.worktrees[]?.sessions[]? | [(.sessionId // ""), (.pid // "" | tostring)] | join("\u001f")' 2>/dev/null) || return 1
  [ -n "$T_SEZNAM" ] && [ -n "$T_MAPA" ]
}
koren_terminalu() { # handle → pid kořenového procesu terminálu
  local pty
  pty=$(printf '%s\n' "$T_SEZNAM" | awk -F$'\037' -v h="$1" '$1 == h { print $2; exit }')
  [ -n "$pty" ] || return 0
  printf '%s\n' "$T_MAPA" | awk -F$'\037' -v t="$pty" '$1 == t { print $2; exit }'
}
terminal_procesu() { # pid → handle terminálu, pod jehož kořenovým procesem proces běží
  local p=$1 i=0 pty
  while [ -n "$p" ] && [ "$p" != 0 ] && [ "$p" != 1 ] && [ "$i" -lt 12 ]; do
    pty=$(printf '%s\n' "$T_MAPA" | awk -F$'\037' -v k="$p" '$2 == k { print $1; exit }')
    if [ -n "$pty" ]; then printf '%s\n' "$T_SEZNAM" | awk -F$'\037' -v t="$pty" '$2 == t { print $1; exit }'; return 0; fi
    p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' '); i=$((i + 1))
  done
  return 0
}
pod_korenem() { # pid kořene → řádky „pid program“ procesů pod ním (program = jméno prvního slova příkazové řádky)
  ps -axo pid=,ppid=,args= 2>/dev/null | awk -v k="$1" '
    { pid[NR] = $1; par[NR] = $2; w = $3; sub(/^-/, "", w); n = split(w, c, "/"); jm[NR] = c[n] }
    END {
      pod[k] = 1; zmena = 1
      while (zmena) { zmena = 0; for (i = 1; i <= NR; i++) if (!(pid[i] in pod) && (par[i] in pod)) { pod[pid[i]] = 1; zmena = 1 } }
      for (i = 1; i <= NR; i++) if ((pid[i] in pod) && pid[i] != k) print pid[i], jm[i]
    }'
}
claude_v_terminalu() { pod_korenem "$1" | awk -v p="$PROG" '$2 == "claude" || $2 == p { print $1; exit }'; }
# první proces pod kořenem terminálu, který není shell: v terminálu něco běží a příkaz by nešel shellu
cizi_v_terminalu() { pod_korenem "$1" | awk '$2 !~ /^(login|zsh|bash|sh|dash|ksh|fish|tcsh|csh)$/ { print $2 " (pid " $1 ")"; exit }'; }

# Ověří terminál session proti aktuálnímu markeru: proces claude z markeru běží pod kořenovým procesem terminálu.
# 0 = T_HANDLE je terminál session (při změně ho nastaví); jinak DUVOD. Když proces z markeru neběží, platí terminál,
# pod kterým ho hlídač viděl živý (T_PID): do něj smí jít příkaz restartu, když v něm čeká shell.
DUVOD=""
over_terminal() {
  local pid h
  DUVOD=""; pid=$(m .claude_pid)
  if je_claude "$pid"; then
    nacti_terminaly || { DUVOD="orca terminal list nebo orca diagnostics memory nevrátil terminály (běží Orca?)"; return 1; }
    [ -n "$VLASTNI" ] || VLASTNI=$(terminal_procesu "$$")
    h=$(terminal_procesu "$pid")
    [ -n "$h" ] || { DUVOD="proces claude z markeru (pid $pid) neběží pod žádným terminálem Orcy (session běží mimo Orcu?)${T_ZKRACEN:+; seznam terminálů Orcy je zkrácený (hlídač čte 1000 z ${T_ZKRACEN})}"; return 1; }
    [ "$h" != "$VLASTNI" ] || { DUVOD="hlídač běží v terminálu session (${h}); pusť ho v jiném terminálu"; return 1; }
    if [ "$(printf '%s\n' "$T_SEZNAM" | awk -F$'\037' -v h="$h" '$1 == h { print $3; exit }')" = ne ]; then
      DUVOD="terminál ${h} session není zapisovatelný (orca terminal list: writable false)"; return 1
    fi
    if [ "$h" != "$T_HANDLE" ]; then
      [ -z "$T_HANDLE" ] || log "session běží v terminálu ${h}, ne v ${T_HANDLE}: hlídám ${h}"
      T_HANDLE=$h
    fi
    T_PID=$pid; T_KOREN=$(koren_terminalu "$h")
    return 0
  fi
  if [ -n "$pid" ] && [ "$pid" = "$T_PID" ] && [ -n "$T_HANDLE" ] && [ -n "$T_KOREN" ]; then return 0; fi
  DUVOD="marker nenese živý proces claude (claude_pid ${pid:-chybí}) a jeho terminál hlídač neověřil, dokud běžel"
  return 1
}

# ---------- stojí session na limitu? ----------
# Poslední skutečná odpověď modelu v přepisu session je novější než daný čas (ISO v UTC): session od té doby pracovala.
# Syntetické odpovědi (hláška limitu, chyba API) se nepočítají. Bez přepisu nic netvrdí.
ODPOVED='fromjson? | select(.type == "assistant" and ((.message.model // "") != "<synthetic>") and .isApiErrorMessage != true) | .timestamp // empty'
model_odpovedel_po() {
  local od=$1 sid cfg f="" ts
  sid=$(m .session_id); [ -n "$sid" ] && [ -n "$od" ] || return 1
  for cfg in "$(m .config_dir)" "$HOME/.claude"; do
    [ -n "$cfg" ] || continue
    f=$(ls "$cfg"/projects/*/"$sid".jsonl 2>/dev/null | head -1) || true
    [ -n "$f" ] && break
  done
  [ -n "$f" ] || return 1
  # napřed posledních 400 kB přepisu; když v nich žádná skutečná odpověď není (za ní přibyl velký výstup nástroje),
  # poslední záznamy assistant z celého souboru
  ts=$(tail -c 400000 "$f" 2>/dev/null | jq -Rr "$ODPOVED" 2>/dev/null | tail -1)
  [ -n "$ts" ] || ts=$(grep -a '"type":"assistant"' "$f" 2>/dev/null | tail -n 200 | jq -Rr "$ODPOVED" 2>/dev/null | tail -1)
  [ -n "$ts" ] && [ "${ts:0:19}" \> "${od:0:19}" ]
}
epocha_iso() { date -j -u -f '%Y-%m-%dT%H:%M:%S' "${1:0:19}" +%s 2>/dev/null || date -u -d "${1:0:19}Z" +%s 2>/dev/null; }
# Čas záznamu limitu (epocha): mtime docs/.limit, dokud soubor nese právě tento záznam; jinak čas z pole at (záznam
# mezitím zmizel nebo ho hook přepsal jinou chybou API).
cas_zaznamu() {
  if [ "$(jq -r '.at // empty' docs/.limit 2>/dev/null)" = "$1" ]; then mtime docs/.limit; else epocha_iso "$1"; fi
}
# Kladný důkaz, že session stojí na limitu ze záznamu docs/.limit (čas at): 0 = stojí. Jinak STOJI říká proč ne:
# ne (session pokračovala), pozdeji (pracuje, zkusit v dalším průchodu), nevim (nejde ověřit); DUVOD to popíše.
STOJI=""
stoji_na_limitu() {
  local at=$1 lm hm obr
  STOJI=ano; DUVOD=""
  lm=$(cas_zaznamu "$at"); hm=$(mtime docs/handoff.md)
  if [ -n "$lm" ] && [ -n "$hm" ] && [ "$hm" -gt $((lm + 5)) ]; then STOJI=ne; DUVOD="docs/handoff.md se po záznamu limitu změnil"; return 1; fi
  if model_odpovedel_po "$at"; then STOJI=ne; DUVOD="model po záznamu limitu odpověděl"; return 1; fi
  if ! obr=$(orca_obrazovka); then STOJI=nevim; DUVOD="obrazovku terminálu ${T_HANDLE} nejde přečíst (orca terminal read --screen nevrátil vykreslenou obrazovku)"; return 1; fi
  if printf '%s' "$obr" | grep -Eqi "$BUSY_PATTERN"; then STOJI=pozdeji; DUVOD="session pracuje (obrazovka ukazuje běžící tah)"; return 1; fi
  return 0
}

# ---------- účty ----------
# Řádky id, e-mail, složka (oddělené 0x1f) v pořadí z Orcy, poslední system (přihlášení mimo Orcu).
UCTY_SEZNAM=""
AKTIVNI_ID=""   # účet, který má Orca vybraný pro nově spouštěné agenty
nacti_ucty() {
  local s
  s=$(orca account list --agent claude --json 2>/dev/null)
  AKTIVNI_ID=$(printf '%s' "$s" | jq -r '.result.activeAccountId // empty' 2>/dev/null)
  UCTY_SEZNAM=$(printf '%s' "$s" | jq -r '
    (.result // {}) as $r
    | (($r.accounts // [])[] | [.id, (.email // ""), (.home // "")] | join("\u001f")),
      (if ($r.systemDefaultHome // "") != "" then ["system", ($r.systemDefaultEmail // ""), $r.systemDefaultHome] | join("\u001f") else empty end)' 2>/dev/null) || UCTY_SEZNAM=""
}
ucet_radek() { printf '%s\n' "$UCTY_SEZNAM" | awk -F$'\037' -v k="$1" 'k != "" && ($1 == k || $2 == k) { print; exit }'; }
ucet_jmeno() { # id → e-mail účtu; účet session mimo účty Orcy (klíč dir:<složka>) slovy
  local r
  case "$1" in dir:*) printf 'účet session (%s)' "${1#dir:}"; return 0 ;; esac
  r=$(ucet_radek "$1"); r=${r#*$'\037'}; r=${r%%$'\037'*}; printf '%s' "${r:-$1}"
}
# pořadí účtů (id po řádcích): z --ucty, jinak z Orcy; účet vybraný v Orce jde první, když v pořadí je
poradi_uctu() { seznam_poradi | awk -v a="$AKTIVNI_ID" '{ r[NR] = $0; if (a != "" && $0 == a) je = 1 } END { if (je) print a; for (i = 1; i <= NR; i++) if (!je || r[i] != a) print r[i] }'; }
seznam_poradi() {
  local u r
  if [ -n "$UCTY" ]; then
    printf '%s\n' "$UCTY" | tr ',' '\n' | while IFS= read -r u; do
      u=${u//[[:space:]]/}; [ -n "$u" ] || continue
      r=$(ucet_radek "$u"); [ -n "$r" ] && printf '%s\n' "${r%%$'\037'*}"
    done
  else
    printf '%s\n' "$UCTY_SEZNAM" | awk -F$'\037' '$1 != "" { print $1 }'
  fi
}
ucet_podle_config() { # složka config → id účtu, prázdné = neznámý
  local c l id home
  c=$(fyz "$1")
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    id=${l%%$'\037'*}; home=${l##*$'\037'}
    [ -n "$home" ] && [ "$(fyz "$home")" = "$c" ] && { printf '%s' "$id"; return 0; }
  done <<EOF
$UCTY_SEZNAM
EOF
  return 0
}
# Stavový soubor účtů sdílejí hlídače všech projektů: zápis jde pod zámkem (adresář vedle souboru) a přejmenováním,
# čte se znovu až pod zámkem. Zámek starší 5 s (spadlý hlídač) se přebírá.
stav_ucty() { local t; t=$(cat "$UCTY_STAV" 2>/dev/null); printf '%s' "$t" | jq -e 'type == "object"' >/dev/null 2>&1 && printf '%s' "$t" || printf '{}'; }
reset_uctu() { local r; r=$(stav_ucty | jq -r --arg u "$1" '.ucty[$u].reset // 0' 2>/dev/null); case "$r" in ''|*[!0-9]*) r=0 ;; esac; printf '%s' "$r"; }
ve_vyckavani() { [ "$(reset_uctu "$1")" -gt "$(ted)" ]; }
oznac_vycerpany() { # klíč účtu, reset, hláška
  local i=0 zamek="$UCTY_STAV.lock"
  mkdir -p "$(dirname "$UCTY_STAV")" 2>/dev/null
  until mkdir "$zamek" 2>/dev/null; do
    i=$((i + 1)); if [ "$i" -gt 100 ]; then rmdir "$zamek" 2>/dev/null; mkdir "$zamek" 2>/dev/null; break; fi
    sleep 0.05
  done
  stav_ucty | jq --arg u "$1" --argjson v "$(ted)" --argjson r "$2" --arg h "$3" '.ucty[$u] = {vycerpan: $v, reset: $r, hlaska: $h}' > "$UCTY_STAV.$$" 2>/dev/null \
    && mv -f "$UCTY_STAV.$$" "$UCTY_STAV" || { rm -f "$UCTY_STAV.$$"; log "stavový soubor účtů ${UCTY_STAV} nejde zapsat"; }
  rmdir "$zamek" 2>/dev/null
  return 0
}
# Čas resetu z hlášky („resets 3pm (Europe/Prague)“, „resets Nov 18 at 12pm“, „resets Mon 9am“, „will reset at 5pm“)
# jako epocha; bez času v hlášce, po chybě nebo mimo rozumné okno (osm dní) teď + 5 h.
cas_resetu() {
  python3 -I - "$1" "$(ted)" "$PET_HODIN" <<'PY' 2>/dev/null || echo $(( $(ted) + PET_HODIN ))
import re, sys
from datetime import datetime, timedelta
text, now = sys.argv[1], int(sys.argv[2])
def konec(x):
    print(int(x)); sys.exit(0)
vychozi = now + int(sys.argv[3])
m = re.search(r"resets?(?:\s+at)?\s+(.{0,60})", text, re.I)
if not m:
    konec(vychozi)
zb, tz = m.group(1), None
mz = re.search(r"\(([A-Za-z_]+/[A-Za-z_+/-]+)\)", zb)
if mz:
    try:
        from zoneinfo import ZoneInfo
        tz = ZoneInfo(mz.group(1))
    except Exception:
        tz = None
ted = datetime.fromtimestamp(now, tz) if tz else datetime.fromtimestamp(now)
mc = re.search(r"\b(\d{1,2})(?::(\d{2}))?\s*([ap])\.?m\b", zb, re.I)
if mc:
    h, mi = int(mc.group(1)) % 12 + (12 if mc.group(3).lower() == "p" else 0), int(mc.group(2) or 0)
else:
    mc = re.search(r"\b(\d{1,2}):(\d{2})\b", zb)
    if not mc:
        konec(vychozi)
    h, mi = int(mc.group(1)), int(mc.group(2))
MES = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
DNY = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
md = re.search(r"\b(" + "|".join(MES) + r")[a-z]*\.?\s+(\d{1,2})\b", zb, re.I)
mw = re.search(r"\b(" + "|".join(DNY) + r")[a-z]*\b", zb, re.I)
try:
    c = ted.replace(hour=h, minute=mi, second=0, microsecond=0)
    if md:
        c = c.replace(month=MES.index(md.group(1).lower()) + 1, day=int(md.group(2)))
        if c < ted - timedelta(days=1):
            c = c.replace(year=c.year + 1)
    elif mw:
        c += timedelta(days=(DNY.index(mw.group(1).lower()) - ted.weekday()) % 7)
        if c <= ted:
            c += timedelta(days=7)
    elif c <= ted:
        c += timedelta(days=1)
    ep = c.timestamp()
except (ValueError, OverflowError):
    konec(vychozi)
konec(ep if now < ep <= now + 8 * 86400 else vychozi)
PY
}
# .claude.json účtu: ve složce účtu, u výchozího ~/.claude vedle ní v domovském adresáři
claude_json() {
  if [ -f "$1/.claude.json" ]; then printf '%s' "$1/.claude.json"
  elif [ "${1##*/}" = .claude ] && [ -f "${1%/*}/.claude.json" ]; then printf '%s' "${1%/*}/.claude.json"; fi
}
identita() {
  local f; f=$(claude_json "$1"); [ -n "$f" ] || return 0
  jq -r 'select(.oauthAccount.accountUuid != null) | "login:\(.oauthAccount.accountUuid):\(.oauthAccount.organizationUuid // "")"' "$f" 2>/dev/null
}
# Směr přenosu session z účtu ve složce $1 na účet ve složce $2 je schválený v .claude.json cílového účtu.
smer_schvalen() {
  local z c f
  z=$(identita "$1"); c=$(identita "$2"); f=$(claude_json "$2")
  [ -n "$z" ] && [ -n "$c" ] && [ -n "$f" ] || return 1
  jq -e --arg k "$z>$c" '.approvedAccountMoves[$k] == true' "$f" >/dev/null 2>&1
}
# Přepis session je vidět i pod cílovým účtem (Orca sdílí složku projects odkazem); bez přepisu pod zdrojem nesoudí.
prepis_dostupny() { # session_id zdrojová_složka cílová_složka
  local f
  f=$(ls "$2"/projects/*/"$1".jsonl 2>/dev/null | head -1) || true
  [ -n "$f" ] || return 0
  [ -e "$3/projects/${f#"$2"/projects/}" ]
}

# AKT je id účtu session podle složky config (prázdné = mimo účty Orcy), AKT_KLIC klíč jeho záznamu ve stavovém souboru.
AKT=""; AKT_CFG=""; AKT_KLIC=""; VYBRANY_ID=""; VYBRANY_HOME=""; VYNECH=""
ucet_session() { # složka config session → AKT_CFG, AKT, AKT_KLIC
  AKT_CFG=${1:-$HOME/.claude}; AKT=$(ucet_podle_config "$AKT_CFG"); AKT_KLIC=${AKT:-dir:$AKT_CFG}
}
# Další použitelný účet podle pořadí; důvody přeskočení jdou do logu (jen další průchody téhož trvajícího odkladu kvůli
# nasazení je neopakují: VYBER_TICHO). Účet session sám (po resetu už není ve vyčkávání) směr přenosu nepotřebuje.
VYBER_TICHO=0
vlog() { [ "$VYBER_TICHO" = 1 ] || log "$1"; }
vyber_ucet() {
  local id r home sid z
  VYBRANY_ID=""; VYBRANY_HOME=""
  sid=$(m .session_id); z=$(identita "$AKT_CFG")
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    case " $VYNECH " in *" $id "*) continue ;; esac
    if ve_vyckavani "$id"; then vlog "účet $(ucet_jmeno "$id"): ve vyčkávání do $(cas "$(reset_uctu "$id")" '%-d. %-m. %H:%M'), přeskakuji"; continue; fi
    r=$(ucet_radek "$id"); home=${r##*$'\037'}
    if [ "$id" != "$AKT" ]; then
      if [ ! -d "$home" ]; then vlog "účet $(ucet_jmeno "$id"): složka účtu ${home:-?} není, přeskakuji"; continue; fi
      if [ -z "$z" ]; then vlog "účet $(ucet_jmeno "$id"): přihlášení účtu session nejde zjistit (${AKT_CFG}, .claude.json bez oauthAccount), směr přenosu neověřím, přeskakuji"; continue; fi
      if [ "$(identita "$home")" = "$z" ]; then vlog "účet $(ucet_jmeno "$id"): totéž přihlášení jako účet session, přeskakuji"; continue; fi
      if ! smer_schvalen "$AKT_CFG" "$home"; then vlog "účet $(ucet_jmeno "$id"): přenos session z účtu ${AKT:-?} není schválený v jeho .claude.json (approvedAccountMoves), přeskakuji"; continue; fi
      if ! prepis_dostupny "$sid" "$AKT_CFG" "$home"; then vlog "účet $(ucet_jmeno "$id"): pod jeho složkou není vidět přepis session, přeskakuji"; continue; fi
    fi
    VYBRANY_ID=$id; VYBRANY_HOME=$home; return 0
  done <<EOF
$(poradi_uctu)
EOF
  return 1
}

# Přepínače pro nový start z příkazové řádky v markeru: bez programu, --resume, --continue a počátečního promptu;
# přepínač smí nést jednu hodnotu. Příkazová řádka z `ps` nemá uvozovky, hodnota s mezerou se nepřenese celá: --plugin-dir
# se proto přenáší, jen když jeho složka existuje (složku Orcy pod „Application Support“ přidá její terminál znovu sám).
argumenty_claude() {
  local w out="" hodnota=0 preskoc=0 zacalo=0 slozka=0
  set -f
  for w in $1; do
    if [ "$slozka" = 1 ]; then slozka=0; case "$w" in -*) ;; *) [ -d "$w" ] && out="$out --plugin-dir $(uv "$w")"; continue ;; esac; fi
    if [ "$preskoc" = 1 ]; then preskoc=0; case "$w" in -*) ;; *) continue ;; esac; fi
    case "$w" in
      --) break ;;   # za „--“ je jen počáteční prompt (session spuštěná botem)
      --resume|-r|--session-id) preskoc=1; hodnota=0; zacalo=1 ;;
      --resume=*|--session-id=*|--continue|-c|--fork-session|-p|--print) hodnota=0; zacalo=1 ;;
      --plugin-dir) slozka=1; hodnota=0; zacalo=1 ;;
      --dangerously-skip-permissions|--allow-dangerously-skip-permissions|--verbose|--debug|--ide|--chrome|--no-chrome|--strict-mcp-config)
        out="$out $(uv "$w")"; hodnota=0; zacalo=1 ;;
      -*) out="$out $(uv "$w")"; zacalo=1; case "$w" in *=*) hodnota=0 ;; *) hodnota=1 ;; esac ;;
      *) if [ "$zacalo" = 1 ] && [ "$hodnota" = 1 ]; then out="$out $(uv "$w")"; fi; hodnota=0 ;;
    esac
  done
  set +f
  printf '%s' "${out# }"
}

# Dialog po /exit u session s prací na pozadí. Potvrzuje jen volbu „Exit and stop tasks“ pod kurzorem: bloky na pozadí
# stojí na témž limitu a obnova běhu je spustí znovu, cron založí orchestrátor po navázání.
potvrd_ukonceni() {
  local o
  o=$(orca_obrazovka) || return 0
  printf '%s\n' "$o" | grep -qF 'Background work is running' || return 0
  if printf '%s\n' "$o" | grep -Eq '❯ *[0-9]+\. *Exit and stop tasks'; then orca_enter; [ "$POTVRZENO" = 1 ] || { POTVRZENO=1; log "session měla práci na pozadí: ukončení potvrzeno (Exit and stop tasks)"; }; fi
}
# Přerušení a /exit, po 30 krocích podruhé; čeká, dokud platí podmínka (příkaz z argumentů). 1 = do stropu neskončil.
POTVRZENO=0
ukonci_claude() {
  local i=0
  POTVRZENO=0
  while "$@"; do
    [ "$i" -lt 60 ] || return 1
    if [ "$i" = 0 ] || [ "$i" = 30 ]; then orca_prerus; sleep "$KROK"; orca_posli "/exit"; else potvrd_ukonceni; fi
    sleep "$KROK"; i=$((i + 1)); razitko
  done
}
zije() { kill -0 "$1" 2>/dev/null; }
claude_pod_korenem() { [ -n "$(claude_v_terminalu "$1")" ]; }

# Ukončí claude session v jejím terminálu a spustí ho pod vybraným účtem s --resume. 0 = příkaz odeslán, jinak DUVOD.
# Přerušuje jen proces z markeru, který právě ověřil pod kořenem terminálu, a proces, který do téhož terminálu sám
# pustil předchozím pokusem (RESTART_POSLAN). Příkaz píše jen do terminálu, ve kterém pak čeká shell.
RESTART_POSLAN=0; RESTART_OD=""
prepni_a_restartuj() {
  local sid pid i prikaz args ucet h x=""
  sid=$(m .session_id); pid=$(m .claude_pid)
  [ -n "$sid" ] || { DUVOD="marker docs/.orchestrator-run nemá session_id"; return 1; }
  over_terminal || return 1
  [ -n "$T_KOREN" ] || { DUVOD="kořenový proces terminálu ${T_HANDLE} nejde zjistit (orca diagnostics memory)"; return 1; }
  # session už neběží (spadla): než se cokoli přepne, v terminálu musí čekat shell
  if ! je_claude "$pid" && [ "$RESTART_POSLAN" = 0 ]; then
    x=$(cizi_v_terminalu "$T_KOREN")
    [ -z "$x" ] || { DUVOD="v terminálu ${T_HANDLE} běží ${x}, příkaz restartu do něj nepíšu"; log "$DUVOD"; return 1; }
  fi
  if je_claude "$pid"; then
    ukonci_claude zije "$pid" || { DUVOD="claude (pid $pid) po přerušení a /exit do stropu neskončil"; log "${DUVOD}, session nerestartuji"; return 1; }
  elif [ "$RESTART_POSLAN" = 1 ]; then
    # claude z předchozího pokusu, o kterém marker neví (zůstal stát dřív, než hook zapsal PID)
    ukonci_claude claude_pod_korenem "$T_KOREN" || { DUVOD="claude z předchozího pokusu po přerušení a /exit do stropu neskončil"; log "${DUVOD}, session nerestartuji"; return 1; }
  fi
  # až po konci session: změna účtu v Orce smí restartovat session, které stojí, a tuhle restartuje hlídač
  if [ "$VYBRANY_ID" != "$AKTIVNI_ID" ]; then
    if orca account select --agent claude --account "$VYBRANY_ID" --json >/dev/null 2>&1; then AKTIVNI_ID=$VYBRANY_ID
    else log "orca account select $(ucet_jmeno "$VYBRANY_ID") selhal; session dostane účet proměnnou CLAUDE_CONFIG_DIR, nově spouštění agenti Orcy ne"; fi
  fi
  # v terminálu musí čekat shell: děti ukončeného claude smí chvíli dobíhat
  i=0
  while x=$(cizi_v_terminalu "$T_KOREN"); [ -n "$x" ] && [ "$i" -lt 10 ]; do sleep "$KROK"; i=$((i + 1)); done
  [ -z "$x" ] || { DUVOD="v terminálu ${T_HANDLE} běží ${x}, příkaz restartu do něj nepíšu"; log "$DUVOD"; return 1; }
  args=$(argumenty_claude "$(m .claude_args)")
  if [ "$VYBRANY_ID" = system ]; then ucet="env -u CLAUDE_CONFIG_DIR"; else ucet="CLAUDE_CONFIG_DIR=$(uv "$VYBRANY_HOME")"; fi
  prikaz="cd $(uv "$PROJ") && $ucet claude --resume $(uv "$sid")${args:+ $args} $(uv "pokračuj")"
  RESTART_OD=$(date -u +%Y-%m-%dT%H:%M:%S)
  if ! orca_posli "$prikaz"; then
    # terminál session zanikl s procesem: nový terminál téže složky; --keep-open, aby nezanikl s workerem Orcy,
    # ze kterého hlídač pustil bot
    h=$(orca terminal create --worktree "path:$PROJ" --title "dev-pipeline" --keep-open --command "$prikaz" --json 2>/dev/null | jq -r '.result.terminal.handle // .result.handle // empty' 2>/dev/null)
    [ -n "$h" ] || { DUVOD="příkaz restartu nejde odeslat do terminálu ${T_HANDLE} ani do nového; spusť ručně: ${prikaz}"; log "$DUVOD"; return 1; }
    log "terminál ${T_HANDLE} zanikl, session běží v novém ${h}"
    T_HANDLE=$h; T_KOREN=""; nacti_terminaly && T_KOREN=$(koren_terminalu "$h")
  fi
  RESTART_POSLAN=1
  log "restart pod účtem $(ucet_jmeno "$VYBRANY_ID"): ${prikaz}"
  return 0
}

# Ověření restartu: 0 = session žije (handoff se změnil, model odpověděl nebo obrazovka ukazuje běžící tah),
# 1 = nový limit (OVER_HLASKA, OVER_AT), 2 = ticho. Výchozí stav handoffu se bere před odesláním příkazu restartu.
OVER_HLASKA=""; OVER_AT=""; OVER_STAV0=""; OVER_MT0=""
pred_restartem() { OVER_STAV0=$(stav_behu); OVER_MT0=$(mtime docs/handoff.md); }
over() {
  local at0=$1 i=0 at err det
  OVER_HLASKA=""; OVER_AT=""
  while [ "$i" -lt 30 ]; do
    sleep "$KROK_OVERENI"; i=$((i + 1)); razitko
    if [ -f docs/.limit ]; then
      IFS=$'\037' read -r at err det <<EOF
$(jq -r '[.at, .error, .detail] | map(. // "" | tostring | gsub("[\n\r\u001f]"; " ")) | join("\u001f")' docs/.limit 2>/dev/null)
EOF
      if [ -n "$at" ] && [ "$at" != "$at0" ] && { [ "$err" = rate_limit ] || printf '%s' "$det" | grep -Eqi "$HLASKA_LIMITU"; }; then
        OVER_HLASKA=$det; OVER_AT=$at; return 1
      fi
    fi
    [ "$(stav_behu)" != "$OVER_STAV0" ] && return 0
    [ "$(mtime docs/handoff.md)" != "$OVER_MT0" ] && return 0
    model_odpovedel_po "$RESTART_OD" && return 0
    orca_obrazovka | grep -Eqi "$BUSY_PATTERN" && return 0
  done
  return 2
}
# Kladný důkaz, že restart selhal: claude v terminálu po příkazu neběží, nebo obrazovka ukazuje dialog o cizím účtu či
# hlášku limitu. Bez něj se další účet nezkouší (session může běžet, jen se neozvala).
hlaska_obrazovky() { # obrazovka → poslední řádek z posledních 15 neprázdných, který je celá hláška vyčerpání od začátku řádku
  printf '%s\n' "$1" | grep -v '^[[:space:]]*$' | tail -15 | grep -Ei "^[[:space:]]*(⎿[[:space:]]*)?($HLASKA_LIMITU)" | tail -1 | sed -E 's/^[[:space:]]*(⎿[[:space:]]*)?//; s/[[:space:]]+$//'
}
restart_selhal() {
  local obr
  [ -n "$T_KOREN" ] || return 1
  if [ -z "$(claude_v_terminalu "$T_KOREN")" ]; then DUVOD="claude po příkazu restartu neběží"; return 0; fi
  obr=$(orca_obrazovka) || return 1
  if printf '%s\n' "$obr" | grep -v '^[[:space:]]*$' | tail -15 | grep -q "$DIALOG_UCTU"; then DUVOD="dialog o cizím účtu"; return 0; fi
  if [ -n "$(hlaska_obrazovky "$obr")" ]; then DUVOD="hláška limitu na obrazovce"; return 0; fi
  return 1
}

# Zpráva do Slacku (orca slack post, s proměnnou DEV_PIPELINE_SLACK_WEBHOOK i webhook), osascript a log.
# 0 = zpráva do Slacku odešla aspoň jednou cestou; OZNAM_CIM říká kterou.
OZNAM_CIM=""
oznam() { # titulek, další řádky zprávy (smí chybět)
  local f
  OZNAM_CIM=""
  log "$1"
  f=$(mktemp "${TMPDIR:-/tmp}/hlidac-zprava.XXXXXX") || return 1
  printf 'dev-pipeline: %s\nprojekt: %s (%s)\nvize: %s\n%s\n%s' "$1" "${PROJ##*/}" "$PROJ" "$(m .vize)" "$(stav_behu)" "${2:+$2
}" > "$f"
  if [ -n "$SLACK" ]; then
    if orca slack post "$SLACK" --text-file "$f" >/dev/null 2>&1; then OZNAM_CIM="orca slack post"
    else log "zprávu do Slacku se nepodařilo odeslat (orca slack post ${SLACK})"; fi
  fi
  if [ -n "${DEV_PIPELINE_SLACK_WEBHOOK:-}" ]; then
    if jq -Rs '{text: .}' < "$f" | curl -sS -f -m 20 -X POST -H 'Content-Type: application/json' --data-binary @- "$DEV_PIPELINE_SLACK_WEBHOOK" >/dev/null 2>&1; then
      OZNAM_CIM="${OZNAM_CIM:+$OZNAM_CIM a }webhook"
    else log "zprávu do Slacku se nepodařilo odeslat (webhook)"; fi
  fi
  rm -f "$f"
  command -v osascript >/dev/null 2>&1 && osascript -e "display notification \"$(printf '%s' "$1" | tr -d '"\\')\" with title \"dev-pipeline: hlídač limitu\"" >/dev/null 2>&1
  [ -n "$OZNAM_CIM" ]
}
vycerpane_ucty() { # do VYCERPANE „účet (reset d. m. HH:MM), …“, do NEJBLIZSI nejbližší reset; účet session i mimo pořadí
  local id r out=""
  NEJBLIZSI=0; VYCERPANE=""
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    r=$(reset_uctu "$id"); [ "$r" -gt "$(ted)" ] || continue
    out="${out:+$out, }$(ucet_jmeno "$id") (reset $(cas "$r" '%-d. %-m. %H:%M'))"
    { [ "$NEJBLIZSI" = 0 ] || [ "$r" -lt "$NEJBLIZSI" ]; } && NEJBLIZSI=$r
  done <<EOF
$( { poradi_uctu; printf '%s\n' "$AKT_KLIC"; } | awk 'NF && !videno[$0]++')
EOF
  VYCERPANE=$out
}
NEJBLIZSI=0; VYCERPANE=""

# Session, která běží pod účtem po resetu, dostane Enter a „pokračuj“; pracující se nechá být.
nakopni() {
  if orca_obrazovka | grep -Eqi "$BUSY_PATTERN"; then log "po resetu: session už pracuje, nechávám být"
  else log "po resetu: posílám Enter a „pokračuj“"; orca_enter; sleep "$PAUZA"; orca_posli "pokračuj"; fi
}

# ---------- vyřízení limitu ----------
L_AT=""; L_HLASKA=""; L_CFG=""; VYSLEDEK=""; H_VYR=""; H_CFG=""
zrus_cekani() { CEKA_DO=0; CEKA_SESSION=""; CEKA_LIMIT=""; }
# Pole záznamu docs/.limit oddělená 0x1f: at, error, session_id, config_dir, detail.
cti_zaznam() { jq -r '[.at, .error, .session_id, .config_dir, .detail] | map(. // "" | tostring | gsub("[\n\r\u001f]"; " ")) | join("\u001f")' docs/.limit 2>/dev/null; }
je_zaznam_limitu() { [ "$1" = rate_limit ] || printf '%s' "$2" | grep -Eqi "$HLASKA_LIMITU"; }   # error, detail
# Nevyřízený záznam docs/.limit téže session: 0 = je to limit (L_AT, L_HLASKA, L_CFG). Jinou chybu API a záznam cizí
# session jen zapíše do logu jako vyřízené.
zaznam_limitu() {
  local at err det sid cfg
  [ -f docs/.limit ] || return 1
  IFS=$'\037' read -r at err sid cfg det <<EOF
$(cti_zaznam)
EOF
  [ -n "$at" ] && [ "$at" != "$VYR_LIMIT" ] || return 1
  if [ "$sid" != "$(m .session_id)" ]; then log "docs/.limit (${at}) patří jiné session než markeru, nechávám být"; VYR_LIMIT=$at; return 1; fi
  if je_zaznam_limitu "$err" "$det"; then L_AT=$at; L_HLASKA=$det; L_CFG=$cfg; H_VYR=$det; H_CFG=$cfg; return 0; fi
  # záznam téže session přepsala jiná chyba API: stav nevyřízeného záznamu (oznámeno, hodiny) končí s ním, další stání
  # session dostane vlastní zprávu
  log "docs/.limit: chyba API „${err}“ není limit účtu, nechávám být"; VYR_LIMIT=$at; p_konec
  return 1
}
# Přepnutí účtu nad ověřeným limitem (po=0), nebo po uplynutí nejbližšího resetu (po=1). 0 = běh pokračuje, 1 = nepokračuje
# a zpráva odešla, 2 = restart odložen kvůli nasazení (záznam zůstává nevyřízený, posoudí se v dalším průchodu).
# Účet, pod kterým po restartu přibyl nový záznam limitu, se zapíše jako vyčerpaný a zkouší se další, dokud nějaký
# použitelný zbývá. Neúspěch jiného druhu (claude po příkazu neběží, dialog o cizím účtu, hláška limitu na obrazovce
# bez záznamu) smí nastat nejvýš dvakrát.
# Restart ukončí i bloky na pozadí, proto se odkládá, dokud může běžet nasazovací příkaz: dokud je docs/.deploy-unlocked
# mladší než NASAZENI_S sekund (agent nasazení ho zakládá příkazem touch těsně před každým nasazením, takže další
# nasazení po opravě odklad obnoví). Starší marker restart nedrží: nasazovací příkaz doběhl a marker jen leží do
# uzavření řezu, po spadlém bloku napořád. Odklad nic neoznamuje, do logu jde jeden řádek na jeden odklad.
NASAZENI_LOG=""; NASAZENI_MT=""; PO_POZN=""
nasazeni_bezi() { # 0 = docs/.deploy-unlocked je mladší než NASAZENI_S; jeho čas do NASAZENI_MT
  NASAZENI_MT=""
  [ -f docs/.deploy-unlocked ] || return 1
  NASAZENI_MT=$(mtime docs/.deploy-unlocked); case "$NASAZENI_MT" in ''|*[!0-9]*) NASAZENI_MT=""; return 1 ;; esac
  [ $(( $(ted) - NASAZENI_MT )) -lt "$NASAZENI_S" ]
}
prepinej() {
  local po=$1 selhani=0 hotovo=0 neovereno="" proc="" at0=$L_AT reset=$2 odklad=0 k
  VYNECH=""; RESTART_POSLAN=0; VYBER_TICHO=0
  # Odklad kvůli nasazení se posoudí jednou za průchod. Důvody přeskočených účtů mlčí jen v dalších průchodech téhož
  # odkladu; jakmile marker zestárne nebo zmizí, výběr účtu je v logu zase celý.
  if nasazeni_bezi; then odklad=1; [ "$NASAZENI_MT" = "$NASAZENI_LOG" ] && VYBER_TICHO=1; fi
  if [ "$po" = 1 ] && ! ve_vyckavani "$AKT_KLIC" && je_claude "$(m .claude_pid)"; then
    # účet session je po resetu volný a session běží: stačí ji nakopnout (i když její účet není v pořadí z --ucty)
    nakopni; hotovo=1; VYBRANY_ID=$AKT_KLIC
  elif [ "$po" = 1 ] && [ -z "$UCTY_SEZNAM" ] && je_claude "$(m .claude_pid)"; then
    nakopni; hotovo=1; VYBRANY_ID=$AKT_KLIC   # bez seznamu účtů (orca account list nic nevrátil) zbývá jen nakopnout
  else
    while [ "$selhani" -lt 2 ] && vyber_ucet; do
      if [ "$VYBRANY_ID" = "$AKT" ] && je_claude "$(m .claude_pid)"; then nakopni; hotovo=1; break; fi
      if [ "$odklad" = 1 ]; then
        if [ "$NASAZENI_LOG" != "$NASAZENI_MT" ]; then
          NASAZENI_LOG=$NASAZENI_MT
          log "běží nasazení (docs/.deploy-unlocked před $(( $(ted) - NASAZENI_MT )) s): restart session odkládám, dokud marker nezmizí nebo nezestárne na $((NASAZENI_S / 60)) min"
        fi
        VYBER_TICHO=0; VYSLEDEK=odlozeno; return 2
      fi
      pred_restartem
      if ! prepni_a_restartuj; then proc="${proc:+$proc; }$(ucet_jmeno "$VYBRANY_ID"): restart neproveden (${DUVOD})"; break; fi
      [ -f docs/.deploy-unlocked ] && log "restart proběhl s docs/.deploy-unlocked starším než $((NASAZENI_S / 60)) min: běh byl ve fázi nasazení nebo E2E, stav nasazení ověří obnova běhu"
      over "$at0"; k=$?
      if [ "$k" = 0 ]; then log "restart ověřen: běh pokračuje pod účtem $(ucet_jmeno "$VYBRANY_ID")"; hotovo=1; break; fi
      if [ "$k" = 1 ]; then
        oznac_vycerpany "$VYBRANY_ID" "$(cas_resetu "$OVER_HLASKA")" "$OVER_HLASKA"; at0=$OVER_AT
        proc="${proc:+$proc; }$(ucet_jmeno "$VYBRANY_ID"): vyčerpaný taky"; log "účet $(ucet_jmeno "$VYBRANY_ID") je vyčerpaný taky: ${OVER_HLASKA}"
      elif restart_selhal; then
        selhani=$((selhani + 1))
        proc="${proc:+$proc; }$(ucet_jmeno "$VYBRANY_ID"): restart selhal (${DUVOD})"; log "restart pod účtem $(ucet_jmeno "$VYBRANY_ID") selhal: ${DUVOD}"
      else
        neovereno=$VYBRANY_ID; break
      fi
      VYNECH="$VYNECH $VYBRANY_ID"
    done
  fi
  VYR_LIMIT=${at0:-$VYR_LIMIT}
  if [ "$hotovo" = 1 ]; then
    zrus_cekani; VYSLEDEK=pokracuje
    [ "$po" = 1 ] && oznam "běh pokračuje po resetu limitu účtu" "účet: $(ucet_jmeno "$VYBRANY_ID")${PO_POZN:+
$PO_POZN}"
    razitko; return 0
  fi
  if [ -n "$neovereno" ]; then
    # session pod novým účtem běží, jen se do 5 minut neozvala: další restart by ji mohl zabít i s bloky na pozadí
    zrus_cekani; VYSLEDEK=neovereno
    oznam "restart pod účtem $(ucet_jmeno "$neovereno") se do 5 minut neověřil, session běží; hlídač dál nezasahuje" "Žádný pohyb docs/handoff.md, odpověď modelu ani běžící tah na obrazovce. Zkontroluj terminál ${T_HANDLE}."
    razitko; return 1
  fi
  vycerpane_ucty
  CEKA_DO=$NEJBLIZSI; [ "$CEKA_DO" -gt 0 ] || CEKA_DO=$reset
  CEKA_SESSION=$(m .session_id); CEKA_LIMIT=$VYR_LIMIT
  if [ -n "$proc" ]; then VYSLEDEK=neproslo; else VYSLEDEK=oznameno; fi
  oznam "běh stojí na limitu účtu, žádný další účet není použitelný" "vyčerpané účty: ${VYCERPANE:-neznámé}${proc:+
přepnutí neprošlo: ${proc}}
nejbližší reset: $(cas "$CEKA_DO" '%-d. %-m. %H:%M')
Hlídač po resetu ověří, že session pořád stojí, pustí běh dál a dá vědět."
  razitko; return 1
}
# Posouzení záznamu limitu L_AT (po=0 nový záznam, po=1 po nejbližším resetu): zásah jen s důkazem, že terminál je
# session a že session na limitu stojí. Záznam, který stav session nevyvrátil, hlídač nevzdává. Session s běžícím tahem
# a stav, který nejde ověřit (Orca neodpovídá, obrazovka není k přečtení, terminál nejde určit), zkouší další průchody;
# po PRACE_S sekundách běžícího tahu bez postupu session, nebo po POKUSU neúspěšných ověřeních za sebou, to jednou
# oznámí a ověřuje dál po DLOUHY sekundách, dokud session nepostoupí (záznam zahodí a dá vědět), nebo dokud nejde
# zasáhnout běžnou cestou. Tenhle stav (oznámeno, počet neúspěchů, počátek hodin běžícího tahu) patří session, ne
# jednomu záznamu: stojící session dostává s každým tahem cronu nový záznam a zpráva by jinak chodila za každý z nich.
# Nuluje se, když se změní session v markeru nebo když je záznam vyřízený.
P_N=0; P_PRISTE=0; P_OD=0; OZNACEN=""
p_konec() { P_OZNAMEN=0; P_N=0; P_PRISTE=0; P_OD=0; }
nevzdavej() { # titulek, text: oznámí jednou a další ověření odloží
  if [ "$P_OZNAMEN" != 1 ]; then P_OZNAMEN=1; oznam "$1" "$2"; fi
  P_PRISTE=$(( $(ted) + DLOUHY ))
}
posud() {
  local po=$1 reset tit k sid kde="záznam limitu ${L_AT}"
  VYSLEDEK=nezasahl
  sid=$(m .session_id)
  if [ "$sid" != "$P_SID" ]; then P_SID=$sid; p_konec; fi
  [ "$(ted)" -ge "$P_PRISTE" ] || return 1
  [ "$po" = 1 ] && kde="po resetu limitu"
  if over_terminal; then stoji_na_limitu "$L_AT"; else STOJI=terminal; fi
  case "$STOJI" in
    ano) ;;
    ne)
      if [ "$po" = 1 ] || [ "$P_OZNAMEN" = 1 ]; then oznam "běh mezitím pokračuje bez zásahu hlídače" "${kde}: ${DUVOD}"
      else log "záznam limitu ${L_AT}: ${DUVOD}, session pokračovala; nezasahuji"; fi
      VYR_LIMIT=$L_AT; p_konec; [ "$po" = 1 ] && zrus_cekani
      return 1 ;;
    pozdeji)
      P_N=0
      if [ "$ZKOUSKA" = 1 ]; then log "záznam limitu ${L_AT}: ${DUVOD}; nezasahuji"; VYR_LIMIT=$L_AT; return 1; fi
      # hodiny běžícího tahu jdou od prvního nevyřízeného záznamu session, po resetu od času resetu
      if [ "$P_OD" = 0 ]; then
        if [ "$po" = 1 ]; then P_OD=$CEKA_DO; else P_OD=$(cas_zaznamu "$L_AT"); fi
        case "$P_OD" in ''|*[!0-9]*|0) P_OD=1 ;; esac
      fi
      [ $(( $(ted) - P_OD )) -gt "$PRACE_S" ] || return 1     # zkusí další průchod
      nevzdavej "session od záznamu limitu nepostoupila a obrazovka ukazuje běžící tah; hlídač nezasahuje a ověřuje dál" "${kde}${L_HLASKA:+: ${L_HLASKA}}
Od záznamu se nezměnil docs/handoff.md a model neodpověděl; ukazatel běžícího tahu může patřit čekání na reset limitu.
Hlídač zasáhne, až obrazovka přestane ukazovat práci, a dá vědět, když session postoupí. Zkontroluj terminál ${T_HANDLE}."
      return 1 ;;
    *)
      P_N=$((P_N + 1))
      if [ "$STOJI" = terminal ]; then tit="hlídač limitu nezasáhl: terminál session nejde ověřit"
      else tit="hlídač limitu nezasáhl: nejde ověřit, že session stojí na limitu"; fi
      if [ "$ZKOUSKA" = 1 ]; then
        VYR_LIMIT=$L_AT; oznam "$tit" "záznam limitu: ${L_HLASKA}
důvod: ${DUVOD}"
        return 1
      fi
      if [ "$P_N" -lt "$POKUSU" ]; then
        [ "$P_N" = 1 ] && log "${kde}: ${DUVOD}; zkusím znovu v dalších průchodech"
        return 1
      fi
      nevzdavej "$tit" "${kde}${L_HLASKA:+: ${L_HLASKA}}
důvod: ${DUVOD}
Hlídač ověřuje dál a zasáhne, až stav půjde ověřit."
      return 1 ;;
  esac
  nacti_ucty; ucet_session "$L_CFG"
  if [ "$po" = 1 ]; then
    prepinej 1 $(( $(ted) + PET_HODIN )); k=$?
  else
    reset=$(cas_resetu "$L_HLASKA")
    if [ "$OZNACEN" != "$L_AT" ]; then
      OZNACEN=$L_AT; oznac_vycerpany "$AKT_KLIC" "$reset" "$L_HLASKA"
      log "limit účtu $(ucet_jmeno "$AKT_KLIC") (reset $(cas "$reset" '%-d. %-m. %H:%M')): ${L_HLASKA}"
    fi
    prepinej 0 "$reset"; k=$?
  fi
  [ "$k" = 2 ] || p_konec
  return "$k"
}
# Po nejbližším resetu rozhoduje stav session, ne existence záznamu: záznam, na který se čekalo, mohl zmizet nebo ho hook
# přepsal jinou chybou API. Druhá zpráva jde vždy: běh pokračuje sám, hlídač ho pustil dál, nebo proč nezasáhl.
po_cekani() {
  local at err sid cfg det byla=$CEKA_SESSION
  PO_POZN=""
  if [ "$(m .session_id)" != "$byla" ]; then
    zrus_cekani
    oznam "po resetu limitu hlídač nezasahuje: běh mezitím převzala jiná session" "Čekalo se na reset pro session ${byla}; marker teď nese session $(m .session_id)."
    return 0
  fi
  IFS=$'\037' read -r at err sid cfg det <<EOF
$(cti_zaznam)
EOF
  if [ -n "$at" ] && [ "$sid" = "$byla" ] && je_zaznam_limitu "$err" "$det"; then
    L_AT=$at; L_HLASKA=$det; L_CFG=$cfg; H_VYR=$det; H_CFG=$cfg
  else
    L_AT=$CEKA_LIMIT; L_HLASKA=""; L_CFG=$(m .config_dir)
    if [ -z "$at" ]; then PO_POZN="Záznam limitu (docs/.limit), na který se čekalo, mezitím zmizel."
    else PO_POZN="Záznam limitu, na který se čekalo, mezitím přepsal jiný záznam (${err:-bez pole error})."; fi
  fi
  posud 1
}
# Záložní čtení obrazovky, když hook záznam nezapsal: jen oznámí. Celá hláška vyčerpání od začátku řádku v posledních
# řádcích vykreslené obrazovky u session, která nepracuje ve dvou čteních po sobě. Hláška, která na obrazovce byla už při
# startu hlídače, se oznámí s poznámkou. Hláška záznamu, který hlídač už vyřídil, se neoznamuje, dokud session běží pod
# účtem, pod kterým přišla; po přepnutí účtu jen tehdy, když za ní na obrazovce stojí prompt hlídače („pokračuj“): hláška
# se stejným textem až za ním je nová (druhý účet se stejným časem resetu) a oznámí se.
TEXT_START=""; TEXT_KANDIDAT=""
# Hláška v detailu záznamu stojí za případným „<podrobnosti chyby> | “; obrazovka ji smí nést delší (časová zóna) i kratší.
stejna_hlaska() { local h=${1##* | }; [ -n "$h" ] || return 1; case "$1" in *"$2"*) return 0 ;; esac; case "$2" in *"$h"*) return 0 ;; esac; return 1; }   # detail, řádek
hlaska_vyrizeneho() { # řádek obrazovky, obrazovka → 0, když řádek je hláška záznamu limitu, který hlídač vyřídil
  local det="" cfg="" c
  if stejna_hlaska "$H_VYR" "$1"; then cfg=$H_CFG
  else
    [ -n "$VYR_LIMIT" ] || return 1
    IFS=$'\037' read -r det cfg <<EOF
$(jq -r --arg a "$VYR_LIMIT" 'select(.at == $a) | [(.detail // ""), (.config_dir // "")] | map(tostring | gsub("[\n\r\u001f]"; " ")) | join("\u001f")' docs/.limit 2>/dev/null)
EOF
    stejna_hlaska "$det" "$1" || return 1
  fi
  c=$(m .config_dir)
  [ "$(fyz "${cfg:-$HOME/.claude}")" = "$(fyz "${c:-$HOME/.claude}")" ] && return 0
  case "${2##*"$1"}" in *pokračuj*) return 0 ;; esac
  return 1
}
zaloha_obrazovky() {
  local obr radek pozn=""
  obr=$(orca_obrazovka) || { TEXT_KANDIDAT=""; return 0; }
  radek=$(hlaska_obrazovky "$obr")
  if [ -z "$radek" ] || [ "$radek" = "$VYR_TEXT" ] || printf '%s' "$obr" | grep -Eqi "$BUSY_PATTERN" || hlaska_vyrizeneho "$radek" "$obr"; then TEXT_KANDIDAT=""; return 0; fi
  if [ "$radek" != "$TEXT_KANDIDAT" ]; then TEXT_KANDIDAT=$radek; return 0; fi
  VYR_TEXT=$radek; TEXT_KANDIDAT=""
  [ "$radek" = "$TEXT_START" ] && pozn="
Hláška byla na obrazovce už při startu hlídače."
  oznam "na obrazovce session je hláška limitu, záznam hooku (docs/.limit) nepřišel; hlídač podle obrazovky nezasahuje" "hláška: ${radek}${pozn}"
  return 0
}

command -v orca >/dev/null 2>&1 || die "příkaz orca není na PATH (ovladač orca:); pro tmux předej --terminal tmux:<session>"
[ -f docs/.orchestrator-run ] || die "v $PROJ není docs/.orchestrator-run, běh vize tu neběží"
nacti_razitko
# Hlídač spuštěný hookem startuje ve chvíli, kdy session možná zrovna přesouvá Orca: marker nese PID zaniklého procesu,
# dokud ho nová session nepřepíše. Razítko píše hned, ať druhý pokus o spuštění pozná, že tu hlídač už je.
[ "$CEKEJ" = 0 ] || razitko
while ! over_terminal; do
  if [ "$CEKEJ" -gt 0 ]; then CEKEJ=$((CEKEJ - 1)); sleep "$KROK"; continue; fi
  oznam "hlídač limitu se nespustil: terminál session nejde určit" "důvod: ${DUVOD}"
  die "terminál session nejde určit: ${DUVOD}"
done
if [ -n "$T_ZADANY" ] && [ "$T_ZADANY" != "$T_HANDLE" ]; then
  oznam "hlídač limitu se nespustil: proces claude z markeru běží pod terminálem ${T_HANDLE}, ne pod zadaným ${T_ZADANY}"
  die "proces claude z markeru běží pod terminálem ${T_HANDLE}, ne pod zadaným ${T_ZADANY}"
fi
# Čekání na reset z razítka dřívějšího hlídače platí jen pro tutéž session a tentýž záznam limitu. Záznam, který
# mezitím zmizel nebo ho hook přepsal jinou chybou API, čekání neruší: po resetu rozhodne stav session. Novější záznam
# limitu téže session se vyřídí jako nový.
if [ "$CEKA_DO" -gt 0 ]; then
  IFS=$'\037' read -r z_at z_err z_sid z_cfg z_det <<EOF
$(cti_zaznam)
EOF
  if [ -z "$CEKA_LIMIT" ] || [ "$CEKA_SESSION" != "$(m .session_id)" ] \
     || { [ -n "$z_at" ] && [ "$z_at" != "$CEKA_LIMIT" ] && [ "$z_sid" = "$CEKA_SESSION" ] && je_zaznam_limitu "$z_err" "$z_det"; }; then
    log "čekání na reset z razítka dřívějšího hlídače patří jiné session nebo jinému záznamu limitu, nepřebírám"
    zrus_cekani
  fi
fi

if [ "$ZKOUSKA" = 1 ]; then
  zrus_cekani
  L_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ); L_HLASKA="zkouška hlídače limitu (limit-watcher.sh --zkouska)"; L_CFG=$(m .config_dir)
  jq -n --arg t "$L_AT" --arg s "$(m .session_id)" --arg d "$L_HLASKA" --arg c "$L_CFG" \
    '{at: $t, session_id: $s, error: "rate_limit", detail: $d, config_dir: $c}' > docs/.limit
  log "zkouška: zapsán zkušební docs/.limit, terminál ${T_HANDLE}, stav účtů ${UCTY_STAV}"
  posud 0
  # zkušební záznam po sobě uklidí (skutečný hlídač by ho vyřídil znovu); záznam, který mezitím zapsal hook, nechá
  [ "$(jq -r '.detail // empty' docs/.limit 2>/dev/null)" = "$L_HLASKA" ] && rm -f docs/.limit
  cim="do Slacku neodešla"; [ -n "$OZNAM_CIM" ] && cim="odeslána (${OZNAM_CIM})"
  case "$VYSLEDEK" in
    pokracuje) log "zkouška: session restartována pod dalším účtem a restart ověřen"; exit 0 ;;
    oznameno)
      if [ -n "$OZNAM_CIM" ]; then log "zkouška: žádný použitelný účet, zpráva odeslána (${OZNAM_CIM})"; exit 0; fi
      if [ -z "$SLACK" ] && [ -z "${DEV_PIPELINE_SLACK_WEBHOOK:-}" ]; then log "zkouška: žádný použitelný účet, zpráva do Slacku neodešla: není kam (bez --slack a bez DEV_PIPELINE_SLACK_WEBHOOK)"
      else log "zkouška: žádný použitelný účet, zpráva do Slacku neodešla (orca slack post ani webhook neprošel)"; fi
      exit 4 ;;
    neproslo) log "zkouška: přepnutí neprošlo (${VYNECH# }), zpráva ${cim}"; exit 1 ;;
    neovereno) log "zkouška: restart se do 5 minut neověřil, session běží; zpráva ${cim}"; exit 1 ;;
    odlozeno) log "zkouška: restart by se odložil kvůli čerstvému docs/.deploy-unlocked (běží nasazení); nic se neposlalo"; exit 1 ;;
    *) log "zkouška: hlídač nezasáhl (${DUVOD:-session nestojí na limitu})"; exit 1 ;;
  esac
fi

# Záznam docs/.limit z doby před startem hlídače se posuzuje stejně jako čerstvý: stojí-li session, hlídač jedná;
# pokračovala-li, záznam zahodí; nejde-li to ověřit, dá vědět. Hlášku, která je na obrazovce už při startu, záložní
# čtení oznámí s poznámkou.
TEXT_START=$(hlaska_obrazovky "$(orca_obrazovka 2>/dev/null)")
log "Hlídám session v terminálu Orcy ${T_HANDLE} (projekt ${PROJ}, interval ${INTERVAL}s${SLACK:+, Slack ${SLACK}}). Konec: Ctrl+C nebo docs/.vize-done."
pruchod=0; neoveren_pid=""
while true; do
  pauza=$INTERVAL
  if [ -f docs/.vize-done ] && [ ! -f docs/.orchestrator-run ]; then
    log "Běh je dokončený (.vize-done bez .orchestrator-run) — končím."
    exit 0
  fi
  razitko
  if [ -f docs/.orchestrator-run ]; then   # marker zmizel bez docs/.vize-done: není koho hlídat, čeká se na konec běhu
    # nový proces claude v markeru (převzetí, restart): terminál se ověří, dokud proces běží
    pid=$(m .claude_pid)
    if [ "$pid" != "$T_PID" ] && [ "$pid" != "$neoveren_pid" ] && je_claude "$pid"; then
      over_terminal || { neoveren_pid=$pid; log "terminál nového procesu session (pid $pid) nejde ověřit: ${DUVOD}"; }
    fi
    if [ "$CEKA_DO" -gt 0 ]; then
      [ "$(ted)" -ge "$CEKA_DO" ] && po_cekani
    elif zaznam_limitu; then
      stari=$(cas_zaznamu "$L_AT"); case "$stari" in ''|*[!0-9]*) stari=$KLID ;; *) stari=$(( $(ted) - stari )) ;; esac
      if [ "$stari" -lt "$KLID" ]; then pauza=$((KLID - stari)); else posud 0; fi
    else
      zaloha_obrazovky
    fi
    razitko   # stav po zásahu (vyřízený limit, čekání) hned do razítka
  fi
  pruchod=$((pruchod + 1))
  [ "$PRUCHODU" -gt 0 ] && [ "$pruchod" -ge "$PRUCHODU" ] && exit 0
  sleep "$pauza"
done
