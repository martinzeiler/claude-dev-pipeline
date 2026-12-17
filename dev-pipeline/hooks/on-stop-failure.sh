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
set -uo pipefail

input=$(cat)
IFS=$'\037' read -r sid cwd chyba detaily zprava delka <<EOF
$(printf '%s' "$input" | jq -r '
  def text: if . == null then "" elif type == "string" then . else tojson end;
  [.session_id, .cwd, (.error | text), (.error_details | text | gsub("[[:space:]]+"; " ") | .[0:150]),
   (.last_assistant_message | text | gsub("[[:space:]]+"; " ") | .[0:150]), (.last_assistant_message | text | length)]
  | map(. // "" | tostring | gsub("\u001f"; " ")) | join("\u001f")' 2>/dev/null)
EOF
proj="${CLAUDE_PROJECT_DIR:-${cwd:-}}"
marker="$proj/docs/.orchestrator-run"
[ -n "${sid:-}" ] && [ -f "$marker" ] || exit 0
msid=$(sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$marker" 2>/dev/null | head -1)
[ -n "$msid" ] && [ "$msid" = "$sid" ] || exit 0

# Celá hláška vyčerpání limitu: stejný vzor jako HLASKA_LIMITU hlídače.
HLASKA='(You.ve hit your ([A-Za-z0-9-]+ )?limit|[A-Za-z0-9-]+ limit reached) ?(·|∙|•) ?resets? |Claude usage limit reached\. Your limit will reset at '
case "${delka:-0}" in ''|*[!0-9]*) delka=0 ;; esac
# poslední zpráva asistenta jde do detailu jen jako hláška limitu (krátká, hláškou začíná)
if [ "$delka" -gt 200 ] || ! printf '%s' "${zprava:-}" | grep -Eqi "^[[:space:]]*(⎿[[:space:]]*)?($HLASKA)"; then zprava=""; fi
detail=${detaily:-}
if [ -n "$zprava" ] && [ "$zprava" != "$detail" ]; then detail="${detail:+$detail | }$zprava"; fi
je_limit() { [ "$1" = rate_limit ] || printf '%s' "$2" | grep -Eqi "$HLASKA"; }
soubor="$proj/docs/.limit"
if [ -f "$soubor" ] && ! je_limit "${chyba:-}" "$detail" && [ -n "$(find "$soubor" -mmin -10 2>/dev/null)" ]; then
  IFS=$'\037' read -r schyba sdetail <<EOF
$(jq -r '[.error, .detail] | map(. // "" | tostring | gsub("[\n\r\u001f]"; " ")) | join("\u001f")' "$soubor" 2>/dev/null)
EOF
  je_limit "${schyba:-}" "${sdetail:-}" && exit 0
fi
jq -cn --arg t "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg s "$sid" --arg e "${chyba:-}" --arg d "$detail" --arg c "${CLAUDE_CONFIG_DIR:-}" \
  '{at: $t, session_id: $s, error: $e, detail: ($d | .[0:300]), config_dir: $c}' > "$soubor" 2>/dev/null
exit 0
