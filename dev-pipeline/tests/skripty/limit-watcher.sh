#!/usr/bin/env bash
# Testy scripts/limit-watcher.sh bez skutečného tmuxu. Vzor hlášky přes režim --je-limit (text na stdin, kód 0 = limit):
# týdenní limit hlásí „You've hit your weekly limit · resets …“, obecný „You've hit your limit · resets …“, pětihodinový
# „5-hour limit reached ∙ resets …“; starší vzor první tvar bez slova mezi „your“ a „limit“ a tvary s oddělovačem nenašel
# a hlídač by session po resetu nenakopl. Varování před limitem a český stav běhu hlídač spustit nesmí.
# Smyčka hlídače se stubem tmux v PATH: při limitu a nečinné session pošle Enter a „pokračuj“, během práce nic.
# Ovladač orca se stuby orca, claude, curl a osascript: výběr účtu, restart session pod dalším účtem a jeho ověření,
# zpráva do Slacku bez použitelného účtu, dohledání terminálu, razítko a režim --bezi.
# Spusť: bash dev-pipeline/tests/skripty/limit-watcher.sh
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../spolecne.sh"
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); plugin=$(cd "$here/../.." && pwd)
skript="$plugin/scripts/limit-watcher.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/limit-watcher-test.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); }; ko() { fail=$((fail+1)); echo "FAIL $*"; }

najde() { printf '%s' "$1" | bash "$skript" --je-limit; }

# hlášky vyčerpaného limitu: dnešní tvary (týdenní, obecný, pětihodinový, limit modelu, s oddělovačem) i starší
while IFS= read -r h; do
  [ -n "$h" ] || continue
  najde "$h" && ok || ko "limit nenalezen: $h"
done <<'EOF'
You've hit your weekly limit · resets Nov 18 at 12pm (Europe/Prague)
You've hit your limit · resets 3pm (Europe/Prague)
You've hit your session limit · resets 3pm
 ⎿  You've hit your 5-hour limit · resets 9:30pm (Europe/Prague)
You've hit your Opus limit · resets Mon 9am
5-hour limit reached ∙ resets 10pm
Weekly limit reached ∙ resets Nov 18, 12pm
Claude usage limit reached. Your limit will reset at 5pm (Europe/Prague).
EOF

# co limit není: běžící práce, český stav běhu, varování před limitem, výpis co-dela
while IFS= read -r h; do
  [ -n "$h" ] || continue
  najde "$h" && ko "falešný limit: $h" || ok
done <<'EOF'
✻ Spouštím blok stavby řezu 05… (esc to interrupt)
stav běhu: zastaveno: limit účtu do 18. 11. 12:00
▶ stavba řez 05 · běží 1 h 12 min · fáze 3/9 Review
Approaching weekly limit · resets Nov 18 at 12pm
strop forků z fronty těžkých příkazů se k vitestu nedostane
EOF

# hláška uprostřed obsahu pane (víc řádků), jak ji čte hlídač
pane=$(printf '%s\n' '⏺ Blok stavby řezu 14b běží.' "  ⎿  You've hit your weekly limit · resets Nov 18 at 12pm (Europe/Prague)" '' '> ')
najde "$pane" && ok || ko "limit v obsahu pane nenalezen"

# smyčka hlídače: stub tmux vypíše obsah pane jednou, podruhé hlásí zaniklou session (hlídač skončí); send-keys loguje
mkdir -p "$tmp/bin"
cat > "$tmp/bin/tmux" <<'STUB'
#!/usr/bin/env bash
case "$1" in
  capture-pane) [ -e "$STUB_DIR/precteno" ] && exit 1; : > "$STUB_DIR/precteno"; cat "$STUB_DIR/pane" ;;
  send-keys) shift; printf '%s\n' "$*" >> "$STUB_DIR/klavesy" ;;
esac
STUB
chmod +x "$tmp/bin/tmux"
hlidac() { # obsah pane → $klavesy (odeslané klávesy, každé volání send-keys jeden řádek)
  local d="$tmp/beh-$1"; mkdir -p "$d"; printf '%s\n' "$2" > "$d/pane"
  (cd "$d" && STUB_DIR="$d" PATH="$tmp/bin:$PATH" gtimeout 30 bash "$skript" pipeline 0 >/dev/null 2>&1); rc=$?
  klavesy=$(cat "$d/klavesy" 2>/dev/null)
}
hlidac necinna "$pane"
[ $rc -eq 0 ] && [ "$klavesy" = "$(printf '%s\n' '-t pipeline Enter' '-t pipeline pokračuj Enter')" ] && ok || ko "smycka-necinna: rc=$rc klávesy: $klavesy"
hlidac pracuje "$(printf '%s\n' "You've hit your limit · resets 3pm" '✻ Přemýšlím… (esc to interrupt)')"
[ $rc -eq 0 ] && [ -z "$klavesy" ] && ok || ko "smycka-pracuje: rc=$rc klávesy: $klavesy"
hlidac bez-limitu "$(printf '%s\n' '⏺ Blok stavby řezu 14b běží.' '> ')"
[ $rc -eq 0 ] && [ -z "$klavesy" ] && ok || ko "smycka-bez-limitu: rc=$rc klávesy: $klavesy"

# --- ovladač orca: přepnutí účtu a restart session. Stuby orca, claude, curl a osascript na PATH.
# Terminál Orcy hraje proces, který čte příkazy z roury a pouští je jako své děti (kořenový proces pty; stub orca ho
# vrací v `diagnostics memory`); proces claude hraje sleep se jménem claude pod ním, jeho PID nese marker.
# Stub orca loguje volání do $sd/volani a chová se jako terminál: text poslaný do terminálu, kde běží claude, je prompt
# („text:“), jinde příkaz shellu („příkaz:“, provede ho kořen terminálu); /exit ukončí claude jen v terminálu, kam přišel.
# Stub claude zapíše účet (CLAUDE_CONFIG_DIR) a argumenty, jako hook SessionStart zapíše do markeru svůj PID a účet
# (soubor bez-hooku to vypne), provede $sd/claude-akce (co session po restartu udělá) a dál běží jako proces claude.
trap 'kill $(cat "$tmp"/procesy 2>/dev/null) 2>/dev/null; rm -rf "$tmp"' EXIT
T=$(cd "$tmp" && pwd)   # bez zdvojeného lomítka z TMPDIR: hlídač cestu projektu čte z pwd
cat > "$tmp/bin/terminal" <<'STUB'
#!/usr/bin/env bash
exec 3<> "$1"
while IFS= read -r radek <&3; do
  eval "$radek" > /dev/null 2>&1 &
done
STUB
cat > "$tmp/bin/novy-terminal" <<'STUB'
#!/usr/bin/env bash
# novy-terminal <handle>: kořenový proces terminálu a jeho zápis do terminaly.json a pamet.json
h=$1; d=$STUB_DIR
mkfifo "$d/fifo-$h"
bash "$STUB_BIN/terminal" "$d/fifo-$h" > /dev/null 2>&1 &
k=$!; echo $k >> "$STUB_TMP/procesy"; echo $k > "$d/koren-$h"
[ -f "$d/terminaly.json" ] || echo '{"result":{"terminals":[]}}' > "$d/terminaly.json"
[ -f "$d/pamet.json" ] || echo '{"result":{"worktrees":[{"sessions":[]}]}}' > "$d/pamet.json"
jq --arg h "$h" --arg p "$STUB_PROJ" '.result.terminals += [{handle:$h, ptyId:("pty-" + $h), worktreePath:$p, writable:true}]' "$d/terminaly.json" > "$d/t.$$" && mv "$d/t.$$" "$d/terminaly.json"
jq --arg h "$h" --argjson k "$k" '.result.worktrees[0].sessions += [{sessionId:("pty-" + $h), pid:$k}]' "$d/pamet.json" > "$d/t.$$" && mv "$d/t.$$" "$d/pamet.json"
STUB
cat > "$tmp/bin/orca" <<'STUB'
#!/usr/bin/env bash
d=$STUB_DIR; zapis() { printf '%s\n' "$*" >> "$d/volani"; }
arg() { local k=$1; shift; while [ $# -gt 0 ]; do [ "$1" = "$k" ] && { printf '%s' "${2:-}"; return 0; }; shift; done; return 1; }
ma() { local k=$1 a; shift; for a in "$@"; do [ "$a" = "$k" ] && return 0; done; return 1; }
claude_pod() { # handle → pidy procesů claude pod kořenem terminálu
  local k; k=$(cat "$d/koren-$1" 2>/dev/null) || return 0
  ps -axo pid=,ppid=,args= | awk -v k="$k" '{ pid[NR] = $1; par[NR] = $2; jm[NR] = $3 }
    END { pod[k] = 1; z = 1; while (z) { z = 0; for (i = 1; i <= NR; i++) if (!(pid[i] in pod) && (par[i] in pod)) { pod[pid[i]] = 1; z = 1 } }
          for (i = 1; i <= NR; i++) if ((pid[i] in pod) && jm[i] == "claude") print pid[i] }'
}
case "${1:-} ${2:-}" in
  "account list") cat "$d/ucty.json" ;;
  "account select") zapis "account select $(arg --account "$@")"; [ ! -e "$d/select-selze" ] ;;
  "terminal list") if ma --limit "$@"; then cat "$d/terminaly.json"; else jq '.result.terminals = [] | .result.truncated = true' "$d/terminaly.json"; fi ;;
  "diagnostics memory") [ -e "$d/pamet-selze" ] && exit 1; cat "$d/pamet.json" ;;
  "terminal read")
    h=$(arg --terminal "$@"); f="$d/obrazovka-$h"; [ -f "$f" ] || f="$d/obrazovka"
    # složka obrazovky/ dává obsah po čteních: n-té čtení vrátí soubor n, další soubor posledni
    if [ -d "$d/obrazovky" ]; then n=$(( $(cat "$d/obrazovky/n" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$d/obrazovky/n"; f="$d/obrazovky/$n"; [ -f "$f" ] || f="$d/obrazovky/posledni"; fi
    [ -f "$f" ] || exit 1
    jq -Rs --arg z "$(cat "$d/zdroj" 2>/dev/null || echo screen)" '{result:{terminal:{status:"running", source:$z, tail:(split("\n"))}}}' < "$f" ;;
  "terminal send")
    h=$(arg --terminal "$@")
    if ma --interrupt "$@"; then zapis "send $h přerušení"; exit 0; fi
    t=$(arg --text "$@"); bezi=$(claude_pod "$h")
    case "$t" in
      $'\r') zapis "send $h Enter"; [ ! -e "$d/exit-dialog" ] || [ -z "$bezi" ] || { rm "$d/exit-dialog"; printf '> \n' > "$d/obrazovka"; kill $bezi 2>/dev/null; } ;;
      /exit) zapis "send $h /exit"
        if [ -e "$d/exit-dialog" ]; then cp "$d/exit-dialog" "$d/obrazovka"   # práce na pozadí: dialog místo konce
        else [ -e "$d/exit-ignoruj" ] || [ -z "$bezi" ] || kill $bezi 2>/dev/null; fi ;;
      *)
        case "$t" in *"claude --resume"*) [ -e "$d/send-selze" ] && exit 1 ;; esac
        if [ -n "$bezi" ]; then zapis "send $h text: $t"
        else zapis "send $h příkaz: $t"; printf '%s\n' "$t" > "$d/fifo-$h"; fi ;;
    esac ;;
  "terminal create")
    [ -e "$d/create-selze" ] && exit 1
    [ -e "$d/create-cesta-selze" ] && ma --worktree "$@" && exit 1
    zapis "terminal create $(arg --worktree "$@")$(ma --keep-open "$@" && echo ' --keep-open') příkaz: $(arg --command "$@")"
    bash "$STUB_BIN/novy-terminal" term_novy; printf '%s\n' "$(arg --command "$@")" > "$d/fifo-term_novy"
    echo '{"result":{"terminal":{"handle":"term_novy"}}}' ;;
  "slack post")
    [ -e "$d/slack-selze" ] && { zapis "slack post $3 selhal"; exit 1; }
    n=$(( $(ls "$d" | grep -c '^slack-[0-9]') + 1 )); zapis "slack post $3"; cp "$(arg --text-file "$@")" "$d/slack-$n.txt" ;;
  *) zapis "NEZNÁMÉ $*"; exit 1 ;;
esac
STUB
cat > "$tmp/bin/claude" <<'STUB'
#!/usr/bin/env bash
printf 'účet=%s argumenty=%s\n' "${CLAUDE_CONFIG_DIR-<bez CLAUDE_CONFIG_DIR>}" "$*" >> "$STUB_DIR/claude"
echo $$ >> "$STUB_TMP/procesy"
if [ ! -e "$STUB_DIR/bez-hooku" ]; then
  jq --argjson p $$ --arg c "${CLAUDE_CONFIG_DIR-}" '.claude_pid = $p | .config_dir = $c' docs/.orchestrator-run > "$STUB_DIR/m.$$" && mv "$STUB_DIR/m.$$" docs/.orchestrator-run
fi
[ -f "$STUB_DIR/claude-akce" ] && . "$STUB_DIR/claude-akce"
exec -a claude sleep 300
STUB
printf '#!/usr/bin/env bash\n{ printf "%%s\\n" "$*"; cat; echo; } >> "$STUB_DIR/curl"\n' > "$tmp/bin/curl"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$STUB_DIR/osascript"\n' > "$tmp/bin/osascript"
chmod +x "$tmp/bin/orca" "$tmp/bin/claude" "$tmp/bin/curl" "$tmp/bin/osascript" "$tmp/bin/terminal" "$tmp/bin/novy-terminal"
mkdir -p "$T/home/.claude"
# přihlášení mimo Orcu (system) schválený směr z účtu a nemá, dokud ho scénář nedoplní
jq -n '{oauthAccount:{accountUuid:"u-s", organizationUuid:"o-s"}, approvedAccountMoves:{}}' > "$T/home/.claude.json"

HLASKA="You've hit your limit · resets 3pm"
stub_env() { STUB_DIR="$sd" STUB_PROJ="$p" STUB_BIN="$tmp/bin" STUB_TMP="$tmp" HOME="$T/home" PATH="$tmp/bin:$PATH" "$@"; }
terminal() { stub_env bash "$tmp/bin/novy-terminal" "$1"; koren=$(cat "$sd/koren-$1"); }   # handle → kořen v $koren
proces() { # handle [jméno procesu, výchozí claude] → proces pod kořenem terminálu, PID v $pid
  rm -f "$sd/pid-$1"; printf "bash -c 'echo \$\$ > \"\$0\"; exec -a %s sleep 300' '%s'\n" "${2:-claude}" "$sd/pid-$1" > "$sd/fifo-$1"
  local i=0; while [ ! -s "$sd/pid-$1" ] && [ $i -lt 100 ]; do sleep 0.05; i=$((i + 1)); done
  pid=$(cat "$sd/pid-$1"); echo "$pid" >> "$tmp/procesy"; az_proces "$pid" "${2:-claude}"
}
je_proces() { ps -o args= -p "$1" 2>/dev/null | grep -q "^$2"; }   # pid, začátek příkazové řádky
az_proces() { local i=0; while ! je_proces "$1" "$2" && [ $i -lt 100 ]; do sleep 0.05; i=$((i + 1)); done; }
mimo_orcu() { bash -c 'exec -a claude sleep 300' > /dev/null 2>&1 & pid=$!; echo $pid >> "$tmp/procesy"; disown $pid 2>/dev/null; az_proces "$pid" claude; }   # claude mimo terminály Orcy
zabij() { kill "$1" 2>/dev/null; local i=0; while kill -0 "$1" 2>/dev/null && [ $i -lt 40 ]; do sleep 0.05; i=$((i + 1)); done; }
marker_pid() { jq --argjson pid "$1" '.claude_pid = $pid' "$p/docs/.orchestrator-run" > "$sd/m" && mv "$sd/m" "$p/docs/.orchestrator-run"; }
novy() { # jméno [config_dir session, výchozí ucet-a] → projekt $p, stuby $sd, terminál term_s s procesem claude ($pid);
         # účty a, b, c se schválenými směry všemi směry a se sdílenou složkou projects (přepis session leží pod a)
  p="$T/o-$1"; sd="$T/o-$1-stub"; mkdir -p "$p/docs" "$sd"
  local u v moves
  for u in a b c; do
    moves='{}'; for v in a b c s; do [ "$v" = "$u" ] || moves=$(jq -c --arg k "login:u-$v:o-$v>login:u-$u:o-$u" '. + {($k): true}' <<< "$moves"); done
    mkdir -p "$sd/ucet-$u"; jq -n --arg u "$u" --argjson m "$moves" '{oauthAccount:{accountUuid:("u-" + $u), organizationUuid:("o-" + $u)}, approvedAccountMoves:$m}' > "$sd/ucet-$u/.claude.json"
  done
  mkdir -p "$sd/ucet-a/projects/-p"; : > "$sd/ucet-a/projects/-p/sess-hl.jsonl"; ln -s "$sd/ucet-a/projects" "$sd/ucet-b/projects"; ln -s "$sd/ucet-a/projects" "$sd/ucet-c/projects"
  jq -n --arg d "$sd" --arg h "$T/home/.claude" '{result:{accounts:[{id:"id-a", email:"a@x.test", home:($d + "/ucet-a")}, {id:"id-b", email:"b@x.test", home:($d + "/ucet-b")}, {id:"id-c", email:"c@x.test", home:($d + "/ucet-c")}], activeAccountId:"id-a", systemDefaultHome:$h, systemDefaultEmail:"s@x.test"}}' > "$sd/ucty.json"
  terminal term_s; proces term_s
  jq -n --argjson pid "$pid" --arg c "${2-$sd/ucet-a}" '{session_id:"sess-hl", started:"2026-12-17T08:00:00Z", vize:"docs/vize/v.md", slug:"v", claude_args:"claude --dangerously-skip-permissions --autocompact 400k", claude_pid:$pid, config_dir:$c}' > "$p/docs/.orchestrator-run"
  printf '# Běh vize v\nstav běhu: běží workflow blok-stavby řez 01\n' > "$p/docs/handoff.md"
  printf '%s\n' '⏺ Blok stavby řezu 01 běží.' '> ' > "$sd/obrazovka"
  # session po restartu pracuje: handoff se pohne a na obrazovce přibude prompt hlídače a odpověď
  printf '%s\n' 'printf "# Běh vize v\nstav běhu: běží workflow blok-stavby řez 02\n" > docs/handoff.md' \
    'printf "%s\n" "> pokračuj" "⏺ Pokračuji podle handoffu." "> " >> "$STUB_DIR/obrazovka"' > "$sd/claude-akce"
}
limit() { # error detail [config_dir] [at] → docs/.limit, jak ho píše hook StopFailure
  jq -cn --arg e "$1" --arg d "$2" --arg c "${3-$sd/ucet-a}" --arg t "${4:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}" '{at:$t, session_id:"sess-hl", error:$e, detail:$d, config_dir:$c}' > "$p/docs/.limit"
}
vyckava() { # id účtu [sekund do resetu] → stavový soubor účtů
  local t; t=$(cat "$sd/stav-ucty.json" 2>/dev/null || echo '{}')
  jq --arg u "$1" --argjson r "$(( $(date +%s) + ${2:-3600} ))" '.ucty[$u] = {vycerpan: 1, reset: $r, hlaska: "x"}' <<< "$t" > "$sd/stav-ucty.json"
}
hl() { # další argumenty hlídače → $o, $rc, $volani (volání stubu orca)
  o=$(cd "$p" && stub_env env TZ=UTC DEV_PIPELINE_UCTY="$sd/stav-ucty.json" \
      DEV_PIPELINE_HLIDAC_KROK=0.05 DEV_PIPELINE_HLIDAC_KROK_OVERENI=0.1 DEV_PIPELINE_HLIDAC_PAUZA=0 DEV_PIPELINE_HLIDAC_PRUCHODU="${PRUCHODU:-1}" \
      DEV_PIPELINE_HLIDAC_RESET_S="${RESET_S:-18000}" DEV_PIPELINE_HLIDAC_KLID_S="${KLID_S:-0}" gtimeout 120 bash "$skript" "$p" --interval "${INTERVAL:-0}" "$@" 2>&1); rc=$?
  volani=$(cat "$sd/volani" 2>/dev/null)
}
# Akce na pozadí za běhu hlídače, navázaná na jeho stav místo na čas: „start“ = hlídač ověřil terminál a hlídá,
# „log:<text>“ = text je v docs/.hlidac.log, jinak cesta souboru, který má vzniknout (například první zpráva do Slacku).
az() {
  local na=$1 proj=$p; shift
  ( i=0
    while [ $i -lt 600 ]; do
      case "$na" in
        start) grep -qs 'Hlídám session' "$proj/docs/.hlidac.log" && break ;;
        log:*) grep -qsF -- "${na#log:}" "$proj/docs/.hlidac.log" && break ;;
        *) [ -e "$na" ] && break ;;
      esac
      sleep 0.05; i=$((i + 1))
    done
    sleep 0.2; "$@" ) > /dev/null 2>&1 &
}
reset_uctu() { jq -r --arg u "$1" '.ucty[$u].reset // empty' "$sd/stav-ucty.json" 2>/dev/null; }
prikaz() { echo "send ${2:-term_s} příkaz: cd $p && CLAUDE_CONFIG_DIR=$sd/ucet-$1 claude --resume sess-hl --dangerously-skip-permissions --autocompact 400k 'pokračuj'"; }
PRED=$(printf '%s\n' 'send term_s přerušení' 'send term_s /exit')
obrazovka() { printf '%s\n' "$@" > "$sd/obrazovka"; }

# pořadí volání: přerušení a /exit, výběr účtu, příkaz s --resume <id> a složkou dalšího účtu, „pokračuj“; restart ověřen
novy poradi; limit rate_limit "429 | $HLASKA"; puvodni=$pid; hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && ok || ko "orca-poradi: rc=$rc volání: $volani | $o"
[ "$(cat "$sd/claude")" = "účet=$sd/ucet-b argumenty=--resume sess-hl --dangerously-skip-permissions --autocompact 400k pokračuj" ] && ok || ko "orca-claude: $(cat "$sd/claude" 2>&1)"
kill -0 "$puvodni" 2>/dev/null && ko "orca-exit: proces claude po /exit žije" || ok
r=$(reset_uctu id-a); [ -n "$r" ] && [ "$(TZ=UTC date -r "$r" +%H:%M)" = 15:00 ] && [ "$r" -gt "$(date +%s)" ] && [ -z "$(reset_uctu id-b)" ] && [ ! -d "$sd/stav-ucty.json.lock" ] && ok || ko "orca-stav-uctu: $(cat "$sd/stav-ucty.json" 2>&1)"
printf '%s' "$o" | grep -qF 'restart ověřen: běh pokračuje pod účtem b@x.test' && [ ! -e "$sd/slack-1.txt" ] && [ ! -e "$sd/osascript" ] && ok || ko "orca-overeno: $o"
# razítko: první řádek epocha, pid hlídače, vyřízený limit; log v docs/.hlidac.log
IFS= read -r raz < "$p/docs/.hlidac"; [ $(( $(date +%s) - raz )) -le 5 ] && grep -q '^pid=[0-9]*$' "$p/docs/.hlidac" && grep -q '^limit=20' "$p/docs/.hlidac" && ! grep -q '^ceka_do=' "$p/docs/.hlidac" && grep -qF 'restart pod účtem b@x.test' "$p/docs/.hlidac.log" && ok || ko "orca-razitko: $(cat "$p/docs/.hlidac" 2>&1)"
# týž docs/.limit podruhé (další průchod, i nový hlídač po restartu): vyřízený se nevyřizuje znovu; hláška limitu, která
# po restartu zůstala v historii na obrazovce nečinné session, nový limit není (byla tam už při startu hlídače)
: > "$sd/volani"; nove=$(jq -r .claude_pid "$p/docs/.orchestrator-run")
printf '%s\n' "  ⎿  You've hit your limit · resets 3pm" '> pokračuj' '⏺ Pokračuji podle handoffu.' '> ' > "$sd/obrazovka"; INTERVAL=1 PRUCHODU=3 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && kill -0 "$nove" 2>/dev/null && ok || ko "orca-vyrizeny-znovu: rc=$rc $volani | $o"

# účet ve vyčkávání se přeskočí
novy vyckavani; vyckava id-b; limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-c' "$(prikaz c)")" ] && printf '%s' "$o" | grep -qF 'účet b@x.test: ve vyčkávání do' && ok || ko "orca-vyckavani: rc=$rc $volani | $o"
# účet bez schváleného směru přenosu z účtu session se přeskočí
novy bez-smeru; jq 'del(.approvedAccountMoves["login:u-a:o-a>login:u-b:o-b"])' "$sd/ucet-b/.claude.json" > "$sd/j" && mv "$sd/j" "$sd/ucet-b/.claude.json"
limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-c' "$(prikaz c)")" ] && printf '%s' "$o" | grep -qF 'účet b@x.test: přenos session z účtu id-a není schválený' && ok || ko "orca-bez-smeru: rc=$rc $volani | $o"
# složka účtu s mezerou (Orca je drží pod „Application Support“): do příkazu jde v uvozovkách a claude ji dostane celou
novy mezera; mv "$sd/ucet-b" "$sd/ucet b"; jq --arg h "$sd/ucet b" '(.result.accounts[] | select(.id == "id-b") | .home) = $h' "$sd/ucty.json" > "$sd/j" && mv "$sd/j" "$sd/ucty.json"
limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ "$(printf '%s\n' "$volani" | tail -1)" = "send term_s příkaz: cd $p && CLAUDE_CONFIG_DIR='$sd/ucet b' claude --resume sess-hl --dangerously-skip-permissions --autocompact 400k 'pokračuj'" ] && [ "$(cat "$sd/claude")" = "účet=$sd/ucet b argumenty=--resume sess-hl --dangerously-skip-permissions --autocompact 400k pokračuj" ] && ok || ko "orca-mezera: $volani | $(cat "$sd/claude" 2>&1)"
# pořadí z --ucty (id i e-mail), účet mimo seznam se nebere
novy ucty-volba; limit rate_limit "$HLASKA"; hl --terminal orca:term_s --ucty 'id-a, c@x.test'
[ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-c' "$(prikaz c)")" ] && ok || ko "orca-ucty-volba: $volani"
# účet, pod kterým není vidět přepis session, se přeskočí
novy bez-prepisu; rm "$sd/ucet-b/projects"; mkdir -p "$sd/ucet-b/projects"
limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-c' "$(prikaz c)")" ] && printf '%s' "$o" | grep -qF 'účet b@x.test: pod jeho složkou není vidět přepis session' && ok || ko "orca-bez-prepisu: $volani | $o"

# všechny účty vyčerpané: žádný restart, jedna zpráva na místo z --slack, s webhookem i curl, osascript a log;
# po resetu účtu session hlídač ověří, že pořád stojí, pošle Enter a „pokračuj“ a druhou zprávu
novy vycerpane; vyckava id-b 7200; vyckava id-c 9000; vyckava system 9000; limit rate_limit 'Claude usage limit reached.'
RESET_S=4 INTERVAL=1 PRUCHODU=7 DEV_PIPELINE_SLACK_WEBHOOK=https://hooks.slack.test/T/B/x hl --terminal orca:term_s --slack 'slack:T1:C2:1700.1'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' 'slack post slack:T1:C2:1700.1' 'send term_s Enter' 'send term_s text: pokračuj' 'slack post slack:T1:C2:1700.1')" ] && kill -0 "$pid" 2>/dev/null && [ ! -e "$sd/claude" ] && ok || ko "orca-vycerpane-volani: rc=$rc $volani | $o"
z=$(cat "$sd/slack-1.txt" 2>/dev/null)
for kus in 'dev-pipeline: běh stojí na limitu účtu, žádný další účet není použitelný' "projekt: o-vycerpane ($p)" 'vize: docs/vize/v.md' 'stav běhu: běží workflow blok-stavby řez 01' 'a@x.test (reset ' 'b@x.test (reset ' 'c@x.test (reset ' 'nejbližší reset: '; do
  printf '%s' "$z" | grep -qF -- "$kus" && ok || ko "orca-zprava-1: chybí „${kus}“ v: $z"
done
grep -qF 'běh pokračuje po resetu limitu účtu' "$sd/slack-2.txt" 2>/dev/null && grep -qF 'účet: a@x.test' "$sd/slack-2.txt" && ok || ko "orca-zprava-2: $(cat "$sd/slack-2.txt" 2>&1)"
[ "$(grep -c 'https://hooks.slack.test/T/B/x' "$sd/curl")" = 2 ] && grep -q '"text": *"dev-pipeline: běh stojí na limitu účtu' "$sd/curl" && ok || ko "orca-webhook: $(cat "$sd/curl" 2>&1)"
[ "$(wc -l < "$sd/osascript" | tr -d ' ')" = 2 ] && grep -qF 'žádný další účet není použitelný' "$p/docs/.hlidac.log" && ok || ko "orca-osascript-log: $(cat "$sd/osascript" 2>&1)"
# bez --slack a bez webhooku jen osascript a log; čekání na reset přežije restart hlídače (razítko nese ceka_do se session
# a záznamem limitu, ke kterým patří)
novy vycerpane-bez-slacku; vyckava id-b; vyckava id-c; vyckava system; limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -z "$volani" ] && [ ! -e "$sd/curl" ] && [ -s "$sd/osascript" ] && grep -q '^ceka_do=[0-9]*$' "$p/docs/.hlidac" && grep -qx 'ceka_session=sess-hl' "$p/docs/.hlidac" && grep -q '^ceka_limit=20' "$p/docs/.hlidac" && ok || ko "orca-bez-slacku: rc=$rc $volani $(cat "$p/docs/.hlidac")"
: > "$sd/osascript"; PRUCHODU=2 hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -z "$volani" ] && [ ! -s "$sd/osascript" ] && grep -q '^ceka_do=[0-9]*$' "$p/docs/.hlidac" && ok || ko "orca-ceka-po-restartu-hlidace: $volani $(cat "$sd/osascript") | $o"

# D1: čekání z razítka dřívějšího hlídače, které patří jinému záznamu limitu, se nepřebírá: session, kterou mezitím někdo
# pustil pod jiným účtem a která pracuje, nedostane přerušení, /exit ani restart a do Slacku nejde „běh pokračuje“
novy d1-stare-razitko; jq --arg c "$sd/ucet-b" '.config_dir = $c' "$p/docs/.orchestrator-run" > "$sd/m" && mv "$sd/m" "$p/docs/.orchestrator-run"
printf '%s\n' '✻ Pracuji na řezu 03… (esc to interrupt)' > "$sd/obrazovka"
printf '%s\npid=99999\nceka_do=%s\n' "$(date +%s)" "$(( $(date +%s) - 86400 ))" > "$p/docs/.hlidac"; hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && kill -0 "$pid" 2>/dev/null && printf '%s' "$o" | grep -qF 'čekání na reset z razítka dřívějšího hlídače patří jiné session nebo jinému záznamu limitu, nepřebírám' && ok || ko "d1-stare-razitko: rc=$rc $volani | $o"
# totéž s razítkem, které sedí na session i záznam limitu: po resetu obrazovka ukazuje běžící tah, ale session od záznamu
# nepostoupila (ukazatel může patřit čekání na reset). Žádný zásah a napřed ani zpráva; když to trvá, zpráva, že session
# nepostoupila, a čekání trvá dál
novy d1-session-pracuje; vyckava id-b; vyckava id-c; vyckava system; limit rate_limit "$HLASKA"; hl --terminal orca:term_s --slack '#beh'
obrazovka '✻ Pracuji na řezu 03… (esc to interrupt)'; sed -i '' "s/^ceka_do=.*/ceka_do=$(( $(date +%s) - 5 ))/" "$p/docs/.hlidac"; : > "$sd/volani"; hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && kill -0 "$pid" 2>/dev/null && grep -q '^ceka_do=' "$p/docs/.hlidac" && ok || ko "d1-session-pracuje: rc=$rc $volani | $o"
DEV_PIPELINE_HLIDAC_PRACE_S=0 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = 'slack post #beh' ] && kill -0 "$pid" 2>/dev/null && grep -qF 'dev-pipeline: session od záznamu limitu nepostoupila a obrazovka ukazuje běžící tah; hlídač nezasahuje a ověřuje dál' "$sd/slack-2.txt" && grep -qF 'po resetu limitu' "$sd/slack-2.txt" && grep -q '^ceka_do=' "$p/docs/.hlidac" && ok || ko "d1-session-pracuje-dlouho: rc=$rc $volani | $(cat "$sd/slack-2.txt" 2>&1) | $o"
# po resetu se handoff od záznamu limitu změnil (session pokračovala sama a teď čeká na blok): žádný zásah
novy d1-handoff-zmenen; vyckava id-b; vyckava id-c; vyckava system; limit rate_limit 'Claude usage limit reached.'
touch -t "$(date -v-9M +%Y%m%d%H%M)" "$p/docs/handoff.md"; touch -t "$(date -v-8M +%Y%m%d%H%M)" "$p/docs/.limit"
pokracovala() { printf '# Běh vize v\nstav běhu: běží workflow blok-stavby řez 02\n' > "$p/docs/handoff.md"; }; az "$sd/slack-1.txt" pokracovala
RESET_S=4 INTERVAL=1 PRUCHODU=7 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' 'slack post #beh' 'slack post #beh')" ] && grep -qF 'běh mezitím pokračuje bez zásahu hlídače' "$sd/slack-2.txt" && grep -qF 'docs/handoff.md se po záznamu limitu změnil' "$sd/slack-2.txt" && ok || ko "d1-handoff-zmenen: rc=$rc $volani | $(cat "$sd/slack-2.txt" 2>&1) | $o"
# po resetu model mezitím odpověděl (přepis session nese skutečnou odpověď novější než záznam limitu): žádný zásah;
# syntetická odpověď (hláška limitu) se za odpověď nepočítá
novy d1-model-odpovedel; vyckava id-b; vyckava id-c; vyckava system; limit rate_limit 'Claude usage limit reached.' "$sd/ucet-a" 2026-12-17T09:00:00Z
jq -cn '{type:"assistant", timestamp:"2026-12-17T09:30:00.000Z", message:{model:"claude-opus-5-5", content:[{type:"text", text:"Pokračuji."}]}}' >> "$sd/ucet-a/projects/-p/sess-hl.jsonl"
jq -cn '{type:"assistant", timestamp:"2026-12-17T09:40:00.000Z", isApiErrorMessage:true, message:{model:"<synthetic>", content:[{type:"text", text:"You hit a limit"}]}}' >> "$sd/ucet-a/projects/-p/sess-hl.jsonl"
hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF 'model po záznamu limitu odpověděl, session pokračovala; nezasahuji' && [ -z "$(reset_uctu id-a)" ] && ok || ko "d1-model-odpovedel: rc=$rc $volani | $o"
novy d1-jen-synteticka; limit rate_limit "$HLASKA" "$sd/ucet-a" 2026-12-17T09:00:00Z
jq -cn '{type:"assistant", timestamp:"2026-12-17T08:30:00.000Z", message:{model:"claude-opus-5-5", content:[{type:"text", text:"Dřív."}]}}' >> "$sd/ucet-a/projects/-p/sess-hl.jsonl"
jq -cn '{type:"assistant", timestamp:"2026-12-17T09:40:00.000Z", message:{model:"<synthetic>", content:[{type:"text", text:"limit"}]}}' >> "$sd/ucet-a/projects/-p/sess-hl.jsonl"
hl --terminal orca:term_s
[ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && ok || ko "d1-jen-synteticka: $volani | $o"

# druhý účet je vyčerpaný taky (nový docs/.limit po restartu): zapíše se do vyčkávání a zkusí se další, jednou
novy druhy-vycerpany; limit rate_limit "$HLASKA" "$sd/ucet-a" 2026-12-17T09:00:00Z
cat > "$sd/claude-akce" <<'AKCE'
case "$CLAUDE_CONFIG_DIR" in
  */ucet-b) jq -cn --arg c "$CLAUDE_CONFIG_DIR" '{at:"2026-12-17T09:01:00Z", session_id:"sess-hl", error:"rate_limit", detail:"5-hour limit reached ∙ resets 10pm", config_dir:$c}' > docs/.limit ;;
  *) printf '# Běh vize v\nstav běhu: běží workflow blok-stavby řez 02\n' > docs/handoff.md ;;
esac
AKCE
hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)" "$PRED" 'account select id-c' "$(prikaz c)")" ] && ok || ko "orca-druhy-vycerpany: rc=$rc $volani | $o"
r=$(reset_uctu id-b); [ -n "$r" ] && [ "$(TZ=UTC date -r "$r" +%H:%M)" = 22:00 ] && [ -z "$(reset_uctu id-c)" ] && grep -qxF 'limit=2026-12-17T09:01:00Z' "$p/docs/.hlidac" && [ ! -e "$sd/slack-1.txt" ] && ok || ko "orca-druhy-vycerpany-stav: $(cat "$sd/stav-ucty.json") $(cat "$p/docs/.hlidac")"
# D7: restart se do 5 minut neověřil a session pod novým účtem běží (čeká na blok, handoff ani obrazovka se nehnuly):
# druhý pokus se nedělá, session se nepřerušuje, jde jen zpráva
novy d7-neovereno; limit rate_limit "$HLASKA"; : > "$sd/claude-akce"; hl --terminal orca:term_s --slack '#beh'
nove=$(jq -r .claude_pid "$p/docs/.orchestrator-run")
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)" 'slack post #beh')" ] && kill -0 "$nove" 2>/dev/null && ok || ko "d7-neovereno: rc=$rc $volani | $o"
grep -qF 'restart pod účtem b@x.test se do 5 minut neověřil, session běží; hlídač dál nezasahuje' "$sd/slack-1.txt" && ! grep -q '^ceka_do=' "$p/docs/.hlidac" && [ -z "$(reset_uctu id-b)" ] && ok || ko "d7-neovereno-zprava: $(cat "$sd/slack-1.txt" 2>&1) $(cat "$p/docs/.hlidac")"
# D7: kladný důkaz neúspěchu pustí druhý pokus: claude po příkazu neběží (resume selhal, hook se nespustil)
novy d7-resume-selhal; limit rate_limit "$HLASKA"; : > "$sd/bez-hooku"
printf '%s\n' 'case "$CLAUDE_CONFIG_DIR" in */ucet-b) exit 1 ;; *) printf "# Běh vize v\nstav běhu: běží workflow blok-stavby řez 02\n" > docs/handoff.md ;; esac' > "$sd/claude-akce"
hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)" 'account select id-c' "$(prikaz c)")" ] && printf '%s' "$o" | grep -qF 'restart pod účtem b@x.test selhal: claude po příkazu restartu neběží' && ok || ko "d7-resume-selhal: rc=$rc $volani | $o"
# D7: dialog o cizím účtu na obrazovce (claude stojí, hook nezapsal PID): druhý pokus ten proces ukončí a zkusí další účet
novy d7-dialog; limit rate_limit "$HLASKA"; : > "$sd/bez-hooku"
cat > "$sd/claude-akce" <<'AKCE'
case "$CLAUDE_CONFIG_DIR" in
  */ucet-b) printf '%s\n' 'This session belongs to another account, so nothing was sent.' '❯ Exit' > "$STUB_DIR/obrazovka" ;;
  *) printf '%s\n' '⏺ Pokračuji.' '> ' > "$STUB_DIR/obrazovka"; printf '# Běh vize v\nstav běhu: běží workflow blok-stavby řez 02\n' > docs/handoff.md ;;
esac
AKCE
hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)" "$PRED" 'account select id-c' "$(prikaz c)")" ] && printf '%s' "$o" | grep -qF 'restart pod účtem b@x.test selhal: dialog o cizím účtu' && ok || ko "d7-dialog: rc=$rc $volani | $o"

# claude po /exit neskončí: příkaz restartu se do běžící session nepíše
novy exit-ignorovan; : > "$sd/exit-ignoruj"; limit rate_limit "$HLASKA"; hl --terminal orca:term_s --ucty id-a,id-b
[ $rc -eq 0 ] && ! printf '%s' "$volani" | grep -q 'claude --resume' && [ "$(printf '%s\n' "$volani" | grep -c '/exit')" = 2 ] && kill -0 "$pid" 2>/dev/null && printf '%s' "$o" | grep -qF 'do stropu neskončil, session nerestartuji' && ok || ko "orca-exit-ignorovan: rc=$rc $volani | $o"
# session s blokem na pozadí nebo s cronem: /exit otevře dialog, hlídač potvrdí ukončení a restartuje
dialog() { printf '%s\n' '❯ /exit' '  Background work is running' '  The following will stop when you exit:' '  workflow · blok stavby řezu' "$@" '  enter to confirm · esc to cancel' > "$sd/exit-dialog"; }
novy exit-dialog; dialog '  ❯ 1. Exit and stop tasks' '    2. Move to background and exit' '    3. Stay'; limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'send term_s Enter' 'account select id-b' "$(prikaz b)")" ] && ! kill -0 "$pid" 2>/dev/null && printf '%s' "$o" | grep -qF 'ukončení potvrzeno (Exit and stop tasks)' && printf '%s' "$o" | grep -qF 'restart ověřen' && ok || ko "orca-exit-dialog: rc=$rc $volani | $o"
# kurzor stojí na jiné volbě: hlídač nic nepotvrdí, session nerestartuje a účet v Orce nemění
novy exit-dialog-jinde; dialog '    1. Exit and stop tasks' '    2. Move to background and exit' '  ❯ 3. Stay'; limit rate_limit "$HLASKA"; hl --terminal orca:term_s --ucty id-a,id-b
[ $rc -eq 0 ] && ! printf '%s' "$volani" | grep -qE 'Enter|claude --resume|account select' && kill -0 "$pid" 2>/dev/null && printf '%s' "$o" | grep -qF 'do stropu neskončil, session nerestartuji' && ok || ko "orca-exit-dialog-jinde: rc=$rc $volani | $o"
# účet, který si Orca mezitím vybrala sama, jde první a znovu se nevolí; mimo --ucty se nebere
aktivni() { jq --arg a "$1" '.result.activeAccountId = $a' "$sd/ucty.json" > "$sd/j" && mv "$sd/j" "$sd/ucty.json"; }
novy aktivni-prvni; aktivni id-c; limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" "$(prikaz c)")" ] && ok || ko "orca-aktivni-prvni: rc=$rc $volani | $o"
novy aktivni-mimo; aktivni id-c; limit rate_limit "$HLASKA"; hl --terminal orca:term_s --ucty id-a,id-b
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && ok || ko "orca-aktivni-mimo: rc=$rc $volani | $o"
# --plugin-dir: existující složka se přenese; cesta s mezerou, kterou `ps` rozdělil, se vynechá i se zbytkem
novy plugin-dir; mkdir -p "$sd/plugin"
jq --arg x "$sd/plugin" --arg y "$sd/neni/Application Support/orca-agent-view" '.claude_args = "claude --dangerously-skip-permissions --plugin-dir " + $x + " --effort xhigh /dev-pipeline:orchestrate docs/vize/v.md --plugin-dir " + $y' "$p/docs/.orchestrator-run" > "$sd/m" && mv "$sd/m" "$p/docs/.orchestrator-run"
limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ "$(cat "$sd/claude")" = "účet=$sd/ucet-b argumenty=--resume sess-hl --dangerously-skip-permissions --plugin-dir $sd/plugin --effort xhigh pokračuj" ] && ok || ko "orca-plugin-dir: $(cat "$sd/claude" 2>&1) | $o"
# session spadla za běhu hlídače (terminál ověřil, dokud běžela) a v terminálu čeká shell: bez přerušení a /exit rovnou
# příkaz restartu
novy mrtva-session; umre() { zabij "$pid"; sleep 0.2; limit rate_limit "$HLASKA"; }; az start umre
INTERVAL=1 PRUCHODU=3 hl --terminal orca:term_s
[ "$volani" = "$(printf '%s\n' 'account select id-b' "$(prikaz b)")" ] && ok || ko "orca-mrtva-session: $volani | $o"
# D4: session spadla a v jejím terminálu běží jiný claude (ruční session): příkaz restartu se do něj nepíše, nic se
# nepřerušuje, jde zpráva
novy d4-rucni-claude; rucni() { zabij "$pid"; proces term_s; limit rate_limit "$HLASKA"; }; az start rucni
INTERVAL=1 PRUCHODU=3 hl --terminal orca:term_s --slack '#beh'; rucni_pid=$(cat "$sd/pid-term_s")
[ $rc -eq 0 ] && [ "$volani" = 'slack post #beh' ] && kill -0 "$rucni_pid" 2>/dev/null && [ ! -e "$sd/claude" ] && ok || ko "d4-rucni-claude: rc=$rc $volani | $o"
grep -qF "restart neproveden (v terminálu term_s běží claude (pid $rucni_pid), příkaz restartu do něj nepíšu)" "$sd/slack-1.txt" && ok || ko "d4-rucni-claude-zprava: $(cat "$sd/slack-1.txt" 2>&1)"
# D4: v terminálu po session běží jiný program (dev server): totéž
novy d4-jiny-program; jiny() { zabij "$pid"; proces term_s node; limit rate_limit "$HLASKA"; }; az start jiny
INTERVAL=1 PRUCHODU=3 hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF 'běží node (pid ' && ok || ko "d4-jiny-program: rc=$rc $volani | $o"
# terminál session zanikl (send selže): příkaz jde do nového terminálu téže složky
novy terminal-zanikl; : > "$sd/send-selze"; az start umre
INTERVAL=1 PRUCHODU=3 hl --terminal orca:term_s
[ $rc -eq 0 ] && printf '%s\n' "$volani" | grep -qxF "terminal create path:$p --keep-open příkaz: cd $p && CLAUDE_CONFIG_DIR=$sd/ucet-b claude --resume sess-hl --dangerously-skip-permissions --autocompact 400k 'pokračuj'" && printf '%s' "$o" | grep -qF 'session běží v novém term_novy' && printf '%s' "$o" | grep -qF 'restart ověřen' && ok || ko "orca-terminal-zanikl: rc=$rc $volani | $o"

# session spuštěná s promptem za „--“ (bot): prompt ani „--“ se nepřenesou
novy prompt-za-pomlckami; jq '.claude_args = "claude --dangerously-skip-permissions --effort xhigh --plugin-dir /neni/Application Support/orca-agent-view -- /dev-pipeline:orchestrate docs/vize/v.md"' "$p/docs/.orchestrator-run" > "$sd/m" && mv "$sd/m" "$p/docs/.orchestrator-run"
limit rate_limit "$HLASKA"; hl
[ "$(cat "$sd/claude")" = "účet=$sd/ucet-b argumenty=--resume sess-hl --dangerously-skip-permissions --effort xhigh pokračuj" ] && ok || ko "orca-prompt-za-pomlckami: $(cat "$sd/claude" 2>&1) | $o"
# přepínače z claude_args: program, --resume s hodnotou, --continue a prompt nejdou dál; hodnota přepínače ano
novy argumenty; jq '.claude_args = "/opt/x/claude --resume stare-id -c --model fable --permission-mode=plan --dangerously-skip-permissions dokonči to"' "$p/docs/.orchestrator-run" > "$sd/m" && mv "$sd/m" "$p/docs/.orchestrator-run"
limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ "$(cat "$sd/claude")" = "účet=$sd/ucet-b argumenty=--resume sess-hl --model fable --permission-mode=plan --dangerously-skip-permissions pokračuj" ] && ok || ko "orca-argumenty: $(cat "$sd/claude" 2>&1) | $o"
# účet system (přihlášení mimo Orcu): příkaz CLAUDE_CONFIG_DIR ruší, směr se čte z ~/.claude.json
novy system; vyckava id-b; vyckava id-c; limit rate_limit "$HLASKA"; ln -s "$sd/ucet-a/projects" "$T/home/.claude/projects"
jq '.approvedAccountMoves = {"login:u-a:o-a>login:u-s:o-s":true}' "$T/home/.claude.json" > "$sd/j" && cp "$sd/j" "$T/home/.claude.json"; hl --terminal orca:term_s
jq '.approvedAccountMoves = {}' "$T/home/.claude.json" > "$sd/j" && cp "$sd/j" "$T/home/.claude.json"; rm "$T/home/.claude/projects"
[ "$volani" = "$(printf '%s\n' "$PRED" 'account select system' "send term_s příkaz: cd $p && env -u CLAUDE_CONFIG_DIR claude --resume sess-hl --dangerously-skip-permissions --autocompact 400k 'pokračuj'")" ] && [ "$(cat "$sd/claude")" = "účet=<bez CLAUDE_CONFIG_DIR> argumenty=--resume sess-hl --dangerously-skip-permissions --autocompact 400k pokračuj" ] && ok || ko "orca-system: $volani | $(cat "$sd/claude" 2>&1) | $o"
# session pod výchozím ~/.claude (marker i docs/.limit s prázdným config_dir): vyčerpaný je system, směr z něj má účet a
novy ze-systemu ""; limit rate_limit "$HLASKA" ""; hl --terminal orca:term_s
[ "$volani" = "$(printf '%s\n' "$PRED" "$(prikaz a)")" ] && [ -n "$(reset_uctu system)" ] && ok || ko "orca-ze-systemu: $volani $(cat "$sd/stav-ucty.json" 2>&1) | $o"

# jiná chyba API v docs/.limit není limit; ani když detail nese slova „limit reached“ z textu modelu (D6)
novy jina-chyba; limit server_error 'overloaded'; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF 'chyba API „server_error“ není limit účtu' && ok || ko "orca-jina-chyba: $volani | $o"
novy d6-text-modelu; limit server_error "overloaded | Řez 05: e2e test hlásí Sklik API daily limit reached, opraveno"; printf '%s\n' '✻ Pracuji na řezu 06… (esc to interrupt)' > "$sd/obrazovka"; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -z "$volani" ] && kill -0 "$pid" 2>/dev/null && [ -z "$(reset_uctu id-a)" ] && ok || ko "d6-text-modelu: $volani | $o"
novy d6-text-modelu-necinna; limit server_error "overloaded | Řez 05: e2e test hlásí Sklik API daily limit reached, opraveno"; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -z "$volani" ] && kill -0 "$pid" 2>/dev/null && [ -z "$(reset_uctu id-a)" ] && printf '%s' "$o" | grep -qF 'chyba API „server_error“ není limit účtu' && ok || ko "d6-text-modelu-necinna: $volani | $o"
novy d6-prechodna-429; limit unknown '429 Rate limit reached for requests'; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -z "$volani" ] && [ -z "$(reset_uctu id-a)" ] && ok || ko "d6-prechodna-429: $volani | $o"
# záznam limitu, ale session pracuje: nezasahuje a účet nezapíše; až session stojí (další průchod), zasáhne
novy d6-pracuje; limit rate_limit "$HLASKA"; printf '%s\n' '✻ Přemýšlím… (esc to interrupt)' > "$sd/obrazovka"; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -z "$volani" ] && kill -0 "$pid" 2>/dev/null && [ -z "$(reset_uctu id-a)" ] && ! grep -q '^limit=' "$p/docs/.hlidac" && ok || ko "d6-pracuje: $volani | $o"
az start obrazovka "  ⎿  $HLASKA" '> '; INTERVAL=1 PRUCHODU=3 hl --terminal orca:term_s
[ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && ok || ko "d6-pracuje-pak-stoji: $volani | $o"
# záznam limitu, po kterém se změnil handoff (session pokračovala): jen se zapíše jako vyřízený
novy d6-handoff; limit rate_limit "$HLASKA"; touch -t "$(date -v-8M +%Y%m%d%H%M)" "$p/docs/.limit"; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF 'docs/handoff.md se po záznamu limitu změnil, session pokračovala; nezasahuji' && grep -q '^limit=' "$p/docs/.hlidac" && ok || ko "d6-handoff: $volani | $o"
# záznam limitu cizí session (marker mezitím převzala jiná) se nevyřizuje
novy d6-cizi-session; limit rate_limit "$HLASKA"; jq '.session_id = "sess-jina"' "$p/docs/.limit" > "$sd/l" && mv "$sd/l" "$p/docs/.limit"; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF 'patří jiné session než markeru' && ok || ko "d6-cizi-session: $volani | $o"
# D12: Orca nevrátila vykreslenou obrazovku (source screen-unavailable): stav session nejde ověřit, žádný zásah; záznam
# se zkouší další průchody a po neúspěších jde jedna zpráva (E4). Záznam zůstává nevyřízený: až obrazovka přečíst jde,
# hlídač přepne
novy d12-zdroj; limit rate_limit "$HLASKA"; echo screen-unavailable > "$sd/zdroj"; DEV_PIPELINE_HLIDAC_POKUSU=2 PRUCHODU=4 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = 'slack post #beh' ] && kill -0 "$pid" 2>/dev/null && grep -qF 'hlídač limitu nezasáhl: nejde ověřit, že session stojí na limitu' "$sd/slack-1.txt" && grep -qF 'nevrátil vykreslenou obrazovku' "$sd/slack-1.txt" && [ -z "$(reset_uctu id-a)" ] && ok || ko "d12-zdroj: rc=$rc $volani | $(cat "$sd/slack-1.txt" 2>&1)"
grep -qx 'nevyrizen=sess-hl' "$p/docs/.hlidac" && ! grep -q '^limit=' "$p/docs/.hlidac" && [ "$(grep -c 'zkusím znovu v dalších průchodech' "$p/docs/.hlidac.log")" = 1 ] && ok || ko "d12-zdroj-nevyrizen: $(cat "$p/docs/.hlidac") | $o"
rm "$sd/zdroj"; : > "$sd/volani"; hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && ! grep -q '^nevyrizen=' "$p/docs/.hlidac" && ok || ko "d12-zdroj-pak-prepne: rc=$rc $volani | $o"

# D5: záložní čtení obrazovky jen oznamuje. Celá hláška vyčerpání od začátku řádku v posledních řádcích, která při startu
# hlídače na obrazovce nebyla, u session nečinné ve dvou čteních po sobě: jedna zpráva, žádný zásah, účet se neznačí
LIM_OBR="  ⎿  You've hit your weekly limit · resets Nov 18 at 12pm (Europe/Prague)"
novy d5-zaloha; az start obrazovka '⏺ Blok stavby řezu 01 běží.' "$LIM_OBR" '> '
INTERVAL=1 PRUCHODU=5 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = 'slack post #beh' ] && kill -0 "$pid" 2>/dev/null && [ ! -e "$sd/stav-ucty.json" ] && ok || ko "d5-zaloha: rc=$rc $volani | $o"
grep -qF 'na obrazovce session je hláška limitu, záznam hooku (docs/.limit) nepřišel; hlídač podle obrazovky nezasahuje' "$sd/slack-1.txt" && grep -qF "hláška: You've hit your weekly limit · resets Nov 18 at 12pm (Europe/Prague)" "$sd/slack-1.txt" && grep -q '^text=You' "$p/docs/.hlidac" && ok || ko "d5-zaloha-zprava: $(cat "$sd/slack-1.txt" 2>&1)"
# hláška na obrazovce už při startu hlídače, záznam hooku žádný (E1): jedna zpráva s poznámkou, žádný zásah
novy d5-pri-startu; obrazovka '⏺ Blok stavby řezu 01 běží.' "$LIM_OBR" '> '; INTERVAL=1 PRUCHODU=4 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = 'slack post #beh' ] && kill -0 "$pid" 2>/dev/null && grep -qF 'záznam hooku (docs/.limit) nepřišel; hlídač podle obrazovky nezasahuje' "$sd/slack-1.txt" && grep -qF 'Hláška byla na obrazovce už při startu hlídače.' "$sd/slack-1.txt" && ok || ko "d5-pri-startu: $volani | $o"
# slova o limitu ve výstupu nástroje nebo v textu modelu (ne celá hláška od začátku řádku) nejsou hláška limitu
novy d5-vystup-nastroje; az start obrazovka '⏺ Bash(pnpm test)' '  ⎿  FAIL e2e: Sklik API rate limit reached, limit resets at midnight' "⏺ Shrnutí: dřív jsme viděli You've hit your limit · resets 3pm, teď už ne." '> '
INTERVAL=1 PRUCHODU=4 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && ok || ko "d5-vystup-nastroje: $volani | $o"
# session s hláškou pracuje, nebo hláška odjela z posledních řádků: nic
novy d5-pracuje; az start obrazovka "$LIM_OBR" '✻ Přemýšlím… (esc to interrupt)'; INTERVAL=1 PRUCHODU=4 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && ok || ko "d5-pracuje: $volani | $o"
# session s hláškou je nečinná jen v jednom čtení, v dalším pracuje (střídavě): dvě čtení po sobě se nesejdou, nic
novy d5-stridave; mkdir "$sd/obrazovky"; printf '%s\n' '⏺ Blok běží.' '> ' > "$sd/obrazovky/1"
for n in 2 4; do printf '%s\n' "$LIM_OBR" '> ' > "$sd/obrazovky/$n"; done
for n in 3 5 posledni; do printf '%s\n' "$LIM_OBR" '✻ Přemýšlím… (esc to interrupt)' > "$sd/obrazovky/$n"; done
PRUCHODU=5 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && [ "$(cat "$sd/obrazovky/n")" = 6 ] && ok || ko "d5-stridave: $volani čtení $(cat "$sd/obrazovky/n") | $o"
novy d5-odjela; odjela() { { printf '%s\n' "$LIM_OBR"; seq 1 20 | sed 's/^/řádek výstupu /'; } > "$sd/obrazovka"; }; az start odjela; INTERVAL=1 PRUCHODU=4 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && ok || ko "d5-odjela: $volani | $o"
# čas resetu z hlášky: den v týdnu, datum se zónou, bez času 5 h
# (hláška s datem nese den za 3 dny v pražském čase, ať leží v okně osmi dnů; den v týdnu nejbližší takový den)
za3=$(TZ=Europe/Prague date -v+3d '+%b %-d'); den=$(TZ=Europe/Prague date -v+3d '+%a')
novy cas-resetu; vyckava id-b; vyckava id-c; vyckava system; limit rate_limit "You've hit your weekly limit · resets $za3 at 12pm (Europe/Prague)"; hl --terminal orca:term_s
r=$(reset_uctu id-a); [ -n "$r" ] && [ "$(TZ=Europe/Prague date -r "$r" '+%b %-d %H:%M')" = "$za3 12:00" ] && ok || ko "orca-cas-resetu-datum: $r ($za3) | $o"
novy cas-resetu-den; vyckava id-b; vyckava id-c; vyckava system; limit rate_limit "You've hit your Opus limit · resets $den 9:30am (Europe/Prague)"; hl --terminal orca:term_s
r=$(reset_uctu id-a); [ -n "$r" ] && [ "$(TZ=Europe/Prague date -r "$r" '+%b %-d %H:%M')" = "$za3 09:30" ] && ok || ko "orca-cas-resetu-den: $r ($den)"
novy cas-resetu-bez; vyckava id-b; vyckava id-c; vyckava system; limit rate_limit 'Claude usage limit reached.'; hl --terminal orca:term_s
r=$(reset_uctu id-a); n=$(date +%s); [ $(( r - n )) -ge 17990 ] && [ $(( r - n )) -le 18000 ] && ok || ko "orca-cas-resetu-5h: $(( r - n ))"

# D8: session pod účtem mimo --ucty (b ani c nemají schválený směr z a): po resetu účtu a dostane Enter a „pokračuj“
# a první zpráva její účet jmenuje mezi vyčerpanými
novy d8-mimo-poradi; for u in b c; do jq '.approvedAccountMoves = {}' "$sd/ucet-$u/.claude.json" > "$sd/j" && mv "$sd/j" "$sd/ucet-$u/.claude.json"; done
limit rate_limit 'Claude usage limit reached.'; RESET_S=4 INTERVAL=1 PRUCHODU=7 hl --terminal orca:term_s --slack '#beh' --ucty b@x.test,c@x.test
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' 'slack post #beh' 'send term_s Enter' 'send term_s text: pokračuj' 'slack post #beh')" ] && grep -qF 'vyčerpané účty: a@x.test (reset ' "$sd/slack-1.txt" && grep -qF 'účet: a@x.test' "$sd/slack-2.txt" && ok || ko "d8-mimo-poradi: rc=$rc $volani | $(cat "$sd/slack-1.txt" 2>&1) | $o"
# session pod účtem, který Orca nezná (složka config mimo účty): totéž, účet jmenuje složkou
novy d8-neznamy-ucet "$T/jiny-config"; limit rate_limit 'Claude usage limit reached.' "$T/jiny-config"
RESET_S=4 INTERVAL=1 PRUCHODU=7 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' 'slack post #beh' 'send term_s Enter' 'send term_s text: pokračuj' 'slack post #beh')" ] && grep -qF "vyčerpané účty: účet session ($T/jiny-config) (reset " "$sd/slack-1.txt" && ok || ko "d8-neznamy-ucet: rc=$rc $volani | $(cat "$sd/slack-1.txt" 2>&1) | $o"
# bez seznamu účtů (orca account list nic nevrací) po resetu jen Enter a „pokračuj“
novy bez-uctu; echo '{"ok":false}' > "$sd/ucty.json"; limit rate_limit 'Claude usage limit reached.'; RESET_S=4 INTERVAL=1 PRUCHODU=7 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' 'slack post #beh' 'send term_s Enter' 'send term_s text: pokračuj' 'slack post #beh')" ] && grep -qF "vyčerpané účty: účet session ($sd/ucet-a) (reset " "$sd/slack-1.txt" && ok || ko "orca-bez-uctu: rc=$rc $volani | $o"

# D2 a D3: terminál session se určuje procesem claude z markeru pod kořenovým procesem terminálu, ne složkou projektu.
# Bez --terminal mezi dvěma terminály téže složky najde ten s procesem session
novy dohledani; terminal term_hlidac; limit rate_limit "$HLASKA"; hl
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && ok || ko "orca-dohledani: rc=$rc $volani | $o"
# D2: session běží mimo Orcu a jediný terminál složky je cizí (terminál hlídače, dev server): konec s hláškou
# a oznámením, do terminálu nejde nic
novy d2-mimo-orcu; zabij "$pid"; mimo_orcu; marker_pid "$pid"; limit rate_limit "$HLASKA"; hl --slack '#beh'
[ $rc -eq 2 ] && [ "$volani" = 'slack post #beh' ] && kill -0 "$pid" 2>/dev/null && printf '%s' "$o" | grep -qF "terminál session nejde určit: proces claude z markeru (pid $pid) neběží pod žádným terminálem Orcy" && grep -qF 'hlídač limitu se nespustil: terminál session nejde určit' "$sd/slack-1.txt" && ok || ko "d2-mimo-orcu: rc=$rc $volani | $o"
: > "$sd/volani"; hl --terminal orca:term_s
[ $rc -eq 2 ] && [ -z "$volani" ] && ok || ko "d2-mimo-orcu-s-terminalem: rc=$rc $volani | $o"
# zadaný --terminal, pod kterým proces session neběží: konec s hláškou
novy d2-jiny-terminal; terminal term_hlidac; limit rate_limit "$HLASKA"; hl --terminal orca:term_hlidac
[ $rc -eq 2 ] && [ -z "$volani" ] && kill -0 "$pid" 2>/dev/null && printf '%s' "$o" | grep -qF 'proces claude z markeru běží pod terminálem term_s, ne pod zadaným term_hlidac' && ok || ko "d2-jiny-terminal: rc=$rc $volani | $o"
# hlídač puštěný v terminálu session (společný kořenový proces) se nespustí
novy d2-vlastni-terminal; zabij "$pid"; mimo_orcu; marker_pid "$pid"
jq --argjson k $$ '.result.worktrees[0].sessions = [{sessionId:"pty-term_s", pid:$k}]' "$sd/pamet.json" > "$sd/j" && mv "$sd/j" "$sd/pamet.json"; hl
[ $rc -eq 2 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF 'hlídač běží v terminálu session (term_s); pusť ho v jiném terminálu' && ok || ko "d2-vlastni-terminal: rc=$rc $volani | $o"
# orca diagnostics memory selže, marker bez claude_pid, proces z markeru neběží, PID patří jinému programu (D9): konec
novy d2-bez-pameti; : > "$sd/pamet-selze"; hl --terminal orca:term_s
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'orca terminal list nebo orca diagnostics memory nevrátil terminály' && ok || ko "d2-bez-pameti: rc=$rc $o"
novy bez-pid; jq '.claude_pid = null' "$p/docs/.orchestrator-run" > "$sd/m" && mv "$sd/m" "$p/docs/.orchestrator-run"; limit rate_limit "$HLASKA"; hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 2 ] && [ "$volani" = 'slack post #beh' ] && printf '%s' "$o" | grep -qF 'marker nenese živý proces claude (claude_pid chybí)' && ok || ko "orca-bez-pid: rc=$rc $volani | $o"
novy mrtva-pri-startu; zabij "$pid"; limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ $rc -eq 2 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF "marker nenese živý proces claude (claude_pid $pid)" && ok || ko "orca-mrtva-pri-startu: rc=$rc $volani | $o"
novy d9-jiny-proces; zabij "$pid"; proces term_s vim; marker_pid "$pid"; limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ $rc -eq 2 ] && [ -z "$volani" ] && kill -0 "$pid" 2>/dev/null && printf '%s' "$o" | grep -qF 'marker nenese živý proces claude' && ok || ko "d9-jiny-proces: rc=$rc $volani | $o"
# D3: běh se za běhu hlídače navázal v jiném terminálu (marker nese nový proces): zásah jde do nového terminálu,
# do starého nic
novy d3-jiny-terminal; terminal term_2; stary=$pid
presun() { zabij "$stary"; proces term_2; marker_pid "$pid"; limit rate_limit "$HLASKA"; }; az start presun
INTERVAL=1 PRUCHODU=3 hl --terminal orca:term_s
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' 'send term_2 přerušení' 'send term_2 /exit' 'account select id-b' "$(prikaz b term_2)")" ] && printf '%s' "$o" | grep -qF 'session běží v terminálu term_2, ne v term_s: hlídám term_2' && ok || ko "d3-jiny-terminal: rc=$rc $volani | $o"
# D3: nový proces session běží mimo Orcu (navázání ve Warpu): při limitu žádný zásah do starého terminálu, zpráva
novy d3-mimo-orcu; stary=$pid; ven() { zabij "$stary"; mimo_orcu; marker_pid "$pid"; limit rate_limit "$HLASKA"; }; az start ven
DEV_PIPELINE_HLIDAC_POKUSU=2 INTERVAL=1 PRUCHODU=4 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = 'slack post #beh' ] && grep -qF 'hlídač limitu nezasáhl: terminál session nejde ověřit' "$sd/slack-1.txt" && grep -qF 'neběží pod žádným terminálem Orcy' "$sd/slack-1.txt" && ok || ko "d3-mimo-orcu: rc=$rc $volani | $(cat "$sd/slack-1.txt" 2>&1) | $o"

# --- druhé kolo review hlídače (E1 až E10)
odpoved() { # čas [soubor přepisu] → skutečná odpověď modelu v přepisu session
  jq -cn --arg t "$1" '{type:"assistant", timestamp:$t, message:{model:"claude-opus-5-5", content:[{type:"text", text:"Pokračuji."}]}}' >> "${2:-$sd/ucet-a/projects/-p/sess-hl.jsonl}"
}
zestarni() { touch -t "$(date -v-25M +%Y%m%d%H%M)" "$p/docs/handoff.md"; touch -t "$(date "-v-${1}M" +%Y%m%d%H%M)" "$p/docs/.limit"; }   # záznam limitu starý N minut, handoff starší
za_minutu() { date -u -v+1M +%Y-%m-%dT%H:%M:%S.000Z; }   # čas odpovědi novější než záznam limitu, počítaný až při použití
cerstvy_jeste() { touch -t "$(date "-v-$(( 1800 - $1 ))S" +%Y%m%d%H%M.%S)" "$p/docs/.deploy-unlocked"; }   # marker nasazení, kterému do 30 minut zbývá N sekund
PRACUJE='✻ Waiting… (esc to interrupt)'
vse_vycerpane() { vyckava id-b 7200; vyckava id-c 9000; vyckava system 9000; }
NAKOP=$(printf '%s\n' 'slack post #beh' 'send term_s Enter' 'send term_s text: pokračuj' 'slack post #beh')
DVE_ZPRAVY=$(printf '%s\n' 'slack post #beh' 'slack post #beh')

# E1: záznam limitu z doby před startem hlídače se posuzuje jako čerstvý. Session na něm stojí 20 minut: hlídač přepne
novy e1-stary-stoji; limit rate_limit "$HLASKA"; zestarni 20; obrazovka '⏺ Pokračuji řezem 04.' "  ⎿  $HLASKA" '> '; hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && ok || ko "e1-stary-stoji: rc=$rc $volani | $o"
# session po starém záznamu pokračovala (handoff je novější): záznam se zahodí bez zásahu
novy e1-stary-pokracovala; limit rate_limit "$HLASKA"; touch -t "$(date -v-20M +%Y%m%d%H%M)" "$p/docs/.limit"; hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF 'session pokračovala; nezasahuji' && grep -q '^limit=' "$p/docs/.hlidac" && ok || ko "e1-stary-pokracovala: rc=$rc $volani | $o"
# stav session u starého záznamu nejde ověřit: zpráva, záznam zůstává nevyřízený
novy e1-stary-nevim; limit rate_limit "$HLASKA"; zestarni 20; echo screen-unavailable > "$sd/zdroj"; DEV_PIPELINE_HLIDAC_POKUSU=1 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = 'slack post #beh' ] && grep -qF 'hlídač limitu nezasáhl: nejde ověřit, že session stojí na limitu' "$sd/slack-1.txt" && ! grep -q '^limit=' "$p/docs/.hlidac" && grep -qx 'nevyrizen=sess-hl' "$p/docs/.hlidac" && ok || ko "e1-stary-nevim: rc=$rc $volani | $o"

# E2: obrazovka ukazuje běžící tah déle než 10 minut od záznamu a session nepostoupila (čekací obrazovka limitu): žádný
# zásah, jedna zpráva, záznam zůstává nevyřízený a ověřuje se dál v delším intervalu; když obrazovka přestane ukazovat
# práci, hlídač přepne běžnou cestou
novy e2-pracuje-dlouho; limit rate_limit "$HLASKA"; zestarni 11; obrazovka "  ⎿  $HLASKA" "$PRACUJE"; az "$sd/slack-1.txt" obrazovka "  ⎿  $HLASKA" '> '
DEV_PIPELINE_HLIDAC_DLOUHY=2 INTERVAL=1 PRUCHODU=5 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' 'slack post #beh' "$PRED" 'account select id-b' "$(prikaz b)")" ] && ok || ko "e2-pracuje-dlouho: rc=$rc $volani | $o"
grep -qF 'dev-pipeline: session od záznamu limitu nepostoupila a obrazovka ukazuje běžící tah; hlídač nezasahuje a ověřuje dál' "$sd/slack-1.txt" && grep -qF "$HLASKA" "$sd/slack-1.txt" && ok || ko "e2-pracuje-dlouho-zprava: $(cat "$sd/slack-1.txt" 2>&1)"
# do 10 minut od záznamu jen zkouší další průchody, bez zprávy
novy e2-pracuje-kratce; limit rate_limit "$HLASKA"; zestarni 8; obrazovka "$PRACUJE"; PRUCHODU=3 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && kill -0 "$pid" 2>/dev/null && ! grep -qE '^(limit|nevyrizen)=' "$p/docs/.hlidac" && ok || ko "e2-pracuje-kratce: rc=$rc $volani | $o"
# po zprávě obrazovka pracuje dál: nový hlídač zprávu podle razítka neopakuje; když model odpoví, pošle druhou, že běh
# pokračuje, a záznam zapíše jako vyřízený
novy e2-pak-pokracuje; limit rate_limit "$HLASKA"; zestarni 11; obrazovka "$PRACUJE"; hl --terminal orca:term_s --slack '#beh'
[ "$volani" = 'slack post #beh' ] && grep -qx 'nevyrizen=sess-hl' "$p/docs/.hlidac" && ! grep -q '^limit=' "$p/docs/.hlidac" && ok || ko "e2-nevyrizen-razitko: $volani $(cat "$p/docs/.hlidac")"
: > "$sd/volani"; hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && ok || ko "e2-zprava-jednou: $volani | $o"
odpoved "$(za_minutu)"; hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = 'slack post #beh' ] && grep -qF 'běh mezitím pokračuje bez zásahu hlídače' "$sd/slack-2.txt" && grep -qF 'model po záznamu limitu odpověděl' "$sd/slack-2.txt" && grep -q '^limit=20' "$p/docs/.hlidac" && ! grep -q '^nevyrizen=' "$p/docs/.hlidac" && ok || ko "e2-pak-pokracuje: rc=$rc $volani | $(cat "$sd/slack-2.txt" 2>&1)"

# E3: po resetu rozhoduje stav session, ne existence záznamu, a druhá zpráva jde vždy. Záznam, na který se čekalo,
# mezitím přepsala jiná chyba API (cron stojící session dostal 529): session stojí dál, hlídač ji pustí a dá vědět
jina_chyba() { jq -c '.at = "2026-12-17T23:59:59Z" | .error = "server_error" | .detail = "API Error: 529 Overloaded"' "$p/docs/.limit" > "$sd/l" && mv "$sd/l" "$p/docs/.limit"; }
novy e3-prepsan; vse_vycerpane; limit rate_limit 'Claude usage limit reached.'; az "$sd/slack-1.txt" jina_chyba
RESET_S=4 INTERVAL=1 PRUCHODU=7 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$NAKOP" ] && grep -qF 'běh pokračuje po resetu limitu účtu' "$sd/slack-2.txt" && grep -qF 'mezitím přepsal jiný záznam (server_error)' "$sd/slack-2.txt" && ! grep -q '^ceka_do=' "$p/docs/.hlidac" && ok || ko "e3-prepsan: rc=$rc $volani | $(cat "$sd/slack-2.txt" 2>&1) | $o"
# záznam mezitím zmizel a session stojí: totéž
novy e3-zmizel; vse_vycerpane; limit rate_limit 'Claude usage limit reached.'; az "$sd/slack-1.txt" rm "$p/docs/.limit"
RESET_S=4 INTERVAL=1 PRUCHODU=7 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$NAKOP" ] && grep -qF 'na který se čekalo, mezitím zmizel' "$sd/slack-2.txt" && ok || ko "e3-zmizel: rc=$rc $volani | $(cat "$sd/slack-2.txt" 2>&1) | $o"
# záznam zmizel a session mezitím pokračovala (model odpověděl): žádný zásah, druhá zpráva, že běh pokračuje
novy e3-zmizel-pokracuje; vse_vycerpane; limit rate_limit 'Claude usage limit reached.'; dal() { rm "$p/docs/.limit"; odpoved "$(za_minutu)"; }; az "$sd/slack-1.txt" dal
RESET_S=4 INTERVAL=1 PRUCHODU=7 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$DVE_ZPRAVY" ] && grep -qF 'běh mezitím pokračuje bez zásahu hlídače' "$sd/slack-2.txt" && ! grep -q '^ceka_do=' "$p/docs/.hlidac" && ok || ko "e3-zmizel-pokracuje: rc=$rc $volani | $(cat "$sd/slack-2.txt" 2>&1) | $o"
# běh mezitím převzala jiná session: žádný zásah, druhá zpráva
novy e3-prevzala; vse_vycerpane; limit rate_limit 'Claude usage limit reached.'
prevzala() { jq '.session_id = "sess-nova"' "$p/docs/.orchestrator-run" > "$sd/m2" && mv "$sd/m2" "$p/docs/.orchestrator-run"; }; az "$sd/slack-1.txt" prevzala
RESET_S=4 INTERVAL=1 PRUCHODU=7 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$DVE_ZPRAVY" ] && grep -qF 'po resetu limitu hlídač nezasahuje: běh mezitím převzala jiná session' "$sd/slack-2.txt" && grep -qF 'sess-nova' "$sd/slack-2.txt" && ! grep -q '^ceka_do=' "$p/docs/.hlidac" && ok || ko "e3-prevzala: rc=$rc $volani | $(cat "$sd/slack-2.txt" 2>&1) | $o"
# po resetu stav nejde ověřit (obrazovka není k přečtení): zkouší další průchody, po neúspěších zpráva a čekání trvá;
# nový hlídač čekání převezme, a když stav ověřit jde, session pustí
novy e3-nevim; vse_vycerpane; limit rate_limit 'Claude usage limit reached.'; necitelna() { echo screen-unavailable > "$sd/zdroj"; }; az "$sd/slack-1.txt" necitelna
DEV_PIPELINE_HLIDAC_POKUSU=2 RESET_S=4 INTERVAL=1 PRUCHODU=7 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$DVE_ZPRAVY" ] && grep -qF 'hlídač limitu nezasáhl: nejde ověřit, že session stojí na limitu' "$sd/slack-2.txt" && grep -qF 'po resetu limitu' "$sd/slack-2.txt" && grep -q '^ceka_do=' "$p/docs/.hlidac" && ok || ko "e3-nevim: rc=$rc $volani | $(cat "$sd/slack-2.txt" 2>&1) | $o"
rm "$sd/zdroj"; : > "$sd/volani"; hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' 'send term_s Enter' 'send term_s text: pokračuj' 'slack post #beh')" ] && grep -qF 'běh pokračuje po resetu limitu účtu' "$sd/slack-3.txt" && ok || ko "e3-nevim-pak-pusti: rc=$rc $volani | $o"
# po resetu Orca nevrací terminály: totéž se zprávou o terminálu
novy e3-terminal; vse_vycerpane; limit rate_limit 'Claude usage limit reached.'; bez_pameti() { : > "$sd/pamet-selze"; }; az "$sd/slack-1.txt" bez_pameti
DEV_PIPELINE_HLIDAC_POKUSU=2 RESET_S=4 INTERVAL=1 PRUCHODU=7 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$DVE_ZPRAVY" ] && grep -qF 'hlídač limitu nezasáhl: terminál session nejde ověřit' "$sd/slack-2.txt" && grep -q '^ceka_do=' "$p/docs/.hlidac" && ok || ko "e3-terminal: rc=$rc $volani | $(cat "$sd/slack-2.txt" 2>&1) | $o"
# nový hlídač převezme čekání z razítka i tehdy, když záznam mezitím přepsala jiná chyba API
novy e3-razitko; vse_vycerpane; limit rate_limit "$HLASKA"; hl --terminal orca:term_s --slack '#beh'
jina_chyba; vyckava id-a -5; sed -i '' "s/^ceka_do=.*/ceka_do=$(( $(date +%s) - 5 ))/" "$p/docs/.hlidac"; : > "$sd/volani"; hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' 'send term_s Enter' 'send term_s text: pokračuj' 'slack post #beh')" ] && ! printf '%s' "$o" | grep -qF 'nepřebírám' && ok || ko "e3-razitko: rc=$rc $volani | $o"

# E4: přechodné selhání Orcy v okamžiku limitu záznam nevyřizuje: hlídač zkusí další průchody a po zotavení přepne,
# bez zprávy. Obrazovka není k přečtení:
novy e4-obrazovka; limit rate_limit "$HLASKA"; echo screen-unavailable > "$sd/zdroj"; az 'log:zkusím znovu' rm "$sd/zdroj"
INTERVAL=1 PRUCHODU=4 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && printf '%s' "$o" | grep -qF 'nevrátil vykreslenou obrazovku); zkusím znovu v dalších průchodech' && ok || ko "e4-obrazovka: rc=$rc $volani | $o"
# Orca nevrací terminály:
novy e4-terminaly; nejde() { : > "$sd/pamet-selze"; limit rate_limit "$HLASKA"; }; az start nejde; az 'log:zkusím znovu' rm "$sd/pamet-selze"
INTERVAL=1 PRUCHODU=5 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && printf '%s' "$o" | grep -qF 'nevrátil terminály (běží Orca?); zkusím znovu v dalších průchodech' && ok || ko "e4-terminaly: rc=$rc $volani | $o"

# E5: seznam terminálů si říká o 1000 řádků (stub bez --limit vrací zkrácený prázdný seznam, na tom stojí všechny
# scénáře); zkrácený seznam bez terminálu session jmenuje hláška; nezapisovatelný terminál session se nebere
novy e5-zkraceny; jq '.result.terminals = [{handle:"term_x", ptyId:"pty-x", writable:true}] | .result.truncated = true | .result.totalCount = 1500' "$sd/terminaly.json" > "$sd/j" && mv "$sd/j" "$sd/terminaly.json"; hl
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'seznam terminálů Orcy je zkrácený (hlídač čte 1000 z 1500)' && ok || ko "e5-zkraceny: rc=$rc $o"
novy e5-nezapisovatelny; jq '.result.terminals[0].writable = false' "$sd/terminaly.json" > "$sd/j" && mv "$sd/j" "$sd/terminaly.json"; limit rate_limit "$HLASKA"; hl
[ $rc -eq 2 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF 'terminál term_s session není zapisovatelný (orca terminal list: writable false)' && ok || ko "e5-nezapisovatelny: rc=$rc $volani | $o"

# E8, F1, F3: restart se odkládá, dokud může běžet nasazovací příkaz: dokud je docs/.deploy-unlocked mladší než
# NASAZENI_S (agent nasazení ho zakládá příkazem touch těsně před nasazením). Čerstvý marker restart drží, účet se značí
# jednou a do logu jde jeden řádek; po zmizení markeru hlídač přepne
novy e8-odklad; limit rate_limit "$HLASKA"; : > "$p/docs/.deploy-unlocked"; az 'log:odkládám' rm "$p/docs/.deploy-unlocked"
INTERVAL=1 PRUCHODU=4 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && [ "$(grep -c 'limit účtu a@x.test' "$p/docs/.hlidac.log")" = 1 ] && ok || ko "e8-odklad: rc=$rc $volani | $o"
printf '%s' "$o" | grep -qE 'běží nasazení \(docs/\.deploy-unlocked před [0-9]+ s\): restart session odkládám, dokud marker nezmizí nebo nezestárne na 30 min' && ! printf '%s' "$o" | grep -qF 'restart proběhl s docs/.deploy-unlocked' && ok || ko "e8-odklad-log: $o"
# čerstvý marker, který nemizí: po celou dobu žádné přerušení, restart ani zpráva, záznam zůstává nevyřízený
novy f1-cerstvy-drzi; limit rate_limit "$HLASKA"; : > "$p/docs/.deploy-unlocked"; INTERVAL=1 PRUCHODU=3 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && kill -0 "$pid" 2>/dev/null && ! grep -qE '^(limit|ceka_do)=' "$p/docs/.hlidac" && [ "$(grep -c 'odkládám' "$p/docs/.hlidac.log")" = 1 ] && [ "$(grep -c 'přeskakuji' "$p/docs/.hlidac.log")" = 1 ] && ok || ko "f1-cerstvy-drzi: rc=$rc $volani | $o"
# F3: marker starší než NASAZENI_S restart nedrží (nasazovací příkaz doběhl, marker jen leží do uzavření řezu nebo po
# spadlém bloku): hlídač přepne hned a do logu napíše, že běh byl ve fázi nasazení nebo E2E
novy f1-stary-marker; limit rate_limit "$HLASKA"; touch -t "$(date -v-40M +%Y%m%d%H%M)" "$p/docs/.deploy-unlocked"; hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && printf '%s' "$o" | grep -qF 'restart proběhl s docs/.deploy-unlocked starším než 30 min: běh byl ve fázi nasazení nebo E2E, stav nasazení ověří obnova běhu' && ! printf '%s' "$o" | grep -qF 'odkládám' && ok || ko "f1-stary-marker: rc=$rc $volani | $o"
# F1: nový záznam limitu během odkladu (cron stojící session) odklad neprodlouží: řídí ho stáří markeru. Markeru
# zbývá do 30 minut 8 s, nový záznam přijde hned po prvním odkladu: restart přijde, jakmile marker zestárne, a v logu
# je jeden řádek o odkladu
novy f1-novy-zaznam; limit rate_limit "$HLASKA"; cerstvy_jeste 8; az 'log:odkládám' limit rate_limit "$HLASKA"
INTERVAL=1 PRUCHODU=11 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && [ "$(grep -c 'odkládám' "$p/docs/.hlidac.log")" = 1 ] && printf '%s' "$o" | grep -qF 'restart proběhl s docs/.deploy-unlocked starším než 30 min' && ok || ko "f1-novy-zaznam: rc=$rc $volani | $o"
# nové nasazení (touch markeru po opravě po E2E) odklad obnoví: marker, kterému zbývalo 6 s, po touch restart drží dál
novy f1-touch-obnovi; limit rate_limit "$HLASKA"; cerstvy_jeste 6; az 'log:odkládám' touch "$p/docs/.deploy-unlocked"
INTERVAL=1 PRUCHODU=9 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && kill -0 "$pid" 2>/dev/null && [ "$(grep -c 'odkládám' "$p/docs/.hlidac.log")" = 2 ] && ok || ko "f1-touch-obnovi: rc=$rc $volani | $o"
# G4: důvody přeskočených účtů mlčí jen v dalších průchodech trvajícího odkladu. Jakmile marker zestárne, rozhodující
# výběr účtu je v logu celý: řádek „přeskakuji“ je v logu dvakrát (první průchod odkladu a průchod s restartem)
novy g4-po-zestarnuti; limit rate_limit "$HLASKA"; cerstvy_jeste 5
INTERVAL=1 PRUCHODU=9 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && [ "$(grep -c 'odkládám' "$p/docs/.hlidac.log")" = 1 ] && [ "$(grep -c 'účet a@x.test: ve vyčkávání' "$p/docs/.hlidac.log")" = 2 ] && ok || ko "g4-po-zestarnuti: rc=$rc $volani | $o"
# odklad platí i po resetu: po resetu účtu b by hlídač restartoval pod b, čerstvý marker restart drží (čekání trvá),
# po jeho zmizení přepne a pošle druhou zprávu
novy f1-po-resetu; vyckava id-b 4; vyckava id-c 9000; vyckava system 9000; limit rate_limit "$HLASKA"
nasad() { : > "$p/docs/.deploy-unlocked"; }; az "$sd/slack-1.txt" nasad; az 'log:odkládám' rm "$p/docs/.deploy-unlocked"
INTERVAL=1 PRUCHODU=9 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' 'slack post #beh' "$PRED" 'account select id-b' "$(prikaz b)" 'slack post #beh')" ] && grep -qF 'běh pokračuje po resetu limitu účtu' "$sd/slack-2.txt" && grep -qF 'účet: b@x.test' "$sd/slack-2.txt" && [ "$(grep -c 'odkládám' "$p/docs/.hlidac.log")" = 1 ] && ok || ko "f1-po-resetu: rc=$rc $volani | $o"
# --zkouska s čerstvým markerem nečeká: řekne, že by restart odložila, a skončí kódem 1
novy zkouska-nasazeni; : > "$p/docs/.deploy-unlocked"; hl --terminal orca:term_s --zkouska --slack '#zkouska'
[ $rc -eq 1 ] && [ -z "$volani" ] && [ "$(printf '%s\n' "$o" | tail -1 | cut -c12-)" = 'zkouška: restart by se odložil kvůli čerstvému docs/.deploy-unlocked (běží nasazení); nic se neposlalo' ] && [ ! -e "$p/docs/.limit" ] && ok || ko "zkouska-nasazeni: rc=$rc $volani | $o"

# F2: stojící session dostává s každým tahem cronu nový záznam limitu. Zpráva o nevyřízeném záznamu jde jednou za
# session, ne za každý záznam: běžící tah bez postupu
dalsi() { sleep 2.5; limit rate_limit "$HLASKA"; sleep 3; limit rate_limit "$HLASKA"; }
novy f2-vic-zaznamu; limit rate_limit "$HLASKA"; obrazovka "  ⎿  $HLASKA" "$PRACUJE"; az start dalsi
DEV_PIPELINE_HLIDAC_PRACE_S=1 INTERVAL=1 PRUCHODU=9 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = 'slack post #beh' ] && grep -qF 'session od záznamu limitu nepostoupila' "$sd/slack-1.txt" && grep -qx 'nevyrizen=sess-hl' "$p/docs/.hlidac" && ok || ko "f2-vic-zaznamu: rc=$rc $volani | $o"
# stav, který nejde ověřit
novy f2-nevim; limit rate_limit "$HLASKA"; echo screen-unavailable > "$sd/zdroj"; az start dalsi
DEV_PIPELINE_HLIDAC_POKUSU=2 INTERVAL=1 PRUCHODU=9 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = 'slack post #beh' ] && grep -qF 'hlídač limitu nezasáhl: nejde ověřit, že session stojí na limitu' "$sd/slack-1.txt" && ok || ko "f2-nevim: rc=$rc $volani | $o"

# G1: nevyřízený oznámený záznam přepíše jiná chyba API (session mezitím pokračovala): stav nevyřízeného záznamu končí
# s ním a další, samostatné stání téže session dostane vlastní zprávu
novy g1-druhe-stani; limit rate_limit "$HLASKA"; zestarni 15; obrazovka "$PRACUJE"
druhe() { limit rate_limit "You've hit your limit · resets 9pm"; zestarni 11; }; az "$sd/slack-1.txt" jina_chyba; az 'log:není limit účtu' druhe
DEV_PIPELINE_HLIDAC_DLOUHY=1 INTERVAL=1 PRUCHODU=8 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$DVE_ZPRAVY" ] && grep -qF 'session od záznamu limitu nepostoupila' "$sd/slack-2.txt" && grep -qF 'resets 9pm' "$sd/slack-2.txt" && grep -qx 'nevyrizen=sess-hl' "$p/docs/.hlidac" && ok || ko "g1-druhe-stani: rc=$rc $volani | $o"

# F5: hláška vyřízeného záznamu se neoznamuje, jen dokud session běží pod účtem, pod kterým přišla, nebo když za ní
# na obrazovce stojí prompt hlídače. Po přepnutí na b stojí hláška se stejným textem až za promptem „pokračuj“ a hook
# záznam nezapsal: je nová a oznámí se
novy f5-stejna-hlaska; limit rate_limit "$HLASKA"; hl --terminal orca:term_s --slack '#beh'
: > "$sd/volani"; obrazovka "  ⎿  $HLASKA" '> pokračuj' '⏺ Pokračuji řezem 05.' "  ⎿  $HLASKA" '> '; PRUCHODU=3 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = 'slack post #beh' ] && grep -qF 'na obrazovce session je hláška limitu, záznam hooku (docs/.limit) nepřišel' "$sd/slack-1.txt" && ok || ko "f5-stejna-hlaska: rc=$rc $volani | $o"
# stará hláška vyřízeného záznamu, za kterou stojí prompt hlídače, se po přepnutí neoznamuje
novy f5-stara-pred-promptem; limit rate_limit "$HLASKA"; hl --terminal orca:term_s --slack '#beh'
: > "$sd/volani"; obrazovka "  ⎿  $HLASKA" '> pokračuj' '⏺ Pokračuji podle handoffu.' '> '; PRUCHODU=3 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && [ ! -e "$sd/slack-1.txt" ] && ok || ko "f5-stara-pred-promptem: rc=$rc $volani | $o"
# session po záznamu pokračovala sama pod týmž účtem a hláška záznamu zůstala na obrazovce: neoznamuje se
novy f5-tyz-ucet; limit rate_limit "$HLASKA"; touch -t "$(date -v-8M +%Y%m%d%H%M)" "$p/docs/.limit"; obrazovka "  ⎿  $HLASKA" '⏺ Pokračuji.' '> '
PRUCHODU=3 hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF 'session pokračovala; nezasahuji' && ok || ko "f5-tyz-ucet: rc=$rc $volani | $o"

# E9: účty, pod kterými po restartu přibyl nový záznam limitu, se značí jako vyčerpané a zkouší se další, dokud nějaký
# zbývá (tady třetí pokus pod přihlášením mimo Orcu); zpráva „žádný účet“ nejde
doma() { ln -s "$sd/ucet-a/projects" "$T/home/.claude/projects"; jq '.approvedAccountMoves = {"login:u-a:o-a>login:u-s:o-s":true}' "$T/home/.claude.json" > "$sd/j" && cp "$sd/j" "$T/home/.claude.json"; }
doma_zpet() { jq '.approvedAccountMoves = {}' "$T/home/.claude.json" > "$sd/j" && cp "$sd/j" "$T/home/.claude.json"; rm "$T/home/.claude/projects"; }
SYS() { echo "send term_s příkaz: cd $p && env -u CLAUDE_CONFIG_DIR claude --resume sess-hl --dangerously-skip-permissions --autocompact 400k 'pokračuj'"; }
novy e9-treti-ucet; limit rate_limit "$HLASKA" "$sd/ucet-a" 2026-12-17T09:00:00Z; doma
cat > "$sd/claude-akce" <<'AKCE'
case "${CLAUDE_CONFIG_DIR:-}" in
  */ucet-b) jq -cn --arg c "$CLAUDE_CONFIG_DIR" '{at:"2026-12-17T09:01:00Z", session_id:"sess-hl", error:"rate_limit", detail:"5-hour limit reached ∙ resets 10pm", config_dir:$c}' > docs/.limit ;;
  */ucet-c) jq -cn --arg c "$CLAUDE_CONFIG_DIR" '{at:"2026-12-17T09:02:00Z", session_id:"sess-hl", error:"rate_limit", detail:"5-hour limit reached ∙ resets 11pm", config_dir:$c}' > docs/.limit ;;
  *) printf '# Běh vize v\nstav běhu: běží workflow blok-stavby řez 02\n' > docs/handoff.md ;;
esac
AKCE
hl --terminal orca:term_s --slack '#beh'; doma_zpet
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)" "$PRED" 'account select id-c' "$(prikaz c)" "$PRED" 'account select system' "$(SYS)")" ] && ok || ko "e9-treti-ucet: rc=$rc $volani | $o"
[ -n "$(reset_uctu id-b)" ] && [ -n "$(reset_uctu id-c)" ] && [ -z "$(reset_uctu system)" ] && [ ! -e "$sd/slack-1.txt" ] && printf '%s' "$o" | grep -qF 'restart ověřen: běh pokračuje pod účtem s@x.test' && ok || ko "e9-treti-ucet-stav: $(cat "$sd/stav-ucty.json" 2>&1) | $o"
# neúspěch jiného druhu (claude po příkazu neběží) smí být dvakrát: třetí účet se nezkouší a jde zpráva
novy e9-dva-neuspechy; limit rate_limit "$HLASKA"; : > "$sd/bez-hooku"; doma
printf '%s\n' 'case "${CLAUDE_CONFIG_DIR:-}" in */ucet-b|*/ucet-c) exit 1 ;; *) printf "# Běh vize v\nstav běhu: běží workflow blok-stavby řez 02\n" > docs/handoff.md ;; esac' > "$sd/claude-akce"
hl --terminal orca:term_s --slack '#beh'; doma_zpet
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)" 'account select id-c' "$(prikaz c)" 'slack post #beh')" ] && ok || ko "e9-dva-neuspechy: rc=$rc $volani | $o"
grep -qF 'přepnutí neprošlo: b@x.test: restart selhal (claude po příkazu restartu neběží); c@x.test: restart selhal (claude po příkazu restartu neběží)' "$sd/slack-1.txt" && ok || ko "e9-dva-neuspechy-zprava: $(cat "$sd/slack-1.txt" 2>&1)"

# E10: restart, po kterém claude běží a na obrazovce nečinné session stojí hláška limitu bez záznamu hooku, je kladný
# důkaz neúspěchu: zkusí se další účet
novy e10-hlaska-po-restartu; limit rate_limit "$HLASKA"
cat > "$sd/claude-akce" <<'AKCE'
case "$CLAUDE_CONFIG_DIR" in
  */ucet-b) printf '%s\n' '> pokračuj' "  ⎿  You've hit your limit · resets 3pm" '> ' > "$STUB_DIR/obrazovka" ;;
  *) printf '%s\n' '⏺ Pokračuji.' '> ' > "$STUB_DIR/obrazovka"; printf '# Běh vize v\nstav běhu: běží workflow blok-stavby řez 02\n' > docs/handoff.md ;;
esac
AKCE
hl --terminal orca:term_s --slack '#beh'
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)" "$PRED" 'account select id-c' "$(prikaz c)")" ] && printf '%s' "$o" | grep -qF 'restart pod účtem b@x.test selhal: hláška limitu na obrazovce' && ok || ko "e10-hlaska-po-restartu: rc=$rc $volani | $o"
# odpověď modelu po záznamu: přepis session leží jen pod ~/.claude (složka účtu z markeru ho nenese)
novy e10-prepis-doma "$T/bez-prepisu"; mkdir -p "$T/bez-prepisu" "$T/home/.claude/projects/-p"
limit rate_limit "$HLASKA" "$T/bez-prepisu" 2026-12-17T09:00:00Z; odpoved 2026-12-17T09:30:00.000Z "$T/home/.claude/projects/-p/sess-hl.jsonl"; hl --terminal orca:term_s
rm -rf "$T/home/.claude/projects"
[ $rc -eq 0 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF 'model po záznamu limitu odpověděl, session pokračovala; nezasahuji' && ok || ko "e10-prepis-doma: rc=$rc $volani | $o"
# poslední odpověď se hledá v posledních 400 kB přepisu: řádek, který ořez usekl, se přeskočí a odpověď za ním platí
novy e10-orez; limit rate_limit "$HLASKA" "$sd/ucet-a" 2026-12-17T09:00:00Z; odpoved 2026-12-17T08:00:00.000Z
head -c 500000 /dev/zero | tr '\0' x | jq -Rc '{type:"user", timestamp:"2026-12-17T09:10:00.000Z", message:{content:.}}' >> "$sd/ucet-a/projects/-p/sess-hl.jsonl"
odpoved 2026-12-17T09:30:00.000Z; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF 'model po záznamu limitu odpověděl' && ok || ko "e10-orez: rc=$rc $volani | $o"
# odpověď po záznamu, za kterou přibyl výstup větší než ořez: v posledních 400 kB žádná skutečná odpověď není,
# hledá se v celém přepisu a session se bere za pokračující
novy f4-odpoved-pred-vystupem; limit rate_limit "$HLASKA" "$sd/ucet-a" 2026-12-17T09:00:00Z; odpoved 2026-12-17T09:30:00.000Z
head -c 500000 /dev/zero | tr '\0' x | jq -Rc '{type:"user", timestamp:"2026-12-17T09:31:00.000Z", message:{content:.}}' >> "$sd/ucet-a/projects/-p/sess-hl.jsonl"
hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF 'model po záznamu limitu odpověděl' && ok || ko "f4-odpoved-pred-vystupem: rc=$rc $volani | $o"
# bez odpovědi po záznamu v ořezu (starší odpověď leží před useknutým řádkem) session stojí a hlídač přepne
novy e10-orez-bez; limit rate_limit "$HLASKA" "$sd/ucet-a" 2026-12-17T09:00:00Z; odpoved 2026-12-17T08:00:00.000Z
head -c 500000 /dev/zero | tr '\0' x | jq -Rc '{type:"user", timestamp:"2026-12-17T08:10:00.000Z", message:{content:.}}' >> "$sd/ucet-a/projects/-p/sess-hl.jsonl"
hl --terminal orca:term_s
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && ok || ko "e10-orez-bez: rc=$rc $volani | $o"

# D11: stavový soubor účtů se zapisuje pod zámkem; zámek po spadlém hlídači se po 5 s přebere a nezůstane
novy d11-zamek; mkdir "$sd/stav-ucty.json.lock"; limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ $rc -eq 0 ] && [ -n "$(reset_uctu id-a)" ] && [ ! -d "$sd/stav-ucty.json.lock" ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && ok || ko "d11-zamek: rc=$rc $(cat "$sd/stav-ucty.json" 2>&1) $(ls "$sd" | grep lock) | $o"

# druhý hlídač nad týmž projektem se nespustí (razítko nese pid živého hlídače); bez markeru konec s hláškou
novy druhy-hlidac; bash -c 'exec -a "bash /p/scripts/limit-watcher.sh /x" sleep 300' > /dev/null 2>&1 & h2=$!; echo $h2 >> "$tmp/procesy"; disown $h2 2>/dev/null; az_proces "$h2" 'bash /p/scripts/limit-watcher.sh'
printf '%s\npid=%s\n' "$(date +%s)" "$h2" > "$p/docs/.hlidac"; limit rate_limit "$HLASKA"; hl --terminal orca:term_s
[ $rc -eq 3 ] && [ -z "$volani" ] && printf '%s' "$o" | grep -qF "už hlídač běží (pid $h2)" && ok || ko "orca-druhy-hlidac: rc=$rc $o"
rm "$p/docs/.orchestrator-run"; rm "$p/docs/.hlidac"; hl --terminal orca:term_s
[ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'není docs/.orchestrator-run' && ok || ko "orca-bez-markeru: rc=$rc $o"
# konec běhu: docs/.vize-done bez markeru (hlídač, který běžel, skončí sám)
novy konec; : > "$p/docs/.vize-done"; az start rm "$p/docs/.orchestrator-run"; PRUCHODU=0 INTERVAL=1 hl --terminal orca:term_s
[ $rc -eq 0 ] && printf '%s' "$o" | grep -qF 'Běh je dokončený' && ok || ko "orca-konec: rc=$rc $o"

# --zkouska: zkušební docs/.limit, jeden průchod s restartem, vlastní stavový soubor účtů, razítko nepíše, po sobě uklidí
novy zkouska
o=$(cd "$p" && stub_env env TMPDIR="$sd" DEV_PIPELINE_HLIDAC_KROK=0.05 DEV_PIPELINE_HLIDAC_KROK_OVERENI=0.1 gtimeout 60 bash "$skript" "$p" --terminal orca:term_s --zkouska 2>&1); rc=$?; volani=$(cat "$sd/volani")
[ $rc -eq 0 ] && [ "$volani" = "$(printf '%s\n' "$PRED" 'account select id-b' "$(prikaz b)")" ] && [ "$(printf '%s\n' "$o" | tail -1 | cut -c12-)" = 'zkouška: session restartována pod dalším účtem a restart ověřen' ] && ok || ko "orca-zkouska: rc=$rc $volani | $o"
[ -n "$(jq -r '.ucty["id-a"].reset // empty' "$sd/dev-pipeline-ucty-zkouska.json" 2>/dev/null)" ] && [ ! -e "$T/home/.claude/dev-pipeline-ucty.json" ] && [ ! -e "$p/docs/.limit" ] && [ ! -e "$p/docs/.hlidac" ] && ok || ko "orca-zkouska-stav: $(ls -a "$sd" "$p/docs")"
# D10: druhý průchod zkoušky se všemi účty vyčerpanými říká pravdu o zprávě: odeslána a čím (kód 0), nebo neodešla (kód 4)
posledni() { printf '%s\n' "$o" | tail -1 | cut -c12-; }
novy zkouska-vycerpane; vyckava id-b; vyckava id-c; vyckava system; hl --terminal orca:term_s --zkouska --slack '#zkouska'
[ $rc -eq 0 ] && [ "$volani" = 'slack post #zkouska' ] && [ "$(posledni)" = 'zkouška: žádný použitelný účet, zpráva odeslána (orca slack post)' ] && ok || ko "orca-zkouska-vycerpane: rc=$rc $volani | $o"
novy zkouska-slack-selhal; vyckava id-b; vyckava id-c; vyckava system; : > "$sd/slack-selze"; hl --terminal orca:term_s --zkouska --slack '#zkouska'
[ $rc -eq 4 ] && [ "$(posledni)" = 'zkouška: žádný použitelný účet, zpráva do Slacku neodešla (orca slack post ani webhook neprošel)' ] && ok || ko "d10-zkouska-slack-selhal: rc=$rc $volani | $o"
novy zkouska-webhook; vyckava id-b; vyckava id-c; vyckava system; : > "$sd/slack-selze"; DEV_PIPELINE_SLACK_WEBHOOK=https://hooks.slack.test/x hl --terminal orca:term_s --zkouska --slack '#zkouska'
[ $rc -eq 0 ] && [ "$(posledni)" = 'zkouška: žádný použitelný účet, zpráva odeslána (webhook)' ] && [ -s "$sd/curl" ] && ok || ko "d10-zkouska-webhook: rc=$rc | $o"
novy zkouska-neni-kam; vyckava id-b; vyckava id-c; vyckava system; hl --terminal orca:term_s --zkouska
[ $rc -eq 4 ] && [ "$(posledni)" = 'zkouška: žádný použitelný účet, zpráva do Slacku neodešla: není kam (bez --slack a bez DEV_PIPELINE_SLACK_WEBHOOK)' ] && ok || ko "d10-zkouska-neni-kam: rc=$rc | $o"
# zkouška nad session, která pracuje, nezasáhne a řekne proč (kód 1)
novy zkouska-pracuje; printf '%s\n' '✻ Přemýšlím… (esc to interrupt)' > "$sd/obrazovka"; hl --terminal orca:term_s --zkouska --slack '#zkouska'
[ $rc -eq 1 ] && [ -z "$volani" ] && [ "$(posledni)" = 'zkouška: hlídač nezasáhl (session pracuje (obrazovka ukazuje běžící tah))' ] && [ ! -e "$p/docs/.limit" ] && ok || ko "zkouska-pracuje: rc=$rc $volani | $o"

# --bezi: jen čte razítko docs/.hlidac (čerstvé do 10 minut, staré, žádné, nečitelné); nic nespouští
novy bezi; bz() { o=$(cd "$tmp" && PATH="$tmp/bin:$PATH" STUB_DIR="$sd" bash "$skript" "$p" --bezi 2>&1); rc=$?; }
bz; [ $rc -eq 1 ] && [ "$o" = 'hlídač limitu: neběží' ] && ok || ko "bezi-zadne: rc=$rc $o"
printf '%s\npid=1\n' "$(( $(date +%s) - 42 ))" > "$p/docs/.hlidac"; bz
[ $rc -eq 0 ] && { [ "$o" = 'hlídač limitu: běží (razítko před 42 s)' ] || [ "$o" = 'hlídač limitu: běží (razítko před 43 s)' ]; } && ok || ko "bezi-cerstve: rc=$rc $o"
printf '%s\n' "$(( $(date +%s) - 590 ))" > "$p/docs/.hlidac"; bz; [ $rc -eq 0 ] && ok || ko "bezi-pod-10-min: rc=$rc $o"
printf '%s\n' "$(( $(date +%s) - 1500 ))" > "$p/docs/.hlidac"; bz
[ $rc -eq 1 ] && [ "$o" = 'hlídač limitu: neběží (razítko před 25 min)' ] && ok || ko "bezi-stare: rc=$rc $o"
printf '%s\n' "$(( $(date +%s) - 600 ))" > "$p/docs/.hlidac"; bz; [ $rc -eq 1 ] && [ "$o" = 'hlídač limitu: neběží (razítko před 10 min)' ] && ok || ko "bezi-prave-10-min: rc=$rc $o"
echo 'včera' > "$p/docs/.hlidac"; bz; [ $rc -eq 1 ] && [ "$o" = 'hlídač limitu: neběží' ] && ok || ko "bezi-necitelne: rc=$rc $o"
[ ! -e "$sd/volani" ] && ok || ko "bezi-nic-nespousti: $(cat "$sd/volani")"

# --spust: hlídač v novém terminálu Orcy začne hlídat; běžící nechá být; razítko mrtvého procesu mu nebrání
spust() { hl --spust "$@"; hpid=$(sed -n 's/^pid=//p' "$p/docs/.hlidac" 2>/dev/null); [ -z "$hpid" ] || echo "$hpid" >> "$tmp/procesy"; }
novy spust; printf '%s\npid=%s\n' "$(date +%s)" 999999 > "$p/docs/.hlidac"; PRUCHODU=0 INTERVAL=60 spust --ucty id-a,id-b
[ $rc -eq 0 ] && [ "$o" = "hlídač limitu: spuštěn (pid $hpid)" ] && kill -0 "$hpid" 2>/dev/null && ok || ko "spust-spusten: rc=$rc pid=$hpid $o"
[ "$volani" = "terminal create path:$p --keep-open příkaz: bash $skript $p --ucty id-a,id-b --cekej 60 && orca terminal close --terminal \"\$ORCA_TERMINAL_HANDLE\" --tab" ] && ok || ko "spust-prikaz: $volani"
rm -f "$sd/volani"; prvni=$hpid; spust
[ $rc -eq 0 ] && [ "$o" = "hlídač limitu: běží (pid $prvni)" ] && [ ! -e "$sd/volani" ] && ok || ko "spust-bezi: rc=$rc $o $volani"
zabij "$prvni"
# limit zapsaný před spuštěním: hlídač spuštěný hookem ho vyřídí a session přepne na další účet
novy spust-limit; limit rate_limit "$HLASKA"; PRUCHODU=1 INTERVAL=60 spust
i=0; while [ ! -s "$sd/claude" ] && [ $i -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
[ $rc -eq 0 ] && grep -qF "účet=$sd/ucet-b argumenty=--resume sess-hl" "$sd/claude" && ok || ko "spust-prepne: rc=$rc $o $(cat "$sd/claude" "$p/docs/.hlidac.log" 2>/dev/null)"
[ -z "$hpid" ] || zabij "$hpid"
# čerstvý záznam limitu patří Orce: hlídač do konce klidu nezasáhne, potom ano
novy klid; limit rate_limit "$HLASKA"; KLID_S=60 hl
[ $rc -eq 0 ] && [ ! -e "$sd/claude" ] && ! grep -q '^send' "$sd/volani" 2>/dev/null && ok || ko "klid-nezasahne: rc=$rc $o $volani"
novy klid-potom; limit rate_limit "$HLASKA"; KLID_S=2 PRUCHODU=2 hl
[ $rc -eq 0 ] && grep -qF "účet=$sd/ucet-b" "$sd/claude" && ok || ko "klid-potom: rc=$rc $o $volani"
# --cekej: marker nese zaniklý proces (session přesouvá Orca), nový proces ho za chvíli přepíše; bez --cekej kód 2 hned
novy cekej; stary=$pid; proces term_s; novy_pid=$pid; zabij "$stary"; marker_pid "$stary"
hl; [ $rc -eq 2 ] && printf '%s' "$o" | grep -qF 'terminál session nejde určit' && ok || ko "cekej-bez: rc=$rc $o"
( sleep 1; marker_pid "$novy_pid" ) & hl --cekej 100
[ $rc -eq 0 ] && printf '%s' "$o" | grep -qF 'Hlídám session v terminálu Orcy term_s' && ok || ko "cekej-nasel: rc=$rc $o"
marker_pid "$stary"; hl --cekej 2; [ $rc -eq 2 ] && ok || ko "cekej-vycerpan: rc=$rc $o"
# projekt, který Orca podle cesty nezná: druhý pokus bez selektoru; bez terminálu a bez běhu kód 1 s důvodem
novy spust-podslozka; : > "$sd/create-cesta-selze"; PRUCHODU=0 INTERVAL=60 spust
[ $rc -eq 0 ] && [ "$volani" = "terminal create  --keep-open příkaz: bash $skript $p --cekej 60 && orca terminal close --terminal \"\$ORCA_TERMINAL_HANDLE\" --tab" ] && ok || ko "spust-bez-selektoru: rc=$rc $o $volani"
[ -z "$hpid" ] || zabij "$hpid"
novy spust-selze; : > "$sd/create-selze"; spust
[ $rc -eq 1 ] && [ "$(printf '%s\n' "$o" | tail -1)" = 'hlídač limitu: nespuštěn (orca terminal create neprošel)' ] && grep -qF 'nespustil' "$p/docs/.hlidac.log" && ok || ko "spust-selze: rc=$rc $o"
rm -f "$sd/create-selze" "$p/docs/.orchestrator-run"; spust
[ $rc -eq 1 ] && [ "$(printf '%s\n' "$o" | tail -1)" = 'hlídač limitu: nespuštěn (v projektu není docs/.orchestrator-run)' ] && ok || ko "spust-bez-behu: rc=$rc $o"
# neznámá volba, složka, která není, a --terminal s neznámým ovladačem končí kódem 2
o=$(bash "$skript" "$p" --neni 2>&1); [ $? -eq 2 ] && ok || ko "volba-neznama: $o"
o=$(bash "$skript" "$T/neni/slozka" 2>&1); [ $? -eq 2 ] && printf '%s' "$o" | grep -qF 'neexistuje' && ok || ko "slozka-neni: $o"
o=$(bash "$skript" "$p" --terminal screen:x 2>&1); [ $? -eq 2 ] && ok || ko "terminal-neznamy: $o"
# ovladač tmux v novém tvaru (<cwd> --terminal tmux:<session>): chování starého tvaru, razítko navíc
d="$T/beh-tmux-novy"; mkdir -p "$d/docs"; printf '%s\n' "$pane" > "$d/pane"
(cd "$tmp" && STUB_DIR="$d" PATH="$tmp/bin:$PATH" gtimeout 30 bash "$skript" "$d" --terminal tmux:pipeline --interval 0 > /dev/null 2>&1); rc=$?
[ $rc -eq 0 ] && [ "$(cat "$d/klavesy")" = "$(printf '%s\n' '-t pipeline Enter' '-t pipeline pokračuj Enter')" ] && [ -s "$d/docs/.hlidac" ] && ok || ko "tmux-novy-tvar: rc=$rc $(cat "$d/klavesy" 2>&1)"

echo "limit-watcher: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
