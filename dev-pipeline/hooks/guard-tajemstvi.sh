#!/usr/bin/env bash
# dev-pipeline PreToolUse guard tajemství (matcher: Read|Grep|Bash).
#
# Zamítne volání, které by obsah souboru s tajemstvím (.env, .dev.vars, údaje účtů, uložené relace, klíče) vypsalo do přepisu
# session. Proč: v běhu mobilni-poptavka tři agenti vypsali přihlašovací údaje, ačkoli jim to zadání zakazovalo; chtěli jen
# jména polí. Přepis zůstává na disku a hodnotu pak nejde vzít zpátky, jen vyměnit.
# Použití, které obsah nevypíše, prochází: načtení do prostředí (. soubor) nebo do proměnné (X=$(…)), předání nástroji
# projektu, ls, test, wc; soubor verzovaný v gitu tajemství není. Zpětně nad 4 161 voláními z toho běhu a jeho vize guard
# zamítl 25: úniky a pokusy o jména klíčů, pomocné skripty, které si soubor četly samy, hledání přes ignorované soubory a jednu
# kopii verzovaného souboru.
#
# Platí pro: orchestrátora a jeho agenty (marker docs/.orchestrator-run), session řízenou na dálku a její agenty (vize, běh,
# povýšení: docs/.dalkove/relace.json) a každého agenta typu dev-pipeline:*. Ruční session uživatele ne.
# Rozbor dělá guard_tajemstvi.py; tenhle obal ho pouští jen po shodě podřetězce ve vstupu (hook běží u každého nástroje).
# Pojistka je proti nepozornosti, ne proti úmyslu: co rozebrat nejde, projde.
set -uo pipefail

input=$(cat)
# Předfiltr se dívá jen na vstup nástroje: cesta přepisu před ním nese vždy /.claude/ a pouštěla by Python u každé hvězdičky.
ti=${input#*\"tool_input\"}
case "$ti" in
  # jména souborů s tajemstvím, a zástupné znaky a závorky nad tečkovými soubory (cat ~/.ckgo2*, cd docs && cat .e2e*)
  *.env*|*.dev.vars*|*creds*|*-ucty*|*-relace.json*|*credentials*|*.pem*|*.key*|*.netrc*|*.npmrc*) ;;
  *'/.'[a-zA-Z0-9]*[*?]*|*[' "']'.'[a-zA-Z0-9]*[*?]*|*'/.{'*|*'~'*|*HOME*) ;;
  # domovská složka celá, a hledání, které přečte i ignorované soubory: vypnuté ignorování, kladný glob, skutečný grep -r
  *"$HOME"[\"\ \'\;\\]*|*"$HOME/"[\"\ \'\;\\]*|*'"/"'*|*'"/Users"'*) ;;
  *--no-ignore*|*--unrestricted*|*--recursive*|*--no-index*) ;;
  *)
    # přepínač smí stát i za vzorem a cestou (rg TOKEN . -uuu)
    re_u='rg( [^|;&]*)? -[a-zA-Z.]*u'
    re_r='(/|\\|command |e|f)grep( [^|;&]*)? -[a-zA-Z]*[rR]'
    re_g='(-g|glob|include)[^|;]*(json|\*[^a-zA-Z0-9.*/])'
    [[ "$ti" =~ $re_u || "$ti" =~ $re_r || "$ti" =~ $re_g ]] || exit 0 ;;
esac
IFS=$'\037' read -r sid aid typ cwd <<IN
$(printf '%s' "$input" | jq -r '[.session_id, .agent_id, .agent_type, .cwd] | map(. // "" | tostring | gsub("\n"; " ")) | join("\u001f")' 2>/dev/null)
IN
proj="${CLAUDE_PROJECT_DIR:-${cwd:-}}"
plati() {
  case "${typ:-}" in dev-pipeline:*) return 0 ;; esac
  [ -n "${sid:-}" ] && [ -n "$proj" ] || return 1
  local m="$proj/docs/.orchestrator-run" r="$proj/docs/.dalkove/relace.json"
  if [ -f "$m" ] && jq -e --arg s "$sid" --arg a "${aid:-}" \
    '.session_id == $s or ($a != "" and (((.historie_session // []) | map(.id)) + [.predchozi_session // ""] | index($s) != null))' "$m" > /dev/null 2>&1; then return 0; fi
  [ -f "$r" ] && jq -e --arg s "$sid" --arg a "${aid:-}" '.session == $s or ($a != "" and .predchozi_session == $s)' "$r" > /dev/null 2>&1
}
plati || exit 0
case "${BASH_SOURCE[0]}" in */*) here=${BASH_SOURCE[0]%/*} ;; *) here=. ;; esac
duvod=$(printf '%s' "$input" | CLAUDE_PROJECT_DIR="$proj" python3 -I "$here/guard_tajemstvi.py" 2>/dev/null) || exit 0
[ -n "$duvod" ] || exit 0
plugin_root=$(cd "$here/.." && pwd)
jq -n --arg d "$duvod" --arg p "$plugin_root" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",
  permissionDecisionReason:("dev-pipeline guard tajemství: " + $d + " Přihlášení dělej nástrojem projektu podle app_pristup ze zadání; proměnné načti do prostředí (`set -a; . <soubor>; set +a`) a používej jménem bez vypisování (jedna hodnota: `X=$(…)`, skriptu ji předej přes prostředí); jména klíčů bez hodnot vypíše `python3 " + $p + "/scripts/nazvy-klicu.py <soubor>`. Když to nestačí, vrať to jako překážku, neobcházej to.")}}'
exit 0
