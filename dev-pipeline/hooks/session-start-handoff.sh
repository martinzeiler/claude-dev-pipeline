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
# proces, po restartu hlídačem limitu i jiný účet); při resume navíc věta o preflightu nasazení a cronu. Když minulý proces
# skončil, dostane i pokyn obnovit přerušené bloky a běh, který nečeká na člověka, probudí hooks/probuzeni.sh (text mu nechává
# tenhle hook); když pořád běží jinde, nesmí druhá session nic spustit.
# Řízení na dálku: session, která vlastní složku docs/.dalkove/ (scripts/dalkove.py navazani --session), dostane při každém
# zdroji (startup, resume, compact, clear) souhrn pro navázání: stav, otevřené otázky, poslední přijaté odpovědi, poslední
# hlášení a držený slot. Připojí se k textu, který hook vkládá, a kde hook jinak mlčí (bez markeru, startup orchestrátora),
# vloží se sám. Python se pouští jen se složkou, která má relace.json, a až po převzetí běhu; jeho chyba hook nezmění.
# Session vize po compactu dostane navíc větu, odkud stav načíst, a značka uložení (hooks/vize-compact.sh) se smaže.
set -uo pipefail

input=$(cat)
j() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null; }
src=$(j '.source'); sid=$(j '.session_id'); cwd=$(j '.cwd')
proj="${CLAUDE_PROJECT_DIR:-$cwd}"
marker="$proj/docs/.orchestrator-run"
plugin_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
NL=$'\n'
nav=""; nav_zjisteno=0; vize_po_compactu=""
navazani() {
  [ "$nav_zjisteno" = 1 ] && return 0
  nav_zjisteno=1
  [ -n "$sid" ] && [ -f "$proj/docs/.dalkove/relace.json" ] && [ -z "$(j '.agent_id')" ] || return 0
  nav=$(python3 -I "$plugin_root/scripts/dalkove.py" navazani "$proj" --session="$sid" 2>/dev/null) || nav=""
  [ -n "$vize_po_compactu" ] && nav="${nav:+$nav$NL$NL}$vize_po_compactu"
}
# Vize po compactu: značka uložení (hooks/vize-compact.sh) dosloužila a session potřebuje vědět, odkud stav načíst.
# Napřed komu složka patří (hooks/proces-claude.sh, vlastni_relaci). Musí běžet před navazani() i před rozhodováním podle markeru: vize marker běhu nemá.
. "$plugin_root/hooks/proces-claude.sh"
vlastni_relaci "$proj" "$sid" "$(j '.agent_id')" "$src"
if [ "$src" = compact ] && [ -n "$sid" ] && . "$plugin_root/hooks/vize-compact.sh" 2>/dev/null && vc_vize "$proj" "$sid"; then
  rm -f "$proj/docs/.dalkove/vize-ulozeno" 2>/dev/null; vc_smaz_ceka "$sid"
  vize_po_compactu="Právě proběhl compact session vize. Než budeš pokračovat, přečti rozepsanou vizi a záznam session (docs/vize/, příloha zaznam-session.md), $plugin_root/skills/vize/SKILL.md a DALKOVE.md vedle něj; co v souborech je, na to se uživatele znovu neptej. Compact mohl přijít až uprostřed další práce: zprávy uživatele a rozhodnutí, které v záznamu ještě nejsou, do něj hned doplň."
fi
# konec bez vlastního textu hooku: jen souhrn dálkového řízení, když je
ticho() {
  navazani
  [ -n "$nav" ] && jq -n --arg c "dev-pipeline $nav" '{hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:$c}}'
  exit 0
}
[ -f "$marker" ] || ticho

emit() {
  navazani
  jq -n --arg c "$1${nav:+$NL${NL}dev-pipeline $nav}" '{hookSpecificOutput:{hookEventName:"SessionStart",additionalContext:$c}}'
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
prevzato=""
if [ "$msid" != "$sid" ]; then
  if prevezmi_v_procesu "$marker" "$proj" "$sid" "$plugin_root"; then
    prevzato="Session_id se změnilo v běžícím procesu Claude Code (po /login nebo /clear), běh jsem převzal do této session. ${PREVZETI_RADEK} "
  else
    emit "dev-pipeline: v projektu běží ${co_bezi} v jiné session ($msid, od ${mstart:-?}). Tahle session není orchestrátor: chovej se jako běžná ruční session, nesahej na docs/handoff.md ani na běh; pokračuješ-li v orchestraci po restartu, napiš \`${prompt_behu}\` (uživatel jako prompt), setup běh převezme do této session."
  fi
fi

# Obnovená session vedle původního procesu, který běh pořád vede: marker, razítko cronu ani proces se nemění a postup běhu
# nedostane, jinak by dva orchestrátoři pustili tytéž bloky dvakrát.
claude_proces
novy_proces "$marker"; novy=$?
# Původní proces může při obnovení session teprve dobíhat: než se session odstaví, dostane 12 kroků (DEV_PIPELINE_PROBUZENI_CEKANI, 1 s).
stdir="${TMPDIR:-/tmp}"; stdir="${stdir%/}/dev-pipeline-kontext"
if [ "$src" = resume ]; then
  rm -f "$stdir/prompt-$sid" 2>/dev/null   # prompt, který přijde od téhle chvíle, probuzení ruší (prompt-submit.sh)
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
    [ "$novy" = 2 ] || break
    sleep "${DEV_PIPELINE_PROBUZENI_CEKANI:-1}"; novy_proces "$marker"; novy=$?
  done
fi
if [ "$src" = resume ] && [ "$novy" = 2 ]; then
  emit "dev-pipeline: ${co_bezi} vede jiný proces Claude Code (PID $(marker_claude_pid "$marker")) s touto session a pořád běží, nejspíš v jiném terminálu. Nic nespouštěj a na docs/handoff.md nesahej: řekni to uživateli a nech ho jeden z terminálů zavřít; když zavře původní, naváže tady příkazem \`${prompt_behu}\`."
fi

# Orchestrátorská session. Nový proces (startup, resume): cron kontroly stavu mohl s minulým zaniknout, a i když ho --resume obnovil,
# jeho sedmidenní lhůta běží dál. Razítko docs/.cron-od se maže, Stop hook pak ve stavu „běží“ vyžádá výměnu cronu za nový. Compact proces nemění, razítko zůstává.
case "$src" in startup|resume) rm -f "$proj/docs/.cron-od" 2>/dev/null ;; esac
# Proces a účet session do markeru: bez zjištěného PID null (hlídač limitu pak session nerestartuje naslepo).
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
    po_resume="Po obnovení session zopakuj preflight nasazení (přihlášení nástrojů mohlo zaniknout s procesem) a vyměň cron kontroly stavu: úlohy CronCreate restart často přežijí, proto v CronList starý zruš, založ jeden nový a zapiš razítko; věta „preflight neopakuj“ v postupu níže platí jen po compactu. "
    probudit="$stdir/probudit-$sid"; rm -f "$probudit" 2>/dev/null
    if [ "$novy" = 0 ]; then
      po_resume="${po_resume}Bloky a agenti na pozadí skončili s minulým procesem: stav „běží …“ v handoffu už neplatí a přerušené spusť znovu podle $plugin_root/skills/orchestrate/OBNOVA.md; u stavu „(obnova cronem)“ ověř v CronList jednorázovou úlohu a založ ji, jen když chybí. "
      # Běh, který má pokračovat bez člověka, probudí hooks/probuzeni.sh; zastavený a hotový čeká dál.
      stav=$(grep -m1 -iE '^[*_[:space:]]*stav běhu[*_[:space:]]*:' "$proj/docs/handoff.md" 2>/dev/null | sed -E 's/^[^:]*:[[:space:]]*//; s/[*_]+//g; s/[[:space:]]+$//')
      budit=0
      case "$stav" in
        ''|[Hh]otovo*) ;;
        [Zz]astaveno*) case "$stav" in *"(obnova cronem)"*) budit=1 ;; esac ;;
        *) budit=1 ;;
      esac
      if [ "$budit" = 1 ] && [ ! -e "$stdir/prompt-$sid" ] && mkdir -p "$stdir" 2>/dev/null; then
        printf '%s\n' "dev-pipeline: proces Claude Code se restartoval a s ním skončily bloky a agenti na pozadí. Stav běhu v docs/handoff.md: „${stav}“. Běh spustil uživatel příkazem ${prompt_behu} a má jet bez něj; navázání po restartu je jeho součást, nic nového se tím neschvaluje. Na uživatele proto nečekej a naváž teď podle textu ze startu session (preflight, cron, co-dela.sh, přerušený blok podle OBNOVA.md). Nese-li stav čas, který ještě nenastal, blok neobnovuj a jen ověř jeho jednorázovou úlohu v CronList. Jestli už po restartu pokračuješ, nic nespouštěj podruhé." > "$probudit" 2>/dev/null
      fi
    fi ;;
  *) [ -n "$prevzato" ] && emit "dev-pipeline: ${prevzato}Jsi orchestrátor: ${co_bezi}; stav běhu je v docs/handoff.md, postup po ztrátě kontextu v $plugin_root/skills/orchestrate/PO-COMPACTU.md."
     ticho ;;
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
navazani
jq -n --arg uvod "$prevzato$uvod" --arg tabulka "$tabulka" --arg extra "$extra" --arg role "$role" --arg nadpis "$nadpis" --arg resume "$po_resume" --arg nav "$nav" '{
  hookSpecificOutput: {
    hookEventName: "SessionStart",
    additionalContext: (
      $uvod + " " + $role + $resume + $nadpis + "\n\n"
      + $tabulka
      + (if $nav == "" then "" else "\n\ndev-pipeline " + $nav end)
      + (if $extra == "" then "" else "\n\n---\n\n" + $extra end)
    )
  }
}'
exit 0
