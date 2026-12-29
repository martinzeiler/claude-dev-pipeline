#!/usr/bin/env bash
# dev-pipeline SessionStart hook (matcher resume, asyncRewake): po restartu procesu probudí orchestrátora, aby běh navázal sám.
#
# Bloky a agenti na pozadí končí s procesem Claude Code (úlohy CronCreate obnoví --resume, po „Exit and stop tasks“ ne). Session po `claude --resume` má text k navázání (session-start-handoff.sh),
# ale první tah začne až s promptem: po restartu počítače tak běh stál, dokud někdo nenapsal „pokračuj“. Hook běží na pozadí
# (asyncRewake), start session nezdržuje a kódem 2 pošle modelu text ze stderr jako systémovou zprávu.
# Jestli se má budit, rozhoduje session-start-handoff.sh (zná marker, proces i stav běhu): text nechá v dočasném souboru
# probudit-<session>. Hook na něj chvíli počká (oba běží souběžně) a před probuzením dá prostor tomu, kdo session obnovil i s promptem
# (hlídač limitu, uživatel): prompt-submit.sh soubor smaže a hook skončí bez hlášení.
# DEV_PIPELINE_PROBUZENI_CEKANI: krok čekání v sekundách (testy), výchozí 1.
set -uo pipefail

input=$(cat)
IFS=$'\037' read -r sid aid cwd <<EOF
$(printf '%s' "$input" | jq -r '[.session_id, .agent_id, .cwd] | map(. // "" | tostring) | join("\u001f")' 2>/dev/null)
EOF
proj="${CLAUDE_PROJECT_DIR:-${cwd:-}}"
[ -n "${sid:-}" ] && [ -z "${aid:-}" ] && grep -qF "\"$sid\"" "$proj/docs/.orchestrator-run" 2>/dev/null || exit 0
stdir="${TMPDIR:-/tmp}"; f="${stdir%/}/dev-pipeline-kontext/probudit-$sid"; krok="${DEV_PIPELINE_PROBUZENI_CEKANI:-1}"
# Handoff hook čeká až 12 kroků na konec původního procesu, proto tady 20.
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do [ -s "$f" ] && break; sleep "$krok"; done
[ -s "$f" ] || exit 0
for _ in 1 2 3 4 5; do sleep "$krok"; [ -s "$f" ] || exit 0; done
text=$(cat "$f" 2>/dev/null); rm -f "$f" 2>/dev/null
[ -n "$text" ] || exit 0
printf '%s\n' "$text" >&2
exit 2
