#!/usr/bin/env bash
# dev-pipeline PreCompact hook. Ruční /compact pustí vždy.
#
# Automatický compact (trigger auto) hlavní session:
#   orchestrátor   pustí: stav běhu je na disku (handoff, args, vize-spory) a běh přes noc nesmí stát na plném okně
#   vize           pustí jen po uložení (značka docs/.dalkove/vize-ulozeno, vyžádá ji Stop hook při nejbližším konci tahu), nebo nad záchrannou hranicí
#                  kontextu; jinak zablokuje (kód 2, důvod na stderr). Postup a prahy jsou v hooks/vize-compact.sh.
#   ostatní        pustí; s DEV_PIPELINE_COMPACT_RUCNI=blokuj (env v nastavení projektu) zablokuje pod záchrannou hranicí.
#                  Plugin je zapnutý ve všech projektech, proto ruční session bez výslovného přepínače nemění.
# Compact subagenta (vstup s agent_id) hook neřeší. Když kontext nejde změřit, compact pustí: zablokovaný by session bez
# dohledu dovedl na plné okno.
#
# Compact orchestrátora do docs/.kontext.jsonl nezapisuje: PreCompact proběhne i bez compactu. Záznam píše až
# session-start-handoff.sh při source=compact; trigger (manual/auto), který SessionStart nedostává, mu tento hook nechá
# v dočasném souboru session.
# Když je docs/handoff.md nad 4 kB, varuje uživatele: SessionStart hook po compactu injektuje jen prvních 4 096 B.
set -uo pipefail

input=$(cat)
j() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null; }
sid=$(j '.session_id'); cwd=$(j '.cwd'); trigger=$(j '.trigger')
proj="${CLAUDE_PROJECT_DIR:-$cwd}"
marker="$proj/docs/.orchestrator-run"
msid=""
[ -f "$marker" ] && msid=$(jq -r '.session_id // empty' "$marker" 2>/dev/null)

if [ -z "$msid" ] || [ "$msid" != "$sid" ]; then
  [ "$trigger" = auto ] && [ -n "$sid" ] && [ -z "$(j '.agent_id')" ] || exit 0
  case "${BASH_SOURCE[0]}" in */*) here=${BASH_SOURCE[0]%/*} ;; *) here=. ;; esac
  . "$here/vize-compact.sh" 2>/dev/null || exit 0
  vize=0; vc_vize "$proj" "$sid" && vize=1
  [ "$vize" = 1 ] || [ "${DEV_PIPELINE_COMPACT_RUCNI:-}" = blokuj ] || exit 0
  ctx=$(vc_kontext "$(j '.transcript_path')")
  case "$ctx" in ''|*[!0-9]*) exit 0 ;; esac
  if [ "$ctx" -ge "$(vc_zachrana "$sid" "$ctx")" ] || [ -f "$(vc_soubor pust "$sid")" ]; then
    rm -f "$(vc_soubor pust "$sid")" 2>/dev/null; vc_smaz_ceka "$sid"; exit 0
  fi
  if [ "$vize" = 1 ]; then
    if vc_ulozeno "$proj" "$sid" "$ctx"; then vc_smaz_ceka "$sid"; exit 0; fi
    vc_zapis_ceka "$sid"
    echo "dev-pipeline: automatický compact ve vizi počká, až session uloží stav do souborů (hook si to vyžádá při nejbližším konci tahu). Ruční /compact funguje." >&2
  else
    echo "dev-pipeline: automatický compact je v tomto projektu mimo orchestraci vypnutý (DEV_PIPELINE_COMPACT_RUCNI=blokuj); pusť /compact ručně." >&2
  fi
  exit 2
fi

stdir="${TMPDIR:-/tmp}"; stdir="${stdir%/}/dev-pipeline-kontext"
mkdir -p "$stdir" 2>/dev/null && printf '%s\n' "${trigger:-}" > "$stdir/compact-trigger-$sid" 2>/dev/null
handoff="$proj/docs/handoff.md"
[ -f "$handoff" ] || exit 0
size=$(wc -c < "$handoff" | tr -d ' ')
if [ "$size" -gt 4096 ]; then
  jq -n --arg m "dev-pipeline: docs/handoff.md má $size B, po compactu ($trigger) se injektují jen první 4 096 B. Handoff je tabulka plánu do 4 kB." '{systemMessage:$m}'
fi
exit 0
