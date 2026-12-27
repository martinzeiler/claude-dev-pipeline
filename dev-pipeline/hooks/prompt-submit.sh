#!/usr/bin/env bash
# dev-pipeline UserPromptSubmit hook.
# 1. Když uživatel napíše /orchestrate (nebo /dev-pipeline:orchestrate), uloží do docs/.orchestrator-session identitu
#    session: session_id, claude_args (příkazová řádka procesu claude), claude_pid (PID téhož procesu) a config_dir
#    (CLAUDE_CONFIG_DIR procesu, prázdné = výchozí ~/.claude). Setup orchestrace z ní zapíše marker
#    docs/.orchestrator-run. Model své session_id jinak nezná (CLAUDE_SESSION_ID v Bash nástroji není), hook ho dostane
#    ve vstupu; podle claude_pid a config_dir pracuje hlídač limitu účtu (scripts/limit-watcher.sh).
# 2. U každého promptu: když marker běhu nese jiné session_id a claude_pid procesu, který tento hook spustil, změnilo
#    se ID konverzace v běžícím procesu (/login, /clear). SessionStart při tom neběží, proto běh převezme tento hook
#    (hooks/proces-claude.sh, scripts/prevzeti-session.sh) a řekne to větou v kontextu.
# 3. Řízení na dálku (scripts/dalkove.py prompt, složka docs/.dalkove/): lomítkový příkaz vize, orchestrate nebo povyseni
#    session ke složce registruje a zapíše první stav „pracuje“; řádek „dalkove: odpoved <NNNN>“ doručí odpověď na otázku
#    do kontextu, řádek „dalkove: zprava <NNNN>“ zprávu z vlákna mimo otázku; jiný prompt session, která složku vlastní, přepíše stav na „pracuje“. Výstup skriptu se připojí k textu,
#    který hook vkládá do kontextu. Python se volá jednou, až po převzetí běhu (marker už nese novou session) a jen
#    s důvodem: složka má relace.json, nebo je prompt registrující příkaz nebo řádek čtenáře. Session bez dálkového
#    řízení Python nepouští; jeho chyba hook nezmění. Session vize a povýšení, které se ID změnilo v běžícím procesu, složku
#    převezme jako orchestrátor marker (docs/.dalkove/proces.json, hooks/proces-claude.sh).
set -uo pipefail

input=$(cat)
j() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null; }
prompt=$(j '.prompt' | sed 's/^[[:space:]]*//'); sid=$(j '.session_id'); cwd=$(j '.cwd')
proj="${CLAUDE_PROJECT_DIR:-$cwd}"
case "${BASH_SOURCE[0]}" in */*) here=${BASH_SOURCE[0]%/*} ;; *) here=. ;; esac
kontext=""
emit() { jq -n --arg c "$1" '{hookSpecificOutput:{hookEventName:"UserPromptSubmit",additionalContext:$c}}'; }

marker="$proj/docs/.orchestrator-run"
if [ -n "$sid" ] && [ -f "$marker" ]; then
  # Session dostala prompt, probuzení po restartu (probuzeni.sh) odpadá; značka prompt-<session> platí i pro SessionStart hook, který
  # ještě čeká na konec původního procesu a text probuzení teprve založí.
  pdir="${TMPDIR:-/tmp}/dev-pipeline-kontext"; rm -f "$pdir/probudit-$sid" 2>/dev/null; [ -d "$pdir" ] && : > "$pdir/prompt-$sid" 2>/dev/null
  msid=$(sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$marker" 2>/dev/null | head -1)
  if [ -n "$msid" ] && [ "$msid" != "$sid" ]; then
    . "$here/proces-claude.sh"
    plugin_root=$(cd "$here/.." && pwd)
    if prevezmi_v_procesu "$marker" "$proj" "$sid" "$plugin_root"; then
      mvize=$(jq -r '.vize // empty' "$marker" 2>/dev/null)
      if [ "$(jq -r '.cesta // empty' "$marker" 2>/dev/null)" = udrzba ]; then co_bezi="údržbový běh"; else co_bezi="běh vize"; fi
      kontext="dev-pipeline: session_id se změnilo v běžícím procesu Claude Code (po /login nebo /clear), ${co_bezi} (${mvize:-?}) jsem převzal do této session. ${PREVZETI_RADEK} Jsi orchestrátor tohoto běhu; rozběhnuté bloky a cron běží dál. Stav běhu je v docs/handoff.md, postup po ztrátě kontextu v $plugin_root/skills/orchestrate/PO-COMPACTU.md."
    fi
  fi
fi

dalk=""
re_registrace='^/(dev-pipeline:)?(vize|orchestrate|povyseni)([[:space:]]|$)'
re_radek='^dalkove: (odpoved|zprava) [0-9]{4}[[:space:]]*$'
registruje=0; [[ "$prompt" =~ $re_registrace ]] && registruje=1
# Vize a povýšení po /login v témže procesu: složka přejde na novou session dřív, než ji skript zapíše jako cizí.
if [ "$registruje" = 0 ] && [ -n "$sid" ] && [ -f "$proj/docs/.dalkove/relace.json" ]; then
  . "$here/proces-claude.sh"; prevezmi_relaci "$proj" "$sid"
fi
if [ -n "$sid" ] && [ -d "$proj" ] && { [ -f "$proj/docs/.dalkove/relace.json" ] || [[ "$prompt" =~ $re_registrace ]] || [[ "$prompt" =~ $re_radek ]]; } \
   && [ -z "$(j '.agent_id')" ]; then
  dalk=$(printf '%s' "$prompt" | python3 -I "$here/../scripts/dalkove.py" prompt "$proj" --session="$sid" 2>/dev/null) || dalk=""
  if [ "$registruje" = 1 ]; then . "$here/proces-claude.sh"; vlastni_relaci "$proj" "$sid" ""; fi
fi
NL=$'\n'
# kontext hooku s textem dálkového řízení za ním (oddělený prázdným řádkem)
s_dalkovym() { printf '%s' "$1${dalk:+${1:+$NL$NL}$dalk}"; }

case "$prompt" in
  /orchestrate|"/orchestrate "*|/dev-pipeline:orchestrate|"/dev-pipeline:orchestrate "*) ;;
  *) kontext=$(s_dalkovym "$kontext"); [ -n "$kontext" ] && emit "$kontext"; exit 0 ;;
esac
if ! { [ -n "$sid" ] && [ -d "$proj" ]; }; then kontext=$(s_dalkovym "$kontext"); [ -n "$kontext" ] && emit "$kontext"; exit 0; fi
mkdir -p "$proj/docs"
# Příkazová řádka procesu claude (claude_args): setup z ní čte --autocompact. Sám ji zjistit neumí: Bash nástroj běží
# v sandboxu a `ps` tam argumenty procesu nevrátí. Hook sandbox nemá. Prázdný řetězec a claude_pid null, když se nic
# nezjistí; hook kvůli tomu nikdy neselže.
. "$here/proces-claude.sh"
claude_proces
jq -n --arg s "$sid" --arg t "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg c "$CLAUDE_ARGS_HOOKU" --arg p "$CLAUDE_PID_HOOKU" --arg d "${CLAUDE_CONFIG_DIR:-}" \
  '{session_id:$s, at:$t, claude_args:$c, claude_pid:($p | tonumber? // null), config_dir:$d}' > "$proj/docs/.orchestrator-session"
emit "$(s_dalkovym "${kontext:+$kontext }dev-pipeline: session_id této session je $sid, uloženo do docs/.orchestrator-session pro setup orchestrace.")"
exit 0
