#!/usr/bin/env bash
# dev-pipeline SessionStart hook (matcher: startup, compact, resume, clear).
#
# Marker docs/.orchestrator-run (JSON: session_id, started, vize, slug) říká, KTERÁ session
# je orchestrátor. Jen ta dostane po compactu nebo resume prvních 4 kB docs/handoff.md
# (tabulka plánu) a PO-COMPACTU.md ze skillu orchestrate. Každá jiná session v témže
# projektu dostane jednu větu, že orchestrace běží jinde a ona jí není. Bez markeru hook
# mlčí. Důvod: v minulém běhu hook injektoval 246 kB handoffu po každém compactu a ruční
# sessions dostávaly orchestrátorský blok kvůli zapomenutému markeru.
# Compact orchestrátora zapíše do docs/.kontext.jsonl (aid orchestrator, udalost compact) až tady při source=compact
# a jen pro session s session_id z markeru: PreCompact proběhne i bez compactu a cizí session v projektu není
# orchestrátor. Trigger (manual, auto) nechává pre-compact.sh v dočasném souboru session. co-dela.sh a závěrečná
# zpráva počítají compacty orchestrátora odtud.
# Vstup nese source (startup | resume | compact): při startup a resume orchestrátorské session hook maže razítko cronu.
# Převzetí běhu: cizí session se dozví, že po restartu má uživatel napsat /dev-pipeline:orchestrate <vize> (setup běh
# převezme). Když marker nese claude_pid procesu, který tento hook spustil, změnilo se jen ID konverzace v běžícím procesu
# (/login, /clear): hook běh převezme sám (hooks/proces-claude.sh, scripts/prevzeti-session.sh) a pokračuje jako
# u orchestrátorské session. SessionStart při /login neběží (první přijde až s compactem nebo resume), proto totéž dělá
# i prompt-submit.sh. Po /clear přijde SessionStart se source clear: převzetí proběhne hned a session dostane jednu větu,
# že je orchestrátor a kde má stav (bez /clear v témže procesu hook u source clear mlčí jako u cizí session).
# Orchestrátorská session: marker dostane claude_pid a config_dir procesu, ve kterém právě běží (po resume je to jiný
# proces, po restartu hlídačem limitu i jiný účet); při resume navíc věta o preflightu nasazení a cronu.
set -uo pipefail

input=$(cat)
j() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null; }
src=$(j '.source'); sid=$(j '.session_id'); cwd=$(j '.cwd')
proj="${CLAUDE_PROJECT_DIR:-$cwd}"
marker="$proj/docs/.orchestrator-run"
[ -f "$marker" ] || exit 0

emit() {
  jq -n --arg c "$1" '{hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:$c}}'
  exit 0
}

msid=$(jq -r '.session_id // empty' "$marker" 2>/dev/null)
mstart=$(jq -r '.started // empty' "$marker" 2>/dev/null)
mvize=$(jq -r '.vize // empty' "$marker" 2>/dev/null)
# Údržbový běh (marker cesta "udrzba") nemá vizi ani plán řezů: jiné jméno běhu, jiný prompt k navázání a jiný postup.
if [ "$(jq -r '.cesta // empty' "$marker" 2>/dev/null)" = udrzba ]; then
  co_bezi="údržbový běh (${mvize:-docs/udrzba.md})"; prompt_behu="/dev-pipeline:orchestrate udrzba"; udrzba=1
else
  co_bezi="orchestrace vize (${mvize:-?})"; prompt_behu="/dev-pipeline:orchestrate ${mvize:-<vize>}"; udrzba=0
fi

if [ -z "$msid" ]; then
  emit "dev-pipeline: v projektu leží docs/.orchestrator-run bez session_id (pozůstatek starší verze pluginu nebo spadlého běhu). Tahle session není orchestrátor. Pokud žádná orchestrace neběží, marker smaž."
fi
plugin_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
. "$plugin_root/hooks/proces-claude.sh"
prevzato=""
if [ "$msid" != "$sid" ]; then
  if prevezmi_v_procesu "$marker" "$proj" "$sid" "$plugin_root"; then
    prevzato="Session_id se změnilo v běžícím procesu Claude Code (po /login nebo /clear), běh jsem převzal do této session. ${PREVZETI_RADEK} "
  else
    emit "dev-pipeline: v projektu běží ${co_bezi} v jiné session ($msid, od ${mstart:-?}). Tahle session není orchestrátor: chovej se jako běžná ruční session, nesahej na docs/handoff.md ani na běh; pokračuješ-li v orchestraci po restartu, napiš \`${prompt_behu}\` (uživatel jako prompt), setup běh převezme do této session."
  fi
fi

# Orchestrátorská session. Nový proces (startup, resume) nemá cron kontroly stavu, ten zanikl s minulým procesem: razítko
# docs/.cron-od se maže, Stop hook pak ve stavu „běží“ vyžádá nový cron. Compact proces nemění, razítko zůstává.
case "$src" in startup|resume) rm -f "$proj/docs/.cron-od" 2>/dev/null ;; esac
# Proces a účet session do markeru: bez zjištěného PID null (hlídač limitu pak session nerestartuje naslepo).
claude_proces
if [ "$(marker_claude_pid "$marker")" != "$CLAUDE_PID_HOOKU" ] || [ "$(jq -r '.config_dir // empty' "$marker" 2>/dev/null)" != "${CLAUDE_CONFIG_DIR:-}" ]; then
  # přes dočasný soubor mimo projekt: přerušený hook nenechá v docs/ soubor, který by rušil čistý strom
  mt=$(mktemp "${TMPDIR:-/tmp}/dp-marker.XXXXXX" 2>/dev/null) || mt=""
  if [ -n "$mt" ]; then
    jq --arg p "$CLAUDE_PID_HOOKU" --arg d "${CLAUDE_CONFIG_DIR:-}" '.claude_pid = ($p | tonumber? // null) | .config_dir = $d' "$marker" > "$mt" 2>/dev/null \
      && [ -s "$mt" ] && cat "$mt" > "$marker" 2>/dev/null
    rm -f "$mt" 2>/dev/null
  fi
fi

# Při startup se skill invokuje znovu a text dostane čerstvý;
# injektuje se jen po compactu a resume, kdy skill soubory nikdo znovu nenačte.
po_resume=""
case "$src" in
  compact)
    uvod="Právě proběhl compact."
    stdir="${TMPDIR:-/tmp}"; stdir="${stdir%/}/dev-pipeline-kontext"; tf="$stdir/compact-trigger-$sid"; trigger=""
    if [ -f "$tf" ]; then IFS= read -r trigger < "$tf" || true; rm -f "$tf" 2>/dev/null; fi
    jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg tr "$trigger" \
      '{ts:$ts, rez:"-", aid:"orchestrator", typ:"orchestrator", udalost:"compact", trigger:$tr}' \
      >> "$proj/docs/.kontext.jsonl" 2>/dev/null
    ;;
  resume)
    uvod="Pokračuješ v obnovené session."
    po_resume="Po obnovení session zopakuj preflight nasazení a založ cron kontroly stavu (přihlášení nástrojů nasazení i cron mohly zaniknout s procesem); věta „preflight neopakuj“ v postupu níže platí jen po compactu. " ;;
  *) [ -n "$prevzato" ] && emit "dev-pipeline: ${prevzato}Jsi orchestrátor: ${co_bezi}; stav běhu je v docs/handoff.md, postup po ztrátě kontextu v $plugin_root/skills/orchestrate/PO-COMPACTU.md."
     exit 0 ;;
esac

handoff="$proj/docs/handoff.md"
po_compactu="$plugin_root/skills/orchestrate/PO-COMPACTU.md"

LIMIT=4096
tabulka=""
if [ -f "$handoff" ]; then
  size=$(wc -c < "$handoff" | tr -d ' ')
  tabulka=$(head -c "$LIMIT" "$handoff" | iconv -c -f UTF-8 -t UTF-8 2>/dev/null)
  if [ "$size" -gt "$LIMIT" ]; then
    tabulka="$tabulka

[dev-pipeline: docs/handoff.md má $size B, injektováno jen prvních 4 096 B. Handoff je tabulka plánu do 4 kB; zkrať ho.]"
  fi
else
  tabulka="[docs/handoff.md neexistuje]"
fi

extra=""
[ -f "$po_compactu" ] && extra=$(cat "$po_compactu")

# Údržbový běh: handoff tabulku plánu nemá a postup běhu je v UDRZBA.md (PO-COMPACTU níže mluví o řezech vize).
if [ "$udrzba" = 1 ]; then
  role="Jsi orchestrátor údržbového běhu (dokument ${mvize:-docs/udrzba.md}, postup $plugin_root/skills/orchestrate/UDRZBA.md; řezy ani plán běh nemá, kroky o řezech níže se ho netýkají). "
  nadpis="Hlavička docs/handoff.md:"
else
  role="Jsi orchestrátor běhu vize (${mvize}). "; nadpis="Tabulka plánu z docs/handoff.md:"
fi
jq -n --arg uvod "$prevzato$uvod" --arg tabulka "$tabulka" --arg extra "$extra" --arg role "$role" --arg nadpis "$nadpis" --arg resume "$po_resume" '{
  hookSpecificOutput: {
    hookEventName: "SessionStart",
    additionalContext: (
      $uvod + " " + $role + $resume + $nadpis + "\n\n"
      + $tabulka
      + (if $extra == "" then "" else "\n\n---\n\n" + $extra end)
    )
  }
}'
exit 0
