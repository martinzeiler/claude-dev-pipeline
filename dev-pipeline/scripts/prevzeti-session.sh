#!/usr/bin/env bash
# dev-pipeline: převzetí běhu vize jinou session. Volá ho setup (navázání z jiné session po restartu) i hooky (ID konverzace
# se změnilo v běžícím procesu po /login nebo /clear); dělá pokaždé totéž:
#   prevzeti-session.sh <projekt> <nové session_id>
#   1. marker docs/.orchestrator-run: session_id = nové ID, staré jde do predchozi_session a na konec historie_session
#      (pole {id, config_dir} všech předchozích session běhu, nejstarší první; config_dir je složka účtu, pod kterou
#      ta session běžela, "" = výchozí ~/.claude); ostatní pole beze změny,
#   2. docs/handoff.md: řádek „session:“ nese nové ID,
#   3. běhy Workflow staré session propojí odkazy do adresáře nové: journal s transkripty agentů
#      (subagents/workflows/wf_*), skript bloku (workflows/scripts/*-wf_*.js) a stavový soubor (workflows/wf_*.json).
#      Runtime hledá journal pro resumeFromRunId jen v adresáři aktuální session a po změně ID píše nové transkripty do
#      nové, journal běžícího bloku dál do staré; args-bloku.py čte výsledek bloku PRD ze stavového souboru aktuální
#      session. Propojují se všechny běhy, i doběhlé: obnova se pouští i nad blokem, který skončil zastavením.
#      Adresář běhu, který v nové session už je (runtime ho založil pro nové agenty), dostane odkazy na chybějící soubory.
# Adresář session je <config>/projects/<projekt>/<session_id>: starý pod složkou účtu staré session (config_dir markeru
# v okamžiku převzetí, při opakovaném volání z historie_session; když tam není, hledá se i pod CLAUDE_CONFIG_DIR
# volajícího a pod ~/.claude), nový pod CLAUDE_CONFIG_DIR volajícího (výchozí ~/.claude); DEV_PIPELINE_TRANSCRIPTS
# přesměruje složku projects (testy).
# Výstup: jeden řádek „převzetí: …“ (co se propojilo a co ne). Kódy: 0 převzato nebo není co měnit, 1 marker chybí nebo
# nejde přepsat, 2 špatné argumenty, 3 převzato, ale stará session se nenašla (adresář ani přepis): běhy propojené
# nejsou a řádek to říká. Odkazy, které nejdou založit (setup v sandboxu do ~/.claude nezapíše), převzetí nezastaví:
# řádek to řekne s příkazem ke spuštění mimo sandbox. Opakované volání s ID, které běh už drží, jen doplní chybějící
# odkazy na běhy poslední předchozí session.
set -uo pipefail

[ $# -eq 2 ] && [ -n "$2" ] || { echo "použití: prevzeti-session.sh <projekt> <nové session_id>" >&2; exit 2; }
proj=$1; nova=$2
marker="$proj/docs/.orchestrator-run"
[ -f "$marker" ] || { echo "prevzeti-session: $marker chybí, není co převzít" >&2; exit 1; }
uv() { case "$1" in *[!A-Za-z0-9_@%+=:,./-]*) printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")" ;; '') printf "''" ;; *) printf '%s' "$1" ;; esac; }
stara=$(jq -r '.session_id // empty' "$marker" 2>/dev/null)
scfg=""
if [ "$stara" = "$nova" ]; then
  # běh už nové session patří: zopakuje se jen propojení běhů poslední předchozí session (odkazy, které napoprvé nešly
  # založit); její složku účtu nese historie, marker sám už nese složku nové session
  IFS=$'\037' read -r stara scfg <<EOF
$(jq -r '(.historie_session // []) as $h | (if ($h | length) > 0 then ($h | last | [(.id // ""), (.config_dir // "")]) else [(.predchozi_session // ""), (.config_dir // "")] end) | map(tostring) | join("\u001f")' "$marker" 2>/dev/null)
EOF
  [ -n "$stara" ] || { echo "převzetí: běh už patří session ${nova}, nic se nemění"; exit 0; }
else
  scfg=$(jq -r '.config_dir // empty' "$marker" 2>/dev/null)
  # 1. marker (přes dočasný soubor mimo projekt: přerušený skript nenechá v docs/ soubor, který by rušil čistý strom).
  # Marker bez historie (běh převzatý starší verzí) ji dostane z predchozi_session.
  tmp=$(mktemp "${TMPDIR:-/tmp}/dp-prevzeti.XXXXXX") || { echo "prevzeti-session: nelze založit dočasný soubor" >&2; exit 1; }
  jq --arg n "$nova" --arg s "$stara" '
    (.config_dir // "") as $c
    | (.historie_session // (if (.predchozi_session // "") != "" then [{id: .predchozi_session, config_dir: $c}] else [] end)) as $h
    | .session_id = $n
    | if $s == "" then . else .predchozi_session = $s | .historie_session = (($h | map(select(.id != $s and .id != $n))) + [{id: $s, config_dir: $c}]) end' "$marker" > "$tmp" 2>/dev/null \
    && [ -s "$tmp" ] && cat "$tmp" > "$marker" || { rm -f "$tmp"; echo "prevzeti-session: marker $marker nejde přepsat" >&2; exit 1; }
  # 2. handoff
  handoff="$proj/docs/handoff.md"
  if [ -f "$handoff" ] && grep -q '^session:' "$handoff"; then
    n="$nova" awk '!hotovo && /^session:/ { print "session: " ENVIRON["n"]; hotovo = 1; next } { print }' "$handoff" > "$tmp" \
      && [ -s "$tmp" ] && cat "$tmp" > "$handoff"
  fi
  rm -f "$tmp"
fi

# 3. běhy Workflow staré session
[ -n "$stara" ] || { echo "převzetí: session ${nova} (marker předchozí session nenesl)"; exit 0; }
koren_novy="${DEV_PIPELINE_TRANSCRIPTS:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects}"
ds=""; prepis=""; hledano=""
hledej() { # složka projects: adresář staré session do ds, její přepis do prepis
  local d
  case "|$hledano|" in *"|$1|"*) return 0 ;; esac
  hledano="${hledano:+$hledano|}$1"
  [ -n "$ds" ] || for d in "$1"/*/"$stara"; do [ -d "$d" ] && { ds=$d; break; }; done
  [ -n "$prepis" ] || for d in "$1"/*/"$stara".jsonl; do [ -e "$d" ] && { prepis=$d; break; }; done
}
if [ -n "${DEV_PIPELINE_TRANSCRIPTS:-}" ]; then hledej "$DEV_PIPELINE_TRANSCRIPTS"
else hledej "${scfg:-$HOME/.claude}/projects"; hledej "$koren_novy"; hledej "$HOME/.claude/projects"; fi
prikaz="${CLAUDE_CONFIG_DIR:+CLAUDE_CONFIG_DIR=$(uv "$CLAUDE_CONFIG_DIR") }bash $(uv "$0") $(uv "$proj") $(uv "$nova")"
if [ -z "$ds" ]; then
  if [ -n "$prepis" ]; then echo "převzetí: session ${stara} → ${nova}; stará session nemá adresář s běhy Workflow, není co propojit"; exit 0; fi
  echo "převzetí: session ${stara} → ${nova}; POZOR: stará session se nenašla (adresář ani přepis pod ${hledano//|/, }): běhy Workflow staré session propojené nejsou a obnova bloku jejich journal nenajde. Oprav složku účtu staré session v markeru (historie_session, poslední položka, config_dir) a spusť ${prikaz}"
  exit 3
fi
projekt_dir=${ds%/*}; dn="$koren_novy/${projekt_dir##*/}/$nova"

propojeno=0; selhalo=0; behy=" "
odkaz() { # cíl odkazu, jméno odkazu, id běhu
  [ -e "$2" ] || [ -L "$2" ] && return 0
  if ln -s "$1" "$2" 2>/dev/null; then
    propojeno=$((propojeno + 1)); case "$behy" in *" $3 "*) ;; *) behy="$behy$3 " ;; esac
  else selhalo=$((selhalo + 1)); fi
}
mkdir -p "$dn/workflows/scripts" "$dn/subagents/workflows" 2>/dev/null
if [ -d "$dn/workflows/scripts" ] && [ -d "$dn/subagents/workflows" ]; then
  for f in "$ds"/workflows/wf_*.json; do
    [ -e "$f" ] || continue
    wf=${f##*/}; odkaz "$f" "$dn/workflows/$wf" "${wf%.json}"
  done
  for f in "$ds"/workflows/scripts/*-wf_*.js; do
    [ -e "$f" ] || continue
    wf=${f##*/}; wf=${wf%.js}; odkaz "$f" "$dn/workflows/scripts/${f##*/}" "wf_${wf##*-wf_}"
  done
  for d in "$ds"/subagents/workflows/wf_*; do
    [ -d "$d" ] || continue
    wf=${d##*/}; cil="$dn/subagents/workflows/$wf"
    # doběhlý běh bez propojeného stavového souboru by v nové session vypadal jako běžící: journal se nepropojí
    if [ -e "$ds/workflows/$wf.json" ] && [ ! -e "$dn/workflows/$wf.json" ]; then selhalo=$((selhalo + 1)); continue; fi
    if [ -d "$cil" ] && [ ! -L "$cil" ]; then
      for f in "$d"/*; do [ -e "$f" ] && odkaz "$f" "$cil/${f##*/}" "$wf"; done
    else
      odkaz "$d" "$cil" "$wf"
    fi
  done
else
  selhalo=1
fi
pocet=$(printf '%s' "$behy" | wc -w | tr -d ' ')
radek="převzetí: session ${stara} → ${nova}; běhy Workflow staré session propojeny do nové (běhů ${pocet}, odkazů ${propojeno})"
[ "$selhalo" -gt 0 ] && radek="$radek; část odkazů do ${dn} nejde založit (zápis ze sandboxu?): mimo sandbox spusť ${prikaz}"
echo "$radek"
exit 0
