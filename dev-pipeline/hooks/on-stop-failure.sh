#!/usr/bin/env bash
# dev-pipeline StopFailure hook: tah skončil chybou API. Jen pro session shodnou s markerem běhu zapíše
# docs/.limit = {at, session_id, error, detail, config_dir}:
#   error       hodnota ze vstupu hooku (rate_limit, server_error, authentication_failed, …), jak přišla
#   detail      error_details (do 150 znaků) a za „ | “ poslední zpráva asistenta, jen když je to hláška vyčerpání limitu:
#               krátká (do 200 znaků) a celým tvarem hlášky začíná. Jiná poslední zpráva je text modelu a do záznamu
#               nejde: slova „limit reached“ v něm (výstup testu, shrnutí) by hlídač vzal za limit účtu.
#   config_dir  CLAUDE_CONFIG_DIR procesu (prázdné = výchozí ~/.claude): pod kterým účtem session běžela
# Soubor čte hlídač limitu (scripts/limit-watcher.sh): za limit bere error rate_limit nebo celou hlášku vyčerpání
# v detailu, a než zasáhne, ověří, že session opravdu stojí. Záznam, který je limit, jiná chyba do 10 minut nepřepíše
# (hlídač by ho ztratil dřív, než ho vyřídí). Výstup hooku Claude Code ignoruje; vždy končí 0.
# U limitu účtu hlídač hned spustí (limit-watcher.sh --spust: běžící hlídač nechá být), když session běží v terminálu Orcy;
# DEV_PIPELINE_HLIDAC=ne to vypne. Mimo Orcu účet přepnout nejde a příkaz orca tam může být jiný program.
# Řízení na dálku: pro každou session nad složkou s docs/.dalkove/relace.json (ne pro subagenta) navíc zavolá
# scripts/dalkove.py chyba-api s --limit 1, když je chyba limit účtu (stejné rozhodnutí je_limit jako u záznamu), jinak
# s --limit 0; skript limit zapíše do stav.json jen session, která složku vlastní. Hook Stop při chybě API neběží.
set -uo pipefail

input=$(cat)
IFS=$'\037' read -r sid cwd chyba detaily zprava delka agent_id <<EOF
$(printf '%s' "$input" | jq -r '
  def text: if . == null then "" elif type == "string" then . else tojson end;
  [.session_id, .cwd, (.error | text), (.error_details | text | gsub("[[:space:]]+"; " ") | .[0:150]),
   (.last_assistant_message | text | gsub("[[:space:]]+"; " ") | .[0:150]), (.last_assistant_message | text | length), .agent_id]
  | map(. // "" | tostring | gsub("\u001f"; " ")) | join("\u001f")' 2>/dev/null)
EOF
proj="${CLAUDE_PROJECT_DIR:-${cwd:-}}"
marker="$proj/docs/.orchestrator-run"
[ -n "${sid:-}" ] || exit 0
# Odmítnutý požadavek (invalid_request) může být plné okno po přepnutí na menší model: compact vize by pak čekal na uložení, ke
# kterému už tah nedojde. Příznak pustí příští automatický compact (hooks/pre-compact.sh); velikost okna zapíše další Stop hook.
if [ "${chyba:-}" = invalid_request ]; then
  slozka_okna="${TMPDIR:-/tmp}"; slozka_okna="${slozka_okna%/}/dev-pipeline-kontext"
  rm -f "$slozka_okna/okno-$sid" 2>/dev/null; mkdir -p "$slozka_okna" 2>/dev/null; : > "$slozka_okna/pust-$sid" 2>/dev/null
fi
orchestrator=0
if [ -f "$marker" ]; then
  msid=$(sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$marker" 2>/dev/null | head -1)
  [ -n "$msid" ] && [ "$msid" = "$sid" ] && orchestrator=1
fi
case "${BASH_SOURCE[0]}" in */*) here=${BASH_SOURCE[0]%/*} ;; *) here=. ;; esac
dalkove=0
[ -f "$proj/docs/.dalkove/relace.json" ] && [ -z "${agent_id:-}" ] && dalkove=1
[ "$orchestrator" = 1 ] || [ "$dalkove" = 1 ] || exit 0

# Celá hláška vyčerpání limitu: stejný vzor jako HLASKA_LIMITU hlídače.
HLASKA='(You.ve hit your ([A-Za-z0-9-]+ )?limit|[A-Za-z0-9-]+ limit reached) ?(·|∙|•) ?resets? |Claude usage limit reached\. Your limit will reset at '
case "${delka:-0}" in ''|*[!0-9]*) delka=0 ;; esac
# poslední zpráva asistenta jde do detailu jen jako hláška limitu (krátká, hláškou začíná)
if [ "$delka" -gt 200 ] || ! printf '%s' "${zprava:-}" | grep -Eqi "^[[:space:]]*(⎿[[:space:]]*)?($HLASKA)"; then zprava=""; fi
detail=${detaily:-}
if [ -n "$zprava" ] && [ "$zprava" != "$detail" ]; then detail="${detail:+$detail | }$zprava"; fi
je_limit() { [ "$1" = rate_limit ] || printf '%s' "$2" | grep -Eqi "$HLASKA"; }
if [ "$dalkove" = 1 ]; then
  if je_limit "${chyba:-}" "$detail"; then limit=1; else limit=0; fi
  python3 -I "$here/../scripts/dalkove.py" chyba-api "$proj" --session="$sid" --limit "$limit" > /dev/null 2>&1 || true
fi
[ "$orchestrator" = 1 ] || exit 0
soubor="$proj/docs/.limit"
if [ -f "$soubor" ] && ! je_limit "${chyba:-}" "$detail" && [ -n "$(find "$soubor" -mmin -10 2>/dev/null)" ]; then
  IFS=$'\037' read -r schyba sdetail <<EOF
$(jq -r '[.error, .detail] | map(. // "" | tostring | gsub("[\n\r\u001f]"; " ")) | join("\u001f")' "$soubor" 2>/dev/null)
EOF
  je_limit "${schyba:-}" "${sdetail:-}" && exit 0
fi
jq -cn --arg t "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg s "$sid" --arg e "${chyba:-}" --arg d "$detail" --arg c "${CLAUDE_CONFIG_DIR:-}" \
  '{at: $t, session_id: $s, error: $e, detail: ($d | .[0:300]), config_dir: $c}' > "$soubor" 2>/dev/null
if je_limit "${chyba:-}" "$detail" && [ -n "${ORCA_TERMINAL_HANDLE:-}" ] && [ "${DEV_PIPELINE_HLIDAC:-}" != ne ]; then
  nohup bash "$here/../scripts/limit-watcher.sh" "$proj" --spust < /dev/null > /dev/null 2>&1 &
fi
exit 0
